"""Builds the HTML review page for the 3 Metal Block prototypes."""
import os
from pathlib import Path
from PIL import Image

REPO = Path(__file__).resolve().parents[2]
OUT = REPO / "docs" / "art-previews" / "bloco-metal-3-opcoes-2026-12-21"
IMG = OUT / "img"
VID = OUT / "video"

# Create 80px thumbnails matching in-game tile size
for opt in ("A", "B", "C"):
    src = IMG / f"metal_{opt}_close.png"
    if src.exists():
        im = Image.open(src).convert("RGBA")
        im80 = im.resize((80, 80), Image.Resampling.LANCZOS)
        im80.save(IMG / f"metal_{opt}_80px.png")

html = """<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<title>Bloco de Metal — 3 Opções Visuais (Blender MCP + Motion Lens)</title>
<style>
  body { font-family: system-ui, -apple-system, sans-serif; background: #141210; color: #f0e8dc; margin: 0; padding: 24px; }
  h1 { margin: 0 0 6px; font-size: 24px; color: #e8d2a6; }
  .sub { color: #b8aa96; font-size: 14px; margin-bottom: 24px; }
  .card { background: #1f1b17; border: 1px solid #3c342b; border-radius: 12px; padding: 18px; margin-bottom: 22px; }
  .card h2 { margin: 0 0 8px; font-size: 19px; color: #f2dfb8; }
  .desc { color: #cdc0ac; font-size: 14px; margin: 0 0 14px; line-height: 1.45; }
  .row-img { width: 100%; max-width: 900px; border-radius: 8px; border: 1px solid #3a3228; display: block; margin-bottom: 12px; }
  .grid { display: flex; flex-wrap: wrap; gap: 16px; align-items: flex-start; }
  .panel { background: #171411; border: 1px solid #302921; border-radius: 8px; padding: 10px; }
  .panel-title { font-size: 12px; color: #a79984; margin-bottom: 6px; text-transform: uppercase; letter-spacing: 0.05em; }
  .close-img { width: 220px; height: 220px; object-fit: cover; border-radius: 6px; display: block; }
  .thumb80 { width: 80px; height: 80px; border-radius: 4px; display: block; image-rendering: auto; border: 1px solid #4a4035; }
  video { width: 260px; height: 260px; border-radius: 6px; background: #0d0b09; display: block; }
  .ml-box { background: #181a1f; border: 1px solid #333a48; border-radius: 10px; padding: 16px; margin-top: 10px; }
  .ml-box h3 { margin: 0 0 8px; color: #9fc0f0; font-size: 16px; }
  pre { margin: 0; font-size: 12px; color: #d6dde8; white-space: pre-wrap; line-height: 1.45; font-family: ui-monospace, Consolas, monospace; }
  .rules { font-size: 13px; color: #d8ccb8; line-height: 1.55; }
  .rules b { color: #f2d594; }
</style>
</head>
<body>
  <h1>Bloco de Metal — 3 Opções Visuais</h1>
  <div class="sub">Protótipos renderizados no Blender 5.2.2 LTS (MCP) sobre os blocos reais (<code>stone_sun/ankh/eye.obj</code>) + análise de queda pelo <b>Motion Lens</b>.</div>

  <div class="card">
    <h2>Regras já fechadas com o criador</h2>
    <div class="rules">
      • <b>Tipo:</b> bloco negativo <b>não-universal</b> de símbolo aleatório (combina só com o mesmo símbolo).<br>
      • <b>Queda / esmagamento:</b> ao cair em cima de outro bloco, esmaga <b>só 1 bloco abaixo</b> e para ali (não esmaga outro metal; o bloco esmagado só some, sem pontos/tally; esmaga areia/selo/pedra/múmia normalmente).<br>
      • <b>Movimento:</b> só pode ser movido se <b>não houver blocos adjacentes nas laterais</b> (esquerda e direita) — move para célula vazia à esquerda/direita.<br>
      • <b>Destruição:</b> 1 único match ou magias.<br>
      • <b>Onda própria:</b> começa na <b>fase 9</b>, 1º timer <b>60 s</b>, intervalo <code>max(40, 60 - 3*(fase - 9))</code> s; quantidade <b>1</b> (fases 9–12) ou aleatório <b>1–3</b> (fase 13+).
    </div>
  </div>

  <div class="card">
    <h2>Opção A — "Bronze Forjado"</h2>
    <p class="desc">Metalização martelada (Voronoi) em bronze-ferro escuro, flangens superior/inferior forjadas e 4 rebites nos cantos. Mantém o símbolo e a cor do tipo bem saturados e legíveis.</p>
    <img class="row-img" src="img/metal_A_row.png" alt="Opção A linha">
    <div class="grid">
      <div class="panel">
        <div class="panel-title">Close (Ankh)</div>
        <img class="close-img" src="img/metal_A_close.png" alt="Opção A close">
      </div>
      <div class="panel">
        <div class="panel-title">Tamanho real (80 px)</div>
        <img class="thumb80" src="img/metal_A_80px.png" alt="Opção A 80px">
      </div>
      <div class="panel">
        <div class="panel-title">Queda + esmagamento (MP4)</div>
        <video src="video/metal_A_drop.mp4" controls loop autoplay muted playsinline></video>
      </div>
    </div>
  </div>

  <div class="card">
    <h2>Opção B — "Aço Escovado"</h2>
    <p class="desc">Lingote industrial de aço frio escovado com moldura grossa chanfrada e alto contraste especular. O símbolo aparece como esmalte metálico embutido na chapa.</p>
    <img class="row-img" src="img/metal_B_row.png" alt="Opção B linha">
    <div class="grid">
      <div class="panel">
        <div class="panel-title">Close (Ankh)</div>
        <img class="close-img" src="img/metal_B_close.png" alt="Opção B close">
      </div>
      <div class="panel">
        <div class="panel-title">Tamanho real (80 px)</div>
        <img class="thumb80" src="img/metal_B_80px.png" alt="Opção B 80px">
      </div>
      <div class="panel">
        <div class="panel-title">Queda + esmagamento (MP4)</div>
        <video src="video/metal_B_drop.mp4" controls loop autoplay muted playsinline></video>
      </div>
    </div>
  </div>

  <div class="card">
    <h2>Opção C — "Ferro Fundido"</h2>
    <p class="desc">Ferro bruto poroso com pátina sutil de ferrugem, duas barras horizontais grossas e sapatas nos cantos — silhueta de bigorna/cofre pesado.</p>
    <img class="row-img" src="img/metal_C_row.png" alt="Opção C linha">
    <div class="grid">
      <div class="panel">
        <div class="panel-title">Close (Ankh)</div>
        <img class="close-img" src="img/metal_C_close.png" alt="Opção C close">
      </div>
      <div class="panel">
        <div class="panel-title">Tamanho real (80 px)</div>
        <img class="thumb80" src="img/metal_C_80px.png" alt="Opção C 80px">
      </div>
      <div class="panel">
        <div class="panel-title">Queda + esmagamento (MP4)</div>
        <video src="video/metal_C_drop.mp4" controls loop autoplay muted playsinline></video>
      </div>
    </div>
  </div>

  <div class="ml-box">
    <h3>Diagnóstico do Motion Lens 1.0.0 (<code>MetalRig</code> — 42 quadros, 24 FPS)</h3>
    <pre>SCORE GERAL: 67.0 / 100.0
Pilares: Timing & Spacing: 14 | Arcos & Overlap: 100 | Contatos & Peso: 100 | Higiene do Rig: 56
Alertas (esperados para queda seca de metal pesado):
  [ALTO]  f14..f17  pop     velocidade até 0.440 m/frame (aceleração da queda)
  [ALTO]  f16..f19  escala  squash até 0.080 de 1.0 no impacto
  [MEDIO] f12..f13  pop     início da queda rápida
  [MEDIO] f18       pop     parada seca no impacto
  [BAIXO] f26..f42  pausa   bloco imóvel após parar no fundo</pre>
  </div>
</body>
</html>
"""

(OUT / "index.html").write_text(html, encoding="utf-8")
print("WROTE:", OUT / "index.html")
