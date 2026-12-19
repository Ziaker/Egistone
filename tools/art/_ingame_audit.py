import os
import cv2
import numpy as np
from PIL import Image

base = r"C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone\docs\art-previews\mummy-block-2026-12-16\ingame"
jobs = [("ingame_red_mummy.mp4", 1.25, 16, "audit_mummy.png"),
        ("ingame_clepsidra.mp4", 1.65, 16, "audit_clep.png"),
        ("ingame_two_mummies.mp4", 1.68, 16, "audit_two_mummies.png")]
for fn, step, count, out in jobs:
    cap = cv2.VideoCapture(os.path.join(base, fn))
    fps = cap.get(cv2.CAP_PROP_FPS)
    total = int(cap.get(cv2.CAP_PROP_FRAME_COUNT))
    w = int(cap.get(cv2.CAP_PROP_FRAME_WIDTH))
    h = int(cap.get(cv2.CAP_PROP_FRAME_HEIGHT))
    tw, th = 225, 400
    cols = 8
    rows = (count + cols - 1) // cols
    grid = np.zeros((rows * th, cols * tw, 3), np.uint8)
    for i in range(count):
        t = min(total / fps - 0.05, i * step)
        cap.set(cv2.CAP_PROP_POS_FRAMES, int(t * fps))
        ok, fr = cap.read()
        if not ok:
            fr = np.zeros((h, w, 3), np.uint8)
        fr = cv2.resize(fr, (tw, th))
        cv2.putText(fr, "%.1fs" % t, (5, 18), cv2.FONT_HERSHEY_SIMPLEX, 0.5, (0, 230, 255), 1, cv2.LINE_AA)
        r, c = divmod(i, cols)
        grid[r * th:(r + 1) * th, c * tw:(c + 1) * tw] = fr
    cap.release()
    Image.fromarray(cv2.cvtColor(grid, cv2.COLOR_BGR2RGB)).save(os.path.join(base, out))
    print("SHEET", out, total, fps, w, h)
