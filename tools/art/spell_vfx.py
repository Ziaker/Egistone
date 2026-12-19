"""Ra's spell VFX, designed in Blender (creator's order 2026-12-08: build the effects in Blender, see them with
Blender's vision, real shaders). Research and rules: docs/art-references.md §11.

Shape language: Amarna Aten reliefs (straight rays ending in small open hands), the winged sun disk, the Wadjet eye,
inlaid gold / lapis / carnelian / faience. Light is banded like gold leaf (constant colour ramps), not soft plasma.

Coordinates are the target frame's: board cell (r, c) centre = (c + 0.5, -0.3, -(r + 0.5)); the camera looks along +Y.
Run inside Blender (live through the MCP, or headless): exec(open(path).read()); then call the builders.
"""
import math
import bpy
import bmesh
from mathutils import Vector, Matrix

COL = "spell_fx"
GOLD_BANDS = [(0.0, "#7a3d0c"), (0.28, "#c8811f"), (0.55, "#f2b84a"), (0.8, "#fff0c2")]


def hexc(h, a=1.0):
    h = h.lstrip("#")
    srgb = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
    lin = [c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4 for c in srgb]
    return (*lin, a)


def fx_collection():
    c = bpy.data.collections.get(COL)
    if c is None:
        c = bpy.data.collections.new(COL)
        bpy.context.scene.collection.children.link(c)
    return c


def clear_fx():
    c = bpy.data.collections.get(COL)
    if c is None:
        return
    for o in list(c.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def link(ob):
    fx_collection().objects.link(ob)
    return ob


# ---------------------------------------------------------------------------------------------------------------
# Materials: banded gold light (gold leaf catching the sun), driven by facing so every rod reads as a carved,
# rounded bar: dark amber rim, gold body, pale hot spine.
# ---------------------------------------------------------------------------------------------------------------

def _ramp(nt, stops):
    r = nt.nodes.new("ShaderNodeValToRGB")
    r.color_ramp.interpolation = "CONSTANT"
    els = r.color_ramp.elements
    while len(els) > 1:
        els.remove(els[-1])
    els[0].position = stops[0][0]
    els[0].color = hexc(stops[0][1])
    for p, h in stops[1:]:
        e = els.new(p)
        e.color = hexc(h)
    return r


def banded_light(name, stops=GOLD_BANDS, strength=4.0, alpha=1.0, pulses=0.0):
    """Emission with a constant (posterized) colour ramp over the facing ratio.
    `pulses` > 0 adds bright bands every 1/pulses metres along local Z (animate the node "pulse_phase")."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.35
    inv = nt.nodes.new("ShaderNodeMath")
    inv.operation = "SUBTRACT"
    inv.inputs[0].default_value = 1.0
    nt.links.new(lw.outputs["Facing"], inv.inputs[1])
    ramp = _ramp(nt, stops)
    nt.links.new(inv.outputs[0], ramp.inputs["Fac"])
    if pulses:
        # bright bands sliding down the length (the light pours): object-space Z sawtooth, posterized, added on
        # top of the facing value before the ramp
        tc = nt.nodes.new("ShaderNodeTexCoord")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(tc.outputs["Object"], sep.inputs[0])
        mul = nt.nodes.new("ShaderNodeMath")
        mul.operation = "MULTIPLY"
        mul.inputs[1].default_value = pulses
        nt.links.new(sep.outputs["Z"], mul.inputs[0])
        add_t = nt.nodes.new("ShaderNodeMath")
        add_t.operation = "ADD"
        add_t.name = "pulse_phase"
        add_t.inputs[1].default_value = 0.0
        nt.links.new(mul.outputs[0], add_t.inputs[0])
        fr = nt.nodes.new("ShaderNodeMath")
        fr.operation = "FRACT"
        nt.links.new(add_t.outputs[0], fr.inputs[0])
        st = nt.nodes.new("ShaderNodeMath")
        st.operation = "GREATER_THAN"
        st.inputs[1].default_value = 0.5
        nt.links.new(fr.outputs[0], st.inputs[0])
        sc = nt.nodes.new("ShaderNodeMath")
        sc.operation = "MULTIPLY"
        sc.inputs[1].default_value = 0.16
        nt.links.new(st.outputs[0], sc.inputs[0])
        add = nt.nodes.new("ShaderNodeMath")
        add.operation = "ADD"
        add.use_clamp = True
        nt.links.new(inv.outputs[0], add.inputs[0])
        nt.links.new(sc.outputs[0], add.inputs[1])
        nt.links.new(add.outputs[0], ramp.inputs["Fac"])
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = strength
    nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
    if alpha < 1.0:
        tr = nt.nodes.new("ShaderNodeBsdfTransparent")
        mix = nt.nodes.new("ShaderNodeMixShader")
        mix.inputs["Fac"].default_value = alpha
        nt.links.new(tr.outputs[0], mix.inputs[1])
        nt.links.new(em.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs["Surface"])
        m.surface_render_method = "BLENDED"
    else:
        nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def inlay(name, base, rough=0.35, metal=1.0, emit=None, emit_strength=0.0):
    """Solid inlaid material (gold leaf, lapis, carnelian, faience) for the sun disk and wings."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = next(n for n in m.node_tree.nodes if n.type == "BSDF_PRINCIPLED")
    b.inputs["Base Color"].default_value = hexc(base)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emit:
        b.inputs["Emission Color"].default_value = hexc(emit)
        b.inputs["Emission Strength"].default_value = emit_strength
    return m


# ---------------------------------------------------------------------------------------------------------------
# Shapes
# ---------------------------------------------------------------------------------------------------------------

def _mesh_obj(name, bm, mat=None):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    if mat:
        me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    return link(ob)


def _extrude_outline(pts, depth):
    """A flat silhouette (list of (x, z)) extruded along Y, centred."""
    bm = bmesh.new()
    vs = [bm.verts.new((x, -depth / 2, z)) for x, z in pts]
    f = bm.faces.new(vs)
    r = bmesh.ops.extrude_face_region(bm, geom=[f])
    for v in [e for e in r["geom"] if isinstance(e, bmesh.types.BMVert)]:
        v.co.y += depth
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return bm


def aten_hand(name, mat, size=0.26):
    """An Amarna hand at the end of a ray: open, four fingers side by side (notched apart), thumb out to the side,
    palm facing the viewer, pointing down (-Z). Origin at the wrist."""
    s = size
    pts = [(-0.26, 0.0), (0.26, 0.0),                       # wrist
           (0.34, -0.36), (0.66, -0.44), (0.80, -0.58),      # thumb, out and down
           (0.70, -0.68), (0.44, -0.64), (0.40, -0.70),
           (0.40, -1.30), (0.33, -1.38), (0.26, -1.30),      # index
           (0.22, -0.92), (0.18, -1.42), (0.10, -1.50), (0.02, -1.42),   # middle
           (-0.02, -0.92), (-0.06, -1.40), (-0.14, -1.47), (-0.22, -1.39),  # ring
           (-0.24, -0.90), (-0.28, -1.22), (-0.34, -1.29), (-0.40, -1.20),  # little
           (-0.40, -0.66)]
    bm = _extrude_outline([(x * s, z * s) for x, z in pts], s * 0.3)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=s * 0.025, segments=1, affect="EDGES")
    return _mesh_obj(name, bm, mat)


