"""Flash check of the films, after WCAG 2.3.1 / ITU-R BT.1702: no more than three flashes in any second over a quarter of
the screen. A flash is a pair of opposing changes of relative luminance of 10% or more with the darker side under 0.80; a red
flash is the same with saturated red (R/(R+G+B) >= 0.8, change of (R-G-B)*320 > 20). Measured on blocks of 16 px, so fine
dots and hatching count by their mean, as the eye sees them. It is a design check, not a certified (Harding) report."""
import sys, json, subprocess
import numpy as np

import os
W, H, B = 720, int(os.environ.get('FH', '1280')), int(os.environ.get('FB', '16'))


def frames(path):
    p = subprocess.Popen(["ffmpeg", "-v", "error", "-i", path, "-vf", f"scale={W//B}:{H//B}:flags=area", "-f", "rawvideo", "-pix_fmt", "rgb24", "-"], stdout=subprocess.PIPE)
    n = (W // B) * (H // B) * 3
    while True:
        b = p.stdout.read(n)
        if len(b) < n:
            break
        yield np.frombuffer(b, np.uint8).reshape(H // B, W // B, 3).astype(np.float32) / 255.0


def count(sig, dark_ok, thr):
    """Number of opposing swings so far, per block and frame (cumulative)."""
    lo = sig[0].copy(); hi = sig[0].copy(); d = np.zeros(sig[0].shape, np.int8)
    c = np.zeros(sig[0].shape, np.int32); out = [c.copy()]
    for x in sig[1:]:
        hi = np.where(d >= 0, np.maximum(hi, x), hi); lo = np.where(d <= 0, np.minimum(lo, x), lo)
        down = (d >= 0) & (hi - x >= thr) & (x < dark_ok)
        up = (d <= 0) & (x - lo >= thr) & (lo < dark_ok)
        c = c + (down | up)
        lo = np.where(down, x, lo); hi = np.where(up, x, hi)
        d = np.where(down, -1, np.where(up, 1, d)).astype(np.int8)
        out.append(c.copy())
    return np.array(out)


def check(path, fps=60):
    rgb = np.array(list(frames(path)))
    lin = np.where(rgb <= 0.04045, rgb / 12.92, ((rgb + 0.055) / 1.055) ** 2.4)
    L = lin @ np.array([0.2126, 0.7152, 0.0722], np.float32)
    c = count(L, 0.80, 0.10)
    s = lin.sum(-1) + 1e-6
    red = np.where(lin[..., 0] / s >= 0.8, np.maximum(0, (lin[..., 0] - lin[..., 1] - lin[..., 2]) * 320), 0)
    cr = count(red, 1e9, 20)
    res = {"frames": len(rgb)}
    for name, cc in (("general", c), ("red", cr)):
        w = min(fps, len(cc) - 1)
        swings = cc[w:] - cc[:-w]
        flashes = swings // 2
        area = (flashes > 3).mean(axis=(1, 2))
        res[name + "_max_area_over_3_per_s"] = round(float(area.max()) * 100, 1)
        res[name + "_at_s"] = round(float(area.argmax()) / fps, 2)
        res[name + "_max_flashes_block"] = int(flashes.max())
        res[name + "_area_3_or_more"] = round(float((flashes >= 3).mean(axis=(1, 2)).max()) * 100, 1)
    return res


if __name__ == "__main__":
    out = {}
    for p in sys.argv[1:]:
        out[p.replace("\\", "/").split("/")[-1]] = check(p)
        print(p.split("/")[-1], json.dumps(out[p.replace("\\", "/").split("/")[-1]]))
