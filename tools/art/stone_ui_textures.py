"""Stone UI textures for the menu screens (creator's pick 2026-12-11: option B "Pedra Viva"). They reproduce the
approved prototype EXACTLY (docs/art-previews/hud-options/index.html, classes .B-slab / .B-lapis): a smooth radial
gradient face, an inset pale line on top and a darker band at the bottom, a solid extruded side and a soft drop
shadow. No grain, no pits, no flecks (creator, 2026-12-12: "o artefato não é sujo assim").

  .B-slab   radial-gradient(120% 90% at 30% 20%, #e0a56c 0%, #c98b55 45%, #9c6136 100%)
            inset 0 3px 0 rgba(255,230,190,.45), inset 0 -6px 0 rgba(70,35,15,.45), 0 10px 0 #5e3518, 0 18px 24px rgba(0,0,0,.55)
  .B-lapis  radial-gradient(120% 90% at 30% 20%, #3c64b0 0%, #24407a 55%, #142650 100%)
            inset 0 3px 0 rgba(170,200,255,.35), inset 0 -6px 0 rgba(5,10,30,.5), 0 10px 0 #0c1a3a, ...
  stat tiles radial-gradient(120% 90% at 30% 20%, <colour>, #3b2614 140%)

Baked as 9-slice sources for Godot StyleBoxTexture. python tools/art/stone_ui_textures.py (Pillow + numpy)
"""
import os

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
OUT = os.path.join(ROOT, "assets", "ui", "stone")
os.makedirs(OUT, exist_ok=True)

W = 400
FACE_H, SIDE_H, SHADOW = 200, 12, 26
H = FACE_H + SIDE_H + SHADOW
R = 12
SS = 4   # supersampling for smooth corners


def hexrgb(h):
    h = h.lstrip("#")
    return np.array([int(h[i:i + 2], 16) for i in (0, 2, 4)], dtype=np.float32)


def rounded_mask(w, h, r):
    m = Image.new("L", (w * SS, h * SS), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, w * SS - 1, h * SS - 1], r * SS, fill=255)
    return np.asarray(m.resize((w, h), Image.LANCZOS), dtype=np.float32) / 255.0


def radial(stops):
    """CSS radial-gradient(120% 90% at 30% 20%, ...) over the face; stops = [(pos 0..1+, '#hex'), ...]."""
    yy, xx = np.mgrid[0:FACE_H, 0:W].astype(np.float32) + 0.5
    t = np.sqrt(((xx - 0.3 * W) / (1.2 * W)) ** 2 + ((yy - 0.2 * FACE_H) / (0.9 * FACE_H)) ** 2)
    out = np.zeros((FACE_H, W, 3), np.float32)
    pos = [p for p, _ in stops]
    cols = [hexrgb(c) for _, c in stops]
    for ch in range(3):
        out[..., ch] = np.interp(t, pos, [c[ch] for c in cols])
    return out


def slab(name, stops, top_line, bottom_band, side):
    face = radial(stops)
    tl_rgb, tl_a = hexrgb(top_line[0]), top_line[1]
    bb_rgb, bb_a = hexrgb(bottom_band[0]), bottom_band[1]
    face[0:3] = face[0:3] * (1 - tl_a) + tl_rgb * tl_a
    face[FACE_H - 6:] = face[FACE_H - 6:] * (1 - bb_a) + bb_rgb * bb_a
    img = np.zeros((H, W, 4), np.float32)
    # 0 18px 24px rgba(0,0,0,.55)
    sh = Image.new("L", (W, H), 0)
    ImageDraw.Draw(sh).rounded_rectangle([2, 18, W - 3, FACE_H + 16], R, fill=int(255 * 0.55))
    img[..., 3] = np.asarray(sh.filter(ImageFilter.GaussianBlur(8)), np.float32) / 255.0
    # 0 10px 0 <side>: the solid extruded side
    side_m = rounded_mask(W, FACE_H, R)
    sc = hexrgb(side)
    sm = np.zeros((H, W), np.float32)
    sm[10:10 + FACE_H] = side_m
    img[..., :3] = np.where(sm[..., None] > 0, sc, img[..., :3])
    img[..., 3] = np.maximum(img[..., 3], sm)
    fm = side_m
    img[:FACE_H, :, :3] = img[:FACE_H, :, :3] * (1 - fm[..., None]) + face * fm[..., None]
    img[:FACE_H, :, 3] = np.maximum(img[:FACE_H, :, 3], fm)
    rgba = np.dstack([np.clip(img[..., :3], 0, 255), np.clip(img[..., 3] * 255, 0, 255)]).astype(np.uint8)
    # a transparent border (PAD px) so that when a slab leans, its visible edge comes from the filtered texture
    # alpha, not from the quad's geometric edge (which has no anti-aliasing in 2D and shows stair steps)
    padded = Image.new("RGBA", (W + 2 * PAD, H + 2 * PAD), (0, 0, 0, 0))
    padded.paste(Image.fromarray(rgba, "RGBA"), (PAD, PAD))
    padded.save(os.path.join(OUT, name + ".png"))


