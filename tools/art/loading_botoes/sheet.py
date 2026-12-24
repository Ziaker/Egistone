import sys
from PIL import Image
out, crop, cols = sys.argv[1], int(sys.argv[2]), int(sys.argv[3]); fs = sys.argv[4:]
ims = [Image.open(f'captures/foot/{f}.png').convert('RGB') for f in fs]
ims = [i.crop((0, i.height - crop, i.width, i.height)) if crop else i.resize((540, i.height // 2)) for i in ims]
w = max(i.width for i in ims) + 10; h = max(i.height for i in ims) + 10
o = Image.new('RGB', (w * cols, h * -(-len(ims) // cols)), 'white')
for k, i in enumerate(ims): o.paste(i, (k % cols * w, k // cols * h))
o.save(out)
