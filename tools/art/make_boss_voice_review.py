"""Builds the review page of the clean ears of Anubis, his howl on every curse and the callouts under the banners (creator,
2026-12-22), from recordings of tests/probe_vs_hud.gd.

Usage: python tools/art/make_boss_voice_review.py FIGHT.avi BOTH.avi OLD_ART_DIR
FIGHT.avi and BOTH.avi: Movie Maker recordings (30 fps, 720x1280) of `--mode vs` and `--mode both`.
OLD_ART_DIR: assets/ui/hud_b as it was before tools/art/clean_anubis_ears.py.
The "before" videos come from docs/art-previews/boss-fight-vs-2026-12-22.
"""
from pathlib import Path
import shutil
import subprocess
import sys

from PIL import Image

from make_boss_fight_review import CSS

REPO = Path(__file__).resolve().parents[2]
PREVIEWS = REPO / "docs" / "art-previews"
OUT = PREVIEWS / "boss-orelhas-uivo-2026-12-22"
BEFORE = PREVIEWS / "boss-fight-vs-2026-12-22"
ART = REPO / "assets" / "ui" / "hud_b"
FPS = 30
V = "?v=2"

FIGHT_FIRST = 36               # the sand curtain and the intro of the run stay out
POSTER = 90
CAST = (540, 890)              # frames with two casts, one howl each, for the clip of the howl
CAST_BEFORE = (16.5, 28.2)     # s in the earlier video
TOGETHER = (84, 330)           # frames of BOTH.avi: banner first, blue banner, callout first
STILLS = [
    (80, "01_normal", "Ícone normal"),
    (235, "02_perigo", "Perigo, com a sequência do jogador"),
    (322, "03_magia", "Magia, na hora do uivo"),
    (872, "04_chain_faixa", "CHAIN ×2 abaixo da faixa, na própria luta"),
    (1100, "05_mumias_azuis", "Faixa das múmias azuis"),
    (1585, "06_vantagem", "Vantagem: Ra em perigo"),
    (1700, "07_tremendo", "90 % dos pontos: perigo e tremor"),
    (1930, "08_derrota", "Derrota, na cena final"),
]
ICONS = [("portrait_anubis", "Normal"), ("reactions/anubis_vantagem", "Vantagem"), ("reactions/anubis_perigo", "Perigo"),
         ("reactions/anubis_magia", "Magia"), ("reactions/anubis_derrota", "Derrota")]

MORE_CSS = """
.pair{display:grid;grid-template-columns:1fr 1fr;gap:18px;margin:18px 0 28px}
.wide{margin:18px 0 28px}
.wide:has(video){max-width:760px}
@media(max-width:820px){.pair{grid-template-columns:1fr}}"""


def ffmpeg(*args: str) -> None:
    subprocess.run(["ffmpeg", "-y", "-v", "error", *args], check=True)


def encode(src: Path, out: str, first: float, last: float | None = None, crop: str = "") -> None:
    """Seconds first..last of a recording, with their own sound."""
    args = ["-ss", f"{first:.4f}", "-i", str(src)]
    if last is not None:
        args += ["-t", f"{last - first:.4f}"]
    if crop:
        args += ["-vf", crop]
    ffmpeg(*args, "-c:a", "aac", "-b:a", "160k", "-c:v", "libx264", "-crf", "20", "-preset", "slow", "-pix_fmt", "yuv420p",
           "-movflags", "+faststart", str(OUT / "video" / out))


def frame(src: Path, n: int, out: Path) -> None:
    ffmpeg("-ss", f"{(n + 0.5) / FPS:.4f}", "-i", str(src), "-frames:v", "1", str(out))


def icons(src: Path, out: Path) -> None:
    """The five portraits over the night of the HUD, as the game draws them."""
    sheet = Image.new("RGB", (5 * 368, 491), (30, 44, 66))
    for k, (name, _) in enumerate(ICONS):
        cell = Image.new("RGBA", (368, 491), (30, 44, 66, 255))
        for part, off in (("_shadow", (14, 18)), ("", (0, 0)), ("_halo_1", (0, 0))):
            im = Image.open(src / f"{name}{part}.png").convert("RGBA")
            cell.alpha_composite(im.crop((0, 0, 368 - off[0], min(im.height, 491 - off[1]))), off)
        sheet.paste(cell.convert("RGB"), (k * 368, 0))
    sheet.save(out)


