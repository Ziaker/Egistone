"""Review page of the four other clocks for the sequence (prototypes/linha-tempo), next to the line of today."""
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "docs" / "art-previews" / "linha-tempo-2026-12-22"
V = "?v=3"
CSS = """@font-face{font-family:Bar;src:url(../auditoria-comercial-2026-12-21/fonts/BarlowCondensed_700Bold.ttf)}
*{box-sizing:border-box}body{margin:0;background:#f1e7d6;color:#33222b;font:17px/1.55 Georgia,serif}
main{max-width:1240px;margin:auto;padding:44px 28px 80px}h1{font-size:clamp(32px,4.4vw,50px);line-height:1.08;margin:0 0 14px;font-weight:600}
h2{font-size:30px;line-height:1.15;margin:64px 0 14px;padding-top:22px;border-top:3px solid #8f3f24;font-weight:600}
h2 b{font:700 30px/1 Bar,sans-serif;color:#fff;background:#8f3f24;padding:2px 13px 4px;margin-right:12px}
p{margin:0 0 14px;max-width:68ch}figure{margin:0}a{color:#8f3f24}video,img{display:block;width:100%;background:#1c1420}
figcaption{font-size:14px;line-height:1.4;margin-top:7px;color:#6d4c40}.lead{font-size:20px;line-height:1.5}
.o{display:grid;grid-template-columns:repeat(2,minmax(0,300px)) minmax(0,1fr);gap:26px;align-items:start}
dl{margin:0}dt{font:700 20px/1.2 Bar,sans-serif;margin-top:14px}dt:first-child{margin-top:0}dd{margin:2px 0 0;max-width:52ch}
.strip{display:grid;grid-template-columns:repeat(5,1fr);gap:12px;margin-top:22px;align-items:start}
.g{display:grid;grid-template-columns:repeat(3,minmax(0,300px));gap:26px}
@media(max-width:900px){.o{grid-template-columns:1fr 1fr}.o dl{grid-column:1/-1}}
@media(max-width:560px){main{padding:28px 16px 60px}.g{grid-template-columns:1fr}.o{gap:12px}.strip{grid-template-columns:repeat(2,1fr)}}"""

OPTIONS = [
    ("Reflexo", "O sol escreve o ×N no rio. A luz recua para a outra margem e, quando some, a sequência acabou.",
     "A luz volta a cobrir o número inteiro.",
     "Troca o carimbo ×N pequeno pelo número grande. Quando a pilha sobe, o número sobe e diminui para não ficar atrás das pedras.",
     'O rastro do sol na água: <a href="https://psl.noaa.gov/outreach/education/science/glitter">NOAA</a>.'),
    ("Pavio", "Dois pavios de linho nas paredes do poço. As chamas descem até a areia.",
     "Os pavios voltam inteiros e um brilho corre por eles.",
     "É a maior medida das quatro: vai do alto do poço até embaixo. Fica colada nas cartas de magia.",
     'A administração das tumbas reais controlava o gasto de pavios: <a href="https://mqtrinh.github.io/other/egyptian/deir-el-medina/janssen_accountancy-at-deir-el-medina.pdf">Janssen, 2005</a>.'),
    ("Tinta", "O retrato do deus é o relógio. A cor escorre e deixa só o desenho a tinta, em meio-tom.",
     "A cor inunda o retrato de novo.",
     "Não ocupa lugar novo na tela e fica junto da linha de hoje, longe das pedras. As reações do deus continuam aparecendo.",
     'A cor que volta ao mundo em Okami: <a href="https://www.pcgamer.com/why-i-love-restoring-nature-in-okami">PC Gamer</a>.'),
    ("Contorno de ouro", "Uma borda de ouro derretido em volta da pilha. Ela queima das paredes para o meio.",
     "O ouro cobre a pilha inteira e engrossa por um instante.",
     "Fica onde o jogador já está olhando. Também passa pelas frestas entre as pedras, então é a que mais mexe com o tabuleiro.",
     "Ideia minha, sem referência externa."),
]


def vid(n: str, cap: str, extra: str = "muted loop autoplay") -> str:
    return (f'<figure><video src="video/{n}.mp4{V}" poster="img/{n}.jpg{V}" controls playsinline {extra} preload="metadata"></video>'
            f"<figcaption>{cap}</figcaption></figure>")


def img(n: str, cap: str) -> str:
    return (f'<figure><a href="img/{n}.jpg" target="_blank"><img src="img/{n}.jpg{V}" alt="{cap}"></a>'
            f"<figcaption>{cap}</figcaption></figure>")


h = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: o tempo da sequência</title><style>{CSS}</style></head><body><main><h1>O tempo da sequência</h1>
<p class="lead">Quatro jeitos de mostrar quanto tempo falta para a próxima combinação, cada um num lugar diferente da tela. Você escolheu o Reflexo, e ele já está no jogo.</p>
<h2>O Reflexo no jogo</h2><div class="g">{vid("jogo-dia", "Fase I, com Rá")}{vid("jogo-noite", "Fase VII, com Anúbis")}{vid("jogo-luta", "Luta contra Anúbis: o número fica embaixo dos ícones e das faixas")}</div>
<p style="margin-top:18px">A linha e o carimbo ×N do retrato saíram. As pedras que caem do céu passam na frente do número sem empurrá-lo. O visual no jogo aguarda o seu julgamento.</p>
<h2>As quatro opções</h2>
<p>É a mesma partida nas cinco versões, com um robô jogando. Aos 5 segundos uma magia é mirada: o tempo para, como você pediu, e depois volta a correr. No fim do tempo as quatro ficam vermelhas e pulsam. Só para filmar, desliguei as escolhas de relíquia e de magia.</p>
{vid("lado-a-lado", "Hoje, 1, 2, 3 e 4 ao mesmo tempo. Fase I, com som.", "")}"""
for i, (name, what, refill, note, ref) in enumerate(OPTIONS, 1):
    h += f"""<h2><b>{i}</b>{name}</h2><div class="o">{vid(f"op{i}-dia", "Fase I, com Rá")}{vid(f"op{i}-noite", "Fase VII, com Anúbis")}
<dl><dt>Como marca o tempo</dt><dd>{what}</dd><dt>Quando você combina</dt><dd>{refill}</dd><dt>O que pesar</dt><dd>{note}</dd><dt>De onde veio</dt><dd>{ref}</dd></dl></div>
<div class="strip">{img(f"op{i}-cheio", "Tempo quase cheio")}{img(f"op{i}-meio", "60%")}{img(f"op{i}-acabando", "20%, acabando")}{img(f"op{i}-pilha", "Pilha alta")}{img(f"op{i}-alta", "Celular 20:9")}</div>"""
h += f"""<h2>Hoje, para comparar</h2><div class="o">{vid("op0-dia", "Fase I, com Rá")}{vid("op0-noite", "Fase VII, com Anúbis")}
<dl><dt>A linha</dt><dd>Um traço fino embaixo do retrato. À noite ele some no fundo.</dd></dl></div></main></body></html>"""
(OUT / "index.html").write_text(h, encoding="utf-8")
print("WROTE", OUT / "index.html")
