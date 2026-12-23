"""What an exported pack carries: size per folder, the biggest files and whatever should not be there.

Usage:  python tools/pack_report.py build/egistone.pck [number of files to list]
"""

import struct
import sys
from collections import defaultdict
from pathlib import Path

INTRUDERS = ("docs/", "captures/", "tools/", "tests/", ".git", "prototypes/transicoes/", "prototypes/linha-tempo/")
INTRUDER_TYPES = (".md", ".py", ".blend", ".bat", ".sh")


def read_dir(path: Path) -> list[tuple[str, int]]:
    with open(path, "rb") as f:
        assert f.read(4) == b"GDPC", "not a Godot pack"
        version = struct.unpack("<4I", f.read(16))[0]
        _flags, _base = struct.unpack("<IQ", f.read(12))
        if version >= 3:
            f.seek(struct.unpack("<Q", f.read(8))[0])
        else:
            f.read(64)
        out = []
        for _ in range(struct.unpack("<I", f.read(4))[0]):
            n = struct.unpack("<I", f.read(4))[0]
            name = f.read(n).rstrip(b"\0").decode("utf-8").removeprefix("res://")
            _ofs, size = struct.unpack("<QQ", f.read(16))
            f.read(20)
            out.append((name, size))
        return out


def group(name: str) -> str:
    """Folder of the source file; converted files are grouped by type."""
    if name.startswith(".godot/imported/"):
        return "converted " + name.rsplit(".", 1)[-1]
    return "/".join(name.split("/")[:2]) if "/" in name else "(root)"


def main() -> int:
    path = Path(sys.argv[1])
    top = int(sys.argv[2]) if len(sys.argv) > 2 else 25
    files = read_dir(path)
    by = defaultdict(lambda: [0, 0])
    for n, s in files:
        by[group(n)][0] += s
        by[group(n)][1] += 1
    print(f"{path.name}: {path.stat().st_size / 1e6:.1f} MB, {len(files)} files\n")
    for g, (s, c) in sorted(by.items(), key=lambda x: -x[1][0]):
        print(f"{s / 1e6:8.2f} MB {c:5d}  {g}")
    print(f"\nThe {top} biggest files")
    for n, s in sorted(files, key=lambda x: -x[1])[:top]:
        print(f"{s / 1e6:8.2f} MB  {n}")
    bad = [n for n, _ in files if n.startswith(INTRUDERS) or n.endswith(INTRUDER_TYPES)]
    print(f"\nFiles that should not be there: {len(bad)}")
    for n in bad[:30]:
        print("   ", n)
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
