"""Three NEW audition options for the coin block payout sounds (creator rejected the first three on
2026-12-19; this file was rebuilt from scratch with denser, richer synthesis: noisy modal metal banks,
FM bells, coin cascades, body thumps, saturation and a short room).

Each option is a pair: `coin_<opt>_ching.wav` (the coin block detonates / payout starts) and four
`coin_<opt>_clink_0..3.wav` (one coin landing in the counter as each streak arrives; the game steps their
pitch up like a slot-machine payout). Creator's choice (2026-12-19): option A original is the game default;
this script also writes its bytes to the shipped `coin_ching.wav` / `coin_clink_0..3.wav` (no flag needed).
B, C and A1-A3 remain as auditions behind `--coin-sfx=b|c|a1|a2|a3`.

  A  "Caca-niquel: cascata"  slot payout: heavy lever/coin hit, bright FM bell "ching", ~20 coin impacts
                             pouring into a steel tray over ~0.7 s (decreasing density), short room.
                             Clinks: one heavy coin on the tray (dense inharmonic ring + bounce).
  B  "Registradora de balcao" old brass desk bell struck twice over a wooden drawer thunk and a handful of
                             heavy coins (lower, rounder, warm). Clinks: heavy coin on brass/wood.
  C  "Arcade FM"             unmistakable 16-bit coin: fast FM arpeggio (E5 G#5 B5 E6) + rapid payout
                             counter ticks + high sparkle ping. Clinks: classic two-note FM coin pickup
                             (base -> fifth up) pitched up per coin by the game.

Variations of option A (creator picked A as the base, 2026-12-19):
  A1 "Cascata longa"        longer, lusher pour: 40 coins rolling in two waves over ~1.2 s + 6 skittering
                             at the end, bell pushed back (gentler FM index, single E6/B6 pair). Clinks 0.44 s.
  A2 "Sino campeao"         jackpot motif in front: B5 E6 G#6 B6 FM bell fanfare with slapback echo + bright
                             sparkle top, fewer supporting coins (12). Clinks shorter/tinging with an FM bell layer.
  A3 "Cascata pesada"       heavier and darker: 96/158 Hz double lever slam, gritty lower FM bell E5/B5/E6,
                             18 chunky coins in the first half second + 4 slow rollers, saturate drive 1.45.
                             Clinks heavier/chunkier on the tray (f0 932-1319 Hz, stronger body).

44.1 kHz mono 16-bit, peaks normalised (ching -2.5 dBFS, clinks -3 dBFS).
Run: python tools/audio/coin_sfx_options.py [out_dir]   (default: assets/audio/duat)
"""
import os
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DEFAULT = os.path.join(ROOT, "assets", "audio", "duat")
TAU = 2.0 * np.pi

# Free circular-plate / disc modes (inharmonic) used as the basis of the coin ring; each hit randomises
# detune, amplitudes, decays and adds close doublets so no two clinks are the same.
PLATE_RATIOS = [1.0, 1.41, 1.93, 2.14, 2.30, 2.65, 2.92, 3.16, 3.50, 3.60, 4.06, 4.60, 5.12, 5.55, 6.02, 6.71, 7.36]
BELL_RATIOS = [0.5, 1.0, 1.19, 1.56, 2.0, 2.51, 2.66, 3.01, 4.02, 5.33]


def t_axis(sec):
    return np.arange(int(round(SR * sec))) / SR


def peak(x):
    return max(1e-9, float(np.max(np.abs(x))))


def norm1(x):
    return x / peak(x)


def place(dst, src, t0, gain=1.0):
    s = int(round(SR * t0))
    if s >= len(dst):
        return dst
    e = min(len(dst), s + len(src))
    if e > s:
        dst[s:e] += gain * src[: e - s]
    return dst


def bp(x, lo, hi, order=2):
    hi = min(hi, SR * 0.48)
    return signal.sosfilt(signal.butter(order, [lo, hi], btype="bandpass", fs=SR, output="sos"), x)


def lp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, btype="lowpass", fs=SR, output="sos"), x)


def hp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, btype="highpass", fs=SR, output="sos"), x)


def noise_tick(rng, ms, lo, hi):
    n = max(8, int(ms / 1000.0 * SR))
    x = bp(rng.standard_normal(n), lo, hi)
    t = np.arange(n) / SR
    return norm1(x * np.exp(-t / max(1e-4, ms / 1000.0 / 3.0)))


