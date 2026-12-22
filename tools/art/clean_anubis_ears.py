"""Removes the white paper left beside Anubis's ears in his HUD portraits (creator, 2026-12-22: "remova ele").

The portraits were cut out of a drawing on white paper and the cut kept slivers of it, and pale pencil strokes, along the
ears. Above the block of colour of each portrait this script floods in from the outside through everything pale, stops at
the dark ink of the ears, and takes the white out of the half-covered pixels of the rim. The shadow follows the new
outline; the ghost contour of the neutral portrait is baked again (same recipe and seed as hud_b_cards.py).

Usage: python tools/art/clean_anubis_ears.py [SOURCE_DIR]      (SOURCE_DIR: a folder like assets/ui/hud_b with the originals)
"""
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy.ndimage import binary_dilation, binary_opening, gaussian_filter, label

import hud_b_cards as cards

OUT = cards.OUT
SRC = sys.argv[1] if len(sys.argv) > 1 else OUT
## portrait -> (first row of its block of colour, sigma and strength of its shadow)
PORTRAITS = {
    "portrait_anubis": (117, 2.0, 0.42),
    "reactions/anubis_vantagem": (138, 6.0, 0.446),
    "reactions/anubis_perigo": (152, 6.0, 0.446),
    "reactions/anubis_magia": (105, 6.0, 0.446),
    "reactions/anubis_derrota": (118, 6.0, 0.446),
}
## his hood rises over the block of colour between the ears and is as pale as the paper: (x from, x to, y from)
HOOD = {"reactions/anubis_magia": (171, 194, 100)}
## the red around his lowered ear, crossed by pencil strokes: polygons
STROKES = {"reactions/anubis_derrota": [
    [(212, 121), (273, 121), (264, 127), (252, 134), (240, 143), (233, 149), (226, 159), (216, 157), (208, 152)],
    [(279, 178), (285, 178), (285, 203), (264, 203), (268, 194), (272, 187), (275, 180)]]}
## the lit rim near the tip of his lowered ear is almost as pale as the paper: (x from, x to, y from, y to)
LIT = {"reactions/anubis_derrota": (299, 314, 87, 99)}
## a pencil whisker thick enough to pass for ink, on the outer ear just above the block of colour: its first row
WHISKER = {"portrait_anubis": 112, "reactions/anubis_vantagem": 133, "reactions/anubis_perigo": 147}
PAPER = 150        # nothing in the art but the paper is paler than this
PALE = 112         # darkest channel of a pixel: the ears' ink and fur stay under this, paper and pencil go over it
EDGE = 5           # rows of the ragged top of the block of colour


