"""Three NEW audition options for the card-SELECTION sound played when a card is picked at the end of a phase
(the relic choice modal: `game_3d._pick_relic()` currently plays `sun_full` at pitch 1.15, -4 dB, a slow rise).
Creator, 2026-12-19: three options for that pick sound, each with its own character; the entrance knock sequence
(Cards-A) is NOT touched. On the click the chosen tablet rises at 1.15x while the other two crack and shatter
into chunks (scripts/ui/card_choice_fx.gd, Option C "Revelacao Solar"), so every option answers the click at
t=0 and carries that "chosen + others give way" gesture:

  A  "Selo Dourado"    a crisp golden stamp: weighted press + bright rolled D major bell chord (D5 A5 D6 F#6,
                       inharmonic bell partials up to ~10 kHz) + small high glints, with a few faint stone chips.
  B  "Pedra Rachando"  a single resonant stone crack at t=0 (body + modal tok + smack) into a crackling cascade
                       of ~26 chips and sandy hiss while a warm A major bell ring confirms the chosen tablet.
  C  "Asa de Luz"      soft tap, then a quick rising air sweep (five noise bands handing over upward) that lands
                       on a bright A major chime (A5 C#6 E6 A6) with sparkles and flutter; light as the sunlight
                       blade of the modal.

Synthesized from scratch (no samples), 44.1 kHz mono 16-bit WAV.
Run: python tools/audio/relic_pick_sfx.py [out_dir]
"""
import json
import os
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DEFAULT = os.path.join(ROOT, "docs", "art-previews", "escolha-carta-som-3-opcoes-2026-12-19", "audio")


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
    return signal.sosfilt(signal.butter(order, cutoff, btype="lowpass", fs=SR, output="sos"), x)


def highpass(x, cutoff, order=2):
    return signal.sosfilt(signal.butter(order, cutoff, btype="highpass", fs=SR, output="sos"), x)


def bandpass(x, lo, hi, order=2):
    lo = max(20.0, lo)
    hi = min(SR * 0.45, hi)
    return signal.sosfilt(signal.butter(order, [lo, hi], btype="bandpass", fs=SR, output="sos"), x)


def sat(x, drive=1.3):
    """Gentle soft-knee glue: trims the tallest transient peaks so body/tail come up with them (no hard clipping)."""
    m = float(np.max(np.abs(x)))
    if m < 1e-12:
        return x
    y = np.tanh(x / m * drive) / np.tanh(drive)
    return y * m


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


def write_wav(path, x, peak=0.85):
    x = np.asarray(x, dtype=np.float64)
    x = x - np.mean(x) * 0.0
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
    thresh = env[pk_i] * 0.5
    onset50 = float(np.where(env[:pk_i + 1] >= thresh)[0][0] / sr) if pk_i > 0 else 0.0
    # time until the envelope first reaches 25% of its peak (perceptual attack start)
    onset25 = float(np.where(env[:pk_i + 1] >= env[pk_i] * 0.25)[0][0] / sr) if pk_i > 0 else 0.0
    return {
        "file": os.path.basename(path), "sr": sr, "dur": round(dur, 3), "peak": round(peak, 3),
        "rms": round(rms, 3), "crest_db": round(crest, 1), "centroid_hz": int(round(cen)),
        "pct_gt_3500": round(hi35, 2), "pct_gt_2500": round(hi25, 2), "pct_lt_250": round(lo250, 2),
        "first_audible_s": round(first, 3), "last_audible_s": round(last, 3),
        "time_to_25pct_env_ms": round(onset25 * 1000.0, 1), "time_to_50pct_env_ms": round(onset50 * 1000.0, 1),
    }


# ---------------------------------------------------------------------------------------------------------------
# Voices
# ---------------------------------------------------------------------------------------------------------------

