"""Review page of the three warnings of a tall tower, from the films and pictures of captures/debug/pilha-alta (filme.py).
  python prototypes/pilha-alta/pagina.py            pictures and page
  python prototypes/pilha-alta/pagina.py --videos   also the films and the side by side"""
import shutil, subprocess, sys
from pathlib import Path
from PIL import Image

ROOT = Path(__file__).resolve().parents[2]
SRC = ROOT / "captures" / "debug" / "pilha-alta"
OUT = ROOT / "docs" / "art-previews" / "pilha-alta-3-opcoes-2026-12-24"
V = "?v=2"
CSS = """@font-face{font-family:Bar;src:url(../auditoria-comercial-2026-12-21/fonts/BarlowCondensed_700Bold.ttf)}
*{box-sizing:border-box}body{margin:0;background:#efe3d3;color:#2c1a22;font:17px/1.55 Georgia,serif}
main{max-width:1240px;margin:auto;padding:44px 28px 80px}h1{font-size:clamp(32px,4.4vw,50px);line-height:1.08;margin:0 0 14px;font-weight:600}
h2{font-size:31px;line-height:1.15;margin:68px 0 16px;padding-top:22px;border-top:3px solid #6a3a4e;font-weight:600}
h2 b,.n4 b{font:700 30px/1 Bar,sans-serif;color:#fff;background:#6a3a4e;padding:2px 13px 4px;margin-right:12px}
p{margin:0 0 14px;max-width:68ch}figure{margin:0}a{color:#8f3f24}video,img{display:block;width:100%;background:#1b1016}
figcaption{font-size:14px;line-height:1.4;margin-top:7px;color:#6a4a55}.lead{font-size:20px;line-height:1.5}
.n4{display:grid;grid-template-columns:repeat(4,1fr);margin:0 0 8px;font:700 22px/1.2 Bar,sans-serif;color:#6a3a4e}.n4 b{font-size:20px;padding:1px 9px 3px;margin-right:8px}
.o{display:grid;grid-template-columns:repeat(2,minmax(0,320px)) minmax(0,1fr);gap:28px;align-items:start}
dl{margin:0}dt{font:700 20px/1.2 Bar,sans-serif;margin-top:15px;color:#6a3a4e}dt:first-child{margin-top:0}dd{margin:2px 0 0;max-width:52ch}
.strip{display:grid;grid-template-columns:repeat(5,1fr);gap:12px;margin-top:22px;align-items:start}
.all{display:grid;grid-template-columns:repeat(5,1fr);gap:12px 12px;margin-top:10px}.all figcaption{margin-top:4px}
h3{font:700 22px/1.2 Bar,sans-serif;color:#6a3a4e;margin:26px 0 0}
.t{display:grid;grid-template-columns:minmax(0,320px) 1fr;gap:28px;align-items:start}
code{font:15px/1.4 Consolas,monospace;background:#e2d2bf;padding:1px 6px}
@media(max-width:900px){.o{grid-template-columns:1fr 1fr}.o dl{grid-column:1/-1}}
@media(max-width:560px){main{padding:28px 16px 60px}.o{gap:12px}.strip,.all{grid-template-columns:repeat(2,1fr)}.t{grid-template-columns:1fr}.n4{font-size:15px}.n4 b{display:none}}"""

PILLARS = [("rock", "Rocha do deserto"), ("papiro", "Coluna de papiro"), ("pilone", "Pilar de templo"), ("djed", "Pilar Djed"), ("nilometro", "Nilômetro"),
           ("naos", "Naos dourado"), ("canopos", "Vasos canopos"), ("anubis", "Anúbis"), ("ra", "Rá")]
MAPS = [("deserto", "Areia do deserto"), ("nilo", "Cais do Nilo"), ("piramide", "Pátio da pirâmide"), ("vila", "Vila dos artesãos"), ("templo", "Avenida do templo"), ("oasis", "Nascente do oásis")]
STEPS = ["3ª fileira", "2ª fileira", "Topo", "Topo, à noite", "Celular 20:9"]

