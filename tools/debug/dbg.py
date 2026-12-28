"""Debug tools of Egistone (docs/debug-tools.md).

  python tools/debug/dbg.py play [--mine] [COMMANDS]       the game with the debug panel beside it (DEBUG.bat)
  python tools/debug/dbg.py run "COMMANDS" [options]       opens, runs the commands, closes; the exit code says if anything failed
        --show  a window out of the way, needed for shot, strip and perf (without it there is no window at all)
        --real  the real clock (perf, sounds); otherwise the game runs as fast as the computer can
  python tools/debug/dbg.py start [NAME] [--show] [--real] a game that stays open and waits for commands
  python tools/debug/dbg.py send [NAME] "COMMANDS"         sends commands to it and prints the answer
  python tools/debug/dbg.py stop [NAME]
  python tools/debug/dbg.py check [WORD ...]               runs the scenes of tools/debug/checks/*.txt
  python tools/debug/dbg.py matrix "COMMANDS" [--lang pt,en] [--text 0,2] [--screen phone,tall]
                                                           the same screen in every combination, in one picture
  python tools/debug/dbg.py golden save|check [WORD ...]   pictures of the screens listed in tools/debug/golden.txt, compared with the kept ones
  python tools/debug/dbg.py pillars [SCENE ...] [PILLAR ...] [--numbers] [--with "COMMANDS"]   every pillar in every scene of tools/debug/pillars.txt, compared by itself
  python tools/debug/dbg.py diff A.png B.png               where two pictures differ
  python tools/debug/dbg.py fuzz [SECONDS] [--games N] [--seed S] [--monkey]    random runs (or random taps), one game after the other
  python tools/debug/dbg.py test ...                       the test suite (tools/debug/suite.py)
  python tools/debug/dbg.py script res://PATH.gd [--show] [--godot "ARGS"] [--timeout S] [-- ARGS]    any script or probe, in the queue
  python tools/debug/dbg.py import                         imports new or changed art, sounds and shaders; needed before a script can preload them
  python tools/debug/dbg.py help [COMMAND]                 the commands of the console

COMMANDS are separated by ";". Example: run "run anubis 8; board chain3; swap 2 10; until board.chain>=3; shot chain" --show
Agents never call the Godot executable: every game but `play` (the creator's) waits in one queue, one game at a time on the whole computer.
Every game started here has its own user folder under captures/debug: the player's save is never opened for writing.
"""
import itertools
import os
import re
import shutil
import signal
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
HOME = REPO / "captures" / "debug"
HERE = Path(__file__).resolve().parent
NOISE = re.compile(r"^(Godot Engine|Vulkan|OpenGL|D3D12|\s*$)|resources? still in use|ObjectDB instances|RID allocations|Leaked instance|PagedAllocator|BUG: Unreferenced static string|^\s+at: unref|^\s+at: (cleanup|clear|~)")


sys.path.insert(0, str(HERE))
import engine      # noqa: E402
from turn import before_open, turn      # noqa: E402  (one game at a time on the whole computer)

IDLE = 120      # a game left open by `start` and not used for this long gives its place to whoever waits


def folder(name):
    d = HOME / name
    (d / "appdata").mkdir(parents=True, exist_ok=True)
    return d


def command(name, show, real, extra):
    cmd = [engine.exe(), "--path", str(REPO)]
    if not show:
        cmd.append("--headless")
    if not real:
        cmd += ["--fixed-fps", "60"]
    cmd += ["-s", "res://tools/debug/play.gd", "--", "--fresh", "--no-loading", "--no-countdown", "--out", (HOME / name).as_posix(), *(["--fast-clock"] if not real else []), *extra]
    return engine.windowed(cmd) if show else cmd


def env(name):
    return engine.user_env(HOME / name / "appdata")


def clean(text):
    return "\n".join(s for s in text.splitlines() if not NOISE.search(s))


def game(name, cmds, show=False, real=False, timeout=240):
    """One game from start to end. -> (exit code, what it said, seconds)"""
    d = folder(name)
    with turn(name, 700 if show else 400):
        t = time.time()
        try:
            p = engine.run(command(name, show, real, ["--do", cmds, "--quit"]), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, cwd=REPO, env=env(name), timeout=timeout)
            code, text = p.returncode, p.stdout.decode("utf-8", "replace")
        except subprocess.TimeoutExpired as e:
            code, text = "TIMEOUT", (e.stdout or b"").decode("utf-8", "replace")
        secs = time.time() - t
    (d / "log.txt").write_text(text, encoding="utf-8")
    if code == 0 and "DEBUG:" not in text:      # closed by itself: a crash, or something pressed "quit"
        code = "fechou sozinho"
    return code, clean(text), secs


