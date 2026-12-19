"""Builds the review page and media for the pre-game menu motion pilot (Egistone, 2026-12-18).

Input: Movie Maker recordings in captures/pre_game_motion/raw/*.avi + test logs in
       captures/baseline_tests/ (before) and captures/pre_game_motion/final_tests/ (after).
Output: docs/art-previews/pre-game-motion/ (mp4 videos, jpg stills/contact sheets, index.html).

State: round 2 (three languages on halftone/rashura behind --ui-motion=a|b|c). The round-3 delivery
(constant scribbles on the options, option A only) was removed at the creator's request: its code,
tests, probe clip, raw recording, docs section and page media are gone; A was re-recorded from the
restored round-2 code.

Run: python tools/art/make_pre_game_motion_review.py
"""
import glob
import hashlib
import html
import os
import re
import shutil
import subprocess
import tempfile
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
RAW = os.path.join(ROOT, "captures", "pre_game_motion", "raw")
LOGS = os.path.join(ROOT, "captures", "pre_game_motion", "logs")
OUT = os.path.join(ROOT, "docs", "art-previews", "pre-game-motion")
VID = os.path.join(OUT, "videos")
IMG = os.path.join(OUT, "img")

FONT_HEAD = os.path.join(ROOT, "assets", "fonts", "nilo", "CormorantGaramond_700Bold.ttf")
FONT_LATO = os.path.join(ROOT, "assets", "fonts", "nilo", "Lato_700Bold.ttf")
FONT_NUM = os.path.join(ROOT, "assets", "fonts", "nilo", "BarlowCondensed_700Bold.ttf")

BG = (18, 12, 9)
PANEL = (30, 21, 14)
BORDER = (70, 54, 40)
GOLD = (245, 191, 100)
CREAM = (250, 238, 214)
DIM = (196, 178, 150)

# ---------------------------------------------------------------- video map

VIDEOS = {
    # comparison pilot (same 12.43 s timeline)
    "atual_piloto": "baseline_pilot.avi",
    "opcao_a_piloto": "option_a_pilot.avi",
    "opcao_b_piloto": "option_b_pilot.avi",
    "opcao_c_piloto": "option_c_pilot.avi",
    # reduced motion (A, B and C produce byte-identical files)
    "reduzir_movimento": "reduce_a.avi",
    # diagnosis clips (before)
    "diag_menu": "baseline_diag_menu.avi",
    "diag_jornada": "baseline_diag_journey.avi",
    "diag_deuses": "baseline_diag_gods.avi",
    "diag_loja": "baseline_diag_altar.avi",
    "diag_conquistas": "baseline_diag_achievements.avi",
    "diag_ajustes": "baseline_diag_settings.avi",
    "diag_caminho": "baseline_diag_path.avi",
}


def run(cmd):
    subprocess.run(cmd, check=True)


def encode(key):
    src = os.path.join(RAW, VIDEOS[key])
    dst = os.path.join(VID, key + ".mp4")
    if os.path.exists(dst) and os.path.getmtime(dst) >= os.path.getmtime(src):
        return dst
    run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-i", src,
         "-c:v", "libx264", "-preset", "slow", "-crf", "18", "-pix_fmt", "yuv420p",
         "-movflags", "+faststart", "-an", dst])
    return dst


def grab(video, t, out_path, quality=2):
    cmd = ["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-ss", "%.3f" % t, "-i", video, "-frames:v", "1"]
    if out_path.lower().endswith(".jpg"):
        cmd += ["-q:v", str(quality)]
    cmd += [out_path]
    run(cmd)
    return out_path


def font(path, size):
    try:
        return ImageFont.truetype(path, size)
    except Exception:
        return ImageFont.load_default()


def wrap_px(draw, text, fnt, max_w):
    words = text.split()
    lines, cur = [], ""
    for w in words:
        trial = (cur + " " + w).strip()
        if not cur or draw.textlength(trial, font=fnt) <= max_w:
            cur = trial
        else:
            lines.append(cur)
            cur = w
    if cur:
        lines.append(cur)
    return lines


def fmt_t(t):
    return ("%.2f" % t).replace(".", ",") + " s"


def make_sheet(video, out_path, beats, cols=4, cell_w=236):
    """beats: list of (time, short_label). Renders labelled frames in a dark contact sheet."""
    tmp = tempfile.mkdtemp(prefix="sheet_")
    try:
        cell_h = int(round(cell_w * 1280.0 / 720.0))
        gap = 8
        probe = ImageDraw.Draw(Image.new("RGB", (8, 8), BG))
        f_time = font(FONT_NUM, 23)
        f_lab = font(FONT_LATO, 13)
        label_h = 56
        rows = (len(beats) + cols - 1) // cols
        Wpx = gap + cols * (cell_w + gap)
        Hpx = gap + rows * (cell_h + label_h + gap)
        sheet = Image.new("RGB", (Wpx, Hpx), BG)
        d = ImageDraw.Draw(sheet)
        for k, (t, label) in enumerate(beats):
            p = os.path.join(tmp, "f%02d.png" % k)
            grab(video, t, p)
            im = Image.open(p).convert("RGB").resize((cell_w, cell_h), Image.LANCZOS)
            r, c = divmod(k, cols)
            x = gap + c * (cell_w + gap)
            y = gap + r * (cell_h + label_h + gap)
            sheet.paste(im, (x, y))
            d.rectangle([x - 1, y - 1, x + cell_w, y + cell_h], outline=BORDER, width=1)
            d.text((x + 2, y + cell_h + 2), fmt_t(t), font=f_time, fill=GOLD)
            lines = wrap_px(probe, label, f_lab, cell_w - 4)[:2]
            ty = y + cell_h + 27
            for ln in lines:
                d.text((x + 2, ty), ln, font=f_lab, fill=CREAM)
                ty += 14
        sheet.save(out_path, quality=86)
    finally:
        shutil.rmtree(tmp, ignore_errors=True)
    return out_path


# ---------------------------------------------------------------- stills & sheets (round 2)

