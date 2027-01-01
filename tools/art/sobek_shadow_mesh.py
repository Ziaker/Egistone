"""The crocodile of the shadow of Tocaia, taken from the scene of the film the creator chose (docs/art-previews/tocaia-2026-12-30/cenas: dorso.py,
opt_Csom.py): same body, legs, plates and teeth, the eyes as holes. Writes a plain JSON for tools/art/sobek_shadow_mesh.gd, which saves the mesh.
python tools/art/sobek_shadow_mesh.py OUT.json"""
import json, math, os, sys
import numpy as np

class Vector:
    def __init__(s, v): s.v = np.array(list(v), float)
    def __iter__(s): return iter(s.v)
    def __getitem__(s, i): return s.v[i]
    def __add__(s, o): return Vector(s.v + np.array(list(o)))
    def __sub__(s, o): return Vector(s.v - np.array(list(o)))
    def __mul__(s, k): return Vector(s.v * k)
    x = property(lambda s: s.v[0]); y = property(lambda s: s.v[1]); z = property(lambda s: s.v[2])
    def normalized(s): return Vector(s.v / max(np.linalg.norm(s.v), 1e-9))

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
C = os.path.join(ROOT, "docs", "art-previews", "tocaia-2026-12-30", "cenas")
D = open(os.path.join(C, "dorso.py"), encoding="utf-8").read(); O = open(os.path.join(C, "opt_Csom.py"), encoding="utf-8").read()
L = 10.8
exec(D[D.index("def spl("):D.index("# ------------------------------------------------------------ motion")])
exec(D[D.index("# ------------------------------------------------------------ mesh"):D.index("def rigged(")])
exec(O[O.index("def eye_both("):O.index("def silhouette(")])
exec("def teeth_():\n" + D[D.index("    def cone("):D.index('    rigged(sc, "B_teeth"')])
out = []
for name, layer, make in (("body", 0.0, build_mesh), ("eyes", 3.5, eye_both), ("teeth", 2.0, teeth_)):
    V, FA, UV, WT = [], [], [], []
    make()
    tri = []
    for f in FA:
        for i in range(1, len(f) - 1): tri += [f[0], f[i + 1], f[i]]
    w = []
    for l in WT:
        l = sorted(l, key=lambda q: -q[1]); a = l[0]; b = l[1] if len(l) > 1 else (a[0], 0.0); w.append([a[0], b[0], a[1] / (a[1] + b[1]), layer])
    out.append({"name": name, "v": [[round(float(x), 4) for x in p] for p in V], "w": w, "i": tri}); print(name, len(V), len(tri) // 3)
json.dump(out, open(sys.argv[1], "w"))
