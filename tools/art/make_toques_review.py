"""Assemble videos (with synced audio + overlays), 80px/enlarged stage sheets, audit sheets, and index.html.

Run: python tools/art/make_toques_review.py
"""
import json
import os
import subprocess
import wave

import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT_DIR = os.path.join(ROOT, "docs", "art-previews", "toques-pedra-mumia-2026-12-29")
AUDIO_DIR = os.path.join(OUT_DIR, "audio")
RAW_FRAMES = os.path.join(OUT_DIR, "_raw_frames")
RAW_STILLS = os.path.join(OUT_DIR, "_raw_stills")
ENC_FRAMES = os.path.join(OUT_DIR, "_enc_frames")

OPT_META = {
    "a": {
        "title": "OPÇÃO A · CUNHA DE PEDREIRA",
        "short": "A · Cunha de Pedreira",
        "sound": "Talhadeira e Granito",
        "shake": "Tranco vertical (martelo)",
        "desc": "Fendas diagonais de clivagem abrem desde o 1º toque, degraus e placas inclinam dentro da largura de 1 bloco; 2 cunhas de canto caem (5/10 e 8/10). Múmia se parte em 6 placas em volta dos olhos vivos.",
        "audio_desc": "Pedra: golpe metálico de talhadeira + ressonância grave descendo + rachadura dupla. Múmia: batida oca de sarcófago + rasgo seco de linho. Múmia azul: estalo + rajada e crepitar de fogo azul.",
        "accent": (232, 184, 92),
    },
    "b": {
        "title": "OPÇÃO B · LASCAMENTO DE BORDA",
        "short": "B · Lascamento de Borda",
        "sound": "Cascalho e Escama",
        "shake": "Soco lateral oposto",
        "desc": "9 lascas de canto/borda se soltam do contorno a cada toque ao redor de um núcleo rachado de 3 peças, mudando a silhueta a cada golpe. Múmia descasca 6 bordas em volta dos olhos acesos.",
        "audio_desc": "Pedra: estalo seco de lasca + 2–3 quiques de pedrisco; altura sobe conforme a pedra diminui. Múmia: reboco/terracota descascando + estalo de linho seco. Múmia azul: estalo seco + labareda sibilante.",
        "accent": (224, 152, 86),
    },
    "c": {
        "title": "OPÇÃO C · MOSAICO RADIAL",
        "short": "C · Mosaico Radial",
        "sound": "Percussão de Rocha e Tambor Oco",
        "shake": "Tremor radial crescente",
        "desc": "7 cunhas radiais em estrela ao redor de uma cratera central; 2 miolos afundam e caem (5/10 e 8/10), abrindo um furo real no meio da pedra. Múmia estoura em estrela em torno do miolo dos olhos.",
        "audio_desc": "Pedra: baque percussivo encorpado (450–850 Hz audível em celular) + estalo radial que alonga até o 10º toque. Múmia: tambor oco + gemido tenso de corda/pedra. Múmia azul: grave de ignição + rugido de chama azul.",
        "accent": (118, 190, 255),
    },
}


def load_font(size, bold=False):
    cands = [
        r"C:\Windows\Fonts\segoeuib.ttf" if bold else r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
    ]
    for p in cands:
        if os.path.exists(p):
            try:
                return ImageFont.truetype(p, size)
            except Exception:
                pass
    return ImageFont.load_default()


F_BIG = load_font(22, True)
F_MED = load_font(16, True)
F_SM = load_font(13, False)
F_XS = load_font(11, True)


def read_wav_env(path, n_bins):
    with wave.open(path, "rb") as w:
        raw = w.readframes(w.getnframes())
    x = np.frombuffer(raw, dtype=np.int16).astype(np.float64) / 32768.0
    if len(x) < n_bins:
        return np.zeros(n_bins)
    step = len(x) / n_bins
    out = np.zeros(n_bins)
    for i in range(n_bins):
        a = int(i * step)
        b = max(a + 1, int((i + 1) * step))
        out[i] = float(np.sqrt(np.mean(x[a:b] ** 2)))
    m = float(np.max(out))
    return out / m if m > 1e-9 else out


def seg_for_frame(tl, f):
    for s in tl["segments"]:
        if s["start"] <= f <= s["end"]:
            return s
    return tl["segments"][-1]