def bell(freq, sec, tau=0.30, bright=0.7, seed=0, fm=0.0, fm_ratio=2.76, attack=0.003):
    """Bright gold bell / mallet: inharmonic bell partials up to the 7th, detuned chorus pair, FM bite, contact."""
    rng = np.random.default_rng(seed)
    t = t_axis(sec)
    x = np.zeros_like(t)
    # (ratio, amp, decay factor)
    partials = [
        (1.0, 1.0, 1.0),
        (2.0, 0.34 + 0.22 * bright, 0.62),
        (2.76, 0.16 + 0.22 * bright, 0.44),
        (4.07, 0.07 + 0.18 * bright, 0.30),
        (5.40, 0.035 + 0.13 * bright, 0.21),
        (6.82, 0.015 + 0.09 * bright, 0.15),
        (8.21, 0.005 + 0.05 * bright, 0.11),
    ]
    for det, g in [(1.0, 1.0), (1.0018, 0.30), (0.9982, 0.22)]:
        for k, (m, a, d) in enumerate(partials):
            fk = freq * det * m
            if fk > 12000.0:
                continue
            ph = 0.0 if k == 0 else rng.uniform(-0.6, 0.6)
            x += g * a * np.sin(2.0 * np.pi * fk * t + ph) * np.exp(-t / (tau * d))
    if fm > 0.0:
        mod = fm * np.exp(-t / 0.045) * np.sin(2.0 * np.pi * freq * fm_ratio * t)
        x += 0.30 * np.sin(2.0 * np.pi * freq * t + mod) * np.exp(-t / (tau * 0.55))
    # crisp mallet contact
    contact = bandpass(rng.standard_normal(len(t)), 1800.0, 6500.0, order=2)
    x += normalize(contact * np.exp(-t / 0.0035), 1.0) * (0.045 + 0.05 * bright)
    x = soft_attack(x, attack)
    return normalize(x, 1.0)


def stone_tok(freq, sec=0.16, tau=0.028, bright=0.5, seed=0, attack=0.0012):
    """Short resonant stone knock: three inharmonic modes + a dry smack + low body."""
    rng = np.random.default_rng(seed)
    t = t_axis(sec)
    x = np.zeros_like(t)
    for m, a, d in [(1.0, 1.0, 1.0), (2.34, 0.45 + 0.25 * bright, 0.62), (3.72, 0.22 + 0.25 * bright, 0.42),
                    (5.13, 0.10 + 0.18 * bright, 0.30)]:
        x += a * np.sin(2.0 * np.pi * freq * m * t + rng.uniform(-0.3, 0.3)) * np.exp(-t / (tau * d))
    body = np.sin(2.0 * np.pi * (freq * 0.5) * t) * np.exp(-t / (tau * 0.9)) * 0.55
    x += body
    smack = bandpass(rng.standard_normal(len(t)), 1100.0, 5600.0, order=2)
    x += normalize(smack * np.exp(-t / 0.006), 1.0) * (0.22 + 0.25 * bright)
    x = soft_attack(x, attack)
    return normalize(x, 1.0)


def thump(f_hi=160.0, f_lo=62.0, sec=0.24, tau=0.06, sweep=0.034, second=0.0):
    t = t_axis(sec)
    f = f_lo + (f_hi - f_lo) * np.exp(-t / sweep)
    ph = 2.0 * np.pi * np.cumsum(f) / SR
    x = np.sin(ph) * np.exp(-t / tau)
    if second > 0.0:
        x += second * np.sin(2.0 * np.pi * f_hi * 1.55 * t) * np.exp(-t / (tau * 0.5))
    return soft_attack(x, 0.0025)


def chip(rng, lo, hi, dur=0.05, tau=0.011, attack=0.0007):
    t = t_axis(dur)
    g = bandpass(rng.standard_normal(len(t)), lo, hi, order=2)
    env = np.exp(-t / tau) * sstep(t / attack) * (1.0 - sstep((t - (dur - 0.012)) / 0.012))
    return normalize(g * env, 1.0)


def ping(freq, sec=0.22, tau=0.065, attack=0.003, partial=0.18):
    t = t_axis(sec)
    x = np.sin(2.0 * np.pi * freq * t + 0.25 * np.exp(-t / 0.02) * np.sin(2.0 * np.pi * freq * 2.76 * t)) * np.exp(-t / tau)
    x += partial * np.sin(2.0 * np.pi * freq * 2.0 * t) * np.exp(-t / (tau * 0.55))
    x += partial * 0.4 * np.sin(2.0 * np.pi * freq * 3.0 * t) * np.exp(-t / (tau * 0.35))
    x = soft_attack(x, attack)
    return normalize(x, 1.0)


