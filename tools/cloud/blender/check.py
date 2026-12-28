#!/usr/bin/env python3
# Verifies the cloud Blender + MCP + Motion Lens chain.
import argparse
import base64
import json
import os
import re
import select
import signal
import subprocess
import sys
import time
from pathlib import Path

HOME = Path.home()
BLENDER_VERSION = "5.2.2"
BLENDER_DIR = HOME / "blender" / BLENDER_VERSION
BLENDER_BIN = BLENDER_DIR / "blender"
ADDONS = HOME / ".config" / "blender" / "5.2" / "scripts" / "addons"
ROOT = Path(__file__).resolve().parents[3]
MCP_SH = ROOT / "tools" / "cloud" / "blender" / "mcp.sh"
PID_FILE = HOME / "blender" / "blender.pid"

failures = []


def report(ok, name, detail=""):
    if ok:
        print(f"ok: {name}")
    else:
        msg = f"FAIL: {name}"
        if detail:
            msg += f" ({detail})"
        print(msg)
        failures.append(name)
    sys.stdout.flush()


def run(cmd, timeout=180):
    try:
        p = subprocess.run(
            cmd,
            capture_output=True,
            text=True,
            errors="replace",
            timeout=timeout,
        )
        return p.returncode, (p.stdout or "") + (p.stderr or "")
    except Exception as exc:
        return 1, str(exc)

def check_blender_version():
    if not BLENDER_BIN.is_file() or not os.access(BLENDER_BIN, os.X_OK):
        report(False, f"Blender {BLENDER_VERSION}", f"binario ausente: {BLENDER_BIN}")
        return
    rc, out = run([str(BLENDER_BIN), "--version"], timeout=60)
    ok = rc == 0 and re.search(r"Blender\s+5\.2\.2\b", out) is not None
    detail = ""
    if not ok:
        lines = [line for line in out.strip().splitlines() if line.strip()]
        detail = lines[0] if lines else f"codigo {rc}"
    report(ok, f"Blender {BLENDER_VERSION}", detail)


def check_v2_describe():
    cli = ADDONS / "motion_lens_parts" / "cli.py"
    if not cli.is_file():
        report(False, "v2-describe", f"ausente: {cli}")
        return
    rc, out = run(
        [
            str(BLENDER_BIN),
            "--background",
            "--factory-startup",
            "--python",
            str(cli),
            "--",
            "v2-describe",
        ],
        timeout=180,
    )
    ok = rc == 0 and bool(out.strip()) and "Traceback (most recent call last)" not in out
    detail = ""
    if not ok:
        lines = [line for line in out.strip().splitlines() if line.strip()]
        detail = f"codigo {rc}: {lines[-1] if lines else ''}"
    report(ok, "v2-describe", detail)


def find_blender_python():
    bin_dir = BLENDER_DIR / "5.2" / "python" / "bin"
    for name in ("python3", "python3.11", "python3.12", "python3.13", "python"):
        candidate = bin_dir / name
        if candidate.is_file():
            return candidate
    for candidate in sorted(bin_dir.glob("python3*")):
        if candidate.is_file():
            return candidate
    return None


def check_ml_describe():
    ml = ADDONS / "motion_lens_parts" / "ml.py"
    if not ml.is_file():
        report(False, "ml.py describe", f"ausente: {ml}")
        return
    py = find_blender_python()
    if py is None:
        report(False, "ml.py describe", f"python do Blender nao encontrado em {BLENDER_DIR}")
        return
    rc, out = run([str(py), str(ml), "describe"], timeout=120)
    ok = rc == 0 and bool(out.strip()) and "Traceback (most recent call last)" not in out
    detail = ""
    if not ok:
        lines = [line for line in out.strip().splitlines() if line.strip()]
        detail = f"codigo {rc}: {lines[-1] if lines else ''}"
    report(ok, "ml.py describe", detail)
