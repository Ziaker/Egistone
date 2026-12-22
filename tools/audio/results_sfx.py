"""Three audition kits for the results posters (Egistone, 2026-12-22, scripts/ui/results_board.gd).

Creator: "criaremos sons novos [...] um dos sons que eu queria era dos pontos aumentando, inclusive mudando de cor apartir do
momento que passasse do recorde atual". New sound for every moment of the three screens:
  slam    - the god's portrait hits the poster              title   - the title ribbon tears open, 0.26 s
  star_1..3 - each star struck into gold, 0.34 s apart      freed   - the freed god's ribbon
  count_0..2 - one tick of the points, below the record     gold_0..2 - one tick above it (three takes each, pitched up as it climbs)
  pass    - the instant the number passes the record        record  - "Novo recorde!"
  coin    - the gold of the run counts up, 0.65 s           sand    - the sand heaps up, 1.7 s

  A  "Ouro e Papel"      what is on the poster: slapped card, torn paper, struck gold, coins.
  B  "Tambor e Sistro"   a temple procession: frame drum, darbuka, finger cymbals, sistrum.
  C  "Harpa do Nilo"     the harp of the matches: plucked strings, reed flute, small bells.

Synthesized from scratch, no samples, in A minor pentatonic like the matches and the music (tools/audio/duat_sfx.py). 44.1 kHz
mono 16 bit. Every part has the same loudness in the three kits, so the pick is about the timbre.
Writes docs/art-previews/resultados-sons-2026-12-22/audio/{a,b,c}_<part>.wav and metrics.json. Creator's pick
(2026-12-22): C, copied to assets/audio/duat/res_<part>.wav.
Run: python tools/audio/results_sfx.py
"""
import json
import os
import sys

import numpy as np
from scipy import signal

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from seal_sfx import (SR, ROOT, add_at, analyze, bp, env_ad, fade_edges, grains, hp, lp, n_of, noise_burst, normalize, read_wav, sat, thud, write_wav)

OUT = os.path.join(ROOT, "docs", "art-previews", "resultados-sons-2026-12-22", "audio")
NAMES = {"a": "Ouro e Papel", "b": "Tambor e Sistro", "c": "Harpa do Nilo"}
A2, D3, E3, A3, C4, D4, E4, G4, A4, C5, D5, E5, G5, A5, C6, D6, E6, G6, A6 = (
    110.0, 146.83, 164.81, 220.0, 261.63, 293.66, 329.63, 392.0, 440.0, 523.25, 587.33, 659.26, 783.99, 880.0, 1046.5, 1174.66, 1318.51, 1567.98, 1760.0)
BAR = [1.0, 2.756, 5.404, 8.933]                       # a struck bar of metal
COIN = [1.0, 1.483, 2.127, 2.894, 3.871]               # a small disc
SKIN = [1.0, 1.594, 2.136, 2.296, 2.653, 2.918]        # a round membrane


# ---------------------------------------------------------------- instruments
def modal(f, ratios, tau, amps=None, sec=None, damp=0.6, hit=0.0006):
    """A struck body: each partial dies sooner the higher it is."""
    sec = sec or min(tau * 6.0, 2.4)
    t = np.arange(n_of(sec)) / SR
    x = np.zeros(len(t))
    for i, r in enumerate(ratios):
        if f * r < SR * 0.42:
            a = amps[i] if amps else 1.0 / (1.0 + 0.9 * i)
            x += a * np.sin(2.0 * np.pi * f * r * t + 0.7 * i) * np.exp(-t / (tau / (1.0 + damp * (r - 1.0))))
    return x * (1.0 - np.exp(-t / hit))


def gold(f, tau, amp=1.0):
    """Struck gold: a bar with a slow beat between two close tones."""
    sec = min(tau * 6.0, 2.4)
    return normalize(modal(f, BAR, tau, sec=sec) + 0.45 * modal(f * 1.004, BAR[:2], tau * 0.9, sec=sec), amp)


def coin(rng, f, tau, amp=1.0):
    f *= rng.uniform(0.985, 1.015)
    return normalize(modal(f, COIN, tau, damp=0.35, hit=0.0003), amp)


