"""Builds the review page for the Ankh of Return (Anubis spell 3) audio prototypes: 3 kits (A/B/C) x 6 beats,
with 8 in-game videos (win path: aim/cast/pick/place; lose path: aim/cast/warn/expire) for atual + A + B + C.

Inputs:
  docs/art-previews/anubis-ankh-retorno-som-2026-12-19/audio/  (tools/audio/anubis_ankh_sfx.py)
  captures/anubis_ankh_sfx/{win,lose}_{ref,A,B,C}/f%08d.png + f.wav + cues.txt  (tests/probe_anubis_ankh_sfx.gd)
Outputs (in docs/art-previews/anubis-ankh-retorno-som-2026-12-19/):
  video/{win,lose}_*.mp4, img/*.jpg, index.html
Run: python tools/art/make_anubis_ankh_review.py
"""
import json
import os
import re
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "anubis-ankh-retorno-som-2026-12-19")
AUD = os.path.join(PAGE, "audio")
CAP = os.path.join(ROOT, "captures", "anubis_ankh_sfx")
LEAD = 0.023
PRE = 14
WIN_POST = 27
LOSE_POST = 28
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


def encode(take, mode, cues, out_name):
    aim = int(cues["aim"])
    end_total = int(cues["end_total"])
    first = aim - PRE
    if mode == "win":
        last = min(int(cues["place"]) + WIN_POST, end_total - 1)
    else:
        last = min(int(cues["expire"]) + LOSE_POST, end_total - 1)
    count = last - first + 1
    src = os.path.join(CAP, take, "f%08d.png")
    wav = os.path.join(CAP, take, "f.wav")
    dst = os.path.join(PAGE, "video", out_name)
    audio_ss = first / 30.0 - LEAD
    run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-framerate", "30", "-start_number", str(first),
         "-i", src, "-ss", "%.6f" % audio_ss, "-i", wav, "-frames:v", str(count),
         "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2", "-shortest", "-movflags", "+faststart", dst])
    return dst, first, last, count


def frame_img(take, f):
    return Image.open(os.path.join(CAP, take, "f%08d.png" % f)).convert("RGB")


def make_contact(cues, mode, out_name):
    aim = int(cues["aim"]); cast = int(cues["cast"]); end_t = int(cues["end_total"])
    if mode == "win":
        pick = int(cues["pick"]); place = int(cues["place"])
        cols = [(aim + 3, "aim (estêncil)"), (cast - 8, "traço do ankh"), (cast + 6, "cast (picker 3 s)"),
                (pick + 2, "pick (chip escolhido)"), (place + 3, "place (bloco volta)"),
                (min(place + 26, end_t - 1), "depois")]
    else:
        warn = int(cues["warn"]); expire = int(cues["expire"])
        cols = [(aim + 3, "aim (estêncil)"), (cast - 8, "traço do ankh"), (cast + 8, "cast (picker 3 s)"),
                (warn + 2, "barra vermelha (warn)"), (expire + 3, "expire (carga perdida)"),
                (min(expire + 25, end_t - 1), "depois")]
    rows = [(f"{mode}_ref", "Atual (placeholders)"), (f"{mode}_A", "A · Pulso do Ankh"),
            (f"{mode}_B", "B · Areia do Tempo"), (f"{mode}_C", "C · Sopro do Retorno")]
    cw, ch = 150, 267
    pad, head, top = 6, 24, 8
    W = pad + (cw + pad) * len(cols)
    H = top + (ch + head + pad) * len(rows)
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    f_small = ImageFont.truetype(FONT_BODY, 12)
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
    out = os.path.join(PAGE, "img", out_name)
    sheet.save(out, quality=92)
    return out, cols


def fmt(v, n=2):
    return ("%." + str(n) + "f") % v


def comma(s):
    return s.replace(".", ",")


