"""Material and geometry kit shared by the three options: procedural stone surfaces, masonry, sky, haze,
painted glyph stones with an animatable glow, and HUD building blocks (slabs, engraved numbers, glyph
discs). Everything here is EEVEE-friendly (no bevel/pointiness nodes) so the look can be baked to textures
for the game."""
import math

import bmesh
import bpy
import mathutils
import numpy as np

import base as B

hexc = B.hexc
node = B.node


# ------------------------------------------------------------------ small node helpers
def _mix(nt, a, b, fac, loc=(0, 0), blend="MIX"):
    m = nt.nodes.new("ShaderNodeMix")
    m.data_type = "RGBA"
    m.blend_type = blend
    m.location = loc
    _set(nt, m.inputs[0], fac)
    _set(nt, m.inputs[6], a)
    _set(nt, m.inputs[7], b)
    return m.outputs[2]


def _math(nt, op, a, b=None, loc=(0, 0), clamp=False):
    m = nt.nodes.new("ShaderNodeMath")
    m.operation = op
    m.location = loc
    m.use_clamp = clamp
    _set(nt, m.inputs[0], a)
    if b is not None:
        _set(nt, m.inputs[1], b)
    return m.outputs[0]


def _set(nt, sock, v):
    if hasattr(v, "is_output") or isinstance(v, bpy.types.NodeSocket):
        nt.links.new(v, sock)
    elif isinstance(v, str):
        sock.default_value = hexc(v)
    elif isinstance(v, (list, tuple)):
        sock.default_value = v
    else:
        sock.default_value = v


def _ramp(nt, inp, stops, loc=(0, 0)):
    r = nt.nodes.new("ShaderNodeValToRGB")
    r.location = loc
    el = r.color_ramp.elements
    while len(el) > 2:
        el.remove(el[-1])
    for i, (p, c) in enumerate(stops):
        e = el[i] if i < 2 else el.new(p)
        e.position = p
        e.color = hexc(c) if isinstance(c, str) else c
    _set(nt, r.inputs[0], inp)
    return r.outputs[0]


def _noise(nt, scale, detail=6.0, rough=0.55, vec=None, loc=(0, 0), dim="3D"):
    n = nt.nodes.new("ShaderNodeTexNoise")
    n.location = loc
    n.noise_dimensions = dim
    n.inputs["Scale"].default_value = scale
    n.inputs["Detail"].default_value = detail
    n.inputs["Roughness"].default_value = rough
    if vec is not None:
        nt.links.new(vec, n.inputs["Vector"])
    return n


def _coords(nt, kind="Object"):
    tc = nt.nodes.get("tc") or nt.nodes.new("ShaderNodeTexCoord")
    tc.name = "tc"
    return tc.outputs[kind]


def _smooth(nt, x, e0, e1):
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.interpolation_type = "SMOOTHSTEP"
    mr.inputs["From Min"].default_value = e0
    mr.inputs["From Max"].default_value = e1
    _set(nt, mr.inputs["Value"], x)
    return mr.outputs["Result"]


def haze(nt, color_out, haze_col, d0, d1, max_f=1.0):
    """Mix a surface colour toward the sky colour with camera distance (aerial perspective)."""
    cd = nt.nodes.new("ShaderNodeCameraData")
    f = _smooth(nt, cd.outputs["View Distance"], d0, d1)
    f = _math(nt, "MULTIPLY", f, max_f)
    return _mix(nt, color_out, haze_col, f), f


