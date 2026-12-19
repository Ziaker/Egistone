"""Builds the review page for the 3 variations of coin-sound option A (slot cascade), with in-game videos.

Inputs:
  captures/coin_sfx/{A,A1,A2,A3}/f%08d.png + f.wav (tests/probe_coin_sfx_video.gd, Movie Maker PNG+WAV)
  assets/audio/duat/coin_{a,a1,a2,a3}_{ching,clink_0..3}.wav
Outputs (docs/art-previews/moeda-sons-a-var-2026-12-19/):
  videos/som_a.mp4 (reference A), som_a1.mp4, som_a2.mp4, som_a3.mp4 (450x800, 30 fps, H.264+AAC real audio)
  audio/{a,a1,a2,a3}_audition.wav, audio_waveforms.png, img/contato_a1a2a3.jpg, index.html, metricas.json
Run: python tools/art/make_coin_sfx_a_var_review.py
"""
import json
import os
import shutil
import subprocess
import wave

import numpy as np
from PIL import Image, ImageDraw
from scipy.io import wavfile
from scipy import signal

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CAP = os.path.join(ROOT, "captures", "coin_sfx")
SRC = os.path.join(ROOT, "assets", "audio", "duat")
OUT = os.path.join(ROOT, "docs", "art-previews", "moeda-sons-a-var-2026-12-19")
FFMPEG = shutil.which("ffmpeg") or r"C:\Users\zerke\go\bin\ffmpeg.exe"
SR = 44100
TRIM_FRAMES = 410
ORDER = ["a", "a1", "a2", "a3"]
LABELS = {
    "a": ("A (original)", "Caca-niquel: cascata de 26 moedas + sino FM E6/B6/E7"),
    "a1": ("A1 - Cascata longa", "40 moedas em duas ondas + 6 moedinhas no fim; sino mais atras"),
    "a2": ("A2 - Sino campeao", "fanfarra FM B5 E6 G#6 B6 com eco no frente + 12 moedas"),
    "a3": ("A3 - Cascata pesada", "alavanca 96/158 Hz, sino E5/B5/E6 granulado, 18 moedas + 4 lentas"),
}


def run(cmd):
    subprocess.run(cmd, check=True)


def read_wav_i16(path):
    with wave.open(path, "rb") as w:
        x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
        return x, w.getframerate()


def write_wav_i16(path, x, sr=SR, peak_db=-3.0):
    x = np.asarray(x, dtype=np.float64)
    x = x / max(1e-9, float(np.max(np.abs(x)))) * (10 ** (peak_db / 20.0))
    fi = int(0.002 * sr)
    fo = int(0.05 * sr)
    x[:fi] *= np.linspace(0, 1, fi)
    x[-fo:] *= np.linspace(1, 0, fo)
    pcm = np.clip(np.round(x * 32767.0), -32768, 32767).astype(np.int16)
    with wave.open(path, "wb") as w:
        w.setnchannels(1)
        w.setsampwidth(2)
        w.setframerate(sr)
        w.writeframes(pcm.tobytes())


def pitch_shift(x, ratio):
    idx = np.arange(0.0, len(x) - 1.001, ratio)
    return np.interp(idx, np.arange(len(x)), x)


def build_audition(opt):
    prefix = opt + "_"
    ching, _ = read_wav_i16(os.path.join(SRC, "coin_%sching.wav" % prefix))
    out = np.zeros(int(2.6 * SR))
    out[:len(ching)] += ching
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
    w = np.hanning(len(x))
    spec = np.abs(np.fft.rfft(x * w))
    f = np.fft.rfftfreq(len(x), 1.0 / SR)
    return {"dur_s": round(len(x) / SR, 3), "peak": round(float(np.max(np.abs(x))), 3), "rms": round(rms, 4),
            "centroid_hz": round(float((spec * f).sum() / max(1e-9, spec.sum())), 1)}


def encode_video(opt, out_name):
    src = os.path.join(CAP, opt.upper(), "f%08d.png")
    wav = os.path.join(CAP, opt.upper(), "f.wav")
    dst = os.path.join(OUT, "videos", out_name)
    run([FFMPEG, "-y", "-hide_banner", "-loglevel", "error", "-framerate", "30", "-start_number", "0",
         "-i", src, "-i", wav, "-frames:v", str(TRIM_FRAMES),
         "-c:v", "libx264", "-preset", "slow", "-crf", "20", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2", "-shortest",
         "-movflags", "+faststart", dst])


