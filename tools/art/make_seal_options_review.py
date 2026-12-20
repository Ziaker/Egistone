"""Builds the review page of the negative SEAL block visual options (Egistone, 2026-12-19).

Inputs (real in-game captures from tests/probe3d.gd):
  captures/seal_opt_a, seal_opt_color_b, seal_opt_color_c, seal_opt_glyph_b, seal_opt_glyph_c,
  seal_opt_spellfx_b, seal_opt_spellfx_c  (scenario seal_options, --seal-color/--seal-glyph/--seal-spellfx)
  captures/seal_block_a                   (scenario seal_block stills)
  C:/Users/zerke/AppData/Local/Temp/opencode/seal_block_video/f*.png  (Movie Maker 720x1280 30 fps)
Outputs:
  docs/art-previews/bloco-selo-opcoes-2026-12-19/{index.html, img/*, video/seal_block_ingame.mp4}
Run: python tools/art/make_seal_options_review.py
"""
import glob
import os
import shutil

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "bloco-selo-opcoes-2026-12-19")
IMG = os.path.join(PAGE, "img")
VID = os.path.join(PAGE, "video")
CAP = os.path.join(ROOT, "captures")
FRAMES = r"C:\Users\zerke\AppData\Local\Temp\opencode\seal_block_video"


def src_opt(name):
    if name == "a":
        return os.path.join(CAP, "seal_opt_a", "seal_opt.png")
    return os.path.join(CAP, "seal_opt_" + name, "seal_opt.png")


def crop_logical(im, box, scale=1.0):
    sx = im.size[0] / 720.0
    sy = im.size[1] / 1280.0
    x0, y0, x1, y1 = box
    c = im.crop((int(x0 * sx), int(y0 * sy), int(x1 * sx), int(y1 * sy)))
    return c.resize((int(c.size[0] * scale), int(c.size[1] * scale)), Image.LANCZOS)


def font(sz):
    try:
        return ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", sz)
    except Exception:
        return ImageFont.load_default()


