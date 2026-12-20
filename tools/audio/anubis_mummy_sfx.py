"""Audio prototypes for Anubis's 1st spell "Mummy Path" / "Mumia Viajante" (creator, 2026-12-19).

The spell in the 3D run (game_3d.gd + board.gd) has five dedicated sound beats; today they borrow placeholder
sounds (cutin for aim/cast, land for pick/ready, nothing for bandaging or walking):
  aim    0.9-1.0 s   slow-motion aim opens; the player taps 1 / 2 / 3 target blocks   (hoje: cutin 1.15x -4 dB)
  pick   0.20 s      each target block is marked; the game raises pitch +8% per pick (hoje: land 1.0/1.08/1.16)
  wrap   1.50 s      cast: the chosen blocks are bandaged for exactly WRAP_TIME = 1.5 s (hoje: cutin 0.95x -6 dB)
  ready  0.36 s      bandaging ends and each block becomes a walking mummy      (hoje: land 1.04 / 0.82 white)
  step   0.26 s      each walking step; in game a step starts every ~0.76 s (0.30 s slide + 0.46 s idle wait) (hoje: nada)
The mummy's final match uses the game's normal match/clear sounds (not part of this kit).

Three coherent option sets (A / B / C), five beats each, warm mid-register (the creator rejected shrill/high
sounds), synthesized from scratch (no samples), 44.1 kHz mono 16-bit WAV:
  A "Bandagens de Linho"   cloth swishes + frame drum doum/tek + muted plucked string (D/A), organic and warm.
  B "Selo do Sarcofago"    carved stone knocks/scrapes + dull bronze bell (G/D), solemn and heavy.
  C "Sopro do Duat"        dark airy swells + hollow wood/bone taps + muffled breathy choir (D/A), spectral.

Also writes preview timelines with the intended in-game gains (aim -4, pick -5, wrap -4, ready -5, step -8 dB),
the current placeholder reference, metrics.json and the audition charts.
Run: python tools/audio/anubis_mummy_sfx.py [out_dir]
"""
import json
import os
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
TAU = 2.0 * np.pi
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DEFAULT = os.path.join(ROOT, "docs", "art-previews", "anubis-mumia-viajante-som-2026-12-19", "audio")
DUAT = os.path.join(ROOT, "assets", "audio", "duat")

GAIN_AIM = -4.0
GAIN_PICK = -5.0
GAIN_WRAP = -4.0
GAIN_READY = -5.0
GAIN_STEP = -8.0
PICK_PITCH = [1.0, 1.08, 1.16]
STEP_PITCH = [1.0, 0.97, 1.02, 0.99]
READY_WHITE_PITCH = 0.82


def t_axis(sec):
    return np.arange(int(round(SR * sec))) / SR


def sstep(x):
    u = np.clip(x, 0.0, 1.0)
    return u * u * (3.0 - 2.0 * u)


def normalize(x, peak=1.0):
    m = float(np.max(np.abs(x)))
    return x * (peak / m) if m > 1e-12 else x


def place(dst, src, t0, gain=1.0):
    i0 = int(round(t0 * SR))
    if i0 >= len(dst):
        return
    if i0 < 0:
        src = src[-i0:]
        i0 = 0
    n = min(len(src), len(dst) - i0)
    if n > 0:
        dst[i0:i0 + n] += src[:n] * gain


def lowpass(x, cutoff, order=2):
    return signal.sosfilt(signal.butter(order, min(cutoff, SR * 0.45), btype="lowpass", fs=SR, output="sos"), x)


def highpass(x, cutoff, order=2):
    return signal.sosfilt(signal.butter(order, cutoff, btype="highpass", fs=SR, output="sos"), x)


def bandpass(x, lo, hi, order=2):
    lo = max(20.0, lo)
    hi = min(SR * 0.45, hi)
    return signal.sosfilt(signal.butter(order, [lo, hi], btype="bandpass", fs=SR, output="sos"), x)


def soft_attack(x, sec):
    n = min(len(x), max(1, int(round(sec * SR))))
    r = 0.5 - 0.5 * np.cos(np.linspace(0.0, np.pi, n))
    x = x.copy()
    x[:n] *= r
    return x


def fade_out(x, sec):
    n = min(len(x), max(1, int(round(sec * SR))))
    r = 0.5 + 0.5 * np.cos(np.linspace(0.0, np.pi, n))
    x = x.copy()
    x[-n:] *= r
    return x


def sat(x, drive=1.15):
    m = float(np.max(np.abs(x)))
    if m < 1e-12:
        return x
    return np.tanh(x / m * drive) / np.tanh(drive) * m


def write_wav(path, x, peak=0.85):
    x = np.asarray(x, dtype=np.float64)
    x = normalize(x, peak)
    data = np.clip(np.round(x * 32767.0), -32768, 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def read_wav(path):
    with wave.open(path, "rb") as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        raw = w.readframes(w.getnframes())
    x = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)
    return sr, x


