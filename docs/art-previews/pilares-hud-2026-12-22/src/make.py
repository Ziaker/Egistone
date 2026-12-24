"""Builds, exports and renders the painter's passes. Run inside Blender (MCP):
  import make; make.all()                      # everything
  make.all(('canopos',), build=False)          # passes only
"""
import importlib
import json
import tempfile
import time
from pathlib import Path

import bpy

import kit
import models

NAMES = ('nilometro', 'naos', 'canopos')
WORK = Path(tempfile.gettempdir()) / 'egi-pilares'
ASSETS = Path(__file__).resolve().parents[4] / 'prototypes' / 'pilares-hud' / 'assets'


def all(names=NAMES, passes=True):
    importlib.reload(kit)
    importlib.reload(models)
    WORK.mkdir(exist_ok=True)
    t = time.time()
    rep_file = WORK / 'tris.json'
    rep = json.loads(rep_file.read_text()) if rep_file.exists() else {}
    if tuple(names) == NAMES:
        kit.clean()
    for n in names:
        for s in 'LR':
            getattr(models, n)(s)
            _, high, low = kit.low(n, s)
            rep[f'{n}_{s}'] = {'escultura': high, 'jogo': low}
        kit.export(n, ASSETS / f'{n}.glb')
    rep_file.write_text(json.dumps(rep))
    (WORK / 'ids.json').write_text(json.dumps({m.name: m['pid'] for m in bpy.data.materials if 'pid' in m.keys()}))
    if passes:
        for n in names:
            for s in 'LR':
                kit.passes(n, s, WORK)
    print(json.dumps(rep), round(time.time() - t, 1), 's')
