"""Audition candidates for the drawing-grade SFX (creator, 2026-12-16).

Three option sets (A / B / C) for each of the four grades of the drawing spells:
  miss    -> "better drawings, more points!"
  nice    -> NICE   (+100)
  good    -> GOOD   (+500)
  perfect -> PERFECT (+1000)

Every sound is synthesized from scratch (no samples), 44.1 kHz mono 16-bit WAV, like tools/audio/duat_sfx.py.
Set A: harp & wood (same family as the match notes). Set B: bronze / sistrum chimes. Set C: darbuka & air.
Run: python tools/audio/drawing_grade_sfx.py [out_dir]
"""
import os
import sys
import wave

import numpy as np

SR = 44100
rng = np.random.default_rng(11)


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


def chime(freq, sec=0.6, tau=0.3, bright=1.0):
    """Small bronze / sistrum chime: inharmonic partials + a bright metallic attack."""
    t = t_axis(sec)
    parts = [(1.0, 1.0), (2.76, 0.45 * bright), (5.40, 0.25 * bright), (8.93, 0.12 * bright)]
    x = np.zeros_like(t)
    for m, a in parts:
        ph = rng.uniform(0, 6.28)
        x += a * np.sin(2 * np.pi * freq * m * t + ph) * np.exp(-t / (tau / (1.0 + 0.35 * (m - 1.0))))
    x += highpass(noise(sec), 5200) * np.exp(-t / 0.006) * 0.3 * bright
    return x * np.minimum(1.0, t / 0.003)


def bell(freq, sec=1.2, tau=0.5):
    t = t_axis(sec)
    partials = [(1.0, 1.0), (2.01, 0.5), (3.0, 0.25), (4.17, 0.18), (5.43, 0.08)]
    return sum(a * np.sin(2 * np.pi * freq * m * t) * np.exp(-t / (tau / (1 + 0.6 * m))) for m, a in partials)


def tek(sec=0.16, pitch=1.0, bright=1.0):
    """Darbuka rim hit: short metallic ping + bandpassed noise snap."""
    t = t_axis(sec)
    f0 = 1250.0 * pitch
    ping = np.sin(2 * np.pi * f0 * t) * np.exp(-t / 0.018) + 0.5 * np.sin(2 * np.pi * f0 * 1.9 * t) * np.exp(-t / 0.010)
    snap = highpass(lowpass(noise(sec), 6500), 1800) * np.exp(-t / 0.012)
    return (ping + snap * 0.9 * bright) * np.minimum(1.0, t / 0.0015)


def doum(sec=0.45, f_hi=130.0, f_lo=58.0, drop=14.0, tau=0.14, sag=0.0):
    """Darbuka low drum: pitch drops from f_hi to f_lo; `sag` keeps bending the pitch down after the attack."""
    t = t_axis(sec)
    f = f_lo + (f_hi - f_lo) * np.exp(-t * drop) - sag * t
    f = np.maximum(f, 30.0)
    body = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau)
    body += 0.25 * np.sin(2 * np.pi * np.cumsum(f * 2.0) / SR) * np.exp(-t / (tau * 0.6))
    slap = lowpass(noise(sec), 1600) * np.exp(-t / 0.012) * 0.5
    return (body + slap) * np.minimum(1.0, t / 0.003)


def puff(sec=0.3, f_from=1400.0, f_to=350.0, tau=0.09):
    """Air noise with a falling cutoff (a deflating breath)."""
    t = t_axis(sec)
    a = np.exp(-2 * np.pi * f_from / SR)
    b = np.exp(-2 * np.pi * f_to / SR)
    raw = rng.uniform(-1, 1, len(t))
    y = np.zeros_like(t)
    acc = 0.0
    for i in range(len(t)):
        k = a + (b - a) * min(1.0, t[i] / sec)
        acc = (1 - k) * raw[i] + k * acc
        y[i] = acc
    return y * np.exp(-t / tau) * np.minimum(1.0, t / 0.01)


def whoosh(sec=0.5, f_from=500.0, f_to=6000.0, tau=0.25):
    """Rising air sweep: high-passed noise whose cutoff climbs."""
    t = t_axis(sec)
    raw = noise(sec)
    out = np.zeros_like(t)
    acc = 0.0
    for i in range(len(t)):
        k = np.exp(-2 * np.pi * (f_from + (f_to - f_from) * (t[i] / sec) ** 2) / SR)
        acc = (1 - k) * raw[i] + k * acc
        out[i] = raw[i] - acc
    env = np.minimum(1.0, t / 0.04) * np.exp(-np.maximum(0.0, t - sec * 0.55) / tau)
    return out * env


# ---------------------------------------------------------------------------------------------------------
# Set A: harp & wood (same family as the match notes)
# ---------------------------------------------------------------------------------------------------------

