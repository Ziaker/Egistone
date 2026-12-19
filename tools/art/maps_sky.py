"""Sky-only backdrop for the 3D maps: the approved Nilo painting (assets/ui/nilo/bg_game.webp) above row 385 (sun,
clouds), then the low sky continued down as a warm haze. Everything under the horizon is covered by the map's 3D
diorama, so the painted pyramids, palms and river do not show through. Output: assets/art/maps/sky_clean.webp."""
import os
import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter1d

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
src = np.asarray(Image.open(os.path.join(ROOT, "assets/ui/nilo/bg_game.webp")).convert("RGB")).astype(np.float32)
H, W, _ = src.shape
CUT = 385
out = src.copy()
base = gaussian_filter1d(src[CUT - 12:CUT].mean(axis=0), 40, axis=0)      # the last clean sky rows, smoothed across
haze = np.array([247.0, 196.0, 150.0])                                  # warm horizon haze
for y in range(CUT - 10, H):
    t = np.clip((y - (CUT - 10)) / 70.0, 0, 1)
    row = base * (1 - t) + haze * t
    if y < CUT:
        k = (y - (CUT - 10)) / 10.0
        row = src[y] * (1 - k) + row * k
    out[y] = row
Image.fromarray(np.clip(out, 0, 255).astype(np.uint8)).save(os.path.join(ROOT, "assets/art/maps/sky_clean.webp"), quality=92)
print("ok", W, H)