# name, key, moments of the still pictures in the films (third row, second row, brim; brim at night), and the texts
OPTIONS = [
    ("Apep", "apep", (3.4, 6.6, 9.32, 9.32),
     "Dois laços da serpente descem do escuro, atrás da torre.",
     "A cabeça desce por um pilar, do lado da pedra mais alta, e olha para ela. No outro pilar cai uma volta do corpo, que solta areia.",
     "A boca abre e ela dá botes na direção da torre.",
     "Ela sobe de volta para o escuro.",
     "É a mais ligada à história: no jogo, é Apep quem empurra as pedras. Também é a que mais escurece o alto da tela.",
     'A serpente da tumba de Inherkhau, na <a href="https://www.metmuseum.org/art/collection/search/548564">cópia pintada por Charles K. Wilkinson</a> (Metropolitan, domínio público). A pele e a cabeça são as da pintura. O interior da boca, as presas e a língua eu desenhei por cima, na mesma tinta.'),
    ("Os olhos", "olhos", (3.4, 7.3, 10.6, 10.6),
     "A pedra dos dois pilares se abre em pálpebras: dois olhos com sono.",
     "Abrem de vez, com a sobrancelha e a marca do falcão, seguem a pedra mais alta e piscam.",
     "As íris viram brasa e as marcas do falcão escorrem areia.",
     "As pálpebras se fecham e sobra só a pedra.",
     "É a que menos mexe na tela: o cenário fica inteiro. Como o aviso mora só nos lados, quem joga olhando para o meio pode demorar a notar.",
     'Os olhos pintados no <a href="https://www.metmuseum.org/art/collection/search/544326">caixão de Khnumnakht</a>, de cerca de 1850 a.C. (Metropolitan, domínio público), feitos para o morto enxergar para fora. As pálpebras são a pedra do próprio pilar.'),
    ("Simum", "simum", (3.6, 6.9, 10.8, 10.8),
     "Uma parede de poeira nasce atrás das montanhas e o céu muda de cor.",
     "Ela engole as pirâmides, apaga o rio e alcança o alto dos pilares. Começa a ventar.",
     "A tempestade entra no templo, vermelha como brasa, e fecha tudo atrás das pedras.",
     "Uma rajada leva a poeira para a direita e o dia volta.",
     "@SIMUM@",
     'A litografia <a href="https://www.clevelandart.org/art/2012.263">Approach of the Simoon</a>, de David Roberts e Louis Haghe, 1849 (Cleveland, domínio público): o céu, as cores e o grão do lápis são os dela. As bolas de poeira seguem a forma de uma <a href="https://glossary.ametsoc.org/wiki/Haboob">tempestade de areia de verdade</a>.'),
]
SIMUM = "É a que mais muda a tela e a mais fácil de notar. Também é a mais pesada para o aparelho, e isso ainda não foi medido num celular."


def run(*a) -> None:
    subprocess.run(["ffmpeg", "-y", "-v", "error", *map(str, a)], check=True)


def frame(film: str, t: float, name: str) -> None:
    run("-ss", t, "-i", SRC / f"{film}.mp4", "-frames:v", 1, "-q:v", 2, OUT / "img" / f"{name}.jpg")


def photo(src: str, name: str, box=None, w: int = 0) -> None:
    im = Image.open(SRC / src).convert("RGB")
    if box:
        im = im.crop(box)
    if w:
        im = im.resize((w, round(im.height * w / im.width)), Image.LANCZOS)
    im.save(OUT / "img" / f"{name}.jpg", quality=88)


def media() -> None:
    for d in ("img", "video"):
        (OUT / d).mkdir(parents=True, exist_ok=True)
    if "--videos" in sys.argv:
        films = {"0_hoje": "filme_hoje_dia"} | {f"{i}_{k}": f"filme_{o[1]}_{k}" for i, o in enumerate(OPTIONS, 1) for k in ("dia", "noite")}
        for to, of in films.items():
            shutil.copyfile(SRC / f"{of}.mp4", OUT / "video" / f"{to}.mp4")
        four = [SRC / "filme_hoje_dia.mp4", *(SRC / f"filme_{o[1]}_dia.mp4" for o in OPTIONS)]
        cut = ";".join(f"[{i}:v]crop=720:780:0:0,scale=480:520:flags=lanczos,setsar=1[v{i}]" for i in range(4))
        run(*sum((["-i", f] for f in four), []), "-filter_complex", f"{cut};[v0][v1][v2][v3]hstack=4[v]", "-map", "[v]", "-an", "-c:v", "libx264", "-preset", "slow", "-crf", 21,
            "-pix_fmt", "yuv420p", "-movflags", "+faststart", OUT / "video" / "lado_a_lado.mp4")
    run("-ss", 9.4, "-i", OUT / "video" / "lado_a_lado.mp4", "-frames:v", 1, "-q:v", 2, OUT / "img" / "lado_a_lado.jpg")
    frame("filme_hoje_dia", 10.6, "0_hoje")
    for i, (_, key, at, *_) in enumerate(OPTIONS, 1):
        for k, film, t in ((1, "dia", at[0]), (2, "dia", at[1]), (3, "dia", at[2]), (4, "noite", at[3])):
            frame(f"filme_{key}_{film}", t, f"{i}_{k}")
        photo(f"alto_{key}3.png", f"{i}_5")
        for p, _ in PILLARS:
            photo(f"pil_{key}_dia_{p}.png", f"{i}_pilar_{p}", (0, 90, 720, 560))
        for m, _ in MAPS:
            photo(f"capa_{key}_{m}.png", f"{i}_mapa_{m}", (0, 90, 720, 560))


