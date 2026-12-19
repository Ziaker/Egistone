"""Puts the HUD over every filtered frame (score, cartouche, popup and callout animated with the chain moment)
and encodes one video per filter plus a labelled comparison grid.
Run: python tools/art/filter_video.py <filtered_dir> <out_dir>
"""
import glob
import os
import subprocess
import sys

from PIL import Image, ImageDraw, ImageFont

sys.path.insert(0, os.path.dirname(__file__))
import target_hud as th  # noqa: E402

FFMPEG = os.environ.get("FFMPEG", "C:/Users/zerke/go/bin/ffmpeg")
LABELS = {"premium": "SOFT LIT", "cel": "CLEAN CEL", "moebius": "MOEBIUS HATCH", "watercolor": "WATERCOLOUR",
          "riso": "RISO PRINT", "engraving": "HAND-COLOURED ENGRAVING", "tomb": "TOMB PAINTING",
          "inkpaint": "INK + PAINT"}
ORDER = ["premium", "cel", "moebius", "watercolor", "riso", "engraving", "tomb", "inkpaint"]


def hud_state(f):
    lerp = lambda a, b, t: a + (b - a) * max(0.0, min(1.0, t))
    t_arrive = (f - 41) / 4.0
    power = lerp(0.6, 0.78, t_arrive)
    score = int(lerp(12480, 12720, (f - 41) / 6.0))
    pop = None
    if 17 <= f <= 40:
        k = (f - 17) / 23.0
        pop = ("+240", int(640 - 70 * k), 1.0 if f < 34 else max(0.0, (40 - f) / 6.0))
    call = None
    if f >= 44:
        k = min(1.0, (f - 44) / 3.0)
        call = (1.55 - 0.55 * (1 - (1 - k) ** 3), 1.0)
    return f"{score:,}", power, call, pop


def main(src, out):
    os.makedirs(out, exist_ok=True)
    names = [n for n in ORDER if os.path.isdir(os.path.join(src, n))]
    for n in names:
        frames = sorted(glob.glob(os.path.join(src, n, "f*.png")))
        fdir = os.path.join(out, "frames_" + n)
        os.makedirs(fdir, exist_ok=True)
        for i, fp in enumerate(frames):
            im = Image.open(fp).resize((720, 1280), Image.BICUBIC)
            score, power, call, pop = hud_state(i)
            th.compose(im, score, power, "anim", call, pop).save(os.path.join(fdir, f"h{i:04d}.png"))
        subprocess.run([FFMPEG, "-y", "-loglevel", "error", "-framerate", "24", "-stream_loop", "1", "-i",
                        os.path.join(fdir, "h%04d.png"), "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18",
                        "-preset", "slow", "-movflags", "+faststart", os.path.join(out, f"filter-{n}.mp4")], check=True)
        print("video", n, flush=True)
    # comparison grid: 4 x 2 tiles of 360 x 640, each labelled
    gdir = os.path.join(out, "frames_grid")
    os.makedirs(gdir, exist_ok=True)
    count = len(glob.glob(os.path.join(out, "frames_" + names[0], "h*.png")))
    f = ImageFont.truetype(os.path.join(th.F, "BigShoulders-Bold.ttf"), 30)
    for i in range(count):
        g = Image.new("RGB", (1440, 1280), (20, 16, 14))
        d = ImageDraw.Draw(g)
        for k, n in enumerate(names):
            tile = Image.open(os.path.join(out, "frames_" + n, f"h{i:04d}.png")).resize((360, 640), Image.BICUBIC)
            x, y = (k % 4) * 360, (k // 4) * 640
            g.paste(tile, (x, y))
            d.rectangle([x, y + 594, x + 360, y + 640], fill=(20, 16, 14))
            d.text((x + 12, y + 600), f"{k + 1}. {LABELS[n]}", font=f, fill=(243, 234, 214))
        g.save(os.path.join(gdir, f"g{i:04d}.png"))
    subprocess.run([FFMPEG, "-y", "-loglevel", "error", "-framerate", "24", "-stream_loop", "1", "-i",
                    os.path.join(gdir, "g%04d.png"), "-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "18",
                    "-preset", "slow", "-movflags", "+faststart", os.path.join(out, "filters-grid.mp4")], check=True)
    print("grid done")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
