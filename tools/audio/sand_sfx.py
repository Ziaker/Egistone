"""Three audition options for the negative sand block SFX (Egistone, 2026-12-19).

Creator: "quero que tenha um sfx melhor pra areia, me de 3 opcoes". The sand block has two sound moments:
  wear     - a player swap wears the sand veil (short sand puff, ~0.30-0.34 s)
  crumble  - the block crumbles into sand on the third swap / a falling block / the sand wave (0.85-0.95 s)

  A  "Areia Seca"        dry granular hiss: fine high sand grains over a soft bed; no stone crack.
  B  "Ampulheta"         a soft stone tap at t=0, then a falling stream of sand (wobbling mid-band "srrr")
                         with a warm low body and a few trailing grains.
  C  "Pedra Esfarelando" stone crack + low thud at t=0, heavier rubble grains and a wide sand spill that settles
                         into discrete ticks; the heaviest/most "block breaks into sand" option.

Synthesized from scratch (no samples), 44.1 kHz mono 16-bit WAV, peak 0.85. Writes:
  docs/art-previews/areia-som-3-opcoes-2026-12-19/audio/{a,b,c}_{wear,crumble}.wav, atual_crumble.wav,
  metrics.json, espectrogramas.png
Run: python tools/audio/sand_sfx.py
"""
import json
import os
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DEFAULT = os.path.join(ROOT, "docs", "art-previews", "areia-som-3-opcoes-2026-12-19", "audio")
DUAT = os.path.join(ROOT, "assets", "audio", "duat")


def t_axis(sec):
    return np.arange(int(round(SR * sec))) / SR


def normalize(x, peak=1.0):
    m = float(np.max(np.abs(x)))
    return x * (peak / m) if m > 1e-12 else x


def bp(x, lo, hi, order=2):
    lo = max(20.0, lo)
    hi = min(SR * 0.45, hi)
    return signal.sosfilt(signal.butter(order, [lo, hi], btype="bandpass", fs=SR, output="sos"), x)


def lp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, btype="lowpass", fs=SR, output="sos"), x)


def hp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, fc, btype="highpass", fs=SR, output="sos"), x)


def sat(x, drive=1.25):
    m = float(np.max(np.abs(x)))
    if m < 1e-12:
        return x
    y = np.tanh(x / m * drive) / np.tanh(drive)
    return y * m


def env_ad(n, attack_s, tau_s, hold_s=0.0):
    t = np.arange(n) / SR
    a = 1.0 - np.exp(-t / max(attack_s, 1e-4))
    d = np.exp(-np.maximum(0.0, t - hold_s) / max(tau_s, 1e-4))
    return a * d


def fade_edges(x, fin=0.002, fout=0.035):
    x = x.copy()
    ni = min(len(x), max(1, int(fin * SR)))
    no = min(len(x), max(1, int(fout * SR)))
    x[:ni] *= 0.5 - 0.5 * np.cos(np.linspace(0.0, np.pi, ni))
    x[-no:] *= 0.5 + 0.5 * np.cos(np.linspace(0.0, np.pi, no))
    return x


def grain_layer(n, rng, count, lo, hi, grain_ms=(2.5, 5.5), amp_pow=1.7, pdf=None, decay_frac=0.28):
    """A cloud of short noise grains: `count` grains of `grain_ms` length at times drawn from `pdf` (or uniform),
    band-passed lo..hi."""
    out = np.zeros(n)
    if pdf is None:
        pos = rng.integers(0, max(1, n), count)
    else:
        cdf = np.cumsum(np.maximum(pdf, 0.0))
        if cdf[-1] <= 1e-12:
            return out
        cdf = cdf / cdf[-1]
        pos = np.searchsorted(cdf, rng.random(count))
        pos = np.clip(pos, 0, n - 1)
    for p0 in pos:
        L = int(rng.uniform(grain_ms[0], grain_ms[1]) * SR / 1000.0)
        if p0 >= n or L < 2:
            continue
        L = min(L, n - p0)
        tau = max(1.0, L * decay_frac)
        k = rng.standard_normal(L) * np.exp(-np.arange(L) / tau)
        a = rng.uniform(0.10, 1.0) ** amp_pow
        out[p0:p0 + L] += k * a
    return bp(out, lo, hi, order=2)