def analyze(path):
    sr, x = read_wav(path)
    dur = len(x) / sr
    peak = float(np.max(np.abs(x)))
    rms = float(np.sqrt(np.mean(x * x)))
    crest = 20.0 * np.log10(peak / max(rms, 1e-9))
    spec = np.abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2
    freqs = np.fft.rfftfreq(len(x), 1.0 / sr)
    total = max(float(spec.sum()), 1e-12)
    cen = float((spec * freqs).sum() / total)
    hi35 = float(spec[freqs > 3500.0].sum() / total * 100.0)
    hi25 = float(spec[freqs > 2500.0].sum() / total * 100.0)
    lo250 = float(spec[freqs < 250.0].sum() / total * 100.0)
    env = np.sqrt(np.convolve(x * x, np.ones(int(sr * 0.005)) / int(sr * 0.005), mode="same"))
    db = 20.0 * np.log10(np.maximum(env, 1e-9) / max(peak, 1e-9))
    audible = np.where(db > -45.0)[0]
    first = float(audible[0] / sr) if len(audible) else 0.0
    last = float(audible[-1] / sr) if len(audible) else 0.0
    pk_i = int(np.argmax(env))
    onset50 = float(np.where(env[:pk_i + 1] >= env[pk_i] * 0.5)[0][0] / sr) if pk_i > 0 else 0.0
    return {
        "file": os.path.basename(path), "dur": round(dur, 3), "peak": round(peak, 3), "rms": round(rms, 3),
        "crest_db": round(crest, 1), "centroid_hz": int(round(cen)), "pct_gt_3500": round(hi35, 2),
        "pct_gt_2500": round(hi25, 2), "pct_lt_250": round(lo250, 2), "first_audible_s": round(first, 3),
        "last_audible_s": round(last, 3), "time_to_50pct_env_ms": round(onset50 * 1000.0, 1),
    }


# ---------------------------------------------------------------------------------------------------------------
# Shared voices
# ---------------------------------------------------------------------------------------------------------------

def modal(freqs, amps, taus, dur, attack=0.002, seed=0, detune=0.0):
    rng = np.random.default_rng(seed)
    t = t_axis(dur)
    x = np.zeros_like(t)
    for f, a, tau in zip(freqs, amps, taus):
        ph = rng.uniform(-0.3, 0.3)
        x += a * np.sin(2.0 * np.pi * f * t + ph) * np.exp(-t / tau)
        if detune > 0.0:
            x += a * 0.35 * np.sin(2.0 * np.pi * f * (1.0 + detune) * t + ph + 0.7) * np.exp(-t / (tau * 0.85))
    return soft_attack(x, attack)


def noise_burst(rng, dur, lo, hi, tau, attack=0.0008):
    t = t_axis(dur)
    x = bandpass(rng.standard_normal(len(t)), lo, hi, order=2)
    env = np.exp(-t / tau) * sstep(t / max(attack, 1e-4)) * (1.0 - sstep((t - (dur - 0.012)) / 0.012))
    return normalize(x * env, 1.0)


def env_swell(dur, atk, peak_t, tau_rel, start=0.0):
    t = t_axis(dur)
    a = sstep((t - start) / max(atk, 1e-4))
    d = np.where(t > peak_t, np.exp(-(t - peak_t) / tau_rel), 1.0)
    return a * d


def noise_swish(rng, dur, lo, hi, atk, peak_t, tau_rel, start=0.0, order=2):
    n = int(round(SR * dur))
    x = bandpass(rng.standard_normal(n), lo, hi, order=order)
    return normalize(x * env_swell(dur, atk, peak_t, tau_rel, start), 1.0)


def pluck(freq, dur=0.6, tau=0.22, bright=0.5, seed=0, attack=0.003):
    """Additive plucked string (muted oud-like): decaying harmonics with a slight inharmonic stretch."""
    rng = np.random.default_rng(seed)
    t = t_axis(dur)
    x = np.zeros_like(t)
    nh = 12
    for h in range(1, nh + 1):
        fh = freq * h * (1.0 + 0.00035 * h * h)
        if fh > 4200.0:
            break
        amp = (1.0 / (h ** (1.15 - 0.35 * bright)))
        dec = tau / (1.0 + 0.42 * (h - 1))
        x += amp * np.sin(2.0 * np.pi * fh * t + rng.uniform(-0.25, 0.25)) * np.exp(-t / dec)
    # finger contact noise, soft
    nz = bandpass(rng.standard_normal(len(t)), 500.0, 2200.0, order=2)
    x += normalize(nz * np.exp(-t / 0.006), 1.0) * 0.06 * (0.5 + 0.5 * bright)
    x = soft_attack(x, attack)
    return normalize(x, 1.0)


def frame_doum(f_hi=108.0, f_lo=66.0, dur=0.34, tau=0.095, second=0.18, attack=0.004):
    t = t_axis(dur)
    f = f_lo + (f_hi - f_lo) * np.exp(-t / 0.035)
    x = np.sin(2.0 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau)
    x += second * np.sin(2.0 * np.pi * (f_hi * 1.9) * t) * np.exp(-t / (tau * 0.45))
    x = soft_attack(x, attack)
    return normalize(fade_out(x, 0.05), 1.0)


def frame_tek(freq=330.0, dur=0.10, tau=0.022, noise=0.35):
    rng = np.random.default_rng(77)
    t = t_axis(dur)
    x = np.sin(2.0 * np.pi * freq * t + 0.3) * np.exp(-t / tau) * 0.6 + \
        0.35 * np.sin(2.0 * np.pi * freq * 1.52 * t) * np.exp(-t / (tau * 0.6))
    x += normalize(bandpass(rng.standard_normal(len(t)), 700.0, 2400.0, order=2) * np.exp(-t / 0.006), 1.0) * noise
    return normalize(soft_attack(fade_out(x, 0.02), 0.0015), 1.0)


