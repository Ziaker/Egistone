"""Three audition kits for Set, the drummer (Egistone, 2026-12-24): his four spells and his four curses as a boss (GDD 6.2, 8.4).

  A  "Couro e Madeira"     one barrel drum close to the ear: skin, wood, rope. Dry and short.
  B  "Trovao do Deserto"   the giant drum of the god of storms: deep skins, thunder rolling behind, air pushed by the hit.
  C  "Festa do Tambor"     a street band: darbuka, claps, sistrum and finger cymbals, with quick fills between the hits.

The five breaks of spell 2 follow the five looks of scripts/fx/set_drum_fx.gd (pele, areia, onda, eco, aros). The taps of spell 4
climb the A minor pentatonic of the matches (tools/audio/duat_sfx.py). Synthesized from scratch, no samples. 44.1 kHz mono 16 bit.
Every part has the same loudness in the three kits, so the pick is about the timbre.
Writes docs/art-previews/sons-set-2026-12-24/audio/{a,b,c}_<part>.wav, {a,b,c}_cena.wav (the parts in a row over the game's own
calm music and match notes) and metrics.json. Run: python tools/audio/set_sfx.py
"""
import json
import os
import sys
from concurrent.futures import ProcessPoolExecutor

import numpy as np
from scipy import signal

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from seal_sfx import SR, ROOT, add_at, bp, fade_edges, grains, hp, lp, n_of, noise_burst, normalize, read_wav, sat, thud, write_wav
from results_sfx import loudness, modal, paper, room, silence, sistrum, skin, zill

OUT = os.path.join(ROOT, "docs", "art-previews", "sons-set-2026-12-24", "audio")
NAMES = {"a": "Couro e Madeira", "b": "Trovão do Deserto", "c": "Festa do Tambor"}
WOOD = [1.0, 2.57, 4.95, 7.9]                                   # a stave struck across the grain
CLIMB = [220.0, 261.63, 293.66, 329.63, 392.0]                  # A3 C4 D4 E4 G4
PHONE = -7.0
BEAT = 1.04                                                     # s between two moments of spell 4 (scripts/modes/rhythm_game.gd)


# ---------------------------------------------------------------- the three bands
def wood(rng, f, amp=1.0, tau=0.028):
    x = modal(f, WOOD, tau, [1.0, 0.55, 0.3, 0.12], sec=0.22, damp=0.45, hit=0.0003)
    add_at(x, noise_burst(rng, 0.02, 1500.0, 6500.0, 0.0025, attack=0.0002, amp=0.4), 0.0)
    return normalize(x, amp)


def clap(rng, amp=1.0):
    x = silence(0.18)
    for at in (0.0, 0.009, 0.017):
        add_at(x, noise_burst(rng, 0.14, 900.0, 3800.0, 0.006 if at < 0.017 else 0.030, attack=0.0004, amp=1.0), at + rng.uniform(0, 0.002))
    return normalize(x, amp)


def thunder(rng, sec, amp=1.0, tau=0.35):
    """Thunder far away: brown noise whose lumps arrive at different times."""
    n = n_of(sec)
    t = np.arange(n) / SR
    lumps = np.interp(t, np.linspace(0, sec, 14), rng.uniform(0.25, 1.0, 14))
    low = normalize(bp(rng.standard_normal(n), 45.0, 210.0)) + 0.55 * normalize(bp(rng.standard_normal(n), 210.0, 900.0))
    return normalize(low * lumps * np.minimum(1.0, t / 0.02) * np.exp(-t / tau), amp)


def low(rng, k, amp=1.0, f=1.0):
    """The heavy hit of the band."""
    if k == "a":
        x = silence(0.55)
        add_at(x, skin(rng, 104.0 * f, 0.11, 1.0, slap=0.42), 0.0)
        add_at(x, wood(rng, 410.0 * f, 0.30), 0.001)             # the barrel answers
    elif k == "b":
        x = silence(1.10)
        add_at(x, skin(rng, 66.0 * f, 0.24, 1.0, slap=0.30, bend=0.45), 0.0)
        add_at(x, skin(rng, 176.0 * f, 0.085, 0.55, slap=0.35, bend=0.3), 0.002)
        add_at(x, thunder(rng, 0.95, 0.30, 0.26), 0.035)
    else:
        x = silence(0.50)
        add_at(x, skin(rng, 158.0 * f, 0.075, 0.85, slap=0.5, bend=0.35), 0.0)
        add_at(x, clap(rng, 0.75), 0.003)
        add_at(x, sistrum(rng, 0.20, lambda t: np.exp(-t / 0.07), 0.45), 0.004)
        for at, a in ((0.075, 0.42), (0.125, 0.55)):             # dum-te-tek: the fingers fill the gap
            add_at(x, skin(rng, 392.0 * f, 0.024, a, slap=0.9, bend=0.12), at)
    return normalize(x, amp)


