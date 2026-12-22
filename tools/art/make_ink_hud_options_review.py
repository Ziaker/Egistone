"""Builds the review page of the INK block in-game: card colour / HUD glyph / banner text options + the block in action
(Egistone, 2026-12-21).

Inputs (real in-game captures from tests/probe3d.gd):
  captures/ink_opt_a, ink_opt_color_b, ink_opt_color_c, ink_opt_glyph_b, ink_opt_glyph_c, ink_opt_text_b, ink_opt_text_c
      (scenario ink_options, flags --ink-color= --ink-glyph= --ink-text=)
  captures/ink_block_a                  (scenario ink_block stills)
  <scratchpad>/ink_movie/f*.png         (Movie Maker 720x1280 30 fps, scenario ink_block)
Outputs: docs/art-previews/bloco-tinta-hud-opcoes-2026-12-21/{index.html, img/*, video/ink_block_ingame.mp4}
Run: python tools/art/make_ink_hud_options_review.py
"""
import glob
import os
import shutil

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "bloco-tinta-hud-opcoes-2026-12-21")
IMG = os.path.join(PAGE, "img")
VID = os.path.join(PAGE, "video")
CAP = os.path.join(ROOT, "captures")
SCRATCH = r"C:\Users\zerke\AppData\Local\Temp\claude\s\111908152878\scratchpad"
FRAMES = os.path.join(SCRATCH, "ink_movie")


