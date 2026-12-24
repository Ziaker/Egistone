"""Egistone, pillars built around the HUD. Shared kit: the HUD contract, mesh helpers, pass renders and export (Blender 5.2).

Local pillar space: u = across (0 = centre of the spell cards and of the raise rail), y = depth (-0.40 is the plane where
1 unit = 80 HUD px), z = up. HUD px -> z: (210 - y) / 80. Left pillar centre x = -0.775, right pillar centre x = 6.775.
"""
import bpy, bmesh, math
import numpy as np
from pathlib import Path
from math import sin, cos, pi, tau, sqrt
from mathutils import Vector, Matrix


# ---- the HUD contract, measured in scripts/game_3d.gd (hud px, 720 x 1280) ----
def z_of(px):
    return (210.0 - px) / 80.0


CARDS = [z_of(378 + 168 * i) for i in range(4)]      # centres of the four spell cards: -2.1 -4.2 -6.3 -8.4
CARD = 0.55                                          # half of the 88 px card
DOTS = 0.70                                          # the level dots sit this far under the card's centre
PLATE = (0.125, -2.60)                               # achievement: hud y 200..418
SIGN = (-2.62, -3.12)                                # the "stack goes here" sign over the rail
RAIL = (-3.16, -7.86)                                # the slider's rail
RAIL_W = 0.24                                        # and its half width
KNOB, KNOB_Z = 0.55, z_of(820)                       # the slider's handle at rest
CAP, CAP_W = (-8.32, -8.74), 0.62                    # the SUBIR caption
CX = {'L': -0.775, 'R': 6.775}
TOP, GROUND, FOOT = 1.22, -11.5, -12.6

COL = None      # collection being filled
SIDE = 'L'


def new_mat(name):
    m = bpy.data.materials.get(name)
    if m is None:
        n = len([k for k in bpy.data.materials if 'pid' in k.keys()]) + 1
        m = bpy.data.materials.new(name)
        m.use_nodes = True
        m['pid'] = n
    return m


def put(name, me, mat):
    me.materials.clear()
    me.materials.append(new_mat(mat))
    o = bpy.data.objects.new(name, me)
    COL.objects.link(o)
    o.location.x = CX[SIDE]
    o['mat'] = mat
    return o


def from_bm(bm, name, mat, bevel=0.0, seg=2, sharp=38):
    me = bpy.data.meshes.new(name)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    me.set_sharp_from_angle(angle=math.radians(sharp))
    o = put(name, me, mat)
    if bevel > 0:
        b = o.modifiers.new('b', 'BEVEL')
        b.width = bevel
        b.segments = seg
        b.limit_method = 'ANGLE'
        b.angle_limit = math.radians(30)
    return o


def box(mat, u0, u1, y0, y1, z0, z1, bevel=0.02, seg=2, taper=0.0, name='box'):
    """taper: the top is narrower by this much on each side."""
    bm = bmesh.new()
    v = [bm.verts.new(p) for p in [(u0, y0, z0), (u1, y0, z0), (u1, y1, z0), (u0, y1, z0),
                                   (u0 + taper, y0 + taper, z1), (u1 - taper, y0 + taper, z1), (u1 - taper, y1, z1), (u0 + taper, y1, z1)]]
    for f in [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7), (4, 5, 6, 7), (3, 2, 1, 0)]:
        bm.faces.new([v[i] for i in f])
    return from_bm(bm, name, mat, bevel=bevel, seg=seg)


def rrect(w, z0, z1, r, n=8, top=None, bottom=None):
    """Closed outline (u, z), counter-clockwise from the front. top / bottom: other corner radii."""
    rt = r if top is None else top
    rb = r if bottom is None else bottom
    pts = []
    for cx, cz, a0, rr in [(w - rb, z0 + rb, -pi / 2, rb), (w - rt, z1 - rt, 0, rt), (-w + rt, z1 - rt, pi / 2, rt), (-w + rb, z0 + rb, pi, rb)]:
        for i in range(n + 1):
            a = a0 + (pi / 2) * i / n
            pts.append((cx + rr * cos(a), cz + rr * sin(a)))
    return pts


def slab(mat, pts, y0, y1, bevel=0.015, seg=2, name='slab'):
    """Extrudes an outline (u, z) from y0 (front) to y1 (back)."""
    bm = bmesh.new()
    a = [bm.verts.new((u, y0, z)) for u, z in pts]
    b = [bm.verts.new((u, y1, z)) for u, z in pts]
    n = len(pts)
    bm.faces.new(a)
    bm.faces.new(b[::-1])
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new([a[i], b[i], b[j], a[j]])
    return from_bm(bm, name, mat, bevel=bevel, seg=seg)


