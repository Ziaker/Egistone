"""Generates the full-screen sand art used by sand option 2 (sand as the filter's base image).

Same palette and ripple/swell/streamer maths as prototypes/egistone/sand_front.gdshader (crest, trough, drift_col,
asymmetric wind ripples, rolling swells, wind streamers), baked into a still image at the photos' size so the
background filter (prototypes/bg_lab/bg_lab.gdshader) can distort it like one of the creator's photos.

Output: prototypes/bg_lab/photos/areia.png  (941x1672)
Run: python tools/art/make_sand_art.py
"""
import os

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "prototypes", "bg_lab", "photos", "areia.png")

W, H = 941, 1672
SCALE = 70.0          # pixels per sand "world" unit
CREST = np.array([0.925, 0.725, 0.51])
TROUGH = np.array([0.82, 0.58, 0.39])
DRIFT = np.array([0.95, 0.78, 0.58])


def hash2(x, y):
    v = np.sin(x * 127.1 + y * 311.7) * 43758.5453
    return v - np.floor(v)


def vnoise(x, y):
    ix, iy = np.floor(x), np.floor(y)
    fx, fy = x - ix, y - iy
    ux = fx * fx * (3.0 - 2.0 * fx)
    uy = fy * fy * (3.0 - 2.0 * fy)
    a = hash2(ix, iy)
    b = hash2(ix + 1.0, iy)
    c = hash2(ix, iy + 1.0)
    d = hash2(ix + 1.0, iy + 1.0)
    return (a * (1.0 - ux) + b * ux) * (1.0 - uy) + (c * (1.0 - ux) + d * ux) * uy


def fbm(x, y):
    s = np.zeros_like(x)
    a = 0.5
    px, py = x.copy(), y.copy()
    for _ in range(3):
        s += a * vnoise(px, py)
        px = px * 2.03 + 1.7
        py = py * 2.03 + 1.7
        a *= 0.5
    return s


def asym(t):
    out = np.empty_like(t)
    m = t < 0.78
    out[m] = np.sin(t[m] / 0.78 * 1.5708)
    tt = (t[~m] - 0.78) / 0.22
    out[~m] = 1.0 - np.power(tt, 0.55)
    return out


def smoothstep(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def main():
    xs = (np.arange(W, dtype=np.float64) + 0.5) / SCALE
    ys = (np.arange(H, dtype=np.float64) + 0.5) / SCALE
    px, py = np.meshgrid(xs, ys)
    wd = np.array([0.86, -0.51])
    wd = wd / np.linalg.norm(wd)
    wn = np.array([-wd[1], wd[0]])
    along = px * wd[0] + py * wd[1]
    across = px * wn[0] + py * wn[1]
    # rolling swells (two trains, bent crests)
    warp = fbm(px * 0.3, py * 0.3) * 0.9
    s1 = np.mod(along / 2.2 + warp * 0.3 + np.sin(across * 0.7) * 0.12, 1.0)
    s2 = np.mod((along * 0.85 + across * 0.5) / 1.32 + warp * 0.2, 1.0)
    swell = asym(s1) * (0.75 + 0.25 * fbm(px * 0.5 + 9.0, py * 0.5 + 9.0)) + asym(s2) * 0.22
    # asymmetric wind ripples
    phase = along / 0.5 + fbm(px * 0.4, py * 0.4) * 2.2 + fbm(px * 1.3 + 5.0, py * 1.3 + 5.0) * 0.35
    rip = asym(np.mod(phase, 1.0))
    # wind streamers (gusting veils, stretched downwind)
    gust = smoothstep(0.3, 0.75, vnoise(along * 0.35, across * 0.6 + 3.0))
    qy = across + np.sin(along * 1.1) * 0.18 + (vnoise(along * 0.6, across * 0.8) - 0.5) * 0.5
    strv = vnoise(along * 1.2, qy * 6.5) * vnoise(along * 0.7 + 7.0, qy * 3.2)
    streak = smoothstep(0.2, 0.55, strv) * gust
    # colour: trough -> crest by swell + ripple profile, paler drifting sand in the streamers
    g = smoothstep(0.1, 0.9, np.clip(swell * 0.5 + rip * 0.5, 0.0, 1.0))
    col = TROUGH[None, None, :] + (CREST - TROUGH)[None, None, :] * g[:, :, None]
    k = np.clip(streak * 0.7, 0.0, 1.0)[:, :, None]
    col = col * (1.0 - k) + DRIFT[None, None, :] * k
    # subtle grain
    grain = (hash2(np.floor(px * SCALE), np.floor(py * SCALE)) - 0.5) * 0.025
    col = np.clip(col + grain[:, :, None], 0.0, 1.0)
    img = Image.fromarray((col * 255.0 + 0.5).astype(np.uint8), "RGB")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    img.save(OUT)
    print("sand art written", OUT, img.size)


if __name__ == "__main__":
    main()
