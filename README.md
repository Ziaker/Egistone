# Egistone — prototype

Tile-swapping puzzle with an Egyptian theme, made in Godot 4.7, for phones in portrait mode.

> **Overhaul in progress (2026-12-06):** see [docs/GDD.md](docs/GDD.md),
> [docs/settings-and-app-basics.md](docs/settings-and-app-basics.md) and
> [docs/art-references.md](docs/art-references.md). The project is moving to English as its source language;
> the game code below is still the prototype and will be rewritten in English during the overhaul.

## How to play
- Drag a tile sideways or up/down to swap it. Lines of 3 or more equal symbols clear.
- Tiles that fall and form a new trio make a **chain**. Clearing 4 or more at once makes a **combo**.
- Making a match by moving a tile opens a **sequence** window of 2 s (timeline under the god plaque): the next move
  that makes a match doubles the points (×2, ×4, ×8 …). A move without a match, or the 2 s running out, ends it.
- The stack rises nonstop. If it touches the top, you have 1.6 s to save yourself before losing.
- When a trio clears, the tiles above hang for 0.25 s before falling: enough time to slip another tile underneath
  and build chains on purpose.
- Reward relics create special tiles: sand (sticks until a neighboring match), gold (gives gold when cleared) and
  wildcard (becomes the symbol that completes the trio).
- Combos and chains freeze the stack for a few seconds (blue "STACK STOPPED" bar).
- Swiping up on one of the pillars raises the stack one row smoothly (+1 point). Tapping a symbol on the left
  pillar shows the matching ability.
- Matches charge the god's power; when the bar is full, tap it to use it.
- At chain 4+ (and on the 4th step of a sequence), together with the god's voice, the god crosses the top of the
  screen on a slanted paper band: the approved illustration, its disc / horns / ears breaking the top edge, name and
  title from the catalogue. No number, no input, gone on pause, cards and results (`scripts/fx/god_cutin.gd`;
  `-- --no-cutin` turns it off for comparison).
- Every 25–40 s one of the god's items falls from the sky: tap it before it reaches the stack. Each god has 3
  items that act on the board (see [docs/adjustments-v2.md](docs/adjustments-v2.md)).
- The phase goes up by score (500, then +50% per phase): the stack speeds up and you pick 1 of 3 relics on cards
  over the board, without a full-screen popup. You can reroll the options once for free and twice more via ads.
- Powers transform the tile itself, not an effect on top: Ra becomes flame, Isis a liquid drop and Anubis a shard.
- Spells that ask for a drawing (Divine Light: triangle; Light Burst: X) always cast, even when the drawing is
  wrong or incomplete. The drawing earns a grade from how closely it follows the stencil: NICE +100 (~25% correct),
  GOOD +500 (~50%), PERFECT +1000 (~100%). A drawing that ignores the stencil (< 25% correct) shows
  "better drawings, more points!" with its own failure sound and gives no points. Solar Slash (free drawing) and
  Sun Beam (swipe) are not graded.
- The II button pauses (the game also pauses by itself if the app loses focus).
- When you lose, you can continue once via an ad. The gold earned spins the Altar of Thoth in the menu to unlock relics.

## Run
Open the folder in Godot 4.7 and press F5, or run:

    godot --path .

## Tests
    godot --headless --path . -s res://tests/test_board.gd        # 105 logic tests (capture: 0 failures)
    godot --headless --path . -s res://tests/test_sequence.gd -- --fresh   # sequence mechanic (31 checks)
    godot --headless --path . -s res://tests/test_spells.gd -- --fresh     # spells + drawing grades (66 checks)
    godot --headless --path . -s res://tests/test_drawing.gd -- --fresh    # drawing grades in the 3D run (37 checks)
    godot --path . --resolution 540x960 -- --capture --fresh      # full flow + captures in captures/
    godot --path . --resolution 720x1280 -s res://tests/probe_god_cutin.gd -- --fresh --out DIR   # god cut-in (17 checks + frames)

## Tile effects rule
Effects are animations of the tile itself (it turns into flame, a drop, a shard, etc.), never drawings on top of
the tile. See [docs/tile-effects-rule.md](docs/tile-effects-rule.md).

## Still simulated
- Ads (`scripts/ads.gd`) are a 2 s screen. Swapping to AdMob/AppLovin waits for the Android export.
- The art is drawn in code (`scripts/ui.gd`, `scripts/art.gd`); the overhaul replaces it with baked,
  reference-based art (`tools/art/`).