def ring(mat, outer, inner, y0, y1, bevel=0.012, seg=2, name='ring', dish=0.0):
    """A frame between two outlines with the same number of points. dish: how far the inner edge sinks."""
    bm = bmesh.new()
    n = len(outer)
    assert n == len(inner)
    rows = [[bm.verts.new((u, y, z)) for u, z in pts] for pts, y in ((outer, y0), (inner, y0 + dish), (inner, y1), (outer, y1))]
    for i in range(n):
        j = (i + 1) % n
        for k in range(4):
            p, q = rows[k], rows[(k + 1) % 4]
            bm.faces.new([p[i], p[j], q[j], q[i]])
    return from_bm(bm, name, mat, bevel=bevel, seg=seg)


def lathe(mat, prof, n=64, u=0.0, y=0.0, sy=1.0, fn=None, name='lathe', e=1.0):
    """prof: (radius, z). fn(angle, i) scales the radius. sy squashes the depth. e < 1 squares the section."""
    bm = bmesh.new()
    rows = []
    for i, (r, z) in enumerate(prof):
        row = []
        for j in range(n):
            a = tau * j / n
            k = r * (fn(a, i) if fn else 1.0)
            c, s = cos(a), sin(a)
            if e != 1.0:
                c = math.copysign(abs(c) ** e, c)
                s = math.copysign(abs(s) ** e, s)
            row.append(bm.verts.new((u + k * s, y - k * c * sy, z)))
        rows.append(row)
    for p, q in zip(rows, rows[1:]):
        for j in range(n):
            k = (j + 1) % n
            bm.faces.new([p[j], p[k], q[k], q[j]])
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    return from_bm(bm, name, mat)


def moulding(mat, prof, w, back=0.40, name='moulding', sharp=38):
    """A cornice on a box: profile (out, z) pushed out of the front face y = -0.40 and of both sides of a half width w."""
    bm = bmesh.new()
    rows = []
    for out, z in prof:
        rows.append([bm.verts.new(p) for p in [(-w - out, back, z), (-w - out, -0.40 - out, z), (w + out, -0.40 - out, z), (w + out, back, z)]])
    for p, q in zip(rows, rows[1:]):
        for j in range(3):
            bm.faces.new([p[j], p[j + 1], q[j + 1], q[j]])
    bm.faces.new(rows[0][::-1])
    bm.faces.new(rows[-1])
    return from_bm(bm, name, mat, sharp=sharp)


def tube(mat, pts, r, n=10, name='tube', closed=False):
    """pts: (u, y, z); r: number or list."""
    bm = bmesh.new()
    P = [Vector(p) for p in pts]
    rows = []
    N = len(P)
    up = Vector((0, 1, 0))
    for i, p in enumerate(P):
        a = P[(i - 1) % N] if closed else P[max(0, i - 1)]
        b = P[(i + 1) % N] if closed else P[min(N - 1, i + 1)]
        t = (b - a).normalized()
        s = t.cross(up)
        s = s.normalized() if s.length > 1e-4 else Vector((1, 0, 0))
        w = s.cross(t).normalized()
        rr = float(r[i] if isinstance(r, (list, tuple)) else r)
        rows.append([bm.verts.new(p + rr * (s * cos(tau * j / n) + w * sin(tau * j / n))) for j in range(n)])
    for i in range(N if closed else N - 1):
        p, q = rows[i], rows[(i + 1) % N]
        for j in range(n):
            k = (j + 1) % n
            bm.faces.new([p[j], p[k], q[k], q[j]])
    if not closed:
        bm.faces.new(rows[0][::-1])
        bm.faces.new(rows[-1])
    return from_bm(bm, name, mat)


