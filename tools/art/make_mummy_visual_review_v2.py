"""Múmia Viajante (Anúbis spell 1) — Option C (Marcha do Guardião) corrected: review page v2.

Creator's corrections (2026-12-20) after the first 3-prototype page: chose option C but rejected the light/washed
bandages ("não é pras faixas serem claras") and the mummies moving outside the match stop ("eles só se movem durante
o meio tempo de um match"). This page compares the rejected version with the corrected default (dark own-colour
linen, still at rest, walking only inside the match stop; the showcase match now comes from a real player drag).

Recordings (Movie Maker, 30 fps, 720x1280):
  captures/anubis/mummy_fx_3.avi             corrected option C (default, --mummy-fx=3), 256 frames (8,5 s)
  captures/anubis/mummy_fx_3_old_light.avi   rejected first version of option C, 221 frames (7,4 s)
Builds docs/art-previews/anubis-mumia-viajante-visual-v2-2026-12-20.
Run from the repository root: python tools/art/make_mummy_visual_review_v2.py
"""
import json
import os
import subprocess
from PIL import Image, ImageDraw, ImageFont
import numpy as np

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FF = r"C:\Users\zerke\go\bin\ffmpeg.exe"
FP = r"C:\Users\zerke\go\bin\ffprobe.exe"
CAP = os.path.join(ROOT, "captures", "anubis")
RAW = os.path.join(CAP, "mummy_v2_raw")
OUT = os.path.join(ROOT, "docs", "art-previews", "anubis-mumia-viajante-visual-v2-2026-12-20")
VID = os.path.join(OUT, "videos")
IMG = os.path.join(OUT, "img")
for d in (RAW, VID, IMG):
    os.makedirs(d, exist_ok=True)

SOURCES = [
    ("antiga", "Opção C anterior (rejeitada: faixas claras, andando fora do match)", "mummy_fx_3_old_light.avi",
     "opcao_c_anterior_rejeitada.mp4", 221),
    ("corrigida", "Opção C corrigida (Marcha do Guardião, padrão)", "mummy_fx_3.avi",
     "opcao_c_corrigida.mp4", 256),
]
for key, _label, avi, _mp4, nfr in SOURCES:
    d = os.path.join(RAW, key)
    os.makedirs(d, exist_ok=True)
    have = len([f for f in os.listdir(d) if f.startswith("f") and f.endswith(".png")])
    w0 = Image.open(os.path.join(d, "f000.png")).width if have else 0
    if have != nfr or w0 != 720:
        for f in os.listdir(d):
            if f.endswith(".png"):
                os.remove(os.path.join(d, f))
        subprocess.run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", os.path.join(CAP, avi),
                        "-start_number", "0", os.path.join(d, "f%03d.png")], check=True)

meta = {}
for key, _label, avi, mp4name, nfr in SOURCES:
    mp4 = os.path.join(VID, mp4name)
    subprocess.run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", os.path.join(CAP, avi),
                    "-frames:v", str(nfr), "-an", "-c:v", "libx264", "-preset", "slow", "-crf", "18",
                    "-pix_fmt", "yuv420p", "-movflags", "+faststart", mp4], check=True)
    probe = subprocess.run([FP, "-v", "error", "-select_streams", "v:0", "-show_entries",
                            "stream=width,height,nb_frames,duration", "-of", "csv=p=0", mp4],
                           capture_output=True, text=True).stdout.strip()
    meta[key] = {"video": "videos/%s" % mp4name, "source": "captures/anubis/%s" % avi, "ffprobe": probe}
    print("video", key, probe)


def raw(key, fr):
    return Image.open(os.path.join(RAW, key, "f%03d.png" % fr)).convert("RGB")


def font(size, bold=False):
    for p in (("C:/Windows/Fonts/arialbd.ttf" if bold else "C:/Windows/Fonts/arial.ttf"), "C:/Windows/Fonts/arial.ttf"):
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def cell_tile(key, fr, c, r, size, crop=124):
    im = raw(key, fr)
    cx = 120 + c * 80 + 40
    cy = 210 + r * 80 + 40
    h = crop // 2
    return im.crop((cx - h, cy - h, cx + h, cy + h)).resize((size, size), Image.LANCZOS)


