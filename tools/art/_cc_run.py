"""Runs tests/probe_card_choice.gd several times at once and prints what matters (card-choice prototypes, 2026-12-22).

python tools/art/_cc_run.py NAME ARGS [+ NAME ARGS ...]
NAME is a folder under captures/cc (pictures at rest and at the pick). "movie:NAME" records instead: every frame as f%08d.png at 30 fps and
the sound in sound.avi, then preview.mp4 with both ("movie60:NAME": 60 fps). Look at the motion with tools/art/_cc_sheet.py.
At most 3 games run at the same time on this computer, whoever starts them: the others wait for their turn.
"""
import msvcrt
import os
import re
import subprocess
import sys
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
EXE = REPO / "Godot_v4.7.2-stable_win64.exe"
CC = REPO / "captures" / "cc"
SLOTS = 3
PROBE = os.environ.get("CC_PROBE", "tests/probe_card_choice.gd")


def slot():
    """An open, locked file: one of the places to run a game. The system frees it if this program dies."""
    (CC / "_slots").mkdir(parents=True, exist_ok=True)
    while True:
        for i in range(SLOTS):
            f = open(CC / "_slots" / f"{i}.lock", "a+")
            try:
                f.seek(0)
                msvcrt.locking(f.fileno(), msvcrt.LK_NBLCK, 1)
                return f
            except OSError:
                f.close()
        time.sleep(0.5)


def run(job):
    name, *args = job
    kind, _, rest = name.partition(":")
    fps = {"movie": 30, "movie60": 60}.get(kind, 0)
    name = rest if fps else name
    out = CC / name
    out.mkdir(parents=True, exist_ok=True)
    cmd = [str(EXE), "--path", str(REPO)]
    if fps:
        for old in out.glob("f*.png"):
            old.unlink()
        cmd += ["--write-movie", str(out / "sound.avi"), "--fixed-fps", str(fps)]
    cmd += ["-s", "res://" + PROBE, "--", "--fresh", "--no-countdown", "--frames" if fps else "--stills", str(out)] + args
    place = slot()
    t0 = time.time()
    try:
        with open(out / "log.txt", "w", encoding="utf-8") as log:
            code = subprocess.run(cmd, stdout=log, stderr=subprocess.STDOUT, cwd=REPO, timeout=300).returncode
    except subprocess.TimeoutExpired:
        code = "TIMEOUT"
    finally:
        place.close()
    text = (out / "log.txt").read_text(encoding="utf-8", errors="replace").splitlines()
    keep = [s for s in text if re.search(r"mark |size |check |FAIL|ERROR|Parse Error|SCRIPT|^\s+at: (?!cleanup|clear)|\[\d\] ", s) and "resources still in use" not in s]
    pics = sorted(out.glob("f0*.png"))
    if pics:
        first = int(pics[0].stem[1:])
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-framerate", str(fps), "-start_number", str(first), "-i", str(out / "f%08d.png"),
                        "-ss", f"{first / fps:.4f}", "-i", str(out / "sound.avi"), "-map", "0:v", "-map", "1:a", "-shortest", "-c:v", "libx264",
                        "-crf", "17", "-preset", "veryfast", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k", str(out / "preview.mp4")], check=False)
    return f"== {name}: exit {code}, {time.time() - t0:.0f} s, {len(list(out.glob('*.png')))} pictures in captures/cc/{name}\n" + "\n".join(keep[:70])


if __name__ == "__main__":
    sys.stdout.reconfigure(encoding="utf-8")
    jobs, cur = [], []
    for a in sys.argv[1:] + ["+"]:
        if a == "+":
            jobs += [cur] if cur else []
            cur = []
        else:
            cur.append(a)
    with ThreadPoolExecutor(len(jobs) or 1) as pool:
        for text in pool.map(run, jobs):
            print(text)
