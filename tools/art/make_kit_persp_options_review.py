# -*- coding: utf-8 -*-
"""Review page: the stone-perspective proposal as 3 options (A / B / C) on the real game.

Raw inputs (gitignored): captures/kit_persp/options/stills/{A,B,C}_{repouso,pick,troca}.png (720x1280) and
captures/kit_persp/options/video/opcao_{A,B,C}.mp4 (Movie Maker 450x800 @ 60 fps, converted from the AVI).
They were recorded with temporary probes + temporary copies of scripts/game_3d.gd (only perspective parameters
patched), removed after the capture; no production file was changed.
Outputs: docs/art-previews/perspectiva-pedras-3-opcoes-2026-12-19/{index.html, metricas.json, img/*, videos/*}.
"""
import json
import os
import shutil
import sys

from PIL import Image, ImageDraw, ImageFont

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
RAW = os.path.join(ROOT, "captures", "kit_persp", "options")
OUT = os.path.join(ROOT, "docs", "art-previews", "perspectiva-pedras-3-opcoes-2026-12-19")
IMG = os.path.join(OUT, "img")
VID = os.path.join(OUT, "videos")
os.makedirs(IMG, exist_ok=True)
os.makedirs(VID, exist_ok=True)

OPTS = ["A", "B", "C"]
LABELS = {"A": "A · Fiel ao kit", "B": "B · Lente e movimento do kit", "C": "C · Atual (manter)"}
STATES = ["repouso", "pick", "troca"]


def _font(size=20):
    for p in (r"C:\Windows\Fonts\arialbd.ttf", r"C:\Windows\Fonts\segoeuib.ttf"):
        try:
            return ImageFont.truetype(p, size)
        except Exception:
            pass
    return ImageFont.load_default()


def load_raw(opt, state):
    return Image.open(os.path.join(RAW, "stills", "%s_%s.png" % (opt, state))).convert("RGB")


# full 720x1280 stills copied for the page
for o in OPTS:
    for s in STATES:
        load_raw(o, s).save(os.path.join(IMG, "%s_%s.png" % (o, s)))
        print("img %s_%s.png" % (o, s), (720, 1280))


def strip(state, box, scale, out_name):
    ims = []
    for o in OPTS:
        im = load_raw(o, state).crop(box)
        im = im.resize((int(im.width * scale), int(im.height * scale)), Image.LANCZOS)
        d = ImageDraw.Draw(im)
        f = _font(22)
        tw = int(d.textlength(LABELS[o], font=f))
        d.rectangle((0, 0, tw + 20, 34), fill=(18, 12, 9))
        d.text((9, 5), LABELS[o], fill=(246, 234, 208), font=f)
        ims.append(im)
    w, h = ims[0].size
    gap = 8
    sh = Image.new("RGB", (w * 3 + gap * 2, h), (15, 11, 8))
    for i, im in enumerate(ims):
        sh.paste(im, (i * (w + gap), 0))
    p = os.path.join(IMG, out_name)
    sh.save(p)
    print("img", out_name, sh.size)


strip("repouso", (105, 345, 420, 690), 1.30, "faixa_repouso_topo.png")
strip("repouso", (105, 865, 420, 1210), 1.30, "faixa_repouso_fundo.png")
strip("pick", (95, 895, 400, 1230), 1.35, "faixa_pick.png")
strip("troca", (95, 895, 400, 1230), 1.35, "faixa_troca.png")

# videos
for o in OPTS:
    src = os.path.join(RAW, "video", "opcao_%s.mp4" % o)
    if os.path.exists(src):
        shutil.copyfile(src, os.path.join(VID, "opcao_%s.mp4" % o))
        print("video opcao_%s.mp4" % o, os.path.getsize(src))

