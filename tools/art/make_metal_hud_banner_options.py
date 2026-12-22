"""Generates visual option sheet for the Metal Block HUD icon (top-right card) and banner ("METAL CAINDO!")."""
import math
import random
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

REPO = Path(__file__).resolve().parents[2]
OUT = REPO / "docs" / "art-previews" / "bloco-metal-3-opcoes-2026-12-21"
IMG = OUT / "img"

# 80px thumbnail of the chosen mix D
src_d = IMG / "metal_D_close.png"
if src_d.exists():
    Image.open(src_d).convert("RGBA").resize((80, 80), Image.Resampling.LANCZOS).save(IMG / "metal_D_80px.png")

def get_font(size, bold=False):
    candidates = [
        r"C:\Windows\Fonts\segoeuib.ttf" if bold else r"C:\Windows\Fonts\segoeui.ttf",
        r"C:\Windows\Fonts\arialbd.ttf" if bold else r"C:\Windows\Fonts\arial.ttf",
        r"C:\Windows\Fonts\calibrib.ttf" if bold else r"C:\Windows\Fonts\calibri.ttf",
    ]
    for p in candidates:
        if Path(p).exists():
            return ImageFont.truetype(p, size)
    return ImageFont.load_default()

BG = (20, 18, 16, 255)
PANEL = (31, 27, 23, 255)
BORDER = (68, 60, 50, 255)
STEEL = (107, 118, 132, 255)       # #6b7684 chosen by creator
STEEL_DARK = (54, 62, 72, 255)
STEEL_LIGHT = (176, 188, 204, 255)
STEEL_HI = (226, 234, 244, 255)
INK_DARK = (26, 30, 36, 255)
GOLD = (232, 202, 128, 255)
CREAM = (244, 238, 226, 255)
MUTED = (176, 164, 148, 255)

W, H = 980, 820
canvas = Image.new("RGBA", (W, H), BG)
draw = ImageDraw.Draw(canvas)

f_title = get_font(26, bold=True)
f_h2 = get_font(18, bold=True)
f_sub = get_font(14, bold=False)
f_banner = get_font(34, bold=True)
f_badge = get_font(18, bold=True)
f_sec = get_font(16, bold=True)

draw.text((28, 20), "Bloco de Metal — Opções de Ícone (HUD) e Banner", fill=(238, 218, 174, 255), font=f_title)
draw.text((28, 52), "Cor escolhida: cinza-aço #6b7684  ·  Texto: \"METAL CAINDO!\" / \"METAL FALLING!\"  ·  Partículas: brilho", fill=MUTED, font=f_sub)

# ------------------------------------------------------------------ Section 1: 3 HUD Icon Options
draw.text((28, 92), "1. Ícone no topo direito (card 68×68 rotacionado, aparece nos últimos 10 s)", fill=CREAM, font=f_h2)

