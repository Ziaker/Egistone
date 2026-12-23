"""Builds the page of the comets of the blue mummies in the game (creator's pick, 2026-12-22) from a recording of
tests/probe_vs_hud.gd (`--mode vs`). The clip of how it was before (video/antes.mp4, img/antes.png) stays in the page's folder.

Usage: python tools/art/make_blue_magic_review.py FIGHT.avi CAST [CAST ...]
FIGHT.avi: Movie Maker, 30 fps, 720x1280. CAST: frame of each "cast_N_blue" mark that the probe prints.
"""
from pathlib import Path
import subprocess
import sys

from make_boss_fight_review import CSS

REPO = Path(__file__).resolve().parents[2]
OUT = REPO / "docs" / "art-previews" / "magia-mumias-azuis-2026-12-22"
FPS = 30
V = "?v=4"
TOP = "crop=720:1000:0:0"
AROUND = (-15, 105)           # frames of a clip round the cast
SLOW = (8, 48)                # from the hands to the banner
STILLS = [(18, "Saem das mãos"), (24, "Passam na frente do HUD"), (28, "Explodem na coluna de cada múmia"), (33, "O anúncio abre junto, atrás das chamas")]
MORE_CSS = """
.row{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:22px;align-items:start;margin-top:18px}
@media(max-width:820px){.row{grid-template-columns:1fr}}"""


def ffmpeg(*args: str) -> None:
    subprocess.run(["ffmpeg", "-y", "-v", "error", *args], check=True)


def clip(src: Path, out: str, a: int, b: int, slow: int = 1) -> None:
    args = ["-ss", f"{a / FPS:.4f}", "-t", f"{(b - a) / FPS:.4f}", "-i", str(src), "-vf", f"{TOP},setpts={slow}*PTS"]
    args += ["-an"] if slow > 1 else ["-c:a", "aac", "-b:a", "160k"]
    ffmpeg(*args, "-c:v", "libx264", "-crf", "20", "-preset", "slow", "-pix_fmt", "yuv420p", "-movflags", "+faststart", str(OUT / "video" / out))


def frame(src: Path, n: int, out: str) -> None:
    ffmpeg("-ss", f"{(n + 0.5) / FPS:.4f}", "-i", str(src), "-vf", TOP, "-frames:v", "1", str(OUT / "img" / out))


def film(name: str, caption: str, extra: str = "controls") -> str:
    return (f'<figure><video src="video/{name}.mp4{V}" poster="img/{name}.png{V}" {extra} playsinline preload="metadata"></video>'
            f"<figcaption>{caption}</figcaption></figure>")


def main() -> None:
    fight, casts = Path(sys.argv[1]), [int(x) for x in sys.argv[2:]]
    for old in (*(OUT / "video").glob("*.mp4"), *(OUT / "img").glob("*.png")):
        if old.stem != "antes":
            old.unlink()
    last = casts[-1]
    films = ""
    for i, c in enumerate(casts):
        clip(fight, f"luta_{i + 1}.mp4", c + AROUND[0], c + AROUND[1])
        frame(fight, c + STILLS[2][0], f"luta_{i + 1}.png")
        films += film(f"luta_{i + 1}", f"Na luta, magia {i + 1}, com som")
    clip(fight, "lento.mp4", last + SLOW[0], last + SLOW[1], 4)
    frame(fight, last + STILLS[1][0], "lento.png")
    grid = ""
    for k, (n, cap) in enumerate(STILLS):
        frame(fight, last + n, f"quadro_{k + 1}.png")
        grid += f'<figure><img src="img/quadro_{k + 1}.png{V}" alt="{cap}"><figcaption>{cap}</figcaption></figure>'
    html = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: cometas das múmias azuis</title><style>{CSS}{MORE_CSS}</style></head><body><main>
<h1>Os cometas das múmias azuis, no jogo</h1>
<p>Opção escolhida pelo criador. Gravado numa luta de verdade: um robô joga e nada é forçado.</p>
<div class="row">{films}{film("lento", "Quatro vezes mais lento", "controls muted loop autoplay")}</div>
<h2>Como funciona</h2><ul>
<li>Um jato de chama soa quando os cometas saem das mãos.</li>
<li>Cada cometa explode na coluna em que a múmia vai cair, e ela sai da explosão.</li>
<li>A tela fica escurecida até a explosão. O anúncio abre junto com ela, atrás das chamas.</li>
<li>Com a pilha alta, a explosão fica no mesmo lugar e a múmia aparece logo acima da pilha.</li>
<li>Na pausa os cometas param. Na câmera lenta de uma mira, eles também ficam lentos.</li></ul>
<h2>Antes</h2><div class="row">{film("antes", "Os cometas passavam atrás dos retratos")}</div>
<h2>Quadros</h2><div class="grid">{grid}</div>
</main></body></html>"""
    (OUT / "index.html").write_text(html, encoding="utf-8")
    print(OUT / "index.html")


if __name__ == "__main__":
    main()
