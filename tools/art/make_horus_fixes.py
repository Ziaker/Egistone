"""Marked prints and correction prompts for Horus's art (creator, 2026-12-23).
Run: python tools/art/make_horus_fixes.py <folder with the unpacked package>
Out: docs/art-previews/horus-correcoes-2026-12-23/ (index.html, <art>.jpg, prompt-<art>.txt)
"""
import html
import os
import sys

from PIL import Image, ImageDraw, ImageFont

Image.MAX_IMAGE_PIXELS = None
SRC = sys.argv[1]
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "docs", "art-previews", "horus-correcoes-2026-12-23")
FONT = os.path.join(ROOT, "assets", "fonts", "nilo", "Lato_700Bold.ttf")
MARK = (0, 120, 255)
os.makedirs(OUT, exist_ok=True)

COMMON = """Você vai corrigir erros de desenho numa ilustração pronta. Envio duas imagens: (1) a arte original, que é a que deve ser corrigida, e (2) o print com os locais numerados em azul. Os retângulos e números azuis são só guia e não podem aparecer no resultado.

PERSONAGEM: Hórus, o Marionetista. Deus-falcão com penas marfim, bico cinza-violeta, olho amarelo, marca preta de falcão embaixo do olho, coroa dupla egípcia vermelha e marfim com um arame enrolado, manto roxo com borda dourada e forro vermelho, mãos marfim com garras escuras. O boneco é uma marionete de madeira de Set: vermelho, focinho longo, duas orelhas retas, membros ocre com juntas de pino redondo, cauda vermelha.

NÃO MUDE: pose, expressão, enquadramento, tamanho da imagem, cores, traço a nanquim, hachuras, textura de papel e fundo. Corrija somente os pontos numerados e deixe todo o resto idêntico. Não acrescente nada além do que as correções pedem.

REGRAS DO DESENHO (valem para todas as artes):
- Cada mão do Hórus tem quatro dedos e um polegar, cada um com uma garra cinza-violeta escura na ponta. Dedo escondido fica claramente atrás de outro.
- O bico tem parte de cima, com um gancho só, e parte de baixo separada, visível.
- O arame da coroa é vermelho do começo ao fim.
- O manto é roxo por fora, vermelho por dentro, com a borda dourada contínua.
- O boneco tem mãos de madeira sem garras, e todas as juntas são um disco redondo com pino no centro.
- Toda corda sai de um furo da cruzeta e termina amarrada em alguma coisa.
"""

