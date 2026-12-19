"""Audition candidates for Sun Beam (Raio Solar, spell 2 of Ra), creator brief 2026-12-16.
Current run (main): 9th fire batch - laser that audibly glides down and narrows to the end ("afina"),
modeled on the creator's laser.mp3 reference, plus combined previews built from the archived, already
chosen charge C and impact A WAVs (the charge/impact generators below are kept for reference).

Creator brief: the charge starts, rises and stays constant (kept from batch 2); the FIRE must be more like a LASER
RAY that NARROWS/thins out gradually toward the end; the IMPACT must sound like a LIGHT EXPLOSION, and both must
hit hard (more punch in fire and impact).
  charge : 0.00 s start -> rises to 0.7 s -> constant; from 0.7 s a seamless 1.0 s loop (integer-Hz tones/pulse).
           Audition clip 3.7 s = 0.7 s rise + 3 loops.
  fire   : hard ignition punch/crack + thick roaring beam that narrows to a single thin thread as it goes
           (upper harmonics and the detuned twin die first, noise bands close down, pitch slides down), ending in
           a tiny flash/tick. 0.9-1.0 s.
  impact : big light explosion - explosive kick/sub/crack + expanding bright bands with shimmer + golden chord bloom
           + sparkling glint rays + rumble tail. 0.9-1.0 s.
Mastering: DC/sub-26 Hz cleaned by FFT first, then tanh saturation (fire drive 4.0, impact drive 5.0) so the body
fills the scale (RMS ~0.2-0.35, crest ~3) without piercing highs (everything kept below ~3.4 kHz).
Three option sets: A "Raio de Ra", B "Sol em brasa", C "Lanca solar".
Combined preview per set: charge for 1.5 s (aim, fading), fire at 1.5 s, floor impact at 1.84 s.
Synthesized from scratch (no samples), 44.1 kHz mono 16-bit WAV.
Run: python tools/audio/sun_beam_sfx.py [out_dir]
"""
import os
import sys
import wave

import numpy as np

SR = 44100
rng = np.random.default_rng(41)
ROOT = os.path.join(os.path.dirname(__file__), "..", "..")
DUAT = os.path.join(ROOT, "assets", "audio", "duat")
RISE_SEC = 0.7
LOOP_SEC = 1.0
CHARGE_TOTAL = 3.7
PREVIEW_AIM = 1.5


def write(path, x, gain=0.85):
    x = np.asarray(x, np.float64)
    x = x - x.mean()   # DC only: no 35 Hz high-pass (it used to eat the sub-bass of the booms)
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


def norm(x, gain=0.85):
    peak = max(1e-9, float(np.max(np.abs(x))))
    return x / peak * gain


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


def fft_highpass(x, fc=26.0, order=2):
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    X *= 1.0 / (1.0 + (fc / np.maximum(f, 1e-3)) ** order)
    return np.fft.irfft(X, len(x))


def fatten(x, drive=5.0):
    """Master chain: clean DC/sub-26 Hz first, then hard soft-clip (tanh) so the body fills the scale."""
    x = np.asarray(x, np.float64)
    x = fft_highpass(x - x.mean(), 26.0, 2)
    x = x / max(1e-9, float(np.max(np.abs(x))))
    y = np.tanh(x * drive)
    y -= y.mean()
    y = fft_highpass(y, 26.0, 2)
    return y / max(1e-9, float(np.max(np.abs(y))))


def warm_tone(f, sec, attack=0.05, decay_from=0.2, tau=0.2, h2=0.14, h3=0.035, vib_hz=4.4, vib=0.0025, ph=0.0):
    t = t_axis(sec)
    fm = 1.0 + vib * np.sin(2 * np.pi * vib_hz * t + ph) if vib > 0.0 else 1.0
    phase = 2 * np.pi * np.cumsum(f * fm) / SR + ph
    x = np.sin(phase) + h2 * np.sin(2 * phase + 0.4) + h3 * np.sin(3 * phase + 0.9)
    env = np.minimum(1.0, t / attack) * np.exp(-np.maximum(0.0, t - decay_from) / tau)
    return smooth_close(x * env, sec)