def stone_tap(n, rng, f1=165.0, f2=330.0, gain=0.5, tau1=0.035, tau2=0.022):
    t = np.arange(n) / SR
    x = np.sin(2.0 * np.pi * f1 * t + 0.3) * np.exp(-t / tau1) + 0.5 * np.sin(2.0 * np.pi * f2 * t + 0.8) * np.exp(-t / tau2)
    x *= 1.0 - np.exp(-t / 0.0015)
    click = bp(rng.standard_normal(n), 900, 3200) * np.exp(-t / 0.004) * 0.5
    return (x + click) * gain


# ----------------------------------------------------------------------------------------------------------------
# Option A - Areia Seca (dry granular hiss)
# ----------------------------------------------------------------------------------------------------------------

def make_a_wear():
    r = np.random.default_rng(1101)
    n = int(SR * 0.30)
    env = env_ad(n, 0.008, 0.075)
    bed = bp(r.standard_normal(n), 1800, 8500) * env * 0.50
    g = grain_layer(n, r, 150, 2200, 8000, (2.0, 4.5), 1.6, pdf=env_ad(n, 0.006, 0.085)) * 0.90
    low = bp(r.standard_normal(n), 250, 700) * env_ad(n, 0.010, 0.050) * 0.25
    return sat(fade_edges(bed + g + low), 1.20)


def make_a_crumble():
    r = np.random.default_rng(1102)
    n = int(SR * 0.85)
    env = env_ad(n, 0.012, 0.22, 0.02)
    bed = bp(r.standard_normal(n), 1700, 9000) * env * 0.55
    pdf = env_ad(n, 0.012, 0.26, 0.03)
    g = grain_layer(n, r, 650, 2100, 8200, (2.2, 5.2), 1.7, pdf=pdf) * 0.85
    g2 = grain_layer(n, r, 140, 700, 2200, (4.0, 9.0), 1.5, pdf=pdf) * 0.35
    low = bp(r.standard_normal(n), 220, 650) * env_ad(n, 0.015, 0.12, 0.02) * 0.32
    return sat(fade_edges(bed + g + g2 + low), 1.25)


# ----------------------------------------------------------------------------------------------------------------
# Option B - Ampulheta (soft stone tap + falling sand stream)
# ----------------------------------------------------------------------------------------------------------------

def make_b_wear():
    r = np.random.default_rng(2101)
    n = int(SR * 0.32)
    t = np.arange(n) / SR
    env = env_ad(n, 0.010, 0.080)
    wob = 0.72 + 0.28 * np.sin(2.0 * np.pi * 38.0 * t + 0.6)
    stream = bp(r.standard_normal(n), 900, 4200) * env * wob * 0.55
    hiss = bp(r.standard_normal(n), 2500, 8000) * env * 0.35
    g = grain_layer(n, r, 120, 1500, 6500, (2.5, 5.0), 1.6, pdf=env_ad(n, 0.008, 0.085)) * 0.55
    tap = stone_tap(n, r, 170.0, 340.0, 0.28, 0.028, 0.018)
    return sat(fade_edges(tap + stream + hiss + g), 1.20)