def overlay_video_frame(opt, tl, f, img):
    d = ImageDraw.Draw(img, "RGBA")
    meta = OPT_META[opt]
    seg = seg_for_frame(tl, f)
    events = [e for e in tl["events"] if e["seg"] == seg["id"] and e["frame"] <= f]
    last_ev = events[-1] if events else None
    recent_ev = None
    for e in reversed(events):
        if f - e["frame"] <= 3:
            recent_ev = e
            break

    # Subtle top-left status pill (keeps center and neighbors clean!)
    sub = seg["title"]
    if seg["id"] == "pedra_10":
        sub = last_ev["label"] if last_ev else "PEDRA · INTACTA (0/10)"
    elif seg["id"] == "mumia_5_e_azul":
        if f < 220:
            sub = last_ev["label"] if last_ev else "MÚMIA VERMELHA · INTACTA (0/5)"
        else:
            b_evs = [e for e in events if e["kind"] == "blue"]
            sub = b_evs[-1]["label"] if b_evs else "MÚMIA AZUL · COMEÇA EM 2/5"
    elif seg["id"] == "cinzel_6_3":
        r_ev = [e for e in events if e["kind"] == "rock"]
        m_ev = [e for e in events if e["kind"] == "mummy"]
        rh = f"{r_ev[-1]['hit']}/6" if r_ev else "0/6"
        mh = f"{m_ev[-1]['hit']}/3" if m_ev else "0/3"
        sub = f"CINZEL · PEDRA {rh}  |  MÚMIA {mh}"
    elif seg["id"] == "rapidos":
        if f < 444:
            r_ev = [e for e in events if e["kind"] == "rock"]
            sub = r_ev[-1]["label"] if r_ev else "TOQUES RÁPIDOS · PEDRA 0/10"
        else:
            m_ev = [e for e in events if e["kind"] == "mummy"]
            sub = m_ev[-1]["label"] if m_ev else "TOQUES RÁPIDOS · MÚMIA 0/5"
    elif seg["id"] == "vizinhos_80px":
        r_ev = [e for e in events if e["kind"] == "rock"]
        m_ev = [e for e in events if e["kind"] == "mummy"]
        rh = f"{r_ev[-1]['hit']}/10" if r_ev else "0/10"
        mh = f"{m_ev[-1]['hit']}/5" if m_ev else "0/5"
        sub = f"80 PX REAL · PEDRA {rh}  |  MÚMIA {mh}"

    d.rounded_rectangle((10, 10, 410, 62), radius=8, fill=(14, 10, 8, 200), outline=(*meta["accent"], 150), width=1)
    d.text((20, 15), meta["title"], font=F_XS, fill=(*meta["accent"], 255))
    d.text((20, 32), sub, font=F_MED, fill=(248, 240, 224, 255))

    # Top-right: tap impact dot + shake hint
    d.rounded_rectangle((492, 10, 710, 46), radius=8, fill=(14, 10, 8, 185))
    d.text((502, 18), f"TREMOR: {meta['shake']}", font=F_XS, fill=(210, 198, 178, 235))
    if recent_ev is not None:
        dot_col = (60, 175, 255, 255) if recent_ev["kind"] == "blue" else (
            (225, 92, 74, 255) if recent_ev["kind"] == "mummy" else (245, 212, 130, 255)
        )
        r = 11 - (f - recent_ev["frame"]) * 2
        d.ellipse((468 - r, 28 - r, 468 + r, 28 + r), fill=dot_col)
    if seg["id"] == "cinzel_6_3":
        d.text((146, 444), "PEDRA (6 TOQUES)", font=F_XS, fill=(224, 220, 210, 230))
        d.text((442, 444), "MÚMIA (3 TOQUES)", font=F_XS, fill=(238, 140, 128, 230))
    return img


