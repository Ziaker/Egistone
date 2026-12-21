"""Múmia Viajante (Anúbis spell 1) visual prototypes — review page builder.

Builds docs/art-previews/anubis-mumia-viajante-visual-2026-12-20 from the 4 Movie Maker recordings
captures/anubis/mummy_fx_{0,1,2,3}.avi (base v3 reference + 3 prototypes: 1.5 s bandaging on the tile itself +
walking mummy), 720x1280, 30 fps, 221 frames (7,4 s), same deterministic probe flow (tests/probe_mummy_visual.gd).

Run from the repository root: python tools/art/make_mummy_visual_review.py
"""
import json
import os
import shutil
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
FF = r"C:\Users\zerke\go\bin\ffmpeg.exe"
FP = r"C:\Users\zerke\go\bin\ffprobe.exe"
CAP = os.path.join(ROOT, "captures", "anubis")
RAW = os.path.join(CAP, "mummy_raw")
OUT = os.path.join(ROOT, "docs", "art-previews", "anubis-mumia-viajante-visual-2026-12-20")
VID = os.path.join(OUT, "videos")
IMG = os.path.join(OUT, "img")
for d in (RAW, VID, IMG):
    os.makedirs(d, exist_ok=True)

F0, LAST = 0, 220
STYLES = [
    ("base", "base v3 (referência, não aprovada)", "mummy_fx_0.avi", "base_atual_v3_nao_aprovada.mp4"),
    ("opt1", "Opção 1 — Casulo do Duat", "mummy_fx_1.avi", "opcao_1_casulo_do_duat.mp4"),
    ("opt2", "Opção 2 — Vórtice de Linho", "mummy_fx_2.avi", "opcao_2_vortice_de_linho.mp4"),
    ("opt3", "Opção 3 — Marcha do Guardião", "mummy_fx_3.avi", "opcao_3_marcha_do_guardiao.mp4"),
]

# ---- raw frames ----
for key, _label, avi, _mp4 in STYLES:
    d = os.path.join(RAW, key)
    os.makedirs(d, exist_ok=True)
    have = len([f for f in os.listdir(d) if f.startswith("f") and f.endswith(".png")])
    w0 = Image.open(os.path.join(d, "f%03d.png" % F0)).width if have else 0
    if have != LAST - F0 + 1 or w0 != 720:
        for f in os.listdir(d):
            if f.endswith(".png"):
                os.remove(os.path.join(d, f))
        subprocess.run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", os.path.join(CAP, avi),
                        "-start_number", str(F0), os.path.join(d, "f%03d.png")], check=True)


def raw(key, fr):
    return Image.open(os.path.join(RAW, key, "f%03d.png" % fr)).convert("RGB")


# ---- videos (full clip, muted) ----
meta = {}
for key, _label, avi, mp4name in STYLES:
    mp4 = os.path.join(VID, mp4name)
    nfr = LAST - F0 + 1
    subprocess.run([FF, "-y", "-hide_banner", "-loglevel", "error", "-i", os.path.join(CAP, avi),
                    "-frames:v", str(nfr), "-an", "-c:v", "libx264", "-preset", "slow", "-crf", "18",
                    "-pix_fmt", "yuv420p", "-movflags", "+faststart", mp4], check=True)
    probe = subprocess.run([FP, "-v", "error", "-select_streams", "v:0", "-show_entries",
                            "stream=width,height,nb_frames,duration", "-of", "csv=p=0", mp4],
                           capture_output=True, text=True).stdout.strip()
    meta[key] = {"video": "videos/%s" % mp4name, "source": "captures/anubis/%s" % avi, "ffprobe": probe}
    print("video", key, probe)

# ---- fonts ----
def font(size, bold=False):
    for p in (("C:/Windows/Fonts/arialbd.ttf" if bold else "C:/Windows/Fonts/arial.ttf"), "C:/Windows/Fonts/arial.ttf"):
        if os.path.exists(p):
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()


def cxy(c, r, s):
    return int((120 + c * 80 + 40) * s), int((210 + r * 80 + 40) * s)


def cell_tile(key, fr, c, r, size, crop=124):
    im = raw(key, fr)
    s = im.width / 720.0
    cx, cy = cxy(c, r, s)
    h = crop // 2
    return im.crop((cx - h, cy - h, cx + h, cy + h)).resize((size, size), Image.LANCZOS)


def region_tile(key, fr, box720, tw, th):
    im = raw(key, fr)
    s = im.width / 720.0
    x0, y0, x1, y1 = box720
    return im.crop((int(x0 * s), int(y0 * s), int(x1 * s), int(y1 * s))).resize((tw, th), Image.LANCZOS)


