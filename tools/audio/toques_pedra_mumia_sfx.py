"""Three genuinely distinct audio kits for stone (scale), red mummy, and blue fire mummy taps (Egistone, 2026-12-30).

Options:
  A  "Talhadeira e Granito" (paired with "Cunha de Pedreira"):
     - Stone: crisp chisel-on-granite strike + dropping granite body resonance + growing double internal cleave ("tác-crác") near break.
     - Mummy: hollow limestone sarcophagus thud + dry linen tear lengthening toward break.
     - Blue mummy final: hollow split blooming into blue-fire whoosh and crackle.
  B  "Cascalho e Escama" (paired with "Lascamento de Borda"):
     - Stone: brittle flake snap ("créc-tác") + 2-3 pebble bounces; pitch rises slightly as remaining stone mass shrinks.
     - Mummy: dry painted terracotta/plaster flaking + crisp wrap snap rising in pitch.
     - Blue mummy final: dry snap into sizzling blue flare.
  C  "Percussão de Rocha e Tambor Oco" (paired with "Mosaico Radial"):
     - Stone: deep percussive boulder thump (phone-audible 450-900 Hz body + sub punch) + radial crackle ("pác-trrrk") lengthening with wear.
     - Mummy: muffled hollow vessel knock + taut cord/stone groan rising in tension.
     - Blue mummy final: deep ignition boom + sweeping blue-flame roar.

Writes:
  docs/art-previews/toques-pedra-mumia-2026-12-29/timeline.json
  docs/art-previews/toques-pedra-mumia-2026-12-29/audio/opt_{a,b,c}_*.wav
  docs/art-previews/toques-pedra-mumia-2026-12-29/audio/opt_{a,b,c}_track.wav (frame-accurate sync to timeline.json)
  docs/art-previews/toques-pedra-mumia-2026-12-29/audio/metrics.json

Run: python tools/audio/toques_pedra_mumia_sfx.py
"""
import json
import os
import subprocess
import wave

import numpy as np
from scipy import signal

SR = 44100
FPS = 24
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(ROOT, "docs", "art-previews", "toques-pedra-mumia-2026-12-29")
AUDIO_DIR = os.path.join(OUT_DIR, "audio")
MUSIC_MP3 = os.path.join(ROOT, "assets", "audio", "ambience", "nile_mirage_day.mp3")
PEAK_TARGET = 0.84


# ---------------------------------------------------------------------------
# Shared 24 fps timeline (frames 0..807 -> 808 frames = 33.667 s)
# ---------------------------------------------------------------------------

