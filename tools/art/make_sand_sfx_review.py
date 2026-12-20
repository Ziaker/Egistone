"""Records the in-game audition videos for the 3 negative sand block SFX options and builds the review page.

Takes (same script, only the SFX changes):
  atual  no candidate: the game's current fallback (wear silent, shatter 1.3x -11 dB on crumble, 1.35x -6 dB on wave)
  A      --wav_wear/--wav_crumble = option A "Areia Seca" (docs/art-previews/areia-som-3-opcoes-2026-12-19/audio/a_*.wav)
  B      option B "Ampulheta"
  C      option C "Pedra Esfarelando"
Each take is recorded with Godot Movie Maker (PNG + WAV, 30 fps, 720x1280) in a temp folder outside the repo (the
window overrides of project.godot are switched to 720x1280 during each recording and restored byte a byte), trimmed to
start 2 s before the sand wave, encoded to H.264+AAC and embedded in the review page.

Run: python tools/art/make_sand_sfx_review.py
"""
import html
import json
import os
import shutil
import subprocess
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GODOT = os.path.join(ROOT, "Godot_v4.7.2-stable_win64.exe")
PROJ = os.path.join(ROOT, "project.godot")
PAGE = os.path.join(ROOT, "docs", "art-previews", "areia-som-3-opcoes-2026-12-19")
AUD = os.path.join(PAGE, "audio")
VID = os.path.join(PAGE, "video")
IMG = os.path.join(PAGE, "img")
TMP = r"C:\Users\zerke\AppData\Local\Temp\opencode\sand_sfx"
FFMPEG = shutil.which("ffmpeg") or r"C:\Users\zerke\go\bin\ffmpeg.exe"

OPTIONS = [
    ("atual", "Atual · shatter 1,3× −11 dB", "O que o jogo toca hoje: o desgaste por troca é <b>mudo</b> (só partículas e vibração); o desfazer em areia e a onda tocam o <code>shatter</code> comum de pedra, agudo e curto. No vídeo, a onda toca <code>shatter</code> 1,35× −6 dB e o desfazer 1,3× −11 dB.",
     None, None),
    ("a", "A · Areia Seca", "<b>Chiado granular seco</b>: grãos finos de areia (2–8 kHz) sobre uma cama de ruído suave, sem estalo de pedra; ataque rápido (~10 ms) e cauda que rareia em grãos isolados. É o mais &ldquo;areia pura&rdquo; e o mais brilhante dos três.",
     "a_wear.wav", "a_crumble.wav"),
    ("b", "B · Ampulheta (escolhida · implementada)", "<b>Toque de pedra + fluxo de areia</b>: um <i>toc</i> macio aos 0 ms (150–300 Hz), seguido de um fio de areia caindo (banda média 0,9–4 kHz com ondulação de fluxo), corpo grave quente (110–320 Hz) e alguns grãos soltos no fim. Meio-termo entre pedra e areia.",
     "b_wear.wav", "b_crumble.wav"),
    ("c", "C · Pedra Esfarelando", "<b>Pedra rachando e virando areia</b>: estalo de pedra em 4 lascas + baque grave (92/175 Hz) aos 0 ms, entulho mais pesado (grãos de 5–12 ms em 400–2300 Hz), jorro largo de areia (1,6–8,5 kHz) e grãos que assentam em bicos separados até 0,9 s. O mais encorpado e &ldquo;bloco se desfazendo&rdquo;.",
     "c_wear.wav", "c_crumble.wav"),
]


def read_wav(path):
    with wave.open(path, "rb") as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        raw = w.readframes(w.getnframes())
    x = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)
    return x, sr


def record_take(key, wav_wear, wav_crumble):
    d = os.path.join(TMP, key)
    if os.path.isdir(d):
        shutil.rmtree(d)
    os.makedirs(d, exist_ok=True)
    # native window 450x800 (project.godot override): Movie Maker records at window size; faster than 720x1280
    try:
        cmd = [GODOT, "--path", ROOT, "--write-movie", os.path.join(d, "f.png"), "--fixed-fps", "30",
               "-s", "res://tests/probe_sand_sfx.gd", "--"]
        if wav_wear is not None:
            cmd += ["--wav_wear=res://docs/art-previews/areia-som-3-opcoes-2026-12-19/audio/" + wav_wear,
                    "--wav_crumble=res://docs/art-previews/areia-som-3-opcoes-2026-12-19/audio/" + wav_crumble]
        r = subprocess.run(cmd, cwd=ROOT, capture_output=True, text=True, encoding="utf-8", errors="replace", timeout=420)
        for ln in (r.stdout or "").splitlines():
            if ln.startswith("EVENT") or "ERROR" in ln or "TIMEOUT" in ln or "NO SAND" in ln or "BAD WAV" in ln:
                print("  ", ln)
    finally:
        pass
    cues = {}
    cp = os.path.join(d, "cues.txt")
    if os.path.exists(cp):
        for ln in open(cp, encoding="utf-8").read().splitlines():
            if "=" in ln:
                k, v = ln.split("=", 1)
                cues[k.strip()] = v.strip()
    return d, cues


