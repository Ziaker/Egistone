"""Special INK block - three visual prototypes (Egistone, 2026-12-21).

Creator's brief (docs/decisions.md section 4, item 3): the ink block paints every adjacent block (8 neighbours,
including diagonals) every 8 s, changing their types at random (the type may repeat); it turns neighbouring
special blocks into plain normal blocks of any type, never creates special blocks, does not touch negative blocks,
is universal (matches anything) and vanishes like a normal block when matched.

Three ideas for how the ink block itself looks (the effect transforms the block's own surface, no stickers):

  A  "Nanquim Escorrendo"   glossy deep indigo-black ink coats the block from the top; ragged lower edge with runs
                             and a drop that sags and returns; wet highlight.
  B  "Pigmentos em Mancha"  thick wet splashes of four pigments (carmine, lapis, malachite, ochre) with raised blobs
                             and droplets; reads as "paints any type".
  C  "Marmorizado Vivo"     animated ebru marbling: concentric ink rings (indigo, carmine, ochre, cream) that flow.

Run inside Blender MCP:
    p = r'...\\tools\\art\\ink_block_blender.py'
    exec(compile(open(p, encoding='utf-8').read(), p, 'exec'), {'__file__': p, '__name__': 'ink_builder'})
    build_row('A'); render_still_to('A', 'row')
"""
import bpy
import math
import os
import random
from mathutils import Vector, Euler

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
_p = os.path.join(REPO, "tools", "art", "sand_block_blender.py")
_g = {"__file__": _p, "__name__": "sand_helpers"}
exec(compile(open(_p, encoding="utf-8").read(), _p, "exec"), _g)
for _n in ("clear_scene", "activate", "node_math", "node_mix", "node_maprange", "node_noise", "node_bump",
           "stone_material", "import_stone", "make_box", "make_blob", "setup_studio", "render_still", "load_img"):
    globals()[_n] = _g[_n]

OUT_DIR = os.path.join(REPO, "docs", "art-previews", "bloco-tinta-3-opcoes-2026-12-21")
FRAMES = r"C:\Users\zerke\AppData\Local\Temp\claude\s\111908152878\scratchpad\ink_frames"
PITCH = 1.16
FPS = 24

CARMINE = (0.30, 0.020, 0.030, 1.0)
LAPIS = (0.020, 0.070, 0.30, 1.0)
MALACHITE = (0.020, 0.32, 0.12, 1.0)
OCHRE = (0.70, 0.36, 0.035, 1.0)
INDIGO_BLACK = (0.012, 0.016, 0.050, 1.0)
CREAM = (0.86, 0.78, 0.60, 1.0)
EGYPT_BLUE = (0.03, 0.42, 0.46, 1.0)
ORANGE = (0.80, 0.22, 0.02, 1.0)
PURPLE = (0.26, 0.04, 0.32, 1.0)
LIME_WHITE = (0.90, 0.88, 0.80, 1.0)
ROSE = (0.72, 0.16, 0.30, 1.0)
YELLOW = (0.82, 0.62, 0.02, 1.0)
TERRACOTTA = (0.34, 0.13, 0.05, 1.0)
CHARCOAL = (0.03, 0.03, 0.04, 1.0)
PIGMENTS = [CARMINE, LAPIS, MALACHITE, OCHRE, EGYPT_BLUE, ORANGE, PURPLE, LIME_WHITE, ROSE, YELLOW, TERRACOTTA, CHARCOAL]   # 12


# ------------------------------------------------------------------ node helpers

def new_mat(name):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    return mat, nt, nt.nodes["Principled BSDF"]


def mapping(nt, vec, scale=(1, 1, 1), loc=(0, 0, 0)):
    n = nt.nodes.new("ShaderNodeMapping")
    nt.links.new(vec, n.inputs["Vector"])
    n.inputs["Scale"].default_value = scale
    n.inputs["Location"].default_value = loc
    return n.outputs["Vector"]


def sep_xyz(nt, vec):
    n = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(vec, n.inputs["Vector"])
    return n.outputs["X"], n.outputs["Y"], n.outputs["Z"]


def lerp_val(nt, fac, a, b):
    """a + (b - a) * fac for scalar sockets/numbers."""
    return node_math(nt, 'ADD', a, node_math(nt, 'MULTIPLY', fac, b - a))


