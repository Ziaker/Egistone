"""Models and paint of Set's spell effects (Egistone, 2026-12-24). Run inside Blender (MCP execute_blender_code or blender -b --python):

    exec(compile(open(p, encoding='utf-8').read(), p, 'exec'), {'__name__': '__mcp__', '__file__': p})

  mallet.glb      the mallet Set holds in assets/ui/nilo/full_set.webp: cloth ball gathered at the neck, stitched seam, three turns of cord,
                  ochre stick. The head is centred on the origin and the stick goes along +Y.
  hoop.glb        the rim of his drum, a coned band; set_ring.gdshader makes it grow without making it thicker.
  cuts.glb        every plain stone cut three ways: gore (skin torn in 8 wedges, over a hollow body), hoop (3 hoops and a boss), slat (7 standing bars), bar (7 lying bars).
  *_albedo.png    painted here with the ink line and hatching of the character art; colours read from it (docs/GDD.md, Set).
"""
import math
import os

import bmesh
import bpy
import numpy as np

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(REPO, "assets", "art", "set_fx")
STONES = os.path.join(REPO, "assets", "art", "stones")
SYMS = ["sun", "pyramid", "scarab", "ankh", "eye", "lotus"]
TAU = math.tau
MALLET, SKIN, ZIG, WOOD, INK, STICK = "#fde3be", "#fadab0", "#d35b3b", "#723d33", "#2a1512", "#c98d47"


def rgb(h):
    return np.array([int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)], np.float32)


# ---------------------------------------------------------------- paint
_rng = np.random.default_rng(24)
_P, _V = _rng.permutation(4096).astype(np.int32), _rng.random(4096).astype(np.float32)


def noise(x, y, seed=0, px=0):
    """Value noise; px > 0 repeats along x every px cells."""
    fx, fy = np.floor(x), np.floor(y)
    ix, iy, fx, fy = fx.astype(np.int32), fy.astype(np.int32), x - fx, y - fy
    ux, uy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    jx = ix + 1
    if px:
        ix, jx = ix % px, jx % px
    a, b = _P[(ix + seed * 37) & 4095] + iy, _P[(jx + seed * 37) & 4095] + iy
    v0 = _V[a & 4095] * (1 - ux) + _V[b & 4095] * ux
    v1 = _V[(a + 1) & 4095] * (1 - ux) + _V[(b + 1) & 4095] * ux
    return v0 * (1 - uy) + v1 * uy


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Paper:
    """h x w picture; x runs 0..ax, y 0..ay (row 0 at the bottom)."""
    def __init__(self, w, h, ax, ay, base):
        self.x, self.y = np.meshgrid((np.arange(w) + .5) / w * ax, (np.arange(h) + .5) / h * ay)
        self.aa = ax / w
        self.c = np.ones((h, w, 3), np.float32) * rgb(base)

    def over(self, col, m):
        self.c += (rgb(col) - self.c) * np.clip(m, 0, 1)[..., None]

    def line(self, d, w, col=INK, a=1.0):
        self.over(col, ss(self.aa, -self.aa, np.abs(d) - w) * a)

    def grain(self, f, amt, seed=1, px=0):
        self.c *= (1 + amt * (noise(self.x * f, self.y * f, seed, px) + .5 * noise(self.x * f * 2, self.y * f * 2, seed + 1, px * 2) - .75))[..., None]

    def hatch(self, coord, along, gap, tone, seed=3, col=INK, a=.75):
        k = np.floor(coord / gap)
        d = np.abs(coord / gap - k - .5) * gap
        brk = noise(along * 9, k * 3.7, seed)
        t = np.clip(tone * 1.4 - brk * .8, 0, 1) * gap * .3
        self.over(col, ss(self.aa, -self.aa, d - t) * (t > self.aa * .2) * a)


def save(name, c):
    h, w, _ = c.shape
    im = bpy.data.images.get(name) or bpy.data.images.new(name, w, h, alpha=False)
    px = np.ones((h, w, 4), np.float32)
    px[..., :3] = np.clip(c, 0, 1)
    im.pixels.foreach_set(px.ravel())
    im.filepath_raw = os.path.join(OUT, name + ".png")
    im.file_format = "PNG"
    im.save()
    im.filepath = im.filepath_raw
    return im


