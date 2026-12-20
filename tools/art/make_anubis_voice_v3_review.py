"""Builds the review page for round 3 of Anubis's combo call: 3 REAL wolf howls, each <= 0.8 s (A/B/C).

Inputs:
  docs/art-previews/anubis-voz-combo-v3-2026-12-20/audio/{option_a_uivo_lobo,option_b_uivo_guardiao,option_c_alcateia_duat,reference_ra}.wav
  + chart_voices.png + metrics.json + sources/ (tools/audio/anubis_voice_v3_sfx.py)
  captures/anubis_voice_v3/{ra,ref,A,B,C}/f%08d.png + f.wav + cues.txt  (tests/probe_anubis_voice_v3.gd, Movie Maker 30 fps 450x800)
Outputs (in docs/art-previews/anubis-voz-combo-v3-2026-12-20/):
  video/ingame_*.mp4, img/contato_voice.jpg, img/poster_voice.jpg, index.html
Run: python tools/art/make_anubis_voice_v3_review.py
"""
import json
import os
import subprocess
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PAGE = os.path.join(ROOT, "docs", "art-previews", "anubis-voz-combo-v3-2026-12-20")
AUD = os.path.join(PAGE, "audio")
VID = os.path.join(PAGE, "video")
IMG = os.path.join(PAGE, "img")
CAP = os.path.join(ROOT, "captures", "anubis_voice_v3")
RA_WAV = os.path.join(ROOT, "assets", "audio", "gods", "ra", "Ra-Ancestral-Falcon.wav")
LEAD = 0.023
PRE = 30      # frames before the voice enters
POST = 30     # frames after the voice ends
VOICE_DELTA = 55   # frames from the swap to the voice entry (computed from the A take in main)
FONT_TITLE = os.path.join(ROOT, "assets", "fonts", "YoungSerif-Regular.ttf")
FONT_BODY = os.path.join(ROOT, "assets", "fonts", "Jura-Medium.ttf")
BG = (20, 14, 9)
GOLD = (242, 176, 74)
CREAM = (246, 234, 208)

TAKES = [
    ("ra", "ingame_ra.mp4", "reference_ra.wav", "Ra · Ancestral Falcon (referência aprovada)"),
    ("ref", "ingame_ref.mp4", None, "Anúbis hoje · sem voz"),
    ("A", "ingame_a_uivo_lobo.mp4", "option_a_uivo_lobo.wav", "A · Uivo do Lobo (real)"),
    ("B", "ingame_b_guardiao.mp4", "option_b_uivo_guardiao.wav", "B · Uivo do Guardião (grave + sub)"),
    ("C", "ingame_c_alcateia.mp4", "option_c_alcateia_duat.wav", "C · Alcateia do Duat (coro + impacto)"),
]


def run(cmd):
    subprocess.run(cmd, check=True)


def read_cues(take):
    d = {}
    with open(os.path.join(CAP, take, "cues.txt"), encoding="utf-8") as fh:
        for line in fh:
            if "=" in line:
                k, v = line.strip().split("=", 1)
                d[k] = v
    return d


def frame_img(take, f):
    return Image.open(os.path.join(CAP, take, "f%08d.png" % f)).convert("RGB")


def encode(take, cues, out_name, ref_len=None):
    swap = int(cues["swap"])
    vs = int(cues["voice_start"])
    ve = int(cues["voice_end"])
    end = int(cues["end"])
    if vs > 0:
        first = vs - PRE
        last = min(ve + POST, end - 1)
    else:
        # reference (silent) take: same window the voices use (voice would enter VOICE_DELTA - PRE frames after the swap)
        first = swap + VOICE_DELTA - PRE
        last = min(first + (ref_len or 85) - 1, end - 1)
    count = last - first + 1
    src = os.path.join(CAP, take, "f%08d.png")
    wav = os.path.join(CAP, take, "f.wav")
    dst = os.path.join(VID, out_name)
    audio_ss = first / 30.0 - LEAD
    run(["ffmpeg", "-y", "-hide_banner", "-loglevel", "error", "-framerate", "30", "-start_number", str(first),
         "-i", src, "-ss", "%.6f" % audio_ss, "-i", wav, "-frames:v", str(count),
         "-c:v", "libx264", "-preset", "slow", "-crf", "17", "-pix_fmt", "yuv420p",
         "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2", "-shortest", "-movflags", "+faststart", dst])
    return dst, first, last, count


def wav_48k(path):
    with wave.open(path, "rb") as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        sw = w.getsampwidth()
        raw = w.readframes(w.getnframes())
    if sw == 2:
        x = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
    else:
        x = np.frombuffer(raw, dtype=np.int32).astype(np.float64) / 2147483648.0
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)
    if sr != 48000:
        n = int(round(len(x) * 48000.0 / sr))
        x = np.interp(np.arange(n) * (sr / 48000.0), np.arange(len(x)), x)
    return x


