"""Export a mummy option from its Blender prototype .blend to a Godot-ready GLB (mesh + armature + action).

blender -b docs/art-previews/mummy-block-2026-12-16/option1.blend -P tools/art/mummy_export_glb.py -- OUT.glb [TEX_DIR]
The procedural Blender cloth materials are replaced by baked seamless textures before exporting.
"""
import math
import os
import sys

import bpy

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out_path = os.path.abspath(argv[0])
tex_dir = os.path.abspath(argv[1]) if len(argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "mummy_src")

asset = next(c for c in bpy.data.collections if c.name.startswith("Mummy_"))
arm = next(o for o in asset.objects if o.type == 'ARMATURE')


def make_tex_mat(name, tex_path, rough=0.88, spec=0.3):
    m = bpy.data.materials.new(name + "_GLB")
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    img = bpy.data.images.load(tex_path)
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    if "Specular IOR Level" in bsdf.inputs:
        bsdf.inputs["Specular IOR Level"].default_value = spec
    return m


def flat_mat(name, base, rough=0.9, emission=None, emission_strength=0.0):
    m = bpy.data.materials.new(name + "_GLB")
    m.use_nodes = True
    bsdf = next(n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    bsdf.inputs["Base Color"].default_value = (*base, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    if emission is not None:
        bsdf.inputs["Emission Color"].default_value = (*emission, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission_strength
    return m


cloth_red = make_tex_mat("mummy_red", os.path.join(tex_dir, "abrigo_cloth_red.png"))
cloth_dark = make_tex_mat("mummy_dark", os.path.join(tex_dir, "abrigo_cloth_dark.png"))
cloth_bright = make_tex_mat("mummy_bright", os.path.join(tex_dir, "abrigo_cloth_bright.png"))
stone = flat_mat("mummy_stone", (0.07, 0.055, 0.045), 0.9)
dark = flat_mat("mummy_socket", (0.015, 0.01, 0.008), 0.95)
eye = flat_mat("mummy_eye", (0.9, 0.28, 0.05), 0.35, emission=(1.0, 0.42, 0.10), emission_strength=4.0)
mapping = {"LinenCarmine": cloth_red, "LinenOxblood": cloth_dark, "LinenVermilion": cloth_bright,
           "StoneBasalt": stone, "SocketDark": dark, "EyeEmber": eye}
for ob in asset.objects:
    if ob.type != 'MESH':
        continue
    mats = ob.data.materials
    for i in range(len(mats)):
        old = mats[i]
        if old is None:
            continue
        new = mapping.get(old.name.split(".")[0])
        if new is not None:
            mats[i] = new

bpy.ops.object.select_all(action='DESELECT')
for ob in asset.objects:
    ob.hide_set(False)
    ob.select_set(True)
bpy.context.view_layer.objects.active = arm
if arm.animation_data is None:
    arm.animation_data_create()
act = arm.animation_data.action
if act is None and bpy.data.actions:
    act = bpy.data.actions[0]
    arm.animation_data.action = act
sc = bpy.context.scene
if act is not None:
    fr = act.frame_range
    sc.frame_start = int(math.floor(fr[0]))
    sc.frame_end = int(math.ceil(fr[1]))
    sc.render.fps = 30
    sc.frame_set(sc.frame_start)
    print("ACTION", act.name, "frames", sc.frame_start, sc.frame_end)

os.makedirs(os.path.dirname(out_path), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=out_path, export_format='GLB', use_selection=True,
    export_animations=True, export_animation_mode='ACTIVE_ACTIONS', export_anim_single_armature=True,
    export_force_sampling=True, export_frame_range=True, export_anim_slide_to_zero=True,
    export_optimize_animation_size=False, export_apply=True, export_skins=True,
    export_yup=True, export_materials='EXPORT', export_image_format='AUTO')
print("EXPORTED", out_path, os.path.getsize(out_path))
