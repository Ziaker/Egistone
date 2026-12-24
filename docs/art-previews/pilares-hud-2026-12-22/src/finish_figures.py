"""Pack projected reliefs in the HUD scene and provide a dedicated two-sculpt Blender file."""
import sys,math,hashlib
from pathlib import Path
import bpy as B
from mathutils import Vector
sys.path.insert(0,str(Path(__file__).parent))
from refit import OUT, P, save, D, game, solo, group, pairs
assert Path(D.filepath).resolve()==OUT/'malhas.blend'
def sha(f):return hashlib.sha256(f.read_bytes()).hexdigest()
for n in pairs:
    fn=n+'_albedo.png'
    old=D.images[fn];src=P.parents[2]/'prototypes'/'pilares-hud'/'assets'/fn
    assert sha(src)==sha(OUT/'meshes'/fn)
    im=D.images.load(str(src),check_existing=False)
    im.pack()
    old.user_remap(im);D.images.remove(old);im.name=fn
    assert sha(src)==hashlib.sha256(im.packed_file.data).hexdigest()
    print(fn,im.size[:],flush=True)
solo(game('nilometro'))
for c in D.collections:c.hide_render=False
for item in B.context.view_layer.objects:item.select_set(False)
B.context.view_layer.objects.active=None
sc=B.context.scene
sc.render.filepath='//media/'
for area in B.context.screen.areas if B.context.screen else []:
    if area.type=='VIEW_3D':area.spaces.active.shading.color_type='TEXTURE'
fp=P/'pilares-hud.blend'
assert not fp.exists() or sha(fp)==sha(OUT/'antes'/fp.name) or ((OUT/'stamp').exists() and sha(fp)==(OUT/'stamp').read_text())
save(fp)
(OUT/'stamp').write_text(sha(fp))
# A separate, editable study at full resolution. These collections have neutral clay
# materials to let direct light and the silhouettes show the carving from any angle.
study=D.scenes.new('Esculturas • Canopos e Nilômetro')
def material(label,rgb):
    m=D.materials.new(label);m.use_nodes=True
    m.diffuse_color=(*rgb,1.)
    b=m.node_tree.nodes.get('Principled BSDF')
    b.inputs['Base Color'].default_value=m.diffuse_color;b.inputs['Roughness'].default_value=.81
    return m
clay=material('Estudo em calcário',(.67,.485,.31))
base=material('Fundo de ateliê',(.041,.038,.059))
for n in pairs:
    lion=n=='canopos'
    c=D.collections.new('Leão • Canopos' if lion else 'Sapo • Nilômetro')
    study.collection.children.link(c)
    parent=D.objects.new('Leão' if lion else 'Sapo',None)
    c.objects.link(parent)
    parent.location=(-.81 if lion else .81,0,0)
    parent.rotation_euler.z=.44 if lion else -.44
    parent.empty_display_size=.055
    for ob in group(n,'L').objects:
        if not ob.get('figure'):continue
        o=ob.copy();o.data=ob.data.copy()
        o.data.materials.clear();o.data.materials.append(clay)
        c.objects.link(o);o.parent=parent
        o.location=(0,.588,11.094 if lion else 11.116)
        o.name=ob.name+' • estudo'
stage=D.collections.new('Ateliê • câmera e luz')
study.collection.children.link(stage)
me=D.meshes.new('Chão')
me.from_pydata([(-150,-150,0),(150,-150,0),(150,150,0),(-150,150,0)],[],[(0,1,2,3)])
me.materials.append(base)
stage.objects.link(D.objects.new('Chão',me))
cam=D.objects.new('Detalhe',D.cameras.new('Retrato das bases'))
stage.objects.link(cam)
cam.location=(0,-6.85,2.82);cam.data.lens=75
cam.rotation_euler=(Vector((0,0,.74))-cam.location).to_track_quat('-Z','Y').to_euler()
study.camera=cam
w=D.worlds.new('Ardósia');w.color=(.089,.081,.123);study.world=w
for name,pos,en,c,size in [('Sol filtrado',(-3.4,-3.1,4.4),405,(1,.87,.68),2.56),('Preenchimento',(3.0,-2,2.2),182,(.64,.79,1),2.96),('Recorte',(1,2.2,2.4),292,(1,.74,.51),1.4)]:
    data=D.lights.new(name,'AREA');data.energy=en;data.shape='DISK';data.size=size;data.color=c
    light=D.objects.new(name,data);stage.objects.link(light);light.location=pos
    light.rotation_euler=(Vector((0,0,.61))-light.location).to_track_quat('-Z','Y').to_euler()
B.context.window.scene=study
D.scenes.remove(sc)
B.ops.outliner.orphans_purge(do_recursive=True)
study.render.engine='CYCLES';study.cycles.samples=16;study.cycles.max_bounces=3
study.cycles.use_denoising=True;study.cycles.device='CPU'
study.render.resolution_x=1540;study.render.resolution_y=930;study.render.resolution_percentage=100
study.render.filepath='//media/esculturas.png'
for area in B.context.screen.areas if B.context.screen else []:
    if area.type=='VIEW_3D':
        sp=area.spaces.active
        sp.region_3d.view_perspective='CAMERA'
        sp.overlay.show_overlays=False;sp.shading.type='SOLID';sp.shading.color_type='MATERIAL'
        sp.shading.show_cavity=True
save(OUT/'bichos.blend')
study.render.filepath=str(OUT/'media/esculturas.png')
B.ops.render.render(write_still=True,scene=study.name)

