"""Paints the khekher frieze that marks the top of the tower (scripts/fx/brim_frieze.gd): numpy + Pillow.
  python tools/art/brim_frieze.py
Knotted bundles over a band of coloured rectangles, as on the walls of the tombs. References in docs/art-references.md."""
from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parents[2] / "assets/art/well/brim_frieze.png"
U = 320
X0, X1, Y1 = -1.0, 7.0, 0.5              # what the picture covers, in cells (BrimFrieze.PIC); the limit is y = 0
Y0 = -0.4                                # painted lower than it shows, so that the wear does not change
INK, CREAM, GOLD, RED, BLUE, TEAL = "#2a1512", "#efe5cf", "#e9b84c", "#b5462c", "#2f5ea6", "#3a9a95"


def rgb(h):
    return np.array([int(h[i:i + 2], 16) / 255 for i in (1, 3, 5)], np.float32)


def noise(w, h, cell, seed):
    r = np.random.default_rng(seed)
    g = Image.fromarray((r.random((max(2, int(h / cell) + 2), max(2, int(w / cell) + 2))) * 255).astype(np.uint8))
    return np.asarray(g.resize((w, h), Image.BICUBIC), np.float32) / 255


def ss(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


class Paint:
    def __init__(self, x0, x1, y0, y1, base):
        self.w, self.h = int((x1 - x0) * U), int((y1 - y0) * U)
        self.x, self.y = np.meshgrid(x0 + (np.arange(self.w) + 0.5) / U, y1 - (np.arange(self.h) + 0.5) / U)
        self.wob = (noise(self.w, self.h, 26, 3) - 0.5) * 0.012          # the hand is never perfectly steady
        self.c = np.ones((self.h, self.w, 3), np.float32) * rgb(base)

    def fill(self, d, col, k=1.0):
        """d < 0 is inside"""
        m = ss(1.0 / U, -1.0 / U, d + self.wob * 0.5) * k
        self.c += (rgb(col) - self.c) * m[..., None]

    def line(self, d, w, col=INK, k=1.0):
        t = w * (0.7 + 0.6 * noise(self.w, self.h, 40, 21))
        self.fill(np.abs(d) - t, col, k)

    def box(self, x0, x1, y0, y1):
        return np.maximum(np.maximum(x0 - self.x, self.x - x1), np.maximum(y0 - self.y, self.y - y1))

    def finish(self, file, wear=0.10):
        grain = noise(self.w, self.h, 2.2, 5) * 0.6 + noise(self.w, self.h, 9, 6) * 0.4
        self.c *= (0.90 + 0.20 * grain)[..., None]
        chips = ss(0.80, 0.84, noise(self.w, self.h, 4, 11) * 0.70 + noise(self.w, self.h, 34, 12) * 0.38)
        self.c += (rgb("#d9bd8e") - self.c) * (chips * wear * 6.0).clip(0, 0.75)[..., None]
        Image.fromarray((self.c[: int(Y1 * U)].clip(0, 1) * 255).astype(np.uint8)).save(file)


KH_W, KH_Y0, KH_H = 1 / 3, 0.150, 0.262
#           height  half width (in KH_W)
KH = [(0.00, 0.40), (0.14, 0.40), (0.30, 0.17), (0.38, 0.17), (0.50, 0.33), (0.62, 0.35), (0.74, 0.15), (0.80, 0.15), (0.90, 0.34), (0.99, 0.44), (1.05, 0.41), (1.09, 0.27), (1.10, 0.10)]


def friso():
    p = Paint(X0, X1, Y0, Y1, CREAM)
    hs, ws = [k[0] for k in KH], [k[1] for k in KH]
    wall = p.c.copy() * 0 + rgb("#e3c48c")
    shape = np.ones((p.h, p.w), np.float32)
    n = int(round((X1 - X0) / KH_W))
    for i in range(n + 1):
        cx = 3.0 + (i - n // 2) * KH_W
        u = (p.x - cx) / KH_W
        v = (p.y - KH_Y0) / KH_H
        near = np.abs(u) <= 0.5
        body = BLUE if i % 2 else TEAL
        half = np.interp(v, hs, ws)
        for a, b, col in [(-0.1, 0.26, body), (0.26, 0.40, RED), (0.40, 0.70, CREAM), (0.70, 0.83, RED), (0.83, 1.2, body)]:
            p.fill(np.where(near, np.maximum(a - v, v - b) * KH_H, 1.0), col)
        eye = np.hypot(u * KH_W, (v - 0.56) * KH_H)                      # the round knot in the middle of the bundle
        p.fill(np.where(near, eye - 0.036, 1.0), GOLD if i % 2 else RED)
        p.line(np.where(near, eye - 0.036, 1.0), 0.0045)
        for e in (0.26, 0.40, 0.70, 0.83):
            p.line(np.where(near, (v - e) * KH_H, 1.0), 0.005)
        for s in (-0.2, 0.0, 0.2):                                       # the reeds
            p.line(np.where(near & ((v < 0.26) | (v > 0.83)), (u - s * np.where(v < 0.5, 1, half / 0.34)) * KH_W, 1.0), 0.0028)
        shape = np.minimum(shape, np.where(near, np.maximum((np.abs(u) - half) * KH_W, (v - 1.08) * KH_H), 1.0))
    m = ss(-1.0 / U, 1.0 / U, shape)                 # what is not a bundle is the wall
    p.c += (wall - p.c) * m[..., None]
    p.line(shape, 0.0075)
    top = KH_Y0 + KH_H * 1.16
    p.fill(top - p.y, RED)
    p.line(top - p.y, 0.006)
    p.fill(p.y - 0.150, GOLD)
    seq = [BLUE, CREAM, RED, CREAM, TEAL, CREAM]
    w = 0.2
    for i in range(int((X1 - X0) / w) + 1):
        a = X0 + i * w
        p.fill(p.box(a + 0.010, a + w - 0.010, 0.052, 0.128), seq[i % 6])
        p.line(p.box(a + 0.010, a + w - 0.010, 0.052, 0.128), 0.0052)
    p.fill(p.y - 0.036, GOLD)
    p.line(p.y - 0.036, 0.005)
    p.line(p.y - 0.142, 0.005)
    p.finish(OUT)


if __name__ == "__main__":
    friso()
    print(OUT)
