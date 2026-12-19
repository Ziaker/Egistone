"""Egistone 3D maps (creator, 2026-12-18): "outros mapas, não só ser sempre a areia, mas também o mar do Nilo, uma
pirâmide, uma vila, outros". Built procedurally in Blender (Tripo had no credits; the Blender MCP has no asset
libraries switched on). Run inside Blender:

    exec(open(r"...\\tools\\art\\maps_nilo_blender.py").read())      # builds every map and exports the GLBs
    build("piramide"); preview()                                    # one map, through the game camera

Blender axes: x right, y away from the camera (Godot -z), z up. The board fills x 0..6, z -11.5..0 at y ~0; the game
camera sits at (3, -30.4, -1.6), 120 mm on a 36 mm sensor, shifted down (tools: preview()). Floor level is z -11.5.

Each map GLB holds objects named by material: Godot (game_3d._build_map) gives every prefix its own material
(water_, stone_, limestone_, granite_, mud_, plaster_, earth_, sand_, wood_, reed_, leaf_, trunk_, cloth_, gold_,
paint_, clay_). Colour and ambient occlusion are baked into vertex colours (COLOR_0); every object stays under
10,000 triangles (creator's cap). References: docs/art-references.md section 21.
"""
import math
import os
import random

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = r"C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone"
OUT = os.path.join(ROOT, "assets", "art", "maps")
FZ = -11.5           # floor level (top of the old sand front)
MAX_TRIS = 10000


# ------------------------------------------------------------------------------------------------ geometry buffers
class Part:
    """One material bucket: a bmesh plus a colour function per added piece."""

    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.col = self.bm.loops.layers.float_color.new("Col")

    def add(self, verts, faces, color):
        """verts: list of Vector; faces: index tuples; color: callable(pos, normal) -> (r, g, b) or a tuple."""
        bv = [self.bm.verts.new(v) for v in verts]
        made = []
        for f in faces:
            try:
                made.append(self.bm.faces.new([bv[i] for i in f]))
            except ValueError:
                pass
        for f in made:
            f.normal_update()
            for lp in f.loops:
                c = color(lp.vert.co, f.normal) if callable(color) else color
                lp[self.col] = (c[0], c[1], c[2], 1.0)
        return made

    def tris(self):
        return sum(len(f.verts) - 2 for f in self.bm.faces)


PARTS = {}


def part(name):
    if name not in PARTS:
        PARTS[name] = Part(name)
    return PARTS[name]


def hexc(h, k=1.0):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 * k for i in (0, 2, 4))


def mix(a, b, t):
    return tuple(a[i] * (1 - t) + b[i] * t for i in range(3))


def wob(p, s=1.0):
    """Smooth pseudo-variation from summed sines (CPU bake only)."""
    return (math.sin(p.x * 1.7 * s + p.y * 0.6) + math.sin(p.y * 2.3 * s - p.z * 0.9) + math.sin(p.z * 1.9 * s + p.x * 1.1)) / 3.0


def brick(base, courses=1.0):
    """Mud brick under the baked light: lit and shaded faces, darker at the foot of the wall. `courses` adds a faint
    banding term that only shows where a mesh has vertices at several heights (plain boxes carry just the light)."""
    L = Vector((-0.55, -0.6, 0.58)).normalized()

    def f(p, n):
        k = 0.7 + 0.42 * max(0.0, n.dot(L))
        k *= 1.0 + 0.07 * wob(p, 2.0)
        k *= 1.0 - courses * 0.06 * (0.5 + 0.5 * math.sin(p.z * 9.0))
        k *= 0.82 + 0.18 * max(0.0, min(1.0, (p.z - FZ) / 1.0))
        return tuple(min(1.0, x * k) for x in base)
    return f


def facelit(base, var=0.06):
    """Baked directional light for large far masses: the face toward the camera-left sun is lit, the right side and
    the course undersides fall into shade (the game's sun alone leaves big planes flat at this distance)."""
    L = Vector((-0.55, -0.6, 0.58)).normalized()

    def f(p, n):
        k = 0.62 + 0.5 * max(0.0, n.dot(L))
        k *= 1.0 + var * wob(p)
        return tuple(min(1.0, x * k) for x in base)
    return f


def shade(base, var=0.08, ao_floor=None, ao=0.35, top=0.06):
    """Colour function: base colour, summed-sine variation, darker toward the floor (contact AO), lighter on tops."""
    def f(p, n):
        c = base
        k = 1.0 + var * wob(p)
        if ao_floor is not None:
            h = max(0.0, min(1.0, (p.z - ao_floor) / 1.2))
            k *= (1.0 - ao) + ao * h
        k *= 1.0 + top * max(0.0, n.z)
        return tuple(min(1.0, x * k) for x in c)
    return f


# ------------------------------------------------------------------------------------------------ primitives
def box(pt, c, s, color, rz=0.0, taper=0.0, bevel_top=0.0):
    """Box centred at c (x, y on the floor plane; z = bottom) with size s; taper shrinks the top (fraction)."""
    cx, cy, cz = c
    sx, sy, sz = s
    t = 1.0 - taper
    R = Matrix.Rotation(rz, 3, "Z")
    pts = []
    for z, k in ((0.0, 1.0), (sz, t)):
        for dx, dy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            v = R @ Vector((dx * sx * 0.5 * k, dy * sy * 0.5 * k, z))
            pts.append(Vector((cx, cy, cz)) + v)
    faces = [(0, 3, 2, 1), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)]
    return pt.add(pts, faces, color)


def lathe(pt, c, profile, segs, color, rz=0.0, sx=1.0, sy=1.0, cap_top=True, cap_bottom=False):
    """Surface of revolution around a vertical axis at c; profile: [(radius, z)] bottom to top."""
    cx, cy, cz = c
    verts = []
    for r, z in profile:
        for i in range(segs):
            a = rz + math.tau * i / segs
            verts.append(Vector((cx + math.cos(a) * r * sx, cy + math.sin(a) * r * sy, cz + z)))
    faces = []
    for j in range(len(profile) - 1):
        for i in range(segs):
            a = j * segs + i
            b = j * segs + (i + 1) % segs
            faces.append((a, b, b + segs, a + segs))
    if cap_top:
        faces.append(tuple(range((len(profile) - 1) * segs, len(profile) * segs)))
    if cap_bottom:
        faces.append(tuple(reversed(range(0, segs))))
    return pt.add(verts, faces, color)


def grid(pt, x0, x1, y0, y1, nx, ny, hfun, color):
    verts = []
    for j in range(ny + 1):
        for i in range(nx + 1):
            x = x0 + (x1 - x0) * i / nx
            y = y0 + (y1 - y0) * j / ny
            verts.append(Vector((x, y, hfun(x, y))))
    faces = []
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    return pt.add(verts, faces, color)


