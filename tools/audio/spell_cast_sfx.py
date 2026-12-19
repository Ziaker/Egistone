"""Audition candidates for the cast sounds of Ra's other three spells (creator, 2026-12-16):
  line_cut    Solar Slash (Corte Solar)   - currently cutin at pitch 1.4
  sun_beam    Sun Beam (Raio Solar)       - currently sun_full at pitch 0.85
  light_burst Light Burst (Explosao de Luz) - currently phase at pitch 1.2
Three options each (A, B, C), warm and mid-register (the creator rejected shrill/high sounds), short.
All synthesized from scratch (no samples), 44.1 kHz mono 16-bit WAV. Also writes the current in-game sounds
(pitched as played) for comparison: current_line_cut.wav, current_sun_beam.wav, current_light_burst.wav.
Run: python tools/audio/spell_cast_sfx.py [out_dir]
"""
import os
import sys
import wave

import numpy as np

SR = 44100
rng = np.random.default_rng(31)
ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
DUAT = os.path.join(ROOT, "assets", "audio", "duat")


def write(path, x, gain=0.85):
    x = np.asarray(x, np.float64)
    x = highpass(x - x.mean(), 35.0)
    peak = max(1e-9, float(np.max(np.abs(x))))
    x = x / peak * gain
    n = int(SR * 0.002)
    x[:n] *= np.linspace(0, 1, n)
    x[-n:] *= np.linspace(1, 0, n)
    data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def read_wav(path):
    with wave.open(path, "rb") as w:
        x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
        sr = w.getframerate()
    if sr != SR:
        raise RuntimeError("expected 44100 Hz: " + path)
    return x


def pitched(path, factor):
    x = read_wav(path)
    idx = np.arange(0.0, len(x) - 1.0, factor)
    return np.interp(idx, np.arange(len(x)), x)


def t_axis(sec):
    return np.arange(int(SR * sec)) / SR


def lowpass(x, cutoff):
    a = np.exp(-2 * np.pi * cutoff / SR)
    y = np.zeros_like(x)
    acc = 0.0
    for i in range(len(x)):
        acc = (1 - a) * x[i] + a * acc
        y[i] = acc
    return y


def highpass(x, cutoff):
    return x - lowpass(x, cutoff)


def noise(sec):
    return rng.uniform(-1, 1, int(SR * sec))


def place(dst, src, t0, gain=1.0):
    s = int(SR * t0)
    e = min(len(dst), s + len(src))
    if e > s:
        dst[s:e] += gain * src[:e - s]
    return dst


def smooth_close(x, sec, tail=0.07):
    t = np.arange(len(x)) / SR
    x = x.copy()
    k = np.clip((sec - t) / tail, 0.0, 1.0)
    return x * (k * k * (3.0 - 2.0 * k))


def warm_tone(f, sec, attack=0.05, decay_from=0.2, tau=0.2, h2=0.14, h3=0.035, vib_hz=4.4, vib=0.0025, ph=0.0):
    t = t_axis(sec)
    fm = 1.0 + vib * np.sin(2 * np.pi * vib_hz * t + ph) if vib > 0.0 else 1.0
    phase = 2 * np.pi * np.cumsum(f * fm) / SR + ph
    x = np.sin(phase) + h2 * np.sin(2 * phase + 0.4) + h3 * np.sin(3 * phase + 0.9)
    env = np.minimum(1.0, t / attack) * np.exp(-np.maximum(0.0, t - decay_from) / tau)
    return smooth_close(x * env, sec)


def glide_tone(f0, f1, sec, glide=0.25, attack=0.02, decay_from=0.05, tau=0.14, ph=0.0):
    t = t_axis(sec)
    k = np.minimum(1.0, t / glide)
    k = k * k * (3.0 - 2.0 * k)
    f = f0 + (f1 - f0) * k
    phase = 2 * np.pi * np.cumsum(f) / SR + ph
    env = np.minimum(1.0, t / attack) * np.exp(-np.maximum(0.0, t - decay_from) / tau)
    x = np.sin(phase) + 0.2 * np.sin(2 * phase) + 0.06 * np.sin(3 * phase)
    return smooth_close(x * env, sec)


