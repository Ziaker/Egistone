"""Relic badges: animated GIF sheets -> one sprite atlas per relic (assets/art/relics/anim/<id>.png).

The creator supplied three GIF sheets (docs/art-previews/relic-icons-animated/1.gif, 2.gif, 3.gif): five round badges
per sheet, 48 frames at 50 ms. Each badge is cropped, masked to its circle and packed into an 8 x 6 atlas of 112 px
frames (the game draws the badges at about 100 px). Relics without a GIF keep their static badge.

usage: python tools/art/relic_gifs.py
"""
import os
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
SRC = os.path.join(ROOT, "docs", "art-previews", "relic-icons-animated")
OUT = os.path.join(ROOT, "assets", "art", "relics", "anim")

SHEETS = {
    "1.gif": ["feather_of_maat", "hourglass", "papyrus_sandals", "djed_pillar", "papyrus_scroll"],
    "2.gif": ["oil_lamp", "copper_bracelet", "menat_necklace", "lotus_cup", "golden_scarab"],
    "3.gif": ["was_scepter", "lapis_collar", "khepresh_crown", "ankh_amulet", "eye_of_ra_amulet"],
}
CENTERS_X = [104, 275, 446, 617, 788]
CENTER_Y = 98
RADIUS = 70          # badge circle in the sheet
FRAME = 112          # px per frame in the atlas
COLS = 8


def circle_mask(size, radius_frac):
    ss = 4
    m = Image.new("L", (size * ss, size * ss), 0)
    d = ImageDraw.Draw(m)
    r = size * ss * radius_frac / 2.0
    c = size * ss / 2.0
    d.ellipse((c - r, c - r, c + r, c + r), fill=255)
    return m.resize((size, size), Image.LANCZOS)


def main():
    os.makedirs(OUT, exist_ok=True)
    mask = circle_mask(FRAME, 0.985)
    for fname, ids in SHEETS.items():
        gif = Image.open(os.path.join(SRC, fname))
        n = gif.n_frames
        rows = (n + COLS - 1) // COLS
        atlases = {i: Image.new("RGBA", (COLS * FRAME, rows * FRAME), (0, 0, 0, 0)) for i in ids}
        for f in range(n):
            gif.seek(f)
            fr = gif.convert("RGB")
            for k, rid in enumerate(ids):
                x = CENTERS_X[k]
                crop = fr.crop((x - RADIUS, CENTER_Y - RADIUS, x + RADIUS, CENTER_Y + RADIUS)).resize((FRAME, FRAME), Image.LANCZOS)
                tile = crop.convert("RGBA")
                tile.putalpha(mask)
                atlases[rid].paste(tile, ((f % COLS) * FRAME, (f // COLS) * FRAME))
        for rid, at in atlases.items():
            at.save(os.path.join(OUT, rid + ".png"), optimize=True)
            print(rid, n, "frames")


if __name__ == "__main__":
    main()