def hoo(freq, dur, atk=0.08, tau=0.30, hold=0.15, vib_rate=4.6, vib_depth=0.006, breath=0.22, second=0.32, seed=0):
    """Soft breathy vowel "hoo": sine + second harmonic with gentle vibrato and low breath noise."""
    rng = np.random.default_rng(seed)
    t = t_axis(dur)
    vib = 1.0 + vib_depth * np.sin(2.0 * np.pi * vib_rate * t + rng.uniform(0.0, TAU))
    ph = 2.0 * np.pi * np.cumsum(freq * vib) / SR
    env = sstep(t / max(atk, 1e-4))
    env *= np.where(t > hold, np.exp(-(t - hold) / tau), 1.0)
    env *= (1.0 - sstep((t - (dur - 0.05)) / 0.05))
    tone = np.sin(ph) + second * np.sin(2.0 * ph + 0.4) + 0.10 * np.sin(3.0 * ph + 0.9)
    br = bandpass(rng.standard_normal(len(t)), freq * 1.6, min(2400.0, freq * 6.0), order=2)
    x = (tone + normalize(br, 1.0) * breath) * env
    return normalize(x, 1.0)


# ---------------------------------------------------------------------------------------------------------------
# Set A - "Bandagens de Linho" (linen swishes + frame drum + muted plucked string)
# ---------------------------------------------------------------------------------------------------------------

def set_a():
    out = {}
    D3, A3 = 146.83, 220.0
    D4, A4 = 293.66, 440.0
    rng = np.random.default_rng(101)

    # aim (0.92 s): drum doum + rising pluck D3 -> A3 + soft cloth flutter + tek
    total = 0.92
    n = int(round(SR * total))
    x = np.zeros(n)
    place(x, frame_doum(110.0, 66.0, 0.36, tau=0.105, second=0.20, attack=0.006), 0.0, 0.58)
    place(x, pluck(D3, 0.74, tau=0.27, bright=0.45, seed=11), 0.085, 0.50)
    place(x, pluck(A3, 0.62, tau=0.23, bright=0.50, seed=12), 0.205, 0.42)
    place(x, frame_tek(330.0, 0.10, 0.022, noise=0.28), 0.300, 0.17)
    x += noise_swish(rng, total, 350.0, 1600.0, atk=0.05, peak_t=0.22, tau_rel=0.26, start=0.01) * 0.15
    x += noise_swish(rng, total, 600.0, 2400.0, atk=0.12, peak_t=0.42, tau_rel=0.20, start=0.05) * 0.045
    x = lowpass(x, 5200.0, order=2)
    x = sat(x, 1.10)
    out["aim"] = fade_out(x, 0.24)

    # pick (0.20 s): cloth tick + muted D4 pluck + soft finger thump
    total = 0.20
    n = int(round(SR * total))
    x = np.zeros(n)
    place(x, noise_burst(rng, 0.05, 700.0, 2200.0, tau=0.0065), 0.0, 0.32)
    t = t_axis(0.08)
    fth = np.sin(2.0 * np.pi * (90.0 + 60.0 * np.exp(-t / 0.02)) * t) * np.exp(-t / 0.028)
    place(x, soft_attack(fth, 0.002), 0.0, 0.36)
    place(x, pluck(D4, 0.19, tau=0.075, bright=0.55, seed=21), 0.002, 0.86)
    x = lowpass(x, 6200.0, order=2)
    out["pick"] = fade_out(x, 0.035)

    # wrap (1.50 s): swelling low drone + 6 wrapping cloth swishes + cinch (snap + pluck) at 1.34 s
    total = 1.50
    n = int(round(SR * total))
    x = np.zeros(n)
    tt = t_axis(total)
    drone_env = sstep(tt / 0.30) * (1.0 - sstep((tt - 1.20) / 0.26))
    drone = (np.sin(2.0 * np.pi * 73.42 * tt) * 0.55 + np.sin(2.0 * np.pi * 110.0 * tt + 0.4) * 0.40
             + np.sin(2.0 * np.pi * 146.83 * tt + 1.1) * 0.18)
    x += drone * drone_env * 0.20
    swishes = [(0.04, 380.0, 1050.0, 0.25), (0.27, 520.0, 1400.0, 0.29), (0.50, 400.0, 1200.0, 0.32),
               (0.74, 560.0, 1550.0, 0.34), (0.98, 430.0, 1250.0, 0.36), (1.20, 600.0, 1700.0, 0.34)]
    for t0, lo, hi, g in swishes:
        sw = noise_swish(rng, 0.26, lo, hi, atk=0.055, peak_t=0.085, tau_rel=0.085)
        tsw = t_axis(0.26)
        sw = sw * (0.82 + 0.18 * np.sin(2.0 * np.pi * 21.0 * tsw + t0 * 30.0))
        place(x, sw, t0, g)
    place(x, pluck(D3, 0.24, tau=0.10, bright=0.45, seed=31), 0.27, 0.17)
    place(x, pluck(A3, 0.24, tau=0.095, bright=0.5, seed=32), 0.74, 0.17)
    place(x, pluck(D3, 0.22, tau=0.085, bright=0.5, seed=33), 1.18, 0.20)
    # cinch: two quick cloth snaps + closing pluck D4
    place(x, noise_burst(rng, 0.05, 800.0, 2300.0, tau=0.0075), 1.335, 0.36)
    place(x, noise_burst(rng, 0.05, 650.0, 1900.0, tau=0.0090), 1.378, 0.26)
    place(x, pluck(D4, 0.17, tau=0.075, bright=0.55, seed=34), 1.34, 0.48)
    x = lowpass(x, 5400.0, order=2)
    x = sat(x, 1.12)
    out["wrap"] = fade_out(x, 0.075)

    # ready (0.36 s): drum doum + linen fwoomp + pluck A3
    total = 0.36
    n = int(round(SR * total))
    x = np.zeros(n)
    place(x, frame_doum(150.0, 78.0, 0.32, tau=0.085, second=0.22, attack=0.003), 0.0, 0.82)
    place(x, modal([230.0, 380.0], [0.5, 0.25], [0.032, 0.020], 0.12, attack=0.002, seed=41), 0.0, 0.26)
    place(x, noise_swish(rng, 0.30, 380.0, 1700.0, atk=0.028, peak_t=0.055, tau_rel=0.085), 0.004, 0.56)
    place(x, pluck(A3, 0.34, tau=0.14, bright=0.50, seed=42), 0.004, 0.42)
    x = lowpass(x, 5600.0, order=2)
    x = sat(x, 1.15)
    out["ready"] = fade_out(x, 0.05)

    # step (0.26 s): soft cloth shuffle + muffled low tap
    total = 0.26
    n = int(round(SR * total))
    x = np.zeros(n)
    place(x, noise_swish(rng, 0.25, 380.0, 1500.0, atk=0.036, peak_t=0.072, tau_rel=0.085), 0.0, 0.86)
    place(x, noise_burst(rng, 0.05, 600.0, 1800.0, tau=0.012), 0.018, 0.34)
    t = t_axis(0.14)
    body = np.sin(2.0 * np.pi * np.cumsum(85.0 + 45.0 * np.exp(-t / 0.025)) / SR) * np.exp(-t / 0.042)
    place(x, soft_attack(body, 0.003), 0.0, 0.46)
    x = lowpass(x, 4200.0, order=2)
    out["step"] = fade_out(x, 0.06)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Set B - "Selo do Sarcofago" (stone knocks/scrapes + dull bronze G/D)
