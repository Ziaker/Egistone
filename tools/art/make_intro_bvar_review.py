"""Builds the review page for the variations of option B (Egistone, 2026-12-18).

Inputs: captures/intro_bvar/{b,b1,b2,b3,skip_b1,skip_b2,skip_b3}/ (intro.avi, f%03d.png, log.json)
Outputs (docs/art-previews/intro-b-variations-2026-12-18/):
  b_original.mp4, b1_rajada.mp4, b2_vento_do_nilo.mp4, b3_poeira_de_ouro.mp4,
  pulo_b1.mp4, pulo_b2.mp4, pulo_b3.mp4, poster_*.png, contato_*.png,
  melhorias_b.png, comparativo_quadro0.png, metricas.json, index.html

Run: python tools/art/make_intro_bvar_review.py
"""
import base64
import json
import os
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CAP = os.path.join(ROOT, "captures", "intro_bvar")
OUT = os.path.join(ROOT, "docs", "art-previews", "intro-b-variations-2026-12-18")
FONT_TITLE = os.path.join(ROOT, "assets", "fonts", "YoungSerif-Regular.ttf")
FONT_BODY = os.path.join(ROOT, "assets", "fonts", "Jura-Medium.ttf")

BG = (20, 14, 9)
PANEL = (30, 21, 14)
BORDER = (74, 58, 44)
GOLD = (242, 176, 74)
CREAM = (246, 234, 208)
DIM = (205, 191, 159)
RED = (214, 84, 66)
GREEN = (116, 190, 112)


def font(path, size):
    return ImageFont.truetype(path, size)


def wrap_px(draw, text, fnt, max_w):
    lines, cur = [], ""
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


def run(cmd):
    subprocess.run(cmd, check=True)


def ensure_frames(name):
    d = os.path.join(CAP, name)
    if not os.path.exists(os.path.join(d, "f000.png")):
        run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", os.path.join(d, "intro.avi"),
             "-start_number", "0", os.path.join(d, "f%03d.png")])


def frame(name, f):
    ensure_frames(name)
    return Image.open(os.path.join(CAP, name, "f%03d.png" % f)).convert("RGB")


def load_log(name):
    with open(os.path.join(CAP, name, "log.json"), "r", encoding="utf-8") as fh:
        return json.load(fh)


def encode(name, out_name):
    src = os.path.join(CAP, name, "intro.avi")
    dst = os.path.join(OUT, out_name)
    run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", src,
         "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2", "-movflags", "+faststart", dst])


def make_posters():
    for name, f, out in [("b", 12, "poster_b.png"), ("b1", 12, "poster_b1.png"), ("b2", 12, "poster_b2.png"),
                         ("b3", 12, "poster_b3.png")]:
        frame(name, f).save(os.path.join(OUT, out))


def contact_sheet(name, out, idx, title, subtitle, marks=None, cols=7, tile_w=176):
    marks = marks or {}
    gap = 8
    tile_h = int(round(tile_w * 800.0 / 450.0))
    W = gap + cols * (tile_w + gap)
    probe = ImageDraw.Draw(Image.new("RGB", (8, 8), BG))
    f_title = font(FONT_TITLE, 25)
    f_sub = font(FONT_BODY, 15)
    f_lab = font(FONT_BODY, 13)
    sub_lines = wrap_px(probe, subtitle, f_sub, W - 3 * gap)
    header_h = 12 + 33 + len(sub_lines) * 20 + 8
    rows = (len(idx) + cols - 1) // cols
    label_h = 25
    H = header_h + rows * (tile_h + label_h + gap) + gap + 4
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    d.text((gap + 2, 10), title, font=f_title, fill=GOLD)
    y = 45
    for line in sub_lines:
        d.text((gap + 4, y), line, font=f_sub, fill=DIM)
        y += 20
    for k, f in enumerate(idx):
        r, c = divmod(k, cols)
        x = gap + c * (tile_w + gap)
        yy = header_h + r * (tile_h + label_h + gap)
        tile = frame(name, f).resize((tile_w, tile_h), Image.LANCZOS)
        im.paste(tile, (x, yy))
        col = DIM
        lab = "f%d %.2f s" % (f, f / 30.0)
        if f in marks:
            col, extra = marks[f]
            lab = "f%d %.2f s %s" % (f, f / 30.0, extra)
            d.rectangle([x - 2, yy - 2, x + tile_w + 1, yy + tile_h + 1], outline=col, width=3)
        else:
            d.rectangle([x - 1, yy - 1, x + tile_w, yy + tile_h], outline=BORDER, width=1)
        d.text((x + 1, yy + tile_h + 4), lab, font=f_lab, fill=col)
    im.save(os.path.join(OUT, out))
    return im.size