# ---------------------------------------------------------------- metrics
metrics = {
    "referencia_kit": {
        "D": "1020 = 2,361 x largura visivel", "campo": "h 23,92 / v 41,26 graus",
        "horizonte": "y=180 de 768 (23,44%), 1,19 celula acima do poço",
        "angulos": "5,0 -> 26,7 graus (centros)", "plano_1_1": "z=0 = face da frente",
        "repouso": "z=0; giro no plano +-0,011 rad",
        "pick": "z +23 (2,25% D; +2,31%), yaw 0,12, pitch 0,08",
        "troca": "frente z +42 (4,12% D; +4,29%), tras z -40 (-3,92% D; -3,77%), yaw +-0,24",
        "limpeza": "z +30 (2,94% D), rot X 1,6 rad, escala->0",
    },
    "opcoes": {
        "A": {
            "nome": "Fiel ao kit",
            "CAM_D": 21.25, "EYE_Y": 1.1875, "Z_PIECE": 0.1912,
            "horizonte_linha": 115, "horizonte_pct": 8.984,
            "campo": "h 23,92 / v 41,26 graus", "D_sobre_largura": 2.3611,
            "plano_1_1": "z=0,4 = face da frente (corpo para tras)",
            "angulos_centros": "4,54 -> 30,84 graus",
            "repouso": "sem balanco X/Y; giro no plano sin((r*6+c)*17)*0,011 rad; face no plano 1:1",
            "pick": "z +0,478 (2,25% D; +2,31%), yaw 0,12, pitch 0,08; sem escala",
            "troca": "frente (arrastada) z +0,875 (4,12% D; +4,29%) yaw +0,24; tras z -0,833 (-3,92% D; -3,77%) yaw -0,24",
            "limpeza": "atual (fragmentos) - igual nas 3",
        },
        "B": {
            "nome": "Lente e movimento do kit, repouso vivo",
            "CAM_D": 21.25, "EYE_Y": -1.6, "Z_PIECE": 0.3,
            "horizonte_linha": 338, "horizonte_pct": 26.406,
            "campo": "h 23,92 / v 41,26 graus", "D_sobre_largura": 2.3611,
            "plano_1_1": "z=0,4 (pedra centrada em z=0,3; frente em z=0,509, como hoje)",
            "angulos_centros": "-2,96 -> 24,98 graus",
            "repouso": "balanco continuo atual rot X +-0,035 rad (+-2,0 graus) e rot Y +-0,045 rad (+-2,6 graus)",
            "pick": "z +0,478 (2,25% D; +2,31%), yaw 0,12, pitch 0,08; sem escala",
            "troca": "frente (arrastada) z +0,875 yaw +0,24; tras z -0,833 yaw -0,24",
            "limpeza": "atual (fragmentos) - igual nas 3",
        },
        "C": {
            "nome": "Atual (manter)",
            "CAM_D": 30.0, "EYE_Y": -1.6, "Z_PIECE": 0.3,
            "horizonte_linha": 338, "horizonte_pct": 26.406,
            "campo": "h 17,06 / v 29,86 graus", "D_sobre_largura": 3.3333,
            "plano_1_1": "z=0,4 (pedra centrada em z=0,3; frente em z=0,509)",
            "angulos_centros": "2,1 acima (vista por baixo) -> 18,3 abaixo",
            "repouso": "balanco continuo atual +-2,0 / +-2,6 graus",
            "pick": "hover: z +0,38 + escala x1,10 + yaw = lean*0,5 rad (0,1875 no still) + rot Z -0,045 rad",
            "troca": "as duas vao a frente z +0,55 e yaw +-0,55 rad; rot Z +-0,12",
            "limpeza": "escala 1,24 + fragmentos (atual)",
        },
    },
    "captura": {
        "stills": "720x1280, janela sem borda, --fresh, semente 11, demo_reset(11, 9), rise_pause travado; par (fileira 11, colunas 0-1): sol + escaravelho; troca congelada em k=0,5 (timer=SWAP_TIME/2)",
        "video": "Movie Maker 450x800 @ 60 fps, 422 quadros = 7,03 s (entrada natural 83 quadros -> repouso -> pick no sol (fileira 11, coluna 0) -> troca -> repouso -> troca inversa -> repouso); arrasto pelas funcoes board.press()/board.drag() (as mesmas do _gui_input)",
        "duracao_troca": "0,08 s (Board.SWAP_TIME) nas 3 - nao alterada; o HTML do kit usa 260 ms",
    },
}
with open(os.path.join(OUT, "metricas.json"), "w", encoding="utf-8") as f:
    json.dump(metrics, f, ensure_ascii=False, indent=2)

