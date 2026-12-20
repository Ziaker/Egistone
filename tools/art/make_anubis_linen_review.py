"""Builds the review page for the Linen Bindings (Anubis spell 2) audio prototypes: 3 kits (A/B/C) x 5 beats.

Inputs:
  docs/art-previews/anubis-amarras-linho-som-2026-12-19/audio/  (tools/audio/anubis_linen_sfx.py)
  captures/anubis_linen_sfx/{ref,A,B,C}/f%08d.png + f.wav + cues.txt  (tests/probe_anubis_linen_sfx.gd)
Outputs (in docs/art-previews/anubis-amarras-linho-som-2026-12-19/):
  video/ingame_{atual,a_no_de_linho,b_tranca,c_sopro}.mp4, img/*.jpg, index.html
Run: python tools/art/make_anubis_linen_review.py
"""
import json
import os
import re
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "anubis-amarras-linho-som-2026-12-19")
AUD = os.path.join(PAGE, "audio")
CAP = os.path.join(ROOT, "captures", "anubis_linen_sfx")
LEAD = 0.023
PRE = 10
POST = 26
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
    last = min(end + POST, int(cues.get("end_total", str(end + POST))) - 1)   # keep the whole end tail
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
    aim = int(cues["aim"]); cast = int(cues["cast"]); end = int(cues["end"])
    cols = [(aim + 6, "aim (lentidão, 3 laços)"), (cast - 30, "traço dos 3 laços"), (cast + 4, "cast (nó na ponta)"),
            (cast + 34, "amarras 1 s (4 pips)"), (cast + 101, "amarras 3,4 s (2 pips)"), (end + 5, "solta (fim)")]
    rows = [("ref", "Atual (placeholders)"), ("A", "A · Nó de Linho"), ("B", "B · Tranca do Sarcófago"),
            ("C", "C · Sopro Suspenso")]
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
    out = os.path.join(PAGE, "img", "contato_ingame.jpg")
    sheet.save(out, quality=92)
    return out, cols


def fmt(v, n=2):
    return ("%." + str(n) + "f") % v


def comma(s):
    return s.replace(".", ",")


