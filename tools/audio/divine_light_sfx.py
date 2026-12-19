"""Audition candidates for the cast sound of Ra's spell #3, Divine Light (the pyramid).

Fourth batch (creator, 2026-12-16): the third batch was too shrill / painful. These are warm, mid-register
"light" sounds (soft attacks, almost no content above ~3 kHz, no clicks, no piercing shimmer), all 0.8 s:
  A  "Luz morna"   warm glowing chord (G major, mid register) with a soft air swell  <-- CHOSEN by the creator
  B  "Bencao"      three soft rounded mallet notes rising (C5-E5-G5) over a gentle pad
  C  "Aura"        soft humming 'ooh' choir (D4-A4-D5) with slow swell and light breath
The chosen Option A is wired in the game as assets/audio/duat/divine_light.wav (copy of divine_a.wav), played by
game_3d._cast_drawing_spell() / demo_divine_light() with _sfx("divine_light", 1.0, -3.0, 0.08).
Synthesized from scratch (no samples), 44.1 kHz mono 16-bit WAV.
Also writes preview_<x>.wav (option layered with the chosen PERFECT grade sound, as heard in game) and
current_divine.wav (the sound used in game today: sun_full at pitch 1.1, for comparison).
Run: python tools/audio/divine_light_sfx.py [out_dir]
"""
import os
import sys
import wave

import numpy as np

SR = 44100
rng = np.random.default_rng(23)
ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
GRADE_PERFECT = os.path.join(ROOT, "assets", "audio", "duat", "grade_perfect.wav")
SUN_FULL = os.path.join(ROOT, "assets", "audio", "duat", "sun_full.wav")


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


def chime(freq, sec=0.8, tau=0.4, bright=1.0):
    """Small bronze / gold chime: inharmonic partials + bright metallic attack."""
    t = t_axis(sec)
    parts = [(1.0, 1.0), (2.76, 0.45 * bright), (5.40, 0.25 * bright), (8.93, 0.12 * bright)]
    x = np.zeros_like(t)
    for m, a in parts:
        ph = rng.uniform(0, 6.28)
        x += a * np.sin(2 * np.pi * freq * m * t + ph) * np.exp(-t / (tau / (1.0 + 0.35 * (m - 1.0))))
    x += highpass(noise(sec), 5200) * np.exp(-t / 0.006) * 0.3 * bright
    return x * np.minimum(1.0, t / 0.003)


def pluck(freq, sec=0.7, bright=0.4, decay=0.996):
    """Karplus-Strong harp string with a short body resonance."""
    n = int(SR / freq)
    buf = rng.uniform(-1, 1, n) * (0.6 + 0.4 * bright)
    buf = lowpass(buf, 2000 + 6000 * bright)
    buf -= buf.mean()
    out = np.zeros(int(SR * sec))
    idx = 0
    for i in range(len(out)):
        cur = buf[idx]
        nxt = buf[(idx + 1) % n]
        buf[idx] = decay * 0.5 * (cur + nxt)
        out[i] = cur
        idx = (idx + 1) % n
    body = np.sin(2 * np.pi * 180 * t_axis(sec)) * np.exp(-t_axis(sec) / 0.04) * 0.12
    return out + body


def bell(freq, sec=1.2, tau=0.5):
    t = t_axis(sec)
    partials = [(1.0, 1.0), (2.01, 0.5), (3.0, 0.25), (4.17, 0.18), (5.43, 0.08)]
    return sum(a * np.sin(2 * np.pi * freq * m * t) * np.exp(-t / (tau / (1 + 0.6 * m))) for m, a in partials)


def thud(sec=0.6, f_hi=130.0, f_lo=62.0, drop=14.0, tau=0.18):
    t = t_axis(sec)
    f = f_lo + (f_hi - f_lo) * np.exp(-t * drop)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau)
    body += 0.25 * np.sin(2 * np.pi * np.cumsum(f * 2.0) / SR) * np.exp(-t / (tau * 0.6))
    slap = lowpass(noise(sec), 1500) * np.exp(-t / 0.012) * 0.45
    return (body + slap) * np.minimum(1.0, t / 0.003)


def gliding_tone(f0, f1, sec, glide=0.35, attack=0.28, decay_from=0.55, decay=0.62, ph=0.0):
    """Additive tone that glides f0 -> f1 over `glide` seconds, swells in and rings out."""
    t = t_axis(sec)
    k = np.minimum(1.0, t / glide)
    k = k * k * (3.0 - 2.0 * k)
    f = f0 + (f1 - f0) * k
    phase = 2 * np.pi * np.cumsum(f) / SR + ph
    env = np.minimum(1.0, t / attack) * np.exp(-np.maximum(0.0, t - decay_from) / decay)
    return (np.sin(phase) + 0.22 * np.sin(2 * phase) + 0.08 * np.sin(3 * phase)) * env