class Clay:
    """Organic sculpt: overlapping solids fused by a voxel remesh and relaxed."""
    def __init__(self):
        self.bm = bmesh.new()

    def ball(self, u, y, z, a, b, c, rot=None):
        m = Matrix.Translation((u, y, z)) @ (Matrix.Rotation(rot[1], 4, rot[0]) if rot else Matrix()) @ Matrix.Diagonal((a, b, c, 1))
        bmesh.ops.create_uvsphere(self.bm, u_segments=28, v_segments=16, radius=1.0, matrix=m)
        return self

    def pair(self, u, *a, rot=None):
        self.ball(u, *a, rot=rot)
        other = None
        if rot:
            other = (rot[0], rot[1] if rot[0] == 'X' else -rot[1])
        return self.ball(-u, *a, rot=other)

    def limb(self, p, q, r0, r1, n=9):
        p, q = Vector(p), Vector(q)
        for i in range(n):
            t = i / (n - 1)
            bmesh.ops.create_uvsphere(self.bm, u_segments=20, v_segments=12, radius=r0 + (r1 - r0) * t, matrix=Matrix.Translation(p.lerp(q, t)))
        return self

    def limbs(self, p, q, r0, r1, n=9):
        self.limb(p, q, r0, r1, n)
        return self.limb((-p[0],) + tuple(p[1:]), (-q[0],) + tuple(q[1:]), r0, r1, n)

    def done(self, mat, name, voxel=0.014, smooth=6):
        me = bpy.data.meshes.new(name)
        self.bm.to_mesh(me)
        self.bm.free()
        o = put(name, me, mat)
        r = o.modifiers.new('r', 'REMESH')
        r.mode = 'VOXEL'
        r.voxel_size = voxel
        r.use_smooth_shade = True
        s = o.modifiers.new('s', 'SMOOTH')
        s.factor = 0.5
        s.iterations = smooth
        return o


# ---- scene ----
def clean():
    for c in list(bpy.data.collections):
        bpy.data.collections.remove(c)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for b in (bpy.data.meshes, bpy.data.materials, bpy.data.cameras, bpy.data.lights, bpy.data.images):
        for x in list(b):
            b.remove(x)


