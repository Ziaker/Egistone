"""Audition candidates for the card SELECTION (pick/confirm) sound (creator, 2026-12-16).

This replaces the sound played when a card is chosen (currently `sun_full` at pitch 1.15, -4 dB inside
game_3d._pick_upgrade / _pick_relic), NOT the entrance sound (Cards-A stays untouched).
The click triggers the sound at t=0: the chosen card rises to the centre while the other cards crack and shatter.

  A  "Selo Dourado"    one warm golden stamp: soft low press + rolled D major bell chord (D4-A4-D5-F#5) + glints
  B  "Pedra Rachando"  one weighted stone impact followed by a crackling cascade of chips and a warm A/E ring
  C  "Asa de Luz"      quick rising air whoosh that lands on a bright-warm A major chime (A4-C#5-E5) + sparkles

Synthesized from scratch (no samples), 44.1 kHz mono 16-bit WAV.
Run: python tools/audio/card_select_sfx.py [out_dir]
"""
import json
import os
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.join(os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__)))))
OUT_DEFAULT = os.path.join(ROOT, "docs", "art-previews", "card-select-sfx")


def t_axis(sec):
    return np.arange(int(round(SR * sec))) / SR


def sstep(x):
    u = np.clip(x, 0.0, 1.0)
    return u * u * (3.0 - 2.0 * u)


def lowpass(x, cutoff, order=2):
    return signal.sosfilt(signal.butter(order, cutoff, btype="lowpass", fs=SR, output="sos"), x)


def highpass(x, cutoff, order=2):
    return signal.sosfilt(signal.butter(order, cutoff, btype="highpass", fs=SR, output="sos"), x)


def bandpass(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [lo, hi], btype="bandpass", fs=SR, output="sos"), x)


def place(dst, src, t0, gain=1.0):
    s = int(round(SR * t0))
    e = min(len(dst), s + len(src))
    if e > s:
        dst[s:e] += gain * src[: e - s]
    return dst


def normalize(x, peak=1.0):
    m = max(1e-9, float(np.max(np.abs(x))))
    return x / m * peak


def fade_out(x, sec):
    n = int(SR * sec)
    x[-n:] *= sstep(np.linspace(1.0, 0.0, n))
    return x


def soft_attack(x, sec):
    n = int(SR * sec)
    x[:n] *= sstep(np.linspace(0.0, 1.0, n))
    return x


def write_wav(path, x, target_rms=0.17, peak_cap=0.85):
    # trim trailing near-silence at -60 dB relative to peak, keep a 15 ms fade
    x = np.asarray(x, np.float64)
    x = highpass(x - x.mean(), 28.0, order=2)
    pk = float(np.max(np.abs(x))) + 1e-12
    idx = np.where(np.abs(x) > pk * 0.001)[0]
    end = min(len(x), int(idx[-1]) + int(SR * 0.02)) if len(idx) else len(x)
    x = x[:end].copy()
    fade_out(x, 0.015)
    rms = max(1e-9, float(np.sqrt(np.mean(x * x))))
    x *= target_rms / rms
    peak = float(np.max(np.abs(x)))
    if peak > peak_cap:
        x *= peak_cap / peak
    n_in = int(SR * 0.0015)
    x[:n_in] *= np.linspace(0.0, 1.0, n_in)
    data = (np.clip(x, -1.0, 1.0) * 32767.0).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def read_wav(path):
    with wave.open(path, "rb") as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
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
    env = np.sqrt(np.convolve(x * x, np.ones(int(sr * 0.005)) / int(sr * 0.005), mode="same"))
    db = 20.0 * np.log10(np.maximum(env, 1e-9) / max(peak, 1e-9))
    audible = np.where(db > -45.0)[0]
    first = float(audible[0] / sr) if len(audible) else 0.0
    last = float(audible[-1] / sr) if len(audible) else 0.0
    # time to 50% of peak envelope (onset speed)
    pk_i = int(np.argmax(env))
    thresh = env[pk_i] * 0.5
    onset50 = float(np.where(env[:pk_i + 1] >= thresh)[0][0] / sr) if pk_i > 0 else 0.0
    return {
        "file": os.path.basename(path), "sr": sr, "dur": round(dur, 3), "peak": round(peak, 3), "rms": round(rms, 3),
        "crest_db": round(crest, 1), "centroid_hz": int(round(cen)), "pct_gt_3500": round(hi35, 2),
        "pct_gt_2500": round(hi25, 2), "first_audible_s": round(first, 3), "last_audible_s": round(last, 3),
        "time_to_50pct_env_ms": round(onset50 * 1000.0, 1),
    }


