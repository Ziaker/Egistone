"""Spell Vessel block (shop card): turns the baked maps of a symbol stone into a fired-clay seal, one set per spell.
A round seal pressed in terracotta, its field glazed with the colour of the symbol the block matches with, and the emblem of
the spell carved in it. The emblems of Ra are the symbols themselves; those of Anubis are the pencil glyphs of his spell
cards (game_3d._hudb_glyph), so a small cartouche on the rim carries the symbol.
  python tools/art/vessel_stones.py        -> assets/art/stones/vessel_<spell>_{albedo,normal,fx}.png
"""
import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage as nd

D = "assets/art/stones/"
N = 512
SPELLS = {"line_cut": "scarab", "sun_beam": "sun", "divine_light": "pyramid", "light_burst": "eye",
          "mummy_path": "scarab", "linen_wrap": "lotus", "ankh_return": "ankh", "duat_flames": "eye"}
SS = 4


def ring(cx, cy, rx, ry, a0=0.0, a1=2 * np.pi, n=40):
    return [(cx + np.cos(a) * rx, cy + np.sin(a) * ry) for a in np.linspace(a0, a1, n)]


def qc(a, b, c, n=12):
    return [((1 - t) ** 2 * a[0] + 2 * (1 - t) * t * b[0] + t * t * c[0], (1 - t) ** 2 * a[1] + 2 * (1 - t) * t * b[1] + t * t * c[1])
            for t in np.linspace(0, 1, n)]


GLYPHS = {
    "mummy_path": [ring(20, 12, 7, 7, np.pi, 2 * np.pi) + ring(20, 28, 7, 7, 0, np.pi) + [(13, 12)],
                   [(13, 18.5), (27, 15.5)], [(13, 25), (27, 22)], [(13, 31), (27, 28)], [(16.4, 11.6), (18.6, 11.6)], [(21.6, 11.6), (23.8, 11.6)]],
    "linen_wrap": [ring(9, 20, 8, 8), ring(20, 20, 8, 8), ring(31, 20, 8, 8)],
    "ankh_return": [ring(20, 13, 6.5, 9), [(20, 22), (20, 36)], [(9, 25), (31, 25)]],
    "duat_flames": [[(20, 7), (20, 34)], [(11, 35), (29, 35)], [(5, 15), (35, 15)], [(8, 15), (8, 22)], [(32, 15), (32, 22)],
                    qc((2, 22), (8, 30), (14, 22)), [(2, 22), (14, 22)], qc((26, 22), (32, 30), (38, 22)), [(26, 22), (38, 22)]],
}
SIZE = {"mummy_path": 1.04, "linen_wrap": 1.34, "ankh_return": 1.12, "duat_flames": 1.16}   # emblem, in seal radii


def stroke_mask(gl, cx, cy, size, w):
    im = Image.new("L", (N * SS, N * SS))
    d = ImageDraw.Draw(im)
    pts = np.array([p for st in gl for p in st])
    lo, hi = pts.min(0), pts.max(0)
    k = size / max(hi - lo)
    mid = (lo + hi) / 2
    r = w * SS / 2
    for st in gl:
        q = [((cx + (x - mid[0]) * k) * SS, (cy + (y - mid[1]) * k) * SS) for x, y in st]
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
        dy = 0.0 if spell == "ankh_return" else -0.20 * R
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
    out = out * (1 - edge[..., None]) + np.array([0.80, 0.47, 0.26]) * edge[..., None]
    glyph = np.clip(em + small, 0, 1)[..., None]
    out = out * (1 - glyph) + col_glyph * (0.94 + 0.1 * (g1 - 0.5)) * glyph
    ao = 1 - 0.9 * np.clip(nd.gaussian_filter(glyph[..., 0], 5) - glyph[..., 0], 0, 1) - 0.35 * np.exp(-((rad_l - 0.80) / 0.045) ** 2)
    ao = np.clip(ao, 0.25, 1)
    out = np.clip(out * (0.55 + 0.45 * ao[..., None]), 0, 1)
    out[~solid] = 0
    fo = np.stack([glyph[..., 0], f[..., 0], ao], 2)
    fo[~solid] = fx[~solid]
    for k, a in (("albedo", out), ("normal", normal), ("fx", fo)):
        Image.fromarray((np.clip(a, 0, 1) * 255 + 0.5).astype("uint8")).save(f"{D}vessel_{spell}_{k}.png", optimize=True)
    print(spell, sym, "face", x0, x1, y0, y1)
