"""Builds the entrance-options review page (Egistone, 2026-12-18).

Inputs (raw Movie Maker captures from tests/probe_intro_video.gd):
  captures/intro_final/{atual,a,b,c,skip_a,skip_b,skip_c}/intro.avi (+ f%03d.png + log.json)
Outputs (docs/art-previews/intro-options-2026-12-18/):
  atual.mp4, opcao_a_papiro.mp4, opcao_b_sopro.mp4, opcao_c_blocos.mp4,
  pulo_a.mp4, pulo_b.mp4, pulo_c.mp4,
  poster_*.png, contato_*.png, diagnostico_atual.png, comparativo_quadro0.png, fim_*.png,
  metricas.json, index.html

Run: python tools/art/make_intro_options_review.py
"""
import base64
import json
import os
import re
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
CAP = os.path.join(ROOT, "captures", "intro_final")
OUT = os.path.join(ROOT, "docs", "art-previews", "intro-options-2026-12-18")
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


def encode(name, out_name):
    src = os.path.join(CAP, name, "intro.avi")
    dst = os.path.join(OUT, out_name)
    run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", src,
         "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2", "-movflags", "+faststart", dst])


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


def make_poster():
    pairs = [("atual", 20, "poster_atual.png"), ("a", 26, "poster_a.png"), ("b", 10, "poster_b.png"),
             ("c", 10, "poster_c.png")]
    for name, f, out in pairs:
        frame(name, f).save(os.path.join(OUT, out))


def contact_sheet(name, out, idx, title, subtitle, marks=None, cols=7, tile_w=176):
    """Contact sheet: frames with labels; marks = {frame: (colour, label)}."""
    marks = marks or {}
    gap = 8
    tile_h = int(round(tile_w * 800.0 / 450.0))
    W = gap + cols * (tile_w + gap)
    probe = ImageDraw.Draw(Image.new("RGB", (8, 8), BG))
    f_title = font(FONT_TITLE, 26)
    f_sub = font(FONT_BODY, 15)
    f_lab = font(FONT_BODY, 13)
    sub_lines = wrap_px(probe, subtitle, f_sub, W - 3 * gap)
    header_h = 12 + 34 + len(sub_lines) * 20 + 8
    rows = (len(idx) + cols - 1) // cols
    label_h = 26
    H = header_h + rows * (tile_h + label_h + gap) + gap + 6
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    d.text((gap + 2, 10), title, font=f_title, fill=GOLD)
    y = 46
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
    # CURRENT (frames with the defects marked in red, settled pillars in green)
    cur_idx = [0, 1, 2, 5, 10, 18, 25, 32, 38, 42, 45, 50, 53, 54, 56, 58, 60, 62, 64, 66, 69, 72, 80, 100, 120, 149]
    cur_marks = {
        0: (RED, "HUD+areia"), 1: (RED, "areia"), 2: (RED, "areia"),
        25: (RED, "cortado"), 42: (RED, "cortado"),
        54: (RED, "α0,1"), 56: (RED, "α0,3 cortado"), 58: (RED, "α0,5"),
        60: (RED, "overshoot"), 69: (RED, "sobe 2,3 s"), 149: (CREAM, "jogável"),
    }
    contact_sheet("atual", "contato_atual.png", cur_idx,
                  "Entrada ATUAL — 150 quadros (5,00 s), Movie Maker 30 fps, 450×800",
                  "Câmera desce de y=8,4 para y=-1,6 entre f0 e f53 (1,8 s). HUD B já está pronta em f0. "
                  "Pilares HUD entram em f54–f66 (α 0,1 a 1,0). A pilha só começa a subir em f69. "
                  "Marcados em vermelho os quadros com defeito; em creme o estado final.",
                  cur_marks)
    # A
    a_idx = [0, 2, 4, 6, 8, 10, 12, 14, 16, 18, 20, 22, 25, 27, 29, 31, 34, 37, 40, 43, 46, 52, 70, 100, 125, 149]
    contact_sheet("a", "contato_a.png", a_idx,
                  "Opção A — “Papiro Desenrolado” (--intro=a) — 150 quadros (5,00 s)",
                  "O rolo azul-noite desce do topo e desenrola a faixa (f0–f25); os cartões são carimbados quando o rolo passa; "
                  "as cartas de ameaça e a pausa pipocam; o retrato sai como pop-up do pé do rolo; os 4 cartões do pilar esquerdo "
                  "escorregam um a um e o pilar direito sobe. Câmera parada em (3; -1,6; 30,4). Fim do intro em f46 (1,53 s); "
                  "em f46 o tabuleiro já está rodando e a subida começa ~0,35 s depois.",
                  {0: (GOLD, "só rolo"), 46: (GREEN, "concluído"), 149: (CREAM, "jogável")})
    # B
    b_idx = [0, 1, 2, 3, 4, 5, 6, 8, 10, 12, 14, 16, 18, 20, 22, 26, 30, 34, 38, 46, 60, 90, 120, 149]
    contact_sheet("b", "contato_b.png", b_idx,
                  "Opção B — “Sopro do Deserto” (--intro=b) — 150 quadros (5,00 s)",
                  "Três dunas de papel (frente escura, meio-tom, fundo claro) varrem a tela da esquerda para a direita em ~0,6 s; "
                  "a faixa é revelada atrás e os cartões chegam carregados pelo vento, girando e assentando com overshoot; "
                  "cartões do pilar esquerdo primeiro, pilar direito por último. Câmera parada. Fim do intro em f34 (1,13 s).",
                  {0: (GOLD, "só rajada"), 6: (CREAM, "revelando"),
                   10: (CREAM, "no vento"), 34: (GREEN, "concluído"), 149: (CREAM, "jogável")})
    # C
    c_idx = [0, 1, 2, 3, 4, 5, 8, 10, 12, 14, 16, 18, 20, 22, 24, 26, 28, 30, 33, 36, 39, 42, 45, 60, 90, 120, 149]
    contact_sheet("c", "contato_c.png", c_idx,
                  "Opção C — “Despertar dos Blocos” (--intro=c) — 150 quadros (5,00 s)",
                  "Sem HUD e sem blocos no quadro 0: os blocos acordam numa onda diagonal (f0–f25) pelo hook de pose; "
                  "quando a onda chega ao topo, a HUD floresce do retrato (f22–f45): faixa abre do centro, retrato salta, "
                  "placar e Fase I saem de trás dele, ameaças/pausa pipocam, cartões do pilar esquerdo acordam e o pilar direito sobe; "
                  "anéis dourados ondulam sob a HUD. Câmera parada. Fim do intro em f45 (1,50 s).",
                  {0: (GOLD, "só cenário"), 10: (CREAM, "onda"),
                   22: (CREAM, "broto"), 45: (GREEN, "concluído"), 149: (CREAM, "jogável")})