def high(rng, k, amp=1.0, f=1.0):
    """The light hit: rim, small skin, finger."""
    if k == "a":
        return wood(rng, 760.0 * f, amp)
    if k == "b":
        return skin(rng, 205.0 * f, 0.050, amp, slap=0.6, bend=0.3)
    x = skin(rng, 372.0 * f, 0.026, 1.0, slap=0.85, bend=0.15)
    add_at(x, zill(rng, 2349.0 * f, 0.030, 0.22), 0.0)
    return normalize(x, amp)


def tuned(rng, k, f, amp=1.0, long=1.0):
    """A hit with a note one can sing: spell 4 and the order curse."""
    x = silence(0.85 * long)
    if k == "a":                                                 # a log drum: slit wood, round note
        add_at(x, modal(f, [1.0, 2.0, 4.02], 0.15 * long, [1.0, 0.35, 0.18], sec=0.8 * long, damp=0.8), 0.0, 1.0)
        add_at(x, wood(rng, f * 3.0, 0.35, 0.015), 0.0)
    elif k == "b":                                               # a kettle: the skin sings over a bowl of air
        add_at(x, modal(f, [0.5, 1.0, 1.5, 1.99, 2.44], 0.24 * long, [0.55, 1.0, 0.55, 0.32, 0.2], sec=0.85 * long, damp=0.5, hit=0.002), 0.0, 1.0)
        add_at(x, noise_burst(rng, 0.05, 500.0, 2600.0, 0.008, attack=0.0005, amp=0.55), 0.0)
    else:                                                        # darbuka tuned to the note, a small cymbal on top
        add_at(x, skin(rng, f, 0.12 * long, 0.9, slap=0.35, bend=0.05), 0.0)
        add_at(x, zill(rng, f * 8.0 if f < 300 else f * 4.0, 0.12 * long, 0.38), 0.001)
    return normalize(x, amp)


def roll(rng, k, sec, n, up=True, amp=1.0, f0=0.9, f1=1.25):
    x = silence(sec + 0.35)
    for i in range(n):
        u = i / max(1, n - 1)
        add_at(x, high(rng, k, 1.0, f0 + (f1 - f0) * u), sec * u ** (0.8 if up else 1.25), (0.3 + 0.7 * u) if up else (1.0 - 0.75 * u))
    return normalize(x, amp)


def air(rng, sec, lo, hi, peak=0.4, amp=1.0):
    """The ring of sound going through the board."""
    n = n_of(sec)
    u = np.arange(n) / n
    e = np.where(u < peak, (u / peak) ** 2, ((1 - u) / (1 - peak)) ** 1.6)
    a, b = normalize(bp(rng.standard_normal(n), lo, lo * 2.4)), normalize(bp(rng.standard_normal(n), hi, hi * 2.0))
    return normalize((a * (1 - u) + b * u) * e, amp)


def done(rng, x, k, wet=1.0, fout=0.08):
    w = {"a": 0.07, "b": 0.20, "c": 0.11}[k] * wet
    return fade_edges(sat(room(rng, x, w, {"a": 0.10, "b": 0.30, "c": 0.15}[k]), 1.15), fin=0.0005, fout=fout)


# ---------------------------------------------------------------- spell 1
def copy_hit(rng, k):
    x = silence(1.0 if k == "b" else 0.7)
    add_at(x, low(rng, k, 1.0), 0.0)
    add_at(x, air(rng, 0.42, 420.0, 2200.0, 0.25, 0.22), 0.02)
    return done(rng, x, k, fout=0.15)


def copy_turn(rng, k):
    """Four blocks answer the beat, one a hair after the other."""
    x = silence(0.75)
    for i, f in enumerate([0.92, 1.0, 1.1, 1.24]):
        add_at(x, high(rng, k, 0.8, f), 0.055 * i)
    if k == "c":
        add_at(x, sistrum(rng, 0.25, lambda t: np.exp(-t / 0.09), 0.35), 0.17)
    return done(rng, x, k)


