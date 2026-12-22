"""Builds the review page of the boss fight (GDD 8.4) from a Movie Maker recording of tests/probe_boss.gd.

Frames: captures/boss/final/f%08d.png + f.wav (30 fps, 720x1280). Two board resets of the probe are cut out of the video.
"""
from pathlib import Path
import shutil
import subprocess

REPO = Path(__file__).resolve().parents[2]
SRC = REPO / "captures" / "boss" / "final"
OUT = REPO / "docs" / "art-previews" / "boss-fight-anubis-2026-12-21"
FPS = 30
KEEP = [(36, 667), (700, 827), (858, 1059)]   # frames kept in the main video
SLOW = (912, 1012)                            # defeat scene, for the slow version
STILLS = [
    (62, "01_entrada_impacto", "Anúbis entra batendo; Ra cede espaço"),
    (72, "02_frente_a_frente", "Os dois ícones frente a frente"),
    (116, "03_magia_cometas", "Ícone de magia por 1,5 s; a maldição sai das mãos"),
    (150, "04_queimando", "Maldição 1: 2 blocos queimam"),
    (182, "05_vira_metal", "Depois de 2 s viram metal"),
    (268, "06_fileira_enfaixada", "Maldição 2: fileira enfaixada por 4 s"),
    (430, "07_chamado_armado", "Maldição 3 armada: brasas e a carta com “?”"),
    (471, "08_mumias_vermelhas", "Match de 3 chama 3 múmias vermelhas"),
    (575, "09_mumias_azuis", "Maldição 4: 2 múmias azuis em chamas"),
    (768, "10_perigo_sequencia", "Sequência de 4 matches: Anúbis em perigo"),
    (880, "11_tremendo_90", "90 % dos pontos: perigo e tremor"),
    (936, "12_final_recuo", "Cena final: Ra recua e junta magia"),
    (946, "13_final_colisao", "A colisão"),
    (956, "14_final_pedacos", "O ícone de Anúbis se parte"),
    (976, "15_final_vitoria", "Ra no ícone de vitória"),
    (1040, "16_resultado", "A vitória da fase"),
]
V = "?v=1"

CSS = """@font-face{font-family:Bar;src:url(../auditoria-comercial-2026-12-21/fonts/BarlowCondensed_700Bold.ttf)}
*{box-sizing:border-box}body{margin:0;background:#efe3d3;color:#2c1a22;font:17px/1.5 Georgia,serif}
main{max-width:1240px;margin:auto;padding:44px 28px 70px}
h1{font-size:clamp(30px,4vw,46px);line-height:1.1;margin:0 0 12px;font-weight:600}
h2{font-size:29px;margin:56px 0 8px;padding-top:20px;border-top:3px solid #6a3a4e}
h3{font:700 25px/1.15 Bar,sans-serif;margin:0 0 6px}
p,li{max-width:70ch}p{margin:0 0 14px}figure{margin:0}figcaption{font-size:14px;margin-top:7px;color:#6a4a55}
video,img{display:block;width:100%;background:#1b1016}
.hero{display:grid;grid-template-columns:minmax(260px,430px) 1fr;gap:36px;align-items:start;margin-top:22px}
.grid{display:grid;grid-template-columns:repeat(4,1fr);gap:18px;margin-top:20px}
@media(max-width:820px){.hero{grid-template-columns:1fr}.grid{grid-template-columns:1fr 1fr}}"""


def ffmpeg(*args: str) -> None:
    subprocess.run(["ffmpeg", "-y", "-v", "error", *args], check=True)