def paper(rng, sec, lo, hi, amp=1.0, rough=0.7, up=0.0):
    """Tearing: fibres snap one after the other, thousands a second, and the pitch of the tear follows its speed."""
    n = n_of(sec)
    u = np.arange(n) / n
    snaps = (rng.random(n) < (900.0 + 2600.0 * u) / SR) * rng.standard_normal(n)
    x = rough * normalize(bp(snaps, lo, hi)) + (1.0 - rough) * normalize(bp(rng.standard_normal(n), lo, hi))
    if up > 0.0:
        x = x * (1.0 - u) + normalize(bp(snaps, lo * (1.0 + up), hi * (1.0 + up))) * u
    return normalize(x, amp)


def skin(rng, f, tau, amp=1.0, slap=0.3, bend=0.25):
    """A drum: the membrane's own modes, the pitch falls as the skin relaxes, the hand on top."""
    n = n_of(min(tau * 6.0, 1.2))
    t = np.arange(n) / SR
    x = np.zeros(n)
    for i, r in enumerate(SKIN):
        fr = f * r * (1.0 + bend * np.exp(-t / 0.018))
        x += np.sin(2.0 * np.pi * np.cumsum(fr) / SR + i) * np.exp(-t / (tau / (1.0 + 0.8 * i))) / (1.0 + 1.1 * i)
    x = normalize(x * (1.0 - np.exp(-t / 0.0009)))
    add_at(x, noise_burst(rng, 0.05, 900.0, 5200.0, 0.007, attack=0.0004, amp=slap), 0.0)
    return normalize(x, amp)


def zill(rng, f, tau, amp=1.0):
    """A pair of finger cymbals, never quite in tune with each other."""
    r = [1.0, 1.52, 2.03, 2.71, 3.35]
    n = n_of(min(tau * 5.0, 1.6))
    return normalize(modal(f, r, tau, sec=n / SR, damp=0.25) + 0.9 * modal(f * 1.013, r, tau * 0.9, sec=n / SR, damp=0.25), amp)


def sistrum(rng, sec, env, amp=1.0, rate=46.0):
    """Loose discs on the rods of a rattle: many tiny clinks, bunched by the shake."""
    x = np.zeros(n_of(sec + 0.15))
    t = 0.0
    while t < sec:
        g = env(t)
        if g > 0.02:
            add_at(x, modal(rng.uniform(2900.0, 5600.0), [1.0, 1.41, 1.93], rng.uniform(0.012, 0.032), sec=0.14, damp=0.2) * rng.uniform(0.35, 1.0), t, g)
        t += rng.exponential(1.0 / (rate * 2.6))
    return normalize(x, amp)


def harp(rng, f, sec=1.0, bright=0.5, damp=0.0, amp=1.0):
    """Karplus-Strong, the same string as the matches. damp > 0: the hand rests on it."""
    n = int(SR / f - 0.2)
    m = min(0.8, SR / f - n)                            # the rest of the period, so that high strings stay in tune
    b = lp(np.tile(rng.uniform(-1, 1, n), 3), 1800.0 + 6000.0 * bright)[n:2 * n]
    exc = np.zeros(n_of(sec))
    exc[:n] = b - b.mean()
    a = np.zeros(n + 2)
    a[0] = 1.0
    a[n], a[n + 1] = -0.9965 * (1.0 - m), -0.9965 * m
    x = signal.lfilter([1.0], a, exc)
    t = np.arange(len(x)) / SR
    if damp > 0.0:
        x *= np.exp(-t / damp)
    x += 0.12 * np.sin(2.0 * np.pi * 180.0 * t) * np.exp(-t / 0.04) * np.max(np.abs(x))
    return normalize(x, amp)


