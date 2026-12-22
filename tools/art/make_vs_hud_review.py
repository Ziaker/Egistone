"""Builds the review page of the portraits and the curse timer (creator, 2026-12-22) from recordings of tests/probe_vs_hud.gd.

Usage: python tools/art/make_vs_hud_review.py FIGHT.avi RUN.avi TOPS_DIR BEFORE_DIR
FIGHT.avi and RUN.avi: Movie Maker recordings (30 fps, 720x1280) of `--mode vs` and `--mode run`.
TOPS_DIR: topo_luta.png, topo_normal.png (720x1280) and topo_luta_alta.png (a 9:20 screen), last frames of `--mode top`.
BEFORE_DIR: luta_inteira.mp4, topo_luta.png and topo_normal.png of the page before the board went down.
"""
from pathlib import Path
import shutil
import subprocess
import sys

from make_boss_fight_review import CSS

REPO = Path(__file__).resolve().parents[2]
PREVIEWS = REPO / "docs" / "art-previews"
OUT = PREVIEWS / "boss-fight-vs-2026-12-22"
FPS = 30
V = "?v=5"

FIGHT_FIRST = 36               # the sand curtain and the intro of the run stay out
RUN_FIRST = 30
AFTER_RUN = 40                 # frames for the "after" pictures
AFTER_FIGHT = 90
CLOSE = (212, 382)             # the last seconds of a count, the cast and the new count
BLOW = 1938                       # frame of the last blow in the recording, and in the earlier video
BLOW_BEFORE = 2264
STILLS = [
    (66, "01_chegada", "Anúbis chega do outro lado"),
    (236, "02_sequencia", "Sequência ×8, com o timer já dourado"),
    (286, "03_dourado", "Falta 1 s para a magia"),
    (325, "04_conjura", "Anúbis conjura e a conta volta para 8"),
    (350, "05_mumias_azuis", "A faixa abre embaixo dos ícones e do timer"),
    (590, "06_enfaixada", "Fileira enfaixada"),
    (1330, "07_fogo", "Dois blocos em chamas"),
    (1665, "08_perigo", "90 % dos pontos: Anúbis em perigo"),
]

MORE_CSS = """
.pair{display:grid;grid-template-columns:1fr 1fr;gap:18px;margin:18px 0 28px}
.close{display:grid;grid-template-columns:minmax(0,1fr) minmax(0,1fr);gap:28px;align-items:center;margin-top:20px}
@media(max-width:820px){.pair,.close{grid-template-columns:1fr}}"""


def ffmpeg(*args: str) -> None:
    subprocess.run(["ffmpeg", "-y", "-v", "error", *args], check=True)


def encode(src: Path, out: str, first: int, last: int | None = None, crop: str = "", sound: bool = True) -> None:
    """Frames first..last of a recording, with their own sound."""
    args = ["-ss", f"{first / FPS:.4f}", "-i", str(src)]
    if last is not None:
        args += ["-frames:v", str(last - first), "-t", f"{(last - first) / FPS:.4f}"]
    if crop:
        args += ["-vf", crop]
    args += ["-c:a", "aac", "-b:a", "160k"] if sound else ["-an"]
    ffmpeg(*args, "-c:v", "libx264", "-crf", "20", "-preset", "slow", "-pix_fmt", "yuv420p", "-movflags", "+faststart",
           str(OUT / "video" / out))


def frame(src: Path, n: int, out: Path) -> None:
    ffmpeg("-ss", f"{(n + 0.5) / FPS:.4f}", "-i", str(src), "-frames:v", "1", str(out))


def figure(name: str, caption: str) -> str:
    return f'<figure><a href="img/{name}" target="_blank"><img src="img/{name}{V}" alt="{caption}"></a><figcaption>{caption}</figcaption></figure>'


def film(name: str, poster: str, caption: str, extra: str = "controls") -> str:
    return (f'<figure><video src="video/{name}{V}" poster="img/{poster}{V}" {extra} playsinline preload="metadata"></video>'
            f"<figcaption>{caption}</figcaption></figure>")