def saturate(x, drive=1.3):
    return np.tanh(x * drive) / np.tanh(drive)


# ----------------------------------------------------------------------------------------------------
# Physical building blocks
# ----------------------------------------------------------------------------------------------------

def metal_ring(dur, f0, rng, decay=0.10, bright=1.0, ratios=PLATE_RATIOS, n_modes=15, detune=0.013, glide=0.018):
    t = t_axis(dur)
    out = np.zeros_like(t)
    glide_t = 0.006
    for k in range(min(n_modes, len(ratios))):
        r = ratios[k]
        f = f0 * r * (1.0 + rng.uniform(-detune, detune))
        if f > 0.46 * SR:
            break
        amp = rng.uniform(0.55, 1.0) / (r ** 0.50)
        if k >= 1:
            amp *= bright ** min(1.0, (r - 1.0) / 3.0)
        dec = decay * rng.uniform(0.55, 1.25) / (1.0 + 0.32 * (r - 1.0))
        ph = rng.uniform(0.0, TAU)
        # small pitch drop right after the strike (stiff moving contact)
        phase = TAU * f * (t + glide * glide_t * (1.0 - np.exp(-t / glide_t))) + ph
        out += amp * np.sin(phase) * np.exp(-t / dec)
        # close doublet -> beating shimmer like a real struck coin
        if k < 6 and rng.random() < 0.7:
            r2 = 1.0 + rng.uniform(0.0018, 0.0065)
            out += 0.42 * amp * np.sin(TAU * f * r2 * t + rng.uniform(0.0, TAU)) * np.exp(-t / (dec * 0.82))
    out *= np.clip(t / 0.0004, 0.0, 1.0)      # 0.4 ms attack
    return norm1(out)


def bell_ring(dur, f0, rng, decay=0.55, bright=1.0):
    """Small brass bell / desk bell tone with inharmonic partials and a struck-noise bite."""
    t = t_axis(dur)
    out = np.zeros_like(t)
    for k, r in enumerate(BELL_RATIOS):
        f = f0 * r * (1.0 + rng.uniform(-0.004, 0.004))
        if f > 0.45 * SR:
            continue
        amp = rng.uniform(0.55, 1.0) / (r ** 0.75) * (bright if k >= 1 else 1.0)
        dec = decay * rng.uniform(0.6, 1.2) / (1.0 + 0.5 * max(0.0, r - 1.0))
        # slow beak-time pitch settle and gentle beating between pair partials
        ph = TAU * f * (t + 0.0008 * (1.0 - np.exp(-t / 0.02))) + rng.uniform(0, TAU)
        out += amp * np.sin(ph) * np.exp(-t / dec)
        if k in (1, 2, 4):
            out += 0.33 * amp * np.sin(TAU * f * (1.0 + rng.uniform(0.002, 0.004)) * t + rng.uniform(0, TAU)) * np.exp(-t / (dec * 0.9))
    out *= np.clip(t / 0.0007, 0.0, 1.0)
    bite = noise_tick(rng, 4.0, 2500.0, 11000.0)
    out[:len(bite)] += bite * 0.22 * peak(out)
    return norm1(out)


def body_thump(dur, freq, decay, rng, drop=0.4, knock=0.3, knock_lp=900.0):
    t = t_axis(dur)
    f = freq * (1.0 + drop * np.exp(-t / 0.012))
    ph = TAU * np.cumsum(f) / SR
    body = np.sin(ph) * np.exp(-t / decay)
    body += 0.35 * np.sin(TAU * freq * 1.73 * t + 0.6) * np.exp(-t / (decay * 0.55))
    if knock > 0.0:
        nz = lp(rng.standard_normal(len(t)), knock_lp) * np.exp(-t / (decay * 0.35))
        body += nz * knock * 2.4
    return norm1(body)


def fm_tone(f0, dur, rng, ratio=2.0, index=5.0, idx_decay=0.05, amp_decay=0.15, attack=0.002, detune=0.002,
            second_ratio=1.0, second_gain=0.3, square=0.0):
    """Two-operator FM struck tone; the modulation index falls fast so the attack is metallic/brassy."""
    t = t_axis(dur)
    f = f0 * (1.0 + rng.uniform(-detune, detune))
    idx = index * np.exp(-t / max(idx_decay, 1e-4))
    mod = idx * np.sin(TAU * f * ratio * t + rng.uniform(0.0, TAU))
    car = np.sin(TAU * f * t + mod)
    if second_gain > 0.0:
        car += second_gain * np.sin(TAU * f * second_ratio * t + mod * 0.65 + 0.4)
    if square > 0.0:
        car = (1.0 - square) * car + square * np.tanh(car * 2.6)
    env = np.exp(-t / max(amp_decay, 1e-4)) * np.clip(t / max(attack, 1e-4), 0.0, 1.0)
    return norm1(car * env)