def soft_mallet(f, sec=0.6, attack=0.012, tau=0.2):
    t = t_axis(sec)
    x = np.sin(2 * np.pi * f * t) + 0.22 * np.sin(2 * np.pi * f * 2.0 * t + 0.3) + 0.07 * np.sin(2 * np.pi * f * 3.0 * t + 0.8)
    env = np.minimum(1.0, t / attack) * np.exp(-t / tau)
    return smooth_close(x * env, sec, 0.05)


def sweep_noise(sec, f_from, f_to, peak_frac=0.3, tau=0.12):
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


def sub_drop(sec, f_hi, f_lo, drop, tau):
    t = t_axis(sec)
    f = f_lo + (f_hi - f_lo) * np.exp(-t * drop)
    ph = 2 * np.pi * np.cumsum(f) / SR
    body = np.sin(ph) + 0.25 * np.sin(2 * ph + 0.5)
    return smooth_close(body * np.exp(-t / tau) * np.minimum(1.0, t / 0.003), sec, 0.04)


def band_noise(sec, f_lo, f_hi, order=4):
    x = noise(sec)
    n = len(x)
    X = np.fft.rfft(x)
    f = np.fft.rfftfreq(n, 1.0 / SR)
    hp = 1.0 / (1.0 + (f_lo / np.maximum(f, 1e-3)) ** order)
    lp = 1.0 / (1.0 + (f / f_hi) ** order)
    return np.fft.irfft(X * hp * lp, n)


def crack(sec, f_lo, f_hi, tau):
    t = t_axis(sec)
    n = band_noise(sec, f_lo, f_hi)
    return smooth_close(n * np.exp(-t / tau) * np.minimum(1.0, t / 0.0015), sec, 0.03)


def roar_layer(sec, f_lo, f_hi, attack, tau):
    t = t_axis(sec)
    n = band_noise(sec, f_lo, f_hi)
    return smooth_close(n * np.minimum(1.0, t / attack) * np.exp(-t / tau), sec, 0.04)


def thinning_beam(f0, f1, sec, glide=0.75, attack=0.006, tau_thread=0.6, flutter_hz=0.0, ph=0.0):
    """Laser tone that starts THICK (upper harmonics + beating twin) and NARROWS to a single thin sine thread:
    the upper harmonics die first, the detuned twin fades away and the pitch slides down to f1."""
    t = t_axis(sec)
    k = np.clip(t / glide, 0.0, 1.0)
    k = k * k * (3.0 - 2.0 * k)
    f = f0 + (f1 - f0) * k
    phase = 2 * np.pi * np.cumsum(f) / SR + ph
    env_att = np.minimum(1.0, t / attack)
    x = np.sin(phase) * (0.35 + 0.65 * np.exp(-t / tau_thread))
    for h, a, th in ((2, 0.6, 0.16), (3, 0.34, 0.085), (4, 0.2, 0.05), (5, 0.11, 0.032)):
        x += a * np.sin(h * phase + 0.3 * h) * np.exp(-t / th)
    x += 0.36 * np.sin(2 * np.pi * np.cumsum(f * 1.006) / SR + 1.1) * np.exp(-t / 0.07)
    if flutter_hz > 0.0:
        x *= 1.0 - 0.22 * (0.5 + 0.5 * np.cos(2 * np.pi * flutter_hz * t)) * np.exp(-t / 0.18)
    return smooth_close(x * env_att, sec, 0.12)


# =====================================================================================================
# Charge: start -> increase -> constant (seamless 1.0 s loop body from 0.7 s) - approved structure
# =====================================================================================================

def steady_body(tones, flutter_hz, air_gain, duration=LOOP_SEC):
    t = t_axis(duration)
    x = np.zeros_like(t)
    for f, a in tones:
        f = float(round(f))
        ph = rng.uniform(0, 6.28)
        x += a * (np.sin(2 * np.pi * f * t + ph) + 0.18 * np.sin(2 * np.pi * 2 * f * t + ph * 0.7) + 0.05 * np.sin(2 * np.pi * 3 * f * t + 0.3))
    x *= 0.8 + 0.2 * np.sin(2 * np.pi * flutter_hz * t)
    air = np.zeros_like(t)
    for k in range(10):
        fa = float(round(420 + 137 * k))
        air += np.sin(2 * np.pi * fa * t + rng.uniform(0, 6.28)) * (0.55 + 0.45 * np.sin(2 * np.pi * ((k % 3) + 1) * t + k))
    x += air / 10.0 * air_gain * 3.0
    return x