def tube(pt, path, radii, segs, color, cap=True):
    """Tube along a list of points with per-point radius."""
    verts = []
    for k, p in enumerate(path):
        d = (path[min(k + 1, len(path) - 1)] - path[max(k - 1, 0)]).normalized()
        up = Vector((0, 0, 1)) if abs(d.z) < 0.9 else Vector((1, 0, 0))
        a = d.cross(up).normalized()
        b = d.cross(a).normalized()
        for i in range(segs):
            t = math.tau * i / segs
            verts.append(p + (a * math.cos(t) + b * math.sin(t)) * radii[k])
    faces = []
    for k in range(len(path) - 1):
        for i in range(segs):
            q = k * segs + i
            r = k * segs + (i + 1) % segs
            faces.append((q, r, r + segs, q + segs))
    if cap:
        faces.append(tuple(range((len(path) - 1) * segs, len(path) * segs)))
    return pt.add(verts, faces, color)


# ------------------------------------------------------------------------------------------------ props
def palm(x, y, h, seed, lean=0.0, fronds=11, scale=1.0):
    """Date palm: leaf-base scaled trunk (rings of bumps), arching pinnate fronds with V-section, date clusters."""
    rnd = random.Random(seed)
    tr = part("trunk_palm")
    lf = part("leaf_palm")
    ang = rnd.uniform(0, math.tau)
    lean_dir = Vector((math.cos(ang), math.sin(ang), 0)) * lean
    path, radii = [], []
    n = 12
    for k in range(n + 1):
        t = k / n
        p = Vector((x, y, FZ)) + Vector((0, 0, h * t)) + lean_dir * (t * t) * h
        path.append(p)
        radii.append((0.28 - 0.08 * t) * scale * (1.0 + 0.12 * (k % 2)))   # alternate rings: the leaf-base scales
    tube(tr, path, radii, 7, shade(hexc("8a6a4c"), 0.12, FZ, 0.4))
    top = path[-1]
    # crown core
    lathe(tr, (top.x, top.y, top.z - 0.3), [(0.32 * scale, 0), (0.25 * scale, 0.45), (0.05, 0.7)], 7, hexc("6e5a3a"))
    for i in range(fronds):
        a = math.tau * i / fronds + rnd.uniform(-0.2, 0.2)
        rise = rnd.uniform(0.25, 0.9)
        L = rnd.uniform(2.4, 3.2) * scale
        d = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-d.y, d.x, 0))
        pts = []
        m = 7
        for k in range(m + 1):
            t = k / m
            pos = top + d * (L * t) + Vector((0, 0, L * (rise * t - 0.95 * t * t)))
            w = math.sin(math.pi * min(1.0, t * 1.15)) * 0.55 * scale
            fold = Vector((0, 0, -0.18 * w))                       # V-section: leaflets droop from the rib
            pts += [pos + side * w + fold, pos, pos - side * w + fold]
        faces = []
        for k in range(m):
            q = k * 3
            faces += [(q, q + 3, q + 4, q + 1), (q + 1, q + 4, q + 5, q + 2)]
        g = mix(hexc("4f7a3a"), hexc("7d9a4a"), rnd.random() * 0.6)
        lf.add(pts, faces, shade(g, 0.15, top.z - 2.5, 0.3, 0.1))
    # date clusters
    for i in range(3):
        a = rnd.uniform(0, math.tau)
        c = top + Vector((math.cos(a) * 0.4, math.sin(a) * 0.4, -0.5))
        lathe(part("clay_dates"), (c.x, c.y, c.z), [(0.05, 0.25), (0.22 * scale, 0.05), (0.18 * scale, -0.25), (0.02, -0.45)],
              6, hexc("c46a2c"), cap_top=False)


def papyrus(x, y, n, seed, h=3.2, base_z=FZ):
    """Papyrus clump (Cyperus papyrus): triangular stalks, each topped by a burst umbel of thin rays."""
    rnd = random.Random(seed)
    st = part("reed_papyrus")
    for k in range(n):
        a = rnd.uniform(0, math.tau)
        r = rnd.uniform(0.0, 0.6)
        bx, by = x + math.cos(a) * r, y + math.sin(a) * r
        hh = h * rnd.uniform(0.65, 1.1)
        lean = Vector((rnd.uniform(-0.35, 0.35), rnd.uniform(-0.35, 0.35), 0))
        top = Vector((bx, by, base_z + hh)) + lean
        bot = Vector((bx, by, base_z - 0.2))
        w = 0.05
        tri = [Vector((w, 0, 0)), Vector((-w * 0.5, w * 0.87, 0)), Vector((-w * 0.5, -w * 0.87, 0))]
        verts = [bot + v for v in tri] + [top + v * 0.5 for v in tri]
        stem_c = shade(hexc("5f8a3e"), 0.1, base_z, 0.45)
        st.add(verts, [(0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5)], stem_c)
        # umbel: a fan of rays drooping outward
        rays = 9
        verts = [top]
        faces = []
        for i in range(rays):
            b = math.tau * i / rays + rnd.uniform(-0.15, 0.15)
            L = rnd.uniform(0.55, 0.8)
            d = Vector((math.cos(b), math.sin(b), 0))
            tip = top + d * L + Vector((0, 0, rnd.uniform(-0.05, 0.25)))
            sd = Vector((-d.y, d.x, 0)) * 0.07
            verts += [top + d * 0.15 + sd + Vector((0, 0, 0.12)), tip, top + d * 0.15 - sd + Vector((0, 0, 0.12))]
            q = 1 + i * 3
            faces += [(0, q, q + 1), (0, q + 1, q + 2)]
        st.add(verts, faces, shade(hexc("8db04f"), 0.15))


def jar(x, y, s, seed, z=FZ):
    """Storage jar (zir): ovoid clay body with a rolled rim, set slightly into the ground."""
    rnd = random.Random(seed)
    c = mix(hexc("b8623c"), hexc("c98a5a"), rnd.random())
    prof = [(0.12 * s, -0.05), (0.32 * s, 0.25 * s), (0.42 * s, 0.6 * s), (0.36 * s, 0.95 * s), (0.18 * s, 1.15 * s),
            (0.2 * s, 1.22 * s), (0.16 * s, 1.24 * s)]
    lathe(part("clay_jar"), (x, y, z), prof, 10, shade(c, 0.1, z, 0.45), rz=rnd.uniform(0, 1))


