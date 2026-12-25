"""Spell Vessel block (shop card): turns the baked maps of a symbol stone into a fired-clay seal, one set per spell.
A round seal pressed in terracotta, its field glazed with the colour of the symbol the block matches with, and the emblem of
the spell carved in it. The emblems of Ra are the symbols themselves; those of Anubis are the pencil glyphs of his spell
cards (game_3d._hudb_glyph), so a small cartouche on the rim carries the symbol. Set's have the cartouche too, and say what each spell does:
  copy_beat    a block and its four copies on the diagonals, tied in an X
  drumming     his own mallet (full_set.webp: round head tied at the neck, thick stick) on a small drum with the zigzag of his
  drum_block   the War Barrel the block turns into (tools/art/drum_block_blender.py; Met 24.2.15): lipped skin, zigzag, staves
  rhythm       two joined notes whose heads are blocks: the blocks tapped in time
Horus's are of the same kind:
  pull_strings two blocks hung from a crossbar by strings that cross: they change places
  free_strings a block with an arrow to each of the four sides
  set_puppet   the head of his puppet of Set (portrait_horus.png), on its strings
  taut_string  two blocks tied by one string drawn tight through both
  python tools/art/vessel_stones.py [spell ...]   -> assets/art/stones/vessel_<spell>_{albedo,normal,fx}.png (none = all of them)
"""
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

D = "assets/art/stones/"
N = 512
SPELLS = {"line_cut": "scarab", "sun_beam": "sun", "divine_light": "pyramid", "light_burst": "eye",
          "mummy_path": "scarab", "linen_wrap": "lotus", "ankh_return": "ankh", "duat_flames": "eye",
          "copy_beat": "pyramid", "drumming": "lotus", "drum_block": "scarab", "rhythm": "eye",
          "pull_strings": "ankh", "free_strings": "pyramid", "set_puppet": "sun", "taut_string": "eye"}   # the order feeds the noise: add at the end
SS = 4


def ring(cx, cy, rx, ry, a0=0.0, a1=2 * np.pi, n=40):
    return [(cx + np.cos(a) * rx, cy + np.sin(a) * ry) for a in np.linspace(a0, a1, n)]


def qc(a, b, c, n=12):
    return [((1 - t) ** 2 * a[0] + 2 * (1 - t) * t * b[0] + t * t * c[0], (1 - t) ** 2 * a[1] + 2 * (1 - t) * t * b[1] + t * t * c[1])
            for t in np.linspace(0, 1, n)]


# Set's emblems are solid figures with lines cut out of them: ("fill" | "line" | "cut", points, width in glyph units), drawn in order.
def tile(cx, cy, s, turn=0.0, r=1.4):
    """A block seen from the front: a square of side `s` with soft corners."""
    h = s / 2 - r
    pts = [p for k, (sx, sy) in enumerate([(1, 1), (-1, 1), (-1, -1), (1, -1)])
           for p in ring(cx + sx * h, cy + sy * h, r, r, k * np.pi / 2, (k + 1) * np.pi / 2, 8)]
    c, z = np.cos(turn), np.sin(turn)
    return ("fill", [(cx + (x - cx) * c - (y - cy) * z, cy + (x - cx) * z + (y - cy) * c) for x, y in pts], 0)


def copy_glyph():
    o = 15.0      # far enough from each other for the ties to be seen: closer, the five squares read as a chequered board
    return [("line", [(20 - o, 20 - o), (20 + o, 20 + o)], 4.2), ("line", [(20 + o, 20 - o), (20 - o, 20 + o)], 4.2), tile(20, 20, 12.0)] \
        + [tile(20 + a * o, 20 + b * o, 9.6) for a in (-1, 1) for b in (-1, 1)]


