#!/usr/bin/env node
// Minimal dependency-free WebSocket bridge mock for Egistone livestream tests.
// Usage: node tools/tiktok_bridge/mock_bridge.mjs --mock [--port=8765] [--token=TOKEN]

import http from "node:http";
import crypto from "node:crypto";

const WS_GUID = "258EAFA5-E914-47DA-95CA-C5AB0DC85B11";
const args = process.argv.slice(2);
const mock = args.includes("--mock");
let port = 8765;
let host = "127.0.0.1";
let token = "";

for (const arg of args) {
  if (arg.startsWith("--port=")) port = Number(arg.slice(7)) || 8765;
  else if (arg.startsWith("--host=")) host = arg.slice(7);
  else if (arg.startsWith("--token=")) token = arg.slice(8);
  else if (arg.startsWith("--live-token=")) token = arg.slice(13);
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

function baseEvent(extra) {
  return token === "" ? extra : { ...extra, token };
}

const simple1 = {
  msg_id: "mock-simple-1",
  user: "Ana",
  gift_id: "rose",
  gift_name: "Rosa",
  diamonds: 1,
  repeat_count: 1,
  gift_type: 0,
  group_id: "g-simple-1",
  repeat_end: true,
};
const simple2 = {
  msg_id: "mock-simple-2",
  user: "Bia",
  gift_id: "finger_heart",
  gift_name: "Coração",
  diamonds: 25,
  repeat_count: 1,
  gift_type: 0,
  group_id: "g-simple-2",
  repeat_end: true,
};
const simple3 = {
  msg_id: "mock-simple-3",
  user: "Caio",
  gift_id: "galaxy",
  gift_name: "Galáxia",
  diamonds: 150,
  repeat_count: 1,
  gift_type: 0,
  group_id: "g-simple-3",
  repeat_end: true,
};
const streakBase = {
  user: "Duda",
  gift_id: "tiktok",
  gift_name: "TikTok",
  diamonds: 10,
  gift_type: 1,
  group_id: "streak-1",
};

const mockEvents = [
  { delay: 500, data: simple1 },
  { delay: 700, data: simple2 },
  { delay: 700, data: simple3 },
  { delay: 900, data: { ...streakBase, msg_id: "mock-streak-1", repeat_count: 1, repeat_end: false } },
  { delay: 900, data: { ...streakBase, msg_id: "mock-streak-2", repeat_count: 2, repeat_end: false } },
  { delay: 900, data: { ...streakBase, msg_id: "mock-streak-3", repeat_count: 5, repeat_end: false } },
  { delay: 900, data: { ...streakBase, msg_id: "mock-streak-oo", repeat_count: 3, repeat_end: false } },
  { delay: 900, data: { ...streakBase, msg_id: "mock-streak-4", repeat_count: 20, repeat_end: true } },
  { delay: 900, data: { ...streakBase, msg_id: "mock-streak-4", repeat_count: 20, repeat_end: true } },
];

function runMock(socket) {
  let index = 0;
  let timer = null;
  const next = () => {
    if (socket.destroyed || socket.writableEnded || index >= mockEvents.length) return;
    const item = mockEvents[index++];
    const event = baseEvent(item.data);
    socket.write(encodeFrame(JSON.stringify(event)));
    console.log("[mock] ->", JSON.stringify(event));
    if (index < mockEvents.length) timer = setTimeout(next, mockEvents[index].delay);
  };
  timer = setTimeout(next, mockEvents[0].delay);
  socket.on("close", () => clearTimeout(timer));
  socket.on("error", () => clearTimeout(timer));
}

const sockets = new Set();
const server = http.createServer((req, res) => {
  res.writeHead(200, { "Content-Type": "text/plain; charset=utf-8" });
  res.end(`Egistone mock bridge: ws://${host}:${port}\n`);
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
  console.log("[bridge] client connected");
  if (mock) runMock(socket);
  const frameState = { buffer: Buffer.alloc(0) };
  sockets.add(socket);
  socket.on("data", (chunk) => handleFrames(socket, frameState, chunk));
  socket.on("close", () => {
    sockets.delete(socket);
    console.log("[bridge] client disconnected");
  });
  socket.on("error", () => {});
});

server.listen(port, host, () => {
  console.log(`[bridge] listening on ws://${host}:${port}${mock ? " (mock sequence enabled)" : ""}`);
});

process.on("SIGINT", () => {
  for (const socket of sockets) socket.destroy();
  server.close(() => process.exit(0));
});