def mp4_audio_48k(mp4):
    r = subprocess.run(["ffmpeg", "-v", "error", "-i", mp4, "-ac", "1", "-ar", "48000", "-f", "s16le", "-"],
                       capture_output=True, check=True)
    return np.frombuffer(r.stdout, dtype=np.int16).astype(np.float64) / 32768.0


def ncc_best(mix, tpl, t_exp, span=0.06, step=0.00025):
    best = (0.0, t_exp, 0.0)
    for off in np.arange(-span, span + 1e-9, step):
        i0 = int(round((t_exp + off) * 48000))
        if i0 < 0 or i0 + len(tpl) > len(mix):
            continue
        seg = mix[i0:i0 + len(tpl)]
        denom = float(np.sqrt(np.dot(seg, seg) * np.dot(tpl, tpl)) + 1e-12)
        cc = float(np.dot(seg, tpl) / denom)
        g = float(np.dot(seg, tpl) / np.dot(tpl, tpl))
        if abs(cc) > abs(best[0]):
            best = (cc, t_exp + off, g)
    return best


def measure(mp4, tpl_path, t_exp):
    mix = mp4_audio_48k(mp4)
    tpl = wav_48k(tpl_path)
    cc, tf, g = ncc_best(mix, tpl, t_exp)
    peak = float(np.max(np.abs(mix)))
    rms = float(np.sqrt(np.mean(mix * mix)))
    return {"ncc": round(cc, 3), "diff_ms": round((tf - t_exp) * 1000.0), "gain": round(g, 3),
            "peak": round(peak, 3), "rms": round(rms, 3), "dur": round(len(mix) / 48000.0, 3)}


def capture_audio_48k(take):
    with wave.open(os.path.join(CAP, take, "f.wav"), "rb") as w:
        sr = w.getframerate()
        ch = w.getnchannels()
        sw = w.getsampwidth()
        raw = w.readframes(w.getnframes())
    assert sr == 48000 and sw == 4
    x = np.frombuffer(raw, dtype=np.int32).astype(np.float64) / 2147483648.0
    if ch > 1:
        x = x.reshape(-1, ch).mean(axis=1)
    return x


def diff_measure(take, wav, t_exp):
    """Isolates the voice: (take - ref) from the raw Movie Maker WAV, correlated with the voice template."""
    a = capture_audio_48k(take)
    b = capture_audio_48k("ref")
    n = min(len(a), len(b))
    d = a[:n] - b[:n]
    tpl = wav_48k(os.path.join(AUD, wav))
    cc, tf, g = ncc_best(d, tpl, t_exp, span=0.02, step=0.0001)
    return {"ncc": round(cc, 3), "diff_ms": round((tf - t_exp) * 1000.0), "gain": round(g, 3)}


def bus_gain_from_settings():
    cfg = os.path.join(os.environ.get("APPDATA", ""), "Godot", "app_userdata", "Egistone", "settings.cfg")
    vm, vs = 0.8, 0.8
    if os.path.exists(cfg):
        for line in open(cfg, encoding="utf-8", errors="replace"):
            if line.startswith("volume_master="):
                vm = float(line.split("=", 1)[1])
            elif line.startswith("volume_sfx="):
                vs = float(line.split("=", 1)[1])
    return vm, vs


def make_contact(cues_a):
    swap = int(cues_a["swap"])
    vs = int(cues_a["voice_start"])
    eq_vs = swap + (vs - swap)   # voice entry relative to the swap in the voiced takes
    cols = [(f_first := vs - PRE, "início"), (eq_vs, "voz entra (1,0 s)"),
            (eq_vs + 8, "voz +0,27 s"), (eq_vs + 16, "voz +0,53 s"), (eq_vs + 30, "voz +1,0 s / depois")]
    cw, ch = 150, 267
    pad, col_head, row_head, top = 6, 34, 20, 6
    W = pad + (cw + pad) * len(cols)
    H = top + col_head + (ch + row_head + pad) * len(TAKES)
    sheet = Image.new("RGB", (W, H), BG)
    d = ImageDraw.Draw(sheet)
    f_small = ImageFont.truetype(FONT_BODY, 12)
    f_head = ImageFont.truetype(FONT_TITLE, 13)
    for c, (f, nm) in enumerate(cols):
        x = pad + c * (cw + pad) + 2
        d.text((x, top), "f%d" % f, font=f_small, fill=GOLD)
        d.text((x, top + 16), nm, font=f_small, fill=CREAM)
    for r, (take, _fn, _wav, lab) in enumerate(TAKES):
        y = top + col_head + r * (ch + row_head + pad)
        d.text((pad + 2, y + 2), lab, font=f_head, fill=GOLD)
        for c, (f, nm) in enumerate(cols):
            x = pad + c * (cw + pad)
            im = frame_img(take, f).resize((cw, ch), Image.LANCZOS)
            sheet.paste(im, (x, y + row_head))
            d.rectangle([x - 1, y + row_head - 1, x + cw, y + row_head + ch], outline=(74, 58, 44))
    out = os.path.join(IMG, "contato_voice.jpg")
    sheet.save(out, quality=92)
    return out, cols


