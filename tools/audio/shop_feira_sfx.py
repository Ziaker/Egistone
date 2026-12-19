"""Shop sounds for the Feira do Nilo (Endless-mode shop, creator's chosen visual direction B, 2026-12-19).

The fair is papyrus, ink and painted seals, so the kit is paper, brush, carved wood and small brass/coin
metal over a darbuka pulse and short warm plucked/bell notes (D Hijaz colour matching the game's sound
world: oud Karplus-Strong, ney-like breath, doum/tek, coin metal). Synthesized from scratch; no samples.
44.1 kHz mono 16-bit WAV in assets/audio/shop/.

  shop_open.wav    gate arrives: papyrus unfurls (paper sweep + crackle), soft doum, warm D-A open bell
  shop_enter.wav   ENTER pressed: quick upward paper whoosh, doum, bright D-A-D sparkle
  shop_card.wav    one offer lands (played at pitch 1.0 / 1.5 / 2.0 for the 3 slots -> D4-A4-D5 ladder):
                   paper flick + soft tek + short plucked D
  shop_select.wav  card hovered/selected: tiny ink-brush tick on papyrus (very short, quiet)
  shop_buy.wav     purchase: seal stamp thud (doum + ink slap), coin ching cascade, warm D-A-D chime
  shop_tick.wav    one flying coin lands in the tally (pitched up per coin by the player)
  shop_reroll.wav  reroll: brush swirl + paper riffle + soft chime for the new offers
  shop_deny.wav    not enough coins: muted double wooden knock + damped descending minor third
  shop_exit.wav    leave: paper fold/slide + low doum + fading breathy ney-like note

Run: python tools/audio/shop_feira_sfx.py [out_dir]
"""
import os
import sys
import wave

import numpy as np
from scipy import signal

SR = 44100
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DEFAULT = os.path.join(ROOT, "assets", "audio", "shop")


def t_axis(sec):
    return np.arange(int(round(SR * sec))) / SR


def sstep(x):
    u = np.clip(x, 0.0, 1.0)
    return u * u * (3.0 - 2.0 * u)


def lowpass(x, cutoff, order=2):
    return signal.sosfilt(signal.butter(order, cutoff, btype="lowpass", fs=SR, output="sos"), x)


def highpass(x, cutoff, order=2):
    return signal.sosfilt(signal.butter(order, cutoff, btype="highpass", fs=SR, output="sos"), x)


def bandpass(x, lo, hi, order=2):
    return signal.sosfilt(signal.butter(order, [lo, hi], btype="bandpass", fs=SR, output="sos"), x)


def noise(rng, sec):
    return rng.standard_normal(int(round(SR * sec)))


def place(dst, src, t0, gain=1.0):
    s = int(round(SR * t0))
    e = min(len(dst), s + len(src))
    if e > s:
        dst[s:e] += gain * src[: e - s]
    return dst


def fade_edges(x, fin=0.002, fout=0.012):
    n_in = min(len(x), int(SR * fin))
    n_out = min(len(x), int(SR * fout))
    if n_in > 1:
        x[:n_in] *= np.linspace(0.0, 1.0, n_in)
    if n_out > 1:
        x[-n_out:] *= np.linspace(1.0, 0.0, n_out)
    return x


def write_wav(path, x, peak_db=-3.0):
    x = np.asarray(x, np.float64)
    x = highpass(x - x.mean(), 28.0, order=2)
    x = fade_edges(x, 0.002, 0.015)
    peak = max(1e-9, float(np.max(np.abs(x))))
    x *= (10.0 ** (peak_db / 20.0)) / peak
    data = (np.clip(x, -1.0, 1.0) * 32767.0).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


# --- building blocks -------------------------------------------------------------------------------------


