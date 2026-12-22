"""Builds the review page of the results poster (creator, 2026-12-22) from recordings of tests/probe_results.gd.

Usage: python tools/art/make_results_review.py FRAMES_DIR BEFORE_DIR TALL.png PANEL.png EN.png
FRAMES_DIR: Movie Maker frames f%08d.png + f.wav (30 fps, 720x1280) of `--show free,won,lost,record,over`.
BEFORE_DIR: res_won.png, res_lost.png, res_endless.png, the old screens.
"""
from pathlib import Path
import shutil
import subprocess
import sys

from make_boss_fight_review import CSS

REPO = Path(__file__).resolve().parents[2]
OUT = REPO / "docs" / "art-previews" / "resultados-cartaz-2026-12-22"
FPS = 30
V = "?v=1"
CLIPS = [                      # name, first frame, last frame, still
    ("libertou", 56, 206, 200),
    ("tres_estrelas", 266, 392, 388),
    ("derrota", 452, 578, 570),
    ("recorde", 638, 794, 788),
    ("sem_recorde", 854, 992, 986),
]

MORE_CSS = """
.trio{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:22px;align-items:start;margin-top:20px}
.side{display:grid;grid-template-columns:repeat(2,minmax(0,1fr)) minmax(0,1.1fr);gap:26px;align-items:start;margin-top:20px}
@media(max-width:820px){.trio,.side{grid-template-columns:1fr}}"""


def main() -> None:
    frames, before, tall, panel, english = (Path(a) for a in sys.argv[1:6])
    for d in ("video", "img"):
        (OUT / d).mkdir(parents=True, exist_ok=True)
    for name, a, b, still in CLIPS:
        subprocess.run(["ffmpeg", "-y", "-v", "error", "-framerate", str(FPS), "-start_number", str(a), "-i", str(frames / "f%08d.png"),
                        "-ss", f"{a / FPS:.4f}", "-i", str(frames / "f.wav"), "-frames:v", str(b - a), "-t", f"{(b - a) / FPS:.4f}",
                        "-c:v", "libx264", "-crf", "17", "-preset", "slow", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "160k",
                        "-movflags", "+faststart", str(OUT / "video" / f"{name}.mp4")], check=True)
        shutil.copyfile(frames / f"f{still:08d}.png", OUT / "img" / f"{name}.png")
    for src, name in [(before / "res_won.png", "antes_vitoria.png"), (before / "res_lost.png", "antes_derrota.png"), (before / "res_endless.png", "antes_fim.png"),
                      (tall, "tela_alta.png"), (panel, "conquistas.png"), (english, "ingles.png")]:
        shutil.copyfile(src, OUT / "img" / name)

    def pic(name: str, cap: str) -> str:
        return f'<figure><a href="img/{name}.png" target="_blank"><img src="img/{name}.png{V}" alt="{cap}"></a><figcaption>{cap}</figcaption></figure>'

    def film(name: str, cap: str) -> str:
        return (f'<figure><video src="video/{name}.mp4{V}" poster="img/{name}.png{V}" controls playsinline preload="metadata"></video>'
                f"<figcaption>{cap}</figcaption></figure>")

    html = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: telas de resultado</title><style>{CSS}{MORE_CSS}</style></head><body><main>
<h1>Telas de resultado: o cartaz</h1>
<p>A opção que você escolheu, agora nas três telas do jogo. Gravado no próprio jogo, com som. Aguarda o seu julgamento.</p>
<h2>Vitória que liberta um deus</h2>
<div class="side">{pic("antes_vitoria", "Antes")}{film("libertou", "Agora: Provação de Ra, 2 estrelas, Anúbis livre")}
<div><h3>O que mudou</h3><ul>
<li><b>Deus:</b> a arte de vitória entra batendo e vira o destaque.</li>
<li><b>Estrelas:</b> viram ouro uma a uma, cada uma com o que ela pede.</li>
<li><b>Rodapé:</b> o resultado que decidiu as estrelas, os pontos e o ouro, contando.</li>
<li><b>Deus libertado:</b> entra ao lado, no lugar da linha pequena do fim.</li>
<li><b>Um toque</b> na tela pula a animação.</li></ul></div></div>
<h2>Vitória com 3 estrelas</h2>
<div class="side">{film("tres_estrelas", "Fase por tempo: cada estrela mostra o limite")}{pic("tela_alta", "Celular 20:9")}{pic("ingles", "Em inglês, com o texto no maior tamanho")}</div>
<h2>Derrota na Jornada</h2>
<div class="side">{pic("antes_derrota", "Antes")}{film("derrota", "Agora")}
<div><h3>O que mudou</h3><ul><li><b>Clima:</b> a noite fica vinho, sem raios, com a arte de derrota.</li>
<li><b>Progresso:</b> virou uma barra que enche até onde você chegou.</li>
<li><b>Areia:</b> desce e se amontoa atrás dos botões, como diz o título.</li></ul></div></div>
<h2>Fim do Infinito</h2>
<div class="trio">{pic("antes_fim", "Antes")}{film("recorde", "Agora, com recorde: o número passa o antigo e só então a festa começa")}{film("sem_recorde", "Agora, sem recorde")}</div>
<h2>Conquistas da partida</h2>
<div class="side">{pic("conquistas", "A lista aberta pela seta, como já era. Agora abre para cima, sem cobrir os botões")}</div>
</main></body></html>"""
    (OUT / "index.html").write_text(html, encoding="utf-8")
    print(OUT / "index.html")


if __name__ == "__main__":
    main()