def clean(px: np.ndarray, top: int, hood: tuple | None, lit: tuple | None, whisker: int | None) -> np.ndarray:
    """The portrait without the paper above row `top`; everything below stays as it was."""
    low = px[..., :3].min(2)
    a = px[..., 3]
    pale = (a < 8) | (low > PALE)
    if hood is not None:
        x0, x1, y0 = hood
        pale[y0:, x0:x1] &= a[y0:, x0:x1] < 8
    if lit is not None:
        x0, x1, y0, y1 = lit
        pale[y0:y1, x0:x1] = (a < 8)[y0:y1, x0:x1] | (low > PAPER)[y0:y1, x0:x1]
    if whisker is not None:
        for k, x in enumerate((237, 237, 237, 238, 238)):
            pale[whisker + k, x:x + 4] = True
    # under the slivers the paper also shows through the ragged edge: only there, or the whole edge would lose its rim
    paper = np.zeros_like(pale)
    paper[:top] = pale[:top]
    under = binary_dilation(((a > 128) & (low > PALE))[top - 6:top - 1].any(0), iterations=3)
    paper[top:top + EDGE] = (pale & ((a < 8) | (low > PAPER)))[top:top + EDGE] & under
    near = binary_dilation((a[:top - 5] > 40).any(0), iterations=10)      # columns of the ears: the block's rim stays elsewhere
    paper &= near | (a < 8)
    out, _ = label(paper, np.ones((3, 3)))
    keep = ~np.isin(out, np.unique(out[a < 8])[1:])
    # pencil strokes darker than the paper: floating beside the ears, or whiskers on their outline
    solid = binary_opening(np.pad(keep, 2, mode="edge"), np.ones((3, 3)))[2:-2, 2:-2]
    solid = keep & binary_dilation(solid, np.ones((3, 3)))
    parts, _ = label(solid, np.ones((3, 3)))
    solid = parts == np.bincount(parts[parts > 0]).argmax()
    ears = np.zeros_like(keep)
    ears[:top] = near
    if hood is not None:
        ears[hood[2]:, hood[0]:hood[1]] = False
    keep = np.where(ears, solid, keep)
    res = px.copy()
    if lit is not None:
        x0, x1, y0, y1 = lit
        res[y0:y1, x0:x1, :3] *= np.where(keep & (low > PALE - 20), 0.62, 1.0)[y0:y1, x0:x1, None]   # as dark as the rest of the rim
    gone = ~keep & (np.arange(px.shape[0])[:, None] < top + EDGE)
    # the pixels on the outline are half ink, half paper: they take the colour of the darkest ink beside them and only
    # its share of the cover
    ink_low = np.where(solid, low, 255.0)
    ink_rgb = px[..., :3].copy()
    for _ in range(2):
        for dy, dx in [(0, 1), (0, -1), (1, 0), (-1, 0)]:
            near = np.roll(ink_low, (dy, dx), (0, 1))
            better = near < ink_low
            ink_low = np.where(better, near, ink_low)
            ink_rgb[better] = np.roll(ink_rgb, (dy, dx), (0, 1))[better]
    share = np.clip((255.0 - low) / np.maximum(255.0 - ink_low, 1.0), 0.0, 1.0)
    if whisker is not None:
        low = low.copy()
        low[whisker:whisker + 5, 237:242] = 255.0
        share = np.where(low >= 255.0, 0.0, share)
    outline = ears & binary_dilation(gone) & (gone | (low - ink_low > 20.0)) & binary_dilation(solid)
    res[gone] = 0
    res[outline, :3] = ink_rgb[outline]
    res[outline, 3] = (share * a)[outline]
    return res


def unpencil(px: np.ndarray, area: list) -> None:
    """Paints the pale pencil strokes that cross the red block, inside a polygon, with the red around them."""
    m = Image.new("L", px.shape[1::-1])
    ImageDraw.Draw(m).polygon(area, fill=1)
    inside = np.asarray(m) > 0
    red = (px[..., 0] - px[..., 1] > 75) & (px[..., 1] < 58) & (px[..., 3] > 250)
    stroke = inside & ~red & (px[..., 1] > 50) & (px[..., 0] > 90)
    stroke = inside & binary_dilation(stroke) & (px[..., 0] > 90)
    around = (inside & red & ~stroke).astype(np.float32)
    weight = np.maximum(gaussian_filter(around, 1.6), 1e-4)
    for c in range(3):
        px[..., c][stroke] = (gaussian_filter(px[..., c] * around, 1.6) / weight)[stroke]


def main() -> None:
    for name, (top, sigma, strength) in PORTRAITS.items():
        src = os.path.join(SRC, name)
        px = np.asarray(Image.open(src + ".png").convert("RGBA")).astype(np.float32)
        new = clean(px, top, HOOD.get(name), LIT.get(name), WHISKER.get(name))
        for area in STROKES.get(name, []):
            unpencil(new, area)
        Image.fromarray(new.round().astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".png"))
        old_a, new_a = px[..., 3] / 255.0, new[..., 3] / 255.0
        sh = np.asarray(Image.open(src + "_shadow.png").convert("RGBA")).astype(np.float32)
        sh[..., 3] += strength * 255.0 * (gaussian_filter(new_a, sigma) - gaussian_filter(old_a, sigma))
        Image.fromarray(np.clip(sh, 0, 255).round().astype(np.uint8), "RGBA").save(os.path.join(OUT, name + "_shadow.png"))
        if name == "portrait_anubis":
            cards.ghost_frames(new_a, name, 700 + len("anubis"))
        print(name, int(((old_a > 0.03) & (new_a <= 0.03)).sum()), "px of paper removed")


if __name__ == "__main__":
    main()