def make_mp4(d, cues, out_path):
    frames = sorted(f for f in os.listdir(d) if f.startswith("f") and f.endswith(".png"))
    n = len(frames)
    wave_f = int(cues.get("wave", "-1") or -1)
    start_f = max(0, (wave_f if wave_f > 0 else 60) - 60)   # 2 s before the wave
    start_s = start_f / 30.0
    cmd = [FFMPEG, "-y", "-framerate", "30", "-start_number", "0", "-i", os.path.join(d, "f%08d.png"),
           "-ss", "%.4f" % start_s, "-i", os.path.join(d, "f.wav"),
           "-vf", "select=gte(n\\,%d),setpts=N/30/TB" % start_f, "-af", "asetpts=PTS-STARTPTS",
           "-r", "30", "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-c:a", "aac", "-b:a", "128k",
           "-shortest", out_path]
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    print("  mp4", os.path.basename(out_path), r.returncode, os.path.getsize(out_path) if os.path.exists(out_path) else 0, "frames", n, "start", start_f)
    return start_f, n


def contact_sheet(d, cues, out_path, label):
    wave_f = int(cues.get("wave", "0") or 0)
    swap_fs = json.loads(cues.get("swaps", "[]").replace("(", "[").replace(")", "]")) if cues.get("swaps") else []
    crumble_f = int(cues.get("crumble_frame", "0") or 0)
    start_f = max(0, wave_f - 60)
    marks = [("card areia ×3", wave_f - 22), ("onda + banner", wave_f + 12), ("3 blocos no topo", wave_f + 58)]
    if len(swap_fs) >= 2:
        marks.append(("1ª troca (wear)", swap_fs[0] + 6))
        marks.append(("2ª troca (wear)", swap_fs[1] + 6))
    if crumble_f > 0:
        marks.append(("desfaz em areia", crumble_f + 5))
    W, H = 270, 480
    cols = len(marks)
    sheet = Image.new("RGB", (W * cols, H + 24), (15, 12, 10))
    dr = ImageDraw.Draw(sheet)
    try:
        f = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 14)
    except Exception:
        f = ImageFont.load_default()
    for i, (lab, fi) in enumerate(marks):
        p = os.path.join(d, "f%08d.png" % max(0, fi))
        if not os.path.exists(p):
            continue
        im = Image.open(p).convert("RGB").resize((W, H), Image.LANCZOS)
        sheet.paste(im, (i * W, 0))
        dr.text((i * W + 6, H + 3), lab, font=f, fill=(240, 230, 210))
    sheet.save(out_path, quality=88)


def main():
    for p in (VID, IMG, AUD):
        os.makedirs(p, exist_ok=True)
    metrics = {m["file"]: m for m in json.load(open(os.path.join(AUD, "metrics.json"), encoding="utf-8"))}
    takes = {}
    for key, title, desc, wear, crumble in OPTIONS:
        print("recording", key)
        d, cues = record_take(key, wear, crumble)
        takes[key] = (d, cues)
        mp4 = os.path.join(VID, "ingame_%s.mp4" % key)
        make_mp4(d, cues, mp4)
        contact_sheet(d, cues, os.path.join(IMG, "contato_%s.jpg" % key), key)
        # poster: the wave frame
        wf = int(cues.get("wave", "0") or 0)
        pp = os.path.join(d, "f%08d.png" % (wf + 10))
        if os.path.exists(pp):
            Image.open(pp).convert("RGB").save(os.path.join(IMG, "poster_%s.jpg" % key), quality=86)
        with open(os.path.join(IMG, "cues_%s.json" % key), "w", encoding="utf-8") as fh:
            json.dump(cues, fh, indent=2)
    build_html(metrics)
    print("page built")


def fmt(v, n=2):
    return ("%." + str(n) + "f") % float(v)