def boat(x, y, z, L, rz, seed):
    """Papyrus skiff after the Meketre models (Met 20.3.4): green bundled hull, vertical prow, backward-curving
    stern, two steering oars, a mast with a tall cream sail."""
    hull = part("reed_boat")
    R = Matrix.Rotation(rz, 3, "Z")
    o = Vector((x, y, z))
    n = 14
    verts = []
    sections = 7
    for k in range(n + 1):
        t = k / n
        u = t * 2 - 1
        xx = u * L * 0.5
        w = 0.42 * (1 - u * u) ** 0.6 + 0.02
        lift = 0.0
        if u > 0.55:
            lift = ((u - 0.55) / 0.45) ** 2 * 1.7          # prow: rises steeply
        if u < -0.6:
            lift = ((-u - 0.6) / 0.4) ** 2 * 1.2           # stern: curls up
        for i in range(sections):
            a = math.pi * i / (sections - 1)
            yy = math.cos(a) * w
            zz = -math.sin(a) * w * 0.55 + lift
            verts.append(o + R @ Vector((xx, yy, zz)))
    faces = []
    for k in range(n):
        for i in range(sections - 1):
            q = k * sections + i
            faces.append((q, q + sections, q + sections + 1, q + 1))
    # deck
    top = [k * sections for k in range(n + 1)] + [k * sections + sections - 1 for k in range(n, -1, -1)]
    hull.add(verts, faces, shade(hexc("5d8a52"), 0.18, z - 0.4, 0.3))
    deck = part("wood_boat")
    dv = [o + R @ Vector((-L * 0.32, -0.32, 0.03)), o + R @ Vector((L * 0.32, -0.32, 0.03)),
          o + R @ Vector((L * 0.32, 0.32, 0.03)), o + R @ Vector((-L * 0.32, 0.32, 0.03))]
    deck.add(dv, [(0, 1, 2, 3)], hexc("a8794a"))
    # mast and sail
    mast_b = o + R @ Vector((L * 0.08, 0, 0))
    mast_t = mast_b + Vector((0, 0, L * 0.75))
    tube(deck, [mast_b, mast_t], [0.06, 0.04], 5, hexc("7a5a3a"))
    sail = part("cloth_sail")
    yard_h = L * 0.72
    boom_h = L * 0.12
    sv = [o + R @ Vector((L * 0.08, -0.03, boom_h)) + R @ Vector((0, -0.0, 0)) + R @ Vector((0, 0, 0)),
          o + R @ Vector((L * 0.08, 0.0, boom_h)), o + R @ Vector((L * 0.08, 0, yard_h)), o + R @ Vector((L * 0.08, 0, yard_h))]
    w = L * 0.36
    sv = [o + R @ Vector((L * 0.08 - 0.05, -w, boom_h)), o + R @ Vector((L * 0.08 + 0.12, w, boom_h)),
          o + R @ Vector((L * 0.08, w * 0.85, yard_h)), o + R @ Vector((L * 0.08 - 0.08, -w * 0.85, yard_h))]
    sail.add(sv, [(0, 1, 2, 3), (3, 2, 1, 0)], shade(hexc("efe2c4"), 0.05))
    for side in (-1, 1):
        a = o + R @ Vector((-L * 0.42, side * 0.28, 0.7))
        b = o + R @ Vector((-L * 0.58, side * 0.45, -0.35))
        tube(deck, [a, b], [0.04, 0.05], 4, hexc("6e4e30"))


def house(x, y, w, d, h, face, seed):
    """Deir el-Medina row house: mud-brick walls whitewashed up to the lintel, flat palm-rib roof with a low parapet,
    a painted door frame on the street side, high slit windows, a roof stair on one side."""
    rnd = random.Random(seed)
    mud = part("mud_house")
    pl = part("plaster_house")
    pa = part("paint_house")
    wall = mix(hexc("b98b5e"), hexc("a8774e"), rnd.random())
    lime = mix(hexc("e2d2b4"), hexc("d6c29e"), rnd.random())
    split = h * rnd.uniform(0.3, 0.45)
    box(pl, (x, y, FZ), (w, d, split), brick(lime, 0.0))
    box(mud, (x, y, FZ + split), (w, d, h - split), brick(wall, 0.9))
    # parapet
    t = 0.18
    for dx, dy, sx, sy in ((0, -d / 2 + t / 2, w, t), (0, d / 2 - t / 2, w, t), (-w / 2 + t / 2, 0, t, d), (w / 2 - t / 2, 0, t, d)):
        box(mud, (x + dx, y + dy, FZ + h), (sx, sy, 0.35), shade(wall, 0.1, None, 0, 0.1))
    # roof awning of palm ribs on some houses
    if rnd.random() < 0.55:
        # a roof shelter of palm ribs on two posts at the back of the roof, and storage jars beside it
        sx = x + rnd.uniform(-w * 0.2, w * 0.2)
        sy = y + d * 0.25
        rf = part("wood_roof")
        z0 = FZ + h + 0.35
        rf.add([Vector((sx - w * 0.25, sy - d * 0.18, z0 + 1.0)), Vector((sx + w * 0.25, sy - d * 0.18, z0 + 1.0)),
                Vector((sx + w * 0.25, sy + d * 0.2, z0 + 1.25)), Vector((sx - w * 0.25, sy + d * 0.2, z0 + 1.25))],
               [(0, 1, 2, 3), (3, 2, 1, 0)], shade(hexc("9a7a4a"), 0.12))
        for k in (-1, 1):
            box(rf, (sx + k * w * 0.22, sy - d * 0.16, z0), (0.1, 0.1, 1.0), hexc("6a4a2a"))
        for k in range(rnd.randint(1, 3)):
            jar(sx + rnd.uniform(-w * 0.3, w * 0.3), sy + rnd.uniform(-0.2, 0.6), rnd.uniform(0.45, 0.6), seed + k, z=z0)
    if face == 0:
        _house_front(x, y, w, d, h, rnd)
        return
    # door on the street face (face = +1: door on +x side; -1: on -x side)
    fx = x + face * (w / 2 + 0.01)
    door_w, door_h = 0.8, 1.7
    dy = y + rnd.uniform(-d * 0.2, d * 0.2)
    pa.add([Vector((fx, dy - door_w / 2 - 0.12, FZ)), Vector((fx, dy + door_w / 2 + 0.12, FZ)),
            Vector((fx, dy + door_w / 2 + 0.12, FZ + door_h + 0.2)), Vector((fx, dy - door_w / 2 - 0.12, FZ + door_h + 0.2))],
           [(0, 1, 2, 3) if face > 0 else (3, 2, 1, 0)], hexc("b8442e"))
    fx2 = fx + face * 0.01
    pa.add([Vector((fx2, dy - door_w / 2, FZ)), Vector((fx2, dy + door_w / 2, FZ)),
            Vector((fx2, dy + door_w / 2, FZ + door_h)), Vector((fx2, dy - door_w / 2, FZ + door_h))],
           [(0, 1, 2, 3) if face > 0 else (3, 2, 1, 0)], hexc("2a1a14"))
    # high slit windows
    for k in range(2):
        wy = y + (k - 0.5) * d * 0.55
        pa.add([Vector((fx2, wy - 0.25, FZ + h - 0.75)), Vector((fx2, wy + 0.25, FZ + h - 0.75)),
                Vector((fx2, wy + 0.25, FZ + h - 0.5)), Vector((fx2, wy - 0.25, FZ + h - 0.5))],
               [(0, 1, 2, 3) if face > 0 else (3, 2, 1, 0)], hexc("3a261c"))
    # roof stair against the back wall
    if rnd.random() < 0.6:
        steps = 6
        for k in range(steps):
            box(mud, (x - face * (w / 2 + 0.35), y + d / 2 - 0.6 - k * 0.4, FZ), (0.7, 0.4, (k + 1) * h / steps), shade(wall, 0.1, FZ, 0.3))