def make_charge(tones, rise_tones, flutter_hz, air_gain):
    body = steady_body(tones, flutter_hz, air_gain, LOOP_SEC)
    n = int(SR * CHARGE_TOTAL)
    t = np.arange(n) / SR
    rep = np.tile(body, int(np.ceil(CHARGE_TOTAL / LOOP_SEC)) + 1)[:n]
    w = np.clip(t / RISE_SEC, 0.0, 1.0)
    w = w * w * (3.0 - 2.0 * w)
    out = rep * w
    env_r = np.clip(t / (RISE_SEC * 0.85), 0.0, 1.0) ** 1.4 * np.clip((RISE_SEC - t) / 0.25, 0.0, 1.0)
    kk = np.clip(t / (RISE_SEC * 0.85), 0.0, 1.0)
    kk = kk * kk * (3.0 - 2.0 * kk)
    for f0, f1, a in rise_tones:
        f = f0 * (1.0 + (f1 / f0 - 1.0) * kk)
        ph = 2 * np.pi * np.cumsum(f) / SR
        out += a * (np.sin(ph) + 0.16 * np.sin(2 * ph) + 0.05 * np.sin(3 * ph)) * env_r
    rise_air = sweep_noise(RISE_SEC, 260.0, 1300.0, 0.6, 0.09) * np.linspace(0.0, 1.0, int(SR * RISE_SEC))
    place(out, rise_air, 0.0, air_gain * 2.6)
    return smooth_close(out, CHARGE_TOTAL, 0.08)


def a_charge():
    return make_charge([(196.0, 0.42), (294.0, 0.36), (392.0, 0.30), (588.0, 0.12)],
                       [(147.0, 196.0, 0.34), (220.0, 294.0, 0.28)], 8, 0.10)


def b_charge():
    return make_charge([(147.0, 0.46), (220.0, 0.40), (294.0, 0.34), (440.0, 0.12)],
                       [(98.0, 147.0, 0.36), (147.0, 220.0, 0.30)], 7, 0.09)


def c_charge():
    return make_charge([(294.0, 0.40), (441.0, 0.30), (588.0, 0.20), (147.0, 0.34)],
                       [(196.0, 294.0, 0.34), (262.0, 392.0, 0.26)], 9, 0.11)


# =====================================================================================================
# Fires (9th batch): the creator rejected batch 8 because it neither tuned/slid ("afina") nor sounded
# like a laser: after a 30 ms blip it sat on a static low chord. Re-measured reference laser.mp3:
#   * immediate sharp noisy ignition (broadband 500-5000 Hz, 0-40 ms), power centroid ~1900 Hz at t=0;
#   * sustained gritty buzz whose bright resonant peak GLIDES DOWN the whole way (~900-1000 Hz at
#     0.06 s -> ~630 Hz at 0.3 s -> ~480-500 Hz at 0.45 s -> ~365 Hz at 0.7 s -> ~270-250 Hz at the
#     end) while the ceiling closes from ~3 kHz to ~450 Hz (r95: 3033 -> 1233 -> 667 -> 480 Hz) - the
#     "afina" and the narrowing to the end;
#   * loud plateau until ~0.55 s then gradual fade to silence ~1.1 s; grainy growl texture (fast AM,
#     detuned twins, noise sizzle) and audible wobble at the tail.
# Synthesis makes that glide unmistakable: the pitch f0 itself falls continuously (e.g. 800 -> 116 Hz)
# with the harmonic resonance tracking it (m*f0 from ~2340 -> 236 Hz); high harmonics and noise sizzle
# die progressively (the beam thins out to the end). Band-limited additive tone (all partials < 4.5 kHz,
# zero aliasing), dry, mild soft-clip only.
# =====================================================================================================

