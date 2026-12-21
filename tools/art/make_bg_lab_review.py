"""Builds the review page for the background lab prototype (Egistone, 2026-12-20).

Creator request: "a opcao de trocar artes do fundo por outras, inclusive opcoes de distorcao animada e filtros
algo meio earthbound e mother 3, me faca um prototipo com sliders" + "a distorcao tem que ser animada".

Inputs:
  captures/bg_lab/*.png                                   stills 720x1280 (extracted from Movie Maker frames)
  C:/Users/zerke/AppData/Local/Temp/opencode/bg_lab_video/f*.png + f.wav   Movie Maker 720x1280 30 fps
Outputs:
  docs/art-previews/fundo-distorcao-lab-2026-12-20/{index.html, img/*, video/bg_lab.mp4}
Run: python tools/art/make_bg_lab_review.py
"""
import glob
import html
import os
import shutil
import subprocess

from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "fundo-distorcao-lab-2026-12-20")
IMG = os.path.join(PAGE, "img")
VID = os.path.join(PAGE, "video")
STILLS = os.path.join(ROOT, "captures", "bg_lab")
FRAMES = r"C:\Users\zerke\AppData\Local\Temp\opencode\bg_lab_video"
FFMPEG = shutil.which("ffmpeg") or r"C:\Users\zerke\go\bin\ffmpeg.exe"

PHOTOS = ["foto_1", "foto_2", "foto_3"]
PRESETS = ["coffee", "swirl", "melt", "dither", "crt"]
PRESET_NAMES = {
    "limpo": "Limpo",
    "coffee": "Coffee Break (EarthBound-like)",
    "swirl": "Redemoinho (EarthBound-like)",
    "melt": "Derretendo (EarthBound-like)",
    "dither": "Dither Pixel (Mother 3-like)",
    "crt": "CRT (Mother 3-like)",
}
BG_NAMES = {
    "foto_1": "Foto 1 — ruínas",
    "foto_2": "Foto 2 — Abu Simbel",
    "foto_3": "Foto 3 — palmeiras",
    "nilo_title": "Nilo — título",
    "nilo_journey": "Nilo — jornada",
    "nilo_game": "Nilo — partida",
    "nilo_sky": "Nilo — céu limpo",
}
# part B segments in the movie: 7 segments of 78 frames starting at frame 494 (see probe_bg_lab.gd timeline)
SEG_START = 494
SEG_LEN = 78
SEGMENTS = [
    ("coffee", "foto_1", "Coffee Break — Foto 1"),
    ("swirl", "foto_2", "Redemoinho — Foto 2"),
    ("melt", "foto_3", "Derretendo — Foto 3"),
    ("dither", "foto_2", "Dither Pixel — Foto 2"),
    ("crt", "foto_1", "CRT — Foto 1"),
    ("coffee", "nilo_title", "Coffee Break — Nilo (título)"),
    ("dither", "nilo_game", "Dither Pixel — Nilo (partida)"),
]


def font(sz):
    try:
        return ImageFont.truetype("C:/Windows/Fonts/segoeui.ttf", sz)
    except Exception:
        return ImageFont.load_default()


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True, encoding="utf-8", errors="replace")
    if r.returncode != 0:
        print("cmd failed", r.returncode, " ".join(cmd))
        print(r.stderr[-1500:])
    return r.returncode