def src_opt(name, shot="ink_banner"):
    return os.path.join(CAP, "ink_opt_" + name, shot + ".png")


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
    for k in ["a", "color_b", "color_c", "glyph_b", "glyph_c", "text_b", "text_c"]:
        im = Image.open(src_opt(k)).convert("RGB")
        card = Image.open(src_opt(k, "ink_card")).convert("RGB")
        im.save(os.path.join(IMG, "opt_%s.jpg" % k), quality=88)
        card.save(os.path.join(IMG, "card_%s.jpg" % k), quality=88)
        key = "A" if k == "a" else k[-1].upper()
        if k in ("a", "color_b", "color_c"):
            # forecast card (top right) above, wave banner below
            top = crop_logical(card, (440, 96, 720, 250), 1.6)
            bot = crop_logical(im, (0, 200, 720, 400), 0.9)
            sheet = Image.new("RGB", (max(top.size[0], bot.size[0]), top.size[1] + bot.size[1] + 6), (14, 11, 9))
            sheet.paste(top, (sheet.size[0] - top.size[0], 0))
            sheet.paste(bot, (0, top.size[1] + 6))
            sheet.save(os.path.join(IMG, "cor_%s.jpg" % key), quality=92)
        if k in ("a", "glyph_b", "glyph_c"):
            crop_logical(card, (560, 100, 720, 230), 2.8).save(os.path.join(IMG, "icone_%s.jpg" % key), quality=93)
        if k in ("a", "text_b", "text_c"):
            crop_logical(im, (0, 210, 720, 380), 1.0).save(os.path.join(IMG, "texto_%s.jpg" % key), quality=92)

    # stills of the block in action
    for nm in ["ink_0_forecast", "ink_0b_banner", "ink_1_landed", "ink_2_charging", "ink_3_shots", "ink_4_painted", "ink_5_after"]:
        p = os.path.join(CAP, "ink_block_a", nm + ".png")
        if os.path.exists(p):
            Image.open(p).convert("RGB").save(os.path.join(IMG, nm + ".jpg"), quality=86)

    # board zoom: the pulse sequence around the demo ink block (cell 2,8 of the 6x12 board; board origin on screen)
    seq = ["ink_1_landed", "ink_2_charging", "ink_3_shots", "ink_4_painted", "ink_5_after"]
    labels = ["bloco no tabuleiro", "carregando (0,4 s)", "gotas voando", "vizinhos pintados", "depois"]
    W = 330
    sheet = Image.new("RGB", (W * 5, int(W * 0.95) + 26), (14, 11, 9))
    dr = ImageDraw.Draw(sheet)
    for i, (nm, lab) in enumerate(zip(seq, labels)):
        p = os.path.join(CAP, "ink_block_a", nm + ".png")
        if not os.path.exists(p):
            continue
        im = Image.open(p).convert("RGB")
        c = crop_logical(im, (80, 770, 430, 1080), W / 350.0)
        sheet.paste(c, (i * W, 0))
        dr.text((i * W + 6, int(W * 0.95) + 3), lab, font=font(15), fill=(240, 228, 208))
    sheet.save(os.path.join(IMG, "contato_pulso.jpg"), quality=90)

    # movie contact sheet
    frames = sorted(glob.glob(os.path.join(FRAMES, "f*.png")))
    if frames:
        n = len(frames)
        idx = [int(n * k / 12.0) for k in range(12)]
        w, h = 150, 267
        ms = Image.new("RGB", (w * 6, h * 2), (12, 10, 8))
        dr = ImageDraw.Draw(ms)
        for k, i in enumerate(idx):
            im = Image.open(frames[min(i, n - 1)]).convert("RGB").resize((w, h), Image.LANCZOS)
            ms.paste(im, ((k % 6) * w, (k // 6) * h))
            dr.text(((k % 6) * w + 4, (k // 6) * h + 3), "%.1fs" % (i / 30.0), font=font(12), fill=(255, 240, 160))
        ms.save(os.path.join(IMG, "video_contato.jpg"), quality=86)

    mp4 = os.path.join(VID, "ink_block_ingame.mp4")
    src = os.path.join(SCRATCH, "ink_block_ingame.mp4")
    if os.path.exists(src):
        shutil.copyfile(src, mp4)
    print("mp4", os.path.exists(mp4), os.path.getsize(mp4) if os.path.exists(mp4) else 0)

    def opt_card(letter, title, desc, crop_file, full_file):
        return f"""
  <div class="opt">
    <h3>{letter} &middot; {title}</h3>
    <p class="sub">{desc}</p>
    <img class="crop" src="img/{crop_file}" alt="{letter}: {title}">
    <details><summary>Still completo do jogo (720&times;1280)</summary><img src="img/{full_file}" alt="Still completo {letter}"></details>
  </div>"""

    color_cards = "".join([
        opt_card("A", "Magenta pigmento", "Card do HUD e banner em magenta (<code>#a23a6b</code>).", "cor_A.jpg", "opt_a.jpg"),
        opt_card("B", "Azul-egito", "Card do HUD e banner em azul-egito (<code>#2f8a94</code>).", "cor_B.jpg", "opt_color_b.jpg"),
        opt_card("C", "&Iacute;ndigo-carv&atilde;o", "Card do HUD e banner em &iacute;ndigo escuro (<code>#3b3f66</code>).", "cor_C.jpg", "opt_color_c.jpg"),
    ])
    glyph_cards = "".join([
        opt_card("A", "Gota de tinta", "Gota com arco de brilho, tra&ccedil;o de l&aacute;pis como os outros cards.", "icone_A.jpg", "opt_a.jpg"),
        opt_card("B", "Pincel", "Pincel com um pingo de tinta na ponta.", "icone_B.jpg", "opt_glyph_b.jpg"),
        opt_card("C", "Mancha com respingos", "Mancha irregular com tr&ecirc;s respingos em volta.", "icone_C.jpg", "opt_glyph_c.jpg"),
    ])
    text_cards = "".join([
        opt_card("A", "TINTA CAINDO!", "EN: INK FALLING!", "texto_A.jpg", "opt_a.jpg"),
        opt_card("B", "TINTAS CAINDO!", "EN: INKS FALLING!", "texto_B.jpg", "opt_text_b.jpg"),
        opt_card("C", "PIGMENTOS CAINDO!", "EN: PIGMENTS FALLING!", "texto_C.jpg", "opt_text_c.jpg"),
    ])

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Bloco de Tinta no jogo: cor do card, icone e texto do anuncio + bloco em acao</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:27px; color:var(--gold); font-weight:normal; }}
  h2 {{ margin:32px 0 10px; font-size:21px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }}
  h3 {{ margin:0 0 4px; font-size:19px; color:var(--hot); font-weight:normal; }}
  .wrap {{ padding:0 32px 60px; max-width:1560px; }}
  .sub {{ color:var(--dim); font-size:14px; }}
  .cap {{ color:var(--dim); font-size:12.5px; margin-top:3px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid #8d63d6; padding:10px 14px; margin:12px 0; font-size:14px; }}
  .opts {{ display:grid; grid-template-columns:repeat(3,1fr); gap:16px; margin-top:14px; }}
  .opt {{ background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; }}
  .opt img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; margin-top:6px; background:#000; }}
  .opt details {{ margin-top:8px; }}
  .opt summary {{ cursor:pointer; color:var(--gold); font-size:13px; }}
  .game {{ display:grid; grid-template-columns:minmax(260px, 420px) 1fr; gap:18px; align-items:start; }}
  .game video {{ width:100%; display:block; border:1px solid #000; border-radius:6px; background:#000; }}
  .game img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; margin-top:8px; }}
  .row2 {{ display:grid; grid-template-columns:1fr 1fr; gap:14px; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  @media (max-width:900px) {{ .opts {{ grid-template-columns:1fr; }} .game {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>Bloco de Tinta no jogo &mdash; <em>cor do card, &iacute;cone do HUD e texto do an&uacute;ncio</em> + bloco em a&ccedil;&atilde;o</h1>
  <div class="sub">Egistone &middot; 2026-12-21 &middot; visual do bloco aprovado pelo criador: op&ccedil;&atilde;o B &ldquo;Pigmentos em Mancha&rdquo; (12 pigmentos, movimento aleat&oacute;rio, &asymp;2&times; maiores). Tudo abaixo &eacute; captura real do jogo (Godot 4.7.2, 720&times;1280).</div>
</header>
<div class="wrap">

<p class="note"><b>Aguardando o criador escolher:</b> (1) cor do card/banner, (2) &iacute;cone do HUD, (3) texto do an&uacute;ncio. As tr&ecirc;s escolhas s&atilde;o independentes. Ainda n&atilde;o h&aacute; som escolhido para o bloco de tinta (a onda toca provisoriamente o som da onda do selo).</p>

<h2>O bloco em a&ccedil;&atilde;o (v&iacute;deo real in-game, Movie Maker 720&times;1280, 30 fps)</h2>
<div class="game">
  <div>
    <video src="video/ink_block_ingame.mp4" controls playsinline loop muted autoplay preload="metadata" poster="img/ink_0b_banner.jpg"></video>
    <div class="cap">Onda pr&oacute;pria (fase 8): card de amea&ccedil;a com contagem, an&uacute;ncio, o bloco cai, o rel&oacute;gio global de 8 s carrega 0,4 s (a face brilha e pinga tinta), lan&ccedil;a gotas nos 8 vizinhos (laterais na hora, diagonais 0,125 s depois) e cada vizinho vira outro tipo aleat&oacute;rio; o que a tinta forma limpa sozinho como chain. Um segundo bloco de tinta &eacute; colocado no meio da pilha s&oacute; para a demonstra&ccedil;&atilde;o.</div>
  </div>
  <div>
    <img src="img/video_contato.jpg" alt="Contact sheet do video">
    <div class="cap">Quadros do v&iacute;deo em v&aacute;rios instantes (auditado do in&iacute;cio ao fim).</div>
    <img src="img/contato_pulso.jpg" alt="Sequencia do pulso">
    <div class="cap">O pulso de 8 s, recorte do tabuleiro.</div>
    <div class="row2">
      <div><img src="img/ink_0b_banner.jpg" alt="Banner TINTA CAINDO"><div class="cap">An&uacute;ncio + card no topo.</div></div>
      <div><img src="img/ink_5_after.jpg" alt="Depois do pulso"><div class="cap">Depois do pulso.</div></div>
    </div>
  </div>
</div>

<h2>Escolha 1 &mdash; Cor do card do HUD e do an&uacute;ncio</h2>
<p class="sub">O card (nos &uacute;ltimos 10 s antes da onda) e a fita do an&uacute;ncio na cor escolhida.</p>
<div class="opts">{color_cards}
</div>

<h2>Escolha 2 &mdash; &Iacute;cone do HUD (glifo do card)</h2>
<p class="sub">O glifo de l&aacute;pis no card, com o n&uacute;mero de blocos da pr&oacute;xima onda e a contagem em segundos.</p>
<div class="opts">{glyph_cards}
</div>

<h2>Escolha 3 &mdash; Texto do an&uacute;ncio</h2>
<p class="sub">A faixa que aparece quando a onda cai, com as manchas de pigmento escorrendo.</p>
<div class="opts">{text_cards}
</div>

<h2>Regras implementadas (confirme se &eacute; isso)</h2>
<ul>
  <li><b>Onda:</b> fase 8 em diante; 1&ordm; em 40 s; intervalo 50 s + 4 s por fase depois da 8; 1 bloco, ou 2 com chance 2% (+1% por fase, teto 10%).</li>
  <li><b>Pulso:</b> um rel&oacute;gio global de 8 s (conta desde o 1&ordm; que pousou); pinta os 8 vizinhos com s&iacute;mbolo aleat&oacute;rio (pode repetir); especiais vizinhos viram blocos normais; n&atilde;o cria especiais; n&atilde;o toca nos negativos (m&uacute;mia, pedra de Apep, areia, selo) nem em outro bloco de tinta.</li>
  <li><b>Universal:</b> combina com qualquer s&iacute;mbolo (precisa de pelo menos um bloco real na linha) e some como bloco normal; arrast&aacute;vel; magias e poderes destrutivos o destroem.</li>
  <li><b>Match criado pela tinta:</b> limpa sozinho e conta como chain.</li>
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