# ------------------------------------------------------------------ rock / masonry surfaces
def rock_mat(name, light, mid, dark, scale=2.5, strata=0.6, rough=0.88, bump=0.35, tint_var=0.08,
             haze_col=None, haze_d=(40, 160), coat=0.0, spec_tint=None, wet=None):
    m, nt, b = B.new_mat(name)
    co = _coords(nt, "Object")
    oi = nt.nodes.new("ShaderNodeObjectInfo")
    n1 = _noise(nt, scale, 8.0, 0.6, co)
    n2 = _noise(nt, scale * 6.0, 4.0, 0.5, co)
    # sediment layers: noise squashed along z (horizontal beds), warped by a broad noise
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (0.35, 0.35, 4.0)
    nt.links.new(co, mp.inputs["Vector"])
    warp = _noise(nt, scale * 0.5, 2.0, 0.5, co)
    add = nt.nodes.new("ShaderNodeVectorMath")
    add.operation = "ADD"
    nt.links.new(mp.outputs["Vector"], add.inputs[0])
    sc_w = nt.nodes.new("ShaderNodeVectorMath")
    sc_w.operation = "SCALE"
    nt.links.new(warp.outputs["Color"], sc_w.inputs[0])
    sc_w.inputs["Scale"].default_value = 0.6
    nt.links.new(sc_w.outputs[0], add.inputs[1])
    beds = _noise(nt, scale * 0.8, 3.0, 0.45, add.outputs[0])
    t = _math(nt, "ADD", _math(nt, "MULTIPLY", n1.outputs["Fac"], 1.0 - strata * 0.6),
              _math(nt, "MULTIPLY", beds.outputs["Fac"], strata * 0.6))
    t = _math(nt, "ADD", t, _math(nt, "MULTIPLY", _math(nt, "SUBTRACT", oi.outputs["Random"], 0.5), tint_var))
    col = _ramp(nt, t, [(0.25, dark), (0.5, mid), (0.75, light)])
    fine = _math(nt, "MULTIPLY", n2.outputs["Fac"], 0.25)
    col = _mix(nt, col, dark, _math(nt, "MULTIPLY", _smooth(nt, n2.outputs["Fac"], 0.62, 0.8), 0.35))
    if wet is not None:
        # wetness below a world height: darker, glossier
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        sep = nt.nodes.new("ShaderNodeSeparateXYZ")
        nt.links.new(geo.outputs["Position"], sep.inputs[0])
        wf = _smooth(nt, sep.outputs["Z"], wet[0] + 0.6, wet[0])
        col = _mix(nt, col, _mix(nt, col, "#000000", 0.45), wf)
        rr = _mix(nt, (rough, rough, rough, 1), (0.18, 0.18, 0.18, 1), wf)
        nt.links.new(rr, b.inputs["Roughness"])
    else:
        b.inputs["Roughness"].default_value = rough
    out = col
    if haze_col:
        out, _ = haze(nt, col, haze_col, *haze_d)
    nt.links.new(out, b.inputs["Base Color"])
    bp = nt.nodes.new("ShaderNodeBump")
    bp.inputs["Strength"].default_value = bump
    bp.inputs["Distance"].default_value = 0.05
    nt.links.new(_math(nt, "ADD", n1.outputs["Fac"], fine), bp.inputs["Height"])
    nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    if coat:
        b.inputs["Coat Weight"].default_value = coat
        b.inputs["Coat Roughness"].default_value = 0.12
    return m


def block(name, size, loc, mat, bev=0.04, seg=2, rot=(0, 0, 0), coll=None, jitter=0.0, seed=0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        v.co.x *= size[0]
        v.co.y *= size[1]
        v.co.z *= size[2]
    if bev:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bev, segments=seg, profile=0.5, affect="EDGES",
                        clamp_overlap=True)
    if jitter:
        rng = np.random.default_rng(seed)
        for v in bm.verts:
            v.co += mathutils.Vector(rng.uniform(-jitter, jitter, 3))
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(mat)
    ob = B.link(bpy.data.objects.new(name, me), coll)
    ob.location = loc
    ob.rotation_euler = rot
    return ob


