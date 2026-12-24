"""Review page of the five pause screens (prototypes/pausa), filmed in the real game."""
from pathlib import Path

OUT = Path(__file__).resolve().parents[2] / "docs" / "art-previews" / "pausa-5-opcoes-2026-12-24"
V = "?v=2"
CSS = """@font-face{font-family:Bar;src:url(../auditoria-comercial-2026-12-21/fonts/BarlowCondensed_700Bold.ttf)}
*{box-sizing:border-box}body{margin:0;background:#efe3d3;color:#2c1a22;font:17px/1.55 Georgia,serif}
main{max-width:1240px;margin:auto;padding:44px 28px 80px}h1{font-size:clamp(32px,4.4vw,50px);line-height:1.08;margin:0 0 14px;font-weight:600}
h2{font-size:31px;line-height:1.15;margin:68px 0 16px;padding-top:22px;border-top:3px solid #6a3a4e;font-weight:600}
h2 b{font:700 30px/1 Bar,sans-serif;color:#fff;background:#6a3a4e;padding:2px 13px 4px;margin-right:12px}
p{margin:0 0 14px;max-width:68ch}figure{margin:0}a{color:#8f3f24}video,img{display:block;width:100%;background:#1b1016}
figcaption{font-size:14px;line-height:1.4;margin-top:7px;color:#6a4a55}.lead{font-size:20px;line-height:1.5}
.o{display:grid;grid-template-columns:repeat(2,minmax(0,320px)) minmax(0,1fr);gap:28px;align-items:start}
dl{margin:0}dt{font:700 20px/1.2 Bar,sans-serif;margin-top:15px;color:#6a3a4e}dt:first-child{margin-top:0}dd{margin:2px 0 0;max-width:52ch}
.strip{display:grid;grid-template-columns:repeat(5,1fr);gap:12px;margin-top:22px;align-items:start}
.t{display:grid;grid-template-columns:minmax(0,320px) 1fr;gap:28px;align-items:start}
code{font:15px/1.4 Consolas,monospace;background:#e2d2bf;padding:1px 6px}
@media(max-width:900px){.o{grid-template-columns:1fr 1fr}.o dl{grid-column:1/-1}}
@media(max-width:560px){main{padding:28px 16px 60px}.o{gap:12px}.strip{grid-template-columns:repeat(2,1fr)}.t{grid-template-columns:1fr}}"""

OPTIONS = [
    ("Gravura", "gravura",
     "Uma máquina de riscar passa pela tela e troca as cores por linhas. O jogo recua para dentro da moldura e as palavras são gravadas embaixo.",
     "O rio ondula em linhas e um bando de íbis cruza o céu. O número da prancha é o da sua fase: na fase III, Pl. III.",
     "Uma aguada de cor se espalha pela linha, a partir do dedo.",
     "A cor volta de onde você tocou e o jogo sai da moldura.",
     "É a mais calma: letra escura sobre papel claro, como hoje. Do tabuleiro, só o topo da pilha aparece.",
     'As pranchas da <i>Description de l’Égypte</i>, gravadas com a <a href="https://lindahall.org/experience/digital-exhibitions/napoleon-and-the-scientific-expedition-to-egypt/12-conte-s-engraving-machine">máquina de linhas paralelas de Conté</a>, e os <a href="https://www.lindahall.org/experience/digital-exhibitions/napoleon-and-the-scientific-expedition-to-egypt/08-savigny-and-the-sacred-ibis/">íbis que Savigny desenhou para ela</a>.'),
    ("Cheia", "cheia",
     "O Nilo sobe e cobre o poço. As palavras se juntam em traços de luz, como o ×N da sequência.",
     "Tilápias passam por trás das palavras, bolhas saem das pedras e a luz balança.",
     "A água ondula em volta do dedo e os peixes fogem dele.",
     "A água escorre e as pedras reaparecem.",
     "Pontos, fase e retrato continuam à mostra. O tabuleiro também, borrado: dá para planejar com o jogo parado. É a que tem menos contraste nas letras durante o dia, 6,8:1. Na de hoje são 12:1.",
     'Os peixes do <a href="https://www.britishmuseum.org/collection/image/237577001">jardim de Nebamun</a>, no Museu Britânico, e o Reflexo que você já aprovou.'),
    ("Tinta", "tinta",
     "Uma gota cai no botão de pausa, cresce e empurra o jogo. Um pente transforma o resto em papel marmorizado.",
     "As cores são as do seu tabuleiro, então cada pausa sai diferente. A margem não para de se mexer.",
     "Nas palavras, abre-se uma fita de cor. Na margem, o dedo arrasta a tinta.",
     "Tudo se desfaz ao contrário e o jogo se recompõe, pedra por pedra.",
     "É a mais psicodélica e esconde o tabuleiro. Lembra o loading Pente de tinta: pode soar como família ou como repetição.",
     'A <a href="https://people.csail.mit.edu/jaffer/Marbling">matemática da marmorização</a>, em que cada traço do pente pode ser desfeito.'),
    ("Relógio de sol", "relogio",
     "Uma laje sobe, o sol corre de um lado ao outro e a sombra do pino vai desenhando as horas.",
     "A sombra balança devagar e nuvens passam pela pedra.",
     "Você arrasta a sombra pelas horas, e a luz do poço muda de lado junto com ela.",
     "A sombra encolhe e a laje desce.",
     "As escolhas abrem em leque, perto do polegar. É a que mais pede para aprender. O alto do poço continua à vista.",
     'O <a href="https://phys.org/news/2013-03-world-oldest-sun-dial-dug.pdf">relógio de sol achado no Vale dos Reis</a> em 2013: um caco de calcário com um semicírculo em tinta preta.'),
    ("Lacre", "lacre",
     "As portas de um santuário se fecham, o ferrolho corre, a corda se amarra e o selo é carimbado.",
     "Uma lamparina passeia pelo ouro e as pontas da corda balançam.",
     "O ouro acende em volta do dedo. Em Continuar, o selo começa a trincar.",
     "O selo racha, a corda se solta e o escaravelho se parte ao meio junto com as portas.",
     "É a mais longa para abrir: cerca de 1,4 s até o selo. Esconde o tabuleiro inteiro.",
     'As portas dos santuários de Tutancâmon: <a href="https://kottke.org/15/03/tutankhamuns-unbroken-rope-seal">a corda com o selo intacto</a>, os <a href="https://tutankhamun.griffith.ox.ac.uk/scientific-notes/taa-i324-first-outermost-sepulchral-shrine/taa-i3244">ferrolhos de ébano</a> e o <a href="https://egypt-museum.com/winged-scarab-pectoral-of-tutankhamun/">peitoral do escaravelho alado</a>.'),
]


