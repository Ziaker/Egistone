"""Nilo redesign (2026-12-18): copies the approved kit's resources into the game tree and bakes the UI textures.

Kit (kept outside the Godot root): Z/Egistone-Kit-Nilo (Egistone-Nilo-3D.html, Telas/, Fundos/, Recortes/, Fontes/).
Outputs:
  assets/fonts/nilo/            Cormorant Garamond Bold, Barlow Condensed Bold, Lato Bold (+ OFL notices)
  assets/ui/nilo/bg_*.webp      opening, journey and match paintings (941x1672)
  assets/ui/nilo/head_*.webp    god portraits, full_*.webp full figures (kit cut-outs, white paper ground)
  assets/ui/nilo/paper.webp     paper grain
  assets/ui/nilo/icons/*.svg    the kit's line pictograms (interface.js `paths`)
  assets/ui/stone_nilo/         9-slice slabs with the same margins as assets/ui/stone (StoneUi): ragged ribbon cut,
                                paper grain multiplied by the colour, a thin rule inside, a soft shadow below.
Run: python tools/art/nilo_ui_assets.py
"""
import os
import shutil

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
KIT = os.path.join(os.path.dirname(ROOT), "Egistone-Kit-Nilo")
UI = os.path.join(ROOT, "assets", "ui", "nilo")
SLABS = os.path.join(ROOT, "assets", "ui", "stone_nilo")
FONTS = os.path.join(ROOT, "assets", "fonts", "nilo")
for d in (UI, SLABS, FONTS, os.path.join(UI, "icons")):
    os.makedirs(d, exist_ok=True)

# art index of the kit -> catalogue id (only ids that exist in Data.GOD_IDS get used by the game)
ART = {0: "ra", 1: "anubis", 2: "set", 3: "isis", 4: "sobek"}


def copy_resources():
    for f in ("CormorantGaramond_700Bold.ttf", "BarlowCondensed_700Bold.ttf", "Lato_700Bold.ttf"):
        shutil.copy(os.path.join(KIT, "Fontes", f), os.path.join(FONTS, f))
        shutil.copy(os.path.join(KIT, "Licencas", f + ".txt"), os.path.join(FONTS, f.replace(".ttf", "-OFL.txt")))
    for src, dst in (("Abertura", "bg_title"), ("Jornada", "bg_journey"), ("Partida", "bg_game")):
        Image.open(os.path.join(KIT, "Fundos", src + ".png")).convert("RGB").save(os.path.join(UI, dst + ".webp"),
                                                                                    quality=92, method=6)
    for i, gid in ART.items():
        Image.open(os.path.join(KIT, "Recortes", f"head{i}.webp")).save(os.path.join(UI, f"head_{gid}.webp"), quality=94)
        Image.open(os.path.join(KIT, "Recortes", f"full{i}.webp")).save(os.path.join(UI, f"full_{gid}.webp"), quality=94)
    shutil.copy(os.path.join(KIT, "Recortes", "paper.webp"), os.path.join(UI, "paper.webp"))


# --------------------------------------------------------------------------------------------- icons
PATHS = [
    'M5 18Q20 5 36 14Q23 11 5 18 M6 23Q18 12 34 22Q20 31 6 23M16 26L14 35L11 28M23 26Q32 35 27 36Q24 36 25 33',
    'M20 4A16 16 0 1 0 20.1 4M20 16A4 4 0 1 0 20.1 16',
    'M4 32L20 5L36 32ZM5 36H35',
    'M16 10Q20 2 24 10ZM12 18Q20 11 28 18L27 28Q20 38 13 28ZM20 17V32M11 17L6 12V8M29 17L34 12V8M11 21L4 19M29 21L36 19M12 26L6 30V34M28 26L34 30V34',
    'M20 19C0 1 40 1 20 19M5 20H35M20 20V36',
    'M4 30L14 11L21 25L27 17L36 30ZM24 7A3 3 0 1 0 24 13A3 3 0 1 0 24 7',
    'M25 9L13 20L25 31', 'M15 9L27 20L15 31', 'M8 26L20 15L32 26', 'M14 10V30M26 10V30',
    'M20 5L34 13V25L20 35L6 25V13ZM6 13L20 21L34 13M20 21V35',
    'M10 6H30V13Q30 24 20 25Q10 24 10 13ZM10 10H4Q4 19 11 19M30 10H36Q36 19 29 19M20 25V33M12 34H28',
    'M6 30H34M9 25H31M13 25V15H27V25M8 15H32L20 4Z',
    'M6 10H34M6 20H34M6 30H34M13 6V14M26 16V24M17 26V34',
    'M6 20C12 7 18 13 20 20S31 32 34 20S24 9 20 20S7 31 6 20Z',
    'M7 10H33V34H7ZM14 6V13M26 6V13M7 17H33M15 25L19 29L26 22',
    'M8 34Q10 5 34 5Q34 26 8 34ZM6 36L26 13M14 28L15 18M19 23H26',
    'M10 5H30L28 13L13 28L10 35H30L27 28L12 13ZM15 10H25M15 31H25',
    'M8 6H32L28 16L22 19V30L30 34H10L18 30V19L12 16ZM11 12H29',
    'M20 4L25 14L36 16L28 24L30 35L20 30L10 35L12 24L4 16L15 14Z',
    'M6 20Q11 12 20 12T34 20Q20 36 6 20ZM20 15A5 5 0 1 0 20.1 15',
    'M5 9L17 6L24 11L35 19L31 31L16 36L7 27ZM17 6L15 16L24 22L16 36']