def aim(ob, direction):
    """Points an object built along -Z at `direction` (in the XZ plane)."""
    ob.rotation_euler = (0, math.atan2(-direction.x, -direction.z), 0)


def ray_rod(name, mat, length, r0=0.05, r1=0.032, segs=10):
    """A straight Aten ray: a tapering round rod hanging from its origin down -Z."""
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segs, radius1=r0, radius2=r1, depth=length)
    bmesh.ops.translate(bm, verts=bm.verts, vec=(0, 0, -length / 2))
    return _mesh_obj(name, bm, mat)


def sun_disk(name, radius=0.62):
    """Ra's disk as an Amarna Aten: a plain gold-leaf disk with a thin raised rim and a carnelian heart; the
    light is in the rays, not in a glowing ball."""
    gold = inlay("fx_gold_leaf", "#d9952e", 0.3, 1.0, "#ffae3d", 0.9)
    carn = inlay("fx_carnelian", "#8e2a17", 0.45, 0.0, "#ff5a2a", 0.15)
    obs = []
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=48, radius1=radius, radius2=radius, depth=0.14)
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "X"))
    bmesh.ops.bevel(bm, geom=[e for e in bm.edges], offset=0.04, segments=3, affect="EDGES")
    obs.append(_mesh_obj(name + "_face", bm, gold))
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=40, radius1=radius * 0.62, radius2=radius * 0.62, depth=0.1)
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "X"))
    bmesh.ops.bevel(bm, geom=[e for e in bm.edges], offset=0.03, segments=3, affect="EDGES")
    heart = _mesh_obj(name + "_heart", bm, carn)
    heart.location.y = -0.05
    heart.scale = (0.7, 0.4, 0.7)
    obs.append(heart)
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, segments=48, radius=radius)
    ring = _mesh_obj(name + "_rim", bm, gold)
    ring.modifiers.new("skin", "SKIN")
    for v in ring.data.skin_vertices[0].data:
        v.radius = (0.035, 0.035)
    ring.rotation_euler = (math.radians(90), 0, 0)
    ring.location.y = -0.08
    obs.append(ring)
    return obs


# ---------------------------------------------------------------------------------------------------------------
# Sun Beam A — "Hands of the Aten": the disk rises over the aimed column with its fan of hand-ended rays; at the
# strike one great ray drives down the column and its hands splay over the floor of the well.
# ---------------------------------------------------------------------------------------------------------------

def fan(prefix, centre, r_start, angles_deg, length, hand_size, thick, ray_m, hand_m):
    obs = []
    for i, deg in enumerate(angles_deg):
        a = math.radians(deg)
        d = Vector((math.cos(a), 0, math.sin(a)))
        top = centre + d * r_start
        L = length(a) if callable(length) else length
        rod = ray_rod(f"{prefix}ray{i}", ray_m, L, thick, thick * 0.75)
        rod.location = top
        aim(rod, d)
        h = aten_hand(f"{prefix}hand{i}", hand_m, hand_size)
        h.location = top + d * L
        aim(h, d)
        obs += [rod, h]
    return obs


def shaft(name, x, y, z_top, z_bot, r_top, r_bot, mat):
    bm = bmesh.new()
    L = z_top - z_bot
    bmesh.ops.create_cone(bm, cap_ends=False, segments=24, radius1=r_bot, radius2=r_top, depth=L)
    bmesh.ops.translate(bm, verts=bm.verts, vec=(x, y, (z_top + z_bot) / 2))
    return _mesh_obj(name, bm, mat)