def build_timeline():
    segments = [
        {"id": "pedra_10", "title": "PEDRA · 1 A 10 TOQUES", "start": 0, "end": 135},
        {"id": "mumia_5_e_azul", "title": "MÚMIA VERMELHA (1–5) E MÚMIA AZUL (CHAMAS)", "start": 136, "end": 289},
        {"id": "cinzel_6_3", "title": "CINZEL DO PEDREIRO · PEDRA 6 / MÚMIA 3", "start": 290, "end": 385},
        {"id": "rapidos", "title": "TOQUES RÁPIDOS SEGUIDOS (4 VARIAÇÕES)", "start": 386, "end": 489},
        {"id": "vizinhos_80px", "title": "TAMANHO REAL (~80 PX) ENTRE VIZINHOS", "start": 490, "end": 615},
        {"id": "audio_musica", "title": "SONS SOZINHOS E COM A MÚSICA DO JOGO", "start": 616, "end": 807},
    ]

    events = []

    def add(frame, seg, kind, hit, max_hits, var, broken=False, label="", music=False):
        events.append({
            "frame": int(frame),
            "t": round(frame / FPS, 5),
            "seg": seg,
            "kind": kind,        # "rock" | "mummy" | "blue"
            "hit": int(hit),
            "max_hits": int(max_hits),
            "frac": round(hit / max_hits, 4),
            "var": int(var),
            "broken": bool(broken),
            "label": label,
            "music": bool(music),
        })

    # Seg 1: Pedra 1..10 (hold 10f, taps 1..9 every 11f, break at 109 + 27f tail)
    for h in range(1, 11):
        f = 10 + (h - 1) * 11
        add(f, "pedra_10", "rock", h, 10, (h - 1) % 4, broken=(h == 10),
            label=f"PEDRA · TOQUE {h}/10" + (" (QUEBRA!)" if h == 10 else ""))

    # Seg 2a: Múmia vermelha 1..5 (offset 136, hold 10f, taps 1..4 every 12f, break at 194 + 26f tail)
    for h in range(1, 6):
        f = 136 + 10 + (h - 1) * 12
        add(f, "mumia_5_e_azul", "mummy", h, 5, (h - 1) % 4, broken=(h == 5),
            label=f"MÚMIA VERMELHA · TOQUE {h}/5" + (" (QUEBRA!)" if h == 5 else ""))

    # Seg 2b: Múmia azul em chamas (offset 220, starts at 2/5, hold 8f, taps 3, 4, 5)
    for i, h in enumerate((3, 4, 5)):
        f = 220 + 8 + i * 12
        add(f, "mumia_5_e_azul", "blue", h, 5, (h + 1) % 4, broken=(h == 5),
            label=f"MÚMIA AZUL · TOQUE {h}/5" + (" (CHAMAS!)" if h == 5 else ""))

    # Seg 3: Cinzel do Pedreiro (offset 290: Pedra 6 toques + Múmia 3 toques lado a lado)
    for i, h in enumerate(range(1, 7)):
        f = 298 + i * 12
        add(f, "cinzel_6_3", "rock", h, 6, i % 4, broken=(h == 6),
            label=f"CINZEL · PEDRA {h}/6" + (" (QUEBRA!)" if h == 6 else ""))
    for i, h in enumerate(range(1, 4)):
        f = 304 + i * 24
        add(f, "cinzel_6_3", "mummy", h, 3, (i + 1) % 4, broken=(h == 3),
            label=f"CINZEL · MÚMIA {h}/3" + (" (QUEBRA!)" if h == 3 else ""))

    # Seg 4: Toques rápidos (offset 386, 4f apart = 6 taps/s)
    for i, h in enumerate(range(1, 11)):
        f = 390 + i * 4
        add(f, "rapidos", "rock", h, 10, i % 4, broken=(h == 10),
            label=f"RÁPIDO · PEDRA {h}/10" + (" (QUEBRA!)" if h == 10 else ""))
    for i, h in enumerate(range(1, 6)):
        f = 448 + i * 4
        add(f, "rapidos", "mummy", h, 5, (i + 2) % 4, broken=(h == 5),
            label=f"RÁPIDO · MÚMIA {h}/5" + (" (QUEBRA!)" if h == 5 else ""))

    # Seg 5: Tamanho real (~80 px) entre vizinhos (offset 490)
    for i, h in enumerate(range(1, 11)):
        f = 496 + i * 6
        add(f, "vizinhos_80px", "rock", h, 10, i % 4, broken=(h == 10),
            label=f"80 PX · PEDRA {h}/10" + (" (QUEBRA!)" if h == 10 else ""))
    for i, h in enumerate(range(1, 6)):
        f = 566 + i * 8
        add(f, "vizinhos_80px", "mummy", h, 5, (i + 1) % 4, broken=(h == 5),
            label=f"80 PX · MÚMIA {h}/5" + (" (QUEBRA!)" if h == 5 else ""))

    # Seg 6: Sons sozinhos (616..711 = 4.0 s) e com música (712..807 = 4.0 s)
    aud_rel = [
        (0.18, "rock", 1, 10, 0, False, "PEDRA 1/10"),
        (0.54, "rock", 5, 10, 1, False, "PEDRA 5/10"),
        (0.90, "rock", 9, 10, 2, False, "PEDRA 9/10"),
        (1.26, "rock", 10, 10, 3, True, "PEDRA QUEBRA"),
        (2.08, "mummy", 1, 5, 0, False, "MÚMIA 1/5"),
        (2.44, "mummy", 4, 5, 1, False, "MÚMIA 4/5"),
        (2.80, "mummy", 5, 5, 2, True, "MÚMIA QUEBRA"),
        (3.34, "blue", 5, 5, 3, True, "MÚMIA AZUL CHAMAS"),
    ]
    for sec, kind, hit, mx, var, brk, lbl in aud_rel:
        f_solo = 616 + int(round(sec * FPS))
        add(f_solo, "audio_musica", kind, hit, mx, var, broken=brk, label=f"SOZINHO · {lbl}", music=False)
        f_mus = 712 + int(round(sec * FPS))
        add(f_mus, "audio_musica", kind, hit, mx, var, broken=brk, label=f"COM MÚSICA · {lbl}", music=True)

    events.sort(key=lambda e: (e["frame"], e["kind"]))
    return {
        "fps": FPS,
        "sr": SR,
        "total_frames": 808,
        "duration_s": round(808 / FPS, 5),
        "segments": segments,
        "music_start_frame": 712,
        "music_end_frame": 808,
        "events": events,
    }


# ---------------------------------------------------------------------------
# DSP helpers
# ---------------------------------------------------------------------------

def n_of(sec):
    return max(1, int(round(SR * sec)))


def normalize(x, peak=1.0):
    m = float(np.max(np.abs(x)))
    return x * (peak / m) if m > 1e-12 else x


def bp(x, lo, hi, order=2):
    hi = min(SR * 0.45, max(lo + 40.0, hi))
    lo = max(35.0, lo)
    return signal.sosfilt(signal.butter(order, [lo, hi], btype="bandpass", fs=SR, output="sos"), x)


def lp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, min(SR * 0.45, max(40.0, fc)), btype="lowpass", fs=SR, output="sos"), x)


def hp(x, fc, order=2):
    return signal.sosfilt(signal.butter(order, min(SR * 0.40, max(25.0, fc)), btype="highpass", fs=SR, output="sos"), x)


def sat(x, drive=1.25):
    m = float(np.max(np.abs(x)))
    if m < 1e-12:
        return x
    return (np.tanh(x / m * drive) / np.tanh(drive)) * m


