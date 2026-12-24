"""Joins the clay previews of the busts (preview.shot -> pvb_*)."""
import tempfile
from PIL import Image
W = tempfile.gettempdir() + '/egi-deuses/'
ims = [Image.open(W + f'pvb_{n}{s}.png').convert('RGB') for n in ('anubis', 'ra') for s in 'LR']
S = Image.new('RGB', (sum(m.width for m in ims), 800))
x = 0
for m in ims:
    S.paste(m, (x, 0))
    x += m.width
S.save(W + 'busts.png')
