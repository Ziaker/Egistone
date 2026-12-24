"""Real game stills of both pairs, runs in parallel (images only).   python shots.py OUT [anubis ra] """
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
out = Path(sys.argv[1]).resolve()
names = sys.argv[2:] or ['anubis', 'ra']


def go(job):
    p, *extra = job
    r = subprocess.run([str(ROOT / 'Godot_v4.7.2-stable_win64.exe'), '--path', str(ROOT), '--resolution', '720x1280', '-s', 'res://prototypes/pilares-deuses/capture.gd', '--',
                        '--fresh', f'--pil={p}', f'--out={out.as_posix()}', *extra], capture_output=True, text=True, errors='replace', timeout=115)
    t = (r.stdout + r.stderr).splitlines()
    return job, r.returncode, [l for l in t if any(w in l for w in ('SHOT', 'NAMES', 'TIMEOUT'))], [l for l in t if 'ERROR' in l or 'error' in l or ' at:' in l][:14]


jobs = []
for p in names:
    jobs += [(p, '--states=dia-carga,dia-prontas,dia-conquista,noite-conquista,dia-subir', '--names'), (p, '--states=alta-prontas,alta-conquista', '--tall')]
with ThreadPoolExecutor(2) as ex:
    for x in ex.map(go, jobs):
        print(*x, sep='\n  ')
