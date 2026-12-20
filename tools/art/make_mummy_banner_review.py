"""Builds the review page for the red mummy banner's own visual (Egistone, 2026-12-20).

Creator (2026-12-20): "isso devia ter um visual proprio tambem, nao so uma faixa vermelha mas sim multiplas faixas
nao-simetricas" (about the RED MUMMIES! / MUMIAS VERMELHAS! banner).

Inputs (real in-game captures):
  captures/mummy_banner/*.png                              scenario mummy_banner stills
  C:/Users/zerke/AppData/Local/Temp/opencode/mummy_banner_video/f*.png + f.wav   Movie Maker 720x1280 30 fps
Outputs:
  docs/art-previews/banner-mumias-faixas-2026-12-20/{index.html, img/*, video/banner_mumias.mp4}
Run: python tools/art/make_mummy_banner_review.py
"""
import glob
import os
import shutil
import subprocess

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "banner-mumias-faixas-2026-12-20")
IMG = os.path.join(PAGE, "img")
VID = os.path.join(PAGE, "video")
STILLS = os.path.join(ROOT, "captures", "mummy_banner")
FRAMES = r"C:\Users\zerke\AppData\Local\Temp\opencode\mummy_banner_video"
FFMPEG = shutil.which("ffmpeg") or r"C:\Users\zerke\go\bin\ffmpeg.exe"


def font(sz):
    try:
        return ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", sz)
    except Exception:
        return ImageFont.load_default()


def crop_logical(im, box):
    sx = im.size[0] / 720.0
    sy = im.size[1] / 1280.0
    x0, y0, x1, y1 = box
    return im.crop((int(x0 * sx), int(y0 * sy), int(x1 * sx), int(y1 * sy)))


