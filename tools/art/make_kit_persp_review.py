# -*- coding: utf-8 -*-
"""Review page for the kit-perspective study (Egistone-Nilo-3D.html / partida3d.js dissection + proposal).

Inputs (gitignored raw captures): captures/kit_persp/kit/*.png, captures/kit_persp/godot/*.png,
captures/kit_persp/kit_perspectiva.mp4 (encoded from the deterministic 30 fps frame stepping of the kit's own
movement()/sync3()/draw3(); see the method section in the page).
Outputs: docs/art-previews/kit-perspectiva-2026-12-19/{index.html, metricas.json, img/*, videos/*}.
"""
import json
import os
import shutil
import sys

import numpy as np
from PIL import Image, ImageChops

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
RAW = os.path.join(ROOT, "captures", "kit_persp")
OUT = os.path.join(ROOT, "docs", "art-previews", "kit-perspectiva-2026-12-19")
IMG = os.path.join(OUT, "img")
VID = os.path.join(OUT, "videos")
os.makedirs(IMG, exist_ok=True)
os.makedirs(VID, exist_ok=True)

KIT = os.path.join(RAW, "kit")
GODOT = os.path.join(RAW, "godot")


def open_img(path):
    return Image.open(path).convert("RGB")


def save(im, name):
    p = os.path.join(IMG, name)
    im.save(p)
    print("img", name, im.size)
    return p


# ---------------------------------------------------------------- derived images (kit)
rest = open_img(os.path.join(KIT, "kit_rest.png"))          # 864 x 1536
save(rest, "kit_repouso.png")
save(rest.crop((110, 1180, 500, 1450)).resize((780, 540), Image.LANCZOS), "kit_zoom_repouso.png")

pick = open_img(os.path.join(KIT, "kit_pick_0.png"))
save(pick.crop((360, 840, 620, 1090)).resize((520, 500), Image.LANCZOS), "kit_zoom_pick.png")

swap = open_img(os.path.join(KIT, "kit_swap_mid.png"))
save(swap.crop((110, 1100, 710, 1440)), "kit_zoom_troca.png")

hit = open_img(os.path.join(KIT, "kit_hit_mid_2x.png"))
save(hit.crop((110, 1120, 710, 1450)), "kit_zoom_limpeza.png")

