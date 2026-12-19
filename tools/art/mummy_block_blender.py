"""Red mummy block - three visual prototypes with living bandages (Egistone, 2026-12-16).

Builds three complete scenes (block + red linen wraps + rig + 4 s base action + studio)
in the running Blender (Blender MCP) or headless. Motion Lens then analyses/polishes the
action and picks the final action (see ml_process in the review JSON).

Conventions (blender-assembly skill):
- primitives built with size=2 / half extents, transforms applied immediately;
- every strip/part bounds measured and printed (verify_bounds / tri count);
- silhouette legibility first: the block reads as a wrapped red mummy tile.

Run inside Blender MCP:
    code = "p = r'...\\tools\\art\\mummy_block_blender.py'; exec(compile(open(p, encoding='utf-8').read(), p, 'exec'), {'__file__': p, '__name__': 'mummy_builder'})"
    build_option(1) / build_option(2) / build_option(3)
"""
import bpy
import bmesh
import math
import os
import random
from mathutils import Vector

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(REPO, "docs", "art-previews", "mummy-block-2026-12-16")
HX, HY, HZ = 0.46, 0.26, 0.46          # block half extents (x width, y depth, z height)
FPS = 30
LOOP_S = 4.0
LOOP_FRAMES = int(FPS * LOOP_S)        # 120 -> container loop with key 121 == key 1
TAU = math.tau


# ------------------------------------------------------------------ small math helpers

def smoothstep(a, b, x):
    if a == b:
        return 0.0 if x < a else 1.0
    t = max(0.0, min(1.0, (x - a) / (b - a)))
    return t * t * (3.0 - 2.0 * t)


def lerp(a, b, t):
    return a + (b - a) * t


def bezier(p0, p1, p2, p3, s):
    u = 1.0 - s
    return p0 * (u * u * u) + p1 * (3 * u * u * s) + p2 * (3 * u * s * s) + p3 * (s * s * s)


def alert_env(t):
    """4 s loop: calm 0-1.75 s, rises by ~2.3 s (the game shakes from second 2), settles at 4 s."""
    t = t % LOOP_S
    if t < 1.75:
        return 0.32
    if t < 2.35:
        return 0.32 + 0.68 * smoothstep(1.75, 2.35, t)
    if t < 3.70:
        return 1.0
    return 0.32 + 0.68 * (1.0 - smoothstep(3.70, 4.0, t))


# ------------------------------------------------------------------ scene reset / collection

def clear_scene():
    """Manual clean-up (never read_factory_settings while the MCP server lives in this Blender)."""
    if bpy.context.object and bpy.context.object.mode != 'OBJECT':
        try:
            bpy.ops.object.mode_set(mode='OBJECT')
        except Exception:
            pass
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for coll in list(bpy.data.collections):
        bpy.data.collections.remove(coll)
    for block in (bpy.data.meshes, bpy.data.armatures, bpy.data.cameras, bpy.data.lights, bpy.data.materials,
                  bpy.data.images, bpy.data.textures, bpy.data.worlds):
        for item in list(block):
            if item.users == 0:
                block.remove(item)
    for act in list(bpy.data.actions):
        bpy.data.actions.remove(act)
    for block in list(bpy.data.texts):
        if block.name.startswith(("ML_", "Motion")):
            bpy.data.texts.remove(block)


def new_collection(name):
    col = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(col)
    return col


def link_only(ob, col):
    for c in list(ob.users_collection):
        c.objects.unlink(ob)
    col.objects.link(ob)


# ------------------------------------------------------------------ materials

def _set(bsdf, name, value):
    if name in bsdf.inputs:
        try:
            bsdf.inputs[name].default_value = value
        except Exception:
            pass


def mat_bandage(name, dark, light, rough=0.88, weave=1.0, trim=None):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    tc = nt.nodes.new("ShaderNodeTexCoord")

    # tissue colour: large dirty folds
    folds = nt.nodes.new("ShaderNodeTexNoise")
    folds.inputs["Scale"].default_value = 5.5
    folds.inputs["Detail"].default_value = 6.0
    folds.inputs["Roughness"].default_value = 0.62
    folds.inputs["Distortion"].default_value = 0.85
    nt.links.new(tc.outputs["Object"], folds.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    e0, e1 = ramp.color_ramp.elements[0], ramp.color_ramp.elements[1]
    e0.position, e0.color = 0.34, dark
    e1.position, e1.color = 0.70, light
    nt.links.new(folds.outputs["Fac"], ramp.inputs["Fac"])
    color_out = ramp.outputs["Color"]
    if trim is not None:
        # faint ochre/ink stains in the darkest creases
        stains = nt.nodes.new("ShaderNodeTexNoise")
        stains.inputs["Scale"].default_value = 13.0
        stains.inputs["Detail"].default_value = 3.0
        nt.links.new(tc.outputs["Object"], stains.inputs["Vector"])
        sramp = nt.nodes.new("ShaderNodeValToRGB")
        sramp.color_ramp.elements[0].position = 0.38
        sramp.color_ramp.elements[0].color = trim
        sramp.color_ramp.elements[1].position = 0.56
        sramp.color_ramp.elements[1].color = (1, 1, 1, 1)
        nt.links.new(stains.outputs["Fac"], sramp.inputs["Fac"])
        mixs = nt.nodes.new("ShaderNodeMix")
        mixs.data_type = 'RGBA'
        mixs.blend_type = 'MULTIPLY'
        mixs.inputs["Factor"].default_value = 0.55
        nt.links.new(color_out, mixs.inputs["A"])
        nt.links.new(sramp.outputs["Color"], mixs.inputs["B"])
        color_out = mixs.outputs["Result"]
    nt.links.new(color_out, bsdf.inputs["Base Color"])

    # weave bump (two crossing thread waves) over soft fold bump
    w1 = nt.nodes.new("ShaderNodeTexWave")
    w1.wave_type = 'BANDS'
    w1.bands_direction = 'X'
    w1.inputs["Scale"].default_value = 110.0 * weave
    w1.inputs["Distortion"].default_value = 0.6
    w1.inputs["Detail"].default_value = 1.0
    nt.links.new(tc.outputs["Object"], w1.inputs["Vector"])
    w2 = nt.nodes.new("ShaderNodeTexWave")
    w2.wave_type = 'BANDS'
    w2.bands_direction = 'Z'
    w2.inputs["Scale"].default_value = 110.0 * weave
    w2.inputs["Distortion"].default_value = 0.6
    w2.inputs["Detail"].default_value = 1.0
    nt.links.new(tc.outputs["Object"], w2.inputs["Vector"])
    wadd = nt.nodes.new("ShaderNodeMath")
    wadd.operation = 'ADD'
    nt.links.new(w1.outputs["Fac"], wadd.inputs[0])
    nt.links.new(w2.outputs["Fac"], wadd.inputs[1])
    bump_w = nt.nodes.new("ShaderNodeBump")
    bump_w.inputs["Strength"].default_value = 0.22
    bump_w.inputs["Distance"].default_value = 0.004
    nt.links.new(wadd.outputs["Value"], bump_w.inputs["Height"])
    bump_f = nt.nodes.new("ShaderNodeBump")
    bump_f.inputs["Strength"].default_value = 0.45
    bump_f.inputs["Distance"].default_value = 0.018
    nt.links.new(folds.outputs["Fac"], bump_f.inputs["Height"])
    nt.links.new(bump_f.outputs["Normal"], bump_w.inputs["Normal"])
    nt.links.new(bump_w.outputs["Normal"], bsdf.inputs["Normal"])

    _set(bsdf, "Roughness", rough)
    _set(bsdf, "Specular IOR Level", 0.28)
    _set(bsdf, "Sheen Weight", 0.14)
    _set(bsdf, "Sheen Roughness", 0.55)
    _set(bsdf, "Sheen Tint", (0.55, 0.16, 0.10, 1.0))
    m.diffuse_color = (0.45, 0.07, 0.05, 1)
    return m


def mat_simple(name, base, rough=0.7, metallic=0.0, emission=None, emission_strength=0.0, bump_scale=0.0, bump_strength=0.25):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(n for n in nt.nodes if n.type == 'BSDF_PRINCIPLED')
    _set(bsdf, "Base Color", base)
    _set(bsdf, "Roughness", rough)
    _set(bsdf, "Metallic", metallic)
    if emission is not None:
        _set(bsdf, "Emission Color", emission)
        _set(bsdf, "Emission Strength", emission_strength)
    if bump_scale > 0.0:
        tc = nt.nodes.new("ShaderNodeTexCoord")
        noise = nt.nodes.new("ShaderNodeTexNoise")
        noise.inputs["Scale"].default_value = bump_scale
        noise.inputs["Detail"].default_value = 5.0
        nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])
        bump = nt.nodes.new("ShaderNodeBump")
        bump.inputs["Strength"].default_value = bump_strength
        bump.inputs["Distance"].default_value = 0.01
        nt.links.new(noise.outputs["Fac"], bump.inputs["Height"])
        nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    m.diffuse_color = base
    return m