CSS = """
:root { --ink:#120c09; --panel:#1c140d; --line:#4a3a2c; --gold:#f2b04a; --cream:#f6ead0; --dim:#cdbf9f; --green:#74be70; }
* { box-sizing:border-box; }
html,body { margin:0; background:var(--ink); color:var(--cream); font-family:system-ui, "Segoe UI", sans-serif; line-height:1.55; }
.wrap { max-width:1180px; margin:0 auto; padding:28px 22px 70px; }
header.top { border-bottom:1px solid var(--line); padding-bottom:18px; margin-bottom:22px; }
.kicker { font-size:13px; letter-spacing:.16em; text-transform:uppercase; color:var(--gold); margin:0 0 6px; }
h1 { font:600 clamp(26px, 3.6vw, 40px)/1.15 Georgia, serif; color:var(--cream); margin:0 0 10px; }
h1 em { color:var(--gold); font-style:normal; }
.pill { display:inline-block; font-size:12.5px; font-weight:600; letter-spacing:.08em; text-transform:uppercase; color:var(--ink); background:var(--gold); padding:4px 10px; border-radius:999px; margin:.2em 0 .6em; }
.lead { max-width:1060px; color:var(--dim); font-size:16px; }
.lead b { color:var(--cream); }
h2 { font:600 clamp(21px, 2.4vw, 28px)/1.2 Georgia, serif; color:var(--gold); margin:38px 0 6px; }
h3 { font:600 19px/1.25 Georgia, serif; color:var(--cream); margin:22px 0 6px; }
.sub { color:var(--dim); margin:0 0 14px; max-width:1060px; }
.grid3 { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(280px,100%), 1fr)); gap:14px; align-items:start; }
.grid3 > * { min-width:0; }
.card { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:15px; }
.card h3 { margin-top:0; font-size:20px; }
.card .tag { color:var(--gold); margin:0 0 8px; font-size:13.5px; font-weight:600; letter-spacing:.04em; text-transform:uppercase; }
.card ul { margin:6px 0 0; padding-left:18px; }
.card li { margin-bottom:5px; font-size:14.5px; color:var(--dim); }
.card li b { color:var(--cream); }
figure { margin:0; }
.wrapimg { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:10px; }
.wrapimg img { display:block; width:100%; height:auto; border-radius:4px; }
.wrapimg figcaption { color:var(--dim); font-size:13.5px; margin-top:8px; }
.wrapimg figcaption b { color:var(--cream); }
.phone img { border:1px solid var(--line); }
.hline { position:relative; }
.hline .ln { position:absolute; left:0; right:0; border-top:2px dashed #fff; box-shadow:0 0 0 1px #0008; pointer-events:none; }
.hline .htag { position:absolute; left:50%; transform:translate(-50%,-100%); background:#120c09e6; color:#fff; font-size:10.5px; padding:1px 5px; border-radius:3px; white-space:nowrap; pointer-events:none; }
.videoBox video { display:block; width:100%; aspect-ratio:450/800; background:#000; border:1px solid var(--line); border-radius:4px; }
.videoBox .cap { color:var(--dim); font-size:14px; margin-top:8px; }
.videoBox .cap b { color:var(--cream); }
table { width:100%; border-collapse:collapse; font-size:14px; margin:10px 0 8px; }
th,td { text-align:left; padding:7px 9px; border-bottom:1px solid var(--line); vertical-align:top; }
th { color:var(--gold); font-weight:600; }
td { color:var(--cream); }
td.dim { color:var(--dim); }
table td, table th { overflow-wrap:anywhere; }
td.hl { background:#241a10; }
code { background:#24190f; color:var(--cream); padding:1px 5px; border-radius:3px; font-family:ui-monospace, Consolas, monospace; font-size:13px; }
.note { background:#20160e; border-left:3px solid var(--gold); padding:10px 14px; color:var(--dim); font-size:14.5px; margin:14px 0; }
.note b { color:var(--cream); }
ul, ol { color:var(--dim); font-size:15px; }
ul b, li b { color:var(--cream); }
a { color:var(--gold); }
.decision { background:#20160e; border:1px solid var(--gold); border-radius:8px; padding:16px 18px; margin:16px 0; }
.decision h3 { margin-top:0; color:var(--gold); }
.decision ol { margin:6px 0 0; }
footer { margin-top:34px; padding-top:14px; border-top:1px solid var(--line); color:var(--dim); font-size:14px; }
"""