# parallax: picked tile 27 at view -80 / 0 / +80 (tile centre comp (242.5, 481.5) -> 2x (485, 963))
BOX_PAR = (390, 870, 630, 1090)
for name, src in (("kit_par_m80.png", "kit_pick_m80.png"), ("kit_par_0.png", "kit_pick_0.png"),
                  ("kit_par_p80.png", "kit_pick_p80.png")):
    im = open_img(os.path.join(KIT, src)).crop(BOX_PAR)
    save(im.resize((im.width * 3 // 2, im.height * 3 // 2), Image.LANCZOS), name)

a = open_img(os.path.join(KIT, "kit_pick_m80.png"))
b = open_img(os.path.join(KIT, "kit_pick_p80.png"))
diff = 6.0 * np.asarray(ImageChops.difference(a, b)).astype(np.float32)
diff = np.clip(diff, 0, 255).astype(np.uint8)
save(Image.fromarray(diff).resize((432, 768), Image.LANCZOS), "kit_diff_paralaxe.png")

# ---------------------------------------------------------------- derived images (game)
atual = open_img(os.path.join(GODOT, "atual.png"))            # 720 x 1280
lente = open_img(os.path.join(GODOT, "proposta_lente.png"))
prop = open_img(os.path.join(GODOT, "proposta.png"))
save(atual, "atual.png")
save(lente, "proposta_lente.png")
save(prop, "proposta.png")

for tag, box in (("topo", (105, 360, 360, 640)), ("meio", (360, 760, 615, 1040)),
                 ("fundo", (105, 920, 360, 1200))):
    ims = [im.crop(box) for im in (atual, lente, prop)]
    w, h = ims[0].size
    sc = 1.35
    ims = [i.resize((int(w * sc), int(h * sc)), Image.LANCZOS) for i in ims]
    w, h = ims[0].size
    sh = Image.new("RGB", (w * 3 + 20, h), (15, 15, 15))
    for k, im in enumerate(ims):
        sh.paste(im, (k * (w + 10), 0))
    save(sh, "cmp_%s.png" % tag)

# ---------------------------------------------------------------- video
vid_src = os.path.join(RAW, "kit_perspectiva.mp4")
if os.path.exists(vid_src):
    shutil.copyfile(vid_src, os.path.join(VID, "kit_perspectiva.mp4"))
    print("video copied", os.path.getsize(os.path.join(VID, "kit_perspectiva.mp4")))

# ---------------------------------------------------------------- metrics
metrics = {
    "kit": {
        "arquivo": "Egistone-Nilo-3D.html (script inline = Codigo/partida3d.js + go(0)) / Egistone-Kit-Implementacao.zip",
        "composicao": [432, 768], "render": [864, 1536],
        "camera": "PerspectiveCamera(41.2598°, 432/768, 10, 2500) em (0,0,1020), sem rotacao",
        "fov_vertical_graus": 41.2598, "fov_horizontal_graus": 23.9204, "aspecto": 0.5625,
        "D": 1020, "D_sobre_largura_visivel": 2.3611,
        "view_offset": [0, 204], "horizonte_y": 180, "horizonte_fracao": 0.234375,
        "plano_z0_1para1": "P(-216,180,0)->(0,0); P(216,-588,0)->(432,768); celula(0,0)->(83.5,269.5)",
        "ampliacao_M": "1020/(1020-z)",
        "mag": {"pick_z23": 1.0231, "clear_z30": 1.0303, "swap_frente_z42": 1.0429,
                "swap_tras_z-40": 0.9623, "areia_z64": 1.0669},
        "pedra": {"largura": 52.2, "altura": 52.1, "profundidade": 39, "chanfro": 3.3, "passo": 53,
                  "fresta": 0.8, "prof_sobre_largura": 0.7471, "chanfro_sobre_largura": 0.0632,
                  "frente_em_z": 0},
        "repouso": {"z": 0, "giro_z_max_rad": 0.011, "giro_z_max_graus": 0.63, "giro_x_y": 0},
        "pick": {"z": 23, "pct_D": 2.2549, "rot_y": 0.12, "rot_x": 0.08},
        "troca": {"z_frente": 42, "pct_D_frente": 4.1176, "z_tras": -40, "pct_D_tras": -3.9216,
                  "rot_y": 0.24, "duracao_ms": 260, "duracao_com_limpeza_ms": 580},
        "limpeza": {"z": 30, "pct_D": 2.9412, "rot_x_rad": 1.6, "escala_final": 0.001},
        "hot": {"z": 10, "pct_D": 0.9804, "mag": 1.0099},
        "subida": {"ms": 340, "passo_y": 53},
        "terreno": {"pilares_z": [23, 26], "areia_z": 64, "areia_rot_x": -1.12},
        "parallax_bancada": {"view": [-80, 80], "dx_por_view": 1.65, "dx_max": 132,
                             "deslocamento_em_z": "-dx*z/(1020-z)",
                             "exemplos": {"z23": 3.045, "z42": 5.671, "z-40": 4.981, "z64": 8.837}},
    },
    "atual": {
        "arquivo": "scripts/game_3d.gd (_place_camera, _build_world, _pose_piece)",
        "projecao": "Camera3D.PROJECTION_FRUSTUM, keep_aspect KEEP_WIDTH, near 0.5",
        "camera_repouso": [3.0, -1.6, 30.4], "CAM_D": 30.0, "Z_MAP": 0.4, "PX": 80.0,
        "largura_visivel_unidades": 9.0, "altura_visivel_unidades": 16.0,
        "fov_horizontal_graus": 17.0612, "fov_vertical_graus": 29.8626, "D_sobre_largura": 3.3333,
        "horizonte_linha": 338, "horizonte_fracao": 0.2640625,
        "tabuleiro": {"pos": [120, 210], "colunas": 6, "linhas": 12, "celula": 80,
                      "rect": [120, 210, 600, 1170]},
        "pedra_obj": {"x": [-0.5, 0.5], "y": [-0.5, 0.5], "z": [-0.232, 0.232],
                      "escala": 0.9, "prof_sobre_largura": 0.464, "Z_PIECE": 0.3,
                      "face_frente_z": 0.509, "fundo_z": 0.091, "fresta_unidades": 0.1, "fresta_px": 8},
        "repouso": {"rot_x_rad": 0.035, "rot_y_rad": 0.045, "rot_x_graus": 2.005, "rot_y_graus": 2.578},
        "hover": {"z": 0.38, "escala": 1.10, "rot_y_max_rad": 0.5, "rot_z": -0.12},
        "troca": {"z": 0.55, "rot_y_rad": 0.55, "rot_y_graus": 31.51, "rot_z_rad": 0.12},
        "limpeza": {"escala": 1.24},
        "nascimento": {"z": 0.6},
    },
    "proposta": {
        "D_unidades": 21.25, "D_px": 1700.0, "D_sobre_largura": 2.3611,
        "camera_z": 21.65, "EYE_Y": 1.1875, "horizonte_linha": 115, "horizonte_fracao": 0.08984375,
        "horizonte_acima_topo_tabuleiro_px": 95, "horizonte_acima_topo_celulas": 1.1875,
        "fov_horizontal_graus": 23.9204, "fov_vertical_graus": 41.2598,
        "cam_size": 0.211765, "frustum_offset_y": -0.154412,
        "angulos": {"linha0_centro_graus": 4.54, "linha11_centro_graus": 30.84,
                    "borda_topo_graus": 3.33, "borda_fundo_graus": 31.82},
        "eventos_em_unidades": {"pick_z": 0.4781, "swap_frente_z": 0.8750, "swap_tras_z": -0.8333,
                                "limpeza_z": 0.6250},
        "faixa_face_topo_visivel_px": {"modelo_atual_0.418": {"topo": 1.9, "fundo": 16.7},
                                       "modelo_kit_0.672": {"topo": 3.1, "fundo": 26.8}},
        "faixa_face_topo_visivel_px_atual": {"topo": 0.0, "fundo": 9.9, "inicio": "linha 2"},
    },
}
with open(os.path.join(OUT, "metricas.json"), "w", encoding="utf-8") as f:
    json.dump(metrics, f, ensure_ascii=False, indent=2)

# ---------------------------------------------------------------- html
CSS = """
:root { --ink:#120c09; --panel:#1c140d; --line:#4a3a2c; --gold:#f2b04a; --cream:#f6ead0; --dim:#cdbf9f; --green:#74be70; --blue:#7fb6d8; }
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
.grid2 { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(330px,100%), 1fr)); gap:16px; align-items:start; }
.grid3 { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(260px,100%), 1fr)); gap:14px; align-items:start; }
.grid2 > *, .grid3 > * { min-width:0; }
table td, table th { overflow-wrap:anywhere; }
.card { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:15px; }
.card h3 { margin-top:0; font-size:18px; }
.card .flag { color:var(--gold); margin:0 0 8px; font-size:14px; }
.wrapimg { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; margin:14px 0; }
.wrapimg img { display:block; width:100%; height:auto; border-radius:4px; }
.wrapimg figcaption { color:var(--dim); font-size:14px; margin-top:8px; }
.wrapimg figcaption b { color:var(--cream); }
.phone { max-width:360px; margin:0 auto; }
.phone img { border:1px solid var(--line); }
.videoBox { max-width:432px; margin:0 auto; }
.videoBox video { display:block; width:100%; aspect-ratio:432/768; background:#000; border:1px solid var(--line); border-radius:4px; }
.hline { position:relative; }
.hline .ln { position:absolute; left:0; right:0; border-top:2px dashed #fff; box-shadow:0 0 0 1px #0008; pointer-events:none; }
.hline .tag { position:absolute; right:6px; transform:translateY(-100%); background:#120c09e6; color:#fff; font-size:11.5px; padding:2px 6px; border-radius:3px; white-space:nowrap; pointer-events:none; }
table { width:100%; border-collapse:collapse; font-size:14px; margin:10px 0 8px; }
th,td { text-align:left; padding:7px 9px; border-bottom:1px solid var(--line); vertical-align:top; }
th { color:var(--gold); font-weight:600; }
td { color:var(--cream); }
td.dim { color:var(--dim); }
td.num { white-space:normal; }
 .ok { color:var(--green); }
code { background:#24190f; color:var(--cream); padding:1px 5px; border-radius:3px; font-family:ui-monospace, Consolas, monospace; font-size:13px; }
.note { background:#20160e; border-left:3px solid var(--gold); padding:10px 14px; color:var(--dim); font-size:14.5px; margin:14px 0; }
.note b { color:var(--cream); }
ul, ol { color:var(--dim); font-size:15px; }
ul b, li b { color:var(--cream); }
ol.dec li { margin-bottom:8px; }
footer { margin-top:34px; padding-top:14px; border-top:1px solid var(--line); color:var(--dim); font-size:14px; }
"""

HTML = r"""<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Perspectiva das pedras: dissecação do kit e proposta</title>
<style>__CSS__</style>
</head>
<body>
<div class="wrap">
<header class="top">
  <p class="kicker">Egistone · perspectiva dos modelos das pedras · kit de implementação (Downloads/Byakuya) · 2026-12-19</p>
  <h1>O kit mostra as pedras <em>de frente, no plano</em> — a profundidade só aparece no movimento</h1>
  <span class="pill">Proposta · nada foi alterado no jogo · aguardo a decisão do criador</span>
  <p class="lead">Pedido: dissecar os arquivos do kit em <code>Downloads/Byakuya</code> (<code>Egistone-Kit-Implementacao.zip</code> →
  <code>Egistone-Nilo-3D.html</code>, <code>Codigo/partida3d.js</code>, <code>Egistone-Prompt-Implementacao.md</code>, <code>Telas/</code>)
  e propor a <b>perspectiva dos modelos das pedras</b> — só a perspectiva, não o visual dos blocos. O que está abaixo foi
  <b>medido no HTML rodando</b> (Chromium/Playwright, WebGL) e conferido no código do kit; a proposta foi testada numa sonda temporária
  sobre o jogo atual, sem tocar em arquivo de produção.</p>
</header>

<h2>1. O que o kit faz (medido)</h2>
<p class="sub">No kit, o 3D inteiro está em <code>Codigo/partida3d.js</code> — o script inline do <code>Egistone-Nilo-3D.html</code> é idêntico a ele, mais <code>go(0)</code> no fim.
Não há perspectiva em CSS nem perspectiva pintada nos blocos: a câmera é uma <code>PerspectiveCamera</code> do three.js com <b>lente deslocada</b> (<code>setViewOffset</code>), frontal, sem rotação, calibrada para o plano do tabuleiro cair 1:1 sobre a composição 432 × 768.</p>

<div class="grid2">
  <figure class="wrapimg">
    <div class="hline">
      <img src="img/kit_repouso.png" alt="Kit em repouso (Infinito)" width="864" height="1536">
      <div class="ln" style="top:23.4375%"></div>
      <div class="tag" style="top:23.4375%">horizonte / centro óptico · y = 180 (23,44%)</div>
    </div>
    <figcaption><b>Kit em repouso (tela Infinito).</b> Frente e centro do plano z=0 caem exatamente sobre a grade 2D: a pedra não é maior nem menor
    que a célula, e o glifo não sofre distorção. O que denuncia a profundidade é só o chanfro, a fresta entre pedras e a faixa de face superior
    (mais visível nas fileiras de baixo, porque o horizonte fica acima do poço).</figcaption>
  </figure>
  <div>
    <table>
      <tr><th>Câmera do kit</th><th>Valor medido</th></tr>
      <tr><td>Composição / render</td><td class="num">432 × 768 · canvas 864 × 1536 (2×)</td></tr>
      <tr><td>Objetiva</td><td class="num">vertical 41,26° · horizontal 23,92° · aspecto 0,5625</td></tr>
      <tr><td>Posição</td><td class="num">(dx, 0, 1020) · sem rotação, sem pitch/roll</td></tr>
      <tr><td>Lente deslocada</td><td class="num">setViewOffset(432, 768, −dx, <b>204</b>, 432, 768)</td></tr>
      <tr><td>Horizonte / centro óptico</td><td class="num"><b>y = 180</b> (23,44% da altura), eixo horizontal</td></tr>
      <tr><td>Distância D</td><td class="num">1020 = <b>2,361 ×</b> a largura visível (432)</td></tr>
      <tr><td>Plano z = 0</td><td class="num">1:1 com a grade (medido: (−216,180,0)→(0,0); (216,−588,0)→(432,768))</td></tr>
      <tr><td>Ampliação por profundidade</td><td class="num">M(z) = 1020 / (1020 − z), radial a partir de (216, 180)</td></tr>
      <tr><td>Paralaxe (só na bancada)</td><td class="num">view ±80 → dx = ±132; deslocamento em z = −dx·z/(1020−z); z=0 fixo</td></tr>
    </table>
    <div class="note"><b>Leitura:</b> o kit é uma perspectiva de <b>um ponto de fuga, frontal e nivelada</b> (nada de câmera inclinada ou “olhando de cima” em três pontos).
    O eixo óptico fica acima do poço — a câmera está na altura do topo do tabuleiro — e o deslocamento de lente (204) põe o horizonte em y=180.
    A grade de repouso é a própria imagem 1:1; a perspectiva só é acionada quando algo sai do plano z=0.</div>
  </div>
</div>

<h3>1.1 A pedra do kit: sólido frontal, espessura para trás</h3>
<table>
  <tr><th>Geometria (<code>slab()</code>)</th><th>Repouso</th><th>Movimento (a profundidade como canal)</th></tr>
  <tr>
    <td>52,2 × 52,1 × <b>39</b> (profundidade = 0,747 × largura) · chanfro 3,3 em 2 segmentos · passo 53 (fresta 0,8 = 1,5%) ·
    <b>face da frente em z = 0, corpo inteiro para trás (até −39)</b>; 5 contornos variantes, UV do glifo na frente e material cru nas laterais.</td>
    <td><b>z = 0 em todas as pedras</b>; único giro é no plano (rot z = sin(i·17)·0,011 rad ≤ 0,63°); nenhum balanço em X/Y; sem flutuar.</td>
    <td><b>Pick:</b> z +23 (2,25% de D → +2,31%; yaw 6,9°, pitch 4,6°).<br>
    <b>Troca:</b> uma vai à frente z +42 (+4,12% D → +4,29%), a outra para trás z −40 (−3,92% D → −3,77%); yaw ±13,75°; 260 ms (580 ms com limpeza).<br>
    <b>Limpeza:</b> avança z +30 (+2,94% D → +3,03%), tomba rot X → 1,6 rad (~92°) e encolhe até sumir.<br>
    <b>Subida:</b> só em Y (340 ms, passo 53).<br>
    <b>“Hot” (traçado/sequência):</b> z +10 (~+1,0%).<br>
    <b>Cenário:</b> pilares em z ≈ 23–26, areia em z = 64 (rot X −1,12 rad).</td>
  </tr>
</table>

<figure class="wrapimg videoBox">
  <video controls loop muted playsinline preload="metadata" poster="img/kit_repouso.png" src="videos/kit_perspectiva.mp4"></video>
  <figcaption style="text-align:left"><b>O kit rodando (432 × 768, 30 fps, 5,03 s):</b> repouso → pick na pedra 27 → troca sem limpeza (48↔49: uma salta à frente, a outra some atrás)
  → troca com limpeza (três olhos na fileira de baixo: avanço, tombo e queda) → varredura do controle <i>Perspectiva 3D</i> (−80 → +80) com uma pedra erguida → repouso.
  Gravado passo a passo (33,3 ms por quadro) chamando o próprio <code>movement()</code>, <code>sync3()</code> e <code>draw3()</code> do kit — o mesmo código do HTML.</figcaption>
</figure>

<div class="grid3">
  <figure class="wrapimg"><img src="img/kit_zoom_repouso.png" alt="Repouso, ampliado">
    <figcaption><b>Repouso (ampliado, fileiras de baixo).</b> A face superior aparece como uma faixa fina acima do glifo; a fresta de 0,8 revela a lateral escura. Ângulo de visão: ~5° na 1ª fileira, ~27° na última.</figcaption></figure>
  <figure class="wrapimg"><img src="img/kit_zoom_pick.png" alt="Pick, ampliado">
    <figcaption><b>Pick (pedra 27).</b> z +23: cresce 2,31% em torno do horizonte; yaw 0,12 + pitch 0,08 rad mostram lateral e topo — sem escala fake, é deslocamento real.</figcaption></figure>
  <figure class="wrapimg"><img src="img/kit_zoom_troca.png" alt="Troca, ampliada">
    <figcaption><b>Troca (120 ms de 260).</b> A pedra da frente (sol) está em z +42 e girada +0,24 rad (mostra topo e lateral); a de trás (ankh) recuou para z −40 e aparece por trás dos vizinhos.</figcaption></figure>
  <figure class="wrapimg"><img src="img/kit_zoom_limpeza.png" alt="Limpeza, ampliada">
    <figcaption><b>Limpeza (~290 ms de 580).</b> As três pedras casadas avançam z +30 e tombam rot X → 1,6 rad enquanto encolhem: a face de frente vira quase horizontal.</figcaption></figure>
</div>

<h3>1.2 A paralaxe da bancada: o plano fixo, o resto desliza</h3>
<p class="sub">O controle <i>Perspectiva 3D</i> (bancada de revisão, ausente no jogo publicado; <code>view</code> −80…+80) move a câmera em X (<code>dx = view·1.65</code> → até ±132) e compensa com o deslocamento de lente (<code>offsetX = −dx</code>).
Resultado medido: <b>o plano z = 0 não sai do lugar</b> (célula em 295,5 px nos três valores); só o que tem profundidade se desloca — pedra erguida ±3,05 unidades, pilares ±3,05, areia ±8,84.</p>
<div class="grid3">
  <figure class="wrapimg"><img src="img/kit_par_m80.png" alt="view -80"><figcaption>view = −80 (dx = −132): pedra erguida desloca para a esquerda.</figcaption></figure>
  <figure class="wrapimg"><img src="img/kit_par_0.png" alt="view 0"><figcaption>view = 0: referência.</figcaption></figure>
  <figure class="wrapimg"><img src="img/kit_par_p80.png" alt="view +80"><figcaption>view = +80 (dx = +132): desloca para a direita.</figcaption></figure>
</div>
<figure class="wrapimg phone">
  <img src="img/kit_diff_paralaxe.png" alt="Diferença entre view -80 e +80" width="432" height="768">
  <figcaption style="text-align:left"><b>Diferença |view −80 − view +80| ×6.</b> Preto = idêntico: todas as faces frontais do tabuleiro (z=0) ficam paradas.
  Aceso = o que mudou: contornos das pedras erguidas, frestas/laterais, pilares e areia. É a prova visual de que a paralaxe é só fora do plano.</figcaption>
</figure>

<h2>2. Como o Egistone está hoje</h2>
<p class="sub">O jogo já usa a mesma família de câmera do kit (<code>Camera3D.PROJECTION_FRUSTUM</code> = frustum com lente deslocada, frontal, sem rotação, <code>keep_aspect = KEEP_WIDTH</code>),
mas com números diferentes: lente mais fechada (mais “teleobjetiva”), horizonte mais baixo e pedras que balançam em X/Y o tempo todo.</p>
<div class="grid2">
  <figure class="wrapimg phone">
    <div class="hline">
      <img src="img/atual.png" alt="Jogo atual, câmera atual" width="720" height="1280">
      <div class="ln" style="top:26.406%"></div>
      <div class="tag" style="top:26.406%">hoje: horizonte y = 338 (26,41%)</div>
    </div>
    <figcaption><b>Jogo atual (720 × 1280, semente 11, 10 fileiras).</b> Câmera (3,0; −1,6; 30,4) · D = 30 u · 9 u de largura visível em z = 0,4 · 80 px por unidade.</figcaption>
  </figure>
  <div>
    <table>
      <tr><th>Egistone atual</th><th>Valor</th><th>Equivalente no kit</th></tr>
      <tr><td>Projeção</td><td>Frustum, lente deslocada, frontal</td><td class="dim">idem (setViewOffset)</td></tr>
      <tr><td>Distância D</td><td class="num">30,0 u (2400 px) → D = 3,33 × largura</td><td class="num">D = 2,36 × largura</td></tr>
      <tr><td>Campo</td><td class="num">h 17,06° · v 29,86°</td><td class="num">h 23,92° · v 41,26°</td></tr>
      <tr><td>Horizonte</td><td class="num">linha 338 (26,41%) — dentro do tabuleiro</td><td class="num">linha 180/768 (23,44%) — acima do poço</td></tr>
      <tr><td>Plano 1:1</td><td class="num">z = 0,4 (Z_MAP) · pedra centrada em z = 0,3</td><td class="num">z = 0 = face da frente</td></tr>
      <tr><td>Pedra (OBJ)</td><td class="num">1 × 1 × 0,464 u · escala 0,9 → 0,9 × 0,9 × 0,418 (0,464 × largura)</td><td class="num">0,747 × largura</td></tr>
      <tr><td>Face / fundo</td><td class="num">frente z = 0,509 · fundo z = 0,091</td><td class="num">frente 0 · fundo −39</td></tr>
      <tr><td>Fresta entre pedras</td><td class="num">0,10 u = 8 px (10% da célula)</td><td class="num">0,8 = 1,5% do passo</td></tr>
      <tr><td>Repouso</td><td class="num">balanço contínuo rot X ±2,0° · rot Y ±2,6° em todas</td><td class="num">z = 0; giro só no plano ±0,63°</td></tr>
      <tr><td>Hover / arrasto</td><td class="num">z +0,38 (1,3% D) + escala ×1,10 + yaw ≤ 0,5 rad</td><td class="num">pick: +2,25% D, yaw 0,12, pitch 0,08</td></tr>
      <tr><td>Troca</td><td class="num">as duas vão à frente z +0,55 (1,8% D), yaw ±0,55 rad</td><td class="num">+4,12% D / −3,92% D, yaw ±0,24 rad</td></tr>
      <tr><td>Limpeza</td><td class="num">escala 1,24 e fragmentos (sem tombo)</td><td class="num">+2,94% D + rot X 1,6 rad + escala→0</td></tr>
    </table>
    <div class="note"><b>Consequência prática:</b> hoje o repouso não fica exatamente no plano (balanço de ~2° em cada pedra) e a profundidade é ~30% mais fraca
    para o mesmo deslocamento em z (lente mais fechada) — além de a troca empurrar as duas pedras para a frente em vez de uma frente / uma atrás.</div>
  </div>
</div>

<h2>3. A proposta (calibrada pelo kit)</h2>
<p class="sub">Levar para o Egistone as <b>regras de perspectiva</b> do kit, mantendo o tabuleiro lógico atual (720 × 1280; BOARD_POS 120, 210; 6 × 12 células de 80 px; 1 unidade = 80 px):
a mesma família de câmera que o jogo já usa, com a lente, o horizonte e o plano de referência do kit, e a profundidade reservada ao movimento.</p>

<table>
  <tr><th>Grandeza</th><th>Kit (referência)</th><th>Egistone atual</th><th>Proposta</th></tr>
  <tr><td>Distância D</td><td class="num">1020 = 2,361 × largura</td><td class="num">30 u = 3,333 ×</td><td class="num">21,25 u (1700 px) = 2,361 × — mesma razão do kit</td></tr>
  <tr><td>Campo (9:16)</td><td class="num">h 23,92° · v 41,26°</td><td class="num">h 17,06° · v 29,86°</td><td class="num">h 23,92° · v 41,26°</td></tr>
  <tr><td>Horizonte</td><td class="num">y = 180 (23,44%), 1,19 célula acima do topo do poço</td><td class="num">linha 338 (26,41%), 1,6 célula abaixo do topo do tabuleiro</td><td class="num">linha <b>115</b> (8,98%): 1,19 célula acima do topo (y=210), como o kit</td></tr>
  <tr><td>Câmera em repouso</td><td class="num">(dx, 0, 1020)</td><td class="num">(3,0; −1,6; 30,4)</td><td class="num">(3,0; <b>+1,1875</b>; 21,65)</td></tr>
  <tr><td>Lente (frustum)</td><td class="num">setViewOffset y = 204</td><td class="num">size 0,15 · offset y −0,0629</td><td class="num">size 0,211765 · offset y −0,154412</td></tr>
  <tr><td>Plano 1:1</td><td class="num">z = 0 = face da frente</td><td class="num">z = 0,4 (frente da pedra em 0,509)</td><td class="num">z = 0,4 = <b>face da frente em repouso</b> (corpo para trás)</td></tr>
  <tr><td>Ângulo na 1ª / última fileira</td><td class="num">5,0° → 26,7° (centros)</td><td class="num">−2,1° (vista por baixo) → 18,3°</td><td class="num">4,54° → 30,84° (todos os centros abaixo do horizonte)</td></tr>
  <tr><td>Profundidade / largura</td><td class="num">0,747</td><td class="num">0,464</td><td class="num">0,747 (se os modelos forem recortados; ver decisão 5)</td></tr>
  <tr><td>Repouso</td><td class="num">z = 0; giro no plano ±0,011 rad</td><td class="num">balanço X ±0,035 / Y ±0,045 rad</td><td class="num">z = 0; giro só no plano, ±0,011 rad</td></tr>
  <tr><td>Pick / hover</td><td class="num">z +2,25% D · yaw 0,12 · pitch 0,08</td><td class="num">z +0,38 + escala ×1,10 + yaw ≤ 0,5</td><td class="num">z +<b>0,478</b> (2,25% D) · yaw 0,12 · pitch 0,08 · sem escala fake</td></tr>
  <tr><td>Troca</td><td class="num">+4,12% D / −3,92% D · yaw ±0,24</td><td class="num">+0,55 nas duas · yaw ±0,55</td><td class="num">+<b>0,875</b> / −<b>0,833</b> · yaw ±0,24 rad</td></tr>
  <tr><td>Limpeza</td><td class="num">+2,94% D · rot X 1,6 rad · escala→0</td><td class="num">escala 1,24 + fragmentos</td><td class="num">+0,625 · rot X 1,6 rad · escala→0 (adaptável aos fragmentos atuais)</td></tr>
  <tr><td>Câmera em jogo</td><td class="num">estática (view = 0)</td><td class="num">estática (+ entrada aprovada)</td><td class="num">estática; o slider de paralaxe fica só na bancada</td></tr>
</table>

<h3>3.1 O que a proposta muda na prática</h3>
<ul>
  <li><b>Modelo:</b> nenhuma perspectiva pintada/assada — frente plana e reta paralela ao plano da imagem, espessura extruda para trás (−Z), chanfro entre as duas. A perspectiva nasce só da câmera e do deslocamento em z.</li>
  <li><b>Repouso:</b> todas as faces frontais no mesmo plano, que é o plano 1:1 da grade lógica (toque continua exato, sem correção de teclado). Sai o balanço contínuo em X/Y (±2,0°/±2,6°); fica só o giro discreto no plano (±0,63°).</li>
  <li><b>Movimento:</b> profundidade = deslocamento real em z, com a ampliação do kit (M = D/(D−z), radial ao horizonte): pick +2,3%, troca +4,3% na da frente e −3,8% na de trás, limpeza +3,0% com tombo de ~92°. Subida e queda só em Y.</li>
  <li><b>Lente e câmera:</b> D = 2,361 × largura visível (21,25 u) e horizonte 1,19 célula acima do topo do tabuleiro (linha 115), para ver todas as fileiras ligeiramente de cima como no kit (4,5° no topo → 30,8° no pé).</li>
  <li><b>Espessura:</b> o modelo do kit tem 0,747 × a largura (a 0,9 de escala no Egistone: 0,672 u); hoje é 0,418 u. Com a espessura do kit, a faixa de topo visível vai de ~3 px (topo) a ~27 px (fundo) contra ~2 px a ~17 px com a atual — a lateral/topo aparecem mais no tombo e na troca.</li>
</ul>

<h3>3.2 Como a proposta fica no jogo real (sonda temporária, 720 × 1280)</h3>
<p class="sub">As três imagens abaixo são o <b>mesmo quadro do jogo atual</b> (semente 11, 10 fileiras, 720 × 1280), variando só a câmera por uma sonda temporária que sobrescreve os parâmetros do frustum depois de <code>_place_camera()</code> — nenhum arquivo de produção foi alterado.
As linhas tracejadas marcam o horizonte; as faixas ampliadas comparam topo, meio e fundo do tabuleiro.</p>
<div class="grid3">
  <figure class="wrapimg">
    <div class="hline"><img src="img/atual.png" alt="Atual" width="720" height="1280"><div class="ln" style="top:26.406%"></div><div class="tag" style="top:26.406%">atual · D 30 · horizonte 338</div></div>
    <figcaption><b>Atual:</b> D = 30 u · h 17,06° · horizonte 338 · 1:1 em z = 0,4 · balanço X/Y ligado.</figcaption>
  </figure>
  <figure class="wrapimg">
    <div class="hline"><img src="img/proposta_lente.png" alt="Só a lente do kit" width="720" height="1280"><div class="ln" style="top:26.406%"></div><div class="tag" style="top:26.406%">só a lente · D 21,25 · horizonte 338</div></div>
    <figcaption><b>Só a lente do kit:</b> D = 21,25 u · h 23,92° · horizonte 338 (altura atual da câmera). Mostra o efeito isolado de aproximar a câmera.</figcaption>
  </figure>
  <figure class="wrapimg">
    <div class="hline"><img src="img/proposta.png" alt="Proposta: lente + câmera alta" width="720" height="1280"><div class="ln" style="top:8.984%"></div><div class="tag" style="top:8.984%">proposta · D 21,25 · horizonte 115</div></div>
    <figcaption><b>Proposta completa:</b> D = 21,25 u · h 23,92° · horizonte 115 (1,19 célula acima do topo, como o kit). Todas as fileiras passam a ser vistas de cima.</figcaption>
  </figure>
</div>
<figure class="wrapimg">
  <img src="img/cmp_topo.png" alt="Comparação: fileiras do topo (atual | lente | proposta)" width="1052" height="378">
  <figcaption><b>Fileiras do topo — atual | só lente | proposta.</b> Na proposta as laterais internas e a face superior aparecem mais; a grade continua exatamente no mesmo lugar (1:1 no plano de repouso).</figcaption>
</figure>
<figure class="wrapimg">
  <img src="img/cmp_meio.png" alt="Comparação: fileiras do meio (atual | lente | proposta)" width="1052" height="378">
  <figcaption><b>Fileiras do meio — atual | só lente | proposta.</b> A convergência das laterais nas bordas do tabuleiro aumenta com a lente do kit; o glifo segue reto e legível.</figcaption>
</figure>
<figure class="wrapimg">
  <img src="img/cmp_fundo.png" alt="Comparação: fileiras do fundo (atual | lente | proposta)" width="1052" height="378">
  <figcaption><b>Fileiras de baixo — atual | só lente | proposta.</b> A face superior fica mais exposta no pé (ângulo ~30° na proposta contra ~17° no atual): é o mesmo “ver de cima” do kit.</figcaption>
</figure>

<div class="note"><b>O que a câmera sozinha não muda:</b> a arte dos blocos (pintura, glifos, contorno) e o modelo de 0,464 de espessura continuam os atuais nesta sonda.
A diferença de perspectiva no repouso é sutil de propósito — no kit ela também é; a força aparece no <b>movimento</b> (pick, troca, limpeza), quando z sai do plano e M(z) entra.</div>

<h2>4. Decisões que são suas (uma por pergunta)</h2>
<ol class="dec">
  <li><b>Lente:</b> adotar a razão do kit (D = 2,361 × largura visível = 21,25 u; campo h 23,92° / v 41,26°) ou manter a atual (30 u; 17,06° / 29,86°)?</li>
  <li><b>Altura da câmera / horizonte:</b> pôr o horizonte acima do tabuleiro como o kit (linha 115 = 1,19 célula acima do topo) ou manter a linha 338 atual, ou outro valor?</li>
  <li><b>Repouso:</b> tirar o balanço contínuo em X/Y (±2,0° / ±2,6°) e deixar todas as faces no plano de referência, com só o giro no plano (±0,63° como o kit), ou manter algum balanço?</li>
  <li><b>Profundidade do movimento:</b> usar as amplitudes do kit convertidas (pick +0,478 u / yaw 0,12 / pitch 0,08; troca +0,875 / −0,833 u e yaw ±0,24; limpeza +0,625 u, rot X 1,6 e escala→0; sem escala fake no hover) ou manter as atuais (hover z +0,38 + escala ×1,10 + yaw ≤ 0,5; troca +0,55 nas duas e yaw ±0,55)?</li>
  <li><b>Espessura dos modelos:</b> manter o OBJ atual (0,464 × largura) ou refazer/recortar as pedras com 0,747 × largura, frente no plano e corpo para trás, como o <code>slab()</code> do kit?</li>
</ol>
<p class="sub">Nada disso foi aplicado no jogo: a proposta é a tabela da seção 3 e as três imagens da seção 3.2. Um “sim” a qualquer item acima é o que transforma a proposta em implementação.</p>

<h2>5. Método, arquivos e limites</h2>
<ul>
  <li><b>Dissecados (kit):</b> <code>Egistone-Nilo-3D.html</code> (script inline idêntico a <code>Codigo/partida3d.js</code> + <code>go(0)</code>; CSS sem perspectiva 3D; controle <code>#persp</code> −80…80), <code>Egistone-Prompt-Implementacao.md</code> (§6.3: projeção 1020/768, campo vertical 41,26°, offset 204, centro óptico em y=180), <code>Telas/</code> (referências 864 × 1536), <code>Matriz.csv</code>, <code>Arte/</code> (handoff, sem relação com a perspectiva dos blocos).</li>
  <li><b>Medição do kit:</b> HTML aberto em Chromium headless (Playwright, WebGL/SwiftShader). Projeções conferidas com <code>THREE.Vector3.project(camera)</code> e com a matriz de projeção (pm[9] = −0,53125 = −2·204/768); o vídeo foi gerado passo a passo (33,3 ms) com <code>performance.now</code>/<code>requestAnimationFrame</code> controlados, chamando <code>movement()</code>, <code>sync3()</code> e <code>draw3()</code> originais; as stills 2× usam o mesmo código.</li>
  <li><b>Jogo atual:</b> a captura <code>atual.png</code> e as duas variantes de câmera saíram de uma sonda temporária em Godot 4.7.2 (janela sem borda 720 × 1280, <code>--fresh</code>, semente 11, 10 fileiras, tabuleiro parado), aplicando a câmera depois de <code>_place_camera()</code>. A sonda foi removida ao fim; nenhum arquivo de <code>scripts/</code> foi tocado.</li>
  <li><b>Limite conhecido:</b> <code>Camera3D.unproject_position()</code> em GDScript ignora <code>keep_aspect = KEEP_WIDTH</code> no modo frustum e devolve uma escala errada (141,75 px/u em vez de 80 px/u em repouso); os números desta página vêm da renderização real (capturas medidas), não dessa função. Se a implementação for tocar em eventos de toque, calibrar pela projeção renderizada (ou por um teste de reprojeção sobre a imagem).</li>
  <li><b>Estado do Git:</b> nenhum commit, nenhum push; nenhum arquivo de produção modificado. Novos arquivos: esta página em <code>docs/art-previews/kit-perspectiva-2026-12-19/</code> e o gerador <code>tools/art/make_kit_persp_review.py</code>; capturas cruas em <code>captures/kit_persp/</code> (ignorado pelo Git).</li>
</ul>

<footer>Perspectiva das pedras — dissecação do kit de implementação e proposta · 2026-12-19 · aguardando a decisão do criador; nada foi alterado no jogo.</footer>
</div>
</body>
</html>
"""

html = HTML.replace("__CSS__", CSS)
with open(os.path.join(OUT, "index.html"), "w", encoding="utf-8") as f:
    f.write(html)
print("review written:", os.path.join(OUT, "index.html"))