# ---------------------------------------------------------------------------------------------------------------

def set_b():
    out = {}
    G2, D3, G3, D4, A4 = 98.0, 146.83, 196.0, 293.66, 440.0
    rng = np.random.default_rng(202)

    def stone_knock(f1, dur, tau1=0.05, bright=0.55, seed=0):
        x = modal([f1, f1 * 1.62, f1 * 2.55], [1.0, 0.55, 0.28 + 0.2 * bright], [tau1, tau1 * 0.62, tau1 * 0.42],
                  dur, attack=0.0012, seed=seed, detune=0.004)
        sm = noise_burst(rng, min(dur, 0.06), f1 * 1.2, min(2800.0, f1 * 4.5), tau=0.007)
        place(x, sm, 0.0, 0.32 + 0.15 * bright)
        return normalize(x, 1.0)

    def bronze(freq, dur, tau=0.36, gain_hi=1.0, seed=0):
        # dull bronze: inharmonic partials low-passed, soft attack, slow beat
        x = modal([freq, freq * 2.0, freq * 2.74, freq * 3.9], [1.0, 0.40, 0.24 * gain_hi, 0.10 * gain_hi],
                  [tau, tau * 0.60, tau * 0.42, tau * 0.28], dur, attack=0.004, seed=seed, detune=0.0022)
        return normalize(x, 1.0)

    # aim (0.96 s): stone knock + low scrape + dull bronze G3 bell with D4 fifth
    total = 0.96
    n = int(round(SR * total))
    x = np.zeros(n)
    place(x, stone_knock(175.0, 0.42, 0.09, 0.5, seed=51), 0.0, 0.60)
    x += noise_swish(rng, total, 180.0, 900.0, atk=0.04, peak_t=0.085, tau_rel=0.42, start=0.0) * 0.17
    place(x, bronze(G3, 0.92, tau=0.40, seed=52), 0.006, 0.66)
    place(x, bronze(D4, 0.72, tau=0.28, gain_hi=0.6, seed=53), 0.050, 0.24)
    tt = t_axis(total)
    x += np.sin(2.0 * np.pi * G2 * tt) * np.exp(-tt / 0.32) * sstep(tt / 0.006) * 0.30
    x = lowpass(x, 3800.0, order=2)
    x = sat(x, 1.12)
    out["aim"] = fade_out(x, 0.30)

    # pick (0.20 s): stone tok (dry, resonant)
    total = 0.20
    n = int(round(SR * total))
    x = np.zeros(n)
    place(x, stone_knock(520.0, 0.19, 0.034, 0.6, seed=61), 0.0, 0.92)
    t = t_axis(0.09)
    thock = np.sin(2.0 * np.pi * np.cumsum(120.0 + 75.0 * np.exp(-t / 0.018)) / SR) * np.exp(-t / 0.036)
    place(x, soft_attack(thock, 0.002), 0.0, 0.52)
    x = lowpass(x, 5000.0, order=2)
    out["pick"] = fade_out(x, 0.035)

    # wrap (1.50 s): 6 stone-grinding rotations + low G/D drone + rising bronze shimmer + seating clack at 1.36 s
    total = 1.50
    n = int(round(SR * total))
    x = np.zeros(n)
    tt = t_axis(total)
    wrap_env = sstep(tt / 0.12) * (1.0 - sstep((tt - 1.26) / 0.14))
    rot = (np.abs(np.sin(np.pi * (tt + 0.02) / 0.2333)) ** 1.6)
    g1 = bandpass(rng.standard_normal(n), 240.0, 900.0, order=2)
    g2 = bandpass(rng.standard_normal(n), 450.0, 1500.0, order=2)
    grind = normalize(g1, 1.0) * (0.22 + 0.78 * rot) * wrap_env
    grind += normalize(g2, 1.0) * (0.20 + 0.55 * (1.0 - rot)) * wrap_env * 0.42
    x += normalize(grind, 1.0) * 0.45
    drone_env = sstep(tt / 0.28) * (1.0 - sstep((tt - 1.20) / 0.22))
    drone = np.sin(2.0 * np.pi * G2 * tt) * 0.60 + np.sin(2.0 * np.pi * D3 * tt + 0.5) * 0.42
    x += drone * drone_env * 0.25
    shim_env = sstep((tt - 0.45) / 0.65) * (1.0 - sstep((tt - 1.24) / 0.12))
    shim = (np.sin(2.0 * np.pi * D4 * tt) * 0.55 + np.sin(2.0 * np.pi * A4 * tt + 0.6) * 0.30
            + np.sin(2.0 * np.pi * G3 * tt) * 0.35) * (0.92 + 0.08 * np.sin(2.0 * np.pi * 4.0 * tt))
    x += shim * shim_env * 0.16
    # seating clack + low thud
    place(x, stone_knock(210.0, 0.22, 0.050, 0.65, seed=71), 1.355, 0.64)
    t = t_axis(0.13)
    thud = np.sin(2.0 * np.pi * np.cumsum(68.0 + 46.0 * np.exp(-t / 0.03)) / SR) * np.exp(-t / 0.06)
    place(x, soft_attack(thud, 0.003), 1.36, 0.46)
    x = lowpass(x, 3800.0, order=2)
    x = sat(x, 1.12)
    out["wrap"] = fade_out(x, 0.075)

    # ready (0.38 s): deep stone thud + modal knock + dull bronze hum
    total = 0.38
    n = int(round(SR * total))
    x = np.zeros(n)
    t = t_axis(0.34)
    thud = np.sin(2.0 * np.pi * np.cumsum(60.0 + 75.0 * np.exp(-t / 0.040)) / SR) * np.exp(-t / 0.10)
    place(x, normalize(soft_attack(thud, 0.003), 1.0), 0.0, 0.86)
    place(x, modal([160.0, 245.0, 395.0], [1.0, 0.5, 0.25], [0.060, 0.040, 0.026], 0.30, attack=0.0015, seed=81), 0.0, 0.50)
    place(x, bronze(G3, 0.36, tau=0.16, gain_hi=0.7, seed=82), 0.006, 0.36)
    place(x, noise_burst(rng, 0.05, 300.0, 1400.0, tau=0.05, attack=0.01), 0.02, 0.20)
    x = lowpass(x, 3900.0, order=2)
    x = sat(x, 1.15)
    out["ready"] = fade_out(x, 0.05)

    # step (0.26 s): short granite scrape + modal click + low tap
    total = 0.26
    n = int(round(SR * total))
    x = np.zeros(n)
    place(x, noise_swish(rng, 0.24, 300.0, 1300.0, atk=0.022, peak_t=0.045, tau_rel=0.075), 0.0, 0.76)
    place(x, modal([240.0, 420.0], [1.0, 0.45], [0.030, 0.018], 0.12, attack=0.0012, seed=91), 0.010, 0.52)
    t = t_axis(0.12)
    tap = np.sin(2.0 * np.pi * np.cumsum(95.0 + 55.0 * np.exp(-t / 0.02)) / SR) * np.exp(-t / 0.036)
    place(x, soft_attack(tap, 0.002), 0.0, 0.50)
    x = lowpass(x, 3900.0, order=2)
    out["step"] = fade_out(x, 0.06)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Set C - "Sopro do Duat" (dark airy swells + hollow taps + muffled breathy choir)
