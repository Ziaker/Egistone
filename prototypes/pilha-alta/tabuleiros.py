"""Boards for the films: checks that nothing matches by itself and that no stone floats. python tabuleiros.py ROWS/..."""
import sys


def problems(b):
    g = b.split("/")
    out = [] if len(g) == 12 and all(len(r) == 6 for r in g) else ["size %d %s" % (len(g), [len(r) for r in g])]
    for r in range(len(g)):
        for c in range(6):
            x = g[r][c]
            if x == ".":
                continue
            if r + 1 < len(g) and g[r + 1][c] == ".":
                out.append(f"floats c{c} r{r}")
            if c < 4 and g[r][c + 1] == x == g[r][c + 2]:
                out.append(f"line r{r} c{c}")
            if r + 2 < len(g) and g[r + 1][c] == x == g[r + 2][c]:
                out.append(f"column c{c} r{r}")
    return out


if __name__ == "__main__":
    for b in sys.argv[1:]:
        print(b, problems(b) or "ok")
