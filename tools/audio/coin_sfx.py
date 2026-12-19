"""Coin block sounds, synthesized (no samples): slot-machine payout.

coin_ching.wav      the coin block detonates: a bright two-strike register bell over a short coin rattle
coin_clink_0..3.wav one coin landing in the metal payout tray (played once per coin as each ribbon arrives,
                    pitch stepping up like a slot machine counting out)

A struck coin rings with inharmonic partials (thin metal disc modes ~1 : 2.3 : 3.9 : 5.6); the tray adds a
low, short body ping. 44.1 kHz mono 16-bit, peaks normalised to -3 dBFS like the other duat sounds.

Run: python tools/audio/coin_sfx.py   (writes into assets/audio/duat/)
"""
import os
import wave

import numpy as np

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "audio", "duat")
DISC = [(1.0, 1.0, 1.0), (2.32, 0.55, 0.7), (3.89, 0.32, 0.5), (5.61, 0.18, 0.38), (7.4, 0.08, 0.3)]


def env(n, attack, decay):
    t = np.arange(n) / SR
    a = np.clip(t / max(attack, 1e-4), 0, 1)
    return a * np.exp(-t / decay)


def ring(f0, dur, decay, rng, partials=DISC, detune=0.004):
    n = int(dur * SR)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for ratio, amp, dk in partials:
        f = f0 * ratio * (1 + rng.uniform(-detune, detune))
        # a slow beat between two close modes makes the metal shimmer
        beat = 1 + 0.25 * np.sin(2 * np.pi * rng.uniform(3, 9) * t)
        out += amp * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / (decay * dk)) * beat
    return out


def tick(n, rng, ms=3.0):
    """Contact transient: a few ms of high-passed noise."""
    m = int(ms / 1000 * SR)
    x = rng.standard_normal(m) * np.exp(-np.arange(m) / (m / 3))
    x = np.diff(np.concatenate([[0], x]))
    out = np.zeros(n)
    out[:m] = x
    return out


def clink(rng, f0):
    dur = 0.42
    n = int(dur * SR)
    coin = ring(f0, dur, rng.uniform(0.07, 0.11), rng)
    tray = ring(rng.uniform(620, 760), dur, 0.05, rng, [(1.0, 1.0, 1.0), (2.7, 0.4, 0.6)]) * 0.35
    # the coin bounces once in the tray: a quieter second contact
    b = int(rng.uniform(0.045, 0.07) * SR)
    second = np.zeros(n)
    second[b:] = ring(f0 * rng.uniform(0.99, 1.02), dur, 0.05, rng)[: n - b] * 0.38
    x = coin + tray + second + tick(n, rng) * 0.6
    return x * env(n, 0.0008, 0.5)


def ching(rng):
    dur = 1.25
    n = int(dur * SR)
    out = np.zeros(n)
    bell = [(1.0, 1.0, 1.0), (2.0, 0.45, 0.55), (3.01, 0.22, 0.35), (4.17, 0.1, 0.25)]
    for k, (f0, at, amp) in enumerate(((2093.0, 0.0, 1.0), (2637.0, 0.085, 0.9))):
        s = int(at * SR)
        out[s:] += amp * ring(f0, dur, 0.55, rng, bell, 0.0015)[: n - s]
        out[s:] += tick(n - s, rng, 2.0) * 0.5
    # coins spilling: six quick clinks under the bell
    for i in range(6):
        s = int((0.02 + i * 0.034 + rng.uniform(0, 0.01)) * SR)
        c = clink(rng, rng.uniform(2300, 3100)) * 0.45
        m = min(len(c), n - s)
        out[s:s + m] += c[:m]
    return out


def write(name, x):
    x = x / max(1e-9, np.max(np.abs(x))) * (10 ** (-3 / 20))
    # 2 ms fade-in and a gentle fade-out tail
    f = int(0.002 * SR)
    x[:f] *= np.linspace(0, 1, f)
    t = int(0.05 * SR)
    x[-t:] *= np.linspace(1, 0, t)
    path = os.path.join(OUT, name)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes((x * 32767).astype(np.int16).tobytes())
    print("wrote", path, round(len(x) / SR, 2), "s")


if __name__ == "__main__":
    rng = np.random.default_rng(2026_12_19)
    write("coin_ching.wav", ching(rng))
    for i, f0 in enumerate((2380.0, 2610.0, 2470.0, 2750.0)):
        write(f"coin_clink_{i}.wav", clink(rng, f0))