def masonry(name, x0, x1, z0, z1, y0, y1, mat, seed=1, course=(0.55, 0.95), split=0.5, gap=0.025,
            protrude=0.06, bev=0.05):
    """Courses of dressed blocks filling a box; each course is split into one or two stones."""
    rng = np.random.default_rng(seed)
    obs = []
    z = z1
    k = 0
    while z > z0 + 0.05:
        h = min(z - z0, rng.uniform(*course))
        xs = [x0, x1]
        if (x1 - x0) > 1.1 and rng.random() < split:
            xs = [x0, x0 + (x1 - x0) * rng.uniform(0.35, 0.65), x1]
        for a, b2 in zip(xs[:-1], xs[1:]):
            dy = rng.uniform(-protrude, protrude)
            ob = block(f"{name}_{k}", (b2 - a - gap, (y1 - y0) + dy, h - gap),
                       ((a + b2) / 2 + rng.uniform(-0.02, 0.02), (y0 + y1) / 2 - dy / 2, z - h / 2), mat,
                       bev=bev, rot=(0, math.radians(rng.uniform(-0.6, 0.6)), 0))
            obs.append(ob)
            k += 1
        z -= h
    return obs


# ------------------------------------------------------------------ sky
def sky(stops, strength=1.0, sun_dir=None, sun_col="#ffd9a0", sun_size=0.02, sun_strength=30.0, el_scale=1.0):
    """Gradient sky by elevation (stops: list of (elevation 0..1, hex)), optional painted sun disc."""
    w = bpy.data.worlds.get("W") or bpy.data.worlds.new("W")
    bpy.context.scene.world = w
    w.use_nodes = True
    nt = w.node_tree
    for n in list(nt.nodes):
        nt.nodes.remove(n)
    tc = nt.nodes.new("ShaderNodeTexCoord")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(tc.outputs["Generated"], sep.inputs[0])
    el = _math(nt, "MINIMUM", _math(nt, "MULTIPLY", _math(nt, "MAXIMUM", sep.outputs["Z"], 0.0), el_scale), 1.0)
    col = _ramp(nt, el, stops)
    bg = nt.nodes.new("ShaderNodeBackground")
    bg.inputs["Strength"].default_value = strength
    if sun_dir is not None:
        d = mathutils.Vector(sun_dir).normalized()
        dot = nt.nodes.new("ShaderNodeVectorMath")
        dot.operation = "DOT_PRODUCT"
        nt.links.new(tc.outputs["Generated"], dot.inputs[0])
        dot.inputs[1].default_value = d
        disc = _smooth(nt, dot.outputs["Value"], math.cos(sun_size * 1.15), math.cos(sun_size))
        glow = _math(nt, "POWER", _math(nt, "MAXIMUM", dot.outputs["Value"], 0.0), 60.0)
        glow = _math(nt, "MULTIPLY", glow, 0.35)
        f = _math(nt, "ADD", _math(nt, "MULTIPLY", disc, sun_strength), glow)
        col = _mix(nt, col, sun_col, _math(nt, "MINIMUM", f, 1.0))
        bg2 = nt.nodes.new("ShaderNodeBackground")
        nt.links.new(col, bg2.inputs["Color"])
        bg2.inputs["Strength"].default_value = strength
        add = nt.nodes.new("ShaderNodeEmission")
        add.inputs["Color"].default_value = hexc(sun_col)
        nt.links.new(_math(nt, "MULTIPLY", disc, sun_strength), add.inputs["Strength"])
        ad = nt.nodes.new("ShaderNodeAddShader")
        nt.links.new(bg2.outputs[0], ad.inputs[0])
        nt.links.new(add.outputs[0], ad.inputs[1])
        out = nt.nodes.new("ShaderNodeOutputWorld")
        nt.links.new(ad.outputs[0], out.inputs["Surface"])
    else:
        nt.links.new(col, bg.inputs["Color"])
        out = nt.nodes.new("ShaderNodeOutputWorld")
        nt.links.new(bg.outputs[0], out.inputs["Surface"])
    return w


def sun_light(direction_to_sun, energy=4.0, color="#ffd2a0", angle=2.0, name="sun"):
    s = bpy.data.lights.new(name, "SUN")
    s.energy = energy
    s.angle = math.radians(angle)
    s.color = hexc(color)[:3]
    ob = B.link(bpy.data.objects.new(name, s))
    d = mathutils.Vector(direction_to_sun).normalized()
    ob.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    return ob