def air_tail(n, rng, lo, hi, t0, t1, peak_t, gain, attack=0.03, decay=0.35):
    t = t_axis(n / SR)[:n]
    nz = bandpass(rng.standard_normal(n), lo, hi, order=2)
    env = sstep((t - t0) / attack) * (1.0 - sstep((t - peak_t) / decay))
    return normalize(nz * env, 1.0) * gain


# ---------------------------------------------------------------------------------------------------------------
# A - Selo Dourado: weighted golden stamp + bright rolled D major bell chord + glints
# ---------------------------------------------------------------------------------------------------------------

def make_a():
    total = 0.98
    n = int(round(SR * total))
    x = np.zeros(n)
    rng = np.random.default_rng(101)
    # 1. stamp at t=0: weighted press, dry crackle of the seal landing
    place(x, thump(150.0, 62.0, 0.22, tau=0.052, second=0.18), 0.0, 0.50)
    place(x, stone_tok(225.0, 0.14, tau=0.030, bright=0.45, seed=11), 0.0, 0.30)
    t_sm = t_axis(0.07)
    smack = bandpass(rng.standard_normal(len(t_sm)), 1500.0, 5600.0, order=2)
    place(x, normalize(smack * np.exp(-t_sm / 0.0065) * sstep(t_sm / 0.0008), 1.0), 0.0, 0.26)
    # 2. rolled D major bell chord: D4 body, D5 -> A5 -> D6 -> F#6 every 18 ms
    chord = [
        (293.66, 0.000, 0.86, 0.34, 0.35, 0.34, 21),   # D4 warm body
        (587.33, 0.002, 0.92, 0.34, 0.80, 0.84, 22),   # D5
        (880.00, 0.020, 0.90, 0.32, 0.82, 0.78, 23),   # A5
        (1174.66, 0.038, 0.86, 0.30, 0.84, 0.70, 24),  # D6
        (1479.98, 0.056, 0.80, 0.27, 0.86, 0.62, 25),  # F#6
    ]
    for freq, t0, dur, tau, bright, gain, seed in chord:
        place(x, bell(freq, dur, tau=tau, bright=bright, seed=seed, fm=0.55 + 0.35 * (freq > 900.0)), t0, gain)
    # 3. gold glints on top
    glints = [(0.150, 2637.02, 0.24, 0.072, 0.115), (0.232, 3520.00, 0.22, 0.060, 0.085),
              (0.305, 2959.96, 0.22, 0.060, 0.080), (0.395, 2349.32, 0.24, 0.070, 0.060)]
    for t0, fc, dur, tau, g in glints:
        place(x, ping(fc, dur, tau=tau, attack=0.0025, partial=0.10), t0, g)
    # 4. faint stone chips (the other tablets giving way) — soft, never competing with the bells
    for t0, lo, hi, tau, g in [(0.105, 1700.0, 4800.0, 0.010, 0.13), (0.165, 1300.0, 3900.0, 0.013, 0.15),
                               (0.235, 1900.0, 5200.0, 0.009, 0.11), (0.330, 1400.0, 4200.0, 0.014, 0.09),
                               (0.470, 1200.0, 3400.0, 0.015, 0.06)]:
        place(x, chip(rng, lo, hi, dur=0.05, tau=tau), t0, g)
    # 5. soft warm air bed under the chord
    x += air_tail(n, rng, 700.0, 3800.0, 0.02, 0.98, 0.11, 0.030, attack=0.04, decay=0.62)
    x = lowpass(x, 13000.0, order=2)
    x = sat(x, 1.15)
    x = fade_out(x, 0.34)
    return x


# ---------------------------------------------------------------------------------------------------------------
# B - Pedra Rachando: resonant stone crack + cascade of chips + warm A major ring
# ---------------------------------------------------------------------------------------------------------------