STILLS = {
    "atual": {
        "source": "atual_piloto",
        "shots": [
            (0.25, "Entrada atual: só as fitas caem; pintura, título, regra, moeda e rodapé já estão prontos."),
            (1.90, "Ocioso atual: a tela inteira fica parada."),
            (2.12, "Pressionar Jornada (arrastando para fora): só a sombra de pressionado; sem som, sem retorno animado."),
            (7.13, "Transição atual: wipe de tinta chapado (0,16 s para cobrir, troca, 0,20 s para abrir) cobrindo o título."),
            (7.30, "O wipe abre e a Jornada surge por baixo com os próprios drops."),
            (9.50, "Volta: o mesmo wipe de tinta cobrindo a Jornada; o título reconstruído refaz o drop das fitas."),
        ],
        "sheet": [
            (0.20, "fitas começam a cair (só elas)"), (0.60, "fitas pousam; resto já estava pronto"),
            (1.90, "repouso: tela parada"), (2.12, "pressão em Jornada: só sombra"),
            (3.32, "pressão em Desafio diário"), (4.52, "pressão em Deuses (rodapé): nenhuma mudança visual"),
            (6.32, "pressão em Ajustes (rodapé)"), (7.13, "wipe de tinta cobre o título"),
            (7.30, "wipe abre para a Jornada"), (8.05, "Jornada"), (9.50, "volta: wipe de tinta cobre"),
            (9.70, "título reconstruído (fitas refazem o drop)"),
        ],
        "poster": 1.90,
    },
    "a": {
        "source": "opcao_a_piloto",
        "shots": [
            (0.10, "A — a pintura imprime no papel por retícula de halftone; o sol já nasce com halo de pontos."),
            (0.20, "A — o wordmark imprime em retícula da esquerda para a direita; duas placas-fantasma (carmim + ouro) atrás dele convergem para o registro."),
            (0.70, "A — regra, moeda (0→80) e fitas imprimem por máscaras de halftone, uma após a outra; o rodapé vem em retícula."),
            (1.53, "A — repouso: o halo de pontos do sol pulsa devagar; as placas carmim/ouro ficam à deriva em torno do registro e a retícula respira."),
            (2.07, "A — pressão em Jornada: carimbo (afunda e achata) + anel de pontos de halftone espremidos das bordas, com aro de tinta; ao soltar volta com leve excesso."),
            (7.23, "A — transição: dissolução em duas placas de retícula (franja carmim + tinta) fecha a tela em pontos (0,25 s), troca e abre revelando a Jornada com os pontos encolhendo (0,32 s)."),
            (9.80, "A — volta: a mesma dissolução de halftone com o sentido invertido; a Jornada vira pontos, o título reimprime e as placas voltam a se registrar."),
        ],
        "sheet": [
            (0.10, "pintura imprime em retícula de pontos"), (0.20, "placas-fantasma carmim/ouro convergem"),
            (0.40, "wordmark impresso + registro"), (0.60, "regra e moeda 0→80 imprimem"),
            (0.70, "fitas imprimem por halftone"), (1.00, "dica, rodapé e pictogramas em retícula"),
            (1.53, "repouso: halo de pontos + placas à deriva"), (2.07, "pressão em Jornada: carimbo + anel de pontos"),
            (4.33, "pressão em Deuses: anel de pontos no rodapé"), (7.20, "dissolução fecha em pontos"),
            (7.40, "revela Jornada com pontos encolhendo"), (7.70, "Jornada"),
            (9.63, "volta: dissolução em retícula"), (9.80, "título reimprime em pontos"),
        ],
        "poster": 1.53,
    },
    "b": {
        "source": "opcao_b_piloto",
        "shots": [
            (0.10, "B — a prancha escura de scratchboard (hachura diagonal fina) é raspada da esquerda para a direita; uma frente de pentes brancos irregulares revela a pintura."),
            (0.27, "B — a pintura aparece; o wordmark ganha hachura da esquerda para a direita e já traz a sombra hachurada sépia atrás."),
            (0.80, "B — regra e moeda (0→80) hachuram; as fitas (0,60 · 0,70 · 0,80 s) e o rodapé surgem por pente de hachura, com contorno e sombra em traço."),
            (1.53, "B — repouso: as sombras hachuradas do wordmark e das fitas “fervem” a 8 fps, como redesenho à mão."),
            (2.07, "B — pressão em Jornada: contorno de lápis em duas passadas ao redor do botão + sombra hachurada que cresce atrás (sem cobrir o rótulo); a fita inclina de leve e achata."),
            (7.27, "B — transição: prancha de scratchboard varre a tela atrás de um pente de dentes (0,22 s), cobre, troca e é raspada de volta (0,30 s) revelando a Jornada."),
            (9.80, "B — volta: a prancha raspa a Jornada e revela o título, que hachura, assenta e volta a ferver as sombras."),
        ],
        "sheet": [
            (0.07, "prancha cobre a entrada"), (0.10, "pente branco raspa a prancha"),
            (0.20, "pintura revelada; wordmark hachura"), (0.40, "wordmark + sombra hachurada"),
            (0.60, "regra e moeda 0→80"), (0.70, "fitas hachuram em sequência"),
            (1.00, "rodapé e pictogramas"), (1.53, "repouso: sombras fervem a 8 fps"),
            (2.07, "pressão: contorno 2 passadas + sombra cresce"), (4.33, "pressão em Deuses: contorno + sombra"),
            (7.17, "prancha cobre atrás do pente"), (7.27, "cobertura total"),
            (7.37, "prancha sendo raspada"), (7.63, "Jornada"),
            (9.63, "volta: prancha raspa"), (9.80, "título sendo raspado"),
        ],
        "poster": 1.53,
    },
    "c": {
        "source": "opcao_c_piloto",
        "shots": [
            (0.13, "C — o wordmark “bate”: antecipa (0,94×, 1°), estoura (1,058×, -0,6°) e assenta, com faixa Ben-Day dourada atrás e a coroa de raios-hachura no sol."),
            (0.40, "C — a pintura entrou; regra e moeda (0→80) estampam; cada fita chega com faixa Ben-Day e explosão de hachura + pontos atrás (0,32 · 0,42 · 0,52 s)."),
            (0.90, "C — o rodapé sobe e os pictogramas entram em staccato, enquanto as últimas faixas e estouros somem."),
            (1.53, "C — repouso: a coroa de 24 raios-hachura no sol gira devagar, “ferve” a 8 fps e solta um anel de pontos Ben-Day a cada ~5 s."),
            (2.07, "C — pressão em Jornada: soco (0,90×, 2°) + explosão de hachura e 8 pontos Ben-Day com aro de tinta ao redor das bordas; ao soltar volta com excesso."),
            (7.27, "C — transição: duas páginas-painel de Ben-Day (carmim em cima, lápis-lazúli embaixo) fecham em 0,16 s; 2 quadros de estouro radial creme (escala por Settings.flash_scale()); abrem em 0,20 s."),
            (9.60, "C — volta: os painéis fecham a Jornada, estouram e abrem para o título, que bate e chama as fitas com faixas e estouros de novo."),
        ],
        "sheet": [
            (0.10, "wordmark antecipa (0,94×)"), (0.20, "faixa Ben-Day atrás do wordmark"),
            (0.37, "Jornada com faixa + estouro"), (0.47, "Infinito com faixa + estouro"),
            (0.57, "Desafio diário com faixa"), (0.90, "rodapé e pictogramas entram"),
            (1.53, "repouso: coroa de hachura no sol"), (2.07, "pressão: soco + estouro de hachura/pontos"),
            (4.33, "pressão em Deuses: estouro"), (7.13, "painéis fecham"),
            (7.20, "painéis fechados em Ben-Day"), (7.25, "estouro radial creme (2 quadros)"),
            (7.40, "painéis abrem para Jornada"), (9.53, "volta: painéis fechados"),
            (9.60, "volta: estouro radial"), (9.70, "título revelado (entra batendo)"),
        ],
        "poster": 1.53,
    },
    "reduzir": {
        "source": "reduzir_movimento",
        "shots": [
            (0.13, "Reduzir movimento: a entrada é só um fade curto (0,15 s de opacidade); sem retícula, sem hachura, sem deslocamento nem escala."),
            (0.40, "Assentado, parado — nenhum laço ocioso (sem halo pulsando, sem placas à deriva, sem fervura)."),
            (2.07, "Pressão em Jornada: só o som existente; nenhum movimento, nenhum anel de pontos, nenhum contorno."),
            (7.23, "Transição: dissolução curta de tinta (0,10 s para cobrir, troca, 0,13 s para revelar), sem pontos, sem pente, sem painel."),
            (9.63, "Volta: o mesmo fade de tinta, tudo parado."),
            (11.00, "Título parado até o fim."),
        ],
        "sheet": [
            (0.03, "fade de entrada"), (0.13, "fade"), (0.40, "assentado, parado"),
            (1.53, "repouso = parado"), (2.07, "pressão não move"), (4.33, "pressão não move"),
            (7.13, "fade cobre o título"), (7.23, "fade revela Jornada"), (7.60, "Jornada parada"),
            (9.63, "fade de volta"), (9.80, "título parado"), (11.00, "parado"),
        ],
        "poster": 0.40,
    },
}