PAD = 4


def tile(name, colour):
    # radial-gradient(..., colour, #3b2614 140%): at t = 1 the colour is 1/1.4 of the way to the dark brown
    c, d = hexrgb(colour), hexrgb("#3b2614")
    mid = c + (d - c) * (1 / 1.4)
    slab(name, [(0.0, colour), (1.0, "#%02x%02x%02x" % tuple(int(v) for v in mid)), (1.4, "#3b2614")],
         ("#ffe6be", 0.45), ("#46230f", 0.45), "#%02x%02x%02x" % tuple(int(v * 0.42) for v in c))   # side: the same stone, darker (no sand rim under a green slab)


def disc(name, stops, top_line, side, size=136):
    """A round stone tablet (Journey stages): the same smooth radial face, a solid lower rim and a soft shadow."""
    s = size * SS
    face_r = s * 0.40
    cx, cy = s / 2, s * 0.44
    yy, xx = np.mgrid[0:s, 0:s].astype(np.float32)
    d_face = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)
    d_side = np.sqrt((xx - cx) ** 2 + (yy - cy - 8 * SS) ** 2)
    m_face = np.clip((face_r - d_face) / SS, 0, 1)
    m_side = np.clip((face_r - d_side) / SS, 0, 1)
    sh = Image.fromarray((np.clip((face_r - np.sqrt((xx - cx) ** 2 + (yy - cy - 16 * SS) ** 2)) / SS, 0, 1) * 140).astype(np.uint8)).filter(ImageFilter.GaussianBlur(6 * SS))
    sh = np.asarray(sh, np.float32) / 255.0
    t = np.sqrt(((xx - (cx - 0.4 * face_r)) / (2.4 * face_r)) ** 2 + ((yy - (cy - 0.6 * face_r)) / (1.8 * face_r)) ** 2)
    col = np.zeros((s, s, 3), np.float32)
    pos = [p for p, _ in stops]
    cols = [hexrgb(c) for _, c in stops]
    for ch in range(3):
        col[..., ch] = np.interp(t, pos, [c[ch] for c in cols])
    rim = np.clip((d_face - (face_r - 3 * SS)) / SS, 0, 1) * (yy < cy) * m_face
    tl = hexrgb(top_line[0])
    col = col * (1 - rim[..., None] * top_line[1]) + tl * rim[..., None] * top_line[1]
    rgb = col * m_face[..., None] + hexrgb(side) * (1 - m_face[..., None])
    alpha = np.maximum(np.maximum(m_face, m_side), sh * 0.55)
    rgb = np.where((m_face + m_side)[..., None] > 0, rgb, np.zeros(3))
    img = Image.fromarray(np.dstack([np.clip(rgb, 0, 255), alpha * 255]).astype(np.uint8), "RGBA").resize((size, size), Image.LANCZOS)
    img.save(os.path.join(OUT, name + ".png"))