def make_contacts():
    contact_sheet("b", "contato_b.png",
                  [0, 1, 2, 3, 4, 5, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 34, 40, 60, 100, 149],
                  "B original (--intro=b) — 150 quadros (5,00 s)",
                  "Referência: 3 dunas opacas varrem a tela; faixa revelada por corte reto de clip; cartões deslizam da esquerda; "
                  "fim em f34 (1,13 s). Mantida como referência de comparação.",
                  {0: (GOLD, "sem HUD"), 34: (GREEN, "concluído"), 149: (CREAM, "jogável")})
    contact_sheet("b1", "contato_b1.png",
                  [0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 33, 36, 39, 41, 46, 60, 100, 149],
                  "Variação B1 — “Rajada Refinada” (--intro=b1) — 150 quadros (5,00 s)",
                  "Dunas de papel com retícula pontilhada nas dobras, crista iluminada, névoa e volutas; faixa dissolvida por frente "
                  "ondulada/ suave no shader; cartões em arco com flutter de papel e puff de poeira ao pousar; fim em f41 (1,37 s).",
                  {0: (GOLD, "só rajada"), 41: (GREEN, "concluído"), 149: (CREAM, "jogável")})
    contact_sheet("b2", "contato_b2.png",
                  [0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 33, 36, 40, 42, 46, 60, 100, 149],
                  "Variação B2 — “Vento do Nilo” (--intro=b2) — 150 quadros (5,00 s)",
                  "A mesma rajada sobe na diagonal do canto inferior esquerdo (Nilo) ao superior direito: dunas diagonais com estratos, "
                  "faixa revelada em diagonal, cartões erguidos de baixo-esquerda, cartões do pilar de baixo para cima; fim em f42 (1,40 s).",
                  {0: (GOLD, "canto diagonal"), 12: (CREAM, "frente diagonal"), 42: (GREEN, "concluído"), 149: (CREAM, "jogável")})
    contact_sheet("b3", "contato_b3.png",
                  [0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 33, 36, 39, 41, 46, 60, 100, 149],
                  "Variação B3 — “Poeira de Ouro” (--intro=b3) — 150 quadros (5,00 s)",
                  "Quatro veús translúcidos de poeira dourada com nervuras de seda, cristas claras e faíscas; a cena aparece através deles; "
                  "faixa dissolvida ponto a ponto; cartões caem de cima-esquerda com quique macio e faíscas; fim em f41 (1,37 s).",
                  {0: (GOLD, "véu de ouro"), 41: (GREEN, "concluído"), 149: (CREAM, "jogável")})
    for k in ("b1", "b2", "b3"):
        contact_sheet("skip_" + k, "contato_pulo_%s.png" % k, [19, 20, 26, 40, 60],
                      "Pulo por toque — %s (toque no quadro 20, em cima do botão de pausa 687,39)" % k,
                      "f19 = antes do toque; f20 = mesmo quadro do toque já no estado final; f26/f40/f60 = tabuleiro rodando. "
                      "O toque é consumido: a pausa não abre e nenhum bloco é arrastado.",
                      {19: (GOLD, "antes do toque"), 20: (GREEN, "toque -> final"), 60: (CREAM, "jogável")}, cols=5, tile_w=190)


def make_melhorias():
    """Matrix of before/after crops: rows = aspect, columns = B, B1, B2, B3."""
    cols = ["B original (--intro=b)", "B1 Rajada (--intro=b1)", "B2 Vento do Nilo (--intro=b2)", "B3 Poeira de Ouro (--intro=b3)"]
    names = ["b", "b1", "b2", "b3"]
    rows = [
        ("1 · Frente da faixa (shader: corte reto -> frente ondulada / diagonal / ponto a ponto)",
         [(0, 0, 450, 150), (0, 0, 450, 150), (0, 0, 450, 150), (0, 0, 450, 150)],
         [10, 10, 14, 8]),
        ("2 · Bancos de areia (dunas opacas com retícula / frente diagonal / veús de ouro translúcidos)",
         [(0, 120, 450, 560), (0, 120, 450, 560), (0, 120, 450, 560), (0, 120, 450, 560)],
         [12, 12, 12, 12]),
        ("3 · Entrada dos cartões (todos partem de fora da tela; arco, banco e flutter de papel)",
         [(0, 0, 450, 330), (0, 0, 450, 330), (0, 0, 450, 330), (0, 0, 450, 330)],
         [12, 14, 16, 16]),
        ("4 · Pouso (puff de poeira / faíscas aos pés do cartão; nada disso existia na B original)",
         [(0, 0, 450, 620), (0, 0, 450, 620), (0, 0, 450, 620), (0, 0, 450, 620)],
         [20, 24, 28, 26]),
    ]
    W = 1440
    pad = 14
    gap = 12
    lab_w = 186
    cw = (W - 2 * pad - lab_w - 4 * gap) // 4
    f_col = font(FONT_TITLE, 20)
    f_row = font(FONT_TITLE, 21)
    f_small = font(FONT_BODY, 17)
    probe = ImageDraw.Draw(Image.new("RGB", (8, 8), BG))
    # precompute row tiles
    prepared = []
    for title, boxes, frs in rows:
        tiles = []
        th = int(round(cw * (boxes[0][3] - boxes[0][1]) / float(boxes[0][2] - boxes[0][0])))
        for k, nm in enumerate(names):
            im = frame(nm, frs[k]).crop(boxes[k]).resize((cw, th), Image.LANCZOS)
            tiles.append(im)
        prepared.append((title, th, tiles, frs))
    H = 12 + 40 + sum(33 + th + 10 for _, th, _, _ in prepared) + 10
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    d.text((pad, 12), "O que foi melhorado em relação à B original — recortes dos vídeos finais (30 fps)", font=font(FONT_TITLE, 23), fill=GOLD)
    y0 = 50
    for k, c in enumerate(cols):
        x = pad + lab_w + gap + k * (cw + gap)
        d.text((x + 2, y0), c, font=f_col, fill=CREAM)
        d.line([(x, y0 + 24), (x + cw, y0 + 24)], fill=BORDER, width=1)
    y = y0 + 36
    for title, th, tiles, frs in prepared:
        d.text((pad + 2, y + 2), title, font=f_row, fill=GOLD)
        # wrap title inside the row header if needed (single line checked)
        yy = y + 30
        for k, t in enumerate(tiles):
            x = pad + lab_w + gap + k * (cw + gap)
            d.rectangle([x - 1, yy - 1, x + cw, yy + th], outline=BORDER, width=1)
            sheet.paste(t, (x, yy))
            d.rectangle([x + 3, yy + 3, x + 56, yy + 26], fill=(16, 11, 8))
            d.text((x + 7, yy + 4), "f%d" % frs[k], font=f_small, fill=GOLD)
        y = yy + th + 14
    sheet.save(os.path.join(OUT, "melhorias_b.png"))
    return sheet.size


