"""The five drums of the notice that a boss fight starts in 5 s (creator, 2026-12-28: "opção C"; decisions.md §63), a little higher each
second, each with its soft second hit half a second later. Run: python tools/audio/boss_notice_sfx.py
"""
import os
import wave

import numpy as np
from scipy import signal

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SR = 44100


def drum(f0, f1, length, noise):
    """A low skin: the pitch falls from f0 to f1, with a short hit of the hand."""
    t = np.arange(int(length * SR)) / SR
    ph = 2 * np.pi * np.cumsum(f1 + (f0 - f1) * np.exp(-t * 18)) / SR
    y = (np.sin(ph) + .35 * np.sin(ph * 1.59) * np.exp(-t * 9)) * np.exp(-t * 5.2 / length)
    hit = signal.sosfilt(signal.butter(2, [300, 2600], "band", fs=SR, output="sos"), np.random.default_rng(3).standard_normal(len(t)))
    y = (y + hit * np.exp(-t * 60) * noise) * np.minimum(1, t / .002) * np.minimum(1, (length - t) / .03)
    return y / np.max(np.abs(y))


for i in range(5):
    x = np.zeros(int(.86 * SR))
    for at, length, loud in ((0, .6, .40 + .05 * i), (.5, .35, .16)):
        y = drum(150 + 14 * i, 66 + 7 * i, length, .5) * loud
        n = int(at * SR)
        x[n:n + len(y)] += y[:len(x) - n]
    path = os.path.join(ROOT, "assets", "audio", "duat", "boss_notice_%d.wav" % (i + 1))
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(np.round(x * 32767).astype("<i2").tobytes())
    print(os.path.basename(path), "%.2f s, peak %.2f" % (len(x) / SR, np.max(np.abs(x))))