def ney(rng, f, sec, amp=1.0, attack=0.05):
    """A reed flute: breath first, then the tone with a slow tremble."""
    n = n_of(sec)
    t = np.arange(n) / SR
    ph = 2.0 * np.pi * np.cumsum(f * (1.0 + 0.004 * np.sin(2.0 * np.pi * 5.2 * t) * np.minimum(1.0, t / 0.3) - 0.03 * np.exp(-t / 0.03))) / SR
    e = np.minimum(1.0, t / attack) * np.minimum(1.0, (sec - t) / (sec * 0.45))
    x = np.sin(ph) + 0.32 * np.sin(2 * ph) + 0.16 * np.sin(3 * ph)
    air = normalize(bp(rng.standard_normal(n), f * 0.9, f * 5.0)) * (0.22 + 0.5 * np.exp(-t / 0.05))
    return normalize((x * 0.8 + air) * e, amp)


def bell(f, tau, amp=1.0):
    return normalize(modal(f, [1.0, 2.01, 3.0, 4.17, 5.43], tau), amp)


def room(rng, x, wet=0.12, tau=0.16):
    """A small stone room round it."""
    ir = lp(hp(rng.standard_normal(n_of(tau * 4.0)) * np.exp(-np.arange(n_of(tau * 4.0)) / SR / tau), 250.0), 5200.0)
    ir /= np.sqrt(np.sum(ir ** 2))
    return x + wet * signal.fftconvolve(x, ir)[:len(x)]


def silence(sec):
    return np.zeros(n_of(sec))


# ---------------------------------------------------------------- the moments
def slam(rng, k):
    x = silence(0.75)
    if k == "a":
        add_at(x, thud(0.35, 175.0, 66.0, 0.060, 0.62), 0.0)
        add_at(x, modal(430.0, [1.0, 1.52, 2.31], 0.035, sec=0.2), 0.0, 0.55)                                 # the board under the card
        add_at(x, noise_burst(rng, 0.12, 350.0, 4200.0, 0.022, attack=0.0004, amp=1.0), 0.0)
        flap = paper(rng, 0.34, 700.0, 4200.0, 0.45) * np.exp(-np.arange(n_of(0.34)) / SR / 0.10)
        add_at(x, flap * (0.55 + 0.45 * np.sin(2.0 * np.pi * 31.0 * np.arange(len(flap)) / SR)), 0.02)       # the card trembles
    elif k == "b":
        add_at(x, skin(rng, 98.0, 0.13, 0.75, slap=0.6), 0.0)
        add_at(x, skin(rng, 330.0, 0.045, 0.75, slap=0.7), 0.003)
        add_at(x, noise_burst(rng, 0.25, 500.0, 2600.0, 0.055, attack=0.002, amp=0.32), 0.006)                # the snare string of a bendir
    else:
        for i, f in enumerate([A2, E3, A3]):
            add_at(x, harp(rng, f, 0.75, 0.35, damp=0.24, amp=[1.0, 0.6, 0.5][i]), 0.006 * i)
        add_at(x, thud(0.35, 130.0, 55.0, 0.085, 0.9), 0.0)
        add_at(x, noise_burst(rng, 0.05, 500.0, 2500.0, 0.009, attack=0.0005, amp=0.35), 0.0)
    return fade_edges(sat(room(rng, x, 0.10), 1.2), fout=0.08)


def title(rng, k):
    x = silence(0.50)
    if k == "a":
        n = n_of(0.27)
        u = np.arange(n) / n
        add_at(x, paper(rng, 0.27, 900.0, 5200.0, 1.0, 0.8, up=0.7) * (0.35 + 0.65 * u) * np.minimum(1.0, (1.0 - u) * 9.0), 0.0)
        add_at(x, noise_burst(rng, 0.07, 1200.0, 6500.0, 0.010, attack=0.0004, amp=0.7), 0.262)               # the last fibre
    elif k == "b":
        add_at(x, sistrum(rng, 0.30, lambda t: 0.2 + 0.8 * (t / 0.26) ** 2 if t < 0.27 else 0.25, 1.0), 0.0)
        add_at(x, skin(rng, 330.0, 0.030, 0.35, slap=0.5), 0.26)
    else:
        for i, f in enumerate([A3, C4, E4, G4, A4]):
            add_at(x, harp(rng, f, 0.40, 0.5, damp=0.12, amp=0.45 + 0.12 * i), 0.055 * i)
        add_at(x, normalize(bp(rng.standard_normal(n_of(0.30)), 900.0, 4000.0)) * np.sin(np.pi * np.arange(n_of(0.30)) / n_of(0.30)) ** 2 * 0.14, 0.0)
    return fade_edges(room(rng, x, 0.08), fout=0.06)