def make_b():
    total = 0.96
    n = int(round(SR * total))
    x = np.zeros(n)
    rng = np.random.default_rng(202)
    # 1. the crack at t=0: body + stacked modal knocks + dry smack
    place(x, thump(195.0, 66.0, 0.26, tau=0.075, second=0.26), 0.0, 0.62)
    place(x, stone_tok(705.0, 0.20, tau=0.042, bright=0.62, seed=31), 0.0, 0.48)
    place(x, stone_tok(1160.0, 0.14, tau=0.028, bright=0.72, seed=32), 0.0, 0.30)
    t_sm = t_axis(0.07)
    smack = bandpass(rng.standard_normal(len(t_sm)), 900.0, 5200.0, order=2)
    place(x, normalize(smack * np.exp(-t_sm / 0.0080) * sstep(t_sm / 0.0007), 1.0), 0.0, 0.30)
    # 2. crackling cascade of chips: dense first 0.25 s, then stray falling chips
    clusters = [(0.026, 6, 0.95), (0.064, 7, 1.0), (0.108, 6, 0.90), (0.158, 5, 0.80), (0.214, 5, 0.70),
                (0.278, 4, 0.60), (0.352, 3, 0.50), (0.438, 3, 0.42), (0.530, 2, 0.34), (0.630, 2, 0.28),
                (0.730, 1, 0.22)]
    for ct, count, weight in clusters:
        for k in range(count):
            t0 = max(0.0, ct + rng.uniform(-0.014, 0.016))
            lo = rng.uniform(1050.0, 2200.0)
            hi = min(5600.0, lo + rng.uniform(1100.0, 2600.0))
            tau = rng.uniform(0.008, 0.018)
            g = weight * rng.uniform(0.24, 0.46)
            place(x, chip(rng, lo, hi, dur=0.05, tau=tau), t0, g)
            # about a third of the chips ring thinly like stone flakes
            if rng.random() < 0.34:
                fping = rng.uniform(1500.0, 3200.0)
                place(x, ping(fping, 0.09, tau=0.020, attack=0.001, partial=0.05), t0, g * 0.16)
    # 3. sandy hiss of the slab breaking
    tt = t_axis(total)
    hiss = bandpass(rng.standard_normal(n), 1100.0, 4800.0, order=2)
    env_h = sstep(tt / 0.020) * np.exp(-tt / 0.190) * (1.0 - sstep((tt - 0.32) / 0.32))
    x += normalize(hiss * env_h, 1.0) * 0.125
    # 4. warm confirmation ring (A major: A4 C#5 E5 A5) on the chosen tablet
    ring = [(440.00, 0.010, 0.88, 0.34, 0.55, 0.62, 41),
            (554.37, 0.020, 0.86, 0.32, 0.62, 0.42, 42),
            (659.25, 0.028, 0.84, 0.31, 0.68, 0.52, 43),
            (880.00, 0.040, 0.80, 0.27, 0.74, 0.40, 44)]
    for freq, t0, dur, tau, bright, gain, seed in ring:
        place(x, bell(freq, dur, tau=tau, bright=bright, seed=seed, fm=0.30), t0, gain)
    # 5. two tiny settling chips + a glint closing the gesture
    place(x, chip(rng, 1400.0, 4000.0, dur=0.05, tau=0.011), 0.790, 0.14)
    place(x, chip(rng, 1100.0, 3200.0, dur=0.06, tau=0.014), 0.880, 0.09)
    place(x, ping(1318.51, 0.20, tau=0.070, attack=0.003, partial=0.10), 0.285, 0.075)
    x = lowpass(x, 12500.0, order=2)
    x = sat(x, 1.85)
    x = fade_out(x, 0.22)
    return x


# ---------------------------------------------------------------------------------------------------------------
# C - Asa de Luz: soft tap + rising air sweep landing on a bright A major chime + sparkles
# ---------------------------------------------------------------------------------------------------------------

