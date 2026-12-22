"""Builds the review page of the three sound kits of the results posters (creator, 2026-12-22).

Usage: python tools/art/make_results_sfx_review.py FRAMES_ROOT
FRAMES_ROOT/m{a,b,c}: Movie Maker frames f%08d.png + f.wav (30 fps, 720x1280) and FRAMES_ROOT/m{a,b,c}.log, of
`tests/probe_results.gd -- --kit K --show record,hair,double,over,free,won,lost`.
video/no_jogo.mp4 is the game after the pick (kit C), filmed without --kit.
"""
from pathlib import Path
import re
import shutil
import subprocess
import sys

from make_boss_fight_review import CSS

REPO = Path(__file__).resolve().parents[2]
OUT = REPO / "docs" / "art-previews" / "resultados-sons-2026-12-22"
FPS = 30
V = "?v=1"
KITS = [("a", "Ouro e Papel", "O que está no cartaz: papelão batido, papel rasgando, ouro martelado e moedas. Os pontos sobem como cartas passando no dedo e viram moedas ao passar do recorde."),
        ("b", "Tambor e Sistro", "Uma procissão de templo: tambor, címbalos de dedo e chocalho de metal. Os pontos sobem em toques de tambor e ganham címbalo e chocalho ao passar do recorde."),
        ("c", "Harpa do Nilo", "A harpa dos matches, com flauta e sinos. Os pontos sobem em cordas abafadas e as cordas se soltam, com sino, ao passar do recorde.")]
FULL = ["record", "free", "won", "lost"]                # joined, in this order, in the video of each kit
ROWS = [("record", "Recorde batido", "12.840 sobre 9.950"), ("hair", "Recorde batido por pouco", "10.010 sobre 9.950: a subida dourada leva 0,37 s"),
        ("double", "Recorde batido por muito", "21.300 sobre 9.950: a subida dourada leva 2 s"), ("over", "Sem recorde", "Só a contagem comum, e a areia"),
        ("free", "Vitória que liberta um deus", "Estrelas, ouro e a chegada do Anúbis"), ("won", "Vitória com 3 estrelas", "Cada estrela soa mais alto que a anterior"),
        ("lost", "Derrota na Jornada", "O retrato, o título e a areia")]
STILL = {"record": 4.4, "hair": 4.0, "double": 5.6, "over": 4.2, "free": 4.6, "won": 3.9, "lost": 3.8}
SOUNDS = [("slam", "Deus bate na tela"), ("title", "Faixa do título"), ("star_1", "Estrela 1"), ("star_2", "Estrela 2"), ("star_3", "Estrela 3"), ("freed", "Deus libertado"),
          ("count_0", "Pontos, um tique"), ("pass", "Passou do recorde"), ("gold_0", "Pontos em ouro, um tique"), ("record", "Novo recorde"), ("coin", "Ouro ganho"), ("sand", "Areia")]

MORE_CSS = """
.trio{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:24px;align-items:start;margin-top:18px}
.trio h3 b{color:#fff;background:#6a3a4e;padding:0 11px;margin-right:8px}.trio p{font-size:16px;margin:12px 0 0}
table{border-collapse:collapse;width:100%;max-width:820px;margin-top:16px}td,th{padding:7px 10px;text-align:left;border-bottom:1px solid #cdb9a6}
th{font:700 20px Bar,sans-serif}button{font:700 17px Bar,sans-serif;min-width:92px;min-height:44px;padding:6px 14px;border:0;background:#1d5559;color:#fbe9d2;cursor:pointer}
button:hover{background:#28737a}button:focus-visible{outline:3px solid #c0573a;outline-offset:2px}
@media(max-width:820px){.trio{grid-template-columns:1fr}td,th{padding:7px 4px}button{min-width:0}}"""


def ffmpeg(*args: str) -> None:
    subprocess.run(["ffmpeg", "-y", "-v", "error", *args], check=True)