def render_seg6_frames(opt, tl, dst_dir):
    """Frames 616..807: 4 s solo SFX + 4 s over game music (nile_mirage_day.mp3)."""
    meta = OPT_META[opt]
    wav_path = os.path.join(AUDIO_DIR, f"opt_{opt}_mix_music.wav")
    n_bins = 160
    env = read_wav_env(wav_path, n_bins)
    events = [e for e in tl["events"] if e["seg"] == "audio_musica"]
    w, h = 720, 480
    short_tags = [
        (0.18, "P1", (195, 195, 188)), (0.54, "P5", (195, 195, 188)), (0.90, "P9", (195, 195, 188)),
        (1.26, "PQ", (245, 215, 120)), (2.08, "M1", (215, 95, 82)), (2.44, "M4", (215, 95, 82)),
        (2.80, "MQ", (245, 118, 92)), (3.34, "AZQ", (72, 178, 255)),
    ]

    for f in range(616, 808):
        img = Image.new("RGB", (w, h), (22, 16, 13))
        d = ImageDraw.Draw(img, "RGBA")
        local = f - 616
        in_music = (f >= 712)
        t_half = (local if not in_music else local - 96) / 24.0   # 0..4.0 s

        # Header
        d.rounded_rectangle((28, 24, 692, 92), radius=10, fill=(32, 24, 19), outline=(*meta["accent"], 170), width=2)
        d.text((48, 36), meta["title"] + "  ·  " + meta["sound"].upper(), font=F_MED, fill=(*meta["accent"], 255))
        phase_txt = "2/2 · COM A MÚSICA DO JOGO (nile_mirage_day.mp3)" if in_music else "1/2 · SONS SOZINHOS (SEM MÚSICA)"
        phase_col = (120, 210, 255) if in_music else (246, 224, 158)
        d.text((48, 62), phase_txt, font=F_BIG, fill=phase_col)

        # Two horizontal timeline strips (top = Solo, bottom = With Music)
        for row_i, (label, is_m) in enumerate((("SOZINHO", False), ("COM MÚSICA", True))):
            y0 = 136 + row_i * 150
            active_row = (is_m == in_music)
            d.rounded_rectangle((36, y0, 684, y0 + 114), radius=10,
                                fill=(36, 28, 22) if active_row else (25, 19, 16),
                                outline=(*phase_col, 190) if active_row else (75, 62, 50, 110),
                                width=2 if active_row else 1)
            d.text((52, y0 + 10), label, font=F_XS, fill=(242, 232, 214) if active_row else (130, 118, 104))

            # Waveform bars for this 4s slice
            b_start = 80 if is_m else 0
            bar_x0, bar_w = 52, 616
            step_x = bar_w / 80.0
            for bi in range(80):
                amp = env[b_start + bi]
                bh = max(3, int(amp * 44))
                cx = int(bar_x0 + bi * step_x + step_x * 0.5)
                cy = y0 + 62
                past = (is_m == in_music and bi / 20.0 <= t_half) or (not is_m and in_music)
                col = (95, 190, 255) if (is_m and past) else (
                    (*meta["accent"], 255) if past else (96, 84, 72, 180)
                )
                d.line((cx, cy - bh, cx, cy + bh), fill=col, width=4)

            # Event chips
            for sec, tag, col in short_tags:
                ex = int(bar_x0 + (sec / 4.0) * bar_w)
                lit = (is_m == in_music and abs(t_half - sec) < 0.20)
                d.rounded_rectangle((ex - 16, y0 + 82, ex + 16, y0 + 104), radius=5,
                                    fill=(*col, 255) if lit else (38, 30, 24, 220),
                                    outline=(*col, 255), width=2 if lit else 1)
                tw = d.textlength(tag, font=F_XS)
                d.text((ex - tw / 2, y0 + 85), tag, font=F_XS, fill=(14, 10, 8) if lit else (*col, 235))

            if active_row:
                px = int(bar_x0 + (t_half / 4.0) * bar_w)
                d.line((px, y0 + 30, px, y0 + 108), fill=(255, 250, 235, 230), width=2)

        # Bottom legend
        d.text((38, 434), "P1/P5/P9 = toques na pedra · PQ = quebra pedra · M1/M4/MQ = múmia vermelha · AZQ = múmia azul em chamas",
               font=F_SM, fill=(190, 178, 160))
        img.save(os.path.join(dst_dir, f"f_{f:04d}.png"))


def encode_option_video(opt, tl):
    meta = OPT_META[opt]
    src_dir = os.path.join(RAW_FRAMES, opt)
    dst_dir = os.path.join(ENC_FRAMES, opt)
    os.makedirs(dst_dir, exist_ok=True)
    for f in range(0, 616):
        p_in = os.path.join(src_dir, f"f_{f:04d}.png")
        img = Image.open(p_in).convert("RGB")
        img = overlay_video_frame(opt, tl, f, img)
        img.save(os.path.join(dst_dir, f"f_{f:04d}.png"))
    render_seg6_frames(opt, tl, dst_dir)

    mp4_out = os.path.join(OUT_DIR, f"opt_{opt}.mp4")
    wav_in = os.path.join(AUDIO_DIR, f"opt_{opt}_track.wav")
    subprocess.run([
        "ffmpeg", "-y", "-hide_banner", "-loglevel", "error",
        "-framerate", "24", "-i", os.path.join(dst_dir, "f_%04d.png"),
        "-i", wav_in,
        "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "20", "-preset", "medium",
        "-c:a", "aac", "-b:a", "192k", "-shortest", "-movflags", "+faststart",
        mp4_out,
    ], check=True)
    size_kb = os.path.getsize(mp4_out) // 1024
    print(f"ENCODED {mp4_out} ({size_kb} KB)")


