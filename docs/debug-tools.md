# Debug tools

Everything lives in `tools/debug/` and is never exported. No game script knows about it. Each game started by these tools has its own user
folder under `captures/debug/`, so the player's save is never written.

## For playing: `DEBUG.bat`

Opens the game with a panel beside it. The tabs are buttons for the common commands; the line below them takes any command.
`DEBUG.bat --mine` starts with a copy of the player's own profile.

| Key | Does |
|---|---|
| F1 | shows or hides the panel |
| F2 / F3 | numbers of the run / cells of the board with the state of each piece |
| F5 / F9 | keeps the run / goes back to it |
| F6 / F8 | one frame / freeze |
| F7 | back 5 s in the run |
| F10 | x1 / x4 |
| F12 | picture (`captures/debug/play/`) |

## For checking: `python tools/debug/dbg.py ...`

| Command | Use |
|---|---|
| `test` | only the tests whose files changed since they last passed. `test all`, `test mummy`, `test failed`, `test list`, `--watch`, `--repeat 5`. `test accept` marks the failures of now as known |
| `check [word]` | the scenes of `tools/debug/checks/`: boards, waves, spells, choices, pause, save, Journey, bosses, event, texts, loading, memory |
| `run "cmds"` | opens, runs, closes; the exit code says if anything failed. `--show` for pictures, `--real` for `perf` |
| `start` / `send "cmds"` / `stop` | a game that stays open: the next question does not pay for the start again |
| `matrix "cmds"` | one screen in every language, text size and screen, in one picture (`--lang --text --screen`) |
| `golden save` / `golden check` | pictures of the screens in `tools/debug/golden.txt` before and after a change |
| `diff A.png B.png` | where two pictures differ |
| `fuzz 60 --games 3` | random runs played by a bot; `--monkey` = random taps on every screen |
| `help` | every command of the console |

`TESTAR.bat` runs the same suite (all of it, or the names given).

## Commands of the console

Separated by `;`. `help` lists them all. The ones used most:

```
run anubis 8                       a run in phase 8, already on the board
board chain3; swap 2 11            a ready board and its move
board 0 1 s2 . 3 4/1 2 0 4 3 1     a board drawn by hand (top to bottom)
wave ink 2                         a wave now
cast 3                             charge and cast the third spell
trace 3 0.5 lift                   draw half of spell 3's guide and lift the finger
until board.chain>=3 5             waits for it, at most 5 s
expect game.score > 19000          fails the run when false
ff 20                              20 s of the run at once
snap a / load a / rewind 5         states
strip name 8 0.1                   8 pictures, 0.1 s apart, in one
stops off                          no choice opens by itself in the middle of a check
cost 3                             what each script spends per frame
perf 5                             frame times, draw calls, triangles (needs --show --real)
hot on                             a shader or strings.csv saved on disk changes in the open game
```

A board cell is `.`, a symbol `0`-`5`, or a letter and the symbol under it: `r` rock, `m` mummy, `b` blue mummy, `s` sand, `l` seal, `i` ink,
`t` metal, `c` chameleon, `$` coin, `*` radiant, `g` gold, `e` eclipse, `v` vessel, `k` living ink, `w` wild.

## Watchers

Always on in every tool: script errors, the same piece in two cells, a piece standing in the air, a ready match that does not burst, a board
stopped for no reason, a choice without its screen, slow motion that does not end, points that fall. Each problem keeps the run as it was:
`load <file>` opens it again.

## Limits

- `--headless` runs (the default of `run`, `check`, `fuzz`) prove rules, not looks. Pictures need `--show`.
- `speed`, `freeze` and `ff` move scripts and tweens. Particles and engine animations keep the real clock.
- The tools wait for free memory before opening a game, and open at most 3 windows at once.
- The suite steps the clock (`--fixed-fps 60`). A new failure is run again on the real clock before it is called one; tests that need the real
  clock are remembered in `captures/debug/tests/book.json`.
- `test_modifiers` runs in 4 pieces. Godot itself sometimes crashes while closing after it, with every check already answered: shown in the
  line of the test, not counted as a failure.
- `audit N` accepts N boxes of text that touch without colliding on screen. The scenes `telas_pt` and `telas_en` carry those numbers.
- The kept pictures of `golden` stay on this computer.