def make_c():
    total = 1.02
    n = int(round(SR * total))
    x = np.zeros(n)
    rng = np.random.default_rng(303)
    # 1. soft touch at t=0 so the click always answers immediately
    place(x, stone_tok(540.0, 0.12, tau=0.020, bright=0.62, seed=51), 0.0, 0.34)
    place(x, thump(170.0, 92.0, 0.13, tau=0.032, sweep=0.018), 0.0, 0.28)
    # 2. rising air sweep 0 -> 0.135 s: five noise bands handing over upward, growing in level
    tw = t_axis(0.19)
    nz = rng.standard_normal(len(tw))
    layers = [
        (260.0, 720.0, 0.000, 0.042, 0.070, 0.50),
        (460.0, 1250.0, 0.028, 0.044, 0.075, 0.68),
        (850.0, 1950.0, 0.056, 0.046, 0.080, 0.84),
        (1450.0, 3050.0, 0.084, 0.046, 0.082, 0.98),
        (2400.0, 5200.0, 0.112, 0.044, 0.075, 1.10),
    ]
    for lo, hi, t_on, atk, hold, g in layers:
        e = sstep((tw - t_on) / atk) * (1.0 - sstep((tw - (t_on + atk + hold - 0.012)) / 0.05))
        band = bandpass(rng.standard_normal(len(tw)), lo, hi, order=2)
        place(x, normalize(band * e, 1.0), 0.0, 0.34 * g)
    # flutter of soft wing beats in the sweep (two quick puffs)
    for t0, g in [(0.045, 0.11), (0.095, 0.14)]:
        tp = t_axis(0.07)
        puff = bandpass(rng.standard_normal(len(tp)), 900.0, 4200.0, order=2)
        place(x, normalize(puff * sstep(tp / 0.012) * np.exp(-tp / 0.022), 1.0), t0, g)
    # 3. chime hit at 0.116 s: bright A major (A4 body, A5, C#6, E6, A6)
    hit = 0.116
    chime = [
        (440.00, 0.000, 0.90, 0.34, 0.52, 0.55, 61),
        (880.00, 0.002, 0.88, 0.35, 0.86, 0.80, 62),
        (1108.73, 0.010, 0.86, 0.33, 0.88, 0.72, 63),
        (1318.51, 0.018, 0.84, 0.32, 0.88, 0.68, 64),
        (1760.00, 0.028, 0.78, 0.28, 0.92, 0.42, 65),
    ]
    for freq, off, dur, tau, bright, gain, seed in chime:
        place(x, bell(freq, dur, tau=tau, bright=bright, seed=seed, fm=0.45 + 0.3 * (freq > 1200.0)), hit + off, gain)
    # 4. light wash swelling right at the hit + sparkles
    x += air_tail(n, rng, 1800.0, 6200.0, hit - 0.01, total, hit + 0.035, 0.165, attack=0.022, decay=0.34)
    sp = [(hit + 0.085, 2217.46, 0.26, 0.080, 0.130), (hit + 0.150, 2637.02, 0.24, 0.070, 0.100),
          (hit + 0.225, 3520.00, 0.22, 0.060, 0.075), (hit + 0.300, 2959.96, 0.22, 0.065, 0.065)]
    for t0, fc, dur, tau, g in sp:
        place(x, ping(fc, dur, tau=tau, attack=0.0025, partial=0.10), t0, g)
    # 5. tiny stone chips as the other tablets shatter under the light
    for t0, lo, hi, tau, g in [(hit + 0.06, 1700.0, 4800.0, 0.010, 0.13), (hit + 0.135, 1300.0, 3900.0, 0.012, 0.12),
                               (hit + 0.230, 1800.0, 5000.0, 0.009, 0.09), (hit + 0.360, 1200.0, 3400.0, 0.014, 0.06)]:
        place(x, chip(rng, lo, hi, dur=0.05, tau=tau), t0, g)
    x = lowpass(x, 13000.0, order=2)
    x = sat(x, 1.65)
    x = fade_out(x, 0.34)
    return x


