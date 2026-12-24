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
    fade = 1 - np.clip((along - 30) / 30, 0, 1)
    up = A * (1 - U) * fade
    save("apep_cabeca.png", np.dstack([a, up * 255]))
    save("apep_queixo.png", np.dstack([a, A * J * 255]))


# ---------------------------------------------------------------------------------------------------------------- eyes
# Points in the pixels of the photograph. "in" is the edge of the white, "out" the outer edge of the kohl; both from the left corner to the right.
EYES = {
    "e": dict(box=(960, 1490, 1828, 2266), iris=(1524, 1762, 93), beak=(1700, 1828),
              up=[(1232, 1774), (1250, 1762), (1275, 1751), (1300, 1741), (1330, 1731), (1360, 1722), (1400, 1713), (1440, 1706), (1475, 1700), (1520, 1697), (1560, 1698), (1592, 1702), (1610, 1710), (1630, 1725), (1650, 1745), (1665, 1768), (1680, 1795), (1695, 1822), (1710, 1840)],
              low=[(1232, 1774), (1245, 1785), (1262, 1796), (1290, 1812), (1320, 1825), (1360, 1835), (1400, 1841), (1440, 1844), (1480, 1846), (1520, 1844), (1560, 1842), (1600, 1840), (1630, 1839), (1660, 1838), (1690, 1838), (1710, 1840)],
              top=[(1196, 1768), (1215, 1754), (1232, 1743), (1260, 1728), (1300, 1710), (1350, 1695), (1400, 1684), (1450, 1674), (1500, 1669), (1540, 1667), (1580, 1669), (1620, 1677), (1650, 1693), (1672, 1718), (1690, 1748), (1710, 1779), (1730, 1804), (1760, 1831)]),
    "d": dict(box=(1902, 1490, 2770, 2266), iris=(2216, 1768, 91), beak=(1902, 2050),
              up=[(2040, 1842), (2050, 1822), (2065, 1800), (2085, 1770), (2105, 1740), (2125, 1720), (2145, 1706), (2170, 1700), (2200, 1697), (2240, 1699), (2270, 1705), (2300, 1710), (2340, 1716), (2380, 1726), (2420, 1738), (2450, 1748), (2480, 1760), (2498, 1772)],
              low=[(2040, 1842), (2080, 1843), (2120, 1845), (2160, 1848), (2200, 1850), (2240, 1850), (2280, 1848), (2320, 1842), (2360, 1835), (2400, 1825), (2440, 1810), (2470, 1795), (2490, 1782), (2498, 1772)],
              top=[(1990, 1824), (2010, 1804), (2030, 1778), (2050, 1746), (2070, 1716), (2090, 1694), (2115, 1680), (2150, 1672), (2200, 1669), (2250, 1671), (2300, 1677), (2350, 1687), (2400, 1699), (2450, 1716), (2490, 1732), (2520, 1748), (2545, 1764)]),
}


def crackless(a, box):
    """the long split of the coffin's boards, closed with the wood and paint beside it"""
    x0, y0, x1, y1 = box
    g = cv2.GaussianBlur(a @ LUM, (0, 0), 1.2)
    X = np.arange(x1 - x0)
    base = 1484 + (447 - .0157 * ((X + x0 - 946) * .7547)) / .7547 - y0
    ys = np.zeros(len(X))
    for i in X:
        lo = int(base[i]) - 9
        ys[i] = lo + int(np.argmin(g[lo:lo + 19, i]))
    ys = gaussian_filter1d(median_filter(ys, 31), 4)
    m = np.zeros(a.shape[:2], np.uint8)
    cv2.polylines(m, [np.stack([X, ys], 1).round().astype(np.int32)], False, 255, 9)
    # copied from the rows above: the bars and the wood run downwards there
    yy, xx = np.mgrid[0:a.shape[0], 0:a.shape[1]].astype(np.float32)
    up = cv2.remap(a, xx, yy - 11, cv2.INTER_LINEAR, borderMode=cv2.BORDER_REFLECT)
    k = cv2.GaussianBlur(m.astype(np.float32) / 255, (0, 0), 1.6)[..., None]
    return a * (1 - k) + up * k


