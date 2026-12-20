"""Builds the review page for the 3 phase-end card-PICK sound options (A/B/C) with in-game videos.

Inputs:
  docs/art-previews/escolha-carta-som-3-opcoes-2026-12-19/audio/{current_pick,option_a_selo,option_b_pedra,option_c_asa}.wav
    + metrics.json + espectrogramas.png (tools/audio/relic_pick_sfx.py)
  captures/relic_pick_sfx/{atual,A,B,C}/f%08d.png + f.wav + cues.txt
    (tests/probe_relic_pick_sfx.gd, Movie Maker, 30 fps, 720x1280 capture -> 450x800 PNG)
Outputs (in docs/art-previews/escolha-carta-som-3-opcoes-2026-12-19/):
  video/ingame_{atual,a_selo,b_pedra,c_asa}.mp4, img/poster_ingame.jpg, img/modal_cartas.jpg,
  img/contato_ingame.jpg, index.html

Run: python tools/art/make_relic_pick_review.py
"""
import json
import os
import re
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "escolha-carta-som-3-opcoes-2026-12-19")
AUD = os.path.join(PAGE, "audio")
CAP = os.path.join(ROOT, "captures", "relic_pick_sfx")

FONT_TITLE = os.path.join(ROOT, "assets", "fonts", "YoungSerif-Regular.ttf")
FONT_BODY = os.path.join(ROOT, "assets", "fonts", "Jura-Medium.ttf")

# Movie Maker audio runs ~23 ms ahead of the PNG frames (measured by cross-correlating the candidate with f.wav
# in every take: onset 4.643 s vs click frame 4.667 s).
AUDIO_LEAD = 0.023
PRE_FRAMES = 78      # frames kept before the click frame (2.6 s)
POST_FRAMES = 88     # frames kept after the click frame (2.93 s); takes have 209 frames, click at 140 -> 62..208 = 147

BG = (20, 14, 9)
GOLD = (242, 176, 74)
CREAM = (246, 234, 208)


def run(cmd):
    subprocess.run(cmd, check=True)


def read_cues(take):
    cues = {}
    with open(os.path.join(CAP, take, "cues.txt"), "r", encoding="utf-8") as fh:
        for line in fh:
            if "=" in line:
                k, v = line.strip().split("=", 1)
                cues[k] = v
    return cues


def lufs_peak(path):
    p = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-filter_complex", "ebur128=peak=true", "-f", "null", "-"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    text = p.stderr
    i_m = re.findall(r"I:\s+(-?[0-9.]+)\s+LUFS", text)
    p_m = re.findall(r"Peak:\s+(-?[0-9.]+)\s+dBFS", text)
    return (float(i_m[-1]) if i_m else None, float(p_m[-1]) if p_m else None)


def encode_ingame(take, click_f, first_frame, n_frames, out_name):
    src = os.path.join(CAP, take, "f%08d.png")
    wav = os.path.join(CAP, take, "f.wav")
    dst = os.path.join(PAGE, "video", out_name)
    audio_ss = first_frame / 30.0 - AUDIO_LEAD
    run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-framerate", "30", "-start_number", str(first_frame),
         "-i", src, "-ss", "%.6f" % audio_ss, "-i", wav, "-frames:v", str(n_frames),
         "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2", "-shortest", "-movflags", "+faststart", dst])
    return dst


def frame_img(take, f):
    return Image.open(os.path.join(CAP, take, "f%08d.png" % f)).convert("RGB")


def make_contact(click_f):
    frames = [click_f - 36, click_f - 4, click_f + 9, click_f + 22, click_f + 46]
    rows = [("atual", "Atual"), ("A", "A Selo Dourado"), ("B", "B Pedra Rachando"), ("C", "C Asa de Luz")]
    cw, ch = 176, 313
    pad, head, top = 8, 26, 8
    W = pad + (cw + pad) * len(frames)
    H = top + (ch + head + pad) * len(rows)
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    f_small = ImageFont.truetype(FONT_BODY, 14)
    f_head = ImageFont.truetype(FONT_TITLE, 15)
    for c, f in enumerate(frames):
        x = pad + c * (cw + pad)
        d.text((x + 2, top - 2), "f%d  (clique%+d)" % (f, f - click_f), font=f_small, fill=CREAM)
    for r, (take, lab) in enumerate(rows):
        y = top + head + r * (ch + head + pad)
        for c, f in enumerate(frames):
            x = pad + c * (cw + pad)
            im = frame_img(take, f).resize((cw, ch), Image.LANCZOS)
            sheet.paste(im, (x, y + head))
            d.rectangle([x - 1, y + head - 1, x + cw, y + head + ch], outline=(74, 58, 44))
        d.text((pad + 2, y + 2), lab, font=f_head, fill=GOLD)
    out = os.path.join(PAGE, "img", "contato_ingame.jpg")
    sheet.save(out, quality=92)
    return out


