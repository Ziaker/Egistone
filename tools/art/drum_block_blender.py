"""Set's drum block, the "Barril de Guerra" (War Barrel) the creator chose (Egistone, 2026-12-24).

Set's 3rd spell turns board blocks into a drum. One tap lets out a beat that destroys the negative blocks among the 8
neighbours; after it the drum is torn and stays on the board. The drum keeps the symbol and the colour of the block it was
(creator, 2026-12-24, docs/decisions.md section 44). The block swells into a barrel drum of staves, tipped forward to show the
skin on top. It was option C of three; A and B were deleted by the creator's order.

The tile itself transforms: every vertex of the drum has a place on the stone block (shape key "pedra"), and the real stone
albedo turns into the drum paint. Colours read from assets/ui/nilo/full_set.webp (docs/decisions.md, section 23).

Run inside Blender MCP (execute_blender_code):
    p = r'...\\tools\\art\\drum_block_blender.py'
    globals()['__file__'] = p
    exec(compile(open(p, encoding='utf-8').read(), p, 'exec'), globals())
    build_close(); build_board(); build_sheet(); render_range('C_perto', 1, 60)
"""
import math
import os
import random

import bmesh
import bpy
import numpy as np
from mathutils import Euler, Matrix, Vector

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
STONES = os.path.join(REPO, "assets", "art", "stones")
GLYPHS = os.path.join(REPO, "tools", "art", "stones")
OUT = os.path.join(REPO, "docs", "art-previews", "bloco-tambor-3-opcoes-2026-12-24")
FPS = 24
TAU = math.tau

FIELD = {"sun": ("#a8442f", "#e9b84c", "#e9b84c"), "pyramid": ("#d8a640", "#2c3f7a", "#f0cf6a"),
         "scarab": ("#4f8a5b", "#efe5cf", "#efe5cf"), "ankh": ("#3a9a95", "#efe5cf", "#efe5cf"),
         "eye": ("#2f5ea6", "#efe5cf", "#231e1e"), "lotus": ("#e8dfcc", "#2f5ea6", "#2f5ea6")}
SYMS = ["sun", "eye", "scarab", "ankh", "lotus", "pyramid"]
SKIN, ZIG, WOOD, MALLET = "#fadab0", "#d35b3b", "#723d33", "#fde3be"
SKIN_SH, WOOD_HI, WOOD_LO, INK, HOLLOW = "#e2b57f", "#96584a", "#4d2823", "#2a1512", "#4a281f"


def rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)], np.float32)


def lin(h, a=1.0):
    return tuple(float(v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4) for v in rgb(h)) + (a,)


# ================================================================== painting (numpy: ink line, hatching, stippling)

_rng = np.random.default_rng(24)
_PERM, _VAL = _rng.permutation(4096).astype(np.int32), _rng.random(4096).astype(np.float32)


def vnoise(x, y, seed=0):
    """Value noise from a lattice table (float32 all the way: painting 30 pictures is what takes the time here)."""
    x, y = x.astype(np.float32), y.astype(np.float32)
    fx, fy = np.floor(x), np.floor(y)
    ix, iy = fx.astype(np.int32) + seed * 37, fy.astype(np.int32)
    fx, fy = x - fx, y - fy
    ux, uy = fx * fx * (3 - 2 * fx), fy * fy * (3 - 2 * fy)
    a, b = _PERM[ix & 4095] + iy, _PERM[(ix + 1) & 4095] + iy
    v0, v1 = _VAL[a & 4095], _VAL[(a + 1) & 4095]
    v0 = v0 + (_VAL[b & 4095] - v0) * ux
    v1 = v1 + (_VAL[(b + 1) & 4095] - v1) * ux
    return v0 + (v1 - v0) * uy


_noise = {}


def fbm(x, y, seed=0, n=3):
    k = (x.shape, seed, n, float(x[0, 0]), float(x[-1, -1]), float(x[0, -1]), float(y[0, 0]), float(y[-1, -1]), float(y[-1, 0]))
    if k not in _noise:                      # the same paper grain serves every symbol
        if len(_noise) > 24:
            _noise.clear()
        _noise[k] = _fbm(x, y, seed, n)
    return _noise[k]


def _fbm(x, y, seed, n):
    return sum(vnoise(x * 2 ** i, y * 2 ** i, seed + i) * 0.5 ** i for i in range(n)) / (2 - 0.5 ** (n - 1))


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Canvas:
    """A painted picture over the plane (x, z); row 0 is the bottom, like Blender images."""

    def __init__(self, w=640, h=640, x0=-0.5, x1=0.5, z0=-0.5, z1=0.5):
        self.w, self.h = w, h
        self.x, self.z = np.meshgrid(x0 + (np.arange(w) + 0.5) / w * (x1 - x0), z0 + (np.arange(h) + 0.5) / h * (z1 - z0))
        self.x, self.z = self.x.astype(np.float32), self.z.astype(np.float32)
        self.aa = (z1 - z0) / h
        self.c = np.zeros((h, w, 3), np.float32)
        self.wob = (fbm(self.x * 14, self.z * 14, 3) - 0.5) * 0.010      # the hand is never perfectly steady

    def over(self, col, m):
        col = rgb(col) if isinstance(col, str) else col
        self.c += (col - self.c) * np.clip(m, 0, 1)[..., None]

    def mult(self, k):
        self.c *= k[..., None]

    def inside(self, d, soft=0.0):          # d < 0 is inside
        a = self.aa + soft
        return ss(a, -a, d + self.wob * 0.5)

    def line(self, d, w):
        t = w * (0.72 + 0.56 * fbm(self.x * 9, self.z * 9, 21))
        return ss(self.aa, -self.aa, np.abs(d + self.wob * 0.6) - t)

    def hatch(self, ang, gap, tone, seed=0, w=0.30):
        """Pen strokes along `ang`; tone 0..1 sets how thick they are and where they break off."""
        c, s = math.cos(ang), math.sin(ang)
        along, across = self.x * c + self.z * s, -self.x * s + self.z * c
        across = across + (fbm(self.x * 6, self.z * 6, seed + 5) - 0.5) * 0.02
        k = np.floor(across / gap)
        d = np.abs(across / gap - k - 0.5) * gap
        brk = vnoise(along * 11, k * 3.7, seed)
        t = np.clip(tone * 1.5 - brk * 0.75, 0, 1) * gap * w
        return ss(self.aa, -self.aa, d - t) * (t > self.aa * 0.2)

    def stipple(self, gap, tone, seed=0):
        ix, iz = np.floor(self.x / gap), np.floor(self.z / gap)
        cx = (ix + 0.3 + 0.4 * vnoise(ix * 7.3, iz * 3.1, seed)) * gap
        cz = (iz + 0.3 + 0.4 * vnoise(ix * 2.9, iz * 8.7, seed + 1)) * gap
        r = np.clip(tone - vnoise(ix * 5.1, iz * 6.3, seed + 2) * 0.8, 0, 1) * gap * 0.34
        return ss(self.aa, -self.aa, np.hypot(self.x - cx, self.z - cz) - r) * (r > 0)

    def grain(self, amt=0.10, seed=9):
        n = fbm(self.x * 26, self.z * 26, seed) - 0.5
        self.mult(1 + amt * 2 * n)

    def image(self, name):
        old = bpy.data.images.get(name)
        if old:
            return old
        im = bpy.data.images.new(name, self.w, self.h, alpha=False)
        px = np.ones((self.h, self.w, 4), np.float32)
        px[..., :3] = np.clip(self.c, 0, 1)
        im.pixels.foreach_set(px.ravel())
        im.update()
        im.pack()
        return im


