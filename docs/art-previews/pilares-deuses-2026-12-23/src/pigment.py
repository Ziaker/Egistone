"""Painter core shared by both gods: Blender passes -> pigments, relief, worn edges, ink (same finish as the HUD pillars)."""
import sys
import tempfile
import unicodedata
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFont
from scipy import ndimage as ndi

HERE = Path(__file__).resolve().parent
WORK = Path(tempfile.gettempdir()) / 'egi-deuses'          # the raw passes (1.4 GB) stay out of the project
OUT = HERE.parents[3] / 'prototypes' / 'pilares-deuses' / 'assets'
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
        pale = self.m('linho', 'pena', 'placa_ra') * 1.0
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


