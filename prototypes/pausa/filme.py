"""Films and pictures of the pause options in the real game (filme.gd), in the queue of tools/debug: one game at a time on the whole computer.
  python prototypes/pausa/filme.py prototypes/pausa/filmes.json [NAME ...]           one mp4 per job, with the sound of the game
  python prototypes/pausa/filme.py prototypes/pausa/fotos.json --fotos [NAME ...]    pictures only: the window may take any size
Everything goes to captures/debug/pausa/. The player's save is never opened."""
import json, os, re, subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "debug"))
from turn import turn  # noqa: E402

sys.stdout.reconfigure(encoding="utf-8", errors="replace")
OUT = ROOT / "captures" / "debug" / "pausa"
FPS = 60
photos = "--fotos" in sys.argv
args = [a for a in sys.argv[1:] if a != "--fotos"]
jobs = [j for j in json.loads(Path(args[0]).read_text("utf-8")) if len(args) == 1 or j["out"] in args[1:]]
(OUT / "appdata").mkdir(parents=True, exist_ok=True)
for j in jobs:
    j["stills"] = [[a, str(OUT / b)] for a, b in j.get("stills", [])]
plan, avi = OUT / f"plano_{os.getpid()}.json", OUT / f"filme_{os.getpid()}.avi"
plan.write_text(json.dumps(jobs), "utf-8")
cmd = [str(ROOT / "Godot_v4.7.2-stable_win64.exe"), "--path", str(ROOT), "--resolution", "720x1280", "--position", "4000,40", *([] if photos else ["--write-movie", str(avi)]),
       "--fixed-fps", str(FPS), "--disable-vsync", "-s", "res://prototypes/pausa/filme.gd", "--", str(plan), "--no-countdown", "--no-loading"]
with turn("filme da pausa"):
    try:
        log = subprocess.run(cmd, env=dict(os.environ, APPDATA=str(OUT / "appdata")), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=240).stdout.decode("utf-8", "replace")
    except subprocess.TimeoutExpired as e:
        log = (e.stdout or b"").decode("utf-8", "replace") + "\nERROR timeout"
for line in dict.fromkeys(log.splitlines()):
    if any(x in line for x in ("ERROR", "MARK", "ERRO", "PROBLEMA", "   at:")) and not any(x in line for x in ("leaked", "still in use", "ObjectDB", "cleanup")):
        print(line[:240])
if avi.exists():
    marks = {}
    for k, n, f in re.findall(r"MARK (start|end) (\S+) (\d+)", log):
        marks.setdefault(n, {})[k] = int(f)
    for n, q in marks.items():
        if "end" in q:
            a, b = q["start"] / FPS, q["end"] / FPS
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", f"{a:.4f}", "-t", f"{b - a:.4f}", "-i", str(avi), "-c:v", "libx264", "-preset", "medium", "-crf", "21", "-pix_fmt", "yuv420p",
                            "-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart", str(OUT / f"{n}.mp4")])
            print(OUT / f"{n}.mp4", f"{b - a:.1f} s")
    avi.unlink()
plan.unlink()