_masks = {}


def glyph_mask(sym, suffix=""):
    k = sym + suffix
    if k not in _masks:
        im = bpy.data.images.load(os.path.join(GLYPHS, "glyph_%s.png" % k))
        a = np.empty(im.size[0] * im.size[1] * im.channels, np.float32)
        im.pixels.foreach_get(a)
        a = a.reshape(im.size[1], im.size[0], im.channels)[..., 0]
        bpy.data.images.remove(im)
        _masks[k] = a.reshape(512, 2, 512, 2).mean((1, 3))
    return _masks[k]


def sample(mask, x, z):
    n = mask.shape[0]
    u, v = np.clip((x + 0.5) * n - 0.5, 0, n - 1.001), np.clip((z + 0.5) * n - 0.5, 0, n - 1.001)
    i, j = u.astype(int), v.astype(int)
    fu, fv = u - i, v - j
    return ((mask[j, i] * (1 - fu) + mask[j, i + 1] * fu) * (1 - fv)
            + (mask[j + 1, i] * (1 - fu) + mask[j + 1, i + 1] * fu) * fv)


def paint_symbol(cv, sym, gx, gz, area):
    """The block's own colour and symbol, as pigment on `area`; gx/gz are glyph coordinates (-0.5..0.5)."""
    f, g, d = FIELD[sym]
    cv.over(f, area)
    cv.over(rgb(f) * 0.72, area * cv.hatch(0.9, 0.021, 0.30 + 0.5 * ss(0.1, 0.6, gx - gz), 31) * 0.55)
    cv.over(rgb(f) * 1.25 + 0.04, area * cv.stipple(0.020, 0.55 * ss(0.05, 0.6, gz - gx), 41) * 0.45)
    ok = ((np.abs(gx) < 0.495) & (np.abs(gz) < 0.495)) * area
    m = sample(glyph_mask(sym), gx, gz) * ok
    halo = np.clip(sum(sample(glyph_mask(sym), gx + a, gz + b) for a, b in
                       ((.017, 0), (-.017, 0), (0, .017), (0, -.017), (.012, .012), (-.012, -.012), (.012, -.012), (-.012, .012))), 0, 1) * ok
    cv.over(rgb(f) * 0.36, halo * (1 - m) * 0.9)
    cv.over(g, m)
    if d != g:
        cv.over(d, sample(glyph_mask(sym, "_detail"), gx, gz) * m)
    cv.over(rgb(g) * 0.74, m * cv.hatch(0.9, 0.024, 0.18 + 0.45 * ss(0.0, 0.5, gx - gz), 33) * 0.55)


# ------------------------------------------------------------------ unrolled barrel and its skin
C_LEN, C_TILT = 0.80, math.radians(27)
C_N = 14                # staves


def barrel_r(h):         # h 0..1 bottom to top
    return 0.372 + 0.098 * (1 - (2 * h - 0.92) ** 2)


def img_C(sym):
    name = "Tambor_C_%s" % sym
    if bpy.data.images.get(name):
        return bpy.data.images[name]
    cv = Canvas(1280, 512, -math.pi, math.pi, 0.0, 1.0)
    th, h = cv.x.copy(), cv.z.copy()                                  # th 0 = front
    R = barrel_r(h)
    cv.x, cv.z = th * 0.44, (h - 0.5) * C_LEN                          # pen coordinates in block units
    cv.wob = (fbm(cv.x * 14, cv.z * 14, 3) - 0.5) * 0.010
    cv.aa = C_LEN / 512 * 1.6
    X = R * np.sin(np.clip(th, -1.57, 1.57))
    one = np.ones_like(h)
    cv.over(WOOD, one)
    fz = (h - 0.415) * C_LEN
    field = ((h > 0.075) & (h < 0.775)) * one
    paint_symbol(cv, sym, X / 0.69, fz / 0.69 * 1.02, field)
    cv.mult(1 - 0.42 * ss(0.55, 1.5, np.abs(th + 0.18)))
    band = ((h >= 0.775) & (h < 0.945)) * one
    cv.over(SKIN, band)
    cv.over(SKIN_SH, band * cv.stipple(0.017, 0.2 + 0.7 * ss(0.0, 1.4, th), 5))
    tri = np.abs(((th / TAU * 16) % 1) - 0.5) * 4 - 1
    zz = np.abs(h - 0.86 - 0.044 * tri + cv.wob) - 0.028
    cv.over(ZIG, band * ss(0.004, -0.004, zz))
    cv.over(rgb(SKIN) * 0.62, band * ss(0.7, 1.5, np.abs(th + 0.18)) * 0.45)
    wood = ((h >= 0.945) | (h <= 0.075)) * one
    g = vnoise(th * 30, h * 9, 7)
    cv.over(WOOD_LO, wood * (g > 0.62) * 0.8)
    cv.over(WOOD_HI, wood * (g < 0.25) * 0.6)
    st = (th / TAU * C_N + 0.5) % 1
    cv.over(INK, ss(0.022, 0.012, np.minimum(st, 1 - st)) * 0.85 * (1 - band))
    for hh, w in ((0.012, 0.010), (0.075, 0.007), (0.775, 0.008), (0.945, 0.007), (0.992, 0.008)):
        cv.over(INK, cv.line((h - hh) * C_LEN, w))
    cv.grain()
    return cv.image(name)


