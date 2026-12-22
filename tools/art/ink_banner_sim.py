"""Bakes the fluid flipbook of the ink-wave banner (creator's pick A "Enxurrada", 2026-12-21). Everything is simulated here, nothing is drawn.

    python tools/art/ink_banner_sim.py [preview.png]

surge  "Enxurrada"        thick ink pushed in from the left: breaks on the right edge, sloshes, settles, pours away
                          (2D FLIP fluid, incompressible, 8,000 particles)

Output: assets/fx/ink_<name>.webp, an atlas of COLS x ROWS frames of FW x FH (half resolution). rgb = pigment colour,
a = thickness. scripts/fx/ink_banner.gdshader turns the thickness into a crisp wet surface.
"""
import sys
import numpy as np
from numba import njit
from PIL import Image
from scipy.ndimage import gaussian_filter, grey_closing

FPS, FRAMES = 30, 78
FW, FH = 380, 200               # one frame; covers 760 x 400 px of the banner
COLS, ROWS = 6, 13
KIND = "surge"
PREVIEW = sys.argv[1] if len(sys.argv) > 1 else ""

hexc = lambda h: np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)]) / 255.0
INDIGO, NIGHT = hexc("343a78"), hexc("20234c")
PIG = {k: hexc(v) for k, v in dict(magenta="d03a6e", lapis="2a50c8", teal="2aa6b0", ochre="e8a81c", orange="e66a14", violet="7a2a90").items()}


# ---------------------------------------------------------------- surge
H_, SP = 9.0, 4.0                                # grid cell, particle spacing, px
X1, FLOOR = 806.0, 262.0
PIS0, PIS1, PIS_T = -700.0, -46.0, 0.60          # the piston that shoves the ink in: from, to, seconds
OPEN_T = 1.98                                    # the shelf gives way
G = 4300.0


HOLES = np.array([66.0, 188.0, 262.0, 404.0, 537.0, 611.0, 706.0])       # where the shelf leaks


@njit(cache=True)
def shelf(x, t):
    """Is there shelf at x? It leaks at the holes from 0.55 s and gives way outwards from them at OPEN_T."""
    if t < 0.55:
        return True
    d = 1e9
    for h in HOLES:
        d = min(d, abs(x - h))
    return d > (H_ * 0.8 + max(0.0, t - OPEN_T) * 420.0)


