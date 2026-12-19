"""Adds or updates rows of locale/strings.csv (keys,en,pt_BR) keeping CSV quoting valid.

Usage from Python: add({"KEY": ("English", "Português")}). The CSV stays the single source of truth;
this helper only exists so long texts with commas and quotes are written correctly.
"""
import csv, io, os
PATH = os.path.join(os.path.dirname(__file__), "..", "..", "locale", "strings.csv")


def load():
    rows = {}
    order = []
    if os.path.exists(PATH):
        with open(PATH, encoding="utf-8", newline="") as f:
            r = csv.reader(f)
            head = next(r, None)
            for row in r:
                if not row:
                    continue
                rows[row[0]] = (row[1], row[2] if len(row) > 2 else "")
                order.append(row[0])
    return rows, order


def add(entries):
    rows, order = load()
    for k, v in entries.items():
        if k not in rows:
            order.append(k)
        rows[k] = v
    buf = io.StringIO()
    w = csv.writer(buf, lineterminator="\n")
    w.writerow(["keys", "en", "pt_BR"])
    for k in order:
        w.writerow([k, rows[k][0], rows[k][1]])
    with open(PATH, "w", encoding="utf-8", newline="") as f:
        f.write(buf.getvalue())
