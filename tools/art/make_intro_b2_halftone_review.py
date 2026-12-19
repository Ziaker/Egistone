"""Builds the review page for the B2 revision with more halftone (Egistone, 2026-12-18).

Inputs: captures/intro_b2h/{old,new,skip}/ (intro.avi, f%03d.png, log.json)
Outputs (docs/art-previews/intro-b2-halftone-2026-12-18/):
  b2_antes.mp4, b2_halftone.mp4, pulo_b2.mp4, poster_*.png, contato_*.png,
  comparativo_antes_depois.png, detalhe_halftone.png, metricas.json, index.html

Run: python tools/art/make_intro_b2_halftone_review.py
"""
import base64
import json
import os
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CAP = os.path.join(ROOT, "captures", "intro_b2h")
OUT = os.path.join(ROOT, "docs", "art-previews", "intro-b2-halftone-2026-12-18")
FONT_TITLE = os.path.join(ROOT, "assets", "fonts", "YoungSerif-Regular.ttf")
FONT_BODY = os.path.join(ROOT, "assets", "fonts", "Jura-Medium.ttf")

BG = (20, 14, 9)
PANEL = (30, 21, 14)
BORDER = (74, 58, 44)
GOLD = (242, 176, 74)
CREAM = (246, 234, 208)
DIM = (205, 191, 159)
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


def src_path(name, fname):
    return os.path.join(CAP, name, fname)


def frame(name, f):
    return Image.open(src_path(name, "f%03d.png" % f)).convert("RGB")


def load_log(name):
    with open(src_path(name, "log.json"), "r", encoding="utf-8") as fh:
        return json.load(fh)


def encode(name, out_name):
    dst = os.path.join(OUT, out_name)
    run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", src_path(name, "intro.avi"),
         "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2", "-movflags", "+faststart", dst])


def make_posters():
    frame("old", 12).save(os.path.join(OUT, "poster_antes.png"))
    frame("new", 10).save(os.path.join(OUT, "poster_halftone.png"))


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
        im.paste(frame(name, f).resize((tile_w, tile_h), Image.LANCZOS), (x, yy))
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
    idx = [0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 33, 36, 40, 42, 46, 60, 100, 149]
    contact_sheet("old", "contato_antes.png", idx,
                  "B2 anterior (vetorial) — 150 quadros (5,00 s)",
                  "Referência do B2 da rodada anterior: dunas diagonais em faixas de tom + stipple esparso; faixa com "
                  "revelação pontilhada parcial; fim em f42 (1,40 s).",
                  {0: (GOLD, "faixas lisas"), 42: (GREEN, "concluído"), 149: (CREAM, "jogável")})
    contact_sheet("new", "contato_halftone.png", idx,
                  "B2 com halftone (--intro=b2) — 150 quadros (5,00 s)",
                  "Mesma coreografia diagonal (vento do canto inferior esquerdo ao superior direito), agora com os três bancos de "
                  "areia desenhados em retícula AM a 45° no shader (pontos crescem com a sombra e somem na crista iluminada) e a faixa "
                  "dissolvida ponto a ponto na mesma frente diagonal. Fim em f42 (1,40 s).",
                  {0: (GOLD, "retícula diagonal"), 8: (CREAM, "bancos em halftone"), 42: (GREEN, "concluído"), 149: (CREAM, "jogável")})
    contact_sheet("skip", "contato_pulo_b2.png", [19, 20, 26, 40, 60],
                  "Pulo por toque — B2 halftone (toque no quadro 20, em cima do botão de pausa 687,39)",
                  "f19 = antes do toque; f20 = mesmo quadro do toque já no estado final; f26/f40/f60 = tabuleiro rodando. "
                  "O toque é consumido (a pausa não abre, nenhum bloco é arrastado).",
                  {19: (GOLD, "antes do toque"), 20: (GREEN, "toque -> final"), 60: (CREAM, "jogável")}, cols=5, tile_w=190)


