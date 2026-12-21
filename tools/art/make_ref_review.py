"""Builds the review page for the 3 visual references of the blocks arriving from below, on sand option 1
(Egistone, 2026-12-21).

Creator request: "as 3 são boas mas eu preciso de uma referencia visual in-game dos blocos que estão chegando
embaixo" -> 3 options for the reference, only on Option 1 (3D translucent dune, 45%, foto_3 + Coffee Break).

Inputs (Movie Maker 720x1280 30 fps, 3 chunks of ~11 s: 1 s title card + 10 s gameplay):
  C:/Users/zerke/AppData/Local/Temp/opencode/ref_video/r1..r3/f*.png + f.wav
Outputs:
  docs/art-previews/areia-referencia-opcao1-2026-12-21/{index.html, img/*, video/referencias_op1.mp4}
Run: python tools/art/make_ref_review.py
"""
import html
import os
import shutil
import subprocess

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "areia-referencia-opcao1-2026-12-21")
IMG = os.path.join(PAGE, "img")
VID = os.path.join(PAGE, "video")
BASE = r"C:\Users\zerke\AppData\Local\Temp\opencode\ref_video"
FFMPEG = shutil.which("ffmpeg") or r"C:\Users\zerke\go\bin\ffmpeg.exe"

REFS = [
    {
        "key": "refa", "chunk": "r1", "num": "REFERÊNCIA A / 3", "title": "Fileira na frente da areia",
        "desc": "A próxima fileira (os blocos que estão chegando embaixo) aparece desenhada na frente da duna, no "
                "rodapé, com os símbolos e cores reais dos blocos 3D — na mesma posição e tamanho de tela da fileira "
                "que vem de baixo, agora na frente da areia em vez de enterrada atrás dela.",
    },
    {
        "key": "refb", "chunk": "r2", "num": "REFERÊNCIA B / 3", "title": "Vulto através da areia", "chosen": True,
        "desc": "Os blocos que vêm de baixo continuam atrás da duna (na mesma profundidade de antes), com brilho "
                "total: aparecem como vulto/silhueta translúcida através da areia (45%), com os símbolos ainda "
                "legíveis. <b>Escolhida pelo criador (2026-12-21): é o padrão da Opção 1 agora.</b>",
    },
    {
        "key": "refc", "chunk": "r3", "num": "REFERÊNCIA C / 3", "title": "Previsão no HUD",
        "desc": "A duna continua cobrindo a fileira que vem de baixo e uma tira no HUD (camada acima do HUD, no "
                "rodapé, sobre a areia) mostra os ícones dos próximos 6 blocos, com o nome A SEGUIR e a cor de cada "
                "símbolo; a tira lê board.next_row a cada quadro.",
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

    parts = []
    for o in REFS:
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
    final = os.path.join(VID, "referencias_op1.mp4")
    run([FFMPEG, "-y", "-f", "concat", "-safe", "0", "-i", lst, "-c", "copy", "-movflags", "+faststart", final])
    print("final", os.path.getsize(final) // 1024 // 1024, "MB")

    cards = ""
    for o in REFS:
        ch = o["chunk"]
        for label, idx in [("card", 15), ("a", 120), ("b", 240)]:
            im = Image.open(frame(ch, idx)).convert("RGB")
            im.save(os.path.join(IMG, "%s_%s.jpg" % (o["key"], label)), quality=90)
        cards += (
            '<section class="opt">\n'
            '  <h2>%s &mdash; %s%s</h2>\n'
            '  <p>%s</p>\n'
            '  <div class="row">\n'
            '    <figure><img loading="lazy" src="img/%s_card.jpg" alt="card"><figcaption class="cap">Card de abertura (1,0 s)</figcaption></figure>\n'
            '    <figure><img loading="lazy" src="img/%s_a.jpg" alt="gameplay 4s"><figcaption class="cap">Gameplay real &mdash; 4,0 s do trecho</figcaption></figure>\n'
            '    <figure><img loading="lazy" src="img/%s_b.jpg" alt="gameplay 8s"><figcaption class="cap">Gameplay real &mdash; 8,0 s do trecho</figcaption></figure>\n'
            '  </div>\n'
            '</section>\n'
        ) % (html.escape(o["num"]), html.escape(o["title"]),
             ' <span class="badge">ESCOLHIDA PELO CRIADOR</span>' if o.get("chosen") else "",
             html.escape(o["desc"]).replace("&lt;b&gt;", "<b>").replace("&lt;/b&gt;", "</b>"),
             o["key"], o["key"], o["key"])

    cw, chh = 150, 267
    picks = [30, 80, 130, 180, 230, 290]
    sheet = Image.new("RGB", (cw * 6, (chh + 20) * 3), (12, 10, 8))
    dr = ImageDraw.Draw(sheet)
    f = font(12)
    for r, o in enumerate(REFS):
        for k, idx in enumerate(picks):
            im = Image.open(frame(o["chunk"], idx)).convert("RGB").resize((cw, chh), Image.LANCZOS)
            x = k * cw
            y = r * (chh + 20)
            sheet.paste(im, (x, y))
            dr.text((x + 4, y + chh + 2), "ref %s %.1fs" % ("ABC"[r], idx / 30.0), font=f, fill=(255, 240, 160))
    sheet.save(os.path.join(IMG, "contato_video.jpg"), quality=86)

    page = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone — Referência visual dos blocos que estão chegando embaixo (Opção 1) — 3 opções</title>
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
  .badge {{ display:inline-block; vertical-align:middle; margin-left:10px; padding:2px 8px; border-radius:10px; background:#2a5a2e; border:1px solid #6fd17a; color:#d9ffdf; font-family:Consolas,monospace; font-size:11px; letter-spacing:0.5px; }}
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
  <h1>Referência visual dos <em>blocos que estão chegando embaixo</em> &mdash; 3 opções na Opção 1</h1>
  <div class="sub">Egistone &middot; 2026-12-21 &middot; vídeo real de 33 s (3 &times; 11 s: card de 1 s + 10 s de gameplay real), Movie Maker 720&times;1280, 30 fps, Fase VI. Só na <b>Opção 1</b> (duna 3D translúcida 45%, foto 3 + Coffee Break), como pedido.</div>
</header>
<div class="wrap">

<div class="note"><b>O que está no vídeo:</b> as 3 formas de mostrar in-game os blocos que vêm de baixo, aplicadas somente na Opção 1 (duna 3D translúcida na frente do fundo). O cenário 3D continua oculto (sem pilares de pedra, poço, mapa), o HUD do jogo continua (cartões do topo, 4 cartas de magia, scroller SUBIR), os blocos não mudam e o overlay escuro + halftone do rodapé não existe. As Opções 2 (areia como arte do filtro) e 3 (padrão de areia dentro do filtro) seguem como no vídeo anterior.</div>

<h2>Vídeo completo (33 s, com som)</h2>
<div class="game">
  <div>
    <video src="video/referencias_op1.mp4" controls playsinline loop muted autoplay preload="auto" poster="img/refa_a.jpg"></video>
    <div class="cap">0:00 Referência A &rarr; 0:11 Referência B &rarr; 0:22 Referência C &rarr; 0:33 fim. Cada trecho abre com um card de 1 s e mostra 10 s de gameplay real.</div>
  </div>
  <div>
    <img src="img/contato_video.jpg" alt="Contact sheet do video">
    <div class="cap">O vídeo em 18 instantes (6 por referência, do in&iacute;cio ao fim de cada trecho).</div>
  </div>
</div>

{cards}

<h2>Como cada referência funciona</h2>
<ul>
  <li><b>A &mdash; Fileira na frente da areia:</b> a fileira que vem de baixo (`next_mis`) é desenhada em <code>z = 6.6</code> (na frente da malha da duna, que vai até z 6.5), com posição e escala compensadas pela projeção da câmera (frustum off-axis) para cair exatamente na mesma posição/tamanho de tela; brilho total.</li>
  <li><b>B &mdash; Vulto através da areia (ESCOLHIDA PELO CRIADOR, 2026-12-21):</b> a fileira continua em <code>z = 0.3</code>, atrás da duna translúcida (45%), com <code>dim = 0</code> (brilho total): aparece como vulto/silhueta através da areia. Virou o padrão da Opção 1: <code>set_sand_option(1)</code> aplica <code>SAND_REF_DEFAULT = 2</code> (vulto).</li>
  <li><b>C &mdash; Previsão no HUD:</b> a duna cobre a fileira (blocos escondidos) e uma tira em <code>scripts/fx/sand_ref_strip.gd</code> (CanvasLayer 6, sobre o HUD) desenha no rodapé o rótulo A SEGUIR + os 6 ícones da próxima fileira lidos de <code>board.next_row</code>, com a cor de cada símbolo.</li>
  <li><b>Ícones:</b> <code>prototypes/areia/ref_icons/&lt;símbolo&gt;.png</code> (6 ícones 128&times;128 com cantos arredondados, recortados de quadros reais do jogo).</li>
</ul>

<h2>Arquivos e mudanças</h2>
<ul>
  <li><code>scripts/game_3d.gd</code> &mdash; <code>set_sand_reference(mode)</code> (1 A, 2 B, 3 C), <code>_update_sand_ref()</code>, <code>_build_sand_ref_strip()</code>, transformação da fileira em <code>_update_visuals</code> (modo A) e <code>dim</code> (modo B).</li>
  <li><code>scripts/fx/sand_ref_strip.gd</code> &mdash; tira de previsão no HUD (referência C).</li>
  <li><code>prototypes/areia/ref_icons/*.png</code> &mdash; ícones dos 6 símbolos para a tira.</li>
  <li><code>tests/probe_bg_fx_video.gd</code> &mdash; <code>--ref-video</code>, <code>--ref-only=N</code>, <code>--ref-still=N</code>.</li>
  <li><code>tools/art/make_ref_review.py</code> &mdash; monta esta página.</li>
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
