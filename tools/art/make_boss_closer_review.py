"""Builds the review page of the fight icons brought closer, clear of the score and goal cards (creator, 2026-12-22), from a
recording of tests/probe_vs_hud.gd.

Usage: python tools/art/make_boss_closer_review.py FIGHT.avi FRAME CAPTION [FRAME CAPTION ...]
FIGHT.avi: Movie Maker recording (30 fps, 720x1280) of `--mode vs`. FRAME CAPTION: the stills of the page.
The "before" pictures come from docs/art-previews/boss-orelhas-uivo-2026-12-22.
"""
from pathlib import Path
import shutil
import subprocess
import sys

from make_boss_fight_review import CSS

REPO = Path(__file__).resolve().parents[2]
PREVIEWS = REPO / "docs" / "art-previews"
OUT = PREVIEWS / "boss-icones-mais-perto-2026-12-22"
BEFORE = PREVIEWS / "boss-orelhas-uivo-2026-12-22" / "img"
FPS = 30
FIRST = 36                     # the sand curtain and the intro of the run stay out
TOP = "crop=720:300:0:0"
V = "?v=1"
PAIRS = [("01_normal.png", 80, "normal"), ("03_magia.png", 322, "magia")]

MORE_CSS = """
.pair{display:grid;grid-template-columns:1fr 1fr;gap:18px;margin:18px 0 28px}
@media(max-width:820px){.pair{grid-template-columns:1fr}}"""


def ffmpeg(*args: str) -> None:
    subprocess.run(["ffmpeg", "-y", "-v", "error", *args], check=True)


def frame(src: Path, n: int, out: Path, crop: str = "null") -> None:
    ffmpeg("-ss", f"{(n + 0.5) / FPS:.4f}", "-i", str(src), "-frames:v", "1", "-vf", crop, str(out))


def figure(name: str, caption: str) -> str:
    return f'<figure><a href="img/{name}" target="_blank"><img src="img/{name}{V}" alt="{caption}"></a><figcaption>{caption}</figcaption></figure>'


def main() -> None:
    fight = Path(sys.argv[1])
    stills = [(int(n), cap) for n, cap in zip(sys.argv[2::2], sys.argv[3::2])]
    img = OUT / "img"
    for d in ("video", "img"):
        shutil.rmtree(OUT / d, ignore_errors=True)
        (OUT / d).mkdir(parents=True)
    ffmpeg("-ss", f"{FIRST / FPS:.4f}", "-i", str(fight), "-c:a", "aac", "-b:a", "160k", "-c:v", "libx264", "-crf", "20",
           "-preset", "slow", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(OUT / "video" / "luta_inteira.mp4"))
    frame(fight, 90, img / "luta_inteira.png")
    pairs = ""
    for old, n, icon in PAIRS:
        ffmpeg("-i", str(BEFORE / old), "-vf", TOP, str(img / f"antes_{icon}.png"))
        frame(fight, n, img / f"agora_{icon}.png", TOP)
        pairs += f'<div class="pair">{figure(f"antes_{icon}.png", f"Antes, ícone {icon}")}{figure(f"agora_{icon}.png", f"Agora, ícone {icon}")}</div>'
    grid = ""
    for k, (n, cap) in enumerate(stills):
        frame(fight, n, img / f"{k + 1:02d}.png")
        grid += figure(f"{k + 1:02d}.png", cap)
    html = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: ícones da luta mais perto</title><style>{CSS}{MORE_CSS}</style></head><body><main>
<h1>Ícones mais perto, sem cobrir os cartões</h1>
<p>Gravado no próprio jogo, com som. A luta está inteira e sem cortes: um robô joga e faz todos os pontos. Aguarda o seu julgamento.</p>
<div class="hero"><figure><video src="video/luta_inteira.mp4{V}" poster="img/luta_inteira.png{V}" controls playsinline preload="metadata"></video>
<figcaption>Luta inteira: da entrada de Anúbis até a vitória</figcaption></figure>
<div><h3>O que mudou</h3><ul>
<li><b>Anúbis:</b> 52 px para a esquerda. As orelhas saíram do cartão da meta.</li>
<li><b>Rá:</b> 18 px para a direita. O sol saiu do cartão de pontos.</li>
<li><b>Timer:</b> andou junto com Anúbis.</li>
<li><b>+pontos:</b> sobe um pouco mais alto, no vão entre os dois.</li></ul>
<h3>Para jogar</h3><p>Abra o jogo com <code>-- --boss --fresh</code> no fim da linha de comando. O seu save não é tocado.</p></div></div>
<h2>Antes e agora</h2>{pairs}
<h2>Quadros da luta</h2><div class="grid">{grid}</div>
</main></body></html>"""
    (OUT / "index.html").write_text(html, encoding="utf-8")
    print(OUT / "index.html")


if __name__ == "__main__":
    main()