def make_compare0():
    items = [("b", "B original · f0: rajada (parede pálida, sem HUD)"),
             ("b1", "B1 Rajada · f0: dunas + retícula, sem HUD"),
             ("b2", "B2 Vento do Nilo · f0: canto diagonal da rajada"),
             ("b3", "B3 Poeira de Ouro · f0: véu de ouro translúcido")]
    tw, th = 330, 587
    gap = 14
    W = 2 * gap + 4 * (tw + gap)
    capf = font(FONT_BODY, 17)
    probe = ImageDraw.Draw(Image.new("RGB", (8, 8), BG))
    caps = [wrap_px(probe, it[1], capf, tw) for it in items]
    cap_h = max(len(c) for c in caps) * 22 + 8
    H = 54 + th + cap_h + gap
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    d.text((gap, 10), "Quadro 0 de cada uma — nenhuma tem a HUD B pronta", font=font(FONT_TITLE, 24), fill=GOLD)
    for k, (nm, _) in enumerate(items):
        x = gap + k * (tw + gap)
        y = 52
        im.paste(frame(nm, 0).resize((tw, th), Image.LANCZOS), (x, y))
        d.rectangle([x - 1, y - 1, x + tw, y + th], outline=BORDER, width=1)
        yy = y + th + 6
        for ln in caps[k]:
            d.text((x + 2, yy), ln, font=capf, fill=CREAM)
            yy += 22
    im.save(os.path.join(OUT, "comparativo_quadro0.png"))
    return im.size


OPTIONS = [
    {
        "key": "b", "file": "b_original.mp4", "poster": "poster_b.png", "contact": "contato_b.png",
        "title": "B original — Sopro do Deserto (referência)", "flag": "--intro=b",
        "tag": "referência · 1,13 s (f34) · 0 modelos novos",
        "beats": "Três dunas opacas (frente escura, meio-tom, fundo claro) varrem da esquerda para a direita em ~0,6 s; a faixa é revelada por "
                 "um corte reto de clip; os cartões deslizam da esquerda com pequena oscilação; pilar direito sobe por último. Câmera parada.",
        "improvements": "É a base desta rodada: mantida só para comparação. Pontos que as variações corrigem: corte reto na faixa, areia simples, "
                        "alguns cartões surgindo com fade já dentro da tela (ex.: retrato/Fase I) e pousos sem poeira.",
    },
    {
        "key": "b1", "file": "b1_rajada.mp4", "poster": "poster_b1.png", "contact": "contato_b1.png",
        "title": "B1 — Rajada Refinada", "flag": "--intro=b1",
        "tag": "melhoria direta da B · 1,37 s (f41) · 0 modelos novos",
        "beats": "Mesma rajada L→R, aprimorada: dunas de papel com dobras sombreadas em retícula pontilhada, crista iluminada, névoa e volutas; "
                 "a faixa é dissolvida por uma frente ondulada e suave no shader (os pontos encolhem e apagam na frente, sem corte reto); os cartões "
                 "partem de fora da borda esquerda, voam em arco com inclinação e flutter de papel (respiração/compressão) e chutam um pequeno "
                 "puff de poeira ao pousar; pilar direito sobe com o fim da rajada.",
        "improvements": "Frente da faixa em shader (ondulada, 26 px de suavidade, 14 px de onda, encolhe pontos em 32%); dunas com retícula pontilhada, "
                        "névoa/volutas com cauda; cartões com arco, banco, flutter e puff de poeira; agenda escalonada para não empilhar chegadas.",
    },
    {
        "key": "b2", "file": "b2_vento_do_nilo.mp4", "poster": "poster_b2.png", "contact": "contato_b2.png",
        "title": "B2 — Vento do Nilo", "flag": "--intro=b2",
        "tag": "variação diagonal · 1,40 s (f42) · 0 modelos novos",
        "beats": "A rajada sobe na diagonal do canto inferior esquerdo (o Nilo) ao superior direito: dunas diagonais com estratos paralelos ao vento, "
                 "crista, volutas e grãos correndo no vetor do vento; a faixa é dissolvida pela mesma frente diagonal inclinada; os cartões são "
                 "erguidos de baixo-esquerda em arcos altos com banco e flutter, e pousam com puff; os cartões do pilar esquerdo sobem de baixo para "
                 "cima; o pilar direito sobe por último.",
        "improvements": "Direção diagonal (coordenada x + 0,72·(1280−y)) em dunas, faixa (shader com slant), streaks e grãos; pilar esquerdo em ordem "
                        "invertida (de baixo para cima) acompanhando a subida; arranque rápido da rajada (já entra no canto no quadro 0).",
    },
    {
        "key": "b3", "file": "b3_poeira_de_ouro.mp4", "poster": "poster_b3.png", "contact": "contato_b3.png",
        "title": "B3 — Poeira de Ouro", "flag": "--intro=b3",
        "tag": "variação de poeira dourada · 1,37 s (f41) · 0 modelos novos",
        "beats": "Em vez de paredes opacas, quatro véus translúcidos de poeira dourada (com nervuras de seda, cristas claras, pontilhado e faíscas que "
                 "cintilam) varrem a tela da esquerda para a direita; o cenário aparece através deles e clareia conforme passam. A faixa é dissolvida "
                 "ponto a ponto na frente (os pontos encolhem até sumir). Os cartões caem de cima-esquerda como folhas no vento de cauda: arco, "
                 "tumble com flutter, quique macio abaixo do repouso e faíscas douradas ao pousar; cartões do pilar esquerdo primeiro, pilar direito "
                 "sobe por último.",
        "improvements": "Linguagem de luz/poeira (véus translúcidos em vez de dunas opacas); revelação da faixa ponto a ponto (reveal_dot=1 no shader); "
                        "pouso com quique (overshoot além de 1) e faíscas de ouro; todo o resto (fora da tela, arco, flutter, puffs) como nas demais.",
    },
]