class McpClient:
    def __init__(self, proc):
        self.proc = proc
        self.buf = b""
        self.next_id = 1

    def send(self, msg):
        data = (json.dumps(msg, separators=(",", ":")) + "\n").encode("utf-8")
        self.proc.stdin.write(data)
        self.proc.stdin.flush()

    def _read_msg(self, timeout):
        deadline = time.monotonic() + timeout
        while True:
            while b"\n" in self.buf:
                line, self.buf = self.buf.split(b"\n", 1)
                line = line.strip()
                if not line:
                    continue
                try:
                    return json.loads(line.decode("utf-8"))
                except Exception as exc:
                    raise RuntimeError(f"stdout fora do protocolo MCP: {line[:160]!r}") from exc
            remain = deadline - time.monotonic()
            if remain <= 0:
                raise TimeoutError("tempo esgotado esperando resposta MCP")
            ready, _, _ = select.select([self.proc.stdout], [], [], remain)
            if not ready:
                raise TimeoutError("tempo esgotado esperando resposta MCP")
            chunk = os.read(self.proc.stdout.fileno(), 65536)
            if not chunk:
                raise EOFError("servidor MCP fechou stdout")
            self.buf += chunk
    def request(self, method, params=None, timeout=30):
        rid = self.next_id
        self.next_id += 1
        msg = {"jsonrpc": "2.0", "id": rid, "method": method}
        if params is not None:
            msg["params"] = params
        self.send(msg)
        deadline = time.monotonic() + timeout
        while True:
            remain = max(0.1, deadline - time.monotonic())
            reply = self._read_msg(remain)
            if reply.get("id") == rid:
                if "error" in reply:
                    raise RuntimeError(f"{method}: {reply['error']}")
                return reply.get("result") or {}

    def notify(self, method, params=None):
        msg = {"jsonrpc": "2.0", "method": method}
        if params is not None:
            msg["params"] = params
        self.send(msg)


def call_tool(client, tool, values, timeout=30):
    schema = tool.get("inputSchema") or {}
    props = schema.get("properties") or {}
    args = {key: value for key, value in values.items() if key in props}
    for req in schema.get("required") or []:
        if req not in args:
            if req == "user_prompt":
                args[req] = ""
            elif req in values:
                args[req] = values[req]
            else:
                raise RuntimeError(f"argumento obrigatorio {req!r} desconhecido em {tool.get('name')}")
    return client.request(
        "tools/call",
        {"name": tool["name"], "arguments": args},
        timeout=timeout,
    )


def result_text(result):
    parts = []
    for item in result.get("content") or []:
        if item.get("type") == "text":
            parts.append(item.get("text") or "")
    return "\n".join(parts)


def result_image(result):
    for item in result.get("content") or []:
        if item.get("type") == "image" and item.get("data"):
            return base64.b64decode(item["data"])
    return None


def text_failed(text):
    low = text.lower()
    return (
        "could not connect to blender" in low
        or text.startswith("Error")
        or "error executing code" in low
        or "communication error" in low
        or "connection to blender lost" in low
    )

def read_pid():
    try:
        return int(PID_FILE.read_text().strip())
    except Exception:
        return None


def kill_group(pid, sig):
    try:
        os.killpg(pid, sig)
    except Exception:
        try:
            os.kill(pid, sig)
        except Exception:
            pass


def cleanup(proc, old_pid):
    try:
        if proc.stdin:
            proc.stdin.close()
    except Exception:
        pass
    try:
        kill_group(proc.pid, signal.SIGTERM)
    except Exception:
        pass
    try:
        proc.wait(timeout=5)
    except Exception:
        kill_group(proc.pid, signal.SIGKILL)
        try:
            proc.wait(timeout=3)
        except Exception:
            pass
    new_pid = read_pid()
    if new_pid and new_pid != old_pid:
        alive = True
        try:
            os.kill(new_pid, 0)
        except Exception:
            alive = False
        if alive:
            kill_group(new_pid, signal.SIGTERM)
            for _ in range(10):
                try:
                    os.kill(new_pid, 0)
                except Exception:
                    alive = False
                    break
                time.sleep(0.3)
            if alive:
                kill_group(new_pid, signal.SIGKILL)
        try:
            PID_FILE.unlink()
        except Exception:
            pass