def star(rng, k, i):
    x = silence(1.15 + 0.15 * i)
    if k == "a":
        f = [A5, C6, E6][i]
        add_at(x, noise_burst(rng, 0.03, 1500.0, 7000.0, 0.004, attack=0.0002, amp=0.55), 0.0)                # the hammer
        add_at(x, thud(0.14, 260.0, 130.0, 0.028, 0.6), 0.0)
        add_at(x, gold(f, 0.26 + 0.07 * i, 0.9), 0.0)
        add_at(x, gold(f * 2.0, 0.12 + 0.04 * i, 0.30), 0.002)
        for j in range(3 * i):
            add_at(x, coin(rng, rng.uniform(3200.0, 5200.0), 0.03, 0.12), rng.uniform(0.05, 0.30))            # filings
    elif k == "b":
        add_at(x, skin(rng, [A2, D3, 196.0][i], 0.13, 1.0, slap=0.45), 0.0)
        add_at(x, zill(rng, [2093.0, 2349.0, 2794.0][i], 0.20 + 0.08 * i, 0.42), 0.0)
        if i == 2:
            add_at(x, sistrum(rng, 0.45, lambda t: np.exp(-t / 0.16), 0.35), 0.01)
            add_at(x, skin(rng, 392.0, 0.030, 0.4, slap=0.6), 0.11)
    else:
        lo, hi = [(A3, E4), (C4, G4), (E4, C5)][i]
        for j, f in enumerate([lo, hi, hi * 2.0]):
            add_at(x, harp(rng, f, 1.15, 0.6, damp=0.42, amp=[0.8, 0.8, 0.55][j]), 0.014 * j)
        add_at(x, bell([A5, C6, E6][i], 0.30 + 0.08 * i, 0.42), 0.02)
    return fade_edges(sat(room(rng, x, 0.12), 1.1), fout=0.15)


def freed(rng, k):
    x = silence(1.45)
    if k == "a":
        add_at(x, paper(rng, 0.13, 1100.0, 5600.0, 0.35, up=0.5), 0.0)
        for at, f, a in [(0.06, E5, 0.7), (0.19, A5, 0.8), (0.32, E6, 0.9)]:
            add_at(x, gold(f, 0.34, a), at)
    elif k == "b":
        for at, f in [(0.0, 98.0), (0.16, 131.0), (0.32, 98.0)]:
            add_at(x, skin(rng, f, 0.13, 0.85, slap=0.4), at)
        add_at(x, skin(rng, 370.0, 0.028, 0.5, slap=0.7), 0.24)
        for at in (0.0, 0.32):
            add_at(x, zill(rng, 2349.0, 0.32, 0.40), at)
        add_at(x, sistrum(rng, 0.55, lambda t: np.exp(-t / 0.20), 0.35), 0.33)
    else:
        for at, chord in [(0.0, [G4 * 0.5, D4, G4]), (0.24, [A3, E4, A4, E5])]:                               # it opens and comes home: the god is free
            for j, f in enumerate(chord):
                add_at(x, harp(rng, f, 1.15, 0.55, damp=0.45, amp=0.6), at + 0.018 * j)
        add_at(x, ney(rng, A5, 0.75, 0.32), 0.26)
        add_at(x, bell(E6, 0.40, 0.35), 0.30)
    return fade_edges(sat(room(rng, x, 0.14), 1.1), fout=0.2)


