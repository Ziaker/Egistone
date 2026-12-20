"""Builds the review page for the Duat Flames (Anubis spell 4) audio prototypes: 3 kits (A/B/C) x 5 beats
(aim, cast/ignite, loop bed, detonate, out) with 4 in-game videos (atual + A + B + C).

Inputs:
  docs/art-previews/anubis-chamas-duat-som-2026-12-19/audio/  (tools/audio/anubis_duat_sfx.py)
  captures/anubis_duat_sfx/{ref,A,B,C}/f%08d.png + f.wav + cues.txt  (tests/probe_anubis_duat_sfx.gd)
Outputs (in docs/art-previews/anubis-chamas-duat-som-2026-12-19/):
  video/ingame_*.mp4, img/*.jpg, index.html
Run: python tools/art/make_anubis_duat_review.py
"""
import json
import os
import re
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "anubis-chamas-duat-som-2026-12-19")
AUD = os.path.join(PAGE, "audio")
CAP = os.path.join(ROOT, "captures", "anubis_duat_sfx")
LEAD = 0.023
PRE = 14
POST_OUT = 32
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
    out_f = int(cues["out"])
    end_total = int(cues["end_total"])
    first = aim - PRE
    last = min(out_f + POST_OUT, end_total - 1)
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
    return Image.open(os.path.join(CAP, take, f"f{f:08d}.png")).convert("RGB")


def make_contact(cues):
    aim = int(cues["aim"]); cast = int(cues["cast"]); det = int(cues["detonate"]); out_f = int(cues["out"])
    end_f = int(cues["end_total"]) - 1
    f_out = min(out_f + 8, end_f)
    cols = [(aim + 4, "f%d · aim" % (aim + 4), "estêncil das balanças"),
            (cast - 4, "f%d · 3º traço" % (cast - 4), "correntes + balanças"),
            (cast + 6, "f%d · cast" % (cast + 6), "ignição + PERFECT"),
            (cast + 24, "f%d · chamas" % (cast + 24), "~0,8 s acesas"),
            (det + 3, "f%d · estouro" % (det + 3), "detonate · COMBO ×12"),
            (f_out, "f%d · out" % f_out, "chamas apagando")]
    rows = [("ref", "Atual (placeholders)"), ("A", "A · Brasa Azul"), ("B", "B · Sino do Duat"), ("C", "C · Coro do Duat")]
    cw, ch = 150, 267
    pad, col_head, row_head, top = 6, 36, 22, 6
    W = pad + (cw + pad) * len(cols)
    H = top + col_head + (ch + row_head + pad) * len(rows)
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    f_small = ImageFont.truetype(FONT_BODY, 12)
    f_detail = ImageFont.truetype(FONT_BODY, 11)
    f_head = ImageFont.truetype(FONT_TITLE, 13)
    for c, (f, l1, l2) in enumerate(cols):
        x = pad + c * (cw + pad) + 2
        d.text((x, top), l1, font=f_small, fill=GOLD)
        d.text((x, top + 17), l2, font=f_detail, fill=CREAM)
    for r, (take, lab) in enumerate(rows):
        y = top + col_head + r * (ch + row_head + pad)
        d.text((pad + 2, y + 2), lab, font=f_head, fill=GOLD)
        for c, (f, l1, l2) in enumerate(cols):
            x = pad + c * (cw + pad)
            im = frame_img(take, f).resize((cw, ch), Image.LANCZOS)
            sheet.paste(im, (x, y + row_head))
            d.rectangle([x - 1, y + row_head - 1, x + cw, y + row_head + ch], outline=(74, 58, 44))
    out = os.path.join(PAGE, "img", "contato_ingame.jpg")
    sheet.save(out, quality=92)
    return out, cols


def fmt(v, n=2):
    return ("%." + str(n) + "f") % v


def comma(s):
    return s.replace(".", ",")


