"""Three audition kits for the ink block and its announcement "Enxurrada" (Egistone, 2026-12-22).

Creator: "ainda falta os sons equivalentes com o bloco e seu anuncio". Four sound moments:
  wave    - the announcement, 2.6 s, in step with assets/fx/ink_surge.webp: rush 0-0.45 s, breaks on the edge at 0.5 s,
            sloshes, drips 0.7-1.9 s, the shelf gives way at 1.98 s and it pours off
  charge  - the block gathers ink, 0.4 s before every pulse
  paint   - the pulse: the four sides are hit at once, the four corners 0.125 s later
  clear   - the block leaves in a match or by a power

  A  "Tinta Líquida"      thin and wet: many small bubbles, bright splashes.
  B  "Nanquim Grosso"     thick and heavy: deep gulps, slow slaps, almost no hiss.
  C  "Gotas de Pigmento"  the drops ring: each one is a short tuned plink (D major pentatonic) over a soft wash.

Synthesized from scratch, no samples. Liquid = many bubbles: a sine at the bubble's own pitch that rises as it decays
(K. van den Doel, "Physically based models for liquid sounds", 2005). 44.1 kHz mono 16 bit.
Writes docs/art-previews/bloco-tinta-som-2026-12-22/audio/{a,b,c}_{wave,charge,paint,clear}.wav and metrics.json. Creator's
pick (2026-12-22): A, copied to assets/audio/duat/ink_{wave,charge,paint,clear}.wav.
Run: python tools/audio/ink_sfx.py
"""
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from seal_sfx import (SR, ROOT, add_at, analyze, bp, env_ad, fade_edges, lp, n_of, noise_burst, normalize, sat, thud, write_wav)

OUT = os.path.join(ROOT, "docs", "art-previews", "bloco-tinta-som-2026-12-22", "audio")
NAMES = {"a": "Tinta Líquida", "b": "Nanquim Grosso", "c": "Gotas de Pigmento"}
PENTA = [587.33, 739.99, 880.0, 987.77, 1174.66, 1479.98, 1760.0, 1975.53]     # D E.. pentatonic, D5 up
# where the banner's shelf leaks (screen x is not heard in mono, only the times matter)
DRIPS = [0.74, 0.86, 0.95, 1.10, 1.22, 1.33, 1.47, 1.60, 1.71, 1.84]


def bubble(f0, tau, rise, amp=1.0):
    """One bubble: rises in pitch as it dies. f0 Hz, tau s, rise = octave-ish pull (0 = steady)."""
    n = n_of(min(tau * 7.0, 0.5))
    t = np.arange(n) / SR
    f = f0 * (1.0 + rise * t / tau * 0.35)
    return amp * np.sin(2.0 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau) * np.minimum(1.0, t / 0.0012)


def bubbles(rng, sec, count, dens, lo, hi, tau, rise, amp=1.0, hi_pow=1.0):
    """`dens(u)` is the wanted density over 0..1 of `sec`; small bubbles are quieter and shorter, as in real liquid."""
    x = np.zeros(n_of(sec + 0.5))
    u = np.linspace(0, 1, 512)
    c = np.cumsum(np.maximum(dens(u), 0.0) + 1e-9)
    at = np.interp(rng.random(count) * c[-1], c, u) * sec
    for a in at:
        k = rng.random() ** hi_pow
        f = lo * (hi / lo) ** k
        add_at(x, bubble(f, tau * (lo / f) ** 0.55 * rng.uniform(0.7, 1.4), rise * rng.uniform(0.3, 1.5), rng.uniform(0.3, 1.0) * (lo / f) ** 0.35), a)
    return normalize(x, 1.0)[:n_of(sec)] * amp


def wash(rng, sec, env, lo, hi, amp):
    """Filtered noise that follows `env(t)`: the body of moving liquid."""
    n = n_of(sec)
    t = np.arange(n) / SR
    return normalize(bp(rng.standard_normal(n), lo, hi), 1.0) * env(t) * amp


def bump(t, c, a, b):
    return np.where(t < c, np.exp(-((t - c) / a) ** 2), np.exp(-(t - c) / b))


