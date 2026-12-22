"""Builds the review page of the negative metal block as it is in the game (videos, stills, crush and sound options)."""
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
OUT = REPO / "docs" / "art-previews" / "bloco-metal-final-2026-12-21"
V = "?v=1"

CSS = """@font-face{font-family:Bar;src:url(../auditoria-comercial-2026-12-21/fonts/BarlowCondensed_700Bold.ttf)}
*{box-sizing:border-box}body{margin:0;background:#e4e8ec;color:#1f2833;font:17px/1.5 Georgia,serif}
main{max-width:1240px;margin:auto;padding:44px 28px 70px}
h1{font-size:clamp(30px,4vw,46px);line-height:1.1;margin:0 0 12px;font-weight:600}
h2{font-size:29px;margin:60px 0 8px;padding-top:20px;border-top:3px solid #6b7684}
h3{font:700 27px/1.15 Bar,sans-serif;margin:0 0 8px}h3 b{color:#fff;background:#4d5866;padding:0 12px;margin-right:8px}
p,li{max-width:70ch}p{margin:0 0 14px}figure{margin:0}figcaption{font-size:14px;margin-top:7px;color:#4d5866}
video,img{display:block;width:100%;background:#10161d}
.hero{display:grid;grid-template-columns:minmax(240px,400px) 1fr;gap:36px;align-items:start;margin-top:22px}
.three{display:grid;grid-template-columns:repeat(3,1fr);gap:26px;margin-top:20px}
.five{display:grid;grid-template-columns:repeat(5,1fr);gap:16px;margin-top:20px}
.two{display:grid;grid-template-columns:1fr 1fr;gap:20px;margin-top:20px}
@media(max-width:820px){.hero,.three,.two{grid-template-columns:1fr}.five{grid-template-columns:1fr 1fr}}"""


def vid(name, cap, muted=True, poster=""):
    a = "muted autoplay loop" if muted else ""
    p = f' poster="img/{poster}.png{V}"' if poster else ""
    return f'<figure><video src="video/{name}.mp4{V}"{p} controls playsinline {a} preload="metadata"></video><figcaption>{cap}</figcaption></figure>'


def img(name, cap, base="img/"):
    return f'<figure><a href="{base}{name}.png" target="_blank"><img src="{base}{name}.png" alt="{cap}"></a><figcaption>{cap}</figcaption></figure>'


CRUSH = [("A", "Prensado", "O bloco vira uma placa, espalha e estala em lascas finas."),
         ("B", "Estilhaço Lateral", "O bloco estoura para os dois lados em pedaços de pedra."),
         ("C", "Moído a Pó", "O bloco é moído de cima para baixo em pó da sua própria cor.")]
SOUND = [("A", "Bigorna", "Martelo na bigorna: toque claro que ressoa sobre a pedra rachando."),
         ("B", "Prensa de Ferro", "Prensa pesada: baque grave, estalo curto e pedra moída."),
         ("C", "Chapa de Aço", "Chapa batida: estrondo metálico cheio, com cascalho rápido.")]
STILLS = [("01_carta", "Aviso nos últimos 10 s"), ("02_queda", "Queda com riscos em pé"), ("03_esmaga", "Esmaga 1 bloco e para"),
          ("04_travado", "Com vizinho ao lado, não se move"), ("05_desliza", "Sem vizinhos, vai para a célula vazia"),
          ("06_queda_reta", "O bloco de baixo some e forma linha: vale chain"), ("07_match", "Sai em um match do seu símbolo"),
          ("08_poder", "Magias destroem"), ("09_onda3", "Fase 13 em diante: até 3"), ("10_onda3_repouso", "Os três em repouso")]

h = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: bloco de metal no jogo</title><style>{CSS}</style></head><body><main>
<h1>Bloco de metal no jogo</h1>
<p>Gravado no próprio jogo. Aguardo o seu julgamento do visual e duas escolhas: o esmagamento e o som.</p>
<div class="hero">{vid("bloco_metal_final", "Vídeo completo, 28 s. A legenda embaixo diz o que acontece em cada cena.", True, "03_esmaga")}
<div><h3>O que ele faz</h3><ul>
<li>Cai com um símbolo sorteado e só combina com o mesmo símbolo.</li>
<li>Esmaga um único bloco abaixo e para. Não esmaga outro metal.</li>
<li>O bloco esmagado some sem dar pontos. Se isso formar uma linha, conta como chain.</li>
<li>Só se move quando não há nada dos lados.</li>
<li>Sai em um match ou com magia.</li>
<li>Onda própria a partir da fase 9: primeiro aos 60 s, depois de 60 até 40 s. Vem 1 por onda; da fase 13 em diante, de 1 a 3.</li></ul></div></div>
<h2>Escolha 1: o esmagamento</h2><p>As três lado a lado, em câmera lenta. O jogo usa a A enquanto você não escolher.</p>
{vid("esmagamento_comparativo_lento", "A, B e C ao mesmo tempo")}
<div class="three">"""
for k, n, d in CRUSH:
    h += f'<section><h3><b>{k}</b>{n}</h3><p>{d}</p>{vid("esmagamento_" + k, "Velocidade real")}</section>'
h += '</div><h2>Escolha 2: o som</h2><p>Aperte o play em cada um: primeiro a onda caindo, depois o esmagamento. O bloco fica mudo no jogo até você escolher.</p><div class="three">'
for k, n, d in SOUND:
    h += f'<section><h3><b>{k}</b>{n}</h3><p>{d}</p>{vid("som_" + k, "Vídeo com som", False)}</section>'
h += '</div><h2>Momentos do vídeo</h2><div class="five">' + "".join(img(a, b) for a, b in STILLS) + "</div>"
h += '<h2>De perto</h2><div class="two">' + img("14_repouso_zoom", "Moldura de aço e face martelada, símbolo e cor legíveis") + img("13_banner", "Anúncio em chapa martelada, na cor do bloco") \
    + img("11_carta_zoom", "Aviso com a bigorna, a quantidade e os segundos") + img("12_carta_urgente", "Nos últimos 3 s o contador fica dourado") + "</div>"
B = "../bloco-metal-3-opcoes-2026-12-21/img/"
h += '<h2>O visual que você aprovou no Blender</h2><div class="two">' + img("metal_D_row", "Mix D, em fila", B) + img("metal_D_close", "Mix D, de perto", B) + "</div></main></body></html>"
(OUT / "index.html").write_text(h, encoding="utf-8")
print("WROTE", OUT / "index.html")
