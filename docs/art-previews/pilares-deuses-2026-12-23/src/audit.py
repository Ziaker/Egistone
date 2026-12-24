"""Both pillars enlarged, for the visual audit.  python audit.py anubis dia-prontas dia-carga ..."""
import sys, tempfile
from pathlib import Path
from PIL import Image
M = Path(__file__).resolve().parents[1] / 'media'
p, states = sys.argv[1], sys.argv[2:]
for part, (a, b) in {'alto': (175, 720), 'baixo': (690, 1230)}.items():
    W = Image.new('RGB', (262 * len(states), b - a))
    for i, s in enumerate(states):
        m = Image.open(M / f'{p}-{s}.png').convert('RGB')
        W.paste(m.crop((0, a, 128, b)), (i * 262, 0)); W.paste(m.crop((592, a, 720, b)), (i * 262 + 130, 0))
    W.resize((W.width * 2, W.height * 2), Image.LANCZOS).save(Path(tempfile.gettempdir()) / 'egi-deuses' / f'aud_{p}_{part}.png')
