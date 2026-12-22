"""Three audition options for each of the four screen transitions and the 3-second start countdown (Egistone, 2026-12-22).

Creator (docs/decisions.md §23):
  - All four transitions enter the game: Travessia (base), Canto da areia, Pente de tinta, Mil sois.
  - 3 sound options per transition + 3 sound options for the 3-second countdown (3 · 2 · 1) before picking what enters the game.

Synthesized from scratch (no external samples), 44.1 kHz mono 16-bit WAV, normalized peak 0.85.
Writes: docs/art-previews/transicoes-sons-2026-12-22/audio/{group}_{a,b,c}.wav and metrics.json.
Run: python tools/audio/transitions_sfx.py
"""
import json
import os
import sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from seal_sfx import SR, ROOT, add_at, analyze, bp, env_ad, fade_edges, hp, lp, n_of, normalize, sat, thud, write_wav

OUT = os.path.join(ROOT, "docs", "art-previews", "transicoes-sons-2026-12-22", "audio")

GROUPS = [
    ("travessia", "Travessia (base)", [
        ("a", "Pena e Areia", "Bico de pena riscando papel em hachura, varrido por um vento baixo de duna que abre um acorde solar morno."),
        ("b", "Vento do Deserto", "Rajada mais funda sobre as cristas das dunas, grãos soltos chiando de leve e pouso macio em arenito."),
        ("c", "Pergaminho Seco", "Painel dobrando como folha grossa, traços rápidos de pena travando a gravura e fechamento arejado."),
    ]),
    ("areia", "Canto da areia", [
        ("a", "Placa de Chladni", "Harmônico metálico puro subindo com o chiado fino dos grãos até assentar nas linhas paradas."),
        ("b", "Duna que Canta", "Ronco grave das dunas (estilo Bagnold) somado ao farfalhar granular da areia deslizando."),
        ("c", "Grãos de Ouro", "Cascata cristalina de grãos varrendo da esquerda à direita e morrendo em sopro arenoso."),
    ]),
    ("tinta", "Pente de tinta", [
        ("a", "Água e Pente", "Redemoinho macio na água com bolhas pequenas, deslize contínuo do pente e gota clara no fecho."),
        ("b", "Bandeja de Ebru", "Banho mais denso e aveludado, ondas lentas de tinta espessa e dois estalos mornos de gota de óleo."),
        ("c", "Gotas em Flor", "Pétalas ressoando em gotas afinadas (pentatônica de Ré) sobre uma aguada sedosa."),
    ]),
    ("sois", "Mil sóis", [
        ("a", "Raios de Bronze", "Gongo solar de bronze desabrochando com tiques miúdos dos 36 raios acendendo em brilho dourado."),
        ("b", "Cartucho Gravado", "Cinzel riscando a espiral em linha única e abrindo uma quinta serena de sino do deserto."),
        ("c", "Pulso Solar", "Acorde quente em ondas filtradas que nasce do toque e abre com calmaria até o fim."),
    ]),
    ("largada", "Largada 3 · 2 · 1", [
        ("a", "Sistro e Tambor", "Três toques mornos de tambor de aro (3 · 2 · 1) com leve sacudida de sistro, abrindo em quinta brilhante na partida."),
        ("b", "Gongos do Templo", "Três sinos/gongos de bronze subindo de nota (Ré · Fá# · Lá) até o oitavo luminoso ao começar."),
        ("c", "Sino de Pedra", "Três estalos nítidos de pedra entalhada subindo de tom, seguidos por sopro de areia que lança o tabuleiro."),
    ]),
]

PENTA_D = [587.33, 659.25, 739.99, 880.0, 987.77, 1174.66, 1479.98]


def bump(t, c, a, b):
    return np.where(t < c, np.exp(-((t - c) / a) ** 2), np.exp(-(t - c) / b))


def bubble(f0, tau, rise=1.0, amp=1.0):
    n = n_of(min(tau * 7.0, 0.45))
    t = np.arange(n) / SR
    f = f0 * (1.0 + rise * t / tau * 0.30)
    return amp * np.sin(2.0 * np.pi * np.cumsum(f) / SR) * np.exp(-t / tau) * np.minimum(1.0, t / 0.0015)


