"""Review page of the screen transitions: four prototypes, the photographs with their sources, the freeze measured before and
after, the flash check and the research. Reads the curiosities from prototypes/transicoes/facts.json and the measures from
measures.json next to the page."""
import json
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
OUT = ROOT / "docs" / "art-previews" / "transicoes-2026-12-22"
F = json.loads((ROOT / "prototypes" / "transicoes" / "facts.json").read_text(encoding="utf-8"))
M = json.loads((OUT / "measures.json").read_text(encoding="utf-8"))
V = "?v=1"
CSS = """@font-face{font-family:Bar;src:url(../auditoria-comercial-2026-12-21/fonts/BarlowCondensed_700Bold.ttf)}
*{box-sizing:border-box}body{margin:0;background:#f1e7d6;color:#33222b;font:17px/1.55 Georgia,serif}
main{max-width:1240px;margin:auto;padding:44px 28px 80px}h1{font-size:clamp(32px,4.4vw,50px);line-height:1.08;margin:0 0 14px;font-weight:600}
h2{font-size:30px;line-height:1.15;margin:72px 0 10px;padding-top:22px;border-top:3px solid #8f3f24;font-weight:600}
h2 b{font:700 30px/1 Bar,sans-serif;color:#fff;background:#8f3f24;padding:2px 13px 4px;margin-right:12px}
h3{font:700 23px/1.2 Bar,sans-serif;margin:0 0 4px}p{margin:0 0 14px;max-width:68ch}figure{margin:0}a{color:#8f3f24}
figcaption{font-size:14px;line-height:1.4;margin-top:7px;color:#6d4c40}video,img{display:block;width:100%;background:#1c1420}
.lead{font-size:20px;line-height:1.5}.t{display:grid;grid-template-columns:minmax(0,400px) minmax(0,1fr);gap:34px;margin-top:20px;align-items:start}
dl{margin:0 0 20px}dt{font:700 20px/1.2 Bar,sans-serif;margin-top:12px}dd{margin:2px 0 0;max-width:60ch}
.strip{display:grid;grid-template-columns:repeat(5,1fr);gap:7px}.pair{display:grid;grid-template-columns:repeat(2,minmax(0,232px));gap:18px;margin-top:20px}
.facts{display:grid;grid-template-columns:repeat(3,1fr);gap:30px 26px;margin-top:24px}.facts .ph{height:230px;background:#22303c;display:flex;align-items:center;justify-content:center}
.facts img{width:auto;max-width:100%;max-height:230px;background:none}.facts p{font-size:16px;margin:4px 0 6px}.facts small{font-size:14px;color:#6d4c40;display:block;line-height:1.45}
.k{font:700 15px/1.3 Bar,sans-serif;letter-spacing:.09em;text-transform:uppercase;color:#8f3f24;margin-top:12px}
.bar{display:grid;grid-template-columns:170px 1fr;gap:14px;align-items:center;margin:10px 0;max-width:860px}.bar span{font-size:16px}
.bar i{display:flex;align-items:center;gap:10px;font-style:normal}.bar i::before{content:"";height:22px;width:var(--w);background:var(--c);border-radius:0 4px 4px 0;flex:none}
table{border-collapse:collapse;width:100%;margin-top:14px;font-size:16px}th{font:700 18px/1.2 Bar,sans-serif;text-align:left}th,td{padding:9px 14px 9px 0;border-bottom:1px solid #cfbda3;vertical-align:top}
td.n{font-variant-numeric:tabular-nums;white-space:nowrap}ol.q{padding-left:26px;margin:16px 0 0}ol.q li{margin-bottom:16px;max-width:70ch}ol.q b{display:block}
.scroll{overflow-x:auto}@media(max-width:900px){.t{grid-template-columns:1fr}.facts{grid-template-columns:1fr 1fr}}
@media(max-width:560px){main{padding:28px 16px 60px}.facts{grid-template-columns:1fr}.bar{grid-template-columns:1fr;gap:2px}.strip{grid-template-columns:repeat(3,1fr)}}"""