def plot_espectrogramas(items, out_png):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    fig, axes = plt.subplots(len(items), 2, figsize=(13.0, 2.15 * len(items)), dpi=95,
                             gridspec_kw={"width_ratios": [1.9, 1.0]})
    bg = "#17110b"
    fig.patch.set_facecolor(bg)
    for r, (label, path) in enumerate(items):
        sr, x = read_wav(path)
        t = np.arange(len(x)) / sr
        ax = axes[r][0]
        ax.set_facecolor(bg)
        ax.plot(t, x, color="#f2b04a", linewidth=0.6)
        ax.fill_between(t, x, color="#f2b04a", alpha=0.18)
        ax.set_xlim(0.0, max(1.05, t[-1]))
        ax.set_ylim(-0.95, 0.95)
        ax.set_title(label, color="#f6ead0", fontsize=10.5, loc="left")
        ax.tick_params(colors="#cdbf9f", labelsize=8)
        for s in ax.spines.values():
            s.set_color("#4a3a2c")
        ax.grid(color="#2c2017", linewidth=0.5)
        ax2 = axes[r][1]
        ax2.set_facecolor(bg)
        f, tt, sxx = signal.spectrogram(x, fs=sr, nperseg=1024, noverlap=768, nfft=2048)
        keep = f <= 9000.0
        ax2.pcolormesh(tt, f[keep] / 1000.0, 10.0 * np.log10(np.maximum(sxx[keep], 1e-12)), shading="auto",
                       cmap="magma", vmin=-95, vmax=-30)
        ax2.set_title("0-9 kHz", color="#f6ead0", fontsize=9.5, loc="left")
        ax2.tick_params(colors="#cdbf9f", labelsize=8)
        for s in ax2.spines.values():
            s.set_color("#4a3a2c")
    axes[-1][0].set_xlabel("tempo (s)", color="#cdbf9f", fontsize=8.5)
    axes[-1][1].set_xlabel("tempo (s)", color="#cdbf9f", fontsize=8.5)
    fig.tight_layout()
    fig.savefig(out_png, facecolor=bg)
    plt.close(fig)


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else OUT_DEFAULT
    os.makedirs(out_dir, exist_ok=True)
    builders = {
        "option_a_selo.wav": ("A", "Selo Dourado", make_a),
        "option_b_pedra.wav": ("B", "Pedra Rachando", make_b),
        "option_c_asa.wav": ("C", "Asa de Luz", make_c),
    }
    metrics = []
    for fname, (letter, name, fn) in builders.items():
        x = fn()
        path = os.path.join(out_dir, fname)
        write_wav(path, x, peak=0.85)
        m = analyze(path)
        m["letter"] = letter
        m["name"] = name
        metrics.append(m)
        print(f"{letter} {fname}: dur={m['dur']}s rms={m['rms']} peak={m['peak']} crest={m['crest_db']}dB "
              f"centroid={m['centroid_hz']}Hz >3.5k={m['pct_gt_3500']}% >2.5k={m['pct_gt_2500']}% "
              f"<250={m['pct_lt_250']}% aud={m['first_audible_s']}-{m['last_audible_s']}s "
              f"on25={m['time_to_25pct_env_ms']}ms on50={m['time_to_50pct_env_ms']}ms")
    # current selection sound as heard in game: sun_full at pitch 1.15 and -4 dB -> resample + attenuate
    cur = os.path.join(ROOT, "assets", "audio", "duat", "sun_full.wav")
    if os.path.exists(cur):
        sr, x = read_wav(cur)
        n_out = int(round(len(x) / 1.15))
        xi = np.interp(np.arange(n_out) * 1.15, np.arange(len(x)), x) * (10.0 ** (-4.0 / 20.0))
        cur_path = os.path.join(out_dir, "current_pick.wav")
        with wave.open(cur_path, "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(np.clip(np.round(xi * 32767.0), -32768, 32767).astype(np.int16).tobytes())
        cm = analyze(cur_path)
        cm["letter"] = "atual"
        cm["name"] = "sun_full 1.15x -4 dB (atual)"
        metrics.insert(0, cm)
        print(f"atual current_pick.wav: dur={cm['dur']}s rms={cm['rms']} peak={cm['peak']} crest={cm['crest_db']}dB "
              f"centroid={cm['centroid_hz']}Hz >3.5k={cm['pct_gt_3500']}% >2.5k={cm['pct_gt_2500']}% "
              f"on25={cm['time_to_25pct_env_ms']}ms on50={cm['time_to_50pct_env_ms']}ms")
    with open(os.path.join(out_dir, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump(metrics, fh, ensure_ascii=False, indent=2)
    items = [("Atual - sun_full 1,15x -4 dB (1,04 s, subida lenta)", os.path.join(out_dir, "current_pick.wav")),
             ("A - Selo Dourado (0,98 s)", os.path.join(out_dir, "option_a_selo.wav")),
             ("B - Pedra Rachando (0,96 s)", os.path.join(out_dir, "option_b_pedra.wav")),
             ("C - Asa de Luz (1,02 s)", os.path.join(out_dir, "option_c_asa.wav"))]
    plot_espectrogramas(items, os.path.join(out_dir, "espectrogramas.png"))
    print("written to", out_dir)


if __name__ == "__main__":
    main()
