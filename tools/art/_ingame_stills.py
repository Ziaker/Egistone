import os
import shutil
from PIL import Image

base = r"C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone\docs\art-previews\mummy-block-2026-12-16\ingame"
mm = os.path.join(base, "movie_mummy")
mc = os.path.join(base, "movie_clep")

pairs = [
    (mm, 112, "mummy_in_game_hud.png"),
    (mm, 150, "mummy_in_game_banner.png"),
    (mm, 250, "mummy_in_game_block.png"),
    (mm, 460, "mummy_in_game_two.png"),
    (mm, 575, "apep_in_game_banner.png"),
    (mc, 100, "clep_cards.png"),
    (mc, 148, "clep_pick.png"),
    (mc, 250, "clep_seq3.png"),
    (mc, 660, "clep_seq5.png"),
]
for src_dir, idx, name in pairs:
    shutil.copyfile(os.path.join(src_dir, "frame%08d.png" % idx), os.path.join(base, name))

# zoom on the red mummy tile in frame 250 (board cell at col 3, row 3 in 450x800 movie coordinates)
im = Image.open(os.path.join(mm, "frame00000250.png")).convert("RGB")
crop = im.crop((166, 326, 326, 446)).resize((640, 480), Image.LANCZOS)
crop.save(os.path.join(base, "mummy_in_game_zoom.png"))
print("stills written")
