"""Art of the three "tall tower" options, cut from three real works (public domain / CC0). Nothing is drawn from imagination.
  python prototypes/pilha-alta/arte.py FOLDER [apep] [olhos] [simum]      FOLDER holds the museums' own files:
    inherkhau.jpg   Cat killing a serpent, tomb of Inherkhau, facsimile by Charles K. Wilkinson. MET 30.4.1, CC0
                    https://images.metmuseum.org/CRDImages/eg/original/DP-39462-001.jpg
    khnumnakht.jpg  Coffin of Khnumnakht, eye panel, ca. 1850-1750 BC. MET 15.2.2a, b, public domain
                    https://images.metmuseum.org/CRDImages/eg/original/DP354911.jpg
    simoon.jpg      David Roberts / Louis Haghe, Approach of the Simoon, Desert at Gizeh, 1849. Cleveland 2012.263, CC0
                    https://openaccess-cdn.clevelandart.org/2012.263/2012.263_print.jpg
Writes prototypes/pilha-alta/art/*.png"""
import sys
from pathlib import Path

import cv2
import numpy as np
from scipy.interpolate import splev, splprep
from scipy.ndimage import gaussian_filter1d, median_filter, minimum_filter1d

SRC = Path(sys.argv[1])
OUT = Path(__file__).resolve().parent / "art"
LUM = np.array([.114, .587, .299], np.float32)


def load(name):
    return cv2.imdecode(np.fromfile(SRC / name, np.uint8), cv2.IMREAD_COLOR).astype(np.float32)


def save(name, a):
    ok, b = cv2.imencode(".png", np.clip(a, 0, 255).astype(np.uint8), [cv2.IMWRITE_PNG_COMPRESSION, 9])
    b.tofile(OUT / name)
    print(name, a.shape)


def curve(P, n=400, s=0.0):
    P = np.array(P, float)
    tck, _ = splprep(P.T, s=s, k=min(3, len(P) - 1))
    return np.array(splev(np.linspace(0, 1, n), tck)).T


def fill(poly, box, ss=4):
    x0, y0, x1, y1 = box
    m = np.zeros(((y1 - y0) * ss, (x1 - x0) * ss), np.uint8)
    cv2.fillPoly(m, [np.round((np.array(poly) - [x0, y0] + .5) * ss).astype(np.int32)], 255, cv2.LINE_AA)
    return cv2.resize(m, (x1 - x0, y1 - y0), interpolation=cv2.INTER_AREA).astype(np.float32) / 255


# ---------------------------------------------------------------------------------------------------------------- Apep
def grade(a, sat=1.28, lo=.03, span=.80):
    x = a / 255.
    g = (x @ LUM)[..., None]
    return np.clip((g + (x - g) * sat - lo) / span, 0, 1) * 255


def ink(a, k=.75):
    """the painter's carbon black, without the stains of the photograph"""
    g = (a @ LUM)[..., None] / 255
    d = np.clip((.36 - g) / .16, 0, 1) * k
    return a * (1 - d) + d * (np.array([26, 31, 42], np.float32) * (.55 + g * 1.9))


def apep_body(im):
    """the big hanging loop of the serpent, straightened along its own middle line and closed in a ring"""
    P = np.array([(3073, 1200), (3053, 1300), (3037, 1400), (3021, 1500), (3007, 1600), (3003, 1700), (3013, 1800), (3040, 1900), (3085, 1980), (3145, 2035),
                  (3205, 2050), (3270, 2035), (3330, 1985), (3375, 1900), (3395, 1800), (3407, 1700), (3404, 1600), (3395, 1500), (3382, 1400), (3366, 1300),
                  (3346, 1200), (3326, 1100), (3309, 1000), (3300, 900), (3303, 800), (3312, 700), (3322, 650)], float)
    tck, _ = splprep(P.T, s=200, k=3)
    u = np.linspace(0, 1, 6000)
    x, y = splev(u, tck)
    run = np.concatenate([[0], np.cumsum(np.hypot(np.diff(x), np.diff(y)))])
    n = int(run[-1])
    u = np.interp(np.arange(n), run, u)
    x, y = np.array(splev(u, tck))
    dx, dy = np.array(splev(u, tck, der=1))
    m = np.hypot(dx, dy)
    T = np.arange(-140, 141)
    S = cv2.remap(im, (x[:, None] - dy[:, None] / m[:, None] * T).astype(np.float32), (y[:, None] + dx[:, None] / m[:, None] * T).astype(np.float32), cv2.INTER_CUBIC).transpose(1, 0, 2)
    h, c = S.shape[0], 140
    lum = S @ LUM
    yellow = ((S[..., 2] - S[..., 0]) > 62) & (S[..., 2] > 140)
    low, belly = np.zeros(n), np.zeros(n)
    for s in range(n):
        q = c - 6
        while q > 5 and lum[q, s] > 88:
            q -= 1
        low[s] = q
        q = c + 10
        while q < h - 6 and not yellow[q:q + 4, s].all():
            q += 1
        belly[s] = q
    low = gaussian_filter1d(minimum_filter1d(low, 75), 22) - 16.0
    belly = gaussian_filter1d(median_filter(belly, 41), 10) - 9.0
    H = 128
    v = (np.arange(H) + .5) / H
    N = cv2.remap(S, np.repeat(np.arange(n, dtype=np.float32)[None, :], H, 0), (low + (belly - low) * v[:, None]).astype(np.float32), cv2.INTER_CUBIC)
    N = cv2.resize(N, (2003, H), interpolation=cv2.INTER_AREA)
    good = N[:, 900:1985]
    ref, mid = np.median(good, axis=1), np.median(good @ LUM, axis=1)
    skin = ((N @ LUM) > mid[:, None] * .86).astype(np.float32)
    skin[:18] = 1
    soft = lambda a: gaussian_filter1d(a, 55, axis=1, mode="nearest")
    N -= .85 * np.stack([soft((N[..., i] - ref[:, None, i]) * skin) / (soft(skin) + 1e-3) for i in range(3)], -1)
    ring = N[:, 862:1985]
    for part in (N[:, 18:322], N[:, 436:640]):
        ring = quilt(ring, part)
    ring = quilt(ring, ring[:, :86])[:, 46:-40]
    save("apep_corpo.png", ink(grade(ring)))


