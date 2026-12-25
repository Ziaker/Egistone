"""Art of the night mode and of the coloured achievements (creator, 2026-12-23; docs/decisions.md §32).
  1. assets/ui/nilo/night/{full,head}_*.webp: the gods without the white ground they are painted on. By day they are multiplied over
     the paper; on a night ground they need their outline. The paint is not changed. RUN AGAIN WHEN THE ART OF A GOD CHANGES.
  2. assets/ui/stone_nilo/slab_{coral,plum,indigo,night_*}.png: ribbons of the kit in colours sampled from the paintings.
  3. assets/ui/stone_nilo/tag_*.png: the torn coloured end of a locked achievement.
Run: python tools/art/night_assets.py [gods [NAME ...] | slabs]      `gods horus` redoes only his two files"""
import glob
import os
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter
from scipy import ndimage as nd

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(os.path.dirname(HERE))
UI = os.path.join(ROOT, "assets", "ui", "nilo")
SLABS = os.path.join(ROOT, "assets", "ui", "stone_nilo")
RIBBONS = {
    "coral": ("#e78a61", {"rule": "#8e3924", "rule_a": 0.45}),      # Set, skin; carries brown text like the gold one
    "plum": ("#624645", {}),                                        # Anubis, robe
    "indigo": ("#6b6089", {}),                                      # Ra, trousers (84779d), one step darker so cream text reads
    "night_purple": ("#46365f", {}),
    "night_blue": ("#2b4a60", {}),
    "night_brown": ("#4c3431", {}),
}
# Horus's paint is sharper than the others': small holes between the crown and its curl and under the stools, and a thin ink edge that breaks
# into dashes when it is cut hard. His head is the portrait of the HUD, which already has its outline: (file, head px -> portrait px).
SMALL_HOLES = {"full_horus": 5}
SOFT_EDGE = ["full_horus"]
HAS_OUTLINE = {"head_horus": ("hud_b/portrait_horus.png", (1.08236, 0, 0, 0, 1.08070, 5.956))}
TAGS = ["gold", "coral", "carnelian", "plum", "indigo", "lapis"]      # noon to night: DAY in scripts/ui/ach_rows.gd


def gods(only=()):
    out_dir = os.path.join(UI, "night")
    os.makedirs(out_dir, exist_ok=True)
    for p in sorted(glob.glob(os.path.join(UI, "full_*.webp")) + glob.glob(os.path.join(UI, "head_*.webp"))):
        if only and os.path.basename(p).split("_")[1][:-5] not in only:
            continue
        name = os.path.basename(p)[:-5]
        if name in HAS_OUTLINE:
            own, to = HAS_OUTLINE[name]
            im = Image.open(os.path.join(os.path.dirname(UI), own)).convert("RGBa").transform(Image.open(p).size, Image.AFFINE, to, Image.BICUBIC).convert("RGBA")
            im.save(os.path.join(out_dir, name + ".webp"), quality=92, alpha_quality=100, method=6)
            print(name, "from", own)
            continue
        src = Image.open(p).convert("RGBA")
        a = np.asarray(Image.alpha_composite(Image.new("RGBA", src.size, "white"), src).convert("RGB"), np.float32)
        low = a.min(axis=2)
        lab, n = nd.label(low >= 240)      # painted whites are cream: their blue stays under 230
        size = np.bincount(lab.ravel(), minlength=n + 1)
        edge = set(np.unique(np.concatenate([lab[0], lab[-1], lab[:, 0], lab[:, -1]])))
        keep = np.array([i != 0 and (i in edge or size[i] > SMALL_HOLES.get(name, 30)) for i in range(n + 1)])      # and the holes between an arm and a staff
        ground = keep[lab]
        ground = nd.binary_dilation(ground, mask=low >= 190, iterations=9) | ground      # the pale rim the brush left around the ink
        near = nd.binary_dilation(ground, iterations=3)
        alpha = np.ones(low.shape, np.float32)
        alpha[near] = np.clip((255.0 - low[near]) / 110.0, 0, 1)      # the soft edge of the ink over white
        if name in SOFT_EDGE:
            white = keep[lab]
            paint = (a[..., 1] - a[..., 2] > 18) & (low >= 185) & ~nd.binary_dilation(white)      # ivory right behind the ink stays whole
            alpha[paint] = 1
            ground = white
        alpha[ground] = 0
        if os.path.basename(p).startswith("head_"):      # crumbs of the next portrait of the sheet
            bits, m = nd.label(alpha > 0.05)
            count = np.bincount(bits.ravel(), minlength=m + 1)
            alpha[(count < alpha.size * 0.004)[bits]] = 0
        rgb = np.where(alpha[..., None] > 0.02, (a - 255.0 * (1 - alpha[..., None])) / np.maximum(alpha[..., None], 0.02), a)
        im = Image.fromarray(np.dstack([np.clip(rgb, 0, 255), alpha * 255]).astype(np.uint8), "RGBA")
        im.save(os.path.join(out_dir, os.path.basename(p)), quality=92, alpha_quality=100, method=6)
        print(os.path.basename(p), "ground %.0f%%" % (ground.mean() * 100))