def check_mcp(out_path):
    old_pid = read_pid()
    proc = subprocess.Popen(
        ["bash", str(MCP_SH)],
        cwd=str(ROOT),
        stdin=subprocess.PIPE,
        stdout=subprocess.PIPE,
        stderr=subprocess.DEVNULL,
        bufsize=0,
        start_new_session=True,
    )
    client = McpClient(proc)
    try:
        tools = {}
        try:
            client.request(
                "initialize",
                {
                    "protocolVersion": "2024-11-05",
                    "capabilities": {},
                    "clientInfo": {"name": "nuvem-check", "version": "1.0"},
                },
                timeout=30,
            )
            client.notify("notifications/initialized")
            listing = client.request("tools/list", {}, timeout=30)
            tools = {tool["name"]: tool for tool in listing.get("tools") or []}
            needed = ("execute_blender_code", "get_scene_info", "look")
            missing = [name for name in needed if name not in tools]
            if missing:
                raise RuntimeError("ferramentas ausentes: " + ", ".join(missing))
            report(True, "MCP initialize + tools/list")
        except Exception as exc:
            report(False, "MCP initialize + tools/list", str(exc)[:200])
            report(False, "execute_blender_code (cubo nuvem)", "sem MCP")
            report(False, "get_scene_info (nuvem)", "sem MCP")
            report(False, "look (imagem)", "sem MCP")
            return

        deadline = time.monotonic() + 90.0
        created = False
        scene_ok = False
        last_err = "Blender ainda abrindo"
        code = (
            "import bpy\n"
            "old = bpy.data.objects.get(\"nuvem\")\n"
            "if old is not None:\n"
            "    bpy.data.objects.remove(old, do_unlink=True)\n"
            "bpy.ops.mesh.primitive_cube_add()\n"
            "obj = bpy.context.active_object\n"
            "obj.name = \"nuvem\"\n"
            "print(obj.name)\n"
        )
        while time.monotonic() < deadline and not (created and scene_ok):
            try:
                if not created:
                    result = call_tool(
                        client,
                        tools["execute_blender_code"],
                        {"code": code, "user_prompt": ""},
                        timeout=25,
                    )
                    text = result_text(result)
                    if not result.get("isError") and not text_failed(text) and "nuvem" in text:
                        created = True
                    else:
                        last_err = text.strip() or "sem resposta"
                if created:
                    result = call_tool(
                        client,
                        tools["get_scene_info"],
                        {"user_prompt": "", "query": "nuvem"},
                        timeout=25,
                    )
                    text = result_text(result)
                    if not result.get("isError") and not text_failed(text) and "nuvem" in text:
                        scene_ok = True
                    else:
                        last_err = text.strip() or "sem resposta"
                if not (created and scene_ok):
                    time.sleep(1.5)
            except Exception as exc:
                last_err = str(exc)
                time.sleep(1.5)
        report(created, "execute_blender_code (cubo nuvem)", "" if created else last_err[:200])
        report(scene_ok, "get_scene_info (nuvem)", "" if scene_ok else last_err[:200])

        if not (created and scene_ok):
            report(False, "look (imagem)", "Blender nao respondeu")
            return

        try:
            result = call_tool(
                client,
                tools["look"],
                {
                    "mode": "viewport",
                    "shading": "solid",
                    "max_size": 512,
                    "user_prompt": "",
                },
                timeout=60,
            )
            text = result_text(result)
            image = result_image(result)
            if result.get("isError") or not image:
                raise RuntimeError(text.strip()[:200] or "resposta sem imagem")
            dest = Path(out_path)
            if str(dest.parent) not in ("", "."):
                dest.parent.mkdir(parents=True, exist_ok=True)
            dest.write_bytes(image)
            report(True, f"look (imagem em {dest})")
        except Exception as exc:
            report(False, "look (imagem)", str(exc)[:200])
    finally:
        cleanup(proc, old_pid)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--out", default="nuvem.png")
    args = parser.parse_args()
    check_blender_version()
    check_v2_describe()
    check_ml_describe()
    check_mcp(args.out)
    if failures:
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
