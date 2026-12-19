"""Ink-and-watercolor renderer used to bake Egistone's art.

Everything works in float32 0..1. A `Layer` holds RGB + alpha (alpha 0 = transparent, for tiles and icons;
backgrounds start with opaque paper). Coordinates are in layer pixels.

Vocabulary (to be used only with shapes and palettes from docs/art-references.md):
  paper()      paper with fiber and blotches
  flat()       flat color mass with light texture (gouache)
  wash()       transparent wash with granulation and a dark edge (watercolor)
  ink()        pen stroke with pressure and tapered ends
  contour()    hand-drawn contour of a mask (uses ink())
  hatch()      parallel/cross hatching inside a mask, density by tone
  stipple()    stippling by tone
"""
from __future__ import annotations

import math
import numpy as np
import cv2

INK = np.array([0.165, 0.122, 0.102], np.float32)   # 2a1f1a
SHIFT = 4                                            # cv2 subpixel shift (1/16 px)
SCALE = 1 << SHIFT


def imread(path: str, flags: int = cv2.IMREAD_UNCHANGED):
    """cv2.imread that works with non-ASCII paths (the project lives under "Área de Trabalho")."""
    data = np.fromfile(path, np.uint8)
    return cv2.imdecode(data, flags) if data.size else None


def imwrite(path: str, img: np.ndarray) -> None:
    """cv2.imwrite that works with non-ASCII paths; raises instead of failing silently."""
    ext = "." + path.rsplit(".", 1)[-1]
    ok, buf = cv2.imencode(ext, img)
    if not ok:
        raise IOError("could not encode " + path)
    buf.tofile(path)


def hexc(h: str) -> np.ndarray:
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4)], np.float32)


def mix(a, b, t):
    return np.asarray(a, np.float32) * (1 - t) + np.asarray(b, np.float32) * t


# ---------------------------------------------------------------- noise

def value_noise(h: int, w: int, cell: float, rng: np.random.Generator, octaves: int = 1,
                persistence: float = 0.5) -> np.ndarray:
    """Smooth noise 0..1 (random grid upscaled bicubically, several octaves)."""
    out = np.zeros((h, w), np.float32)
    amp, total = 1.0, 0.0
    c = cell
    for _ in range(octaves):
        gh, gw = max(2, int(h / c) + 3), max(2, int(w / c) + 3)
        g = rng.random((gh, gw)).astype(np.float32)
        big = cv2.resize(g, (int(gw * c), int(gh * c)), interpolation=cv2.INTER_CUBIC)
        oy, ox = rng.integers(0, max(1, big.shape[0] - h)), rng.integers(0, max(1, big.shape[1] - w))
        out += amp * big[oy:oy + h, ox:ox + w]
        total += amp
        amp *= persistence
        c = max(1.0, c / 2.0)
    out /= total
    lo, hi = np.percentile(out, 1), np.percentile(out, 99)
    return np.clip((out - lo) / max(1e-6, hi - lo), 0, 1)


def smooth1d(n: int, cell: float, rng: np.random.Generator) -> np.ndarray:
    """Smooth 1D noise in -1..1 with n samples."""
    k = max(2, int(n / max(1.0, cell)) + 3)
    g = rng.uniform(-1, 1, k)
    xs = np.linspace(0, k - 3, n)
    i = np.floor(xs).astype(int)
    f = xs - i
    f = f * f * (3 - 2 * f)
    return g[i] * (1 - f) + g[i + 1] * f


# ---------------------------------------------------------------- geometry

def resample(pts, step: float, closed: bool = False) -> np.ndarray:
    p = np.asarray(pts, np.float32)
    if closed:
        p = np.vstack([p, p[:1]])
    seg = np.linalg.norm(np.diff(p, axis=0), axis=1)
    L = np.concatenate([[0], np.cumsum(seg)])
    if L[-1] < 1e-3:
        return p
    n = max(2, int(L[-1] / step) + 1)
    t = np.linspace(0, L[-1], n)
    x = np.interp(t, L, p[:, 0])
    y = np.interp(t, L, p[:, 1])
    out = np.stack([x, y], 1)
    return out[:-1] if closed else out


