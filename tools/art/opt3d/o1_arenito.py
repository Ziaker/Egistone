"""Option 1, "Arenito ao entardecer": the board is a slot carved in a sandstone gorge at golden hour.

References (docs/art-references.md section 17): painted sunk relief on sandstone temples (Abu Simbel, Karnak:
pigment laid in the cut, worn back to the stone at the arrises), Wadi Rum / Petra strata for the walls, the
Journey sand shader (sparse bright glitter on a noisy normal, broad "ocean" specular toward the sun).
Stones: dressed sandstone blocks, face painted in the game's pigment, glyph cut in sunk relief and gilded.
HUD: carved sandstone slabs with gilded relief numbers ("Pedra Viva", chosen for the menus on 2026-12-11)
around the living portrait (option B, accepted 2026-12-18), here a real 3D bust of the god in a niche.
"""
import math
import os

import bpy
import mathutils
import numpy as np

import base as B
import kit as K

hexc = B.hexc
SUN_TO = (-0.86, -0.32, 0.38)
SKY = [(0.0, "#f4b27c"), (0.08, "#e59a83"), (0.22, "#a9799d"), (0.5, "#5d5490"), (1.0, "#352d63")]
HAZE = "#d79b8c"
PIG = {   # face pigment, glyph (gilded) — the game's stone colours
    "sun": ("#a8442f", "#f2c45c"), "pyramid": ("#d99a2b", "#2b3f7c"), "scarab": ("#3f7d52", "#f0ddb0"),
    "ankh": ("#2f9890", "#f0ddb0"), "eye": ("#2a52a0", "#f0ddb0"), "lotus": ("#e9dfca", "#2a52a0"),
}


def sandstone_body(light="#e3bf91", mid="#c99868", dark="#8d5f45"):
    def fn(nt):
        co = K._coords(nt, "Object")
        n = K._noise(nt, 5.0, 8.0, 0.6, co)
        wv = nt.nodes.new("ShaderNodeTexWave")
        wv.bands_direction = "Z"
        wv.inputs["Scale"].default_value = 3.0
        wv.inputs["Distortion"].default_value = 5.0
        nt.links.new(co, wv.inputs["Vector"])
        t = K._math(nt, "ADD", K._math(nt, "MULTIPLY", n.outputs["Fac"], 0.75), K._math(nt, "MULTIPLY", wv.outputs["Fac"], 0.25))
        return K._ramp(nt, t, [(0.3, dark), (0.5, mid), (0.72, light)])
    return fn


def stone_mat(kind):
    face, glyph = PIG[kind]
    m = K.glyph_stone(kind, face, glyph, sandstone_body(), face_wear=0.35, glyph_metal=0.85, glyph_rough=0.32,
                      gloss=0.7, name_prefix="o1")
    return m


def interior():
    return K.rock_mat("o1_raw", "#ecc99c", "#d4a676", "#a77452", scale=6.0, strata=0.3, bump=0.25)


