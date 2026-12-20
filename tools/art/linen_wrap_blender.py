"""Amarras de Linho (Anubis spell 2) - three 3D MUMMY BANDAGE wrap prototypes, built in Blender via MCP.

Creator (2026-12-19): the hand-drawn 2D versions did not read as mummy bandages -> redo the 3 options
as real 3D cloth wraps in Blender, then bring them into the game as GLB assets placed at the top of the well.

Conventions (blender-assembly skill):
- Blender coordinates used like the game board: X right (board columns 0..6), Z up (board top edge = 0,
  rows go negative down to -2), -Y towards the camera. Export glTF Y-up gives Godot (x, y, z) = (X, Z, -Y).
- Every strip is a closed solid (front bulge + back face + end caps), smooth shaded, UV.x across the cloth
  (0 = lit rolled edge, 1 = shaded edge), UV.y along it in world length (tiles), vertex colour Col:
  r = ink-edge mask (0 on borders), g = painted tone (0 shade .. 1 sunlit).
- Each strip is its own object with its origin at the left end (or knot pivot for tails) so the game can
  animate the wrap-in (scale.x 0->1) and the tail sway (rotation around Z).
- Bounds of every object are printed (verify_bounds).

Run inside Blender MCP (Blender 5.2):
    code = "p = r'...\\tools\\art\\linen_wrap_blender.py'; exec(compile(open(p, encoding='utf-8').read(), p, 'exec'), {'__file__': p, '__name__': 'linen_builder'})"
    build_all()
"""
import math
import os

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
REPO = os.path.dirname(os.path.dirname(HERE))
OUT_DIR = os.path.join(REPO, "assets", "art", "well")
TEX_PATH = os.path.join(REPO, "assets", "art", "vfx", "linen_wrap_strip.png")
TAU = math.tau

# cross-section lanes across a strip: |s| = 1.0 is the rolled silhouette edge (ink), inside is cloth
FRONT_S = [-1.0, -0.80, -0.45, -0.15, 0.15, 0.45, 0.80, 1.0]
BACK_S = [0.80, 0.45, 0.15, -0.15, -0.45, -0.80, -1.0]
RING = len(FRONT_S) + len(BACK_S)


# --------------------------------------------------------------------------------------- math helpers

def clamp(x, a=0.0, b=1.0):
    return a if x < a else (b if x > b else x)


def lerp(a, b, t):
    return a + (b - a) * t


def smoothstep(a, b, x):
    t = clamp((x - a) / (b - a)) if a != b else (0.0 if x < a else 1.0)
    return t * t * (3.0 - 2.0 * t)


def catmull(points, per=10):
    """Dense Catmull-Rom polyline through the control points."""
    pts = [Vector(p) for p in points]
    n = len(pts)
    if n < 2:
        return pts
    out = []
    for i in range(n - 1):
        p0 = pts[max(i - 1, 0)]
        p1 = pts[i]
        p2 = pts[i + 1]
        p3 = pts[min(i + 2, n - 1)]
        for k in range(per):
            t = k / float(per)
            t2 = t * t
            t3 = t2 * t
            out.append(0.5 * ((2.0 * p1) + (-p0 + p2) * t + (2.0 * p0 - 5.0 * p1 + 4.0 * p2 - p3) * t2
                              + (-p0 + 3.0 * p1 - 3.0 * p2 + p3) * t3))
    out.append(pts[-1].copy())
    return out


def arc_lengths(pts):
    acc = [0.0]
    for i in range(1, len(pts)):
        acc.append(acc[-1] + (pts[i] - pts[i - 1]).length)
    return acc


# --------------------------------------------------------------------------------------- mesh buffer

class MeshData:
    def __init__(self):
        self.verts = []
        self.faces = []
        self.uvs = []
        self.cols = []


def _ring_point(center, lat, nrm, s, hw, bulge, lip, thick, ripple, back):
    if not back:
        a = abs(s)
        if a >= 0.999:
            df = 0.0
        else:
            df = bulge * (1.0 - s * s) ** 0.62 * (1.0 + 0.18 * ripple) + lip * math.exp(-((a - 0.86) / 0.10) ** 2)
        return center + lat * (s * hw) + nrm * df
    return center + lat * (s * hw) + nrm * (-thick * (1.0 - 0.35 * s * s) + 0.25 * ripple * bulge * 0.18)