def room(x, rng, wet=0.11, dur=0.38, decay=0.085, lo=320.0, hi=5600.0):
    """Short diffuse room/plate tail so a cascade glues together without washing transients."""
    n = int(dur * SR)
    t = np.arange(n) / SR
    ir = bp(rng.standard_normal(n), lo, hi)
    ir *= np.exp(-t / decay)
    ir[: int(0.006 * SR)] = 0.0
    ir = norm1(ir)
    tail = signal.fftconvolve(x, ir, mode="full")
    out = np.zeros(len(x) + int(0.11 * SR))
    out[:len(x)] += x
    m = min(len(out), len(tail))
    out[:m] += tail[:m] * wet
    return out


def coin_hit(rng, f0, dur=0.24, ring=0.10, bright=1.0, body_f=300.0, body_decay=0.028, body_g=0.40,
             tick_g=0.42, tick_lo=2200.0, tick_hi=10000.0, bounce=True, wood=0.0, bounce_g=0.42, drive=1.25):
    """One metallic coin impact: dense inharmonic ring + contact tick + body thump (+ small bounce)."""
    n = int(round(dur * SR))
    out = np.zeros(n)
    ring_sig = metal_ring(dur, f0, rng, decay=ring, bright=bright)
    out += ring_sig * 0.93
    tk = noise_tick(rng, rng.uniform(2.4, 4.2), tick_lo, tick_hi)
    out[:len(tk)] += tk * tick_g
    if body_g > 0.0:
        bd = body_thump(dur, body_f, body_decay, rng, knock=0.3 if wood <= 0.0 else wood)
        out[:len(bd)] += bd * body_g
    if bounce:
        dt = rng.uniform(0.028, 0.052)
        rb = metal_ring(dur, f0 * rng.uniform(0.982, 1.026), rng, decay=ring * 0.65, bright=bright * 0.92)
        place(out, rb, dt, bounce_g)
        tk2 = noise_tick(rng, 2.2, tick_lo * 1.05, tick_hi)
        place(out, tk2, dt, tick_g * 0.55)
    hi = hp(out, 55.0)
    return saturate(norm1(hi), drive)


def place_coin_hit(out, rng, t0, f0, gain, **kw):
    dur = kw.pop("dur", 0.22)
    h = coin_hit(rng, f0, dur=dur, **kw)
    place(out, h, t0, gain)
    return out


# ----------------------------------------------------------------------------------------------------
# Option A: Caca-niquel: cascata (slot payout: lever hit + FM bell + pouring coins)
# ----------------------------------------------------------------------------------------------------

def a_ching(rng):
    dur = 1.42
    out = np.zeros(int(dur * SR))
    # lever + first heavy coin on the tray
    place(out, body_thump(0.24, 128.0, 0.055, rng, drop=0.55, knock=0.45), 0.0, 0.72)
    place(out, coin_hit(rng, 1480.0, dur=0.30, ring=0.14, bright=1.05, body_f=340.0, body_g=0.30, bounce=False), 0.0, 0.80)
    place(out, noise_tick(rng, 6.0, 1200.0, 7000.0), 0.0, 0.32)
    # classic slot bell: bright FM "ching" in two close strikes (fifth apart)
    for f0, at, g, dec in ((1318.51, 0.018, 0.88, 0.26), (1975.53, 0.062, 0.62, 0.21), (2637.02, 0.095, 0.25, 0.15)):
        b = fm_tone(f0, 0.65, rng, ratio=2.76, index=5.6, idx_decay=0.055, amp_decay=dec, second_ratio=1.004, second_gain=0.35, square=0.18)
        place(out, b, at, g)
        place(out, noise_tick(rng, 3.0, 3500.0, 11000.0), at, 0.18 * g)
    # coins pouring into the steel tray: dense front, thinning out to ~0.78 s
    n_coins = 26
    for i in range(n_coins):
        u = i / (n_coins - 1.0)
        at = 0.055 + 0.72 * (u ** 0.72) + rng.uniform(-0.012, 0.012)
        at = max(0.045, at)
        gain = (0.48 - 0.28 * u) * rng.uniform(0.65, 1.05)
        f = rng.uniform(1500.0, 3200.0) * (1.0 - 0.12 * u)
        place_coin_hit(out, rng, at, f, gain, dur=rng.uniform(0.15, 0.24), ring=rng.uniform(0.055, 0.11),
                       bright=rng.uniform(0.85, 1.15), body_f=rng.uniform(240, 420), body_decay=0.02, body_g=0.28,
                       tick_g=rng.uniform(0.30, 0.55), bounce=rng.random() < 0.55, bounce_g=0.35, drive=1.2)
    # a few tiny coins skittering at the end
    for i in range(5):
        place_coin_hit(out, rng, rng.uniform(0.78, 0.98), rng.uniform(2400.0, 3600.0), rng.uniform(0.08, 0.16),
                       dur=0.10, ring=0.04, body_g=0.10, tick_g=0.45, bounce=False, drive=1.1)
    out = room(out, rng, wet=0.13, dur=0.42, decay=0.095)
    out = hp(out, 45.0)
    return out