def render_page(md, info, cols, cues):
    beats = {(m["set"], m["beat"]): m for m in md["beats"]}
    pv = {m["preview"]: m for m in md["previews"]}
    first_f = info["A"]["first"]
    last_f = first_f + int(info["A"]["count"]) - 1
    cast_t = (int(cues["cast"]) - first_f) / 30.0
    tick_ts = [(int(t) - first_f) / 30.0 for t in cues["ticks"].split(",")]
    end_t = (int(cues["end"]) - first_f) / 30.0
    ticks_txt = " / ".join(comma(fmt(t, 2)) for t in tick_ts)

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

    sets_html = ""
    for sk, title, sub, body, li in [
        ("A", "A &middot; N&oacute; de Linho",
         "Tecido, creque de corda, tambor de moldura e cordas abafadas (R&eacute;/L&aacute;)",
         "<b>Clima:</b> o mesmo universo org&acirc;nico do kit A da M&uacute;mia Viajante: pano esticado, um n&oacute; que aperta na hora do lan&ccedil;amento, corda dedilhada abafada e tambor. A cama das amarras &eacute; um tecido respirando com dois creques de corda por volta, sincronizados com o piscar dos pips.",
         ["<b>aim</b> (0,92 s): farfalhares de pano enrolado + doum + D3 &rarr; A3 &rarr; D4 dedilhados + tek.",
          "<b>cast</b> (0,80 s): &ldquo;thwack&rdquo; de pano esticado + baque grave + estalo de n&oacute; de madeira + D3/A3 + tek.",
          "<b>loop</b> (2,000 s, sem costura): tecido respirando (2 pulsos/volta) + drone D2/A2/D3 + 2 creques de corda.",
          "<b>tick</b> (0,16 s): conta de madeira (620/930/1380 Hz) + estalinho de pano.",
          "<b>end</b> (0,70 s): pano se soltando em duas ondas + A3 &rarr; D4 + doum de acomoda&ccedil;&atilde;o."]),
        ("B", "B &middot; Tranca do Sarc&oacute;fago",
         "Lintel de pedra que cai e trava, contas de corrente e bronze opaco (Sol/R&eacute;)",
         "<b>Clima:</b> pesado e solene: uma barra de pedra desce e tranca o topo, com contas de corrente balan&ccedil;ando durante as amarras e um sino de bronze opaco. Mais grave de todos (centro ~180&ndash;320 Hz); o mais &ldquo;f&iacute;sico&rdquo;.",
         ["<b>aim</b> (0,96 s): pedra arrastando + pancada de pedra + chocalho curto de corrente + bronze G3 (D4) + G2.",
          "<b>cast</b> (0,86 s): baque de lintel (56&rarr;118 Hz) + 2 pancadas de pedra + 4 elos met&aacute;licos + poeira + bronze curto.",
          "<b>loop</b> (2,000 s, sem costura): zumbido de pedra G2/D3/G3 com respira&ccedil;&atilde;o lenta + 2 tiquetaques de corrente por volta.",
          "<b>tick</b> (0,17 s): conta de pedra (470/770/1180 Hz) + estalo seco + thock grave.",
          "<b>end</b> (0,78 s): barra desliza para cima + clac de pedra + bronze G3/D4 liberando + acomoda&ccedil;&atilde;o grave."]),
        ("C", "C &middot; Sopro Suspenso",
         "Sopro escuro retido, madeira oca e coro peri&oacute;dico suave (R&eacute;/L&aacute;) &mdash; continua o kit C aprovado da M&uacute;mia",
         "<b>Clima:</b> a mesma paleta do kit C &ldquo;Sopro do Duat&rdquo; aprovado para a 1&ordf; magia: ar escuro, toques ocos de madeira/osso e um coro abafado em D/L&aacute;. Aqui a respira&ccedil;&atilde;o fica <b>suspensa</b> durante as amarras (loop de 2 s com inspira&ccedil;&atilde;o/exala&ccedil;&atilde;o lenta) e &eacute; solta no fim. Se aprovado, as duas magias do An&uacute;bis ficam na mesma fam&iacute;lia sonora.",
         ["<b>aim</b> (1,00 s): ar escuro subindo com 2 ondula&ccedil;&otilde;es de la&ccedil;o + &ldquo;hoo&rdquo; D3/A3 + toque oco.",
          "<b>cast</b> (0,86 s): baque oco (68&rarr;146 Hz) + sopro de ar + &ldquo;hoo&rdquo; D3/A3 + 3 estalos de osso.",
          "<b>loop</b> (2,000 s, sem costura): ar respirando (1 ciclo de inspira&ccedil;&atilde;o/exala&ccedil;&atilde;o) + coro D3/A3/D4 com vibrato + sopro fino.",
          "<b>tick</b> (0,17 s): madeira/osso oco (300/520/860 Hz) + sopro curto.",
          "<b>end</b> (0,80 s): suspiro de ar liberado em 2 bandas + &ldquo;hoo&rdquo; D3 &rarr; A2 descendo + baque oco + estalos de osso."]),
    ]:
        sets_html += f"""
  <div class="kit">
    <h3>{title}</h3>
    <div class="cap" style="margin-bottom:6px"><b>{sub}</b></div>
    <p class="sub">{body}</p>
    <audio controls preload="none" src="audio/kit_{sk}.wav"></audio>
    <div class="cap">Pr&eacute;via do kit (aim &rarr; cast &rarr; 5 s de amarras com pips &rarr; end; ganhos do jogo)</div>
    <audio controls preload="none" src="audio/lock_{sk}.wav"></audio>
    <div class="cap">S&oacute; as amarras (cast + 5 s de loop com fade 0,2/0,35 s + 4 ticks + end)</div>
    <table class="mini">
      <tr><th>Ouvir s&oacute;</th><th></th></tr>
      <tr><td>aim</td><td><audio controls preload="none" src="audio/{sk}_aim.wav"></audio></td></tr>
      <tr><td>cast (isolado; em jogo soma com a nota de avalia&ccedil;&atilde;o)</td><td><audio controls preload="none" src="audio/{sk}_cast.wav"></audio></td></tr>
      <tr><td>loop (2,0 s, sem costura; loop nativo)</td><td><audio controls loop preload="none" src="audio/{sk}_loop.wav"></audio></td></tr>
      <tr><td>tick &times;3 + tick final (+16%)</td><td><audio controls preload="none" src="audio/ticks_{sk}.wav"></audio></td></tr>
      <tr><td>end</td><td><audio controls preload="none" src="audio/{sk}_end.wav"></audio></td></tr>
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

    videos_html = video_card("ref", "Atual &middot; placeholders (antes da integra&ccedil;&atilde;o)", "ingame_atual.mp4",
                             "Hoje: <code>cutin</code> 1,15&times; no aim, <code>land</code> 0,72&times; no cast (+ a nota de avalia&ccedil;&atilde;o), e <b>nada</b> durante os 5 s de amarras nem ao soltar.")
    videos_html += video_card("A", "A &middot; N&oacute; de Linho", "ingame_a_no_de_linho.mp4",
                              "Kit A tocando nos 5 momentos: aim, cast, cama das amarras, ticks dos pips e end.")
    videos_html += video_card("B", "B &middot; Tranca do Sarc&oacute;fago (escolhido &middot; implementado)", "ingame_b_tranca.mp4",
                              "Kit B tocando nos 5 momentos: aim, cast, cama de pedra/corrente, ticks e end.")
    videos_html += video_card("C", "C &middot; Sopro Suspenso", "ingame_c_sopro.mp4",
                              "Kit C tocando nos 5 momentos: aim, cast, respira&ccedil;&atilde;o suspensa, ticks e suspiro final.")

    seam_rows = ""
    for sk in ["A", "B", "C"]:
        m = beats[(sk, "loop")]
        seam_rows += f"<tr><td>{sk}</td><td>{m['seam_jump']}</td><td>{m['seam_p999_step']}</td><td>sem costura (salto &lt; passo normal)</td></tr>"

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - som da 2&ordf; magia do An&uacute;bis (Amarras de Linho): 3 kits de prot&oacute;tipo (A/B/C)</title>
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
  .mid {{ max-width:760px; width:100%; display:block; border:1px solid var(--line); border-radius:4px; margin-bottom:6px; }}
  @media (max-width:1150px) {{ .videos {{ grid-template-columns:repeat(2,1fr); }} .kits {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>2&ordf; magia do An&uacute;bis &middot; Amarras de Linho: <em>prot&oacute;tipos de &aacute;udio &mdash; 3 kits (A/B/C) &times; 5 momentos</em></h1>
  <div class="sub">Egistone &middot; 2026-12-19 &middot; v&iacute;deos do jogo real (Movie Maker: PNG + WAV, 30 fps, 720&times;1280) com &aacute;udio real do jogo + audi&ccedil;&otilde;es isoladas. <b>Escolha do criador: kit B (Tranca do Sarc&oacute;fago) aprovado e implementado</b> &mdash; as Amarras de Linho tocam os 5 WAVs pr&oacute;prios no jogo. A e C continuam nesta p&aacute;gina s&oacute; como audi&ecirc;ncia. O kit C da 1&ordf; magia (Sopro do Duat) tamb&eacute;m j&aacute; est&aacute; implementado.</div>
</header>
<div class="wrap">

<div class="note"><b>Escolha registrada em 2026-12-19: kit B &middot; Tranca do Sarc&oacute;fago, implementado.</b> Os 5 WAVs do kit B viraram <code>assets/audio/duat/anubis_linen_{{aim,cast,loop,tick,end}}.wav</code>, com 5 canais pr&oacute;prios no grupo &ldquo;Magias e avalia&ccedil;&otilde;es&rdquo; (<code>snd_anubis_linen_*</code>, padr&atilde;o 1.0). A magia n&atilde;o usa mais <code>cutin</code>/<code>land</code>; a cama das amarras &eacute; um loop de 2,0 s no player pr&oacute;prio, os ticks saem quando cada pip apaga e o release toca ao zerar <code>wrap_left</code>. A e C seguem s&oacute; como audi&ecirc;ncia.</div>

<h2>Os 5 momentos das Amarras de Linho (o que cada kit cobre)</h2>
<table class="m">
  <tr><th>Momento</th><th>No jogo</th><th>Hoje (placeholder)</th><th>Prot&oacute;tipo</th></tr>
  <tr><td><b>aim</b></td><td>abre o alvo em c&acirc;mera lenta (4 s); o est&ecirc;ncil de 3 la&ccedil;os aparece e o jogador desenha um tra&ccedil;o cont&iacute;nuo em espiral (som de tra&ccedil;o da interface &eacute; o UiSfx existente)</td><td><code>cutin</code> 1,15&times; &minus;4 dB</td><td>0,92&ndash;1,00 s; toca a &minus;4 dB</td></tr>
  <tr><td><b>cast</b></td><td>ao soltar o tra&ccedil;o: a faixa de linho amarra a borda do topo do po&ccedil;o (<code>_impact</code> + faixa), come&ccedil;am as 5 / 10 / 15 s (Nv.1/2/3) e a nota&ccedil;&atilde;o do desenho (NICE/GOOD/PERFECT) toca em cima com o som pr&oacute;prio dela</td><td><code>land</code> 0,72&times; &minus;3 dB</td><td>0,80&ndash;0,86 s; toca a &minus;3 dB (a nota&ccedil;&atilde;o continua por conta do kit de avalia&ccedil;&atilde;o j&aacute; aprovado)</td></tr>
  <tr><td><b>loop</b></td><td>enquanto <code>wrap_left &gt; 0</code>: faixa de linho no topo, n&oacute;s nas pontas, pips vermelhos contando segundos; entra em 0,2 s, some nos &uacute;ltimos 0,35 s</td><td><i>nada</i></td><td><b>loop de 2,000 s sem costura</b>, repetido por 5/10/15 s; toca a &minus;10 dB seguindo o fade da faixa (0,2 s / 0,35 s)</td></tr>
  <tr><td><b>tick</b></td><td>a cada segundo um pip vermelho apaga (<code>ceil(wrap_left)</code> cai 5&rarr;4&rarr;3&rarr;2&rarr;1)</td><td><i>nada</i></td><td>0,16&ndash;0,17 s; 4 ticks em 5 s, a &minus;7 dB; o &uacute;ltimo (resta 1 s) em tom +16% como aviso</td></tr>
  <tr><td><b>end</b></td><td>as amarras acabam em 5 / 10 / 15 s; a faixa some e a magia volta a recarregar</td><td><i>nada</i></td><td>0,70&ndash;0,80 s; toca a &minus;5 dB no instante em que <code>wrap_left</code> zera</td></tr>
</table>

<h2>Os 4 v&iacute;deos (mesmo roteiro, An&uacute;bis n&iacute;vel 1: 5 s de amarras)</h2>
<ul class="sub">
  <li>0,00&ndash;0,33 s: tabuleiro parado; <b>0,33 s</b>: abre o aim em c&acirc;mera lenta com o est&ecirc;ncil de 3 la&ccedil;os &mdash; toca o <b>aim</b>;</li>
  <li>0,33&ndash;{comma(fmt(cast_t, 2))} s: o tra&ccedil;o cont&iacute;nuo dos 3 la&ccedil;os &eacute; desenhado pelo caminho real de input (<code>_on_aim_input</code>), com o som de tra&ccedil;o da interface do jogo;</li>
  <li><b>{comma(fmt(cast_t, 2))} s</b>: ao soltar, a magia lan&ccedil;a, a faixa de linho amarra o topo e a nota&ccedil;&atilde;o <b>PERFEITO</b> aparece com o som de avalia&ccedil;&atilde;o do jogo &mdash; toca o <b>cast</b> e come&ccedil;a o <b>loop</b>;</li>
  <li>{ticks_txt} s: cada pip apaga e toca um <b>tick</b> (o &uacute;ltimo em +16%); a faixa e a cama somem nos &uacute;ltimos 0,35 s;</li>
  <li><b>{comma(fmt(end_t, 2))} s</b>: as amarras acabam &mdash; toca o <b>end</b>; a tela volta ao tabuleiro at&eacute; {comma(fmt(info['A']['dur'], 2))} s.</li>
</ul>
<div class="note">Nos v&iacute;deos A/B/C, os placeholders <code>cutin</code>/<code>land</code> s&atilde;o silenciados s&oacute; em volta do aim e do cast e os WAVs do kit tocam no barramento SFX com os ganhos da tabela; a nota&ccedil;&atilde;o (som + placa) e o som de tra&ccedil;o s&atilde;o os reais do jogo. O tick &eacute; tocado pelo probe no quadro em que <code>wrap_left</code> cruza o segundo seguinte (a 1&ordf; marca&ccedil;&atilde;o cai ~1&ndash;3 quadros depois do pip visual; a integra&ccedil;&atilde;o vai disparar direto no <code>spells.tick</code>).</div>

<div class="videos">
{videos_html}
</div>

<h2>Os 3 kits &mdash; audi&ccedil;&otilde;es isoladas</h2>
<div class="kits">
{sets_html}
</div>

<h2>Refer&ecirc;ncia: como o jogo toca hoje (placeholders)</h2>
<table class="mini" style="max-width:680px">
  <tr><th>Ouvir</th><th></th></tr>
  <tr><td>Sequ&ecirc;ncia atual (aim + cast; sil&ecirc;ncio durante os 5 s e no fim)</td><td><audio controls preload="none" src="audio/kit_current.wav"></audio></td></tr>
  <tr><td>s&oacute; as amarras atuais (cast + 5 s de sil&ecirc;ncio)</td><td><audio controls preload="none" src="audio/lock_current.wav"></audio></td></tr>
  <tr><td>aim atual (cutin 1,15&times; &minus;4 dB)</td><td><audio controls preload="none" src="audio/aim_current.wav"></audio></td></tr>
  <tr><td>cast atual (land 0,72&times; &minus;3 dB; sem a nota&ccedil;&atilde;o)</td><td><audio controls preload="none" src="audio/cast_current.wav"></audio></td></tr>
</table>

<h2>Formas de onda, espectrogramas e emenda do loop</h2>
<img class="wide" src="audio/chart_kits.png" alt="Pr&eacute;vias dos kits atual, A, B e C com marca&ccedil;&otilde;es de aim, cast, ticks e end">
<div class="cap">Pr&eacute;vias cronometradas (RMS: atual {comma(fmt(pv['kit_current']['rms'], 3))} &middot; A {comma(fmt(pv['kit_A']['rms'], 3))} &middot; B {comma(fmt(pv['kit_B']['rms'], 3))} &middot; C {comma(fmt(pv['kit_C']['rms'], 3))}; pico 0,85). O atual emudece assim que a faixa aparece.</div>
<img class="wide" src="audio/chart_beats.png" alt="Os 15 WAVs puros: A, B e C em aim, cast, loop, tick e end">
<div class="cap">Os 15 WAVs puros (pico normalizado 0,85): linhas = kits A, B, C; colunas = aim, cast, loop (2,0 s), tick, end.</div>
<img class="wide" src="audio/chart_loop_seam.png" alt="Emenda do loop: &uacute;ltimos 0,30 s + primeiros 0,30 s de A, B e C">
<div class="cap">Emenda do loop (fim &rarr; in&iacute;cio em 0,0 s): a continua&ccedil;&atilde;o &eacute; cont&iacute;nua nos tr&ecirc;s kits. O loop &eacute; constru&iacute;do 100% peri&oacute;dico (ru&iacute;do moldado em FFT + senoides em m&uacute;ltiplos inteiros de 0,5 Hz + eventos que decaem dentro da volta).</div>
<table class="m" style="max-width:760px">
  <tr><th>Loop</th><th>Salto na emenda (amostra)</th><th>P99,9 dos passos internos</th><th>Resultado</th></tr>
  {seam_rows}
</table>

<h2>Medi&ccedil;&otilde;es dos WAVs puros (44,1 kHz mono 16-bit)</h2>
<table class="m">
  <tr><th>Momento</th><th>Dura&ccedil;&atilde;o (A / B / C)</th><th>RMS (A / B / C)</th><th>Centro espectral (A / B / C)</th><th>&gt;2,5 kHz (A / B / C)</th></tr>
  <tr><td><b>aim</b></td><td>{bcell('A','aim','dur')} / {bcell('B','aim','dur')} / {bcell('C','aim','dur')}</td><td>{bcell('A','aim','rms')} / {bcell('B','aim','rms')} / {bcell('C','aim','rms')}</td><td>{bcell('A','aim','cen')} / {bcell('B','aim','cen')} / {bcell('C','aim','cen')}</td><td>{bcell('A','aim','hi')} / {bcell('B','aim','hi')} / {bcell('C','aim','hi')}</td></tr>
  <tr><td><b>cast</b></td><td>{bcell('A','cast','dur')} / {bcell('B','cast','dur')} / {bcell('C','cast','dur')}</td><td>{bcell('A','cast','rms')} / {bcell('B','cast','rms')} / {bcell('C','cast','rms')}</td><td>{bcell('A','cast','cen')} / {bcell('B','cast','cen')} / {bcell('C','cast','cen')}</td><td>{bcell('A','cast','hi')} / {bcell('B','cast','hi')} / {bcell('C','cast','hi')}</td></tr>
  <tr><td><b>loop</b> (2,0 s)</td><td>{bcell('A','loop','dur')} / {bcell('B','loop','dur')} / {bcell('C','loop','dur')}</td><td>{bcell('A','loop','rms')} / {bcell('B','loop','rms')} / {bcell('C','loop','rms')}</td><td>{bcell('A','loop','cen')} / {bcell('B','loop','cen')} / {bcell('C','loop','cen')}</td><td>{bcell('A','loop','hi')} / {bcell('B','loop','hi')} / {bcell('C','loop','hi')}</td></tr>
  <tr><td><b>tick</b></td><td>{bcell('A','tick','dur')} / {bcell('B','tick','dur')} / {bcell('C','tick','dur')}</td><td>{bcell('A','tick','rms')} / {bcell('B','tick','rms')} / {bcell('C','tick','rms')}</td><td>{bcell('A','tick','cen')} / {bcell('B','tick','cen')} / {bcell('C','tick','cen')}</td><td>{bcell('A','tick','hi')} / {bcell('B','tick','hi')} / {bcell('C','tick','hi')}</td></tr>
  <tr><td><b>end</b></td><td>{bcell('A','end','dur')} / {bcell('B','end','dur')} / {bcell('C','end','dur')}</td><td>{bcell('A','end','rms')} / {bcell('B','end','rms')} / {bcell('C','end','rms')}</td><td>{bcell('A','end','cen')} / {bcell('B','end','cen')} / {bcell('C','end','cen')}</td><td>{bcell('A','end','hi')} / {bcell('B','end','hi')} / {bcell('C','end','hi')}</td></tr>
</table>
<div class="cap">Todos os 15 sons ficam em registro grave/m&eacute;dio, sem agudos cortantes (&gt;3,5 kHz &le; 0,1% em todos; &gt;2,5 kHz &le; 0,6%). O centro espectral mais alto &eacute; o tick A (583 Hz); o mais grave, o loop B (~178 Hz).</div>

<h2>Contato dos v&iacute;deos</h2>
<img class="wide" src="img/contato_ingame.jpg" alt="Folha de contato: atual, A, B e C em aim, tra&ccedil;o, cast, 1 s, 3,4 s e fim">
<div class="cap">Linhas = atual / A / B / C; colunas = quadros {", ".join("f%d" % c[0] for c in cols)} ({", ".join(c[1] for c in cols)}). As 4 linhas s&atilde;o visualmente id&ecirc;nticas &mdash; s&oacute; o som muda.</div>

<h2>Como os prot&oacute;tipos foram feitos e gravados</h2>
<table class="m">
  <tr><th>Item</th><th>Detalhe</th></tr>
  <tr><td>S&iacute;ntese</td><td><code>tools/audio/anubis_linen_sfx.py</code> (s&iacute;ntese do zero, sem samples): 15 WAVs (<code>{{A,B,C}}_{{aim,cast,loop,tick,end}}.wav</code>), pr&eacute;vias (<code>kit_*</code>, <code>lock_*</code>, <code>ticks_*</code>), refer&ecirc;ncia atual (<code>kit_current</code>, <code>lock_current</code>, <code>aim_current</code>, <code>cast_current</code>), <code>metrics.json</code> e gr&aacute;ficos <code>chart_kits.png</code>, <code>chart_beats.png</code>, <code>chart_loop_seam.png</code>. O loop de 2,000 s &eacute; 100% peri&oacute;dico por constru&ccedil;&atilde;o (ru&iacute;do em FFT, senoides em m&uacute;ltiplos de 0,5 Hz, envelopes c&iacute;clicas).</td></tr>
  <tr><td>Ganhos da mixagem</td><td>aim &minus;4 dB &middot; cast &minus;3 dB &middot; loop &minus;10 dB &middot; tick &minus;7 dB &middot; end &minus;5 dB; tick final (resta 1 s) em pitch 1,16; fade do loop = <code>appear&middot;fade</code> (0,2 s / 0,35 s) da faixa.</td></tr>
  <tr><td>Probe no jogo real</td><td><code>tests/probe_anubis_linen_sfx.gd</code>: <code>game_3d</code> com An&uacute;bis n&iacute;vel 1, tabuleiro latino determin&iacute;stico sem matches; abre o aim, desenha o tra&ccedil;o real de 3 la&ccedil;os pelo est&ecirc;ncil (61 pontos, mesmo do controlador) via <code>_on_aim_input</code> e solta; o cast acontece no release e o jogo d&aacute; nota&ccedil;&atilde;o PERFEITA com o som de avalia&ccedil;&atilde;o real. Com <code>--set=A|B|C</code>, silencia <code>cutin</code>/<code>land</code> s&oacute; em volta do aim/cast e toca os WAVs do kit no barramento SFX (carregados direto do disco); o loop usa <code>AudioStreamWAV.LOOP_FORWARD</code> com volume seguindo o fade visual; os ticks saem quando <code>ceil(wrap_left)</code> cai. <code>--set=ref</code> grava os placeholders atuais.</td></tr>
  <tr><td>Capturas e v&iacute;deos</td><td><code>captures/anubis_linen_sfx/{{ref,A,B,C}}/f%08d.png + f.wav + cues.txt</code> (fora do git; 391 quadros, aim f97, cast f202, ticks f235/f265/f295/f325, end f355). <code>tools/art/make_anubis_linen_review.py</code> corta os 4 v&iacute;deos (f{first_f}..f{last_f}, {comma(fmt(info['A']['dur'], 2))} s; <code>-ss</code> compensa os 23 ms medidos do Movie Maker), gera a folha de contato e esta p&aacute;gina.</td></tr>
  <tr><td>Confer&ecirc;ncia de &aacute;udio</td><td>Correla&ccedil;&atilde;o no &aacute;udio gravado dos MP4s: aim &minus;7 ms, cast +2 ms, ticks &plusmn;13 ms, end +1 ms; pico da mixagem 0,73 sem clipping; o loop eleva o RMS do trecho das amarras de 0,048 (m&uacute;sica) para 0,064&ndash;0,075 nos tr&ecirc;s kits; o v&iacute;deo atual fica em sil&ecirc;ncio durante as amarras (RMS 0,028).</td></tr>
  <tr><td>Integra&ccedil;&atilde;o (feita, kit B)</td><td><b>WAVs:</b> <code>assets/audio/duat/anubis_linen_aim.wav</code> (0,96 s), <code>anubis_linen_cast.wav</code> (0,86 s), <code>anubis_linen_loop.wav</code> (2,00 s), <code>anubis_linen_tick.wav</code> (0,17 s), <code>anubis_linen_end.wav</code> (0,78 s) = c&oacute;pia exata de <code>{{B}}_*.wav</code>. <b>game_3d.gd:</b> <code>_begin_spell_aim("linen_wrap")</code> &rarr; <code>_sfx("anubis_linen_aim", 1.0, -4.0)</code>; ramo <code>linen_wrap</code> de <code>_cast_drawing_spell</code> &rarr; <code>_sfx("anubis_linen_cast", 1.0, -3.0)</code> (a nota&ccedil;&atilde;o do desenho continua no kit de avalia&ccedil;&atilde;o); <code>_build_audio</code> cria <code>linen_loop_player</code> (LOOP_FORWARD na volta inteira, bus SFX); novo <code>_update_linen_audio(real_delta)</code> em <code>_process</code>: cama com envelope <code>appear&middot;fade</code> (0,2 s / 0,35 s) a &minus;10 dB + ganho do canal, <b>tick</b> quando <code>ceil(wrap_left)</code> cai (&minus;7 dB; &uacute;ltimo segundo em pitch 1,16), <b>end</b> ao zerar (&minus;5 dB; s&oacute; expira&ccedil;&atilde;o natural, reset silencioso), loop pausa junto com o jogo (<code>paused</code>/<code>game_over</code>/<code>choosing_upgrade</code>/ankh) via <code>stream_paused</code>; <code>demo_reset</code> para o loop sem som. <b>sound_mix.gd / settings.gd / strings.csv:</b> 5 canais novos no grupo &ldquo;Magias e avalia&ccedil;&otilde;es&rdquo; (<code>anubis_linen_*</code>), padr&otilde;es 1.0 e r&oacute;tulos EN/PT.</td></tr>
  <tr><td>Verifica&ccedil;&atilde;o p&oacute;s-integra&ccedil;&atilde;o</td><td>Grava&ccedil;&atilde;o nova do probe <b>sem</b> inje&ccedil;&atilde;o (<code>--set=ref</code>, jogo real tocando os pr&oacute;prios sons): correla&ccedil;&atilde;o com o kit B em aim (&minus;7 ms, 0,594), cast (+2 ms, 0,406, somado &agrave; nota&ccedil;&atilde;o), ticks (&minus;31 a &minus;43 ms em rela&ccedil;&atilde;o ao polling do probe, ou seja, o jogo dispara no quadro exato da queda do pip; 0,38&ndash;0,54), end (&minus;31 ms, 0,823) e cama do loop presente (0,564; RMS das amarras 0,062 contra 0,049 de m&uacute;sica); pico da mixagem 0,730 sem clipping; <code>cutin</code>/<code>land</code> n&atilde;o aparecem (0,05&ndash;0,24). Teste novo <code>tests/test_linen_audio.gd</code>: 56 ok, 0 falhas (5 WAVs/dura&ccedil;&otilde;es, loop LOOP_FORWARD e player, canais/padr&otilde;es/r&oacute;tulos, aim/cast sem placeholder, loop em &minus;10 dB e fade-out, ticks 1,0 e 1,16, end, reset silencioso). <code>test_sound_mix</code> 44 ok; <code>test_anubis_run</code> 56 ok; <code>test_anubis_spells</code> 109 ok; <code>test_mummy_audio</code> 55 ok; <code>test_meta</code> 65 ok.</td></tr>
  <tr><td>Git</td><td>&Uacute;ltimo commit: <code>2401207</code>. Ainda n&atilde;o commitados: integra&ccedil;&atilde;o do kit C da M&uacute;mia, integra&ccedil;&atilde;o do kit B das Amarras, op&ccedil;&atilde;o B do som de carta e as p&aacute;ginas de audi&ccedil;&atilde;o.</td></tr>
</table>

<div class="note">Escolha registrada em 2026-12-19: <b>kit B &middot; Tranca do Sarc&oacute;fago</b>, implementado nas Amarras de Linho. Ajustes de volume, timbre, dura&ccedil;&atilde;o, fade ou intensidade dos ticks ser&atilde;o feitos conforme a sua avalia&ccedil;&atilde;o.</div>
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
    takes = [("ref", "ingame_atual.mp4"), ("A", "ingame_a_no_de_linho.mp4"), ("B", "ingame_b_tranca.mp4"),
             ("C", "ingame_c_sopro.mp4")]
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
    for m in md["previews"]:
        l, pk = lufs_peak(os.path.join(AUD, m["preview"] + ".wav"))
        m["lufs"] = l
    cast = int(cues_a["cast"]); aim = int(cues_a["aim"]); end = int(cues_a["end"])
    frame_img("A", cast + 34).save(os.path.join(PAGE, "img", "poster_ingame.jpg"), quality=93)
    frame_img("A", aim + 6).save(os.path.join(PAGE, "img", "still_aim.jpg"), quality=93)
    frame_img("A", cast + 4).save(os.path.join(PAGE, "img", "still_cast.jpg"), quality=93)
    frame_img("A", cast + 34).save(os.path.join(PAGE, "img", "still_wrap.jpg"), quality=93)
    out, cols = make_contact(cues_a)
    print("contact", out, [c[0] for c in cols])
    render_page(md, info, cols, cues_a)
    print("page built at", os.path.join(PAGE, "index.html"))


if __name__ == "__main__":
    main()
