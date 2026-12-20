"""Builds the review page of the new negative-block announcement cards (Egistone, 2026-12-20).

Creator (2026-12-20): "eu n quero esse spam de cards de blocos negativos todos amontoados assim, é pra aparecer 10
segundos antes de realmente chegarem como anuncio apenass os que realmente vão cair do céu, não mostrar todos ao mesmo
tempo, até pq vai ter mt mais blocos negativos posteriormente ... inclusive coloca um contador que diz o tempo que vai
levar até caírem"

Inputs (real in-game captures):
  captures/threat_10s/*.png                                       scenario threat_10s stills
  C:/Users/zerke/AppData/Local/Temp/opencode/threat_10s_video/f*.png + f.wav   Movie Maker 720x1280 30 fps
Outputs:
  docs/art-previews/hud-anuncios-10s-2026-12-20/{index.html, img/*, video/anuncios_10s.mp4}
Run: python tools/art/make_threat_review.py
"""
import glob
import os
import shutil
import subprocess

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "hud-anuncios-10s-2026-12-20")
IMG = os.path.join(PAGE, "img")
VID = os.path.join(PAGE, "video")
STILLS = os.path.join(ROOT, "captures", "threat_10s")
FRAMES = r"C:\Users\zerke\AppData\Local\Temp\opencode\threat_10s_video"
FFMPEG = shutil.which("ffmpeg") or r"C:\Users\zerke\go\bin\ffmpeg.exe"

