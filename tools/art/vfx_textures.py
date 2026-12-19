"""Grayscale VFX textures for Ra's spells, generated in Blender (bpy image IO + numpy). Every texture is a mask
that the master VFX shader colours through a gradient map, so one texture serves many effects.

- vfx_streak: tileable fbm stretched along V (beam bodies, scrolled along their length)
- vfx_erosion: tileable cloudy fbm (alpha erosion: effects eat away along it as they dissipate)
- vfx_ring: shockwave ring with a jagged inner edge
- vfx_spark: soft dot with a hot centre (particles)
- vfx_flare: anamorphic flare (impact frame at the origin of a beam)
- vfx_sun_circle: Ra's summoning circle: Aten rays, a band of the six glyphs, sun sign in the middle

Run inside Blender: exec(open(path).read()); build_all().
"""
import math
import os

import bpy
import numpy as np

ROOT = r"C:/Users/zerke/OneDrive/Área de Trabalho/Z/Egistone"
OUT = ROOT + "/assets/art/vfx"
GLYPHS = ROOT + "/tools/art/stones"


def save(name, arr):
    os.makedirs(OUT, exist_ok=True)
    arr = np.flipud(np.clip(arr, 0, 1))
    h, w = arr.shape
    img = bpy.data.images.new(name, w, h, alpha=True)
    # RGB and alpha both carry the mask: shaders read .r, alpha-blended particles read the alpha
    img.pixels.foreach_set(np.stack([arr] * 4, -1).astype(np.float32).ravel())
    img.filepath_raw = os.path.join(OUT, name + ".png")
    img.file_format = "PNG"
    img.save()
    bpy.data.images.remove(img)


def pnoise(n, cx, cy, seed):
    """Periodic value noise: cx x cy lattice cells across the tile."""
    r = np.random.default_rng(seed).random((cy, cx))
    y, x = np.mgrid[0:n, 0:n]
    fx = x / n * cx
    fy = y / n * cy
    ix = np.floor(fx).astype(int)
    iy = np.floor(fy).astype(int)
    tx = fx - ix
    ty = fy - iy
    tx = tx * tx * (3 - 2 * tx)
    ty = ty * ty * (3 - 2 * ty)
    a = r[iy % cy, ix % cx]
    b = r[iy % cy, (ix + 1) % cx]
    c = r[(iy + 1) % cy, ix % cx]
    d = r[(iy + 1) % cy, (ix + 1) % cx]
    return (a * (1 - tx) + b * tx) * (1 - ty) + (c * (1 - tx) + d * tx) * ty


def fbm(n, cx, cy, octaves, seed, gain=0.5):
    s = np.zeros((n, n))
    a = 1.0
    t = 0.0
    for o in range(octaves):
        s += a * pnoise(n, cx * 2 ** o, cy * 2 ** o, seed + o)
        t += a
        a *= gain
    s /= t
    return (s - s.min()) / (s.max() - s.min())


def polar(n):
    y, x = (np.mgrid[0:n, 0:n] + 0.5) / n * 2 - 1
    y = -y
    return x, y, np.sqrt(x * x + y * y), np.arctan2(y, x)


def load_glyph(name):
    im = bpy.data.images.load(os.path.join(GLYPHS, f"glyph_{name}.png"))
    w, h = im.size
    a = np.array(im.pixels[:], np.float32).reshape(h, w, 4)
    bpy.data.images.remove(im)
    g = a[:, :, 0] if a[:, :, 0].max() > 0 else a[:, :, 3]
    return np.flipud(g)          # row 0 = top


