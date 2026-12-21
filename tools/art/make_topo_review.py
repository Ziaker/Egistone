"""Review page: halftone back BEHIND the blocks (marks the top of the board) on option 1 with the chosen vulto
(Egistone, 2026-12-21). Video: 11 s Movie Maker 720x1280 30 fps (1 s card + 10 s gameplay, Fase VI).

Inputs: C:/Users/zerke/AppData/Local/Temp/opencode/topo_video/v1/f*.png + f.wav
Outputs: docs/art-previews/halftone-topo-vulto-2026-12-21/{index.html, img/*, video/halftone_topo.mp4}
Run: python tools/art/make_topo_review.py
"""
import os
import shutil
import subprocess

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "halftone-topo-vulto-2026-12-21")
IMG = os.path.join(PAGE, "img")
VID = os.path.join(PAGE, "video")
BASE = r"C:\Users\zerke\AppData\Local\Temp\opencode\topo_video\v1"
FFMPEG = shutil.which("ffmpeg") or r"C:\Users\zerke\go\bin\ffmpeg.exe"


def font(sz):
    try:
        return ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", sz)
    except Exception:
        return ImageFont.load_default()


def frame(i):
    return os.path.join(BASE, "f%08d.png" % i)


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode != 0:
        print("cmd failed", r.returncode, " ".join(cmd))
        print(r.stderr[-1200:])