def begin(name, side):
    global COL, SIDE
    SIDE = side
    full = f'{name}_{side}'
    old = bpy.data.collections.get(full)
    if old:
        for o in list(old.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.collections.remove(old)
    COL = bpy.data.collections.new(full)
    bpy.context.scene.collection.children.link(COL)
    return COL


# ---- passes: the finished sculpt through the game's own camera, the painter's guide and the normal map. The pillars never
# move against that camera, so one projected picture per pillar gives every visible face its texels and nothing smears ----
PX = 300                     # texels per unit while painting (halved in the final texture)
EYE = (3.0, -30.4, -1.6)     # Camera3D of game_3d.gd; the painted picture lies on the plane y = -0.40, 30 units away
U0, U1 = -0.86, 0.84         # painted width of the left pillar; the right one is its mirror
Z0, Z1 = -12.1, 1.5


def pass_mat(kind):
    m = bpy.data.materials.get('pass_' + kind)
    if m:
        return m
    m = bpy.data.materials.new('pass_' + kind)
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.clear()
    out = nt.nodes.new('ShaderNodeOutputMaterial')
    em = nt.nodes.new('ShaderNodeEmission')
    nt.links.new(em.outputs[0], out.inputs['Surface'])
    if kind in ('normal', 'pos'):
        g = nt.nodes.new('ShaderNodeNewGeometry')
        nt.links.new(g.outputs['Normal' if kind == 'normal' else 'Position'], em.inputs['Color'])
    elif kind == 'ao':
        a = nt.nodes.new('ShaderNodeAmbientOcclusion')
        a.samples = 24
        a.inputs['Distance'].default_value = 0.45
        nt.links.new(a.outputs['AO'], em.inputs['Color'])
    elif kind == 'id':
        a = nt.nodes.new('ShaderNodeObjectInfo')
        nt.links.new(a.outputs['Object Index'], em.inputs['Color'])
    return m


def passes(name, side, out, kinds=('normal', 'pos', 'ao', 'id')):
    sc = bpy.context.scene
    vl = bpy.context.view_layer
    full = f'{name}_{side}'
    for c in sc.collection.children:
        c.hide_render = c.name != full
    try:
        sc.render.engine = 'CYCLES'
        pr = bpy.context.preferences.addons['cycles'].preferences
        pr.compute_device_type = 'OPTIX'
        pr.get_devices()
        for d in pr.devices:
            d.use = d.type != 'CPU'
        sc.cycles.device = 'GPU'
    except Exception as ex:
        print('cpu', ex)
    try:
        sc.view_settings.view_transform = 'Raw'
    except TypeError:
        sc.view_settings.view_transform = 'Standard'
    sc.render.film_transparent = True
    sc.render.image_settings.file_format = 'OPEN_EXR'
    sc.render.image_settings.color_mode = 'RGBA'
    sc.render.image_settings.color_depth = '32'
    sc.render.resolution_percentage = 100
    sc.cycles.use_denoising = False
    sc.cycles.pixel_filter_type = 'BOX'
    cam = bpy.data.objects.get('passcam')
    if cam is None:
        cam = bpy.data.objects.new('passcam', bpy.data.cameras.new('passcam'))
        sc.collection.objects.link(cam)
    cam.data.type = 'PERSP'
    cam.data.clip_end = 100
    cam.data.sensor_fit = 'AUTO'
    cam.data.sensor_width = 36
    sc.camera = cam
    for o in bpy.data.collections[full].objects:
        o.pass_index = new_mat(o['mat'])['pid']
    sg = 1 if side == 'L' else -1
    w, h = U1 - U0, Z1 - Z0
    cam.location = EYE
    cam.rotation_euler = (pi / 2, 0, 0)
    cam.data.lens = 36 * 30 / h
    cam.data.shift_x = (CX[side] + (U0 + U1) / 2 * sg - EYE[0]) / h
    cam.data.shift_y = ((Z0 + Z1) / 2 - EYE[2]) / h
    sc.render.resolution_x = round(w * PX)
    sc.render.resolution_y = round(h * PX)
    for k in kinds:
        vl.material_override = pass_mat(k)
        sc.cycles.samples = {'ao': 24, 'normal': 9}.get(k, 1)
        f = Path(out) / f'{full}_{k}.exr'
        sc.render.filepath = str(f)
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(str(f))
        im.colorspace_settings.name = 'Non-Color'
        a = np.empty(im.size[0] * im.size[1] * 4, np.float32)
        im.pixels.foreach_get(a)
        np.save(str(f.with_suffix('.npy')), a.reshape(im.size[1], im.size[0], 4)[::-1])
        bpy.data.images.remove(im)
        f.unlink()
    vl.material_override = None
    for c in sc.collection.children:
        c.hide_render = False


# ---- game mesh: one object per pillar, under the 10,000 triangle cap, UVs from the painted views ----
ATLAS = (512, 2048)
SCALE = 150.0


def uv_of(co, side):
    k = 30.0 / (co.y - EYE[1])
    x, z = EYE[0] + (co.x - EYE[0]) * k, EYE[2] + (co.z - EYE[2]) * k
    u = x - CX[side] + (-U0 if side == 'L' else U1)
    return ((u * SCALE + (0 if side == 'L' else 257)) / ATLAS[0], 1.0 - (Z1 - z) * SCALE / ATLAS[1])


def low(name, side, cap=9900):
    full = f'{name}_{side}'
    dg = bpy.context.evaluated_depsgraph_get()
    bm = bmesh.new()
    for o in bpy.data.collections[full].objects:
        me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
        me.transform(o.matrix_world)
        bm.from_mesh(me)
        bpy.data.meshes.remove(me)
    # faces no camera of the game ever sees: turned away from it, or buried in the back
    dead = [f for f in bm.faces if f.normal.y > 0.35 or f.calc_center_median().y > 0.40]
    bmesh.ops.delete(bm, geom=dead, context='FACES')
    bmesh.ops.triangulate(bm, faces=bm.faces)
    me = bpy.data.meshes.new('low_' + full)
    bm.to_mesh(me)
    bm.free()
    nm = 'low_' + full
    old = bpy.data.objects.get(nm)
    if old:
        bpy.data.objects.remove(old, do_unlink=True)
    ob = bpy.data.objects.new(nm, me)
    lc = bpy.data.collections.get('Jogo') or bpy.data.collections.new('Jogo')
    if lc.name not in bpy.context.scene.collection.children:
        bpy.context.scene.collection.children.link(lc)
    lc.objects.link(ob)
    n0 = len(me.polygons)
    if n0 > cap:
        d = ob.modifiers.new('d', 'DECIMATE')
        d.ratio = cap / n0
        dg = bpy.context.evaluated_depsgraph_get()
        me2 = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
        ob.modifiers.clear()
        ob.data = me2
        bpy.data.meshes.remove(me)
        me = me2
        me.name = nm
    me.materials.clear()
    while me.uv_layers:
        me.uv_layers.remove(me.uv_layers[0])
    uv = me.uv_layers.new(name='UVMap')
    for p in me.polygons:
        p.use_smooth = True
        for li in p.loop_indices:
            uv.data[li].uv = uv_of(me.vertices[me.loops[li].vertex_index].co, side)
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    return ob, n0, tris


def export(name, path):
    obs = [bpy.data.objects[f'low_{name}_{s}'] for s in 'LR']
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.export_scene.gltf(filepath=str(path), use_selection=True, export_format='GLB', export_materials='NONE', export_yup=True,
                              export_normals=True, export_texcoords=True, export_apply=True)
