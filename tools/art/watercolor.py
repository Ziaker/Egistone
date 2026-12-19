"""Watercolor and pen techniques that ink.py lacks, built to follow docs/art-references.md section 4.

  wet_in_wet()   several pigments dropped into one wet area: soft diffusion, pooled pigment, irregular dried edge
  bloom()        backrun ("cauliflower"): pigment pushed out of a spot, crisp dark lobed rim, lighter inside
  dry_edge()     hard dark line where a wash dried (water line)
  flow_hatch()   hatching that follows the form: strokes traced along a direction field taken from a tone map
  stipple_tone() stippling whose density follows a tone map (rock, sand)

All functions draw into an ink.Layer. Masks and tone maps are float32 0..1 arrays at layer size.
"""
from __future__ import annotations

import math
import numpy as np
import cv2

from ink import Layer, value_noise, hexc, INK


# ---------------------------------------------------------------- fields

def fbm(h: int, w: int, cell: float, rng: np.random.Generator, octaves: int = 4) -> np.ndarray:
    """Fractal noise 0..1 (value noise octaves)."""
    return value_noise(h, w, cell, rng, octaves, 0.55)


def warp(mask: np.ndarray, amp: float, cell: float, rng: np.random.Generator) -> np.ndarray:
    """Domain-warps a mask: its edge becomes irregular like a puddle of water on paper."""
    h, w = mask.shape
    nx = (fbm(h, w, cell, rng, 4) - 0.5) * 2 * amp
    ny = (fbm(h, w, cell, rng, 4) - 0.5) * 2 * amp
    xx, yy = np.meshgrid(np.arange(w, dtype=np.float32), np.arange(h, dtype=np.float32))
    return cv2.remap(mask.astype(np.float32), xx + nx, yy + ny, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REPLICATE)


def variable_blur(img: np.ndarray, sigma_map: np.ndarray, sigmas=(1.0, 4.0, 12.0, 30.0)) -> np.ndarray:
    """Per-pixel blur: blends a stack of Gaussian blurs by sigma_map (pixels)."""
    stack = [img] + [cv2.GaussianBlur(img, (0, 0), s) for s in sigmas]
    levels = [0.0] + list(sigmas)
    out = np.zeros_like(img)
    sm = np.clip(sigma_map, 0, sigmas[-1])
    for i in range(len(levels) - 1):
        a, b = levels[i], levels[i + 1]
        t = np.clip((sm - a) / (b - a), 0, 1)
        sel = (sm >= a) & (sm <= b) if i < len(levels) - 2 else (sm >= a)
        mixed = stack[i] * (1 - t) + stack[i + 1] * t
        out = np.where(sel, mixed, out)
    return out


def tooth(layer: Layer) -> np.ndarray:
    """Cold-press paper tooth (1-3 px bumps), cached on the layer. 0..1, 1 = valley (holds pigment)."""
    t = getattr(layer, "_tooth", None)
    if t is None:
        rng = np.random.default_rng(int(layer.rng.integers(1 << 30)))
        a = value_noise(layer.h, layer.w, max(1.2, layer.w / 900), rng, 2)
        b = value_noise(layer.h, layer.w, max(2.5, layer.w / 320), rng, 2)
        t = (0.6 * a + 0.4 * b).astype(np.float32)
        layer._tooth = t
    return t


def _apply(layer: Layer, density: np.ndarray, color) -> None:
    """Transparent pigment over what is there (subtractive: multiply toward the pigment color)."""
    c = hexc(color) if isinstance(color, str) else np.asarray(color, np.float32)
    d = np.clip(density, 0, 1)[..., None]
    layer.rgb = layer.rgb * (1 - d) + layer.rgb * c[None, None, :] * d
    layer.a = np.maximum(layer.a, d[..., 0])


def _granulate(layer: Layer, d: np.ndarray, gran: float, floc: float) -> np.ndarray:
    """Pigment settles in the paper valleys (granulation) and clumps into sparse specks (flocculation,
    as ultramarine does). Kept sparse: uniform per-pixel noise reads as a digital filter, not as paint."""
    t = tooth(layer)
    out = d * (1 - gran * 0.25 + gran * 0.5 * t)
    if floc > 0:
        f = getattr(layer, "_floc", None)
        if f is None:
            rng = np.random.default_rng(int(layer.rng.integers(1 << 30)))
            a = value_noise(layer.h, layer.w, max(2.0, layer.w / 300), rng, 1)
            b = value_noise(layer.h, layer.w, max(8.0, layer.w / 60), rng, 2)
            f = np.clip((a * 0.6 + b * 0.4 - 0.58) * 5, 0, 1).astype(np.float32)
            layer._floc = f
        out = out * (1 - floc * 0.15 + floc * 0.6 * f)
    return out


# ---------------------------------------------------------------- washes