def soft_mallet(f, sec=0.6, attack=0.012, tau=0.2):
    t = t_axis(sec)
    x = np.sin(2 * np.pi * f * t) + 0.22 * np.sin(2 * np.pi * f * 2.0 * t + 0.3) + 0.07 * np.sin(2 * np.pi * f * 3.0 * t + 0.8)
    env = np.minimum(1.0, t / attack) * np.exp(-t / tau)
    return smooth_close(x * env, sec, 0.05)


def thud(sec=0.6, f_hi=115.0, f_lo=56.0, drop=13.0, tau=0.18):
    t = t_axis(sec)
    f = f_lo + (f_hi - f_lo) * np.exp(-t * drop)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau)
    body += 0.25 * np.sin(2 * np.pi * np.cumsum(f * 2.0) / SR) * np.exp(-t / (tau * 0.6))
    slap = lowpass(noise(sec), 1200) * np.exp(-t / 0.012) * 0.35
    return smooth_close((body + slap) * np.minimum(1.0, t / 0.004), sec)


def sweep_noise(sec, f_from, f_to, peak_frac=0.3, tau=0.12):
    """Soft air sweep: band-passed noise whose cutoff glides f_from -> f_to over the clip."""
    t = t_axis(sec)
    raw = noise(sec)
    out = np.zeros_like(t)
    acc = 0.0
    for i in range(len(t)):
        k = np.exp(-2 * np.pi * (f_from + (f_to - f_from) * (t[i] / sec)) / SR)
        acc = (1 - k) * raw[i] + k * acc
        out[i] = raw[i] - acc
    pk = sec * peak_frac
    env = np.minimum(1.0, t / max(1e-3, pk)) * np.exp(-np.maximum(0.0, t - pk) / tau)
    return smooth_close(out * env, sec, 0.03)


# =====================================================================================================
# Corte Solar (line_cut): a short warm slash / blade of light
# =====================================================================================================

def line_cut_a():
    """Lamina de luz: soft falling air swipe + warm E4 mallet pulse + B4 chime (0.64 s)."""
    sec = 0.64
    out = np.zeros(int(SR * sec))
    place(out, sweep_noise(0.36, 2400.0, 520.0, 0.22, 0.09), 0.0, 0.5)
    place(out, soft_mallet(329.63, 0.52, 0.01, 0.16), 0.04, 0.6)
    place(out, soft_mallet(246.94, 0.5, 0.012, 0.16), 0.04, 0.34)
    place(out, soft_mallet(493.88, 0.55, 0.012, 0.17), 0.075, 0.4)
    return smooth_close(out, sec)


def line_cut_b():
    """Chicote solar: descending glide A5 -> G4 + soft air + low warm knock (0.62 s)."""
    sec = 0.62
    out = np.zeros(int(SR * sec))
    place(out, glide_tone(880.0, 392.0, 0.42, 0.2, 0.014, 0.04, 0.13, 0.0), 0.0, 0.5)
    place(out, sweep_noise(0.28, 1700.0, 380.0, 0.25, 0.08), 0.02, 0.34)
    place(out, soft_mallet(220.0, 0.5, 0.012, 0.15), 0.04, 0.45)
    place(out, soft_mallet(659.26, 0.45, 0.014, 0.12), 0.12, 0.2)
    return smooth_close(out, sec)


