"""Three audition kits for the negative metal block SFX (Egistone, 2026-12-21).

Creator: "crie 3 opções de som" for the metal block. Two sound moments:
  wave   - the metal wave drops its blocks with the banner (about 1.1-1.3 s; the blocks land 0.3-0.6 s later)
  crush  - the metal block crushes the block below (0.7-1.0 s; hit at once, the block is pressed for 0.125 s)

  A  "Bigorna"          hammer on an anvil: bright ringing inharmonic partials over a dry stone crack.
  B  "Prensa de Ferro"  heavy iron press: deep thud, dark short clank and a long grind of crushed stone.
  C  "Chapa de Aço"     slammed steel plate: dense, noisy plate clang with a wobble and quick gravel.

Synthesized from scratch (no samples) with the helpers of tools/audio/seal_sfx.py, 44.1 kHz mono 16-bit WAV, RMS 0.12 (peak <= 0.85).
Writes docs/art-previews/bloco-metal-final-2026-12-21/audio/{a,b,c}_{wave,crush}.wav and metrics.json. The game only plays
them with --metal-sfx=A|B|C until the creator picks one.
Run: python tools/audio/metal_sfx.py
"""
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from seal_sfx import (SR, ROOT, add_at, analyze, bp, env_ad, fade_edges, grains, lp, n_of, noise_burst, normalize, partials,
                      sat, thud, write_wav)

OUT = os.path.join(ROOT, "docs", "art-previews", "bloco-metal-final-2026-12-21", "audio")
NAMES = {"a": "Bigorna", "b": "Prensa de Ferro", "c": "Chapa de Aço"}

# free-free bar modes (relative): the inharmonic ring of a struck steel bar
BAR = [1.0, 2.756, 5.404, 8.933]


def bar_ring(rng, sec, f0, tau, amp=1.0, bright=1.0):
    out = np.zeros(n_of(sec))
    for det, g in ((1.0, 1.0), (1.007, 0.55)):   # a detuned twin beats slowly, as real steel does
        fr = [f0 * m * det for m in BAR]
        dec = [tau, tau * 0.62, tau * 0.36, tau * 0.2]
        amps = [0.8, 0.75 * bright, 0.5 * bright, 0.26 * bright]
        out += g * partials(rng, sec, fr, dec, amps, attack=0.0006)
    return normalize(out, 1.0) * amp


def falling_air(rng, n, t_hit, lo, hi, width, amp):
    """Air pushed by a heavy falling block: band noise swelling into t_hit, then cut short."""
    t = np.arange(n) / SR
    e = np.where(t < t_hit, np.exp(-((t - t_hit) / width) ** 2), np.exp(-(t - t_hit) / 0.03))
    return normalize(bp(rng.standard_normal(n), lo, hi), 1.0) * e * amp


# ---------------------------------------------------------------- A - Bigorna
def make_a_crush(rng):
    x = np.zeros(n_of(0.95))
    add_at(x, noise_burst(rng, 0.03, 2600.0, 9000.0, 0.004, attack=0.0002, amp=0.55), 0.0)
    add_at(x, bar_ring(rng, 0.90, 655.0, 0.20, 0.80), 0.0)
    add_at(x, thud(0.30, 150.0, 68.0, 0.075, 0.85), 0.0)
    add_at(x, noise_burst(rng, 0.20, 420.0, 3600.0, 0.030, attack=0.0008, amp=0.75), 0.028)
    add_at(x, noise_burst(rng, 0.16, 350.0, 2600.0, 0.030, attack=0.0008, amp=0.55), 0.095)
    add_at(x, grains(rng, 0.50, 16, 0.05, 0.42, 500.0, 2800.0, decay_ms=(4.0, 12.0), boost_tail=0.3), 0.0, 0.60)
    return fade_edges(sat(x, 1.2), fout=0.08)


def make_a_wave(rng):
    n = n_of(1.25)
    x = np.zeros(n)
    x += falling_air(rng, n, 0.40, 500.0, 2600.0, 0.17, 0.22)
    # two hammer blows, the second heavier: the smith's call before the metal drops
    for at, f0, a in ((0.02, 880.0, 0.50), (0.24, 655.0, 0.85)):
        add_at(x, noise_burst(rng, 0.02, 3000.0, 9000.0, 0.003, attack=0.0002, amp=0.5 * a), at)
        add_at(x, bar_ring(rng, 0.95, f0, 0.24, a), at)
        add_at(x, thud(0.18, 170.0, 95.0, 0.04, 0.45 * a), at)
    return fade_edges(sat(x, 1.1), fout=0.12)


# ---------------------------------------------------------------- B - Prensa de Ferro
def make_b_crush(rng):
    n = n_of(1.0)
    x = np.zeros(n)
    t = np.arange(n) / SR
    add_at(x, thud(0.55, 92.0, 38.0, 0.15, 1.0), 0.0)
    add_at(x, partials(rng, 0.35, [186.0, 293.0, 421.0, 612.0, 905.0], [0.075, 0.060, 0.045, 0.030, 0.020],
                       [0.8, 0.7, 0.5, 0.35, 0.22]), 0.0, 0.55)
    add_at(x, noise_burst(rng, 0.10, 300.0, 2200.0, 0.016, attack=0.0006, amp=0.7), 0.0)
    # the press keeps going down: stone grinding, its loudness broken into uneven bites
    bites = 0.45 + 0.55 * np.clip(normalize(lp(rng.standard_normal(n), 34.0), 1.0) + 0.35, 0.0, 1.0)
    e = np.exp(-((t - 0.13) / 0.12) ** 2) * (t > 0.02)
    x += normalize(bp(rng.standard_normal(n), 260.0, 1700.0), 1.0) * e * bites * 0.95
    add_at(x, thud(0.30, 70.0, 40.0, 0.09, 0.60), 0.125)
    add_at(x, grains(rng, 0.72, 24, 0.12, 0.66, 240.0, 1500.0, decay_ms=(6.0, 18.0), boost_tail=0.3), 0.0, 0.75)
    return fade_edges(sat(x, 1.35), fout=0.10)