def pen_stroke(rng, dur, f_lo, f_hi, amp=1.0):
    n = n_of(dur)
    t = np.arange(n) / SR
    env = np.sin(np.pi * np.clip(t / dur, 0.0, 1.0)) ** 0.7
    grain = 0.7 + 0.3 * np.sin(2.0 * np.pi * rng.uniform(22.0, 48.0) * t + rng.uniform(0, 6.28))
    return bp(rng.standard_normal(n), f_lo, f_hi) * env * grain * amp


def tone(freq, dur, tau, harmonics=((1.0, 1.0),), amp=1.0, attack=0.006, glide=0.0):
    n = n_of(dur)
    t = np.arange(n) / SR
    f = freq * (1.0 + glide * np.exp(-t / max(0.015, dur * 0.12)))
    ph = 2.0 * np.pi * np.cumsum(f) / SR
    y = np.zeros(n)
    for ratio, w in harmonics:
        y += w * np.sin(ratio * ph) * np.exp(-t / (tau / np.sqrt(ratio)))
    return y * np.minimum(1.0, t / attack) * amp


def grain_cloud(rng, sec, count, t_fn, lo, hi, dur_lo=0.006, dur_hi=0.022, amp=1.0):
    x = np.zeros(n_of(sec + 0.2))
    for _ in range(count):
        at = t_fn(rng) * sec
        d = rng.uniform(dur_lo, dur_hi)
        g = bp(rng.standard_normal(n_of(d)), lo, hi) * env_ad(n_of(d), d * 0.15, d * 0.65)
        add_at(x, g * rng.uniform(0.25, 1.0), at)
    return normalize(x, 1.0)[:n_of(sec)] * amp


# ---------------------------------------------------------------- 1. Travessia
def make_travessia(rng, k):
    sec = 2.2
    n = n_of(sec)
    t = np.arange(n) / SR
    x = np.zeros(n)
    if k == "a":
        # Dry reed-pen cross-hatching strokes + rising desert wind + warm fifth
        for i in range(9):
            at = 0.08 + i * 0.11 + rng.uniform(-0.018, 0.018)
            add_at(x, pen_stroke(rng, rng.uniform(0.07, 0.13), 1300, 4200, rng.uniform(0.26, 0.45)), at)
        wind = bp(rng.standard_normal(n), 210, 920) * bump(t, 1.05, 0.48, 0.55) * 0.52
        wind2 = bp(rng.standard_normal(n), 700, 1800) * bump(t, 1.25, 0.42, 0.45) * 0.24
        x += wind + wind2
        add_at(x, tone(146.83, 1.4, 0.72, ((1.0, 0.65), (1.5, 0.35), (2.0, 0.18)), 0.30, 0.18), 0.78)
    elif k == "b":
        # Deep desert gust across ridges + soft sandstone settle
        x += bp(rng.standard_normal(n), 130, 560) * bump(t, 0.90, 0.44, 0.68) * 0.65
        x += bp(rng.standard_normal(n), 600, 2100) * bump(t, 1.05, 0.35, 0.45) * 0.22
        x += grain_cloud(rng, sec, 110, lambda r: np.clip(r.normal(0.46, 0.18), 0.02, 0.96), 1900, 5200, amp=0.22)
        add_at(x, thud(0.50, 108.0, 48.0, 0.16, 0.48), 1.38)
        add_at(x, lp(rng.standard_normal(n_of(0.45)), 380) * env_ad(n_of(0.45), 0.02, 0.28) * 0.22, 1.38)
    else:
        # Crisp parchment tumble + tight nib lock-in + airy resolve
        add_at(x, bp(rng.standard_normal(n_of(0.42)), 360, 2600) * env_ad(n_of(0.42), 0.05, 0.26) * 0.50, 0.06)
        add_at(x, thud(0.32, 145.0, 68.0, 0.09, 0.38), 0.34)
        for i in range(6):
            add_at(x, pen_stroke(rng, 0.08, 1700, 5000, rng.uniform(0.28, 0.42)), 0.58 + i * 0.09)
        x += bp(rng.standard_normal(n), 320, 1400) * bump(t, 1.30, 0.34, 0.48) * 0.32
        add_at(x, tone(293.66, 1.1, 0.45, ((1.0, 0.6), (1.5, 0.25)), 0.24, 0.10), 1.12)
    return fade_edges(normalize(sat(x, 1.25), 0.85), 0.02, 0.10)


