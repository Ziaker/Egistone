"""Egistones in Blender (headless): carved, painted limestone blocks (docs/art-references.md §10).
High-poly per stone: beveled block, voxel remesh, hand-dressed face, conchoidal chips on the edges (paint worn
down to raw stone there), sunk-relief glyph with sloped walls, fine grain. Material: limestone + Egyptian pigment
face + glyph pigment. Modes:
  blender -b --factory-startup -P tools/art/stones_blender.py -- preview <out.png>
  blender -b --factory-startup -P tools/art/stones_blender.py -- bake <out_dir>
"""
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
GLYPHS = os.path.join(HERE, "stones")
W, D, H = 1.0, 0.46, 1.0          # block width (x), depth (y, front at -y), height (z)
CARVE = 0.05                       # glyph depth


def hexc(h):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c] + [1.0]


# face pigment, glyph pigment, detail pigment (Inherkhau-sampled palette, §10)
STONES = {
    "sun":     ("#a8442f", "#e9b84c", "#e9b84c"),
    "pyramid": ("#d8a640", "#2c3f7a", "#f0cf6a"),
    "scarab":  ("#4f8a5b", "#efe5cf", "#efe5cf"),
    "ankh":    ("#3a9a95", "#efe5cf", "#efe5cf"),
    "eye":     ("#2f5ea6", "#efe5cf", "#231e1e"),
    "lotus":   ("#e8dfcc", "#2f5ea6", "#2f5ea6"),
    "scale":   ("#7e7d78", "#7e7d78", "#7e7d78"),   # Apep's rock: bare grey stone, no paint, no glyph (2026-12-12)
}
ORDER = ["sun", "pyramid", "scarab", "ankh", "eye", "lotus", "scale"]
ROCKS = {"scale"}   # same block cut as the stones, plain grey rock


# ---------------------------------------------------------------- noise (vectorized value noise)
def _hash(ix, iy, iz, seed):
    h = (ix * 374761393 + iy * 668265263 + iz * 2147483647 + seed * 144665) & 0xFFFFFFFF
    h = (h ^ (h >> 13)) * 1274126177 & 0xFFFFFFFF
    return ((h ^ (h >> 16)) & 0xFFFF) / 65535.0


def vnoise(p, seed=0):
    i = np.floor(p).astype(np.int64)
    f = p - i
    u = f * f * (3 - 2 * f)
    out = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (u[:, 0] if dx else 1 - u[:, 0]) * (u[:, 1] if dy else 1 - u[:, 1]) * (u[:, 2] if dz else 1 - u[:, 2])
                out = out + w * _hash(i[:, 0] + dx, i[:, 1] + dy, i[:, 2] + dz, seed)
    return out


def fbm(p, oct=4, seed=0):
    s, a, tot = 0.0, 1.0, 0.0
    for o in range(oct):
        s = s + a * vnoise(p * (2 ** o), seed + o * 17)
        tot += a
        a *= 0.5
    return s / tot


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# ---------------------------------------------------------------- glyph height field
def load_mask(name, suffix=""):
    if name in ROCKS:
        img = bpy.data.images.get("blank_mask") or bpy.data.images.new("blank_mask", 8, 8, alpha=False)
        img.pixels.foreach_set(np.zeros(8 * 8 * 4, np.float32))
        return np.zeros((8, 8), np.float32), img
    img = bpy.data.images.load(os.path.join(GLYPHS, f"glyph_{name}{suffix}.png"), check_existing=True)
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    return px.reshape(h, w, 4)[:, :, 0], img     # row 0 = bottom (Blender), value 1 = carved


def blur(a, r):
    k = np.exp(-0.5 * (np.arange(-3 * r, 3 * r + 1) / r) ** 2)
    k /= k.sum()
    a = np.apply_along_axis(lambda m: np.convolve(m, k, mode="same"), 0, a)
    return np.apply_along_axis(lambda m: np.convolve(m, k, mode="same"), 1, a)