def take(args, name, default=None):
    """--name VALUE out of the list."""
    if name in args:
        i = args.index(name)
        v = args[i + 1]
        del args[i:i + 2]
        return v
    return default


def flag(args, name):
    if name in args:
        args.remove(name)
        return True
    return False


# ---------------------------------------------------------------------------------------------------------------------

def play(args):
    mine = flag(args, "--mine")
    d = folder("play")
    if mine:
        e = engine.user_env(d / "appdata")
        if os.name == "nt":
            own = Path(os.environ["APPDATA"]) / "Godot" / "app_userdata" / "Egistone" / "save.json"
            to = Path(e["APPDATA"]) / "Godot" / "app_userdata" / "Egistone"
        else:
            own = Path(os.environ.get("XDG_DATA_HOME") or Path.home() / ".local" / "share") / "godot" / "app_userdata" / "Egistone" / "save.json"
            to = Path(e["XDG_DATA_HOME"]) / "godot" / "app_userdata" / "Egistone"
        to.mkdir(parents=True, exist_ok=True)
        if own.exists():
            shutil.copyfile(own, to / "mine.json")
        else:
            print("não achei o seu save:", own)
    cmds = "; ".join((["profile mine"] if mine else []) + args)
    cmd = command("play", True, True, ["--panel"] + (["--do", cmds] if cmds else []))
    return engine.run(cmd, cwd=REPO, env=env("play")).returncode


def run(args):
    show, real, name, limit = flag(args, "--show"), flag(args, "--real"), take(args, "--name", "run"), float(take(args, "--timeout", "90"))
    code, text, secs = game(name, "; ".join(args), show, real, limit)
    print(text)
    print(f"({secs:.1f} s, saída {code})")
    return 0 if code == 0 else 1


def script(args):
    """Any script of the project (a probe, a prototype, one test with its own arguments) in the queue."""
    own = args[args.index("--") + 1:] if "--" in args else []
    args = args[:args.index("--")] if "--" in args else args
    show, limit, more = flag(args, "--show"), float(take(args, "--timeout", "300")), (take(args, "--godot", "") or "").split()
    if len(args) != 1:
        print('uso: dbg script res://tests/probe_x.gd [--show] [--godot "--resolution 360x640"] [--timeout 300] [-- argumentos do script]')
        return 1
    folder("script")
    cmd = [engine.exe(), "--path", str(REPO)] + ([] if show else ["--headless"]) + more + ["-s", args[0], "--", *own]
    if show:
        cmd = engine.windowed(cmd)
    with turn(args[0], 700 if show else 400):
        try:
            p = engine.run(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, cwd=REPO, env=env("script"), timeout=limit)
            code, text = p.returncode, p.stdout.decode("utf-8", "replace")
        except subprocess.TimeoutExpired as e:
            code, text = "TIMEOUT", (e.stdout or b"").decode("utf-8", "replace")
    print(clean(text))
    print(f"(saída {code})")
    return 0 if code == 0 else 1


def import_new(args):
    """Imports new or changed files, in the queue. A script that preloads a picture Godot has not imported yet does not even compile."""
    folder("import")
    limit = float(take(args, "--timeout", "540"))
    with turn("import", 400):
        try:
            p = engine.run([engine.exe(), "--headless", "--path", str(REPO), "--import"], stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT, cwd=REPO, env=env("import"), timeout=limit)
            code, text = p.returncode, p.stdout.decode("utf-8", "replace")
        except subprocess.TimeoutExpired as e:
            code, text = "TIMEOUT", (e.stdout or b"").decode("utf-8", "replace")
    bad = [line for line in clean(text).splitlines() if "ERROR" in line]
    print("\n".join(bad))
    print(f"importação: {len(bad)} erros (saída {code})")
    return 0 if code == 0 and not bad else 1


