"""Prototype vocalizations for Anubis's combo call (god voice on chain >= 4, scripts/game_3d.gd `_god_voice`).

Today only Ra has a signature vocalization (SoundMix.CHARACTER_VOICES["ra"] = Ra-Ancestral-Falcon.wav, 0.65 s),
so an Anubis run reaches chain 4+ in silence. Like the spell audio kits, 3 coherent options (A/B/C) synthesized
from scratch (NumPy/SciPy, no samples), 44.1 kHz mono 16-bit, warm mid-register. Scaled to a common RMS of 0.185
(Ra's reference is 0.176; peak capped at 0.85) so the 0 dB in-game playback compares timbre, not loudness:

  A  "Uivo de Chacal"        low jackal howl: pitch climbs A3 -> E4 and falls back while the vowel closes
                             (ah -> oo), vibrato, breath, deep ancestral resonance (A/D)
  B  "Chamado do Duat"       two-note funerary call A2 -> D3 (rising fourth), hollow vowel (oh), breath, low
                             drone and a dark hall echo (D/A)
  C  "Rugido do Guardiao"    short chesty growl with subharmonic roughness, dark vowel (uh -> oh) and stone
                             rumble (E/A)

Reference: the approved Ra "Ancestral Falcon" WAV is copied as reference_ra.wav (not a candidate) so the page can
compare duration, loudness and spectrum. Run: python tools/audio/anubis_voice_sfx.py [out_dir]
"""
import json
import os
import shutil
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
TAU = 2.0 * np.pi
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DEFAULT = os.path.join(ROOT, "docs", "art-previews", "anubis-voz-combo-2026-12-20", "audio")
RA_WAV = os.path.join(ROOT, "assets", "audio", "gods", "ra", "Ra-Ancestral-Falcon.wav")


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
    return signal.sosfilt(signal.butter(order, max(20.0, cutoff), btype="highpass", fs=SR, output="sos"), x)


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


def write_wav_rms(path, x, rms_target=0.185, peak_cap=0.85):
    """Scale the signal to a common RMS so the 0 dB in-game voice sits like Ra's (RMS 0.176); peak capped at 0.85."""
    x = np.asarray(x, dtype=np.float64)
    rms = float(np.sqrt(np.mean(x * x)))
    peak = float(np.max(np.abs(x)))
    scale = min(rms_target / max(rms, 1e-9), peak_cap / max(peak, 1e-9))
    y = x * scale
    data = np.clip(np.round(y * 32767.0), -32768, 32767).astype(np.int16)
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
    audible = np.where(db > -40.0)[0]
    first = float(audible[0] / sr) if len(audible) else 0.0
    last = float(audible[-1] / sr) if len(audible) else 0.0
    pk_i = int(np.argmax(env))
    onset50 = float(np.where(env[:pk_i + 1] >= env[pk_i] * 0.5)[0][0] / sr) if pk_i > 0 else 0.0
    return {"file": os.path.basename(path), "dur": round(dur, 3), "peak": round(peak, 3), "rms": round(rms, 3),
            "crest_db": round(crest, 1), "centroid_hz": int(round(cen)), "pct_gt_3500": round(hi35, 2),
            "pct_gt_2500": round(hi25, 2), "pct_lt_250": round(lo250, 2),
            "first_audible_s": round(first, 3), "last_audible_s": round(last, 3),
            "time_to_50pct_env_ms": round(onset50 * 1000.0, 1)}


# ---------------------------------------------------------------------------------------------------------------
# Voice building blocks
# ---------------------------------------------------------------------------------------------------------------

def harmonics(phase, count, tilt=1.0, odd_boost=0.0, seed=0, jitter=0.15):
    rng = np.random.default_rng(seed)
    x = np.zeros_like(phase)
    for k in range(1, count + 1):
        amp = 1.0 / (k ** tilt)
        if odd_boost and (k % 2 == 0):
            amp *= (1.0 - odd_boost)
        x += amp * np.sin(k * phase + rng.uniform(-jitter, jitter))
    return normalize(x, 1.0)


def vowel(src, formants, gains, bws, order=2):
    out = np.zeros_like(src)
    for f, g, bw in zip(formants, gains, bws):
        out += g * bandpass(src, max(40.0, f - bw), min(SR * 0.45, f + bw), order=order)
    return normalize(out, 1.0)


def glide(t, points):
    ts = [p[0] for p in points]
    vs = [p[1] for p in points]
    return np.interp(t, ts, vs)


def morph(a, b, m):
    return a * (1.0 - m) + b * m


