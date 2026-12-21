"""Builds the review page for the 1-minute gameplay video with the animated distorted background (Egistone, 2026-12-20).

Creator request: 1 minute of gameplay following the lab aesthetic, without the pillars/sand, with the game effect,
keeping the main game aesthetic and never changing the blocks; plus a halftone shadow under the whole block field,
extended down to the bottom edge.

Inputs:
  captures/bg_fx/all_*.png                                        stills 720x1280 (from Movie Maker frames)
  C:/Users/zerke/AppData/Local/Temp/opencode/bg_fx_video/f*.png + f.wav   Movie Maker 720x1280 30 fps (~60 s)
Outputs:
  docs/art-previews/gameplay-fundo-distorcao-2026-12-20/{index.html, img/*, video/gameplay_fundo.mp4}
Run: python tools/art/make_bg_fx_review.py
"""
import glob
import html
import os
import shutil
import subprocess

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "gameplay-fundo-distorcao-2026-12-20")
IMG = os.path.join(PAGE, "img")
VID = os.path.join(PAGE, "video")
STILLS = os.path.join(ROOT, "captures", "bg_fx")
FRAMES = r"C:\Users\zerke\AppData\Local\Temp\opencode\bg_fx_video"
FFMPEG = shutil.which("ffmpeg") or r"C:\Users\zerke\go\bin\ffmpeg.exe"

STILL_NAMES = {
    "foto1_coffee": "Foto 1 (ruínas) · Coffee Break",
    "foto2_coffee": "Foto 2 (Abu Simbel) · Coffee Break",
    "foto2_swirl": "Foto 2 (Abu Simbel) · Redemoinho",
    "foto3_coffee": "Foto 3 (palmeiras) · Coffee Break",
    "foto3_swirl": "Foto 3 (palmeiras) · Redemoinho",
    "foto1_swirl": "Foto 1 (ruínas) · Redemoinho",
    "foto2_dither": "Foto 2 (Abu Simbel) · Dither Pixel",
    "foto1_crt": "Foto 1 (ruínas) · CRT",
}


def font(sz):
    try:
        return ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", sz)
    except Exception:
        return ImageFont.load_default()


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode != 0:
        print("cmd failed", r.returncode, " ".join(cmd))
        print(r.stderr[-1500:])
    return r.returncode


