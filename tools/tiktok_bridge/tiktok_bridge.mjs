#!/usr/bin/env node
// Ponte WebSocket local entre a live do TikTok e o overlay do Egistone.
// Uso: node tools/tiktok_bridge/tiktok_bridge.mjs --user=@conta [--port=8765] [--token=TOKEN]

import http from "node:http";
import crypto from "node:crypto";

const WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
const RECONNECT_BASE_MS = 1000;
const RECONNECT_MAX_MS = 30000;

const args = process.argv.slice(2);
let host = "127.0.0.1";
let port = 8765;
let user = process.env.TIKTOK_USER || "";
let token = process.env.LIVE_TOKEN || "";

for (const arg of args) {
  if (arg.startsWith("--user=")) user = arg.slice(7);
  else if (arg.startsWith("--port=")) port = Number(arg.slice(7)) || 8765;
  else if (arg.startsWith("--host=")) host = arg.slice(7);
  else if (arg.startsWith("--token=")) token = arg.slice(8);
}
user = user.trim().replace(/^@+/, "");

let WebcastPushConnection = null;
const INSTALL_COMMAND = "npm install --prefix tools/tiktok_bridge tiktok-live-connector@2.6.0";
let connectorLoaded = false;
for (const spec of ["tiktok-live-connector/legacy", "tiktok-live-connector"]) {
  try {
    const mod = await import(spec);
    connectorLoaded = true;
    if (typeof mod.WebcastPushConnection === "function") {
      WebcastPushConnection = mod.WebcastPushConnection;
      break;
    }
  } catch (err) {}
}
if (!WebcastPushConnection) {
  if (!connectorLoaded) {
    console.error("[tiktok] tiktok-live-connector nao esta instalado.");
  } else {
    console.error("[tiktok] tiktok-live-connector nao tem a classe WebcastPushConnection.");
  }
  console.error(`[tiktok] Instale com: ${INSTALL_COMMAND}`);
  console.error("[tiktok] (execute a partir da raiz do projeto)");
  process.exit(1);
}

if (user === "") {
  console.error("[tiktok] informe a conta da live: --user=@conta (ou env TIKTOK_USER)");
  process.exit(1);
}


function encodeRaw(opcode, payload) {
  const len = payload.length;
  let header;
  if (len < 126) {
    header = Buffer.from([0x80 | opcode, len]);
  } else if (len < 65536) {
    header = Buffer.alloc(4);
    header[0] = 0x80 | opcode;
    header[1] = 126;
    header.writeUInt16BE(len, 2);
  } else {
    header = Buffer.alloc(10);
    header[0] = 0x80 | opcode;
    header[1] = 127;
    header.writeBigUInt64BE(BigInt(len), 2);
  }
  return Buffer.concat([header, payload]);
}

function encodeFrame(text) {
  return encodeRaw(0x1, Buffer.from(text, "utf8"));
}

function handleFrames(socket, state, chunk) {
  state.buffer = Buffer.concat([state.buffer, chunk]);
  while (!socket.destroyed && !socket.writableEnded) {
    const buf = state.buffer;
    if (buf.length < 2) return;
    const opcode = buf[0] & 0x0f;
    const masked = (buf[1] & 0x80) !== 0;
    let len = buf[1] & 0x7f;
    let offset = 2;
    if (len === 126) {
      if (buf.length < 4) return;
      len = buf.readUInt16BE(2);
      offset = 4;
    } else if (len === 127) {
      if (buf.length < 10) return;
      const big = buf.readBigUInt64BE(2);
      if (big > BigInt(16 * 1024 * 1024)) {
        socket.destroy();
        return;
      }
      len = Number(big);
      offset = 10;
    }
    const maskLen = masked ? 4 : 0;
    if (buf.length < offset + maskLen + len) return;
    let mask = null;
    if (masked) {
      mask = buf.subarray(offset, offset + 4);
      offset += 4;
    }
    const payload = Buffer.from(buf.subarray(offset, offset + len));
    if (mask) {
      for (let i = 0; i < payload.length; i++) payload[i] ^= mask[i % 4];
    }
    state.buffer = buf.subarray(offset + len);
    if (opcode === 0x8) {
      const closePayload = payload.length >= 2 ? payload.subarray(0, 2) : Buffer.alloc(0);
      socket.end(encodeRaw(0x8, closePayload));
      return;
    }
    if (opcode === 0x9) {
      socket.write(encodeRaw(0xa, payload));
    }
  }
}


const sockets = new Set();

function safeStringify(value) {
  return JSON.stringify(value, (key, val) => (typeof val === "bigint" ? val.toString() : val));
}

function broadcast(event) {
  const frame = encodeFrame(safeStringify(event));
  for (const socket of sockets) {
    if (!socket.destroyed && !socket.writableEnded) socket.write(frame);
  }
}

const server = http.createServer((req, res) => {
  res.writeHead(200, { "Content-Type": "text/plain; charset=utf-8" });
  res.end(`Egistone TikTok bridge: ws://${host}:${port}\n`);
});

