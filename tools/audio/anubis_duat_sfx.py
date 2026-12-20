"""Audio prototypes for Anubis's 4th spell "Duat Flames" / "Chamas do Duat" (creator, 2026-12-19).

The spell in the 3D run is a drawing spell (scales glyph, 3 strokes): the cast marks 1 / 2 / 3 random bottom blocks
as burned (`Board.mark_duat_blocks`); a low dark blue flame field rises at the foot of the well (shader
`duat_flames.gdshader`, `flame_amt` chases 1 / 0 at 1.6/s = 0.625 s), black soot rises and blue embers lift off the
burned blocks. When a burned block is caught in a match, every normal block of its symbol on the board is detonated
with the match. Dedicated sound beats (today: cutin for aim, phase 0.8x for cast, nothing for the fire field,
generic combo impact/notes for the detonation, nothing when the flames die):
  aim       0.92-1.00 s  opens the slow-mo scales drawing aim                 (hoje: cutin 1.15x -4 dB)
  cast      0.94-1.05 s  glyph done: flames ignite the bottom blocks          (hoje: phase 0.8x -4 dB; the
                         drawing-grade sound keeps playing on top from its own kit)
  loop      2.000 s      seamless low fire bed while burned blocks exist     (hoje: nada)
                         (faded in/out with the flame field, 0.625 s each way)
  detonate  1.05-1.20 s  a burned block is matched: symbol detonation         (hoje: generic combo impact + notes)
  out       0.62-0.74 s  the last burned block is gone and the flames die     (hoje: nada)

Three coherent kits (A / B / C), warm mid-register, synthesized from scratch (no samples), 44.1 kHz mono 16-bit:
  A "Brasa Azul"     dark blue fire: low roar, ember crackles, ignition whoosh and a deep fire burst (G/D)
  B "Sino do Duat"   dull bronze tolls, stone knocks, low wind and embers (G/D) - solemn and heavy
  C "Coro do Duat"   dark held air, breathy periodic choir (D/A) and hollow wood - continues the approved
                     "Sopro do Duat" palette of spell 1
Previews use the intended in-game gains: aim -4, cast -4, loop -11, detonate -2, out -6 dB.
Run: python tools/audio/anubis_duat_sfx.py [out_dir]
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
OUT_DEFAULT = os.path.join(ROOT, "docs", "art-previews", "anubis-chamas-duat-som-2026-12-19", "audio")
DUAT = os.path.join(ROOT, "assets", "audio", "duat")

LOOP_SEC = 2.000
GAIN_AIM = -4.0
GAIN_CAST = -4.0
GAIN_LOOP = -11.0
GAIN_DETONATE = -2.0
GAIN_OUT = -6.0
FLAME_FADE = 0.625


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


def sat(x, drive=1.15):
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
    env = np.exp(-t / tau) * sstep(t / max(attack, 1e-4)) * (1.0 - sstep((t - (dur - 0.010)) / 0.010))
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


def bronze(freq, dur, tau=0.36, gain_hi=1.0, seed=0):
    x = modal([freq, freq * 2.0, freq * 2.74, freq * 3.9], [1.0, 0.40, 0.24 * gain_hi, 0.10 * gain_hi],
              [tau, tau * 0.60, tau * 0.42, tau * 0.28], dur, attack=0.004, seed=seed, detune=0.0022)
    return normalize(x, 1.0)


def stone_knock(rng, f1, dur=0.42, tau1=0.09, bright=0.5, seed=0):
    x = modal([f1, f1 * 1.62, f1 * 2.55], [1.0, 0.55, 0.28 + 0.2 * bright], [tau1, tau1 * 0.62, tau1 * 0.42],
              dur, attack=0.0012, seed=seed, detune=0.004)
    sm = noise_burst(rng, min(dur, 0.06), f1 * 1.2, min(2800.0, f1 * 4.5), tau=0.007)
    place(x, sm, 0.0, 0.32 + 0.15 * bright)
    return normalize(x, 1.0)


def hollow_knock(f1, dur, tau1=0.045, seed=0):
    x = modal([f1, f1 * 1.78, f1 * 3.0], [1.0, 0.50, 0.22], [tau1, tau1 * 0.62, tau1 * 0.36], dur,
              attack=0.002, seed=seed, detune=0.005)
    return normalize(x, 1.0)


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


def periodic_noise(rng, dur, lo, hi, order=2):
    """Seamlessly periodic band-limited noise over `dur` (FFT-shaped), for loop beds."""
    n = int(round(SR * dur))
    w = rng.standard_normal(n)
    sos = signal.butter(order, [max(20.0, lo), min(SR * 0.45, hi)], btype="bandpass", fs=SR, output="sos")
    _, h = signal.sosfreqz(sos, worN=np.fft.rfftfreq(n, 1.0 / SR), fs=SR)
    return normalize(np.fft.irfft(np.fft.rfft(w) * np.abs(h), n=n), 1.0)


def add_crackles(dst, rng, count, t0, t1, lo, hi, gmin, gmax, tau_range=(0.007, 0.013), bias=0.5):
    """Sparse ember crackles (tiny band-limited pops) inside a buffer; safe for loops (all well inside)."""
    for _ in range(count):
        u = rng.random() ** (1.0 - 0.7 * (bias - 0.5))
        tc = t0 + (t1 - t0) * u
        fc_lo = rng.uniform(lo, hi * 0.7)
        fc_hi = min(hi, fc_lo * rng.uniform(1.8, 2.8))
        dur = 0.05
        pop = noise_burst(rng, dur, fc_lo, fc_hi, tau=rng.uniform(*tau_range), attack=0.0006)
        place(dst, pop, tc, rng.uniform(gmin, gmax))


# ---------------------------------------------------------------------------------------------------------------
# Set A - "Brasa Azul": dark fire roar + ember crackles + deep thumps (G/D)
# ---------------------------------------------------------------------------------------------------------------

def set_a():
    out = {}
    D3, A3, G3, G2 = 146.83, 220.0, 196.0, 98.0
    rng = np.random.default_rng(3101)

    # aim (0.96 s)
    total = 0.96
    x = np.zeros(int(round(SR * total)))
    x += noise_swish(rng, total, 180.0, 700.0, atk=0.16, peak_t=0.28, tau_rel=0.30, start=0.02) * 0.40
    add_crackles(x, rng, 9, 0.08, 0.74, 800.0, 2300.0, 0.07, 0.14)
    place(x, frame_doum(102.0, 64.0, 0.34, tau=0.10, second=0.20, attack=0.006), 0.0, 0.48)
    place(x, pluck(D3, 0.72, tau=0.26, bright=0.44, seed=3111), 0.08, 0.40)
    place(x, pluck(A3, 0.62, tau=0.23, bright=0.48, seed=3112), 0.20, 0.32)
    place(x, frame_tek(330.0, 0.10, 0.022, noise=0.26), 0.36, 0.12)
    x = lowpass(x, 4600.0, order=2)
    x = sat(x, 1.08)
    out["aim"] = fade_out(x, 0.22)

    # cast (1.00 s): ignition fwoom + thump + blue spark crackles + soft plucks + low bell
    total = 1.00
    x = np.zeros(int(round(SR * total)))
    place(x, frame_doum(132.0, 62.0, 0.36, tau=0.11, second=0.22, attack=0.004), 0.0, 0.58)
    x += noise_swish(rng, total, 140.0, 760.0, atk=0.05, peak_t=0.16, tau_rel=0.38, start=0.0) * 0.62
    add_crackles(x, rng, 15, 0.02, 0.62, 850.0, 2500.0, 0.09, 0.22, bias=0.8)
    place(x, pluck(D3, 0.72, tau=0.25, bright=0.44, seed=3121), 0.02, 0.36)
    place(x, pluck(A3, 0.62, tau=0.22, bright=0.48, seed=3122), 0.07, 0.30)
    place(x, bronze(G3, 0.82, tau=0.30, gain_hi=0.5, seed=3123), 0.008, 0.22)
    x = lowpass(x, 4800.0, order=2)
    x = sat(x, 1.14)
    out["cast"] = fade_out(x, 0.18)

    # loop (2.000 s, seamless): breathing low fire roar + flame flutter + low drone + periodic ember crackles
    t = t_axis(LOOP_SEC)
    n = len(t)
    x = np.zeros(n)
    roar = periodic_noise(rng, LOOP_SEC, 150.0, 560.0, order=2)
    x += roar * (0.58 + 0.42 * (0.5 + 0.5 * np.cos(TAU * 2.0 * t / LOOP_SEC - 0.5)) ** 1.5) * 0.44
    flut = periodic_noise(rng, LOOP_SEC, 500.0, 1300.0, order=2)
    x += flut * (0.42 + 0.58 * (0.5 + 0.5 * np.cos(TAU * 4.0 * t / LOOP_SEC + 1.3)) ** 1.8) * 0.15
    hiss = periodic_noise(rng, LOOP_SEC, 1100.0, 2600.0, order=2)
    x += hiss * (0.35 + 0.65 * (0.5 + 0.5 * np.cos(TAU * 6.0 * t / LOOP_SEC - 0.4)) ** 2.0) * 0.05
    drone = (np.sin(TAU * 73.5 * t) * 0.55 + np.sin(TAU * 98.0 * t + 0.5) * 0.45 + np.sin(TAU * 147.0 * t + 1.1) * 0.22)
    x += drone * (0.72 + 0.28 * (0.5 + 0.5 * np.cos(TAU * t / LOOP_SEC + 0.3))) * 0.15
    add_crackles(x, rng, 12, 0.08, 1.86, 850.0, 2500.0, 0.06, 0.15, tau_range=(0.006, 0.013), bias=0.45)
    x = sat(x, 1.08)
    out["loop"] = x

    # detonate (1.20 s): sub boom + heavy dark fire whoosh + crackle shower + tail + low bronze/pluck
    total = 1.20
    x = np.zeros(int(round(SR * total)))
    t2 = t_axis(0.55)
    sub = np.sin(TAU * np.cumsum(40.0 + 46.0 * np.exp(-t2 / 0.055)) / SR) * np.exp(-t2 / 0.22)
    place(x, normalize(soft_attack(fade_out(sub, 0.08), 0.003), 1.0), 0.0, 0.92)
    place(x, modal([130.0, 205.0], [1.0, 0.45], [0.050, 0.030], 0.22, attack=0.0015, seed=3131), 0.0, 0.42)
    place(x, noise_swish(rng, 1.14, 150.0, 860.0, atk=0.018, peak_t=0.07, tau_rel=0.36), 0.0, 0.74)
    place(x, noise_swish(rng, 1.10, 320.0, 1250.0, atk=0.03, peak_t=0.10, tau_rel=0.42), 0.02, 0.30)
    add_crackles(x, rng, 24, 0.03, 0.78, 800.0, 2700.0, 0.10, 0.26, bias=0.82)
    place(x, bronze(G2, 0.90, tau=0.46, gain_hi=0.5, seed=3132), 0.012, 0.36)
    place(x, bronze(D3, 0.80, tau=0.34, gain_hi=0.6, seed=3133), 0.03, 0.24)
    place(x, noise_swish(rng, 1.12, 220.0, 760.0, atk=0.12, peak_t=0.30, tau_rel=0.45), 0.05, 0.20)
    x = lowpass(x, 4600.0, order=2)
    x = sat(x, 1.30)
    out["detonate"] = fade_out(x, 0.22)

    # out (0.70 s): dying flames: downward puff + last crackles + soft low thump + hush
    total = 0.70
    x = np.zeros(int(round(SR * total)))
    place(x, noise_swish(rng, 0.66, 220.0, 900.0, atk=0.05, peak_t=0.10, tau_rel=0.22), 0.0, 0.55)
    add_crackles(x, rng, 4, 0.05, 0.32, 800.0, 2200.0, 0.08, 0.15)
    place(x, frame_doum(90.0, 54.0, 0.32, tau=0.11, second=0.12, attack=0.008), 0.0, 0.36)
    place(x, noise_swish(rng, 0.66, 140.0, 480.0, atk=0.08, peak_t=0.14, tau_rel=0.24), 0.02, 0.26)
    x = lowpass(x, 4000.0, order=2)
    x = sat(x, 1.08)
    out["out"] = fade_out(x, 0.16)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Set B - "Sino do Duat": dull bronze tolls + stone knocks + low wind + embers (G/D)
# ---------------------------------------------------------------------------------------------------------------

def set_b():
    out = {}
    G2, D3, G3, D4 = 98.0, 146.83, 196.0, 293.66
    rng = np.random.default_rng(3202)

    # aim (0.96 s): wind swell + stone knock + bronze G3 (D4) + faint ember tinks
    total = 0.96
    x = np.zeros(int(round(SR * total)))
    x += noise_swish(rng, total, 160.0, 620.0, atk=0.18, peak_t=0.30, tau_rel=0.30, start=0.02) * 0.34
    place(x, stone_knock(rng, 165.0, 0.40, 0.09, 0.5, seed=3211), 0.0, 0.50)
    place(x, bronze(G3, 0.92, tau=0.40, gain_hi=0.9, seed=3212), 0.008, 0.58)
    place(x, bronze(D4, 0.74, tau=0.28, gain_hi=0.6, seed=3213), 0.052, 0.20)
    t = t_axis(total)
    x += np.sin(TAU * G2 * t) * np.exp(-t / 0.32) * sstep(t / 0.006) * 0.26
    add_crackles(x, rng, 3, 0.2, 0.62, 900.0, 1700.0, 0.05, 0.08)
    x = lowpass(x, 3800.0, order=2)
    x = sat(x, 1.10)
    out["aim"] = fade_out(x, 0.28)

    # cast (1.02 s): bronze G2/G3 toll + stone knock + fire flare whoosh + low thump + embers
    total = 1.02
    x = np.zeros(int(round(SR * total)))
    place(x, bronze(G2, 1.0, tau=0.46, gain_hi=0.8, seed=3221), 0.0, 0.70)
    place(x, bronze(G3, 0.96, tau=0.42, gain_hi=0.9, seed=3222), 0.006, 0.48)
    place(x, stone_knock(rng, 190.0, 0.36, 0.07, 0.55, seed=3223), 0.0, 0.52)
    t = t_axis(0.32)
    th = np.sin(TAU * np.cumsum(62.0 + 56.0 * np.exp(-t / 0.04)) / SR) * np.exp(-t / 0.09)
    place(x, normalize(soft_attack(fade_out(th, 0.04), 0.003), 1.0), 0.0, 0.50)
    x += noise_swish(rng, total, 150.0, 760.0, atk=0.04, peak_t=0.12, tau_rel=0.30, start=0.0) * 0.45
    add_crackles(x, rng, 7, 0.06, 0.62, 850.0, 2200.0, 0.07, 0.15)
    x = lowpass(x, 3900.0, order=2)
    x = sat(x, 1.16)
    out["cast"] = fade_out(x, 0.22)

    # loop (2.000 s, seamless): bronze hum G2/D3/G3 + low wind + flame flutter + a few ember ticks
    t = t_axis(LOOP_SEC)
    x = np.zeros(len(t))
    hum = (np.sin(TAU * G2 * t) * 0.58 + np.sin(TAU * 147.0 * t + 0.5) * 0.42 + np.sin(TAU * G3 * t + 1.2) * 0.28
           + np.sin(TAU * 196.0 * t * 2.0 + 0.2) * 0.06)
    x += hum * (0.72 + 0.28 * (0.5 + 0.5 * np.cos(TAU * t / LOOP_SEC + 0.4))) * 0.24
    wind = periodic_noise(rng, LOOP_SEC, 150.0, 520.0, order=2)
    x += wind * (0.58 + 0.42 * (0.5 + 0.5 * np.cos(TAU * 2.0 * t / LOOP_SEC - 0.6)) ** 1.6) * 0.32
    flut = periodic_noise(rng, LOOP_SEC, 600.0, 1400.0, order=2)
    x += flut * (0.4 + 0.6 * (0.5 + 0.5 * np.cos(TAU * 4.0 * t / LOOP_SEC + 1.0)) ** 1.8) * 0.07
    add_crackles(x, rng, 5, 0.10, 1.84, 900.0, 2000.0, 0.05, 0.10, bias=0.4)
    x = sat(x, 1.08)
    out["loop"] = x

    # detonate (1.18 s): heavy bronze clang (G2/D3/G3) + sub boom + stone knock + fire burst + dust
    total = 1.18
    x = np.zeros(int(round(SR * total)))
    t2 = t_axis(0.55)
    sub = np.sin(TAU * np.cumsum(36.0 + 44.0 * np.exp(-t2 / 0.055)) / SR) * np.exp(-t2 / 0.22)
    place(x, normalize(soft_attack(fade_out(sub, 0.08), 0.003), 1.0), 0.0, 0.88)
    place(x, bronze(G2, 1.10, tau=0.50, gain_hi=0.9, seed=3231), 0.0, 0.72)
    place(x, bronze(D3, 1.02, tau=0.44, gain_hi=0.9, seed=3232), 0.008, 0.52)
    place(x, bronze(G3, 0.94, tau=0.38, gain_hi=0.9, seed=3233), 0.016, 0.42)
    place(x, stone_knock(rng, 178.0, 0.40, 0.075, 0.62, seed=3234), 0.0, 0.55)
    place(x, noise_swish(rng, 1.10, 160.0, 800.0, atk=0.02, peak_t=0.08, tau_rel=0.34), 0.0, 0.60)
    add_crackles(x, rng, 15, 0.03, 0.70, 850.0, 2400.0, 0.08, 0.20, bias=0.8)
    place(x, noise_swish(rng, 1.06, 240.0, 1100.0, atk=0.05, peak_t=0.14, tau_rel=0.38), 0.02, 0.24)
    x = lowpass(x, 3900.0, order=2)
    x = sat(x, 1.30)
    out["detonate"] = fade_out(x, 0.22)

    # out (0.72 s): dying toll G3 + wind puff down + low thump + last ember ticks
    total = 0.72
    x = np.zeros(int(round(SR * total)))
    place(x, bronze(G3, 0.70, tau=0.22, gain_hi=0.6, seed=3241), 0.0, 0.34)
    place(x, bronze(D3, 0.66, tau=0.22, gain_hi=0.5, seed=3242), 0.03, 0.24)
    place(x, noise_swish(rng, 0.68, 200.0, 800.0, atk=0.05, peak_t=0.10, tau_rel=0.22), 0.0, 0.46)
    t = t_axis(0.26)
    th = np.sin(TAU * np.cumsum(55.0 + 46.0 * np.exp(-t / 0.035)) / SR) * np.exp(-t / 0.09)
    place(x, normalize(soft_attack(fade_out(th, 0.04), 0.004), 1.0), 0.0, 0.34)
    add_crackles(x, rng, 3, 0.08, 0.38, 850.0, 2000.0, 0.06, 0.11)
    x = lowpass(x, 3900.0, order=2)
    x = sat(x, 1.10)
    out["out"] = fade_out(x, 0.16)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Set C - "Coro do Duat": dark air + breathy periodic choir (D/A) + hollow wood
# ---------------------------------------------------------------------------------------------------------------

def set_c():
    out = {}
    D3, A3, D4, A4 = 146.83, 220.0, 293.66, 440.0
    rng = np.random.default_rng(3303)

    # aim (1.00 s)
    total = 1.00
    t = t_axis(total)
    x = np.zeros(len(t))
    x += noise_swish(rng, total, 250.0, 1350.0, atk=0.26, peak_t=0.32, tau_rel=0.24, start=0.02) * 0.50
    x += noise_swish(rng, total, 700.0, 2300.0, atk=0.28, peak_t=0.34, tau_rel=0.18, start=0.04) * 0.16
    place(x, hollow_knock(178.0, 0.16, 0.050, seed=3311), 0.02, 0.28)
    place(x, hoo(D3, 0.86, atk=0.14, tau=0.36, hold=0.34, vib_rate=4.6, vib_depth=0.006, breath=0.24, seed=3321), 0.06, 0.44)
    place(x, hoo(A3, 0.80, atk=0.16, tau=0.32, hold=0.34, vib_rate=4.35, vib_depth=0.007, breath=0.22, seed=3322), 0.09, 0.32)
    place(x, hoo(D4, 0.72, atk=0.18, tau=0.28, hold=0.32, vib_rate=4.2, vib_depth=0.006, breath=0.20, seed=3323), 0.12, 0.18)
    add_crackles(x, rng, 4, 0.2, 0.7, 900.0, 2200.0, 0.05, 0.09)
    x = lowpass(x, 4400.0, order=2)
    x = sat(x, 1.10)
    out["aim"] = fade_out(x, 0.22)

    # cast (1.02 s): hollow thump + dark fire fwoosh + hoo D3/A3 + low roar + 2 bone ticks
    total = 1.02
    x = np.zeros(int(round(SR * total)))
    t = t_axis(0.32)
    thump = np.sin(TAU * np.cumsum(68.0 + 76.0 * np.exp(-t / 0.038)) / SR) * np.exp(-t / 0.090)
    place(x, normalize(soft_attack(fade_out(thump, 0.04), 0.003), 1.0), 0.0, 0.66)
    place(x, modal([205.0, 340.0], [1.0, 0.42], [0.050, 0.030], 0.20, attack=0.002, seed=3331), 0.0, 0.32)
    place(x, noise_swish(rng, 0.72, 330.0, 1500.0, atk=0.020, peak_t=0.060, tau_rel=0.20), 0.0, 0.46)
    x += noise_swish(rng, total, 160.0, 640.0, atk=0.10, peak_t=0.22, tau_rel=0.34, start=0.03) * 0.34
    place(x, hoo(D3, 0.66, atk=0.028, tau=0.25, hold=0.10, vib_rate=4.8, vib_depth=0.005, breath=0.32, seed=3341), 0.008, 0.42)
    place(x, hoo(A3, 0.60, atk=0.032, tau=0.23, hold=0.10, vib_rate=4.5, vib_depth=0.005, breath=0.26, seed=3342), 0.022, 0.30)
    for t0, f0, g in [(0.055, 760.0, 0.12), (0.125, 920.0, 0.09)]:
        place(x, modal([f0, f0 * 1.5], [1.0, 0.4], [0.012, 0.008], 0.05, attack=0.001, seed=3350), t0, g)
    add_crackles(x, rng, 5, 0.1, 0.6, 900.0, 2200.0, 0.06, 0.12)
    x = lowpass(x, 4300.0, order=2)
    x = sat(x, 1.14)
    out["cast"] = fade_out(x, 0.18)

    # loop (2.000 s, seamless): breathing dark air + periodic choir D3/A3/D4 (slow 4.5 Hz vibrato) + faint flutter
    t = t_axis(LOOP_SEC)
    n = len(t)
    x = np.zeros(n)
    n1 = periodic_noise(rng, LOOP_SEC, 260.0, 820.0, order=2)
    x += n1 * (0.46 + 0.54 * (0.5 + 0.5 * np.sin(TAU * t / LOOP_SEC - 0.9)) ** 1.4) * 0.28
    n2 = periodic_noise(rng, LOOP_SEC, 620.0, 1650.0, order=2)
    x += n2 * (0.40 + 0.60 * (0.5 + 0.5 * np.sin(TAU * 2.0 * t / LOOP_SEC + 1.6)) ** 1.8) * 0.12
    n3 = periodic_noise(rng, LOOP_SEC, 1100.0, 2500.0, order=2)
    x += n3 * (0.40 + 0.60 * (0.5 + 0.5 * np.sin(TAU * 4.0 * t / LOOP_SEC - 0.3)) ** 2.0) * 0.035
    vib = 0.09 * np.sin(TAU * 4.5 * t)
    choir = np.zeros(n)
    for f, a, ph, vi in [(147.0, 0.55, 0.0, 1.0), (220.0, 0.40, 0.8, 0.8), (294.0, 0.20, 1.5, 0.6)]:
        ph_t = TAU * f * t + ph + vi * vib
        choir += a * (np.sin(ph_t) + 0.30 * np.sin(2.0 * ph_t + 0.4) + 0.10 * np.sin(3.0 * ph_t + 0.9))
    x += choir * (0.70 + 0.30 * (0.5 + 0.5 * np.sin(TAU * t / LOOP_SEC + 0.4))) * 0.20
    add_crackles(x, rng, 6, 0.10, 1.85, 900.0, 2200.0, 0.045, 0.09, bias=0.45)
    x = sat(x, 1.08)
    out["loop"] = x

    # detonate (1.18 s): hollow thump + deep sub + big choir swell D3/A3/D4/A4 + dark whoosh + bone/ember ticks
    total = 1.18
    x = np.zeros(int(round(SR * total)))
    t2 = t_axis(0.55)
    sub = np.sin(TAU * np.cumsum(38.0 + 46.0 * np.exp(-t2 / 0.055)) / SR) * np.exp(-t2 / 0.21)
    place(x, normalize(soft_attack(fade_out(sub, 0.08), 0.003), 1.0), 0.0, 0.82)
    t3 = t_axis(0.32)
    th = np.sin(TAU * np.cumsum(74.0 + 80.0 * np.exp(-t3 / 0.036)) / SR) * np.exp(-t3 / 0.090)
    place(x, normalize(soft_attack(fade_out(th, 0.04), 0.003), 1.0), 0.0, 0.72)
    place(x, modal([198.0, 330.0], [1.0, 0.42], [0.048, 0.028], 0.20, attack=0.002, seed=3361), 0.0, 0.34)
    place(x, noise_swish(rng, 1.12, 300.0, 1500.0, atk=0.015, peak_t=0.06, tau_rel=0.34), 0.0, 0.58)
    place(x, hoo(D3, 1.02, atk=0.022, tau=0.42, hold=0.14, vib_rate=4.6, vib_depth=0.006, breath=0.30, seed=3371), 0.006, 0.58)
    place(x, hoo(A3, 0.96, atk=0.026, tau=0.40, hold=0.14, vib_rate=4.4, vib_depth=0.006, breath=0.26, seed=3372), 0.016, 0.48)
    place(x, hoo(D4, 0.90, atk=0.032, tau=0.36, hold=0.14, vib_rate=4.25, vib_depth=0.006, breath=0.22, seed=3373), 0.028, 0.40)
    place(x, hoo(A4, 0.82, atk=0.040, tau=0.30, hold=0.12, vib_rate=4.1, vib_depth=0.006, breath=0.18, seed=3374), 0.044, 0.24)
    place(x, noise_swish(rng, 1.10, 800.0, 2400.0, atk=0.08, peak_t=0.20, tau_rel=0.40), 0.04, 0.16)
    for t0, f0, g in [(0.04, 820.0, 0.11), (0.11, 700.0, 0.09), (0.21, 900.0, 0.075)]:
        place(x, modal([f0, f0 * 1.5], [1.0, 0.4], [0.012, 0.008], 0.05, attack=0.001, seed=3380), t0, g)
    add_crackles(x, rng, 8, 0.08, 0.66, 900.0, 2300.0, 0.06, 0.13, bias=0.8)
    x = lowpass(x, 4400.0, order=2)
    x = sat(x, 1.30)
    out["detonate"] = fade_out(x, 0.22)

    # out (0.72 s): released breath dying: descending hoo D3 -> A2 + 2 air bands + hollow thud + bone tick
    total = 0.72
    x = np.zeros(int(round(SR * total)))
    place(x, noise_swish(rng, 0.58, 420.0, 1500.0, atk=0.030, peak_t=0.070, tau_rel=0.20), 0.0, 0.40)
    place(x, noise_swish(rng, 0.64, 260.0, 760.0, atk=0.060, peak_t=0.14, tau_rel=0.24, start=0.02), 0.04, 0.32)
    t4 = t_axis(0.26)
    thud = np.sin(TAU * np.cumsum(64.0 + 58.0 * np.exp(-t4 / 0.035)) / SR) * np.exp(-t4 / 0.075)
    place(x, normalize(soft_attack(fade_out(thud, 0.04), 0.003), 1.0), 0.0, 0.36)
    place(x, hoo(D3, 0.48, atk=0.038, tau=0.17, hold=0.09, vib_rate=4.2, vib_depth=0.006, breath=0.30, seed=3391), 0.01, 0.34)
    place(x, hoo(110.0, 0.54, atk=0.058, tau=0.21, hold=0.12, vib_rate=3.9, vib_depth=0.006, breath=0.24, seed=3392), 0.11, 0.30)
    place(x, modal([700.0, 1050.0], [1.0, 0.4], [0.012, 0.008], 0.05, attack=0.001, seed=3393), 0.26, 0.09)
    x = lowpass(x, 4200.0, order=2)
    x = sat(x, 1.08)
    out["out"] = fade_out(x, 0.13)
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


def loop_bed(loop, start, end, fade_in=FLAME_FADE, fade_out=FLAME_FADE):
    """Repeats `loop` over [start, end] with flame-field fade-in/out; returns the full-buffer array."""
    n = int(round(SR * (end + 0.05)))
    dst = np.zeros(n)
    L = len(loop)
    i0 = int(round(start * SR))
    i_end = int(round(end * SR))
    pos = i0
    k = 0
    while pos < i_end:
        m = min(L, i_end - pos)
        dst[pos:pos + m] += loop[:m]
        pos += L
        k += 1
    t = np.arange(n) / SR
    env = sstep((t - start) / fade_in) * (1.0 - sstep((t - (end - fade_out)) / fade_out))
    env = np.where((t >= start - 1e-6) & (t <= end + 0.05), env, 0.0)
    return dst * env


def build_previews(kits, out_dir):
    previews = {}
    cast_t = 0.90
    det_t = 4.20
    out_t = 4.95
    end_t = 5.75
    for key, kit in kits.items():
        ev = [(0.00, kit["aim"], db_lin(GAIN_AIM)), (cast_t, kit["cast"], db_lin(GAIN_CAST)),
              (det_t, kit["detonate"], db_lin(GAIN_DETONATE)), (out_t, kit["out"], db_lin(GAIN_OUT))]
        ev.append((0.0, loop_bed(kit["loop"], cast_t, out_t + FLAME_FADE), db_lin(GAIN_LOOP)))
        previews[f"kit_{key}"] = timeline(end_t, ev)
        ev2 = [(0.0, kit["cast"], db_lin(GAIN_CAST)),
               (0.0, loop_bed(kit["loop"], 0.0, 3.0 + FLAME_FADE), db_lin(GAIN_LOOP))]
        previews[f"burn_{key}"] = timeline(3.70, ev2)
    cur_aim = load_duat("cutin", 1.15, -4.0)
    cur_cast = load_duat("phase", 0.8, -4.0)
    # generic combo impact at the forced 12-block clear: count 12 -> strength 0.18 + 0.03*12 = 0.54 -> _impact(2, 0.54)
    cur_imp = load_duat("impact", 1.0 - 0.15 * 0.54, -2.0 + 4.0 * 0.54)
    previews["kit_current"] = timeline(end_t, [(0.00, cur_aim, 1.0), (cast_t, cur_cast, 1.0), (det_t, cur_imp, 1.0)])
    previews["aim_current"] = cur_aim
    previews["cast_current"] = cur_cast
    previews["impact_current"] = cur_imp
    for name, arr in previews.items():
        write_wav(os.path.join(out_dir, name + ".wav"), arr, peak=0.85)
    return previews


def loop_seam_jump(x):
    steps = np.abs(np.diff(x))
    return float(abs(x[0] - x[-1])), float(np.percentile(steps, 99.9))


def plot_charts(out_dir):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    bg = "#17110b"
    gold = "#f2b04a"
    cream = "#f6ead0"
    dim = "#cdbf9f"
    sets = [("A - Brasa Azul", "A"), ("B - Sino do Duat", "B"), ("C - Coro do Duat", "C")]

    rows = [("Atual - cutin + phase + generic impact (sem cama/out)", "kit_current.wav"),
            (sets[0][0], "kit_A.wav"), (sets[1][0], "kit_B.wav"), (sets[2][0], "kit_C.wav")]
    fig, axes = plt.subplots(len(rows), 2, figsize=(13.2, 2.1 * len(rows)), dpi=95,
                             gridspec_kw={"width_ratios": [1.9, 1.0]})
    fig.patch.set_facecolor(bg)
    marks = [(0.0, "aim"), (0.9, "cast (ignição)"), (0.9, ""), (1.525, "cama 100%"), (4.2, "detonate"),
             (4.95, "out / fade"), (5.6, "cama 0")]
    for r, (label, fn) in enumerate(rows):
        sr, x = read_wav(os.path.join(out_dir, fn))
        t = np.arange(len(x)) / sr
        ax = axes[r][0]
        ax.set_facecolor(bg)
        ax.plot(t, x, color=gold, linewidth=0.55)
        ax.fill_between(t, x, color=gold, alpha=0.18)
        if r == 0:
            for tm, nm in marks:
                if nm == "":
                    continue
                ax.axvline(tm, color="#6b4a2a", linewidth=0.7, linestyle="--")
                ax.text(tm + 0.04, 0.86, nm, color=dim, fontsize=7.5, va="top")
        ax.set_xlim(0.0, 5.8)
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

    beats = [("aim", "aim (abertura)"), ("cast", "cast (ignição)"), ("loop", "loop (2,0 s sem costura)"),
             ("detonate", "detonate (estouro)"), ("out", "out (apaga)")]
    fig, axes = plt.subplots(3, 5, figsize=(13.2, 5.4), dpi=95)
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
                         fontsize=8.5, loc="left")
            ax.tick_params(colors=dim, labelsize=7)
            for s in ax.spines.values():
                s.set_color("#4a3a2c")
            if c == 0:
                ax.set_ylabel(sname.split(" - ")[0], color=cream, fontsize=11)
    fig.tight_layout()
    fig.savefig(os.path.join(out_dir, "chart_beats.png"), facecolor=bg)
    plt.close(fig)

    fig, axes = plt.subplots(3, 1, figsize=(11.0, 4.6), dpi=95)
    fig.patch.set_facecolor(bg)
    for r, (sname, sk) in enumerate(sets):
        sr, x = read_wav(os.path.join(out_dir, f"{sk}_loop.wav"))
        half = int(0.30 * sr)
        seam = np.concatenate([x[-half:], x[:half]])
        t = (np.arange(len(seam)) - half) / sr
        ax = axes[r]
        ax.set_facecolor(bg)
        ax.plot(t, seam, color=gold, linewidth=0.7)
        ax.fill_between(t, seam, color=gold, alpha=0.16)
        ax.axvline(0.0, color="#b64332", linewidth=1.2)
        ax.set_xlim(-0.30, 0.30)
        ax.set_ylim(-0.95, 0.95)
        ax.set_title("%s - emenda do loop (fim -> inicio) em 0,0 s" % sname, color=cream, fontsize=9.5, loc="left")
        ax.tick_params(colors=dim, labelsize=8)
        for s in ax.spines.values():
            s.set_color("#4a3a2c")
        ax.grid(color="#2c2017", linewidth=0.5)
    axes[-1].set_xlabel("tempo em torno da emenda (s)", color=dim, fontsize=8.5)
    fig.tight_layout()
    fig.savefig(os.path.join(out_dir, "chart_loop_seam.png"), facecolor=bg)
    plt.close(fig)


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else OUT_DEFAULT
    os.makedirs(out_dir, exist_ok=True)
    kits = {"A": set_a(), "B": set_b(), "C": set_c()}
    metrics = []
    for sk in ["A", "B", "C"]:
        for beat in ["aim", "cast", "loop", "detonate", "out"]:
            fn = f"{sk}_{beat}.wav"
            write_wav(os.path.join(out_dir, fn), kits[sk][beat], peak=0.85)
            m = analyze(os.path.join(out_dir, fn))
            m["set"] = sk
            m["beat"] = beat
            if beat == "loop":
                sr, lx = read_wav(os.path.join(out_dir, fn))
                jump, p999 = loop_seam_jump(lx)
                m["seam_jump"] = round(jump, 4)
                m["seam_p999_step"] = round(p999, 4)
            metrics.append(m)
            print(f"{fn:14s} dur={m['dur']:.2f}s rms={m['rms']:.3f} peak={m['peak']:.2f} crest={m['crest_db']:.1f} "
                  f"cen={m['centroid_hz']:4d}Hz >3.5k={m['pct_gt_3500']:4.1f}% >2.5k={m['pct_gt_2500']:4.1f}% "
                  f"{('seam=' + str(m['seam_jump']) + '/' + str(m['seam_p999_step'])) if beat == 'loop' else ''}")
    build_previews(kits, out_dir)
    pm = []
    for name in ["kit_current", "kit_A", "kit_B", "kit_C", "burn_A", "burn_B", "burn_C"]:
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
