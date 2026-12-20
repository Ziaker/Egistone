"""Builds the review page for the 3 visual prototypes of the negative SEAL block (universal block, no glyph/colour).

Inputs:
  docs/art-previews/bloco-selo-3-opcoes-2026-12-19/img/blender_{A,B,C}.png  (Blender stills, tools/art/seal_block_blender.py)
  C:/Users/zerke/AppData/Local/Temp/opencode/seal_video/{A,B,C}/f0001..f0116.png  (30 fps tap animation frames)
Outputs:
  video/seal_{A,B,C}.mp4, img/contato_{A,B,C}.jpg, img/blender_{A,B,C}.jpg, index.html
Run: python tools/art/make_seal_block_review.py
"""
import os
import shutil
import subprocess

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "bloco-selo-3-opcoes-2026-12-19")
IMG = os.path.join(PAGE, "img")
VID = os.path.join(PAGE, "video")
FR = r"C:\Users\zerke\AppData\Local\Temp\opencode\seal_video"
FFMPEG = shutil.which("ffmpeg") or r"C:\Users\zerke\go\bin\ffmpeg.exe"

OPTIONS = [
    ("A", "Lacre de Cera", "Faixa de fita carmesim enrolada no bloco e um <b>lacre de cera</b> vermelho-escuro estampado no centro, com anel de Shen gravado e gotas de cera; 6 toques racham o lacre até quebrá-lo.",
     "Cera carmesim + fita; o bloco cinza continua aparecendo em volta."),
    ("B", "Grilhão de Bronze", "Duas <b>cintas de bronze escuro</b> com rebites e uma <b>placa de fechadura</b> central em bronze com anel de Shen em relevo; 6 toques soltam rebites, racham a placa e arrebentam as cintas.",
     "Bronze escuro com pátina; leitura de &ldquo;trancado&rdquo;."),
    ("C", "Bulla de Argila", "Uma <b>placa de argila</b> amassada cobrindo a face, amarrada por duas cordas de cânhamo cruzadas atrás, com o selo de anéis + barra de Shen carimbado na argila. <b>O próprio bloco de pedra cinza é feito de 3 peças grandes e irregulares</b> (topo, baixo-esquerda, baixo-direita): a cada toque as peças se afastam e inclinam, abrindo <b>fendas reais que atravessam o bloco de lado a lado</b>; a argila também racha; no 6&ordm; toque as 3 peças e a argila se partem e caem.",
     "Barro/argila terrosa + corda; o bloco universal racha em 3 peças com fendas abertas."),
]