def tri_wave(x):
    return np.abs((x % 1.0) - .5) * 2.0


def paint_zigzag(name="zigzag_albedo", w=512, h=128):
    """One stretch of the drum's rim, repeats along x: v 0 wood ... 0.24, painted hide, v 1 the lip of the skin."""
    p = Paper(w, h, 4.0, 1.0, SKIN)
    p.grain(8, .16, 4, 32)
    p.hatch(p.x + p.y * .0, p.y, .055, ss(.62, .30, p.y) * .55, 6, "#b9824f", .6)
    zig = .60 + (tri_wave(p.x) - .5) * .42 + (noise(p.x * 5, p.y * 0, 9, 20) - .5) * .02
    d = (p.y - zig) * .77
    p.over(INK, ss(p.aa, -p.aa, np.abs(d) - .105))
    p.over(ZIG, ss(p.aa, -p.aa, np.abs(d) - .083))
    p.hatch(p.x * 1.0 + p.y * .4, p.y, .05, ss(.02, -.08, d) * (np.abs(d) < .08) * .8, 8, "#8e3220", .8)
    wood = ss(p.aa, -p.aa, p.y - .20)
    p.over(WOOD, wood)
    p.hatch(p.y + (noise(p.x * 2, p.y * 3, 12, 8) - .5) * .04, p.x, .045, wood * .7, 5, "#3d1f1a", .9)
    p.line(p.y - .20, .016)
    p.line(p.y - .95, .012)
    save(name, p.c)


def paint_mallet(name="mallet_albedo", n=512):
    c = np.zeros((n, n, 3), np.float32)
    # head: v 0.40..1 of the picture, u around (repeats), y 0 at the neck .. 1 at the crown
    h = int(n * .6)
    p = Paper(n, h, 1.0, 1.0, MALLET)
    p.grain(12, .10, 2, 12)
    p.over("#e8c79c", ss(.62, .05, p.y) * .55)                                       # the cloth gathers in shade at the neck
    fold = np.sin(p.x * TAU * 11 + 1.3 * np.sin(p.x * TAU * 3))
    reach = .30 + .16 * noise(p.x * 11, p.y * 0, 7, 11)
    p.over("#b98d68", ss(.55, .98, fold) * ss(reach, reach * .3, p.y) * .75)
    p.line((fold - .93) * .05, .006, INK, ss(reach, reach * .4, p.y))                 # ink folds
    p.hatch(p.x * 1.0 + p.y * .22, p.y, .017, ss(.62, .30, p.y) * ss(.15, .55, np.sin(p.x * TAU) * .5 + .5) * .8, 11, "#7a4a3a", .55)
    seam = .66 + .10 * np.sin(p.x * TAU + .6)
    p.line(p.y - seam, .0035)
    st = np.abs((p.x * 26 % 1.0) - .5) / 26                                           # stitches across the seam
    p.over(INK, ss(p.aa * 1.5, 0, st - .0025) * ss(.030, .022, np.abs(p.y - seam)))
    p.over("#fff6e2", ss(.80, 1.0, p.y) * .5)
    c[n - h:] = p.c
    # cord: v 0.27..0.40
    a, b = int(n * .26), n - h
    p = Paper(n, b - a, 1.0, .14, "#f3d9b4")
    p.grain(20, .14, 5, 20)
    p.hatch(p.x + p.y * 1.4, p.y, .020, np.full_like(p.x, .55), 13, "#a87a58", .8)
    c[a:b] = p.c
    # stick: u 0..0.86 around, v 0..0.26 along; the sawn end: the corner u 0.87..1
    p = Paper(n, a, 1.0, .26, STICK)
    p.grain(9, .22, 8)
    p.hatch(p.x + (noise(p.x * 6, p.y * 26, 15) - .5) * .05, p.y * 6, .030, np.full_like(p.x, .62), 17, "#6b3b1c", .8)
    p.over("#e9b868", ss(.75, .95, noise(p.x * 24, p.y * 9, 19)) * .5)
    cap = p.x > .865
    r = np.hypot(p.x - .935, p.y - .065)
    p.c[cap] = rgb("#a9683a")
    p.over("#5f3216", ss(p.aa, -p.aa, np.abs((r * 70 % 1.0) - .5) / 70 - .0022) * cap)
    c[:a] = p.c
    return save(name, c)


