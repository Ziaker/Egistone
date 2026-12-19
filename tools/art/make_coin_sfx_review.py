"""Builds the review page for the 3 new coin-collect sound options (A/B/C) + the coin's own sparkles.

Inputs:
  captures/coin_sfx/{A,B,C}/f%08d.png + f.wav  (tests/probe_coin_sfx_video.gd, Movie Maker PNG+WAV)
  assets/audio/duat/coin_{ching,clink_0..3}.wav (current shipped) and coin_{a,b,c}_{ching,clink_0..3}.wav
Outputs (docs/art-previews/moeda-sons-2026-12-19/):
  videos/som_a.mp4, som_b.mp4, som_c.mp4 (450x800, 30 fps, H.264 + AAC 48 kHz stereo, real in-game audio)
  audio/{atual,a,b,c}_audition.wav (isolated: ching + 4 clinks pitch-stepped like the game)
  img/contato_abc.jpg, img/moeda_sparkle_zoom.jpg, audio_waveforms.png, index.html, metricas.json
Run: python tools/art/make_coin_sfx_review.py
"""
import json
import os
import shutil
import subprocess
import wave

import numpy as np
from PIL import Image, ImageDraw
from scipy import signal

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CAP = os.path.join(ROOT, "captures", "coin_sfx")
SRC = os.path.join(ROOT, "assets", "audio", "duat")
OUT = os.path.join(ROOT, "docs", "art-previews", "moeda-sons-2026-12-19")
FFMPEG = shutil.which("ffmpeg") or r"C:\Users\zerke\go\bin\ffmpeg.exe"
SR = 44100
TRIM_FRAMES = 410


def run(cmd):
    subprocess.run(cmd, check=True)


def read_wav_i16(path):
    with wave.open(path, "rb") as w:
        assert w.getsampwidth() == 2 and w.getnchannels() == 1, path
        x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
        return x, w.getframerate()


def write_wav_i16(path, x, sr=SR, peak_db=-3.0):
    x = np.asarray(x, dtype=np.float64)
    x = x / max(1e-9, float(np.max(np.abs(x)))) * (10 ** (peak_db / 20.0))
    f_in = int(0.002 * sr)
    f_out = int(0.05 * sr)
    x[:f_in] *= np.linspace(0, 1, f_in)
    x[-f_out:] *= np.linspace(1, 0, f_out)
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())


def pitch_shift(x, ratio):
    idx = np.arange(0.0, len(x) - 1.001, ratio)
    return np.interp(idx, np.arange(len(x)), x)


def build_audition(prefix):
    """ching at 0 s, then 4 clinks at +0.95 s with the game's +3.5 % per-coin pitch climb."""
    ching, _ = read_wav_i16(os.path.join(SRC, "coin_%sching.wav" % prefix))
    out = np.zeros(int(2.4 * SR))
    s = 0
    out[s:s + len(ching)] += ching
    for i in range(4):
        c, _ = read_wav_i16(os.path.join(SRC, "coin_%sclink_%d.wav" % (prefix, i)))
        c = pitch_shift(c, 1.0 + 0.035 * i)
        s = int((0.95 + 0.17 * i) * SR)
        e = min(len(out), s + len(c))
        out[s:e] += c[: e - s] * 0.82
    return out


def wav_stats(x):
    x = np.asarray(x, dtype=np.float64)
    rms = float(np.sqrt(np.mean(x * x)))
    peak = float(np.max(np.abs(x)))
    w = np.hanning(len(x))
    spec = np.abs(np.fft.rfft(x * w))
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    centroid = float((spec * f).sum() / max(1e-9, spec.sum()))
    return {"dur_s": round(len(x) / SR, 3), "peak": round(peak, 3), "rms": round(rms, 4), "centroid_hz": round(centroid, 1)}