def recorded_audio_events(opt):
    p = os.path.join(CAP, opt.upper(), "f.wav")
    sr, x = wavfile.read(p)
    x = x.astype(np.float64) / 2147483648.0
    if x.ndim > 1:
        x = x.mean(axis=1)
    hp = signal.sosfilt(signal.butter(4, 1800.0, btype="highpass", fs=sr, output="sos"), x)
    hop = int(sr * 0.02)
    env = np.array([np.sqrt(np.mean(hp[i:i + hop] ** 2)) for i in range(0, len(hp) - hop, hop)])
    base = float(np.median(env))
    idx = int(np.argmax(env))
    return {"wav_dur_s": round(len(x) / sr, 3), "wav_peak": round(float(np.max(np.abs(x))), 3),
            "hf_peak_time_s": round(idx * hop / sr, 2),
            "hf_peak_over_median": round(float(env[idx] / max(base, 1e-6)), 2)}


def make_contact():
    frames = [178, 228, 244, 290]
    w, h = 240, 427
    s = Image.new("RGB", (len(frames) * w + 170, len(ORDER) * h), (14, 12, 10))
    dr = ImageDraw.Draw(s)
    labels = {178: "moeda: brilho/estrela", 228: "detonacao (ching)", 244: "fitas (clinks)", 290: "contador"}
    for c, f in enumerate(frames):
        dr.text((170 + c * w + 6, 6), labels[f], fill=(255, 230, 160))
    for r, opt in enumerate(ORDER):
        dr.text((8, r * h + 10), LABELS[opt][0], fill=(255, 200, 90))
        for c, f in enumerate(frames):
            p = os.path.join(CAP, opt.upper(), "f%08d.png" % f)
            if not os.path.exists(p):
                continue
            s.paste(Image.open(p).convert("RGB").resize((w, h)), (170 + c * w, r * h))
            dr.text((170 + c * w + 4, r * h + 4), "%s f%d" % (opt.upper(), f), fill=(255, 240, 120))
    s.save(os.path.join(OUT, "img", "contato_a1a2a3.jpg"), quality=88)


def make_waveforms(auditions):
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    fig, axes = plt.subplots(4, 1, figsize=(13, 8.2), sharex=True)
    fig.patch.set_facecolor("#140e09")
    for ax, opt in zip(axes, ORDER):
        x = auditions[opt]
        t = np.arange(len(x)) / SR
        ax.set_facecolor("#1c140d")
        ax.plot(t, x, lw=0.5, color="#f2b04a")
        ax.set_xlim(0, 2.2)
        ax.set_ylim(-0.95, 0.95)
        st = wav_stats(x)
        ax.set_title("%s - %s  |  %.2f s  RMS %.3f  centro %.0f Hz" % (opt.upper(), LABELS[opt][1], st["dur_s"], st["rms"], st["centroid_hz"]),
                     fontsize=9.5, color="#f6ead0", loc="left")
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


CARD_SUB = {
    "a": "Refer&ecirc;ncia escolhida como base: alavanca + sino FM E6/B6/E7 + 26 moedas caindo na bandeja de a&ccedil;o (cascata ~0,75 s, afinando at&eacute; 5 moedinhas no fim). Clink de 0,38 s: moeda pesada na bandeja de a&ccedil;o, placa de 15 modos + quique.",
    "a1": "Mais longa e cheia: <b>40 moedas em duas ondas</b> rolando de 0,05 a ~1,2 s + 6 moedinhas pulando no fim (1,16&ndash;1,46 s). O sino fica atr&aacute;s (FM mais suave, s&oacute; E6/B6), sem mascarar a cascata. Clinks de 0,44 s com mais cauda (anel 0,135 s).",
    "a2": "Sino na frente: <b>fanfarra FM ascendente B5 E6 G#6 B6</b> com slapback de 38 ms e ping E7, mais 12 moedas leves de apoio concentradas at&eacute; ~0,55 s. Clinks curtos e &ldquo;ting&rdquo; (0,25 s) com camada de sininho FM; mais arcade/jackpot, menos cascata longa.",
    "a3": "Pesada e escura: alavanca dupla de <b>96 + 158 Hz</b>, sino FM granulado em E5/B5/E6 (ratio 2.0, satura&ccedil;&atilde;o 1,5), <b>18 moedas grossas</b> no primeiro meio segundo + 4 rolando devagar; sala com passa-baixa em 3,8 kHz. Clinks pesados (0,36 s, f0 932&ndash;1319 Hz, corpo 0,62, drive 1,5).",
}