def make_b_crumble():
    r = np.random.default_rng(2102)
    n = int(SR * 0.90)
    t = np.arange(n) / SR
    env = env_ad(n, 0.020, 0.26, 0.04)
    wob = 0.66 + 0.34 * np.sin(2.0 * np.pi * 34.0 * t + 0.4) * np.exp(-t / 0.6)
    stream = bp(r.standard_normal(n), 850, 4000) * env * wob * 0.60
    hiss = bp(r.standard_normal(n), 2400, 8500) * env * 0.40
    pdf = env_ad(n, 0.020, 0.30, 0.05)
    g = grain_layer(n, r, 520, 1500, 6500, (2.5, 5.5), 1.7, pdf=pdf) * 0.60
    low = bp(r.standard_normal(n), 110, 320) * env_ad(n, 0.020, 0.16, 0.02) * 0.38
    tap = stone_tap(n, r, 150.0, 300.0, 0.50, 0.045, 0.028)
    # a few last grains at 0.58-0.86 s
    pdf_tail = np.zeros(n)
    i0, i1 = int(0.52 * SR), int(0.88 * SR)
    pdf_tail[i0:i1] = np.exp(-((np.arange(i0, i1) - int(0.68 * SR)) / (0.085 * SR)) ** 2)
    tail = grain_layer(n, r, 11, 1700, 6200, (3.0, 6.0), 1.2, pdf=pdf_tail) * 0.55
    return sat(fade_edges(tap + stream + hiss + g + low + tail), 1.25)


# ----------------------------------------------------------------------------------------------------------------
# Option C - Pedra Esfarelando (stone crack + rubble + sand spill)
# ----------------------------------------------------------------------------------------------------------------

def make_c_wear():
    r = np.random.default_rng(3101)
    n = int(SR * 0.34)
    t = np.arange(n) / SR
    tick = bp(r.standard_normal(n), 700, 2600) * np.exp(-t / 0.006) * 0.60
    tick += np.sin(2.0 * np.pi * 240.0 * t) * np.exp(-t / 0.018) * 0.35
    tick *= 1.0 - np.exp(-t / 0.0012)
    env = env_ad(n, 0.012, 0.075)
    sand = bp(r.standard_normal(n), 1600, 7500) * env * 0.50
    g = grain_layer(n, r, 110, 900, 6000, (3.0, 6.0), 1.6, pdf=env_ad(n, 0.010, 0.080)) * 0.60
    return sat(fade_edges(tick + sand + g), 1.25)


def make_c_crumble():
    r = np.random.default_rng(3102)
    n = int(SR * 0.95)
    t = np.arange(n) / SR
    crack = np.zeros(n)
    for t0, lo, hi, tau, g in [(0.0, 600, 2400, 0.007, 0.80), (0.011, 900, 3200, 0.005, 0.60),
                               (0.024, 500, 1800, 0.008, 0.55), (0.040, 1100, 3600, 0.004, 0.45)]:
        i0 = int(t0 * SR)
        seg = bp(r.standard_normal(n - i0), lo, hi) * np.exp(-np.arange(n - i0) / SR / tau) * g
        crack[i0:] += seg
    thud = (np.sin(2.0 * np.pi * 92.0 * t) * np.exp(-t / 0.055) + 0.5 * np.sin(2.0 * np.pi * 175.0 * t + 0.7) * np.exp(-t / 0.032))
    thud *= (1.0 - np.exp(-t / 0.002)) * 0.75
    env = env_ad(n, 0.022, 0.28, 0.04)
    spill = bp(r.standard_normal(n), 1600, 8500) * env * 0.50
    rubble = grain_layer(n, r, 240, 400, 2300, (5.0, 12.0), 1.5, pdf=env_ad(n, 0.018, 0.24, 0.03)) * 0.55
    fine = grain_layer(n, r, 480, 2200, 8200, (2.2, 5.0), 1.7, pdf=env_ad(n, 0.030, 0.30, 0.05)) * 0.60
    low = bp(r.standard_normal(n), 100, 300) * env_ad(n, 0.020, 0.17, 0.02) * 0.35
    pdf_tail = np.zeros(n)
    i0, i1 = int(0.50 * SR), int(0.90 * SR)
    pdf_tail[i0:i1] = np.exp(-((np.arange(i0, i1) - int(0.68 * SR)) / (0.09 * SR)) ** 2)
    tail = grain_layer(n, r, 12, 1200, 6000, (3.0, 7.0), 1.2, pdf=pdf_tail) * 0.55
    return sat(fade_edges(crack + thud + spill + rubble + fine + low + tail), 1.30)


