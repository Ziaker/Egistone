"""Builds the audition page for the 3 card-SELECTION sound options (A/B/C) with in-game videos.

Inputs:
  docs/art-previews/card-select-sfx/option_{a_selo,b_pedra,c_asa}.wav + metrics.json (tools/audio/card_select_sfx.py)
  captures/card_select_sfx/{A,B,C}/f%08d.png + f.wav (tests/probe_card_select_sfx.gd --option X, Movie Maker)
Outputs (in docs/art-previews/card-select-sfx/):
  ingame_a_selo.mp4, ingame_b_pedra.mp4, ingame_c_asa.mp4 (450x800, 30 fps, H.264 + AAC 48 kHz stereo)
  poster_ingame.png, contato_ingame.png, espectrogramas.png, index.html

Run: python tools/art/make_card_select_sfx_review.py
"""
import base64
import json
import os
import re
import subprocess
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "docs", "art-previews", "card-select-sfx")
CAP = os.path.join(ROOT, "captures", "card_select_sfx")

BG = (20, 14, 9)
PANEL = (30, 21, 14)
BORDER = (74, 58, 44)
GOLD = (242, 176, 74)
CREAM = (246, 234, 208)
DIM = (205, 191, 159)

FONT_TITLE = os.path.join(ROOT, "assets", "fonts", "YoungSerif-Regular.ttf")
FONT_BODY = os.path.join(ROOT, "assets", "fonts", "Jura-Medium.ttf")

TRIM_START = 72
TRIM_COUNT = 134
# Movie Maker's audio track runs ~23 ms ahead of the PNG frames (measured by cross-correlating the candidate with
# the click on frame 140); start the audio 23 ms earlier so the selection sound lands exactly on the click frame.
AUDIO_OFFSET = TRIM_START / 30.0 - 0.023


def font(path, size):
    return ImageFont.truetype(path, size)


def wrap_px(draw, text, fnt, max_w):
    lines, cur = [], ""
    for word in text.split():
        trial = (cur + " " + word).strip()
        if not cur or draw.textlength(trial, font=fnt) <= max_w:
            cur = trial
        else:
            lines.append(cur)
            cur = word
    if cur:
        lines.append(cur)
    return lines


def run(cmd):
    subprocess.run(cmd, check=True)


def encode_ingame(opt, out_name):
    src = os.path.join(CAP, opt, "f%08d.png")
    wav = os.path.join(CAP, opt, "f.wav")
    dst = os.path.join(OUT, out_name)
    run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-framerate", "30", "-start_number", str(TRIM_START),
         "-i", src, "-ss", "%.6f" % AUDIO_OFFSET, "-i", wav, "-frames:v", str(TRIM_COUNT),
         "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2", "-shortest", "-movflags", "+faststart", dst])


def lufs_peak(path):
    p = subprocess.run(["ffmpeg", "-hide_banner", "-nostats", "-i", path, "-filter_complex", "ebur128=peak=true", "-f", "null", "-"],
                       capture_output=True, text=True, encoding="utf-8", errors="replace")
    text = p.stderr
    i_m = re.findall(r"I:\s+(-?[0-9.]+)\s+LUFS", text)
    p_m = re.findall(r"Peak:\s+(-?[0-9.]+)\s+dBFS", text)
    return (float(i_m[-1]) if i_m else None, float(p_m[-1]) if p_m else None)


def make_poster():
    src = os.path.join(CAP, "A", "f%08d.png" % 148)   # 2.53 s into the clip: chosen raised, shards flying
    Image.open(src).convert("RGB").save(os.path.join(OUT, "poster_ingame.png"))