def env_curve(t, points):
    """Smooth (cosine-eased) breakpoint envelope."""
    out = np.zeros_like(t)
    for i in range(len(points) - 1):
        t0, v0 = points[i]
        t1, v1 = points[i + 1]
        m = (t >= t0) & (t <= t1)
        out[m] = v0 + (v1 - v0) * sstep((t[m] - t0) / max(t1 - t0, 1e-6))
    return out


# ---------------------------------------------------------------------------------------------------------------
# A - Uivo de Chacal
# ---------------------------------------------------------------------------------------------------------------

def option_a():
    dur = 0.82
    t = t_axis(dur)
    n = len(t)
    rng = np.random.default_rng(4101)
    # pitch: starts low (G3-ish), climbs to E4 and falls back to F#3
    f0 = glide(t, [(0.00, 188.0), (0.06, 200.0), (0.20, 252.0), (0.34, 300.0), (0.48, 292.0),
                   (0.64, 236.0), (0.82, 180.0)])
    vib = 1.0 + 0.016 * np.sin(TAU * 5.6 * t + 0.4) * sstep((t - 0.13) / 0.12)
    wob = lowpass(rng.standard_normal(n), 14.0, order=1) * 0.008
    f = f0 * vib * (1.0 + wob)
    phase = TAU * np.cumsum(f) / SR
    src = harmonics(phase, 13, tilt=1.12, odd_boost=0.12, seed=4111)
    # breath riding the same formants
    breath_src = bandpass(rng.standard_normal(n), 260.0, 3000.0, order=2)
    # vowel: open howl "ah" closing to "oo" as the pitch peaks
    m = sstep((t - 0.16) / 0.28)
    v_ah = vowel(src, (700.0, 1220.0, 2500.0), (1.0, 0.55, 0.22), (140.0, 180.0, 260.0))
    v_oo = vowel(src, (430.0, 840.0, 2350.0), (1.0, 0.42, 0.16), (120.0, 150.0, 240.0))
    b_ah = vowel(breath_src, (700.0, 1220.0, 2500.0), (1.0, 0.55, 0.22), (140.0, 180.0, 260.0))
    b_oo = vowel(breath_src, (430.0, 840.0, 2350.0), (1.0, 0.42, 0.16), (120.0, 150.0, 240.0))
    voice = morph(v_ah, v_oo, m) + 0.20 * morph(b_ah, b_oo, m)
    presence = bandpass(voice, 600.0, 2900.0, order=2)
    # chest body below the formants + ancestral resonance (deep, slow-tremolo bed)
    chest = bandpass(voice, 95.0, 280.0, order=2) * 0.16
    anc_env = sstep(t / 0.08) * (0.72 + 0.28 * np.sin(TAU * 0.9 * t + 0.5)) * np.where(t > 0.56, np.exp(-(t - 0.56) / 0.16), 1.0)
    ancestor = (np.sin(TAU * 98.0 * t) * 0.62 + np.sin(TAU * 147.0 * t + 0.6) * 0.24) * anc_env
    # envelope: soft howl onset, crest in mid-call, natural fall
    env = env_curve(t, [(0.00, 0.0), (0.06, 0.30), (0.16, 0.62), (0.30, 0.94), (0.40, 1.0),
                        (0.52, 0.82), (0.62, 0.55), (0.72, 0.30), (0.78, 0.13), (0.82, 0.0)])
    # slight howl shimmer on the amplitude
    env *= 1.0 + 0.06 * np.sin(TAU * 6.2 * t + 1.1) * sstep((t - 0.18) / 0.2)
    x = (voice * 0.86 + presence * 0.55) * env * 0.78 + chest * env + ancestor * 0.15
    # a single dark echo for depth
    echo = np.zeros(n)
    place(echo, lowpass(x, 1500.0, order=2), 0.075, 0.18)
    x += echo
    x = sat(x, 1.16)
    x = lowpass(x, 3800.0, order=2)
    return fade_out(x, 0.05)


# ---------------------------------------------------------------------------------------------------------------
# B - Chamado do Duat
# ---------------------------------------------------------------------------------------------------------------