def vid(n, cap, auto=True, poster=""):
    a = "muted autoplay loop" if auto else "muted"
    return (f'<figure><video src="video/{n}.mp4{V}" poster="img/{poster or n}.jpg{V}" controls playsinline {a} preload="metadata"></video>'
            f'<figcaption>{cap}</figcaption></figure>')


T = [
    ("areia", "grains", "Canto da areia", [
        ("Troca", "O toque solta uma onda e a tela vira areia. Ela corre para as linhas paradas de uma placa que vibra, como nas figuras que Chladni publicou em 1787."),
        ("Foto e curiosidade", "Os mesmos grãos voam e montam a foto ponto a ponto, do pé para cima. Uma mão varre o resto e abre o lugar do texto."),
        ("Carregamento", "Uma linha de pontos acende."),
        ("Saída", "A foto se desfaz, e a areia dela vira o próximo painel. Na partida, o Vento do Nilo sopra tudo.")]),
    ("travessia", "desert", "Travessia", [
        ("Troca", "O painel tomba, vira chão e a areia o engole. A câmera voa sobre dunas riscadas a caneta."),
        ("Foto e curiosidade", "Ela para diante de um monumento de verdade, que sobe com a areia escorrendo. O texto é escrito numa duna lisa."),
        ("Carregamento", "O sol nasce atrás do monumento. Com Anúbis, é a lua."),
        ("Saída", "O monumento afunda e o próximo painel se levanta do chão.")]),
    ("tinta", "marble", "Pente de tinta", [
        ("Troca", "O painel vira tinta boiando na água e um pente a puxa em plumas, como no ebru, o papel marmorizado turco."),
        ("Foto e curiosidade", "Gotas caem uma dentro da outra e a foto surge no meio delas. Ela chega em plumas e é penteada até ficar nítida. O texto vem numa etiqueta de livro antigo."),
        ("Carregamento", "Uma agulha puxa uma pétala por vez. Quando a flor se completa, carregou."),
        ("Saída", "O pente desfaz tudo, e das plumas sai o próximo painel.")]),
    ("sois", "suns", "Mil sóis", [
        ("Troca", "Os pontos da tela formam um girassol que nasce no seu dedo. De perto, cada ponto é um sol gravado. Atrás deles, o painel antigo vira uma gravura feita com uma linha só."),
        ("Foto e curiosidade", "Um deles sobe e se abre com a foto dentro. Outro se estica e vira o cartucho do texto."),
        ("Carregamento", "Os 36 raios acendem um a um e a barra do cartucho enche."),
        ("Saída", "A foto dá lugar ao próximo painel, e o anel do sol cresce até sair da tela.")]),
]
h = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: transições e carregamento</title><style>{CSS}</style></head><body><main><h1>Transições e carregamento</h1>
<p class="lead">Quatro jeitos de trocar de tela, feitos do zero. Enquanto a partida carrega, cada um mostra do seu jeito uma foto real do Egito, com uma curiosidade e a fonte. Nada disso está no jogo: aguardo a sua escolha.</p>
<p>No vídeo grande o jogo abre, vai até a Jornada, volta, abre Deuses e entra na partida com Rá. A espera foi esticada para dar tempo de ler. As trocas entre painéis do menu duram cerca de 1 segundo, então ali não há foto.</p>"""
for i, (n, k, name, rows) in enumerate(T, 1):
    st = "".join(f'<a href="img/{n}-{j}.jpg" target="_blank"><img src="img/{n}-{j}.jpg{V}" alt="{name}, momento {j}" loading="lazy"></a>' for j in range(1, 6))
    h += f'<h2><b>{i}</b>{name}</h2><div class="t">{vid(n + "-ra", "Abertura, menu e entrada na partida com Rá")}<div><dl>'
    h += "".join(f"<dt>{a}</dt><dd>{b}</dd>" for a, b in rows)
    h += f'</dl><div class="strip">{st}</div><div class="pair">{vid(n + "-anubis", "Entrada na partida com Anúbis")}{vid(n + "-menu", "Só as trocas entre painéis")}</div></div></div>'

h += """<h2>As 12 curiosidades</h2><p>Três por transição: abertura do jogo, partida com Rá e partida com Anúbis. As fotos são de domínio público. Eu só recortei, tirei o fundo e ajustei o contraste; na da NASA, tirei também a névoa da atmosfera.</p><div class="facts">"""
for n, k, name, _ in T:
    for j, fid in enumerate(F["cast"][k]):
        f = F["all"][fid]
        kick, tit, body, ph, src = f["pt"]
        h += (f'<figure><div class="ph"><img src="img/foto-{fid}.webp{V}" alt="{kick}" loading="lazy"></div><div class="k">{kick}</div><h3>{tit}</h3><p>{body}</p>'
              f'<small><a href="{f["photo_url"]}" target="_blank" rel="noopener">{ph}</a><br><a href="{f["url"]}" target="_blank" rel="noopener">{src}</a><br>{name}, {("abertura", "Rá", "Anúbis")[j]}</small></figure>')
b = M["load"]
mx = b["today_ms"]
h += f"""</div><h2>Carregamento: a tela não trava mais</h2>
<p>Hoje o jogo monta a partida inteira de uma vez, e a tela congela. No protótipo, os arquivos vêm em segundo plano enquanto o menu está aberto e a partida é montada um pedaço por quadro, atrás da transição.</p>
<h3>Maior pausa da tela ao entrar na primeira partida</h3>
<div class="bar"><span>Hoje</span><i style="--w:calc((100% - 90px)*1);--c:#8f3f24">{mx / 1000:.1f} s</i></div>
<div class="bar"><span>Protótipo</span><i style="--w:calc((100% - 90px)*{b["new_ms"] / mx:.4f});--c:#8f3f24">{b["new_ms"] / 1000:.2f} s</i></div>
<p style="margin-top:14px">{b["note"]}</p>
<h2>Luz e movimento</h2><p>{M["flash_note"]}</p><div class="scroll"><table><tr><th>Transição</th><th>Pior instante, com Rá</th><th>Pior instante, com Anúbis</th><th>Custo na placa de vídeo</th></tr>"""
for n, k, name, _ in T:
    h += f'<tr><td>{name}</td><td class="n">{M["flash"][k][0]:.0f}% da tela</td><td class="n">{M["flash"][k][1]:.0f}% da tela</td><td>{M["gpu"][k]}</td></tr>'
h += f"""</table></div><p style="margin-top:16px">{M["gpu_note"]}</p><div class="pair" style="grid-template-columns:repeat(2,minmax(0,300px))">{vid("calma", "Com “reduzir movimento” ligado nos ajustes: a mesma foto e o mesmo texto, só esmaecendo")}{vid("hoje", "O jogo como está hoje, com os mesmos toques")}</div>
<h2>Pesquisa: de onde veio cada ideia</h2><div class="scroll"><table><tr><th>O que procurei</th><th>O que virou</th><th>Fontes</th></tr>"""
R = [
    ("Areia que desenha sozinha", "A placa que vibra da 1. Bagnold, da curiosidade das dunas, estudou a areia que canta.", [("Chladni, 1787", "https://publicdomainreview.org/collection/chladni-figures-1787/"), ("Dunas que cantam", "https://www.scientificamerican.com/article/what-are-quotbooming-sand/"), ("Kseniya Simonova", "https://www.shortoftheweek.com/2010/06/01/kseniya-simonova/")]),
    ("Hachura que dá volume", "As linhas da 2 escondem o que está atrás e engrossam na sombra. O fundo da 4 é uma linha só em espiral, como na gravura de Mellan.", [("Real-Time Hatching", "https://gfx.cs.princeton.edu/proj/hatching"), ("Mellan, uma linha só", "https://publicdomainreview.org/collection/mellan-sudarium-of-saint-veronica"), ("Pulsar de Harold Craft", "https://www.scientificamerican.com/blog/sa-visual/pop-culture-pulsar-origin-story-of-joy-division-s-unknown-pleasures-album-cover-video/"), ("Estilo Moebius em shader", "https://blog.maximeheckel.com/posts/moebius-style-post-processing")]),
    ("Psicodelia com técnica de verdade", "O pente, as gotas e a agulha da 3 seguem a matemática do papel marmorizado. As cores vibram como nos cartazes de Moscoso.", [("Ebru, UNESCO", "https://ich.unesco.org/en/RL/ebru-turkish-art-of-marbling-00644"), ("Hatip ebru", "https://istanbultarihi.ist/631-ebru-in-istanbul"), ("Mathematical Marbling", "https://people.csail.mit.edu/jaffer/Marbling/Mathematics"), ("Victor Moscoso", "https://www.cooperhewitt.org/2013/01/29/good-vibrations/"), ("Fundos do EarthBound", "https://github.com/pk-hack/CoilSnake/wiki/Battle-Backgrounds")]),
    ("Halftone que vira forma", "Os pontos da 4 seguem o ângulo do girassol, e de perto são o sinal egípcio do sol. A luz é ponto e a sombra é traço, como nos primeiros testes de Hi-Fi Rush.", [("Espiral de Vogel", "https://mathworld.wolfram.com/VogelSpiral.html"), ("Hieróglifo do sol", "https://en.wikipedia.org/wiki/Sun_(hieroglyph)"), ("Hi-Fi Rush, CGWORLD", "https://cgworld.jp/article/202306-hifirush02.html"), ("Hi-Fi Rush, GDC", "https://gdcvault.com/play/1034330/3D-Toon-Rendering-in-Hi")]),
    ("Espera que parece mais curta", "Pausa perto do fim irrita, e barra com movimento por dentro pareceu 11% mais rápida. Aqui quem mostra o carregamento é a própria figura: pontos, sol, pétalas ou raios.", [("Harrison, 2007", "https://chrisharrison.net/index.php/Research/ProgressBars"), ("Harrison, 2010", "https://chrisharrison.net/index.php/Research/ProgressBars2"), ("Nielsen: tempos de resposta", "https://www.nngroup.com/articles/website-response-times/")]),
    ("Luz segura", "Limite da recomendação para TV: no máximo 25% da tela piscando mais de 3 vezes por segundo.", [("ITU-R BT.1702-3", "https://www.itu.int/dms_pubrec/itu-r/rec/bt/R-REC-BT.1702-3-202311-I!!PDF-E.pdf")]),
    ("Carregar sem travar", "Arquivos em segundo plano e montagem em pedaços.", [("Godot, carregamento", "https://docs.godotengine.org/en/stable/tutorials/io/background_loading.html"), ("Godot, shaders", "https://docs.godotengine.org/en/latest/tutorials/performance/pipeline_compilations.html")]),
]
for a, c, ls in R:
    h += f'<tr><td>{a}</td><td>{c}</td><td>{"<br>".join(f"""<a href="{u}" target="_blank" rel="noopener">{x}</a>""" for x, u in ls)}</td></tr>'
h += """</table></div><h2>Preciso da sua decisão</h2><ol class="q">
<li><b>Qual das quatro entra no jogo?</b>Se quiser misturar, diga qual vai em cada lugar: abertura, trocas do menu e entrada na partida.</li>
<li><b>Duração mínima do loading de compilação de shaders:</b> você pediu uns 6 a 10 s para dar tempo de ler tudo. Prefere fixar em 6 s, 8 s ou 10 s, e em quais transições essa trava mínima vale?</li>
<li><b>Tempo mínimo da curiosidade:</b> você pediu no mínimo 5 s visível. Depois dos 5 s, ela sai sozinha quando carregar, segura enquanto o dedo estiver na tela, ou só sai com toque?</li>
<li><b>As 12 fotos/curiosidades do protótipo e os 45 itens de <code>docs/curiosidades-egito.md</code>:</b> as 12 fotos ficam como estão? Como prefere usar os 45 itens da conversa lateral (com rótulos <i>Curiosidade</i> e <i>Cotidiano</i>)?</li>
<li><b>As curiosidades já vistas ficam guardadas em algum lugar para reler?</b></li>
<li><b>As transições terão som?</b></li></ol></main></body></html>"""
(OUT / "index.html").write_text(h, encoding="utf-8")
print("WROTE", OUT / "index.html", len(h))
