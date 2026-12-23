"""Carved dial of the Ascension on the gods screen: a sandstone plate with four sockets joined by a channel, the stone plug
that still closes a locked level and the gold disc that sits on the chosen one. Soft light from the upper left over a height
field, with the pen outline and the sparse hatching of the Nilo kit. The digits are drawn by the game (scripts/ui/ascension_dial.gd).

  python tools/art/ascension_dial.py          writes assets/ui/stone_nilo/asc_plate.png, asc_plug.png, asc_disc.png (2 px per layout px)
"""
import os

import numpy as np
from PIL import Image
from scipy.ndimage import gaussian_filter, zoom

S = 2                       # texture pixels per layout pixel
SS = 2                      # supersampling
K = S * SS
OUT = os.path.join(os.path.dirname(__file__), "..", "..", "assets", "ui", "stone_nilo")
INK = np.array([0x40, 0x24, 0x33]) / 255.0
rng = np.random.default_rng(11)


def noise(h, w, cell, seed):
    g = np.random.default_rng(seed).random((int(h / cell) + 4, int(w / cell) + 4))
    return zoom(g, cell, order=3)[:h, :w] * 2.0 - 1.0


def grid(w, h):
    y, x = np.mgrid[0:h * K, 0:w * K]
    return (x + 0.5) / K, (y + 0.5) / K


def step(d, soft):
    """1 inside (d < 0), 0 outside, over `soft` layout px."""
    t = np.clip(0.5 - d / soft, 0, 1)
    return t * t * (3 - 2 * t)


def shade(h, albedo, alpha, lines, seed, hatch=0.30):
    """Lit colour of a height field (layout px), with pen lines on the contours in `lines` (list of (distance, width))."""
    H, W = h.shape
    pores = noise(H, W, 5, seed) * 0.10 + noise(H, W, 14, seed + 1) * 0.22
    hh = h + pores * 0.55
    gy, gx = np.gradient(gaussian_filter(hh, 0.6 * K / 2) * K)
    n = np.stack([-gx, -gy, np.full_like(h, 1.35)], -1)
    n /= np.linalg.norm(n, axis=-1, keepdims=True)
    li = np.array([-0.46, -0.62, 0.64])
    li /= np.linalg.norm(li)
    lam = np.clip((n * li).sum(-1), 0, 1) / li[2]
    occ = np.clip(1.0 + (h - gaussian_filter(h, 5 * K)) * 0.055, 0.55, 1.12)
    lit = (0.42 + 0.60 * lam) * occ
    tone = 1.0 + 0.05 * noise(H, W, 26, seed + 2) + 0.035 * noise(H, W, 7, seed + 3)
    col = albedo * (lit * tone)[..., None]
    warm = np.clip(1.0 - lit, 0, 1)[..., None]            # the shadow goes to the plum of the ink, not to grey
    col = col * (1 - 0.35 * warm) + np.array([0.45, 0.22, 0.24]) * 0.35 * warm
    # hatching: short slanted pen strokes where the light does not reach
    y, x = np.mgrid[0:H, 0:W] / K
    wob = noise(H, W, 18, seed + 4) * 0.8
    st = np.abs(((x + y * 0.75 + wob) / 3.6) % 1.0 - 0.5) * 3.6
    st = np.clip(1.0 - st / 0.55, 0, 1) * np.clip((0.86 - gaussian_filter(lit, K)) * 5.0, 0, 1)
    st *= np.clip(0.5 + noise(H, W, 9, seed + 5), 0, 1)
    col = col * (1 - (st * hatch)[..., None]) + INK * (st * hatch)[..., None]
    for d, w in lines:
        d = d + noise(H, W, 22, seed + 6) * 0.30
        ww = w * (0.80 + 0.45 * noise(H, W, 30, seed + 7))
        a = (np.clip((ww - np.abs(d)) / 0.45 + 0.5, 0, 1) * 0.92)[..., None]
        col = col * (1 - a) + INK * a
    return np.clip(col, 0, 1), alpha


