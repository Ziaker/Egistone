"""Prepares the real photographs for the transitions: prints cropped out of their mounts, monuments and pieces cut out by
hand-traced outline (scenes) or GrabCut (studio photos). Only crop, cut-out, levels and resize: nothing is painted or invented."""
import cv2, numpy as np, os, sys
SW = sys.argv[1] + '/'      # folder with met/raw (the originals, named by their file here); the results go to eg/trans/photos in it
R = SW + 'met/raw/'
OUT = SW + 'eg/trans/photos/'
os.makedirs(OUT, exist_ok=True)


def levels(im, lo=1.0, hi=99.2, gamma=1.0, mask=None):
    """Black and white points on the lightness only: the tone of the old print stays as it is."""
    lab = cv2.cvtColor(im, cv2.COLOR_BGR2LAB).astype(np.float32)
    L = lab[..., 0]
    v = L[mask > 0] if mask is not None else L
    a, b = np.percentile(v, [lo, hi])
    lab[..., 0] = np.clip((L - a) / max(b - a, 1), 0, 1) ** gamma * 250 + 4
    return cv2.cvtColor(np.clip(lab, 0, 255).astype(np.uint8), cv2.COLOR_LAB2BGR)


def from_orbit(im, ys, xs):
    """Photo from orbit: the blue haze of the air is subtracted channel by channel (dark-object subtraction), the light is
    evened over the crop and the contrast stretched. The hues are the ones of the photograph."""
    x = im[ys, xs].astype(np.float32) / 255
    x = np.where(x <= 0.04045, x / 12.92, ((x + 0.055) / 1.055) ** 2.4)
    d = np.maximum(x - np.percentile(x.reshape(-1, 3)[::17], 0.05, axis=0) * 0.9, 0)
    lum = np.array([0.0722, 0.7152, 0.2126], np.float32)
    slow = cv2.GaussianBlur(d @ lum, (0, 0), 260)
    d = d / (slow[..., None] / slow.mean())
    Y = d @ lum
    a, b = np.percentile(Y, [0.4, 99.7])
    y = np.clip((Y - a) / (b - a), 0, 1) ** 1.4 * 0.90 + 0.010
    o = np.clip(d * (y / np.maximum(Y, 1e-5))[..., None], 0, 1)
    return (np.where(o <= 0.0031308, o * 12.92, 1.055 * o ** (1 / 2.4) - 0.055) * 255).astype(np.uint8)


def colour_cut(i, rect, test, scale=0.5, close=9, fill=0, soft=2.0):
    """Cut-out by colour: `test` says which pixels are the piece; small holes (wells, pegs) are filled."""
    im = cv2.imread(R + i + '.png')
    sm = cv2.GaussianBlur(cv2.resize(im, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA), (0, 0), 0.8)
    h, w = sm.shape[:2]
    m = test(cv2.cvtColor(sm, cv2.COLOR_BGR2LAB).astype(int), cv2.cvtColor(sm, cv2.COLOR_BGR2HSV).astype(int)).astype(np.uint8) * 255
    box = np.zeros_like(m); box[int(rect[1] * h):int(rect[3] * h), int(rect[0] * w):int(rect[2] * w)] = 255
    m = cv2.morphologyEx(m & box, cv2.MORPH_CLOSE, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (close, close)))
    n, l, s, _ = cv2.connectedComponentsWithStats(m)
    m = np.isin(l, [k for k in range(1, n) if s[k, 4] > s[1:, 4].max() * 0.03]).astype(np.uint8) * 255
    if fill:
        n, l, s, _ = cv2.connectedComponentsWithStats(255 - m)
        for k in range(1, n):
            if s[k, 4] < fill * h * w:
                m[l == k] = 255
    m = cv2.erode(m, np.ones((3, 3), np.uint8))
    m = cv2.GaussianBlur(cv2.resize(m, (im.shape[1], im.shape[0]), interpolation=cv2.INTER_CUBIC), (0, 0), soft)
    return im, np.clip((m.astype(np.float32) - 90) * 255 / 80, 0, 255).astype(np.uint8)