def build_stage_sheet(opt):
    meta = OPT_META[opt]
    st_dir = os.path.join(RAW_STILLS, opt)
    def load_st(name, sz):
        im = Image.open(os.path.join(st_dir, name)).convert("RGB")
        return im.resize((sz, sz), Image.Resampling.LANCZOS)

    # Wide clean sheet covering all stages enlarged (112px) AND exact 80px
    W, H = 1360, 740
    canvas = Image.new("RGB", (W, H), (22, 16, 13))
    d = ImageDraw.Draw(canvas)
    d.text((24, 16), f"{meta['title']}  ·  ESTÁGIOS LADO A LADO (112 PX E 80 PX REAL)", font=F_BIG, fill=meta["accent"])
    d.text((24, 46), meta["desc"], font=F_SM, fill=(212, 200, 182))

    # Row 1: Stone 0..9 + break (11 tiles)
    y = 78
    d.text((24, y), "PEDRA · 10 TOQUES (112 px ampliado)", font=F_XS, fill=(215, 212, 206))
    y += 18
    for i in range(11):
        nm = f"rock_{i:02d}.png" if i < 10 else "rock_10_brk.png"
        x = 24 + i * 119
        canvas.paste(load_st(nm, 112), (x, y))
        lbl = f"{i}" if i < 10 else "QUEBRA"
        d.text((x + 36, y + 114), lbl, font=F_XS, fill=(230, 224, 214))

    # Exact 80 px row right below
    y += 136
    d.text((24, y), "PEDRA · TAMANHO REAL 80 PX", font=F_XS, fill=meta["accent"])
    y += 18
    for i in range(11):
        nm = f"rock_{i:02d}.png" if i < 10 else "rock_10_brk.png"
        x = 24 + i * 88
        canvas.paste(load_st(nm, 80), (x, y))

    # Stone 6-tap chisel strip on right of 80px row? Put cleanly on next row left!
    y += 98
    d.text((24, y), "CINZEL DO PEDREIRO · PEDRA 6 TOQUES (80 px)", font=F_XS, fill=(215, 212, 206))
    d.text((690, y), "CINZEL · MÚMIA 3 TOQUES (80 px)", font=F_XS, fill=(235, 140, 128))
    y += 18
    r6 = ["rock_00.png", "rock6_1.png", "rock6_2.png", "rock6_3.png", "rock6_4.png", "rock6_5.png", "rock_10_brk.png"]
    for i, nm in enumerate(r6):
        x = 24 + i * 88
        canvas.paste(load_st(nm, 80), (x, y))
        d.text((x + 22, y + 82), f"{i}/6" if i < 6 else "QUEBRA", font=F_XS, fill=(205, 196, 184))
    m3 = ["mummy_0.png", "mummy3_1.png", "mummy3_2.png", "mummy_5_brk.png"]
    for i, nm in enumerate(m3):
        x = 690 + i * 88
        canvas.paste(load_st(nm, 80), (x, y))
        d.text((x + 22, y + 82), f"{i}/3" if i < 3 else "QUEBRA", font=F_XS, fill=(232, 165, 154))

    # Row 4: Red Mummy 0..5 + Blue Mummy 0, 2, 4, Chamas (112px + 80px!)
    y += 112
    d.text((24, y), "MÚMIA VERMELHA · 5 TOQUES (112 px)", font=F_XS, fill=(235, 140, 128))
    d.text((760, y), "MÚMIA AZUL · EM CHAMAS (112 px)", font=F_XS, fill=(100, 195, 255))
    y += 18
    for i in range(6):
        nm = f"mummy_{i}.png" if i < 5 else "mummy_5_brk.png"
        x = 24 + i * 119
        canvas.paste(load_st(nm, 112), (x, y))
        d.text((x + 36, y + 114), f"{i}/5" if i < 5 else "QUEBRA", font=F_XS, fill=(235, 175, 165))
    b_list = [("blue_0.png", "0/5"), ("blue_2.png", "2/5"), ("blue_4.png", "4/5"), ("blue_5_brk.png", "CHAMAS!")]
    for i, (nm, lbl) in enumerate(b_list):
        x = 760 + i * 124
        canvas.paste(load_st(nm, 112), (x, y))
        d.text((x + 34, y + 114), lbl, font=F_XS, fill=(120, 205, 255))

    y += 134
    d.text((24, y), "80 PX:", font=F_XS, fill=meta["accent"])
    for i in range(6):
        nm = f"mummy_{i}.png" if i < 5 else "mummy_5_brk.png"
        canvas.paste(load_st(nm, 80), (80 + i * 88, y))
    for i, (nm, _) in enumerate(b_list):
        canvas.paste(load_st(nm, 80), (760 + i * 88, y))

    out_p = os.path.join(OUT_DIR, f"opt_{opt}_stages.png")
    canvas.save(out_p)
    print(f"SHEET {out_p}")