def build_html(metrics):
    def m(fn):
        return metrics[fn]
    cards = []
    for key, title, desc, wear, crumble in OPTIONS:
        vid = "video/ingame_%s.mp4" % key
        poster = "img/poster_%s.jpg" % key
        audio_html = ""
        stat_rows = ""
        if wear is not None:
            mw, mc = m(wear), m(crumble)
            audio_html = f"""
    <div class="cap" style="margin-top:8px"><b>wear</b> (troca) — WAV 44,1 kHz mono 16-bit, pico 0,85</div>
    <audio controls preload="none" src="audio/{wear}"></audio>
    <ul class="cap">
      <li>Duração {fmt(mw['dur'])} s &middot; RMS {fmt(mw['rms'], 3)} &middot; crista {fmt(mw['crest_db'], 1)} dB &middot; centro {mw['centroid_hz']} Hz &middot; &gt;2,5 kHz: {fmt(mw['pct_gt_2500'], 1)}%</li>
    </ul>
    <div class="cap"><b>crumble</b> (desfazer / onda) — WAV 44,1 kHz mono 16-bit, pico 0,85</div>
    <audio controls preload="none" src="audio/{crumble}"></audio>
    <ul class="cap">
      <li>Duração {fmt(mc['dur'])} s &middot; RMS {fmt(mc['rms'], 3)} &middot; crista {fmt(mc['crest_db'], 1)} dB &middot; centro {mc['centroid_hz']} Hz &middot; &gt;2,5 kHz: {fmt(mc['pct_gt_2500'], 1)}% &middot; &lt;250 Hz: {fmt(mc['pct_lt_250'], 2)}%</li>
    </ul>"""
        else:
            ma = m("atual_crumble.wav")
            audio_html = f"""
    <div class="cap" style="margin-top:8px"><b>atual</b> — só existe o desfazer (shatter 1,3× −11 dB); o wear é mudo</div>
    <audio controls preload="none" src="audio/atual_crumble.wav"></audio>
    <ul class="cap">
      <li>Duração {fmt(ma['dur'])} s &middot; pico {fmt(ma['peak'], 3)} &middot; RMS {fmt(ma['rms'], 3)} &middot; centro {ma['centroid_hz']} Hz</li>
    </ul>"""
        cards.append(f"""
  <div class="look">
    <h3>{html.escape(title)}</h3>
    <p class="sub">{desc}</p>
    <video src="{vid}" controls playsinline preload="metadata" poster="{poster}"></video>
    <div class="cap">Vídeo no jogo (onda de areia + 3 trocas + desfazer; mesmo roteiro nos 4 vídeos, só muda o SFX)</div>
    {audio_html}
    <figure style="margin:8px 0 0"><img src="img/contato_{key}.jpg" alt="Contact sheet {key}"><figcaption class="cap">Momentos do vídeo: card ×3, onda + banner, blocos no topo, 1ª e 2ª troca, desfazer.</figcaption></figure>
  </div>""")
    page = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - SFX do bloco de areia: 3 opções (A/B/C)</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:28px; color:var(--gold); font-weight:normal; }}
  h1 em {{ color:var(--hot); }}
  h2 {{ margin:32px 0 10px; font-size:22px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }}
  h3 {{ margin:0 0 4px; font-size:20px; color:var(--hot); font-weight:normal; }}
  p {{ margin:6px 0; }}
  .wrap {{ padding:0 32px 60px; max-width:1500px; }}
  .sub {{ color:var(--dim); font-size:14px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }}
  .note.wait {{ border-left-color:#8d63d6; }}
  .looks {{ display:grid; grid-template-columns:repeat(4,1fr); gap:16px; margin-top:16px; }}
  .look {{ background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; }}
  .look video {{ width:100%; height:auto; display:block; background:#000; border:1px solid #000; border-radius:4px; }}
  .look audio {{ width:100%; margin-top:4px; }}
  .look img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  .cap {{ color:var(--dim); font-size:12px; margin-top:3px; }}
  ul {{ margin:4px 0 6px 18px; padding:0; }}
  li {{ margin:2px 0; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  table {{ border-collapse:collapse; width:100%; font-size:14px; margin:8px 0 12px; }}
  th, td {{ text-align:left; border-bottom:1px solid var(--line); padding:6px 8px; vertical-align:top; }}
  th {{ color:var(--gold); font-weight:normal; }}
  .wide {{ max-width:1200px; width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  @media (max-width:1200px) {{ .looks {{ grid-template-columns:repeat(2,1fr); }} }}
  @media (max-width:640px) {{ .looks {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>Bloco de areia: <em>3 opções de SFX (A/B/C)</em> + o que toca hoje</h1>
  <div class="sub">Egistone &middot; 2026-12-19 &middot; vídeos do jogo real (Movie Maker: PNG + WAV, 30 fps, 450&times;800, janela nativa) com áudio real misturado à música + audições isoladas. Cada opção tem <b>wear</b> (troca que desgasta o véu) e <b>crumble</b> (bloco se desfaz em areia na 3ª troca e na onda). O mesmo roteiro nos 4 vídeos: card de areia ×3 &rarr; onda + banner AREIA CAINDO! &rarr; blocos assentam &rarr; 1ª e 2ª troca (wear) &rarr; 3ª troca (wear + crumble).</div>
</header>
<div class="wrap">

<p class="note"><b>Escolha do criador: opção B · Ampulheta implementada (aprovada em 2026-12-19).</b> O wear da troca agora toca <code>sand_wear.wav</code> (= <code>b_wear.wav</code>) a &minus;3 dB e o desfazer/onda toca <code>sand_crumble.wav</code> (= <code>b_crumble.wav</code>: &minus;1 dB no desfazer, 0,86× &minus;4 dB na onda), no lugar do <code>shatter</code> de fallback e do wear mudo. Em <code>scripts/game_3d.gd</code>: <code>_on_sand_worn()</code> chama <code>_sfx("sand_wear", 1.0, -3.0)</code>, <code>_on_sand_crumbled()</code> chama <code>_sfx("sand_crumble", 1.0, -1.0)</code> e a onda de areia chama <code>_sfx("sand_crumble", 0.86, -4.0)</code>; <code>scripts/sound_mix.gd</code> mapeia <code>sand_wear &rarr; swap</code> e <code>sand_crumble &rarr; shatter</code>. As opções A e C continuam só como audiência nesta página. Os vídeos desta página foram regravados com o banner/card corrigidos (amarelo queimado fosco com filtro de areia).</p>

<h2>As 3 opções + o que toca hoje (vídeo no jogo e áudio isolado)</h2>
<div class="looks">
{''.join(cards)}
</div>

<h2>Formas de onda (wear e crumble de cada opção)</h2>
<img class="wide" src="audio/espectrogramas.png" alt="Formas de onda A/B/C wear e crumble">
<div class="cap">A = chiado granular seco e brilhante; B = toque + fio de areia com corpo grave; C = estalo de pedra + baque + entulho + jorro de areia com grãos que assentam.</div>

<h2>Espectrogramas (80 Hz – 12 kHz, mesma escala)</h2>
<img class="wide" src="audio/espectrogramas_freq.png" alt="Espectrogramas A/B/C wear e crumble">
<div class="cap">Repare no corpo grave de B (110–320 Hz) e de C (92–175 Hz) e na ausência de graves em A; em C o estalo de pedra aparece como faixas verticais nos primeiros 50 ms.</div>

<h2>Como foi feito</h2>
<table>
  <tr><th>Item</th><th>Detalhe</th></tr>
  <tr><td>Gerador</td><td><code>tools/audio/sand_sfx.py</code> — síntese do zero (NumPy/SciPy, sem samples), 44,1 kHz mono 16-bit, pico 0,85: <code>a_wear/a_crumble</code>, <code>b_wear/b_crumble</code>, <code>c_wear/c_crumble</code>, <code>atual_crumble.wav</code> (shatter reamostrado 1,3× e &minus;11 dB), <code>metrics.json</code>, <code>espectrogramas.png</code> e <code>espectrogramas_freq.png</code> em <code>audio/</code>.</td></tr>
  <tr><td>Probe do jogo real</td><td><code>tests/probe_sand_sfx.gd</code>: dispara a onda de areia de verdade (card + banner + queda), espera assentar, acha um bloco de areia cuja troca não forma match e chama <code>board.try_swap</code> 3 vezes. Sem <code>--wav_*</code> toca o fallback atual; com <code>--wav_wear/--wav_crumble</code> apaga <code>game.sfx["shatter"]</code> e toca os candidatos no bus SFX (wear a &minus;3 dB na troca; crumble a &minus;1 dB no desfazer e 0,86× &minus;4 dB na onda).</td></tr>
  <tr><td>Gravação e página</td><td><code>tools/art/make_sand_sfx_review.py</code>: grava os 4 takes (atual, A, B, C) com Movie Maker na janela nativa 450&times;800 (30 fps, PNG + WAV), corta 2 s antes da onda, gera os mp4 (H.264+AAC), contact sheets, pôsteres e esta página.</td></tr>
  <tr><td>Integração (feita, opção B)</td><td><code>assets/audio/duat/sand_wear.wav</code> (= <code>b_wear.wav</code>) e <code>assets/audio/duat/sand_crumble.wav</code> (= <code>b_crumble.wav</code>); <code>game_3d._on_sand_worn()</code> toca <code>sand_wear</code> (&minus;3 dB), <code>_on_sand_crumbled()</code> toca <code>sand_crumble</code> (&minus;1 dB) e a onda toca <code>sand_crumble</code> (0,86× &minus;4 dB); canais em <code>scripts/sound_mix.gd</code> (<code>sand_wear &rarr; swap</code>, <code>sand_crumble &rarr; shatter</code>). Teste: <code>test_sand_block.gd</code>.</td></tr>
</table>

</div>
</body>
</html>
"""
    with open(os.path.join(PAGE, "index.html"), "w", encoding="utf-8") as fh:
        fh.write(page)


if __name__ == "__main__":
    main()