def line_cut_c():
    """Traco de ouro: quick falling warm figure E5-B4-G4 with soft brush air and low body (0.66 s)."""
    sec = 0.66
    out = np.zeros(int(SR * sec))
    place(out, sweep_noise(0.36, 1500.0, 420.0, 0.3, 0.1), 0.0, 0.42)
    for k, (f, a) in enumerate(((659.26, 0.4), (493.88, 0.44), (392.0, 0.42))):
        place(out, soft_mallet(f, 0.5, 0.014, 0.15), 0.03 + 0.075 * k, a)
    place(out, warm_tone(196.0, sec, attack=0.025, decay_from=0.08, tau=0.16, h2=0.1, h3=0.02, vib=0.0), 0.0, 0.26)
    return smooth_close(out, sec)


# =====================================================================================================
# Raio Solar (sun_beam): warm sun column / falling beam
# =====================================================================================================

def sun_beam_a():
    """Coluna de sol: soft deep weight + warm G chord (G3-D4-G4-B4-D5) + falling air (0.95 s)."""
    sec = 0.95
    out = np.zeros(int(SR * sec))
    place(out, thud(0.7, 110.0, 55.0, 12.0, 0.2), 0.0, 0.42)
    for i, (f, a) in enumerate(((196.0, 0.42), (293.66, 0.42), (392.0, 0.45), (493.88, 0.34), (587.33, 0.3))):
        place(out, warm_tone(f, sec, attack=0.08 + 0.01 * i, decay_from=0.18, tau=0.3, h2=0.14, h3=0.03, vib_hz=4.2, vib=0.002, ph=i * 0.7), 0.0, a)
    place(out, sweep_noise(0.6, 900.0, 320.0, 0.2, 0.22), 0.02, 0.28)
    return smooth_close(out, sec)


def sun_beam_b():
    """Disco solar: warm bell-like G4-D5-G5 mallet triple over a soft G3 pad and low air (0.92 s)."""
    sec = 0.92
    out = np.zeros(int(SR * sec))
    place(out, soft_mallet(392.0, 0.9, 0.014, 0.3), 0.0, 0.52)
    place(out, soft_mallet(587.33, 0.85, 0.014, 0.26), 0.02, 0.42)
    place(out, soft_mallet(783.99, 0.75, 0.016, 0.2), 0.04, 0.26)
    place(out, warm_tone(196.0, sec, attack=0.05, decay_from=0.15, tau=0.26, h2=0.16, h3=0.04, vib_hz=4.5, vib=0.0025), 0.0, 0.36)
    place(out, sweep_noise(0.5, 700.0, 280.0, 0.18, 0.18), 0.02, 0.2)
    return smooth_close(out, sec)


def sun_beam_c():
    """Queda de luz: C5 gliding down to C4 + C4/G4 pad + falling air (0.95 s)."""
    sec = 0.95
    out = np.zeros(int(SR * sec))
    place(out, glide_tone(523.25, 261.63, 0.7, 0.45, 0.03, 0.12, 0.28, 0.0), 0.0, 0.42)
    place(out, warm_tone(261.63, sec, attack=0.06, decay_from=0.2, tau=0.28, h2=0.14, h3=0.03, vib_hz=4.0, vib=0.002), 0.0, 0.34)
    place(out, warm_tone(392.0, sec, attack=0.08, decay_from=0.22, tau=0.26, h2=0.1, h3=0.02, vib_hz=4.0, vib=0.002, ph=1.0), 0.0, 0.28)
    place(out, sweep_noise(0.62, 1300.0, 300.0, 0.25, 0.2), 0.0, 0.32)
    return smooth_close(out, sec)


# =====================================================================================================
# Explosao de Luz (light_burst): warm seal / mark placed on the stones
# =====================================================================================================

def light_burst_a():
    """Selo: three soft rising notes G4-D5-G5 over a warm C4 pad and a breath of air (0.72 s)."""
    sec = 0.72
    out = np.zeros(int(SR * sec))
    for i, (f, a) in enumerate(((392.0, 0.45), (587.33, 0.42), (783.99, 0.28))):
        place(out, soft_mallet(f, 0.62, 0.014, 0.2), 0.03 * i, a)
    place(out, warm_tone(261.63, sec, attack=0.06, decay_from=0.15, tau=0.2, h2=0.1, h3=0.02, vib_hz=4.2, vib=0.002), 0.0, 0.28)
    place(out, sweep_noise(0.35, 900.0, 500.0, 0.25, 0.12), 0.02, 0.11)
    return smooth_close(out, sec)


