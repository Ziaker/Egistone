"""Inks and washes the Blender passes of the Duat gate (duat_gate_blender.py) and paints the long Journey map.

  python tools/art/duat_gate_paint.py <passes_dir> <out_dir> [frame steps pylon door map sky]

The gate follows the game's paintings: broken pen contour, short hatching in the shade, granulated wash, moonlit night.
The map is one painting for the whole scroll, made from assets/ui/nilo/bg_journey.webp: Ra's region by day, the necropolis
at dusk, the Duat at night. Every region keeps the original drawing; only its light changes.
"""
import sys
from pathlib import Path

import cv2
import numpy as np

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
from ink import imread, imwrite, value_noise  # noqa: E402

ART = HERE.parents[1] / "assets" / "ui" / "nilo"
INK = np.array([0.110, 0.075, 0.115], np.float32)


def load(path, gray=False):
	im = imread(str(path))
	k = 65535.0 if im.dtype == np.uint16 else 255.0
	im = im.astype(np.float32) / k
	if im.ndim == 2:
		return im
	im[..., :3] = im[..., 2::-1]
	return im


def save(path, rgb, alpha=None, q=90):
	Path(path).parent.mkdir(parents=True, exist_ok=True)
	a = np.clip(rgb, 0, 1)[..., ::-1]
	if alpha is not None:
		a = np.dstack([a, np.clip(alpha, 0, 1)])
	a = (a * 255 + 0.5).astype(np.uint8)
	ok, buf = cv2.imencode(".webp", a, [cv2.IMWRITE_WEBP_QUALITY, q])
	buf.tofile(str(path))
	print("saved", path, a.shape, len(buf) // 1024, "KB")


def smooth(e0, e1, x):
	t = np.clip((x - e0) / (e1 - e0), 0, 1)
	return t * t * (3 - 2 * t)


def warp(im, amp, cell, rng, border=cv2.BORDER_REPLICATE):
	h, w = im.shape[:2]
	yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
	return cv2.remap(im, xx + (value_noise(h, w, cell, rng, 2) - 0.5) * 2 * amp, yy + (value_noise(h, w, cell, rng, 2) - 0.5) * 2 * amp,
		cv2.INTER_LINEAR, borderMode=border)


def lum(c):
	return c @ np.array([0.30, 0.59, 0.11], np.float32)


def night(c, k=1.0, lift=0.0):
	"""Moonlight over a daylight colour: the hue slides to violet and blue, the lights stay pale."""
	v = lum(c)
	dark, mid, pale = np.array([0.055, 0.060, 0.170]), np.array([0.250, 0.215, 0.430]), np.array([0.800, 0.740, 0.860])
	t = np.clip(v * 1.05 + lift, 0, 1)[..., None]
	g = np.where(t < 0.5, dark + (mid - dark) * (t / 0.5), mid + (pale - mid) * ((t - 0.5) / 0.5))
	g = g * 0.72 + c * np.array([0.52, 0.50, 0.72]) * 0.36
	return (c * (1 - k) + g * k).astype(np.float32)


def paint(src, name, seed, hatch=1.0, scale=1.0):
	rng = np.random.default_rng(seed)
	P = {p: load(src / f"{name}_{p}.png") for p in ("light", "normal", "flat", "depth")}
	A = P["light"][..., 3]
	h, w = A.shape
	solid = (A > 0.5).astype(np.float32)
	un = lambda im: im[..., :3] / np.maximum(im[..., 3:4], 1e-3)          # noqa: E731
	shade = lum(np.clip(un(P["light"]), 0, 1))
	flat = np.clip(un(P["flat"]), 0, 1)
	nrm = un(P["normal"]) * 2 - 1
	dep = un(P["depth"])[..., 0] * 8.0

	# pen contour: where the surface turns, where one thing passes in front of another, where the paint changes
	def grad(a):
		a = a if a.ndim == 3 else a[..., None]
		gx = np.abs(np.roll(a, -1, 1) - np.roll(a, 1, 1)).sum(-1)
		gy = np.abs(np.roll(a, -1, 0) - np.roll(a, 1, 0)).sum(-1)
		return gx + gy
	turn = smooth(0.55, 1.5, grad(cv2.GaussianBlur(nrm, (0, 0), 0.8 * scale)))
	step = smooth(0.05, 0.16, grad(dep))
	hue = smooth(0.16, 0.5, grad(cv2.GaussianBlur(flat, (0, 0), 0.7)))
	line = np.maximum(np.maximum(turn * 0.85, step), hue * 0.55) * solid
	rim = np.clip(cv2.dilate(solid, np.ones((3, 3))) - cv2.erode(solid, np.ones((3, 3))), 0, 1)
	line = np.maximum(line, rim)
	line = warp(line, 1.6 * scale, 26 * scale, rng)
	press = 0.45 + 0.75 * value_noise(h, w, 34 * scale, rng, 2)             # the pen presses and lifts
	line = np.clip(line * press * 1.25, 0, 1)
	ghost = warp(np.roll(line, (2, -2), (0, 1)), 3.0 * scale, 60 * scale, rng) * smooth(0.55, 0.75, value_noise(h, w, 90 * scale, rng, 2)) * 0.35
	line = np.maximum(line, ghost)

	# wash: granulated colour, damp blotches, runs down the stone
	grain = value_noise(h, w, 2.2 * scale, rng, 2)
	blot = value_noise(h, w, 46 * scale, rng, 4)
	runs = cv2.resize(value_noise(max(8, h // 14), w, 5 * scale, rng, 2), (w, h), interpolation=cv2.INTER_CUBIC)
	col = flat * (0.86 + 0.20 * blot + 0.10 * (runs - 0.5) + 0.10 * (grain - 0.5))[..., None]
	col = col * (1 - 0.10 * smooth(0.55, 0.8, blot))[..., None] + np.array([0.12, 0.02, 0.07]) * (0.10 * smooth(0.55, 0.8, blot))[..., None]
	s = np.clip(shade / np.percentile(shade[solid > 0], 92), 0, 1.15)
	s = s + (blot - 0.5) * 0.10 + 0.34 * np.clip(nrm[..., 2], -0.6, 0.8) - 0.06        # the moon stands high
	tone = 0.40 + 0.30 * smooth(0.30, 0.44, s) + 0.34 * smooth(0.60, 0.78, s)          # three soft steps, like washes laid one on another
	lit = smooth(0.86, 1.05, s)
	c = col * tone[..., None] * (1 + np.array([0.10, 0.06, -0.02]) * lit[..., None])
	c = c * (1 - (1 - tone)[..., None] * np.array([0.10, 0.16, -0.18]))
	edge_light = smooth(0.10, 0.5, -nrm[..., 0] * 0.55 + nrm[..., 2] * 0.85 - 0.25) * lit
	c = c + edge_light[..., None] * np.array([0.13, 0.11, 0.08])

	# hatching in the shade, broken and slightly bent
	yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
	bend = (value_noise(h, w, 70 * scale, rng, 2) - 0.5) * 16 * scale
	u = (xx * 0.80 + yy * 0.60 + bend) / (6.4 * scale)
	d = np.abs((u % 1.0) - 0.5) * 2
	dark = 1 - smooth(0.34, 0.66, s)
	hat = smooth(1 - 0.42 * dark, 1.02 - 0.18 * dark, d) * dark * smooth(0.32, 0.55, value_noise(h, w, 16 * scale, rng, 2)) * solid
	pits = smooth(0.84, 0.93, value_noise(h, w, 2.8 * scale, rng, 1)) * smooth(0.52, 0.75, value_noise(h, w, 34 * scale, rng, 2)) * 0.45 * solid
	inkm = np.clip(np.maximum(np.maximum(line * 0.95, hat * 0.55 * hatch), pits), 0, 1)
	return c, inkm, A, s


def ink_over(c, m, ink=INK):
	return c * (1 - m[..., None]) + ink * m[..., None]


def do_frame(src, out):
	c, m, a, s = paint(src, "frame", 3, scale=1.5 / 1.5)
	n = night(c, 0.90, 0.02)
	n = n * (0.66 + 0.46 * smooth(0.35, 0.9, s))[..., None]
	save(out / "duat_frame.webp", ink_over(n, m, np.array([0.045, 0.035, 0.105])), a)


def do_steps(src, out):
	c, m, a, s = paint(src, "steps", 5)
	n = night(c, 0.96, 0.02)
	n = n * (0.52 + 0.60 * smooth(0.35, 0.95, s))[..., None]
	save(out / "duat_steps.webp", ink_over(n, m, np.array([0.040, 0.032, 0.095])), a, 86)


def do_pylon(src, out):
	c, m, a, s = paint(src, "pylon", 9, scale=1.1)
	n = night(c, 0.86, 0.04)
	n = n * (0.70 + 0.42 * smooth(0.35, 0.9, s))[..., None]
	# the light of the Duat leaves by the door: on the jambs, the steps and the inner side of the towers
	h, w = a.shape
	yy, xx = np.mgrid[0:h, 0:w].astype(np.float32)
	dx, dy = (xx - w * 0.5) / (w * 0.20), (yy - h * 0.72) / (h * 0.30)
	n = n + (np.exp(-(dx * dx + dy * dy)) * (0.35 + 0.65 * smooth(0.3, 0.9, s)))[..., None] * np.array([0.05, 0.17, 0.34])
	save(out / "duat_pylon.webp", ink_over(n, m, np.array([0.050, 0.035, 0.100])), a, 92)


def do_door(src, out):
	c, m, a, s = paint(src, "door", 12, scale=1.3)
	n = night(c, 0.72, 0.12)
	n = cv2.resize(np.dstack([ink_over(n, m), a]), None, fx=2 / 3, fy=2 / 3, interpolation=cv2.INTER_AREA)
	save(out / "duat_door.webp", n[..., :3], n[..., 3], 92)


MAP_W = 941          # px of the original painting for 720 units
MAP_ZOOM = 1.2       # the painting is drawn 1.2x larger, and the window pans to keep every landmark
UNITS = 2820         # height of the painted map, in the 720-wide layout


def cut(a, b, y0, y1):
	"""Mask (0 = a above, 1 = b below) along the line where the two copies differ least: it goes round the palms and the
	compass instead of dissolving through them."""
	A, B = (cv2.GaussianBlur(i[y0:y1], (0, 0), 2.0) for i in (a, b))
	busy = sum(np.abs(cv2.Laplacian(lum(i[y0:y1]).astype(np.float32), cv2.CV_32F, ksize=3)) for i in (a, b))
	cost = np.abs(A - B).sum(-1) + 1.4 * cv2.GaussianBlur(busy, (0, 0), 3.0) + 0.004
	h, w = cost.shape
	acc, came = cost.copy(), np.zeros((h, w), np.int32)
	reach = range(-3, 4)
	for x in range(1, w):
		opts = np.stack([np.pad(acc[:, x - 1], 3, constant_values=1e9)[3 + d:3 + d + h] + 0.01 * abs(d) for d in reach])
		best = opts.argmin(0)
		came[:, x] = np.arange(h) + best - 3
		acc[:, x] += opts[best, np.arange(h)]
	line = np.zeros(w, np.float32)
	y = int(acc[:, -1].argmin())
	for x in range(w - 1, -1, -1):
		line[x] = y
		y = came[y, x]
	yy = np.arange(a.shape[0], dtype=np.float32)[:, None]
	return smooth(-3.0, 3.0, yy - y0 - line[None])


def do_map(src, out):
	im = load(ART / "bg_journey.webp")[..., :3]
	H0, W0 = im.shape[:2]
	k = W0 / 720.0
	H = int(UNITS * k)
	big = MAP_ZOOM
	hh = int(H0 * big)                                # rows of the first, whole copy
	yy, xx = np.mgrid[0:H, 0:W0].astype(np.float32)

	def window(v):
		"""Left edge of the window (px of the source) by height 0..1 of the painting: pyramids right, sphinx left, temple right."""
		free = W0 - W0 / big
		return free * np.interp(v, [0.0, 0.06, 0.20, 0.32, 0.47, 0.60, 0.80, 0.93, 1.0], [0.9, 1.0, 1.0, 0.0, 0.0, 0.92, 0.92, 0.2, 0.1]).astype(np.float32)
	v = np.clip(yy[:, 0] / hh, 0, 1)
	win = cv2.GaussianBlur(window(np.linspace(0, 1, 2000)).reshape(-1, 1), (1, 0), 0, sigmaY=45).ravel()
	off = np.interp(v, np.linspace(0, 1, 2000), win).astype(np.float32)[:, None]
	a = cv2.remap(im, xx / big + off, yy / big, cv2.INTER_CUBIC, borderMode=cv2.BORDER_REFLECT)

	# the Duat goes on with the top of the painting, mirrored: the river enters it where it left the necropolis
	seam = hh - int(150 * k)
	y2 = (yy - seam) / big
	river_a = 0.44 * W0          # river at the bottom edge of the original, px
	river_b = W0 - 0.487 * W0    # river at the top edge, mirrored
	last = float(win[-1])
	at = (river_a - last) * big  # where it leaves the first copy, on the map
	shift = (river_b - at / big) * np.exp(-np.maximum(0, yy - seam) / (420 * k)) + (W0 - W0 / big) * 0.5 * (1 - np.exp(-np.maximum(0, yy - seam) / (420 * k)))
	b = cv2.remap(im[:, ::-1].copy(), xx / big + shift, y2, cv2.INTER_CUBIC, borderMode=cv2.BORDER_REFLECT)
	rng = np.random.default_rng(4)
	mix = cut(a, b, seam + int(8 * k), hh - int(4 * k))[..., None]
	# under the cut the river still shows behind the first palms, up to its old bank
	y0, y1, x0, x1 = (int(u * k) for u in (1375, 1452, 370, 500))
	bay = np.zeros((H, W0), np.float32)
	bay[y0:y1, x0:x1] = 1
	water = smooth(-0.02, 0.06, a[..., 2] - a[..., 0])
	sandy = smooth(0.60, 0.76, cv2.GaussianBlur(b, (0, 0), 0.6)[..., 0])
	mix = mix * (1 - cv2.GaussianBlur(bay, (0, 0), 2.0) * water * sandy)[..., None]
	bush = np.zeros((H, W0), np.float32)              # half a bush the cut left on the water
	bush[int(1421 * k):int(1449 * k), int(387 * k):int(416 * k)] = 1
	mix = mix * (1 - cv2.GaussianBlur(bush, (0, 0), 1.5) * water)[..., None]
	c = a * (1 - mix) + b * mix

	# the light of the day goes with the journey: day, dusk, night
	yu = yy / k + (value_noise(H, W0, 120, rng, 3) - 0.5) * 90
	dusk = smooth(820, 1230, yu)[..., None]
	dark = smooth(1680, 2040, yu)[..., None]
	v = lum(c)[..., None]
	rose = c * np.array([0.98, 0.76, 0.74]) + np.array([0.055, 0.0, 0.075]) * (1 - v)
	c = c * (1 - dusk) + rose * dusk
	deep = night(c, 0.90, -0.06)
	deep = np.clip((deep - 0.30) * 1.45 + 0.27, 0.02, 1) * np.array([0.72, 0.80, 1.0])
	c = c * (1 - dark) + deep * 0.86 * dark
	c = c * (1 - 0.80 * smooth(2600, 2800, yy / k)[..., None])          # past the gate there is only the dark
	save(out / "map_journey.webp", c, None, 84)


def do_sky(src, out):
	"""The night over the gate: the clouds beside Anubis in his painting, laid on their side (no arm, no staff in the crop)."""
	im = load(ART / "bg_title_anubis.jpg")[..., :3]
	c = np.rot90(im[500:1240, 912:1125])
	c = cv2.resize(c, None, fx=1.4, fy=1.4, interpolation=cv2.INTER_CUBIC)
	save(out / "duat_sky.webp", c * np.array([0.55, 0.55, 0.72]), None, 88)


if __name__ == "__main__":
	S, O = Path(sys.argv[1]), Path(sys.argv[2])
	for n in sys.argv[3:] or ["frame", "steps", "pylon", "door", "map"]:
		globals()["do_" + n](S, O)