def make_place():
    """With the turn taken, the game that `start` left open is the only other one there can be: it closes once nobody uses it."""
    said = False
    for b in (HOME / "live").glob("*"):
        while alive(b.name):
            used = max(f.stat().st_mtime for f in (b / "ready", b / "used") if f.exists())
            if time.time() - used > IDLE:
                print(f"(fechando o jogo {b.name}, parado há mais de {IDLE} s)", flush=True)
                stop([b.name])
                break
            if not said:
                print(f"(esperando o jogo {b.name}, aberto com dbg start; quem o abriu fecha com dbg stop)", flush=True)
                said = True
            time.sleep(1)


before_open.append(make_place)


def box_of(name):
    return HOME / "live" / name


def alive(name):
    try:
        pid = int((box_of(name) / "ready").read_text())
    except (OSError, ValueError):
        return 0
    if os.name == "nt":
        said = subprocess.run(["tasklist", "/FI", f"PID eq {pid}", "/NH", "/FO", "CSV"], capture_output=True, text=True).stdout
        return pid if "Godot" in said else 0
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return 0
    except PermissionError:
        pass
    try:
        stat = Path(f"/proc/{pid}/stat").read_text(encoding="utf-8", errors="replace")
        if stat.rsplit(")", 1)[1].split()[0] == "Z":      # a zombie is a game that already died
            return 0
    except (OSError, IndexError):
        return 0
    return pid


def start(args):
    show, real = flag(args, "--show"), flag(args, "--real")
    name = args[0] if args else "live"
    if alive(name):
        print(f"{name} já está aberto")
        return 0
    b = box_of(name)
    b.mkdir(parents=True, exist_ok=True)
    for f in b.glob("*"):
        if f.is_file():
            f.unlink()
    (b / "appdata").mkdir(exist_ok=True)
    with turn(name, 700 if show else 400, stays=True):
        return opened(name, b, show, real)


def opened(name, b, show, real):
    kw = {"creationflags": subprocess.CREATE_NEW_PROCESS_GROUP} if os.name == "nt" else {"start_new_session": True}
    with open(b / "log.txt", "w", encoding="utf-8") as log:
        p = subprocess.Popen(command(f"live/{name}", show, real, ["--box", b.as_posix()]), stdout=log, stderr=subprocess.STDOUT, stdin=subprocess.DEVNULL, cwd=REPO,
                             env=env(f"live/{name}"), **kw)
    t = time.time()
    while not (b / "ready").exists():
        if p.poll() is not None or time.time() - t > 60:
            print("não abriu:\n" + clean((b / "log.txt").read_text(encoding="utf-8", errors="replace"))[-2000:])
            return 1
        time.sleep(0.05)
    print(f"{name} aberto em {time.time() - t:.1f} s")
    return 0


def send(args):
    limit = float(take(args, "--timeout", "120"))
    name = args.pop(0) if len(args) > 1 else "live"
    if not alive(name):
        print(f"{name} não está aberto (dbg start {name})")
        return 1
    b = box_of(name)
    (b / "used").touch()
    mark = f"{time.time_ns()}"
    tmp = b / (mark + ".tmp")
    tmp.write_text("; ".join(args), encoding="utf-8")
    t = time.time()
    tmp.rename(b / (mark + ".cmd"))
    answer = b / (mark + ".ans")
    while not answer.exists():
        if time.time() - t > limit or not alive(name) and not answer.exists():
            print("sem resposta" if alive(name) else "o jogo fechou")
            return 1
        for _ in range(50):
            if answer.exists():
                break
            time.sleep(0.01)
    bad, _, said = answer.read_text(encoding="utf-8").partition("\n")
    answer.unlink()
    (b / "used").touch()
    print(said if said else "ok")
    print(f"({time.time() - t:.2f} s)")
    return 1 if int(bad) else 0


def stop(args):
    name = args[0] if args else "live"
    pid = alive(name)
    if not pid:
        print(f"{name} não está aberto")
        return 0
    (box_of(name) / "0.cmd").write_text("quit", encoding="utf-8")
    for _ in range(50):
        if not alive(name):
            print("fechado")
            return 0
        time.sleep(0.1)
    if os.name == "nt":
        subprocess.run(["taskkill", "/PID", str(pid), "/F"], capture_output=True)      # the game this tool started, by its number
    else:
        try:
            os.kill(pid, signal.SIGKILL)
        except ProcessLookupError:
            pass
    print("fechado à força")
    return 0


