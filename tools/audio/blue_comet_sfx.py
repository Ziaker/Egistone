"""The sound of the boss throwing the two comets of blue fire (creator's pick A "Labareda", 2026-12-22): a jet of flame that
catches with a snap, roars and flutters, and falls in pitch as it flies away. It starts when the comets leave his hands; the
second one leaves 0.05 s later. Synthesized from scratch (no samples): noise shaped band by band over time.
Run: python tools/audio/blue_comet_sfx.py      (writes assets/audio/duat/anubis_comet_throw.wav, 44.1 kHz mono 16-bit)
"""
from pathlib import Path

import numpy as np
from scipy import signal

from anubis_duat_sfx import SR, TAU, fade_out, lowpass, place, sat, soft_attack, sstep, t_axis, write_wav

OUT = Path(__file__).resolve().parents[2] / "assets" / "audio" / "duat" / "anubis_comet_throw.wav"
LOUD = 0.33           # RMS of the loudest 100 ms
SECOND = 0.05         # s: the second comet


def shaped(rng, sec, surface):
    """White noise whose level at time t and frequency f is surface(t, f)."""
    n = int(SR * sec)
    f, t, z = signal.stft(rng.standard_normal(n + 2048), SR, nperseg=1024, noverlap=896)
    _, x = signal.istft(z * surface(t[None, :], np.maximum(f[:, None], 20.0)), SR, nperseg=1024, noverlap=896)
    return x[:n]


def hump(f, centre, octaves):
    return np.exp(-0.5 * (np.log2(f / centre) / octaves) ** 2)


def env(t, attack, hold, decay):
    return sstep(t / attack) * np.exp(-np.maximum(t - hold, 0.0) / decay)


def flutter(rng, sec, rate, depth):
    """The uneven beat of a flame in the wind."""
    x = lowpass(rng.standard_normal(int(SR * sec) + SR), rate)[SR:]
    return np.clip(1.0 + depth * x / np.std(x), 0.05, 2.4)


def crackle(rng, sec, count, first, last, lo, hi):
    out = np.zeros(int(SR * sec))
    for _ in range(count):
        n = int(SR * rng.uniform(0.002, 0.007))
        c = rng.standard_normal(n) * np.exp(-np.arange(n) / (n * 0.22))
        c *= np.sin(TAU * rng.uniform(lo, hi) * np.arange(n) / SR)
        place(out, c, first + (last - first) * rng.random() ** 1.5, rng.uniform(0.25, 1.0))
    return out


def twice(x, gain, tone):
    """The second comet leaves a moment later, a little duller."""
    y = np.concatenate([x, np.zeros(int(SR * SECOND))])
    place(y, lowpass(x, tone), SECOND, gain)
    return y


def labareda():
    rng, sec = np.random.default_rng(11), 0.86
    t = t_axis(sec)
    fall = lambda s: 520.0 + 1150.0 * np.exp(-s / 0.20)
    roar = shaped(rng, sec, lambda s, f: env(s, 0.035, 0.12, 0.17) * (hump(f, fall(s), 0.75) + 0.55 * hump(f, fall(s) * 0.33, 0.7)))
    roar *= flutter(rng, sec, 26.0, 0.42)
    snap = shaped(rng, sec, lambda s, f: env(s, 0.004, 0.006, 0.030) * hump(f, 2300.0, 0.9))
    body = np.sin(TAU * np.cumsum(62.0 + 88.0 * np.exp(-t / 0.05)) / SR) * env(t, 0.006, 0.02, 0.09)
    x = roar / np.std(roar) + 0.9 * snap / np.max(np.abs(snap)) * 3.0 + 1.5 * body + 1.1 * crackle(rng, sec, 34, 0.05, 0.62, 1800, 4200)
    return twice(x, 0.55, 2600.0)


def loudest(x, sec=0.1):
    n = int(SR * sec)
    return float(np.sqrt(np.max(np.convolve(x * x, np.ones(n) / n, mode="valid"))))


def finish(x):
    x = fade_out(soft_attack(x, 0.002), 0.12)
    x = signal.sosfilt(signal.butter(2, 38.0, "highpass", fs=SR, output="sos"), x)
    x = x * LOUD / loudest(x)
    for _ in range(6):                       # round the peaks and level again
        x = np.tanh(x / 0.80) * 0.80
        x *= LOUD / loudest(x)
    return x


if __name__ == "__main__":
    sound = finish(labareda())
    write_wav(str(OUT), sound, float(np.max(np.abs(sound))))
    print(OUT, f"{len(sound) / SR:.2f} s, peak {np.max(np.abs(sound)):.2f}")