def area_light(name, loc, size, energy, color, target=None, shape="RECTANGLE", size_y=None):
    L = bpy.data.lights.new(name, "AREA")
    L.energy = energy
    L.color = hexc(color)[:3]
    L.shape = shape
    L.size = size
    if size_y:
        L.size_y = size_y
    ob = B.link(bpy.data.objects.new(name, L))
    ob.location = loc
    if target is not None:
        d = (mathutils.Vector(target) - mathutils.Vector(loc)).normalized()
        ob.rotation_euler = (-d).to_track_quat("Z", "Y").to_euler()
    return ob


def point_light(name, loc, energy, color, radius=0.1):
    L = bpy.data.lights.new(name, "POINT")
    L.energy = energy
    L.color = hexc(color)[:3]
    L.shadow_soft_size = radius
    ob = B.link(bpy.data.objects.new(name, L))
    ob.location = loc
    return ob


# ------------------------------------------------------------------ painted glyph stones
def glyph_stone(kind, face, glyph, body_fn, face_wear=0.35, glyph_metal=0.0, glyph_rough=0.45, gloss=None,
                glyph_emit="#ffd27a", relief=0.9, name_prefix="st", glaze=None, crackle=0.0):
    """Stone with a pigment face and a sunk-relief glyph from the game's glyph masks.
    body_fn(nt) -> colour socket of the raw stone. A Value node named 'glow' drives the glyph light."""
    m, nt, b = B.new_mat(f"{name_prefix}_{kind}")
    uv = nt.nodes.new("ShaderNodeUVMap")
    img = nt.nodes.new("ShaderNodeTexImage")
    img.image = B.glyph_image(kind)
    img.interpolation = "Cubic"
    img.extension = "CLIP"
    nt.links.new(uv.outputs["UV"], img.inputs["Vector"])
    mask = img.outputs["Color"]
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(mask, sep.inputs[0])
    mk = sep.outputs[0]
    # which side: front faces get the paint (world normal toward the camera)
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    nsep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Normal"], nsep.inputs[0])
    front = _smooth(nt, _math(nt, "MULTIPLY", nsep.outputs["Y"], -1.0), 0.35, 0.8)
    # border distance in UV for edge wear
    usep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(uv.outputs["UV"], usep.inputs[0])
    du = _math(nt, "ABSOLUTE", _math(nt, "SUBTRACT", usep.outputs["X"], 0.5))
    dv = _math(nt, "ABSOLUTE", _math(nt, "SUBTRACT", usep.outputs["Y"], 0.5))
    edge = _smooth(nt, _math(nt, "MAXIMUM", du, dv), 0.36, 0.5)
    co = _coords(nt, "Object")
    wn = _noise(nt, 7.0, 6.0, 0.62, co)
    wear = _math(nt, "ADD", _math(nt, "MULTIPLY", wn.outputs["Fac"], 1.0), _math(nt, "MULTIPLY", edge, 0.55))
    paint = _math(nt, "MULTIPLY", front, _smooth(nt, wear, 0.5 + face_wear * 0.35, 0.47 + face_wear * 0.35))
    body = body_fn(nt)
    facec = face if not isinstance(face, str) else hexc(face)
    pn = _noise(nt, 18.0, 3.0, 0.5, co)
    face_var = _mix(nt, facec, _mix(nt, facec, "#000000", 0.25), _math(nt, "MULTIPLY", pn.outputs["Fac"], 0.6))
    col = _mix(nt, body, face_var, paint)
    gmask = _math(nt, "MULTIPLY", mk, front)
    col = _mix(nt, col, glyph, gmask)
    nt.links.new(col, b.inputs["Base Color"])
    rough_base = 0.82 if gloss is None else gloss
    rr = _mix(nt, (0.9, 0.9, 0.9, 1), (rough_base,) * 3 + (1,), paint)
    rr = _mix(nt, rr, (glyph_rough,) * 3 + (1,), gmask)
    nt.links.new(rr, b.inputs["Roughness"])
    if glyph_metal:
        nt.links.new(_math(nt, "MULTIPLY", gmask, glyph_metal), b.inputs["Metallic"])
    if glaze:
        b.inputs["Coat Weight"].default_value = 1.0
        nt.links.new(_math(nt, "MULTIPLY", paint, glaze), b.inputs["Coat Weight"])
        b.inputs["Coat Roughness"].default_value = 0.06
    # relief: glyph sunk, plus fine grain
    fine = _noise(nt, 60.0, 4.0, 0.6, co)
    h = _math(nt, "ADD", _math(nt, "MULTIPLY", gmask, -relief), _math(nt, "MULTIPLY", fine.outputs["Fac"], 0.12))
    if crackle:
        vor = nt.nodes.new("ShaderNodeTexVoronoi")
        vor.feature = "DISTANCE_TO_EDGE"
        vor.inputs["Scale"].default_value = 9.0
        nt.links.new(co, vor.inputs["Vector"])
        cr = _smooth(nt, vor.outputs["Distance"], 0.02, 0.0)
        h = _math(nt, "SUBTRACT", h, _math(nt, "MULTIPLY", cr, crackle * 0.3))
        col2 = _mix(nt, col, "#1d2a2a", _math(nt, "MULTIPLY", _math(nt, "MULTIPLY", cr, paint), crackle * 0.5))
        nt.links.new(col2, b.inputs["Base Color"])
    bp = nt.nodes.new("ShaderNodeBump")
    bp.inputs["Strength"].default_value = 0.55
    bp.inputs["Distance"].default_value = 0.03
    nt.links.new(h, bp.inputs["Height"])
    nt.links.new(bp.outputs["Normal"], b.inputs["Normal"])
    if glaze:
        nt.links.new(bp.outputs["Normal"], b.inputs["Coat Normal"])
    # glow
    gv = nt.nodes.new("ShaderNodeValue")
    gv.name = "glow"
    gv.outputs[0].default_value = 0.0
    b.inputs["Emission Color"].default_value = hexc(glyph_emit)
    em = _math(nt, "MULTIPLY", _math(nt, "ADD", _math(nt, "MULTIPLY", gmask, 9.0), _math(nt, "MULTIPLY", paint, 0.6)),
               gv.outputs[0])
    nt.links.new(em, b.inputs["Emission Strength"])
    return m