DIAG = [
    ("diag_menu", "Menu principal", "0,0–0,5 s: só as fitas caem. 2,0–6,8 s: pressão nos 8 botões (sombra de pressionado nas fitas; rodapé e regra sem reação; sem som). Nada se move em repouso."),
    ("diag_jornada", "Mapa da Jornada", "Cabeçalho, pintura e caminho prontos; portais e discos caem em cascata. Só o próximo estágio pulsa (1,07 constante). Rolagem sem paralaxe. Tocar estágio não dá feedback."),
    ("diag_deuses", "Seleção de deus", "Tudo pronto na entrada. Seta → Ísis troca figura, nome, título, descrição e botão no mesmo quadro. Retrato → Rá idem. Sem som de UI."),
    ("diag_loja", "Loja (Altar)", "Santuário cai; pedras e botão prontos; 24 relíquias em cascata. Tocar relíquia mostra o toast (único toque animado). Girar = wipe + reconstrução com moeda 80→55 e banner prontos; a relíquia nova não aparece."),
    ("diag_conquistas", "Conquistas", "Títulos e cabeçalho prontos; chips caem; 40 linhas deslizam em cascata. Trocar categoria reconstrói tudo no mesmo quadro. Contador, bônus e barras estáticos."),
    ("diag_ajustes", "Ajustes", "Linhas deslizam (0,25 + 0,06 s). Ligar/desligar troca o texto seco; só controles de valor tocam Control-A. Slider só move o botão. “Reduzir movimento” mora aqui."),
    ("diag_caminho", "Caminho entre as telas", "Título → Jornada → Deuses → Altar → Conquistas → Ajustes → título: todas as travessias usam o mesmo wipe de tinta (0,16 s + 0,20 s); trocas dentro de uma tela não têm transição."),
]

# ---------------------------------------------------------------- tests table


def parse_test_log(path):
    if not os.path.exists(path):
        return None
    txt = open(path, encoding="utf-8", errors="replace").read()
    lines = [l.strip() for l in txt.splitlines() if l.startswith("RESULT:")]
    if lines:
        return lines[-1][len("RESULT:"):].strip()
    if "TIMEOUT" in txt:
        return "TIMEOUT"
    errs = re.findall(r"SCRIPT ERROR:.*", txt)
    if errs:
        return "erro: " + errs[0][:70]
    return "(sem linha RESULT)"


def test_rows():
    before_dir = os.path.join(ROOT, "captures", "baseline_tests")
    after_dir = os.path.join(ROOT, "captures", "pre_game_motion", "final_tests")
    names = sorted({os.path.splitext(os.path.basename(p))[0] for p in glob.glob(os.path.join(after_dir, "test_*.log"))}
                   | {os.path.splitext(os.path.basename(p))[0] for p in glob.glob(os.path.join(before_dir, "test_*.log"))})
    rows = []
    extra = {
        "test_hud_digits": "outra frente (dígitos da HUD)",
        "test_intro": "outra frente (intro da partida)",
        "test_resume": "outra frente",
        "test_journey_3d": "outra frente",
        "test_relics_new": "outra frente",
        "test_wave0": "outra frente",
        "test_wave1": "outra frente",
        "test_ui_motion": "este trabalho (piloto de movimento)",
    }
    for n in names:
        b = parse_test_log(os.path.join(before_dir, n + ".log"))
        a = parse_test_log(os.path.join(after_dir, n + ".log"))
        rows.append((n, b, a, extra.get(n, "")))
    return rows


# ---------------------------------------------------------------- build

