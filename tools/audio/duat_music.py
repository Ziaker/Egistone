"""Adaptive music bed for the Duat Gate prototype, synthesized (no samples). Two seamless loop stems in A
minor pentatonic at 84 BPM, 8 bars:
  calm.wav     a breathing drone (A2 + E3) and a sparse plucked-harp line
  tension.wav  frame drum (dum / tek), an eighth-note low pulse and a high sistrum shimmer
The game plays both in sync and crossfades the tension stem with phase and danger.
Run: python tools/audio/duat_music.py [out_dir]
"""
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(__file__))
from duat_sfx import SR, PENTA, highpass, lowpass, pluck, write  # noqa: E402

BPM = 84
BEAT = 60.0 / BPM
BARS = 8
LOOP = BARS * 4 * BEAT
N = int(SR * LOOP)
rng = np.random.default_rng(11)


def place(buf, x, at):
    """Adds x at time `at`, wrapping its tail to the loop start (seamless)."""
    s = int(at * SR) % N
    end = s + len(x)
    if end <= N:
        buf[s:end] += x
    else:
        k = N - s
        buf[s:] += x[:k]
        rest = x[k:]
        while len(rest) > 0:
            m = min(N, len(rest))
            buf[:m] += rest[:m]
            rest = rest[m:]


def calm():
    t = np.arange(N) / SR
    breath = 0.75 + 0.25 * np.sin(2 * np.pi * t / LOOP * 2)       # two slow breaths per loop
    def q(f):
        return round(f * LOOP) / LOOP                               # whole cycles per loop: no seam
    drone = (np.sin(2 * np.pi * q(110) * t) + 0.5 * np.sin(2 * np.pi * q(164.81) * t) + 0.25 * np.sin(2 * np.pi * q(220) * t + 0.3))
    spec = np.fft.rfft(rng.uniform(-1, 1, N))
    freqs = np.fft.rfftfreq(N, 1 / SR)
    wind = np.fft.irfft(spec / (1 + (freqs / 300) ** 2), N)          # circular low-pass: periodic noise
    drone += 0.12 * wind / np.max(np.abs(wind))                     # sand wind under it
    buf = drone * breath * 0.35
    # harp line: two-bar phrases climbing and settling on the ladder
    phrases = [[0, 2, 4, None, 5, 4, 2, None], [2, 4, 5, 7, None, 5, 4, None],
               [4, 5, 7, 9, 7, None, 5, None], [5, 4, 2, None, 0, None, 2, None]]
    for bar in range(BARS):
        ph = phrases[(bar // 2) % len(phrases)]
        for k in range(8):
            i = ph[(k + (bar % 2) * 4) % 8]
            if i is None or rng.random() < 0.12:
                continue
            note = pluck(PENTA[i], 2.4, bright=0.3, decay=0.997) * rng.uniform(0.5, 0.8)
            place(buf, note, bar * 4 * BEAT + k * BEAT / 2 + rng.uniform(0, 0.012))
    return buf


def tension():
    buf = np.zeros(N)
    t1 = np.arange(int(SR * 0.6)) / SR
    dum = np.sin(2 * np.pi * np.cumsum(70 * np.exp(-t1 * 9) + 52) / SR) * np.exp(-t1 / 0.16)
    dum += lowpass(rng.uniform(-1, 1, len(t1)), 400) * np.exp(-t1 / 0.03) * 0.5
    t2 = np.arange(int(SR * 0.12)) / SR
    tek = highpass(rng.uniform(-1, 1, len(t2)), 2500) * np.exp(-t2 / 0.018)
    pulse_t = np.arange(int(SR * BEAT / 2)) / SR
    pulse = np.sin(2 * np.pi * 55 * pulse_t) * np.exp(-pulse_t / 0.12)
    for bar in range(BARS):
        b0 = bar * 4 * BEAT
        # maqsum-like frame drum: DUM tek tek DUM tek
        for at, kind in [(0, "d"), (1.0, "t"), (1.5, "t"), (2.0, "d"), (3.0, "t"), (3.5, "t")]:
            place(buf, (dum * 0.9 if kind == "d" else tek * rng.uniform(0.35, 0.55)), b0 + at * BEAT)
        for e in range(8):
            place(buf, pulse * (0.45 if e % 2 == 0 else 0.28), b0 + e * BEAT / 2)
        # sistrum shimmer on the last beat of every second bar
        if bar % 2 == 1:
            s_t = np.arange(int(SR * 0.5)) / SR
            shim = highpass(rng.uniform(-1, 1, len(s_t)), 5000) * np.exp(-s_t / 0.15) * 0.25
            place(buf, shim, b0 + 3 * BEAT)
    return buf


if __name__ == "__main__":
    out = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "assets", "audio", "duat")
    os.makedirs(out, exist_ok=True)
    for name, fn in [("music_calm", calm), ("music_tension", tension)]:
        x = fn()
        x = x - x.mean()
        peak = np.max(np.abs(x))
        x = x / peak * 0.8
        # write() fades 2 ms at both ends; restore exact loop continuity by skipping it
        import wave
        data = (np.clip(x, -1, 1) * 32767).astype(np.int16)
        with wave.open(os.path.join(out, name + ".wav"), "wb") as w:
            w.setnchannels(1)
            w.setsampwidth(2)
            w.setframerate(SR)
            w.writeframes(data.tobytes())
        print(name, round(LOOP, 3), "s", len(x), "samples")