def save(name, im, alpha=None, w=None, h=None, trim=True):
    if alpha is None:
        alpha = np.full(im.shape[:2], 255, np.uint8)
    if trim:
        ys, xs = np.where(alpha > 8)
        y0, y1, x0, x1 = ys.min(), ys.max() + 1, xs.min(), xs.max() + 1
        im, alpha = im[y0:y1, x0:x1], alpha[y0:y1, x0:x1]
    s = min((w or 9999) / im.shape[1], (h or 9999) / im.shape[0], 1.0)
    # premultiplied resize, so the old background never bleeds into the edge
    a = alpha.astype(np.float32)[..., None] / 255.0
    p = im.astype(np.float32) * a
    sz = (max(1, round(im.shape[1] * s)), max(1, round(im.shape[0] * s)))
    p = cv2.resize(p, sz, interpolation=cv2.INTER_AREA)
    a = cv2.resize(a, sz, interpolation=cv2.INTER_AREA)
    if a.ndim == 2:
        a = a[..., None]
    c = np.where(a > 0.003, p / np.maximum(a, 0.003), cv2.blur(im, (9, 9)).mean())
    # colour of the transparent pixels = nearest solid colour, for clean mipmaps
    solid = (a[..., 0] > 0.6).astype(np.uint8)
    c = cv2.inpaint(np.clip(c, 0, 255).astype(np.uint8), 1 - cv2.erode(solid, np.ones((3, 3), np.uint8)), 3, cv2.INPAINT_TELEA) if (solid == 0).any() else np.clip(c, 0, 255).astype(np.uint8)
    out = np.dstack([c, np.clip(a[..., 0] * 255, 0, 255).astype(np.uint8)])
    cv2.imwrite(OUT + name + '.png', out)
    print(name, out.shape, os.path.getsize(OUT + name + '.png') // 1024, 'KB')


def poly_mask(shape, polys, scale=1.0, feather=2.0):
    m = np.zeros(shape, np.uint8)
    for p in polys:
        cv2.fillPoly(m, [np.round(np.array(p, np.float32) * scale).astype(np.int32)], 255, cv2.LINE_AA)
    return cv2.GaussianBlur(m, (0, 0), feather)


def refine(im, m, band):
    """GrabCut only inside a band round a traced outline."""
    k = cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (band * 2 + 1, band * 2 + 1))
    hard = (m > 127).astype(np.uint8)
    g = np.where(cv2.erode(hard, k) > 0, cv2.GC_FGD, np.where(cv2.dilate(hard, k) > 0, np.where(hard > 0, cv2.GC_PR_FGD, cv2.GC_PR_BGD), cv2.GC_BGD)).astype(np.uint8)
    cv2.grabCut(im, g, None, np.zeros((1, 65)), np.zeros((1, 65)), 4, cv2.GC_INIT_WITH_MASK)
    return np.where((g == 1) | (g == 3), 255, 0).astype(np.uint8)


def studio(i, rect, scale=0.4, close=5, extra=None):
    """Cut-out of a studio photo: rect = where the piece is, in fractions."""
    im = cv2.imread(R + i + '.png')
    sm = cv2.resize(im, None, fx=scale, fy=scale, interpolation=cv2.INTER_AREA)
    h, w = sm.shape[:2]
    r = (int(rect[0] * w), int(rect[1] * h), int((rect[2] - rect[0]) * w), int((rect[3] - rect[1]) * h))
    g = np.zeros((h, w), np.uint8)
    if extra is not None:
        g[:] = cv2.GC_BGD
        x, y, ww, hh = r
        g[y:y + hh, x:x + ww] = cv2.GC_PR_BGD
        e = extra(sm)
        box = np.zeros_like(e); box[y:y + hh, x:x + ww] = 1
        g[(e == 1) & (box == 1)] = cv2.GC_PR_FGD
        g[(e == 2) & (box == 1)] = cv2.GC_FGD
        cv2.grabCut(sm, g, None, np.zeros((1, 65)), np.zeros((1, 65)), 8, cv2.GC_INIT_WITH_MASK)
    else:
        cv2.grabCut(sm, g, r, np.zeros((1, 65)), np.zeros((1, 65)), 8, cv2.GC_INIT_WITH_RECT)
    m = np.where((g == 1) | (g == 3), 255, 0).astype(np.uint8)
    m = cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((3, 3), np.uint8))
    n, l, s, _ = cv2.connectedComponentsWithStats(m)
    big = s[1:, 4].max()
    keep = np.zeros_like(m)
    for k in range(1, n):
        if s[k, 4] > big * 0.02:
            keep[l == k] = 255
    keep = cv2.morphologyEx(keep, cv2.MORPH_CLOSE, np.ones((close, close), np.uint8))
    m = cv2.resize(keep, (im.shape[1], im.shape[0]), interpolation=cv2.INTER_CUBIC)
    m = cv2.GaussianBlur(m, (0, 0), 2.4)
    return im, np.clip((m.astype(np.float32) - 110) * 255 / 60, 0, 255).astype(np.uint8)