def a_clink(rng, f0):
    x = coin_hit(rng, f0, dur=0.27, ring=0.105, bright=1.10, body_f=f0 * 0.22, body_decay=0.025, body_g=0.38,
                 tick_g=0.48, bounce=True, bounce_g=0.40, drive=1.3)
    y = room(x, rng, wet=0.10, dur=0.24, decay=0.055)
    return hp(y, 60.0)


# ----------------------------------------------------------------------------------------------------
# Variations of option A (slot cascade)
# ----------------------------------------------------------------------------------------------------

def a1_ching(rng):
    """A1 - Cascata longa: 40 coins in two rolling waves, gentler bell pushed behind."""
    dur = 1.98
    out = np.zeros(int(dur * SR))
    place(out, body_thump(0.26, 132.0, 0.060, rng, drop=0.5, knock=0.40), 0.0, 0.62)
    place(out, coin_hit(rng, 1420.0, dur=0.30, ring=0.14, bright=1.0, body_f=330.0, body_g=0.32, bounce=False), 0.0, 0.72)
    place(out, noise_tick(rng, 5.0, 1400.0, 7500.0), 0.0, 0.26)
    for f0, at, g, dec in ((1318.51, 0.020, 0.62, 0.22), (1975.53, 0.070, 0.42, 0.18), (2637.02, 0.105, 0.14, 0.12)):
        b = fm_tone(f0, 0.55, rng, ratio=2.76, index=4.0, idx_decay=0.048, amp_decay=dec, second_ratio=1.004,
                    second_gain=0.30, square=0.10)
        place(out, b, at, g)
    n_coins = 40
    for i in range(n_coins):
        u = i / (n_coins - 1.0)
        wave = 0.5 + 0.5 * np.sin(u * TAU * 2.2 - 0.7)
        at = 0.05 + 1.14 * (u ** 0.86) + 0.03 * np.sin(u * TAU * 2.4) + rng.uniform(-0.015, 0.015)
        # two rolling waves of density: amplitude follows the wave, thinning toward the end
        gain = (0.36 + 0.14 * wave) * (1.0 - 0.52 * u) * rng.uniform(0.68, 1.05)
        at = max(0.045, at)
        if i % 6 == 3:
            # an occasional bigger coin/clank in the pour
            f = rng.uniform(1050.0, 1650.0)
            place_coin_hit(out, rng, at, f, gain * 1.15, dur=0.24, ring=rng.uniform(0.09, 0.14), bright=0.9,
                           body_f=rng.uniform(180, 320), body_decay=0.032, body_g=0.45, tick_g=0.34,
                           bounce=rng.random() < 0.5, bounce_g=0.38, drive=1.25)
        else:
            f = rng.uniform(1450.0, 3300.0) * (1.0 - 0.10 * u)
            place_coin_hit(out, rng, at, f, gain, dur=rng.uniform(0.14, 0.23), ring=rng.uniform(0.05, 0.105),
                           bright=rng.uniform(0.85, 1.15), body_f=rng.uniform(230, 400), body_decay=0.020,
                           body_g=0.26, tick_g=rng.uniform(0.28, 0.50), bounce=rng.random() < 0.55,
                           bounce_g=0.33, drive=1.18)
    # skittering pennies at the end
    for i in range(6):
        place_coin_hit(out, rng, rng.uniform(1.16, 1.46), rng.uniform(2300.0, 3800.0), rng.uniform(0.07, 0.14),
                       dur=0.10, ring=0.042, body_g=0.10, tick_g=0.42, bounce=False, drive=1.1)
    out = room(out, rng, wet=0.15, dur=0.55, decay=0.125)
    return hp(out, 45.0)