def add_strip(md, pts, hw_fn, bulge=0.045, thick=0.028, lip=0.016, tone=0.92, seed=0.0,
              up_hint=(0.0, 0.0, 1.0), v_off=0.0, cap_len=0.058, flip_u=False, bulge_back_scale=1.0):
    """Append one closed bandage strip along path `pts` (dense polyline, world Blender coords)."""
    n = len(pts)
    if n < 2:
        return
    arcs = arc_lengths(pts)
    total = max(arcs[-1], 1e-5)
    up = Vector(up_hint).normalized()
    hw_mid = hw_fn(0.5)
    v_tile = max(0.95, 9.0 * hw_mid)
    ring_stride = RING

    # row descriptors: dict(c, T, t, hw, ink, dv, ripple)
    rows = []
    t0 = (pts[1] - pts[0])
    t0 = t0.normalized() if t0.length > 1e-8 else Vector((1, 0, 0))
    t1 = (pts[-1] - pts[-2])
    t1 = t1.normalized() if t1.length > 1e-8 else Vector((1, 0, 0))
    rows.append({"c": pts[0] - t0 * cap_len, "T": t0, "t": 0.0, "hw": hw_fn(0.0) * 0.80, "ink": True,
                 "dv": -cap_len / v_tile, "rip": 0.0})
    for i in range(n):
        a = pts[max(i - 1, 0)]
        b = pts[min(i + 1, n - 1)]
        tg = b - a
        tg = tg.normalized() if tg.length > 1e-8 else t0
        t = arcs[i] / total
        ripple = math.sin(arcs[i] * 2.9 + seed * 1.7) * 0.75 + math.sin(arcs[i] * 6.1 + seed * 0.9) * 0.25
        rows.append({"c": pts[i].copy(), "T": tg, "t": t, "hw": hw_fn(t), "ink": False,
                     "dv": arcs[i] / v_tile, "rip": ripple})
    rows.append({"c": pts[-1] + t1 * cap_len, "T": t1, "t": 1.0, "hw": hw_fn(1.0) * 0.80, "ink": True,
                 "dv": total / v_tile + cap_len / v_tile, "rip": 0.0})

    base = len(md.verts)
    for r in rows:
        T = r["T"]
        L = up - T * up.dot(T)
        if L.length < 1e-5:
            L = Vector((1, 0, 0)) - T * T.x
        L.normalize()
        N = T.cross(L)
        if N.length < 1e-6:
            N = Vector((0, -1, 0))
        N.normalize()
        if N.y > 0.0:
            N = -N
        hw = r["hw"]
        ink_row = r["ink"]
        c = r["c"]
        # front columns + duplicated closing edge, then back interior columns, then duplicated closing edge
        lane = []
        for s in FRONT_S:
            lane.append((s, False, 0.0 if (ink_row or abs(s) >= 0.999) else 1.0,
                         clamp(tone * (0.95 + 0.07 * math.sin(r["dv"] * 5.3 + seed) + 0.025 * s), 0.0, 1.0)))
        for s in BACK_S:
            lane.append((s, True, 0.0 if (ink_row or abs(s) >= 0.999) else 1.0,
                         clamp(tone * 0.82, 0.0, 1.0)))
        for s, back, edge, g in lane:
            bl = bulge * (bulge_back_scale if back else 1.0)
            p = _ring_point(c, L, N, s, hw, bl, lip, thick, r["rip"], back)
            # depth ripple wobble on the base plane (painted cloth breathing)
            p = p + N * (0.0045 * r["rip"] * (0.0 if ink_row else 1.0))
            md.verts.append(p)
            u = (s + 1.0) * 0.5
            if flip_u:
                u = 1.0 - u
            md.uvs.append((u, r["dv"] + v_off))
            md.cols.append((edge, g, 0.0, 1.0))
    # faces between consecutive ring rows (the ring closes across the s=-1 side wall)
    nr = len(rows)
    for ri in range(nr - 1):
        r0 = base + ri * ring_stride
        r1 = r0 + ring_stride
        for j in range(ring_stride):
            j2 = (j + 1) % ring_stride
            a = r0 + j
            b = r0 + j2
            c2 = r1 + j2
            d = r1 + j
            md.faces.append((a, b, c2, d))
    # end caps (n-gons over the ring vertices)
    md.faces.append(tuple(base + j for j in range(RING - 1, -1, -1)))
    last = base + (nr - 1) * ring_stride
    md.faces.append(tuple(last + j for j in range(RING)))


def add_fringe(md, start, direction, lateral, count, length, hw_base, tone, seed, spread=0.6, v_off=0.3):
    """Tiny frayed linen threads growing from `start` along `direction`, spread across `lateral`."""
    d = Vector(direction).normalized()
    lat = Vector(lateral).normalized()
    for k in range(count):
        f = (k + 0.5) / float(count) - 0.5
        j1 = math.sin(seed * 3.1 + k * 1.7)
        j2 = math.sin(seed * 1.3 + k * 2.9 + 1.2)
        org = Vector(start) + lat * (f * spread) + d * (0.01 * j1)
        dv = (d + lat * (f * 1.25 + 0.22 * j2)).normalized()
        ln = length * (0.62 + 0.45 * abs(math.sin(seed * 2.2 + k * 1.37)))
        mid = org + dv * (ln * 0.5) + lat * (0.03 * j1) + Vector((0, -0.006, 0))
        tip = org + dv * ln + lat * (0.05 * j2) + Vector((0, -0.004, 0))
        path = catmull([org, mid, tip], per=3)
        hw0 = hw_base * (0.75 + 0.35 * abs(j2))

        def hw_fn(t, h0=hw0):
            return max(0.004, h0 * (1.0 - 0.62 * t) * (1.0 + 0.18 * math.sin(t * 9.0 + k)))

        add_strip(md, path, hw_fn, bulge=0.006, thick=0.007, lip=0.002, tone=clamp(tone * 0.96, 0, 1),
                  seed=seed + k * 0.7, up_hint=lat, v_off=v_off + k * 0.13, cap_len=0.012)