def sun_beam_aten(col=3, y=-1.4, z_disk=0.25, floor=-11.75):
    clear_fx()
    cx = col + 0.5
    for o in sun_disk("ra_disk", 0.5):
        o.location += Vector((cx, y, z_disk))
    ray_m = banded_light("fx_ray", strength=1.3)
    hand_m = banded_light("fx_hand", stops=[(0.0, "#5e2c08"), (0.25, "#a8651a"), (0.55, "#e09a32"), (0.85, "#ffd07a")],
                          strength=1.1)
    fan("top_", Vector((cx, y + 0.06, z_disk)), 0.54, [-150 + 120 * i / 8 for i in range(9)],
        lambda a: 1.5 - 0.4 * abs(math.cos(a)), 0.34, 0.05, ray_m, hand_m)
    veil = banded_light("fx_veil", stops=[(0.0, "#c8811f"), (0.5, "#f2b84a"), (0.85, "#fff0c2")], strength=1.0, alpha=0.35)
    body = banded_light("fx_body", strength=1.05, alpha=0.75, pulses=0.7)
    core = banded_light("fx_core", stops=[(0.0, "#f2b84a"), (0.4, "#ffe2a0"), (0.8, "#fff4d8")], strength=0.95)
    zt = z_disk - 0.45
    shaft("shaft_veil", cx, y + 0.3, zt, floor, 0.3, 0.62, veil)
    shaft("shaft_body", cx, y + 0.3, zt, floor, 0.2, 0.42, body)
    shaft("shaft_core", cx, y + 0.3, zt, floor, 0.07, 0.14, core)
    fan("foot_", Vector((cx, y + 0.2, floor)), 0.45, [0, 28, 152, 180], 0.7, 0.3, 0.05, ray_m, hand_m)



# ---------------------------------------------------------------------------------------------------------------
# Sun Beam B — "Winged disk": Behdety's winged sun spreads over the column; at the strike it folds its wings and
# dives, a wake of stacked feather-chevrons behind it, and throws its wings open across the floor of the well.
# ---------------------------------------------------------------------------------------------------------------

def feather(name, mat, length, width):
    """One stylised feather: a long rounded blade, pointing down -Z from its quill."""
    pts = [(-width * 0.5, 0.0), (width * 0.5, 0.0), (width * 0.5, -length * 0.82), (0.0, -length), (-width * 0.5, -length * 0.82)]
    bm = _extrude_outline(pts, width * 0.25)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=width * 0.08, segments=1, affect="EDGES")
    return _mesh_obj(name, bm, mat)


def wing(prefix, side, root, span=2.3, droop=0.0):
    """A temple-gate wing: three tiers of feathers laid along the span and pointing outward-down like the winged
    disk over a gateway (gold coverts on top, turquoise, then long lapis primaries). side = -1 left, +1 right."""
    gold = inlay("fx_gold_leaf", "#d9952e", 0.3, 1.0, "#ffae3d", 0.9)
    turq = inlay("fx_faience", "#2a9d93", 0.35, 0.0, "#3fd6c8", 0.35)
    lapis = inlay("fx_lapis", "#1f3f8c", 0.3, 0.0, "#3a6be0", 0.3)
    obs = []
    tiers = [(gold, 0.34, 0.15, 0.06, 8, 0.75), (turq, 0.6, 0.17, -0.1, 9, 0.9), (lapis, 1.0, 0.19, -0.3, 10, 1.0)]
    for t, (m, L, W, dz, n, reach) in enumerate(tiers):
        for i in range(n):
            u = (i + 0.5) / n
            x = root.x + side * (0.3 + u * span * reach)
            z = root.z + dz - droop * u * u
            f = feather(f"{prefix}f{t}_{i}", m, L * (0.75 + 0.45 * u), W)
            f.location = (x, root.y + 0.03 * (2 - t), z)
            # feathers sweep outward: near the disk they hang, at the tip they point along the span
            f.rotation_euler = (0, -side * math.radians(25 + 55 * u), 0)
            obs.append(f)
    return obs


def winged_disk(prefix, at, span=2.3, droop=0.0):
    obs = sun_disk(prefix + "disk", 0.42)
    for o in obs:
        o.location += at
    for side in (-1, 1):
        obs += wing(f"{prefix}w{side}", side, at + Vector((0, 0.05, 0.12)), span, droop)
    return obs


def chevron(name, mat, width, height, thick):
    w, h, t = width, height, thick
    pts = [(-w, 0.0), (0.0, -h), (w, 0.0), (w, t), (0.0, -h + t * 1.6), (-w, t)]
    bm = _extrude_outline(pts, 0.08)
    return _mesh_obj(name, bm, mat)


def sun_beam_winged(col=3, y=-1.4, z_strike=-10.6, z_top=0.25):
    clear_fx()
    cx = col + 0.5
    winged_disk("wd_", Vector((cx, y, z_strike)), span=2.0, droop=-0.25)
    # the wake: a herringbone of light-feathers down the column, fading and thinning toward the top
    trail = banded_light("fx_trail", stops=[(0.0, "#5e2c08"), (0.25, "#a8651a"), (0.55, "#e09a32"), (0.85, "#ffd07a")], strength=1.0)
    n = 20
    for i in range(n):
        k = i / (n - 1)
        z = z_strike + 0.7 + k * (z_top - z_strike - 0.7)
        for side in (-1, 1):
            f = feather(f"wake{i}_{side}", trail, 0.62 * (1.0 - 0.4 * k), 0.17 * (1.0 - 0.3 * k))
            f.location = (cx + side * 0.04, y + 0.1, z)
            f.rotation_euler = (0, -side * math.radians(140), 0)


