"""Contact strip of the painted views: capital + first cards, and the base."""
import sys, tempfile
from PIL import Image
W = tempfile.gettempdir() + '/egi-deuses/'
for n in sys.argv[1:]:
    ims = [Image.open(W + f'{n}_{s}_paint.png') for s in 'LR']
    S = Image.new('RGB', (510 * 4, 1380))
    for i, (k, y) in enumerate([(0, 60), (1, 60), (0, 2700), (1, 2700)]):
        S.paste(ims[k].crop((0, y, 510, y + 1380)), (i * 510, 0))
    S.save(W + n + '_look.png')
