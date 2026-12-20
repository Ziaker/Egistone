"""Painterly aged-linen bandage strip texture for the Linen Bindings (Amarras de Linho) 3D wrap prototypes.

Companion of mummy_cloth_strip.py (crimson red mummy): same UV contract - UV.x runs across the strip
(0 = sun-caught rolled edge, 1 = turned-under shaded edge), UV.y runs along the strip and tiles
seamlessly. Palette: pale mummy linen / papyrus beige, sepia ink seams, soft water stains and grime
on the rolled edges. Matte, no glow.

Output: assets/art/vfx/linen_wrap_strip.png (256 x 512, RGB).

Run: python tools/art/linen_wrap_strip.py
"""
import os

import numpy as np
from PIL import Image

W, H = 256, 512
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "art", "vfx", "linen_wrap_strip.png")

# aged mummy-linen palette (warm ivory -> beige shade -> sepia ink)
C_LIT = np.array([0.972, 0.936, 0.850], float)     # sun-caught cloth / rolled lip
C_BODY = np.array([0.906, 0.850, 0.735], float)    # main linen body
C_MID = np.array([0.836, 0.768, 0.642], float)
C_DARK = np.array([0.710, 0.632, 0.508], float)    # turned-under shade
C_DEEP = np.array([0.545, 0.455, 0.340], float)    # deep fold valley
C_INK = np.array([0.300, 0.190, 0.125], float)     # ink seam
C_STAIN = np.array([0.640, 0.520, 0.380], float)   # water / age stain
LIGHT_ADD = np.array([0.120, 0.100, 0.060], float)  # warm highlight flank


def periodic_noise(seed: int, gx: int, gy: int) -> np.ndarray:
    """Smooth value noise on a gx x gy lattice, periodic in both axes, sampled to W x H."""
    rng = np.random.default_rng(seed)
    g = rng.random((gy, gx))
    ys = np.linspace(0, gy, H, endpoint=False)
    xs = np.linspace(0, gx, W, endpoint=False)
    y0 = np.floor(ys).astype(int) % gy
    x0 = np.floor(xs).astype(int) % gx
    y1 = (y0 + 1) % gy
    x1 = (x0 + 1) % gx
    fy = ys - np.floor(ys)
    fx = xs - np.floor(xs)
    fy = fy * fy * (3 - 2 * fy)
    fx = fx * fx * (3 - 2 * fx)
    a = g[np.ix_(y0, x0)]
    b = g[np.ix_(y0, x1)]
    c = g[np.ix_(y1, x0)]
    d = g[np.ix_(y1, x1)]
    top = a * (1 - fx)[None, :] + b * fx[None, :]
    bot = c * (1 - fx)[None, :] + d * fx[None, :]
    return top * (1 - fy)[:, None] + bot * fy[:, None]


def fbm(seed: int, octaves=((6, 8, 0.55), (14, 22, 0.28), (36, 60, 0.17))) -> np.ndarray:
    out = np.zeros((H, W))
    for i, (gx, gy, amp) in enumerate(octaves):
        out += amp * periodic_noise(seed + i * 17, gx, gy)
    return out - out.mean()


def lerp(a, b, t):
    return a + (b - a) * t


def smooth(t):
    t = np.clip(t, 0.0, 1.0)
    return t * t * (3 - 2 * t)


