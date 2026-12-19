"""Apep's rock (the old dark "scale" stone) in Blender, headless: a real grey boulder (docs/art-references.md §12).
High-poly: a squashed icosphere broken by flat fracture planes (quarried facets), Voronoi lumps and fine grain.
Material: grey granite (speckled light/dark crystals, darker in the hollows, lighter on the edges).
Low-poly (< 4,000 tris) gets baked albedo, tangent normal and an fx map (r=g=0, b=ambient occlusion), the same
four files the other Egistones use, so the game swaps it in as stone_scale.*.
  blender -b --factory-startup -P tools/art/rock_blender.py -- bake <out_dir> [tris]
  blender -b --factory-startup -P tools/art/rock_blender.py -- preview <out.png>
"""
import math
import os
import random
import sys

import bmesh
import bpy
from mathutils import Vector

HX, HY, HZ = 0.47, 0.25, 0.46        # half extents: x width, y depth (front at -y), z height


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def build_rock(seed=5):
    rnd = random.Random(seed)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=6, radius=1.0)
    ob = bpy.context.active_object
    ob.name = "rock_hi"
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    for v in bm.verts:
        # superellipsoid: pushed toward a block so the rock fills its cell like the other stones
        q = [math.copysign(abs(c) ** 0.55, c) for c in v.co]
        v.co = Vector((q[0] * HX, q[1] * HY, q[2] * HZ))
    # fracture planes: flat quarried faces cut into the boulder
    for i in range(14):
        a = rnd.uniform(0, math.tau)
        e = rnd.uniform(-0.9, 0.9)
        n = Vector((math.cos(a) * math.cos(e), math.sin(a) * math.cos(e) * 0.6, math.sin(e))).normalized()
        if i < 2:
            n = Vector((rnd.uniform(-0.3, 0.3), -1.0, rnd.uniform(-0.3, 0.3))).normalized()   # front faces
        d = rnd.uniform(0.8, 0.92)
        co = Vector((n.x * HX * d, n.y * HY * d, n.z * HZ * d))
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        res = bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=n, clear_outer=True)
        edges = [g for g in res["geom_cut"] if isinstance(g, bmesh.types.BMEdge)]
        if edges:
            bmesh.ops.holes_fill(bm, edges=edges, sides=0)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()
    # even density for the displacement
    rm = ob.modifiers.new("remesh", "REMESH")
    rm.mode = "VOXEL"
    rm.voxel_size = 0.008
    bpy.ops.object.modifier_apply(modifier="remesh")
    lumps = bpy.data.textures.new("lumps", "VORONOI")
    lumps.noise_scale = 0.09
    lumps.distance_metric = "DISTANCE"
    d1 = ob.modifiers.new("lumps", "DISPLACE")
    d1.texture = lumps
    d1.strength = -0.014
    d1.texture_coords = "OBJECT"
    bpy.ops.object.modifier_apply(modifier="lumps")
    grain = bpy.data.textures.new("grain", "CLOUDS")
    grain.noise_scale = 0.025
    grain.noise_depth = 5
    d2 = ob.modifiers.new("grain", "DISPLACE")
    d2.texture = grain
    d2.strength = 0.014
    d2.texture_coords = "OBJECT"
    bpy.ops.object.modifier_apply(modifier="grain")
    bpy.ops.object.shade_smooth()
    return ob