def wet_in_wet(layer: Layer, mask: np.ndarray, pigments, *, edge_warp: float = 10.0, diffusion: float = 18.0,
               edge: float = 0.35, gran: float = 0.45, floc: float = 0.0, seed: int | None = None) -> np.ndarray:
    """Pigments dropped into one wet area.

    pigments: list of (color, density map 0..1 at layer size, strength). Each map is diffused with a blur that
    varies across the sheet (water is uneven), then the area dries with pigment pooled along its edge.
    Returns the wet mask actually used (with its irregular edge).
    """
    rng = layer.rng if seed is None else np.random.default_rng(seed)
    h, w = mask.shape
    wet = np.clip(warp(mask, edge_warp, max(8.0, w / 30), rng), 0, 1) if edge_warp > 0 else mask
    wet = (cv2.GaussianBlur(wet, (0, 0), 0.8) > 0.5).astype(np.float32)
    sig = diffusion * (0.35 + 1.3 * fbm(h, w, w / 5, rng, 3))
    rim_w = max(2.0, w / 260)
    rim = np.clip(wet - cv2.GaussianBlur(wet, (0, 0), rim_w), 0, 1) * 2.4
    rim = cv2.GaussianBlur(rim, (0, 0), 0.6)
    # normalized diffusion: pigment spreads inside the wet area only, so it does not fade near the edge
    norm = np.maximum(variable_blur(wet, sig), 1e-3)
    for color, dens, strength in pigments:
        d = variable_blur(np.asarray(dens, np.float32) * wet, sig) / norm
        d = d * strength * (0.85 + 0.3 * fbm(h, w, w / 9, rng, 3))
        d = d + edge * strength * rim * np.clip(d * 3, 0, 1)
        d = _granulate(layer, d * wet, gran, floc)
        _apply(layer, d, color)
    return wet


def bloom(layer: Layer, cx: float, cy: float, r: float, color, *, lift: float = 0.35, rim: float = 0.55,
          rough: float = 0.45, inside: np.ndarray | None = None, seed: int | None = None) -> None:
    """Backrun: water hits a drying wash and pushes pigment out. Lighter inside, crisp lobed darker rim.

    `lift` lightens the inside toward the paper (0..1); `rim` darkens the edge with `color`.
    """
    rng = layer.rng if seed is None else np.random.default_rng(seed)
    h, w = layer.h, layer.w
    x0, x1 = int(max(0, cx - r * 1.8)), int(min(w, cx + r * 1.8))
    y0, y1 = int(max(0, cy - r * 1.8)), int(min(h, cy + r * 1.8))
    if x1 - x0 < 4 or y1 - y0 < 4:
        return
    bh, bw = y1 - y0, x1 - x0
    yy, xx = np.mgrid[y0:y1, x0:x1].astype(np.float32)
    d = np.hypot((xx - cx) / r, (yy - cy) / (r * rng.uniform(0.75, 1.1)))
    n = fbm(bh, bw, max(3.0, r / 3), rng, 5) - 0.5
    m = ((d + rough * n * 1.6) < 1.0).astype(np.float32)
    m = cv2.GaussianBlur(m, (0, 0), 0.7)
    if inside is not None:
        m = m * inside[y0:y1, x0:x1]
    edge_band = np.clip(m - cv2.erode(m, np.ones((3, 3), np.uint8), iterations=max(1, int(r / 40))), 0, 1)
    edge_band = cv2.GaussianBlur(edge_band, (0, 0), 0.8)
    # lift: move the pixels back toward the paper color under them
    paper = np.asarray(getattr(layer, "paper_rgb", np.ones(3, np.float32)), np.float32)
    sub = layer.rgb[y0:y1, x0:x1]
    li = (m * lift * (0.7 + 0.3 * (1 - np.clip(d, 0, 1))))[..., None]
    sub = sub * (1 - li) + paper[None, None, :] * li
    c = hexc(color) if isinstance(color, str) else np.asarray(color, np.float32)
    e = (edge_band * rim)[..., None]
    sub = sub * (1 - e) + sub * c[None, None, :] * e
    layer.rgb[y0:y1, x0:x1] = sub


def dry_edge(layer: Layer, mask: np.ndarray, color, strength: float = 0.35, width: float = 1.4) -> None:
    """Hard water line where a wash dried: a thin darker line just inside the mask edge."""
    m = (mask > 0.5).astype(np.float32)
    line = np.clip(m - cv2.erode(m, np.ones((3, 3), np.uint8), iterations=max(1, int(width))), 0, 1)
    line = cv2.GaussianBlur(line, (0, 0), 0.6) * (0.6 + 0.4 * tooth(layer))
    _apply(layer, line * strength, color)


# ---------------------------------------------------------------- pen