# ---------------------------------------------------------------------------------------------------------------
# Sun Beam C — "Eye of Ra": the Wadjet eye opens over the column; its tear-line drops as an inlaid gold band edged
# in lapis down the whole column and curls at the floor into the eye's spiral.
# ---------------------------------------------------------------------------------------------------------------

def _curve(name, pts, mat, bevel, cyclic=False):
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    cu.bevel_depth = bevel
    cu.bevel_resolution = 3
    sp = cu.splines.new("POLY")
    sp.points.add(len(pts) - 1)
    for p, q in zip(sp.points, pts):
        p.co = (q[0], q[1], q[2], 1)
    sp.use_cyclic_u = cyclic
    sp.use_smooth = True
    ob = bpy.data.objects.new(name, cu)
    cu.materials.append(mat)
    return link(ob)


def _bez(p0, p1, p2, n=24):
    return [tuple((1 - t) ** 2 * a + 2 * (1 - t) * t * b + t * t * c for a, b, c in zip(p0, p1, p2))
            for t in [i / n for i in range(n + 1)]]


def wadjet(prefix, at, s=1.0):
    """The Eye of Ra at scale s, centred on its iris, as an inlay: lapis lines, faience white, carnelian iris."""
    lapis = inlay("fx_lapis", "#1f3f8c", 0.3, 0.0, "#3a6be0", 0.3)
    white = inlay("fx_eye_white", "#efe6d0", 0.5, 0.0, "#fff4dc", 0.25)
    carn = inlay("fx_carnelian", "#8e2a17", 0.45, 0.0, "#ff5a2a", 0.15)
    gold = inlay("fx_gold_leaf", "#d9952e", 0.3, 1.0, "#ffae3d", 0.9)
    X, Y, Z = at
    P = lambda x, z: (X + x * s, Y, Z + z * s)
    up = _bez(P(-1.0, 0.0), P(0.0, 0.62), P(1.0, 0.05))
    lo = _bez(P(1.0, 0.05), P(0.1, -0.5), P(-1.0, 0.0))
    obs = [_curve(prefix + "lid", up + lo[1:], lapis, 0.06 * s, True)]
    # white of the eye: a filled almond
    bm = bmesh.new()
    vs = [bm.verts.new((x, Y + 0.03, z)) for x, _, z in up + lo[1:-1]]
    bm.faces.new(vs)
    obs.append(_mesh_obj(prefix + "white", bm, white))
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=32, radius1=0.24 * s, radius2=0.24 * s, depth=0.06)
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "X"))
    iris = _mesh_obj(prefix + "iris", bm, carn)
    iris.location = (X - 0.05 * s, Y - 0.02, Z + 0.06 * s)
    iris.scale = (1.0, 0.5, 1.0)
    obs.append(iris)
    obs.append(_curve(prefix + "brow", _bez(P(-1.05, 0.62), P(0.0, 0.98), P(1.2, 0.6)), lapis, 0.09 * s))
    obs.append(_curve(prefix + "tail", _bez(P(1.0, 0.05), P(1.5, 0.05), P(1.95, 0.08), 10), lapis, 0.055 * s))
    obs.append(_curve(prefix + "rim", _bez(P(-1.0, 0.0), P(0.0, 0.66), P(1.0, 0.05)), gold, 0.025 * s))
    return obs


def sun_beam_eye(col=3, y=-1.4, z_eye=-0.2, floor=-11.75):
    clear_fx()
    cx = col + 0.5
    s = 0.95
    wadjet("eye_", (cx, y, z_eye), s)
    lapis = inlay("fx_lapis", "#1f3f8c", 0.3, 0.0, "#3a6be0", 0.3)
    band = banded_light("fx_band", stops=[(0.0, "#6a3208"), (0.12, "#a8651a"), (0.3, "#e09a32"), (0.55, "#f2b84a")],
                        strength=1.0, pulses=0.7)
    top = z_eye - 0.3 * s
    bot = floor + 0.55
    # the tear line: a flattened rod of banded gold between two lapis edges, straight down the column
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=False, segments=24, radius1=0.36, radius2=0.3, depth=top - bot)
    bmesh.ops.scale(bm, verts=bm.verts, vec=(1.0, 0.25, 1.0))
    bmesh.ops.translate(bm, verts=bm.verts, vec=(cx, y, (top + bot) / 2))
    _mesh_obj("tear_band", bm, band)
    for k, (dx0, dx1) in enumerate(((-0.3, -0.37), (0.3, 0.37))):
        _curve(f"tear_edge{k}", [(cx + dx0, y - 0.1, top), (cx + dx1, y - 0.1, bot)], lapis, 0.055)
    # the curl at the foot: the Wadjet's spiral, gold-filled, rolling out along the floor
    pts = []
    for i in range(80):
        t = i / 79
        a = math.radians(180) + t * math.radians(600)
        r = 0.62 * (1 - t) ** 0.8 + 0.06
        pts.append((cx + 0.62 + r * math.cos(a), y - 0.1, bot - 0.05 + r * math.sin(a) * 0.8))
    _curve("spiral", [(cx - 0.33, y - 0.1, bot)] + pts, lapis, 0.065)
    _curve("spiral_gold", [(p[0], p[1] + 0.03, p[2]) for p in pts], band, 0.12)


