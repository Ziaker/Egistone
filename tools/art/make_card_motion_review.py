"""Builds the review page and assets for the card-choice motion study (entrance A-D + destruction).

Input: Movie Maker PNG frames in captures/card_motion/{A,B,C,D}/f%08d.png (from tests/probe_card_motion.gd --auto)
Output: docs/art-previews/card-motion/ (videos, contact sheets, index.html)

Run: python tools/art/make_card_motion_review.py
"""
import base64
import os
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
FRAMES = os.path.join(ROOT, "captures", "card_motion")
OUT = os.path.join(ROOT, "docs", "art-previews", "card-motion")
os.makedirs(OUT, exist_ok=True)

BG = (20, 14, 9)
PANEL = (30, 21, 14)
BORDER = (74, 58, 44)
GOLD = (242, 176, 74)
CREAM = (246, 234, 208)
DIM = (205, 191, 159)
ACCENT = (226, 96, 60)

FONT_TITLE = os.path.join(ROOT, "assets", "fonts", "YoungSerif-Regular.ttf")
FONT_BODY = os.path.join(ROOT, "assets", "fonts", "Jura-Medium.ttf")
FONT_NUM = os.path.join(ROOT, "assets", "fonts", "BigShoulders-Bold.ttf")


def font(path, size):
    return ImageFont.truetype(path, size)


def frames_in(opt):
    d = os.path.join(FRAMES, opt)
    return sorted(f for f in os.listdir(d) if f.startswith("f") and f.endswith(".png"))


def run(cmd):
    subprocess.run(cmd, check=True)


def encode(opt, out_name):
    n = len(frames_in(opt))
    src = os.path.join(FRAMES, opt, "f%08d.png")
    dst = os.path.join(OUT, out_name)
    run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-framerate", "30", "-start_number", "0",
         "-i", src, "-frames:v", str(n), "-c:v", "libx264", "-preset", "slow", "-crf", "17",
         "-pix_fmt", "yuv420p", "-movflags", "+faststart", "-an", dst])
    return n


def encode_slice(folder, out_name, start_frame, count):
    src = os.path.join(FRAMES, folder, "f%08d.png")
    dst = os.path.join(OUT, out_name)
    run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-framerate", "30", "-start_number", str(start_frame),
         "-i", src, "-frames:v", str(count), "-c:v", "libx264", "-preset", "slow", "-crf", "17",
         "-pix_fmt", "yuv420p", "-movflags", "+faststart", "-an", dst])


def wrap_px(draw, text, fnt, max_w):
    lines = []
    cur = ""
    for word in text.split():
        trial = (cur + " " + word).strip()
        if not cur or draw.textlength(trial, font=fnt) <= max_w:
            cur = trial
        else:
            lines.append(cur)
            cur = word
    if cur:
        lines.append(cur)
    return lines


def sheet(opt, title, subtitle, beats, out_name, cols=3, cell_w=360, gap=14):
    """beats: list of (frame, time_label, description). Renders the frames as a labelled contact sheet."""
    rows = (len(beats) + cols - 1) // cols
    img_h = int(round(cell_w * 800.0 / 450.0))
    W = gap + cols * (cell_w + gap)
    probe = ImageDraw.Draw(Image.new("RGB", (8, 8), BG))
    f_title = font(FONT_TITLE, 30)
    f_sub = font(FONT_BODY, 17)
    f_time = font(FONT_TITLE, 19)
    f_desc = font(FONT_BODY, 16)
    sub_lines = wrap_px(probe, subtitle, f_sub, W - 2 * gap - 10)
    header_h = 14 + 38 + len(sub_lines) * 23 + 12
    desc_lines_all = [wrap_px(probe, desc, f_desc, cell_w - 6) for _, _, desc in beats]
    max_lines = max(len(lines) for lines in desc_lines_all)
    label_h = 8 + 23 + 2 + max_lines * 21 + 8
    H = header_h + rows * (img_h + label_h + gap) + gap
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    d.text((gap + 2, 12), title, font=f_title, fill=GOLD)
    y = 56
    for line in sub_lines:
        d.text((gap + 4, y), line, font=f_sub, fill=DIM)
        y += 23
    d.line([(gap, header_h - 8), (W - gap, header_h - 8)], fill=BORDER, width=1)
    for k, (frame, tlabel, desc) in enumerate(beats):
        r, c = divmod(k, cols)
        x = gap + c * (cell_w + gap)
        y = header_h + r * (img_h + label_h + gap)
        src = os.path.join(FRAMES, opt, "f%08d.png" % frame)
        tile = Image.open(src).convert("RGB").resize((cell_w, img_h), Image.LANCZOS)
        im.paste(tile, (x, y))
        d.rectangle([x - 1, y - 1, x + cell_w, y + img_h], outline=BORDER, width=1)
        d.text((x + 2, y + img_h + 8), tlabel, font=f_time, fill=GOLD)
        ty = y + img_h + 34
        for line in desc_lines_all[k]:
            d.text((x + 2, ty), line, font=f_desc, fill=CREAM)
            ty += 21
    path = os.path.join(OUT, out_name)
    im.save(path)
    return path


