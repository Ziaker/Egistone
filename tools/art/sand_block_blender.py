"""Negative sand block - three visual prototypes of the sand filter (Egistone, 2026-12-19).

Builds the three sand-filter ideas on the real game stones (stone_*.obj + albedo/fx textures):
  A "Véu de Areia"  - translucent sand dusting over the painted face, sand in the glyph grooves;
  B "Clepsidra"     - gilded channel frame around the face holding sand that drains in thirds;
  C "Crosta de Arenito" - rough sandstone crust chunks around the border, one breaks off per move.

Each option has a still scene (three blocks: 0, 1 and 2 moves) and a video scene (one block that
slides left/right on each move, wears the filter and crumbles into sand on the third move).

Conventions (blender-assembly skill): cubes size=2 with half extents, transforms applied at once,
bounds printed and verified.

Run inside Blender MCP:
    p = r'...\\tools\\art\\sand_block_blender.py'
    exec(compile(open(p, encoding='utf-8').read(), p, 'exec'), {'__file__': p, '__name__': 'sand_builder'})
    build_still('A'); build_video('A')
"""
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Euler

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(REPO, "docs", "art-previews", "bloco-areia-3-opcoes-2026-12-19")
STONE_DIR = os.path.join(REPO, "assets", "art", "stones")
FPS = 24
W = H = 640

# sand palette from prototypes/egistone/well_sand.gdshader (sRGB -> linear)
SAND_LIGHT = (0.814, 0.479, 0.212, 1.0)
SAND_DARK = (0.665, 0.351, 0.139, 1.0)
SAND_HI = (0.888, 0.571, 0.296, 1.0)
SANDSTONE_LIGHT = (0.68, 0.38, 0.15, 1.0)
SANDSTONE_DARK = (0.33, 0.15, 0.05, 1.0)
GROUND_COL = (0.085, 0.055, 0.032, 1.0)

_IMG_CACHE = {}


def load_img(name, colorspace="sRGB"):
    key = (name, colorspace)
    if key not in _IMG_CACHE:
        path = os.path.join(STONE_DIR, name)
        im = bpy.data.images.load(path, check_existing=True)
        try:
            im.colorspace_settings.name = colorspace
        except Exception:
            pass
        _IMG_CACHE[key] = im
    return _IMG_CACHE[key]


# ------------------------------------------------------------------ scene helpers

def clear_scene():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.cameras, bpy.data.lights, bpy.data.materials,
                 bpy.data.textures, bpy.data.curves):
        for b in list(coll):
            if b.users == 0:
                coll.remove(b)
    _IMG_CACHE.clear()


def activate(ob):
    bpy.ops.object.select_all(action='DESELECT')
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def apply_transforms(ob):
    activate(ob)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)


def bounds(ob):
    vs = [ob.matrix_world @ v.co for v in ob.data.vertices]
    return (min(v.x for v in vs), max(v.x for v in vs),
            min(v.y for v in vs), max(v.y for v in vs),
            min(v.z for v in vs), max(v.z for v in vs))


def print_bounds(ob):
    b = bounds(ob)
    print("BOUNDS %-26s x[%.3f %.3f] y[%.3f %.3f] z[%.3f %.3f]" % (ob.name, *b))
    return b


# ------------------------------------------------------------------ node helpers

def node_math(nt, op, a=None, b=None, c=None, clamp=False):
    n = nt.nodes.new("ShaderNodeMath")
    n.operation = op
    n.use_clamp = clamp
    for i, val in enumerate((a, b, c)):
        if val is None:
            continue
        if isinstance(val, (int, float)):
            n.inputs[i].default_value = val
        else:
            nt.links.new(val, n.inputs[i])
    return n.outputs[0]


def node_mix(nt, fac, col_a, col_b):
    n = nt.nodes.new("ShaderNodeMix")
    n.data_type = 'RGBA'
    n.blend_type = 'MIX'
    if isinstance(fac, (int, float)):
        n.inputs[0].default_value = fac
    else:
        nt.links.new(fac, n.inputs[0])
    for sock, val in ((6, col_a), (7, col_b)):
        if isinstance(val, tuple):
            n.inputs[sock].default_value = val
        else:
            nt.links.new(val, n.inputs[sock])
    return n.outputs[2]


def node_maprange(nt, val, fmin, fmax, tmin=0.0, tmax=1.0):
    n = nt.nodes.new("ShaderNodeMapRange")
    n.clamp = True
    nt.links.new(val, n.inputs["Value"])
    n.inputs["From Min"].default_value = fmin
    n.inputs["From Max"].default_value = fmax
    n.inputs["To Min"].default_value = tmin
    n.inputs["To Max"].default_value = tmax
    return n.outputs[0]


def node_noise(nt, vector, scale, detail=4.0, rough=0.6):
    n = nt.nodes.new("ShaderNodeTexNoise")
    if vector is not None:
        nt.links.new(vector, n.inputs["Vector"])
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = rough
    return n.outputs["Fac"]


def node_bump(nt, height, strength, distance, normal_in=None):
    n = nt.nodes.new("ShaderNodeBump")
    n.inputs["Strength"].default_value = strength
    n.inputs["Distance"].default_value = distance
    nt.links.new(height, n.inputs["Height"])
    if normal_in is not None:
        nt.links.new(normal_in, n.inputs["Normal"])
    return n.outputs["Normal"]


# ------------------------------------------------------------------ materials

