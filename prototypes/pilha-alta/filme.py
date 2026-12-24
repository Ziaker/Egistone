"""Films and pictures of the "tall tower" options in the real game (filme.gd), in the queue of tools/debug: one game at a time on the whole computer.
  python prototypes/pilha-alta/filme.py JOBS.json [NAME ...]           one mp4 per job, with the sound of the game
  python prototypes/pilha-alta/filme.py JOBS.json --fotos [NAME ...]   pictures only: the window may take any size
Everything goes to captures/debug/pilha-alta/. The player's save is never opened."""
import json, os, re, subprocess, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "tools" / "debug"))
import engine  # noqa: E402
from turn import turn  # noqa: E402

sys.stdout.reconfigure(encoding="utf-8", errors="replace")
OUT = ROOT / "captures" / "debug" / "pilha-alta"
FPS = 60
photos = "--fotos" in sys.argv
extra = [a for a in sys.argv[1:] if a.startswith("--") and a != "--fotos"]          # --pillar=ra, --map=nilo ... go to the game
args = [a for a in sys.argv[1:] if not a.startswith("--")]
jobs = [j for j in json.loads(Path(args[0]).read_text("utf-8")) if len(args) == 1 or j["out"] in args[1:]]
(OUT / "appdata").mkdir(parents=True, exist_ok=True)
for j in jobs:
    j["stills"] = [[a, str(OUT / b)] for a, b in j.get("stills", [])]
    if not photos:
        j["reel"] = str(OUT / f"{j['out']}.mjpg")
plan, avi = OUT / f"plano_{os.getpid()}.json", OUT / f"filme_{os.getpid()}.avi"
plan.write_text(json.dumps(jobs), "utf-8")
cmd = [engine.exe(), "--path", str(ROOT), "--resolution", "720x1280", "--position", "4000,40", *([] if photos else ["--write-movie", str(avi)]),
       "--fixed-fps", str(FPS), "--disable-vsync", "-s", "res://prototypes/pilha-alta/filme.gd", "--", str(plan), "--no-countdown", "--no-loading", *extra]
with turn("filme da pilha alta", 700):
    try:
        log = engine.run(cmd, env=engine.user_env(OUT / "appdata"), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, cwd=ROOT, timeout=200).stdout.decode("utf-8", "replace")
    except subprocess.TimeoutExpired as e:
        log = (e.stdout or b"").decode("utf-8", "replace") + "\nERROR timeout"
for line in dict.fromkeys(log.splitlines()):
    if any(x in line for x in ("ERROR", "MARK", "ERRO", "PROBLEMA", "   at:")) and not any(x in line for x in ("leaked", "still in use", "ObjectDB", "cleanup")):
        print(line[:260])
if avi.exists():
    marks = {}
    for k, n, f in re.findall(r"MARK (start|end) (\S+) (\d+)", log):
        marks.setdefault(n, {})[k] = int(f)
    for n, q in marks.items():
        if "end" in q:
            a, b = q["start"] / FPS, q["end"] / FPS
            reel = OUT / f"{n}.mjpg"                  # the pictures from the game, the sound from the film of the engine
            subprocess.run(["ffmpeg", "-y", "-v", "error", "-f", "mjpeg", "-framerate", str(FPS), "-i", str(reel), "-ss", f"{a:.4f}", "-t", f"{b - a:.4f}", "-i", str(avi), "-map", "0:v", "-map", "1:a",
                            "-vf", "scale=out_color_matrix=bt709:out_range=tv,format=yuv420p", "-color_range", "tv", "-colorspace", "bt709", "-color_primaries", "bt709", "-color_trc", "bt709",
                            "-c:v", "libx264", "-threads", "4", "-preset", "medium", "-crf", "20", "-c:a", "aac", "-b:a", "128k", "-movflags", "+faststart", str(OUT / f"{n}.mp4")])
            reel.unlink()
            print(OUT / f"{n}.mp4", f"{b - a:.1f} s")
    avi.unlink()
plan.unlink()