def draw_card(base, cx, cy, label, sublabel, glyph_kind):
    # Panel background
    x0, y0 = cx - 140, cy - 110
    draw.rounded_rectangle([x0, y0, x0 + 280, y0 + 215], radius=12, fill=PANEL, outline=BORDER, width=2)
    draw.text((x0 + 16, y0 + 12), label, fill=GOLD, font=f_h2)
    draw.text((x0 + 16, y0 + 36), sublabel, fill=MUTED, font=f_sub)

    # Render card at 2x then rotate subtly (-3 deg)
    cw, ch = 136, 136
    card = Image.new("RGBA", (cw + 40, ch + 40), (0, 0, 0, 0))
    cd = ImageDraw.Draw(card)
    ox, oy = 20, 20
    # Drop shadow
    cd.rounded_rectangle([ox + 6, oy + 8, ox + cw + 6, oy + ch + 8], radius=14, fill=(0, 0, 0, 120))
    # Paper card in steel grey #6b7684 with textured edge
    cd.rounded_rectangle([ox, oy, ox + cw, oy + ch], radius=14, fill=STEEL, outline=STEEL_DARK, width=5)
    cd.rounded_rectangle([ox + 6, oy + 6, ox + cw - 6, oy + ch - 6], radius=10, outline=(160, 172, 188, 120), width=2)

    # Subtle steel highlight sweep
    ov = Image.new("RGBA", card.size, (0, 0, 0, 0))
    od = ImageDraw.Draw(ov)
    od.polygon([(ox + 18, oy + 6), (ox + 56, oy + 6), (ox + 18, oy + 128), (ox + 6, oy + 128)], fill=(255, 255, 255, 28))
    card = Image.alpha_composite(card, ov)
    cd = ImageDraw.Draw(card)

    # Pencil-style glyph in 40-unit box mapped into card center
    gx, gy, gs = ox + 24, oy + 20, 88
    def pt(u, v):
        return (gx + u / 40.0 * gs, gy + v / 40.0 * gs)

    stroke_w = 5
    col = INK_DARK
    hi = STEEL_HI

    if glyph_kind == "A":
        # Anvil silhouette
        pts = [pt(4, 14), pt(12, 14), pt(13, 11), pt(34, 11), pt(30, 19), pt(24, 21),
               pt(25, 28), pt(33, 33), pt(7, 33), pt(15, 28), pt(16, 21), pt(10, 19)]
        cd.polygon(pts, fill=STEEL_LIGHT, outline=col)
        cd.line(pts + [pts[0]], fill=col, width=stroke_w, joint="curve")
        cd.line([pt(15, 14), pt(29, 14)], fill=hi, width=3)
    elif glyph_kind == "B":
        # Chamfered metal ingot / bar
        top = [pt(11, 13), pt(29, 13), pt(35, 24), pt(5, 24)]
        front = [pt(5, 24), pt(35, 24), pt(37, 31), pt(3, 31)]
        cd.polygon(top, fill=STEEL_HI, outline=col)
        cd.polygon(front, fill=(132, 144, 160, 255), outline=col)
        cd.line(top + [top[0]], fill=col, width=stroke_w, joint="curve")
        cd.line(front + [front[0]], fill=col, width=stroke_w, joint="curve")
        cd.line([pt(14, 16), pt(26, 16)], fill=(255, 255, 255, 170), width=3)
        cd.line([pt(17, 13), pt(13, 24)], fill=(255, 255, 255, 110), width=2)
    else:
        # Falling framed metal cube (matches chosen mix D!)
        cd.rectangle([pt(10, 16), pt(30, 36)], fill=STEEL_LIGHT, outline=col, width=stroke_w)
        cd.rectangle([pt(15, 21), pt(25, 31)], fill=STEEL_DARK, outline=col, width=3)
        # Speed / fall lines above
        cd.line([pt(13, 5), pt(13, 12)], fill=hi, width=4)
        cd.line([pt(20, 3), pt(20, 12)], fill=hi, width=4)
        cd.line([pt(27, 6), pt(27, 12)], fill=hi, width=4)

    # Rotate -3 deg and paste at ~92px so it looks crisp in preview + show exact 68px beside it
    card_rot = card.rotate(3, resample=Image.Resampling.BICUBIC, expand=True)
    card_preview = card_rot.resize((112, 112), Image.Resampling.LANCZOS)
    canvas.alpha_composite(card_preview, (x0 + 24, y0 + 74))

    # Count badge (bottom-right) and 10s countdown (top-right)
    bx, by = x0 + 114, y0 + 160
    draw.ellipse([bx - 16, by - 16, bx + 16, by + 16], fill=(42, 34, 28, 255), outline=GOLD, width=2)
    draw.text((bx - 6, by - 12), "2", fill=CREAM, font=f_badge)
    draw.text((x0 + 100, y0 + 68), "9s", fill=CREAM, font=f_sec, stroke_width=2, stroke_fill=(32, 24, 18, 255))

    # Actual in-game 68x68 thumbnail
    card_68 = card_rot.resize((68, 68), Image.Resampling.LANCZOS)
    canvas.alpha_composite(card_68, (x0 + 178, y0 + 96))
    draw.text((x0 + 176, y0 + 172), "68×68 real", fill=MUTED, font=get_font(12))

draw_card(canvas, 170, 240, "Ícone A — Bigorna", "Silhueta de bigorna pesada", "A")
draw_card(canvas, 490, 240, "Ícone B — Lingote", "Barra chanfrada de aço", "B")
draw_card(canvas, 810, 240, "Ícone C — Bloco caindo", "Moldura D + linhas de queda", "C")

# ------------------------------------------------------------------ Section 2: 3 Banner Options
draw.text((28, 368), "2. Banner de anúncio (\"METAL CAINDO!\" / \"METAL FALLING!\", cor #6b7684)", fill=CREAM, font=f_h2)