def main():
    os.makedirs(IMG, exist_ok=True)
    os.makedirs(VID, exist_ok=True)
    mp4 = os.path.join(VID, "banner_mumias.mp4")
    if not os.path.exists(mp4):
        cmd = [FFMPEG, "-y", "-framerate", "30", "-start_number", "0", "-i", os.path.join(FRAMES, "f%08d.png"),
               "-i", os.path.join(FRAMES, "f.wav"), "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20",
               "-c:a", "aac", "-b:a", "128k", "-shortest", "-movflags", "+faststart", mp4]
        r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
        print("mp4", r.returncode, os.path.getsize(mp4) if os.path.exists(mp4) else 0)
    for nm in ["m_0_card", "m_1_banner", "m_2_banner2", "m_3_after"]:
        p = os.path.join(STILLS, nm + ".png")
        if os.path.exists(p):
            im = Image.open(p).convert("RGB")
            im.save(os.path.join(IMG, nm + ".jpg"), quality=88)
            if nm in ("m_1_banner", "m_2_banner2"):
                c = crop_logical(im, (0, 160, 720, 330))
                c = c.resize((1240, int(c.size[1] * 1240.0 / c.size[0])), Image.LANCZOS)
                c.save(os.path.join(IMG, "close_" + nm + ".jpg"), quality=92)
    # video contact sheet (full frames)
    frames = sorted(glob.glob(os.path.join(FRAMES, "f*.png")))
    if frames:
        n = len(frames)
        picks = [int(n * k / 11.0) for k in range(12)]
        cw, ch = 150, 267
        ms = Image.new("RGB", (cw * 6, ch * 2), (12, 10, 8))
        dr = ImageDraw.Draw(ms)
        f12 = font(12)
        for k, i in enumerate(picks):
            i = min(i, n - 1)
            im = Image.open(frames[i]).convert("RGB").resize((cw, ch), Image.LANCZOS)
            x = (k % 6) * cw
            y = (k // 6) * ch
            ms.paste(im, (x, y))
            dr.text((x + 4, y + 3), "%.1fs" % (i / 30.0), font=f12, fill=(255, 240, 160))
        ms.save(os.path.join(IMG, "video_contato.jpg"), quality=86)
        # banner-area crop across the movie
        cw2, ch2 = 280, 86
        ms2 = Image.new("RGB", (cw2 * 6, (ch2 + 18) * 2), (12, 10, 8))
        dr2 = ImageDraw.Draw(ms2)
        for k, i in enumerate(picks):
            i = min(i, n - 1)
            im = Image.open(frames[i]).convert("RGB")
            c = crop_logical(im, (0, 160, 720, 330)).resize((cw2, ch2), Image.LANCZOS)
            x = (k % 6) * cw2
            y = (k // 6) * (ch2 + 18)
            ms2.paste(c, (x, y))
            dr2.text((x + 4, y + ch2 + 1), "%.1fs" % (i / 30.0), font=f12, fill=(255, 240, 160))
        ms2.save(os.path.join(IMG, "video_banner.jpg"), quality=88)

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Banner das Mumias Vermelhas: multiplas faixas nao-simetricas</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:27px; color:var(--gold); font-weight:normal; }}
  h1 em {{ color:var(--hot); }}
  h2 {{ margin:32px 0 10px; font-size:21px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }}
  .wrap {{ padding:0 32px 60px; max-width:1500px; }}
  .sub {{ color:var(--dim); font-size:14px; }}
  .cap {{ color:var(--dim); font-size:12.5px; margin-top:3px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }}
  .game {{ display:grid; grid-template-columns:minmax(260px, 400px) 1fr; gap:18px; align-items:start; }}
  .game video {{ width:100%; display:block; border:1px solid #000; border-radius:6px; background:#000; }}
  .game img, .wide {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  ul {{ margin:4px 0 6px 18px; padding:0; }}
  li {{ margin:3px 0; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  .row2 {{ display:grid; grid-template-columns:1fr 1fr; gap:14px; margin-top:10px; }}
  .row2 img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  @media (max-width:1000px) {{ .game {{ grid-template-columns:1fr; }} .row2 {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>Banner das M&uacute;mias Vermelhas &mdash; <em>m&uacute;ltiplas faixas n&atilde;o-sim&eacute;tricas</em></h1>
  <div class="sub">Egistone &middot; 2026-12-20 &middot; pedido do criador: &ldquo;isso devia ter um visual pr&oacute;prio tamb&eacute;m, n&atilde;o s&oacute; uma faixa vermelha mas sim m&uacute;ltiplas faixas n&atilde;o-sim&eacute;tricas&rdquo; (banner &ldquo;M&Uacute;MIAS VERMELHAS! / RED MUMMIES!&rdquo;).</div>
</header>
<div class="wrap">

<p class="note"><b>O que mudou:</b> o aviso das m&uacute;mias vermelhas n&atilde;o usa mais a faixa &uacute;nica carmesim. Ele agora &eacute; um conjunto de <b>8 faixas de bandagem sobrepostas e n&atilde;o-sim&eacute;tricas</b> (vermelho-carmesim, carnelian, vinho, tijolo e ferrugem), desenhadas em <code>_draw_mummy_banner</code> / <code>_mummy_strip</code>: comprimentos, larguras, inclina&ccedil;&otilde;es e alturas diferentes, pontas rasgadas em V com fios soltos, trama de tiras (nervuras inclinadas), dobras de comprimento, mancha mais escura perto de uma das pontas e contorno escuro. H&aacute; uma faixa diagonal cruzando s&oacute; o lado esquerdo (n&oacute; de enrolar) e caudas assim&eacute;tricas de cada lado (esquerda: cauda superior fina + cauda inferior m&eacute;dia + faixa cruzada; direita: cauda superior curta + faixa larga descendo + cauda inferior fina + fragmento no topo). O texto continua creme, agora com contorno vinho escuro e sombra deslocada para ler por cima de todas as emendas. Sem brilho (sheen), como as faixas de areia e selo.</p>

<h2>V&iacute;deo real in-game (Movie Maker 720&times;1280, 30 fps, 7,1 s)</h2>
<div class="game">
  <div>
    <video src="video/banner_mumias.mp4" controls playsinline loop muted autoplay preload="metadata" poster="img/m_2_banner2.jpg"></video>
    <div class="cap">Onda real de m&uacute;mias vermelhas (2 m&uacute;mias anunciadas pelo card com contador 10 s antes): o card aparece, as m&uacute;mias caem e o banner &ldquo;M&Uacute;MIAS VERMELHAS!&rdquo; entra com as faixas n&atilde;o-sim&eacute;tricas, segura e sai.</div>
  </div>
  <div>
    <img src="img/close_m_2_banner2.jpg" alt="Close do banner das mumias">
    <div class="cap">Close do banner &ldquo;M&Uacute;MIAS VERMELHAS!&rdquo;: 8 faixas de bandagem sobrepostas, de larguras/comprimentos/inclina&ccedil;&otilde;es diferentes, pontas rasgadas em V, trama, dobras e fios soltos; a faixa diagonal cruza s&oacute; a esquerda; o texto creme tem contorno vinho e sombra.</div>
    <img src="img/video_banner.jpg" alt="Sequencia do banner no video" style="margin-top:10px">
    <div class="cap">A &aacute;rea do banner quadro a quadro no v&iacute;deo (entrada, texto assentando, sa&iacute;da).</div>
    <img src="img/video_contato.jpg" alt="Contact sheet do video" style="margin-top:10px">
    <div class="cap">V&iacute;deo completo em v&aacute;rios instantes (auditado do in&iacute;cio ao fim).</div>
  </div>
</div>

<h2>Stills reais (720&times;1280) e close</h2>
<img class="wide" src="img/close_m_1_banner.jpg" alt="Close do banner no momento da entrada">
<div class="cap">Close do banner rec&eacute;m-entrado (faixas e texto em movimento de assentamento).</div>
<div class="row2">
  <figure style="margin:0"><img src="img/m_0_card.jpg" alt="Card da onda de mumias"><figcaption class="cap">Antes: s&oacute; o card da onda de m&uacute;mias (contador de 10 s), sem cards parados no HUD.</figcaption></figure>
  <figure style="margin:0"><img src="img/m_3_after.jpg" alt="Depois do banner"><figcaption class="cap">Depois: as 2 m&uacute;mias vermelhas no topo do tabuleiro; o banner saiu.</figcaption></figure>
</div>

<h2>As faixas (ordem de desenho, de tr&aacute;s para a frente)</h2>
<ul>
  <li>1 &mdash; faixa larga vinho-carmesim &agrave; esquerda/centro (78 px, &minus;70 &rarr; 520, leve subida).</li>
  <li>2 &mdash; faixa larga carnelian &agrave; direita/centro (74 px, 350 &rarr; 980, leve descida), sobreposta &agrave; 1.</li>
  <li>3 &mdash; cauda fina vinho no alto &agrave; esquerda (26 px, 90 &rarr; 470, sobe).</li>
  <li>4 &mdash; cauda fina ferrugem no alto &agrave; direita (22 px, 560 &rarr; 870).</li>
  <li>5 &mdash; cauda m&eacute;dia tijolo embaixo &agrave; esquerda (32 px, 20 &rarr; 360, desce).</li>
  <li>6 &mdash; cauda m&eacute;dia vinho escuro embaixo &agrave; direita (30 px, 560 &rarr; 910).</li>
  <li>7 &mdash; faixa diagonal carnelian-claro cruzando s&oacute; o lado esquerdo (24 px, 66,16 &rarr; 164,170).</li>
  <li>8 &mdash; fragmento curto no topo &agrave; direita (16 px, 756,14 &rarr; 884,30).</li>
</ul>

<h2>Arquivos e testes</h2>
<ul>
  <li><code>scripts/game_3d.gd</code>: <code>_draw_mummy_banner()</code>, <code>_mummy_strip()</code>, <code>_mummy_pt()</code>; em <code>_banner()</code>, <code>kind == "mummy"</code> usa o DrawBox das faixas (900&times;200 em &minus;90,&minus;10), sem o slab &uacute;nico e sem sheen, e o label creme com contorno vinho + sombra.</li>
  <li>Cen&aacute;rio de probe <code>mummy_banner</code> em <code>game_3d.gd</code> (onda real de 2 m&uacute;mias); capturas em <code>captures/mummy_banner/</code>.</li>
  <li><code>tests/test_seal_block.gd</code> (109 ok) e <code>test_sand_block.gd</code> (76 ok) seguem passando (condi&ccedil;&otilde;es de sheen atualizadas); <code>test_intro</code>, <code>test_threat_announce</code>, <code>test_board</code>, <code>test_mummy</code> etc. sem falhas.</li>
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