def count(rng, k, i):
    """One tick below the record: dry and dull, it is only a number going up."""
    x = silence(0.13)
    if k == "a":
        add_at(x, noise_burst(rng, 0.05, 1100.0, 3800.0, 0.0065, attack=0.0004, amp=0.7), 0.0)                # a card flicked with the thumb
        add_at(x, modal(A4 * [1.0, 1.006, 0.995][i], [1.0, 2.3], 0.020, [1.0, 0.35], sec=0.12), 0.0, 0.8)
    elif k == "b":
        add_at(x, skin(rng, A3 * 1.5 * [1.0, 1.01, 0.99][i], 0.024, 1.0, slap=[0.5, 0.4, 0.6][i], bend=0.12), 0.0)
    else:
        add_at(x, harp(rng, A3 * 2.0, 0.13, 0.25, damp=0.030, amp=1.0), 0.0)
    return fade_edges(x, fin=0.0004, fout=0.03)


def gold_tick(rng, k, i):
    """The same tick above the record: now it is made of gold."""
    x = silence(0.34)
    if k == "a":
        add_at(x, coin(rng, A5, 0.075, 0.9), 0.0)
        add_at(x, coin(rng, A6, 0.045, 0.45), 0.004 + 0.004 * i)
        add_at(x, noise_burst(rng, 0.02, 3000.0, 9000.0, 0.003, attack=0.0002, amp=0.3), 0.0)
    elif k == "b":
        add_at(x, skin(rng, A3 * 1.5, 0.022, 0.65, slap=0.5, bend=0.12), 0.0)
        add_at(x, zill(rng, [1760.0, 1772.0, 1751.0][i], 0.070, 0.55), 0.001)
        add_at(x, sistrum(rng, 0.06, lambda t: np.exp(-t / 0.03), 0.30), 0.004)
    else:
        add_at(x, harp(rng, A4, 0.34, 0.75, damp=0.11, amp=0.8), 0.0)
        add_at(x, bell(A5, 0.085, 0.55), 0.001)
    return fade_edges(x, fin=0.0004, fout=0.06)


def passes(rng, k):
    """The number goes past the record: a short lift, the gold ticks follow it."""
    x = silence(0.70)
    if k == "a":
        t = np.arange(n_of(0.30)) / SR                                                                          # a coin flipped off the thumb
        add_at(x, noise_burst(rng, 0.02, 2500.0, 8000.0, 0.003, attack=0.0002, amp=0.5), 0.0)
        ring = np.sin(2.0 * np.pi * np.cumsum(E6 * (1.0 + 0.10 * t / 0.3)) / SR) * np.exp(-t / 0.12) * (0.55 + 0.45 * np.sin(2.0 * np.pi * (24.0 + 30.0 * t) * t))
        add_at(x, ring, 0.0, 0.8)
        add_at(x, gold(A5, 0.20, 0.7), 0.0)
    elif k == "b":
        add_at(x, skin(rng, 370.0, 0.026, 0.55, slap=0.8), 0.0)                                                 # a flam
        add_at(x, skin(rng, 104.0, 0.13, 0.9, slap=0.4), 0.034)
        add_at(x, zill(rng, 2637.0, 0.22, 0.5), 0.034)
    else:
        for i, f in enumerate([E4, A4, C5, E5]):
            add_at(x, harp(rng, f, 0.60, 0.7, damp=0.20, amp=0.7), 0.020 * i)
        add_at(x, bell(E6, 0.22, 0.45), 0.05)
    return fade_edges(sat(room(rng, x, 0.10), 1.1), fout=0.12)


