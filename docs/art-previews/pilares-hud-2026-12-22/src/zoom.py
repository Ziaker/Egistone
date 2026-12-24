"""Contact strips of both pillars at 2x, for the visual audit.  python zoom.py SHOTS_DIR"""
import sys
from PIL import Image
d = sys.argv[1]
for p in ('nilometro', 'naos', 'canopos'):
    a = {n: Image.open(f'{d}/{p}/{n}.png').convert('RGB') for n in ('mix', 'ready', 'ach', 'raise')}
    parts = [('mix', 0, 170), ('mix', 0, 700), ('ready', 0, 170), ('mix', 586, 170), ('ach', 586, 170), ('raise', 586, 430), ('mix', 586, 700)]
    W = Image.new('RGB', (7 * 272, 1100))
    for i, (n, x, y) in enumerate(parts):
        W.paste(a[n].crop((x, y, x + 134, y + 550)).resize((268, 1100), Image.LANCZOS), (i * 272, 0))
    W.save(f'{d}/zoom_{p}.png')