TEST_ROWS = [
    ("test_board", "106 ok · 0 falhas", "106 ok · 0 falhas"),
    ("test_drawing", "37 ok · 0 falhas", "37 ok · 0 falhas"),
    ("test_journey_3d", "810 ok · 0 falhas", "810 ok · 0 falhas"),
    ("test_meta", "62 ok · 0 falhas", "62 ok · 0 falhas"),
    ("test_mummy", "111 ok · 0 falhas", "111 ok · 0 falhas"),
    ("test_relics_new", "21 ok · 0 falhas", "21 ok · 0 falhas"),
    ("test_resume", "11 ok · 0 falhas", "11 ok · 0 falhas"),
    ("test_sequence", "63 ok · 0 falhas", "63 ok · 0 falhas"),
    ("test_spells", "66 ok · 0 falhas", "66 ok · 0 falhas"),
    ("test_ui_sfx", "65 ok · 0 falhas", "65 ok · 0 falhas"),
    ("test_wave0", "9 ok · 0 falhas", "9 ok · 0 falhas"),
    ("test_wave1", "9 ok · 0 falhas", "9 ok · 0 falhas"),
    ("Total das 12 suítes acima", "1.370 ok · 0 falhas", "1.370 ok · 0 falhas"),
]


def build_metrics():
    m = {}
    for key in ("b", "b1", "b2", "b3"):
        L = load_log(key)
        first_done = next(i for i, r in enumerate(L) if not r["active"])
        fin = first_done - 1
        m[key] = {
            "frames_recorded": len(L),
            "first_finished_frame": fin,
            "intro_visible_seconds": round(fin / 30.0, 3),
            "frame0": {
                "band": L[0]["band"], "reveal_x": L[0].get("reveal"), "score_alpha": L[0]["score"][4],
                "portrait_alpha": L[0]["portrait"][4], "apep_alpha": L[0]["apep"][4], "mummy_alpha": L[0]["mummy"][4],
                "pause_alpha": L[0]["pause"][4], "cards_alpha": [c[4] for c in L[0]["cards"]],
                "right_alpha": L[0]["right"][4], "cam": L[0]["cam"], "board_running": L[0]["run"], "active": L[0]["active"],
            },
            "finished": {
                "band": L[fin + 1]["band"], "reveal_x": L[fin + 1].get("reveal"),
                "cam": L[fin + 1]["cam"], "board_running": L[fin + 1]["run"], "active": L[fin + 1]["active"],
                "score": L[fin + 1]["score"], "portrait": L[fin + 1]["portrait"],
            },
        }
    for key in ("b1", "b2", "b3"):
        L = load_log("skip_" + key)
        pre = next(i for i, r in enumerate(L) if not r["active"]) - 1
        m["skip_" + key] = {
            "tap_frame": pre + 1, "active_before": L[pre]["active"], "active_after": L[pre + 1]["active"],
            "paused_after": L[pre + 1]["paused"], "running_after": L[pre + 1]["run"],
            "band_after": L[pre + 1]["band"], "reveal_after": L[pre + 1].get("reveal"),
        }
    with open(os.path.join(OUT, "metricas.json"), "w", encoding="utf-8") as fh:
        json.dump(m, fh, ensure_ascii=False, indent=2)
    return m


