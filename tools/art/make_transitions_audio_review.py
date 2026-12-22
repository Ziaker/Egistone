"""Audio audition and exact-photo hunt review page (Egistone, 2026-12-22).

Reads:
  - docs/art-previews/transicoes-sons-2026-12-22/audio/metrics.json (15 synthesized WAVs)
  - tools/art/photo_candidates_45.json (optional, verified PD candidates for the 45 items)
Writes:
  - docs/art-previews/transicoes-sons-2026-12-22/index.html
Run: python tools/art/make_transitions_audio_review.py
"""
import html
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "docs" / "art-previews" / "transicoes-sons-2026-12-22"
METRICS = json.loads((OUT / "audio" / "metrics.json").read_text(encoding="utf-8"))
PHOTOS_JSON = OUT / "photos_verified.json"
PHOTOS = json.loads(PHOTOS_JSON.read_text(encoding="utf-8")) if PHOTOS_JSON.exists() else {"with_photo": [], "text_only": []}

GROUPS = [
    ("travessia", "1", "Travessia (base)"),
    ("areia", "2", "Canto da areia (20.000 ouro)"),
    ("tinta", "3", "Pente de tinta (20.000 ouro)"),
    ("sois", "4", "Mil sóis (20.000 ouro)"),
    ("largada", "5", "Largada 3 · 2 · 1 (início da partida)"),
]

CSS = """@font-face{font-family:Bar;src:url(../auditoria-comercial-2026-12-21/fonts/BarlowCondensed_700Bold.ttf)}
*{box-sizing:border-box}body{margin:0;background:#f1e7d6;color:#33222b;font:16px/1.5 Georgia,serif}
main{max-width:1160px;margin:auto;padding:40px 26px 80px}
h1{font-size:clamp(30px,4vw,46px);line-height:1.1;margin:0 0 12px}
h2{font-size:26px;line-height:1.15;margin:52px 0 12px;padding-top:18px;border-top:3px solid #8f3f24}
h2 b{font:700 24px/1 Bar,sans-serif;color:#fff;background:#8f3f24;padding:3px 12px 4px;margin-right:10px}
p{margin:0 0 12px;max-width:70ch}
.lead{font-size:19px}
.cards{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:18px;margin-top:14px}
.card{background:#faf2e4;border:1.5px solid #cbb699;border-radius:10px;padding:16px;display:flex;flex-direction:column;gap:8px}
.card .tag{font:700 13px/1 Bar,sans-serif;letter-spacing:.08em;text-transform:uppercase;color:#8f3f24}
.card h3{font:700 22px/1.15 Bar,sans-serif;margin:0}
.card p{font-size:14.5px;margin:0;color:#4f3734;flex:1}
audio{width:100%;height:38px}
.meta{font-size:12.5px;color:#73564c;font-variant-numeric:tabular-nums}
.photos{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:20px;margin-top:16px}
.pcard{background:#faf2e4;border:1.5px solid #cbb699;border-radius:10px;overflow:hidden}
.pcard .ph{height:210px;background:#22303c;display:flex;align-items:center;justify-content:center}
.pcard img{max-width:100%;max-height:210px;display:block}
.pcard .in{padding:12px 14px}
.pcard h3{font:700 18px/1.2 Bar,sans-serif;margin:0 0 4px}
.pcard small{font-size:12.5px;color:#6c4e43;display:block;line-height:1.4}
a{color:#8f3f24}
.plain{columns:2;column-gap:28px;padding-left:20px;font-size:14.5px;margin:12px 0 0}
.plain li{margin-bottom:5px;break-inside:avoid}
@media(max-width:860px){.cards,.photos{grid-template-columns:1fr 1fr}.plain{columns:1}}
@media(max-width:560px){.cards,.photos{grid-template-columns:1fr}main{padding:24px 16px 60px}}"""


def main():
    h = [
        f'<!doctype html><html lang="pt-BR"><head><meta charset="utf-8">',
        '<meta name="viewport" content="width=device-width,initial-scale=1">',
        '<title>Egistone: sons das transições e fotos exatas</title>',
        f'<style>{CSS}</style></head><body><main>',
        '<h1>Sons das transições e largada 3 · 2 · 1</h1>',
        '<p class="lead">Três opções sintetizadas do zero para cada uma das quatro transições e para a largada de 3 segundos ao iniciar a partida. Nada está no jogo ainda: escolha uma letra (A, B ou C) em cada bloco.</p>',
    ]
    for gkey, badge, title in GROUPS:
        h.append(f'<h2><b>{badge}</b>{html.escape(title)}</h2><div class="cards">')
        for okey in ("a", "b", "c"):
            m = METRICS[f"{gkey}_{okey}"]
            h.append(
                f'<div class="card">'
                f'<div class="tag">Opção {okey.upper()}</div>'
                f'<h3>{html.escape(m["name"])}</h3>'
                f'<p>{html.escape(m["desc"])}</p>'
                f'<audio controls preload="metadata" src="audio/{m["file"]}"></audio>'
                f'<div class="meta">{m["dur_s"]:.2f} s · RMS {m["rms_db"]:.1f} dB · centro {m["centroid_hz"]:.0f} Hz</div>'
                f'</div>'
            )
        h.append('</div>')

    with_ph = PHOTOS.get("with_photo", [])
    text_only = PHOTOS.get("text_only", [])
    if with_ph or text_only:
        h.append('<h2><b>6</b>Fotos reais de domínio público (45 novos itens)</h2>')
        h.append(f'<p>Regra aplicada: entram apenas fotos exatas em domínio público (CC0 / Public Domain) do objeto, papiro ou lugar citado. Os demais itens ficam <b>só com texto e fontes</b>, sem alternativas genéricas. Encontradas: <b>{len(with_ph)}</b> com foto exata · <b>{len(text_only)}</b> só texto.</p>')
        if with_ph:
            h.append('<div class="photos">')
            for it in with_ph:
                h.append(
                    f'<figure class="pcard"><div class="ph"><img src="{html.escape(it["local_img"])}" alt="{html.escape(it["title"])}" loading="lazy"></div>'
                    f'<div class="in"><h3>#{it["num"]} · {html.escape(it["title"])}</h3>'
                    f'<small>{html.escape(it["credit"])}<br><a href="{html.escape(it["url"])}" target="_blank" rel="noopener">Fonte da imagem ({html.escape(it["lic"])})</a></small></div></figure>'
                )
            h.append('</div>')
        if text_only:
            h.append('<p style="margin-top:20px"><b>Ficam apenas com texto e fontes (sem alternativa):</b></p><ul class="plain">')
            for it in text_only:
                h.append(f'<li>#{it["num"]} · {html.escape(it["title"])}</li>')
            h.append('</ul>')

    h.append('</main></body></html>')
    out_file = OUT / "index.html"
    out_file.write_text("\n".join(h), encoding="utf-8")
    print("WROTE", out_file, "len", len("\n".join(h)))


if __name__ == "__main__":
    main()
