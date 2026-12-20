"""Three audition options for the negative seal block SFX (Egistone, 2026-12-20).

Creator: "Sim, 3 opções" for the seal block sounds (tap, break, wave). The block has three sound moments:
  tap    - one of the 6 taps that crack it (short, 0.20-0.30 s)
  break  - the 6th tap: the 3 stone pieces and the clay bulla break (0.8-0.95 s)
  wave   - the seal wave drops its blocks with the banner (1.05-1.25 s)

  A  "Barro Seco"      dry earthy clay: dull thud + soft dirt tick on a tap, dry crack + crumbling clay on the break,
                       soft descending drop thud on the wave.
  B  "Sino de Argila"  hollow fired ceramic: ringing partials ("tink") on a tap, shard clinks on the break, a low
                       hollow clay gong with falling shards on the wave.
  C  "Pedra e Lacre"   stone knock + crisp crackle on a tap, two heavy stone cracks + rubble on the break, low
                       rumble into a stone impact + rubble on the wave.

Synthesized from scratch (no samples), 44.1 kHz mono 16-bit WAV, peak 0.85. Writes:
  docs/art-previews/bloco-selo-som-3-opcoes-2026-12-20/audio/{a,b,c}_{tap,break,wave}.wav,
  metrics.json, espectrogramas.png (waveforms), espectrogramas_freq.png (spectrograms)
Run: python tools/audio/seal_sfx.py
"""
import json
import os
import wave

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DEFAULT = os.path.join(ROOT, "docs", "art-previews", "bloco-selo-som-3-opcoes-2026-12-20", "audio")

OPTIONS = [
    ("a", "Barro Seco", "Barro seco: baque surdo + estalo de terra no toque, rachadura seca + esfarelamento na quebra, queda surda na onda."),
    ("b", "Sino de Argila", "Cer\u00e2mica oca: tinido de argila queimada no toque, estilha\u00e7os tilintando na quebra, gongo grave de barro + cacos na onda."),
    ("c", "Pedra e Lacre", "Pedra e lacre: batida de pedra + estalo n\u00edtido no toque, duas rachaduras pesadas + entulho na quebra, ronco grave + impacto de pedra na onda."),
]


def normalize(x, peak=1.0):
    m = float(np.max(np.abs(x)))
    return x * (peak / m) if m > 1e-12 else x


def bp(x, lo, hi, order=2):
    hi = min(SR * 0.45, hi)
    return signal.sosfilt(signal.butter(order, [max(20.0, lo), hi], btype="bandpass", fs=SR, output="sos"), x)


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


def fade_edges(x, fin=0.0015, fout=0.03):
    x = x.copy()
    ni = min(len(x), max(1, int(fin * SR)))
    no = min(len(x), max(1, int(fout * SR)))
    x[:ni] *= 0.5 - 0.5 * np.cos(np.linspace(0.0, np.pi, ni))
    x[-no:] *= 0.5 + 0.5 * np.cos(np.linspace(0.0, np.pi, no))
    return x


def n_of(sec):
    return int(round(SR * sec))


def add_at(dst, src, at_s, gain=1.0):
    i0 = int(round(at_s * SR))
    if i0 >= len(dst):
        return
    n = min(len(src), len(dst) - i0)
    dst[i0:i0 + n] += src[:n] * gain


def thud(sec, f0, f1, tau, amp=1.0, attack=0.002):
    """Pitch-dropping low thump (sine sweep f0 -> f1 with exponential decay)."""
    t = np.arange(n_of(sec)) / SR
    f = f1 + (f0 - f1) * np.exp(-t / max(0.01, tau * 0.8))
    ph = 2.0 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * amp * env_ad(len(t), attack, tau)


def noise_burst(rng, sec, lo, hi, tau, attack=0.001, hold=0.0, amp=1.0):
    n = n_of(sec)
    x = rng.standard_normal(n)
    x = bp(x, lo, hi)
    return normalize(x, 1.0) * amp * env_ad(n, attack, tau, hold)