@njit(cache=True, fastmath=True)
def flip(P, V, alive, ox, oy, nx, ny, dt, pis, pisv, tt, rest):
    n = P.shape[0]
    # 1 move
    for q in range(n):
        if alive[q]:
            V[q, 1] += G * dt
            if P[q, 1] < 0.0 and V[q, 1] < 0.0:
                V[q, 1] *= 0.93                  # spray does not shoot up into the HUD
            P[q, 0] += V[q, 0] * dt
            P[q, 1] += V[q, 1] * dt
    # 2 push particles apart (keeps the volume)
    g = SP * 1.08
    cnx, cny = int(nx * H_ / g) + 2, int(ny * H_ / g) + 2
    for it in range(2):
        head = -np.ones((cnx, cny), np.int32)
        nxt = -np.ones(n, np.int32)
        for q in range(n):
            if alive[q]:
                a, b = int((P[q, 0] - ox) / g), int((P[q, 1] - oy) / g)
                a = min(max(a, 0), cnx - 1); b = min(max(b, 0), cny - 1)
                nxt[q] = head[a, b]; head[a, b] = q
        md = SP * 0.94
        for q in range(n):
            if not alive[q]:
                continue
            a, b = int((P[q, 0] - ox) / g), int((P[q, 1] - oy) / g)
            for i in range(max(a - 1, 0), min(a + 2, cnx)):
                for j in range(max(b - 1, 0), min(b + 2, cny)):
                    o = head[i, j]
                    while o >= 0:
                        if o != q:
                            dx, dy = P[o, 0] - P[q, 0], P[o, 1] - P[q, 1]
                            d2 = dx * dx + dy * dy
                            if d2 > 1e-9 and d2 < md * md:
                                d = np.sqrt(d2)
                                k = 0.5 * (md - d) / d
                                P[q, 0] -= dx * k; P[q, 1] -= dy * k
                                P[o, 0] += dx * k; P[o, 1] += dy * k
                        o = nxt[o]
    # 3 walls
    for q in range(n):
        if not alive[q]:
            continue
        if P[q, 0] < pis + 1:
            P[q, 0] = pis + 1; V[q, 0] = max(V[q, 0], pisv)
        if P[q, 0] > X1 - 1:
            P[q, 0] = X1 - 1; V[q, 0] = min(V[q, 0], 0.0)
        fl = FLOOR - 1 + 5.0 * np.sin(P[q, 0] * 0.023 + 0.6) + 3.0 * np.sin(P[q, 0] * 0.061)
        if P[q, 1] > fl:
            if P[q, 1] < FLOOR + 14 and shelf(P[q, 0], tt):
                P[q, 1] = fl; V[q, 1] = min(V[q, 1], 0.0)
            elif tt < OPEN_T:
                V[q, 1] = min(V[q, 1], 150.0); V[q, 0] *= 0.7      # a leak runs slowly, as thick ink does
        if P[q, 1] > oy + (ny - 4) * H_ or P[q, 1] < oy + 3 * H_:
            alive[q] = False
    # 4 particles -> staggered grid
    u, v = np.zeros((nx, ny)), np.zeros((nx, ny))
    wu, wv = np.zeros((nx, ny)), np.zeros((nx, ny))
    rho = np.zeros((nx, ny)); fluid = np.zeros((nx, ny), np.bool_)
    for q in range(n):
        if not alive[q]:
            continue
        fluid[int((P[q, 0] - ox) / H_), int((P[q, 1] - oy) / H_)] = True
        for c in range(3):
            sx = 0.0 if c == 0 else 0.5
            sy = 0.0 if c == 1 else 0.5
            x, y = (P[q, 0] - ox) / H_ - sx, (P[q, 1] - oy) / H_ - sy
            a, b = int(x), int(y)
            fx, fy = x - a, y - b
            for i in range(2):
                for j in range(2):
                    w = (fx if i == 1 else 1 - fx) * (fy if j == 1 else 1 - fy)
                    if c == 0:
                        u[a + i, b + j] += w * V[q, 0]; wu[a + i, b + j] += w
                    elif c == 1:
                        v[a + i, b + j] += w * V[q, 1]; wv[a + i, b + j] += w
                    else:
                        rho[a + i, b + j] += w
    solid = np.zeros((nx, ny), np.bool_)
    for i in range(nx):
        for j in range(ny):
            if wu[i, j] > 0:
                u[i, j] /= wu[i, j]
            if wv[i, j] > 0:
                v[i, j] /= wv[i, j]
            x, y = ox + (i + 0.5) * H_, oy + (j + 0.5) * H_
            solid[i, j] = x < pis or x > X1 or (y > FLOOR and y < FLOOR + 2 * H_ and shelf(x, tt))
    for i in range(1, nx):
        for j in range(1, ny):
            if solid[i, j] or solid[i - 1, j]:
                u[i, j] = pisv if ox + i * H_ < pis + H_ else 0.0
            if solid[i, j] or solid[i, j - 1]:
                v[i, j] = 0.0
    u0, v0 = u.copy(), v.copy()
    # 5 incompressible, over-relaxed, with drift correction
    for it in range(70):
        for i in range(1, nx - 1):
            for j in range(1, ny - 1):
                if not fluid[i, j] or solid[i, j]:
                    continue
                l = 0.0 if solid[i - 1, j] else 1.0
                r = 0.0 if solid[i + 1, j] else 1.0
                t = 0.0 if solid[i, j - 1] else 1.0
                b2 = 0.0 if solid[i, j + 1] else 1.0
                m = l + r + t + b2
                if m == 0.0:
                    continue
                d = u[i + 1, j] - u[i, j] + v[i, j + 1] - v[i, j]
                c2 = rho[i, j] - rest
                if c2 > 0:
                    d -= c2 * 26.0
                k = -d / m * 1.9
                u[i, j] -= l * k; u[i + 1, j] += r * k
                v[i, j] -= t * k; v[i, j + 1] += b2 * k
    # 6 grid -> particles (FLIP with a pinch of PIC: thick ink)
    for q in range(n):
        if not alive[q]:
            continue
        for c in range(2):
            sx = 0.0 if c == 0 else 0.5
            sy = 0.0 if c == 1 else 0.5
            x, y = (P[q, 0] - ox) / H_ - sx, (P[q, 1] - oy) / H_ - sy
            a, b = int(x), int(y)
            fx, fy = x - a, y - b
            now = 0.0; old = 0.0; ws = 0.0
            for i in range(2):
                for j in range(2):
                    w = (fx if i == 1 else 1 - fx) * (fy if j == 1 else 1 - fy)
                    if c == 0 and wu[a + i, b + j] > 0:
                        now += w * u[a + i, b + j]; old += w * u0[a + i, b + j]; ws += w
                    elif c == 1 and wv[a + i, b + j] > 0:
                        now += w * v[a + i, b + j]; old += w * v0[a + i, b + j]; ws += w
            if ws > 0:
                now /= ws; old /= ws
                V[q, c] = 0.10 * now + 0.90 * (V[q, c] + now - old)


