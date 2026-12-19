"""Glyph/relief masks for the red mummy egistone (Blender baked stone tile).

The face is wrapped in ~90% overlapping crimson linen bandages — not a regular stripe pattern: 8 hand-wrapped
strips crossing in different directions (shallow, steep, rising and falling, vertical-ish), with varied widths,
wavy organic edges, gentle bows, rolled lips, tucked shadows, creases cast over the layers underneath, folds,
linen threads, slubs, hem stitches, a sunken eye slit and ember eyes with vertical slit pupils.

Writes 5 greyscale masks (1024²) to tools/art/stones/:
  glyph_mummy.png         wrap surface (1 = cloth, 0 = sunken eye slit / gaps)
  glyph_mummy_tone.png    band tone 0..1 (each strip's own tone + lip + folds/threads)
  glyph_mummy_ink.png     ink: creases/seams, cast shadows between wraps, hem stitches, eye slit, rims, pupils
  glyph_mummy_detail.png  ember eyes (outer iris ~0.78, inner core 1.0, pupil 0) -> ember pigment + fx.r glow
  glyph_mummy_relief.png  carved height profile 0..1 (0.5 neutral; overlapping strip layers, lips, slit floor)

A composite preview is written to docs/art-previews/.../ingame/mummy_tile_masks_preview.png.
Run: python tools/art/mummy_glyph_masks.py
"""
import math
import os

import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "stones")
TMP = os.path.join(os.path.dirname(os.path.dirname(HERE)), "docs", "art-previews", "mummy-block-2026-12-16",
                   "ingame")
S = 1024
SS = 2
N = S * SS
TAU = 2.0 * np.pi

# Hand-wrapped bandage strips (drawn bottom -> top): A, B = centre-line ends in tile uv (0..1, v down),
# hw = half width, tone = strip paint tone (0 deep oxblood .. 1 bright vermilion), bow = centre-line bow,
# ph = phase for waves/folds/stitches. Directions deliberately differ and cross.
BANDS = [
    #  A              B               hw    tone   bow     ph
    ((-0.12, 0.93), (1.12, 0.77), 0.205, 0.84, -0.050, 0.4),   # lower wrap, shallow rising
    ((0.00, 0.06), (0.92, 1.16), 0.190, 0.16, 0.055, 1.9),    # steep falling left -> bottom-right
    ((-0.12, 0.76), (1.10, 0.22), 0.180, 0.90, -0.060, 3.1),  # rising lower-left -> upper-right
    ((-0.10, 0.12), (1.12, 0.34), 0.150, 0.22, 0.035, 4.4),   # top wrap, gentle descending
    ((-0.14, 0.44), (1.14, 0.96), 0.165, 0.80, 0.045, 5.3),   # mid-lower falling diagonal
    ((0.66, -0.14), (0.20, 1.14), 0.140, 0.28, -0.055, 0.9),  # steep left-leaning vertical strip
    ((1.14, 0.14), (0.76, 1.14), 0.135, 0.88, 0.045, 2.6),    # right edge steep strip
    ((0.12, -0.14), (1.14, 0.60), 0.145, 0.20, -0.045, 3.9),  # rising top-left -> right
]


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0.0, 1.0)
    return t * t * (3.0 - 2.0 * t)