def direction_field(tone: np.ndarray, mask: np.ndarray, smooth: float, mode: str = "across") -> tuple[np.ndarray, np.ndarray]:
    """Unit direction per pixel from a tone map.

    across: along the tone gradient (strokes wrap around the form, cross-contour hatching)
    along:  perpendicular to it (strokes run with the form's length)
    Falls back to the mask's own shape (distance field) where the tone is flat.
    """
    t = cv2.GaussianBlur(tone.astype(np.float32), (0, 0), smooth)
    gx = cv2.Sobel(t, cv2.CV_32F, 1, 0, ksize=3)
    gy = cv2.Sobel(t, cv2.CV_32F, 0, 1, ksize=3)
    dist = cv2.distanceTransform((mask > 0.5).astype(np.uint8), cv2.DIST_L2, 5)
    dist = cv2.GaussianBlur(dist, (0, 0), smooth)
    hx = cv2.Sobel(dist, cv2.CV_32F, 1, 0, ksize=3)
    hy = cv2.Sobel(dist, cv2.CV_32F, 0, 1, ksize=3)
    mg = np.hypot(gx, gy)
    mh = np.hypot(hx, hy) + 1e-6
    k = np.clip(mg / (np.percentile(mg[mask > 0.5], 60) + 1e-6), 0, 1) if (mask > 0.5).any() else 0
    dx = gx / (mg + 1e-6) * k + hx / mh * (1 - k)
    dy = gy / (mg + 1e-6) * k + hy / mh * (1 - k)
    if mode == "along":
        dx, dy = -dy, dx
    n = np.hypot(dx, dy) + 1e-6
    return dx / n, dy / n


def flow_hatch(layer: Layer, mask: np.ndarray, tone: np.ndarray, *, level: float = 0.4, spacing: float = 6.0,
               length: float = 40.0, width: float = 1.2, smooth: float = 6.0, mode: str = "across",
               color=None, opacity: float = 0.85, rotate: float = 0.0, seed: int | None = None,
               field: np.ndarray | None = None) -> int:
    """Hatching traced along a direction field: strokes curve with the form, only where tone > level.

    The direction comes from `field` (e.g. a height map) when given, otherwise from `tone`.
    Returns the number of strokes drawn.
    """
    rng = layer.rng if seed is None else np.random.default_rng(seed)
    h, w = mask.shape
    dx, dy = direction_field(tone if field is None else field, mask, smooth, mode)
    if rotate:
        c, s = math.cos(rotate), math.sin(rotate)
        dx, dy = dx * c - dy * s, dx * s + dy * c
    region = (mask > 0.5) & (tone > level)
    if not region.any():
        return 0
    cell = max(1.0, spacing * 0.55)
    occ = np.zeros((int(h / cell) + 2, int(w / cell) + 2), bool)
    ys, xs = np.nonzero(region)
    order = rng.permutation(len(xs))
    step = 1.5
    lines = []
    tried = 0
    # seeds on a jittered lattice drawn from the region pixels
    for i in order[: max(1, int(len(xs) / (spacing * spacing) * 1.6))]:
        tried += 1
        x0, y0 = xs[i] + rng.uniform(-0.5, 0.5), ys[i] + rng.uniform(-0.5, 0.5)
        if occ[int(y0 / cell), int(x0 / cell)]:
            continue
        L = length * rng.uniform(0.55, 1.15)
        pts = [(x0, y0)]
        for sgn in (1.0, -1.0):
            x, y = x0, y0
            px, py = None, None
            run = []
            travelled = 0.0
            while travelled < L / 2:
                ix, iy = int(x), int(y)
                if ix < 1 or iy < 1 or ix >= w - 1 or iy >= h - 1 or not region[iy, ix]:
                    break
                vx, vy = dx[iy, ix] * sgn, dy[iy, ix] * sgn
                if px is not None and vx * px + vy * py < 0:   # keep heading consistent
                    vx, vy = -vx, -vy
                mx, my = x + vx * step * 0.5, y + vy * step * 0.5
                imx, imy = int(mx), int(my)
                if 0 <= imx < w and 0 <= imy < h:
                    wx, wy = dx[imy, imx], dy[imy, imx]
                    if wx * vx + wy * vy < 0:
                        wx, wy = -wx, -wy
                    vx, vy = wx, wy
                x, y = x + vx * step, y + vy * step
                px, py = vx, vy
                ox, oy = int(x / cell), int(y / cell)
                if 0 <= oy < occ.shape[0] and 0 <= ox < occ.shape[1] and occ[oy, ox] and travelled > spacing:
                    break
                run.append((x, y))
                travelled += step
            if sgn > 0:
                pts = pts + run
            else:
                pts = run[::-1] + pts
        if len(pts) < 4:
            continue
        p = np.array(pts, np.float32)
        for (x, y) in p[:: max(1, int(cell / step))]:
            oy, ox = int(y / cell), int(x / cell)
            occ[max(0, oy - 1):oy + 2, max(0, ox - 1):ox + 2] = True
        lines.append(p)
    if lines:
        layer.ink_many(lines, width=width, color=color, opacity=opacity, taper=0.3, pressure=0.35, jitter=0.25,
                       mask=mask)
    return len(lines)


def stipple_tone(layer: Layer, mask: np.ndarray, tone: np.ndarray, *, density: float = 0.02, size: float = 1.0,
                 gamma: float = 1.6, color=None, opacity: float = 0.85) -> None:
    """Stippling: dot probability grows with tone (dark = more dots)."""
    layer.stipple(np.clip(mask, 0, 1) * np.clip(tone, 0, 1) ** gamma, density=density, size=size, color=color,
                  opacity=opacity)