def eyes(im):
    half = lambda a: cv2.resize(a, None, fx=.5, fy=.5, interpolation=cv2.INTER_AREA)
    for side, E in EYES.items():
        x0, y0, x1, y1 = E["box"]
        w, h = x1 - x0, y1 - y0
        a = crackless(im[y0:y1, x0:x1].copy(), E["box"])
        lum = a @ LUM
        xs = np.arange(x0, x1) + .5
        line = lambda P: (lambda q: np.interp(xs, q[:, 0], q[:, 1]))(curve(sorted(P), 600, 10))
        up, low, top = line(E["up"]), line(E["low"]), line(E["top"])
        cl, cr = E["up"][0][0], E["up"][-1][0]
        inside = (xs > cl) & (xs < cr)
        # 1. the paint on the wood: brow, tail, marks and the lower line of kohl
        A = np.clip((102 - cv2.GaussianBlur(lum, (0, 0), .8)) / 22, 0, 1).astype(np.float32)
        yy = (np.arange(h) + y0 + .5)[:, None]
        frame = (yy > 1511) & (yy < 2244) & (xs[None] > 971) & (xs[None] < 2742)          # the panel inside its painted border
        A *= frame
        white = (yy > up[None] - 4) & (yy < low[None] + 3) & inside[None]
        A[white] = 0
        n, lab, st, _ = cv2.connectedComponentsWithStats((A > .5).astype(np.uint8), connectivity=8)
        keep = np.isin(lab, [i for i in range(1, n) if st[i, cv2.CC_STAT_AREA] > 900])
        A *= cv2.dilate(keep.astype(np.uint8), np.ones((5, 5))).astype(np.float32)
        A = cv2.morphologyEx(A, cv2.MORPH_CLOSE, np.ones((9, 9))) * frame       # flakes the size of a grain
        solid = np.zeros_like(A, np.uint8)
        for c in cv2.findContours((A > .5).astype(np.uint8), cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)[0]:
            cv2.drawContours(solid, [c], -1, 1, -1)
        holes = (solid > 0) & (A < .5)
        n, lab, st, _ = cv2.connectedComponentsWithStats(holes.astype(np.uint8), connectivity=4)
        A[np.isin(lab, [i for i in range(1, n) if st[i, cv2.CC_STAT_AREA] < 2600])] = 1     # not the wood between the bar and the curl
        A[white] = 0
        A[(yy > low[None] - 1) & (yy < low[None] + 17) & inside[None]] = 1
        ink_ = np.array([24, 27, 30], np.float32)
        paint = a.copy()
        bare = np.clip((lum - 88) / 30, 0, 1)[..., None]
        paint = paint * (1 - bare) + ink_ * bare                               # what the wood still lent to the edge
        lid = (yy < up[None] + 2) & (yy > top[None] - 6) & (xs[None] > min(cl, E["top"][0][0]) - 2) & (xs[None] < E["top"][-1][0] + 2)
        n, lab, st, cen = cv2.connectedComponentsWithStats((A > .35).astype(np.uint8), connectivity=8)
        big = [i for i in range(1, n) if st[i, cv2.CC_STAT_AREA] > 9000]
        brow = min(big, key=lambda i: cen[i][1])
        nbrow = A * cv2.dilate((lab == brow).astype(np.uint8), np.ones((7, 7))).astype(np.float32)
        rest = A * (1 - (nbrow > 0))

        def clean(M, thin=13):              # edges without the nicks of the split and of the border, with the black contour whole again
            M = np.clip((cv2.GaussianBlur(cv2.morphologyEx(M, cv2.MORPH_OPEN, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (thin, thin))), (0, 0), 3.5) - .5) / .30 + .5, 0, 1)
            n, lab, st, _ = cv2.connectedComponentsWithStats((M > .5).astype(np.uint8), connectivity=8)
            M = M * cv2.dilate(np.isin(lab, [i for i in range(1, n) if st[i, cv2.CC_STAT_AREA] > 4000]).astype(np.uint8), np.ones((5, 5)))
            d = cv2.distanceTransform((M > .5).astype(np.uint8), cv2.DIST_L2, 5)
            return M, np.clip((8.5 - d) / 2.5, 0, 1)[..., None]
        nbrow, eb = clean(nbrow, 37)
        rest2, er = clean(rest)
        rest = np.where((yy > low[None] + 26) | ~inside[None], rest2, np.maximum(rest, rest2))
        pbrow = paint * (1 - eb) + ink_ * eb
        paint = np.where((yy > low[None] + 18)[..., None], paint * (1 - er) + ink_ * er, paint)
        # the upper line of kohl travels with the lid, so it has its own picture
        band = np.clip(np.minimum(yy - top[None] + 1.5, up[None] - yy + 2.5) / 3, 0, 1) * (inside[None]).astype(np.float32)
        ends = np.clip(np.minimum(xs - cl, cr - xs) / 14, 0, 1)[None]
        lidp = paint * (1 - np.clip((lum - 60) / 40, 0, 1)[..., None] * .75) + ink_ * np.clip((lum - 60) / 40, 0, 1)[..., None] * .75
        stat = rest * (1 - lid * ((xs > cl + 16) & (xs < cr - 16))[None])       # a little under the lid at both corners, so no seam shows
        save(f"olho_{side}_tinta.png", half(np.dstack([grade(paint, 1.7, .0, .80), stat * 255])))
        save(f"olho_{side}_testa.png", half(np.dstack([grade(pbrow, 1.7, .0, .80), nbrow * 255])))
        save(f"olho_{side}_kohl.png", half(np.dstack([lidp, band * 255])))
        # 2. the white with its red stipple, where the iris was the colours of both sides meet
        cx, cy, r = E["iris"]
        out = np.hypot(xs[None] - cx, yy - cy)
        ok = ((yy > up[None] + 6) & (yy < low[None] - 6) & (xs[None] > cl + 6) & (xs[None] < cr - 6) & (out > r + 8)).astype(np.float32)
        near = np.zeros_like(a)
        got = np.zeros((h, w), np.float32)
        for sg in (6, 14, 34, 80):              # the closest good white first, further ones only where nothing is near
            k = cv2.GaussianBlur(ok, (0, 0), sg)
            v = cv2.GaussianBlur(a * ok[..., None], (0, 0), sg) / (k[..., None] + 1e-6)
            m = np.clip(k * 12, 0, 1) * (1 - got)
            near += v * m[..., None]
            got += m
        near /= np.maximum(got, 1e-3)[..., None]
        k = cv2.GaussianBlur(ok, (0, 0), 1.5)[..., None] * ok[..., None]
        W = a * k + (near + np.random.default_rng(5).normal(0, 3.0, (h, w))[..., None]) * (1 - k)
        save(f"olho_{side}_branco.png", half(grade(W, 1.22, .02, .90)))
        # 3. the edges, one column of numbers for each column of the picture (y / height; 16 bits in two bytes would be spare: 8 bits of 776 px = 3 px, so floats)
        ub, lb, tb = [np.where(inside, v, np.interp(xs, [cl, cr], [E["up"][0][1], E["up"][-1][1]])) for v in (up, low, top)]
        tb = np.where(inside, top, ub)
        (np.stack([ub - y0, lb - y0, tb - y0, inside.astype(float)], 1) / [h, h, h, 1]).astype("<f4").tofile(OUT / f"olho_{side}_curvas.bin")
    # 4. the iris: the right one, with the caps that the kohl hides folded back from its own texture
    cx, cy, r = EYES["d"]["iris"]
    R = r + 6
    a = im[cy - R:cy + R, cx - R:cx + R].copy()
    t0, t1 = 1704 - (cy - R), 1842 - (cy - R)
    for j in range(2 * R):
        if j < t0:
            a[j] = a[min(2 * R - 1, 2 * t0 - j)]
        elif j > t1:
            a[j] = a[max(0, 2 * t1 - j)]
    yy, xx = np.mgrid[0:2 * R, 0:2 * R] + .5
    d = np.hypot(xx - R, yy - R)
    light = np.clip(((a @ LUM) - 70) / 30, 0, 1)[..., None]
    a = a * (1 - light) + np.array([30, 28, 40], np.float32) * light
    save("olho_iris.png", np.dstack([grade(a, 1.3, .02, .62), np.clip((r - d) / 2.5, 0, 1) * 255]))


