"""Builds the review page of the burning banner of the blue mummies (creator, 2026-12-22) from recordings of tests/probe_burn_banner.gd.

Usage: python tools/art/make_burn_banner_review.py MOVIE.avi EN_DIR REDUCED_DIR TITLE.png
MOVIE.avi: Movie Maker recording (30 fps, 720x1280). EN_DIR, REDUCED_DIR: `--stills` with `--lang en` and with `--reduced`.
TITLE.png: a frame of Anubis's title (tests/probe_title.gd), the fire that is reused.
"""
from pathlib import Path
import subprocess
import sys

from make_boss_fight_review import CSS

REPO = Path(__file__).resolve().parents[2]
OUT = REPO / "docs" / "art-previews" / "banner-mumias-azuis-fogo-2026-12-22"
BEFORE = REPO / "docs" / "art-previews" / "boss-fight-vs-2026-12-22" / "img" / "05_mumias_azuis.png"
FPS = 30
FIRST = 96                     # the sand curtain and the intro stay out
SLOW = (156, 236)              # the banner, from the slam-in to the last sparks
BAND = "720x330+0+190"
V = "?v=1"
STILLS = [
    (160, "01_chega", "0,1 s: chega inteiro"),
    (170, "02_pega_fogo", "0,4 s: as pontas pegam fogo"),
    (196, "03_leitura", "1,3 s: o fogo avança dos dois lados, as palavras inteiras"),
    (209, "04_queima", "1,7 s: começa a queima final"),
    (215, "05_palavras", "1,9 s: as palavras queimam junto"),
    (221, "06_retalhos", "2,1 s: sobram retalhos"),
    (224, "07_fim", "2,2 s: os últimos pedaços"),
    (230, "08_fagulhas", "2,4 s: só fagulhas"),
]

MORE_CSS = """
.pair{display:grid;grid-template-columns:1fr 1fr;gap:18px;margin:18px 0 28px}
@media(max-width:820px){.pair{grid-template-columns:1fr}}"""


def ffmpeg(*args: str) -> None:
    subprocess.run(["ffmpeg", "-y", "-v", "error", *args], check=True)


def crop(src: Path, name: str, box: str = BAND) -> None:
    subprocess.run(["magick", str(src), "-crop", box, "+repage", str(OUT / "img" / name)], check=True)


def figure(name: str, caption: str) -> str:
    return f'<figure><a href="img/{name}" target="_blank"><img src="img/{name}{V}" alt="{caption}"></a><figcaption>{caption}</figcaption></figure>'


def film(name: str, poster: str, caption: str, extra: str = "controls") -> str:
    return (f'<figure><video src="video/{name}{V}" poster="img/{poster}{V}" {extra} playsinline preload="metadata"></video>'
            f"<figcaption>{caption}</figcaption></figure>")


def main() -> None:
    movie, en, still, title = (Path(a) for a in sys.argv[1:5])
    for d in ("video", "img"):
        (OUT / d).mkdir(parents=True, exist_ok=True)
    enc = ["-c:v", "libx264", "-crf", "17", "-preset", "slow", "-pix_fmt", "yuv420p", "-movflags", "+faststart"]
    ffmpeg("-ss", f"{FIRST / FPS:.4f}", "-i", str(movie), *enc, "-c:a", "aac", "-b:a", "160k", str(OUT / "video" / "na_luta.mp4"))
    ffmpeg("-i", str(movie), "-an", "-vf", f"trim=start_frame={SLOW[0]}:end_frame={SLOW[1]},setpts=(PTS-STARTPTS)*3,crop=720:330:0:190",
           *enc, str(OUT / "video" / "de_perto_lento.mp4"))
    grid = ""
    for n, name, cap in STILLS:
        full = OUT / "img" / f"{name}_tela.png"
        ffmpeg("-i", str(movie), "-vf", f"select='eq(n,{n - 1})'", "-frames:v", "1", str(full))
        crop(full, f"{name}.png")
        if name != "03_leitura":
            full.unlink()
        grid += figure(f"{name}.png", cap)
    crop(BEFORE, "antes.png")
    crop(title, "titulo.png", "600x275+100+780")
    crop(en / "s20.png", "ingles.png")
    crop(still / "s14.png", "movimento_reduzido.png")

    html = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: o banner das múmias azuis pega fogo</title><style>{CSS}{MORE_CSS}</style></head><body><main>
<h1>O banner das múmias azuis pega fogo</h1>
<p>Gravado no próprio jogo, com som, numa luta contra Anúbis em que um robô joga. Aguarda o seu julgamento.</p>
<div class="hero">{film("na_luta.mp4", "03_leitura_tela.png", "Na luta, em velocidade normal")}
<div><h3>O que mudou</h3><ul>
<li><b>Fogo:</b> o mesmo das faixas do título do Anúbis, com a borda carbonizada, a brasa azul e o pano chamuscado. Ele entra pelos dois lados.</li>
<li><b>Leitura:</b> 1,5 s com as palavras inteiras.</li>
<li><b>Queima final:</b> em mais 1 s, faixas e palavras queimam por completo. O banner não desliza mais para fora.</li>
<li><b>Som:</b> o das Chamas do Duat, já aprovado.</li></ul>
<h3>Para jogar</h3><p>Abra o jogo com <code>-- --boss --fresh</code> no fim da linha de comando. As múmias azuis são uma das quatro maldições, sorteadas a cada 10 s.</p></div></div>
<h2>De perto, 3 vezes mais lento</h2>
{film("de_perto_lento.mp4", "01_chega.png", "Da chegada à última fagulha, sem som", "controls muted loop autoplay")}
<h2>Antes e depois</h2>
<div class="pair">{figure("antes.png", "Antes: saía deslizando, sem fogo")}{figure("03_leitura.png", "Agora")}</div>
<h2>De onde vem o fogo</h2>
<div class="pair">{figure("titulo.png", "As faixas do título do Anúbis, que você aprovou")}{figure("05_palavras.png", "O banner, com o mesmo fogo")}</div>
<h2>Quadro a quadro</h2><div class="pair">{grid}</div>
<h2>Outros casos</h2>
<div class="pair">{figure("ingles.png", "Em inglês")}{figure("movimento_reduzido.png", "Com movimento reduzido: o fogo fica parado e o banner some sem a queima")}</div>
</main></body></html>"""
    (OUT / "index.html").write_text(html, encoding="utf-8")
    print(OUT / "index.html")


if __name__ == "__main__":
    main()
