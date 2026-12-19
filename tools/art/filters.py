"""Stylization filter study for the Egistone board (creator, 2026-12-07: "teste outros filtros, me mostre uma
variedade de filtros animados"). Every filter is built from the same animated render passes (albedo, diffuse
light, glossy, emission, environment, normal, depth), so they compare like for like. Research behind each one:
docs/art-references.md §10 ("Filter study").
Run inside Blender's Python (OpenImageIO + numpy):
  blender -b --factory-startup -P tools/art/filters.py -- <exr_dir> <out_dir> [filter ...]
"""
import glob
import math
import os
import sys

import numpy as np
import OpenImageIO as oiio

INK = np.array([0.165, 0.122, 0.102], np.float32)        # #2a1f1a in sRGB (filters work in sRGB space)


# ------------------------------------------------------------------ io
def load(path):
    inp = oiio.ImageInput.open(path)
    out = {}
    k = 0
    while inp.seek_subimage(k, 0):
        spec = inp.spec()
        px = np.array(inp.read_image(oiio.FLOAT), np.float32).reshape(spec.height, spec.width, spec.nchannels)
        name = spec.channelnames[0].split(".")[1]
        out[name] = px
        k += 1
    inp.close()
    return out


def save(path, rgb):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    h, w, _ = rgb.shape
    o = oiio.ImageOutput.create(path)
    o.open(path, oiio.ImageSpec(w, h, 3, oiio.UINT8))
    o.write_image((np.clip(rgb, 0, 1) * 255 + 0.5).astype(np.uint8))
    o.close()


def to_srgb(x):
    x = np.clip(x, 0, None)
    return np.where(x <= 0.0031308, x * 12.92, 1.055 * np.power(x, 1 / 2.4) - 0.055)


def lum(x):
    return x[..., 0] * 0.2126 + x[..., 1] * 0.7152 + x[..., 2] * 0.0722


def smooth(e0, e1, x):
    t = np.clip((x - e0) / (e1 - e0), 0, 1)
    return t * t * (3 - 2 * t)


# ------------------------------------------------------------------ image ops
def box(a, r, axis):
    if r <= 0:
        return a
    pad = [(r + 1, r) if i == axis else (0, 0) for i in range(a.ndim)]
    c = np.cumsum(np.pad(a, pad, mode="edge"), axis=axis, dtype=np.float64)
    n = a.shape[axis]
    hi = np.take(c, np.arange(2 * r + 1, 2 * r + 1 + n), axis=axis)
    lo = np.take(c, np.arange(0, n), axis=axis)
    return ((hi - lo) / (2 * r + 1)).astype(np.float32)


def blur(a, r):
    for _ in range(3):
        a = box(box(a, r, 0), r, 1)
    return a


def shift(a, dy, dx):
    return np.roll(np.roll(a, dy, 0), dx, 1)


def dilate(m, r):
    out = m.copy()
    for dy in range(-r, r + 1):
        for dx in range(-r, r + 1):
            if dy * dy + dx * dx <= r * r:
                out = np.maximum(out, shift(m, dy, dx))
    return out


def edges(P, depth_k=1.0, normal_k=1.0):
    """Ink lines where depth or normal breaks (the usual Moebius recreation: Sobel on depth + normal buffers)."""
    Z = np.log(np.clip(P["Depth"][..., 0], 0.1, 400.0))
    N = P["Normal"]
    dz = np.abs(Z - shift(Z, 0, 1)) + np.abs(Z - shift(Z, 1, 0))
    dn = (np.abs(N - shift(N, 0, 1)) + np.abs(N - shift(N, 1, 0))).sum(-1)
    e = np.clip((dz - 0.012) * 40.0, 0, 1) * depth_k + np.clip((dn - 0.35) * 2.0, 0, 1) * normal_k
    # light itself (souls, glyph fire) is never outlined: it would read as solid sticks
    glow = dilate((lum(P["Emission"]) > 0.08).astype(np.float32), 2)
    return np.clip(e, 0, 1) * (1 - glow)