STAGES = [
    ("t0_no_cards", "0 · nenhuma onda nos pr\u00f3ximos 10 s: HUD limpo, sem cards"),
    ("t1_sand_10s", "1 · areia em 10 s: aparece o card s\u00f3 da areia, com a contagem 2 e o contador 10s"),
    ("t2_sand_7s", "2 · 7s para cair"),
    ("t3_sand_3s", "3 · \u00faltimos segundos (contador dourado, card treme)"),
    ("t4_drop_banner", "4 · caiu: banner AREIA CAINDO! + os 2 blocos anunciados"),
    ("t5_after_no_cards", "5 · depois da onda o card some de novo (HUD limpo)"),
    ("t6_two_cards", "6 · m\u00famia (2, 9s) e selo (1, 8s) chegando: s\u00f3 os dois cards do que vai cair, lado a lado"),
    ("t7_two_cards_later", "7 · os dois contadores descendo juntos (6s / 5s)"),
    ("t8_after_both", "8 · as duas ondas ca\u00edram: nenhum card fica parado"),
]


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
    mp4 = os.path.join(VID, "anuncios_10s.mp4")
    if not os.path.exists(mp4):
        cmd = [FFMPEG, "-y", "-framerate", "30", "-start_number", "0", "-i", os.path.join(FRAMES, "f%08d.png"),
               "-i", os.path.join(FRAMES, "f.wav"), "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20",
               "-c:a", "aac", "-b:a", "128k", "-shortest", "-movflags", "+faststart", mp4]
        r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
        print("mp4", r.returncode, os.path.getsize(mp4) if os.path.exists(mp4) else 0)
    # full stills
    for nm, _ in STAGES:
        p = os.path.join(STILLS, nm + ".png")
        if os.path.exists(p):
            Image.open(p).convert("RGB").save(os.path.join(IMG, nm + ".jpg"), quality=86)
    # 3x3 crop sheet of the top-right HUD area (cards + countdown)
    W, H = 560, 208
    sheet = Image.new("RGB", (W * 3, (H + 26) * 3), (14, 11, 9))
    dr = ImageDraw.Draw(sheet)
    f15 = font(15)
    for i, (nm, lab) in enumerate(STAGES):
        p = os.path.join(STILLS, nm + ".png")
        if not os.path.exists(p):
            continue
        im = Image.open(p).convert("RGB")
        c = crop_logical(im, (440, 92, 720, 196)).resize((W, H), Image.LANCZOS)
        x = (i % 3) * W
        y = (i // 3) * (H + 26)
        sheet.paste(c, (x, y))
        dr.text((x + 6, y + H + 4), lab, font=f15, fill=(240, 228, 208))
    sheet.save(os.path.join(IMG, "cards_stages.jpg"), quality=90)
    # video contact sheet: top-right HUD crop across the whole movie (shows the countdown ticking)
    frames = sorted(glob.glob(os.path.join(FRAMES, "f*.png")))
    if frames:
        n = len(frames)
        picks = [int(n * k / 17.0) for k in range(18)]
        picks = [min(i, n - 1) for i in picks]
        cw, ch = 280, 104
        ms = Image.new("RGB", (cw * 6, (ch + 20) * 3), (12, 10, 8))
        dr = ImageDraw.Draw(ms)
        f12 = font(12)
        for k, i in enumerate(picks):
            im = Image.open(frames[i]).convert("RGB")
            c = crop_logical(im, (440, 92, 720, 196)).resize((cw, ch), Image.LANCZOS)
            x = (k % 6) * cw
            y = (k // 6) * (ch + 20)
            ms.paste(c, (x, y))
            dr.text((x + 4, y + ch + 2), "%.1fs" % (i / 30.0), font=f12, fill=(255, 240, 160))
        ms.save(os.path.join(IMG, "video_cards.jpg"), quality=88)
    # full-frame contact sheet of the video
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

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Anuncio de blocos negativos: card so 10 s antes, com contador</title>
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
  table {{ border-collapse:collapse; width:100%; font-size:13.5px; margin:8px 0 12px; }}
  th, td {{ text-align:left; border-bottom:1px solid var(--line); padding:5px 7px; vertical-align:top; }}
  th {{ color:var(--gold); font-weight:normal; }}
  @media (max-width:1000px) {{ .game {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>An&uacute;ncio de blocos negativos &mdash; <em>card s&oacute; 10 s antes, com contador</em></h1>
  <div class="sub">Egistone &middot; 2026-12-20 &middot; ajuste pedido pelo criador: &ldquo;eu n quero esse spam de cards de blocos negativos todos amontoados assim, &eacute; pra aparecer 10 segundos antes de realmente chegarem como anuncio apenass os que realmente v&atilde;o cair do c&eacute;u, n&atilde;o mostrar todos ao mesmo tempo, at&eacute; pq vai ter mt mais blocos negativos posteriormente&rdquo; + &ldquo;inclusive coloca um contador que diz o tempo que vai levar at&eacute; ca&iacute;rem&rdquo;.</div>
</header>
<div class="wrap">

<h2>O que mudou</h2>
<ul>
  <li><b>Nada de cards parados no HUD.</b> Os 4 cards (areia, Apep, m&uacute;mia, selo) n&atilde;o ficam mais empilhados no topo. Cada um s&oacute; aparece nos <b>&uacute;ltimos 10 segundos</b> antes da sua onda realmente cair (<code>THREAT_LEAD_TIME = 10.0</code>). Fora dessa janela, o espa&ccedil;o fica limpo.</li>
  <li><b>S&oacute; o que vai cair do c&eacute;u.</b> O card que aparece &eacute; o da onda que est&aacute; chegando, com o <b>glifo do bloco</b>, a <b>quantidade</b> que vai cair e um <b>contador em segundos</b> (&ldquo;10s&rdquo; &rarr; &ldquo;9s&rdquo; &rarr; &hellip; &rarr; &ldquo;1s&rdquo;) at&eacute; a queda. O contador fica dourado e o card treme nos &uacute;ltimos 3 s.</li>
  <li><b>Sem amontoar.</b> Se duas (ou mais) ondas caem na mesma janela de 10 s, s&oacute; os cards dessas ondas aparecem, lado a lado a partir da direita, sem sobrepor. Quando a onda cai, o card d&aacute; o anel de disparo (0,45 s) e some at&eacute; os pr&oacute;ximos 10 s.</li>
  <li><b>Escala para os pr&oacute;ximos blocos negativos:</b> cada nova onda s&oacute; precisa de um card que apare&ccedil;a na sua janela de 10 s (<code>_threat_wave_live</code> + <code>_threat_recoil_step</code> j&aacute; listam as 4 ondas atuais: areia, Apep, m&uacute;mia, selo).</li>
  <li><b>Entrada (Vento do Nilo):</b> os cards de amea&ccedil;a sa&iacute;ram da coreografia da entrada (n&atilde;o voam mais todos juntos no in&iacute;cio) &mdash; eles pertencem s&oacute; ao an&uacute;ncio de 10 s.</li>
</ul>

<h2>V&iacute;deo real in-game (Movie Maker 720&times;1280, 30 fps)</h2>
<div class="game">
  <div>
    <video src="video/anuncios_10s.mp4" controls playsinline loop muted autoplay preload="metadata" poster="img/t1_sand_10s.jpg"></video>
    <div class="cap">Roteiro: HUD limpo &rarr; onda de areia anunciada 10 s antes (card &ldquo;2 &middot; 10s&rdquo;), contador descendo (7s, 4s, 1s) &rarr; banner AREIA CAINDO! + os 2 blocos caindo &rarr; card some &rarr; m&uacute;mia (2) e selo (1) chegando na mesma janela: s&oacute; os dois cards lado a lado, cada um com seu contador &rarr; as duas ondas caem, HUD limpo.</div>
  </div>
  <div>
    <img src="img/video_cards.jpg" alt="Sequencia do topo direito no video">
    <div class="cap">Recorte do topo direito (mesma &aacute;rea do print do criador) quadros do v&iacute;deo inteiro: nenhum card parado; cada um aparece s&oacute; na sua janela de 10 s com o contador; dois cards s&oacute; quando as duas ondas v&atilde;o cair.</div>
    <img src="img/video_contato.jpg" alt="Contact sheet do video" style="margin-top:10px">
    <div class="cap">V&iacute;deo completo em v&aacute;rios instantes (auditado do in&iacute;cio ao fim).</div>
  </div>
</div>

<h2>Os 9 est&aacute;gios (stills reais do jogo)</h2>
<img class="wide" src="img/cards_stages.jpg" alt="Estagios do anuncio de 10 s">
<div class="cap">0) nenhuma onda nos pr&oacute;ximos 10 s: nenhum card. 1&ndash;3) areia anunciada 10 s antes: card s&oacute; da areia com a contagem 2 e o contador 10s &rarr; 7s &rarr; 4s. 4) a onda cai (banner AREIA CAINDO!, 2 blocos). 5) depois o card some. 6&ndash;7) m&uacute;mia (2, 9s) e selo (1, 8s) na mesma janela: s&oacute; os dois cards do que vai cair, lado a lado, contadores 6s/5s. 8) as duas ondas ca&iacute;ram: HUD limpo.</div>