def main():
    os.makedirs(os.path.join(OUT, "videos"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "audio"), exist_ok=True)
    os.makedirs(os.path.join(OUT, "img"), exist_ok=True)
    metrics = {"date": "2026-12-19", "feature": "variations of coin sound option A (slot cascade)",
               "probe": "tests/probe_coin_sfx_video.gd", "flag": "--coin-sfx=a|a1|a2|a3",
               "video": {"frames": TRIM_FRAMES, "fps": 30, "resolution": "450x800", "fx_look": "c random arcs",
                         "note": "real in-game audio with music at the normal mix (Movie Maker PNG+WAV)"},
               "sounds": {}, "recorded_in_game": {}}
    auditions = {}
    for opt in ORDER:
        x = build_audition(opt)
        auditions[opt] = x
        write_wav_i16(os.path.join(OUT, "audio", "%s_audition.wav" % opt), x)
        ching, _ = read_wav_i16(os.path.join(SRC, "coin_%s_ching.wav" % opt))
        clink, _ = read_wav_i16(os.path.join(SRC, "coin_%s_clink_0.wav" % opt))
        metrics["sounds"][opt] = {"label": LABELS[opt][0], "audition": wav_stats(x), "ching": wav_stats(ching),
                                  "clink_0": wav_stats(clink)}
    encode_video("a", "som_a.mp4")
    for opt in ("a1", "a2", "a3"):
        encode_video(opt, "som_%s.mp4" % opt)
    for opt in ORDER:
        metrics["recorded_in_game"][opt] = recorded_audio_events(opt)
    make_contact()
    make_waveforms(auditions)
    with open(os.path.join(OUT, "metricas.json"), "w", encoding="utf-8") as f:
        json.dump(metrics, f, ensure_ascii=False, indent=2)

    cards = []
    names = {"a": "A &middot; original (refer&ecirc;ncia)", "a1": "A1 &middot; Cascata longa",
             "a2": "A2 &middot; Sino campe&atilde;o", "a3": "A3 &middot; Cascata pesada"}
    for opt in ORDER:
        st = metrics["sounds"][opt]
        rg = metrics["recorded_in_game"][opt]
        cards.append("""
<div class="look">
  <h3>%s</h3>
  <p class="sub">%s</p>
  <video src="videos/som_%s.mp4" controls playsinline preload="metadata"></video>
  <div class="cap">V&iacute;deo no jogo (com m&uacute;sica)</div>
  <audio controls preload="none" src="audio/%s_audition.wav"></audio>
  <div class="cap">Audi&ccedil;&atilde;o isolada: ching em 0 s + 4 clinks subindo de tom.</div>
  <ul class="cap">
    <li>Ching: %.2f s, RMS %.3f, centro %.0f Hz</li>
    <li>Clink 0: %.2f s, RMS %.3f, centro %.0f Hz</li>
    <li>No v&iacute;deo: pico HF/mediana %.1f&times; em %.2f s; pico da mix %.3f</li>
  </ul>
</div>""" % (names[opt], CARD_SUB[opt], opt, opt, st["ching"]["dur_s"], st["ching"]["rms"], st["ching"]["centroid_hz"],
             st["clink_0"]["dur_s"], st["clink_0"]["rms"], st["clink_0"]["centroid_hz"],
             rg["hf_peak_over_median"], rg["hf_peak_time_s"], rg["wav_peak"]))

    html = """<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - variacoes da opcao A (cascata de caca-niquel): A1, A2, A3</title>
<style>
  :root { --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }
  * { box-sizing:border-box; }
  body { margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }
  header { padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }
  h1 { margin:0 0 6px; font-size:29px; color:var(--gold); font-weight:normal; }
  h1 em { color:var(--hot); }
  h2 { margin:32px 0 10px; font-size:22px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }
  h3 { margin:0 0 4px; font-size:20px; color:var(--hot); font-weight:normal; }
  .wrap { padding:0 32px 60px; max-width:1400px; }
  .sub { color:var(--dim); font-size:14px; }
  .cap { color:var(--dim); font-size:12px; margin-top:3px; }
  .note { background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }
  .looks { display:grid; grid-template-columns:repeat(2,1fr); gap:18px; margin-top:16px; }
  .look { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; }
  .look video { width:100%; height:auto; display:block; background:#000; border:1px solid #000; border-radius:4px; }
  .look audio { width:100%; margin-top:8px; }
  ul { margin:4px 0 6px 18px; padding:0; }
  li { margin:2px 0; }
  code { background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }
  .wide { max-width:1120px; width:100%; display:block; border:1px solid var(--line); border-radius:4px; }
  table { border-collapse:collapse; width:100%; font-size:14px; margin:8px 0 12px; }
  th, td { text-align:left; border-bottom:1px solid var(--line); padding:6px 8px; vertical-align:top; }
  th { color:var(--gold); font-weight:normal; }
</style>
</head>
<body>
<header>
  <h1>Op&ccedil;&atilde;o A (cascata de ca&ccedil;a-n&iacute;quel): <em>3 varia&ccedil;&otilde;es A1, A2, A3</em></h1>
  <div class="sub">Egistone &middot; 2026-12-19 &middot; mesma pessoa/coisa da op&ccedil;&atilde;o A escolhida como base: v&iacute;deos do jogo real (Movie Maker PNG+WAV, 30 fps, 450&times;800, 13,67 s) com &aacute;udio real + audi&ccedil;&otilde;es isoladas. Flag: <code>--coin-sfx=a1|a2|a3</code> (al&eacute;m de <code>a</code>).</div>
</header>
<div class="wrap">
<div class="note"><b>Decis&atilde;o do criador: op&ccedil;&atilde;o A original, nenhuma destas 3.</b> A foi implementada como padr&atilde;o do jogo (<code>coin_ching</code> / <code>coin_clink_0..3</code> = bytes de <code>coin_a_*</code>; sem flag toca A). A1, A2 e A3 n&atilde;o foram adotadas e ficam apenas como audi&ecirc;ncias atr&aacute;s de <code>--coin-sfx=a1|a2|a3</code>. O julgamento visual/sonoro &eacute; do criador.</div>
<div class="looks">__CARDS__
</div>
<h2>Formas de onda das audi&ccedil;&otilde;es</h2>
<img class="wide" src="audio_waveforms.png" alt="Waveforms A, A1, A2, A3">
<h2>Contato dos v&iacute;deos (moeda &middot; detona&ccedil;&atilde;o &middot; fitas &middot; contador)</h2>
<img class="wide" src="img/contato_a1a2a3.jpg" alt="Contato A, A1, A2, A3">
<h2>Estado</h2>
<table>
  <tr><th>Item</th><th>Resultado</th></tr>
  <tr><td>Testes</td><td><code>test_coin_block</code> 35 ok, 0 falhas (time stop e demais testes sem altera&ccedil;&atilde;o)</td></tr>
  <tr><td>Sons (WAV)</td><td><code>coin_a1_*</code>, <code>coin_a2_*</code>, <code>coin_a3_*</code> em <code>assets/audio/duat/</code>; gerador <code>tools/audio/coin_sfx_options.py</code></td></tr>
  <tr><td>V&iacute;deos/audios</td><td>PNG+WAV brutos em <code>captures/coin_sfx/{A1,A2,A3}/</code> (fora do repo); p&aacute;gina gerada por <code>tools/art/make_coin_sfx_a_var_review.py</code></td></tr>
  <tr><td>Arquivos alterados</td><td><code>tools/audio/coin_sfx_options.py</code>, <code>scripts/game_3d.gd</code> (flag aceita a1/a2/a3), WAVs novos, <code>tools/art/make_coin_sfx_a_var_review.py</code>, <code>docs/art-previews/moeda-sons-a-var-2026-12-19/</code></td></tr>
  <tr><td>Git</td><td>nada commitado nem enviado</td></tr>
</table>
<div class="note">Decis&atilde;o registrada: A original implementada como padr&atilde;o; A1&ndash;A3 n&atilde;o adotadas.</div>
</div>
</body>
</html>""".replace("__CARDS__", "".join(cards))
    with open(os.path.join(OUT, "index.html"), "w", encoding="utf-8") as f:
        f.write(html)
    print("done", {k: v["hf_peak_over_median"] for k, v in metrics["recorded_in_game"].items()})


if __name__ == "__main__":
    main()