def quilt(a, b, ov=46):
    """joins two pieces of skin along the line where they differ least"""
    A, B = a[:, -ov:], b[:, :ov]
    D = ((A - B) ** 2).sum(-1)
    H = len(D)
    for y in range(1, H):
        p = np.pad(D[y - 1], (1, 1), constant_values=1e18)
        D[y] += np.minimum(np.minimum(p[:-2], p[1:-1]), p[2:])
    q, M = int(np.argmin(D[-1])), np.zeros((H, ov), np.float32)
    for y in range(H - 1, -1, -1):
        M[y, q:] = 1
        if y:
            q = min((D[y - 1, k], k) for k in (q - 1, q, q + 1) if 0 <= k < ov)[1]
    M = cv2.GaussianBlur(M, (5, 5), 1.2)[..., None]
    return np.concatenate([a[:, :-ov], A * (1 - M) + B * M, b[:, ov:]], 1)


HEAD = (2225, 1790, 2755, 2170)      # the head in the photograph; every point below is in its pixels
HINGE = (2524, 2088)
LIP = [(2250, 2024), (2264, 2037), (2284, 2050), (2312, 2070), (2345, 2089), (2382, 2101), (2420, 2109), (2460, 2110), (2492, 2102), (2524, 2088)]


def apep_head(im):
    x0, y0, x1, y1 = HEAD
    top = curve([(2252, 1998), (2257, 1986), (2279, 1972), (2310, 1960), (2350, 1948), (2400, 1938), (2450, 1933), (2480, 1938), (2507, 1953), (2530, 1943), (2558, 1920), (2585, 1890), (2605, 1855), (2616, 1828)], 300, 12)
    bot = curve([(2716, 2003), (2688, 2031), (2645, 2062), (2600, 2087), (2550, 2110), (2500, 2124), (2450, 2129), (2400, 2127), (2350, 2114), (2310, 2092), (2285, 2064), (2264, 2035), (2253, 2012), (2251, 1998)], 300, 20)
    nape = [(2614, 1826), (2635, 1832), (2655, 1844), (2675, 1860), (2693, 1882), (2704, 1905), (2711, 1940), (2715, 1970), (2716, 2003)]
    whole = np.concatenate([top, nape, bot])
    a = im[y0:y1, x0:x1].copy()
    hole = np.zeros(a.shape[:2], np.uint8)
    cv2.polylines(hole, [np.round(curve([(2716, 1925), (2709, 1950), (2706, 1980), (2708, 2005), (2714, 2030)], 80, 5) - [x0, y0]).astype(np.int32)], False, 255, 13)
    a = cv2.inpaint(np.clip(a, 0, 255).astype(np.uint8), hole, 7, cv2.INPAINT_TELEA).astype(np.float32)
    lip = curve(LIP, 200, 6)
    # under the lip line; the jaw keeps a round end behind the hinge, hidden by the head drawn over it
    t = np.linspace(-.30 * np.pi, .62 * np.pi, 40)
    knob = np.array(HINGE) + 30 * np.stack([np.cos(t), np.sin(t)], 1)
    A = fill(whole, HEAD)
    J = fill(np.concatenate([lip, knob, [(2480, 2160), (2230, 2160), (2230, 2024)]]), HEAD)
    U = fill(np.concatenate([lip, [(2522, 2100), (2513, 2114), (2498, 2128), (2480, 2160), (2230, 2160), (2230, 2024)]]), HEAD)
    # the painted head is lit from above by the game: a little more contrast, clean black
    a = ink(grade(a, 1.2, .02, .84), .6)
    yellow = np.clip(((a[..., 2] - a[..., 0]) - 70) / 40, 0, 1) * np.clip(((a @ LUM) - 110) / 30, 0, 1)      # what is left of the wall around it
    near = cv2.GaussianBlur(A, (0, 0), 5)
    A = A * (1 - yellow * (near < .93))
    # neck: fades into the body drawn under it
    ax = np.array([2650 - 2600, 1925 - 1992], float)
    ax /= np.hypot(*ax)
    yy, xx = np.mgrid[y0:y1, x0:x1]
    along = (xx - 2600) * ax[0] + (yy - 1992) * ax[1]
    fade = 1 - np.clip((along - 62) / 34, 0, 1)
    up = A * (1 - U) * fade
    save("apep_cabeca.png", np.dstack([a, up * 255]))
    save("apep_queixo.png", np.dstack([a, A * J * 255]))


WORK = {"apep": lambda: (lambda im: (apep_body(im), apep_head(im)))(load("inherkhau.jpg"))}
if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for w in sys.argv[2:] or WORK:
        WORK[w]()
