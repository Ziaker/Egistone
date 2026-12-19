"""Paints the albedo of the three pillar options (tools/art/pillars_nilo_spec.py) into
assets/art/pillars/<option>_albedo.png. u = around the axis (0.5 faces the camera), v = height (row 0 = top).
Run: python -I tools/art/pillars_nilo_tex.py
"""
import math
import os
import sys

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import pillars_nilo_spec as S  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(HERE))
OUT = os.path.join(ROOT, "assets", "art", "pillars")
GLYPHS = os.path.join(ROOT, "assets", "ui", "stone")
W, H = 1024, 2048
TAU = math.tau
RNG = np.random.default_rng(18122026)

# kit palette (interface.css)
BROWN, CREAM = "#402433", "#fff0ca"
PETROL, RED, GOLD, AQUA = "#1b5966", "#b64332", "#f5bf64", "#64cec4"


def rgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], np.float32) / 255.0


def noise(sig, aniso=(1.0, 1.0)):
    n = gaussian_filter(RNG.standard_normal((H, W)).astype(np.float32), (sig * aniso[0], sig * aniso[1]), mode="wrap")
    return n / (n.std() + 1e-6)


class Canvas:
    def __init__(self, spec):
        self.z0, self.z1 = spec["z0"], spec["z1"]
        self.img = np.zeros((H, W, 3), np.float32)
        v = (np.arange(H) + 0.5) / H
        u = (np.arange(W) + 0.5) / W
        self.Z = (self.z1 - v * (self.z1 - self.z0))[:, None] * np.ones((1, W), np.float32)
        self.PHI = ((u - 0.5) * TAU)[None, :] * np.ones((H, 1), np.float32)
        self.U = u[None, :] * np.ones((H, 1), np.float32)

    def row(self, z):
        return int(round((self.z1 - z) / (self.z1 - self.z0) * H))

    def px_per_unit_v(self):
        return H / (self.z1 - self.z0)

    def fill(self, mask, colour, a=1.0):
        c = rgb(colour) if isinstance(colour, str) else colour
        m = (mask.astype(np.float32) * a)[..., None]
        self.img = self.img * (1 - m) + c * m

    def mul(self, f):
        self.img *= f[..., None] if f.ndim == 2 else f

    def glyph(self, name, cu, cz, h_units, w_px, colour, outline=None):
        g = Image.open(os.path.join(GLYPHS, f"glyph_{name}.png")).getchannel("A")
        hp = int(h_units * self.px_per_unit_v())
        g = g.resize((w_px, hp), Image.LANCZOS)
        a = np.asarray(g, np.float32) / 255.0
        r0, c0 = self.row(cz) - hp // 2, int(cu * W) - w_px // 2
        sl = (slice(r0, r0 + hp), slice(c0, c0 + w_px))
        if outline is not None:
            o = np.clip(gaussian_filter(a, 1.6) * 3.0, 0, 1)
            self.img[sl] = self.img[sl] * (1 - o[..., None] * 0.85) + rgb(outline) * o[..., None] * 0.85
        self.img[sl] = self.img[sl] * (1 - a[..., None]) + rgb(colour) * a[..., None]

    def save(self, name):
        os.makedirs(OUT, exist_ok=True)
        out = np.clip(self.img, 0, 1) ** (1 / 1.0)
        Image.fromarray((out * 255).astype(np.uint8), "RGB").save(os.path.join(OUT, name + "_albedo.png"))


def wear(c, amount=0.35):
    """Paint worn off the stone in flecks and patches (the columns at Karnak keep their colour only in places)."""
    w = noise(9) * 0.7 + noise(2) * 0.3
    return np.clip((w - (1.0 - amount * 2.2)) * 1.4, 0, 0.75)


def paint(c, mask, colour, worn=0.3):
    stone = c.img.copy()
    c.fill(mask, colour)
    if worn > 0:
        k = (wear(c, worn) * mask)[..., None]
        c.img = c.img * (1 - k) + stone * k


