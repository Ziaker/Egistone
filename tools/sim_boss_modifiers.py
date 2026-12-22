"""Runs tests/sim_boss_modifiers.gd for many modifier sets in parallel and prints one table.

python tools/sim_boss_modifiers.py [runs] [seconds per move] [fight 0|1] [sets, e.g. "|1|5|1,9"] [points]
"""
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
import subprocess
import sys

REPO = Path(__file__).resolve().parents[1]
GODOT = REPO / "Godot_v4.7.2-stable_win64.exe"
RUNS = sys.argv[1] if len(sys.argv) > 1 else "16"
MOVE = sys.argv[2] if len(sys.argv) > 2 else "0.7"
FIGHT = sys.argv[3] if len(sys.argv) > 3 else "0"
TARGET = sys.argv[5] if len(sys.argv) > 5 else "0"
SETS = (sys.argv[4] if len(sys.argv) > 4 else "|1|2|4|5|6|8|9|10|11|12|13|14|15").split("|")


def run(mods: str) -> str:
    out = subprocess.run([str(GODOT), "--headless", "--path", str(REPO), "-s", "res://tests/sim_boss_modifiers.gd", "--", "--fresh",
                          "--runs", RUNS, "--move", MOVE, "--fight", FIGHT, "--target", TARGET, "--mods", mods or "-"],
                         capture_output=True, text=True, encoding="utf-8", errors="replace").stdout
    return "\n".join(line for line in out.splitlines() if line.startswith("mods")) or f"mods {mods}: sem resultado"


with ThreadPoolExecutor(8) as pool:
    for line in pool.map(run, SETS):
        print(line, flush=True)
