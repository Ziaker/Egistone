"""Horus's danger and defeat portraits on the torn dark-red ground every god has (creator, 2026-12-28).

Takes the approved high-res paintings, repaints only the coral ground, tears the sides of the square like the other
gods' and keeps the puppet, the crown and the feathers whole over the tear.

Preview (never touches assets/):  python tools/art/horus_red_ground.py --out FOLDER
Game files, one red only:         python tools/art/horus_red_ground.py --game --red ra|anubis|set
"""
import argparse
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import binary_dilation, binary_fill_holes, binary_opening, distance_transform_edt, gaussian_filter, label

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import horus_icons_fit as fit

REDS = {"ra": (0x96, 0x2F, 0x2B), "anubis": (0x70, 0x18, 0x18), "set": (0xBA, 0x36, 0x31)}
REACT = os.path.join(fit.ROOT, "assets", "ui", "hud_b", "reactions")
# source, halo seed, whose tear to borrow, (scale, x, y) of the approved framing in the game file, what stays whole over the
# tear (boxes, 0..1 of the source)
SPECS = {
    "perigo": ("perigo.png", 722, "ra_perigo", (0.4290, 14.3, 44.0), [(0.0, 0.24, 0.36, 0.70), (0.085, 0.70, 0.36, 0.77)]),
    "derrota": ("derrota-v2.png", 721, "anubis_derrota", (0.3969, 12.7, 29.7), [(0.0, 0.26, 0.30, 0.57), (0.075, 0.57, 0.30, 0.71)]),
}
# silhouettes of the approved framing (1 = inside), taken from the coral files before they were replaced
SHAPE = os.path.join(HERE, "horus_red_ground_{}.png")


def ground_mask(rgb: np.ndarray, a: np.ndarray) -> np.ndarray:
    """The coral ground: light, pinkish red. The crown and the puppet are a deeper red (G < 85)."""
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    m = (a > 200) & (r > 225) & (g > 88) & (g < 150) & (b > 62) & (b < 140) & (r - g > 105) & (np.abs(g - b) < 48)
    lab, _ = label(m)
    n = np.bincount(lab.ravel())
    n[0] = 0
    return n[lab] > 260


def repaint(rgb: np.ndarray, a: np.ndarray, red: tuple, floor_y: float) -> tuple:
    m = ground_mask(rgb, a)
    m |= binary_fill_holes(m) & ~m & (rgb[..., 1] > 80) & (rgb[..., 0] > 215) & (rgb[..., 2] > 55) & (rgb[..., 1] < 165)
    coral = np.median(rgb[m], axis=0)
    red = np.array(red, np.float32)
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    grain = lum - gaussian_filter(lum, 40)
    grain = np.where(m, np.clip(lum - np.median(lum[m]), -30, 30), 0)
    # the painted grain stays, a little stronger: a dark wash shows its pigment more
    new = red[None, None] * (1.0 + grain[..., None] / 105.0)
    # soft border: how much coral each border pixel holds, against the nearest solid colour of the figure
    near = binary_dilation(m, iterations=3) & ~m & (a > 8)
    solid = ~binary_dilation(m, iterations=3) & (a > 200)
    iy, ix = distance_transform_edt(~solid, return_distances=False, return_indices=True)
    fg = rgb[iy, ix]
    d = coral[None, None] - fg
    k = np.clip(((rgb - fg) * d).sum(2) / np.maximum((d * d).sum(2), 900.0), 0, 1)
    k = np.where(near, k, 0.0)
    out = np.where(m[..., None], new, rgb + k[..., None] * (red - coral)[None, None])
    # the floor under the hands: the coral painted in shadow turns into the same red in shadow
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    floor = np.zeros_like(m); floor[int(m.shape[0] * floor_y):] = True
    shade = floor & ~m & (a > 8) & (r > 70) & (b > 0.24 * r) & (g < 0.56 * r) & (b < 0.62 * r) & (r - b > 34)
    sl = np.clip(gaussian_filter(shade.astype(np.float32), 0.6), 0, 1)[..., None]
    dark = red[None, None] * np.clip(lum / np.median(lum[m]), 0.0, 1.0)[..., None]
    out = out * (1 - sl) + dark * sl
    # a coral crumb left inside the ground takes the ground's red
    crumb = ~m & (a > 8) & (r > 200) & (g > 80) & (g < 165) & (b > 50) & (r - g > 85) & (np.abs(g - b) < 60)
    crumb &= gaussian_filter(m.astype(np.float32), 5) > 0.35
    left = ~m & ~crumb & (a > 8) & (out[..., 0] > 172) & (out[..., 0] - out[..., 1] > 78) & (out[..., 1] < 150)
    lab, _ = label(left)
    n = np.bincount(lab.ravel()); n[0] = 0
    crumb |= (n[lab] > 0) & (n[lab] < 90) & binary_dilation(m, iterations=6)
    out = np.where(crumb[..., None], red[None, None], out)
    return np.clip(out, 0, 255), m