def build():
    y, x = np.mgrid[0:N, 0:N].astype(np.float32)
    u = (x + 0.5) / N          # left -> right
    v = (y + 0.5) / N          # top -> bottom

    wrap = np.zeros_like(u)
    tone = np.zeros_like(u)
    ink = np.zeros_like(u)
    rel = np.full_like(u, 0.24)

    for k, (A, B, hw, base, bow, ph) in enumerate(BANDS):
        ax, ay = A
        bx, by = B
        dx, dy = bx - ax, by - ay
        L = math.hypot(dx, dy)
        ux, uy = dx / L, dy / L
        nx, ny = -uy, ux
        du = u - ax
        dv = v - ay
        s = du * ux + dv * uy                  # along the strip
        d = du * nx + dv * ny                  # signed distance across the strip
        sn = np.clip(s / L, 0.0, 1.0)
        # gentle bow + organic wavy edges + width variation (hand-wrapped, never a ruler line)
        d_curve = d - bow * np.sin(np.pi * sn)
        wave = (0.010 * np.sin(TAU * (s * 2.1 + ph)) + 0.006 * np.sin(TAU * (s * 4.3 + ph * 1.7))
                + 0.0035 * np.sin(TAU * (s * 8.1 + ph * 0.6)))
        hw_s = hw * (1.0 + 0.08 * np.sin(TAU * (s * 1.1) + ph * 2.1) + 0.04 * np.sin(TAU * (s * 2.9 + ph)))
        q = (d_curve + wave) / hw_s
        qa = np.abs(q)

        m = smooth(1.0, 0.955, qa)                                    # strip coverage (soft edge)
        seam = 1.0 - smooth(0.0, 0.060, np.abs(qa - 0.955))           # ink seam along its own edge
        q_st = -0.66 if k % 2 == 0 else 0.66
        stitch = (1.0 - smooth(0.0, 0.045, np.abs(q - q_st))) * (np.sin(TAU * s * 11.0 + ph * 3.0) > 0.15)
        ink_k = np.clip(np.maximum(seam, stitch * 0.60), 0.0, 1.0)
        outer = smooth(0.955, 1.02, qa) * (1.0 - smooth(1.04, 1.19, qa))   # soft cast shadow on layers below

        lip = np.exp(-((qa - 0.86) / 0.10) ** 2)
        sgn = 0.20 if k % 2 == 0 else -0.20
        folds = 0.060 * np.sin(TAU * (q * 1.15 + 0.40 * np.sin(TAU * s * 1.9 + ph) + ph))
        slub = 0.050 * np.sin(TAU * (s * 3.0 + 0.45 * np.sin(TAU * q * 1.7 + ph * 2.0)))
        threads = 0.040 * np.sin(TAU * (s * 22.0 + 0.22 * np.sin(TAU * q * 2.0 + ph)))
        weave = 0.022 * np.sin(TAU * (q * 20.0 + 0.25 * np.sin(TAU * s * 5.0)))
        tuck = smooth(0.62, 1.0, qa)
        tone_k = (base + sgn * q + 0.36 * lip * (0.65 + 0.35 * (1.0 - base)) - 0.44 * tuck
                  + folds + slub + threads + weave)
        tone_k = np.clip(tone_k, 0.02, 1.0)

        layer = 0.30 + 0.078 * k                                      # each newer strip sits higher
        h_k = (layer + 0.080 * (1.0 - q * q) - 0.090 * smooth(0.80, 1.0, qa)
               + 0.022 * np.sin(TAU * (q * 1.15 + 0.40 * np.sin(TAU * s * 1.9 + ph) + ph)))
        h_k = np.clip(h_k, 0.0, 1.0)

        # composite: this strip covers what is beneath; its edge casts a soft ink shadow onto the layer below
        tone = tone * (1.0 - m) + tone_k * m
        ink = ink * (1.0 - m) + ink_k * m
        rel = rel * (1.0 - m) + h_k * m
        wrap = wrap * (1.0 - m) + m
        below = 1.0 - m
        ink = np.maximum(ink, outer * 0.60 * below)
        tone = tone * (1.0 - 0.30 * outer * below)

    # --- eye slit (rounded superellipse, tilted slightly: right side up), drawn over the wraps
    ang = 0.11
    ca, sa = math.cos(ang), math.sin(ang)
    dx, dy = u - 0.5, v - 0.470
    a = dx * ca + dy * sa
    b = -dx * sa + dy * ca
    ps = 3.0
    slit_q = (np.abs(a) / 0.292) ** ps + (np.abs(b) / 0.082) ** ps
    slit = smooth(1.0, 0.86, slit_q)
    slit_rim = smooth(1.18, 1.02, slit_q) * (1.0 - slit)

    # --- ember eyes inside the slit (almond, dark vertical slit pupil)
    eb_off = 0.004
    eye_outer = np.zeros_like(a)
    eye_core = np.zeros_like(a)
    pupil = np.zeros_like(a)
    for sgn in (-1.0, 1.0):
        ea = a - sgn * 0.150
        eb = b - eb_off
        eq = (np.abs(ea) / 0.066) ** 1.8 + (np.abs(eb) / 0.047) ** 1.8
        eye_outer = np.maximum(eye_outer, smooth(1.0, 0.84, eq))
        cq = (np.abs(ea) / 0.038) ** 2.0 + (np.abs(eb) / 0.029) ** 2.0
        eye_core = np.maximum(eye_core, smooth(1.0, 0.72, cq))
        pq = (np.abs(ea) / 0.0135) ** 1.6 + (np.abs(eb) / 0.038) ** 1.8
        pupil = np.maximum(pupil, smooth(1.0, 0.72, pq))
    detail = eye_outer * (0.78 + 0.22 * eye_core) * (1.0 - pupil)

    wrap = wrap * (1.0 - slit)
    tone = tone * wrap
    ink = np.clip(np.maximum(ink, np.maximum(slit, np.maximum(slit_rim * 0.55, 0.0))), 0.0, 1.0)
    prof_slit = 0.06 + 0.40 * eye_outer + 0.08 * eye_core - 0.11 * pupil
    rel = rel * (1.0 - slit) + prof_slit * slit
    rel = np.clip(rel * (1.0 - slit_rim * 0.18), 0.02, 1.0)

    def down(arr):
        im = Image.fromarray(np.clip(arr * 255.0, 0, 255).astype(np.uint8), "L")
        return im.resize((S, S), Image.LANCZOS)

    return down(wrap), down(tone), down(ink), down(detail), down(rel)


