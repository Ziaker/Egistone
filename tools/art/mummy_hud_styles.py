"""HUD slab colours derived from the blocks: granite (stone, for Apep) and crimson (red mummy).

Writes assets/ui/stone/slab_granite.png and slab_crimson.png (same 9-slice layout as the other slabs).
"""
import os

import numpy as np
from PIL import Image

ROOT = r"C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone"
STONE = os.path.join(ROOT, "assets", "ui", "stone")


def save_rgba(arr, path):
    Image.fromarray(np.clip(arr, 0, 255).astype(np.uint8), "RGBA").save(path)


def granite():
    im = Image.open(os.path.join(STONE, "slab_sand.png")).convert("RGBA")
    a = np.array(im, dtype=np.float32)
    r, g, b, al = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
    lum = 0.299 * r + 0.587 * g + 0.114 * b
    # grey granite: preserve the lit face / bevel / side / shadow structure, desaturate and cool slightly
    nl = lum * 0.70
    out = np.zeros_like(a)
    out[..., 0] = nl * 1.02
    out[..., 1] = nl * 0.99
    out[..., 2] = nl * 0.94
    out[..., 3] = al
    # speckled crystals on the lit face only (deterministic; keeps alpha/shadow intact)
    rng = np.random.default_rng(77)
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]]
    face = (al > 200) & (lum > 85) & (yy < 155)
    speck = rng.normal(0.0, 1.0, lum.shape).astype(np.float32)
    speck = (speck > 1.25).astype(np.float32) * 21.0 - (speck < -1.25).astype(np.float32) * 17.0
    dark_vein = np.sin(xx * 0.045 + np.sin(yy * 0.075) * 1.4) * 3.0
    add = (speck + dark_vein) * face
    for c in range(3):
        out[..., c] += add
    save_rgba(out, os.path.join(STONE, "slab_granite.png"))


def crimson():
    im = Image.open(os.path.join(STONE, "slab_carnelian.png")).convert("RGBA")
    a = np.array(im, dtype=np.float32)
    # shift carnelian (orange-red) toward the crimson of the red mummy wraps
    a[..., 0] *= 0.82
    a[..., 1] *= 0.46
    a[..., 2] *= 0.55
    save_rgba(a, os.path.join(STONE, "slab_crimson.png"))


if __name__ == "__main__":
    granite()
    crimson()
    print("wrote slab_granite.png and slab_crimson.png")