def render_page(md, infos, cols, cues):
    beats = {(m["set"], m["beat"]): m for m in md["beats"]}
    pv = {m["preview"]: m for m in md["previews"]}
    info = infos["ref"]
    first = info["first"]
    aim_t = (int(cues["aim"]) - first) / 30.0
    cast_t = (int(cues["cast"]) - first) / 30.0
    det_t = (int(cues["detonate"]) - first) / 30.0
    out_t = (int(cues["out"]) - first) / 30.0

    def video_card(take_key, title, video, desc):
        i = infos[take_key]
        return f"""
  <div class="look">
    <h3>{title}</h3>
    <video src="video/{video}" controls playsinline preload="metadata" poster="img/poster_ingame.jpg"></video>
    <div class="cap">V&iacute;deo no jogo ({comma(fmt(i['dur'], 1))} s) &middot; LUFS {comma(fmt(i['vlufs'], 1))} &middot; pico {comma(fmt(i['vpeak'], 1))} dBFS</div>
    <p class="sub" style="font-size:13px">{desc}</p>
  </div>"""

    videos = video_card("ref", "Atual &middot; placeholders antigos (antes da integra&ccedil;&atilde;o)", "ingame_atual.mp4",
                        "Como o jogo tocava antes: <code>cutin</code> 1,15&times; no aim, <code>phase</code> 0,8&times; no cast (+ nota PERFECT), <b>nada</b> durante as chamas e, no estouro, o impacto gen&ecirc;rico do combo (<code>impact</code> 0,92&times;, +0,2 dB, count 12) com as notas/estilha&ccedil;os normais.")
    videos += video_card("A", "A &middot; Brasa Azul (escolhido &middot; implementado)", "ingame_a_brasa.mp4",
                         "Kit A: aim, cast (igni&ccedil;&atilde;o), cama de fogo azul, detonate (estouro, no lugar do impacto gen&eacute;rico) e out (apaga).")
    videos += video_card("B", "B &middot; Sino do Duat (audi&ecirc;ncia &middot; n&atilde;o escolhido)", "ingame_b_sino.mp4",
                         "Kit B: aim, cast, cama de bronze/vento, detonate e out.")
    videos += video_card("C", "C &middot; Coro do Duat (audi&ecirc;ncia &middot; n&atilde;o escolhido)", "ingame_c_coro.mp4",
                         "Kit C: aim, cast, coro/ar retido, detonate e out.")

    sets_html = ""
    for sk, title, sub, body, li in [
        ("A", "A &middot; Brasa Azul",
         "Fogo azul escuro: rugido baixo, estalos de brasa, whoosh de igni&ccedil;&atilde;o e estouro grave (Sol/R&eacute;)",
         "<b>Clima:</b> o fogo em si: um rugido baixo (150&ndash;560 Hz) respirando, crepitar de brasas (estalos curtos 850&ndash;2.500 Hz), igni&ccedil;&atilde;o com &ldquo;fwoom&rdquo; e baque, e no estouro um sub grave (40&rarr;86 Hz) com rajada de fogo e chuva de brasas. O out &eacute; a chama morrendo num sopro curto.",
         ["<b>aim</b> (0,96 s): sopro de fogo baixo + 9 estalos + doum + D3/A3 + tek.",
          "<b>cast</b> (1,00 s): &ldquo;fwoom&rdquo; de igni&ccedil;&atilde;o (140&ndash;760 Hz) + doum 132&rarr;62 Hz + 15 estalos de brasa + D3/A3 + bronze G3 suave.",
          "<b>loop</b> (2,000 s, sem costura): rugido 150&ndash;560 Hz com 2 respira&ccedil;&otilde;es + chama 500&ndash;1.300 Hz + chiado 1.100&ndash;2.600 Hz + drone 73,5/98/147 Hz + 12 estalos.",
          "<b>detonate</b> (1,20 s): sub 40&rarr;86 Hz + baque modal 130 Hz + whoosh escuro 150&ndash;860 Hz + 24 estalos + bronze G2/D3 + cauda de fogo.",
          "<b>out</b> (0,70 s): sopro descendente + 4 estalos morrendo + doum 90&rarr;54 Hz + hush."]),
        ("B", "B &middot; Sino do Duat",
         "Bronze opaco, pancadas de pedra, vento baixo e brasas (Sol/R&eacute;) &mdash; mais grave e solene",
         "<b>Clima:</b> sino de bronze do Duat: badaladas opacas em G2/G3, pancadas de pedra, vento baixo e brasas. A cama &eacute; um zumbido de bronze G2/D3/G3 com vento e poucos estalos; o estouro &eacute; um clangor pesado (G2/D3/G3 + pancada de pedra) com sub boom e rajada de fogo; o out &eacute; a badalada morrendo. &Eacute; o kit mais grave (centro ~160&ndash;420 Hz).",
         ["<b>aim</b> (0,96 s): vento + pancada de pedra 165 Hz + bronze G3 (D4) + G2 + 3 estalos.",
          "<b>cast</b> (1,02 s): bronze G2+G3 + pancada de pedra 190 Hz + baque 62&rarr;118 Hz + rajada de fogo + 7 estalos.",
          "<b>loop</b> (2,000 s, sem costura): bronze G2/D3/G3 + vento 150&ndash;520 Hz + chama 600&ndash;1.400 Hz + 5 estalos.",
          "<b>detonate</b> (1,18 s): clangor G2/D3/G3 + sub 36&rarr;80 Hz + pedra 178 Hz + rajada de fogo + 15 estalos + poeira.",
          "<b>out</b> (0,72 s): badalada G3/D3 morrendo + sopro + baque 55&rarr;101 Hz + 3 estalos."]),
        ("C", "C &middot; Coro do Duat",
         "Ar escuro retido, coro peri&oacute;dico (R&eacute;/L&aacute;) e madeira oca &mdash; continua a fam&iacute;lia Sopro do Duat",
         "<b>Clima:</b> a fam&iacute;lia do kit C aprovado da M&uacute;mia (Sopro do Duat): ar escuro, madeira oca e coro abafado D/L&aacute;. A cama &eacute; um coro peri&oacute;dico (D3/A3/D4 com vibrato de 4,5 Hz) respirando sobre o ar; o cast acende com baque oco + fwoosh + hoo; o estouro &eacute; um grande coro D3/A3/D4/A4 com sub e whoosh; o out &eacute; o sopro liberado morrendo (D3&rarr;A2).",
         ["<b>aim</b> (1,00 s): ar subindo + hoo D3/A3/D4 + toque oco + 4 estalos.",
          "<b>cast</b> (1,02 s): baque oco 68&rarr;144 Hz + fwoosh 330&ndash;1.500 Hz + rugido baixo + hoo D3/A3 + 2 estalos de osso + 5 brasas.",
          "<b>loop</b> (2,000 s, sem costura): ar 260&ndash;820 Hz + ar 620&ndash;1.650 Hz + chiado + coro D3/A3/D4 (vibrato 4,5 Hz) + 6 estalos.",
          "<b>detonate</b> (1,18 s): baque oco + sub 38&rarr;84 Hz + coro D3/A3/D4/A4 + whoosh 300&ndash;1.500 Hz + lavagem de ar + 3 estalos de osso + 8 brasas.",
          "<b>out</b> (0,72 s): suspiro em 2 bandas + hoo D3&rarr;A2 + baque oco + estalo de osso."]),
    ]:
        sets_html += f"""
  <div class="kit">
    <h3>{title}</h3>
    <div class="cap" style="margin-bottom:6px"><b>{sub}</b></div>
    <p class="sub">{body}</p>
    <audio controls preload="none" src="audio/kit_{sk}.wav"></audio>
    <div class="cap">Pr&eacute;via do kit (aim &rarr; cast &rarr; cama com fades de 0,625 s &rarr; detonate &rarr; out; ganhos do jogo)</div>
    <audio controls preload="none" src="audio/burn_{sk}.wav"></audio>
    <div class="cap">S&oacute; a queima: cast + 3 s de cama (fade-in e fade-out de 0,625 s)</div>
    <table class="mini">
      <tr><th>Ouvir s&oacute;</th><th></th></tr>
      <tr><td>aim</td><td><audio controls preload="none" src="audio/{sk}_aim.wav"></audio></td></tr>
      <tr><td>cast (igni&ccedil;&atilde;o; em jogo soma a nota do desenho)</td><td><audio controls preload="none" src="audio/{sk}_cast.wav"></audio></td></tr>
      <tr><td>loop (2,0 s, loop nativo)</td><td><audio controls loop preload="none" src="audio/{sk}_loop.wav"></audio></td></tr>
      <tr><td>detonate (estouro)</td><td><audio controls preload="none" src="audio/{sk}_detonate.wav"></audio></td></tr>
      <tr><td>out (apaga)</td><td><audio controls preload="none" src="audio/{sk}_out.wav"></audio></td></tr>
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
    for beat, label in [("aim", "aim"), ("cast", "cast (igni&ccedil;&atilde;o)"), ("loop", "loop (2,0 s)"),
                        ("detonate", "detonate (estouro)"), ("out", "out (apaga)")]:
        rows_html += (f"<tr><td><b>{label}</b></td>"
                      f"<td>{bcell('A', beat, 'dur')} / {bcell('B', beat, 'dur')} / {bcell('C', beat, 'dur')}</td>"
                      f"<td>{bcell('A', beat, 'rms')} / {bcell('B', beat, 'rms')} / {bcell('C', beat, 'rms')}</td>"
                      f"<td>{bcell('A', beat, 'cen')} / {bcell('B', beat, 'cen')} / {bcell('C', beat, 'cen')}</td>"
                      f"<td>{bcell('A', beat, 'hi')} / {bcell('B', beat, 'hi')} / {bcell('C', beat, 'hi')}</td></tr>")

    seam_rows = ""
    for sk in ["A", "B", "C"]:
        m = beats[(sk, "loop")]
        seam_rows += f"<tr><td>{sk}</td><td>{m['seam_jump']}</td><td>{m['seam_p999_step']}</td><td>sem costura (salto &lt; passo normal)</td></tr>"

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - som da 4&ordf; magia do An&uacute;bis (Chamas do Duat): 3 kits de prot&oacute;tipo (A/B/C)</title>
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
  table.m {{ border-collapse:collapse; width:100%; font-size:14px; margin:8px 0 12px; max-width:1050px; }}
  table.m th, table.m td {{ text-align:left; border-bottom:1px solid var(--line); padding:5px 8px; }}
  table.m th {{ color:var(--gold); font-weight:normal; }}
  .wide {{ max-width:1250px; width:100%; display:block; border:1px solid var(--line); border-radius:4px; margin-bottom:6px; }}
  @media (max-width:1150px) {{ .videos {{ grid-template-columns:repeat(2,1fr); }} .kits {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>4&ordf; magia do An&uacute;bis &middot; Chamas do Duat: <em>prot&oacute;tipos de &aacute;udio &mdash; 3 kits (A/B/C) &times; 5 momentos</em></h1>
  <div class="sub">Egistone &middot; 2026-12-19 &middot; v&iacute;deos do jogo real (Movie Maker: PNG + WAV, 30 fps, 720&times;1280) com &aacute;udio real do jogo + audi&ccedil;&otilde;es isoladas. <b>Escolha do criador: kit A (Brasa Azul) aprovado e implementado</b> (2026-12-20) &mdash; as Chamas do Duat tocam os 5 WAVs pr&oacute;prios no jogo. B e C continuam nesta p&aacute;gina s&oacute; como audi&ecirc;ncia. Os 4 v&iacute;deos foram gravados antes da integra&ccedil;&atilde;o (Atual = placeholders antigos; A/B/C = kits injetados pelo probe). As chamas azuis s&atilde;o o pr&oacute;prio visual do jogo (campo de chamas + bloco queimado + brasas).</div>
</header>
<div class="wrap">

<div class="note"><b>Escolha registrada em 2026-12-20: kit A &middot; Brasa Azul, implementado.</b> Os 5 WAVs do kit A viraram <code>assets/audio/duat/anubis_duat_{{aim,cast,loop,detonate,out}}.wav</code>, com 5 canais pr&oacute;prios no grupo &ldquo;Magias e avalia&ccedil;&otilde;es&rdquo; (<code>snd_anubis_duat_*</code>, padr&atilde;o 1.0). A magia n&atilde;o usa mais <code>cutin</code>/<code>phase</code>/impacto gen&eacute;rico/aus&ecirc;ncia nas chamas: aim, cast, cama em loop, detonate e out s&atilde;o pr&oacute;prios; no estouro, o <code>detonate</code> toma o lugar do som gen&eacute;rico do combo (as notas/estilha&ccedil;os e o restante do combo continuam). B e C seguem s&oacute; como audi&ecirc;ncia.</div>

<h2>Os 5 momentos das Chamas do Duat (o que cada kit cobre)</h2>
<table class="m">
  <tr><th>Momento</th><th>No jogo</th><th>Hoje (placeholder)</th><th>Prot&oacute;tipo</th></tr>
  <tr><td><b>aim</b></td><td>abre o alvo em c&acirc;mera lenta (4 s) com o est&ecirc;ncil das balan&ccedil;as (3 tra&ccedil;os: mastro+base, trave, correntes+balan&ccedil;as); o som de tra&ccedil;o &eacute; o UiSfx existente</td><td><code>cutin</code> 1,15&times; &minus;4 dB</td><td>0,96&ndash;1,00 s; toca a &minus;4 dB</td></tr>
  <tr><td><b>cast</b> (igni&ccedil;&atilde;o)</td><td>o glifo fica pronto: 1/2/3 blocos do fundo viram queimados (fa&iacute;scas azuis/escuras + tremor) e o campo de chamas azuis acende no p&eacute; do po&ccedil;o (<code>flame_amt</code> sobe a 1,6/s = 0,625 s), com fuligem e brasas; a nota do desenho toca por cima</td><td><code>phase</code> 0,8&times; &minus;4 dB</td><td>1,00&ndash;1,02 s; toca a &minus;4 dB</td></tr>
  <tr><td><b>loop</b></td><td>enquanto h&aacute; bloco queimado: chamas azuis baixas, fuligem e brasas subindo do bloco; o campo some em 0,625 s quando o &uacute;ltimo queimado some</td><td><i>nada</i></td><td><b>loop de 2,000 s sem costura</b>, a &minus;11 dB, seguindo <code>flame_amt</code> (fade de 0,625 s na entrada e na sa&iacute;da)</td></tr>
  <tr><td><b>detonate</b></td><td>um bloco queimado entra num match: todos os blocos normais daquele s&iacute;mbolo no tabuleiro s&atilde;o detonados junto (ex.: 12 blocos + COMBO &times;12)</td><td>impacto gen&eacute;rico do combo (<code>impact</code> 0,92&times;, +0,2 dB no count 12) + notas/estilha&ccedil;os</td><td>1,18&ndash;1,20 s; toca a &minus;2 dB no instante do match (no lugar ou por cima do impacto gen&eacute;rico)</td></tr>
  <tr><td><b>out</b> (apaga)</td><td>o &uacute;ltimo bloco queimado sai do tabuleiro: o campo de chamas apaga em 0,625 s</td><td><i>nada</i></td><td>0,70&ndash;0,72 s; toca a &minus;6 dB</td></tr>
</table>

<h2>Os 4 v&iacute;deos gravados antes da integra&ccedil;&atilde;o (An&uacute;bis n&iacute;vel 1, 1 bloco queimado, estouro de 12 blocos)</h2>
<div class="note">Roteiro ({comma(fmt(info['dur'], 2))} s): 0,47 s abre o aim ({comma(fmt(aim_t, 2))} s) &mdash; toca o <b>aim</b>; as balan&ccedil;as s&atilde;o desenhadas no est&ecirc;ncil real em 3 tra&ccedil;os ({comma(fmt(cast_t - aim_t, 2))} s, nota&ccedil;&atilde;o <b>PERFECT</b> com o som de avalia&ccedil;&atilde;o real); em <b>{comma(fmt(cast_t, 2))} s</b> o cast marca o bloco do canto inferior esquerdo como queimado e acende as chamas &mdash; tocam o <b>cast</b> e come&ccedil;a o <b>loop</b>; depois de ~{comma(fmt(det_t - cast_t, 2))} s de queima, uma linha de 3 &eacute; for&ccedil;ada a passar pelo bloco queimado e em <b>{comma(fmt(det_t, 2))} s</b> ocorre o estouro (12 blocos do s&iacute;mbolo + COMBO &times;12) &mdash; toca o <b>detonate</b>; o bloco queimado sai e em <b>{comma(fmt(out_t, 2))} s</b> as chamas come&ccedil;am a apagar &mdash; toca o <b>out</b> e o loop some com o campo.</div>

<div class="videos">
{videos}
</div>

<h2>Os 3 kits &mdash; audi&ccedil;&otilde;es isoladas</h2>
<div class="kits">
{sets_html}
</div>

<h2>Refer&ecirc;ncia: como o jogo tocava antes da integra&ccedil;&atilde;o (placeholders)</h2>
<table class="mini" style="max-width:700px">
  <tr><th>Ouvir</th><th></th></tr>
  <tr><td>Sequ&ecirc;ncia atual (aim + cast + sil&ecirc;ncio na queima + impacto gen&eacute;rico no estouro; sem out e sem a nota de avalia&ccedil;&atilde;o do desenho)</td><td><audio controls preload="none" src="audio/kit_current.wav"></audio></td></tr>
  <tr><td>aim atual (cutin 1,15&times; &minus;4 dB)</td><td><audio controls preload="none" src="audio/aim_current.wav"></audio></td></tr>
  <tr><td>cast atual (phase 0,8&times; &minus;4 dB)</td><td><audio controls preload="none" src="audio/cast_current.wav"></audio></td></tr>
  <tr><td>impacto gen&eacute;rico do combo no estouro de 12 blocos (impact 0,92&times;, +0,2 dB)</td><td><audio controls preload="none" src="audio/impact_current.wav"></audio></td></tr>
</table>

<h2>Formas de onda, espectrogramas e emenda do loop</h2>
<img class="wide" src="audio/chart_kits.png" alt="Pr&eacute;vias atual, A, B e C com marca&ccedil;&otilde;es de aim, cast, cama, detonate e out">
<div class="cap">Pr&eacute;vias cronometradas (RMS: atual {comma(fmt(pv['kit_current']['rms'], 3))} &middot; A {comma(fmt(pv['kit_A']['rms'], 3))} &middot; B {comma(fmt(pv['kit_B']['rms'], 3))} &middot; C {comma(fmt(pv['kit_C']['rms'], 3))}; pico 0,85). O atual fica em sil&ecirc;ncio durante as chamas.</div>
<img class="wide" src="audio/chart_beats.png" alt="Os 15 WAVs puros: A, B e C em aim, cast, loop, detonate e out">
<div class="cap">Os 15 WAVs puros (pico normalizado 0,85): linhas = kits A, B, C; colunas = aim, cast, loop (2,0 s), detonate, out.</div>
<img class="wide" src="audio/chart_loop_seam.png" alt="Emenda do loop: &uacute;ltimos 0,30 s + primeiros 0,30 s de A, B e C">
<div class="cap">Emenda do loop (fim &rarr; in&iacute;cio em 0,0 s): cont&iacute;nua nos tr&ecirc;s kits (100% peri&oacute;dico: ru&iacute;do moldado em FFT, senoides em m&uacute;ltiplos de 0,5 Hz, estalos que decaem dentro da volta).</div>
<table class="m" style="max-width:760px">
  <tr><th>Loop</th><th>Salto na emenda (amostra)</th><th>P99,9 dos passos internos</th><th>Resultado</th></tr>
  {seam_rows}
</table>

<h2>Medi&ccedil;&otilde;es dos WAVs puros (44,1 kHz mono 16-bit)</h2>
<table class="m">
  <tr><th>Momento</th><th>Dura&ccedil;&atilde;o (A / B / C)</th><th>RMS (A / B / C)</th><th>Centro espectral (A / B / C)</th><th>&gt;2,5 kHz (A / B / C)</th></tr>
  {rows_html}
</table>
<div class="cap">Todos os 15 sons ficam em registro grave/m&eacute;dio, sem agudos cortantes (&gt;3,5 kHz &le; 0,14% em todos; &gt;2,5 kHz &le; 1,32%). O B &eacute; o mais grave (loops e estouro ~200 Hz de centro); o A, o mais &ldquo;crepitante&rdquo;.</div>

<h2>Contato dos v&iacute;deos</h2>
<img class="wide" src="img/contato_ingame.jpg" alt="Folha de contato: atual, A, B e C em aim, tra&ccedil;o, cast, chamas, estouro e depois">
<div class="cap">Linhas = atual / A / B / C; colunas = {", ".join(c[2] for c in cols)} (quadros {", ".join("f%d" % c[0] for c in cols)}). As 4 linhas s&atilde;o visualmente id&ecirc;nticas &mdash; s&oacute; o som muda.</div>

<h2>Como os prot&oacute;tipos foram feitos e gravados</h2>
<table class="m">
  <tr><th>Item</th><th>Detalhe</th></tr>
  <tr><td>S&iacute;ntese</td><td><code>tools/audio/anubis_duat_sfx.py</code> (s&iacute;ntese do zero, sem samples): 15 WAVs (<code>{{A,B,C}}_{{aim,cast,loop,detonate,out}}.wav</code>), pr&eacute;vias (<code>kit_*</code>, <code>burn_*</code>), refer&ecirc;ncia atual (<code>kit_current</code>, <code>aim_current</code>, <code>cast_current</code>, <code>impact_current</code>), <code>metrics.json</code> e gr&aacute;ficos <code>chart_kits.png</code>, <code>chart_beats.png</code>, <code>chart_loop_seam.png</code>.</td></tr>
  <tr><td>Ganhos da mixagem</td><td>aim &minus;4 dB &middot; cast &minus;4 dB &middot; loop &minus;11 dB &middot; detonate &minus;2 dB &middot; out &minus;6 dB; a cama segue <code>flame_amt</code> (fade de 0,625 s na entrada e na sa&iacute;da, igual ao shader das chamas).</td></tr>
  <tr><td>Probe no jogo real</td><td><code>tests/probe_anubis_duat_sfx.gd</code>: <code>game_3d</code> com An&uacute;bis n&iacute;vel 1, tabuleiro latino determin&iacute;stico, sem matches; abre o aim e desenha as balan&ccedil;as no est&ecirc;ncil real (mastro+base, trave, correntes+balan&ccedil;as) com tra&ccedil;o vis&iacute;vel quadro a quadro; o cast marca o bloco do fundo como queimado (PERFECT real com som de avalia&ccedil;&atilde;o); espera ~1 s de chamas; for&ccedil;a uma linha de 3 passando pelo bloco queimado; o jogo detona os 12 blocos do s&iacute;mbolo; espera o bloco sair e as chamas apagarem. Com <code>--set=A|B|C</code>, silencia <code>cutin</code>/<code>phase</code>/<code>impact</code> s&oacute; nos momentos da magia e toca os WAVs do kit no barramento SFX (carregados direto do disco); o loop usa <code>AudioStreamWAV.LOOP_FORWARD</code> com volume = <code>flame_amt</code> &times; ganho. <code>--set=ref</code> grava os placeholders atuais.</td></tr>
  <tr><td>Capturas e v&iacute;deos</td><td><code>captures/anubis_duat_sfx/{{ref,A,B,C}}/f%08d.png + f.wav + cues.txt</code> (fora do git; 222 quadros, aim f97, cast f130, detonate f162, out f190). <code>tools/art/make_anubis_duat_review.py</code> corta os 4 v&iacute;deos (f83..f221, {comma(fmt(info['dur'], 2))} s; <code>-ss</code> compensa os 23 ms medidos do Movie Maker), gera a folha de contato e esta p&aacute;gina.</td></tr>
  <tr><td>Confer&ecirc;ncia de &aacute;udio</td><td>Correla&ccedil;&atilde;o (NCC) no WAV gravado (<code>f.wav</code>): aim &minus;7 ms (0,66&ndash;0,76), cast +2 ms (0,57&ndash;0,70), detonate +2 ms (0,68&ndash;0,74), out &minus;3 ms (0,67&ndash;0,69); o atual casa com <code>cutin</code>/<code>phase</code>/<code>impact</code> (0,54 / 0,33 / 0,87) e n&atilde;o com os templates dos kits (0,04&ndash;0,26). Pico &le; 0,73 sem clipping. Cama do loop: na diferen&ccedil;a kit &minus; atual, o &aacute;udio casa com o WAV do loop (NCC 0,86 A / 0,93 B / 0,92 C) come&ccedil;ando 34 ms (1 quadro) ap&oacute;s o cast, quando <code>flame_amt</code> passa de 0; ganho medido 0,17&ndash;0,18 = &minus;11 dB &times; 0,64 (Master 0,8 &times; SFX 0,8 da mixagem do jogo), ou seja, o loop entra e sai junto com o campo de chamas (0,625 s cada). No trecho s&oacute; de queima (cast + 0,8 s at&eacute; antes do estouro, 0,237 s) o RMS sobe de 0,046 (atual, s&oacute; m&uacute;sica) para 0,060 A / 0,068 B / 0,071 C; depois do out (out + 0,63 s) fica 0,064 no atual contra 0,092 A / 0,101 B / 0,102 C.</td></tr>
  <tr><td>Integra&ccedil;&atilde;o (feita, kit A)</td><td><b>WAVs:</b> <code>assets/audio/duat/anubis_duat_aim.wav</code> (0,96 s), <code>anubis_duat_cast.wav</code> (1,00 s), <code>anubis_duat_loop.wav</code> (2,00 s), <code>anubis_duat_detonate.wav</code> (1,20 s), <code>anubis_duat_out.wav</code> (0,70 s) = c&oacute;pia exata de <code>{{A}}_*.wav</code>. <b>game_3d.gd:</b> <code>_begin_spell_aim("duat_flames")</code> &rarr; <code>_sfx("anubis_duat_aim", 1.0, -4.0)</code>; ramo <code>duat_flames</code> de <code>_cast_drawing_spell</code> &rarr; <code>_sfx("anubis_duat_cast", 1.0, -4.0)</code> (a nota do desenho continua no kit de avalia&ccedil;&atilde;o); <code>duat_loop_player</code> criado em <code>_build_audio</code> (LOOP_FORWARD, bus SFX) e <code>_update_duat_audio()</code> em <code>_process</code> &rarr; volume = <code>linear_to_db(flame_amt) &minus; 11 dB</code> + canal, tocando enquanto <code>flame_amt &gt; 0,001</code> (mesmos 0,625 s de subida/queda do shader), pausado quando <code>paused/game_over/choosing_upgrade</code>; <code>out</code> (&minus;6 dB) quando a contagem de queimados vai de &gt;0 para 0 (reset em <code>demo_reset</code> zera a contagem e para o loop em sil&ecirc;ncio). <b>Detonate:</b> <code>board.last_duat_blast</code> (setado em <code>_start_matches</code> quando h&aacute; bloco queimado no match; zerado no in&iacute;cio do pr&oacute;ximo <code>_start_matches</code> e em <code>destroy_cells</code>); em <code>_on_cleared</code>, quando verdadeiro, toca <code>_sfx("anubis_duat_detonate", 1.0, -2.0)</code> e os <code>_impact(...)</code> daquele clear usam <code>sound = false</code> (o som gen&eacute;rico do combo d&aacute; lugar ao detonate; notas, voz, tremor, hitstop e popups continuam). <b>sound_mix.gd / settings.gd / strings.csv:</b> 5 canais novos no grupo &ldquo;Magias e avalia&ccedil;&otilde;es&rdquo; (<code>anubis_duat_*</code>), padr&otilde;es 1.0 e r&oacute;tulos EN/PT.</td></tr>
  <tr><td>Verifica&ccedil;&atilde;o p&oacute;s-integra&ccedil;&atilde;o</td><td>Grava&ccedil;&atilde;o nova do probe <b>sem</b> inje&ccedil;&atilde;o (<code>--set=ref</code>, <code>captures/anubis_duat_sfx/live</code>): mesmos 222 quadros e cues do anterior (aim f97, cast f130, detonate f162, out f190); o &aacute;udio nativo casa com os WAVs entregues &mdash; aim 0,70 a &minus;7 ms, cast 0,70 a +2 ms, detonate 0,70 a +2 ms, out 0,65 a &minus;3 ms; contra os placeholders antigos caiu para 0,05 (<code>cutin</code>), 0,03 (<code>phase</code>) e 0,10 (<code>impact</code>) &mdash; antes 0,54 / 0,33 / 0,90. Na diferen&ccedil;a para a captura antiga, a cama do loop casa com o WAV (NCC 0,80, ganho 0,177 = &minus;11 dB &times; 0,64, come&ccedil;ando no cast) e sobe o RMS da janela s&oacute; de queima de 0,046 para 0,060; o <code>out</code> casa (NCC 0,62, ganho 0,303; esperado 0,321) e o <code>detonate</code> aparece no lugar do impacto antigo (ganho +0,41 contra &minus;0,56 do impacto ausente). Teste novo <code>tests/test_duat_audio.gd</code>: 81 ok, 0 falhas. Regress&atilde;o: <code>test_sound_mix</code> 44, <code>test_meta</code> 65, <code>test_ankh_audio</code> 67, <code>test_linen_audio</code> 56, <code>test_mummy_audio</code> 55, <code>test_anubis_run</code> 56, <code>test_anubis_spells</code> 109, <code>test_board</code> 103, <code>test_sand_block</code> 76, <code>test_mummy</code> 111, <code>test_spells</code> 73, <code>test_seal_block</code> 94 (0 falhas).</td></tr>
  <tr><td>Git</td><td>&Uacute;ltimo commit: <code>4187909</code>. Ainda n&atilde;o commitados: integra&ccedil;&atilde;o do kit A das Chamas do Duat, <code>tests/test_duat_audio.gd</code>, gerador, probe, p&aacute;gina e audi&ccedil;&otilde;es.</td></tr>
</table>

<div class="note">Escolha registrada em 2026-12-20: <b>kit A &middot; Brasa Azul</b>, implementado nas Chamas do Duat. Ajustes de volume, timbre, dura&ccedil;&atilde;o ou intensidade ser&atilde;o feitos conforme a sua avalia&ccedil;&atilde;o.</div>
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
    names = {"ref": "ingame_atual.mp4", "A": "ingame_a_brasa.mp4", "B": "ingame_b_sino.mp4", "C": "ingame_c_coro.mp4"}
    info = None
    infos = {}
    cues_a = None
    for s in ["ref", "A", "B", "C"]:
        take = s
        cues = read_cues(take)
        if s == "A":
            cues_a = cues
        dst, first, last, count = encode(take, cues, names[s])
        vl, vp = lufs_peak(dst)
        info = {"first": first, "last": last, "count": count, "dur": count / 30.0, "vlufs": vl, "vpeak": vp}
        infos[s] = info
        print(s, names[s], "f", first, last, "frames", count, "dur", round(count / 30.0, 2), "LUFS", vl, "peak", vp)
    for m in md["previews"]:
        l, pk = lufs_peak(os.path.join(AUD, m["preview"] + ".wav"))
        m["lufs"] = l
    cast = int(cues_a["cast"]); det = int(cues_a["detonate"])
    frame_img("A", cast + 24).save(os.path.join(PAGE, "img", "poster_ingame.jpg"), quality=93)
    frame_img("A", det + 3).save(os.path.join(PAGE, "img", "still_detonate.jpg"), quality=93)
    frame_img("A", cast + 24).save(os.path.join(PAGE, "img", "still_burn.jpg"), quality=93)
    out, cols = make_contact(cues_a)
    print("contact", cols)
    render_page(md, infos, cols, cues_a)
    print("page built at", os.path.join(PAGE, "index.html"))


if __name__ == "__main__":
    main()
