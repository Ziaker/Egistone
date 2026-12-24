"""Both pillars of every pair in every HUD state, enlarged, for the visual audit.  python audit.py"""
import subprocess, sys, tempfile
from pathlib import Path
from PIL import Image
H = Path(__file__).resolve().parent
B = Path(tempfile.gettempdir()) / 'egi-pilares'
names = sys.argv[1] if len(sys.argv) > 1 else 'nilometro naos canopos'
subprocess.run([sys.executable, str(H / 'shots.py'), str(B / 'final'), names, '--states=empty,mix,ready,cool,seal,ach,raise'], check=True)
subprocess.run([sys.executable, str(H / 'shots.py'), str(B / 'finaln'), names, '--phase=7', '--states=mix,ach,raise'], check=True)
for p in names.split():
    for part, (y0, y1) in {'alto': (150, 720), 'baixo': (690, 1260)}.items():
        for k, ims in ((1, [('final', s) for s in ('empty', 'mix', 'ready', 'cool', 'seal')]), (2, [('final', 'ach'), ('final', 'raise'), ('finaln', 'mix'), ('finaln', 'ach')])):
            W = Image.new('RGB', (282 * len(ims), 570))
            for i, (d, s) in enumerate(ims):
                m = Image.open(B / d / p / f'{s}.png').convert('RGB')
                W.paste(m.crop((0, y0, 134, y1)), (i * 282, 0))
                W.paste(m.crop((586, y0, 720, y1)), (i * 282 + 136, 0))
            W.resize((W.width * 3 // 2, 855), Image.LANCZOS).save(B / f'aud_{p}_{part}_{k}.png')