def rock_material():
    m = bpy.data.materials.new("granite")
    m.use_nodes = True
    nt = m.node_tree
    for nd in list(nt.nodes):
        nt.nodes.remove(nd)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    bsdf.inputs["Roughness"].default_value = 0.85
    tc = nt.nodes.new("ShaderNodeTexCoord")
    # broad tone variation
    big = nt.nodes.new("ShaderNodeTexNoise")
    big.inputs["Scale"].default_value = 3.5
    big.inputs["Detail"].default_value = 4.0
    nt.links.new(tc.outputs["Object"], big.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.3
    ramp.color_ramp.elements[0].color = (0.09, 0.09, 0.088, 1)
    ramp.color_ramp.elements[1].position = 0.75
    ramp.color_ramp.elements[1].color = (0.24, 0.24, 0.235, 1)
    nt.links.new(big.outputs["Fac"], ramp.inputs["Fac"])
    # granite speckle: dark mica and light feldspar crystals
    spk = nt.nodes.new("ShaderNodeTexVoronoi")
    spk.inputs["Scale"].default_value = 120.0
    nt.links.new(tc.outputs["Object"], spk.inputs["Vector"])
    sramp = nt.nodes.new("ShaderNodeValToRGB")
    sramp.color_ramp.interpolation = "CONSTANT"
    sramp.color_ramp.elements[0].position = 0.0
    sramp.color_ramp.elements[0].color = (0.05, 0.05, 0.05, 1)
    sramp.color_ramp.elements[0].color = (0.3, 0.3, 0.3, 1)
    sramp.color_ramp.elements[1].position = 0.08
    sramp.color_ramp.elements[1].color = (0.5, 0.5, 0.5, 1)
    e = sramp.color_ramp.elements.new(0.93)
    e.color = (0.7, 0.69, 0.66, 1)
    nt.links.new(spk.outputs["Color"], sramp.inputs["Fac"])
    # speckle only on part of the surface (where the hash colour is extreme)
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "OVERLAY"
    mix.inputs["Factor"].default_value = 0.6
    nt.links.new(ramp.outputs["Color"], mix.inputs["A"])
    nt.links.new(sramp.outputs["Color"], mix.inputs["B"])
    # hollows darker, edges lighter (pointiness)
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    pr = nt.nodes.new("ShaderNodeMapRange")
    pr.inputs["From Min"].default_value = 0.45
    pr.inputs["From Max"].default_value = 0.56
    pr.inputs["To Min"].default_value = 0.62
    pr.inputs["To Max"].default_value = 1.25
    nt.links.new(geo.outputs["Pointiness"], pr.inputs["Value"])
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = "RGBA"
    mul.blend_type = "MULTIPLY"
    mul.inputs["Factor"].default_value = 1.0
    nt.links.new(mix.outputs["Result"], mul.inputs["A"])
    comb = nt.nodes.new("ShaderNodeCombineColor")
    for k in ("Red", "Green", "Blue"):
        nt.links.new(pr.outputs["Result"], comb.inputs[k])
    nt.links.new(comb.outputs["Color"], mul.inputs["B"])
    nt.links.new(mul.outputs["Result"], bsdf.inputs["Base Color"])
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    return m


def bake_img(lo, name, res, colorspace):
    img = bpy.data.images.new(name, res, res, alpha=False, float_buffer=False)
    img.colorspace_settings.name = colorspace
    nt = lo.data.materials[0].node_tree
    for nd in [nd for nd in nt.nodes if nd.type == "TEX_IMAGE"]:
        nt.nodes.remove(nd)
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.image = img
    nt.nodes.active = tn
    return img


def save(img, path):
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()


def bake(out_dir, tris=1800, res=512):
    os.makedirs(out_dir, exist_ok=True)
    reset()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 64
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.cage_extrusion = 0.04
    sc.render.bake.max_ray_distance = 0.1
    sc.render.bake.margin = 8
    hi = build_rock()
    hi.data.materials.append(rock_material())
    bpy.ops.object.select_all(action="DESELECT")
    hi.select_set(True)
    bpy.context.view_layer.objects.active = hi
    bpy.ops.object.duplicate()
    lo = bpy.context.active_object
    lo.name = "rock_lo"
    lo.data.materials.clear()
    lm = bpy.data.materials.new("rock_lo")
    lm.use_nodes = True
    lo.data.materials.append(lm)
    dec = lo.modifiers.new("dec", "DECIMATE")
    dec.ratio = tris / max(1, sum(len(p.vertices) - 2 for p in lo.data.polygons))
    bpy.ops.object.modifier_apply(modifier="dec")
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(60), island_margin=0.01)
    bpy.ops.object.mode_set(mode="OBJECT")
    bpy.ops.object.shade_smooth()
    hi.select_set(True)
    lo.select_set(True)
    bpy.context.view_layer.objects.active = lo
    img = bake_img(lo, "albedo", res, "sRGB")
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"})
    save(img, os.path.join(out_dir, "stone_scale_albedo.png"))
    img = bake_img(lo, "normal", res, "Non-Color")
    bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT")
    save(img, os.path.join(out_dir, "stone_scale_normal.png"))
    img = bake_img(lo, "ao", res, "Non-Color")
    bpy.ops.object.bake(type="AO")
    px = list(img.pixels)
    for i in range(0, len(px), 4):       # fx map: no glyph (r), no paint (g), ambient occlusion in blue
        ao = px[i]
        px[i], px[i + 1], px[i + 2] = 0.0, 0.0, ao
    img.pixels = px
    save(img, os.path.join(out_dir, "stone_scale_fx.png"))
    bpy.ops.object.select_all(action="DESELECT")
    lo.select_set(True)
    bpy.context.view_layer.objects.active = lo
    bpy.ops.wm.obj_export(filepath=os.path.join(out_dir, "stone_scale.obj"), export_selected_objects=True,
                          export_materials=False, export_uv=True, export_normals=True,
                          forward_axis="NEGATIVE_Z", up_axis="Y")
    print("baked rock", sum(len(p.vertices) - 2 for p in lo.data.polygons), "tris")


def preview(path):
    reset()
    hi = build_rock()
    hi.data.materials.append(rock_material())
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 48
    sc.render.resolution_x = sc.render.resolution_y = 512
    bpy.ops.object.camera_add(location=(0.6, -2.4, 0.5))
    cam = bpy.context.active_object
    cam.rotation_euler = (math.radians(80), 0, math.radians(14))
    sc.camera = cam
    bpy.ops.object.light_add(type="SUN", location=(2, -2, 3))
    bpy.context.active_object.data.energy = 4.0
    bpy.context.active_object.rotation_euler = (math.radians(45), math.radians(20), math.radians(30))
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.45, 0.4, 0.35, 1)
    sc.world = w
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["preview", "rock_preview.png"]
    if args[0] == "preview":
        preview(os.path.abspath(args[1]))
    else:
        bake(os.path.abspath(args[1]), int(args[2]) if len(args) > 2 else 1800)