def light_burst_b():
    """Marca dourada: warm two-note 'tum-tim' E4 -> B4 over a G3 body (0.70 s)."""
    sec = 0.7
    out = np.zeros(int(SR * sec))
    place(out, soft_mallet(329.63, 0.55, 0.014, 0.19), 0.0, 0.5)
    place(out, soft_mallet(493.88, 0.6, 0.014, 0.2), 0.11, 0.46)
    place(out, warm_tone(196.0, sec, attack=0.05, decay_from=0.14, tau=0.2, h2=0.12, h3=0.03, vib_hz=4.0, vib=0.002), 0.0, 0.3)
    place(out, sweep_noise(0.36, 1000.0, 420.0, 0.3, 0.13), 0.03, 0.11)
    return smooth_close(out, sec)


def light_burst_c():
    """Olho de Ra: warm soft chord G4-B4-D5-G5 swelling quickly plus a soft low G3 pulse (0.74 s)."""
    sec = 0.74
    out = np.zeros(int(SR * sec))
    for i, (f, a) in enumerate(((392.0, 0.4), (493.88, 0.38), (587.33, 0.36), (783.99, 0.2))):
        place(out, warm_tone(f, 0.62, attack=0.045 + 0.008 * i, decay_from=0.12, tau=0.2, h2=0.18, h3=0.05, vib_hz=4.6, vib=0.002, ph=i * 0.6), 0.0, a)
    place(out, soft_mallet(196.0, 0.5, 0.016, 0.17), 0.0, 0.28)
    place(out, sweep_noise(0.34, 1100.0, 380.0, 0.22, 0.12), 0.02, 0.11)
    return smooth_close(out, sec)


def analyse(path):
    x = read_wav(path)
    sp = np.abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    tot = max(1e-12, float(sp.sum()))
    centroid = float((sp * f).sum() / tot)
    high = float(sp[f >= 3500.0].sum() / tot)
    jump = float(np.max(np.abs(np.diff(x))))
    return len(x) / SR, float(np.max(np.abs(x))), float(np.sqrt(np.mean(x * x))), centroid, high, jump


def main(out):
    os.makedirs(out, exist_ok=True)
    sets = {
        "line_cut": {"a": line_cut_a, "b": line_cut_b, "c": line_cut_c},
        "sun_beam": {"a": sun_beam_a, "b": sun_beam_b, "c": sun_beam_c},
        "light_burst": {"a": light_burst_a, "b": light_burst_b, "c": light_burst_c},
    }
    for spell, opts in sets.items():
        for key, fn in opts.items():
            write(os.path.join(out, f"{spell}_{key}.wav"), fn(), 0.85)
    cur = {
        "current_line_cut": ("cutin", 1.4),
        "current_sun_beam": ("sun_full", 0.85),
        "current_light_burst": ("phase", 1.2),
    }
    for name, (base, pitch) in cur.items():
        p = os.path.join(DUAT, base + ".wav")
        if os.path.exists(p):
            write(os.path.join(out, name + ".wav"), pitched(p, pitch), 0.85)
    for name in sorted(os.listdir(out)):
        if name.endswith(".wav"):
            d, pk, r, c, hf, jump = analyse(os.path.join(out, name))
            print(f"{name:24s} {d:4.2f}s peak={pk:.2f} rms={r:.3f} pow-centroid={c:5.0f}Hz >3.5k={100*hf:4.1f}% jump={jump:.3f}")
    print("ok", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "docs", "art-previews", "spell-sfx-audition"))