def _house_front(x, y, w, d, h, rnd):
    """Door, lintel and slit windows on the -y face (the face toward the camera)."""
    pa = part("paint_house")
    fy = y - d / 2 - 0.01
    dx = x + rnd.uniform(-w * 0.2, w * 0.2)
    dw, dh = 0.85, 1.75

    def quad(x0, x1, z0, z1, col, off=0.0):
        yy = fy - off
        pa.add([Vector((x0, yy, z0)), Vector((x1, yy, z0)), Vector((x1, yy, z1)), Vector((x0, yy, z1))], [(0, 1, 2, 3)], col)
    quad(dx - dw / 2 - 0.14, dx + dw / 2 + 0.14, FZ, FZ + dh + 0.22, hexc("b8442e"))        # painted frame
    quad(dx - dw / 2, dx + dw / 2, FZ, FZ + dh, hexc("2a1a14"), 0.01)                       # doorway
    quad(dx - dw / 2 - 0.25, dx + dw / 2 + 0.25, FZ + dh + 0.22, FZ + dh + 0.42, hexc("e8c66a"), 0.01)   # yellow lintel
    for k in (-1, 1):
        wx = x + k * w * 0.3
        if abs(wx - dx) > 0.9:
            quad(wx - 0.28, wx + 0.28, FZ + h - 0.8, FZ + h - 0.52, hexc("3a261c"), 0.01)


def pyramid(cx, cy, half, height, core_frac=0.66, courses=18, rz=0.0, seed=0):
    """Khafre-type pyramid: stepped core courses on the lower part (casing robbed), smooth Tura limestone casing on
    the top third, a pink granite first course."""
    rnd = random.Random(seed)
    core = part("limestone_core")
    cas = part("limestone_casing")
    gr = part("granite_base")
    R = Matrix.Rotation(rz, 3, "Z")
    slope = height / half
    zc = FZ + height * core_frac
    # granite base course
    box(gr, (cx, cy, FZ), (half * 2 + 0.6, half * 2 + 0.6, height / courses * 0.8), shade(hexc("a8665a"), 0.08), rz=rz,
        taper=0.02)
    # stepped core
    for k in range(courses):
        z0 = FZ + height / courses * 0.8 + (zc - FZ) * k / courses
        hz = (zc - FZ) / courses
        hw = (height - (z0 - FZ)) / slope
        c = mix(hexc("cfa774"), hexc("b88f5e"), rnd.random() * 0.6)
        box(core, (cx, cy, z0), (hw * 2, hw * 2, hz * 0.98), facelit(c, 0.07), rz=rz)
    # smooth casing top
    hw = (height - (zc - FZ)) / slope
    pts = [Vector((cx, cy, 0)) + R @ Vector((sx * hw, sy * hw, zc)) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    pts.append(Vector((cx, cy, FZ + height)))
    cas.add(pts, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)], facelit(hexc("efdcb8"), 0.03))


def obelisk(x, y, h, seed=0):
    """Granite obelisk on a plinth with a gilded pyramidion."""
    gr = part("granite_obelisk")
    w0 = h * 0.085
    box(part("stone_plinth"), (x, y, FZ), (w0 * 2.4, w0 * 2.4, h * 0.06), shade(hexc("b89a76"), 0.06, FZ, 0.3))
    z0 = FZ + h * 0.06
    box(gr, (x, y, z0), (w0 * 2, w0 * 2, h * 0.9), shade(hexc("b86f62"), 0.06), taper=0.32)
    tw = w0 * 2 * 0.68
    zt = z0 + h * 0.9
    pts = [Vector((x - tw / 2, y - tw / 2, zt)), Vector((x + tw / 2, y - tw / 2, zt)), Vector((x + tw / 2, y + tw / 2, zt)),
           Vector((x - tw / 2, y + tw / 2, zt)), Vector((x, y, zt + tw * 0.8))]
    part("gold_pyramidion").add(pts, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], hexc("e8b84a"))


def ram_sphinx(x, y, face, s=1.0, seed=0):
    """Criosphinx of the Karnak dromos: pedestal, crouching lion body, ram head with curled horns, a royal figure
    between the forepaws. Stylised for distance."""
    st = part("stone_sphinx")
    c = shade(hexc("c9a57a"), 0.08, FZ, 0.35)
    R = Matrix.Rotation(face, 3, "Z")
    o = Vector((x, y, FZ))

    def P(v):
        return o + R @ (Vector(v) * s)

    def bx(cc, ss, taper=0.0):
        cc = P(cc)
        box(st, (cc.x, cc.y, cc.z), tuple(v * s for v in ss), c, rz=face, taper=taper)

    bx((0, 0, 0), (1.3, 3.4, 0.7))                      # pedestal
    bx((0, 0.2, 0.7), (1.0, 2.4, 0.08))                 # plinth lip
    bx((0, 0.45, 0.78), (0.85, 1.9, 0.6), 0.15)         # haunches and body
    bx((0, 0.95, 0.78), (0.8, 0.7, 0.75), 0.2)          # rump
    bx((0.3, -0.75, 0.78), (0.22, 1.0, 0.22))           # forepaws
    bx((-0.3, -0.75, 0.78), (0.22, 1.0, 0.22))
    bx((0, -0.35, 0.78), (0.75, 0.6, 1.0), 0.18)        # chest
    head = P((0, -0.55, 1.95))
    lathe(st, (head.x, head.y, head.z - 0.25 * s), [(0.2 * s, 0), (0.28 * s, 0.25 * s), (0.22 * s, 0.5 * s), (0.05, 0.62 * s)],
          6, c, rz=face)
    snout = P((0, -0.85, 1.85))
    box(st, (snout.x, snout.y, snout.z), (0.22 * s, 0.4 * s, 0.25 * s), c, rz=face, taper=0.3)
    for side in (-1, 1):                                 # curled horns: a spiral tube each side
        path, radii = [], []
        for k in range(9):
            t = k / 8
            a = t * math.pi * 1.6
            path.append(P((side * (0.22 + 0.18 * math.sin(a)), -0.55 + 0.18 * math.cos(a) - 0.05, 2.1 - 0.25 * t)))
            radii.append(0.07 * s * (1 - 0.6 * t))
        tube(st, path, radii, 5, c)
    king = P((0, -1.05, 0.78))                           # the king's figure between the paws
    box(part("paint_king"), (king.x, king.y, king.z), (0.25 * s, 0.2 * s, 0.75 * s), shade(hexc("c08a5a"), 0.05), rz=face,
        taper=0.2)


