import os
from PIL import Image, ImageDraw, ImageFont

base = r"C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone\docs\art-previews\mummy-block-2026-12-16"
font = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 20)
for n in (1, 2, 3):
    frames = [1, 16, 31, 46, 61, 71, 81, 91, 101, 111, 120]
    cell = 300
    cols = 4
    rows = (len(frames) + cols - 1) // cols
    sheet = Image.new("RGB", (cols * cell, rows * cell), (18, 20, 26))
    d = ImageDraw.Draw(sheet)
    for i, f in enumerate(frames):
        p = os.path.join(base, "frames_final_opt%d" % n, "f_%04d.png" % f)
        if not os.path.isfile(p):
            continue
        im = Image.open(p).convert("RGB").resize((cell, cell), Image.LANCZOS)
        x, y = (i % cols) * cell, (i // cols) * cell
        sheet.paste(im, (x, y))
        label = "f%03d  %s" % (f, "calmo" if f < 61 else ("alerta" if f < 108 else "recolhe"))
        d.rectangle([x + 6, y + 6, x + 150, y + 34], fill=(12, 12, 16))
        d.text((x + 12, y + 9), label, font=font, fill=(243, 234, 214))
    outp = os.path.join(base, "contact_opt%d.png" % n)
    sheet.save(outp)
    print("SHEET", outp, sheet.size)