SHEETS = {
    "A": {
        "title": "A — Desabamento",
        "subtitle": "Três lajes caem do alto (centro, depois esquerda e direita), somem atrás da placa-título e batem na fileira com pó, lascas e solavanco.",
        "beats": [
            (13, "0,37 s", "centro sai de trás da placa-título"),
            (16, "0,47 s", "centro bate; esquerda caindo"),
            (20, "0,60 s", "esquerda bate; direita chegando"),
            (23, "0,70 s", "direita bate; pó e lascas"),
            (31, "0,97 s", "assenta; brilho varre as lajes"),
            (39, "1,23 s", "repouso: fileira reta, como no jogo"),
        ],
    },
    "B": {
        "title": "B — Leque do Deus",
        "subtitle": "As três cartas saem empilhadas de trás da placa-título e são abertas em leque, uma por vez, em arcos com rastro dourado e pó no pouso.",
        "beats": [
            (9, "0,23 s", "baralho desliza para fora da placa-título"),
            (14, "0,40 s", "baralho inclinado pronto"),
            (17, "0,50 s", "direita (topo) é puxada primeiro"),
            (21, "0,63 s", "direita no ar; centro sai do baralho"),
            (26, "0,80 s", "esquerda no ar; centro pousando"),
            (39, "1,23 s", "repouso: três cartas retas"),
        ],
    },
    "C": {
        "title": "C — Revelação Solar",
        "subtitle": "As pedras sobem apagadas e um feixe vertical de sol as acende da esquerda para a direita; o glifo de cada magia acende e pulsa quando a luz passa.",
        "beats": [
            (10, "0,27 s", "silhuetas escuras sobem"),
            (16, "0,47 s", "três lajes apagadas; feixe chega"),
            (19, "0,57 s", "feixe corta Corte Solar"),
            (22, "0,67 s", "luz no centro: Raio Solar"),
            (25, "0,77 s", "feixe em Luz Divina"),
            (39, "1,23 s", "repouso: três cartas acesas"),
        ],
    },
    "D": {
        "title": "D — Choque das Rochas (sua ideia)",
        "subtitle": "As três rochas surgem de baixo, convergem e colidem no centro; são empurradas para fora e terminam mais tortas, com alturas diferentes.",
        "beats": [
            (9, "0,23 s", "as três surgem de baixo, separadas"),
            (15, "0,43 s", "sobem convergindo para o centro"),
            (20, "0,60 s", "colisão: compressão, clarão, anel, lascas"),
            (24, "0,73 s", "empurradas para fora; pó e lascas"),
            (29, "0,90 s", "abrindo com giro além do ponto de repouso"),
            (50, "1,60 s", "repouso torto (-6°, +3,2°, -5,2°)"),
        ],
    },
}