def kuwahara(img, r):
    """Painterly flattening (Kuwahara): each pixel takes the mean of its least-varied quadrant."""
    h, w, _ = img.shape
    mean = box(box(img, r // 2 + 0, 0), r // 2 + 0, 1)
    sq = box(box(img * img, r // 2, 0), r // 2, 1)
    var = (sq - mean * mean).sum(-1)
    o = r // 2 + 1
    best = None
    bestv = None
    for dy, dx in ((-o, -o), (-o, o), (o, -o), (o, o)):
        m = shift(mean, dy, dx)
        v = shift(var, dy, dx)
        if best is None:
            best, bestv = m, v
        else:
            pick = v < bestv
            best = np.where(pick[..., None], m, best)
            bestv = np.where(pick, v, bestv)
    return best


def paper(h, w, seed=3, scale=1.0):
    rng = np.random.default_rng(seed)
    n = np.zeros((h, w), np.float32)
    for k, a in ((2, 0.5), (6, 0.3), (18, 0.2)):
        layer = rng.random((h // k + 2, w // k + 2)).astype(np.float32)
        layer = np.kron(layer, np.ones((k, k), np.float32))[:h, :w]
        n += blur(layer, max(1, k // 2)) * a
    n = (n - n.min()) / (n.max() - n.min() + 1e-6)
    return n


def bloom(rgb_lin, strength=1.0):
    hot = np.clip(rgb_lin - 0.9, 0, None)
    halo = blur(hot, 3) * 0.6 + blur(hot, 9) * 0.5 + blur(hot, 22) * 0.4
    return rgb_lin + halo * np.array([1.0, 0.85, 0.55], np.float32) * strength


# ------------------------------------------------------------------ the shared lighting decomposition
def parts(P):
    A = P["Diffuse Color"]
    Lt = P["Diffuse Direct"]
    spec = P["Glossy Direct"] * P["Glossy Color"]
    E = P["Emission"]
    ENV = P["Environment"]
    light = lum(Lt)                       # light falling on the surface, irrespective of its paint
    return A, Lt, spec, E, ENV, light


def wobble(img, frame, amp=1.6, period=3, seed=0):
    """Hand tremor that 'boils' at 8 fps (stable between steps so it does not flicker)."""
    h, w = img.shape[:2]
    step = frame // period
    rng = np.random.default_rng(seed + step * 7)
    gy = blur(rng.standard_normal((h, w)).astype(np.float32), 12) * 30.0 * amp
    gx = blur(rng.standard_normal((h, w)).astype(np.float32), 12) * 30.0 * amp
    yy, xx = np.mgrid[0:h, 0:w]
    sy = np.clip((yy + gy).astype(np.int32), 0, h - 1)
    sx = np.clip((xx + gx).astype(np.int32), 0, w - 1)
    return img[sy, sx]


# ------------------------------------------------------------------ the filters
def f_premium(P, frame):
    """Soft lit 'premium mobile' (Royal Match): full PBR light, AO, bloom, no line."""
    rgb = bloom(P["Combined"][..., :3], 1.0)
    s = to_srgb(rgb)
    g = lum(s)[..., None]
    return np.clip(g + (s - g) * 1.12, 0, 1)


def f_cel(P, frame):
    """Clean cel (Sable / Wind Waker): three flat light bands, violet shade, a thin ink line."""
    A, Lt, spec, E, ENV, light = parts(P)
    b = smooth(0.32, 0.36, light) * 0.55 + smooth(0.75, 0.8, light) * 0.45
    tint = np.array([0.42, 0.38, 0.62], np.float32) * (1 - b[..., None]) + np.array([1.12, 1.02, 0.9], np.float32) * b[..., None]
    rgb = A * tint + E + ENV + spec * 0.3
    s = to_srgb(bloom(rgb, 0.8))
    e = edges(P)
    return s * (1 - e[..., None]) + INK * e[..., None]


def f_moebius(P, frame):
    """The current look: two bands + screen-space ink hatching and stipple that build up as light falls; lines
    boil at 8 fps like hand-drawn animation."""
    A, Lt, spec, E, ENV, light = parts(P)
    band = smooth(0.42, 0.5, light)
    tint = np.array([0.45, 0.4, 0.66], np.float32) * (1 - band[..., None]) + np.array([1.1, 1.0, 0.9], np.float32) * band[..., None]
    rgb = A * tint + E + ENV
    s = to_srgb(bloom(rgb, 0.8))
    h, w = light.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    j = (frame // 3) % 3
    dark = 1 - smooth(0.15, 0.6, light)
    geo = (P["Depth"][..., 0] < 300).astype(np.float32)
    wave = 0.5 + 0.5 * np.sin((xx + yy + j * 1.3) * 2 * math.pi / 6.5)
    h1 = (wave > 1 - dark * 0.45) * geo
    wave2 = 0.5 + 0.5 * np.sin((xx - yy + j) * 2 * math.pi / 6.5)
    h2 = (wave2 > 1 - np.clip(dark - 0.45, 0, 1) * 0.6) * geo
    ink = np.clip(np.maximum(h1, h2) * 0.75 + edges(P), 0, 1)
    return s * (1 - ink[..., None]) + INK * ink[..., None]


_paper_cache = {}


def f_watercolor(P, frame):
    """Watercolour: Kuwahara flattening, pigment edge darkening (difference of Gaussians), paper granulation in
    the valleys, soft pigment lines, hand tremor that boils at 8 fps."""
    A, Lt, spec, E, ENV, light = parts(P)
    band = smooth(0.25, 0.7, light)
    tint = np.array([0.55, 0.5, 0.72], np.float32) * (1 - band[..., None]) + np.array([1.08, 1.0, 0.92], np.float32) * band[..., None]
    s = to_srgb(bloom(A * tint + E + ENV, 0.7))
    s = wobble(s, frame, 0.8, 3, 11)
    s = kuwahara(s, 3)
    g = lum(s)
    dog = blur(g, 2) - blur(g, 7)
    s = s * (1 - np.clip(-dog * 2.2, 0, 0.35))[..., None]
    h, w = g.shape
    if (h, w) not in _paper_cache:
        _paper_cache[(h, w)] = paper(h, w, 5)
    pp = _paper_cache[(h, w)]
    gran = 1 - (1 - pp) * 0.16 * (1 - g)
    s = s * gran[..., None]
    e = blur(wobble(edges(P, 1.0, 0.6), frame, 1.2, 3, 11), 1)
    s = s * (1 - e[..., None] * 0.45) + np.array([0.35, 0.22, 0.25], np.float32) * e[..., None] * 0.45
    paper_col = np.array([0.98, 0.95, 0.88], np.float32)
    return s * 0.97 + paper_col * 0.03 * pp[..., None]


def f_riso(P, frame):
    """Risograph print: three inks (fluorescent pink, blue, yellow) as rotated halftone screens, overprinting
    by multiply, slightly out of register (jitters like a print run), black key line."""
    A, Lt, spec, E, ENV, light = parts(P)
    s = to_srgb(bloom(P["Combined"][..., :3], 0.8))
    s = np.power(np.clip(s, 0, 1), 0.75)          # riso inks are light: keep the coverage open
    h, w = light.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    inks = [(np.array([1.0, 0.28, 0.69]), 1, 15.0), (np.array([0.0, 0.47, 0.75]), 0, 75.0),
            (np.array([1.0, 0.91, 0.0]), 2, 0.0)]
    out = np.ones((h, w, 3), np.float32) * np.array([0.96, 0.94, 0.89], np.float32)
    rng = np.random.default_rng(frame // 4)
    cell = 5.0
    for col, ch, ang in inks:
        dens = np.clip(1.0 - s[..., ch], 0, 1)
        oy, ox = rng.uniform(-1.6, 1.6, 2)
        a = math.radians(ang)
        u = ((xx + ox) * math.cos(a) + (yy + oy) * math.sin(a)) / cell
        v = (-(xx + ox) * math.sin(a) + (yy + oy) * math.cos(a)) / cell
        d = np.sqrt((u - np.round(u)) ** 2 + (v - np.round(v)) ** 2)
        dot = smooth(0.0, 0.08, np.sqrt(dens) * 0.62 - d)
        dot = shift(dot, int(round(oy)), int(round(ox)))
        out *= 1 - dot[..., None] * (1 - col.astype(np.float32))
    e = edges(P)
    return out * (1 - e[..., None] * 0.85) + np.array([0.12, 0.1, 0.12], np.float32) * e[..., None] * 0.85


def f_engraving(P, frame):
    """Hand-coloured copperplate engraving (Description de l'Égypte, 1809-1829): sepia line work whose strokes
    swell in the shade and follow the form, over flat watercolour tints on cream paper."""
    A, Lt, spec, E, ENV, light = parts(P)
    tint = to_srgb(A * 0.85 + E * 0.6 + ENV)
    tint = tint * 0.75 + 0.25 * np.array([0.98, 0.94, 0.84], np.float32)
    h, w = light.shape
    yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
    N = P["Normal"]
    j = (frame // 3) % 2
    phase = (yy + N[..., 0] * 6.0 + N[..., 2] * 3.0 + j * 0.6) * 2 * math.pi / 4.0
    wave = 0.5 + 0.5 * np.sin(phase)
    dark = 1 - smooth(0.12, 0.75, light)
    geo = (P["Depth"][..., 0] < 300).astype(np.float32)
    l1 = smooth(0.0, 0.15, wave - (1 - dark * 0.7)) * geo
    phase2 = (xx * 0.8 + yy * 0.6 + N[..., 1] * 5.0) * 2 * math.pi / 4.0
    l2 = smooth(0.0, 0.15, 0.5 + 0.5 * np.sin(phase2) - (1 - np.clip(dark - 0.5, 0, 1) * 1.2)) * geo
    sepia = np.array([0.23, 0.16, 0.12], np.float32)
    ink = np.clip(np.maximum(l1, l2) * 0.85 + edges(P) * 0.9, 0, 1)
    out = tint * (1 - ink[..., None]) + sepia * ink[..., None]
    g = to_srgb(bloom(E, 1.0))
    return np.clip(out + g * 0.35, 0, 1)


def f_tomb(P, frame):
    """Egyptian tomb painting: flat mineral pigments without cast light, bold carbon contour, plaster grain."""
    A, Lt, spec, E, ENV, light = parts(P)
    flat = np.round(to_srgb(A * 1.05) * 7) / 7 + to_srgb(ENV * 0.95)
    h, w = light.shape
    if ("tomb", h, w) not in _paper_cache:
        _paper_cache[("tomb", h, w)] = paper(h, w, 9)
    pp = _paper_cache[("tomb", h, w)]
    flat = flat * (0.9 + 0.12 * pp[..., None])
    glow = to_srgb(bloom(E, 0.6))
    flat = np.clip(flat + glow, 0, 1)
    e = dilate(edges(P, 1.0, 0.7), 1)
    return flat * (1 - e[..., None]) + np.array([0.13, 0.11, 0.11], np.float32) * e[..., None]


def f_inkpaint(P, frame):
    """Pen and ink over painted fills (Hades-like): bold variable ink silhouettes, painterly 4-level fills with
    soft gradients, saturated, light that blooms."""
    A, Lt, spec, E, ENV, light = parts(P)
    band = np.round(np.clip(light * 2.4, 0, 3)) / 3
    band = blur(band[..., None], 1)[..., 0]
    tint = np.array([0.4, 0.33, 0.6], np.float32) * (1 - band[..., None]) + np.array([1.18, 1.04, 0.9], np.float32) * band[..., None]
    s = to_srgb(bloom(A * tint + E + ENV + spec * 0.5, 1.1))
    s = kuwahara(s, 4)
    g = lum(s)[..., None]
    s = np.clip(g + (s - g) * 1.25, 0, 1)
    Z = P["Depth"][..., 0]
    e = edges(P, 1.0, 0.8)
    near = (Z < 32).astype(np.float32)
    e = np.maximum(e, dilate(e * near, 1))
    return s * (1 - e[..., None]) + np.array([0.08, 0.06, 0.08], np.float32) * e[..., None]


FILTERS = {"premium": f_premium, "cel": f_cel, "moebius": f_moebius, "watercolor": f_watercolor, "riso": f_riso,
           "engraving": f_engraving, "tomb": f_tomb, "inkpaint": f_inkpaint}


if __name__ == "__main__":
    args = sys.argv[sys.argv.index("--") + 1:]
    src, dst = args[0], args[1]
    names = args[2:] or list(FILTERS)
    frames = sorted(glob.glob(os.path.join(src, "f*.exr")))
    for i, f in enumerate(frames):
        P = load(f)
        for n in names:
            save(os.path.join(dst, n, f"f{i:04d}.png"), FILTERS[n](P, i))
        print("frame", i, flush=True)
    print("done", len(frames))