def mat_stone(name="StoneBasalt", dark=(0.028, 0.024, 0.020, 1), light=(0.095, 0.078, 0.060, 1)):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    bsdf = nt.nodes.new("ShaderNodeBsdfPrincipled")
    nt.links.new(bsdf.outputs["BSDF"], out.inputs["Surface"])
    tc = nt.nodes.new("ShaderNodeTexCoord")
    noise = nt.nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 8.0
    noise.inputs["Detail"].default_value = 6.0
    noise.inputs["Roughness"].default_value = 0.65
    nt.links.new(tc.outputs["Object"], noise.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.36
    ramp.color_ramp.elements[0].color = dark
    ramp.color_ramp.elements[1].position = 0.68
    ramp.color_ramp.elements[1].color = light
    nt.links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    speck = nt.nodes.new("ShaderNodeTexNoise")
    speck.inputs["Scale"].default_value = 55.0
    speck.inputs["Detail"].default_value = 2.0
    nt.links.new(tc.outputs["Object"], speck.inputs["Vector"])
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.35
    bump.inputs["Distance"].default_value = 0.015
    nt.links.new(speck.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    _set(bsdf, "Roughness", 0.86)
    m.diffuse_color = (0.08, 0.065, 0.05, 1)
    return m


def make_materials():
    M = {}
    M["red"] = mat_bandage("LinenCarmine", (0.060, 0.0030, 0.0026, 1), (0.340, 0.016, 0.010, 1),
                           trim=(0.52, 0.22, 0.08, 1))
    M["red_dark"] = mat_bandage("LinenOxblood", (0.022, 0.0018, 0.0018, 1), (0.150, 0.007, 0.005, 1),
                                trim=(0.26, 0.10, 0.04, 1))
    M["red_bright"] = mat_bandage("LinenVermilion", (0.095, 0.0045, 0.0030, 1), (0.500, 0.024, 0.012, 1),
                                  trim=(0.62, 0.28, 0.10, 1), weave=1.15)
    M["stone"] = mat_stone("StoneBasalt", (0.012, 0.010, 0.009, 1), (0.050, 0.040, 0.032, 1))
    M["gold"] = mat_stone("GildedCartonnage", (0.50, 0.30, 0.06, 1), (0.92, 0.66, 0.24, 1))
    bsdf = next(n for n in M["gold"].node_tree.nodes if n.type == 'BSDF_PRINCIPLED')
    _set(bsdf, "Metallic", 0.85)
    _set(bsdf, "Roughness", 0.30)
    M["gold_flat"] = mat_simple("GoldFlat", (0.86, 0.56, 0.17, 1), rough=0.32, metallic=0.9)
    M["eye"] = mat_simple("EyeEmber", (0.90, 0.20, 0.01, 1), rough=0.35, emission=(1.0, 0.16, 0.008, 1),
                          emission_strength=1.8)
    M["dark"] = mat_simple("SocketDark", (0.004, 0.003, 0.003, 1), rough=0.95)
    M["gold_smooth"] = mat_simple("GoldSmooth", (0.80, 0.50, 0.13, 1), rough=0.34, metallic=0.85,
                                  bump_scale=6.0, bump_strength=0.04)
    M["kohl"] = mat_simple("KohlBlack", (0.006, 0.004, 0.004, 1), rough=0.8)
    M["floor"] = mat_stone("StudioFloor", (0.008, 0.011, 0.016, 1), (0.026, 0.034, 0.044, 1))
    _set(next(n for n in M["floor"].node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), "Roughness", 0.60)
    return M


# ------------------------------------------------------------------ geometry: block & strips

def torso_weights(z):
    centers = [("Hips", -0.30), ("Spine", -0.08), ("Chest", 0.16), ("Head", 0.40)]
    z = max(-0.52, min(0.52, z))
    # triangular hats over the 4 centres
    ws = []
    for i, (bn, c) in enumerate(centers):
        d = abs(z - c)
        span = 0.24 if i in (0, 3) else 0.24
        w = max(0.0, 1.0 - d / (span + 0.12))
        ws.append((bn, w))
    if sum(w for _, w in ws) < 1e-6:
        ws = [("Hips", 1.0)]
    tot = sum(w for _, w in ws)
    return {bn: w / tot for bn, w in ws if w > 1e-5}


def build_block(name, col, arm, mat, bevel_width=0.058, seed=1):
    bpy.ops.mesh.primitive_cube_add(size=2.0)
    ob = bpy.context.active_object
    ob.name = name
    link_only(ob, col)
    ob.scale = (HX, HY, HZ)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    bev = ob.modifiers.new("Bevel", 'BEVEL')
    bev.width = bevel_width
    bev.segments = 2
    bev.limit_method = 'ANGLE'
    bpy.ops.object.modifier_apply(modifier="Bevel")
    # hand-hewn wobble: deterministic per-vertex small offset along normal
    rnd = random.Random(seed)
    for v in ob.data.vertices:
        n = v.normal
        k = (rnd.random() - 0.5) * 0.012
        v.co += n * k
    # a couple of flat chisel cuts on the silhouette
    for c in ob.data.vertices:
        if c.co.x > HX - 0.002 and c.co.z > 0.30:
            c.co.x -= 0.012
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.materials.append(mat)
    for p in ob.data.polygons:
        p.use_smooth = True
    skin_to_body(ob, arm)
    return ob


def skin_to_body(ob, arm):
    mw = ob.matrix_world.copy()
    for v in ob.data.vertices:
        ws = torso_weights((mw @ v.co).z)
        for bn, w in ws.items():
            vg = ob.vertex_groups.get(bn) or ob.vertex_groups.new(name=bn)
            vg.add([v.index], w, 'REPLACE')
    am = ob.modifiers.new("Armature", 'ARMATURE')
    am.object = arm
    ob.parent = arm


def superellipse(a, ax, ay, pad, exp=5.5):
    c, s = math.cos(a), math.sin(a)
    def se(v):
        return math.copysign(abs(v) ** (2.0 / exp), v)
    da = 1e-3
    x = (ax + pad) * se(c)
    y = (ay + pad) * se(s)
    x2 = (ax + pad) * se(math.cos(a + da))
    y2 = (ay + pad) * se(math.sin(a + da))
    tx, ty = x2 - x, y2 - y
    l = math.hypot(tx, ty) or 1.0
    tx /= l
    ty /= l
    return Vector((x, y, 0.0)), Vector((ty, -tx, 0.0))


def wrap_loop(z0, tilt, phase, width, pad, turns=1.0, n=36, wobble=0.008, taper_end=False, layer=0.0, exp=5.5):
    pts, nrm, ws = [], [], []
    for i in range(n + 1):
        f = i / n
        a = TAU * (phase + f * turns)
        z = z0 + tilt * math.sin(a - 0.85) + wobble * math.sin(3.0 * math.pi * f + phase * 7.0)
        pad_i = pad + layer * smoothstep(0.80, 1.0, f) + 0.004 * f
        p, nn = superellipse(a, HX, HY, pad_i, exp)
        p.z = z
        w = width * (0.94 + 0.06 * math.sin(f * math.pi * 7.0 + phase * 9.0))
        if taper_end:
            w *= 1.0 - 0.55 * smoothstep(0.88, 1.0, f)
        pts.append(p)
        nrm.append(nn)
        ws.append(w)
    return pts, nrm, ws


def live_strip_path(z0, tilt, phase, pad, width, tail_out=1.0, tail_side=0.0, tail_up=0.0, tail_len=0.5,
                    tail_lift=0.0, tail_normal=(0.0, -0.3, 0.95), n_loop=28, n_tail=10, exp=5.5, wobble=0.008):
    """A single living bandage: full turn around the block + a trailing end leaving the block outward."""
    pts, nrm, ws = [], [], []
    for i in range(n_loop + 1):
        f = i / n_loop
        a = TAU * (phase + f)
        z = z0 + tilt * math.sin(a - 0.85) + wobble * math.sin(3.0 * math.pi * f + phase * 7.0)
        pad_i = pad + 0.004 * f
        p, nn = superellipse(a, HX, HY, pad_i, exp)
        p.z = z
        pts.append(p)
        nrm.append(nn)
        ws.append(width * (0.94 + 0.06 * math.sin(f * math.pi * 6.0 + phase * 9.0)))
    loop_rows = len(pts)
    t_end = (pts[-1] - pts[-2]).normalized()
    n_end = nrm[-1].copy()
    e = pts[-1].copy()
    # tail direction is built from the local frame at the loop end so it always leaves the block outward
    d = (n_end.normalized() * tail_out + t_end * tail_side + Vector((0.0, 0.0, 1.0)) * tail_up)
    if d.length < 1e-5:
        d = n_end.normalized()
    d.normalize()
    up = Vector((0.0, 0.0, 1.0))
    p1 = e + t_end * 0.15 + n_end * 0.06
    p2 = e + d * (tail_len * 0.52) + up * (tail_lift * 0.55)
    p3 = e + d * tail_len + up * tail_lift
    tn = Vector(tail_normal).normalized()
    for j in range(1, n_tail + 1):
        s = j / n_tail
        p = bezier(e, p1, p2, p3, s)
        nn = n_end.lerp(tn, smoothstep(0.0, 0.55, s)).normalized()
        pts.append(p)
        nrm.append(nn)
        w = width * (1.0 - 0.30 * smoothstep(0.55, 1.0, s)) * (1.0 + 0.06 * math.sin(s * 13.0 + phase * 5.0))
        ws.append(w)
    return pts, nrm, ws, loop_rows


def arclengths(pts):
    cum = [0.0]
    for i in range(1, len(pts)):
        cum.append(cum[-1] + (pts[i] - pts[i - 1]).length)
    return cum


def chain_from_path(pts, nrm, n_bones, prefix, loop_rows=None):
    """Split the strip path into n_bones bones of equal arc length along the strip."""
    cum = arclengths(pts)
    total = cum[-1]
    def at(s):
        s = max(0.0, min(total, s))
        for i in range(1, len(cum)):
            if cum[i] >= s:
                seg = cum[i] - cum[i - 1]
                k = (s - cum[i - 1]) / seg if seg > 1e-9 else 0.0
                p = pts[i - 1].lerp(pts[i], k)
                nn = nrm[i - 1].lerp(nrm[i], k).normalized()
                return p, nn
        return pts[-1].copy(), nrm[-1].copy()
    bones = []
    for k in range(n_bones):
        p0, n0 = at(total * k / n_bones)
        p1, n1 = at(total * (k + 1) / n_bones)
        if (p1 - p0).length < 0.02:
            p1 = p0 + (n0 * 0.02)
        bones.append({"name": "%s_%02d" % (prefix, k + 1), "head": p0, "tail": p1, "roll": n0})
    loop_u = None
    if loop_rows:
        loop_len = cum[min(loop_rows - 1, len(cum) - 1)]
        loop_u = loop_len / total * n_bones
    return bones, cum, total, loop_u


def strip_weights_from_chain(cum, n_bones, names):
    """One dict {bone: weight} per strip row (hat weights centred on each bone)."""
    total = cum[-1] if cum else 1.0
    out = []
    for row_i, s in enumerate(cum):
        u = (s / total) * n_bones - 0.5
        k0 = int(math.floor(u))
        frac = u - k0
        if k0 < 0:
            k0, frac = 0, 0.0
        if k0 >= n_bones - 1:
            k0, frac = n_bones - 1, 0.0
        d = {}
        d[names[k0]] = d.get(names[k0], 0.0) + (1.0 - frac)
        if frac > 1e-4 and k0 + 1 < n_bones:
            d[names[k0 + 1]] = d.get(names[k0 + 1], 0.0) + frac
        out.append(d)
    return out


def top_over_path(sgn, x_off=0.245, pad=0.020, n=30):
    """Band running from the front face up over the top and down the back at x = sgn*x_off."""
    pts, nrm, ws = [], [], []
    for i in range(n + 1):
        f = i / n
        a = (f - 0.5) * math.pi          # -pi/2 (front) -> +pi/2 (back)
        def se(v):
            return math.copysign(abs(v) ** 0.30, v)
        y = (HY + pad) * se(math.sin(a))
        z = (HZ + pad) * se(math.cos(a))
        pts.append(Vector((sgn * x_off, y, z)))
        nrm.append(Vector((0.0, math.sin(a), math.cos(a))).normalized())
        ws.append(0.165 * (1.0 - 0.35 * smoothstep(0.9, 1.0, f)))
    return pts, nrm, ws


def add_strip(name, pts, nrm, widths, mat, col, arm, weights_by_row=None, thickness=0.016, bulge=0.020, cols=3,
              uv_scale=0.35, ink=False):
    n = len(pts)
    if isinstance(widths, (int, float)):
        widths = [widths] * n
    tangents, normals, sides = [], [], []
    for i in range(n):
        t = pts[min(i + 1, n - 1)] - pts[max(i - 1, 0)]
        if t.length < 1e-7:
            t = Vector((1, 0, 0))
        t.normalize()
        nn = nrm[i] - t * nrm[i].dot(t)
        if nn.length < 1e-6:
            nn = Vector((0, 0, 1))
        nn.normalize()
        tangents.append(t)
        normals.append(nn)
        sides.append(t.cross(nn).normalized())
    verts, faces = [], []
    for i in range(n):
        for c in range(cols):
            u = c / (cols - 1)
            lateral = (u - 0.5) * widths[i]
            lift = bulge * (1.0 - (2.0 * u - 1.0) ** 2)
            verts.append(pts[i] + sides[i] * lateral + normals[i] * lift)
    for i in range(n - 1):
        for c in range(cols - 1):
            a = i * cols + c
            b = a + 1
            d = a + cols
            e = d + 1
            faces.append((a, b, e, d))
    me = bpy.data.meshes.new(name)
    me.from_pydata([tuple(v) for v in verts], [], faces)
    me.update()
    cum = arclengths(pts)
    uvl = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        for li in poly.loop_indices:
            vi = me.loops[li].vertex_index
            row = vi // cols
            c = vi % cols
            uvl.data[li].uv = (cum[row] / uv_scale, c / (cols - 1))
    for poly in me.polygons:
        poly.use_smooth = True
    ob = bpy.data.objects.new(name, me)
    col.objects.link(ob)
    me.materials.append(mat)
    if weights_by_row is not None:
        for i, wd in enumerate(weights_by_row):
            ids = [i * cols + c for c in range(cols)]
            for bn, w in wd.items():
                if w <= 1e-5:
                    continue
                vg = ob.vertex_groups.get(bn) or ob.vertex_groups.new(name=bn)
                vg.add(ids, w, 'REPLACE')
    # cloth thickness, then armature deform
    sol = ob.modifiers.new("Cloth", 'SOLIDIFY')
    sol.thickness = thickness
    sol.offset = 0.0
    sol.use_rim = True
    sol.use_even_offset = False
    if weights_by_row is not None:
        am = ob.modifiers.new("Armature", 'ARMATURE')
        am.object = arm
        ob.parent = arm
    else:
        # no groups yet -> body weights: handled by caller via skin_to_body
        pass
    return ob


def add_static_wrap(name, pts, nrm, widths, mat, col, arm, **kw):
    ob = add_strip(name, pts, nrm, widths, mat, col, arm, weights_by_row=None, **kw)
    # static wrap follows the body bones by height
    for mi in range(len(ob.data.vertices)):
        pass
    # use the pre-solidify rows: vertex groups by z of base verts
    for v in ob.data.vertices:
        for bn, w in torso_weights(v.co.z).items():
            vg = ob.vertex_groups.get(bn) or ob.vertex_groups.new(name=bn)
            vg.add([v.index], w, 'REPLACE')
    am = ob.modifiers.new("Armature", 'ARMATURE')
    am.object = arm
    ob.parent = arm
    return ob


def add_static_wrap_no_solid(name, pts, nrm, widths, mat, col, arm, **kw):
    """Static loop strip: strip built first, weights by height, solidify stays in the stack."""
    ob = add_strip(name, pts, nrm, widths, mat, col, arm, weights_by_row=None, **kw)
    for v in ob.data.vertices:
        for bn, w in torso_weights(v.co.z).items():
            vg = ob.vertex_groups.get(bn) or ob.vertex_groups.new(name=bn)
            vg.add([v.index], w, 'REPLACE')
    am = ob.modifiers.new("Armature", 'ARMATURE')
    am.object = arm
    ob.parent = arm
    return ob


# ------------------------------------------------------------------ armature

def make_armature(col):
    data = bpy.data.armatures.new("MummyRig")
    arm = bpy.data.objects.new("MummyRig", data)
    col.objects.link(arm)
    bpy.context.view_layer.objects.active = arm
    arm.select_set(True)
    bpy.ops.object.mode_set(mode='EDIT')
    eb = data.edit_bones
    body = [
        ("Hips", (0.0, 0.0, -0.50), (0.0, 0.0, -0.14)),
        ("Spine", (0.0, 0.0, -0.14), (0.0, 0.0, 0.10)),
        ("Chest", (0.0, 0.0, 0.10), (0.0, 0.0, 0.30)),
        ("Head", (0.0, 0.0, 0.30), (0.0, 0.0, 0.48)),
    ]
    prev = None
    for bn, h, t in body:
        b = eb.new(bn)
        b.head, b.tail = h, t
        if prev is not None:
            b.parent = prev
            b.use_connect = True
        prev = b
    bpy.ops.object.mode_set(mode='OBJECT')
    return arm


def add_chain_bones(arm, bones, parent_name="Hips"):
    bpy.context.view_layer.objects.active = arm
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm.data.edit_bones
    prev = eb[parent_name]
    for i, bd in enumerate(bones):
        b = eb.new(bd["name"])
        b.head, b.tail = bd["head"], bd["tail"]
        try:
            b.align_roll(bd["roll"])
        except Exception:
            pass
        b.parent = prev
        b.use_connect = i > 0
        prev = b
    bpy.ops.object.mode_set(mode='OBJECT')
    for pb in arm.pose.bones:
        pb.rotation_mode = 'XYZ'


# ------------------------------------------------------------------ living bandages

def add_living_bandage(ctx, prefix, z0, tilt, phase, pad, width, tail_out, tail_side, tail_up, tail_len, tail_lift,
                       tail_normal, mat, n_bones=10, kind="live", amp=1.0, bias=0.0, n_loop=28, n_tail=10):
    pts, nrm, ws, loop_rows = live_strip_path(z0, tilt, phase, pad, width, tail_out, tail_side, tail_up, tail_len,
                                              tail_lift, tail_normal, n_loop=n_loop, n_tail=n_tail)
    bones, cum, total, loop_u = chain_from_path(pts, nrm, n_bones, prefix, loop_rows=loop_rows)
    add_chain_bones(ctx["arm"], bones)
    names = [b["name"] for b in bones]
    wrows = strip_weights_from_chain(cum, n_bones, names)
    ob = add_strip(prefix + "_band", pts, nrm, ws, mat, ctx["col"], ctx["arm"], weights_by_row=wrows, ink=True)
    ctx["chains"].append({
        "prefix": prefix, "names": names, "n": n_bones, "kind": kind, "amp": amp, "bias": bias,
        "phase": phase * 3.1 + len(ctx["chains"]) * 1.37, "loop_u": (loop_u if loop_u is not None else n_bones * 0.8),
        "tail_len": tail_len, "z0": z0,
    })
    return ob


def add_loose_tail(ctx, prefix, start, direction, length, width, mat, n_bones=6, amp=1.0, bias=0.0, n=22,
                   curl=0.5, up=0.0):
    """A bandage end tucked into the block and hanging free (no loop)."""
    start = Vector(start)
    d = Vector(direction).normalized()
    pts, nrm, ws = [], [], []
    side = d.cross(Vector((0.0, 0.0, 1.0)))
    if side.length < 1e-4:
        side = Vector((1, 0, 0))
    side.normalize()
    # quadratic-like curve with curl
    for i in range(n + 1):
        f = i / n
        p = start + d * (length * f) + Vector((0.0, 0.0, up * f * f)) + side * (curl * length * f * f * 0.35)
        p += Vector((0.0, 0.05 * math.sin(f * math.pi), 0.0))
        pts.append(p)
        nrm.append(Vector((0.0, -0.85, 0.5)).normalized())
        ws.append(width * (0.55 + 0.45 * smoothstep(0.0, 0.35, f)) * (1.0 - 0.28 * smoothstep(0.6, 1.0, f)))
    bones, cum, total, _ = chain_from_path(pts, nrm, n_bones, prefix)
    add_chain_bones(ctx["arm"], bones)
    names = [b["name"] for b in bones]
    wrows = strip_weights_from_chain(cum, n_bones, names)
    ob = add_strip(prefix + "_tail", pts, nrm, ws, mat, ctx["col"], ctx["arm"], weights_by_row=wrows)
    ctx["chains"].append({
        "prefix": prefix, "names": names, "n": n_bones, "kind": "tail", "amp": amp, "bias": bias,
        "phase": len(ctx["chains"]) * 1.91 + 0.4, "loop_u": 0.0, "tail_len": length, "z0": start.z,
    })
    return ob


def add_eyes(ctx, center, mat_eye, mat_dark, gap_w=0.20, gap_h=0.085, gap_tilt=-0.10, eye_sep=0.070, eye_scale=0.019,
             eye_tilt=0.22, skin=True):
    """Soft dark gap between wraps with two ember eyes (all low-poly)."""
    col, arm = ctx["col"], ctx["arm"]
    cx, cy, cz = center

    def ellipsoid(name, loc, scale, mat, seg, rings, tilt=0.0):
        bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=1.0, location=loc)
        ob = bpy.context.active_object
        ob.name = name
        link_only(ob, col)
        ob.scale = scale
        ob.rotation_euler = (0.0, tilt, 0.0)
        bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
        ob.data.materials.append(mat)
        for p in ob.data.polygons:
            p.use_smooth = True
        skin_to_body(ob, arm)
        return ob

    # dark gap (a stretched shadow-pouch, not a flat plaque)
    ellipsoid(ctx["opt"] + "_EyeGap", (cx, cy, cz), (gap_w * 0.5, 0.030, gap_h * 0.62), mat_dark, 14, 7, gap_tilt)
    for i, sx in enumerate((-1.0, 1.0)):
        et = gap_tilt - sx * eye_tilt
        ellipsoid("%s_Eye%d" % (ctx["opt"], i), (cx + sx * eye_sep, cy - 0.026, cz + 0.004),
                  (eye_scale * 1.45, 0.010, eye_scale * 0.62), mat_eye, 10, 5, et)
        ellipsoid("%s_Pupil%d" % (ctx["opt"], i), (cx + sx * eye_sep, cy - 0.0325, cz + 0.004),
                  (eye_scale * 0.20, 0.005, eye_scale * 0.58), mat_dark, 8, 4, et)


# ------------------------------------------------------------------ animation (base blocking pass)

def body_rot_axis(arm, bone_name, world_axis):
    """Convert a world-space axis into the rest local axis of the bone (for intuitive euler channels)."""
    m = arm.data.bones[bone_name].matrix_local.to_3x3()
    return m.inverted() @ Vector(world_axis)


def key_action(arm, ctx, action_name):
    """Writes a 4 s loop (frames 1..121, 30 fps) onto the armature. All values periodic in 4 s."""
    if arm.animation_data is None:
        arm.animation_data_create()
    act = bpy.data.actions.new(action_name)
    arm.animation_data.action = act
    pbs = arm.pose.bones
    for pb in pbs:
        pb.rotation_mode = 'XYZ'
        pb.location = (0.0, 0.0, 0.0)
        pb.rotation_euler = (0.0, 0.0, 0.0)
        pb.scale = (1.0, 1.0, 1.0)
    hips = pbs["Hips"]
    hips_rest_inv = arm.data.bones["Hips"].matrix_local.to_3x3().inverted()
    # local axis mapping for the body bones: world X, Y, Z expressed in bone local space
    body_axes = {}
    for bn in ("Hips", "Spine", "Chest", "Head"):
        mi = arm.data.bones[bn].matrix_local.to_3x3().inverted()
        body_axes[bn] = (mi @ Vector((1, 0, 0)), mi @ Vector((0, 1, 0)), mi @ Vector((0, 0, 1)))

    rnd = random.Random(hash(ctx["opt"]) & 0xFFFF)
    chain_meta = {}
    for ch in ctx["chains"]:
        chain_meta[ch["prefix"]] = ch
        for i, bn in enumerate(ch["names"]):
            pb = pbs[bn]
            pb.rotation_mode = 'XYZ'
    # per-chain tiny random constants
    for ch in ctx["chains"]:
        ch["j1"] = 0.0
        ch["j2"] = 0.35
        ch["j3"] = 0.7

    for f in range(1, LOOP_FRAMES + 2):          # 1..121 (121 == 1)
        t = (f - 1) / FPS
        u = ((f - 1) % LOOP_FRAMES) / LOOP_FRAMES
        env = alert_env(t)
        w1 = TAU * u        # 1 cycle per loop (0.25 Hz)
        w2 = TAU * 2 * u    # 0.5 Hz (breath)
        w3 = TAU * 3 * u
        w4 = TAU * 4 * u
        w6 = TAU * 6 * u    # 1.5 Hz flutter
        w8 = TAU * 8 * u
        w18 = TAU * 18 * u  # alert shiver (4.5 Hz)
        w24 = TAU * 24 * u  # alert shiver (6 Hz)
        br = math.sin(w2)                        # breathing

        # ---- body: soft breathing bundle + alert shudder (warning: shakes from second 2)
        dx = 0.006 * math.sin(w1 + 0.4) + 0.010 * env * math.sin(w24 + 0.9)
        dy = 0.004 * math.sin(w2 + 0.9)
        dz = 0.007 * br
        hips.location = hips_rest_inv @ Vector((dx, dy, dz))
        hx, hy, hz = body_axes["Hips"]
        # helper to compose euler from world-ish small rotations
        def rot_vec(bn, rx, ry, rz):
            ax, ay, az = body_axes[bn]
            return ax * rx + ay * ry + az * rz
        hips.rotation_euler = rot_vec("Hips", 0.012 * env * math.sin(w24 + 0.5),
                                      0.030 * math.sin(w1 + 0.7) + 0.018 * env * math.sin(w24),
                                      0.020 * env * math.sin(w24 + 1.1) + 0.012 * math.sin(w2 + 0.3))
        hips.scale = (1.0 + 0.011 * br, 1.0 - 0.008 * br, 1.0 + 0.008 * br)
        pbs["Spine"].rotation_euler = rot_vec("Spine",
                                              0.015 * math.sin(w2 + 0.6) + 0.012 * env * math.sin(w18 + 0.4),
                                              0.010 * math.sin(w1 + 1.2),
                                              0.018 * math.sin(w2 + 0.2) + 0.015 * env * math.sin(w24 + 0.8))
        pbs["Spine"].scale = (1.0, 1.0 + 0.010 * br, 1.0)
        pbs["Chest"].rotation_euler = rot_vec("Chest",
                                              0.020 * math.sin(w2 + 1.0) + 0.014 * env * math.sin(w18 + 0.3),
                                              0.012 * math.sin(w1 - 0.2),
                                              0.020 * math.sin(w2 - 0.3) + 0.018 * env * math.sin(w24 + 0.2))
        pbs["Chest"].scale = (1.0 + 0.014 * br, 1.0 + 0.010 * br, 1.0 - 0.008 * br)
        pbs["Head"].rotation_euler = rot_vec("Head",
                                             0.025 * math.sin(w2 + 1.4) + 0.020 * env * math.sin(w18 + 0.6),
                                             0.015 * math.sin(w1 + 0.5),
                                             0.030 * math.sin(w2 - 0.6) + 0.025 * env * math.sin(w24 + 0.9))
        for bn in ("Hips", "Spine", "Chest", "Head"):
            pb = pbs[bn]
            pb.keyframe_insert("rotation_euler", frame=f, group=bn)
            if bn == "Hips":
                pb.keyframe_insert("location", frame=f, group=bn)
            pb.keyframe_insert("scale", frame=f, group=bn)

        # ---- living bandage chains
        for ch in ctx["chains"]:
            n = ch["n"]
            loop_u = ch["loop_u"]
            A = ch["amp"]
            ph = ch["phase"]
            kind = ch["kind"]
            for i, bn in enumerate(ch["names"]):
                pb = pbs[bn]
                u_i = i + 0.5
                # 0 on the wrapped part, ramps to 1 along the free tail
                if loop_u >= n - 0.2:
                    tf = 0.0
                else:
                    tf = smoothstep(0.0, 1.0, max(0.0, min(1.0, (u_i - loop_u) / max(1.0, n - loop_u))))
                if kind == "tail":
                    tf = 0.55 + 0.45 * (u_i / n)
                # wrapped part: small in-plane crawling + twist so the bandage looks alive on the block
                wrap_rz = A * (0.020 * env * math.sin(w3 - i * 0.36 + ph) + 0.010 * math.sin(w1 - i * 0.28 + ph))
                wrap_ry = A * (0.032 * env * math.sin(w4 - i * 0.46 + ph * 1.3) + 0.014 * math.sin(w2 - i * 0.30 + ph))
                wrap_rx = A * (0.014 * env * math.sin(w3 - i * 0.50 + ph * 0.7))
                # free tail: big lazy undulation + fast flutter when the warning shakes
                tail_rx = A * tf * (0.5 * ch["bias"] + 0.10 * math.sin(w2 - i * 0.55 + ph)
                                    + 0.07 * env * math.sin(w6 - i * 0.85 + ph * 1.7)
                                    + 0.05 * env * math.sin(w8 - i * 0.6 + ph))
                tail_rz = A * tf * (0.09 * math.sin(w1 - i * 0.50 + ph + 1.1)
                                    + 0.10 * env * math.sin(w3 - i * 0.65 + ph * 0.6)
                                    + 0.07 * env * math.sin(w6 - i * 0.75 + ph))
                tail_ry = A * tf * (0.12 * math.sin(w2 - i * 0.60 + ph + 0.5)
                                    + 0.10 * env * math.sin(w4 - i * 0.82 + ph * 1.1))
                # blend wrapped vs tail behaviour
                rx = wrap_rx * (1.0 - tf) + tail_rx
                ry = wrap_ry * (1.0 - tf) + tail_ry
                rz = wrap_rz * (1.0 - tf) + tail_rz
                pb.rotation_euler = (rx, ry, rz)
                pb.keyframe_insert("rotation_euler", frame=f, group=ch["prefix"])

    # Linear keys every frame: no overshoot; Motion Lens then measures/polishes the motion.
    try:
        curves = []
        for layer in act.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    curves.extend(list(bag.fcurves))
        if not curves:
            curves = list(act.fcurves)
        for fc in curves:
            for kp in fc.keyframe_points:
                kp.interpolation = 'BEZIER'
                kp.handle_left_type = 'AUTO_CLAMPED'
                kp.handle_right_type = 'AUTO_CLAMPED'
    except Exception as exc:
        print("key interpolation warn:", exc)
    arm.animation_data.action = act
    sc = bpy.context.scene
    sc.frame_start = 1
    sc.frame_end = LOOP_FRAMES
    sc.render.fps = FPS
    sc.frame_set(1)
    return act


# ------------------------------------------------------------------ studio / render setup

def setup_studio(scene, mats=None, cam_pos=(1.42, -2.78, 0.50), cam_target=(0.0, 0.0, -0.02), lens=54.0,
                 floor_z=-HZ - 0.022):
    studio = new_collection("Studio")
    # world: cool indigo-teal dusk gradient
    world = bpy.data.worlds.new("DuskStudio")
    world.use_nodes = True
    nt = world.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    out = nt.nodes.new("ShaderNodeOutputWorld")
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Strength"].default_value = 1.0
    nt.links.new(bg.outputs["Background"], out.inputs["Surface"])
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs["Vector"])
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.42
    ramp.color_ramp.elements[0].color = (0.010, 0.016, 0.032, 1)
    ramp.color_ramp.elements[1].position = 0.85
    ramp.color_ramp.elements[1].color = (0.036, 0.058, 0.082, 1)
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["From Min"].default_value = -1.0
    mr.inputs["From Max"].default_value = 1.0
    nt.links.new(sep.outputs["Z"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bg.inputs["Color"])
    scene.world = world

    # floor
    bpy.ops.mesh.primitive_plane_add(size=300.0, location=(0.0, 0.0, floor_z))
    floor = bpy.context.active_object
    floor.name = "StudioFloor"
    link_only(floor, studio)
    if mats is not None and "floor" in mats:
        floor.data.materials.append(mats["floor"])
    else:
        floor.data.materials.append(make_materials()["floor"])

    # lights
    def area(name, loc, target, energy, color, size):
        ld = bpy.data.lights.new(name, 'AREA')
        ld.energy = energy
        ld.color = color
        ld.shape = 'DISK'
        ld.size = size
        lo = bpy.data.objects.new(name, ld)
        lo.location = loc
        d = Vector(target) - Vector(loc)
        lo.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
        studio.objects.link(lo)
        return lo

    area("KeyWarm", (-1.9, -2.4, 2.1), (0.0, 0.0, 0.05), 250.0, (1.0, 0.80, 0.60), 1.8)
    area("FillCool", (2.4, -2.0, 0.5), (0.0, 0.0, 0.0), 55.0, (0.42, 0.60, 0.95), 2.6)
    area("RimAmber", (1.0, 2.1, 1.5), (0.0, 0.0, 0.10), 330.0, (1.0, 0.48, 0.22), 1.4)
    area("RimCool", (-1.8, 1.5, 0.9), (0.0, 0.0, 0.05), 120.0, (0.45, 0.65, 1.0), 1.2)
    area("TopSoft", (0.0, -0.3, 2.6), (0.0, 0.0, 0.2), 50.0, (1.0, 0.86, 0.72), 2.2)

    # camera
    cd = bpy.data.cameras.new("ReviewCam")
    cd.lens = lens
    cam = bpy.data.objects.new("ReviewCam", cd)
    cam.location = cam_pos
    d = Vector(cam_target) - Vector(cam_pos)
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    studio.objects.link(cam)
    scene.camera = cam

    # render setup: Eevee, square, 30 fps, 120 frames
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 720
    scene.render.resolution_y = 720
    scene.render.resolution_percentage = 100
    scene.render.fps = FPS
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGB'
    scene.render.film_transparent = False
    # Motion Lens custom thresholds for this prop: floor of the studio, stylized cartoon profile
    try:
        scene.motion_lens_ground_z = float(floor_z)
        scene.motion_lens_profile_preset = 'STYLIZED_CARTOON'
        scene.motion_lens_output_dir = os.path.join(OUT_DIR, "ml_" + bpy.context.scene.name.lower())
    except Exception:
        pass
    try:
        scene.eevee.taa_render_samples = 24
    except Exception:
        pass
    try:
        scene.view_settings.view_transform = 'AgX'
        scene.view_settings.look = 'AgX - Medium High Contrast'
        scene.view_settings.exposure = 0.15
    except Exception as exc:
        print("view settings warn:", exc)
    return studio


# ------------------------------------------------------------------ the three options

def new_ctx(opt):
    clear_scene()
    scene = bpy.context.scene
    M = make_materials()
    col = new_collection("Mummy_" + opt)
    ctx = {"opt": opt, "scene": scene, "col": col, "chains": [], "mat": M}
    arm = make_armature(col)
    ctx["arm"] = arm
    # studio materials come from a second make_materials() call in setup_studio; fine
    return ctx


def finish_build(ctx, action_name):
    arm = ctx["arm"]
    act = key_action(arm, ctx, action_name)
    setup_studio(ctx["scene"], mats=ctx["mat"])
    # report blob bounds + triangle count of the asset (excludes studio)
    dg = bpy.context.evaluated_depsgraph_get()
    tris = 0
    mn = Vector((1e9, 1e9, 1e9))
    mx = Vector((-1e9, -1e9, -1e9))
    meshes = 0
    for ob in ctx["col"].objects:
        if ob.type != 'MESH':
            continue
        meshes += 1
        ev = ob.evaluated_get(dg)
        me = ev.to_mesh()
        tris += sum(len(p.vertices) - 2 for p in me.polygons)
        for v in me.vertices:
            w = ev.matrix_world @ v.co
            mn.x, mn.y, mn.z = min(mn.x, w.x), min(mn.y, w.y), min(mn.z, w.z)
            mx.x, mx.y, mx.z = max(mx.x, w.x), max(mx.y, w.y), max(mx.z, w.z)
        ev.to_mesh_clear()
    ctx["stats"] = {"tris": tris, "meshes": meshes, "bones": len(arm.data.bones),
                    "bounds_min": [round(v, 3) for v in mn], "bounds_max": [round(v, 3) for v in mx],
                    "action": action_name}
    print("MUMMY_STATS", ctx["opt"], ctx["stats"])
    bpy.ops.object.select_all(action='DESELECT')
    arm.select_set(True)
    bpy.context.view_layer.objects.active = arm
    return ctx["stats"]


def add_top_cap(ctx, mat, thickness=0.070, pad=0.030, name="TopCap"):
    """Soft cloth cap wrapped over the top face (hides bare stone, low poly)."""
    col, arm = ctx["col"], ctx["arm"]
    bpy.ops.mesh.primitive_cube_add(size=2.0)
    ob = bpy.context.active_object
    ob.name = name
    link_only(ob, col)
    ob.scale = (HX + pad, HY + pad, thickness * 0.5)
    ob.location = (0.0, 0.0, HZ + thickness * 0.42)
    bpy.ops.object.transform_apply(location=True, rotation=False, scale=True)
    bev = ob.modifiers.new("Bevel", 'BEVEL')
    bev.width = min(0.028, thickness * 0.40)
    bev.segments = 2
    bpy.ops.object.modifier_apply(modifier="Bevel")
    for v in ob.data.vertices:
        k = max(0.0, 1.0 - (abs(v.co.x) / (HX + pad)) ** 2) * max(0.0, 1.0 - (abs(v.co.y) / (HY + pad)) ** 2)
        if v.co.z > HZ + thickness * 0.35:
            v.co.z += 0.016 * k
    ob.data.materials.append(mat)
    for p in ob.data.polygons:
        p.use_smooth = True
    skin_to_body(ob, arm)
    return ob


def build_option(opt):
    """opt: 1 'Abrigo' (bound cube), 2 'Sarcófago' (gilded shroud), 3 'Casulo' (living cocoon)."""
    ctx = new_ctx("Mummy%d" % opt)
    M = ctx["mat"]
    col, arm = ctx["col"], ctx["arm"]
    # the stone block wrapped by every option
    build_block(ctx["opt"] + "_Block", col, arm, M["stone"], seed=11 + opt)
    # sleeves/under-wrap: soft dark-red under layers so no bare stone shows at the seams
    pts, nrm, ws = wrap_loop(-0.16, 0.05, 0.02, 0.40, 0.008, turns=1.0, n=20, wobble=0.004)
    add_static_wrap_no_solid("UnderWrapLow", pts, nrm, ws, M["red_dark"], col, arm, thickness=0.014, bulge=0.0, cols=2)
    if opt != 2:
        pts, nrm, ws = wrap_loop(0.11, 0.05, 0.5, 0.37, 0.010, turns=1.0, n=20, wobble=0.004)
        add_static_wrap_no_solid("UnderWrapMid", pts, nrm, ws, M["red_dark"], col, arm, thickness=0.014, bulge=0.0, cols=2)
    add_top_cap(ctx, M["red_bright"] if opt == 2 else M["red"], thickness=0.072, pad=0.032)

    if opt == 1:
        # ---- Option 1 "Abrigo": classic bound cube, two crossing living bands + loose ends + ember slit
        # static crossed corset bands (slightly tilted) give full coverage
        for i, (z0, tilt, ph, w, pad, mat) in enumerate([
            (-0.285, 0.07, 0.02, 0.185, 0.024, "red"),
            (0.02, -0.11, 0.03, 0.215, 0.028, "red_bright"),
            (0.335, 0.06, 0.02, 0.210, 0.030, "red"),
        ]):
            pts, nrm, ws = wrap_loop(z0, tilt, ph, w, pad + i * 0.004, turns=1.035, n=24, taper_end=True, layer=0.008)
            add_static_wrap_no_solid("Corset%d" % i, pts, nrm, ws, M[mat], col, arm, thickness=0.018, bulge=0.024, cols=3)
        # living diagonal bands with trailing ends leaving the block outward
        add_living_bandage(ctx, "LiveA", z0=-0.02, tilt=0.225, phase=0.06, pad=0.048, width=0.175,
                           tail_out=1.0, tail_side=-0.35, tail_up=-0.10, tail_len=0.50, tail_lift=0.02,
                           tail_normal=(-0.25, -0.75, 0.60), mat=M["red_bright"], n_bones=10, amp=1.0,
                           bias=0.10, n_loop=28, n_tail=10)
        add_living_bandage(ctx, "LiveB", z0=0.00, tilt=-0.225, phase=0.57, pad=0.054, width=0.165,
                           tail_out=1.0, tail_side=0.30, tail_up=0.55, tail_len=0.44, tail_lift=0.10,
                           tail_normal=(0.25, -0.75, 0.60), mat=M["red"], n_bones=10, amp=1.1,
                           bias=-0.06, n_loop=28, n_tail=10)
        # free hanging ends tucked under the wraps
        add_loose_tail(ctx, "LooseL", start=(-HX - 0.015, -0.09, -0.10), direction=(-0.70, -0.25, -0.30),
                       length=0.34, width=0.105, mat=M["red_bright"], n_bones=6, amp=1.15, bias=0.08, curl=0.40,
                       n=16)
        add_loose_tail(ctx, "LooseT", start=(0.14, 0.02, HZ + 0.085), direction=(0.20, 0.35, 0.92),
                       length=0.34, width=0.10, mat=M["red"], n_bones=5, amp=0.95, bias=0.10, curl=-0.5, n=14)
        # ember eyes peeking through a dark gap between the wraps (front upper face)
        add_eyes(ctx, center=(0.0, -(HY + 0.094), 0.145), mat_eye=M["eye"], mat_dark=M["dark"],
                 gap_w=0.215, gap_h=0.080, gap_tilt=-0.13, eye_sep=0.070, eye_scale=0.018)
        stats = finish_build(ctx, "M1_Abrigo_Base")

    elif opt == 2:
        # ---- Option 2 "Sarcófago": gilded cartonnage mask, striped nemes hood, red shroud and arm tendrils
        # hood over the top (red cloth + gilded stripes, skinned to Head); this option has no top cloth cap
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=1.0, location=(0.0, 0.0, 0.30))
        hood = bpy.context.active_object
        hood.name = "Mummy2_Hood"
        link_only(hood, col)
        hood.scale = (HX + 0.035, HY + 0.045, 0.255)
        bpy.ops.object.transform_apply(location=True, rotation=False, scale=True)
        for v in list(hood.data.vertices):
            if v.co.z < 0.262:
                v.co.z = 0.262 + (v.co.z - 0.262) * 0.35
        hood.data.materials.append(M["red_bright"])
        for p in hood.data.polygons:
            p.use_smooth = True
        skin_to_body(hood, arm)
        # nemes-like gold / oxblood stripes around the hood
        for k, zz in enumerate((0.385, 0.442, 0.496)):
            fz = math.sqrt(max(0.05, 1.0 - ((zz - 0.30) / 0.255) ** 2))
            bpy.ops.mesh.primitive_torus_add(major_radius=0.5, minor_radius=0.022, major_segments=14, minor_segments=4,
                                             location=(0.0, 0.0, zz))
            ring = bpy.context.active_object
            ring.name = "Mummy2_HoodBand%d" % k
            link_only(ring, col)
            ring.scale = ((HX + 0.045) * fz / 0.5, (HY + 0.055) * fz / 0.5, 1.0)
            bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
            ring.data.materials.append(M["gold_smooth"] if k != 1 else M["red_dark"])
            for p in ring.data.polygons:
                p.use_smooth = True
            skin_to_body(ring, arm)

        # static shroud wraps framing the mask: waist, lower, chest (behind the mask) and high-chest bands
        for i, (z0, tilt, ph, w, pad, mat) in enumerate([
            (-0.295, 0.05, 0.02, 0.185, 0.024, "red"),
            (-0.15, -0.06, 0.04, 0.170, 0.026, "red_dark"),
            (0.075, -0.04, 0.25, 0.205, 0.034, "red"),
            (0.350, 0.02, 0.02, 0.135, 0.030, "red"),
        ]):
            pts, nrm, ws = wrap_loop(z0, tilt, ph, w, pad + i * 0.003, turns=1.035, n=20, taper_end=True, layer=0.008)
            add_static_wrap_no_solid("Shroud%d" % i, pts, nrm, ws, M[mat], col, arm, thickness=0.018, bulge=0.024, cols=3)

        def front_ellipsoid(name, loc, scale, mat, seg=14, rings=7, tilt=0.0):
            bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=1.0, location=loc)
            ob = bpy.context.active_object
            ob.name = name
            link_only(ob, col)
            ob.scale = scale
            ob.rotation_euler = (0.0, tilt, 0.0)
            bpy.ops.object.transform_apply(location=True, rotation=True, scale=True)
            ob.data.materials.append(mat)
            for p in ob.data.polygons:
                p.use_smooth = True
            skin_to_body(ob, arm)
            return ob

        # gilded cartonnage face (smooth beaten gold): plate, nose ridge, closed mouth
        front_ellipsoid("Mummy2_Mask", (0.0, -(HY + 0.050), 0.045), (0.185, 0.050, 0.225), M["gold_smooth"], 14, 7)
        front_ellipsoid("Mummy2_Nose", (0.0, -(HY + 0.101), 0.040), (0.022, 0.020, 0.050), M["gold_smooth"], 8, 4)
        front_ellipsoid("Mummy2_Mouth", (0.0, -(HY + 0.100), -0.060), (0.050, 0.006, 0.008), M["kohl"], 8, 4)
        # ember eyes with kohl lines and brows (classic Egyptian eye makeup)
        for i, sx in enumerate((-1.0, 1.0)):
            front_ellipsoid("Mummy2_Socket%d" % i, (sx * 0.078, -(HY + 0.098), 0.086),
                            (0.058, 0.012, 0.024), M["kohl"], 8, 4, -sx * 0.20)
            front_ellipsoid("Mummy2_Iris%d" % i, (sx * 0.078, -(HY + 0.108), 0.086),
                            (0.019, 0.008, 0.017), M["eye"], 8, 4, -sx * 0.20)
            front_ellipsoid("Mummy2_Kohl%d" % i, (sx * 0.132, -(HY + 0.103), 0.096),
                            (0.036, 0.006, 0.007), M["kohl"], 8, 4, -sx * 0.32)
            front_ellipsoid("Mummy2_Brow%d" % i, (sx * 0.078, -(HY + 0.102), 0.132),
                            (0.052, 0.008, 0.009), M["kohl"], 8, 4, -sx * 0.16)
        # gold nemes lappets at the sides of the mask, each with an oxblood stripe (in front of the chest wrap)
        for sx in (-1.0, 1.0):
            for part, (xx, yy, zz, scl, mat) in enumerate([
                (sx * 0.243, -(HY + 0.072), -0.045, (0.048, 0.036, 0.200), M["gold_smooth"]),
                (sx * 0.243, -(HY + 0.109), -0.045, (0.019, 0.014, 0.165), M["red_dark"]),
            ]):
                bpy.ops.mesh.primitive_cube_add(size=2.0, location=(xx, yy, zz))
                lap = bpy.context.active_object
                lap.name = "Mummy2_Lappet%+d_%d" % (sx, part)
                link_only(lap, col)
                lap.scale = scl
                lap.rotation_euler = (0.0, 0.09 * sx, 0.0)
                bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
                bev = lap.modifiers.new("Bevel", 'BEVEL')
                bev.width = 0.018 if part == 0 else 0.008
                bev.segments = 1
                bpy.ops.object.modifier_apply(modifier="Bevel")
                lap.data.materials.append(mat)
                for p in lap.data.polygons:
                    p.use_smooth = True
                skin_to_body(lap, arm)
        # thick gold collar (usekh) under the mask
        bpy.ops.mesh.primitive_torus_add(major_radius=0.305, minor_radius=0.048, major_segments=16, minor_segments=5,
                                         location=(0.0, -0.01, -0.170))
        collar = bpy.context.active_object
        collar.name = "Mummy2_Collar"
        link_only(collar, col)
        collar.scale = (1.0, 0.95, 0.85)
        bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
        collar.data.materials.append(M["gold_smooth"])
        for p in collar.data.polygons:
            p.use_smooth = True
        skin_to_body(collar, arm)

        # living wraps forming the "arms" of the shroud: two mirrored chains with long outward tails
        add_living_bandage(ctx, "ArmL", z0=-0.17, tilt=0.13, phase=0.52, pad=0.050, width=0.150,
                           tail_out=1.0, tail_side=0.15, tail_up=0.55, tail_len=0.42, tail_lift=0.12,
                           tail_normal=(-0.25, -0.80, 0.55), mat=M["red"], n_bones=10, amp=1.05,
                           bias=-0.05, n_loop=22, n_tail=8)
        add_living_bandage(ctx, "ArmR", z0=-0.17, tilt=-0.13, phase=0.03, pad=0.054, width=0.150,
                           tail_out=1.0, tail_side=0.30, tail_up=0.55, tail_len=0.42, tail_lift=0.12,
                           tail_normal=(0.25, -0.80, 0.55), mat=M["red"], n_bones=10, amp=1.05,
                           bias=0.05, n_loop=22, n_tail=8)
        # loose crest tendril rising behind the hood (a living bandage topknot)
        add_loose_tail(ctx, "CrestT", start=(0.0, 0.10, 0.555), direction=(0.12, 0.20, 0.95),
                       length=0.30, width=0.085, mat=M["red_bright"], n_bones=5, amp=0.95, bias=-0.10, curl=0.55, n=12)
        add_loose_tail(ctx, "LooseL", start=(-HX - 0.02, -0.06, -0.20), direction=(-0.65, -0.30, -0.35),
                       length=0.32, width=0.10, mat=M["red_dark"], n_bones=5, amp=1.0, bias=0.10, curl=0.45, n=12)
        stats = finish_build(ctx, "M2_Sarcofago_Base")

    else:
        # ---- Option 3 "Casulo": chaotic living cocoon, vertical parcel band, crawling bands and many feelers
        # static base wraps (wider overlap, more chaotic angles, oxblood lower band)
        for i, (z0, tilt, ph, w, pad, mat) in enumerate([
            (-0.25, 0.09, 0.02, 0.175, 0.024, "red_dark"),
            (-0.01, -0.18, 0.04, 0.200, 0.028, "red"),
            (0.27, 0.16, 0.01, 0.175, 0.030, "red_bright"),
        ]):
            pts, nrm, ws = wrap_loop(z0, tilt, ph, w, pad + i * 0.004, turns=1.03, n=22, taper_end=True, layer=0.008)
            add_static_wrap_no_solid("Cocoon%d" % i, pts, nrm, ws, M[mat], col, arm, thickness=0.018, bulge=0.024, cols=3)
        # vertical parcel-band over the top (front -> top -> back), a cocoon signature
        pts, nrm, ws = top_over_path(1.0, x_off=0.0, pad=0.042, n=18)
        add_static_wrap_no_solid("ParcelBand", pts, nrm, ws, M["red_dark"], col, arm, thickness=0.018, bulge=0.018, cols=3)
        # three crawling bands in different diagonal directions, each with a trailing end leaving outward
        add_living_bandage(ctx, "CrawlA", z0=-0.08, tilt=0.19, phase=0.08, pad=0.048, width=0.135,
                           tail_out=1.0, tail_side=-0.35, tail_up=-0.05, tail_len=0.42, tail_lift=0.04,
                           tail_normal=(-0.2, -0.75, 0.65), mat=M["red_bright"], n_bones=10, amp=1.15,
                           bias=0.10, n_loop=23, n_tail=8)
        add_living_bandage(ctx, "CrawlB", z0=0.03, tilt=-0.19, phase=0.44, pad=0.054, width=0.130,
                           tail_out=1.0, tail_side=0.25, tail_up=0.35, tail_len=0.44, tail_lift=0.06,
                           tail_normal=(0.2, -0.75, 0.65), mat=M["red"], n_bones=10, amp=1.10,
                           bias=-0.10, n_loop=23, n_tail=8)
        add_living_bandage(ctx, "CrawlC", z0=0.20, tilt=0.16, phase=0.72, pad=0.046, width=0.125,
                           tail_out=0.85, tail_side=-0.20, tail_up=0.80, tail_len=0.34, tail_lift=0.04,
                           tail_normal=(-0.1, -0.75, 0.65), mat=M["red_bright"], n_bones=9, amp=1.10,
                           bias=0.08, n_loop=22, n_tail=8)
        # feelers: short loose bandage ends standing out from the cocoon in several directions
        add_loose_tail(ctx, "FeelL", start=(-HX - 0.015, -0.06, 0.04), direction=(-0.86, -0.14, 0.48),
                       length=0.32, width=0.092, mat=M["red"], n_bones=5, amp=1.2, bias=-0.10, curl=0.55, n=14)
        add_loose_tail(ctx, "FeelR", start=(HX + 0.015, 0.0, -0.14), direction=(0.82, -0.22, -0.28),
                       length=0.36, width=0.095, mat=M["red_bright"], n_bones=6, amp=1.25, bias=0.08, curl=-0.50,
                       n=14)
        add_loose_tail(ctx, "FeelT", start=(0.10, 0.02, HZ + 0.075), direction=(0.30, 0.20, 0.93),
                       length=0.38, width=0.090, mat=M["red"], n_bones=5, amp=1.10, bias=0.08, curl=0.50, n=14)
        add_loose_tail(ctx, "FeelBack", start=(0.20, HY + 0.055, 0.12), direction=(0.62, 0.55, 0.50),
                       length=0.34, width=0.090, mat=M["red_dark"], n_bones=5, amp=1.10, bias=-0.08, curl=0.45,
                       n=14)
        add_eyes(ctx, center=(0.0, -(HY + 0.098), 0.075), mat_eye=M["eye"], mat_dark=M["dark"],
                 gap_w=0.195, gap_h=0.080, gap_tilt=0.14, eye_sep=0.068, eye_scale=0.018)
        stats = finish_build(ctx, "M3_Casulo_Base")

    return stats


def save_option(opt, suffix=""):
    os.makedirs(OUT_DIR, exist_ok=True)
    name = "option%d%s.blend" % (opt, suffix)
    path = os.path.join(OUT_DIR, name)
    bpy.ops.wm.save_as_mainfile(filepath=path, check_existing=False)
    print("SAVED", path)
    return path
