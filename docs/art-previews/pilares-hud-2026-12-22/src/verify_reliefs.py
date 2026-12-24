"""Compare the saved scene with the two exported pairs and the preceding edition."""
from pathlib import Path
import bpy as B, hashlib, struct, json, sys
from collections import Counter
HERE=Path(__file__).resolve().parent
P=HERE.parent
root=P.parents[2]
out=P/'esculturas'
assets=root/'prototypes/pilares-hud/assets'
D=B.data
assert Path(D.filepath)==P/'pilares-hud.blend'
def digest(a):return hashlib.sha256(a).digest()
def vertices(o):
    return Counter(tuple(round(c,5) for c in v.co) for v in o.data.vertices if v.co.z>=-9.5)
prev={}
with D.libraries.load(str(out/'antes/pilares-hud.blend')) as (src,dst):
    keys=[k for k in src.objects if k.startswith('low_')]
    dst.objects=keys.copy()
prev.update(zip(keys,dst.objects))
for n in ('nilometro','canopos','naos'):
    fn=n+'_albedo.png'
    assert digest(D.images[fn].packed_file.data)==digest((assets/fn).read_bytes())
    if n!='naos':
        data=(assets/(n+'.glb')).read_bytes()
        size=struct.unpack_from('<I',data,12)[0];g=json.loads(data[20:20+size])
        assert len(g['meshes'])==2
        for obj in g['meshes']:
            assert sum(g['accessors'][part['indices']]['count']//3 for part in obj['primitives'])==9894
    for side in 'LR':
        nm='low_'+n+'_'+side
        assert vertices(prev[nm])==vertices(D.objects[nm]),nm
        if n=='naos':assert all(a.co==b.co for a,b in zip(prev[nm].data.vertices,D.objects[nm].data.vertices))
    print(n,'OK',flush=True)

