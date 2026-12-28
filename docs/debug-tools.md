# Debug tools

Everything lives in `tools/debug/` and is never exported. No game script knows about it. Each game started by these tools has its own user
folder under `captures/debug/`, so the player's save is never written.

## Na nuvem (Linux)

On a cloud machine (Ubuntu, no screen) clone the repository and run `bash tools/cloud/setup.sh` once. It installs what apt is missing, puts
Godot 4.7.2 in `~/godot` and imports the project. After that the same commands work with `python3`:

```
python3 tools/debug/dbg.py check
python3 tools/debug/dbg.py run "board chain3; swap 2 11"
```

What does not exist there: `JOGAR.bat`, `DEBUG.bat` (and its panel), sound, and real performance numbers — `perf` measures a software
renderer and says nothing about the game.

### Blender, Blender MCP and Motion Lens

`bash tools/cloud/setup_blender.sh` installs Blender 5.2.2, the add-on of the Blender MCP, Motion Lens and its skill. In a Claude Code cloud
environment:

1. Network access: **Limited**, keep **Allow package managers** on, and put in **Allowed domains**, one per line: `download.blender.org`,
   `mirror.clarkson.edu`, `ftp.nluug.nl` (official mirrors, for when the first refuses the machine) and `api.commandcode.ai` (DeepSeek).
2. Setup script (it brings its own copy of the repository, so it does not matter whether the session's one is there yet; about 3 minutes). A part
   that fails does not stop the others nor the session:

```
git clone --depth 1 https://github.com/Ziaker/Egistone.git /opt/egistone
for s in setup setup_blender setup_deepseek; do bash /opt/egistone/tools/cloud/$s.sh || echo "FALHOU: $s"; done
```

   In each new session run `bash tools/cloud/setup.sh` once, to import the project in the folder of the session. If something is missing, run the
   script of that part again.
3. `.mcp.json` starts the server `blender-nuvem` (`tools/cloud/blender/mcp.sh`), which opens Blender on a virtual screen by itself.

`python3 tools/cloud/blender/check.py --out photo.png` checks the whole chain. There is no video card: use small previews, renders are slow.

### DeepSeek

`tools/cloud/setup_deepseek.sh` installs Command Code and puts `ds-watch.mjs` in `~/.claude/tools/`. The key is only in the **Environment
variables** of the cloud environment, as `COMMAND_CODE_API_KEY=...` (made at commandcode.ai/studio). It never goes to a file, a commit or a message.

- Delegate from the root of the repository: `PATH="$HOME/.local/bin:$PATH" DS_NO_POPUP=1 node ~/.claude/tools/ds-watch.mjs brief.md out-base`. The answer is applied to the files;
  `out-base.txt` keeps the text. Keep the brief and `out-base` outside the repository.
- `bash tools/cloud/check_deepseek.sh` checks the installation and makes one tiny real call.

### On the creator's computer

`blender-nuvem` stays off (`.claude/settings.local.json`); the server there is `blender`.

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
| `pillars [scene] [pillar]` | every pillar in every scene of `tools/debug/pillars.txt`, about a minute and a half, one game. See "Pillars" below |
| `diff A.png B.png` | where two pictures differ |
| `script res://tests/probe_x.gd [--show] [--godot "ARGS"] [-- ARGS]` | any other script, in the queue. Never call the Godot executable directly |
| `import` | imports new or changed art, sounds and shaders. Run it after adding a file: until then, a script that preloads it does not compile |
| `fuzz 60 --games 3` | random runs played by a bot; `--monkey` = random taps on every screen |
| `help` | every command of the console |

`TESTAR.bat` runs the same suite (all of it, or the names given).

## Commands of the console

Separated by `;`. `help` lists them all. The ones used most:

```
run anubis 8                       a run in phase 8, already on the board
bossnotice anubis                  o aviso de 5 s antes da luta, no Infinito
board chain3; swap 2 11            a ready board and its move
board 0 1 s2 . 3 4/1 2 0 4 3 1     a board drawn by hand (top to bottom)
wave ink 2                         a wave now
cast 3                             charge and cast the third spell
trace 3 0.5 lift                   draw half of spell 3's guide and lift the finger
open settings                      Settings inside the pause (also: pause, powers, upgrade, relic, fair, over, won, lost)
equip marble; open pause           the pause that comes with a loading: marble has the one of ink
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

## Pillars

`python tools/debug/dbg.py pillars` finds what is wrong with a pillar, or with an effect near the pillars, without anyone going through all of them.

- **New pillar:** nothing to write. It is checked as soon as it is in `PILLAR_STYLES`. While it is being made: `pillars NAME`.
- **New effect near the pillars:** one line in `tools/debug/pillars.txt` (scene, setup, the nodes of the effect). While it is being made: `pillars SCENE`. An effect on the real clock
  (the achievement plate) needs `freeze off; wait S; freeze on` before its picture.
- **What it checks:** triangles (10,000); shop, achievement plate and translated name; the pillar over the stones or into the well; pillar missing behind the
  cards, the rail or `SUBIR`; drawing missing (a texture that did not load); HUD that fades into the pillar or the effect; an effect that disappears on
  one pillar or covers the stones.
- **What it does not judge:** beauty. It leaves one sheet per scene, with every pillar side by side, in `captures/debug/pillars`.
- `--numbers` shows the measures; `--with "COMMANDS"` breaks the pillar on purpose, to see that the checker notices. The limits are at the top of
  `tools/debug/pillars.py`, set with the nine pillars of 2026-12-24.

## Watchers

Always on in every tool: script errors, the same piece in two cells, a piece standing in the air, a ready match that does not burst, a board
stopped for no reason, a choice without its screen, slow motion that does not end, points that fall. Each problem keeps the run as it was:
`load <file>` opens it again.

## Limits

- `--headless` runs (the default of `run`, `check`, `fuzz`) prove rules, not looks. Pictures need `--show`.
- `speed`, `freeze` and `ff` move scripts and tweens. Particles and engine animations keep the real clock.
- One game at a time on the whole computer, whichever tool, agent or copy of the project asks (`tools/debug/turn.py`). The others say they are
  in the queue and wait. Only the creator's own game (`DEBUG.bat`, `JOGAR.bat`) stays out of it. The next game also waits for free memory.
- A game left open by `start` gives its place away after 2 minutes without a `send`.
- The suite steps the clock (`--fixed-fps 60`). A new failure is run again on the real clock before it is called one; tests that need the real
  clock are remembered in `captures/debug/tests/book.json`.
- `test_modifiers` runs in 4 pieces. Godot itself sometimes crashes while closing after it, with every check already answered: shown in the
  line of the test, not counted as a failure.
- `audit N` accepts N boxes of text that touch without colliding on screen. The scenes `telas_pt` and `telas_en` carry those numbers.
- The kept pictures of `golden` stay on this computer.
