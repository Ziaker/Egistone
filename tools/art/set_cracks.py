"""Cracks that the sound of Set's war drum opens in a block (Egistone, 2026-12-24). They leave the side the beat came from, as in a struck
plate: long ones run away from it, short ones cross them in arcs. Three depths, each inside the pieces of the one before.

    python tools/art/set_cracks.py [preview.png]

Two pictures of 512 x 256, one map per half: the beat came from the left edge (left half) or from the lower left corner (right half).
  crack_lines.png   distance to the nearest crack that opens at beat 1 (r), 2 (g), 3 (b), 0..0.12 of the block; a = pieces that fall at beat 3
  crack_shards.png  how each piece leans at beat 1 (rg) and at beat 3 (ba), 0.5 = straight
"""
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_edt, gaussian_filter

OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))), "assets", "art", "set_fx")
N, BIG = 256, 1024
REACH = 0.12


def soft(rng, size, amp):
    f = gaussian_filter(rng.standard_normal((BIG, BIG)), size, mode="reflect")
    return f / np.abs(f).max() * amp


def half(corner, seed):
    rng = np.random.default_rng(seed)
    y, x = np.meshgrid((np.arange(BIG) + .5) / BIG - .5, (np.arange(BIG) + .5) / BIG - .5, indexing="ij")     # y up
    o = np.array([-.56, -.56]) if corner else np.array([-.60, 0.0])
    mid, span = (np.pi / 4, np.pi / 2) if corner else (0.0, np.pi * .80)
    # the smallest pieces: seeds on arcs around the blow, thicker away from it; their borders are straight and meet at corners
    pts = []
    for q, n in (((.30, 3), (.56, 5), (.82, 5), (1.06, 4)) if not corner else ((.34, 3), (.62, 5), (.90, 6), (1.18, 5))):
        for k in range(n):
            a = mid + ((k + .5 + rng.uniform(-.30, .30)) / n - .5) * span
            pts.append((o[0] + (q + rng.uniform(-.06, .06)) * np.cos(a), o[1] + (q + rng.uniform(-.06, .06)) * np.sin(a)))
    # and small ones on the rim, far from the blow, that will fall
    pts = [p for p in pts if np.abs(p).max() < .58] + ([(.40, .47), (.48, -.16), (-.06, -.47), (-.20, .48), (.33, -.46)] if not corner else [(.47, .10), (.12, .48), (-.46, .30), (.46, -.32), (.45, .46)])
    pts = np.array(pts)
    wx, wy = (v + soft(rng, 26, .016) + soft(rng, 7, .0085) + soft(rng, 2.5, .0030) for v in (x, y))        # the break is never a clean line
    d = np.stack([np.hypot(wx - p[0], wy - p[1]) for p in pts])
    g3 = d.argmin(0)
    r, u = np.hypot(*(pts - o).T), (np.arctan2(pts[:, 1] - o[1], pts[:, 0] - o[0]) - mid) / span + .5
    # beat 1: two long cracks run away from the blow; beat 2: the pieces break again; beat 3: into the smallest ones
    big = (u > .36).astype(int) + (u > .64)
    small = big * 10 + (r > (.70 if not corner else .78)).astype(int) * 5 + (u > .18) + (u > .50) + (u > .82)
    g1, g2 = big[g3], small[g3]

    def border(g):
        b = np.zeros(g.shape, bool)
        b[:, 1:] |= g[:, 1:] != g[:, :-1]
        b[1:] |= g[1:] != g[:-1]
        return b

    b1 = border(g1)
    b2 = border(g2)
    b3 = border(g3)
    d = [distance_transform_edt(~b) / BIG for b in (b1, b2 & ~b1, b3 & ~b2)]
    ids3, l3 = np.unique(g3, return_inverse=True)
    l3 = l3.reshape(g3.shape)
    area = np.bincount(l3.ravel()) / BIG ** 2
    cx, cy = (np.bincount(l3.ravel(), v.ravel()) / np.bincount(l3.ravel()) for v in (x, y))
    # what falls: small pieces of the rim, away from the symbol
    rim = np.maximum(np.abs(cx), np.abs(cy))
    order = [i for i in np.argsort(-rim) if .0025 < area[i] < .040 and rim[i] > .36]
    fall, taken = [], []
    for i in order:
        if all(np.hypot(cx[i] - cx[j], cy[i] - cy[j]) > .22 for j in taken):
            fall.append(i)
            taken.append(i)
        if len(fall) == 4:
            break
    chip = np.isin(l3, fall)
    lean = lambda g: (lambda q: rng.uniform(-1, 1, (q[1].max() + 1, 2))[q[1].reshape(g.shape)])(np.unique(g, return_inverse=True))
    t1, t3 = lean(g1), np.clip(lean(g2) * .6 + lean(g3) * .8, -1, 1)
    k = BIG // N
    lines = np.stack([np.minimum(q, REACH).reshape(N, k, N, k).mean((1, 3)) / REACH for q in d] + [chip.reshape(N, k, N, k).mean((1, 3))], -1)
    near = lambda t: t[k // 2::k, k // 2::k] * .5 + .5
    print("pieces", len(np.unique(g1)), len(np.unique(g2)), len(ids3), "falling", len(fall))
    return lines[::-1], np.concatenate([near(t1), near(t3)], -1)[::-1]


a, b = half(False, 5), half(True, 8)
for name, q in (("crack_lines", 0), ("crack_shards", 1)):
    Image.fromarray((np.concatenate([a[q], b[q]], 1) * 255 + .5).astype(np.uint8), "RGBA").save(os.path.join(OUT, name + ".png"))
if len(sys.argv) > 1:
    rows = []
    for lv in (1, 2, 3):
        L = np.concatenate([a[0], b[0]], 1)
        im = np.ones(L.shape[:2])
        for i, w in enumerate(((.014, 0, 0), (.022, .013, 0), (.032, .021, .012))[lv - 1]):
            im *= np.clip((L[..., i] * REACH - w) / .004 + .5, 0, 1) if w else 1
        if lv == 3:
            im *= 1 - L[..., 3]
        rows.append(im)
    Image.fromarray((np.concatenate(rows) * 255).astype(np.uint8)).save(sys.argv[1])