def build_comparison_80px():
    """Exact 80 px side-by-side comparison across A, B, C + hoje.png reference."""
    W, H = 1420, 560
    canvas = Image.new("RGB", (W, H), (22, 16, 13))
    d = ImageDraw.Draw(canvas)
    d.text((24, 14), "COMPARAÇÃO DIRETA EM TAMANHO REAL DO JOGO (80 × 80 PX)", font=F_BIG, fill=(242, 202, 118))

    hoje_p = os.path.join(OUT_DIR, "hoje.png")
    if os.path.exists(hoje_p):
        hj = Image.open(hoje_p).convert("RGB")
        hj.thumbnail((460, 100), Image.Resampling.LANCZOS)
        canvas.paste(hj, (24, 52))
        d.text((500, 74), "HOJE NO JOGO (pedra 0 / 5 / 9  ·  múmia 0 / 2 / 4)", font=F_MED, fill=(198, 186, 170))
        d.text((500, 98), "Pedra quase intacta em 9/10; múmia idêntica em 4/5.", font=F_SM, fill=(160, 148, 136))

    cols_r = [("rock_00.png", "0"), ("rock_01.png", "1"), ("rock_03.png", "3"), ("rock_05.png", "5"),
              ("rock_07.png", "7"), ("rock_09.png", "9"), ("rock_10_brk.png", "QUEBRA")]
    cols_m = [("mummy_0.png", "0"), ("mummy_1.png", "1"), ("mummy_2.png", "2"), ("mummy_3.png", "3"),
              ("mummy_4.png", "4"), ("mummy_5_brk.png", "QUEBRA")]
    cols_b = [("blue_2.png", "2"), ("blue_4.png", "4"), ("blue_5_brk.png", "CHAMAS")]

    y0 = 178
    d.text((196, y0 - 20), "PEDRA (0, 1, 3, 5, 7, 9, QUEBRA)", font=F_XS, fill=(210, 205, 196))
    d.text((796, y0 - 20), "MÚMIA VERMELHA (0–4, QUEBRA)", font=F_XS, fill=(235, 140, 128))
    d.text((1300 - 24, y0 - 20), "AZUL", font=F_XS, fill=(100, 195, 255))

    for ri, opt in enumerate(("a", "b", "c")):
        y = y0 + ri * 124
        st_dir = os.path.join(RAW_STILLS, opt)
        meta = OPT_META[opt]
        d.text((24, y + 20), f"OPÇÃO {opt.upper()}", font=F_BIG, fill=meta["accent"])
        d.text((24, y + 48), meta["short"].split(" · ")[1], font=F_SM, fill=(224, 214, 196))
        for i, (nm, lbl) in enumerate(cols_r):
            im = Image.open(os.path.join(st_dir, nm)).convert("RGB").resize((80, 80), Image.Resampling.LANCZOS)
            x = 196 + i * 84
            canvas.paste(im, (x, y))
            d.text((x + 34, y + 84), lbl, font=F_XS, fill=(195, 186, 174))
        for i, (nm, lbl) in enumerate(cols_m):
            im = Image.open(os.path.join(st_dir, nm)).convert("RGB").resize((80, 80), Image.Resampling.LANCZOS)
            x = 796 + i * 84
            canvas.paste(im, (x, y))
            d.text((x + 34, y + 84), lbl, font=F_XS, fill=(232, 162, 152))
        for i, (nm, lbl) in enumerate(cols_b):
            im = Image.open(os.path.join(st_dir, nm)).convert("RGB").resize((80, 80), Image.Resampling.LANCZOS)
            x = 1300 + i * 38 if False else 1300 + (i - 2) * 0
            # Keep inside 1420 width nicely: put 3 blue tiles tightly scaled 60px? Wait: use 1580 width for true 80px!
            pass

    # Re-create cleanly at 1580 px so ALL 16 tiles per row are TRUE 80×80 px!
    W = 1580
    canvas = Image.new("RGB", (W, H), (22, 16, 13))
    d = ImageDraw.Draw(canvas)
    d.text((24, 14), "COMPARAÇÃO DIRETA EM TAMANHO REAL DO JOGO (80 × 80 PX)", font=F_BIG, fill=(242, 202, 118))
    if os.path.exists(hoje_p):
        hj = Image.open(hoje_p).convert("RGB")
        hj.thumbnail((460, 100), Image.Resampling.LANCZOS)
        canvas.paste(hj, (24, 52))
        d.text((500, 72), "HOJE NO JOGO (pedra 0 / 5 / 9  ·  múmia 0 / 2 / 4)", font=F_MED, fill=(198, 186, 170))
        d.text((500, 98), "Pedra quase intacta em 9/10; múmia idêntica em 4/5.", font=F_SM, fill=(160, 148, 136))

    d.text((196, y0 - 20), "PEDRA (0, 1, 3, 5, 7, 9, QUEBRA)", font=F_XS, fill=(210, 205, 196))
    d.text((800, y0 - 20), "MÚMIA VERMELHA (0, 1, 2, 3, 4, QUEBRA)", font=F_XS, fill=(235, 140, 128))
    d.text((1318, y0 - 20), "MÚMIA AZUL (2, 4, CHAMAS)", font=F_XS, fill=(100, 195, 255))
    for ri, opt in enumerate(("a", "b", "c")):
        y = y0 + ri * 124
        st_dir = os.path.join(RAW_STILLS, opt)
        meta = OPT_META[opt]
        d.text((24, y + 18), f"OPÇÃO {opt.upper()}", font=F_BIG, fill=meta["accent"])
        d.text((24, y + 48), meta["short"].split(" · ")[1], font=F_SM, fill=(224, 214, 196))
        for i, (nm, lbl) in enumerate(cols_r):
            im = Image.open(os.path.join(st_dir, nm)).convert("RGB").resize((80, 80), Image.Resampling.LANCZOS)
            x = 196 + i * 84
            canvas.paste(im, (x, y))
            tw = d.textlength(lbl, font=F_XS)
            d.text((x + 40 - tw / 2, y + 84), lbl, font=F_XS, fill=(195, 186, 174))
        for i, (nm, lbl) in enumerate(cols_m):
            im = Image.open(os.path.join(st_dir, nm)).convert("RGB").resize((80, 80), Image.Resampling.LANCZOS)
            x = 800 + i * 84
            canvas.paste(im, (x, y))
            tw = d.textlength(lbl, font=F_XS)
            d.text((x + 40 - tw / 2, y + 84), lbl, font=F_XS, fill=(232, 162, 152))
        for i, (nm, lbl) in enumerate(cols_b):
            im = Image.open(os.path.join(st_dir, nm)).convert("RGB").resize((80, 80), Image.Resampling.LANCZOS)
            x = 1318 + i * 84
            canvas.paste(im, (x, y))
            tw = d.textlength(lbl, font=F_XS)
            d.text((x + 40 - tw / 2, y + 84), lbl, font=F_XS, fill=(115, 200, 255))

    out_p = os.path.join(OUT_DIR, "comparacao_80px.png")
    canvas.save(out_p)
    print(f"COMPARE {out_p}")