# --------------------------------------------------------------------------------------------------------------- Simum
def seamless(a, ov):
    """the same picture, whose right side goes on into its left side: wide blend for the large washes, narrow for the grain"""
    w = a.shape[1] - ov
    L, R = a[:, w:].copy(), a[:, :ov].copy()          # the end of the picture melts into its beginning
    out, x = 0, np.arange(ov) + .5
    gl, gr = L, R
    for sg, wide in ((2, 10), (6, 24), (18, 60), (50, 130), (None, ov * .5)):
        l2, r2 = (cv2.GaussianBlur(gl, (0, 0), sg), cv2.GaussianBlur(gr, (0, 0), sg)) if sg else (0, 0)
        m = np.clip((x - ov / 2) / min(wide, ov * .5) + .5, 0, 1)
        m = (m * m * (3 - 2 * m))[None, :, None]
        out = out + (gl - l2) * (1 - m) + (gr - r2) * m
        gl, gr = l2, r2
    return np.concatenate([out, a[:, ov:w]], 1)


def oct_dirs(n):
    """the direction of each texel of a square that folds into a sphere (octahedron)"""
    g = (np.arange(n) + .5) / n * 2 - 1
    x, y = np.meshgrid(g, g)
    z = 1 - abs(x) - abs(y)
    k = np.clip(-z, 0, 1)
    x, y = x - np.sign(x) * k, y - np.sign(y) * k
    d = np.stack([x, y, z], -1)
    return d / np.linalg.norm(d, axis=-1, keepdims=True)


