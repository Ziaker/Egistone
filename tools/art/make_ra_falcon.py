"""Falcon of Ra's fourth curse (GDD 8.4), cut from a real piece that the game already carries: the pectoral of Sithathoryunet
(The Met 16.1.3a, CC0; assets/art/curiosidades/peitoral.png). The falcon on its right side gives the head, the scale feathers
of the body, one wing and the tail; the wing is laid flat so that the game can open and beat it.

Output: assets/art/vfx/ra_falcon_body.png and ra_falcon_wing.png. R = tone (0 outline, 0.25 lapis, 0.55 turquoise and
carnelian, 1 gold wire), A = shape. scripts/fx/ra_falcon.gdshader paints the tones as fire.

python tools/art/make_ra_falcon.py
"""
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "assets/art/curiosidades/peitoral.png"
OUT = ROOT / "assets/art/vfx"
K = 6                 # working scale
RIM = 3.4             # px of the photograph: dark outline
SHOULDER = (572, 196)
TIP = (762, 412)

WING = [(526, 174), (560, 176), (600, 183), (616, 188), (640, 212), (655, 238), (671, 266), (686, 298), (702, 322),
        (722, 346), (751, 376), (767, 408), (759, 418), (744, 402), (724, 376), (700, 353), (676, 350), (660, 336),
        (640, 322), (617, 308), (596, 296), (574, 277), (556, 254), (541, 236), (528, 212)]
HEAD = [(512, 143), (523, 133), (540, 126), (566, 126), (582, 138), (589, 158), (596, 184), (560, 181), (525, 178),
        (526, 160), (518, 150)]
TAIL = [(676, 348), (700, 351), (724, 374), (744, 401), (758, 420), (756, 431), (706, 433), (690, 392)]


def tones(rgb: np.ndarray) -> np.ndarray:
    """Gold wire, turquoise / carnelian inlay, lapis: three flat tones, the inks of the fire."""
    r, g, b = (rgb[..., i].astype(float) / 255 for i in range(3))
    light = 0.35 * r + 0.5 * g + 0.15 * b
    gold = (r > b + 0.10) & (g > b + 0.02) & (light > 0.36)
    mid = light > 0.27
    out = np.where(gold, 1.0, np.where(mid, 0.55, 0.25))
    im = Image.fromarray((out * 255).astype(np.uint8)).filter(ImageFilter.MedianFilter(13))
    return im


def cut(poly):
    """The piece as (tone, mask) at the working scale, on the whole photograph."""
    mask = Image.new("L", (photo.width, photo.height), 0)
    ImageDraw.Draw(mask).polygon([(x * K, y * K) for x, y in poly], fill=255)
    return mask.filter(ImageFilter.GaussianBlur(K * 0.7)).point(lambda v: 255 if v > 127 else 0)


def lay(mask, pivot, angle, size, at, zoom=1.0):
    """Turns the piece by `angle` degrees around `pivot` and puts the pivot at `at` of a new canvas (photograph px)."""
    w, h = (int(v * K) for v in size)
    a = np.deg2rad(angle)
    ca, sa = np.cos(a) / zoom, np.sin(a) / zoom
    px, py, ax, ay = pivot[0] * K, pivot[1] * K, at[0] * K, at[1] * K
    m = (ca, sa, px - ca * ax - sa * ay, -sa, ca, py + sa * ax - ca * ay)
    return tuple(im.transform((w, h), Image.AFFINE, m, Image.BICUBIC) for im in (tone, mask))


def finish(layers, size, name, scale):
    w, h = (int(v * K) for v in size)
    out_t, out_a = Image.new("L", (w, h), 0), Image.new("L", (w, h), 0)
    r = int(RIM * K)
    for t, m in layers:
        m = m.point(lambda v: 255 if v > 127 else 0)
        rim = Image.fromarray(np.asarray(m)).filter(ImageFilter.GaussianBlur(r * 0.55)).point(lambda v: 255 if v > 26 else 0)
        out_t.paste(0, (0, 0), rim)
        out_a.paste(255, (0, 0), rim)
        out_t.paste(t, (0, 0), m)
    dst = (int(size[0] * scale), int(size[1] * scale))
    t = out_t.resize(dst, Image.LANCZOS)
    a = out_a.resize(dst, Image.LANCZOS)
    Image.merge("RGBA", (t, t, t, a)).save(OUT / name)
    print(name, dst)


photo = Image.open(SRC).convert("RGBA")
photo = photo.resize((photo.width * K, photo.height * K), Image.LANCZOS)
tone = tones(np.asarray(photo.convert("RGB")))

ang = np.degrees(np.arctan2(TIP[1] - SHOULDER[1], TIP[0] - SHOULDER[0]))
size = (380, 230)
at = (60, 74)
finish([lay(cut(WING), SHOULDER, -ang + turn, size, at, zoom) for turn, zoom in [(24, 0.80), (16, 0.90), (8, 1.0), (0, 1.08)]],
       size, "ra_falcon_wing.png", 2.0)   # the same wing four times, opened like a fan: the long feathers part at the tip

body = [(532, 170), (565, 164), (604, 172)]
for i in range(13):      # a drop: the breast narrows to the root of the tail
    k = i / 12
    body.append((569 + 41 * (1 - k) ** 0.55 * (1 if k < 1 else 0) + 7, 188 + 118 * k))
for i in range(13):
    k = 1 - i / 12
    body.append((569 - 41 * (1 - k) ** 0.55 - 7, 184 + 122 * k))
size = (180, 330)
at = (90, 118)
finish([lay(cut(TAIL), (688, 352), 27 + turn, size, (90, 210), 1.1) for turn in (-15, 15, 0)] + [
        lay(cut(body), (569, 196), 0, size, at),
        lay(cut(HEAD), (560, 180), 0, size, (84, 104), 1.12)], size, "ra_falcon_body.png", 2.0)