# ---------------------------------------------------------------- 2. Canto da areia
def make_areia(rng, k):
    sec = 2.3
    n = n_of(sec)
    t = np.arange(n) / SR
    x = np.zeros(n)
    if k == "a":
        # Chladni vibrating plate harmonic rising + fine sand hiss settling
        f = 220.0 + 185.0 * (1.0 - np.exp(-t / 0.85))
        ph = 2.0 * np.pi * np.cumsum(f) / SR
        plate = (np.sin(ph) * 0.48 + np.sin(1.998 * ph) * 0.22 + np.sin(2.99 * ph) * 0.10)
        plate *= bump(t, 1.05, 0.46, 0.60)
        x += plate * 0.52
        x += grain_cloud(rng, sec, 220, lambda r: np.clip(r.beta(2.2, 2.0), 0.02, 0.96), 2400, 6800, 0.005, 0.016, 0.36)
        x += bp(rng.standard_normal(n), 1800, 5600) * bump(t, 0.85, 0.35, 0.45) * 0.20
    elif k == "b":
        # Booming desert dune (Bagnold): low detuned roar + granular slide
        f1 = 88.0 + 18.0 * np.sin(2.0 * np.pi * 0.65 * t)
        f2 = 90.2 + 17.5 * np.sin(2.0 * np.pi * 0.62 * t + 0.4)
        drone = np.sin(2.0 * np.pi * np.cumsum(f1) / SR) * 0.48 + np.sin(2.0 * np.pi * np.cumsum(f2) / SR) * 0.42
        drone += 0.22 * np.sin(2.0 * np.pi * np.cumsum(f1 * 2.0) / SR)
        drone *= bump(t, 1.0, 0.45, 0.68)
        x += lp(drone, 420) * 0.60
        x += bp(rng.standard_normal(n), 280, 1500) * bump(t, 1.05, 0.42, 0.55) * 0.28
        x += grain_cloud(rng, sec, 160, lambda r: r.uniform(0.05, 0.92), 1400, 4200, 0.008, 0.025, 0.28)
    else:
        # Crystalline golden grains sweeping into a calm sandy sigh
        x += grain_cloud(rng, sec, 300, lambda r: np.clip(r.normal(0.42, 0.20), 0.02, 0.95), 2800, 7400, 0.004, 0.015, 0.42)
        for i, f in enumerate(PENTA_D[:6]):
            add_at(x, tone(f * 2.0, 0.48, 0.16, ((1.0, 0.6), (2.0, 0.2)), 0.12, 0.003), 0.22 + i * 0.16 + rng.uniform(-0.02, 0.02))
        x += bp(rng.standard_normal(n), 500, 2600) * bump(t, 1.10, 0.48, 0.55) * 0.25
    return fade_edges(normalize(sat(x, 1.20), 0.85), 0.02, 0.10)