def billow(n=512, pad=8):
    """a ball of dust: lobes on lobes, as the front of a sandstorm is made (AMS glossary, "haboob"). RGB normal, A height."""
    rng = np.random.default_rng(11)

    def spread(m):                      # points spread over a sphere
        i = np.arange(m) + .5
        ph, th = np.arccos(1 - 2 * i / m), np.pi * (1 + 5 ** .5) * i
        d = np.stack([np.cos(th) * np.sin(ph), np.sin(th) * np.sin(ph), np.cos(ph)], 1) + rng.normal(0, .5 / m ** .5, (m, 3))
        return d / np.linalg.norm(d, axis=1, keepdims=True)
    D = oct_dirs(n - 2 * pad).reshape(-1, 3).astype(np.float32)
    H, N = np.full(len(D), .80, np.float32), D.copy()

    def add(C, S):
        for c, s in zip(C.astype(np.float32), S):
            m = D @ c
            q = s * s - (c @ c) + m * m
            hit = np.where((q > 0) & (m > 0))[0]
            t = m[hit] + np.sqrt(q[hit])
            up = t > H[hit]
            i = hit[up]
            H[i] = t[up]
            N[i] = (D[i] * t[up, None] - c) / s

    def height(P):
        return np.array([H[np.argmax(D @ p)] for p in P.astype(np.float32)])
    P = spread(30)
    add(P * rng.uniform(.62, .72, (30, 1)), rng.uniform(.30, .46, 30))
    P = spread(170)
    add(P * (height(P) * .93)[:, None], rng.uniform(.095, .185, 170))
    P = spread(700)
    add(P * (height(P) * .975)[:, None], rng.uniform(.035, .075, 700))
    n0 = n - 2 * pad
    a = np.concatenate([N * .5 + .5, ((H - .80) / .50)[:, None]], 1).reshape(n0, n0, 4)
    # the border repeats what lies across the fold, so the filter of the texture finds no seam
    g = np.arange(n) - pad
    y, x = np.meshgrid(g, g, indexing="ij")
    ox, oy = (x < 0) | (x >= n0), (y < 0) | (y >= n0)
    x2 = np.where(x < 0, -1 - x, np.where(x >= n0, 2 * n0 - 1 - x, x))
    y2 = np.where(y < 0, -1 - y, np.where(y >= n0, 2 * n0 - 1 - y, y))
    x3, y3 = np.where(oy, n0 - 1 - x2, x2), np.where(ox, n0 - 1 - y2, y2)
    a = a[np.clip(y3, 0, n0 - 1), np.clip(x3, 0, n0 - 1)] * 255
    save("simum_bolha.png", a[..., [2, 1, 0, 3]])


