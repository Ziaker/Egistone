#!/usr/bin/env node
// Usage: node ds-watch.mjs <brief-file> <out-base>   (run from the repo)
// Supervises a DeepSeek (Command Code) run with no LLM involved: streams the output (never buffers it all),
// restarts on silence / crash / empty answer / patch that does not apply, pops up a window at the end and
// exits non-zero on failure. Applies SEARCH/REPLACE blocks itself (all or nothing). Writes <out-base>.progress and .txt.
import { spawn, spawnSync } from "node:child_process";
import { readFileSync, writeFileSync, appendFileSync, mkdirSync, rmSync, existsSync } from "node:fs";
import { createInterface } from "node:readline";
import { homedir } from "node:os";
import { join, basename, dirname } from "node:path";

const [briefFile, out] = process.argv.slice(2);
if (!briefFile || !out) { console.error("usage: ds-watch.mjs <brief-file> <out-base>"); process.exit(2); }
const TEST = !!process.env.DS_ENTRY;
const SILENCE_MS = Number(process.env.DS_SILENCE_MS || 600000);   // no byte at all for this long = hung
const ATTEMPTS = 3;
const MODEL = "deepseek/deepseek-v4.1-flash";
const entry = process.env.DS_ENTRY || join(spawnSync("npm", ["root", "-g"], { encoding: "utf8", shell: true }).stdout.trim(), "command-code", "dist", "index.mjs");
const brief = readFileSync(briefFile, "utf8");
const log = (s) => { const l = new Date().toLocaleTimeString("pt-BR") + " " + s; appendFileSync(out + ".progress", l + "\n"); console.log(l); };
writeFileSync(out + ".progress", "");

const dsDir = join(homedir(), ".commandcode");
mkdirSync(join(dsDir, "ds-live"), { recursive: true });
const live = join(dsDir, "ds-live", `${process.pid}.json`);   // read by the desktop widget
writeFileSync(live, JSON.stringify({ start: new Date().toISOString(), project: basename(process.cwd()), model: MODEL, pid: process.pid, task: brief.replace(/\s+/g, " ").slice(0, 140) }));
process.on("exit", () => rmSync(live, { force: true }));

const used = { in: 0, out: 0, turns: 0 };
const started = Date.now();

function attempt(prompt) {
  return new Promise((resolve) => {
    // Node's fetch only uses HTTPS_PROXY when NODE_USE_ENV_PROXY=1; harmless when there is no proxy.
    const p = spawn(process.execPath, [entry, "-p", "-m", MODEL, "-t", "--max-turns", "60", "--output-format", "json", "--no-skills", "--no-session", "--no-auto-update", "--effort", "high"], { env: { ...process.env, NODE_USE_ENV_PROXY: "1" } });
    let last = Date.now(), beat = Date.now(), bytes = 0, result = null, stalled = false, err = "";
    const timer = setInterval(() => {
      if (Date.now() - last > SILENCE_MS) { stalled = true; p.kill(); }
      else if (Date.now() - beat > 120000) { beat = Date.now(); log(`vivo (${(bytes / 1048576).toFixed(0)} MB recebidos)`); }
    }, Math.min(SILENCE_MS / 4, 15000));
    p.stdout.on("data", (d) => { last = Date.now(); bytes += d.length; });
    p.stderr.on("data", (d) => { last = Date.now(); err = (err + d).slice(-300); });
    createInterface({ input: p.stdout, crlfDelay: Infinity }).on("line", (l) => {
      if (l.startsWith('{"type":"event","event":{"type":"message_update"') || l.startsWith('{"type":"event","event":{"type":"thinking_delta"')) return;
      let j; try { j = JSON.parse(l); } catch { return; }
      if (j.type === "result") result = j;
      if (j.event?.type === "turn_end") { used.turns++; log("turno " + used.turns); }
    });
    p.stdin.on("error", () => {});
    p.stdin.end(prompt);
    p.on("close", (code) => { clearInterval(timer); resolve({ result, stalled, code, err }); });
  });
}