def mallet_glyph():
    x, y, w, h, body = 18.0, 23.0, 14.0, 4.0, 12.0                      # the drum: middle of its skin, half its width, the skin seen from low, height
    side = [(x - w, y), (x - w, y + body)] + ring(x, y + body, w, h, np.pi, 0, 16) + [(x + w, y)]
    front = lambda t: h * np.sqrt(max(0.0, 1 - t * t))                 # how much lower its front is than its sides
    zig = [(x + w * t, y + body * 0.55 + front(t) + (2.6 if k % 2 else -2.6)) for k, t in enumerate(np.linspace(-1, 1, 7))]
    drum = [("fill", side, 0), ("fill", ring(x, y, w, h), 0), ("cut", ring(x, y + 1.5, w + 0.6, h, np.pi + 0.05, -0.05, 24), 1.7), ("cut", zig, 2.4)]
    c, r, w, d = np.array([15.5, 13.2]), 7.0, 4.4, np.array([np.cos(-0.45), np.sin(-0.45)])
    n = np.array([-d[1], d[0]])
    at = lambda a, b: tuple(c + d * a + n * b)
    head = [("fill", ring(*c, r, r), 0), ("fill", [at(r * 0.55, -r * 0.78), at(r * 1.45, -w * 0.8), at(r * 1.45, w * 0.8), at(r * 0.55, r * 0.78)], 0)]
    apart = [("cut", p + [p[0]], 3.4) for _, p, _w in head]
    return drum + apart + [("line", [at(r, 0), at(21.5, 0)], w)] + head + [("cut", [at(r * 0.98, -r), at(r * 1.12, 0), at(r * 0.98, r)], 1.9)]


def barrel_glyph():
    top, bot = 10.0, 32.5
    wide = lambda t: 14.0 + 3.2 * np.sin(np.pi * t) - 1.2 * t      # half its width, `t` down the staves
    at = lambda t, x: (20 + x * wide(t), top + 3 + (bot - top - 3) * t + 4.0 * np.sqrt(max(0.0, 1 - x * x)))
    ts = np.linspace(0, 1, 16)
    body = [at(t, 1.0) for t in ts] + ring(20, bot, wide(1), 4.0, 0, np.pi, 16) + [at(t, -1.0) for t in ts[::-1]]
    return [("fill", body, 0), ("fill", ring(20, top, 16.0, 5.2), 0), ("cut", ring(20, top + 1.6, 16.6, 5.2, -0.07, np.pi + 0.07, 30), 1.8),
        ("cut", [at(0.36 + (-0.13 if i % 2 else 0.13), -1.08 + 2.16 * i / 6) for i in range(7)], 2.3),
        ("cut", [at(0.68, x) for x in np.linspace(-1.05, 1.05, 24)], 1.8)] \
        + [("cut", [at(t, x) for t in np.linspace(0.68, 1.15, 5)], 1.6) for x in (-0.45, 0.0, 0.45)]


def notes_glyph():
    s, out, xs = 11.6, [], []
    for hx, hy, top in ((8.2, 31.0, 11.0), (26.6, 28.0, 7.0)):
        xs.append(hx + s * 0.5 - 1.0)
        out += [tile(hx, hy, s, -0.20), ("line", [(xs[-1], hy - 3.0), (xs[-1], top)], 3.1)]
    return out + [("fill", [(xs[0] - 1.55, 7.6), (xs[1] + 1.55, 3.6), (xs[1] + 1.55, 11.0), (xs[0] - 1.55, 15.0)], 0)]


# Horus's emblems, in the same solid figures as Set's.
def swap_glyph():
    """Two blocks hung from a crossbar by strings that cross: each one is pulled to the place of the other."""
    return [("line", [(6, 6), (34, 6)], 4.6), ("fill", ring(20, 6, 4.0, 4.0), 0), ("line", [(9, 8), (30, 24)], 2.5), ("cut", [(17, 19), (24, 11)], 5.6),
        ("line", [(31, 8), (10, 24)], 2.5), tile(9.5, 29.0, 14.0, -0.12), tile(30.5, 29.0, 14.0, 0.12)]


def free_glyph():
    """A block loose on its strings, with an arrow to each side it may go."""
    out = [tile(20, 20, 13.0)]
    for x, y in ((1, 0), (-1, 0), (0, 1), (0, -1)):
        at = lambda a, b: (20 + x * a - y * b, 20 + y * a + x * b)
        out += [("line", [at(9.0, 0), at(14.5, 0)], 2.8), ("fill", [at(12.6, -5.0), at(20.0, 0), at(12.6, 5.0)], 0)]
    return out