A = {
    "corpo": ("Corpo inteiro", "Horus-Marionetista-Hachuras-4x.png", (0, 0, 4450, 5016), [
        ((2195, 1790, 2350, 1970), "O antebraço da mão que segura o manto nasce do nada: termina numa ponta de penas solta em cima do pano, como um braço cortado.",
         "Desenhe a abertura da manga, com borda, interior escuro e sombra cobrindo o fim do antebraço, para o braço sair de dentro do manto."),
        ((1555, 1995, 1845, 2195), "Essa mão não tem garras, os dedos estão confusos e há um caroço marfim solto entre eles.",
         "Redesenhe como um punho fechado no tecido, com dedos separados, polegar legível e garras escuras iguais às da outra mão. Remova o caroço."),
        ((435, 775, 495, 840), "Um toco marrom sem forma aparece embaixo do primeiro dedo da mão levantada.",
         "Transforme o toco num polegar completo, com garra, segurando a cruzeta."),
        ((355, 1010, 1060, 1300), "A trave da frente da cruzeta está quebrada: as duas metades têm inclinações diferentes.",
         "Redesenhe como uma barra única e reta, cruzando a de trás no centro, na mesma perspectiva."),
        ((485, 880, 725, 1065), "No centro da cruzeta há um bloco e uma tábua escura que não pertencem a nada, e os dedos não seguram.",
         "Deixe só as duas traves cruzadas e um pino central, com os dedos fechados em volta dele."),
        ((905, 2170, 1015, 2265), "Uma corda cruza o antebraço do boneco e acaba no ar.",
         "Apague esta corda; o cotovelo do mesmo braço já tem uma."),
        ((1090, 2030, 1230, 2550), "A mesma corda entra na mão do boneco, sai por baixo e vai até o pé.",
         "Separe em duas cordas: uma termina na mão e a outra vai da cruzeta ao pé sem passar pela mão."),
        ((190, 990, 1010, 1300), "As cordas saem de lugares sem furo, e o número de furos não bate com o de cordas.",
         "Faça um furo na trave exatamente onde cada corda sai."),
        ((1100, 2500, 1285, 2725), "Os dois pés do boneco são diferentes: este é uma pá lisa sem pino no tornozelo, o outro tem dedos e pino.",
         "Faça este pé igual ao outro, com os mesmos dedos entalhados e o pino redondo no tornozelo."),
        ((685, 2415, 755, 2485), "Rabiscos parecidos com letras na cintura do boneco.",
         "Limpe e deixe só o veio da madeira e um pino redondo."),
        ((1880, 1740, 2125, 1950), "A corda dourada começa de repente no peito, e sobra uma mancha dourada solta embaixo do pulso.",
         "Faça a corda sair de trás da borda do manto e remova a mancha."),
    ]),
    "retrato": ("Retrato normal", "Horus-Marionetista-Hachuras-4x.png", (3300, 0, 5016, 2420), [
        ((3765, 1375, 3840, 1510), "O dedo levantado no bico não tem garra; os outros dedos têm.",
         "Ponha a garra escura na ponta, com a divisão entre dedo e garra."),
        ((3545, 1710, 3855, 2080), "A mão tem só três dedos, sem polegar, e o indicador não nasce de nenhuma junta.",
         "Redesenhe a mão com o indicador levantado saindo da sua junta, três dedos dobrados e o polegar, todos com garra."),
        ((3820, 1350, 4010, 1500), "Falta a parte de baixo do bico: há só uma tira violeta que se mistura à bochecha.",
         "Desenhe a parte de baixo do bico fechada, com contorno próprio e ponta arredondada."),
        ((4870, 1450, 4942, 1525), "A ponta de uma pena está cortada reta na borda.",
         "Termine a pena em ponta, passando por cima da moldura como a pena de baixo."),
    ]),
    "vantagem": ("Vantagem", "HUD/horus-hud-vantagem.png", None, [
        ((228, 690, 288, 1038), "A corda do boneco está presa no bico do Hórus: vai do focinho do boneco até o contorno do bico.",
         "Apague essa corda e reconstrua o fundo coral e o contorno do bico."),
        ((190, 1055, 242, 1200), "A mão do boneco não é uma mão: é um dedo em cima de um bloco com um gancho quadrado.",
         "Redesenhe como mão de madeira simples: indicador levantado no focinho, outros dedos dobrados e polegar."),
        ((175, 1200, 198, 1298), "O segundo braço do boneco é um toco solto atrás do pulso.",
         "Remova o toco e reconstrua o que está atrás dele."),
        ((395, 1010, 512, 1215), "As garras dos dedos dobrados estão no lugar errado: uma está dentro do dedo, outra no lado, e um dedo termina sem garra.",
         "Redesenhe cada dedo dobrado terminando na sua garra, na ponta."),
        ((370, 675, 410, 765), "A garra do dedo levantado é metade marfim.",
         "Pinte a garra inteira no mesmo cinza-violeta escuro das outras."),
        ((315, 655, 480, 790), "Falta a parte de baixo do bico: há só uma mancha violeta que some na garganta.",
         "Desenhe a parte de baixo do bico com contorno próprio, separada da garganta."),
        ((283, 600, 372, 755), "Uma tira branca acompanha a borda de fora do bico, como recorte malfeito.",
         "Remova a tira branca; o contorno do bico encosta no fundo coral."),
        ((95, 1255, 250, 1345), "Um pedaço do forro vermelho está rosa-claro, como se faltasse pintar.",
         "Pinte com o mesmo vermelho do resto do forro."),
        ((30, 388, 1058, 1415), "O quadro coral é mais baixo que o das outras quatro artes: começa em y 390, e nas outras em torno de y 290.",
         "Suba a borda de cima do quadro coral para y 290, sem mover o personagem."),
    ]),
    "perigo": ("Perigo", "HUD/horus-hud-perigo.png", None, [
        ((468, 610, 706, 818), "O bico aberto está errado: parece duas bocas com um espinho no meio, sem a parte de baixo.",
         "Redesenhe um bico de falcão aberto de susto: um gancho só em cima, uma abertura única com a língua e a parte de baixo separada."),
        ((20, 362, 215, 545), "Sobrou papel branco entre a pintura e o contorno das orelhas do boneco.",
         "Preencha: vermelho dentro da orelha, coral fora dela."),
        ((0, 915, 60, 955), "A cauda do boneco acaba cortada na borda e a ponta é só rascunho vazio.",
         "Termine a cauda em ponta pintada e contornada, e apague o rascunho."),
        ((83, 955, 385, 1108), "Os dois pés do boneco não combinam: o da frente tem dois blocos com um buraco no meio, o outro é comprido com dedos.",
         "Faça os dois pés iguais, com os mesmos dedos entalhados, apoiados no ombro."),
        ((92, 808, 330, 1035), "Quadril, joelho e tornozelos do boneco têm rabiscos em espiral no lugar dos pinos.",
         "Troque os rabiscos por discos redondos com pino, iguais aos do ombro e do cotovelo."),
        ((785, 1000, 1050, 1250), "O lado de dentro da gola à direita está roxo; à esquerda é vermelho.",
         "Pinte de vermelho o forro da gola da direita."),
        ((903, 1160, 955, 1272), "Um triângulo escuro solto embaixo da gola não pertence a nenhuma dobra.",
         "Remova e continue o tecido roxo."),
    ]),
    "vitoria": ("Vitória", "HUD/horus-hud-vitoria.png", None, [
        ((262, 978, 385, 1090), "Falta o polegar: só a garra dele aparece, colada na borda da mão. E só há três dedos.",
         "Redesenhe a mão com quatro dedos e o polegar inteiro, com junta, ligando a garra à mão."),
        ((165, 1160, 265, 1422), "O pulso faz uma quina impossível e o antebraço é mais fino que a mão e afina para baixo, sem manga.",
         "Refaça o antebraço com largura natural, pulso suave e saindo de uma manga roxa com borda dourada."),
        ((60, 540, 330, 720), "Falta a parte de baixo do bico; o gancho passa direto para as penas.",
         "Desenhe a parte de baixo do bico fechada, com contorno próprio."),
        ((150, 1130, 350, 1420), "A borda dourada do manto some atrás da mão e não volta embaixo.",
         "Continue a borda dourada abaixo da mão, entre o vermelho e o roxo."),
        ([(18, 985, 182, 1372), (618, 765, 805, 835)], "Há faixas rosa-claras nos ombros e na manga, como áreas sem pintar (à esquerda e embaixo do pé do boneco).",
         "Pinte essas faixas de roxo, até o contorno."),
        ((683, 245, 1057, 372), "As mãos do boneco são pinças de duas pontas.",
         "Redesenhe como mãos de madeira abertas, com dedos e polegar, sem garras."),
        ((838, 357, 893, 441), "Falta a aba vermelha pontuda atrás da cabeça do boneco, que existe no corpo inteiro.",
         "Acrescente a aba igual à do corpo inteiro."),
        ((755, 565, 870, 660), "Os quadris do boneco são diferentes: um tem o disco com pino, o outro não.",
         "Ponha o mesmo disco com pino nos dois lados."),
    ]),
    "derrota": ("Derrota", "HUD/horus-hud-derrota.png", None, [
        ((25, 395, 172, 630), "O arame da coroa muda de cor no meio: embaixo é vermelho, em cima é marfim.",
         "Pinte o arame inteiro de vermelho."),
        ((525, 1235, 755, 1432), "Esta mão tem três dedos; a outra tem quatro.",
         "Redesenhe com quatro dedos com garra e o polegar atrás, como a outra mão."),
        ((366, 175, 496, 745), "As duas cordas da cruzeta não prendem em nada: uma acaba na borda da coroa, a outra na ponta de uma pena.",
         "Leve cada corda até um pulso do Hórus e amarre com um nó visível."),
        ((410, 55, 765, 205), "As cordas saem das laterais de uma ponta só, e os quatro furos da cruzeta estão vazios.",
         "Faça cada corda sair de um furo."),
        ((108, 1110, 390, 1312), "Fios marfim soltos caem sobre o braço, e um deles sai de dentro do bico.",
         "Apague todos esses fios e reconstrua o bico, o braço e o fundo."),
        ((213, 1070, 398, 1192), "O bico tem dois ganchos, e a parte de baixo se confunde com a bochecha.",
         "Redesenhe com um gancho só e a parte de baixo separada por uma linha de boca clara."),
        ((562, 42, 678, 170), "A mão do boneco na cruzeta tem garras como as do Hórus, e dedos, polegar e pulso não formam uma mão.",
         "Redesenhe como mão de madeira sem garras, fechada em volta da trave e ligada ao pulso."),
        ((790, 425, 848, 492), "A mão do boneco na cintura está deformada: um caroço e um grupo de dedos separados do pulso.",
         "Redesenhe como um punho simples de madeira apoiado no quadril, ligado ao pulso."),
        ([(525, 1130, 670, 1232), (15, 932, 155, 985), (636, 703, 692, 757), (905, 1092, 1062, 1130)], "Riscos rosa-claros soltos no manto (na manga esquerda, perto das penas, no centro e à direita).",
         "Apague os riscos e continue o roxo."),
        ((386, 1027, 464, 1153), "A marca do olho está verde-escura.",
         "Pinte de preto, como nas outras artes."),
    ]),
    "magia": ("Magia", "HUD/horus-hud-magia.png", None, [
        ((640, 770, 965, 1015), "A mão aberta não tem pulso nem antebraço: a palma acaba no clarão, e a manga está atrás dos dedos com faixas rosadas dentro.",
         "Desenhe o pulso e o antebraço marfim ligando a palma à manga, e remova as faixas rosadas."),
        ((432, 555, 1045, 1085), "As garras estão marrom-rosadas, com borda marfim que se mistura ao dedo.",
         "Pinte as cinco garras de cinza-violeta escuro, bem separadas dos dedos."),
        ((365, 1007, 470, 1161), "O boneco tem bico curto de pássaro no lugar do focinho longo de Set.",
         "Redesenhe como o focinho comprido de Set visto de frente, em perspectiva, com a boca aberta."),
        ((50, 935, 710, 1285), "O corpo do boneco não é o mesmo: tubos com anéis e dedos grossos, sem os discos com pino.",
         "Refaça as juntas com discos e pino, e as mãos como mãos de madeira articuladas, mantendo a pose de voo."),
        ((680, 500, 945, 600), "O lado de dentro da gola à direita está roxo; à esquerda é vermelho.",
         "Pinte de vermelho o forro da gola da direita."),
        ((518, 803, 563, 863), "A quina da orelha do boneco tem a borda dobrada, com uma lasca solta.",
         "Refaça a quina com uma única face lateral, como a outra orelha."),
        ((732, 1080, 874, 1190), "Uma mancha azulada sem contorno entre o fundo, a manga e a borda dourada.",
         "Troque pelo roxo do manto, com dobra e contorno claros."),
    ]),
}


