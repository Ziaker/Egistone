"""Shared base for the three full art-direction options (2026-12-18).

Same framing as the game (720x1280 portrait, board 6 x 12 cells, row 0 at z = 0, cell (r, c) centre at
(c + 0.5, y, -(r + 0.5)), camera on -y looking +y), the same stack layout, the same 8 s gameplay beat
(swap, match of three, break, fall, chain x2), and helpers every option uses: stone block mesh, glyph
masks, fractured chunks, HUD layer parented to the camera, text that changes per frame.

Each option module (o1_arenito, o2_faianca, o3_nilometro) supplies materials, the world around the well,
the god niche and the HUD. Run inside Blender (live via MCP or headless with blender -b -P run.py).
"""
import math
import os

import bmesh
import bpy
import mathutils
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", "..", ".."))
GLYPHS = os.path.join(ROOT, "tools", "art", "stones")
FONTS = os.path.join(ROOT, "assets", "fonts")
GODS_DIR = os.path.join(HERE, "gods")
NAMES = ["sun", "pyramid", "scarab", "ankh", "eye", "lotus"]
FPS = 24
NF = 192                      # 8 s beat
CAM_D = 30.0
EYE_Z = -1.6
HUD_D = 12.0                  # HUD layer distance from the camera (lit by the scene, casts no shadow)


# ------------------------------------------------------------------ utilities
def hexc(h, a=1.0):
    h = h.lstrip("#")
    c = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    return [((v + 0.055) / 1.055) ** 2.4 if v > 0.04045 else v / 12.92 for v in c] + [a]


def reset():
    sc = bpy.context.scene
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coll in (bpy.data.meshes, bpy.data.materials, bpy.data.lights, bpy.data.cameras, bpy.data.curves,
                 bpy.data.node_groups, bpy.data.actions, bpy.data.particles):
        for d in list(coll):
            coll.remove(d)
    for im in list(bpy.data.images):
        if im.users == 0:
            bpy.data.images.remove(im)
    for c in list(sc.collection.children):
        sc.collection.children.unlink(c)
    bpy.app.handlers.frame_change_pre.clear()
    sc.frame_start, sc.frame_end = 1, NF
    sc.render.fps = FPS
    return sc


def link(ob, coll=None):
    (coll or bpy.context.scene.collection).objects.link(ob)
    return ob


def node(nt, kind, loc=(0, 0), **kw):
    nd = nt.nodes.new(kind)
    nd.location = loc
    for k, v in kw.items():
        if k in nd.inputs:
            nd.inputs[k].default_value = v
        else:
            setattr(nd, k, v)
    return nd