def main():
    os.makedirs(IMG, exist_ok=True)
    os.makedirs(VID, exist_ok=True)
    mp4 = os.path.join(VID, "halftone_topo.mp4")
    run([FFMPEG, "-y", "-framerate", "30", "-i", os.path.join(BASE, "f%08d.png"), "-i", os.path.join(BASE, "f.wav"),
         "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "23", "-preset", "medium",
         "-c:a", "aac", "-b:a", "96k", "-shortest", "-movflags", "+faststart", mp4])
    print("mp4", os.path.getsize(mp4) // 1024, "KB")

    stills = [("card", 15, "Card de abertura (1,0 s)"), ("a", 120, "Gameplay real — 4,0 s"),
              ("b", 240, "Gameplay real — 8,0 s")]
    cards = ""
    for key, idx, cap in stills:
        Image.open(frame(idx)).convert("RGB").save(os.path.join(IMG, "topo_%s.jpg" % key), quality=90)
    cards += (
        '<div class="row">\n'
        '  <figure><img loading="lazy" src="img/topo_card.jpg" alt="card"><figcaption class="cap">Card de abertura (1,0 s)</figcaption></figure>\n'
        '  <figure><img loading="lazy" src="img/topo_a.jpg" alt="gameplay 4s"><figcaption class="cap">Gameplay real — 4,0 s (halftone atrás dos blocos, topo marcado; vulto na areia)</figcaption></figure>\n'
        '  <figure><img loading="lazy" src="img/topo_b.jpg" alt="gameplay 8s"><figcaption class="cap">Gameplay real — 8,0 s</figcaption></figure>\n'
        '</div>\n'
    )

    cw, chh = 150, 267
    picks = [30, 80, 130, 180, 230, 290]
    sheet = Image.new("RGB", (cw * 6, chh + 20), (12, 10, 8))
    dr = ImageDraw.Draw(sheet)
    f = font(12)
    for k, idx in enumerate(picks):
        im = Image.open(frame(idx)).convert("RGB").resize((cw, chh), Image.LANCZOS)
        sheet.paste(im, (k * cw, 0))
        dr.text((k * cw + 4, chh + 2), "%.1fs" % (idx / 30.0), font=f, fill=(255, 240, 160))
    sheet.save(os.path.join(IMG, "contato_video.jpg"), quality=86)

    page = """<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone — Halftone atrás dos blocos (marca o topo) + vulto na Opção 1</title>
<style>
  :root { --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }
  * { box-sizing:border-box; }
  body { margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }
  header { padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }
  h1 { margin:0 0 6px; font-size:27px; color:var(--gold); font-weight:normal; }
  h1 em { color:var(--hot); }
  h2 { margin:26px 0 8px; font-size:21px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }
  .wrap { padding:0 32px 60px; max-width:1500px; }
  .sub { color:var(--dim); font-size:14px; }
  .cap { color:var(--dim); font-size:12.5px; margin-top:3px; }
  .note { background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }
  .game { display:grid; grid-template-columns:minmax(260px, 400px) 1fr; gap:18px; align-items:start; }
  .game video { width:100%; display:block; border:1px solid #000; border-radius:6px; background:#000; }
  .game img { width:100%; display:block; border:1px solid var(--line); border-radius:4px; }
  .row { display:grid; grid-template-columns:repeat(3, 1fr); gap:12px; }
  figure { margin:0; }
  figure img { width:100%; display:block; border:1px solid var(--line); border-radius:4px; }
  ul { margin:4px 0 6px 18px; padding:0; }
  li { margin:3px 0; }
  code { background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }
  @media (max-width:1100px) { .game { grid-template-columns:1fr; } .row { grid-template-columns:1fr; } }
</style>
</head>
<body>
<header>
  <h1>Halftone <em>atrás dos blocos</em> (marca o topo) + vulto na Opção 1</h1>
  <div class="sub">Egistone &middot; 2026-12-21 &middot; vídeo real de 11 s (card de 1 s + 10 s de gameplay, Fase VI), Movie Maker 720&times;1280, 30 fps.</div>
</header>
<div class="wrap">

<div class="note"><b>O que está no vídeo:</b> a Opção 1 (duna 3D translúcida 45%, foto 3 + Coffee Break) com o <b>vulto</b> (blocos que vêm de baixo aparecendo como silhueta através da areia) e o <b>halftone de volta atrás dos blocos</b>: grade de pontos a 45&deg; cobrindo todo o campo de blocos (board 120,210 480&times;960 + padding 12, cantos arredondados, borda suave), desenhada na CanvasLayer -5 (acima do fundo animado -10, abaixo do mundo 3D): os blocos ficam na frente, sem nenhuma alteração, e a borda de cima do halftone marca onde fica o topo. Sem o overlay escuro e sem a faixa de baixo.</div>

<h2>Vídeo real (11 s, com som)</h2>
<div class="game">
  <div>
    <video src="video/halftone_topo.mp4" controls playsinline loop muted autoplay preload="auto" poster="img/topo_a.jpg"></video>
    <div class="cap">Gameplay real da Opção 1 com halftone atrás dos blocos + vulto dos blocos que vêm de baixo.</div>
  </div>
  <div>
    <img src="img/contato_video.jpg" alt="Contact sheet do video">
    <div class="cap">O trecho em 6 instantes.</div>
  </div>
</div>

<h2>Stills 720&times;1280</h2>
""" + cards + """
<h2>O que mudou</h2>
<ul>
  <li><code>scripts/fx/halftone_shadow.gdshader</code> &mdash; volta a ser o painel de halftone do campo de blocos: retângulo arredondado (board 120,210 480&times;960 + pad 12, feather 16, raio 22), pontos a 45&deg; (célula 10, raio 0.30..0.47, tinta escura), só os pontos (sem retângulo escuro).</li>
  <li><code>scripts/game_3d.gd</code> &mdash; <code>halftone_shadow_layer</code> de volta na <code>layer = -5</code> (atrás do mundo 3D/blocos, na frente do fundo animado) e visível no layout sem cenário 3D; <code>set_sand_option()</code> não desliga mais o halftone.</li>
  <li><b>Opção 1:</b> continua com o vulto escolhido pelo criador (<code>SAND_REF_DEFAULT = 2</code>): blocos que vêm de baixo atrás da duna translúcida com brilho total.</li>
  <li>Opções 2 e 3 usam o mesmo halftone atrás dos blocos (o painel é o mesmo para o layout sem cenário 3D).</li>
</ul>

<p class="note"><b>Aguardando o julgamento visual do criador.</b></p>

</div>
</body>
</html>
"""
    with open(os.path.join(PAGE, "index.html"), "w", encoding="utf-8") as f:
        f.write(page)
    print("page written", os.path.join(PAGE, "index.html"))


if __name__ == "__main__":
    main()