def render_page(md, info, cols_win, cols_lose, cues_win, cues_lose):
    beats = {(m["set"], m["beat"]): m for m in md["beats"]}
    pv = {m["preview"]: m for m in md["previews"]}
    first_w = info["win"]["first"]
    first_l = info["lose"]["first"]
    aim_w = (int(cues_win["aim"]) - first_w) / 30.0
    cast_w = (int(cues_win["cast"]) - first_w) / 30.0
    pick_w = (int(cues_win["pick"]) - first_w) / 30.0
    place_w = (int(cues_win["place"]) - first_w) / 30.0
    cast_l = (int(cues_lose["cast"]) - first_l) / 30.0
    warn_l = (int(cues_lose["warn"]) - first_l) / 30.0
    expire_l = (int(cues_lose["expire"]) - first_l) / 30.0

    def video_card(key, kind, title, video, desc):
        i = info[kind]
        return f"""
  <div class="look">
    <h3>{title}</h3>
    <video src="video/{video}" controls playsinline preload="metadata" poster="img/poster_{kind}.jpg"></video>
    <div class="cap">V&iacute;deo no jogo ({comma(fmt(i['dur'], 1))} s) &middot; LUFS {comma(fmt(i['vlufs'], 1))} &middot; pico {comma(fmt(i['vpeak'], 1))} dBFS</div>
    <p class="sub" style="font-size:13px">{desc}</p>
  </div>"""

    win_videos = video_card("ref", "win", "Atual &middot; placeholders (antes da integra&ccedil;&atilde;o)", "win_atual.mp4",
                            "Hoje: <code>cutin</code> 1,15&times; no aim, <code>cutin</code> 1,05&times; no cast, <code>land</code> 1,12&times; no pick e <code>land</code> 0,86&times; no place.")
    win_videos += video_card("A", "win", "A &middot; Pulso do Ankh (escolhido &middot; implementado &middot; win)", "win_a_pulso.mp4",
                             "Kit A: aim, cast (picker abre), pick do chip e place (bloco volta).")
    win_videos += video_card("B", "win", "B &middot; Areia do Tempo (win)", "win_b_areia.mp4",
                             "Kit B: aim, cast, pick e place.")
    win_videos += video_card("C", "win", "C &middot; Sopro do Retorno (win)", "win_c_sopro.mp4",
                             "Kit C: aim, cast, pick e place.")
    lose_videos = video_card("ref", "lose", "Atual &middot; placeholders (antes da integra&ccedil;&atilde;o)", "lose_atual.mp4",
                             "Hoje: <code>cutin</code> no aim/cast; a 3 s sem escolha toca <code>shatter</code> 0,7&times; e mostra “Carga perdida!”.")
    lose_videos += video_card("A", "lose", "A &middot; Pulso do Ankh (escolhido &middot; implementado &middot; lose)", "lose_a_pulso.mp4",
                              "Kit A: aim, cast, warn (barra vermelha, ~1 s restante) e expire.")
    lose_videos += video_card("B", "lose", "B &middot; Areia do Tempo (lose)", "lose_b_areia.mp4",
                              "Kit B: aim, cast, warn e expire.")
    lose_videos += video_card("C", "lose", "C &middot; Sopro do Retorno (lose)", "lose_c_sopro.mp4",
                              "Kit C: aim, cast, warn e expire.")

    sets_html = ""
    for sk, title, sub, body, li in [
        ("A", "A &middot; Pulso do Ankh",
         "Cora&ccedil;&atilde;o/tambor de moldura, cordas abafadas e sino dourado suave (R&eacute;/L&aacute;)",
         "<b>Clima:</b> o bloco volta com um &ldquo;lub-dub&rdquo; de cora&ccedil;&atilde;o (dois doums), arpejo ascendente D4&ndash;A4&ndash;D5 e um sino dourado suave. O aim chama com D3&ndash;A3&ndash;D4; o cast abre o picker com acorde de sinos D4/A4/D5; o warn &eacute; uma batida dupla r&aacute;pida; o expire &eacute; uma batida fraca com A3 caindo para F3.",
         ["<b>aim</b> (0,92 s): doum + D3 &rarr; A3 &rarr; D4 + sino D5 suave + tek.",
          "<b>cast</b> (0,84 s): doum + sinos D4/A4/D5 + A3 + ar suave.",
          "<b>pick</b> (0,21 s): estalo de madeira + A4 dedilhado + baque de dedo.",
          "<b>place</b> (0,84 s): lub-dub + D4 &rarr; A4 &rarr; D5 + sinos D5/A5 + brilhos D6/A5.",
          "<b>warn</b> (0,24 s): pulso duplo grave de tambor (150&rarr;88 Hz e 140&rarr;82 Hz).",
          "<b>expire</b> (0,66 s): doum fraco + A3 &rarr; F3 caindo + sopro + toque surdo."]),
        ("B", "B &middot; Areia do Tempo",
         "Cascatas e fios de areia, batidas de seixo, vento baixo e cordas tipo oud (R&eacute;/L&aacute;)",
         "<b>Clima:</b> areia do tempo: gr&acirc;nulos de areia (bandas 700&ndash;3000 Hz, gr&atilde;os curtos), vento baixo, batidas de seixo e dedilhados de oud. O cast revolve areia ao abrir o picker; o place junta a areia subindo enquanto o arpejo D4&ndash;A4&ndash;D5 sobe; o warn &eacute; uma chacoalhada curta de areia; o expire &eacute; a areia escorrendo para baixo com A3 &rarr; F3.",
         ["<b>aim</b> (0,96 s): vento baixo + fio de areia (18 gr&atilde;os) + D3 &rarr; A3 + tek.",
          "<b>cast</b> (0,86 s): redemoinho de areia + 26 gr&atilde;os + doum + D3/A3/D4 + estalo oco.",
          "<b>pick</b> (0,22 s): seixo (620/980/1450 Hz) + baque + 3 gr&atilde;os.",
          "<b>place</b> (0,86 s): areia subindo + 22 gr&atilde;os + doum + D4 &rarr; A4 &rarr; D5 + sino A4 + tek.",
          "<b>warn</b> (0,26 s): chacoalhada dupla de areia + batida grave.",
          "<b>expire</b> (0,68 s): areia escorrendo (20 gr&atilde;os + duas ondas descendo) + A3 &rarr; F3 + vento."]),
        ("C", "C &middot; Sopro do Retorno",
         "Ar escuro retido, madeira oca e coro abafado (R&eacute;/L&aacute;) &mdash; continua a fam&iacute;lia Sopro do Duat",
         "<b>Clima:</b> a mesma paleta do kit C aprovado da M&uacute;mia (Sopro do Duat): ar escuro, toques ocos e coro abafado D/L&aacute;. No place o sopro &ldquo;volta&rdquo; subindo (hoo D3 &rarr; A3 &rarr; D4 + lavagem de ar + brilho E5); o warn s&atilde;o duas batidas ocas; o expire &eacute; o sopro liberado e morrendo com D3 &rarr; A2.",
         ["<b>aim</b> (1,00 s): ar escuro subindo + hoo D3/A3/D4 + toque oco.",
          "<b>cast</b> (0,86 s): baque oco + sopro de ar + hoo D3/A3 + 2 estalos de osso.",
          "<b>pick</b> (0,22 s): madeira/osso oco (380/620/980 Hz) + sopro curto + ping A4 suave.",
          "<b>place</b> (0,86 s): baque oco + ar subindo em 2 bandas + hoo D3 &rarr; A3 &rarr; D4 + brilho E5 + estalos.",
          "<b>warn</b> (0,26 s): batida oca dupla (220/380 e 196/340 Hz) + sopro curto.",
          "<b>expire</b> (0,70 s): suspiro em 2 bandas + D3 &rarr; A2 + baque oco + estalo de osso."]),
    ]:
        sets_html += f"""
  <div class="kit">
    <h3>{title}</h3>
    <div class="cap" style="margin-bottom:6px"><b>{sub}</b></div>
    <p class="sub">{body}</p>
    <audio controls preload="none" src="audio/win_{sk}.wav"></audio>
    <div class="cap">Pr&eacute;via do caminho de sucesso (aim &rarr; cast &rarr; pick &rarr; place; ganhos do jogo)</div>
    <audio controls preload="none" src="audio/lose_{sk}.wav"></audio>
    <div class="cap">Pr&eacute;via do caminho de carga perdida (aim &rarr; cast &rarr; warn em 2,88 s &rarr; expire em 3,90 s)</div>
    <table class="mini">
      <tr><th>Ouvir s&oacute;</th><th></th></tr>
      <tr><td>aim</td><td><audio controls preload="none" src="audio/{sk}_aim.wav"></audio></td></tr>
      <tr><td>cast (isolado; em jogo soma a nota do desenho)</td><td><audio controls preload="none" src="audio/{sk}_cast.wav"></audio></td></tr>
      <tr><td>pick (tons 1,0 / 1,08)</td><td><audio controls preload="none" src="audio/picks_{sk}.wav"></audio></td></tr>
      <tr><td>place (bloco volta)</td><td><audio controls preload="none" src="audio/{sk}_place.wav"></audio></td></tr>
      <tr><td>warn (tons 1,0 / 1,10)</td><td><audio controls preload="none" src="audio/warns_{sk}.wav"></audio></td></tr>
      <tr><td>expire</td><td><audio controls preload="none" src="audio/{sk}_expire.wav"></audio></td></tr>
    </table>
    <ul class="cap">
      {"".join("<li>" + x + "</li>" for x in li)}
    </ul>
  </div>"""

    def bcell(sk, beat, key):
        m = beats[(sk, beat)]
        if key == "dur":
            return comma(fmt(m["dur"], 2)) + " s"
        if key == "rms":
            return comma(fmt(m["rms"], 3))
        if key == "cen":
            return str(m["centroid_hz"]) + " Hz"
        if key == "hi":
            return comma(fmt(m["pct_gt_2500"], 1)) + "%"
        return ""

    rows_html = ""
    for beat, label in [("aim", "aim"), ("cast", "cast"), ("pick", "pick"), ("place", "place"), ("warn", "warn (opcional)"), ("expire", "expire")]:
        rows_html += (f"<tr><td><b>{label}</b></td>"
                      f"<td>{bcell('A', beat, 'dur')} / {bcell('B', beat, 'dur')} / {bcell('C', beat, 'dur')}</td>"
                      f"<td>{bcell('A', beat, 'rms')} / {bcell('B', beat, 'rms')} / {bcell('C', beat, 'rms')}</td>"
                      f"<td>{bcell('A', beat, 'cen')} / {bcell('B', beat, 'cen')} / {bcell('C', beat, 'cen')}</td>"
                      f"<td>{bcell('A', beat, 'hi')} / {bcell('B', beat, 'hi')} / {bcell('C', beat, 'hi')}</td></tr>")

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - som da 3&ordf; magia do An&uacute;bis (Ankh do Retorno): 3 kits de prot&oacute;tipo (A/B/C)</title>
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
  table.m {{ border-collapse:collapse; width:100%; font-size:14px; margin:8px 0 12px; max-width:1150px; }}
  table.m th, table.m td {{ text-align:left; border-bottom:1px solid var(--line); padding:5px 8px; }}
  table.m th {{ color:var(--gold); font-weight:normal; }}
  .wide {{ max-width:1250px; width:100%; display:block; border:1px solid var(--line); border-radius:4px; margin-bottom:6px; }}
  @media (max-width:1150px) {{ .videos {{ grid-template-columns:repeat(2,1fr); }} .kits {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>3&ordf; magia do An&uacute;bis &middot; Ankh do Retorno: <em>prot&oacute;tipos de &aacute;udio &mdash; 3 kits (A/B/C) &times; 6 momentos</em></h1>
  <div class="sub">Egistone &middot; 2026-12-19 &middot; v&iacute;deos do jogo real (Movie Maker: PNG + WAV, 30 fps, 720&times;1280) com &aacute;udio real do jogo + audi&ccedil;&otilde;es isoladas. <b>Escolha do criador: kit A (Pulso do Ankh) aprovado e implementado</b> &mdash; o Ankh do Retorno toca os 6 WAVs pr&oacute;prios no jogo. B e C continuam nesta p&aacute;gina s&oacute; como audi&ecirc;ncia. Os v&iacute;deos mostram o veil de halftone do picker com <b>50% menos opacidade sobre o campo dos blocos</b> (pedido do criador, 2026-12-19).</div>
</header>
<div class="wrap">

<div class="note"><b>Escolha registrada em 2026-12-19: kit A &middot; Pulso do Ankh, implementado.</b> Os 6 WAVs do kit A viraram <code>assets/audio/duat/anubis_ankh_{{aim,cast,pick,place,warn,expire}}.wav</code>, com 6 canais pr&oacute;prios no grupo &ldquo;Magias e avalia&ccedil;&otilde;es&rdquo; (<code>snd_anubis_ankh_*</code>, padr&atilde;o 1.0). A magia n&atilde;o usa mais <code>cutin</code>/<code>land</code>/<code>shatter</code>: aim, cast, pick, place, warn (barra vermelha) e expire s&atilde;o pr&oacute;prios; o caso sem bloco destru&iacute;do usa o <code>expire</code> mais leve (pitch 1.06, &minus;7 dB). B e C seguem s&oacute; como audi&ecirc;ncia.</div>

<h2>Os 6 momentos do Ankh do Retorno (o que cada kit cobre)</h2>
<table class="m">
  <tr><th>Momento</th><th>No jogo</th><th>Hoje (placeholder)</th><th>Prot&oacute;tipo</th></tr>
  <tr><td><b>aim</b></td><td>abre o alvo em c&acirc;mera lenta (4 s) com o est&ecirc;ncil grande do ankh (la&ccedil;o + haste); o som de tra&ccedil;o &eacute; o UiSfx existente</td><td><code>cutin</code> 1,15&times; &minus;4 dB</td><td>0,92&ndash;1,00 s; toca a &minus;4 dB</td></tr>
  <tr><td><b>cast</b></td><td>o glifo fica pronto: o picker de blocos destru&iacute;dos abre no limiar do tabuleiro por 3 s (barra de tempo; fica vermelha abaixo de 34%); a nota do desenho toca em cima com o kit de avalia&ccedil;&atilde;o</td><td><code>cutin</code> 1,05&times; &minus;6 dB</td><td>0,84&ndash;0,86 s; toca a &minus;4 dB</td></tr>
  <tr><td><b>pick</b></td><td>um chip de bloco destru&iacute;do &eacute; escolhido; o painel muda para &ldquo;toque num bloco para substitu&iacute;-lo&rdquo; e o mundo segue parado</td><td><code>land</code> 1,12&times; &minus;5 dB</td><td>0,21&ndash;0,22 s; toca a &minus;5 dB</td></tr>
  <tr><td><b>place</b></td><td>um bloco do tabuleiro &eacute; trocado pelo bloco escolhido (o bloco volta com fa&iacute;scas douradas) e o mundo retoma</td><td><code>land</code> 0,86&times; &minus;4 dB</td><td>0,84&ndash;0,86 s; toca a &minus;3 dB</td></tr>
  <tr><td><b>warn</b> (opcional)</td><td>a barra de tempo cruza 34% (resta ~1 s): fica vermelha e pulsa</td><td><i>nada</i></td><td>0,24&ndash;0,26 s; toca uma vez a &minus;7 dB</td></tr>
  <tr><td><b>expire</b></td><td>os 3 s acabam sem escolha: &ldquo;Carga perdida!&rdquo; e o mundo retoma (tamb&eacute;m serve, mais leve, para o caso sem blocos destru&iacute;dos)</td><td><code>shatter</code> 0,7&times; &minus;6 dB</td><td>0,66&ndash;0,70 s; toca a &minus;5 dB</td></tr>
</table>

<h2>Os 8 v&iacute;deos (An&uacute;bis n&iacute;vel 1, 3 chips, picker de 3 s)</h2>
<div class="note">Roteiro do caminho de <b>sucesso</b> (v&iacute;deos win, {comma(fmt(info['win']['dur'], 2))} s): 0,47 s abre o aim ({comma(fmt(aim_w, 2))} s) &mdash; toca o <b>aim</b>; o ankh &eacute; desenhado em 2 tra&ccedil;os (la&ccedil;o + haste) em {comma(fmt(cast_w - aim_w, 2))} s; em <b>{comma(fmt(cast_w, 2))} s</b> o cast abre o picker &mdash; toca o <b>cast</b> (e a avalia&ccedil;&atilde;o PERFECT do desenho, do kit de avalia&ccedil;&atilde;o); em <b>{comma(fmt(pick_w, 2))} s</b> o chip do meio &eacute; escolhido &mdash; toca o <b>pick</b>; em <b>{comma(fmt(place_w, 2))} s</b> um bloco do tabuleiro &eacute; substitu&iacute;do &mdash; toca o <b>place</b>. Roteiro do caminho de <b>carga perdida</b> (v&iacute;deos lose, {comma(fmt(info['lose']['dur'], 2))} s): mesmo aim/cast em {comma(fmt(cast_l, 2))} s; em <b>{comma(fmt(warn_l, 2))} s</b> a barra fica vermelha &mdash; toca o <b>warn</b>; em <b>{comma(fmt(expire_l, 2))} s</b> o picker expira &mdash; toca o <b>expire</b> e aparece &ldquo;Carga perdida!&rdquo;.</div>
<div class="note"><b>Halftone do picker:</b> <code>scripts/fx/halftone_dim.gdshader</code> ganhou <code>block_rect</code> (120, 210, 480&times;960 px) e <code>block_opacity = 0.5</code>: a opacidade do veil cai 50% s&oacute; sobre o campo dos blocos (borda suave de 4 px); fora dele o veil continua igual. Medido no still do picker (595&times;1059): lumin&acirc;ncia m&eacute;dia da &aacute;rea dos blocos 54,1 &rarr; 80,6 (ao n&iacute;vel do lado de fora, ~80), enquanto a &aacute;rea externa ficou igual. Os 8 v&iacute;deos foram regravados com o shader novo.</div>

<h2>Sucesso: o bloco volta (win)</h2>
<div class="videos">
{win_videos}
</div>

<h2>Carga perdida: os 3 s acabam (lose)</h2>
<div class="videos">
{lose_videos}
</div>

<h2>Os 3 kits &mdash; audi&ccedil;&otilde;es isoladas</h2>
<div class="kits">
{sets_html}
</div>

<h2>Refer&ecirc;ncia: como o jogo toca hoje (placeholders)</h2>
<table class="mini" style="max-width:680px">
  <tr><th>Ouvir</th><th></th></tr>
  <tr><td>Sucesso atual (cutin 1,15&times; &rarr; cutin 1,05&times; &rarr; land 1,12&times; &rarr; land 0,86&times;)</td><td><audio controls preload="none" src="audio/win_current.wav"></audio></td></tr>
  <tr><td>Carga perdida atual (cutin + cutin + shatter 0,7&times; aos 3,9 s)</td><td><audio controls preload="none" src="audio/lose_current.wav"></audio></td></tr>
  <tr><td>aim atual (cutin 1,15&times; &minus;4 dB)</td><td><audio controls preload="none" src="audio/aim_current.wav"></audio></td></tr>
  <tr><td>cast atual (cutin 1,05&times; &minus;6 dB)</td><td><audio controls preload="none" src="audio/cast_current.wav"></audio></td></tr>
  <tr><td>pick atual (land 1,12&times; &minus;5 dB)</td><td><audio controls preload="none" src="audio/pick_current.wav"></audio></td></tr>
  <tr><td>place atual (land 0,86&times; &minus;4 dB)</td><td><audio controls preload="none" src="audio/place_current.wav"></audio></td></tr>
  <tr><td>expire atual (shatter 0,7&times; &minus;6 dB)</td><td><audio controls preload="none" src="audio/expire_current.wav"></audio></td></tr>
</table>

<h2>Formas de onda e espectrogramas (mesma escala)</h2>
<img class="wide" src="audio/chart_win.png" alt="Pr&eacute;vias de sucesso: atual, A, B e C com marca&ccedil;&otilde;es de aim, cast, pick e place">
<div class="cap">Pr&eacute;vias de sucesso (RMS: atual {comma(fmt(pv['win_current']['rms'], 3))} &middot; A {comma(fmt(pv['win_A']['rms'], 3))} &middot; B {comma(fmt(pv['win_B']['rms'], 3))} &middot; C {comma(fmt(pv['win_C']['rms'], 3))}; pico 0,85).</div>
<img class="wide" src="audio/chart_lose.png" alt="Pr&eacute;vias de carga perdida: atual, A, B e C com marca&ccedil;&otilde;es de aim, cast, warn e expire">
<div class="cap">Pr&eacute;vias de carga perdida (RMS: atual {comma(fmt(pv['lose_current']['rms'], 3))} &middot; A {comma(fmt(pv['lose_A']['rms'], 3))} &middot; B {comma(fmt(pv['lose_B']['rms'], 3))} &middot; C {comma(fmt(pv['lose_C']['rms'], 3))}).</div>
<img class="wide" src="audio/chart_beats.png" alt="Os 18 WAVs puros: A, B e C em aim, cast, pick, place, warn e expire">
<div class="cap">Os 18 WAVs puros (pico normalizado 0,85): linhas = kits A, B, C; colunas = aim, cast, pick, place, warn, expire.</div>

<h2>Medi&ccedil;&otilde;es dos WAVs puros (44,1 kHz mono 16-bit)</h2>
<table class="m">
  <tr><th>Momento</th><th>Dura&ccedil;&atilde;o (A / B / C)</th><th>RMS (A / B / C)</th><th>Centro espectral (A / B / C)</th><th>&gt;2,5 kHz (A / B / C)</th></tr>
  {rows_html}
</table>
<div class="cap">Todos os 18 sons ficam em registro grave/m&eacute;dio, sem agudos cortantes (&gt;3,5 kHz &le; 1,4%, o maior sendo a areia do kit B; a maioria &le; 0,2%).</div>

<h2>Contato dos v&iacute;deos</h2>
<img class="wide" src="img/contato_win.jpg" alt="Folha de contato do caminho de sucesso: atual, A, B e C">
<div class="cap">Sucesso &mdash; linhas = atual / A / B / C; colunas = quadros {", ".join("f%d" % c[0] for c in cols_win)} ({", ".join(c[1] for c in cols_win)}).</div>
<img class="wide" src="img/contato_lose.jpg" alt="Folha de contato do caminho de carga perdida: atual, A, B e C">
<div class="cap">Carga perdida &mdash; linhas = atual / A / B / C; colunas = quadros {", ".join("f%d" % c[0] for c in cols_lose)} ({", ".join(c[1] for c in cols_lose)}).</div>

<h2>Como os prot&oacute;tipos foram feitos e gravados</h2>
<table class="m">
  <tr><th>Item</th><th>Detalhe</th></tr>
  <tr><td>S&iacute;ntese</td><td><code>tools/audio/anubis_ankh_sfx.py</code> (s&iacute;ntese do zero, sem samples): 18 WAVs (<code>{{A,B,C}}_{{aim,cast,pick,place,warn,expire}}.wav</code>), pr&eacute;vias (<code>win_*</code>, <code>lose_*</code>, <code>picks_*</code>, <code>warns_*</code>), refer&ecirc;ncia atual (<code>win_current</code>, <code>lose_current</code>, <code>*_current</code>), <code>metrics.json</code> e os gr&aacute;ficos <code>chart_win.png</code>, <code>chart_lose.png</code>, <code>chart_beats.png</code>.</td></tr>
  <tr><td>Ganhos da mixagem</td><td>aim &minus;4 dB &middot; cast &minus;4 dB &middot; pick &minus;5 dB &middot; place &minus;3 dB &middot; warn &minus;7 dB &middot; expire &minus;5 dB; pr&eacute;vias: pick em 1,0 / 1,08 e warn em 1,0 / 1,10; warn em cast + 3&times;(1&minus;0,34) = +1,98 s; expire em cast + 3,00 s.</td></tr>
  <tr><td>Probe no jogo real</td><td><code>tests/probe_anubis_ankh_sfx.gd</code>: <code>game_3d</code> com An&uacute;bis n&iacute;vel 1, tabuleiro latino determin&iacute;stico, 4 blocos destru&iacute;dos de verdade (<code>destroy_cells</code>) para encher o hist&oacute;rico; abre o aim e desenha o ankh real (la&ccedil;o + haste pelo est&ecirc;ncil, com tra&ccedil;o vis&iacute;vel quadro a quadro) via <code>_on_aim_input</code>; o cast abre o picker no release e a nota&ccedil;&atilde;o sai PERFECT com o som de avalia&ccedil;&atilde;o real. <code>--mode=win</code>: clica o chip 1 pelo <code>_on_ankh_input</code> e depois um bloco do tabuleiro (revive). <code>--mode=lose</code>: espera a barra cruzar 34% (warn) e o picker expirar (expire). Com <code>--set=A|B|C</code>, silencia <code>cutin</code>/<code>land</code>/<code>shatter</code> s&oacute; durante os momentos da magia e toca os WAVs do kit no barramento SFX (carregados direto do disco, sem import); <code>--set=ref</code> grava os placeholders atuais.</td></tr>
  <tr><td>Capturas e v&iacute;deos</td><td><code>captures/anubis_ankh_sfx/{{win,lose}}_{{ref,A,B,C}}/f%08d.png + f.wav + cues.txt</code> (fora do git; win: 203 quadros, aim f126, cast f148, pick f156, place f174; lose: 266 quadros, warn f209, expire f239). <code>tools/art/make_anubis_ankh_review.py</code> corta os 8 v&iacute;deos (win f112..f201, {comma(fmt(info['win']['dur'], 2))} s; lose f112..f265, {comma(fmt(info['lose']['dur'], 2))} s; <code>-ss</code> compensa os 23 ms medidos do Movie Maker), gera as folhas de contato e esta p&aacute;gina.</td></tr>
  <tr><td>Confer&ecirc;ncia de &aacute;udio</td><td>Correla&ccedil;&atilde;o no &aacute;udio gravado: win &mdash; aim &minus;3 ms, cast 0 ms, pick 0 ms, place &minus;3 ms (ncc 0,39&ndash;0,93); lose &mdash; aim &minus;3 ms, cast 0 ms, warn &minus;7 ms, expire &minus;4 ms (ncc 0,57&ndash;0,96); pico da mixagem &le; 0,63 sem clipping; <code>ref</code> casa com os placeholders (cutin 1,15 / 1,05, land 1,12 / 0,86, shatter 0,7) e n&atilde;o com os kits.</td></tr>
  <tr><td>Integra&ccedil;&atilde;o (feita, kit A)</td><td><b>WAVs:</b> <code>assets/audio/duat/anubis_ankh_aim.wav</code> (0,92 s), <code>anubis_ankh_cast.wav</code> (0,84 s), <code>anubis_ankh_pick.wav</code> (0,21 s), <code>anubis_ankh_place.wav</code> (0,84 s), <code>anubis_ankh_warn.wav</code> (0,24 s), <code>anubis_ankh_expire.wav</code> (0,66 s) = c&oacute;pia exata de <code>{{A}}_*.wav</code>. <b>game_3d.gd:</b> <code>_begin_spell_aim("ankh_return")</code> &rarr; <code>_sfx("anubis_ankh_aim", 1.0, -4.0)</code>; <code>_begin_ankh_flow</code> &rarr; <code>_sfx("anubis_ankh_cast", 1.0, -4.0)</code> (a nota do desenho continua no kit de avalia&ccedil;&atilde;o) e, sem blocos destru&iacute;dos, <code>_sfx("anubis_ankh_expire", 1.06, -7.0)</code>; <code>_on_ankh_input</code> &rarr; <code>anubis_ankh_pick</code> (−5 dB) e <code>anubis_ankh_place</code> (−3 dB); <code>_on_ankh_expired</code> &rarr; <code>anubis_ankh_expire</code> (1.0, −5 dB); novo <code>_update_ankh_warn()</code> em <code>_process</code> &rarr; um <code>anubis_ankh_warn</code> (−7 dB) quando <code>ankh_choose_left</code> cruza <code>choose_time &times; 0,34</code> (mesmo limiar da barra vermelha; flag <code>_ankh_warned</code> reseta ao sair de &ldquo;choose&rdquo; e no <code>demo_reset</code>). <b>sound_mix.gd / settings.gd / strings.csv:</b> 6 canais novos no grupo &ldquo;Magias e avalia&ccedil;&otilde;es&rdquo; (<code>anubis_ankh_*</code>), padr&otilde;es 1.0 e r&oacute;tulos EN/PT.</td></tr>
  <tr><td>Verifica&ccedil;&atilde;o p&oacute;s-integra&ccedil;&atilde;o</td><td>Grava&ccedil;&atilde;o nova do probe <b>sem</b> inje&ccedil;&atilde;o (<code>--set=ref</code>, win e lose): correla&ccedil;&atilde;o com o kit A em win &mdash; aim &minus;3 ms (0,600), cast 0 ms (0,603), pick 0 ms (0,707), place &minus;3 ms (0,933); lose &mdash; warn e expire disparados pelo pr&oacute;prio jogo ~1 quadro antes do polling do probe (ncc 0,903 e 0,923); pico da mixagem 0,609 sem clipping; <code>cutin</code>/<code>shatter</code> ausentes (0,06 e 0,00) e o <code>land</code> n&atilde;o &eacute; mais tocado (teste). Teste novo <code>tests/test_ankh_audio.gd</code>: 67 ok, 0 falhas (6 WAVs/dura&ccedil;&otilde;es, canais/padr&otilde;es/r&oacute;tulos, aim/cast sem cutin, pick/place sem land, warn &uacute;nico no &uacute;ltimo ~1 s, expire sem shatter, reset do flag, hist&oacute;rico vazio com expire leve 1.06). <code>test_sound_mix</code> 44 ok; <code>test_anubis_run</code> 56 ok; <code>test_anubis_spells</code> 109 ok; <code>test_mummy_audio</code> 55 ok; <code>test_linen_audio</code> 56 ok; <code>test_meta</code> 65 ok.</td></tr>
  <tr><td>Git</td><td>&Uacute;ltimo commit: <code>dcc336b</code>. Ainda n&atilde;o commitados: integra&ccedil;&atilde;o do kit A do Ankh, prot&oacute;tipos/p&aacute;gina do Ankh e a mudan&ccedil;a do halftone (<code>scripts/fx/halftone_dim.gdshader</code>).</td></tr>
</table>

<div class="note">Escolha registrada em 2026-12-19: <b>kit A &middot; Pulso do Ankh</b>, implementado no Ankh do Retorno. Ajustes de volume, timbre, dura&ccedil;&atilde;o ou intensidade ser&atilde;o feitos conforme a sua avalia&ccedil;&atilde;o.</div>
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
    names = {"win": ("win_atual.mp4", "win_a_pulso.mp4", "win_b_areia.mp4", "win_c_sopro.mp4"),
             "lose": ("lose_atual.mp4", "lose_a_pulso.mp4", "lose_b_areia.mp4", "lose_c_sopro.mp4")}
    tags = ["ref", "A", "B", "C"]
    info = {}
    cues_win = cues_lose = None
    for kind in ["win", "lose"]:
        for i, s in enumerate(tags):
            take = f"{kind}_{s}"
            cues = read_cues(take)
            if s == "A":
                if kind == "win":
                    cues_win = cues
                else:
                    cues_lose = cues
            dst, first, last, count = encode(take, kind, cues, names[kind][i])
            vl, vp = lufs_peak(dst)
            info[kind] = {"first": first, "last": last, "count": count, "dur": count / 30.0, "vlufs": vl, "vpeak": vp}
            print(kind, s, names[kind][i], "f", first, last, "frames", count, "dur", round(count / 30.0, 2), "LUFS", vl, "peak", vp)
    for m in md["previews"]:
        l, pk = lufs_peak(os.path.join(AUD, m["preview"] + ".wav"))
        m["lufs"] = l
    # posters + contact sheets (from kit A takes; rows still include all four takes)
    cast_w = int(cues_win["cast"]); pick_w = int(cues_win["pick"]); cast_l = int(cues_lose["cast"]); warn_l = int(cues_lose["warn"])
    frame_img("win_A", cast_w + 6).save(os.path.join(PAGE, "img", "poster_win.jpg"), quality=93)
    frame_img("lose_A", warn_l + 2).save(os.path.join(PAGE, "img", "poster_lose.jpg"), quality=93)
    cw, cols_win = make_contact(cues_win, "win", "contato_win.jpg")
    cl, cols_lose = make_contact(cues_lose, "lose", "contato_lose.jpg")
    print("contacts", cols_win, cols_lose)
    render_page(md, info, cols_win, cols_lose, cues_win, cues_lose)
    print("page built at", os.path.join(PAGE, "index.html"))


if __name__ == "__main__":
    main()