def env_ad(n, attack_s, tau_s, hold_s=0.0):
    t = np.arange(n) / SR
    a = 1.0 - np.exp(-t / max(attack_s, 1e-4))
    d = np.exp(-np.maximum(0.0, t - hold_s) / max(tau_s, 1e-4))
    return a * d


def fade_edges(x, fin=0.0012, fout=0.025):
    x = x.copy()
    ni = min(len(x), max(1, int(fin * SR)))
    no = min(len(x), max(1, int(fout * SR)))
    x[:ni] *= 0.5 - 0.5 * np.cos(np.linspace(0.0, np.pi, ni))
    x[-no:] *= 0.5 + 0.5 * np.cos(np.linspace(0.0, np.pi, no))
    return x


def add_at(dst, src, at_s, gain=1.0):
    i0 = int(round(at_s * SR))
    if i0 < 0:
        src = src[-i0:]
        i0 = 0
    if i0 >= len(dst) or len(src) == 0:
        return
    n = min(len(src), len(dst) - i0)
    dst[i0:i0 + n] += src[:n] * gain


def thud(sec, f0, f1, tau, amp=1.0, attack=0.0015):
    t = np.arange(n_of(sec)) / SR
    f = f1 + (f0 - f1) * np.exp(-t / max(0.008, tau * 0.65))
    ph = 2.0 * np.pi * np.cumsum(f) / SR
    return np.sin(ph) * amp * env_ad(len(t), attack, tau)


def noise_burst(rng, sec, lo, hi, tau, attack=0.0008, hold=0.0, amp=1.0):
    n = n_of(sec)
    x = bp(rng.standard_normal(n), lo, hi, order=2)
    return normalize(x, 1.0) * amp * env_ad(n, attack, tau, hold)


def modal_ping(rng, sec, freqs, taus, amps, attack=0.0006):
    n = n_of(sec)
    t = np.arange(n) / SR
    out = np.zeros(n)
    for f, tau, a in zip(freqs, taus, amps):
        ph = rng.uniform(0.0, 2.0 * np.pi)
        det = f * (1.0 + rng.uniform(-0.015, 0.015))
        out += a * np.sin(2.0 * np.pi * det * t + ph) * env_ad(n, attack, tau)
    return out


def grains(rng, total_s, count, t0, t1, lo, hi, decay_ms=(3.5, 11.0), amp_pow=1.35):
    n = n_of(total_s)
    out = np.zeros(n)
    for _ in range(count):
        u = rng.uniform(0.0, 1.0) ** 1.15
        at = t0 + (t1 - t0) * u
        fc = rng.uniform(lo, hi)
        tau = rng.uniform(decay_ms[0], decay_ms[1]) / 1000.0
        ln = min(n_of(tau * 6.5), n_of(0.085))
        e = env_ad(ln, rng.uniform(0.0003, 0.0010), tau)
        x = bp(rng.standard_normal(ln), max(160.0, fc * 0.58), min(SR * 0.45, fc * 1.75))
        a = (1.0 - 0.65 * u) ** amp_pow * rng.uniform(0.55, 1.0)
        add_at(out, normalize(x, 1.0) * e * a, at)
    return out


def mobile_polish(x, drive=1.18, peak=PEAK_TARGET):
    """High-pass sub-mud, keep phone-speaker clarity (350 Hz - 4.2 kHz), soft-saturate, normalize."""
    y = hp(x, 85.0, order=2)
    y = y + 0.20 * bp(y, 450.0, 2800.0, order=2)
    y = sat(y, drive=drive)
    return normalize(fade_edges(y, 0.0008, 0.022), peak)


def blue_flame_bloom(rng, sec=0.95, intensity=1.0, center_shift=1.0):
    """Shared blue-fire disintegration layer: ignition rush + sweeping whoosh + crisp cyan ember crackles."""
    n = n_of(sec)
    t = np.arange(n) / SR
    out = np.zeros(n)
    # ignition thump + rush
    add_at(out, thud(0.24, 155.0, 56.0, 0.095, 0.58 * intensity, 0.003), 0.0)
    # rising then falling resonant fire roar (sweeping band)
    w_raw = rng.standard_normal(n)
    b_lo = bp(w_raw, 220.0 * center_shift, 780.0 * center_shift)
    b_mid = bp(w_raw, 650.0 * center_shift, 2200.0 * center_shift)
    b_hi = bp(w_raw, 1800.0 * center_shift, 5200.0 * center_shift)
    e_lo = np.exp(-np.maximum(0.0, t - 0.06) / 0.28) * (1.0 - np.exp(-t / 0.015))
    e_mid = np.exp(-np.maximum(0.0, t - 0.09) / 0.22) * (1.0 - np.exp(-t / 0.025))
    e_hi = np.exp(-np.maximum(0.0, t - 0.04) / 0.16) * (1.0 - np.exp(-t / 0.010))
    # organic flame flutter
    flut = 0.78 + 0.22 * np.sin(2.0 * np.pi * (17.0 * t + 0.4 * np.sin(2.0 * np.pi * 4.5 * t)))
    out += (normalize(b_lo, 0.60) * e_lo + normalize(b_mid, 0.55) * e_mid + normalize(b_hi, 0.34) * e_hi) * flut * intensity
    # shimmering ethereal blue harmonic (soft breathy tone)
    out += modal_ping(rng, sec, [520.0 * center_shift, 785.0 * center_shift, 1170.0 * center_shift],
                      [0.24, 0.19, 0.13], [0.10, 0.07, 0.04], attack=0.015) * intensity
    # crisp flame crackles / pops
    add_at(out, grains(rng, sec, 24, 0.04, sec - 0.08, 1900.0, 5600.0, decay_ms=(2.2, 6.5), amp_pow=1.1), 0.0, 0.58 * intensity)
    return out


