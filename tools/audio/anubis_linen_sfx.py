"""Audio prototypes for Anubis's 2nd spell "Linen Bindings" / "Amarras de Linho" (creator, 2026-12-19).

The spell in the 3D run is a drawing spell (3-loop coil stroke; aim slow-mo 4 s, graded NICE/GOOD/PERFECT):
after the cast a linen strip ties the top lip of the well for 5 / 10 / 15 s (Lv.1/2/3): the rise is locked at
the top, red pips on the strip count the remaining seconds (one goes out each second), the strip fades in
0.2 s and out over its last 0.35 s, the spell does not recharge until the wrap ends. Dedicated sound beats
(today: cutin for aim, land 0.72x for cast, NOTHING while the wrap is active, nothing when it ends):
  aim    0.92-1.00 s  opens the slow-mo drawing aim                           (hoje: cutin 1.15x -4 dB)
  cast   0.80-0.86 s  the 3 loops complete and the linen ties the top        (hoje: land 0.72x -3 dB; the
                      drawing-grade sound keeps playing on top from its own kit)
  loop   2.000 s      seamless bed while the wrap is active (repeats for 5/10/15 s; faded in 0.2 s, out 0.35 s)
  tick   0.16-0.17 s  one red pip goes out at each whole second (last second pitched up +16% as a warning)
  end    0.70-0.80 s  the wrap expires and the bandage lets go (recharge can start)

Three coherent sets (A / B / C), warm mid-register, synthesized from scratch (no samples), 44.1 kHz mono 16-bit:
  A "No de Linho"             cloth tension, rope creaks, frame drum and muted plucks (D/A)
  B "Tranca do Sarcofago"     stone lintel drops and locks, chain beads, dull bronze (G/D)
  C "Sopro Suspenso"          held dark breath, hollow wood, soft periodic choir (D/A) - continues the
                              approved "Sopro do Duat" palette of spell 1
Previews use the intended in-game gains (aim -4, cast -3, loop -10, tick -7, end -5 dB), Lv.1 = 5 s wrap.
Run: python tools/audio/anubis_linen_sfx.py [out_dir]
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
OUT_DEFAULT = os.path.join(ROOT, "docs", "art-previews", "anubis-amarras-linho-som-2026-12-19", "audio")
DUAT = os.path.join(ROOT, "assets", "audio", "duat")

LOOP_SEC = 2.000
GAIN_AIM = -4.0
GAIN_CAST = -3.0
GAIN_LOOP = -10.0
GAIN_TICK = -7.0
GAIN_END = -5.0
LAST_SEC_TICK_PITCH = 1.16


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
    return {
        "file": os.path.basename(path), "dur": round(dur, 3), "peak": round(peak, 3), "rms": round(rms, 3),
        "crest_db": round(crest, 1), "centroid_hz": int(round(cen)), "pct_gt_3500": round(hi35, 2),
        "pct_gt_2500": round(hi25, 2), "pct_lt_250": round(lo250, 2), "first_audible_s": round(first, 3),
        "last_audible_s": round(last, 3),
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


def stone_knock(rng, f1, dur=0.42, tau1=0.09, bright=0.5, seed=0):
    x = modal([f1, f1 * 1.62, f1 * 2.55], [1.0, 0.55, 0.28 + 0.2 * bright], [tau1, tau1 * 0.62, tau1 * 0.42],
              dur, attack=0.0012, seed=seed, detune=0.004)
    sm = noise_burst(rng, min(dur, 0.06), f1 * 1.2, min(2800.0, f1 * 4.5), tau=0.007)
    place(x, sm, 0.0, 0.32 + 0.15 * bright)
    return normalize(x, 1.0)


def bronze(freq, dur, tau=0.36, gain_hi=1.0, seed=0):
    x = modal([freq, freq * 2.0, freq * 2.74, freq * 3.9], [1.0, 0.40, 0.24 * gain_hi, 0.10 * gain_hi],
              [tau, tau * 0.60, tau * 0.42, tau * 0.28], dur, attack=0.004, seed=seed, detune=0.0022)
    return normalize(x, 1.0)


def hollow_knock(f1, dur, tau1=0.045, seed=0):
    x = modal([f1, f1 * 1.78, f1 * 3.0], [1.0, 0.50, 0.22], [tau1, tau1 * 0.62, tau1 * 0.36], dur,
              attack=0.002, seed=seed, detune=0.005)
    return normalize(x, 1.0)


def periodic_noise(rng, dur, lo, hi, order=2):
    """Seamlessly periodic band-limited noise over `dur` (FFT-shaped), for loop beds."""
    n = int(round(SR * dur))
    w = rng.standard_normal(n)
    sos = signal.butter(order, [max(20.0, lo), min(SR * 0.45, hi)], btype="bandpass", fs=SR, output="sos")
    _, h = signal.sosfreqz(sos, worN=np.fft.rfftfreq(n, 1.0 / SR), fs=SR)
    return normalize(np.fft.irfft(np.fft.rfft(w) * np.abs(h), n=n), 1.0)


def loop_t(dur=LOOP_SEC):
    return np.arange(int(round(SR * dur))) / SR, dur


def loop_tone(parts, dur=LOOP_SEC):
    """Perfectly periodic sum of sines; every frequency must be a multiple of 1/dur."""
    t, d = loop_t(dur)
    x = np.zeros_like(t)
    for f, a, ph in parts:
        x += a * np.sin(TAU * f * t + ph)
    return x


# ---------------------------------------------------------------------------------------------------------------
# Set A - "No de Linho": cloth tension + rope creak + frame drum + muted plucks (D/A)
# ---------------------------------------------------------------------------------------------------------------

def set_a():
    out = {}
    D3, A3, D4 = 146.83, 220.0, 293.66
    rng = np.random.default_rng(1101)

    # aim (0.92 s): coiled cloth swishes + doum + rolling D3-A3-D4 pluck + soft tek
    total = 0.92
    x = np.zeros(int(round(SR * total)))
    place(x, frame_doum(106.0, 64.0, 0.34, tau=0.10, second=0.20, attack=0.006), 0.0, 0.55)
    place(x, pluck(D3, 0.74, tau=0.26, bright=0.46, seed=211), 0.075, 0.48)
    place(x, pluck(A3, 0.64, tau=0.23, bright=0.50, seed=212), 0.185, 0.40)
    place(x, pluck(D4, 0.56, tau=0.19, bright=0.52, seed=213), 0.300, 0.34)
    place(x, frame_tek(338.0, 0.10, 0.022, noise=0.28), 0.390, 0.16)
    for t0, lo, hi, g in [(0.02, 320.0, 1200.0, 0.18), (0.20, 420.0, 1500.0, 0.20), (0.40, 520.0, 1800.0, 0.15)]:
        sw = noise_swish(rng, 0.30, lo, hi, atk=0.055, peak_t=0.085, tau_rel=0.11)
        place(x, sw, t0, g)
    x = lowpass(x, 5400.0, order=2)
    x = sat(x, 1.10)
    out["aim"] = fade_out(x, 0.24)

    # cast (0.80 s): taut knot thwack + body thud + wood-knot clack + D3/A3 pluck + tek
    total = 0.80
    x = np.zeros(int(round(SR * total)))
    place(x, noise_swish(rng, 0.34, 320.0, 1600.0, atk=0.006, peak_t=0.020, tau_rel=0.075), 0.0, 0.62)
    t = t_axis(0.26)
    f = 70.0 + 92.0 * np.exp(-t / 0.030)
    thud = np.sin(TAU * np.cumsum(f) / SR) * np.exp(-t / 0.075)
    place(x, normalize(soft_attack(fade_out(thud, 0.04), 0.002), 1.0), 0.0, 0.70)
    place(x, modal([430.0, 690.0, 1010.0], [1.0, 0.5, 0.24], [0.030, 0.019, 0.011], 0.16, attack=0.0014, seed=221), 0.012, 0.52)
    place(x, noise_burst(rng, 0.05, 650.0, 1900.0, tau=0.008), 0.0, 0.30)
    place(x, pluck(D3, 0.60, tau=0.24, bright=0.48, seed=222), 0.020, 0.42)
    place(x, pluck(A3, 0.50, tau=0.20, bright=0.52, seed=223), 0.060, 0.33)
    place(x, frame_tek(305.0, 0.11, 0.024, noise=0.30), 0.150, 0.20)
    place(x, noise_swish(rng, 0.40, 420.0, 1400.0, atk=0.09, peak_t=0.16, tau_rel=0.16), 0.22, 0.14)
    x = lowpass(x, 5600.0, order=2)
    x = sat(x, 1.15)
    out["cast"] = fade_out(x, 0.12)

    # loop (2.000 s, seamless): breathing cloth tension + D2/A2/D3 periodic drone + 2 rope creaks/loop
    t, dur = loop_t()
    n = len(t)
    x = np.zeros(n)
    n1 = periodic_noise(rng, dur, 260.0, 900.0, order=2)
    e1 = 0.52 + 0.48 * (0.5 + 0.5 * np.cos(TAU * 2.0 * t / dur - 0.7)) ** 1.6
    x += n1 * e1 * 0.34
    n2 = periodic_noise(rng, dur, 600.0, 1650.0, order=2)
    e2 = 0.40 + 0.60 * (0.5 + 0.5 * np.cos(TAU * 2.0 * t / dur + 1.9)) ** 1.8
    x += n2 * e2 * 0.11
    breath = 0.72 + 0.28 * (0.5 + 0.5 * np.cos(TAU * t / dur + 0.3))
    drone = loop_tone([(73.5, 0.55, 0.0), (110.0, 0.40, 0.6), (147.0, 0.20, 1.3), (220.0, 0.06, 0.2)], dur)
    x += drone * breath * 0.24
    # two short rope creaks per loop (decaying narrow-band bursts, well inside the loop)
    for t0, lo, hi, g in [(0.33, 480.0, 980.0, 0.22), (1.33, 430.0, 900.0, 0.19)]:
        cr = noise_swish(rng, 0.22, lo, hi, atk=0.045, peak_t=0.085, tau_rel=0.06, order=2)
        tc = t_axis(0.22)
        cr = cr * (0.75 + 0.25 * np.sin(TAU * 26.0 * tc + t0 * 9.0))
        place(x, cr, t0, g)
    x = sat(x, 1.08)
    out["loop"] = x  # periodic by construction (no non-circular filtering after the mix)

    # tick (0.16 s): soft wooden bead + tiny cloth tick
    total = 0.16
    x = np.zeros(int(round(SR * total)))
    place(x, modal([620.0, 930.0, 1380.0], [1.0, 0.48, 0.22], [0.030, 0.018, 0.010], 0.15, attack=0.0012, seed=231), 0.0, 0.88)
    place(x, noise_burst(rng, 0.05, 600.0, 1900.0, tau=0.0055), 0.0, 0.30)
    t = t_axis(0.08)
    x[:len(t)] += np.sin(TAU * 140.0 * t) * np.exp(-t / 0.028) * soft_attack(np.ones(len(t)), 0.002) * 0.34
    x = lowpass(x, 5600.0, order=2)
    out["tick"] = fade_out(x, 0.03)

    # end (0.70 s): cloth unfurls + pluck A3 -> D4 + settling doum
    total = 0.70
    x = np.zeros(int(round(SR * total)))
    place(x, noise_swish(rng, 0.36, 340.0, 1600.0, atk=0.030, peak_t=0.065, tau_rel=0.12), 0.0, 0.60)
    place(x, noise_swish(rng, 0.34, 460.0, 1700.0, atk=0.055, peak_t=0.10, tau_rel=0.13), 0.13, 0.34)
    place(x, pluck(A3, 0.52, tau=0.20, bright=0.50, seed=241), 0.005, 0.46)
    place(x, pluck(D4, 0.54, tau=0.20, bright=0.54, seed=242), 0.105, 0.42)
    place(x, frame_doum(96.0, 62.0, 0.32, tau=0.09, second=0.16, attack=0.005), 0.300, 0.40)
    x = lowpass(x, 5600.0, order=2)
    x = sat(x, 1.10)
    out["end"] = fade_out(x, 0.10)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Set B - "Tranca do Sarcofago": stone lintel/chain + dull bronze (G/D)
# ---------------------------------------------------------------------------------------------------------------

def set_b():
    out = {}
    G2, D3, G3, D4, A4 = 98.0, 146.83, 196.0, 293.66, 440.0
    rng = np.random.default_rng(1202)

    # aim (0.96 s): stone scrape/slide + stone knock + bronze G3 (D4) + G2 hum + short chain rattle
    total = 0.96
    x = np.zeros(int(round(SR * total)))
    place(x, stone_knock(rng, 168.0, 0.40, 0.095, 0.5, seed=311), 0.0, 0.58)
    x += noise_swish(rng, total, 180.0, 900.0, atk=0.05, peak_t=0.10, tau_rel=0.40, start=0.0) * 0.18
    for k, (t0, f0, g) in enumerate([(0.10, 880.0, 0.15), (0.135, 1180.0, 0.12), (0.175, 760.0, 0.11),
                                     (0.225, 1320.0, 0.08)]):
        place(x, modal([f0, f0 * 1.55], [1.0, 0.4], [0.016, 0.010], 0.09, attack=0.0012, seed=320 + k), t0, g)
    place(x, bronze(G3, 0.92, tau=0.40, seed=531), 0.008, 0.62)
    place(x, bronze(D4, 0.72, tau=0.28, gain_hi=0.6, seed=532), 0.052, 0.22)
    tt = t_axis(total)
    x += np.sin(TAU * G2 * tt) * np.exp(-tt / 0.32) * sstep(tt / 0.006) * 0.28
    x = lowpass(x, 3800.0, order=2)
    x = sat(x, 1.12)
    out["aim"] = fade_out(x, 0.30)

    # cast (0.86 s): heavy lintel drop (thud + stone knock + chain clank) + dust + faint bronze
    total = 0.86
    x = np.zeros(int(round(SR * total)))
    t = t_axis(0.34)
    thud = np.sin(TAU * np.cumsum(56.0 + 62.0 * np.exp(-t / 0.040)) / SR) * np.exp(-t / 0.105)
    place(x, normalize(soft_attack(fade_out(thud, 0.05), 0.002), 1.0), 0.0, 0.88)
    place(x, stone_knock(rng, 205.0, 0.36, 0.055, 0.62, seed=331), 0.0, 0.62)
    place(x, stone_knock(rng, 310.0, 0.22, 0.034, 0.7, seed=332), 0.0, 0.32)
    for k, (t0, f0, g) in enumerate([(0.0, 560.0, 0.30), (0.03, 790.0, 0.24), (0.065, 1040.0, 0.19), (0.11, 690.0, 0.13)]):
        place(x, modal([f0, f0 * 1.58, f0 * 2.3], [1.0, 0.5, 0.22], [0.036, 0.022, 0.013], 0.19, attack=0.0012, seed=340 + k), t0, g)
    place(x, noise_swish(rng, 0.50, 240.0, 1150.0, atk=0.05, peak_t=0.10, tau_rel=0.18), 0.01, 0.24)
    place(x, bronze(G3, 0.52, tau=0.22, gain_hi=0.6, seed=533), 0.015, 0.30)
    x = lowpass(x, 3700.0, order=2)
    x = sat(x, 1.18)
    out["cast"] = fade_out(x, 0.14)

    # loop (2.000 s, seamless): stone hum G2/D3/G3 + slow dust band + tiny chain tick clusters
    t, dur = loop_t()
    n = len(t)
    x = np.zeros(n)
    nd = periodic_noise(rng, dur, 150.0, 520.0, order=2)
    x += nd * (0.66 + 0.34 * (0.5 + 0.5 * np.cos(TAU * 2.0 * t / dur - 0.4))) * 0.20
    ng = periodic_noise(rng, dur, 600.0, 1500.0, order=2)
    x += ng * (0.42 + 0.58 * (0.5 + 0.5 * np.cos(TAU * 2.0 * t / dur + 2.0)) ** 1.7) * 0.065
    hum = loop_tone([(98.0, 0.60, 0.0), (147.0, 0.40, 0.7), (196.0, 0.24, 1.4), (294.0, 0.08, 0.3)], dur)
    x += hum * (0.74 + 0.26 * (0.5 + 0.5 * np.cos(TAU * t / dur + 0.5))) * 0.26
    # two light chain-bead clusters per loop
    for base, amps in [(0.16, [0.17, 0.12, 0.09]), (1.14, [0.14, 0.11, 0.08])]:
        for k, t0 in enumerate([0.0, 0.055, 0.125]):
            f0 = 900.0 + 180.0 * k + 60.0 * (base > 1.0)
            place(x, modal([f0, f0 * 1.52], [1.0, 0.4], [0.014, 0.009], 0.08, attack=0.0012, seed=350 + k + int(base * 10)), base + t0, amps[k])
    x = sat(x, 1.10)
    out["loop"] = x  # periodic by construction

    # tick (0.17 s): stone bead clack (modal) + dry smack + low thock
    total = 0.17
    x = np.zeros(int(round(SR * total)))
    place(x, modal([470.0, 770.0, 1180.0], [1.0, 0.52, 0.26], [0.028, 0.017, 0.010], 0.16, attack=0.0011, seed=361), 0.0, 0.90)
    place(x, noise_burst(rng, 0.05, 500.0, 1900.0, tau=0.006), 0.0, 0.34)
    t = t_axis(0.08)
    x[:len(t)] += np.sin(TAU * np.cumsum(92.0 + 36.0 * np.exp(-t / 0.02)) / SR) * np.exp(-t / 0.030) * soft_attack(np.ones(len(t)), 0.002) * 0.40
    x = lowpass(x, 4200.0, order=2)
    out["tick"] = fade_out(x, 0.035)

    # end (0.78 s): stone bar slides up + clack + bronze release (G3 + D4) + low settle
    total = 0.78
    x = np.zeros(int(round(SR * total)))
    place(x, noise_swish(rng, 0.60, 210.0, 1150.0, atk=0.05, peak_t=0.10, tau_rel=0.22), 0.0, 0.56)
    place(x, stone_knock(rng, 255.0, 0.26, 0.040, 0.6, seed=371), 0.065, 0.52)
    place(x, bronze(G3, 0.72, tau=0.27, gain_hi=0.8, seed=534), 0.018, 0.42)
    place(x, bronze(D4, 0.60, tau=0.22, gain_hi=0.7, seed=535), 0.045, 0.30)
    t = t_axis(0.20)
    settle = np.sin(TAU * np.cumsum(60.0 + 50.0 * np.exp(-t / 0.03)) / SR) * np.exp(-t / 0.06)
    place(x, soft_attack(fade_out(settle, 0.04), 0.003), 0.34, 0.34)
    x = lowpass(x, 3800.0, order=2)
    x = sat(x, 1.12)
    out["end"] = fade_out(x, 0.12)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Set C - "Sopro Suspenso": held dark breath + hollow wood + soft periodic choir (D/A)
# ---------------------------------------------------------------------------------------------------------------

def set_c():
    out = {}
    D3, A3, D4 = 146.83, 220.0, 293.66
    rng = np.random.default_rng(1303)

    # aim (1.00 s): rising dark air with 2 coil swells + breathy hoo (D3/A3/D4) + hollow knock
    total = 1.00
    t = t_axis(total)
    x = np.zeros(len(t))
    swirl = noise_swish(rng, total, 250.0, 1350.0, atk=0.26, peak_t=0.32, tau_rel=0.24, start=0.02)
    coil = 0.74 + 0.26 * (0.5 + 0.5 * np.sin(TAU * 2.0 * t / 0.40 - 1.2)) ** 1.5
    x += swirl * coil * 0.56
    x += noise_swish(rng, total, 700.0, 2400.0, atk=0.30, peak_t=0.35, tau_rel=0.18, start=0.04) * 0.18
    place(x, hollow_knock(175.0, 0.16, 0.050, seed=411), 0.02, 0.28)
    place(x, hoo(D3, 0.86, atk=0.14, tau=0.36, hold=0.34, vib_rate=4.6, vib_depth=0.006, breath=0.24, seed=421), 0.06, 0.50)
    place(x, hoo(A3, 0.80, atk=0.16, tau=0.32, hold=0.34, vib_rate=4.35, vib_depth=0.007, breath=0.22, seed=422), 0.09, 0.34)
    x = lowpass(x, 4400.0, order=2)
    x = sat(x, 1.10)
    out["aim"] = fade_out(x, 0.22)

    # cast (0.86 s): held breath snaps: hollow thump + airy fwoosh + hoo D3/A3 + bone ticks
    total = 0.86
    x = np.zeros(int(round(SR * total)))
    t = t_axis(0.32)
    thump = np.sin(TAU * np.cumsum(68.0 + 78.0 * np.exp(-t / 0.038)) / SR) * np.exp(-t / 0.090)
    place(x, normalize(soft_attack(fade_out(thump, 0.04), 0.003), 1.0), 0.0, 0.84)
    place(x, modal([205.0, 340.0], [1.0, 0.42], [0.050, 0.030], 0.20, attack=0.002, seed=431), 0.0, 0.34)
    place(x, noise_swish(rng, 0.46, 340.0, 1500.0, atk=0.016, peak_t=0.045, tau_rel=0.14), 0.0, 0.52)
    place(x, hoo(D3, 0.62, atk=0.022, tau=0.24, hold=0.10, vib_rate=4.8, vib_depth=0.005, breath=0.34, seed=441), 0.008, 0.46)
    place(x, hoo(A3, 0.56, atk=0.026, tau=0.22, hold=0.10, vib_rate=4.5, vib_depth=0.005, breath=0.28, seed=442), 0.020, 0.30)
    for t0, f0, g in [(0.055, 760.0, 0.13), (0.125, 920.0, 0.10), (0.215, 690.0, 0.07)]:
        place(x, modal([f0, f0 * 1.5], [1.0, 0.4], [0.012, 0.008], 0.05, attack=0.001, seed=450), t0, g)
    x = lowpass(x, 4300.0, order=2)
    x = sat(x, 1.14)
    out["cast"] = fade_out(x, 0.16)

    # loop (2.000 s, seamless): slow breathing dark air (D3/A3/D4 periodic choir) + two wind streams
    t, dur = loop_t()
    n = len(t)
    x = np.zeros(n)
    n1 = periodic_noise(rng, dur, 260.0, 820.0, order=2)
    e1 = 0.46 + 0.54 * (0.5 + 0.5 * np.sin(TAU * t / dur - 0.9)) ** 1.4
    x += n1 * e1 * 0.30
    n2 = periodic_noise(rng, dur, 620.0, 1650.0, order=2)
    e2 = 0.38 + 0.62 * (0.5 + 0.5 * np.sin(TAU * 2.0 * t / dur + 1.6)) ** 1.8
    x += n2 * e2 * 0.125
    n3 = periodic_noise(rng, dur, 950.0, 2400.0, order=2)
    x += n3 * (0.45 + 0.55 * (0.5 + 0.5 * np.sin(TAU * 2.0 * t / dur - 0.4))) * 0.04
    # periodic breathy choir: all frequencies multiples of 0.5 Hz; slow periodic vibrato via phase modulation
    vib = 0.09 * np.sin(TAU * 4.5 * t)
    choir = np.zeros(n)
    for f, a, ph, vi in [(147.0, 0.55, 0.0, 1.0), (220.0, 0.40, 0.8, 0.8), (294.0, 0.20, 1.5, 0.6)]:
        ph_t = TAU * f * t + ph + vi * vib
        choir += a * (np.sin(ph_t) + 0.30 * np.sin(2.0 * ph_t + 0.4) + 0.10 * np.sin(3.0 * ph_t + 0.9))
    breath = 0.70 + 0.30 * (0.5 + 0.5 * np.sin(TAU * t / dur + 0.4))
    x += choir * breath * 0.21
    x = sat(x, 1.08)
    out["loop"] = x  # periodic by construction

    # tick (0.17 s): dry hollow wood/bone tick + small air puff
    total = 0.17
    x = np.zeros(int(round(SR * total)))
    place(x, modal([300.0, 520.0, 860.0], [1.0, 0.55, 0.28], [0.034, 0.022, 0.012], 0.16, attack=0.0016, seed=461), 0.0, 0.88)
    place(x, noise_swish(rng, 0.10, 520.0, 1600.0, atk=0.006, peak_t=0.016, tau_rel=0.028), 0.0, 0.34)
    t = t_axis(0.08)
    x[:len(t)] += np.sin(TAU * 150.0 * t) * np.exp(-t / 0.028) * soft_attack(np.ones(len(t)), 0.002) * 0.30
    x = lowpass(x, 4200.0, order=2)
    out["tick"] = fade_out(x, 0.035)

    # end (0.80 s): released breath sigh (two air bands) + descending hoo D3 -> A2 + hollow thud + bone ticks
    total = 0.80
    x = np.zeros(int(round(SR * total)))
    place(x, noise_swish(rng, 0.62, 420.0, 1500.0, atk=0.030, peak_t=0.070, tau_rel=0.24), 0.0, 0.54)
    place(x, noise_swish(rng, 0.66, 280.0, 820.0, atk=0.060, peak_t=0.13, tau_rel=0.26), 0.04, 0.34)
    t = t_axis(0.28)
    thud = np.sin(TAU * np.cumsum(66.0 + 60.0 * np.exp(-t / 0.035)) / SR) * np.exp(-t / 0.075)
    place(x, normalize(soft_attack(fade_out(thud, 0.04), 0.003), 1.0), 0.0, 0.48)
    place(x, hoo(D3, 0.50, atk=0.035, tau=0.18, hold=0.10, vib_rate=4.2, vib_depth=0.006, breath=0.30, seed=471), 0.01, 0.38)
    place(x, hoo(110.0, 0.60, atk=0.06, tau=0.24, hold=0.14, vib_rate=3.9, vib_depth=0.006, breath=0.24, seed=472), 0.11, 0.34)
    for t0, f0, g in [(0.05, 820.0, 0.12), (0.15, 700.0, 0.10), (0.30, 900.0, 0.07)]:
        place(x, modal([f0, f0 * 1.5], [1.0, 0.4], [0.012, 0.008], 0.05, attack=0.001, seed=480), t0, g)
    x = lowpass(x, 4400.0, order=2)
    x = sat(x, 1.10)
    out["end"] = fade_out(x, 0.12)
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


def place_yd(dst, src, t0, gain_lin):
    place(dst, src, t0, gain_lin)


def timeline(total_sec, events):
    dst = np.zeros(int(round(SR * total_sec)))
    for t0, arr, gain in events:
        place(dst, arr, t0, gain)
    return dst


def shaped_loop(loop, total_sec, fade_in=0.20, fade_out=0.35):
    n = int(round(SR * total_sec))
    out = np.zeros(n)
    L = len(loop)
    i0 = 0
    while i0 < n:
        m = min(L, n - i0)
        out[i0:i0 + m] += loop[:m]
        i0 += L
    t = np.arange(n) / SR
    env = sstep(t / fade_in) * sstep((total_sec - t) / fade_out)
    return out * env


def load_duat(name, pitch=1.0, db=0.0):
    sr, x = read_wav(os.path.join(DUAT, name + ".wav"))
    return pitch_resample(x, pitch) * db_lin(db)


def build_previews(kits, out_dir):
    previews = {}
    wrap_s = 5.0
    tick_pitches = [1.0, 1.0, 1.0, LAST_SEC_TICK_PITCH]
    for key, kit in kits.items():
        loop5 = shaped_loop(kit["loop"], wrap_s)
        ticks = []
        for k in range(4):
            t0 = 1.0 + float(k)
            arr = pitch_resample(kit["tick"], tick_pitches[k])
            ticks.append((t0, arr, db_lin(GAIN_TICK)))
        # kit: aim at 0, cast at 0.90, wrap 5 s from cast, ticks, end at cast+5
        ev = [(0.00, kit["aim"], db_lin(GAIN_AIM)), (0.90, kit["cast"], db_lin(GAIN_CAST)),
              (0.90, loop5, db_lin(GAIN_LOOP))]
        ev += [(0.90 + t0, arr, g) for t0, arr, g in ticks]
        ev.append((0.90 + wrap_s, kit["end"], db_lin(GAIN_END)))
        previews[f"kit_{key}"] = timeline(0.90 + wrap_s + 0.86, ev)
        # lock: cast at 0 + wrap 5 s + ticks + end
        ev2 = [(0.00, kit["cast"], db_lin(GAIN_CAST)), (0.00, loop5, db_lin(GAIN_LOOP))]
        ev2 += ticks
        ev2.append((wrap_s, kit["end"], db_lin(GAIN_END)))
        previews[f"lock_{key}"] = timeline(wrap_s + 0.86, ev2)
        # ticks: 3 normal + final raised
        ev3 = [(0.0, kit["tick"], db_lin(GAIN_TICK)), (0.55, kit["tick"], db_lin(GAIN_TICK)),
               (1.10, kit["tick"], db_lin(GAIN_TICK)),
               (1.65, pitch_resample(kit["tick"], LAST_SEC_TICK_PITCH), db_lin(GAIN_TICK))]
        previews[f"ticks_{key}"] = timeline(1.90, ev3)
    # current placeholders: aim cutin 1.15x -4 dB, cast land 0.72x -3 dB, silence during the 5 s wrap
    cur_aim = load_duat("cutin", 1.15, -4.0)
    cur_cast = load_duat("land", 0.72, -3.0)
    previews["kit_current"] = timeline(0.90 + wrap_s + 0.86, [(0.0, cur_aim, 1.0), (0.90, cur_cast, 1.0)])
    previews["lock_current"] = timeline(wrap_s + 0.86, [(0.0, cur_cast, 1.0)])
    previews["aim_current"] = cur_aim
    previews["cast_current"] = cur_cast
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

    # 1. kit previews: 4 rows x 2 cols
    rows = [("Atual - cutin + land (nada durante as amarras)", "kit_current.wav"),
            ("A - No de Linho", "kit_A.wav"), ("B - Tranca do Sarcofago", "kit_B.wav"),
            ("C - Sopro Suspenso", "kit_C.wav")]
    fig, axes = plt.subplots(len(rows), 2, figsize=(13.2, 2.15 * len(rows)), dpi=95,
                             gridspec_kw={"width_ratios": [1.9, 1.0]})
    fig.patch.set_facecolor(bg)
    marks = [(0.0, "aim"), (0.9, "cast"), (1.9, "tick 1"), (2.9, "tick 2"), (3.9, "tick 3"), (4.9, "tick 4*"),
             (5.9, "end")]
    for r, (label, fn) in enumerate(rows):
        sr, x = read_wav(os.path.join(out_dir, fn))
        t = np.arange(len(x)) / sr
        ax = axes[r][0]
        ax.set_facecolor(bg)
        ax.plot(t, x, color=gold, linewidth=0.55)
        ax.fill_between(t, x, color=gold, alpha=0.18)
        if r == 0:
            for tm, nm in marks:
                ax.axvline(tm, color="#6b4a2a", linewidth=0.7, linestyle="--")
                ax.text(tm + 0.04, 0.86, nm, color=dim, fontsize=7.5, va="top")
        ax.set_xlim(0.0, 6.85)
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

    # 2. raw beats: 3 rows x 5 cols
    beats = [("aim", "aim (abertura)"), ("cast", "cast (nó na ponta)"), ("loop", "loop (2,0 s sem costura)"),
             ("tick", "tick (pip apaga)"), ("end", "end (solta)")]
    fig, axes = plt.subplots(3, 5, figsize=(13.2, 5.4), dpi=95)
    fig.patch.set_facecolor(bg)
    sets = [("A - No de Linho", "A"), ("B - Tranca do Sarcofago", "B"), ("C - Sopro Suspenso", "C")]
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

    # 3. loop seam evidence: last 0.30 s + first 0.30 s of each loop (2.0 s wraps around at 0.30 s)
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


def loop_seam_jump(x):
    # |x[0] - x[-1]| compared to the 99.9th percentile step inside the loop
    steps = np.abs(np.diff(x))
    return float(abs(x[0] - x[-1])), float(np.percentile(steps, 99.9)), float(np.sqrt(np.mean(x * x)))


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else OUT_DEFAULT
    os.makedirs(out_dir, exist_ok=True)
    kits = {"A": set_a(), "B": set_b(), "C": set_c()}
    metrics = []
    for sk in ["A", "B", "C"]:
        for beat in ["aim", "cast", "loop", "tick", "end"]:
            fn = f"{sk}_{beat}.wav"
            write_wav(os.path.join(out_dir, fn), kits[sk][beat], peak=0.85)
            m = analyze(os.path.join(out_dir, fn))
            m["set"] = sk
            m["beat"] = beat
            if beat == "loop":
                sr, lx = read_wav(os.path.join(out_dir, fn))
                jump, p999, rms = loop_seam_jump(lx / 32768.0 if np.max(np.abs(lx)) > 1.0 else lx)
                m["seam_jump"] = round(jump, 4)
                m["seam_p999_step"] = round(p999, 4)
            metrics.append(m)
            print(f"{fn:10s} dur={m['dur']:.2f}s rms={m['rms']:.3f} peak={m['peak']:.2f} crest={m['crest_db']:.1f} "
                  f"cen={m['centroid_hz']:4d}Hz >3.5k={m['pct_gt_3500']:4.1f}% >2.5k={m['pct_gt_2500']:4.1f}% "
                  f"{('seam=' + str(m['seam_jump']) + '/' + str(m['seam_p999_step'])) if beat == 'loop' else ''}")
    build_previews(kits, out_dir)
    pm = []
    for name in ["kit_current", "kit_A", "kit_B", "kit_C", "lock_A", "lock_B", "lock_C"]:
        m = analyze(os.path.join(out_dir, name + ".wav"))
        m["preview"] = name
        pm.append(m)
        print(f"{name:12s} dur={m['dur']:.2f}s rms={m['rms']:.3f} peak={m['peak']:.2f} cen={m['centroid_hz']:4d}Hz")
    with open(os.path.join(out_dir, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump({"beats": metrics, "previews": pm}, fh, ensure_ascii=False, indent=2)
    plot_charts(out_dir)
    print("written to", out_dir)


if __name__ == "__main__":
    main()