# ---------------------------------------------------------------------------------------------------------------
# Shared voices
# ---------------------------------------------------------------------------------------------------------------

def gold_mallet(freq, sec, tau=0.42, bright=0.55, seed=0, attack=0.004):
    """Warm mallet / small gold bell: harmonic-ish partials, two detuned voices, soft contact noise."""
    rng = np.random.default_rng(seed)
    t = t_axis(sec)
    x = np.zeros_like(t)
    partials = [(1.0, 1.0, 1.0), (2.0, 0.30 + 0.15 * bright, 0.58), (3.01, 0.12 + 0.10 * bright, 0.40),
                (4.16, 0.045 + 0.05 * bright, 0.28), (5.43, 0.015 + 0.03 * bright, 0.22)]
    for det, g in [(1.0, 1.0), (1.0017, 0.34), (0.9984, 0.24)]:
        for k, (m, a, d) in enumerate(partials):
            fk = freq * det * m
            if fk > 4300.0:
                continue
            ph = rng.uniform(-0.25, 0.25) if k > 0 else 0.0
            x += g * a * np.sin(2.0 * np.pi * fk * t + ph) * np.exp(-t / (tau * d))
    # soft mallet contact: band-limited noise, very short, no click
    contact = bandpass(rng.standard_normal(len(t)), 900.0, 2600.0, order=2)
    x += normalize(contact, 1.0) * np.exp(-t / 0.004) * 0.035
    soft_attack(x, attack)
    fade_out(x, 0.04)
    return normalize(x, 1.0)


def tiny_grain(rng, fc, dur=0.03, tau=0.010, bw=0.8):
    t = t_axis(dur)
    lo = max(300.0, fc * 2.0 ** (-bw * 0.5))
    hi = min(3600.0, fc * 2.0 ** (bw * 0.5))
    g = bandpass(rng.standard_normal(len(t)), lo, hi, order=2)
    env = np.exp(-t / tau) * sstep(t / 0.0012)
    return normalize(g * env, 1.0)


# ---------------------------------------------------------------------------------------------------------------
# A — Selo Dourado: soft low press + rolled D major bell chord (D4 A4 D5 F#5) + glints
# ---------------------------------------------------------------------------------------------------------------

def make_a():
    total = 0.90
    n = int(round(SR * total))
    x = np.zeros(n)
    # soft low press (a weighted golden stamp, not a knock: pure low frequencies, rounded attack)
    tp = t_axis(0.25)
    fpress = 68.0 + 58.0 * np.exp(-tp / 0.030)
    press = np.sin(2.0 * np.pi * np.cumsum(fpress) / SR) * np.exp(-tp / 0.060)
    press += 0.20 * np.sin(2.0 * np.pi * 136.0 * tp) * np.exp(-tp / 0.040)
    press = soft_attack(press, 0.006)
    place(x, normalize(press, 1.0), 0.0, 0.40)
    # rolled D major chord: D4 -> A4 -> D5 -> F#5 (one warm bell/mallet each, 13-14 ms apart)
    chord = [(293.66, 0.000, 0.90, 0.50, 0.50, 0.60, 11),
             (440.00, 0.013, 0.86, 0.43, 0.55, 0.52, 12),
             (587.33, 0.027, 0.82, 0.36, 0.58, 0.56, 13),
             (739.99, 0.042, 0.76, 0.30, 0.50, 0.42, 14)]
    for freq, t0, dur, tau, bright, gain, seed in chord:
        place(x, gold_mallet(freq, dur, tau=tau, bright=bright, seed=seed), t0, gain)
    # small gold glints after the stamp
    rng = np.random.default_rng(19)
    glints = [(0.16, 1760.0, 0.030), (0.235, 2093.0, 0.022), (0.33, 2637.0, 0.018)]
    for t0, fc, g in glints:
        tg = t_axis(0.18)
        ping = np.sin(2.0 * np.pi * fc * tg) * np.exp(-tg / 0.07) * sstep(tg / 0.004)
        place(x, ping, t0, g)
    # very soft air tail
    t = t_axis(total)
    air = bandpass(rng.standard_normal(n), 500.0, 2100.0, order=2)
    env_air = sstep((t - 0.02) / 0.08) * (1.0 - sstep((t - 0.20) / 0.42))
    x += normalize(air * env_air, 1.0) * 0.018
    return x