def stone_base_color(nt, tc):
    """Neutral grey limestone (same family as the seal block) used where ink has not reached."""
    n1 = node_noise(nt, tc.outputs["Object"], 4.5, 5.0, 0.62)
    n2 = node_noise(nt, tc.outputs["Object"], 38.0, 3.0, 0.68)
    tint = (0.62, 0.60, 0.55)
    lo = (tint[0] * 0.52, tint[1] * 0.51, tint[2] * 0.49, 1.0)
    hi = (tint[0] * 1.08, tint[1] * 1.06, tint[2] * 1.02, 1.0)
    col = node_mix(nt, n1, lo, hi)
    return node_mix(nt, node_maprange(nt, n2, 0.62, 0.86, 0.0, 0.35), col, (0.2, 0.19, 0.18, 1.0)), n2


# ------------------------------------------------------------------ Option A: Nanquim Escorrendo

def ink_coat_material(name="InkCoatA", seed=0.0):
    mat, nt, bsdf = new_mat(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    stone, n_fine = stone_base_color(nt, tc)
    run_vec = mapping(nt, tc.outputs["Object"], (15.0, 3.0, 1.1), (seed * 3.1, seed * 1.7, seed * 2.3))
    n_run = node_noise(nt, run_vec, 1.0, 3.0, 0.6)
    _, _, z = sep_xyz(nt, tc.outputs["Object"])
    # ink covers everything above a ragged edge whose runs are vertical streaks
    edge_z = node_math(nt, 'SUBTRACT', node_math(nt, 'MULTIPLY', node_math(nt, 'SUBTRACT', n_run, 0.5), 1.2), 0.10)
    d = node_math(nt, 'SUBTRACT', z, edge_z)
    mask = node_maprange(nt, d, 0.0, 0.035, 0.0, 1.0)
    col = node_mix(nt, mask, stone, INDIGO_BLACK)
    nt.links.new(col, bsdf.inputs["Base Color"])
    nt.links.new(lerp_val(nt, mask, 0.82, 0.09), bsdf.inputs["Roughness"])
    nt.links.new(node_math(nt, 'MULTIPLY', mask, 0.9), bsdf.inputs["Coat Weight"])
    bsdf.inputs["Coat Roughness"].default_value = 0.04
    # thick film with a bead along the ragged edge
    bead = node_math(nt, 'MULTIPLY', node_maprange(nt, d, 0.0, 0.05, 0.0, 1.0),
                     node_maprange(nt, d, 0.07, 0.03, 0.0, 1.0))
    h = node_math(nt, 'ADD', node_math(nt, 'MULTIPLY', mask, 0.35), node_math(nt, 'MULTIPLY', bead, 0.9))
    h = node_math(nt, 'ADD', h, node_math(nt, 'MULTIPLY', n_fine, 0.12))
    nt.links.new(node_bump(nt, h, 0.9, 0.02), bsdf.inputs["Normal"])
    return mat


def ink_glossy(name, col, rough=0.07):
    mat, nt, bsdf = new_mat(name)
    bsdf.inputs["Base Color"].default_value = col
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Coat Weight"].default_value = 0.9
    bsdf.inputs["Coat Roughness"].default_value = 0.04
    return mat


def add_run(name, x, ztop, length, w, mat, y=-0.236):
    """An ink run lying on the face: a long soft bead (squashed ellipsoid) with a heavier tip."""
    cz = ztop - length * 0.5
    b = make_blob(name, mat, half=(w, 0.022, length * 0.5), loc=(x, y, cz), seed=x * 7.3, segs=20, rings=12)
    tip = make_blob(name + "_tip", mat, half=(w * 1.5, 0.030, w * 1.55), loc=(x, y - 0.004, ztop - length), seed=x * 3.1, segs=20, rings=12)
    return b, tip


def build_ink_block_A(name, loc, seed=0.0, mats=None):
    x0, y0, z0 = loc
    stone = import_stone("sun", name, loc)
    stone.data.materials.clear()
    stone.data.materials.append(ink_coat_material("InkCoatA_" + name, seed))
    gloss = (mats or {}).get("gloss") or ink_glossy("InkGlossA_" + name, INDIGO_BLACK)
    rng = random.Random(int(seed * 100) + 5)
    runs, drops = [], []
    for i, fx in enumerate((-0.34, -0.12, 0.10, 0.31)):
        ln = 0.34 + 0.22 * rng.random()
        zt = z0 + 0.22 - 0.05 * rng.random()
        xr = x0 + fx + 0.03 * (rng.random() - 0.5)
        b, tip = add_run("%s_run%d" % (name, i), xr, zt, ln, 0.030 + 0.012 * rng.random(), gloss, y=y0 - 0.236)
        runs.append((b, tip, xr, zt - ln))
    lx, lz = min(((r[2], r[3]) for r in runs), key=lambda t: t[1])
    runs = [(r[0], r[1]) for r in runs]
    # a pending drop that sags below the longest run
    drop = make_blob(name + "_drop", gloss, half=(0.040, 0.035, 0.050), loc=(lx, y0 - 0.246, lz - 0.07), seed=2.0, segs=20, rings=12)
    drops.append(drop)
    return stone, runs, drops


# ------------------------------------------------------------------ Option B: Pigmentos em Mancha

def _pigment_ramp(nt, sock_fac):
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = 'CONSTANT'
    els = ramp.color_ramp.elements
    n_pig = len(PIGMENTS)
    els[0].position = 0.0
    els[0].color = PIGMENTS[0]
    els[1].position = 1.0 / n_pig
    els[1].color = PIGMENTS[1]
    for k in range(2, n_pig):
        e = els.new(k / n_pig)
        e.color = PIGMENTS[k]
    nt.links.new(sock_fac, ramp.inputs["Fac"])
    return ramp.outputs["Color"]


def pigment_splash_material(name="InkSplashB", seed=0.0, anim=False, f_loop=120):
    """12 pigments. Layer 1: round splashes (~41% bigger than the first version). Layer 2: a few very large splashes
    (coarser Voronoi, only some cells enabled) that cover much of the white. Both drift randomly (4D Voronoi + wandering
    mapping), so splashes are born, grow, change pigment and vanish."""
    mat, nt, bsdf = new_mat(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    stone, n_fine = stone_base_color(nt, tc)

    def mk_layer(scale, loc, w0):
        m = nt.nodes.new("ShaderNodeMapping")
        nt.links.new(tc.outputs["Object"], m.inputs["Vector"])
        m.inputs["Scale"].default_value = (scale, scale, scale)
        m.inputs["Location"].default_value = loc
        v = nt.nodes.new("ShaderNodeTexVoronoi")
        v.feature = 'F1'
        v.voronoi_dimensions = '4D'
        v.inputs["W"].default_value = w0
        v.inputs["Scale"].default_value = 1.0
        nt.links.new(m.outputs["Vector"], v.inputs["Vector"])
        sp = nt.nodes.new("ShaderNodeSeparateColor")
        nt.links.new(v.outputs["Color"], sp.inputs["Color"])
        return m, v, sp

    base1 = (seed * 2.3, seed * 1.1, seed * 3.7)
    base2 = (seed * 1.7 + 5.0, seed * 2.9, seed * 0.8 + 2.0)
    m1, v1, sp1 = mk_layer(1.57, base1, seed * 1.3)          # splashes (3.1 -> 2.2 -> 1.57: +41% then +40%)
    m2, v2, sp2 = mk_layer(0.64, base2, seed * 0.9 + 7.3)     # very large splashes
    m_edge = nt.nodes.new("ShaderNodeMapping")
    nt.links.new(tc.outputs["Object"], m_edge.inputs["Vector"])
    m_edge.inputs["Scale"].default_value = (9.0, 9.0, 9.0)
    m_edge.inputs["Location"].default_value = (seed, seed * 0.5, 0.0)
    rough_n = node_noise(nt, m_edge.outputs["Vector"], 1.0, 3.0, 0.6)
    if anim:
        rng = random.Random(int(seed * 1000) + 77)
        waves = [[(rng.uniform(0.6, 2.6), rng.uniform(0, math.tau), rng.uniform(0.10, 0.30)) for _ in range(3)] for _ in range(9)]
        for f in range(1, max(1, f_loop) + 2, 4):
            t = (f - 1) / 24.0

            def wk(ax, amp=1.0):
                return amp * sum(a_ * math.sin(fr * t + ph) for fr, ph, a_ in waves[ax])
            m1.inputs["Location"].default_value = (base1[0] + wk(0), base1[1] + wk(1), base1[2] + wk(2))
            m1.inputs["Location"].keyframe_insert("default_value", frame=f)
            m2.inputs["Location"].default_value = (base2[0] + wk(6, 0.8), base2[1] + wk(7, 0.8), base2[2] + wk(8, 0.8))
            m2.inputs["Location"].keyframe_insert("default_value", frame=f)
            m_edge.inputs["Location"].default_value = (seed + 1.4 * wk(3), seed * 0.5 + 1.4 * wk(4), 1.0 * wk(5))
            m_edge.inputs["Location"].keyframe_insert("default_value", frame=f)
            v1.inputs["W"].default_value = seed * 1.3 + t * 0.55 + 0.25 * math.sin(t * 1.7 + seed)
            v1.inputs["W"].keyframe_insert("default_value", frame=f)
            v2.inputs["W"].default_value = seed * 0.9 + 7.3 + t * 0.30 + 0.30 * math.sin(t * 1.1 + seed * 2.0)
            v2.inputs["W"].keyframe_insert("default_value", frame=f)
    ripple = node_math(nt, 'MULTIPLY', node_math(nt, 'SUBTRACT', rough_n, 0.5), 0.16)
    d1 = node_math(nt, 'ADD', v1.outputs["Distance"], node_math(nt, 'MULTIPLY', ripple, 0.71))
    d2 = node_math(nt, 'ADD', v2.outputs["Distance"], node_math(nt, 'MULTIPLY', ripple, 0.22))
    mask1 = node_maprange(nt, d1, 0.545, 0.49, 0.0, 1.0)
    # layer 2: only cells whose green channel is high are enabled; radius <= 0.44 cells so neighbours never cut them
    enable2 = node_maprange(nt, sp2.outputs["Green"], 0.50, 0.56, 0.0, 1.0)
    mask2 = node_math(nt, 'MULTIPLY', node_maprange(nt, d2, 0.43, 0.39, 0.0, 1.0), enable2)
    mask = node_math(nt, 'MAXIMUM', mask1, mask2)
    col1 = node_mix(nt, mask1, stone, _pigment_ramp(nt, sp1.outputs["Red"]))
    col = node_mix(nt, mask2, col1, _pigment_ramp(nt, sp2.outputs["Red"]))
    nt.links.new(col, bsdf.inputs["Base Color"])
    nt.links.new(lerp_val(nt, mask, 0.82, 0.16), bsdf.inputs["Roughness"])
    nt.links.new(node_math(nt, 'MULTIPLY', mask, 0.7), bsdf.inputs["Coat Weight"])
    bsdf.inputs["Coat Roughness"].default_value = 0.06
    rim1 = node_math(nt, 'MULTIPLY', node_maprange(nt, d1, 0.545, 0.50, 0.0, 1.0), node_maprange(nt, d1, 0.42, 0.50, 1.0, 0.0))
    rim2 = node_math(nt, 'MULTIPLY', node_math(nt, 'MULTIPLY', node_maprange(nt, d2, 0.43, 0.40, 0.0, 1.0), node_maprange(nt, d2, 0.33, 0.40, 1.0, 0.0)), enable2)
    rim = node_math(nt, 'MAXIMUM', rim1, rim2)
    h = node_math(nt, 'ADD', node_math(nt, 'MULTIPLY', mask, 0.4), node_math(nt, 'MULTIPLY', rim, 0.8))
    h = node_math(nt, 'ADD', h, node_math(nt, 'MULTIPLY', n_fine, 0.10))
    nt.links.new(node_bump(nt, h, 1.0, 0.02), bsdf.inputs["Normal"])
    return mat


def build_ink_block_B(name, loc, seed=0.0, mats=None, anim=False, f_loop=120):
    x0, y0, z0 = loc
    stone = import_stone("sun", name, loc)
    stone.data.materials.clear()
    stone.data.materials.append(pigment_splash_material("InkSplashB_" + name, seed, anim, f_loop))
    pg = [ink_glossy("PigB%d_%s" % (i, name), c, 0.12) for i, c in enumerate(PIGMENTS)]
    rng = random.Random(int(seed * 100) + 11)
    blobs = []
    # thick raised blobs and stuck droplets on and around the face
    spots = []
    for i, (fx, fz, r, ci) in enumerate(spots):
        fx += 0.04 * (rng.random() - 0.5)
        fz += 0.04 * (rng.random() - 0.5)
        blobs.append(make_blob("%s_blob%d" % (name, i), pg[(ci + int(seed)) % 4], half=(r, 0.028, r * 0.92),
                               loc=(x0 + fx, y0 - 0.235, z0 + fz), seed=i + seed, segs=20, rings=12))
    drops = []
    for i in range(7):
        a = math.pi * (0.15 + 0.7 * rng.random())          # fan on the ground in front of the block
        rr = 0.75 + 0.45 * rng.random()
        r = (0.030 + 0.034 * rng.random()) * 1.42 * 1.4
        drops.append(make_blob("%s_spl%d" % (name, i), pg[(i * 5) % len(pg)], half=(r * 1.5, r * 1.5, r * 0.45),
                               loc=(x0 + math.cos(a + math.pi) * rr, y0 - 0.45 - 0.55 * rng.random(), z0 - 0.5199 + r * 0.30), seed=i, segs=14, rings=8))
    return stone, blobs, drops


# ------------------------------------------------------------------ Option C: Marmorizado Vivo

def marble_material(name="InkMarbleC", seed=0.0, anim=False, f_end=144):
    mat, nt, bsdf = new_mat(name)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    n_fine = node_noise(nt, tc.outputs["Object"], 40.0, 3.0, 0.65)
    vec = mapping(nt, tc.outputs["Object"], (1.0, 1.0, 1.0), (0.18 * math.cos(seed * 2.1), 0.0, 0.15 * math.sin(seed * 3.3)))
    wave = nt.nodes.new("ShaderNodeTexWave")
    wave.wave_type = 'RINGS'
    wave.rings_direction = 'SPHERICAL'
    nt.links.new(vec, wave.inputs["Vector"])
    wave.inputs["Scale"].default_value = 1.9
    wave.inputs["Distortion"].default_value = 4.2
    wave.inputs["Detail"].default_value = 2.0
    wave.inputs["Detail Scale"].default_value = 1.4
    wave.inputs["Detail Roughness"].default_value = 0.6
    wave.inputs["Phase Offset"].default_value = seed
    if anim:
        wave.inputs["Phase Offset"].keyframe_insert("default_value", frame=1)
        wave.inputs["Phase Offset"].default_value = seed + 4.2
        wave.inputs["Phase Offset"].keyframe_insert("default_value", frame=f_end)
        wave.inputs["Phase Offset"].default_value = seed
        if mat.node_tree.animation_data and mat.node_tree.animation_data.action:
            for fc in _iter_fcurves(mat.node_tree.animation_data.action):
                for kp in fc.keyframe_points:
                    kp.interpolation = 'LINEAR'
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.interpolation = 'LINEAR'
    els = ramp.color_ramp.elements
    els[0].position = 0.00
    els[0].color = LAPIS
    els[1].position = 0.30
    els[1].color = CARMINE
    e3 = els.new(0.50)
    e3.color = OCHRE
    e4 = els.new(0.64)
    e4.color = CREAM
    e5 = els.new(0.82)
    e5.color = LAPIS
    nt.links.new(wave.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.26
    bsdf.inputs["Coat Weight"].default_value = 0.55
    bsdf.inputs["Coat Roughness"].default_value = 0.08
    h = node_math(nt, 'ADD', node_math(nt, 'MULTIPLY', wave.outputs["Fac"], 0.5), node_math(nt, 'MULTIPLY', n_fine, 0.08))
    nt.links.new(node_bump(nt, h, 0.5, 0.02), bsdf.inputs["Normal"])
    return mat


def _iter_fcurves(action):
    try:
        return list(action.fcurves)
    except Exception:
        out = []
        for layer in action.layers:
            for strip in layer.strips:
                for cb in strip.channelbags:
                    out.extend(cb.fcurves)
        return out


def build_ink_block_C(name, loc, seed=0.0, anim=False, f_end=144):
    stone = import_stone("sun", name, loc)
    stone.data.materials.clear()
    stone.data.materials.append(marble_material("InkMarbleC_" + name, seed, anim, f_end))
    return stone, [], []


BUILD_BLOCK = {"A": build_ink_block_A, "B": build_ink_block_B, "C": build_ink_block_C}


# ------------------------------------------------------------------ scenes

def _studio(video):
    clear_scene()
    sc = bpy.context.scene
    setup_studio(video=video)
    sc.render.resolution_x = 720
    sc.render.resolution_y = 720
    return sc


def set_camera(pos, target, lens=55.0):
    cam = bpy.context.scene.camera
    cam.location = Vector(pos)
    cam.rotation_euler = (Vector(target) - Vector(pos)).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lens


def build_row(opt):
    """Three ink blocks side by side, each with its own random seed (the pattern is random per block)."""
    sc = _studio(False)
    set_camera((0.0, -4.6, 0.55), (0.0, 0.0, -0.04), 46.0)
    xs = (-PITCH, 0.0, PITCH)
    for i, x in enumerate(xs):
        BUILD_BLOCK[opt]("InkBlock%d" % i, (x, 0.0, 0.0), seed=1.0 + i * 1.7)
    sc.frame_set(1)


def closeup(opt, seed=1.0):
    sc = _studio(False)
    set_camera((0.0, -3.2, 0.35), (0.0, 0.0, -0.03), 55.0)
    BUILD_BLOCK[opt]("InkBlock", (0.0, 0.0, 0.0), seed=seed)
    sc.frame_set(1)


WALL_BEFORE = ["sun", "eye", "scarab", "lotus", None, "ankh", "pyramid", "sun", "eye"]
WALL_AFTER = ["scarab", "lotus", "pyramid", "sun", None, "eye", "ankh", "sun", "ankh"]   # bottom-middle repeats "sun"


def _wall_studio():
    sc = _studio(True)
    gnd = bpy.data.objects["Ground"]
    gnd.location.z = -1.72
    set_camera((0.0, -6.9, 0.25), (0.0, 0.0, -0.02), 55.0)
    return sc


def cell_pos(i):
    r, c = divmod(i, 3)
    return ((c - 1) * PITCH, 0.0, (1 - r) * PITCH)


def build_wall(opt, painted=True, anim_frames=0):
    """3x3 wall of real stones with the ink block in the middle; painted=True shows the state after the 8 s pulse."""
    sc = _wall_studio()
    kinds = WALL_AFTER if painted else WALL_BEFORE
    for i, k in enumerate(kinds):
        if k is None:
            continue
        import_stone(k, "N%d" % i, cell_pos(i))
    BUILD_BLOCK[opt]("InkBlock", (0.0, 0.0, 0.0), seed=1.0)
    sc.frame_set(1)


# ------------------------------------------------------------------ video: the 8 s pulse paints the 8 neighbours

F_CHARGE, F_FIRE, F_HIT, F_END = 40, 50, 60, 132


def key(ob, path, f, v):
    setattr(ob, path, v)
    ob.keyframe_insert(data_path=path, frame=f)


def lin_all(ob):
    if ob.animation_data and ob.animation_data.action:
        pass


def tinted_stone(kind, name, loc, tint, f_hit):
    """Real stone whose albedo is washed with the pigment at birth and clears in 14 frames."""
    ob = import_stone(kind, name, loc)
    mat = ob.data.materials[0]
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    alb = next(n for n in nt.nodes if n.type == 'TEX_IMAGE' and n.image and n.image.name.endswith("_albedo.png"))
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = 'RGBA'
    mix.blend_type = 'MIX'
    mix.inputs[7].default_value = tint
    nt.links.new(alb.outputs["Color"], mix.inputs[6])
    nt.links.new(mix.outputs[2], bsdf.inputs["Base Color"])
    mix.inputs[0].default_value = 0.0
    mix.inputs[0].keyframe_insert("default_value", frame=1)
    mix.inputs[0].default_value = 0.0
    mix.inputs[0].keyframe_insert("default_value", frame=f_hit - 1)
    mix.inputs[0].default_value = 0.92
    mix.inputs[0].keyframe_insert("default_value", frame=f_hit)
    mix.inputs[0].default_value = 0.0
    mix.inputs[0].keyframe_insert("default_value", frame=f_hit + 16)
    return ob


def projectile_material(opt, i):
    if opt == "A":
        return ink_glossy("ProjA%d" % i, INDIGO_BLACK)
    if opt == "B":
        return ink_glossy("ProjB%d" % i, PIGMENTS[(i * 5 + 2) % len(PIGMENTS)], 0.12)
    return marble_material("ProjC%d" % i, seed=float(i))


def build_video(opt):
    sc = _wall_studio()
    sc.frame_start = 1
    sc.frame_end = F_END
    sc.render.resolution_x = 640
    sc.render.resolution_y = 640
    neighbours = [i for i in range(9) if i != 4]
    tint = {"A": INDIGO_BLACK, "B": None, "C": None}[opt]
    wash = {"B": PIGMENTS, "C": [LAPIS, CARMINE, OCHRE]}.get(opt)
    for n_i, i in enumerate(neighbours):
        pos = cell_pos(i)
        dist = math.hypot(pos[0], pos[2])
        f_hit = F_HIT + (0 if dist < 1.3 else 3)
        old = import_stone(WALL_BEFORE[i], "Old%d" % i, pos)
        key(old, "scale", 1, (1, 1, 1))
        key(old, "scale", f_hit - 1, (1, 1, 1))
        key(old, "scale", f_hit, (0.001, 0.001, 0.001))
        t = tint if tint else wash[n_i % len(wash)]
        new = tinted_stone(WALL_AFTER[i], "New%d" % i, pos, t, f_hit)
        key(new, "scale", 1, (0.001, 0.001, 0.001))
        key(new, "scale", f_hit - 1, (0.001, 0.001, 0.001))
        key(new, "scale", f_hit, (1.14, 1.14, 1.14))
        key(new, "scale", f_hit + 5, (1.0, 1.0, 1.0))
        # ink projectile from the ink block to the neighbour
        mat = projectile_material(opt, n_i)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=18, ring_count=10, radius=0.15, location=(0, -0.36, 0))
        pj = bpy.context.active_object
        pj.name = "Proj%d" % i
        pj.data.materials.append(mat)
        bpy.ops.object.shade_smooth()
        ux, uz = pos[0] / dist, pos[2] / dist
        start = (ux * 0.52, -0.36, uz * 0.52)          # leaves from the edge of the ink block toward its target
        key(pj, "scale", 1, (0.001, 0.001, 0.001))
        key(pj, "scale", F_FIRE - 1, (0.001, 0.001, 0.001))
        key(pj, "location", F_FIRE - 1, start)
        key(pj, "scale", F_FIRE, (1.0, 1.0, 1.0))
        key(pj, "location", f_hit - 1, (pos[0], -0.36, pos[2]))
        key(pj, "scale", f_hit - 1, (1.15, 0.8, 1.15))
        key(pj, "scale", f_hit, (0.001, 0.001, 0.001))
    # the ink block
    stone, runs_or_blobs, drops = BUILD_BLOCK[opt]("InkBlock", (0.0, 0.0, 0.0), seed=1.0, **({"anim": True, "f_end": F_END} if opt == "C" else ({"anim": True, "f_loop": F_END - 1} if opt == "B" else {})))
    key(stone, "scale", 1, (1, 1, 1))
    key(stone, "scale", F_CHARGE, (1, 1, 1))
    key(stone, "scale", F_CHARGE + 5, (1.07, 1.07, 0.90))
    key(stone, "scale", F_FIRE, (0.95, 0.95, 1.08))
    key(stone, "scale", F_FIRE + 8, (1, 1, 1))
    if opt == "A":
        # the pending drop sags (grows, stretches downward) and is reabsorbed
        d = drops[0]
        key(d, "scale", 1, (0.2, 0.2, 0.2))
        key(d, "scale", 18, (1.0, 1.0, 1.35))
        key(d, "location", 18, d.location.copy())
        loc2 = d.location.copy()
        loc2.z -= 0.07
        key(d, "location", 34, loc2)
        key(d, "scale", 34, (0.9, 0.9, 1.7))
        key(d, "location", F_FIRE, d.location.copy())
        key(d, "scale", F_FIRE, (0.2, 0.2, 0.2))
        loc3 = d.location.copy()
        key(d, "location", 1, loc3)
        key(d, "location", 66, loc3)
        key(d, "scale", 66, (0.2, 0.2, 0.2))
        key(d, "scale", 90, (1.0, 1.0, 1.35))
        key(d, "scale", F_END, (0.9, 0.9, 1.6))
        for b, tip in runs_or_blobs:
            for ob in (b, tip):
                key(ob, "scale", 1, (1, 1, 1))
                key(ob, "scale", F_FIRE, (1, 1, 1))
                key(ob, "scale", F_FIRE + 8, (1.1, 1.0, 1.25))
                key(ob, "scale", F_END, (1.0, 1.0, 1.2))
    if opt == "B":
        for i, ob in enumerate(runs_or_blobs):
            for f, s in ((1, 1.0), (22 + 4 * i, 1.08), (46 + 3 * i, 1.0), (F_FIRE, 1.16), (F_FIRE + 8, 1.0), (F_END, 1.0)):
                key(ob, "scale", f, (s, s, s))
        for i, ob in enumerate(drops):
            key(ob, "scale", 1, (1, 1, 1))
            key(ob, "scale", F_FIRE - 1, (1, 1, 1))
            key(ob, "scale", F_FIRE + 2, (1.5, 1.5, 1.5))
            key(ob, "scale", F_FIRE + 12, (1, 1, 1))
    sc.frame_set(1)
    print("INK VIDEO BUILT", opt)


def render_stills(opt):
    out = os.path.join(OUT_DIR, "img")
    os.makedirs(out, exist_ok=True)
    closeup(opt)
    render_still(os.path.join(out, "blender_%s_close.png" % opt))
    build_row(opt)
    render_still(os.path.join(out, "blender_%s_row.png" % opt))
    build_wall(opt, painted=True)
    render_still(os.path.join(out, "blender_%s_wall.png" % opt))


def render_frames(opt, f0, f1):
    d = os.path.join(FRAMES, opt)
    os.makedirs(d, exist_ok=True)
    sc = bpy.context.scene
    sc.frame_start, sc.frame_end = f0, f1
    sc.render.filepath = os.path.join(d, "f")
    sc.render.image_settings.file_format = 'PNG'
    bpy.ops.render.render(animation=True)
    sc.frame_start, sc.frame_end = 1, F_END
    print("INK FRAMES", opt, f0, f1)


# ------------------------------------------------------------------ B: colours moving on the block (loop) for Motion Lens

LOOP_F = 240


def build_B_loop():
    """Close-up of ONE pigment ink block: the splashes drift over the face on a closed path and the block sways
    a few degrees so the wet highlights travel. 12 pigments, random (non-looping) pigment motion over 10 s."""
    sc = _studio(False)
    set_camera((0.0, -3.2, 0.35), (0.0, 0.0, -0.03), 55.0)
    stone, blobs, drops = build_ink_block_B("InkBlock", (0.0, 0.0, 0.0), seed=1.0, anim=True, f_loop=LOOP_F)
    steps = 24                                  # two 5 s sway periods over the clip
    for k in range(steps + 1):
        f = 1 + round(k * LOOP_F / steps)
        a = math.tau * k / 12.0
        stone.rotation_euler = Euler((0.035 * math.sin(a + 0.8), 0.0, math.radians(7.0) * math.sin(a)), 'XYZ')
        stone.keyframe_insert(data_path="rotation_euler", frame=f)
    sc.frame_start, sc.frame_end = 1, LOOP_F + 1
    sc.frame_set(1)
    return stone


def rig_B_loop_for_motion_lens(stone):
    """Motion Lens only analyses armatures: one bone (along world Y, so bone axes == world axes) carries the sway and the
    stone is parented to it. The pigment drift itself is shader animation, which Motion Lens cannot see."""
    sc = bpy.context.scene
    stone.animation_data_clear()
    stone.rotation_euler = (0.0, 0.0, 0.0)
    bpy.ops.object.select_all(action='DESELECT')
    bpy.ops.object.armature_add(location=(0, 0, 0))
    arm = bpy.context.active_object
    arm.name = "InkRig"
    bpy.ops.object.mode_set(mode='EDIT')
    eb = arm.data.edit_bones[0]
    eb.name = "block"
    eb.head = (0, 0, 0)
    eb.tail = (0, 0.5, 0)
    eb.roll = 0.0
    bpy.ops.object.mode_set(mode='OBJECT')
    stone.parent = arm
    stone.parent_type = 'BONE'
    stone.parent_bone = "block"
    stone.matrix_parent_inverse.identity()
    stone.location = (0, -0.5, 0)       # bone-parented objects sit at the bone tail
    pb = arm.pose.bones["block"]
    pb.rotation_mode = 'XYZ'
    steps = 24                                  # two 5 s sway periods over the clip
    for k in range(steps + 1):
        f = 1 + round(k * LOOP_F / steps)
        a = math.tau * k / 12.0
        pb.rotation_euler = Euler((0.035 * math.sin(a + 0.8), 0.0, math.radians(7.0) * math.sin(a)), 'XYZ')
        pb.keyframe_insert('rotation_euler', frame=f)
    sc.frame_set(1)
    return arm