def smooth_curve(t, anchors, smooth=0.028):
    """Piecewise-linear curve through (time, value) anchors, then smoothed with a Hann kernel so corners
    disappear (used for pitch / resonance multiplier / cutoff / envelope contours)."""
    ts = np.array([a[0] for a in anchors], dtype=np.float64)
    vs = np.array([a[1] for a in anchors], dtype=np.float64)
    y = np.interp(t, ts, vs)
    n = max(3, int(smooth * SR) | 1)
    k = np.hanning(n + 2)[1:-1]
    k = k / k.sum()
    pad = n // 2
    return np.convolve(np.pad(y, (pad, pad), mode="edge"), k, mode="valid")


def glide_laser(sec, f_anchors, m_anchors, cutoff_anchors, env_anchors, growl_hz=46.0,
                vib_rate=6.8, vib_late=0.021, resonance=1.9, grit=1.0, sub_gain=0.12, drive=1.2, ph=0.0):
    """Laser discharge that audibly tunes DOWN and NARROWS to the end.
    - f0(t): gliding pitch (anchors, Hz) - fast onset zip then steady descent to the end;
    - harmonic stack (saw-like 1/n^0.95) shaped by a moving resonance at fc = m(t)*f0(t) + closing ceiling;
    - detuned twin voices + sub-octave growl (fade early), vibrato that grows toward the tail;
    - 46 Hz AM growl, noisy ignition burst + closing sizzle noise (fades as the beam thins)."""
    t = t_axis(sec)
    n = len(t)
    f0 = np.exp(smooth_curve(t, [(a, float(np.log(b))) for a, b in f_anchors]))
    vib_depth = 0.0075 + (vib_late - 0.0075) * np.clip((t - 0.35 * sec) / (0.45 * sec), 0.0, 1.0)
    wob = 1.0 + vib_depth * np.sin(2 * np.pi * vib_rate * t + ph) \
              + 0.010 * np.sin(2 * np.pi * 1.9 * t + 0.5 + ph) \
              + 0.004 * np.sin(2 * np.pi * 13.0 * t + 1.1 + ph)
    jit_y = rng.uniform(-1, 1, 64)
    jit = np.interp(t, np.linspace(0.0, sec, 64), jit_y)
    nj = max(3, int(0.02 * SR) | 1)
    kj = np.hanning(nj + 2)[1:-1]
    kj /= kj.sum()
    pj = nj // 2
    jit = np.convolve(np.pad(jit, (pj, pj), mode="edge"), kj, mode="valid")
    fm = f0 * (wob + 0.0035 * jit)
    phase = 2 * np.pi * np.cumsum(fm) / SR + ph
    fc = smooth_curve(t, m_anchors) * f0
    cut = np.exp(smooth_curve(t, [(a, float(np.log(b))) for a, b in cutoff_anchors]))
    n_max = int(np.floor(0.44 * SR / float(np.max(fm))))
    x = np.zeros(n)
    for h in range(1, n_max + 1):
        f_h = h * f0
        form = np.exp(-0.5 * ((f_h - fc) / (0.36 * fc)) ** 2)
        amp_h = (1.0 / (h ** 0.95)) * (0.42 + resonance * form)
        hc = 1.0 / (1.0 + (f_h / cut) ** 4)
        x += amp_h * hc * np.sin(h * phase + 0.23 * h + ph)
    peak = max(1e-9, float(np.max(np.abs(x))))
    for det, g, tau_t, eph in ((0.012, 0.52, 0.26, 0.4), (-0.009, 0.44, 0.22, 1.3)):
        ph2 = 2 * np.pi * np.cumsum(fm * (1.0 + det)) / SR + eph
        y = np.zeros(n)
        for h in range(1, min(n_max, 8) + 1):
            f_h = h * f0
            form = np.exp(-0.5 * ((f_h - fc) / (0.36 * fc)) ** 2)
            hc = 1.0 / (1.0 + (f_h / cut) ** 4)
            y += (1.0 / h ** 0.95) * (0.42 + resonance * form) * hc * np.sin(h * ph2 + 0.23 * h)
        x += peak * g * np.exp(-t / tau_t) * y
    if sub_gain > 0.0:
        ph_sub = 2 * np.pi * np.cumsum(fm * 0.5) / SR + 0.7
        sub = np.sin(ph_sub) + 0.5 * np.sin(2 * ph_sub + 0.3)
        x += peak * sub_gain * np.exp(-t / 0.22) * 0.5 * sub
    x = x / max(1e-9, float(np.max(np.abs(x))))
    x *= 1.0 - 0.29 * (0.5 + 0.5 * np.cos(2 * np.pi * growl_hz * t + 0.4)) \
             - 0.085 * (0.5 + 0.5 * np.cos(2 * np.pi * 2.02 * growl_hz * t + 1.0))
    ign_sec = min(0.12, sec)
    ti = t_axis(ign_sec)
    ign = band_noise(ign_sec, 500.0, 4600.0, order=2) * np.exp(-ti / 0.024) * np.minimum(1.0, ti / 0.0012)
    ign = smooth_close(ign, ign_sec, 0.02)
    ig = np.zeros(n)
    place(ig, ign, 0.0, 1.0)
    siz_sec = min(0.7, sec)
    ts = t_axis(siz_sec)
    siz = band_noise(siz_sec, 800.0, 3600.0, order=2) * np.exp(-ts / 0.075) \
        + 0.62 * band_noise(siz_sec, 320.0, 1300.0, order=2) * np.exp(-ts / 0.24)
    siz *= (0.62 + 0.38 * (0.5 + 0.5 * np.cos(2 * np.pi * growl_hz * ts + 0.4))) * np.minimum(1.0, ts / 0.002)
    siz = smooth_close(siz, siz_sec, 0.06)
    sz = np.zeros(n)
    place(sz, siz, 0.0, 1.0)
    ig = ig / max(1e-9, float(np.max(np.abs(ig))))
    sz = sz / max(1e-9, float(np.max(np.abs(sz))))
    cr_env = band_noise(sec, 14.0, 80.0, order=2)
    cr_env = cr_env / max(1e-9, float(np.max(np.abs(cr_env))))
    rasp = band_noise(sec, 260.0, 1500.0, order=2) * (0.55 + 0.45 * cr_env) * np.exp(-t / 0.42)
    rasp = rasp / max(1e-9, float(np.max(np.abs(rasp))))
    x = x + grit * (0.56 * ig + 0.40 * sz + 0.24 * rasp)
    env = np.maximum(0.0, smooth_curve(t, env_anchors, 0.012)) * np.minimum(1.0, t / 0.0015)
    y = smooth_close(x * env, sec, 0.04)
    return fatten(y, drive)