def partials(rng, sec, freqs, decays, amps, attack=0.001):
    n = n_of(sec)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for f, d, a in zip(freqs, decays, amps):
        ph = rng.uniform(0.0, 2.0 * np.pi)
        det = f * (1.0 + rng.uniform(-0.012, 0.012))
        out += a * np.sin(2.0 * np.pi * det * t + ph) * env_ad(n, attack, d)
    return out


def grains(rng, total_s, count, t0, t1, lo, hi, decay_ms=(4.0, 12.0), amp_pow=1.6, boost_tail=0.0):
    """Scatter `count` short filtered ticks between t0 and t1 (rubble / crumbs)."""
    n = n_of(total_s)
    out = np.zeros(n)
    for i in range(count):
        u = rng.uniform(0.0, 1.0) ** (1.0 + boost_tail)
        at = t0 + (t1 - t0) * u
        g = rng.uniform(lo, hi)
        tau = rng.uniform(decay_ms[0], decay_ms[1]) / 1000.0
        ln = min(n_of(tau * 6.0), n_of(0.09))
        e = env_ad(ln, rng.uniform(0.0004, 0.0012), tau)
        x = rng.standard_normal(ln)
        lo_b = max(120.0, g * 0.55)
        hi_b = min(SR * 0.45, g * 1.8)
        x = bp(x, lo_b, hi_b, order=2)
        a = (1.0 - u) ** amp_pow * rng.uniform(0.55, 1.0)
        add_at(out, normalize(x, 1.0) * e * a, at, 1.0)
    return out


def write_wav(path, x, peak=0.85):
    x = np.asarray(x, dtype=np.float64)
    x = normalize(x, peak)
    data = np.clip(np.round(x * 32767.0), -32768, 32767).astype(np.int16)
    os.makedirs(os.path.dirname(path), exist_ok=True)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def read_wav(path):
    with wave.open(path, "rb") as w:
        raw = w.readframes(w.getnframes())
        sr = w.getframerate()
    x = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
    return sr, x


# ----------------------------------------------------------------------------------------------------------------
# A - Barro Seco (dry earthy clay)
# ----------------------------------------------------------------------------------------------------------------

def make_a_tap(rng):
    n = n_of(0.22)
    x = np.zeros(n)
    add_at(x, thud(0.18, 105.0, 58.0, 0.045, 0.85), 0.0)
    add_at(x, noise_burst(rng, 0.14, 280.0, 1500.0, 0.028, attack=0.0015, amp=0.55), 0.0)
    add_at(x, noise_burst(rng, 0.05, 2200.0, 5200.0, 0.006, attack=0.0005, amp=0.30), 0.001)
    add_at(x, grains(rng, 0.10, 4, 0.01, 0.05, 800.0, 2600.0, decay_ms=(4.0, 9.0)), 0.03, 0.35)
    return fade_edges(sat(x, 1.15))


def make_a_break(rng):
    n = n_of(0.80)
    x = np.zeros(n)
    add_at(x, thud(0.3, 90.0, 50.0, 0.10, 0.9), 0.01)
    add_at(x, noise_burst(rng, 0.25, 450.0, 3800.0, 0.028, attack=0.0006, amp=0.9), 0.0)
    add_at(x, noise_burst(rng, 0.18, 300.0, 2500.0, 0.035, attack=0.0008, amp=0.7), 0.075)
    add_at(x, grains(rng, 0.62, 18, 0.06, 0.58, 500.0, 2600.0, decay_ms=(5.0, 14.0), boost_tail=0.3), 0.0, 0.85)
    add_at(x, noise_burst(rng, 0.5, 1200.0, 4500.0, 0.16, attack=0.02, amp=0.16), 0.06)
    return fade_edges(sat(x, 1.2))


