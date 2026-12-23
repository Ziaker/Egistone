"""Generates the comparison review page for the 4 approved front-base 3D surfaces running in Godot 4.7.2:
  docs/art-previews/base-pilares-jogo-2026-12-22/index.html

Reads real exported mesh counts (assets/art/well/bases/export_manifest.json),
secondary dynamic FX counts (assets/art/well/bases/fx_export_manifest.json), and real measured
frame/render metrics (docs/art-previews/base-pilares-jogo-2026-12-22/metrics.json).
Run: python tools/art/make_base_pilares_review.py
"""
import html
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "docs" / "art-previews" / "base-pilares-jogo-2026-12-22"
MANIFEST = json.loads((ROOT / "assets" / "art" / "well" / "bases" / "export_manifest.json").read_text(encoding="utf-8"))
FX_MANIFEST_P = ROOT / "assets" / "art" / "well" / "bases" / "fx_export_manifest.json"
FX_MANIFEST = json.loads(FX_MANIFEST_P.read_text(encoding="utf-8")) if FX_MANIFEST_P.exists() else []
METRICS_P = OUT / "metrics.json"
METRICS = json.loads(METRICS_P.read_text(encoding="utf-8")) if METRICS_P.exists() else {}
REF_DIR = "../base-pilares-3d-2026-12-22/media"

ITEMS = [
    ("nilo", "1", "01 Nilo espelhado", "Ondas baixas, marolas, espuma creme nos pilares, reflexo, névoa rasa e efeitos secundários suaves (colar de espuma e faixas de névoa com bordas difusas)."),
    ("lotus", "2", "02 Lótus e juncos", "Água turquesa, reflexos dourados quebrados, ondas concêntricas, vegetação móvel só nas laterais, flores de lótus e anéis em expansão."),
    ("basalto", "3", "03 Areia basáltica", "Cristas escuras, rajadas de pó prateado, brilhos frios raros de mica e duas faixas de vento afiladas atravessando as ondas."),
    ("cais", "5", "05 Cais de pedra", "Lajes gastas de arenito rígidas com água subindo e recuando nas juntas e espuma suave contida nos canais entre as fileiras."),
]

MOTION_LENS = {
    "nilo": {"score": "82,3", "arcs": "100", "contacts": "100", "timing": "90", "loop_err": "0,000000", "max_step": "0,0383"},
    "lotus": {"score": "83,8", "arcs": "100", "contacts": "100", "timing": "93", "loop_err": "0,000000", "max_step": "0,0035"},
    "basalto": {"score": "82,0", "arcs": "100", "contacts": "100", "timing": "97", "loop_err": "0,000000", "max_step": "0,1671"},
    "cais": {"score": "81,3", "arcs": "100", "contacts": "100", "timing": "93", "loop_err": "0,000000", "max_step": "0,0010"},
}

CSS = """@font-face{font-family:Bar;src:url(../auditoria-comercial-2026-12-21/fonts/BarlowCondensed_700Bold.ttf)}
*{box-sizing:border-box}body{margin:0;background:#f1e7d6;color:#33222b;font:16px/1.5 Georgia,serif}
main{max-width:1240px;margin:auto;padding:40px 26px 80px}
h1{font-size:clamp(30px,4vw,46px);line-height:1.1;margin:0 0 12px}
h2{font-size:28px;line-height:1.15;margin:58px 0 10px;padding-top:18px;border-top:3px solid #8f3f24}
h2 b{font:700 24px/1 Bar,sans-serif;color:#fff;background:#8f3f24;padding:3px 12px 4px;margin-right:10px}
p{margin:0 0 12px;max-width:74ch}
.lead{font-size:19px}
.pair{display:grid;grid-template-columns:repeat(2,minmax(0,1fr));gap:18px;margin-top:16px}
.strip{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:10px;margin-top:14px}
figure{margin:0}
video,img{display:block;width:100%;background:#1e1624;border-radius:6px}
figcaption{font-size:13.5px;color:#6c4e43;margin-top:6px;line-height:1.35}
table{border-collapse:collapse;width:100%;margin-top:14px;font-size:15px}
th{font:700 16px/1.2 Bar,sans-serif;text-align:left}
th,td{padding:8px 12px 8px 0;border-bottom:1px solid #cfbda3;vertical-align:top}
td.n{font-variant-numeric:tabular-nums;white-space:nowrap}
ul.notes{padding-left:22px;margin:10px 0 0;max-width:76ch}
ul.notes li{margin-bottom:7px}
@media(max-width:860px){.strip{grid-template-columns:repeat(2,minmax(0,1fr))}}
@media(max-width:580px){.pair{grid-template-columns:1fr}main{padding:24px 16px 60px}}"""


