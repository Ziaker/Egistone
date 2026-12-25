"""Review page of the pause of the game (scripts/ui/pause_*.gd): Gravura, and Tinta with the loading Pente de tinta. Cheia is kept at the end."""
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "docs" / "art-previews" / "pausa-2026-12-24"
V = "?v=2"
CSS = """@font-face{font-family:Bar;src:url(../auditoria-comercial-2026-12-21/fonts/BarlowCondensed_700Bold.ttf)}
*{box-sizing:border-box}body{margin:0;background:#efe3d3;color:#2c1a22;font:17px/1.55 Georgia,serif}
main{max-width:1240px;margin:auto;padding:44px 28px 80px}h1{font-size:clamp(32px,4.4vw,50px);line-height:1.08;margin:0 0 14px;font-weight:600}
h2{font-size:31px;line-height:1.15;margin:68px 0 16px;padding-top:22px;border-top:3px solid #6a3a4e;font-weight:600}
p{margin:0 0 14px;max-width:68ch}figure{margin:0}a{color:#8f3f24}video,img{display:block;width:100%;background:#1b1016}
figcaption{font-size:14px;line-height:1.4;margin-top:7px;color:#6a4a55}.lead{font-size:20px;line-height:1.5}
.o{display:grid;grid-template-columns:repeat(2,minmax(0,320px)) minmax(0,1fr);gap:28px;align-items:start}
dl{margin:0}dt{font:700 20px/1.2 Bar,sans-serif;margin-top:15px;color:#6a3a4e}dt:first-child{margin-top:0}dd{margin:2px 0 0;max-width:52ch}
.strip{display:grid;grid-template-columns:repeat(5,1fr);gap:12px;margin-top:22px;align-items:start}
li{margin:0 0 6px;max-width:66ch}ul{margin:0 0 14px;padding-left:20px}
code{font:15px/1.4 Consolas,monospace;background:#e2d2bf;padding:1px 6px}
@media(max-width:900px){.o{grid-template-columns:1fr 1fr}.o dl{grid-column:1/-1}}
@media(max-width:560px){main{padding:28px 16px 60px}.o{gap:12px}.strip{grid-template-columns:repeat(2,1fr)}}"""

LOOKS = [
    ("Gravura", "gravura", "A pausa do jogo.",
     [("Como abre", "Uma máquina de riscar passa pela tela e troca as cores por linhas. O jogo recua para dentro da moldura e as palavras são gravadas embaixo."),
      ("Parada", "O rio ondula em linhas e um bando de íbis cruza o céu. Os pontos e a fase ficam nos cantos; numa fase da Jornada, o canto direito repete o cartão do objetivo."),
      ("Poderes", "A imagem encolhe até virar uma faixa e o texto é gravado embaixo. Cada magia é uma figura numerada, com o disco pintado à mão."),
      ("Ajustes", "Os volumes são réguas de côvado, com os dedos divididos em partes cada vez menores, como nas réguas do Egito. A escolha ligada leva a aguada de cor."),
      ("Como volta", "A cor volta de onde você tocou e o jogo sai da moldura em 0,74 segundo."),
      ("De onde veio", 'As pranchas da <i>Description de l’Égypte</i>, gravadas com a <a href="https://lindahall.org/experience/digital-exhibitions/napoleon-and-the-scientific-expedition-to-egypt/12-conte-s-engraving-machine">máquina de linhas paralelas de Conté</a>, os <a href="https://www.lindahall.org/experience/digital-exhibitions/napoleon-and-the-scientific-expedition-to-egypt/08-savigny-and-the-sacred-ibis/">íbis de Savigny</a> e o <a href="https://web.ujaen.es/investiga/egiptologia/journalarchitecture/downloads/JAEA1_Monnier_Petit_Tardy.pdf">côvado real</a>.')]),
    ("Tinta", "tinta", "O extra do loading Pente de tinta: com ele equipado no Altar, a pausa é esta.",
     [("Como abre", "Uma gota cai no botão de pausa, cresce e empurra o jogo. Um pente transforma o resto em papel marmorizado."),
      ("Parada", "As cores são as do seu tabuleiro, então cada pausa sai diferente. A margem não para de se mexer, e o dedo arrasta a tinta dela."),
      ("Poderes", "A gota cresce até quase encher a tela e o pente arruma as letras. Cada magia fica numa gota pequena das mesmas tintas."),
      ("Ajustes", "Os volumes são fios de tinta com uma gota para arrastar. A escolha ligada ganha uma fita vermelha."),
      ("Como volta", "Tudo se desfaz ao contrário e o jogo se recompõe, pedra por pedra, em 0,98 segundo."),
      ("De onde veio", 'A <a href="https://people.csail.mit.edu/jaffer/Marbling">matemática da marmorização</a>, em que cada traço do pente pode ser desfeito.')]),
]
STILLS = [("dia", "Infinito, fase III"), ("poderes", "Poderes"), ("ajustes", "Ajustes"), ("noite", "Jornada, à noite, com Anúbis"), ("evento", "Dia de boss, com três regras"),
          ("noite_poderes", "Poderes de Anúbis"), ("en", "Em inglês"), ("texto", "Texto no maior tamanho"), ("alto", "Celular 20:9"), ("alto_poderes", "Poderes em 20:9")]