def draw_banner_option(y_top, label, desc, kind):
    x0, bw, bh = 28, 924, 126
    draw.rounded_rectangle([x0, y_top, x0 + bw, y_top + bh], radius=12, fill=PANEL, outline=BORDER, width=2)
    draw.text((x0 + 16, y_top + 10), label, fill=GOLD, font=f_h2)
    draw.text((x0 + 300, y_top + 13), desc, fill=MUTED, font=f_sub)

    rx, ry, rw, rh = x0 + 72, y_top + 42, 780, 68
    rib = Image.new("RGBA", (rw, rh + 16), (0, 0, 0, 0))
    rd = ImageDraw.Draw(rib)

    # Ribbon base
    rd.rectangle([0, 6, rw, 6 + rh], fill=(0, 0, 0, 95))  # shadow offset
    rd.rectangle([0, 0, rw, rh], fill=STEEL)

    rng = random.Random(20261221 + ord(kind))
    if kind == "A":
        # Hammered facets texture (matches Option A face!) clipped inside ribbon + diagonal shine band
        ov_tex = Image.new("RGBA", (rw, rh), (0, 0, 0, 0))
        od_tex = ImageDraw.Draw(ov_tex)
        for _ in range(260):
            px = rng.uniform(0, rw)
            py = rng.uniform(0, rh)
            rad = rng.uniform(8, 17)
            tone = rng.randint(-28, 28)
            col = (max(0, min(255, STEEL[0] + tone)),
                   max(0, min(255, STEEL[1] + tone)),
                   max(0, min(255, STEEL[2] + tone + 4)), 120)
            od_tex.ellipse([px - rad, py - rad, px + rad, py + rad], fill=col)
        # Diagonal glint sweep (soft translucent highlight)
        od_tex.polygon([(205, 0), (268, 0), (218, rh), (155, rh)], fill=(235, 244, 255, 68))
        od_tex.polygon([(284, 0), (304, 0), (254, rh), (234, rh)], fill=(235, 244, 255, 46))
        rib.alpha_composite(ov_tex, (0, 0))
        rd = ImageDraw.Draw(rib)
        rd.rectangle([0, 0, rw - 1, rh - 1], outline=STEEL_DARK, width=4)
        rd.line([(4, 4), (rw - 4, 4)], fill=STEEL_HI, width=2)
    elif kind == "B":
        # Brushed steel streaks (alpha-composited!) + thick chamfered steel ingot frame (matches Option B ornament!)
        ov_b = Image.new("RGBA", (rw, rh), (0, 0, 0, 0))
        od_b = ImageDraw.Draw(ov_b)
        for _ in range(220):
            py = rng.uniform(6, rh - 6)
            px = rng.uniform(4, rw - 80)
            ln = rng.uniform(35, 140)
            a = rng.randint(18, 48)
            c = (225, 235, 248, a) if rng.random() > 0.45 else (32, 38, 46, a)
            od_b.line([(px, py), (px + ln, py)], fill=c, width=1)
        rib.alpha_composite(ov_b, (0, 0))
        rd = ImageDraw.Draw(rib)
        # Thick outer dark steel bevel frame (matches B frame)
        rd.rectangle([0, 0, rw - 1, rh - 1], outline=STEEL_DARK, width=9)
        rd.rectangle([5, 5, rw - 6, rh - 6], outline=STEEL_LIGHT, width=2)
        # Chamfered corner notches
        for cx, cy in [(0, 0), (rw - 12, 0), (0, rh - 12), (rw - 12, rh - 12)]:
            rd.rectangle([cx, cy, cx + 11, cy + 11], fill=(31, 27, 23, 255))
            rd.rectangle([cx + 2, cy + 2, cx + 9, cy + 9], fill=STEEL_DARK)
    else:
        # Matte steel band with cold metallic shimmer stars / glints (alpha-composited!)
        ov_c = Image.new("RGBA", rib.size, (0, 0, 0, 0))
        od_c = ImageDraw.Draw(ov_c)
        for _ in range(28):
            px = rng.uniform(20, rw - 20)
            py = rng.uniform(8, rh - 8)
            sz = rng.uniform(4, 11)
            alpha = rng.randint(120, 230)
            od_c.polygon([(px, py - sz), (px + sz * 0.25, py - sz * 0.25),
                          (px + sz, py), (px + sz * 0.25, py + sz * 0.25),
                          (px, py + sz), (px - sz * 0.25, py + sz * 0.25),
                          (px - sz, py), (px - sz * 0.25, py - sz * 0.25)],
                         fill=(235, 245, 255, alpha))
        for gx, gy, sz in [(140, rh + 6, 5), (320, rh + 9, 6), (520, rh + 5, 4), (660, rh + 8, 5)]:
            od_c.polygon([(gx, gy - sz), (gx + sz * 0.3, gy - sz * 0.3),
                          (gx + sz, gy), (gx + sz * 0.3, gy + sz * 0.3),
                          (gx, gy + sz), (gx - sz * 0.3, gy + sz * 0.3),
                          (gx - sz, gy), (gx - sz * 0.3, gy - sz * 0.3)],
                         fill=(235, 245, 255, 225))
        rib = Image.alpha_composite(rib, ov_c)
        rd = ImageDraw.Draw(rib)
        rd.rectangle([0, 0, rw - 1, rh - 1], outline=STEEL_DARK, width=3)
        rd.rectangle([0, rh - 5, rw, rh], fill=(54, 62, 72, 255))

    # Text centered
    txt = "METAL CAINDO!"
    bb = rd.textbbox((0, 0), txt, font=f_banner)
    tw, th = bb[2] - bb[0], bb[3] - bb[1]
    tx, ty = (rw - tw) // 2, (rh - th) // 2 - 4
    rd.text((tx, ty + 2), txt, fill=(20, 24, 30, 210), font=f_banner)
    rd.text((tx, ty), txt, fill=(248, 246, 240, 255), font=f_banner, stroke_width=3, stroke_fill=(32, 38, 46, 255))

    canvas.alpha_composite(rib, (rx, ry))

draw_banner_option(406, "Banner A — Chapa Martelada", "Textura Voronoi da A + brilho diagonal + borda de aço", "A")
draw_banner_option(544, "Banner B — Viga de Aço", "Riscos escovados + moldura chanfrada grossa da B", "B")
draw_banner_option(682, "Banner C — Aço com Brilho", "Faixa cinza-aço fosca + estrelas de brilho (igual às partículas)", "C")

out_path = IMG / "metal_hud_banner_options.png"
canvas.save(out_path)
print("SAVED:", out_path)