def make_espectrogramas():
    import numpy as np
    import matplotlib
    matplotlib.use("Agg")
    import matplotlib.pyplot as plt
    from scipy import signal
    import wave

    items = [("current_pick.wav", "Atual — sun_full 1,15× −4 dB (1,04 s, ataque lento)"),
             ("option_a_selo.wav", "A — Selo Dourado (0,90 s)"),
             ("option_b_pedra.wav", "B — Pedra Rachando (0,75 s)"),
             ("option_c_asa.wav", "C — Asa de Luz (0,81 s)")]
    fig, axes = plt.subplots(len(items), 2, figsize=(15.5, 3.0 * len(items)), gridspec_kw={"width_ratios": [1, 1.45]})
    fig.patch.set_facecolor("#140e09")
    for row, (fn, title) in enumerate(items):
        with wave.open(os.path.join(OUT, fn), "rb") as w:
            sr = w.getframerate()
            x = np.frombuffer(w.readframes(w.getnframes()), dtype=np.int16).astype(np.float64) / 32768.0
        t = np.arange(len(x)) / sr
        ax = axes[row][0]
        ax.set_facecolor("#1c140d")
        ax.plot(t, x, lw=0.45, color="#f2b04a")
        ax.set_xlim(0, 1.1)
        ax.set_ylim(-0.92, 0.92)
        ax.set_title(f"{title}   pico {np.max(np.abs(x)):.2f} · RMS {np.sqrt(np.mean(x*x)):.3f}", fontsize=10.5, color="#f6ead0", loc="left")
        ax.tick_params(colors="#cdbf9f", labelsize=8)
        for sp in ax.spines.values():
            sp.set_color("#4a3a2c")
        ax.grid(alpha=0.18, color="#cdbf9f")
        ax.axvline(0.0, color="#79a8ff", lw=1.0, alpha=0.8)
        ax.axvline(0.115, color="#79a8ff", lw=0.7, alpha=0.55, ls="--")
        if row > 0:
            ax.text(0.02, 0.82, "clique = 0 s", color="#a9c6ff", fontsize=7.5, ha="left", va="top")
        ax2 = axes[row][1]
        ax2.set_facecolor("#1c140d")
        f, tt, S = signal.spectrogram(x, fs=sr, nperseg=1024, noverlap=768, nfft=2048)
        ax2.pcolormesh(tt, f, 10 * np.log10(S + 1e-12), shading="auto", cmap="magma", vmin=-100, vmax=-35)
        ax2.set_ylim(0, 3500)
        ax2.set_title("Espectrograma (0–3,5 kHz); linha cheia = clique (0 s); tracejada = pouso do acorde da C (0,115 s)", fontsize=10, color="#f6ead0", loc="left")
        ax2.tick_params(colors="#cdbf9f", labelsize=8)
        for sp in ax2.spines.values():
            sp.set_color("#4a3a2c")
    fig.tight_layout()
    fig.savefig(os.path.join(OUT, "espectrogramas.png"), dpi=95, facecolor=fig.get_facecolor())
    plt.close(fig)


def make_contact():
    beats = [
        (72, "0,00 s", "jogo antes do modal"),
        (76, "0,13 s", "placa-título desce"),
        (86, "0,47 s", "lajes escuras; feixe entra"),
        (94, "0,73 s", "feixe acende Corte Solar"),
        (108, "1,20 s", "fileira acesa (Cards-A já tocou)"),
        (140, "2,27 s", "CLIQUE: toca o som novo no lugar do sun_full"),
        (143, "2,37 s", "rachaduras nas cartas rejeitadas"),
        (145, "2,43 s", "ruptura: clarão e estilhaços"),
        (148, "2,53 s", "pedaços com a textura da carta"),
        (156, "2,80 s", "escolhida sobe ao centro"),
        (171, "3,30 s", "camada some; jogo voltando"),
        (182, "3,67 s", "jogo de volta"),
    ]
    cols, cell_w, gap = 4, 260, 12
    img_h = int(round(cell_w * 800.0 / 450.0))
    W = gap + cols * (cell_w + gap)
    probe = ImageDraw.Draw(Image.new("RGB", (8, 8), BG))
    f_title = font(FONT_TITLE, 28)
    f_sub = font(FONT_BODY, 16)
    f_time = font(FONT_TITLE, 18)
    f_desc = font(FONT_BODY, 15)
    subtitle = "As três gravações in-game têm a mesma imagem (Opção C + destruição); o que muda é o som do CLIQUE (2,27 s). Recorte de 4,47 s: jogo, modal, entrada com Cards-A inalterado, escolha da carta do meio, destruição e volta."
    sub_lines = wrap_px(probe, subtitle, f_sub, W - 2 * gap - 10)
    header_h = 14 + 36 + len(sub_lines) * 22 + 10
    desc_all = [wrap_px(probe, desc, f_desc, cell_w - 4) for _, _, desc in beats]
    max_lines = max(len(x) for x in desc_all)
    label_h = 8 + 22 + 2 + max_lines * 20 + 6
    rows = (len(beats) + cols - 1) // cols
    H = header_h + rows * (img_h + label_h + gap) + gap
    im = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(im)
    d.text((gap + 2, 12), "Quadros das gravações in-game (idênticos nas 3 opções)", font=f_title, fill=GOLD)
    y = 54
    for line in sub_lines:
        d.text((gap + 4, y), line, font=f_sub, fill=DIM)
        y += 22
    d.line([(gap, header_h - 8), (W - gap, header_h - 8)], fill=BORDER, width=1)
    for k, (frame, tlabel, desc) in enumerate(beats):
        r, c = divmod(k, cols)
        x = gap + c * (cell_w + gap)
        y = header_h + r * (img_h + label_h + gap)
        src = os.path.join(CAP, "A", "f%08d.png" % frame)
        tile = Image.open(src).convert("RGB").resize((cell_w, img_h), Image.LANCZOS)
        im.paste(tile, (x, y))
        d.rectangle([x - 1, y - 1, x + cell_w, y + img_h], outline=BORDER, width=1)
        d.text((x + 2, y + img_h + 8), tlabel, font=f_time, fill=GOLD)
        ty = y + img_h + 32
        for line in desc_all[k]:
            d.text((x + 2, ty), line, font=f_desc, fill=CREAM)
            ty += 20
    im.save(os.path.join(OUT, "contato_ingame.png"))