def make_compare():
    """Old vs new, four frames: full frames in a 4x2 grid."""
    cols = [(0, "f0 — quadro 0"), (8, "f8 — bancos em jogo"), (14, "f14 — faixa + cartões"), (20, "f20 — pouso")]
    gap = 12
    lab_w = 212
    W = 1440
    tw = (W - 2 * gap - lab_w - 4 * gap) // 4
    th = int(round(tw * 800.0 / 450.0))
    f_col = font(FONT_TITLE, 18)
    f_row = font(FONT_TITLE, 19)
    probe = ImageDraw.Draw(Image.new("RGB", (8, 8), BG))
    H = 52 + 28 + 2 * (th + 34) + 14
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    d.text((gap, 10), "B2 antes (vetorial) x B2 com halftone — quadros das gravações finais (30 fps)", font=font(FONT_TITLE, 23), fill=GOLD)
    for k, (_, lab) in enumerate(cols):
        x = gap + lab_w + gap + k * (tw + gap)
        d.text((x + 2, 48), lab, font=f_col, fill=CREAM)
    rows = [("old", "B2 anterior (vetorial)"), ("new", "B2 com halftone (novo)")]
    y = 78
    for nm, title in rows:
        tl = wrap_px(probe, title, f_row, lab_w - 8)
        ty = y + th // 2 - len(tl) * 13
        for ln in tl:
            d.text((gap + 2, ty), ln, font=f_row, fill=GOLD)
            ty += 26
        for k, (f, _) in enumerate(cols):
            x = gap + lab_w + gap + k * (tw + gap)
            im.paste(frame(nm, f).resize((tw, th), Image.LANCZOS), (x, y))
            d.rectangle([x - 1, y - 1, x + tw, y + th], outline=BORDER, width=1)
            d.rectangle([x + 3, y + 3, x + 156, y + 27], fill=(16, 11, 8))
            d.text((x + 8, y + 4), ("antes · f%d" if nm == "old" else "halftone · f%d") % f, font=font(FONT_BODY, 16), fill=GOLD)
        y += th + 34
    im.save(os.path.join(OUT, "comparativo_antes_depois.png"))
    return im.size


def make_detail():
    """Detail crops: dune bank halftone (f8) and band dot-dissolve front (f14)."""
    W = 1440
    pad = 14
    gap = 14
    cw = (W - 2 * pad - gap) // 2
    f_cap = font(FONT_BODY, 17)
    f_head = font(FONT_TITLE, 20)
    probe = ImageDraw.Draw(Image.new("RGB", (8, 8), BG))
    specs = [
        ("1 · Banco de areia (recorte de f8, 0–450 × 150–610)", (0, 150, 450, 610), 8),
        ("2 · Frente diagonal + faixa (recorte de f14, 0–450 × 0–230)", (0, 0, 450, 230), 14),
    ]
    blocks = []
    for title, box, f in specs:
        th = int(round(cw * (box[3] - box[1]) / float(box[2] - box[0])))
        cap_lines = wrap_px(probe, title, f_head, W - 2 * pad)
        H = 8 + len(cap_lines) * 26 + th + 26 + 14
        b = Image.new("RGB", (W, H), PANEL)
        dd = ImageDraw.Draw(b)
        dd.rectangle([0, 0, W - 1, H - 1], outline=BORDER, width=1)
        yy = 8
        for ln in cap_lines:
            dd.text((pad, yy), ln, font=f_head, fill=GOLD)
            yy += 26
        for k, (nm, lab) in enumerate([("old", "antes (vetorial)"), ("new", "halftone (novo)")]):
            x = pad + k * (cw + gap)
            img = frame(nm, f).crop(box).resize((cw, th), Image.LANCZOS)
            b.paste(img, (x, yy))
            dd.rectangle([x - 1, yy - 1, x + cw, yy + th], outline=BORDER, width=1)
            dd.rectangle([x + 4, yy + 4, x + 190, yy + 30], fill=(16, 11, 8))
            dd.text((x + 10, yy + 6), lab, font=f_cap, fill=GOLD)
        blocks.append(b)
    H = pad + sum(b.size[1] + gap for b in blocks) + 4
    sheet = Image.new("RGB", (W, H), BG)
    y = pad
    for b in blocks:
        sheet.paste(b, (0, y))
        y += b.size[1] + gap
    sheet.save(os.path.join(OUT, "detalhe_halftone.png"))
    return sheet.size


