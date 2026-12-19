"""Red mummy Egistone — carved & painted limestone tile, modelled and baked in Blender 5.2.2.

Same block cut and pipeline as the other board stones (tools/art/stones_blender.py): high-poly bevelled block
(W=1, D=0.46, H=1) -> voxel remesh -> hand-dressed stone & chipped arrises -> painted crimson linen wraps
sculpted in relief (diagonal bandage folds, rolled lips, ink creases, hem stitches), a sunken eye gap with
inlaid ember eyes (slit pupils) -> decimated low-poly (700 tris) -> Cycles bake to albedo / normal / fx maps
(512²) -> OBJ exported to assets/art/stones/stone_mummy_* for the in-game stone_piece shader (same mats/meshes
slot as every other Egistone: lit by the golden-hour sun, outline pass, flash/heat/glow/alarm FX).

Run:  blender -b -P tools/art/mummy_stone_blender.py [-- bake|preview|all] [--out DIR]
"""
import math
import os
import sys

import bpy
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path:
    sys.path.insert(0, HERE)
import stones_blender as sb  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
GLYPHS = os.path.join(HERE, "stones")
STONES = os.path.join(ROOT, "assets", "art", "stones")
PREV_DIR = os.path.join(ROOT, "docs", "art-previews", "mummy-block-2026-12-16", "ingame")
SEED = 60
LOW_TRIS = 3400        # macro bandage relief lives in the exported geometry (not only in the normal map)
W, D, H = sb.W, sb.D, sb.H
TAU = math.tau


def node(nt, kind, loc, **kw):
    nd = nt.nodes.new(kind)
    nd.location = loc
    for k, v in kw.items():
        setattr(nd, k, v)
    return nd


def load_raw(name):
    """Load a mask PNG as raw (Non-Color) float array [h, w] bottom-up + Blender image."""
    img = bpy.data.images.load(os.path.join(GLYPHS, name), check_existing=True)
    img.colorspace_settings.name = "Non-Color"
    try:
        img.reload()
    except Exception:
        pass
    w, h = img.size
    px = np.empty(w * h * 4, np.float32)
    img.pixels.foreach_get(px)
    arr = px.reshape(h, w, 4)[:, :, 0].copy()
    return arr, img


def masks():
    wrap, wimg = load_raw("glyph_mummy.png")
    tone, timg = load_raw("glyph_mummy_tone.png")
    ink, iimg = load_raw("glyph_mummy_ink.png")
    ember, eimg = load_raw("glyph_mummy_detail.png")
    relief, rimg = load_raw("glyph_mummy_relief.png")
    return (wrap, wimg), (tone, timg), (ink, iimg), (ember, eimg), (relief, rimg)


# Palette (sRGB hex -> linear)
COL_STONE_A = "#c9b48f"
COL_STONE_B = "#a8916d"
COL_FACE = "#4c100e"       # deep oxblood in the creases / gap between wraps
COL_WRAP_D = "#6f1814"     # wrapped band in shadow / deep oxblood stripes
COL_WRAP_L = "#cf4b2e"     # lit wrapped band / rolled lip
COL_INK = "#1b0908"        # creases, hem stitches, eye gap, eye rims, pupils
COL_EMBER_D = "#d9822a"     # ember iris rim
COL_EMBER_L = "#ffdf85"    # ember core