# ---------------------------------------------------------------- spell 2
def drum_on(rng, k):
    x = silence(1.5 if k == "b" else 1.15)
    add_at(x, roll(rng, k, 0.48, {"a": 9, "b": 6, "c": 11}[k], True, 0.7), 0.0)
    add_at(x, low(rng, k, 1.0), 0.54)
    if k == "c":
        add_at(x, zill(rng, 2349.0, 0.28, 0.35), 0.54)
    return done(rng, x, k, fout=0.2)


def b_pele(rng, k):
    """The skin bulges and bursts."""
    x = silence(0.85)
    add_at(x, air(rng, 0.20, 160.0, 700.0, 0.95, 0.35), 0.0)
    add_at(x, low(rng, k, 1.0, 1.12), 0.20)
    add_at(x, paper(rng, 0.20, 700.0, 4600.0, 0.55, 0.8, up=0.4) * np.linspace(1, 0, n_of(0.20)) ** 0.7, 0.205)
    return done(rng, x, k)


def b_areia(rng, k):
    """Sand dancing on a beaten skin: three soft hits, the grains jump at each."""
    x = silence(0.85)
    for at, a in ((0.0, 0.8), (0.13, 0.65), (0.26, 0.9)):
        add_at(x, high(rng, k, a * 0.75, 0.8), at)
        add_at(x, grains(rng, 0.30, 46, 0.0, 0.17, 1800.0, 6200.0, (1.5, 5.0), 1.2), at + 0.008, 0.45 * a)
    return done(rng, x, k)


def b_onda(rng, k):
    """Seven bars rise and fall: a run up and down."""
    x = silence(0.9)
    for i, f in enumerate([220.0, 293.66, 392.0, 440.0, 392.0, 293.66, 220.0]):
        add_at(x, tuned(rng, k, f, 0.75, 0.45), 0.058 * i)
    add_at(x, low(rng, k, 0.45, 1.25), 0.0)
    return done(rng, x, k)


def b_eco(rng, k):
    """Three beats, each farther away."""
    x = silence(1.15)
    for i, (at, a, fc) in enumerate(((0.0, 1.0, 9000.0), (0.17, 0.55, 2600.0), (0.34, 0.30, 1300.0))):
        add_at(x, lp(low(rng, k, a, 1.15), fc), at)
    return done(rng, x, k, 1.8, 0.2)


def b_aros(rng, k):
    """Hoops that spin around each other: the hit goes round and slows down."""
    x = silence(1.0)
    add_at(x, low(rng, k, 0.8, 1.2), 0.0)
    at, gap = 0.05, 0.034
    while at < 0.62:
        u = at / 0.62
        if k == "c":
            add_at(x, zill(rng, 1975.0, 0.045, 0.5 * (1 - 0.6 * u)), at)
        else:
            add_at(x, wood(rng, {"a": 980.0, "b": 520.0}[k] * (1.06 if int(at * 1000) % 2 else 0.97), 0.55 * (1 - 0.6 * u), 0.05), at)
        at += gap
        gap *= 1.17
    return done(rng, x, k)


def drum_off(rng, k):
    x = silence(1.1 if k == "b" else 0.85)
    add_at(x, roll(rng, k, 0.30, 5, False, 0.55, 1.1, 0.8), 0.0)
    add_at(x, lp(low(rng, k, 0.8, 0.85), 1500.0), 0.34)
    return done(rng, x, k, fout=0.2)


# ---------------------------------------------------------------- spell 3
def turn(rng, k):
    """The stone swells into a barrel: staves creak, the skin is pulled tight and tried."""
    x = silence(1.0)
    n = n_of(0.34)
    t = np.arange(n) / SR
    ticks = (np.sin(2 * np.pi * np.cumsum(38.0 + 90.0 * t / 0.34) / SR) > 0.93).astype(float)
    creak = normalize(bp(np.diff(ticks, prepend=0.0) + 0.05 * rng.standard_normal(n) * ticks, 380.0, 2400.0))
    add_at(x, creak * np.minimum(1, t / 0.06) * np.minimum(1, (0.34 - t) / 0.05), 0.0, 0.50)
    for at, a, f in ((0.36, 0.75, 1.0), (0.52, 1.0, 1.06)):
        add_at(x, low(rng, k, a, f), at)
    return done(rng, x, k, fout=0.15)