# ----------------------------------------------------------------------------------------------------- papyrus
def papiro():
    c = Canvas(S.A)
    Z, PHI = c.Z, c.PHI
    base = rgb("#e9c796")
    grain = 0.93 + 0.05 * noise(14) + 0.03 * noise(1.2) + 0.03 * noise(3, (6.0, 0.4))   # fibres run up the stems
    c.img[:] = base * grain[..., None]
    lobes = np.abs(np.cos(4 * PHI)) ** 0.5
    shaft = (Z > -10.5) & (Z < 1.0)
    c.mul(np.where(shaft, 0.74 + 0.26 * lobes, 1.0))                     # creases between the stems
    # tie bands: five painted collars each, brown hairlines between
    cols = [RED, PETROL, GOLD, PETROL, RED]
    for zb in S.BAND_Z[1:]:
        h = S.A_BAND_H
        for k, col in enumerate(cols):
            a = zb - h / 2 + k * h / 5
            paint(c, (Z >= a) & (Z < a + h / 5), col, 0.22)
            c.fill(np.abs(Z - a) < 0.012, BROWN, 0.9)
        c.fill(np.abs(Z - (zb + h / 2)) < 0.012, BROWN, 0.9)
    # bulb base: stipule leaves pointing up, petrol and gold, brown outline
    zb0, zb1 = -12.3, -10.5
    n = 16
    f = (c.U * n) % 1.0
    tip = zb0 + 0.25 + (zb1 - zb0 + 0.3) * (1 - np.abs(f - 0.5) * 2)
    leaf = (Z > zb0 + 0.05) & (Z < tip)
    which = np.floor(c.U * n).astype(int) % 2
    paint(c, leaf & (which == 0), PETROL, 0.1)
    paint(c, leaf & (which == 1), GOLD, 0.1)
    edge = leaf & ~((Z > zb0 + 0.08) & (Z < tip - 0.035) & (np.abs(f - 0.5) < 0.47))
    c.fill(edge, BROWN, 0.85)
    paint(c, (Z > zb0) & (Z < zb0 + 0.14), RED, 0.2)
    # capital: sepals rising from a red collar
    zc0 = -0.4
    paint(c, (Z > zc0) & (Z < zc0 + 0.12), RED, 0.2)
    f2 = (c.U * 16 + 0.5) % 1.0
    tip2 = zc0 + 0.15 + 1.05 * (1 - np.abs(f2 - 0.5) * 2) ** 0.8
    sep = (Z > zc0 + 0.12) & (Z < tip2)
    w2 = np.floor(c.U * 16 + 0.5).astype(int) % 3
    for i, col in enumerate([PETROL, "#3f8a5a", GOLD]):
        paint(c, sep & (w2 == i), col, 0.25)
    c.fill(sep & ~((Z < tip2 - 0.03) & (np.abs(f2 - 0.5) < 0.46)), BROWN, 0.85)
    # abacus and plinth
    c.fill(Z >= 1.0, "#e3c08f")
    c.fill(np.abs(Z - 1.15) < 0.03, RED, 0.9)
    c.mul(np.where(Z < -12.3, 0.88, 1.0))
    c.fill(np.abs(Z - (-12.3)) < 0.015, BROWN, 0.7)
    c.save("papiro")