# ---------------------------------------------------------------- meshes
def fresh(name):
    for o in [o for o in bpy.data.objects if o.name.startswith(name)]:
        bpy.data.objects.remove(o, do_unlink=True)


def material(name, img=None, col=None):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = .9
    if img:
        t = m.node_tree.nodes.new("ShaderNodeTexImage")
        t.image = img
        m.node_tree.links.new(t.outputs[0], b.inputs["Base Color"])
    elif col:
        b.inputs["Base Color"].default_value = (*rgb(col) ** 2.2, 1)
    return m


def surface(rows, uvs, closed=True):
    """rows[i][j] points, j around. -> verts, faces, uv per corner"""
    n, k = len(rows), len(rows[0])
    v = [q for r in rows for q in r]
    f, uv = [], []
    for i in range(n - 1):
        for j in range(k if closed else k - 1):
            j2 = (j + 1) % k
            f.append((i * k + j, i * k + j2, (i + 1) * k + j2, (i + 1) * k + j))
            u0, u1 = j / k, (j + 1) / k
            uv.append((uvs(i, u0), uvs(i, u1), uvs(i + 1, u1), uvs(i + 1, u0)))
    return v, f, uv


def join(name, parts, mat):
    fresh(name)
    me = bpy.data.meshes.new(name)
    V, F, U = [], [], []
    for v, f, uv in parts:
        o = len(V)
        V += v
        F += [tuple(i + o for i in q) for q in f]
        U += uv
    me.from_pydata(V, [], F)
    lay = me.uv_layers.new(name="UVMap")
    for poly, uv in zip(me.polygons, U):
        for li, q in zip(poly.loop_indices, uv):
            lay.data[li].uv = q
        poly.use_smooth = True
    me.materials.append(mat)
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return ob


def build_mallet():
    """Written in the axes of the game (Y up, Z to the camera): the exporter is told not to turn them."""
    mat = material("mallet", paint_mallet())
    parts, k = [], 40
    rows, vs, n = [], [], 22
    for i in range(n + 1):
        t = i / n                                         # 0 neck .. 1 crown
        a = math.pi * (.10 + .90 * t)
        y = .425 * math.cos(a) + .02
        r0 = .40 * math.sin(a) ** .86 + (.0 if t < 1 else 0)
        row = []
        for j in range(k):
            u = j / k * TAU
            g = max(0.0, 1 - t / .42) ** 1.2
            r = r0 * (1 + .10 * g * math.cos(11 * u + 1.3 * math.sin(3 * u)) + .022 * math.sin(3 * u + 5 * t) + .016 * math.sin(5 * u - 7 * t))
            r = max(r, .10 * (1 - t) if t < .3 else 0)
            row.append((r * math.cos(u), y + .012 * math.sin(2 * u), r * math.sin(u)))
        rows.append(row)
        vs.append(.40 + .60 * t)
    parts.append(surface(rows, lambda i, u: (u, min(.999, vs[i]))))
    for c in range(3):                                    # three turns of cord
        y0, R, w = .44 + c * .058, .150 - .008 * c, .036
        rows = [[((R + w * math.cos(b / 8 * TAU)) * math.cos(j / 28 * TAU), y0 + w * math.sin(b / 8 * TAU) + .012 * math.cos(j / 28 * TAU + c), (R + w * math.cos(b / 8 * TAU)) * math.sin(j / 28 * TAU))
                 for j in range(28)] for b in range(9)]
        parts.append(surface(rows, lambda i, u, c=c: (u, .27 + (c + i / 8) * .042)))
    rows, L = [], 1.95
    for i in range(9):
        t = i / 8
        r = .098 + .016 * t + .006 * math.sin(t * 9)
        rows.append([(r * math.cos(j / 16 * TAU) + .035 * math.sin(t * 2.2), .36 + t * L, r * math.sin(j / 16 * TAU)) for j in range(16)])
    parts.append(surface(rows, lambda i, u: (u * .86, .004 + i / 8 * .25)))
    end, cx = rows[-1], .035 * math.sin(2.2)
    parts.append(([(cx, .36 + L + .012, 0)] + end, [(0, 1 + j, 1 + (j + 1) % 16) for j in range(16)],
                  [((.935, .127), *[(.935 + .055 * math.cos(q / 16 * TAU), .127 + .055 * math.sin(q / 16 * TAU)) for q in (j, j + 1)]) for j in range(16)]))
    return join("mallet", parts, mat)