# ---------------------------------------------------------------------------------------------------------------
# B — Pedra Rachando: one weighted stone impact + crackling chips + warm A/E ring
# ---------------------------------------------------------------------------------------------------------------

def make_b():
    total = 0.86
    n = int(round(SR * total))
    x = np.zeros(n)
    rng = np.random.default_rng(202)
    # single weighted impact at t=0
    ti = t_axis(0.50)
    f = 68.0 + 96.0 * np.exp(-ti / 0.034)
    body = np.sin(2.0 * np.pi * np.cumsum(f) / SR) * np.exp(-ti / 0.070)
    body += 0.34 * np.sin(2.0 * np.pi * 248.0 * ti) * np.exp(-ti / 0.027)
    smack = bandpass(rng.standard_normal(len(ti)), 520.0, 2400.0, order=2)
    impact = body + 0.26 * normalize(smack, 1.0) * np.exp(-ti / 0.009)
    impact = soft_attack(impact, 0.0028)
    impact = lowpass(impact, 4200.0, order=2)
    place(x, normalize(impact, 1.0), 0.0, 0.86)
    # crackle / chips (clusters decaying over ~0.35 s) — grains, not thumps
    clusters = [(0.028, 4, 0.85), (0.070, 5, 0.95), (0.128, 4, 0.72), (0.205, 3, 0.55), (0.300, 2, 0.38)]
    for ct, count, weight in clusters:
        for k in range(count):
            t0 = max(0.0, ct + rng.uniform(-0.010, 0.012))
            fc = rng.uniform(900.0, 2600.0)
            tau = rng.uniform(0.005, 0.012)
            g = tiny_grain(rng, fc, dur=0.045, tau=tau, bw=rng.uniform(0.7, 1.2))
            place(x, g, t0, weight * rng.uniform(0.34, 0.66))
    # sandy hiss of the breaking slab
    t = t_axis(total)
    hiss = bandpass(rng.standard_normal(n), 700.0, 2500.0, order=2)
    env_h = sstep(t / 0.025) * np.exp(-t / 0.125) * (1.0 - sstep((t - 0.28) / 0.25))
    x += normalize(hiss * env_h, 1.0) * 0.16
    # warm confirmation ring: open fifth A3-E4 + soft A4
    ring = [(220.00, 0.014, 0.72, 0.42, 0.35, 0.60, 51),
            (329.63, 0.022, 0.68, 0.38, 0.40, 0.52, 52),
            (440.00, 0.030, 0.62, 0.33, 0.42, 0.36, 53)]
    for freq, t0, dur, tau, bright, gain, seed in ring:
        place(x, gold_mallet(freq, dur, tau=tau, bright=bright, seed=seed, attack=0.012), t0, gain)
    # two tiny delayed settling chips
    for t0, fc in [(0.395, 1500.0), (0.475, 1100.0)]:
        place(x, tiny_grain(rng, fc, dur=0.05, tau=0.011, bw=0.8), t0, 0.16)
    return x


# ---------------------------------------------------------------------------------------------------------------
# C — Asa de Luz: quick rising air whoosh into a bright-warm A major chime (A4 C#5 E5) + sparkles
# ---------------------------------------------------------------------------------------------------------------