def img_C_head():
    if bpy.data.images.get("Tambor_C_pele"):
        return bpy.data.images["Tambor_C_pele"]
    cv = Canvas(512, 512)
    r, th = np.hypot(cv.x, cv.z), np.arctan2(cv.z, cv.x)
    cv.over(MALLET, np.ones_like(r))
    cv.over(SKIN, ss(0.18, 0.34, r))
    cv.over(SKIN_SH, cv.stipple(0.022, 0.75 * ss(0.15, 0.42, r), 5) * 0.9)
    cv.over(SKIN_SH, cv.hatch(0.5, 0.026, 0.55 * ss(0.05, 0.4, cv.x - cv.z), 6) * 0.8)
    cv.over(WOOD, 1 - cv.inside(r - 0.455))
    cv.over(ZIG, cv.line(r - 0.405, 0.012))
    cv.over(INK, cv.line(r - 0.455, 0.010))
    cv.grain(0.07)
    return cv.image("Tambor_C_pele")


def img_back():
    """The deep blue well wall behind the blocks."""
    if bpy.data.images.get("Fundo_poco"):
        return bpy.data.images["Fundo_poco"]
    cv = Canvas(512, 512)
    cv.over("#1c4560", np.ones_like(cv.x))
    cv.over("#143348", cv.hatch(0.35, 0.012, 0.42 + 0.3 * cv.x, 3) * 0.8)
    cv.over("#28566f", cv.stipple(0.014, 0.35 - 0.4 * cv.z, 4) * 0.5)
    return cv.image("Fundo_poco")


# ================================================================== materials

def nmath(nt, op, *v, clamp=False):
    n = nt.nodes.new("ShaderNodeMath")
    n.operation, n.use_clamp = op, clamp
    for i, x in enumerate(v):
        if isinstance(x, (int, float)):
            n.inputs[i].default_value = x
        else:
            nt.links.new(x, n.inputs[i])
    return n.outputs[0]


def nmix(nt, f, a, b):
    n = nt.nodes.new("ShaderNodeMix")
    n.data_type = 'RGBA'
    for s, v in ((0, f), (6, a), (7, b)):
        if isinstance(v, (int, float, tuple)):
            n.inputs[s].default_value = v
        else:
            nt.links.new(v, n.inputs[s])
    return n.outputs[2]


def nattr(nt, name, kind='GEOMETRY'):
    n = nt.nodes.new("ShaderNodeAttribute")
    n.attribute_type, n.attribute_name = kind, name
    return n.outputs["Fac"]


def ntex(nt, img, uv):
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image, t.extension = img, 'EXTEND'
    u = nt.nodes.new("ShaderNodeUVMap")
    u.uv_map = uv
    nt.links.new(u.outputs[0], t.inputs[0])
    return t.outputs["Color"]


def new_mat(name):
    m = bpy.data.materials.new(name)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Roughness"].default_value = 0.85
    b.inputs["Specular IOR Level"].default_value = 0.15
    return m, m.node_tree, b


def stone_img(kind, what="albedo"):
    im = bpy.data.images.load(os.path.join(STONES, "stone_%s_%s.png" % (kind, what)), check_existing=True)
    if what == "normal":
        im.colorspace_settings.name = "Non-Color"
    return im


def mat_stone(kind):
    name = "Pedra_" + kind
    if bpy.data.materials.get(name):
        return bpy.data.materials[name]
    m, nt, b = new_mat(name)
    t = nt.nodes.new("ShaderNodeTexImage")
    t.image = stone_img(kind)
    n = nt.nodes.new("ShaderNodeTexImage")
    n.image = stone_img(kind, "normal")
    nm = nt.nodes.new("ShaderNodeNormalMap")
    nm.inputs["Strength"].default_value = 0.7
    nt.links.new(n.outputs[0], nm.inputs["Color"])
    nt.links.new(nm.outputs[0], b.inputs["Normal"])
    nt.links.new(t.outputs[0], b.inputs["Base Color"])
    return m


def mat_paint(name, img, sym, torn=False, back=False):
    """Drum paint. `virada` (object, 0..1) turns the stone's own albedo into the drum paint in the order of the vertex
    attribute `ordem`; `pulso` (object) warms the paint on each idle beat; `borda` (vertex) inks the edges of the flaps."""
    if bpy.data.materials.get(name):
        return bpy.data.materials[name]
    m, nt, b = new_mat(name)
    col = ntex(nt, img, "Pintura")
    if torn:
        h = nt.nodes.new("ShaderNodeHueSaturation")
        h.inputs["Saturation"].default_value, h.inputs["Value"].default_value = (0.86, 0.80) if torn is True else (1.0, torn)
        nt.links.new(col, h.inputs["Color"])
        col = h.outputs[0]
    else:
        n = nt.nodes.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = 9.0
        tc = nt.nodes.new("ShaderNodeTexCoord")
        nt.links.new(tc.outputs["Object"], n.inputs["Vector"])
        o = nmath(nt, 'ADD', nattr(nt, "ordem"), nmath(nt, 'MULTIPLY', nmath(nt, 'SUBTRACT', n.outputs["Fac"], 0.5), 0.45))
        f = nmath(nt, 'DIVIDE', nmath(nt, 'SUBTRACT', nmath(nt, 'SUBTRACT', nmath(nt, 'MULTIPLY', nattr(nt, "virada", 'OBJECT'), 1.6), 0.25), o), 0.05, clamp=True)
        if sym:
            col = nmix(nt, f, ntex(nt, stone_img(sym), "Pedra"), col)
        g = nt.nodes.new("ShaderNodeHueSaturation")
        nt.links.new(nmath(nt, 'ADD', 1.0, nmath(nt, 'MULTIPLY', nattr(nt, "pulso", 'OBJECT'), 0.42)), g.inputs["Value"])
        nt.links.new(col, g.inputs["Color"])
        col = g.outputs[0]
    if back:
        geo = nt.nodes.new("ShaderNodeNewGeometry")
        nz = nt.nodes.new("ShaderNodeTexNoise")
        nz.inputs["Scale"].default_value = 22.0
        cream = nmix(nt, nz.outputs["Fac"], lin(SKIN_SH), lin(MALLET)) if back is True else lin(back)
        col = nmix(nt, geo.outputs["Backfacing"], col, cream)
        col = nmix(nt, nattr(nt, "borda"), col, lin(INK))
    nt.links.new(col, b.inputs["Base Color"])
    return m


