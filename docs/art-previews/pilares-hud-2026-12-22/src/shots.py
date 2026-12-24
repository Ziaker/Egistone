"""Runs the real game with each prototype pillar pair and saves stills of every HUD state.
  python shots.py OUT "nilometro naos canopos" [extra probe args]"""
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
out = Path(sys.argv[1])
for p in sys.argv[2].split():
    r = subprocess.run([str(ROOT / 'Godot_v4.7.2-stable_win64.exe'), '--path', str(ROOT), '-s', 'res://prototypes/pilares-hud/probe.gd', '--',
                        '--fresh', f'--pil={p}', f'--out={out / p}', *sys.argv[3:]], capture_output=True, text=True, errors='replace', timeout=240)
    bad = [l for l in (r.stdout + r.stderr).splitlines() if 'ERROR' in l or 'error' in l.lower() or 'at:' in l]
    print(p, r.returncode, *bad[:14], sep='\n  ')