def pylon(cx, cy, tower_w, depth, height, gap):
    """Temple pylon: two battered towers with torus rolls and a cavetto cornice, a gateway with lintel between them,
    flagpole niches with tall cedar poles and red pennants. Relief bands painted on the faces."""
    sto = part("stone_pylon")
    cor = part("paint_pylon")
    for side in (-1, 1):
        x = cx + side * (gap / 2 + tower_w / 2)
        box(sto, (x, cy, FZ), (tower_w, depth, height), shade(hexc("d1ad7d"), 0.06, FZ, 0.25, 0.0), taper=0.12)
        top_w = tower_w * 0.88
        # cornice: cavetto flare + fillet
        box(sto, (x, cy, FZ + height), (top_w + 0.6, depth * 0.88 + 0.6, 0.6), shade(hexc("dcbb8c"), 0.05), taper=-0.12)
        box(cor, (x, cy, FZ + height - 0.35), (top_w + 0.15, depth * 0.88 + 0.15, 0.3), hexc("3d6e7a"))
        # painted relief band (the king smiting) as two coloured panels on the front face
        for k, col in enumerate(("b8442e", "3d6e7a")):
            zz = FZ + height * (0.35 + 0.22 * k)
            hw = tower_w * (1 - 0.12 * (zz - FZ) / height) * 0.36
            y_face = cy - depth / 2 * (1 - 0.12 * (zz - FZ) / height) - 0.02
            cor.add([Vector((x - hw, y_face, zz)), Vector((x + hw, y_face, zz)), Vector((x + hw, y_face, zz + height * 0.14)),
                     Vector((x - hw, y_face, zz + height * 0.14))], [(0, 1, 2, 3)], shade(hexc(col), 0.1))
        # flagpoles in niches
        for k in (-1, 1):
            px = x + k * tower_w * 0.22
            py = cy - depth / 2 - 0.3
            tube(part("wood_pole"), [Vector((px, py, FZ)), Vector((px, py, FZ + height * 1.35))], [0.14, 0.08], 6, hexc("8a6a46"))
            pen = part("cloth_pennant")
            zt = FZ + height * 1.32
            pen.add([Vector((px, py, zt)), Vector((px + 1.6 * side, py - 0.1, zt - 0.35)), Vector((px, py, zt - 0.9))],
                    [(0, 1, 2), (2, 1, 0)], hexc("c0392b"))
    # gateway
    box(sto, (cx, cy, FZ), (gap + 0.4, depth * 0.6, height * 0.62), shade(hexc("c9a272"), 0.06, FZ, 0.25))
    box(part("paint_gate"), (cx, cy - depth * 0.3 - 0.02, FZ), (gap * 0.6, 0.05, height * 0.48), hexc("2a1a14"))
    box(sto, (cx, cy, FZ + height * 0.62), (gap + 1.2, depth * 0.66, 0.6), shade(hexc("dcbb8c"), 0.05), taper=-0.08)


# ------------------------------------------------------------------------------------------------ grounds
def dunes(pt, x0, x1, y0, y1, nx, ny, base, amp, color, seed=0, flat_near=0.0):
    rnd = random.Random(seed)
    ph = [rnd.uniform(0, 6.28) for _ in range(6)]

    def h(x, y):
        d = max(0.0, min(1.0, (y - y0 - flat_near) / max(1.0, (y1 - y0) * 0.35)))
        v = (math.sin(x * 0.11 + ph[0] + y * 0.03) * 0.6 + math.sin(x * 0.27 - y * 0.08 + ph[1]) * 0.3
             + math.sin(y * 0.15 + ph[2]) * 0.4 + math.sin((x + y) * 0.05 + ph[3]) * 0.8)
        return base + amp * d * (v * 0.5 + 0.6)
    return grid(pt, x0, x1, y0, y1, nx, ny, h, color)


def hills(pt, cx, cy, width, height, base_col, seed):
    """A ridge of desert hills: a crest line of summed sines over a band, terraced faces (limestone strata) lit from
    the left. Built as a strip of quads from the crest down to the floor, two rows deep for some relief."""
    rnd = random.Random(seed)
    ph = [rnd.uniform(0, 6.28) for _ in range(4)]
    n = 60
    verts, faces = [], []
    for i in range(n + 1):
        u = i / n
        x = cx - width / 2 + width * u
        crest = height * (0.55 + 0.25 * math.sin(u * 7.0 + ph[0]) + 0.15 * math.sin(u * 17.0 + ph[1]) + 0.08 * math.sin(u * 41.0 + ph[2]))
        crest *= 0.6 + 0.4 * math.sin(math.pi * u)
        for j, (dz, dy) in enumerate(((crest, 0.0), (crest * 0.55, -10.0), (0.0, -18.0))):
            verts.append(Vector((x, cy + dy + 6.0 * math.sin(u * 5.0 + ph[3]), FZ + dz)))
    for i in range(n):
        for j in range(2):
            a = i * 3 + j
            faces.append((a + 1, a + 4, a + 3, a))
    L = Vector((-0.6, -0.5, 0.6)).normalized()

    def col(p, nrm):
        k = 0.66 + 0.45 * max(0.0, nrm.dot(L))
        k *= 1.0 - 0.07 * (0.5 + 0.5 * math.sin(p.z * 1.4))        # strata
        return tuple(min(1.0, c * k) for c in base_col)
    pt.add(verts, faces, col)