def fmt(v, n=2):
    return ("%." + str(n) + "f") % float(v)


def comma(s):
    return s.replace(".", ",")


def render_page(md, meas, infos, cols, dmeas, vm, vs):
    m = {x["file"]: x for x in md}
    rows = []
    for fn, lab in [("reference_ra.wav", "Ra · Ancestral Falcon (referência aprovada)"),
                    ("option_a_uivo_lobo.wav", "A · Uivo do Lobo (real)"),
                    ("option_b_uivo_guardiao.wav", "B · Uivo do Guardião"),
                    ("option_c_alcateia_duat.wav", "C · Alcateia do Duat")]:
        x = m[fn]
        rows.append("<tr><td>%s</td><td>%s s</td><td>%s</td><td>%s</td><td>%s dB</td><td>%s Hz</td><td>%s%%</td><td>%s%%</td><td>%s ms</td></tr>" % (
            lab, comma(fmt(x["dur"], 3)), comma(fmt(x["rms"], 3)), comma(fmt(x["peak"])), comma(fmt(x["crest_db"], 1)),
            x["centroid_hz"], comma(fmt(x["pct_gt_2500"], 1)), comma(fmt(x["pct_lt_250"], 1)),
            comma(fmt(x["time_to_50pct_env_ms"], 0))))
    metric_rows = "\n".join(rows)

    vcards = []
    names = {"ra": ("Ra · Ancestral Falcon (referência aprovada, 0,65 s)", "ingame_ra.mp4",
                    "Ra, como j&aacute; est&aacute; no jogo: a voz aprovada <b>Ancestral Falcon</b> (0,65 s) entra no chain 4 (1,00 s no v&iacute;deo) e o <code>ChainEnd-D</code> espera ela terminar."),
             "ref": ("An&uacute;bis hoje · <b>sem voz de combo</b>", "ingame_ref.mp4",
                     "Hoje: <code>CHARACTER_VOICES</code> s&oacute; tem Ra; no chain 4+ de An&uacute;bis n&atilde;o toca nada (s&oacute; as notas e o resto da mixagem)."),
             "A": ("A · Uivo do Lobo (real, 0,77 s)", "ingame_a_uivo_lobo.mp4",
                   "O trecho mais forte do uivo real e pr&oacute;ximo (11wolf.wav, 2,00&ndash;2,77 s): entra j&aacute; no surto do uivo, com pico e queda natural; high-pass 85 Hz, presen&ccedil;a 1,3&ndash;3,8 kHz e fades curtos. O mais cru e imediato &mdash; em 0,77 s."),
             "B": ("B · Uivo do Guardi&atilde;o (grave + sub, 0,79 s)", "ingame_b_guardiao.mp4",
                   "O trecho mais forte (0,56 s) 4 semitons abaixo = 0,70 s de uivo grave + boom de sub-graves (40&ndash;64 Hz), ronco seguindo o uivo e um eco escuro curto (85 ms) &mdash; tudo em 0,79 s. O mais cinematogr&aacute;fico e pesado."),
             "C": ("C · Alcateia do Duat (coro + impacto, 0,79 s)", "ingame_c_alcateia.mp4",
                   "Rajada de 0,76 s do uivo l&iacute;der (11wolf) + 0,74 s da matilha europeia (Rallying.ogg, 2 semitons abaixo) + 0,70 s do coro do USFWS (Wolf_howls.ogg, sem o zumbido) + boom de sub-graves e satura&ccedil;&atilde;o suave &mdash; 0,79 s de muro de uivos.")}
    for key, _fn, _wav, _lab in TAKES:
        title, video, desc = names[key]
        i = infos[key]
        post = ' poster="img/poster_voice.jpg"' if key == "A" else ""
        vcards.append(f"""
  <div class="look">
    <h3>{title}</h3>
    <video src="video/{video}" controls playsinline preload="metadata"{post}></video>
    <div class="cap">V&iacute;deo no jogo ({comma(fmt(i['count'] / 30.0))} s, 450&times;800) &middot; a voz entra em 1,00 s</div>
    <p class="sub" style="font-size:13px">{desc}</p>
  </div>""")
    videos = "\n".join(vcards)

    ma = meas["A"]; mb = meas["B"]; mc = meas["C"]; mr = meas["ra"]; mf = meas["ref"]
    bus = vm * vs
    audio_rows = f"""
  <tr><td>Ra (refer&ecirc;ncia)</td><td><code>reference_ra.wav</code></td><td>NCC {comma(fmt(mr['ncc']))} &middot; {mr['diff_ms']:+d} ms</td><td>{comma(fmt(mr['gain'], 3))}</td><td>NCC {comma(fmt(dmeas['ra']['ncc']))} &middot; {dmeas['ra']['diff_ms']:+d} ms</td><td>{comma(fmt(dmeas['ra']['gain'], 3))}</td></tr>
  <tr><td>A &middot; Uivo do Lobo</td><td><code>option_a_uivo_lobo.wav</code></td><td>NCC {comma(fmt(ma['ncc']))} &middot; {ma['diff_ms']:+d} ms</td><td>{comma(fmt(ma['gain'], 3))}</td><td>NCC {comma(fmt(dmeas['A']['ncc']))} &middot; {dmeas['A']['diff_ms']:+d} ms</td><td>{comma(fmt(dmeas['A']['gain'], 3))}</td></tr>
  <tr><td>B &middot; Uivo do Guardi&atilde;o</td><td><code>option_b_uivo_guardiao.wav</code></td><td>NCC {comma(fmt(mb['ncc']))} &middot; {mb['diff_ms']:+d} ms</td><td>{comma(fmt(mb['gain'], 3))}</td><td>NCC {comma(fmt(dmeas['B']['ncc']))} &middot; {dmeas['B']['diff_ms']:+d} ms</td><td>{comma(fmt(dmeas['B']['gain'], 3))}</td></tr>
  <tr><td>C &middot; Alcateia do Duat</td><td><code>option_c_alcateia_duat.wav</code></td><td>NCC {comma(fmt(mc['ncc']))} &middot; {mc['diff_ms']:+d} ms</td><td>{comma(fmt(mc['gain'], 3))}</td><td>NCC {comma(fmt(dmeas['C']['ncc']))} &middot; {dmeas['C']['diff_ms']:+d} ms</td><td>{comma(fmt(dmeas['C']['gain'], 3))}</td></tr>"""

    col_frames = ", ".join("f%d" % c[0] for c in cols)
    col_names = ", ".join(c[1] for c in cols)

    html = f"""<!doctype html>
<html lang="pt-br">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>Egistone - An&uacute;bis: som de combo &mdash; rodada 3 (uivos reais, &le; 0,8 s) &mdash; 3 op&ccedil;&otilde;es (A/B/C)</title>
<style>
  :root {{ --bg:#0d0b09; --panel:#1b1611; --line:#3a2d1e; --ink:#f0e6d2; --dim:#b7a78d; --gold:#ffc24a; --hot:#fff3d0; }}
  * {{ box-sizing:border-box; }}
  body {{ margin:0; background:var(--bg); color:var(--ink); font-family:Georgia,'Times New Roman',serif; line-height:1.45; }}
  header {{ padding:26px 32px 16px; border-bottom:1px solid var(--line); background:linear-gradient(180deg,#1a130b,#0d0b09); }}
  h1 {{ margin:0 0 6px; font-size:27px; color:var(--gold); font-weight:normal; }}
  h1 em {{ color:var(--hot); }}
  h2 {{ margin:32px 0 10px; font-size:22px; color:var(--gold); font-weight:normal; border-bottom:1px solid var(--line); padding-bottom:6px; }}
  h3 {{ margin:0 0 4px; font-size:18px; color:var(--hot); font-weight:normal; }}
  p {{ margin:6px 0; }}
  .wrap {{ padding:0 32px 60px; max-width:1440px; }}
  .sub {{ color:var(--dim); font-size:14px; }}
  .note {{ background:var(--panel); border:1px solid var(--line); border-left:4px solid var(--gold); padding:10px 14px; margin:12px 0; font-size:14px; }}
  .videos {{ display:grid; grid-template-columns:repeat(5,1fr); gap:12px; margin-top:12px; }}
  .look {{ background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:12px; }}
  .look video {{ width:100%; height:auto; display:block; background:#000; border:1px solid #000; border-radius:4px; }}
  .opts {{ display:grid; grid-template-columns:repeat(4,1fr); gap:14px; margin-top:12px; }}
  .opt {{ background:var(--panel); border:1px solid var(--line); border-radius:8px; padding:14px; }}
  audio {{ width:100%; margin-top:6px; display:block; }}
  .cap {{ color:var(--dim); font-size:12px; margin-top:3px; }}
  ul {{ margin:4px 0 6px 18px; padding:0; }}
  li {{ margin:2px 0; }}
  code {{ background:#120e0a; border:1px solid var(--line); border-radius:3px; padding:1px 5px; font-family:Consolas,monospace; font-size:13px; color:#ffe0a0; }}
  table.m {{ border-collapse:collapse; width:100%; font-size:14px; margin:8px 0 12px; max-width:1100px; }}
  table.m th, table.m td {{ text-align:left; border-bottom:1px solid var(--line); padding:5px 8px; vertical-align:top; }}
  table.m th {{ color:var(--gold); font-weight:normal; }}
  .wide {{ max-width:1250px; width:100%; display:block; border:1px solid var(--line); border-radius:4px; margin-bottom:6px; }}
  a {{ color:var(--gold); }}
  @media (max-width:1150px) {{ .videos {{ grid-template-columns:repeat(2,1fr); }} .opts {{ grid-template-columns:repeat(2,1fr); }} }}
</style>
</head>
<body>
<header>
  <h1>An&uacute;bis &middot; som de combo &mdash; <em>rodada 3: uivos reais, no m&aacute;ximo 0,8 s (A/B/C)</em></h1>
  <div class="sub">Egistone &middot; 2026-12-20 &middot; v&iacute;deos do jogo real (Movie Maker: PNG + WAV, 30 fps, 450&times;800) com &aacute;udio real do jogo + audi&ccedil;&otilde;es isoladas. A <b>rodada 1</b> (3 vozes sintetizadas, 0,70&ndash;0,86 s) foi rejeitada por falta de impacto; a <b>rodada 2</b> (uivos reais de 2,60&ndash;3,05 s) foi rejeitada pelo limite de dura&ccedil;&atilde;o: <b>&ldquo;isso &eacute; inaceit&aacute;vel, n pode ter dura&ccedil;&atilde;o maior que .8 segundos&rdquo;</b>. A rodada 3 mant&eacute;m os uivos reais de lobo e o peso, cortados no trecho mais forte e <b>travados em &le; 0,80 s</b>: A <b>0,770 s</b>, B <b>0,791 s</b>, C <b>0,790 s</b>. <b>Nada foi ligado ao jogo</b> at&eacute; a sua escolha.</div>
</header>
<div class="wrap">

<div class="note"><b>O limite e a causa:</b> o gerador (<code>tools/audio/anubis_voice_v3_sfx.py</code>) tem <code>assert</code> que recusa qualquer &aacute;udio acima de 0,795 s antes de escrever o WAV, e a medi&ccedil;&atilde;o p&oacute;s-grava&ccedil;&atilde;o confirma as dura&ccedil;&otilde;es: <b>0,770 / 0,791 / 0,790 s</b> (a voz toca do quadro 160 ao 184 = 0,80 s no v&iacute;deo, igual ao tamanho do Ra, 0,65 s). Em vez do arco longo da rodada 2 (2,6&ndash;3,0 s), o corte pega <b>o trecho mais forte do uivo real</b> &mdash; o surto de ataque, o pico e a queda. O RMS sobe para <b>0,300</b> nas tr&ecirc;s (+4,6 dB sobre o Ra, 0,176, e +4,2 dB sobre a rodada 1, 0,185): o impacto vem de densidade e volume, n&atilde;o de dura&ccedil;&atilde;o. <a href="../anubis-voz-combo-v2-2026-12-20/index.html">Rodada 2 (rejeitada por dura&ccedil;&atilde;o)</a> &middot; <a href="../anubis-voz-combo-2026-12-20/index.html">Rodada 1 (rejeitada)</a>.</div>

<h2>Os 5 v&iacute;deos (mesmo chain real de 5, semente 20, altura 8, troca em (8,0))</h2>
<div class="note">Roteiro igual ao das rodadas anteriores: tabuleiro determin&iacute;stico (passo de 1/30 s), a corrente faz 5 limpa&ccedil;as; em <b>1,00 s</b> de v&iacute;deo o chain chega a 4 e a voz entra pela pr&oacute;pria <code>_god_voice()</code> (pitch 1.0, 0 dB). No Ra &eacute; o falc&atilde;o aprovado (0,65 s); no An&uacute;bis atual &eacute; sil&ecirc;ncio; em A/B/C &eacute; o uivo candidato com <b>&le; 0,8 s</b> &mdash; o <code>ChainEnd-D</code> espera s&oacute; esse tempo.</div>
<div class="videos">
{videos}
</div>

<h2>As op&ccedil;&otilde;es + refer&ecirc;ncia (audi&ccedil;&otilde;es isoladas)</h2>
<div class="opts">
  <div class="opt">
    <h3>Ra &middot; Ancestral Falcon (refer&ecirc;ncia)</h3>
    <div class="cap">0,647 s &middot; RMS 0,176 &middot; pico 0,84 &middot; centro 819 Hz</div>
    <audio controls preload="none" src="audio/reference_ra.wav"></audio>
    <p class="sub" style="font-size:13px">A voz aprovada que j&aacute; existe no jogo (n&atilde;o &eacute; candidata). &Eacute; a r&eacute;gua de tamanho (&le; 0,8 s) e de presen&ccedil;a.</p>
  </div>
  <div class="opt">
    <h3>A &middot; Uivo do Lobo (real)</h3>
    <div class="cap">Ficha: 0,770 s &middot; RMS 0,300 &middot; pico 0,57 &middot; centro 741 Hz</div>
    <audio controls preload="none" src="audio/option_a_uivo_lobo.wav"></audio>
    <p class="sub" style="font-size:13px"><b>Como soa:</b> o trecho mais forte do uivo real e pr&oacute;ximo (<code>11wolf.wav</code>, 2,00&ndash;2,77 s) &mdash; entra j&aacute; no surto do uivo, com o pico e a queda natural, harm&ocirc;nicos n&iacute;tidos at&eacute; ~3 kHz. High-pass 85 Hz, presen&ccedil;a 1,3&ndash;3,8 kHz e fades curtos. <b>O mais cru e imediato &mdash; em 0,77 s.</b></p>
  </div>
  <div class="opt">
    <h3>B &middot; Uivo do Guardi&atilde;o</h3>
    <div class="cap">Ficha: 0,791 s &middot; RMS 0,300 &middot; pico 0,80 &middot; centro 585 Hz</div>
    <audio controls preload="none" src="audio/option_b_uivo_guardiao.wav"></audio>
    <p class="sub" style="font-size:13px"><b>Como soa:</b> o trecho mais forte (0,56 s) 4 semitons abaixo = 0,70 s de uivo grave + boom de sub-graves (40&ndash;64 Hz), ronco seguindo o uivo e um eco escuro curto (85 ms) &mdash; tudo dentro de 0,79 s. <b>O mais cinematogr&aacute;fico e pesado.</b></p>
  </div>
  <div class="opt">
    <h3>C &middot; Alcateia do Duat</h3>
    <div class="cap">Ficha: 0,790 s &middot; RMS 0,300 &middot; pico 0,65 &middot; centro 774 Hz</div>
    <audio controls preload="none" src="audio/option_c_alcateia_duat.wav"></audio>
    <p class="sub" style="font-size:13px"><b>Como soa:</b> rajada de 0,76 s do uivo l&iacute;der (11wolf) + 0,74 s da matilha europeia (<code>Rallying.ogg</code>, 2 semitons abaixo) + 0,70 s do coro do USFWS (<code>Wolf_howls.ogg</code>, sem o zumbido) + boom de sub-graves e satura&ccedil;&atilde;o suave. <b>0,79 s de muro de uivos.</b></p>
  </div>
</div>

<h2>Formas de onda e espectrogramas (Ra, A, B, C &mdash; mesma escala de 0 a 0,85 s)</h2>
<img class="wide" src="audio/chart_voices.png" alt="Formas de onda e espectrogramas 0-6 kHz da voz do Ra e das op&ccedil;&otilde;es A, B e C">
<div class="cap">Ra &eacute; um chamado curto e brilhante (0,65 s, centro 819 Hz). As tr&ecirc;s op&ccedil;&otilde;es agora t&ecirc;m o mesmo tamanho de faixa do Ra: <b>A</b> 0,77 s (centro 741 Hz, harm&ocirc;nicos n&iacute;tidos do lobo real), <b>B</b> 0,79 s (centro 585 Hz, faixa de sub-graves 5,2% &lt;250 Hz), <b>C</b> 0,79 s (centro 774 Hz, coro denso). RMS 0,300 nas tr&ecirc;s contra 0,176 do Ra; quase nada acima de 2,5 kHz e nada acima de 3,5 kHz.</div>

<h2>Medi&ccedil;&otilde;es dos WAVs puros (44,1 kHz mono 16-bit)</h2>
<table class="m">
  <tr><th>Voz</th><th>Dura&ccedil;&atilde;o</th><th>RMS</th><th>Pico</th><th>Crista</th><th>Centro espectral</th><th>&gt;2,5 kHz</th><th>&lt;250 Hz</th><th>50% do envelope</th></tr>
  {metric_rows}
</table>
<div class="cap">Todas as op&ccedil;&otilde;es t&ecirc;m dura&ccedil;&atilde;o medida &le; 0,8 s (0,770 / 0,791 / 0,790 s) e RMS 0,300 (+4,6 dB sobre o Ra). A tem pico 0,57; B 0,80; C 0,65. Pico da mixagem segurado pelo limitador do Master (ver confer&ecirc;ncia).</div>

<h2>Contato dos v&iacute;deos</h2>
<img class="wide" src="img/contato_voice.jpg" alt="Folha de contato: Ra, An&uacute;bis sem voz, A, B e C em 5 quadros ao redor da voz">
<div class="cap">Linhas = Ra (refer&ecirc;ncia) / An&uacute;bis hoje / A / B / C; colunas = {col_names} (quadros {col_frames}). O visual &eacute; o mesmo roteiro de tabuleiro; s&oacute; o som muda entre A/B/C.</div>

<h2>Fontes, processo e confer&ecirc;ncia</h2>
<table class="m">
  <tr><th>Item</th><th>Detalhe</th></tr>
  <tr><td>Fontes (sources/) e cr&eacute;ditos</td><td><b>11wolf.wav</b> &mdash; &ldquo;11wolf.wav&rdquo; por Data Clock (2022-10-04), <b>CC BY 4.0</b>, Wikimedia Commons: <a href="https://commons.wikimedia.org/wiki/File:11wolf.wav">File:11wolf.wav</a>. <b>Rallying.ogg</b> &mdash; &ldquo;Rallying.ogg&rdquo; (lobos europeus em coro, gravado pelo autor em julho/2005) por Retron, <b>dom&iacute;nio p&uacute;blico</b> (PD-user-en): <a href="https://commons.wikimedia.org/wiki/File:Rallying.ogg">File:Rallying.ogg</a>. <b>Wolf_howls.ogg</b> &mdash; &ldquo;Wolf howls.ogg&rdquo;, U.S. Fish and Wildlife Service, <b>dom&iacute;nio p&uacute;blico</b> (PD-USGov-FWS): <a href="https://commons.wikimedia.org/wiki/File:Wolf_howls.ogg">File:Wolf_howls.ogg</a>. Os originais est&atilde;o em <code>sources/</code> (o gerador decodifica com ffmpeg).</td></tr>
  <tr><td>Processamento</td><td><code>tools/audio/anubis_voice_v3_sfx.py</code> (NumPy/SciPy; ffmpeg s&oacute; para decodificar as fontes): cortes no trecho mais forte (A: 11wolf 2,00&ndash;2,77 s; B: 2,03&ndash;2,59 s &rarr; &minus;4 semitons = 0,70 s + eco de 85 ms; C: 11wolf 2,01&ndash;2,77 s + Rallying 9,58&ndash;10,24 s &minus;2 semitons + Wolf_howls 0,42&ndash;1,12 s); high-pass/low-pass Butterworth, <code>resample_poly</code> com fra&ccedil;&atilde;o exata, sub boom (seno 40&ndash;68 Hz), ronco (ru&iacute;do 45&ndash;130 Hz no envelope), eco escuro, presen&ccedil;a por banda, satura&ccedil;&atilde;o suave tanh em C; <code>assert</code> de dura&ccedil;&atilde;o &le; 0,795 s antes de escrever; <code>fit_level</code> (RMS 0,300, teto de pico 0,85). WAVs 44,1 kHz mono 16-bit: <code>option_a_uivo_lobo.wav</code>, <code>option_b_uivo_guardiao.wav</code>, <code>option_c_alcateia_duat.wav</code>; <code>metrics.json</code>; <code>chart_voices.png</code>; <code>reference_ra.wav</code>.</td></tr>
  <tr><td>Probe no jogo real</td><td><code>tests/probe_anubis_voice_v3.gd</code> (mesmo das rodadas anteriores): chain real de 5 (4 tipos, semente 20, altura 8, troca (8,0), passo fixo 1/30 s) com <code>game_3d</code> de An&uacute;bis; com <code>--set=A|B|C</code> carrega o WAV do disco e o entrega &agrave; <code>god_voice_stream</code>/<code>god_voice_player</code> do pr&oacute;prio jogo, ent&atilde;o <code>_god_voice(4)</code> dispara no chain 4; <code>--set=ref</code> = An&uacute;bis sem voz; <code>--set=ra</code> = Ra aprovado. Dura&ccedil;&atilde;o da voz no jogo medida em quadros: 160&rarr;184 (24 quadros = 0,80 s) nas tr&ecirc;s.</td></tr>
  <tr><td>Capturas e v&iacute;deos</td><td><code>captures/anubis_voice_v3/{{ra,ref,A,B,C}}/f%08d.png + f.wav + cues.txt</code> (fora do git; 450&times;800). <code>tools/art/make_anubis_voice_v3_review.py</code> corta 5 v&iacute;deos (a voz em 1,00 s; <code>-ss</code> do &aacute;udio compensa os 23 ms medidos do Movie Maker), gera a folha de contato, o p&ocirc;ster e esta p&aacute;gina.</td></tr>
  <tr><td>Confer&ecirc;ncia do &aacute;udio nos MP4s</td><td>Correla&ccedil;&atilde;o (NCC) contra o WAV da voz em 1,00 s &mdash; no &aacute;udio decodificado do pr&oacute;prio MP4 (com m&uacute;sica/notas) e na diferen&ccedil;a bruta <code>voz &minus; An&uacute;bis sem voz</code> (isola a voz): <table style="margin-top:4px"><tr><th>Voz</th><th>WAV</th><th>MP4 direto</th><th>ganho MP4</th><th>diferen&ccedil;a vs sem voz</th><th>ganho (dif.)</th></tr>{audio_rows}</table>No v&iacute;deo <b>An&uacute;bis hoje</b>, a maior correla&ccedil;&atilde;o contra qualquer candidato/Ra na janela da voz &eacute; {comma(fmt(mf['ncc']))} (s&oacute; mixagem, sem voz). Ganho de barramento nesta m&aacute;quina: Master {comma(fmt(vm, 2))} &times; SFX {comma(fmt(vs, 2))} = <b>{comma(fmt(bus, 3))}</b>; o limitador do Master (teto &minus;0,8 dBFS) apara os picos &mdash; pico da mixagem gravada {comma(fmt(max(ma['peak'], mb['peak'], mc['peak'], mr['peak']), 3))} = {comma(fmt(vm, 2))} &times; 0,912. Por isso o ganho aparente da voz fica abaixo de {comma(fmt(bus, 3))} (A {comma(fmt(dmeas['A']['gain'], 2))} / B {comma(fmt(dmeas['B']['gain'], 2))} / C {comma(fmt(dmeas['C']['gain'], 2))} / Ra {comma(fmt(dmeas['ra']['gain'], 2))} na diferen&ccedil;a).</td></tr>
  <tr><td>Integra&ccedil;&atilde;o (depois da escolha)</td><td>Copiar o WAV escolhido para <code>assets/audio/gods/anubis/Anubis-&lt;Nome&gt;.wav</code>; adicionar <code>"anubis": "res://assets/audio/gods/anubis/Anubis-&lt;Nome&gt;.wav"</code> a <code>SoundMix.CHARACTER_VOICES</code> (o canal <code>voice_anubis</code> e o slider &ldquo;Voz - An&uacute;bis&rdquo; aparecem sozinhos em Op&ccedil;&otilde;es &gt; Som avan&ccedil;ado) e <code>"snd_voice_anubis": 1.0</code> a <code>Settings.DEFAULTS</code>; registrar o cr&eacute;dito em <code>docs/audio-credits.md</code> (11wolf: Data Clock, CC BY 4.0) e atualizar <code>tests/test_sound_mix.gd</code> (a busca &ldquo;character&rdquo; passa a achar 2 sliders). Nada disso foi feito ainda.</td></tr>
  <tr><td>Git</td><td>&Uacute;ltimo commit: <code>4187909</code>. Ainda n&atilde;o commitados: integra&ccedil;&atilde;o do kit A das Chamas do Duat, som do bloco de selo (op&ccedil;&atilde;o A), card_pick na melhoria de magia, prot&oacute;tipos de voz do An&uacute;bis (rodadas 1, 2 e 3) e o trabalho de selo/talism&atilde; da outra sess&atilde;o.</td></tr>
</table>

<div class="note">O julgamento &eacute; seu: escolha <b>A</b> (Uivo do Lobo, real e cru), <b>B</b> (Uivo do Guardi&atilde;o, grave e cinematogr&aacute;fico) ou <b>C</b> (Alcateia do Duat, coro gigantesco) &mdash; todas &le; 0,8 s. Ou pe&ccedil;a ajustes (mais grave, mais seco, mais alto, mais coro). Nada ser&aacute; ligado ao jogo antes da sua escolha.</div>
</div>
</body>
</html>
"""
    with open(os.path.join(PAGE, "index.html"), "w", encoding="utf-8") as fh:
        fh.write(html)