def mat_flat(name, col, noise=0.0):
    if bpy.data.materials.get(name):
        return bpy.data.materials[name]
    m, nt, b = new_mat(name)
    if noise:
        n = nt.nodes.new("ShaderNodeTexNoise")
        n.inputs["Scale"].default_value = 14.0
        c = lin(col)
        nt.links.new(nmix(nt, n.outputs["Fac"], tuple(v * (1 - noise) for v in c[:3]) + (1,), tuple(min(1, v * (1 + noise)) for v in c[:3]) + (1,)), b.inputs["Base Color"])
    else:
        b.inputs["Base Color"].default_value = lin(col)
    return m


# ================================================================== geometry

def link(ob):
    SC["col"].objects.link(ob)
    return ob


SC = {"col": None}


def mesh_object(name, verts, faces, mats, uv=None, uv_stone=None, attrs=None, keys=None, parent=None, origin=None, smooth=True, fmat=None):
    """verts: Nx3; uv/uv_stone: per vertex Nx2; attrs: {name: N}; keys: {name: Nx3}; origin: pivot for the pieces."""
    v = np.asarray(verts, np.float64)
    o = np.zeros(3) if origin is None else np.asarray(origin, np.float64)
    me = bpy.data.meshes.new(name)
    me.from_pydata((v - o).tolist(), [], [tuple(int(i) for i in f) for f in faces])
    for m in mats:
        me.materials.append(m)
    li = np.empty(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", li)
    for n, u in (("Pintura", uv), ("Pedra", uv_stone)):
        if u is not None:
            me.uv_layers.new(name=n).data.foreach_set("uv", np.asarray(u, np.float32)[li].ravel())
    for n, a in (attrs or {}).items():
        me.attributes.new(n, 'FLOAT', 'POINT').data.foreach_set("value", np.asarray(a, np.float32))
    if fmat is not None:
        me.polygons.foreach_set("material_index", np.asarray(fmat, np.int32))
    me.polygons.foreach_set("use_smooth", np.full(len(me.polygons), smooth))
    me.update()
    ob = link(bpy.data.objects.new(name, me))
    ob.location = o
    ob.parent = parent
    if keys:
        ob.shape_key_add(name="Basis")
        for n, k in keys.items():
            kb = ob.shape_key_add(name=n)
            kb.slider_min, kb.slider_max, kb.value = -1.5, 1.5, 0.0
            kb.data.foreach_set("co", (np.asarray(k, np.float64) - o).astype(np.float32).ravel())
    ob["virada"], ob["pulso"] = 1.0, 0.0
    return ob


def uv_front(x, z):
    return np.c_[np.asarray(x) + 0.5, np.asarray(z) + 0.5]


def uv_stone_of(x, z):                       # affine fit of the front island of stone_*.obj
    x, z = np.clip(x, -0.485, 0.485), np.clip(z, -0.485, 0.485)
    return np.c_[0.60015 * x + 0.39373, 0.60033 * z + 0.37846]


def grid_faces(nr, nt, wrap, flip=False):
    f = []
    for i in range(nr - 1):
        for j in range(nt if wrap else nt - 1):
            a, b = i * nt + j, i * nt + (j + 1) % nt
            q = (a, b, b + nt, a + nt)
            f.append(q[::-1] if flip else q)
    return f


def flap(name, p0, p1, length, rho, mat, parent, y0, taper=0.8, seed=1, frame=None, uvf=None, origin=None, nu=15, nv=13, turn=1.0, into=None):
    """A strip of torn skin hinged on p0-p1 that curls towards the camera; shape key "fechada" lays it flat again.
    frame maps (in-plane x, in-plane z, out) to block space; default is the front plane."""
    rng = random.Random(seed)
    p0, p1 = np.array(p0, float), np.array(p1, float)
    e = p1 - p0
    n = np.array([-e[1], e[0]]) / np.hypot(*e)
    if into is not None and np.dot(np.array(into) - p0, n) < 0:
        n = -n
    S = np.r_[0.0, 0.05, np.linspace(0.12, 0.88, nu - 4), 0.95, 1.0]
    D = np.r_[np.linspace(0.0, 0.93, nv - 1), 1.0]
    ctl = [rng.random() for _ in range(6)]                                       # a few broad tatters, not needles
    jag = [1.0 - 0.30 * float(np.interp(i / (nu - 1) * 5, range(6), ctl)) - 0.20 * (abs(i / (nu - 1) - 0.5) * 2) ** 2 for i in range(nu)]
    V, F0, B, U = [], [], [], []
    for j in range(nv):
        for i in range(nu):
            s, d = S[i], D[j]
            w = 1 - taper * d ** 1.4
            q = p0 + e * (0.5 + (s - 0.5) * w)
            L = length * d * jag[i]
            ph = L / rho * turn
            a, o = rho / turn * math.sin(ph), rho / turn * (1 - math.cos(ph))
            V.append((*(q + n * a), o))
            F0.append((*(q + n * L), 0.0))
            U.append(q + n * L)
            B.append(1.0 if (j == nv - 1 or i in (0, nu - 1)) else 0.0)
    fr = frame or (lambda a: np.c_[a[:, 0], y0 - a[:, 2], a[:, 1]])
    V, F0, U = np.array(V), np.array(F0), np.array(U)
    return mesh_object(name, fr(V), grid_faces(nv, nu, False, flip=e[0] * n[1] - e[1] * n[0] < 0), [mat], uv=(uvf or (lambda u: uv_front(u[:, 0], u[:, 1])))(U),
                       attrs={"borda": B}, keys={"fechada": fr(F0)}, parent=parent, origin=origin if origin is not None else fr(np.array([[*(p0 + p1) / 2, 0.0]]))[0])


def empty(name, loc=(0, 0, 0), parent=None):
    ob = link(bpy.data.objects.new(name, None))
    ob.empty_display_size = 0.2
    ob.location, ob.parent = loc, parent
    return ob


# ------------------------------------------------------------------ the barrel

C_ROT = np.array(Euler((C_TILT, 0, 0)).to_matrix())
C_OFF = np.array((0.0, 0.0, -0.055))


def c_space(v):                               # barrel axis z, then tipped towards the camera
    return np.asarray(v) @ C_ROT.T + C_OFF


def c_wall(th, h, r):
    return np.c_[(r * np.sin(th)).ravel(), (-r * np.cos(th) * 0.80).ravel(), ((h - 0.5) * C_LEN).ravel()]


def build_C(sym, name, root):
    n = 98
    hs = np.r_[0.0, 0.0, np.linspace(0.02, 0.98, 15), 1.0, 1.0]
    th, h = np.meshgrid(np.linspace(-math.pi, math.pi, n), hs)          # open seam at the back for a clean UV
    r = barrel_r(h)
    r[0] = 0.0
    r[-1] *= 0.94
    V = c_wall(th, h, r)
    q = 1 / np.maximum(np.abs(np.sin(th)) / 0.5, np.abs(np.cos(th)) / 0.225)
    q = np.where(np.arange(len(hs))[:, None] == 0, 0, q)
    S = np.c_[(q * np.sin(th)).ravel(), (-q * np.cos(th)).ravel(), (h - 0.5).ravel()]
    whole = [mesh_object(name + "_corpo", c_space(V), grid_faces(len(hs), n, False), [mat_paint("Tinta_C_" + sym, img_C(sym), sym)],
                         uv=np.c_[(th / TAU + 0.5).ravel(), np.clip(h, 0.002, 0.998).ravel()], uv_stone=uv_stone_of(S[:, 0], S[:, 2]),
                         attrs={"ordem": h.ravel()}, keys={"pedra": S}, parent=root)]
    m = 64
    rr = np.linspace(0, 1, 9)
    a, k = np.meshgrid(np.linspace(0, TAU, m, endpoint=False), rr)
    top = barrel_r(1.0)

    def head(dz):
        return c_space(np.c_[(k * top * 0.985 * np.cos(a)).ravel(), (k * top * 0.985 * np.sin(a) * 0.80).ravel(), (C_LEN / 2 + 0.012 + dz * (1 - k ** 2)).ravel()])
    qq = k / np.maximum(np.abs(np.cos(a)) / 0.5, np.abs(np.sin(a)) / 0.225)
    Sh = np.c_[(qq * np.cos(a)).ravel(), (qq * np.sin(a)).ravel(), np.full(k.size, 0.5)]
    whole.append(mesh_object(name + "_pele", head(0.012), grid_faces(9, m, True), [mat_paint("Pele_C_" + sym, img_C_head(), sym)],
                             uv=uv_front((k * 0.47 * np.cos(a)).ravel(), (k * 0.47 * np.sin(a)).ravel()), uv_stone=uv_stone_of(Sh[:, 0], np.full(k.size, 0.485)),
                             attrs={"ordem": np.full(k.size, 0.9)}, keys={"pedra": Sh, "batida": head(-0.17), "estufa": head(0.17)}, parent=root))
    # --- torn: staves sprung apart, one snapped, the skin burst into a crown of rags
    torn, mt = [], mat_paint("Rasgo_C_" + sym, img_C(sym), None, torn=1.12)
    inner = mat_flat("Aduela_dentro", "#4a2720", 0.35)
    rng = random.Random(5)
    for i in range(C_N):
        a0, a1 = -math.pi + TAU * (i - 0.5) / C_N + 0.010, -math.pi + TAU * (i + 0.5) / C_N - 0.010
        cut = {9: 0.64, 5: 0.80, 8: 0.93}.get(i, 1.0)            # snapped staves on the visible front
        hh = np.linspace(0, cut, 12)
        cols = np.linspace(a0, a1, 6)
        T, H = np.meshgrid(cols, hh)
        if cut < 1:
            H[-1] += np.array([0.03, -0.05, 0.05, -0.03, 0.07, -0.02])
        o_, i_ = c_wall(T, H, barrel_r(H)), c_wall(T, H, barrel_r(H) - 0.045)
        c = (a0 + a1) / 2
        lean = math.radians({7: 4.0, 6: 5.0, 8: 5.5}.get(i, 8.5 + 4 * rng.random()))                     # opens like a flower, hinged on the bottom
        ax = Vector((math.cos(c), math.sin(c), 0))
        Rm = np.array(Matrix.Rotation(lean, 3, ax))
        pv = np.array((math.sin(c) * 0.372, -math.cos(c) * 0.372 * 0.8, -C_LEN / 2))
        v = c_space((np.vstack([o_, i_]) - pv) @ Rm.T * np.array((0.92, 0.92, 0.95)) + pv * np.array((0.92, 0.92, 1.0)))
        f = grid_faces(12, 6, False)
        nf, b = len(f), 72
        f += [tuple(x + b for x in t[::-1]) for t in f]
        for j in range(11):
            f += [(j * 6, (j + 1) * 6, (j + 1) * 6 + b, j * 6 + b), (j * 6 + 5, j * 6 + 5 + b, (j + 1) * 6 + 5 + b, (j + 1) * 6 + 5)]
        f += [(66 + j, 67 + j, 67 + j + b, 66 + j + b) for j in range(5)]
        uv = np.c_[(T / TAU + 0.5).ravel(), np.clip(H, 0.002, 0.998).ravel()]
        torn.append(mesh_object("%s_aduela%d" % (name, i), v, f, [mt, inner], uv=np.vstack([uv, uv]), parent=root, origin=v.mean(0), smooth=False, fmat=[0] * nf + [1] * (len(f) - nf)))
    mk = mat_paint("Rasgo_C_pele", img_C_head(), None, torn=True, back=True)
    for i in range(9):
        c = TAU * (i + 0.5) / 9 + 0.1
        w = 0.36
        rt = top * 1.12
        a_, b_ = (rt * math.cos(c + w), rt * math.sin(c + w) * 0.8), (rt * math.cos(c - w), rt * math.sin(c - w) * 0.8)

        def fr(u):
            return c_space(np.c_[u[:, 0], u[:, 1], C_LEN / 2 - 0.075 + u[:, 2] * 0.8])
        if i in (7,):
            continue
        torn.append(flap("%s_trapo%d" % (name, i), a_, b_, 0.30 + 0.09 * rng.random(), 0.085, mk, root, 0.0, taper=0.75, seed=i + 20, frame=fr, turn=0.9, into=(0.0, 0.0)))
    x, y, z = [], [], []
    T, H = np.meshgrid(np.linspace(0, TAU, 40, endpoint=False), [0.02, 0.45, 0.62, 0.62])
    rad = np.array([0.30, 0.38, 0.375, 0.0])[:, None] * np.ones((1, 40))
    torn.append(mesh_object(name + "_oco", c_space(c_wall(T, H, rad)), grid_faces(4, 40, True), [mat_flat("Oco", HOLLOW, 0.35)], parent=root))
    return whole, torn


SETTLE = -6.0        # the torn drum never stands straight again (degrees)


# ================================================================== stones, shattering

def stone_mesh(kind):
    me = bpy.data.meshes.get("Malha_pedra_" + kind)
    if me:
        return me
    before = set(bpy.data.objects)
    bpy.ops.wm.obj_import(filepath=os.path.join(STONES, "stone_%s.obj" % kind))
    ob = (set(bpy.data.objects) - before).pop()
    me = ob.data
    me.transform(ob.matrix_world.to_3x3().to_4x4())
    bpy.data.objects.remove(ob)
    me.name = "Malha_pedra_" + kind
    me.materials.clear()
    me.materials.append(mat_stone(kind))
    me.use_fake_user = True
    return me


def stone(kind, name, loc, parent=None):
    ob = link(bpy.data.objects.new(name, stone_mesh(kind)))
    ob.location, ob.parent = loc, parent
    return ob


def chunk_meshes(kind):
    """The stone broken in 9 real chunks (cached)."""
    out = [m for m in bpy.data.meshes if m.name.startswith("Lasca_%s_" % kind)]
    if out:
        return out
    raw = mat_flat("Miolo_cinza", "#8b8a84", 0.25) if kind == "scale" else (mat_flat("Miolo_mumia", "#7d2a20", 0.25) if kind == "mummy" else mat_flat("Miolo_calcario", "#c0a57c", 0.25))
    cuts = lambda k: [(-0.17, 0.25), (0.15, -0.2)][k]
    for i in range(3):
        for j in range(3):
            bm = bmesh.new()
            bm.from_mesh(stone_mesh(kind))
            for ax, k in ((0, i), (1, j)):
                for side, c in ((-1, k - 1), (1, k)):
                    if 0 <= c <= 1:
                        o, t = cuts(c)
                        co = Vector((o, 0, 0)) if ax == 0 else Vector((0, 0, o * 1.05))
                        no = (Vector((1, 0.1, t)) if ax == 0 else Vector((-t * 1.3, 0.12, 1))) * side
                        res = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=co, plane_no=no, clear_outer=True)
                        ed = [e for e in res["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
                        try:
                            nf = bmesh.ops.edgeloop_fill(bm, edges=ed)["faces"]
                            for q in nf:
                                q.material_index = 1
                        except Exception:
                            pass
            me = bpy.data.meshes.new("Lasca_%s_%d%d" % (kind, i, j))
            bm.to_mesh(me)
            bm.free()
            me.materials.append(mat_stone(kind))
            me.materials.append(raw)
            me.use_fake_user = True
            out.append(me)
    return out


# ================================================================== animation

def K(ob, path, *kv, idx=-1, interp=None):
    """Keys: K(ob, 'scale', (frame, value), ...); path may be a custom property ("virada") or "key:NAME"."""
    if path.startswith("key:"):
        if not ob.data.shape_keys or path[4:] not in ob.data.shape_keys.key_blocks:
            return
        tgt, attr = ob.data.shape_keys.key_blocks[path[4:]], "value"
    elif path in ("virada", "pulso"):
        tgt, attr = ob, None
    else:
        tgt, attr = ob, path
    for f, v in kv:
        if attr is None:
            ob[path] = float(v)
            ob.keyframe_insert('["%s"]' % path, frame=f)
        else:
            setattr(tgt, attr, v)
            tgt.keyframe_insert(attr, index=idx, frame=f)


def show(ob, *kv):
    for f, v in kv:
        ob.hide_render = ob.hide_viewport = not v
        ob.keyframe_insert("hide_render", frame=f)
        ob.keyframe_insert("hide_viewport", frame=f)


def burst(ob, f0, seed, out=(0, 0, 0), power=1.0, dur=15, base=None):
    """Ballistic piece: flies out of the block, spins, shrinks at the very end."""
    rng = random.Random(seed)
    p = Vector(ob.location) if base is None else Vector(base)
    r0 = Vector(ob.rotation_euler)
    c = Vector(out)
    d = Vector((c.x + rng.uniform(-.1, .1), -0.35 - 0.4 * rng.random(), c.z + rng.uniform(-.05, .2)))
    v = Vector((d.x * 1.7, d.y, d.z * 1.5 + 0.50)) * power
    spin = Vector((rng.uniform(-4, 4), rng.uniform(-5, 5), rng.uniform(-3, 3)))
    for k in range(0, dur + 1, 3):
        t = k / dur
        ob.location = p + v * t + Vector((0, 0, -1.7 * t * t * power))
        ob.rotation_euler = r0 + spin * t
        s = 1.0 if t < 0.55 else max(0.001, 1 - ((t - 0.55) / 0.45) ** 1.5)
        ob.scale = (s, s, s)
        for a in ("location", "rotation_euler", "scale"):
            ob.keyframe_insert(a, frame=f0 + k)


def shatter(kind, name, loc, f0, src, power=1.0, dur=14):
    show(src, (1, True), (f0, False))
    for i, me in enumerate(chunk_meshes(kind)):
        ob = link(bpy.data.objects.new("%s_lasca%d" % (name, i), me))
        c = sum((v.co for v in me.vertices), Vector()) / max(1, len(me.vertices))
        ob.location = loc
        show(ob, (1, False), (f0, True), (f0 + dur, False))
        burst(ob, f0, i * 7 + int(loc[0] * 10), out=c, power=power, dur=dur, base=loc)


def drum(sym, name, loc, t0=14, tb=76, tm=142, animate=True, state=None):
    """Life of one drum: stone until t0, turns in 18 frames, idles with a double beat, is tapped at tb, breaks at tm."""
    root = empty(name, loc)
    whole, torn = build_C(sym, name, root)
    if not animate:
        for ob in (torn if state == "inteiro" else whole):
            bpy.data.objects.remove(ob)
        if state == "rasgado":
            root.rotation_euler = (0, math.radians(SETTLE), 0)
        return root
    st = stone(sym, name + "_pedra", (0, 0, 0), root)
    ts, hit = t0 + 5, tb + 5                                           # swap on the squash; the skin gives way at `hit`
    show(st, (1, True), (ts, False))
    for ob in whole:
        show(ob, (1, False), (ts, True), (hit, False))
        K(ob, "virada", (ts, 0.0), (ts + 11, 1.0))
        K(ob, "key:pedra", (ts, 1.0), (ts + 7, -0.10), (ts + 11, 0.03), (ts + 14, 0.0))
    sq = [(1, (1, 1, 1)), (t0, (1, 1, 1)), (ts, (1.05, 1, 0.88)), (ts + 5, (0.90, 1, 1.10)), (ts + 9, (1.05, 1, 0.96)), (ts + 13, (1, 1, 1))]
    rot = [(1, 0.0), (t0, 0.0), (t0 + 2, -4), (t0 + 4, 4), (ts + 4, -6), (ts + 9, 3), (ts + 13, 0)]
    f = ts + 18
    while f + 18 <= tb:                                               # "tum-tum": two swells, then a rest
        sq += [(f, (1, 1, 1)), (f + 2, (0.95, 1, 0.95)), (f + 4, (1.05, 1, 1.05)), (f + 7, (0.95, 1, 0.95)), (f + 9, (1.07, 1, 1.07)), (f + 14, (1, 1, 1))]
        rot += [(f, 0), (f + 4, -5), (f + 9, 5), (f + 14, 0)]
        for ob in whole:
            K(ob, "key:batida", (f, 0), (f + 2, 0.55), (f + 4, -0.1), (f + 7, 0.75), (f + 9, -0.15), (f + 13, 0))
            K(ob, "pulso", (f, 0), (f + 2, 0.0), (f + 4, 0.6), (f + 7, 0.2), (f + 9, 1.0), (f + 16, 0))
        f += 23
    sq += [(tb, (1, 1, 1)), (tb + 3, (0.86, 1, 0.86)), (hit, (1.13, 1, 1.13)), (hit + 4, (0.94, 1, 0.94)), (hit + 8, (1.02, 1, 1.02)), (hit + 12, (1, 1, 1))]
    s = SETTLE
    rot += [(hit - 1, 0), (hit + 3, s * 1.9), (hit + 7, s * 0.4), (hit + 11, s * 1.15), (hit + 14, s)]
    for ob in whole:
        K(ob, "key:batida", (tb, 0), (tb + 3, 1.0), (hit, 0.0))
        K(ob, "key:estufa", (tb + 3, 0), (hit, 1.0))
        K(ob, "pulso", (tb, 0), (hit, 1.0))
    K(root, "scale", *sq)
    K(root, "rotation_euler", *[(a, (0, math.radians(b), 0)) for a, b in rot])
    for i, ob in enumerate(torn):
        show(ob, (1, False), (hit, True), (tm + 16, False))
        K(ob, "key:fechada", (hit, 1.0), (hit + 4, -0.18), (hit + 8, 0.10), (hit + 12, 0.0), (hit + 26, 0.05), (hit + 40, 0.0))
        if ob.name.endswith("_oco"):
            K(ob, "scale", (tm, (1, 1, 1)), (tm + 8, (0.01, 0.01, 0.01)))
            show(ob, (tm + 8, False))
            continue
        lo, ro = ob.location.copy(), ob.rotation_euler.copy()
        K(ob, "location", (hit, lo * 0.93), (hit + 3, lo * 1.05), (hit + 7, lo))      # what sprang open does it on the hit
        K(ob, "rotation_euler", (hit, (0, 0, 0)), (hit + 3, tuple(1.6 * a for a in ro)), (hit + 7, tuple(ro)))
        ob.location, ob.rotation_euler = lo, ro
        burst(ob, tm, i * 3 + 1, out=(lo.x, 0, lo.z), power=0.95, dur=16)
    K(root, "scale", (tm - 4, (1, 1, 1)), (tm, (0.90, 1, 0.90)), (tm + 3, (1, 1, 1)))
    return root


# ================================================================== scenes

def new_scene(name, w, h):
    old = bpy.data.scenes.get(name)
    if old:
        for ob in list(old.collection.all_objects):
            bpy.data.objects.remove(ob)
        sc = old
    else:
        sc = bpy.data.scenes.new(name)
    bpy.context.window.scene = sc
    SC["col"] = sc.collection
    sc.render.engine = 'BLENDER_EEVEE'
    sc.render.resolution_x, sc.render.resolution_y, sc.render.resolution_percentage = w, h, 100
    sc.render.fps = FPS
    sc.render.image_settings.file_format = 'PNG'
    sc.render.image_settings.color_mode = 'RGB'
    sc.render.image_settings.compression = 15
    sc.eevee.taa_render_samples = 12
    sc.view_settings.view_transform = 'Standard'
    w_ = bpy.data.worlds.get("Ambiente") or bpy.data.worlds.new("Ambiente")
    w_.use_nodes = True
    w_.node_tree.nodes["Background"].inputs[0].default_value = lin("#a59cc4")
    w_.node_tree.nodes["Background"].inputs[1].default_value = 0.85
    sc.world = w_
    L = bpy.data.lights.new(name + "_sol", 'SUN')
    L.energy, L.color, L.angle = 2.9, (1.0, 0.86, 0.70), math.radians(6)
    ob = link(bpy.data.objects.new(name + "_sol", L))
    ob.rotation_euler = Vector((0.42, 0.80, -0.62)).to_track_quat('-Z', 'Y').to_euler()   # from the upper left, in front
    return sc


def camera(sc, width, cx=0.0, cz=0.0, dist=16.0):
    """Long lens straight ahead and a little above, as in the game: the tops of the blocks just show."""
    c = bpy.data.cameras.new(sc.name + "_cam")
    ob = link(bpy.data.objects.new(sc.name + "_cam", c))
    up = 1.3
    ob.location = (cx, -dist, cz + up)
    ob.rotation_euler = (math.pi / 2, 0, 0)
    c.sensor_width = 36.0
    c.sensor_fit = 'HORIZONTAL'
    c.lens = 36.0 * (dist - 0.23) / width
    c.shift_y = -up / width * (dist - 0.23) / (dist - 0.23)
    c.clip_end = 60
    sc.camera = ob


def wall(cx, cz, w, h):
    m = bpy.data.materials.get("Parede")
    if not m:
        m, nt, b = new_mat("Parede")
        nt.links.new(ntex(nt, img_back(), "Pintura"), b.inputs["Base Color"])
    mesh_object(SC["col"].name + "_parede", [(cx - w, 0.55, cz - h), (cx + w, 0.55, cz - h), (cx + w, 0.55, cz + h), (cx - w, 0.55, cz + h)], [(0, 1, 2, 3)], [m],
                uv=[(0, 0), (1, 0), (1, 1), (0, 1)], smooth=False)


END = 168


def build_close():
    sc = new_scene("C_perto", 1200, 440)
    sc.frame_start, sc.frame_end = 1, END
    camera(sc, 4.1)
    wall(0, 0, 3.2, 3.2)
    for i, s in enumerate(("sun", "eye", "scarab")):
        drum(s, "C_" + s, ((i - 1) * 1.32, 0, 0), t0=12 + 3 * i, tb=76 + 3 * i, tm=138 + 3 * i)
    return sc


BOARD = ["sun eye pyramid ankh sun lotus", "eye mummy scale pyramid eye ankh", "ankh scarab DRUM sun scarab pyramid",
         "pyramid lotus sun mummy lotus eye", "sun eye ankh lotus pyramid sun"]


def build_board():
    """6 x 5 corner of the board. The beat breaks 3 negatives (2 red mummies, 1 stone), the columns fall, a swap makes a match."""
    sc = new_scene("C_tabuleiro", 1040, 880)
    sc.frame_start, sc.frame_end = 1, END
    camera(sc, 6.5, cz=0.0)
    wall(0, 0, 4.2, 4.2)
    t0, tb, tm = 12, 72, 140
    hit, fall, swap = tb + 5, tb + 20, tm - 16
    pos = lambda r, c: Vector((c - 2.5, 0, 2.0 - r))
    grid = [row.split() for row in BOARD]
    for r in range(5):
        for c in range(6):
            k, nm, p = grid[r][c], "C_t%d%d" % (r, c), pos(r, c)
            if k == "DRUM":
                drum("scarab", "C_tambor", p, t0, tb, tm)
                continue
            ob = stone(k, nm, p)
            d = Vector((p.x - pos(2, 2).x, 0, p.z - pos(2, 2).z))
            L = d.length
            fh = hit + round((L - 1) * 2.2)
            if k in ("mummy", "scale"):
                K(ob, "scale", (hit - 1, (1, 1, 1)), (hit + 2, (1.1, 1, 0.9)))
                shatter(k, nm, p, hit + 2, ob)
                continue
            push = d.normalized() * 0.15 * math.exp(-0.45 * (L - 1))                   # the beat passes through the stones
            K(ob, "location", (fh, p), (fh + 3, p + push), (fh + 7, p - push * 0.25), (fh + 11, p))
            K(ob, "scale", (fh, (1, 1, 1)), (fh + 3, (0.95, 1, 0.95)), (fh + 9, (1, 1, 1)))
            q = p.copy()

            def drop(f, rows):
                a = q.copy()
                q.z -= rows
                K(ob, "location", (f, a), (f + 3, a + Vector((0, 0, -0.18 * rows))), (f + 7, q.copy()), (f + 9, q + Vector((0, 0, 0.05))), (f + 11, q.copy()))
            if (r, c) in ((0, 1), (0, 2), (0, 3), (1, 3), (2, 3)):
                drop(fall, 1)
            if (r, c) in ((1, 3), (2, 4)):
                a = q.copy()
                q.x += 1 if c == 3 else -1
                mid = (a + q) / 2 + Vector((0, 0.24 if c == 3 else -0.34, 0))                # one passes in front of the other
                K(ob, "location", (swap, a), (swap + 4, mid), (swap + 8, q.copy()))
            if (r, c) in ((2, 1), (2, 4)):
                shatter("scarab", nm, q.copy(), tm, ob)
            if (r, c) in ((0, 1), (0, 2), (0, 3)):
                drop(tm + 12, 1)
    return sc


def build_sheet():
    """Every symbol: rows normal / whole / torn."""
    sc = new_scene("leitura", 520, 260)
    sc.frame_start = sc.frame_end = 1
    camera(sc, 6.5, cz=0.0)
    wall(0, 0, 4.2, 4.2)
    for c, s in enumerate(SYMS):
        x = c - 2.5
        stone(s, "ref_" + s, (x, 0, 1))
        for k, st in enumerate(("inteiro", "rasgado")):
            drum(s, "L_C_%s_%s" % (st, s), (x, 0, -k), animate=False, state=st)
    return sc


def render_range(scene, f0, f1, out, scale=100, samples=12):
    sc = bpy.data.scenes[scene]
    bpy.context.window.scene = sc
    sc.render.resolution_percentage, sc.eevee.taa_render_samples = scale, samples
    os.makedirs(out, exist_ok=True)
    sc.render.filepath = os.path.join(out, "f")
    keep = sc.frame_start, sc.frame_end
    sc.frame_start, sc.frame_end = f0, f1
    bpy.ops.render.render(animation=True, scene=scene)
    sc.frame_start, sc.frame_end = keep


def save_blend(path=None):
    path = path or os.path.join(OUT, "bloco-tambor-3-opcoes.blend")
    os.makedirs(os.path.dirname(path), exist_ok=True)
    bpy.context.preferences.filepaths.save_version = 0
    bpy.ops.wm.save_as_mainfile(filepath=path, compress=True, copy=True)


def build_zoom(sym="ankh"):
    """Work view: whole and torn, large."""
    sc = new_scene("zoom", 420, 840)
    sc.frame_start = sc.frame_end = 1
    camera(sc, 1.15)
    wall(0, 0, 3.2, 3.2)
    drum(sym, "Z_C_i", (0, 0, 0.56), animate=False, state="inteiro")
    drum(sym, "Z_C_r", (0, 0, -0.56), animate=False, state="rasgado")
    return sc