def a_fire():
    """Laser classico afinando (9a leva): trajetoria do laser.mp3 - ignicao ruidosa, pico ressonante
    ~900 -> ~250 Hz e f0 800 -> 116 Hz; 1,16 s."""
    sec = 1.16
    f_anchors = [(0.0, 800.0), (0.03, 520.0), (0.07, 372.0), (0.12, 296.0), (0.2, 244.0), (0.3, 226.0),
                 (0.42, 204.0), (0.55, 184.0), (0.7, 162.0), (0.85, 143.0), (1.0, 127.0), (1.1, 116.0)]
    m_anchors = [(0.0, 3.0), (0.12, 2.85), (0.3, 2.68), (0.55, 2.42), (0.85, 2.14), (1.1, 2.0)]
    cutoff_anchors = [(0.0, 4600.0), (0.02, 4200.0), (0.06, 3000.0), (0.12, 2100.0), (0.25, 1300.0),
                      (0.45, 900.0), (0.65, 700.0), (0.85, 540.0), (1.0, 440.0), (1.15, 400.0)]
    env_anchors = [(0.0, 0.0), (0.002, 1.0), (0.04, 0.94), (0.15, 0.9), (0.5, 0.85), (0.58, 0.68),
                   (0.7, 0.5), (0.8, 0.44), (0.9, 0.26), (1.0, 0.09), (1.08, 0.03), (1.14, 0.0)]
    return glide_laser(sec, f_anchors, m_anchors, cutoff_anchors, env_anchors, growl_hz=46.0, vib_rate=6.8,
                       vib_late=0.021, resonance=1.9, grit=1.0, sub_gain=0.10, drive=2.7, ph=0.0)