def build_hoop(k=96):
    """Unit circle. The band leans to the camera: the inner lip is high, the wooden edge low, so the light runs over it."""
    prof = [(.20, -.10, 0.0), (.21, -.02, .10), (.17, .05, .22), (.02, .13, .62), (-.14, .17, .94), (-.18, .13, 1.0)]     # dr, z, v
    rows = [[((1 + dr) * math.cos(j / k * TAU), (1 + dr) * math.sin(j / k * TAU), z) for j in range(k)] for dr, z, _ in prof]
    reps = 6                                              # the strip has 4 teeth: 24 around
    return join("hoop", [surface(rows, lambda i, u: (u * reps, prof[i][2]))], material("hoop", bpy.data.images.get("zigzag_albedo")))


def read_obj(sym):
    v, vt, f = [], [], []
    for s in open(os.path.join(STONES, f"stone_{sym}.obj"), encoding="utf-8"):
        w = s.split()
        if not w:
            continue
        if w[0] == "v":
            v.append(tuple(map(float, w[1:4])))
        elif w[0] == "vt":
            vt.append(tuple(map(float, w[1:3])))
        elif w[0] == "f":
            f.append([tuple(int(q) - 1 if q else -1 for q in c.split("/")[:2]) for c in w[1:]])
    me = bpy.data.meshes.new("stone_" + sym)
    me.from_pydata(v, [], [[c[0] for c in q] for q in f])
    lay = me.uv_layers.new(name="UVMap")
    for poly, q in zip(me.polygons, f):
        for li, c in zip(poly.loop_indices, q):
            lay.data[li].uv = vt[c[1]]
    return me


def slab(bm, co, no):
    """Keeps the side of the plane where the normal points away from, and closes the cut with raw stone."""
    r = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5, plane_co=co, plane_no=no, clear_outer=True)
    edges = [e for e in r["geom_cut"] if isinstance(e, bmesh.types.BMEdge) and e.is_boundary]
    if edges:
        for f in bmesh.ops.holes_fill(bm, edges=edges, sides=0)["faces"]:
            f.material_index = 1


def piece(me, name, cuts, mats):
    bm = bmesh.new()
    bm.from_mesh(me)
    for co, no in cuts:
        slab(bm, co, no)
    return finish(bm, name, mats)


def finish(bm, name, mats):
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if not bm.verts:
        bm.free()
        return None
    xs = [v.co for v in bm.verts]
    c = [(min(q[i] for q in xs) + max(q[i] for q in xs)) / 2 for i in range(3)]
    for v in bm.verts:
        v.co.x, v.co.y, v.co.z = v.co.x - c[0], v.co.y - c[1], v.co.z - c[2]
    m = bpy.data.meshes.new(name)
    bm.to_mesh(m)
    bm.free()
    for mt in mats:
        m.materials.append(mt)
    for p in m.polygons:
        p.use_smooth = False
    ob = bpy.data.objects.new(name, m)
    ob.location = c
    bpy.context.scene.collection.objects.link(ob)
    return ob


