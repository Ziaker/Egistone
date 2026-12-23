"""The Eye of Ra's third curse (GDD 8.4), from the approved eye of the stones (tools/art/stones/glyph_eye.png).

Output: assets/art/vfx/ra_eye.png. R = signed depth of the brow and of the marks under the eye, G = signed depth of the
almond (0.5 = the edge). scripts/fx/ra_eye.gdshader opens the almond and sets the lines on fire.

python tools/art/make_ra_eye.py
"""
from pathlib import Path

import numpy as np
from PIL import Image
from scipy import ndimage as nd

ROOT = Path(__file__).resolve().parents[2]
m = np.asarray(Image.open(ROOT / "tools/art/stones/glyph_eye.png").convert("L")) > 127
yy, xx = np.mgrid[-46:47, -46:47]
ball = xx * xx + yy * yy <= 46 * 46
almond = nd.binary_opening(m, ball)
almond = nd.binary_dilation(almond, iterations=6) & m
lines = m & ~almond
lab, n = nd.label(lines)
size = nd.sum(lines, lab, range(1, n + 1))
lines = np.isin(lab, [i + 1 for i in range(n) if size[i] > 1500])      # no crumbs of the opening
lines = nd.binary_dilation(lines, iterations=3)

BOX = (92, 92, 972, 972)        # room for the tongues of fire around the glyph
UNIT = 1024 / 64.0


def depth(k):
    return nd.distance_transform_edt(k) - nd.distance_transform_edt(~k)


r = np.clip(depth(lines) / (2.0 * UNIT) * 0.5 + 0.5, 0, 1)
g = np.clip(depth(almond) / (8.0 * UNIT) * 0.5 + 0.5, 0, 1)
im = Image.fromarray((np.dstack([r, g, np.zeros_like(r)]) * 255).astype(np.uint8)).crop(BOX).resize((512, 512), Image.LANCZOS)
im.save(ROOT / "assets/art/vfx/ra_eye.png")
ys, xs = np.where(almond)
k = 1.0 / (BOX[2] - BOX[0])
print("almond (uv): x %.3f..%.3f y %.3f..%.3f" % ((xs.min() - 92) * k, (xs.max() - 92) * k, (ys.min() - 92) * k, (ys.max() - 92) * k))