DESTRUCTION_BEATS = [
    (65, "0,00 s", "clique: carta do meio é escolhida"),
    (67, "0,05 s", "rachaduras douradas começam"),
    (70, "0,15 s", "teia completa; escolhida subindo"),
    (71, "0,18 s", "ruptura: a laje vira estilhaços"),
    (73, "0,25 s", "pedaços com texto e glifo voam para fora"),
    (80, "0,48 s", "pedaços giram e caem"),
    (92, "0,88 s", "estilhaços somem nas bordas"),
    (106, "1,35 s", "só a escolhida; camada fecha e o jogo volta"),
]


OPTION_VIDEOS = [
    ("A", "A_desabamento.mp4", "A — Desabamento", "Queda pesada em três impactos",
     "Três lajes pesadas caem do alto, uma de cada vez — centro, esquerda, direita —, passam por trás da placa-título e batem na fileira. Cada impacto comprime a pedra contra a base, chacoalha a placa e o quadro, levanta pó e lascas. O centro cai primeiro e puxa o olhar.",
     "0,18 s centro começa a cair · 0,44 s impacto do centro · 0,56 s impacto da esquerda · 0,68 s impacto da direita · 1,10 s assenta · 1,22 s repouso",
     "1,22 s"),
    ("B", "B_leque_do_deus.mp4", "B — Leque do Deus", "Baralho de pedra aberto em arcos",
     "As três cartas saem empilhadas de trás da placa-título, como um baralho na mão do deus. A de cima (direita) é puxada primeiro; cada uma descreve um arco, gira para fora e pousa com um leve overshoot. Um rastro dourado marca a trajetória e um pequeno pó levanta no pouso.",
     "0,18 s baralho desliza para fora da placa · 0,42 s direita é puxada · 0,53 s centro · 0,64 s esquerda · 0,86 / 0,97 / 1,08 s pousos · 1,24 s repouso",
     "1,24 s"),
    ("C", "C_revelacao_solar.mp4", "C — Revelação Solar", "Luz que acende a pedra da esquerda para a direita",
     "As três pedras sobem escuras, como lajes apagadas, e um feixe vertical de luz dourada as atravessa da esquerda para a direita. Onde o feixe passa, a pedra ganha a cor do lápis-lazúli, o glifo acende na cor da magia e pulsa; o feixe deixa poeira dourada e um brilho varre cada face.",
     "0,14 s começam a subir · 0,36 s feixe entra · ~0,50 s Corte Solar acende · ~0,66 s Raio Solar · ~0,82 s Luz Divina · 0,98 s feixe sai · 1,18 s repouso",
     "1,18 s"),
    ("D", "D_choque_das_rochas.mp4", "D — Choque das Rochas", "Sua ideia: surgem, colidem, separam-se mais tortas",
     "As três rochas surgem de baixo, separadas (esquerda, centro, direita), e sobem convergindo para o centro. Colidem no meio da tela: compressão, clarão, anel de poeira, lascas e faíscas, com solavanco na placa-título. São então empurradas para fora uma da outra, giram além do ponto de repouso e voltam: terminam mais tortas (esq. −6°, centro +3,2°, dir. −5,2°, com alturas diferentes) e continuam tortas para a escolha.",
     "0,16 s surgem de baixo · 0,60 s colisão no centro · 0,70 s empurradas para fora · 1,18 s chegada com overshoot · 1,55 s repouso torto",
     "1,55 s"),
]