def build():
    for d in (VID, IMG):
        if os.path.isdir(d):
            shutil.rmtree(d)
        os.makedirs(d, exist_ok=True)
    # 1. encode videos
    for key in VIDEOS:
        encode(key)
    # 2. stills, posters, sheets
    for tag, spec in STILLS.items():
        src = os.path.join(VID, spec["source"] + ".mp4")
        shots = []
        for i, (t, caption) in enumerate(spec["shots"]):
            name = "%s_%02d.jpg" % (tag, i + 1)
            grab(src, t, os.path.join(IMG, name))
            shots.append(("img/" + name, t, caption))
        grab(src, spec["poster"], os.path.join(IMG, tag + "_poster.jpg"))
        make_sheet(src, os.path.join(IMG, tag + "_sheet.jpg"), spec["sheet"])
        spec["shot_files"] = shots
    diag_posters = {}
    for key, _title, _cap in DIAG:
        src = os.path.join(VID, key + ".mp4")
        grab(src, 3.2, os.path.join(IMG, key + "_poster.jpg"))
        diag_posters[key] = "img/" + key + "_poster.jpg"
    # 3. hashes of reduced motion files
    hsh = {}
    for k in ("reduce_a.avi", "reduce_b.avi", "reduce_c.avi"):
        p = os.path.join(RAW, k)
        if os.path.exists(p):
            hsh[k] = hashlib.sha256(open(p, "rb").read()).hexdigest()
    # 4. logs evidence
    pilot_logs = []
    for name in ("baseline_pilot", "option_a_pilot", "option_b_pilot", "option_c_pilot"):
        lp = os.path.join(LOGS, name + ".log")
        if os.path.exists(lp):
            for line in open(lp, encoding="utf-8", errors="replace"):
                if "CLIP DONE" in line:
                    pilot_logs.append(line.strip())
    pilot_log = " · ".join(pilot_logs)
    # 5. test table
    rows = test_rows()
    test_html = []
    ok_final = 0
    for n, b, a, note in rows:
        label = n
        if n == "test_text_layout":
            label = "test_text_layout (layout de texto)"
        elif n == "test_ui_sfx":
            label = "test_ui_sfx (sons de UI)"
        elif n == "test_ui_motion":
            label = "test_ui_motion (movimento das telas)"
        b_txt = b if b else "— (não existia)"
        a_txt = a if a else "—"
        cls = ""
        if a and ("0 failures" in a):
            cls = "pass"
            ok_final += 1
        elif a and "violations" in a:
            cls = "warn"
        elif a:
            cls = "fail"
        test_html.append(
            "<tr><td><code>%s</code>%s</td><td>%s</td><td class='%s'>%s</td></tr>" % (
                html.escape(label), (" <span class='small'>%s</span>" % html.escape(note)) if note else "",
                html.escape(b_txt), cls, html.escape(a_txt)))
    tests_table = "\n".join(test_html)

    def still_block(tag):
        out = []
        for path, t, cap in STILLS[tag]["shot_files"]:
            out.append(
                "<figure class='still'><img src='%s' alt='%s' loading='lazy'><figcaption><b>%s</b> %s</figcaption></figure>" % (
                    path, html.escape(cap), fmt_t(t), html.escape(cap)))
        return "\n".join(out)

    def card(tag, key, title, tagline, desc, beats):
        shots_html = ""
        if tag in ("a", "b", "c"):
            shots_html = "<div class='stills'>%s</div>" % still_block(tag)
        elif tag == "atual":
            shots_html = "<div class='stills three'>%s</div>" % still_block(tag)
        return """
<article class="opt">
  <div class="opt-head">
    <div><h3>%(title)s</h3><p class="tag">%(tagline)s</p></div>
  </div>
  <video src="videos/%(key)s.mp4" poster="img/%(tag)s_poster.jpg" controls preload="metadata" playsinline></video>
  <p class="desc">%(desc)s</p>
  <p class="beats"><b>Marcos:</b> %(beats)s</p>
  <figure><img src="img/%(tag)s_sheet.jpg" alt="Contact sheet — %(title)s" loading="lazy"><figcaption>Quadros reais do vídeo (Movie Maker, 30 fps), com o tempo de cada momento.</figcaption></figure>
  %(shots)s
</article>""" % {
            "title": title, "tagline": tagline, "tag": tag, "key": key, "desc": desc, "beats": beats,
            "shots": shots_html,
        }

    cards_html = "\n".join([
        card("atual", "atual_piloto", "Estado atual (sem flag)", "o que existe hoje: fitas caindo + wipe",
             "Só as três fitas caem na entrada; pintura, wordmark, regra, moeda, dica e rodapé já estão prontos. Pressionar qualquer botão do título não move nem toca som (só a sombra de pressionado das fitas); a transição é o wipe de tinta chapado e, na volta, o título refaz o drop das fitas. É a base de comparação.",
             "0,0–0,5 s fitas caem → 2,0–6,8 s pressão nos 8 botões sem reação → 7,4 s wipe → 7,6–9,6 s Jornada → 9,6 s wipe de volta → 10,4 s título reconstruído."),
        card("a", "opcao_a_piloto", "A — Trama", "riso/halftone: tudo é impresso em retícula de pontos",
             "A pintura imprime no papel por retícula de halftone (0,52 s). O wordmark EGISTONE imprime em pontos da esquerda para a direita enquanto duas placas-fantasma de retícula (carmim + ouro) atrás dele convergem para o registro. Regra e moeda (contando 0→80) imprimem; as três fitas, a dica, o rodapé e os pictogramas surgem por máscaras de halftone, uma após a outra. Ocioso: o halo de retícula do sol pulsa devagar; as placas carmim/ouro ficam à deriva em torno do registro e a fase da retícula respira. Toque: carimbo (a peça afunda e achata) + anel de pontos de halftone espremidos das bordas, com aro de tinta; ao soltar, volta com pequeno excesso. Transição: dissolução em duas placas de retícula (franja carmim + tinta) fecha a tela em pontos (0,25 s), troca, e abre revelando Jornada com os pontos encolhendo (0,32 s); na volta o sentido inverte.",
             "0,0–0,52 s pintura imprime em retícula → 0,12–0,56 s placas carmim/ouro convergem + wordmark imprime → 0,44–0,92 s regra, moeda 0→80 → 0,56 / 0,65 / 0,74 s fitas imprimem → 0,94–1,22 s rodapé e dica → 1,04+ pictogramas → 1,62 s ocioso → 2,0–6,8 s pressões com anel de pontos → 7,03 s toque → fecha 0,25 s → revela 0,32 s."),
        card("b", "opcao_b_piloto", "B — Rashura", "scratchboard/hachura: raspar a prancha escura, hachurar tudo",
             "Uma prancha escura de scratchboard (hachura diagonal fina) cobre a tela e é raspada da esquerda para a direita (0,46 s) por uma frente de pentes brancos irregulares, revelando a pintura. O wordmark ganha hachura da esquerda para a direita e traz uma sombra hachurada sépia atrás; a regra, a moeda (0→80), as três fitas, a dica, o rodapé e os pictogramas surgem pelo mesmo pente de hachura, cada peça com seu contorno e sombra em traço. Ocioso: todas as hachuras “fervem” a 8 fps (a fase é redesenhada a cada 0,125 s), como desenho animado à mão. Toque: contorno de lápis em duas passadas trêmulas ao redor do botão + sombra hachurada que cresce atrás (sem cobrir o rótulo); a fita inclina de leve e achata. Transição: a prancha de scratchboard varre a tela atrás de um pente de dentes (0,22 s), cobre, troca, e é raspada de volta (0,30 s) revelando a nova tela.",
             "0,0–0,46 s prancha é raspada por pente branco → 0,12–0,56 s wordmark hachura (sombra sépia) → 0,46–0,92 s regra, moeda 0→80 → 0,60 / 0,70 / 0,80 s fitas hachuram → 0,98–1,24 s rodapé e dica → 1,10+ pictogramas → 1,70 s ocioso (fervura 8 fps) → 2,0–6,8 s pressões com contorno em 2 passadas + sombra → 7,03 s toque → cobre 0,22 s → raspa 0,30 s."),
        card("c", "opcao_c_piloto", "C — Clichê", "quadrinhos: Ben-Day, impacto e batida",
             "O wordmark “bate”: antecipa (0,94×, 1°), estoura (1,058×, -0,6°) e assenta, com uma faixa Ben-Day dourada varrendo atrás e a coroa de raios-hachura no sol. Regra e moeda (0→80) estampam; cada fita chega voando com uma faixa Ben-Day e uma explosão de hachura + pontos atrás de si; o rodapé sobe e os pictogramas entram em staccato. Ocioso: a coroa de 24 raios-hachura alternando carmim/sépia gira devagar (240 s por volta), “ferve” a 8 fps e solta um anel de 40 pontos Ben-Day a cada ~5 s. Toque: soco (escala + inclinação) + explosão de hachura e 8 pontos Ben-Day com aro de tinta ao redor das bordas; ao soltar volta com excesso. Transição: duas páginas-painel de Ben-Day (carmim em cima, lápis-lazúli embaixo, bordas de tinta + hachura) fecham em 0,16 s, trocam, recebem 2 quadros de estouro radial creme (escala por Settings.flash_scale(); desligado = sem estouro) e abrem em 0,20 s.",
             "0,04–0,37 s wordmark bate e assenta (faixa Ben-Day + impacto) → 0,16 s flare da coroa → 0,25–0,58 s regra e moeda 0→80 → 0,32 / 0,42 / 0,52 s fitas com faixa + estouro → 0,76–1,00 s rodapé e dica → 0,84+ pictogramas → 1,55 s ocioso (coroa gira/ferve + anel) → 2,0–6,8 s pressões com soco + estouro → 7,03 s toque → fecha 0,16 s → 2 quadros de estouro → abre 0,20 s."),
    ])

    diag_videos_html = "\n".join(
        """<article class="diag"><h3>%s</h3><video src="videos/%s.mp4" poster="%s" controls preload="metadata" playsinline></video><p>%s</p></article>""" % (
            html.escape(title), key, diag_posters[key], html.escape(cap)) for key, title, cap in DIAG)

    reduce_shots = "<div class='stills three'>%s</div>" % still_block("reduzir")
    hash_note = ""
    if hsh:
        same = len(set(hsh.values())) == 1
        hash_note = "SHA-256 dos três AVI (A, B, C): <code>%s</code>%s" % (
            list(hsh.values())[0], " — idênticos byte a byte." if same else " (arquivos: %s)" % ", ".join("%s=%s" % (k, v[:10]) for k, v in hsh.items()))

    page = HTML_TEMPLATE
    page = page.replace("%%CARDS%%", cards_html)
    page = page.replace("%%DIAG_VIDEOS%%", diag_videos_html)
    page = page.replace("%%REDUCE_SHOTS%%", reduce_shots)
    page = page.replace("%%HASH_NOTE%%", hash_note)
    page = page.replace("%%TESTS_TABLE%%", tests_table)
    page = page.replace("%%PILOT_LOG%%", html.escape(pilot_log))
    page = page.replace("%%TESTS_OK%%", str(ok_final))
    page = page.replace("%%N_TESTS%%", str(len(rows)))
    before_tl = parse_test_log(os.path.join(ROOT, "captures", "baseline_tests", "test_text_layout.log")) or "—"
    after_tl = parse_test_log(os.path.join(ROOT, "captures", "pre_game_motion", "final_tests", "test_text_layout.log")) or "—"
    tl_note = ("O <code>test_text_layout</code> já terminava com violações antes deste trabalho: <b>%s</b> no log de antes (18:31) e <b>%s</b> no log final. "
               "As diferenças de contagem estão só em <code>game/journey_lose</code>, <code>game/journey_win</code> e <code>game/results</code> (telas de resultado da Jornada, "
               "mexidas pela outra sessão que trabalha na intro/HUD); as telas do menu cobertas aqui (título, Jornada, Deuses, Loja, Conquistas, Ajustes, Créditos, toast e saída) "
               "têm exatamente as mesmas contagens do log de antes — este trabalho não introduziu nenhuma violação nova." % (
                   html.escape(before_tl), html.escape(after_tl)))
    page = page.replace("%%TL_NOTE%%", tl_note)
    out_html = os.path.join(OUT, "index.html")
    with open(out_html, "w", encoding="utf-8") as f:
        f.write(page)
    print("wrote", out_html, "| tests:", len(rows), "ok_final:", ok_final)