def vid(n: str, poster: str, cap: str, extra: str = "") -> str:
    return (f'<figure><video src="video/{n}.mp4{V}" poster="img/{poster}.jpg{V}" controls playsinline {extra} preload="metadata"></video>'
            f"<figcaption>{cap}</figcaption></figure>")


def img(n: str, cap: str) -> str:
    return (f'<figure><a href="img/{n}.jpg{V}" target="_blank"><img src="img/{n}.jpg{V}" alt="{cap}" loading="lazy"></a>'
            f"<figcaption>{cap}</figcaption></figure>")


def page() -> str:
    h = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: três avisos de pilha alta</title><style>{CSS}</style></head><body><main><h1>Três avisos de pilha alta</h1>
<p class="lead">Contando de cima, a torre chega à 3ª fileira, depois à 2ª, depois ao topo. Em cada uma o aviso dá um passo, e quando você salva a torre ele vai embora. São protótipos filmados dentro da partida, todos com os mesmos lances. Nenhum entrou no jogo.</p>
<div class="n4"><span>O aviso de hoje</span>{"".join(f"<span><b>{i}</b>{o[0]}</span>" for i, o in enumerate(OPTIONS, 1))}</div>
{vid("lado_a_lado", "lado_a_lado", "O mesmo trecho de partida nos quatro. O círculo branco é o dedo, no lance que salva a torre.", "muted loop autoplay")}"""
    for i, (name, _, _, third, second, brim, saved, weigh, ref) in enumerate(OPTIONS, 1):
        h += f"""<h2><b>{i}</b>{name}</h2><div class="o">{vid(f"{i}_dia", f"{i}_3", "De dia, com o som do jogo")}{vid(f"{i}_noite", f"{i}_4", "De noite")}
<dl><dt>3ª fileira</dt><dd>{third}</dd><dt>2ª fileira</dt><dd>{second}</dd><dt>Topo</dt><dd>{brim}</dd><dt>Torre salva</dt><dd>{saved}</dd><dt>O que pesar</dt><dd>{weigh.replace("@SIMUM@", SIMUM)}</dd><dt>De onde veio</dt><dd>{ref}</dd></dl></div>
<div class="strip">{"".join(img(f"{i}_{k}", c) for k, c in enumerate(STEPS, 1))}</div>
<h3>No topo, com os nove pilares e nos seis mapas</h3><div class="all">{"".join(img(f"{i}_pilar_{p}", c) for p, c in PILLARS)}{"".join(img(f"{i}_mapa_{m}", c) for m, c in MAPS)}</div>"""
    h += f"""<h2>O aviso que o jogo tem hoje, para comparar</h2><div class="t">{vid("0_hoje", "0_hoje", "As bordas avermelham e as pedras de cima tremem")}
<div><p>Ele é igual da 3ª fileira ao topo. Com uma das três ligada, a vermelhidão, o brilho e o tremor saem. O som de coração fica.</p>
<p>Nenhuma das três mostra quanto falta dos 2 segundos. Elas só sabem em que fileira a torre está.</p>
<p>Nenhuma passa na frente das pedras nem dos cartões. A cabeça de Apep recua para o pilar quando há uma pedra ao lado dela.</p>
<p>Com as faixas de Anúbis segurando o topo, o aviso some. Com o ajuste de menos movimento, os passos continuam, sem balanço.</p>
<p>Para testar com a mão, abra <code>prototypes/pilha-alta/EXPERIMENTAR.bat</code>. As teclas 1, 2 e 3 trocam a opção e a 0 volta para o aviso de hoje. O seu progresso não é usado.</p></div></div></main></body></html>"""
    return h


media()
(OUT / "index.html").write_text(page(), encoding="utf-8", newline="\n")
print("WROTE", OUT / "index.html")