def build_rows_sheet(out_name, frames, tile_fn, tw, th, title):
    pad, lab_r, lab_c, title_h = 6, 210, 18, 44
    W = pad + lab_r + len(frames) * (tw + pad) + pad
    H = pad + title_h + len(STYLES) * (th + lab_c + pad) + pad
    sheet = Image.new("RGB", (W, H), (12, 10, 9))
    d = ImageDraw.Draw(sheet)
    f_title = font(13, True)
    f_row = font(12, True)
    f_cap = font(11, False)
    d.text((pad + 2, pad + 2), title, font=f_title, fill=(255, 226, 150))
    for i, fr in enumerate(frames):
        x = pad + lab_r + i * (tw + pad)
        d.text((x + 2, pad + 24), "f%d  %.2fs" % (fr, fr / 30.0), font=f_cap, fill=(190, 172, 140))
    for ri, (key, label, _avi, _mp4) in enumerate(STYLES):
        y = pad + title_h + ri * (th + lab_c + pad)
        d.text((pad + 4, y + th // 2 - 14), label, font=f_row, fill=(245, 232, 205))
        d.text((pad + 4, y + th // 2 + 4), "--mummy-fx=%s" % ri, font=f_cap, fill=(150, 200, 190))
        for i, fr in enumerate(frames):
            x = pad + lab_r + i * (tw + pad)
            sheet.paste(tile_fn(key, fr), (x, y + lab_c))
    sheet.save(os.path.join(OUT, out_name), quality=92)
    print("sheet", out_name, sheet.size)


# 1) bandaging across the 5 chosen blocks (3 own-colour picks + 2 white universal from negatives)
build_rows_sheet("contato_enfaixamento_5blocos.jpg", [82, 96, 108, 119, 122],
                 lambda k, f: region_tile(k, f, (112, 682, 608, 1184), 196, 198),
                 196, 198, "ENFAIXAMENTO (1,5 s, f79-f123) — os 5 blocos escolhidos: 3 na cor (verde, azul, azul) + 2 brancos universais (múmia vermelha e rocha de Apep)")
# 2) zoom on the green pick (own colour) and the white universal pick
build_rows_sheet("contato_enfaixamento_zoom_verde.jpg", [80, 85, 90, 95, 100, 105, 110, 115, 120, 123],
                 lambda k, f: cell_tile(k, f, 0, 11, 126), 126, 126,
                 "ZOOM no bloco verde (0,11) — enfaixamento quadro a quadro (f80 a f123)")
build_rows_sheet("contato_enfaixamento_zoom_branca.jpg", [80, 85, 90, 95, 100, 105, 110, 115, 120, 123],
                 lambda k, f: cell_tile(k, f, 0, 6, 126), 126, 126,
                 "ZOOM no bloco branco universal (0,6, antiga múmia vermelha) — enfaixamento quadro a quadro")
# 3) ready handoff (bandaged block -> walking mummy, entrance pose)
build_rows_sheet("contato_mumia_pronta.jpg", [120, 122, 123, 124, 125, 127, 129, 132, 136, 140],
                 lambda k, f: cell_tile(k, f, 0, 11, 126), 126, 126,
                 "MÚMIA PRONTA (f123) — o bloco enfaixado vira a múmia e faz a pose de entrada (mola/estica e assenta)")
# 4) walking steps
build_rows_sheet("contato_caminhada_1.jpg", [146, 149, 151, 153, 155, 157, 159, 162],
                 lambda k, f: region_tile(k, f, (108, 930, 432, 1176), 168, 148), 168, 148,
                 "MÚMIAS ANDANDO — 1º passo no rise stop (f149+): verde vai para a direita, azul para a esquerda, brancas sobem")
build_rows_sheet("contato_caminhada_2.jpg", [164, 166, 168, 170, 172, 174, 176, 179],
                 lambda k, f: region_tile(k, f, (108, 930, 432, 1176), 168, 148), 168, 148,
                 "MÚMIAS ANDANDO — 2º passo (f172: verde chega em (2,11) e fecha a linha) + os matches do swap abrindo em cacos")
# 5) blue mummy step frame by frame (2,10) -> (1,10)
build_rows_sheet("contato_passo_azul.jpg", [149, 150, 151, 152, 153, 154, 155, 156, 157, 158],
                 lambda k, f: region_tile(k, f, (178, 965, 362, 1135), 118, 112), 118, 112,
                 "UM PASSO QUADRO A QUADRO — múmia azul de (2,10) para (1,10), f149 a f158 (30 fps; 0,30 s de passo)")
# 6) full frame at a step moment (whole game, 4 styles side by side)
pad = 6
W = pad + 4 * (300 + pad)
H = pad + 24 + 534 + 22 + pad
sheet = Image.new("RGB", (W, H), (12, 10, 9))
d = ImageDraw.Draw(sheet)
d.text((pad + 2, pad + 3), "QUADRO INTEIRO NO PASSO (f154, 5,13 s) — jogo real 720×1280", font=font(13, True), fill=(255, 226, 150))
for i, (key, label, _avi, _mp4) in enumerate(STYLES):
    x = pad + i * (300 + pad)
    sheet.paste(raw(key, 154).resize((300, 534), Image.LANCZOS), (x, pad + 24))
    d.text((x + 2, pad + 24 + 534 + 4), label + " (%s)" % ("--mummy-fx=%d" % i), font=font(11, False), fill=(220, 200, 165))
sheet.save(os.path.join(OUT, "contato_quadro_geral.jpg"), quality=92)

# ---- posters + full stills + card galleries ----
for i, (key, label, _avi, _mp4) in enumerate(STYLES):
    tag = "base" if i == 0 else str(i)
    raw(key, 96).save(os.path.join(OUT, "poster_%s.jpg" % tag), quality=93)
    raw(key, 122).save(os.path.join(IMG, "%s_1_enfaixado_completo.jpg" % tag), quality=93)
    raw(key, 125).save(os.path.join(IMG, "%s_2_mumia_pronta.jpg" % tag), quality=93)
    raw(key, 154).save(os.path.join(IMG, "%s_3_passo.jpg" % tag), quality=93)
    raw(key, 193).save(os.path.join(IMG, "%s_4_limpeza.jpg" % tag), quality=93)
    # card gallery: 6 zoomed tiles of the green pick / step
    gal = [(86, "início"), (104, "enfaixando"), (120, "enfaixada"), (125, "múmia pronta"),
           (138, "repouso"), (153, "passo")]
    for j, (fr, _name) in enumerate(gal):
        cell_tile(key, fr, 0, 11, 220).save(os.path.join(IMG, "%s_gal_%d.jpg" % (tag, j + 1)), quality=93)

# ---- metricas.json ----
metrics = {
    "date": "2026-12-20",
    "theme": "Anúbis — Múmia Viajante (1ª magia): 3 protótipos visuais do enfaixamento (1,5 s) + múmia andando",
    "status": "protótipos aguardando julgamento do criador; padrão do jogo continua a base v3 (--mummy-fx=0)",
    "request": "criador: rodada de 3 protótipos visuais para a Múmia Viajante (enfaixamento + múmia andando)",
    "probe": "tests/probe_mummy_visual.gd",
    "clip": {"frames": 221, "fps": 30, "seconds": 7.37, "size": "720x1280"},
    "timeline_frames": {
        "cast_and_bandaging_start": 79,
        "bandaging_end_ready": 123,
        "swapA_5plus4_match_pause_start": 146,
        "first_walk_steps": 149,
        "green_second_step_reaches_2_11": 172,
        "green_mummy_match_clear_flash": 195,
        "green_mummy_clear_chunks": 196,
        "rise_pause_end": 218,
    },
    "videos": meta,
    "options": {
        "base": "base v3 (referência; não aprovada): faixas horizontais onduladas subindo + balanço; partículas de linho no bloco; múmia pronta com pop; andar = deslize + pulo/giro genérico do swap só nos últimos 0,08 s + balanço suave",
        "opt1": "Casulo do Duat (--mummy-fx=1): faixas diagonais em hélice subindo, pedra gira (até ~23°) e aperta; andar = cambaleio pesado (inclina até ~10° na direção do passo, arco baixo 0,30, amassa ao pousar)",
        "opt2": "Vórtice de Linho (--mummy-fx=2): faixas cruzadas (X) descendo do topo, pedra treme e estica +11%; andar = pulinho saltitante (salto 0,54, torce ~40° no eixo Y, amassa ao pousar, olhos piscam)",
        "opt3": "Marcha do Guardião (--mummy-fx=3): 4 pulsos rituais de faixas largas com costuras douradas, aperta/expande e glifo acende por baixo; andar = marcha solene (sobe reto 0,36, segura, cai pesado com amassada e olhos em flare; sem giro)",
    },
    "rule": "docs/tile-effects-rule.md: efeito é o próprio bloco se transformando; protótipos sem partículas/overlays no bloco (as partículas de linho da base v3 não rodam em --mummy-fx=1|2|3).",
    "files": {
        "code": ["scripts/game_3d.gd", "prototypes/egistone/stone_common.gdshaderinc"],
        "probe": ["tests/probe_mummy_visual.gd"],
        "builder": ["tools/art/make_mummy_visual_review.py"],
    },
    "tests": {
        "test_mummy.gd": "111 ok, 0 failures",
        "test_anubis_run.gd": "56 ok, 0 failures",
        "test_anubis_spells.gd": "109 ok, 0 failures",
        "test_ankh_audio.gd": "67 ok, 0 failures",
        "test_anubis_voice.gd": "20 ok, 0 failures",
    },
    "notes": [
        "Nada foi aprovado para o visual da Múmia Viajante; o padrão do jogo segue a base v3 (--mummy-fx=0).",
        "O som kit C 'Sopro do Duat' já aprovado e a regra da magia (1,5 s de enfaixamento; andar só durante o rise stop do match do jogador; Lv.3 converte negativos em múmias brancas universais) não mudaram.",
        "Os 4 vídeos usam o mesmo probe determinístico (seed 11, fase 8): 3 toques -> 1,5 s enfaixando -> swap A fecha 5-match + 4-match (rise stop 2,37 s com corrente) -> 2 passos -> match da múmia verde -> limpeza.",
        "O vídeo da base (--mummy-fx=0) foi gravado com o código novo, mas sem os ramos dos protótipos (mesmo comportamento de antes).",
    ],
}
with open(os.path.join(OUT, "metricas.json"), "w", encoding="utf-8") as f:
    json.dump(metrics, f, ensure_ascii=False, indent=1)

# ---- index.html ----
def card(tag, num, name, flag, tag_text, howto, extra_read):
    video = meta["base" if tag == "base" else "opt%s" % num]["video"]
    poster = "poster_%s.jpg" % tag
    gal = "".join('<img src="img/%s_gal_%d.jpg" alt="%s">' % (tag, j, cap) for j, cap in enumerate(
        ["bandagem início", "bandagem meio", "enfaixada", "múmia pronta", "repouso", "passo"], 1))
    return f'''
  <div class="card">
    <h3>{name} <span class="tag">{tag_text}</span></h3>
    <video src="{video}" poster="{poster}" controls autoplay muted loop playsinline preload="auto"></video>
    <div class="gallery">{gal}</div>
    <div class="cap">in&iacute;cio &middot; enfaixando &middot; enfaixada &middot; m&uacute;mia pronta &middot; repouso &middot; passo (bloco verde 0,11).</div>
    <div class="read">{howto}</div>
    {extra_read}
  </div>'''

cards = ""
cards += card("base", 0, "Refer&ecirc;ncia &mdash; base atual v3 (n&atilde;o aprovada)", "0", "--mummy-fx=0", (
    "<b>Como &eacute; hoje (refer&ecirc;ncia, 7,4 s):</b> o enfaixamento de 1,5 s pinta <b>faixas horizontais onduladas</b> "
    "subindo de baixo para cima na face do pr&oacute;prio bloco (borda de luz na frente) enquanto a pedra balan&ccedil;a e "
    "inclina; pequenos <b>fragmentos de linho</b> saem do bloco (part&iacute;culas). Aos 1,5 s o bloco vira a <b>m&uacute;mia</b> "
    "(corte de bandagens na cor do bloco; branca para o universal) com um pop e fa&iacute;scas. Ao andar durante o rise stop, "
    "a m&uacute;mia desliza para a c&eacute;lula vizinha e d&aacute; um <b>pulo/giro gen&eacute;rico de troca</b> (s&oacute; nos "
    "&uacute;ltimos 0,08 s do passo), com balan&ccedil;o suave."),
    '<div class="cap">Esta &eacute; a implementa&ccedil;&atilde;o base da v3 (n&atilde;o aprovada) &mdash; fica como refer&ecirc;ncia de compara&ccedil;&atilde;o.</div>')
cards += card("1", 1, "Op&ccedil;&atilde;o 1 &mdash; Casulo do Duat", "1", "--mummy-fx=1", (
    "<b>Enfaixamento (1,5 s):</b> <b>faixas diagonais em h&eacute;lice</b> enrolam o bloco de baixo para cima, como um casulo; "
    "a pedra <b>gira e cambaleia</b> enquanto &eacute; enrolada (giro de at&eacute; ~23&deg; no eixo vertical, inclina&ccedil;&atilde;o "
    "lateral de ~3&deg;) e <b>aperta</b> at&eacute; ~92&ndash;94% do tamanho. <b>Pronta:</b> estica na vertical (+20%) e assenta "
    "com mola; os olhos ficam em brasa baixa.<br><b>Andando:</b> <b>cambaleio pesado</b> &mdash; a m&uacute;mia se inclina "
    "at&eacute; ~10&deg; na dire&ccedil;&atilde;o do passo, sobe num arco baixo (0,30) e cai amassando (+10% largura / &minus;8,5% "
    "altura), com leve tor&ccedil;&atilde;o; entre os passos balan&ccedil;a devagar como se estivesse exausta."),
    '<div class="cap">Sem part&iacute;culas no bloco: s&oacute; o shader (faixas diagonais) e o movimento da pe&ccedil;a.</div>')
cards += card("2", 2, "Op&ccedil;&atilde;o 2 &mdash; V&oacute;rtice de Linho", "2", "--mummy-fx=2", (
    "<b>Enfaixamento (1,5 s):</b> <b>faixas cruzadas em X</b> (duas camadas diagonais sobre um fundo escuro) descem "
    "<b>de cima para baixo</b> numa rajada; a pedra <b>treme</b> r&aacute;pido e &eacute; <b>puxada para cima</b> (+11% de altura, "
    "6% mais estreita), como se fosse arrancada da base. <b>Pronta:</b> sai esticada (+28% na vertical) e oscila at&eacute; "
    "assentar; os olhos brilham mais forte.<br><b>Andando:</b> <b>pulinho saltitante</b> &mdash; salto alto (0,54), estica no "
    "alto, d&aacute; ~40&deg; de tor&ccedil;&atilde;o no eixo vertical e amassa ao pousar (+11% / &minus;10%), com os olhos "
    "piscando a cada pulo; entre os passos quica de leve (<i>bob</i> r&aacute;pido)."),
    '<div class="cap">Sem part&iacute;culas no bloco: s&oacute; o shader (malha cruzada) e o movimento da pe&ccedil;a.</div>')
cards += card("3", 3, "Op&ccedil;&atilde;o 3 &mdash; Marcha do Guardi&atilde;o", "3", "--mummy-fx=3", (
    "<b>Enfaixamento (1,5 s):</b> <b>4 pulsos rituais</b> &mdash; faixas largas de linho com <b>costuras douradas</b> avan&ccedil;am "
    "em 4 ondas (cada pulso revela r&aacute;pido e segura); a cada pulso o bloco <b>aperta e expande</b> (+8,5% / &minus;7%) "
    "e o <b>glifo aceso</b> aparece por baixo do linho, como brasa sob a venda. <b>Pronta:</b> sobe esticando (+18%) com um "
    "<b>pulso de luz dourado</b>.<br><b>Andando:</b> <b>marcha solene</b> &mdash; sobe reto (0,36), segura no alto e <b>cai "
    "pesada</b> com amassada (+13% / &minus;11%) e um <b>flare dourado nos olhos</b> a cada passo; sem giro; entre os passos, "
    "balan&ccedil;o m&iacute;nimo."),
    '<div class="cap">Sem part&iacute;culas no bloco: s&oacute; o shader (faixas largas + costura) e o movimento da pe&ccedil;a.</div>')

html = f'''<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Múmia Viajante (1ª magia do Anúbis): 3 protótipos visuais (enfaixamento + múmia andando) - aguardando julgamento do criador</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; --teal:#5fd6c9; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:28px; color:var(--gold); font-weight:normal; }}
  h1 em {{ color:var(--teal); }}
  h2 {{ margin:30px 0 10px; font-size:22px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }}
  h3 {{ margin:0 0 4px; font-size:20px; color:var(--hot); font-weight:normal; }}
  .wrap {{ padding:0 32px 60px; max-width:1440px; }}
  .sub {{ color:var(--dim); font-size:14px; }}
  .cap {{ color:var(--dim); font-size:12px; margin-top:3px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }}
  .note.wait {{ border-left-color:#8d63d6; }}
  .note.rule {{ border-left-color:var(--teal); }}
  .note.ok {{ border-left-color:#6fd08c; }}
  .cols3 {{ display:grid; grid-template-columns:repeat(4,1fr); gap:16px; align-items:start; }}
  .card {{ background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:12px; }}
  .card video {{ width:100%; display:block; background:#000; border:1px solid var(--line); border-radius:6px; }}
  .gallery {{ display:grid; grid-template-columns:repeat(6,1fr); gap:4px; margin-top:8px; }}
  .gallery img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  .wide {{ max-width:1320px; width:100%; display:block; border:1px solid var(--line); border-radius:4px; margin:8px 0 4px; }}
  .mid {{ max-width:980px; width:100%; display:block; border:1px solid var(--line); border-radius:4px; margin:8px 0 4px; }}
  ul {{ margin:4px 0 6px 18px; padding:0; }}
  li {{ margin:3px 0; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  .tag {{ display:inline-block; padding:0 8px; border-radius:10px; font-family:Consolas,monospace; font-size:12px; color:#062220; font-weight:bold; background:var(--teal); margin-left:6px; }}
  .read {{ background:#101f22; border:1px solid #1f4a48; border-radius:6px; padding:8px 10px; margin:8px 0 4px; font-size:13.5px; }}
  .read b {{ color:var(--teal); }}
  table {{ border-collapse:collapse; width:100%; font-size:13.5px; margin:8px 0 12px; }}
  th, td {{ text-align:left; border-bottom:1px solid var(--line); padding:5px 7px; vertical-align:top; }}
  th {{ color:var(--gold); font-weight:normal; }}
  @media (max-width: 1180px) {{ .cols3 {{ grid-template-columns:repeat(2,1fr); }} }}
</style>
</head>
<body>
<header>
  <h1>M&uacute;mia Viajante (1&ordf; magia do An&uacute;bis): <em>enfaixamento + m&uacute;mia andando</em> &mdash; 3 protr&oacute;tipos</h1>
  <div class="sub">Egistone &middot; 2026-12-20 &middot; rodada pedida pelo criador: o enfaixamento de 1,5 s no pr&oacute;prio bloco e a m&uacute;mia andando at&eacute; o match. Quatro v&iacute;deos reais do jogo (7,4 s, Movie Maker 30 fps, 720&times;1280): a <b>base atual v3 como refer&ecirc;ncia</b> + as <b>3 op&ccedil;&otilde;es</b>. O julgamento &eacute; do criador.</div>
</header>
<div class="wrap">

<div class="note wait"><b>Status:</b> prot&oacute;tipos atr&aacute;s de <code>--mummy-fx=1|2|3</code>. O padr&atilde;o do jogo continua a <b>base v3</b> (<code>--mummy-fx=0</code>) porque <b>nada do visual desta magia foi aprovado</b>. O som kit C &ldquo;Sopro do Duat&rdquo; (j&aacute; aprovado) e a regra da magia n&atilde;o mudaram: 1,5 s de enfaixamento em cada bloco escolhido, depois a m&uacute;mia s&oacute; anda durante o <i>rise stop</i> que o pr&oacute;prio jogador ganha com um match (um passo por ~0,76 s); Lv.3 converte at&eacute; 3 negativos (m&uacute;mia vermelha, rocha de Apep, areia, selo) em m&uacute;mias brancas universais.</div>

<div class="note rule"><b>Regra dos efeitos em blocos (seguida nas tr&ecirc;s op&ccedil;&otilde;es):</b> o efeito &eacute; a <b>pr&oacute;pria pedra se transformando</b> &mdash; o enfaixamento &eacute; a face do bloco sendo enrolada (shader <code>wrap_anim</code>) junto com o movimento da pe&ccedil;a, e a m&uacute;mia &eacute; o pr&oacute;prio bloco que passa a andar. <b>Nada desenhado por cima</b>: as part&iacute;culas de linho no bloco da base v3 (motes no in&iacute;cio, fa&iacute;scas na hora de virar m&uacute;mia e fragmentos durante o enfaixamento) <b>n&atilde;o rodam</b> em <code>--mummy-fx=1|2|3</code>; os prot&oacute;tipos t&ecirc;m s&oacute; shader + anima&ccedil;&atilde;o 3D da pe&ccedil;a.</div>

<h2>Os 4 v&iacute;deos (mesmo fluxo determin&iacute;stico do jogo)</h2>
<div class="cols3">
{cards}
</div>
<div class="cap">Fluxo dos 4 v&iacute;deos (Lv.3, seed 11, fase 8): olhar do feiti&ccedil;o &rarr; 3 toques (blocos verde, azul e azul) &rarr; 1,5 s de enfaixamento nos 3 + nos 2 negativos (m&uacute;mia vermelha e rocha de Apep viram m&uacute;mias brancas universais) &rarr; swap A (fecha um 5-match e um 4-match de uma vez; o rise stop acumula 2,37 s) &rarr; as m&uacute;mias andam: a verde vai (0,11)&rarr;(1,11)&rarr;(2,11) e fecha a linha verde &rarr; limpeza/queda. Os v&iacute;deos s&atilde;o mudos (sem &aacute;udio).</div>

<h2>Enfaixamento (1,5 s, f79&ndash;f123) &mdash; os 4 estilos lado a lado</h2>
<img class="wide" src="contato_enfaixamento_5blocos.jpg" alt="enfaixamento nos 5 blocos">
<div class="cap">Os 5 blocos escolhidos no mesmo instante (f82, f96, f108, f119 e f122 = 2,73 s a 4,07 s): 3 na cor do bloco (verde e azuis) e 2 brancos universais. Linhas: base v3 (refer&ecirc;ncia), Op&ccedil;&atilde;o 1, Op&ccedil;&atilde;o 2, Op&ccedil;&atilde;o 3.</div>
<img class="wide" src="contato_enfaixamento_zoom_verde.jpg" alt="zoom enfaixamento bloco verde">
<div class="cap">Zoom no bloco verde (0,11), f80 a f123: base = faixas horizontais onduladas subindo; Op&ccedil;&atilde;o 1 = diagonais em h&eacute;lice + giro; Op&ccedil;&atilde;o 2 = malha cruzada em X descendo do topo + tremor; Op&ccedil;&atilde;o 3 = faixas largas em 4 pulsos (aperta/expande) com o glifo acendendo por baixo.</div>
<img class="wide" src="contato_enfaixamento_zoom_branca.jpg" alt="zoom enfaixamento bloco branco">
<div class="cap">O mesmo no bloco branco universal (0,6, antiga m&uacute;mia vermelha): as faixas ficam em linho claro e o padr&atilde;o de cada op&ccedil;&atilde;o se mant&eacute;m leg&iacute;vel.</div>

<h2>M&uacute;mia pronta (f123) e a transi&ccedil;&atilde;o</h2>
<img class="wide" src="contato_mumia_pronta.jpg" alt="transicao bloco para mumia">
<div class="cap">f120 a f140: o bloco enfaixado (f120&ndash;f122) vira a m&uacute;mia (f123) e faz a pose de entrada pr&oacute;pria de cada op&ccedil;&atilde;o (mola/estica, assenta; olhos acesos).</div>

<h2>M&uacute;mia andando (rise stop) &mdash; os 4 estilos lado a lado</h2>
<img class="wide" src="contato_caminhada_1.jpg" alt="caminhada 1">
<div class="cap">f146 a f162 (1&ordm; passo): a verde vai para a direita, as azuis para a esquerda, as brancas sobem. Na base o pulo/giro gen&eacute;rico s&oacute; acontece nos &uacute;ltimos 0,08 s do deslize; nas op&ccedil;&otilde;es o passo inteiro (0,30 s) tem a anima&ccedil;&atilde;o da m&uacute;mia.</div>
<img class="wide" src="contato_caminhada_2.jpg" alt="caminhada 2">
<div class="cap">f164 a f179 (2&ordm; passo): a m&uacute;mia verde chega em (2,11) por volta de f172 e fecha a linha de 3; os matches do swap A come&ccedil;am a abrir em cacos no alto.</div>
<img class="wide" src="contato_passo_azul.jpg" alt="passo quadro a quadro">
<div class="cap">Um passo quadro a quadro (m&uacute;mia azul de (2,10) para (1,10), f149&ndash;f158): base = desliza e s&oacute; vira no fim; Op&ccedil;&atilde;o 1 = inclina e cambaleia; Op&ccedil;&atilde;o 2 = pula alto e torce; Op&ccedil;&atilde;o 3 = sobe reta, segura e cai pesada.</div>
<img class="wide" src="contato_quadro_geral.jpg" alt="quadro inteiro no passo">
<div class="cap">Quadro inteiro do jogo (f154, 5,13 s) nas 4 vers&otilde;es.</div>

<h2>Como testar no jogo</h2>
<table>
<tr><th>Flag</th><th>Enfaixamento (1,5 s)</th><th>M&uacute;mia pronta (f123)</th><th>Andar (passo de 0,30 s)</th></tr>
<tr><td><code>--mummy-fx=0</code> (padr&atilde;o atual)</td><td>faixas horizontais onduladas subindo + balan&ccedil;o; part&iacute;culas de linho</td><td>pop + fa&iacute;scas</td><td>deslize + pulo/giro gen&eacute;rico nos &uacute;ltimos 0,08 s + balan&ccedil;o suave</td></tr>
<tr><td><code>--mummy-fx=1</code> Casulo do Duat</td><td>diagonais em h&eacute;lice subindo; gira at&eacute; ~23&deg;, cambaleia e aperta (~93%)</td><td>estica +20% e assenta; olhos em brasa baixa</td><td>inclina at&eacute; ~10&deg; na dire&ccedil;&atilde;o do passo, arco 0,30, amassa ao pousar; balan&ccedil;o pesado entre passos</td></tr>
<tr><td><code>--mummy-fx=2</code> V&oacute;rtice de Linho</td><td>faixas cruzadas em X descendo do topo; treme e estica +11%</td><td>sai esticada +28% e oscila; olhos mais brilhantes</td><td>salto 0,54, torce ~40&deg; no eixo Y, estica no alto e amassa ao pousar (+11% / &minus;10%); olhos piscam</td></tr>
<tr><td><code>--mummy-fx=3</code> Marcha do Guardi&atilde;o</td><td>4 pulsos de faixas largas com costuras douradas; aperta/expande e glifo acende por baixo</td><td>sobe esticando +18% com pulso dourado</td><td>sobe reto 0,36, segura e cai com amassada (+13% / &minus;11%) e flare nos olhos; sem giro</td></tr>
</table>
<div class="cap">Exemplo de grava&ccedil;&atilde;o: <code>godot --path . --resolution 720x1280 --write-movie captures/anubis/mummy_fx_1.avi --fixed-fps 30 -s res://tests/probe_mummy_visual.gd -- --fresh --mummy-fx=1</code></div>

<h2>No c&oacute;digo</h2>
<ul>
  <li><code>scripts/game_3d.gd</code>: <code>mummy_fx_style</code> (<code>--mummy-fx=N</code>, <code>_parse_mummy_fx_style</code>), <code>_wrap_anim_val</code> (codifica o estilo em <code>wrap_anim</code> acima de 1, sem criar uniforme de inst&acirc;ncia novo &mdash; o limite de 16 j&aacute; est&aacute; ocupado), ramos de enfaixamento e de andar em <code>_pose_piece</code> (inclui <code>P.mummy_age</code> para a pose de entrada), e supress&atilde;o das part&iacute;culas de linho em <code>_wrap_start_fx</code>, <code>_on_walker_ready</code> e no ramo de fragmentos do enfaixamento.</li>
  <li><code>prototypes/egistone/stone_common.gdshaderinc</code>: ramo <code>wrap_anim &gt; 0</code> com os 3 padr&otilde;es novos (h&eacute;lice, malha cruzada, faixas largas pulsadas) al&eacute;m do padr&atilde;o 0 (base intacta). <code>wrap_anim &lt; -0.5</code> (bloco de selo) e <code>wrap_white</code> continuam iguais.</li>
  <li><code>tests/probe_mummy_visual.gd</code>: grava o fluxo real (mesmo tabuleiro/seed nos 4 estilos) e imprime o monitor de <i>pause</i>/walkers por quadro. <code>tools/art/make_mummy_visual_review.py</code>: gera esta p&aacute;gina, v&iacute;deos, posters e contatos.</li>
  <li>Sem mudan&ccedil;as em <code>scripts/board.gd</code> ou <code>spells/</code>: a regra e os tempos s&atilde;o os mesmos.</li>
</ul>

<h2>Verifica&ccedil;&atilde;o</h2>
<div class="note ok">
<b>Testes (headless, --fresh):</b> <code>test_mummy</code> 111 ok &middot; <code>test_anubis_run</code> 56 ok &middot; <code>test_anubis_spells</code> 109 ok &middot; <code>test_ankh_audio</code> 67 ok &middot; <code>test_anubis_voice</code> 20 ok &mdash; 0 falhas.<br>
<b>V&iacute;deos:</b> 4 grava&ccedil;&otilde;es Movie Maker 30 fps, 221 quadros (7,37 s) em 720&times;1280, mesmo tabuleiro e mesmos tempos (enfaixamento f79&ndash;f122, prontas em f123, 1&ordm; passo em f149, 2&ordm; passo da verde em f172, limpeza da verde em f195/f196, fim do rise stop em f218).<br>
<b>Auditoria visual:</b> quadros de todos os v&iacute;deos inspecionados (enfaixamento dos 5 blocos, transi&ccedil;&atilde;o para m&uacute;mia, passo quadro a quadro, limpeza) &mdash; julgamento final &eacute; do criador.
</div>

<div class="note"><b>Julgamento do criador:</b> escolher 1, 2 ou 3 (ou pedir ajustes de for&ccedil;a/tempo/padr&atilde;o). Nada foi aprovado nem commitado por esta rodada; a base v3 segue como padr&atilde;o at&eacute; a decis&atilde;o.</div>

</div>
</body>
</html>
'''
with open(os.path.join(OUT, "index.html"), "w", encoding="utf-8") as f:
    f.write(html)
print("index.html", len(html))
