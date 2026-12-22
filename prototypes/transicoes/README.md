# Screen transitions and loading (prototypes, 2026-12-22)

Nothing here is loaded by the game. `.gdignore` keeps the folder out of the import and out of the exported game. Awaiting the
creator's choice (`docs/decisions.md` §22). Page: `docs/art-previews/transicoes-2026-12-22/index.html`.

| File | What it is |
|---|---|
| `fx_base.gd` | Contract: a transition is a pure function of two clocks, `ti` (the old panel comes apart) and `to` (the new one is built). Between them it waits for as long as the loading takes |
| `fx_grains.gd`, `fx_desert.gd`, `fx_marble.gd`, `fx_suns.gd` | The four transitions and their shaders |
| `fx_calm.gd` | "Reduzir movimento": the same photograph and words, fades only |
| `facts.gd`, `photos/` | Twelve curiosities (pt, en) with photo credit, source and links. `facts.json` is the same for the page |
| `director.gd` | Screen switcher on the real menu and the real run; asks the files of the run to the loader threads while the menu is open |
| `run_manifest.json` | The files of a run. Write it again with `lab/make_manifest.gd` when a run gets new assets |
| `staged_game.gd` | The run put together one piece per frame |
| `lab/` | Loading probe (`probe_flow.gd`), GPU bench, flash check, `slice_world.py` (cuts the long builders of `game_3d.gd`) |

Film a transition with real taps:

```
Godot --path . --write-movie out.avi --fixed-fps 60 -s res://prototypes/transicoes/film.gd -- --fresh --fx=desert --script=ra
```

`--fx=` grains, desert, marble or suns. `--script=` ra (opening, menu, run), anubis (run) or menu (panels only). `--lang=en`, `--calm`.

The staged run needs `game_3d.gd` cut by `lab/slice_world.py`. That file is not changed here: on the project as it is, the
director still works, but the world of the run is built in a single frame.

## What the chosen one still needs to enter the game

- `director.gd` only covers the paths of the films: opening, panels, new free run. The day's challenge, the Journey, a saved run, the
  boss, the way back to the menu and the live mode stay with `scripts/main.gd`, which has to call the transition.
- Saving, pause on lost focus and the Back button are off during the run (`probe_lock`), as in every probe.
- The photographs are read as plain PNG files, which only works in the editor. In the game they are imported textures.
- `run_manifest.json` has to be in the export filter.
