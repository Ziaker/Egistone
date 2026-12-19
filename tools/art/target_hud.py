"""HUD layer of the board target frame (docs/ui-motion-direction.md: no rounded boxes, diagonal cuts, one god
accent; VISUAL_DESIGN.md: the power bar is a golden cartouche). Composited over the Blender render.
Run: python tools/art/target_hud.py <render.png> <out.png> [score] [power 0..1]
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
F = os.path.join(ROOT, "assets", "fonts")
INK = (42, 31, 26)
IVORY = (243, 234, 214)
GOLD = (230, 177, 78)
GOLD_HI = (255, 214, 120)


def font(name, size):
    return ImageFont.truetype(os.path.join(F, name), size)


def text(d, xy, s, f, fill, stroke=3, anchor="la"):
    d.text(xy, s, font=f, fill=fill, stroke_width=stroke, stroke_fill=INK, anchor=anchor)


def slab(d, pts, fill):
    d.polygon(pts, fill=fill)


def callout(hud, word, n, at, tier=2, scale=1.0, alpha=1.0):
    """Persona-style callout: an ink slab wipes in at an angle, the numeral slams down in gold."""
    x, y = at
    lay = Image.new("RGBA", hud.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    # speed lines behind
    for k in range(9):
        yy = y - 40 + k * 11
        d.line([(x - 220 + (k % 3) * 30, yy), (x + 240 - (k % 2) * 40, yy - 18)], fill=(255, 225, 160, 70), width=2)
    d.polygon([(x - 170, y - 30), (x + 150, y - 58), (x + 170, y + 22), (x - 150, y + 50)], fill=(158, 34, 34, 245))
    d.polygon([(x - 160, y - 24), (x + 140, y - 50), (x + 158, y + 16), (x - 142, y + 42)], outline=GOLD + (255,), width=3)
    f = font("BigShoulders-Bold.ttf", 54)
    d.text((x - 120, y - 12), word, font=f, fill=IVORY, anchor="lm", stroke_width=4, stroke_fill=INK)
    f2 = font("BigShoulders-Bold.ttf", 120)
    d.text((x + 92, y - 6), "×" + str(n), font=f2, fill=GOLD_HI, anchor="mm", stroke_width=6, stroke_fill=INK)
    lay = lay.rotate(6, center=(x, y), resample=Image.BICUBIC)
    if scale != 1.0:
        W, H = lay.size
        big = lay.resize((int(W * scale), int(H * scale)), Image.BICUBIC)
        lay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
        lay.alpha_composite(big, (int(x - x * scale), int(y - y * scale)) if False else (0, 0),
                            (int(x * scale - x), int(y * scale - y), int(x * scale - x) + W, int(y * scale - y) + H))
    if alpha < 1.0:
        a = lay.getchannel("A").point(lambda v: int(v * alpha))
        lay.putalpha(a)
    hud.alpha_composite(lay)


def popup(hud, s, at, alpha=1.0):
    lay = Image.new("RGBA", hud.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    d.text(at, s, font=font("BigShoulders-Bold.ttf", 40), fill=GOLD_HI, anchor="mm", stroke_width=4, stroke_fill=INK)
    if alpha < 1.0:
        lay.putalpha(lay.getchannel("A").point(lambda v: int(v * alpha)))
    hud.alpha_composite(lay)


def main(src, out, score="12,480", power=0.6, mode="calm"):
    compose(Image.open(src), score, power, mode).save(out)


def compose(img, score="12,480", power=0.6, mode="calm", call=None, pop=None):
    """call = (scale, alpha) of the CHAIN callout; pop = (text, y, alpha) of the score popup."""
    base = img.convert("RGBA")
    W, H = base.size
    hud = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(hud)
    # score: a slanted ink tab cut into the top-left corner
    slab(d, [(0, 14), (250, 14), (222, 104), (0, 104)], INK + (225,))
    d.line([(0, 108), (219, 108)], fill=GOLD + (255,), width=3)
    text(d, (22, 22), "SCORE", font("Jura-Medium.ttf", 17), GOLD, stroke=0)
    text(d, (20, 40), score, font("BigShoulders-Bold.ttf", 58), IVORY, stroke=0)
    # phase: mirrored tab, roman numeral, a slanted progress bar; pause at the corner
    slab(d, [(W - 236, 14), (W, 14), (W, 104), (W - 208, 104)], INK + (225,))
    d.line([(W - 205, 108), (W, 108)], fill=GOLD + (255,), width=3)
    text(d, (W - 196, 22), "PHASE", font("Jura-Medium.ttf", 17), GOLD, stroke=0)
    text(d, (W - 196, 38), "II", font("BigShoulders-Bold.ttf", 58), IVORY, stroke=0)
    bx, by = W - 140, 78
    d.polygon([(bx, by), (bx + 86, by), (bx + 80, by + 10), (bx - 6, by + 10)], fill=(90, 72, 60, 255))
    d.polygon([(bx, by), (bx + 86 * 0.42, by), (bx + 86 * 0.42 - 6, by + 10), (bx - 6, by + 10)], fill=GOLD + (255,))
    for k in (0, 1):
        d.rectangle([W - 44 + k * 13, 34, W - 37 + k * 13, 62], fill=IVORY + (255,))
    # power: a golden cartouche at the top centre, filling with the light of the matches
    cx, cy, cw, ch = W // 2, 150, 176, 58
    x0, x1 = cx - cw // 2, cx + cw // 2
    glow = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.rounded_rectangle([x0 - 6, cy - ch // 2 - 6, x1 + 6, cy + ch // 2 + 6], radius=ch // 2 + 6, fill=GOLD_HI + (int(110 * power),))
    hud.alpha_composite(glow.filter(ImageFilter.GaussianBlur(10)))
    d.rounded_rectangle([x0 - 5, cy - ch // 2 - 5, x1 + 5, cy + ch // 2 + 5], radius=ch // 2 + 5, outline=GOLD + (255,), width=3)
    d.rounded_rectangle([x0, cy - ch // 2, x1, cy + ch // 2], radius=ch // 2, fill=INK + (235,), outline=GOLD + (255,), width=2)
    # the cartouche holds five sun signs (N5); the light of the matches kindles them one by one
    d.rectangle([x1 + 5, cy - ch // 2 - 2, x1 + 12, cy + ch // 2 + 2], fill=GOLD + (255,))
    n = 5
    lit_layer = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    ld = ImageDraw.Draw(lit_layer)
    for k in range(n):
        sx = x0 + 26 + k * (cw - 52) / (n - 1)
        amt = max(0.0, min(1.0, power * n - k))
        r = 11
        d.ellipse([sx - r, cy - r, sx + r, cy + r], outline=(107, 90, 58, 255), width=4)
        d.ellipse([sx - 3, cy - 3, sx + 3, cy + 3], fill=(107, 90, 58, 255))
        if amt > 0.0:
            a8 = int(255 * amt)
            ld.ellipse([sx - r - 7, cy - r - 7, sx + r + 7, cy + r + 7], fill=GOLD_HI + (int(120 * amt),))
            ld2 = ImageDraw.Draw(hud)
    hud.alpha_composite(lit_layer.filter(ImageFilter.GaussianBlur(6)))
    for k in range(n):
        sx = x0 + 26 + k * (cw - 52) / (n - 1)
        amt = max(0.0, min(1.0, power * n - k))
        if amt > 0.0:
            r = 11
            a8 = int(255 * amt)
            d.ellipse([sx - r, cy - r, sx + r, cy + r], outline=GOLD_HI + (a8,), width=4)
            d.ellipse([sx - 3, cy - 3, sx + 3, cy + 3], fill=GOLD_HI + (a8,))
    # god of the run: bottom-left tab
    slab(d, [(0, H - 92), (262, H - 92), (236, H - 18), (0, H - 18)], INK + (225,))
    d.line([(0, H - 96), (258, H - 96)], fill=GOLD + (255,), width=3)
    text(d, (20, H - 90), "RA", font("BigShoulders-Bold.ttf", 46), GOLD, stroke=0)
    text(d, (22, H - 40), "LORD OF THE SUN", font("Jura-Medium.ttf", 16), IVORY, stroke=0)
    if mode == "chain":
        callout(hud, "CHAIN", 2, (360, 330))
        popup(hud, "+240", (250, 640))
    if call is not None:
        callout(hud, "CHAIN", 2, (360, 330), scale=call[0], alpha=call[1])
    if pop is not None:
        popup(hud, pop[0], (250, pop[1]), pop[2])
    base.alpha_composite(hud)
    return base.convert("RGB")


if __name__ == "__main__":
    a = sys.argv[1:]
    main(a[0], a[1], a[2] if len(a) > 2 else "12,480", float(a[3]) if len(a) > 3 else 0.6, a[4] if len(a) > 4 else "calm")