OPTIONS = [
    {
        "key": "A", "wav": "option_a_selo.wav", "video": "ingame_a_selo.mp4",
        "title": "A — Selo Dourado", "tag": "Carimbo dourado: prensa grave + acorde em Ré maior (D4 → A4 → D5 → F#5)",
        "blurb": "Um selo único e decidido: uma prensa grave e macia (só graves, ataque redondo de 6 ms — não é baque) com um acorde de sinos de ouro em Ré maior aberto em rolagem de 42 ms (D4, A4, D5, F#5) e três brilhos curtos. Ataque audível em 3,6 ms, cauda de 0,90 s. Confirmação rica e imediata, sem a subida lenta do som atual.",
        "timbre": "Sino/malete aditivo (parciais harmônicos e levemente inarmônicos, cordas desafinadas) + prensa sub + brilhos e ar.",
    },
    {
        "key": "B", "wav": "option_b_pedra.wav", "video": "ingame_b_pedra.mp4",
        "title": "B — Pedra Rachando", "tag": "Um golpe de pedra + cascata de lascas + anel morno em quinta (A3–E4–A4)",
        "blurb": "Um impacto único e encorpado de pedra (corpo grave 165→68 Hz, corpo médio em 248 Hz e estalo curto) seguido de uma cascata de lascas em 5 grupos que decresce até ~0,5 s, sopro de areia e um anel morno em quinta (A3, E4, A4). Casa com o momento em que as cartas rejeitadas rachadam e explodem. Não são três batidas: é um golpe só e o crumble das lascas.",
        "timbre": "Impacto (seno com queda de pitch + ruído filtrado curto) + grãos de lasca (ruído em bandas) + sinos suaves.",
    },
    {
        "key": "C", "wav": "option_c_asa.wav", "video": "ingame_c_asa.mp4",
        "title": "C — Asa de Luz", "tag": "Whoosh curto de ar + sino em Lá maior (A4 → C#5 → E5) + faíscas",
        "blurb": "Um whoosh de ar curto e ascendente (0–0,12 s) que pousa num acorde de sinos em Lá maior (A4, C#5, E5) com corpo em A3 e três faíscas agudas suaves. O acorde entra em 0,12 s e a cauda vai até 0,81 s. Mais leve e mágico: acompanha a carta escolhida subindo e some enquanto os estilhaços voam.",
        "timbre": "Ruído filtrado em três bandas subindo + sinos/maletes aditivos + pings suaves e ar.",
    },
]