def miss_a():
    # two closed, falling wooden thuds (already used in the game as fail.wav)
    sec = 0.62
    t = t_axis(sec)
    x = np.zeros_like(t)
    for s0, f0, a in ((0.0, 196.0, 1.0), (0.17, 146.83, 0.9)):
        tt = np.clip(t - s0, 0, None)
        on = t >= s0
        bend = f0 * (1.0 - 0.22 * tt)
        tone = 0.75 * np.sin(2 * np.pi * np.cumsum(np.where(on, bend, 0.0)) / SR) + 0.3 * np.sin(2 * np.pi * f0 * 2.0 * tt) * np.exp(-tt / 0.045)
        body = tone * np.exp(-tt / 0.12) * np.minimum(1.0, tt / 0.004)
        wood = lowpass(noise(sec), 1500) * np.exp(-tt / 0.012) * 0.55
        x += on * a * (body + wood)
    return x


def nice_a():
    # one modest, slightly damped harp pluck (E4) with a soft lower fifth
    return pluck(329.63, 0.55, bright=0.28, decay=0.986) * 0.9 + 0.25 * pluck(220.0, 0.55, bright=0.22, decay=0.984)


def good_a():
    # rising fifth: D4 -> A4, brighter, with a soft bell on top
    out = np.zeros(int(SR * 0.78))
    place(out, pluck(293.66, 0.7, bright=0.42, decay=0.993), 0.0, 0.9)
    place(out, pluck(440.0, 0.7, bright=0.48, decay=0.993), 0.09, 0.95)
    place(out, bell(880.0, 0.6, 0.22), 0.09, 0.12)
    return out


def perfect_a():
    # bright four-note harp arpeggio (A4 C5 E5 A5) + shimmering bell tail
    out = np.zeros(int(SR * 1.15))
    for k, f in enumerate((440.0, 523.25, 659.26, 880.0)):
        place(out, pluck(f, 1.0, bright=0.5 + 0.05 * k, decay=0.994), 0.055 * k, 0.9)
    place(out, bell(880.0, 1.0, 0.4), 0.16, 0.18)
    place(out, bell(1760.0, 0.9, 0.3), 0.18, 0.14)
    place(out, highpass(noise(0.9), 6000) * np.exp(-t_axis(0.9) / 0.18) * 0.12, 0.18, 1.0)
    return out


# ---------------------------------------------------------------------------------------------------------
# Set B: bronze / sistrum chimes
# ---------------------------------------------------------------------------------------------------------

def miss_b():
    # dead bronze clank: two damped inharmonic hits falling, with a dull low thud under each
    sec = 0.55
    t = t_axis(sec)
    x = np.zeros_like(t)
    for s0, f0, a in ((0.0, 392.0, 1.0), (0.14, 294.0, 0.85)):
        tt = np.clip(t - s0, 0, None)
        on = t >= s0
        bend = f0 * (1.0 - 0.30 * tt)
        tone = (0.6 * np.sin(2 * np.pi * np.cumsum(np.where(on, bend, 0.0)) / SR)
                + 0.3 * np.sin(2 * np.pi * np.cumsum(np.where(on, bend * 2.76, 0.0)) / SR) * np.exp(-tt / 0.03))
        body = tone * np.exp(-tt / 0.055) * np.minimum(1.0, tt / 0.003)
        thud = np.sin(2 * np.pi * 95.0 * tt) * np.exp(-tt / 0.05) * 0.6
        wood = lowpass(noise(sec), 1300) * np.exp(-tt / 0.012) * 0.5
        x += on * a * (body + thud + wood)
    return x


def nice_b():
    # one small bronze chime (E5), gentle and short
    out = np.zeros(int(SR * 0.6))
    place(out, chime(659.26, 0.6, tau=0.2, bright=0.65), 0.0, 1.0)
    place(out, chime(329.63, 0.5, tau=0.16, bright=0.4), 0.0, 0.25)
    return out


def good_b():
    # two bronze chimes rising (E5 -> A5) with a light tail
    out = np.zeros(int(SR * 0.85))
    place(out, chime(659.26, 0.75, tau=0.24, bright=0.9), 0.0, 0.9)
    place(out, chime(880.0, 0.75, tau=0.3, bright=1.0), 0.1, 0.95)
    place(out, highpass(noise(0.5), 6500) * np.exp(-t_axis(0.5) / 0.08) * 0.18, 0.1, 1.0)
    return out


def perfect_b():
    # sparkling bronze arpeggio (A5 C6 E6 A6) + sistrum jingle bursts + bell core
    out = np.zeros(int(SR * 1.3))
    for k, f in enumerate((880.0, 1046.5, 1318.5, 1760.0)):
        place(out, chime(f, 1.1, tau=0.32 + 0.05 * k, bright=1.0), 0.06 * k, 0.85)
    place(out, bell(1760.0, 1.0, 0.35), 0.18, 0.22)
    for shake in (0.0, 0.12, 0.24):
        place(out, highpass(noise(0.4), 5500) * np.exp(-t_axis(0.4) / 0.07) * 0.3, 0.2 + shake, 1.0)
    return out