def main():
    os.makedirs(VID, exist_ok=True)
    os.makedirs(IMG, exist_ok=True)
    with open(os.path.join(AUD, "metrics.json"), "r", encoding="utf-8") as fh:
        md = json.load(fh)
    global VOICE_DELTA
    cues = {k: read_cues(k) for k, _v, _w, _l in TAKES}
    VOICE_DELTA = int(cues["A"]["voice_start"]) - int(cues["A"]["swap"])
    ref_len = int(cues["A"]["voice_end"]) + POST - (int(cues["A"]["voice_start"]) - PRE) + 1
    infos = {}
    meas = {}
    for key, fn, wav, _lab in TAKES:
        dst, first, last, count = encode(key, cues[key], fn, ref_len if key == "ref" else None)
        infos[key] = {"first": first, "last": last, "count": count, "dst": dst}
        t_voice = (int(cues[key]["voice_start"]) - first) / 30.0 if int(cues[key]["voice_start"]) > 0 else \
            ((int(cues[key]["swap"]) + VOICE_DELTA) - first) / 30.0
        if wav is None:
            # reference take: make sure no candidate matches the equivalent voice entry
            worst = (0.0, "")
            for _k, _fn, w, _l in TAKES:
                if w is None:
                    continue
                r = measure(dst, os.path.join(AUD, w), t_voice)
                if abs(r["ncc"]) > abs(worst[0]):
                    worst = (r["ncc"], w)
            meas[key] = {"ncc": worst[0], "diff_ms": 0, "gain": 0.0, "peak": measure(dst, os.path.join(AUD, "option_a_uivo_lobo.wav"), t_voice)["peak"],
                         "rms": 0.0, "dur": count / 30.0, "worst_wav": worst[1]}
        else:
            meas[key] = measure(dst, os.path.join(AUD, wav), t_voice)
        print(key, fn, "frames", first, last, count, "voice@%.2fs" % t_voice, meas[key])
    cues_a = cues["A"]
    dmeas = {}
    for key, _fn, wav, _lab in TAKES:
        if wav is not None:
            dmeas[key] = diff_measure(key, wav, int(cues[key]["voice_start"]) / 30.0 - LEAD)
            print("  diff vs ref", key, dmeas[key])
    vm, vs = bus_gain_from_settings()
    out, cols = make_contact(cues_a)
    poster_f = int(cues_a["voice_start"]) + 12
    frame_img("A", poster_f).save(os.path.join(IMG, "poster_voice.jpg"), quality=93)
    render_page(md, meas, infos, cols, dmeas, vm, vs)
    print("page built at", os.path.join(PAGE, "index.html"))


if __name__ == "__main__":
    main()
