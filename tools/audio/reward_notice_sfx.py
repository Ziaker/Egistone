"""Four audition sounds for the notice of a reward on the pile (Egistone, 2026-12-28, scripts/ui/reward_meteors.gd, decisions.md §62).

Creator: "eu acho que devia ter um som característico, prototipa com videos". One file each, in step with the picture (s after the match):
  0.05 / 0.10 / 0.15  the three cards show on the stones        0.54 / 0.62 / 0.70  the three meteors leave
  1.28 / 1.36 / 1.44  the three cards land on the ribbon

  A  "Sistro do Templo"     the rattle of the temples shakes, swells with the flight and closes on finger cymbals.
  B  "Harpa e Sinos"        the harp of the matches: a chord, a run up the strings, three bells.
  C  "Cartas em Brasa"      the thing itself: cards slapped on stone, three rushes of fire, three gold stamps.
  D  "Trombeta do Faraó"    the short copper trumpet of the processions: a call, and the answer on the ribbon.

Synthesized from scratch, no samples, A minor pentatonic like the matches. 44.1 kHz mono 16 bit, same loudness in the four.
"além disso a câmera lenta é imperceptível, talvez a tela devia escurecer uns 20% (exceto nos blocos quer levaram o match, só como teste,
adicione nos videos": a-d carry that dark, sem.mp4 is the notice as it is in the game today.
Writes docs/art-previews/aviso-cartas-som-2026-12-28/: audio/{a,b,c,d}.wav, video/{a,b,c,d,sem}.mp4 (the approved prototype video with the
game's music, match notes and breaking stones at the game's volumes) and metrics.json. No game is opened.
Run: python tools/audio/reward_notice_sfx.py
Creator's pick: D ("Opção D"). `python tools/audio/reward_notice_sfx.py game` writes only assets/audio/duat/choice_notice.wav, in step with the game.
"""
import json
import os
import subprocess
import sys

import numpy as np
from scipy import signal

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from results_sfx import (A2, A3, A4, A5, A6, C5, C6, D5, D6, E4, E5, E6, G4, G5, G6, E3, bell, coin, gold, harp, paper, room, silence, sistrum, skin, zill)
from seal_sfx import SR, ROOT, add_at, fade_edges, hp, lp, n_of, noise_burst, normalize, read_wav, sat, thud, write_wav

PREV = os.path.join(ROOT, "docs", "art-previews")
OUT = os.path.join(PREV, "aviso-cartas-som-2026-12-28")
SRC = os.path.join(PREV, "aviso-cartas-2026-12-27", "video", "meteoros.mp4")
DUAT = os.path.join(ROOT, "assets", "audio", "duat")
CARDS, LEAVE, LAND = (0.05, 0.10, 0.15), (0.54, 0.62, 0.70), (1.28, 1.36, 1.44)
LAND_GAME = (0.96, 1.04, 1.12)     # in the game the cards fly faster (creator, 2026-12-28); the videos keep the times of the prototype
LOUD = -17.0                       # dB: the loudest 0.4 s of every option
VOLUME = -3.0                      # dB of the notice in the mix
T0 = 0.77                          # the match of the reward in the video
DIM = 0.20                         # creator, 2026-12-28: the screen darkens about 20 %, except the stones of the match (a test, only in the videos)
DIM_IN, DIM_OUT, DIM_BACK = 0.06, 0.54, 0.18     # s: it comes with the slow motion and goes as the first card leaves
HOLE = (118, 904, 362, 992)        # the match in the video, in pixels


def sweep(rng, sec, f0, f1, q=1.3, peak=0.6):
    """Air rushing past: noise through a band that climbs."""
    n = n_of(sec)
    x, out = rng.standard_normal(n + 2048), np.zeros(n + 2048)
    win, hop = np.hanning(1024), 256
    for i in range(0, n, hop):
        u = i / n
        f = f0 * (f1 / f0) ** u
        fr = np.fft.rfftfreq(1024, 1.0 / SR)
        g = np.exp(-0.5 * (np.log2(np.maximum(fr, 1.0) / f) * q) ** 2)
        out[i:i + 1024] += np.fft.irfft(np.fft.rfft(x[i:i + 1024] * win) * g) * win
    u = np.arange(n) / n
    e = np.where(u < peak, (u / peak) ** 1.6, ((1.0 - u) / (1.0 - peak)) ** 1.3)
    return normalize(out[:n] * e)


