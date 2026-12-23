"""Three audition kits for the chameleon block and its announcement (Egistone, 2026-12-22). Four sound moments:
  wave    - the announcement, 2.3 s, in step with scripts/fx/chameleon_banner.gd: the scales open 0-0.46 s, the wave of colour
            crosses 0.50-1.45 s, they fall off 1.62-2.2 s
  change  - a match: the scales stand up (0.12 s), then the coat turns from the centre outwards (0.78 s in all)
  tap     - a tap: the coat comes off and leaves a common stone (0.5 s)
  end     - the 4th match or a spell: the last scales open in a fan and fall

  A  "Escama Seca"     a riffle of dry horny plates, like a thumb run over a comb, over a small hollow body.
  B  "Chocalho"        seeds in a gourd: soft granular shakes, no pitch.
  C  "Madeira Viva"    small hollow wood: each plate is a tuned knock (D minor pentatonic, low register).

Synthesized from scratch, no samples. A plate = a very short noise tick through a few damped resonances (modal synthesis, as in P. Cook,
"Physically informed sonic modeling", 1997). 44.1 kHz mono 16 bit. The three kits share one K-weighted loudness
per moment (loudest 400 ms, LOUD below), measured against the ink, seal and metal kits.
Usage: python tools/audio/chameleon_sfx.py OUT_DIR  -> OUT_DIR/{a,b,c}_{wave,change,tap,end}.wav and metrics.json. Kit A is in the game as
assets/audio/duat/chameleon_{wave,change,tap,end}.wav.
"""
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from seal_sfx import (SR, add_at, analyze, bp, env_ad, fade_edges, n_of, noise_burst, normalize, partials, read_wav, sat, thud, write_wav)

NAMES = {"a": "Escama Seca", "b": "Chocalho", "c": "Madeira Viva"}
WOOD = [146.83, 174.61, 196.0, 220.0, 261.63, 293.66, 349.23, 392.0, 440.0]     # D minor pentatonic, D3 up


def plate(rng, k, pitch, amp):
    """One scale that snaps shut. `pitch` 0 low .. 1 high."""
    if k == "a":
        f = 620.0 * 2.0 ** (1.55 * pitch) * rng.uniform(0.94, 1.06)
        x = partials(rng, 0.060, [f, f * 2.37, f * 4.1], [0.011, 0.006, 0.003], [1.0, 0.55, 0.30], attack=0.0004)
        add_at(x, noise_burst(rng, 0.018, 1800.0, 7500.0, 0.0022, attack=0.0002, amp=0.85), 0.0)
        return x * amp
    if k == "b":
        c = 1500.0 * 2.0 ** (0.9 * pitch) * rng.uniform(0.8, 1.25)
        return noise_burst(rng, 0.05, c, c * 2.3, rng.uniform(0.005, 0.011), attack=0.0012, amp=1.0) * amp
    f = WOOD[int(np.clip(round(pitch * (len(WOOD) - 1) + rng.normal(0.0, 0.5)), 0, len(WOOD) - 1))] * 2.0
    x = partials(rng, 0.16, [f, f * 2.76, f * 5.4], [0.034, 0.010, 0.004], [1.0, 0.32, 0.12], attack=0.0008)
    add_at(x, noise_burst(rng, 0.02, 500.0, 2600.0, 0.003, attack=0.0004, amp=0.35), 0.0)
    return x * amp


def riffle(rng, k, sec, count, p0, p1, amp_env, shape=1.0, jitter=0.004):
    """`count` plates over `sec`, their pitch gliding p0 -> p1. shape > 1: they start slowly and speed up."""
    x = np.zeros(n_of(sec + 0.20))
    for i in range(count):
        u = (i + 0.5) / count
        at = sec * u ** (1.0 / shape) + rng.uniform(-jitter, jitter)
        add_at(x, plate(rng, k, p0 + (p1 - p0) * u, amp_env(u) * rng.uniform(0.70, 1.0)), max(0.0, at))
    return x


def skin(rng, sec, lo, hi, env):
    """The dry hush under the plates: they rub on each other."""
    n = n_of(sec)
    return normalize(bp(rng.standard_normal(n), lo, hi), 1.0) * env(np.arange(n) / SR)


def hump(t, a, b):
    return np.clip(np.sin(np.pi * np.clip((t - a) / (b - a), 0.0, 1.0)), 0.0, 1.0)


COUNT = {"a": 1.0, "b": 1.9, "c": 0.42}
HUSH = {"a": (1200.0, 5200.0, 0.10), "b": (900.0, 4200.0, 0.22), "c": (300.0, 1400.0, 0.05)}
BODY = {"a": (190.0, 120.0, 0.045, 0.42), "b": (130.0, 90.0, 0.05, 0.35), "c": (155.0, 98.0, 0.080, 0.55)}


def wave(rng, k):
    x = np.zeros(n_of(2.3))
    c = COUNT[k]
    lo, hi, h = HUSH[k]
    add_at(x, riffle(rng, k, 0.46, int(30 * c), 0.10, 0.55, lambda u: 0.45 + 0.35 * u), 0.02)                               # opens
    add_at(x, riffle(rng, k, 0.96, int(58 * c), 0.35, 1.0, lambda u: 0.35 + 0.55 * np.sin(np.pi * min(1.0, u * 1.05)), 1.15), 0.50)   # the colour goes by
    add_at(x, riffle(rng, k, 0.52, int(24 * c), 0.75, 0.05, lambda u: 0.75 * (1.0 - 0.75 * u), 0.8, 0.02), 1.62)             # they fall
    x += skin(rng, 2.3, lo, hi, lambda t: h * (hump(t, 0.0, 0.55) + 1.3 * hump(t, 0.45, 1.55) + hump(t, 1.58, 2.25)))
    add_at(x, thud(0.30, *BODY[k]), 0.03)
    add_at(x, thud(0.30, *BODY[k]), 1.60, 0.8)
    return fade_edges(sat(x, 1.15), fout=0.10)