def pluck(f, tau, amp=1.0):
    n = n_of(min(tau * 6.0, 0.8))
    t = np.arange(n) / SR
    glide = 1.0 + 0.05 * np.exp(-t / 0.012)
    ph = 2.0 * np.pi * np.cumsum(f * glide) / SR
    return amp * (np.sin(ph) + 0.22 * np.sin(2.76 * ph) * np.exp(-t / (tau * 0.25))) * np.exp(-t / tau) * np.minimum(1.0, t / 0.002)


# ---------------------------------------------------------------- the announcement
def wave(rng, k):
    sec = 2.6
    x = np.zeros(n_of(sec))
    lo, hi = {"a": (260.0, 3200.0), "b": (90.0, 900.0), "c": (300.0, 2200.0)}[k]
    x += wash(rng, sec, lambda t: bump(t, 0.36, 0.17, 0.10), lo, hi, {"a": 0.62, "b": 0.55, "c": 0.34}[k])                       # rush
    x += wash(rng, sec, lambda t: bump(t, 0.52, 0.03, 0.17), lo * 0.7, hi * 1.3, {"a": 0.80, "b": 0.60, "c": 0.36}[k])           # breaks
    add_at(x, thud(0.45, {"a": 130.0, "b": 96.0, "c": 140.0}[k], {"a": 62.0, "b": 44.0, "c": 70.0}[k], {"a": 0.09, "b": 0.15, "c": 0.08}[k], {"a": 0.55, "b": 1.0, "c": 0.45}[k]), 0.50)
    x += wash(rng, sec, lambda t: 0.5 * bump(t, 0.95, 0.12, 0.16) + 0.3 * bump(t, 1.40, 0.13, 0.2), lo * 0.6, hi * 0.5, {"a": 0.34, "b": 0.42, "c": 0.20}[k])   # sloshes back
    x += wash(rng, sec, lambda t: bump(t, 2.12, 0.08, 0.13), lo * 0.8, hi, {"a": 0.55, "b": 0.45, "c": 0.26}[k])                 # pours off
    dens = lambda u: 1.0 * np.exp(-((u - 0.17) / 0.07) ** 2) + 0.7 * np.exp(-((u - 0.27) / 0.08) ** 2) + 0.18 + 0.9 * np.exp(-((u - 0.82) / 0.06) ** 2) - 0.5 * (u > 0.93)
    if k == "a":
        x += bubbles(rng, sec, 210, dens, 420.0, 3600.0, 0.016, 1.0, 0.62)
    elif k == "b":
        x += bubbles(rng, sec, 60, dens, 95.0, 620.0, 0.050, 1.3, 0.85)
    else:
        x += bubbles(rng, sec, 80, dens, 500.0, 2200.0, 0.014, 0.6, 0.24)
    for i, d in enumerate(DRIPS):
        if k == "a":
            add_at(x, bubble(rng.uniform(900, 1900), 0.022, 1.6, 0.42), d)
        elif k == "b":
            if i % 2 == 0:
                add_at(x, bubble(rng.uniform(190, 340), 0.055, 2.0, 0.62), d)
        else:
            add_at(x, pluck(PENTA[[4, 2, 5, 1, 3, 0, 4, 2, 1, 0][i]], 0.13, 0.42), d)
    if k == "c":                                                # the front runs up the scale, the pouring runs down
        for i in range(7):
            add_at(x, pluck(PENTA[i], 0.11, 0.34), 0.10 + i * 0.058)
        for i in range(6):
            add_at(x, pluck(PENTA[6 - i], 0.10, 0.30), 1.98 + i * 0.055)
    return fade_edges(sat(x, 1.15), fout=0.12)


# ---------------------------------------------------------------- the block
def charge(rng, k):
    sec = 0.46
    up = lambda u: 0.15 + u ** 2 * (u < 0.90)
    if k == "a":
        x = bubbles(rng, sec, 34, up, 500.0, 2600.0, 0.013, 1.4, 0.8)
        x += wash(rng, sec, lambda t: (t / 0.40) ** 2 * (t < 0.40), 500.0, 2600.0, 0.16)
    elif k == "b":
        x = bubbles(rng, sec, 9, up, 130.0, 420.0, 0.040, 2.2, 0.9)
        n = n_of(sec); t = np.arange(n) / SR
        x += np.sin(2.0 * np.pi * np.cumsum(70.0 + 70.0 * (t / 0.4) ** 2) / SR) * (t / 0.4) ** 1.5 * (t < 0.40) * 0.35
    else:
        x = np.zeros(n_of(sec))
        for i in range(5):
            add_at(x, pluck(PENTA[i], 0.055, 0.35 + 0.12 * i), 0.02 + 0.40 * (i / 5.0) ** 0.8)
    return fade_edges(sat(x, 1.1), fin=0.004, fout=0.05)


