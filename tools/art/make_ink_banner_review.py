"""Review page of the three new INK block announcement banners + the picked card (colour C) and redrawn glyph
(Egistone, 2026-12-21). Inputs: captures/ink_banner_{a,b,c}/banner_{0..4}.png (stills at 0.2/0.5/1.0/1.7/2.3 s),
<scratchpad>/bm_{a,b,c}/f*.png + banner_{a,b,c}.mp4 (Movie Maker 720x1280 30 fps), captures/ink_opt_a/ink_card.png.
Run: python tools/art/make_ink_banner_review.py
"""
import glob
import os
import shutil

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "bloco-tinta-banner-2026-12-21")
IMG = os.path.join(PAGE, "img")
VID = os.path.join(PAGE, "video")
CAP = os.path.join(ROOT, "captures")
SC = r"C:\Users\zerke\AppData\Local\Temp\claude\s\111908152878\scratchpad"
OPTS_OLD = {
    "a": ("Estampa de mancha", "Uma mancha enorme de &iacute;ndigo-carv&atilde;o bate na tela (a estampa), respingos voam, uma franja dos 12 pigmentos estoura na borda e escorridos descem."),
    "b": ("Pincelada", "Uma pincelada larga cruza a tela com cerdas e ponta irregular, as palavras s&atilde;o pintadas atr&aacute;s dela, uma fileira dos 12 pigmentos &eacute; tocada embaixo e pingos caem."),
    "c": ("Papiro e pigmentos", "Uma tira de papiro se desenrola do centro com as pontas enroladas; os 12 pigmentos florescem como manchas molhadas atr&aacute;s das palavras em tinta &iacute;ndigo e escorrem pela borda."),
}