def sun_circle(n=512):
    x, y, r, ang = polar(n)

    def ring(rad, w):
        return np.clip(1 - np.abs(r - rad) / w, 0, 1)

    m = np.zeros((n, n))
    for rad, w in ((0.965, 0.012), (0.9, 0.008), (0.69, 0.01), (0.64, 0.006), (0.24, 0.035)):
        m = np.maximum(m, ring(rad, w))
    order = ["sun", "ankh", "eye", "lotus", "pyramid", "scarab"] * 2
    gl = {k: load_glyph(k) for k in set(order)}
    k_n = len(order)
    slot = np.floor((ang + math.pi) / (2 * math.pi) * k_n).astype(int) % k_n
    centre = (slot + 0.5) / k_n * 2 * math.pi - math.pi
    da = (ang - centre + math.pi) % (2 * math.pi) - math.pi
    u = da * 0.795 / 0.12
    v = (r - 0.795) / 0.1
    for k, name in enumerate(order):
        g = gl[name]
        size = g.shape[0]
        sel = (slot == k) & (np.abs(u) < 1) & (np.abs(v) < 1)
        gi = np.clip(((1 - (v[sel] + 1) / 2) * (size - 1)).astype(int), 0, size - 1)
        gj = np.clip(((-u[sel] + 1) / 2 * (size - 1)).astype(int), 0, size - 1)
        m[sel] = np.maximum(m[sel], g[gi, gj])
    rays = 24
    ra = ((ang + math.pi) / (2 * math.pi) * rays) % 1.0
    w = 0.07 * (1 - (r - 0.3) / 0.3 * 0.6)
    m = np.maximum(m, np.clip(1 - np.abs(ra - 0.5) / w, 0, 1) * ((r > 0.3) & (r < 0.6)))
    m = np.maximum(m, np.exp(-((ra - 0.5) ** 2) / 0.003 - ((r - 0.6) ** 2) / 0.0005))
    m = np.maximum(m, np.clip(1 - r / 0.07, 0, 1))
    return m


def build_all():
    n = 256
    streak = fbm(n, 8, 1, 5, 11)
    save("vfx_streak", np.clip((streak - 0.25) / 0.6, 0, 1) ** 1.3)
    save("vfx_erosion", fbm(n, 4, 4, 6, 21))
    x, y, r, ang = polar(n)
    jag = 0.06 * np.sin(ang * 23) + 0.04 * np.sin(ang * 41 + 1.3)
    ring = np.clip(1 - np.abs(r - 0.78) / 0.07, 0, 1) ** 1.5 + np.clip((r - (0.55 + jag)) / 0.2, 0, 1) * (r < 0.78) * 0.6
    save("vfx_ring", ring * (r < 0.92))
    save("vfx_spark", np.exp(-(r / 0.35) ** 2) + 0.6 * np.exp(-(r / 0.08) ** 2))
    fl = (np.exp(-(y / 0.035) ** 2) * np.exp(-np.abs(x) / 0.45) + 0.5 * np.exp(-(x / 0.03) ** 2) * np.exp(-np.abs(y) / 0.25)
          + np.exp(-(r / 0.12) ** 2))
    save("vfx_flare", fl)
    save("vfx_sun_circle", sun_circle())
    # slash crescent: bowed toward +y, hot on the outer edge, tapering to points (impact shape of the line cut)
    ys, xs = np.mgrid[0:256, 0:256]
    xs = (xs + 0.5) / 256 * 2 - 1
    ys = -((ys + 0.5) / 256 * 2 - 1)
    d1 = np.sqrt(xs ** 2 + (ys + 0.55) ** 2)            # outer circle, centre below
    d2 = np.sqrt(xs ** 2 + (ys + 0.95) ** 2)            # inner circle, lower: carves the crescent
    outer = np.clip((1.0 - d1) / 0.05, 0, 1)
    inner = np.clip((d2 - 1.0) / 0.05, 0, 1)
    cres = outer * inner
    edge = np.clip(1.0 - np.abs(d1 - 0.93) / 0.28, 0, 1)
    save("vfx_slash", np.clip(cres * (0.35 + 0.65 * edge ** 1.2), 0, 1))
    # solid sun disc: crisp rim, hotter toward the centre (the beam's rounded source)
    xd, yd, rd, ad = polar(256)
    disc = np.clip((0.97 - rd) / 0.04, 0, 1) * (0.62 + 0.38 * np.clip(1 - rd, 0, 1) ** 0.6)
    save("vfx_disc", disc)
