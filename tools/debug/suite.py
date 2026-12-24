"""The test suite, fast: `python tools/debug/dbg.py test` (docs/debug-tools.md).

  dbg test                    every test whose files changed since it last passed (the others are kept from the cache)
  dbg test all                every test, cache ignored
  dbg test mummy sand         only the tests with these words in the name, cache ignored
  dbg test failed             only the ones that failed the last time
  dbg test list               what would run, and why
  --real (real clock for all)   --watch (runs again whenever a file is saved)   --repeat N (each one N times)

Only one game is open at a time on the whole computer (turn.py). Four things keep it short: the clock is stepped (--fixed-fps: a test that waits 20 s of game does not wait 20 s of life), the longest
tests start first, the largest is cut in pieces (a failure is seen sooner), and a test that passed is not run again until one of the files it can reach changes.
A new failure under the stepped clock is always run again on the real clock before it is called a failure.
"""
import ctypes
import hashlib
import json
import os
import re
import subprocess
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

import engine

REPO = Path(__file__).resolve().parents[2]
OUT = REPO / "captures" / "debug" / "tests"
BOOK = OUT / "book.json"
FPS = "60"
TIMEOUT = 600
## Read by every run whatever the test loads first: a change here runs everything again.
GLOBAL = ["project.godot"]
## Tests that read folders by themselves, so the files they name are not the files they depend on.
READS_ALL = {"test_export_paths", "test_text_layout"}
## Tests that can be cut (they take `--part i/n`): the pieces run at the same time.
PARTS = {"test_modifiers": 4}
REF = re.compile(r"""res://([^"'\s\)%\]]+)""")
CLASS = re.compile(r"^class_name\s+(\w+)", re.M)
WORD = re.compile(r"\b[A-Z]\w+\b")
BAD = re.compile(r"^\s*FAIL|SCRIPT ERROR|Parse Error|Compile Error")
DEAD = re.compile(r"Parse Error|Compile Error|Failed to load script|Nonexistent function 'new'")
CODE = {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres", ".godot"}


def free_mb():
    if os.name != "nt":
        for line in Path("/proc/meminfo").read_text(encoding="utf-8").splitlines():
            if line.startswith("MemAvailable:"):
                return int(line.split()[1]) / 1024
        return 0.0
    class Mem(ctypes.Structure):
        _fields_ = [("size", ctypes.c_ulong), ("load", ctypes.c_ulong)] + [(n, ctypes.c_ulonglong) for n in ("total", "free", "ptotal", "pfree", "vtotal", "vfree", "ext")]
    m = Mem()
    m.size = ctypes.sizeof(m)
    ctypes.windll.kernel32.GlobalMemoryStatusEx(ctypes.byref(m))
    return m.free / 1048576


_door = threading.Lock()


def room(need=400, limit=30):
    """Waits a little for free memory before the game opens. Only one is open at a time, so there is no other game whose memory is about to come
    back: after `limit` seconds it opens anyway. A game without a window takes about 210 MB, one with a window about 550."""
    with _door:
        t = time.time()
        said = False
        while free_mb() < need and time.time() - t < limit:
            if not said:
                print(f"(esperando memória: {free_mb():.0f} MB livres)", flush=True)
                said = True
            time.sleep(1)
        time.sleep(0.3)      # the game that just opened takes its memory before the next one looks


class Files:
    """What each file reaches: res:// paths, class names and autoloads, followed all the way down."""

    def __init__(self):
        self.text, self.sums, self.near = {}, {}, {}
        self.classes = {}
        for p in [*(REPO / "scripts").rglob("*.gd"), *(REPO / "tests").glob("*.gd"), *(REPO / "prototypes").rglob("*.gd")]:
            m = CLASS.search(self.read(p))
            if m:
                self.classes[m.group(1)] = p
        for name, path in re.findall(r'^(\w+)="\*?res://(.+?)"', (REPO / "project.godot").read_text(encoding="utf-8"), re.M):
            if path.endswith(".gd"):
                self.classes[name] = REPO / path
        self.autoloads = [self.classes[n] for n in ("Locale", "Data", "Save", "Settings", "Achievements", "Ads") if n in self.classes]

    def read(self, p):
        if p not in self.text:
            self.text[p] = p.read_text(encoding="utf-8", errors="replace")
        return self.text[p]

    def refs(self, p):
        if p in self.near:
            return self.near[p]
        out = set()
        if p.suffix in CODE:
            text = self.read(p)
            for r in REF.findall(text):
                q = REPO / r
                if q.is_file():
                    out.add(q)
                elif q.is_dir():
                    out.update(f for f in q.iterdir() if f.is_file())
                elif "%" in text and q.parent.is_dir() and q.parent != REPO:
                    out.update(f for f in q.parent.iterdir() if f.is_file())     # "res://.../stone_%s.png": any of the folder
            if p.suffix == ".gd":
                out.update(self.classes[w] for w in set(WORD.findall(text)) if w in self.classes)
        self.near[p] = {q for q in out if q.suffix not in (".import", ".uid")}
        return self.near[p]

    def reach(self, start):
        seen, todo = set(), [start, *self.autoloads, *(REPO / g for g in GLOBAL)]
        while todo:
            p = todo.pop()
            if p in seen:
                continue
            seen.add(p)
            if p.name != "project.godot":
                todo.extend(self.refs(p))
        return seen

    def sum(self, p):
        if p not in self.sums:
            st = p.stat()
            # pictures and sounds: size and time are enough; code by its contents, so touching a file runs nothing
            self.sums[p] = hashlib.sha1(p.read_bytes()).hexdigest() if p.suffix in CODE or p.suffix in (".csv", ".json", ".cfg") \
                else f"{st.st_size}-{st.st_mtime_ns}"
        return self.sums[p]

    def print_of(self, test):
        if test.stem in READS_ALL:
            deps = {p for d in ("scripts", "prototypes", "locale", "tests") for p in (REPO / d).rglob("*") if p.is_file() and "__pycache__" not in p.parts}
            deps |= {REPO / "export_presets.cfg", REPO / ".gitignore"}
        else:
            deps = self.reach(test)
        h = hashlib.sha1()
        for p in sorted(deps):
            h.update(f"{p.relative_to(REPO)}={self.sum(p)}\n".encode())
        return h.hexdigest(), len(deps)


def load_book():
    try:
        return json.loads(BOOK.read_text(encoding="utf-8"))
    except (OSError, ValueError):
        return {}


_lock = threading.Lock()


def note(book, name, **what):
    with _lock:
        book.setdefault(name, {}).update(what)
        tmp = BOOK.with_suffix(".tmp")
        tmp.write_text(json.dumps(book, indent=1, sort_keys=True), encoding="utf-8")
        os.replace(tmp, BOOK)


def watched(cmd, log, data, real):
    """Runs one test and watches over it. -> (exit code or why it was stopped, seconds)"""
    t = time.time()
    code, size, quiet = None, -1, t
    with open(log, "w", encoding="utf-8") as f:
        p = subprocess.Popen(cmd, stdout=f, stderr=subprocess.STDOUT, cwd=REPO, env=engine.user_env(data),
                             preexec_fn=engine.die_with_parent(), start_new_session=os.name != "nt")
        while code is None:
            try:
                code = p.wait(0.5)
            except subprocess.TimeoutExpired:
                now, long = time.time(), log.stat().st_size
                if long != size:
                    size, quiet = long, now
                # a script that did not load never reaches its quit(): 15 s without a word after such an error is enough to know
                dead = now - quiet > 15 and DEAD.search(log.read_text(encoding="utf-8", errors="replace"))
                # some waits never end on the stepped clock: silent for this long, it goes to the real one
                if dead or now - t > TIMEOUT or (not real and now - quiet > 90):
                    engine.kill_group(p)
                    p.wait()
                    code = "preso (script não carregou)" if dead else "TIMEOUT" if now - t > TIMEOUT else "sem dizer nada por 90 s"
    return code, time.time() - t


def godot(name, real, tag=""):
    """One test (or one piece of it: name@i.n) in its own user folder. -> (ok, seconds, last line, failures)"""
    log = OUT / f"{name}{tag}.log"
    data = OUT / "appdata" / (name + tag)
    name, _, piece = name.partition("@")
    data.mkdir(parents=True, exist_ok=True)
    cmd = [engine.exe(), "--headless", "--path", str(REPO)] + ([] if real else ["--fixed-fps", FPS]) + ["-s", f"res://tests/{name}.gd", "--", "--fresh"]
    if piece:
        cmd += ["--part", piece.replace(".", "/")]
    from turn import turn
    with turn(name):
        code, spent = watched(cmd, log, data, real)
    lines = log.read_text(encoding="utf-8", errors="replace").splitlines()
    bad = [s.strip()[:240] for s in lines if BAD.search(s)]
    last = next((s for s in reversed(lines) if "RESULT" in s), "")
    if code != 0 and not bad:
        # the engine crashed while closing, with every check already answered: shown, but it is not a failure of the rules
        if code in (3221225477, -11, 139) and re.search(r"\b0 fail", last):
            return True, spent, last.strip()[:70] + " (o Godot quebrou ao fechar)", []
        bad = [f"exit {code}"]
    return not bad, spent, last.strip()[:90], bad


def one(name, book, sums, real_all):
    was = book.get(name, {})
    real = real_all or bool(was.get("real"))
    ok, secs, last, bad = godot(name, real)
    note_real = real and not real_all
    again = ""
    known = set(was.get("known", []))
    if not ok and not real and not all(key(b) in known for b in bad):
        ok2, secs2, last2, bad2 = godot(name, True, "_real")
        if ok2:       # it measures the life clock: from now on it goes straight to it
            ok, last, bad, note_real, again = True, last2, [], True, f" (relógio real, {secs2:.0f} s)"
        else:
            last, bad = last2, bad2
        secs += secs2
    entry = {"ok": ok, "secs": round(secs, 1), "sum": sums.get(name, ""), "real": note_real, "bad": bad[:40]}
    note(book, name, **entry)
    fresh = [b for b in bad if key(b) not in known]
    state = "ok   " if ok else ("NOVO " if fresh else "velha")
    print(f"{state} {name:<26} {secs:5.0f} s  {last}{again}", *[f"        {b}" for b in (fresh or bad)[:8]], sep="\n", flush=True)
    return ok, bool(fresh)


def key(line):
    """A failure without its numbers: "254 violations" and "248 violations" are the same one."""
    return re.sub(r"[\d.]+", "#", line)[:120]


def names_of(words):
    every = sorted(p.stem for p in (REPO / "tests").glob("test_*.gd"))
    every = [n if n not in PARTS else f"{n}@{i}.{PARTS[n]}" for n in every for i in range(PARTS.get(n, 1))]
    return [n for n in every if not words or any(w in n for w in words)]


def script_of(name):
    return REPO / "tests" / f"{name.partition('@')[0]}.gd"


def run(args):
    OUT.mkdir(parents=True, exist_ok=True)
    jobs, real, watch, repeat, words = 1, False, False, 1, []
    it = iter(args)
    for a in it:
        if a == "--jobs":
            next(it)      # kept so that old commands still work: the queue opens one at a time
        elif a == "--repeat":
            repeat = int(next(it))
        elif a == "--real":
            real = True
        elif a == "--watch":
            watch = True
        else:
            words.append(a)
    while True:
        bad = once(words, jobs, real, repeat)
        if not watch:
            return 1 if bad else 0
        print("\nesperando um arquivo mudar (Ctrl+C sai)...", flush=True)
        before = stamp()
        while stamp() == before:
            time.sleep(0.7)
        time.sleep(0.4)


def stamp():
    return max((p.stat().st_mtime_ns for d in ("scripts", "tests", "locale") for p in (REPO / d).rglob("*") if p.suffix in CODE or p.suffix == ".csv"), default=0)


def once(words, jobs, real, repeat):
    t0 = time.time()
    book, files = load_book(), Files()
    mode = words[0] if words and words[0] in ("all", "failed", "list", "accept") else ""
    if mode == "accept":        # the failures of now become known ones: only new ones are shown as NOVO
        for n in names_of(words[1:]):
            if n in book:
                note(book, n, known=sorted({key(b) for b in book[n].get("bad", [])}))
        print("falhas de agora marcadas como conhecidas")
        return False
    todo = names_of([] if mode else words)
    if mode == "failed":
        todo = [n for n in todo if not book.get(n, {}).get("ok", True)]
    prints = {n: files.print_of(script_of(n)) for n in todo}
    sums = {n: s for n, (s, _) in prints.items()}
    def settled(e):      # it passed, or it fails only in what is already known
        return e.get("ok") or {key(b) for b in e.get("bad", [])} <= set(e.get("known", []))
    kept = [n for n in todo if n in book and settled(book[n]) and book[n].get("sum") == sums[n]] if mode == "list" or not words else []
    todo = [n for n in todo if n not in kept]
    todo.sort(key=lambda n: -book.get(n, {}).get("secs", 30))
    if mode == "list":
        for n in todo:
            print(f"roda   {n:<26} {book.get(n, {}).get('secs', '?')} s, alcança {prints[n][1]} arquivos")
        print(f"{len(todo)} rodariam, {len(kept)} ficam do cache")
        return False
    if repeat > 1:
        with ThreadPoolExecutor(jobs) as pool:
            got = list(pool.map(lambda j: (j[0], godot(j[0], real or bool(book.get(j[0], {}).get("real")), f"_r{j[1]}")), [(n, i) for n in todo for i in range(repeat)]))
        for n in todo:
            r = [g for m, g in got if m == n]
            print(f"{n}: {sum(g[0] for g in r)}/{len(r)} passaram", *sorted({b for g in r for b in g[3]})[:8], sep="\n        ")
        return not all(g[0] for _, g in got)
    with ThreadPoolExecutor(jobs) as pool:
        res = list(pool.map(lambda n: one(n, book, sums, real), todo))
    # a file saved in the middle of the run: what passed may have read the old one
    now = Files()
    for n, (ok, _) in zip(todo, res):
        if ok and now.print_of(script_of(n))[0] != sums[n]:
            note(book, n, sum="")
    good, fresh = sum(r[0] for r in res), [n for n, r in zip(todo, res) if r[1]]
    old = len(res) - good - len(fresh)
    same = sum(not book[n].get("ok") for n in kept)
    print(f"\n{good} passaram, {len(kept)} do cache{f" ({same} falhas conhecidas)" if same else ""}, {len(fresh)} falhas novas, {old} conhecidas; {time.time() - t0:.0f} s")
    if fresh:
        print("novas:", " ".join(fresh))
    return bool(fresh)