def make_a_wave(rng):
    n = n_of(1.05)
    x = np.zeros(n)
    t = np.arange(n) / SR
    # descending soft whoosh into the drop
    w = rng.standard_normal(n)
    w = bp(w, 180.0, 1300.0)
    sweep = np.exp(-((t - 0.30) / 0.16) ** 2)
    x += normalize(w, 1.0) * sweep * 0.35
    add_at(x, thud(0.4, 78.0, 46.0, 0.12, 1.0), 0.34)
    add_at(x, noise_burst(rng, 0.20, 400.0, 3000.0, 0.03, attack=0.0008, amp=0.7), 0.34)
    add_at(x, grains(rng, 0.55, 16, 0.40, 0.95, 450.0, 2400.0, decay_ms=(5.0, 14.0), boost_tail=0.4), 0.0, 0.7)
    return fade_edges(sat(x, 1.2))


# ----------------------------------------------------------------------------------------------------------------
# B - Sino de Argila (hollow fired ceramic)
# ----------------------------------------------------------------------------------------------------------------

def make_b_tap(rng):
    n = n_of(0.30)
    x = np.zeros(n)
    add_at(x, noise_burst(rng, 0.03, 2500.0, 7000.0, 0.004, attack=0.0004, amp=0.5), 0.0)
    add_at(x, partials(rng, 0.28, [610.0, 1290.0, 2070.0, 3050.0], [0.065, 0.05, 0.032, 0.02], [0.85, 0.55, 0.35, 0.18]), 0.0)
    add_at(x, thud(0.16, 180.0, 130.0, 0.04, 0.35), 0.0)
    return fade_edges(sat(x, 1.1))


def make_b_break(rng):
    n = n_of(0.90)
    x = np.zeros(n)
    add_at(x, noise_burst(rng, 0.22, 700.0, 6000.0, 0.022, attack=0.0005, amp=0.85), 0.0)
    add_at(x, thud(0.3, 150.0, 85.0, 0.09, 0.55), 0.005)
    # shard clinks: damped ceramic partials flying out
    for i in range(8):
        at = 0.015 + i * 0.032 + rng.uniform(0.0, 0.02)
        base = rng.uniform(760.0, 2400.0)
        k = 1.0 - i / 9.0
        seg = partials(rng, 0.22, [base, base * 1.62, base * 2.35], [0.05, 0.035, 0.022],
                       [0.7 * k, 0.45 * k, 0.28 * k])
        add_at(x, seg, at, rng.uniform(0.5, 0.9))
    add_at(x, grains(rng, 0.6, 14, 0.08, 0.62, 1100.0, 4800.0, decay_ms=(2.5, 7.0), boost_tail=0.2), 0.0, 0.55)
    return fade_edges(sat(x, 1.15))


def make_b_wave(rng):
    n = n_of(1.20)
    x = np.zeros(n)
    t = np.arange(n) / SR
    # low hollow clay gong: beating partials swelling in, decaying slowly
    gong = partials(rng, 1.2, [112.0, 168.0, 236.0, 318.0, 472.0], [0.42, 0.34, 0.28, 0.2, 0.12],
                    [1.0, 0.7, 0.5, 0.35, 0.2], attack=0.03)
    x += gong * 0.9
    w = rng.standard_normal(n)
    w = bp(w, 200.0, 900.0)
    x += normalize(w, 1.0) * np.exp(-((t - 0.12) / 0.09) ** 2) * 0.3
    for i in range(6):
        at = 0.38 + i * 0.09 + rng.uniform(0.0, 0.04)
        base = rng.uniform(900.0, 2300.0)
        amp = 0.45 * (1.0 - i / 8.0)
        add_at(x, partials(rng, 0.18, [base, base * 1.58], [0.04, 0.026], [amp, amp * 0.6]), at)
    add_at(x, grains(rng, 0.5, 12, 0.40, 1.0, 1200.0, 4600.0, decay_ms=(2.5, 6.0)), 0.0, 0.4)
    return fade_edges(sat(x, 1.1))


# ----------------------------------------------------------------------------------------------------------------
# C - Pedra e Lacre (stone knock + crisp crackle)
# ----------------------------------------------------------------------------------------------------------------