HTML_TEMPLATE = r"""<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone — movimento antes da partida · rodada 2: halftone, rashura e clichê (rodada 3 removida)</title>
<style>
:root { --ink:#120c09; --panel:#1c140d; --panel2:#22180f; --line:#4a3a2c; --gold:#f5bf64; --coral:#e07a2f; --carmim:#b64332; --cream:#f6ead0; --dim:#cdbf9f; --ok:#9ed6a1; --bad:#f08d7a; --warn:#f0cf7a; }
* { box-sizing:border-box; }
html { scroll-behavior:smooth; }
body { margin:0; background:var(--ink); color:var(--cream); font-family:"Lato","Segoe UI",system-ui,sans-serif; line-height:1.55; }
.wrap { max-width:1380px; margin:0 auto; padding:26px 22px 80px; }
header.top { border-bottom:1px solid var(--line); padding-bottom:18px; margin-bottom:16px; }
.kicker { font-size:13px; letter-spacing:.18em; text-transform:uppercase; color:var(--gold); margin:0 0 6px; }
h1 { font-family:"Cormorant Garamond",Georgia,serif; font-weight:700; font-size:clamp(28px,4vw,44px); line-height:1.1; color:var(--cream); margin:0 0 10px; }
h1 em { color:var(--gold); font-style:normal; }
.pill { display:inline-block; font-size:12.5px; letter-spacing:.08em; text-transform:uppercase; color:var(--ink); background:var(--gold); padding:4px 11px; border-radius:999px; margin-bottom:12px; font-weight:700; }
.pill.wait { background:var(--coral); }
.lead { max-width:1000px; color:var(--dim); font-size:16.5px; }
.lead b { color:var(--cream); }
nav.toc { display:flex; flex-wrap:wrap; gap:8px 14px; margin:14px 0 0; font-size:14px; }
nav.toc a { color:var(--gold); text-decoration:none; border-bottom:1px dashed rgba(245,191,100,.4); }
h2 { font-family:"Cormorant Garamond",Georgia,serif; font-weight:700; font-size:30px; color:var(--gold); margin:46px 0 6px; }
h2 small { font-family:"Lato",sans-serif; font-size:14px; color:var(--dim); font-weight:400; margin-left:8px; }
h3 { font-family:"Cormorant Garamond",Georgia,serif; font-weight:700; font-size:24px; line-height:1.15; color:var(--cream); margin:0 0 2px; }
.sub { color:var(--dim); margin:0 0 16px; max-width:1020px; font-size:15.5px; }
.sub b, .lead b { color:var(--cream); }
code { font-family:ui-monospace,Consolas,monospace; font-size:13.5px; background:#24190f; color:var(--cream); padding:1px 5px; border-radius:3px; }
.note { background:#20160e; border-left:3px solid var(--gold); padding:10px 14px; color:var(--dim); font-size:14.5px; margin:14px 0; }
.note b { color:var(--cream); }
.note.warn { border-left-color:var(--carmim); }
table { width:100%; border-collapse:collapse; font-size:13.8px; margin:12px 0 10px; }
th, td { text-align:left; padding:7px 8px; border-bottom:1px solid var(--line); vertical-align:top; }
th { color:var(--gold); font-weight:700; font-size:12.5px; letter-spacing:.04em; text-transform:uppercase; }
td { color:var(--cream); }
td.pass { color:var(--ok); }
td.fail { color:var(--bad); }
td.warn { color:var(--warn); }
.small { color:var(--dim); font-size:12px; font-weight:400; }
.tablewrap { overflow-x:auto; }
.video-grid { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(300px,100%), 1fr)); gap:20px; align-items:start; }
.opts4 { display:grid; grid-template-columns:repeat(2, minmax(0,1fr)); gap:22px; align-items:start; }
.opt, .diag { background:var(--panel); border:1px solid var(--line); border-radius:10px; padding:16px; }
.opt-head { display:flex; justify-content:space-between; align-items:flex-start; gap:10px; margin-bottom:4px; }
.tag { color:var(--gold); margin:0; font-size:14.5px; }
video { display:block; width:100%; max-width:340px; margin:12px auto 10px; background:#000; border:1px solid var(--line); border-radius:5px; aspect-ratio:9/16; }
.opt video { max-width:360px; }
.diag video { max-width:300px; }
.desc { margin:8px 0 8px; font-size:15px; }
.beats { margin:0 0 10px; color:var(--dim); font-size:13.8px; }
.beats b { color:var(--cream); }
figure { margin:12px 0 0; }
figure img { display:block; width:100%; height:auto; border:1px solid var(--line); border-radius:5px; background:#120c09; }
figcaption { color:var(--dim); font-size:12.5px; margin-top:6px; line-height:1.4; }
figcaption b { color:var(--gold); }
.stills { display:grid; grid-template-columns:repeat(3, minmax(0,1fr)); gap:10px; margin-top:10px; }
.stills figure { margin:0; }
.stills.three { grid-template-columns:repeat(3, minmax(0,1fr)); }
.stills figcaption { font-size:11.5px; }
.diag p { font-size:13.5px; color:var(--dim); margin:8px 0 0; }
.diag h3 { font-size:21px; }
.two { display:grid; grid-template-columns:minmax(0,1.15fr) minmax(0,0.85fr); gap:22px; align-items:start; }
.panel { background:var(--panel); border:1px solid var(--line); border-radius:10px; padding:16px; }
.panel h3 { font-size:22px; margin-bottom:6px; }
.panel p { font-size:14.5px; color:var(--dim); }
.panel p b { color:var(--cream); }
.reducebox { display:grid; grid-template-columns:minmax(260px, 340px) minmax(0,1fr); gap:22px; align-items:start; }
.reducebox .stills { grid-template-columns:repeat(2, minmax(0,1fr)); }
.reducebox video { max-width:320px; }
.check { color:var(--ok); }
ul.files { columns:2; color:var(--dim); font-size:14px; }
ul.files code { font-size:12.5px; }
pre { background:#0d0906; border:1px solid var(--line); border-radius:6px; padding:12px 14px; overflow:auto; color:var(--cream); font-size:13px; line-height:1.5; }
footer { margin-top:38px; padding-top:14px; border-top:1px solid var(--line); color:var(--dim); font-size:14px; }
footer a { color:var(--gold); }
@media (max-width: 1020px) { .opts4 { grid-template-columns:1fr; } .two, .reducebox { grid-template-columns:1fr; } }
@media (max-width: 700px) { .stills, .stills.three { grid-template-columns:repeat(2, minmax(0,1fr)); } }
</style>
</head>
<body>
<div class="wrap">
  <header class="top">
    <p class="kicker">Egistone · direção de movimento · telas antes da partida · rodada 2 (entrega restaurada) · 2026-12-19</p>
    <h1>Movimento antes da partida: <em>halftone, rashura e clichê</em> no menu principal (piloto)</h1>
    <span class="pill wait">Aguardando seu julgamento — nada foi ligado nos Ajustes nem nas outras telas</span>
    <p class="lead"><b>Rodada 3 removida a seu pedido:</b> a entrega anterior (rabiscos constantes nas opções, só em A) foi retirada inteira — código dos rabiscos em <code>scripts/ui/ui_motion.gd</code>, 3 verificações do teste, clipe <code>--clip=idle</code> e gravação <code>option_a_idle.avi</code>, <code>docs/art-references.md §24</code>, a nota da rodada 3 no diagnóstico, e os vídeos/imagens dela nesta página. A opção A voltou exatamente à versão da rodada 2 (riso/halftone, sem rabisco) e o piloto A foi gravado de novo; B e C seguem no código, intocadas, atrás de <code>--ui-motion=b|c</code>. Esta página é a da rodada 2. <b>Sem a flag, o jogo fica exatamente como está hoje.</b> Nada entra nos Ajustes do jogador.</p>
    <nav class="toc">
      <a href="#comparacao">Comparação (4 vídeos)</a><a href="#linguagens">As três linguagens</a><a href="#cobertura">Cobertura e som</a><a href="#reduzir">Reduzir movimento</a><a href="#diagnostico">Diagnóstico em vídeo (7)</a><a href="#testes">Testes</a><a href="#decisao">Decisão</a><a href="#fontes">Fontes</a><a href="#arquivos">Arquivos</a>
    </nav>
  </header>

  <section id="comparacao">
    <h2>Comparação lado a lado <small>mesmo roteiro de 12,43 s para o estado atual e para A, B e C</small></h2>
    <p class="sub">Os quatro vídeos abaixo foram gravados no <b>Godot 4.7.2 real</b> (Movie Maker, 720×1280, 30 fps, <code>--fresh</code> — save de teste, o save real nunca é tocado), em pt_BR. São silenciosos: o Movie Maker grava AVI sem áudio; o som de UI é verificado nos logs e nos testes (seção “Cobertura e som”). O roteiro é idêntico nos quatro: <b>entrada</b> (0–2 s) → <b>repouso</b> → <b>pressão em cada um dos 8 botões do título</b>, segurando e arrastando para fora para mostrar pressão e retorno sem disparar a ação (2,0–6,8 s) → <b>toque real em Jornada</b> → <b>transição para a Jornada</b> (~7,2 s) → repouso na Jornada → <b>toque no voltar</b> → <b>transição de volta</b> (~9,5 s) → título assentado. Pause o vídeo em qualquer ponto ou abra as stills abaixo de cada card.</p>
    <div class="opts4">
%%CARDS%%
    </div>
    <div class="note warn"><b>Histórico das rodadas:</b> a rodada 1 (movimento suave genérico) foi desaprovada por você; as três opções foram refeitas na rodada 2 como linguagens de marca (halftone/riso, scratchboard/hachura, quadrinhos/Ben-Day) e são as que estão nesta página. A entrega da rodada 3 — rabiscos constantes nas opções, só em A — foi removida inteira a seu pedido (ver topo). A opção A aqui é a da rodada 2, sem nenhum rabisco.</div>
    <div class="note"><b>Escopo do piloto:</b> o título e a ida/volta para a Jornada são o piloto. O conteúdo da tela de Jornada (portais, discos, cabeçalho) e o botão voltar dela continuam como no estado atual até a sua escolha; a linguagem escolhida já traz o mecanismo de transição pronto para as demais telas.</div>
  </section>

  <section id="linguagens">
    <h2>As três linguagens em uma frase <small>três materiais de impressão/desenho — não são variações de easing da mesma ideia</small></h2>
    <div class="tablewrap"><table>
      <tr><th>Momento</th><th>A — Trama (riso/halftone)</th><th>B — Rashura (scratchboard/hachura)</th><th>C — Clichê (quadrinhos/Ben-Day)</th></tr>
      <tr><td><b>Ideia</b></td><td>Retícula de pontos e impressão fora de registro: tudo “imprime” no papel por halftone.</td><td>Prancha escura de scratchboard e lápis: tudo é raspado ou hachurado, com sombra em traço.</td><td>Quadrinho impresso: Ben-Day, impacto, batida e explosões de hachura + pontos.</td></tr>
      <tr><td><b>Herói da entrada</b></td><td>A pintura imprime em retícula (0,52 s) e o wordmark imprime em pontos com placas-fantasma carmim/ouro convergindo para o registro.</td><td>A prancha de scratchboard é raspada (0,46 s) por um pente branco; o wordmark ganha hachura e sombra sépia.</td><td>O wordmark bate (antecipa 0,94×, estoura 1,058×, assenta) com faixa Ben-Day dourada atrás e coroa de raios-hachura no sol.</td></tr>
      <tr><td><b>Sequência curta</b></td><td>Regra e moeda (0→80) imprimem (0,44–0,92 s) → fitas 0,56/0,65/0,74 s → dica e rodapé 0,94–1,22 s → pictogramas 1,04+.</td><td>Regra e moeda (0,46–0,92 s) → fitas hachuram 0,60/0,70/0,80 s → dica e rodapé 0,98–1,24 s → pictogramas 1,10+.</td><td>Regra e moeda (0,25–0,58 s) → fitas com faixa + estouro 0,32/0,42/0,52 s → rodapé 0,76 s → pictogramas 0,84+.</td></tr>
      <tr><td><b>Resposta ao toque (8 botões)</b></td><td>Carimbo (afunda 6 px, achata 0,955/0,95; rodapé 4 px) + anel de pontos de halftone espremidos das bordas (raio 5,2→2,8 px, aro de tinta, 0,34 s); volta com leve excesso.</td><td>Contorno de lápis em duas passadas trêmulas ao redor do botão + sombra hachurada que cresce atrás (0,12 s, sem cobrir o rótulo); a fita inclina 0,9° e achata; volta em 0,22 s.</td><td>Soco (fitas 0,90×, 2°, +5/+3 px; rodapé 0,86/0,84; regra 0,955/0,92) + explosão de hachura e 8 pontos Ben-Day com aro de tinta (0,32 s); volta com excesso (1,10 rodapé, 1,05 fita).</td></tr>
      <tr><td><b>Som</b></td><td colspan="3">Em todos os 8 botões: o som existente <code>Control-A</code> via <code>UiSfx.control()</code> (o mesmo que Ajustes já usa), sem criar nem editar WAV; a vibração existente continua. Logs dos pilotos: <code>%%PILOT_LOG%%</code> (8 demonstrações de pressão + 1 toque real = 9 toques em cada opção; no estado atual, 0).</td></tr>
      <tr><td><b>Transição</b></td><td>Dissolução de duas placas de retícula (<code>halftone_dissolve</code>): fecha 0,25 s com franja carmim + tinta, troca, revela 0,32 s com o sentido invertido e pontos encolhendo.</td><td>Prancha de scratchboard varre atrás de um pente de dentes (0,22 s), cobre, troca, e é raspada de volta (0,30 s) revelando a nova tela.</td><td>Duas páginas-painel de Ben-Day (carmim/lápis-lazúli, bordas de tinta + hachura) fecham 0,16 s, trocam, recebem 2 quadros de estouro radial creme (escala por <code>Settings.flash_scale()</code>; 0 = sem estouro) e abrem 0,20 s.</td></tr>
      <tr><td><b>Ocioso</b></td><td>Placas carmim/ouro à deriva (2,3–2,7 s) em torno do registro + fase da retícula 0→0,22→0 a cada 3 s; halo do sol em retícula pulsa 0,46↔0,64 em 3,1 s.</td><td>Fervura a 8 fps (quadro a cada 0,125 s) da fase de todas as hachuras (wordmark + fitas) — desenho animado à mão.</td><td>Coroa de 24 raios-hachura no sol gira em 240 s, ferve a 8 fps e dispara um anel de 40 pontos Ben-Day (espera 2,0 s, expande 1,15 s, pausa 2,2 s).</td></tr>
      <tr><td><b>Reduzir movimento</b></td><td colspan="3">Com “Reduzir movimento” ligado, as três linguagens caem no <b>mesmo caminho</b>: fade de opacidade de 0,15 s na entrada, nenhum laço ocioso, nenhum movimento no toque, transição = dissolução de tinta (0,10 s + 0,13 s). Os AVI de A, B e C saem idênticos byte a byte. Ver seção própria.</td></tr>
      <tr><td><b>Desempenho</b></td><td colspan="3">Só tweens em <code>offset_transform</code>/<code>modulate</code> e desenho vetorial (<code>_draw</code>) + shaders canvas leves (A: <code>halftone_bg</code>, <code>halftone_ghost</code>, <code>halftone_mask</code>, <code>sun_halftone</code>, <code>halftone_dissolve</code>; B: <code>scratchboard</code>, <code>hatch_mask</code>, <code>hatch_lines</code>; C: <code>benday_band</code>, <code>benday_panels</code> + <code>_draw</code>). Zero nós de partícula; zero texturas novas em disco.</td></tr>
    </table></div>
  </section>

  <section id="cobertura">
    <h2>Cobertura e verificação rápida</h2>
    <div class="tablewrap"><table>
      <tr><th>Requisito do brief</th><th>Como foi coberto</th></tr>
      <tr><td>Entrada coreografada: uma coisa principal e o resto em sequência curta</td><td>A: pintura + wordmark imprimem (0,12–0,56 s), resto até ~1,25 s. B: prancha raspada (0,46 s) + wordmark hachurado (0,12–0,56 s), resto até ~1,35 s. C: wordmark bate (0,04–0,37 s), fitas com faixa + estouro (0,32–0,77 s), resto até ~1,05 s.</td></tr>
      <tr><td>Resposta ao toque em todo botão: pressão, retorno, som existente via <code>ui_sfx</code></td><td>Os 8 botões do título (3 fitas, chip da regra do deus, 4 pictogramas do rodapé) têm <code>button_down</code>/<code>button_up</code>/<code>mouse_exited</code>/<code>mouse_entered</code> ligados; os vídeos mostram a resposta nos 8; o log de cada piloto registra <code>press_demos=8 buttons_found=8 control_plays=9</code>; <code>test_ui_motion</code> confere que cada botão toca o som e que a transformação volta ao repouso.</td></tr>
      <tr><td>Transição entre telas</td><td>Três transições próprias (dissolução de halftone, prancha raspada, painéis Ben-Day), ida e volta, com a troca de tela no ponto de cobertura total.</td></tr>
      <tr><td>Estado ocioso sutil, sem distrair</td><td>Halo/placas à deriva (A), fervura 8 fps das sombras hachuradas (B), coroa girando/fervendo + anel de pontos (C); nenhum botão se mexe em repouso.</td></tr>
      <tr><td>Respeito a “Reduzir movimento” nos Ajustes</td><td><code>Settings.reduce_motion()</code> lido em <code>scripts/ui/ui_motion.gd</code> (<code>UiMotion.reduce()</code>): entrada = fade 0,15 s; transição = dissolução de tinta 0,10 s + 0,13 s; nenhum laço ocioso; pressão só mantém som e estado padrão; nenhum efeito de retícula, hachura ou estouro. Vídeo e teste dedicados.</td></tr>
      <tr><td>Desempenho de celular fraco: tweens e shaders leves, sem partículas pesadas</td><td>Ver linha “Desempenho” acima; 0 nós de partícula; sem texturas novas em disco.</td></tr>
      <tr><td>As opções rodam só por flag (<code>--ui-motion=a|b|c</code>); nada entra nos Ajustes</td><td><code>UiMotion.mode()</code> lê <code>OS.get_cmdline_user_args()</code>; nenhuma chave nova em <code>Settings.DEFAULTS</code> (testado); sem a flag <code>UiMotion.active()</code> é falso e o menu segue o código de antes (o próprio vídeo “Estado atual” foi gravado sem flag).</td></tr>
    </table></div>
  </section>

  <section id="reduzir">
    <h2>Reduzir movimento <small>o mesmo piloto com a opção “Reduzir movimento” ligada (em memória)</small></h2>
    <p class="sub">As três linguagens respeitam a opção existente em <b>Ajustes → Jogo e acessibilidade → Reduzir movimento</b>. Com ela ligada, A, B e C produzem o mesmo resultado: a entrada é um fade de opacidade de 0,15 s, a transição é uma dissolução de tinta (0,10 s para escurecer, troca, 0,13 s para clarear), os laços ociosos não iniciam, a pressão não desloca nem escala nada e nenhum efeito de retícula, hachura, pente ou estouro aparece. Por isso os três arquivos gravados são idênticos; o vídeo abaixo é o resultado comum.</p>
    <div class="reducebox">
      <div>
        <video src="videos/reduzir_movimento.mp4" poster="img/reduzir_poster.jpg" controls preload="metadata" playsinline></video>
        <figure><img src="img/reduzir_sheet.jpg" alt="Contact sheet — reduzir movimento" loading="lazy"><figcaption>Mesmo roteiro de 12,43 s com “Reduzir movimento” ligado: só fades, nada desliza, escala, imprime, raspa ou estoura.</figcaption></figure>
      </div>
      <div class="panel">
        <h3>O que foi verificado</h3>
        <p><b>Vídeo:</b> este clipe foi gravado com <code>--clip=reduce --ui-motion=a</code>; <code>--ui-motion=b</code> e <code>--ui-motion=c</code> geraram AVI idênticos. <span class="check">%%HASH_NOTE%%</span></p>
        <p><b>Teste:</b> <code>tests/test_ui_motion.gd</code> roda os quatro modos (sem flag, a, b, c) com movimento normal e reduzido: no reduzido, a pressão não move a transformação, os botões continuam tocando o som existente e a transição termina só com dissolução.</p>
        <p><b>Ajustes:</b> a opção usada é a que já existe em <code>scripts/settings.gd</code> (<code>reduce_motion</code>, Auto/ligado/desligado). Nenhuma opção nova foi criada.</p>
        %%REDUCE_SHOTS%%
      </div>
    </div>
  </section>

  <section id="diagnostico">
    <h2>Diagnóstico em vídeo <small>as telas como estavam antes de qualquer mudança (sem flag), por tela e pelo caminho</small></h2>
    <p class="sub">Sete gravações reais do estado atual (Movie Maker, 720×1280, 30 fps, <code>--fresh</code>, pt_BR), feitas pela sonda <code>tests/probe_pre_game_motion.gd</code> com toque, arrasto, rolagem e slider reais. O documento completo, com a tabela por eixo (entrada, saída/transição, toque, foco/seleção, números/recompensas, ocioso) e os pontos observados, está em <a href="../../pre-game-motion-diagnosis.md" style="color:var(--gold)">docs/pre-game-motion-diagnosis.md</a>. Resumo: em todas as telas o desenho Nilo já existe, mas o movimento é pontual ou ausente — só fitas/portais/relíquias/linhas caem ou deslizam na entrada; botões do título e do rodapé não têm som nem animação; trocas internas (deus→deus, filtro de conquistas, giro do altar) não têm transição; números e recompensas aparecem prontos; nenhuma tela tem repouso.</p>
    <div class="video-grid">
%%DIAG_VIDEOS%%
    </div>
  </section>

  <section id="testes">
    <h2>Testes <small>antes (logs de 18/12 18:31, antes deste trabalho) e depois (logs finais desta entrega)</small></h2>
    <p class="sub">A suíte headless completa foi rodada de novo com <code>--fresh</code>. A tabela lê os logs reais: <code>captures/baseline_tests/*.log</code> (antes) e <code>captures/pre_game_motion/final_tests/*.log</code> (depois). <b>test_text_layout</b> e <b>test_ui_sfx</b> estão incluídos, como pedido. Logs marcados como “outra frente” são de testes criados por outra sessão que trabalha no repositório ao mesmo tempo (intro, HUD, jornada 3D) e não fazem parte deste trabalho.</p>
    <div class="tablewrap"><table>
      <tr><th>Teste</th><th>Antes (18:31)</th><th>Depois (final)</th></tr>
%%TESTS_TABLE%%
    </table></div>
    <div class="note"><b>Como ler:</b> %%TESTS_OK%% de %%N_TESTS%% arquivos de log terminam com “0 failures”. %%TL_NOTE%% O <code>test_ui_motion</code> é o teste novo deste trabalho (80 verificações: parsing da flag, 8 botões ligados, pressão/retorno, som em cada botão, transição de ida e volta, reduzir movimento).</div>
  </section>

  <section id="decisao">
    <h2>Decisão <small>sua, não minha</small></h2>
    <div class="panel">
      <h3>Estado após a remoção da rodada 3</h3>
      <p>A entrega da rodada 3 (rabiscos constantes nas opções, só em A) foi removida inteira a seu pedido: código, teste, clipe, gravação, documentação e mídias. A opção A voltou à versão da rodada 2 (riso/halftone, sem rabisco) e foi gravada de novo; B e C seguem no código, intocadas. As três continuam existindo apenas atrás de <code>--ui-motion=a|b|c</code>; sem a flag o jogo fica exatamente igual ao estado atual. Nenhum valor, cor, forma, tempo ou padrão novo entrou nos Ajustes do jogador. O piloto cobre o menu principal e a transição de ida e volta para a Jornada; o conteúdo da Jornada e o botão voltar dela continuam como no estado atual.</p>
      <p><b>Nada aqui está aprovado ou validado por mim:</b> eu gravei, auditei quadro a quadro em busca de defeitos e corrigi o que encontrei; quem julga o visual é você.</p>
    </div>
  </section>

  <section id="fontes">
    <h2>Referências reais pesquisadas <small>antes de desenhar; detalhes e citações em docs/art-references.md §23</small></h2>
    <div class="tablewrap"><table>
      <tr><th>Fonte</th><th>O que foi aprendido e usado</th></tr>
      <tr><td><a href="https://en.wikipedia.org/wiki/Halftone" style="color:var(--gold)">Wikipedia — Halftone</a> · <a href="https://studio-ity.com/cmyk-halftone" style="color:var(--gold)">Studio-ity — CMYK Halftone</a> · <a href="https://studio-ity.com/riso-vs-halftone" style="color:var(--gold)">Riso vs Halftone</a></td><td>Tom por área de ponto numa grade fixa; separação por canais com desregistro (“offset por canal”) para simular impressão manual; no riso cada camada é reticulada e impressa numa passada e o desregistro é o caráter. → <b>A “Trama”</b>: pintura e peças impressas por retícula, placas carmim/ouro fora de registro que convergem, anéis de pontos no toque, dissolução em duas placas de retícula.</td></tr>
      <tr><td><a href="https://en.wikipedia.org/wiki/Ben_Day_process" style="color:var(--gold)">Wikipedia — Ben Day process</a></td><td>Padrões de tinta (pontos, linhas, texturas) de tamanho e distribuição iguais numa área, usados em quadrinhos do século XX para sombra e cores secundárias; Lichtenstein ampliou; Spider-Verse usa Ben-Day visível. → <b>C “Clichê”</b>: faixas e painéis de Ben-Day, anel de pontos da coroa, pontos com aro nas explosões de toque e de impacto.</td></tr>
      <tr><td><a href="https://en.wikipedia.org/wiki/Scratchboard" style="color:var(--gold)">Wikipedia — Scratchboard</a> · <a href="https://en.wikipedia.org/wiki/Hatching" style="color:var(--gold)">Wikipedia — Hatching</a></td><td>Scratchboard: raspar a tinta escura (nanquim sobre caulim) para revelar a camada clara; o artista acrescenta realces; efeitos de stippling e hachura/cruz-hachura. Hachura: linhas paralelas próximas criam tom; cruz-hachura em camadas; o tom vem de quantidade, espessura e proximidade. → <b>B “Rashura”</b>: prancha escura raspada por pente branco, peças reveladas por pente de hachura, sombras hachuradas fervendo a 8 fps, contorno de lápis em duas passadas no toque.</td></tr>
      <tr><td><a href="https://foundry.com/insights/film-tv/graphic-look-in-comp-spiderman" style="color:var(--gold)">Foundry — Spider-Man: Into the Spider-Verse</a> · <a href="https://fxguide.com/fxfeatured/why-spider-verse-has-the-most-inventive-visuals-youll-see-this-year" style="color:var(--gold)">FXGuide</a> · <a href="https://polygon.com/2018/12/11/18136056/spider-man-into-the-spider-verse-movie-art-animation-style-visual-effects" style="color:var(--gold)">Polygon</a> · <a href="https://cartoonbrew.com/feature-film/if-its-not-broke-break-it-sony-imageworks-renegade-approach-to-spider-man-into-the-spider-verse-167321.html" style="color:var(--gold)">Cartoon Brew</a></td><td>Ferramentas de composição Hatcher e Thresher para pontos de retícula e hachura; versão digital de impressão 4 cores + cruz-hachura + halftone; transições de área feitas com padrão de pontos em vez de transição suave. → As três opções: retícula/hachura é <b>movimento</b> (pontos que imprimem, prancha que raspa/ferve, painéis de pontos que fecham), e A usa transição por padrão de pontos.</td></tr>
      <tr><td><a href="https://developer.mozilla.org/en-US/docs/Web/CSS/@media/prefers-reduced-motion" style="color:var(--gold)">MDN prefers-reduced-motion</a></td><td>Honrar a preferência removendo movimento não essencial; dissolução de opacidade é a troca segura. → Caminho “Reduzir movimento” igual para A, B e C (só fades), com AVI idênticos byte a byte.</td></tr>
    </table></div>
  </section>

  <section id="arquivos">
    <h2>Arquivos e como reproduzir</h2>
    <div class="two">
      <div class="panel">
        <h3>Arquivos novos / tocados</h3>
        <ul class="files">
          <li><code>scripts/ui/ui_motion.gd</code> — as três linguagens (rodada 2); código dos rabiscos da rodada 3 removido</li>
          <li><code>scripts/menu.gd</code> — ganchos em <code>_build_title</code> e <code>_cut</code> (sem flag, nada muda)</li>
          <li><code>assets/shaders/ui/halftone_{mask,bg,ghost,dissolve}.gdshader</code>, <code>sun_halftone.gdshader</code> — A</li>
          <li><code>assets/shaders/ui/hatch_{mask,lines}.gdshader</code>, <code>scratchboard.gdshader</code> — B</li>
          <li><code>assets/shaders/ui/benday_{band,panels}.gdshader</code> — C</li>
          <li><code>tests/probe_pre_game_motion.gd</code> — sonda de diagnóstico e piloto (clipe idle removido)</li>
          <li><code>tests/test_ui_motion.gd</code> — teste headless (80 verificações; checks da rodada 3 removidos)</li>
          <li><code>docs/pre-game-motion-diagnosis.md</code> — diagnóstico completo + escopo da rodada 2</li>
          <li><code>docs/art-references.md §23</code> — referências da rodada 2 (a §24 da rodada 3 foi removida)</li>
          <li><code>tools/art/make_pre_game_motion_review.py</code> — gera esta página</li>
          <li><code>captures/pre_game_motion/raw/*.avi</code> e <code>logs/*.log</code> — gravações e logs brutos</li>
        </ul>
      </div>
      <div class="panel">
        <h3>Comandos</h3>
        <pre># rodar o jogo com uma linguagem (sem a flag = estado atual)
godot --path . -- --fresh --ui-motion=a

# gravar o piloto (Movie Maker, 720x1280, 30 fps; sempre com --fresh)
godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 -s tests/probe_pre_game_motion.gd -- --fresh --clip=pilot --ui-motion=a

# diagnóstico de uma tela (sem flag)
godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 -s tests/probe_pre_game_motion.gd -- --fresh --clip=diag_jornada

# reduzir movimento (A, B e C saem idênticos)
godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 -s tests/probe_pre_game_motion.gd -- --fresh --clip=reduce --ui-motion=a

# testes
godot --headless --path . -s tests/test_ui_motion.gd -- --fresh</pre>
        <p class="small">O projeto abre a janela de desktop em 450×800; para o Movie Maker gravar em 720×1280, as linhas <code>window_width_override</code>/<code>window_height_override</code> do <code>project.godot</code> foram trocadas para 720/1280 apenas durante cada gravação e restauradas byte a byte em seguida (o arquivo está limpo no git).</p>
      </div>
    </div>
  </section>

  <footer>
    Egistone · estudo de movimento das telas antes da partida · rodada 2 (entrega restaurada após remoção da rodada 3) · 2026-12-19 · gerado por <code>tools/art/make_pre_game_motion_review.py</code>.<br>
    Diagnóstico completo: <a href="../../pre-game-motion-diagnosis.md">docs/pre-game-motion-diagnosis.md</a> · Referências: <a href="../../art-references.md">docs/art-references.md §23</a> · Direção de UI existente: <a href="../../ui-motion-direction.md">docs/ui-motion-direction.md</a>.
  </footer>
</div>
</body>
</html>
"""


if __name__ == "__main__":
    build()