def make_c():
    total = 0.86
    n = int(round(SR * total))
    x = np.zeros(n)
    rng = np.random.default_rng(303)
    # rising whoosh 0 -> 0.135 s (three filtered noise bands handing over as the pitch/air rises)
    tw = t_axis(0.16)
    nz = rng.standard_normal(len(tw))
    e1 = sstep(tw / 0.045) * (1.0 - sstep((tw - 0.030) / 0.050))
    e2 = sstep((tw - 0.025) / 0.050) * (1.0 - sstep((tw - 0.075) / 0.050))
    e3 = sstep((tw - 0.060) / 0.052) * (1.0 - sstep((tw - 0.104) / 0.036))
    w1 = normalize(bandpass(nz, 280.0, 850.0, order=2) * e1, 1.0)
    w2 = normalize(bandpass(nz, 650.0, 1650.0, order=2) * e2, 1.0)
    w3 = normalize(bandpass(nz, 1300.0, 2900.0, order=2) * e3, 1.0)
    whoosh = w1 * 0.70 + w2 * 0.90 + w3 * 0.80
    whoosh = fade_out(lowpass(whoosh, 3600.0, order=2), 0.02)
    place(x, normalize(whoosh, 1.0), 0.0, 0.42)
    # chime hit at 0.115 s: A major (A4, C#5, E5) + soft A3 body
    hit = 0.115
    place(x, gold_mallet(220.00, 0.66, tau=0.28, bright=0.30, seed=61, attack=0.010), hit, 0.34)
    chime = [(440.00, 0.000, 0.68, 0.38, 0.55, 0.60, 62),
             (554.37, 0.008, 0.64, 0.34, 0.58, 0.50, 63),
             (659.25, 0.016, 0.60, 0.31, 0.55, 0.54, 64)]
    for freq, off, dur, tau, bright, gain, seed in chime:
        place(x, gold_mallet(freq, dur, tau=tau, bright=bright, seed=seed, attack=0.004), hit + off, gain)
    # sparkles after the chime: soft high pings + airy tail
    sp = [(hit + 0.085, 1318.5, 0.030), (hit + 0.145, 1760.0, 0.022), (hit + 0.21, 2217.5, 0.017)]
    for t0, fc, g in sp:
        tg = t_axis(0.22)
        ping = np.sin(2.0 * np.pi * fc * tg) * np.exp(-tg / 0.065) * sstep(tg / 0.004)
        place(x, ping, t0, g)
    t = t_axis(total)
    air = bandpass(rng.standard_normal(n), 700.0, 2400.0, order=2)
    env_air = sstep((t - hit) / 0.05) * (1.0 - sstep((t - (hit + 0.12)) / 0.36))
    x += normalize(air * env_air, 1.0) * 0.030
    x = lowpass(x, 4600.0, order=2)
    return x


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else OUT_DEFAULT
    os.makedirs(out_dir, exist_ok=True)
    builders = {
        "option_a_selo.wav": ("A", "Selo Dourado", make_a, 0.165),
        "option_b_pedra.wav": ("B", "Pedra Rachando", make_b, 0.170),
        "option_c_asa.wav": ("C", "Asa de Luz", make_c, 0.146),
    }
    metrics = []
    for fname, (letter, name, fn, target_rms) in builders.items():
        x = fn()
        path = os.path.join(out_dir, fname)
        write_wav(path, x, target_rms=target_rms)
        m = analyze(path)
        m["letter"] = letter
        m["name"] = name
        metrics.append(m)
        print(f"{letter} {fname}: dur={m['dur']}s rms={m['rms']} peak={m['peak']} crest={m['crest_db']}dB "
              f"centroid={m['centroid_hz']}Hz >3.5k={m['pct_gt_3500']}% >2.5k={m['pct_gt_2500']}% "
              f"audible={m['first_audible_s']}-{m['last_audible_s']}s onset50={m['time_to_50pct_env_ms']}ms")
    # current selection sound as heard in game: sun_full at pitch 1.15 and -4 dB -> resample + attenuate
    cur = os.path.join(ROOT, "assets", "audio", "duat", "sun_full.wav")
    if os.path.exists(cur):
        sr, x = read_wav(cur)
        # pitch up 1.15 (resample), then -4 dB
        n_out = int(round(len(x) / 1.15))
        xi = np.interp(np.arange(n_out) * 1.15, np.arange(len(x)), x) * (10.0 ** (-4.0 / 20.0))
        data = (np.clip(xi, -1, 1) * 32767.0).astype(np.int16)
        with wave.open(os.path.join(out_dir, "current_pick.wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(data.tobytes())
        cm = analyze(os.path.join(out_dir, "current_pick.wav"))
        cm["letter"] = "atual"
        cm["name"] = "sun_full 1.15x -4 dB (atual)"
        metrics.insert(0, cm)
    with open(os.path.join(out_dir, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump(metrics, fh, ensure_ascii=False, indent=2)


if __name__ == "__main__":
    main()