def region_tile(key, fr, box, tw, th):
    return raw(key, fr).crop(box).resize((tw, th), Image.LANCZOS)


def rows_sheet(out_name, frames, tile_fn, tw, th, title, rows, cols=0, label_w=250):
    pad, lab_c, title_h = 6, 18, 44
    cols = cols or len(frames)
    rws = (len(frames) + cols - 1) // cols
    W = pad + label_w + cols * (tw + pad) + pad
    H = pad + title_h + len(rows) * (rws * (th + lab_c) + pad) + pad
    sheet = Image.new("RGB", (W, H), (12, 10, 9))
    d = ImageDraw.Draw(sheet)
    d.text((pad + 2, pad + 2), title, font=font(13, True), fill=(255, 226, 150))
    for i, fr in enumerate(frames):
        x = pad + label_w + (i % cols) * (tw + pad)
        y = pad + title_h - 16 + (i // cols) * (th + lab_c)
        if i // cols == 0:
            d.text((x + 2, y), "f%d  %.2fs" % (fr, fr / 30.0), font=font(11), fill=(190, 172, 140))
    for ri, (key, label) in enumerate(rows):
        y0 = pad + title_h + ri * (rws * (th + lab_c) + pad)
        d.text((pad + 4, y0 + 12), label, font=font(12, True), fill=(245, 232, 205))
        for i, fr in enumerate(frames):
            x = pad + label_w + (i % cols) * (tw + pad)
            ry = i // cols
            y = y0 + ry * (th + lab_c)
            if ry > 0:
                d.text((x + 2, y + 1), "f%d  %.2fs" % (fr, fr / 30.0), font=font(11), fill=(190, 172, 140))
            sheet.paste(tile_fn(key, fr), (x, y + lab_c))
    sheet.save(os.path.join(OUT, out_name), quality=92)
    print("sheet", out_name, sheet.size)


ROWS = [("antiga", "ANTES (rejeitada)"), ("corrigida", "CORRIGIDA (padrão)")]

# 1) bandaging: before x after, green pick (own colour) and white universal pick
rows_sheet("contato_bandagem_verde.jpg", [80, 86, 92, 98, 104, 110, 116, 122, 124, 128],
           lambda k, f: cell_tile(k, f, 0, 11, 128), 128, 128,
           "ENFAIXAMENTO (f79–f122) — bloco verde (0,11): antes = faixas claras; corrigida = linho escuro na cor do bloco", ROWS)
rows_sheet("contato_bandagem_branca.jpg", [80, 86, 92, 98, 104, 110, 116, 122, 124, 128],
           lambda k, f: cell_tile(k, f, 0, 6, 128), 128, 128,
           "ENFAIXAMENTO — bloco branco universal (0,6, antiga múmia vermelha): linho claro da múmia branca, um pouco mais fosco", ROWS)
# 2) rest BEFORE the match (f124..f144): old stretches/bobs, corrected is frozen
rows_sheet("contato_paradas_antes_do_match.jpg", [124, 126, 128, 131, 134, 137, 140, 143],
           lambda k, f: region_tile(k, f, (112, 876, 432, 1180), 150, 142), 150, 142,
           "PARADAS ANTES DO MATCH (f124–f143, nenhum rise stop ativo): a anterior estica/balança/brilha; a corrigida fica imóvel", ROWS)
# 3) the player drag + match + walk start (corrected)
rows_sheet("contato_arrasto_match.jpg", [142, 144, 146, 148, 150, 152, 154, 156, 157, 158, 160, 162],
           lambda k, f: region_tile(k, f, (96, 520, 616, 1180), 190, 241), 190, 241,
           "O JOGADOR FAZ O MATCH: arrasto real do bloco (fileira 7, col 2 -> col 3), troca, match 5 + 4, explosão e só então as múmias andam",
           [("corrigida", "CORRIGIDA (padrão)")], cols=6)
# 4) walking during the stop
rows_sheet("contato_caminhada.jpg", [160, 164, 168, 172, 176, 180, 186, 192, 198, 204, 210, 216, 222, 228, 232, 236, 240, 244, 248, 252],
           lambda k, f: region_tile(k, f, (100, 850, 620, 1180), 198, 126), 198, 126,
           "ANDANDO SÓ NO RISE STOP DO MATCH (f160–f229) e paradas depois (f230+); fileira 8–11", [("corrigida", "CORRIGIDA (padrão)")], cols=5)
# 5) one step frame by frame (blue mummy (2,10) -> (1,10)), within the match stop
rows_sheet("contato_passo_azul.jpg", [159, 160, 161, 162, 163, 164, 165, 166, 167, 168, 169, 170],
           lambda k, f: region_tile(k, f, (156, 950, 392, 1130), 160, 122), 160, 122,
           "UM PASSO QUADRO A QUADRO (f160–f169, 0,30 s): múmia azul (2,10) -> (1,10) — Marcha do Guardião: sobe reta, segura, cai pesada",
           [("corrigida", "CORRIGIDA (padrão)")], cols=6)

# ---- stills / posters ----
raw("corrigida", 104).save(os.path.join(OUT, "poster_corrigida.jpg"), quality=93)
raw("antiga", 100).save(os.path.join(OUT, "poster_antiga.jpg"), quality=93)
for fr, name in ((104, "still_bandagem_f104"), (140, "still_parada_f140"), (150, "still_arrasto_f150"),
                 (158, "still_match_f158"), (162, "still_andando_f162"), (240, "still_fim_f240")):
    raw("corrigida", fr).save(os.path.join(IMG, name + ".jpg"), quality=93)
raw("antiga", 100).save(os.path.join(IMG, "still_antiga_f100.jpg"), quality=93)

# full-frame comparison strip (4 instants of the corrected version)
strip_frames = [(104, "enfaixando"), (140, "parada"), (150, "arrasto do jogador"), (162, "andando no stop")]
sw, sh = 270, 480
strip = Image.new("RGB", (6 + len(strip_frames) * (sw + 6), sh + 30), (12, 10, 9))
d = ImageDraw.Draw(strip)
for i, (fr, lab) in enumerate(strip_frames):
    x = 6 + i * (sw + 6)
    strip.paste(raw("corrigida", fr).resize((sw, sh), Image.LANCZOS), (x, 24))
    d.text((x + 2, 4), "f%d %.2fs — %s" % (fr, fr / 30.0, lab), font=font(12, True), fill=(255, 226, 150))
strip.save(os.path.join(OUT, "contato_quadro_inteiro.jpg"), quality=92)

# ---- stillness metric (mean abs diff of the block face, 0..255) ----
def face_diff(key, fa, fb, c, r, inset=16):
    x0 = 120 + c * 80 + inset
    y0 = 210 + r * 80 + inset
    box = (x0, y0, x0 + 48, y0 + 34)
    ia = np.asarray(raw(key, fa).crop(box), dtype=np.int16)
    ib = np.asarray(raw(key, fb).crop(box), dtype=np.int16)
    dd = np.abs(ia - ib)
    return round(float(dd.mean()), 3)

idle_cells = [("azul (2,10)", 2, 10), ("azul 2 (5,9)", 5, 9), ("branca (0,6)", 0, 6), ("branca 2 (5,6)", 5, 6)]
idle_after = {}
for name, c, r in idle_cells:
    idle_after[name] = {"antiga": face_diff("antiga", 128, 142, c, r), "corrigida": face_diff("corrigida", 128, 142, c, r)}
after_stop = {"mumia (1,10) f232 x f242": face_diff("corrigida", 232, 242, 1, 10)}
print("idle diffs", idle_after)
print("post-stop diff", after_stop)

metrics = {
    "date": "2026-12-20",
    "theme": "Anúbis — Múmia Viajante (1ª magia): Opção C (Marcha do Guardião) corrigida",
    "status": "opção C escolhida pelo criador; correções aplicadas: faixas escuras na cor do bloco, múmias imóveis fora do meio tempo do match, arrasto real do jogador; padrão do jogo agora --mummy-fx=3; aguardando julgamento do visual corrigido",
    "request": "criador: 'opção C, mas ... não é pras faixas serem claras ... eles só se moverem durante o meio tempo de um match'",
    "probe": "tests/probe_mummy_visual.gd",
    "clip": {"frames": 256, "fps": 30, "seconds": 8.53, "size": "720x1280"},
    "timeline_frames": {
        "cast_bandaging_start": 79,
        "bandaging_end_mummy": 123,
        "player_drag": "f144-f154 (press, drag, swap)",
        "match_flash_pause_start": 157,
        "first_walk_steps": 160,
        "steps_frames": [160, 174, 183, 197, 207, 218],
        "rise_pause_end": 229,
        "end": 255,
    },
    "corrections": [
        "faixas: shader de enfaixamento agora usa linho na cor do próprio bloco, escuro (own_color * 88% com sombras profundas e só um fio dourado discreto nas costuras; glifo pulsante reduzido de 0.55 para 0.32); a múmia branca universal mantém linho claro (0.84, 0.80, 0.72 em vez de 0.96, 0.93, 0.86)",
        "movimento: removidos pop/estica/balanço de entrada ao virar múmia, brilho e balanço/bob parados; o 'float wobble' genérico das peças é pulado nas múmias andarilhas; o balanço entre passos só roda com board.rise_pause > 0 (meio tempo do match); a animação do passo é a Marcha do Guardião (sobe reto 0,36, segura, cai pesada com amassada e flare nos olhos)",
        "match do jogador: o probe agora faz um arrasto real no tabuleiro (board.press/drag/release, bloco da fileira 7 col 2 puxado para a col 3), visível no vídeo; o match 5 + 4 só fecha com esse arrasto e as múmias só andam no rise stop que vem dele",
        "padrão: --mummy-fx=3 (Marcha do Guardião) agora é o padrão; --mummy-fx=0|1|2 continuam atrás da flag",
    ],
    "stillness_diff_mean": idle_after,
    "post_stop_diff_mean": after_stop,
    "videos": meta,
    "tests": {
        "test_mummy.gd": "111 ok, 0 failures",
        "test_anubis_run.gd": "56 ok, 0 failures",
        "test_anubis_spells.gd": "109 ok, 0 failures",
    },
    "files": {
        "code": ["scripts/game_3d.gd", "prototypes/egistone/stone_common.gdshaderinc"],
        "probe": ["tests/probe_mummy_visual.gd"],
        "builder": ["tools/art/make_mummy_visual_review_v2.py"],
    },
    "notes": [
        "Nada commitado. O julgamento do visual corrigido é do criador.",
        "Vídeos mudos (sem áudio); fluxo determinístico com seed 11 e fase 8.",
        "A página anterior (docs/art-previews/anubis-mumia-viajante-visual-2026-12-20/) contém a rodada de 3 protótipos rejeitada/corrigida.",
    ],
}
with open(os.path.join(OUT, "metricas.json"), "w", encoding="utf-8") as f:
    json.dump(metrics, f, ensure_ascii=False, indent=1)

idle_rows = "".join("<tr><td>%s</td><td>%.3f</td><td>%s</td></tr>" % (
    n, v["antiga"], ("0,000 (imóvel)" if v["corrigida"] == 0.0 else "%.3f" % v["corrigida"]))
    for n, v in idle_after.items())

html = f'''<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Múmia Viajante (Anúbis): Opção C corrigida (faixas na cor do bloco + só anda no meio tempo do match) - aprovado pelo criador (2026-12-20)</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; --teal:#5fd6c9; --bad:#e0776a; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:28px; color:var(--gold); font-weight:normal; }}
  h1 em {{ color:var(--teal); }}
  h2 {{ margin:30px 0 10px; font-size:22px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }}
  h3 {{ margin:0 0 4px; font-size:20px; color:var(--hot); font-weight:normal; }}
  .wrap {{ padding:0 32px 60px; max-width:1500px; }}
  .sub {{ color:var(--dim); font-size:14px; }}
  .cap {{ color:var(--dim); font-size:12px; margin-top:3px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }}
  .note.wait {{ border-left-color:#8d63d6; }}
  .note.rule {{ border-left-color:var(--teal); }}
  .note.ok {{ border-left-color:#6fd08c; }}
  .note.bad {{ border-left-color:var(--bad); }}
  .cols2 {{ display:grid; grid-template-columns:repeat(2,1fr); gap:18px; align-items:start; }}
  .card {{ background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:12px; }}
  .card video {{ width:100%; display:block; background:#000; border:1px solid var(--line); border-radius:6px; }}
  .wide {{ max-width:1330px; width:100%; display:block; border:1px solid var(--line); border-radius:4px; margin:8px 0 4px; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  .tag {{ display:inline-block; padding:0 8px; border-radius:10px; font-family:Consolas,monospace; font-size:12px; color:#062220; font-weight:bold; background:var(--teal); margin-left:6px; }}
  .tag.dimt {{ background:#b9a98e; }}
  .read {{ background:#101f22; border:1px solid #1f4a48; border-radius:6px; padding:8px 10px; margin:8px 0 4px; font-size:13.5px; }}
  .read b {{ color:var(--teal); }}
  table {{ border-collapse:collapse; width:100%; font-size:13.5px; margin:8px 0 12px; }}
  th, td {{ text-align:left; border-bottom:1px solid var(--line); padding:5px 7px; vertical-align:top; }}
  th {{ color:var(--gold); font-weight:normal; }}
  .grid4 {{ display:grid; grid-template-columns:repeat(4,1fr); gap:8px; }}
  .grid4 img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
</style>
</head>
<body>
<header>
  <h1>M&uacute;mia Viajante (An&uacute;bis, 1&ordm; magia): <em>Op&ccedil;&atilde;o C &mdash; Marcha do Guardi&atilde;o corrigida</em></h1>
  <div class="sub">Egistone &middot; 2026-12-20 (v2) &middot; corre&ccedil;&otilde;es pedidas pelo criador: <b>faixas n&atilde;o s&atilde;o para ser claras</b> (agora linho escuro na cor do pr&oacute;prio bloco) e <b>as m&uacute;mias s&oacute; se movem durante o meio tempo de um match</b> (paradas fora do <i>rise stop</i>; o v&iacute;deo mostra o jogador fazendo o match com um arrasto real). V&iacute;deos reais do jogo (8,5 s, Movie Maker 30 fps, 720&times;1280). O julgamento &eacute; do criador.</div>
</header>
<div class="wrap">

<div class="note wait"><b>Status:</b> a <b>Op&ccedil;&atilde;o C (--mummy-fx=3)</b> escolhida pelo criador agora &eacute; o padr&atilde;o do jogo para o visual da M&uacute;mia Viajante (sem flag). As op&ccedil;&otilde;es 1 e 2 e a base v3 continuam atr&aacute;s de <code>--mummy-fx=0|1|2</code>. O som kit C &ldquo;Sopro do Duat&rdquo; e a regra da magia (1,5 s de enfaixamento; a m&uacute;mia s&oacute; anda no <i>rise stop</i> dado por um match do jogador) n&atilde;o mudaram. Aprovado pelo criador em 2026-12-20 (&#8220;aprovado&#8221;) como entregue: faixas escuras na cor do bloco, glifo pulsando contido em 0,32, linho claro nas m&uacute;mias brancas universais e im&oacute;veis fora do meio tempo do match.</div>

<div class="note rule"><b>O que mudou nesta corre&ccedil;&atilde;o:</b><br>
1. <b>Faixas escuras na cor do bloco</b> &mdash; o linho do enfaixamento deixou de ser clareado/branqueado: agora &eacute; a cor do pr&oacute;prio bloco &times; 0,88, com sombras profundas entre as faixas, costuras escuras, s&oacute; um fio dourado discreto e o brilho do glifo reduzido &agrave; metade (0,32). O bloco verde fica verde-escuro enfaixado, o azul fica azul-escuro; s&oacute; a m&uacute;mia branca universal mant&eacute;m linho claro (um pouco mais fosco).<br>
2. <b>Paradas fora do match</b> &mdash; removidos o pop/estica/balan&ccedil;o de entrada ao virar m&uacute;mia, o balan&ccedil;o e o brilho em repouso e o &ldquo;float wobble&rdquo; gen&eacute;rico das pe&ccedil;as nas m&uacute;mias andarilhas. Elas s&atilde;o <b>completamente im&oacute;veis</b> at&eacute; o jogador fazer um match; o balan&ccedil;o entre passos s&oacute; roda enquanto <code>board.rise_pause &gt; 0</code> (o meio tempo do match).<br>
3. <b>O match &eacute; do jogador</b> &mdash; antes o probe chamava a troca direto no board (sem gesto). Agora ele faz um <b>arrasto real</b> (press &rarr; drag &rarr; release) no bloco da fileira 7, coluna 2, puxando para a coluna 3: o bloco levanta com o aro dourado, troca, fecha um 5-match e um 4-match, e s&oacute; ent&atilde;o as m&uacute;mias andam no <i>rise stop</i> que vem desse match.<br>
4. <b>Regra dos efeitos em blocos</b> continua: s&oacute; shader + anima&ccedil;&atilde;o da pr&oacute;pria pe&ccedil;a, sem part&iacute;culas de linho no bloco.</div>

<h2>V&iacute;deo &mdash; Op&ccedil;&atilde;o C corrigida (padr&atilde;o, <code>--mummy-fx=3</code>)</h2>
<div class="cols2">
  <div class="card">
    <h3>Op&ccedil;&atilde;o C corrigida &mdash; Marcha do Guardi&atilde;o <span class="tag">padr&atilde;o</span></h3>
    <video src="{meta['corrigida']['video']}" poster="poster_corrigida.jpg" controls autoplay muted loop playsinline preload="auto"></video>
    <div class="cap">Frames: f79&ndash;f122 enfaixamento (1,5 s) &middot; f123 vira m&uacute;mia e fica im&oacute;vel &middot; f144&ndash;f154 arrasto do jogador &middot; f157 match + in&iacute;cio do rise stop &middot; f160+ m&uacute;mias andam s&oacute; no stop &middot; f229 fim do stop, congelam.</div>
  </div>
  <div class="card">
    <h3>Op&ccedil;&atilde;o C anterior (rejeitada) <span class="tag dimt">hist&oacute;rico</span></h3>
    <video src="{meta['antiga']['video']}" poster="poster_antiga.jpg" controls muted loop playsinline preload="auto"></video>
    <div class="cap">A primeira vers&atilde;o: faixas claras/esverdeadas e m&uacute;mies esticando, balan&ccedil;ando e brilhando antes e depois do match (o match era for&ccedil;ado direto no board, sem arrasto).</div>
  </div>
</div>

<h2>Correção 1 &mdash; enfaixamento: faixas na cor do bloco, escuras (antes &times; corrigida)</h2>
<img class="wide" src="contato_bandagem_verde.jpg" alt="bandagem verde antes x corrigida">
<div class="cap">Bloco verde (0,11), f80 a f128: linha de cima = anterior (faixas claras puxando para o branco); linha de baixo = corrigida (linho verde-escuro na cor do bloco, costuras escuras, glifo pulsando mais contido).</div>
<img class="wide" src="contato_bandagem_branca.jpg" alt="bandagem branca antes x corrigida">
<div class="cap">Bloco branco universal (0,6): mant&eacute;m o linho claro por ser a m&uacute;mia branca, s&oacute; que mais fosco (0,84/0,80/0,72 em vez de 0,96/0,93/0,86).</div>

<h2>Correção 2 &mdash; im&oacute;veis fora do meio tempo do match</h2>
<img class="wide" src="contato_paradas_antes_do_match.jpg" alt="paradas antes do match">
<div class="cap">f124 a f143, antes de qualquer match: a vers&atilde;o anterior estica, balan&ccedil;a e acende os olhos ao virar m&uacute;mia e entre os passos; a corrigida aparece j&aacute; na forma final e n&atilde;o se mexe.</div>
<table>
<tr><th>Diferen&ccedil;a m&eacute;dia de pixels na face da m&uacute;mia entre f128 e f142 (0&ndash;255)</th><th>Antes (rejeitada)</th><th>Corrigida</th></tr>
{idle_rows}
</table>
<div class="cap">Medido no interior da face de cada m&uacute;mia (sem a borda, longe da areia): na corrigida &eacute; exatamente 0,000 = nenhum pixel mudou; na anterior 4&ndash;7 de m&eacute;dia (movimento cont&iacute;nuo). Depois do fim do rise stop (f232 &times; f242, m&uacute;mia em (1,10)): 0,000 &mdash; congelada de novo.</div>

<h2>Correção 3 &mdash; o jogador faz o match (arrasto real) e s&oacute; ent&atilde;o elas andam</h2>
<img class="wide" src="contato_arrasto_match.jpg" alt="arrasto do jogador e match">
<div class="cap">f142 a f162: f146 o bloco da fileira 7, coluna 2 levanta com o aro dourado e segue o dedo; f154 troca com o vizinho e completa um 5-match (coluna 2) + um 4-match (coluna 3); f157/f158 flash de impacto e in&iacute;cio do rise stop; f160 as primeiras passadas come&ccedil;am.</div>
<img class="wide" src="contato_passo_azul.jpg" alt="passo quadro a quadro">
<div class="cap">Um passo da Marcha do Guardi&atilde;o quadro a quadro dentro do stop (m&uacute;mia azul, f160&ndash;f169): sobe reta, segura no alto e cai pesada com amassada e flare nos olhos; sem giro.</div>
<img class="wide" src="contato_caminhada.jpg" alt="caminhada e parada">
<div class="cap">f160 a f252: durante o rise stop (f157&ndash;f229) as m&uacute;mias d&atilde;o seus passos e fecham a linha verde; depois do stop (f230+) ficam paradas enquanto o tabuleiro ainda cai/limpa.</div>

<h2>Quadro inteiro do jogo (720&times;1280)</h2>
<img class="wide" src="contato_quadro_inteiro.jpg" alt="quadro inteiro">
<div class="cap">Os quatro momentos da corrigida no jogo real: enfaixando (f104) &middot; parada (f140) &middot; arrasto do jogador (f150) &middot; andando no stop (f162).</div>

<h2>Como testar</h2>
<table>
<tr><th>Flag</th><th>O que &eacute;</th><th>Enfaixamento (1,5 s)</th><th>Parada</th><th>Andar (passo de 0,30 s)</th></tr>
<tr><td><code>--mummy-fx=3</code> (padr&atilde;o)</td><td>Op&ccedil;&atilde;o C &mdash; Marcha do Guardi&atilde;o (corrigida)</td><td>faixas largas de linho escuro na cor do bloco em 4 pulsos; aperta/expande; glifo pulsa contido</td><td>totalmente im&oacute;vel</td><td>sobe reto 0,36, segura, cai pesada (+13% / &minus;11%) com flare nos olhos; s&oacute; no rise stop</td></tr>
<tr><td><code>--mummy-fx=2</code></td><td>V&oacute;rtice de Linho (alternativa)</td><td>faixas cruzadas em X descendo do topo (tamb&eacute;m escurecidas)</td><td>totalmente im&oacute;vel</td><td>pulinho com tor&ccedil;&atilde;o; s&oacute; no rise stop</td></tr>
<tr><td><code>--mummy-fx=1</code></td><td>Casulo do Duat (alternativa)</td><td>faixas diagonais em h&eacute;lice (tamb&eacute;m escurecidas)</td><td>totalmente im&oacute;vel</td><td>cambaleio pesado; s&oacute; no rise stop</td></tr>
<tr><td><code>--mummy-fx=0</code></td><td>Base v3 (refer&ecirc;ncia)</td><td>faixas horizontais finas com part&iacute;culas de linho (escurecidas)</td><td>balan&ccedil;o s&oacute; no rise stop (base mant&eacute;m o pop de entrada)</td><td>pulo/giro gen&eacute;rico do swap; s&oacute; no rise stop</td></tr>
</table>
<div class="cap">Exemplo: <code>godot --path . --write-movie captures/anubis/mummy_fx_3.avi --fixed-fps 30 -s res://tests/probe_mummy_visual.gd -- --fresh</code> (para sair 720&times;1280, alternar temporariamente as overrides de janela do <code>project.godot</code> e restaurar).</div>

<h2>No c&oacute;digo</h2>
<ul>
<li><code>scripts/game_3d.gd</code>: padr&atilde;o <code>mummy_fx_style := 3</code> (<code>_parse_mummy_fx_style</code> devolve 3 sem flag); balan&ccedil;o/bob das m&uacute;mias andarilhas agora condicionado a <code>board.rise_pause &gt; 0</code>; sem pop/estica/balan&ccedil;o de entrada nas op&ccedil;&otilde;es 1&ndash;3 (o ramo <code>b.pop</code> &eacute; pulado para m&uacute;mias andarilhas em IDLE); o <code>rot.x/rot.y</code> gen&eacute;rico de pe&ccedil;a &eacute; pulado nelas; brilho do glifo no pulso da Marcha do Guardi&atilde;o 0,55 &rarr; 0,32; <code>_on_walker_ready</code> sem fa&iacute;scas nem shake nas op&ccedil;&otilde;es 1&ndash;3.</li>
<li><code>prototypes/egistone/stone_common.gdshaderinc</code>: linho do enfaixamento = <code>own_color * 0.88</code> (em vez de <code>own_color * 1.35 + 0.10</code>), branco universal <code>(0.84, 0.80, 0.72)</code>; sombras/costuras mais escuras nos 4 estilos; costura dourada da Marcha do Guardi&atilde;o reduzida a um fio (0,12).</li>
<li><code>tests/probe_mummy_visual.gd</code>: o match agora vem de um arrasto real (<code>_drag_swap_h</code> usa <code>board.press/drag/release</code>); espera 3,25 s depois do arrasto para mostrar o fim do rise stop e as m&uacute;mias congeladas.</li>
<li>Sem mudan&ccedil;as em <code>scripts/board.gd</code> ou <code>spells/</code>: as regras e tempos da magia s&atilde;o os mesmos.</li>
</ul>

<h2>Verifica&ccedil;&atilde;o</h2>
<div class="note ok">
<b>Testes (headless, --fresh):</b> <code>test_mummy</code> 111 ok &middot; <code>test_anubis_run</code> 56 ok &middot; <code>test_anubis_spells</code> 109 ok &mdash; 0 falhas.<br>
<b>V&iacute;deos:</b> corrigida 256 quadros (8,53 s) e anterior 221 quadros (7,37 s), 720&times;1280, 30 fps.<br>
<b>Auditoria visual:</b> quadros dos dois v&iacute;deos inspecionados (enfaixamento nos 5 blocos, parada antes do match, arrasto, troca, match, passo a passo, andar no stop, parada depois) &mdash; julgamento final &eacute; do criador.
</div>

<div class="note"><b>Julgamento do criador:</b> Op&ccedil;&atilde;o C corrigida aprovada pelo criador em 2026-12-20. Nada foi commitado.</div>

</div>
</body>
</html>
'''
with open(os.path.join(OUT, "index.html"), "w", encoding="utf-8") as f:
    f.write(html)
print("index.html", len(html))
