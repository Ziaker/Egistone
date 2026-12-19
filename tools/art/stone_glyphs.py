"""Glyph masks for the egistones (sunk relief), drawn after the canonical Gardiner signs:
N5 sun disc, O24 pyramid, L1 scarab, S34 ankh, D10 wedjat eye, M9 lotus (docs/art-references.md §10).
Each glyph is a white-on-black mask of the carved area (1024²), plus an optional detail mask painted in a
second pigment (the wedjat's iris and kohl). Supersampled 4x for clean edges.
Run: python tools/art/stone_glyphs.py [out_dir]
"""
import math
import os
import sys

from PIL import Image, ImageDraw

S = 1024
SS = 4
W = S * SS


def P(x, y):
    return (x * W, y * W)


def bez(p0, p1, p2, p3, n=48):
    pts = []
    for i in range(n + 1):
        t = i / n
        u = 1 - t
        x = u * u * u * p0[0] + 3 * u * u * t * p1[0] + 3 * u * t * t * p2[0] + t * t * t * p3[0]
        y = u * u * u * p0[1] + 3 * u * u * t * p1[1] + 3 * u * t * t * p2[1] + t * t * t * p3[1]
        pts.append((x, y))
    return pts


def poly(d, pts, fill=255):
    d.polygon([P(x, y) for x, y in pts], fill=fill)


def ellipse(d, cx, cy, rx, ry, fill=255):
    d.ellipse([P(cx - rx, cy - ry), P(cx + rx, cy + ry)], fill=fill)


def stroke(d, pts, w, fill=255):
    """Polyline with round joints and caps (width in unit space)."""
    px = [P(x, y) for x, y in pts]
    d.line(px, fill=fill, width=int(w * W), joint="curve")
    r = w * W / 2
    for x, y in (px[0], px[-1]):
        d.ellipse([x - r, y - r, x + r, y + r], fill=fill)


def lens(a, b, bulge_l, bulge_r, n=40):
    """A petal/leaf from base a to tip b, bulging by the given amounts on each side (unit space)."""
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    ln = math.hypot(dx, dy)
    nx, ny = -dy / ln, dx / ln
    left = bez(a, (ax + dx * 0.3 + nx * bulge_l, ay + dy * 0.3 + ny * bulge_l),
               (ax + dx * 0.75 + nx * bulge_l * 0.8, ay + dy * 0.75 + ny * bulge_l * 0.8), b, n)
    right = bez(b, (ax + dx * 0.75 - nx * bulge_r * 0.8, ay + dy * 0.75 - ny * bulge_r * 0.8),
                (ax + dx * 0.3 - nx * bulge_r, ay + dy * 0.3 - ny * bulge_r), a, n)
    return left + right


def sun(d, det):
    # N5: the sun — a circle with a dot at its centre
    ellipse(d, 0.5, 0.5, 0.325, 0.325)
    ellipse(d, 0.5, 0.5, 0.225, 0.225, fill=0)
    ellipse(d, 0.5, 0.5, 0.085, 0.085)


def pyramid(d, det):
    # O24: the pyramid on its enclosure base
    poly(d, [(0.5, 0.15), (0.84, 0.72), (0.16, 0.72)])
    poly(d, [(0.11, 0.765), (0.89, 0.765), (0.89, 0.85), (0.11, 0.85)])
    # pyramidion (capstone) set off by a cut line, gilded in the detail mask
    poly(det, [(0.5, 0.15), (0.585, 0.293), (0.415, 0.293)])
    d.line([P(0.40, 0.31), P(0.60, 0.31)], fill=0, width=int(0.014 * W))


def scarab(d, det):
    # L1: kheper beetle seen from above, six bent legs
    # clypeus (head) with the toothed front edge
    head = bez((0.39, 0.27), (0.39, 0.15), (0.61, 0.15), (0.61, 0.27), 30)
    poly(d, head)
    for k in range(4):
        x = 0.4325 + k * 0.045
        poly(d, [(x - 0.012, 0.17), (x + 0.012, 0.17), (x, 0.195)], fill=0)
    # pronotum
    ellipse(d, 0.5, 0.365, 0.165, 0.085)
    # elytra
    ellipse(d, 0.5, 0.60, 0.185, 0.205)
    # separations (cut back to stone)
    d.line([P(0.37, 0.283), P(0.63, 0.283)], fill=0, width=int(0.016 * W))
    d.arc([P(0.335, 0.44), P(0.665, 0.52)], 180, 360, fill=0, width=int(0.016 * W))
    d.line([P(0.5, 0.455), P(0.5, 0.80)], fill=0, width=int(0.014 * W))
    legs = [
        [(0.385, 0.34), (0.28, 0.30), (0.25, 0.19)],
        [(0.35, 0.47), (0.22, 0.47), (0.15, 0.39)],
        [(0.36, 0.68), (0.25, 0.75), (0.21, 0.86)],
    ]
    for leg in legs:
        stroke(d, leg, 0.034)
        stroke(d, [(1 - x, y) for x, y in leg], 0.034)