def horn(rng, f, sec, amp=1.0, bright=1.0, attack=0.022):
    """A short copper trumpet: the harder it is blown, the more edge; the note is reached from just below."""
    n = n_of(sec)
    t = np.arange(n) / SR
    e = (1.0 - np.exp(-t / attack)) * np.minimum(1.0, (sec - t) / 0.07) * (0.80 + 0.20 * np.exp(-t / 0.10))
    ph = 2.0 * np.pi * np.cumsum(f * (1.0 - 0.045 * np.exp(-t / 0.018) + 0.0035 * np.sin(2.0 * np.pi * 5.6 * t) * np.minimum(1.0, t / 0.35))) / SR
    x = np.zeros(n)
    for k in range(1, 15):
        if f * k < SR * 0.42:
            form = 1.0 / (1.0 + (k * f / (1500.0 * bright)) ** 2)
            x += np.sin(k * ph + 0.3 * k) * e ** (1.0 + 0.16 * k) * form * (0.75 if k == 1 else 1.0)
    x += 0.05 * normalize(hp(rng.standard_normal(n), 1200.0)) * np.exp(-t / 0.03) * 4.0
    return normalize(x, amp)


def make(k, land=LAND):
    rng = np.random.default_rng({"a": 41, "b": 42, "c": 43, "d": 44}[k])
    x = silence(2.5)
    if k == "a":
        for i, at in enumerate(CARDS):
            add_at(x, skin(rng, [220.0, 262.0, 330.0][i], 0.05, 0.62, slap=0.55), at)
        add_at(x, sistrum(rng, 0.34, lambda t: np.exp(-t / 0.13), 0.85), 0.05)
        add_at(x, sistrum(rng, 0.16, lambda t: np.exp(-t / 0.07), 0.45), 0.36)
        add_at(x, sistrum(rng, 0.84, lambda t: 0.12 + (t / 0.84) ** 1.8, 0.80, rate=58.0), 0.50)
        for i, at in enumerate(land):
            add_at(x, zill(rng, [A5, C6, E6][i], 0.42, [0.52, 0.56, 0.72][i]), at)
        add_at(x, skin(rng, 110.0, 0.12, 0.55, slap=0.3), land[2])
    elif k == "b":
        for i, at in enumerate(CARDS):
            add_at(x, harp(rng, [A4, C5, E5][i], 1.0, 0.65, damp=0.45, amp=0.80), at)
        add_at(x, harp(rng, A3, 1.0, 0.4, damp=0.4, amp=0.5), CARDS[0])
        run = [A4, C5, D5, E5, G5, A5, C6, D6, E6, G6]
        for i, f in enumerate(run):
            u = i / len(run)
            add_at(x, harp(rng, f, 0.7, 0.7, damp=0.16, amp=0.34 + 0.30 * u), 0.54 + 0.74 * u ** 0.88)
        for i, at in enumerate(land):
            add_at(x, bell([A5, C6, E6][i], 0.36, [0.58, 0.62, 0.80][i]), at)
        add_at(x, harp(rng, A4, 1.0, 0.5, damp=0.4, amp=0.5), land[2])
    elif k == "c":
        for i, at in enumerate(CARDS):
            add_at(x, noise_burst(rng, 0.10, 700.0, 5200.0, 0.014, attack=0.0004, amp=0.75), at)
            add_at(x, thud(0.16, [210.0, 235.0, 265.0][i], 95.0, 0.035, 0.55), at)
        for i, at in enumerate(LEAVE):
            add_at(x, sweep(rng, 0.76, 260.0 + 70.0 * i, 2300.0 + 500.0 * i), at, 0.62)
            add_at(x, thud(0.30, 150.0, 62.0, 0.07, 0.42), at)
            crack = (rng.random(n_of(0.6)) < 70.0 / SR) * rng.standard_normal(n_of(0.6))
            add_at(x, normalize(hp(lp(np.convolve(crack, np.exp(-np.arange(200) / 22.0))[:n_of(0.6)], 7000.0), 900.0), 0.22), at + 0.05)
        for i, at in enumerate(land):
            add_at(x, noise_burst(rng, 0.08, 500.0, 4200.0, 0.012, attack=0.0004, amp=0.6), at)
            add_at(x, gold([A5, C6, E6][i], 0.26, [0.50, 0.54, 0.74][i]), at)
        add_at(x, thud(0.3, 170.0, 70.0, 0.07, 0.6), land[2])
    else:
        add_at(x, skin(rng, 98.0, 0.12, 0.60, slap=0.35), 0.03)
        add_at(x, horn(rng, E4, 0.13, 0.80), 0.04)
        add_at(x, horn(rng, E4, 0.11, 0.70), 0.20)
        add_at(x, horn(rng, A4, 0.52, 0.95, 1.15), 0.34)
        add_at(x, skin(rng, 130.0, 0.10, 0.45, slap=0.4), 0.34)
        for i, at in enumerate(land[:2]):
            add_at(x, horn(rng, [E4, G4][i] * 1.0, 0.075, 0.55), at)
        for f, a in ((A4, 0.80), (E5, 0.62), (A3, 0.45)):
            add_at(x, horn(rng, f, 0.50, a, 1.2), land[2])
        add_at(x, skin(rng, 98.0, 0.16, 0.65, slap=0.4), land[2])
    x = sat(room(rng, x, 0.16 if k == "d" else 0.12, 0.22 if k == "d" else 0.16), 1.15)
    last = np.nonzero(np.abs(x) > np.max(np.abs(x)) * 0.004)[0][-1]
    return fade_edges(x[:last + 1], fout=0.12)