def build_page():
    cards = []
    for opt, video, title, tagline, desc, beats, dur in OPTION_VIDEOS:
        chosen = opt == "C"
        badge = '<span class="badge">escolhida · ligada no jogo</span>' if chosen else ""
        cards.append(f"""
    <article class="opt{' chosen' if chosen else ''}">
      <div class="opt-head">
        <div>
          <h3>{title}</h3>
          <p class="tag">{tagline}</p>
        </div>
        <div class="opt-meta">
          {badge}
          <span class="dur">entrada {dur}</span>
        </div>
      </div>
      <video src="{video}" controls autoplay loop muted playsinline preload="auto"></video>
      <p class="desc">{desc}</p>
      <p class="beats"><b>Marcos:</b> {beats}</p>
      <figure>
        <img src="contato_{opt}.png" alt="Contact sheet da opção {opt}" loading="lazy">
        <figcaption>Quadros da captura real no Godot (Movie Maker, 30 fps), com o tempo de cada momento.</figcaption>
      </figure>
    </article>""")
    options_html = "\n".join(cards)

    def font_data(rel):
        with open(os.path.join(ROOT, rel), "rb") as fh:
            return base64.b64encode(fh.read()).decode("ascii")

    font_css = (
        '@font-face { font-family: "Young"; src: url(data:font/ttf;base64,' + font_data("assets/fonts/YoungSerif-Regular.ttf") + ') format("truetype"); }\n'
        '@font-face { font-family: "Jura"; src: url(data:font/ttf;base64,' + font_data("assets/fonts/Jura-Medium.ttf") + ') format("truetype"); }\n'
        '@font-face { font-family: "Shoulders"; src: url(data:font/ttf;base64,' + font_data("assets/fonts/BigShoulders-Bold.ttf") + ') format("truetype"); }\n'
    )
    css = font_css + """
:root { --ink:#120c09; --panel:#1c140d; --line:#4a3a2c; --gold:#f2b04a; --ember:#e2603c; --cream:#f6ead0; --dim:#cdbf9f; --lapis:#24407a; }
* { box-sizing: border-box; }
html, body { margin:0; background:var(--ink); color:var(--cream); font-family:"Jura", system-ui, sans-serif; line-height:1.55; }
.wrap { max-width:1280px; margin:0 auto; padding:28px 22px 70px; }
header.top { border-bottom:1px solid var(--line); padding-bottom:18px; margin-bottom:24px; }
.kicker { font:400 14px "Jura"; letter-spacing:.18em; text-transform:uppercase; color:var(--gold); margin:0 0 6px; }
h1 { font:400 clamp(26px, 4vw, 40px)/1.15 "Young"; color:var(--cream); margin:0 0 10px; }
h1 em { color:var(--gold); font-style:normal; }
.pill { display:inline-block; font:600 13px "Jura"; letter-spacing:.08em; text-transform:uppercase; color:var(--ink); background:var(--gold); padding:4px 10px; border-radius:999px; margin-bottom:12px; }
.lead { max-width:920px; color:var(--dim); font-size:17px; }
.lead b { color:var(--cream); }
h2 { font:400 clamp(21px, 2.6vw, 28px) "Young"; color:var(--gold); margin:40px 0 6px; }
.sub { color:var(--dim); margin:0 0 18px; max-width:960px; }
.opts { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(420px, 100%), 1fr)); gap:22px; align-items:start; }
.ingame { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(300px, 100%), 1fr)); gap:22px; align-items:start; background:var(--panel); border:1px solid var(--gold); border-radius:8px; padding:16px; }
.ingame figure { margin:0; }
.ingame video { max-width:340px; margin:0 auto 10px; }
.ingame figcaption { font-size:14px; color:var(--dim); }
.ingame figcaption b { color:var(--cream); }
.opt { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:16px; }
.opt.chosen { border-color:var(--gold); box-shadow:0 0 0 1px rgba(242,176,74,.3), 0 14px 36px rgba(0,0,0,.35); }
.opt-head { display:flex; justify-content:space-between; align-items:flex-start; gap:12px; }
.opt-meta { flex:0 0 auto; display:flex; flex-direction:column; align-items:flex-end; gap:6px; }
.badge { font:600 11px "Jura"; letter-spacing:.07em; text-transform:uppercase; color:var(--ink); background:var(--gold); border-radius:999px; padding:3px 9px; white-space:nowrap; }
.opt h3 { font:400 24px/1.2 "Young"; color:var(--cream); margin:0 0 2px; }
.tag { color:var(--gold); margin:0; font-size:15px; }
.dur { flex:0 0 auto; font:600 14px "Jura"; color:var(--cream); border:1px solid var(--line); border-radius:4px; padding:3px 8px; white-space:nowrap; }
video { display:block; width:100%; max-width:450px; margin:12px auto 10px; background:#000; border:1px solid var(--line); border-radius:4px; aspect-ratio:450/800; }
.desc { margin:8px 0 6px; font-size:16px; }
.beats { margin:0 0 12px; color:var(--dim); font-size:14.5px; }
.beats b { color:var(--cream); }
figure { margin:12px 0 0; }
figure img { display:block; width:100%; height:auto; border:1px solid var(--line); border-radius:4px; background:#120c09; }
figcaption { color:var(--dim); font-size:13px; margin-top:6px; }
.destr { display:grid; grid-template-columns:minmax(260px, 380px) 1fr; gap:24px; align-items:start; background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:16px; }
.destr video { margin:0 auto; width:100%; max-width:380px; }
.destr h3 { font:400 22px "Young"; color:var(--cream); margin:0 0 8px; }
.destr ol { margin:0 0 14px; padding-left:22px; }
.destr li { margin-bottom:9px; font-size:15.5px; }
.destr li b { color:var(--gold); }
.note { background:#20160e; border-left:3px solid var(--gold); padding:10px 14px; color:var(--dim); font-size:15px; margin:14px 0 0; }
.destr figure { margin-top:16px; }
code, pre { font-family:ui-monospace, Consolas, monospace; font-size:14px; }
code { background:#24190f; color:var(--cream); padding:1px 5px; border-radius:3px; }
pre { background:#0d0906; border:1px solid var(--line); border-radius:6px; padding:12px 14px; overflow:auto; color:var(--cream); }
ul.files { columns:2; color:var(--dim); font-size:14.5px; }
ul.files code { font-size:13px; }
footer { margin-top:34px; padding-top:14px; border-top:1px solid var(--line); color:var(--dim); font-size:14px; }
@media (max-width: 860px) { .destr { grid-template-columns:1fr; } ul.files { columns:1; } }
"""

    html = f"""<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone — motion design: entrada das cartas de escolha (4 opções) + destruição</title>
<style>{css}</style>
</head>
<body>
<div class="wrap">
  <header class="top">
    <p class="kicker">Egistone · motion design · protótipo</p>
    <h1>Entrada das cartas de escolha: <em>3 opções + a sua ideia</em> — e a destruição das não escolhidas</h1>
    <span class="pill">Opção C escolhida e ligada no jogo · 2026-12-16</span>
    <p class="lead">Protótipo no Godot com as <b>cartas reais</b> do modal de evolução de magia (lápis-lazúli, glifos, fontes e textos do jogo, sobre uma captura real do tabuleiro). Cada vídeo mostra a <b>entrada</b>, uma pausa de 0,9 s e o <b>clique automático na carta do meio (Raio Solar)</b> para mostrar a <b>destruição das outras duas</b>; no fim a camada fecha e o jogo reaparece. Vídeos gravados no Movie Maker do Godot a 30 fps, sem som.</p>
    <p class="lead"><b>Decisão do criador (2026-12-16): Opção C — Revelação Solar.</b> Ela está ligada nos dois modais de escolha (evolução de magia e relíquias, incluindo a relíquia amaldiçoada) em <code>scripts/ui/card_choice_fx.gd</code>, junto com a destruição <b>Ruptura</b> mostrada nesta página. A, B e D não foram usadas.</p>
  </header>

  <h2>No jogo (ligado em 2026-12-16)</h2>
  <p class="sub">Gravações reais do Egistone depois de ligar a Opção C e a destruição: o modal de evolução de magia (3 cartas) e o modal de relíquia da Fase III (3 tabletas + a relíquia amaldiçoada de cornalina na base). Nos dois, a entrada e a destruição são as mesmas desta página; a gravação inclui o clique numa carta e o jogo voltando ao tabuleiro.</p>
  <section class="ingame">
    <figure>
      <video src="jogo_magias.mp4" controls autoplay loop muted playsinline preload="auto"></video>
      <figcaption><b>No jogo — evolução de magia:</b> o título desce, as três lajes de lápis-lazúli sobem escuras e o feixe de sol as acende da esquerda para a direita, com os glifos pulsando. Clique na carta do meio (Raio Solar): as outras duas rachadam e viram estilhaços com o texto delas; o jogo volta.</figcaption>
    </figure>
    <figure>
      <video src="jogo_reliquias.mp4" controls autoplay loop muted playsinline preload="auto"></video>
      <figcaption><b>No jogo — relíquias da Fase III:</b> três tabletas e a relíquia amaldiçoada de cornalina na base, todas acendendo com o mesmo feixe (o feixe atravessa também a tableta de baixo). Clique na primeira tableta: as outras três rachadam e quebram em estilhaços de areia e cornalina; o jogo volta.</figcaption>
    </figure>
  </section>

  <h2>1. As 4 opções de entrada</h2>
  <p class="sub">A, B e C são propostas; D é a sua ideia (as três rochas surgindo, colidindo e se separando mais tortas). As quatro terminam na mesma fileira de cartas legíveis — em D elas ficam de propósito um pouco tortas e desniveladas. <b>Escolhida e ligada no jogo: C.</b></p>
  <section class="opts">{options_html}
  </section>

  <h2>2. Destruição das cartas não escolhidas</h2>
  <p class="sub">A mesma animação depois de qualquer uma das 4 entradas (o vídeo abaixo é a opção A recortada do clique até o jogo voltar, em loop). O que muda em D é só o ponto de partida: as rejeitadas já estão tortas e os estilhaços herdam essa inclinação.</p>
  <section class="destr">
    <div>
      <video src="destruicao.mp4" controls autoplay loop muted playsinline preload="auto"></video>
      <p class="note">No jogo ligado a camada fecha em 1,20 s + 0,22 s de fade, como no protótipo (o flip antigo fechava em 1,10 s). A escolhida sobe ao centro a 1,40× nas magias e a 1,15× nas relíquias; a relíquia amaldiçoada sobe da base para o centro com o mesmo halo. A destruição do protótipo foi ligada junto com a Opção C.</p>
    </div>
    <div>
      <h3>Ruptura em 4 tempos</h3>
      <ol>
        <li><b>0,00 s — clique e escolha.</b> A carta escolhida afunda 4,5% por 0,06 s e sobe ao centro em 0,58 s até 1,40×, com overshoot; anel dourado de pulso, halo quente atrás e o brilho da pedra varrendo a face a partir de 0,20 s.</li>
        <li><b>0,02–0,17 s — rachaduras.</b> As duas rejeitadas são empurradas 5 px para longe da escolhida, tremem (±0,9°) e crescem 3,5%. Rachaduras douradas (núcleo quente + halo laranja) se espalham do lado voltado para a carta escolhida, exatamente sobre as bordas de uma malha Voronoi de ~14 pedaços (grade 3×4 com jitter + 2 pontos extras ao redor do impacto).</li>
        <li><b>0,17 s — ruptura.</b> Cada rejeitada some e ~14 estilhaços com a <b>textura real da carta</b> (glifo, nome, NV. e descrição continuam nos pedaços) voam para longe da escolhida, giram e caem com gravidade (2050 px/s²). Cada pedaço tem uma face escura de espessura atrás. Por carta: 8 nuvens de pó (5 de lápis-lazúli + 3 de areia) + 1 baforada na base, 9 lascas de pedra (com lascas douradas) e 11 faíscas douradas. Tudo some até ~0,95 s.</li>
        <li><b>0,20–1,42 s — fechamento.</b> A escolhida fica no centro com a face 1,40×, brilho e halo; aos 1,20 s a camada some em 0,22 s e o jogo reaparece.</li>
      </ol>
      <figure>
        <img src="contato_destruicao.png" alt="Contact sheet da destruição" loading="lazy">
        <figcaption>O clique, as rachaduras, a ruptura, os estilhaços com pedaços da carta e o fechamento — quadros reais da captura (Movie Maker, 30 fps).</figcaption>
      </figure>
    </div>
  </section>

  <h2>3. Testar ao vivo no Godot</h2>
  <p class="sub">Dá para abrir o protótipo e clicar nas cartas com o mouse: <code>1–4</code> troca a opção, <code>R</code> ou <code>Espaço</code> repete, clique numa carta para escolher, <code>Esc</code> sai. As teclas e o clique foram testados numa execução real (troca ao vivo, clique na carta do meio, fechamento e reinício).</p>
<pre>godot --path . -s res://tests/probe_card_motion.gd -- --option A

# gravar um vídeo (Movie Maker, 30 fps):
godot --path . --write-movie captures/card_motion/A/f.png --fixed-fps 30 -s res://tests/probe_card_motion.gd -- --option A --auto</pre>
  <p class="sub">Arquivos do protótipo: <code>tests/card_motion_stage.gd</code> (as 4 entradas + a destruição) e <code>tests/probe_card_motion.gd</code> (execução). O script desta página é <code>tools/art/make_card_motion_review.py</code>. No jogo, a Opção C e a destruição rodam em <code>scripts/ui/card_choice_fx.gd</code>, chamado por <code>scripts/game_3d.gd</code> nos modais de magia e de relíquia; com <b>Reduzir movimento</b> ativo, os modais trocam a animação por um fade curto.</p>

  <h2>4. Pendências e decisões em aberto</h2>
  <ul class="files">
    <li><b>Som:</b> não entrou no protótipo nem foi alterado agora. As três batidas do <code>Cards-A</code> continuam com o timing antigo (0,5 / 0,68 / 0,86 s) e não foram re-temporizadas para o feixe.</li>
    <li><b>Opção C e destruição:</b> ligadas no jogo em 2026-12-16; ajustes de tempo, intensidade ou forma podem ser pedidos.</li>
    <li><b>A, B e D:</b> não foram usadas no jogo; ficam nesta página para comparação.</li>
  </ul>

  <footer>Pasta <code>docs/art-previews/card-motion/</code>: <code>jogo_magias.mp4</code>, <code>jogo_reliquias.mp4</code>, <code>A_desabamento.mp4</code>, <code>B_leque_do_deus.mp4</code>, <code>C_revelacao_solar.mp4</code>, <code>D_choque_das_rochas.mp4</code>, <code>destruicao.mp4</code>, <code>contato_A/B/C/D.png</code>, <code>contato_destruicao.png</code> e <code>index.html</code>. Opção C escolhida pelo criador em 2026-12-16 e ligada no jogo.</footer>
</div>
</body>
</html>
"""
    with open(os.path.join(OUT, "index.html"), "w", encoding="utf-8") as f:
        f.write(html)