def option_b():
    dur = 0.86
    t = t_axis(dur)
    n = len(t)
    rng = np.random.default_rng(4202)
    # two notes: A2 (110 Hz) then a rising fourth to D3 (146.83 Hz)
    base = glide(t, [(0.00, 102.0), (0.055, 110.0), (0.275, 110.0), (0.365, 146.83), (0.86, 146.83)])
    vib = 1.0 + 0.006 * np.sin(TAU * 4.8 * t + 0.2) * sstep((t - 0.10) / 0.12)
    wob = lowpass(rng.standard_normal(n), 10.0, order=1) * 0.004
    f = base * vib * (1.0 + wob)
    phase = TAU * np.cumsum(f) / SR
    src = harmonics(phase, 24, tilt=1.02, odd_boost=0.30, seed=4211)
    breath_src = bandpass(rng.standard_normal(n), 240.0, 2400.0, order=2)
    # hollow vowel "oh" opening slightly on the second note
    m = sstep((t - 0.27) / 0.16)
    v_oh = vowel(src, (460.0, 800.0, 2450.0), (1.0, 0.50, 0.15), (110.0, 150.0, 220.0))
    v_ah = vowel(src, (560.0, 900.0, 2500.0), (1.0, 0.48, 0.15), (115.0, 150.0, 220.0))
    b_oh = vowel(breath_src, (460.0, 800.0, 2450.0), (1.0, 0.50, 0.15), (110.0, 150.0, 220.0))
    b_ah = vowel(breath_src, (560.0, 900.0, 2500.0), (1.0, 0.48, 0.15), (115.0, 150.0, 220.0))
    voice = morph(v_oh, v_ah, m) + 0.17 * morph(b_oh, b_ah, m)
    presence = bandpass(voice, 520.0, 2800.0, order=2)
    # dark body and drone (A1 / D2) under the two notes
    body = bandpass(voice, 85.0, 260.0, order=2) * 0.11
    drone = (np.sin(TAU * 55.0 * t + 0.2) * 0.55 + np.sin(TAU * 73.42 * t + 0.9) * 0.5
             + np.sin(TAU * 110.0 * t) * 0.18)
    # envelope: swell the first note, dip on the glide, swell the second note, fall away
    env = env_curve(t, [(0.00, 0.0), (0.05, 0.42), (0.16, 0.64), (0.26, 0.58), (0.315, 0.36),
                        (0.37, 0.55), (0.47, 0.92), (0.53, 1.0), (0.61, 0.80), (0.70, 0.42),
                        (0.78, 0.16), (0.86, 0.0)])
    x = (voice * 0.86 + presence * 0.55) * env * 0.76 + body * env + drone * sstep(t / 0.07) * env * 0.11
    # dark hall echo (two low-passed taps)
    echo = np.zeros(n)
    place(echo, lowpass(x, 1300.0, order=2), 0.12, 0.22)
    place(echo, lowpass(x, 700.0, order=2), 0.24, 0.09)
    x += echo
    x = sat(x, 1.18)
    x = lowpass(x, 3600.0, order=2)
    return fade_out(x, 0.05)


# ---------------------------------------------------------------------------------------------------------------
# C - Rugido do Guardiao
# ---------------------------------------------------------------------------------------------------------------

def option_c():
    dur = 0.70
    t = t_axis(dur)
    n = len(t)
    rng = np.random.default_rng(4303)
    # pitch: low chest growl rising a little then sinking
    f0 = glide(t, [(0.00, 86.0), (0.10, 96.0), (0.20, 102.0), (0.36, 92.0), (0.70, 74.0)])
    f0 = f0 * (1.0 + lowpass(rng.standard_normal(n), 20.0, order=1) * 0.012)
    phase = TAU * np.cumsum(f0) / SR
    # growl: main pulse train + subharmonic (period doubling) at half the pitch
    src = harmonics(phase, 34, tilt=1.0, odd_boost=0.10, seed=4311)
    sub = harmonics(0.5 * phase + 0.35, 17, tilt=0.95, odd_boost=0.16, seed=4312)
    grit = bandpass(rng.standard_normal(n), 160.0, 1900.0, order=2)
    src = normalize(src * 0.72 + sub * 0.52 + grit * 0.17, 1.0)
    # amplitude roughness at ~38 Hz (throat rattle)
    src *= 1.0 + 0.22 * np.sin(TAU * 38.0 * t + 0.4 * np.sin(TAU * 5.0 * t))
    breath_src = bandpass(rng.standard_normal(n), 180.0, 2200.0, order=2)
    m = sstep((t - 0.14) / 0.26)
    v_uh = vowel(src, (380.0, 720.0, 1900.0), (1.0, 0.45, 0.15), (110.0, 140.0, 220.0))
    v_oh = vowel(src, (440.0, 780.0, 1950.0), (1.0, 0.42, 0.14), (115.0, 140.0, 220.0))
    b_uh = vowel(breath_src, (380.0, 720.0, 1900.0), (1.0, 0.45, 0.15), (110.0, 140.0, 220.0))
    b_oh = vowel(breath_src, (440.0, 780.0, 1950.0), (1.0, 0.42, 0.14), (115.0, 140.0, 220.0))
    voice = morph(v_uh, v_oh, m) + 0.15 * morph(b_uh, b_oh, m)
    presence = bandpass(voice, 500.0, 2400.0, order=2)
    chest = bandpass(voice, 60.0, 220.0, order=2) * 0.40
    # stone weight: short low thud at the start + rumble under the growl
    thud = np.sin(TAU * np.cumsum(84.0 + 34.0 * np.exp(-t / 0.03)) / SR) * np.exp(-t / 0.085)
    rumble = bandpass(rng.standard_normal(n), 42.0, 150.0, order=2)
    rum_env = sstep(t / 0.05) * np.where(t > 0.22, np.exp(-(t - 0.22) / 0.16), 1.0)
    env = sstep(t / 0.035)
    env *= np.where(t > 0.20, np.exp(-(t - 0.20) / 0.155), 1.0)
    env *= 1.0 + 0.10 * np.sin(TAU * 11.0 * t + 0.7) * sstep((t - 0.06) / 0.05)
    env *= 1.0 - sstep((t - (dur - 0.06)) / 0.06)
    x = (voice * 0.86 + presence * 0.30) * env * 0.80 + chest * env + thud * 0.42 + normalize(rumble, 1.0) * rum_env * 0.12
    x = sat(x, 1.36)
    x = lowpass(x, 3200.0, order=2)
    return fade_out(x, 0.045)