def whoosh(sec=0.45, f_from=300.0, f_to=7500.0, tau=0.12):
    t = t_axis(sec)
    raw = noise(sec)
    out = np.zeros_like(t)
    acc = 0.0
    for i in range(len(t)):
        k = np.exp(-2 * np.pi * (f_from + (f_to - f_from) * (t[i] / sec) ** 2) / SR)
        acc = (1 - k) * raw[i] + k * acc
        out[i] = raw[i] - acc
    env = np.minimum(1.0, t / 0.03) * np.exp(-np.maximum(0.0, t - sec * 0.5) / tau)
    return out * env


def glint(freq, sec=0.14, tau=0.05, bright=1.0):
    """Tiny sparkle of light: a glassy high ping with a soft click (no pitch body)."""
    t = t_axis(sec)
    x = np.sin(2 * np.pi * freq * t) * np.exp(-t / tau)
    x += 0.4 * bright * np.sin(2 * np.pi * freq * 2.76 * t + 0.7) * np.exp(-t / (tau * 0.5))
    x += 0.15 * bright * np.sin(2 * np.pi * freq * 4.1 * t + 1.9) * np.exp(-t / (tau * 0.3))
    x += highpass(noise(sec), 7000) * np.exp(-t / 0.004) * 0.2
    return x * np.minimum(1.0, t / 0.002)


def glass(freq, sec=0.8, tau=0.22, bright=1.0):
    """High crystalline glass bell: inharmonic partials that shimmer and fade quickly."""
    t = t_axis(sec)
    parts = [(1.0, 1.0, 1.0), (2.01, 0.32, 0.7), (2.76, 0.38 * bright, 0.55), (5.40, 0.2 * bright, 0.4), (8.93, 0.09 * bright, 0.3)]
    x = np.zeros_like(t)
    for m, a, dk in parts:
        ph = rng.uniform(0, 6.28)
        x += a * np.sin(2 * np.pi * freq * m * t + ph) * np.exp(-t / (tau * dk))
    x += highpass(noise(sec), 6000) * np.exp(-t / 0.006) * 0.25
    return x * np.minimum(1.0, t / 0.003)


def smooth_close(x, sec, tail=0.07):
    """Fade the last `tail` seconds to exact zero so the note never clicks or cuts."""
    t = np.arange(len(x)) / SR
    x = x.copy()
    k = np.clip((sec - t) / tail, 0.0, 1.0)
    return x * (k * k * (3.0 - 2.0 * k))


def warm_tone(f, sec, attack=0.05, decay_from=0.2, tau=0.2, h2=0.14, h3=0.04, vib_hz=4.8, vib=0.003, ph=0.0):
    """Rounded warm tone: sine + tiny 2nd/3rd harmonics, gentle attack, slight vibrato, closed tail."""
    t = t_axis(sec)
    fm = 1.0 + vib * np.sin(2 * np.pi * vib_hz * t + ph)
    phase = 2 * np.pi * np.cumsum(f * fm) / SR + ph
    x = np.sin(phase) + h2 * np.sin(2 * phase + 0.4) + h3 * np.sin(3 * phase + 0.9)
    env = np.minimum(1.0, t / attack) * np.exp(-np.maximum(0.0, t - decay_from) / tau)
    return smooth_close(x * env, sec)


def soft_mallet(f, sec=0.62, attack=0.012, tau=0.22):
    """Soft rounded mallet note (no bright hammer noise): sine body, a touch of 2nd harmonic, quick fade."""
    t = t_axis(sec)
    x = np.sin(2 * np.pi * f * t) + 0.22 * np.sin(2 * np.pi * f * 2.0 * t + 0.3) + 0.07 * np.sin(2 * np.pi * f * 3.0 * t + 0.8)
    env = np.minimum(1.0, t / attack) * np.exp(-t / tau)
    return smooth_close(x * env, sec, 0.05)


def option_a():
    """Luz morna: warm glowing G major chord in the mid register with a soft air swell (0.8 s)."""
    sec = 0.8
    out = np.zeros(int(SR * sec))
    for i, (f, a) in enumerate(((392.0, 0.50), (493.88, 0.42), (587.33, 0.44), (783.99, 0.26))):
        place(out, warm_tone(f, sec, attack=0.06 + 0.012 * i, decay_from=0.2, tau=0.19, h2=0.14, h3=0.035, vib_hz=4.6, vib=0.0028, ph=i * 0.7), 0.0, a)
    t = t_axis(sec)
    air = lowpass(highpass(noise(sec), 250), 1900) * np.minimum(1.0, t / 0.09) * np.exp(-np.maximum(0.0, t - 0.14) / 0.2) * 0.10
    out += smooth_close(air, sec)
    return out