def sand_mat():
    m, nt, b = B.new_mat("o1_sand")
    co = K._coords(nt, "Object")
    n = K._noise(nt, 0.6, 4.0, 0.5, co)
    col = K._ramp(nt, n.outputs["Fac"], [(0.35, "#c98d63"), (0.6, "#e2ac7c"), (0.8, "#efc395")])
    col, _ = K.haze(nt, col, HAZE, 30, 140, 0.8)
    nt.links.new(col, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.78
    # ripples (wind) + glitter: a high-frequency random normal read by a glossy coat (Journey)
    wv = nt.nodes.new("ShaderNodeTexWave")
    wv.inputs["Scale"].default_value = 2.2
    wv.inputs["Distortion"].default_value = 3.0
    wv.bands_direction = "X"
    nt.links.new(co, wv.inputs["Vector"])
    bp = nt.nodes.new("ShaderNodeBump")
    bp.inputs["Strength"].default_value = 0.35
    nt.links.new(wv.outputs["Fac"], bp.inputs["Height"])
    nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    gl = nt.nodes.new("ShaderNodeTexVoronoi")
    gl.inputs["Scale"].default_value = 900.0
    gl.inputs["Randomness"].default_value = 1.0
    nt.links.new(co, gl.inputs["Vector"])
    nm = nt.nodes.new("ShaderNodeBump")
    nm.inputs["Strength"].default_value = 1.0
    nm.inputs["Distance"].default_value = 0.002
    nt.links.new(gl.outputs["Distance"], nm.inputs["Height"])
    b.inputs["Coat Weight"].default_value = 0.35
    b.inputs["Coat Roughness"].default_value = 0.04
    b.inputs["Coat Tint"].default_value = hexc("#fff0d0")
    nt.links.new(nm.outputs["Normal"], b.inputs["Coat Normal"])
    return m


def cornice_paint():
    """Painted cavetto: vertical leaves in blue, red and green on gypsum (worn), over sandstone."""
    m, nt, b = B.new_mat("o1_cornice")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Position"], sep.inputs[0])
    k = K._math(nt, "FLOOR", K._math(nt, "DIVIDE", sep.outputs["X"], 0.22))
    sel = K._math(nt, "MODULO", k, 3.0)
    c1 = K._mix(nt, "#2a4f9a", "#b03a2a", K._math(nt, "GREATER_THAN", sel, 0.5))
    c2 = K._mix(nt, c1, "#3f7d52", K._math(nt, "GREATER_THAN", sel, 1.5))
    xf = K._math(nt, "FRACT", K._math(nt, "DIVIDE", sep.outputs["X"], 0.22))
    leaf = K._smooth(nt, K._math(nt, "ABSOLUTE", K._math(nt, "SUBTRACT", xf, 0.5)), 0.36, 0.3)
    co = K._coords(nt, "Object")
    wn = K._noise(nt, 6.0, 5.0, 0.6, co)
    worn = K._smooth(nt, wn.outputs["Fac"], 0.62, 0.5)
    body = sandstone_body("#e8c497", "#cf9e6c", "#93624a")(nt)
    col = K._mix(nt, body, c2, K._math(nt, "MULTIPLY", leaf, worn))
    nt.links.new(col, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.8
    return m


def world_geometry():
    lit = K.rock_mat("o1_wall", "#e8b487", "#cf9068", "#8a5443", scale=1.1, strata=0.55, bump=0.45, tint_var=0.05)
    K.course_joints(lit, spacing=0.78, depth=0.55, col="#6a3a2c", vertical=1.7)
    shade = K.rock_mat("o1_back", "#b98f84", "#94707a", "#5a4060", scale=1.3, strata=0.5, bump=0.35)
    K.course_joints(shade, spacing=1.55, depth=0.35, col="#3e2a40", vertical=3.1)
    far = K.rock_mat("o1_far", "#edb48a", "#cd8866", "#8a5550", scale=0.12, strata=0.7, bump=0.6,
                     haze_col=HAZE, haze_d=(25, 160))
    gold = B.simple_mat("o1_gold_w", "#e1ad4e", rough=0.3, metal=1.0)
    paint = cornice_paint()
    # pylons: battered monoliths with a torus roll on the inner edge and a painted cavetto cornice
    K.tapered_box("pylonL", -3.1, -0.03, -12.7, 0.62, -1.05, 0.95, lit, batter=0.45, batter_side=-1)
    K.tapered_box("pylonR", 6.03, 9.1, -12.7, 0.62, -1.05, 0.95, lit, batter=0.45, batter_side=1)
    for nm, x in (("torusL", -0.03), ("torusR", 6.03)):
        K.cylinder(nm, 0.1, 13.3, (x, -1.05, -6.04), lit, axis="Z", verts=16)
    for nm, x0, x1 in (("corL", -3.2, 0.12), ("corR", 5.88, 9.2)):
        K.cylinder(nm + "_roll", 0.09, x1 - x0, ((x0 + x1) / 2, -1.08, 0.66), lit, axis="X", verts=16)
        K.cavetto(nm, x0, x1, 0.72, -1.08, 2.1, 0.6, 0.42, paint)
    # the approved arrow column on the right pylon, as gilded carved chevrons
    for i in range(7):
        z = -4.4 - i * 0.62
        for sgn in (-1, 1):
            K.block(f"chev{i}_{sgn}", (0.34, 0.06, 0.07), (6.62 + sgn * 0.12, -1.07, z), gold, bev=0.02,
                    rot=(0, math.radians(sgn * 35), 0))
    # back wall of the well: one dressed face in shade
    K.tapered_box("back", -0.1, 6.1, -12.7, 0.35, 0.48, 1.2, shade)
    # sand floor and dunes toward the camera
    sand = sand_mat()
    K.height_grid("sand", 120, 60, -27, 33, -40, 8,
                  lambda x, y: -12.45 + 0.2 * np.sin(x * 0.35 + y * 0.2) + 0.14 * np.sin(x * 0.9 - y * 0.5)
                  + np.clip(-(y + 2.0) * 0.08, 0, 1.2), sand)
    # the gorge beyond: cliff masses receding into haze on both sides, a mesa under the sun
    for side, x0 in ((-1, -11.0), (1, 17.0)):
        for k in range(4):
            K.block(f"gorge{side}_{k}", (9 + k * 5, 6 + k * 3, 30 + k * 8),
                    (x0 + side * (k * 9.0), 18 + k * 26, -4 + k * 4.0), far, bev=0.8, seg=2,
                    rot=(0, 0, math.radians(side * (6 + k * 5))), jitter=0.6, seed=k + (5 if side > 0 else 0))
    K.block("mesa", (110, 12, 18), (3, 170, -6), far, bev=2.0, seg=2, jitter=1.5, seed=9)


def colossus(god_meshes):
    """The god again, as a weathered colossus cut into the far cliff (sandstone, hazed)."""
    mat = K.rock_mat("o1_colossus", "#e8b083", "#c98a64", "#86544a", scale=0.9, strata=0.5, bump=0.5,
                     haze_col=HAZE, haze_d=(30, 150), tint_var=0.0)
    out = []
    for o in god_meshes:
        c = o.copy()
        c.data = o.data.copy()
        c.data.materials.clear()
        c.data.materials.append(mat)
        B.link(c)
        out.append(c)
    return out


def hud(god_name, god_inset):
    yfont = B.font("YoungSerif-Regular.ttf")
    bfont = B.font("BigShoulders-Bold.ttf")
    slab = K.rock_mat("o1_slab", "#f3d6ad", "#dcb184", "#a97a55", scale=0.02, strata=0.25, bump=0.25)
    plate = K.rock_mat("o1_plate", "#f7e2c0", "#e6c597", "#b98d63", scale=0.03, strata=0.15, bump=0.2)
    slab_dark = K.rock_mat("o1_slab_d", "#c48a68", "#a26a52", "#6a3c34", scale=0.02, strata=0.2, bump=0.3)
    gold = B.simple_mat("o1_gold", "#ebb854", rough=0.26, metal=1.0)
    lapis = B.simple_mat("o1_lapis", "#22407f", rough=0.42)
    F = 0.11                                            # text/glyph depth in front of a slab face
    # score
    K.hud_slab("h_score", 244, 104, 30, slab, 136, 68, bev=7)
    K.hud_slab("h_score_p", 226, 86, 34, lapis, 136, 68, bev=4)
    K.hud_text("h_score_lbl", "PONTOS", bfont, 22, 34, 40, gold, extrude=1.2, bevel=0.4, depth_off=F)
    sc = K.hud_text("h_score_num", "12.480", yfont, 50, 32, 82, gold, extrude=4, bevel=1.4, depth_off=F)
    B.animated_text(sc, B.score_at)
    # phase: a groove filled with lapis as the phase advances
    K.hud_slab("h_phase", 186, 96, 30, slab, 566, 62, bev=7)
    K.hud_slab("h_phase_p", 170, 80, 34, lapis, 566, 62, bev=4)
    K.hud_text("h_phase_lbl", "FASE I", bfont, 32, 490, 44, gold, extrude=1.5, bevel=0.5, depth_off=F)
    K.hud_slab("h_track", 146, 16, 36, slab_dark, 566, 86, bev=4)
    K.hud_slab("h_track_fill", 94, 10, 38, gold, 540, 86, bev=3)
    # pause
    K.hud_slab("h_pause", 50, 50, 28, slab, 688, 40, bev=7)
    for i, x in enumerate((680, 696)):
        K.hud_slab(f"h_pause{i}", 7, 24, 34, gold, x, 40, bev=2)
    # forecasts
    for nm, x, y in (("h_apep", 594, 162), ("h_mummy", 676, 166)):
        K.hud_slab(nm, 76, 62, 26, slab, x, y, bev=7)
        K.hud_slab(nm + "_p", 64, 50, 30, plate, x, y, bev=4)
    sn = K.snake_curve("h_snake", lapis, bevel=0.07)
    B.hud_obj(sn, 580, 162, depth=B.HUD_D - F, scale_px=34)
    K.hud_text("h_apep_n", "2", yfont, 32, 604, 162, gold, extrude=3, bevel=1, depth_off=F)
    K.hud_text("h_mum_n", "1", yfont, 32, 686, 166, gold, extrude=3, bevel=1, depth_off=F)
    mum = K.hud_image_plane("h_mum_g", os.path.join(B.GLYPHS, "glyph_mummy.png"), 44, 660, 166, depth_off=F)
    _recolor_mask(mum, "#8a2a22")
    # spells: carved roundels on the left pylon, pigment rising with the charge
    for i, (kind, ch) in enumerate((("scarab", 0.55), ("sun", 0.3), ("pyramid", 1.0), ("eye", 0.15))):
        y = 340 + i * 190
        K.hud_disc(f"h_sp{i}", 44, 22, slab, 58, y, bev=4)
        fm = K.fill_mat(f"o1_spf{i}", PIG[kind][0], "#7a4a3a", ch, glow="#ffcf70" if ch >= 1 else None)
        fm.node_tree.nodes["radius"].outputs[0].default_value = 34
        K.hud_disc(f"h_sp{i}_f", 34, 22, fm, 58, y, depth_off=0.02, bev=2)
        g = K.hud_image_plane(f"h_sp{i}_g", os.path.join(B.GLYPHS, f"glyph_{kind}.png"), 58, 58, y, depth_off=0.09)
        _recolor_mask(g, "#fff1c8" if ch >= 1 else "#3a1c18", emit=2.0 if ch >= 1 else 0.0)
    # god niche at the top centre, the bust is placed by god_bust()
    K.hud_slab("h_niche_back", 150, 180, 12, lapis, 360, 102, bev=6)
    K.hud_disc("h_niche_sun", 52, 8, gold, 360, 76, depth_off=-0.03)
    K.hud_slab("h_niche_l", 24, 200, 48, slab, 276, 102, bev=6)
    K.hud_slab("h_niche_r", 24, 200, 48, slab, 444, 102, bev=6)
    K.hud_slab("h_niche_lintel", 196, 28, 54, slab, 360, 10, bev=7)
    K.hud_slab("h_niche_sill", 196, 30, 64, slab, 360, 200, bev=7)
    # chain stamp (x2), shown during the second link
    st = K.hud_disc("h_chain", 34, 14, gold, 452, 176, depth_off=0.2)
    tx = K.hud_text("h_chain_t", "×2", yfont, 30, 452, 178, lapis, extrude=2, bevel=0.8, align="CENTER",
                    depth_off=0.27)
    for ob in (st, tx):
        s0 = ob.scale.copy()
        for f, k in ((1, 0.0), (B.F_BREAK2 - 3, 0.0), (B.F_BREAK2 + 2, 1.35), (B.F_BREAK2 + 7, 1.0),
                     (B.F_BREAK2 + 46, 1.0), (B.F_BREAK2 + 52, 0.0)):
            ob.scale = s0 * k
            ob.keyframe_insert("scale", frame=f)
    return {"gold": gold, "slab": slab}


def _recolor_mask(ob, col, emit=0.0):
    m = ob.data.materials[0]
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    tx = next(n for n in nt.nodes if n.type == "TEX_IMAGE")
    tx.image.colorspace_settings.name = "Non-Color"
    for l in list(b.inputs["Base Color"].links):
        nt.links.remove(l)
    b.inputs["Base Color"].default_value = hexc(col)
    for l in list(b.inputs["Alpha"].links):
        nt.links.remove(l)
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tx.outputs["Color"], sep.inputs[0])
    nt.links.new(sep.outputs[0], b.inputs["Alpha"])
    if emit:
        b.inputs["Emission Color"].default_value = hexc(col)
        b.inputs["Emission Strength"].default_value = emit


def god_bust(god_name, px=360, py_base=196, visible_h=170, frac=0.55, depth_extra=0.6, yaw=-18):
    root, meshes, tris = B.import_god(god_name)
    # bounds in the model's own space
    zs, xs = [], []
    for o in meshes:
        for v in o.data.vertices:
            w = o.matrix_world @ v.co
            zs.append(w.z)
            xs.append(w.x)
    z0, z1 = min(zs), max(zs)
    H = z1 - z0
    s_px = visible_h / (H * frac)                      # px per model unit
    holder = B.link(bpy.data.objects.new("god_holder", None))
    root.parent = holder
    B.hud_obj(holder, px, py_base, depth=B.HUD_D + depth_extra, scale_px=s_px)
    holder.rotation_euler = (math.radians(-90), math.radians(yaw), 0)
    # lift so that the top 'frac' of the body shows above the sill
    off = mathutils.Vector((0, -(z1 - H * frac), 0)) * s_px * B.hud_scale(B.HUD_D + depth_extra)
    holder.location += off
    for o in meshes:
        o.visible_shadow = False
    return holder, meshes, tris


def lights():
    K.sun_light(SUN_TO, energy=7.5, color="#ffc485", angle=1.0)
    K.area_light("bounce_sand", (3, -9, -15), 12, 160, "#f0a46e", target=(3, 0, -8))


def build(god="ra", mode="anim"):
    sc = B.reset()
    B.clear_texts()
    cam = B.camera()
    B.render_settings()
    K.sky(SKY, strength=0.75, sun_dir=(-0.2, 1.0, 0.06), sun_col="#ffe2b0", sun_size=0.04, sun_strength=6.0, el_scale=4.0)
    lights()
    world_geometry()
    B.build_board(stone_mat, interior(), K.glow_keys, animate=(mode == "anim"))
    hud(god, None)
    tris = 0
    big = []
    if os.path.exists(os.path.join(B.GODS_DIR, f"{god}_lo.glb")):
        holder, meshes, tris = god_bust(god)
        big = colossus(meshes)
    for o in big:
        o.parent = None
        o.matrix_world = mathutils.Matrix.LocRotScale(mathutils.Vector((15.5, 70, -32)),
                                                      mathutils.Euler((0, 0, math.radians(200))),
                                                      mathutils.Vector((34, 34, 34)))
    B.bloom(threshold=0.9, size=7, strength=0.6)
    return {"god_tris": tris}