# ---------------------------------------------------------------------------------------------------------------
# Outputs: WAVs, metrics and charts
# ---------------------------------------------------------------------------------------------------------------

OPTIONS = [("A", "Uivo de Chacal", "uivo", option_a, "uivo"),
           ("B", "Chamado do Duat", "chamado", option_b, "chamado"),
           ("C", "Rugido do Guardiao", "rugido", option_c, "rugido")]


def plot_charts(out_dir, files):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    bg = "#17110b"
    gold = "#f2b04a"
    cream = "#f6ead0"
    dim = "#cdbf9f"
    labels = [("Ra (referencia aprovada)", "reference_ra.wav"), ("A - Uivo de Chacal", "option_a_uivo.wav"),
              ("B - Chamado do Duat", "option_b_chamado.wav"), ("C - Rugido do Guardiao", "option_c_rugido.wav")]
    fig, axes = plt.subplots(len(labels), 2, figsize=(13.2, 1.75 * len(labels)), dpi=95,
                             gridspec_kw={"width_ratios": [1.55, 1.0]})
    fig.patch.set_facecolor(bg)
    for r, (lab, fn) in enumerate(labels):
        sr, x = read_wav(os.path.join(out_dir, fn))
        t = np.arange(len(x)) / sr
        ax = axes[r][0]
        ax.set_facecolor(bg)
        ax.plot(t, x, color=gold, linewidth=0.55)
        ax.fill_between(t, x, color=gold, alpha=0.18)
        ax.set_xlim(0.0, 1.0)
        ax.set_ylim(-0.95, 0.95)
        ax.set_title(lab, color=cream, fontsize=10.5, loc="left")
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
    fig.savefig(os.path.join(out_dir, "chart_voices.png"), facecolor=bg)
    plt.close(fig)


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else OUT_DEFAULT
    os.makedirs(out_dir, exist_ok=True)
    os.makedirs(os.path.join(out_dir, "..", "img"), exist_ok=True)
    shutil.copyfile(RA_WAV, os.path.join(out_dir, "reference_ra.wav"))
    metrics = []
    for key, name, slug, fn, _cap in OPTIONS:
        wav = fn()
        path = os.path.join(out_dir, "option_%s_%s.wav" % (key.lower(), slug))
        write_wav_rms(path, wav, rms_target=0.185, peak_cap=0.85)
        m = analyze(path)
        m.update({"option": key, "name": name})
        metrics.append(m)
        print(f"{os.path.basename(path):26s} dur={m['dur']:.2f}s rms={m['rms']:.3f} peak={m['peak']:.2f} "
              f"crest={m['crest_db']:.1f} cen={m['centroid_hz']:4d}Hz >3.5k={m['pct_gt_3500']:4.1f}% "
              f">2.5k={m['pct_gt_2500']:4.1f}% <250={m['pct_lt_250']:4.1f}%")
    m = analyze(os.path.join(out_dir, "reference_ra.wav"))
    m.update({"option": "ref", "name": "Ra - Ancestral Falcon"})
    metrics.append(m)
    print(f"{'reference_ra.wav':26s} dur={m['dur']:.2f}s rms={m['rms']:.3f} peak={m['peak']:.2f} "
          f"crest={m['crest_db']:.1f} cen={m['centroid_hz']:4d}Hz >3.5k={m['pct_gt_3500']:4.1f}% "
          f">2.5k={m['pct_gt_2500']:4.1f}% <250={m['pct_lt_250']:4.1f}%")
    with open(os.path.join(out_dir, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump(metrics, fh, ensure_ascii=False, indent=2)
    plot_charts(out_dir, metrics)
    print("written to", out_dir)


if __name__ == "__main__":
    main()
