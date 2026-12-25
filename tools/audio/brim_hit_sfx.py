"""Three audition sounds for a stone hitting the frieze at the top of the tower (Egistone, 2026-12-24).

Creator: "faz ter um feedback quando o bloco colide no topo, um shaking e até um som caracteristico".

  A  "Lintel"              stone against stone: a dry clack, the short body of a heavy slab, a rebound and gravel running down.
  B  "Laje que Ressoa"     a struck slab that goes on ringing low, two close tones beating against each other as a warning.
  C  "Tambor da Serpente"  a frame drum and, right after it, a hiss of sand that swells and dies: Apep answers the hit.

Synthesized from scratch (no samples) with the helpers of seal_sfx.py, 44.1 kHz mono 16-bit, the same loudness for the three. The middle of the
range carries each one, because the speaker of a phone does not play the low end.
Writes docs/art-previews/batida-topo-2026-12-24/audio/{a,b,c}.wav.   python tools/audio/brim_hit_sfx.py
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from seal_sfx import SR, ROOT, add_at, analyze, bp, env_ad, fade_edges, grains, n_of, noise_burst, normalize, partials, sat, thud, write_wav  # noqa: E402

OUT = os.path.join(ROOT, "docs", "art-previews", "batida-topo-2026-12-24", "audio")


def slab(rng, amp, low=1.0):
    """The short, inharmonic body of a thick stone."""
    return normalize(partials(rng, 0.5, [212.0 * low, 487.0 * low, 905.0 * low, 1432.0 * low, 2210.0 * low], [0.100, 0.070, 0.045, 0.028, 0.016], [0.9, 1.0, 0.7, 0.45, 0.3], attack=0.0005), 1.0) * amp


def lintel(rng):
    x = np.zeros(n_of(0.95))
    for at, a, low in ((0.0, 1.0, 1.0), (0.082, 0.34, 1.12)):           # the hit and its rebound
        add_at(x, noise_burst(rng, 0.04, 900.0, 5200.0, 0.006, attack=0.0002, amp=0.85 * a), at)
        add_at(x, slab(rng, 0.85 * a, low), at)
        add_at(x, thud(0.35, 135.0, 52.0, 0.085, 0.95 * a), at)
    add_at(x, noise_burst(rng, 0.20, 260.0, 1500.0, 0.045, attack=0.001, amp=0.5), 0.004)
    add_at(x, grains(rng, 0.85, 34, 0.10, 0.74, 700.0, 3400.0, decay_ms=(3.0, 10.0), amp_pow=1.2, boost_tail=0.35), 0.0, 0.42)
    return fade_edges(sat(x, 1.35), fout=0.12)


def ressoa(rng):
    n = n_of(1.25)
    x = np.zeros(n)
    t = np.arange(n) / SR
    add_at(x, noise_burst(rng, 0.03, 1100.0, 6000.0, 0.005, attack=0.0002, amp=0.7), 0.0)
    add_at(x, thud(0.40, 120.0, 55.0, 0.10, 0.75), 0.0)
    ring = np.zeros(n)
    for f, d, a in ((165.0, 0.40, 0.45), (329.6, 0.40, 1.0), (349.2, 0.34, 0.70), (607.0, 0.26, 0.85), (930.0, 0.17, 0.70), (1490.0, 0.09, 0.50), (2350.0, 0.045, 0.35)):      # E4 against F4: they beat 20 times a second
        ring += a * np.sin(2.0 * np.pi * f * t + rng.uniform(0.0, 6.28)) * env_ad(n, 0.0012, d)
    x += normalize(ring, 1.0) * 0.85
    add_at(x, grains(rng, 0.6, 10, 0.12, 0.5, 900.0, 3000.0, decay_ms=(3.0, 8.0)), 0.0, 0.22)
    return fade_edges(sat(x, 1.2), fout=0.25)


def serpente(rng):
    n = n_of(1.10)
    x = np.zeros(n)
    t = np.arange(n) / SR
    f = 98.0 * (1.0 + 0.22 * np.exp(-t / 0.03))                         # the skin is tight at the hit and drops into its note
    ph = 2.0 * np.pi * np.cumsum(f) / SR
    drum = sum(a * np.sin(ph * m) * env_ad(n, 0.0012, d) for m, a, d in ((1.0, 1.0, 0.17), (1.594, 0.8, 0.12), (2.136, 0.6, 0.09), (2.653, 0.5, 0.07), (3.60, 0.38, 0.045), (5.13, 0.25, 0.03)))
    x += normalize(drum, 1.0) * 1.0
    add_at(x, noise_burst(rng, 0.05, 500.0, 3600.0, 0.010, attack=0.0003, amp=0.65), 0.0)
    swell = np.exp(-((t - 0.30) / 0.11) ** 2) * (t < 0.30) + np.exp(-(t - 0.30) / 0.19) * (t >= 0.30)
    beat = 0.62 + 0.38 * np.sin(2.0 * np.pi * (31.0 - 9.0 * t) * t)      # the scales rubbing
    x += normalize(bp(rng.standard_normal(n), 2600.0, 7800.0), 1.0) * swell * beat * 0.42
    return fade_edges(sat(x, 1.25), fout=0.16)


if __name__ == "__main__":
    for i, (k, fn) in enumerate((("a", lintel), ("b", ressoa), ("c", serpente))):
        x = normalize(fn(np.random.default_rng(20261224 + i)), 1.0)
        head = x[: n_of(0.30)]
        write_wav(os.path.join(OUT, k + ".wav"), x, min(0.88, 0.20 / float(np.sqrt(np.mean(head * head)))))      # the same loudness in the hit itself
        m = analyze(os.path.join(OUT, k + ".wav"))
        print(k, {q: (round(v, 3) if isinstance(v, float) else v) for q, v in m.items()})