def new_mat(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    return m, nt, b


def simple_mat(name, col, rough=0.6, metal=0.0, emit=None, emit_s=0.0):
    m, nt, b = new_mat(name)
    b.inputs["Base Color"].default_value = hexc(col) if isinstance(col, str) else col
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = hexc(emit)
        b.inputs["Emission Strength"].default_value = emit_s
    return m


def glyph_image(name, suffix=""):
    path = os.path.join(GLYPHS, f"glyph_{name}{suffix}.png")
    im = bpy.data.images.load(path, check_existing=True)
    im.colorspace_settings.name = "Non-Color"
    return im


def font(name):
    p = os.path.join(FONTS, name)
    for f in bpy.data.fonts:
        if f.filepath and os.path.normpath(bpy.path.abspath(f.filepath)) == os.path.normpath(p):
            return f
    return bpy.data.fonts.load(p)


# ------------------------------------------------------------------ camera and render
def camera(res=(720, 1280)):
    cam = bpy.data.cameras.new("cam")
    cam.lens = 36.0 * CAM_D / 16.0
    cam.sensor_fit = "AUTO"
    centre_z = -((1280 / 2) - 210) / 80.0
    cam.shift_y = (centre_z - EYE_Z) / 16.0
    cam.clip_start = 0.5
    cam.clip_end = 600
    ob = link(bpy.data.objects.new("cam", cam))
    ob.location = (3.0, -0.4 - CAM_D, EYE_Z)
    ob.rotation_euler = (math.radians(90), 0, 0)
    sc = bpy.context.scene
    sc.camera = ob
    sc.render.resolution_x, sc.render.resolution_y = res
    return ob


def screen_to_hud(px, py, depth=HUD_D):
    """Game-space pixel (720x1280, origin top-left) -> local point in the camera frame at a given depth."""
    cam = bpy.context.scene.camera.data
    h = 16.0 * depth / CAM_D          # visible height at that depth
    w = h * 720 / 1280
    sy = cam.shift_y * h              # shift moves the frame up by shift * height... (sensor fit = vertical)
    x = (px / 720 - 0.5) * w
    y = (0.5 - py / 1280) * h + sy
    return mathutils.Vector((x, y, -depth))


def hud_scale(depth=HUD_D):
    """World units per game pixel at the HUD depth."""
    return (16.0 * depth / CAM_D) / 1280.0


def hud_root():
    root = bpy.data.objects.get("HUD")
    if root:
        return root
    root = link(bpy.data.objects.new("HUD", None))
    root.parent = bpy.context.scene.camera
    return root


def hud_obj(ob, px, py, depth=HUD_D, scale_px=1.0, rot=(0, 0, 0)):
    """Attach a HUD object; its local units are game pixels * scale_px (1 unit = 1 px when scale_px = 1)."""
    ob.parent = hud_root()
    ob.location = screen_to_hud(px, py, depth)
    s = hud_scale(depth) * scale_px
    ob.scale = (s, s, s)
    ob.rotation_euler = rot
    ob.visible_shadow = False
    return ob


def render_settings(engine_quality="final"):
    sc = bpy.context.scene
    for eng in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            sc.render.engine = eng
            break
        except TypeError:
            pass
    ee = sc.eevee
    for attr, val in (("taa_render_samples", 64 if engine_quality == "final" else 16), ("use_raytracing", True),
                      ("use_shadows", True), ("shadow_ray_count", 2), ("shadow_step_count", 8),
                      ("use_volumetric_shadows", True), ("volumetric_tile_size", "4"),
                      ("fast_gi_method", "GLOBAL_ILLUMINATION"), ("use_fast_gi", True)):
        try:
            setattr(ee, attr, val)
        except (AttributeError, TypeError):
            pass
    try:
        ee.ray_tracing_options.resolution_scale = "1"
    except Exception:
        pass
    sc.view_settings.view_transform = "AgX"
    sc.view_settings.look = "AgX - Base Contrast"
    sc.render.film_transparent = False
    sc.render.image_settings.file_format = "PNG"


def bloom(threshold=0.85, size=7, mix=0.0, strength=1.0):
    sc = bpy.context.scene
    sc.use_nodes = True
    try:
        tree = sc.compositing_node_group
        if tree is None:
            tree = bpy.data.node_groups.new("comp", "CompositorNodeTree")
            sc.compositing_node_group = tree
    except AttributeError:
        tree = sc.node_tree
    for n in list(tree.nodes):
        tree.nodes.remove(n)
    rl = tree.nodes.new("CompositorNodeRLayers")
    gl = tree.nodes.new("CompositorNodeGlare")
    for attr, val in (("glare_type", "BLOOM"), ("quality", "HIGH"), ("threshold", threshold), ("size", size),
                      ("mix", mix)):
        try:
            setattr(gl, attr, val)
        except (AttributeError, TypeError):
            if attr in gl.inputs:
                try:
                    gl.inputs[attr.capitalize() if attr != "glare_type" else attr].default_value = val
                except Exception:
                    pass
    for key, val in (("Threshold", threshold), ("Strength", strength), ("Size", size / 9.0)):
        if key in gl.inputs:
            try:
                gl.inputs[key].default_value = val
            except Exception:
                pass
    tree.links.new(rl.outputs["Image"], gl.inputs["Image"])
    out = None
    for kind in ("CompositorNodeComposite", "NodeGroupOutput"):
        try:
            out = tree.nodes.new(kind)
            break
        except RuntimeError:
            continue
    if out.bl_idname == "NodeGroupOutput":
        if not tree.interface.items_tree:
            tree.interface.new_socket("Image", in_out="OUTPUT", socket_type="NodeSocketColor")
        tree.links.new(gl.outputs["Image"], out.inputs[0])
    else:
        tree.links.new(gl.outputs["Image"], out.inputs["Image"])
    return gl


# ------------------------------------------------------------------ board layout and beat
def stack_layout(seed=20261218):
    rng = np.random.default_rng(seed)
    heights = [7, 9, 6, 8, 7, 5]
    grid = [[-1] * 6 for _ in range(12)]
    for c in range(6):
        for k in range(heights[c]):
            r = 11 - k
            while True:
                t = int(rng.integers(0, 6))
                bad = (r <= 9 and grid[r + 1][c] == t and grid[r + 2][c] == t) or \
                      (c >= 2 and grid[r][c - 1] == t and grid[r][c - 2] == t)
                if not bad:
                    break
            grid[r][c] = t
    return grid


def beat_grid():
    """The scripted moment: three ankhs on row 8 break (cols 1-3), the stones above fall, and the suns in
    column 4 (rows 9-11) are already lined up as the next link of the chain."""
    g = stack_layout()
    for c in (1, 2, 3):
        g[8][c] = 3
    for r in (9, 10, 11):
        g[r][4] = 0
    # keep the falling columns from making accidental lines
    return g


# frames of the beat (24 fps, 192 frames)
F_SWAP = (18, 26)          # the player's swap that completes the trio
F_GLOW1 = (26, 52)         # the trio lights up
F_BREAK1 = 52
F_FALL = (64, 76)          # stones above fall one cell
F_GLOW2 = (78, 100)        # the suns light up: chain x2
F_BREAK2 = 100
F_SETTLE = 130


# ------------------------------------------------------------------ stone block mesh
def stone_mesh(name="stone", w=1.0, d=0.62, h=1.0, bev=0.075, seg=3, front_cuts=0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= w
        v.co.y *= d
        v.co.z *= h
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bev, segments=seg, profile=0.5, affect="EDGES",
                    clamp_overlap=True)
    if front_cuts:
        front = [f for f in bm.faces if f.normal.y < -0.9]
        bmesh.ops.subdivide_edges(bm, edges=list({e for f in front for e in f.edges}), cuts=front_cuts,
                                  use_grid_fill=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    uv = me.uv_layers.new(name="UVMap")
    for poly in me.polygons:
        for li in poly.loop_indices:
            co = me.vertices[me.loops[li].vertex_index].co
            uv.data[li].uv = ((co.x + w / 2) / w, (co.z + h / 2) / h)
    for p in me.polygons:
        p.use_smooth = True
    return me


def tri_count(me):
    return sum(len(p.vertices) - 2 for p in me.polygons)


# ------------------------------------------------------------------ fracture (pre-cut chunks, cheap in game)
def fracture(me_src, cuts, seed, interior):
    rng = np.random.default_rng(seed)
    pieces = []
    bm0 = bmesh.new()
    bm0.from_mesh(me_src)
    pieces.append(bm0)
    for _ in range(cuts):
        nxt = []
        for bm in pieces:
            no = mathutils.Vector(rng.normal(size=3)).normalized()
            co = mathutils.Vector(rng.uniform(-0.16, 0.16, 3))
            for keep in (0, 1):
                b2 = bm.copy()
                geom = b2.verts[:] + b2.edges[:] + b2.faces[:]
                res = bmesh.ops.bisect_plane(b2, geom=geom, plane_co=co, plane_no=no, clear_inner=keep == 0,
                                             clear_outer=keep == 1)
                cut = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
                if cut:
                    f = bmesh.ops.holes_fill(b2, edges=cut, sides=0)
                    for face in f["faces"]:
                        face.material_index = len(me_src.materials)
                if len(b2.faces) > 3:
                    nxt.append(b2)
                else:
                    b2.free()
            bm.free()
        pieces = nxt
    out = []
    for bm in pieces:
        me = bpy.data.meshes.new("chunk")
        bm.to_mesh(me)
        bm.free()
        for m in me_src.materials:
            me.materials.append(m)
        me.materials.append(interior)
        out.append(me)
    return out


def recenter(ob):
    me = ob.data
    c = sum((v.co for v in me.vertices), mathutils.Vector()) / max(1, len(me.vertices))
    me.transform(mathutils.Matrix.Translation(-c))
    ob.location = ob.location + c
    return c


# ------------------------------------------------------------------ animated board
def key_vis(ob, frame, on):
    """Hide/show for render and viewport from a frame on (constant interpolation)."""
    ob.hide_render = not on
    ob.hide_viewport = not on
    ob.keyframe_insert("hide_render", frame=frame)
    ob.keyframe_insert("hide_viewport", frame=frame)


def set_constant(ob):
    if ob.animation_data and ob.animation_data.action:
        for fc in _fcurves(ob.animation_data.action):
            if fc.data_path in ("hide_render", "hide_viewport"):
                for kp in fc.keyframe_points:
                    kp.interpolation = "CONSTANT"


def _fcurves(action):
    try:
        return list(action.fcurves)
    except AttributeError:
        out = []
        for layer in action.layers:
            for strip in layer.strips:
                for bag in strip.channelbags:
                    out.extend(bag.fcurves)
        return out


def ease_keys(ob, path, frames_vals, index=-1):
    for f, v in frames_vals:
        setattr(ob, path, v) if index < 0 else None
        if index >= 0:
            getattr(ob, path)[index] = v
        ob.keyframe_insert(path, index=index, frame=f)


def build_board(stone_mat, interior_mat, glow_fn, coll=None, y=-0.31, scale=0.94, animate=True, seed=7,
                mesh_kw=None):
    """Places every stone. stone_mat(kind) -> material, glow_fn(mat, frames) animates a material's glow.
    Returns dict with objects per cell and the list of breaking objects."""
    grid = beat_grid()
    rng = np.random.default_rng(seed)
    meshes = {}
    mesh_kw = mesh_kw or {}
    for i, k in enumerate(NAMES):
        me = stone_mesh("stone_" + k, **mesh_kw)
        me.materials.append(stone_mat(k))
        meshes[k] = me
    cells = {}
    for r in range(13):
        for c in range(6):
            t = grid[r][c] if r < 12 else int(rng.integers(0, 6))
            if t < 0:
                continue
            kind = NAMES[t]
            ob = link(bpy.data.objects.new(f"s{r}_{c}", meshes[kind]), coll)
            ob.location = (c + 0.5, y, -(r + 0.5))
            ob.rotation_euler = (math.radians(rng.uniform(-1.2, 1.2)), math.radians(rng.uniform(-1.6, 1.6)),
                                 math.radians(rng.uniform(-1.2, 1.2)))
            ob.scale = (scale,) * 3
            cells[(r, c)] = ob
    if not animate:
        return cells, grid, meshes
    rise = 0.22                                          # the whole stack creeps up during the 8 s
    holder = link(bpy.data.objects.new("stack", None), coll)
    for ob in cells.values():
        ob.parent = holder
    holder.location = (0, 0, 0)
    holder.keyframe_insert("location", frame=1)
    holder.location = (0, 0, rise)
    holder.keyframe_insert("location", frame=NF)
    for fc in _fcurves(holder.animation_data.action):
        for kp in fc.keyframe_points:
            kp.interpolation = "LINEAR"
    # swap: the ankh at (8,3) came from (8,4) while the sun went the other way (player's move)
    a, b = cells[(8, 3)], cells[(8, 4)]
    for ob, x0, x1 in ((a, 4.5, 3.5), (b, 3.5, 4.5)):
        ob.location.x = x0
        ob.keyframe_insert("location", index=0, frame=F_SWAP[0])
        ob.location.x = x1
        ob.keyframe_insert("location", index=0, frame=F_SWAP[1])
    # first link: the trio lights and breaks
    breaking1 = [cells[(8, c)] for c in (1, 2, 3)]
    breaking2 = [cells[(r, 4)] for r in (9, 10, 11)]
    for ob in breaking1 + breaking2:
        ob.data = ob.data.copy()
        ob.data.materials[0] = ob.data.materials[0].copy()
    for i, ob in enumerate(breaking1):
        glow_fn(ob.data.materials[0], [(1, 0.0), (F_GLOW1[0] + 2 * i, 0.0), (F_GLOW1[0] + 8 + 2 * i, 1.0),
                                       (F_BREAK1 - 4, 0.75), (F_BREAK1, 1.4)])
        pulse(ob, F_GLOW1[0] + 2 * i, F_BREAK1)
    for i, ob in enumerate(breaking2):
        glow_fn(ob.data.materials[0], [(1, 0.0), (F_GLOW2[0] + 2 * i, 0.0), (F_GLOW2[0] + 8 + 2 * i, 1.0),
                                       (F_BREAK2 - 4, 0.75), (F_BREAK2, 1.4)])
        pulse(ob, F_GLOW2[0] + 2 * i, F_BREAK2)
    chunks = []
    chunks += shatter(breaking1, F_BREAK1, interior_mat, holder, seed=11)
    chunks += shatter(breaking2, F_BREAK2, interior_mat, holder, seed=23)
    # stones above the first trio fall one cell, with a little squash on landing
    for c in (1, 2, 3):
        for r in range(0, 8):
            ob = cells.get((r, c))
            if not ob or ob in breaking1:
                continue
            z0 = -(r + 0.5)
            ob.location.z = z0
            ob.keyframe_insert("location", index=2, frame=F_FALL[0] + (7 - r))
            for k in range(1, 7):
                t = k / 6
                ob.location.z = z0 - t * t
                ob.keyframe_insert("location", index=2, frame=F_FALL[0] + (7 - r) + k)
            ob.scale = (scale * 1.04, scale, scale * 0.86)
            ob.keyframe_insert("scale", frame=F_FALL[0] + (7 - r) + 7)
            ob.scale = (scale,) * 3
            ob.keyframe_insert("scale", frame=F_FALL[0] + (7 - r) + 12)
            ob.scale = (scale,) * 3
            ob.keyframe_insert("scale", frame=F_FALL[0] + (7 - r) + 6)
    # the stones above the suns (rows < 9 in column 4) fall three cells after the second break
    for r in range(0, 9):
        ob = cells.get((r, 4))
        if not ob or ob in breaking2:
            continue
        z0 = -(r + 0.5)
        f0 = F_BREAK2 + 12 + (8 - r)
        ob.keyframe_insert("location", index=2, frame=f0)
        for k in range(1, 11):
            t = k / 10
            ob.location.z = z0 - 3 * t * t
            ob.keyframe_insert("location", index=2, frame=f0 + k)
        ob.scale = (scale * 1.05, scale, scale * 0.84)
        ob.keyframe_insert("scale", frame=f0 + 11)
        ob.scale = (scale,) * 3
        ob.keyframe_insert("scale", frame=f0 + 16)
        ob.keyframe_insert("scale", frame=f0 + 10)
    return cells, grid, meshes, chunks


def pulse(ob, f0, f1):
    s = ob.scale[0]
    ob.keyframe_insert("scale", frame=f0)
    ob.scale = (s * 1.06,) * 3
    ob.keyframe_insert("scale", frame=f0 + 5)
    ob.scale = (s * 0.99,) * 3
    ob.keyframe_insert("scale", frame=f0 + 10)
    ob.scale = (s * 1.03,) * 3
    ob.keyframe_insert("scale", frame=f1 - 2)
    ob.scale = (s,) * 3


def shatter(obs, frame, interior, parent, seed):
    rng = np.random.default_rng(seed)
    out = []
    for i, ob in enumerate(obs):
        key_vis(ob, 1, True)
        key_vis(ob, frame, False)
        set_constant(ob)
        base = ob.location.copy()
        for k, me in enumerate(fracture(ob.data, 3, seed * 10 + i, interior)):
            ch = link(bpy.data.objects.new(f"chunk_{ob.name}_{k}", me), None)
            ch.parent = parent
            ch.scale = ob.scale
            ch.location = base
            c = recenter(ch)
            c = mathutils.Vector((c.x * ob.scale[0], c.y * ob.scale[1], c.z * ob.scale[2]))
            ch.location = base + c
            key_vis(ch, 1, False)
            key_vis(ch, frame, True)
            key_vis(ch, frame + 30, False)
            set_constant(ch)
            d = c.normalized() if c.length > 1e-4 else mathutils.Vector((0, -1, 0))
            v = mathutils.Vector((d.x * 3.2 + rng.uniform(-1, 1), -2.5 - rng.uniform(0, 3.5), d.z * 2.6 + 3.0))
            rv = mathutils.Vector(rng.uniform(-9, 9, 3))
            p0 = ch.location.copy()
            for kf in range(0, 31, 2):
                t = kf / FPS
                ch.location = p0 + v * t + mathutils.Vector((0, 0, -9.8 * 0.5 * t * t))
                ch.keyframe_insert("location", frame=frame + kf)
                ch.rotation_euler = (rv.x * t, rv.y * t, rv.z * t)
                ch.keyframe_insert("rotation_euler", frame=frame + kf)
                sc = ob.scale[0] * (1.0 if kf < 14 else max(0.0, 1 - (kf - 14) / 16))
                ch.scale = (sc,) * 3
                ch.keyframe_insert("scale", frame=frame + kf)
            out.append(ch)
    return out


# ------------------------------------------------------------------ per-frame text (score, multiplier)
_TEXTS = []


def animated_text(ob, fn):
    """fn(frame) -> string; registered on frame change (also during render)."""
    _TEXTS.append((ob.name, fn))
    if _text_handler not in bpy.app.handlers.frame_change_pre:
        bpy.app.handlers.frame_change_pre.append(_text_handler)


def _text_handler(scene, *a):
    f = scene.frame_current
    for name, fn in _TEXTS:
        ob = bpy.data.objects.get(name)
        if ob:
            s = fn(f)
            if ob.data.body != s:
                ob.data.body = s


def clear_texts():
    _TEXTS.clear()


def score_at(f):
    s = 12480
    if f >= F_BREAK1 + 2:
        s += min(1, (f - F_BREAK1 - 2) / 14) * 640
    if f >= F_BREAK2 + 2:
        s += min(1, (f - F_BREAK2 - 2) / 16) * 1280
    return f"{int(round(s)):,}".replace(",", ".")


def text_obj(name, body, fnt, size=40, extrude=0.0, bevel=0.0, align="LEFT", mat=None):
    cu = bpy.data.curves.new(name, "FONT")
    cu.body = body
    cu.font = fnt
    cu.size = size
    cu.extrude = extrude
    cu.bevel_depth = bevel
    cu.bevel_resolution = 2
    cu.align_x = align
    cu.align_y = "CENTER"
    ob = link(bpy.data.objects.new(name, cu))
    if mat:
        cu.materials.append(mat)
    return ob


def chain_flag(f):
    return f >= F_BREAK2 - 2 and f < F_BREAK2 + 48


# ------------------------------------------------------------------ god model
def import_god(name, max_tris=10000):
    """Imports the Tripo GLB of a god, decimates to the triangle cap (UVs kept), returns the root object."""
    path = os.path.join(GODS_DIR, f"{name}_lo.glb")
    if not os.path.exists(path):
        path = os.path.join(GODS_DIR, f"{name}.glb")
    before = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=path)
    new = [o for o in bpy.data.objects if o not in before]
    meshes = [o for o in new if o.type == "MESH"]
    for o in meshes:
        tris = tri_count(o.data)
        if tris > max_tris:
            dec = o.modifiers.new("dec", "DECIMATE")
            dec.ratio = max_tris / tris * 0.98
            bpy.context.view_layer.objects.active = o
            for s in bpy.context.selected_objects:
                s.select_set(False)
            o.select_set(True)
            bpy.ops.object.modifier_apply(modifier="dec")
    root = next((o for o in new if o.parent is None), new[0])
    total = sum(tri_count(o.data) for o in meshes)
    return root, meshes, total
