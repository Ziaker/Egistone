# Egistone

> **Rule (creator, 2026-12-20): every ambiguity is a question — ask the creator, one question per decision; never assume.**

Tile-swapping puzzle with an Egyptian theme, made in Godot 4.7, for phones in portrait mode.

- **Game Design Document:** [docs/GDD.md](docs/GDD.md) — the single source of truth for the game as it is today.
- **Block creation decisions and checklist:** [docs/decisions.md](docs/decisions.md) (Portuguese).
- **Art references:** [docs/art-references.md](docs/art-references.md) · **Audio credits:** [docs/audio-credits.md](docs/audio-credits.md).
- **Settings and app basics spec:** [docs/settings-and-app-basics.md](docs/settings-and-app-basics.md).

## Run

```
Godot_v4.7.2-stable_win64.exe --path .
```

Godot 4.7.2: <https://github.com/godotengine/godot/releases/tag/4.7.2-stable> (put the `.exe` next to `JOGAR.bat`; it is not versioned).

## Tests (headless)

All tests at once:

- Windows: `TESTAR.bat` (or `TESTAR.bat mummy` for only the tests whose name contains "mummy").
- Linux/macOS/CI: `GODOT=/path/to/godot tests/run_tests.sh [filter]`.

Each run prints `ok` / `FALHA` per test and keeps the logs in `captures/test_logs/`. GitHub Actions
(`.github/workflows/testes.yml`) imports the project and runs the whole suite on every push and pull request.

One test:

```
Godot_v4.7.2-stable_win64.exe --headless --path . -s res://tests/test_meta.gd -- --fresh
```

Test list and conventions: [docs/decisions.md](docs/decisions.md) §5.

## Import notes

- `tools/` has a `.gdignore`: its `.blend`/`.glb` sources and Python scripts are not imported by Godot (the `.blend`
  files made a headless import without Blender stop before importing any texture).
- `locale/strings.csv.import` is versioned on purpose (importer `keep`): `scripts/locale.gd` reads the CSV at
  runtime, so it must be exported as a plain file. Every other `*.import` stays ignored.
- `egistone_codigo.txt` (all game code in one text file) is generated on demand: `python tools/dump_code.py`.

## Project layout

- `scripts/game_3d.gd` — the 3D run (board presentation, HUD B, waves, spells, results).
- `scripts/board.gd` + `scripts/stone_board.gd` — board rules (matches, gravity, swaps, negative blocks, spells).
- `scripts/data.gd` — static data (symbols, gods, spells, relics, wave curves).
- `scripts/menu.gd`, `scripts/main.gd`, `scripts/save.gd`, `scripts/settings.gd`, `scripts/achievements.gd` — shell, persistence, meta.
- `scripts/spells/`, `scripts/fx/`, `scripts/ui/` — spell controller, VFX and UI kits.
- `tests/` — headless tests (`test_*.gd`) and visual probes (`probe*.gd`).
- `docs/` — GDD, decisions, art/audio references and review pages (`docs/art-previews/`).
