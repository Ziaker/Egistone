import glob
import os
import shutil

BASE = r"C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone\docs\art-previews\mummy-block-2026-12-16"
patterns = ["_screen_test*.png", "_screen_test*.png.import", "wip*.png", "wip*.png.import",
            "_audit_*.png", "_screen_test*.import"]
removed = []
for pat in patterns:
    for p in glob.glob(os.path.join(BASE, pat)):
        os.remove(p)
        removed.append(os.path.basename(p))
for d in ("_render_test", "ml_scene", "ml_test1",
          "frames_final_opt1", "frames_final_opt2", "frames_final_opt3",
          "frames_base_opt1", "frames_base_opt2", "frames_base_opt3"):
    p = os.path.join(BASE, d)
    if os.path.isdir(p):
        shutil.rmtree(p)
        removed.append(d + "/")
for old, new in (("_render_log.txt", "render_log.txt"), ("_video_build_log.txt", "video_build_log.txt")):
    a, b = os.path.join(BASE, old), os.path.join(BASE, new)
    if os.path.isfile(a):
        os.replace(a, b)
        removed.append(old + " -> " + new)
print("REMOVED", removed)
print("LEFT", sorted(os.listdir(BASE)))
