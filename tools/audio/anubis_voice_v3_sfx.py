"""Round 3 of Anubis's combo call (god voice on chain >= 4): REAL wolf howls, HARD LIMIT <= 0.8 s, mastered for impact.

Round 2 (tools/audio/anubis_voice_v2_sfx.py) was rejected by the creator: "isso e inaceitavel, n pode ter duracao maior
que .8 segundos" - the real-howl edits were 2.60-3.05 s long. Round 3 keeps the real recordings and the impact
processing but cuts each option to the loudest 0.77-0.79 s howl blast (never above 0.80 s; asserted in main):

  A  "Uivo do Lobo"       the loudest stretch of 11wolf.wav (2.00-2.77 s: the howl surge, crest and fall), high-pass
                          85 Hz, presence lift 1.3-3.8 kHz, short fades - raw, loud, immediate (0.77 s)
  B  "Uivo do Guardiao"   the loudest 0.56 s of the howl pitched down 4 semitones (0.70 s) + sub-bass boom 40-62 Hz,
                          rumble following the howl, a short dark echo tail inside the 0.80 s cap (0.79 s)
  C  "Alcateia do Duat"   the 0.76 s lead howl + a 0.74 s European pack burst (Rallying.ogg, -2 st) + a 0.70 s USFWS
                          chorus burst (Wolf_howls.ogg, hum removed) + sub impact + gentle saturation (0.79 s)

Sources (sources/):
  11wolf.wav      "11wolf.wav" by Data Clock (2022-10-04), CC BY 4.0, Wikimedia Commons
                  https://commons.wikimedia.org/wiki/File:11wolf.wav
  Rallying.ogg    "Rallying.ogg" by Retron (July 2005), public domain (PD-user-en), Wikimedia Commons
                  https://commons.wikimedia.org/wiki/File:Rallying.ogg
  Wolf_howls.ogg  "Wolf howls.ogg", U.S. Fish and Wildlife Service, public domain (PD-USGov-FWS), Wikimedia Commons
                  https://commons.wikimedia.org/wiki/File:Wolf_howls.ogg
Reference: the approved Ra "Ancestral Falcon" WAV is copied as reference_ra.wav (not a candidate).
Run: python tools/audio/anubis_voice_v3_sfx.py [out_dir]
"""
import json
import os
import shutil
import subprocess
import sys
import wave
from fractions import Fraction

import numpy as np
from scipy import signal

SR = 44100
TAU = 2.0 * np.pi
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "anubis-voz-combo-v3-2026-12-20")
OUT_DEFAULT = os.path.join(PAGE, "audio")
SRC = os.path.join(PAGE, "sources")
RA_WAV = os.path.join(ROOT, "assets", "audio", "gods", "ra", "Ra-Ancestral-Falcon.wav")


# ---------------------------------------------------------------------------------------------------------------
# IO / basics
# ---------------------------------------------------------------------------------------------------------------

def load_src(name):
    """Decode a source recording to mono 44.1 kHz float (cached as <name>.44k.wav beside it)."""
    base = os.path.join(SRC, name)
    wav = base + ".44k.wav"
    if not os.path.exists(wav):
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-i", base, "-ac", "1", "-ar", str(SR),
                        "-c:a", "pcm_s16le", wav], check=True)
    with wave.open(wav, "rb") as w:
        x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
    return x


def read_wav(path):
    with wave.open(path, "rb") as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        sw = w.getsampwidth()
        raw = w.readframes(w.getnframes())
    if sw == 2:
        x = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
    else:
        x = np.frombuffer(raw, dtype=np.int32).astype(np.float64) / 2147483648.0
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)
    return sr, x


