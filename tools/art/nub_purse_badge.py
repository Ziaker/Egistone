"""Relic badge for the Nub Purse card (assets/art/relics/icons/nub_purse.png), in the flat style of the other
badges (night-blue disk, flat gold and turquoise shapes, palette sampled from golden_scarab.png): a tied leather
purse (nub, "gold") and three struck coins spilling out. Drawn at 4x, downsampled.

Run: python tools/art/nub_purse_badge.py
"""
import math
import os

from PIL import Image, ImageDraw

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "art", "relics", "icons", "nub_purse.png")
NAVY = (23, 32, 50, 255)
GOLD = (217, 158, 48, 255)
GOLD_LT = (240, 196, 92, 255)
TEAL = (38, 166, 154, 255)
S = 4
N = 256 * S


def p(x, y):
    return (x * S, y * S)


def main():
    im = Image.new("RGBA", (N, N), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([p(4, 4), p(252, 252)], fill=NAVY)
    # purse body: a round sack narrowing to the tied neck
    body = []
    for i in range(64):
        a = math.pi * 0.62 + i / 63 * math.pi * 1.76
        body.append(p(122 + math.cos(a) * 66, 150 - math.sin(a) * 62))
    body += [p(150, 86), p(94, 86)]
    d.polygon(body, fill=GOLD)
    # gathered mouth above the cord: soft lobes of leather
    for cx, cy, r in ((100, 76, 13), (122, 70, 15), (144, 76, 13)):
        d.ellipse([p(cx - r, cy - r), p(cx + r, cy + r)], fill=GOLD)
    d.rectangle([p(92, 76), p(152, 92)], fill=GOLD)
    # turquoise cord with a hanging tie
    d.rounded_rectangle([p(88, 84), p(156, 98)], radius=6 * S, fill=TEAL)
    d.line([p(150, 96), p(166, 122)], fill=TEAL, width=7 * S)
    d.ellipse([p(160, 116), p(174, 130)], fill=TEAL)
    # the sack's seam folds, in a lighter gold
    d.arc([p(70, 100), p(130, 200)], start=110, end=200, fill=GOLD_LT, width=5 * S)
    d.arc([p(118, 100), p(178, 200)], start=-20, end=70, fill=GOLD_LT, width=5 * S)
    # three coins spilling out at the foot, the front one with its beaded rim
    for cx, cy, r in ((70, 196, 24), (186, 192, 22), (128, 212, 26)):
        d.ellipse([p(cx - r, cy - r), p(cx + r, cy + r)], fill=GOLD_LT, outline=NAVY, width=4 * S)
        d.ellipse([p(cx - r * 0.55, cy - r * 0.55), p(cx + r * 0.55, cy + r * 0.55)], fill=GOLD)
        for k in range(14):
            a = k / 14 * math.tau
            bx, by = cx + math.cos(a) * r * 0.78, cy + math.sin(a) * r * 0.78
            d.ellipse([p(bx - 1.6, by - 1.6), p(bx + 1.6, by + 1.6)], fill=GOLD)
    im = im.resize((256, 256), Image.LANCZOS)
    im.save(OUT)
    print("wrote", OUT)


if __name__ == "__main__":
    main()