def build_audit_sheet(opt):
    """20 key frames across all 6 segments for frame-by-frame self-audit."""
    key_frames = [
        4, 12, 34, 67, 102, 114,          # Seg 1: stone 0, 1, 3, 6, 9, break
        140, 150, 174, 199,               # Seg 2a: mummy 0, 1, 3, break
        224, 242, 258,                    # Seg 2b: blue 2, 4, flame break
        312, 336, 362,                    # Seg 3: chisel 6/3
        406, 456,                         # Seg 4: rapid stone & mummy
        526, 602,                         # Seg 5: 80px neighbors stone & mummy
        # Plus 1 from Seg 6 if needed, swap last? Put 24 slots (6x4) to include Seg 6!
    ]
    key_frames += [650, 745, 795, 555]
    dst_dir = os.path.join(ENC_FRAMES, opt)
    tw, th = 288, 192
    canvas = Image.new("RGB", (tw * 6, th * 4), (16, 12, 10))
    d = ImageDraw.Draw(canvas)
    for i, f in enumerate(key_frames[:24]):
        p = os.path.join(dst_dir, f"f_{f:04d}.png")
        if not os.path.exists(p):
            continue
        im = Image.open(p).convert("RGB").resize((tw, th), Image.Resampling.LANCZOS)
        x, y = (i % 6) * tw, (i // 6) * th
        canvas.paste(im, (x, y))
        d.text((x + 6, y + th - 16), f"f={f}", font=F_XS, fill=(255, 224, 138))
    out_p = os.path.join(OUT_DIR, f"_audit_{opt}.png")
    canvas.save(out_p)
    print(f"AUDIT {out_p}")


def build_html():
    cards = []
    for opt in ("a", "b", "c"):
        m = OPT_META[opt]
        aud_items = [
            ("Pedra · sequência 1→10", f"audio/opt_{opt}_rock_seq10.wav"),
            ("Pedra · 1º toque", f"audio/opt_{opt}_rock_early.wav"),
            ("Pedra · 5º toque", f"audio/opt_{opt}_rock_mid.wav"),
            ("Pedra · 9º toque", f"audio/opt_{opt}_rock_late.wav"),
            ("Pedra · quebra final", f"audio/opt_{opt}_rock_break.wav"),
            ("Múmia · sequência 1→5", f"audio/opt_{opt}_mummy_seq5.wav"),
            ("Múmia · 1º toque", f"audio/opt_{opt}_mummy_early.wav"),
            ("Múmia · 4º toque", f"audio/opt_{opt}_mummy_late.wav"),
            ("Múmia vermelha · quebra", f"audio/opt_{opt}_mummy_break.wav"),
            ("Múmia azul · quebra em chamas", f"audio/opt_{opt}_blue_break.wav"),
            ("Sozinhos → com música do jogo", f"audio/opt_{opt}_mix_music.wav"),
        ]
        aud_html = "\n".join(
            f'<div class="aud"><label>{lbl}</label><audio controls preload="metadata" src="{src}"></audio></div>'
            for lbl, src in aud_items
        )
        cards.append(f"""
        <section class="card">
          <h2>{m['title']} <span class="badge">{m['sound']}</span></h2>
          <p>{m['desc']}</p>
          <p class="sub"><strong>Tremor de tela (sem vibração):</strong> {m['shake']} &nbsp;|&nbsp; <strong>Som:</strong> {m['audio_desc']}</p>
          <video controls preload="metadata" src="opt_{opt}.mp4"></video>
          <figure>
            <img src="opt_{opt}_stages.png" alt="Estágios da {m['short']}">
            <figcaption>Todos os estágios lado a lado (112 px ampliado e 80 px real), Cinzel do Pedreiro (6/3), múmia vermelha e múmia azul em chamas.</figcaption>
          </figure>
          <div class="aud-grid">{aud_html}</div>
        </section>""")

    html = f"""<!doctype html>
<html lang="pt-BR">
<head>
<meta charset="utf-8">
<title>Toques na Pedra e na Múmia — 3 Opções (Egistone)</title>
<style>
  :root {{ color-scheme: dark; }}
  body {{ margin: 0; font-family: "Segoe UI", Arial, sans-serif; background: #140f0c; color: #f0e6d6; line-height: 1.48; }}
  main {{ max-width: 1240px; margin: 0 auto; padding: 28px 20px 60px; }}
  h1 {{ margin: 0 0 6px; color: #f0c264; font-size: 28px; }}
  h2 {{ margin: 0 0 8px; color: #f0c264; font-size: 22px; display: flex; flex-wrap: wrap; align-items: center; gap: 10px; }}
  .lead {{ color: #cbbda7; margin: 0 0 20px; }}
  .badge {{ font-size: 13px; background: #2c2119; border: 1px solid #6b5239; color: #f2dfb8; padding: 3px 10px; border-radius: 999px; }}
  .card {{ background: #1d1612; border: 1px solid #3c2e22; border-radius: 14px; padding: 20px; margin: 24px 0; }}
  .sub {{ color: #d5c7b2; font-size: 14px; }}
  table {{ width: 100%; border-collapse: collapse; margin: 14px 0 6px; font-size: 14px; }}
  th, td {{ border-bottom: 1px solid #3a2d22; padding: 9px 10px; text-align: left; vertical-align: top; }}
  th {{ color: #f0c264; }}
  video {{ width: 100%; max-width: 860px; border-radius: 10px; border: 1px solid #4c3b2c; background: #000; display: block; margin: 14px 0; }}
  figure {{ margin: 16px 0; }}
  img {{ max-width: 100%; height: auto; border-radius: 10px; border: 1px solid #433326; display: block; }}
  figcaption {{ font-size: 13px; color: #bba992; margin-top: 6px; }}
  .aud-grid {{ display: grid; grid-template-columns: repeat(auto-fill, minmax(290px, 1fr)); gap: 10px; margin-top: 14px; }}
  .aud {{ background: #16100d; border: 1px solid #33271e; border-radius: 8px; padding: 8px 10px; }}
  .aud label {{ display: block; font-size: 12px; color: #dfd0b8; margin-bottom: 4px; }}
  .aud audio {{ width: 100%; height: 32px; }}
  .note {{ background: #261b14; border-left: 4px solid #e8b85c; padding: 12px 16px; border-radius: 6px; color: #e2d3bd; margin-top: 24px; }}
</style>
</head>
<body>
<main>
  <h1>Toques na Pedra e na Múmia — 3 Opções</h1>
  <p class="lead">Comparação de 3 abordagens distintas (malha 3D real do jogo no Blender + áudio sintetizado + tremor próprio, sem vibração de celular). Nada entrou no jogo ainda — escolha uma opção (ou combine visual de uma com som de outra).</p>

  <section class="card">
    <h2>Resumo das 3 opções</h2>
    <table>
      <tr><th>Opção</th><th>Quebra 3D</th><th>Múmia azul (final)</th><th>Tremor de tela</th><th>Identidade sonora</th></tr>
      <tr><td><strong>A · Cunha de Pedreira</strong></td><td>Fendas diagonais de clivagem; placas inclinam em degraus; 2 cunhas caem</td><td>Desintegra subindo em chamas azuis</td><td>Tranco vertical seco (martelo)</td><td>Talhadeira e Granito</td></tr>
      <tr><td><strong>B · Lascamento de Borda</strong></td><td>9 lascas externas caem a cada toque, mordendo a silhueta até o núcleo</td><td>Núcleo estoura em chamas azuis</td><td>Soco lateral oposto à lasca</td><td>Cascalho e Escama</td></tr>
      <tr><td><strong>C · Mosaico Radial</strong></td><td>Estrela ao redor de cratera central; 2 miolos caem abrindo furo real</td><td>Chama azul acende pelas fendas</td><td>Micro-tremor radial crescente</td><td>Percussão de Rocha e Tambor Oco</td></tr>
    </table>
    <p class="sub"><strong>Decisões já aplicadas:</strong> múmia azul tem os mesmos toques/sons e se desintegra em chamas; sem vibração de celular; combinação ao lado permanece igual.</p>
  </section>

  <section class="card">
    <h2>Comparação direta em 80 × 80 px (tamanho real do jogo)</h2>
    <figure>
      <img src="comparacao_80px.png" alt="Comparação 80px entre Opções A, B e C">
      <figcaption>No topo, o estado atual no jogo (<code>hoje.png</code>). Abaixo, pedra (0, 1, 3, 5, 7, 9, quebra), múmia vermelha (0–4, quebra) e múmia azul (2, 4, chamas) no tamanho real de 80 px.</figcaption>
    </figure>
  </section>

  {''.join(cards)}

  <div class="note">
    <strong>Referências registradas:</strong> <code>docs/art-references.md</code>. Todos os sons foram sintetizados por código em <code>tools/audio/toques_pedra_mumia_sfx.py</code> (sem gravações externas). Quem julga e escolhe é você.
  </div>
</main>
</body>
</html>
"""
    p = os.path.join(OUT_DIR, "index.html")
    with open(p, "w", encoding="utf-8") as f:
        f.write(html)
    print(f"HTML {p}")


def main():
    with open(os.path.join(OUT_DIR, "timeline.json"), "r", encoding="utf-8") as f:
        tl = json.load(f)
    for opt in ("a", "b", "c"):
        build_stage_sheet(opt)
        encode_option_video(opt, tl)
        build_audit_sheet(opt)
    build_comparison_80px()
    build_html()
    print("ALL_REVIEW_ASSETS_DONE")


if __name__ == "__main__":
    main()