def loudest(x, win=0.4):
    """dB of the loudest 0.4 s, heard like an ear does (lows and extreme highs count less)."""
    y = lp(hp(x, 180.0), 9000.0)
    p = signal.fftconvolve(y ** 2, np.ones(n_of(win)) / n_of(win))
    return 10.0 * np.log10(np.max(p) + 1e-12)


def db(v):
    return 10.0 ** (v / 20.0)


def stock(name, volume, pitch=1.0):
    sr, x = read_wav(os.path.join(DUAT, name + ".wav"))
    x = np.asarray(x, dtype=np.float64)
    x = x.mean(axis=1) if x.ndim > 1 else x
    n = int(len(x) * SR / sr / pitch)
    return np.interp(np.arange(n) * pitch * sr / SR, np.arange(len(x)), x) * db(volume)


def darkened():
    """The approved video with the dark over everything but the match."""
    from PIL import Image, ImageDraw
    veil, out = os.path.join(OUT, "video", "_veil.png"), os.path.join(OUT, "video", "_dark.mp4")
    im = Image.new("RGBA", (720, 1280), (0, 0, 0, round(255 * DIM)))
    ImageDraw.Draw(im).rounded_rectangle(HOLE, 9, fill=(0, 0, 0, 0))
    im.save(veil)
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", SRC, "-loop", "1", "-framerate", "30", "-t", "4.8", "-i", veil, "-filter_complex",
                    "[1]format=rgba,fade=in:st=%.3f:d=%.3f:alpha=1,fade=out:st=%.3f:d=%.3f:alpha=1[v];[0][v]overlay=shortest=1:format=auto,format=yuv420p" % (
                        T0 - 0.03, DIM_IN, T0 + DIM_OUT, DIM_BACK), "-c:v", "libx264", "-crf", "16", "-preset", "fast", "-threads", "2", out], check=True)
    os.remove(veil)
    return out


def level(x):
    x = x * db(LOUD - loudest(x))
    return x if float(np.max(np.abs(x))) < 0.95 else np.tanh(x / 0.95) * 0.95


def to_game():
    x = level(make("d", LAND_GAME))
    write_wav(os.path.join(DUAT, "choice_notice.wav"), x, float(np.max(np.abs(x))))
    print("choice_notice.wav %.2f s, peak %.3f, loudest %.1f dB" % (len(x) / SR, np.max(np.abs(x)), loudest(x)))


def main():
    for d in ("audio", "video"):
        os.makedirs(os.path.join(OUT, d), exist_ok=True)
    n = n_of(4.8)
    bed = np.zeros(n)
    add_at(bed, stock("music_calm", -9.0)[:n], 0.0)
    # the match notes climb like in the game; the stones break about 0.75 s after each match (read from the video, frame by frame)
    for at, note, burst in ((0.68, "note_02", 1.47), (1.87, "note_04", 2.67), (2.83, "note_05", 3.62)):
        add_at(bed, stock(note, -6.1), at)
        add_at(bed, stock("shatter", -9.0), burst)
    ribbon = np.zeros(n)
    add_at(ribbon, stock("choice_title", -8.0), T0 + 0.84)     # what the ribbon already plays today
    mixes, report = {"sem": bed + ribbon}, {}
    for k in "abcd":
        x = level(make(k))
        write_wav(os.path.join(OUT, "audio", k + ".wav"), x, float(np.max(np.abs(x))))
        m = bed.copy() + ribbon
        add_at(m, x * db(VOLUME), T0)
        mixes[k] = m
        a, b = n_of(T0), n_of(T0 + 1.9)
        report[k] = {"seconds": round(len(x) / SR, 2), "peak": round(float(np.max(np.abs(x))), 3), "loud_db": round(loudest(x), 1),
                     "over_the_game_db": round(loudest(x * db(VOLUME)) - loudest((bed + ribbon)[a:b]), 1)}
    top = max(float(np.max(np.abs(m))) for m in mixes.values())
    dark = darkened()
    for k, m in mixes.items():
        wav = os.path.join(OUT, "video", "_%s.wav" % k)
        write_wav(wav, m, float(np.max(np.abs(m))) * 0.92 / top)
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", SRC if k == "sem" else dark, "-i", wav, "-map", "0:v", "-map", "1:a", "-c:v", "copy", "-c:a", "aac", "-b:a", "192k",
                        "-movflags", "+faststart", os.path.join(OUT, "video", k + ".mp4")], check=True)
        os.remove(wav)
    os.remove(dark)
    report["mix_peak_before_scaling"] = round(top, 3)
    json.dump(report, open(os.path.join(OUT, "metrics.json"), "w"), indent=1)
    print(json.dumps(report, indent=1))


if __name__ == "__main__":
    to_game() if "game" in sys.argv[1:] else main()