def add_roll_end(md, center, axis, ref, r_out, width, tone, seed, rings=6, segs=28):
    """Spiral-wound end face of a bandage roll, facing +axis: cloth disc with ink wrap rings."""
    u = Vector(axis).normalized()
    e1 = Vector(ref) - u * u.dot(Vector(ref))
    e1.normalize()
    e2 = u.cross(e1).normalized()
    base_c = Vector(center) + u * (width * 0.5 + 0.016)
    r_in = 0.042
    # (radius, edge mask, tone factor)
    ring_specs = [(0.0, 1.0, 0.88), (r_in * 0.70, 1.0, 0.93), (r_in, 0.0, 0.78)]
    for k in range(rings):
        rb = lerp(r_in, r_out, float(k + 1) / float(rings))
        rc = max(r_in + 0.016, rb - 0.034)
        tf = 0.86 + 0.10 * (0.5 + 0.5 * math.sin(k * 1.9 + seed))
        ring_specs.append((rc, 1.0, tf))
        ring_specs.append((rb, 0.0, tf * 0.92))
    ring_specs.append((r_out + 0.006, 0.0, 0.80))
    base = len(md.verts)
    nr = len(ring_specs)
    for side in (0, 1):
        thick_v = -u * 0.024 if side == 1 else Vector((0, 0, 0))
        for ri, (rr, edge, tf) in enumerate(ring_specs):
            for si in range(segs):
                ang = TAU * float(si) / float(segs)
                radial = e1 * math.cos(ang) + e2 * math.sin(ang)
                p = base_c + thick_v + radial * rr
                md.verts.append(p)
                md.uvs.append((0.5 + 0.45 * (rr / max(r_out, 1e-4)) * math.cos(ang), 0.3 + rr * 2.4 + 0.2 * math.sin(ang)))
                md.cols.append((0.0 if side == 1 else edge,
                                clamp(tone * tf * 0.72 if side == 1 else tone * tf * (0.94 + 0.07 * math.sin(ang * 3.0 + seed)), 0.0, 1.0), 0.0, 1.0))
    off_back = nr * segs
    for ri in range(nr - 1):
        for si in range(segs):
            s2 = (si + 1) % segs
            a = base + ri * segs + si
            b = base + (ri + 1) * segs + si
            c = base + (ri + 1) * segs + s2
            d = base + ri * segs + s2
            md.faces.append((a, b, c, d))
            a2 = off_back + a - base
            b2 = off_back + b - base
            c2 = off_back + c - base
            d2 = off_back + d - base
            md.faces.append((d2, c2, b2, a2))
    # outer rim between front and back
    ri = nr - 1
    for si in range(segs):
        s2 = (si + 1) % segs
        a = base + ri * segs + si
        b = base + ri * segs + s2
        c2 = off_back + ri * segs + s2
        d2 = off_back + ri * segs + si
        md.faces.append((a, d2, c2, b))


def add_helix_roll(md, center, axis, ref, r_in, r_out, turns, width, bulge, thick, tone, seed,
                   steps_per_turn=26, wide_lanes=7):
    """Rolled bandage: a cloth ribbon wound in a helix around `axis` (closed solid, spiral side visible)."""
    u = Vector(axis).normalized()
    e1 = Vector(ref) - u * u.dot(Vector(ref))
    e1.normalize()
    e2 = u.cross(e1).normalized()
    theta_max = turns * TAU
    steps = int(turns * steps_per_turn)
    cols = wide_lanes
    s_vals = [-1.0 + 2.0 * j / float(cols - 1) for j in range(cols)]

    def radius_at(th):
        f = th / theta_max
        return lerp(r_in, r_out, f ** 0.92)

    base = len(md.verts)
    ring_len = cols * 2  # outer row + inner row
    # rows along theta, with a small cap row at both ends
    row_thetas = [(-0.05, True)] + [(theta_max * i / float(steps), False) for i in range(steps + 1)] + \
                 [(theta_max + 0.05, True)]
    v_tile = max(0.35, 4.0 * (width * 0.5))
    for th, cap in row_thetas:
        th_c = clamp(th, 0.0, theta_max)
        rr = radius_at(th_c)
        radial = e1 * math.cos(th_c) + e2 * math.sin(th_c)
        tang = (-e1 * math.sin(th_c) + e2 * math.cos(th_c))
        ripple = math.sin(th_c * 3.0 + seed) * 0.6 + math.sin(th_c * 7.0 + seed * 2.0) * 0.4
        # outer columns across the roll width (along the axis)
        for j in range(cols):
            s = s_vals[j] if not cap else s_vals[j] * 0.84
            edge = 0.0 if (cap or j == 0 or j == cols - 1) else 1.0
            # crowned outer face: closer to the camera at the middle of the width
            df = bulge * (1.0 - s * s) ** 0.6 * (1.0 + 0.2 * ripple) + 0.008 * ripple
            a_off = s * (width * 0.5)
            p = Vector(center) + u * a_off + radial * (rr + df)
            md.verts.append(p)
            md.uvs.append(((s + 1.0) * 0.5, th_c * rr / v_tile + seed * 0.21))
            tone_i = clamp(tone * (0.93 + 0.08 * math.sin(th_c * 1.3 + seed) + 0.03 * s), 0.0, 1.0)
            md.cols.append((edge, tone_i, 0.0, 1.0))
        # inner columns (reverse order so the ring connects)
        for j in range(cols - 1, -1, -1):
            s = s_vals[j] * (0.84 if cap else 1.0)
            p = Vector(center) + u * (s * width * 0.5) + radial * (rr - thick)
            md.verts.append(p)
            md.uvs.append(((s + 1.0) * 0.5, th_c * rr / v_tile + seed * 0.21))
            md.cols.append((0.0, clamp(tone * 0.74, 0.0, 1.0), 0.0, 1.0))
    # connect rings: outer j to j+1, inner, and the two side walls are included because the ring is closed
    nr = len(row_thetas)
    for ri in range(nr - 1):
        a0 = base + ri * ring_len
        b0 = a0 + ring_len
        for j in range(ring_len):
            j2 = (j + 1) % ring_len
            md.faces.append((a0 + j, a0 + j2, b0 + j2, b0 + j))
    # close both ends of the solid tube with n-gons
    md.faces.append(tuple(base + j for j in range(ring_len - 1, -1, -1)))
    lastb = base + (nr - 1) * ring_len
    md.faces.append(tuple(lastb + j for j in range(ring_len)))