def record(rng, k):
    x = silence(2.1)
    add_at(x, thud(0.55, 120.0, 46.0, 0.13, {"a": 0.8, "b": 0.7, "c": 0.7}[k]), 0.0)
    if k == "a":
        for i, f in enumerate([A4, E5, A5, D6, E6]):                                                          # open, no third: the music under it is in A minor
            add_at(x, gold(f, 0.50 - 0.04 * i, [0.8, 0.6, 0.65, 0.45, 0.40][i]), 0.012 * i)
        add_at(x, noise_burst(rng, 0.10, 600.0, 6000.0, 0.014, attack=0.0004, amp=0.6), 0.0)
        for i in range(26):                                                                                    # and it rains coins
            u = rng.random() ** 0.8
            add_at(x, coin(rng, rng.choice([2093.0, 2637.0, 3136.0, 3520.0]), 0.05, 0.34 * (1.0 - 0.75 * u)), 0.12 + 1.0 * u)
    elif k == "b":
        for at, f, a in [(0.0, 82.0, 1.0), (0.20, 131.0, 0.6), (0.30, 131.0, 0.65), (0.40, 82.0, 1.0)]:
            add_at(x, skin(rng, f, 0.16, a, slap=0.5), at)
        for at in (0.10, 0.25, 0.35):
            add_at(x, skin(rng, 370.0, 0.026, 0.45, slap=0.8), at)
        for at, a in [(0.0, 0.5), (0.40, 0.6)]:
            add_at(x, zill(rng, 2349.0, 0.40, a), at)
        add_at(x, sistrum(rng, 1.25, lambda t: (0.55 + 0.45 * np.cos(2.0 * np.pi * t / 0.20) ** 2) * np.exp(-max(0.0, t - 0.45) / 0.28), 0.5), 0.0)
    else:
        for i, f in enumerate([A3, E4, A4, D5, E5, A5]):
            add_at(x, harp(rng, f, 2.0, 0.7, damp=0.75, amp=0.62), 0.016 * i)
        for i, f in enumerate([A4, D5, E5, A5, D6, E6]):                                    # and the run answers it
            add_at(x, harp(rng, f, 0.9, 0.7, damp=0.30, amp=0.40), 0.30 + 0.052 * i)
        add_at(x, ney(rng, E5, 1.35, 0.42), 0.06)
        add_at(x, bell(A6, 0.55, 0.32), 0.62)
    return fade_edges(sat(room(rng, x, 0.16, 0.24), 1.2), fout=0.35)


def coins(rng, k):
    """The gold of the run pours in while its number counts, 0.65 s."""
    x = silence(1.15)
    at = 0.65 * np.linspace(0.0, 1.0, 9) ** 0.85
    for i, a in enumerate(at):
        last = i == len(at) - 1
        if k == "a":
            add_at(x, coin(rng, [2093.0, 2349.0, 2637.0][i % 3], 0.16 if last else 0.045, 0.9 if last else rng.uniform(0.35, 0.6)), a)
        elif k == "b":
            add_at(x, sistrum(rng, 0.05, lambda t: np.exp(-t / 0.02), 0.5), a)
            add_at(x, zill(rng, 2637.0 if last else 2349.0, 0.22 if last else 0.035, 0.8 if last else 0.4), a)
        else:
            f = [A5, C6, D6, E6, G6, E6, G6, G6, A6][i]
            add_at(x, harp(rng, f * 0.5, 0.45, 0.8, damp=0.10, amp=0.5), a)
            add_at(x, bell(f, 0.30 if last else 0.06, 0.8 if last else 0.35), a)
    return fade_edges(room(rng, x, 0.10), fout=0.15)


def sand(rng, k):
    sec = 2.2
    n = n_of(sec)
    t = np.arange(n) / SR
    env = np.minimum(1.0, t / 0.35) * np.where(t < 1.35, 1.0, np.exp(-(t - 1.35) / 0.24))
    gust = 0.75 + 0.25 * np.sin(2.0 * np.pi * 1.7 * t + 0.6)
    x = silence(sec)
    if k == "a":
        x += normalize(bp(rng.standard_normal(n), 900.0, 5200.0)) * env * gust * 0.55
        x += grains(rng, sec, 190, 0.05, 1.75, 1200.0, 5200.0, (2.0, 6.0), 0.3) * 0.5
        x += normalize(lp(rng.standard_normal(n), 170.0)) * env * 0.30
    elif k == "b":                                                                                             # a rainstick turned over
        for i in range(520):
            u = rng.beta(1.6, 1.9)
            add_at(x, modal(rng.uniform(1500.0, 4300.0), [1.0, 1.7], rng.uniform(0.004, 0.011), sec=0.05) * rng.uniform(0.2, 1.0), u * 1.85, 0.5)
        x = normalize(x) + normalize(bp(rng.standard_normal(n), 1500.0, 5000.0)) * env * 0.10
        for at, a in [(0.0, 0.55), (0.62, 0.42), (1.24, 0.32)]:
            add_at(x, skin(rng, 73.0, 0.20, a, slap=0.1), at)
    else:
        x += normalize(bp(rng.standard_normal(n), 700.0, 3600.0)) * env * gust * 0.26
        for i, f in enumerate([A4, G4, E4, D4, C4, A3]):                                                      # the harp goes down with it
            add_at(x, harp(rng, f, 1.1, 0.35, damp=0.40, amp=0.62 - 0.05 * i), 0.24 * i)
        add_at(x, ney(rng, E4, 1.7, 0.26, attack=0.25), 0.1)
    return fade_edges(sat(room(rng, x, 0.12, 0.22), 1.1), fout=0.3)


