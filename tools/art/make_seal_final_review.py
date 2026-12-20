"""Builds the final review page of the negative SEAL block (Egistone, 2026-12-20) with the creator's picks:
colour C "Pedra cinza", HUD glyph A "Lacre de argila", spell-icon seal effect C "Ícone petrificado"; and the final
rules picked on 2026-12-20: swappable (never matches), destructive spells/powers destroy it, 6 taps, spells sealed.

Inputs (real in-game captures):
  captures/seal_final/*.png                         scenario seal_block_final stills
  C:/Users/zerke/AppData/Local/Temp/opencode/seal_final_video/f*.png + f.wav   Movie Maker 720x1280 30 fps
Outputs:
  docs/art-previews/bloco-selo-final-2026-12-20/{index.html, img/*, video/seal_block_final.mp4}
Run: python tools/art/make_seal_final_review.py
"""
import glob
import os
import shutil
import subprocess

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "bloco-selo-final-2026-12-20")
IMG = os.path.join(PAGE, "img")
VID = os.path.join(PAGE, "video")
STILLS = os.path.join(ROOT, "captures", "seal_final")
FRAMES = r"C:\Users\zerke\AppData\Local\Temp\opencode\seal_final_video"
FFMPEG = shutil.which("ffmpeg") or r"C:\Users\zerke\go\bin\ffmpeg.exe"


def font(sz):
    try:
        return ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", sz)
    except Exception:
        return ImageFont.load_default()


def crop_logical(im, box, scale=1.0):
    sx = im.size[0] / 720.0
    sy = im.size[1] / 1280.0
    x0, y0, x1, y1 = box
    c = im.crop((int(x0 * sx), int(y0 * sy), int(x1 * sx), int(y1 * sy)))
    return c.resize((int(c.size[0] * scale), int(c.size[1] * scale)), Image.LANCZOS)


