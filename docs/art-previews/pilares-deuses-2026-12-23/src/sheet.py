import sys, tempfile
from pathlib import Path
from PIL import Image
W = Path(tempfile.gettempdir()) / 'egi-deuses'
for n in sys.argv[1:]:
    ims = [Image.open(W / f'pv_{n}{k}{s}.png').convert('RGB') for k in range(3) for s in 'LR']
    S = Image.new('RGB', (sum(i.width for i in ims), ims[0].height))
    x = 0
    for i in ims:
        S.paste(i, (x, 0)); x += i.width
    S.save(W / f'sheet_{n}.png'); print(S.size)