def a1_clink(rng, f0):
    x = coin_hit(rng, f0, dur=0.44, ring=0.135, bright=0.98, body_f=f0 * 0.23, body_decay=0.028, body_g=0.40,
                 tick_g=0.42, bounce=True, bounce_g=0.38, drive=1.2)
    y = room(x, rng, wet=0.11, dur=0.30, decay=0.070)
    return hp(y, 55.0)


def a2_ching(rng):
    """A2 - Sino campeao: ascending FM jackpot bell motif (B5 E6 G#6 B6) with slapback echo on top."""
    dur = 1.42
    out = np.zeros(int(dur * SR))
    place(out, body_thump(0.20, 140.0, 0.050, rng, drop=0.45, knock=0.35), 0.0, 0.55)
    place(out, coin_hit(rng, 1500.0, dur=0.24, ring=0.10, bright=1.02, body_f=300.0, body_g=0.28, bounce=False), 0.0, 0.52)
    motif = [(987.77, 0.000, 0.76, 0.30), (1318.51, 0.082, 0.88, 0.30),
             (1661.22, 0.158, 0.82, 0.28), (1975.53, 0.238, 0.95, 0.36)]
    for f0, at, g, dec in motif:
        b = fm_tone(f0, 0.72, rng, ratio=2.76, index=5.0, idx_decay=0.058, amp_decay=dec, second_ratio=1.004,
                    second_gain=0.36, square=0.20)
        place(out, b, at, g)
        place(out, b, at + 0.038, g * 0.30)     # arcade slapback echo
        place(out, noise_tick(rng, 3.0, 3200.0, 11000.0), at, 0.19 * g)
    place(out, fm_tone(2637.02, 0.42, rng, ratio=2.0, index=3.0, idx_decay=0.03, amp_decay=0.16, square=0.14),
          0.325, 0.34)
    # 12 light coins supporting the fanfare, none past ~0.55 s
    for i in range(12):
        u = i / 11.0
        at = 0.07 + 0.42 * (u ** 0.8) + rng.uniform(-0.012, 0.012)
        gain = (0.32 - 0.13 * u) * rng.uniform(0.75, 1.05)
        f = rng.uniform(1700.0, 3000.0) * (1.0 - 0.10 * u)
        place_coin_hit(out, rng, max(0.05, at), f, gain, dur=rng.uniform(0.14, 0.18), ring=rng.uniform(0.045, 0.075),
                       bright=rng.uniform(1.0, 1.18), body_f=rng.uniform(260, 380), body_decay=0.020, body_g=0.22,
                       tick_g=rng.uniform(0.32, 0.50), bounce=False, drive=1.2)
    out = room(out, rng, wet=0.13, dur=0.44, decay=0.10)
    return hp(out, 50.0)


def a2_clink(rng, f0):
    """A2 clink: shorter, brighter 'ting' with a small FM bell layer on top of the tray hit."""
    hit = coin_hit(rng, f0, dur=0.25, ring=0.080, bright=1.16, body_f=f0 * 0.21, body_decay=0.018,
                   body_g=0.24, tick_g=0.46, bounce=True, bounce_g=0.34, drive=1.3)
    n = len(hit)
    out = np.zeros(int(0.31 * SR))
    out[:n] += hit * 0.82
    ting = fm_tone(f0 * 1.2, 0.25, rng, ratio=2.76, index=3.6, idx_decay=0.024, amp_decay=0.075, square=0.14)
    place(out, ting, 0.004, 0.44)
    y = room(out, rng, wet=0.10, dur=0.24, decay=0.055)
    return hp(y, 60.0)


