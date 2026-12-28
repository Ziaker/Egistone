"""Runner único de todas as suítes do Motion Lens: as de Python puro (arremesso, desenho do smear, leitura de vídeo e princípios) e as que precisam do Blender.

    python run_all.py            tudo
    python run_all.py throw cli  só as suítes que têm um desses trechos no nome
O Godot e o jogo saem de ML_GODOT e ML_JOGO ou, sem elas, de ml_maquina.json; sem os dois, a última linha diz o que foi pulado.
"""
from __future__ import annotations

import glob
import json
import os
import re
import subprocess
import sys
import time

_HERE = os.path.dirname(os.path.abspath(__file__))
_BLENDER_SUITES = [
    "run_tests.py", "test_cli_smoke.py", "test_throw_blender.py", "test_throw_recipe_blender.py",
    "test_texture_fx.py", "test_texture_fx_materials.py", "test_color_audit.py", "test_auditoria.py", "test_torn_smear.py", "test_torn_scene.py",
    "test_torn_world.py", "test_video_blender.py", "test_squash_blender.py", "test_principles_blender.py", "test_v2_blender.py",
]


def _pure_suites() -> list[str]:
    """As que rodam em Python com NumPy, sem abrir o Blender; a exceção é a que tem Blender no nome."""
    kinds = ("test_throw_*.py", "test_smear_*.py", "test_video*.py", "test_squash_*.py", "test_principles_*.py", "test_audit_*.py", "test_v2_*.py")
    found = (os.path.basename(path) for pattern in kinds for path in glob.glob(os.path.join(_HERE, pattern)))
    return sorted(name for name in found if name not in _BLENDER_SUITES and not name.endswith("_blender.py"))


def _blender_suites() -> list[str]:
    """As da lista, todas as `test_prop_*.py` e as `test_audit_*_blender.py`, que abrem o Blender."""
    found = (os.path.basename(path) for pattern in ("test_prop_*.py", "test_audit_*_blender.py") for path in glob.glob(os.path.join(_HERE, pattern)))
    return _BLENDER_SUITES + sorted(found)


def _blender_exe() -> str:
    try:
        import bpy
        return bpy.app.binary_path
    except ImportError:
        return r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe"


def _here() -> None:
    """O Godot e o jogo desta máquina, para os testes dos .gd também rodarem. O que já veio no ambiente manda mais."""
    path = os.path.join(os.path.dirname(_HERE), "ml_maquina.json")
    if not os.path.isfile(path):
        return
    with open(path, encoding="utf-8") as handle:
        known = json.load(handle)
    for name, key in (("ML_GODOT", "godot"), ("ML_JOGO", "game")):
        if not os.environ.get(name) and os.path.exists(known.get(key, "")):
            os.environ[name] = known[key]


def _run(command: list[str]) -> tuple[int, int]:
    """Roda mostrando o que sai; devolve o código e quantos testes a suíte pulou."""
    skipped = 0
    with subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, encoding="utf-8", errors="replace") as job:
        for line in job.stdout:
            print(line, end="", flush=True)
            found = re.search(r"skipped=(\d+)", line)
            skipped += int(found.group(1)) if found else 0
    return job.returncode, skipped


def main(wanted: list[str]) -> int:
    sys.stdout.reconfigure(encoding="utf-8", errors="replace")            # as suítes escrevem Δ e → num console que pode ser cp1252
    _here()
    # Dentro do Blender, sys.executable é o Python dele, que também traz o NumPy
    python = [sys.executable, "-X", "utf8"]
    blender = [_blender_exe(), "--background", "--factory-startup", "--python-exit-code", "1", "--python"]
    jobs = [(name, python) for name in _pure_suites()] + [(name, blender) for name in _blender_suites()]
    if wanted:
        jobs = [job for job in jobs if any(part in job[0] for part in wanted)]
    failed, skipped = [], 0
    for name, command in jobs:
        print(f"\n=== RUNNING {name} ===", flush=True)
        start = time.perf_counter()
        code, left = _run([*command, os.path.join(_HERE, name)])
        skipped += left
        print(f"=== {name}: {'OK' if code == 0 else f'FAILED ({code})'} in {time.perf_counter() - start:.1f} s ===", flush=True)
        if code != 0:
            failed.append((name, code))

    if failed or not jobs:
        print(f"\nRUN_ALL: FAILED {failed or 'nenhuma suite com esse nome'}")
        return 1
    missing = [name for name in ("ML_GODOT", "ML_JOGO") if not os.environ.get(name)]
    why = f", {skipped} testes pulados" + (f" (sem {' e '.join(missing)}: os .gd nao foram provados)" if missing else "") if skipped else ""
    print(f"\nRUN_ALL: ALL {len(jobs)} SUITES PASSED{why}")
    return 0


if __name__ == "__main__":
    sys.exit(main([] if "--python" in sys.argv else sys.argv[1:]))