def main():
    counts = {}
    for opt, name, *_ in OPTION_VIDEOS:
        counts[opt] = encode(opt, name)
    # destruction-only clip: A from the click frame (65) to the end (121 frames → 56 frames)
    encode_slice("A", "destruicao.mp4", 65, 56)
    # real in-game recordings from probe3d (review_upgrade / review_relic), trimmed to the modal + pick + return
    game_clips = [("game_upgrade", "jogo_magias.mp4", 88, 161), ("game_relic", "jogo_reliquias.mp4", 88, 130)]
    for folder, name, start, count in game_clips:
        if os.path.isdir(os.path.join(FRAMES, folder)):
            encode_slice(folder, name, start, count)
        else:
            print("skip (no frames):", folder, "->", name)
    for opt, meta in SHEETS.items():
        sheet(opt, meta["title"], meta["subtitle"], meta["beats"], "contato_%s.png" % opt)
    sheet("A", "Destruição após a escolha", "A mesma nas 4 opções: clique, rachaduras, ruptura em estilhaços com a textura da carta e fechamento.",
          DESTRUCTION_BEATS, "contato_destruicao.png", cols=4, cell_w=300, gap=12)
    build_page()
    print("videos:", counts, "destruction clip: 56 frames")
    for f in sorted(os.listdir(OUT)):
        p = os.path.join(OUT, f)
        print("  %-30s %8d bytes" % (f, os.path.getsize(p)))


if __name__ == "__main__":
    main()