def a3_ching(rng):
    """A3 - Cascata pesada: double lever slam 96/158 Hz, darker gritty FM bell, 18 chunky coins + 4 rollers."""
    dur = 1.58
    out = np.zeros(int(dur * SR))
    place(out, body_thump(0.34, 96.0, 0.085, rng, drop=0.5, knock=0.55, knock_lp=650.0), 0.0, 0.85)
    place(out, body_thump(0.22, 158.0, 0.045, rng, drop=0.45, knock=0.35), 0.004, 0.55)
    place(out, coin_hit(rng, 1180.0, dur=0.34, ring=0.16, bright=0.82, body_f=280.0, body_decay=0.040, body_g=0.50,
                        bounce=False, drive=1.4), 0.0, 0.85)
    for f0, at, g, dec in ((659.25, 0.020, 0.62, 0.30), (987.77, 0.075, 0.55, 0.26), (1318.51, 0.130, 0.38, 0.22)):
        b = fm_tone(f0, 0.65, rng, ratio=2.0, index=5.2, idx_decay=0.060, amp_decay=dec, second_ratio=1.5,
                    second_gain=0.40, square=0.38)
        b = saturate(norm1(b), 1.5)
        place(out, b, at, g)
    for i in range(18):
        u = i / 17.0
        at = 0.05 + 0.46 * (u ** 0.75) + rng.uniform(-0.014, 0.014)
        gain = (0.62 - 0.26 * u) * rng.uniform(0.70, 1.05)
        f = rng.uniform(950.0, 2100.0) * (1.0 - 0.08 * u)
        place_coin_hit(out, rng, max(0.04, at), f, gain, dur=rng.uniform(0.20, 0.32), ring=rng.uniform(0.08, 0.14),
                       bright=rng.uniform(0.72, 0.92), body_f=rng.uniform(170, 340), body_decay=0.040, body_g=0.55,
                       tick_g=rng.uniform(0.24, 0.42), tick_lo=1500.0, tick_hi=7500.0,
                       bounce=rng.random() < 0.6, bounce_g=0.42, drive=1.45)
    for i in range(4):
        at = 0.58 + i * 0.085 + rng.uniform(-0.02, 0.02)
        place_coin_hit(out, rng, max(0.5, at), rng.uniform(1000.0, 1600.0), rng.uniform(0.22, 0.36), dur=0.30,
                       ring=0.13, bright=0.80, body_f=rng.uniform(160, 260), body_g=0.50, tick_g=0.28, bounce=False,
                       drive=1.4)
    out = room(out, rng, wet=0.15, dur=0.48, decay=0.11, lo=180.0, hi=3800.0)
    return hp(out, 35.0)


def a3_clink(rng, f0):
    x = coin_hit(rng, f0, dur=0.36, ring=0.11, bright=0.85, body_f=f0 * 0.26, body_decay=0.045, body_g=0.62,
                 tick_g=0.28, tick_lo=1300.0, tick_hi=6500.0, bounce=True, wood=0.45, bounce_g=0.45, drive=1.5)
    y = room(x, rng, wet=0.12, dur=0.32, decay=0.070, lo=170.0, hi=3600.0)
    return hp(y, 40.0)


# ----------------------------------------------------------------------------------------------------
# Option B: Registradora de balcao (brass bell + wooden drawer + heavy coins)
# ----------------------------------------------------------------------------------------------------

def b_ching(rng):
    dur = 1.35
    out = np.zeros(int(dur * SR))
    # drawer mechanism: latch clack + wooden/metal slide + low thunk
    place(out, noise_tick(rng, 5.0, 900.0, 5500.0), 0.0, 0.35)
    place(out, body_thump(0.30, 152.0, 0.070, rng, drop=0.45, knock=0.55, knock_lp=1100.0), 0.006, 0.75)
    slide = bp(rng.standard_normal(int(0.22 * SR)), 120.0, 950.0) * np.exp(-np.arange(int(0.22 * SR)) / SR / 0.07)
    place(out, norm1(slide), 0.025, 0.26)
    # brass desk bell: two real strikes ("ding-ding")
    b1 = bell_ring(0.95, 1174.66, rng, decay=0.52, bright=1.05)
    place(out, b1, 0.030, 0.85)
    b2 = bell_ring(0.85, 1174.66 * 1.003, rng, decay=0.44, bright=0.98)
    place(out, b2, 0.165, 0.52)
    # heavy coins dropped onto wood + brass tray (rounder, lower than option A)
    n_coins = 10
    for i in range(n_coins):
        u = i / (n_coins - 1.0)
        at = 0.075 + 0.52 * (u ** 0.85) + rng.uniform(-0.015, 0.015)
        gain = (0.54 - 0.26 * u) * rng.uniform(0.7, 1.05)
        f = rng.uniform(820.0, 1520.0) * (1.0 - 0.06 * u)
        place_coin_hit(out, rng, max(0.05, at), f, gain, dur=rng.uniform(0.20, 0.30), ring=rng.uniform(0.07, 0.12),
                       bright=rng.uniform(0.7, 0.95), body_f=rng.uniform(170, 300), body_decay=0.03, body_g=0.55,
                       tick_g=rng.uniform(0.22, 0.40), tick_lo=1500.0, tick_hi=7500.0, bounce=rng.random() < 0.5,
                       wood=0.55, bounce_g=0.36, drive=1.15)
    out = room(out, rng, wet=0.12, dur=0.44, decay=0.10, lo=260.0, hi=4800.0)
    out = hp(out, 40.0)
    return out