def main() -> None:
    yy, xx = np.mgrid[0:H, 0:W]
    u = xx / (W - 1.0)                      # across the strip
    v = yy / float(H)                       # along the strip, 0..1 periodic (tiles)

    # ---- base across-strip form: lit rolled side (u=0) -> shaded edge (u=1) ----------------------
    img = np.empty((H, W, 3), float)
    t1 = smooth(u / 0.42)
    t2 = smooth((u - 0.42) / 0.58)
    cross = lerp(C_LIT[None, None, :], C_BODY[None, None, :], t1[..., None])
    cross = lerp(cross, C_MID[None, None, :], t2[..., None])
    img[:] = cross
    # rolled lip: narrow sun-caught band just inside the lit edge; shadow groove beside it
    lip = np.exp(-((u - 0.115) / 0.052) ** 2)
    groove = np.exp(-((u - 0.225) / 0.046) ** 2)
    img = lerp(img, C_LIT[None, None, :] * 1.04, (0.62 * lip)[..., None])
    img = lerp(img, C_DEEP[None, None, :], (0.26 * groove)[..., None])
    # the shaded half falls away to the turned-under edge
    under = smooth((u - 0.66) / 0.34)
    img = lerp(img, C_DARK[None, None, :], (0.72 * under)[..., None])
    under2 = smooth((u - 0.86) / 0.14)
    img = lerp(img, C_DEEP[None, None, :], (0.58 * under2)[..., None])

    # ---- wavy lengthwise folds (periodic in v) ----------------------------------------------------
    folds = [
        # x0, amp, freq, phase, width, light, dark, ink
        (0.32, 0.070, 1, 0.4, 0.055, 0.44, 0.32, 0.46),
        (0.58, 0.085, 1, 2.7, 0.062, 0.30, 0.42, 0.40),
        (0.78, 0.050, 2, 4.0, 0.042, 0.20, 0.32, 0.0),
        (0.47, 0.055, 2, 1.05, 0.030, 0.22, 0.25, 0.0),
        (0.68, 0.040, 3, 0.9, 0.026, 0.16, 0.20, 0.0),
    ]
    tau = 2 * np.pi
    for x0, amp, freq, phase, width, k_light, k_dark, k_ink in folds:
        xf = x0 + amp * np.sin(tau * (freq * v) + phase) + 0.42 * amp * np.sin(tau * ((freq + 1) * v) + phase * 1.9 + 0.8)
        d = (u - xf) / width
        valley = np.exp(-((d + 0.75) / 0.85) ** 2)
        ridge = np.exp(-((d - 0.95) / 0.80) ** 2)
        img = lerp(img, C_DEEP[None, None, :], (k_dark * valley)[..., None])
        img = img + ridge[..., None] * LIGHT_ADD[None, None, :] * k_light
        if k_ink > 0.0:
            seg = 0.55 + 0.45 * np.sin(tau * (2 * v) + phase * 2.3 + 0.4)
            seg = smooth((seg - 0.30) / 0.35)
            line = np.exp(-(d / 0.15) ** 2) * seg * k_ink
            img = lerp(img, C_INK[None, None, :], (0.58 * line)[..., None])

    # ---- soft painted folds across the band (very subtle, so the tile never reads as a pattern) ----
    for v0, slope, w_ in ((0.22, 0.42, 0.055), (0.71, -0.36, 0.048)):
        dd = (v - v0 - slope * (u - 0.5))
        dd = (dd + 0.5) % 1.0 - 0.5
        crease = np.exp(-(dd / w_) ** 2)
        flank = np.exp(-((dd - w_ * 1.9) / (w_ * 1.4)) ** 2)
        img = img + flank[..., None] * np.array([0.045, 0.036, 0.022])[None, None, :]
        img = lerp(img, C_DEEP[None, None, :], (0.20 * crease)[..., None])

    # ---- mottling, warm drift, brush streaks ------------------------------------------------------
    mott = fbm(101)
    img = img * (1.0 + 0.11 * mott[..., None])
    warm = fbm(207, octaves=((5, 6, 0.6), (11, 15, 0.4)))
    img = img + warm[..., None] * np.array([0.045, 0.026, 0.002])[None, None, :]
    streak = periodic_noise(311, 32, 6) - 0.5
    img = img * (1.0 + 0.12 * streak[..., None])
    streak2 = periodic_noise(367, 64, 10) - 0.5
    img = img * (1.0 + 0.05 * streak2[..., None])

    # ---- aged water stains and grime toward the rolled edges --------------------------------------
    stain_n = fbm(419, octaves=((5, 5, 0.55), (11, 9, 0.30), (24, 19, 0.15)))
    stain = smooth((stain_n - 0.02) / 0.16)
    stain *= 0.65 + 0.35 * periodic_noise(431, 9, 14)
    img = lerp(img, C_STAIN[None, None, :] * 0.96, (0.34 * stain)[..., None])
    # ring-like tide marks on the biggest stains (thin darker rims)
    rim = np.exp(-((stain_n - 0.035) / 0.022) ** 2)
    img = lerp(img, C_STAIN[None, None, :] * 0.72, (0.30 * rim)[..., None])
    # grime hugging the rolled edge (u near 1) and a lighter dusting near the lit edge (u near 0)
    grime = smooth((u - 0.90) / 0.10) * (0.35 + 0.65 * (0.5 + 0.5 * periodic_noise(457, 18, 10)))
    img = lerp(img, C_DEEP[None, None, :], (0.45 * grime)[..., None])
    dust = np.exp(-((u - 0.03) / 0.05) ** 2) * (0.4 + 0.6 * periodic_noise(461, 14, 9))
    img = lerp(img, C_LIT[None, None, :] * 1.05, (0.35 * dust)[..., None])

    # ---- linen weave: cross-hatch threads + slight irregularity ------------------------------------
    thread_v = 0.5 + 0.5 * np.sin(tau * yy / 3.0 + 0.35 * np.sin(tau * xx / 9.0))
    thread_h = 0.5 + 0.5 * np.sin(tau * xx / 4.0 + 0.30 * np.sin(tau * yy / 11.0) + 0.6)
    weave = thread_v * thread_h
    warp = periodic_noise(509, 46, 12) - 0.5
    img = img * (1.0 - (0.060 + 0.035 * warp[..., None]) * weave[..., None])
    img = img * (1.0 + 0.04 * (thread_v - thread_h)[..., None] * np.array([1.0, 0.94, 0.82])[None, None, :])

    # clip below the bloom threshold (matte cloth, no glow)
    img = np.clip(img, 0.0, 0.88)
    out = Image.fromarray((img * 255.0 + 0.5).astype(np.uint8), "RGB")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    out.save(OUT)
    print("saved", os.path.normpath(OUT), out.size)

    # quick preview: raw texture + how it reads as a 34 px wide / 300 px tall band
    prev = Image.new("RGB", (W + 40 + 240, 560), (43, 30, 56))
    prev.paste(out, (10, 24))
    small = out.resize((34, 136), Image.LANCZOS)
    tiled = Image.new("RGB", (34, 136 * 3))
    for i in range(3):
        tiled.paste(small, (0, i * 136))
    prev.paste(tiled.resize((34 * 4, 136 * 3), Image.NEAREST), (W + 50, 24))
    prev.save(os.path.join(os.path.dirname(__file__), "_linen_wrap_strip_preview.png"))


if __name__ == "__main__":
    main()