def make_current_crumble():
    """Reference: what the game plays today on sand_crumbled: shatter.wav at pitch 1.3, -11 dB (resampled 1.3x)."""
    p = os.path.join(DUAT, "shatter.wav")
    sr, x = read_wav(p)
    # pitch 1.3 = play faster -> resample by 1.3
    n_out = int(len(x) / 1.3)
    xi = np.interp(np.arange(n_out) * 1.3, np.arange(len(x)), x)
    xi = xi * (10.0 ** (-11.0 / 20.0))
    return xi


# ----------------------------------------------------------------------------------------------------------------
# IO + analysis
# ----------------------------------------------------------------------------------------------------------------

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
    thresh = env[pk_i] * 0.5
    onset50 = float(np.where(env[:pk_i + 1] >= thresh)[0][0] / sr) if pk_i > 0 else 0.0
    onset25 = float(np.where(env[:pk_i + 1] >= env[pk_i] * 0.25)[0][0] / sr) if pk_i > 0 else 0.0
    return {
        "file": os.path.basename(path), "sr": sr, "dur": round(dur, 3), "peak": round(peak, 3),
        "rms": round(rms, 3), "crest_db": round(crest, 1), "centroid_hz": int(round(cen)),
        "pct_gt_3500": round(hi35, 2), "pct_gt_2500": round(hi25, 2), "pct_lt_250": round(lo250, 2),
        "first_audible_s": round(first, 3), "last_audible_s": round(last, 3),
        "time_to_25pct_env_ms": round(onset25 * 1000.0, 1), "time_to_50pct_env_ms": round(onset50 * 1000.0, 1),
    }


def draw_sheet(out_png, files):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from scipy.signal import spectrogram

    plt.rcParams.update({"font.family": "DejaVu Sans", "axes.edgecolor": "#8a7a66"})
    fig, axes = plt.subplots(3, 2, figsize=(15, 9.6), dpi=110, facecolor="#120e0a")
    titles = [
        ["A · Areia Seca — wear (0,30 s)", "A · Areia Seca — crumble (0,85 s)"],
        ["B · Ampulheta — wear (0,32 s)", "B · Ampulheta — crumble (0,90 s)"],
        ["C · Pedra Esfarelando — wear (0,34 s)", "C · Pedra Esfarelando — crumble (0,95 s)"],
    ]
    for r, row in enumerate(files):
        for c, fname in enumerate(row):
            ax = axes[r][c]
            ax.set_facecolor("#1b1611")
            sr, x = read_wav(os.path.join(OUT_DEFAULT, fname))
            t = np.arange(len(x)) / sr
            ax.plot(t, x, color="#e9b87f", linewidth=0.6)
            ax.set_xlim(0, t[-1])
            ax.set_ylim(-0.95, 0.95)
            ax.set_title(titles[r][c], color="#ffc24a", fontsize=11, loc="left")
            ax.tick_params(colors="#b7a78d", labelsize=8)
            for sp in ax.spines.values():
                sp.set_color("#3a2d1e")
            ax.grid(True, color="#3a2d1e", linewidth=0.4, alpha=0.6)
    fig.suptitle("Bloco de areia · formas de onda (A/B/C: wear e crumble)", color="#f0e6d2", fontsize=14, x=0.01, ha="left")
    fig.tight_layout(rect=(0, 0, 1, 0.96))
    fig.savefig(out_png, facecolor="#120e0a")
    plt.close(fig)

    # second sheet: spectrograms (log frequency 80 Hz - 12 kHz)
    fig, axes = plt.subplots(3, 2, figsize=(15, 9.6), dpi=110, facecolor="#120e0a")
    for r, row in enumerate(files):
        for c, fname in enumerate(row):
            ax = axes[r][c]
            ax.set_facecolor("#1b1611")
            sr, x = read_wav(os.path.join(OUT_DEFAULT, fname))
            f, tt, Sxx = spectrogram(x, fs=sr, nperseg=512, noverlap=384, nfft=1024)
            Sdb = 10.0 * np.log10(np.maximum(Sxx, 1e-12))
            keep = (f >= 80) & (f <= 12000)
            ax.pcolormesh(tt, f[keep], Sdb[keep], shading="auto", cmap="magma", vmin=-105, vmax=-35)
            ax.set_yscale("log")
            ax.set_ylim(80, 12000)
            ax.set_yticks([100, 300, 1000, 3000, 8000])
            ax.set_yticklabels(["100", "300", "1k", "3k", "8k"])
            ax.set_title(titles[r][c], color="#ffc24a", fontsize=11, loc="left")
            ax.tick_params(colors="#b7a78d", labelsize=8)
            for sp in ax.spines.values():
                sp.set_color("#3a2d1e")
    fig.suptitle("Espectrogramas (80 Hz – 12 kHz, mesma escala de cor)", color="#f0e6d2", fontsize=14, x=0.01, ha="left")
    fig.tight_layout(rect=(0, 0, 1, 0.96))
    fig.savefig(os.path.join(OUT_DEFAULT, "espectrogramas_freq.png"), facecolor="#120e0a")
    plt.close(fig)