def beat_tear(rng, k):
    """The one beat: the strongest hit of the kit, and the skin gives way."""
    x = silence(1.7 if k == "b" else 1.2)
    add_at(x, low(rng, k, 1.0, 0.86), 0.0)
    add_at(x, thud(0.5, 150.0, 50.0, 0.13, 0.55), 0.0)
    add_at(x, noise_burst(rng, 0.10, 400.0, 5200.0, 0.014, attack=0.0004, amp=0.55), 0.0)
    add_at(x, paper(rng, 0.30, 500.0, 3600.0, 0.50, 0.85) * np.linspace(1, 0, n_of(0.30)), 0.07)
    add_at(x, air(rng, 0.55, 300.0, 1500.0, 0.2, 0.25), 0.03)
    if k == "b":
        add_at(x, thunder(rng, 1.4, 0.45, 0.45), 0.08)
    if k == "c":
        add_at(x, sistrum(rng, 0.55, lambda t: np.exp(-t / 0.18), 0.4), 0.02)
    return done(rng, x, k, 1.2, 0.3)


def drum_match(rng, k):
    """The barrel comes apart in a match: staves on the floor and the bonus."""
    x = silence(1.0)
    add_at(x, low(rng, k, 0.8, 1.1), 0.0)
    for i in range(7):
        add_at(x, wood(rng, rng.uniform(420.0, 980.0), rng.uniform(0.3, 0.6) * (1 - 0.09 * i), 0.03), 0.05 + 0.055 * i + rng.uniform(0, 0.02))
    for i, f in enumerate((440.0, 659.26)):
        add_at(x, tuned(rng, k, f, 0.55, 0.7), 0.09 + 0.09 * i)
    return done(rng, x, k)


# ---------------------------------------------------------------- spell 4
def lit(rng, k):
    """The block lights up: a pickup, quiet, so that the ear waits for the moment."""
    x = silence(0.30)
    add_at(x, high(rng, k, 0.8, 1.15), 0.0)
    add_at(x, high(rng, k, 0.45, 1.3), 0.09)
    return done(rng, x, k, fout=0.05)


def hit(rng, k, i):
    x = silence(0.95)
    add_at(x, low(rng, k, 0.75, 1.1), 0.0)
    add_at(x, tuned(rng, k, CLIMB[i], 0.9), 0.0)
    add_at(x, tuned(rng, k, CLIMB[i] * 2.0, 0.35, 0.7), 0.004)
    return done(rng, x, k, fout=0.2)


def miss(rng, k):
    """A dead hit: the hand stays on the skin."""
    x = silence(0.35)
    add_at(x, lp(skin(rng, 150.0, 0.022, 1.0, slap=0.25, bend=-0.12), 900.0), 0.0)
    add_at(x, noise_burst(rng, 0.10, 300.0, 1200.0, 0.018, attack=0.002, amp=0.45), 0.0)
    if k != "a":
        add_at(x, lp(high(rng, k, 0.4, 0.7), 1400.0), 0.05)
    return done(rng, x, k, 0.5, 0.06)


def music_match(rng, k):
    x = silence(1.1)
    for i, f in enumerate((220.0, 329.63, 440.0, 659.26)):
        add_at(x, tuned(rng, k, f, 0.7, 0.9), 0.045 * i)
    add_at(x, low(rng, k, 0.6, 1.2), 0.0)
    if k == "c":
        add_at(x, sistrum(rng, 0.4, lambda t: np.exp(-t / 0.13), 0.3), 0.13)
    return done(rng, x, k, fout=0.2)


# ---------------------------------------------------------------- the curses
def war_beat(rng, k):
    """Beat of the boss' drum: two hits as a heart, stone cracking under them."""
    x = silence(1.5 if k == "b" else 1.05)
    add_at(x, low(rng, k, 1.0, 0.80), 0.0)
    add_at(x, low(rng, k, 0.65, 0.76), 0.19)
    add_at(x, grains(rng, 0.45, 16, 0.02, 0.34, 700.0, 3400.0, (2.0, 7.0)), 0.02, 0.42)
    return done(rng, x, k, 1.2, 0.25)