def main():
    os.makedirs(IMG, exist_ok=True)
    os.makedirs(VID, exist_ok=True)
    frames = sorted(glob.glob(os.path.join(FRAMES, "f*.png")))
    mp4 = os.path.join(VID, "gameplay_fundo.mp4")
    if frames:
        wav = os.path.join(FRAMES, "f.wav")
        cmd = [FFMPEG, "-y", "-framerate", "30", "-start_number", "0", "-i", os.path.join(FRAMES, "f%08d.png")]
        if os.path.exists(wav):
            cmd += ["-i", wav]
        cmd += ["-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "24", "-preset", "medium"]
        if os.path.exists(wav):
            cmd += ["-c:a", "aac", "-b:a", "96k", "-shortest"]
        cmd += ["-movflags", "+faststart", mp4]
        run(cmd)
        print("mp4", os.path.getsize(mp4) // 1024 // 1024, "MB,", len(frames), "frames")
    else:
        print("no movie frames; keeping existing mp4")
    duration = "%.1f s" % (len(frames) / 30.0) if frames else "60 s"

    # contact sheet of the video (24 instants audited from start to end)
    if frames:
        n = len(frames)
        picks = [min(n - 1, int(n * k / 23.0)) for k in range(24)]
        cw, ch = 150, 267
        sheet = Image.new("RGB", (cw * 8, (ch + 18) * 3), (12, 10, 8))
        dr = ImageDraw.Draw(sheet)
        f = font(12)
        for k, i in enumerate(picks):
            im = Image.open(frames[i]).convert("RGB").resize((cw, ch), Image.LANCZOS)
            x = (k % 8) * cw
            y = (k // 8) * (ch + 18)
            sheet.paste(im, (x, y))
            dr.text((x + 4, y + ch + 1), "%.1fs" % (i / 30.0), font=f, fill=(255, 240, 160))
        sheet.save(os.path.join(IMG, "contato_video.jpg"), quality=86)

    # stills
    cards = ""
    for key, label in STILL_NAMES.items():
        src = os.path.join(STILLS, "all_%s.png" % key)
        if not os.path.exists(src):
            print("missing still", src)
            continue
        im = Image.open(src).convert("RGB")
        im.save(os.path.join(IMG, "still_%s.jpg" % key), quality=90)
        cards += ('<figure><img loading="lazy" src="img/still_%s.jpg" alt="%s">'
                  '<figcaption class="cap">%s</figcaption></figure>\n' % (key, html.escape(label), html.escape(label)))

    page = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone — Gameplay 1 min: fundo com distorção animada + halftone de sombra</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:27px; color:var(--gold); font-weight:normal; }}
  h1 em {{ color:var(--hot); }}
  h2 {{ margin:34px 0 10px; font-size:21px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }}
  .wrap {{ padding:0 32px 60px; max-width:1500px; }}
  .sub {{ color:var(--dim); font-size:14px; }}
  .cap {{ color:var(--dim); font-size:12.5px; margin-top:3px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }}
  .game {{ display:grid; grid-template-columns:minmax(260px, 400px) 1fr; gap:18px; align-items:start; }}
  .game video {{ width:100%; display:block; border:1px solid #000; border-radius:6px; background:#000; }}
  .game img, .wide {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  .grid4 {{ display:grid; grid-template-columns:repeat(4, 1fr); gap:12px; }}
  figure {{ margin:0; }}
  figure img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  ul {{ margin:4px 0 6px 18px; padding:0; }}
  li {{ margin:3px 0; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  @media (max-width:1100px) {{ .game {{ grid-template-columns:1fr; }} .grid4 {{ grid-template-columns:repeat(2, 1fr); }} }}
</style>
</head>
<body>
<header>
  <h1>Gameplay de 1 minuto — <em>fundo com distorção animada</em> + halftone de sombra</h1>
  <div class="sub">Egistone &middot; 2026-12-20 &middot; pedido do criador: v&iacute;deo de 1 minuto de gameplay seguindo a est&eacute;tica do lab, sem os pilares de pedra e sem areia, com o efeito do jogo, blocos intactos; e um halftone de sombra embaixo, na regi&atilde;o toda onde surgem os blocos, estendido para baixo at&eacute; a borda da tela.</div>
</header>
<div class="wrap">

<div class="note"><b>O que est&aacute; no v&iacute;deo:</b> jogo real (Godot 4.7, Movie Maker 720&times;1280, 30 fps, {duration}), partida iniciada na fase VI (estado real de partida, para mostrar o ritmo de jogo e as ondas de areia/m&uacute;mia/selo/pedra). O fundo &eacute; uma das 3 fotos enviadas (Abu Simbel, palmeiras, ru&iacute;nas), trocada a cada 15 s, com a shader do lab (Redemoinho / Coffee Break) <b>animada por tempo e cobrindo a tela inteira</b> (amostragem espelhada nas bordas, sem &aacute;reas pretas). <b>Sem os pilares de pedra 3D, sem areia e sem o po&ccedil;o</b>: s&oacute; o campo de blocos, o fundo e o HUD do jogo (cart&otilde;es do topo, as 4 cartas de magia &agrave; esquerda e o scroller SUBIR &agrave; direita). <b>Os blocos 3D n&atilde;o mudam.</b> Atr&aacute;s de toda a regi&atilde;o dos blocos (6&times;12) e estendido para baixo at&eacute; a borda inferior da tela, h&aacute; um <b>halftone de sombra</b> (grade de pontos a 45&deg;, tinta escura, bordas suaves em cima/lados e sem fade embaixo).</div>

<h2>V&iacute;deo real (Movie Maker 720&times;1280, 30 fps, {duration})</h2>
<div class="game">
  <div>
    <video src="video/gameplay_fundo.mp4" controls playsinline loop muted autoplay preload="metadata" poster="img/still_foto2_swirl.jpg"></video>
    <div class="cap">Gameplay real com o fundo distorcido animado, sem pilares de pedra/areia, HUD de magias + SUBIR, blocos intactos e o halftone de sombra atr&aacute;s/embaixo dos blocos. As magias carregadas s&atilde;o conjuradas com o gesto e o FX reais do jogo; as ondas negativas aparecem com os cards de 10 s.</div>
  </div>
  <div>
    <img src="img/contato_video.jpg" alt="Contact sheet do video">
    <div class="cap">O v&iacute;deo completo em 24 instantes (auditado do in&iacute;cio ao fim): troca de arte a cada 15 s, partidas, magias, ondas e o halftone de sombra presente o tempo todo.</div>
  </div>
</div>

<h2>Stills 720&times;1280 (o mesmo visual do v&iacute;deo)</h2>
<div class="grid4">
{cards}
</div>

<h2>Corre&ccedil;&otilde;es aplicadas (pedidos do criador)</h2>
<ul>
  <li><b>Sem areia / sem pilares de pedra:</b> o cen&aacute;rio 3D do po&ccedil;o (pilares de pedra, duna de areia, po&ccedil;o, spindrifts, mapa) fica oculto; o HUD do jogo permanece (cart&otilde;es do topo, 4 cartas de magia e o scroller SUBIR).</li>
  <li><b>Tela inteira:</b> a shader agora usa amostragem espelhada nas bordas (sem &aacute;reas pretas) e a arte cobre a tela toda; o fundo &eacute; s&oacute; as 3 fotos enviadas (sem o c&eacute;u liso nem a pintura com areia).</li>
  <li><b>Blocos intactos:</b> os blocos 3D, o tabuleiro e as regras do jogo n&atilde;o foram alterados.</li>
  <li><b>Halftone de sombra:</b> <code>scripts/fx/halftone_shadow.gdshader</code> numa CanvasLayer -5 (acima do fundo -10, abaixo do mundo 3D): pontos a 45&deg; sobre toda a &aacute;rea dos blocos (120,210 480&times;960 + padding) e <b>estendido para baixo at&eacute; a borda inferior da tela</b>, com bordas suaves em cima/lados.</li>
</ul>

<h2>Arquivos</h2>
<ul>
  <li><code>scripts/fx/halftone_shadow.gdshader</code> — halftone de sombra atr&aacute;s/embaixo dos blocos.</li>
  <li><code>scripts/game_3d.gd</code> — <code>BG_FX_SHADER</code>/<code>BG_FX_PRESETS</code>/<code>BG_FX_ARTS</code>, <code>enable_bg_fx</code>, <code>set_bg_fx</code>, <code>set_scenery_visible</code>, <code>set_pillars_visible</code>, halftone de sombra.</li>
  <li><code>prototypes/bg_lab/bg_lab.gdshader</code> (+ <code>lab/index.html</code> WebGL) — shader do lab com amostragem espelhada (tela inteira).</li>
  <li><code>tests/probe_bg_fx_video.gd</code> — stills e grava&ccedil;&atilde;o do v&iacute;deo (Movie Maker).</li>
  <li><code>tools/art/make_bg_fx_review.py</code> — monta esta p&aacute;gina.</li>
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
