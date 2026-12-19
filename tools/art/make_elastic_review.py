# -*- coding: utf-8 -*-
"""Builds the review page for the elastic band buttons (mix B + C of Egistone-Botoes.html).

Reads captures/elastic_film (title stills), captures/elastic_pause (pause panel stills), captures/elastic_ref (HTML
reference strips + film frames), captures/elastic_video (Movie Maker AVIs) and captures/elastic_final_tests (logs);
writes docs/art-previews/elastic-buttons-2026-12-19/ (videos, sheets, metricas.json, index.html).

    python tools/art/make_elastic_review.py
"""
import json, os, shutil, subprocess, sys
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FILM = os.path.join(ROOT, "captures", "elastic_film")
PAUSE = os.path.join(ROOT, "captures", "elastic_pause")
REF = os.path.join(ROOT, "captures", "elastic_ref")
VID = os.path.join(ROOT, "captures", "elastic_video")
TESTS = os.path.join(ROOT, "captures", "elastic_final_tests")
OUT = os.path.join(ROOT, "docs", "art-previews", "elastic-buttons-2026-12-19")
IMG = os.path.join(OUT, "img")
VIDEOS = os.path.join(OUT, "videos")
BG = (16, 30, 41)
GOLD = (242, 176, 74)
CREAM = (246, 234, 208)
DIM = (205, 191, 159)

os.makedirs(IMG, exist_ok=True)
os.makedirs(VIDEOS, exist_ok=True)


def img(name, folder=FILM):
    return Image.open(os.path.join(folder, name + ".png")).convert("RGB")


def rgba(name):
    return Image.open(os.path.join(REF, name + ".png")).convert("RGBA")


def label(draw, xy, text):
    x, y = xy
    w = 7 * len(text) + 10
    draw.rectangle((x, y, x + w, y + 14), fill=(0, 0, 0))
    draw.text((x + 4, y + 2), text, fill=GOLD)


