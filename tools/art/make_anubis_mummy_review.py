"""Builds the review page for the Mummy Path (Anubis spell 1) audio prototypes: 3 kits (A/B/C) x 5 beats.

Inputs:
  docs/art-previews/anubis-mumia-viajante-som-2026-12-19/audio/  (tools/audio/anubis_mummy_sfx.py)
  captures/anubis_mummy_sfx/{ref,A,B,C}/f%08d.png + f.wav + cues.txt  (tests/probe_anubis_mummy_sfx.gd)
Outputs (in docs/art-previews/anubis-mumia-viajante-som-2026-12-19/):
  video/ingame_{atual,a_linho,b_sarcofago,c_duat}.mp4, img/*.jpg, index.html
Run: python tools/art/make_anubis_mummy_review.py
"""
import json
import os
import re
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "anubis-mumia-viajante-som-2026-12-19")
AUD = os.path.join(PAGE, "audio")
CAP = os.path.join(ROOT, "captures", "anubis_mummy_sfx")
LEAD = 0.023
PRE = 14
POST = 6
FONT_TITLE = os.path.join(ROOT, "assets", "fonts", "YoungSerif-Regular.ttf")
FONT_BODY = os.path.join(ROOT, "assets", "fonts", "Jura-Medium.ttf")
BG = (20, 14, 9)
GOLD = (242, 176, 74)
CREAM = (246, 234, 208)


def run(cmd):
    subprocess.run(cmd, check=True)


def read_cues(take):
    d = {}
    with open(os.path.join(CAP, take, "cues.txt"), "r", encoding="utf-8") as fh:
        for line in fh:
            if "=" in line:
                k, v = line.strip().split("=", 1)
                d[k] = v
    return d


def lufs_peak(path):
    p = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-filter_complex", "ebur128=peak=true", "-f", "null", "-"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    text = p.stderr
    i_m = re.findall(r"I:\s+(-?[0-9.]+)\s+LUFS", text)
    p_m = re.findall(r"Peak:\s+(-?[0-9.]+)\s+dBFS", text)
    return (float(i_m[-1]) if i_m else None, float(p_m[-1]) if p_m else None)


def encode(take, cues, out_name):
    aim = int(cues["aim"])
    end = int(cues["end"])
    first = aim - PRE
    last = end - POST
    count = last - first + 1
    src = os.path.join(CAP, take, "f%08d.png")
    wav = os.path.join(CAP, take, "f.wav")
    dst = os.path.join(PAGE, "video", out_name)
    audio_ss = first / 30.0 - LEAD
    run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-framerate", "30", "-start_number", str(first),
         "-i", src, "-ss", "%.6f" % audio_ss, "-i", wav, "-frames:v", str(count),
         "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2", "-shortest", "-movflags", "+faststart", dst])
    return dst, first, count


def frame_img(take, f):
    return Image.open(os.path.join(CAP, take, "f%08d.png" % f)).convert("RGB")


def make_contact(cues):
    aim = int(cues["aim"]); pick = int(cues["pick"]); ready = int(cues["ready"])
    steps = [int(x) for x in cues["steps"].split(",")]
    cols = [(aim + 3, "aim (lentidão)"), (pick, "pick + cast (1 alvo)"), (ready - 9, "bandagem (1,5 s)"),
            (ready + 3, "múmia pronta"), (steps[1] - 7, "passo 2"), (steps[2] + 24, "match (limpeza)")]
    rows = [("ref", "Atual (placeholders)"), ("A", "A · Bandagens de Linho"), ("B", "B · Selo do Sarcófago"),
            ("C", "C · Sopro do Duat")]
    cw, ch = 150, 267
    pad, head, top = 6, 24, 8
    W = pad + (cw + pad) * len(cols)
    H = top + (ch + head + pad) * len(rows)
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    f_small = ImageFont.truetype(FONT_BODY, 13)
    f_head = ImageFont.truetype(FONT_TITLE, 14)
    for c, (f, nm) in enumerate(cols):
        d.text((pad + c * (cw + pad) + 2, top - 2), "f%d · %s" % (f, nm), font=f_small, fill=CREAM)
    for r, (take, lab) in enumerate(rows):
        y = top + head + r * (ch + head + pad)
        for c, (f, nm) in enumerate(cols):
            x = pad + c * (cw + pad)
            im = frame_img(take, f).resize((cw, ch), Image.LANCZOS)
            sheet.paste(im, (x, y + head))
            d.rectangle([x - 1, y + head - 1, x + cw, y + head + ch], outline=(74, 58, 44))
        d.text((pad + 2, y + 2), lab, font=f_head, fill=GOLD)
    out = os.path.join(PAGE, "img", "contato_ingame.jpg")
    sheet.save(out, quality=92)
    return out, cols


