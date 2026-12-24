"""Paints the pillars from the Blender passes: mineral pigments, sun and shadow lines, worn edges, ink, and the carvings.
Writes one atlas per pair: <name>_albedo.png (RGB, A = gold), <name>_normal.png (world-space normal, Godot axes),
<name>_fx.png (R = living matter, G = marks beside the rail, B = trim of each opening).
  python paint.py nilometro naos canopos
"""
import sys
import tempfile
import unicodedata
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as ndi

HERE = Path(__file__).resolve().parent
WORK = Path(tempfile.gettempdir()) / 'egi-pilares'          # the raw passes (1.4 GB) stay out of the project
OUT = HERE.parents[3] / 'prototypes' / 'pilares-hud' / 'assets'
PX, U0, U1, Z0, Z1 = 300, -0.86, 0.84, -12.1, 1.5
CARDS = [-2.1, -4.2, -6.3, -8.4]
CX = {'L': -0.775, 'R': 6.775}
ATLAS = (512, 2048)
FONT = str(HERE / 'NotoEgy.ttf')
INK = np.array([43, 21, 38]) / 255.


def rgb(h):
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)]) / 255.


def sm(a, b, x):
    t = np.clip((x - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def mix(a, b, t):
    t = t[..., None] if getattr(t, 'ndim', 0) == 2 else t
    return a * (1 - t) + b * t


class Noise:
    def __init__(self, shape, seed):
        self.r = np.random.default_rng(seed)
        self.s = shape

    def __call__(self, su, sz=None):
        """Smooth noise 0..1 with features about su x sz texels."""
        sz = sz or su
        h, w = self.s
        gh, gw = int(h / sz) + 4, int(w / su) + 4
        g = self.r.random((gh, gw)).astype(np.float32)
        yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
        return np.clip(ndi.map_coordinates(g, [yy / sz + 1, xx / su + 1], order=3, mode='wrap'), 0, 1)


class View:
    def __init__(self, name, side, ids, first=0):
        L = lambda k: np.load(WORK / f'{name}_{side}_{k}.npy', mmap_mode='c')[first:]
        n, p, a, i = L('normal'), L('pos'), L('ao'), L('id')
        self.hit = n[..., 3] > .5
        self.n = n[..., :3]
        self.n /= np.maximum(np.linalg.norm(self.n, axis=2, keepdims=True), 1e-4)
        self.ao = np.where(self.hit, a[..., 0], 1).astype(np.float32)
        self.id = np.where(self.hit, np.round(i[..., 0]), 0).astype(int)
        self.h, self.w = self.id.shape
        self.side = side
        yy, xx = np.mgrid[0:self.h, 0:self.w].astype(np.float32)
        # every texel knows the place of the sculpt it shows
        self.z = np.where(self.hit, p[..., 2], Z1 - (yy + .5) / PX)
        self.u = np.where(self.hit, p[..., 0] - CX[side], (U0 if side == 'L' else -U1) + (xx + .5) / PX)
        self.d = np.where(self.hit, -p[..., 1], -1)                        # towards the camera
        # where that place falls on the flat drawing board
        self.at = [(Z1 - self.z) * PX - .5, (self.u - (U0 if side == 'L' else -U1)) * PX - .5]
        self.ids = ids
        self.noise = Noise(self.id.shape, sum(map(ord, name + side + 'front')))
        self.col = np.zeros((self.h, self.w, 3), np.float32) + .3
        self.gold = np.zeros((self.h, self.w), np.float32)
        self.fx = np.zeros((self.h, self.w, 3), np.float32)
        self.rel = np.zeros((self.h, self.w), np.float32)                  # carved / raised relief, in units
        self.ink = np.zeros((self.h, self.w), np.float32)

    def m(self, *names):
        return np.isin(self.id, [self.ids[n] for n in names if n in self.ids])

    # ---- drawing in pillar space
    def canvas(self):
        im = Image.new('L', (self.w, self.h), 0)
        return im, ImageDraw.Draw(im)

    def lay(self, a):
        """A flat drawing laid on the sculpt."""
        return ndi.map_coordinates(np.asarray(a, np.float32), self.at, order=1, mode='constant')

    def P(self, u, z):
        return ((u - (U0 if self.side == 'L' else -U1)) * PX, (Z1 - z) * PX)

    def poly(self, *shapes):
        im, d = self.canvas()
        for s in shapes:
            d.polygon([self.P(*q) for q in s], fill=255)
        return self.lay(im) / 255

    def lines(self, w, *paths):
        im, d = self.canvas()
        for s in paths:
            d.line([self.P(*q) for q in s], fill=255, width=max(1, round(w * PX)), joint='curve')
            for q in (s[0], s[-1]):
                x, y = self.P(*q)
                r = w * PX / 2
                d.ellipse([x - r, y - r, x + r, y + r], fill=255)
        return self.lay(im) / 255

    def sign(self, code, u, z, h, wmax=9, flip=False):
        """A hieroglyph centred on (u, z): (silhouette, drawing lines)."""
        ch = unicodedata.lookup('EGYPTIAN HIEROGLYPH ' + code)
        f = ImageFont.truetype(FONT, 600)
        x0, y0, x1, y1 = f.getbbox(ch)
        im = Image.new('L', (x1 - x0 + 40, y1 - y0 + 40), 0)
        ImageDraw.Draw(im).text((20 - x0, 20 - y0), ch, font=f, fill=255)
        k = min(h / (y1 - y0), wmax / (x1 - x0)) * PX
        im = im.resize((max(2, round(im.width * k)), max(2, round(im.height * k))), Image.LANCZOS)
        if flip:
            im = im.transpose(Image.FLIP_LEFT_RIGHT)
        ln = np.asarray(im, np.float32) / 255
        ln = np.clip(ndi.gaussian_filter(ln, .8) * 2.6, 0, 1)
        fill = ndi.binary_fill_holes(ndi.binary_closing(ln > .35, iterations=2)).astype(np.float32)
        A, B = np.zeros((self.h, self.w), np.float32), np.zeros((self.h, self.w), np.float32)
        cx, cy = self.P(u, z)
        X, Y = round(cx - im.width / 2), round(cy - im.height / 2)
        for dst, src in ((A, fill), (B, ln)):
            xa, ya = max(0, X), max(0, Y)
            xb, yb = min(self.w, X + im.width), min(self.h, Y + im.height)
            dst[ya:yb, xa:xb] = src[ya - Y:yb - Y, xa - X:xb - X]
        return self.lay(A), self.lay(B)

    # ---- pigments
    def base(self, name, a, b, scale=90, stretch=1.0, gold=0.0, grain=.05):
        """Two pigments pooling into each other, like a wash."""
        k = self.m(name)
        if not k.any():
            return k
        n = .6 * self.noise(scale, scale * stretch) + .4 * self.noise(scale * .3, scale * .3 * stretch)
        c = mix(rgb(a)[None, None], rgb(b)[None, None], sm(.3, .7, n))
        g = .5 * self.noise(3.2) + .5 * self.noise(9) - .5
        c = c * (1 + grain * 2 * g[..., None])
        self.col[k] = c[k]
        self.gold[k] = gold
        self.rel += np.where(k, g * grain * .010, 0)
        return k

    def paint(self, mask, color, a=1.0, wear=.35):
        """Old paint: thin in places, gone on the high grain."""
        w = 1 - wear * sm(.52, .78, .5 * self.noise(26) + .5 * self.noise(7))
        c = rgb(color) if isinstance(color, str) else color
        self.col = mix(self.col, c, mask * a * w)
        self.gold *= 1 - mask * a * w

    def gild(self, mask, tone='e3a441'):
        n = self.noise(40)
        c = mix(rgb(tone)[None, None], rgb('f6cf74')[None, None], sm(.35, .75, n))
        self.col = mix(self.col, c, mask)
        self.gold = np.maximum(self.gold * (1 - mask), mask)

    def carve(self, mask, depth=.016, soft=.012):
        """Sunk relief: vertical wall on the outline, softly rounded inside."""
        d = ndi.distance_transform_edt(mask > .5) / PX
        self.rel -= depth * np.minimum(d / soft, 1) * (mask > .5)

    def raise_(self, mask, height=.016, soft=.03):
        d = ndi.distance_transform_edt(mask > .5) / PX
        t = np.minimum(d / soft, 1)
        self.rel += height * np.sqrt(np.clip(1 - (1 - t) ** 2, 0, 1)) * (mask > .5)

    def inked(self, mask, a=1.0):
        self.ink = np.maximum(self.ink, mask * a)

    # ---- the finish shared by every material
    def finish(self, hatch=.5):
        n = self.n.copy()
        # relief into the normals
        rel = ndi.gaussian_filter(self.rel, .8)
        gz, gu = np.gradient(rel, 1 / PX)
        gz = -gz
        n[..., 0] -= np.clip(gu, -1.4, 1.4)
        n[..., 2] -= np.clip(gz, -1.4, 1.4)
        n /= np.maximum(np.linalg.norm(n, axis=2, keepdims=True), 1e-4)
        c = self.col
        # soft occlusion painted in plum, never black
        ao = ndi.gaussian_filter(self.ao, 1.2)
        pale = self.m('calcita', 'pedra_clara', 'regua', 'petala') * 1.0
        sh = np.clip((1 - ao) * 1.05, 0, 1) ** 1.35 * (1 - .38 * pale)
        c = c * mix(np.ones(3)[None, None], np.array([.40, .27, .42])[None, None], sh * .92)
        # painted light: the game's sun comes from the upper left
        sun = np.array([-.50, -.62, .58])
        lit = np.clip((n * sun).sum(2), 0, 1)
        c = c * (0.80 + .34 * lit[..., None])
        # convex edges are worn and catch the light, concave ones hold dirt
        nx = ndi.gaussian_filter(np.where(self.hit, n[..., 0], 0), 1.6)
        nz = ndi.gaussian_filter(np.where(self.hit, n[..., 2], 0), 1.6)
        same = ndi.uniform_filter(self.id.astype(np.float32), 5)
        inside = np.abs(same - self.id) < .02
        curv = (np.gradient(nx, axis=1) - np.gradient(nz, axis=0)) * PX * .012
        edge = np.clip(curv, 0, 1) * inside
        dirt = np.clip(-curv, 0, 1) * inside
        chip = sm(.30, .62, .55 * self.noise(16) + .45 * self.noise(5))
        c = mix(c, np.clip(c * 1.38 + .09, 0, 1), np.clip(edge * 1.1, 0, 1) * (.35 + .65 * chip))
        c = mix(c, c * np.array([.45, .33, .42]), np.clip(dirt * .9, 0, .85))
        # ink: silhouettes and breaks of depth, drawn by a hand that presses more on the shadow side
        d = np.where(self.hit, self.d, -2)
        big = ndi.maximum_filter(d, 5) - d
        brk = sm(.018, .05, big)
        idb = (ndi.maximum_filter(self.id, 3) != self.id).astype(np.float32)
        press = .55 + .75 * self.noise(60, 34)
        line = np.clip(np.maximum(brk, idb * .8), 0, 1)
        line = np.clip(ndi.gaussian_filter(line, 1.3) * 1.5, 0, 1) * np.clip(press, 0, 1)
        line = np.maximum(line, self.ink)
        # hatching in the shade, along the form
        shade = np.clip(sh * 1.5 + (.42 - lit) * 1.1, 0, 1)
        ph = (self.u * .8 + self.z + .012 * self.noise(46)) / .040
        stroke = np.abs((ph % 1) - .5) * 2
        breakup = self.noise(30, 12)
        ht = sm(.70, .92, stroke) * sm(.30, .62, shade) * sm(.28, .55, breakup) * (1 - .75 * pale)
        c = mix(c, c * np.array([.46, .33, .45]), ht * hatch * .55)
        c = mix(c, INK, np.clip(line, 0, 1) * .86)
        self.out = np.clip(c, 0, 1)
        self.nout = n


# ------------------------------------------------------------------------------------------------ shared pieces
def tiles(v, k, rows=.155, tw=.080):
    """Djoser's blue-green tiles: small pillows tied in rows by cream cords."""
    fz, fu = (v.z / rows) % 1, (v.u / tw) % 1
    ir, iu = np.floor(v.z / rows).astype(int), np.floor(v.u / tw).astype(int)
    r = np.random.default_rng(5).random((512, 64))
    t = r[ir % 512, iu % 64]
    a = np.array([rgb(h) for h in ('2f9c98', '1f7f95', '45b3a0', '2a8aa8', '3b9f86', '1b6c86')])[(t * 5.99).astype(int)]
    cord = sm(.10, .06, np.minimum(fz, 1 - fz))
    gap = sm(.13, .05, np.minimum(fu, 1 - fu))
    c = mix(a, rgb('123c4a'), gap)
    c = mix(c, rgb('e4d6ac'), cord)
    c = c * (.92 + .16 * v.noise(12))[..., None]
    v.col[k] = c[k]
    v.gold[k] = 0
    v.rel += np.where(k, .012 * np.sqrt(np.clip(1 - (2 * fu - 1) ** 2, 0, 1)) * (1 - cord) + .010 * cord, 0)


def stars(v, k, n, seed, r=.030, color='f0bf5c'):
    g = np.random.default_rng(seed)
    zz, uu = v.z[k], v.u[k]
    if not len(zz):
        return
    pts = []
    for _ in range(4000):
        p = (g.uniform(uu.min(), uu.max()), g.uniform(zz.min(), zz.max()))
        if all((p[0] - q[0]) ** 2 + (p[1] - q[1]) ** 2 > (r * 4.4) ** 2 for q in pts):
            pts.append(p)
        if len(pts) >= n:
            break
    sh = []
    for u, z in pts:
        a0 = g.uniform(0, 1)
        s = r * g.uniform(.75, 1.2)
        sh.append([(u + s * (1 if i % 2 == 0 else .38) * np.sin(a0 + i * np.pi / 5), z + s * (1 if i % 2 == 0 else .38) * np.cos(a0 + i * np.pi / 5)) for i in range(10)])
    m = v.poly(*sh) * k
    v.gild(m, color)


# ------------------------------------------------------------------------------------------------ 01
def nilometro(v):
    v.base('greywacke', '5b7167', '3f5a57', 120, .7, grain=.05)
    v.base('pedra_clara', 'dfcfa8', 'd8c59a', 150, .6, grain=.03)
    v.base('fundo', '173039', '1e3d44', 70)
    v.base('ra', '55b184', '2f8f74', 60, grain=.05)
    v.base('olho', '1b1420', '241a28', 30)
    v.base('regua', 'ece2c2', 'decb9d', 90, grain=.025)
    k = v.base('agua', '4fd0c9', '2ba3b4', 36, .6, grain=.02)
    v.fx[..., 0] = np.where(k, 1, 0)
    k = v.m('faianca')
    tiles(v, k & (v.z < .18))
    # specks of the greywacke
    g = v.m('greywacke')
    v.paint((v.noise(6) > .86) * g, '8fa594', .30, .1)
    v.paint((v.noise(8) > .86) * g, '2c4344', .35, .1)
    # the papyrus umbel: sepals at the foot, rays up to the rim, water running between them
    cap = v.m('faianca') & (v.z > .18)
    R = np.interp(v.z, [.20, .30, .44, .60, .77, .90, .97], [.60, .57, .585, .64, .73, .83, .875])
    q = np.arcsin(np.clip(v.u / R, -.999, .999)) / (np.pi / 2)
    t = np.clip((v.z - .22) / .75, 0, 1)
    c = mix(rgb('2f9a86')[None, None], rgb('1d6f7f')[None, None], sm(.2, .9, t + .2 * (v.noise(30) - .5)))
    f = (q * 8) % 1
    ray = sm(.10, .03, np.minimum(f, 1 - f))
    c = mix(c, rgb('0f4653'), ray)
    f2 = ((q * 4 + .5) % 1 - .5) * 2
    sep = (np.abs(f2) < .86 * (1 - np.clip(t / .62, 0, 1) ** 1.5)) & (t < .62)
    edge = (np.abs(f2) > .86 * (1 - np.clip(t / .62, 0, 1) ** 1.5) - .16) & sep
    c = mix(c, rgb('e2d3a4'), sep * 1.0)
    c = mix(c, rgb('b5482e'), (sep & ~edge & (np.abs(f2) < .50 * (1 - np.clip(t / .5, 0, 1) ** 1.5))) * 1.0)
    f3 = ((q * 4) % 1 - .5) * 2
    run = sm(.20, .10, np.abs(f3)) * sm(0, .1, t)
    c = mix(c, rgb('58d3cc'), run)
    v.col[cap] = c[cap]
    v.fx[..., 0] = np.maximum(v.fx[..., 0], np.where(cap, run, 0))
    v.rel += np.where(cap, .012 * sep - .008 * ray, 0)
    lim = v.m('pedra_clara')
    # trims light up with the charge
    v.fx[..., 2] = np.where(lim & (v.z < -1.2) & (v.d > .40), 1, 0)
    # the lion heads: dark eyes, an open mouth, and the water that leaves it
    for zc in ([c + .94 for c in CARDS] if v.side == 'L' else [-9.13]):
        near = lim & (np.hypot(v.u, v.z - zc) < .26)
        v.fx[..., 2] *= 1 - near
        v.paint(near * sm(.150, .185, np.hypot(v.u, v.z - zc - .01)), 'b98a55', .75, .1)
        for s in (-1, 1):
            v.inked(v.poly([(s * .032, zc + .040), (s * .070, zc + .068), (s * .112, zc + .056), (s * .072, zc + .034)]) * lim, 1)
        v.inked(v.poly([(-.030, zc - .002), (.030, zc - .002), (.010, zc - .030), (-.010, zc - .030)]) * lim, .9)
        m = v.poly([(.060 * np.cos(q), zc - .088 + .026 * np.sin(q)) for q in np.linspace(0, 2 * np.pi, 20)]) * lim
        v.inked(m, 1)
        a = v.poly([(-.028, zc - .092), (.028, zc - .092), (.036, zc - .25), (-.036, zc - .25)]) * (near | v.m('greywacke'))
        v.paint(a, '4fd0c9', 1, 0)
        v.ink *= 1 - a
        v.fx[..., 0] = np.maximum(v.fx[..., 0], a)
    if v.side == 'L':
        st = lim & (v.d < .345)
        fill, ln = v.sign('C005', .0, -.455, .76)
        fill, ln = fill * st, ln * st
        v.carve(fill, .018)
        v.paint(fill, 'b4512f', 1, 0)
        v.paint(fill * (v.z > -.36), '2f7f86', 1, 0)
        v.inked(np.clip(ndi.gaussian_filter(ln, 1.2) * 1.8, 0, 1), 1)
        # tool marks round the edge of the stela
    else:
        # the ruler: a royal cubit of seven palms, numbered from the ground up
        r = v.m('regua')
        cubit, palm = .525, .075
        base = -7.0
        ticks, big = [], []
        for i in range(1, 70):
            z = base + i * palm
            if z > -2.60:
                break
            for s in (-1, 1):
                full = i % 7 == 0
                u0 = s * .385
                (big if full else ticks).append([(u0, z), (u0 + s * (.30 if full else .115), z)])
        a = v.lines(.012, *ticks) * r
        b = v.lines(.026, *big) * r
        v.carve(np.maximum(a, b), .012, .006)
        v.paint(np.maximum(a, b), '1f5a66', 1, .1)
        v.fx[..., 1] = np.maximum(a, b)
        nums = []
        for k2 in range(8):
            zc = base + (k2 + .5) * cubit
            n = k2 + 1
            rows = [3] * (n // 3) + ([n % 3] if n % 3 else [])
            for j, c2 in enumerate(rows):
                for q2 in range(c2):
                    u = .605 + (q2 - (c2 - 1) / 2) * .055
                    z = zc + ((len(rows) - 1) / 2 - j) * .105
                    for s in (-1, 1):
                        nums.append([(s * u, z - .036), (s * u, z + .036)])
        a = v.lines(.022, *nums) * r
        v.carve(a, .012, .006)
        v.paint(a, 'b0472b', 1, .1)
        v.fx[..., 1] = np.maximum(v.fx[..., 1], a * .8)
        # a plain border keeps the blank stela looking deliberate
        st = lim & (v.d < .345) & (v.z > -2.6)
        dist = ndi.distance_transform_edt(st) / PX
        bd = ((dist > .035) & (dist < .050)).astype(np.float32)
        v.carve(bd, .008, .005)
        v.paint(bd, '2f7f86', .8)
        # tool marks near the border, a calm centre for the words
        rim = st * sm(.17, .06, dist)
        v.carve(((np.abs((((v.u + v.z) / .034) % 1) - .5) < .16) & (v.noise(22, 10) > .50)) * rim, .004, .004)
    from figure_paint import pigments
    pigments(v,'nilometro')


# ------------------------------------------------------------------------------------------------ 02
def feathers(v, k, z0, z1, w=.082):
    """The painted leaves of a cavetto."""
    f = (v.u / w) % 1
    i = np.floor(v.u / w).astype(int) % 4
    c = np.array([rgb(h) for h in ('b93a26', 'eed9a6', '2a5596', '2f9a86')])[i]
    t = np.clip((v.z - z0) / (z1 - z0), 0, 1)
    c = mix(c, rgb('2a1526'), sm(.13, .05, np.minimum(f, 1 - f)))
    tip = np.abs(f - .5) * 2 > np.sqrt(np.clip(1 - np.clip((t - .72) / .28, 0, 1) ** 2, 0, 1))
    c = mix(c, rgb('e3a441'), tip * 1.0)
    v.col[k] = (c * (.92 + .16 * v.noise(14))[..., None])[k]
    v.gold[k] = (tip * 1.0)[k]
    v.rel += np.where(k, .008 * np.sqrt(np.clip(1 - (2 * f - 1) ** 2, 0, 1)), 0)


def naos(v):
    v.base('ebano', '3b2430', '28161f', 22, 12, grain=.02)
    v.base('ouro', 'e2a244', 'ecb655', 130, .8, gold=1, grain=.025)
    v.base('lapis', '2b4d9a', '233c80', 40)
    v.base('cornalina', 'c8412a', '9c2a22', 30)
    v.base('faianca', '2489a0', '1c6f93', 40)
    v.base('fundo', '191327', '221a33', 60)
    k = v.m('plumas')
    feathers(v, k & (v.z > .1), .24, .70)
    for z in [c + .625 for c in CARDS] + [-9.215]:
        kk = k & (v.z > z) & (v.z < z + .30)
        if (v.side == 'L') == (z != -9.215):
            feathers(v, kk, z + .075, z + .235)
    au = v.m('ouro')
    v.fx[..., 0] = np.where(au, 1, 0)
    v.fx[..., 2] = np.where(au & (v.z < -1.2), 1, 0)
    dents = v.noise(11) + .6 * v.noise(24)
    v.rel += np.where(au, .0012 * dents, 0)
    # chevrons on the torus rolls and jambs
    # the gold leaf over the slot
    st = au & (v.d < .355) & (v.d > .32)
    dist = ndi.distance_transform_edt(st) / PX
    bd = ((dist > .030) & (dist < .042)).astype(np.float32)
    v.carve(bd, .006, .004)
    v.inked(bd, .35)
    joint = np.minimum(np.abs((((v.u + .18) / .36) % 1) - .5), np.abs((((v.z + .07) / .36) % 1) - .5)) * .36
    v.col = mix(v.col, v.col * 1.13, st * sm(.012, .004, joint) * .8)
    if v.side == 'L':
        # Anubis on his shrine, as on the lid from the treasury: long snout, tall ears, the tail hanging down the side
        body = [(-.56, .47), (-.42, .545), (-.37, .60), (-.375, .87), (-.29, .62), (-.245, .86), (-.205, .565), (-.17, .45), (-.09, .335), (.12, .285), (.32, .315), (.43, .22),
                (.475, .08), (.505, -.12), (.485, -.40), (.43, -.41), (.42, -.12), (.385, .0), (-.60, .0), (-.63, .035), (-.60, .075), (-.33, .085), (-.305, .20), (-.32, .33), (-.40, .385), (-.555, .415)]
        T = lambda pts: [(.03 + .80 * x, -.545 + .80 * y) for x, y in pts]
        a = v.poly(T(body)) * st
        a = np.clip((ndi.gaussian_filter(a, 2.2) - .5) * 3 + .5, 0, 1)
        shrine = v.poly(T([(-.60, 0), (.42, 0), (.40, -.075), (-.58, -.075)]), T([(-.54, -.075), (.36, -.075), (.385, -.42), (-.565, -.42)])) * st
        v.raise_(np.maximum(a, shrine), .026, .04)
        for w in (T([(-.60, 0), (.42, 0), (.40, -.075), (-.58, -.075), (-.60, 0)]), T([(-.54, -.075), (-.565, -.42), (.385, -.42), (.36, -.075)]), T([(-.18, -.42), (-.18, -.20), (0, -.20), (0, -.42)])):
            v.inked(v.lines(.014, w) * st, .85)
        v.paint(a, '1f1220', 1, 0)
        v.gild(v.lines(.030, T([(-.315, .335), (-.17, .40)])) * a)
        v.gild(v.lines(.016, T([(-.37, .80), (-.335, .62)]), T([(-.245, .79), (-.245, .62)]), T([(-.44, .49), (-.40, .50)])) * a)
    else:
        # punched beads all round the blank leaf
        pts = []
        w, z0, z1, g = .535, -2.285, -.035, .066
        nu, nz = round(2 * w / g), round((z1 - z0) / g)
        for i in range(nu + 1):
            pts += [(-w + 2 * w * i / nu, z0), (-w + 2 * w * i / nu, z1)]
        for i in range(1, nz):
            pts += [(-w, z0 + (z1 - z0) * i / nz), (w, z0 + (z1 - z0) * i / nz)]
        a = v.lines(.030, *[[p, (p[0] + .001, p[1])] for p in pts]) * st
        v.raise_(a, .014, .015)
        v.inked(np.clip(v.lines(.040, *[[p, (p[0] + .001, p[1])] for p in pts]) * st - a, 0, 1), .45)
        # openwork of the great shrine: stability and life-blood, in turn
        k = v.m('faianca') & (v.z < -2.6)
        v.paint((v.noise(9) > .7) * k, '58b8bd', .35, .1)
        n = 7
        step = (6.92 - 2.56) / n
        for i in range(n):
            for s in (-1, 1):
                code = 'R011' if (i + (s > 0)) % 2 else 'V039'
                a, b = v.sign(code, s * .535, -2.56 - (i + .5) * step, step * .84, .262)
                a, b = a * k, b * k
                v.raise_(a, .018, .022)
                v.gild(a)
                v.inked(b, .85)
                v.fx[..., 1] = np.maximum(v.fx[..., 1], a * (1 - b))
    # the vault over every card opens like the wings of the sun
    for z in [c + .80 for c in CARDS] if v.side == 'L' else []:
        k = v.m('lapis') & (np.abs(v.z - z - .17) < .13) & (v.d > .4)
        fan = [[(.13 * np.cos(q), z + .10), (.62 * np.cos(q), z + .10 + .18 * np.sin(q) ** .7)] for q in np.linspace(.20, np.pi - .20, 11)]
        a = v.lines(.018, *fan) * k
        v.carve(a, .008, .005)
        v.gild(a)
        v.gild(v.lines(.016, [(.585 * np.cos(q), z + .10 + .125 * np.sin(q) ** .8) for q in np.linspace(0, np.pi, 40)]) * k)
    # palace facade behind Anubis
    # a plain red wall behind him, so the black figure stands out
    k = v.base('fachada', 'a8442c', '8f3626', 130, 1, grain=.02)
    f = np.abs((((v.u + .64) / .32) % 1) - .5) * .32
    line = sm(.016, .008, .16 - f)
    v.paint(line * k, 'e2a244', .8, .1)
    v.gold = np.maximum(v.gold, line * k * .7)
    top = k & (v.z > -9.62)
    v.paint(top * 1.0, '27457f', .9, .05)
    # the jackal: a soft cold light on the black resin, gold nails
    k = v.m('ebano') & (v.d > .43) & (v.z < -9.4) & (v.z > -11.08)
    v.paint(k * sm(.45, .95, v.n[..., 2] * .6 - v.n[..., 0] * .5), '8574a8', .55, .05)
    cl = v.lines(.022, *[[(s * (.205 + o), -11.10), (s * (.205 + o), -11.055)] for s in (-1, 1) for o in (-.055, 0, .055)])
    v.gild(cl * k * (v.d > .95))
    # hoods of the cobras
    for u in (-.53, 0, .53):
        z = .785
        f = au & (v.d > .60) & (np.abs(v.u - u) < .22)
        for s in (-1, 1):
            m = v.poly([(u + s * (.108 + .058 * np.cos(q)), z + .205 + .088 * np.sin(q)) for q in np.linspace(0, 2 * np.pi, 24)]) * f
            v.paint(m, '27508f', .95, 0)
        v.inked(v.lines(.022, [(u - .034, z + .372), (u - .033, z + .372)], [(u + .034, z + .372), (u + .033, z + .372)]) * au, 1)


# ------------------------------------------------------------------------------------------------ 03
def canopos(v):
    k = v.base('calcita', 'f3e6c8', 'ead3a8', 170, .4, grain=.012)
    # the growth bands of travertine: level, parallel, only gently bent
    w = v.z * 2.3 + .55 * v.noise(260, 90) + .10 * np.sin(v.u * 2.2 + v.z)
    band = np.abs((w % 1) - .5) * 2
    v.paint(sm(.35, .95, band) * k, 'dcb67e', .55, 0)
    v.paint(sm(.93, .99, np.abs(((w * 3.0 + .3) % 1) - .5) * 2) * k, 'c4945a', .40, .15)
    v.base('lapis', '2c3f86', '202e68', 110, grain=.025)
    v.base('ouro', 'e2a244', 'ecb655', 130, .8, gold=1, grain=.025)
    v.base('luz', 'ffdc8a', 'ffc25a', 30)
    pt = v.base('petala', 'fbf1dc', 'f3e2c0', 70, .6, grain=.012)
    sp = v.base('sepala', '5fae8a', '3d8a72', 50, .4, grain=.02)
    ang = np.arcsin(np.clip(v.u / np.interp(v.z, [.14, .36, .58, .82, 1.0, 1.15], [.44, .56, .70, .79, .83, .85]), -.999, .999))
    vein = np.abs((((ang + .030 * v.noise(40)) / .055) % 1) - .5) * 2
    v.paint(pt * sm(.66, 1.12, v.z + .06 * (v.noise(24) - .5)), '4d87d6', .85, .06)
    v.paint(pt * sm(.44, .18, v.z), 'e9b45f', .60, .1)
    v.paint(pt * sm(.80, .97, vein), '7a86b0', .34, .1)
    v.paint(sp * sm(.80, .97, vein), '225a55', .55, .1)
    v.paint(sp * sm(.55, .80, v.z), 'c9e0a0', .55, .1)
    v.base('cornalina', 'c8412a', '9c2a22', 30)
    v.base('fundo', '1b1734', '251f44', 60)
    v.fx[..., 0] = np.where(k | pt, 1, np.where(sp, .45, 0))
    v.fx[..., 0][v.m('luz')] = 1
    lap = v.m('lapis')
    # the white lotus: cream at the heart, sky blue at the tips, fine veins along every petal
    if v.side == 'L':
        lt = lap & (v.z > -.66) & (v.d > .2)
        zc = -.30
        wing, quills = [], []
        for s in (-1, 1):
            up = [(s * (.10 + .47 * t), zc + .060 + .085 * np.sin(np.pi * min(1, t * 1.15)) ** .8) for t in np.linspace(0, 1, 16)]
            dn = [(s * (.10 + .47 * t), zc - .075 - .070 * (1 - t) ** 1.2 + .100 * t) for t in np.linspace(1, 0, 16)]
            wing.append(up + dn)
            quills += [[(s * (.12 + .45 * t), zc + .030 + .04 * np.sin(np.pi * t)), (s * (.10 + .47 * t) + s * .012, zc - .14 + .16 * t)] for t in np.linspace(.04, .94, 10)]
            quills.append([(s * .11, zc + .025), (s * .34, zc + .062), (s * .56, zc + .040)])
        a = v.poly(*wing) * lt
        v.raise_(a, .016, .02)
        v.gild(a)
        v.inked(v.lines(.013, *quills) * a, .85)
        v.paint(v.poly(circle(0, zc, .150)) * lt, '1c2856', 1, 0)
        v.gild(v.poly(circle(0, zc, .138)) * lt)
        v.paint(v.poly(circle(0, zc, .108)) * lt, 'c8412a', 1, 0)
        v.gold *= 1 - v.poly(circle(0, zc, .108)) * lt
        v.raise_(v.poly(circle(0, zc, .138)) * lt, .03, .09)
        for i, c in enumerate(CARDS):
            j = k & (np.abs(v.z - c - .0) < .83) & (v.d < .47)
            # a band of lapis under the card: the level dots are read on it
            a = ((v.z < c - .605) & (v.z > c - .785) & j) * 1.0
            v.paint(a, '263674', .97, .08)
            v.fx[..., 0] *= 1 - a
            for z in (c - .592, c - .798):
                g = (np.abs(v.z - z) < .014) & j
                v.gild(g * 1.0)
                v.fx[..., 0] *= 1 - g
            faces(v, i, c + .655, k)
            v.fx[..., 2] = np.maximum(v.fx[..., 2], ((np.abs(v.z - c) < .83) & k) * (1 - a))
        bk = lap & (v.z < -.72) & (v.z > -9.25) & (v.d < .1)
        stars(v, bk, 60, 3, .034)
    else:
        # the names of the four sons down the lamp, in the blue paste of the unguent jars
        sh = k & (v.z < -2.5) & (v.z > -8.05)
        seq = ['M017', 'G017', 'N029', 'V028', 'O034', 'V039', 'N014', 'D036', 'G017', 'S029', 'V031', 'X001', 'Q003', 'N035']
        zz = -2.80
        i = 0
        while zz > -6.85:
            h = {'O034': .10, 'N035': .09, 'D036': .12, 'X001': .11, 'V031': .13, 'Q003': .14}.get(seq[i % len(seq)], .25)
            for s in (-1, 1):
                a, b = v.sign(seq[(i + (5 if s > 0 else 0)) % len(seq)], s * .488, zz - h / 2, h, .20)
                g = np.maximum(a, b) * sh
                v.carve(g, .010, .008)
                v.paint(g, '2a3f8c', .97, .08)
                v.inked(b * sh, .35)
                v.fx[..., 1] = np.maximum(v.fx[..., 1], g)
            zz -= .335
            i += 1
        a = v.lines(.014, *[[(s * q, -2.70), (s * q, -6.86)] for s in (-1, 1) for q in (.365, .610)]) * sh
        v.carve(a, .008, .005)
        v.paint(a, '2a3f8c', .9, .1)
        v.fx[..., 1] = np.maximum(v.fx[..., 1], a * .7)
        pl = k & (v.z > -2.36) & (v.z < 0)
        dist = ndi.distance_transform_edt(pl) / PX
        bd = ((dist > .060) & (dist < .074)).astype(np.float32)
        v.carve(bd, .008, .005)
        v.paint(bd, '2a3f8c', .8)
    lz = -11.11
    bk = lap & (v.z < -9.3) & (v.d < .2)
    stars(v, bk & (np.hypot(v.u, v.z - lz - .80) > .60), 16, 9, .036)
    from figure_paint import pigments
    pigments(v,'canopos')


def eye(v, u, z, w, h, s, k, tilt=0.0, tail=1.0):
    """A painted Egyptian eye: white, dark iris, kohl line drawn out towards the ear."""
    def T(p):
        return (u + s * p[0], z + p[1] + tilt * p[0])
    t = np.linspace(0, np.pi, 14)
    up = [(-w * np.cos(q), h * 1.15 * np.sin(q)) for q in t]
    lo = [(w * np.cos(q), -h * .85 * np.sin(q)) for q in t]
    a = v.poly([T(p) for p in up + lo]) * k
    v.paint(a, 'fff6dc', 1, 0)
    v.fx[..., 0] *= 1 - a
    v.inked(v.poly([T(p) for p in circle(0, .1 * h, h * .92)]) * a, 1)
    v.inked(v.lines(.017, [T(p) for p in up] + [T((w * (1 + .75 * tail), -h * .1))]) * k, 1)
    v.inked(v.lines(.011, [T(p) for p in lo]) * k, .85)


def faces(v, i, z, k):
    kk = k & (v.z > z - .02) & (v.z < z + .610) & (v.d > .05)
    wig = lambda m, c='2c448f': v.paint(m * kk, c, .93, .10)
    if i == 0:                                   # Imsety, the man
        r = ((v.u / .185) ** 2 + ((v.z - z - .325) / .215) ** 2) < 1
        ear = ((np.abs(v.u) - .215) / .045) ** 2 + ((v.z - z - .34) / .07) ** 2 < 1
        hair = kk & ~r & ~ear & (v.d > .16)
        st = np.abs(((np.where(v.z > z + .30, np.arctan2(v.u, v.z - z - .1) * .42, v.u * 1.0) / .052) % 1) - .5) * 2
        wig(hair * 1.0)
        v.gild(hair * (st > .62))
        v.fx[..., 0] *= 1 - hair
        for s in (-1, 1):
            eye(v, s * .078, z + .372, .050, .021, s, kk)
            v.inked(v.lines(.016, [(s * .03, z + .425), (s * .085, z + .445), (s * .15, z + .425)]) * kk, .95)
        v.paint(v.poly([(-.05, z + .228), (0, z + .240), (.05, z + .228), (0, z + .205)]) * kk, 'a8402c', .9, .05)
        v.gild((np.abs(v.z - z - .535) < .018) * kk * (v.d > .2) * 1.0)
    elif i == 1:                                 # Hapy, the baboon
        mane = kk & (v.d < .36) | (kk & (np.abs(v.u) > .165) & (v.d < .46))
        a = np.arctan2(v.u, v.z - z - .20)
        st = np.abs(((a / np.pi * 16) % 1) - .5) * 2
        wig(mane * 1.0, '6f7f9d')
        v.inked(mane * sm(.70, .98, st), .55)
        v.fx[..., 0] *= 1 - mane
        for s in (-1, 1):
            eye(v, s * .070, z + .420, .040, .019, s, kk, tail=.5)
            v.inked(v.lines(.017, [(s * .034, z + .262), (s * .0345, z + .262)]) * kk, 1)
        v.paint(((v.u / .105) ** 2 + ((v.z - z - .22) / .085) ** 2 < 1) * kk, 'c4694a', .55, .15)
        v.inked(v.lines(.014, [(-.075, z + .195), (0, z + .180), (.075, z + .195)]) * kk, .9)
    elif i == 2:                                 # Duamutef, the jackal
        face = kk & (((np.abs(v.u) < .165) & (v.z > z + .15) & (v.d > .30)) | ((v.z > z + .40) & (np.abs(v.u) < .24)))
        hair = kk & ~face & (v.z < z + .47)
        st = np.abs(((v.u / .058) % 1) - .5) * 2
        wig(hair * 1.0)
        v.gild(hair * (st > .66))
        v.fx[..., 0] *= 1 - hair
        v.paint(face * 1.0, '6b5568', .95, .04)
        v.paint(face * sm(.35, .9, v.n[..., 2] * .7 - v.n[..., 0] * .5) * 1.0, 'b79aa0', .75, 0)
        v.fx[..., 0] *= 1 - face * .9
        for s in (-1, 1):
            eye(v, s * .070, z + .372, .042, .018, s, kk, tilt=.35)
            v.gild(v.poly([(s * .118, z + .47), (s * .158, z + .47), (s * .165, z + .57)]) * kk)
        v.inked(((v.u / .034) ** 2 + ((v.z - z - .245) / .024) ** 2 < 1) * kk * 1.0, 1)
        v.paint(v.lines(.012, [(-.02, z + .33), (0, z + .28), (.02, z + .33)]) * kk, 'e2c4b4', .8, 0)
    else:                                        # Qebehsenuef, the falcon
        face = (v.u / .20) ** 2 + ((v.z - z - .37) / .185) ** 2 < 1
        hair = kk & ~face
        st = np.abs((((v.u + .02 * np.sin(v.z * 40)) / .058) % 1) - .5) * 2
        wig(hair * 1.0, '2f8a86')
        v.gild(hair * (st > .70))
        v.fx[..., 0] *= 1 - hair
        beak = kk & (np.abs(v.u) < .070) & (v.z < z + .405) & (v.z > z + .20) & (v.d > .47)
        v.paint(beak * 1.0, '59607c', 1, 0)
        v.paint(beak * sm(.020, .008, np.abs(v.u + .012)) * 1.0, 'c9d2e2', .8, 0)
        v.paint(beak * (v.z > z + .365) * 1.0, 'f0b040', 1, 0)
        for s in (-1, 1):
            v.inked(v.poly(circle(s * .112, z + .410, .050)) * kk, 1)
            v.ink *= 1 - v.poly(circle(s * .112, z + .410, .037)) * kk
            v.paint(v.poly(circle(s * .112, z + .410, .037)) * kk, 'ffc23c', 1, 0)
            v.inked(v.poly(circle(s * .110, z + .410, .019)) * kk, 1)
            v.inked(v.poly([(s * .128, z + .365), (s * .162, z + .375), (s * .158, z + .275)]) * kk, .95)       # the cheek mark


def circle(u, z, r, n=20):
    return [(u + r * np.cos(2 * np.pi * i / n), z + r * np.sin(2 * np.pi * i / n)) for i in range(n)]


# ------------------------------------------------------------------------------------------------ atlas
def build(name):
    import json
    ids = json.loads((WORK / 'ids.json').read_text())
    A = np.zeros((ATLAS[1] * 2, ATLAS[0] * 2, 4), np.float32)
    N = np.zeros((ATLAS[1] * 2, ATLAS[0] * 2, 3), np.float32) + (0, 0, 1)
    F = np.zeros((ATLAS[1] * 2, ATLAS[0] * 2, 3), np.float32)
    for side, x in (('L', 0), ('R', 514)):
        v = View(name, side, ids)
        globals()[name](v)
        v.finish()
        # grow the painted pixels over the empty ones, so nothing bleeds at the borders
        idx = ndi.distance_transform_edt(~v.hit, return_distances=False, return_indices=True)
        pick = lambda a: a[idx[0], idx[1]]
        h, w = min(v.h, A.shape[0]), v.w
        A[:h, x:x + w, :3] = pick(v.out)[:h]
        A[:h, x:x + w, 3] = pick(v.gold)[:h]
        n = pick(v.nout)[:h]
        N[:h, x:x + w] = np.stack([n[..., 0], n[..., 2], -n[..., 1]], -1)      # Blender -> Godot axes
        F[:h, x:x + w] = pick(v.fx)[:h]
        Image.fromarray((np.clip(v.out, 0, 1) * 255).astype(np.uint8)).save(WORK / f'{name}_{side}_paint.png')
    half = lambda a: a.reshape(a.shape[0] // 2, 2, a.shape[1] // 2, 2, -1).mean((1, 3))
    A, N, F = half(A), half(N), half(F)
    N /= np.maximum(np.linalg.norm(N, axis=2, keepdims=True), 1e-4)
    OUT.mkdir(parents=True, exist_ok=True)
    u8 = lambda a: (np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)
    Image.fromarray(u8(A)).save(OUT / f'{name}_albedo.png')
    Image.fromarray(u8(N * .5 + .5)).save(OUT / f'{name}_normal.png')
    Image.fromarray(u8(F)).save(OUT / f'{name}_fx.png')
    print(name, 'painted', flush=True)


if __name__ == '__main__':
    for n in sys.argv[1:]:
        build(n)