def call(rng, k):
    """The block sends its signal: tap me."""
    x = silence(0.75)
    for i, at in enumerate((0.0, 0.11, 0.33, 0.44)):
        add_at(x, high(rng, k, 0.9 if i % 2 else 0.6, 1.3), at)
    return done(rng, x, k, 1.3)


def stone(rng, k):
    x = silence(0.8)
    add_at(x, thud(0.35, 120.0, 52.0, 0.08, 0.9), 0.0)
    add_at(x, noise_burst(rng, 0.2, 280.0, 2200.0, 0.030, attack=0.001, amp=0.75), 0.0)
    add_at(x, grains(rng, 0.5, 14, 0.05, 0.42, 500.0, 2400.0, (4.0, 11.0)), 0.0, 0.5)
    add_at(x, lp(low(rng, k, 0.5, 0.75), 1200.0), 0.02)
    return done(rng, x, k)


def mallet(rng, k):
    """Under the column: the mallet comes up, hits, and the stones ride up."""
    x = silence(1.6 if k == "b" else 1.2)
    add_at(x, air(rng, 0.24, 200.0, 900.0, 0.9, 0.35), 0.0)
    add_at(x, low(rng, k, 1.0, 0.82), 0.24)
    add_at(x, wood(rng, 330.0, 0.45, 0.05), 0.24)
    n = n_of(0.42)
    add_at(x, normalize(bp(rng.standard_normal(n), 240.0, 1500.0)) * np.hanning(n) * (0.6 + 0.4 * np.sign(np.sin(np.arange(n) / SR * 2 * np.pi * 27.0))), 0.30, 0.35)
    return done(rng, x, k, fout=0.25)


def order_lit(rng, k, i):
    x = silence(0.8)
    add_at(x, tuned(rng, k, (293.66, 392.0, 440.0)[i], 0.9), 0.0)
    return done(rng, x, k, 1.2, 0.2)


def order_ok(rng, k):
    x = silence(1.3)
    for i, f in enumerate((293.66, 392.0, 440.0, 587.33)):
        add_at(x, tuned(rng, k, f, 0.8), 0.075 * i)
    add_at(x, low(rng, k, 0.8, 1.1), 0.225)
    return done(rng, x, k, fout=0.25)


def order_bad(rng, k):
    x = silence(0.95)
    for i, f in enumerate((233.08, 220.0, 174.61)):
        add_at(x, lp(tuned(rng, k, f, 0.8, 0.6), 1800.0), 0.10 * i)
    add_at(x, low(rng, k, 0.6, 0.75), 0.20)
    add_at(x, grains(rng, 0.4, 12, 0.0, 0.3, 700.0, 3000.0, (2.0, 7.0)), 0.24, 0.4)
    return done(rng, x, k)


PARTS = {
    "copia_batida": (copy_hit, -16.5), "copia_vira": (copy_turn, -21.0),
    "batucada_comeca": (drum_on, -18.0), "quebra_pele": (b_pele, -18.5), "quebra_areia": (b_areia, -20.0), "quebra_onda": (b_onda, -19.5),
    "quebra_eco": (b_eco, -18.5), "quebra_aros": (b_aros, -19.0), "batucada_acaba": (drum_off, -21.0),
    "tambor_vira": (turn, -19.0), "tambor_batida": (beat_tear, -14.5), "tambor_match": (drum_match, -18.0),
    "ritmo_acende": (lit, -23.0), **{"ritmo_acerto_%d" % (i + 1): ((lambda r, k, i=i: hit(r, k, i)), -17.0) for i in range(5)},
    "ritmo_erro": (miss, -20.5), "musical_match": (music_match, -18.0),
    "boss_batuque": (war_beat, -16.0), "boss_sinal": (call, -20.0), "boss_pedra": (stone, -19.0), "boss_baqueta": (mallet, -16.0),
    **{"boss_ordem_%d" % (i + 1): ((lambda r, k, i=i: order_lit(r, k, i)), -20.0) for i in range(3)},
    "boss_ordem_certa": (order_ok, -18.0), "boss_ordem_errada": (order_bad, -18.5)}


