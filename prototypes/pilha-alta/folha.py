"""Contact sheet of pictures in captures/debug/pilha-alta: python folha.py OUT.jpg y0 y1 columns width FILE ..."""
import sys
from pathlib import Path
from PIL import Image, ImageDraw
D = Path(__file__).resolve().parents[2] / "captures" / "debug" / "pilha-alta"
out, y0, y1, cols, w = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), int(sys.argv[4]), int(sys.argv[5])
ims = []
for f in sys.argv[6:]:
    im = Image.open(D / f).convert("RGB")
    im = im.crop((0, y0, im.width, min(y1, im.height)))
    ims.append((f, im.resize((w, round(im.height * w / im.width)), Image.LANCZOS)))
h = max(i.height for _, i in ims) + 4
sh = Image.new("RGB", (cols * (w + 4), ((len(ims) + cols - 1) // cols) * h), (20, 20, 20))
d = ImageDraw.Draw(sh)
for k, (n, im) in enumerate(ims):
    x, y = (k % cols) * (w + 4), (k // cols) * h
    sh.paste(im, (x, y))
    d.text((x + 6, y + 4), n, fill=(255, 0, 255))
sh.save(out, quality=90)
print(sh.size)
