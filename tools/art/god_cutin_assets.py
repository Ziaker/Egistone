"""God cut-in (corte do deus): high-resolution strips of the approved character sheets for the chain cut-in.

Each strip is the head + gesture of the full figure (never the portrait square), cut from the 5016 px masters of
the Nilo kit and turned into RGBA by colour-to-alpha against the paper white: alpha = 1 - min(r, g, b) and the colour
is un-blended from white. Over the cut-in's cream paper the drawing reads exactly as on the sheet; above the paper
(the disc, horns and ears that break the top edge, as the kit asks for portraits) it reads as ink and wash over the
scene. No pixel is redrawn or regenerated.

Kit (kept outside the Godot root, same place tools/art/nilo_ui_assets.py reads): Z/Egistone-Kit-Nilo/Arte/
Run: python tools/art/god_cutin_assets.py [kit_dir]
Output: assets/ui/nilo/cutin_<god>.webp (only gods that exist in Data.GODS and have an approved sheet)
"""
import os
import sys

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
KIT = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(ROOT), "Egistone-Kit-Nilo")
OUT = os.path.join(ROOT, "assets", "ui", "nilo")
HEIGHT = 560   # strip height in px (drawn ~250 px tall in the 720 canvas: 2.2x headroom)

# god id -> (master sheet, crop in fractions of the sheet: x0, y0, x1, y1). The crop keeps the salient element
# (Ra's disc, Isis's horns, the jackal ears of Anubis, Set's ears and drumstick) at the top of the strip.
SHEETS = {
    "ra": ("Ra-Barqueiro-Hachuras-4x.png", (0.015, 0.0, 0.50, 0.30)),
    "isis": ("Isis-Tecela-do-Ceu-4x.png", (0.12, 0.0, 0.62, 0.285)),
    "anubis": ("Anubis-Guia-dos-Mortos-4x-Corrigido.png", (0.10, 0.0, 0.53, 0.33)),
    "set": ("Set-Tamboreiro-4x.png", (0.05, 0.035, 0.60, 0.345)),
}


def color_to_alpha(rgb: np.ndarray) -> np.ndarray:
    f = rgb.astype(np.float32) / 255.0
    a = 1.0 - f.min(axis=2)
    a = np.clip((a - 0.012) / 0.988, 0.0, 1.0)          # paper grain below ~3/255 stays fully clear
    safe = np.maximum(a, 1e-4)[..., None]
    col = (f - (1.0 - a[..., None])) / safe             # un-blend from white
    col = np.clip(col, 0.0, 1.0)
    return np.concatenate([col, a[..., None]], axis=2)


def main() -> None:
    for gid, (sheet, (x0, y0, x1, y1)) in SHEETS.items():
        src = Image.open(os.path.join(KIT, "Arte", sheet)).convert("RGB")
        w, h = src.size
        box = (int(x0 * w), int(y0 * h), int(x1 * w), int(y1 * h))
        crop = src.crop(box)
        crop = crop.resize((round(crop.width * HEIGHT / crop.height), HEIGHT), Image.LANCZOS)
        rgba = color_to_alpha(np.asarray(crop))
        img = Image.fromarray((rgba * 255.0 + 0.5).astype(np.uint8), "RGBA")
        out = os.path.join(OUT, f"cutin_{gid}.webp")
        img.save(out, "WEBP", quality=92, method=6, exact=True)
        print("wrote", os.path.relpath(out, ROOT), img.size)


if __name__ == "__main__":
    main()