def mummy_material(use_fx=False):
    m = bpy.data.materials.new("mat_mummy")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = next(nd for nd in nt.nodes if nd.type == "BSDF_PRINCIPLED")
    L = nt.links

    tc = node(nt, "ShaderNodeTexCoord", (-2200, 0))
    sep = node(nt, "ShaderNodeSeparateXYZ", (-2000, 0))
    L.new(tc.outputs["Object"], sep.inputs[0])
    ax = node(nt, "ShaderNodeMath", (-1800, 120), operation="ADD")
    ax.inputs[1].default_value = 0.5
    az = node(nt, "ShaderNodeMath", (-1800, -60), operation="ADD")
    az.inputs[1].default_value = 0.5
    L.new(sep.outputs[0], ax.inputs[0])
    L.new(sep.outputs[2], az.inputs[0])
    comb = node(nt, "ShaderNodeCombineXYZ", (-1600, 40))
    L.new(ax.outputs[0], comb.inputs[0])
    L.new(az.outputs[0], comb.inputs[1])

    (_, wrap_img), (_, tone_img), (_, ink_img), (_, ember_img), _ = masks()

    def mask_tex(img, loc):
        t = node(nt, "ShaderNodeTexImage", loc, image=img, extension="CLIP")
        L.new(comb.outputs[0], t.inputs[0])
        return t

    tw = mask_tex(wrap_img, (-1350, 420))
    tt = mask_tex(tone_img, (-1350, 140))
    ti = mask_tex(ink_img, (-1350, -140))
    te = mask_tex(ember_img, (-1350, -420))

    def attr(nm, loc):
        return node(nt, "ShaderNodeAttribute", loc, attribute_name=nm).outputs["Fac"]

    # ---- stone: limestone mottled like the other stones
    mott = node(nt, "ShaderNodeTexNoise", (-1100, -750))
    mott.inputs["Scale"].default_value = 6.0
    mott.inputs["Detail"].default_value = 6.0
    L.new(tc.outputs["Object"], mott.inputs["Vector"])
    stone = node(nt, "ShaderNodeMix", (-800, -750), data_type="RGBA")
    stone.inputs["A"].default_value = sb.hexc(COL_STONE_A)
    stone.inputs["B"].default_value = sb.hexc(COL_STONE_B)
    L.new(mott.outputs["Fac"], stone.inputs["Factor"])

    # brush variation noise for hand painting
    brush = node(nt, "ShaderNodeTexNoise", (-1100, -1050))
    brush.inputs["Scale"].default_value = 22.0
    brush.inputs["Detail"].default_value = 8.0
    L.new(tc.outputs["Object"], brush.inputs["Vector"])

    def brushed(hexcol, loc, var=0.24):
        mix = node(nt, "ShaderNodeMix", loc, data_type="RGBA", blend_type="MULTIPLY")
        mix.inputs["Factor"].default_value = var
        mix.inputs["A"].default_value = sb.hexc(hexcol)
        mix.inputs["B"].default_value = (0.80, 0.80, 0.80, 1.0)
        bfac = node(nt, "ShaderNodeMath", (loc[0] - 160, loc[1] - 90), operation="MULTIPLY")
        L.new(brush.outputs["Fac"], bfac.inputs[0])
        bfac.inputs[1].default_value = var * 4.0
        L.new(bfac.outputs[0], mix.inputs["Factor"])
        return mix

    face_pig = brushed(COL_FACE, (-800, 480))
    wrap_d = brushed(COL_WRAP_D, (-800, 260), 0.28)
    wrap_l = brushed(COL_WRAP_L, (-800, 60), 0.22)
    ink_pig = brushed(COL_INK, (-800, -160), 0.5)
    emb_d = node(nt, "ShaderNodeRGB", (-800, -360))
    emb_d.outputs[0].default_value = sb.hexc(COL_EMBER_D)
    emb_l = node(nt, "ShaderNodeRGB", (-800, -520))
    emb_l.outputs[0].default_value = sb.hexc(COL_EMBER_L)

    # wrap band paint = mix(deep, lit, tone)
    wrap_col = node(nt, "ShaderNodeMix", (-520, 200), data_type="RGBA")
    L.new(tt.outputs["Color"], wrap_col.inputs["Factor"])
    L.new(wrap_d.outputs["Result"], wrap_col.inputs["A"])
    L.new(wrap_l.outputs["Result"], wrap_col.inputs["B"])

    # 1) face pigment under the wraps
    p1 = node(nt, "ShaderNodeMix", (-260, 430), data_type="RGBA")
    L.new(tw.outputs["Color"], p1.inputs["Factor"])
    L.new(face_pig.outputs["Result"], p1.inputs["A"])
    L.new(wrap_col.outputs["Result"], p1.inputs["B"])

    # 2) ink creases, stitches, eye gap & rims
    p2 = node(nt, "ShaderNodeMix", (-40, 430), data_type="RGBA")
    L.new(ti.outputs["Color"], p2.inputs["Factor"])
    L.new(p1.outputs["Result"], p2.inputs["A"])
    L.new(ink_pig.outputs["Result"], p2.inputs["B"])

    # 3) ember eyes (detail mask carries brightness 0.78 outer -> 1.0 core)
    emb_col = node(nt, "ShaderNodeMix", (-260, -420), data_type="RGBA")
    L.new(te.outputs["Color"], emb_col.inputs["Factor"])
    L.new(emb_d.outputs[0], emb_col.inputs["A"])
    L.new(emb_l.outputs[0], emb_col.inputs["B"])
    emb_cover = node(nt, "ShaderNodeMapRange", (-260, -600))
    emb_cover.inputs["From Min"].default_value = 0.04
    emb_cover.inputs["From Max"].default_value = 0.30
    L.new(te.outputs["Color"], emb_cover.inputs["Value"])
    p3 = node(nt, "ShaderNodeMix", (180, 430), data_type="RGBA")
    L.new(emb_cover.outputs[0], p3.inputs["Factor"])
    L.new(p2.outputs["Result"], p3.inputs["A"])
    L.new(emb_col.outputs["Result"], p3.inputs["B"])

    # paint coverage / wear at chips and arrises (same recipe as stones_blender)
    fattr = node(nt, "ShaderNodeAttribute", (-1250, 760), attribute_name="front")
    eattr = node(nt, "ShaderNodeAttribute", (-1250, 900), attribute_name="edge")
    cattr = node(nt, "ShaderNodeAttribute", (-1250, 1040), attribute_name="chip")
    patch = node(nt, "ShaderNodeTexNoise", (-1150, 700))
    patch.inputs["Scale"].default_value = 3.2
    L.new(tc.outputs["Object"], patch.inputs["Vector"])
    pr = node(nt, "ShaderNodeMapRange", (-950, 700))
    pr.inputs["From Min"].default_value = 0.48
    pr.inputs["From Max"].default_value = 0.6
    pr.inputs["To Max"].default_value = 0.5
    L.new(patch.outputs["Fac"], pr.inputs["Value"])
    edge_w = node(nt, "ShaderNodeMath", (-750, 800), operation="MULTIPLY")
    L.new(eattr.outputs["Fac"], edge_w.inputs[0])
    L.new(pr.outputs[0], edge_w.inputs[1])
    wear = node(nt, "ShaderNodeMath", (-550, 800), operation="ADD")
    L.new(edge_w.outputs[0], wear.inputs[0])
    L.new(cattr.outputs["Fac"], wear.inputs[1])
    # brush reused as wear noise: add its value
    wear2 = node(nt, "ShaderNodeMath", (-400, 760), operation="ADD")
    L.new(wear.outputs[0], wear2.inputs[0])
    L.new(brush.outputs["Fac"], wear2.inputs[1])
    keep = node(nt, "ShaderNodeMapRange", (-230, 760))
    keep.inputs["From Min"].default_value = 1.42
    keep.inputs["From Max"].default_value = 1.39
    L.new(wear2.outputs[0], keep.inputs["Value"])
    cover = node(nt, "ShaderNodeMath", (-60, 700), operation="MULTIPLY")
    L.new(keep.outputs[0], cover.inputs[0])
    L.new(fattr.outputs["Fac"], cover.inputs[1])

    # paint worn down to limestone on chips / arrises
    painted = node(nt, "ShaderNodeMix", (420, 430), data_type="RGBA")
    L.new(cover.outputs[0], painted.inputs["Factor"])
    L.new(stone.outputs["Result"], painted.inputs["A"])
    L.new(p3.outputs["Result"], painted.inputs["B"])

    # AO dirt + speckles (identical recipe to the other stones)
    ao = node(nt, "ShaderNodeAmbientOcclusion", (420, 100))
    ao.inputs["Distance"].default_value = 0.04
    dirt = node(nt, "ShaderNodeMapRange", (620, 100))
    dirt.inputs["To Min"].default_value = 0.6
    L.new(ao.outputs["AO"], dirt.inputs["Value"])
    spk = node(nt, "ShaderNodeTexNoise", (200, -200))
    spk.inputs["Scale"].default_value = 260.0
    spk.inputs["Detail"].default_value = 2.0
    L.new(tc.outputs["Object"], spk.inputs["Vector"])
    spr = node(nt, "ShaderNodeMapRange", (420, -200))
    spr.inputs["From Min"].default_value = 0.66
    spr.inputs["From Max"].default_value = 0.70
    spr.inputs["To Min"].default_value = 1.0
    spr.inputs["To Max"].default_value = 0.72
    L.new(spk.outputs["Fac"], spr.inputs["Value"])
    shade = node(nt, "ShaderNodeMath", (800, -100), operation="MULTIPLY")
    L.new(dirt.outputs[0], shade.inputs[0])
    L.new(spr.outputs[0], shade.inputs[1])
    fin = node(nt, "ShaderNodeMix", (1000, 250), data_type="RGBA", blend_type="MULTIPLY")
    fin.inputs["Factor"].default_value = 1.0
    L.new(painted.outputs["Result"], fin.inputs["A"])
    L.new(shade.outputs[0], fin.inputs["B"])
    L.new(fin.outputs["Result"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.82

    # fx map: R = ember glyph glow mask, G = paint coverage, B = AO
    gfac = node(nt, "ShaderNodeMath", (420, -420), operation="MULTIPLY")
    L.new(te.outputs["Color"], gfac.inputs[0])
    L.new(fattr.outputs["Fac"], gfac.inputs[1])
    cc = node(nt, "ShaderNodeCombineColor", (820, 360))
    L.new(gfac.outputs[0], cc.inputs[0])
    L.new(cover.outputs[0], cc.inputs[1])
    L.new(ao.outputs["AO"], cc.inputs[2])
    em = node(nt, "ShaderNodeEmission", (1050, 470))
    em.name = "fx_emit"
    L.new(cc.outputs[0], em.inputs["Color"])
    sb.set_surface(m, use_fx)
    return m


def build_mummy(seed=SEED, high=True, mat=None):
    """High-poly carved wrapped block (high=True) or its flat-faced low-poly twin (high=False)."""
    bpy.ops.mesh.primitive_cube_add(size=1.0)
    ob = bpy.context.active_object
    ob.name = "stone_mummy" if high else "low_mummy"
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
    dd = np.stack([W / 2 - np.abs(x), D / 2 - np.abs(y), H / 2 - np.abs(z)], 1)
    dd.sort(1)
    edge = dd[:, 1]
    front = sb.smooth(0.03, 0.0, y + D / 2)
    core = np.stack([np.clip(x, -W / 2 + 0.08, W / 2 - 0.08), np.clip(y, -D / 2 + 0.08, D / 2 - 0.08),
                     np.clip(z, -H / 2 + 0.08, H / 2 - 0.08)], 1)
    out = co - core
    out /= np.maximum(np.linalg.norm(out, axis=1, keepdims=True), 1e-6)
    p = co * 1.0

    # chipped arrises + hand-dressed limestone (same recipe as stones_blender)
    cn = sb.fbm(p * 6.0 + seed * 3.1, 3, seed)
    reach = sb.smooth(0.0, 1.0, (cn - 0.5) * 9.0)
    chip = np.clip((cn - 0.60) * 1.4, 0, 0.02) * (edge < 0.012 + 0.045 * reach)
    big = np.clip((sb.fbm(p * 2.4 + 9.0 + seed, 2, seed + 5) - 0.63) * 2.0, 0, 0.035) * (edge < 0.03 + 0.07 * reach)
    chip = np.maximum(chip, big)
    t = (x * 0.8 + z * 0.6) * 95.0 + sb.fbm(p * 4.0, 2, seed + 21) * 6.0
    chisel = (np.abs(np.sin(t)) ** 6) * sb.fbm(p * 5.0, 2, seed + 13) * 0.0007 * front
    dress = (sb.fbm(p * 3.0 + seed, 3, seed + 9) - 0.5) * 0.008 - chisel + (sb.vnoise(p * 180.0, seed + 3) - 0.5) * 0.0006

    # relief from the mummy masks: overlapping bandage stripes (~90% of the face) with high rolled lips,
    # deep tucks/creases, sunken eye slit and raised ember eyes; everything but the cloth stays inside the block
    (wrap_m, _), (tone_m, _), (ink_m, _), (emb_m, _), (rel_m, _) = masks()
    u = (x + W / 2) / W
    v = (z + H / 2) / H
    wrap_s = sb.sample(sb.blur(wrap_m, 14.0), u, v)
    ink_s = sb.sample(sb.blur(ink_m, 2.2), u, v)
    emb_s = sb.sample(sb.blur(emb_m, 2.2), u, v)
    rel_s = sb.sample(sb.blur(rel_m, 3.5), u, v)
    wrap_h = sb.smooth(0.12, 0.86, wrap_s)
    ink_h = sb.smooth(0.26, 0.70, ink_s)
    emb_h = sb.smooth(0.25, 0.75, emb_s)
    edge_env = sb.smooth(0.010, 0.055, edge) * front
    relief = (0.052 * (rel_s - 0.50) - 0.008 * ink_h) * edge_env if high else 0.0
    disp = -chip + dress * (1.0 - 0.60 * wrap_h) + relief
    co += out * disp[:, None]

    co[:, 0] *= 1 + 0.025 * rng.uniform(-1, 1) * (co[:, 2] / H)
    co[:, 2] += 0.012 * rng.uniform(-1, 1) * (co[:, 0] / W)
    me.vertices.foreach_set("co", co.ravel())
    me.update()
    for an, val in (("chip", chip / 0.006), ("edge", sb.smooth(0.06, 0.0, edge)), ("carve", wrap_h), ("front", front)):
        at = me.attributes.new(an, "FLOAT", "POINT")
        at.data.foreach_set("value", np.clip(val, 0, 1).astype(np.float32))
    bpy.ops.object.shade_smooth()
    ob.data.materials.append(mat if mat is not None else mummy_material())
    return ob


def decimated_low(hi, tris=LOW_TRIS):
    """Low-poly twin decimated from the sculpted high-poly: keeps the modeled bandage layers as real geometry."""
    bpy.ops.object.select_all(action="DESELECT")
    hi.select_set(True)
    bpy.context.view_layer.objects.active = hi
    bpy.ops.object.duplicate()
    lo = bpy.context.view_layer.objects.active
    lo.name = "low_mummy"
    lo.data = lo.data.copy()
    lo.data.materials.clear()
    lm = bpy.data.materials.new("low_mummy")
    lm.use_nodes = True
    lo.data.materials.append(lm)
    tris0 = max(1, sum(len(p.vertices) - 2 for p in lo.data.polygons))
    dec = lo.modifiers.new("dec", "DECIMATE")
    dec.ratio = float(tris) / tris0
    bpy.ops.object.select_all(action="DESELECT")
    lo.select_set(True)
    bpy.context.view_layer.objects.active = lo
    bpy.ops.object.modifier_apply(modifier="dec")
    sb.layout_uv(lo)
    bpy.ops.object.shade_smooth()
    return lo, tris0


def bake():
    os.makedirs(STONES, exist_ok=True)
    sb.reset()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 64
    sc.render.bake.use_selected_to_active = True
    sc.render.bake.cage_extrusion = 0.03
    sc.render.bake.max_ray_distance = 0.09
    sc.render.bake.margin = 8

    hi = build_mummy(SEED, high=True)
    lo, tris0 = decimated_low(hi)
    hi.select_set(True)
    lo.select_set(True)
    bpy.context.view_layer.objects.active = lo
    hm = hi.data.materials[0]
    xs = [v.co.x for v in lo.data.vertices]
    ys = [v.co.y for v in lo.data.vertices]
    zs = [v.co.z for v in lo.data.vertices]
    print("MUMMY_STONE_LOW tris=%d (high %d) bounds x %.3f..%.3f depth(y) %.3f..%.3f z %.3f..%.3f" % (
        sum(len(p.vertices) - 2 for p in lo.data.polygons), tris0, min(xs), max(xs), min(ys), max(ys), min(zs), max(zs)))

    sb.set_surface(hm, False)
    img = sb.bake_target(lo, "mummy_albedo", 512, "sRGB")
    bpy.ops.object.bake(type="DIFFUSE", pass_filter={"COLOR"})
    sb.save(img, os.path.join(STONES, "stone_mummy_albedo.png"))
    img = sb.bake_target(lo, "mummy_normal", 512, "Non-Color")
    bpy.ops.object.bake(type="NORMAL", normal_space="TANGENT")
    sb.save(img, os.path.join(STONES, "stone_mummy_normal.png"))
    sb.set_surface(hm, True)
    img = sb.bake_target(lo, "mummy_fx", 512, "Non-Color")
    bpy.ops.object.bake(type="EMIT")
    sb.save(img, os.path.join(STONES, "stone_mummy_fx.png"))
    sb.set_surface(hm, False)

    bpy.ops.object.select_all(action="DESELECT")
    lo.select_set(True)
    bpy.context.view_layer.objects.active = lo
    tri_final = sum(len(p.vertices) - 2 for p in lo.data.polygons)
    bpy.ops.wm.obj_export(filepath=os.path.join(STONES, "stone_mummy.obj"), export_selected_objects=True,
                          export_materials=False, export_uv=True, export_normals=True,
                          forward_axis="NEGATIVE_Z", up_axis="Y")
    print("MUMMY_STONE_BAKED faces=%d tris=%d albedo=%d normal=%d fx=%d" % (
        len(lo.data.polygons), tri_final,
        os.path.getsize(os.path.join(STONES, "stone_mummy_albedo.png")),
        os.path.getsize(os.path.join(STONES, "stone_mummy_normal.png")),
        os.path.getsize(os.path.join(STONES, "stone_mummy_fx.png"))))


def preview():
    """Blender studio renders: row with sibling stones + 3/4 close-up of the carved mummy tile."""
    os.makedirs(PREV_DIR, exist_ok=True)
    sb.reset()
    sc = bpy.context.scene
    names = ["sun", "scarab", "mummy", "eye", "scale"]
    obs = []
    for i, nm in enumerate(names):
        if nm == "mummy":
            ob = build_mummy(SEED, high=True)
        else:
            seed = 11 + sb.ORDER.index(nm) * 7
            ob = sb.build_stone(nm, seed)
        ob.location = ((i - 2) * 1.24, 0, 0)
        obs.append(ob)
    sb.light_rig()
    bpy.ops.mesh.primitive_plane_add(size=30, location=(0, 0.5, 0), rotation=(math.radians(90), 0, 0))
    wall = bpy.context.active_object
    wm = bpy.data.materials.new("wall")
    wm.use_nodes = True
    next(nd for nd in wm.node_tree.nodes if nd.type == "BSDF_PRINCIPLED").inputs["Base Color"].default_value = sb.hexc("#6b5a6e")
    wall.data.materials.append(wm)

    cam = bpy.data.cameras.new("cam")
    cam.type = "ORTHO"
    co = bpy.data.objects.new("cam", cam)
    sc.collection.objects.link(co)
    sc.camera = co
    sc.render.engine = "CYCLES"
    sc.cycles.samples = 64
    sc.cycles.use_denoising = True
    sc.view_settings.view_transform = "Standard"

    # row: sun, scarab, mummy, eye, scale in the same studio light as stones_blender previews
    cam.ortho_scale = 6.3
    co.location = (0, -10, 0)
    co.rotation_euler = (math.radians(90), 0, 0)
    sc.render.resolution_x = 1500
    sc.render.resolution_y = 320
    sc.render.filepath = os.path.join(PREV_DIR, "mummy_tile_blender_row.png")
    bpy.ops.render.render(write_still=True)

    # 3/4 close-up of the carved wrapped mummy tile
    for ob in obs:
        if ob.name != "stone_mummy":
            ob.hide_render = True
    co.location = (-3.0, -6.2, 1.9)
    co.rotation_euler = (math.radians(73), 0, math.radians(-26))
    cam.ortho_scale = 1.55
    sc.render.resolution_x = 900
    sc.render.resolution_y = 760
    sc.render.filepath = os.path.join(PREV_DIR, "mummy_tile_blender_closeup.png")
    bpy.ops.render.render(write_still=True)

    # clay render of the exported low-poly geometry only (no albedo/normal maps): the bandage layers, lips,
    # creases, eye slit and inlaid eyes are real modeled mesh inside the block footprint
    mummy_ob = bpy.data.objects["stone_mummy"]
    lo, _ = decimated_low(mummy_ob, LOW_TRIS)
    lo.location = mummy_ob.location
    clay = bpy.data.materials.new("clay_geometry")
    clay.use_nodes = True
    cb = next(nd for nd in clay.node_tree.nodes if nd.type == "BSDF_PRINCIPLED")
    cb.inputs["Base Color"].default_value = sb.hexc("#bca78d")
    cb.inputs["Roughness"].default_value = 0.55
    lo.data.materials.clear()
    lo.data.materials.append(clay)
    mummy_ob.hide_render = True
    sc.render.filepath = os.path.join(PREV_DIR, "mummy_tile_geometry_clay.png")
    bpy.ops.render.render(write_still=True)
    print("MUMMY_STONE_PREVIEWS", PREV_DIR)


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else ["all"]
    what = args[0] if args else "all"
    if what in ("bake", "all"):
        bake()
    if what in ("preview", "all"):
        preview()