def main():
    os.makedirs(IMG, exist_ok=True)
    os.makedirs(VID, exist_ok=True)
    mp4 = os.path.join(VID, "seal_block_final.mp4")
    if not os.path.exists(mp4):
        cmd = [FFMPEG, "-y", "-framerate", "30", "-start_number", "0", "-i", os.path.join(FRAMES, "f%08d.png"),
               "-i", os.path.join(FRAMES, "f.wav"), "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20",
               "-c:a", "aac", "-b:a", "128k", "-shortest", "-movflags", "+faststart", mp4]
        r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
        print("mp4", r.returncode, os.path.getsize(mp4) if os.path.exists(mp4) else 0)
    # stills from the final scenario
    for nm in ["f0_forecast", "f0b_banner", "f1_intact", "f2_spell_denied", "f2b_swapped", "f3_tap1", "f3_tap3",
               "f3_tap5", "f4_break", "f5_after_break", "f4b_power_destroy", "f5b_after_power"]:
        p = os.path.join(STILLS, nm + ".png")
        if os.path.exists(p):
            Image.open(p).convert("RGB").save(os.path.join(IMG, nm + ".jpg"), quality=86)
    # tap zoom sheet
    taps = [("f1_intact", "0 toques (intacto)"), ("f3_tap1", "toque 1"), ("f3_tap3", "toque 3"),
            ("f3_tap5", "toque 5"), ("f4_break", "6º toque: quebra"), ("f5_after_break", "depois")]
    W = 300
    sheet = Image.new("RGB", (W * len(taps), W + 26), (14, 11, 9))
    dr = ImageDraw.Draw(sheet)
    f = font(15)
    for i, (nm, lab) in enumerate(taps):
        p = os.path.join(STILLS, nm + ".png")
        if not os.path.exists(p):
            continue
        im = Image.open(p).convert("RGB")
        sheet.paste(crop_logical(im, (112, 362, 318, 568), W / 206.0), (i * W, 0))
        dr.text((i * W + 6, W + 3), lab, font=f, fill=(240, 228, 208))
    sheet.save(os.path.join(IMG, "contato_toques.jpg"), quality=90)
    # spell cards zoom (petrified)
    p = os.path.join(STILLS, "f0b_banner.png")
    if os.path.exists(p):
        im = Image.open(p).convert("RGB")
        crop_logical(im, (0, 320, 132, 980), 1.3).save(os.path.join(IMG, "magias_petrificadas.jpg"), quality=92)
        crop_logical(im, (0, 96, 720, 384), 1.0).save(os.path.join(IMG, "banner_cards.jpg"), quality=92)
    # movie contact sheet
    frames = sorted(glob.glob(os.path.join(FRAMES, "f*.png")))
    if frames:
        n = len(frames)
        idx = [0, 20, 45, 75, 95, 120, 150, 180, 205, 225, 250, 285]
        idx = [min(i, n - 1) for i in idx]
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

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Bloco de Selo: entrega final (escolhas de 2026-12-20)</title>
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
  .game img, .row img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  .row {{ display:grid; grid-template-columns:1fr 1fr 1fr; gap:14px; margin-top:10px; }}
  .row2 {{ display:grid; grid-template-columns:1fr 1fr; gap:14px; margin-top:10px; }}
  ul {{ margin:4px 0 6px 18px; padding:0; }}
  li {{ margin:3px 0; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  table {{ border-collapse:collapse; width:100%; font-size:13.5px; margin:8px 0 12px; }}
  th, td {{ text-align:left; border-bottom:1px solid var(--line); padding:5px 7px; vertical-align:top; }}
  th {{ color:var(--gold); font-weight:normal; }}
  @media (max-width:1000px) {{ .game {{ grid-template-columns:1fr; }} .row {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>Bloco de Selo &mdash; <em>entrega final</em> (escolhas de 2026-12-20 aplicadas)</h1>
  <div class="sub">Egistone &middot; 2026-12-20 &middot; escolhas do criador: <b>cor C &ldquo;Pedra cinza&rdquo;</b> (card + banner + part&iacute;culas), <b>&iacute;cone A &ldquo;Lacre de argila&rdquo;</b>, <b>selo nas magias C &ldquo;&Iacute;cone petrificado&rdquo;</b>; regras: <b>arrast&aacute;vel</b> (troca, n&atilde;o combina), <b>magia/poder destrutivo destr&oacute;i</b>, 6 toques, sela qualquer magia. Onda pr&oacute;pria, banner &ldquo;SEALS FALLING! / SELOS CAINDO!&rdquo;.</div>
</header>
<div class="wrap">

<h2>O bloco em a&ccedil;&atilde;o (v&iacute;deo real in-game, Movie Maker 720&times;1280, 30 fps, 13,0 s)</h2>
<div class="game">
  <div>
    <video src="video/seal_block_final.mp4" controls playsinline loop muted autoplay preload="metadata" poster="img/f0b_banner.jpg"></video>
    <div class="cap">Roteiro: onda de selo (card cinza + banner SELOS CAINDO!) &rarr; magia selada (tentar conjurar &eacute; recusado) &rarr; bloco de selo trocado por arrasto (troca, mas n&atilde;o combina) &rarr; 5 toques rachando (as 3 pe&ccedil;as de pedra se afastam e a argila racha) &rarr; 6&ordm; toque quebra &rarr; magia destrutiva destr&oacute;i o outro bloco de selo.</div>
  </div>
  <div>
    <img src="img/video_contato.jpg" alt="Contact sheet do video final">
    <div class="cap">Frames do v&iacute;deo em v&aacute;rios instantes (auditado do in&iacute;cio ao fim).</div>
    <div class="row2">
      <div><img src="img/f0b_banner.jpg" alt="Banner SELOS CAINDO e cards"><div class="cap">Banner cinza &ldquo;SELOS CAINDO!&rdquo; + 4 cards: areia (amarelo), Apep (cinza), m&uacute;mia (vermelho), selo (cinza, glifo lacre de argila).</div></div>
      <div><img src="img/f2b_swapped.jpg" alt="Bloco trocado"><div class="cap">Bloco de selo trocado por arrasto (linha de cima): troca, mas n&atilde;o combina.</div></div>
    </div>
  </div>
</div>

<h2>Os 6 toques: o bloco racha (zoom do pr&oacute;prio bloco)</h2>
<img src="img/contato_toques.jpg" alt="Progressao dos 6 toques" style="width:100%;border:1px solid var(--line);border-radius:6px">
<div class="cap">0 toques: bloco cinza + bulla de argila intacta. Toques 1&ndash;5: as 3 pe&ccedil;as de pedra deslizam e inclinam (fendas a partir do 3&ordm;, largas no 5&ordm;) e rachaduras serrilhadas se espalham pela argila; lascas caem. 6&ordm; toque: parte em estilha&ccedil;os cinza + nuvem de lascas de argila/pedra.</div>

<h2>Magias seladas (escolha C &ldquo;&Iacute;cone petrificado&rdquo;)</h2>
<div class="row2">
  <div><img src="img/magias_petrificadas.jpg" alt="Cartas de magia petrificadas" style="max-width:340px"><div class="cap">As 4 cartas do pilar esquerdo (Ra e An&uacute;bis): placa de argila amassada cobrindo a face inteira da carta, carimbo do selo (an&eacute;is + barra + boss) pressionado e rachaduras. Enquanto h&aacute; bloco de selo, clicar em qualquer carta &eacute; recusado (sem mira).</div></div>
  <div><img src="img/f2_spell_denied.jpg" alt="Magia recusada"><div class="cap">Tentativa de conjurar com o bloco de selo no tabuleiro: recusada (a mira n&atilde;o abre; o card de magia treme). Captura real do cen&aacute;rio.</div></div>
</div>

<h2>Magia destrutiva destr&oacute;i o bloco de selo</h2>
<div class="row">
  <div><img src="img/f4b_power_destroy.jpg" alt="Destruicao por magia"><div class="cap">C&eacute;lula do bloco de selo sob efeito destrutivo (brilho de limpeza + pontos).</div></div>
  <div><img src="img/f5b_after_power.jpg" alt="Depois da magia"><div class="cap">Depois: o bloco de selo sumiu; a magia destrutiva o removeu (e as magias s&atilde;o liberadas quando n&atilde;o resta nenhum).</div></div>
  <div><img src="img/f4_break.jpg" alt="Quebra no 6o toque"><div class="cap">6&ordm; toque: estilha&ccedil;os de pedra + lascas de argila.</div></div>
</div>

<h2>Regras finais implementadas</h2>
<table>
  <tr><th>Regra</th><th>Como ficou</th></tr>
  <tr><td>Cor / &iacute;cone / selo</td><td>Cor C Pedra cinza: card <code>#8a8a86</code>, banner <code>Color(0.56, 0.55, 0.53)</code>, lascas cinza (<code>SEAL_CARD_COLS[2]</code> etc.). &Iacute;cone A: glifo 17 (lacre de argila: an&eacute;is + barra de Shen + boss). Selo nas magias C: <code>_draw_spell_seal</code> = placa de argila rachada com carimbo.</td></tr>
  <tr><td>Arrast&aacute;vel</td><td>O bloco de selo <b>troca por arrasto</b> como bloco normal (horizontal e vertical com <code>allow_vertical_swap</code>), mas nunca combina e quebra linhas de 3. Toque sem arrastar (m&aacute;x. 14 px de tremor) = 1 dos 6 toques; arrastar para o vizinho = troca sem contar toque.</td></tr>
  <tr><td>6 toques</td><td><code>Board.SEAL_HITS = 6</code>: cada toque racha (hits 1&ndash;5); o 6&ordm; remove o bloco, emite <code>seal_hit(6, true)</code> e <code>seal_broken([cell], "tap")</code>; os blocos de cima caem.</td></tr>
  <tr><td>Magias seladas</td><td><code>seal_blocking()</code> (existe bloco de selo no tabuleiro): <code>_begin_spell_aim</code> recusa qualquer magia (4 cartas do pilar esquerdo, Ra e An&uacute;bis); as cartas mostram a placa petrificada; se um selo cair durante a mira, a mira &eacute; cancelada.</td></tr>
  <tr><td>Magias/poderes destrutivos</td><td><code>destroy_cells</code> inclui o bloco de selo (Corte de Luz, Raio Solar, Luz Divina, chamas, poderes de topo/storm, itens como raio solar/coluna/&aacute;rea). Ao sair, emite <code>seal_broken(cells, "power")</code>; n&atilde;o entra no tally de s&iacute;mbolos (sem figura/cor).</td></tr>
  <tr><td>Universal sem figura/cor</td><td>Nunca entra em match; n&atilde;o &eacute; alvo de M&uacute;mia Viajante; m&uacute;mia vermelha n&atilde;o troca com ele; listado em <code>negative_cells</code> (Lv.3 converte); <code>idle_counts</code>/<code>_cells_of_type</code> o ignoram.</td></tr>
  <tr><td>Onda pr&oacute;pria</td><td><code>Data.SEAL_*</code>: ativa na fase &ge; 3 ou ap&oacute;s 30 s; 1&ordm; timer 38 s, intervalo 46 s &rarr; 40 s (fase 3) &rarr; m&iacute;n. 26 s; quantidade 1 &rarr; 2 (fase 5) &rarr; 3 (fase 9). Card anuncia a quantidade exata; banner cinza &ldquo;SELOS CAINDO!&rdquo;.</td></tr>
  <tr><td>Part&iacute;culas</td><td><code>seal_mm</code> MultiMesh (&le;140 cubos s&oacute;lidos): lascas cinza/claras caem continuamente (mais a cada toque), em leque nos toques e em nuvem na quebra/magia.</td></tr>
  <tr><td>SFX</td><td><b>Escolhido em 2026-12-20: op&ccedil;&atilde;o A &middot; &ldquo;Barro Seco&rdquo;</b> (tap / break / wave), integrado ao jogo: <code>assets/audio/duat/seal_{tap,break,wave}.wav</code>; toques 1&ndash;5 <code>seal_tap</code> (1,0 + 0,03 por toque, &minus;3 dB), 6&ordm; toque <code>seal_break</code> (&minus;1 dB), onda de selo <code>seal_wave</code> (&minus;3 dB), no canal <code>shatter</code>. P&aacute;gina da audi&ecirc;ncia: <a href="../bloco-selo-som-3-opcoes-2026-12-20/index.html" style="color:#ffc24a">bloco-selo-som-3-opcoes-2026-12-20</a>. Teste: <code>tests/test_seal_audio.gd</code> (45 ok).</td></tr>
</table>

<h2>Arquivos e testes</h2>
<ul>
  <li><code>assets/art/stones/seal.glb</code> (exportado por <code>tools/art/seal_block_blender.py</code>: 3 pe&ccedil;as de pedra + bulla + cordas + carimbo; ids nas cores dos v&eacute;rtices) e ramo do selo em <code>prototypes/egistone/stone_common.gdshaderinc</code>.</li>
  <li><code>scripts/board.gd</code>: <code>tap_seal</code>, <code>drop_seal</code>, <code>seal_count</code>, <code>release()</code>/<code>press()</code>/<code>drag()</code> (toque vs arrasto), <code>_swappable</code>, <code>destroy_cells</code>/<code>_update_clears</code> (<code>seal_broken</code> &ldquo;power&rdquo;).</li>
  <li><code>scripts/game_3d.gd</code>: padr&otilde;es <code>seal_opt_color := 2</code>, <code>seal_opt_glyph := 0</code>, <code>seal_opt_spellfx := 2</code>; cen&aacute;rio de probe <code>seal_block_final</code>; overrides <code>--seal-color/--seal-glyph/--seal-spellfx</code>.</li>
  <li><code>scripts/data.gd</code> (<code>SEAL_*</code>), <code>locale/strings.csv</code> (<code>BANNER_SEAL_ATTACK</code>), <code>assets/ui/hud_b/seal_*.png</code>.</li>
  <li><code>tests/test_seal_block.gd</code> (94 ok) + regress&atilde;o: board 103, areia 76, m&uacute;mia 111, spells 73, An&uacute;bis 109/56, journey_3d 810, sound_mix 44, meta 65, coin 35, resume 11, relics 22, hud_digits 4, intro 22, sequence 63, wave0 9, wave1 12 &mdash; 0 falhas.</li>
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