# --------------------------------------------------------------------------------------- scene helpers

def get_collection(name):
    col = bpy.data.collections.get(name)
    if col is None:
        col = bpy.data.collections.new(name)
        bpy.context.scene.collection.children.link(col)
    return col


def clear_prev():
    for cname in ("WrapFx1", "WrapFx2", "WrapFx3"):
        col = bpy.data.collections.get(cname)
        if col is not None:
            for ob in list(col.objects):
                me = ob.data
                bpy.data.objects.remove(ob, do_unlink=True)
                if me is not None and me.users == 0:
                    bpy.data.meshes.remove(me)
            bpy.data.collections.remove(col)
    for mname in ("LinenWrapPreview",):
        m = bpy.data.materials.get(mname)
        if m is not None and m.users == 0:
            bpy.data.materials.remove(m)


def mat_linen_preview():
    m = bpy.data.materials.get("LinenWrapPreview")
    if m is not None:
        return m
    m = bpy.data.materials.new("LinenWrapPreview")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    em.inputs["Strength"].default_value = 1.0
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(TEX_PATH, check_existing=True)
    tex.extension = 'REPEAT'
    uv = nt.nodes.new("ShaderNodeUVMap")
    nt.links.new(uv.outputs[0], tex.inputs[0])
    attr = nt.nodes.new("ShaderNodeAttribute")
    attr.attribute_name = "Col"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(attr.outputs["Color"], sep.inputs[0])
    # factor = (1 - shade_col) * tone + shade_col  (shade_col ~ 0.62, 0.55, 0.47)
    shade = (0.62, 0.55, 0.47)
    inv = (1.0 - shade[0], 1.0 - shade[1], 1.0 - shade[2])
    madd = nt.nodes.new("ShaderNodeVectorMath")
    madd.operation = 'MULTIPLY_ADD'
    nt.links.new(sep.outputs[1], madd.inputs[0])          # tone (broadcast to vector)
    madd.inputs[1].default_value = inv
    madd.inputs[2].default_value = shade
    # shaded cloth = cloth * factor
    mul = nt.nodes.new("ShaderNodeVectorMath")
    mul.operation = 'MULTIPLY'
    nt.links.new(tex.outputs["Color"], mul.inputs[0])
    nt.links.new(madd.outputs["Vector"], mul.inputs[1])
    # ink mask = smoothstep(0.58, 0.94, edge)  (Map Range SMOOTHSTEP 0.58..0.94 -> 0..1)
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.interpolation_type = 'SMOOTHSTEP'
    mr.clamp = True
    mr.inputs["From Min"].default_value = 0.58
    mr.inputs["From Max"].default_value = 0.94
    mr.inputs["To Min"].default_value = 0.0
    mr.inputs["To Max"].default_value = 1.0
    nt.links.new(sep.outputs[0], mr.inputs["Value"])
    # result = ink + (shaded - ink) * mask
    ink = (0.20, 0.125, 0.085)
    sub = nt.nodes.new("ShaderNodeVectorMath")
    sub.operation = 'SUBTRACT'
    nt.links.new(mul.outputs["Vector"], sub.inputs[0])
    sub.inputs[1].default_value = ink
    fin = nt.nodes.new("ShaderNodeVectorMath")
    fin.operation = 'MULTIPLY_ADD'
    nt.links.new(sub.outputs["Vector"], fin.inputs[0])
    nt.links.new(mr.outputs["Result"], fin.inputs[1])
    fin.inputs[2].default_value = ink
    nt.links.new(fin.outputs["Vector"], em.inputs["Color"])
    nt.links.new(em.outputs[0], out.inputs["Surface"])
    return m


def finish_object(name, md, col, pivot, mat):
    me = bpy.data.meshes.new(name)
    piv = Vector(pivot)
    me.from_pydata([tuple(v - piv) for v in md.verts], [], md.faces)
    me.update()
    uvl = me.uv_layers.new(name="UVMap")
    for li, loop in enumerate(me.loops):
        uvl.data[li].uv = md.uvs[loop.vertex_index]
    ca = me.color_attributes.new(name="Col", type='FLOAT_COLOR', domain='POINT')
    for i, c in enumerate(md.cols):
        ca.data[i].color = (c[0], c[1], c[2], 1.0)
    try:
        me.color_attributes.active_color = ca
    except Exception:
        pass
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    ob.location = piv
    col.objects.link(ob)
    return ob


def verify_bounds(name):
    bpy.context.view_layer.update()
    ob = bpy.data.objects[name]
    vs = [ob.matrix_world @ v.co for v in ob.data.vertices]
    b = {"x": (min(v.x for v in vs), max(v.x for v in vs)),
         "y": (min(v.y for v in vs), max(v.y for v in vs)),
         "z": (min(v.z for v in vs), max(v.z for v in vs))}
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    print("BOUND %-18s x[%.2f,%.2f] y[%.2f,%.2f] z[%.2f,%.2f] verts=%d tris=%d" % (
        name, b["x"][0], b["x"][1], b["y"][0], b["y"][1], b["z"][0], b["z"][1], len(vs), tris))
    return b


# --------------------------------------------------------------------------------------- strip helpers

def hw_band(seed, base=0.175, wob=0.06):
    def fn(t):
        ends = 0.86 + 0.14 * smoothstep(0.0, 0.08, t) * smoothstep(0.0, 0.08, 1.0 - t)
        w = 1.0 + wob * math.sin(t * 15.0 + seed * 1.9) + 0.5 * wob * math.sin(t * 37.0 + seed * 3.1)
        return base * ends * w
    return fn


