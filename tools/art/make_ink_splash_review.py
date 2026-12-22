"""Review page of the four INK block splash banners D..G (Egistone, 2026-12-21).
Inputs: captures/ink_splash_{d,e,f,g}/banner_{0..4}.png (0.2/0.5/1.0/1.7/2.3 s), <scratchpad>/sm_{d,e,f,g}/f*.png and
splash_{d,e,f,g}.mp4 (Movie Maker 720x1280 30 fps). Run: python tools/art/make_ink_splash_review.py
"""
import glob
import os
import shutil

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "bloco-tinta-splashes-2026-12-21")
IMG = os.path.join(PAGE, "img")
VID = os.path.join(PAGE, "video")
CAP = os.path.join(ROOT, "captures")
SC = r"C:\Users\zerke\AppData\Local\Temp\claude\s\111908152878\scratchpad"
OPTS = {
    "d": ("Splash de impacto", "Uma gota carregada (antecipa&ccedil;&atilde;o) explode num splash enorme de espetos com ligamentos que se soltam em gotas; o splash passa do tamanho e assenta (overshoot), 34 gotas dos 12 pigmentos voam em par&aacute;bolas com gravidade e escorridos descem."),
    "e": ("Arremesso", "Uma bola de tinta &eacute; jogada da esquerda (estica no caminho, deixa gotas), achata na parede (squash) e vira um splash direcional: espetos e rastros de velocidade apontam para onde foi lan&ccedil;ada; um segundo splat de pigmento cai por cima."),
    "f": ("Tr&ecirc;s respingos", "Tr&ecirc;s splashes pousam em sequ&ecirc;ncia (squash em cada impacto): dois nos pigmentos sorteados nas pontas e o grande em &iacute;ndigo no meio, que carrega as palavras."),
    "g": ("Coroa de gota", "Uma gota cai (estica), bate numa po&ccedil;a fina e uma coroa de respingo sobe com uma gota em cada ponta, an&eacute;is correm pela po&ccedil;a, que se espalha como uma mancha irregular at&eacute; virar a faixa."),
}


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
    for o in OPTS:
        W = 640
        crops = []
        for i in range(5):
            im = Image.open(os.path.join(CAP, "ink_splash_" + o, "banner_%d.png" % i)).convert("RGB")
            crops.append(crop_logical(im, (0, 120, 720, 420), W / 720.0))
        h = crops[0].size[1]
        sheet = Image.new("RGB", (W * 2, (h + 24) * 3), (14, 11, 9))
        dr = ImageDraw.Draw(sheet)
        for i, c in enumerate(crops):
            x = (i % 2) * W
            y = (i // 2) * (h + 24)
            sheet.paste(c, (x, y))
            dr.text((x + 6, y + h + 3), labels[i], font=font(15), fill=(240, 228, 208))
        sheet.save(os.path.join(IMG, "splash_%s.jpg" % o), quality=90)
        Image.open(os.path.join(CAP, "ink_splash_" + o, "banner_1.png")).convert("RGB").save(os.path.join(IMG, "splash_%s_full.jpg" % o), quality=88)
        frames = sorted(glob.glob(os.path.join(SC, "sm_" + o, "f*.png")))
        n = len(frames)
        # the banner plays after the entrance wipe: sample the last 60% of the movie densely
        idx = [int(n * (0.38 + 0.062 * k)) for k in range(10)]
        w, hh = 300, 100
        ms = Image.new("RGB", (w * 5, hh * 2), (12, 10, 8))
        d2 = ImageDraw.Draw(ms)
        for k, i in enumerate(idx):
            im = Image.open(frames[min(i, n - 1)]).convert("RGB")
            c = crop_logical(im, (0, 150, 720, 410), w / 720.0)
            ms.paste(c.resize((w, hh)), ((k % 5) * w, (k // 5) * hh))
            d2.text(((k % 5) * w + 4, (k // 5) * hh + 2), "%.1fs" % (i / 30.0), font=font(12), fill=(255, 240, 160))
        ms.save(os.path.join(IMG, "video_contato_%s.jpg" % o), quality=86)
        src = os.path.join(SC, "splash_%s.mp4" % o)
        if os.path.exists(src):
            shutil.copyfile(src, os.path.join(VID, "splash_%s.mp4" % o))

    blocks = ""
    for o, (title, desc) in OPTS.items():
        L = o.upper()
        blocks += f"""
<section class="opt">
  <h2>{L} &middot; {title}</h2>
  <p class="sub">{desc}</p>
  <div class="game">
    <div>
      <video src="video/splash_{o}.mp4" controls playsinline loop muted autoplay preload="metadata" poster="img/splash_{o}_full.jpg"></video>
      <div class="cap">V&iacute;deo real in-game (Movie Maker 720&times;1280, 30 fps): a onda cai e o an&uacute;ncio toca por 2,5 s.</div>
    </div>
    <div>
      <img src="img/splash_{o}.jpg" alt="Quadros do splash {L}">
      <div class="cap">Stills do an&uacute;ncio a 0,2 / 0,5 / 1,0 / 1,7 / 2,3 s depois da queda.</div>
    </div>
  </div>
  <img class="sheet" src="img/video_contato_{o}.jpg" alt="Contact sheet {L}">
  <div class="cap">Quadros do v&iacute;deo durante o an&uacute;ncio.</div>
</section>"""

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Bloco de Tinta: an&uacute;ncio em splashes de tinta (4 op&ccedil;&otilde;es)</title>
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
  <h1>Bloco de Tinta &mdash; an&uacute;ncio em <em>splashes de tinta</em> (4 op&ccedil;&otilde;es)</h1>
  <div class="sub">Egistone &middot; 2026-12-21 &middot; no lugar das manchas redondas: splashes de espetos, ligamentos e gotas. Cor base &iacute;ndigo-carv&atilde;o do card (<code>#3b3f66</code>) + os 12 pigmentos. Texto provis&oacute;rio: <b>TINTA CAINDO!</b>.</div>
</header>
<div class="wrap">
<p class="note"><b>Aguardando o criador escolher D, E, F ou G</b> (ou dizer o que mudar). Passada de motion design (skill <code>godot-animation</code>: tweens com easing, suaviza&ccedil;&atilde;o independente de frame): <b>antecipa&ccedil;&atilde;o</b> antes do impacto, <b>overshoot e assentamento</b> do splash, <b>squash &amp; stretch</b> no impacto e no voo, <b>gotas balísticas</b> com gravidade e rastro (a&ccedil;&atilde;o secund&aacute;ria), <b>ligamentos</b> que se soltam em gotas, <b>escalonamento</b> (as partes n&atilde;o entram juntas) e sa&iacute;da com fade. Cada onda sorteia um layout novo. Para comparar com o papiro anterior (C): <code>--ink-banner=C</code>.</p>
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