def b_fire():
    """Laser grave afinando (9a leva): mais perto do laser.mp3 - f0 640 -> 104 Hz, ressonancia
    1856 -> 208 Hz, cauda longa de 1,34 s."""
    sec = 1.34
    f_anchors = [(0.0, 640.0), (0.04, 430.0), (0.09, 306.0), (0.15, 248.0), (0.25, 210.0), (0.4, 182.0),
                 (0.55, 163.0), (0.72, 143.0), (0.9, 127.0), (1.05, 114.0), (1.2, 104.0)]
    m_anchors = [(0.0, 2.9), (0.15, 2.75), (0.4, 2.5), (0.7, 2.25), (1.0, 2.08), (1.2, 2.0)]
    cutoff_anchors = [(0.0, 4200.0), (0.03, 3400.0), (0.08, 2400.0), (0.15, 1700.0), (0.3, 1150.0),
                      (0.5, 820.0), (0.7, 640.0), (0.9, 500.0), (1.1, 420.0), (1.3, 380.0)]
    env_anchors = [(0.0, 0.0), (0.002, 1.0), (0.045, 0.94), (0.16, 0.9), (0.62, 0.86), (0.68, 0.7),
                   (0.8, 0.52), (0.92, 0.45), (0.98, 0.33), (1.05, 0.22), (1.12, 0.13), (1.18, 0.065),
                   (1.24, 0.025), (1.3, 0.0)]
    return glide_laser(sec, f_anchors, m_anchors, cutoff_anchors, env_anchors, growl_hz=43.0, vib_rate=6.2,
                       vib_late=0.024, resonance=2.05, grit=1.05, sub_gain=0.16, drive=4.4, ph=0.6)


def c_fire():
    """Laser medio afinado (9a leva): mais evidente e mais curto - f0 920 -> 118 Hz, ressonancia
    2760 -> 236 Hz, 1,08 s."""
    sec = 1.08
    f_anchors = [(0.0, 920.0), (0.025, 570.0), (0.06, 405.0), (0.11, 318.0), (0.18, 262.0), (0.28, 236.0),
                 (0.4, 211.0), (0.55, 187.0), (0.7, 163.0), (0.85, 141.0), (0.96, 126.0), (1.02, 118.0)]
    m_anchors = [(0.0, 3.0), (0.11, 2.8), (0.28, 2.6), (0.55, 2.35), (0.85, 2.12), (1.02, 2.0)]
    cutoff_anchors = [(0.0, 4600.0), (0.02, 4200.0), (0.06, 3000.0), (0.11, 2200.0), (0.22, 1400.0),
                      (0.4, 950.0), (0.6, 720.0), (0.8, 560.0), (0.96, 470.0), (1.06, 430.0)]
    env_anchors = [(0.0, 0.0), (0.002, 1.0), (0.035, 0.94), (0.14, 0.9), (0.46, 0.85), (0.53, 0.66),
                   (0.62, 0.47), (0.72, 0.36), (0.82, 0.25), (0.9, 0.14), (0.96, 0.06), (1.02, 0.02), (1.06, 0.0)]
    return glide_laser(sec, f_anchors, m_anchors, cutoff_anchors, env_anchors, growl_hz=48.0, vib_rate=7.2,
                       vib_late=0.02, resonance=1.85, grit=0.95, sub_gain=0.08, drive=2.7, ph=1.1)


# =====================================================================================================
# Impacts: light explosion - explosive core + expanding bright bands + golden bloom + glint rays + rumble
# =====================================================================================================