def hw_taper(base, tip=0.55, seed=0.0):
    def fn(t):
        w = lerp(1.0, tip, smoothstep(0.55, 1.0, t))
        w *= 1.0 + 0.07 * math.sin(t * 13.0 + seed * 2.7) + 0.04 * math.sin(t * 31.0 + seed)
        return base * w
    return fn


def band_pts(x0, z0, x1, z1, n=7, bow=0.0, hw_seed=0.0, y_mid=0.0, y_end=0.0, y_bow=0.0, wig=0.015):
    """Control points for a band crossing the well from (x0,z0) to (x1,z1) (both ends equal depth y_end,
    bulging toward the camera by y_bow in the middle; y_mid unused kept for clarity)."""
    pts = []
    for i in range(n):
        t = i / float(n - 1)
        x = lerp(x0, x1, t)
        z = lerp(z0, z1, t) + bow * math.sin(math.pi * t) + wig * math.sin(t * 11.0 + hw_seed * 2.3) * math.sin(math.pi * t)
        y = lerp(y_end, y_mid, math.sin(math.pi * t) ** 1.5) + y_bow * math.sin(math.pi * t * 2.0 + hw_seed)
        pts.append((x, y, z))
    return pts


def pillar_arc(cx, radius, z_c, phi0, phi1, z_slant, y_off, y_curve=0.0, n=9):
    """Points wrapped around a vertical pillar (front arc: phi=0 is the point closest to the camera)."""
    pts = []
    for i in range(n):
        t = i / float(n - 1)
        phi = lerp(phi0, phi1, t)
        x = cx + radius * math.sin(phi)
        y = y_off - radius * math.cos(phi)
        z = z_c + z_slant * (t - 0.5) * 2.0 + y_curve * math.sin(math.pi * t) * 0.25
        pts.append((x, y, z))
    return pts


# --------------------------------------------------------------------------------------- OPTION 1

def build_option1(col, mat):
    """Option 1 - 'Topo Enfaixado': the mouth of the well sealed under 7 overlapping spiral turns
    (mummy torso wrap), a diagonal locking band across them, a cinched knot in the middle and two tails."""
    objs = []
    turns = [
        # x0, x1, zmid, tilt, bow, hw, depth y, tone, seed
        (0.22, 5.78, -0.055, 0.015, -0.040, 0.156, 0.014, 0.82, 0.3),
        (0.10, 5.90, -0.345, -0.020, -0.060, 0.176, -0.012, 0.92, 1.4),
        (0.14, 5.86, -0.635, 0.030, -0.050, 0.188, 0.006, 0.84, 2.6),
        (0.08, 5.92, -0.925, -0.025, -0.065, 0.196, -0.030, 0.97, 3.7),
        (0.13, 5.87, -1.215, 0.020, -0.055, 0.192, -0.008, 0.87, 4.9),
        (0.08, 5.92, -1.505, -0.020, -0.060, 0.186, -0.038, 0.95, 6.0),
        (0.20, 5.80, -1.765, 0.020, -0.045, 0.164, -0.016, 0.84, 7.2),
    ]
    for i, (x0, x1, zm, tilt, bow, hw, yd, tone, seed) in enumerate(turns):
        zl = zm + tilt
        zr = zm - tilt
        # path sags/arches across; ends curl away from the camera as if wrapping around the sides
        ctrl = []
        n = 9
        for k in range(n):
            t = k / float(n - 1)
            x = lerp(x0, x1, t)
            z = lerp(zl, zr, t) + bow * math.sin(math.pi * t) + 0.014 * math.sin(t * 13.0 + seed) * math.sin(math.pi * t)
            e = smoothstep(0.88, 1.0, t) + (1.0 - smoothstep(0.0, 0.12, t))
            y = yd + 0.090 * e + 0.008 * math.sin(t * 17.0 + seed * 2.0)
            ctrl.append((x, y, z))
        pts = catmull(ctrl, per=3)
        md = MeshData()
        add_strip(md, pts, hw_band(seed, hw, 0.06), bulge=0.048, thick=0.028, lip=0.017, tone=tone,
                  seed=seed, up_hint=(0, 0, 1), v_off=0.23 * i, flip_u=(i % 2 == 1))
        name = "band_top_%02d" % (i + 1)
        objs.append(finish_object(name, md, col, pts[0], mat))

    # diagonal locking band across the turns (in front, sunlit)
    lock_ctrl = [(0.34, -0.092, -0.10), (1.40, -0.090, -0.42), (2.42, -0.086, -0.70),
                 (3.42, -0.090, -1.02), (4.50, -0.094, -1.34), (5.55, -0.090, -1.68)]
    lock_pts = catmull(lock_ctrl, per=4)
    md = MeshData()
    add_strip(md, lock_pts, hw_band(9.1, 0.185, 0.045), bulge=0.050, thick=0.030, lip=0.018, tone=0.98,
              seed=9.1, up_hint=(0, 0, 1), v_off=0.31)
    add_fringe(md, lock_pts[-1] + Vector((0.02, -0.02, -0.02)), (0.55, -0.1, -0.83), (0.83, 0, 0.55), 5,
               0.15, 0.022, 0.9, 9.1, spread=0.26)
    objs.append(finish_object("band_lock", md, col, lock_pts[0], mat))

    # cinch knot: two short stout bands wrapping the crossing at the centre
    for ki, (kc, seed, tone) in enumerate([(((2.60, -0.122, -0.64), (3.46, -0.128, -1.04)), 11.3, 0.92),
                                           (((2.64, -0.148, -1.04), (3.42, -0.154, -0.62)), 12.7, 0.97)]):
        ctrl = [kc[0], ((kc[0][0] + kc[1][0]) * 0.5, (kc[0][1] + kc[1][1]) * 0.5 - 0.010, (kc[0][2] + kc[1][2]) * 0.5 - 0.014), kc[1]]
        pts = catmull(ctrl, per=5)
        mdk = MeshData()
        add_strip(mdk, pts, hw_band(seed, 0.096, 0.05), bulge=0.042, thick=0.024, lip=0.013, tone=tone,
                  seed=seed, up_hint=(0, 0, 1), v_off=0.4 + ki * 0.17)
        objs.append(finish_object("knot_%s" % ("a" if ki == 0 else "b"), mdk, col, pts[0], mat))

    # two hanging tails from the knot
    for name, ctrl, seed, tone, base_hw in [
        ("tail_l", [(2.82, -0.150, -0.93), (2.70, -0.156, -1.42), (2.62, -0.150, -1.92), (2.46, -0.156, -2.48)], 14.2, 0.90, 0.088),
        ("tail_r", [(3.16, -0.156, -0.92), (3.34, -0.162, -1.50), (3.40, -0.156, -2.08), (3.58, -0.162, -2.66)], 15.9, 0.95, 0.090),
    ]:
        pts = catmull(ctrl, per=6)
        md = MeshData()
        add_strip(md, pts, hw_taper(base_hw, 0.55, seed), bulge=0.034, thick=0.026, lip=0.012, tone=tone,
                  seed=seed, up_hint=(1, 0, 0), v_off=0.13, flip_u=True)
        end_p = pts[-1]
        tend = (pts[-1] - pts[-2]).normalized()
        lat = Vector((1, 0, 0))
        add_fringe(md, end_p - tend * 0.01, tend, lat, 5, 0.16, 0.020, tone * 0.97, seed + 3.0, spread=0.17)
        objs.append(finish_object(name, md, col, pts[0], mat))
    return objs