def tear(name: str) -> tuple:
    """Depth of the torn sides of another god's square, row by row, 0..1 of its height."""
    al = np.asarray(Image.open(os.path.join(REACT, name + ".png")).convert("RGBA"))[..., 3] > 128
    rows = np.where(al.mean(1) > 0.55)[0]
    l = np.array([np.argmax(al[y]) for y in rows], np.float32)
    r = np.array([al.shape[1] - 1 - np.argmax(al[y][::-1]) for y in rows], np.float32)
    return l - l.min(), r.max() - r


def torn_alpha(im: Image.Image, whose: str, keep: np.ndarray, m: dict) -> Image.Image:
    arr = np.asarray(im).copy()
    a = arr[..., 3].astype(np.float32)
    y0, y1, x0, x1 = m["sq_y0"], m["sq_y1"], m["sq_x0"], m["sq_x1"]
    dl, dr = tear(whose)
    t = np.linspace(0, len(dl) - 1, y1 - y0 + 1)
    dl, dr = np.interp(t, np.arange(len(dl)), dl), np.interp(t, np.arange(len(dr)), dr)
    xx = np.arange(arr.shape[1])[None, :]
    cut = np.ones_like(a)
    cut[y0:y1 + 1] = np.clip(xx - (x0 + dl)[:, None] + 0.5, 0, 1) * np.clip((x1 - dr)[:, None] - xx + 0.5, 0, 1)
    cut[y1 + 1:] = cut[y1]
    # the whole parts stop 8 px past the square: the boiling contour needs that room inside the file
    a *= np.maximum(cut, keep * np.clip(xx - (x0 - 8) + 0.5, 0, 1))
    lab, _ = label(a > 24)
    n = np.bincount(lab.ravel()); n[0] = 0
    a = np.where(binary_dilation(n[lab] > 220, iterations=2), a, 0)
    arr[..., 3] = a.astype(np.uint8)
    return Image.fromarray(arr, "RGBA")


def onto(px: np.ndarray, at: tuple) -> np.ndarray:
    """Premultiplied RGBA floats of the source laid on the 368x490 canvas in the approved framing."""
    k, x, y = at
    al = px[..., 3:4] / 255.0
    pre = np.dstack([px[..., :3] * al, px[..., 3:4]]).astype(np.float32)
    inv = (1 / k, 0, -x / k, 0, 1 / k, -y / k)
    big = [np.asarray(Image.fromarray(gaussian_filter(pre[..., c], 0.5 / k * 0.8)).transform((368, 490), Image.AFFINE, inv, Image.BICUBIC))
        for c in range(4)]
    out = np.dstack(big)
    out[..., 3] = np.clip(out[..., 3], 0, 255)
    out[..., :3] = np.clip(out[..., :3] / np.maximum(out[..., 3:4] / 255.0, 1e-3), 0, 255)
    return out