def b_clink(rng, f0):
    x = coin_hit(rng, f0, dur=0.30, ring=0.075, bright=0.85, body_f=f0 * 0.27, body_decay=0.036, body_g=0.62,
                 tick_g=0.26, tick_lo=1400.0, tick_hi=7000.0, bounce=True, wood=0.68, bounce_g=0.34, drive=1.15)
    y = room(x, rng, wet=0.09, dur=0.26, decay=0.06, lo=220.0, hi=4200.0)
    return hp(y, 45.0)


# ----------------------------------------------------------------------------------------------------
# Option C: Arcade FM (16-bit coin pickup + payout fanfare)
# ----------------------------------------------------------------------------------------------------

def c_ching(rng):
    dur = 1.05
    out = np.zeros(int(dur * SR))
    # quick programmable-sound-style fanfare arpeggio (E5 G#5 B5 E6) + echo
    notes = [(659.25, 0.000, 0.78), (830.61, 0.055, 0.68), (987.77, 0.108, 0.62), (1318.51, 0.160, 0.78)]
    for f0, at, g in notes:
        tone = fm_tone(f0, 0.34, rng, ratio=2.0, index=3.8, idx_decay=0.032, amp_decay=0.085, second_ratio=2.0,
                       second_gain=0.20, square=0.20)
        place(out, tone, at, g)
        place(out, tone, at + 0.052, g * 0.26)      # echo
        place(out, noise_tick(rng, 2.2, 2600.0, 9000.0), at, 0.12 * g)
    # bright top ping (B6 -> E7 sparkle)
    place(out, fm_tone(1975.53, 0.24, rng, ratio=2.5, index=2.6, idx_decay=0.028, amp_decay=0.09, square=0.14), 0.225, 0.40)
    place(out, fm_tone(2637.02, 0.22, rng, ratio=2.0, index=2.2, idx_decay=0.022, amp_decay=0.07, square=0.10), 0.265, 0.30)
    # payout counter stepping fast under the fanfare (dense bright ticks tapering)
    n_ticks = 34
    for i in range(n_ticks):
        u = i / (n_ticks - 1.0)
        at = 0.055 + 0.62 * (u ** 0.78) + rng.uniform(-0.004, 0.004)
        gain = (0.30 - 0.17 * u) * rng.uniform(0.7, 1.05)
        f = rng.uniform(2200.0, 3600.0)
        tk = coin_hit(rng, f, dur=0.075, ring=rng.uniform(0.025, 0.045), bright=1.1, body_f=rng.uniform(500, 800),
                      body_decay=0.010, body_g=0.12, tick_g=rng.uniform(0.45, 0.7), bounce=False, drive=1.15)
        place(out, tk, max(0.05, at), gain)
    # tiny low punch so it still feels like the block blew up
    place(out, body_thump(0.18, 170.0, 0.038, rng, drop=0.5, knock=0.25), 0.0, 0.34)
    out = room(out, rng, wet=0.10, dur=0.34, decay=0.075)
    out = hp(out, 55.0)
    return out


def c_clink(rng, f0):
    """Classic two-note arcade coin pickup: base note then a fifth up, short and rounded (not shrill)."""
    dur = 0.135
    out = np.zeros(int(dur * SR))
    a = fm_tone(f0, 0.062, rng, ratio=2.0, index=2.5, idx_decay=0.012, amp_decay=0.032, attack=0.002, square=0.08)
    b = fm_tone(f0 * 1.4983, 0.095, rng, ratio=2.0, index=2.8, idx_decay=0.016, amp_decay=0.046, attack=0.002, square=0.06)
    place(out, a, 0.0, 0.76)
    place(out, b, 0.038, 0.95)
    place(out, noise_tick(rng, 1.4, 2200.0, 6500.0), 0.038, 0.07)
    # tiny metallic glint layer to tie it to the coin world
    place(out, metal_ring(0.085, f0 * 1.6, rng, decay=0.028, bright=0.8), 0.040, 0.10)
    y = saturate(norm1(out), 1.1)
    return hp(y, 90.0)


