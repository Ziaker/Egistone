"""Gera egistone_codigo.txt: todo o código do jogo num único arquivo de texto, com índice.

Uso (na raiz do projeto):  python tools/dump_code.py
Saída: egistone_codigo.txt (ignorado pelo git; gere de novo sempre que precisar de uma cópia atual).
"""

from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "egistone_codigo.txt"
EXTS = {".gd", ".gdshader", ".gdshaderinc", ".tscn", ".tres", ".godot", ".csv"}
DIRS = ["", "scripts", "prototypes", "locale"]  # "" = só os arquivos soltos na raiz
SKIP_PARTS = {".godot", ".git", "captures"}


def collect() -> list[Path]:
    files: list[Path] = []
    for d in DIRS:
        base = ROOT / d
        it = base.glob("*") if d == "" else base.rglob("*")
        for p in it:
            if p.is_file() and p.suffix in EXTS and not SKIP_PARTS & set(p.relative_to(ROOT).parts):
                files.append(p)
    return sorted(set(files), key=lambda p: p.relative_to(ROOT).as_posix())


def main() -> None:
    files = collect()
    texts = [(p.relative_to(ROOT).as_posix(), p.read_text(encoding="utf-8", errors="replace")) for p in files]
    total = sum(t.count("\n") + 1 for _, t in texts)
    out = [f"EGISTONE - CODIGO DO JOGO ({date.today().isoformat()})", f"Arquivos: {len(texts)}   Linhas: {total}", "", "INDICE"]
    out += [f"  {name:<52}{t.count(chr(10)) + 1:>6} linhas" for name, t in texts]
    for name, t in texts:
        out += ["", "=" * 100, f"ARQUIVO: {name}", "=" * 100, t.rstrip("\n")]
    OUT.write_text("\n".join(out) + "\n", encoding="utf-8")
    print(f"{OUT.name}: {len(texts)} arquivos, {total} linhas")


if __name__ == "__main__":
    main()