def make_diagnosis():
    """Annotated evidence sheet for the current entrance (3 columns x 2 rows, final recorded frames)."""
    W = 1500
    pad = 18
    gap = 14
    col_w = (W - 2 * pad - 2 * gap) // 3
    inner_w = col_w - 12
    f_cap = font(FONT_BODY, 17)
    f_head = font(FONT_TITLE, 20)
    probe = ImageDraw.Draw(Image.new("RGB", (8, 8), BG))

    def tile(img, lines, head, col=GOLD, min_h=0):
        th = int(round(inner_w * img.size[1] / float(img.size[0])))
        im = img.resize((inner_w, th), Image.LANCZOS)
        cap_lines = []
        for text in lines:
            cap_lines += wrap_px(probe, text, f_cap, col_w - 24)
        tile_h = max(min_h, 36 + th + 10 + len(cap_lines) * 21 + 10)
        t = Image.new("RGB", (col_w, tile_h), PANEL)
        d = ImageDraw.Draw(t)
        d.rectangle([0, 0, col_w - 1, tile_h - 1], outline=BORDER, width=1)
        d.rectangle([0, 0, 5, tile_h - 1], fill=col)
        fs = f_head
        while d.textlength(head, font=fs) > col_w - 26 and fs.size > 13:
            fs = font(FONT_TITLE, fs.size - 1)
        d.text((15, 6), head, font=fs, fill=col)
        t.paste(im, (6, 36))
        yy = 36 + th + 8
        for ln in cap_lines:
            d.text((12, yy), ln, font=f_cap, fill=CREAM)
            yy += 21
        return t

    # Row 1: three full frames f0, f25, f69
    i0 = frame("atual", 0).copy()
    ImageDraw.Draw(i0).rectangle([2, 2, 447, 84], outline=RED, width=4)
    t1 = tile(i0, ["f0 (0,00 s): a HUD B de cima já está pronta e opaca — placar, retrato, Fase I, pausa, cartas de ameaça "
                   "e faixa em retícula (retângulo vermelho) — enquanto a câmera ainda vai descer por 1,8 s. `_build_hud()` "
                   "monta tudo visível e `_play_intro()` não toca na HUD de cima."],
              "1 · HUD pronta no quadro 0", RED)
    t2 = tile(frame("atual", 25), ["f0–f42: com a câmera alta o tabuleiro fica cortado pela borda inferior (no quadro 0 só o topo "
                                   "da pilha aparece); as fileiras de baixo entram pela borda ao longo da descida (`_place_camera`: "
                                   "+10 em y, +5 em z, zoom +6·k, pitch −0,06·k). Sem trava de entrada: um toque na pausa em f2 abre a pausa "
                                   "(intro 0,95) e um arrasto no tabuleiro em f10 é aceito (intro 0,91)."],
              "2 · Tabuleiro cortado + HUD clicável (f0–f42)", RED)
    t3 = tile(frame("atual", 69), ["f69 (2,30 s): `_play_intro()` deixou `board.rise_pause = 1,8 + 0,5 = 2,3 s`; a pilha só começa a "
                                   "subir aqui. Não existe caminho de pular: `_play_intro()` não instala bloqueador nem ouvinte de toque; "
                                   "o tabuleiro e a HUD seguem clicáveis durante toda a entrada."],
              "3 · 2,3 s congelado e sem pular (f0–f69)", RED)
    row1 = [t1, t2, t3]
    row1_h = max(t.size[1] for t in row1)

    # Row 2: zoom areia, 4 pillar frames, causes box
    z = frame("atual", 0).crop((28, 672, 422, 800))
    t_zoom = tile(z, ["f0–f2: a malha 3D `sand_front` (pé do poço) é desenhada na frente das fileiras de baixo — os blocos "
                      "aparecem por baixo das ondas de areia. É a câmera alta (y=8,4, z=35,4, pitch −0,06, zoom 1,176) contra "
                      "o repouso (y=−1,6, z=30,4, pitch 0, zoom 1,0)."],
                 "4 · Areia na frente dos blocos (f0–f2)", RED)
    pw = inner_w // 4
    ph = int(round(pw * 800.0 / 450.0))
    t_pil_img = Image.new("RGB", (inner_w, ph), (0, 0, 0))
    for k, f in enumerate((54, 56, 58, 60)):
        mini = frame("atual", f).resize((pw - 3, ph), Image.LANCZOS)
        t_pil_img.paste(mini, (k * pw, 0))
        ImageDraw.Draw(t_pil_img).text((k * pw + 5, 4), "f%d" % f, font=font(FONT_BODY, 22), fill=CREAM)
    t_pil = tile(t_pil_img, ["f54–f66: os pilares HUD (cartões do pilar esquerdo e barra SUBIR) só entram depois que a câmera para, "
                             "translúcidos (α 0,1 em f54, 0,5 em f58, 1,0 em f61) e cortados pela borda; em f60 o x passa do repouso "
                             "(overshoot 7,2 px) e só assenta em f66. É um segundo beat desconectado do resto — a HUD de cima nunca se mexeu."],
                    "5 · Pilares HUD translúcidos e cortados (f54–f66)", RED)

    notes = [
        "Causas em scripts/game_3d.gd",
        "• `_ready()`: `_place_camera()` e `_play_intro(1.8)`. `_play_intro()` só anima `intro` (câmera), `rise_pause` e os dois pilares HUD.",
        "• `_place_camera()`: `k = intro²(3−2·intro)`; posição + (0, 10, 5)·k, zoom + 6·k no frustum, pitch −0,06·k.",
        "• `_build_hud()`: cria faixa, placar, retrato, Fase I, pausa e ameaças já visíveis; nada os esconde ou escalona.",
        "• Sem bloqueador de toque durante a entrada: pausa e tabuleiro respondem em f2/f10.",
        "• Nenhuma troca brusca de luz na gravação: `hour` fica em 0 e `_apply_daylight()` não roda de novo durante a entrada.",
        "• `demo_reset()` não é chamado pela partida real (é helper de probes/demos: zera `hour`, `rise_pause` e timers); a entrada real nasce toda de `_ready()`.",
    ]

    def notes_tile(min_h):
        box = Image.new("RGB", (col_w, min_h), PANEL)
        db = ImageDraw.Draw(box)
        db.rectangle([0, 0, col_w - 1, min_h - 1], outline=BORDER, width=1)
        db.rectangle([0, 0, 5, min_h - 1], fill=CREAM)
        yy = 12
        db.text((16, yy), notes[0], font=font(FONT_TITLE, 20), fill=CREAM)
        yy += 36
        for n in notes[1:]:
            for ln in wrap_px(db, n, font(FONT_BODY, 16), col_w - 34):
                db.text((16, yy), ln, font=font(FONT_BODY, 16), fill=DIM)
                yy += 22
            yy += 9
        return box

    row2_min = max(t_zoom.size[1], t_pil.size[1], 430)
    row2 = [t_zoom, t_pil, notes_tile(row2_min)]
    h2 = max(row2_min, row2[0].size[1], row2[1].size[1])
    padded = []
    for t in row2:
        if t.size[1] < h2:
            p = Image.new("RGB", (col_w, h2), PANEL)
            p.paste(t, (0, 0))
            ImageDraw.Draw(p).rectangle([0, 0, col_w - 1, h2 - 1], outline=BORDER, width=1)
            padded.append(p)
        else:
            padded.append(t)
    row2 = padded

    H = 14 + 42 + row1_h + 16 + h2 + 18
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    d.text((pad, 10), "Diagnóstico da entrada atual — quadros da gravação final (Movie Maker 30 fps, 450×800)", font=font(FONT_TITLE, 25), fill=GOLD)
    for k, t in enumerate(row1):
        im.paste(t, (pad + k * (col_w + gap), 54))
    for k, t in enumerate(row2):
        im.paste(t, (pad + k * (col_w + gap), 54 + row1_h + 16))
    im.save(os.path.join(OUT, "diagnostico_atual.png"))
    return im.size