def puppet_glyph():
    """Head of the puppet of Set (portrait_horus.png): two tall square ears that open like a V, a snout bent down to a point, a slanted eye,
    and the strings it hangs from."""
    head = qc((7.0, 31), (9.0, 19.0), (18, 18.5)) + qc((18, 18.5), (28, 19.0), (39.0, 30.0)) + qc((39.0, 30.0), (30, 30.6), (22.0, 32.6)) \
        + [(20.0, 39.0), (12.5, 39.0), (12.0, 33.0)]
    return [("fill", head, 0), ("fill", [(10.4, 23), (3.0, 6.0), (10.6, 3.4), (15.4, 20)], 0), ("fill", [(16.6, 20), (15.8, 2.6), (23.8, 2.6), (22.2, 21)], 0),
        ("cut", [(13.2, 3.0), (15.9, 17.6)], 2.0), ("cut", [(18.4, 24.2), (23.6, 26.2)], 2.3),
        ("line", [(6.6, 6.0), (6.6, -3.0)], 1.8), ("line", [(19.8, 4.0), (19.8, -3.0)], 1.8), ("line", [(34.0, 26.0), (34.0, -3.0)], 1.8), ("line", [(3.4, -3.0), (37.2, -3.0)], 3.6)]


def taut_glyph():
    """Two blocks tied by one string drawn tight: it goes in by a groove, right through both, and ends in a knot on the far side of each."""
    a, b = np.array([8.5, 26.0]), np.array([31.5, 14.0])
    d = (b - a) / np.hypot(*(b - a))
    far = [tuple(a - d * 13.2), tuple(b + d * 13.2)]
    return [tile(*a, 15.0), tile(*b, 15.0), ("cut", far, 4.8), ("line", far, 2.4), ("fill", ring(*far[0], 2.9, 2.9), 0), ("fill", ring(*far[1], 2.9, 2.9), 0)]


GLYPHS = {
    "mummy_path": [ring(20, 12, 7, 7, np.pi, 2 * np.pi) + ring(20, 28, 7, 7, 0, np.pi) + [(13, 12)],
                   [(13, 18.5), (27, 15.5)], [(13, 25), (27, 22)], [(13, 31), (27, 28)], [(16.4, 11.6), (18.6, 11.6)], [(21.6, 11.6), (23.8, 11.6)]],
    "linen_wrap": [ring(9, 20, 8, 8), ring(20, 20, 8, 8), ring(31, 20, 8, 8)],
    "ankh_return": [ring(20, 13, 6.5, 9), [(20, 22), (20, 36)], [(9, 25), (31, 25)]],
    "duat_flames": [[(20, 7), (20, 34)], [(11, 35), (29, 35)], [(5, 15), (35, 15)], [(8, 15), (8, 22)], [(32, 15), (32, 22)],
                    qc((2, 22), (8, 30), (14, 22)), [(2, 22), (14, 22)], qc((26, 22), (32, 30), (38, 22)), [(26, 22), (38, 22)]],
    "copy_beat": copy_glyph(), "drumming": mallet_glyph(), "drum_block": barrel_glyph(), "rhythm": notes_glyph(),
    "pull_strings": swap_glyph(), "free_strings": free_glyph(), "set_puppet": puppet_glyph(), "taut_string": taut_glyph(),
}
SIZE = {"mummy_path": 1.04, "linen_wrap": 1.34, "ankh_return": 1.12, "duat_flames": 1.16,   # emblem, in seal radii
        "copy_beat": 0.92, "drumming": 1.14, "drum_block": 1.08, "rhythm": 1.00,
        "pull_strings": 1.02, "free_strings": 1.10, "set_puppet": 1.02, "taut_string": 1.24}
RISE = {"ankh_return": 0.0, "copy_beat": 0.19, "drumming": 0.19, "drum_block": 0.17, "rhythm": 0.17,
        "pull_strings": 0.19, "free_strings": 0.19, "set_puppet": 0.15, "taut_string": 0.19}   # how far above the middle (0.20)
# How much of the spell's warmth burns inside the carving (red channel, 1 = all). A dark blue figure on a light field turns the grey of the
# field under it, so it keeps a trace of it, and the carving is bare clay paint, with no glaze to shine (green channel). The pyramid of divine_light and the rings of linen_wrap have the same trouble and were left as they are.
HEAT = {"copy_beat": 0.08, "drumming": 0.08, "free_strings": 0.08}
EDGE = {"copy_beat": (0.33, 0.13, 0.08), "free_strings": (0.33, 0.13, 0.08)}      # border of the cartouche: the fired clay of the others is lost on the yellow of the pyramid


