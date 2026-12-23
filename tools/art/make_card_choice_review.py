"""Builds docs/art-previews/escolha-carta-2026-12-22/index.html: the choice of a spell upgrade or a relic as a poster.

Films and stills come from tests/probe_card_choice.gd through tools/art/_cc_run.py (captures/cc/NAME). Run it after filming:
python tools/art/make_card_choice_review.py [--page]
"""
import html
import re
import shutil
import subprocess
import sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
CC = REPO / "captures" / "cc"
OUT = REPO / "docs" / "art-previews" / "escolha-carta-2026-12-22"
V = 3   # raise it when a film changes, so the browser does not show the old one

FILMS = {   # page name: film
    "partida": "f_live", "magia": "f_spell", "reliquia": "f_relic", "amaldicoada": "f_curse", "quatro": "f_fair", "ra": "f_ra", "desistir": "f_mind",
    "reduzido": "f_reduced", "alto": "f_tall",
}
SOUNDS = [
    ("choice_open", "A folha desce", "Sopro de papel que cresce devagar, sem batida"),
    ("choice_god", "O deus aparece", "Folha posta com a mão e uma nota grave, baixa"),
    ("choice_title", "Título", "A faixa se estende"),
    ("choice_card_1", "Cartas", "Papel e uma lingueta de kalimba; cada carta tem a sua nota"),
    ("choice_curse", "Amaldiçoada", "A mesma carta, uma quarta abaixo"),
    ("choice_touch", "Dedo na carta", "O papel levanta"),
    ("choice_back", "Desistir", "O papel volta"),
    ("choice_pick", "Escolha", "O carimbo"),
    ("choice_away", "Recusadas", "As outras cartas caem"),
    ("choice_level", "Nível novo", "O selo dourado"),
    ("choice_close", "Volta à partida", "A folha sobe"),
]


def marks(film):
    return {a: int(b) for a, b in re.findall(r"mark (\w+) frame=(\d+)", (CC / film / "log.txt").read_text(encoding="utf-8", errors="replace"))}


def encode(job):
    name, film = job
    src = CC / film / "preview.mp4"
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(src), "-c:v", "libx264", "-crf", "20", "-preset", "slow", "-pix_fmt", "yuv420p", "-c:a", "aac",
                    "-b:a", "160k", "-movflags", "+faststart", str(OUT / "video" / f"{name}.mp4")], check=True)


def side_by_side():
    """The way in, before and now, both starting at the frame in which the game opens the choice."""
    cut = []
    for i, film in enumerate(("e_old", "e_final")):
        m = marks(film)
        t = (m["open"] - m["start"]) / 60.0 - 0.8
        cut.append(f"[{i}:v]trim=start={t:.4f}:duration=3.2,setpts=PTS-STARTPTS[v{i}]")
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-i", str(CC / "e_old" / "preview.mp4"), "-i", str(CC / "e_final" / "preview.mp4"), "-filter_complex",
                    ";".join(cut) + ";[v0]pad=iw+16:ih:0:0:0xefe3d3[p];[p][v1]hstack[v]", "-map", "[v]", "-an", "-c:v", "libx264", "-crf", "20", "-preset",
                    "slow", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(OUT / "video" / "passagem.mp4")], check=True)


def film(name, poster, caption):
    return (f'<figure><video src="video/{name}.mp4?v={V}" poster="img/{poster}.png?v={V}" controls playsinline preload="metadata"></video>'
            f"<figcaption>{html.escape(caption)}</figcaption></figure>")


def still(name, caption):
    return f'<figure><img src="img/{name}.png?v={V}" alt="{html.escape(caption)}" loading="lazy"><figcaption>{html.escape(caption)}</figcaption></figure>'


CSS = """@font-face{font-family:Bar;src:url(../auditoria-comercial-2026-12-21/fonts/BarlowCondensed_700Bold.ttf)}
*{box-sizing:border-box}body{margin:0;background:#efe3d3;color:#2c1a22;font:17px/1.5 Georgia,serif}
main{max-width:1240px;margin:auto;padding:44px 28px 70px}
h1{font-size:clamp(30px,4vw,46px);line-height:1.1;margin:0 0 12px;font-weight:600}
h2{font-size:29px;margin:56px 0 8px;padding-top:20px;border-top:3px solid #6a3a4e}
p,li{max-width:70ch}p{margin:0 0 14px}figure{margin:0}figcaption{font-size:15px;margin-top:7px;color:#6a4a55}
video,img{display:block;width:100%;background:#1b1016}
.hero{display:grid;grid-template-columns:minmax(260px,430px) 1fr;gap:36px;align-items:start;margin-top:22px}
.wide{max-width:900px;margin-top:18px}
.grid{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:18px;margin-top:20px;align-items:start}
.trio{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:24px;margin-top:18px;align-items:start}
table{border-collapse:collapse;width:100%;max-width:820px;margin-top:16px}td{padding:7px 10px;text-align:left;border-bottom:1px solid #cdb9a6}
button{font:700 17px Bar,sans-serif;min-width:92px;min-height:44px;padding:6px 14px;border:0;background:#1d5559;color:#fbe9d2;cursor:pointer}
button:hover{background:#28737a}button:focus-visible{outline:3px solid #c0573a;outline-offset:2px}
@media(max-width:820px){.hero{grid-template-columns:1fr}.grid{grid-template-columns:1fr 1fr}.trio{grid-template-columns:1fr}td{padding:7px 4px}}"""