def preview(wrap, tone, ink, detail, prof):
    w = np.array(wrap, np.float32) / 255.0
    tn = np.array(tone, np.float32) / 255.0
    ik = np.array(ink, np.float32) / 255.0
    dt = np.array(detail, np.float32) / 255.0
    pr = np.array(prof, np.float32) / 255.0
    face = np.array((0.30, 0.07, 0.06), np.float32)
    wd = np.array((0.42, 0.10, 0.08), np.float32)
    wl = np.array((0.82, 0.31, 0.19), np.float32)
    inkc = np.array((0.11, 0.035, 0.03), np.float32)
    ed = np.array((0.85, 0.51, 0.16), np.float32)
    el = np.array((1.0, 0.88, 0.52), np.float32)
    gx = np.roll(pr, -2, axis=1) - np.roll(pr, 2, axis=1)
    gy = np.roll(pr, -2, axis=0) - np.roll(pr, 2, axis=0)
    lit = np.clip(1.0 - 2.6 * gx - 3.0 * gy, 0.60, 1.32)
    col = (face[None, None, :] * (1 - w[..., None]) + (wd + (wl - wd) * tn[..., None]) * w[..., None]) * lit[..., None]
    col = col * (1 - ik[..., None]) + inkc * ik[..., None]
    ec = ed + (el - ed) * dt[..., None]
    dm = np.clip(dt * 1.4, 0, 1)[..., None]
    col = col * (1 - dm) + ec * dm
    out = Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8), "RGB").resize((640, 640), Image.LANCZOS)
    os.makedirs(TMP, exist_ok=True)
    tmp = os.path.join(TMP, "mummy_tile_masks_preview.png")
    out.save(tmp)
    print("preview", tmp)


def main():
    os.makedirs(OUT, exist_ok=True)
    names = ["glyph_mummy.png", "glyph_mummy_tone.png", "glyph_mummy_ink.png", "glyph_mummy_detail.png",
             "glyph_mummy_relief.png"]
    masks = build()
    for nm, im in zip(names, masks):
        im.save(os.path.join(OUT, nm))
    preview(*masks)
    w = np.array(masks[0], np.float32) / 255.0
    print("wrote glyph_mummy masks: %s | wrap coverage %.1f%%" % (", ".join(names), 100.0 * float((w > 0.5).mean())))


if __name__ == "__main__":
    main()