def write_samples(path, x):
    """Write samples as-is (no re-normalisation: used after fit_level)."""
    data = np.clip(np.round(np.asarray(x, dtype=np.float64) * 32767.0), -32768, 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def write_wav(path, x, peak=0.85):
    x = np.asarray(x, dtype=np.float64)
    m = float(np.max(np.abs(x)))
    if m > 1e-12:
        x = x * (peak / m)
    data = np.clip(np.round(x * 32767.0), -32768, 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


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


def bandpass(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [max(20.0, lo), min(SR * 0.45, hi)], btype="bandpass", fs=SR, output="sos"), x)


def highpass(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, max(15.0, fc), btype="highpass", fs=SR, output="sos"), x)


def lowpass(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, min(SR * 0.45, fc), btype="lowpass", fs=SR, output="sos"), x)


def rms_norm(x, target=1.0):
    r = float(np.sqrt(np.mean(x * x)))
    return x * (target / r) if r > 1e-12 else x


def peak_norm(x, target=1.0):
    m = float(np.max(np.abs(x)))
    return x * (target / m) if m > 1e-12 else x


def fade(x, fin=0.008, fout=0.05):
    x = x.copy()
    ni = min(len(x), max(1, int(fin * SR)))
    no = min(len(x), max(1, int(fout * SR)))
    x[:ni] *= 0.5 - 0.5 * np.cos(np.linspace(0.0, np.pi, ni))
    x[-no:] *= 0.5 + 0.5 * np.cos(np.linspace(0.0, np.pi, no))
    return x


def cut(x, t0, t1):
    return x[int(round(t0 * SR)):int(round(t1 * SR))].copy()


def pitch_down(x, factor):
    """Resample so the pitch drops by `factor` (<1): slower, longer (output length = len / factor)."""
    frac = Fraction(float(factor)).limit_denominator(1500)
    return signal.resample_poly(x, frac.denominator, frac.numerator)


def fit_level(x, rms_target=0.27, peak_cap=0.85):
    """Loudness-match the candidates (RMS ~0.27 = about +3.7 dB over Ra's 0.176) without exceeding the peak cap."""
    x = np.asarray(x, dtype=np.float64)
    r = float(np.sqrt(np.mean(x * x)))
    m = float(np.max(np.abs(x)))
    scale = min(rms_target / max(r, 1e-9), peak_cap / max(m, 1e-9))
    return x * scale


def soft_drive(x, drive=1.25):
    """Gentle tanh saturation: tames the tallest peaks (more density/punch) without audible distortion."""
    x = np.asarray(x, dtype=np.float64)
    m = float(np.max(np.abs(x)))
    if m < 1e-12:
        return x
    return np.tanh(x / m * drive) / np.tanh(drive) * m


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


def smooth_env(x, ms=30.0):
    w = max(1, int(SR * ms / 1000.0))
    e = np.sqrt(np.convolve(x * x, np.ones(w) / w, mode="same"))
    return peak_norm(e, 1.0)


def sub_boom(dur, f_hi=64.0, f_lo=42.0, tau=0.32, attack=0.012, glide=0.34):
    t = np.arange(int(dur * SR)) / SR
    f = f_lo + (f_hi - f_lo) * np.exp(-t / glide)
    x = np.sin(TAU * np.cumsum(f) / SR) * np.exp(-t / tau)
    x[:int(attack * SR)] *= np.linspace(0.0, 1.0, int(attack * SR)) ** 1.5
    return x


def sub_rumble(dur, env, gain=1.0, seed=11):
    """Low 45-120 Hz rumble following the howl envelope (low-passed noise)."""
    rng = np.random.default_rng(seed)
    n = min(len(env), int(dur * SR))
    nz = lowpass(highpass(rng.standard_normal(n), 45.0, order=2), 130.0, order=2)
    return peak_norm(nz * 0.65 + 0.35 * np.sin(TAU * 58.0 * np.arange(n) / SR)) * env[:n] * gain


# ---------------------------------------------------------------------------------------------------------------
# A - Uivo do Lobo (the loudest 0.77 s of the real close howl)
# ---------------------------------------------------------------------------------------------------------------

MAX_DUR = 0.795   # hard creator limit: the voice cannot exceed 0.8 s