def build_page():
    with open(os.path.join(OUT, "metrics.json"), "r", encoding="utf-8") as fh:
        metrics = {m["file"]: m for m in json.load(fh)}
    for opt in OPTIONS:
        m = metrics[opt["wav"]]
        lufs, _ = lufs_peak(os.path.join(OUT, opt["wav"]))
        vlufs, vpeak = lufs_peak(os.path.join(OUT, opt["video"]))
        opt["m"] = m
        opt["lufs"] = lufs
        opt["vlufs"] = vlufs
        opt["vpeak"] = vpeak

    cards = []
    for opt in OPTIONS:
        m = opt["m"]
        cards.append(f"""
    <article class="opt">
      <div class="opt-head">
        <div>
          <h3>{opt['title']}</h3>
          <p class="tag">{opt['tag']}</p>
        </div>
        <span class="dur">{m['dur']:.2f} s</span>
      </div>
      <video src="{opt['video']}" poster="poster_ingame.png" controls preload="auto" playsinline></video>
      <p class="playnote">▶ Aperte o play: o som novo toca no clique da carta (2,27 s). A entrada (Cards-A) segue igual.</p>
      <div class="pure"><b>Som puro — só o clique (WAV 44,1 kHz mono 16-bit)</b><audio controls preload="metadata" src="{opt['wav']}"></audio></div>
      <p class="desc">{opt['blurb']}</p>
      <p class="beats"><b>Timbre:</b> {opt['timbre']} <b>Pico no vídeo:</b> {opt['vpeak']:.1f} dBFS · <b>LUFS:</b> {opt['lufs']:.1f} (puro) / {opt['vlufs']:.1f} (vídeo) · <b>Centroide:</b> {m['centroid_hz']} Hz · <b>&gt; 3,5 kHz:</b> {m['pct_gt_3500']:.2f}%.</p>
    </article>""")
    options_html = "\n".join(cards)

    cur = metrics["current_pick.wav"]
    cur_lufs, cur_peak = lufs_peak(os.path.join(OUT, "current_pick.wav"))
    rows = [f"<tr><td><b>Atual — sun_full 1,15× −4 dB</b></td><td>{cur['dur']:.2f} s</td><td>{cur['rms']:.3f}</td><td>{cur['peak']:.3f}</td><td>{cur_lufs:.1f}</td><td>{cur['centroid_hz']} Hz</td><td>{cur['pct_gt_3500']:.2f}%</td><td>{cur['crest_db']:.1f} dB</td><td>{cur['time_to_50pct_env_ms']:.0f} ms</td></tr>"]
    for opt in OPTIONS:
        m = opt["m"]
        rows.append(f"<tr><td><b>{opt['key']} — {opt['title'].split('— ')[1]}</b></td><td>{m['dur']:.2f} s</td><td>{m['rms']:.3f}</td><td>{m['peak']:.3f}</td><td>{opt['lufs']:.1f}</td><td>{m['centroid_hz']} Hz</td><td>{m['pct_gt_3500']:.2f}%</td><td>{m['crest_db']:.1f} dB</td><td>{m['time_to_50pct_env_ms']:.1f} ms</td></tr>")
    table_html = "\n".join(rows)

    def font_data(rel):
        with open(os.path.join(ROOT, rel), "rb") as fh:
            return base64.b64encode(fh.read()).decode("ascii")

    font_css = (
        '@font-face { font-family: "Young"; src: url(data:font/ttf;base64,' + font_data("assets/fonts/YoungSerif-Regular.ttf") + ') format("truetype"); }\n'
        '@font-face { font-family: "Jura"; src: url(data:font/ttf;base64,' + font_data("assets/fonts/Jura-Medium.ttf") + ') format("truetype"); }\n'
    )
    css = font_css + """
:root { --ink:#120c09; --panel:#1c140d; --line:#4a3a2c; --gold:#f2b04a; --cream:#f6ead0; --dim:#cdbf9f; }
* { box-sizing: border-box; }
html, body { margin:0; background:var(--ink); color:var(--cream); font-family:"Jura", system-ui, sans-serif; line-height:1.55; }
.wrap { max-width:1320px; margin:0 auto; padding:28px 22px 70px; }
header.top { border-bottom:1px solid var(--line); padding-bottom:18px; margin-bottom:24px; }
.kicker { font:400 14px "Jura"; letter-spacing:.18em; text-transform:uppercase; color:var(--gold); margin:0 0 6px; }
h1 { font:400 clamp(26px, 4vw, 40px)/1.15 "Young"; color:var(--cream); margin:0 0 10px; }
h1 em { color:var(--gold); font-style:normal; }
.pill { display:inline-block; font:600 13px "Jura"; letter-spacing:.08em; text-transform:uppercase; color:var(--ink); background:var(--gold); padding:4px 10px; border-radius:999px; margin-bottom:12px; }
.lead { max-width:1000px; color:var(--dim); font-size:17px; }
.lead b { color:var(--cream); }
.lead code { font-size:14.5px; }
h2 { font:400 clamp(21px, 2.6vw, 28px) "Young"; color:var(--gold); margin:40px 0 6px; }
.sub { color:var(--dim); margin:0 0 18px; max-width:1000px; }
.opts { display:grid; grid-template-columns:repeat(auto-fit, minmax(min(340px, 100%), 1fr)); gap:20px; align-items:start; }
.opt { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:16px; }
.opt-head { display:flex; justify-content:space-between; align-items:flex-start; gap:10px; }
.opt h3 { font:400 23px/1.2 "Young"; color:var(--cream); margin:0 0 2px; }
.tag { color:var(--gold); margin:0; font-size:14.5px; }
.dur { flex:0 0 auto; font:600 14px "Jura"; color:var(--cream); border:1px solid var(--line); border-radius:4px; padding:3px 8px; white-space:nowrap; }
.opt video { display:block; width:100%; max-width:360px; margin:12px auto 6px; background:#000; border:1px solid var(--line); border-radius:4px; aspect-ratio:450/800; }
.playnote { text-align:center; color:var(--gold); font-size:14px; margin:2px 0 10px; }
.pure { background:#140e09; border:1px solid var(--line); border-radius:5px; padding:8px 10px; margin:8px 0 10px; }
.pure b { display:block; font-size:12.5px; letter-spacing:.04em; color:var(--dim); font-weight:400; margin-bottom:4px; }
.pure audio { width:100%; height:34px; }
.desc { margin:8px 0 6px; font-size:15.5px; }
.beats { margin:0; color:var(--dim); font-size:13.5px; }
.beats b { color:var(--cream); }
.note { background:#20160e; border-left:3px solid var(--gold); padding:10px 14px; color:var(--dim); font-size:15px; margin:14px 0; }
table { width:100%; border-collapse:collapse; font-size:14px; margin:12px 0 8px; }
th, td { text-align:left; padding:7px 8px; border-bottom:1px solid var(--line); }
th { color:var(--gold); font-weight:400; font-family:"Young"; }
td { color:var(--cream); }
.wrapimg { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; margin-top:14px; }
.wrapimg img { display:block; width:100%; height:auto; border-radius:4px; }
.wrapimg figcaption { color:var(--dim); font-size:13.5px; margin-top:8px; }
code { background:#24190f; color:var(--cream); padding:1px 5px; border-radius:3px; font-family:ui-monospace, Consolas, monospace; font-size:13.5px; }
ul { color:var(--dim); font-size:15px; }
ul b, li b { color:var(--cream); }
.cur { background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px 16px; max-width:720px; }
.cur audio { width:100%; height:34px; margin:6px 0; }
footer { margin-top:34px; padding-top:14px; border-top:1px solid var(--line); color:var(--dim); font-size:14px; }
@media (max-width: 860px) { .opt video { max-width:320px; } }
"""

    html = f"""<!DOCTYPE html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone — audição: som de SELEÇÃO de carta — 3 opções com vídeo in-game</title>
<style>{css}</style>
</head>
<body>
<div class="wrap">
  <header class="top">
    <p class="kicker">Egistone · audição de som · SELEÇÃO de carta</p>
    <h1>Som de <em>SELEÇÃO</em> de carta: 3 opções novas com vídeo in-game</h1>
    <span class="pill">Aguardando seu julgamento · seleção atual (sun_full 1,15×) ainda está no jogo</span>
    <p class="lead">Esta audição é do som que toca quando você <b>CLICA e ESCOLHE uma carta</b> — hoje é o <code>sun_full</code> a 1,15× e −4 dB em <code>_pick_upgrade</code> / <code>_pick_relic</code>. As três opções substituem <b>só esse som de seleção</b>. O som de entrada (<b>Cards-A</b>) não foi tocado: continua igual no jogo e aparece no começo dos vídeos. A animação (Opção C + destruição) também não mudou. A audição anterior, de som de entrada, foi descartada e nada dela foi ligado.</p>
    <p class="lead">Cada vídeo abaixo é uma <b>gravação real do Egistone</b> (modal de evolução de magia): 4,47 s, 450×800, 30 fps, H.264 + <b>AAC 48 kHz estéreo</b>, sem música de fundo. O modal abre em 0,10 s, o <b>clique na carta do meio é em 2,27 s</b> — é aí que o som candidato toca, no lugar do <code>sun_full</code> — e o jogo volta em ~3,7 s.</p>
  </header>

  <h2>1. As 3 opções de som de SELEÇÃO (vídeo in-game com som + WAV puro)</h2>
  <p class="sub">As três foram sintetizadas do zero (sem samples), 44,1 kHz mono 16-bit, e tocam a partir do clique (t = 0). A, B e C têm ataques e ideias diferentes: sino/carimbo dourado, pedra rachando e whoosh de luz. Todas ficam na região morna (centroide 345–509 Hz, até 0,17% de energia acima de 3,5 kHz).</p>
  <section class="opts">{options_html}
  </section>

  <h2>2. Medições e comparação com a seleção atual</h2>
  <p class="sub">Loudness integrada com <code>ebur128</code>; centroide, energia &gt; 3,5 kHz e ataque (tempo até 50% do envelope) medidos no WAV. O atual (<code>current_pick.wav</code>) já está com o pitch 1,15× e o −4 dB que o jogo aplica hoje. Os três novos são normalizados para a faixa dos sons de UI (Cards-A: −16,5 LUFS) e seriam tocados a 0 dB na bus SFX; o atual é mais baixo (−20,6 LUFS) e sobe devagar (260 ms até metade do envelope).</p>
  <table>
    <thead><tr><th>Som</th><th>Duração</th><th>RMS</th><th>Pico</th><th>LUFS (puro)</th><th>Centroide</th><th>&gt; 3,5 kHz</th><th>Crista</th><th>Ataque (50%)</th></tr></thead>
    <tbody>
{table_html}
    </tbody>
  </table>
  <div class="cur">
    <b>Seleção atual, para comparar — sun_full a 1,15× e −4 dB</b>
    <audio controls preload="metadata" src="current_pick.wav"></audio>
    <p class="beats">1,04 s; é o <code>sun_full.wav</code> (1,20 s) tocado 15% mais agudo e 4 dB mais baixo. Sobe em arco lento até ~0,6 s, sem ataque claro (metade do envelope em 260 ms), centroide 912 Hz, pico 0,32. É o som que continua ligado no clique até você escolher.</p>
  </div>

  <h2>3. O que se ouve em cada vídeo in-game</h2>
  <ul>
    <li><b>0,00–0,10 s:</b> jogo antes do modal.</li>
    <li><b>0,10 s:</b> o modal abre com a animação da Opção C (lajes escuras → feixe de sol). O som de entrada <code>Cards-A</code> toca normalmente (não foi alterado).</li>
    <li><b>~0,60–1,25 s:</b> as três batidas do <code>Cards-A</code>, como no jogo atual; as cartas terminam de acender em 1,20 s.</li>
    <li><b>2,27 s:</b> <b>clique na carta do meio (Raio Solar)</b>. O <code>sun_full</code> embutido é silenciado só na gravação e o candidato toca no mesmo quadro, a 0 dB na bus SFX. A carta sobe ao centro; as outras duas rachadam e explodem em estilhaços.</li>
    <li><b>~3,69 s:</b> a camada termina de sumir e o tabuleiro volta; o vídeo segue até 4,47 s.</li>
  </ul>
  <p class="note">Os três MP4 têm a mesma imagem (a animação não mudou); o áudio de cada clipe tem só dois trechos com som: a entrada <code>Cards-A</code> (~0,5–1,3 s) e o som candidato no clique (~2,24–3,2 s) — sem <code>sun_full</code> e sem música. Picos nos vídeos: A {OPTIONS[0]['vpeak']:.1f} dBFS, B {OPTIONS[1]['vpeak']:.1f} dBFS, C {OPTIONS[2]['vpeak']:.1f} dBFS (sem clipping).</p>

  <h2>4. Quadros das gravações in-game</h2>
  <figure class="wrapimg">
    <img src="contato_ingame.png" alt="Quadros das gravações in-game">
    <figcaption>Recorte de 4,47 s usado nos três vídeos (quadros reais do Godot, Movie Maker 30 fps): jogo, placa-título, lajes escuras, feixe acendendo as cartas (com o Cards-A de entrada), clique às 2,27 s, rachaduras, ruptura, estilhaços e volta ao jogo.</figcaption>
  </figure>

  <h2>5. Formas de onda e espectrogramas</h2>
  <figure class="wrapimg">
    <img src="espectrogramas.png" alt="Formas de onda e espectrogramas: seleção atual e opções A, B, C">
    <figcaption>Seleção atual (sun_full 1,15× −4 dB) e as três opções na mesma escala de tempo (0–1,1 s): forma de onda à esquerda e espectrograma de 0 a 3,5 kHz à direita. A linha cheia azul marca o clique (0 s); a tracejada marca 0,115 s (pouso do acorde da opção C).</figcaption>
  </figure>

  <h2>6. Arquivos, síntese e verificação</h2>
  <ul>
    <li><b>Gerador:</b> <code>tools/audio/card_select_sfx.py</code> (síntese do zero, sem samples; WAV 44,1 kHz mono 16-bit). Gera <code>option_a_selo.wav</code>, <code>option_b_pedra.wav</code>, <code>option_c_asa.wav</code>, <code>current_pick.wav</code> (o sun_full atual com 1,15× e −4 dB) e <code>metrics.json</code>.</li>
    <li><b>Vídeos in-game:</b> <code>ingame_a_selo.mp4</code>, <code>ingame_b_pedra.mp4</code>, <code>ingame_c_asa.mp4</code> (4,47 s, 450×800, 30 fps, H.264 + AAC 48 kHz estéreo). Gravados pelo probe <code>tests/probe_card_select_sfx.gd</code> no jogo real: ele mantém o <code>Cards-A</code> de entrada, troca <code>game.sfx["sun_full"]</code> por um stream silencioso antes do clique e toca o WAV candidato a 0 dB na bus SFX no mesmo quadro do clique.</li>
    <li><b>Página:</b> <code>tools/art/make_card_select_sfx_review.py</code> gera esta página, os MP4, <code>poster_ingame.png</code>, <code>contato_ingame.png</code> e <code>espectrogramas.png</code>.</li>
    <li><b>Verificação:</b> os três MP4 decodificam sem erro (vídeo e áudio); a análise do áudio dos clipes mostra a entrada <code>Cards-A</code> e o candidato no clique, sem <code>sun_full</code>, sem música e sem clipping; os quadros foram extraídos e inspecionados (modal, feixe, clique, rachaduras, estilhaços, volta ao jogo). Nada foi ligado no jogo: <code>scripts/game_3d.gd</code> continua com <code>_sfx("sun_full", 1.15, -4.0)</code> em <code>_pick_upgrade</code>/<code>_pick_relic</code>, e <code>Cards-A</code> segue intacto.</li>
    <li><b>Decisão pendente:</b> qual das três (A, B ou C) vira o som de seleção das cartas — e se algum ajuste de timbre, duração ou nível precisa ser feito antes.</li>
  </ul>

  <footer>Pasta <code>docs/art-previews/card-select-sfx/</code>: <code>index.html</code>, <code>ingame_a_selo.mp4</code>, <code>ingame_b_pedra.mp4</code>, <code>ingame_c_asa.mp4</code>, <code>option_a_selo.wav</code>, <code>option_b_pedra.wav</code>, <code>option_c_asa.wav</code>, <code>current_pick.wav</code>, <code>metrics.json</code>, <code>contato_ingame.png</code>, <code>espectrogramas.png</code> e <code>poster_ingame.png</code>. Aguardo seu julgamento.</footer>
</div>
</body>
</html>
"""
    with open(os.path.join(OUT, "index.html"), "w", encoding="utf-8") as f:
        f.write(html)


def main():
    for opt, name in [("A", "ingame_a_selo.mp4"), ("B", "ingame_b_pedra.mp4"), ("C", "ingame_c_asa.mp4")]:
        encode_ingame(opt, name)
    make_poster()
    make_espectrogramas()
    make_contact()
    build_page()
    print("built review in", OUT)
    for f in sorted(os.listdir(OUT)):
        if not f.endswith(".import"):
            print("  %-28s %9d bytes" % (f, os.path.getsize(os.path.join(OUT, f))))


if __name__ == "__main__":
    main()