# ---------------------------------------------------------------------------------------------------------------

def set_c():
    out = {}
    D3, A3, D4 = 146.83, 220.0, 293.66
    rng = np.random.default_rng(303)

    def hollow_knock(f1, dur, tau1=0.045, seed=0):
        x = modal([f1, f1 * 1.78, f1 * 3.0], [1.0, 0.50, 0.22], [tau1, tau1 * 0.62, tau1 * 0.36], dur,
                  attack=0.002, seed=seed, detune=0.005)
        return normalize(x, 1.0)

    # aim (1.00 s): rising dark air swell + breathy "hoo" (D3+A3) + soft hollow tap
    total = 1.00
    n = int(round(SR * total))
    x = np.zeros(n)
    x += noise_swish(rng, total, 260.0, 1400.0, atk=0.28, peak_t=0.33, tau_rel=0.24, start=0.02) * 0.56
    x += noise_swish(rng, total, 700.0, 2400.0, atk=0.30, peak_t=0.36, tau_rel=0.18, start=0.04) * 0.20
    place(x, hollow_knock(180.0, 0.16, 0.050, seed=101), 0.02, 0.30)
    place(x, hoo(D3, 0.86, atk=0.14, tau=0.36, hold=0.34, vib_rate=4.6, vib_depth=0.006, breath=0.24, seed=111), 0.06, 0.52)
    place(x, hoo(A3, 0.80, atk=0.16, tau=0.32, hold=0.34, vib_rate=4.35, vib_depth=0.007, breath=0.22, seed=112), 0.09, 0.36)
    x = lowpass(x, 4600.0, order=2)
    x = sat(x, 1.10)
    out["aim"] = fade_out(x, 0.22)

    # pick (0.20 s): hollow knock + soft air whisper
    total = 0.20
    n = int(round(SR * total))
    x = np.zeros(n)
    place(x, hollow_knock(230.0, 0.19, 0.046, seed=121), 0.0, 0.90)
    place(x, noise_swish(rng, 0.16, 600.0, 2000.0, atk=0.012, peak_t=0.028, tau_rel=0.050), 0.0, 0.40)
    x = lowpass(x, 5000.0, order=2)
    out["pick"] = fade_out(x, 0.035)

    # wrap (1.50 s): swirling dark air (two rotating noise streams) + breathy choir swell + hollow puff at 1.34 s
    total = 1.50
    n = int(round(SR * total))
    x = np.zeros(n)
    tt = t_axis(total)
    wrap_env = sstep(tt / 0.10) * (1.0 - sstep((tt - 1.27) / 0.15))
    rot1 = 0.42 + 0.58 * (0.5 + 0.5 * np.sin(2.0 * np.pi * (tt - 0.075) / 0.30)) ** 1.5
    rot2 = 0.42 + 0.58 * (0.5 + 0.5 * np.sin(2.0 * np.pi * (tt - 0.125) / 0.25 + np.pi)) ** 1.5
    s1 = bandpass(rng.standard_normal(n), 280.0, 850.0, order=2)
    s2 = bandpass(rng.standard_normal(n), 620.0, 1750.0, order=2)
    s3 = bandpass(rng.standard_normal(n), 950.0, 2500.0, order=2)
    swirl = normalize(s1, 1.0) * rot1 * wrap_env
    swirl += normalize(s2, 1.0) * rot2 * wrap_env * 0.60
    swirl += normalize(s3, 1.0) * sstep((tt - 0.45) / 0.7) * wrap_env * 0.26
    x += normalize(swirl, 1.0) * 0.43
    ch_env = sstep((tt - 0.10) / 0.40) * (1.0 - sstep((tt - 1.24) / 0.20))
    choir = (hoo(D3, total, atk=0.30, tau=1.0, hold=1.20, vib_rate=4.2, vib_depth=0.007, breath=0.16, seed=131)
             * 0.55 + hoo(A3, total, atk=0.32, tau=1.0, hold=1.20, vib_rate=4.05, vib_depth=0.008, breath=0.14, seed=132) * 0.38
             + hoo(D4, total, atk=0.36, tau=1.0, hold=1.18, vib_rate=4.4, vib_depth=0.006, breath=0.10, seed=133) * 0.20)
    x += choir * ch_env * 0.19
    # hollow closing puff + soft thump
    place(x, noise_swish(rng, 0.16, 350.0, 1400.0, atk=0.022, peak_t=0.05, tau_rel=0.06), 1.335, 0.48)
    t = t_axis(0.12)
    puff = np.sin(2.0 * np.pi * np.cumsum(75.0 + 45.0 * np.exp(-t / 0.03)) / SR) * np.exp(-t / 0.05)
    place(x, soft_attack(puff, 0.004), 1.34, 0.42)
    x = lowpass(x, 4600.0, order=2)
    x = sat(x, 1.10)
    out["wrap"] = fade_out(x, 0.07)

    # ready (0.36 s): hollow low thump + breathy hoo (D3+A3) + two dry bone ticks
    total = 0.36
    n = int(round(SR * total))
    x = np.zeros(n)
    t = t_axis(0.32)
    thump = np.sin(2.0 * np.pi * np.cumsum(72.0 + 72.0 * np.exp(-t / 0.035)) / SR) * np.exp(-t / 0.085)
    place(x, normalize(soft_attack(thump, 0.003), 1.0), 0.0, 0.82)
    place(x, modal([200.0, 330.0], [1.0, 0.42], [0.050, 0.030], 0.20, attack=0.002, seed=141), 0.0, 0.36)
    place(x, hoo(D3, 0.34, atk=0.03, tau=0.15, hold=0.07, vib_rate=5.0, vib_depth=0.005, breath=0.36, seed=142), 0.004, 0.50)
    place(x, hoo(A3, 0.32, atk=0.032, tau=0.14, hold=0.07, vib_rate=4.7, vib_depth=0.005, breath=0.30, seed=143), 0.006, 0.30)
    place(x, modal([720.0, 980.0], [1.0, 0.5], [0.012, 0.009], 0.05, attack=0.001, seed=144), 0.055, 0.15)
    place(x, modal([820.0, 1060.0], [1.0, 0.5], [0.011, 0.008], 0.05, attack=0.001, seed=145), 0.115, 0.11)
    x = lowpass(x, 4200.0, order=2)
    x = sat(x, 1.12)
    out["ready"] = fade_out(x, 0.05)

    # step (0.26 s): soft airy shuffle + faint hollow knock
    total = 0.26
    n = int(round(SR * total))
    x = np.zeros(n)
    place(x, noise_swish(rng, 0.25, 500.0, 1700.0, atk=0.036, peak_t=0.070, tau_rel=0.085), 0.0, 0.82)
    place(x, modal([185.0, 315.0], [1.0, 0.40], [0.036, 0.020], 0.13, attack=0.004, seed=151), 0.004, 0.46)
    x = lowpass(x, 3900.0, order=2)
    out["step"] = fade_out(x, 0.06)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Previews / reference