def flagstones(pt, x0, x1, y0, y1, size, base_col, joint_col, seed=0, z=FZ):
    """Paving of slabs with dark joints: every slab is a slightly bevelled quad at a random tiny height."""
    rnd = random.Random(seed)
    y = y0
    row = 0
    while y < y1:
        sy = size * (1.0 + 0.25 * (y - y0) / max(1.0, y1 - y0) * 3)     # slabs grow with distance (fewer triangles)
        x = x0 + (row % 2) * sy * 0.5 - sy
        while x < x1:
            sx = sy * rnd.uniform(0.8, 1.4)
            dz = rnd.uniform(-0.03, 0.03)
            c = mix(base_col, hexc("ffffff"), rnd.uniform(-0.05, 0.08)) if rnd.random() < 0.5 else mix(base_col, joint_col, rnd.uniform(0, 0.15))
            g = 0.05
            pt.add([Vector((x + g, y + g, z + dz)), Vector((x + sx - g, y + g, z + dz)), Vector((x + sx - g, y + sy - g, z + dz)),
                    Vector((x + g, y + sy - g, z + dz))], [(0, 1, 2, 3)], shade(c, 0.05))
            x += sx
        y += sy
        row += 1
    # the joints: one dark plane just under the slabs
    pt.add([Vector((x0, y0, z - 0.05)), Vector((x1, y0, z - 0.05)), Vector((x1, y1, z - 0.05)), Vector((x0, y1, z - 0.05))],
           [(0, 1, 2, 3)], joint_col)


# ------------------------------------------------------------------------------------------------ maps
def map_nilo():
    """The board stands on a limestone landing stage at the river's edge: steps down into the Nile in front,
    papyrus clumps in the shallows by the pillars, lotus pads, a papyrus skiff sailing behind the board."""
    w = part("water_nile")
    w.add([Vector((-14, -9, FZ - 0.25)), Vector((20, -9, FZ - 0.25)), Vector((20, 140, FZ - 0.25)), Vector((-14, 140, FZ - 0.25))],
          [(0, 1, 2, 3)], hexc("2f6f78"))
    q = part("limestone_quay")
    lime = shade(hexc("dcc29a"), 0.07, FZ - 1.2, 0.35)
    box(q, (3, 1.5, FZ - 1.6), (11.5, 7.0, 1.6), lime)                 # platform under the board
    for k in range(3):                                                  # steps down to the water
        box(q, (3, -2.25 - k * 0.45, FZ - 1.6), (10.5 - k * 0.6, 0.45, 1.6 - (k + 1) * 0.45), lime)
    for k, x in enumerate((-2.6, 8.6)):                                 # mooring posts
        tube(part("wood_post"), [Vector((x, -2.0, FZ - 0.6)), Vector((x, -2.0, FZ + 0.9))], [0.16, 0.14], 6, hexc("7a5a3a"))
    # papyrus beds on the banks behind the board (seen above the stack) and low shoots at the gap's edges in front
    papyrus(-2.5, 9.0, 18, 13, 3.2, FZ - 0.3)
    papyrus(8.5, 11.0, 18, 14, 3.4, FZ - 0.3)
    papyrus(-4.0, 22.0, 14, 15, 3.4, FZ - 0.3)
    papyrus(10.5, 26.0, 14, 16, 3.6, FZ - 0.3)
    papyrus(0.7, -4.6, 6, 11, 1.1, FZ - 0.3)
    papyrus(5.3, -4.4, 6, 12, 1.2, FZ - 0.3)
    rnd = random.Random(5)
    for i in range(10):                                                # lotus pads and a few blue lotus flowers
        x = rnd.uniform(0.6, 5.4)
        y = rnd.uniform(-5.2, -3.6)
        lathe(part("leaf_lotus"), (x, y, FZ - 0.22), [(0.45, 0), (0.42, 0.02)], 9, shade(hexc("4f7f3e"), 0.12), cap_top=True)
        if i % 3 == 0:
            lathe(part("paint_lotus"), (x + 0.1, y, FZ - 0.2), [(0.05, 0), (0.18, 0.18), (0.04, 0.32)], 6, hexc("6f8fd8"))
    boat(6.8, 30.0, FZ - 0.2, 5.5, math.radians(12), 3)       # visible right of the stack (pillars hide |x-3| > ~6.5 here)
    boat(-0.5, 72.0, FZ - 0.2, 6.0, math.radians(-8), 4)


def map_piramide():
    """The board stands on the limestone pavement of a pyramid court: Khafre's pyramid fills the back, two queens'
    pyramids beside it, robbed casing blocks scattered on the paving, dunes around the plateau."""
    flagstones(part("limestone_floor"), -16, 22, -9, 70, 1.6, hexc("d9c09a"), hexc("8a7458"), 1)
    dunes(part("sand_dunes"), -90, 96, 60, 260, 46, 30, FZ - 0.3, 6.0, shade(hexc("e2b57e"), 0.08), 2, 25)
    pyramid(3.0, 170.0, 19.0, 26.0, seed=1)
    pyramid(-22.0, 135.0, 5.5, 7.5, courses=8, seed=2)
    pyramid(-11.0, 128.0, 4.5, 6.0, courses=7, seed=3)
    rnd = random.Random(7)
    for i in range(14):                                                 # robbed casing blocks
        x = rnd.choice([rnd.uniform(-8, -1.5), rnd.uniform(7.5, 14)])
        y = rnd.uniform(-6, 40)
        s = rnd.uniform(0.8, 1.6)
        box(part("limestone_block"), (x, y, FZ), (s * 1.3, s, s * 0.8), shade(hexc("e6d2ae"), 0.06, FZ, 0.35), rz=rnd.uniform(-0.4, 0.4),
            taper=0.06)
    obelisk(-4.5, 22.0, 9.0)
    obelisk(10.5, 22.0, 9.0)