def sample(img, u, v):
    h, w = img.shape
    x = np.clip(u * (w - 1), 0, w - 1)
    y = np.clip(v * (h - 1), 0, h - 1)
    x0, y0 = np.floor(x).astype(int), np.floor(y).astype(int)
    x1, y1 = np.minimum(x0 + 1, w - 1), np.minimum(y0 + 1, h - 1)
    fx, fy = x - x0, y - y0
    return (img[y0, x0] * (1 - fx) * (1 - fy) + img[y0, x1] * fx * (1 - fy) + img[y1, x0] * (1 - fx) * fy
            + img[y1, x1] * fx * fy)


# ---------------------------------------------------------------- the stone
def build_stone(name, seed, carve_on=True):
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    ob = bpy.context.active_object
    ob.name = "stone_" + name
    ob.scale = (W, D, H)
    bpy.ops.object.transform_apply(scale=True)
    bev = ob.modifiers.new("bev", "BEVEL")
    bev.width = 0.028
    bev.segments = 2
    bpy.ops.object.modifier_apply(modifier="bev")
    rem = ob.modifiers.new("rem", "REMESH")
    rem.mode = "VOXEL"
    rem.voxel_size = 0.0045
    bpy.ops.object.modifier_apply(modifier="rem")
    me = ob.data
    n = len(me.vertices)
    co = np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(n, 3)
    x, y, z = co[:, 0], co[:, 1], co[:, 2]
    rng = np.random.default_rng(seed)
    # distance to the nearest block edge (second-smallest distance to the faces)
    dd = np.stack([W / 2 - np.abs(x), D / 2 - np.abs(y), H / 2 - np.abs(z)], 1)
    dd.sort(1)
    edge = dd[:, 1]
    front = smooth(0.03, 0.0, y + D / 2)
    # outward direction: from the block's inner core box to the vertex
    core = np.stack([np.clip(x, -W / 2 + 0.08, W / 2 - 0.08), np.clip(y, -D / 2 + 0.08, D / 2 - 0.08),
                     np.clip(z, -H / 2 + 0.08, H / 2 - 0.08)], 1)
    out = co - core
    out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-6)
    p = co * 1.0
    # conchoidal chips on the edges: flat-bottomed bites, deeper near the arrises
    cn = fbm(p * 6.0 + seed * 3.1, 3, seed)
    reach = smooth(0.0, 1.0, (cn - 0.5) * 9.0)                       # how far a chip bites into the face
    chip = np.clip((cn - 0.60) * 1.4, 0, 0.02) * (edge < 0.012 + 0.045 * reach)
    big = np.clip((fbm(p * 2.4 + 9.0 + seed, 2, seed + 5) - 0.66) * 2.0, 0, 0.035) * (edge < 0.03 + 0.07 * reach)
    chip = np.maximum(chip, big)
    # hand-dressed faces: broad undulation + diagonal chisel marks + a very fine grain
    t = (x * 0.8 + z * 0.6) * 95.0 + fbm(p * 4.0, 2, seed + 21) * 6.0
    chisel = (np.abs(np.sin(t)) ** 6) * fbm(p * 5.0, 2, seed + 13) * 0.0007 * front
    dress = (fbm(p * 3.0 + seed, 3, seed + 9) - 0.5) * 0.008 - chisel + (vnoise(p * 180.0, seed + 3) - 0.5) * 0.0007
    # sunk-relief glyph on the front face
    mask, _ = load_mask(name)
    hfield = smooth(0.25, 0.75, blur(mask, 3.0))
    u = (x + W / 2) / W
    v = (z + H / 2) / H
    carve = sample(hfield, u, v) * front * (1.0 if carve_on else 0.0)
    disp = -chip + dress * (1 - carve) - carve * CARVE
    co += out * disp[:, None]
    # the whole block: slight taper and skew so no two stones are the same cut
    co[:, 0] *= 1 + 0.025 * rng.uniform(-1, 1) * (co[:, 2] / H)
    co[:, 2] += 0.012 * rng.uniform(-1, 1) * (co[:, 0] / W)
    me.vertices.foreach_set("co", co.ravel())
    me.update()
    for an, val in (("chip", chip / 0.006), ("edge", smooth(0.06, 0.0, edge)), ("carve", carve),
                    ("front", front)):
        at = me.attributes.new(an, "FLOAT", "POINT")
        at.data.foreach_set("value", np.clip(val, 0, 1).astype(np.float32))
    bpy.ops.object.shade_smooth()
    ob.data.materials.append(stone_material(name))
    return ob