def stroke_mask(gl, cx, cy, size, w):
    im = Image.new("L", (N * SS, N * SS))
    d = ImageDraw.Draw(im)
    pts = np.array([p for st in gl for p in (st[1] if isinstance(st, tuple) else st)])
    lo, hi = pts.min(0), pts.max(0)
    k = size / max(hi - lo)
    mid = (lo + hi) / 2
    r = w * SS / 2
    for st in gl:
        kind, st, wide = st if isinstance(st, tuple) else ("line", st, None)
        q = [((cx + (x - mid[0]) * k) * SS, (cy + (y - mid[1]) * k) * SS) for x, y in st]
        if kind == "fill":
            d.polygon(q, fill=255)
            continue
        if wide is not None:
            tone, rr = 0 if kind == "cut" else 255, wide * k * SS / 2
            d.line(q, fill=tone, width=int(2 * rr), joint="curve")
            for x, y in q:
                d.ellipse((x - rr, y - rr, x + rr, y + rr), fill=tone)
            continue
        d.line(q, fill=255, width=int(w * SS), joint="curve")
        for x, y in q:
            d.ellipse((x - r, y - r, x + r, y + r), fill=255)
    return np.asarray(im.resize((N, N), Image.LANCZOS), float) / 255


def noise(scale, seed):
    z = nd.gaussian_filter(np.random.default_rng(seed).standard_normal((N, N)), scale, mode="wrap")
    return (z - z.min()) / (z.max() - z.min())


def load(n, k):
    return np.asarray(Image.open(f"{D}stone_{n}_{k}.png").convert("RGB"), float) / 255


def scaled(mask, k, cx, cy, tx, ty):
    """The glyph mask, `k` times its size, moved from (cx, cy) to (tx, ty)."""
    m = nd.gaussian_filter(mask, 0.35 / k)
    return nd.affine_transform(m, [1 / k, 1 / k], offset=[cy - ty / k, cx - tx / k], order=1, cval=0)


def slope(h, amp):
    gy, gx = np.gradient(h)
    return -gx * amp, gy * amp      # OpenGL: green looks up


