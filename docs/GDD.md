# EGISTONE — Game Design Document (v3, 2026-12-20)

> This is the single source of truth for the game as it is today. It was rewritten from scratch on
> 2026-12-20 after the creator ordered the complete removal of the old 2D version ("oblitera literalmente
> TUDO relacionado a versão antiga 2D do jogo") and answered every open design question. Block-creation rules
> and the delivery checklist live in [decisions.md](decisions.md) (Portuguese); settings details in
> [settings-and-app-basics.md](settings-and-app-basics.md); art sources in [art-references.md](art-references.md);
> audio credits in [audio-credits.md](audio-credits.md); the tile-effect rule in
> [tile-effects-rule.md](tile-effects-rule.md).
>
> **English is the source language.** All UI strings, data, code comments and docs are written in English;
> Portuguese (pt_BR) is a translation in `locale/strings.csv`. The creator validates every visual and every
> sound.

> **Rule (creator, 2026-12-20): every ambiguity is a question.** When anything is unclear or has more than
> one possible reading — value, name, colour, shape, motion, scope, target, cost, default, "recommendation" —
> **ask the creator before deciding or implementing**, one question per decision; never assume.

> **Rule for every agent (creator, 2026-12-24): one game at a time.** This computer has 8 GB of memory, and agents opening many copies of
> Godot fill it. It is fine for the work to take longer.
> - **Never call the Godot executable directly**, and never write a script that does. Every game goes through
>   `python tools/debug/dbg.py`, which keeps one queue for the whole computer and opens the next game only when the last one has closed.
> - Tests: `dbg.py test NAME`. Scenes: `dbg.py check NAME`. Commands: `dbg.py run "..."`. Any other script, probe or prototype:
>   `dbg.py script res://PATH.gd [--show] [--godot "ARGS"] [-- ARGS]`.
> - Run only what the change can reach (`dbg.py test` alone already picks those). The whole suite is for a delivery, not for each edit.
> - Ask many things of one open game (several commands in one `run`) before opening another. Close with `dbg.py stop` what `dbg.py start`
>   opened: after 2 minutes unused it is closed for whoever waits.
> - A message saying the command is in the queue is not a failure: wait. Do not start a second copy.
> - A copy of the project made before this rule has the old tools: bring `tools/debug/` up to date before running anything in it.

> **Rule for every agent (creator, 2026-12-24): this document follows the game.** When something it calls pending, planned or not implemented is done,
> the GDD is updated in the same delivery: the section of the feature and §13. Whoever finds an outdated line checks the code and corrects it right then.

## 1. Premise

On a nameless desert planet, the gods of Egypt sleep inside colossal stone heads half buried in the dunes.
Beneath the sand swims **Apep**, the Serpent of Chaos, who pushes the **living stones** — the *egistones* —
upward, trying to swallow the temples. The player is **the Scribe**, a lone rider on a long-winged bird who
crosses the desert and wakes each god by ordering the stones: every aligned trio gives a little light back to
the temple.

The rising stack **is** the sand advancing over the temple. Losing means the temple is swallowed.

## 2. Design pillars

1. **Read, plan, chain.** The pleasure comes from the chain the player built. Nothing hides information.
2. **One clear peak.** Rising tension, an explosion, a breath.
3. **The stone tells everything.** Feedback happens in the world (stone, sun, sand), never in stickers.
4. **Depth before quantity.** Few modes, well made.
5. **No trap.** Luck only with in-game currency, odds in plain sight, no pressure timers. (The daily challenge of §8.2
   has a closing time and a limit of attempts by the creator's decision of 2026-12-21.)

## 3. Art direction and presentation

| Source | What we take |
|---|---|
| **Arzach / Moebius** | fine ink line, stippling and short marks for texture, form-following hatching, one dominant saturated hue per scene with a warm × cool complement, wet-in-wet skies, big empty fields. |
| **Tartakovsky** (Primal, Samurai Jack) | strong silhouettes, value layers (dark foreground, hazy middle, glowing background), limited palette with one accent, cinematic negative space. |
| **Dune** | monumental scale, endless dunes, solid black masses for drama. |
| **Egypt** | silhouettes taken from real museum pieces (CC0/public domain), canonical profiles, flat-color painting with black contour and patterns for tiles and icons. |

- **Rule (creator, 2026-12-06):** every shape, palette and texture starts from a real reference listed in
  [art-references.md](art-references.md). Nothing invented, nothing that looks AI-made.
- **Production:** art is baked offline by `tools/art/` (Python + NumPy + OpenCV / Blender): ink-and-watercolor
  renderer, carved stones, well, pillars, maps, relics, UI textures. Runtime uses the baked assets.
- **The 3D well:** the run is presented as a 3D stone well (`scripts/game_3d.gd` + `prototypes/egistone/*.gdshader*`):
  3D carved stones (`assets/art/stones/stone_*.obj` + albedo/normal/fx textures; `seal.glb`; mummy cut, coin),
  a rock/sand well, pillars, sky/desert maps (`assets/art/maps`, `assets/art/pillars`), ink-outline and
  paper-grain filters, day/night sky moved by the music (§11).
- **Ink & Papyrus filter:** reaching a chain of x15 in a run unlocks the "Ink & Papyrus" visual filter
  (`Save.INK_FILTER_CHAIN_REQ = 15`); it can be switched on/off in Settings > Gameplay & accessibility (Visual
  Filter: Standard / Ink & Papyrus).
- **Tiles are living objects:** every effect is a transformation of the tile itself, never an overlay drawn on
  top ([tile-effects-rule.md](tile-effects-rule.md)).
- **Nilo UI kit (2026-12-18):** the menus use paper, painted full-figure god art (`assets/ui/nilo/full_*.webp`,
  `head_*.webp` for Ra, Anubis, Set, Isis, Sobek, Horus), a single accent per screen, Cormorant Garamond (titles),
  Barlow Condensed (numbers/labels) and Lato (body). Screens: title, gods, journey, achievements, altar,
  settings, advanced sound, credits, quit confirmation.
- **Title screen art per character — MANDATORY (creator, 2026-12-25):** every new or playable god must ship with
  its own title screen painting (`bg_title_<god>` registered in `Nilo.TITLE_BG`), alive animation layers
  (`scripts/ui/title_alive.gd`), ambience audio (`scripts/ui/title_ambience.gd`), and ribbon layout/choreography
  (`scripts/ui/title_ribbons.gd`). **Ra** (`bg_title.webp`), **Anubis** (`bg_title_anubis.jpg`) and **Set**
  (`bg_title_set.webp`, drum beat from kit B, desert howl ambience, look approved 2026-12-29) have one today; **Horus**, **Sobek**, and **Isis** still lack theirs. Full per-character checklist: §6.3.
- **HUD B (Nilo) in the run:** painted top cards (god portrait + phase bar, score, gold/coins, pause), the four
  spell cards on the left pillar (symbol, charge, level, seal overlay when sealed; on the white of the Lotus the emblem is blue, `decisions.md` §61), the raise pillar on the
  right, callouts, threat announcement cards, banner, toasts and results panels.
  The portrait hangs 30 px lower than in the first study (creator, 2026-12-22). In a boss fight the portraits have their own place (§8.4).
- **Board on the screen:** on 16:9 the board, the side walls, the spell cards and the banners sit 60 px lower than in the
  first study and the sand at the foot is that much shorter (creator, 2026-12-22), so the portraits never cover the first
  row. On 20:9 the board stays in the middle.
- **Pause (creator, 2026-12-24):** the stopped game becomes the screen. **Gravura** is the pause of the game: a plate of the *Description de l'Égypte*,
  ruled line by line, where the river waves and ibises cross the sky (`scripts/ui/pause_plate.gd`). With the loading **Pente de tinta** equipped it is
  **Tinta**: a drop of ink and a comb turn the board into marbled paper (`scripts/ui/pause_ink.gd`). Both say the goal with its stars, the attempts and
  the rules of the day, and open Powers and Settings inside themselves (`scripts/ui/pause_pages.gd`). The run goes on when the way back ends: 0.74 s,
  0.98 s, or 0.16 s with reduced motion. The idea **Cheia** is kept for a future use in `prototypes/cheia/`.
- **Foreground below the pillars (creator, 2026-12-22) — six surfaces, all in the game.**
  The first four approved [Blender prototypes](art-previews/base-pilares-3d-2026-12-22/index.html) are exported as lightweight GLBs
  (`assets/art/well/bases/{nilo,lotus,basalto,cais}.glb`) with procedural periodic 4.0 s `ShaderMaterial`s
  (`scripts/fx/base_surface_loader.gd`, `base_*.gdshader*`) and isolated secondary dynamic FX GLBs
  (`{nilo,lotus,basalto,cais}_fx.glb` via `base_fx_soft.gdshader`, authored in Blender MCP + checked by Motion Lens):
  **01 Nilo espelhado** (928 verts, 1,742 tris + 68 FX tris = 1,810), **02 Lótus e juncos** (1,240 verts, 1,994 tris + 112 FX tris = 2,106),
  **03 Areia basáltica** (928 verts, 1,742 tris + 56 FX tris = 1,798) and **05 Cais de pedra** (999 verts, 1,714 tris + 120 FX tris = 1,834).
  The creator also approved the [revised Blender scenes](art-previews/base-pilares-3d-2026-12-22/revisao-04-06/index.html)
  for **04 Terra Vermelha** (1,284 verts, 1,916 tris, two antlion pits with staggered throws) and **06 Obsidiana do Duat**
  (1,027 verts, 1,930 tris, six out-of-phase folds with branching veins). Both are in the game, with their own shaders and particles.
  The default game surface (`sand_front.glb`, `"desert"`) is the free original base. In the **Altar**, players unlock each
  base (**01 to 06**) for **`5,000` `Save.coins`** and choose among three modes: **always active**
  (`fixed`), **random among enabled unlocked bases** (`enabled_random`), or **random among all** including locked ones
  (`all_random`, initial default). Applies to **every run, including daily/modifier events (§8.2)**. Each base also drives
  tailored atmospheric particles (mist/spray, golden pollen, silver dust/mica). Side greenery and quay slabs stay rigid
  on tall screens (`720×1600`), the opaque seam stays in front of the Duat Flames (`z_g = 0.70`), and
  motion freezes on pause or with ambient motion off. Tested by `tests/test_base_surfaces.gd` and compared in
  [base-pilares-jogo-2026-12-22](art-previews/base-pilares-jogo-2026-12-22/index.html). See
  [decisions.md §26](decisions.md#26-bases-3d-abaixo-dos-pilares-criador-2026-12-22) for details.
  **Lower seam (creator, 2026-12-28, option B):** the seam (art Z = −11.50, the middle of the lowest playable row) now lies at world
  y = −11.89, so the whole active row shows, and the ground is squeezed towards it (0.65 high, 0.54 deep):
  `BaseSurfaceLoader.placement()`. Guarded by `test_base_surfaces` and the scene `bases_costura`. Captures:
  [bases-costura-baixa-2026-12-28](art-previews/bases-costura-baixa-2026-12-28/index.html).
- **Pillars built around the HUD (creator, 2026-12-23) — three pairs, implemented in production:**
  **01 Nilômetro** (with hand-sculpted Heqet frog, 9,894 tris/pillar), **02 Naos** (with Anubis jackal, ≤ 9,900 tris/pillar)
  and **03 Canopos** (with hand-sculpted recumbent lion, 9,894 tris/pillar). Each pair was modeled around the four spell
  cards/level dots on the left, and the achievement plaque, raise slider, handle and `SUBIR` label on the right.
  References: [pilares-hud-2026-12-22](art-previews/pilares-hud-2026-12-22/index.html) and
  [sculptures before/after](art-previews/pilares-hud-2026-12-22/esculturas/index.html). Implemented in production (`assets/art/pillars/{nilometro,naos,canopos}*`, `scripts/fx/pillar_hud.gdshader`, `scripts/ui/wall_carving.gd` `LOOKS`, Settings `SET_PILLAR_STYLE`, `locale/strings.csv`); `rock` remains the free classic base, while `papiro`, `pilone`, `djed`, `nilometro`, `naos` and `canopos` unlock in the **Altar** for **2,000 gold** (`Save.PILLAR_UNLOCK_COST`); Settings lists only owned pillars. Verified by `test_wall_carving.gd`, `test_tall_screen.gd` and real screenshots in [pilares-hud-jogo-2026-12-23](art-previews/pilares-hud-jogo-2026-12-23/) (see [decisions.md §27](decisions.md#27-pilares-novos-precisam-nascer-em-volta-do-hud-criador-2026-12-22)).
- **Every pillar is checked by itself (creator, 2026-12-24):** `python tools/debug/dbg.py pillars` shows each pillar in every scene that touches them
  (rest, night, tall screen, spells, achievement plate, Apep) and points out visual errors. Run it for every new pillar and every new effect near
  them; a new effect adds its scene to `tools/debug/pillars.txt` ([debug tools](debug-tools.md)).
- **God pillar pairs (creator, 2026-12-23) — implemented in production:** **Anubis** (`anubis`: obsidian, linen and Duat blue
  fire; lantern, linen rolls and Ankh seal at the foot) and **Ra** (`ra`: sandstone, feathers and red sun; solar brazier, feather
  fan and collar at the foot), with iconic objects and no 3D busts. Each has its own pillar shader
  (`scripts/fx/pillar_{anubis,ra}.gdshader`) that answers spell charge, the raise handle and day/night, and its own achievement
  plate (`wall_duat` / `wall_sunrise`). Both cost **2,000 gold** in the Altar and appear in Settings once owned. Verified by
  `test_wall_carving.gd`, `test_tall_screen.gd` and real screenshots in
  [pilares-deuses-jogo-2026-12-23](art-previews/pilares-deuses-jogo-2026-12-23/).
- **Block colour identity:** every negative block has its own colour, HUD glyph, banner text and banner art
  (table in §4.3 and in [decisions.md](decisions.md) §2).

### Loading screens: each god's own palette (creator, 2026-12-23)

- **Rule:** every character has their own loading palette and colours. A new playable god ships with one.
- **Today** (`scripts/transitions/inks.gd`): Ra = sun palette (the default of the shaders); Anubis = night and moonlight
  (blues, lilacs, purples), with extra colours of its own in Travessia and Canto da areia; Horus = sampled from `portrait_horus.png` and
  `full_horus.webp` (all 4 loadings, 2026-12-25, awaiting the creator's visual judgment). A god without a palette falls back to Ra's.
- **Sampled palettes (read from each god's art; Set, Isis and Sobek are not in `inks.gd` yet — which colour goes to sky, sand, line or star is the creator's call; Horus is in `inks.gd`):**

  | God | Colours in the art |
  |---|---|
  | **Set** | skin `#f1946b`, shorts `#6f6795`, sash `#6fa698`, drum zigzag `#d35b3b`, belt `#c8795a`, drum skin `#fadab0`, mallet `#fde3be`, drum side `#723d33`, sandal `#845551`, ear tip `#593d37` |
  | **Isis** | sun disc `#f35330`, sash `#ed7459`, tunic `#84728c`, robe `#fdecd6`, wing `#fae9d3`, horns `#ffd392`, bracelet `#fad8a2`, skin `#ac5c37`, hair `#775557` |
  | **Sobek** | cloak `#956a64`, scales `#8b8880`, snout `#86877e`, belly `#c6b593`, robe `#cabf9f`, robe hem `#b9925c`, brooch `#c4a66f`, headband `#bf886d`, jug `#b78b69`, jug band `#9caa95`, shoe `#8e7460` (creator, 2026-12-23, strength approved: a green filter over all of them, 35 % of `#6c9379`, the green behind him in `head_sobek.webp`, which is itself in the palette) |
  | **Horus** *(in `inks.gd`, 2026-12-25)* | portrait backdrop `#fe684c`, crown `#f74b2b` / `#a22a1d` / `#fee8cc` / `#feead0`, ivory feather `#fee7c9` / `#f0ad88`, beak `#855464`, eye mark `#3c2725`, cloak `#744482` / `#5c3763` / `#4a274f` / `#482549` / `#411e38` / `#3f1d44`, gold trim `#fda842`, lining `#eb5d43` / `#c84b38`, star `#feeaca`, hem `#fde9c8`, tassel `#fcc26e`, legs `#ffce81`, stool `#d58758`, crossbar `#e6ac71`, puppet `#f95630` / `#f5502c` / `#e86348` / `#fd9b41`, claw `#6a404b` |

- **Way into the board** (`scripts/transitions/transition_host.gd`, approved by the creator 2026-12-23): each loading builds the board out
  of its own drawing and colours. Travessia digs it out of the hatched dunes, Pente de tinta combs it out of the inks, Mil sóis opens the
  sun on it like a window, and in Canto da areia the grains settle into it. Reduced motion: a fade.
- **Foot of the loading** (`scripts/transitions/loading_controls.gd`, creator, 2026-12-24): three controls on a strip of full ink, in one hand-drawn
  line. The hourglass keeps the loading open for reading, the two sheets bring another curiosity, and the board with the next stone falling
  is "Skip", which appears once the loading waits.
- **Nothing may stutter in play:** the first loading of a session prepares, under the picture, every shader a run can draw
  (`scripts/transitions/warmup.gd`). A new effect in `scripts/fx` or `assets/shaders/fx` is picked up by itself; a shader anywhere else, or
  one drawn on a new kind of mesh or inside a `CanvasGroup` (`IN_GROUP`), has to be added there. `Performance.PIPELINE_COMPILATIONS_CANVAS` must not
  grow after the loading.
- Full decisions: [decisions.md](decisions.md) §23.

## 4. Core loop

### 4.1 Board and controls

- **Board:** 6 columns × 12 rows (cell 80 px on the 720×1280 layout). A stack rises from the bottom
  continuously; the player starts with a generated stack of uneven height (4–7 rows) with no ready match and at
  least one possible move.
- **Swap:** drag a block **horizontally** to swap it with its neighbour (up/down swaps are off by default;
  `allow_vertical_swap` exists for a future character). A short drag on a negative block that needs taps is
  treated as a tap (≤ 14 px movement), a longer drag as a swap.
- **Match:** 3 or more equal symbols in a row or column clear. Cleared blocks leave gaps; blocks above hang
  briefly (0.25 s) before falling (0.05 s per cell step), so a falling block can complete a new match — a
  **chain**.
- **Chain vs combo:** a **chain** is a cascade (x2, x3, …) caused by falling blocks; a **combo** is clearing
  4 or more blocks in one match.
- **Sequence:** a match made by the player's own swap opens a **2.0 s window** (the xN written in light on the river, behind the stones: the light goes back to the far bank with the time left, `scripts/ui/seq_reflection.gd`; it stops while a spell is being aimed).
  With a stone in the two top rows the xN leaves the river and goes, small, beside the god's portrait, in front of the frieze and of Apep; in a boss fight
  it goes to the left of the player's portrait, 18 % smaller (creator, 2026-12-25).
  The next match in the window — a swap's or a natural one from falling blocks — doubles the points (×2, ×4, ×8, …)
  and resets the window. A swap without a match, or the window running out, ends the sequence. Spell/power clears
  never advance the sequence and never take its multiplier. `Clepsydra` adds +1 s per copy (hard cap 5.0 s);
  `Echo Sistrum` forgives one wrong swap per Sequence; the window keeps running.
- **Scoring:** each cleared block = 10 points; a combo adds 30 per block beyond 3 (× combo bonuses); a chain
  adds 50 × chain² (× chain bonuses); everything is multiplied by score bonuses and then by the sequence
  multiplier. Spell/power destruction scores 25 % of the normal value (Solar Slash Lv.3 × 1.35; Divine Light
  × 1.5, or × 2.0 while gilded at Lv.3). Raising the stack manually gives +1 point.
- **Rise:** the stack advances one row every 14.0 s at phase 1, linearly faster to 2.5 s per row at phase 8
  and after (`RISE_SPR_P1 = 14.0`, `RISE_SPR_P8 = 2.5`). The Sand Hourglass relic slows it (×0.9 per copy);
  Red Crown of Set speeds it up (+30 %).
- **Stop time:** a combo pauses the rise for 0.4 s × (blocks - 3); a chain pauses it for 1.0 s; capped at 4.0 s
  (× Still Water bonus, +25 % per copy). Restless Sands removes stop time. Manual raise cancels the pause. The
  stop-time clock only starts counting once the match's clears/falls settle, so the full stop is actually available
  (walking mummies march on the settled board during it).
- **Danger and top out:** the stack is in danger while any of the top 3 rows is occupied (the serpent of
  the tall-tower warning, heartbeat, faster music). If the stack reaches the top and stays blocked for the 2.0 s grace period, the run is lost. No number shows that time: the
  frieze of the brim breaks while it runs (below).
  The `Shen Ring` relic (rare, at most 3 copies) adds 1 s per copy: 3, 4, 5 s. `scripts/fx/tower_alarm.gd` measures how high the tower stands
  (rows 3, 2 and 1) for the tall-tower warning: **Apep** comes down (`scripts/fx/apep_alarm.gd`), two loops behind the tower at the third row, a
  coil and the head on the pillars at the second, the jaws at the brim. It replaced the red vignette, glow and shake, and never covers a stone.
  While she is out, the god's portrait in the HUD rests on its danger face; a short reaction (spell, advantage, victory) shows and the danger face returns
  ([decisions.md §37](decisions.md), [recipe](receitas-visuais/apep.md)).
  The right pillar (swipe up) raises the stack one row manually (+1 point) when the top row is free, and stops where the first stone meets the brim; Linen
  Bindings locks the rise at the top without topping out while active.
- **Mark of the top:** a painted khekher frieze (`scripts/fx/brim_frieze.gd`) hangs from wall to wall for the whole run. Its lower edge is the limit: the
  upper edge of the first row. It stays behind the stones, still until one touches it, and the dark of Apep stops above it ([decisions.md §47](decisions.md)).
  **It breaks with the reflex time** (`scripts/fx/brim_break.gd`): the pieces fall from above the stone that touched, away towards the walls, so what is left of the
  bar is the time left, also with the 3, 4 or 5 s of the `Shen Ring`. Saving the tower puts the pieces back ([decisions.md §49](decisions.md)).
  **The hit itself** shakes the screen, throws the frieze up, squashes the stone, scatters plaster and vibrates the phone; with reduced motion nothing shakes. A struck
  slab that goes on ringing is its sound, `brim_hit.wav` ([decisions.md §50](decisions.md)).
- **Revive:** after losing, a rewarded ad (simulated) offers one continue per run: clears the top 4 rows,
  freezes the rise for 3 s and resumes. The Heavy Heart relic does the same once per run for free.

### 4.2 Block categories, symbols and special blocks

**Block categories (creator, 2026-12-21).** A block can belong to more than one category.

| Category | Definition | Blocks today |
|---|---|---|
| **Normal** | The generic coloured blocks of always. | The 6 symbols. |
| **Special** | Has a unique **positive** effect when matched or interacted with. | Gold, coin, radiant, light-burst mark, walking mummy, burned block, ink. |
| **Interaction** | The player can **tap** it; includes some negatives, such as the stones. | stone (10 taps), red mummy (5), seal (6). |
| **Negative** | Has an effect that makes the game harder. | Red mummy, stone, sand, seal, metal. |
| **Universal** | Matches with **any trio of any colour**. | Wildcard, white universal mummy, ink. |

- **Symbols (6):** Sun (red), Pyramid (gold), Scarab (green), Ankh (turquoise), Eye (lapis blue), Lotus (purple).
  Free runs start with 5 symbols; **Lotus joins from phase 3** (Journey stages from stage level 3).
  Colour-blind-safe palette (Okabe-Ito based) and distinct shapes are available in Settings.
- **Wildcard ("universal"):** a block that matches with any symbol (wild block, white universal walking
  mummy, shop rainbow card). *"Universal" always means wildcard/combining* (creator, 2026-12-20); the seal
  block is **not** universal — it has no figure and no colour and never matches.
- **Gold stone:** a gilded stone; clearing it pays 10 gold. **Nothing brings it in a normal run** (checked in the code, 2026-12-25): only modifier 4 of the Daily
  Event can make one, by chance. Where it should come from is an open question for the creator (§13).
- **Coin block:** a coin rises in the incoming row about every 15 rows (`COIN_EVERY = [15, 12, 8, 5]`, Nub
  Purse moves one step per copy, max 3 copies). Detonating it pays 2–15 coins (`COIN_MIN = 2`,
  `COIN_MAX = 15`) with a ribbon payout and slot-machine clinks. In free runs coins go to the **shop purse**
  (`Save.shop_coins`); in Journey they join the run's gold.
- **Radiant stone:** a marked stone that charges spells at 1.5× (base); it appears in the incoming row
  (`radiant_enabled`, ~8 % chance) and pulses in the well.
- **Light-burst mark:** a stone marked by Ra's Light Burst; breaking it in a match also breaks its 8
  neighbours.
- **Walking mummy (Anubis spell):** a block wrapped for 1.5 s, then a mummy of its own colour that walks to
  close a match of that colour; a wildcard becomes a white universal mummy. It walks only during the rise stop of
  a match and keeps marching (several cells per stop: 3 steps in a 0.4 s 4-match stop, never just one step) until
  it closes the match/chain or the stop ends (creator's correction, 2026-12-20).
- **Burned block (Anubis spell):** a bottom block marked by Duat Flames; matching it detonates every block of
  its symbol on the board (specials stay intact).

### 4.3 Negative blocks (the creator's block queue, 2026-12-19)

**Name (creator, 2026-12-24):** the grey block is a **stone** ("pedra"), only that, in every text and document. It does not belong to Apep; `apep` and
`scale` are only ids in the code.

Every negative block has its own HUD glyph, banner in the block colour, particles, wave and tests (see
[decisions.md](decisions.md) §1–§4). Exact wave curves are in §5.

A negative block still falling from the sky takes no room until its drawing reaches the cell; a stone may move into that cell and the falling block is lifted above it.

| Block | `sp` | Rules | Colour / glyph / banner |
|---|---|---|---|
| **Red mummy** | `mummy` | Never matches. **The player can drag it sideways into an empty cell**, whatever is on its other side; it never trades places with a block. **5 taps** break it (`MUMMY_HITS = 5`; Mason's Chisel sets 3; a tap without dragging = 1 tap). Taps use Option C radial 3D fracture (`Mosaico Radial`, escalating radial shake); Anubis's blue fire mummy (`mummy_fire`) shares tap cracks/sounds and disintegrates in rising 3D blue flames on the final tap. Active Mason's/Obsidian Chisel triggers a golden/obsidian impact slash + strike sound. Any match orthogonally next to it destroys it (unchanged). Destructive spells/powers destroy it. Every **4.0 s** of board time (`MUMMY_CYCLE`) an idle mummy shakes from 2.0 s, locks an orthogonal partner in the last 0.45 s and swaps with a safe partner (never creating a match; not a player move). Red mummies do not swap with sand or seal blocks. | `#a9433a` red; glyph 11; banner `mummy` (carnelian, **11 non-symmetric bandage strips**, cream text with wine outline, no sheen) — "RED MUMMIES!" / "MÚMIAS VERMELHAS!" |
| **Stone** | `scale` | Never matches. **The player can drag it sideways into an empty cell**, whatever is on its other side; it never trades places with a block. **10 taps** break and remove it (`ROCK_HITS = 10`; Mason's Chisel sets 6; a tap without dragging = 1 tap). Taps use Option C radial 3D fracture (`Mosaico Radial`, 2 central crater chips dropping mid-damage to open a real hole, escalating radial shake). Active Mason's/Obsidian Chisel triggers a golden/obsidian impact slash + strike sound. A match orthogonally next to it **cracks it into the normal tile it hides** (its symbol, unchanged). Destructive spells crack it instead of destroying it; non-destructive conversion ignores it. | `#8a8a86` grey stone; glyph 12; banner `apep` — "STONES FALLING!" / "PEDRAS CAINDO!" |
| **Sand block** | `sand` | **Matches with its own symbol like a normal block** (creator's correction, 2026-12-20: enters lines of 3+, wildcards complete pairs with sand and a sand match emits `sand_crumbled("match")`); **swappable** by the player; falls by normal gravity; does not move on its own. Each player swap wears it (`sand_moves` 1→3, visual veil erodes top-down in 3 stages); on the 3rd swap it crumbles after the animation, opens the cell and blocks above fall marked for chain. A falling block landing on it crushes it and continues into the cell. Destructive spells destroy it. Walking Mummy cannot pick it (Lv.3 converts negatives); red mummy does not swap with it. | `#c48e2b` burnt yellow (not gold); glyph 16 (dune + falling grains); banner `sandwave` (no sheen, sand filter overlay) — "SAND FALLING!" / "AREIA CAINDO!" |
| **Seal block** | `seal` | Never matches (breaks lines); **swappable**; falls normally. **6 taps** break it (`SEAL_HITS = 6`; Mason's Chisel sets 4; a tap without dragging = 1 tap; active Mason's Chisel also triggers the chisel impact slash + strike sound). While **any** seal is on the board, **all spells are blocked** (`seal_blocking()`): the four spell cards show the petrified clay seal overlay and tapping a spell is refused; a seal falling during an aim cancels the aim. **Destructive spells/powers destroy the seal** (`destroy_cells` includes it; `seal_broken(cells, "power")`, no symbol tally). Non-destructive effects ignore it; not targetable by Walking Mummy (Lv.3 can convert it as a negative). | `#8a8a86` grey stone (choice C); glyph 17 (clay seal, choice A); banner `sealwave` — "SEALS FALLING!" / "SELOS CAINDO!" |
| **Metal block** | `metal` | Falls with a random active symbol and **matches only with its own symbol**. Landing on a block **crushes that one block and stops** (sand, seal, stone and red mummy included; never another metal). The crushed block just vanishes: no points, no symbol tally, not in the Ankh history. A line formed after the crush counts as a **chain**. **The player can drag it sideways into an empty cell**, whatever is on its other side; it never trades places with a block. Leaves with one match or by destructive spells/powers. Hangs 0.10 s before falling. | `#6b7684` cold steel; glyph 23 (anvil); banner `metalwave` (hammered plate) — "METAL FALLING!" / "METAL CAINDO!"; crushed blocks are ground to powder (pick C), sound kit "Prensa de Ferro" (pick B) |
| **Ink block** (special, not negative) | `ink` | **Universal: matches with any symbol** (an ink block between two runs completes either; it needs at least one real block in the run; it vanishes like a normal block when matched). **Swappable**; falls normally. One **global 8 s clock** (`Board.INK_PULSE`, starts when the first ink block lands): charges for the last 0.4 s, then paints the **8 neighbours** — laterals at once, diagonals 0.125 s later — to a **random symbol (may repeat)** and a **plain block** (gold, coin, wild, radiant and light-burst neighbours become plain); it never creates special blocks and never touches negatives (mummy, rock, sand, seal) or other ink blocks. A match formed by the paint clears by itself as a **chain**. Destructive spells/powers destroy it. Own wave from **phase 8**: first at 40 s, then every `50 + 4·(phase−8)` s; 1 block, or 2 with chance `2% + 1%·(phase−8)` (cap 10%). | Visual: option B "Pigmentos em Mancha" (12 drifting pigments, ≈2× the first size, some splashes cover most of the white); card `#3b3f66` indigo charcoal; glyph 22; banner `inkwave` "Enxurrada" (a wave of thick ink that carries the words) — "INK FALLING!" / "TINTA CAINDO!" |

## 5. Negative-block waves

All waves run on the board clock in free runs (Endless and Daily) and stop during the entrance of the run and during a boss
fight (§8.4). In **Journey** stages sand, mummy and seal waves still follow the stage's phase/time, while **stones only
attack in stages that define `apep`** (today the Duat finale), with the stage's own interval.

### 5.1 Wave table

| Wave | Active from | First timer | Interval | Count per wave | Notes |
|---|---|---|---|---|---|
| **Sand** | phase ≥ 2 (no time bypass) | 30 s | **32 s constant** | random **1–5** | 5 has chance 10 % + 2 % × phase (cap 60 %: 14 % at phase 2, 20 % at 5, 30 % at 10, 60 % at 25+); the rest splits over 1–4 with weights `[max(18, 44−1.4·phase), 30, 14+0.6·phase, 12+0.6·phase]` (1 always most likely). First count is rolled when the wave first becomes live. |
| **Stones** | phase ≥ 5 (free run, no time bypass); Journey: only stages with `apep` | 30 s | `max(20, 36 − 2·(phase−5))` s (36 s at 5, 30 s at 8, floor 20 s) | `clamp(1 + (phase−5)/2, 1, 4)` (1 at 5–6, 2 at 7–8, 3 at 9–10, 4 from 11) | Journey: interval = `stage.apep` (9 s in the Duat), count from the stage level (3 in the Duat). |
| **Red mummy** | phase ≥ 2 **or** run time > 20 s (time bypass kept by the creator, 2026-12-20) | 22 s | `30 + 3·(phase−2)` s (30 s at 2, 39 s at 5, 54 s at 10, 84 s at 20) | 1 up to phase 7, 2 from phase 8 (max 2) | |
| **Seal** | phase ≥ 6 (no time bypass) | 38 s | `46 + 4·(phase−6)` s (46 s at 6, 62 s at 10, 102 s at 20) | almost always 1; chance of 2 = `clamp(2 % + 1 %·(phase−6), 2 %, 10 %)`; never 3 | |
| **Metal** | phase ≥ 9 (no time bypass) | 60 s | `max(40, 60 − 3·(phase−9))` s | 1 at phases 9–12; random 1–3 from phase 13 | Also falls in the Duat stage (level 10). |

The first count of stone and sand waves is armed on the first live frame (`apep_armed`, `sand_armed`). All
curves live in `scripts/data.gd` (`*_wave_active`, `*_interval_for_phase`, `*_count_for_phase`,
`*_FIRST_TIMER/INTERVAL/COUNT`, `*_ACTIVE_LEVEL/TIME`).

### 5.2 Threat announcement cards (creator, 2026-12-20)

- **No permanent cards on the HUD.** A wave's card appears only in the last **10 s** before its drop
  (`THREAT_LEAD_TIME := 10.0`), when the wave is live and `0 < timer ≤ 10`.
- The card shows the block glyph, the **count that will really fall** in that wave and a **countdown in
  seconds** (`10s → 1s`); it turns gold and shakes in the last 3 s.
- Visible cards line up side by side from the right (`px = 674 − 66·(n−1−j)`), in the fixed order sand, stone,
  mummy, seal (68×68, rotations sand −4.5°, stone −3°, mummy 4°, seal 3.5°). A card pops in (0.72→1) and,
  when the wave drops, lingers ~0.46 s for the recoil ring and hides.
- The run entrance (`intro_wind.gd`) does not capture or reset the threat cards (they stay hidden during the
  intro).
- Wave drop feedback: banner in the block colour (table in §4.3) and wave sound (sand: sand crumble at 0.86×;
  stone: shatter at 0.7×; mummy: shatter at 0.62×; seal: `seal_wave`).

## 6. Gods and spells

### 6.1 Playable gods

**Ra**, **Anubis** and **Set** are playable today (`Data.ACTIVE_GOD_IDS`). Ra starts unlocked; **Anubis costs
1,000 gold and Set 5,000** (`Data.GOD_PRICE`, bought on the Gods screen; creator, 2026-12-31), and nothing else opens them while the Journey is closed. A profile that already
had them keeps them (`Save.unlocked_gods`), also when the Journey returns and the rule changes again. Ra is the fallback for any unknown god id.
`Data.STORY_GOD_IDS` (Ra, Anubis) are the gods the Journey already tells: the Codex follows that list. Set does not enter the
Belly of Apep, and a new player who picks him has the first lesson with Ra.

**Spell system (shared by Ra and Anubis):**

- Each god has **4 spells**, each bound to a symbol (shown on the left card) and charging when that symbol is
  cleared: **10 % charge per block**. Symbols not bound to any of the god's spells (Ankh and Lotus for Ra; Sun
  and Pyramid for Anubis) charge all four spells at a 40 % share. Radiant stones charge
  1.5× (base). Unit destructions (spell/power clears) give 25 % charge and never recharge the source spell.
  Linen Bindings does not recharge while active.
- **Ready → tap the card:** time slows for **4.0 s** (`SPELL_SLOWMO_TIME`) to aim/draw/pick. When
  the time ends with **nothing drawn or no target chosen**, the spell keeps the 100 % charge and goes on a **10 s cooldown**
  (`SPELL_FAIL_COOLDOWN`). A cast spends the charge.
- **Levels 1–3:** every **5,000 points** (`SPELL_UPGRADE_SCORE_STEP`) the player picks one spell to raise a
  level (up to 3). Spells with max level are not offered. The choice waits on the reward ribbon, like the relics (§7).
  The "Spell Level" card of the fair still opens its own poster (`scripts/ui/choice_board.gd`).
  When the choice closes, the board comes back stopped under the 3-2-1 of the start of a run, so that the player finds their
  place again; nothing of the run moves in those 3 s, and pausing makes the count start again.
- **Drawing spells** (Divine Light triangle, Light Burst X; Anubis: Linen Bindings 3-loop coil, Ankh Return
  ankh, Duat Flames scales) show the stencil while aiming and grade the drawing (PERFECT ≥ 90 %, GOOD ≥ 50 %,
  NICE ≥ 25 %, TRY AGAIN below) with bonus points 1000 / 500 / 100 / **−250** (`GRADE_MISS_PENALTY`; creator,
  2026-12-24). A bad or unfinished drawing is never refused and has no cooldown: the spell comes out, also when the time ends
  with the finger still down. A complete drawing (≥ 90 %) casts at once, without waiting for the finger to lift. A drawing of more
  strokes than its guide never loses points. The score stops at zero, and a phase already reached is not taken back.
- Run relics that modify spells: Djed Pillar, Ankh Amulet, Double Crown (+charge), Lapis Collar (+50 % charge
  once), Ink Pot (Solar Slash ink +25 %; Ra only), Sun Lens (Sun Beam +1 column; Ra only), Echo Sistrum (one wrong swap
  forgiven per sequence).

**Ra — 4 spells:**

| # | Spell | Symbol | Lv.1 | Lv.2 | Lv.3 |
|---|---|---|---|---|---|
| 1 | **Solar Slash** (`line_cut`) | Scarab | Draw a line across stones while time slows; every stone it touches breaks; limited ink. | 2 strokes, +40 % ink. | +80 % ink; clear scores ×1.35. |
| 2 | **Sun Beam** (`sun_beam`) | Sun | Tap a column: burns it top to bottom, breaking every stone. | Covers 2 columns. | Also clears the bottom row. |
| 3 | **Divine Light** (`divine_light`) | Pyramid | For 5 s every stone that can make a match in one swap lights up. | Matching pyramids renews the light. | Lit stones turn gold (+50 % charge while active); score ×2.0 while active. |
| 4 | **Light Burst** (`light_burst`) | Eye | Marks a stone near the bottom: when it breaks in a match it also breaks its 8 neighbours. | Marks 2 stones. | Marks 3 stones. |

**Anubis — 4 spells (2026-12-19, same charge/levels/upgrade rules; no draw-to-destroy: the glyph drawings are
the spell emblems and the cast gesture):**

| # | Spell | Symbol | Lv.1 | Lv.2 | Lv.3 |
|---|---|---|---|---|---|
| 1 | **Wandering Mummy** (`mummy_path`) | Scarab | Pick a block: it becomes a mummy in its own colour and walks to the nearest match during the rise stop (several steps per stop). A wildcard becomes a white universal mummy; coins and negatives cannot be picked. | Pick 2 blocks. | Pick 3 blocks; up to 3 negative blocks on the board also become white universal mummies. |
| 2 | **Linen Bindings** (`linen_wrap`) | Lotus | Draw 3 loops together: linen wraps the top for 5 s, locking the rise there so reaching the top never ends the run. Only recharges after the wraps end. Visual (approved, default style 7): 3D linen bands around the well top (Option B "Pilares Enfaixados") + Option C refined "Talismã em Linhas" hanging strips of 5 blue-fire seals. | 10 s. | 15 s. |
| 3 | **Ankh of Return** (`ankh_return`) | Ankh | Draw an ankh: within 3 s pick one of the last 3 destroyed blocks, then tap a board block to replace it with it. | Last 5 destroyed blocks. | Last 5 destroyed blocks, special blocks included. |
| 4 | **Duat Flames** (`duat_flames`) | Eye | Draw a scale: dark flames burn 1 bottom block; matching a burned block detonates every block of its symbol on the board. | 2 burned blocks. | 3 burned blocks. |

### 6.2 The other gods with art

The gods with art are **Ra, Isis, Anubis, Set, Sobek and Horus** (`Data.GOD_IDS`). Isis, Sobek and Horus appear
in the Gods screen as upcoming ("Coming in a future update"). Set is playable since 2026-12-25, with parts of §6.3 still missing (§13); the rules of
Horus are in the code; Sobek's 4 curses are in the game with look and sound and he is an Endless boss; of his 4 spells High Tide has look and sound in the game (approved by the creator on 2027-01-01) and the other 3 have only rules; he cannot be played yet; Isis has no kit (the creator has an idea of their own, 2026-12-25). **Thoth, Sekhmet and Bastet were removed from the game** (2D purge, 2026-12-20).

**Set, the drummer (creator, 2026-12-24) — in the game since 2026-12-25, playable (§6.1) and as a boss of Endless (§8.4).** Same charge, levels and
upgrade rules as the other gods (§6.1). Rules in `scripts/spells/spell_controller.gd`, `scripts/board.gd` and `scripts/modes/rhythm_game.gd`, looks in
`scripts/fx/set_fx.gd` and its parts, sounds in `scripts/fx/set_sounds.gd` (§11).

| # | Spell | Symbol | Lv.1 | Lv.2 | Lv.3 |
|---|---|---|---|---|---|
| 1 | **Copy beat** | Pyramid | Tap a block: the blocks on its 4 diagonals become exact copies of it, special kind and musical bonus included. Negative blocks on a diagonal become copies too; a negative block cannot be the one tapped. Look (approved 2026-12-24, "Pele e areia"): a drum mallet strikes the block, a ring of sound passes, and the paint of the neighbours comes off in grains and settles as the copy. | One more block to tap. | The copies also match in diagonal lines of 3 or more, and go off at once. |
| 2 | **Drumming** | Lotus | Draw a rectangular handle and a circle: for 5 s every match breaks with a different drum effect (five, drawn at random, never the same twice in a row: Skin, Sand, Wave, Echo, Waist), holds the rise for 1 s more (each match) and scores 25 % more. The light that runs up the board at each beat is kept at a quarter of its first strength (creator, 2026-12-25). | 7 s. | 10 s. |
| 3 | **Drum block** | Scarab | Draw 3 circles: 1 random block becomes a drum and keeps its symbol and colour. Look: the **War Barrel** (creator, 2026-12-24). One tap only: its beat destroys the negative blocks among its 8 neighbours and the skin tears. A match with the drum, whole or torn, gives 50 extra points. | 2 blocks, 100 points. | 3 blocks, 150 points. |
| 4 | **Rhythm** | Eye | The board stops and 3 blocks light up, each to be tapped at the right time. A block hit in time turns musical: the match it is in scores 20 % more. A miss loses only that block. Look (approved 2026-12-24, "Salto"): the block jumps, the right time is its landing, and a musical block becomes a tambourine. | 4 blocks, 35 %. | 5 blocks, 50 %. |

The names are working names. **Unlock:** 5,000 gold while the Journey is closed (creator, 2026-12-31); in the Journey when it returns, how and where is decided later.
**Still missing for Set (checked against code, 2026-12-29):** **4 loading palettes** in `scripts/transitions/inks.gd`, **own pause colours** (`pause_base.gd` `own` and `pause_ink.gd`; poster ribbon and `HUDB_GODS["set"]` already exist), **own 3D pillar** (`GOD_PILLARS`), and Journey unlock. (His theme music `theme_set.mp3`, voice `Set-Hehe.wav`, 29 spell/curse SFX WAVs and 4 Spell Vessel stones are already in the game.)

**Horus, The Puppeteer (creator, 2026-12-23; spells & curses approved & base built 2026-12-25 — no combat VFX yet):** a falcon in a tall crown and a starred cloak, working a red puppet with strings.
Full figure (`assets/ui/nilo/full_horus.webp` + `night/full_horus.webp`: approved harmonized "O Mestre de Cerimônias", 2026-12-25, `decisions.md` §54), standardized zoomed icons (`portrait_horus.png`, `head_horus.webp`, `night/head_horus.webp`, 5 reactions and 18 halos — approved 2026-12-25; the square of `perigo` and `derrota` is Ra's torn dark red since 2026-12-28, creator, `decisions.md` §66), HUD/Pause/Poster colours, 4 loading palettes (`inks.gd`) and 4 Spell Vessel stones (`tools/art/vessel_stones.py`) are in the game (stills in `docs/art-previews/horus-basico-2026-12-25/` and `docs/art-previews/horus-corpo-novo-2026-12-25/`). **Main icon (creator, 2026-12-23; reaffirmed 2026-12-24):** `portrait_horus.png` and `head_horus.webp` use the `horus_vantagem`
art (`vantagem-v6.png`, finger on beak with the Set puppet), not the separate portrait art/full-figure crop (explicitly rejected by the
creator; remove this note in `decisions.md` §31 once Horus's character implementation is finalized). `reactions/horus_vantagem.png` still
holds `vantagem-v6.png` until the creator provides the new advantage reaction art. Interface colour: the ivory of his feathers, `#fce4c6`.
Same charge, levels and upgrade rules as the other gods (§6.1); Scarab and Lotus are universal. Combat VFX, title screen art, theme music, voice, spell/curse SFX, own pillar and unlock remain pending.

| # | Spell | Symbol | Lv.1 | Lv.2 | Lv.3 |
|---|---|---|---|---|---|
| 1 | **Pull the Strings** (`pull_strings`) | Ankh | Tap 2 non-negative blocks: swap them from anywhere on the board (1 swap). | 2 swaps; can also pull negative blocks. | 3 swaps (including negatives); the first match closed with a pulled block scores +50 %. |
| 2 | **Free Strings** (`free_strings`) | Pyramid | Draw a cross (`+`, 2 strokes): for 5 s vertical swaps are enabled (`allow_vertical_swap`). Does not recharge while active. | 7 s; matches score +25 % while active. | 10 s; +25 % score and diagonal swaps (`allow_diagonal_swap`). |
| 3 | **Set Puppet** (`set_puppet`) | Sun | Draw the puppet outline (2 strokes): 1 random plain resting block becomes a puppet block (keeps symbol) with 3 mimics. Every match elsewhere makes it break 1 orthogonal neighbour (prioritizing negatives). | 2 puppet blocks, 4 mimics. | 2 puppet blocks, 5 mimics; matching the puppet block itself breaks its 4 orthogonal neighbours and gives +150 extra points. |
| 4 | **Taut String** (`taut_string`) | Eye | Tap 2 distinct non-negative blocks to tie 1 string. Matching either end snaps the string and clears every block along the line between them (including negatives / cracking stones), counting as a chain. | 2 strings. | 2 strings; snapping one cascades and snaps the other. |

**Sobek, the Lord of the Nile (the creator's own kit, 2026-12-25) — rules in the code (`scripts/spells/sobek_rules.gd`); of the spells only High Tide has look and sound in the game (`scripts/fx/sobek_spell_fx.gd`), those of the curses are in the game (§8.4).** Same charge, levels and upgrade rules as the other gods (§6.1);
Pyramid and Eye are universal. The creator's words, the answers and what is still open: `decisions.md` §53.

| # | Spell | Symbol | Lv.1 | Lv.2 | Lv.3 |
|---|---|---|---|---|---|
| 1 | **High Tide** (`high_tide`) | Lotus | Draw 2 waves (two wavy strokes, one under the other): a tide floods the bottom 2 rows and carries away every negative block in them, 100 points each. The first column leaves 0.27 s after the cast, while the water rises. Look and sounds in the game since 2027-01-01 (a crocodile made of water, `scripts/fx/sobek_tide_fx.gd`), approved by the creator the same day. With no negative block there the card refuses and keeps its charge. | Bottom 3 rows, 200 points each. | Bottom 4 rows, 300 points each. |
| 2 | **Hungry Wave** (`hungry_wave`) | Ankh | Tap a column: a wave rises under it for 10 s. Each tap on the wave eats the deepest block of that column, and the column drops. 2 bites. | 3 bites. | 4 bites. |
| 3 | **Scaly Block** (`scaly_block`) | Scarab | Draw a simple crocodile, then tap a block (3 s with the game stopped, or the charge is lost; never a negative block): it becomes a living scaly block, universal. Matched, it runs to the nearest block of the symbol it matched with and destroys everything on its way, that block included, 100 points each. Time stops while it runs and the player can still move blocks, its prey too. If the prey is gone before it arrives, it goes after another at once; the run has no limit. | 250 points each. | 350 points each. |
| 4 | **Open Jaws** (`open_jaws`) | Sun | Draw a V lying on its side: a crocodile's mouth opens at the top of the board for 7 s and devours every block that rises to the limit; a negative one gives 100 extra points. | 11 s, 200 extra points. | 15 s, 300 extra points. |

**Khepri, the scarab (creator, 2026-12-31) — planned only: nothing in the code, and he is not in `Data.GOD_IDS`.** The god of the paid expansion (§10). Same charge and upgrade
rules as the other gods (§6.1), but the spells have 1, 4, 3 and 4 levels: 8 upgrades in all, like the others. Pyramid and Lotus are universal. Words, answers and open points: `decisions.md` §72.

| # | Spell | Symbol | Lv.1 | Lv.2 | Lv.3 | Lv.4 |
|---|---|---|---|---|---|---|
| 1 | **Scarab Block** | Scarab | Pick a block at the left or right edge: a scarab block takes its place, facing the board. Each tap pushes the rest of its row one cell and destroys the block at the far end, unless the push closes a match there; the scarab itself stays at the edge (creator, 2026-12-31). 3 pushes, then it leaves. Near the danger line it turns upwards and no longer pushes sideways. At the top it shakes and adds 2 s before the run is lost, once per scarab; several add up. The player can drag it from the start (creator, 2026-12-31). Active, it does not match; tired (after holding the top), it is a wildcard. | no levels | — | — |
| 2 | **Sun Block** | Sun | Draw two circles, one inside the other: a scorching red sun falls from the sky and pulses and swells for 8 s. A tap gives 1.5 s of slow motion to swipe: it flies that way as a fireball and destroys 3 blocks. With no tap in 8 s, no swipe in the 1.5 s, or on reaching the top, it goes off where it is, 3×3, at any level. | 4 blocks. | 5 blocks. | 6 blocks, and it also explodes 3×3. |
| 3 | **Swarm** | Eye | The swarm takes the place of the icon for 10 s, with the count in its middle. A tap on it slows time, and a swipe destroys a whole diagonal line. 1 use. Uses left when the 10 s end are lost, and the spell restarts with no charge. | 2 uses. | 3 uses. | — |
| 4 | **Carapace** | Ankh | Draw a carapace: a shell closes the top of the well, and the next 2 negative blocks from the sky hit it and do not enter. No time limit; one more crack per hit. The Sun Block passes through. Against a boss it cancels the next curse and breaks, at any level. | 3 blocks. | 4 blocks. | 5 blocks, and each one that hits falls as a wildcard. |

The names are working names. His curses as a boss are in §8.4. Look, sounds and the rest of §6.3 are not decided.

### 6.3 New character delivery checklist (creator, 2026-12-25)

Mandatory checklist for every new or playable god before calling the character complete or adding them to `Data.ACTIVE_GOD_IDS` / `BossFight.LIVE_BOSSES`. Every visual/audio item follows `AGENTS.md` (ask every ambiguity; creator approves visuals and audio). Art specs, safe zones, dimensions and BoF III/IV style targets live in [estudo-estilo-visual-bof-egistone.md](estudo-estilo-visual-bof-egistone.md) and [guia-artes-titulo-icones-selecao.md](guia-artes-titulo-icones-selecao.md).

- [ ] **Data & texts:** `Data.GOD_IDS`, `accent`, `locale/strings.csv` (EN + pt_BR, UTF-8 without broken accents), 48 character achievements (`achievements.gd`), Codex entry, and unlock rule/text.
- [ ] **Full-figure & head art:** `assets/ui/nilo/full_<god>.webp` + `night/full_<god>.webp` (warm sepia ink + dusty watercolor matching `full_{ra,anubis,set,sobek,isis}.webp`), and `head_<god>.webp` + `night/head_<god>.webp` (`340×442`, aligned with the other gods).
- [ ] **HUD B portrait & 5 reactions:** `assets/ui/hud_b/portrait_<god>.png` (`368×454`, square `~298 px`, `sq_y` ending near `y≈411` above the frieze) + 5 reactions (`vantagem`, `perigo`, `vitoria`, `derrota`, `magia` at `368×490`, square `~300–308 px`, base `y≈445`; the torn square of `perigo` and `derrota` is **always dark red, for every god**, creator, 2026-12-28), each with clean shadow + 3 boil halos (`_halo_0..2`, strictly positive margins).
- [ ] **Title screen art — MANDATORY:** own painting `bg_title_<god>` registered in `Nilo.TITLE_BG` (`scripts/ui/nilo.gd`), alive motion layers (`scripts/ui/title_alive.gd`), ambience SFX (`scripts/ui/title_ambience.gd`), and ribbon choreography (`scripts/ui/title_ribbons.gd`).
- [ ] **Spell Vessel stones:** 4 fired-clay seals in `tools/art/vessel_stones.py` (**append at the end** of `SPELLS` so noise does not shift older stones) → `assets/art/stones/vessel_<spell>_{albedo,normal,fx}.png`.
- [ ] **3D pillar:** own pair in `assets/art/pillars/<god>.glb` + textures + `scripts/fx/pillar_<god>.gdshader` + `GOD_PILLARS` in `game_3d.gd` (**no 3D character busts** at the pillar start — representative object only; verify with `dbg.py pillars`).
- [ ] **4 loading palettes:** entries in `scripts/transitions/inks.gd` sampled from the character's approved paintings for Desert, Marble, Suns, and Grains (text contrast ≥ 4.5).
- [ ] **Screen / UI colours:** own entries in `HUDB_GODS` (`game_3d.gd`), `PORTRAIT_REACTIONS` (`game_3d.gd`), `RIBBON` (`scripts/ui/poster.gd`), `accent()` `own` (`scripts/ui/pause_base.gd`), and marbled ink colours (`scripts/ui/pause_ink.gd`).
- [ ] **4 spells & 4 curses (DeepSeek Flash):** rules, drawing stencils, save/load, Journey curses (`journey.gd`), Boss Fight (`boss_fight.gd`), `spell_controller.gd`, `board.gd`, `run_state.gd`, and `tools/debug/kit.gd` hooks.
- [ ] **Combat VFX & card emblems:** own spell/curse VFX shaders/scripts, HUD card glyphs, boss warning/attack visuals, and `warmup.gd` entries (following `tile-effects-rule.md`).
- [ ] **Character theme music:** `assets/audio/themes/theme_<god>.mp3` registered in `menu.gd` `THEMES`.
- [ ] **Boss fight music theme:** own music theme played when fighting this god as a boss in Endless (§8.4).
- [ ] **4× sequence voice:** own WAV(s) registered in `SoundMix.CHARACTER_VOICES` (`scripts/sound_mix.gd`, auto-exposes `voice_<id>` slider in Settings).
- [ ] **Spell/curse SFX & title ambience:** own WAVs registered in `SoundMix.GROUPS` (`scripts/sound_mix.gd`) + title ambience OGGs (`assets/audio/title/`).
- [ ] **Verification & tests:** targeted headless suites via `python tools/debug/dbg.py test ...` (spells, curses, boss fight, `meta`, `night_mode`, `portrait_emotions`, `transitions_spec`, pause tests) + `dbg.py import` with 0 errors + real in-game captures via `dbg.py` (one Godot at a time).
- [ ] **Creator approval & docs:** creator approves visuals & audio; update `docs/GDD.md` (§3, §6, §8.4, §11, §13) and `docs/decisions.md` in the same delivery.

## 7. Relics

- **37 normal relics + 5 cursed relics + 3 synergies** (`scripts/data.gd`). Rarities: Common / Rare / **Exotic** / Legendary, weights 45 / 30 / 15 / 10 at
  phase 1; per phase Common −5 (floor 15), Rare +2, Exotic +2, Legendary +3, frozen at phase 8 (15 / 44 / 29 / 31). Exotic is jade green `#2c9a62` (creator, 2026-12-26).
- **No relic is ever locked** (creator, 2026-12-26): every normal relic can be offered from the first run.
- **Run offers:** at every phase-up the player chooses **1 of 3** offered relics (weighted by rarity, soft
  anti-duplicate: each owned copy divides the weight by 1 + 0.5·copies; non-stacking relics already in the run
  leave the pool). From **phase 3** a **cursed relic** is added below as a fourth option (strong bonus with a
  cost). Unusable relics (Nub Purse beyond 3 copies, Clepsydra beyond the 5 s cap) leave the offer pool.
- **Reward ribbon (creator, 2026-12-26; in the code, its look in the game not judged yet):** a reward (relic or spell upgrade) never opens a screen by itself. A ribbon
  shows at the top right for **8 s** and the run goes on. A tap stops the run and opens **one screen with every reward that waits**, one row each
  (`scripts/ui/reward_board.gd`); choices can be changed until "Back to the game". A new reward joins the ribbon and restarts the 8 s. With no tap the game
  draws one of the 3 normal cards of each reward, never the cursed one, without stopping the run. The clock stops while the ribbon cannot be tapped (aim, Ankh,
  rhythm, pause, 3-2-1). Rules: `scripts/modes/reward_queue.gd`; look: `scripts/ui/reward_ribbon.gd`; [decisions.md §60](decisions.md).
- **Notice on the pile (creator, 2026-12-27: option A, with sound D, the dark and the faster flight of 2026-12-28; in the game):** a reward earned by a match is announced where the player is looking: 0.20 s of
  slow motion with the whole screen 20 % darker except the stones of the match, a copper trumpet (`choice_notice`), the bursting stones show the three cards, and the cards fly as three meteors into the ribbon (the last one lands at 1.12 s; the 8 s, the tap and the draw do not change). Only the dark touches the
  dunes and nothing solid passes over a stone in play. Reduce motion keeps only the cards on the stones and the trumpet. `scripts/ui/reward_meteors.gd`; [decisions.md §62](decisions.md).
- **Synergies** (automatic while both relics are in the run): Rhythm of the Nile (Papyrus Scroll + Was Scepter,
  +15 % chain), Royal Treasure (Oil Lamp + Copper Bracelet, +20 % gold), Divine Fury (Djed Pillar + Lapis
  Collar, +10 % spell charge).
- **Cursed relics (5):** Red Crown of Set (+60 % score, rise +30 %), Restless Sands (chain bonus ×2, no stop time), Death Mask, Uraeus Serpent and Reversed Ankh (table).
- **The 15 cards of 2026-12-26** (creator; rules in `scripts/modes/card_effects.gd` and `scripts/board.gd`, [decisions.md §60](decisions.md)). 1/2/3 are per copy; without
  three values a card does not stack. "Gold" here is the coin of the Feira, the counter under the score.

  | Card | Rarity | Rule |
  |---|---|---|
  | Banner of Wepwawet | Common | Negative waves take 15 / 30 / 45 % longer |
  | Nile Hat | Common | Casting a spell with no Sequence open starts one of 1 / 2 / 3 matches |
  | Sequence Tithe | Rare | A Sequence of 8 / 6 / 4 matches pays 15 gold, once per Sequence |
  | Vault of Ptah | Rare | Single use: on losing, 100 gold revive the run and destroy the 3 top rows. Beside the ad continue, which stays available |
  | Corner Stone | Rare | Raising a row is one more step of an open Sequence |
  | Prosperity Pyramid | Rare | The Sequence multiplier goes up to 24 / 36 / 48 (16 without it) |
  | Merchant's Scales | Exotic | Each new phase turns 1 / 2 / 3 random blocks, plain or negative, into coins; a block with no colour becomes a **universal coin**, which matches any colour |
  | Kyphi Incense | Exotic | Ending a Sequence of 3+ matches delays the nearest negative wave by 2 / 3 / 5 s |
  | Shield of Neith | Exotic | After a spell, the next stone, red mummy or seal tapped is destroyed at once (one charge, it does not pile up) |
  | Scribe's Brush | Exotic | A PERFECT drawing pays 50 gold |
  | Fishing Net | Exotic | A match of 4+ turns a random negative block into a coin |
  | Night Barque | Exotic | The first match of each phase detonates every block of its colour |
  | Death Mask | Cursed | 20 % chance that a new phase is a boss phase; beating a boss pays 150 gold |
  | Uraeus Serpent | Cursed | Spells charge 2× faster; negative waves come 25 % sooner |
  | Reversed Ankh | Cursed | Beating a boss gives a free revive; the stack rises 15 % faster |

  Not offered where they would do nothing: the Brush to a god with no drawing; Mask, Reversed Ankh and Vault in the Daily Event (no boss waves, no continue).
- **Relic art:** creator-supplied badges (`assets/art/relics/icons`) and animated atlases
  (`assets/art/relics/anim`, 14 relics; can be turned off in Settings). The 15 cards of 2026-12-26 have still badges drawn in code (`docs/art-previews/cartas-novas-2026-12-26/fonte`).

## 8. Modes

### 8.1 Endless (free run)

The main roguelite run, played with the selected god (Ra or Anubis).

- **Phases by score:** `PHASE_POINTS = [0, 2500, 6500, 12000, 19000, 28000, 40000, 55000]` → phase 2 at 2,500,
  phase 3 at 6,500, phase 4 at 12,000, phase 5 at 19,000, phase 6 at 28,000, phase 7 at 40,000, phase 8 at
  55,000. **Design (creator, 2026-12-20/21): phases continue past 8, with no maximum phase** (the achievement
  tiers go to phase 32 and the negative-wave curves are defined up to phase 20+). *Implemented 2026-12-21 in
  `Data.phase_start_points`, `Data.roman` and `rise_spr_for_phase` (game_3d.gd); test
  `tests/test_phases_above_8.gd`.* Rules above phase 8
  (decided 2026-12-21):
  - **Points:** every phase above 8 needs **+15,000** points over the previous one (phase 9 = 70,000, 10 = 85,000,
    11 = 100,000, 12 = 115,000, 20 = 235,000, 32 = 415,000).
  - **Rise:** seconds per row are multiplied by **×0.94** per phase above 8, with a floor of **1.3 s per row**
    (2.50 s at phase 8, 2.35 at 9, 1.95 at 12, 1.62 at 15, floor reached at phase 19).
  - **Sky:** no longer moved by the phase: the music makes day and night (§11, creator, 2026-12-28).
  - **Phase numbering:** full Roman numerals (XI, XII, XX, XXXII…) in the banner, relic pick, game over and HUD.
  - **Relic rarity weights** stop changing at phase 8 (they stay at the phase-8 values).
  - **Negative waves** (sand, stone, red mummy, seal) follow the §5 curves unchanged above phase 8, caps included
    (sand: max 5 per wave, five-chance cap 60 %, no limit on the board).
- **Shop and boss (creator, 2026-12-21; in the game):** the **Feira do Nilo opens every 5 phases** (5, 10, 15,
  20…) and a **boss fight happens every 10 phases** (10, 20, 30…), right after the shop, whether the player entered it
  or skipped it. The fair waits **15 s** on its own ribbon, never together with the reward ribbon; with no tap the visit is lost (creator, 2026-12-26).
  The boss comes once the ribbons of the phase are gone, and the phase does not advance before the fight. The boss phase is the fight itself: it is won by scoring the 15,000 points of that phase (§8.4).
- **Per phase:** rise speeds up (§4.1), Lotus joins from phase 3, one relic choice, phase banner;
  stone, sand, mummy and seal waves follow §5.
- **Every 5,000 points:** a spell upgrade choice (one spell Lv.+1).
- **End of run:** the stack tops out (or the run is restarted from the pause menu). Results (a torn-paper poster with the
  god's reaction portrait, `scripts/ui/results_board.gd`) show the score, best
  score / new record, best chain, phase reached, gold earned, achievements of the run as gold ribbons, and
  buttons Play again / Menu. The points count up with a sound; past the old record the number turns gold and its sound changes, and
  the climb above it lasts longer the bigger the difference (0.36 to 2 s); with no old record it turns gold at the end. The sounds
  are the kit "Harpa do Nilo", `res_*.wav` (creator, 2026-12-22). A rewarded ad offers one continue per run (§10).
- **Gold:** `floor((score/150 + phase·2) × (1 + coin_mult)) + chain_gold + tile_gold` (+ coin blocks' coins in
  Journey only); the free-run coin-block coins go to the shop purse (`Save.shop_coins`). Gold and shop coins
  are added to the profile; the best score (`Save.best`), best phase, runs and stats are recorded.
- **Resume (creator, 2026-12-21):** free runs, the daily and Journey stages autosave every 3 s, on focus loss, on
  pause and on quitting. The title screen shows **Resume** while an unfinished run exists and opens the most recent
  one. Free run and daily share one slot (`run.json`); the Journey stage has its own (`run_stage.json`). Pause menu:
  Resume, Restart, Powers (spell rules/descriptions), Settings (quick) and Quit to menu. **Quit to menu only suspends
  the run**: gold, record and run count are given once, when it really ends. Starting another run of the same kind
  asks first: *Continue it* or *Start another*, which closes the saved one and
  pays it once (a Journey stage ends with no prize). A tap outside closes the question and changes nothing.
- **Ascension:** 3 permanent difficulty levels, opened by reaching phases 3, 4 and 5 in Endless (`ASCENSION_MAX = 3`). The player picks the level on the
  Gods screen (`scripts/ui/ascension_dial.gd`), for Endless only: per level the stack rises 10 % faster and the run pays 10 % more gold.

### 8.2 Daily challenge (creator, 2026-12-21; built on 2026-12-22 and 23, its look waits for the creator)

One event per day, played with **puzzle modifiers**: rules that change how the board behaves.

- **Window:** opens at **noon** and closes at **noon of the next day**, in the **player's local time**. There is always
  one event open.
- **Same for everyone:** same modifier(s), same starting board (seed) and same god for the same event date; the god is
  drawn from the active gods. Shown on the title screen ("Today's god: …").
- **Living title:** the painting of the selected god moves (Ra: river, clouds, heat waves from the sun that also cross the
  menu ribbons; Anubis: moonlit clouds, palm, blue lantern that burns the ribbons' ends) with its own quiet ambience.
  Reduced motion keeps only a weak halo; low quality drops clouds, rings and most of the sand.
- **Goal and stars:** reach **phase 4** (12,000 points) = 1 star, **phase 8** (55,000) = 2 stars, **phase 12** (115,000)
  = 3 stars. **Each star has its own achievement.**
- **Attempts:** **3 per event, +1 for each rewarded ad watched.** The best number of stars counts.
- **Pause and resume:** the player can leave and come back later, as long as the event is still open.
- **Modifiers per event:** drawn every day: 1, 2 or 3, with 1 the most common (**60 / 30 / 10 %**, delegated by the creator on
  2026-12-22). An event never has the same modifier as the event before it. Never together: 1 with 5, 13 with 14, 8 with 9,
  **5 with 12**, **6 with 19**, and at most one of 4, 12 and 15 when 3 is on.
- **The rules are told before the run:** on the screen of the event, over the 3-2-1 of the start, and in the pause.
- **What "the same for everyone" covers:** the starting board, the n-th row that rises (its blocks, coin and radiant block), the
  n-th wave of each kind of negative block, what the n-th coin block pays, the n-th curse of the boss, and the luck of each modifier.
- **A run belongs to the event it was started for**, even if noon passes while it loads or is played. After noon it can be
  finished, but not started over.
- **Boss day (creator, 2026-12-22):** **once a week** the event is a boss fight (§8.4) with the modifiers on. The fight is
  the whole event: the player goes straight to it and beating the boss completes it. It is the event that opens on
  **Saturday**. **Points: 6,000 / 7,000 / 8,000** with 1 / 2 / 3 modifiers (delegated by the creator on 2026-12-22; it was 4,000 + 2,000
  per modifier). **Stars by time:** winning gives 1; 3 stars within 3:30 / 4:00 / 4:30, 2 within 1.5 times that. Window, attempts,
  achievements per star and pause are the ones above. The coin blocks of the fight pay gold, as in a Journey stage.
- **No impossible fight (creator, 2026-12-22):** a boss day never draws a modifier, or a combination of modifiers, that makes
  the fight impossible. The curses of the boss count: they add up with the modifiers on the same board. Each set is
  checked with `tools/sim_boss_modifiers.py` (real board and curses, a bot plays) before it can be drawn.
  Measured on 2026-12-23 (a move every 1.2 s, 6 fights per set): the heaviest pairs win 100 % at 7,000 points; of the ten
  heaviest sets of three, nine win 100 % at 8,000 and the worst (4 + 5 + 12) wins 66 %. Blocked in a fight: 7, which does
  nothing there, and 13 or 14 without 4 or 9, which would have no red mummy to speed up.
- Otherwise the rules of Endless; separate best score (`Save.best_daily`), daily played count and daily streak
  (consecutive days; 12 achievement tiers each for streak and daily runs played).
- No "continue" ad and no "double gold" ad in the event; its phases do not open the free god.
- **Code:** `scripts/modes/daily_event.gd` (calendar and draw), `daily_book.gd` (attempts, stars, saved run), `event_run.gd` (the run),
  `modifiers.gd` with `scripts/fx/modifier_fx.gd`, `scripts/ui/event_screen.gd`. Tests: `test_daily_event.gd`, `test_modifiers.gd`.

**Modifiers (the creator's list):**

| # | Modifier |
|---|---|
| 1 | Once every 10 seconds, a random block becomes metal. |
| 2 | After every match, all blocks change type (except special, interaction and negative blocks) when the timer of consecutive combos ends (the sequence window, §4.1). |
| 3 | The player's spells are drawn from the spells of every playable character (Ra, Anubis and Set: 12) at the start of each phase. |
| 4 | Casting a spell turns 5 blocks into other random blocks (any kind). |
| 5 | Once every 20 seconds, a whole row becomes metal **for 15 seconds**, then each living block restores its previous state. |
| 6 | Matches have a 30 % chance to raise the stack. |
| 7 | The chance and the number of negative blocks falling from the sky are doubled. |
| 8 | Matches have a 30 % chance to turn a random block into an Anubis mummy (the walking mummy). |
| 9 | Matches have a 30 % chance to turn a random block into a red mummy. |
| 10 | The player can also move blocks diagonally. |
| 11 | The player can also move blocks up. |
| 12 | Casting a spell turns every block of a random row into metal or sand. |
| 13 | Red mummies move 2 times faster. |
| 14 | Red mummies move 4 times faster. |
| 15 | Casting a spell turns a random block into a universal block (wildcard). |
| 19 | **Halted Stack:** the stack never rises automatically, but the player loses if they fail to reach a sequence of `X` or more within `T` seconds (`X = min(10, 1 + phase)`, `T = max(5, 21 - phase)`, shown on a torn-paper HUD B plaque at the top of the board; reaching `≥ X` resets `T`). |

**Asked for by the creator on 2026-12-25, not built yet** (the numbers follow the list above; open points in §13):

| # | Modifier |
|---|---|
| 16 | The player gets 50 % more gold for completing this challenge, which means earning its **first star** (12,000 points): the profile gold, the one spent at the Altar. The run goes on until the player loses, as always. |
| 17 | The run starts as if the Gold Block card (§13) were already held, with 20 points added to its base chance (20 % per row becomes 40 %); each tap on a Gold Block has a 50 % chance to raise the stack one row. |
| 18 | Once every 10 seconds, the next match the player makes blows up the whole row, every block in it, and the row scores. A vertical match blows up only its middle row; with 4 blocks, the upper of the two middle rows. |

How they work (the points the table leaves open):

- **Warning:** the blocks of 1, 4, 5 and 12 tremble and heat up for 0.6 s before they change. A match in that time saves them.
- **Material:** the new block keeps its symbol (1, 5 and 12). 12 draws one material for the whole row, special blocks too.
- **Last move:** 1, 4, 5, 9 and 12 never take the last move the player has.
- **2:** no line is born ready, and there is always a move.
- **3:** four spells, never two that charge with the same symbol; each slot keeps its charge and level.
- **6:** never raises a stack that would reach the top. **7:** waves twice as often, with twice the blocks, up to one per column.
- **11:** up and down. **15:** never a block that would close a line by itself.

About 5 more modifiers are proposed to the creator in conversation; they enter this table only when approved.

### 8.3 Journey

> **Closed for now, "coming soon" (creator, 2026-12-31):** Endless and the Daily Run are the main modes. `Data.JOURNEY_OPEN = false`: on the title Endless is the main ribbon and the
> Journey the last one, dimmed; its 24 achievements are hidden (one already earned stays), the weekly mission "Win Journey stages" gives its place to another, and a suspended
> stage waits on the disk. The rules below stay in the code for its return.

- **Trials are boss fights (creator, 2026-12-21):** the Trial that closes each region is a boss fight (§8.4) instead of
  "survive N seconds" (`Journey.boss_trials`, on).
- **Design (creator, 2026-12-20): the Journey covers Ra, Anubis and the Duat only** — **9 stages**:
  **Horizon of Ra** (3 stages + 1 Trial), **Necropolis of Anubis** (3 stages + 1 Trial) and the finale
  **The Duat — Belly of Apep**. Each region opens with its gate; stages are round tablets along a dotted sand
  path; the next stage pulses in lapis, locked ones are dulled.
- **Goals:** score N points, clear N tiles of a symbol, make N chains (x2 or more), beat the boss by
  points (Trials, §8.4), survive N seconds while stones fall (finale). The finale uses every mechanic.
- **Stars (1–3):** timed goals and boss fights — 3 stars within par, 2 within 1.5× par, else 1; survive goals — 1 star for
  surviving, 2 for cracking the target scales, 3 for twice that. The best stars per stage are saved.
- **Rewards:** gold per win (`10·stars + 10·stage index + 40 if first clear + coin blocks' coins`); the first
  clear of a region's Trial frees the next god (in the intended 3-region Journey: Ra's Trial frees Anubis).
  Losing a stage keeps recorded stars and offers retry/menu and the one ad continue.
- The stones of a stage use the stage's own interval/count; sand, mummy and seal waves follow the stage phase.
- **Stage table (creator, 2026-12-21)** — implemented in `scripts/journey.gd`:

  | Stage | Goal | Par | Level (= run phase) | Stones |
  |---|---|---|---|---|
  | Ra 1 | 1,500 points | 90 s | 1 | no |
  | Ra 2 | 15 Sun tiles | 100 s | 1 | no |
  | Ra 3 | 3 chains (x2 or more) | 120 s | 2 | no |
  | Ra Trial | **boss: Anubis, 4,000 points** | 150 s | 2 | no |
  | Anubis 1 | 2,200 points | 90 s | 2 | no |
  | Anubis 2 | 18 Pyramid tiles | 100 s | 2 | no |
  | Anubis 3 | 3 chains | 120 s | 3 | no |
  | Anubis Trial | **boss: Ra, 6,000 points** | 225 s | 3 | no |
  | Duat — Belly of Apep | survive 150 s; stars: crack 16 / 32 stones | — | 10 | every 9 s |

- **Unlocks:** Ra's Trial frees Anubis; **Anubis's Trial (1 star) opens the Duat**; each stage opens when the
  previous one has at least 1 star. The Duat has no fixed god: **the player picks Ra or Anubis on entering**
  (`scripts/ui/duat_choice.gd`).
- **Rewards:** gold per win uses the stage index **1–4 per region** (Duat = 1).
- **Saves from the 33-stage map (creator, 2026-12-21):** the save version is 3; loading an older save **zeroes the
  Journey stars**, **recalculates the Journey achievements** (gold already paid is kept) and god unlocks are
  re-earned only by the new rules (Ra's Trial, or phase 3 in Endless).
- **Journey achievements:** stars per region (Ra 6 tiers 2–12, Anubis 6 tiers 2–12, **Duat 3 tiers 1–3**) = 15
  and stages cleared 1–9 = 9.

### 8.4 Boss fights (creator, 2026-12-21)

The boss is **another playable character** fighting the player over the same board: the player clears blocks to score,
the boss curses the board.

- **Where:** the Trials of the Journey (Ra's Trial: the player is Ra, the boss is **Anubis**; Anubis's Trial: the player
  is Anubis, the boss is **Ra**; Set's rival is meant to be **Horus**), Endless every 10 phases, where the boss is **always drawn at random**
  (creator, 2026-12-24) among Anubis, Ra and Set, never the player's own god, after the shop (§8.1), and the weekly boss day of the daily
  challenge, with modifiers (§8.2).
- **Winning:** reach the points of the fight. Journey: **4,000 points, +2,000 per difficulty level**, the level being
  the order of the boss in the Journey (Ra's Trial 4,000, Anubis's Trial 6,000, the next boss 8,000). Endless: the
  15,000 points of the boss phase.
- **Losing:** only by the stack reaching the top, as in the rest of the game. No time limit.
- **Stars (Journey):** by time (§8.3).
- **No waves:** the normal negative-block waves do not fall during a fight, only the boss's curses.
- **Curses:** once every **8 s** (it was 10; creator, 2026-12-22) the boss casts one of its curses: a random one, **never the same twice in a row**.

**Curses of Anubis:**

| # | Curse |
|---|---|
| 1 | Burns 2 random blocks; after 2 s they become metal. Matching a burning block before that saves it (it clears normally). |
| 2 | Wraps a row in linen for 4 s: the player cannot move or tap its blocks. The blocks still match, for example in a vertical line. |
| 3 | The player's next match makes as many red mummies fall from the sky as the blocks it destroyed. |
| 4 | 2 **blue mummies on fire** fall from the sky. They move 2 times faster than normal red mummies and are destroyed like them (5 taps, a match next to them, or a spell). |

**Curses of Ra:** four are in the code (`zenith`, `sunrise`, `eye`, `falcon`: rules in `scripts/board.gd`, look in
`scripts/fx/ra_curses.gd`), so the fight against Ra can be played, also on the boss day.

**Curses of Set (creator, 2026-12-24; in the game since 2026-12-25, answers in decisions §44):** `drumbeat`, `signal`, `mallet` and `order`: rules in
`scripts/board.gd`, look in `scripts/fx/set_curses_fx.gd` and `scripts/fx/set_barrel_fx.gd` (the drum). When he falls, the drum heads of the order and the
mallet leave with him; what a block gained or lost stays on it. Everything of his is made ready while an Endless run loads, so his entrance stops nothing.

| # | Curse |
|---|---|
| 1 | A block becomes a drum that beats 3 times, once every 4 s. Each beat weakens the blocks around it: 15 % fewer points in a match, adding up. They look more cracked with each beat ("around": its 8 neighbours). A tap tears the drum and stops the beats left. |
| 2 | 3 blocks send out a signal, one after another. Each one the player does not tap within 3 s becomes a stone (§4.3). |
| 3 | A drum mallet strikes the bottom block of a column and that column alone rises twice. It always goes for the lowest column, at random when several are equally low. |
| 4 | 3 blocks light up in an order. Tapped in the same order, they give 200 extra points in a match; in the wrong order they are weakened: 15 % fewer points. The player has 6 s; when they end with no wrong tap, the blocks go back to normal. |

**Curses of Horus (creator, 2026-12-25; rules implemented, no combat VFX yet — kept out of the random Endless boss pool via `BossFight.LIVE_BOSSES` until his combat VFX are built):** `cross_bar`, `string_yank`, `set_doll` and `snare_string` (`decisions.md` §51).

| # | Curse |
|---|---|
| 1 | **Crossbar:** ties 2 distant blocks for 5 s; moving one moves the other along the same direction. Matching either cuts the string. |
| 2 | **String Yank:** suspends 2 pairs of non-negative blocks for 2 s; if neither block in a pair is matched before time runs out, swaps the pair remotely without closing a match. |
| 3 | **Set Doll:** descends hung by 3 strings on 1 non-negative block (blocking drag). Every 3 s it shuffles the symbols of its 4 orthogonal plain neighbours without closing a match. 3 taps cut the strings (1 per tap), or an orthogonal match drops it at once. |
| 4 | **Snare String:** stretches 1 string between 2 aligned non-negative ends spanning 2–3 plain blocks for 4 s. If time expires, the blocks in between turn into stones (`scale`). Matching either end before 4 s cuts the string, saves the blocks and awards +200 points. |

**Curses of Sobek (the creator's own kit, 2026-12-25; rules, look and sound in the game since 2027-01-01, in the random Endless draw; look of the four approved by the creator on 2027-01-01; `scripts/fx/sobek_fx.gd`, `scripts/fx/sobek_sounds.gd`):** `tide_trade`, `riptide`, `ambush` and `underwater` (`decisions.md` §53).

| # | Curse |
|---|---|
| 1 | **Tide Trade:** a tide throws 2 random negative blocks (stone, red mummy, sand, seal or metal) to the top of the board and takes 2 random blocks away, preferring 2 equal blocks together that a third would match. |
| 2 | **Riptide:** a tide runs through a row and shuffles all its blocks; by luck that can close a match. It comes twice as often as each of the others (4 curses in 10), and like any curse never twice in a row. |
| 3 | **Ambush:** a crocodile appears at one of the pillars and marks the special blocks (§4.2; coins, gold and those made by the player's spells included). 2 s later it jumps and devours all of them. |
| 4 | **Underwater:** water covers the bottom 3 rows for 8 s; under it, a swap takes 1 s more. |

**Curses of Khepri (creator, 2026-12-31; planned only, nothing in the code):** `decisions.md` §72. Working names, first numbers.

| # | Curse |
|---|---|
| 1 | **Khepri on the board:** a small 3D beetle with Khepri's red scarf and yellow eyes runs over the blocks without end and undoes the player's swaps, the latest first; a swap that closed a match stays. With none to undo it pushes any block sideways. Running tires it (about 14 cells, then it rests 3 s), so swaps far apart make it easy to tap. A tap stuns it for 2.5 s, on its back; dragged back like a slingshot and let go, it flies off the board. Too late, and it gets up rested. While it is there the 8 s clock stands still and the boss casts nothing. |
| 2 | **Hungry Sun:** a dark sun falls and swells for 6 s. If it goes off, it drains 25 % of the charge of each spell and harms no block. A match next to it puts it out. |
| 3 | **Blind Swarm:** a diagonal shakes for 1.5 s, then insects hide the symbol and colour of its blocks (up to 6) for 5 s. A covered block neither matches nor can be moved until a tap clears its insects (creator, 2026-12-31; before, it could). |
| 4 | **Boss's Carapace:** a shell covers his portrait: the next 3 matches score nothing and only crack it. A match of 4 cracks it twice, one of 5 or more breaks it. |

**Icons (HUD).** The two portraits face each other, player against boss, **lower than in a normal run and far from each
other, but no wider than the space between the score and goal cards, so that no icon covers them** (creator, 2026-12-22):
centres at x 258 and 428, y 174, on the 720-wide layout. They react to the fight:

| Moment | Player's icon | Boss's icon |
|---|---|---|
| The player makes more than 3 consecutive matches (sequence of 4 or more, §4.1) | advantage | **danger** |
| The player's icon is in danger | danger | **advantage** |
| The boss casts a curse | — | **magic, for 1.5 s** |
| The score reaches **90 %** of the points of the fight | — | **danger, and it starts to shake** |

**Timer of the next curse (creator, 2026-12-22):** a stamp on the top outer corner of the boss's portrait
(creator, 2026-12-25; it was at the bottom one) counts the seconds, 8 to 1, inside a
ring that empties clockwise with them. In the last 3 s the digits turn gold and the stamp beats once per second.
When the boss casts, the ring winds up and the count starts over. It never tells which curse comes. Approved by the creator (2026-12-22).

**Comets of the blue mummies (creator's pick, 2026-12-22):** curse 4 leaves the boss's hands as two comets of blue fire, over
the HUD. The columns are drawn when they leave: each comet bursts in the well over its column and the mummy comes out of the
burst, so the player sees where it will land. The screen stays dim until then, and the banner opens with the bursts,
behind their fire (`scripts/fx/blue_comets.gd`). A jet of flame is heard as they leave (`anubis_comet_throw`).

**Voice (creator, 2026-12-22):** the boss casts every curse with the voice its god has from a sequence of 4 on (§11): Anubis
howls, one of his two howls at random. It plays over the sound of the curse, at the level of that god's own voice channel,
and never cuts the voice of the player's god.

**Notices that come together (creator, 2026-12-22, also in a normal run):** a callout (CHAIN, SEQUENCE, COMBO, a drawing
grade) opens just below a banner that is on the screen; if the callout was there first, it slides down to that place.

**Defeat scene:** in the middle of the screen the player's portrait, on its magic icon, collides with the boss's
portrait on its defeat icon and blows it into many pieces; then the victory of the fight is given.

**Feel:** the boss slams into the HUD at the start; each curse flies from its portrait to the board and lands with
hit-stop, shake and haptics; each match of the player flies back and knocks the boss's portrait, harder with more points.
Everything is scaled by the Settings (screen shake, flash mode, reduce motion).

**Music (creator, 2026-12-28; in the game):** each boss brings its own theme: `assets/audio/themes/boss_ra.mp3`, `boss_anubis.mp3`, `boss_set.mp3`. It takes over from the two
beds in 0.8 s when the fight starts, loops, and gives way to them when the boss falls. It has its own slider ("Boss fight music"). `boss_isis.mp3` is wired and waits for Isis to be a boss;
`boss_khepri.mp3` is kept for a future character (creator: "Guardar para depois"). Rules: `scripts/boss_music.gd`; test `test_boss_music`; [decisions.md §63](decisions.md).

**The board starts over (creator, 2026-12-28; in the game):** when a fight starts in Endless the stack is replaced by a new one, as at the start of a run; score, cards, coins and spell charge
stay. After the win Endless goes on with the stack left from the fight. A cutscene hides the change: two torn posters, the boss above and the player below, close over the board and part
again (4.35 s, `scripts/ui/boss_intro.gd`). A tap skips it. Then the 3-2-1. It also opens the Trials and the boss day, where the board is already new and stays. A resumed fight has no cutscene.
**Notice (creator, 2026-12-28: "opção C"):** 5 s before a new fight in Endless (every 10 phases and the Death Mask) a ribbon on the beam says who comes, five lamps go out, one per drum, and each
drum sends a wave of light down the stones. The player goes on playing, but the stack does not rise, SUBIR included, and the block waves wait. The clock stops in a pause or a card choice. At 5 s
the hand is let go and the cutscene opens as soon as the stones are at rest. The rival is drawn once and saved. Not in the Trials, the boss day or a resumed fight. `scripts/ui/boss_notice.gd`.

**State:** both fights, against Anubis and against Ra, are in the game and **on**: Trials of the Journey, Endless every 10 phases and the boss day
(`scripts/boss_fight.gd`, `scripts/fx/boss_fx.gd`, `scripts/fx/ra_curses.gd`, `scripts/ui/boss_defeat.gd`, curse rules in `scripts/board.gd`; test
`tests/test_boss_fight.gd`). `-- --boss` on the command line opens a fight directly.

### 8.5 Daily and weekly missions (creator, 2026-12-23)

- **Daily:** three missions, renewed at local midnight, counted in Endless only; 150–200, 210–250 or 260–300 gold by difficulty.
- **Weekly:** eight missions from Sunday 00:00 to the next Sunday 00:00, counted in every mode; together they pay 1,000 + (1 to 5) × 100 gold, split by
  weight. Points and "complete 9 daily missions" are always there; the other six are drawn. Goals ask about two hours of ordinary play.
- **Same for everyone:** missions, goals and rewards come from the date. Progress is kept per period in `Save.missions`; moving the clock pays nothing twice.
- **Collecting:** a touch on the plaque; the lotus seal stamps the row and the gold flies to the purse. Finished and uncollected missions are paid at the
  turn of the day or week, with a notice.
- **Where:** a green flag under the gold on the title, with the count of rewards waiting; the board is a papyrus mural, day and night (the game's half moon).
- **First steps (creator, 2026-12-31):** ten missions for new players, once in a lifetime, 1,000 gold each (10,000 in all), open from the start and with no deadline:
  Sequence ×6; unlock Anubis; phase 6 in Endless; 1,000 matches; 20 mummies; chain ×4; 12 perfect drawings; 3 stars in the Daily Run; 800 spells; 50 mummies.
  Half of them should be done after some 3 hours and all after some 6. Progress comes from the lifetime profile, so what was already done counts; only the claims are saved
  (`Save.missions.first`). They have their own ribbon on the title and their own board, both in lapis blue (creator, 2026-12-31); the ribbon leaves once the ten are collected.
- Rules in `scripts/modes/missions.gd`, look in `scripts/ui/missions_*.gd`.

### 8.6 Livestream (auto-play; creator, 2026-12-25)

The game plays by itself on a TikTok live and the gifts of the viewers drop help or chaos on the board. Desktop only, off unless the game is opened with
one of the arguments below; a player never sees it.

- **Open:** `-- --live` (auto-play, keys `1` to `6` simulate the gifts), `-- --autoplay` (auto-play only), `--live-ws=ws://127.0.0.1:8765` and
  `--live-token=...` (real gifts, through `tools/tiktok_bridge/`, see its README). In the menu, tap **Endless**; from there on nobody touches it.
- **The bot** (`scripts/live/live_bot.gd`): makes matches, taps seals, stones and mummies, casts every spell of the god that is ready, picks **one card at
  random** in the spell and relic choices, buys **what the coins can pay** in the Feira do Nilo and leaves, answers the Living Ink, the Ankh and the rhythm,
  declines the continue by ad and, at the end, starts the next run with **the next god in turn** (`Data.ACTIVE_GOD_IDS`: Ra, Anubis, Set).
- **Nothing is saved:** in these modes `Save.read_only` stops every write of the profile, the saved run and the settings. A run the player had saved stays as it was.
- **Gifts** (`data/live_gifts.json`): each gift goes to one of 6 effects (Radiant +1, Sand +1, Light Burst +1, Mummy +1, Radiant +2, Stone +2).
- **Record of the live:** `user://live_telemetry.csv`, one line per move, card, spell and gift.

## 9. Meta and progression

- **Gold** (`Save.coins`, single currency): earned in runs, Journey wins, achievements; starting balance 80.
  Spent at the **Altar of Thoth**.
- **Altar of Thoth:** shows every normal relic, all open, coloured by rarity (tapping one tells what it does), and sells screen transitions, ground bases and pillars. The
  40-gold draw that unlocked relics left the game (creator, 2026-12-26). Never bought with real money.
- **Shop coins** (`Save.shop_coins`): earned from coin blocks in free runs; used at the **Feira do Nilo**.
- **Feira do Nilo (official Endless shop; opens inside the run every 5 phases, §8.1):** 11 shop-exclusive cards in three
  colours — orange **Forja** (combat/stones/gold), green **Nilo** (special blocks/harvest), purple **Arcano**
  (time/spells): Obsidian Chisel, Rainbow, Eclipse, Spell Vessel, Living Ink, Nile Offering, Blessing of Ra,
  Radiant Heart, Echo of Isis, Blacksmith's Blow, Spell Level. Prices in shop coins (70–160; Spell Level 115 per
  level); reroll costs 40, and one draw per visit is free for a rewarded ad. Screen in `scripts/ui/shop_ui.gd` + `shop_feira_fx.gd`, visit in
  `scripts/modes/shop_visit.gd`, effects of the cards on the run in `scripts/modes/shop_effects.gd`.
- **Achievements:** **926 implemented** (936 until the 10 of spinning the Altar left; creator, 2026-12-26), 782 of them within reach today: the 144 of
  the three gods not playable yet stay out of the list. Data-driven families × tiers with gold rewards
  (10 + 5·tier), filters (All / Unlocked / Locked / per god / per mode), progress bar, announced in play on the right pillar, each pillar in its own way (`scripts/ui/wall_carving.gd`); while Apep is on the screen the plate waits, and it leaves faster when she comes back
  (max 2 on screen) and gold ribbons in the results panel. Families: best score per mode × god (12 tiers),
  total score (24), chain per god (8), combo per god (6), tiles cleared per symbol (12), Journey stars per
  region (6), Journey stages (33), stones cracked (16), relics distinct (10) / picked (16), phases reached
  per god (10), daily streak (12) / daily runs (12), runs played (20), gold earned (20),
  ascension levels (3 × 4). Full table in [settings-and-app-basics.md](settings-and-app-basics.md) §5.
- **First lesson** (`scripts/modes/tutorial.gd`): opens at the first Play of a new player and again from Settings. Six steps on a board that cannot be
  lost: match, chain, raise, sequence, spell and red mummy.
- **Scribe's archive** (`scripts/ui/archive.gd`, behind Achievements on the title): Achievements, **Codex** (gods, spells, relics, blocks, enemies) and
  **Statistics** with the last 10 runs.

## 10. Monetization (ethical)

- **Only rewarded, optional ads.** No forced ads, no energy timers, no paid loot boxes, no purchasable power.
- **Implemented today (simulated ad in `scripts/ads.gd`):** **continue once per run** after losing (clears the
  top 4 rows, freezes the rise 3 s, resumes; also offered on lost Journey stages); **double the end-of-run gold** in Endless; **one free draw** per visit to
  the Feira do Nilo; **+1 attempt** at the daily challenge (§8.2).
- The real SDK + consent flow (UMP), age gate and privacy placeholders arrive with the Android/iOS export.

- **Khepri expansion (creator, 2026-12-31; planned only, `decisions.md` §72, except the purchase gift: `Save.grant_expansion()` gives 1 of each modifier coin and 1000 gold once per profile, and no store calls it yet):** 10 dollars for Khepri as a playable god, his pillar, his sand, one extra daily challenge and 10 new cards.
  - **Without paying:** Khepri for 20,000 gold, his pillar for 10,000 and his sand for 10,000. Anyone can also play him free when a daily challenge draws him.
  - **Only in the purchase:** the extra daily challenge and the 10 cards.
  - **The 10 cards are different, not stronger** (creator, 2026-12-31), so "no purchasable power" above still holds: same strength as the normal cards of their rarity. All 10 have their rules; the names are open (`decisions.md` §72).

## 11. Sound

- **Buses:** Master (with a hard limiter at −0.8 dB) / Music / SFX; volumes in Settings; "Mute all".
- **Music of a run (creator, 2026-12-28; sound and day/night change approved):** songs drawn at random, and the music makes day and night.
  - **Day pool:** Nile Waters, Nile Mirage, Submerged Trial and the old calm bed (`assets/audio/duat/music_calm.wav`, 7 turns = 160 s).
    **Night pool:** Nile Waters night, Nile Nightfall, Submerged Trial. The song that has just played is never drawn again right away.
    **Added 2026-12-30 (creator), 15 songs.** Both pools: Ancient Reed, Bamboo Grove, Cosmic Phantasmagoria, Hallucinogenic Nile, Layali El Hawa,
    Nile Underworld, Pharaoh's Cadence, Pharaonic Fury, Primal Rite, Rainforest Rites, Ritual Chamber, Sands of Strife, Tropic Trance. Night only:
    Cosmic Phantasmagoria night, Nile Underworld night. Today: 17 songs in the day pool, 18 in the night pool.
  - 3 s after a day song ends, a night song starts and the sky turns to night with it (2.5 s); 3 s after the night song ends, the sky dawns
    with another day song. The phase no longer moves the sky.
  - **Tall tower:** the song plays 1.35x faster at the same pitch (a second, stretched file: `*_fast`) and 4 dB lower under the heartbeat.
    There is no tension layer any more.
  - **Boss fight:** the boss theme takes over and the sky stays; after it, another song of the same period. A continued run comes back in the
    period it was saved in, with a new song.
  - Files in `assets/audio/ambience`, rules in `scripts/run_music.gd`, −9 dB, sliders "Run music" and "Calm music";
    `test_run_music` and the scene `musica_dia_noite`; decisions.md [§64 and §70](decisions.md).
- **Character-selection themes (Gods screen, creator 2026-12-20):** Ra, Anubis and Set play their themes
  (`assets/audio/themes/theme_ra.mp3` 1:17 / `theme_anubis.mp3` 1:21 / `theme_set.mp3` 1:20; pack files unmodified, 192 kbps stereo
  48 kHz, loudness-matched at −11.3 to −11.7 LUFS) while highlighted on the Gods screen. Switching the highlighted
  god crossfades the old theme into the new one in 0.4 s; a god without a theme (Isis and Sobek — planned for
  when they become playable, MP3s not shipped; Horus has none) fades to silence. Each theme plays once on the Music bus (pitch 1.0,
  Music volume slider, no extra dB offset) and stays silent when it ends until the highlighted god changes.
  Going back or confirming the god fades the theme out. Implementation: `scripts/menu.gd` (`THEMES`,
  `THEME_CROSSFADE`, `_sync_theme`, two-player crossfade).
- **SFX:** 137 WAVs in `assets/audio/duat` (music beds, board, coins, spells, negatives, banners, results, choices, stone/mummy tap fractures and chisel hits) + 9
  UI sounds (`assets/audio/ui`) + 9 shop sounds (`assets/audio/shop`); stone match notes climb an 8-entry ladder
  (`LADDER = [0, 2, 4, 5, 7, 9, 10, 11]` → `note_00` … `note_11`); SFX with pitch variation and round-robin
  voice stealing.
- **Character voices (chain ≥ 4):** Ra — "Ancestral Falcon" (1 WAV); Anubis — "Uivo do Lobo" + "Uivo do
  Guardião" (50/50 per play, ≤ 0.8 s, dedicated player, never overlaps itself); Set — "Hehe!" (1 WAV, 0.35 s). A boss also casts with it (§8.4).
- **Anubis spell audio kits:** Mummy Path (kit C "Sopro do Duat"), Linen Bindings (kit B "Tranca do
  Sarcófago", with a 2.0 s loop bed), Ankh of Return (kit A "Pulso do Ankh"), Duat Flames (kit A "Brasa Azul",
  with a 2.0 s loop bed). Sand block: option B "Ampulheta". Seal block: option A "Barro Seco" (tap/break/wave).
  Ink block: kit A "Tinta Líquida" (wave/charge/paint/clear). Metal block: kit B "Prensa de Ferro" (wave/crush).
  Stone & mummy tap/break: option C "Percussão de Rocha e Tambor Oco" (rock/mummy tap + hi + break, blue-mummy flame break, plus chisel impact strike).
- **Set audio kit (creator, 2026-12-25):** kit B "Trovão do Deserto", 29 WAVs in `assets/audio/set` for his spells and his curses. The boss's drum and
  mallet begin to sound 0.36 s and 0.24 s before their blow, so that the blow is heard when it is seen.
- **Advanced sound options:** one 0–100 % slider per in-game channel (`SoundMix.GROUPS`, stored as `snd_<id>`
  in Settings) plus one per character voice, with a search field; Master/Music/SFX/Mute still apply on top.
- **Credits and licenses:** [audio-credits.md](audio-credits.md).

## 12. Settings, accessibility and app basics

Full specification in [settings-and-app-basics.md](settings-and-app-basics.md). Summary of what exists:

- **Audio:** Master / Music / SFX sliders, Mute all, keep other apps' music (placeholder), Advanced sound
  options.
- **Gameplay & accessibility:** screen shake 0–100 %, reduce motion (auto/on/off), flash mode
  (normal/reduced/off), visual filter picker (Standard / Ink & Papyrus, unlocked at chain x15), haptics (off by default),
  colour-blind-safe palette, text size (Normal / Large / Extra large), night mode colour (Purple / Blue / Brown).
- **Night mode** (creator, 2026-12-23): the half moon beside the back arrow of the paper screens; off by default, purple is the base
  colour. The title, the Duat, the Journey map and the screens inside a run do not change (`scripts/ui/night.gd`).
- **Performance:** 30/60 FPS, battery saver (30 FPS), keep screen awake during a run.
- **Graphics:** quality presets low/medium/high/custom, render scale 70/85/100 %, shadows, antialiasing, glow,
  ambient FX, model detail, pillar style (rock/papiro/pilone/djed), map style (deserto/nilo/piramide/vila/
  templo/oasis), animated relic badges.
- **Language:** system default / English / Português (Brasil), applied immediately; automatic on first launch.
- **Notifications:** daily run reminder (placeholder until export).
- **Privacy & data:** personalized ads toggle, privacy policy / terms links, backup progress (export save to
  a file) / restore, cloud save placeholder, reset progress, delete all local data.
- **Support:** replay tutorial, rate, contact, restore purchases
  (none), credits & licenses, version.
- **App lifecycle:** portrait lock; safe areas; on tall screens (20:9) the board sits in the middle of the extra
  height at the same block size and the scenery reaches the edges; back button pauses a run (in the pause: out of a page, then back to the run) /
  goes back a screen / asks "Quit Egistone?"; focus loss pauses the run and autosaves; atomic saves with a previous copy kept as `.bak`
  and read back when the file is missing or corrupted (`save.json`, `settings.cfg`, `run.json`, `run_stage.json`).

## 13. Pending implementation

Only what is **not in the game yet**, or waits for the creator. Checked against the code on 2026-12-24. Whatever gets done leaves this list in
the same delivery (rule at the top).

**Not built**

- **Reward ribbons, the 15 new cards and the Altar with every relic open** (§7, §9): in the game; the creator has not judged how they look there (the ribbons were approved as a prototype). **Boss fight: new board and cutscene** (§8.4): in the game, the creator has not judged how it looks there. **Notice 5 s before a boss** (§8.4): in the game (option C, approved as a prototype), the creator has not judged how it looks there. Same for the notice on the pile before the ribbon (§7; look, sound D and dark approved as prototypes, faster flight asked for on 2026-12-28).
1. **Set** (§3, §6.2, §6.3): **missing 4 loading palettes** (`inks.gd`), **own pause colours** (`pause_base.gd`/`pause_ink.gd`), **own 3D pillar** (`GOD_PILLARS`), and his **Journey unlock** (campaign not defined yet; creator, 2026-12-25: "ignore por ora"). He was made playable before these by the creator's order (2026-12-25, `decisions.md` §55): the title shows Ra's painting and the loadings Ra's colours. His spells, curses, combat VFX, 29 SFX WAVs, `theme_set.mp3`, `boss_set.mp3`, voice `Set-Hehe.wav`, poster ribbon and `HUDB_GODS["set"]` are already in the game. Every character is finished before the campaign is reworked (creator, 2026-12-25).
2. **Gods:** Isis and Sobek have art and appear in the gallery, but have no **title screen art**, reactions, theme music, spell/curse SFX, own pillar or voice and cannot be played. Isis's boss fight theme is already in the project; Sobek's is missing. Sobek has his HUD portrait as a boss and his 4 curses with combat VFX and sounds (§8.4), and is in the random Endless boss pool since 2027-01-01; his opening poster borrows Ra's colours, and his curses have no announcement; of his spells only High Tide has look and sound, the other 3 have only rules (§6.2). Isis has no HUD portrait; Isis has no spells and waits for the creator's idea. Horus has his 4 spells, 4 curses, loading palettes, UI/pause/poster colours, night cutouts, approved standardized icons and 4 Spell Vessel stones implemented (2026-12-25, §3, §6.2, §8.4), without **title screen art**, combat VFX, theme music, boss fight music theme, voice, spell/curse SFX, own pillar or unlock yet; he stays out of `ACTIVE_GOD_IDS` and the random Endless boss pool (`LIVE_BOSSES`) until then. The 192 achievements of the four non-playable gods stay out of the list until each can be played.
3. **Loading palettes:** Set, Isis and Sobek have their colours read from the art (§3), but which one goes to sky, sand, line or star is the
   creator's call (mandatory per §6.3). Horus's palette is in `scripts/transitions/inks.gd` (item 10 below).
   The boss fight themes of Ra, Anubis and Set are in the game (2026-12-28, §8.4).
4. **Horus's advantage reaction art:** main icon swap is done (`vantagem-v6.png`); `reactions/horus_vantagem.png` still duplicates it until the creator supplies a new advantage reaction art (§6.2).
5. **For the mobile export (§14):** real ad SDK (ads are simulated), consent and age gate, daily reminder and cloud save. "Keep other apps' music" and
   "Daily run reminder" are switches in Settings with no effect yet; the store, contact, privacy and terms links are example addresses.

**Decided by the creator on 2026-12-25, only written down for now ("só deixe tudo registrado no gdd por ora")**

- **Gold Block card (legendary):** brings the **Gold Block** into the run; without the card it never appears. With it, each row that rises has a **20 % chance** to bring one. The block is fully interactive (the player moves it like a
  normal block) and **never matches with anything**. **3 taps** destroy it, and **each tap pays 50 to 200**, drawn at random, into the same counter as the coin
  blocks (shop coins in Endless, gold in the Journey). A spell that destroys it pays the taps that were left. It is not the gold stone of §4.2: both stay, with
  clearly different looks. Needs the whole block checklist of `decisions.md` §1, starting with 3 looks in Blender for the creator to pick.
- **Gold gains card:** raises gold gains by **10 % / 20 % / 30 %**, one step per copy.
- **Nub Purse:** the coin block goes from 1 in 15 rows to **13, then 10, then 8**. The code still has 12, 8 and 5 (`COIN_EVERY`), and so does the text of the relic.
- **Gold stone:** has look, rules and Codex page, but no source in a normal run (§4.2). Ask the creator where it comes from.
- **Daily Event modifiers 16, 17 and 18** (§8.2): more gold at the end, Gold Blocks that may raise the stack, and a match that blows up its row. 17 needs the
  Gold Block first. The rules of the three are closed.
- **Open, ask the creator:** whether the Gold Block card
  stacks; names of both cards; rarity of the gold gains card; whether its bonus also counts for coin blocks and Gold Block taps; which looks, sounds and icons.

**Khepri expansion (creator, 2026-12-31), only planned:** kit in §6.2, offer in §10, open points in `decisions.md` §72. The creator judged the prototypes on 2026-12-31 (choices and corrections in §72): Sun Block, wildcards at the bottom, pillar and sand were refused and start again; the rest has a chosen option. His 4 spells and 4 curses are now filmed with their own sounds and approved (phases 1 to 3, `khepri-fase1`, `khepri-fase2` and `khepri-fase3-2026-12-31` in `docs/art-previews`); the cards without a recharge, pillar, sand and Dawn Challenge are still to film. First prototypes: `docs/art-previews/khepri-expansao-2026-12-31/index.html`. The five cards with a recharge (Tempo que Volta, Besouro de Estimação, Alma Emprestada, Chacal, Estilingue) and the place of their icons are filmed with sounds and approved too (phase 4, 2027-01-01).

**In the game, waiting for the creator's judgment**

6. **Daily event** (§8.2): how it looks (`docs/art-previews/evento-diario-2026-12-23/index.html`), and whether this stays: the relic cards come from the
   collection of each player and the Feira do Nilo spends the shop coins they saved, so a player with more of both has an advantage on the same day.
7. **Top of the tower** (§4.1): the id, name, text and icon of the `Shen Ring`. The new places of the xN and of the boss's timer were not yet seen moving in the game
   (`docs/art-previews/aviso-apep-2026-12-24/index.html`).
8. **Pause** (§3): the two screens in the game, with Powers and Settings, which the prototypes did not have
   (`docs/art-previews/pausa-2026-12-24/index.html`).
9. **Horus basic identity** (§3, §6.2): the 4 loading screens, HUD B, Gravura/Tinta pause, night-mode Gods portrait and 4 Spell Vessel stones
    (`docs/art-previews/horus-basico-2026-12-25/`).

10. **Livestream panels** (§8.6): the panels over the game cover the score, the phase and the blocks of the bottom left corner, and the text box speaks in
    coordinates ("Troca em (10,4)"). Needs a new layout chosen by the creator.
11. **Livestream with real gifts** (§8.6): the bridge was tested with a simulated TikTok; it still has to be seen on a live that is on air.
12. **First steps, closed Journey and gods for sale** (§6.1, §8.3, §8.5): title ribbons, board and Gods screen (`docs/art-previews/campanha-em-breve-2026-12-31/index.html`).

## 14. Out of scope for this version

Android/iOS export with real ad SDK, consent, notifications and cloud save; multiplayer; purchases/IAP (the Khepri expansion of §10 is planned and will need it).
Each has a placeholder entry point where applicable so wiring it later does not change the UI.

## 15. Technical notes

- **Engine:** Godot 4.7.2 (`Godot_v4.7.2-stable_win64.exe`), portrait mobile layout designed at 720×1280
  (project window overrides 450×800).
- **Main scripts:** `scripts/main.gd` (screen switching, halftone wipe), `scripts/game_3d.gd` (3D run, HUD B,
  waves, spells, results), `scripts/board.gd` + `scripts/stone_board.gd` (board rules; no 2D drawing code),
  `scripts/data.gd` (symbols, gods, spells, relics, wave curves), `scripts/journey.gd`,
  `scripts/save.gd`, `scripts/settings.gd`, `scripts/achievements.gd`, `scripts/menu.gd`,
  `scripts/locale.gd`, `scripts/sound_mix.gd`, `scripts/spells/spell_controller.gd`, `scripts/fx/*`,
  `scripts/ui/*` (Nilo kit, Stone UI, ShopUi/ShopFeiraFx, intro, results ribbons).
- **Data-driven:** every user-facing string is a key in `locale/strings.csv` (EN + pt_BR); `tests/test_meta.gd`
  fails if a key is missing or a `tr("KEY")` has no row. Every visual effect follows
  [tile-effects-rule.md](tile-effects-rule.md).
- **Tests:** headless suites in `tests/test_*.gd` (`python tools/debug/dbg.py test <name>`) and visual probes
  `tests/probe*.gd` (`dbg.py script res://tests/<probe>.gd --show`), always one game at a time (rule at the top); the delivery checklist and commands are in
  [decisions.md](decisions.md) §1 and §5. Visual deliveries require a real video + stills embedded in a
  review page in `docs/art-previews/` and opened in the Browser; the creator validates the visual.
- **2D purge (2026-12-20):** `scripts/game.gd`, `scripts/sky_item.gd`, `scripts/tile_fx.gd`, the 2D canvas
  drawing in `board.gd`, the 2D-era tests/docs/assets (capture, region backgrounds, Tetris study, old design
  direction), the 4 gods without art, the power/passive/sky-item data and the item/power/secret achievement
  families were deleted. No 2D-version code remains.
