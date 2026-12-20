"""Round 2 of Anubis's combo call (god voice on chain >= 4): REAL wolf howl recordings, edited for impact.

Round 1 (tools/audio/anubis_voice_sfx.py) was rejected by the creator: "nenhum e bom, eu preciso de um uivo mais
impactante" - the 3 from-scratch syntheses (0.70-0.86 s, RMS 0.185, soft horn-like swell) had no bite. Round 2
starts from real recordings (public domain / CC BY, stored under sources/ with credits) and masters them for
impact (long howl arcs, real harmonics, louder RMS, sub weight, dark echo):

  A  "Uivo do Lobo"        the close wolf howl (11wolf.wav, CC BY 4.0 Data Clock): full 2.6 s arc, slight presence
                           lift, high-pass 90 Hz, peak 0.85 - raw, loud, immediate
  B  "Uivo do Guardiao"    the same howl pitched down 4 semitones (bigger chest), sub-bass boom + rumble, dark hall
                           echo, presence lift: a giant guardian's howl
  C  "Alcateia do Duat"    the close howl as lead + the PD European wolf pack "rallying" (Rallying.ogg) and the
                           USFWS "Wolf howls" chorus (Wolf howls.ogg) layered as answering voices + sub impact:
                           a wall of howls

Sources (sources/):
  11wolf.wav      "11wolf.wav" by Data Clock (2022-10-04), CC BY 4.0, Wikimedia Commons
                  https://commons.wikimedia.org/wiki/File:11wolf.wav
  Rallying.ogg    "Rallying.ogg" by Retron (July 2005), public domain (PD-user-en), Wikimedia Commons
                  https://commons.wikimedia.org/wiki/File:Rallying.ogg
  Wolf_howls.ogg  "Wolf howls.ogg", U.S. Fish and Wildlife Service, public domain (PD-USGov-FWS), Wikimedia Commons
                  https://commons.wikimedia.org/wiki/File:Wolf_howls.ogg
Reference: the approved Ra "Ancestral Falcon" WAV is copied as reference_ra.wav (not a candidate).
Run: python tools/audio/anubis_voice_v2_sfx.py [out_dir]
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
PAGE = os.path.join(ROOT, "docs", "art-previews", "anubis-voz-combo-v2-2026-12-20")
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
# A - Uivo do Lobo (the close real howl, lightly cleaned/mastered)
# ---------------------------------------------------------------------------------------------------------------

def option_a():
    w = load_src("11wolf.wav")
    x = cut(w, 0.22, 2.82)                     # full howl arc (whine onset -> long howl -> fall)
    x = highpass(x, 90.0, order=2)             # remove mic/room rumble only
    x = x + 0.24 * bandpass(x, 1300.0, 3600.0, order=2)   # presence lift: more bite
    x = fade(x, 0.006, 0.035)
    return x


# ---------------------------------------------------------------------------------------------------------------
# B - Uivo do Guardiao (deep, giant, cinematic)
# ---------------------------------------------------------------------------------------------------------------

def option_b():
    w = load_src("11wolf.wav")
    src = cut(w, 0.22, 2.42)                   # 2.20 s -> 2.77 s after the -4 st drop
    src = pitch_down(src, 2.0 ** (-4.0 / 12.0))
    src = highpass(src, 52.0, order=2)
    src = src + 0.30 * bandpass(src, 700.0, 2600.0, order=2)   # keep the howl clear after pitching down
    src = fade(src, 0.006, 0.12)
    n = len(src) + int(0.20 * SR)
    out = np.zeros(n)
    out[:len(src)] += peak_norm(src) * 0.86
    env = smooth_env(src, 40.0)
    # sub-bass boom at the howl onset + rumble riding the howl
    place(out, sub_boom(1.6, 62.0, 40.0, tau=0.42, attack=0.015), 0.05, 0.52)
    rum = sub_rumble(len(src) / SR, env, 0.55)
    out[:len(rum)] += rum * 0.30
    # dark hall echo (two low-passed taps)
    echo = np.zeros(n)
    place(echo, lowpass(out, 900.0, order=2), 0.12, 0.24)
    place(echo, lowpass(out, 520.0, order=2), 0.25, 0.11)
    out += echo
    out = fade(out, 0.006, 0.14)
    return out


# ---------------------------------------------------------------------------------------------------------------
# C - Alcateia do Duat (lead howl + European pack rallying + USFWS howl chorus + sub impact)
# ---------------------------------------------------------------------------------------------------------------

def option_c():
    lead = load_src("11wolf.wav")
    lead = cut(lead, 0.22, 2.82)
    lead = highpass(lead, 90.0, order=2)
    lead = lead + 0.22 * bandpass(lead, 1300.0, 3600.0, order=2)
    lead = peak_norm(lead)

    pack = load_src("Rallying.ogg")
    pack = cut(pack, 5.25, 8.0)                # dense European wolf chorus
    pack = highpass(pack, 170.0, order=2)
    pack = lowpass(pack, 5200.0, order=2)
    pack = pitch_down(pack, 2.0 ** (-2.0 / 12.0))   # slightly lower, answering-voice weight (2.75 -> 3.09 s)
    pack = peak_norm(pack[:int(3.0 * SR)])
    pack = fade(pack, 0.12, 0.25)

    chorus = load_src("Wolf_howls.ogg")
    chorus = cut(chorus, 0.35, 2.45)           # overlapping USFWS howls
    chorus = highpass(chorus, 320.0, order=2)  # removes the recording's low hum
    chorus = peak_norm(chorus)
    chorus = fade(chorus, 0.10, 0.20)

    dur = 3.05
    n = int(dur * SR)
    out = np.zeros(n)
    place(out, lead, 0.0, 0.80)
    place(out, pack, 0.14, 0.52)
    place(out, chorus, 0.30, 0.36)
    # second lead answer a beat later, slightly pitched up for depth (echo voice of the pack)
    ans = fade(pitch_down(lead[:int(1.25 * SR)], 2.0 ** (2.0 / 12.0)), 0.005, 0.10)
    place(out, ans, 0.95, 0.22)
    # sub impact at the first howl attack + rumble
    place(out, sub_boom(1.5, 68.0, 42.0, tau=0.36, attack=0.010), 0.06, 0.50)
    env = smooth_env(lead, 40.0)
    rum = sub_rumble(len(lead) / SR, env, 0.55)
    out[:len(rum)] += rum * 0.26
    out = highpass(out, 38.0, order=2)
    out = soft_drive(out, 1.22)
    out = fade(out, 0.006, 0.16)
    return out


# ---------------------------------------------------------------------------------------------------------------
# Outputs: WAVs, metrics and chart, with the Ra reference
# ---------------------------------------------------------------------------------------------------------------

OPTIONS = [("A", "Uivo do Lobo", "uivo_lobo", option_a,
            "O uivo real e proximo (11wolf.wav): o arco inteiro de 2,6 s, sem processamento pesado - ganho de presenca e corte de rumo. E o mais cru e imediato."),
           ("B", "Uivo do Guardiao", "uivo_guardiao", option_b,
            "O mesmo uivo 4 semitons mais grave (peito enorme), com boom de sub-graves, ronco seguindo o uivo, eco escuro de salao e presenca mantida. O mais cinematografico e pesado."),
           ("C", "Alcateia do Duat", "alcateia_duat", option_c,
            "Uivo lider (11wolf.wav) + a matilha europeia em coro (Rallying.ogg) + o coro de lobos do USFWS (Wolf howls.ogg), com resposta atrasada e impacto de sub-graves. O mais gigantesco: um muro de uivos.")]


def plot_charts(out_dir):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    bg = "#17110b"
    gold = "#f2b04a"
    cream = "#f6ead0"
    dim = "#cdbf9f"
    labels = [("Ra - Ancestral Falcon (referencia aprovada)", "reference_ra.wav"),
              ("A - Uivo do Lobo (real, 2,58 s)", "option_a_uivo_lobo.wav"),
              ("B - Uivo do Guardiao (grave + sub, 2,97 s)", "option_b_uivo_guardiao.wav"),
              ("C - Alcateia do Duat (coro + impacto, 3,05 s)", "option_c_alcateia_duat.wav")]
    fig, axes = plt.subplots(len(labels), 2, figsize=(13.2, 1.8 * len(labels)), dpi=95,
                             gridspec_kw={"width_ratios": [1.55, 1.0]})
    fig.patch.set_facecolor(bg)
    for r, (lab, fn) in enumerate(labels):
        sr, x = read_wav(os.path.join(out_dir, fn))
        t = np.arange(len(x)) / sr
        ax = axes[r][0]
        ax.set_facecolor(bg)
        ax.plot(t, x, color=gold, linewidth=0.45)
        ax.fill_between(t, x, color=gold, alpha=0.18)
        ax.set_xlim(0.0, 3.2)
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
        x = fit_level(fn(), rms_target=0.275, peak_cap=0.85)
        path = os.path.join(out_dir, "option_%s_%s.wav" % (key.lower(), slug))
        write_samples(path, x)
        m = analyze(path)
        m.update({"option": key, "name": name})
        metrics.append(m)
        print(f"{os.path.basename(path):28s} dur={m['dur']:.2f}s rms={m['rms']:.3f} peak={m['peak']:.2f} "
              f"crest={m['crest_db']:.1f} cen={m['centroid_hz']:4d}Hz >3.5k={m['pct_gt_3500']:4.1f}% "
              f">2.5k={m['pct_gt_2500']:4.1f}% <250={m['pct_lt_250']:4.1f}%")
    m = analyze(os.path.join(out_dir, "reference_ra.wav"))
    m.update({"option": "ref", "name": "Ra - Ancestral Falcon"})
    metrics.append(m)
    print(f"{'reference_ra.wav':28s} dur={m['dur']:.2f}s rms={m['rms']:.3f} peak={m['peak']:.2f} "
          f"crest={m['crest_db']:.1f} cen={m['centroid_hz']:4d}Hz >3.5k={m['pct_gt_3500']:4.1f}% "
          f">2.5k={m['pct_gt_2500']:4.1f}% <250={m['pct_lt_250']:4.1f}%")
    with open(os.path.join(out_dir, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump(metrics, fh, ensure_ascii=False, indent=2)
    plot_charts(out_dir)
    print("written to", out_dir)


if __name__ == "__main__":
    main()