def storm(im):
    # 1. the sky of the lithograph over the horizon, without the sun and the riders, seamless from side to side
    a = im[250:1250, 42:1800].copy()
    a = seamless(a, 560)
    a = cv2.resize(a, None, fx=.72, fy=.72, interpolation=cv2.INTER_AREA)
    save("simum_ceu.png", grade(a, 1.42, .16, .66))
    # 2. the grain of the lithographer's crayon
    g = im[1090:1390, 300:640].copy()
    g -= cv2.GaussianBlur(g, (0, 0), 14)
    g = seamless(g, 40)
    g = seamless(np.rot90(g).copy(), 40)
    g = g[:256, :256] if min(g.shape[:2]) >= 256 else cv2.resize(g, (256, 256))
    save("simum_grao.png", 128 + g * 2.6)
    # 3. a ball of dust
    billow()


def skyline():
    """the line of the mountains and of the pyramids in the painted Nile of the game: y / height for each column. The storm rises behind them."""
    a = cv2.imdecode(np.fromfile(OUT.parents[2] / "assets/ui/nilo/bg_game.webp", np.uint8), cv2.IMREAD_COLOR).astype(np.float32)
    h, w = a.shape[:2]
    k = w / 720
    pyr = np.full(w, 1.0)
    for ax, ay, l, r, b in ((362, 302, 282, 447, 378), (248, 340, 204, 286, 379), (484, 353, 453, 522, 380)):
        x = (np.arange(w) + .5) / k
        y = np.where(x < ax, b + (ay - b) * (x - l) / (ax - l), b + (ay - b) * (r - x) / (r - ax))
        pyr = np.minimum(pyr, np.where((x > l) & (x < r), y * k / h, 1.0))
    hills = np.zeros(w)
    lab = cv2.cvtColor(a.astype(np.uint8), cv2.COLOR_BGR2LAB).astype(np.float32)
    for x in range(w):                  # going up from the foot of the hills, the first long stretch of the yellow of the sky
        c = lab[int(270 * k):int(372 * k), x]
        sky = (c[:, 2] > 158) & (c[:, 0] > 178)
        run = 0
        y = 0
        for j in range(len(sky) - 1, -1, -1):
            run = run + 1 if sky[j] else 0
            if run >= int(7 * k):
                y = j + run
                break
        hills[x] = (270 * k + y) / h
    x, ok = np.arange(w), (hills * h / k > 284) & (hills * h / k < 342)            # a few columns see the lit side of a pyramid as sky
    hills = median_filter(np.interp(x, x[ok], hills[ok]), 9)
    l, r = int(78 * k), int(640 * k)          # the painted columns at the sides stay behind the pillars
    hills[:l], hills[r:] = hills[l], hills[r]
    np.stack([hills, pyr], 1).astype("<f4").tofile(OUT / "nilo_linha.bin")
    v = a.copy()
    for x in range(w):
        v[int(hills[x] * h), x] = (255, 255, 0)
        if pyr[x] < 1:
            v[int(pyr[x] * h), x] = (0, 255, 0)
    return v


WORK = {"olhos": lambda: eyes(load("khnumnakht.jpg")), "apep": lambda: (lambda im: (apep_body(im), apep_head(im)))(load("inherkhau.jpg")),
        "simum": lambda: (storm(load("simoon.jpg")), skyline())}
if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for w in sys.argv[2:] or WORK:
        WORK[w]()