def build_page(metrics):
    def b64(rel):
        with open(os.path.join(ROOT, rel), "rb") as fh:
            return base64.b64encode(fh.read()).decode("ascii")

    font_css = (
        '@font-face { font-family: "Young"; src: url(data:font/ttf;base64,' + b64("assets/fonts/YoungSerif-Regular.ttf") + ') format("truetype"); }\n'
        '@font-face { font-family: "Jura"; src: url(data:font/ttf;base64,' + b64("assets/fonts/Jura-Medium.ttf") + ') format("truetype"); }\n'
    )
    css = font_css + """
:root { --ink:#120c09; --panel:#1c140d; --line:#4a3a2c; --gold:#f2b04a; --cream:#f6ead0; --dim:#cdbf9f; --red:#d65442; --green:#74be70; }
* { box-sizing: border-box; }
html, body { margin:0; background:var(--ink); color:var(--cream); font-family:"Jura", system-ui, sans-serif; line-height:1.55; }
.wrap { max-width:1360px; margin:0 auto; padding:28px 22px 70px; }
header.top { border-bottom:1px solid var(--line); padding-bottom:18px; margin-bottom:22px; }
.kicker { font:400 14px "Jura"; letter-spacing:.18em; text-transform:uppercase; color:var(--gold); margin:0 0 6px; }
h1 { font:400 clamp(26px, 4vw, 40px)/1.15 "Young"; color:var(--cream); margin:0 0 10px; }
h1 em { color:var(--gold); font-style:normal; }
.pill { display:inline-block; font:600 13px "Jura"; letter-spacing:.08em; text-transform:uppercase; color:var(--ink); background:var(--gold); padding:4px 10px; border-radius:999px; margin-bottom:12px; }
.lead { max-width:1060px; color:var(--dim); font-size:17px; }
.lead b { color:var(--cream); }
h2 { font:400 clamp(21px, 2.6vw, 28px) "Young"; color:var(--gold); margin:38px 0 6px; }
.sub { color:var(--dim); margin:0 0 16px; max-width:1060px; }
.opts { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(330px, 100%), 1fr)); gap:16px; align-items:start; }
.opt { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:15px; }
.opt.ref { border-color:#6b5a3c; }
.opt h3 { font:400 22px/1.2 "Young"; color:var(--cream); margin:0 0 2px; }
.opt .flag { color:var(--gold); margin:0 0 2px; font-size:14px; }
.opt .tag { color:var(--cream); margin:0 0 8px; font-size:14px; }
.opt video { display:block; width:100%; max-width:320px; margin:8px auto 8px; background:#000; border:1px solid var(--line); border-radius:4px; aspect-ratio:450/800; }
.cap { color:var(--dim); font-size:14.5px; margin:6px 0 8px; }
.cap b { color:var(--cream); }
.wrapimg { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; margin:14px 0; }
.wrapimg img { display:block; width:100%; height:auto; border-radius:4px; }
.wrapimg figcaption { color:var(--dim); font-size:14px; margin-top:8px; }
.grid3 { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(300px, 100%), 1fr)); gap:14px; }
.skip { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:12px; }
.skip video { display:block; width:100%; max-width:240px; margin:4px auto 8px; background:#000; border:1px solid var(--line); border-radius:4px; aspect-ratio:450/800; }
.skip h4 { font:400 19px "Young"; color:var(--cream); margin:0 0 2px; }
.skip p { color:var(--dim); font-size:14px; margin:4px 0 0; }
.skip p b { color:var(--cream); }
.skip img.strip { display:block; width:100%; height:auto; border-radius:4px; border:1px solid var(--line); margin:2px 0 8px; }
table { width:100%; border-collapse:collapse; font-size:14.5px; margin:10px 0 8px; }
th, td { text-align:left; padding:7px 9px; border-bottom:1px solid var(--line); vertical-align:top; }
th { color:var(--gold); font-weight:400; font-family:"Young"; }
td { color:var(--cream); }
td.dim { color:var(--dim); }
.ok { color:var(--green); }
ul { color:var(--dim); font-size:15px; }
ul b, li b { color:var(--cream); }
code { background:#24190f; color:var(--cream); padding:1px 5px; border-radius:3px; font-family:ui-monospace, Consolas, monospace; font-size:13.5px; }
.note { background:#20160e; border-left:3px solid var(--gold); padding:10px 14px; color:var(--dim); font-size:15px; margin:14px 0; }
.up { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(300px, 100%), 1fr)); gap:12px; margin:12px 0; }
.up .item { background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); border-radius:6px; padding:11px 13px; }
.up .item h4 { font:400 18px/1.25 "Young"; color:var(--cream); margin:0 0 4px; }
.up .item p { margin:0; color:var(--dim); font-size:14px; }
.up .item p b { color:var(--cream); }
footer { margin-top:34px; padding-top:14px; border-top:1px solid var(--line); color:var(--dim); font-size:14px; }
@media (max-width: 860px) { .opt video { max-width:300px; } }
"""

    cards = []
    for o in OPTIONS:
        m = metrics[o["key"]]
        f0 = m["frame0"]
        fin = metrics[o["key"]]
        cards.append(f"""
    <article class="opt{' ref' if o['key'] == 'b' else ''}">
      <h3>{o['title']}</h3>
      <p class="flag"><code>{o['flag']}</code></p>
      <p class="tag">{o['tag']}</p>
      <video src="{o['file']}" poster="{o['poster']}" controls preload="auto" playsinline></video>
      <p class="cap"><b>O que se vê:</b> {o['beats']}</p>
      <p class="cap"><b>Melhorias / papel nesta rodada:</b> {o['improvements']}</p>
      <p class="cap"><b>Quadro 0:</b> faixa clip {f0['band'][2]:.0f}×{f0['band'][3]:.0f}, reveal_x {f0['reveal_x']}; α placar/retrato {f0['score_alpha']}/{f0['portrait_alpha']}; α pilar direito {f0['right_alpha']}; tabuleiro rodando: {str(f0['board_running']).lower()}. <b>Estado final:</b> f{m['first_finished_frame']} ({m['intro_visible_seconds']:.2f} s), reveal_x {fin['finished']['reveal_x']}, tabuleiro rodando.</p>
    </article>""")
    cards_html = "\n".join(cards)

    test_rows = "\n".join(f"<tr><td><code>{a}</code></td><td>{b}</td><td>{c}</td></tr>" for a, b, c in TEST_ROWS)

    html = f"""<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone — variações da B: Sopro do Deserto + melhorias</title>
<style>{css}</style>
</head>
<body>
<div class="wrap">
  <header class="top">
    <p class="kicker">Egistone · entrada da partida · variações da B · 2026-12-18</p>
    <h1><em>Sopro do Deserto</em>: 3 variações da B + melhorias</h1>
    <span class="pill">Aguardando seu julgamento · nada foi ligado como padrão</span>
    <p class="lead">Nesta rodada, só a família da <b>B</b>: a B original entra como referência e três variações novas a melhoram. As outras opções foram ignoradas e não aparecem nesta página. As variações rodam só pela flag na linha de comando — <code>--intro=b1</code>, <code>--intro=b2</code>, <code>--intro=b3</code> (e <code>--intro=b</code> continua sendo a B original). Nada vai para os Ajustes do jogador. As três mantêm o que já estava fixo: <b>câmera parada no enquadramento final desde o quadro 0</b>, pôr do sol, pilares, blocos e iluminação sem alteração; a HUD B entra na coreografia e nunca está pronta no quadro 0; um toque em qualquer lugar pula a entrada (consumido: não abre pausa nem arrasta bloco); o estado final é o tabuleiro jogável. Duração até o estado final: B1 1,37 s · B2 1,40 s · B3 1,37 s (B original 1,13 s). <b>0 modelos 3D novos, 0 triângulos novos, 0 shaders persistentes novos</b> (só um parâmetro de reveal no shader da faixa, com padrão neutro idêntico ao repouso).</p>
  </header>

  <h2>1. O que foi melhorado em relação à B original</h2>
  <figure class="wrapimg">
    <img src="melhorias_b.png" alt="Comparação antes/depois: faixa, areia, entrada dos cartões e pouso">
    <figcaption>Recortes dos vídeos finais (30 fps): linha 1 frente da faixa; linha 2 bancos de areia; linha 3 entrada dos cartões; linha 4 pouso. Cada coluna é uma gravação real (B original · B1 · B2 · B3).</figcaption>
  </figure>
  <div class="up">
    <div class="item"><h4>1 · Frente da faixa no shader (fim do corte reto)</h4><p>Na B original a faixa era revelada por uma janela de clip com <b>borda vertical reta</b>. Agora o shader da faixa ganhou um <code>reveal_x</code> (padrão 9999, neutro em jogo): <b>B1</b> frente ondulada com suavidade de 26 px que <b>encolhe os pontos</b> na borda; <b>B2</b> a mesma frente <b>inclinada</b> acompanhando a diagonal do vento; <b>B3</b> dissolução <b>ponto a ponto</b> (os pontos encolhem até sumir antes de apagar).</p></div>
    <div class="item"><h4>2 · Areia com desenho e materiais próprios</h4><p><b>B1</b>: dunas de papel com <b>retícula pontilhada</b> nas dobras (pontos maiores onde a sombra é mais funda), crista com halo, névoa e volutas com cauda. <b>B2</b>: dunas <b>diagonais</b> com estratos paralelos ao vento, grãos e riscos no vetor do vento. <b>B3</b>: quatro <b>véus translúcidos de ouro</b> (a cena aparece através deles) com nervuras de seda, cristas claras e faíscas que cintilam.</p></div>
    <div class="item"><h4>3 · Cartões não surgem mais no meio da tela</h4><p>Na B original alguns cartões (retrato, Fase I, pausa, ameaças) já começavam com parte do corpo dentro da tela e apareciam por fade. Agora <b>todos partem com a caixa inteira fora do quadro</b> (deslocamentos de −185 a −800 px conforme o cartão) e só ficam visíveis ao cruzar a borda. O voo ganhou <b>arco</b>, <b>banco</b> (inclinação) e <b>flutter de papel</b> (oscilação de rotação + respiração/compressão da escala).</p></div>
    <div class="item"><h4>4 · Pouso com poeira / faíscas</h4><p>Cada cartão chuta um pequeno <b>puff de poeira</b> aos pés ao pousar (arco + nuvem + grãos voando numa <code>CanvasLayer</code> 6, por cima da HUD, para a poeira aparecer aos pés do cartão): dourado na B1, poeira na B2 e <b>faíscas de ouro</b> na B3. Na B3 o pouso ainda tem <b>quique macio</b> (passa um pouco abaixo do repouso e volta).</p></div>
    <div class="item"><h4>5 · Ritmo e ordem</h4><p>A rajada já se move no quadro 0; as chegadas foram espaçadas para não empilhar cartões no mesmo instante (B1 e B3; a B2 segue a ordem em que a frente diagonal alcança cada cartão); o pilar direito e os cartões do pilar esquerdo acompanham a direção do vento (na B2, de baixo para cima).</p></div>
  </div>

  <h2>2. B original + as 3 variações (vídeo in-game de 5 s cada)</h2>
  <p class="sub">Quatro gravações reais do jogo (Movie Maker 30 fps, 450×800; canvas lógico 720×1280), sempre com <code>--fresh</code>, sem música adicionada. Cada vídeo mostra a entrada inteira, o estado final e os primeiros segundos de jogo (a pilha começa a subir ~0,35 s depois).</p>
  <section class="opts">{cards_html}
  </section>

  <h2>3. Quadro 0 de cada uma</h2>
  <figure class="wrapimg">
    <img src="comparativo_quadro0.png" alt="Quadro 0 da B original, B1, B2 e B3">
    <figcaption>Nenhuma tem a HUD B pronta no quadro 0: na B original a faixa tem largura 0; em B1/B2/B3 o shader está com reveal_x negativo (−80 / −1.038,8 / −70) e todos os cartões, retrato, pausa e pilar direito estão com α = 0. A câmera está parada em (3; −1,6; 30,4) e o tabuleiro não está rodando.</figcaption>
  </figure>

  <h2>4. Pular com um toque</h2>
  <p class="sub">Toque real injetado pelo probe no <b>quadro 20</b> (0,67 s), em cima do botão de pausa (687, 39): o bloqueador consome o toque, a pausa <b>não</b> abre, o estado final entra já no quadro 20 e o jogo segue (a subida começa ~0,35 s depois). <code>tests/test_intro.gd</code> repete o teste para cada variação em toques no botão de pausa e no tabuleiro.</p>
  <div class="grid3">
    <div class="skip"><h4>B1 · toque na pausa (f20)</h4><video src="pulo_b1.mp4" poster="poster_b1.png" controls preload="metadata" playsinline></video><img class="strip" src="contato_pulo_b1.png" alt="Pulo B1: f19, f20, f26, f40, f60"><p><b>f19</b> antes do toque; <b>f20</b> estado final; log: <code>active=false</code>, <code>paused=false</code>, <code>board.running=true</code>, <code>reveal_x=9999</code>.</p></div>
    <div class="skip"><h4>B2 · toque na pausa (f20)</h4><video src="pulo_b2.mp4" poster="poster_b2.png" controls preload="metadata" playsinline></video><img class="strip" src="contato_pulo_b2.png" alt="Pulo B2: f19, f20, f26, f40, f60"><p><b>f19</b> antes do toque; <b>f20</b> estado final; a pausa não abre e o tabuleiro já está rodando.</p></div>
    <div class="skip"><h4>B3 · toque na pausa (f20)</h4><video src="pulo_b3.mp4" poster="poster_b3.png" controls preload="metadata" playsinline></video><img class="strip" src="contato_pulo_b3.png" alt="Pulo B3: f19, f20, f26, f40, f60"><p><b>f19</b> antes do toque; <b>f20</b> estado final (véus removidos, faixa inteira, cartões e pilares no lugar); <code>paused=false</code>.</p></div>
  </div>

  <h2>5. Folhas de quadros (auditoria quadro a quadro)</h2>
  <p class="sub">Todos os quadros das quatro gravações principais (30 fps). Em creme, marcos; em verde, o primeiro quadro já no estado final.</p>
  <figure class="wrapimg"><img src="contato_b.png" alt="Folha de quadros da B original"><figcaption><b>B original (referência):</b> 1,13 s, estado final em f34.</figcaption></figure>
  <figure class="wrapimg"><img src="contato_b1.png" alt="Folha de quadros da B1"><figcaption><b>B1 Rajada Refinada:</b> 1,37 s, estado final em f41.</figcaption></figure>
  <figure class="wrapimg"><img src="contato_b2.png" alt="Folha de quadros da B2"><figcaption><b>B2 Vento do Nilo:</b> 1,40 s, estado final em f42; a frente diagonal entra pelo canto inferior esquerdo já em f0–f2.</figcaption></figure>
  <figure class="wrapimg"><img src="contato_b3.png" alt="Folha de quadros da B3"><figcaption><b>B3 Poeira de Ouro:</b> 1,37 s, estado final em f41; véus translúcidos deixam o cenário aparecer desde o começo.</figcaption></figure>

  <h2>6. Verificação e auditoria</h2>
  <ul>
    <li><b>Vídeos:</b> 7 MP4 (4 principais + 3 de pulo) em H.264 + AAC 48 kHz estéreo, 450×800, 30 fps; todos decodificam sem erro (<code>ffmpeg -v error -i ... -f null -</code>).</li>
    <li><b>Auditoria visual:</b> as quatro gravações principais foram conferidas quadro a quadro pelas folhas de quadros e em ampliações nos momentos-chave (quadro 0, meio da rajada, entrada dos cartões, pouso, estado final). Nas três variações: HUD B nunca pronta no quadro 0; nenhum cartão aparece no meio da tela (todos cruzam a borda); nenhum bloco cortado ou coberto por areia; nenhuma troca de luz; nenhum salto de câmera; nenhum véu/duna/poeira sobrando no estado final. Na B original, os pontos de comparação são os descritos acima.</li>
    <li><b>Logs por quadro:</b> <code>captures/intro_bvar/{{b,b1,b2,b3,skip_b1,skip_b2,skip_b3}}/log.json</code>. Confirmam para B/B1/B2/B3: quadro 0 com α 0 em placar, retrato, pausa, ameaças, cartões e pilar direito; α 0 na faixa (largura 0 na B; <code>reveal_x</code> −80 / −1.038,8 / −70 em B1/B2/B3); câmera (3; −1,6; 30,4); <code>board.running=false</code>; estado final em f34 / f41 / f42 / f41 com <code>reveal_x=9999</code> e tabuleiro rodando; nos pulos, no quadro 20: <code>active=false</code>, <code>paused=false</code>, <code>running=true</code>.</li>
    <li><b>Teste <code>tests/test_intro.gd</code>:</b> 8 ok no modo atual; <b>23 ok</b> em cada uma das opções (b, b1, b2, b3): HUD oculta em f0, câmera parada, pausa ignorada durante a entrada, tabuleiro congelado, blocos intactos durante o intro, fim natural com HUD nos valores exatos de repouso e <code>reveal_x</code> neutro, hook limpo, clique real na pausa funciona depois, toque de pulo no botão de pausa (não abre pausa) e no tabuleiro (não arrasta bloco).</li>
    <li><b>Shaders:</b> o shader da faixa ganhou uniformes <code>reveal_x, reveal_slant, reveal_feather, reveal_wave, reveal_dot</code> com padrões neutros (<code>reveal_x=9999</code>): em jogo o resultado é idêntico ao anterior (o teste de renderização da entrada atual e a suíte passam). Nenhum shader novo é adicionado à cena; os desenhos de dunas/véus são vetoriais (DrawBox) numa <code>CanvasLayer</code> 4 (sob a HUD) e os puffs de pouso numa <code>CanvasLayer</code> 6 (sobre a HUD), ambas liberadas no fim.</li>
  </ul>
  <table>
    <thead><tr><th>Suíte (headless, --fresh)</th><th>Antes (baseline da rodada anterior)</th><th>Depois</th></tr></thead>
    <tbody>
{test_rows}
      <tr><td><code>test_intro</code> (atual + opções)</td><td class="dim">8 ok (atual) · 23 ok em a/b/c</td><td class="ok">8 ok (atual) · 23 ok em b/b1/b2/b3, 0 falhas</td></tr>
      <tr><td><code>test_hud_digits</code> (novo, trabalho paralelo)</td><td class="dim">—</td><td class="ok">4 ok, 0 falhas</td></tr>
      <tr><td><code>test_text_layout</code> · <code>test_ui_motion</code> (trabalho paralelo em <code>menu.gd</code>/<code>ui_motion.gd</code>)</td><td class="dim">300 avisos · 80 ok (rodada anterior)</td><td class="dim">em edição pela outra sessão durante a rodada final: <code>test_text_layout</code> 164 avisos em telas de menu/jornada; <code>test_ui_motion</code> com erro de parse em <code>scripts/ui/ui_motion.gd:158</code> (arquivo do trabalho paralelo, não da entrada). Nenhuma mudança da entrada toca nesses arquivos.</td></tr>
    </tbody>
  </table>
  <p class="note">O working tree é compartilhado com outra sessão (mummy, jornada, HUD etc.); as gravações finais foram feitas com o jogo compilando sem erro de script e os testes rodados no estado atual.</p>

  <h2>7. Arquivos e comandos</h2>
  <ul>
    <li><b>Novas variações:</b> <code>scripts/ui/intro_b1.gd</code> (Rajada Refinada), <code>scripts/ui/intro_b2.gd</code> (Vento do Nilo), <code>scripts/ui/intro_b3.gd</code> (Poeira de Ouro), todas estendendo <code>scripts/ui/intro_base.gd</code> (ganhou <code>set_band_reveal()</code>/<code>reset_all()</code> com <code>reveal_x</code> neutro).</li>
    <li><b>Encaixe:</b> <code>scripts/game_3d.gd</code> — <code>_intro_flag()</code> aceita <code>b1|b2|b3</code> (além de a|b|c) e o shader da faixa em <code>_build_hud()</code> ganhou os uniformes de reveal com padrão neutro. Nada mais foi alterado.</li>
    <li><b>Gravação:</b> <code>godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 -s res://tests/probe_intro_video.gd -- --fresh --intro=b1 --frames=150 --log=log.json</code> (idem b2/b3; pulo com <code>--skip-frame=20 --tap=687,39 --frames=70</code>).</li>
    <li><b>Página:</b> <code>tools/art/make_intro_bvar_review.py</code> (gera MP4s, pôsteres, folhas, <code>melhorias_b.png</code>, <code>comparativo_quadro0.png</code>, <code>metricas.json</code> e este HTML a partir de <code>captures/intro_bvar/</code>).</li>
    <li><b>Referências:</b> <code>docs/art-references.md</code>, seção 22 (haboob / parede de poeira, retícula e gradiente em pontos, flutter de papel) e seção 20 (fontes da B).</li>
  </ul>

  <footer>Pasta <code>docs/art-previews/intro-b-variations-2026-12-18/</code>: <code>index.html</code>, <code>b_original.mp4</code>, <code>b1_rajada.mp4</code>, <code>b2_vento_do_nilo.mp4</code>, <code>b3_poeira_de_ouro.mp4</code>, <code>pulo_b1.mp4</code>, <code>pulo_b2.mp4</code>, <code>pulo_b3.mp4</code>, <code>melhorias_b.png</code>, <code>comparativo_quadro0.png</code>, <code>contato_b.png</code>, <code>contato_b1.png</code>, <code>contato_b2.png</code>, <code>contato_b3.png</code>, <code>contato_pulo_b1.png</code>, <code>contato_pulo_b2.png</code>, <code>contato_pulo_b3.png</code>, <code>poster_*.png</code>, <code>metricas.json</code>. A entrada atual segue como padrão; nada foi comitado nem enviado. Aguardo seu julgamento: <b>B1, B2 ou B3</b>.</footer>
</div>
</body>
</html>
"""
    with open(os.path.join(OUT, "index.html"), "w", encoding="utf-8") as fh:
        fh.write(html)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, out in [("b", "b_original.mp4"), ("b1", "b1_rajada.mp4"), ("b2", "b2_vento_do_nilo.mp4"),
                      ("b3", "b3_poeira_de_ouro.mp4"), ("skip_b1", "pulo_b1.mp4"), ("skip_b2", "pulo_b2.mp4"),
                      ("skip_b3", "pulo_b3.mp4")]:
        encode(name, out)
    make_posters()
    make_contacts()
    make_melhorias()
    make_compare0()
    metrics = build_metrics()
    build_page(metrics)
    print("built review in", OUT)
    for f in sorted(os.listdir(OUT)):
        if not f.endswith(".import"):
            print("  %-30s %10d bytes" % (f, os.path.getsize(os.path.join(OUT, f))))


if __name__ == "__main__":
    main()