def encode_video(opt):
    src = os.path.join(CAP, opt.upper(), "f%08d.png")
    wav = os.path.join(CAP, opt.upper(), "f.wav")
    dst = os.path.join(OUT, "videos", "som_%s.mp4" % opt)
    run([FFMPEG, "-y", "-hide_banner", "-loglevel", "error", "-framerate", "30", "-start_number", "0",
         "-i", src, "-i", wav, "-frames:v", str(TRIM_FRAMES),
         "-c:v", "libx264", "-preset", "slow", "-crf", "20", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2", "-shortest",
         "-movflags", "+faststart", dst])


def recorded_audio_events(opt):
    """Measure where the in-game payout sound hits inside the Movie Maker WAV (for the metrics page)."""
    p = os.path.join(CAP, opt.upper(), "f.wav")
    # Movie Maker writes 32-bit PCM stereo @ 48 kHz
    import scipy.io.wavfile as wavfile
    sr, x = wavfile.read(p)
    x = x.astype(np.float64) / 2147483648.0
    if x.ndim > 1:
        x = x.mean(axis=1)
    sos = signal.butter(4, 1800.0, btype="highpass", fs=sr, output="sos")
    hp = signal.sosfilt(sos, x)
    hop = int(sr * 0.02)
    env = np.array([np.sqrt(np.mean(hp[i:i + hop] ** 2)) for i in range(0, len(hp) - hop, hop)])
    base = float(np.median(env))
    idx = int(np.argmax(env))
    return {"wav_sr": int(sr), "wav_dur_s": round(len(x) / sr, 3), "wav_peak": round(float(np.max(np.abs(x))), 3),
            "hf_peak_time_s": round(idx * hop / sr, 2), "hf_peak_over_median": round(float(env[idx] / max(base, 1e-6)), 2)}


def make_contact():
    rows = ["A", "B", "C"]
    frames = [178, 228, 244, 290]
    w, h = 240, 427
    s = Image.new("RGB", (len(frames) * w + 150, len(rows) * h), (14, 12, 10))
    dr = ImageDraw.Draw(s)
    labels = {178: "moeda: brilho/estrela", 228: "detonacao (ching)", 244: "fitas (clinks)", 290: "contador"}
    for c, f in enumerate(frames):
        dr.text((150 + c * w + 6, 6), labels[f], fill=(255, 230, 160))
    names = {"A": "A - Caixa registradora", "B": "B - Sino de ouro", "C": "C - Caca-niquel"}
    for r, opt in enumerate(rows):
        dr.text((8, r * h + 12), names[opt].split(" - ")[0], fill=(255, 200, 90))
        dr.text((8, r * h + 30), names[opt].split(" - ")[1], fill=(240, 230, 210))
        for c, f in enumerate(frames):
            p = os.path.join(CAP, opt, "f%08d.png" % f)
            im = Image.open(p).convert("RGB").resize((w, h))
            s.paste(im, (150 + c * w, r * h))
            dr.text((150 + c * w + 4, r * h + 4), "%s f%d" % (opt, f), fill=(255, 240, 120))
    s.save(os.path.join(OUT, "img", "contato_abc.jpg"), quality=88)


def make_sparkle_zoom():
    # coin block idle with its star glint (frame 178 of A, bottom right coin)
    im = Image.open(os.path.join(CAP, "A", "f00000178.png")).convert("RGB")
    crop = im.crop((196, 650, 316, 770)).resize((360, 360), Image.LANCZOS)
    # clearing glint (frame 228)
    im2 = Image.open(os.path.join(CAP, "A", "f00000228.png")).convert("RGB")
    crop2 = im2.crop((196, 650, 316, 770)).resize((360, 360), Image.LANCZOS)
    s = Image.new("RGB", (740, 390), (14, 12, 10))
    s.paste(crop, (5, 25))
    s.paste(crop2, (375, 25))
    dr = ImageDraw.Draw(s)
    dr.text((8, 5), "repouso: estrela + brilho no ouro (f178)", fill=(255, 230, 160))
    dr.text((378, 5), "limpeza: estrela quente + shine (f228)", fill=(255, 230, 160))
    s.save(os.path.join(OUT, "img", "moeda_sparkle_zoom.jpg"), quality=92)