def make_sheet(items, box, cols, out_name, scale=0.5, folder=FILM):
    cw = int((box[2] - box[0]) * scale)
    ch = int((box[3] - box[1]) * scale)
    rows = (len(items) + cols - 1) // cols
    sheet = Image.new("RGB", (cw * cols, ch * rows), (8, 15, 21))
    dr = ImageDraw.Draw(sheet)
    for i, (name, lab) in enumerate(items):
        im = img(name, folder).crop(box).resize((cw, ch), Image.LANCZOS)
        x = (i % cols) * cw
        y = (i // cols) * ch
        sheet.paste(im, (x, y))
        label(dr, (x + 3, y + 3), lab)
    path = os.path.join(IMG, out_name)
    sheet.save(path)
    print("sheet", out_name, sheet.size)


def html_strip(name):
    im = rgba(name)
    base = Image.new("RGBA", im.size, BG + (255,))
    base.alpha_composite(im)
    return base.convert("RGB")


def gk(prefix, ms):
    return prefix + ("000" if ms == 0 else "%04d" % ms)


def make_compare(sel, label_pt, press, release, box_y, out_name, scale=0.42):
    cw, ch = int(720 * scale), int(200 * scale)
    rows = [("p%04d" % t, "apertar %d ms" % t, gk("jornada_p" if sel == "jornada" else sel + "_p", t)) for t in press]
    rows += [("r%04d" % t, "soltar %d ms" % t, gk("jornada_r" if sel == "jornada" else sel + "_r", t)) for t in release]
    cols = 3
    head = 24
    sheet = Image.new("RGB", (cw * cols + 12, head + (ch + 4) * len(rows)), (8, 15, 21))
    dr = ImageDraw.Draw(sheet)
    for j, lab in enumerate(["HTML aprovado - B (Tensao elastica)", "HTML aprovado - C (Tinta por contato)", "Godot - mistura B + C"]):
        dr.text((j * (cw + 6) + 4, 6), lab, fill=GOLD)
    for i, (k, lab, gname) in enumerate(rows):
        y = head + i * (ch + 4)
        a = html_strip("%s_b_%s" % (sel, k)).resize((cw, ch), Image.LANCZOS)
        b = html_strip("%s_c_%s" % (sel, k)).resize((cw, ch), Image.LANCZOS)
        g = img(gname).crop((0, box_y, 720, box_y + 200)).resize((cw, ch), Image.LANCZOS)
        sheet.paste(a, (0, y))
        sheet.paste(b, (cw + 6, y))
        sheet.paste(g, (2 * (cw + 6), y))
        label(dr, (2, y + 2), lab)
    sheet.save(os.path.join(IMG, out_name))
    print("compare", out_name, sheet.size)


# ---------------------------------------------------------------------------------------------------------------------
# 1) videos: AVI -> MP4 (H.264)
# ---------------------------------------------------------------------------------------------------------------------
def convert(src, dst, crf="18"):
    if not os.path.exists(src):
        print("missing video", src)
        return False
    cmd = ["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", src, "-c:v", "libx264", "-preset", "slow",
           "-crf", crf, "-pix_fmt", "yuv420p", "-movflags", "+faststart", "-an", dst]
    subprocess.run(cmd, check=True)
    print("video", os.path.basename(dst), os.path.getsize(dst) // 1024, "KB")
    return True


have_menu = convert(os.path.join(VID, "menu.avi"), os.path.join(VIDEOS, "menu_elastic.mp4"))
have_pause = convert(os.path.join(VID, "pause.avi"), os.path.join(VIDEOS, "pause_elastic.mp4"))

# ---------------------------------------------------------------------------------------------------------------------
# 2) sheets
# ---------------------------------------------------------------------------------------------------------------------
TITLE_BOX = (20, 752, 700, 1162)
make_sheet(
    [("title_rest", "repouso"), ("jornada_p000", "pressao 0 ms"), ("jornada_p0032", "32 ms"),
     ("jornada_p0064", "64 ms"), ("jornada_p0096", "96 ms"), ("jornada_p0128", "128 ms"),
     ("jornada_p0250", "250 ms"), ("jornada_p0500", "500 ms"), ("jornada_p1000", "1000 ms"),
     ("jornada_p1500", "1500 ms")],
    TITLE_BOX, 3, "titulo_jornada_press.png", 0.5)

make_sheet(
    [("jornada_r000", "soltar 0 ms"), ("jornada_r0050", "50 ms"), ("jornada_r0100", "100 ms"),
     ("jornada_r0125", "125 ms"), ("jornada_r0200", "200 ms"), ("jornada_r0250", "250 ms"),
     ("jornada_r0375", "375 ms"), ("jornada_r0500", "500 ms"), ("jornada_r0720", "720 ms (repouso)")],
    TITLE_BOX, 3, "titulo_jornada_release.png", 0.5)

make_sheet(
    [("jornada_drag_p020_000", "pressao 20%"), ("jornada_drag_p050_064", "arrasto 50% @64ms"),
     ("jornada_drag_p080_128", "arrasto 80% @128ms"), ("jornada_drag_p050_192", "arrasto 50% @192ms"),
     ("jornada_drag_r000", "soltar @0"), ("jornada_drag_r0125", "rebote 125ms"),
     ("jornada_drag_r0375", "rebote 375ms"), ("jornada_drag_r0720", "repouso 720ms")],
    (20, 752, 700, 1050), 2, "titulo_arrasto.png", 0.6)

make_sheet(
    [("jornada_tap_p032", "toque 32ms"), ("jornada_tap_p060", "toque 60ms (solta)"),
     ("jornada_tap_r000", "soltar 0ms"), ("jornada_tap_r0100", "rebote 100ms"),
     ("jornada_tap_r0125", "rebote 125ms"), ("jornada_tap_r0720", "repouso 720ms"),
     ("jornada_cancel_p250", "cancelar: segurando 250ms"), ("jornada_cancel_r000", "arrastou para fora"),
     ("jornada_cancel_r0100", "cancelando 100ms"), ("jornada_cancel_r0185", "cancelado 185ms (repouso)")],
    (20, 752, 700, 1010), 2, "titulo_toque_cancelar.png", 0.6)

make_sheet(
    [("infinito_p000", "pressao 0 @20%"), ("infinito_p0064", "64ms"), ("infinito_p0128", "128ms"),
     ("infinito_p0250", "250ms"), ("infinito_p1000", "1000ms"), ("infinito_r000", "soltar 0"),
     ("infinito_r0100", "100ms"), ("infinito_r0125", "125ms"), ("infinito_r0250", "250ms"),
     ("infinito_r0375", "375ms"), ("infinito_r0720", "720ms"), ("infinito_home", "repouso (ponteiro fora)")],
    (20, 862, 700, 1120), 3, "titulo_infinito.png", 0.55)

make_sheet(
    [("desafio_p000", "pressao 0 @80%"), ("desafio_p0032", "32ms"), ("desafio_p0064", "64ms"),
     ("desafio_p0128", "128ms"), ("desafio_p0250", "250ms"), ("desafio_p1000", "1000ms"),
     ("desafio_r000", "soltar 0"), ("desafio_r0100", "100ms"), ("desafio_r0125", "125ms"),
     ("desafio_r0200", "200ms"), ("desafio_r0250", "250ms"), ("desafio_home", "repouso (ponteiro fora)")],
    (20, 958, 700, 1218), 3, "titulo_desafio.png", 0.55)

# pause: 5 buttons, 3 instants each
lay = json.load(open(os.path.join(PAUSE, "layout.json"), encoding="utf-8"))
P_KEYS = ["PAUSE_RESUME", "PAUSE_RESTART", "PAUSE_POWERS", "PAUSE_SETTINGS", "PAUSE_QUIT"]
P_LAB = {"PAUSE_RESUME": "Continuar", "PAUSE_RESTART": "Recomeçar", "PAUSE_POWERS": "Poderes",
         "PAUSE_SETTINGS": "Ajustes", "PAUSE_QUIT": "Sair para o menu"}
cw, ch = 330, 74
psheet = Image.new("RGB", (cw * 3, ch * 5), (8, 15, 21))
pdr = ImageDraw.Draw(psheet)
for r, k in enumerate(P_KEYS):
    L = lay[k]
    box = (int(L["x"]) - 24, int(L["y"]) - 26, int(L["x"]) + int(L["w"]) + 24, int(L["y"]) + int(L["h"]) + 38)
    for c, (suffix, lab) in enumerate([("p0250", "segurando 250 ms"), ("r0125", "soltar 125 ms"), ("r0375", "soltar 375 ms")]):
        im = img("%s_%s" % (k, suffix), PAUSE).crop(box).resize((cw, ch), Image.LANCZOS)
        psheet.paste(im, (c * cw, r * ch))
    label(pdr, (4, r * ch + 3), P_LAB[k])
for c, lab in enumerate(["segurando 250 ms", "soltar 125 ms", "soltar 375 ms"]):
    label(pdr, (c * cw + cw - 110, 2), lab)
psheet.save(os.path.join(IMG, "pausa_5_botoes.png"))
print("sheet pausa_5_botoes.png", psheet.size)
img("pause_rest", PAUSE).save(os.path.join(IMG, "pausa_tela.png"))
img("title_rest").save(os.path.join(IMG, "titulo_tela.png"))

# comparison with the approved HTML (B and C strips rendered by tools/art/html_buttons_ref.py)
make_compare("jornada", "Jornada", [0, 32, 64, 96, 128, 250, 500],
             [0, 50, 100, 125, 200, 250, 375, 500, 720], 751, "comparativo_jornada.png", 0.42)
make_compare("infinito", "Infinito", [0, 32, 64, 128, 250], [0, 100, 125, 250, 375, 720],
             861, "comparativo_infinito.png", 0.42)
make_compare("desafio", "Desafio diario", [0, 32, 64, 128, 250], [0, 100, 125, 250, 375, 720],
             956, "comparativo_desafio.png", 0.42)

# identity plate: rest vs frame 0 of the press + amplified diff
rest = img("title_rest")
p0 = img("jornada_p000")
box = (60, 770, 660, 940)
A = rest.crop(box)
B = p0.crop(box)
import numpy as np
diff = np.abs(np.asarray(A).astype(int) - np.asarray(B).astype(int)).sum(axis=2)
vis = np.zeros((box[3] - box[1], box[2] - box[0], 3), dtype=np.uint8)
vis[:, :, 0] = np.clip(diff * 30, 0, 255)
vis[:, :, 1] = np.clip(diff * 30, 0, 255)
vis[:, :, 2] = np.clip(diff * 30, 0, 255)
D = Image.fromarray(vis)
w, h = A.size
plate = Image.new("RGB", (w, h * 3 + 16), (8, 15, 21))
plate.paste(A, (0, 0))
plate.paste(B, (0, h + 8))
plate.paste(D, (0, 2 * h + 16))
pdr = ImageDraw.Draw(plate)
label(pdr, (4, 4), "repouso (botao real)")
label(pdr, (4, h + 12), "quadro 0 da pressao (overlay)")
label(pdr, (4, 2 * h + 20), "diferenca x30 (max. 1 nivel/canal)")
plate.save(os.path.join(IMG, "identidade_repouso.png"))

# HTML approved film reference (rendered from window.film() of the approved HTML; see captures/elastic_ref/film/)
film_dir = os.path.join(REF, "film")
ref_frames = [("film_01600.jpg", "HTML aprovado - em repouso"), ("film_01690.jpg", "HTML - apertar 90 ms"),
              ("film_01790.jpg", "HTML - segurar 190 ms"), ("film_03200.jpg", "HTML - soltar 160 ms")]
if all(os.path.exists(os.path.join(film_dir, f)) for f, _ in ref_frames):
    ws = [Image.open(os.path.join(film_dir, f)).convert("RGB") for f, _ in ref_frames]
    w0, h0 = ws[0].size
    sc = 0.52
    cw0, ch0 = int(w0 * sc), int(h0 * sc)
    rsheet = Image.new("RGB", (cw0 * 2, ch0 * 2), (8, 15, 21))
    rdr = ImageDraw.Draw(rsheet)
    for i, im in enumerate(ws):
        x = (i % 2) * cw0
        y = (i // 2) * ch0
        rsheet.paste(im.resize((cw0, ch0), Image.LANCZOS), (x, y))
        label(rdr, (x + 4, y + 4), ref_frames[i][1])
    rsheet.save(os.path.join(IMG, "referencia_html.png"))
    print("sheet referencia_html.png", rsheet.size)
else:
    print("note: HTML film frames not found in", film_dir)

# ---------------------------------------------------------------------------------------------------------------------
# 3) metrics
# ---------------------------------------------------------------------------------------------------------------------
def cmp_png(a, b, region=None):
    A = np.asarray(Image.open(a).convert("RGB")).astype(int)
    B = np.asarray(Image.open(b).convert("RGB")).astype(int)
    if region is not None:
        x, y, w, h = region
        A = A[y:y + h, x:x + w]
        B = B[y:y + h, x:x + w]
    d = np.abs(A - B).sum(axis=2)
    return {"max_sum_rgb": int(d.max()), "mean_sum_rgb": round(float(d.mean()), 6),
            "px_gt0": int((d > 0).sum()), "px_gt12": int((d > 12).sum()), "px_gt60": int((d > 60).sum())}


def p(name):
    return os.path.join(FILM, name + ".png")


metrics = {
    "parametros": {
        "press_duration_ms": 128.0, "press_overshoot": 0.22, "press_frequency_per_ms": 0.035, "press_damping_ms": 200.0,
        "spatial_falloff": 15.0, "deformation_amplitude": 41.0, "edge_lift": 10.0, "local_compression": 0.22,
        "hold_amplitude": 1.8, "hold_frequency_per_ms": 0.009, "release_frequency": 25.0, "release_damping": 6.0,
        "release_duration_ms": 720.0, "cancel_duration_ms": 160.0, "minimum_effective_tap_ms": 65.0,
        "ink_press_ms": 255.0, "ink_release_size_ms": 92.0, "ink_return_delay_ms": 80.0, "ink_return_ms": 305.0,
        "ink_cancel_ms": 185.0, "ink_edge_base_px": 36.0,
    },
    "titulo_identidade_quadro0": cmp_png(p("title_rest"), p("jornada_p000")),
    "titulo_repouso_apos_jornada": cmp_png(p("title_rest"), p("jornada_home")),
    "titulo_repouso_apos_arrasto_toque_cancelar": cmp_png(p("title_rest"), p("jornada_after_all")),
    "titulo_repouso_apos_infinito": cmp_png(p("title_rest"), p("infinito_home")),
    "titulo_repouso_apos_desafio": cmp_png(p("title_rest"), p("desafio_home")),
    "pausa_identidade_quadro0": {}, "pausa_repouso_apos_cada_botao": {},
}
rest_p = os.path.join(PAUSE, "pause_rest.png")
for k in P_KEYS:
    L = lay[k]
    reg = (int(L["x"]), int(L["y"]), int(L["w"]), int(L["h"]))
    metrics["pausa_identidade_quadro0"][k] = cmp_png(rest_p, os.path.join(PAUSE, k + "_p000.png"), reg)
    metrics["pausa_repouso_apos_cada_botao"][k] = cmp_png(rest_p, os.path.join(PAUSE, k + "_home.png"), reg)

# test results
tests = {}
if os.path.isdir(TESTS):
    for f in sorted(os.listdir(TESTS)):
        if f.endswith(".log"):
            txt = open(os.path.join(TESTS, f), encoding="utf-8", errors="replace").read()
            res = [l for l in txt.splitlines() if l.startswith("RESULT:")]
            tests[f[:-4]] = res[-1] if res else "(sem RESULT)"
metrics["testes"] = tests

with open(os.path.join(OUT, "metricas.json"), "w", encoding="utf-8") as fh:
    json.dump(metrics, fh, indent=1, ensure_ascii=False)
shutil.copyfile(os.path.join(FILM, "log.jsonl"), os.path.join(OUT, "log_titulo.jsonl"))
if os.path.exists(os.path.join(PAUSE, "log.jsonl")):
    shutil.copyfile(os.path.join(PAUSE, "log.jsonl"), os.path.join(OUT, "log_pausa.jsonl"))

t0 = metrics["titulo_identidade_quadro0"]
print("metrics: title frame0", t0, "restore", metrics["titulo_repouso_apos_jornada"])

# ---------------------------------------------------------------------------------------------------------------------
# 4) index.html
# ---------------------------------------------------------------------------------------------------------------------
def test_rows():
    order = ["test_board", "test_drawing", "test_journey_3d", "test_meta", "test_mummy", "test_relics_new",
             "test_resume", "test_sequence", "test_spells", "test_ui_sfx", "test_wave0", "test_wave1",
             "test_intro", "test_hud_digits", "test_ui_motion", "test_elastic_button", "test_elastic_ui",
             "test_text_layout"]
    out = []
    for k in order:
        if k in tests:
            out.append((k, tests[k]))
    return out


tr = "".join("<tr><td><code>%s</code></td><td>%s</td></tr>" % (k, v.replace("RESULT: ", "")) for k, v in test_rows())
vid_menu = '<video controls loop muted playsinline preload="metadata" poster="img/titulo_tela.png" src="videos/menu_elastic.mp4"></video>' if have_menu else "<p>(video ausente)</p>"
vid_pause = '<video controls loop muted playsinline preload="metadata" poster="img/pausa_tela.png" src="videos/pause_elastic.mp4"></video>' if have_pause else "<p>(video ausente)</p>"
ref_html = ('<figure class="wrapimg"><img src="img/referencia_html.png" alt="Quadros do HTML aprovado">'
            '<figcaption>Quadros gerados pelo próprio <code>window.film()</code> do HTML aprovado (Jornada nas opções A/B/C: repouso, apertar, segurar, soltar). A opção A foi descartada; o pedido do diretor foi misturar <b>B</b> e <b>C</b>.</figcaption></figure>'
            if os.path.exists(os.path.join(IMG, "referencia_html.png")) else "")

html = """<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Botões elásticos (mistura B + C)</title>
<style>
:root { --ink:#120c09; --panel:#1c140d; --line:#4a3a2c; --gold:#f2b04a; --cream:#f6ead0; --dim:#cdbf9f; --green:#74be70; }
* { box-sizing:border-box; }
html,body { margin:0; background:var(--ink); color:var(--cream); font-family:system-ui, "Segoe UI", sans-serif; line-height:1.55; }
.wrap { max-width:1180px; margin:0 auto; padding:28px 22px 70px; }
header.top { border-bottom:1px solid var(--line); padding-bottom:18px; margin-bottom:22px; }
.kicker { font-size:13px; letter-spacing:.16em; text-transform:uppercase; color:var(--gold); margin:0 0 6px; }
h1 { font:600 clamp(26px, 3.6vw, 40px)/1.15 Georgia, serif; color:var(--cream); margin:0 0 10px; }
h1 em { color:var(--gold); font-style:normal; }
.pill { display:inline-block; font-size:12.5px; font-weight:600; letter-spacing:.08em; text-transform:uppercase; color:var(--ink); background:var(--gold); padding:4px 10px; border-radius:999px; margin-bottom:12px; }
.lead { max-width:1060px; color:var(--dim); font-size:16px; }
.lead b { color:var(--cream); }
h2 { font:600 clamp(21px, 2.4vw, 28px)/1.2 Georgia, serif; color:var(--gold); margin:38px 0 6px; }
.sub { color:var(--dim); margin:0 0 14px; max-width:1060px; }
.grid2 { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(330px,100%), 1fr)); gap:16px; align-items:start; }
.card { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:15px; }
.card h3 { font:600 21px/1.2 Georgia, serif; color:var(--cream); margin:0 0 4px; }
.card .flag { color:var(--gold); margin:0 0 8px; font-size:14px; }
.card video { display:block; width:100%; max-width:330px; margin:8px auto; background:#000; border:1px solid var(--line); border-radius:4px; aspect-ratio:450/800; }
.wrapimg { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; margin:14px 0; }
.wrapimg img { display:block; width:100%; height:auto; border-radius:4px; }
.wrapimg figcaption { color:var(--dim); font-size:14px; margin-top:8px; }
.wrapimg figcaption b { color:var(--cream); }
.grid3 { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(310px,100%), 1fr)); gap:14px; }
table { width:100%; border-collapse:collapse; font-size:14px; margin:10px 0 8px; }
th,td { text-align:left; padding:7px 9px; border-bottom:1px solid var(--line); vertical-align:top; }
th { color:var(--gold); font-weight:600; }
td { color:var(--cream); }
td.dim { color:var(--dim); }
.ok { color:var(--green); }
code { background:#24190f; color:var(--cream); padding:1px 5px; border-radius:3px; font-family:ui-monospace, Consolas, monospace; font-size:13px; }
.note { background:#20160e; border-left:3px solid var(--gold); padding:10px 14px; color:var(--dim); font-size:14.5px; margin:14px 0; }
.note b { color:var(--cream); }
ul, ol { color:var(--dim); font-size:15px; }
ul b, li b { color:var(--cream); }
footer { margin-top:34px; padding-top:14px; border-top:1px solid var(--line); color:var(--dim); font-size:14px; }
</style>
</head>
<body>
<div class="wrap">
<header class="top">
  <p class="kicker">Egistone - botões das faixas - mistura das opções B + C de Egistone-Botoes.html - 2026-12-19</p>
  <h1><em>Tensão elástica</em> + <em>Tinta por contato</em> na mesma faixa</h1>
  <span class="pill">Implementado no jogo - aguardando o julgamento visual do criador</span>
  <p class="lead">Pedido: a referência é o <b>Egistone-Botoes.html</b> (dissecado inteiro: <code>draw()</code> de B e C, <code>sample()</code>, tempos e o sprite alternativo por luminância) e o resultado devia ser um <b>mix de B e C</b> (&ldquo;ambas animações&rdquo;), descartando A. Agora, ao pressionar uma faixa, ela <b>cede no ponto do dedo</b> (curva gaussiana de B: centro desce, bordas sobem, compressão local, arrasto horizontal e rebote amortecido de até 720 ms) e, ao mesmo tempo, a <b>tinta alternativa se espalha do dedo</b> com fronteiras onduladas (C: faixas escuras viram ouro com tinta escura; faixas claras viram petróleo com creme); ao soltar, a cor original volta do centro do toque enquanto o rebote continua. O <code>Button</code> nativo continua dono do clique e da ação: nada atrasa a navegação. <b>Nada foi commitado</b>.</p>
</header>

<h2>1. Vídeos do jogo real (Movie Maker, 30 fps, 450×800, cliques reais)</h2>
<p class="sub">Gravados por <code>tests/probe_elastic_video.gd --clip=menu|pause</code> com <code>--fresh</code>: os eventos são cliques/arrastos de mouse reais (<code>Input.parse_input_event</code>). O filme tem 450×800 porque o Movie Maker usa a janela do projeto; os stills abaixo são 720×1280.</p>
<div class="grid2">
  <article class="card">
    <h3>Tela de título</h3>
    <p class="flag">Jornada (abre Jornada) - Desafio diário (arrasto para fora = cancela) - Infinito (abre a partida)</p>
    __VID_MENU__
    <p class="sub">Jornada: segura ~1 s, arrasta para a direita e para a esquerda acompanhando o dedo, solta e a transição começa na hora. Volta pelo botão redondo. Desafio diário: puxa a tinta petróleo, segura e arrasta para fora (cancela sem iniciar a diária). Infinito: segura em 20%, arrasta até 55%, solta e a partida começa imediatamente (wipe em halftone, entrada Vento do Nilo, tabuleiro jogável).</p>
  </article>
  <article class="card">
    <h3>Painel de pausa</h3>
    <p class="flag">Continuar - Recomeçar (cancela) - Poderes - Ajustes - Sair para o menu</p>
    __VID_PAUSE__
    <p class="sub">Continuar: segura e solta -> retoma o jogo na hora; pausa de novo. Recomeçar: segura, arrasta para fora e solta -> cancela (não reinicia). Poderes: segura, solta -> abre Poderes; o botão &ldquo;Voltar para pausa&rdquo; também é elástico. Ajustes: idem. Sair para o menu: segura, solta -> volta ao título.</p>
  </article>
</div>

<h2>2. Referência aprovada (HTML) e comparação direta</h2>
<p class="sub">As tiras de baixo foram geradas rodando o próprio <code>draw()</code> do HTML aprovado em Chromium headless (<code>tools/art/html_buttons_ref.py</code>) nos mesmos instantes das capturas do Godot. O HTML usa sprites 547×102 (Jornada), 483×88 (Infinito), 483×87 (Desafio diário); o Godot usa as faixas atuais do projeto (547×103, 483×87, 483×87), preservadas. Em cada linha: <b>HTML B</b> | <b>HTML C</b> | <b>Godot (mistura)</b>.</p>
__REF_HTML__
<figure class="wrapimg">
  <img src="img/comparativo_jornada.png" alt="HTML B x HTML C x Godot: Jornada">
  <figcaption><b>Jornada (faixa escura -> tinta ouro):</b> apertar 0/32/64/96/128/250/500 ms e soltar 0/50/100/125/200/250/375/500/720 ms (segurou 1,5 s). A curva e a compressão do Godot são as de B; a tinta, as fronteiras onduladas e o retorno do centro são os de C. Em 125 ms de rebote o centro sobe (curvatura invertida, V &lt; 0) enquanto o vermelho original volta do centro; em 250 ms a cor já é a original e o rebote continua até 720 ms.</figcaption>
</figure>
<div class="grid2">
  <figure class="wrapimg">
    <img src="img/comparativo_infinito.png" alt="HTML B x HTML C x Godot: Infinito">
    <figcaption><b>Infinito (pétreo/lápis -> ouro):</b> pressão em 20% da largura. A deformação é assimétrica (esquerda cede mais, direita mantém tensão) e a tinta acompanha o dedo.</figcaption>
  </figure>
  <figure class="wrapimg">
    <img src="img/comparativo_desafio.png" alt="HTML B x HTML C x Godot: Desafio diário">
    <figcaption><b>Desafio diário (clara -> petróleo/creme):</b> pressão em 80% da largura, espelhada em relação à Infinito; paleta clara de C (fundo petróleo, tinta creme).</figcaption>
  </figure>
</div>

<h2>3. Título - Jornada (TESTE 01: centro, 1,5 s) e identidade em repouso</h2>
<figure class="wrapimg">
  <img src="img/identidade_repouso.png" alt="Repouso x quadro 0 da pressao x diferenca ampliada">
  <figcaption><b>Identidade no repouso:</b> entre o botão real em repouso e o quadro 0 da pressão (overlay ligado, T=0), a diferença máxima é de <b>1 nível por canal</b> (soma RGB máx. __T0MAX__; __T0GT12__ pixels com soma &gt; 12 em 720×1280) - só ruído de arredondamento. Depois de soltar (720 ms) e de arrastar/toque/cancelar, a tela volta <b>idêntica</b> ao repouso (diferença 0; ver métricas). O botão real nunca muda de posição, âncora ou tamanho; só um overlay desenha a superfície capturada.</figcaption>
</figure>
<div class="grid2">
  <figure class="wrapimg">
    <img src="img/titulo_jornada_press.png" alt="Jornada: sequencia de pressao">
    <figcaption><b>Pressionar:</b> 0, 32, 64, 96, 128, 250, 500, 1000, 1500 ms (com "Retomar" ausente no save --fresh). Entrada de 128 ms com resposta elástica inicial (0,22; 0,035 rad/ms; 200 ms) e oscilação residual discreta (1,8 px; 0,009 rad/ms). O texto, o ícone e a sombra acompanham a curvatura localmente (tudo é a mesma superfície capturada).</figcaption>
  </figure>
  <figure class="wrapimg">
    <img src="img/titulo_jornada_release.png" alt="Jornada: sequencia de soltura">
    <figcaption><b>Soltar:</b> 0, 50, 100, 125, 200, 250, 375, 500, 720 ms. A superfície volta ao centro, ultrapassa o repouso (125 ms: V&nbsp;&minus;0,47), inverte a curvatura, oscila com decaimento exponencial (25 rad/s; 6/s) e estabiliza na forma original em 720 ms. A cor original (C) espera 80 ms e volta do centro do toque até 385 ms.</figcaption>
  </figure>
</div>

<h2>4. Demais gestos e botões do título (TESTES 02, 03, 04, 05, 07)</h2>
<figure class="wrapimg">
  <img src="img/titulo_arrasto.png" alt="Arrasto horizontal 20% -> 50% -> 80% -> 50%">
  <figcaption><b>TESTE 04 - arrasto horizontal:</b> pressão em 20%, arrasto até 80% e volta ao centro com o dedo; U acompanha o contato e o relógio T não reinicia (a energia não pisca). A região que mais cede é sempre a do dedo.</figcaption>
</figure>
<figure class="wrapimg">
  <img src="img/titulo_toque_cancelar.png" alt="Toque rapido e cancelamento">
  <figcaption><b>TESTE 05 - toque rápido (~60 ms):</b> como o <code>end()</code> do HTML, vale o mínimo de 65 ms; há curvatura e tinta visíveis e o rebote inverte em ~120 ms. <b>TESTE 07 - cancelar:</b> arrastar para fora cancela sem rebote (V e tinta desaparecem suavemente até 185 ms; 160 ms para B, 185 ms para C) e <b>não confirma</b> a ação.</figcaption>
</figure>
<div class="grid2">
  <figure class="wrapimg">
    <img src="img/titulo_infinito.png" alt="Infinito: sequencia">
    <figcaption><b>TESTE 02 - pressão à esquerda (20%), Infinito.</b> Faixa escura: tinta ouro, texto/tinta escura; o rebote devolve o pétreo original do centro para fora.</figcaption>
  </figure>
  <figure class="wrapimg">
    <img src="img/titulo_desafio.png" alt="Desafio diario: sequencia">
    <figcaption><b>TESTE 03 - pressão à direita (80%), Desafio diário.</b> Faixa clara: tinta petróleo com texto creme; a assimetria é o espelho da Infinito. A última imagem é com o ponteiro fora do botão (o hover nativo das faixas claras usa outra textura; por isso a comparação de repouso é feita sem hover).</figcaption>
  </figure>
</div>

<h2>5. Painel de pausa - os 5 botões (TESTE 09)</h2>
<div class="grid2">
  <figure class="wrapimg">
    <img src="img/pausa_tela.png" alt="Painel de pausa em repouso">
    <figcaption><b>Pausa em repouso (720×1280)</b>, aberta por clique real no botão da HUD B. Continuar e Sair para o menu são faixas escuras (tinta ouro); Recomeçar, Poderes e Ajustes são faixas claras (tinta petróleo). O painel de pausa está em 720×1280 com o jogo pausado pelo estado do próprio jogo; o controlador elástico usa <code>PROCESS_MODE_ALWAYS</code> e continua animando mesmo com a <code>SceneTree</code> pausada (coberto no teste unitário).</figcaption>
  </figure>
  <figure class="wrapimg">
    <img src="img/pausa_5_botoes.png" alt="Os 5 botoes da pausa em 3 instantes">
    <figcaption><b>Cada um dos 5 botões da pausa:</b> segurando 250 ms (deformado + tinta), soltar 125 ms (rebote invertido + cor original voltando do centro) e soltar 375 ms (cor original quase toda de volta). Regiões exatas de cada botão restauram idênticas ao repouso (diferença 0 em todos os 5).</figcaption>
  </figure>
</div>

<h2>6. Parâmetros, arquitetura e regras</h2>
<table>
  <tr><th>Parâmetro</th><th>Valor</th><th>Origem</th></tr>
  <tr><td>Entrada / overshoot / frequência / amortecimento</td><td>128 ms / 0,22 / 0,035 rad·ms⁻¹ / 200 ms</td><td class="dim">HTML B, <code>draw()</code> m===1 (K = out(T/128))</td></tr>
  <tr><td>Gaussiana / deslocamento / borda / compressão</td><td>15 / 41 px / 10 px / 0,22</td><td class="dim"><code>z = exp(-15 dx²)</code>; <code>dy = V(41z - 10) + AMP·z</code>; <code>1 - 0,22Vz</code></td></tr>
  <tr><td>Oscilação residual</td><td>1,8 px / 0,009 rad·ms⁻¹</td><td class="dim"><code>AMP = sen(0,009T)·1,8·K</code> (só pressionado)</td></tr>
  <tr><td>Rebote</td><td>25 rad/s, 6 s⁻¹, 720 ms</td><td class="dim"><code>V = K·cos(25S)·e^(-6S)</code>; K = out(max(hold, 65)/128)</td></tr>
  <tr><td>Cancelamento</td><td>160 ms (B) + 185 ms (C); janela final 185 ms</td><td class="dim"><code>V = K(1-out(R/160))</code>; <code>r = k(1-out(R/185))</code></td></tr>
  <tr><td>Tinta: pressão / retorno / atraso / cancelamento</td><td>255 ms / 92 ms / 80 ms + 305 ms / 185 ms</td><td class="dim">HTML C, <code>draw()</code> m===2 (r e edge)</td></tr>
  <tr><td>Fronteiras onduladas</td><td>6·sen(0,14y)+3·sen(0,43y)+11(0,5-y/h) / 6·sen(0,12y)+3·sen(0,54y)+...; base 36 px</td><td class="dim">idêntico ao HTML C</td></tr>
  <tr><td>Paleta alternativa</td><td>escuro: ouro [245,185,72] ↔ tinta [59,31,36]; claro: petróleo [27,83,82] ↔ creme [255,241,204]</td><td class="dim">limiares de luminância do HTML C (111/115 e 225/154)</td></tr>
</table>
<div class="note"><b>Como a superfície é deformada:</b> o shader (<code>assets/shaders/ui/elastic_button.gdshader</code>) aplica o warp inverso de B por pixel - sem malha, sem reconstruir geometria: como x não muda e a escala vertical e o deslocamento dependem só de x, cada pixel de saída mapeia para um único pixel de origem. A tinta de C é calculada no espaço da superfície não deformada (luminância do pixel capturado -> cor alternativa + recorte ondulado) e depois levada pelo warp, exatamente como recortar o sprite e deformá-lo depois. O overlay amostra uma <b>captura única</b> do botão completo (faixa, extrusão, sombra, texto, ícone) num <code>SubViewport</code> transparente com <code>UPDATE_ONCE</code> (depois <code>UPDATE_DISABLED</code>), feita na mesma densidade física e mesma fase/snap de pixel da tela viva; em repouso o botão real aparece e o overlay está oculto, e o controlador não processa nada. O texto e o ícone acompanham a curvatura local porque são parte da mesma textura; a cor em repouso é restaurada sem redesenhar o botão.</div>
<p class="sub"><b>Botões integrados</b> (toda a família de faixas do projeto): menu principal (Jornada, Infinito, Desafio diário, Retomar partida), pausa (Continuar, Recomeçar, Poderes, Ajustes, Sair para o menu), Deuses (Jogar com Rá / Selecionar), confirmar saída (ficar / sair), Conquistas (filtros + ver mais), Altar (Girar o altar), Ajustes (ações e perigosos), resultados e fases (Jogar de novo, Menu, Próxima fase, Tentar de novo, Continuar com anúncio), sub-telas da pausa (Voltar para pausa). <b>Fora do escopo</b> (mantidos como são, formas próprias): botões redondos de voltar, rodapé pictográfico, pausa da HUD, cartas/relíquias, medalhas e símbolos do tabuleiro, sliders, toggles e <code>OptionButton</code>, retratos e painéis.</p>
<ul>
  <li><b>Ação imediata:</b> o <code>pressed</code> nativo dispara na soltura; o rebote de 720 ms continua depois (Jornada abre a Jornada, Infinito inicia a partida, Poderes abre Poderes, Continuar retoma o jogo etc., comprovado em <code>test_elastic_ui.gd</code>).</li>
  <li><b>Cancelar:</b> arrastar para fora do retângulo do botão, soltar fora, rolar o <code>ScrollContainer</code>, desabilitar, perder foco ou remover a tela cancela suavemente (185 ms) sem confirmar a ação e sem deixar deformação residual.</li>
  <li><b>Scroll:</b> a roda sobre a faixa rola a lista sem iniciar deformação; um arrasto que sai do botão/corre a lista cancela a pressão (TESTE 11 no teste unitário e no teste de integração em Ajustes).</li>
  <li><b>Toques consecutivos:</b> um novo toque durante o rebote reinicia do repouso, sem cooldown e sem deformação acumulada (5 ciclos rápidos + 20 ciclos completos nos testes).</li>
  <li><b>Pausa:</b> <code>PROCESS_MODE_ALWAYS</code>, relógio em milissegundos reais; a animação continua com a árvore pausada e o botão do painel permanece funcional (TESTE 09).</li>
  <li><b>Desabilitado:</b> não inicia, não processa e preserva o visual original (TESTE 10).</li>
  <li><b>Desempenho:</b> em repouso zero processamento; durante a interação, um overlay e um shader de um quad, sem alocações nem nós novos por quadro; captura única por botão (pré-aquecida quando o botão entra na tela; <code>UPDATE_DISABLED</code> depois). Passos de tempo: 30, 60, 90 e 120 fps convergem para os mesmos valores.</li>
  <li><b>Acessibilidade:</b> com &ldquo;Reduzir movimento&rdquo; ligado, a faixa não deforma (mesma regra das demais animações de UI); a captura fica fora da árvore das telas.</li>
</ul>

<h2>7. Testes e regressão</h2>
<p class="sub">Todos os testes rodaram com <code>--fresh</code> (save de teste). Suítes novas: <code>test_elastic_button.gd</code> (fórmulas exatas do HTML em passos de tempo, estados, entradas, cancelamento, pausa, scroll, 30/60/90/120 fps, 20 ciclos) e <code>test_elastic_ui.gd</code> (telas reais, cliques reais, ação imediata, Ajustes dentro de <code>ScrollContainer</code>, pausa).</p>
<table>
  <tr><th>Suíte</th><th>Resultado</th></tr>
__TEST_ROWS__
</table>
<p class="sub"><code>test_text_layout</code> é um scanner de layout de texto que já estava vermelho antes desta entrega/por trabalho paralelo em textos (não toca nos arquivos deste sistema). Nenhuma suíte de lógica/UI regrediu; <code>test_ui_motion</code> voltou a 80 ok depois de as capturas saírem da subárvore das telas.</p>

<h2>8. Arquivos e estado do Git</h2>
<ul>
  <li><b>Novos:</b> <code>scripts/ui/elastic_button.gd</code>, <code>assets/shaders/ui/elastic_button.gdshader</code>, <code>tests/test_elastic_button.gd</code>, <code>tests/test_elastic_ui.gd</code>, <code>tests/probe_elastic_film.gd</code>, <code>tests/probe_elastic_pause_film.gd</code>, <code>tests/probe_elastic_video.gd</code>, <code>tools/art/html_buttons_ref.py</code>, <code>tools/art/make_elastic_review.py</code> e esta página.</li>
  <li><b>Modificados:</b> <code>scripts/ui/stone_ui.gd</code> (liga <code>Elastic.wire(b, kind)</code> em <code>StoneUi.button</code> e sai o antigo mola de escala inteira), <code>scripts/menu.gd</code> (liga ações/perigosos de Ajustes; remove um <code>ColorRect</code> morto em <code>_build_gods</code>), <code>scripts/ui/nilo.gd</code> (o ícone da faixa não balança 3 px sozinho), <code>docs/art-references.md</code> (§24).</li>
  <li><b>Não commitado / sem push</b> por instrução explícita. As alterações paralelas de outras sessões no mesmo checkout (pré-jogo, textos etc.) não foram tocadas.</li>
</ul>
<div class="note"><b>Limitações encontradas:</b> (1) o <code>Button</code> nativo só confirma dentro do próprio retângulo; o <code>hit()</code> do HTML perdoava +40 px abaixo da faixa, então a área válida aqui é o retângulo do botão (cancelar fora mantém o comportamento nativo). (2) A captura de um <code>SubViewport</code> transparente vem com alfa pré-multiplicado; o shader desfaz a pré-multiplicação. (3) As faixas claras têm estilo de hover nativo (<code>sand_hot</code>); após soltar com o ponteiro em cima, o botão fica no hover nativo (não é resíduo). (4) Em telas com muitos botões (Ajustes: 11 ações) cada botão tem sua captura pré-aquecida (uma renderização única e inativa depois); o custo é VRAM proporcional à densidade da tela. (5) &ldquo;Reduzir movimento&rdquo; desliga a deformação.</div>

<footer>Evidências: <code>docs/art-previews/elastic-buttons-2026-12-19/</code> (métricas em <code>metricas.json</code>, logs em <code>log_titulo.jsonl</code> / <code>log_pausa.jsonl</code>). O julgamento visual é do criador; nada aqui é declarado aprovado.</footer>
</div>
</body>
</html>
"""
html = html.replace("__VID_MENU__", vid_menu).replace("__VID_PAUSE__", vid_pause)
html = html.replace("__REF_HTML__", ref_html)
html = html.replace("__TEST_ROWS__", tr)
html = html.replace("__T0MAX__", str(t0["max_sum_rgb"])).replace("__T0GT12__", str(t0["px_gt12"]))
open(os.path.join(OUT, "index.html"), "w", encoding="utf-8", newline="\n").write(html)
print("review page written:", os.path.join(OUT, "index.html"))
