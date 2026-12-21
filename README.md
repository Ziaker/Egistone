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

## Tests (headless)

```
Godot_v4.7.2-stable_win64.exe --headless --path . -s res://tests/test_meta.gd -- --fresh
```

Test list and conventions: [docs/decisions.md](docs/decisions.md) §5.

## Project layout

- `scripts/game_3d.gd` — the 3D run (board presentation, HUD B, waves, spells, results).
- `scripts/board.gd` + `scripts/stone_board.gd` — board rules (matches, gravity, swaps, negative blocks, spells).
- `scripts/data.gd` — static data (symbols, gods, spells, relics, wave curves).
- `scripts/menu.gd`, `scripts/main.gd`, `scripts/save.gd`, `scripts/settings.gd`, `scripts/achievements.gd` — shell, persistence, meta.
- `scripts/spells/`, `scripts/fx/`, `scripts/ui/` — spell controller, VFX and UI kits.
- `tests/` — headless tests (`test_*.gd`) and visual probes (`probe*.gd`).
- `docs/` — GDD, decisions, art/audio references and review pages (`docs/art-previews/`).