def vid(n: str, poster: str, cap: str, extra: str = "") -> str:
    return (f'<figure><video src="video/{n}.mp4{V}" poster="img/{poster}.jpg{V}" controls playsinline {extra} preload="metadata"></video>'
            f"<figcaption>{cap}</figcaption></figure>")


def img(n: str, cap: str) -> str:
    return (f'<figure><a href="img/{n}.jpg{V}" target="_blank"><img src="img/{n}.jpg{V}" alt="{cap}" loading="lazy"></a>'
            f"<figcaption>{cap}</figcaption></figure>")


h = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: cinco pausas</title><style>{CSS}</style></head><body><main><h1>Cinco telas de pausa</h1>
<p class="lead">Cada uma tem material, movimento e jeito de escolher próprios. São protótipos filmados dentro da partida, com o som de hoje. Nada disso entrou no jogo.</p>
{vid("lado_a_lado", "lado_a_lado", "A de hoje e as cinco, na mesma partida: abrir e continuar. O círculo branco é o dedo.", "muted loop autoplay")}"""
for i, (name, key, opens, rest, finger, back, weigh, ref) in enumerate(OPTIONS, 1):
    h += f"""<h2><b>{i}</b>{name}</h2><div class="o">{vid(f"{i}_{key}", f"{i}_dia", "Infinito, fase III, com Rá")}{vid(f"{i}_noite", f"{i}_noite", "Jornada, à noite, com Anúbis: objetivo e estrelas")}
<dl><dt>Como abre</dt><dd>{opens}</dd><dt>Parada</dt><dd>{rest}</dd><dt>O dedo</dt><dd>{finger}</dd><dt>Como volta</dt><dd>{back}</dd><dt>O que pesar</dt><dd>{weigh}</dd><dt>De onde veio</dt><dd>{ref}</dd></dl></div>
<div class="strip">{img(f"{i}_dia", "Parada")}{img(f"{i}_toque", "Dedo numa opção")}{img(f"{i}_evento", "Dia de boss, com três regras")}{img(f"{i}_en", "Em inglês")}{img(f"{i}_alto", "Celular 20:9")}</div>"""
h += f"""<h2>A pausa de hoje, para comparar</h2><div class="t">{vid("0_hoje", "0_hoje", "A folha cai pronta e cobre o tabuleiro")}
<div><p>As cinco têm as mesmas palavras e os mesmos botões de hoje, inclusive objetivo, estrelas, tentativas e regras do dia.</p>
<p>Hoje o jogo volta a andar no mesmo instante do toque. Nas cinco ele espera a saída acabar, de 0,7 a 1 segundo, e você revê o tabuleiro antes.</p>
<p>Um toque em Continuar durante a abertura fica guardado e vale assim que a palavra aparece. Com o ajuste de menos movimento, as cinco só esmaecem.</p>
<p>Poderes e Ajustes ainda abrem as telas atuais. Elas seguem a opção escolhida depois da sua decisão.</p>
<p>Para testar com a mão, abra <code>prototypes/pausa/EXPERIMENTAR.bat</code>. As teclas de 1 a 5 trocam a opção e a 0 volta para a de hoje. O seu progresso não é usado.</p></div></div></main></body></html>"""
OUT.mkdir(parents=True, exist_ok=True)
(OUT / "index.html").write_text(h, encoding="utf-8")
print("WROTE", OUT / "index.html")