def page():
    rows = "".join(f'<tr><td><button data-s="{f}">Ouvir</button></td><td>{html.escape(n)}</td><td>{html.escape(d)}</td></tr>' for f, n, d in SOUNDS)
    return f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: escolha de carta</title><style>{CSS}</style></head><body><main>
<h1>Escolha de carta</h1>
<div class="hero">{film("partida", "magia", "Partida gravada do jogo, com som: os 5.000 pontos, a relíquia, a magia e a volta")}
<div><p>Você aprovou esta tela parada, na escolha de magia do Anúbis. Ela já está no jogo, nas escolhas de magia e de relíquia.</p>
<p>Faltam o seu olhar e o seu ouvido para:</p>
<ul><li>a entrada, a escolha e a volta à partida</li><li>os sons</li><li>a relíquia, a amaldiçoada e as quatro cartas da Feira</li></ul></div></div>
<h2>A entrada, antes e agora</h2>
<p>Antes a pilha escurecia e as cartas surgiam por cima. Agora ela escurece à vista, a folha desce devagar e as cartas são postas uma a uma.
Nada treme nem pisca antes da escolha, e um toque de quem ainda está jogando não muda nada.</p>
<div class="wide">{film("passagem", "passagem", "À esquerda a tela antiga, à direita a nova, na mesma partida (sem som)")}</div>
<h2>Cada escolha</h2>
<div class="trio">{film("magia", "magia", "Magia do Anúbis")}{film("reliquia", "reliquia", "Relíquia")}{film("amaldicoada", "amaldicoada", "Relíquia amaldiçoada")}</div>
<div class="trio">{film("ra", "ra", "Magia do Rá")}{film("quatro", "quatro", "Feira: carta Nível de magia, com as quatro magias")}{film("desistir", "desistir", "O dedo sai da carta e nada é escolhido")}</div>
<div class="trio">{film("reduzido", "reduzido", "Com movimento reduzido")}{film("alto", "alto", "Celular 20:9")}</div>
<h2>Imagens</h2>
<div class="grid">{still("magia", "Magia, parada: a que você aprovou")}{still("magia_dedo", "Dedo na carta")}{still("magia_escolha", "Logo depois da escolha")}{still("magia_nivel", "Nível novo")}</div>
<div class="grid">{still("reliquia", "Relíquia, parada")}{still("reliquia_dedo", "Dedo na carta")}{still("reliquia_nivel", "Relíquia adquirida")}{still("amaldicoada", "Amaldiçoada escolhida")}</div>
<div class="grid">{still("ra", "Magia do Rá")}{still("quatro", "Quatro cartas, na Feira")}{still("longo", "Textos mais longos, em inglês, letra maior")}{still("alto", "Celular 20:9")}</div>
<h2>Os sons</h2>
<p>Feitos só para esta tela. O volume fica em Som avançado, no controle Cartas.</p>
<table>{rows}</table>
<h2>Ícones sem arte sua</h2>
<p>Estas quatro relíquias ainda não têm arte final, e os ícones são desenhados por código: {ICONS}.</p>
<div class="wide" style="max-width:430px">{still("sem_arte", "As quatro na escolha")}</div>
<h2>Antes</h2>
<div class="grid">{still("antes_magia", "Magia, tela antiga")}{still("antes_reliquia", "Relíquia, tela antiga")}</div>
</main><script>
let now;document.querySelectorAll("button[data-s]").forEach(b=>b.onclick=()=>{{now&&now.pause();now=new Audio("audio/"+b.dataset.s+".wav?v={V}");now.play()}});
</script></body></html>
"""


ICONS = "Areias Inquietas, Água Parada, Sistrum do Eco e Cinzel do Pedreiro"
STILLS = {   # page name: (film or stills folder, mark, frames after it)
    "magia_dedo": ("f_spell", "spell_press", 12), "magia_escolha": ("f_spell", "spell_pick", 16),
    "magia_nivel": ("f_spell", "spell_pick", 46), "reliquia": ("f_relic", "relic_press", -4), "reliquia_dedo": ("f_relic", "relic_press", 12),
    "reliquia_nivel": ("f_relic", "relic_pick", 46), "amaldicoada": ("f_curse", "relic_pick", 46), "quatro": ("f_fair", "fair_press", -4),
    "ra": ("f_ra", "ra_press", -4), "desistir": ("f_mind", "spell_ready", 10), "reduzido": ("f_reduced", "relic_press", -4), "alto": ("f_tall", "spell_press", -4),
    "magia": ("f_spell", "spell_press", -60),
}


if __name__ == "__main__":
    pages_only = "--page" in sys.argv   # the stills and the page, not the films
    for d in ("video", "img"):
        (OUT / d).mkdir(parents=True, exist_ok=True)
    for name, (src, mark, after) in STILLS.items():
        shutil.copy(CC / src / f"f{marks(src)[mark] + after:08d}.png", OUT / "img" / f"{name}.png")
    shutil.copy(CC / "st_long" / "long_rest.png", OUT / "img" / "longo.png")
    shutil.copy(CC / "st_noart" / "noart_rest.png", OUT / "img" / "sem_arte.png")
    if not pages_only:
        with ThreadPoolExecutor(3) as pool:
            list(pool.map(encode, FILMS.items()))
        side_by_side()
    subprocess.run(["ffmpeg", "-y", "-v", "error", "-ss", "2.6", "-i", str(OUT / "video" / "passagem.mp4"), "-frames:v", "1",
                    str(OUT / "img" / "passagem.png")], check=True)
    (OUT / "index.html").write_text(page(), encoding="utf-8")
    print(OUT / "index.html", sum(f.stat().st_size for f in (OUT / "video").glob("*.mp4")) // 1024, "KB of films")