OPTS = {"c": ("Papiro e pigmentos (v3)", "Op&ccedil;&atilde;o C escolhida; depois do pedido &ldquo;pigmentos demais&rdquo;: 8 manchas grandes (tamanho, posi&ccedil;&atilde;o, cor e ordem sorteados, novo layout a cada onda), nenhuma pequena e 6 respingos; o papiro aparece entre as manchas, que respiram, e escorridos descem da borda. Texto em tinta &iacute;ndigo com halo creme."),}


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
    labels = ["0,2 s", "0,5 s", "1,0 s", "1,7 s", "2,3 s"]
    for o in "c":
        # strip of the 5 stills, banner area
        W = 640
        crops = []
        for i in range(5):
            im = Image.open(os.path.join(CAP, "ink_banner_c2", "banner_%d.png" % i)).convert("RGB")
            crops.append(crop_logical(im, (0, 120, 720, 420), W / 720.0))
        h = crops[0].size[1]
        sheet = Image.new("RGB", (W * 2, (h + 24) * 3), (14, 11, 9))
        dr = ImageDraw.Draw(sheet)
        for i, c in enumerate(crops):
            x = (i % 2) * W
            y = (i // 2) * (h + 24)
            sheet.paste(c, (x, y))
            dr.text((x + 6, y + h + 3), labels[i], font=font(15), fill=(240, 228, 208))
        sheet.save(os.path.join(IMG, "banner_%s.jpg" % o), quality=90)
        # full frame still at 1.0 s
        Image.open(os.path.join(CAP, "ink_banner_c2", "banner_2.png")).convert("RGB").save(os.path.join(IMG, "banner_%s_full.jpg" % o), quality=88)
        # video contact sheet
        frames = sorted(glob.glob(os.path.join(SC, "bm_" + o, "f*.png")))
        n = len(frames)
        idx = [int(n * k / 10.0) for k in range(10)]
        w, hh = 300, 100
        ms = Image.new("RGB", (w * 5, hh * 2), (12, 10, 8))
        d2 = ImageDraw.Draw(ms)
        for k, i in enumerate(idx):
            im = Image.open(frames[min(i, n - 1)]).convert("RGB")
            c = crop_logical(im, (0, 150, 720, 410), w / 720.0)
            ms.paste(c.resize((w, hh)), ((k % 5) * w, (k // 5) * hh))
            d2.text(((k % 5) * w + 4, (k // 5) * hh + 2), "%.1fs" % (i / 30.0), font=font(12), fill=(255, 240, 160))
        ms.save(os.path.join(IMG, "video_contato_%s.jpg" % o), quality=86)
        src = os.path.join(SC, "banner_%s.mp4" % o)
        if os.path.exists(src):
            shutil.copyfile(src, os.path.join(VID, "banner_%s.mp4" % o))
    # card with the picked colour and glyph
    card = Image.open(os.path.join(CAP, "ink_opt_a", "ink_card.png")).convert("RGB")
    crop_logical(card, (560, 100, 720, 230), 3.0).save(os.path.join(IMG, "card_escolhido.jpg"), quality=93)
    card.save(os.path.join(IMG, "card_full.jpg"), quality=88)

    blocks = ""
    for o, (title, desc) in OPTS.items():
        L = o.upper()
        blocks += f"""
<section class="opt">
  <h2>{L} &middot; {title}</h2>
  <p class="sub">{desc}</p>
  <div class="game">
    <div>
      <video src="video/banner_{o}.mp4" controls playsinline loop muted autoplay preload="metadata" poster="img/banner_{o}_full.jpg"></video>
      <div class="cap">V&iacute;deo real in-game (Movie Maker 720&times;1280, 30 fps): a onda cai e o an&uacute;ncio toca por 2,5 s.</div>
    </div>
    <div>
      <img src="img/banner_{o}.jpg" alt="Quadros do banner {L}">
      <div class="cap">Stills do an&uacute;ncio a 0,2 / 0,5 / 1,0 / 1,7 / 2,3 s depois da queda.</div>
    </div>
  </div>
  <img class="sheet" src="img/video_contato_{o}.jpg" alt="Contact sheet {L}">
  <div class="cap">Quadros do v&iacute;deo ao longo da anima&ccedil;&atilde;o.</div>
</div>
</section>"""

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Bloco de Tinta: 3 novos an&uacute;ncios + card escolhido</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:27px; color:var(--gold); font-weight:normal; }}
  h2 {{ margin:0 0 4px; font-size:23px; color:var(--hot); font-weight:normal; }}
  .wrap {{ padding:0 32px 60px; max-width:1500px; }}
  .sub {{ color:var(--dim); font-size:14px; margin:2px 0 10px; }}
  .cap {{ color:var(--dim); font-size:12.5px; margin-top:3px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid #8d63d6; padding:10px 14px; margin:14px 0; font-size:14px; }}
  .opt {{ background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:16px; margin:18px 0; }}
  .game {{ display:grid; grid-template-columns:minmax(260px,400px) minmax(300px,1fr); gap:16px; align-items:start; }}
  .game video, .game img, .sheet {{ width:100%; display:block; border:1px solid #000; border-radius:5px; background:#000; }}
  .sheet {{ margin-top:12px; max-width:1000px; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  @media (max-width:900px) {{ .game {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>Bloco de Tinta &mdash; an&uacute;ncio C (Papiro e pigmentos) v3 + card escolhido</h1>
  <div class="sub">Egistone &middot; 2026-12-21 &middot; o an&uacute;ncio usa o &iacute;ndigo-carv&atilde;o do card (<code>#3b3f66</code>) com os 12 pigmentos como acento. Texto provis&oacute;rio: <b>TINTA CAINDO!</b> (o texto ainda n&atilde;o foi escolhido).</div>
</header>
<div class="wrap">
<p class="note"><b>Aguardando o julgamento do criador sobre o an&uacute;ncio C v3 (8 manchas).</b> Cor do card escolhida: C &ldquo;&Iacute;ndigo-carv&atilde;o&rdquo;. &Iacute;cone escolhido: C &ldquo;Mancha com respingos&rdquo;, redesenhado para n&atilde;o parecer um olho (uma mancha irregular com um bra&ccedil;o de respingo e gotas, sem anel nem ponto central).</p>

<section class="opt">
  <h2>Card do HUD com a cor e o &iacute;cone escolhidos</h2>
  <div class="game">
    <div><img src="img/card_escolhido.jpg" alt="Card escolhido"><div class="cap">O card (nos 10 s antes da onda) com a contagem.</div></div>
    <div><img src="img/card_full.jpg" alt="Still completo" style="max-width:380px"><div class="cap">Still completo do jogo.</div></div>
  </div>
</section>
{blocks}
</div>
</body>
</html>
"""
    with open(os.path.join(PAGE, "index.html"), "w", encoding="utf-8") as fh:
        fh.write(html)
    print("page built")


if __name__ == "__main__":
    main()
