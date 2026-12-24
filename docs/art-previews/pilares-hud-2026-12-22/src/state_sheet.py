"""python state_sheet.py SHOTS_DIR OUT.png state[,state...]   side by side, one column per pillar and state"""
import sys
from PIL import Image
d, out, st = sys.argv[1], sys.argv[2], sys.argv[3].split(',')
ims = [Image.open(f'{d}/{p}/{s}.png').convert('RGB') for s in st for p in ('nilometro', 'naos', 'canopos')]
W = Image.new('RGB', (sum(i.width + 8 for i in ims), max(i.height for i in ims)))
x = 0
for i in ims:
    W.paste(i, (x, 0)); x += i.width + 8
W.save(out)