# ---------------------------------------------------------------------------------------------------------------

def pitch_resample(x, pitch):
    if abs(pitch - 1.0) < 1e-9:
        return x
    n_out = int(round(len(x) / pitch))
    return np.interp(np.arange(n_out) * pitch, np.arange(len(x)), x)


def db_lin(db):
    return 10.0 ** (db / 20.0)


def timeline(total_sec, events):
    dst = np.zeros(int(round(SR * total_sec)))
    for t0, arr, gain in events:
        place(dst, arr, t0, gain)
    return dst


def load_duat(name, pitch=1.0, db=0.0):
    sr, x = read_wav(os.path.join(DUAT, name + ".wav"))
    x = pitch_resample(x, pitch)
    return x * db_lin(db)


def build_previews(kits, out_dir):
    previews = {}
    for key, kit in kits.items():
        ev = [(0.00, kit["aim"], db_lin(GAIN_AIM)),
              (1.00, pitch_resample(kit["pick"], PICK_PITCH[0]), db_lin(GAIN_PICK)),
              (1.30, pitch_resample(kit["pick"], PICK_PITCH[1]), db_lin(GAIN_PICK)),
              (1.60, pitch_resample(kit["pick"], PICK_PITCH[2]), db_lin(GAIN_PICK)),
              (1.90, kit["wrap"], db_lin(GAIN_WRAP)),
              (3.40, kit["ready"], db_lin(GAIN_READY)),
              (4.20, pitch_resample(kit["step"], STEP_PITCH[0]), db_lin(GAIN_STEP)),
              (4.96, pitch_resample(kit["step"], STEP_PITCH[1]), db_lin(GAIN_STEP)),
              (5.72, pitch_resample(kit["step"], STEP_PITCH[2]), db_lin(GAIN_STEP))]
        kit_prev = timeline(6.42, ev)
        previews[f"kit_{key}"] = kit_prev
        picks = timeline(1.30, [(0.0, pitch_resample(kit["pick"], PICK_PITCH[0]), db_lin(GAIN_PICK)),
                                (0.5, pitch_resample(kit["pick"], PICK_PITCH[1]), db_lin(GAIN_PICK)),
                                (1.0, pitch_resample(kit["pick"], PICK_PITCH[2]), db_lin(GAIN_PICK))])
        previews[f"picks_{key}"] = picks
        wr = timeline(2.62, [(0.0, kit["wrap"], db_lin(GAIN_WRAP)),
                             (1.50, pitch_resample(kit["ready"], 1.0), db_lin(GAIN_READY)),
                             (2.15, pitch_resample(kit["ready"], READY_WHITE_PITCH), db_lin(GAIN_READY))])
        previews[f"wrap_ready_{key}"] = wr
        steps = timeline(1.86, [(0.0, pitch_resample(kit["step"], STEP_PITCH[0]), db_lin(GAIN_STEP)),
                                (0.76, pitch_resample(kit["step"], STEP_PITCH[1]), db_lin(GAIN_STEP)),
                                (1.52, pitch_resample(kit["step"], STEP_PITCH[2]), db_lin(GAIN_STEP))])
        previews[f"steps_{key}"] = steps
    # current placeholders exactly as the game plays them today
    cur_aim = load_duat("cutin", 1.15, -4.0)
    cur_cast = load_duat("cutin", 0.95, -6.0)
    cur_pick = load_duat("land", 1.0, -6.0)
    cur_ready = load_duat("land", 1.04, -5.0)
    cur_white = load_duat("land", READY_WHITE_PITCH, -5.0)
    previews["kit_current"] = timeline(4.6, [(0.00, cur_aim, 1.0), (1.00, cur_pick, 1.0),
                                             (1.30, pitch_resample(cur_pick, 1.08 / 1.0), 1.0),
                                             (1.60, pitch_resample(cur_pick, 1.16 / 1.0), 1.0),
                                             (1.90, cur_cast, 1.0), (3.40, cur_ready, 1.0)])
    previews["picks_current"] = timeline(1.30, [(0.0, cur_pick, 1.0),
                                                (0.5, pitch_resample(cur_pick, 1.08), 1.0),
                                                (1.0, pitch_resample(cur_pick, 1.16), 1.0)])
    previews["wrap_ready_current"] = timeline(2.62, [(0.0, cur_cast, 1.0), (1.50, cur_ready, 1.0), (2.15, cur_white, 1.0)])
    previews["steps_current"] = np.zeros(int(round(SR * 1.0)))   # nothing plays today
    for name, arr in previews.items():
        write_wav(os.path.join(out_dir, name + ".wav"), arr, peak=0.85)
    return previews


