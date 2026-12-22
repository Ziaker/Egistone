"""Review page of the 2026-12-22 round: four pillar announcements, ink sounds, Anubis's menu, and what went into the game."""
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "docs" / "art-previews" / "escolhas-2026-12-22"
V = "?v=2"
CSS = """@font-face{font-family:Bar;src:url(../auditoria-comercial-2026-12-21/fonts/BarlowCondensed_700Bold.ttf)}
*{box-sizing:border-box}body{margin:0;background:#f1e7d6;color:#33222b;font:17px/1.5 Georgia,serif}
main{max-width:1240px;margin:auto;padding:44px 28px 70px}h1{font-size:clamp(30px,4vw,46px);line-height:1.1;margin:0 0 12px;font-weight:600}
h2{font-size:30px;margin:64px 0 8px;padding-top:20px;border-top:3px solid #8f3f24}h3{font:700 27px/1.15 Bar,sans-serif;margin:14px 0 6px}
h3 b{color:#fff;background:#8f3f24;padding:0 12px;margin-right:8px}p{margin:0 0 14px;max-width:70ch}figure{margin:0}
figcaption{font-size:14px;margin-top:7px;color:#75564a}video,img{display:block;width:100%;background:#1c1420}audio{width:100%;height:34px}
.two,.three,.four{display:grid;gap:26px;margin-top:22px}.two{grid-template-columns:repeat(2,minmax(0,420px))}.three{grid-template-columns:repeat(3,1fr)}.four{grid-template-columns:repeat(4,1fr);gap:20px}
.mini{display:grid;grid-template-columns:repeat(4,1fr);gap:6px;margin-top:8px}label{display:block;font-size:14px;margin-top:8px;color:#75564a}
@media(max-width:820px){.two,.three{grid-template-columns:1fr}.four{grid-template-columns:1fr 1fr}}"""


def vid(n, cap, poster="", loop=True):
    a = "muted autoplay loop" if loop else ""
    return f'<figure><video src="video/{n}.mp4{V}" poster="img/{poster or n}.jpg{V}" controls playsinline {a} preload="metadata"></video><figcaption>{cap}</figcaption></figure>'


PIL = [("rock", "Rocha", "Talhado a cinzel. O ouro escorre nos sulcos e a pedra se fecha em areia. É a opção B que você escolheu."),
       ("papiro", "Papiro", "Um pincel pinta o nome no fuste, entre faixas nas cores da própria coluna. Sai descascando em lascas de tinta."),
       ("pilone", "Pilone", "Uma porta de templo se abre em duas folhas. Dentro, o céu azul com estrelas das tumbas e o nome em ouro. Depois ela se fecha."),
       ("djed", "Djed", "Um colar de cornalina, com contas de ouro, turquesa e lápis-lazúli, gira em volta da coluna trazendo o nome.")]
AN = vid("anubis_final", "Tela inteira, com som", "", False) + vid("anubis_borda", "A borda de perto, dos 3 aos 13 s")
RA = vid("ra_final", "Tela inteira, com som. O calor sai aos 2 s.", "", False) + vid("ra_faixas", "As faixas de perto, na metade da velocidade")
h = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: rodada de 22/12</title><style>{CSS}</style></head><body><main><h1>Rodada de 22/12</h1>
<p>Tudo aqui já está no jogo. Aguardo o seu julgamento do fogo azul nas faixas do Anúbis, do calor nas faixas do Rá e dos anúncios nos pilares.</p>
<h2>Título do Anúbis: fogo azul que não apaga</h2><p>As faixas chegam inteiras, pegam fogo e o buraco para de crescer. A borda continua queimando em azul, com brasa correndo e fagulhas.</p><div class="two">{AN}</div>
<h2>Título do Rá: o calor passa pelas faixas</h2><p>A onda que sai do sol desce o céu e atravessa cada faixa: o pano esquenta, o fio de ouro acende e o ar treme.</p><div class="two">{RA}</div>
<h2>Conquista: um anúncio diferente em cada pilar</h2>
<p>Já está no jogo, no pilar que o jogador usa. Cada um tem lugar, forma, entrada e saída próprios, e nenhum cobre o tabuleiro.</p><div class="four">"""
for k, n, d in PIL:
    h += f'<section>{vid("pilar_" + k + "_perto", "De perto, velocidade real", "pilar_" + k + "_3")}<h3>{n}</h3><p>{d}</p><div class="mini">' + "".join(f'<a href="img/pilar_{k}_{i}.jpg" target="_blank"><img src="img/pilar_{k}_{i}.jpg{V}" alt="{n}, momento {i}"></a>' for i in range(1, 5)) + "</div></section>"
h += '</div><h3 style="margin-top:34px">Na tela inteira</h3><div class="four">' + "".join(vid("pilar_" + k, n) for k, n, _ in PIL) + "</div>"
h += '<h2>Já no jogo</h2><div class="two"><section>' + vid("som_A", "Tinta: anúncio Enxurrada com o kit de som A.", "", False) + '</section><section>' + vid("metal", "Metal: esmagamento C e som B, quatro vezes seguidas.", "", False) + "</section></div></main></body></html>"
(OUT / "index.html").write_text(h, encoding="utf-8")
print("WROTE", OUT / "index.html")