def option_b():
    """Bencao: three soft rounded notes rising (C5 - E5 - G5) over a gentle warm pad (0.8 s)."""
    sec = 0.8
    out = np.zeros(int(SR * sec))
    for i, (f, a) in enumerate(((392.0, 0.30), (587.33, 0.22))):
        place(out, warm_tone(f, sec, attack=0.08, decay_from=0.18, tau=0.2, h2=0.1, h3=0.02, vib_hz=4.2, vib=0.002, ph=0.5 + i), 0.0, a)
    for k, f in enumerate((523.25, 659.26, 783.99)):
        place(out, soft_mallet(f, 0.62, 0.014, 0.2), 0.02 + 0.095 * k, 0.5 - 0.04 * k)
    t = t_axis(sec)
    air = lowpass(highpass(noise(sec), 300), 1600) * np.minimum(1.0, t / 0.1) * np.exp(-np.maximum(0.0, t - 0.15) / 0.2) * 0.08
    out += smooth_close(air, sec)
    return out


def option_c():
    """Aura: soft humming 'ooh' choir (D4 - A4 - D5) with slow swell and light breath (0.8 s)."""
    sec = 0.8
    out = np.zeros(int(SR * sec))
    t = t_axis(sec)
    formants = [(520.0, 1.0, 190.0), (880.0, 0.55, 230.0), (1900.0, 0.18, 420.0)]
    for i, f in enumerate((293.66, 440.0, 587.33)):
        voice = np.zeros_like(t)
        for det in (-0.0025, 0.0025):
            fv = f * (1.0 + det)
            vib = 1.0 + 0.0035 * np.sin(2 * np.pi * 4.6 * t + i * 0.8 + det * 900.0)
            phase = 2 * np.pi * np.cumsum(fv * vib) / SR
            for h in range(1, 7):
                fh = f * h
                amp = 0.0
                for fc, g, bw in formants:
                    amp += g * np.exp(-0.5 * ((fh - fc) / bw) ** 2)
                amp += 0.1 / h
                voice += (amp / (1.0 + 0.2 * h)) * np.sin(h * phase + h * 0.3 + i)
        env = np.minimum(1.0, t / 0.1) * np.exp(-np.maximum(0.0, t - 0.2) / 0.19)
        out += voice * env * (0.34 - 0.05 * i)
    air = lowpass(highpass(noise(sec), 250), 1500) * np.minimum(1.0, t / 0.1) * np.exp(-np.maximum(0.0, t - 0.16) / 0.2) * 0.09
    out += air
    return smooth_close(out, sec)


def pitched(path, factor):
    x = read_wav(path)
    idx = np.arange(0.0, len(x) - 1.0, factor)
    return np.interp(idx, np.arange(len(x)), x)


def analyse(path):
    x = read_wav(path)
    sp = np.abs(np.fft.rfft(x * np.hanning(len(x))))
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    centroid = float((sp * f).sum() / max(1e-9, sp.sum()))
    high = float((sp[f >= 3500.0] ** 2).sum() / max(1e-9, (sp ** 2).sum()))
    return len(x) / SR, float(np.max(np.abs(x))), float(np.sqrt(np.mean(x * x))), centroid, high, float(x.mean())


def main(out):
    os.makedirs(out, exist_ok=True)
    options = {"a": option_a(), "b": option_b(), "c": option_c()}
    grade = read_wav(GRADE_PERFECT) if os.path.exists(GRADE_PERFECT) else None
    for key, x in options.items():
        write(os.path.join(out, f"divine_{key}.wav"), x, 0.85)
        if grade is not None:
            a = x / max(1e-9, float(np.max(np.abs(x)))) * 0.85
            mix = np.zeros(max(len(a), len(grade)))
            mix[:len(a)] += 0.5 * a
            mix[:len(grade)] += 0.5 * (grade / max(1e-9, float(np.max(np.abs(grade)))) * 0.85)
            write(os.path.join(out, f"preview_{key}.wav"), mix, 0.85)
    if os.path.exists(SUN_FULL):
        write(os.path.join(out, "current_divine.wav"), pitched(SUN_FULL, 1.1), 0.85)
    for key in ("current", "divine_a", "divine_b", "divine_c", "preview_a", "preview_b", "preview_c"):
        p = os.path.join(out, key + ".wav")
        if os.path.exists(p):
            d, pk, r, c, hf, dc = analyse(p)
            print(f"{key:10s} {d:4.2f}s peak={pk:.2f} rms={r:.3f} centroid={c:6.0f}Hz high>3.5k={100*hf:4.1f}% dc={dc:+.4f}")
    print("ok", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "docs", "art-previews", "divine-light-sfx"))