# ----------------------------------------------------------------------------------------------------
# Writers
# ----------------------------------------------------------------------------------------------------

def write_wav(path, x, peak_db=-3.0):
    x = np.asarray(x, dtype=np.float64)
    x = x / peak(x) * (10 ** (peak_db / 20.0))
    n = len(x)
    f_in = max(1, int(0.0012 * SR))
    f_out = max(1, int(min(0.07, 0.18 * n / SR) * SR))
    x[:f_in] *= np.linspace(0.0, 1.0, f_in)
    x[-f_out:] *= np.linspace(1.0, 0.0, f_out)
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(pcm.tobytes())
    xf = pcm.astype(np.float64) / 32768.0
    rms = float(np.sqrt(np.mean(xf * xf)))
    spec = np.abs(np.fft.rfft(xf * np.hanning(len(xf))))
    f = np.fft.rfftfreq(len(xf), 1.0 / SR)
    cen = float((spec * f).sum() / max(1e-9, spec.sum()))
    print("wrote %-22s %5.2f s  rms %.3f  centroid %5.0f Hz" % (os.path.basename(path), n / SR, rms, cen))


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else OUT_DEFAULT
    os.makedirs(out_dir, exist_ok=True)
    rng = np.random.default_rng(2026_12_19_3)

    # A - slot machine cascade (steel tray, bright). Creator's choice: A is the game default, so the shipped
    # coin_ching / coin_clink_0..3 receive the exact same bytes. Keep this order before B/C so their recorded
    # takes stay reproducible.
    a_ch = a_ching(rng)
    write_wav(os.path.join(out_dir, "coin_a_ching.wav"), a_ch, -2.5)
    write_wav(os.path.join(out_dir, "coin_ching.wav"), a_ch, -2.5)
    for i, f0 in enumerate((1568.0, 1760.0, 1975.53, 2217.46)):
        a_cl = a_clink(rng, f0)
        write_wav(os.path.join(out_dir, "coin_a_clink_%d.wav" % i), a_cl)
        write_wav(os.path.join(out_dir, "coin_clink_%d.wav" % i), a_cl)

    # B - old cash register / brass desk bell + wooden drawer (warmer, heavier)
    write_wav(os.path.join(out_dir, "coin_b_ching.wav"), b_ching(rng), -2.5)
    for i, f0 in enumerate((880.0, 987.77, 1108.73, 1244.51)):
        write_wav(os.path.join(out_dir, "coin_b_clink_%d.wav" % i), b_clink(rng, f0))

    # C - arcade FM coin pickup / payout fanfare
    write_wav(os.path.join(out_dir, "coin_c_ching.wav"), c_ching(rng), -2.5)
    for i, f0 in enumerate((659.25, 783.99, 880.0, 987.77)):
        write_wav(os.path.join(out_dir, "coin_c_clink_%d.wav" % i), c_clink(rng, f0), -5.5)

    # A variations (after A/B/C so their synthesis is untouched)
    write_wav(os.path.join(out_dir, "coin_a1_ching.wav"), a1_ching(rng), -2.5)
    for i, f0 in enumerate((1480.0, 1661.22, 1760.0, 1975.53)):
        write_wav(os.path.join(out_dir, "coin_a1_clink_%d.wav" % i), a1_clink(rng, f0))
    write_wav(os.path.join(out_dir, "coin_a2_ching.wav"), a2_ching(rng), -2.5)
    for i, f0 in enumerate((1568.0, 1760.0, 1975.53, 2217.46)):
        write_wav(os.path.join(out_dir, "coin_a2_clink_%d.wav" % i), a2_clink(rng, f0))
    write_wav(os.path.join(out_dir, "coin_a3_ching.wav"), a3_ching(rng), -2.5)
    for i, f0 in enumerate((932.33, 1046.5, 1174.66, 1318.51)):
        write_wav(os.path.join(out_dir, "coin_a3_clink_%d.wav" % i), a3_clink(rng, f0))


if __name__ == "__main__":
    main()