def videos() -> None:
    (OUT / "video").mkdir(parents=True, exist_ok=True)
    parts, labels = [], ""
    for i, (a, b) in enumerate(KEEP):
        parts.append(f"[0:v]trim=start_frame={a}:end_frame={b},setpts=PTS-STARTPTS[v{i}]")
        parts.append(f"[1:a]atrim=start={a / FPS:.4f}:end={b / FPS:.4f},asetpts=PTS-STARTPTS[a{i}]")
        labels += f"[v{i}][a{i}]"
    graph = ";".join(parts) + f";{labels}concat=n={len(KEEP)}:v=1:a=1[v][a]"
    enc = ["-c:v", "libx264", "-crf", "17", "-preset", "slow", "-pix_fmt", "yuv420p", "-movflags", "+faststart"]
    ffmpeg("-framerate", str(FPS), "-start_number", "0", "-i", str(SRC / "f%08d.png"), "-i", str(SRC / "f.wav"),
           "-filter_complex", graph, "-map", "[v]", "-map", "[a]", *enc, "-c:a", "aac", "-b:a", "160k",
           str(OUT / "video" / "boss_fight_anubis.mp4"))
    ffmpeg("-framerate", "12", "-start_number", str(SLOW[0]), "-i", str(SRC / "f%08d.png"),
           "-frames:v", str(SLOW[1] - SLOW[0]), *enc, str(OUT / "video" / "cena_final_lenta.mp4"))


def page() -> None:
    (OUT / "img").mkdir(parents=True, exist_ok=True)
    figs = ""
    for n, name, cap in STILLS:
        shutil.copyfile(SRC / f"f{n:08d}.png", OUT / "img" / f"{name}.png")
        figs += f'<figure><a href="img/{name}.png" target="_blank"><img src="img/{name}.png{V}" alt="{cap}"></a><figcaption>{cap}</figcaption></figure>'
    html = f"""<!doctype html><html lang="pt-br"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Egistone: boss fight contra Anúbis</title><style>{CSS}</style></head><body><main>
<h1>Boss fight: Ra contra Anúbis</h1>
<p>Gravado no próprio jogo, com som. As jogadas são de um robô e o vídeo tem dois cortes, onde o tabuleiro e os pontos foram
ajustados para mostrar cada momento. A luta ainda não entrou no jogo normal: aguarda o seu julgamento.</p>
<div class="hero"><figure><video src="video/boss_fight_anubis.mp4{V}" poster="img/02_frente_a_frente.png{V}" controls playsinline preload="metadata"></video>
<figcaption>Luta completa: entrada, as 4 maldições, o perigo, os 90 % e a cena final</figcaption></figure>
<div><h3>O que reage a quê</h3><ul>
<li>Anúbis conjura a cada 10 s e fica no ícone de magia por 1,5 s. A linha embaixo dele mostra o tempo até a próxima.</li>
<li>A maldição viaja do ícone até o tabuleiro. O impacto treme a tela e põe Ra no ícone de perigo; Anúbis passa para vantagem.</li>
<li>Cada match seu vira uma luz que acerta o ícone de Anúbis e o empurra, mais forte com mais pontos.</li>
<li>Mais de 3 matches seguidos põem Anúbis em perigo.</li>
<li>Com 90 % dos pontos ele fica em perigo e treme até o fim.</li></ul>
<h3>Para jogar</h3><p>Abra o jogo com <code>-- --boss</code> no fim da linha de comando: ele entra direto nesta luta.</p></div></div>
<h2>A cena final em câmera lenta</h2>
<div class="hero"><figure><video src="video/cena_final_lenta.mp4{V}" controls playsinline muted loop autoplay preload="metadata"></video>
<figcaption>2,5 vezes mais lenta, sem som</figcaption></figure>
<div><p>Os dois ícones saem do topo e se encontram no meio. Ra recua, junta magia e avança. No choque a imagem congela por um
instante, a rachadura cobre o ícone de Anúbis, e ele voa em pedaços da própria figura.</p></div></div>
<h2>Quadros</h2><div class="grid">{figs}</div>
</main></body></html>"""
    (OUT / "index.html").write_text(html, encoding="utf-8")


if __name__ == "__main__":
    videos()
    page()
    print(OUT / "index.html")