def tube(name, r, z0, z1, mat, k=28):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=k, radius1=r, radius2=r, depth=z1 - z0)
    for v in bm.verts:
        v.co.z += (z0 + z1) / 2
    m = bpy.data.meshes.new(name)
    bm.to_mesh(m)
    bm.free()
    m.uv_layers.new(name="UVMap")
    m.materials.append(mat)
    ob = bpy.data.objects.new(name, m)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def boolean(src, cutters, name, mats):
    """src mesh with [(operation, cutter)] applied; cut faces take the cutter's material (raw)."""
    ob = bpy.data.objects.new("tmp_bool", src.copy())
    ob.data.materials.clear()
    for m in mats:
        ob.data.materials.append(m)
    bpy.context.scene.collection.objects.link(ob)
    for op, c in cutters:
        md = ob.modifiers.new("b", "BOOLEAN")
        md.operation, md.object, md.solver = op, c, "EXACT"
        md.material_mode = "TRANSFER"
    dg = bpy.context.evaluated_depsgraph_get()
    dg.update()
    ev = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    raw = [i for i, m in enumerate(ev.materials) if m and m.name.startswith("raw")]
    bm = bmesh.new()
    bm.from_mesh(ev)
    for f in bm.faces:
        f.material_index = 1 if f.material_index in raw else 0
    bpy.data.objects.remove(ob, do_unlink=True)
    return finish(bm, name, mats)


SKIN_T, HOOP_T = .10, .20       # thickness of the torn skin and of the hoops


def build_cuts():
    for pre in ("gore_", "hollow_", "hoops_", "slat_", "bar_"):
        fresh(pre)
    mats = [material("stone", col="#b7a27c"), material("raw", col="#d9c4a0")]
    made = []
    for s in SYMS:
        me = read_obj(s)
        front = (((0, 0, .232 - SKIN_T)), (0, 0, -1))
        for i in range(8):
            a0, a1 = (i - .5) * TAU / 8, (i + .5) * TAU / 8
            made.append(piece(me, f"gore_{s}_{i}", [front, ((0, 0, 0), (math.sin(a0), -math.cos(a0), 0)), ((0, 0, 0), (-math.sin(a1), math.cos(a1), 0))], mats))
        made.append(piece(me, f"hollow_{s}_0", [((0, 0, .232 - SKIN_T), (0, 0, 1))], mats))
        for i in range(7):
            x0, x1 = -.5 + i / 7, -.5 + (i + 1) / 7
            cuts = ([((x0, 0, 0), (-1, 0, 0))] if i else []) + ([((x1, 0, 0), (1, 0, 0))] if i < 6 else [])
            made.append(piece(me, f"slat_{s}_{i}", cuts, mats))
            cuts = ([((0, x0, 0), (0, -1, 0))] if i else []) + ([((0, x1, 0), (0, 1, 0))] if i < 6 else [])
            made.append(piece(me, f"bar_{s}_{i}", cuts, mats))
        bm = bmesh.new()
        bm.from_mesh(me)
        slab(bm, (0, 0, .232 - HOOP_T), (0, 0, -1))
        thin = bpy.data.meshes.new("thin")
        bm.to_mesh(thin)
        bm.free()
        c = [tube(f"tmp_tube{q}", r, -.4, .4, mats[1]) for q, r in enumerate((.135, .27, .40))]
        made.append(boolean(thin, [("INTERSECT", c[0])], f"hoops_{s}_0", mats))
        made.append(boolean(thin, [("INTERSECT", c[1]), ("DIFFERENCE", c[0])], f"hoops_{s}_1", mats))
        made.append(boolean(thin, [("INTERSECT", c[2]), ("DIFFERENCE", c[1])], f"hoops_{s}_2", mats))
        made.append(boolean(thin, [("DIFFERENCE", c[2])], f"hoops_{s}_3", mats))
        for q in c:
            bpy.data.objects.remove(q, do_unlink=True)
    return [m for m in made if m]


def export(name, obs):
    for o in bpy.context.scene.objects:
        o.select_set(False)
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, name + ".glb"), use_selection=True, export_yup=False, export_image_format="NONE",
                              export_animations=False, export_apply=False)
    n = sum(len(p.vertices) - 2 for o in obs for p in o.data.polygons)
    big = max(sum(len(p.vertices) - 2 for p in o.data.polygons) for o in obs)
    print(f"{name}.glb: {len(obs)} pieces, {n} triangles, the largest {big}")


def main():
    os.makedirs(OUT, exist_ok=True)
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    paint_zigzag()
    m = build_mallet()
    h = build_hoop()
    c = build_cuts()
    export("mallet", [m])
    export("hoop", [h])
    export("cuts", c)
    import collections
    print(collections.Counter(o.name.split("_")[0] for o in c))


main()