# ---------------------------------------------------------------------------------------------------------
# Set C: darbuka & air
# ---------------------------------------------------------------------------------------------------------

def miss_c():
    # one heavy sagging doum + a deflating breath (the drum goes flat)
    out = np.zeros(int(SR * 0.66))
    place(out, doum(0.62, f_hi=140.0, f_lo=52.0, drop=10.0, tau=0.15, sag=22.0), 0.0, 1.0)
    place(out, puff(0.34, 1300.0, 280.0, 0.1), 0.09, 0.5)
    return out


def nice_c():
    # one crisp tek with a quiet low body under it
    out = np.zeros(int(SR * 0.4))
    place(out, tek(0.2, 1.0, 0.9), 0.0, 0.9)
    place(out, doum(0.3, 110.0, 74.0, 18.0, 0.07), 0.0, 0.35)
    return out


def good_c():
    # dum - tek with a short rising breath
    out = np.zeros(int(SR * 0.72))
    place(out, doum(0.45, 130.0, 62.0, 15.0, 0.12), 0.0, 0.95)
    place(out, tek(0.2, 1.05, 1.0), 0.115, 0.9)
    place(out, whoosh(0.4, 700.0, 4500.0, 0.14), 0.08, 0.25)
    place(out, chime(880.0, 0.5, 0.18, 0.8), 0.115, 0.3)
    return out


def perfect_c():
    # dum - tek - tek - tek fill, rising air and a gold bell accent
    out = np.zeros(int(SR * 1.15))
    place(out, doum(0.5, 135.0, 60.0, 15.0, 0.14), 0.0, 1.0)
    place(out, tek(0.2, 1.0, 1.0), 0.1, 0.85)
    place(out, tek(0.2, 1.12, 1.0), 0.18, 0.8)
    place(out, tek(0.22, 1.28, 1.05), 0.255, 0.95)
    place(out, whoosh(0.6, 600.0, 6500.0, 0.22), 0.05, 0.35)
    place(out, bell(1318.5, 0.9, 0.32), 0.26, 0.28)
    place(out, bell(1760.0, 0.85, 0.28), 0.27, 0.2)
    return out


def tour(parts, gaps):
    total = sum(len(p) for p in parts) + sum(int(SR * g) for g in gaps) + int(SR * 0.25)
    out = np.zeros(total)
    pos = 0
    for i, p in enumerate(parts):
        out[pos:pos + len(p)] += 0.8 * p / max(1e-9, float(np.max(np.abs(p))))
        pos += len(p)
        if i < len(gaps):
            pos += int(SR * gaps[i])
    return out


def analyse(path):
    with wave.open(path, "rb") as w:
        x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
        sr = w.getframerate()
    sp = np.abs(np.fft.rfft(x * np.hanning(len(x))))
    f = np.fft.rfftfreq(len(x), 1.0 / sr)
    centroid = float((sp * f).sum() / max(1e-9, sp.sum()))
    return len(x) / sr, float(np.max(np.abs(x))), float(np.sqrt(np.mean(x * x))), centroid, float(x.mean())


def main(out):
    os.makedirs(out, exist_ok=True)
    sets = {
        "a": {"miss": miss_a, "nice": nice_a, "good": good_a, "perfect": perfect_a},
        "b": {"miss": miss_b, "nice": nice_b, "good": good_b, "perfect": perfect_b},
        "c": {"miss": miss_c, "nice": nice_c, "good": good_c, "perfect": perfect_c},
    }
    made = {}
    for s, parts in sets.items():
        for grade, fn in parts.items():
            path = os.path.join(out, f"{grade}_{s}.wav")
            write(path, fn(), 0.85)
            made[(s, grade)] = path
        tpath = os.path.join(out, f"tour_{s}.wav")
        write(tpath, tour([fn() for fn in parts.values()], [0.5, 0.35, 0.35]), 0.85)
    for s in ("a", "b", "c"):
        for grade in ("miss", "nice", "good", "perfect"):
            p = made[(s, grade)]
            d, pk, r, c, dc = analyse(p)
            print(f"{grade:7s} {s}: {d:4.2f}s peak={pk:.2f} rms={r:.3f} centroid={c:6.0f}Hz dc={dc:+.4f}")
        d, pk, r, c, dc = analyse(os.path.join(out, f"tour_{s}.wav"))
        print(f"tour    {s}: {d:4.2f}s peak={pk:.2f} rms={r:.3f} centroid={c:6.0f}Hz dc={dc:+.4f}")
    print("ok", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "docs", "art-previews", "drawing-grade-sfx"))
