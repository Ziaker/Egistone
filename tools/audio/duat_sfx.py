"""Original sound effects for the Duat Gate prototype, synthesized from scratch (no samples).
A plucked harp (Karplus-Strong) on a minor pentatonic ladder for matches and chains, wooden ticks, stardust
thuds, crystal shatters, a sun bell, a sub boom for impact frames, a sistrum + gong for the god's cut-in,
a heartbeat for danger. Run: python tools/audio/duat_sfx.py [out_dir]
"""
import os
import sys
import wave

import numpy as np

SR = 44100
rng = np.random.default_rng(7)


def write(path, x, gain=0.9):
    x = np.asarray(x, np.float64)
    x = highpass(x - x.mean(), 35.0)
    peak = max(1e-9, float(np.max(np.abs(x))))
    x = x / peak * gain
    # 2 ms fade-in/out so nothing clicks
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


def env_exp(sec, tau):
    return np.exp(-t_axis(sec) / tau)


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


def pluck(freq, sec=1.6, bright=0.5, decay=0.996):
    """Karplus-Strong string with a short body resonance: an ancient harp, not a guitar."""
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
    body = np.sin(2 * np.pi * 180 * t_axis(sec)) * env_exp(sec, 0.04) * 0.15
    return out + body


def bell(freq, sec=1.2, tau=0.5):
    t = t_axis(sec)
    partials = [(1.0, 1.0), (2.01, 0.5), (3.0, 0.25), (4.17, 0.18), (5.43, 0.08)]
    x = sum(a * np.sin(2 * np.pi * freq * m * t) * np.exp(-t / (tau / (1 + 0.6 * m))) for m, a in partials)
    return x


def noise(sec):
    return rng.uniform(-1, 1, int(SR * sec))


PENTA = [220.0, 261.63, 293.66, 329.63, 392.0, 440.0, 523.25, 587.33, 659.26, 783.99, 880.0, 1046.5]