def a_impact():
    sec = 0.96
    out = np.zeros(int(SR * sec))
    place(out, sub_drop(0.86, 280.0, 46.0, 15.0, 0.2), 0.0, 1.0)
    place(out, sub_drop(0.4, 520.0, 110.0, 26.0, 0.08), 0.0, 0.72)
    place(out, crack(0.24, 500.0, 3200.0, 0.06), 0.0, 1.35)
    t = t_axis(sec)
    hi = roar_layer(0.9, 1200.0, 3200.0, 0.006, 0.17)
    hi *= 0.72 + 0.28 * np.sin(2 * np.pi * 32.0 * t[:len(hi)])
    place(out, hi, 0.0, 0.95)
    mid = roar_layer(0.9, 450.0, 1500.0, 0.01, 0.25)
    mid *= 0.8 + 0.2 * np.sin(2 * np.pi * 21.0 * t[:len(mid)])
    place(out, mid, 0.0, 1.15)
    place(out, roar_layer(0.92, 120.0, 480.0, 0.014, 0.3), 0.0, 0.95)
    for i, (f, a) in enumerate(((196.0, 0.42), (293.66, 0.42), (392.0, 0.42), (587.33, 0.3), (783.99, 0.2))):
        place(out, warm_tone(f, sec, attack=0.01 + 0.004 * i, decay_from=0.06, tau=0.31, h2=0.3, h3=0.1, vib_hz=4.6, vib=0.002, ph=i * 0.6), 0.0, a)
    for i, (f, t0) in enumerate(((1174.66, 0.05), (1568.0, 0.09), (1318.5, 0.14), (1760.0, 0.18), (1174.66, 0.24), (1568.0, 0.3))):
        place(out, soft_mallet(f, 0.35, 0.004, 0.07), t0, 0.2 - 0.02 * i)
    out += band_noise(sec, 40.0, 180.0) * np.exp(-t / 0.3) * np.minimum(1.0, t / 0.008) * 1.2
    return fatten(smooth_close(out, sec), 5.0)


def b_impact():
    sec = 1.02
    out = np.zeros(int(SR * sec))
    place(out, sub_drop(0.94, 250.0, 38.0, 13.0, 0.24), 0.0, 1.0)
    place(out, sub_drop(0.42, 440.0, 92.0, 24.0, 0.1), 0.0, 0.76)
    place(out, crack(0.26, 420.0, 2800.0, 0.065), 0.0, 1.3)
    t = t_axis(sec)
    hi = roar_layer(0.95, 1000.0, 3000.0, 0.007, 0.2)
    hi *= 0.72 + 0.28 * np.sin(2 * np.pi * 28.0 * t[:len(hi)])
    place(out, hi, 0.0, 0.9)
    mid = roar_layer(0.98, 350.0, 1300.0, 0.011, 0.29)
    mid *= 0.8 + 0.2 * np.sin(2 * np.pi * 19.0 * t[:len(mid)])
    place(out, mid, 0.0, 1.2)
    place(out, roar_layer(1.0, 90.0, 420.0, 0.015, 0.35), 0.0, 1.0)
    for i, (f, a) in enumerate(((98.0, 0.42), (146.83, 0.44), (220.0, 0.42), (293.66, 0.36), (440.0, 0.26))):
        place(out, warm_tone(f, sec, attack=0.01 + 0.004 * i, decay_from=0.06, tau=0.35, h2=0.32, h3=0.11, vib_hz=4.4, vib=0.002, ph=i * 0.6), 0.0, a)
    for i, (f, t0) in enumerate(((880.0, 0.06), (1174.66, 0.11), (1568.0, 0.17), (1318.5, 0.23), (1174.66, 0.3), (1568.0, 0.37))):
        place(out, soft_mallet(f, 0.4, 0.004, 0.08), t0, 0.19 - 0.018 * i)
    out += band_noise(sec, 36.0, 170.0) * np.exp(-t / 0.35) * np.minimum(1.0, t / 0.008) * 1.4
    return fatten(smooth_close(out, sec), 5.0)