# --------------------------------------------------------------------------------------- OPTION 2

def build_option2(col, mat):
    """Option 2 - 'Pilares Enfaixados': both pillars wrapped in overlapping spiral linen turns (like a
    mummy's limbs), three long bandages tied between the pillars across the mouth, and hanging tails."""
    objs = []
    # pillar spiral turns: 6 per pillar, alternating slant, from z +0.05 down to -1.55
    zs = [0.03, -0.245, -0.50, -0.76, -1.04, -1.30, -1.56]
    for side, cx in (("l", -0.78), ("r", 6.78)):
        radius = 0.66
        for i, zc in enumerate(zs):
            slant = 0.10 if (i % 2 == 0) else -0.085
            pts = catmull(pillar_arc(cx, radius, zc, -1.72, 1.72, slant, 0.0, 0.012, 9), per=3)
            seed = (2.1 if side == "l" else 7.4) + i * 1.31
            md = MeshData()
            tone = 0.80 + 0.16 * (0.5 + 0.5 * math.sin(i * 1.9 + (0.0 if side == "l" else 1.2)))
            add_strip(md, pts, hw_band(seed, 0.172, 0.05), bulge=0.042, thick=0.028, lip=0.016, tone=tone,
                      seed=seed, up_hint=(0, 0, 1), v_off=0.11 * i + (0.0 if side == "l" else 0.23))
            objs.append(finish_object("band_p%s_%02d" % (side, i + 1), md, col, pts[0], mat))

    # three long bands tied between the pillars (ends tucked under the pillar turns)
    # H2 first (back), H1 (middle), D (front diagonal)
    h2_ctrl = [(-0.36, -0.26, -0.58), (1.20, -0.16, -0.74), (3.00, -0.10, -0.82), (4.80, -0.16, -0.76), (6.36, -0.26, -0.56)]
    h2 = catmull(h2_ctrl, per=4)
    md = MeshData()
    add_strip(md, h2, hw_band(21.4, 0.150, 0.05), bulge=0.044, thick=0.028, lip=0.016, tone=0.84,
              seed=21.4, up_hint=(0, 0, 1), v_off=0.27)
    objs.append(finish_object("band_h2", md, col, h2[0], mat))

    h1_ctrl = [(-0.36, -0.40, -0.10), (1.30, -0.22, -0.26), (3.00, -0.14, -0.32), (4.70, -0.22, -0.26), (6.36, -0.40, -0.08)]
    h1 = catmull(h1_ctrl, per=4)
    md = MeshData()
    add_strip(md, h1, hw_band(22.8, 0.160, 0.05), bulge=0.046, thick=0.028, lip=0.016, tone=0.93,
              seed=22.8, up_hint=(0, 0, 1), v_off=0.41)
    add_fringe(md, h1[0] - Vector((0.01, 0, 0)), (-0.6, 0, 0.8), (0.8, 0, 0.6), 4, 0.10, 0.018, 0.88, 22.8, spread=0.18)
    objs.append(finish_object("band_h1", md, col, h1[0], mat))

    d_ctrl = [(-0.34, -0.46, -0.02), (1.20, -0.26, -0.28), (3.05, -0.18, -0.70), (4.80, -0.24, -1.06), (6.34, -0.42, -1.36)]
    d_pts = catmull(d_ctrl, per=4)
    md = MeshData()
    add_strip(md, d_pts, hw_band(24.3, 0.162, 0.05), bulge=0.048, thick=0.030, lip=0.017, tone=0.98,
              seed=24.3, up_hint=(0, 0, 1), v_off=0.55)
    add_fringe(md, d_pts[-1] + Vector((0.01, -0.015, -0.02)), (0.55, -0.1, -0.83), (0.83, 0, 0.55), 4, 0.12, 0.020, 0.9, 24.3, spread=0.22)
    objs.append(finish_object("band_d", md, col, d_pts[0], mat))

    # knots + hanging tails on both pillars (where the top turn cinches the long bands)
    for side, kc, tctrl, seed, tone in [
        ("l", (-0.78, -0.635, -0.86), [(-0.90, -0.640, -0.98), (-0.98, -0.648, -1.52), (-1.05, -0.640, -2.06), (-1.16, -0.648, -2.58)], 26.5, 0.90),
        ("r", (6.70, -0.630, -1.16), [(6.58, -0.636, -1.28), (6.50, -0.644, -1.82), (6.42, -0.636, -2.36), (6.34, -0.644, -2.86)], 28.1, 0.94),
    ]:
        # short cinch band across the pillar front at the knot height
        cinch = catmull([(kc[0] - 0.46, kc[1] + 0.10, kc[2] + 0.10), (kc[0], kc[1] - 0.012, kc[2]),
                         (kc[0] + 0.46, kc[1] + 0.10, kc[2] - 0.10)], per=5)
        mdk = MeshData()
        add_strip(mdk, cinch, hw_band(seed + 0.4, 0.080, 0.05), bulge=0.030, thick=0.022, lip=0.012, tone=tone,
                  seed=seed + 0.4, up_hint=(0, 0, 1), v_off=0.62)
        objs.append(finish_object("knot_%s" % side, mdk, col, cinch[0], mat))
        pts = catmull(tctrl, per=6)
        md = MeshData()
        add_strip(md, pts, hw_taper(0.086, 0.52, seed), bulge=0.032, thick=0.025, lip=0.012, tone=tone,
                  seed=seed, up_hint=(1, 0, 0), v_off=0.21, flip_u=True)
        tend = (pts[-1] - pts[-2]).normalized()
        add_fringe(md, pts[-1] - tend * 0.01, tend, Vector((1, 0, 0)), 5, 0.15, 0.020, tone * 0.97, seed + 2.2, spread=0.16)
        objs.append(finish_object("tail_p%s" % side, md, col, pts[0], mat))
    return objs


