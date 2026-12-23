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

## Export

`export_presets.cfg` is versioned and never holds a password (Godot keeps those in `.godot/export_credentials.cfg`, ignored).
Presets: `Windows Desktop`, `Android` (arm64, portrait, `com.egistone.game`, unsigned) and `Web`.

```
Godot_v4.7.2-stable_win64.exe --headless --path . --export-release "Windows Desktop" build/windows/Egistone.exe
Godot_v4.7.2-stable_win64.exe --headless --path . --export-pack "Windows Desktop" build/egistone.pck
python tools/pack_report.py build/egistone.pck
```

- The pack only carries the game: `docs/`, `captures/` and `tools/` have a `.gdignore`; `tests/`, unused prototypes, `*.md` and
  sources are in the exclude filter of each preset. `tests/test_export_paths.gd` checks the presets and that every
  `res://` path written in a game script exists and stays in the pack.
- A file that the game reads with `FileAccess` (texts, JSON, font licences) must be in the `include_filter`.
- Command-line switches (`--fresh`, `--boss`, `--live`, ...) go through `scripts/util/cli.gd` and are off in an exported game.

## Import notes

- `docs/`, `captures/` and `tools/` have a `.gdignore`: Godot does not import their images, videos and `.blend` files (without
  Blender, the `.blend` files made a headless import stop before importing any texture).
- The `*.import` files of `assets/`, `prototypes/` and `locale/` are versioned: they hold settings a clean clone cannot guess
  (mipmaps, PCM interface sounds, and importer `keep` for `locale/strings.csv`, which the game reads at runtime).
- `egistone_codigo.txt` (all game code in one text file) is generated on demand: `python tools/dump_code.py`.

## Project layout

- `scripts/game_3d.gd` — the 3D run (board presentation, HUD B, waves, spells, results).
- `scripts/board.gd` + `scripts/stone_board.gd` — board rules (matches, gravity, swaps, negative blocks, spells).
- `scripts/data.gd` — static data (symbols, gods, spells, relics, wave curves).
- `scripts/menu.gd`, `scripts/main.gd`, `scripts/save.gd`, `scripts/settings.gd`, `scripts/achievements.gd` — shell, persistence, meta.
- `scripts/spells/`, `scripts/fx/`, `scripts/ui/` — spell controller, VFX and UI kits.
- `tests/` — headless tests (`test_*.gd`) and visual probes (`probe*.gd`).
- `docs/` — GDD, decisions, art/audio references and review pages (`docs/art-previews/`).