def paper_sweep(rng, sec, f0, f1, env_shape="swell", q=1.4):
    """Band-passed noise whose centre slides f0 -> f1 with a bowed amplitude envelope (papyrus moving)."""
    n = int(round(SR * sec))
    white = rng.standard_normal(n)
    u = np.linspace(0.0, 1.0, n)
    fc = f0 * (f1 / f0) ** u
    # time-varying bandpass: process in short overlapping blocks so the centre can slide cleanly
    out = np.zeros(n)
    blk = 512
    hop = 128
    win = np.hanning(blk)
    for s in range(0, n - blk, hop):
        c = float(fc[s + blk // 2])
        seg = white[s : s + blk] * win
        seg = signal.sosfilt(signal.butter(2, [c / q, min(c * q, SR * 0.45)], btype="bandpass", fs=SR, output="sos"), seg)
        out[s : s + blk] += seg
    u2 = np.linspace(0.0, 1.0, n)
    if env_shape == "swell":
        env = sstep(u2 / 0.18) * (1.0 - sstep((u2 - 0.35) / 0.65)) ** 1.4
    elif env_shape == "fall":
        env = sstep(u2 / 0.06) * (1.0 - u2) ** 1.7
    elif env_shape == "rise":
        env = u2 ** 1.6 * (1.0 - sstep((u2 - 0.86) / 0.14))
    else:
        env = np.sin(np.pi * u2) ** 1.3
    return out * env


def crackle(rng, sec, rate, lo=900.0, hi=5200.0, tau=0.006):
    """Sparse filtered impulses: dry papyrus fibres snapping."""
    n = int(round(SR * sec))
    out = np.zeros(n)
    count = max(1, int(rate * sec))
    for _ in range(count):
        t0 = rng.uniform(0.0, sec)
        amp = rng.uniform(0.25, 1.0) ** 2
        ln = int(SR * tau * rng.uniform(0.5, 2.2))
        s = int(t0 * SR)
        e = min(n, s + ln)
        if e > s:
            out[s:e] += amp * rng.standard_normal(e - s) * np.exp(-np.arange(e - s) / (ln * 0.35))
    return bandpass(out, lo, hi, 2)


def doum(sec=0.34, f_hi=86.0, f_lo=49.0, click=0.5):
    t = t_axis(sec)
    f = f_lo + (f_hi - f_lo) * np.exp(-t / 0.035)
    phase = 2.0 * np.pi * np.cumsum(f) / SR
    body = np.sin(phase) * np.exp(-t / 0.085)
    body += 0.35 * np.sin(2.0 * phase) * np.exp(-t / 0.03)
    skin = bandpass(noise(np.random.default_rng(11), sec), 140.0, 900.0) * np.exp(-t / 0.018) * click * 0.5
    return body + skin


def tek(rng, sec=0.09, lo=1900.0, hi=6200.0, tau=0.022, body=0.18):
    t = t_axis(sec)
    x = bandpass(noise(rng, sec), lo, hi) * np.exp(-t / tau)
    x += body * np.sin(2.0 * np.pi * 330.0 * t) * np.exp(-t / 0.02)
    return x


def bell(freq, sec, tau=0.4, partials=((1.0, 1.0), (2.01, 0.42), (3.02, 0.2), (4.17, 0.12), (5.43, 0.06))):
    t = t_axis(sec)
    x = np.zeros_like(t)
    for mult, amp in partials:
        x += amp * np.sin(2.0 * np.pi * freq * mult * t) * np.exp(-t / (tau / (1.0 + 0.55 * (mult - 1.0))))
    return x


def coin_ping(rng, freq, sec=0.32, tau=0.085):
    t = t_axis(sec)
    # brass coin: inharmonic partials + tiny strike click
    x = (
        1.0 * np.sin(2.0 * np.pi * freq * t) * np.exp(-t / tau)
        + 0.55 * np.sin(2.0 * np.pi * freq * 2.76 * t) * np.exp(-t / (tau * 0.55))
        + 0.32 * np.sin(2.0 * np.pi * freq * 5.4 * t) * np.exp(-t / (tau * 0.32))
        + 0.16 * np.sin(2.0 * np.pi * freq * 8.93 * t) * np.exp(-t / (tau * 0.2))
    )
    click = highpass(noise(rng, sec), 4200.0) * np.exp(-t / 0.0025) * 0.35
    return x + click


def pluck(rng, freq, sec=0.7, bright=0.55, decay=0.995, body=0.16):
    """Karplus-Strong oud-like string with a short wooden-body knock (same idiom as the game's oud)."""
    n = max(2, int(round(SR / freq)))
    buf = rng.uniform(-1.0, 1.0, n) * (0.55 + 0.45 * bright)
    buf = lowpass(buf, 1800.0 + 5200.0 * bright, 2)
    buf -= buf.mean()
    out = np.zeros(int(SR * sec))
    idx = 0
    for i in range(len(out)):
        cur = buf[idx]
        nxt = buf[(idx + 1) % n]
        buf[idx] = decay * 0.5 * (cur + nxt)
        out[i] = cur
        idx = (idx + 1) % n
    t = t_axis(sec)
    knock = np.sin(2.0 * np.pi * (freq * 1.5) * t) * np.exp(-t / 0.025) * body
    return highpass(out, 70.0) + knock


def ney_breath(rng, freq, sec, attack=0.08, tau=0.3, breath=0.35):
    """Soft breathy flute-ish tone: sine + 2nd harmonic, pitch wobble, filtered air noise."""
    t = t_axis(sec)
    vib = 1.0 + 0.004 * np.sin(2.0 * np.pi * 5.2 * t) * sstep((t - 0.15) / 0.25)
    phase = 2.0 * np.pi * np.cumsum(freq * vib) / SR
    tone = np.sin(phase) + 0.24 * np.sin(2.0 * phase + 0.3) + 0.08 * np.sin(3.0 * phase)
    env = sstep(t / attack) * np.exp(-np.maximum(t - attack, 0.0) / tau)
    air = bandpass(rng.standard_normal(len(t)), freq * 1.4, freq * 4.5) * breath * sstep(t / (attack * 1.4)) * np.exp(-t / (tau * 0.8))
    return tone * env + air


# --- the nine cues ---------------------------------------------------------------------------------------


def make_open():
    """Gate arrives: papyrus unfurls, soft doum, warm D-A open bell."""
    rng = np.random.default_rng(20261219_01)
    sec = 1.25
    out = np.zeros(int(SR * sec))
    place(out, paper_sweep(rng, 0.62, 700.0, 2600.0, "swell"), 0.0, 1.0)
    place(out, crackle(rng, 0.5, 26.0, 1200.0, 5600.0), 0.04, 0.55)
    place(out, doum(0.36, 84.0, 50.0, 0.35), 0.03, 0.48)
    place(out, bell(293.66, 1.0, 0.42), 0.16, 0.30)      # D4
    place(out, bell(440.0, 0.85, 0.34), 0.21, 0.20)      # A4 (open fifth, merchant's welcome)
    place(out, bell(587.33, 0.6, 0.22), 0.30, 0.10)
    return out


def make_enter():
    """ENTER: quick upward paper whoosh, doum, bright D-A-D sparkle."""
    rng = np.random.default_rng(20261219_02)
    sec = 0.95
    out = np.zeros(int(SR * sec))
    place(out, paper_sweep(rng, 0.34, 600.0, 3800.0, "rise", 1.5), 0.0, 1.0)
    place(out, doum(0.32, 92.0, 52.0, 0.55), 0.03, 0.55)
    place(out, bell(587.33, 0.75, 0.30), 0.16, 0.30)     # D5
    place(out, bell(880.0, 0.65, 0.26), 0.21, 0.22)      # A5
    place(out, bell(1174.66, 0.55, 0.22), 0.27, 0.16)    # D6
    place(out, crackle(rng, 0.3, 20.0, 1500.0, 6000.0), 0.04, 0.4)
    return out


def make_card():
    """Card lands: paper flick + soft tek + short plucked D (pitch 1.0 / 1.5 / 2.0 in the game)."""
    rng = np.random.default_rng(20261219_03)
    sec = 0.5
    out = np.zeros(int(SR * sec))
    place(out, paper_sweep(rng, 0.16, 2200.0, 700.0, "fall", 1.3), 0.0, 0.9)
    place(out, tek(rng, 0.1, 1500.0, 4600.0, 0.02, 0.24), 0.01, 0.55)
    place(out, pluck(rng, 293.66, 0.46, 0.5, 0.993, 0.2), 0.015, 0.62)
    return out


def make_select():
    """Selection tick: tiny brush/ink tap on papyrus (short and gentle)."""
    rng = np.random.default_rng(20261219_04)
    sec = 0.16
    out = np.zeros(int(SR * sec))
    place(out, tek(rng, 0.07, 1500.0, 4300.0, 0.014, 0.3), 0.0, 0.55)
    place(out, paper_sweep(rng, 0.12, 2800.0, 1500.0, "fall", 1.2), 0.0, 0.5)
    place(out, pluck(rng, 440.0, 0.14, 0.35, 0.985, 0.1), 0.0, 0.28)
    return out


def make_buy():
    """Purchase: stamp thud + coin ching cascade + warm D-A-D chime."""
    rng = np.random.default_rng(20261219_05)
    sec = 1.2
    out = np.zeros(int(SR * sec))
    # seal stamp
    place(out, doum(0.3, 118.0, 58.0, 0.9), 0.0, 0.85)
    slap = bandpass(rng.standard_normal(int(SR * 0.09)), 500.0, 2600.0) * np.exp(-t_axis(0.09) / 0.012)
    place(out, slap, 0.0, 0.5)
    # coins pouring into the purse
    for k, (f, dt, g) in enumerate([(2093.0, 0.075, 0.22), (2637.0, 0.115, 0.17), (3136.0, 0.15, 0.14), (2349.3, 0.19, 0.10), (3520.0, 0.225, 0.08)]):
        place(out, coin_ping(rng, f, 0.30, 0.085), dt, g)
    # warm chime tag: D5 -> A5 -> D6
    place(out, bell(587.33, 0.9, 0.38), 0.20, 0.24)
    place(out, bell(880.0, 0.85, 0.32), 0.26, 0.17)
    place(out, bell(1174.66, 0.75, 0.28), 0.33, 0.13)
    # a last small paper settle
    place(out, paper_sweep(rng, 0.24, 1800.0, 900.0, "swell", 1.3), 0.18, 0.22)
    return out


def make_tick():
    """One flying coin reaches the tally."""
    rng = np.random.default_rng(20261219_06)
    sec = 0.13
    out = np.zeros(int(SR * sec))
    place(out, coin_ping(rng, 2349.3, 0.12, 0.032), 0.0, 1.0)
    return out


def make_reroll():
    """Reroll: brush swirl, paper riffle, soft chime for the new offers."""
    rng = np.random.default_rng(20261219_07)
    sec = 0.95
    out = np.zeros(int(SR * sec))
    # swirl: two crossing sweeps with a soft tremolo
    sw1 = paper_sweep(rng, 0.42, 520.0, 2400.0, "swell", 1.6)
    sw2 = paper_sweep(rng, 0.36, 2300.0, 760.0, "swell", 1.6)
    t1 = t_axis(0.42)
    sw1 *= 0.65 + 0.35 * np.sin(2.0 * np.pi * 13.0 * t1)
    place(out, sw1, 0.0, 0.9)
    place(out, sw2, 0.16, 0.7)
    place(out, crackle(rng, 0.46, 34.0, 1300.0, 6000.0), 0.03, 0.55)
    place(out, pluck(rng, 440.0, 0.36, 0.62, 0.992, 0.2), 0.05, 0.34)   # A4 brush-off
    place(out, pluck(rng, 587.33, 0.32, 0.62, 0.992, 0.2), 0.13, 0.24)  # D5
    place(out, bell(880.0, 0.5, 0.22), 0.36, 0.16)
    return out


def make_deny():
    """Not enough coins: muted double knock + damped descending minor third (no bright highs)."""
    rng = np.random.default_rng(20261219_08)
    sec = 0.55
    out = np.zeros(int(SR * sec))
    knock = lowpass(tek(rng, 0.1, 620.0, 1500.0, 0.03, 0.9), 1800.0)
    place(out, knock, 0.0, 0.9)
    place(out, doum(0.2, 88.0, 56.0, 0.25), 0.0, 0.42)
    place(out, knock, 0.135, 0.62)
    place(out, lowpass(pluck(rng, 220.0, 0.34, 0.22, 0.985, 0.3), 1400.0), 0.02, 0.52)   # A3
    place(out, lowpass(pluck(rng, 174.61, 0.36, 0.18, 0.985, 0.3), 1100.0), 0.175, 0.42)  # F3
    return out


def make_exit():
    """Leave: paper fold/slide, low doum, fading breathy ney-like fall."""
    rng = np.random.default_rng(20261219_09)
    sec = 0.8
    out = np.zeros(int(SR * sec))
    place(out, paper_sweep(rng, 0.4, 2400.0, 620.0, "fall", 1.4), 0.0, 0.95)
    place(out, crackle(rng, 0.3, 20.0, 900.0, 4600.0), 0.02, 0.45)
    place(out, doum(0.3, 80.0, 46.0, 0.3), 0.05, 0.42)
    place(out, ney_breath(rng, 293.66, 0.5, 0.04, 0.2, 0.3), 0.06, 0.22)
    return out


CUES = [
    ("shop_open.wav", make_open, -3.0),
    ("shop_enter.wav", make_enter, -3.0),
    ("shop_card.wav", make_card, -5.0),
    ("shop_select.wav", make_select, -9.5),
    ("shop_buy.wav", make_buy, -2.5),
    ("shop_tick.wav", make_tick, -8.0),
    ("shop_reroll.wav", make_reroll, -3.5),
    ("shop_deny.wav", make_deny, -4.5),
    ("shop_exit.wav", make_exit, -3.5),
]


def main():
    out = sys.argv[1] if len(sys.argv) > 1 else OUT_DEFAULT
    os.makedirs(out, exist_ok=True)
    for name, fn, peak_db in CUES:
        x = fn()
        path = os.path.join(out, name)
        write_wav(path, x, peak_db)
        rms = float(np.sqrt(np.mean(x * x)))
        print("%-18s %5.2fs peak %5.1f dBFS rms %6.1f dB" % (name, len(x) / SR, peak_db, 20.0 * np.log10(max(rms, 1e-9))))


if __name__ == "__main__":
    main()