def option_a():
    w = load_src("11wolf.wav")
    x = cut(w, 2.00, 2.77)                     # loudest howl surge -> crest -> fall (RMS 0.30 -> 0.60)
    x = highpass(x, 85.0, order=2)
    x = x + 0.30 * bandpass(x, 1300.0, 3800.0, order=2)   # presence lift: more bite
    x = fade(x, 0.006, 0.035)
    return x


# ---------------------------------------------------------------------------------------------------------------
# B - Uivo do Guardiao (0.70 s deep howl + sub boom + short dark echo inside 0.80 s)
# ---------------------------------------------------------------------------------------------------------------

def option_b():
    w = load_src("11wolf.wav")
    src = cut(w, 2.03, 2.59)                   # 0.56 s -> 0.70 s after the -4 st drop
    src = pitch_down(src, 2.0 ** (-4.0 / 12.0))
    src = highpass(src, 50.0, order=2)
    src = src + 0.32 * bandpass(src, 700.0, 2800.0, order=2)
    src = fade(src, 0.006, 0.05)
    n = len(src) + int(0.085 * SR)             # room for one dark echo tap; still <= 0.8 s
    out = np.zeros(n)
    out[:len(src)] += peak_norm(src) * 0.86
    env = smooth_env(src, 35.0)
    place(out, sub_boom(0.62, 64.0, 40.0, tau=0.24, attack=0.010), 0.02, 0.48)
    rum = sub_rumble(len(src) / SR, env, 0.50, seed=11)
    out[:len(rum)] += rum * 0.24
    echo = np.zeros(n)
    place(echo, lowpass(out, 900.0, order=2), 0.085, 0.20)
    out += echo
    out = fade(out, 0.006, 0.04)
    return out


# ---------------------------------------------------------------------------------------------------------------
# C - Alcateia do Duat (lead + pack burst + USFWS chorus burst + sub impact, all inside 0.80 s)
# ---------------------------------------------------------------------------------------------------------------

def option_c():
    lead = load_src("11wolf.wav")
    lead = cut(lead, 2.01, 2.77)               # 0.76 s howl burst
    lead = highpass(lead, 85.0, order=2)
    lead = lead + 0.24 * bandpass(lead, 1300.0, 3600.0, order=2)
    lead = peak_norm(lead)

    pack = load_src("Rallying.ogg")
    pack = cut(pack, 9.58, 10.24)              # 0.66 s of dense European wolf chorus -> 0.74 s at -2 st
    pack = pitch_down(highpass(pack, 170.0, order=2), 2.0 ** (-2.0 / 12.0))
    pack = lowpass(pack, 5200.0, order=2)
    pack = peak_norm(pack[:int(0.75 * SR)])
    pack = fade(pack, 0.02, 0.06)

    chorus = load_src("Wolf_howls.ogg")
    chorus = cut(chorus, 0.42, 1.12)           # 0.70 s overlapping USFWS howls
    chorus = highpass(chorus, 320.0, order=2)  # removes the low hum of the recording
    chorus = peak_norm(chorus)
    chorus = fade(chorus, 0.02, 0.07)

    n = int(0.79 * SR)
    out = np.zeros(n)
    place(out, lead, 0.0, 0.82)
    place(out, pack, 0.02, 0.50)
    place(out, chorus, 0.03, 0.36)
    place(out, sub_boom(0.62, 68.0, 42.0, tau=0.22, attack=0.008), 0.02, 0.48)
    env = smooth_env(lead, 35.0)
    rum = sub_rumble(0.76, env, 0.50, seed=11)
    out[:len(rum)] += rum * 0.22
    out = highpass(out, 38.0, order=2)
    out = soft_drive(out, 1.22)
    out = fade(out, 0.006, 0.045)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Outputs: WAVs, metrics and chart, with the Ra reference
# ---------------------------------------------------------------------------------------------------------------