def normals(p: np.ndarray, closed: bool = False) -> np.ndarray:
    if closed:
        d = np.roll(p, -1, 0) - np.roll(p, 1, 0)
    else:
        d = np.gradient(p, axis=0)
    n = np.stack([-d[:, 1], d[:, 0]], 1)
    return n / (np.linalg.norm(n, axis=1, keepdims=True) + 1e-6)


def wobble(pts, amp: float, rng: np.random.Generator, step: float = 3.0, cell: float = 40.0,
           closed: bool = True) -> np.ndarray:
    """Displaces the edge along its normal with smooth noise: a hand-made edge."""
    p = resample(pts, step, closed)
    if amp <= 0:
        return p
    n = normals(p, closed)
    d = smooth1d(len(p), cell / step, rng) * amp + smooth1d(len(p), cell / step / 4, rng) * amp * 0.35
    return p + n * d[:, None]


def bezier(p0, p1, p2, p3=None, n: int = 40) -> np.ndarray:
    t = np.linspace(0, 1, n)[:, None]
    p0, p1, p2 = map(lambda v: np.asarray(v, np.float32), (p0, p1, p2))
    if p3 is None:
        return (1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t ** 2 * p2
    p3 = np.asarray(p3, np.float32)
    return (1 - t) ** 3 * p0 + 3 * (1 - t) ** 2 * t * p1 + 3 * (1 - t) * t ** 2 * p2 + t ** 3 * p3


def path(*segs) -> np.ndarray:
    """Concatenates segments (point lists or bezier arrays)."""
    out = []
    for s in segs:
        a = np.asarray(s, np.float32).reshape(-1, 2)
        if out and np.allclose(out[-1][-1], a[0]):
            a = a[1:]
        out.append(a)
    return np.vstack(out)


def ellipse_pts(cx, cy, rx, ry, rot=0.0, n=64, a0=0.0, a1=math.tau) -> np.ndarray:
    t = np.linspace(a0, a1, n, endpoint=(a1 - a0) < math.tau - 1e-6)
    x, y = np.cos(t) * rx, np.sin(t) * ry
    c, s = math.cos(rot), math.sin(rot)
    return np.stack([cx + x * c - y * s, cy + x * s + y * c], 1).astype(np.float32)


def xform(pts, ox=0.0, oy=0.0, sx=1.0, sy=None, rot=0.0) -> np.ndarray:
    """Normalized points -> pixels (scale, rotation, translation)."""
    p = np.asarray(pts, np.float32).reshape(-1, 2)
    sy = sx if sy is None else sy
    c, s = math.cos(rot), math.sin(rot)
    x, y = p[:, 0] * sx, p[:, 1] * sy
    return np.stack([ox + x * c - y * s, oy + x * s + y * c], 1)


# ---------------------------------------------------------------- masks

def poly_mask(h: int, w: int, polys, blur: float = 0.0) -> np.ndarray:
    m = np.zeros((h, w), np.uint8)
    if isinstance(polys, np.ndarray) and polys.ndim == 2:
        polys = [polys]
    arr = [np.round(np.asarray(p, np.float32) * SCALE).astype(np.int32) for p in polys]
    cv2.fillPoly(m, arr, 255, lineType=cv2.LINE_AA, shift=SHIFT)
    out = m.astype(np.float32) / 255.0
    if blur > 0:
        out = cv2.GaussianBlur(out, (0, 0), blur)
    return out


def shift_mask(m: np.ndarray, dx: float, dy: float) -> np.ndarray:
    M = np.float32([[1, 0, dx], [0, 1, dy]])
    return cv2.warpAffine(m, M, (m.shape[1], m.shape[0]), flags=cv2.INTER_LINEAR, borderValue=0)


def rim_shadow(m: np.ndarray, dx: float, dy: float, soft: float = 0.0) -> np.ndarray:
    """Shadow band on the side away from the light: mask points whose neighbor at (dx,dy) is outside."""
    s = m * (1.0 - shift_mask(m, -dx, -dy))
    if soft > 0:
        s = cv2.GaussianBlur(s, (0, 0), soft) * m
    return np.clip(s, 0, 1)


def gradient_mask(h: int, w: int, p0, p1) -> np.ndarray:
    """0 at p0, 1 at p1 (linear)."""
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    v = np.array(p1, np.float32) - np.array(p0, np.float32)
    t = ((xx - p0[0]) * v[0] + (yy - p0[1]) * v[1]) / max(1e-6, float(v @ v))
    return np.clip(t, 0, 1)


# ---------------------------------------------------------------- layer

class Layer:
    def __init__(self, w: int, h: int, seed: int = 0, paper: str | None = None):
        self.w, self.h = w, h
        self.rng = np.random.default_rng(seed)
        self.rgb = np.zeros((h, w, 3), np.float32)
        self.a = np.zeros((h, w), np.float32)
        self._grain = None
        if paper:
            self.paper(paper)

    # shared pigment texture (granulation)
    @property
    def grain(self) -> np.ndarray:
        if self._grain is None:
            g1 = value_noise(self.h, self.w, max(2.0, self.w / 260), self.rng, 2)
            g2 = value_noise(self.h, self.w, max(6.0, self.w / 60), self.rng, 3)
            self._grain = (0.55 * g1 + 0.45 * g2).astype(np.float32)
        return self._grain

    def paper(self, color: str, fiber: float = 0.05, blotch: float = 0.06) -> None:
        base = hexc(color)
        fib = value_noise(self.h, self.w, max(1.5, self.w / 500), self.rng, 2)
        bl = value_noise(self.h, self.w, self.w / 3.0, self.rng, 3)
        tone = 1.0 + fiber * (fib - 0.5) + blotch * (bl - 0.5)
        self.rgb[:] = np.clip(base[None, None, :] * tone[..., None], 0, 1)
        self.a[:] = 1.0
        self.paper_rgb = base

    def _over(self, color, alpha: np.ndarray) -> None:
        c = np.asarray(color, np.float32)
        al = np.clip(alpha, 0, 1)[..., None]
        if c.ndim == 1:
            c = c[None, None, :]
        new_a = self.a + al[..., 0] * (1 - self.a)
        # "over" compositing with straight (non-premultiplied) alpha
        num = c * al + self.rgb * self.a[..., None] * (1 - al)
        self.rgb = np.where(new_a[..., None] > 1e-5, num / np.maximum(new_a[..., None], 1e-5), self.rgb)
        self.a = new_a

    def flat(self, mask: np.ndarray, color, opacity: float = 1.0, texture: float = 0.06) -> None:
        """Flat mass (gouache): slight tone variation from the granulation."""
        c = hexc(color) if isinstance(color, str) else np.asarray(color, np.float32)
        tone = 1.0 + texture * (self.grain - 0.5)
        col = np.clip(c[None, None, :] * tone[..., None], 0, 1)
        self._over(col, mask * opacity)

    def wash(self, mask: np.ndarray, color, opacity: float = 0.55, gran: float = 0.35,
             edge: float = 0.35, edge_px: float = 6.0, bleed: float = 0.0) -> None:
        """Transparent wash (multiply), granulation and pigment pooling at the edge."""
        c = hexc(color) if isinstance(color, str) else np.asarray(color, np.float32)
        m = mask
        if bleed > 0:
            n = value_noise(self.h, self.w, bleed * 3, self.rng, 2)
            m = np.clip(cv2.GaussianBlur(mask, (0, 0), bleed) * (0.7 + 0.6 * n), 0, 1) * 0.5 + mask * 0.5
        inner = cv2.GaussianBlur(m, (0, 0), edge_px)
        rim = np.clip(m - inner, 0, 1) * 2.2
        d = opacity * (1 - gran * 0.5 + gran * self.grain) + edge * rim
        d = np.clip(d * m, 0, 1)[..., None]
        if self.a.max() <= 0:
            self._over(c, d[..., 0])
            return
        tgt = self.rgb * c[None, None, :]
        self.rgb = self.rgb * (1 - d) + tgt * d
        self.a = np.maximum(self.a, d[..., 0])

    def glaze(self, mask: np.ndarray, color, opacity: float = 0.5) -> None:
        """Simple (normal) blend without granulation, for lights and highlights."""
        c = hexc(color) if isinstance(color, str) else np.asarray(color, np.float32)
        self._over(c, mask * opacity)

    # ------------------------------------------------------------ strokes

    def _stroke_poly(self, pts, width: float, taper: float, pressure: float, rng, closed: bool):
        p = resample(pts, 1.6, closed)
        if len(p) < 2:
            return None
        n = normals(p, closed)
        t = np.linspace(0, 1, len(p))
        prof = np.ones(len(p), np.float32)
        if taper > 0 and not closed:
            a = np.clip(t / taper, 0, 1)
            b = np.clip((1 - t) / taper, 0, 1)
            prof = np.minimum(np.sqrt(a), np.sqrt(b)) * 0.85 + 0.15
        prof = prof * (1 + pressure * smooth1d(len(p), 14, rng))
        wv = np.maximum(0.35, width * prof) * 0.5
        left = p + n * wv[:, None]
        right = p - n * wv[:, None]
        if closed:
            return [left, right]
        return [np.vstack([left, right[::-1]])]

    def ink(self, pts, width: float = 2.0, color=None, opacity: float = 0.95, taper: float = 0.18,
            pressure: float = 0.35, jitter: float = 0.6, closed: bool = False, mask: np.ndarray | None = None) -> None:
        c = INK if color is None else (hexc(color) if isinstance(color, str) else np.asarray(color, np.float32))
        p = np.asarray(pts, np.float32)
        if jitter > 0:
            p = wobble(p, jitter, self.rng, step=2.0, cell=30.0, closed=closed)
        polys = self._stroke_poly(p, width, taper, pressure, self.rng, closed)
        if polys is None:
            return
        if closed:
            outer = poly_mask(self.h, self.w, [polys[0]])
            inner = poly_mask(self.h, self.w, [polys[1]])
            m = np.abs(outer - inner)
        else:
            m = poly_mask(self.h, self.w, polys)
        if mask is not None:
            m = m * mask
        # ink is not perfect: slight dropout from the paper texture
        m = m * (0.86 + 0.14 * self.grain)
        self._over(c, m * opacity)

    def ink_many(self, lines, width=2.0, color=None, opacity=0.95, taper=0.25, pressure=0.3,
                 jitter=0.4, mask=None) -> None:
        """Many lines in a single pass (fast): all in the same mask."""
        c = INK if color is None else (hexc(color) if isinstance(color, str) else np.asarray(color, np.float32))
        polys = []
        for ln in lines:
            p = np.asarray(ln, np.float32)
            if len(p) < 2:
                continue
            if jitter > 0:
                p = wobble(p, jitter, self.rng, step=2.5, cell=24.0, closed=False)
            w = width * (0.8 + 0.4 * self.rng.random()) if np.isscalar(width) else width
            pp = self._stroke_poly(p, w, taper, pressure, self.rng, False)
            if pp:
                polys.extend(pp)
        if not polys:
            return
        m = poly_mask(self.h, self.w, polys)
        if mask is not None:
            m = m * mask
        m = m * (0.86 + 0.14 * self.grain)
        self._over(c, np.clip(m, 0, 1) * opacity)

    def contour(self, mask: np.ndarray, width: float = 2.2, color=None, opacity: float = 0.95,
                jitter: float = 0.8, breaks: float = 0.0, thresh: float = 0.5, min_len: int = 12) -> None:
        """Hand-drawn outline of the mask. `breaks` > 0 interrupts the stroke here and there (open line)."""
        m8 = (mask > thresh).astype(np.uint8)
        cs, _ = cv2.findContours(m8, cv2.RETR_LIST, cv2.CHAIN_APPROX_NONE)
        lines = []
        for cnt in cs:
            if len(cnt) < min_len:
                continue
            p = cnt[:, 0, :].astype(np.float32)
            p = resample(p, 2.0, True)
            if breaks <= 0:
                lines.append(np.vstack([p, p[:3]]))
                continue
            # split into segments with small gaps
            i = 0
            n = len(p)
            while i < n:
                seg = int(self.rng.integers(30, 120))
                gap = int(self.rng.integers(2, 8)) if self.rng.random() < breaks else 0
                lines.append(p[i:min(n, i + seg + 1)])
                i += seg + gap
        self.ink_many(lines, width=width, color=color, opacity=opacity, taper=0.12 if breaks else 0.0,
                      pressure=0.4, jitter=jitter)

    def hatch(self, mask: np.ndarray, angle: float = 45.0, spacing: float = 7.0, width: float = 1.3,
              color=None, opacity: float = 0.85, tone: np.ndarray | None = None, levels=(0.25, 0.5, 0.75),
              jitter: float = 0.5, broken: float = 0.25) -> None:
        """Hatching. Without `tone`: one layer. With `tone` (0..1, dark=1): crossed layers per level."""
        layers = [(angle, spacing, None)]
        if tone is not None:
            layers = []
            angs = [angle, angle + 90, angle + 45, angle - 30]
            for i, lv in enumerate(levels):
                layers.append((angs[i % len(angs)], spacing * (1.0 + 0.15 * i), lv))
        ys, xs = np.nonzero(mask > 0.02)
        if len(xs) == 0:
            return
        x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        R = math.hypot(x1 - x0, y1 - y0) / 2 + spacing * 2
        for ang, sp, lv in layers:
            a = math.radians(ang)
            d = np.array([math.cos(a), math.sin(a)], np.float32)
            nrm = np.array([-d[1], d[0]], np.float32)
            lines = []
            k = -R
            while k <= R:
                off = k + self.rng.uniform(-sp * 0.18, sp * 0.18)
                c0 = np.array([cx, cy], np.float32) + nrm * off
                if broken > 0 and self.rng.random() < broken:
                    # line broken into two pieces
                    s = self.rng.uniform(-0.4, 0.4) * R
                    lines.append(np.stack([c0 - d * R, c0 + d * (s - 3)]))
                    lines.append(np.stack([c0 + d * (s + 3), c0 + d * R]))
                else:
                    lines.append(np.stack([c0 - d * R, c0 + d * R]))
                k += sp
            region = mask if lv is None else mask * np.clip((tone - lv) * 6.0, 0, 1)
            if region.max() <= 0.02:
                continue
            self.ink_many(lines, width=width, color=color, opacity=opacity, taper=0.0, pressure=0.25,
                          jitter=jitter, mask=region)

    def stipple(self, mask: np.ndarray, density: float = 0.004, size: float = 1.2, color=None,
                opacity: float = 0.85) -> None:
        """Pen dots: round, slightly irregular in size and ink load, drawn at 4x subpixel precision."""
        c = INK if color is None else (hexc(color) if isinstance(color, str) else np.asarray(color, np.float32))
        prob = np.clip(mask, 0, 1) * density
        hit = self.rng.random(prob.shape) < prob
        ys, xs = np.nonzero(hit)
        m = np.zeros((self.h, self.w), np.float32)
        for x, y in zip(xs, ys):
            r = size * (0.55 + 0.9 * self.rng.random())
            cx, cy = x + self.rng.random(), y + self.rng.random()
            cv2.ellipse(m, (int(cx * SCALE), int(cy * SCALE)),
                        (max(1, int(r * SCALE)), max(1, int(r * (0.75 + 0.5 * self.rng.random()) * SCALE))),
                        float(self.rng.uniform(0, 180)), 0, 360, float(0.65 + 0.35 * self.rng.random()), -1,
                        lineType=cv2.LINE_AA, shift=SHIFT)
        m = cv2.GaussianBlur(m, (0, 0), 0.35)
        self._over(c, np.clip(m, 0, 1) * opacity)

    # ------------------------------------------------------------ output

    def finish(self, grain: float = 0.04, vignette: float = 0.0) -> None:
        tone = 1.0 + grain * (self.grain - 0.5)
        self.rgb = np.clip(self.rgb * tone[..., None], 0, 1)
        if vignette > 0:
            yy, xx = np.mgrid[0:self.h, 0:self.w].astype(np.float32)
            dx = (xx / self.w - 0.5) * 2
            dy = (yy / self.h - 0.5) * 2
            v = np.clip(1 - vignette * (dx * dx * 0.6 + dy * dy * 0.4), 0, 1)
            self.rgb *= v[..., None]

    def image(self) -> np.ndarray:
        out = np.dstack([self.rgb, self.a])
        return (np.clip(out, 0, 1) * 255 + 0.5).astype(np.uint8)

    def save(self, path: str, size: tuple[int, int] | None = None, opaque: bool = False) -> None:
        img = self.image()
        if size is not None and (img.shape[1], img.shape[0]) != size:
            img = cv2.resize(img, size, interpolation=cv2.INTER_AREA)
        if opaque:
            img = img[..., :3]
            imwrite(path, cv2.cvtColor(img, cv2.COLOR_RGB2BGR))
        else:
            imwrite(path, cv2.cvtColor(img, cv2.COLOR_RGBA2BGRA))
