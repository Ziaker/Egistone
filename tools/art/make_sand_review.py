"""Builds the review page for the 3 sand options video (Egistone, 2026-12-20).

Creator request: video of the 3 sand options in the distorted-background filter, with the sand covering the bottom
blocks (no more bottom overlay/halftone band), 3D scenery hidden, HUD (spell cards + raise scroller) kept, blocks
unchanged.

Inputs (Movie Maker 720x1280 30 fps, 3 chunks of 11 s: 1 s title card + 10 s gameplay):
  C:/Users/zerke/AppData/Local/Temp/opencode/sand_video/c1..c3/f*.png + f.wav
Outputs:
  docs/art-previews/areia-3-opcoes-2026-12-20/{index.html, img/*, video/areia_3_opcoes.mp4}
Run: python tools/art/make_sand_review.py
"""
import html
import os
import shutil
import subprocess

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "areia-3-opcoes-2026-12-20")
IMG = os.path.join(PAGE, "img")
VID = os.path.join(PAGE, "video")
BASE = r"C:\Users\zerke\AppData\Local\Temp\opencode\sand_video"
FFMPEG = shutil.which("ffmpeg") or r"C:\Users\zerke\go\bin\ffmpeg.exe"

OPTIONS = [
    {
        "key": "op1", "chunk": "c1", "num": "OPÇÃO 1 / 3", "title": "Duna 3D translúcida",
        "desc": "A duna de areia 3D volta na frente do fundo distorcido, cobrindo os blocos de baixo (a fileira que "
                "vem subindo fica enterrada atrás dela, como no jogo normal), com opacidade baixa (45%): o fundo "
                "distorcido aparece através da duna e as ondas/ripples continuam animando. Sem o overlay escuro + "
                "halftone do rodapé.",
    },
    {
        "key": "op2", "chunk": "c2", "num": "OPÇÃO 2 / 3", "title": "Areia como arte do filtro",
        "desc": "A textura de areia (paleta crest/trough/drift + ripples assimétricos + swells + vento do "
                "sand_front.gdshader, gerada em prototypes/bg_lab/photos/areia.png) é a imagem de fundo passada na "
                "shader de distorção, em tela inteira, como as 3 fotos; sem nenhuma geometria 3D. A shader aplica "
                "swirl/wave/ripple, posterize, dither, scanlines, curvatura e o ciclo de matiz do preset.",
    },
    {
        "key": "op3", "chunk": "c3", "num": "OPÇÃO 3 / 3", "title": "Padrão de areia dentro do filtro",
        "desc": "As fotos seguem distorcidas e o padrão da areia (cores crest/trough/drift + linhas de ripple/vento "
                "do sand_front.gdshader) entra como camada translúcida (50%) dentro da própria shader do filtro, "
                "seguindo o mesmo warp; sem objeto 3D, a areia é só efeito.",
    },
]


def font(sz):
    try:
        return ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", sz)
    except Exception:
        return ImageFont.load_default()


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode != 0:
        print("cmd failed", r.returncode, " ".join(cmd))
        print(r.stderr[-1200:])
    return r.returncode


def frame(chunk, i):
    return os.path.join(BASE, chunk, "f%08d.png" % i)