def groove():
    w, h = 64, 20
    img = Image.new("RGBA", (w * SS, h * SS), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle([0, 5 * SS, w * SS - 1, 15 * SS], 5 * SS, fill=(107, 58, 24, 255))     # #6b3a18
    d.rounded_rectangle([0, 5 * SS, w * SS - 1, 8 * SS], 3 * SS, fill=(62, 32, 12, 255))       # inset shadow on top
    img.resize((w, h), Image.LANCZOS).save(os.path.join(OUT, "groove.png"))


def knob(size=44):
    # radial-gradient(circle at 35% 30%, #fff3cf, #f2b04a 50%, #8a5214) + 0 3px 0 #5e3518
    s = size * SS
    yy, xx = np.mgrid[0:s, 0:s].astype(np.float32)
    r = s * 0.40
    cx, cy = s / 2, s / 2 - s * 0.04
    m = np.clip((r - np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2)) / SS, 0, 1)
    under = np.clip((r - np.sqrt((xx - cx) ** 2 + (yy - cy - 3 * SS) ** 2)) / SS, 0, 1)
    t = np.clip(np.sqrt((xx - (cx - r + 0.7 * r)) ** 2 + (yy - (cy - r + 0.6 * r)) ** 2) / (r * 1.4), 0, 1)
    col = np.zeros((s, s, 3), np.float32)
    for ch, (a, b, c) in enumerate(zip(hexrgb("#fff3cf"), hexrgb("#f2b04a"), hexrgb("#8a5214"))):
        col[..., ch] = np.interp(t, [0, 0.5, 1], [a, b, c])
    rgb = col * m[..., None] + hexrgb("#5e3518") * (1 - m[..., None])
    alpha = np.maximum(m, under)
    Image.fromarray(np.dstack([np.clip(rgb, 0, 255), alpha * 255]).astype(np.uint8), "RGBA").resize((size, size), Image.LANCZOS).save(os.path.join(OUT, "knob.png"))


def glyphs():
    src = os.path.join(ROOT, "tools", "art", "stones")
    for n in ["sun", "pyramid", "scarab", "eye", "ankh", "lotus"]:
        m = Image.open(os.path.join(src, f"glyph_{n}.png")).convert("L").resize((160, 160), Image.LANCZOS)
        im = Image.new("RGBA", (160, 160), (255, 255, 255, 0))
        im.putalpha(m)
        im.save(os.path.join(OUT, f"glyph_{n}.png"))


if __name__ == "__main__":
    slab("slab_sand", [(0, "#e0a56c"), (0.45, "#c98b55"), (1.0, "#9c6136")], ("#ffe6be", 0.45), ("#46230f", 0.45), "#5e3518")
    # hover: the same slab a touch lighter
    slab("slab_sand_hot", [(0, "#ecb47c"), (0.45, "#d69a62"), (1.0, "#aa6c40")], ("#ffe6be", 0.5), ("#46230f", 0.45), "#5e3518")
    slab("slab_lapis", [(0, "#3c64b0"), (0.55, "#24407a"), (1.0, "#142650")], ("#aac8ff", 0.35), ("#050a1e", 0.5), "#0c1a3a")
    slab("slab_carnelian", [(0, "#e2603c"), (0.5, "#a8331c"), (1.0, "#6e1c0c")], ("#ffd0b8", 0.35), ("#2a0804", 0.5), "#3e0e05")
    tile("slab_emerald", "#62b071")
    tile("slab_turquoise", "#45c2b9")
    tile("slab_gold", "#f2b04a")
    disc("disc_sand", [(0, "#e0a56c"), (0.45, "#c98b55"), (1.0, "#9c6136")], ("#ffe6be", 0.45), "#5e3518")
    disc("disc_lapis", [(0, "#3c64b0"), (0.55, "#24407a"), (1.0, "#142650")], ("#aac8ff", 0.35), "#0c1a3a")
    disc("disc_gold", [(0, "#ffd27a"), (0.5, "#f2b04a"), (1.0, "#b57a24")], ("#fff5d2", 0.6), "#6b4210")
    groove()
    knob()
    glyphs()
    print("written to", OUT)