# ---------------------------------------------------------------------------------------------------------------
# Line cut: the stroke the player drew, as an authored shape
# ---------------------------------------------------------------------------------------------------------------

def uv_banded(name, stops, strength=1.0, axis="Y", alpha=1.0):
    """Posterized emission across a ribbon (UV.y 0 = back edge, 1 = cutting edge)."""
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    uv = nt.nodes.new("ShaderNodeUVMap")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(uv.outputs["UV"], sep.inputs[0])
    ramp = _ramp(nt, stops)
    nt.links.new(sep.outputs[axis], ramp.inputs["Fac"])
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = strength
    nt.links.new(ramp.outputs["Color"], em.inputs["Color"])
    if alpha < 1.0:
        tr = nt.nodes.new("ShaderNodeBsdfTransparent")
        mix = nt.nodes.new("ShaderNodeMixShader")
        mix.inputs["Fac"].default_value = alpha
        nt.links.new(tr.outputs[0], mix.inputs[1])
        nt.links.new(em.outputs[0], mix.inputs[2])
        nt.links.new(mix.outputs[0], out.inputs["Surface"])
        m.surface_render_method = "BLENDED"
    else:
        nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def path_points(corners, step=0.06, corner_r=0.45):
    """A polyline through `corners` (x, z) with rounded corners, resampled at `step`."""
    import numpy as np
    pts = [Vector((corners[0][0], 0, corners[0][1]))]
    for i in range(1, len(corners) - 1):
        a = Vector((corners[i - 1][0], 0, corners[i - 1][1]))
        b = Vector((corners[i][0], 0, corners[i][1]))
        c = Vector((corners[i + 1][0], 0, corners[i + 1][1]))
        p0 = b + (a - b).normalized() * corner_r
        p1 = b + (c - b).normalized() * corner_r
        pts.append(p0)
        for k in range(1, 8):
            t = k / 8
            pts.append((1 - t) ** 2 * p0 + 2 * (1 - t) * t * b + t * t * p1)
        pts.append(p1)
    pts.append(Vector((corners[-1][0], 0, corners[-1][1])))
    out = [pts[0]]
    for i in range(1, len(pts)):
        a, b = pts[i - 1], pts[i]
        n = max(1, int((b - a).length / step))
        for k in range(1, n + 1):
            out.append(a.lerp(b, k / n))
    return out


def ribbon(name, pts, y, width_fn, mat, offset_fn=None):
    """Flat strip along pts facing the camera. width_fn(u) gives the width at arc fraction u; the strip spans from
    -w*(1-offset) to +w*offset across the path normal (offset_fn(u), default 0.5 = centred)."""
    L = [0.0]
    for i in range(1, len(pts)):
        L.append(L[-1] + (pts[i] - pts[i - 1]).length)
    tot = L[-1]
    bm = bmesh.new()
    uvl = bm.loops.layers.uv.new()
    rows = []
    for i, p in enumerate(pts):
        u = L[i] / tot
        a, b = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        t = (b - a).normalized()
        nrm = Vector((-t.z, 0, t.x))
        w = width_fn(u)
        o = offset_fn(u) if offset_fn else 0.5
        v0 = bm.verts.new((p.x - nrm.x * w * (1 - o), y, p.z - nrm.z * w * (1 - o)))
        v1 = bm.verts.new((p.x + nrm.x * w * o, y, p.z + nrm.z * w * o))
        rows.append((v0, v1, u))
    for (a0, a1, ua), (b0, b1, ub) in zip(rows, rows[1:]):
        f = bm.faces.new((a0, b0, b1, a1))
        for loop, uvv in zip(f.loops, ((ua, 0), (ub, 0), (ub, 1), (ua, 1))):
            loop[uvl].uv = uvv
    return _mesh_obj(name, bm, mat)


def khopesh(name, mat_blade, mat_hilt, s=1.0):
    """The khopesh, Egypt's sickle-sword: a straight neck then a hooked crescent blade. Built pointing +X."""
    blade = []
    for i in range(25):
        a = math.radians(200 - 200 * i / 24)
        blade.append((1.05 + 0.55 * math.cos(a), 0.55 * math.sin(a) - 0.05))
    inner = []
    for i in range(25):
        a = math.radians(-10 + 190 * i / 24)
        inner.append((1.15 + 0.36 * math.cos(a), 0.36 * math.sin(a) - 0.05))
    pts = [(0.0, -0.06), (0.55, -0.06)] + blade + inner[::-1][:-1] + [(0.55, 0.06), (0.0, 0.06)]
    bm = _extrude_outline([(x * s, z * s) for x, z in pts], 0.06 * s)
    b = _mesh_obj(name + "_blade", bm, mat_blade)
    bm = _extrude_outline([(x * s, z * s) for x, z in [(-0.55, -0.07), (0.02, -0.09), (0.02, 0.09), (-0.55, 0.07)]], 0.1 * s)
    h = _mesh_obj(name + "_hilt", bm, mat_hilt)
    return [b, h]


L_CORNERS = [(1.5, -5.6), (1.5, -11.5), (5.4, -11.5)]