yy, xx = np.mgrid[0:N, 0:N].astype(float)
for si, (spell, sym) in enumerate(SPELLS.items()):
    if sys.argv[1:] and spell not in sys.argv[1:]:
        continue
    al, nm, fx = load(sym, "albedo"), load(sym, "normal"), load(sym, "fx")
    solid = al.max(2) > 0.02
    face = (fx[..., 1] > 0.5) | (fx[..., 0] > 0.5)
    g0 = fx[..., 0]
    if si == 0:
        # the convention of the baked normals, read from the carved glyph itself (it is lower than the face)
        ax, ay = slope(-nd.gaussian_filter(g0, 1.0), 1.0)
        print("normal sign x", np.sign((ax * (nm[..., 0] - 0.5))[face].sum()), "y", np.sign((ay * (nm[..., 1] - 0.5))[face].sum()))
    ys, xs = np.where(nd.binary_opening(face, iterations=6))
    x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
    cx, cy, R = (x0 + x1) / 2, (y0 + y1) / 2, min(x1 - x0, y1 - y0) * 0.485
    rad = np.hypot(xx - cx, yy - cy) / R
    ang = np.arctan2(yy - cy, xx - cx)
    lump = noise(16, si + 3) - 0.5
    rad_l = rad + lump * 0.05
    field = 1 - nd.gaussian_filter((rad_l > 0.82).astype(float), 1.0)
    rim = np.exp(-((rad_l - 0.90) / 0.055) ** 2)
    # masks: the emblem, and the cartouche with the symbol when the emblem is another figure
    col_glyph = np.median(al[g0 > 0.9], 0)
    col_field = np.median(al[(fx[..., 1] > 0.9) & (g0 < 0.05)], 0)
    cart, edge, small = np.zeros((N, N)), np.zeros((N, N)), np.zeros((N, N))
    if spell in GLYPHS:
        dy = -RISE.get(spell, 0.20) * R
        em = stroke_mask(GLYPHS[spell], cx, cy + dy, SIZE[spell] * R, R * 0.115)
        if spell != "ankh_return":
            ccy, rx, ry = cy + R * 0.69, R * 0.38, R * 0.28
            q = ((xx - cx) / rx) ** 4 + ((yy - ccy) / ry) ** 4
            cart = nd.gaussian_filter((q < 1).astype(float), 1.0)
            edge = nd.gaussian_filter(((q < 1.5) & (q >= 1)).astype(float), 1.0)
            small = np.clip((scaled(g0, 0.36, cx, cy, cx, ccy) - 0.3) * 3.0, 0, 1) * cart
            em = em * (1 - np.clip(cart + edge, 0, 1))
    else:
        em = np.clip((scaled(g0, 0.72 if sym == "pyramid" else 0.80, cx, cy, cx, cy) - 0.35) * 3.0, 0, 1)
    # relief: a roped rim, a sunken field, the carving
    twist = 0.5 + 0.5 * np.sin(ang * 26 + rad * 14)
    h = 13.0 * rim * (0.65 + 0.35 * twist) - 4.0 * field * (1 - cart) + 3.4 * edge
    h -= 6.0 * nd.gaussian_filter(em, 1.6) + 3.0 * nd.gaussian_filter(small, 0.9)
    h += 2.6 * lump * nd.gaussian_filter(face.astype(float), 3)
    hx, hy = slope(nd.gaussian_filter(h, 0.7), 0.42)
    inside = nd.gaussian_filter((rad < 1.0).astype(float), 3.0)
    nx = (nm[..., 0] * 2 - 1) * (1 - inside) + hx
    ny = (nm[..., 1] * 2 - 1) * (1 - inside) + hy
    ln = np.sqrt(nx ** 2 + ny ** 2 + 1.0)
    normal = np.stack([nx / ln, ny / ln, 1.0 / ln], 2) * 0.5 + 0.5
    normal[~solid] = nm[~solid]
    # colour: terracotta with soot from the kiln, a crackled glaze in the field
    g1, g2 = noise(2.2, si + 40)[..., None], noise(22, si + 60)[..., None]
    t = np.clip(0.55 * g2 + 0.45 * g1, 0, 1)
    clay = np.array([0.56, 0.27, 0.13]) * (1 - t) + np.array([0.83, 0.49, 0.27]) * t
    soot = np.clip((noise(26, si + 80) - 0.60) * 3.2, 0, 1)[..., None] * (1 - inside[..., None] * 0.7)
    clay = clay * (1 - 0.55 * soot)
    crackle = np.exp(-((noise(9, si + 7) - 0.5) / 0.006) ** 2)[..., None]
    glaze = col_field * (0.90 + 0.22 * (g2 - 0.5) + 0.10 * (g1 - 0.5)) * (1 - 0.30 * crackle)
    f = np.clip(field + cart, 0, 1)[..., None]
    out = clay * (1 - f) + glaze * f
    out = out * (1 - edge[..., None]) + np.array(EDGE.get(spell, (0.80, 0.47, 0.26))) * edge[..., None]
    glyph = np.clip(em + small, 0, 1)[..., None]
    out = out * (1 - glyph) + col_glyph * (0.94 + 0.1 * (g1 - 0.5)) * glyph
    ao = 1 - 0.9 * np.clip(nd.gaussian_filter(glyph[..., 0], 5) - glyph[..., 0], 0, 1) - 0.35 * np.exp(-((rad_l - 0.80) / 0.045) ** 2)
    ao = np.clip(ao, 0.25, 1)
    out = np.clip(out * (0.55 + 0.45 * ao[..., None]), 0, 1)
    out[~solid] = 0
    cold = 1 - HEAT.get(spell, 1.0)
    fo = np.stack([glyph[..., 0] * (1 - cold), f[..., 0] * (1 - glyph[..., 0] * cold), ao], 2)
    fo[~solid] = fx[~solid]
    for k, a in (("albedo", out), ("normal", normal), ("fx", fo)):
        Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype("uint8")).save(f"{D}vessel_{spell}_{k}.png", optimize=True)
    print(spell, sym, "face", x0, x1, y0, y1)
