"""Render the 4 s loop of a mummy-block option blend to PNG frames (headless).

blender -b option1.blend -P tools/art/mummy_render.py -- OUT_DIR [step=1] [res=720] [samples=16] [start=1] [end=120]
"""
import bpy
import os
import sys
import time

argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
out_dir = os.path.abspath(argv[0])
step = int(argv[1]) if len(argv) > 1 else 1
res = int(argv[2]) if len(argv) > 2 else 720
samples = int(argv[3]) if len(argv) > 3 else 16
start = int(argv[4]) if len(argv) > 4 else 1
end = int(argv[5]) if len(argv) > 5 else 120
os.makedirs(out_dir, exist_ok=True)
sc = bpy.context.scene
sc.render.resolution_x = res
sc.render.resolution_y = res
sc.render.resolution_percentage = 100
try:
    sc.eevee.taa_render_samples = samples
except Exception:
    pass
sc.render.image_settings.file_format = 'PNG'
sc.render.image_settings.color_mode = 'RGB'
t0 = time.time()
count = 0
for f in range(start, end + 1, step):
    sc.frame_set(f)
    sc.render.filepath = os.path.join(out_dir, "f_%04d.png" % f)
    bpy.ops.render.render(write_still=True)
    count += 1
print("RENDERED_DONE", count, "frames in", round(time.time() - t0, 1), "s ->", out_dir)