<h2>Stills completos (720&times;1280)</h2>
<div style="display:grid;grid-template-columns:repeat(3,1fr);gap:12px;margin-top:10px">
{''.join('<figure style="margin:0"><img src="img/%s.jpg" alt="%s" style="width:100%%;border:1px solid var(--line);border-radius:4px"><figcaption class="cap">%s</figcaption></figure>' % (nm, nm, lab) for nm, lab in [("t0_no_cards", "Sem cards (HUD limpo)"), ("t1_sand_10s", "Areia em 10 s: contador 10s"), ("t2_sand_7s", "Areia em 7 s"), ("t3_sand_3s", "Areia nos últimos segundos"), ("t4_drop_banner", "Caiu: banner + 2 blocos"), ("t6_two_cards", "Múmia 9s + selo 8s lado a lado"), ("t7_two_cards_later", "Contadores 6s / 5s"), ("t8_after_both", "Depois das duas ondas"), ("t5_after_no_cards", "Depois da areia: HUD limpo")])}
</div>

<h2>Arquivos e testes</h2>
<ul>
  <li><code>scripts/game_3d.gd</code>: <code>THREAT_LEAD_TIME := 10.0</code>, <code>_threat_wave_live()</code>, <code>_threat_recoil_step()</code> (visibilidade na janela de 10 s, contador <code>_threat_secs</code>, layout lado a lado a partir da direita, pop-in, linger do anel de disparo), <code>_threat_tag()</code> desenha o contador &ldquo;Ns&rdquo; (creme com contorno s&eacute;pia; dourado nos &uacute;ltimos 3 s).</li>
  <li><code>scripts/ui/intro_base.gd</code> / <code>scripts/ui/intro_wind.gd</code>: cards de amea&ccedil;a removidos da entrada (n&atilde;o s&atilde;o mais &ldquo;parqueados&rdquo; nem voados no in&iacute;cio).</li>
  <li><code>tests/test_threat_announce.gd</code> (25 ok): checa THREAT_LEAD_TIME = 10 s, visibilidade s&oacute; na janela, contador decrescente, layout lado a lado, card some quando a onda cai e os 2 blocos anunciados realmente caem; <code>test_intro.gd</code> atualizado (22 ok).</li>
  <li>Cen&aacute;rio de probe <code>threat_10s</code> em <code>game_3d.gd</code>; capturas em <code>captures/threat_10s/</code>.</li>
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