# ------------------------------------------------------------------------------------------------------- pylon
def pilone():
    c = Canvas(S.B)
    Z, PHI, U = c.Z, c.PHI, c.U
    strata = noise(10, (0.25, 6.0)) * 0.6 + noise(3, (0.4, 4.0)) * 0.4      # sandstone bedding, horizontal
    sand = rgb("#d98a62")
    c.img[:] = sand * (0.94 + 0.06 * strata + 0.03 * noise(1.0))[..., None]
    c.fill(strata > 1.3, "#e7a57c", 0.35)
    c.fill(strata < -1.3, "#c06a4c", 0.35)
    cz = S.B_CORNICE[0]
    body = (Z > S.B["z0"] + 2.0) & (Z < cz)
    # course joints and staggered vertical joints
    for i, j in enumerate(S.b_joints()):
        c.fill(body & (np.abs(Z - j) < 0.018), "#6e3426", 0.85)
    js = [S.B["z0"] + 2.0] + S.b_joints() + [cz]
    for i in range(len(js) - 1):
        off = 0.09 if i % 2 else 0.0
        for k in range(8):
            uu = (k / 8 + off) % 1.0
            if abs(((uu - 0.5) * TAU + math.pi) % (math.pi / 2) - math.pi / 4) < 0.2:
                continue   # no joint through the corner rolls
            c.fill((Z > js[i]) & (Z < js[i + 1]) & (np.abs(U - uu) < 0.0016), "#6e3426", 0.8)
    # corner rolls: bound with red / brown / gold cord (painted torus)
    d = np.min(np.stack([np.abs(np.angle(np.exp(1j * (PHI - (math.pi / 4 + k * math.pi / 2))))) for k in range(4)]), 0)
    roll = d < 0.13
    band = ((Z * 3.2 + U * 40) % 1.0)
    for lo, hi, col in [(0.0, 0.3, RED), (0.3, 0.38, BROWN), (0.38, 0.68, GOLD), (0.68, 0.76, BROWN)]:
        paint(c, body & roll & (band >= lo) & (band < hi), col, 0.25)
    # front panel: painted sunk relief with a column of signs between the spell buttons
    pw = 0.47
    panel = (np.abs(PHI) < pw) & (Z > -11.8) & (Z < cz - 0.35)
    c.mul(np.where(panel, 0.9, 1.0))
    c.fill((np.abs(np.abs(PHI) - pw) < 0.012) & (Z > -11.8) & (Z < cz - 0.35), "#6e3426", 0.8)
    c.fill((np.abs(PHI + pw - 0.025) < 0.012) & (Z > -11.8) & (Z < cz - 0.35), "#f0b48c", 0.7)
    for zz in (-11.8, cz - 0.35):
        c.fill((np.abs(Z - zz) < 0.015) & (np.abs(PHI) < pw), "#6e3426", 0.8)
    signs = [("ankh", RED), ("sun", RED), ("eye", PETROL), ("scarab", PETROL)]
    for (g, col), zb in zip(signs, S.BAND_Z[1:]):
        c.glyph(g, 0.5, zb, 0.82, 124, col, outline=BROWN)
    c.glyph("lotus", 0.5, -10.75, 0.7, 106, GOLD, outline=BROWN)
    # cornice: horizontal torus (cord), cavetto with upright leaves, fillet; winged sun on the front
    tor = (Z >= cz) & (Z < cz + 0.15)
    band2 = ((U * 60 + Z * 2.0) % 1.0)
    paint(c, tor & (band2 < 0.45), RED, 0.15)
    paint(c, tor & (band2 >= 0.5) & (band2 < 0.95), GOLD, 0.15)
    cav = (Z >= cz + 0.15) & (Z < cz + 1.0)
    f = (U * 48) % 1.0
    leaf = cav & (np.abs(f - 0.5) < 0.38) & (Z < cz + 0.88 + 0.08 * np.sqrt(np.clip(1 - (np.abs(f - 0.5) / 0.38) ** 2, 0, 1)))
    w = np.floor(U * 48).astype(int) % 4
    for i, col in enumerate([PETROL, GOLD, RED, GOLD]):
        paint(c, leaf & (w == i), col, 0.18)
    c.fill(cav & ~leaf, "#ecc79c", 0.6)
    c.fill((Z >= cz + 1.0), "#e2a57e")
    c.fill(np.abs(Z - (cz + 1.0)) < 0.012, BROWN, 0.8)
    wing = cav & (np.abs(PHI) < 0.95) & (np.abs(Z - (cz + 0.55)) < 0.2 * (1 - np.abs(PHI) / 0.95) + 0.05)
    paint(c, wing, GOLD, 0.1)
    c.fill(wing & (((Z - cz) * 30) % 1.0 < 0.25), BROWN, 0.5)
    disc = (PHI * 1.35) ** 2 + ((Z - (cz + 0.56)) / 0.2) ** 2 < 1.0
    paint(c, disc & cav, RED, 0.05)
    c.mul(np.where(Z < S.B["z0"] + 2.0, 0.86, 1.0))
    c.save("pilone")


# -------------------------------------------------------------------------------------------------------- djed
def djed():
    c = Canvas(S.C)
    Z, PHI, U = c.Z, c.PHI, c.U
    glaze = np.clip(0.5 + 0.16 * noise(30) + 0.06 * noise(4), 0, 1)   # an even glaze, a little pooling
    c.img[:] = rgb("#36a7a0") * (1 - glaze[..., None]) + rgb("#2f8db0") * glaze[..., None]
    c.mul(0.96 + 0.05 * noise(0.8))                                     # faience speckle
    crackle = np.abs(noise(2.5)) < 0.03
    c.fill(crackle, "#1e6a76", 0.35)
    # incised vertical lines on the shaft
    shaft = (Z > -12.0)
    c.fill(shaft & (((U * 24) % 1.0) < 0.07), "#1d6170", 0.7)
    for zb, rd in S.c_groups():
        for k in range(4):
            a = zb + k * (S.C_DISC_H + S.C_GAP)
            bar = (Z >= a) & (Z <= a + S.C_DISC_H)
            c.fill(bar, "#4cc1b6", 0.85)
            c.mul(np.where(bar, 0.97 + 0.04 * noise(1.5), 1.0))
            c.fill(bar & ((np.abs(Z - a) < 0.014) | (np.abs(Z - a - S.C_DISC_H) < 0.014)), GOLD, 0.95)
            c.fill(bar & (np.abs(Z - a - S.C_DISC_H / 2) < 0.006), "#1d6170", 0.6)
            if k < 3:
                c.fill((Z > a + S.C_DISC_H + 0.012) & (Z < a + S.C_DISC_H + S.C_GAP - 0.012), "#14505c", 0.9)
    c.fill(Z < -12.0, PETROL)
    c.mul(np.where(Z < -12.0, 0.9 + 0.08 * noise(3), 1.0))
    c.fill((np.abs(Z - (-12.0)) < 0.02) | (np.abs(Z - (-12.6)) < 0.02), GOLD, 0.95)
    c.save("djed")


if __name__ == "__main__":
    papiro()
    pilone()
    djed()
    print("written", OUT)