def make_waveform_png(auditions):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    titles = [("atual", "Atual (enviado antes) - sino de registro + clinks finos"),
              ("a", "A - Caca-niquel: cascata (sino FM + 26 moedas na bandeja de aco)"),
              ("b", "B - Registradora de balcao (sino de latao 2x + gaveta de madeira + moedas graves)"),
              ("c", "C - Arcade FM (arpejo E5 G#5 B5 E6 + contador + moeda de 2 notas)")]
    fig, axes = plt.subplots(4, 1, figsize=(13, 8.2), sharex=True)
    fig.patch.set_facecolor("#140e09")
    for ax, (key, title) in zip(axes, titles):
        x = auditions[key]
        t = np.arange(len(x)) / SR
        ax.set_facecolor("#1c140d")
        ax.plot(t, x, lw=0.5, color="#f2b04a")
        ax.set_xlim(0, 2.2)
        ax.set_ylim(-0.95, 0.95)
        st = wav_stats(x)
        ax.set_title("%s  |  %.2f s  RMS %.3f  centro %.0f Hz" % (title, st["dur_s"], st["rms"], st["centroid_hz"]),
                     fontsize=10, color="#f6ead0", loc="left")
        ax.tick_params(colors="#cdbf9f", labelsize=8)
        for sp in ax.spines.values():
            sp.set_color("#4a3a2c")
        ax.grid(alpha=0.18, color="#cdbf9f")
        ax.axvline(0.0, color="#79a8ff", lw=0.8, alpha=0.6)
        ax.axvline(0.95, color="#79a8ff", lw=0.8, alpha=0.5, ls="--")
    axes[-1].set_xlabel("s  (0 s = ching da detonacao; 0,95 s+ = clinks subindo de tom)", color="#cdbf9f", fontsize=9)
    fig.tight_layout()
    fig.savefig(os.path.join(OUT, "audio_waveforms.png"), dpi=110, facecolor=fig.get_facecolor())
    plt.close(fig)


def main():
    os.makedirs(os.path.join(OUT, "videos"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "audio"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "img"), exist_ok=True)

    metrics = {"date": "2026-12-19", "feature": "coin collect sounds A/B/C + coin block own sparkles",
               "probe": "tests/probe_coin_sfx_video.gd", "video": {"fx_look": "c (random arcs)", "frames": TRIM_FRAMES,
               "fps": 30, "resolution": "450x800", "note": "real in-game audio (Movie Maker PNG + WAV) with music at the normal mix"},
               "sounds": {}, "recorded_in_game": {}}

    auditions = {}
    for key, prefix, label in [("atual", "", "Atual (enviado)"), ("a", "a_", "A - Caca-niquel: cascata"),
                               ("b", "b_", "B - Registradora de balcao"), ("c", "c_", "C - Arcade FM")]:
        x = build_audition(prefix)
        auditions[key] = x
        write_wav_i16(os.path.join(OUT, "audio", "%s_audition.wav" % key), x)
        ching, _ = read_wav_i16(os.path.join(SRC, "coin_%sching.wav" % prefix))
        clink, _ = read_wav_i16(os.path.join(SRC, "coin_%sclink_0.wav" % prefix))
        metrics["sounds"][key] = {"label": label, "audition": wav_stats(x), "ching": wav_stats(ching), "clink_0": wav_stats(clink),
                                  "cents": "ching_f0/clink_f0 from the generator"}

    for opt in ("a", "b", "c"):
        encode_video(opt)
        metrics["recorded_in_game"][opt] = recorded_audio_events(opt)

    make_contact()
    make_sparkle_zoom()
    make_waveform_png(auditions)

    with open(os.path.join(OUT, "metricas.json"), "w", encoding="utf-8") as f:
        json.dump(metrics, f, ensure_ascii=False, indent=2)
    print("metrics written", metrics["recorded_in_game"])


if __name__ == "__main__":
    main()