def make_compare0():
    # frame 0 of each: atual, A, B, C
    items = [("atual", 0, "Atual · f0: HUD pronta, câmera alta, areia sobre blocos"),
             ("a", 0, "A · f0: só o rolo no topo (HUD oculta)"),
             ("b", 0, "B · f0: rajada de areia cobrindo a tela (HUD oculta)"),
             ("c", 0, "C · f0: só o cenário (sem HUD, blocos dormindo)")]
    tw, th = 420, 747
    gap = 14
    W = 2 * gap + 4 * (tw + gap)
    f_h = 34
    cap_f = font(FONT_BODY, 17)
    probe = ImageDraw.Draw(Image.new("RGB", (8, 8), BG))
    caps = [wrap_px(probe, it[2], cap_f, tw) for it in items]
    cap_h = max(len(c) for c in caps) * 22 + 10
    H = 58 + th + cap_h + gap
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    d.text((gap, 12), "Quadro 0 de cada entrada — a HUD B não pode estar pronta em nenhuma das três opções", font=font(FONT_TITLE, 24), fill=GOLD)
    for k, (name, f, _) in enumerate(items):
        x = gap + k * (tw + gap)
        y = 54
        im.paste(frame(name, f).resize((tw, th), Image.LANCZOS), (x, y))
        d.rectangle([x - 1, y - 1, x + tw, y + th], outline=BORDER, width=1)
        yy = y + th + 6
        for ln in caps[k]:
            d.text((x + 2, yy), ln, font=cap_f, fill=CREAM if k else DIM)
            yy += 22
    im.save(os.path.join(OUT, "comparativo_quadro0.png"))
    return im.size


def make_skip_sheets():
    # small strip: frame 19 (pre-tap), 20 (tap -> final), 24, 50 (rise started)
    for name, out in (("skip_a", "pulo_a"), ("skip_b", "pulo_b"), ("skip_c", "pulo_c")):
        idx = [19, 20, 26, 40, 60]
        contact_sheet(name, "contato_%s.png" % out, idx,
                      "Pulo por toque — %s (toque no quadro 20)" % out,
                      "f19 = último quadro antes do toque; f20 = mesmo quadro do toque já no estado final; f26/f40/f60 = tabuleiro rodando "
                      "e a pilha começa a subir ~0,35 s depois. O toque é consumido (não abre pausa nem arrasta bloco).",
                      {19: (GOLD, "antes do toque"), 20: (GREEN, "toque -> final"), 60: (CREAM, "jogável")}, cols=5, tile_w=190)


def build_metrics():
    m = {}
    for key, folder in (("atual", "atual"), ("a", "a"), ("b", "b"), ("c", "c")):
        L = load_log(folder)
        first_done = next((i for i, r in enumerate(L) if not r["active"]), None)
        fin_png = (first_done - 1) if first_done is not None else None
        m[key] = {
            "frames_recorded": len(L),
            "first_finished_frame": fin_png,
            "intro_visible_seconds": round(fin_png / 30.0, 3) if fin_png is not None else None,
            "frame0": {
                "band": L[0]["band"], "score_alpha": L[0]["score"][4], "portrait_alpha": L[0]["portrait"][4],
                "apep_alpha": L[0]["apep"][4], "mummy_alpha": L[0]["mummy"][4], "pause_alpha": L[0]["pause"][4],
                "cards_alpha": [c[4] for c in L[0]["cards"]], "right_alpha": L[0]["right"][4],
                "cam": L[0]["cam"], "board_running": L[0]["run"], "intro_active": L[0]["active"],
            },
            "after_frame": {
                "f": fin_png,
                "band": L[fin_png + 1]["band"], "score": L[fin_png + 1]["score"], "portrait": L[fin_png + 1]["portrait"],
                "left": L[fin_png + 1]["left"], "right": L[fin_png + 1]["right"],
                "cam": L[fin_png + 1]["cam"], "board_running": L[fin_png + 1]["run"], "intro_active": L[fin_png + 1]["active"],
                "left_cards": L[fin_png + 1]["cards"],
            },
        }
    for key in ("skip_a", "skip_b", "skip_c"):
        L = load_log(key)
        pre = next(i for i, r in enumerate(L) if not r["active"]) - 1   # last frame before tap took effect
        m[key] = {
            "tap_frame": pre + 1, "active_before_tap": L[pre]["active"], "active_at_tap_frame": L[pre + 1]["active"],
            "paused_at_tap_frame": L[pre + 1]["paused"], "board_running_at_tap_frame": L[pre + 1]["run"],
            "band_after": L[pre + 1]["band"], "score_after": L[pre + 1]["score"],
        }
    with open(os.path.join(OUT, "metricas.json"), "w", encoding="utf-8") as fh:
        json.dump(m, fh, ensure_ascii=False, indent=2)
    return m