def main():
    out_dir = sys.argv[1] if len(sys.argv) > 1 else OUT_DEFAULT
    os.makedirs(out_dir, exist_ok=True)
    builders = [
        ("a_wear.wav", "sand_a_wear.wav", "A", "Areia Seca", "wear", make_a_wear),
        ("a_crumble.wav", "sand_a_crumble.wav", "A", "Areia Seca", "crumble", make_a_crumble),
        ("b_wear.wav", "sand_b_wear.wav", "B", "Ampulheta", "wear", make_b_wear),
        ("b_crumble.wav", "sand_b_crumble.wav", "B", "Ampulheta", "crumble", make_b_crumble),
        ("c_wear.wav", "sand_c_wear.wav", "C", "Pedra Esfarelando", "wear", make_c_wear),
        ("c_crumble.wav", "sand_c_crumble.wav", "C", "Pedra Esfarelando", "crumble", make_c_crumble),
    ]
    metrics = []
    for fname, _duat, letter, name, part, fn in builders:
        x = fn()
        path = os.path.join(out_dir, fname)
        write_wav(path, x, peak=0.85)
        m = analyze(path)
        m.update({"letter": letter, "name": name, "part": part})
        metrics.append(m)
        print(f"{fname}: dur={m['dur']}s rms={m['rms']} crest={m['crest_db']}dB centroid={m['centroid_hz']}Hz "
              f">2.5k={m['pct_gt_2500']}% >3.5k={m['pct_gt_3500']}%")
    cur = make_current_crumble()
    cur_path = os.path.join(out_dir, "atual_crumble.wav")
    # keep the reference at its real game level (-11 dB peak ~0.28) for honest comparison, but normalize slightly
    write_wav(cur_path, cur, peak=float(np.max(np.abs(cur))))
    m = analyze(cur_path)
    m.update({"letter": "atual", "name": "Shatter atual (pitch 1.3, -11 dB)", "part": "crumble"})
    metrics.append(m)
    print(f"atual_crumble.wav: dur={m['dur']}s rms={m['rms']} peak={m['peak']} centroid={m['centroid_hz']}Hz")
    with open(os.path.join(out_dir, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump(metrics, fh, ensure_ascii=False, indent=2)
    draw_sheet(os.path.join(out_dir, "espectrogramas.png"),
               [["a_wear.wav", "a_crumble.wav"], ["b_wear.wav", "b_crumble.wav"], ["c_wear.wav", "c_crumble.wav"]])


if __name__ == "__main__":
    main()