def main(out):
    os.makedirs(out, exist_ok=True)
    # the chain ladder: one harp note per step, a soft fifth under it from step 4
    for i, f in enumerate(PENTA):
        x = pluck(f, 1.4, bright=0.35 + 0.05 * i)
        if i >= 4:
            x = x + 0.45 * pluck(f * 0.75, 1.4, bright=0.3)
        x = x + 0.1 * bell(f * 2, 1.4, 0.3)
        write(os.path.join(out, f"note_{i:02d}.wav"), x, 0.8)
    # swap: a dry wooden tick with a breath of air
    t = t_axis(0.09)
    tick = np.sin(2 * np.pi * 1450 * t) * np.exp(-t / 0.008) + 0.5 * np.sin(2 * np.pi * 820 * t) * np.exp(-t / 0.012)
    air = lowpass(highpass(noise(0.09), 2500), 7000) * np.exp(-t / 0.03) * 0.12
    write(os.path.join(out, "swap.wav"), tick + air, 0.6)
    # land: a stardust thud
    t = t_axis(0.22)
    thud = np.sin(2 * np.pi * (95 - 40 * t / 0.22) * t) * np.exp(-t / 0.05)
    sand = lowpass(lowpass(noise(0.22), 1200), 1200) * np.exp(-t / 0.06) * 0.8
    write(os.path.join(out, "land.wav"), thud + sand, 0.55)
    # shatter: crystal tinkles over a short crunch
    sec = 0.7
    t = t_axis(sec)
    x = highpass(noise(sec), 2500) * np.exp(-t / 0.05) * 0.6
    for k in range(14):
        f = rng.uniform(2400, 6200)
        start = rng.uniform(0, 0.25)
        tt = np.clip(t - start, 0, None)
        x += (t >= start) * np.sin(2 * np.pi * f * tt) * np.exp(-tt / rng.uniform(0.04, 0.14)) * 0.35
    write(os.path.join(out, "shatter.wav"), x, 0.5)
    # soul reaching the Sun: a small bright bell
    write(os.path.join(out, "sun_ding.wav"), bell(1318.5, 0.8, 0.25) + 0.3 * bell(1975.5, 0.8, 0.18), 0.45)
    # Sun full: a rising shimmer loop-ish swell
    sec = 1.2
    t = t_axis(sec)
    sw = sum(np.sin(2 * np.pi * f * t * (1 + 0.15 * t)) for f in (523.25, 659.26, 783.99)) * np.minimum(1, t / 0.6) * np.exp(-np.maximum(0, t - 0.8) / 0.2)
    write(os.path.join(out, "sun_full.wav"), sw + 0.2 * highpass(noise(sec), 6000) * np.minimum(1, t / 0.6), 0.5)
    # impact frame: sub drop + noise crack
    sec = 1.1
    t = t_axis(sec)
    f = 110 * np.exp(-t * 3.0) + 38
    sub = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.35)
    crack = lowpass(noise(sec), 4000) * np.exp(-t / 0.03)
    write(os.path.join(out, "impact.wav"), sub + 0.7 * crack, 0.95)
    # callout slam: a punchy thwack, pitch falling
    sec = 0.3
    t = t_axis(sec)
    f = 420 * np.exp(-t * 18) + 90
    thw = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t / 0.07) + lowpass(noise(sec), 3000) * np.exp(-t / 0.02) * 0.6
    write(os.path.join(out, "slam.wav"), thw, 0.75)
    # cut-in: sistrum jingles (metal discs) over a low gong
    sec = 2.2
    t = t_axis(sec)
    gong = sum(a * np.sin(2 * np.pi * 98 * m * t) * np.exp(-t / (1.2 / m)) for m, a in [(1, 1), (2.4, 0.5), (3.9, 0.3), (5.1, 0.2)])
    sis = np.zeros_like(t)
    for shake in (0.0, 0.16, 0.32):
        tt = np.clip(t - shake, 0, None)
        jingle = lowpass(highpass(noise(sec), 4000), 9000) * np.exp(-tt / 0.09) * (t >= shake) * 0.6
        for f0 in (3200, 4100, 5300):
            jingle += (t >= shake) * np.sin(2 * np.pi * f0 * tt) * np.exp(-tt / 0.12) * 0.4
        sis += jingle
    write(os.path.join(out, "cutin.wav"), gong * 0.9 + sis * 0.5, 0.9)
    # phase up: a harp run up the ladder
    run = np.zeros(int(SR * 1.6))
    for k, i in enumerate([0, 2, 4, 5, 7, 9]):
        p = pluck(PENTA[i], 1.0, bright=0.5)
        s = int(SR * 0.07 * k)
        run[s:s + len(p)] += p[:len(run) - s]
    write(os.path.join(out, "phase.wav"), run, 0.75)
    # danger heartbeat (one double beat)
    sec = 0.8
    t = t_axis(sec)
    beat = np.zeros_like(t)
    for s0, a in ((0.0, 1.0), (0.18, 0.7)):
        tt = np.clip(t - s0, 0, None)
        beat += (t >= s0) * a * np.sin(2 * np.pi * 52 * tt) * np.exp(-tt / 0.07)
    write(os.path.join(out, "heart.wav"), beat, 0.8)
    # game over: low descending drone
    sec = 2.5
    t = t_axis(sec)
    f = 110 * np.exp(-t * 0.5)
    dr = np.sin(2 * np.pi * np.cumsum(f) / SR) + 0.5 * np.sin(2 * np.pi * np.cumsum(f * 1.5) / SR)
    write(os.path.join(out, "gameover.wav"), dr * np.exp(-t / 1.2) * np.minimum(1, t / 0.05), 0.8)
    # pylon raise: a stone grind
    sec = 0.35
    t = t_axis(sec)
    grind = lowpass(noise(sec), 900) * (0.6 + 0.4 * np.sin(2 * np.pi * 30 * t)) * np.exp(-t / 0.15)
    write(os.path.join(out, "raise.wav"), grind, 0.6)
    print("ok", out)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio", "duat"))