def nine(im, w, h, m=22):
    """The 9-slice of StoneUi at a fixed size."""
    out = Image.new("RGBA", (w, h))
    xs = [(0, m, 0, m), (m, im.width - m, m, w - m), (im.width - m, im.width, w - m, w)]
    ys = [(0, m, 0, m), (m, im.height - m, m, h - m), (im.height - m, im.height, h - m, h)]
    for a, b, c, d in xs:
        for e, f, g, i in ys:
            out.paste(im.crop((a, e, b, f)).resize((d - c, i - g), Image.LANCZOS), (c, g))
    return out


def slabs():
    sys.path.insert(0, HERE)
    import nilo_ui_assets as kit
    kit._paper = Image.open(os.path.join(UI, "paper.webp")).convert("RGB")
    for name, (colour, extra) in RIBBONS.items():
        kit.slab("slab_" + name, colour, **extra)
    # same cut as a row of the list (656 x 86, plus the 4 px border), torn on its right side
    tear, jag, k = 72, [2, -1, 1, -3, 3, 0, -2, 1, -2, 2], 4
    for name in TAGS:
        end = nine(Image.open(os.path.join(SLABS, "slab_%s.png" % name)).convert("RGBA").crop((0, 0, 408, 208)), 664, 94).crop((0, 0, 84, 94))
        end.putalpha(end.getchannel("A").point(lambda v: max(0, int((v - 153) * 2.5))))      # the paper alone: the row has the shadow
        mask = Image.new("L", (84 * k, 94 * k), 0)
        pts = [(0, 0)] + [((tear + j) * k, i * 94 * k / (len(jag) - 1)) for i, j in enumerate(jag)] + [(0, 94 * k)]
        ImageDraw.Draw(mask).polygon(pts, fill=255)
        mask = mask.resize((84, 94), Image.LANCZOS)
        shade = Image.new("RGBA", end.size, (40, 22, 38, 0))
        soft = ImageChops.offset(mask, 3, 1).filter(ImageFilter.GaussianBlur(1.6)).point(lambda v: int(v * 0.4))
        shade.putalpha(ImageChops.multiply(soft, end.getchannel("A")))
        end.putalpha(ImageChops.multiply(end.getchannel("A"), mask))
        Image.alpha_composite(shade, end).save(os.path.join(SLABS, "tag_%s.png" % name))
    print("slabs and tags written")


if __name__ == "__main__":
    what = sys.argv[1:] or ["gods", "slabs"]
    if "gods" in what:
        gods([w for w in what if w not in ("gods", "slabs")])
    if "slabs" in what:
        slabs()
