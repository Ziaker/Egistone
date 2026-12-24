"""Records the real game with Movie Maker and trims the clip.  python film.py "nilometro naos canopos" [day night]"""
import re
import subprocess
import sys
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[4]
MEDIA = Path(__file__).resolve().parents[1] / 'media'
TMP = Path(tempfile.gettempdir()) / 'egi-pilares'
for p in sys.argv[1].split():
    for when in sys.argv[2:] or ['day', 'night']:
        avi = TMP / f'{p}_{when}.avi'
        fr = TMP / f'{p}_{when}'
        fr.mkdir(exist_ok=True)
        for f in fr.glob('*.png'):
            f.unlink()
        r = subprocess.run([str(ROOT / 'Godot_v4.7.2-stable_win64.exe'), '--path', str(ROOT), '--write-movie', str(avi), '--fixed-fps', '30',
                            '-s', 'res://prototypes/pilares-hud/film.gd', '--', '--fresh', f'--pil={p}', f'--frames={fr}', *(['--phase=7'] if when == 'night' else [])],
                           capture_output=True, text=True, errors='replace', timeout=580)
        log = r.stdout + r.stderr
        a, b = (int(re.search(k + r' (\d+)', log).group(1)) for k in ('FILM_START', 'FILM_END'))
        out = MEDIA / f'{p}{"" if when == "day" else "-noite"}.mp4'
        subprocess.run(['ffmpeg', '-loglevel', 'error', '-y', '-framerate', '30', '-i', str(fr / '%04d.png'), '-ss', f'{a / 30:.3f}', '-t', f'{(b - a) / 30:.3f}', '-i', str(avi),
                        '-map', '0:v', '-map', '1:a', '-shortest', '-c:v', 'libx264', '-preset', 'slow', '-crf', '17',
                        '-pix_fmt', 'yuv420p', '-c:a', 'aac', '-b:a', '160k', '-movflags', '+faststart', str(out)], check=True)
        info = subprocess.check_output(['ffprobe', '-loglevel', 'error', '-show_entries', 'stream=codec_type,width,height,nb_frames,duration', '-of', 'csv=p=0', str(out)], text=True)
        print(p, when, a, b, info.split(), [l for l in log.splitlines() if 'ERROR' in l][:4], flush=True)