def glow_keys(mat, keys):
    gv = mat.node_tree.nodes.get("glow")
    if not gv:
        return
    for f, v in keys:
        gv.outputs[0].default_value = v
        gv.outputs[0].keyframe_insert("default_value", frame=f)


# ------------------------------------------------------------------ HUD building blocks (units = game px)
def hud_slab(name, w, h, d, mat, px, py, bev=6, rot=(0, 0, 0), seg=3):
    ob = block(name, (w, d, h), (0, 0, 0), mat, bev=bev, seg=seg)
    # slab faces the camera: local x right, y = depth (toward -camera), z up -> rotate so z->y up in camera
    B.hud_obj(ob, px, py)
    ob.rotation_euler = (math.radians(-90) + rot[0], rot[1], rot[2])
    return ob


def hud_text(name, body, fnt, size_px, px, py, mat, extrude=4.0, bevel=1.0, align="LEFT", depth_off=0.0):
    ob = B.text_obj(name, body, fnt, size=size_px, extrude=extrude, bevel=bevel, align=align, mat=mat)
    B.hud_obj(ob, px, py, depth=B.HUD_D - depth_off)
    return ob


def hud_image_plane(name, image_path, w_px, px, py, mat_fn=None, depth_off=0.0, alpha=True):
    im = bpy.data.images.load(image_path, check_existing=True)
    ar = im.size[1] / im.size[0]
    me = bpy.data.meshes.new(name)
    hw, hh = 0.5, 0.5 * ar
    me.from_pydata([(-hw, -hh, 0), (hw, -hh, 0), (hw, hh, 0), (-hw, hh, 0)], [], [(0, 1, 2, 3)])
    uv = me.uv_layers.new(name="UVMap")
    for i, (u, v) in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
        uv.data[i].uv = (u, v)
    m, nt, b = B.new_mat(name + "_m")
    tx = nt.nodes.new("ShaderNodeTexImage")
    tx.image = im
    nt.links.new(tx.outputs["Color"], b.inputs["Base Color"])
    if alpha:
        nt.links.new(tx.outputs["Alpha"], b.inputs["Alpha"])
        try:
            m.surface_render_method = "DITHERED"
        except AttributeError:
            pass
    b.inputs["Roughness"].default_value = 0.9
    if mat_fn:
        mat_fn(m, nt, b, tx)
    me.materials.append(m)
    ob = B.link(bpy.data.objects.new(name, me))
    B.hud_obj(ob, px, py, depth=B.HUD_D - depth_off, scale_px=w_px)
    return ob