def fmt(v, n=2):
    return ("%." + str(n) + "f") % v


def comma(s):
    return s.replace(".", ",")


def render_page(md, previews, info, cols):
    beats = {(m["set"], m["beat"]): m for m in md["beats"]}
    pv = {m["preview"]: m for m in md["previews"]}

    def mrow(beat, key, dec=2):
        cells = []
        for sk in ["A", "B", "C"]:
            m = beats[(sk, beat)]
            if key == "dur":
                cells.append(comma(fmt(m["dur"], 2)) + " s")
            elif key == "rms":
                cells.append(comma(fmt(m["rms"], 3)))
            elif key == "cen":
                cells.append(str(m["centroid_hz"]) + " Hz")
            elif key == "hi":
                cells.append(comma(fmt(m["pct_gt_2500"], 1)) + "%")
        return "<tr><td>" + beat + "</td>" + "".join("<td>" + c + "</td>" for c in cells) + "</tr>"

    sets_html = ""
    for sk, title, sub, body, li in [
        ("A", "A &middot; Bandagens de Linho",
         "Tecido, tambor de moldura e corda abafada (org&acirc;nico e quente)",
         "<b>Clima:</b> o som de faixas de linho sendo enroladas &agrave; m&atilde;o, com um tambor grave (doum/tek) e uma corda dedilhada abafada em R&eacute;/L&aacute;. &Eacute; o kit mais pr&oacute;ximo da fam&iacute;lia das notas de match (harpa/corda) do jogo.",
         ["<b>aim</b> (0,92 s): doum + dedilhado D3 &rarr; A3 + farfalhar de pano + tek suave.",
          "<b>pick</b> (0,20 s): estalo de pano + D4 dedilhado abafado + baque de dedo.",
          "<b>wrap</b> (1,50 s): 6 enroladas de pano com pulso + drone D2/A2; fecho duplo de pano + D4 aos 1,34 s.",
          "<b>ready</b> (0,36 s): doum + &ldquo;fwoomp&rdquo; de linho + A3.",
          "<b>step</b> (0,26 s): arrasto curto de pano + toque grave abafado."]),
        ("B", "B &middot; Selo do Sarc&oacute;fago",
         "Pedra entalhada e bronze opaco (solene e pesado)",
         "<b>Clima:</b> pedra sendo arrastada e batida, com um sino de bronze opaco em Sol/R&eacute; e poeira. Mais grave e solene que A; casa com as tabuletas de pedra e a est&aacute;tua de An&uacute;bis.",
         ["<b>aim</b> (0,96 s): pancada de pedra + arrasto baixo + sino de bronze G3 (D4 discreto) + resson&acirc;ncia G2.",
          "<b>pick</b> (0,20 s): &ldquo;tok&rdquo; de pedra seco e ressonante (520 Hz) + thock grave.",
          "<b>wrap</b> (1,50 s): 6 rota&ccedil;&otilde;es de pedra sendo polida + drone G2/D3 + bronze D4/A4 subindo; encaixe de pedra + baque aos 1,36 s.",
          "<b>ready</b> (0,38 s): baque profundo de pedra + modos 160/245 Hz + bronze G3 abafado.",
          "<b>step</b> (0,26 s): raspada curta de granito + clique modal + toque grave."]),
        ("C", "C &middot; Sopro do Duat",
         "Ar escuro, madeira oca e coro abafado (espectral)",
         "<b>Clima:</b> ar rodopiando, toques ocos de madeira/osso e um coro abafado em D/L&aacute; (tipo &ldquo;ooo&rdquo;). Mais et&eacute;reo e misterioso, sem agudos; lembra o sopro do mundo dos mortos.",
         ["<b>aim</b> (1,00 s): subida de ar escuro + &ldquo;hoo&rdquo; abafado D3/A3 + toque oco suave.",
          "<b>pick</b> (0,20 s): toque oco (230 Hz) + sopro curto de ar.",
          "<b>wrap</b> (1,50 s): ar rodopiando em duas camadas + coro D3/A3/D4 subindo; sopro oco + baque suave aos 1,34 s.",
          "<b>ready</b> (0,36 s): baque oco grave + &ldquo;hoo&rdquo; D3/A3 + duas batidas secas de osso.",
          "<b>step</b> (0,26 s): farfalhar de ar + toque oco discreto."]),
    ]:
        sets_html += f"""
  <div class="kit">
    <h3>{title}</h3>
    <div class="cap" style="margin-bottom:6px"><b>{sub}</b></div>
    <p class="sub">{body}</p>
    <audio controls preload="none" src="audio/kit_{sk}.wav"></audio>
    <div class="cap">Pr&eacute;via do kit (sequ&ecirc;ncia cronometrada como no jogo, com os ganhos da mixagem)</div>
    <table class="mini">
      <tr><th>Ouvir s&oacute;</th><th></th></tr>
      <tr><td>aim</td><td><audio controls preload="none" src="audio/{sk}_aim.wav"></audio></td></tr>
      <tr><td>pick &times;3 (1,0 / 1,08 / 1,16)</td><td><audio controls preload="none" src="audio/picks_{sk}.wav"></audio></td></tr>
      <tr><td>wrap 1,5 s + ready + ready branca (0,82)</td><td><audio controls preload="none" src="audio/wrap_ready_{sk}.wav"></audio></td></tr>
      <tr><td>passos &times;3 (&asymp;0,76 s)</td><td><audio controls preload="none" src="audio/steps_{sk}.wav"></audio></td></tr>
    </table>
    <ul class="cap">
      {"".join("<li>" + x + "</li>" for x in li)}
    </ul>
  </div>"""

    def video_card(take_key, title, video, desc):
        i = info[take_key]
        return f"""
  <div class="look">
    <h3>{title}</h3>
    <video src="video/{video}" controls playsinline preload="metadata" poster="img/poster_ingame.jpg"></video>
    <div class="cap">V&iacute;deo no jogo ({comma(fmt(i['dur'], 1))} s, com &aacute;udio real) &middot; LUFS {comma(fmt(i['vlufs'], 1))} &middot; pico {comma(fmt(i['vpeak'], 1))} dBFS</div>
    <p class="sub" style="font-size:13px">{desc}</p>
  </div>"""

    videos_html = video_card("ref", "Atual &middot; placeholders (antes da integra&ccedil;&atilde;o)",
                             "ingame_atual.mp4",
                             "Hoje: <code>cutin</code> 1,15&times; no aim, <code>land</code> no pick e no ready, <code>cutin</code> 0,95&times; no cast; <b>nada</b> durante a bandagem de 1,5 s nem nos passos.")
    videos_html += video_card("A", "A &middot; Bandagens de Linho", "ingame_a_linho.mp4",
                              "Kit A tocando nos 5 momentos: aim, pick, wrap (1,5 s), ready e cada passo.")
    videos_html += video_card("B", "B &middot; Selo do Sarc&oacute;fago", "ingame_b_sarcofago.mp4",
                              "Kit B tocando nos 5 momentos: aim, pick, wrap (1,5 s), ready e cada passo.")
    videos_html += video_card("C", "C &middot; Sopro do Duat (escolhido &middot; implementado)", "ingame_c_duat.mp4",
                              "Kit C tocando nos 5 momentos: aim, pick, wrap (1,5 s), ready e cada passo.")

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - som da 1&ordf; magia do An&uacute;bis (M&uacute;mia Viajante): 3 kits de prot&oacute;tipo (A/B/C)</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:27px; color:var(--gold); font-weight:normal; }}
  h1 em {{ color:var(--hot); }}
  h2 {{ margin:32px 0 10px; font-size:22px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }}
  h3 {{ margin:0 0 4px; font-size:19px; color:var(--hot); font-weight:normal; }}
  p {{ margin:6px 0; }}
  .wrap {{ padding:0 32px 60px; max-width:1440px; }}
  .sub {{ color:var(--dim); font-size:14px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }}
  .videos {{ display:grid; grid-template-columns:repeat(4,1fr); gap:14px; margin-top:12px; }}
  .look {{ background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:12px; }}
  .look video {{ width:100%; height:auto; display:block; background:#000; border:1px solid #000; border-radius:4px; }}
  .kits {{ display:grid; grid-template-columns:repeat(3,1fr); gap:16px; margin-top:12px; }}
  .kit {{ background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; }}
  audio {{ width:100%; margin-top:6px; display:block; }}
  table.mini {{ width:100%; border-collapse:collapse; font-size:12.5px; margin-top:8px; }}
  table.mini td, table.mini th {{ border-bottom:1px solid var(--line); padding:4px 4px; vertical-align:middle; text-align:left; }}
  table.mini th {{ color:var(--gold); font-weight:normal; }}
  table.mini audio {{ width:190px; margin:0; }}
  .cap {{ color:var(--dim); font-size:12px; margin-top:3px; }}
  ul {{ margin:4px 0 6px 18px; padding:0; }}
  li {{ margin:2px 0; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  table.m {{ border-collapse:collapse; width:100%; font-size:14px; margin:8px 0 12px; max-width:900px; }}
  table.m th, table.m td {{ text-align:left; border-bottom:1px solid var(--line); padding:5px 8px; }}
  table.m th {{ color:var(--gold); font-weight:normal; }}
  .wide {{ max-width:1250px; width:100%; display:block; border:1px solid var(--line); border-radius:4px; margin-bottom:6px; }}
  @media (max-width:1150px) {{ .videos {{ grid-template-columns:repeat(2,1fr); }} .kits {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>1&ordf; magia do An&uacute;bis &middot; M&uacute;mia Viajante: <em>protótipos de &aacute;udio &mdash; 3 kits (A/B/C) &times; 5 momentos</em></h1>
  <div class="sub">Egistone &middot; 2026-12-19 &middot; v&iacute;deos do jogo real (Movie Maker: PNG + WAV, 30 fps, 720&times;1280) com &aacute;udio real do jogo + audi&ccedil;&otilde;es isoladas. <b>Escolha do criador: kit C (Sopro do Duat) aprovado e implementado</b> &mdash; a M&uacute;mia Viajante toca os 5 WAVs pr&oacute;prios no jogo. A e B continuam nesta p&aacute;gina s&oacute; como audi&ecirc;ncia.</div>
</header>
<div class="wrap">

<div class="note"><b>Escolha registrada em 2026-12-19: kit C &middot; Sopro do Duat, implementado.</b> Os 5 WAVs do kit C viraram <code>assets/audio/duat/anubis_mummy_{{aim,pick,wrap,ready,step}}.wav</code>, com 5 canais pr&oacute;prios no grupo &ldquo;Magias e avalia&ccedil;&otilde;es&rdquo; das Op&ccedil;&otilde;es avan&ccedil;adas de som (<code>snd_anubis_mummy_*</code>, padr&atilde;o 1.0). A magia n&atilde;o usa mais <code>cutin</code>/<code>land</code>. A e B seguem s&oacute; como audi&ecirc;ncia.</div>

<h2>Os 5 momentos da magia (o que cada kit cobre)</h2>
<table class="m">
  <tr><th>Momento</th><th>No jogo</th><th>Hoje (placeholder)</th><th>Prot&oacute;tipo</th></tr>
  <tr><td><b>aim</b></td><td>abre o alvo em c&acirc;mera lenta (4 s); a seta de magias acende e aparece 1 pip dourado sobre o tabuleiro</td><td><code>cutin</code> 1,15&times; &minus;4 dB</td><td>0,92&ndash;1,00 s; toca a &minus;4 dB</td></tr>
  <tr><td><b>pick</b></td><td>cada bloco marcado (1 / 2 / 3 por n&iacute;vel) ganha anel dourado; o &uacute;ltimo toque j&aacute; lan&ccedil;a a magia; o tom sobe +8% por alvo</td><td><code>land</code> 1,0 / 1,08 / 1,16 &minus;6 dB</td><td>0,20 s; toca a &minus;5 dB (pr&eacute;via com os 3 tons)</td></tr>
  <tr><td><b>wrap</b></td><td>lan&ccedil;amento: os blocos escolhidos s&atilde;o enfaixados por exatamente 1,5 s (<code>Board.WRAP_TIME</code>)</td><td><code>cutin</code> 0,95&times; &minus;6 dB (sem som durante a bandagem)</td><td>1,50 s exatos; fecha aos 1,34&ndash;1,42 s para entregar o <b>ready</b>; toca a &minus;4 dB</td></tr>
  <tr><td><b>ready</b></td><td>a bandagem termina e cada bloco vira m&uacute;mia (<code>walker_ready</code>); vers&atilde;o branca/universal em tom mais grave</td><td><code>land</code> 1,04 (branca 0,82) &minus;5 dB</td><td>0,36&ndash;0,38 s; normal 1,0 e branca 0,82; toca a &minus;5 dB</td></tr>
  <tr><td><b>step</b></td><td>a m&uacute;mia s&oacute; anda durante a parada da subida (um match do jogador); cada passo desliza em 0,30 s e espera 0,46 s &rarr; <b>um passo a cada &asymp;0,76 s</b></td><td><i>nada</i></td><td>0,26 s; toca a &minus;8 dB a cada passo (varia&ccedil;&atilde;o de tom 1,0 / 0,97 / 1,02)</td></tr>
</table>
<div class="cap">O match final da m&uacute;mia usa os sons normais de match/limpeza do jogo &mdash; n&atilde;o faz parte do kit.</div>

<h2>Os 4 v&iacute;deos (mesmo roteiro, An&uacute;bis n&iacute;vel 1, 1 alvo)</h2>
<ul class="sub">
  <li>0,0&ndash;0,47 s: tabuleiro parado; <b>0,47 s</b>: abre o aim (lentid&atilde;o, 1 pip dourado) &mdash; toca o <b>aim</b>;</li>
  <li><b>1,03 s</b>: toque no bloco (0,11) &mdash; anel dourado, magia lan&ccedil;ada &mdash; tocam o <b>pick</b> e o <b>wrap</b> (1,5 s de bandagem);</li>
  <li><b>2,53 s</b>: a bandagem termina, o bloco vira m&uacute;mia e ganha o brilho de faíscas &mdash; toca o <b>ready</b>;</li>
  <li><b>3,23 s</b>: uma parada da subida &eacute; concedida (simula o tempo parado de um match do jogador) e a m&uacute;mia anda: <b>passos em 3,23 / 4,00 / 4,77 s</b> (cada um toca <b>step</b>);</li>
  <li>~5,2&ndash;5,6 s: a m&uacute;mia fecha a linha 2-2-2 na base e o jogo toca os sons normais de match e limpeza; fica at&eacute; 6,9 s.</li>
</ul>
<div class="note">No v&iacute;deo de cada kit (A/B/C), os dois placeholders da magia (<code>cutin</code> e <code>land</code>) s&atilde;o silenciados s&oacute; durante os momentos da magia e os WAVs do kit tocam no barramento SFX com os ganhos acima; quando a m&uacute;mia fica pronta, os streams originais s&atilde;o restaurados, ent&atilde;o o match e a queda de blocos tocam como no jogo. &Aacute;udio conferido por correla&ccedil;&atilde;o: os 5 momentos caem no quadro certo em A, B e C (desvio &le; 7 ms; pico m&aacute;ximo da mixagem 0,48&ndash;0,53 sem clipping).</div>

<div class="videos">
{videos_html}
</div>

<h2>Os 3 kits &mdash; audi&ccedil;&otilde;es isoladas</h2>
<div class="kits">
{sets_html}
</div>

<h2>Refer&ecirc;ncia: como o jogo toca hoje (placeholders)</h2>
<table class="mini" style="max-width:640px">
  <tr><th>Ouvir</th><th></th></tr>
  <tr><td>Sequ&ecirc;ncia atual (aim, pick &times;3, cast, ready; sem bandagem nem passos)</td><td><audio controls preload="none" src="audio/kit_current.wav"></audio></td></tr>
  <tr><td>picks atuais (land 1,0 / 1,08 / 1,16)</td><td><audio controls preload="none" src="audio/picks_current.wav"></audio></td></tr>
  <tr><td>cast + ready atuais (cutin 0,95&times; + land 1,04 e 0,82)</td><td><audio controls preload="none" src="audio/wrap_ready_current.wav"></audio></td></tr>
</table>

<h2>Formas de onda e espectrogramas (mesma escala)</h2>
<img class="wide" src="audio/chart_kits.png" alt="Prévias dos kits atual, A, B e C: forma de onda e espectrograma 0-6 kHz">
<div class="cap">Pr&eacute;vias cronometradas dos kits (RMS: atual 0,128 &middot; A 0,098 &middot; B 0,100 &middot; C 0,132; todos com pico 0,85). Repare que o atual n&atilde;o tem som na bandagem (1,5 s) nem nos passos.</div>
<img class="wide" src="audio/chart_beats.png" alt="Os 15 WAVs puros: A, B e C em aim, pick, wrap, ready e step">
<div class="cap">Os 15 WAVs puros (pico normalizado 0,85): linhas = kits A, B, C; colunas = aim, pick, wrap (1,5 s), ready, step.</div>

<h2>Medi&ccedil;&otilde;es dos WAVs puros (44,1 kHz mono 16-bit)</h2>
<table class="m">
  <tr><th>Momento</th><th>Dura&ccedil;&atilde;o (A / B / C)</th><th>RMS (A / B / C)</th><th>Centro espectral (A / B / C)</th><th>&gt;2,5 kHz (A / B / C)</th></tr>
  <tr><td><b>aim</b></td><td>{comma(fmt(beats[('A','aim')]['dur']))} / {comma(fmt(beats[('B','aim')]['dur']))} / {comma(fmt(beats[('C','aim')]['dur']))} s</td><td>{comma(fmt(beats[('A','aim')]['rms'],3))} / {comma(fmt(beats[('B','aim')]['rms'],3))} / {comma(fmt(beats[('C','aim')]['rms'],3))}</td><td>{beats[('A','aim')]['centroid_hz']} / {beats[('B','aim')]['centroid_hz']} / {beats[('C','aim')]['centroid_hz']} Hz</td><td>{comma(fmt(beats[('A','aim')]['pct_gt_2500'],1))} / {comma(fmt(beats[('B','aim')]['pct_gt_2500'],1))} / {comma(fmt(beats[('C','aim')]['pct_gt_2500'],1))}%</td></tr>
  <tr><td><b>pick</b></td><td>{comma(fmt(beats[('A','pick')]['dur']))} / {comma(fmt(beats[('B','pick')]['dur']))} / {comma(fmt(beats[('C','pick')]['dur']))} s</td><td>{comma(fmt(beats[('A','pick')]['rms'],3))} / {comma(fmt(beats[('B','pick')]['rms'],3))} / {comma(fmt(beats[('C','pick')]['rms'],3))}</td><td>{beats[('A','pick')]['centroid_hz']} / {beats[('B','pick')]['centroid_hz']} / {beats[('C','pick')]['centroid_hz']} Hz</td><td>{comma(fmt(beats[('A','pick')]['pct_gt_2500'],1))} / {comma(fmt(beats[('B','pick')]['pct_gt_2500'],1))} / {comma(fmt(beats[('C','pick')]['pct_gt_2500'],1))}%</td></tr>
  <tr><td><b>wrap</b></td><td>{comma(fmt(beats[('A','wrap')]['dur']))} / {comma(fmt(beats[('B','wrap')]['dur']))} / {comma(fmt(beats[('C','wrap')]['dur']))} s</td><td>{comma(fmt(beats[('A','wrap')]['rms'],3))} / {comma(fmt(beats[('B','wrap')]['rms'],3))} / {comma(fmt(beats[('C','wrap')]['rms'],3))}</td><td>{beats[('A','wrap')]['centroid_hz']} / {beats[('B','wrap')]['centroid_hz']} / {beats[('C','wrap')]['centroid_hz']} Hz</td><td>{comma(fmt(beats[('A','wrap')]['pct_gt_2500'],1))} / {comma(fmt(beats[('B','wrap')]['pct_gt_2500'],1))} / {comma(fmt(beats[('C','wrap')]['pct_gt_2500'],1))}%</td></tr>
  <tr><td><b>ready</b></td><td>{comma(fmt(beats[('A','ready')]['dur']))} / {comma(fmt(beats[('B','ready')]['dur']))} / {comma(fmt(beats[('C','ready')]['dur']))} s</td><td>{comma(fmt(beats[('A','ready')]['rms'],3))} / {comma(fmt(beats[('B','ready')]['rms'],3))} / {comma(fmt(beats[('C','ready')]['rms'],3))}</td><td>{beats[('A','ready')]['centroid_hz']} / {beats[('B','ready')]['centroid_hz']} / {beats[('C','ready')]['centroid_hz']} Hz</td><td>{comma(fmt(beats[('A','ready')]['pct_gt_2500'],1))} / {comma(fmt(beats[('B','ready')]['pct_gt_2500'],1))} / {comma(fmt(beats[('C','ready')]['pct_gt_2500'],1))}%</td></tr>
  <tr><td><b>step</b></td><td>{comma(fmt(beats[('A','step')]['dur']))} / {comma(fmt(beats[('B','step')]['dur']))} / {comma(fmt(beats[('C','step')]['dur']))} s</td><td>{comma(fmt(beats[('A','step')]['rms'],3))} / {comma(fmt(beats[('B','step')]['rms'],3))} / {comma(fmt(beats[('C','step')]['rms'],3))}</td><td>{beats[('A','step')]['centroid_hz']} / {beats[('B','step')]['centroid_hz']} / {beats[('C','step')]['centroid_hz']} Hz</td><td>{comma(fmt(beats[('A','step')]['pct_gt_2500'],1))} / {comma(fmt(beats[('B','step')]['pct_gt_2500'],1))} / {comma(fmt(beats[('C','step')]['pct_gt_2500'],1))}%</td></tr>
</table>
<div class="cap">Todos os 15 sons ficam em registro m&eacute;dio/grave, sem agudos cortantes (o maior &gt;3,5 kHz &eacute; 0,4%): 100% dentro do que o criador pediu nas rodadas anteriores (sons quentes, sem estrid&ecirc;ncia). O conte&uacute;do &gt;2,5 kHz fica entre 0% e 2,4%.</div>

<h2>Contato dos v&iacute;deos</h2>
<img class="wide" src="img/contato_ingame.jpg" alt="Folha de contato: atual, A, B e C em aim, cast, bandagem, pronta, passo e match">
<div class="cap">Linhas = atual / A / B / C; colunas = quadros {", ".join("f%d" % c[0] for c in cols)} ({", ".join(c[1] for c in cols)}). As 4 linhas s&atilde;o visualmente id&ecirc;nticas &mdash; s&oacute; o som muda.</div>

<h2>Como os prot&oacute;tipos foram feitos e gravados</h2>
<table class="m">
  <tr><th>Item</th><th>Detalhe</th></tr>
  <tr><td>S&iacute;ntese</td><td><code>tools/audio/anubis_mummy_sfx.py</code> (s&iacute;ntese do zero, sem samples): 15 WAVs (<code>{{A,B,C}}_{{aim,pick,wrap,ready,step}}.wav</code>), pr&eacute;vias cronometradas (<code>kit_*</code>, <code>picks_*</code>, <code>wrap_ready_*</code>, <code>steps_*</code>), refer&ecirc;ncia atual (<code>kit_current</code>, <code>picks_current</code>, <code>wrap_ready_current</code>), <code>metrics.json</code> e os gr&aacute;ficos <code>chart_kits.png</code> / <code>chart_beats.png</code>.</td></tr>
  <tr><td>Ganhos da mixagem</td><td>aim &minus;4 dB &middot; pick &minus;5 dB &middot; wrap &minus;4 dB &middot; ready &minus;5 dB &middot; step &minus;8 dB; tons: pick 1,0 / 1,08 / 1,16, ready branca 0,82, passos 1,0 / 0,97 / 1,02.</td></tr>
  <tr><td>Cad&ecirc;ncia do passo</td><td>No jogo cada passo leva 0,30 s de deslize (<code>WALK_ANIM</code>) e s&oacute; ent&atilde;o conta os 0,46 s (<code>WALK_STEP</code>) parada: medido nas grava&ccedil;&otilde;es, um passo a cada &asymp;0,76 s (23 quadros a 30 fps). As pr&eacute;vias usam esse espa&ccedil;amento real.</td></tr>
  <tr><td>Probe no jogo real</td><td><code>tests/probe_anubis_mummy_sfx.gd</code>: <code>game_3d</code> com An&uacute;bis, tabuleiro determin&iacute;stico (linha 11 = 2,3,0,1,2,2; m&uacute;mia em (0,11) fecha 2-2-2 em (3,11)), n&iacute;vel 1, um toque no bloco pelo <code>_on_aim_input</code>. <code>--set=ref</code> grava s&oacute; os placeholders; <code>--set=A|B|C</code> silencia <code>cutin</code>/<code>land</code> s&oacute; nos momentos da magia e toca os WAVs do kit (carregados direto do disco, sem import) no barramento SFX; <code>walker_ready</code> restaura os streams originais. A parada da subida aos 3,23 s &eacute; roteirizada (<code>rise_pause = 2,6</code>), simulando o tempo parado de um match do jogador.</td></tr>
  <tr><td>Capturas e v&iacute;deos</td><td><code>captures/anubis_mummy_sfx/{{ref,A,B,C}}/f%08d.png + f.wav + cues.txt</code> (fora do git; 296 quadros, aim em f97, pick/cast em f114, ready em f159, passos em f180/f203/f226). <code>tools/art/make_anubis_mummy_review.py</code> corta os 4 v&iacute;deos (f83..f290, 6,9 s, &aacute;udio compensando os 23 ms medidos do Movie Maker), gera a folha de contato e esta p&aacute;gina.</td></tr>
  <tr><td>Integra&ccedil;&atilde;o (feita, kit C)</td><td><b>WAVs:</b> <code>assets/audio/duat/anubis_mummy_aim.wav</code> (1,00 s), <code>anubis_mummy_pick.wav</code> (0,20 s), <code>anubis_mummy_wrap.wav</code> (1,50 s), <code>anubis_mummy_ready.wav</code> (0,36 s), <code>anubis_mummy_step.wav</code> (0,26 s) = c&oacute;pia exata de <code>{{C}}_*.wav</code>. <b>game_3d.gd:</b> <code>_begin_spell_aim("mummy_path")</code> &rarr; <code>_sfx("anubis_mummy_aim", 1.0, -4.0)</code>; pick em <code>_on_aim_input</code> &rarr; <code>_sfx("anubis_mummy_pick", 1.0 + 0.08 * (n - 1), -5.0)</code> (primeiro alvo em 1.0, como nas pr&eacute;vias); <code>_cast_mummy_path</code> &rarr; <code>_sfx("anubis_mummy_wrap", 1.0, -4.0)</code>; <code>_on_walker_ready</code> &rarr; <code>_sfx("anubis_mummy_ready", 0.82 if white else 1.0, -5.0)</code>; novo <code>_on_walker_stepped</code> &rarr; <code>_sfx("anubis_mummy_step", [1.0, 0.97, 1.02][i % 3], -8.0)</code>. <b>board.gd:</b> novo sinal <code>walker_stepped(cell, white)</code>, emitido em <code>_update_walk_mummies</code> no instante do swap do passo. <b>sound_mix.gd / settings.gd / strings.csv:</b> 5 canais novos no grupo &ldquo;Magias e avalia&ccedil;&otilde;es&rdquo; (<code>anubis_mummy_*</code>), padr&otilde;es 1.0 e r&oacute;tulos EN/PT. <code>_pick_upgrade</code> (escolha de carta de magia) segue com <code>sun_full</code>.</td></tr>
  <tr><td>Verifica&ccedil;&atilde;o p&oacute;s-integra&ccedil;&atilde;o</td><td>Grava&ccedil;&atilde;o nova do probe <b>sem</b> inje&ccedil;&atilde;o (<code>--set=ref</code>, jogo real tocando os pr&oacute;prios sons): a correla&ccedil;&atilde;o do &aacute;udio gravado casa com o kit C em aim (0,770), pick (0,495), wrap (0,786), ready (0,907) e passos (0,688/0,768/0,780); o sinal de passo dispara no quadro do swap (1 quadro antes da detec&ccedil;&atilde;o por polling do prot&oacute;tipo, ou seja, no in&iacute;cio real do passo); pico da mixagem 0,466 sem clipping. Teste novo <code>tests/test_mummy_audio.gd</code>: 55 ok, 0 falhas (5 WAVs e dura&ccedil;&otilde;es, canais/padr&otilde;es/r&oacute;tulos, aim/pick/wrap/ready/passos sem cair em placeholder, tons 1.0 e 0.82 do ready, tons 1.0/1.08 do pick em n&iacute;vel 2). <code>test_sound_mix</code> 44 ok; <code>test_anubis_run</code> 56 ok; <code>test_anubis_spells</code> 109 ok; <code>test_meta</code> 65 ok.</td></tr>
  <tr><td>Git</td><td>Estado anterior commitado em <code>2401207</code>; a integra&ccedil;&atilde;o do kit C, a op&ccedil;&atilde;o B do som de escolha de carta e os prot&oacute;tipos da pr&oacute;xima magia ainda n&atilde;o foram commitados.</td></tr>
</table>

<div class="note">Escolha registrada em 2026-12-19: <b>kit C &middot; Sopro do Duat</b>, implementado na M&uacute;mia Viajante. Ajustes de volume, timbre ou dura&ccedil;&atilde;o de qualquer um dos 5 sons ser&atilde;o feitos conforme a sua avalia&ccedil;&atilde;o; a pr&oacute;xima magia (Amarras de Linho) segue em prot&oacute;tipos &agrave; parte.</div>
</div>
</body>
</html>
"""
    with open(os.path.join(PAGE, "index.html"), "w", encoding="utf-8") as fh:
        fh.write(html)


def main():
    os.makedirs(os.path.join(PAGE, "video"), exist_ok=True)
    os.makedirs(os.path.join(PAGE, "img"), exist_ok=True)
    with open(os.path.join(AUD, "metrics.json"), "r", encoding="utf-8") as fh:
        md = json.load(fh)
    takes = [("ref", "ingame_atual.mp4"), ("A", "ingame_a_linho.mp4"), ("B", "ingame_b_sarcofago.mp4"),
             ("C", "ingame_c_duat.mp4")]
    info = {}
    cues_a = None
    for take, out_name in takes:
        cues = read_cues(take)
        if take == "A":
            cues_a = cues
        dst, first, count = encode(take, cues, out_name)
        vl, vp = lufs_peak(dst)
        info[take] = {"video": out_name, "first": first, "count": count, "dur": count / 30.0, "vlufs": vl, "vpeak": vp}
        print(take, out_name, "first", first, "frames", count, "dur", round(count / 30.0, 2), "LUFS", vl, "peak", vp)
    # preview LUFS
    for m in md["previews"]:
        l, pk = lufs_peak(os.path.join(AUD, m["preview"] + ".wav"))
        m["lufs"] = l
    # stills
    aim = int(cues_a["aim"]); pick = int(cues_a["pick"]); ready = int(cues_a["ready"])
    steps = [int(x) for x in cues_a["steps"].split(",")]
    frame_img("A", ready + 3).save(os.path.join(PAGE, "img", "poster_ingame.jpg"), quality=93)
    frame_img("A", aim + 3).resize((595, 1059), Image.LANCZOS).save(os.path.join(PAGE, "img", "still_aim.jpg"), quality=92)
    frame_img("A", steps[2] + 24).resize((595, 1059), Image.LANCZOS).save(os.path.join(PAGE, "img", "still_match.jpg"), quality=92)
    out, cols = make_contact(cues_a)
    print("contact", out, [c[0] for c in cols])
    render_page(md, {m["preview"]: m for m in md["previews"]}, info, cols)
    print("page built at", os.path.join(PAGE, "index.html"))


if __name__ == "__main__":
    main()
