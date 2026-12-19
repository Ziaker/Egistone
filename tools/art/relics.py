"""Relic pieces for the Duat Gate board (docs/duat-gate-direction.md).

Each piece is designed as a set of parts (2D shape + height profile + colour), turned into maps that the
relief shader lights in real time:
  relic_<name>_n.png  RGB tangent-space normal (OpenGL, +Y up), A = height 0..1 (vertex displacement)
  relic_<name>_m.png  R = signed distance (0.5 = edge, >0.5 inside), G = ink lines, B = emission, A = 255
  relic_<name>_c.png  RGB albedo
Run: python tools/art/relics.py [out_dir]
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

S = 1024          # design canvas (1 board cell)
SS = 2            # supersampling for the masks
OUT = 512         # map size
SD_RANGE = 48.0   # px (at S) of signed distance encoded either side of the edge


# ---------------- shape helpers ----------------

def canvas():
    im = Image.new("L", (S * SS, S * SS), 0)
    return im, ImageDraw.Draw(im)


def done(im):
    return np.asarray(im.resize((S, S), Image.LANCZOS), dtype=np.float32) / 255.0


def P(pts):
    return [(x * SS, y * SS) for x, y in pts]


def ellipse(cx, cy, rx, ry):
    im, d = canvas()
    d.ellipse([(cx - rx) * SS, (cy - ry) * SS, (cx + rx) * SS, (cy + ry) * SS], fill=255)
    return done(im)


def poly(pts):
    im, d = canvas()
    d.polygon(P(pts), fill=255)
    return done(im)


def stroke(pts, width, round_caps=True):
    im, d = canvas()
    d.line(P(pts), fill=255, width=int(width * SS), joint="curve")
    if round_caps:
        for x, y in (pts[0], pts[-1]):
            r = width * 0.5
            d.ellipse([(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS], fill=255)
    return done(im)


def bezier(p0, p1, p2, n=48):
    t = np.linspace(0, 1, n)[:, None]
    a, b, c = np.array(p0), np.array(p1), np.array(p2)
    pts = (1 - t) ** 2 * a + 2 * (1 - t) * t * b + t ** 2 * c
    return [tuple(p) for p in pts]


def lens(base, angle_deg, length, width, n=64, sharp=0.85):
    """Petal/leaf: rounded base, pointed tip, along `angle` (0 = up)."""
    a = math.radians(angle_deg)
    ax, ay = math.sin(a), -math.cos(a)
    px, py = -ay, ax
    left, right = [], []
    for i in range(n + 1):
        t = i / n
        w = width * 0.5 * math.sin(math.pi * t) ** sharp * (1.0 - 0.25 * t)
        cx, cy = base[0] + ax * length * t, base[1] + ay * length * t
        left.append((cx + px * w, cy + py * w))
        right.append((cx - px * w, cy - py * w))
    return left + right[::-1]


def inside_dist(mask):
    return ndimage.distance_transform_edt(mask > 0.5).astype(np.float32)


def signed_dist(mask):
    b = mask > 0.5
    return (ndimage.distance_transform_edt(b) - ndimage.distance_transform_edt(~b)).astype(np.float32)


# ---------------- height profiles (d = inside distance in px) ----------------

def prof_bevel(d, r):
    k = np.clip(d / r, 0, 1)
    return 1 - (1 - k) ** 2


def prof_tube(d, r):
    k = np.clip(d / r, 0, 1)
    return np.sqrt(1 - (1 - k) ** 2)


def prof_dome(d):
    m = max(float(d.max()), 1.0)
    k = np.clip(d / m, 0, 1)
    return np.sqrt(1 - (1 - k) ** 2)


def prof_roof(d):
    m = max(float(d.max()), 1.0)
    return np.clip(d / m, 0, 1)


class Piece:
    def __init__(self):
        self.h = np.zeros((S, S), np.float32)
        self.col = np.zeros((S, S, 3), np.float32)
        self.sil = np.zeros((S, S), np.float32)
        self.lines = np.zeros((S, S), np.float32)
        self.emit = np.zeros((S, S), np.float32)

    def part(self, mask, height, base=0.0, color=(1, 1, 1), color2=None, grad=None, line=True, emit=0.0):
        """Adds a part on top: where its surface is higher it wins (colour and height)."""
        hp = base + height * (mask > 0.5)
        win = (mask > 0.5) & (hp >= self.h - 1e-4)
        c = np.array(color, np.float32)
        if color2 is not None and grad is not None:
            c2 = np.array(color2, np.float32)
            colmap = c[None, None, :] * (1 - grad[..., None]) + c2[None, None, :] * grad[..., None]
        else:
            colmap = np.broadcast_to(c, (S, S, 3))
        self.col[win] = colmap[win]
        self.h = np.where(win, hp, self.h)
        if line:
            # a part's own contour becomes an ink line where it sits on another part
            edge = (mask > 0.5) & ~ndimage.binary_erosion(mask > 0.5, iterations=5)
            self.lines = np.maximum(self.lines, (edge & win & (self.sil > 0.5)).astype(np.float32))
        self.sil = np.maximum(self.sil, mask)
        if emit > 0:
            self.emit = np.maximum(self.emit, emit * (win.astype(np.float32)))

    def groove(self, mask, depth=0.04, ink=0.8):
        m = (mask > 0.5) & (self.sil > 0.5)
        self.h = np.where(m, self.h - depth, self.h)
        self.lines = np.maximum(self.lines, m.astype(np.float32) * ink)

    def tint(self, mask, color, amount=1.0):
        m = (mask > 0.5)[..., None] & (self.sil > 0.5)[..., None]
        self.col = np.where(m, self.col * (1 - amount) + np.array(color, np.float32) * amount, self.col)

    def save(self, name, out):
        h = ndimage.gaussian_filter(self.h, 1.2)
        h = np.clip(h, 0, None)
        hmax = max(float(h.max()), 1e-3)
        h01 = h / hmax
        # normal from height at design scale: one unit of height = RELIEF px of depth
        relief = 150.0 / hmax
        gy, gx = np.gradient(h * relief)
        nx, ny, nz = -gx, gy, np.ones_like(gx)
        inv = 1.0 / np.sqrt(nx * nx + ny * ny + nz * nz)
        nx, ny, nz = nx * inv, ny * inv, nz * inv
        sd = signed_dist(self.sil)
        sdm = np.clip(0.5 + sd / (2 * SD_RANGE), 0, 1)
        # paint gently below the edge so the outline never samples black albedo
        col = self.col.copy()
        grow = ndimage.distance_transform_edt(self.sil <= 0.5, return_distances=False, return_indices=True)
        col = col[grow[0], grow[1]]
        lines = ndimage.gaussian_filter(self.lines, 1.0)

        def down(a):
            return np.asarray(Image.fromarray(a).resize((OUT, OUT), Image.LANCZOS))

        def u8(a):
            return (np.clip(a, 0, 1) * 255 + 0.5).astype(np.uint8)

        n_rgba = np.dstack([u8(nx * 0.5 + 0.5), u8(ny * 0.5 + 0.5), u8(nz * 0.5 + 0.5), u8(h01)])
        m_rgba = np.dstack([u8(sdm), u8(lines), u8(ndimage.gaussian_filter(self.emit, 1.5)), np.full((S, S), 255, np.uint8)])
        os.makedirs(out, exist_ok=True)
        Image.fromarray(n_rgba, "RGBA").resize((OUT, OUT), Image.LANCZOS).save(os.path.join(out, f"relic_{name}_n.png"))
        Image.fromarray(m_rgba, "RGBA").resize((OUT, OUT), Image.LANCZOS).save(os.path.join(out, f"relic_{name}_m.png"))
        Image.fromarray(u8(col), "RGB").resize((OUT, OUT), Image.LANCZOS).save(os.path.join(out, f"relic_{name}_c.png"))


def hexc(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))


def radial(cx, cy, r):
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)
    return np.clip(np.hypot(x - cx, y - cy) / r, 0, 1)


def vertical(y0, y1):
    y = np.mgrid[0:S, 0:S][0].astype(np.float32)
    return np.clip((y - y0) / (y1 - y0), 0, 1)


# ---------------- the pieces ----------------

def sun():
    p = Piece()
    cx = cy = 512
    rays = np.zeros((S, S), np.float32)
    for k in range(12):
        a = math.radians(k * 30 + 15)
        tip = 445 if k % 2 == 0 else 392
        half = math.radians(9.5 if k % 2 == 0 else 8)
        pts = [(cx + math.sin(a) * tip, cy - math.cos(a) * tip),
               (cx + math.sin(a - half) * 300, cy - math.cos(a - half) * 300),
               (cx + math.sin(a + half) * 300, cy - math.cos(a + half) * 300)]
        rays = np.maximum(rays, poly(pts))
    d = inside_dist(rays)
    p.part(rays, 0.38 * prof_roof(d) / max(prof_roof(d).max(), 1e-3) * 1.0 + 0.04, color=hexc("#f07a2c"),
           color2=hexc("#ffc15a"), grad=radial(cx, cy, 470), line=False)
    disc = ellipse(cx, cy, 335, 335)
    rim = disc * (1 - ellipse(cx, cy, 262, 262))
    face = ellipse(cx, cy, 262, 262)
    p.part(face, 0.30 + 0.10 * prof_dome(inside_dist(face)), color=hexc("#c8331f"), color2=hexc("#e8502e"),
           grad=1 - radial(cx - 60, cy - 70, 300))
    p.part(rim, 0.40 + 0.22 * prof_tube(inside_dist(rim), 36), color=hexc("#f6c453"), color2=hexc("#c98a2a"),
           grad=vertical(180, 850))
    boss = ellipse(cx, cy, 112, 112)
    p.part(boss, 0.42 + 0.30 * prof_dome(inside_dist(boss)), color=hexc("#ffe7a6"), color2=hexc("#ffb43a"),
           grad=radial(cx - 30, cy - 35, 112), emit=0.9)
    ring = ellipse(cx, cy, 190, 190) * (1 - ellipse(cx, cy, 178, 178))
    p.groove(ring, 0.03, 0.55)
    p.sil = np.maximum(p.sil, rays)
    return p


def pyramid():
    p = Piece()
    apex, bl, br = (512, 92), (96, 872), (928, 872)
    tri = poly([apex, bl, br])
    y, x = np.mgrid[0:S, 0:S].astype(np.float32)

    def dline(a, b):
        (x0, y0), (x1, y1) = a, b
        nx, ny = y1 - y0, -(x1 - x0)
        ln = math.hypot(nx, ny)
        return np.abs((x - x0) * nx + (y - y0) * ny) / ln

    dl, dr = dline(apex, bl), dline(apex, br)
    roof = np.minimum(dl, dr)
    base = np.clip((872 - y) / 60.0, 0, 1)
    hh = roof / roof[tri > 0.5].max() * (0.35 + 0.65 * base)
    shade = (x > 512).astype(np.float32)
    p.part(tri, 0.06 + 0.7 * hh, color=hexc("#efc25a"), color2=hexc("#c98f2c"), grad=vertical(92, 872) * 0.6)
    # capstone of electrum
    cap = poly([apex, (512 - 118, 92 + 222), (512 + 118, 92 + 222)])
    p.part(cap, 0.06 + 0.7 * hh + 0.03, color=hexc("#fff4d0"), color2=hexc("#f2cf7a"), grad=vertical(92, 314),
           emit=0.85)
    for k in range(1, 5):
        yy = 314 + k * 112
        half = (yy - 92) / (872 - 92) * 416
        p.groove(stroke([(512 - half + 22, yy), (512 + half - 22, yy)], 9, round_caps=False), 0.015, 0.45)
    p.groove(stroke([(512, 314), (512, 860)], 7, round_caps=False), 0.0, 0.35)
    return p


def scarab():
    p = Piece()
    ink_green = hexc("#173a2a")
    legs = np.zeros((S, S), np.float32)
    for sgn in (-1, 1):
        def X(v):
            return 512 + sgn * v
        legs = np.maximum(legs, stroke([(X(150), 420), (X(300), 360), (X(370), 250)], 38))
        legs = np.maximum(legs, stroke([(X(190), 560), (X(380), 540), (X(450), 610)], 38))
        legs = np.maximum(legs, stroke([(X(170), 720), (X(330), 800), (X(360), 930)], 38))
    p.part(legs, 0.12 + 0.12 * prof_tube(inside_dist(legs), 19), color=ink_green, color2=hexc("#2e5a40"),
           grad=vertical(250, 930), line=False)
    head = ellipse(512, 250, 118, 92) * (vertical(150, 160) > 0.5)
    teeth = np.zeros((S, S), np.float32)
    for k in range(-2, 3):
        teeth = np.maximum(teeth, poly([(512 + k * 46 - 20, 200), (512 + k * 46, 132), (512 + k * 46 + 20, 200)]))
    head = np.maximum(head, teeth)
    p.part(head, 0.2 + 0.1 * prof_dome(inside_dist(head)), color=hexc("#1f5a3c"), color2=hexc("#2f8a57"),
           grad=1 - vertical(140, 330))
    thor = ellipse(512, 360, 218, 118)
    p.part(thor, 0.28 + 0.2 * prof_dome(inside_dist(thor)), color=hexc("#2a7a48"), color2=hexc("#47b06a"),
           grad=1 - radial(470, 320, 230))
    ely = ellipse(512, 622, 236, 272) * (vertical(410, 420) > 0.5)
    p.part(ely, 0.3 + 0.32 * prof_dome(inside_dist(ely)), color=hexc("#2f8f55"), color2=hexc("#62c67a"),
           grad=1 - radial(440, 540, 330))
    p.groove(stroke([(512, 420), (512, 880)], 12, round_caps=False), 0.03, 0.85)
    for sgn in (-1, 1):
        p.groove(stroke(bezier((512 + sgn * 60, 470), (512 + sgn * 170, 600), (512 + sgn * 120, 820), 30), 8), 0.01, 0.35)
    # beetle-shell sheen spots (emission-free, albedo only)
    p.tint(ellipse(430, 520, 46, 70), hexc("#9be6b0"), 0.55)
    p.tint(ellipse(600, 330, 40, 22), hexc("#8fd8a4"), 0.45)
    return p


def ankh():
    p = Piece()
    loop = ellipse(512, 268, 178, 206) * (1 - ellipse(512, 276, 82, 112))
    bar = poly([(150, 420), (874, 420), (874, 556), (150, 556)])
    bar = np.maximum(bar, poly([(130, 396), (210, 432), (210, 544), (130, 580)]))
    bar = np.maximum(bar, poly([(894, 396), (814, 432), (814, 544), (894, 580)]))
    stem = poly([(512 - 72, 500), (512 + 72, 500), (512 + 138, 946), (512 - 138, 946)])
    shape = np.maximum(np.maximum(loop, bar), stem)
    d = inside_dist(shape)
    p.part(shape, 0.1 + 0.55 * prof_tube(d, 62), color=hexc("#2db3ab"), color2=hexc("#147a78"),
           grad=vertical(60, 950) * 0.7, line=False)
    inlay = (d > 22) & (d < 34)
    p.tint(inlay.astype(np.float32), hexc("#f2cf6a"), 1.0)
    p.emit = np.maximum(p.emit, inlay.astype(np.float32) * 0.55)
    p.groove(stroke([(300, 488), (724, 488)], 6, round_caps=False), 0.0, 0.0)
    return p


def eye():
    p = Piece()
    upper = bezier((118, 540), (512, 210), (906, 500), 64)
    lower = bezier((906, 500), (512, 760), (118, 540), 64)
    almond = poly(upper + lower)
    lid = np.maximum(stroke(upper, 52), stroke(lower, 40))
    tail = stroke(bezier((880, 506), (960, 520), (990, 470), 20), 40)
    brow = stroke(bezier((150, 300), (512, 120), (880, 270), 48), 64)
    tear = stroke(bezier((470, 680), (470, 820), (400, 900), 30), 46)
    p.part(almond, 0.2 + 0.12 * prof_dome(inside_dist(almond)), color=hexc("#f3ead2"), color2=hexc("#cfc2a0"),
           grad=radial(512, 470, 420))
    iris = ellipse(512, 492, 132, 132) * almond
    p.part(iris, 0.3 + 0.16 * prof_dome(inside_dist(iris)), color=hexc("#3c74e0"), color2=hexc("#1f3f9a"),
           grad=radial(470, 450, 150))
    pupil = ellipse(512, 492, 60, 60)
    p.part(pupil, 0.44, color=hexc("#0d1022"))
    glint = ellipse(552, 452, 24, 24)
    p.part(glint, 0.5, color=hexc("#ffffff"), emit=1.0, line=False)
    deco = np.maximum(np.maximum(lid, tail), np.maximum(brow, tear))
    p.part(deco, 0.36 + 0.14 * prof_tube(inside_dist(deco), 24), color=hexc("#1d2f7a"), color2=hexc("#2f5fc8"),
           grad=1 - vertical(100, 900), line=False)
    return p


def lotus():
    p = Piece()
    base = (512, 800)
    petals = [(-58, 440, 190, 0.0), (58, 440, 190, 0.0), (-30, 520, 205, 0.06), (30, 520, 205, 0.06),
              (0, 600, 215, 0.12)]
    for ang, ln, wd, lift in petals:
        m = poly(lens(base, ang, ln, wd))
        d = inside_dist(m)
        g = vertical(base[1] - ln, base[1])
        p.part(m, 0.12 + lift + 0.42 * prof_roof(d), color=hexc("#e2b8ff"), color2=hexc("#7b3cc0"),
               grad=g ** 0.8)
    cup = ellipse(512, 806, 230, 112) * (1 - vertical(800, 801))
    p.part(cup, 0.5 + 0.12 * prof_dome(inside_dist(cup)), color=hexc("#f2c25a"), color2=hexc("#b07a26"),
           grad=vertical(800, 918))
    stem = stroke([(512, 900), (512, 975)], 60, round_caps=True)
    p.part(stem, 0.3, color=hexc("#b07a26"), line=False)
    seed = ellipse(512, 812, 70, 30)
    p.part(seed, 0.66, color=hexc("#fff0c0"), emit=0.8, line=False)
    return p


def scale():
    p = Piece()
    slab = poly([(70, 120), (954, 120), (954, 904), (70, 904)])
    p.part(slab, 0.1 + 0.15 * prof_bevel(inside_dist(slab), 40), color=hexc("#2a0c16"), color2=hexc("#12040a"),
           grad=vertical(120, 904), line=False)
    cracks = np.zeros((S, S), np.float32)
    for row in range(4):
        yy = 230 + row * 200
        off = 0 if row % 2 == 0 else 125
        for k in range(-1, 5):
            cx = 70 + off + k * 250
            sc = ellipse(cx, yy, 150, 150) * (vertical(yy - 2, yy - 1) > 0.5) * slab
            if sc.max() < 0.5:
                continue
            p.part(sc, 0.25 + 0.012 * row + 0.2 * prof_dome(inside_dist(sc)), color=hexc("#8a2a36"),
                   color2=hexc("#2a0a14"), grad=vertical(yy, yy + 150))
            edge = sc * (1 - ellipse(cx, yy, 136, 136))
            cracks = np.maximum(cracks, edge)
    p.emit = np.maximum(p.emit, cracks * 0.9)
    return p


PIECES = {"sun": sun, "pyramid": pyramid, "scarab": scarab, "ankh": ankh, "eye": eye, "lotus": lotus,
          "scale": scale}

if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "assets", "art", "relics")
    names = sys.argv[2:] or list(PIECES)
    for n in names:
        PIECES[n]().save(n, out)
        print("saved", n)