def build_metrics():
    m = {}
    for key, nm in (("antes", "old"), ("halftone", "new"), ("pulo", "skip")):
        L = load_log(nm)
        first_done = next((i for i, r in enumerate(L) if not r["active"]), None)
        rec = {
            "frames": len(L),
            "active": L[0]["active"],
            "frame0": {
                "band": L[0]["band"], "reveal_x": L[0].get("reveal"), "score_alpha": L[0]["score"][4],
                "portrait_alpha": L[0]["portrait"][4], "right_alpha": L[0]["right"][4],
                "cards_alpha": [c[4] for c in L[0]["cards"]], "cam": L[0]["cam"], "board_running": L[0]["run"],
            },
            "first_inactive_log_idx": first_done,
        }
        if first_done is not None and nm != "skip":
            fin = first_done - 1
            rec["first_finished_frame"] = fin
            rec["intro_visible_seconds"] = round(fin / 30.0, 3)
            rec["finished"] = {
                "reveal_x": L[fin + 1].get("reveal"), "band": L[fin + 1]["band"], "cam": L[fin + 1]["cam"],
                "board_running": L[fin + 1]["run"], "active": L[fin + 1]["active"],
                "score": L[fin + 1]["score"], "portrait": L[fin + 1]["portrait"],
                "right": L[fin + 1]["right"],
            }
        else:
            rec["after_tap"] = {
                "frame": 20, "active": L[20]["active"], "paused": L[20]["paused"], "board_running": L[20]["run"],
                "band": L[20]["band"], "reveal_x": L[20].get("reveal"),
            }
        m[key] = rec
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
:root { --ink:#120c09; --panel:#1c140d; --line:#4a3a2c; --gold:#f2b04a; --cream:#f6ead0; --dim:#cdbf9f; --green:#74be70; }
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
.grid2 { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(330px, 100%), 1fr)); gap:16px; align-items:start; }
.card { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:15px; }
.card.ref { border-color:#6b5a3c; }
.card h3 { font:400 22px/1.2 "Young"; color:var(--cream); margin:0 0 2px; }
.card .flag { color:var(--gold); margin:0 0 2px; font-size:14px; }
.card .tag { color:var(--cream); margin:0 0 8px; font-size:14px; }
.card video { display:block; width:100%; max-width:320px; margin:8px auto 8px; background:#000; border:1px solid var(--line); border-radius:4px; aspect-ratio:450/800; }
.cap { color:var(--dim); font-size:14.5px; margin:6px 0 8px; }
.cap b { color:var(--cream); }
.wrapimg { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; margin:14px 0; }
.wrapimg img { display:block; width:100%; height:auto; border-radius:4px; }
.wrapimg figcaption { color:var(--dim); font-size:14px; margin-top:8px; }
.skip { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:12px; max-width:420px; }
.skip video { display:block; width:100%; max-width:240px; margin:4px auto 8px; background:#000; border:1px solid var(--line); border-radius:4px; aspect-ratio:450/800; }
.skip h4 { font:400 19px "Young"; color:var(--cream); margin:0 0 2px; }
.skip p { color:var(--dim); font-size:14px; margin:4px 0 0; }
.skip p b { color:var(--cream); }
.skip img.strip { display:block; width:100%; height:auto; border-radius:4px; border:1px solid var(--line); margin:2px 0 8px; }
.up { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(300px, 100%), 1fr)); gap:12px; margin:12px 0; }
.up .item { background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); border-radius:6px; padding:11px 13px; }
.up .item h4 { font:400 18px/1.25 "Young"; color:var(--cream); margin:0 0 4px; }
.up .item p { margin:0; color:var(--dim); font-size:14px; }
.up .item p b { color:var(--cream); }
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
footer { margin-top:34px; padding-top:14px; border-top:1px solid var(--line); color:var(--dim); font-size:14px; }
@media (max-width: 860px) { .card video { max-width:300px; } }
"""

    html = f"""<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone — B2 Vento do Nilo com mais halftone</title>