# --------------------------------------------------------------------------------------- OPTION 3

def build_option3(col, mat):
    """Option 3 - 'Rolo e Faixa': a big rolled bandage tucked in the top-left corner, two wide bands
    unrolling from it in a crossing wrap over the mouth, a twin cinch on the crossing and two tails."""
    objs = []
    # band A (back): from the roll sweeping down-right
    a_ctrl = [(0.62, 0.004, -0.26), (1.70, 0.002, -0.56), (2.90, 0.000, -0.90), (4.30, 0.002, -1.28), (5.92, 0.006, -1.64)]
    a_pts = catmull(a_ctrl, per=4)
    md = MeshData()
    add_strip(md, a_pts, hw_band(31.2, 0.200, 0.05), bulge=0.050, thick=0.030, lip=0.017, tone=0.86,
              seed=31.2, up_hint=(0, 0, 1), v_off=0.09)
    add_fringe(md, a_pts[-1] + Vector((0.02, -0.02, 0)), (0.78, -0.05, -0.62), (0.62, 0, 0.78), 5, 0.12, 0.020, 0.86, 31.2, spread=0.24)
    objs.append(finish_object("band_a", md, col, a_pts[0], mat))

    # band B (front): from the right sweeping down-left across A
    b_ctrl = [(5.82, -0.048, -0.14), (4.70, -0.052, -0.42), (3.48, -0.056, -0.84), (2.10, -0.052, -1.32), (0.62, -0.046, -1.68)]
    b_pts = catmull(b_ctrl, per=4)
    md = MeshData()
    add_strip(md, b_pts, hw_band(33.7, 0.206, 0.05), bulge=0.054, thick=0.032, lip=0.018, tone=0.97,
              seed=33.7, up_hint=(0, 0, 1), v_off=0.33)
    add_fringe(md, b_pts[-1] + Vector((-0.02, -0.02, 0)), (-0.78, -0.05, -0.62), (0.62, 0, 0.78), 5, 0.12, 0.020, 0.94, 33.7, spread=0.24)
    objs.append(finish_object("band_b", md, col, b_pts[0], mat))

    # twin cinch bands around the crossing
    for ki, ctrl, seed, tone in [
        (0, [(2.62, -0.098, -1.34), (3.10, -0.104, -0.94), (3.68, -0.100, -0.46)], 35.1, 0.90),
        (1, [(2.86, -0.122, -1.40), (3.34, -0.128, -1.00), (3.92, -0.124, -0.52)], 36.6, 0.97),
    ]:
        pts = catmull(ctrl, per=5)
        mdk = MeshData()
        add_strip(mdk, pts, hw_band(seed, 0.086, 0.05), bulge=0.038, thick=0.024, lip=0.012, tone=tone,
                  seed=seed, up_hint=(0, 0, 1), v_off=0.45 + 0.19 * ki)
        objs.append(finish_object("cinch_%s" % ("a" if ki == 0 else "b"), mdk, col, pts[0], mat))

    # tail from the knot
    t_ctrl = [(3.14, -0.150, -1.12), (3.08, -0.156, -1.62), (2.96, -0.150, -2.12), (2.88, -0.156, -2.58)]
    pts = catmull(t_ctrl, per=6)
    md = MeshData()
    add_strip(md, pts, hw_taper(0.084, 0.52, 37.4), bulge=0.032, thick=0.025, lip=0.012, tone=0.92,
              seed=37.4, up_hint=(1, 0, 0), v_off=0.19, flip_u=True)
    tend = (pts[-1] - pts[-2]).normalized()
    add_fringe(md, pts[-1] - tend * 0.01, tend, Vector((1, 0, 0)), 5, 0.15, 0.020, 0.9, 40.1, spread=0.16)
    objs.append(finish_object("tail_knot", md, col, pts[0], mat))

    # tail from the roll
    t2_ctrl = [(1.00, -0.176, -0.84), (1.12, -0.184, -1.28), (1.16, -0.176, -1.74), (1.08, -0.184, -2.18), (1.00, -0.180, -2.52)]
    pts = catmull(t2_ctrl, per=6)
    md = MeshData()
    add_strip(md, pts, hw_taper(0.090, 0.55, 39.2), bulge=0.034, thick=0.026, lip=0.012, tone=0.90,
              seed=39.2, up_hint=(1, 0, 0), v_off=0.52, flip_u=True)
    tend = (pts[-1] - pts[-2]).normalized()
    add_fringe(md, pts[-1] - tend * 0.01, tend, Vector((1, 0, 0)), 5, 0.16, 0.020, 0.88, 41.8, spread=0.17)
    objs.append(finish_object("tail_roll", md, col, pts[0], mat))

    # the rolled bandage in the top-left corner (spiral wound ribbon, axis pointing camera-right-down)
    md = MeshData()
    center = Vector((0.95, -0.14, -0.52))
    axis = Vector((0.52, -0.68, -0.46)).normalized()
    add_helix_roll(md, center, axis, (0.2, -0.28, 0.94), r_in=0.085, r_out=0.355, turns=3.35, width=0.66,
                   bulge=0.040, thick=0.032, tone=0.96, seed=43.0)
    add_roll_end(md, center, axis, (0.2, -0.28, 0.94), r_out=0.355, width=0.66, tone=0.94, seed=43.0)
    objs.append(finish_object("roll", md, col, center, mat))
    return objs