def make_video():
    os.makedirs(VID, exist_ok=True)
    mp4 = os.path.join(VID, "bg_lab.mp4")
    frames = sorted(glob.glob(os.path.join(FRAMES, "f*.png")))
    if not frames:
        print("no movie frames; keeping existing mp4" if os.path.exists(mp4) else "no movie frames and no mp4")
        return None
    wav = os.path.join(FRAMES, "f.wav")
    cmd = [FFMPEG, "-y", "-framerate", "30", "-start_number", "0", "-i", os.path.join(FRAMES, "f%08d.png")]
    if os.path.exists(wav):
        cmd += ["-i", wav]
    cmd += ["-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "25", "-preset", "medium"]
    if os.path.exists(wav):
        cmd += ["-c:a", "aac", "-b:a", "96k", "-shortest"]
    cmd += ["-movflags", "+faststart", mp4]
    run(cmd)
    return len(frames), mp4


def copy_stills():
    os.makedirs(IMG, exist_ok=True)
    for p in glob.glob(os.path.join(STILLS, "*.png")):
        name = os.path.splitext(os.path.basename(p))[0]
        im = Image.open(p).convert("RGB")
        im.save(os.path.join(IMG, name + ".jpg"), quality=88)


def contact_sheet(items, cols, cw, ch, out_path, labels=True):
    rows = (len(items) + cols - 1) // cols
    pad = 20 if labels else 0
    sheet = Image.new("RGB", (cw * cols, (ch + pad) * rows), (12, 10, 8))
    dr = ImageDraw.Draw(sheet)
    f = font(13)
    for k, (im_path, label) in enumerate(items):
        im = Image.open(im_path).convert("RGB").resize((cw, ch), Image.LANCZOS)
        x = (k % cols) * cw
        y = (k // cols) * (ch + pad)
        sheet.paste(im, (x, y))
        if labels:
            dr.text((x + 5, y + ch + 2), label, font=f, fill=(255, 240, 200))
    sheet.save(out_path, quality=86)


def make_gifs():
    """Animated WebP previews (2.1 s loops) cut from the full-screen movie segments."""
    frames = sorted(glob.glob(os.path.join(FRAMES, "f*.png")))
    if len(frames) < SEG_START + SEG_LEN * len(SEGMENTS):
        # movie frames already cleaned up: reuse the generated animations
        made = []
        for preset, bg, label in SEGMENTS:
            p = os.path.join(IMG, "anim_%s_%s.webp" % (preset, bg))
            if os.path.exists(p):
                made.append((p, label))
        print("movie frames missing; reused", len(made), "animations")
        return made
    made = []
    for k, (preset, bg, label) in enumerate(SEGMENTS):
        start = SEG_START + k * SEG_LEN
        anim_frames = []
        for i in range(start, start + 64, 2):   # ~2.1 s at 15 fps
            im = Image.open(frames[i]).convert("RGB").resize((270, 480), Image.LANCZOS)
            anim_frames.append(im)
        out = os.path.join(IMG, "anim_%s_%s.webp" % (preset, bg))
        anim_frames[0].save(out, save_all=True, append_images=anim_frames[1:], duration=66, loop=0, quality=72, method=4)
        made.append((out, label))
        print("anim", os.path.basename(out), os.path.getsize(out) // 1024, "KB")
    return made


def main():
    os.makedirs(IMG, exist_ok=True)
    os.makedirs(VID, exist_ok=True)
    vid = make_video()
    copy_stills()
    gifs = make_gifs()
    frames = sorted(glob.glob(os.path.join(FRAMES, "f*.png")))

    # contact sheet of the video (24 instants, audited from start to end)
    if frames:
        n = len(frames)
        picks = [min(n - 1, int(n * k / 23.0)) for k in range(24)]
        cw, ch = 150, 267
        sheet = Image.new("RGB", (cw * 8, (ch + 18) * 3), (12, 10, 8))
        dr = ImageDraw.Draw(sheet)
        f = font(12)
        for k, i in enumerate(picks):
            im = Image.open(frames[i]).convert("RGB").resize((cw, ch), Image.LANCZOS)
            x = (k % 8) * cw
            y = (k // 8) * (ch + 18)
            sheet.paste(im, (x, y))
            dr.text((x + 4, y + ch + 1), "%.1fs" % (i / 30.0), font=f, fill=(255, 240, 160))
        sheet.save(os.path.join(IMG, "contato_video.jpg"), quality=86)

    # preset x photo sheet
    items = []
    for p in PRESETS:
        for b in PHOTOS:
            items.append((os.path.join(IMG, "preset_%s_%s.jpg" % (p, b)), "%s / %s" % (PRESET_NAMES[p].split(" (")[0], BG_NAMES[b])))
    contact_sheet(items, 3, 360, 640, os.path.join(IMG, "contato_presets.jpg"))

    # clean backgrounds sheet
    items = []
    for b in ["foto_1", "foto_2", "foto_3", "nilo_title", "nilo_journey", "nilo_game", "nilo_sky"]:
        items.append((os.path.join(IMG, "bg_%s_limpo.jpg" % b), BG_NAMES[b]))
    contact_sheet(items, 7, 220, 391, os.path.join(IMG, "contato_artes.jpg"))

    # preset x Nilo sheet
    nilo = [("coffee", "nilo_title"), ("swirl", "nilo_journey"), ("melt", "nilo_game"), ("dither", "nilo_title"), ("crt", "nilo_game")]
    items = [(os.path.join(IMG, "preset_%s_%s.jpg" % (p, b)), "%s / %s" % (PRESET_NAMES[p].split(" (")[0], BG_NAMES[b])) for p, b in nilo]
    contact_sheet(items, 5, 300, 533, os.path.join(IMG, "contato_nilo.jpg"))

    # individual preset x photo grid (15)
    grid = ""
    for p in PRESETS:
        for b in PHOTOS:
            grid += ('<figure><img loading="lazy" src="img/preset_%s_%s.jpg" alt="%s em %s">'
                     '<figcaption class="cap">%s · %s</figcaption></figure>\n' % (p, b, PRESET_NAMES[p], BG_NAMES[b], PRESET_NAMES[p], BG_NAMES[b]))

    # gif cards
    gif_html = ""
    for path, label in gifs:
        gif_html += ('<figure><img src="img/%s" alt="%s (animado)"><figcaption class="cap">%s — distorção animada (WebP animado extraído do vídeo)</figcaption></figure>\n'
                     % (os.path.basename(path), html.escape(label), html.escape(label)))

    # clean background cards
    bg_html = ""
    for b in ["foto_1", "foto_2", "foto_3", "nilo_title", "nilo_journey", "nilo_game", "nilo_sky"]:
        bg_html += ('<figure><img loading="lazy" src="img/bg_%s_limpo.jpg" alt="%s"><figcaption class="cap">%s (Limpo)</figcaption></figure>\n'
                    % (b, BG_NAMES[b], BG_NAMES[b]))

    # nilo preset cards
    nilo_html = ""
    for p, b in nilo:
        nilo_html += ('<figure><img loading="lazy" src="img/preset_%s_%s.jpg" alt="%s em %s"><figcaption class="cap">%s · %s</figcaption></figure>\n'
                      % (p, b, PRESET_NAMES[p], BG_NAMES[b], PRESET_NAMES[p], BG_NAMES[b]))

    duration = ("%.1f s" % (len(frames) / 30.0)) if frames else "35,1 s"

    page = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone — Lab de fundo: troca de arte + distorção animada + filtros (sliders)</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:27px; color:var(--gold); font-weight:normal; }}
  h1 em {{ color:var(--hot); }}
  h2 {{ margin:34px 0 10px; font-size:21px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }}
  h3 {{ margin:20px 0 8px; font-size:17px; color:var(--hot); font-weight:normal; }}
  .wrap {{ padding:0 32px 60px; max-width:1500px; }}
  .sub {{ color:var(--dim); font-size:14px; }}
  .cap {{ color:var(--dim); font-size:12.5px; margin-top:3px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }}
  .game {{ display:grid; grid-template-columns:minmax(260px, 390px) 1fr; gap:18px; align-items:start; }}
  .game video {{ width:100%; display:block; border:1px solid #000; border-radius:6px; background:#000; }}
  .game img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  .wide {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  .grid7 {{ display:grid; grid-template-columns:repeat(7, 1fr); gap:10px; }}
  .grid5 {{ display:grid; grid-template-columns:repeat(5, 1fr); gap:10px; }}
  .grid3 {{ display:grid; grid-template-columns:repeat(3, 1fr); gap:12px; }}
  .gifs {{ display:grid; grid-template-columns:repeat(4, 1fr); gap:12px; }}
  figure {{ margin:0; }}
  figure img {{ width:100%; display:block; border:1px solid var(--line); border-radius:4px; }}
  ul {{ margin:4px 0 6px 18px; padding:0; }}
  li {{ margin:3px 0; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  pre {{ background:#120e0a; border:1px solid var(--line); border-radius:5px; padding:10px 12px; overflow:auto; color:#ffe0a0; font-family:Consolas,monospace; font-size:13px; }}
  table {{ border-collapse:collapse; width:100%; font-size:13px; }}
  th, td {{ border:1px solid var(--line); padding:5px 8px; text-align:left; }}
  th {{ color:var(--gold); font-weight:normal; background:#17120d; }}
  @media (max-width:1100px) {{ .game {{ grid-template-columns:1fr; }} .grid7, .grid5 {{ grid-template-columns:repeat(3, 1fr); }} .gifs {{ grid-template-columns:repeat(2, 1fr); }} .grid3 {{ grid-template-columns:1fr 1fr; }} }}
</style>
</head>
<body>
<header>
  <h1>Lab de fundo — <em>troca de arte + distorção animada + filtros</em> (protótipo com sliders)</h1>
  <div class="sub">Egistone &middot; 2026-12-20 &middot; pedido do criador: &ldquo;a opção de trocar artes do fundo por outras, inclusive opções de distorção animada e filtros algo meio earthbound e mother 3, me faça um protótipo com sliders&rdquo; &middot; &ldquo;a distorção tem que ser animada&rdquo;.</div>
</header>
<div class="wrap">

<div class="note" style="border-left-color:var(--hot)"><b>Usar agora (interativo, com sliders):</b> <a href="lab/index.html" target="_blank" style="display:inline-block;background:var(--gold);color:#1b130c;border:1px solid var(--hot);border-radius:8px;padding:5px 12px;text-decoration:none;font-weight:bold">▶ Abrir o lab interativo no Browser</a> &nbsp; ou rode o protótipo no Godot: <code>.\\Godot_v4.7.2-stable_win64.exe --path . res://prototypes/bg_lab/bg_lab.tscn</code></div>

<div class="note"><b>O que é:</b> protótipo interativo em Godot (<code>prototypes/bg_lab/bg_lab.tscn</code>) e versão web com a mesma shader (<code>lab/index.html</code>) para testar a troca da arte de fundo e filtros/distorções animadas com sliders ao vivo. <b>Toda distorção é animada por tempo</b> (uniform <code>t</code> no shader, avançado a cada frame): ondas, redemoinho, ripple, tremor, ciclo de matiz, rolagem de scanlines e ruído. O lab <b>abre em Foto 2 + Coffee Break animado</b>; o slider <b>Velocidade da animação (global)</b> multiplica o tempo (0 = parado, 1 = padrão, 3 = 3× mais rápido) e o indicador <code>animando ×1.00 · t = … s</code> mostra o tempo correndo. <b>Pausar</b> (ou Espaço) congela o tempo; <b>H</b> oculta/mostra os controles.</div>

<h2>Como abrir o lab interativo</h2>
<p><b>No Browser (recomendado, já com os sliders):</b> abra <a href="lab/index.html" target="_blank" style="color:var(--gold)">lab/index.html</a> — mesma shader do Godot em WebGL, com as 3 fotos, os 4 fundos Nilo, Abrir imagem, presets, sliders, HUD simulado, pausa e Copiar valores.</p>
<p><b>No Godot (protótipo original):</b></p>
<pre>.\\Godot_v4.7.2-stable_win64.exe --path . res://prototypes/bg_lab/bg_lab.tscn</pre>
<ul>
  <li><b>Arte:</b> chips para as 3 fotos enviadas (Foto 1 — ruínas, Foto 2 — Abu Simbel, Foto 3 — palmeiras) e 4 fundos do kit Nilo (título, jornada, partida, céu limpo) + <b>Abrir imagem…</b> para carregar qualquer PNG/JPG/WebP do disco.</li>
  <li><b>Preset:</b> Limpo, Coffee Break (EarthBound-like), Redemoinho (EarthBound-like), Derretendo (EarthBound-like), Dither Pixel (Mother 3-like), CRT (Mother 3-like).</li>
  <li><b>Sliders (ao vivo):</b> Velocidade da animação; Onda X/Y (amplitude), Frequências, Velocidade da onda, Onda orgânica; Redemoinho (força/raio/velocidade); Ripple (força/frequência/velocidade); Pixel (mosaico); Zoom; Pan X/Y; Tremor; Saturação; Matiz; Ciclo de matiz; Contraste; Brilho; Posterizar; Dither; Tamanho do grão; Duotone (força/matiz); Inverter; Scanlines (força/densidade/rolagem); Curvatura CRT; Aberração cromática; Ruído; Vinheta.</li>
  <li><b>Botões:</b> Pausar/Retomar, HUD (HUD simulado de contexto sobre o fundo), Ocultar (H), Copiar valores (copia todos os sliders atuais para a área de transferência), Reset filtro.</li>
</ul>

<h2>Vídeo real (Movie Maker 720×1280, 30 fps, {duration})</h2>
<div class="game">
  <div>
    <video src="video/bg_lab.mp4" controls playsinline loop muted autoplay preload="metadata" poster="img/ui_lab.jpg"></video>
    <div class="cap">Parte 1: lab com os controles visíveis — troca de arte, presets aplicados nos sliders, arrasto ao vivo do slider Onda X. Parte 2: tela cheia (controles ocultos) mostrando cada preset animado, incluindo 2 fundos Nilo.</div>
  </div>
  <div>
    <img src="img/contato_video.jpg" alt="Contact sheet do vídeo">
    <div class="cap">O vídeo completo em 24 instantes (auditado do início ao fim).</div>
    <img src="img/ui_lab.jpg" alt="Lab com sliders" style="margin-top:10px">
    <div class="cap">Lab com os sliders: Foto 2 + Coffee Break, pausado em t = 1,3 s (o indicador mostra o tempo).</div>
  </div>
</div>

<h2>A distorção é animada — animações extraídas do vídeo (WebP animado)</h2>
<div class="gifs">
{gif_html}
</div>

<h2>Presets nas 3 fotos enviadas (stills 720×1280, t = 2,2 s)</h2>
<img class="wide" src="img/contato_presets.jpg" alt="Contact sheet dos presets nas 3 fotos">
<div class="grid3" style="margin-top:12px">
{grid}
</div>

<h2>Presets nos fundos Nilo (colorem e distorcem a arte existente)</h2>
<img class="wide" src="img/contato_nilo.jpg" alt="Contact sheet dos presets nos fundos Nilo">
<div class="grid5" style="margin-top:12px">
{nilo_html}
</div>

<h2>Artes do fundo disponíveis no lab (Limpo, 720×1280)</h2>
<img class="wide" src="img/contato_artes.jpg" alt="Contact sheet das artes de fundo">
<div class="grid7" style="margin-top:12px">
{bg_html}
</div>

<h2>Contexto de jogo (HUD simulado)</h2>
<div class="grid3">
  <figure><img src="img/ui_hud.jpg" alt="Lab com HUD simulado"><figcaption class="cap">Lab com os controles e o HUD simulado ligado (Foto 1 limpa).</figcaption></figure>
  <figure><img src="img/mock_hud_coffee_foto_2.jpg" alt="HUD simulado sobre Coffee Break"><figcaption class="cap">HUD simulado sobre Foto 2 + Coffee Break (controles ocultos).</figcaption></figure>
  <figure><img src="img/ui_lab.jpg" alt="Lab com sliders"><figcaption class="cap">Lab com sliders (Foto 2 + Coffee Break).</figcaption></figure>
</div>

<h2>Valores dos presets</h2>
<table>
<tr><th>Parâmetro</th><th>Limpo</th><th>Coffee Break</th><th>Redemoinho</th><th>Derretendo</th><th>Dither Pixel</th><th>CRT</th></tr>
<tr><td>Onda X / Y</td><td>0 / 0</td><td>0.035 / 0.020</td><td>0.020 / 0.025</td><td>0.012 / 0.055</td><td>0.006 / 0</td><td>0.004 / 0.003</td></tr>
<tr><td>Freq. X / Y</td><td>2 / 2</td><td>2.2 / 1.5</td><td>3.0 / 2.4</td><td>1.3 / 2.6</td><td>1.6 / 2</td><td>2 / 2</td></tr>
<tr><td>Velocidade da onda</td><td>1</td><td>0.9</td><td>1.1</td><td>0.65</td><td>0.5</td><td>1.5</td></tr>
<tr><td>Onda orgânica</td><td>0</td><td>0.8</td><td>0.9</td><td>1.0</td><td>0</td><td>0</td></tr>
<tr><td>Redemoinho (força / raio / vel.)</td><td>0</td><td>0.35 / 0.70 / 0.25</td><td>2.4 / 0.62 / 0.70</td><td>0.2 / 0.55 / 0.15</td><td>0</td><td>0</td></tr>
<tr><td>Ripple (força / freq. / vel.)</td><td>0</td><td>0.005 / 9 / 0.5</td><td>0.007 / 8 / 0.7</td><td>0.012 / 6 / 0.45</td><td>0</td><td>0</td></tr>
<tr><td>Pixel / Zoom</td><td>1 / 1.00</td><td>1 / 1.04</td><td>1 / 1.06</td><td>1 / 1.07</td><td>5 / 1.03</td><td>2 / 1.05</td></tr>
<tr><td>Saturação / Ciclo de matiz</td><td>1 / 0</td><td>1.7 / 0.12</td><td>1.5 / 0.09</td><td>1.35 / 0.15</td><td>1.0 / 0.035</td><td>1.25 / 0.02</td></tr>
<tr><td>Posterizar / Dither / Grão</td><td>0 / 0 / 1</td><td>8 / 0.25 / 2</td><td>10 / 0.3 / 2</td><td>6 / 0.4 / 3</td><td>5 / 1.0 / 5</td><td>12 / 0.45 / 2</td></tr>
<tr><td>Duotone (força / matiz)</td><td>0</td><td>0.45 / 0.08</td><td>0.35 / 0.52</td><td>0.55 / 0.93</td><td>0.9 / 0.09</td><td>0.25 / 0.35</td></tr>
<tr><td>Scanlines / Curvatura</td><td>0 / 0</td><td>0.15 / 0.30</td><td>0 / 0</td><td>0.12 / 0.35</td><td>0.20 / 0.22</td><td>0.60 / 0.60</td></tr>
<tr><td>Chroma / Ruído / Vinheta</td><td>0</td><td>0.35 / 0.06 / 0.40</td><td>0.25 / 0.05 / 0.42</td><td>0.40 / 0.07 / 0.45</td><td>0.15 / 0.08 / 0.32</td><td>0.90 / 0.14 / 0.55</td></tr>
</table>
<div class="cap">Os sliders permitem qualquer combinação fora dos presets; &ldquo;Copiar valores&rdquo; copia <code>bg=…; preset=…; chave=valor; …</code> para a área de transferência para você mandar os valores que quiser.</div>

<h2>Arquivos</h2>
<ul>
  <li><code>prototypes/bg_lab/bg_lab.gdshader</code> — shader canvas_item com todas as distorções (ondas, redemoinho, ripple, pixel, tremor), cor (hue/ciclo, saturação, contraste, brilho, duotone, posterizar, dither, inverter) e tela (scanlines, curvatura CRT, chroma, ruído, vinheta); tudo animado por <code>t</code>.</li>
  <li><code>prototypes/bg_lab/bg_lab.gd</code> + <code>bg_lab.tscn</code> — lab interativo no Godot (chips de arte/preset, 36 sliders, HUD simulado, abrir imagem, copiar valores, pausa por botão/Espaço, H oculta os controles).</li>
  <li><code>lab/index.html</code> + <code>lab/foto_*.png|jpg</code> + <code>lab/bg_*.webp</code> + <code>lab/sky_clean.webp</code> — versão web interativa (WebGL) com a mesma shader, presets e sliders, para usar direto no Browser.</li>
  <li><code>prototypes/bg_lab/photos/foto_1.png</code>, <code>foto_2.png</code>, <code>foto_3.jpg</code> — as 3 imagens enviadas pelo criador.</li>
  <li><code>tests/probe_bg_lab.gd</code> — stills e demo do vídeo (Movie Maker 720×1280 30 fps).</li>
  <li><code>tools/art/make_bg_lab_review.py</code> — monta esta página (mp4, GIFs, contact sheets, stills).</li>
</ul>

<p class="note"><b>Aguardando o julgamento visual do criador.</b> Este protótipo é uma bancada de teste: arte, presets, intensidades e quais efeitos ficam são escolha do criador.</p>

</div>
</body>
</html>
"""
    with open(os.path.join(PAGE, "index.html"), "w", encoding="utf-8") as f:
        f.write(page)
    print("page written", os.path.join(PAGE, "index.html"))


if __name__ == "__main__":
    main()