def main():
    # A - Canto da areia
    c = cv2.imread(SW + 'met/crop_287139.png')                       # Colossus of Memnon, Du Camp 1849-50
    h, w = c.shape[:2]
    save('memnon', levels(c[int(h * .115):int(h * .80), int(w * .165):int(w * .84)], 0.6, 99.6, 0.95), w=760, h=860, trim=False)
    save('dunas', from_orbit(cv2.imread(R + 'nasa.jpg'), slice(300, 2700), slice(1150, 3250)), w=760, h=860, trim=False)   # Great Sand Sea from the ISS, 2012
    c = cv2.imread(R + '543867.png')                                 # its own black background is the ground
    h, w = c.shape[:2]
    save('caes_chacais', levels(c[int(h * .215):int(h * .735), int(w * .13):int(w * .89)], 0.5, 99.9, 1.0), w=760, h=860, trim=False)
    # B - Travessia
    c = cv2.imread(SW + 'met/crop_287084.png')[:, 500:1384]          # Sphinx, Du Camp, December 1849
    P = [(365, 38), (395, 28), (430, 22), (470, 27), (520, 45), (535, 62), (560, 75), (577, 95), (592, 130), (607, 165), (625, 195), (641, 215), (627, 233), (602, 238), (582, 232),
         (573, 262), (570, 290), (585, 320), (610, 345), (626, 362), (628, 400), (622, 440), (616, 480), (606, 520), (600, 546), (590, 640), (560, 690), (300, 690), (235, 640), (196, 560), (188, 512), (204, 480),
         (215, 440), (222, 400), (240, 360), (270, 335), (312, 300), (310, 257), (275, 252), (255, 235), (250, 215), (258, 190), (268, 170), (285, 140), (305, 110), (315, 90), (330, 75), (345, 55)]
    m = poly_mask(c.shape[:2], [P], 1.0, 0.8)
    top = refine(c, m, 7); top[260:] = 0
    mm = np.maximum(cv2.GaussianBlur(top, (0, 0), 0.9), np.where(np.arange(c.shape[0])[:, None] >= 250, m, 0).astype(np.uint8))
    save('esfinge', levels(c, 0.4, 99.5, 0.95, mm), mm, w=760, h=860)
    c = cv2.imread(SW + 'met/crop_283143.png')                       # Abu Simbel, Du Camp 1850
    MAN = [(637, 431), (626, 434), (620, 440), (621, 450), (624, 462), (622, 478), (625, 484), (613, 485), (605, 492), (599, 505), (591, 517), (585, 527), (581, 536), (577, 544), (580, 552), (588, 559), (586, 568), (585, 574), (588, 581), (591, 586), (592, 596), (594, 604),
           (585, 604), (580, 609), (580, 617), (587, 622), (591, 630), (588, 636), (589, 646), (610, 646), (611, 624), (607, 617), (611, 606), (614, 596), (614, 585), (620, 582), (640, 580), (662, 580), (669, 583), (672, 591), (675, 600), (679, 611), (679, 621), (676, 628), (677, 646),
           (706, 648), (704, 640), (699, 628), (701, 622), (708, 616), (709, 608), (703, 605), (697, 603), (696, 598), (701, 590), (701, 578), (699, 566), (694, 560), (700, 549), (705, 542), (703, 537), (698, 528), (690, 518), (683, 505), (676, 492), (667, 486), (660, 481), (659, 474), (657, 462), (655, 445), (654, 437), (648, 432)]
    HEAD = [(472, 660), (580, 636), (700, 640), (800, 656), (872, 692), (924, 700), (942, 728), (942, 800), (946, 960), (952, 1010), (974, 1040), (984, 1070), (992, 1096), (1002, 1130), (1016, 1150), (1034, 1190), (1046, 1220), (1050, 1250), (1064, 1284), (1084, 1296)]
    LEFT = [(200, 1700), (216, 1640), (196, 1590), (176, 1540), (190, 1490), (240, 1410), (290, 1360), (256, 1290), (280, 1200), (330, 1165), (354, 1056), (372, 1010), (384, 900), (400, 800), (428, 704)]
    # the sand of the photograph stays with the face it was dug from; its outer edge thins out, and the game turns it into dots
    SAND = [(1084, 1296), (1120, 1380), (1150, 1500), (1120, 1640), (1000, 1740), (820, 1790), (560, 1800), (330, 1780), (200, 1700)]
    m = np.maximum(poly_mask(c.shape[:2], [MAN], 1.0, 0.7), poly_mask(c.shape[:2], [HEAD + SAND[1:] + LEFT[1:]], 1.0, 1.6))
    line = [(1084, 1296), (1030, 1322), (985, 1335), (955, 1370), (900, 1396), (890, 1440), (850, 1500), (800, 1545), (735, 1595), (660, 1640), (600, 1665), (538, 1692), (500, 1668), (440, 1640), (330, 1612), (240, 1598), (196, 1590)]      # where stone ends and sand begins
    stone = poly_mask(c.shape[:2], [HEAD + line[1:] + LEFT[3:]], 1.0, 1.6)
    depth = cv2.distanceTransform((m > 127).astype(np.uint8), cv2.DIST_L2, 5)
    m = np.maximum(np.maximum(np.minimum(m, np.clip(depth / 150.0, 0, 1) ** 1.2 * 255).astype(np.uint8), stone), poly_mask(c.shape[:2], [MAN], 1.0, 0.7))
    save('ramses', levels(c, 0.4, 99.6, 0.95, stone), m, w=800, h=900)
    im, m = studio('544075', (0.09, 0.10, 0.92, 0.88), 0.4)
    FOOT = [(340, 1380), (338, 1583), (420, 1600), (600, 1634), (800, 1665), (1000, 1698), (1200, 1732), (1400, 1764), (1600, 1797), (1800, 1828), (2000, 1860), (2200, 1892), (2400, 1924), (2466, 1933), (2560, 1878), (2660, 1808), (2698, 1782), (2720, 1500), (2720, 100), (300, 100)]
    m = np.minimum(m, poly_mask(im.shape[:2], [FOOT], 1.0, 1.6))      # the studio floor under the plinth goes
    save('anubis', levels(im, 0.4, 99.7, 1.08, m), m, w=860, h=860)
    # C - Pente de tinta
    im, m = colour_cut('544227', (0.09, 0.28, 0.93, 0.76), lambda L, H: (H[..., 1] > 62) & (H[..., 0] > 70) & (H[..., 0] < 118), 0.5, 11, 0.01)
    m = np.maximum(m, poly_mask(im.shape[:2], [[(1690, 1150), (1722, 1142), (1752, 1137), (1770, 1140), (1776, 1158), (1773, 1182), (1785, 1200), (1800, 1222), (1700, 1240)]], 1.0, 2.0))      # the far ear, bare stone
    m = cv2.GaussianBlur(cv2.morphologyEx(refine(im, m, 18), cv2.MORPH_OPEN, np.ones((9, 9), np.uint8)), (0, 0), 2.2)
    save('hipopotamo', levels(im, 0.3, 99.8, 1.0, m), m, w=820, h=820)
    im = cv2.imread(R + '544518.png')
    m = refine(im, poly_mask(im.shape[:2], [[(537, 1492), (541, 1480), (560, 1466), (1000, 1203), (1600, 850), (2090, 562), (2108, 556), (2120, 562), (2422, 802), (2426, 812), (2420, 868), (2404, 884), (1600, 1392), (868, 1856), (850, 1858), (836, 1846), (548, 1566), (538, 1540)]], 1.0, 0.8), 9)
    m = cv2.GaussianBlur(cv2.morphologyEx(m, cv2.MORPH_OPEN, np.ones((9, 9), np.uint8)), (0, 0), 1.8)
    save('paleta', levels(im, 0.3, 99.8, 0.95, m), m, w=820, h=820)
    c = cv2.imread(R + '548344.png')                                 # square round the scale: it goes in a round window
    save('nauny', levels(c[606:2268, 586:2248], 0.4, 99.7, 1.0), w=900, h=900, trim=False)
    # D - Mil sois
    c = cv2.imread(SW + 'met/crop_287207.png')                       # square: both colossi and the falcon god of the sun over the door
    save('abu_fachada', levels(c[36:1036, 4:1004], 0.4, 99.6, 0.92), w=900, h=900, trim=False)
    c = cv2.imread(R + '544232.png')
    h, w = c.shape[:2]
    c = c[1600:2110, 1090:1908]                                      # from one turquoise bead to the other
    g = cv2.cvtColor(c, cv2.COLOR_BGR2HSV)
    fg = ((g[..., 1] > 66) | (g[..., 2] < 118)).astype(np.uint8) * 255
    fg = cv2.morphologyEx(fg, cv2.MORPH_CLOSE, np.ones((3, 3), np.uint8))
    yy, xx = np.mgrid[:c.shape[0], :c.shape[1]]
    for x, y, rx, ry in [(1119, 1646, 20, 26), (1874, 1645, 22, 25)]:
        end = xx + 1090 < x if x < 1500 else xx + 1090 > x                 # the string ends in a whole bead
        fg[end & (((xx + 1090 - x) / rx) ** 2 + ((yy + 1600 - y) / ry) ** 2 > 1) & (yy + 1600 < 1720)] = 0
    n_, l, s, _ = cv2.connectedComponentsWithStats(fg)
    keep = np.isin(l, [k for k in range(1, n_) if s[k, 4] > 260]).astype(np.uint8) * 255
    for drop in ([(1138, 1643), (1180, 1641), (1250, 1645), (1296, 1656), (1312, 1674), (1312, 1692), (1296, 1708), (1262, 1706), (1190, 1680), (1138, 1658)],
                 [(1854, 1642), (1800, 1642), (1740, 1647), (1698, 1658), (1682, 1674), (1682, 1692), (1696, 1708), (1732, 1706), (1800, 1682), (1854, 1658)]):
        cv2.fillPoly(keep, [np.array(drop, np.int32) - [1090, 1600]], 255)          # the white shine on the gold is part of it
    save('peitoral', levels(c, 0.3, 99.6, 1.0), cv2.GaussianBlur(keep, (0, 0), 0.9), w=860, h=860)
    im, m = colour_cut('547647', (0.05, 0.02, 0.95, 0.92), lambda L, H: (H[..., 1] > 58) & (L[..., 2] > 140), 0.5, 9, 0.0008)
    save('sandalias', levels(im, 0.3, 99.8, 1.0, m), m, w=820, h=820)


if __name__ == '__main__':
    main()
    T = []
    for n in ['memnon', 'dunas', 'caes_chacais', 'esfinge', 'ramses', 'anubis', 'hipopotamo', 'paleta', 'nauny', 'abu_fachada', 'peitoral', 'sandalias']:
        im = cv2.imread(OUT + n + '.png', cv2.IMREAD_UNCHANGED).astype(np.float32)
        a = im[..., 3:] / 255
        yy, xx = np.mgrid[:im.shape[0], :im.shape[1]]
        bg = np.where((((yy // 24) + (xx // 24)) % 2)[..., None] > 0, 150, 95).astype(np.float32)
        c = im[..., :3] * a + bg * (1 - a)
        s = min(480 / c.shape[1], 480 / c.shape[0]); c = cv2.resize(c, None, fx=s, fy=s, interpolation=cv2.INTER_AREA)
        p = np.full((490, 490, 3), 40, np.float32); p[:c.shape[0], :c.shape[1]] = c; T.append(p)
    cv2.imwrite(SW + 'met/cut.jpg', np.vstack([np.hstack(T[k:k + 4]) for k in range(0, 12, 4)]).astype(np.uint8), [1, 90])
