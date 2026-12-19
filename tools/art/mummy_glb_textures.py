"""Seamless red linen textures used by the Godot mummy GLB (Option 1 Abrigo)."""
import os

import numpy as np
from PIL import Image

OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "mummy_src")
os.makedirs(OUT, exist_ok=True)


def cloth(size, base, dark_edge, light_edge, seed):
    rng = np.random.default_rng(seed)
    y, x = np.mgrid[0:size, 0:size].astype(np.float32) / size
    tau = 2.0 * np.pi
    # woven threads (integer frequencies -> seamless)
    warp = 0.5 + 0.5 * np.sin(x * tau * 96.0)
    weft = 0.5 + 0.5 * np.sin(y * tau * 76.0 + 0.8 * np.sin(x * tau * 4.0))
    weave = 0.06 * (warp - 0.5) + 0.05 * (weft - 0.5)
    # soft long cloth folds (seamless via integer frequencies)
    folds = (0.055 * np.sin(tau * (2.0 * x + 1.0 * y) + 0.4)
             + 0.040 * np.sin(tau * (3.0 * x - 2.0 * y) + 1.7)
             + 0.025 * np.sin(tau * (1.0 * x + 4.0 * y) + 2.6))
    # subtle speck / ageing mottling via periodic blend of few sines
    mott = 0.035 * np.sin(tau * (5.0 * x + 2.0 * y) + 0.2) * np.sin(tau * (2.0 * x - 3.0 * y) + 1.1)
    lum = weave + folds + mott
    base = np.array(base, np.float32) / 255.0
    dark = np.array(dark_edge, np.float32) / 255.0
    light = np.array(light_edge, np.float32) / 255.0
    t = np.clip(0.5 + lum * 3.6, 0.0, 1.0)
    col = np.where((t < 0.5)[..., None], dark + (base - dark) * (t * 2.0)[..., None],
                   base + (light - base) * ((t - 0.5) * 2.0)[..., None])
    # sparse fibre speckle
    n = rng.normal(0.0, 1.0, (size, size, 1)).astype(np.float32) * 0.018
    col = np.clip(col + n, 0.0, 1.0)
    return Image.fromarray((col * 255).astype(np.uint8), "RGB")


if __name__ == "__main__":
    variants = {
        "red": ((172, 38, 28), (96, 16, 12), (206, 62, 40), 11),
        "dark": ((112, 20, 15), (58, 9, 8), (148, 34, 22), 23),
        "bright": ((204, 54, 34), (120, 22, 15), (232, 84, 48), 37),
    }
    for name, (base, dark, light, seed) in variants.items():
        im = cloth(256, base, dark, light, seed)
        im.save(os.path.join(OUT, "abrigo_cloth_%s.png" % name))
        print("wrote", name)