def main() -> None:
    root = Path(sys.argv[1])
    for d in ("video", "img"):
        (OUT / d).mkdir(parents=True, exist_ok=True)
    enc = ["-c:v", "libx264", "-crf", "18", "-preset", "slow", "-pix_fmt", "yuv420p", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart"]
    for k, _, _ in KITS:
        src = root / f"m{k}"
        marks = [(n, int(f)) for n, f in re.findall(r"mark (\w+) frame=(\d+)", (root / f"m{k}.log").read_text(encoding="utf-8", errors="replace"))]
        gap = 58                                        # the next game opens in the last frames of a take
        for (name, a), (_, b) in zip(marks, marks[1:]):
            a -= 4
            b -= 4 + (gap if name != marks[-2][0] else 0)
            ffmpeg("-framerate", str(FPS), "-start_number", str(a), "-i", str(src / "f%08d.png"), "-ss", f"{a / FPS:.4f}", "-i", str(src / "f.wav"),
                   "-frames:v", str(b - a), "-t", f"{(b - a) / FPS:.4f}", *enc, str(OUT / "video" / f"{k}_{name}.mp4"))
            shutil.copyfile(src / f"f{a + 4 + int(STILL[name] * FPS):08d}.png", OUT / "img" / f"{k}_{name}.png")
        ins = [x for n in FULL for x in ("-i", str(OUT / "video" / f"{k}_{n}.mp4"))]
        graph = "".join(f"[{i}:v][{i}:a]" for i in range(len(FULL))) + f"concat=n={len(FULL)}:v=1:a=1[v][a]"
        ffmpeg(*ins, "-filter_complex", graph, "-map", "[v]", "-map", "[a]", *enc, str(OUT / "video" / f"kit_{k}.mp4"))

    def film(name: str, poster: str, cap: str) -> str:
        return (f'<figure><video src="video/{name}.mp4{V}" poster="img/{poster}.png{V}" controls playsinline preload="metadata"></video>'
                f"<figcaption>{cap}</figcaption></figure>")

    tops = "".join(f'<section><h3><b>{k.upper()}</b>{n}</h3>{film("kit_" + k, k + "_record", "Recorde, vitória com o Anúbis livre, 3 estrelas e derrota")}<p>{d}</p></section>' for k, n, d in KITS)
    rows = "".join(f'<h2>{t}</h2><p>{d}</p><div class="trio">' + "".join(film(f"{k}_{r}", f"{k}_{r}", f"{k.upper()}, {n}") for k, n, _ in KITS) + "</div>" for r, t, d in ROWS)
    table = "".join(f"<tr><td>{t}</td>" + "".join(f'<td><button data-s="audio/{k}_{s}.wav" aria-label="Ouvir {t}, kit {k.upper()}">Ouvir {k.upper()}</button></td>' for k, _, _ in KITS) + "</tr>" for s, t in SOUNDS)
    html = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: sons dos resultados</title><style>{CSS}{MORE_CSS}</style></head><body><main>
<h1>Sons das telas de resultado</h1>
<p>Você escolheu o kit C, "Harpa do Nilo". Ele já está no jogo.</p>
<div class="hero">{film("no_jogo", "no_jogo", "O jogo com os sons dele: recorde, sem recorde, vitória com o Anúbis livre, 3 estrelas e derrota")}</div>
<h2>Os três kits</h2>
<div class="trio">{tops}</div>
{rows}
<h2>Cada som sozinho</h2><table><tr><th>Momento</th>{"".join(f"<th>{k.upper()}</th>" for k, _, _ in KITS)}</tr>{table}</table>
<script>let now;document.querySelectorAll("button[data-s]").forEach(b=>b.onclick=()=>{{if(now)now.pause();now=new Audio(b.dataset.s);now.play()}});
document.querySelectorAll("video").forEach(v=>v.onplay=()=>document.querySelectorAll("video").forEach(o=>o!==v&&o.pause()));</script>
</main></body></html>"""
    (OUT / "index.html").write_text(html, encoding="utf-8")
    print(OUT / "index.html")


if __name__ == "__main__":
    main()
