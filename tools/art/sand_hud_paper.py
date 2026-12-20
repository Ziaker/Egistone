"""Bakes the burnt-yellow sand-filter paper for the sand block's HUD threat card (assets/ui/hud_b/sand_paper.png).

Takes the deckled silhouette of apep_paper.png and replaces its white paper with a matte sand-filter luminance map:
wind-ripple bands (wavy, like the veil on the sand block) + grain speckles. `_hudb_paper` tints it with the card's
burnt yellow (#be8226), so the final card reads as matte sand, not shiny gold. Run: python tools/art/sand_hud_paper.py
"""
import os
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
HUD = os.path.join(ROOT, "assets", "ui", "hud_b")


def main():
    src = Image.open(os.path.join(HUD, "apep_paper.png")).convert("RGBA")
    a = np.asarray(src).astype(np.float64) / 255.0
    h, w = a.shape[:2]
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float64)
    pat = np.full((h, w), 0.94)
    # wind-ripple bands across the card (wavy, low contrast)
    pat -= 0.085 * (0.5 + 0.5 * np.sin(yy * 0.72 + np.sin(xx * 0.075) * 2.2 + 0.4))
    # second, finer ripple set slightly tilted
    pat -= 0.035 * (0.5 + 0.5 * np.sin((yy * 0.9 + xx * 0.12) * 1.3 + 1.7))
    # grain speckles (dark and pale)
    rng = np.random.default_rng(20261219)
    for i in range(520):
        cx = rng.integers(0, w)
        cy = rng.integers(0, h)
        r = int(rng.integers(0, 2))
        d = rng.uniform(-0.20, 0.10) if i % 3 else rng.uniform(0.02, 0.14)
        y0, y1 = max(0, cy - r), min(h, cy + r + 1)
        x0, x1 = max(0, cx - r), min(w, cx + r + 1)
        pat[y0:y1, x0:x1] += d
    pat += rng.normal(0.0, 0.02, size=(h, w))
    pat = np.clip(pat, 0.0, 1.0)
    out = a.copy()
    out[..., :3] = np.clip(a[..., :3] * pat[..., None], 0.0, 1.0)
    im = Image.fromarray((out * 255.0).round().astype(np.uint8), "RGBA")
    dst = os.path.join(HUD, "sand_paper.png")
    im.save(dst)
    print("wrote", dst)


if __name__ == "__main__":
    main()