def snake_curve(name, mat, bevel=0.07):
    """Apep: a little S-shaped serpent as a beveled curve (unit size ~1)."""
    cu = bpy.data.curves.new(name, "CURVE")
    cu.dimensions = "3D"
    sp = cu.splines.new("BEZIER")
    pts = [(-0.45, -0.25), (-0.2, 0.15), (0.05, -0.1), (0.3, 0.2), (0.42, 0.05)]
    sp.bezier_points.add(len(pts) - 1)
    for p, (x, y) in zip(sp.bezier_points, pts):
        p.co = (x, y, 0)
        p.handle_left_type = p.handle_right_type = "AUTO"
    cu.bevel_depth = bevel
    cu.bevel_resolution = 3
    cu.use_fill_caps = True
    cu.materials.append(mat)
    taper = None
    return B.link(bpy.data.objects.new(name, cu))


# ------------------------------------------------------------------ architecture pieces
def tapered_box(name, x0, x1, z0, z1, y0, y1, mat, batter=0.0, batter_side=-1, cuts_z=0, coll=None):
    """Box whose outer x face leans in toward the top (Egyptian pylon batter)."""
    bm = bmesh.new()
    vs = []
    for (x, y, z) in [(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
                      (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)]:
        if z == z1 and batter:
            if batter_side < 0 and x == x0:
                x += batter
            if batter_side > 0 and x == x1:
                x -= batter
        vs.append(bm.verts.new((x, y, z)))
    for f in [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)]:
        bm.faces.new([vs[i] for i in f])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=0.035, segments=2, profile=0.5, affect="EDGES", clamp_overlap=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    return B.link(bpy.data.objects.new(name, me), coll)


def cylinder(name, r, depth, loc, mat, axis="Z", verts=32, bev=0.0, coll=None):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=r, radius2=r, depth=depth)
    if bev:
        bmesh.ops.bevel(bm, geom=[e for e in bm.edges if len(e.link_faces) == 2 and abs(e.calc_face_angle(0)) > 0.5],
                        offset=bev, segments=3, profile=0.5, affect="EDGES", clamp_overlap=True)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    if axis == "X":
        me.transform(mathutils.Matrix.Rotation(math.radians(90), 4, "Y"))
    elif axis == "Y":
        me.transform(mathutils.Matrix.Rotation(math.radians(90), 4, "X"))
    me.materials.append(mat)
    for p in me.polygons:
        p.use_smooth = True
    ob = B.link(bpy.data.objects.new(name, me), coll)
    ob.location = loc
    return ob


def cavetto(name, x0, x1, z, y_front, depth, height, overhang, mat, coll=None, steps=8):
    """Egyptian cavetto cornice: a quarter-round flare that throws a deep shadow line."""
    bm = bmesh.new()
    prof = []
    for i in range(steps + 1):
        a = i / steps * math.pi / 2
        prof.append((y_front - overhang * (1 - math.cos(a)) , z + height * math.sin(a)))
    prof = [(y_front + 0.0, z)] + prof[1:] + [(y_front - overhang - 0.12, z + height), (y_front - overhang - 0.12, z + height + 0.16),
                                             (y_front + depth, z + height + 0.16), (y_front + depth, z)]
    left = [bm.verts.new((x0, y, zz)) for (y, zz) in prof]
    right = [bm.verts.new((x1, y, zz)) for (y, zz) in prof]
    n = len(prof)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((left[i], left[j], right[j], right[i]))
    bm.faces.new(left[::-1])
    bm.faces.new(right)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(mat)
    return B.link(bpy.data.objects.new(name, me), coll)


