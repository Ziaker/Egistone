"""Audio prototypes for Anubis's 3rd spell "Ankh of Return" / "Ankh do Retorno" (creator, 2026-12-19).

The spell in the 3D run is a drawing spell (ankh glyph, 2 strokes): after the cast the last 3 / 5 / 5 destroyed
blocks are offered on a picker INSIDE the board's top threshold for 3 s (time bar; turns red under 34%); picking
a chip enters the place phase, then tapping a board block revives that destroyed block there. If the 3 s run out
the charge is lost; with no destroyed blocks in history the cast shows "No recent block" and the charge is spent.
Dedicated sound beats (today: cutin for aim/cast, land for pick/place, shatter for expire/empty):
  aim     0.92-1.00 s  opens the slow-mo ankh drawing aim                    (hoje: cutin 1.15x -4 dB)
  cast    0.78-0.88 s  the glyph completes and the 3 s picker opens          (hoje: cutin 1.05x -6 dB; the
                       drawing-grade sound keeps playing on top from its own kit)
  pick    0.20-0.24 s  one destroyed-block chip is chosen                    (hoje: land 1.12x -5 dB)
  place   0.74-0.88 s  a board block is replaced by the chosen one (revive)   (hoje: land 0.86x -4 dB)
  warn    0.22-0.28 s  optional: the time bar turns red (~last 1 s of the picker)
  expire  0.55-0.70 s  the 3 s run out and the charge is lost                (hoje: shatter 0.7x -6 dB; also
                       usable lighter for the empty-history "No recent block" case)

Three coherent kits (A / B / C), warm mid-register, synthesized from scratch (no samples), 44.1 kHz mono 16-bit:
  A "Pulso do Ankh"     frame-drum heartbeat (lub-dub), muted plucks and a soft gold bell (D/A) - warm, hopeful
  B "Areia do Tempo"    sand cascades/trickles, pebble ticks, low wind and oud-like plucks (D/A) - granular
  C "Sopro do Retorno"  dark held air, hollow wood taps and breathy periodic choir (D/A) - continues the approved
                        "Sopro do Duat" palette of spell 1
Previews use the intended in-game gains: aim -4, cast -4, pick -5, place -3, warn -7, expire -5 dB.
Run: python tools/audio/anubis_ankh_sfx.py [out_dir]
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
OUT_DEFAULT = os.path.join(ROOT, "docs", "art-previews", "anubis-ankh-retorno-som-2026-12-19", "audio")
DUAT = os.path.join(ROOT, "assets", "audio", "duat")

GAIN_AIM = -4.0
GAIN_CAST = -4.0
GAIN_PICK = -5.0
GAIN_PLACE = -3.0
GAIN_WARN = -7.0
GAIN_EXPIRE = -5.0
PICKER_TIME = 3.0
WARN_FRAC = 0.34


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


def bandpass(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [max(20.0, lo), min(SR * 0.45, hi)], btype="bandpass", fs=SR, output="sos"), x)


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


def sat(x, drive=1.12):
    m = float(np.max(np.abs(x)))
    if m < 1e-12:
        return x
    return np.tanh(x / m * drive) / np.tanh(drive) * m


def write_wav(path, x, peak=0.85):
    x = normalize(np.asarray(x, dtype=np.float64), peak)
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
        x += a * np.sin(TAU * f * t + ph) * np.exp(-t / tau)
        if detune > 0.0:
            x += a * 0.35 * np.sin(TAU * f * (1.0 + detune) * t + ph + 0.7) * np.exp(-t / (tau * 0.85))
    return soft_attack(x, attack)


def noise_burst(rng, dur, lo, hi, tau, attack=0.0008):
    t = t_axis(dur)
    x = bandpass(rng.standard_normal(len(t)), lo, hi, order=2)
    env = np.exp(-t / tau) * sstep(t / max(attack, 1e-4)) * (1.0 - sstep((t - (dur - 0.012)) / 0.012))
    return normalize(x * env, 1.0)


def noise_swish(rng, dur, lo, hi, atk, peak_t, tau_rel, start=0.0, order=2):
    n = int(round(SR * dur))
    t = np.arange(n) / SR
    x = bandpass(rng.standard_normal(n), lo, hi, order=order)
    env = sstep((t - start) / max(atk, 1e-4))
    env *= np.where(t > peak_t, np.exp(-(t - peak_t) / max(tau_rel, 1e-4)), 1.0)
    tail = min(0.06, dur * 0.4)
    env *= 1.0 - sstep((t - (dur - tail)) / tail)
    return normalize(x * env, 1.0)


def pluck(freq, dur=0.6, tau=0.22, bright=0.5, seed=0, attack=0.003):
    rng = np.random.default_rng(seed)
    t = t_axis(dur)
    x = np.zeros_like(t)
    for h in range(1, 13):
        fh = freq * h * (1.0 + 0.00035 * h * h)
        if fh > 4200.0:
            break
        amp = 1.0 / (h ** (1.15 - 0.35 * bright))
        dec = tau / (1.0 + 0.42 * (h - 1))
        x += amp * np.sin(TAU * fh * t + rng.uniform(-0.25, 0.25)) * np.exp(-t / dec)
    nz = bandpass(rng.standard_normal(len(t)), 500.0, 2200.0, order=2)
    x += normalize(nz * np.exp(-t / 0.006), 1.0) * 0.06 * (0.5 + 0.5 * bright)
    return normalize(soft_attack(x, attack), 1.0)


def frame_doum(f_hi=108.0, f_lo=66.0, dur=0.34, tau=0.095, second=0.18, attack=0.004):
    t = t_axis(dur)
    f = f_lo + (f_hi - f_lo) * np.exp(-t / 0.035)
    x = np.sin(TAU * np.cumsum(f) / SR) * np.exp(-t / tau)
    x += second * np.sin(TAU * (f_hi * 1.9) * t) * np.exp(-t / (tau * 0.45))
    return normalize(fade_out(soft_attack(x, attack), 0.05), 1.0)


def frame_tek(freq=330.0, dur=0.10, tau=0.022, noise=0.35):
    rng = np.random.default_rng(77)
    t = t_axis(dur)
    x = np.sin(TAU * freq * t + 0.3) * np.exp(-t / tau) * 0.6 + \
        0.35 * np.sin(TAU * freq * 1.52 * t) * np.exp(-t / (tau * 0.6))
    x += normalize(bandpass(rng.standard_normal(len(t)), 700.0, 2400.0, order=2) * np.exp(-t / 0.006), 1.0) * noise
    return normalize(soft_attack(fade_out(x, 0.02), 0.0015), 1.0)


def gold_bell(freq, dur, tau=0.26, bright=0.45, seed=0, attack=0.003):
    """Warm small gold bell/mallet (kept below ~3.8 kHz so it never gets shrill)."""
    rng = np.random.default_rng(seed)
    t = t_axis(dur)
    x = np.zeros_like(t)
    for m, a, d in [(1.0, 1.0, 1.0), (2.0, 0.30 + 0.22 * bright, 0.60), (2.76, 0.13 + 0.14 * bright, 0.40),
                    (4.07, 0.04 + 0.08 * bright, 0.24)]:
        fk = freq * m
        if fk > 3800.0:
            continue
        x += a * np.sin(TAU * fk * t + rng.uniform(-0.3, 0.3)) * np.exp(-t / (tau * d))
    x += 0.35 * np.sin(TAU * freq * 1.0018 * t) * np.exp(-t / tau)
    nz = bandpass(rng.standard_normal(len(t)), 900.0, 2600.0, order=2)
    x += normalize(nz * np.exp(-t / 0.005), 1.0) * 0.05
    return normalize(soft_attack(fade_out(x, 0.05), attack), 1.0)


def ping_soft(freq, dur=0.26, tau=0.08, attack=0.003, partial=0.14):
    t = t_axis(dur)
    x = np.sin(TAU * freq * t) * np.exp(-t / tau)
    x += partial * np.sin(TAU * freq * 2.0 * t) * np.exp(-t / (tau * 0.55))
    return normalize(soft_attack(fade_out(x, 0.04), attack), 1.0)


def hoo(freq, dur, atk=0.08, tau=0.30, hold=0.15, vib_rate=4.6, vib_depth=0.006, breath=0.22, second=0.32, seed=0):
    rng = np.random.default_rng(seed)
    t = t_axis(dur)
    vib = 1.0 + vib_depth * np.sin(TAU * vib_rate * t + rng.uniform(0.0, TAU))
    ph = TAU * np.cumsum(freq * vib) / SR
    env = sstep(t / max(atk, 1e-4))
    env *= np.where(t > hold, np.exp(-(t - hold) / tau), 1.0)
    env *= (1.0 - sstep((t - (dur - 0.05)) / 0.05))
    tone = np.sin(ph) + second * np.sin(2.0 * ph + 0.4) + 0.10 * np.sin(3.0 * ph + 0.9)
    br = bandpass(rng.standard_normal(len(t)), freq * 1.6, min(2400.0, freq * 6.0), order=2)
    x = (tone + normalize(br, 1.0) * breath) * env
    return normalize(x, 1.0)


def hollow_knock(f1, dur, tau1=0.045, seed=0):
    x = modal([f1, f1 * 1.78, f1 * 3.0], [1.0, 0.50, 0.22], [tau1, tau1 * 0.62, tau1 * 0.36], dur,
              attack=0.002, seed=seed, detune=0.005)
    return normalize(x, 1.0)


def sand_grains(rng, total_sec, count, t0, t1, lo, hi, gmin, gmax, bias=0.5, tau_range=(0.008, 0.020)):
    """Granular sand texture: `count` tiny band-limited grains spread between t0 and t1 sec."""
    dst = np.zeros(int(round(SR * total_sec)))
    for _ in range(count):
        u = rng.random() ** (1.0 - 0.7 * (bias - 0.5))
        tc = t0 + (t1 - t0) * u
        dur = 0.045
        t = t_axis(dur)
        fc_lo = rng.uniform(lo, hi * 0.7)
        fc_hi = min(hi, fc_lo * rng.uniform(1.8, 3.0))
        g = bandpass(rng.standard_normal(len(t)), fc_lo, fc_hi, order=2)
        env = np.exp(-t / rng.uniform(*tau_range)) * sstep(t / 0.0008) * (1.0 - sstep((t - 0.032) / 0.013))
        place(dst, normalize(g * env, 1.0), max(0.0, tc), rng.uniform(gmin, gmax))
    return dst


# ---------------------------------------------------------------------------------------------------------------
# Set A - "Pulso do Ankh": heartbeat/frame drum + muted plucks + soft gold bell (D/A)
# ---------------------------------------------------------------------------------------------------------------

def set_a():
    out = {}
    D3, A3, D4, A4, D5, A5, D6 = 146.83, 220.0, 293.66, 440.0, 587.33, 880.0, 1174.66
    rng = np.random.default_rng(2101)

    # aim (0.92 s)
    total = 0.92
    x = np.zeros(int(round(SR * total)))
    place(x, frame_doum(104.0, 64.0, 0.34, tau=0.10, second=0.20, attack=0.006), 0.0, 0.52)
    place(x, pluck(D3, 0.74, tau=0.26, bright=0.46, seed=2111), 0.08, 0.46)
    place(x, pluck(A3, 0.64, tau=0.23, bright=0.50, seed=2112), 0.19, 0.38)
    place(x, pluck(D4, 0.56, tau=0.20, bright=0.52, seed=2113), 0.31, 0.32)
    place(x, gold_bell(D5, 0.52, tau=0.20, bright=0.42, seed=2114), 0.33, 0.18)
    place(x, frame_tek(336.0, 0.10, 0.022, noise=0.28), 0.42, 0.13)
    x += noise_swish(rng, total, 360.0, 1500.0, atk=0.06, peak_t=0.24, tau_rel=0.24, start=0.01) * 0.12
    x = lowpass(x, 5200.0, order=2)
    x = sat(x, 1.10)
    out["aim"] = fade_out(x, 0.24)

    # cast (0.84 s): warm call: doum + bell chord D4/A4/D5 + pluck A3 + soft air
    total = 0.84
    x = np.zeros(int(round(SR * total)))
    place(x, frame_doum(140.0, 70.0, 0.34, tau=0.09, second=0.20, attack=0.004), 0.0, 0.60)
    place(x, gold_bell(D4, 0.80, tau=0.27, bright=0.40, seed=2121), 0.006, 0.40)
    place(x, gold_bell(A4, 0.74, tau=0.25, bright=0.45, seed=2122), 0.030, 0.34)
    place(x, gold_bell(D5, 0.68, tau=0.23, bright=0.48, seed=2123), 0.054, 0.30)
    place(x, pluck(A3, 0.62, tau=0.24, bright=0.50, seed=2124), 0.018, 0.36)
    place(x, frame_tek(310.0, 0.11, 0.024, noise=0.28), 0.30, 0.15)
    x += noise_swish(rng, total, 380.0, 1600.0, atk=0.07, peak_t=0.14, tau_rel=0.20) * 0.20
    x = lowpass(x, 5600.0, order=2)
    x = sat(x, 1.12)
    out["cast"] = fade_out(x, 0.16)

    # pick (0.21 s): wooden pluck tick + A4 pluck + finger thump
    total = 0.21
    x = np.zeros(int(round(SR * total)))
    place(x, modal([560.0, 840.0, 1260.0], [1.0, 0.48, 0.22], [0.030, 0.018, 0.010], 0.15, attack=0.0012, seed=2131), 0.0, 0.55)
    place(x, pluck(A4, 0.20, tau=0.065, bright=0.52, seed=2132), 0.002, 0.82)
    t = t_axis(0.08)
    fth = np.sin(TAU * np.cumsum(88.0 + 58.0 * np.exp(-t / 0.02)) / SR) * np.exp(-t / 0.028)
    place(x, soft_attack(fth, 0.002), 0.0, 0.32)
    x = lowpass(x, 5800.0, order=2)
    out["pick"] = fade_out(x, 0.035)

    # place (0.84 s): revival: lub-dub heartbeat + rising D4-A4-D5 plucks + gold bell + glints
    total = 0.84
    x = np.zeros(int(round(SR * total)))
    place(x, frame_doum(112.0, 66.0, 0.34, tau=0.09, second=0.22, attack=0.004), 0.0, 0.74)
    place(x, frame_doum(98.0, 60.0, 0.32, tau=0.085, second=0.18, attack=0.005), 0.155, 0.42)
    place(x, pluck(D4, 0.52, tau=0.20, bright=0.52, seed=2141), 0.020, 0.42)
    place(x, pluck(A4, 0.50, tau=0.19, bright=0.54, seed=2142), 0.095, 0.38)
    place(x, pluck(D5, 0.48, tau=0.18, bright=0.56, seed=2143), 0.170, 0.34)
    place(x, gold_bell(D5, 0.62, tau=0.28, bright=0.45, seed=2144), 0.105, 0.24)
    place(x, gold_bell(A5, 0.56, tau=0.24, bright=0.42, seed=2145), 0.160, 0.17)
    place(x, ping_soft(D6, 0.26, 0.085, 0.003, 0.10), 0.255, 0.065)
    place(x, ping_soft(A5, 0.24, 0.08, 0.003, 0.10), 0.325, 0.055)
    x += noise_swish(rng, total, 420.0, 1700.0, atk=0.08, peak_t=0.14, tau_rel=0.24) * 0.16
    x = lowpass(x, 5600.0, order=2)
    x = sat(x, 1.15)
    out["place"] = fade_out(x, 0.14)

    # warn (0.24 s): quick double low frame pulse (tempo acabando)
    total = 0.24
    x = np.zeros(int(round(SR * total)))
    place(x, frame_doum(150.0, 88.0, 0.16, tau=0.045, second=0.20, attack=0.003), 0.0, 0.66)
    place(x, frame_doum(140.0, 82.0, 0.16, tau=0.042, second=0.18, attack=0.003), 0.092, 0.56)
    place(x, frame_tek(300.0, 0.08, 0.018, noise=0.25), 0.0, 0.16)
    x = lowpass(x, 4200.0, order=2)
    out["warn"] = fade_out(x, 0.05)

    # expire (0.66 s): weak heartbeat + falling dark plucks A3 -> F3 + hush
    total = 0.66
    x = np.zeros(int(round(SR * total)))
    place(x, frame_doum(96.0, 58.0, 0.34, tau=0.10, second=0.16, attack=0.007), 0.0, 0.52)
    place(x, pluck(A3, 0.46, tau=0.20, bright=0.36, seed=2151), 0.0, 0.38)
    place(x, pluck(174.61, 0.48, tau=0.22, bright=0.32, seed=2152), 0.175, 0.34)
    x += noise_swish(rng, total, 300.0, 1000.0, atk=0.06, peak_t=0.12, tau_rel=0.24) * 0.14
    place(x, modal([165.0, 260.0], [1.0, 0.4], [0.05, 0.03], 0.18, attack=0.004, seed=2153), 0.30, 0.16)
    x = lowpass(x, 4200.0, order=2)
    x = sat(x, 1.08)
    out["expire"] = fade_out(x, 0.16)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Set B - "Areia do Tempo": sand cascades/trickles + pebble ticks + low wind + oud-like plucks (D/A)
# ---------------------------------------------------------------------------------------------------------------

def set_b():
    out = {}
    D3, A3, D4, A4, D5 = 146.83, 220.0, 293.66, 440.0, 587.33
    rng = np.random.default_rng(2202)

    # aim (0.96 s): low wind swell + sand trickle + plucks D3 -> A3
    total = 0.96
    x = np.zeros(int(round(SR * total)))
    x += noise_swish(rng, total, 180.0, 680.0, atk=0.18, peak_t=0.30, tau_rel=0.32, start=0.02) * 0.34
    place(x, sand_grains(rng, total, 18, 0.02, 0.72, 1100.0, 2800.0, 0.12, 0.26, bias=0.75), 0.0, 0.85)
    place(x, pluck(D3, 0.72, tau=0.26, bright=0.44, seed=2211), 0.05, 0.42)
    place(x, pluck(A3, 0.62, tau=0.23, bright=0.48, seed=2212), 0.21, 0.34)
    place(x, frame_tek(322.0, 0.10, 0.022, noise=0.26), 0.34, 0.12)
    x += noise_swish(rng, total, 420.0, 1600.0, atk=0.10, peak_t=0.24, tau_rel=0.22) * 0.10
    x = lowpass(x, 4800.0, order=2)
    x = sat(x, 1.08)
    out["aim"] = fade_out(x, 0.22)

    # cast (0.86 s): sand swirl burst + granular scatter + doum + pluck chord D3/A3/D4
    total = 0.86
    x = np.zeros(int(round(SR * total)))
    place(x, frame_doum(112.0, 66.0, 0.34, tau=0.09, second=0.20, attack=0.004), 0.0, 0.48)
    x += noise_swish(rng, total, 520.0, 2000.0, atk=0.04, peak_t=0.12, tau_rel=0.26, start=0.0) * 0.46
    place(x, sand_grains(rng, total, 26, 0.0, 0.50, 1200.0, 2900.0, 0.12, 0.30, bias=0.8), 0.0, 0.80)
    place(x, pluck(D3, 0.74, tau=0.26, bright=0.46, seed=2221), 0.012, 0.40)
    place(x, pluck(A3, 0.66, tau=0.24, bright=0.50, seed=2222), 0.065, 0.34)
    place(x, pluck(D4, 0.58, tau=0.21, bright=0.52, seed=2223), 0.120, 0.28)
    place(x, modal([420.0, 660.0], [1.0, 0.45], [0.03, 0.018], 0.14, attack=0.0015, seed=2224), 0.02, 0.20)
    place(x, frame_tek(300.0, 0.11, 0.022, noise=0.28), 0.28, 0.13)
    x = lowpass(x, 5000.0, order=2)
    x = sat(x, 1.12)
    out["cast"] = fade_out(x, 0.16)

    # pick (0.22 s): pebble/bead clack + dry sand puff
    total = 0.22
    x = np.zeros(int(round(SR * total)))
    place(x, modal([620.0, 980.0, 1450.0], [1.0, 0.50, 0.24], [0.028, 0.017, 0.010], 0.16, attack=0.0011, seed=2231), 0.0, 0.86)
    t = t_axis(0.08)
    x[:len(t)] += np.sin(TAU * np.cumsum(95.0 + 55.0 * np.exp(-t / 0.02)) / SR) * np.exp(-t / 0.030) * soft_attack(np.ones(len(t)), 0.002) * 0.40
    place(x, sand_grains(rng, 0.10, 3, 0.0, 0.035, 1300.0, 2800.0, 0.10, 0.18, bias=0.5), 0.0, 0.9)
    x = lowpass(x, 5000.0, order=2)
    out["pick"] = fade_out(x, 0.035)

    # place (0.86 s): sand gathers + doum + rising D4-A4-D5 plucks + tek
    total = 0.86
    x = np.zeros(int(round(SR * total)))
    place(x, frame_doum(150.0, 74.0, 0.34, tau=0.09, second=0.22, attack=0.004), 0.02, 0.62)
    x += noise_swish(rng, total, 640.0, 2400.0, atk=0.06, peak_t=0.16, tau_rel=0.24, start=0.01) * 0.42
    x += noise_swish(rng, total, 220.0, 760.0, atk=0.10, peak_t=0.18, tau_rel=0.26) * 0.22
    place(x, sand_grains(rng, total, 22, 0.02, 0.44, 1100.0, 2700.0, 0.10, 0.26, bias=0.8), 0.0, 0.72)
    place(x, pluck(D4, 0.56, tau=0.21, bright=0.52, seed=2241), 0.040, 0.42)
    place(x, pluck(A4, 0.52, tau=0.19, bright=0.54, seed=2242), 0.110, 0.38)
    place(x, pluck(D5, 0.50, tau=0.18, bright=0.56, seed=2243), 0.180, 0.34)
    place(x, frame_tek(310.0, 0.11, 0.024, noise=0.28), 0.30, 0.16)
    place(x, gold_bell(A4, 0.50, tau=0.22, bright=0.42, seed=2244), 0.10, 0.16)
    x = lowpass(x, 5000.0, order=2)
    x = sat(x, 1.14)
    out["place"] = fade_out(x, 0.15)

    # warn (0.26 s): quick sand rattle (two short bursts) + low knock
    total = 0.26
    x = np.zeros(int(round(SR * total)))
    for t0, g in [(0.0, 0.75), (0.092, 0.62)]:
        nb = 0.11
        tn = t_axis(nb)
        env = sstep(tn / 0.008) * np.exp(-tn / 0.030) * (1.0 - sstep((tn - 0.075) / 0.035))
        for _ in range(3):
            gg = bandpass(rng.standard_normal(len(tn)), rng.uniform(1100.0, 1700.0), rng.uniform(2200.0, 3000.0), order=2)
            place(x, normalize(gg * env, 1.0), t0 + rng.uniform(0.0, 0.02), g * rng.uniform(0.30, 0.45))
    place(x, frame_doum(146.0, 86.0, 0.16, tau=0.045, second=0.18, attack=0.003), 0.0, 0.50)
    x = lowpass(x, 4600.0, order=2)
    out["warn"] = fade_out(x, 0.05)

    # expire (0.68 s): sand drains away (descending swish + thinning grains) + falling plucks A3 -> F3
    total = 0.68
    x = np.zeros(int(round(SR * total)))
    x += noise_swish(rng, total, 800.0, 1900.0, atk=0.04, peak_t=0.10, tau_rel=0.20, start=0.0) * 0.34
    place(x, noise_swish(rng, 0.46, 380.0, 900.0, atk=0.06, peak_t=0.12, tau_rel=0.22, start=0.02), 0.16, 0.42)
    place(x, sand_grains(rng, total, 20, 0.0, 0.55, 700.0, 1900.0, 0.10, 0.24, bias=0.25), 0.0, 0.75)
    place(x, frame_doum(94.0, 58.0, 0.32, tau=0.10, second=0.14, attack=0.008), 0.0, 0.42)
    place(x, pluck(A3, 0.46, tau=0.20, bright=0.34, seed=2251), 0.0, 0.38)
    place(x, pluck(174.61, 0.48, tau=0.22, bright=0.30, seed=2252), 0.185, 0.34)
    x += noise_swish(rng, total, 200.0, 620.0, atk=0.10, peak_t=0.20, tau_rel=0.26) * 0.18
    x = lowpass(x, 4200.0, order=2)
    x = sat(x, 1.08)
    out["expire"] = fade_out(x, 0.15)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Set C - "Sopro do Retorno": dark held air + hollow wood taps + breathy choir (D/A)
# ---------------------------------------------------------------------------------------------------------------

def set_c():
    out = {}
    D3, A3, D4, A4, D5, E5 = 146.83, 220.0, 293.66, 440.0, 587.33, 659.25
    rng = np.random.default_rng(2303)

    # aim (1.00 s)
    total = 1.00
    t = t_axis(total)
    x = np.zeros(len(t))
    x += noise_swish(rng, total, 250.0, 1350.0, atk=0.26, peak_t=0.32, tau_rel=0.24, start=0.02) * 0.52
    x += noise_swish(rng, total, 700.0, 2300.0, atk=0.28, peak_t=0.34, tau_rel=0.18, start=0.04) * 0.17
    place(x, hollow_knock(178.0, 0.16, 0.050, seed=2311), 0.02, 0.28)
    place(x, hoo(D3, 0.86, atk=0.14, tau=0.36, hold=0.34, vib_rate=4.6, vib_depth=0.006, breath=0.24, seed=2321), 0.06, 0.46)
    place(x, hoo(A3, 0.80, atk=0.16, tau=0.32, hold=0.34, vib_rate=4.35, vib_depth=0.007, breath=0.22, seed=2322), 0.09, 0.34)
    place(x, hoo(D4, 0.72, atk=0.18, tau=0.28, hold=0.32, vib_rate=4.2, vib_depth=0.006, breath=0.20, seed=2323), 0.12, 0.18)
    x = lowpass(x, 4400.0, order=2)
    x = sat(x, 1.10)
    out["aim"] = fade_out(x, 0.22)

    # cast (0.86 s): hollow thump + airy fwoosh + hoo D3/A3 + bone ticks
    total = 0.86
    x = np.zeros(int(round(SR * total)))
    t = t_axis(0.32)
    thump = np.sin(TAU * np.cumsum(68.0 + 77.0 * np.exp(-t / 0.038)) / SR) * np.exp(-t / 0.088)
    place(x, normalize(soft_attack(fade_out(thump, 0.04), 0.003), 1.0), 0.0, 0.72)
    place(x, modal([205.0, 340.0], [1.0, 0.42], [0.050, 0.030], 0.20, attack=0.002, seed=2331), 0.0, 0.34)
    place(x, noise_swish(rng, 0.48, 340.0, 1500.0, atk=0.018, peak_t=0.048, tau_rel=0.15), 0.0, 0.48)
    place(x, hoo(D3, 0.62, atk=0.026, tau=0.24, hold=0.10, vib_rate=4.8, vib_depth=0.005, breath=0.32, seed=2341), 0.008, 0.42)
    place(x, hoo(A3, 0.56, atk=0.030, tau=0.22, hold=0.10, vib_rate=4.5, vib_depth=0.005, breath=0.26, seed=2342), 0.022, 0.30)
    for t0, f0, g in [(0.055, 760.0, 0.12), (0.125, 920.0, 0.09)]:
        place(x, modal([f0, f0 * 1.5], [1.0, 0.4], [0.012, 0.008], 0.05, attack=0.001, seed=2350), t0, g)
    x = lowpass(x, 4300.0, order=2)
    x = sat(x, 1.14)
    out["cast"] = fade_out(x, 0.16)

    # pick (0.22 s): hollow wood/bone tick + small air puff + soft warm ping A4
    total = 0.22
    x = np.zeros(int(round(SR * total)))
    place(x, modal([380.0, 620.0, 980.0], [1.0, 0.52, 0.26], [0.034, 0.022, 0.012], 0.18, attack=0.0016, seed=2361), 0.0, 0.86)
    place(x, noise_swish(rng, 0.11, 520.0, 1600.0, atk=0.006, peak_t=0.016, tau_rel=0.030), 0.0, 0.34)
    place(x, ping_soft(A4, 0.20, tau=0.065, attack=0.003, partial=0.10), 0.004, 0.24)
    t = t_axis(0.08)
    x[:len(t)] += np.sin(TAU * 150.0 * t) * np.exp(-t / 0.028) * soft_attack(np.ones(len(t)), 0.002) * 0.28
    x = lowpass(x, 4200.0, order=2)
    out["pick"] = fade_out(x, 0.04)

    # place (0.86 s): returning breath: hollow thump + rising hoo D3/A3/D4 + air wash rising + bone ticks
    total = 0.86
    x = np.zeros(int(round(SR * total)))
    t = t_axis(0.30)
    thump = np.sin(TAU * np.cumsum(72.0 + 72.0 * np.exp(-t / 0.036)) / SR) * np.exp(-t / 0.085)
    place(x, normalize(soft_attack(fade_out(thump, 0.04), 0.003), 1.0), 0.0, 0.62)
    place(x, modal([198.0, 330.0], [1.0, 0.42], [0.048, 0.028], 0.20, attack=0.002, seed=2371), 0.0, 0.30)
    place(x, noise_swish(rng, 0.80, 380.0, 1700.0, atk=0.10, peak_t=0.20, tau_rel=0.28, start=0.02), 0.01, 0.36)
    place(x, noise_swish(rng, 0.72, 800.0, 2400.0, atk=0.12, peak_t=0.24, tau_rel=0.22, start=0.05), 0.02, 0.15)
    place(x, hoo(D3, 0.74, atk=0.045, tau=0.28, hold=0.14, vib_rate=4.6, vib_depth=0.006, breath=0.26, seed=2381), 0.010, 0.44)
    place(x, hoo(A3, 0.70, atk=0.055, tau=0.26, hold=0.14, vib_rate=4.4, vib_depth=0.006, breath=0.24, seed=2382), 0.045, 0.36)
    place(x, hoo(D4, 0.66, atk=0.070, tau=0.24, hold=0.14, vib_rate=4.25, vib_depth=0.006, breath=0.20, seed=2383), 0.085, 0.28)
    place(x, ping_soft(E5, 0.30, tau=0.11, attack=0.004, partial=0.10), 0.20, 0.10)
    for t0, f0, g in [(0.05, 820.0, 0.10), (0.14, 700.0, 0.08)]:
        place(x, modal([f0, f0 * 1.5], [1.0, 0.4], [0.012, 0.008], 0.05, attack=0.001, seed=2390), t0, g)
    x = lowpass(x, 4400.0, order=2)
    x = sat(x, 1.12)
    out["place"] = fade_out(x, 0.15)

    # warn (0.26 s): hollow double knock + short tense air huff
    total = 0.26
    x = np.zeros(int(round(SR * total)))
    place(x, modal([220.0, 380.0], [1.0, 0.45], [0.05, 0.03], 0.18, attack=0.002, seed=2401), 0.0, 0.52)
    place(x, modal([196.0, 340.0], [1.0, 0.45], [0.048, 0.028], 0.18, attack=0.002, seed=2402), 0.092, 0.46)
    place(x, noise_swish(rng, 0.14, 520.0, 1400.0, atk=0.012, peak_t=0.035, tau_rel=0.045), 0.076, 0.30)
    x = lowpass(x, 3800.0, order=2)
    out["warn"] = fade_out(x, 0.05)

    # expire (0.70 s): breath released and dying: descending hoo D3 -> A2 + two air bands + hollow thud + bone tick
    total = 0.70
    x = np.zeros(int(round(SR * total)))
    place(x, noise_swish(rng, 0.56, 420.0, 1500.0, atk=0.030, peak_t=0.070, tau_rel=0.20), 0.0, 0.46)
    place(x, noise_swish(rng, 0.62, 260.0, 760.0, atk=0.060, peak_t=0.14, tau_rel=0.24, start=0.02), 0.04, 0.34)
    t = t_axis(0.26)
    thud = np.sin(TAU * np.cumsum(64.0 + 60.0 * np.exp(-t / 0.035)) / SR) * np.exp(-t / 0.075)
    place(x, normalize(soft_attack(fade_out(thud, 0.04), 0.003), 1.0), 0.0, 0.40)
    place(x, hoo(D3, 0.46, atk=0.035, tau=0.17, hold=0.09, vib_rate=4.2, vib_depth=0.006, breath=0.30, seed=2411), 0.01, 0.36)
    place(x, hoo(110.0, 0.52, atk=0.055, tau=0.21, hold=0.12, vib_rate=3.9, vib_depth=0.006, breath=0.24, seed=2412), 0.11, 0.32)
    place(x, modal([700.0, 1050.0], [1.0, 0.4], [0.012, 0.008], 0.05, attack=0.001, seed=2413), 0.26, 0.10)
    x = lowpass(x, 4200.0, order=2)
    x = sat(x, 1.08)
    out["expire"] = fade_out(x, 0.13)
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
    return pitch_resample(x, pitch) * db_lin(db)


def build_previews(kits, out_dir):
    previews = {}
    for key, kit in kits.items():
        # win: aim 0.00, cast 0.90 (picker 3 s), pick 1.50, place 2.20
        win = timeline(2.20 + 0.92, [(0.00, kit["aim"], db_lin(GAIN_AIM)), (0.90, kit["cast"], db_lin(GAIN_CAST)),
                                     (1.50, kit["pick"], db_lin(GAIN_PICK)), (2.20, kit["place"], db_lin(GAIN_PLACE))])
        previews[f"win_{key}"] = win
        # lose: aim 0.00, cast 0.90, warn at cast + 3*(1-0.34)=1.98, expire at cast + 3.0
        warn_t = 0.90 + PICKER_TIME * (1.0 - WARN_FRAC)
        lose = timeline(0.90 + PICKER_TIME + 0.78, [(0.00, kit["aim"], db_lin(GAIN_AIM)),
                                                    (0.90, kit["cast"], db_lin(GAIN_CAST)),
                                                    (warn_t, kit["warn"], db_lin(GAIN_WARN)),
                                                    (0.90 + PICKER_TIME, kit["expire"], db_lin(GAIN_EXPIRE))])
        previews[f"lose_{key}"] = lose
        previews[f"warns_{key}"] = timeline(0.60, [(0.0, kit["warn"], db_lin(GAIN_WARN)),
                                                   (0.28, pitch_resample(kit["warn"], 1.10), db_lin(GAIN_WARN))])
        previews[f"picks_{key}"] = timeline(0.62, [(0.0, kit["pick"], db_lin(GAIN_PICK)),
                                                   (0.32, pitch_resample(kit["pick"], 1.08), db_lin(GAIN_PICK))])
    cur_aim = load_duat("cutin", 1.15, -4.0)
    cur_cast = load_duat("cutin", 1.05, -6.0)
    cur_pick = load_duat("land", 1.12, -5.0)
    cur_place = load_duat("land", 0.86, -4.0)
    cur_expire = load_duat("shatter", 0.7, -6.0)
    previews["win_current"] = timeline(2.20 + 0.92, [(0.00, cur_aim, 1.0), (0.90, cur_cast, 1.0),
                                                     (1.50, cur_pick, 1.0), (2.20, cur_place, 1.0)])
    previews["lose_current"] = timeline(0.90 + PICKER_TIME + 0.78, [(0.00, cur_aim, 1.0), (0.90, cur_cast, 1.0),
                                                                    (0.90 + PICKER_TIME, cur_expire, 1.0)])
    previews["aim_current"] = cur_aim
    previews["cast_current"] = cur_cast
    previews["pick_current"] = cur_pick
    previews["place_current"] = cur_place
    previews["expire_current"] = cur_expire
    for name, arr in previews.items():
        write_wav(os.path.join(out_dir, name + ".wav"), arr, peak=0.85)
    return previews


def plot_charts(out_dir):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    bg = "#17110b"
    gold = "#f2b04a"
    cream = "#f6ead0"
    dim = "#cdbf9f"

    sets = [("A - Pulso do Ankh", "A"), ("B - Areia do Tempo", "B"), ("C - Sopro do Retorno", "C")]

    def preview_chart(rows, marks, fn, xlim):
        fig, axes = plt.subplots(len(rows), 2, figsize=(13.2, 2.05 * len(rows)), dpi=95,
                                 gridspec_kw={"width_ratios": [1.9, 1.0]})
        fig.patch.set_facecolor(bg)
        for r, (label, fname) in enumerate(rows):
            sr, x = read_wav(os.path.join(out_dir, fname))
            t = np.arange(len(x)) / sr
            ax = axes[r][0]
            ax.set_facecolor(bg)
            ax.plot(t, x, color=gold, linewidth=0.55)
            ax.fill_between(t, x, color=gold, alpha=0.18)
            if r == 0:
                for tm, nm in marks:
                    ax.axvline(tm, color="#6b4a2a", linewidth=0.7, linestyle="--")
                    ax.text(tm + 0.03, 0.86, nm, color=dim, fontsize=7.5, va="top")
            ax.set_xlim(0.0, xlim)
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
        fig.savefig(os.path.join(out_dir, fn), facecolor=bg)
        plt.close(fig)

    preview_chart([("Atual - cutin + land (placeholders)", "win_current.wav"), (sets[0][0], "win_A.wav"),
                   (sets[1][0], "win_B.wav"), (sets[2][0], "win_C.wav")],
                  [(0.0, "aim"), (0.9, "cast (picker 3 s)"), (1.5, "pick"), (2.2, "place")],
                  "chart_win.png", 3.15)
    preview_chart([("Atual - cutin + shatter (placeholders)", "lose_current.wav"), (sets[0][0], "lose_A.wav"),
                   (sets[1][0], "lose_B.wav"), (sets[2][0], "lose_C.wav")],
                  [(0.0, "aim"), (0.9, "cast"), (2.88, "warn (barra vermelha)"), (3.9, "expire")],
                  "chart_lose.png", 4.75)

    beats = [("aim", "aim (abertura)"), ("cast", "cast (picker abre)"), ("pick", "pick (escolhe chip)"),
             ("place", "place (bloco volta)"), ("warn", "warn (barra vermelha)"), ("expire", "expire (carga perdida)")]
    fig, axes = plt.subplots(3, 6, figsize=(14.2, 5.4), dpi=95)
    fig.patch.set_facecolor(bg)
    for r, (sname, sk) in enumerate(sets):
        for c, (beat, blab) in enumerate(beats):
            sr, x = read_wav(os.path.join(out_dir, f"{sk}_{beat}.wav"))
            t = np.arange(len(x)) / sr
            ax = axes[r][c]
            ax.set_facecolor(bg)
            ax.plot(t, x, color=gold, linewidth=0.6)
            ax.fill_between(t, x, color=gold, alpha=0.18)
            ax.set_xlim(0.0, len(x) / sr)
            ax.set_ylim(-0.95, 0.95)
            ax.set_title(("%s  %.2f s" % (blab, len(x) / sr)).replace(".", ","), color=cream if r == 0 else dim,
                         fontsize=7.8, loc="left")
            ax.tick_params(colors=dim, labelsize=6.5)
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
    kits = {"A": set_a(), "B": set_b(), "C": set_c()}
    metrics = []
    for sk in ["A", "B", "C"]:
        for beat in ["aim", "cast", "pick", "place", "warn", "expire"]:
            fn = f"{sk}_{beat}.wav"
            write_wav(os.path.join(out_dir, fn), kits[sk][beat], peak=0.85)
            m = analyze(os.path.join(out_dir, fn))
            m["set"] = sk
            m["beat"] = beat
            metrics.append(m)
            print(f"{fn:12s} dur={m['dur']:.2f}s rms={m['rms']:.3f} peak={m['peak']:.2f} crest={m['crest_db']:.1f} "
                  f"cen={m['centroid_hz']:4d}Hz >3.5k={m['pct_gt_3500']:4.1f}% >2.5k={m['pct_gt_2500']:4.1f}% "
                  f"on50={m['time_to_50pct_env_ms']:.0f}ms")
    build_previews(kits, out_dir)
    pm = []
    for name in ["win_current", "win_A", "win_B", "win_C", "lose_current", "lose_A", "lose_B", "lose_C"]:
        m = analyze(os.path.join(out_dir, name + ".wav"))
        m["preview"] = name
        pm.append(m)
        print(f"{name:13s} dur={m['dur']:.2f}s rms={m['rms']:.3f} peak={m['peak']:.2f} cen={m['centroid_hz']:4d}Hz")
    with open(os.path.join(out_dir, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump({"beats": metrics, "previews": pm}, fh, ensure_ascii=False, indent=2)
    plot_charts(out_dir)
    print("written to", out_dir)


if __name__ == "__main__":
    main()
