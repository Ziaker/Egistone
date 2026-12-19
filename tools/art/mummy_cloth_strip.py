"""Painterly crimson linen strip texture for the red mummy's thrown bandages (VFX).

Matches the baked cloth of the in-game red mummy stone (tools/art/mummy_stone_blender.py):
matte crimson panels, rolled lighter edge, darker turned-under edge, soft lengthwise folds and
sparse ink seams. Tileable along Y (length); UV.x runs across the strip (0 = lit rolled edge,
1 = shaded edge) and UV.y along it. No glow, no orange: palette sampled from the in-game tile.

Output: assets/art/vfx/mummy_cloth_strip.png (256 x 512, RGB).

Run: python tools/art/mummy_cloth_strip.py
"""
import os

import numpy as np
from PIL import Image

W, H = 256, 512
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "art", "vfx", "mummy_cloth_strip.png")

# sRGB palette measured on the lit mummy tile in game
C_LIT = np.array([196, 66, 41], float) / 255.0      # sun-caught cloth / rolled lip
C_BODY = np.array([157, 46, 30], float) / 255.0     # main crimson body
C_MID = np.array([136, 38, 27], float) / 255.0
C_DARK = np.array([98, 28, 22], float) / 255.0      # turned-under shade
C_DEEP = np.array([68, 19, 16], float) / 255.0      # deep fold valley
C_INK = np.array([40, 16, 13], float) / 255.0       # ink seam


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
    v = yy / float(H)                       # along the strip, 0..1 periodic

    # ---- base across-strip form: lit rolled side (u=0) -> shaded edge (u=1) ----------------------
    tone = np.ones((H, W, 3), float)
    img = np.empty((H, W, 3), float)
    # three-stop across gradient
    t1 = smooth(u / 0.42)
    t2 = smooth((u - 0.42) / 0.58)
    cross = lerp(C_LIT[None, None, :], C_BODY[None, None, :], t1[..., None])
    cross = lerp(cross, C_DARK[None, None, :], t2[..., None])
    img[:] = cross
    # rolled lip: narrow sun-caught band just inside the lit edge; shadow groove beside it
    lip = np.exp(-((u - 0.115) / 0.055) ** 2)
    groove = np.exp(-((u - 0.235) / 0.050) ** 2)
    img = lerp(img, C_LIT[None, None, :] * 1.06, (0.55 * lip)[..., None])
    img = lerp(img, C_DEEP[None, None, :], (0.30 * groove)[..., None])
    # shaded side falls to deep under the turned edge
    under = smooth((u - 0.80) / 0.20)
    img = lerp(img, C_DEEP[None, None, :], (0.55 * under)[..., None])

    # ---- wavy lengthwise folds (periodic in v) ---------------------------------------------------
    # each fold: a sinuous line across the strip; light ridge on one flank, dark valley on the other,
    # a few carry a thin ink crease like the seams of the baked tile cloth.
    folds = [
        # x0, amp, freq, phase, width, light, dark, ink
        (0.34, 0.075, 1, 0.6, 0.060, 0.42, 0.36, 0.55),
        (0.62, 0.090, 1, 2.9, 0.070, 0.30, 0.46, 0.42),
        (0.80, 0.050, 2, 4.1, 0.045, 0.20, 0.34, 0.0),
        (0.48, 0.060, 2, 1.15, 0.032, 0.22, 0.25, 0.0),
    ]
    tau = 2 * np.pi
    for x0, amp, freq, phase, width, k_light, k_dark, k_ink in folds:
        xf = x0 + amp * np.sin(tau * (freq * v) + phase) + 0.42 * amp * np.sin(tau * ((freq + 1) * v) + phase * 1.9 + 0.8)
        d = (u - xf) / width
        valley = np.exp(-((d + 0.75) / 0.85) ** 2)
        ridge = np.exp(-((d - 0.95) / 0.80) ** 2)
        img = lerp(img, C_DEEP[None, None, :], (k_dark * valley)[..., None])
        img = img + ridge[..., None] * np.array([0.16, 0.060, 0.030])[None, None, :] * k_light
        if k_ink > 0.0:
            # broken ink seam riding the fold valley (dashes leave the seam breathing)
            seg = 0.55 + 0.45 * np.sin(tau * (2 * v) + phase * 2.3 + 0.4)
            seg = smooth((seg - 0.30) / 0.35)
            line = np.exp(-(d / 0.16) ** 2) * seg * k_ink
            img = lerp(img, C_INK[None, None, :], (0.78 * line)[..., None])

    # ---- two short diagonal creases (painted folds across the band) ------------------------------
    for v0, slope, w_ in ((0.22, 0.42, 0.045), (0.71, -0.36, 0.038)):
        dd = (v - v0 - slope * (u - 0.5))
        dd = (dd + 0.5) % 1.0 - 0.5
        crease = np.exp(-(dd / w_) ** 2)
        flank = np.exp(-((dd - w_ * 1.9) / (w_ * 1.4)) ** 2)
        img = img + flank[..., None] * np.array([0.10, 0.036, 0.018])[None, None, :]
        img = lerp(img, C_DEEP[None, None, :], (0.40 * crease)[..., None])

    # ---- painted mottling, brush streaks, linen grain (all periodic along v) ---------------------
    mott = fbm(101)
    img = img * (1.0 + 0.17 * mott[..., None])
    # warm/cool drift: lit patches lean a bit more orange, shade leans plum
    warm = fbm(207, octaves=((5, 6, 0.6), (11, 15, 0.4)))
    img = img + warm[..., None] * np.array([0.060, 0.016, 0.004])[None, None, :]
    # brush streaks: strongly stretched along the strip
    streak = periodic_noise(311, 32, 6) - 0.5
    img = img * (1.0 + 0.16 * streak[..., None])
    streak2 = periodic_noise(367, 64, 10) - 0.5
    img = img * (1.0 + 0.07 * streak2[..., None])
    # faint linen weave: tiny periodic cross-hatch (relaxed so it reads as cloth up close)
    weave = 0.5 + 0.5 * np.sin(tau * yy / 4.0) * np.sin(tau * xx / 5.0 + 0.6)
    img = img * (1.0 - 0.045 * weave[..., None])

    # clip below the bloom threshold (matte cloth, no glow)
    img = np.clip(img, 0.0, 0.86)
    out = Image.fromarray((img * 255.0 + 0.5).astype(np.uint8), "RGB")
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    out.save(OUT)
    print("saved", os.path.normpath(OUT), out.size)

    # quick preview: raw texture + how it reads at game scale (13 px wide strip, zoomed 4x)
    prev = Image.new("RGB", (W + 40 + 13 * 12 + 20, 560), (43, 30, 56))
    prev.paste(out, (10, 24))
    small = out.resize((13, 140), Image.LANCZOS)
    tiled = Image.new("RGB", (13, 140 * 3))
    for i in range(3):
        tiled.paste(small, (0, i * 140))
    big = tiled.resize((13 * 12, 140 * 3), Image.NEAREST)
    prev.paste(big, (W + 40, 24))
    prev.save(os.path.join(os.path.dirname(__file__), "_mummy_cloth_strip_preview.png"))


if __name__ == "__main__":
    main()