def map_vila():
    """Deir el-Medina: the board stands at the head of the village street on packed earth; whitewashed mud-brick row
    houses line the street behind it, jars by the doors, palms, the Theban hills closing the valley."""
    dunes(part("earth_floor"), -18, 24, -9, 90, 34, 40, FZ, 0.25, shade(hexc("b88f62"), 0.1), 3, 0)
    rnd = random.Random(9)
    for row, (yy, x0, x1) in enumerate(((9.0, -12.0, 18.0), (17.0, -14.0, 20.0), (27.0, -18.0, 24.0), (40.0, -22.0, 28.0),
                                        (55.0, -26.0, 32.0))):
        x = x0 + rnd.uniform(0, 2.0)
        while x < x1:
            w = rnd.uniform(3.6, 5.2)
            if abs(x + w / 2 - 3.0) < 1.6 + row * 0.2:   # leave the street open down the middle
                x += 3.4 + row * 0.4
                continue
            house(x + w / 2, yy + rnd.uniform(-0.8, 0.8), w - 0.1, rnd.uniform(4.5, 6.0), rnd.uniform(3.0, 4.6), 0, int(yy * 100 + x))
            x += w
    # enclosure wall across the far end
    box(part("mud_wall"), (3.0, 74.0, FZ), (30.0, 1.0, 3.2), shade(hexc("b5835a"), 0.1, FZ, 0.3))
    # Theban hills: a ridge of tan limestone
    hills(part("sand_hills"), 3.0, 150.0, 220.0, 22.0, hexc("c49565"), 4)
    for x, yy, s in ((-2.2, -4.5, 1.0), (-1.4, -5.6, 0.8), (8.3, -4.8, 1.1), (7.6, -6.0, 0.75), (-3.0, 10.0, 0.9), (8.8, 12.0, 1.0)):
        jar(x, yy, s, int(x * 7 + yy))
    for i, (px, py, ph) in enumerate(((-6.5, 2.0, 7.0), (13.0, 5.0, 7.8), (-1.5, 14.0, 8.0), (8.0, 23.0, 8.6), (-9.0, 33.0, 9.0),
                                      (15.0, 36.0, 8.4), (2.5, 47.0, 9.5), (-14.0, 50.0, 9.0), (20.0, 52.0, 9.2))):
        palm(px, py, ph, i + 1, 0.1)


def map_templo():
    """Karnak: the board stands on the sandstone flags of the dromos; ram-headed sphinxes line the avenue behind it,
    two obelisks before the first pylon, whose flagpoles and pennants rise against the sky."""
    flagstones(part("stone_floor"), -16, 22, -9, 100, 1.4, hexc("cfae84"), hexc("7d6448"), 5)
    dunes(part("sand_dunes"), -90, 96, 95, 240, 40, 24, FZ - 0.2, 3.0, shade(hexc("e2b57e"), 0.08), 6, 5)
    y = 6.0
    while y < 60:
        ram_sphinx(-1.6, y, 0.0, 1.0, int(y))
        ram_sphinx(7.6, y, 0.0, 1.0, int(y) + 1)
        y += 5.0
    obelisk(-3.5, 64.0, 15.0)
    obelisk(9.5, 64.0, 15.0)
    pylon(3.0, 78.0, 15.0, 8.0, 19.0, 5.0)
    palm(-12.0, 50.0, 8.5, 7, 0.08)
    palm(19.0, 55.0, 9.0, 8, 0.1)


def map_oasis():
    """Siwa: the board stands on the stone rim of a spring pool (Cleopatra's Bath type) in a palm grove; dates on the
    palms, jars at the rim, dunes and the mud-brick town on its hill beyond the grove."""
    dunes(part("sand_floor"), -18, 24, -9, 90, 34, 40, FZ, 0.6, shade(hexc("d8b07c"), 0.08), 8, 40)
    # the pool behind the board, ringed with stone
    w = part("water_pool")
    lathe(w, (3.0, 18.0, FZ + 0.55), [(0.0, 0), (9.0, 0)], 28, hexc("3c8a86"), sx=1.0, sy=0.7, cap_top=False)
    lathe(part("stone_rim"), (3.0, 18.0, FZ - 0.2), [(9.0, 0), (9.0, 1.0), (9.9, 1.0), (10.3, 0)], 28, shade(hexc("cdb48e"), 0.08),
          sy=0.7, cap_top=False)
    # stone platform under the board
    box(part("stone_rim"), (3.0, 1.0, FZ - 0.6), (11.0, 6.0, 0.6), shade(hexc("cdb48e"), 0.08, FZ - 0.6, 0.3))
    rnd = random.Random(21)
    spots = [(-6, 4), (12.5, 3), (-9, 14), (15, 15), (-6.5, 27), (13, 28), (-2, 36), (8, 37), (-12, 44), (18, 46),
             (3, 48), (-7, 58), (14, 60), (24, 30), (-17, 30)]
    for i, (x, y) in enumerate(spots):
        palm(x + rnd.uniform(-1, 1), y + rnd.uniform(-1, 1), rnd.uniform(6.5, 9.5), 30 + i, rnd.uniform(0.04, 0.15))
    for x, y, s in ((-2.0, -4.6, 0.9), (8.0, -4.4, 1.0), (7.2, -5.6, 0.7)):
        jar(x, y, s, int(x * 13 + y))
    dunes(part("sand_dunes"), -110, 116, 80, 240, 40, 24, FZ, 10.0, shade(hexc("e6b47a"), 0.08), 9, 10)
    # Shali: the old mud-brick town piled on its hill
    rnd = random.Random(33)
    for i in range(26):
        x = rnd.uniform(-30, -6)
        y = rnd.uniform(118, 130)
        hgt = rnd.uniform(3, 11) * (1 - abs(x + 18) / 16)
        box(part("mud_town"), (x, y, FZ + 2), (rnd.uniform(2, 4.5), rnd.uniform(2, 4), max(1.5, hgt)),
            shade(hexc("a8805a"), 0.1, FZ + 2, 0.3), taper=0.08)


MAPS = {"nilo": map_nilo, "piramide": map_piramide, "vila": map_vila, "templo": map_templo, "oasis": map_oasis}


# ------------------------------------------------------------------------------------------------ build / export
def clear_scene():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)


def build(name):
    clear_scene()
    PARTS.clear()
    MAPS[name]()
    report = []
    coll = bpy.context.scene.collection
    for pname, pt in PARTS.items():
        bm = pt.bm
        tris = pt.tris()
        # split oversize buckets into chunks along x so every object stays under the cap
        chunks = 1 if tris <= MAX_TRIS else math.ceil(tris / (MAX_TRIS * 0.9))
        if chunks == 1:
            me = bpy.data.meshes.new(pname)
            bm.to_mesh(me)
            ob = bpy.data.objects.new(pname, me)
            coll.objects.link(ob)
            report.append((pname, tris))
        else:
            faces = sorted(bm.faces, key=lambda f: f.calc_center_median().x)
            per = math.ceil(len(faces) / chunks)
            for c in range(chunks):
                sub = bmesh.new()
                col = sub.loops.layers.float_color.new("Col")
                src_col = bm.loops.layers.float_color["Col"]
                vmap = {}
                for f in faces[c * per:(c + 1) * per]:
                    vs = []
                    for v in f.verts:
                        if v not in vmap:
                            vmap[v] = sub.verts.new(v.co)
                        vs.append(vmap[v])
                    nf = sub.faces.new(vs)
                    for l_new, l_old in zip(nf.loops, f.loops):
                        l_new[col] = l_old[src_col]
                nm = "%s_%d" % (pname, c)
                me = bpy.data.meshes.new(nm)
                sub.to_mesh(me)
                sub.free()
                ob = bpy.data.objects.new(nm, me)
                coll.objects.link(ob)
                report.append((nm, sum(len(p.vertices) - 2 for p in me.polygons)))
    for ob in coll.objects:
        if ob.type == "MESH":
            for p in ob.data.polygons:
                p.use_smooth = False
            ob.data.color_attributes.active_color_name = "Col"
    print(name, "objects", len(report), "max tris", max(t for _, t in report), "total", sum(t for _, t in report))
    return report