server.on("upgrade", (req, socket) => {
  const key = req.headers["sec-websocket-key"];
  if (!key) {
    socket.destroy();
    return;
  }
  const accept = crypto.createHash("sha1").update(key + WS_GUID).digest("base64");
  socket.write(
    "HTTP/1.1 101 Switching Protocols\r\n" +
      "Upgrade: websocket\r\n" +
      "Connection: Upgrade\r\n" +
      `Sec-WebSocket-Accept: ${accept}\r\n\r\n`
  );
  socket.setNoDelay(true);
  console.log("[bridge] cliente conectado");
  const frameState = { buffer: Buffer.alloc(0) };
  sockets.add(socket);
  socket.on("data", (chunk) => handleFrames(socket, frameState, chunk));
  socket.on("close", () => {
    sockets.delete(socket);
    console.log("[bridge] cliente desconectado");
  });
  socket.on("error", () => {});
});

server.on("error", (err) => {
  console.error(`[bridge] erro no servidor: ${err.message}`);
  process.exit(1);
});

server.listen(port, host, () => {
  console.log(`[bridge] ouvindo em ws://${host}:${port}`);
});


function toBridgeEvent(data) {
  const giftName = data.giftName != null ? String(data.giftName) : String(data.giftId ?? "");
  const normalized = giftName.trim().toLowerCase().replace(/[^a-z0-9]+/g, "_").replace(/^_+|_+$/g, "");
  const repeatCount = Math.max(1, Number(data.repeatCount ?? 1) || 1);
  const repeatEnd = Boolean(data.repeatEnd);
  const repeatRaw = data.repeatCount ?? 1;
  const giftType = Number(data.giftType ?? 0);
  const userId = data.userId ?? data.uniqueId ?? "user";
  const fallbackId = `${userId}-${data.giftId ?? giftName}-${repeatRaw}-${repeatEnd ? "end" : "cont"}`;
  const ev = {
    msg_id: String(data.msgId ?? fallbackId),
    user: String(data.nickname || data.uniqueId || "Viajante"),
    gift_id: normalized !== "" ? normalized : String(data.giftId ?? ""),
    gift_name: giftName,
    diamonds: Math.max(0, Number(data.diamondCount ?? 0) || 0),
    gift_type: giftType === 1 ? 1 : 0,
    group_id: String(data.groupId ?? data.msgId ?? ""),
    repeat_count: repeatCount,
    repeat_end: repeatEnd,
  };
  if (token !== "") ev.token = token;
  return ev;
}


let connection = null;
let reconnectDelay = RECONNECT_BASE_MS;
let reconnectTimer = null;
let shuttingDown = false;

function safeDisconnect(conn) {
  if (!conn || typeof conn.disconnect !== "function") return;
  try {
    const result = conn.disconnect();
    if (result && typeof result.catch === "function") result.catch(() => {});
  } catch (err) {}
}

function connectTikTok() {
  if (shuttingDown) return;
  console.log(`[tiktok] conectando em @${user}...`);
  connection = new WebcastPushConnection(user, {
    processInitialData: false,
    enableExtendedGiftInfo: true,
  });
  connection.on("gift", (data) => {
    let event;
    try {
      event = toBridgeEvent(data);
    } catch (err) {
      console.error("[tiktok] evento de gift invalido ignorado:", err && err.message ? err.message : String(err));
      return;
    }
    try {
      broadcast(event);
      const logged = token !== "" ? { ...event, token: "***" } : event;
      console.log("[tiktok] ->", safeStringify(logged));
    } catch (err) {
      console.error("[tiktok] evento de gift invalido ignorado:", err && err.message ? err.message : String(err));
    }
  });
  connection.on("disconnected", () => scheduleReconnect("desconectado"));
  connection.on("streamEnd", () => scheduleReconnect("live encerrada"));
  connection.on("error", (err) => {
    console.error("[tiktok] erro:", err && err.message ? err.message : String(err));
  });
  connection.connect().then((state) => {
    reconnectDelay = RECONNECT_BASE_MS;
    console.log(`[tiktok] conectado a @${user} (sala ${state && state.roomId ? state.roomId : "?"})`);
  }).catch((err) => {
    console.error("[tiktok] falha ao conectar:", err && err.message ? err.message : String(err));
    scheduleReconnect("falha");
  });
}


function scheduleReconnect(reason) {
  if (shuttingDown || reconnectTimer) return;
  safeDisconnect(connection);
  connection = null;
  const delay = reconnectDelay;
  reconnectDelay = Math.min(reconnectDelay * 2, RECONNECT_MAX_MS);
  console.log(`[tiktok] ${reason}; reconectando em ${Math.round(delay / 1000)}s`);
  reconnectTimer = setTimeout(() => {
    reconnectTimer = null;
    connectTikTok();
  }, delay);
}

process.on("SIGINT", () => {
  shuttingDown = true;
  if (reconnectTimer) clearTimeout(reconnectTimer);
  safeDisconnect(connection);
  for (const socket of sockets) socket.destroy();
  server.close(() => process.exit(0));
  setTimeout(() => process.exit(0), 500);
});

connectTikTok();