def plot_charts(kits_raw, out_dir):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    bg = "#17110b"
    gold = "#f2b04a"
    cream = "#f6ead0"
    dim = "#cdbf9f"

    # 1. kit previews: 4 rows x 2 cols (waveform + spectrogram)
    kit_rows = [("Atual - cutin + land (sem som na bandagem nem nos passos)", "kit_current.wav"),
                ("A - Bandagens de Linho", "kit_A.wav"), ("B - Selo do Sarcofago", "kit_B.wav"),
                ("C - Sopro do Duat", "kit_C.wav")]
    fig, axes = plt.subplots(len(kit_rows), 2, figsize=(13.2, 2.15 * len(kit_rows)), dpi=95,
                             gridspec_kw={"width_ratios": [1.9, 1.0]})
    fig.patch.set_facecolor(bg)
    marks = [(0.0, "aim"), (1.0, "pick"), (1.6, "pick x3"), (1.9, "wrap 1.5 s"), (3.4, "ready"), (4.2, "steps 0.76 s")]
    for r, (label, fn) in enumerate(kit_rows):
        sr, x = read_wav(os.path.join(out_dir, fn))
        t = np.arange(len(x)) / sr
        ax = axes[r][0]
        ax.set_facecolor(bg)
        ax.plot(t, x, color=gold, linewidth=0.55)
        ax.fill_between(t, x, color=gold, alpha=0.18)
        if r == 0:
            for tm, nm in marks:
                ax.axvline(tm, color="#6b4a2a", linewidth=0.7, linestyle="--")
                ax.text(tm + 0.03, 0.86, nm, color=dim, fontsize=7.5, va="top")
        ax.set_xlim(0.0, 6.45)
        ax.set_ylim(-0.95, 0.95)
        ax.set_title(label, color=cream, fontsize=10.5, loc="left")
        ax.tick_params(colors=dim, labelsize=8)
        for s in ax.spines.values():
            s.set_color("#4a3a2c")
        ax.grid(color="#2c2017", linewidth=0.5)
        ax2 = axes[r][1]
        ax2.set_facecolor(bg)
        f, tspec, sxx = signal.spectrogram(x, fs=sr, nperseg=1024, noverlap=768, nfft=2048)
        keep = f <= 6000.0
        ax2.pcolormesh(tspec, f[keep] / 1000.0, 10.0 * np.log10(np.maximum(sxx[keep], 1e-12)), shading="auto",
                       cmap="magma", vmin=-95, vmax=-30)
        ax2.set_title("0-6 kHz", color=cream, fontsize=9.5, loc="left")
        ax2.tick_params(colors=dim, labelsize=8)
        for s in ax2.spines.values():
            s.set_color("#4a3a2c")
    axes[-1][0].set_xlabel("tempo (s)", color=dim, fontsize=8.5)
    fig.tight_layout()
    fig.savefig(os.path.join(out_dir, "chart_kits.png"), facecolor=bg)
    plt.close(fig)

    # 2. 15 raw beats: 3 rows (sets) x 5 cols (beats) waveforms
    beats = [("aim", "aim (abertura)"), ("pick", "pick (1 alvo)"), ("wrap", "wrap (1,5 s)"),
             ("ready", "ready (múmia pronta)"), ("step", "step (passo)")]
    fig, axes = plt.subplots(3, 5, figsize=(13.2, 5.4), dpi=95)
    fig.patch.set_facecolor(bg)
    sets = [("A - Bandagens de Linho", "A"), ("B - Selo do Sarcofago", "B"), ("C - Sopro do Duat", "C")]
    for r, (sname, sk) in enumerate(sets):
        for c, (beat, blab) in enumerate(beats):
            fn = os.path.join(out_dir, f"{sk}_{beat}.wav")
            sr, x = read_wav(fn)
            t = np.arange(len(x)) / sr
            ax = axes[r][c]
            ax.set_facecolor(bg)
            ax.plot(t, x, color=gold, linewidth=0.6)
            ax.fill_between(t, x, color=gold, alpha=0.18)
            ax.set_xlim(0.0, len(x) / sr)
            ax.set_ylim(-0.95, 0.95)
            ax.set_title(("%s  %.2f s" % (blab, len(x) / sr)).replace(".", ","), color=cream if r == 0 else dim,
                         fontsize=8.5, loc="left")
            ax.tick_params(colors=dim, labelsize=7)
            for s in ax.spines.values():
                s.set_color("#4a3a2c")
            if c == 0:
                ax.set_ylabel(sname.split(" - ")[0], color=cream, fontsize=11)
    fig.tight_layout()
    fig.savefig(os.path.join(out_dir, "chart_beats.png"), facecolor=bg)
    plt.close(fig)


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else OUT_DEFAULT
    os.makedirs(out_dir, exist_ok=True)
    kits_raw = {"A": set_a(), "B": set_b(), "C": set_c()}
    metrics = []
    for sk in ["A", "B", "C"]:
        for beat in ["aim", "pick", "wrap", "ready", "step"]:
            fn = f"{sk}_{beat}.wav"
            write_wav(os.path.join(out_dir, fn), kits_raw[sk][beat], peak=0.85)
            m = analyze(os.path.join(out_dir, fn))
            m["set"] = sk
            m["beat"] = beat
            metrics.append(m)
            print(f"{fn:14s} dur={m['dur']:.2f}s rms={m['rms']:.3f} peak={m['peak']:.2f} crest={m['crest_db']:.1f} "
                  f"cen={m['centroid_hz']:4d}Hz >3.5k={m['pct_gt_3500']:4.1f}% >2.5k={m['pct_gt_2500']:4.1f}% "
                  f"on50={m['time_to_50pct_env_ms']:.0f}ms aud={m['first_audible_s']:.2f}-{m['last_audible_s']:.2f}s")
    previews = build_previews(kits_raw, out_dir)
    pm = []
    for name in ["kit_current", "kit_A", "kit_B", "kit_C"]:
        m = analyze(os.path.join(out_dir, name + ".wav"))
        m["preview"] = name
        pm.append(m)
        print(f"{name:14s} dur={m['dur']:.2f}s rms={m['rms']:.3f} peak={m['peak']:.2f} cen={m['centroid_hz']:4d}Hz")
    with open(os.path.join(out_dir, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump({"beats": metrics, "previews": pm}, fh, ensure_ascii=False, indent=2)
    plot_charts(kits_raw, out_dir)
    print("written to", out_dir)


if __name__ == "__main__":
    main()