def stone_material(kind):
    mat = bpy.data.materials.new("Stone_" + kind)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    alb = nt.nodes.new("ShaderNodeTexImage")
    alb.image = load_img("stone_%s_albedo.png" % kind)
    nrm = nt.nodes.new("ShaderNodeTexImage")
    nrm.image = load_img("stone_%s_normal.png" % kind, "Non-Color")
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = 0.7
    nt.links.new(nrm.outputs["Color"], nm.inputs["Color"])
    nt.links.new(nm.outputs["Normal"], bsdf.inputs["Normal"])
    nt.links.new(alb.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.72
    return mat


def sand_mound_material(name="SandMound"):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    uv = tc.outputs["UV"]
    n1 = node_noise(nt, uv, 7.0, 5.0, 0.65)
    n2 = node_noise(nt, uv, 60.0, 3.0, 0.7)
    col = node_mix(nt, n1, SAND_DARK, SAND_LIGHT)
    col = node_mix(nt, node_maprange(nt, n2, 0.55, 0.85, 0.0, 0.5), col, SAND_HI)
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.95
    bump = node_bump(nt, n2, 0.45, 0.012)
    nt.links.new(bump, bsdf.inputs["Normal"])
    return mat


def sandstone_material(name="SandstoneCrust"):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    obj = tc.outputs["Object"]
    n1 = node_noise(nt, obj, 5.5, 5.0, 0.62)
    n2 = node_noise(nt, obj, 34.0, 3.0, 0.7)
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'Z'
    nt.links.new(obj, wave.inputs["Vector"])
    wave.inputs["Scale"].default_value = 4.2
    wave.inputs["Distortion"].default_value = 3.2
    wave.inputs["Detail"].default_value = 2.0
    strata = node_mix(nt, 0.55, n1, wave.outputs["Fac"])
    col = node_mix(nt, strata, SANDSTONE_DARK, SANDSTONE_LIGHT)
    col = node_mix(nt, node_maprange(nt, n2, 0.58, 0.86, 0.0, 0.45), col, SAND_HI)
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.94
    h = node_math(nt, 'ADD', node_math(nt, 'MULTIPLY', wave.outputs["Fac"], 0.45), n2)
    bump = node_bump(nt, h, 0.65, 0.03)
    nt.links.new(bump, bsdf.inputs["Normal"])
    return mat


def sand_strip_material(name="SandStrip"):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    uv = tc.outputs["UV"]
    n1 = node_noise(nt, uv, 9.0, 4.0, 0.65)
    n2 = node_noise(nt, uv, 70.0, 2.0, 0.7)
    col = node_mix(nt, n1, SAND_LIGHT, SAND_HI)
    nt.links.new(col, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.92
    bump = node_bump(nt, n2, 0.5, 0.012)
    nt.links.new(bump, bsdf.inputs["Normal"])
    return mat


def frame_material():
    mat = bpy.data.materials.new("FrameBronze")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.032, 0.020, 0.013, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.45
    bsdf.inputs["Roughness"].default_value = 0.42
    return mat


def gold_material():
    mat = bpy.data.materials.new("GoldTrim")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    bsdf.inputs["Base Color"].default_value = (0.83, 0.55, 0.16, 1.0)
    bsdf.inputs["Metallic"].default_value = 0.9
    bsdf.inputs["Roughness"].default_value = 0.28
    return mat


# ------------------------------------------------------------------ geometry builders

def import_stone(kind, name, loc=(0, 0, 0), rot_z=0.0):
    bpy.ops.wm.obj_import(filepath=os.path.join(STONE_DIR, "stone_%s.obj" % kind))
    ob = bpy.context.selected_objects[0]
    ob.name = name
    # the OBJ arrives Y-up with an object rotation: bake it so the tile stands upright (x width, y depth, z height)
    activate(ob)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    ob.location = loc
    ob.rotation_euler = (0.0, 0.0, rot_z)
    ob.data.materials.clear()
    ob.data.materials.append(stone_material(kind))
    return ob


def make_box(name, half, loc, mat, bevel=0.0):
    bpy.ops.mesh.primitive_cube_add(size=2.0, location=loc)
    ob = bpy.context.active_object
    ob.name = name
    ob.scale = half
    apply_transforms(ob)
    if bevel > 0.0:
        mod = ob.modifiers.new("bev", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        activate(ob)
        bpy.ops.object.modifier_apply(modifier=mod.name)
    if mat is not None:
        ob.data.materials.append(mat)
    return ob


def make_mound(name, mat, width=0.9, depth=0.14, height=0.07, loc=(0, 0, 0), seed=1.0, nu=26, nv=8):
    """A small sand drift: grid displaced into a lumpy mound along its depth."""
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=nu, y_subdivisions=nv, size=1.0)
    ob = bpy.context.active_object
    ob.name = name
    for v in ob.data.vertices:
        u = v.co.x + 0.5      # 0..1 along width
        t = v.co.y + 0.5      # 0..1 along depth
        x = (u - 0.5) * width
        y = (t - 0.5) * depth
        prof = math.sin(math.pi * t) ** 0.75
        edge = math.sin(math.pi * u) ** 0.35
        lump = 0.72 + 0.20 * math.sin(u * 11.0 + seed) * math.sin(u * 4.1 + seed * 1.7) + 0.10 * math.sin(u * 27.0 + seed * 2.3)
        z = height * prof * edge * max(0.25, lump)
        v.co = Vector((x, y, z))
    ob.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    ob.location = loc
    return ob


def make_blob(name, mat, half=(0.5, 0.13, 0.08), loc=(0, 0, 0), seed=1.0, segs=28, rings=14):
    """A soft sand heap: noisy squashed sphere with a flattened underside."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segs, ring_count=rings, radius=1.0)
    ob = bpy.context.active_object
    ob.name = name
    for v in ob.data.vertices:
        p = v.co.copy()
        n = 1.0 + 0.11 * math.sin(p.x * 9.0 + seed) * math.cos(p.y * 7.0 + seed * 1.3) + 0.06 * math.sin(p.z * 13.0 + seed * 2.1)
        v.co = Vector((p.x * half[0] * n, p.y * half[1] * n, p.z * half[2] * n))
        if v.co.z < 0.0:
            v.co.z *= 0.22
    ob.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    ob.location = loc
    return ob


def make_crust_chunk(name, boxes, mat, loc=(0, 0, 0), seed=1.0):
    """Joined lumpy sandstone chunk built from half-extent boxes + bevel + subdiv + displace."""
    objs = []
    for i, (half, center) in enumerate(boxes):
        o = make_box("%s_%d" % (name, i), half, (loc[0] + center[0], loc[1] + center[1], loc[2] + center[2]), None, bevel=0.022)
        objs.append(o)
    bpy.ops.object.select_all(action='DESELECT')
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    if len(objs) > 1:
        bpy.ops.object.join()
    ob = bpy.context.active_object
    ob.name = name
    sub = ob.modifiers.new("sub", "SUBSURF")
    sub.subdivision_type = 'SIMPLE'
    sub.levels = 2
    sub.render_levels = 2
    tex = bpy.data.textures.new(name + "_noise", type='CLOUDS')
    tex.noise_scale = 0.16
    tex.noise_depth = 2
    disp = ob.modifiers.new("disp", "DISPLACE")
    disp.texture = tex
    disp.texture_coords = 'GLOBAL'
    disp.strength = 0.045
    disp.mid_level = 0.5
    activate(ob)
    bpy.ops.object.modifier_apply(modifier=sub.name)
    bpy.ops.object.modifier_apply(modifier=disp.name)
    bpy.ops.object.shade_smooth()
    ob.data.materials.append(mat)
    return ob


# ------------------------------------------------------------------ studio

def setup_studio(video=False):
    sc = bpy.context.scene
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x = W
    sc.render.resolution_y = H
    sc.render.resolution_percentage = 100
    sc.render.fps = FPS
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGB'
    sc.render.film_transparent = False
    sc.eevee.taa_render_samples = 24
    sc.view_settings.view_transform = 'Standard'
    sc.view_settings.look = 'None'

    # world
    w = bpy.data.worlds[0] if bpy.data.worlds else bpy.data.worlds.new("World")
    sc.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes["Background"]
    bg.inputs["Color"].default_value = (0.05, 0.036, 0.03, 1.0)
    bg.inputs["Strength"].default_value = 0.6

    # ground
    gm = bpy.data.materials.new("Ground")
    gm.use_nodes = True
    gb = gm.node_tree.nodes["Principled BSDF"]
    gb.inputs["Base Color"].default_value = GROUND_COL
    gb.inputs["Roughness"].default_value = 0.82
    gtex = gm.node_tree.nodes.new("ShaderNodeTexNoise")
    gtex.inputs["Scale"].default_value = 5.0
    gtex.inputs["Detail"].default_value = 5.0
    gbump = node_bump(gm.node_tree, gtex.outputs["Fac"], 0.25, 0.02)
    gm.node_tree.links.new(gbump, gb.inputs["Normal"])
    bpy.ops.mesh.primitive_plane_add(size=14.0, location=(0, 0, -0.522))
    gnd = bpy.context.active_object
    gnd.name = "Ground"
    gnd.data.materials.append(gm)

    # key: warm golden-hour sun from front-right-top
    bpy.ops.object.light_add(type='SUN', location=(3, -3, 5))
    sun = bpy.context.active_object
    sun.name = "KeySun"
    sun.data.energy = 2.05
    sun.data.color = (1.0, 0.86, 0.70)
    sun.data.angle = math.radians(8.0)
    sun.rotation_euler = Euler((math.radians(52), 0.0, math.radians(38)), 'XYZ')

    # fill: cool sky area from the left
    bpy.ops.object.light_add(type='AREA', location=(-3.0, -2.2, 1.4))
    fill = bpy.context.active_object
    fill.name = "FillCool"
    fill.data.energy = 42.0
    fill.data.size = 3.2
    fill.data.color = (0.68, 0.78, 1.0)
    fill.rotation_euler = (Vector((0, 0, 0.0)) - fill.location).to_track_quat('-Z', 'Y').to_euler()

    # rim: warm area from back-right
    bpy.ops.object.light_add(type='AREA', location=(2.6, 1.8, 1.6))
    rim = bpy.context.active_object
    rim.name = "RimWarm"
    rim.data.energy = 78.0
    rim.data.size = 2.4
    rim.data.color = (1.0, 0.66, 0.40)
    rim.rotation_euler = (Vector((0, 0, 0.1)) - rim.location).to_track_quat('-Z', 'Y').to_euler()

    # camera
    if video:
        cam_pos = Vector((0.0, -3.55, 0.74))
        target = Vector((0.0, 0.0, -0.05))
        lens = 55.0
    else:
        cam_pos = Vector((0.0, -4.75, 0.82))
        target = Vector((0.0, 0.0, -0.06))
        lens = 46.0
    bpy.ops.object.camera_add(location=cam_pos)
    cam = bpy.context.active_object
    cam.name = "Camera"
    cam.rotation_euler = (target - cam_pos).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens
    sc.camera = cam
    return sc


# ------------------------------------------------------------------ Option A: Veil

def veil_material(kind, wear=0.0, name=None):
    """Stone material with the sand veil filter mixed over the painted face (glyph grooves hold sand)."""
    mat = stone_material(kind)
    mat.name = name or ("Veil_" + kind)
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    albedo_out = None
    for l in list(nt.links):
        if l.to_node == bsdf and l.to_socket == bsdf.inputs["Base Color"]:
            albedo_out = l.from_socket
            nt.links.remove(l)
    normal_in = None
    for l in list(nt.links):
        if l.to_node == bsdf and l.to_socket == bsdf.inputs["Normal"]:
            normal_in = l.from_socket
            nt.links.remove(l)

    tc = nt.nodes.new("ShaderNodeTexCoord")
    uv = tc.outputs["UV"]
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(uv, sep.inputs[0])
    v = sep.outputs["Y"]

    n1 = node_noise(nt, uv, 7.0, 4.0, 0.62)
    n2 = node_noise(nt, uv, 64.0, 3.0, 0.7)
    n3 = node_noise(nt, uv, 150.0, 2.0, 0.6)
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'Y'
    nt.links.new(uv, wave.inputs["Vector"])
    wave.inputs["Scale"].default_value = 20.0
    wave.inputs["Distortion"].default_value = 4.6
    wave.inputs["Detail"].default_value = 2.0
    wave.inputs["Detail Scale"].default_value = 1.2
    ripple = wave.outputs["Fac"]

    wear_node = nt.nodes.new("ShaderNodeValue")
    wear_node.name = "Wear"
    wear_node.outputs[0].default_value = wear
    w = wear_node.outputs[0]

    # cut = 1.15 - wear * 1.32 ; mval = cut - v + (n1 - 0.5) * 0.42 ; mask = maprange(mval, -0.07, 0.09)
    cut = node_math(nt, 'SUBTRACT', 1.15, node_math(nt, 'MULTIPLY', w, 1.32))
    n1c = node_math(nt, 'MULTIPLY', node_math(nt, 'SUBTRACT', n1, 0.5), 0.42)
    mval = node_math(nt, 'ADD', node_math(nt, 'SUBTRACT', cut, v), n1c)
    mask = node_maprange(nt, mval, -0.07, 0.09)

    # glyph mask from fx texture (R)
    fx = nt.nodes.new("ShaderNodeTexImage")
    fx.image = load_img("stone_%s_fx.png" % kind, "Non-Color")
    sep_fx = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(fx.outputs["Color"], sep_fx.inputs[0])
    glyph = sep_fx.outputs[0]

    # edge weight: 0 at the face centre, 1 at the border (sand settles on the arrises and the foot)
    du = node_math(nt, 'ABSOLUTE', node_math(nt, 'SUBTRACT', sep.outputs["X"], 0.5))
    dv = node_math(nt, 'ABSOLUTE', node_math(nt, 'SUBTRACT', v, 0.5))
    edge = node_math(nt, 'MULTIPLY', node_math(nt, 'MAXIMUM', du, dv), 2.0)
    edge2 = node_math(nt, 'MULTIPLY', edge, edge)
    foot = node_math(nt, 'SUBTRACT', 1.0, v)
    # coverage = 0.13 + 0.42 * edge^2 + 0.15 * foot + (n1 - 0.5) * 0.32 + (ripple - 0.5) * 0.13 + (n3 - 0.5) * 0.15
    cov = node_math(nt, 'ADD', 0.13, node_math(nt, 'MULTIPLY', edge2, 0.42))
    cov = node_math(nt, 'ADD', cov, node_math(nt, 'MULTIPLY', foot, 0.15))
    cov = node_math(nt, 'ADD', cov, node_math(nt, 'MULTIPLY', node_math(nt, 'SUBTRACT', n1, 0.5), 0.32))
    cov = node_math(nt, 'ADD', cov, node_math(nt, 'MULTIPLY', node_math(nt, 'SUBTRACT', ripple, 0.5), 0.13))
    cov = node_math(nt, 'ADD', cov, node_math(nt, 'MULTIPLY', node_math(nt, 'SUBTRACT', n3, 0.5), 0.15), clamp=True)
    # keep the glyph readable: sand film thins over the painted glyph
    glyph_thin = node_math(nt, 'SUBTRACT', 1.0, node_math(nt, 'MULTIPLY', glyph, 0.60))
    fac = node_math(nt, 'MULTIPLY', node_math(nt, 'MULTIPLY', mask, cov), glyph_thin, clamp=True)
    fac = node_math(nt, 'MINIMUM', fac, 0.86)

    # sand colour: ripple crests catch fresh paler sand, troughs hold darker grains
    sand_mix = node_math(nt, 'ADD', node_math(nt, 'MULTIPLY', ripple, 0.62), node_math(nt, 'MULTIPLY', n1, 0.38), clamp=True)
    sand_col = node_mix(nt, sand_mix, SAND_DARK, SAND_LIGHT)
    sand_col = node_mix(nt, node_maprange(nt, n3, 0.6, 0.85, 0.0, 0.55), sand_col, SAND_HI)
    final_col = node_mix(nt, fac, albedo_out, sand_col)
    nt.links.new(final_col, bsdf.inputs["Base Color"])
    nt.links.new(node_math(nt, 'ADD', 0.72, node_math(nt, 'MULTIPLY', mask, 0.21)), bsdf.inputs["Roughness"])

    # grain + ripple bump chained after the normal map
    h = node_math(nt, 'ADD', node_math(nt, 'MULTIPLY', n2, 0.55), node_math(nt, 'MULTIPLY', ripple, 0.45))
    bump = node_bump(nt, h, 0.5, 0.018, normal_in)
    nt.links.new(bump, bsdf.inputs["Normal"])
    return mat, wear_node


def build_veil_block(name, kind, loc, wear, mound_mat, scale_drift=1.0, with_drifts=True):
    stone = import_stone(kind, name, loc)
    mat, wear_node = veil_material(kind, wear, "Veil_%s_%s" % (kind, name))
    stone.data.materials.clear()
    stone.data.materials.append(mat)
    out = {"stone": stone, "mat": mat, "wear_node": wear_node}
    if with_drifts:
        top = make_blob(name + "_driftTop", mound_mat, half=(0.50, 0.155, 0.095),
                        loc=(loc[0], loc[1] - 0.19, loc[2] + 0.485), seed=1.3)
        bot = make_blob(name + "_driftBot", mound_mat, half=(0.47, 0.13, 0.075),
                        loc=(loc[0], loc[1] - 0.28, loc[2] - 0.505), seed=2.1)
        top.scale = (0.6 + 0.4 * scale_drift, 0.5 + 0.5 * scale_drift, max(0.001, scale_drift))
        bot.scale = (0.6 + 0.4 * scale_drift, 0.5 + 0.5 * scale_drift, max(0.001, scale_drift * 0.85))
        out["top"] = top
        out["bot"] = bot
    return out


def build_veil_still():
    clear_scene()
    setup_studio(video=False)
    mound = sand_mound_material("SandMound_A")
    kinds = ["sun", "eye", "scarab"]
    wears = [0.0, 0.44, 0.72]
    drifts = [1.0, 0.62, 0.3]
    xs = [-1.18, 0.0, 1.18]
    for i in range(3):
        build_veil_block("VeilBlock%d" % i, kinds[i], (xs[i], 0.0, 0.0), wears[i], mound, drifts[i])
    bpy.context.scene.frame_set(1)


# ------------------------------------------------------------------ Option B: Clepsidra frame

def build_clepsidra_block(name, kind, loc, stage, mound_mat, frame_mat, gold_mat, sand_mat):
    """stage 0,1,2 = number of moves already done (3/3, 2/3, 1/3 sand in the side channels)."""
    stone = import_stone(kind, name, loc)
    x0, y0, z0 = loc
    ybar = y0 - 0.256
    # dark bronze frame bars (channel): outer half 0.505, bar 0.085, opening 0.42
    bars = [
        ("top", (0.505, 0.030, 0.0425), (x0, ybar, z0 + 0.4625)),
        ("bot", (0.505, 0.030, 0.0425), (x0, ybar, z0 - 0.4625)),
        ("left", (0.0425, 0.030, 0.420), (x0 - 0.4625, ybar, z0)),
        ("right", (0.0425, 0.030, 0.420), (x0 + 0.4625, ybar, z0)),
    ]
    for nm, half, c in bars:
        make_box("%s_bar_%s" % (name, nm), half, c, frame_mat, bevel=0.012)
    # gold trim on the inner rim of the opening
    trims = [
        ("top", (0.411, 0.012, 0.009), (x0, ybar - 0.034, z0 + 0.411)),
        ("bot", (0.411, 0.012, 0.009), (x0, ybar - 0.034, z0 - 0.411)),
        ("left", (0.009, 0.012, 0.402), (x0 - 0.411, ybar - 0.034, z0)),
        ("right", (0.009, 0.012, 0.402), (x0 + 0.411, ybar - 0.034, z0)),
    ]
    for nm, half, c in trims:
        make_box("%s_trim_%s" % (name, nm), half, c, gold_mat, bevel=0.004)
    ys = ybar - 0.036
    # sand strips in the channels (bright sand over the dark frame)
    top_sx = 1.0 if stage == 0 else 0.001
    side_sz = [1.0, 0.62, 0.30][max(0, min(2, stage))]
    top = make_box(name + "_sand_top", (0.414, 0.014, 0.028), (x0, ys, z0 + 0.4625), sand_mat, bevel=0.010)
    top.scale = (top_sx, 1.0, 1.0)
    bot = make_box(name + "_sand_bot", (0.414, 0.014, 0.028), (x0, ys, z0 - 0.4625), sand_mat, bevel=0.010)
    sides = []
    for sgn, nm in ((-1.0, "left"), (1.0, "right")):
        hh = 0.414
        ob = make_box("%s_sand_%s" % (name, nm), (0.028, 0.014, hh),
                      (x0 + sgn * 0.4625, ys, z0 - 0.414 + hh * side_sz), sand_mat, bevel=0.010)
        ob.scale = (1.0, 1.0, side_sz)
        sides.append(ob)
    # small reservoir heap on top of the block
    res_scale = 1.0 if stage == 0 else (0.45 if stage == 1 else 0.001)
    res = make_blob(name + "_reservoir", mound_mat, half=(0.36, 0.14, 0.065),
                    loc=(x0, y0 - 0.02, z0 + 0.492), seed=1.7)
    res.scale = (res_scale, res_scale, res_scale)
    # little sand heaps at the foot where the channel empties
    for sgn, nm in ((-1.0, "L"), (1.0, "R")):
        make_blob("%s_pile%s" % (name, nm), mound_mat, half=(0.15, 0.10, 0.05),
                  loc=(x0 + sgn * 0.31, y0 - 0.34, z0 - 0.505), seed=2.0 + sgn)
        make_box("%s_trickle%s" % (name, nm), (0.018, 0.012, 0.035), (x0 + sgn * 0.31, ys, z0 - 0.50), sand_mat)
    return {"stone": stone, "top": top, "bot": bot, "sides": sides, "res": res, "side_sz": side_sz}


def build_clepsidra_still():
    clear_scene()
    setup_studio(video=False)
    mound = sand_mound_material("SandMound_B")
    frame = frame_material()
    gold = gold_material()
    sand = sand_strip_material("SandChannel_B")
    kinds = ["sun", "eye", "scarab"]
    xs = [-1.18, 0.0, 1.18]
    for i in range(3):
        build_clepsidra_block("ClepBlock%d" % i, kinds[i], (xs[i], 0.0, 0.0), i, mound, frame, gold, sand)
    bpy.context.scene.frame_set(1)


# ------------------------------------------------------------------ Option C: Sandstone crust

def build_crust_block(name, kind, loc, stage, crust_mat, mound_mat):
    """stage 0,1,2 = chunks still attached: [T,L,RB], [L,RB], [RB]."""
    stone = import_stone(kind, name, loc)
    x0, y0, z0 = loc
    chunks = {}
    # T: top band
    chunks["T"] = make_crust_chunk(name + "_crustT", [((0.535, 0.275, 0.085), (0.0, 0.0, 0.445))], crust_mat, loc, seed=1.0)
    # L: left band
    chunks["L"] = make_crust_chunk(name + "_crustL", [((0.085, 0.275, 0.36), (-0.45, 0.0, 0.0))], crust_mat, loc, seed=2.0)
    # RB: right band + bottom band (one L-shaped chunk)
    chunks["RB"] = make_crust_chunk(name + "_crustRB", [
        ((0.085, 0.275, 0.36), (0.45, 0.0, 0.0)),
        ((0.365, 0.275, 0.085), (0.0, 0.0, -0.445)),
    ], crust_mat, loc, seed=3.0)
    # fallen chunks lying flat on the ground at the foot, clear of the block face
    fallen = []
    if stage >= 1:
        c = make_crust_chunk(name + "_fallenT", [((0.535, 0.275, 0.085), (0.0, 0.0, 0.0))], crust_mat, (x0 - 0.42, y0 - 0.86, z0 - 0.46), seed=1.0)
        c.rotation_euler = Euler((math.radians(90), math.radians(4), math.radians(14)), 'XYZ')
        c.scale = (0.82, 0.82, 0.82)
        fallen.append(c)
        chunks["T"].hide_render = True
    if stage >= 2:
        c = make_crust_chunk(name + "_fallenL", [((0.085, 0.275, 0.36), (0.0, 0.0, 0.0))], crust_mat, (x0 + 0.56, y0 - 0.80, z0 - 0.46), seed=2.0)
        c.rotation_euler = Euler((math.radians(90), math.radians(-6), math.radians(-28)), 'XYZ')
        c.scale = (0.82, 0.82, 0.82)
        fallen.append(c)
        chunks["L"].hide_render = True
    return {"stone": stone, "chunks": chunks, "fallen": fallen}


def build_crust_still():
    clear_scene()
    setup_studio(video=False)
    crust = sandstone_material("Crust_C")
    mound = sand_mound_material("SandMound_C")
    kinds = ["sun", "eye", "scarab"]
    xs = [-1.18, 0.0, 1.18]
    for i in range(3):
        build_crust_block("CrustBlock%d" % i, kinds[i], (xs[i], 0.0, 0.0), i, crust, mound)
    bpy.context.scene.frame_set(1)


# ------------------------------------------------------------------ video scenes (one block, 3 swaps, break)

FPS_T = {"m1a": 14, "m1b": 22, "m2a": 38, "m2b": 46, "m3a": 62, "m3b": 70,
         "brk": 74, "brk_end": 90, "end": 96}
X_L, X_R = -0.40, 0.40


def parent_keep(ob, parent):
    mw = ob.matrix_world.copy()
    ob.parent = parent
    ob.matrix_world = mw


def key_loc(ob, f, loc):
    ob.location = Vector(loc)
    ob.keyframe_insert(data_path="location", frame=f)


def key_scale(ob, f, s):
    ob.scale = Vector(s)
    ob.keyframe_insert(data_path="scale", frame=f)


def key_rot(ob, f, rot):
    ob.rotation_euler = Euler(rot, 'XYZ')
    ob.keyframe_insert(data_path="rotation_euler", frame=f)


def key_val(node, f, v):
    node.outputs[0].default_value = v
    node.outputs[0].keyframe_insert(data_path="default_value", frame=f)


def key_swap_path(ob, side=-1.0, lift=-0.10, hop=0.03):
    """Keyframes a swap path: left/right cells on the three moves; `side` -1 starts on the left."""
    t = FPS_T
    a = X_L if side < 0 else X_R
    b = X_R if side < 0 else X_L
    key_loc(ob, 1, (a, 0, 0))
    key_loc(ob, t["m1a"], (a, 0, 0))
    key_loc(ob, (t["m1a"] + t["m1b"]) // 2, ((a + b) * 0.5, lift, hop))
    key_loc(ob, t["m1b"], (b, 0, 0))
    key_loc(ob, t["m2a"], (b, 0, 0))
    key_loc(ob, (t["m2a"] + t["m2b"]) // 2, ((a + b) * 0.5, lift, hop))
    key_loc(ob, t["m2b"], (a, 0, 0))
    key_loc(ob, t["m3a"], (a, 0, 0))
    key_loc(ob, (t["m3a"] + t["m3b"]) // 2, ((a + b) * 0.5, lift, hop))
    key_loc(ob, t["m3b"], (b, 0, 0))


def key_swap_x_only(ob, side=-1.0, dy=0.0, z=0.0, stop_after=None):
    """x-only path (for attachments / chunks) with optional stop after a move (m1b, m2b, m3b)."""
    t = FPS_T
    a = X_L if side < 0 else X_R
    b = X_R if side < 0 else X_L
    pts = [(1, a), (t["m1a"], a), (t["m1b"], b), (t["m2a"], b), (t["m2b"], a), (t["m3a"], a), (t["m3b"], b)]
    for f, x in pts:
        key_loc(ob, f, (x, dy, z))
        if stop_after is not None and f >= t[stop_after]:
            break


def make_grains(prefix, mat, count, seed=3.0, radius=0.016):
    rng = random.Random(int(seed * 1000))
    out = []
    for i in range(count):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=radius * rng.uniform(0.65, 1.25))
        g = bpy.context.active_object
        g.name = "%s_%d" % (prefix, i)
        g.data.materials.append(mat)
        bpy.ops.object.shade_smooth()
        g.scale = (0.001, 0.001, 0.001)
        out.append(g)
    return out


def add_break_pile_and_grains(x_break, mound_mat, grain_mat, seed=5.0):
    """Pile blob + grains: grows while the block crumbles; returns (pile, grains)."""
    t = FPS_T
    pile = make_blob("BreakPile", mound_mat, half=(0.60, 0.46, 0.135), loc=(x_break, -0.04, -0.505), seed=seed)
    key_scale(pile, 1, (0.001, 0.001, 0.001))
    key_scale(pile, t["brk"] + 2, (0.001, 0.001, 0.001))
    key_scale(pile, t["brk_end"] - 4, (1.06, 1.06, 1.12))
    key_scale(pile, t["brk_end"], (1.0, 1.0, 1.0))
    rng = random.Random(int(seed * 777))
    grains = make_grains("BreakGrain", grain_mat, 26, seed=seed)
    for i, g in enumerate(grains):
        sx = x_break + rng.uniform(-0.42, 0.42)
        sy = rng.uniform(-0.34, -0.10)
        sz = rng.uniform(-0.10, 0.44)
        ex = x_break + rng.uniform(-0.62, 0.62)
        ey = rng.uniform(-0.52, -0.14)
        ez = rng.uniform(-0.50, -0.46)
        f0 = t["brk"] + rng.randint(0, 4)
        f1 = min(t["end"] - 2, f0 + rng.randint(8, 14))
        key_loc(g, 1, (sx, sy, sz))
        key_scale(g, 1, (0.001, 0.001, 0.001))
        key_loc(g, f0 - 1, (sx, sy, sz))
        key_scale(g, f0 - 1, (0.001, 0.001, 0.001))
        key_scale(g, f0, (1, 1, 1))
        key_loc(g, f0, (sx, sy, sz))
        key_loc(g, f1, (ex, ey, ez))
        key_scale(g, f1 + 1, (0.001, 0.001, 0.001))
    return pile, grains


def add_move_puffs(sand_mat, side=-1.0):
    """A few grains knocked loose on each swap."""
    t = FPS_T
    rng = random.Random(41)
    a = X_L if side < 0 else X_R
    b = X_R if side < 0 else X_L
    for mi, (fa, fb, x0, x1) in enumerate(((t["m1a"], t["m1b"], a, b), (t["m2a"], t["m2b"], b, a), (t["m3a"], t["m3b"], a, b))):
        for k in range(7):
            g = make_grains("Puff%d_%d" % (mi, k), sand_mat, 1, seed=mi * 10 + k, radius=0.013)[0]
            sx = x1 + rng.uniform(-0.38, 0.38)
            sy = rng.uniform(-0.30, -0.22)
            sz = rng.uniform(-0.42, 0.30)
            ex = sx + rng.uniform(-0.10, 0.10)
            ez = -0.505 + rng.uniform(0.0, 0.03)
            key_loc(g, 1, (sx, sy, sz))
            key_scale(g, 1, (0.001, 0.001, 0.001))
            key_loc(g, fb - 1, (sx, sy, sz))
            key_scale(g, fb - 1, (0.001, 0.001, 0.001))
            key_scale(g, fb, (1, 1, 1))
            key_loc(g, fb, (sx, sy, sz))
            key_loc(g, fb + 9, (ex, sy - 0.05, ez))
            key_scale(g, fb + 10, (0.001, 0.001, 0.001))


def animate_crumble(stone, x_break, grain_mat, mound_mat, seed=5.0):
    t = FPS_T
    key_scale(stone, 1, (1, 1, 1))
    key_scale(stone, t["brk"], (1, 1, 1))
    key_scale(stone, t["brk"] + 4, (1.04, 1.04, 0.86))
    key_scale(stone, t["brk_end"] - 2, (0.92, 0.92, 0.10))
    key_scale(stone, t["brk_end"], (0.001, 0.001, 0.001))
    key_loc(stone, t["brk"], (x_break, 0.0, 0.0))
    key_loc(stone, t["brk"] + 4, (x_break, 0.0, -0.02))
    key_loc(stone, t["brk_end"] - 2, (x_break, 0.0, -0.44))
    key_loc(stone, t["brk_end"], (x_break, 0.0, -0.47))
    add_break_pile_and_grains(x_break, mound_mat, grain_mat, seed)
    add_move_puffs(grain_mat, side=-1.0)


def build_video(opt):
    clear_scene()
    setup_studio(video=True)
    t = FPS_T
    mound = sand_mound_material("SandMound_V_" + opt)
    sand_mat = sand_strip_material("SandGrain_V_" + opt)
    # the normal neighbour block (gold pyramid): swaps with the sand block on every move
    neigh = import_stone("pyramid", "Neighbour", (X_R, 0, 0))
    key_swap_path(neigh, side=1.0, lift=0.05, hop=0.0)

    if opt == "A":
        d = build_veil_block("SandBlock", "sun", (X_L, 0.0, 0.0), 0.0, mound, 1.0)
        stone = d["stone"]
        parent_keep(d["top"], stone)
        parent_keep(d["bot"], stone)
        key_swap_path(stone, side=-1.0)
        # veil wear keys
        w = d["wear_node"]
        for f, v in ((1, 0.0), (t["m1a"], 0.0), (t["m1b"], 0.44), (t["m2a"], 0.44), (t["m2b"], 0.72), (t["m3a"], 0.72), (t["m3b"], 1.0), (t["end"], 1.0)):
            key_val(w, f, v)
        # drifts shrink with each move (local scale; parented to the block)
        for ob, base in ((d["top"], (1.0, 1.0, 1.0)), (d["bot"], (0.94, 0.925, 0.85))):
            key_scale(ob, 1, base)
            key_scale(ob, t["m1a"], base)
            key_scale(ob, t["m1b"], (base[0] * 0.86, base[1] * 0.78, base[2] * 0.62))
            key_scale(ob, t["m2a"], (base[0] * 0.86, base[1] * 0.78, base[2] * 0.62))
            key_scale(ob, t["m2b"], (base[0] * 0.72, base[1] * 0.55, base[2] * 0.30))
            key_scale(ob, t["m3a"], (base[0] * 0.72, base[1] * 0.55, base[2] * 0.30))
            key_scale(ob, t["m3b"], (base[0] * 0.5, base[1] * 0.3, 0.001))
        animate_crumble(stone, X_R, sand_mat, mound, seed=5.0)

    elif opt == "B":
        frame = frame_material()
        gold = gold_material()
        d = build_clepsidra_block("SandBlock", "sun", (X_L, 0.0, 0.0), 0, mound, frame, gold, sand_mat)
        stone = d["stone"]
        # parent every frame/sand/pile object to the block so they travel with it
        for ob in list(bpy.data.objects):
            if ob.name.startswith("SandBlock_") and ob is not stone:
                parent_keep(ob, stone)
        key_swap_path(stone, side=-1.0)
        top, res, sides = d["top"], d["res"], d["sides"]
        # top channel + reservoir empty on move 1
        for ob, base in ((top, (1.0, 1.0, 1.0)), (res, (1.0, 1.0, 1.0))):
            key_scale(ob, 1, base)
            key_scale(ob, t["m1a"], base)
            key_scale(ob, t["m1b"], (0.001, 1.0, 1.0) if ob is top else (0.45, 0.45, 0.45))
            key_scale(ob, t["m2b"], (0.001, 1.0, 1.0) if ob is top else (0.001, 0.001, 0.001))
        # side channels drain 1 -> 0.62 -> 0.30 -> 0 (bottom anchored)
        for ob in sides:
            base_loc = ob.location.copy()
            for f, sz in ((1, 1.0), (t["m1a"], 1.0), (t["m1b"], 0.62), (t["m2a"], 0.62), (t["m2b"], 0.30), (t["m3a"], 0.30), (t["m3b"], 0.001)):
                key_scale(ob, f, (1.0, 1.0, sz))
                key_loc(ob, f, (base_loc.x, base_loc.y, -0.414 + 0.414 * sz))
        animate_crumble(stone, X_R, sand_mat, mound, seed=5.0)

    elif opt == "C":
        crust = sandstone_material("Crust_V_C")
        d = build_crust_block("SandBlock", "sun", (X_L, 0.0, 0.0), 0, crust, mound)
        stone = d["stone"]
        chunks = d["chunks"]
        key_swap_path(stone, side=-1.0)
        # chunk T falls after move 1 (from X_R)
        T = chunks["T"]
        for f, x in ((1, X_L), (t["m1a"], X_L), (t["m1b"], X_R)):
            key_loc(T, f, (x, 0.0, 0.0))
        key_loc(T, t["m1b"] + 2, (X_R + 0.06, -0.10, 0.10))
        key_rot(T, t["m1b"], (0, 0, 0))
        key_rot(T, t["m1b"] + 2, (math.radians(-14), 0, math.radians(4)))
        key_loc(T, t["m1b"] + 12, (X_R - 0.46, -0.86, -0.455))
        key_rot(T, t["m1b"] + 12, (math.radians(90), 0, math.radians(12)))
        key_scale(T, t["m1b"] + 12, (0.82, 0.82, 0.82))
        key_loc(T, t["m1b"] + 15, (X_R - 0.47, -0.86, -0.43))
        key_loc(T, t["m1b"] + 19, (X_R - 0.46, -0.86, -0.455))
        # chunk L falls after move 2 (from X_L)
        L = chunks["L"]
        for f, x in ((1, X_L), (t["m1a"], X_L), (t["m1b"], X_R), (t["m2a"], X_R), (t["m2b"], X_L)):
            key_loc(L, f, (x, 0.0, 0.0))
        key_loc(L, t["m2b"] + 2, (X_L - 0.06, -0.10, 0.10))
        key_rot(L, t["m2b"], (0, 0, 0))
        key_rot(L, t["m2b"] + 2, (math.radians(-12), 0, math.radians(-5)))
        key_loc(L, t["m2b"] + 12, (X_L + 0.60, -0.82, -0.455))
        key_rot(L, t["m2b"] + 12, (math.radians(90), 0, math.radians(-26)))
        key_scale(L, t["m2b"] + 12, (0.82, 0.82, 0.82))
        key_loc(L, t["m2b"] + 15, (X_L + 0.61, -0.82, -0.43))
        key_loc(L, t["m2b"] + 19, (X_L + 0.60, -0.82, -0.455))
        # chunk RB follows all three moves then falls at the break
        RB = chunks["RB"]
        for f, x in ((1, X_L), (t["m1a"], X_L), (t["m1b"], X_R), (t["m2a"], X_R), (t["m2b"], X_L), (t["m3a"], X_L), (t["m3b"], X_R)):
            key_loc(RB, f, (x, 0.0, 0.0))
        key_loc(RB, t["brk"] + 1, (X_R + 0.10, -0.08, 0.08))
        key_rot(RB, t["brk"], (0, 0, 0))
        key_rot(RB, t["brk"] + 1, (math.radians(-16), 0, math.radians(5)))
        key_loc(RB, t["brk"] + 10, (X_R - 0.10, -0.94, -0.455))
        key_rot(RB, t["brk"] + 10, (math.radians(88), 0, math.radians(8)))
        key_scale(RB, t["brk"] + 10, (0.82, 0.82, 0.82))
        key_loc(RB, t["brk"] + 13, (X_R - 0.10, -0.94, -0.43))
        key_loc(RB, t["brk"] + 17, (X_R - 0.10, -0.94, -0.455))
        animate_crumble(stone, X_R, sand_mat, mound, seed=5.0)

    sc = bpy.context.scene
    sc.frame_start = 1
    sc.frame_end = t["end"]
    sc.frame_set(1)
    print("VIDEO BUILT", opt, "objects", len(bpy.data.objects))


BUILDERS = {
    "A": build_veil_still,
    "B": build_clepsidra_still,
    "C": build_crust_still,
}


def build_still(opt):
    BUILDERS[opt]()
    print("STILL BUILT", opt)


def save_blend(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=path)
    print("SAVED", path)


def render_still(path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    sc = bpy.context.scene
    sc.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path)


def render_frames(out_dir, f_start, f_end, prefix="f"):
    os.makedirs(out_dir, exist_ok=True)
    sc = bpy.context.scene
    sc.frame_start = f_start
    sc.frame_end = f_end
    sc.render.filepath = os.path.join(out_dir, prefix)
    sc.render.image_settings.file_format = 'PNG'
    bpy.ops.render.render(animation=True)
    print("FRAMES", f_start, f_end, out_dir)


def render_camera_look():
    print("objects:", len(bpy.data.objects))