PARTS = {"slam": (slam, -17.0), "title": (title, -26.0), "star_1": (lambda r, k: star(r, k, 0), -21.0), "star_2": (lambda r, k: star(r, k, 1), -20.0),
         "star_3": (lambda r, k: star(r, k, 2), -18.5), "freed": (freed, -20.0),
         "count_0": (lambda r, k: count(r, k, 0), -22.5), "count_1": (lambda r, k: count(r, k, 1), -22.5), "count_2": (lambda r, k: count(r, k, 2), -22.5),
         "gold_0": (lambda r, k: gold_tick(r, k, 0), -20.5), "gold_1": (lambda r, k: gold_tick(r, k, 1), -20.5), "gold_2": (lambda r, k: gold_tick(r, k, 2), -20.5),
         "pass": (passes, -18.0), "record": (record, -15.0), "coin": (coins, -24.0), "sand": (sand, -27.0)}
# K-weighting of ITU-R BS.1770 at 48 kHz, redone for 44.1 kHz
_SHELF = ([1.5308412300498355, -2.6509799951536985, 1.1690790799210682], [1.0, -1.6636551132560204, 0.7125954280732254])
_HIGH = ([1.0, -2.0, 1.0], [1.0, -1.9891696736297957, 0.9891990357870394])


def loudness(x):
    """The loudest 100 ms, in LUFS: how strong the ear takes a short sound."""
    y = signal.lfilter(*_HIGH, signal.lfilter(*_SHELF, x)) ** 2
    w = n_of(0.1)
    y = np.pad(y, (w, w))
    c = np.cumsum(y)
    return -0.691 + 10.0 * np.log10(max(1e-12, float(np.max(c[w:] - c[:-w])) / w))


def main():
    os.makedirs(OUT, exist_ok=True)
    metrics = []
    for i, k in enumerate("abc"):
        for j, (part, (fn, target)) in enumerate(PARTS.items()):
            x = normalize(fn(np.random.default_rng(20261222 + i * 100 + j), k), 1.0)
            peak = min(0.89, 10.0 ** ((target - loudness(x)) / 20.0))
            path = os.path.join(OUT, "%s_%s.wav" % (k, part))
            write_wav(path, x, peak)
            m = analyze(path)
            m.update({"option": k.upper(), "name": NAMES[k], "part": part, "lufs": round(loudness(x * peak), 1), "target": target})
            metrics.append(m)
            print("%s_%-8s %.2f s  centroid %5d Hz  %.1f LUFS (%.1f)  peak %.2f  <250Hz %4.1f%%" % (k, part, m["dur"], m["centroid_hz"], m["lufs"], target, m["peak"], m["pct_lt_250"]))
    for part in PARTS:                                  # what is left of it on a phone speaker, nothing under 350 Hz
        print("%-8s phone:" % part, "  ".join("%s %+.1f" % (k, loudness(hp(read_wav(os.path.join(OUT, "%s_%s.wav" % (k, part)))[1], 350.0, 4)) - PARTS[part][1]) for k in "abc"))
    with open(os.path.join(OUT, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump(metrics, fh, indent=1, ensure_ascii=False)


if __name__ == "__main__":
    main()