@njit(cache=True)
def splat(P, alive, col, R, x0, y0):
    out = np.zeros((FH, FW, 4))
    for q in range(P.shape[0]):
        if not alive[q]:
            continue
        cx, cy = (P[q, 0] - x0) * 0.5, (P[q, 1] - y0) * 0.5
        for y in range(max(0, int(cy - R)), min(FH, int(cy + R) + 2)):
            for x in range(max(0, int(cx - R)), min(FW, int(cx + R) + 2)):
                d = ((x + 0.5 - cx) ** 2 + (y + 0.5 - cy) ** 2) / (R * R)
                if d < 1.0:
                    k = (1.0 - d) ** 2
                    for i in range(3):
                        out[y, x, i] += k * col[q, i]
                    out[y, x, 3] += k
    return out


def surge():
    rng = np.random.default_rng(4)
    L = 650.0
    H = (X1 - PIS1) * 138.0 / L                  # settles about 130 px deep
    gx, gy = np.meshgrid(np.arange(PIS0 + 3, PIS0 + 3 + L, SP), np.arange(FLOOR - H, FLOOR - 2, SP))
    P = np.stack([gx.ravel(), gy.ravel()], 1) + rng.uniform(-0.4, 0.4, (gx.size, 2))
    n = len(P)
    # the ink is poured in layers: indigo, with veins of pigment between them
    u, v = (P[:, 0] - PIS0) / L, (P[:, 1] - (FLOOR - H)) / H
    col = np.repeat(INDIGO[None], n, 0)
    X, Y = u * 4.6, v
    for cx, cy, a, L2, w, nm in ((3.75, .36, -.10, 1.5, .10, "magenta"), (3.2, .74, .08, 1.7, .085, "teal"), (2.15, .30, .12, 1.3, .09, "ochre"),
                                 (1.75, .66, -.12, 1.5, .10, "magenta"), (.85, .40, .06, 1.2, .085, "teal"), (.6, .80, -.05, 1.2, .07, "ochre"), (4.45, .62, .2, .5, .11, "ochre")):
        d = (X - cx) / (L2 * 1.2)                             # brush-shaped streaks of pigment lying in the indigo
        col[(np.abs(d) < .5) & (np.abs(Y - cy - a * d - .05 * np.sin(d * 9 + cx)) < 0.62 * w * np.sqrt(np.clip(1 - 4 * d * d, 0, 1)))] = PIG[nm]
    V = np.zeros_like(P); alive = np.ones(n, np.bool_)
    ox, oy = PIS0 - 5 * H_, -420.0
    nx, ny = int((X1 - ox) / H_) + 5, int((760.0 - oy) / H_)
    rest = (H_ / SP) ** 2
    sub = 12
    dt = 1.0 / FPS / sub
    out = []
    V[:, 0] = (PIS1 - PIS0) * 2 / PIS_T * 0.8
    for f in range(FRAMES):
        out.append(splat(P, alive, col, 5.6, -20.0, -40.0))
        for s in range(sub):
            t = (f + s / sub) / FPS
            k = min(t / PIS_T, 1.0)
            if t < OPEN_T:
                V *= np.exp(-dt * (0.3 if t < 0.40 else 4.0))
            flip(P, V, alive, ox, oy, nx, ny, dt, PIS0 + (PIS1 - PIS0) * (1 - (1 - k) ** 2), (PIS1 - PIS0) * 2 * (1 - k) / PIS_T, t, rest)
        if f % 8 == 0:
            print(f, alive.sum(), "vmax", round(float(np.abs(V[alive]).max())), "top", round(float(np.percentile(P[alive][:, 1], 4))))
    full = np.pi * 5.6 ** 2 / 3.0 / (SP * 0.5) ** 2          # value inside a full body of ink
    o = np.stack([gaussian_filter(np.stack(out)[..., c], (0, 0.9, 0.9)) for c in range(4)], -1)
    disc = np.hypot(*np.mgrid[-7:8, -7:8]) < 7.5
    a = o[..., 3:] / full
    a[..., 0] = np.stack([np.maximum(k, gaussian_filter(grey_closing(np.minimum(k, 1), footprint=disc), 0.8)) for k in a[..., 0]])     # no pinholes in thick ink
    rgb = np.where(o[..., 3:] > 1e-6, o[..., :3] / np.maximum(o[..., 3:], 1e-6), INDIGO)
    return np.concatenate([rgb, np.clip(a / 1.25, 0, 1)], -1)