def figure(name: str, caption: str) -> str:
    return f'<figure><a href="img/{name}" target="_blank"><img src="img/{name}{V}" alt="{caption}"></a><figcaption>{caption}</figcaption></figure>'


def film(name: str, caption: str) -> str:
    return (f'<figure><video src="video/{name}.mp4{V}" poster="img/{name}.png{V}" controls playsinline preload="metadata"></video>'
            f"<figcaption>{caption}</figcaption></figure>")


def main() -> None:
    fight, both, old_art = (Path(a) for a in sys.argv[1:4])
    img = OUT / "img"
    for d in ("video", "img"):
        shutil.rmtree(OUT / d, ignore_errors=True)
        (OUT / d).mkdir(parents=True)
    old_fight = BEFORE / "video" / "luta_inteira.mp4"
    top = "crop=720:560:0:0"
    encode(fight, "luta_inteira.mp4", FIGHT_FIRST / FPS)
    encode(fight, "uivo.mp4", CAST[0] / FPS, CAST[1] / FPS, top)
    encode(old_fight, "uivo_antes.mp4", *CAST_BEFORE, top)
    encode(both, "aviso_e_faixa.mp4", TOGETHER[0] / FPS, TOGETHER[1] / FPS, top)
    for name in ("uivo", "uivo_antes", "aviso_e_faixa"):   # their own first frame: the page does not jump when they play
        frame(OUT / "video" / f"{name}.mp4", 0, img / f"{name}.png")
    frame(fight, POSTER, img / "luta_inteira.png")
    icons(old_art, img / "icones_antes.png")
    icons(ART, img / "icones_agora.png")
    shutil.copyfile(BEFORE / "img" / "aviso_por_cima.png", img / "aviso_antes.png")
    ffmpeg("-ss", f"{112.5 / FPS:.4f}", "-i", str(both), "-vf", top, "-frames:v", "1", str(img / "aviso_agora.png"))
    grid = ""
    for n, name, cap in STILLS:
        frame(fight, n, img / f"{name}.png")
        grid += figure(f"{name}.png", cap)

    html = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: orelhas limpas e uivo de Anúbis</title><style>{CSS}{MORE_CSS}</style></head><body><main>
<h1>Orelhas limpas, uivo a cada magia e CHAIN abaixo da faixa</h1>
<p>Gravado no próprio jogo, com som. A luta está inteira e sem cortes: um robô joga e faz todos os pontos. Aguarda o seu julgamento.</p>
<div class="hero">{film("luta_inteira", "Luta inteira: da entrada de Anúbis até a vitória")}
<div><h3>O que mudou</h3><ul>
<li><b>Orelhas:</b> o branco saiu dos cinco ícones de Anúbis que o tinham. O de vitória já era limpo.</li>
<li><b>Uivo:</b> a cada magia, Anúbis solta o uivo que é dele na sequência de 4.</li>
<li><b>CHAIN:</b> quando vem junto com uma faixa, abre logo abaixo dela.</li></ul>
<h3>Para jogar</h3><p>Abra o jogo com <code>-- --boss --fresh</code> no fim da linha de comando. O seu save não é tocado.</p></div></div>
<h2>As orelhas</h2>
<div class="wide">{figure("icones_antes.png", "Antes: normal, vantagem, perigo, magia e derrota")}</div>
<div class="wide">{figure("icones_agora.png", "Agora")}</div>
<h2>O uivo na magia</h2>
<div class="pair">{film("uivo_antes", "Antes: só o som da magia")}{film("uivo", "Agora: o uivo junto com o som da magia")}</div>
<h2>CHAIN junto com a faixa</h2>
<div class="pair">{figure("aviso_antes.png", "Antes: o CHAIN escondia o texto")}{figure("aviso_agora.png", "Agora: abre logo abaixo")}</div>
<div class="wide">{film("aviso_e_faixa", "Com a faixa vermelha, com a azul e com o CHAIN chegando antes da faixa. Avisos chamados de propósito, para mostrar os três casos")}</div>
<h2>Quadros da luta</h2><div class="grid">{grid}</div>
</main></body></html>"""
    (OUT / "index.html").write_text(html, encoding="utf-8")
    print(OUT / "index.html")


if __name__ == "__main__":
    main()