# ---------------------------------------------------------------------------
# Option A: "Talhadeira e Granito" (Quarry Wedge Splitting)
# ---------------------------------------------------------------------------

def synth_a_rock_tap(rng, frac, var):
    f = float(np.clip(frac, 0.05, 0.98))
    p = 1.0 + (var - 1.5) * 0.048
    n = n_of(0.30 + 0.10 * f)
    x = np.zeros(n)
    # Metallic chisel transient striking dense granite (audibly distinct from shatter!)
    add_at(x, modal_ping(rng, 0.11, [1180 * p, 1940 * p, 3120 * p],
                         [0.016, 0.011, 0.008], [0.36, 0.25, 0.14], 0.0004), 0.0)
    # Solid granite body resonance: drops slightly in pitch as the rift deepens
    f0 = (210.0 - 52.0 * f) * p
    f1 = (98.0 - 24.0 * f) * p
    add_at(x, thud(0.18, f0, f1, 0.045 + 0.025 * f, 0.72 + 0.20 * f), 0.0)
    add_at(x, noise_burst(rng, 0.09, 550.0 * p, 3400.0 * p, 0.016 + 0.008 * f, 0.0004, amp=0.58), 0.0)
    # Growing double internal cleave ("tác-crác") past 35%
    if f > 0.28:
        delay = 0.042 - 0.010 * f + rng.uniform(-0.006, 0.006)
        g = 0.30 + 0.52 * f
        add_at(x, noise_burst(rng, 0.10, 820.0 * p, 4200.0 * p, 0.022 + 0.016 * f, 0.0005, amp=g), delay)
        add_at(x, grains(rng, 0.16, int(3 + 8 * f), 0.01, 0.12, 950.0, 3600.0, (3.0, 8.5)), delay, 0.35 + 0.35 * f)
    # Loud pre-break groan past 75%
    if f >= 0.72:
        add_at(x, noise_burst(rng, 0.18, 290.0 * p, 1250.0 * p, 0.065, 0.005, amp=0.40 * f), 0.06)
    return mobile_polish(x, drive=1.22, peak=0.68 + 0.16 * f)


def synth_a_rock_break(rng):
    x = np.zeros(n_of(0.95))
    # Chisel ring + deep quarry split + twin heavy slabs slamming apart
    add_at(x, modal_ping(rng, 0.16, [1060, 1780, 2850], [0.024, 0.016, 0.010], [0.34, 0.22, 0.14]), 0.0)
    add_at(x, thud(0.36, 165.0, 48.0, 0.11, 1.0), 0.0)
    add_at(x, noise_burst(rng, 0.28, 380.0, 4200.0, 0.036, 0.0005, amp=0.95), 0.0)
    add_at(x, thud(0.28, 120.0, 44.0, 0.085, 0.80), 0.075)
    add_at(x, noise_burst(rng, 0.22, 280.0, 3100.0, 0.045, 0.0008, amp=0.72), 0.075)
    add_at(x, grains(rng, 0.78, 22, 0.08, 0.70, 520.0, 2900.0, (5.0, 14.0), 1.25), 0.0, 0.75)
    return mobile_polish(x, drive=1.28, peak=PEAK_TARGET)


def synth_a_mummy_tap(rng, frac, var):
    f = float(np.clip(frac, 0.1, 0.95))
    p = 1.0 + (var - 1.5) * 0.052
    x = np.zeros(n_of(0.32 + 0.10 * f))
    # Hollow sarcophagus limestone knock (distinct woody-hollow box resonance)
    add_at(x, modal_ping(rng, 0.15, [285 * p, 445 * p, 710 * p], [0.040, 0.028, 0.016], [0.58, 0.34, 0.16]), 0.0)
    add_at(x, thud(0.16, (170 - 30 * f) * p, (76 - 12 * f) * p, 0.042, 0.55), 0.0)
    # Dry linen/bandage tear lengthening toward final tap
    tear_d = 0.055 + 0.12 * f
    add_at(x, noise_burst(rng, tear_d + 0.06, 1300.0 * p, 4100.0 * p, tear_d * 0.55, 0.004, hold=tear_d * 0.22, amp=0.38 + 0.42 * f), 0.018)
    if f > 0.45:
        add_at(x, noise_burst(rng, 0.12, 620.0 * p, 2400.0 * p, 0.032, 0.001, amp=0.42 * f), 0.065)
    return mobile_polish(x, drive=1.18, peak=0.66 + 0.16 * f)