def crescent(name, centre, radius, a0, a1, width, y, mat):
    """A slash smear: an arc from a0 to a1 (degrees, in the XZ plane), tapered to points at both ends, the
    leading end sharper. UV.y runs from the inside (0) to the outside cutting edge (1)."""
    pts = []
    for i in range(33):
        a = math.radians(a0 + (a1 - a0) * i / 32)
        pts.append(Vector((centre.x + radius * math.cos(a), 0, centre.z + radius * math.sin(a))))
    return ribbon(name, pts, y, lambda u: width * (math.sin(math.pi * min(u, 0.999)) ** 0.7) * (0.55 + 0.45 * u), mat,
                  lambda u: 0.9 if a1 > a0 else 0.1)


def slashes_along(pts, seg_len=2.4, bulge=0.38, width=0.55):
    """Splits any drawn stroke into overlapping windows ~seg_len long; each window becomes one crescent smear that
    follows the stroke but bulges to alternate sides (the swings of a two-handed khopesh flurry). Returns a list of
    (points, width_fn) ready for ribbon()."""
    L = [0.0]
    for i in range(1, len(pts)):
        L.append(L[-1] + (pts[i] - pts[i - 1]).length)
    tot = L[-1]
    n = max(1, round(tot / (seg_len * 0.8)))
    step = (tot - seg_len) / max(1, n - 1) if n > 1 else 0.0
    out = []
    for k in range(n):
        s0 = min(k * step, max(0.0, tot - seg_len))
        s1 = min(tot, s0 + seg_len)
        sub = [(p, l) for p, l in zip(pts, L) if s0 <= l <= s1]
        side = 1 if k % 2 == 0 else -1
        cps = []
        for j, (p, l) in enumerate(sub):
            t = (l - s0) / max(1e-4, s1 - s0)
            a = sub[max(j - 1, 0)][0]
            b = sub[min(j + 1, len(sub) - 1)][0]
            tg = (b - a).normalized()
            nrm = Vector((-tg.z, 0, tg.x))
            cps.append(p + nrm * side * bulge * math.sin(math.pi * t))
        out.append((cps, lambda u: width * (math.sin(math.pi * min(u, 0.999)) ** 0.6) * (0.45 + 0.55 * u)))
    return out


def line_cut_khopesh(y=-1.2):
    """A — Khopesh: the stroke becomes a flurry of sickle-sword swings: overlapping crescent smears that follow the
    drawn path and bulge to alternate sides, banded bronze to white-gold with the hot edge outside; the stroke
    itself stays as the thin slit they cut."""
    clear_fx()
    pts = path_points(L_CORNERS)
    smear = uv_banded("fx_smear", [(0.0, "#4a2410"), (0.2, "#8a4a10"), (0.45, "#d99330"), (0.72, "#f7c75a"), (0.9, "#fff3cf")], 1.1)
    slit = uv_banded("fx_edge", [(0.0, "#f7c75a"), (0.35, "#fff3cf"), (0.65, "#f7c75a")], 1.4)
    ribbon("cut_slit", pts, y - 0.03, lambda u: 0.05, slit)
    for i, (cps, wf) in enumerate(slashes_along(pts)):
        ribbon(f"slash{i}", cps, y + 0.02 * i, wf, smear, lambda u, i=i: 0.85 if i % 2 == 0 else 0.15)



def scarab(name, at, heading, s=1.0):
    """Khepri as an amulet: lapis wing-cases split by a gold line, gold head and legs, pushing the sun ahead."""
    lapis = inlay("fx_lapis", "#1f3f8c", 0.3, 0.0, "#3a6be0", 0.3)
    gold = inlay("fx_gold_leaf", "#d9952e", 0.3, 1.0, "#ffae3d", 0.9)
    carn = inlay("fx_carnelian", "#8e2a17", 0.45, 0.0, "#ff5a2a", 0.15)
    obs = []
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=12, radius=0.5)
    bmesh.ops.scale(bm, verts=bm.verts, vec=(0.62 * s, 0.32 * s, 0.82 * s))
    body = _mesh_obj(name + "_body", bm, lapis)
    obs.append(body)
    for side in (-1, 1):
        line = _curve(f"{name}_seam{side}", [(0, -0.17 * s, 0.32 * s), (side * 0.02 * s, -0.17 * s, -0.36 * s)], gold, 0.02 * s)
        obs.append(line)
        for k in range(3):
            z0 = (0.2 - 0.22 * k) * s
            leg = _curve(f"{name}_leg{side}{k}", [(side * 0.28 * s, -0.02, z0), (side * 0.55 * s, -0.02, z0 + (0.12 - 0.1 * k) * s),
                                                   (side * 0.62 * s, -0.02, z0 - 0.08 * s)], gold, 0.03 * s)
            obs.append(leg)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=8, radius=0.2 * s)
    bmesh.ops.scale(bm, verts=bm.verts, vec=(1.2, 0.7, 0.8))
    head = _mesh_obj(name + "_head", bm, gold)
    head.location = (0, 0, 0.5 * s)
    obs.append(head)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=32, radius1=0.32 * s, radius2=0.32 * s, depth=0.12 * s)
    bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "X"))
    sun = _mesh_obj(name + "_sun", bm, carn)
    sun.location = (0, -0.05, 0.98 * s)
    obs.append(sun)
    rim = _curve(name + "_sunrim", [(0.32 * s * math.cos(a), -0.12, 0.98 * s + 0.32 * s * math.sin(a))
                                    for a in [i * math.tau / 32 for i in range(33)]], gold, 0.03 * s)
    obs.append(rim)
    root = bpy.data.objects.new(name, None)
    link(root)
    for o in obs:
        o.parent = root
    root.location = at
    root.rotation_euler = (0, math.atan2(heading.x, heading.z), 0)
    return root