def change(rng, k):
    x = np.zeros(n_of(0.86))
    c = COUNT[k]
    lo, hi, h = HUSH[k]
    add_at(x, thud(0.22, *BODY[k]), 0.0)
    add_at(x, riffle(rng, k, 0.10, int(9 * c), 0.05, 0.20, lambda u: 0.40 + 0.2 * u), 0.005)                                 # they stand up
    add_at(x, riffle(rng, k, 0.48, int(32 * c), 0.15, 0.95, lambda u: 0.95 - 0.45 * u, 0.85), 0.125)
    x += skin(rng, 0.86, lo, hi, lambda t: 1.3 * h * hump(t, 0.0, 0.74))
    add_at(x, plate(rng, k, 0.75, 0.9), 0.68)                                                                                # the last one closes
    return fade_edges(sat(x, 1.2), fout=0.07)


def tap(rng, k):
    x = np.zeros(n_of(0.62))
    c = COUNT[k]
    lo, hi, h = HUSH[k]
    add_at(x, plate(rng, k, 0.30, 1.0), 0.0)
    add_at(x, thud(0.20, BODY[k][0] * 1.25, BODY[k][1], 0.035, BODY[k][3] * 1.2), 0.0)
    add_at(x, riffle(rng, k, 0.30, int(26 * c), 0.95, 0.20, lambda u: 0.80 - 0.40 * u, 0.9), 0.03)                           # it slips off, going down
    x += skin(rng, 0.62, lo, hi, lambda t: 1.5 * h * hump(t, 0.0, 0.42))
    add_at(x, thud(0.16, 210.0, 150.0, 0.030, 0.75), 0.34)                                                                    # the plain stone shows
    add_at(x, noise_burst(rng, 0.05, 700.0, 2400.0, 0.008, attack=0.0008, amp=0.35), 0.34)
    return fade_edges(sat(x, 1.2), fout=0.06)


def end(rng, k):
    x = np.zeros(n_of(1.05))
    c = COUNT[k]
    lo, hi, h = HUSH[k]
    add_at(x, thud(0.34, BODY[k][0] * 1.1, BODY[k][1] * 0.8, 0.075, BODY[k][3] * 1.7), 0.0)
    add_at(x, riffle(rng, k, 0.13, int(20 * c), 0.35, 1.0, lambda u: 1.0), 0.0)                                              # the fan snaps open
    x += skin(rng, 1.05, lo, hi, lambda t: 1.8 * h * np.exp(-t / 0.16))
    t = 0.16
    i = 0
    while t < 0.92:                                                                                                          # and rains down, fewer and lower
        add_at(x, plate(rng, k, 0.80 - 0.75 * (t / 0.92), 0.62 * (1.0 - t / 1.05)), t)
        t += rng.uniform(0.018, 0.045) * (1.0 + 2.2 * t) / (0.55 + 0.45 * c)
        i += 1
    return fade_edges(sat(x, 1.2), fout=0.10)


PARTS = {"wave": wave, "change": change, "tap": tap, "end": end}
LOUD = {"wave": -14.5, "change": -16.0, "tap": -16.5, "end": -14.5}   # dB. ink: wave -14.2, clear -14.7, paint -16.6; seal: wave -14.5, break -14.4
CEIL = 0.85


def loudness(x):
    """K-weighted level (BS.1770 curve, approximated) of the loudest 400 ms."""
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    curve = f ** 2 / (f ** 2 + 38.0 ** 2) * (1.0 + (10.0 ** 0.2 - 1.0) * f ** 2 / (f ** 2 + 1500.0 ** 2))
    y = np.fft.irfft(np.fft.rfft(x) * curve, len(x)) ** 2
    w = min(int(0.4 * SR), len(x))
    return 10.0 * np.log10(float(np.convolve(y, np.ones(w) / w).max()) + 1e-12) - 0.691


def main():
    out = sys.argv[1]
    os.makedirs(out, exist_ok=True)
    metrics = []
    for i, k in enumerate("abc"):
        for j, (part, fn) in enumerate(PARTS.items()):
            x = normalize(fn(np.random.default_rng(20261223 + i * 10 + j), k), 1.0)
            for _ in range(4):   # dry ticks have tall peaks: round them until the loudness fits under the ceiling
                if 10.0 ** ((LOUD[part] - loudness(x)) / 20.0) <= CEIL:
                    break
                x = normalize(np.tanh(x * 1.7), 1.0)
            path = os.path.join(out, "%s_%s.wav" % (k, part))
            write_wav(path, x, min(CEIL, 10.0 ** ((LOUD[part] - loudness(x)) / 20.0)))
            m = analyze(path)
            m.update({"option": k.upper(), "name": NAMES[k], "part": part, "loudness_db": round(loudness(read_wav(path)[1]), 1)})
            metrics.append(m)
            print("%s_%-7s %.2f s  centroid %5d Hz  rms %.3f peak %.2f  <250Hz %4.1f%%" % (k, part, m["dur"], m["centroid_hz"], m["rms"], m["peak"], m["pct_lt_250"]))
    with open(os.path.join(out, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump(metrics, fh, indent=1, ensure_ascii=False)


if __name__ == "__main__":
    main()