# ---------------------------------------------------------------- 3. Pente de tinta
def make_tinta(rng, k):
    sec = 2.3
    n = n_of(sec)
    t = np.arange(n) / SR
    x = np.zeros(n)
    if k == "a":
        # Water swirl + small bubbles + combed-liquid glide + clear closing drop
        x += bp(rng.standard_normal(n), 280, 2200) * bump(t, 0.85, 0.36, 0.62) * 0.34
        for _ in range(90):
            at = rng.uniform(0.05, 1.85)
            f = 420.0 * (2600.0 / 420.0) ** rng.random()
            add_at(x, bubble(f, rng.uniform(0.014, 0.032), rng.uniform(0.6, 1.2), rng.uniform(0.18, 0.42)), at)
        # Combed shimmer sweep
        sw = 260.0 + 380.0 * np.sin(np.pi * np.clip(t / 1.8, 0.0, 1.0)) ** 1.2
        x += np.sin(2.0 * np.pi * np.cumsum(sw) / SR) * bump(t, 0.95, 0.35, 0.42) * 0.14
        add_at(x, bubble(980.0, 0.09, 1.4, 0.50), 1.62)
    elif k == "b":
        # Dense velvety ebru bath + slow feathered swooshes + warm oil drops
        x += bp(rng.standard_normal(n), 110, 760) * bump(t, 0.92, 0.42, 0.62) * 0.48
        for c in (0.45, 1.02, 1.48):
            x += bp(rng.standard_normal(n), 180, 950) * bump(t, c, 0.18, 0.24) * 0.20
        for _ in range(36):
            at = rng.uniform(0.12, 1.75)
            add_at(x, bubble(rng.uniform(130.0, 480.0), rng.uniform(0.035, 0.070), 1.25, rng.uniform(0.25, 0.55)), at)
        add_at(x, bubble(320.0, 0.11, 1.1, 0.55), 1.28)
        add_at(x, bubble(430.0, 0.12, 1.2, 0.50), 1.64)
    else:
        # Pentatonic blooming water drops over silky wash
        x += bp(rng.standard_normal(n), 320, 1800) * bump(t, 0.98, 0.45, 0.62) * 0.22
        notes = [PENTA_D[0], PENTA_D[2], PENTA_D[3], PENTA_D[4], PENTA_D[5], PENTA_D[6]]
        for i, f in enumerate(notes):
            at = 0.18 + i * 0.24
            add_at(x, tone(f, 0.95, 0.34, ((1.0, 0.72), (2.76, 0.16)), 0.28, 0.004, glide=0.05), at)
            add_at(x, bubble(f * 0.75, 0.024, 1.0, 0.22), at + 0.03)
    return fade_edges(normalize(sat(x, 1.18), 0.85), 0.02, 0.10)


# ---------------------------------------------------------------- 4. Mil sois
def make_sois(rng, k):
    sec = 2.3
    n = n_of(sec)
    t = np.arange(n) / SR
    x = np.zeros(n)
    if k == "a":
        # Warm bronze sun gong + 36-ray golden radial ticks accelerating
        add_at(x, tone(146.83, 2.0, 0.95, ((1.0, 0.72), (1.498, 0.34), (2.01, 0.28), (2.71, 0.14)), 0.42, 0.025), 0.06)
        for i in range(18):
            u = i / 17.0
            at = 0.18 + (u ** 0.82) * 1.42
            f = 880.0 * (1.0 + u * 0.9)
            add_at(x, tone(f, 0.12, 0.035, ((1.0, 0.75), (2.0, 0.25)), 0.08 + 0.10 * u, 0.002), at)
        add_at(x, tone(587.33, 1.0, 0.42, ((1.0, 0.6), (1.5, 0.3)), 0.22, 0.06), 1.48)
    elif k == "b":
        # Spiral burin/chisel engraving swelling into serene desert bell fifth
        for i in range(14):
            at = 0.08 + i * 0.085
            add_at(x, pen_stroke(rng, 0.055, 1900 + i * 90, 5200 + i * 110, 0.16 + i * 0.014), at)
        add_at(x, tone(293.66, 1.6, 0.78, ((1.0, 0.7), (2.0, 0.22), (3.0, 0.10)), 0.34, 0.03), 0.95)
        add_at(x, tone(440.00, 1.4, 0.68, ((1.0, 0.65), (2.0, 0.18)), 0.26, 0.05), 1.08)
    else:
        # Radiant additive solar pulse blooming outward
        env = bump(t, 1.02, 0.44, 0.64)
        for f, w in ((146.83, 0.38), (220.0, 0.28), (293.66, 0.22), (440.0, 0.14), (587.33, 0.08)):
            det = 1.0 + 0.004 * np.sin(2.0 * np.pi * (0.4 + f * 0.001) * t)
            x += np.sin(2.0 * np.pi * np.cumsum(f * det) / SR) * w * env
        x += bp(rng.standard_normal(n), 700, 2600) * bump(t, 0.80, 0.28, 0.48) * 0.14
        x = lp(x, 3200)
    return fade_edges(normalize(sat(x, 1.18), 0.85), 0.02, 0.10)


# ---------------------------------------------------------------- 5. Largada 3 · 2 · 1
def sistrum_shake(rng, dur, amp=0.22):
    x = np.zeros(n_of(dur))
    for f in (2850.0, 3920.0, 5140.0, 6480.0):
        x += np.sin(2.0 * np.pi * f * np.arange(n_of(dur)) / SR) * rng.uniform(0.4, 1.0)
    x *= bp(rng.standard_normal(n_of(dur)), 2400, 7500) * 1.4
    return x * env_ad(n_of(dur), 0.008, dur * 0.55) * amp