def course_joints(mat, spacing=0.72, depth=0.6, col="#5a3328", vertical=1.4):
    """Adds horizontal (and staggered vertical) mortar joints to a rock material: dark thin grooves."""
    nt = mat.node_tree
    b = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(geo.outputs["Position"], sep.inputs[0])
    zf = _math(nt, "FRACT", _math(nt, "DIVIDE", sep.outputs["Z"], spacing))
    hz = _math(nt, "MINIMUM", zf, _math(nt, "SUBTRACT", 1.0, zf))
    row = _math(nt, "FLOOR", _math(nt, "DIVIDE", sep.outputs["Z"], spacing))
    xs = _math(nt, "ADD", sep.outputs["X"], _math(nt, "MULTIPLY", _math(nt, "MODULO", row, 2.0), vertical * 0.5))
    xf = _math(nt, "FRACT", _math(nt, "DIVIDE", xs, vertical))
    vx = _math(nt, "MINIMUM", xf, _math(nt, "SUBTRACT", 1.0, xf))
    line_h = _smooth(nt, hz, 0.02, 0.0)
    line_v = _smooth(nt, _math(nt, "MULTIPLY", vx, vertical / spacing), 0.02, 0.0)
    line = _math(nt, "MAXIMUM", line_h, line_v)
    base_link = b.inputs["Base Color"].links[0]
    src = base_link.from_socket
    nt.links.remove(base_link)
    nt.links.new(_mix(nt, src, col, _math(nt, "MULTIPLY", line, depth)), b.inputs["Base Color"])
    nl = b.inputs["Normal"].links[0]
    bump_node = nl.from_node
    h_in = bump_node.inputs["Height"].links[0].from_socket
    nt.links.new(_math(nt, "SUBTRACT", h_in, _math(nt, "MULTIPLY", line, 0.6)), bump_node.inputs["Height"])
    return mat


def hud_disc(name, r_px, depth_px, mat, px, py, depth_off=0.0, verts=48, bev=3):
    ob = cylinder(name, r_px, depth_px, (0, 0, 0), mat, axis="Z", verts=verts, bev=bev)
    B.hud_obj(ob, px, py, depth=B.HUD_D - depth_off)
    return ob


def fill_mat(name, pigment, recess, level, glow=None):
    """Disc pigment rising from the bottom to 'level' (0..1) in object-space y (mesh in px units, radius r)."""
    m, nt, b = B.new_mat(name)
    co = _coords(nt, "Object")
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(co, sep.inputs[0])
    gv = nt.nodes.new("ShaderNodeValue")
    gv.name = "level"
    gv.outputs[0].default_value = level
    rad = nt.nodes.new("ShaderNodeValue")
    rad.name = "radius"
    rad.outputs[0].default_value = 1.0
    yn = _math(nt, "DIVIDE", _math(nt, "ADD", sep.outputs["Y"], rad.outputs[0]), _math(nt, "MULTIPLY", rad.outputs[0], 2.0))
    on = _math(nt, "LESS_THAN", yn, gv.outputs[0])
    col = _mix(nt, recess, pigment, on)
    nt.links.new(col, b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.55
    if glow:
        b.inputs["Emission Color"].default_value = hexc(glow)
        nt.links.new(_math(nt, "MULTIPLY", on, _math(nt, "GREATER_THAN", gv.outputs[0], 0.99)), b.inputs["Emission Strength"])
    return m


def height_grid(name, nx, ny, x0, x1, y0, y1, zfn, mat, coll=None):
    """Grid mesh built directly (no bpy.ops): z = zfn(x, y) in world units, object at the origin."""
    xs = np.linspace(x0, x1, nx + 1)
    ys = np.linspace(y0, y1, ny + 1)
    X, Y = np.meshgrid(xs, ys)
    Z = zfn(X, Y)
    verts = np.stack([X.ravel(), Y.ravel(), Z.ravel()], 1)
    faces = []
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    me = bpy.data.meshes.new(name)
    me.from_pydata(verts.tolist(), [], faces)
    me.update()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(mat)
    return B.link(bpy.data.objects.new(name, me), coll)