def vid(n: str, poster: str, cap: str) -> str:
    return (f'<figure><video src="{n}.mp4{V}" poster="{poster}.jpg{V}" controls playsinline preload="metadata"></video>'
            f"<figcaption>{cap}</figcaption></figure>")


def img(n: str, cap: str) -> str:
    return (f'<figure><a href="{n}.jpg{V}" target="_blank"><img src="{n}.jpg{V}" alt="{cap}" loading="lazy"></a>'
            f"<figcaption>{cap}</figcaption></figure>")


h = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: a pausa nova</title><style>{CSS}</style></head><body><main><h1>A pausa nova, no jogo</h1>
<p class="lead">Gravura é a pausa do jogo e Tinta vem junto com o loading Pente de tinta. Poderes e Ajustes são novos: nos protótipos eles ainda abriam as telas antigas.</p>
<p>O círculo branco dos vídeos é o dedo. Na segunda metade, ele aperta “Sair para o menu” e escorrega para fora: a escolha é cancelada.</p>"""
for name, key, what, parts in LOOKS:
    text = "".join(f"<dt>{a}</dt><dd>{b}</dd>" for a, b in parts)
    h += f"""<h2>{name}</h2><p>{what}</p><div class="o">{vid(f"video/1_{key}", f"img/{key}_dia", "Infinito, fase III, com Rá: abrir, Poderes, Ajustes e continuar")}{vid(f"video/2_{key}", f"img/{key}_noite", "Jornada, à noite, com Anúbis: objetivo e estrelas")}
<dl>{text}</dl></div><div class="strip">{"".join(img(f"img/{key}_{n}", c) for n, c in STILLS)}</div>"""
h += f"""<h2>Como as duas se comportam</h2><ul>
<li>O jogo só volta a andar quando a saída termina, então você revê o tabuleiro antes.</li>
<li>Um toque em Continuar durante a abertura fica guardado e vale assim que a palavra aparece. Nos outros botões ele não conta.</li>
<li>O botão voltar do celular sai de Poderes ou Ajustes para as escolhas, e das escolhas para a partida.</li>
<li>Se você sair do aplicativo no meio da volta, a partida continua pausada.</li>
<li>Com menos movimento, as duas só esmaecem e ficam paradas.</li></ul>
<h2>Cheia, guardada para depois</h2><div class="o">{vid("cheia/2_cheia", "cheia/2_dia", "O Nilo cobre o poço e as palavras são luz na água")}{vid("cheia/2_noite", "cheia/2_noite", "À noite")}
<div><p>Não está no jogo. O protótipo continua abrindo em <code>prototypes/cheia/EXPERIMENTAR.bat</code>, e o <code>LEIA.md</code> da mesma pasta explica cada ideia em separado: a água que sobe, o jogo debaixo d’água,
as palavras de luz, os anéis do dedo, os peixes que fogem, as bolhas e a água que vai embora.</p><p>Relógio de sol e Lacre foram apagados.</p></div></div>
<div class="strip">{img("cheia/2_toque", "Dedo numa opção")}{img("cheia/2_evento", "Dia de boss")}{img("cheia/2_en", "Em inglês")}{img("cheia/2_alto", "Celular 20:9")}</div></main></body></html>"""
OUT.mkdir(parents=True, exist_ok=True)
(OUT / "index.html").write_text(h, encoding="utf-8")
print("WROTE", OUT / "index.html")
