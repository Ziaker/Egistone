"""Bakes the limestone flake of the sundial (ostracon of the Valley of the Kings, Univ. Basel 2013): height, normal, colour, outline.
Output: laje_nrm.png (r height, g normal y, b normal x, a outline) and laje_cor.png (colour), 900 x 960 for a slab 720 px wide.
Run it inside prototypes/pausa/art."""
import numpy as np, cv2, sys
W, H = 900, 960
rng = np.random.default_rng(7)

def noise(scale, octaves=5, fall=0.52, seed=0):
    r = np.random.default_rng(seed); out = np.zeros((H, W), np.float32); amp, tot = 1.0, 0.0
    for o in range(octaves):
        s = max(2.0, scale / 2**o); gw, gh = int(W / s) + 3, int(H / s) + 3
        g = r.random((gh, gw)).astype(np.float32)
        big = cv2.resize(g, (int(gw * s), int(gh * s)), interpolation=cv2.INTER_CUBIC)[:H, :W]
        out += big * amp; tot += amp; amp *= fall
    return out / tot

yy, xx = np.mgrid[0:H, 0:W].astype(np.float32)
# outline: a broken flake, longer facets than a circle, chips along the rim
pts = np.array([[0.045, 0.16], [0.13, 0.055], [0.30, 0.030], [0.47, 0.052], [0.66, 0.022], [0.85, 0.050], [0.955, 0.15], [0.965, 0.33], [0.94, 0.52], [0.975, 0.70], [0.93, 0.86],
                [0.80, 0.955], [0.62, 0.972], [0.44, 0.952], [0.27, 0.975], [0.11, 0.93], [0.045, 0.79], [0.06, 0.60], [0.025, 0.41]]) * [W, H]
poly = []
for i in range(len(pts)):
    a, b = pts[i], pts[(i + 1) % len(pts)]
    n = np.array([-(b - a)[1], (b - a)[0]]); n = n / np.linalg.norm(n)
    m = 9
    for k in range(m):
        t = k / m
        j = rng.normal(0, 3.4) + 7.0 * np.sin(t * np.pi) * rng.uniform(-0.6, 0.8)
        poly.append(a + (b - a) * t + n * j)
mask = np.zeros((H, W), np.uint8)
cv2.fillPoly(mask, [np.array(poly, np.int32)], 255, cv2.LINE_AA)
dist = cv2.distanceTransform((mask > 127).astype(np.uint8), cv2.DIST_L2, 5)
# conchoidal chips: cells near the rim that dip away in flat facets
seeds = []
while len(seeds) < 90:
    p = rng.random(2) * [W, H]
    if 0 < dist[int(p[1]), int(p[0])] < 78:
        seeds.append(p)
seeds = np.array(seeds, np.float32)
best = np.full((H, W), 1e9, np.float32); idx = np.zeros((H, W), np.int32)
for i, (sx, sy) in enumerate(seeds):
    d = (xx - sx) ** 2 + (yy - sy) ** 2
    m = d < best; best[m] = d[m]; idx[m] = i
drop = rng.uniform(4, 20, len(seeds)); tilt = rng.normal(0, 0.10, (len(seeds), 2)); reach = rng.uniform(26, 66, len(seeds))
calm = (np.abs(seeds[:, 0] / W - 0.5) < 0.27) & (seeds[:, 1] < H * 0.16)     # the title is drawn here: only small chips
drop[calm] *= 0.42; reach[calm] = np.minimum(reach[calm], 19.0); tilt[calm] *= 0.4
side = (np.abs(seeds[:, 0] / W - 0.5) > 0.36) & (np.abs(seeds[:, 1] / H - 0.47) < 0.20)     # and the outer hours here
reach[side] = np.minimum(reach[side], 30.0); drop[side] *= 0.6; tilt[side] *= 0.5
facet = drop[idx] + tilt[idx, 0] * (xx - seeds[idx, 0]) + tilt[idx, 1] * (yy - seeds[idx, 1])
rim = np.clip(1.0 - (dist + (noise(60, 3, seed=5) - 0.5) * 34) / reach[idx], 0, 1)
h = -facet * np.clip(rim * 3.0, 0, 1) - 30 * np.clip(1 - dist / 9.0, 0, 1) ** 1.6
h += (noise(300, 2, seed=1) - 0.5) * 7            # the face was smoothed, not flat
h += (noise(70, 3, seed=2) - 0.5) * 3.0
h += (noise(12, 2, seed=3) - 0.5) * 1.15
# layers of the limestone and the chisel that dressed it
st = noise(260, 2, seed=8) * 60
h += 1.0 * np.tanh(6 * np.sin((yy + xx * 0.12 + st) / 34.0)) * np.clip(rim * 4, 0.05, 1)
for i in range(60):
    x, y = rng.random() * W, rng.random() * H; l = rng.uniform(14, 46); a = rng.normal(0.62, 0.16)
    t = np.zeros((H, W), np.float32) if i == 0 else t
    cv2.line(t, (int(x), int(y)), (int(x + l * np.cos(a)), int(y + l * np.sin(a))), float(rng.uniform(0.4, 1.0)), 2, cv2.LINE_AA)
h -= cv2.GaussianBlur(t, (0, 0), 1.4) * 1.7
pits = np.zeros((H, W), np.float32)
for i in range(230):
    cv2.circle(pits, (int(rng.random() * W), int(rng.random() * H)), int(rng.uniform(1, 3.4)), float(rng.uniform(0.3, 1)), -1, cv2.LINE_AA)
h -= cv2.GaussianBlur(pits, (0, 0), 0.9) * 2.4
h = cv2.GaussianBlur(h.astype(np.float32), (0, 0), 0.7)
gx = cv2.Sobel(h, cv2.CV_32F, 1, 0, ksize=3) / 8; gy = cv2.Sobel(h, cv2.CV_32F, 0, 1, ksize=3) / 8
n = np.dstack([-gx, -gy, np.full_like(gx, 1.0)]); n /= np.linalg.norm(n, axis=2, keepdims=True)
hh = np.clip((h + 45) / 80, 0, 1)
out = np.dstack([n[..., 0] * 0.5 + 0.5, n[..., 1] * 0.5 + 0.5, hh, cv2.GaussianBlur(mask, (0, 0), 0.6) / 255.0])      # cv2 writes b g r a: r height, g normal y, b normal x
cv2.imwrite("laje_nrm.png", np.clip(out * 255 + 0.5, 0, 255).astype(np.uint8))
# colour: warm cream, ochre in the seams, greyer where it broke
base = np.array([0.930, 0.868, 0.745], np.float32); och = np.array([0.865, 0.700, 0.470], np.float32); grey = np.array([0.80, 0.765, 0.69], np.float32)
k1 = np.clip((noise(200, 4, seed=21) - 0.42) * 2.6, 0, 1)[..., None] * 0.42
k2 = np.clip(rim * 2.0, 0, 1)[..., None] * 0.55
c = base * (1 - k1) + och * k1; c = c * (1 - k2) + grey * k2
c *= (0.95 + 0.10 * noise(26, 4, seed=22))[..., None]
low = np.clip((cv2.GaussianBlur(h, (0, 0), 7) - h) / 9, 0, 1)[..., None]
c *= 1 - 0.38 * low
stain = np.clip((noise(330, 3, seed=33) - 0.60) * 5, 0, 1)[..., None] * 0.10
c = c * (1 - stain) + np.array([0.50, 0.33, 0.20]) * stain
cv2.imwrite("laje_cor.png", np.clip(c[..., ::-1] * 255 + 0.5, 0, 255).astype(np.uint8))
print("ok", h.min(), h.max())
