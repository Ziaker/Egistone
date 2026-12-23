"""Contact sheet of a recorded film, to judge its motion (card-choice prototypes, 2026-12-22).

python tools/art/_cc_sheet.py NAME MARK FROM TO STEP [--cols 6] [--w 300] [--crop x0,y0,x1,y1] [--fps 30]
NAME: folder under captures/cc recorded by tools/art/_cc_run.py movie:NAME; MARK: a mark of its log (spell, spell_ready, spell_pick, relic, ...);
FROM, TO, STEP in seconds after that mark. Writes captures/cc/NAME/sheet_MARK.png with the time of each picture.
"""
import argparse
import re
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

p = argparse.ArgumentParser()
p.add_argument("name")
p.add_argument("mark")
p.add_argument("t0", type=float)
p.add_argument("t1", type=float)
p.add_argument("step", type=float)
p.add_argument("--cols", type=int, default=6)
p.add_argument("--w", type=int, default=300)
p.add_argument("--crop", default="")
p.add_argument("--fps", type=int, default=30)
a = p.parse_args()
d = Path(__file__).resolve().parents[2] / "captures" / "cc" / a.name
marks = dict(re.findall(r"mark (\S+) frame=(\d+)", (d / "log.txt").read_text(encoding="utf-8", errors="replace")))
base = int(marks[a.mark])
font = ImageFont.truetype("C:/Windows/Fonts/arialbd.ttf", 17)
cells = []
n = round((a.t1 - a.t0) / a.step)
for i in range(n + 1):
    t = a.t0 + i * a.step
    f = d / f"f{base + round(t * a.fps):08d}.png"
    if not f.exists():
        continue
    im = Image.open(f).convert("RGB")
    if a.crop:
        im = im.crop(tuple(int(v) for v in a.crop.split(",")))
    im = im.resize((a.w, round(im.height * a.w / im.width)), Image.LANCZOS)
    g = ImageDraw.Draw(im)
    g.rectangle((0, 0, 62, 22), fill=(0, 0, 0))
    g.text((5, 1), f"{t:.2f}", font=font, fill=(255, 230, 150))
    cells.append(im)
w, h = cells[0].size
rows = -(-len(cells) // a.cols)
sheet = Image.new("RGB", (a.cols * (w + 6) + 6, rows * (h + 6) + 6), (24, 24, 28))
for i, im in enumerate(cells):
    sheet.paste(im, (6 + i % a.cols * (w + 6), 6 + i // a.cols * (h + 6)))
out = d / f"sheet_{a.mark}.png"
sheet.save(out)
print(out, sheet.size, len(cells), "pictures")
