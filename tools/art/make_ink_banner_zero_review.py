"""Review page of the ink-wave banner redone from scratch (three designs, in-game videos and stills)."""
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "docs" / "art-previews" / "bloco-tinta-banner-do-zero-2026-12-21"
V = "?v=1"
CSS = """@font-face{font-family:Bar;src:url(../auditoria-comercial-2026-12-21/fonts/BarlowCondensed_700Bold.ttf)}
*{box-sizing:border-box}body{margin:0;background:#eceaf3;color:#1f2142;font:17px/1.5 Georgia,serif}
main{max-width:1240px;margin:auto;padding:44px 28px 70px}h1{font-size:clamp(30px,4vw,46px);line-height:1.1;margin:0 0 12px;font-weight:600}
h2{font:700 32px/1.1 Bar,sans-serif;margin:64px 0 6px;padding-top:20px;border-top:3px solid #3b3f66}h2 b{color:#fff;background:#3b3f66;padding:0 14px;margin-right:10px}
h3{font:700 27px/1.15 Bar,sans-serif;margin:0 0 8px}h3 b{color:#fff;background:#3b3f66;padding:0 12px;margin-right:8px}
p,li{max-width:70ch}p{margin:0 0 14px}figure{margin:0}figcaption{font-size:14px;margin-top:7px;color:#565a80}a{color:#2a3aa0}
video,img{display:block;width:100%;background:#14152c}.three{display:grid;grid-template-columns:repeat(3,1fr);gap:26px;margin-top:24px}
.five{display:grid;grid-template-columns:repeat(5,1fr);gap:14px;margin-top:16px}
@media(max-width:820px){.three{grid-template-columns:1fr}.five{grid-template-columns:1fr 1fr}}"""
OPT = [("A", "Enxurrada", "Uma onda de tinta grossa entra pela esquerda, quebra na borda da tela e escorre em pingos. As letras boiam nela e caem junto no fim.",
        ["A onda entra", "Quebra na borda", "Assenta e pinga", "A base se abre", "Cai"]),
       ("B", "Tinta na água", "Um pincel carregado cruza a tela, e o rastro se abre em redemoinhos, como nanquim na água. No fim, tudo se dilui.",
        ["O pincel passa", "Os redemoinhos abrem", "Texto no rastro", "Continua abrindo", "Dilui"]),
       ("C", "Letras de tinta", "Cai uma gota para cada letra. Ela estoura e vira a letra, brilhante e molhada. No fim, as letras derretem. Não há faixa atrás do texto.",
        ["As gotas caem", "Estouram", "As letras se formam", "Pingam", "Derretem"])]


def vid(n, cap, poster):
    return f'<figure><video src="video/{n}.mp4{V}" poster="img/{poster}.jpg{V}" controls playsinline muted autoplay loop preload="metadata"></video><figcaption>{cap}</figcaption></figure>'


h = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: anúncio da tinta, refeito do zero</title><style>{CSS}</style></head><body><main>
<h1>Anúncio da tinta, refeito do zero</h1>
<p>Papiro, manchas e splashes antigos saíram do jogo. As três opções são novas e foram gravadas no próprio jogo. Nas duas primeiras, a tinta é uma simulação física de fluido. Aguardo a sua escolha.</p><div class="three">"""
for k, n, d, _ in OPT:
    h += f'<section>{vid("banner_" + k, "Velocidade real", k + "_3")}<h3 style="margin-top:14px"><b>{k}</b>{n}</h3><p>{d}</p></section>'
h += "</div>"
for k, n, _, c in OPT:
    h += f'<h2><b>{k}</b>{n}</h2>{vid("lento_" + k, "De perto, três vezes mais lento", k + "_2")}<div class="five">'
    h += "".join(f'<figure><a href="img/{k}_{i + 1}.jpg" target="_blank"><img src="img/{k}_{i + 1}.jpg{V}" alt="{t}"></a><figcaption>{t}</figcaption></figure>' for i, t in enumerate(c)) + "</div>"
h += """<h2>Referências</h2><ul>
<li>Fotos em alta velocidade de tinta na água, de Alberto Seveso: <a href="https://www.diyphotography.net/beautiful-high-speed-photographs-ink-water/">DIY Photography</a> (B).</li>
<li>Tinta jogada em movimento, de Shinichi Maruyama: <a href="https://www.designboom.com/art/high-speed-water-shooting-by-shinichi-maruyama/">designboom</a> (A).</li>
<li>Gotas que se fundem em um só líquido: <a href="https://captainproton42.github.io/2DMetaballs/">metaballs em 2D</a> (C).</li></ul></main></body></html>"""
(OUT / "index.html").write_text(h, encoding="utf-8")
print("WROTE", OUT / "index.html")