def make_largada(rng, k):
    sec = 3.55
    x = np.zeros(n_of(sec))
    beats = [0.08, 1.08, 2.08]
    go = 3.00
    if k == "a":
        # Frame drum (3, 2, 1) + soft sistrum shimmer + bright fifth on GO
        pitches = [125.0, 146.8, 174.6]
        for b, f in zip(beats, pitches):
            add_at(x, thud(0.45, f * 1.15, f * 0.62, 0.12, 0.85), b)
            add_at(x, sistrum_shake(rng, 0.22, 0.18), b + 0.01)
        add_at(x, thud(0.50, 196.0, 92.0, 0.16, 0.90), go)
        add_at(x, tone(293.66, 0.55, 0.34, ((1.0, 0.68), (1.5, 0.38), (2.0, 0.22)), 0.42, 0.005), go)
        add_at(x, sistrum_shake(rng, 0.42, 0.28), go)
    elif k == "b":
        # Temple bronze bells ascending D -> F# -> A -> radiant octave D
        notes = [293.66, 369.99, 440.00]
        for b, f in zip(beats, notes):
            add_at(x, tone(f, 0.92, 0.38, ((1.0, 0.72), (2.0, 0.28), (2.76, 0.14)), 0.55, 0.004), b)
        add_at(x, tone(587.33, 0.55, 0.36, ((1.0, 0.70), (1.5, 0.25), (2.0, 0.22)), 0.65, 0.003), go)
        add_at(x, tone(293.66, 0.55, 0.42, ((1.0, 0.55), (2.0, 0.20)), 0.40, 0.005), go)
    else:
        # Carved stone clacks stepping up + sand whoosh launch on GO
        clacks = [420.0, 520.0, 640.0]
        for b, f in zip(beats, clacks):
            d = n_of(0.22)
            click = bp(rng.standard_normal(d), f * 0.85, f * 2.4) * env_ad(d, 0.002, 0.055)
            body = tone(f, 0.22, 0.055, ((1.0, 0.65), (1.92, 0.30)), 0.48, 0.0015)
            add_at(x, click * 0.6 + body, b)
        sw = n_of(0.55)
        t = np.arange(sw) / SR
        whoosh = bp(rng.standard_normal(sw), 380, 3200) * bump(t, 0.12, 0.06, 0.24) * 0.68
        add_at(x, whoosh, go - 0.04)
        add_at(x, tone(587.33, 0.52, 0.28, ((1.0, 0.65), (2.0, 0.22)), 0.36, 0.004), go)
    return fade_edges(normalize(sat(x, 1.22), 0.85), 0.01, 0.12)


BUILDERS = {
    "travessia": make_travessia,
    "areia": make_areia,
    "tinta": make_tinta,
    "sois": make_sois,
    "largada": make_largada,
}


def main():
    os.makedirs(OUT, exist_ok=True)
    metrics = {}
    for gi, (gkey, gname, opts) in enumerate(GROUPS):
        for oi, (okey, oname, odesc) in enumerate(opts):
            rng = np.random.default_rng(20261222 + gi * 100 + oi)
            y = BUILDERS[gkey](rng, okey)
            fname = f"{gkey}_{okey}.wav"
            path = os.path.join(OUT, fname)
            write_wav(path, y)
            m = analyze(path)
            m["dur_s"] = m["dur"]
            m["rms_db"] = round(float(20.0 * np.log10(max(m["rms"], 1e-9))), 1)
            m["name"] = oname
            m["desc"] = odesc
            m["file"] = fname
            metrics[f"{gkey}_{okey}"] = m
            print(f"{fname:18s}  dur={m['dur_s']:.2f}s  peak={m['peak']:.2f}  rms_db={m['rms_db']:.1f}  cent={m['centroid_hz']:.0f}Hz")
    with open(os.path.join(OUT, "metrics.json"), "w", encoding="utf-8") as f:
        json.dump(metrics, f, ensure_ascii=False, indent=2)
    print("WROTE", len(metrics), "wavs to", OUT)


if __name__ == "__main__":
    main()