def save(name, col, a, shadow=None):
    """`shadow`: (alpha of the caster shifted and blurred) painted under the piece, in ink."""
    if shadow is not None:
        out_a = a + shadow * (1 - a)
        col = (col * a[..., None] + INK * (shadow * (1 - a))[..., None]) / np.maximum(out_a, 1e-4)[..., None]
        a = out_a
    pre = np.dstack([col * a[..., None], a])
    H, W = a.shape
    pre = pre.reshape(H // SS, SS, W // SS, SS, 4).mean((1, 3))
    al = pre[..., 3:]
    rgb = np.where(al > 0, pre[..., :3] / np.maximum(al, 1e-4), INK)
    im = Image.fromarray((np.dstack([rgb, al]) * 255 + 0.5).astype(np.uint8), "RGBA")
    im.save(os.path.join(OUT, name + ".png"))
    print(name, im.size)


def cast(a, dy=4.0, blur=2.6, k=0.42):
    s = np.roll(a, int(dy * K), axis=0)
    return gaussian_filter(s, blur * K) * k


PLATE = (424, 92)           # keep in step with scripts/ui/ascension_dial.gd
FACE = (8, 6, 416, 80)      # x0, y0, x1, y1 of the stone in the texture
AT = [56.0, 160.0, 264.0, 368.0]
CY = 43.0
R = 28.0


def plate():
    x, y = grid(*PLATE)
    H, W = x.shape
    x0, y0, x1, y1 = FACE
    # rounded slab whose edge is chipped a little
    qx = np.abs(x - (x0 + x1) / 2) - (x1 - x0) / 2 + 15
    qy = np.abs(y - (y0 + y1) / 2) - (y1 - y0) / 2 + 15
    d = np.hypot(np.maximum(qx, 0), np.maximum(qy, 0)) + np.minimum(np.maximum(qx, qy), 0) - 15
    d += noise(H, W, 130, 3) * 1.5 + noise(H, W, 44, 4) * 0.45
    sock = np.min([np.hypot(x - cx, y - CY) for cx in AT], 0) - R + noise(H, W, 40, 5) * 0.4
    chan = np.abs(y - CY) - 6.5
    chan = np.maximum(chan, np.maximum(AT[0] - x, x - AT[3])) + noise(H, W, 40, 6) * 0.3
    hole = np.minimum(sock, chan)
    h = step(d, 5.0) * 7.0 - np.maximum(step(sock, 4.5) * 7.0, step(chan, 3.5) * 4.0)
    alb = np.ones((H, W, 3)) * np.array([0xec, 0xc6, 0x90]) / 255.0
    deep = np.maximum(step(sock, 3.0), step(chan, 3.0) * 0.8)[..., None]
    alb = alb * (1 - deep) + np.array([0xc0, 0x86, 0x58]) / 255.0 * deep
    a = step(d, 0.9)
    col, a = shade(h, alb, a, [(d + 0.6, 0.85), (np.where(sock < chan, sock, 99), 0.62), (np.where(chan < sock, chan, 99), 0.45)], 20)
    save("asc_plate", col, a, cast(a))


def round_piece(name, size, r, albedo, seed, sun):
    x, y = grid(size, size)
    H, W = x.shape
    c = size / 2
    rad = np.hypot(x - c, y - c)
    d = rad - r + noise(H, W, 44, seed) * (0.3 if sun else 0.8)
    h = step(d, 6.0) * 6.0
    lines = [(d + 0.5, 0.8)]
    alb = np.ones((H, W, 3)) * np.array(albedo) / 255.0
    if sun:
        rim = np.abs(rad - (r - 5.0)) - 0.9              # a carved ring near the edge, like the discs of the kit
        h -= step(rim, 1.8) * 1.6
        lines.append((rim, 0.28))
    else:
        # the plug is rough stone: two cracks
        ang = np.arctan2(y - c, x - c) + noise(H, W, 9, seed + 1) * 0.10
        for a0, l0, l1 in [(-2.2, 0.45, 1.05), (0.75, 0.62, 1.05)]:
            dd = np.abs(np.angle(np.exp(1j * (ang - a0)))) * rad
            ck = np.maximum(dd - 0.55, np.maximum(r * l0 - rad, rad - r * l1))
            h -= step(ck, 1.6) * 2.2
            lines.append((ck, 0.18))
    a = step(d, 0.9)
    col, a = shade(h, alb, a, lines, seed + 30, 0.22 if sun else 0.34)
    save(name, col, a, cast(a, 2.2 if sun else 0.8, 1.6, 0.55))


plate()
round_piece("asc_disc", 68, 27.0, (0xff, 0xc2, 0x5c), 50, True)
round_piece("asc_plug", 68, 26.0, (0xd8, 0xbd, 0x9a), 70, False)