function finish(code, msg) {
  log(msg);
  if (!TEST) {
    appendFileSync(join(dsDir, "ds-usage.csv"), [new Date().toISOString(), basename(process.cwd()), MODEL, used.in, used.out, 0, 0, Date.now() - started, code ? "failed" : "success", "", used.turns, 0, ""].join(",") + "\n");
  }
  if (!process.env.DS_NO_POPUP && process.platform === "win32") {
    const text = `${basename(process.cwd())}: ${msg}`.replace(/['\r\n]/g, " ");
    spawn("powershell", ["-NoProfile", "-WindowStyle", "Hidden", "-Command", `(New-Object -ComObject WScript.Shell).Popup('${text}', 0, 'DeepSeek', ${code ? 16 : 64}) | Out-Null`], { detached: true, stdio: "ignore" }).unref();
  }
  process.exit(code);
}

// OneDrive, the antivirus or a running Godot can hold a file for a moment: try again for up to 60 s instead of dying.
async function writeRetry(p, text) {
  for (let i = 0; ; i++) {
    try { writeFileSync(p, text); return; } catch (e) {
      if (i === 0) log("arquivo ocupado (" + e.code + "): " + p);
      if (i >= 120) finish(1, "FALHOU: arquivo ocupado, " + p + "; a resposta ficou em " + out + ".txt");
      await new Promise((r) => setTimeout(r, 500));
    }
  }
}

function applyBlocks(blocks) {
  const files = new Map(), errors = [];
  for (const [, path, rawSearch, rawReplace] of blocks) {
    const search = rawSearch.replace(/\r\n/g, "\n"), replace = rawReplace.replace(/\r\n/g, "\n");
    if (/^([a-zA-Z]:|[\\/])|\.\./.test(path) || /(^|\/)(project\.godot$|assets\/|addons\/)|\.import$/.test(path)) { errors.push(`${path}: path not allowed`); continue; }
    let f = files.get(path);
    if (!f) {
      const raw = existsSync(path) ? readFileSync(path, "utf8") : null;
      f = { text: raw === null ? "" : raw.replace(/\r\n/g, "\n"), crlf: raw !== null && raw.includes("\r\n"), isNew: raw === null };
    }
    if (!search.trim()) {
      if (!f.isNew) { errors.push(`${path}: empty SEARCH only for a new file`); continue; }
      f.text = replace;
    } else {
      const n = f.text.split(search).length - 1;
      if (n !== 1) { errors.push(`${path}: SEARCH found ${n} times: ${search.trim().split("\n")[0].slice(0, 60)}`); continue; }
      f.text = f.text.replace(search, () => replace);
    }
    files.set(path, f);
  }
  return { files, errors };
}

const FORMAT = `

OUTPUT FORMAT (overrides any diff instruction above): no unified diff. For each change write exactly:
FILE: relative/path
<<<<<<< SEARCH
exact lines copied from the current file (enough to be unique)
=======
new lines
>>>>>>> REPLACE
Repeat the FILE line before every block. For a new file leave SEARCH empty. Then "NOTES:" in 2 lines.`;
let feedback = "";
for (let n = 1; n <= ATTEMPTS; n++) {
  log(`tentativa ${n}/${ATTEMPTS}`);
  const r = await attempt(brief + FORMAT + feedback);
  used.in += r.result?.usage?.inputTokens ?? 0;
  used.out += r.result?.usage?.outputTokens ?? 0;
  if (r.stalled) { log(`travou: ${Math.round(SILENCE_MS / 1000)} s sem nenhuma saída, reiniciando`); continue; }
  const text = r.result?.finalText ?? "";
  if (r.result?.subtype !== "success" || !text.trim()) {
    log(`sem resposta (código ${r.code}) ${r.err.replace(/\s+/g, " ")}`);
    feedback = "\n\nPREVIOUS ATTEMPT ENDED WITHOUT AN ANSWER. Explore only what you must and output the result early.";
    continue;
  }
  writeFileSync(out + ".txt", text);
  const blocks = [...text.matchAll(/^FILE:[ \t]*(\S+)[ \t]*\r?\n<{7}(?: SEARCH)?[ \t]*\r?\n([\s\S]*?)^={7}[ \t]*\r?\n([\s\S]*?)^>{7} REPLACE/gm)];
  const opened = (text.match(/^FILE:/gm) || []).length;
  if (opened !== blocks.length) {
    log("resposta cortada ou mal formada, pedindo de novo");
    feedback = "\n\nYOUR PREVIOUS ANSWER WAS CUT OFF OR MALFORMED. Answer shorter, every block complete, FILE: line before every block.";
    continue;
  }
  if (!blocks.length) finish(0, "terminou sem alterações (resposta em texto)");
  const { files, errors } = applyBlocks(blocks);
  if (!errors.length) {
    for (const [p, f] of files) { mkdirSync(dirname(p), { recursive: true }); await writeRetry(p, f.crlf ? f.text.replace(/\n/g, "\r\n") : f.text); }
    finish(0, "terminou, aplicado em " + [...files.keys()].join(", "));
  }
  log("blocos não encaixam: " + errors.join("; "));
  feedback = `\n\nYOUR PREVIOUS ANSWER WAS REJECTED (nothing was applied): ${errors.join("; ")}\nRe-read the current files and send ALL blocks again, SEARCH text copied exactly.`;
}
finish(1, `FALHOU depois de ${ATTEMPTS} tentativas`);