<style>{css}</style>
</head>
<body>
<div class="wrap">
  <header class="top">
    <p class="kicker">Egistone · entrada da partida · B2 “Vento do Nilo” · revisão halftone · 2026-12-18</p>
    <h1><em>B2 — Vento do Nilo</em> com mais halftone</h1>
    <span class="pill">Aguardando seu julgamento · nada foi ligado como padrão</span>
    <p class="lead">Você escolheu a <b>B2</b> e pediu <b>mais ênfase no halftone</b>. Esta revisão refaz a B2 com a retícula como linguagem principal: os três bancos de areia diagonais agora são desenhados em <b>halftone de verdade</b> (retículas AM a 45°, o mesmo ângulo da faixa da HUD, com pontos que crescem com a sombra e voltam a papel liso na crista iluminada), e a faixa é dissolvida <b>ponto a ponto</b> na frente diagonal. A coreografia, a câmera parada, o tabuleiro congelado, o toque que pula e a HUD B entrando na coreografia continuam os mesmos — nada foi ligado como padrão; a flag continua <code>--intro=b2</code> (o B2 novo substitui o vetorial). Duração até o estado final: 1,40 s (f42). <b>0 modelos 3D novos, 0 triângulos novos, 0 shaders persistentes novos</b>: o cover em halftone só existe durante a entrada (CanvasLayer 4, liberado no fim) e os uniformes novos do shader da faixa têm padrão neutro.</p>
  </header>

  <h2>1. O que mudou em relação à B2 anterior</h2>
  <div class="up">
    <div class="item"><h4>1 · Bancos de areia em halftone (shader)</h4><p>Antes: dunas em faixas de tom + stipple esparso. Agora cada banco (frente, meio, fundo) é desenhado por um shader de tela cheia com <b>duas retículas AM a 45°</b> (mesmo ângulo da faixa da HUD): o raio do ponto segue a <b>tonalidade da sombra</b> — a dobra sob a crista, os estratos diagonais paralelos ao vento e o peso inferior crescem em pontos grandes que quase se tocam; na crista iluminada os pontos somem e fica o papel; uma segunda retícula mais fina dá grão de meio-tom.</p></div>
    <div class="item"><h4>2 · Faixa dissolvida ponto a ponto</h4><p>A revelação diagonal da faixa agora usa <code>reveal_dot = 1</code>: cada ponto encolhe até sumir antes de apagar, numa frente inclinada com suavidade de 18 px e onda de 16 px (antes os pontos encolhiam só 42%).</p></div>
    <div class="item"><h4>3 · O que não mudou</h4><p>Direção diagonal (canto inferior esquerdo → superior direito), dunas com a mesma fórmula de frente ondulada (<code>K=0,72</code>), ordem e tempos dos cartões (pilar esquerdo de baixo para cima; placar, retrato, Fase I, pausa, ameaças; pilar direito por último), arcos com banco/flutter, puffs de poeira na layer 6, câmera parada em (3; −1,6; 30,4), HUD B nunca pronta no quadro 0, toque pula e é consumido.</p></div>
    <div class="item"><h4>4 · Custo</h4><p>Um único fragment shader de tela cheia durante ~0,95 s (três bancos e duas retículas por pixel, sem partículas nem malhas novas), liberado no fim; um <code>ColorRect</code> + um <code>DrawBox</code> vetorial (volutas, riscos e grãos) na layer 4 e os puffs na layer 6. O shader da faixa segue com <code>reveal_x = 9999</code> em jogo (repouso idêntico ao anterior).</p></div>
  </div>

  <figure class="wrapimg">
    <img src="comparativo_antes_depois.png" alt="B2 anterior x B2 com halftone em f0, f8, f14 e f20">
    <figcaption>Quadros das gravações finais (30 fps): linha de cima B2 anterior (vetorial); linha de baixo B2 com halftone. f0 mostra o campo de dunas já em retícula; f8 os bancos em halftone; f14 a faixa sendo dissolvida em pontos na diagonal e os cartões entrando; f20 o pouso com puffs.</figcaption>
  </figure>
  <figure class="wrapimg">
    <img src="detalhe_halftone.png" alt="Detalhes: banco de areia e frente diagonal da faixa, antes e depois">
    <figcaption>Ampliações: linha 1 banco de areia em f8 (0–450 × 150–610) antes (faixas lisas + stipple) x halftone (retícula AM 45° com pontos dimensionados pela sombra); linha 2 frente diagonal + faixa em f14 (0–450 × 0–230) antes (pontos encolhendo 42%) x halftone (dissolução ponto a ponto).</figcaption>
  </figure>

  <h2>2. Vídeos (B2 anterior como referência + B2 com halftone)</h2>
  <div class="grid2">
    <article class="card ref">
      <h3>B2 anterior — Vento do Nilo (vetorial)</h3>
      <p class="flag"><code>--intro=b2</code> na rodada anterior</p>
      <p class="tag">referência · 1,40 s (f42)</p>
      <video src="b2_antes.mp4" poster="poster_antes.png" controls preload="auto" playsinline></video>
      <p class="cap">Registro da versão vetorial: dunas em faixas de tom + stipple, faixa com <code>reveal_dot=0,42</code>. Mantida só para comparação — o B2 em código agora é o halftone.</p>
      <p class="cap"><b>Quadro 0:</b> faixa clip {metrics['antes']['frame0']['band'][2]:.0f}×{metrics['antes']['frame0']['band'][3]:.0f}, <code>reveal_x</code> {metrics['antes']['frame0']['reveal_x']} (a faixa já era oculta pelo shader, com <code>reveal_dot=0,42</code>); α placar/retrato {metrics['antes']['frame0']['score_alpha']}/{metrics['antes']['frame0']['portrait_alpha']}; tabuleiro rodando: {str(metrics['antes']['frame0']['board_running']).lower()}.</p>
    </article>
    <article class="card">
      <h3>B2 com halftone — Vento do Nilo (novo)</h3>
      <p class="flag"><code>--intro=b2</code></p>
      <p class="tag">revisão pedida · 1,40 s (f42) · 0 modelos novos</p>
      <video src="b2_halftone.mp4" poster="poster_halftone.png" controls preload="auto" playsinline></video>
      <p class="cap"><b>O que se vê:</b> a rajada sobe na diagonal com os três bancos de areia em retícula AM 45° (pontos grandes nas dobras/estratos/sombra e papel liso na crista clara); a faixa se dissolve ponto a ponto na mesma frente diagonal; os cartões são erguidos de baixo-esquerda em arcos com banco e flutter, e pousam com puff de poeira; pilar direito sobe por último; estado final em f42.</p>
      <p class="cap"><b>Quadro 0:</b> faixa clip {metrics['halftone']['frame0']['band'][2]:.0f}×{metrics['halftone']['frame0']['band'][3]:.0f} (janela cheia; a faixa é oculta pelo shader), <code>reveal_x</code> {metrics['halftone']['frame0']['reveal_x']}; α placar/retrato {metrics['halftone']['frame0']['score_alpha']}/{metrics['halftone']['frame0']['portrait_alpha']}; α pilar direito {metrics['halftone']['frame0']['right_alpha']}; tabuleiro rodando: {str(metrics['halftone']['frame0']['board_running']).lower()}. <b>Estado final:</b> f{metrics['halftone']['first_finished_frame']} ({metrics['halftone']['intro_visible_seconds']:.2f} s), <code>reveal_x</code> {metrics['halftone']['finished']['reveal_x']}, tabuleiro rodando.</p>
    </article>
  </div>

  <h2>3. Pular com um toque (novo B2)</h2>
  <div class="skip">
    <h4>Toque no quadro 20, em cima do botão de pausa (687, 39)</h4>
    <video src="pulo_b2.mp4" poster="poster_halftone.png" controls preload="metadata" playsinline></video>
    <img class="strip" src="contato_pulo_b2.png" alt="Pulo B2 halftone: f19, f20, f26, f40, f60">
    <p><b>f19</b> antes do toque; <b>f20</b> já no estado final (halftone e faixa removidos, HUD completa); log: <code>active=false</code>, <code>paused=false</code>, <code>board.running=true</code>, <code>reveal_x=9999</code>. A pausa não abre e nenhum bloco é arrastado.</p>
  </div>

  <h2>4. Folhas de quadros</h2>
  <figure class="wrapimg"><img src="contato_antes.png" alt="Folha de quadros da B2 anterior"><figcaption><b>B2 anterior (referência):</b> estado final em f42 (1,40 s).</figcaption></figure>
  <figure class="wrapimg"><img src="contato_halftone.png" alt="Folha de quadros da B2 com halftone"><figcaption><b>B2 com halftone (novo):</b> estado final em f42 (1,40 s).</figcaption></figure>

  <h2>5. Verificação</h2>
  <ul>
    <li><b>Vídeos:</b> 3 MP4 (antes, halftone e pulo) em H.264 + AAC 48 kHz estéreo, 450×800, 30 fps; todos decodificam sem erro (<code>ffmpeg -v error -i ... -f null -</code>).</li>
    <li><b>Auditoria visual:</b> a gravação nova foi conferida quadro a quadro pela folha e em ampliações (f0, f2, f8, f10, f14, f16, f20, f42): retícula legível e coerente nos três bancos, cristas claras sem serrilhado, faixa dissolvendo em pontos na diagonal, nenhum cartão surgindo no meio da tela, nenhum bloco cortado/coberto, sem salto de câmera ou troca de luz, estado final limpo (shader do cover e overlays removidos).</li>
    <li><b>Logs por quadro:</b> <code>captures/intro_b2h/{{old,new,skip}}/log.json</code>. Confirmam no novo: quadro 0 com <code>reveal_x = {metrics['halftone']['frame0']['reveal_x']}</code> (faixa oculta), α 0 nos cartões/retrato/pausa/pilar direito, câmera (3; −1,6; 30,4), <code>board.running=false</code>; estado final em f{metrics['halftone']['first_finished_frame']} ({metrics['halftone']['intro_visible_seconds']:.2f} s) com <code>reveal_x = {metrics['halftone']['finished']['reveal_x']}</code> e tabuleiro rodando; pulo no quadro 20 com <code>active=false</code>, <code>paused=false</code>, <code>running=true</code>.</li>
    <li><b>Testes:</b> <code>tests/test_intro.gd</code> com <code>--intro=b2</code>: <b>23 ok, 0 falhas</b> (mesma bateria: HUD oculta em f0, câmera parada, pausa ignorada, tabuleiro congelado, blocos intactos, fim natural com HUD nos valores de repouso e <code>reveal_x</code> neutro, clique real na pausa funciona depois, toque de pulo no botão de pausa e no tabuleiro). Suítes de base: 12 suítes <b>1.370 ok · 0 falhas</b> (mesmo resultado de antes); <code>test_intro</code> também passa 8 ok no modo atual e 23 ok nas demais opções (a, b, c, b1, b3). As suítes do trabalho paralelo (<code>test_text_layout</code>, <code>test_ui_motion</code>) seguem em edição pela outra sessão e não tocam nesta mudança.</li>
  </ul>
  <p class="note">Working tree compartilhado com outra sessão (menu/ui_motion/jornada em edição); as gravações finais foram feitas com o jogo compilando sem erro de script.</p>

  <h2>6. Arquivos e comandos</h2>
  <ul>
    <li><b>Código:</b> <code>scripts/ui/intro_b2.gd</code> reescrito (cover em halftone via <code>ShaderMaterial</code> na CanvasLayer 4, overlay vetorial só com volutas/riscos/grãos, puffs na layer 6, <code>set_band_reveal(..., 18.0, 16.0, 1.0)</code>). Nada mais mudou em <code>scripts/game_3d.gd</code> nem em <code>intro_base.gd</code> nesta revisão.</li>
    <li><b>Referências:</b> <code>docs/art-references.md</code>, seção 22 (nota da revisão B2 halftone + fontes de halftone: Wikipedia, Plotcaster, FESPA).</li>
    <li><b>Gravação:</b> <code>godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 -s res://tests/probe_intro_video.gd -- --fresh --intro=b2 --frames=150 --log=log.json</code> (pulo: <code>--skip-frame=20 --tap=687,39 --frames=70</code>).</li>
    <li><b>Página:</b> <code>tools/art/make_intro_b2_halftone_review.py</code> (gera MP4s, pôsteres, folhas, <code>comparativo_antes_depois.png</code>, <code>detalhe_halftone.png</code>, <code>metricas.json</code> e este HTML a partir de <code>captures/intro_b2h/</code>).</li>
    <li><b>Brutos:</b> <code>captures/intro_b2h/{{old,new,skip}}/</code> (<code>intro.avi</code>, <code>f000.png</code>…, <code>log.json</code>, <code>run.log</code>).</li>
  </ul>

  <footer>Pasta <code>docs/art-previews/intro-b2-halftone-2026-12-18/</code>: <code>index.html</code>, <code>b2_antes.mp4</code>, <code>b2_halftone.mp4</code>, <code>pulo_b2.mp4</code>, <code>comparativo_antes_depois.png</code>, <code>detalhe_halftone.png</code>, <code>contato_antes.png</code>, <code>contato_halftone.png</code>, <code>contato_pulo_b2.png</code>, <code>poster_antes.png</code>, <code>poster_halftone.png</code>, <code>metricas.json</code>. A entrada atual segue como padrão; nada foi comitado nem enviado. Aguardo seu julgamento desta B2 com halftone.</footer>
</div>
</body>
</html>
"""
    with open(os.path.join(OUT, "index.html"), "w", encoding="utf-8") as fh:
        fh.write(html)


def main():
    os.makedirs(OUT, exist_ok=True)
    for nm, out in [("old", "b2_antes.mp4"), ("new", "b2_halftone.mp4"), ("skip", "pulo_b2.mp4")]:
        encode(nm, out)
    make_posters()
    make_contacts()
    make_compare()
    make_detail()
    metrics = build_metrics()
    build_page(metrics)
    print("built review in", OUT)
    for f in sorted(os.listdir(OUT)):
        if not f.endswith(".import"):
            print("  %-30s %10d bytes" % (f, os.path.getsize(os.path.join(OUT, f))))


if __name__ == "__main__":
    main()