def c_impact():
    sec = 0.94
    out = np.zeros(int(SR * sec))
    place(out, sub_drop(0.86, 300.0, 48.0, 17.0, 0.18), 0.0, 1.0)
    place(out, sub_drop(0.34, 560.0, 120.0, 30.0, 0.075), 0.0, 0.75)
    place(out, crack(0.2, 700.0, 3400.0, 0.045), 0.0, 1.35)
    t = t_axis(sec)
    hi = roar_layer(0.75, 1500.0, 3400.0, 0.005, 0.115)
    hi *= 0.7 + 0.3 * np.sin(2 * np.pi * 40.0 * t[:len(hi)])
    place(out, hi, 0.0, 0.85)
    place(out, roar_layer(0.88, 600.0, 1800.0, 0.009, 0.19), 0.0, 1.05)
    place(out, roar_layer(0.9, 200.0, 700.0, 0.012, 0.24), 0.0, 0.8)
    place(out, thinning_beam(392.0, 147.0, 0.82, 0.42, 0.006, 0.35, 8.0, 0.0), 0.0, 0.7)
    for i, (f, a) in enumerate(((110.0, 0.4), (220.0, 0.4), (330.0, 0.34), (440.0, 0.24))):
        place(out, warm_tone(f, sec, attack=0.01 + 0.004 * i, decay_from=0.055, tau=0.3, h2=0.32, h3=0.11, vib=0.0, ph=i * 0.7), 0.0, a)
    for i, (f, t0) in enumerate(((1568.0, 0.05), (1174.66, 0.1), (1760.0, 0.15), (1318.5, 0.2), (1568.0, 0.27), (1174.66, 0.34))):
        place(out, soft_mallet(f, 0.35, 0.004, 0.07), t0, 0.19 - 0.02 * i)
    out += band_noise(sec, 40.0, 180.0) * np.exp(-t / 0.25) * np.minimum(1.0, t / 0.008) * 1.1
    return fatten(smooth_close(out, sec), 5.0)


def combined(charge, fire, impact):
    """In-game preview: charge for 1.5 s (aim), fading out at the shot; fire at 1.5 s; impact at 1.84 s."""
    total = 2.95
    out = np.zeros(int(SR * total))
    n = int(SR * PREVIEW_AIM)
    c = norm(charge[:n])
    tt = np.arange(len(c)) / SR
    c *= np.clip((PREVIEW_AIM + 0.08 - tt) / 0.16, 0.0, 1.0)
    place(out, c, 0.0, 0.30)
    place(out, norm(fire), PREVIEW_AIM, 1.0)
    place(out, norm(impact), PREVIEW_AIM + 0.34, 1.0)
    return out


def analyse(path):
    x = read_wav(path)
    sp = np.abs(np.fft.rfft(x * np.hanning(len(x)))) ** 2
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    tot = max(1e-12, float(sp.sum()))
    centroid = float((sp * f).sum() / tot)
    high = float(sp[f >= 3500.0].sum() / tot)
    rms = float(np.sqrt(np.mean(x * x)))
    crest = float(np.max(np.abs(x))) / max(1e-9, rms)
    return len(x) / SR, float(np.max(np.abs(x))), rms, crest, centroid, high


def main(out):
    os.makedirs(out, exist_ok=True)
    fires = {"a": a_fire(), "b": b_fire(), "c": c_fire()}
    for key, fi in fires.items():
        write(os.path.join(out, f"sun_fire_{key}.wav"), fi, 0.85)
    # previews use the creator-chosen charge C and impact A (archived files in the same folder)
    charge_path = os.path.join(out, "sun_charge_c.wav")
    impact_path = os.path.join(out, "sun_impact_a.wav")
    if os.path.exists(charge_path) and os.path.exists(impact_path):
        ch = read_wav(charge_path)
        im = read_wav(impact_path)
        for key, fi in fires.items():
            write(os.path.join(out, f"sun_preview_{key}.wav"), combined(ch, fi, im), 0.85)
    else:
        print("WARNING: sun_charge_c.wav / sun_impact_a.wav missing; previews not rewritten")
    for key in ("a", "b", "c"):
        for nm in (f"sun_fire_{key}.wav", f"sun_preview_{key}.wav"):
            p = os.path.join(out, nm)
            if os.path.exists(p):
                d, pk, r, crest, c, hf = analyse(p)
                print(f"{nm:22s} {d:4.2f}s peak={pk:.2f} rms={r:.3f} crest={crest:4.1f} pow-centroid={c:5.0f}Hz >3.5k={100*hf:4.1f}%")
    print("ok", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "docs", "art-previews", "sun-beam-sfx"))