def build(kind: str, red: tuple) -> Image.Image:
    src, _seed, whose, at, boxes = SPECS[kind]
    raw = fit.clean_rgba_png(os.path.join(fit.SRC_DIR, src))
    arr = np.asarray(raw).astype(np.float32)
    rgb, m = repaint(arr[..., :3], arr[..., 3], red, 0.855 if kind == "derrota" else 1.0)
    h, w = m.shape
    keep = np.zeros((h, w), bool)
    for bx in boxes:
        keep[int(bx[1] * h):int(bx[3] * h), int(bx[0] * w):int(bx[2] * w)] = True
    # whole: the figure inside those boxes, never the ground nor the violet cloak
    violet = (rgb[..., 2] > rgb[..., 1] + 22) & (rgb[..., 2] > rgb[..., 0] * 0.72) & (rgb[..., 0] < 175)
    violet = gaussian_filter(violet.astype(np.float32), 4) > 0.5
    keep &= ~m & ~violet & (arr[..., 3] > 60)
    if kind == "derrota":   # a hair of the cloak's outline would hang alone past the tear
        keep &= binary_dilation(binary_opening(keep, iterations=3), iterations=4)
    lab, _ = label(keep)
    n = np.bincount(lab.ravel()); n[0] = 0
    keep = (n[lab] > 900) * 255.0
    art = onto(np.dstack([rgb, arr[..., 3]]), at)
    whole = np.clip(onto(np.dstack([keep] * 3 + [np.full((h, w), 255.0)]), at)[..., 0] / 255.0, 0, 1)
    shape = np.asarray(Image.open(SHAPE.format(kind)).convert("L")).astype(np.float32) / 255.0
    solid = art[..., 3] / 255.0
    art[..., 3] = np.minimum(solid, np.maximum(shape, whole)) * 255.0
    inside = Image.fromarray(np.dstack([art[..., :3], np.minimum(solid, shape) * 255.0]).astype(np.uint8), "RGBA")
    return torn_alpha(Image.fromarray(art.astype(np.uint8), "RGBA"), whose, whole, fit.measure_rgba(inside))


def no_pockets(a: np.ndarray) -> np.ndarray:
    """The shape without the gaps the tear closes under the spiral: the contour runs only around the outside."""
    wide = binary_dilation(a > 0.5, iterations=2)
    gaps = binary_fill_holes(wide) & ~wide
    return np.maximum(a, binary_dilation(gaps, iterations=3).astype(np.float32))


def main() -> None:
    contour = fit.cards.ghost_frames
    fit.cards.ghost_frames = lambda a, name, seed: contour(no_pockets(a) if "derrota" in name else a, name, seed)
    ap = argparse.ArgumentParser()
    ap.add_argument("--out")
    ap.add_argument("--game", action="store_true")
    ap.add_argument("--red", choices=list(REDS))
    o = ap.parse_args()
    if o.game:
        if not o.red:
            ap.error("--game needs --red: the creator picks it")
        for kind in SPECS:
            fit.save_hud_portrait(build(kind, REDS[o.red]), f"reactions/horus_{kind}", SPECS[kind][1])
        return
    os.makedirs(o.out, exist_ok=True)
    for red in REDS:
        for kind in SPECS:
            im = build(kind, REDS[red])
            im.save(os.path.join(o.out, f"horus_{kind}_{red}.png"))
            old, fit.cards.OUT = fit.cards.OUT, o.out
            try:
                a = np.asarray(im)[..., 3].astype(np.float32) / 255.0
                fit.cards.ghost_frames(a, f"horus_{kind}_{red}", SPECS[kind][1])
                fit.cards.shadow_of(a, f"horus_{kind}_{red}")
            finally:
                fit.cards.OUT = old
    print("ok", o.out)


if __name__ == "__main__":
    main()