def main():
    os.makedirs(VID, exist_ok=True)
    os.makedirs(IMG, exist_ok=True)
    for opt, name, desc, cap in OPTIONS:
        src = os.path.join(FR, opt)
        mp4 = os.path.join(VID, "seal_%s.mp4" % opt)
        cmd = [FFMPEG, "-y", "-framerate", "30", "-start_number", "1", "-i", os.path.join(src, "f%04d.png"),
               "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-movflags", "+faststart", mp4]
        r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
        print("mp4", opt, r.returncode, os.path.getsize(mp4) if os.path.exists(mp4) else 0)
        # contact sheet: 7 moments across the 5 taps and the break
        idx = [8, 32, 50, 60, 76, 92, 104]
        labels = ["repouso", "toque 1", "toque 2", "toque 3", "toque 5", "6o toque: quebra", "fim"]
        W = 200
        sheet = Image.new("RGB", (W * len(idx), W + 22), (15, 12, 10))
        dr = ImageDraw.Draw(sheet)
        try:
            f = ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", 12)
        except Exception:
            f = ImageFont.load_default()
        for i, fi in enumerate(idx):
            p = os.path.join(src, "f%04d.png" % fi)
            if not os.path.exists(p):
                continue
            im = Image.open(p).convert("RGB").resize((W, W), Image.LANCZOS)
            sheet.paste(im, (i * W, 0))
            dr.text((i * W + 5, W + 2), labels[i], font=f, fill=(240, 230, 210))
        sheet.save(os.path.join(IMG, "contato_%s.jpg" % opt), quality=88)
    cards = []
    for opt, name, desc, cap in OPTIONS:
        cards.append(f"""
  <div class="opt">
    <h3>{opt} &middot; {name}</h3>
    <p class="sub">{desc}</p>
    <video src="video/seal_{opt}.mp4" controls playsinline loop muted autoplay preload="metadata" poster="img/blender_{opt}.jpg"></video>
    <div class="cap">Anima&ccedil;&atilde;o (Blender 5.2.2 LTS, Eevee, 30 fps, 3,9 s): 5 toques racham o selo e o 6&ordm; o quebra; o bloco desaba em seguida.</div>
    <figure><img src="img/blender_{opt}.jpg" alt="Still {opt}: {name}"><figcaption class="cap"><b>Still:</b> 3 est&aacute;gios &mdash; intacto, 3 toques, 5 toques (o 6&ordm; quebra). {cap}</figcaption></figure>
    <img src="img/contato_{opt}.jpg" alt="Contact sheet {opt}">
  </div>""")
    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - Bloco de Selo (universal, sem figura/cor): 3 ideias visuais (A/B/C)</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:27px; color:var(--gold); font-weight:normal; }}
  h1 em {{ color:var(--hot); }}
  h2 {{ margin:30px 0 10px; font-size:21px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }}
  h3 {{ margin:0 0 4px; font-size:19px; color:var(--hot); font-weight:normal; }}
  .wrap {{ padding:0 32px 60px; max-width:1500px; }}
  .sub {{ color:var(--dim); font-size:14px; }}
  .cap {{ color:var(--dim); font-size:12.5px; margin-top:3px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }}
  .note.wait {{ border-left-color:#8d63d6; }}
  .opts {{ display:grid; grid-template-columns:repeat(3,1fr); gap:16px; margin-top:14px; }}
  .opt {{ background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; }}
  .opt video {{ width:100%; display:block; background:#000; border:1px solid #000; border-radius:4px; }}
  .opt figure {{ margin:8px 0 0; }}
  .opt img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; margin-top:6px; }}
  ul {{ margin:4px 0 6px 18px; padding:0; }}
  li {{ margin:3px 0; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  table {{ border-collapse:collapse; width:100%; font-size:13.5px; margin:8px 0 12px; }}
  th, td {{ text-align:left; border-bottom:1px solid var(--line); padding:5px 7px; vertical-align:top; }}
  th {{ color:var(--gold); font-weight:normal; }}
  @media (max-width:1100px) {{ .opts {{ grid-template-columns:1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>Bloco de Selo &mdash; <em>3 ideias visuais (A/B/C)</em> &mdash; bloco universal, sem figura e sem cor</h1>
  <div class="sub">Egistone &middot; 2026-12-19 &middot; refeito conforme o criador: &ldquo;&eacute; um bloco universal que n&atilde;o compartilha figura ou cor&rdquo;. Os 3 prot&oacute;tipos usam o <b>bloco de pedra cinza neutro, sem glifo</b> (mesh real das pedras do jogo, material liso &mdash; nenhuma das 6 cores/s&iacute;mbolos). O selo &eacute; o pr&oacute;prio visual do bloco.</div>
</header>
<div class="wrap">

<p class="note"><b>Escolha do criador: op&ccedil;&atilde;o C &middot; Bulla de Argila</b>, com a corre&ccedil;&atilde;o: &ldquo;mas o bloco deve se rachar&rdquo; &mdash; e depois &ldquo;&Eacute; PRA SER PERCEPT&Iacute;VEL O BLOCO SE RACHANDO&rdquo;. Refazer: o bloco de pedra cinza agora &eacute; montado em <b>3 pe&ccedil;as grandes e irregulares</b> com contornos serrilhados; a cada toque as pe&ccedil;as se afastam e inclinam, abrindo <b>fendas reais e largas que atravessam o bloco</b> (3 toques: fendas abertas; 5 toques: fendas largas + lasca de pedra no ch&atilde;o), e a argila racha junto. No 6&ordm; toque as 3 pe&ccedil;as se partem e caem. Aguardando o julgamento visual antes de implementar no jogo.</p>

<p class="note"><b>Regras do bloco (do criador):</b> &eacute; destru&iacute;do com <b>6 toques</b>; enquanto est&aacute; no tabuleiro, <b>pro&iacute;be o jogador de realizar qualquer magia</b>; tem um <b>efeito visual sobre os &iacute;cones de magias</b> indicando que est&atilde;o seladas; &eacute; um <b>bloco universal</b> que <b>n&atilde;o compartilha figura nem cor</b> com os blocos normais (pedra cinza neutra, sem glifo). O efeito nos &iacute;cones de magia, a cor do card/banner de amea&ccedil;a e o &iacute;cone do HUD ser&atilde;o definidos depois da escolha do visual.</p>

<h2>As 3 ideias (anima&ccedil;&atilde;o + still de 3 est&aacute;gios + contact sheet)</h2>
<div class="opts">
{''.join(cards)}
</div>

<h2>O que &eacute; comum &agrave;s tr&ecirc;s</h2>
<ul>
  <li><b>Bloco base:</b> mesh real de pedra do jogo (<code>assets/art/stones/stone_sun.obj</code>) com material de calc&aacute;rio cinza neutro procedural, <b>sem glifo e sem cor de s&iacute;mbolo</b> &mdash; o bloco universal.</li>
  <li><b>Leitura dos 6 toques:</b> 0 toques = selo intacto; 1&ndash;5 toques = desgaste crescente; 6&ordm; toque = o selo quebra e o bloco desaba. Na op&ccedil;&atilde;o C o bloco de pedra &eacute; feito de <b>3 pe&ccedil;as grandes</b> que se afastam e inclinam a cada toque, abrindo fendas reais atravessando o bloco (3 toques = fendas abertas; 5 toques = fendas largas + lascas). Nos stills: intacto, 3 toques, 5 toques.</li>
  <li><b>Efeito no pr&oacute;prio bloco</b> (regra <code>docs/tile-effects-rule.md</code>): o selo &eacute; geometria/material do bloco, sem adesivos por cima.</li>
  <li><b>Refer&ecirc;ncias:</b> selos eg&iacute;pcios (an&eacute;is de Shen, escaravelhos de cora&ccedil;&atilde;o, bullae de argila com cord&atilde;o), cera de lacre romana/eg&iacute;pcia (lacre vermelho), bronze com p&aacute;tina e argila queimada &mdash; registrar em <code>docs/art-references.md</code> ap&oacute;s a escolha.</li>
</ul>

<h2>Arquivos</h2>
<ul>
  <li><code>tools/art/seal_block_blender.py</code> &mdash; constr&oacute;i as 3 op&ccedil;&otilde;es (stills e anima&ccedil;&otilde;es) no Blender via MCP.</li>
  <li><code>docs/art-previews/bloco-selo-3-opcoes-2026-12-19/</code> &mdash; esta p&aacute;gina, <code>img/blender_{{A,B,C}}.jpg</code>, <code>img/contato_{{A,B,C}}.jpg</code>, <code>video/seal_{{A,B,C}}.mp4</code>.</li>
  <li><code>tools/art/make_seal_block_review.py</code> &mdash; monta os mp4, contact sheets e esta p&aacute;gina.</li>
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