def synth_a_mummy_break(rng):
    x = np.zeros(n_of(0.92))
    add_at(x, modal_ping(rng, 0.22, [255, 410, 680], [0.065, 0.045, 0.025], [0.52, 0.30, 0.14]), 0.0)
    add_at(x, thud(0.32, 138.0, 50.0, 0.10, 0.88), 0.0)
    add_at(x, noise_burst(rng, 0.32, 1100.0, 4400.0, 0.095, 0.002, hold=0.04, amp=0.78), 0.015)
    add_at(x, noise_burst(rng, 0.20, 420.0, 2600.0, 0.048, 0.001, amp=0.65), 0.09)
    add_at(x, grains(rng, 0.68, 16, 0.10, 0.62, 600.0, 2700.0, (5.0, 12.0)), 0.0, 0.62)
    return mobile_polish(x, drive=1.24, peak=PEAK_TARGET)


def synth_a_blue_break(rng):
    x = np.zeros(n_of(1.12))
    add_at(x, modal_ping(rng, 0.20, [265, 430, 720], [0.055, 0.036, 0.020], [0.46, 0.28, 0.14]), 0.0)
    add_at(x, noise_burst(rng, 0.22, 1100.0, 4200.0, 0.055, 0.001, amp=0.62), 0.0)
    add_at(x, blue_flame_bloom(rng, 1.05, intensity=1.08, center_shift=0.95), 0.03, 0.92)
    return mobile_polish(x, drive=1.22, peak=PEAK_TARGET)


# ---------------------------------------------------------------------------
# Option B: "Cascalho e Escama" (Edge Spalling & Flaking)
# ---------------------------------------------------------------------------

def synth_b_rock_tap(rng, frac, var):
    f = float(np.clip(frac, 0.05, 0.98))
    p = 1.0 + (var - 1.5) * 0.055
    mass_pitch = 1.0 + 0.42 * f   # smaller remaining core -> higher crispness/pitch!
    x = np.zeros(n_of(0.32))
    # Brittle flake snap ("créc-tác")
    add_at(x, noise_burst(rng, 0.055, 1100.0 * mass_pitch * p, 5200.0 * p, 0.009, 0.0003, amp=0.92), 0.0)
    add_at(x, modal_ping(rng, 0.085, [680 * mass_pitch * p, 1420 * mass_pitch * p],
                         [0.015, 0.009], [0.42, 0.30], 0.0003), 0.0)
    add_at(x, thud(0.11, 240.0 * mass_pitch * p, 120.0 * mass_pitch * p, 0.025, 0.42), 0.0)
    # 2-3 crisp falling pebble bounces ("tic..tic.")
    nb = 2 if f < 0.55 else 3
    for i in range(nb):
        at = 0.068 + i * rng.uniform(0.048, 0.068)
        fc = rng.uniform(1400.0, 2900.0) * (1.0 + 0.12 * i) * p
        add_at(x, noise_burst(rng, 0.032, fc * 0.65, fc * 1.45, 0.0045, 0.0003, amp=0.38 * (0.72 ** i)), at)
    return mobile_polish(x, drive=1.15, peak=0.68 + 0.16 * f)


def synth_b_rock_break(rng):
    x = np.zeros(n_of(0.95))
    # Cascade of flaking snaps collapsing into gravel clatter
    for i, at in enumerate((0.0, 0.035, 0.072)):
        add_at(x, noise_burst(rng, 0.09, 850 + i * 260, 4800, 0.018, 0.0003, amp=0.88 - 0.12 * i), at)
    add_at(x, thud(0.26, 210.0, 74.0, 0.075, 0.85), 0.01)
    add_at(x, grains(rng, 0.88, 30, 0.05, 0.80, 900.0, 4400.0, (3.2, 10.0), 1.05), 0.0, 0.90)
    return mobile_polish(x, drive=1.22, peak=PEAK_TARGET)


def synth_b_mummy_tap(rng, frac, var):
    f = float(np.clip(frac, 0.1, 0.95))
    p = 1.0 + (var - 1.5) * 0.058
    mp = 1.0 + 0.36 * f
    x = np.zeros(n_of(0.32))
    # Dry painted plaster/terracotta flake pop + crisp dry cloth snap
    add_at(x, modal_ping(rng, 0.10, [520 * mp * p, 980 * mp * p, 1780 * mp * p],
                         [0.022, 0.014, 0.008], [0.46, 0.32, 0.20], 0.0004), 0.0)
    add_at(x, noise_burst(rng, 0.085, 1650.0 * p, 4900.0 * p, 0.016, 0.0005, amp=0.65), 0.004)
    # Tiny plaster chips scattering
    for i in range(2):
        at = 0.075 + i * 0.058 + rng.uniform(-0.008, 0.008)
        add_at(x, noise_burst(rng, 0.036, 1200.0 * mp, 3500.0 * mp, 0.0055, 0.0004, amp=0.34 * (0.7 ** i)), at)
    return mobile_polish(x, drive=1.15, peak=0.66 + 0.16 * f)


