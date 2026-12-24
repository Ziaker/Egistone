"""Run inside Blender (MCP): import make; make.all()  -> sculpts, game meshes, GLBs and the painter's passes."""
import importlib
import json
import tempfile
import time
from pathlib import Path

import bpy

import gods
import kit

NAMES = ('anubis', 'ra')
WORK = Path(tempfile.gettempdir()) / 'egi-deuses'
ASSETS = Path(__file__).resolve().parents[4] / 'prototypes' / 'pilares-deuses' / 'assets'


def all(names=NAMES, passes=True, kinds=('normal', 'pos', 'ao', 'id')):
    importlib.reload(kit)
    importlib.reload(gods)
    WORK.mkdir(exist_ok=True)
    f = WORK / 'tris.json'
    rep = json.loads(f.read_text()) if f.exists() else {}
    t = time.time()
    for n in names:
        for s in 'LR':
            getattr(gods, n)(s)
            ob, hi, lo = kit.low(n, s)
            xs = [v.co.x for v in ob.data.vertices]
            zs = [v.co.z for v in ob.data.vertices]
            rep[f'{n}_{s}'] = dict(escultura=hi, jogo=lo, x=[round(min(xs), 4), round(max(xs), 4)], z=[round(min(zs), 3), round(max(zs), 3)])
            assert lo <= 10000 and (max(xs) < 0 if s == 'L' else min(xs) > 6), rep
        kit.export(n, ASSETS / f'{n}.glb')
    f.write_text(json.dumps(rep, indent=1))
    (WORK / 'ids.json').write_text(json.dumps({m.name: m['pid'] for m in bpy.data.materials if 'pid' in m.keys()}))
    if passes:
        for n in names:
            for s in 'LR':
                kit.passes(n, s, WORK, kinds)
    print(json.dumps(rep), round(time.time() - t, 1), 's')