def make_c_tap(rng):
    n = n_of(0.20)
    x = np.zeros(n)
    add_at(x, thud(0.16, 165.0, 110.0, 0.032, 0.85), 0.0)
    add_at(x, noise_burst(rng, 0.07, 1500.0, 3800.0, 0.010, attack=0.0004, amp=0.62), 0.0)
    for i in range(3):
        add_at(x, noise_burst(rng, 0.02, 3600.0, 9000.0, 0.0025, attack=0.0002, amp=0.42), 0.004 + i * 0.007)
    return fade_edges(sat(x, 1.2))


def make_c_break(rng):
    n = n_of(0.95)
    x = np.zeros(n)
    add_at(x, thud(0.35, 70.0, 42.0, 0.12, 0.95), 0.0)
    add_at(x, noise_burst(rng, 0.28, 320.0, 5200.0, 0.030, attack=0.0004, amp=0.95), 0.0)
    add_at(x, noise_burst(rng, 0.22, 260.0, 4200.0, 0.038, attack=0.0006, amp=0.8), 0.088)
    add_at(x, noise_burst(rng, 0.10, 900.0, 7000.0, 0.012, attack=0.0003, amp=0.5), 0.16)
    add_at(x, grains(rng, 0.72, 22, 0.07, 0.68, 280.0, 1900.0, decay_ms=(5.0, 16.0), boost_tail=0.25), 0.0, 0.9)
    add_at(x, noise_burst(rng, 0.45, 1500.0, 6000.0, 0.14, attack=0.015, amp=0.14), 0.05)
    return fade_edges(sat(x, 1.25))


def make_c_wave(rng):
    n = n_of(1.25)
    x = np.zeros(n)
    t = np.arange(n) / SR
    # descending rumble: low-passed noise swelling into the impact at 0.42 s
    w = lp(rng.standard_normal(n), 180.0, order=2)
    w2 = bp(rng.standard_normal(n), 45.0, 160.0, order=2)
    swell = np.exp(-((t - 0.30) / 0.17) ** 2)
    x += normalize(w2, 1.0) * swell * 0.55 + normalize(w, 1.0) * swell * 0.25
    add_at(x, thud(0.5, 62.0, 40.0, 0.14, 1.0), 0.40)
    add_at(x, noise_burst(rng, 0.30, 260.0, 4800.0, 0.032, attack=0.0005, amp=0.9), 0.40)
    add_at(x, noise_burst(rng, 0.2, 300.0, 3500.0, 0.04, attack=0.0006, amp=0.6), 0.47)
    add_at(x, grains(rng, 0.62, 20, 0.46, 1.08, 280.0, 2000.0, decay_ms=(5.0, 16.0), boost_tail=0.35), 0.0, 0.8)
    return fade_edges(sat(x, 1.25))


BUILDERS = {
    ("a", "tap"): make_a_tap, ("a", "break"): make_a_break, ("a", "wave"): make_a_wave,
    ("b", "tap"): make_b_tap, ("b", "break"): make_b_break, ("b", "wave"): make_b_wave,
    ("c", "tap"): make_c_tap, ("c", "break"): make_c_break, ("c", "wave"): make_c_wave,
}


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
        "file": os.path.basename(path), "sr": sr, "dur": round(dur, 3), "peak": round(peak, 3),
        "rms": round(rms, 3), "crest_db": round(crest, 1), "centroid_hz": int(round(cen)),
        "pct_gt_3500": round(hi35, 2), "pct_gt_2500": round(hi25, 2), "pct_lt_250": round(lo250, 2),
        "first_audible_s": round(first, 3), "last_audible_s": round(last, 3),
    }