def font(n):
    return ImageFont.truetype(FONT, n)


def tag(d, xy, n, size):
    x, y = xy
    d.ellipse([x - size, y - size, x + size, y + size], fill=MARK, outline="white", width=max(2, size // 8))
    d.text((x, y), str(n), font=font(int(size * 1.25)), fill="white", anchor="mm")


def boxed(im, box, size):
    """The spot with some of its surroundings, square, with the blue frame."""
    x0, y0, x1, y1 = box
    side = min(max(x1 - x0, y1 - y0) * 1.6, *im.size)
    X = min(max(0, (x0 + x1 - side) / 2), im.width - side)
    Y = min(max(0, (y0 + y1 - side) / 2), im.height - side)
    c = im.crop((round(X), round(Y), round(X + side), round(Y + side))).resize((size, size), Image.LANCZOS)
    k = size / side
    ImageDraw.Draw(c).rectangle([(x0 - X) * k, (y0 - Y) * k, (x1 - X) * k, (y1 - Y) * k], outline=MARK, width=5)
    return c


def sheet(key):
    title, src, area, items = A[key]
    im = Image.open(os.path.join(SRC, src)).convert("RGB")
    ox, oy = (area[0], area[1]) if area else (0, 0)
    if area:
        im = im.crop(area)
    if key == "corpo":                       # the portrait of the same sheet has its own print
        im.paste((254, 254, 254), (3300, 0, 4450, 2420))
    # one error may sit in several places: every place is framed, the zoom shows the first
    spots = [[(b[0] - ox, b[1] - oy, b[2] - ox, b[3] - oy) for b in (it[0] if isinstance(it[0], list) else [it[0]])] for it in items]
    boxes = [sp[0] for sp in spots]
    z, cols = 400, 3
    rows = -(-len(items) // cols)
    H = max(1400, rows * (z + 20))
    k = min(1100 / im.width, H / im.height)
    big = im.resize((round(im.width * k), round(im.height * k)), Image.LANCZOS)
    d = ImageDraw.Draw(big)
    flat = [(i, b) for i, sp in enumerate(spots) for b in sp]
    for i, b in flat:
        d.rectangle([v * k for v in b], outline=MARK, width=4)
    for i, b in flat:
        tag(d, (min(max(22, b[0] * k), big.width - 22), min(max(22, b[1] * k), big.height - 22)), i + 1, 19)
    page = Image.new("RGB", (big.width + 20 + cols * (z + 20), H), "white")
    page.paste(big, (0, 0))
    for i, b in enumerate(boxes):
        x, y = big.width + 20 + i % cols * (z + 20), i // cols * (z + 20)
        page.paste(boxed(im, b, z), (x, y))
        tag(ImageDraw.Draw(page), (x + 30, y + 30), i + 1, 24)
    page.save(os.path.join(OUT, key + ".jpg"), quality=92)


def prompt(key):
    title, src, area, items = A[key]
    lines = [COMMON, "ARTE: %s (%s)%s." % (title, os.path.basename(src),
             {"corpo": ", a figura grande da esquerda", "retrato": ", o retrato do canto superior direito"}.get(key, "")),
             "", "CORREÇÕES, com o mesmo número do print:"]
    for i, (_, wrong, fix) in enumerate(items):
        lines.append("%d. Erro: %s Correção: %s" % (i + 1, wrong, fix))
    lines += ["", "Antes de entregar, confira: conte os dedos e as garras de cada mão, siga cada corda do começo ao fim, "
              "confira se as marcas azuis sumiram e se nada fora dos pontos numerados mudou. Entregue no mesmo tamanho da original."]
    return "\n".join(lines)


def main():
    body = []
    for key in A:
        sheet(key)
        text = prompt(key)
        open(os.path.join(OUT, "prompt-%s.txt" % key), "w", encoding="utf-8").write(text)
        body.append('<section id="%s"><h2>%s</h2><p>%d correções. Envie junto a arte original: <b>%s</b></p><a href="%s.jpg"><img src="%s.jpg" alt="Print marcado: %s"></a>'
                    '<button>Copiar prompt</button><pre>%s</pre></section>' % (key, A[key][0], len(A[key][3]),
                    os.path.basename(A[key][1]), key, key, A[key][0], html.escape(text)))
    nav = "".join('<a href="#%s">%s</a>' % (k, A[k][0]) for k in A)
    open(os.path.join(OUT, "index.html"), "w", encoding="utf-8").write("""<!doctype html><html lang="pt-BR"><meta charset="utf-8">
<meta name="viewport" content="width=device-width"><title>Hórus: correções da arte</title><style>
body{margin:0 auto;max-width:1240px;padding:24px;font:17px/1.5 system-ui,sans-serif;background:#fff;color:#2b1a2e}
nav{position:sticky;top:0;background:#fff;padding:10px 0;display:flex;flex-wrap:wrap;gap:16px;border-bottom:2px solid #7c4d86}
nav a{color:#7c4d86;font-weight:600}section{margin:40px 0;scroll-margin-top:60px}img{width:100%%;height:auto;display:block}
button{margin:16px 0 8px;padding:10px 18px;font:inherit;font-weight:600;border:0;background:#7c4d86;color:#fff;cursor:pointer}
pre{white-space:pre-wrap;background:#f6f1f7;padding:16px;font:15px/1.5 system-ui,sans-serif;overflow-wrap:anywhere}</style>
<h1>Hórus: correções da arte</h1><p>Um print marcado e um prompt por arte. Envie para a outra IA a arte original, o print e o prompt.</p>
<nav>%s</nav>%s<script>document.querySelectorAll('button').forEach(b=>b.onclick=async()=>{const p=b.nextElementSibling;
try{await navigator.clipboard.writeText(p.textContent)}catch(e){const r=document.createRange();r.selectNodeContents(p);
const s=getSelection();s.removeAllRanges();s.addRange(r);document.execCommand('copy')}b.textContent='Copiado';
setTimeout(()=>b.textContent='Copiar prompt',1500)})</script></html>""" % (nav, "".join(body)))
    print({k: len(A[k][3]) for k in A}, sum(len(A[k][3]) for k in A))


main()
