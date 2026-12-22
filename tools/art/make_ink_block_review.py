"""Builds the review page of the INK block visual options (Egistone, 2026-12-21).

Inputs: Blender stills in docs/art-previews/bloco-tinta-3-opcoes-2026-12-21/img/blender_<A|B|C>_<close|row|wall>.png,
frames in the scratchpad ink_frames/<A|B|C>/f####.png, mp4 in video/tinta_<A|B|C>.mp4 (tools/art/ink_block_blender.py).
Run: python tools/art/make_ink_block_review.py
"""
import os

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "bloco-tinta-3-opcoes-2026-12-21")
IMG = os.path.join(PAGE, "img")
FRAMES = r"C:\Users\zerke\AppData\Local\Temp\claude\s\111908152878\scratchpad\ink_frames"
AUDIT = [1, 30, 46, 50, 52, 54, 56, 58, 60, 62, 64, 66, 72, 100, 132]

OPTS = {
    "A": ("Nanquim Escorrendo", "Tinta nanquim azul-preta, brilhante, cobre o bloco de cima para baixo com a borda irregular, escorridos e uma gota que pesa e volta. A parte n&atilde;o coberta continua pedra cinza."),
    "B": ("Pigmentos em Mancha", "Manchas grossas e molhadas de <b>12 pigmentos</b> (carmim, lazuli, malaquita, ocre, azul-egito, laranja, roxo, branco-cal, rosa, amarelo, terracota, carv&atilde;o), com relevo na borda e pingos no ch&atilde;o. L&ecirc; como &ldquo;pinta qualquer tipo&rdquo;. As manchas se movem de forma aleat&oacute;ria; s&atilde;o ~41&nbsp;% maiores que a primeira vers&atilde;o e mais 40&nbsp;% por pedido do criador (&asymp;2&times; no total); manchas bem grandes cobrem quase toda a face."),
    "C": ("Marmorizado Vivo", "Marmoreio de tinta (ebru) em an&eacute;is de lazuli, carmim, ocre e creme sobre o bloco inteiro; o desenho flui continuamente no v&iacute;deo. Cada bloco tem um padr&atilde;o diferente."),
}


def font(sz):
    try:
        return ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", sz)
    except Exception:
        return ImageFont.load_default()