def splat(rng, k, big):
    x = np.zeros(n_of(0.45))
    if k == "a":
        add_at(x, noise_burst(rng, 0.12, 700.0, 6500.0, 0.018, attack=0.0008, amp=0.60 * big), 0.0)
        add_at(x, bubbles(rng, 0.22, 26, lambda u: np.exp(-u * 4.0), 480.0, 3200.0, 0.014, 1.6, 0.85 * big), 0.008)
        add_at(x, thud(0.16, 210.0, 105.0, 0.030, 0.50 * big), 0.0)
    elif k == "b":
        add_at(x, noise_burst(rng, 0.14, 180.0, 1300.0, 0.028, attack=0.002, amp=0.60 * big), 0.0)
        add_at(x, bubble(165.0, 0.055, 2.6, 0.95 * big), 0.012)
        add_at(x, bubble(250.0, 0.040, 2.2, 0.55 * big), 0.060)
        add_at(x, thud(0.26, 120.0, 56.0, 0.060, 0.80 * big), 0.0)
    else:
        add_at(x, noise_burst(rng, 0.08, 900.0, 5000.0, 0.012, attack=0.001, amp=0.30 * big), 0.0)
        for i in rng.permutation(6)[:3]:
            add_at(x, pluck(PENTA[i], 0.10, 0.45 * big), rng.uniform(0.0, 0.03))
        add_at(x, thud(0.14, 190.0, 110.0, 0.028, 0.35 * big), 0.0)
    return x


def paint(rng, k):
    x = np.zeros(n_of(0.62))
    add_at(x, splat(rng, k, 1.0), 0.0)
    add_at(x, splat(rng, k, 0.66), 0.125)                       # Board.INK_DIAG_DELAY
    return fade_edges(sat(x, 1.2), fout=0.07)


def clear(rng, k):
    x = np.zeros(n_of(0.85))
    add_at(x, splat(rng, k, 1.0), 0.0)
    fall = lambda u: np.exp(-u * 2.6)
    if k == "a":
        add_at(x, bubbles(rng, 0.60, 46, fall, 420.0, 2600.0, 0.018, 1.2, 0.60), 0.05)
    elif k == "b":
        add_at(x, bubbles(rng, 0.60, 14, fall, 110.0, 480.0, 0.050, 1.8, 0.80), 0.06)
        add_at(x, thud(0.35, 90.0, 42.0, 0.10, 0.7), 0.02)
    else:
        for i in range(6):
            add_at(x, pluck(PENTA[5 - i], 0.14, 0.42), 0.05 + 0.062 * i)
    return fade_edges(sat(x, 1.2), fout=0.10)


PARTS = {"wave": wave, "charge": charge, "paint": paint, "clear": clear}


def main():
    os.makedirs(OUT, exist_ok=True)
    metrics = []
    for i, k in enumerate("abc"):
        for j, (part, fn) in enumerate(PARTS.items()):
            x = normalize(fn(np.random.default_rng(20261222 + i * 10 + j), k), 1.0)
            path = os.path.join(OUT, "%s_%s.wav" % (k, part))
            # same loudness for every option, so the pick is about the timbre
            rms = {"wave": 0.11, "charge": 0.085, "paint": 0.12, "clear": 0.12}[part]
            write_wav(path, x, min(0.85, rms / float(np.sqrt(np.mean(x * x)))))
            m = analyze(path)
            m.update({"option": k.upper(), "name": NAMES[k], "part": part})
            metrics.append(m)
            print("%s_%-7s %.2f s  centroid %5d Hz  rms %.3f peak %.2f  <250Hz %4.1f%%" % (k, part, m["dur"], m["centroid_hz"], m["rms"], m["peak"], m["pct_lt_250"]))
    with open(os.path.join(OUT, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump(metrics, fh, indent=1, ensure_ascii=False)


if __name__ == "__main__":
    main()