def synth_b_mummy_break(rng):
    x = np.zeros(n_of(0.90))
    add_at(x, thud(0.24, 185.0, 68.0, 0.068, 0.78), 0.0)
    for at, fc in ((0.0, 1400), (0.045, 1950), (0.095, 1200)):
        add_at(x, noise_burst(rng, 0.11, fc * 0.7, min(5400, fc * 2.2), 0.020, 0.0005, amp=0.72), at)
    add_at(x, modal_ping(rng, 0.16, [480, 910, 1580], [0.04, 0.026, 0.014], [0.35, 0.24, 0.16]), 0.0)
    add_at(x, grains(rng, 0.74, 22, 0.06, 0.68, 1000.0, 3900.0, (3.5, 9.5)), 0.0, 0.76)
    return mobile_polish(x, drive=1.20, peak=PEAK_TARGET)


def synth_b_blue_break(rng):
    x = np.zeros(n_of(1.10))
    add_at(x, noise_burst(rng, 0.09, 1500.0, 5000.0, 0.016, 0.0004, amp=0.72), 0.0)
    add_at(x, modal_ping(rng, 0.12, [580, 1140], [0.026, 0.014], [0.35, 0.22]), 0.0)
    add_at(x, blue_flame_bloom(rng, 1.02, intensity=1.10, center_shift=1.18), 0.02, 0.96)
    return mobile_polish(x, drive=1.22, peak=PEAK_TARGET)


# ---------------------------------------------------------------------------
# Option C: "Percussão de Rocha e Tambor Oco" (Radial Shatter Web)
# ---------------------------------------------------------------------------

def synth_c_rock_tap(rng, frac, var):
    f = float(np.clip(frac, 0.05, 0.98))
    p = 1.0 + (var - 1.5) * 0.042
    x = np.zeros(n_of(0.36 + 0.14 * f))
    # Deep percussive boulder thump (phone-audible 450-850 Hz body + tight low punch)
    add_at(x, thud(0.22, (195 - 35 * f) * p, (68 - 10 * f) * p, 0.068, 0.92), 0.0)
    add_at(x, modal_ping(rng, 0.18, [340 * p, 560 * p, 840 * p],
                         [0.036, 0.024, 0.014], [0.40, 0.28, 0.16]), 0.0)
    add_at(x, noise_burst(rng, 0.075, 420.0 * p, 2600.0 * p, 0.014, 0.0004, amp=0.62), 0.0)
    # Propagating radial crackle web ("pác-trrrk"), getting longer and busier near 100%
    dur = 0.08 + 0.22 * f
    cnt = int(4 + 14 * f)
    add_at(x, grains(rng, dur + 0.04, cnt, 0.018, dur, 1100.0, 4200.0, (2.4, 6.2), 0.85), 0.022, 0.34 + 0.56 * f)
    return mobile_polish(x, drive=1.26, peak=0.70 + 0.14 * f)


def synth_c_rock_break(rng):
    x = np.zeros(n_of(1.05))
    # Two-stage boulder shatter jolt (big percussion boom + starburst crackle + heavy rubble)
    add_at(x, thud(0.42, 160.0, 44.0, 0.14, 1.0), 0.0)
    add_at(x, modal_ping(rng, 0.28, [310, 520, 790], [0.075, 0.048, 0.028], [0.42, 0.30, 0.16]), 0.0)
    add_at(x, noise_burst(rng, 0.24, 320.0, 3800.0, 0.032, 0.0005, amp=0.92), 0.0)
    # Stage 2 radial collapse
    add_at(x, thud(0.32, 128.0, 40.0, 0.10, 0.85), 0.095)
    add_at(x, noise_burst(rng, 0.28, 480.0, 4600.0, 0.048, 0.0008, amp=0.82), 0.095)
    add_at(x, grains(rng, 0.88, 28, 0.04, 0.82, 580.0, 3500.0, (3.8, 12.0), 1.15), 0.0, 0.80)
    return mobile_polish(x, drive=1.32, peak=PEAK_TARGET)


def synth_c_mummy_tap(rng, frac, var):
    f = float(np.clip(frac, 0.1, 0.95))
    p = 1.0 + (var - 1.5) * 0.046
    x = np.zeros(n_of(0.38))
    # Muffled hollow vessel drum knock
    add_at(x, thud(0.22, (152 + 28 * f) * p, (72 + 16 * f) * p, 0.078, 0.80), 0.0)
    add_at(x, modal_ping(rng, 0.20, [215 * p, 390 * p, 625 * p],
                         [0.058, 0.040, 0.022], [0.54, 0.30, 0.14]), 0.0)
    # Taut cord/stone groan rising in tension as the starburst opens
    t = np.arange(n_of(0.18 + 0.10 * f)) / SR
    fg = (190.0 + 185.0 * f) * p * (1.0 + 0.16 * (t / max(t[-1], 1e-3)))
    groan = np.sin(2.0 * np.pi * np.cumsum(fg) / SR) * np.exp(-t / (0.06 + 0.06 * f)) * (1.0 - np.exp(-t / 0.008))
    add_at(x, bp(groan, 240.0, 1400.0) * (0.28 + 0.34 * f), 0.025)
    add_at(x, grains(rng, 0.22, int(3 + 8 * f), 0.02, 0.18, 900.0, 3200.0, (2.6, 7.0)), 0.02, 0.32 + 0.34 * f)
    return mobile_polish(x, drive=1.24, peak=0.68 + 0.14 * f)