def line_cut_scarab(y=-1.2):
    """B — Khepri's path: the scarab rolls the sun along the stroke; behind it a groove of light is pressed into
    the stones, beaded with little sun prints where the ball rolled."""
    clear_fx()
    pts = path_points(L_CORNERS)
    groove = uv_banded("fx_groove", [(0.0, "#5e2c08"), (0.18, "#c8811f"), (0.4, "#f7c75a"), (0.6, "#fff0c2"),
                                     (0.82, "#f7c75a"), (0.92, "#c8811f")], 1.1)
    ribbon("groove", pts, y, lambda u: 0.26 * min(1.0, u * 6.0), groove)
    bead = banded_light("fx_bead", stops=[(0.0, "#8e2a17"), (0.4, "#e0603a"), (0.75, "#ffc08a")], strength=1.0)
    L = 0.0
    nxt = 0.6
    for i in range(1, len(pts) - 6):
        L += (pts[i] - pts[i - 1]).length
        if L >= nxt:
            nxt += 0.55
            bm = bmesh.new()
            bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.1, radius2=0.1, depth=0.06)
            bmesh.ops.rotate(bm, verts=bm.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.radians(90), 3, "X"))
            b = _mesh_obj(f"print{i}", bm, bead)
            b.location = (pts[i].x, y - 0.05, pts[i].z)
    head = pts[-1]
    tg = (pts[-1] - pts[-5]).normalized()
    scarab("khepri", Vector((head.x - tg.x * 0.6, y - 0.2, head.z - tg.z * 0.6)), tg, 0.9)


def line_cut_reed(y=-1.2):
    """C — Thoth's reed: the stroke is written with a broad reed pen held at 45 degrees: black ink with a gold-leaf
    rim, thick where the stroke runs across the nib and hairline where it runs along it; flecks of gold leaf lift
    off the wet ink."""
    clear_fx()
    pts = path_points(L_CORNERS, corner_r=0.3)
    ink = uv_banded("fx_ink", [(0.0, "#f2b84a"), (0.1, "#3a1e10"), (0.22, "#120c0a"), (0.78, "#120c0a"), (0.9, "#3a1e10"),
                               (0.97, "#f2b84a")], 1.0)
    nib = math.radians(45)

    def w(u, _pts=pts):
        i = min(len(_pts) - 2, int(u * (len(_pts) - 1)))
        t = (_pts[i + 1] - _pts[i])
        a = math.atan2(t.z, t.x)
        return 0.14 + 0.42 * abs(math.sin(a - nib)) * min(1.0, u * 12.0) * min(1.0, (1.0 - u) * 10.0)
    ribbon("ink", pts, y, w, ink)
    leaf = inlay("fx_gold_leaf", "#d9952e", 0.3, 1.0, "#ffae3d", 0.9)
    import random
    rnd = random.Random(7)
    for i in range(26):
        p = pts[rnd.randrange(len(pts))]
        bm = bmesh.new()
        bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=0.05 + rnd.random() * 0.05)
        f = _mesh_obj(f"leaf{i}", bm, leaf)
        f.location = (p.x + rnd.uniform(-0.4, 0.4), y - 0.15, p.z + rnd.uniform(0.0, 0.6))
        f.rotation_euler = (math.radians(90 + rnd.uniform(-40, 40)), rnd.uniform(0, 3), rnd.uniform(0, 3))
    reed = inlay("fx_reed", "#b98a4a", 0.6, 0.0)
    head = pts[-1]
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=8, radius1=0.05, radius2=0.07, depth=1.6)
    r = _mesh_obj("reed", bm, reed)
    r.location = (head.x + 0.45, y - 0.3, head.z + 0.75)
    r.rotation_euler = (0, math.radians(-35), 0)


# ---------------------------------------------------------------------------------------------------------------
# Divine Light: the light that obliterates a match while the spell is up (shown on a 3-match, row 9, cols 2-4)
# ---------------------------------------------------------------------------------------------------------------

MATCH = [(9, 2), (9, 3), (9, 4)]


def divine_aten(y=-1.3, cells=MATCH):
    """A — Blessing of the Aten: a ray drops from the sky onto each matched stone and its hand closes over it."""
    clear_fx()
    ray_m = banded_light("fx_ray", strength=1.3)
    hand_m = banded_light("fx_hand", stops=[(0.0, "#5e2c08"), (0.25, "#a8651a"), (0.55, "#e09a32"), (0.85, "#ffd07a")], strength=1.1)
    veil = banded_light("fx_veil", stops=[(0.0, "#c8811f"), (0.5, "#f2b84a"), (0.85, "#fff0c2")], strength=1.0, alpha=0.35)
    src = Vector((sum(c for _, c in cells) / len(cells) + 0.5, y, 0.1))
    for o in sun_disk("dl_disk", 0.45):
        o.location += src
    for i, (r, c) in enumerate(cells):
        tgt = Vector((c + 0.5, y, -(r + 0.5) + 0.78))
        d = (tgt - src).normalized()
        start = src + d * 0.48
        L = (tgt - start).length
        rod = ray_rod(f"dray{i}", ray_m, L, 0.07, 0.05)
        rod.location = start
        aim(rod, d)
        h = aten_hand(f"dhand{i}", hand_m, 0.55)
        h.location = tgt
        aim(h, d.lerp(Vector((0, 0, -1)), 0.7).normalized())


