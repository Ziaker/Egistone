"""Rolling dust of Set's sandstorm, a seamless tile: R how lit each puff is, G slow hills that shape the edge of the storm.
  python tools/art/title_alive/set_dust.py OUT.png"""
import sys, cv2, numpy as np
N = 768; rng = np.random.default_rng(11)
yy, xx = np.mgrid[0:N, 0:N].astype(np.float32)
def hills(sig, seed):
    r = np.random.default_rng(seed).normal(0, 1, (N, N)).astype(np.float32)
    r = cv2.GaussianBlur(np.tile(r, (3, 3)), (0, 0), sig)[N:2*N, N:2*N]
    return (r - r.mean()) / r.std()
wx, wy = hills(9, 1) * 5 + hills(28, 2) * 9, hills(9, 3) * 5 + hills(28, 4) * 9
img = np.full((N, N), .42, np.float32)
for rad in np.concatenate([np.linspace(150, 70, 60), np.linspace(75, 34, 90), np.linspace(40, 20, 60)]):
    cx, cy = rng.uniform(0, N, 2)
    dx = (xx + wx - cx + N / 2) % N - N / 2; dy = ((yy + wy - cy + N / 2) % N - N / 2) * 1.22
    d = np.sqrt(dx * dx + dy * dy) / rad
    lit = .50 + .42 * (dx * .55 - dy * .83) / rad                     # the sun is up on the right
    a = np.clip((1 - d) / .05, 0, 1) * np.clip(.35 + (dx * .55 - dy * .83) / rad * .9, 0, 1)   # painted crown, lost below
    img = img * (1 - a) + (lit - .10 * np.exp(-((d - .97) / .035) ** 2)) * a
q = img * 4.5; f = np.floor(q); img = (f + np.clip((q - f - .5) / .42 + .5, 0, 1)) / 4.5          # washes, a few tones
img += hills(1.1, 7) * .018
g = np.clip(.5 + hills(52, 5) * .20 + hills(16, 6) * .07, 0, 1)
cv2.imwrite(sys.argv[1], (np.dstack([np.zeros_like(g), g, np.clip(img, 0, 1)]) * 255).astype(np.uint8))