def check(args):
    files = [f for f in sorted((HERE / "checks").glob("*.txt")) if not args or any(a in f.stem for a in args)]
    if not files:
        print("nenhuma cena com esse nome em tools/debug/checks")
        return 1

    def one(f):
        text = "\n".join(s for s in f.read_text(encoding="utf-8").splitlines() if not s.strip().startswith("#"))
        code, said, secs = game(f"check/{f.stem}", text)
        bad = [s for s in said.splitlines() if re.search(r"ERRO |PROBLEMA |SCRIPT ERROR|Parse Error|textos com problema|^\s+(?:off_screen|overlap|clipped)", s)]
        if code != 0 and not bad:
            bad = [f"saída {code}"]
        print(f"{'ok   ' if code == 0 and not bad else 'FALHA'} {f.stem:<22} {secs:4.1f} s", *[f"        {b[:220]}" for b in bad[:8]], sep="\n", flush=True)
        return code == 0 and not bad
    t = time.time()
    with ThreadPoolExecutor(5) as pool:
        res = list(pool.map(one, files))
    print(f"{sum(res)} de {len(res)} em {time.time() - t:.0f} s")
    return 0 if all(res) else 1


def sheet(pics, path, width=360):
    """[(label, picture file)] side by side in one picture."""
    from PIL import Image, ImageDraw, ImageFont
    font = ImageFont.truetype("arial.ttf", 18)
    ims = []
    for label, p in pics:
        im = Image.open(p).convert("RGB")
        im = im.resize((width, round(im.height * width / im.width)))
        ims.append((label, im))
    cols = min(len(ims), 6)
    h = max(im.height for _, im in ims) + 28
    out = Image.new("RGB", (cols * (width + 8), -(-len(ims) // cols) * h), "#202020")
    draw = ImageDraw.Draw(out)
    for i, (label, im) in enumerate(ims):
        x, y = i % cols * (width + 8), i // cols * h
        draw.text((x + 4, y + 3), label, fill="white", font=font)
        out.paste(im, (x, y + 26))
    out.save(path)
    print(path)


def matrix(args):
    langs, texts, screens = (take(args, k, d).split(",") for k, d in (("--lang", "pt,en"), ("--text", "0,2"), ("--screen", "phone,tall")))
    cmds = "; ".join(args)
    combos = list(itertools.product(screens, langs, texts))

    def one(c):
        name = "matrix/" + "_".join(c)
        code, said, _ = game(name, f"screen {c[0]}; lang {c[1]}; text {c[2]}; {cmds}; shot pic; audit", show=True)
        return c, HOME / name / "pic.png", code, said
    with ThreadPoolExecutor(3) as pool:
        res = list(pool.map(one, combos))
    for c, _, code, said in res:
        lines = said.splitlines()
        at = next((i for i, s in enumerate(lines) if s.startswith("audit: ")), None)
        print(f"{' '.join(c)}: {'nada fora do lugar' if code == 0 else 'saída %s' % code}", *(lines[at:at + 8] if code != 0 and at is not None else []), sep="\n   ")
    pics = [(" ".join(c), p) for c, p, _, _ in res if p.exists()]
    if pics:
        sheet(pics, HOME / "matrix.png")
    return 0 if all(r[2] == 0 for r in res) else 1


def compare(a, b, out=None):
    """How much of the picture changed (0..1), ignoring what the eye does not see. `out` = the new picture with the changes in red."""
    import numpy as np
    from PIL import Image, ImageFilter
    x, y = (Image.open(p).convert("RGB") for p in (a, b))
    if x.size != y.size:
        return 1.0
    soft = [np.asarray(i.filter(ImageFilter.GaussianBlur(2)), dtype=np.int16) for i in (x, y)]
    diff = np.abs(soft[0] - soft[1]).max(axis=2) > 24
    if out is not None:
        pic = np.asarray(y).copy() // 2
        pic[diff] = (255, 40, 40)
        Image.fromarray(pic).save(out)
    return float(diff.mean())


def diff(args):
    out = HOME / "diff.png"
    HOME.mkdir(parents=True, exist_ok=True)
    k = compare(args[0], args[1], out)
    print(f"{k * 100:.2f}% da imagem mudou: {out}")
    return 0


def golden(args):
    """Each line of golden.txt: NAME [limit in %] | COMMANDS. What moves by itself needs a larger limit."""
    mode = args.pop(0) if args and args[0] in ("save", "check") else "check"
    kept, new = HOME / "golden", HOME / "golden_new"
    kept.mkdir(parents=True, exist_ok=True)
    new.mkdir(parents=True, exist_ok=True)
    jobs = []
    for s in (HERE / "golden.txt").read_text(encoding="utf-8").splitlines():
        if "|" in s and not s.startswith("#"):
            head, cmds = s.split("|", 1)
            name, *lim = head.split()
            if not args or any(a in name for a in args):
                jobs.append((name, float(lim[0]) if lim else 1.0, cmds.strip()))

    def one(j):
        name, lim, cmds = j
        code, said, _ = game(f"golden_run/{name}", f"seed 7; lang pt; {cmds}; shot pic", show=True)
        pic = HOME / "golden_run" / name / "pic.png"
        if code != 0 or not pic.exists():
            return name, None, f"não abriu ({code}) " + " ".join(re.findall(r"(?:ERRO|PROBLEMA).*", said))[:200]
        to = (kept if mode == "save" else new) / f"{name}.png"
        shutil.copyfile(pic, to)
        if mode == "save":
            return name, True, "guardada"
        if not (kept / f"{name}.png").exists():
            return name, None, "sem imagem guardada (golden save)"
        k = compare(kept / f"{name}.png", to, new / f"{name}_diff.png") * 100
        return name, k <= lim, f"{k:.2f}% mudou (limite {lim}%)"
    with ThreadPoolExecutor(3) as pool:
        res = list(pool.map(one, jobs))
    for name, ok, text in res:
        print(f"{'ok   ' if ok else 'MUDOU' if ok is False else 'FALHA'} {name:<18} {text}")
    bad = [n for n, ok, _ in res if ok is False]
    if bad:
        sheet([(f"{n} {k}", p) for n in bad for k, p in (("antes", kept / f"{n}.png"), ("agora", new / f"{n}.png"), ("diferença", new / f"{n}_diff.png"))], HOME / "golden.png")
    return 0 if all(r[1] for r in res) else 1


def fuzz(args):
    games, seed, monkey = int(take(args, "--games", "4")), int(take(args, "--seed", str(int(time.time()) % 90000))), flag(args, "--monkey")
    secs = args[0] if args else "120"

    def one(i):
        s = seed + i * 1000
        return s, game(f"fuzz/{i}", (f"profile {['mid', 'max'][i % 2]}; monkey {secs} {s}" if monkey else f"fuzz {secs} {s}"), timeout=1800)
    t = time.time()
    with ThreadPoolExecutor(games) as pool:
        res = list(pool.map(one, range(games)))
    seen = {}
    for s, (code, said, _) in res:
        lines = [x for x in said.splitlines() if x.startswith("PROBLEMA") or "ERRO " in x]
        if code not in (0, 1):
            lines.append(f"PROBLEMA saída {code} (semente {s})")
        for x in lines:
            k = re.sub(r"\{.*?\}|<.*?>|\[.*?\]|\d+", "", x)
            seen.setdefault(k, []).append(x)
    print("\n".join(m.group(0) for _, (_, said, _) in res if (m := re.search(r"\d+ (?:partidas|toques)\b.*", said))))
    print(f"{games} jogos, um de cada vez, {float(secs):.0f} s de jogo cada, em {time.time() - t:.0f} s")
    for k, xs in seen.items():
        print(f"\n{len(xs)}x {xs[0]}")
    return 1 if seen else 0


def helped(args):
    if not args:
        print(__doc__)
    print(game("run", "help " + " ".join(args))[1])
    return 0


def main():
    sys.stdout.reconfigure(encoding="utf-8")
    args = sys.argv[1:]
    if not args:
        print(__doc__)
        return 0
    cmd = args.pop(0)
    if cmd == "test":
        import suite
        return suite.run(args)
    if cmd == "pillars":
        import pillars
        return pillars.run(args, sys.modules[__name__])
    known = {"play": play, "run": run, "start": start, "send": send, "stop": stop, "check": check, "matrix": matrix, "golden": golden, "diff": diff, "fuzz": fuzz, "script": script, "import": import_new, "help": helped}
    if cmd not in known:
        print(__doc__)
        return 1
    return known[cmd](args)


if __name__ == "__main__":
    sys.exit(main())
