import os
import re

base = r"C:\Users\zerke\OneDrive\Área de Trabalho\Z\Egistone\docs\art-previews\mummy-block-2026-12-16"
html = open(os.path.join(base, "index.html"), encoding="utf-8").read()
refs = set(re.findall(r'(?:src|href)="([^"]+)"', html))
missing = [r for r in sorted(refs) if not r.startswith("http") and not os.path.exists(os.path.join(base, r))]
print("REFS", len(refs), "MISSING", missing)
for n in (1, 2, 3):
    for f in (f"opt{n}_final.mp4", f"opt{n}_final_loop.mp4", f"opt{n}_process.mp4", f"contact_opt{n}.png",
              f"opt{n}_calm.png", f"opt{n}_warn.png", f"opt{n}_alert.png", f"option{n}.blend",
              f"option{n}_base.blend", f"audit_option{n}.json", f"ml_option{n}/summary.json",
              f"ml_option{n}/motion_lens_graphs.png", f"ml_option{n}/motion_lens_contact_sheet.png",
              f"ml_option{n}/motion_lens_report.html"):
        p = os.path.join(base, f)
        if not os.path.isfile(p) or os.path.getsize(p) == 0:
            print("PROBLEM", f)
print("CHECK_DONE")