def full_fig(opt, state, extra=""):
    cls = "wrapimg phone" + (" hline" if extra else "")
    inner = '<img src="img/%s_%s.png" alt="%s %s" width="720" height="1280">' % (opt, state, opt, state)
    if extra:
        inner += extra
    return '<figure class="%s">%s</figure>' % (cls, inner)


H_A = '<div class="ln" style="top:8.984%"></div><div class="htag" style="top:8.984%">horizonte 115</div>'
H_BC = '<div class="ln" style="top:26.406%"></div><div class="htag" style="top:26.406%">horizonte 338</div>'

HTML = r"""<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Perspectiva das pedras: 3 opções para decidir</title>
<style>__CSS__</style>
</head>
<body>
<div class="wrap">
<header class="top">
  <p class="kicker">Egistone · perspectiva dos modelos das pedras · 3 opções · 2026-12-19</p>
  <h1>Perspectiva das pedras: <em>3 opções</em> no jogo real para você escolher</h1>
  <span class="pill">Proposta em 3 opções · nada alterado no jogo · aguardo a sua escolha</span>
  <p class="lead">Pedido: apresentar a proposta de perspectiva (baseada no visual do kit de implementação, <b>só a perspectiva e não o visual dos blocos</b>)
  como <b>3 opções</b> para decisão. A referência é a dissecação de <code>Egistone-Nilo-3D.html</code> / <code>Codigo/partida3d.js</code>
  (<a href="../kit-perspectiva-2026-12-19/index.html">página da dissecação</a>): frente plana no plano 1:1 da grade, lente frontal com deslocamento
  (<code>setViewOffset</code>) e profundidade só no movimento. Cada opção abaixo foi aplicada numa <b>cópia temporária</b> de
  <code>scripts/game_3d.gd</code> (só os parâmetros de perspectiva; arte dos blocos, regras, HUD e efeitos intactos) e capturada no jogo real:
  stills 720 × 1280 e vídeo Movie Maker 450 × 800 a 60 fps.</p>
</header>

<h2>1. As três opções</h2>
<div class="grid3">
  <article class="card">
    <p class="tag">Opção A</p>
    <h3>Fiel ao kit</h3>
    <p class="sub" style="margin-bottom:0">A perspectiva do kit inteira, calibrada no tabuleiro de 720 × 1280.</p>
    <ul>
      <li><b>Câmera:</b> D = 21,25 u (2,36 × a largura visível) · campo h 23,92° · v 41,26° · <b>horizonte na linha 115</b> (1,19 célula acima do topo do tabuleiro): todas as fileiras vistas de cima, 4,5° no topo → 30,8° no pé.</li>
      <li><b>Repouso:</b> <b>sem balanço</b> em X/Y; faces exatamente no plano 1:1 (face em z = 0,4, corpo para trás); só o giro discreto no plano ±0,6°.</li>
      <li><b>Movimento:</b> pick real +2,25% D (z +0,478; yaw 0,12 rad; pitch 0,08 rad; <b>sem escala</b>) · troca com a pedra arrastada à frente (+4,12% D, z +0,875, yaw +0,24 rad) e a outra atrás (−3,92% D, z −0,833, yaw −0,24 rad) · limpeza = a atual (fragmentos).</li>
    </ul>
  </article>
  <article class="card">
    <p class="tag">Opção B</p>
    <h3>Lente e movimento do kit, repouso vivo</h3>
    <p class="sub" style="margin-bottom:0">O ganho de profundidade do kit sem mexer na câmera nem no repouso atuais.</p>
    <ul>
      <li><b>Câmera:</b> D = 21,25 u · campo h 23,92° · v 41,26° (iguais à A) · <b>horizonte 338</b> (altura atual da câmera: topo visto 2,1° por baixo, pé 18,3° por cima) · plano 1:1 em z = 0,4 (pedra centrada em z = 0,3, frente em z = 0,509, como hoje).</li>
      <li><b>Repouso:</b> balanço contínuo atual mantido em todas as pedras: rot X ±2,0°, rot Y ±2,6°.</li>
      <li><b>Movimento:</b> <b>igual à A</b> — pick +0,478 u (yaw 0,12 / pitch 0,08, sem escala); troca +0,875 / −0,833 u com yaw ±0,24 rad.</li>
    </ul>
  </article>
  <article class="card">
    <p class="tag">Opção C</p>
    <h3>Atual (manter)</h3>
    <p class="sub" style="margin-bottom:0">O jogo como está hoje, sem mudança de perspectiva.</p>
    <ul>
      <li><b>Câmera:</b> D = 30 u (3,33 × a largura) · campo h 17,06° · v 29,86° · horizonte 338 · plano 1:1 em z = 0,4 (frente em z = 0,509).</li>
      <li><b>Repouso:</b> balanço contínuo atual (rot X ±2,0°, rot Y ±2,6°).</li>
      <li><b>Movimento:</b> hover z +0,38 + <b>escala ×1,10</b> + inclinação até 0,5 rad · troca com <b>as duas à frente</b> (z +0,55) e yaw ±0,55 rad · limpeza atual (escala 1,24 + fragmentos).</li>
    </ul>
  </article>
</div>

<h2>2. Tabela comparativa</h2>
<table>
  <tr><th>Parâmetro</th><th>Kit (referência)</th><th>A · Fiel ao kit</th><th>B · Lente e movimento do kit</th><th>C · Atual (manter)</th></tr>
  <tr><td>Distância D</td><td class="dim">1020 = 2,361 × largura</td><td class="hl">21,25 u (1700 px) = 2,361 ×</td><td class="hl">21,25 u (1700 px) = 2,361 ×</td><td>30 u (2400 px) = 3,333 ×</td></tr>
  <tr><td>Campo (9:16)</td><td class="dim">h 23,92° · v 41,26°</td><td class="hl">h 23,92° · v 41,26°</td><td class="hl">h 23,92° · v 41,26°</td><td>h 17,06° · v 29,86°</td></tr>
  <tr><td>Horizonte</td><td class="dim">y = 180 (23,44%), 1,19 célula acima do poço</td><td class="hl">linha 115 (8,98%) = 1,19 célula acima do topo (y = 210)</td><td class="hl">linha 338 (26,41%), altura atual</td><td>linha 338 (26,41%)</td></tr>
  <tr><td>Ângulo na 1ª / última fileira (centros)</td><td class="dim">5,0° → 26,7° (de cima)</td><td class="hl">4,54° → 30,84° (de cima)</td><td class="hl">−2,96° (de baixo) → 24,98° (de cima)</td><td>−2,1° (de baixo) → 18,3° (de cima)</td></tr>
  <tr><td>Plano 1:1 / pedra em repouso</td><td class="dim">z = 0 = face da frente; corpo para trás (−39)</td><td class="hl">z = 0,4 = face da frente; centro z = 0,1912; corpo para trás</td><td class="hl">z = 0,4; centro z = 0,3; frente z = 0,509 (como hoje)</td><td>z = 0,4; centro z = 0,3; frente z = 0,509</td></tr>
  <tr><td>Repouso</td><td class="dim">z = 0; giro no plano ±0,011 rad; sem balanço</td><td class="hl">sem balanço; giro no plano sin((r·6+c)·17)·0,011 rad</td><td class="hl">balanço atual: rot X ±2,0° (0,035 rad), rot Y ±2,6° (0,045 rad)</td><td>balanço atual: rot X ±2,0°, rot Y ±2,6°</td></tr>
  <tr><td>Pick / hover</td><td class="dim">z +23 (2,25% D → +2,31%), yaw 0,12, pitch 0,08</td><td class="hl">z +0,478 (2,25% D → +2,31%), yaw 0,12, pitch 0,08; sem escala</td><td class="hl">igual à A: z +0,478, yaw 0,12, pitch 0,08; sem escala</td><td>z +0,38 (1,3% D), escala ×1,10, yaw = lean·0,5 rad (0,1875 rad no still), rot Z −0,045 rad</td></tr>
  <tr><td>Troca</td><td class="dim">frente +42 / atrás −40 (4,12% / −3,92% D), yaw ±0,24</td><td class="hl">arrastada à frente +0,875 (4,12% D → +4,29%) yaw +0,24; outra atrás −0,833 (−3,92% D → −3,77%) yaw −0,24</td><td class="hl">igual à A: +0,875 / −0,833; yaw ±0,24</td><td>as duas à frente +0,55 (1,8% D), yaw ±0,55 rad, rot Z ±0,12 rad</td></tr>
  <tr><td>Limpeza</td><td class="dim">+2,94% D, tombo rot X 1,6 rad, escala→0</td><td colspan="3">igual nas 3: atual do jogo (escala 1,24 + quebra em fragmentos) — o tombo do kit não entra nestas opções</td></tr>
  <tr><td>Duração da troca</td><td class="dim">260 ms (HTML)</td><td colspan="3">0,08 s nas 3 (Board.SWAP_TIME do jogo; não alterada — ≈ 5 quadros a 60 fps)</td></tr>
  <tr><td>Espessura do modelo</td><td class="dim">0,747 × largura</td><td colspan="3">0,464 × largura nas 3 (OBJ atual, 0,9 × 0,9 × 0,418 u) — o recorte 0,747 do kit fica fora destas opções</td></tr>
</table>

<h2>3. Vídeos do jogo real (Movie Maker, 60 fps, 450 × 800, 7,03 s = 422 quadros)</h2>
<p class="sub">Mesmo roteiro nas três: entrada aprovada (≈ 1,4 s) → repouso → apertar e arrastar dentro da célula (pick / hover na pedra do canto inferior esquerdo, fileira 11 coluna 0) → cruzar a borda (troca) → soltar → repouso → arrastar de volta (troca inversa) → repouso. O arrasto chama <code>board.press()</code> / <code>board.drag()</code> — as mesmas funções que o <code>_gui_input</code> do tabuleiro chama com o dedo/mouse — em <code>--fresh</code>, semente 11, 9 fileiras. A 60 fps a troca de 0,08 s aparece em ~5 quadros.</p>
<div class="grid3">
  <figure class="wrapimg videoBox">
    <video controls loop muted playsinline preload="metadata" poster="img/A_repouso.png" src="videos/opcao_A.mp4"></video>
    <p class="cap"><b>A · Fiel ao kit:</b> repouso parado; pick cresce 2,3% com yaw 6,9° + pitch 4,6°; troca com a pedra arrastada à frente (yaw 13,75°) e a outra recuando 3,8%.</p>
  </figure>
  <figure class="wrapimg videoBox">
    <video controls loop muted playsinline preload="metadata" poster="img/B_repouso.png" src="videos/opcao_B.mp4"></video>
    <p class="cap"><b>B · Lente e movimento do kit, repouso vivo:</b> as pedras balançam devagar em repouso; pick e troca iguais aos da A; horizonte na linha 338.</p>
  </figure>
  <figure class="wrapimg videoBox">
    <video controls loop muted playsinline preload="metadata" poster="img/C_repouso.png" src="videos/opcao_C.mp4"></video>
    <p class="cap"><b>C · Atual (manter):</b> hover com escala ×1,10 e inclinação; troca com as duas pedras à frente e giro de 0,55 rad (lado esticado visível); lente D 30.</p>
  </figure>
</div>

<h2>4. Repouso — stills 720 × 1280</h2>
<p class="sub">Mesmo quadro nas três (semente 11, 9 fileiras, tabuleiro parado): arte idêntica, só muda a perspectiva. A linha tracejada marca o horizonte (centro óptico).</p>
<div class="grid3">
  <figure class="wrapimg phone hline"><img src="img/A_repouso.png" alt="A repouso" width="720" height="1280"><div class="ln" style="top:8.984%"></div><div class="htag" style="top:8.984%">A · horizonte 115</div></figure>
  <figure class="wrapimg phone hline"><img src="img/B_repouso.png" alt="B repouso" width="720" height="1280"><div class="ln" style="top:26.406%"></div><div class="htag" style="top:26.406%">B · horizonte 338</div></figure>
  <figure class="wrapimg phone hline"><img src="img/C_repouso.png" alt="C repouso" width="720" height="1280"><div class="ln" style="top:26.406%"></div><div class="htag" style="top:26.406%">C · horizonte 338</div></figure>
</div>
<p class="sub" style="margin-top:8px"><b>A:</b> faces retas (sem balanço), horizonte acima do tabuleiro: todas as fileiras mostram um pouco da face superior (mais no pé, ~31°). <b>B:</b> mesma lente da A, mas horizonte dentro do tabuleiro e balanço visível (as pedras aparecem levemente inclinadas no quadro parado). <b>C:</b> lente mais fechada, mesmo horizonte da B, balanço visível; topo e base com menos exposição das laterais.</p>
<figure class="wrapimg"><img src="img/faixa_repouso_topo.png" alt="Faixa repouso topo A B C" width="1248" height="449">
<figcaption><b>Repouso — fileiras do topo (A | B | C, ampliado).</b> Na A a face superior aparece desde a primeira fileira; na B e na C o topo é visto de leve por baixo (horizonte 338).</figcaption></figure>
<figure class="wrapimg"><img src="img/faixa_repouso_fundo.png" alt="Faixa repouso fundo A B C" width="1248" height="449">
<figcaption><b>Repouso — fileiras de baixo (A | B | C, ampliado).</b> A mostra mais a face superior (~31°) que B (~25°) e C (~18°); o plano 1:1 mantém a grade no mesmo lugar nas três.</figcaption></figure>

<h2>5. Pick — arrasto dentro da célula (stills 720 × 1280)</h2>
<p class="sub">O dedo aperta a pedra do canto inferior esquerdo (sol, fileira 11 coluna 0) e arrasta 30 px para a direita, ainda dentro da célula. A moldura clara é a guia de arrasto do próprio jogo (2D), igual nas três.</p>
<div class="grid3">
  <figure class="wrapimg phone"><img src="img/A_pick.png" alt="A pick" width="720" height="1280"></figure>
  <figure class="wrapimg phone"><img src="img/B_pick.png" alt="B pick" width="720" height="1280"></figure>
  <figure class="wrapimg phone"><img src="img/C_pick.png" alt="C pick" width="720" height="1280"></figure>
</div>
<figure class="wrapimg"><img src="img/faixa_pick.png" alt="Faixa pick A B C" width="1252" height="452">
<figcaption><b>Pick (A | B | C, ampliado).</b> A e B: a pedra avança 0,478 u e cresce 2,31% em torno do horizonte, com yaw 6,9° e pitch 4,6°, sem escala — o brilho é o <code>hover</code> do shader, igual nas três. C: a pedra ganha escala ×1,10, inclina conforme o arrasto (lean) e avança só 0,38 u (1,3%).</figcaption></figure>

<h2>6. Troca — meio da troca (stills 720 × 1280)</h2>
<p class="sub">Mesmo par (sol ↔ escaravelho, fileira 11, colunas 0–1), troca sem match, congelada no meio (<code>timer = SWAP_TIME/2</code>, k = 0,5): a pedra arrastada está no ponto mais alto do arco.</p>
<div class="grid3">
  <figure class="wrapimg phone"><img src="img/A_troca.png" alt="A troca" width="720" height="1280"></figure>
  <figure class="wrapimg phone"><img src="img/B_troca.png" alt="B troca" width="720" height="1280"></figure>
  <figure class="wrapimg phone"><img src="img/C_troca.png" alt="C troca" width="720" height="1280"></figure>
</div>
<figure class="wrapimg"><img src="img/faixa_troca.png" alt="Faixa troca A B C" width="1252" height="452">
<figcaption><b>Troca (A | B | C, ampliado).</b> A e B: a pedra arrastada vem à frente (+0,875 u, +4,29%) girada +0,24 rad (face quase frontal, vendo topo e lateral); a outra recua (−0,833 u, −3,77%) girada −0,24 rad e some atrás das vizinhas. C: as duas vêm à frente (+0,55 u) giradas ±0,55 rad (31,5°) — a lateral esticada aparece bastante e a pedra de trás não recua.</figcaption></figure>

<h2>7. O que é igual nas três</h2>
<ul>
  <li><b>Arte dos blocos:</b> pintura, glifos, contorno, shaders e modelo (0,9 × 0,9 × 0,418 u; 0,1 u de fresta) — a espessura de 0,747 × largura do kit fica fora destas opções.</li>
  <li><b>Limpeza:</b> o jogo continua quebrando em fragmentos com a escala 1,24 atual; o tombo de 1,6 rad do kit não foi incluído.</li>
  <li><b>Regras, HUD, efeitos, áudio, entrada aprovada</b> e a duração da troca (0,08 s do <code>Board.SWAP_TIME</code>; o HTML do kit usa 260 ms, mas a regra do jogo manda).</li>
  <li><b>Plano 1:1 e toque:</b> a grade lógica 6 × 12 em 80 px segue exatamente sobre o plano de referência nas três; o teste de toque não muda.</li>
</ul>

<h2>8. Como foi testado, limites e arquivos</h2>
<ul>
  <li><b>Sonda temporária:</b> três cópias de <code>scripts/game_3d.gd</code> em <code>tests/</code> (prefixo <code>_tmp_kitopt_</code>, removidas ao fim) alterando apenas: constantes <code>CAM_D</code> / <code>EYE_Y</code> / <code>Z_PIECE</code> (câmera e plano); o par de linhas do balanço em repouso; o bloco de hover; o bloco de troca. Arte, regras, HUD e efeitos intocados.</li>
  <li><b>Stills:</b> 720 × 1280, janela sem borda, <code>--fresh</code>, <code>demo_reset(11, 9)</code>, <code>rise_pause</code> travado em 1e9; par escolhido por código: fileira 11, colunas 0–1 (sol + escaravelho), troca sem match; a troca é congelada com o processamento do tabuleiro pausado e <code>timer = SWAP_TIME * 0,5</code>, <code>sx = sx0 * 0,5</code>.</li>
  <li><b>Vídeos:</b> <code>godot --write-movie opcao_X.avi --fixed-fps 60</code> → MP4 H.264 (450 × 800, 422 quadros). A direção do arrasto usa <code>board.press()</code> / <code>board.drag()</code>; a troca foi disparada ao cruzar a borda da célula, como no arrasto real.</li>
  <li><b>Conferência:</b> os três logs de captura saíram sem erro de shader; as três opções usam o mesmo quadro de semente, o mesmo par e os mesmos instantes. A checagem visual dos stills, faixas e vídeos foi feita antes de publicar — o julgamento final é seu.</li>
  <li><b>Estado do Git:</b> nada commitado nem empurrado; nenhum arquivo de produção alterado. Novos arquivos: esta página em <code>docs/art-previews/perspectiva-pedras-3-opcoes-2026-12-19/</code> e o gerador <code>tools/art/make_kit_persp_options_review.py</code>; capturas cruas em <code>captures/kit_persp/options/</code> (ignorado pelo Git).</li>
</ul>

<div class="decision">
  <h3>Decisão</h3>
  <p class="sub" style="margin-bottom:4px">Escolha uma opção (ou diga a combinação que preferir — ex.: “A com o repouso do B”). Nada vai para o jogo antes da sua resposta.</p>
  <ol>
    <li><b>Opção A — Fiel ao kit:</b> lente 21,25 u, horizonte 115, repouso sem balanço com a face no plano 1:1, pick +0,478 u, troca frente/trás ±0,875 / −0,833 u (yaw ±0,24 rad).</li>
    <li><b>Opção B — Lente e movimento do kit, repouso vivo:</b> lente 21,25 u, horizonte 338, balanço contínuo atual, pick e troca do kit.</li>
    <li><b>Opção C — Atual (manter):</b> lente 30 u, horizonte 338, balanço atual, hover com escala ×1,10 e troca com as duas à frente (yaw ±0,55 rad).</li>
  </ol>
</div>

<footer>Perspectiva das pedras — 3 opções sobre o kit de implementação · 2026-12-19 · aguardando a escolha do criador; nada foi alterado no jogo.</footer>
</div>
</body>
</html>
"""

html = HTML.replace("__CSS__", CSS)
with open(os.path.join(OUT, "index.html"), "w", encoding="utf-8") as f:
    f.write(html)
print("review written:", os.path.join(OUT, "index.html"))