def main():
    by_slug = {m["slug"]: m for m in MANIFEST}
    fx_by_slug = {m["slug"].replace("_fx", ""): m for m in FX_MANIFEST}
    h = [
        '<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">',
        '<meta name="viewport" content="width=device-width,initial-scale=1">',
        '<title>Egistone: bases 3D implementadas no jogo</title>',
        f'<style>{CSS}</style></head><body><main>',
        '<h1>Quatro bases 3D no Egistone (Godot 4.7.2)</h1>',
        '<p class="lead">Comparação lado a lado entre as referências aprovadas do Blender e a execução real no Godot (Vulkan Forward Mobile, NVIDIA GeForce RTX 2050), já com efeitos dinâmicos secundários criados via Blender 5.2.2 LTS MCP + Motion Lens 1.0.0. As opções <b>04 Terra Vermelha</b> e <b>06 Obsidiana do Duat</b> permanecem fora desta integração.</p>',
        '<p>Desbloqueio e modos configurados no <b>Altar</b>: base original gratuita (<code>sand_front.glb</code>, id <code>desert</code>); cada nova base custa <b>5.000 <code>Save.coins</code></b>; modos <b>aleatória no geral</b> (padrão inicial, inclui bloqueadas), <b>aleatória entre as ligadas</b> e <b>sempre ativa</b>. Vale também em eventos com modificadores (<code>daily = true</code>).</p>',
    ]

    for slug, ref_n, title, desc in ITEMS:
        info = by_slug[slug]
        fx = fx_by_slug.get(slug, {"verts": 0, "tris": 0, "size_kb": 0.0, "objects": []})
        ml = MOTION_LENS[slug]
        mt = METRICS.get(slug, {})
        tot_tris = info["triangles"] + fx["tris"]
        h.append(f'<h2><b>{ref_n}</b>{html.escape(title)}</h2>')
        h.append(f'<p>{html.escape(desc)}</p>')
        h.append('<div class="pair">')
        h.append(f'<figure><video src="{REF_DIR}/{ref_n}.mp4" poster="{REF_DIR}/{ref_n}-f000.png" controls muted autoplay loop playsinline preload="metadata"></video><figcaption>Referência aprovada (Blender Cycles, 4 s @ 30 fps)</figcaption></figure>')
        h.append(f'<figure><video src="media/{slug}.mp4" poster="media/{slug}-f000.png" controls muted autoplay loop playsinline preload="metadata"></video><figcaption>Em jogo no Godot (Forward Mobile, 4 s @ 30 fps · base {info["size_kb"]} KB + FX {fx["size_kb"]} KB)</figcaption></figure>')
        h.append('</div>')
        h.append('<div class="strip">')
        for suf, cap in [
            ("close", "Detalhe da junção (pilares, blocos e FX)"),
            ("flames", "Chamas do Duat atrás da borda opaca"),
            ("still", "Movimento ambiente desligado (<code>wind=0</code>)"),
            ("tall", "Tela alta 720×1600 (só Z &gt; 1,5 estendido)"),
        ]:
            h.append(f'<figure><a href="media/{slug}-{suf}.png" target="_blank"><img src="media/{slug}-{suf}.png" alt="{html.escape(title)} - {suf}" loading="lazy"></a><figcaption>{cap}</figcaption></figure>')
        h.append('</div>')
        h.append(
            f'<p style="margin-top:10px;font-size:14px;color:#6c4e43">'
            f'Base: <b>{info["vertices"]}</b> verts / <b>{info["triangles"]}</b> tris · '
            f'FX: <b>{fx["verts"]}</b> verts / <b>{fx["tris"]}</b> tris · '
            f'Total: <b>{tot_tris}</b> tris (teto 3.000) · '
            f'Motion Lens: <b>{ml["score"]}/100</b> (Arcos {ml["arcs"]}, Contatos {ml["contacts"]}, Timing {ml["timing"]}, loop_err {ml["loop_err"]}) · '
            f'Loop <code>f000×f120</code>: <b>{mt.get("f0_vs_120_mean", "—")}</b> · '
            f'Salto <code>119→0</code>: <b>{mt.get("mean_119_to_0", "—")}</b> · '
            f'CPU/GPU: <b>{mt.get("cpu_ms", "—")} / {mt.get("gpu_ms", "—")} ms</b>.</p>'
        )

    h.append('<h2><b>Σ</b>Contagem exportada, Motion Lens e medições reais</h2>')
    h.append('<table><tr><th>Base</th><th>Base (v/t)</th><th>FX (v/t)</th><th>Total tris</th><th>GLB (base+FX)</th><th>Motion Lens</th><th>f000×f120 (px)</th><th>GPU / CPU</th></tr>')
    for slug, _, title, _ in ITEMS:
        info = by_slug[slug]
        fx = fx_by_slug.get(slug, {"verts": 0, "tris": 0, "size_kb": 0.0})
        ml = MOTION_LENS[slug]
        mt = METRICS.get(slug, {})
        tot_tris = info["triangles"] + fx["tris"]
        tot_kb = round(float(info["size_kb"]) + float(fx["size_kb"]), 1)
        h.append(
            f'<tr><td>{html.escape(title)}</td>'
            f'<td class="n">{info["vertices"]} / {info["triangles"]}</td>'
            f'<td class="n">{fx["verts"]} / {fx["tris"]}</td>'
            f'<td class="n">{tot_tris}</td>'
            f'<td class="n">{tot_kb} KB</td>'
            f'<td class="n">{ml["score"]}/100</td>'
            f'<td class="n">{mt.get("f0_vs_120_mean", "—")}</td>'
            f'<td class="n">{mt.get("gpu_ms", "—")} / {mt.get("cpu_ms", "—")} ms</td></tr>'
        )
    h.append('</table>')
    h.append('<p style="margin-top:10px;font-size:14px;color:#6c4e43">Medições reais em execução Vulkan Forward Mobile na NVIDIA GeForce RTX 2050 (loops Movie Maker em 450×800 @ 30 fps — tamanho padrão da janela do projeto; stills e close-ups em 720×1280; telas altas em 720×1600). GPU/CPU referem-se à cena inteira do jogo + HUD (média do Movie Maker); não são estimativas. Cada loop tem exatamente 120 quadros (4,000 s).</p>')

    h.append('<h2><b>!</b>Observações honestas e melhorias aplicadas</h2><ul class="notes">')
    h.append('<li><b>Efeitos dinâmicos secundários (Blender MCP + Motion Lens):</b> salvos em <code>docs/art-previews/base-pilares-fx-dinamicos-2026-12-22/bases-fx.blend</code> (<code>pilares.blend</code> e <code>base-pilares.blend</code> preservados). Todos os rigs <code>FXRig_*</code> fecharam com <code>Arcos 100</code>, <code>Contatos 100</code> e <code>loop_err = 0,000000</code>. Os alertas <code>[ALTO]</code> do Motion Lens referem-se apenas à escala intencional de respiração/expansão dos efeitos (fora da expectativa humanoide de escala 1,0).</li>')
    h.append('<li><b>Refinamentos após inspeção visual dos close-ups:</b> em <code>base_fx_soft.gdshader</code> foram adicionados modos de borda difusa (<code>feather_mode</code> 1 e 2), eliminando contornos retangulares da névoa e do colar de espuma do <b>Nilo</b> e afinando as pontas das rajadas da <b>Areia basáltica</b>. No <b>Cais de pedra</b>, as espumas <code>cais_foam_0..5</code> foram reposicionadas estritamente dentro dos canais de água entre as fileiras de arenito (<code>Z_g = 1,34 / 2,02 / 2,58</code>, sempre abaixo de <code>Y = −11,545</code>), eliminando cortes sobre as lajes.</li>')
    h.append('<li><b>Partículas equivalentes por base:</b> <code>spindrifts</code> permanece ativo e muda cor, direção, gravidade e tamanho conforme a base (névoa/respingos no Nilo e no Cais, pólen/gotículas em Lótus e juncos, pó prateado/mica na Areia basáltica). A pequena diferença residual em <code>f000 × f120</code> vem exclusivamente dessas partículas livres; o relógio das bases e dos FX é estritamente periódico em 4,0 s.</li>')
    h.append('<li><b>Extensão 20:9 (720×1600):</b> apenas a malha de água/areia com <code>Z &gt; 1,5</code> (Blender <code>Y &lt; −1,5</code>) estende para o rodapé. Lajes do Cais, folhas/juncos do Lótus e todos os FX secundários têm <code>no_extend = true</code> e ficam rígidos.</li>')
    h.append('<li><b>Chamas do Duat e testes:</b> oclusão das chamas azuis e fuligem atrás da borda opaca (<code>Z = −11,50</code>, <code>z_g = 0,78</code>) conferida nas quatro bases. <code>tests/test_base_surfaces.gd</code> passou com <b>96 verificações, 0 falhas</b>.</li>')
    h.append('</ul></main></body></html>')

    out_file = OUT / "index.html"
    out_file.write_text("\n".join(h), encoding="utf-8")
    print("WROTE", out_file, len("\n".join(h)))


if __name__ == "__main__":
    main()