def make_b_wave(rng):
    n = n_of(1.30)
    x = np.zeros(n)
    t = np.arange(n) / SR
    # iron groan sliding down as the weight lets go
    f = 58.0 + 74.0 * np.exp(-t / 0.33)
    ph = 2.0 * np.pi * np.cumsum(f) / SR
    groan = sum(a * np.sin(ph * m + 0.7 * np.sin(2.0 * np.pi * 5.3 * t + m)) for m, a in ((1.0, 0.9), (2.02, 0.55), (3.05, 0.42), (4.1, 0.25), (6.2, 0.14)))
    x += normalize(groan, 1.0) * env_ad(n, 0.05, 0.30, 0.22) * 0.72
    x += falling_air(rng, n, 0.50, 150.0, 900.0, 0.22, 0.32)
    for i in range(5):   # chain links running out
        at = 0.03 + i * 0.062 + rng.uniform(0.0, 0.012)
        b = rng.uniform(520.0, 1050.0)
        add_at(x, partials(rng, 0.10, [b, b * 1.71, b * 2.63], [0.022, 0.015, 0.010], [0.5, 0.36, 0.2]), at, 0.55)
    return fade_edges(sat(x, 1.25), fout=0.14)


# ---------------------------------------------------------------- C - Chapa de Aço
def plate(rng, sec, lo, hi, count, tau, amp, wobble=0.0):
    """Many crowded modes: the noisy clang of a steel sheet; `wobble` bends the pitch as the sheet flexes."""
    n = n_of(sec)
    t = np.arange(n) / SR
    out = np.zeros(n)
    bend = 1.0 + wobble * np.exp(-t / 0.16) * np.sin(2.0 * np.pi * 9.0 * t)
    for i in range(count):
        f = lo * (hi / lo) ** ((i + rng.uniform(0.0, 1.0)) / count)
        d = tau * (lo / f) ** 0.45
        ph = 2.0 * np.pi * np.cumsum(f * bend) / SR + rng.uniform(0.0, 6.283)
        out += np.sin(ph) * env_ad(n, 0.0008, d) * rng.uniform(0.5, 1.0) * (lo / f) ** 0.22
    return normalize(out, 1.0) * amp


def make_c_crush(rng):
    x = np.zeros(n_of(0.90))
    add_at(x, noise_burst(rng, 0.05, 1200.0, 8000.0, 0.007, attack=0.0002, amp=0.7), 0.0)
    add_at(x, plate(rng, 0.85, 240.0, 5200.0, 34, 0.24, 0.85, wobble=0.012), 0.0)
    add_at(x, thud(0.30, 118.0, 55.0, 0.080, 0.90), 0.0)
    add_at(x, noise_burst(rng, 0.16, 500.0, 4200.0, 0.024, attack=0.0006, amp=0.7), 0.045)
    add_at(x, grains(rng, 0.45, 20, 0.06, 0.38, 800.0, 3800.0, decay_ms=(3.0, 8.0), boost_tail=0.2), 0.0, 0.62)
    return fade_edges(sat(x, 1.3), fout=0.10)


def make_c_wave(rng):
    n = n_of(1.20)
    x = np.zeros(n)
    t = np.arange(n) / SR
    # a big sheet shaken like stage thunder, swelling into the drop
    e = np.exp(-((t - 0.34) / 0.22) ** 2) * (0.62 + 0.38 * np.sin(2.0 * np.pi * (13.0 - 5.0 * t) * t))
    x += normalize(bp(rng.standard_normal(n), 170.0, 1500.0), 1.0) * e * 0.62
    add_at(x, plate(rng, 1.0, 150.0, 2600.0, 26, 0.34, 0.60, wobble=0.045), 0.10)
    x += falling_air(rng, n, 0.46, 800.0, 3600.0, 0.15, 0.24)
    return fade_edges(sat(x, 1.15), fout=0.14)


BUILDERS = {("a", "wave"): make_a_wave, ("a", "crush"): make_a_crush, ("b", "wave"): make_b_wave, ("b", "crush"): make_b_crush,
            ("c", "wave"): make_c_wave, ("c", "crush"): make_c_crush}


def main():
    os.makedirs(OUT, exist_ok=True)
    metrics = []
    for i, ((key, part), fn) in enumerate(BUILDERS.items()):
        x = fn(np.random.default_rng(20261221 + i))
        path = os.path.join(OUT, "%s_%s.wav" % (key, part))
        # same loudness for every option, so the pick is about the timbre: RMS 0.12, never above peak 0.85
        x = normalize(x, 1.0)
        write_wav(path, x, min(0.85, 0.12 / float(np.sqrt(np.mean(x * x)))))
        m = analyze(path)
        m.update({"option": key.upper(), "name": NAMES[key], "part": part})
        metrics.append(m)
        print("%s_%s  %.2f s  centroid %5d Hz  rms %.3f  <250Hz %4.1f%%  first %.3f last %.3f" % (
            key, part, m["dur"], m["centroid_hz"], m["rms"], m["pct_lt_250"], m["first_audible_s"], m["last_audible_s"]))
    with open(os.path.join(OUT, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump(metrics, fh, indent=1, ensure_ascii=False)


if __name__ == "__main__":
    main()