def draw_sheets(out_wave, out_freq, files):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    plt.rcParams.update({"font.family": "DejaVu Sans", "axes.edgecolor": "#8a7a66"})
    cols = ["tap", "break", "wave"]
    fig, axes = plt.subplots(3, 3, figsize=(16, 9.6), dpi=110, facecolor="#120e0a")
    for r, (key, name, _desc) in enumerate(OPTIONS):
        for c, part in enumerate(cols):
            ax = axes[r][c]
            ax.set_facecolor("#1b1611")
            sr, x = read_wav(os.path.join(OUT_DEFAULT, "%s_%s.wav" % (key, part)))
            t = np.arange(len(x)) / sr
            ax.plot(t, x, color="#e9b87f" if key != "b" else "#e2c08a", linewidth=0.6)
            ax.set_xlim(0, t[-1])
            ax.set_ylim(-0.95, 0.95)
            ax.set_title("%s · %s — %s (%.2f s)" % (key.upper(), name, part, t[-1]), color="#ffc24a", fontsize=11, loc="left")
            ax.tick_params(colors="#b7a78d", labelsize=8)
            for sp in ax.spines.values():
                sp.set_color("#3a2d1e")
            ax.grid(True, color="#3a2d1e", linewidth=0.4, alpha=0.6)
    fig.suptitle("Bloco de selo · formas de onda (A/B/C: tap, break, wave)", color="#f0e6d2", fontsize=14, x=0.01, ha="left")
    fig.tight_layout(rect=(0, 0, 1, 0.96))
    fig.savefig(out_wave, facecolor="#120e0a")
    plt.close(fig)

    fig, axes = plt.subplots(3, 3, figsize=(16, 9.6), dpi=110, facecolor="#120e0a")
    for r, (key, name, _desc) in enumerate(OPTIONS):
        for c, part in enumerate(cols):
            ax = axes[r][c]
            ax.set_facecolor("#1b1611")
            sr, x = read_wav(os.path.join(OUT_DEFAULT, "%s_%s.wav" % (key, part)))
            f, tt, sxx = signal.spectrogram(x, fs=sr, nperseg=1024, noverlap=768, nfft=4096)
            keep = (f >= 60.0) & (f <= 12000.0)
            ax.pcolormesh(tt, f[keep], 10.0 * np.log10(sxx[keep] + 1e-12), shading="auto", cmap="magma", vmin=-115, vmax=-45)
            ax.set_yscale("log")
            ax.set_ylim(60.0, 12000.0)
            ax.set_title("%s · %s — %s" % (key.upper(), name, part), color="#ffc24a", fontsize=11, loc="left")
            ax.tick_params(colors="#b7a78d", labelsize=8)
            for sp in ax.spines.values():
                sp.set_color("#3a2d1e")
    fig.suptitle("Bloco de selo · espectrogramas (60 Hz – 12 kHz, log)", color="#f0e6d2", fontsize=14, x=0.01, ha="left")
    fig.tight_layout(rect=(0, 0, 1, 0.96))
    fig.savefig(out_freq, facecolor="#120e0a")
    plt.close(fig)


def main():
    os.makedirs(OUT_DEFAULT, exist_ok=True)
    rng = np.random.default_rng(20261220)
    metrics = []
    for key, name, _desc in OPTIONS:
        for part in ("tap", "break", "wave"):
            x = BUILDERS[(key, part)](rng)
            path = os.path.join(OUT_DEFAULT, "%s_%s.wav" % (key, part))
            write_wav(path, x, 0.85)
            m = analyze(path)
            m["option"] = key.upper()
            m["name"] = name
            m["part"] = part
            metrics.append(m)
            print("%s_%s.wav  %.3f s  centroid %d Hz  rms %.3f" % (key, part, m["dur"], m["centroid_hz"], m["rms"]))
    with open(os.path.join(OUT_DEFAULT, "metrics.json"), "w", encoding="utf-8") as fh:
        json.dump(metrics, fh, indent=1)
    draw_sheets(os.path.join(OUT_DEFAULT, "espectrogramas.png"), os.path.join(OUT_DEFAULT, "espectrogramas_freq.png"), metrics)
    print("done", OUT_DEFAULT)


if __name__ == "__main__":
    main()