def ankh(d, det):
    # S34: loop, flared crossbar, flared shaft
    ellipse(d, 0.5, 0.275, 0.155, 0.165)
    ellipse(d, 0.5, 0.262, 0.072, 0.098, fill=0)
    poly(d, [(0.18, 0.40), (0.36, 0.425), (0.64, 0.425), (0.82, 0.40),
             (0.82, 0.545), (0.64, 0.515), (0.36, 0.515), (0.18, 0.545)])
    poly(d, [(0.445, 0.5), (0.555, 0.5), (0.60, 0.865), (0.40, 0.865)])
    # close the loop onto the bar
    poly(d, [(0.405, 0.39), (0.595, 0.39), (0.565, 0.43), (0.435, 0.43)])


def eye(d, det):
    # D10: wedjat — brow, almond eye with iris, kohl line, the falcon cheek marks (drop and spiral)
    brow = bez((0.15, 0.30), (0.30, 0.15), (0.66, 0.15), (0.89, 0.25), 40)
    brow_in = bez((0.87, 0.305), (0.66, 0.225), (0.31, 0.225), (0.17, 0.335), 40)
    poly(d, brow + brow_in)
    up = bez((0.17, 0.45), (0.33, 0.30), (0.64, 0.30), (0.80, 0.425), 40)
    lo = bez((0.80, 0.425), (0.63, 0.54), (0.36, 0.56), (0.17, 0.45), 40)
    poly(d, up + lo)
    # kohl extension at the back of the eye
    poly(d, [(0.76, 0.405), (0.89, 0.415), (0.89, 0.455), (0.76, 0.45)])
    # iris (second pigment)
    ellipse(det, 0.47, 0.43, 0.075, 0.075)
    # inner eye stays stone around the iris: white of the eye is the carved paint
    # tear drop marking
    stroke(d, [(0.34, 0.52), (0.335, 0.62), (0.33, 0.70)], 0.04)
    poly(d, [(0.29, 0.70), (0.37, 0.70), (0.355, 0.79), (0.33, 0.80), (0.305, 0.79)])
    # spiral marking
    pts = [(0.53, 0.53), (0.58, 0.60), (0.63, 0.66)]
    cx, cy = 0.665, 0.745
    for i in range(60):
        a = -2.2 + i * (2 * math.pi * 1.15) / 60
        r = 0.085 * (1 - i / 75)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    stroke(d, pts, 0.034)


def lotus(d, det):
    # M9: lotus flower in profile on its stem
    stroke(d, [(0.5, 0.87), (0.505, 0.78), (0.5, 0.66)], 0.045)
    # sepals (outer, curving out)
    poly(d, lens((0.47, 0.67), (0.12, 0.44), 0.065, 0.04))
    poly(d, lens((0.53, 0.67), (0.88, 0.44), 0.04, 0.065))
    # petals: a broad fan
    poly(d, lens((0.5, 0.66), (0.5, 0.12), 0.11, 0.11))
    poly(d, lens((0.46, 0.65), (0.25, 0.20), 0.085, 0.055))
    poly(d, lens((0.54, 0.65), (0.75, 0.20), 0.055, 0.085))
    # cut lines between the petals
    for a, b in [((0.5, 0.66), (0.40, 0.30)), ((0.5, 0.66), (0.60, 0.30)), ((0.5, 0.67), (0.30, 0.47)),
                 ((0.5, 0.67), (0.70, 0.47))]:
        d.line([P(*a), P(*b)], fill=0, width=int(0.012 * W))
    # the cup (receptacle) holding the petals
    poly(d, bez((0.36, 0.60), (0.40, 0.72), (0.60, 0.72), (0.64, 0.60), 30))


def scale(d, det):
    # Apep's petrified hide: imbricated scales (each row overlaps the one below) + carbon spots
    rw, rh = 0.2, 0.13
    for row in range(-1, 8):
        y = 0.08 + row * rh
        off = 0.0 if row % 2 == 0 else rw / 2
        for k in range(-1, 6):
            x = off + k * rw
            d.arc([P(x - rw / 2, y - rh), P(x + rw / 2, y + rh)], 0, 180, fill=255, width=int(0.026 * W))
    for x, y, r in [(0.30, 0.34, 0.04), (0.70, 0.21, 0.034), (0.50, 0.60, 0.045), (0.20, 0.73, 0.036),
                    (0.80, 0.60, 0.04), (0.60, 0.86, 0.03)]:
        ellipse(det, x, y, r, r * 0.75)


GLYPHS = {"sun": sun, "pyramid": pyramid, "scarab": scarab, "ankh": ankh, "eye": eye, "lotus": lotus,
          "scale": scale}


def main(out, names):
    os.makedirs(out, exist_ok=True)
    for name in names:
        m = Image.new("L", (W, W), 0)
        dt = Image.new("L", (W, W), 0)
        GLYPHS[name](ImageDraw.Draw(m), ImageDraw.Draw(dt))
        m.resize((S, S), Image.LANCZOS).save(os.path.join(out, f"glyph_{name}.png"))
        dt.resize((S, S), Image.LANCZOS).save(os.path.join(out, f"glyph_{name}_detail.png"))
        print("ok", name)


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "stones")
    main(out, sys.argv[2:] or list(GLYPHS))