def synth_c_mummy_break(rng):
    x = np.zeros(n_of(1.00))
    add_at(x, thud(0.38, 148.0, 48.0, 0.13, 0.94), 0.0)
    add_at(x, modal_ping(rng, 0.26, [205, 365, 610], [0.08, 0.055, 0.028], [0.50, 0.28, 0.14]), 0.0)
    add_at(x, noise_burst(rng, 0.24, 520.0, 3800.0, 0.055, 0.001, amp=0.78), 0.0)
    add_at(x, thud(0.28, 118.0, 42.0, 0.095, 0.72), 0.095)
    add_at(x, grains(rng, 0.78, 22, 0.04, 0.72, 650.0, 3200.0, (4.0, 11.0)), 0.0, 0.70)
    return mobile_polish(x, drive=1.28, peak=PEAK_TARGET)


def synth_c_blue_break(rng):
    x = np.zeros(n_of(1.18))
    add_at(x, thud(0.45, 138.0, 40.0, 0.16, 0.96), 0.0)
    add_at(x, noise_burst(rng, 0.18, 420.0, 3400.0, 0.040, 0.0008, amp=0.68), 0.0)
    add_at(x, blue_flame_bloom(rng, 1.12, intensity=1.18, center_shift=0.86), 0.015, 0.98)
    return mobile_polish(x, drive=1.26, peak=PEAK_TARGET)


BUILDERS = {
    "a": {
        "name": "Talhadeira e Granito",
        "rock_tap": synth_a_rock_tap,
        "rock_break": synth_a_rock_break,
        "mummy_tap": synth_a_mummy_tap,
        "mummy_break": synth_a_mummy_break,
        "blue_break": synth_a_blue_break,
    },
    "b": {
        "name": "Cascalho e Escama",
        "rock_tap": synth_b_rock_tap,
        "rock_break": synth_b_rock_break,
        "mummy_tap": synth_b_mummy_tap,
        "mummy_break": synth_b_mummy_break,
        "blue_break": synth_b_blue_break,
    },
    "c": {
        "name": "Percussão de Rocha e Tambor Oco",
        "rock_tap": synth_c_rock_tap,
        "rock_break": synth_c_rock_break,
        "mummy_tap": synth_c_mummy_tap,
        "mummy_break": synth_c_mummy_break,
        "blue_break": synth_c_blue_break,
    },
}


# ---------------------------------------------------------------------------
# IO + music loading + metrics
# ---------------------------------------------------------------------------

def write_wav(path, x):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    x = np.clip(np.asarray(x, dtype=np.float64), -1.0, 1.0)
    data = np.round(x * 32767.0).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(SR)
        w.writeframes(data.tobytes())


def load_music_mono(sec):
    tmp = os.path.join(AUDIO_DIR, "_tmp_music.wav")
    os.makedirs(AUDIO_DIR, exist_ok=True)
    subprocess.run([
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-ss", "8.0", "-t", f"{sec + 0.5:.3f}",
        "-i", MUSIC_MP3, "-ac", "1", "-ar", str(SR), "-sample_fmt", "s16", tmp,
    ], check=True)
    with wave.open(tmp, "rb") as w:
        raw = w.readframes(w.getnframes())
    os.remove(tmp)
    x = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
    n = n_of(sec)
    if len(x) < n:
        x = np.pad(x, (0, n - len(x)))
    return x[:n]


def metrics(x):
    peak = float(np.max(np.abs(x)))
    rms = float(np.sqrt(np.mean(x * x) + 1e-18))
    crest = peak / rms if rms > 1e-12 else 0.0
    mag = np.abs(np.fft.rfft(x * np.hanning(len(x)))) + 1e-12
    freqs = np.fft.rfftfreq(len(x), 1.0 / SR)
    centroid = float(np.sum(freqs * mag * mag) / np.sum(mag * mag))
    clips = int(np.sum(np.abs(x) >= 0.999))
    return {
        "dur_s": round(len(x) / SR, 3),
        "peak": round(peak, 3),
        "rms": round(rms, 4),
        "crest": round(crest, 2),
        "centroid_hz": round(centroid, 1),
        "clips": clips,
    }


def make_event_sound(opt, kind, frac, var, broken, seed_base):
    rng = np.random.default_rng(seed_base)
    b = BUILDERS[opt]
    if kind == "rock":
        return b["rock_break"](rng) if broken else b["rock_tap"](rng, frac, var)
    if kind == "mummy":
        return b["mummy_break"](rng) if broken else b["mummy_tap"](rng, frac, var)
    if kind == "blue":
        return b["blue_break"](rng) if broken else b["mummy_tap"](rng, frac, var)
    raise ValueError(kind)