def export(name):
    os.makedirs(OUT, exist_ok=True)
    path = os.path.join(OUT, name + ".glb")
    kw = dict(filepath=path, export_format="GLB", use_selection=False, export_materials="NONE", export_yup=True,
              export_apply=True)
    try:
        bpy.ops.export_scene.gltf(**kw, export_vertex_color="ACTIVE")
    except TypeError:
        bpy.ops.export_scene.gltf(**kw, export_colors=True)
    return path


def preview_setup():
    """Game camera + sky backdrop + a sun like the game's, Eevee, 720 x 1280."""
    sc = bpy.context.scene
    cam = bpy.data.objects.get("GameCam")
    if cam is None:
        cd = bpy.data.cameras.new("GameCam")
        cam = bpy.data.objects.new("GameCam", cd)
        sc.collection.objects.link(cam)
    cam.location = (3.0, -30.4, -1.6)
    cam.rotation_euler = (math.radians(90), 0, 0)
    cam.data.sensor_fit = "HORIZONTAL"
    cam.data.sensor_width = 36
    cam.data.lens = 120.0
    cam.data.shift_y = -3.775 / 16.0
    cam.data.clip_end = 1000
    sc.camera = cam
    sc.render.resolution_x = 720
    sc.render.resolution_y = 1280
    sun = bpy.data.objects.get("GameSun")
    if sun is None:
        ld = bpy.data.lights.new("GameSun", "SUN")
        sun = bpy.data.objects.new("GameSun", ld)
        sc.collection.objects.link(sun)
    sun.data.energy = 2.2
    sc.view_settings.view_transform = "Standard"
    sun.data.color = (1.0, 0.8, 0.6)
    sun.rotation_euler = (math.radians(58), 0, math.radians(-30))
    w = sc.world or bpy.data.worlds.new("W")
    sc.world = w
    w.use_nodes = True
    nt = w.node_tree
    bg = next(n for n in nt.nodes if n.type == "BACKGROUND")
    bg.inputs[0].default_value = (0.52, 0.47, 0.69, 1)
    bg.inputs[1].default_value = 0.45
    # vertex-colour material for preview only (the GLB exports no materials)
    mat = bpy.data.materials.get("PreviewVCol") or bpy.data.materials.new("PreviewVCol")
    mat.use_nodes = True
    n = mat.node_tree.nodes
    bsdf = next(x for x in n if x.type == "BSDF_PRINCIPLED")
    vc = next((x for x in n if x.type == "VERTEX_COLOR"), None) or n.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    mat.node_tree.links.new(vc.outputs[0], bsdf.inputs[0])
    bsdf.inputs["Roughness"].default_value = 0.9
    for ob in sc.collection.objects:
        if ob.type == "MESH":
            ob.data.materials.clear()
            ob.data.materials.append(mat)
    # the sky image as the camera background is not rendered; put it on a far plane instead
    sky = bpy.data.objects.get("SkyCard")
    if sky is None:
        img = bpy.data.images.load(os.path.join(OUT, "sky_clean.webp"), check_existing=True)
        sm = bpy.data.materials.new("SkyMat")
        sm.use_nodes = True
        nn = sm.node_tree.nodes
        for x in list(nn):
            nn.remove(x)
        out = nn.new("ShaderNodeOutputMaterial")
        em = nn.new("ShaderNodeEmission")
        tx = nn.new("ShaderNodeTexImage")
        tx.image = img
        sm.node_tree.links.new(tx.outputs[0], em.inputs[0])
        sm.node_tree.links.new(em.outputs[0], out.inputs[0])
        me = bpy.data.meshes.new("SkyCard")
        D = 900.0
        k = (D + 30.0) / 30.0                       # board plane is 30 from the camera
        half_w = 4.5 * k
        cyc = -1.6 - 3.775 * k                      # the view's centre line drops 3.775 per 30 (frustum offset)
        half_w *= 1.12                              # a margin: the preview must never show past the card
        top = cyc + 8.0 * k * 1.12
        bot = cyc - 8.0 * k * 1.12
        me.from_pydata([(3 - half_w, D, bot), (3 + half_w, D, bot), (3 + half_w, D, top), (3 - half_w, D, top)], [], [(0, 1, 2, 3)])
        uv = me.uv_layers.new()
        for i, l in enumerate(me.loops):
            uv.data[i].uv = [(0, 0), (1, 0), (1, 1), (0, 1)][l.vertex_index]
        sky = bpy.data.objects.new("SkyCard", me)
        sky.data.materials.append(sm)
        sc.collection.objects.link(sky)


def preview_props():
    """The game's rock walls and a stand-in for a half-height stack, so the map is judged around the real board."""
    names = {o.name for o in bpy.data.objects}
    if "rock_left" not in names:
        bpy.ops.import_scene.gltf(filepath=os.path.join(ROOT, "assets", "art", "well", "well.glb"))
        for o in list(bpy.data.objects):
            if o.name.startswith(("back", "far", "shadow", "Grid", "strata")):
                bpy.data.objects.remove(o, do_unlink=True)
    if "BoardProxy" not in names:
        me = bpy.data.meshes.new("BoardProxy")
        me.from_pydata([(0, -0.4, -11.5), (6, -0.4, -11.5), (6, -0.4, -5.5), (0, -0.4, -5.5)], [], [(0, 1, 2, 3)])
        ob = bpy.data.objects.new("BoardProxy", me)
        bpy.context.scene.collection.objects.link(ob)


def preview(name=None):
    if name:
        build(name)
    preview_props()
    preview_setup()
    for ob in bpy.context.scene.collection.objects:
        if ob.name.startswith(("rock_", "BoardProxy")):
            m = bpy.data.materials.get("ProxyMat") or bpy.data.materials.new("ProxyMat")
            m.diffuse_color = (0.75, 0.42, 0.3, 1)
            m.use_nodes = True
            next(x for x in m.node_tree.nodes if x.type == "BSDF_PRINCIPLED").inputs[0].default_value = (0.8, 0.45, 0.32, 1)
            ob.data.materials.clear()
            ob.data.materials.append(m)


def build_all():
    out = {}
    for name in MAPS:
        out[name] = build(name)
        export(name)
    return out


if __name__ == "__main__":
    build_all()