def main():
    os.makedirs(IMG, exist_ok=True)
    os.makedirs(VID, exist_ok=True)

    # full-frame option stills + crops
    for k in ["a", "color_b", "color_c", "glyph_b", "glyph_c", "spellfx_b", "spellfx_c"]:
        im = Image.open(src_opt(k)).convert("RGB")
        im.save(os.path.join(IMG, "opt_%s.jpg" % k), quality=88)
        if k in ("a", "color_b", "color_c"):
            ckey = "A" if k == "a" else k[-1].upper()
            crop_logical(im, (0, 96, 720, 384), 1.0).save(os.path.join(IMG, "cor_%s.jpg" % ckey), quality=92)
        if k in ("a", "glyph_b", "glyph_c"):
            key = "A" if k == "a" else k[-1].upper()
            crop_logical(im, (448, 104, 716, 208), 2.1).save(os.path.join(IMG, "icone_%s.jpg" % key), quality=93)
        if k in ("a", "spellfx_b", "spellfx_c"):
            key = "A" if k == "a" else k[-1].upper()
            crop_logical(im, (0, 320, 128, 980), 1.25).save(os.path.join(IMG, "magia_%s.jpg" % key), quality=92)

    # seal block zooms from the tap stills
    taps = [("seal_1_intact", "0 toques (intacto)"), ("seal_3_tap1", "toque 1"), ("seal_3_tap3", "toque 3"),
            ("seal_3_tap5", "toque 5"), ("seal_4_break", "6o toque: quebra"), ("seal_5_after", "depois")]
    W = 300
    sheet = Image.new("RGB", (W * len(taps), W + 26), (14, 11, 9))
    dr = ImageDraw.Draw(sheet)
    f = font(15)
    for i, (nm, lab) in enumerate(taps):
        im = Image.open(os.path.join(CAP, "seal_block_a", nm + ".png")).convert("RGB")
        c = crop_logical(im, (112, 362, 318, 568), W / 206.0)
        sheet.paste(c, (i * W, 0))
        dr.text((i * W + 6, W + 3), lab, font=f, fill=(240, 228, 208))
    sheet.save(os.path.join(IMG, "contato_toques.jpg"), quality=90)

    # in-game stills (full frame) from the seal_block scenario
    for nm, out in [("seal_0_forecast", "ingame_0_forecast"), ("seal_0b_banner", "ingame_0b_banner"),
                    ("seal_2_spell_denied", "ingame_2_magia_recusada"), ("seal_3_tap3", "ingame_3_toque3"),
                    ("seal_3_tap5", "ingame_3_toque5"), ("seal_4_break", "ingame_4_quebra"),
                    ("seal_5_after", "ingame_5_depois")]:
        im = Image.open(os.path.join(CAP, "seal_block_a", nm + ".png")).convert("RGB")
        im.save(os.path.join(IMG, out + ".jpg"), quality=86)

    # movie contact sheet (audit frames across the whole video)
    frames = sorted(glob.glob(os.path.join(FRAMES, "f*.png")))
    if frames:
        idx = [0, 30, 60, 90, 120, 160, 200, 240, 270, 282, 296, 320]
        idx = [min(i, len(frames) - 1) for i in idx]
        w, h = 150, 267
        ms = Image.new("RGB", (w * 6, h * 2), (12, 10, 8))
        dr = ImageDraw.Draw(ms)
        f12 = font(12)
        for k, i in enumerate(idx):
            im = Image.open(frames[i]).convert("RGB").resize((w, h), Image.LANCZOS)
            x = (k % 6) * w
            y = (k // 6) * h
            ms.paste(im, (x, y))
            dr.text((x + 4, y + 3), "%.1fs" % (i / 30.0), font=f12, fill=(255, 240, 160))
        ms.save(os.path.join(IMG, "video_contato.jpg"), quality=86)

    # copy movie if missing in page
    mp4 = os.path.join(VID, "seal_block_ingame.mp4")
    if not os.path.exists(mp4):
        src = r"C:\Users\zerke\AppData\Local\Temp\opencode\seal_block_ingame.mp4"
        if os.path.exists(src):
            shutil.copyfile(src, mp4)
    print("mp4 exists", os.path.exists(mp4), os.path.getsize(mp4) if os.path.exists(mp4) else 0)

    def opt_card(letter, title, desc, crop_file, full_file):
        return f"""
  <div class="opt">
    <h3>{letter} &middot; {title}</h3>
    <p class="sub">{desc}</p>
    <img class="crop" src="img/{crop_file}" alt="{letter}: {title}">
    <details><summary>Still completo do jogo (720&times;1280)</summary><img src="img/{full_file}" alt="Still completo {letter}"></details>
  </div>"""

    color_cards = "".join([
        opt_card("A", "Argila terracota", "Card do HUD em terracota (<code>#b26a3c</code>), banner em terracota fosco e lascas de argila terracota nas part&iacute;culas.", "cor_A.jpg", "opt_a.jpg"),
        opt_card("B", "Barro escuro", "Card em marrom escuro (<code>#6e4a30</code>), banner em barro escuro e lascas de barro escuro + pedra.", "cor_B.jpg", "opt_color_b.jpg"),
        opt_card("C", "Pedra cinza", "Card em cinza neutro (<code>#8a8a86</code>, o mesmo tom do bloco e das pedras de Apep), banner cinza e lascas cinza.", "cor_C.jpg", "opt_color_c.jpg"),
    ])
    glyph_cards = "".join([
        opt_card("A", "Lacre de argila", "Selo redondo com anel externo, anel interno, barra de Shen e boss &mdash; o mesmo carimbo da bulla do bloco.", "icone_A.jpg", "opt_a.jpg"),
        opt_card("B", "Bloco rachado + selo", "Bloco de pedra com rachaduras nas laterais e o selo redondo na frente.", "icone_B.jpg", "opt_glyph_b.jpg"),
        opt_card("C", "Selo rachado", "Selo redondo partido de cima a baixo por uma rachadura serrilhada.", "icone_C.jpg", "opt_glyph_c.jpg"),
    ])
    spell_cards = "".join([
        opt_card("A", "Lacre de argila no centro", "A carta escurece (banho de argila) e um lacre redondo de argila com an&eacute;is de Shen cobre o centro.", "magia_A.jpg", "opt_a.jpg"),
        opt_card("B", "Cordas cruzadas + lacre", "As cordas de c&acirc;nhamo cruzadas do bloco passam sobre a carta escurecida e o lacre de argila fica no centro.", "magia_B.jpg", "opt_spellfx_b.jpg"),
        opt_card("C", "&Iacute;cone petrificado", "Uma placa de argila amassada e rachada cobre a face inteira da carta, com o carimbo do selo pressionado nela.", "magia_C.jpg", "opt_spellfx_c.jpg"),
    ])

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Bloco de Selo: opcoes visuais (cor, icone, selo nas magias) + bloco em acao</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:27px; color:var(--gold); font-weight:normal; }}
  h1 em {{ color:var(--hot); }}
  h2 {{ margin:32px 0 10px; font-size:21px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }}
  h3 {{ margin:0 0 4px; font-size:19px; color:var(--hot); font-weight:normal; }}
  .wrap {{ padding:0 32px 60px; max-width:1560px; }}
  .sub {{ color:var(--dim); font-size:14px; }}
  .cap {{ color:var(--dim); font-size:12.5px; margin-top:3px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }}
  .note.wait {{ border-left-color:#8d63d6; }}
  .opts {{ display:grid; grid-template-columns:repeat(3,1fr); gap:16px; margin-top:14px; }}
  .opt {{ background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; }}
  .opt img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; margin-top:6px; background:#000; }}
  .opt img.crop {{ border-color:#5a4630; }}
  .opt details {{ margin-top:8px; }}
  .opt summary {{ cursor:pointer; color:var(--gold); font-size:13px; }}
  .game {{ display:grid; grid-template-columns:minmax(260px, 420px) 1fr; gap:18px; align-items:start; }}
  .game video {{ width:100%; display:block; border:1px solid #000; border-radius:6px; background:#000; }}
  .game img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; margin-top:8px; }}
  .row2 {{ display:grid; grid-template-columns:1fr 1fr; gap:14px; }}
  ul {{ margin:4px 0 6px 18px; padding:0; }}
  li {{ margin:3px 0; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  table {{ border-collapse:collapse; width:100%; font-size:13.5px; margin:8px 0 12px; }}
  th, td {{ text-align:left; border-bottom:1px solid var(--line); padding:5px 7px; vertical-align:top; }}
  th {{ color:var(--gold); font-weight:normal; }}
  @media (max-width:900px) {{ .opts {{ grid-template-columns:1fr; }} .game {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>Bloco de Selo &mdash; <em>op&ccedil;&otilde;es visuais para decidir</em> (cor, &iacute;cone do HUD, selo nas magias) + bloco em a&ccedil;&atilde;o</h1>
  <div class="sub">Egistone &middot; 2026-12-19 &middot; visual do bloco aprovado pelo criador: op&ccedil;&atilde;o C &ldquo;Bulla de Argila&rdquo; (bloco universal cinza sem figura/cor, rachando em 3 pe&ccedil;as). Texto do banner definido pelo criador: <b>SEALS FALLING! / SELOS CAINDO!</b></div>
</header>
<div class="wrap">

<p class="note wait"><b>Aguardando as escolhas do criador:</b> (1) cor do bloco, (2) &iacute;cone do HUD, (3) efeito sobre os &iacute;cones das magias seladas &mdash; cada uma com 3 op&ccedil;&otilde;es visuais reais capturadas no jogo. Tudo abaixo &eacute; captura real do jogo (Godot 4.7.2, 720&times;1280) com o bloco de selo j&aacute; implementado e funcionando.</p>

<h2>O bloco em a&ccedil;&atilde;o (v&iacute;deo real in-game, Movie Maker 720&times;1280, 30 fps, 10,8 s)</h2>
<div class="game">
  <div>
    <video src="video/seal_block_ingame.mp4" controls playsinline loop muted autoplay preload="metadata" poster="img/ingame_0b_banner.jpg"></video>
    <div class="cap">Onda pr&oacute;pria de selo: card de amea&ccedil;a (4&ordm; card), banner &ldquo;SELOS CAINDO!&rdquo;, blocos caindo, magias seladas (tentar conjurar &eacute; recusado), 6 toques rachando o bloco (as 3 pe&ccedil;as de pedra se afastam e a argila racha) e o 6&ordm; toque quebrando.</div>
  </div>
  <div>
    <img src="img/video_contato.jpg" alt="Contact sheet do video">
    <div class="cap">Frames do v&iacute;deo em v&aacute;rios instantes (auditado do in&iacute;cio ao fim).</div>
    <div class="row2">
      <div><img src="img/ingame_0b_banner.jpg" alt="Banner SELOS CAINDO"><div class="cap">Banner &ldquo;SELOS CAINDO!&rdquo; + 4 cards no topo.</div></div>
      <div><img src="img/ingame_2_magia_recusada.jpg" alt="Magias seladas"><div class="cap">Magias seladas: as 4 cartas do pilar esquerdo com o selo; clicar n&atilde;o inicia a magia.</div></div>
    </div>
  </div>
</div>

<h2>Os 6 toques: o bloco racha de verdade (zoom do pr&oacute;prio bloco)</h2>
<img src="img/contato_toques.jpg" alt="Progressao dos 6 toques" style="width:100%;border:1px solid var(--line);border-radius:6px">
<div class="cap">0 toques: bloco cinza + bulla de argila intacta. Toques 1&ndash;5: as 3 pe&ccedil;as de pedra deslizam e inclinam (fendas abertas a partir do 3&ordm; toque, largas no 5&ordm;) e rachaduras serrilhadas se espalham pela argila; lascas de argila/pedra caem. 6&ordm; toque: o bloco se parte em estilha&ccedil;os cinza + nuvem de lascas.</div>

<h2>Escolha 1 &mdash; Cor do bloco (card do HUD + banner + part&iacute;culas)</h2>
<p class="sub">O card do HUD, o banner e as part&iacute;culas (lascas que caem do bloco e explodem nos toques) na cor escolhida. Recorte: banner + os 4 cards do topo (areia, Apep, m&uacute;mia, selo).</p>
<div class="opts">{color_cards}
</div>

<h2>Escolha 2 &mdash; &Iacute;cone do HUD (glifo do card do selo)</h2>
<p class="sub">O glifo desenhado &agrave; m&atilde;o no card do selo (mesmo estilo de l&aacute;pis dos outros cards), com o n&uacute;mero da pr&oacute;xima onda. Recorte dos 4 cards (areia, Apep, m&uacute;mia, selo).</p>
<div class="opts">{glyph_cards}
</div>

<h2>Escolha 3 &mdash; Efeito visual sobre os &iacute;cones das magias seladas</h2>
<p class="sub">Enquanto existe pelo menos um bloco de selo no tabuleiro, as 4 cartas de magia do pilar esquerdo recebem o selo e n&atilde;o podem ser conjuradas. Recorte do pilar das magias.</p>
<div class="opts">{spell_cards}
</div>

<h2>Regras j&aacute; implementadas (confirme se &eacute; isso)</h2>
<table>
  <tr><th>Regra</th><th>Como ficou</th></tr>
  <tr><td>Destrui&ccedil;&atilde;o</td><td><b>6 toques</b> no bloco (cliques/toques diretos; n&atilde;o arrasta). Cada toque racha; o 6&ordm; quebra e o bloco sai do tabuleiro, os blocos de cima caem.</td></tr>
  <tr><td>Universal sem figura/cor</td><td>Nunca entra em match (quebra linhas de 3), n&atilde;o &eacute; alvo de troca nem de m&uacute;mias viajantes; no Lv.3 a M&uacute;mia Viajante pode convert&ecirc;-lo (bloco negativo).</td></tr>
  <tr><td>Magias seladas</td><td>Enquanto houver bloco de selo no tabuleiro, <b>qualquer magia &eacute; proibida</b>: clicar nas 4 cartas do pilar esquerdo &eacute; recusado e a magia n&atilde;o inicia. Se um bloco de selo cair durante a mira, a mira &eacute; cancelada. Os &iacute;cones das magias mostram o selo.</td></tr>
  <tr><td>Magias destrutivas / poderes</td><td>O bloco de selo &eacute; <b>imune a magias e poderes</b> (como as rochas de Apep): s&oacute; os 6 toques o destroem. <i>(Se quiser que magias destruam, diga.)</i></td></tr>
  <tr><td>Onda pr&oacute;pria</td><td>Onda separada (n&atilde;o mexe na de areia nem na de Apep): come&ccedil;a a contar na fase 3 ou depois de 30 s; 1&ordm; aviso em 38 s, intervalo 46 s &rarr; 40 s (fase 3) &rarr; m&iacute;n. 26 s; 1 bloco, 2 a partir da fase 5, 3 a partir da fase 9. O card anuncia a quantidade exata que cai.</td></tr>
  <tr><td>Part&iacute;culas</td><td>Lascas s&oacute;lidas (MultiMesh pr&oacute;prio, cubos, n&atilde;o aditivo) de argila e pedra: caem continuamente do bloco (mais a cada toque), em leque nos toques e nuvem ao quebrar.</td></tr>
  <tr><td>Save</td><td>Os toques usam o campo <code>hits</code> j&aacute; salvo (<code>run_state.gd</code>), sem campo novo.</td></tr>
</table>

<h2>Arquivos</h2>
<ul>
  <li><code>tools/art/seal_block_blender.py</code> &mdash; prot&oacute;tipos A/B/C e <code>export_game_mesh()</code> que gera <code>assets/art/stones/seal.glb</code> (3 pe&ccedil;as de pedra + bulla + cordas + carimbo; ids nas cores dos v&eacute;rtices).</li>
  <li><code>prototypes/egistone/stone_common.gdshaderinc</code> &mdash; ramo do selo (pedra cinza sem figura, argila, cordas, carimbo, rachaduras por toque, separa&ccedil;&atilde;o das 3 pe&ccedil;as no vertex shader).</li>
  <li><code>scripts/board.gd</code> &mdash; <code>drop_seal</code>, <code>tap_seal</code>, <code>seal_count</code>, sinais <code>seal_hit</code>/<code>seal_broken</code>; regras de match/troca/m&uacute;mias/imunidade.</li>
  <li><code>scripts/game_3d.gd</code> &mdash; material do selo, part&iacute;culas <code>seal_mm</code>, card/banner/glifo, bloqueio das magias, overlay nas cartas (<code>_draw_spell_seal</code>), onda pr&oacute;pria; op&ccedil;&otilde;es via <code>--seal-color=A|B|C --seal-glyph=A|B|C --seal-spellfx=A|B|C</code>.</li>
  <li><code>scripts/data.gd</code> &mdash; <code>SEAL_*</code> (onda do selo). <code>locale/strings.csv</code> &mdash; <code>BANNER_SEAL_ATTACK,SEALS FALLING!,SELOS CAINDO!</code>.</li>
  <li><code>tests/probe3d.gd</code> / cen&aacute;rios <code>seal_block</code> e <code>seal_options</code> em <code>game_3d.gd</code>; <code>tools/art/make_seal_options_review.py</code> &mdash; esta p&aacute;gina.</li>
</ul>

</div>
</body>
</html>
"""
    with open(os.path.join(PAGE, "index.html"), "w", encoding="utf-8") as fh:
        fh.write(html)
    print("page built")


if __name__ == "__main__":
    main()