def node(nt, kind, loc, **kw):
    nd = nt.nodes.new(kind)
    nd.location = loc
    for k, v in kw.items():
        setattr(nd, k, v)
    return nd


def stone_material(name):
    face, gly, det = STONES[name]
    m = bpy.data.materials.new("mat_" + name)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
    L = nt.links
    tc = node(nt, "ShaderNodeTexCoord", (-1600, 0))
    sep = node(nt, "ShaderNodeSeparateXYZ", (-1400, 0))
    L.new(tc.outputs["Object"], sep.inputs[0])
    # glyph image coordinates from the object front plane
    ax = node(nt, "ShaderNodeMath", (-1200, 100), operation="ADD")
    ax.inputs[1].default_value = 0.5
    az = node(nt, "ShaderNodeMath", (-1200, -50), operation="ADD")
    az.inputs[1].default_value = 0.5
    L.new(sep.outputs[0], ax.inputs[0])
    L.new(sep.outputs[2], az.inputs[0])
    comb = node(nt, "ShaderNodeCombineXYZ", (-1000, 50))
    L.new(ax.outputs[0], comb.inputs[0])
    L.new(az.outputs[0], comb.inputs[1])
    _, gimg = load_mask(name)
    _, dimg = load_mask(name, "_detail")
    gtex = node(nt, "ShaderNodeTexImage", (-800, 200), image=gimg, extension="CLIP")
    dtex = node(nt, "ShaderNodeTexImage", (-800, -100), image=dimg, extension="CLIP")
    gimg.colorspace_settings.name = "Non-Color"
    dimg.colorspace_settings.name = "Non-Color"
    L.new(comb.outputs[0], gtex.inputs[0])
    L.new(comb.outputs[0], dtex.inputs[0])

    def attr(nm, loc):
        a = node(nt, "ShaderNodeAttribute", loc, attribute_name=nm)
        return a.outputs["Fac"]

    # limestone: two creams mottled + dark specks
    mott = node(nt, "ShaderNodeTexNoise", (-800, -400))
    mott.inputs["Scale"].default_value = 6.0
    mott.inputs["Detail"].default_value = 6.0
    L.new(tc.outputs["Object"], mott.inputs["Vector"])
    stone = node(nt, "ShaderNodeMix", (-500, -400), data_type="RGBA")
    stone.inputs["A"].default_value = hexc("#8f8e89" if name in ROCKS else "#c9b48f")
    stone.inputs["B"].default_value = hexc("#5f5e5a" if name in ROCKS else "#a8916d")
    L.new(mott.outputs["Fac"], stone.inputs["Factor"])
    # paint coverage: front face, minus worn chips and arrises, broken by a dry-brush noise
    brush = node(nt, "ShaderNodeTexNoise", (-800, -700))
    brush.inputs["Scale"].default_value = 22.0
    brush.inputs["Detail"].default_value = 8.0
    L.new(tc.outputs["Object"], brush.inputs["Vector"])
    wear = node(nt, "ShaderNodeMath", (-500, -700), operation="ADD")
    L.new(attr("chip", (-800, -900)), wear.inputs[0])
    # only some stretches of each arris are worn (low-frequency mask), the rest keeps a clean paint edge
    patch = node(nt, "ShaderNodeTexNoise", (-1100, -1200))
    patch.inputs["Scale"].default_value = 3.2
    L.new(tc.outputs["Object"], patch.inputs["Vector"])
    pr = node(nt, "ShaderNodeMapRange", (-900, -1200))
    pr.inputs["From Min"].default_value = 0.48
    pr.inputs["From Max"].default_value = 0.6
    pr.inputs["To Max"].default_value = 0.5
    L.new(patch.outputs["Fac"], pr.inputs["Value"])
    edge_w = node(nt, "ShaderNodeMath", (-650, -1000), operation="MULTIPLY")
    L.new(attr("edge", (-900, -1050)), edge_w.inputs[0])
    L.new(pr.outputs[0], edge_w.inputs[1])
    L.new(edge_w.outputs[0], wear.inputs[1])
    worn = node(nt, "ShaderNodeMath", (-350, -700), operation="ADD")
    L.new(wear.outputs[0], worn.inputs[0])
    L.new(brush.outputs["Fac"], worn.inputs[1])
    keep = node(nt, "ShaderNodeMapRange", (-200, -700))
    keep.inputs["From Min"].default_value = 0.92
    keep.inputs["From Max"].default_value = 0.89
    L.new(worn.outputs[0], keep.inputs["Value"])
    cover = node(nt, "ShaderNodeMath", (-50, -600), operation="MULTIPLY")
    L.new(keep.outputs[0], cover.inputs[0])
    L.new(attr("front", (-300, -500)), cover.inputs[1])
    # pigment with a slight brush variation in value
    pig = node(nt, "ShaderNodeMix", (-300, -250), data_type="RGBA", blend_type="MULTIPLY")
    pig.inputs["A"].default_value = hexc(face)
    pig.inputs["B"].default_value = (0.86, 0.86, 0.86, 1)
    L.new(brush.outputs["Fac"], pig.inputs["Factor"])
    painted = node(nt, "ShaderNodeMix", (100, -300), data_type="RGBA")
    L.new(cover.outputs[0], painted.inputs["Factor"])
    L.new(stone.outputs["Result"], painted.inputs["A"])
    L.new(pig.outputs["Result"], painted.inputs["B"])
    # glyph paint (inside the carving) and detail paint
    gfac = node(nt, "ShaderNodeMath", (-500, 200), operation="MULTIPLY")
    L.new(gtex.outputs["Color"], gfac.inputs[0])
    L.new(attr("front", (-700, 350)), gfac.inputs[1])
    g1 = node(nt, "ShaderNodeMix", (300, 0), data_type="RGBA")
    L.new(gfac.outputs[0], g1.inputs["Factor"])
    L.new(painted.outputs["Result"], g1.inputs["A"])
    g1.inputs["B"].default_value = hexc(gly)
    dfac = node(nt, "ShaderNodeMath", (-500, -100), operation="MULTIPLY")
    L.new(dtex.outputs["Color"], dfac.inputs[0])
    L.new(attr("front", (-700, -250)), dfac.inputs[1])
    g2 = node(nt, "ShaderNodeMix", (500, 0), data_type="RGBA")
    L.new(dfac.outputs[0], g2.inputs["Factor"])
    L.new(g1.outputs["Result"], g2.inputs["A"])
    g2.inputs["B"].default_value = hexc(det)
    ao = node(nt, "ShaderNodeAmbientOcclusion", (500, -300))
    ao.inputs["Distance"].default_value = 0.04
    dirt = node(nt, "ShaderNodeMapRange", (700, -300))
    dirt.inputs["To Min"].default_value = 0.55
    L.new(ao.outputs["AO"], dirt.inputs["Value"])
    spk = node(nt, "ShaderNodeTexNoise", (300, -500))
    spk.inputs["Scale"].default_value = 260.0
    spk.inputs["Detail"].default_value = 2.0
    L.new(tc.outputs["Object"], spk.inputs["Vector"])
    spr = node(nt, "ShaderNodeMapRange", (500, -500))
    spr.inputs["From Min"].default_value = 0.66
    spr.inputs["From Max"].default_value = 0.70
    spr.inputs["To Min"].default_value = 1.0
    spr.inputs["To Max"].default_value = 0.72
    L.new(spk.outputs["Fac"], spr.inputs["Value"])
    shade = node(nt, "ShaderNodeMath", (900, -400), operation="MULTIPLY")
    L.new(dirt.outputs[0], shade.inputs[0])
    L.new(spr.outputs[0], shade.inputs[1])
    fin = node(nt, "ShaderNodeMix", (1000, 0), data_type="RGBA", blend_type="MULTIPLY")
    fin.inputs["Factor"].default_value = 1.0
    L.new(g2.outputs["Result"], fin.inputs["A"])
    L.new(shade.outputs[0], fin.inputs["B"])
    L.new(fin.outputs["Result"], bsdf.inputs["Base Color"])
    cc = node(nt, "ShaderNodeCombineColor", (900, 300))
    L.new(gfac.outputs[0], cc.inputs[0])
    L.new(cover.outputs[0], cc.inputs[1])
    L.new(ao.outputs["AO"], cc.inputs[2])
    em = node(nt, "ShaderNodeEmission", (1100, 300))
    em.name = "fx_emit"
    L.new(cc.outputs[0], em.inputs["Color"])
    bsdf.inputs["Roughness"].default_value = 0.82
    return m