NAMES = ["eye", "sun", "pyramid", "scarab", "ankh", "mountains", "prev", "next", "up", "pause", "box", "trophy",
         "altar", "settings", "infinity", "calendar", "feather", "hourglass", "cup", "star", "wide_eye", "rock"]


def icons():
    for i, (name, d) in enumerate(zip(NAMES, PATHS)):
        sw = 4.3 if i in (1, 4, 9) else (2.3 if i == 0 else 2.7)
        extra = ''
        if i == 0:
            extra = '<circle fill="#ffffff" cx="18" cy="22" r="3"/>'
        if i == 2:
            extra = '<path fill="#ffffff" d="M20 6V31H35Z"/>'
        svg = (f'<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 40 40" width="160" height="160" fill="none" '
               f'stroke="#ffffff" stroke-linejoin="round" stroke-linecap="round" stroke-width="{sw}">'
               f'<path d="{d}"/>{extra}</svg>')
        with open(os.path.join(UI, "icons", name + ".svg"), "w", encoding="utf-8") as f:
            f.write(svg)


# --------------------------------------------------------------------------------------------- slabs
W, FACE_H, SIDE_H, SHADOW, PAD = 400, 200, 12, 26, 4
H = FACE_H + SIDE_H + SHADOW
SS = 4


def hexrgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float32)


def ragged_mask(w, h):
    """The kit's torn ribbon edge (interface.css clip-path) in pixels: on a 9-slice the jag must stay inside the
    corner margins, so it is a few pixels deep rather than a percentage of the box."""
    pts = [(0, 10), (48, 3), (112, 7), (192, 0), (300, 5), (w, 2), (w - 6, h * 0.52), (w, h - 8), (w - 84, h),
           (w - 192, h - 5), (96, h), (0, h - 7), (7, h * 0.49)]
    m = Image.new("L", (w * SS, h * SS), 0)
    ImageDraw.Draw(m).polygon([(x * SS, y * SS) for x, y in pts], fill=255)
    return np.asarray(m.resize((w, h), Image.LANCZOS), dtype=np.float32) / 255.0


_paper = None


def paper(w, h):
    global _paper
    if _paper is None:
        _paper = Image.open(os.path.join(KIT, "Recortes", "paper.webp")).convert("RGB")
    p = _paper.resize((max(w, 400), max(h, 125)), Image.LANCZOS).crop((0, 0, w, h))
    return np.asarray(p, dtype=np.float32) / 255.0


def slab(name, colour, rule="#efc078", rule_a=0.61, ink_light=False):
    face = paper(W, FACE_H) * hexrgb(colour)[None, None, :]
    if colour.lower() in ("#ffffff", "#fff"):
        face = paper(W, FACE_H) * 255.0
    m = ragged_mask(W, FACE_H)
    # inner rules: inset 5px top/bottom, 11px from the sides (.btn:before border-block)
    rr = hexrgb(rule)
    for y in (6, FACE_H - 7):
        face[y:y + 2, 14:W - 14] = face[y:y + 2, 14:W - 14] * (1 - rule_a) + rr * rule_a
    img = np.zeros((H, W, 4), np.float32)
    sh = Image.new("L", (W, H), 0)
    # it starts far enough inside for the blur to end before the border of the image and the top of the face
    ImageDraw.Draw(sh).rectangle([18, 26, W - 19, FACE_H + 10], fill=int(255 * 0.55))
    img[..., 3] = np.asarray(sh.filter(ImageFilter.GaussianBlur(7)), np.float32) / 255.0
    img[..., :3] = hexrgb("#281626")
    img[:FACE_H, :, :3] = img[:FACE_H, :, :3] * (1 - m[..., None]) + face * m[..., None]
    img[:FACE_H, :, 3] = np.maximum(img[:FACE_H, :, 3] * (1 - m), m)
    rgba = np.dstack([np.clip(img[..., :3], 0, 255), np.clip(img[..., 3] * 255, 0, 255)]).astype(np.uint8)
    padded = Image.new("RGBA", (W + 2 * PAD, H + 2 * PAD), (0, 0, 0, 0))
    padded.paste(Image.fromarray(rgba, "RGBA"), (PAD, PAD))
    padded.save(os.path.join(SLABS, name + ".png"))