OPTIONS = [("A", "Uivo do Lobo", "uivo_lobo", option_a,
            "O trecho mais forte do uivo real (11wolf.wav, 2,00-2,77 s): a subida, o auge e a queda, com high-pass 85 Hz e ganho de presenca. O mais cru e imediato."),
           ("B", "Uivo do Guardiao", "uivo_guardiao", option_b,
            "O trecho mais forte 4 semitons abaixo (0,70 s) + boom de sub-graves 40-64 Hz, ronco seguindo o uivo e um eco escuro curto - tudo dentro de 0,80 s. O mais cinematografico e pesado."),
           ("C", "Alcateia do Duat", "alcateia_duat", option_c,
            "Uivo lider (11wolf.wav) + rajada da matilha europeia (Rallying.ogg, -2 semitons) + rajada do coro do USFWS (Wolf_howls.ogg, sem zumbido) + impacto de sub-graves, tudo em 0,79 s. O mais gigantesco.")]


def plot_charts(out_dir):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    bg = "#17110b"
    gold = "#f2b04a"
    cream = "#f6ead0"
    dim = "#cdbf9f"
    labels = [("Ra - Ancestral Falcon (referencia aprovada, 0,65 s)", "reference_ra.wav"),
              ("A - Uivo do Lobo (real, 0,77 s)", "option_a_uivo_lobo.wav"),
              ("B - Uivo do Guardiao (grave + sub, 0,79 s)", "option_b_uivo_guardiao.wav"),
              ("C - Alcateia do Duat (coro + impacto, 0,79 s)", "option_c_alcateia_duat.wav")]
    fig, axes = plt.subplots(len(labels), 2, figsize=(13.2, 1.8 * len(labels)), dpi=95,
                             gridspec_kw={"width_ratios": [1.55, 1.0]})
    fig.patch.set_facecolor(bg)
    for r, (lab, fn) in enumerate(labels):
        sr, x = read_wav(os.path.join(out_dir, fn))
        t = np.arange(len(x)) / sr
        ax = axes[r][0]
        ax.set_facecolor(bg)
        ax.plot(t, x, color=gold, linewidth=0.55)
        ax.fill_between(t, x, color=gold, alpha=0.18)
        ax.set_xlim(0.0, 0.85)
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
                       cmap="magma", vmin=-95, vmax=-25)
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
    for key, name, slug, fn, _desc in OPTIONS:
        raw = fn()
        dur_raw = len(raw) / SR
        assert dur_raw <= MAX_DUR, "option %s duration %.3f s exceeds the 0.8 s limit" % (key, dur_raw)
        x = fit_level(raw, rms_target=0.30, peak_cap=0.85)
        path = os.path.join(out_dir, "option_%s_%s.wav" % (key.lower(), slug))
        write_samples(path, x)
        m = analyze(path)
        assert m["dur"] <= 0.8, "written %s is %.3f s" % (path, m["dur"])
        m.update({"option": key, "name": name})
        metrics.append(m)
        print(f"{os.path.basename(path):28s} dur={m['dur']:.3f}s rms={m['rms']:.3f} peak={m['peak']:.2f} "
              f"crest={m['crest_db']:.1f} cen={m['centroid_hz']:4d}Hz >3.5k={m['pct_gt_3500']:4.1f}% "
              f">2.5k={m['pct_gt_2500']:4.1f}% <250={m['pct_lt_250']:4.1f}%")
    m = analyze(os.path.join(out_dir, "reference_ra.wav"))
    m.update({"option": "ref", "name": "Ra - Ancestral Falcon"})
    metrics.append(m)
    print(f"{'reference_ra.wav':28s} dur={m['dur']:.3f}s rms={m['rms']:.3f} peak={m['peak']:.2f} "
          f"crest={m['crest_db']:.1f} cen={m['centroid_hz']:4d}Hz >3.5k={m['pct_gt_3500']:4.1f}% "
          f">2.5k={m['pct_gt_2500']:4.1f}% <250={m['pct_lt_250']:4.1f}%")
    with open(os.path.join(out_dir, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump(metrics, fh, ensure_ascii=False, indent=2)
    plot_charts(out_dir)
    print("written to", out_dir)


if __name__ == "__main__":
    main()