def main() -> None:
    fight, run, tops, before = (Path(a) for a in sys.argv[1:5])
    img = OUT / "img"
    for d in ("video", "img"):
        shutil.rmtree(OUT / d, ignore_errors=True)
        (OUT / d).mkdir(parents=True)
    encode(fight, "luta_inteira.mp4", FIGHT_FIRST)
    encode(run, "partida_normal.mp4", RUN_FIRST)
    encode(fight, "timer_de_perto.mp4", CLOSE[0], CLOSE[1], "crop=300:230:360:62,scale=900:-2:flags=lanczos", sound=False)
    encode(fight, "golpe_agora.mp4", BLOW - 45, BLOW + 75)
    encode(before / "luta_inteira.mp4", "golpe_antes.mp4", BLOW_BEFORE - 45, BLOW_BEFORE + 75)
    frame(run, AFTER_RUN, img / "partida.png")
    frame(fight, AFTER_FIGHT, img / "luta.png")
    for name in ("timer_de_perto", "golpe_agora", "golpe_antes"):   # their own first frame: the page does not jump when they play
        frame(OUT / "video" / f"{name}.mp4", 0, img / f"{name}.png")
    for name in ("topo_luta.png", "topo_normal.png", "topo_luta_alta.png"):
        shutil.copyfile(tops / name, img / name)
    for name in ("topo_luta.png", "topo_normal.png"):
        shutil.copyfile(before / name, img / f"antes_{name}")
    grid = ""
    for n, name, cap in STILLS:
        frame(fight, n, img / f"{name}.png")
        grid += figure(f"{name}.png", cap)

    html = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: tabuleiro mais baixo e som do golpe</title><style>{CSS}{MORE_CSS}</style></head><body><main>
<h1>Tabuleiro mais baixo, com espaço para os dois ícones</h1>
<p>Gravado no próprio jogo, com som. A luta está inteira e sem cortes: um robô joga e faz todos os pontos. Aguarda o seu julgamento.</p>
<div class="hero">{film("luta_inteira.mp4", "luta.png", "Luta inteira: da entrada de Anúbis até a vitória")}
<div><h3>O que mudou</h3><ul>
<li><b>Timer:</b> Anúbis conjura a cada 8 segundos. Eram 10.</li>
<li><b>Tabuleiro:</b> desceu 60 px. É o que faltava para o ícone mais alto da luta terminar acima da primeira fileira.</li>
<li><b>Areia de baixo:</b> diminuiu os mesmos 60 px.</li>
<li><b>Desceram junto:</b> paredões, cartas de magia, medidor de subir, faixas e avisos.</li>
<li><b>Som do golpe:</b> termina quando Ra acerta Anúbis.</li></ul>
<h3>Para jogar</h3><p>Abra o jogo com <code>-- --boss --fresh</code> no fim da linha de comando. O seu save não é tocado.</p></div></div>
<h2>Luta com a pilha no topo, 16:9</h2>
<div class="pair">{figure("antes_topo_luta.png", "Antes")}{figure("topo_luta.png", "Agora")}</div>
<h2>Partida normal com a pilha no topo, 16:9</h2>
<div class="pair">{figure("antes_topo_normal.png", "Antes, no ícone de vantagem")}{figure("topo_normal.png", "Agora, no ícone de vantagem")}</div>
<h2>O som do golpe final</h2>
<div class="pair">{film("golpe_antes.mp4", "golpe_antes.png", "Antes: o som da magia continua depois do golpe")}{film("golpe_agora.mp4", "golpe_agora.png", "Agora: o som acaba no golpe")}</div>
<h2>A partida normal</h2>
<div class="hero">{film("partida_normal.mp4", "partida.png", "Sequências, a carta de aviso e a faixa das múmias com o tabuleiro no lugar novo")}
<p>O tabuleiro fica no mesmo lugar na luta e na partida normal, para não pular quando o boss chega no meio do Infinito.</p></div>
<h2>Celular mais alto, 20:9</h2>
<div class="hero">{figure("topo_luta_alta.png", "20:9, luta com a pilha no topo")}
<p>Aqui nada mudou: o tabuleiro já ficava no meio da tela e os ícones não encostavam nele.</p></div>
<h2>O timer de perto</h2>
<div class="close">{film("timer_de_perto.mp4", "timer_de_perto.png", "Fim da contagem, a magia e o recomeço, em velocidade normal", "controls muted loop autoplay")}
<p>A conta agora vai de 8 a 1. O timer mostra só quando a magia vem, não qual.</p></div>
<h2>Quadros da luta</h2><div class="grid">{grid}</div>
</main></body></html>"""
    (OUT / "index.html").write_text(html, encoding="utf-8")
    print(OUT / "index.html")


if __name__ == "__main__":
    main()