def main():
    os.makedirs(os.path.join(PAGE, "video"), exist_ok=True)
    os.makedirs(os.path.join(PAGE, "img"), exist_ok=True)
    with open(os.path.join(AUD, "metrics.json"), "r", encoding="utf-8") as fh:
        metrics = json.load(fh)
    m = {x["file"]: x for x in metrics}

    takes = [("atual", "current_pick.wav", "ingame_atual.mp4"),
             ("A", "option_a_selo.wav", "ingame_a_selo.mp4"),
             ("B", "option_b_pedra.wav", "ingame_b_pedra.mp4"),
             ("C", "option_c_asa.wav", "ingame_c_asa.mp4")]
    click_f = None
    info = {}
    for take, wav, out_name in takes:
        cues = read_cues(take)
        click = int(cues["click"])
        end = int(cues["end"])
        if click_f is None:
            click_f = click
        first = click - PRE_FRAMES
        n = min(click + POST_FRAMES, end - 1) - first + 1
        dst = encode_ingame(take, click, first, n, out_name)
        vl, vp = lufs_peak(dst)
        info[take] = {"video": out_name, "frames": n, "first": first, "click_f": click, "vlufs": vl, "vpeak": vp,
                      "cues": cues}
        print(take, out_name, "frames", n, "first", first, "click", click, "video LUFS", vl, "peak", vp)

    # stills for the page
    frame_img("A", click_f - 4).save(os.path.join(PAGE, "img", "modal_cartas.jpg"), quality=93)
    frame_img("A", click_f + 13).save(os.path.join(PAGE, "img", "poster_ingame.jpg"), quality=93)
    make_contact(click_f)

    for fn in ["current_pick.wav", "option_a_selo.wav", "option_b_pedra.wav", "option_c_asa.wav"]:
        l, p = lufs_peak(os.path.join(AUD, fn))
        m[fn]["lufs"] = l
        m[fn]["true_peak"] = p

    # TODO page is written by the inline html builder below (render_page)
    render_page(m, info)
    print("page built at", os.path.join(PAGE, "index.html"))


def fmt_lufs(v):
    return ("%.1f" % v).replace(".", ",") if isinstance(v, (int, float)) else "-"