OPTIONS = [
    {
        "key": "a", "file": "opcao_a_papiro.mp4", "poster": "poster_a.png", "contact": "contato_a.png",
        "title": "A — Papiro Desenrolado", "tag": "--intro=a · 1,53 s até o estado final (f46) · 0 modelos novos",
        "beats": "f0–f25 (0,00–0,86 s): um rolo de papiro azul-noite com ponteiras douradas que giram desce do topo e desenrola a faixa em "
                 "recorte vertical; ao passar, o placar e a Fase I são carimbados (f10–f21), as cartas de ameaça e a pausa pipocam; "
                 "o rolo se recolhe no pé da faixa (f26–f30). f25–f31: o retrato do deus sai como aba pop-up do pé do rolo. "
                 "f27–f43: os 4 cartões do pilar esquerdo escorregam um a um e o pilar direito sobe. f46+: jogável; a pilha começa a subir ~0,35 s depois.",
        "what": "A HUD B entra inteira na coreografia: faixa em retícula (revelada de cima para baixo), cartões de papel (placar, Fase I, ameaças, pausa), "
                "retrato do deus (pop-up) e cartões do pilar esquerdo (um a um). O pilar direito sobe por último. Câmera parada em (3; −1,6; 30,4).",
    },
    {
        "key": "b", "file": "opcao_b_sopro.mp4", "poster": "poster_b.png", "contact": "contato_b.png",
        "title": "B — Sopro do Deserto", "tag": "--intro=b · 1,13 s até o estado final (f34) · 0 modelos novos",
        "beats": "f0–f17 (0,00–0,58 s): três dunas de papel (frente escura, meio-tom, fundo claro) com cristas iluminadas, redemoinhos e grãos "
                 "varrem a tela da esquerda para a direita, com riscos de vento; atrás delas o cenário aparece e a faixa é revelada da esquerda para a direita. "
                 "O mesmo vento carrega os cartões: primeiro os 4 do pilar esquerdo, depois placar, retrato, Fase I, pausa e ameaças, girando e assentando com overshoot; "
                 "o pilar direito sobe por último (f16–f28). f34+: jogável.",
        "what": "A HUD B entra inteira na coreografia: faixa em retícula (revelação horizontal), cartões de papel (voando do vento), retrato do deus (carregado e assentando), "
                "cartões do pilar esquerdo (um a um, primeiro) e pilar direito. A rajada é um desenho 2D (DrawBox) numa CanvasLayer 4, por baixo da HUD (layer 5); "
                "o cenário 3D não é tocado.",
    },
    {
        "key": "c", "file": "opcao_c_blocos.mp4", "poster": "poster_c.png", "contact": "contato_c.png",
        "title": "C — Despertar dos Blocos", "tag": "--intro=c · 1,50 s até o estado final (f45) · 0 modelos novos",
        "beats": "f0–f25 (0,00–0,82 s): sem HUD, os blocos acordam numa onda diagonal do canto inferior esquerdo ao superior direito — cada um salta da célula "
                 "(escala 0→1 com overshoot, pulinho para a câmera e leve inclinação alternada, 0,36 s cada). "
                 "f22–f45 (0,74–1,50 s): quando a onda chega ao topo, a HUD floresce do retrato: a faixa abre do centro para as bordas, o retrato salta, "
                 "placar e Fase I saem de trás dele, ameaças e pausa pipocam, os cartões do pilar esquerdo acordam um a um, o pilar direito sobe e dois anéis "
                 "dourados ondulam sob a HUD. f45+: jogável.",
        "what": "A HUD B entra inteira na coreografia: faixa em retícula (abre do centro), cartões de papel (saem de trás do retrato / pipocam), retrato do deus (brota primeiro), "
                "cartões do pilar esquerdo (acordam um a um) e pilar direito. Além disso os próprios blocos 3D têm a entrada (via hook de pose; a pose lógica não muda). "
                "Câmera parada; os blocos são os mesmos modelos que já estavam no jogo.",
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
.opts { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(350px, 100%), 1fr)); gap:18px; align-items:start; }
.opt { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:16px; }
.opt h3 { font:400 23px/1.2 "Young"; color:var(--cream); margin:0 0 2px; }
.opt .tag { color:var(--gold); margin:0 0 10px; font-size:14px; }
.opt video { display:block; width:100%; max-width:340px; margin:8px auto 8px; background:#000; border:1px solid var(--line); border-radius:4px; aspect-ratio:450/800; }
.cap { color:var(--dim); font-size:14.5px; margin:6px 0 8px; }
.cap b { color:var(--cream); }
.wrapimg { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; margin:14px 0; }
.wrapimg img { display:block; width:100%; height:auto; border-radius:4px; }
.wrapimg figcaption { color:var(--dim); font-size:14px; margin-top:8px; }
.grid2 { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(340px, 100%), 1fr)); gap:16px; }
.skip { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:12px; }
.skip video { display:block; width:100%; max-width:250px; margin:4px auto 8px; background:#000; border:1px solid var(--line); border-radius:4px; aspect-ratio:450/800; }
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
.bad { color:var(--red); }
ul { color:var(--dim); font-size:15px; }
ul b, li b { color:var(--cream); }
code { background:#24190f; color:var(--cream); padding:1px 5px; border-radius:3px; font-family:ui-monospace, Consolas, monospace; font-size:13.5px; }
.note { background:#20160e; border-left:3px solid var(--gold); padding:10px 14px; color:var(--dim); font-size:15px; margin:14px 0; }
.diag { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(320px, 100%), 1fr)); gap:12px; margin:12px 0; }
.diag .item { background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--red); border-radius:6px; padding:11px 13px; }
.diag .item h4 { font:400 18px/1.25 "Young"; color:var(--cream); margin:0 0 4px; }
.diag .item p { margin:0; color:var(--dim); font-size:14px; }
.diag .item p b { color:var(--cream); }
.cur { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px 16px; max-width:760px; margin:10px 0; }
.cur video { display:block; width:100%; max-width:330px; margin:0 auto; background:#000; border:1px solid var(--line); border-radius:4px; aspect-ratio:450/800; }
footer { margin-top:34px; padding-top:14px; border-top:1px solid var(--line); color:var(--dim); font-size:14px; }
@media (max-width: 860px) { .opt video { max-width:310px; } }
"""

    opt_cards = []
    for opt in OPTIONS:
        m = metrics[opt["key"]]
        opt_cards.append(f"""
    <article class="opt">
      <h3>{opt['title']}</h3>
      <p class="tag">{opt['tag']}</p>
      <video src="{opt['file']}" poster="{opt['poster']}" controls preload="auto" playsinline></video>
      <p class="cap"><b>O que se vê:</b> {opt['beats']}</p>
      <p class="cap"><b>HUD B na coreografia:</b> {opt['what']}</p>
      <p class="cap"><b>Quadro 0:</b> faixa {m['frame0']['band'][2]:.0f}×{m['frame0']['band'][3]:.0f}, α do placar {m['frame0']['score_alpha']:.0f}, α do retrato {m['frame0']['portrait_alpha']:.0f}; câmera y={m['frame0']['cam'][0]:.1f} / z={m['frame0']['cam'][1]:.1f} / rot.x={m['frame0']['cam'][2]:.2f}; tabuleiro rodando: {str(m['frame0']['board_running']).lower()}. <b>Estado final:</b> f{m['first_finished_frame']} ({m['intro_visible_seconds']:.2f} s), tabuleiro rodando, HUD nos lugares exatos.</p>
    </article>""")
    opt_html = "\n".join(opt_cards)

    test_rows = "\n".join(f"<tr><td><code>{a}</code></td><td>{b}</td><td>{c}</td></tr>" for a, b, c in TEST_ROWS)

    html = f"""<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone — entrada da partida: 3 opções novas + diagnóstico da atual</title>
<style>{css}</style>
</head>
<body>
<div class="wrap">
  <header class="top">
    <p class="kicker">Egistone · entrada da partida · 2026-12-18</p>
    <h1>Entrada da partida: <em>3 opções novas</em> + diagnóstico da entrada atual</h1>
    <span class="pill">Aguardando seu julgamento · a entrada atual segue como padrão até você escolher</span>
    <p class="lead">As três opções substituem só a <b>entrada da partida</b>. Todas rodam apenas pela flag <code>--intro=a|b|c</code> (nada vai para os Ajustes do jogador) e a entrada atual continua sendo o padrão sem flag. O que já estava fixo — <b>pôr do sol, pilares, blocos e iluminação soft lit</b> — não foi alterado: as três mantêm a <b>câmera parada no enquadramento final</b> desde o quadro 0, sem movimento de câmera, sem areia na frente dos blocos e sem corte de fileiras. O que entra em cena é a <b>HUD B</b> (faixa azul-noite em retícula, placar, retrato do deus, Fase I, pausa, cartas de ameaça, cartões do pilar esquerdo e pilar direito) e, em C, os próprios blocos.</p>
    <p class="lead">Todas terminam com o tabuleiro jogável, duram menos de 3 s (A 1,53 s · B 1,13 s · C 1,50 s), <b>um toque em qualquer lugar pula a entrada</b> (o toque é consumido: não abre pausa nem arrasta bloco) e não adicionam nenhum modelo 3D (0 triângulos novos). Cada vídeo abaixo é uma gravação real do jogo com o Movie Maker (30 fps, 450×800 — a janela do projeto; o canvas lógico é 720×1280), sempre com <code>--fresh</code>, sem música adicionada.</p>
  </header>

  <h2>1. A entrada atual e o diagnóstico (com números de quadro)</h2>
  <p class="sub">Gravação real da entrada atual (sem flag). Todos os quadros abaixo são da gravação final, 30 fps, índice a partir de 0. Os logs de estado por quadro do probe estão em <code>captures/intro_final/atual/log.json</code>.</p>
  <div class="cur">
    <video src="atual.mp4" poster="poster_atual.png" controls preload="auto" playsinline></video>
    <p class="cap"><b>Entrada atual:</b> câmera desce de y=8,4 / z=35,4 / pitch −0,06 / zoom 1,176 até y=−1,6 / z=30,4 / 0 / 1,0 entre <b>f0 e f53</b> (1,8 s, `_place_camera` com `intro` 1→0). A HUD B de cima já está pronta em f0; os pilares HUD só entram em f54–f66; a pilha só começa a subir em f69.</p>
  </div>

  <figure class="wrapimg">
    <img src="diagnostico_atual.png" alt="Diagnóstico da entrada atual em quadros">
    <figcaption>Evidência em quadros da gravação final da entrada atual: HUD pronta em f0, areia 3D na frente dos blocos em f0–f2, tabuleiro cortado pela borda inferior até f42, pilares HUD translúcidos e cortados em f54–f66, subida começando em f69, e as causas em <code>scripts/game_3d.gd</code>.</figcaption>
  </figure>

  <div class="diag">
    <div class="item"><h4>1 · HUD B pronta no quadro 0</h4><p><b>f0–f53:</b> placar, retrato, Fase I, pausa, cartas de ameaça e faixa em retícula estão opacos e parados em f0 enquanto a câmera desce. <code>_build_hud()</code> cria tudo visível e <code>_play_intro()</code> só anima a câmera, o <code>rise_pause</code> e os dois pilares laterais.</p></div>
    <div class="item"><h4>2 · HUD e tabuleiro clicáveis durante a entrada</h4><p><b>f2 e f10:</b> um toque no botão de pausa em f2 abre a pausa (<code>intro=0,95</code>) e um arrasto no tabuleiro em f10 é aceito (<code>intro=0,91</code>), com a área de acerto do tabuleiro deslocada em relação ao desenho 3D. Não há bloqueador nem caminho de pular.</p></div>
    <div class="item"><h4>3 · Areia desenhada na frente dos blocos</h4><p><b>f0–f2:</b> a malha 3D <code>sand_front</code> (pé do poço) aparece por cima das fileiras de baixo — os blocos aparecem por baixo das ondas de areia. É a câmera alta (y=8,4, z=35,4, pitch −0,06) contra o repouso y=−1,6, z=30,4.</p></div>
    <div class="item"><h4>4 · Tabuleiro cortado pela borda inferior</h4><p><b>f0–f42:</b> no quadro 0 só o topo da pilha aparece; as fileiras de baixo entram pela borda inferior ao longo dos 1,8 s de descida ("surgem do nada"). O enquadramento final só fica inteiro por volta de f44–f45.</p></div>
    <div class="item"><h4>5 · Pilares HUD entram tarde, translúcidos e cortados</h4><p><b>f54–f66:</b> <code>_play_intro()</code> inicia um segundo beat depois da câmera parar: <code>left_pillar</code>/<code>right_pillar</code> deslizam de ±90 px com <code>TRANS_BACK</code> em 0,4 s e α 0→1 em 0,25 s. α=0,1 em f54, 0,5 em f58, 0,77 em f59, 1,0 em f61; overshoot x=+7,2 px em f60; só assentam em f66. Ficam translúcidos sobre a parede 3D e cortados pela borda da tela.</p></div>
    <div class="item"><h4>6 · 2,3 s de tabuleiro congelado</h4><p><b>f0–f69:</b> <code>_play_intro()</code> faz <code>board.rise_pause = 1,8 + 0,5 = 2,3 s</code>; a pilha só começa a subir em f69 (2,30 s). Os blocos ainda fazem o “born” de 0,3 s em segundo plano durante a descida.</p></div>
  </div>
  <p class="note"><b>Luz:</b> não foi encontrada troca brusca de luz na gravação — <code>hour</code> fica em 0 e <code>_apply_daylight()</code> não roda de novo durante a entrada. <b>Resumo das causas:</b> tudo vem do desenho da entrada atual em <code>_ready()</code> / <code>_play_intro()</code> / <code>_place_camera()</code> / <code>_build_hud()</code> em <code>scripts/game_3d.gd</code>. <code>demo_reset()</code> não é chamado pela partida real (é helper de probes/demos: zera <code>hour</code>, <code>rise_pause</code> e timers).</p>

  <h2>2. As 3 opções (vídeo in-game de 5 s cada)</h2>
  <p class="sub">Cada vídeo mostra a partida real: entrada, fim da entrada e os primeiros segundos de jogo (a pilha começa a subir ~0,35 s depois do fim). As três opções são conceitos diferentes — não variações de tempo da mesma ideia: <b>A</b> desenrola de cima para baixo, <b>B</b> varre da esquerda para a direita com vento, <b>C</b> faz os blocos acordarem e a HUD florescer do retrato. Nenhuma altera câmera, luz, blocos (visual) ou pilares 3D.</p>
  <section class="opts">{opt_html}
  </section>

  <h2>3. Quadro 0 e quadro final</h2>
  <figure class="wrapimg">
    <img src="comparativo_quadro0.png" alt="Quadro 0 da entrada atual e das opções A, B e C">
    <figcaption>Quadro 0 de cada gravação: na atual a HUD B já está pronta e a câmera está alta; em A só o rolo aparece no topo; em B só a rajada de areia; em C só o cenário, sem HUD e com os blocos ainda dormindo. Nenhuma das três tem HUD B pronta no quadro 0.</figcaption>
  </figure>

  <h2>4. Pular com um toque (vídeos curtos)</h2>
  <p class="sub">Toque real injetado pelo probe no <b>quadro 20</b> (0,67 s): em A no meio do tabuleiro (360,640); em B e C em cima do botão de pausa (687,39). O toque é consumido pelo bloqueador: a pausa <b>não</b> abre, nenhum bloco é arrastado, o estado final aparece já no quadro 20 e o jogo segue rodando (a subida começa ~0,35 s depois). O teste <code>tests/test_intro.gd</code> repete isso para as três opções em toques no botão de pausa e no tabuleiro.</p>
  <div class="grid2">
    <div class="skip"><h4>A · toque no tabuleiro</h4><video src="pulo_a.mp4" poster="poster_a.png" controls preload="metadata" playsinline></video><img class="strip" src="contato_pulo_a.png" alt="Quadros do pulo A: f19, f20, f26, f40, f60"><p><b>f19</b> = antes do toque; <b>f20</b> = estado final; <b>f26–f60</b> = tabuleiro rodando. <code>captures/intro_final/skip_a/log.json</code>: no quadro do toque, <code>active=false</code>, <code>paused=false</code>, <code>board.running=true</code>.</p></div>
    <div class="skip"><h4>B · toque no botão de pausa</h4><video src="pulo_b.mp4" poster="poster_b.png" controls preload="metadata" playsinline></video><img class="strip" src="contato_pulo_b.png" alt="Quadros do pulo B: f19, f20, f26, f40, f60"><p><b>f19</b> = antes do toque; <b>f20</b> = estado final; a pausa não abre (<code>paused=false</code>), tabuleiro rodando. O toque não “vaza” para o botão que estava naquele lugar.</p></div>
    <div class="skip"><h4>C · toque no botão de pausa</h4><video src="pulo_c.mp4" poster="poster_c.png" controls preload="metadata" playsinline></video><img class="strip" src="contato_pulo_c.png" alt="Quadros do pulo C: f19, f20, f26, f40, f60"><p><b>f19</b> = antes do toque; <b>f20</b> = estado final com blocos e HUD completos e <code>paused=false</code>; <b>f26–f60</b> = tabuleiro rodando.</p></div>
  </div>

  <h2>5. Folhas de quadros (auditoria quadro a quadro)</h2>
  <p class="sub">Quadros extraídos das quatro gravações principais (30 fps). Em vermelho, quadros com defeito da entrada atual; em creme, marcos; em verde, o primeiro quadro já no estado final.</p>
  <figure class="wrapimg"><img src="contato_atual.png" alt="Folha de quadros da entrada atual"><figcaption><b>Atual:</b> f0 HUD pronta + areia sobre blocos, f0–f42 tabuleiro cortado, f54–f66 pilares translúcidos/cortados, f69 início da subida; sem pular.</figcaption></figure>
  <figure class="wrapimg"><img src="contato_a.png" alt="Folha de quadros da opção A"><figcaption><b>A — Papiro Desenrolado:</b> rolo/câmera parada; estado final em f46 (1,53 s).</figcaption></figure>
  <figure class="wrapimg"><img src="contato_b.png" alt="Folha de quadros da opção B"><figcaption><b>B — Sopro do Deserto:</b> rajada em 3 dunas + cartões no vento; estado final em f34 (1,13 s).</figcaption></figure>
  <figure class="wrapimg"><img src="contato_c.png" alt="Folha de quadros da opção C"><figcaption><b>C — Despertar dos Blocos:</b> onda de blocos + HUD florescendo do retrato; estado final em f45 (1,50 s).</figcaption></figure>

  <h2>6. Como as opções funcionam no código</h2>
  <ul>
    <li><b>Só pela flag:</b> <code>--intro=a|b|c</code> na linha de comando (<code>tests/probe_intro_video.gd</code> e <code>tests/test_intro.gd</code> usam a mesma). Sem a flag, <code>_play_intro()</code> roda exatamente o código atual; nada foi adicionado aos Ajustes.</li>
    <li><b>Controladores:</b> <code>scripts/ui/intro_base.gd</code> (casco comum), <code>scripts/ui/intro_a.gd</code>, <code>intro_b.gd</code>, <code>intro_c.gd</code>. São <code>Node</code>s filhos do jogo, com <code>_process</code> próprio, que desligam sozinhos com <code>queue_free()</code> no fim ou no pulo. Nada fica rodando depois da entrada.</li>
    <li><b>HUD B preparada para a coreografia:</b> em <code>_build_hud()</code> a faixa ganhou uma janela de recorte (<code>hudb_band_clip</code>), o placar um slot (<code>hudb_score_slot</code>), o retrato um slot (<code>hudb_portrait_slot</code>) e os 4 cartões do pilar esquerdo viraram 4 DrawBoxes filhos (<code>hudb_left_cards</code>). Em repouso as posições, rotações, pivôs e escalas são exatamente os de antes (o interior do placar e do retrato continua com o mesmo pop/bob do <code>_process</code>).</li>
    <li><b>Entrada bloqueada:</b> <code>_play_intro_option_from_flag()</code> deixa <code>intro=0</code> (câmera parada), <code>board.running=false</code>, instala um bloqueador de tela cheia (<code>intro_blocker</code>) que captura o toque e chama <code>skip_intro()</code>; <code>_toggle_pause()</code> ignora cliques enquanto <code>intro_active</code>.</li>
    <li><b>Fim (natural ou pulo):</b> o controlador aplica o estado final (todas as posições/rotações/escalas/α nos valores de repouso, faixa inteira visível, overlays removidos), <code>_end_intro_option()</code> limpa o hook, libera o bloqueador, <code>board.running=true</code> e <code>board.rise_pause=0,35</code>. Em C o hook de pose (<code>intro_piece_hook</code> em <code>_pose_piece()</code>) devolve a pose normal e é limpo.</li>
    <li><b>Blocos em C:</b> o hook devolve <code>[pos, rot, scale]</code> só durante a onda (cada célula tem atraso por coluna/linha; a pose lógica <code>P.pos/P.rot/P.sc</code> continua sendo a normal); depois de 0,82 s devolve <code>[]</code>. Os blocos fora da onda e a linha de prévia (<code>next_mis</code>) não mudam.</li>
    <li><b>Overlays 2D:</b> A desenha o rolo (e seu recolhimento) num DrawBox na <code>hud</code>; B desenha as 3 dunas, cristas, redemoinhos, riscos e grãos num DrawBox numa <code>CanvasLayer</code> 4 (abaixo da HUD, acima do cenário); C desenha os anéis dourados também na layer 4. Tudo é vetorial no canvas, sem Particle nodes, sem shaders novos e sem texturas importadas.</li>
    <li><b>Orçamento de modelos:</b> 0 modelos novos, 0 triângulos adicionais; os modelos existentes (pilares, blocos, poço) não foram alterados.</li>
  </ul>

  <h2>7. Verificação e auditoria</h2>
  <ul>
    <li><b>Vídeos:</b> 7 MP4 (4 principais + 3 de pulo) em H.264 + AAC 48 kHz estéreo, 450×800, 30 fps; todos decodificam sem erro (<code>ffmpeg -v error -i ... -f null -</code>).</li>
    <li><b>Auditoria visual:</b> as quatro gravações principais foram conferidas quadro a quadro pelas folhas de quadros e em ampliações nos momentos-chave (quadro 0, meio, transições, estado final). Nas três opções: nenhum quadro com HUD B pronta em f0, nenhum bloco cortado por areia ou pela borda, nenhum elemento cortado fora do movimento de entrada, nenhum salto de câmera, nenhuma troca de luz; o estado final é o enquadramento de repouso com a HUD completa. Na atual, os defeitos estão nos itens 1–6 acima.</li>
    <li><b>Logs de estado por quadro:</b> <code>captures/intro_final/{{atual,a,b,c,skip_a,skip_b,skip_c}}/log.json</code> (gerados pelo probe a cada quadro). Confirmam, para A/B/C: quadro 0 com faixa zerada (A altura 0; B/C largura 0) e cartões/retrato/pilares com α=0; câmera em (3; −1,6; 30,4); <code>board.running=false</code>; primeiro quadro final em f46 / f34 / f45; estado final com todos os controles nos valores de repouso; nos pulos, quadro 20 já com <code>active=false</code>, <code>paused=false</code>, <code>board.running=true</code>.</li>
    <li><b>Teste novo <code>tests/test_intro.gd</code>:</b> 8 ok no modo atual (câmera desce, pilares entram depois, <code>skip_intro()</code> é no-op) e <b>23 ok por opção</b> (A, B, C): HUD oculta em f0, câmera parada, pausa ignorada, tabuleiro congelado, onda de blocos em C (blocos escondidos e estourados no meio da onda) vs. blocos intactos em A/B, fim natural com HUD nos lugares exatos, hook limpo, blocos na escala normal, clique real na pausa depois da entrada abre a pausa; pulo por toque real no botão de pausa (pula e não abre pausa) e no tabuleiro (pula e não arrasta).</li>
    <li><b>Renderização do padrão:</b> gravação nova da entrada atual sem flag foi comparada com a gravação anterior às mudanças: HUD de cima, retrato e pilar esquerdo idênticos (diferença só de antialiasing de fonte/boil de 1–2 px), câmera e tempos idênticos (intro 1,8 s; pilares em f54–f66; subida em f69).</li>
  </ul>
  <table>
    <thead><tr><th>Suíte (headless, --fresh)</th><th>Antes (baseline)</th><th>Depois</th></tr></thead>
    <tbody>
{test_rows}
      <tr><td><code>test_intro</code> (novo)</td><td class="dim">—</td><td class="ok">8 ok (atual) · 23 ok por opção (a/b/c), 0 falhas</td></tr>
      <tr><td><code>test_hud_digits</code> · <code>test_ui_motion</code> (novos, trabalho paralelo no working tree)</td><td class="dim">—</td><td class="ok">4 ok · 80 ok, 0 falhas</td></tr>
      <tr><td><code>test_text_layout</code> (scanner de layout, exit 1 por desenho)</td><td class="dim">300 avisos</td><td>302 avisos — as diferenças estão só em telas <code>journey_hud / journey_lose / journey_win / results</code>, alteradas por trabalho paralelo no working tree; contagens das telas de jogo/HUD iguais às do baseline</td></tr>
    </tbody>
  </table>
  <p class="note">Observação: durante as gravações, outra sessão alterava o repositório em paralelo (arquivos de mummy, jornada, HUD etc.). As gravações finais foram feitas depois de o jogo compilar sem erros de script; o teste de layout acima reflete o working tree compartilhado no momento da rodada.</p>

  <h2>8. Arquivos e comandos</h2>
  <ul>
    <li><b>Código:</b> <code>scripts/ui/intro_base.gd</code>, <code>scripts/ui/intro_a.gd</code>, <code>scripts/ui/intro_b.gd</code>, <code>scripts/ui/intro_c.gd</code>; mudanças de encaixe em <code>scripts/game_3d.gd</code> (<code>_play_intro</code>, <code>_play_intro_option_from_flag</code>, <code>_on_intro_blocker_input</code>, <code>skip_intro</code>, <code>_end_intro_option</code>, <code>_build_hud</code>, <code>_draw_spell_card</code>, <code>_sync_pieces</code>, <code>_pose_piece</code>, <code>_process</code>, <code>_toggle_pause</code>).</li>
    <li><b>Referências:</b> <code>docs/art-references.md</code>, seção 20 (fontes de match-3/puzzle mobile, papel recortado, papiro de Hunefer, rajada de areia, princípios de animação).</li>
    <li><b>Gravação (Movie Maker):</b> <code>godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 -s res://tests/probe_intro_video.gd -- --fresh [--intro=a|b|c] [--skip-frame=20 --tap=x,y] [--frames=150] [--log=log.json]</code>.</li>
    <li><b>Página:</b> <code>tools/art/make_intro_options_review.py</code> (gera MP4s, pôsteres, folhas de quadros, diagnóstico, comparativo, <code>metricas.json</code> e este HTML a partir de <code>captures/intro_final/</code>).</li>
    <li><b>Brutos:</b> <code>captures/intro_final/{{atual,a,b,c,skip_a,skip_b,skip_c}}/</code> (<code>intro.avi</code>, <code>f000.png</code>…, <code>log.json</code>, <code>run.log</code>).</li>
  </ul>

  <footer>Pasta <code>docs/art-previews/intro-options-2026-12-18/</code>: <code>index.html</code>, <code>atual.mp4</code>, <code>opcao_a_papiro.mp4</code>, <code>opcao_b_sopro.mp4</code>, <code>opcao_c_blocos.mp4</code>, <code>pulo_a.mp4</code>, <code>pulo_b.mp4</code>, <code>pulo_c.mp4</code>, <code>diagnostico_atual.png</code>, <code>comparativo_quadro0.png</code>, <code>contato_atual.png</code>, <code>contato_a.png</code>, <code>contato_b.png</code>, <code>contato_c.png</code>, <code>poster_*.png</code>, <code>metricas.json</code>. A entrada atual continua como padrão; nada foi comitado nem enviado. Aguardo seu julgamento: <b>A, B ou C</b>.</footer>
</div>
</body>
</html>
"""
    with open(os.path.join(OUT, "index.html"), "w", encoding="utf-8") as fh:
        fh.write(html)


def main():
    os.makedirs(OUT, exist_ok=True)
    for name, out in [("atual", "atual.mp4"), ("a", "opcao_a_papiro.mp4"), ("b", "opcao_b_sopro.mp4"),
                      ("c", "opcao_c_blocos.mp4"), ("skip_a", "pulo_a.mp4"), ("skip_b", "pulo_b.mp4"),
                      ("skip_c", "pulo_c.mp4")]:
        encode(name, out)
    make_poster()
    make_contacts()
    make_diagnosis()
    make_compare0()
    make_skip_sheets()
    metrics = build_metrics()
    build_page(metrics)
    print("built review in", OUT)
    for f in sorted(os.listdir(OUT)):
        if not f.endswith(".import"):
            print("  %-30s %10d bytes" % (f, os.path.getsize(os.path.join(OUT, f))))


if __name__ == "__main__":
    main()