o = np.clip(surge(), 0, 1)
at = np.zeros((ROWS * FH, COLS * FW, 4), np.uint8)
for f in range(FRAMES):
    r, c = divmod(f, COLS)
    at[r * FH:(r + 1) * FH, c * FW:(c + 1) * FW] = np.round(o[f] * 255)
Image.fromarray(at).save("assets/fx/ink_%s.webp" % KIND, quality=88, alpha_quality=95, method=4, exact=True)
if KIND == "surge":
    # height of the surface over the shelf, for the letters that ride it: 1 px of height = 1 grey level, 48 columns
    top = np.zeros((FRAMES, 48), np.uint8)
    for f in range(FRAMES):
        for k in range(48):
            x = int((k + 0.5) * FW / 48)
            run = 0                                  # only the body that stands on the shelf counts, not the crest above it
            for y in range(130, -1, -1):
                if o[f, 20 + y, max(x - 3, 0):x + 4, 3].mean() > 0.4:
                    run += 1
                elif run or y < 118:
                    break
            top[f, k] = min(run * 2, 255)
    Image.fromarray(top).save("assets/fx/ink_surge_top.png")
if PREVIEW:
    pick = [3, 6, 10, 14, 18, 23, 30, 38, 50, 58, 64, 70]
    sh = Image.new("RGB", (4 * 480, 3 * 256), "#fff")
    for n, f in enumerate(pick):
        a = o[f, ..., 3:]
        if KIND == "surge":
            a = np.clip((a - 0.30) / 0.05, 0, 1)
        im = Image.fromarray(np.uint8(255 * (o[f, ..., :3] * a + np.array([.93, .72, .55]) * (1 - a))))
        sh.paste(im.resize((474, 250)), ((n % 4) * 480, (n // 4) * 256))
    sh.save(PREVIEW)