def main():
    # video audit sheets
    for o in "ABC":
        w, h = 240, 240
        cols = 5
        rows = (len(AUDIT) + cols - 1) // cols
        sheet = Image.new("RGB", (w * cols, h * rows), (12, 10, 8))
        dr = ImageDraw.Draw(sheet)
        for k, f in enumerate(AUDIT):
            im = Image.open(os.path.join(FRAMES, o, "f%04d.png" % f)).convert("RGB").resize((w, h), Image.LANCZOS)
            sheet.paste(im, ((k % cols) * w, (k // cols) * h))
            dr.text(((k % cols) * w + 5, (k // cols) * h + 3), "%.2fs" % (f / 24.0), font=font(13), fill=(255, 240, 160))
        sheet.save(os.path.join(IMG, "video_contato_%s.jpg" % o), quality=88)
    # reading test at tile size (80 px and 160 px) from the close-ups
    strip = Image.new("RGB", (3 * 190 + 10, 260), (13, 11, 9))
    dr = ImageDraw.Draw(strip)
    for i, o in enumerate("ABC"):
        im = Image.open(os.path.join(IMG, "blender_%s_close.png" % o)).convert("RGB").crop((170, 165, 550, 545))
        strip.paste(im.resize((160, 160), Image.LANCZOS), (i * 190 + 10, 8))
        strip.paste(im.resize((80, 80), Image.LANCZOS), (i * 190 + 50, 176))
        dr.text((i * 190 + 10, 8), o, font=font(16), fill=(255, 240, 160))
    strip.save(os.path.join(IMG, "leitura_80px.png"))
    # jpg versions of the stills (smaller pages)
    for o in "ABC":
        for k in ("close", "row", "wall"):
            Image.open(os.path.join(IMG, "blender_%s_%s.png" % (o, k))).convert("RGB").save(
                os.path.join(IMG, "blender_%s_%s.jpg" % (o, k)), quality=90)

    EXTRA = {"B": """
  <h3>B &middot; 12 pigmentos em movimento aleat&oacute;rio (10 s, n&atilde;o &eacute; loop)</h3>
  <div class="game">
    <div>
      <video src="video/tinta_B_cores_loop.mp4" controls playsinline loop muted autoplay preload="metadata" poster="img/blender_B_close.jpg"></video>
      <div class="cap">10 s (240 quadros, 24 fps). Movimento sorteado no pr&oacute;prio shader do Blender: o Voronoi 4D avan&ccedil;a na 4&ordf; dimens&atilde;o, ent&atilde;o cada mancha nasce, encolhe, troca de pigmento e some em momentos diferentes; al&eacute;m disso os pigmentos vagam pela face por somas de senos com frequ&ecirc;ncias e fases sorteadas, e a borda ondula. O bloco balan&ccedil;a ~7&deg;.</div>
    </div>
    <div>
      <img src="img/video_contato_B_loop.jpg" alt="Quadros do clipe">
      <div class="cap">Quadros de 0 a 9,96 s: a mesma face passa por manchas amarelas, rosa, brancas, carv&atilde;o, roxas, verdes, laranja&hellip; Algumas manchas grandes cobrem boa parte da face; quando duas manchas se tocam, a borda entre elas pode ficar reta.</div>
    </div>
  </div>
  <div class="note"><b>Motion Lens (addon do Blender):</b> o addon s&oacute; l&ecirc; armature, ent&atilde;o o balan&ccedil;o foi posto num osso (<code>InkRig</code>) com o bloco preso nele. Resultado: <b>Score 98,9 / 100</b>, 1 alerta BAIXO: &ldquo;pausa: energia quase zero&rdquo;. O alerta n&atilde;o vale: o Motion Lens mede deslocamento de ossos humanoides e o osso s&oacute; gira, ent&atilde;o os gr&aacute;ficos saem planos (<a href="img/motion_lens_graphs.png">gr&aacute;ficos</a>, <a href="img/motion_lens_report.html">relat&oacute;rio HTML</a>). <b>O movimento das cores &eacute; anima&ccedil;&atilde;o de shader, que o Motion Lens n&atilde;o enxerga</b>: para julgar as cores vale o v&iacute;deo acima.</div>
"""}
    cards = ""
    for o, (title, desc) in OPTS.items():
        cards += f"""
<section class="opt">
  <h2>{o} &middot; {title}</h2>
  <p class="sub">{desc}</p>
  <div class="game">
    <div>
      <video src="video/tinta_{o}.mp4" controls playsinline loop muted autoplay preload="metadata" poster="img/blender_{o}_wall.jpg"></video>
      <div class="cap">V&iacute;deo (Blender, 24 fps, 5,5 s): o bloco de tinta carrega, lan&ccedil;a tinta nos 8 vizinhos e cada um vira outro tipo aleat&oacute;rio (um repete o tipo), com a tinta escorrendo para fora da pe&ccedil;a nova. Em C as cores j&aacute; fluem; em B elas derivam pelo bloco.</div>
    </div>
    <div>
      <img src="img/blender_{o}_close.jpg" alt="{o} close">
      <div class="cap">O bloco de tinta (close).</div>
    </div>
  </div>
  <div class="row2">
    <div><img src="img/blender_{o}_row.jpg" alt="{o} tres blocos"><div class="cap">Tr&ecirc;s blocos de tinta: o desenho &eacute; aleat&oacute;rio em cada um.</div></div>
    <div><img src="img/blender_{o}_wall.jpg" alt="{o} parede"><div class="cap">Depois do pulso: os 8 vizinhos viraram outros tipos.</div></div>
  </div>
  <img class="sheet" src="img/video_contato_{o}.jpg" alt="Quadros do v&iacute;deo {o}">
  <div class="cap">Quadros do v&iacute;deo ao longo da anima&ccedil;&atilde;o inteira (0,04 s a 5,5 s), auditados um a um.</div>
  {EXTRA.get(o, "")}
</section>"""

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Bloco de Tinta: 3 op&ccedil;&otilde;es visuais</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:27px; color:var(--gold); font-weight:normal; }}
  h2 {{ margin:0 0 4px; font-size:23px; color:var(--hot); font-weight:normal; }}
  h3 {{ margin:18px 0 6px; font-size:18px; color:var(--gold); font-weight:normal; }}
  .wrap {{ padding:0 32px 60px; max-width:1500px; }}
  .sub {{ color:var(--dim); font-size:14px; margin:2px 0 10px; }}
  .cap {{ color:var(--dim); font-size:12.5px; margin-top:3px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid #8d63d6; padding:10px 14px; margin:14px 0; font-size:14px; }}
  .opt {{ background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:16px; margin:18px 0; }}
  .game {{ display:grid; grid-template-columns:minmax(300px,560px) minmax(240px,420px); gap:16px; align-items:start; }}
  .game video, .game img, .row2 img, .sheet {{ width:100%; display:block; border:1px solid #000; border-radius:5px; background:#000; }}
  .row2 {{ display:grid; grid-template-columns:1fr 1fr; gap:14px; margin-top:12px; max-width:1000px; }}
  .sheet {{ margin-top:12px; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  @media (max-width:900px) {{ .game, .row2 {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>Bloco de Tinta &mdash; 3 op&ccedil;&otilde;es visuais para decidir</h1>
  <div class="sub">Egistone &middot; 2026-12-21 &middot; prot&oacute;tipo no Blender sobre os blocos reais do jogo (<code>assets/art/stones/stone_*.obj</code> + texturas). Gerador: <code>tools/art/ink_block_blender.py</code>.</div>
</header>
<div class="wrap">
<p class="note"><b>Criador escolheu a op&ccedil;&atilde;o B</b> (12 pigmentos, movimento aleat&oacute;rio, pigmentos maiores: +41&nbsp;% e depois +40&nbsp;% por cima, alguns cobrindo grande parte do branco). <b>Aguardando o julgamento da B com os pigmentos maiores.</b> A e C ficam abaixo s&oacute; como registro. Regras j&aacute; decididas (<code>docs/decisions.md</code> &sect;4, item 3): pinta os 8 vizinhos a cada 8 s; troca o tipo de forma aleat&oacute;ria (pode repetir); blocos especiais vizinhos viram normais; n&atilde;o cria especiais; n&atilde;o afeta os negativos (m&uacute;mia, pedra de Apep, areia, selo); universal (combina com qualquer um); some como bloco normal ao entrar num match. Aqui a tinta aparece no pr&oacute;prio bloco (sem adesivo por cima) e no pulso de 8 s. Cor do card, &iacute;cone do HUD, an&uacute;ncio, part&iacute;culas e onda ficam para depois da escolha.</p>

<h2>Leitura no tamanho do tile</h2>
<img src="img/leitura_80px.png" alt="Leitura a 160 px e 80 px" style="max-width:600px;width:100%;border:1px solid var(--line);border-radius:5px">
<div class="cap">Cada op&ccedil;&atilde;o a 160 px (cima) e 80 px (baixo), o tamanho do tile no jogo.</div>
{cards}
</div>
</body>
</html>
"""
    with open(os.path.join(PAGE, "index.html"), "w", encoding="utf-8") as fh:
        fh.write(html)
    print("page built")


if __name__ == "__main__":
    main()
