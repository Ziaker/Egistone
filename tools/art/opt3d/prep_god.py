"""Turns a Tripo HD god (millions of triangles) into a game asset under the 10,000-triangle cap:
decimate (UVs kept) -> bake the HD surface normals onto the low mesh -> export <name>_lo.glb with the
Tripo colour texture plus the baked normal map.
Run: blender -b --factory-startup -P prep_god.py -- <name> [max_tris]
"""
import os
import sys

import bpy

HERE = os.path.dirname(os.path.abspath(__file__))
GODS = os.path.join(HERE, "gods")
argv = sys.argv[sys.argv.index("--") + 1:]
NAME = argv[0]
MAX_TRIS = int(argv[1]) if len(argv) > 1 else 9800

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=os.path.join(GODS, f"{NAME}.glb"))
hi = next(o for o in bpy.data.objects if o.type == "MESH")
hi.name = "hi"
lo = hi.copy()
lo.data = hi.data.copy()
lo.name = f"{NAME}_lo"
bpy.context.scene.collection.objects.link(lo)
tris = sum(len(p.vertices) - 2 for p in lo.data.polygons)
dec = lo.modifiers.new("dec", "DECIMATE")
dec.ratio = MAX_TRIS / tris
dec.use_collapse_triangulate = True
bpy.context.view_layer.objects.active = lo
bpy.ops.object.modifier_apply(modifier="dec")
lo_tris = sum(len(p.vertices) - 2 for p in lo.data.polygons)
for p in lo.data.polygons:
    p.use_smooth = True
print("TRIS", NAME, tris, "->", lo_tris)

# bake HD normals onto the low mesh (tangent space), cage by small extrusion
sc = bpy.context.scene
sc.render.engine = "CYCLES"
sc.cycles.device = "CPU"
sc.cycles.samples = 1
img = bpy.data.images.new(f"{NAME}_normal", 2048, 2048, alpha=False)
img.colorspace_settings.name = "Non-Color"
mat = lo.data.materials[0].copy()
lo.data.materials[0] = mat
nt = mat.node_tree
tn = nt.nodes.new("ShaderNodeTexImage")
tn.image = img
nt.nodes.active = tn
for o in bpy.data.objects:
    o.select_set(False)
hi.select_set(True)
lo.select_set(True)
bpy.context.view_layer.objects.active = lo
bpy.ops.object.bake(type="NORMAL", use_selected_to_active=True, cage_extrusion=0.006, max_ray_distance=0.02,
                    margin=8)
img.filepath_raw = os.path.join(GODS, f"{NAME}_normal.png")
img.file_format = "PNG"
img.save()
# wire the normal map into the material for export
b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
nm = nt.nodes.new("ShaderNodeNormalMap")
nt.links.new(tn.outputs["Color"], nm.inputs["Color"])
nt.links.new(nm.outputs["Normal"], b.inputs["Normal"])
bpy.data.objects.remove(hi, do_unlink=True)
for o in bpy.data.objects:
    o.select_set(o == lo)
bpy.ops.export_scene.gltf(filepath=os.path.join(GODS, f"{NAME}_lo.glb"), use_selection=True,
                          export_format="GLB", export_image_format="AUTO")
print("DONE", NAME, lo_tris)