def scene(k, W):
    """The parts at the times of the game, over its calm music (-9 dB) and its match notes."""
    duat = os.path.join(ROOT, "assets", "audio", "duat")
    seq, t = [], 0.4
    marks = [("Cópia", t)]
    seq += [(t, "copia_batida"), (t + 0.28, "copia_vira")]
    t = 2.2
    marks.append(("Batucada", t))
    seq.append((t, "batucada_comeca"))
    for i, p in enumerate(("pele", "areia", "onda", "eco", "aros")):
        seq += [(t + 1.3 + 1.05 * i, "quebra_" + p), (t + 1.3 + 1.05 * i, "note_%02d" % [0, 2, 4, 5, 7][i])]
    seq.append((t + 6.7, "batucada_acaba"))
    t = 10.2
    marks.append(("Bloco de tambor", t))
    seq += [(t, "tambor_vira"), (t + 1.6, "tambor_batida"), (t + 3.2, "tambor_match")]
    t = 14.8
    marks.append(("Ritmo", t))
    for i in range(5):
        seq += [(t + BEAT * i, "ritmo_acende"), (t + BEAT * (i + 1), "ritmo_erro" if i == 3 else "ritmo_acerto_%d" % (i + 1))]
    seq.append((t + BEAT * 5 + 1.1, "musical_match"))
    t = 22.6
    marks.append(("Maldições do boss", t))
    seq += [(t, "boss_batuque"), (t + 1.6, "boss_sinal"), (t + 2.7, "boss_pedra"), (t + 3.9, "boss_baqueta")]
    seq += [(t + 5.6 + 0.42 * i, "boss_ordem_%d" % (i + 1)) for i in range(3)] + [(t + 7.2, "boss_ordem_certa"), (t + 8.8, "boss_ordem_errada")]
    x = silence(33.0)
    bed = read_wav(os.path.join(duat, "music_calm.wav"))[1]
    bed = bed if len(bed) < len(x) * 2 else bed[: len(x)]
    for i in range(0, len(x), len(bed)):
        add_at(x, bed, i / SR, 10 ** (-9 / 20))
    for at, p in seq:
        add_at(x, W[p] if p in W else read_wav(os.path.join(duat, p + ".wav"))[1], at, 0.7 if p.startswith("note_") else 1.0)
    pk = float(np.max(np.abs(x)))
    x = np.where(np.abs(x) > 0.75, np.sign(x) * (0.75 + 0.16 * np.tanh((np.abs(x) - 0.75) / 0.16)), x)
    write_wav(os.path.join(OUT, k + "_cena.wav"), fade_edges(x, fout=1.0), min(0.91, pk))
    return marks


def carry(x):
    """A phone speaker plays nothing under some 350 Hz: the drum's own overtones come up until it keeps within PHONE dB of itself there."""
    over = hp(np.tanh(4.0 * normalize(x)), 350.0, 4)
    for g in np.arange(0.0, 2.41, 0.12):
        y = x + g * over
        if loudness(hp(y, 350.0, 4)) - loudness(y) >= PHONE:
            break
    return normalize(y)


def kit(k):
    W, rows = {}, []
    for j, (part, (fn, target)) in enumerate(PARTS.items()):
        x = normalize(fn(np.random.default_rng(20261224 + "abc".index(k) * 100 + j), k), 1.0)
        x = carry(x)
        peak = min(0.89, 10.0 ** ((target - loudness(x)) / 20.0))
        write_wav(os.path.join(OUT, "%s_%s.wav" % (k, part)), x, peak)
        W[part] = x * peak
        phone = loudness(hp(x * peak, 350.0, 4))                 # what is left of it on a phone speaker
        rows.append({"kit": k, "part": part, "sec": round(len(x) / SR, 2), "lufs": round(loudness(x * peak), 1), "target": target, "peak": round(peak, 2),
                     "phone": round(phone - target, 1), "start_ms": round(1000.0 * int(np.argmax(np.abs(x) > 0.1)) / SR, 1), "end": round(float(np.max(np.abs(x[-40:]))), 4)})
    return rows, scene(k, W)


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    with ProcessPoolExecutor(3) as ex:
        res = list(ex.map(kit, "abc"))
    rows = [r for rr, _ in res for r in rr]
    for p in PARTS:
        print("%-18s" % p, "  ".join("%s %.2fs %6.1f(%5.1f) pk%.2f tel%+5.1f ini%4.0f" % (r["kit"], r["sec"], r["lufs"], r["target"], r["peak"], r["phone"], r["start_ms"]) for r in rows if r["part"] == p))
    json.dump({"parts": rows, "marks": res[0][1]}, open(os.path.join(OUT, "metrics.json"), "w", encoding="utf8"), indent=1, ensure_ascii=False)
