"""Horus, the Puppeteer (creator's art, 2026-12-23): fits the package Horus-Marionetista-HUD.zip into the game's formats.

Inputs (folder where the package was unpacked):
  Horus-Marionetista-Hachuras-4x.png   the full figure at the left, the portrait at the upper right
  HUD/horus-hud-<reaction>.png         vantagem, perigo, vitoria, derrota, magia
Outputs:
  assets/ui/nilo/full_horus.webp (700x1068), head_horus.webp (340x442)        white paper ground, like the other gods
  assets/ui/hud_b/portrait_horus.png and reactions/horus_<reaction>.png       paper cut away, + _halo_0..2 and _shadow
The art itself is only cropped and scaled.
Run: python tools/art/horus_assets.py <folder>
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import binary_erosion, gaussian_filter, label

import hud_b_cards as cards

Image.MAX_IMAGE_PIXELS = None
SRC = sys.argv[1]
NILO = os.path.join(cards.ROOT, "assets", "ui", "nilo")
INSET = (3300, 0, 5016, 2420)      # the portrait's corner of the sheet; nothing of the figure enters it


def on_paper(art, size, scale, at):
    page = Image.new("RGB", size, (254, 254, 254))
    small = art.resize((round(art.width * scale), round(art.height * scale)), Image.LANCZOS)
    page.paste(small, at)
    return page


def cut_paper(im):
    """Alpha of the drawing: only the paper that reaches the border goes; white inside the drawing stays."""
    a = np.asarray(im.convert("RGB")).astype(np.int16)
    paper = (a.min(2) > 236) & (a.max(2) - a.min(2) < 9)
    lab, _ = label(paper)
    edge = np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]]))
    # paper closed in by the strings or by a loose pencil line, above the coloured square, is paper as well
    coral = (a[..., 0] > 200) & (a[..., 0] - a[..., 2] > 90)
    top = int(np.argmax(coral.mean(1) > 0.45))
    above = np.bincount(lab[:top].ravel(), minlength=lab.max() + 1)
    whole = np.bincount(lab.ravel())
    shut = np.flatnonzero((above > 0.5 * whole) & (whole > 40))
    gone = np.union1d(edge, shut)
    ink = ~np.isin(lab, gone[gone > 0])
    lab, n = label(ink)                                       # loose specks of the paper grain
    sizes = np.bincount(lab.ravel())
    sizes[0] = 0
    ink = sizes[lab] > 4000
    return gaussian_filter(binary_erosion(ink, iterations=1).astype(np.float32), 0.8)


def cutout(im, w, canvas, name):
    rgb = im.convert("RGB")
    alpha = Image.fromarray((cut_paper(im) * 255).astype(np.uint8))
    h = round(im.height * w / im.width)
    # premultiplied resize: no white rim
    f = np.asarray(alpha).astype(np.float32)[..., None] / 255
    pre = np.dstack([np.asarray(rgb).astype(np.float32) * f, f * 255])
    ch = [np.asarray(Image.fromarray(pre[..., k]).resize((w, h), Image.LANCZOS)) for k in range(4)]
    al = np.clip(ch[3], 0, 255)
    out = np.dstack([np.clip(ch[k] / np.maximum(al / 255, 1e-3), 0, 255) for k in range(3)] + [al]).astype(np.uint8)
    page = Image.new("RGBA", canvas, (0, 0, 0, 0))
    page.paste(Image.fromarray(out, "RGBA"), ((canvas[0] - w) // 2, (canvas[1] - h) // 2))
    page.save(os.path.join(cards.OUT, name + ".png"))
    a = np.asarray(page)[..., 3].astype(np.float32) / 255
    cards.ghost_frames(a, name, 700 + len(name))
    cards.shadow_of(a, name)


def main():
    sheet = Image.open(os.path.join(SRC, "Horus-Marionetista-Hachuras-4x.png")).convert("RGB")
    head = sheet.crop(INSET)
    figure = sheet.copy()
    figure.paste((254, 254, 254), INSET)
    figure = figure.crop((0, 0, 4420, 5016))
    k = 690 / figure.width
    on_paper(figure, (700, 1068), k, (5, 1068 - 24 - round(figure.height * k))).save(
        os.path.join(NILO, "full_horus.webp"), quality=94)
    on_paper(head, (340, 442), 0.179, (15, 0)).save(os.path.join(NILO, "head_horus.webp"), quality=94)
    cutout(head, 304, (368, 490), "portrait_horus")
    for r in ("vantagem", "perigo", "vitoria", "derrota", "magia"):
        cutout(Image.open(os.path.join(SRC, "HUD", "horus-hud-%s.png" % r)), 362, (368, 490), "reactions/horus_" + r)
    print("ok")


if __name__ == "__main__":
    main()