def ankh_mesh(name, mat, s=1.0, t=0.16):
    """An ankh outline as a thick tube: oval loop on a T."""
    obs = []
    loop = [(0.32 * s * math.cos(a), 0, 0.62 * s + 0.42 * s * math.sin(a)) for a in [i * math.tau / 40 for i in range(41)]]
    obs.append(_curve(name + "_loop", loop, mat, t * s))
    obs.append(_curve(name + "_bar", [(-0.62 * s, 0, 0.2 * s), (0.62 * s, 0, 0.2 * s)], mat, t * s))
    obs.append(_curve(name + "_stem", [(0, 0, 0.2 * s), (0, 0, -1.0 * s)], mat, t * s))
    return obs


def divine_ankh(y=-1.3, cells=MATCH):
    """B — Breath of life: a great ankh of light forms over the match, its arms and foot reaching the stones; a
    beam falls through its loop onto the centre."""
    clear_fx()
    gold = banded_light("fx_ankh", stops=[(0.0, "#7a3d0c"), (0.3, "#c8811f"), (0.6, "#f2b84a"), (0.85, "#ffe9b0")], strength=1.1)
    cx = sum(c for _, c in cells) / len(cells) + 0.5
    r = cells[0][0]
    for o in ankh_mesh("ankh", gold, 1.5, 0.09):
        o.location = (cx, y, -(r + 0.5) - 0.3)
    veil = banded_light("fx_veil", stops=[(0.0, "#c8811f"), (0.5, "#f2b84a"), (0.85, "#fff0c2")], strength=1.0, alpha=0.35)
    shaft("ankh_beam", cx, y + 0.3, 0.3, -(r + 0.5) + 0.9, 0.25, 0.42, veil)
    beam = banded_light("fx_body", strength=1.05, alpha=0.75, pulses=0.7)
    shaft("ankh_core", cx, y + 0.3, 0.3, -(r + 0.5) + 0.9, 0.12, 0.2, beam)


def petal_outline(L, W, n=16):
    """A pointed oval petal from its base (0, 0) up +Z, as a list of (x, z)."""
    right = [(W * math.sin(math.pi * t) ** 0.75 * (1.0 - 0.25 * t), L * t) for t in [i / n for i in range(n + 1)]]
    left = [(-x, z) for x, z in right[::-1][1:-1]]
    return right + left


def lotus(name, at, s=1.0, open_=1.0):
    """A blue lotus as cloisonné, like the pectorals of the New Kingdom: lapis and turquoise petal cells, each
    held in a gold wire, green sepals at the base, a gold heart."""
    lapis = inlay("fx_lapis", "#1f3f8c", 0.3, 0.0, "#3a6be0", 0.3)
    turq = inlay("fx_faience", "#2a9d93", 0.35, 0.0, "#3fd6c8", 0.35)
    green = inlay("fx_malachite", "#2f7a3e", 0.4, 0.0, "#4fbf63", 0.2)
    gold = inlay("fx_gold_leaf", "#d9952e", 0.3, 1.0, "#ffae3d", 0.9)
    obs = []
    petals = [(0, 1.0, 0.2, lapis, 0.0), (-28, 0.92, 0.2, turq, 0.02), (28, 0.92, 0.2, turq, 0.02),
              (-56, 0.78, 0.19, lapis, 0.04), (56, 0.78, 0.19, lapis, 0.04), (-80, 0.5, 0.16, green, 0.06), (80, 0.5, 0.16, green, 0.06)]
    for i, (deg, L, W, m, dy) in enumerate(petals):
        outline = petal_outline(L * s, W * s)
        bm = _extrude_outline(outline, 0.05 * s)
        p = _mesh_obj(f"{name}_p{i}", bm, m)
        wire = _curve(f"{name}_w{i}", [(x, -0.035 * s, z) for x, z in outline] + [(outline[0][0], -0.035 * s, outline[0][1])], gold, 0.022 * s)
        for o in (p, wire):
            o.location = at + Vector((0, dy, 0))
            o.rotation_euler = (0, math.radians(deg) * open_, 0)
            obs.append(o)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=8, radius=0.14 * s)
    bmesh.ops.scale(bm, verts=bm.verts, vec=(1.4, 0.6, 0.8))
    h = _mesh_obj(name + "_heart", bm, gold)
    h.location = at + Vector((0, -0.08, 0.0))
    obs.append(h)
    return obs


def divine_lotus(y=-1.3, cells=MATCH):
    """C — Born from the lotus: under each matched stone a blue lotus opens and a small sun rises out of it, as Ra
    first rose from the lotus at the beginning of time; the stone is lifted into the light."""
    clear_fx()
    sunm = banded_light("fx_sunlet", stops=[(0.0, "#c8811f"), (0.4, "#f2b84a"), (0.8, "#fff0c2")], strength=1.2)
    for i, (r, c) in enumerate(cells):
        base = Vector((c + 0.5, y, -(r + 0.5) - 0.45))
        lotus(f"lotus{i}", base, 0.75)
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=12, radius=0.24)
        s = _mesh_obj(f"sunlet{i}", bm, sunm)
        s.location = base + Vector((0, -0.2, 0.95))