# ---------------------------------------------------------------- scene helpers
def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)


def light_rig():
    sun = bpy.data.lights.new("sun", "SUN")
    sun.energy = 4.2
    sun.angle = math.radians(1.5)
    sun.color = (1.0, 0.93, 0.82)
    so = bpy.data.objects.new("sun", sun)
    so.rotation_euler = (math.radians(62), math.radians(-28), math.radians(-38))
    bpy.context.scene.collection.objects.link(so)
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    bg = next(nd for nd in w.node_tree.nodes if nd.type == "BACKGROUND")
    bg.inputs["Color"].default_value = (0.36, 0.33, 0.45, 1)
    bg.inputs["Strength"].default_value = 0.9
    bpy.context.scene.world = w


def preview(out):
    reset()
    sc = bpy.context.scene
    obs = []
    for i, nm in enumerate(ORDER):
        ob = build_stone(nm, 11 + i * 7)
        ob.location = ((i - 3) * 1.18, 0, 0)
        obs.append(ob)
    light_rig()
    # back wall to catch the cast shadows
    bpy.ops.mesh.primitive_plane_add(size=20, location=(0, 0.5, 0), rotation=(math.radians(90), 0, 0))
    wall = bpy.context.active_object
    wm = bpy.data.materials.new("wall")
    wm.use_nodes = True
    next(nd for nd in wm.node_tree.nodes if nd.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = hexc("#6b5a6e")
    wall.data.materials.append(wm)
    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    cam.ortho_scale = 8.6
    co = bpy.data.objects.new("cam", cam)
    co.location = (0, -10, 0)
    co.rotation_euler = (math.radians(90), 0, 0)
    sc.collection.objects.link(co)
    sc.camera = co
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 64
    sc.cycles.use_denoising = True
    sc.render.resolution_x = 1720
    sc.render.resolution_y = 300
    sc.view_settings.view_transform = "Standard"
    sc.render.filepath = out
    bpy.ops.render.render(write_still=True)
    # three-quarter view of three stones to judge depth and chips
    co.location = (-5.2, -8.2, 3.0)
    co.rotation_euler = (math.radians(73), 0, math.radians(-32))
    cam.ortho_scale = 4.2
    sc.render.resolution_x = 900
    sc.render.resolution_y = 600
    sc.render.filepath = out.replace(".png", "_34.png")
    bpy.ops.render.render(write_still=True)


def set_surface(mat, use_fx):
    nt = mat.node_tree
    out = next(nd for nd in nt.nodes if nd.type == "OUTPUT_MATERIAL")
    src = nt.nodes["fx_emit"] if use_fx else next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
    nt.links.new(src.outputs[0], out.inputs["Surface"])


def bake_target(lo, name, res, colorspace):
    img = bpy.data.images.new(name, res, res, alpha=False, float_buffer=False)
    img.colorspace_settings.name = colorspace
    mat = lo.data.materials[0]
    nt = mat.node_tree
    for nd in [nd for nd in nt.nodes if nd.type == "TEX_IMAGE" and nd.label == "target"]:
        nt.nodes.remove(nd)
    tn = nt.nodes.new("ShaderNodeTexImage")
    tn.label = "target"
    tn.image = img
    nt.nodes.active = tn
    return img


def save(img, path):
    img.filepath_raw = path
    img.file_format = "PNG"
    img.save()


def layout_uv(ob):
    """Front face (and its carving) planar-projected over most of the atlas; the other faces box-projected
    into small islands (they are seen only at an angle)."""
    import bmesh
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.verify()
    F, S = 0.72, 0.30
    boxes = {  # axis key: (origin u, origin v, axis for u, axis for v, sign flips)
        "-x": (0.74, 0.00, 1, 2), "+x": (0.86, 0.00, 1, 2),
        "+z": (0.00, 0.74, 0, 1), "-z": (0.32, 0.74, 0, 1),
        "+y": (0.74, 0.34, 0, 2),
    }
    ext = {0: W, 1: D, 2: H}
    for f in bm.faces:
        c = f.calc_center_median()
        n = f.normal
        if c.y < -D / 2 + 0.075 and abs(c.x) < W / 2 - 0.012 and abs(c.z) < H / 2 - 0.012:
            for lp in f.loops:
                v = lp.vert.co
                lp[uv].uv = ((v.x + W / 2) / W * F, (v.z + H / 2) / H * F)
            continue
        ax = max(range(3), key=lambda i: abs(n[i]))
        key = ("+" if n[ax] > 0 else "-") + "xyz"[ax]
        if key == "-y":
            key = "+y"
        ou, ov, au, av = boxes[key]
        sc = S if key != "+y" else 0.2
        for lp in f.loops:
            v = lp.vert.co
            lp[uv].uv = (ou + (v[au] + ext[au] / 2) * sc, ov + (v[av] + ext[av] / 2) * sc)
    bm.to_mesh(me)
    bm.free()


def bake(out_dir, names, res=512, tris=700):
    os.makedirs(out_dir, exist_ok=True)
    reset()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 64
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.cage_extrusion = 0.03
    sc.render.bake.max_ray_distance = 0.09
    sc.render.bake.margin = 8
    for i, nm in enumerate(ORDER):
        if nm not in names:
            continue
        hi = build_stone(nm, 11 + i * 7)
        lo = build_stone(nm, 11 + i * 7, carve_on=False)   # same cut and chips, flat face: the carving lives in the maps
        lo.name = "low_" + nm
        lo.data.materials.clear()
        lm = bpy.data.materials.new("low_" + nm)
        lm.use_nodes = True
        lo.data.materials.append(lm)
        bpy.ops.object.select_all(action="DESELECT")
        bpy.context.view_layer.objects.active = lo
        lo.select_set(True)
        dec = lo.modifiers.new("dec", "DECIMATE")
        dec.ratio = tris / max(1, sum(len(p.vertices) - 2 for p in lo.data.polygons))
        bpy.ops.object.modifier_apply(modifier="dec")
        layout_uv(lo)
        bpy.ops.object.shade_smooth()
        hi.select_set(True)
        lo.select_set(True)
        bpy.context.view_layer.objects.active = lo
        hm = hi.data.materials[0]
        set_surface(hm, False)
        img = bake_target(lo, nm + "_albedo", res, "sRGB")
        bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"})
        save(img, os.path.join(out_dir, f"stone_{nm}_albedo.png"))
        img = bake_target(lo, nm + "_normal", res, "Non-Color")
        bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT")
        save(img, os.path.join(out_dir, f"stone_{nm}_normal.png"))
        set_surface(hm, True)
        img = bake_target(lo, nm + "_fx", res, "Non-Color")
        bpy.ops.object.bake(type="EMIT")
        save(img, os.path.join(out_dir, f"stone_{nm}_fx.png"))
        set_surface(hm, False)
        bpy.ops.object.select_all(action="DESELECT")
        lo.select_set(True)
        bpy.context.view_layer.objects.active = lo
        bpy.ops.wm.obj_export(filepath=os.path.join(out_dir, f"stone_{nm}.obj"), export_selected_objects=True,
                              export_materials=False, export_uv=True, export_normals=True,
                              forward_axis="NEGATIVE_Z", up_axis="Y")
        print("baked", nm, len(lo.data.polygons), "faces")
        bpy.data.objects.remove(hi)
        bpy.data.objects.remove(lo)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["preview", "stones_preview.png"]
    if args[0] == "preview":
        preview(os.path.abspath(args[1]))
    elif args[0] == "bake":
        bake(os.path.abspath(args[1]), args[2:] or ORDER)
