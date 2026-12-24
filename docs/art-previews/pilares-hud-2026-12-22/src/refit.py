"""Rebuild only the two figures from the preserved first edition of the HUD pillars.
In Blender open the first edition and run sculpt(). Use -- bake with the working
blend for the game exports and render passes. Finish after running paint_foot.py.
"""
from pathlib import Path
import sys,tempfile,importlib,json,math
import bpy as B,bmesh
from mathutils import Vector
H=Path(__file__).resolve().parent
D=B.data
P=H.parent
OUT=P/'esculturas'
TMP=Path(tempfile.gettempdir())/'egi-esculturas-23'
TMP.mkdir(exist_ok=True)
CANDIDATE=OUT/'estudo.blend'
sys.path.insert(0,str(H))
import kit,figures
importlib.reload(kit)
importlib.reload(figures)
pairs=['canopos','nilometro']
def group(n,s):
    return D.collections['Escultura • '+n+' '+s]
def game(n):
    return D.collections['Jogo • '+n]
def solo(c):
    for layer in B.context.view_layer.layer_collection.children:
        layer.exclude=layer.collection!=c
        layer.collection.hide_render=layer.exclude
    B.context.view_layer.update()

def save(fp):
    p=B.context.preferences.filepaths;v=p.save_version
    try:
        p.save_version=0
        B.ops.wm.save_as_mainfile(filepath=str(fp),compress=True)
    finally:p.save_version=v

def sculpt():
    assert Path(D.filepath).resolve() in (P/'pilares-hud.blend',OUT/'antes/pilares-hud.blend',CANDIDATE)
    assert not D.is_dirty or Path(D.filepath).resolve()==CANDIDATE
    if Path(D.filepath).resolve()!=CANDIDATE:save(CANDIDATE)
    for n in pairs:
        for s in 'LR':
            c=group(n,s)
            kit.COL=c;kit.SIDE=s
            for o in list(c.objects):
                if o.get('figure') or (n=='canopos' and o.name.split('.')[0] in ['leao','lingua']) or (n=='nilometro' and o.get('mat') in ['ra','olho']):
                    D.objects.remove(o,do_unlink=True)
            old=set(c.objects)
            if n=='canopos':figures.lion(-11.11)
            else:figures.frog(-11.13)
            for o in set(c.objects)-old:
                o['figure']=n
            print(n,s,len(set(c.objects)-old))
    solo(group('canopos','L'))
    save(CANDIDATE)

def cut(original):
    # The old figures and eyes are disconnected islands. Keep every other face unmodified.
    bm=bmesh.new();bm.from_mesh(original)
    todo=set(bm.verts);dead=[]
    while todo:
        stack=[todo.pop()];part=list(stack)
        while stack:
            a=stack.pop()
            for e in a.link_edges:
                b=e.other_vert(a)
                if b in todo:
                    part.append(b);todo.remove(b);stack.append(b)
        if min(v.co.z for v in part)>-11.14 and max(v.co.z for v in part)<-9.75 and min(v.co.y for v in part)<-.45:
            dead.extend(part)
    assert len(dead)>1600
    bmesh.ops.delete(bm,geom=dead,context='VERTS')
    return bm

def new_geometry(n,s,low):
    bm=cut(low.data)
    old_faces=len(bm.faces)
    solo(group(n,s))
    dg=B.context.evaluated_depsgraph_get()
    faces=bmesh.new()
    for o in group(n,s).objects:
        if not o.get('figure'):continue
        me=D.meshes.new_from_object(o.evaluated_get(dg));me.transform(o.matrix_world)
        faces.from_mesh(me);D.meshes.remove(me)
    bmesh.ops.triangulate(faces,faces=faces.faces[:])
    full=len(faces.faces)
    remove=[p for p in faces.faces if p.normal.y>.38]
    bmesh.ops.delete(faces,geom=remove,context='FACES')
    sculpt=D.meshes.new('animal');faces.to_mesh(sculpt);faces.free()
    tmp=D.objects.new('reduction',sculpt)
    group(n,s).objects.link(tmp)
    dec=tmp.modifiers.new('game','DECIMATE')
    dec.ratio=(9895-old_faces)/len(sculpt.polygons)
    assert 0<dec.ratio<1
    dg=B.context.evaluated_depsgraph_get()
    chunk=D.meshes.new_from_object(tmp.evaluated_get(dg))
    D.objects.remove(tmp,do_unlink=True);D.meshes.remove(sculpt)
    verts=[v.co.copy() for v in chunk.vertices]
    assert all(v.x<0 if s=='L' else v.x>6 for v in verts)
    assert max(v.z for v in verts)<-9.5
    bm.from_mesh(chunk);D.meshes.remove(chunk)
    mesh=D.meshes.new(low.name)
    bm.to_mesh(mesh);bm.free()
    while mesh.uv_layers:mesh.uv_layers.remove(mesh.uv_layers[0])
    uv=mesh.uv_layers.new(name='UVMap')
    for p in mesh.polygons:
        p.use_smooth=True
        for i in p.loop_indices:
            uv.data[i].uv=kit.uv_of(mesh.vertices[mesh.loops[i].vertex_index].co,s)
    prev=low.data
    mesh.materials.append(prev.materials[0])
    low.data=mesh
    if not prev.users:D.meshes.remove(prev)
    nt=len(mesh.loop_triangles)
    assert nt<=10000
    return dict(figure_sculpt=full,figure_tris=nt-old_faces,unchanged_tris=old_faces,pillar_tris=nt,pillar_vertices=len(mesh.vertices),top=max(v.z for v in verts),bottom=min(v.z for v in verts))

def bake():
    assert Path(D.filepath).resolve()==CANDIDATE
    data={}
    for n in pairs:
        for s in 'LR':
            name=n+'_'+s
            data[name]=new_geometry(n,s,D.objects['low_'+name])
            print(name,data[name],flush=True)
        solo(game(n))
        kit.export(n,OUT/'meshes'/(n+'.glb'))
    (OUT/'geometry.json').write_text(json.dumps(data,indent=2),encoding='utf8')
    solo(game('nilometro'))
    save(OUT/'malhas.blend')
    (TMP/'ids.json').write_text(json.dumps({m.name:m['pid'] for m in D.materials if m.get('pid')}))
    for n in pairs:
        for s in 'LR':
            c=group(n,s)
            solo(c)
            c.name=n+'_'+s
            kit.passes(n,s,TMP)
            c.name='Escultura • '+n+' '+s

if __name__=='__main__' and 'bake' in sys.argv:bake()