def main():
    os.makedirs(AUDIO_DIR, exist_ok=True)
    tl = build_timeline()
    with open(os.path.join(OUT_DIR, "timeline.json"), "w", encoding="utf-8") as f:
        json.dump(tl, f, ensure_ascii=False, indent=2)

    music_full = load_music_mono(4.5)
    # Level music to ~ -10 dB relative to SFX peak (~0.26 peak with soft fades)
    music_4s = normalize(music_full[:n_of(4.0)], 0.27)
    fi = n_of(0.12)
    fo = n_of(0.25)
    music_4s[:fi] *= np.linspace(0.0, 1.0, fi)
    music_4s[-fo:] *= np.linspace(1.0, 0.0, fo)

    report = {}
    for opt_i, opt in enumerate(("a", "b", "c")):
        rep = {"name": BUILDERS[opt]["name"], "files": {}}
        base_seed = 1000 * (opt_i + 1)

        # Standalone audition WAVs
        standalone = {
            "rock_early": make_event_sound(opt, "rock", 0.1, 0, False, base_seed + 11),
            "rock_mid": make_event_sound(opt, "rock", 0.5, 1, False, base_seed + 15),
            "rock_late": make_event_sound(opt, "rock", 0.9, 2, False, base_seed + 19),
            "rock_break": make_event_sound(opt, "rock", 1.0, 3, True, base_seed + 20),
            "mummy_early": make_event_sound(opt, "mummy", 0.2, 0, False, base_seed + 31),
            "mummy_late": make_event_sound(opt, "mummy", 0.8, 2, False, base_seed + 34),
            "mummy_break": make_event_sound(opt, "mummy", 1.0, 3, True, base_seed + 35),
            "blue_break": make_event_sound(opt, "blue", 1.0, 3, True, base_seed + 50),
        }

        # Stone 10-tap sequence
        rseq = np.zeros(n_of(10 * 0.42 + 0.95))
        for h in range(1, 11):
            s = make_event_sound(opt, "rock", h / 10.0, (h - 1) % 4, h == 10, base_seed + 100 + h)
            add_at(rseq, s, 0.10 + (h - 1) * 0.42)
        standalone["rock_seq10"] = normalize(rseq, PEAK_TARGET)

        # Mummy 5-tap sequence
        mseq = np.zeros(n_of(5 * 0.46 + 0.92))
        for h in range(1, 6):
            s = make_event_sound(opt, "mummy", h / 5.0, (h - 1) % 4, h == 5, base_seed + 200 + h)
            add_at(mseq, s, 0.10 + (h - 1) * 0.46)
        standalone["mummy_seq5"] = normalize(mseq, PEAK_TARGET)

        # Mix with music (4 s solo + 4 s over game music)
        mix8 = np.zeros(n_of(8.0))
        add_at(mix8, music_4s, 4.0)
        seg6_events = [e for e in tl["events"] if e["seg"] == "audio_musica"]
        for k, ev in enumerate(seg6_events):
            s = make_event_sound(opt, ev["kind"], ev["frac"], ev["var"], ev["broken"], base_seed + 300 + k)
            add_at(mix8, s, ev["t"] - (616 / FPS))
        standalone["mix_music"] = np.clip(mix8, -0.96, 0.96)

        for key, wav in standalone.items():
            p = os.path.join(AUDIO_DIR, f"opt_{opt}_{key}.wav")
            write_wav(p, wav)
            rep["files"][key] = metrics(wav)

        # Full synchronized video track
        track = np.zeros(n_of(tl["duration_s"] + 0.05))
        # Mix game music cleanly in segment 6 second half (frames 712..807)
        t_mus = tl["music_start_frame"] / FPS
        add_at(track, music_4s, t_mus)
        for idx, ev in enumerate(tl["events"]):
            s = make_event_sound(opt, ev["kind"], ev["frac"], ev["var"], ev["broken"], base_seed + 500 + idx)
            # In segment 4 rapid taps, soften tails slightly (0.86) so rapid bursts stay punchy without stacking distortion
            g = 0.84 if (ev["seg"] == "rapidos" and not ev["broken"]) else 0.94
            add_at(track, s, ev["t"], g)
        peak = float(np.max(np.abs(track)))
        if peak > 0.92:
            track *= 0.92 / peak
        track = track[:n_of(tl["duration_s"])]
        write_wav(os.path.join(AUDIO_DIR, f"opt_{opt}_track.wav"), track)
        rep["track"] = metrics(track)
        report[opt] = rep
        print(f"[OPT {opt.upper()}] {rep['name']} | rock early->{rep['files']['rock_early']['centroid_hz']}Hz "
              f"late->{rep['files']['rock_late']['centroid_hz']}Hz break->{rep['files']['rock_break']['centroid_hz']}Hz "
              f"| mummy early->{rep['files']['mummy_early']['centroid_hz']}Hz break->{rep['files']['mummy_break']['centroid_hz']}Hz "
              f"| blue->{rep['files']['blue_break']['centroid_hz']}Hz | track clips={rep['track']['clips']} rms={rep['track']['rms']}")

    with open(os.path.join(AUDIO_DIR, "metrics.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, ensure_ascii=False, indent=2)
    print(f"OK timeline ({tl['total_frames']} frames, {tl['duration_s']}s) + {3 * (len(standalone) + 1)} WAVs -> {AUDIO_DIR}")


if __name__ == "__main__":
    main()