# --------------------------------------------------------------------------------------- export / build

def export_option(col_name, path):
    col = get_collection(col_name)
    bpy.ops.object.select_all(action='DESELECT')
    for ob in col.objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = col.objects[0]
    bpy.ops.export_scene.gltf(
        filepath=path, export_format='GLB', use_selection=True, export_apply=True, export_yup=True,
        export_normals=True, export_tangents=False, export_materials='NONE', export_vertex_color='ACTIVE',
        export_all_vertex_colors=False, export_texcoords=True, export_animations=False, export_skins=False,
        export_morph=False, export_cameras=False, export_lights=False, export_extras=False)
    print("EXPORTED", path, os.path.getsize(path))


def build_all():
    clear_prev()
    mat = mat_linen_preview()
    os.makedirs(OUT_DIR, exist_ok=True)
    # keep the default scene clean: hide the startup objects
    for nm in ("Cube", "Light", "Camera"):
        ob = bpy.data.objects.get(nm)
        if ob is not None:
            ob.hide_viewport = True
            ob.hide_render = True
    all_cols = {}
    for opt, builder in ((1, build_option1), (2, build_option2), (3, build_option3)):
        col = get_collection("WrapFx%d" % opt)
        objs = builder(col, mat)
        all_cols[opt] = col
        print("OPTION", opt, "objects:", [o.name for o in objs])
        for o in objs:
            verify_bounds(o.name)
        export_option("WrapFx%d" % opt, os.path.join(OUT_DIR, "linen_wrap_%d.glb" % opt))
    # leave only option 1 visible for the first viewport look
    show_option(1)
    print("LINEN WRAP BUILD DONE")


def show_option(opt):
    for k in (1, 2, 3):
        col = bpy.data.collections.get("WrapFx%d" % k)
        if col is None:
            continue
        lc = bpy.context.view_layer.layer_collection.children.get("WrapFx%d" % k)
        if lc is not None:
            lc.hide_viewport = (k != opt)
        for ob in col.objects:
            ob.hide_render = (k != opt)
    bpy.context.view_layer.update()


def setup_preview_camera(res_x=1200, res_y=620, x0=3.0, z0=-1.18, width=9.4):
    scene = bpy.context.scene
    cam = bpy.data.objects.get("PreviewCam")
    if cam is None:
        cd = bpy.data.cameras.new("PreviewCam")
        cam = bpy.data.objects.new("PreviewCam", cd)
        scene.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = width
    cam.location = (x0, -20.0, z0)
    cam.rotation_euler = (math.pi / 2.0, 0.0, 0.0)
    scene.camera = cam
    scene.render.resolution_x = res_x
    scene.render.resolution_y = res_y
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.film_transparent = False
    w = scene.world or bpy.data.worlds.new("World")
    scene.world = w
    w.use_nodes = True
    bg = w.node_tree.nodes.get("Background")
    if bg is not None:
        bg.inputs[0].default_value = (0.045, 0.03, 0.05, 1.0)
        bg.inputs[1].default_value = 1.0
    for eng in ('BLENDER_EEVEE_NEXT', 'BLENDER_EEVEE', 'CYCLES'):
        try:
            scene.render.engine = eng
            break
        except Exception:
            pass
    print("PREVIEW ENGINE", scene.render.engine)


def render_option(opt, path, **kw):
    show_option(opt)
    setup_preview_camera(**kw)
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    print("RENDERED", path)


def render_all_previews(out_dir=None):
    out_dir = out_dir or os.path.join(REPO, "captures", "linen_wrap")
    os.makedirs(out_dir, exist_ok=True)
    paths = []
    for opt in (1, 2, 3):
        p = os.path.join(out_dir, "blender_opt%d.png" % opt)
        render_option(opt, p)
        paths.append(p)
    show_option(1)
    return paths


if __name__ == "__main__":
    build_all()