def disc(name, fill, ring, outer):
    """Journey node: a round seal (interface.css .node)."""
    s = 136
    big = s * SS
    im = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = big / 2
    sh = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    ImageDraw.Draw(sh).ellipse([c - 58 * SS, c - 50 * SS, c + 58 * SS, c + 66 * SS], fill=(68, 37, 27, 140))
    im = Image.alpha_composite(im, sh.filter(ImageFilter.GaussianBlur(5 * SS)))
    d = ImageDraw.Draw(im)
    d.ellipse([c - 60 * SS, c - 60 * SS, c + 60 * SS, c + 60 * SS], fill=outer)
    d.ellipse([c - 55 * SS, c - 55 * SS, c + 55 * SS, c + 55 * SS], fill=ring)
    d.ellipse([c - 50 * SS, c - 50 * SS, c + 50 * SS, c + 50 * SS], fill=fill)
    im.resize((s, s), Image.LANCZOS).save(os.path.join(SLABS, name + ".png"))


def groove():
    w, h = 64, 20
    im = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 6 * SS, w * SS - 1, 14 * SS], 4 * SS, fill=(232, 197, 152, 255), outline=(117, 57, 47, 255),
                        width=SS * 2)
    im.resize((w, h), Image.LANCZOS).save(os.path.join(SLABS, "groove.png"))


def knob(size=44):
    big = size * SS
    im = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse([3 * SS, 5 * SS, big - 3 * SS, big - SS], fill=(40, 22, 38, 120))
    d.ellipse([3 * SS, 3 * SS, big - 5 * SS, big - 5 * SS], fill=(184, 71, 40, 255), outline=(255, 227, 165, 255),
              width=3 * SS)
    im.resize((size, size), Image.LANCZOS).save(os.path.join(SLABS, "knob.png"))


def ring():
    shutil.copy(os.path.join(ROOT, "assets", "ui", "stone", "ring.png"), os.path.join(SLABS, "ring.png"))


def glyphs():
    for n in ["sun", "pyramid", "scarab", "eye", "ankh", "lotus"]:
        shutil.copy(os.path.join(ROOT, "assets", "ui", "stone", f"glyph_{n}.png"), os.path.join(SLABS, f"glyph_{n}.png"))


if __name__ == "__main__":
    copy_resources()
    icons()
    # StoneUi kinds -> the kit's colours (interface.css): paper, petrol, red, gold, dark plum, crimson
    slab("slab_sand", "#ffffff", rule="#b88556", rule_a=0.7)
    slab("slab_sand_hot", "#fff7e6", rule="#b88556", rule_a=0.8)
    slab("slab_lapis", "#1b5966")
    slab("slab_lapis_plain", "#1b5966", rule_a=0.0)   # spell-upgrade cards: no gold rules (creator, 2026-12-18)
    slab("slab_carnelian", "#b64332")
    slab("slab_crimson", "#8e3226")
    slab("slab_emerald", "#1b4053")
    slab("slab_turquoise", "#228b8b")
    slab("slab_gold", "#f5bf64", rule="#8e3924", rule_a=0.45)
    slab("slab_granite", "#30222b")
    disc("disc_sand", (124, 73, 55, 255), (255, 227, 165, 255), (87, 48, 38, 255))
    disc("disc_lapis", (20, 103, 120, 255), (255, 227, 165, 255), (22, 67, 84, 255))
    disc("disc_gold", (245, 191, 100, 255), (255, 240, 202, 255), (142, 57, 36, 255))
    groove()
    knob()
    ring()
    glyphs()
    print("written:", UI, SLABS, FONTS)