def render_page(m, info):
    cf = info["A"]["click_f"]

    def f(x):
        return ("%.3f" % x).replace(".", ",")

    def lufs_li(mm):
        return (f"<li>Dura&ccedil;&atilde;o {f(mm['dur'])} s &middot; pico {f(mm['peak'])} &middot; RMS {f(mm['rms'])} "
                f"&middot; crista {str(mm['crest_db']).replace('.', ',')} dB &middot; LUFS {fmt_lufs(mm.get('lufs'))}</li>")

    def spec_li(mm):
        return (f"<li>Centro espectral {mm['centroid_hz']} Hz &middot; &gt;3,5 kHz: {str(mm['pct_gt_3500']).replace('.', ',')}% "
                f"&middot; &gt;2,5 kHz: {str(mm['pct_gt_2500']).replace('.', ',')}%</li>")

    def aud_row(title, video, wav, pure_label, body, extra_li):
        mm = m[wav]
        return f"""
  <div class="look">
    <h3>{title}</h3>
    <p class="sub">{body}</p>
    <video src="video/{video}" controls playsinline preload="metadata" poster="img/poster_ingame.jpg"></video>
    <div class="cap">V&iacute;deo no jogo (clique no meio, som da op&ccedil;&atilde;o + m&uacute;sica e batidas de entrada Cards-A)</div>
    <audio controls preload="none" src="audio/{wav}"></audio>
    <div class="cap">{pure_label}</div>
    <ul class="cap">
      {lufs_li(mm)}
      {spec_li(mm)}
      {extra_li}
    </ul>
  </div>"""

    mm_b = m["option_b_pedra.wav"]
    mm_c = m["option_c_asa.wav"]
    cards = ""
    cards += aud_row(
        "Atual &middot; sun_full 1,15&times; &minus;4 dB",
        "ingame_atual.mp4", "current_pick.wav",
        "Som atual puro (como o jogo toca hoje: pitch 1,15 e &minus;4 dB)",
        "O que est&aacute; no jogo hoje: um <b>swell lento</b> (1,04 s; s&oacute; chega a 25% do volume em 129 ms e a 50% em 260 ms), escuro (centro 912 Hz, quase nada acima de 2,5 kHz). No v&iacute;deo mal se destaca sobre a m&uacute;sica.",
        "<li>Ataque: 25% do envelope em 129 ms, 50% em 260 ms</li>")
    cards += aud_row(
        "A &middot; Selo Dourado",
        "ingame_a_selo.mp4", "option_a_selo.wav",
        "Audi&ccedil;&atilde;o isolada (WAV 44,1 kHz mono 16-bit)",
        "<b>Carimbo dourado</b>: batida grave curta + estalo seco do selo aos 0 ms, seguida de um <b>acorde de sino em R&eacute; maior</b> (D4 corpo, D5 &rarr; A5 &rarr; D6 &rarr; F#6 a cada 18 ms) com parciais inarm&ocirc;nicos de sino at&eacute; ~10 kHz, mordida FM e brilhos agudos (E7, A7, F#7, D7) at&eacute; 0,40 s; 5 lascas de pedra bem suaves ao fundo.",
        "<li>Ataque imediato: 25% e 50% do envelope em menos de 1 ms</li>")
    cards += aud_row(
        "B &middot; Pedra Rachando (escolhida &middot; implementada)",
        "ingame_b_pedra.mp4", "option_b_pedra.wav",
        "Audi&ccedil;&atilde;o isolada (WAV 44,1 kHz mono 16-bit)",
        "<b>Pedra rachando</b>: aos 0 ms uma pancada de pedra ressonante (corpo 195&rarr;66 Hz + modos 705/1160 Hz + estalo), seguida de uma <b>cascata de ~36 lascas</b> (ru&iacute;dos em banda 1&ndash;5,6 kHz, densa at&eacute; 0,25 s e rareando at&eacute; 0,75 s) e chiado de areia; por cima um <b>anel quente em L&aacute; maior</b> (A4, C#5, E5, A5) confirma a tabuleta escolhida, mais um brilho E6.",
        f"<li>Ataque: 50% do envelope em {str(mm_b['time_to_50pct_env_ms']).replace('.', ',')} ms</li>")
    cards += aud_row(
        "C &middot; Asa de Luz",
        "ingame_c_asa.mp4", "option_c_asa.wav",
        "Audi&ccedil;&atilde;o isolada (WAV 44,1 kHz mono 16-bit)",
        "<b>Asa de luz</b>: toque curto aos 0 ms, <b>varredura de ar subindo</b> (cinco bandas de ru&iacute;do passando de 260&ndash;720 Hz a 2,4&ndash;5,2 kHz em ~0,13 s, com dois sopros de asa) que aterrissa num <b>repique brilhante em L&aacute; maior</b> (A4 corpo, A5, C#6, E6, A6) aos 116 ms, com lavagem de luz (ru&iacute;do 1,8&ndash;6,2 kHz) e brilhos (C#7, E7, A7, F#7) at&eacute; 0,42 s; 4 lascas de pedra discretas.",
        f"<li>Toque aos 0 ms (25% do pico em {str(mm_c['time_to_25pct_env_ms']).replace('.', ',')} ms); pico do repique aos 116 ms; 50% do envelope em {str(mm_c['time_to_50pct_env_ms']).replace('.', ',')} ms</li>")

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - som de escolha de carta ao finalizar a fase: 3 op&ccedil;&otilde;es (A/B/C)</title>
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
  .wrap {{ padding:0 32px 60px; max-width:1400px; }}
  .sub {{ color:var(--dim); font-size:14px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }}
  .looks {{ display:grid; grid-template-columns:repeat(4,1fr); gap:16px; margin-top:16px; }}
  .look {{ background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; }}
  .look video {{ width:100%; height:auto; display:block; background:#000; border:1px solid #000; border-radius:4px; }}
  .look audio {{ width:100%; margin-top:8px; }}
  .cap {{ color:var(--dim); font-size:12px; margin-top:3px; }}
  ul {{ margin:4px 0 6px 18px; padding:0; }}
  li {{ margin:2px 0; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  table {{ border-collapse:collapse; width:100%; font-size:14px; margin:8px 0 12px; }}
  th, td {{ text-align:left; border-bottom:1px solid var(--line); padding:6px 8px; vertical-align:top; }}
  th {{ color:var(--gold); font-weight:normal; }}
  .wide {{ max-width:1180px; width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  .mid {{ max-width:680px; width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  @media (max-width:1100px) {{ .looks {{ grid-template-columns:repeat(2,1fr); }} }}
  @media (max-width:640px) {{ .looks {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>Escolha de carta ao finalizar a fase: <em>3 op&ccedil;&otilde;es de som para o clique na carta (A/B/C)</em></h1>
  <div class="sub">Egistone &middot; 2026-12-19 &middot; v&iacute;deos do jogo real (Movie Maker: PNG + WAV, 30 fps, 720&times;1280, 4,9 s) com &aacute;udio real misturado &agrave; m&uacute;sica + audi&ccedil;&otilde;es isoladas. A fase termina, a laje &ldquo;Fase IV: uma rel&iacute;quia&rdquo; desce com as 3 tabuletas (Ampulheta de Areia comum, Cetro Was raro, Lente Solar lend&aacute;ria); as batidas de entrada (Cards-A) e o resto do som do jogo s&atilde;o os mesmos nos 4 v&iacute;deos &mdash; s&oacute; muda o som disparado no clique da carta do meio.</div>
</header>
<div class="wrap">

<h2>O que muda em cada v&iacute;deo (mesmo roteiro para atual, A, B e C)</h2>
<ul class="sub">
  <li>0&ndash;1,0 s: tabuleiro parado (fundo real da partida);</li>
  <li>1,07 s: abre o modal real de escolha de rel&iacute;quia da fase (<code>game_3d._open_relic_modal</code>) &mdash; a laje desce, as 3 tabuletas sobem, as batidas <b>Cards-A</b> tocam e o feixe de luz acende cada uma;</li>
  <li>2,60 s: <b>clique na tabuleta do meio</b> (Cetro Was) pelo pr&oacute;prio caminho de input do jogo &mdash; aqui toca o som: <b>atual</b> = <code>sun_full</code> 1,15&times; &minus;4 dB (o que est&aacute; no jogo); <b>A/B/C</b> = o candidato a 0 dB na mesma janela, com o som antigo silenciado;</li>
  <li>2,6&ndash;4,0 s: a escolhida sobe ao centro (1,15&times;) e as outras duas racham e se despeda&ccedil;am em lascas; a relíquia &eacute; aplicada (~4,0 s) e a tela volta ao tabuleiro.</li>
</ul>
<div class="note"><b>Escolha do criador: op&ccedil;&atilde;o B &middot; Pedra Rachando implementada.</b> O clique na carta de rel&iacute;quia ao finalizar a fase agora toca <code>card_pick.wav</code> (os mesmos bytes de <code>option_b_pedra.wav</code>) a 0 dB / pitch 1.0: <code>game_3d._pick_relic()</code> chama <code>_sfx("card_pick", 1.0, 0.0)</code> e o WAV vive em <code>assets/audio/duat/card_pick.wav</code>. O canal &ldquo;Escolha de carta (magia ou rel&iacute;quia)&rdquo; (<code>sun_full</code>) continua sendo o controle de volume dessa fam&iacute;lia (<code>scripts/sound_mix.gd</code>: <code>"card_pick": "sun_full"</code>). O criador estendeu a op&ccedil;&atilde;o B &agrave; escolha de melhoria de magia (2026-12-20): <code>_pick_upgrade()</code> tamb&eacute;m toca <code>_sfx("card_pick", 1.0, 0.0)</code> (antes <code>sun_full</code> 1,15&times; &minus;4 dB) e o canal <code>sun_full</code> segue como controle de volume das duas. As op&ccedil;&otilde;es A e C continuam s&oacute; como audi&ccedil;&atilde;o nesta p&aacute;gina.</div>

<h2>As 3 op&ccedil;&otilde;es + refer&ecirc;ncia atual (v&iacute;deo com som e audi&ccedil;&atilde;o isolada)</h2>
<div class="looks">
{cards}
</div>

<h2>Formas de onda e espectrogramas (mesma escala)</h2>
<img class="wide" src="audio/espectrogramas.png" alt="Formas de onda e espectrogramas do som atual e das op&ccedil;&otilde;es A, B e C">
<div class="cap">O atual &eacute; um morro lento e escuro; A, B e C atacam no instante do clique (linha do tempo do WAV puro). Repare em B a textura de lascas depois da pancada e em C a subida de ar antes do repique.</div>

<h2>Objetivo no jogo: o clique tem que aparecer sobre a m&uacute;sica</h2>
<table>
  <tr><th>Item</th><th>Atual</th><th>A &middot; Selo Dourado</th><th>B &middot; Pedra Rachando</th><th>C &middot; Asa de Luz</th></tr>
  <tr><td>Dura&ccedil;&atilde;o / ataque</td><td>{f(m['current_pick.wav']['dur'])} s, lento (50% em {str(m['current_pick.wav']['time_to_50pct_env_ms']).replace('.', ',')} ms)</td><td>{f(m['option_a_selo.wav']['dur'])} s, imediato (&lt;1 ms)</td><td>{f(m['option_b_pedra.wav']['dur'])} s, imediato ({str(m['option_b_pedra.wav']['time_to_50pct_env_ms']).replace('.', ',')} ms)</td><td>{f(m['option_c_asa.wav']['dur'])} s, toque aos 0 ms + repique em 116 ms</td></tr>
  <tr><td>Pico / RMS / LUFS</td><td>{f(m['current_pick.wav']['peak'])} (j&aacute; com &minus;4 dB) / {f(m['current_pick.wav']['rms'])} / {fmt_lufs(m['current_pick.wav'].get('lufs'))}</td><td>{f(m['option_a_selo.wav']['peak'])} / {f(m['option_a_selo.wav']['rms'])} / {fmt_lufs(m['option_a_selo.wav'].get('lufs'))}</td><td>{f(m['option_b_pedra.wav']['peak'])} / {f(m['option_b_pedra.wav']['rms'])} / {fmt_lufs(m['option_b_pedra.wav'].get('lufs'))}</td><td>{f(m['option_c_asa.wav']['peak'])} / {f(m['option_c_asa.wav']['rms'])} / {fmt_lufs(m['option_c_asa.wav'].get('lufs'))}</td></tr>
  <tr><td>Centro espectral / &gt;2,5 kHz</td><td>{m['current_pick.wav']['centroid_hz']} Hz / {str(m['current_pick.wav']['pct_gt_2500']).replace('.', ',')}%</td><td>{m['option_a_selo.wav']['centroid_hz']} Hz / {str(m['option_a_selo.wav']['pct_gt_2500']).replace('.', ',')}%</td><td>{m['option_b_pedra.wav']['centroid_hz']} Hz / {str(m['option_b_pedra.wav']['pct_gt_2500']).replace('.', ',')}%</td><td>{m['option_c_asa.wav']['centroid_hz']} Hz / {str(m['option_c_asa.wav']['pct_gt_2500']).replace('.', ',')}%</td></tr>
  <tr><td>No v&iacute;deo, faixa 1&ndash;4 kHz (clique / antes)</td><td>&times;1,6</td><td>&times;2,9</td><td>&times;2,1</td><td>&times;3,1</td></tr>
  <tr><td>No v&iacute;deo, agudos 3,5&ndash;9 kHz (clique / antes)</td><td>&times;0,8</td><td>&times;2,5</td><td>&times;3,4</td><td>&times;3,3</td></tr>
  <tr><td>RMS da mixagem 0,9 s antes / 0,9 s depois do clique</td><td>0,076 &rarr; 0,072</td><td>0,076 &rarr; 0,113</td><td>0,076 &rarr; 0,110</td><td>0,076 &rarr; 0,103</td></tr>
  <tr><td>Pico da mixagem gravada (sem clipping)</td><td>{f(info['atual']['vpeak']) if info['atual']['vpeak'] is not None else '-'}</td><td>{f(info['A']['vpeak']) if info['A']['vpeak'] is not None else '-'}</td><td>{f(info['B']['vpeak']) if info['B']['vpeak'] is not None else '-'}</td><td>{f(info['C']['vpeak']) if info['C']['vpeak'] is not None else '-'}</td></tr>
</table>
<div class="cap">Medi&ccedil;&otilde;es feitas no WAV puro (44,1 kHz mono 16-bit) e no &aacute;udio gravado pelo Movie Maker (48 kHz stereo float). O deslocamento de 23 ms do &aacute;udio em rela&ccedil;&atilde;o aos quadros foi medido por correla&ccedil;&atilde;o e compensado no corte dos v&iacute;deos, de modo que o som cai exatamente no quadro do clique.</div>

<h2>Contato dos v&iacute;deos (modal &middot; cartas acesas &middot; clique &middot; lascas &middot; volta ao tabuleiro)</h2>
<img class="wide" src="img/contato_ingame.jpg" alt="Folha de contato: atual, A, B, C em 5 quadros ao redor do clique">
<div class="cap">Quadros f{cf - 36}, f{cf - 4}, f{cf + 9}, f{cf + 22} e f{cf + 46} (clique em f{cf}); as 4 linhas s&atilde;o visualmente id&ecirc;nticas &mdash; s&oacute; o som muda.</div>

<h2>Detalhes de cada op&ccedil;&atilde;o</h2>
<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:16px">
  <figure style="margin:0"><img class="mid" src="img/modal_cartas.jpg" alt="Modal da fase com as tr&ecirc;s cartas acesas"><figcaption class="cap">Antes do clique (f{cf - 4}): as 3 tabuletas acesas depois do feixe de luz e das batidas Cards-A.</figcaption></figure>
  <figure style="margin:0"><img class="mid" src="img/poster_ingame.jpg" alt="Carta escolhida subindo e as outras rachando"><figcaption class="cap">f{cf + 13}: a escolhida sobe ao centro enquanto as outras duas se despeda&ccedil;am &mdash; &eacute; aqui que o som do clique precisa &ldquo;casar&rdquo; com a a&ccedil;&atilde;o.</figcaption></figure>
  <div>
    <ul>
      <li><b>A &middot; Selo Dourado</b> &eacute; o mais <b>triunfal e quente</b>: acorde maior de sino logo no clique, timbre de recompensa (parecido com o brilho de &ldquo;novo recorde&rdquo;), com as pedras quebrando bem ao fundo.</li>
      <li><b>B &middot; Pedra Rachando</b> &eacute; o mais <b>f&iacute;sico</b>: a pancada e as lascas s&atilde;o a estrela (casa com as tabuletas de pedra que racham na tela) e o anel em L&aacute; maior confirma a escolha por cima.</li>
      <li><b>C &middot; Asa de Luz</b> &eacute; o mais <b>m&aacute;gico/leve</b>: subida de ar r&aacute;pida que termina no repique brilhante &mdash; lembra o feixe de luz do modal; o repique chega ~116 ms depois do clique (o toque inicial segura a resposta imediata).</li>
    </ul>
  </div>
</div>

<h2>Implementa&ccedil;&atilde;o e arquivos</h2>
<table>
  <tr><th>Item</th><th>Resultado</th></tr>
  <tr><td>Gerador dos sons</td><td><code>tools/audio/relic_pick_sfx.py</code> (s&iacute;ntese do zero, sem samples): escreve <code>option_a_selo.wav</code>, <code>option_b_pedra.wav</code>, <code>option_c_asa.wav</code>, <code>current_pick.wav</code> (atual reamostrado 1,15&times; &minus;4 dB), <code>metrics.json</code> e <code>espectrogramas.png</code> em <code>audio/</code>.</td></tr>
  <tr><td>Probe do jogo real</td><td><code>tests/probe_relic_pick_sfx.gd</code>: abre <code>_open_relic_modal(["hourglass", "was_scepter", "sun_lens"])</code> na partida demo (fase IV), espera <code>fx.can_pick()</code> + 0,55 s e clica na carta 1 pelo sinal <code>gui_input</code> da raiz da carta. Com <code>--wav=</code> silencia <code>game.sfx["sun_full"]</code> e toca o candidato no bus SFX a 0 dB no mesmo quadro; sem <code>--wav</code> toca o pr&oacute;prio jogo (hoje <code>card_pick</code>, a op&ccedil;&atilde;o B integrada). Grava <code>cues.txt</code> (quadros de abertura, clique, fim) junto dos quadros.</td></tr>
  <tr><td>Capturas</td><td><code>captures/relic_pick_sfx/{{atual,A,B,C}}/f%08d.png + f.wav + cues.txt</code> (fora do git); 209 quadros, clique em f140.</td></tr>
  <tr><td>Montagem da p&aacute;gina</td><td><code>tools/art/make_relic_pick_review.py</code>: corta os 4 v&iacute;deos (quadros 62&ndash;208, clique em 2,60 s; <code>-ss</code> do &aacute;udio compensando os 23 ms medidos), gera a folha de contato, p&oacute;steres e esta p&aacute;gina.</td></tr>
  <tr><td>Integra&ccedil;&atilde;o (feita, op&ccedil;&atilde;o B)</td><td><code>assets/audio/duat/card_pick.wav</code> (= <code>option_b_pedra.wav</code>); <code>scripts/game_3d.gd</code>: <code>_pick_relic()</code> chama <code>_sfx("card_pick", 1.0, 0.0)</code> (antes <code>sun_full</code> 1,15&times; &minus;4 dB); <code>scripts/sound_mix.gd</code>: <code>"card_pick": "sun_full"</code> (mesmo controle de volume &ldquo;Escolha de carta (magia ou rel&iacute;quia)&rdquo;). <code>_pick_upgrade()</code> passou a usar o mesmo <code>_sfx("card_pick", 1.0, 0.0)</code> em 2026-12-20 (pedido do criador: &ldquo;sim&rdquo; para aplicar B tamb&eacute;m na melhoria de magia). Verificado gravando o probe <b>sem</b> <code>--wav</code> (caminho real do jogo): o &aacute;udio gravado casa com a op&ccedil;&atilde;o B (correla&ccedil;&atilde;o 0,906; onset no quadro do clique; pico da mixagem 0,613; RMS 0,076 &rarr; 0,109; 1&ndash;4 kHz &times;2,1; 3,5&ndash;9 kHz &times;3,4). Testes: <code>test_sound_mix</code> 44 ok, <code>test_relics_new</code> 22 ok, <code>test_meta</code> 65 ok, <code>test_ach_ribbons</code> 33 ok.</td></tr>
  <tr><td>Git</td><td>Estado anterior commitado em <code>2401207</code> (An&uacute;bis, conquistas no resumo, 3 op&ccedil;&otilde;es da linha de combo). A audi&ccedil;&atilde;o de som e a integra&ccedil;&atilde;o da op&ccedil;&atilde;o B ainda n&atilde;o foram commitadas.</td></tr>
</table>

<div class="note">Escolha registrada em 2026-12-19: <b>op&ccedil;&atilde;o B &middot; Pedra Rachando</b>, implementada no clique da rel&iacute;quia ao finalizar a fase. Qualquer ajuste de volume, brilho, dura&ccedil;&atilde;o ou das lascas ser&aacute; feito conforme a sua avalia&ccedil;&atilde;o; em 2026-12-20 o criador confirmou aplicar o mesmo som tamb&eacute;m na escolha de melhoria de magia (<code>_pick_upgrade</code>), que agora toca <code>card_pick</code> a 0 dB / pitch 1.0.</div>
</div>
</body>
</html>
"""
    with open(os.path.join(PAGE, "index.html"), "w", encoding="utf-8") as fh:
        fh.write(html)


if __name__ == "__main__":
    main()