def main():
    os.makedirs(IMG, exist_ok=True)
    os.makedirs(VID, exist_ok=True)

    # 1. encode the 3 chunks with their audio, then concat (identical streams -> stream copy)
    parts = []
    for o in OPTIONS:
        ch = o["chunk"]
        out = os.path.join(BASE, ch + ".mp4")
        cmd = [FFMPEG, "-y", "-framerate", "30", "-i", os.path.join(BASE, ch, "f%08d.png"),
               "-i", os.path.join(BASE, ch, "f.wav"),
               "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "23", "-preset", "medium",
               "-c:a", "aac", "-b:a", "96k", "-shortest", "-movflags", "+faststart", out]
        run(cmd)
        parts.append(out)
        print("chunk", ch, os.path.getsize(out) // 1024, "KB")
    lst = os.path.join(BASE, "list.txt")
    with open(lst, "w", encoding="utf-8") as f:
        for p in parts:
            f.write("file '%s'\n" % p.replace("\\", "/"))
    final = os.path.join(VID, "areia_3_opcoes.mp4")
    run([FFMPEG, "-y", "-f", "concat", "-safe", "0", "-i", lst, "-c", "copy", "-movflags", "+faststart", final])
    print("final", os.path.getsize(final) // 1024 // 1024, "MB")

    # 2. stills from the movie frames (true 720x1280)
    cards = ""
    for o in OPTIONS:
        ch = o["chunk"]
        for label, idx in [("card", 15), ("a", 120), ("b", 240)]:
            src = frame(ch, idx)
            im = Image.open(src).convert("RGB")
            im.save(os.path.join(IMG, "%s_%s.jpg" % (o["key"], label)), quality=90)
        cards += (
            '<section class="opt">\n'
            '  <h2>%s &mdash; %s</h2>\n'
            '  <p>%s</p>\n'
            '  <div class="row">\n'
            '    <figure><img loading="lazy" src="img/%s_card.jpg" alt="card"><figcaption class="cap">Card de abertura (1,0 s)</figcaption></figure>\n'
            '    <figure><img loading="lazy" src="img/%s_a.jpg" alt="gameplay 4s"><figcaption class="cap">Gameplay real &mdash; 4,0 s do trecho</figcaption></figure>\n'
            '    <figure><img loading="lazy" src="img/%s_b.jpg" alt="gameplay 8s"><figcaption class="cap">Gameplay real &mdash; 8,0 s do trecho</figcaption></figure>\n'
            '  </div>\n'
            '</section>\n'
        ) % (html.escape(o["num"]), html.escape(o["title"]), html.escape(o["desc"]),
             o["key"], o["key"], o["key"])

    # 3. contact sheet: 6 frames per chunk (start to end of the 10 s gameplay)
    cw, chh = 150, 267
    picks = [30, 80, 130, 180, 230, 280]
    sheet = Image.new("RGB", (cw * 6, (chh + 20) * 3), (12, 10, 8))
    dr = ImageDraw.Draw(sheet)
    f = font(12)
    for r, o in enumerate(OPTIONS):
        for k, idx in enumerate(picks):
            im = Image.open(frame(o["chunk"], idx)).convert("RGB").resize((cw, chh), Image.LANCZOS)
            x = k * cw
            y = r * (chh + 20)
            sheet.paste(im, (x, y))
            dr.text((x + 4, y + chh + 2), "op%d %.1fs" % (r + 1, idx / 30.0), font=f, fill=(255, 240, 160))
    sheet.save(os.path.join(IMG, "contato_video.jpg"), quality=86)

    page = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone — Areia: 3 opções no filtro do fundo (vídeo real)</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:27px; color:var(--gold); font-weight:normal; }}
  h1 em {{ color:var(--hot); }}
  h2 {{ margin:26px 0 8px; font-size:21px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }}
  .wrap {{ padding:0 32px 60px; max-width:1500px; }}
  .sub {{ color:var(--dim); font-size:14px; }}
  .cap {{ color:var(--dim); font-size:12.5px; margin-top:3px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }}
  .game {{ display:grid; grid-template-columns:minmax(260px, 400px) 1fr; gap:18px; align-items:start; }}
  .game video {{ width:100%; display:block; border:1px solid #000; border-radius:6px; background:#000; }}
  .game img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  .row {{ display:grid; grid-template-columns:repeat(3, 1fr); gap:12px; }}
  figure {{ margin:0; }}
  figure img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  ul {{ margin:4px 0 6px 18px; padding:0; }}
  li {{ margin:3px 0; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  @media (max-width:1100px) {{ .game {{ grid-template-columns:1fr; }} .row {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>Areia: <em>3 opções</em> no filtro do fundo &mdash; vídeo real de gameplay</h1>
  <div class="sub">Egistone &middot; 2026-12-20 &middot; 33 s (3 &times; 11 s: card de 1 s + 10 s de gameplay real), Movie Maker 720&times;1280, 30 fps. Fase VI, partida real.</div>
</header>
<div class="wrap">

<div class="note"><b>O que está no vídeo:</b> as 3 opções de areia no layout sem o cenário 3D (sem pilares de pedra, sem poço, sem mapa), com o fundo distorcido animado em tela inteira, o HUD do jogo mantido (cartões do topo, as 4 cartas de magia à esquerda e o scroller SUBIR à direita) e os <b>blocos inalterados</b>. O overlay escuro + halftone do rodapé <b>não existe mais</b>: com a areia de volta, os blocos que vêm de baixo ficam atrás da duna (opção 1); nas opções 2 e 3 a areia é fundo/padrão do filtro, sem geometria 3D. Fundo das opções 1 e 3: foto 3 (palmeiras) com o preset Coffee Break; opção 2: arte de areia com o mesmo preset. O ciclo de matiz do preset faz a cor girar ao longo dos 10 s.</div>

<h2>Vídeo completo (33 s, com som)</h2>
<div class="game">
  <div>
    <video src="video/areia_3_opcoes.mp4" controls playsinline loop muted autoplay preload="auto" poster="img/op1_a.jpg"></video>
    <div class="cap">0:00 Opção 1 &rarr; 0:11 Opção 2 &rarr; 0:22 Opção 3 &rarr; 0:33 fim. Cada trecho abre com um card de 1 s e mostra 10 s de gameplay real (swaps, matches, magias, ondas, SUBIR).</div>
  </div>
  <div>
    <img src="img/contato_video.jpg" alt="Contact sheet do video">
    <div class="cap">O vídeo em 18 instantes (6 por opção, do in&iacute;cio ao fim de cada trecho).</div>
  </div>
</div>

{cards}

<h2>Arquivos e mudanças</h2>
<ul>
  <li><code>prototypes/egistone/sand_front.gdshader</code> &mdash; uniform <code>alpha</code> (duna 3D translúcida; 45% na opção 1).</li>
  <li><code>scripts/game_3d.gd</code> &mdash; <code>set_sand_option(opt)</code> (1 duna 3D translúcida cobrindo a fileira que vem de baixo; 2 arte de areia no filtro; 3 padrão de areia dentro do filtro), <code>BG_FX_ARTS["areia"]</code>, <code>sand_mix</code> no neutro; o overlay/halftone do rodapé é desligado com a areia.</li>
  <li><code>prototypes/bg_lab/bg_lab.gdshader</code> &mdash; camada de padrão de areia (<code>sand_mix</code>, <code>sand_scale</code>, <code>sand_speed</code>, <code>sand_angle</code>, cores crest/trough/drift) misturada depois do tratamento de cor do filtro.</li>
  <li><code>prototypes/bg_lab/photos/areia.png</code> &mdash; arte de areia 941&times;1672 gerada por <code>tools/art/make_sand_art.py</code> (mesma matemática do <code>sand_front.gdshader</code>).</li>
  <li><code>tests/probe_bg_fx_video.gd</code> &mdash; <code>--sand-video</code>, <code>--sand-only=N</code>, <code>--sand-opt=N</code>, cards de abertura; watchdog em tempo de jogo.</li>
  <li><code>tools/art/make_sand_review.py</code> &mdash; monta esta página.</li>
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
