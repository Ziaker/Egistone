# Tetris Attack study and Egistone proposals

Date: 2026-12-17. Research and proposal only: no code, art or audio was changed. **Nothing here is decided.**
Every choice is a separate question in [§8](#8-pending-creator-decisions), referenced as `[D-nn]`.
Names used for modes, stones and cards are **working labels**, not proposed final names.

**Contents:** [1 What was watched](#1-what-was-watched) · [2 Video](#2-video-dissection) · [3 Mechanics](#3-mechanics-reference) ·
[4 Modes](#4-all-modes-of-the-original) · [5 Egistone today](#5-what-egistone-has-today) ·
[6 Mode proposals](#6-mode-proposals-everything-except-vs) · [7 Improvements and new content](#7-improvements-and-new-content) ·
[8 Decisions](#8-pending-creator-decisions) · [9 Sources](#9-sources)

---

## 1. What was watched

All streamed in a browser; nothing was downloaded.

| Video | Used for |
|---|---|
| [Longplay, World-of-Longplays](https://www.youtube.com/watch?v=W-kXJa_5R4Y), 2:30:17 (the one in the brief) | Stage Clear, Puzzle (main and Extra), Vs. story, menus, pacing, sound |
| [Endless, BQuanchi](https://www.youtube.com/watch?v=Le1zgYX7Zpw) | Endless setup, run, game over, results |
| [Time Trial Lv99 Hard](https://www.youtube.com/watch?v=0nboVu7sSdc) | Time Trial setup, clock, end, results |
| [How to Play and How to Improve](https://www.youtube.com/watch?v=YebOUonDddQ) | Both training menus and every submenu, Options, demos |
| [Time Trial and 2 players](https://www.youtube.com/watch?v=OskvuvQ7hds) | 2P setup, 2P Time Trial, 2P Vs., pause |
| [Game over](https://www.youtube.com/watch?v=p_AIK-Qdn1A), [Vs. game over](https://www.youtube.com/watch?v=XQZPBznqOGw), [game over 2](https://www.youtube.com/watch?v=IVoWTlEg7gs), [Time Trial game over](https://www.youtube.com/watch?v=UoqM3COccsk), [Puzzle fail](https://www.youtube.com/watch?v=eZZTkz8LWqY) (Japanese version) | Defeat screens, danger music |
| [TAS, all puzzles](https://www.youtube.com/watch?v=OTG_NJlUD20), 60 fps | Animation timing, sound timing |
| [Endless speedrun](https://www.youtube.com/watch?v=dwz_nWhRtUc) | Cross-check of Endless |
| [Time Trial record, 36,477](https://www.youtube.com/watch?v=GmAedsUUOsw) | Chain bonuses up to x13+ |

Method: the longplay in frames every 10 s plus dense sampling of key passages; animations frame by frame at 1/60 s;
sound captured from the video inside the page and read as spectrograms and loudness curves, on selected passages.
Sound findings describe timing, pitch direction and density; timbre and melody were not judged by ear.

Tags used for facts: **[V]** seen or measured in these videos, **[MW]** Mario Wiki, **[HD]** Hard Drop,
**[TW]** tetris.wiki, **[WP]** Wikipedia, **[PL]** Wikipedia "Puzzle League", **[TAS]** TASVideos, **[SDA]** Speed
Demos Archive, **[GM]** Gamemite, **[VZ]** Vizzed (user-submitted, weakest). Links in [§9](#9-sources).
"Unconfirmed" means no readable source states it.

---

## 2. Video dissection

### 2.1 Timeline

| Time | What happens |
|---|---|
| 0:00–0:20 | Black, then publisher/mascot intro. |
| 0:20–0:36 | Title screen, "push any key". |
| 0:40–2:20 | Idle tutorial hosted by the mascot, with a controller diagram that lights the pressed button. Lessons in order: cursor (0:48), swap with A/B (0:56), dropping panels (1:04), match 3 (1:08), manual raise (1:24), do not hit the top (1:28), combos of 4, 5, 6 up to 10 (1:40–1:56), chains x2 and x3 (2:00–2:12), teaser for an advanced lesson (2:16). |
| 2:24–2:36 | Intro and title again. |
| 2:40 | Main menu: **1 Player Game, 2 Player Game, How to Play, How to Improve, Option**. The mascot comments on the highlighted entry. |
| 2:43–2:58 | 1P submenu: **Endless, Time Trial, Stage Clear, Puzzle, Vs.** |
| 3:01 | Stage Clear: **New Game / Password**. |
| 3:04 | Round select: 6 round cards, each with 5 stage slots. |
| 3:07–3:30 | Round intro: host character gives hints (clear everything above the CLEAR line; do not panic). |
| 3:32–10:10 | **Round 1** (stages 1-1 to 1-5). "READY 3-2-1" before each. "Stage Clear" at 6:50; "Round Clear" with password at 10:00. |
| 10:18–10:36 | Round 2 intro. Hint: the stack stops for a while and a timer character appears; timing is everything. |
| 10:40–17:50 | **Round 2**. |
| 17:57–18:20 | Round 3 intro. Hint about the top row: a chain or combo there stops the stack longer. |
| 18:30–26:35 | **Round 3**; round clear at 26:30. |
| 26:40–27:00 | Round select now shows a **Special Stage** card; boss dialogue. |
| 27:07–29:00 | **Special stage**: boss HP bar, speed level 45, level "???". Cleared at 28:50 when the HP bar empties. |
| 29:17–29:45 | Round 4 intro (points to chains and to "How to Improve"). |
| 29:50–38:00 | **Round 4**. |
| 38:15–38:55 | Round 5 intro (combos; key to beating the boss). |
| 39:00–47:00 | **Round 5**; round clear at 47:00. |
| 47:10–47:30 | Round 6 intro. |
| 47:40–55:20 | **Round 6**; round clear at 55:20. |
| 55:30–55:55 | **Last Stage** card and boss dialogue. |
| 56:00–56:25 | Last stage (boss HP bar). |
| 56:40–1:00:40 | Credits. |
| 1:00:50 | Tip screen: in 2P, L+R lets you play as the villains. |
| 1:01:00–1:01:40 | Title, menu; mascot explains Puzzle (clear every panel with limited switches). |
| 1:01:50–1:22:45 | **Puzzle, main set**: 6 rounds × 10 puzzles (1-01 to 6-10). Password after stages; "Round Clear" (1:04:10); next-round carousel (1:04:20). |
| 1:23:00–1:27:00 | Credits. |
| 1:27:12 | Screen with the password for the **Extra** puzzle set. |
| 1:27:30–1:27:45 | Title, Puzzle, Password: entry on a character grid. |
| 1:27:50–1:52:45 | **Puzzle, Extra set**: another 6 rounds × 10. |
| 1:52:50–1:56:50 | Credits. |
| 1:57:10 | Tip: A+B+Start+Select resets. |
| 1:57:30–1:58:05 | Menu; mascot explains Vs. (attack with chains and combos; you win when the opponent loses). |
| 1:58:10 | Set level: Easy / Normal / Hard; story map with dialogue. |
| 1:58:20–2:24:50 | **Vs. story, Hard**: 12 stages (starting about 1:59:10, 2:02:00, 2:04:10, 2:05:20, 2:06:30, 2:08:00, 2:09:00, 2:10:10, 2:13:00, 2:15:50, 2:17:50, 2:21:00), with map scenes between them. |
| 2:25:00–2:30:00 | Credits. |
| 2:30:02–2:30:17 | "The End". |

### 2.2 Interface [V]

- **Single-player layout:** the well (6 columns) left of centre; clock top-left; a narrow right column with STAGE,
  SCORE, SPEED LV., the STOP counter and LEVEL; a large host mascot on the left and a smaller helper on the right.
- **Puzzle layout:** same well; the right column shows only STAGE and **COUNT** (swaps left).
- **Boss stages:** boss with an **HP bar** above it; the right column says "Special Stage".
- **Cursor:** a two-cell bracket.
- **Incoming row:** visible, dimmed, under the well.
- **Clear line:** a small "CLEAR" tag at the side of the well marks its height.
- **Menus:** stacked rounded buttons with OK/Cancel hints; a speech bubble explains the highlighted option.
- **Progress:** round cards with 5 slots each; passwords instead of save slots are offered after stages/rounds.

### 2.3 Visual feedback [V]

- Matched panels flash white, change to a face, then pop one after another, adding score per panel.
- A red box with the number marks a **combo**; a green "x2", "x3" box marks a **chain**; both appear at the match.
- **STOP** shows a countdown in seconds (values 01–09 observed) with a sleeping/clock character.
- "READY 3, 2, 1" before every run, stage and puzzle.
- "Stage Clear" covers the well; leftover panels burst into particles that match the round's theme (leaves,
  bubbles, sparks, stars); the background flashes once; the helper mascot celebrates.
- The boss changes colour when damaged. Each round has its own background, well frame and host.

### 2.4 Animation timing (measured at 60 fps) [V]

| Step | Original | Egistone today |
|---|---|---|
| Swap | ≈ 0.07 s (4 frames) | 0.08 s |
| Hover before a fall | ≈ 0.2 s after a swap, ≈ 0.13 s after a clear | 0.25 s |
| Fall | about one cell per frame | 0.05 s per cell |
| Landing | squash of 1–2 frames | squash |
| Match: white flashing | ≈ 0.7 s | — |
| Match: face held | ≈ 0.4 s | — |
| Panels disappear | one every ≈ 0.15 s | 0.45 s total + 0.05 s per stone |
| Whole clear of 3 | ≈ 1.5 s | ≈ 0.55 s |
| Chain plate | appears with the next match, stays ≈ 0.75 s | callout |
| Manual raise, button held | continuous scroll, ≈ 3 rows per second | one row per swipe, 0.2 s |
| Rise at the start | speed 1: about one row every 20–35 s (coarse) | phase 1: one row every 12 s |
| Rise late | speed 41: about one row every 1.2 s | phase 8: one row every 5 s |

The long clear is what gives the player time to prepare the next link of a chain. The video contradicts Hard
Drop's "instantly raises by one row": the raise scrolls.

### 2.5 Sound [V, spectrograms]

| Event | What happens |
|---|---|
| READY | three equal tones 1 s apart, then a higher, longer "go" tone; music starts after it |
| Swap | one short tick on the frame of the swap |
| Each panel popping | its own short rising blip, on the same frame as the panel; each blip higher than the last |
| Chain step | the pops of the next link sit higher still |
| Combo or chain call | a two-part broad burst about 0.2 s apart (probably a recorded voice: inference) |
| After a long chain | a held chord of about 1 s |
| Stack near the top | the percussion doubles in density |
| Last seconds of Time Trial | one beep per second |
| Time up | a long whistle, a short fanfare, silence, then the results music |
| Game over | a long descending cascade while the panels turn, then the closing jingle |
| Stage clear | short jingle ending on a sustained chord |

Also from text: a panicked version of each track near the top [VZ]; each character has its own chain sounds [VZ].

### 2.6 Pacing and difficulty

- Stage Clear speed level at stage start, read from the frames (approximate): round 1 ≈ 1–5, round 2 ≈ 8–13,
  round 3 ≈ 16–27, round 4 ≈ 23–31, round 5 ≈ 31–42, round 6 ≈ 39–49; special and last stage 45. [V]
- Speed also rises within a stage (1-1 starts at 1; the counter reaches 10 by the end of 1-4). [V]
- The expert run of 30 stages plus two boss stages shows about 40 minutes of game clock (40:38 at 56:20). [V]
- The 60 main puzzles took that player about 21 minutes. [V]
- The Endless run watched lasted 15:56, from speed 1 to 41, ending at 14,911 points on Normal. [V]
- Teaching order: move, match, raise, danger, combo, chain; then round intros add one tip at a time. [V]

### 2.7 Endless and Time Trial screens [V]

- **Setup (both):** speed level slider (1–99) and game level Easy / Normal / Hard, then a stage (background) select
  with 6 hosts.
- **HUD:** clock, HI-SCORE, SCORE, SPEED LV., STOP, LEVEL.
- **Endless end:** panels turn grey with faces; "Congratulations" and the score on a new record; then **RESULTS**, a
  tally of how many times each chain (x2, x3, …) and each combo size (4, 5, 6, …) was made.
- **Time Trial:** the clock counts down from 2:00 and keeps running during a stop (this contradicts [VZ]); "TIME
  OVER" stamp; **RESULTS** with a top-5 best score table with initials.

### 2.8 Training, options and 2 players [V]

- **How to Play**, five lessons: Operation (controller diagram: cursor, swap, raise stack, cancel in Puzzle),
  Rule 1, Rule 2, Vs. Rule 1, Vs. Rule 2. Each is a narrated demo.
- **How to Improve**, watch-only examples chosen from menus:
  - **Combos:** Clear 4, 5, 6, 10, Etc.; examples 1–4 each.
  - **Chains:** Step 1, Step 2, … Etc.; examples 1–4 each.
  - **Skill Chain:** Basics, Skill, Demo 1, Demo 2, Time Lag; examples 1–4.
- **Options:** text type, match points, sound test, music test, character viewer, CPU switch (1P and 2P, with
  level), mark on/off.
- **2 players:** each player picks a level 1–10 and a handicap. Time Trial: score + handicap = total, "WIN" /
  "LOSE". Vs.: two wells with garbage. Pause offers Continue or Cancel game and warns that match points are lost.
- **Idle title screen:** plays demo matches on rotating stages.

### 2.9 Win and defeat screens [V]

| Situation | Screen |
|---|---|
| Stage or puzzle cleared | "Stage Clear", password, "push any key" |
| Round finished | "Round Clear", password |
| Single-player top-out or puzzle out of swaps | panels grey out; "Game Over", "Try again? Yes / No" inside the well |
| Vs. defeat | "LOSE" over your well, "WIN!" over the other; full-screen "Game Over", mascot lying down, "Try again?", password |
| Time up | "Time Over", results table |

---

## 3. Mechanics reference

| Mechanic | Rule | Source |
|---|---|---|
| Playfield | 6 wide × 12 high (Game Boy: 6 × 9). | TW, HD |
| Colours | Six; five in most modes, six in some harder ones. | TW, HD |
| Swap | 2×1 cursor; A or B swaps the two cells horizontally. No vertical swap. Takes 4 frames. | TW, HD (V for the cursor) |
| Swap into air | A panel can be moved into an empty cell and falls. | V (tutorial) |
| Match | 3+ in a row or column. Panels clear one by one in reading order; simultaneous matches count as one. | HD |
| Fall delay | Panels above hover briefly, shorter at higher difficulty. | HD |
| Combo | 4 or more panels at once. | TW, V |
| Chain | A fall caused by a clear forms a new match: x2, x3, … | TW, HD, V |
| Skill chain | Continuing a chain by moving panels while others are still clearing. | TW, HD |
| Stop | Chains and combos freeze the rise; duration depends on size/length; much longer near the ceiling; shown as a countdown. | TW, HD, MW, V |
| Stop sources | Also clearing, garbage transforming and screen shake. | SDA |
| No rise while clearing | The stack holds still while panels clear. | TW, HD |
| Manual raise | Holding L or R scrolls the stack up (about 3 rows per second) and cancels the stop; +1 point per row. | V, TW, HD |
| Speed | Speed level rises with time; Endless starts at a chosen level 1–99. | MW, TW |
| Game over | Panels reach the top. Exact grace frames: unconfirmed. | TW, HD, WP, MW |
| Undo | Puzzle only: X or Y. | TW, HD |
| Garbage (Vs.) | Combos send narrower blocks by size; chains send full-width blocks whose height grows with the chain. A match touching garbage turns one layer into normal panels. Different colours convert separately. | PL, TW, HD |
| Shock panels | Matching 3+ sends a metal block, harder to clear. | MW, PL |
| Boss stages | Combos and chains damage the boss's HP before the stack tops out. | MW, V |

### Scoring

| Event | Points | Source |
|---|---|---|
| Each cleared panel | 10 | measured in the video (6:58–7:03, 18:49–18:52) |
| Combo of 4 (bonus) | +20 | measured |
| Combo of 6 (bonus) | +50 | measured (Endless video, 6:23) |
| Combo of 9 (bonus) | +80 | measured (Endless video, 8:48, together with x2: +130) |
| Chain x2 (bonus) | +50 | measured |
| Chain x3 (bonus) | +80 | measured |
| Chain x4 / x5 / x6 / x7 | +150 / +300 / +400 / +500 | measured (Time Trial record video, 0:14–0:25 and 0:45) |
| Chain x8 / x9 / x10 / x11 / x12 | +700 / +900 / +1100 / +1300 / +1500 | measured (same, 0:24–0:32) |
| Chain x13 and above | +1800 each | measured (same, 0:32–0:34) |
| Combo sizes 5, 7, 8 and above 9 | not measured | — |
| Manual raise | +1 per row | measured (longplay, 3:54) |
| Score cap | 99,999 (Endless also rolls the credits there) | TW, HD; credits: MW |
| Known bug | Combo bonuses stop after 13 consecutive ones. | TAS |

The scoring system is the only gameplay difference between Panel de Pon and Tetris Attack [TAS].

---

## 4. All modes of the original

| Mode | Rules | Source |
|---|---|---|
| **Endless** | Choose Easy/Normal/Hard and speed 1–99; survive and score; rise accelerates. | MW |
| **Time Trial** | 2 minutes, maximum score. | MW, WP |
| **Stage Clear** | 6 rounds × 5 stages; get the whole stack below the clear line; no time limit; lose if the stack tops out. | V, MW, HD |
| ↳ Special stage | Boss fight after round 3. | V, MW |
| ↳ Last stage | Final boss fight; can be retried. | V, MW |
| **Puzzle** | Fixed layout, limited swaps, no rising, no clock, undo. 6 rounds × 10. Mario Wiki says "ten rounds", which does not match the video. | V, MW, TW, TAS |
| ↳ Extra puzzles | Second set of 6 × 10 behind a password given after the first. | V, TAS |
| **2P Time Trial** | Both play 2 minutes; handicap added. *Out of scope: player versus player.* | V |
| **Vs. (1P story)** | 12 opponents on Hard (fewer on lower levels); garbage attacks. *Out of scope for proposals.* | V, MW |
| **2P Vs.** | Vs. between players, level 1–10 and handicap each. *Out of scope: player versus player.* | V, WP, MW |
| **How to Play** | Five narrated lessons ([§2.8](#28-training-options-and-2-players-v)). | V |
| **How to Improve** | Combos, Chains, Skill Chain: watch-only examples. | V |
| **Option** | Text type, match points, sound and music test, character viewer, CPU switch (must be off to see endings), mark on/off. | V, MW |

**Hidden and unlockable**

| Secret | How | Source |
|---|---|---|
| Stack never stops (harder rule in 1P) | B, A, L, L during the power-on intro. | MW, GM, VZ |
| Super Hard / Very Hard Vs. | Highlight Hard, hold Up + L, press A (red background). One user source gives another method. | MW, GM, SDA |
| Villains in 2P | Both players press L + R at character select. | V, MW, GM |
| Extra puzzle set | Password. | V, TAS |
| Passwords | Resume Stage Clear, Puzzle and Vs.; some jump to the final fight. | V, MW, GM, VZ |
| Character change between Vs. fights | Hold X + Y. | GM, VZ |

The Endless and Time Trial setup screens offer only Easy, Normal and Hard [V].

---

## 5. What Egistone has today

Read from the working tree on 2026-12-17 (other sessions were editing `board.gd` and `game_3d.gd`; re-check before
building). The game that runs is `scripts/game_3d.gd`; `scripts/game.gd` is the older 2D version.

**Working in the 3D run**

- 6×12 rising stack, **horizontal** swap, hanging tiles, chains, combos, manual raise on the right pillar, grace
  at the top. The stack starts with 5 symbols.
- Phases by score; a relic card choice each phase (21 relics and 2 cursed defined; offers come from the unlocked
  ones, cursed from phase 3); four Ra spells
  charged by matches, with upgrades every 5,000 points; the **Sequence** (2 s window, doubling multiplier).
- Special stones: radiant (bonus charge), Apep's rock (10 taps), red mummy (5 taps or an adjacent match; moves by
  itself), with an incoming-wave forecast.
- Endless; Daily run (date seed, separate `best_daily`); pause; results screen.

**Listed or designed, but not working in the 3D run**

| Item | State |
|---|---|
| Journey goals | The map and 33 stages exist; the 3D run stores the stage and never reads it: no goal, no win, no stars. Being fixed by another session. |
| Resume | The 3D run never saves the run nor reads the data passed to "Resume". |
| Tutorial (GDD §11) | No tutorial found in either game script. |
| Sky items, chambers, ascension | Only in the 2D script. |
| Sand tiles (Hourglass) | The sticky rule applies, but the stone looks normal in 3D. |
| Gold tiles (Golden Scarab) | They look gilded, but clearing them gives nothing (`gold_cleared` is not connected). |
| Stop time | Exists in the logic; the 3D HUD shows no countdown or bar. |
| Manual raise point | The README promises +1, as in the original; the 3D run adds none. |
| Daily record | A daily score can overwrite the Endless record (`_finalize_run` updates `Save.best` for both). |

The last six rows are defects found while reading; they are follow-ups, not fixed here.

---

## 6. Mode proposals (everything except Vs.)

Effort is relative: **S** = data and HUD on existing logic; **M** = new rules plus one or two screens;
**L** = new rules, new screens and a lot of authored content.

### 6.0 Original → Egistone

| Original | Egistone proposal (working label) | Base today | Effort |
|---|---|---|---|
| Endless | **Endless** (refine the existing one) | works | S |
| Time Trial | **Sun's Hour** — timed score run | rising board | S |
| Stage Clear | **Sand Line** — dig below the line | Journey map and stage data | M |
| Special / Last stage | **Apep duel** — boss with HP | Apep waves, rocks, mummies | M |
| Puzzle | **Tomb Puzzles** — limited swaps | board logic, solver to build | L |
| Extra puzzles | **Sealed Tombs** — second set, unlocked | puzzle mode | M (content) |
| How to Play | **First Scroll** — interactive tutorial | GDD §11 spec | M |
| How to Improve | **Scribe's Lessons** — technique drills | puzzle + tutorial tools | M |
| Very Hard / no-stop code | **Ascension** tiers | 2D ascension rules | S |
| Passwords | Saved progress | `Save` | S |
| Villains in 2P | none (2P only) | — | — |
| Vs. / 2P | excluded | — | — |

Shared screen flow: **Title → mode → (select) → READY 3-2-1 → play → result → Retry / Next / Menu**.
Shared portrait layout: well in the centre, spells on the left pillar, raise on the right pillar, mode counter
(clock, swaps left, line distance or boss HP) in the top plate. Whether spells and relics exist outside Endless is
asked per mode.

### 6.1 Endless

- **Rules:** as today. Possible additions from the original: choice of starting speed [D-01]; difficulty levels
  [D-02]; a visible stop countdown [D-03].
- **Flow:** Title → Endless → (start options, if adopted) → run → relic choices → results.
- **Reuse:** everything. **Build:** option screen, stop indicator, record per difficulty.
- **Touch:** unchanged.

### 6.2 Sun's Hour (Time Trial)

- **Rules:** fixed clock [D-04] (the original uses 2:00, beeps each of the last seconds and keeps a top-5 table),
  maximum score, top-out ends early. Whether combos/chains pause the clock [D-05],
  relic cards interrupt [D-06], spells are on [D-07], Apep attacks [D-08].
- **Flow:** Title → Sun's Hour → READY → run → sunset at zero → score, best, max chain → Retry / Menu.
- **Reuse:** board, scoring, Sequence, and the sunset cycle already driven by `hour` (the sun becomes the clock).
- **Build:** timer, end condition, separate record, result variant.
- **Touch:** same gestures; clock in the top plate; last seconds signalled by light and sound, not by text alone.

### 6.3 Sand Line (Stage Clear)

- **Rules:** start with a tall stack; a line rises with the stones; win when every stone is below it; lose on
  top-out. Stage count and grouping [D-09]; starting speed per stage [D-10]; stars criterion [D-11].
- **Relation to Journey:** it can become one Journey goal type, replace Journey goals, or be a separate mode [D-12].
- **Flow:** region map → stage card → READY → line visible → "cleared" → stars → Next / Retry / Map.
- **Reuse:** `journey.gd` regions, progress saving, map screen.
- **Build:** line position tracked with the rise, win check, stage table, line visual.
- **Touch:** the line is read on the pillars; no new gesture.

### 6.4 Apep duel (Special and Last stage)

- **Rules:** Apep has HP; chains and combos deal damage [D-13]; Apep answers with stones and slabs ([§7.3](#73-new-negative-blocks));
  win at zero HP, lose on top-out. Where duels appear [D-14].
- **Flow:** map → duel card → short scene → fight → victory/defeat → retry.
- **Reuse:** rock and mummy waves, forecast widget, spells, Trial slot in each region.
- **Build:** HP bar, damage table, attack script, boss presence in the sky.
- **Touch:** unchanged; rocks are tapped as today.

### 6.5 Tomb Puzzles (Puzzle)

- **Rules:** fixed layout, nothing rises, N swaps, clear everything. Undo [D-15] and restart. Spells off or
  offered as a one-use piece [D-16]. Set size [D-17]. A wrong move costs no lives [D-18].
- **Flow:** Title → Tomb Puzzles → tomb select → puzzle grid → puzzle → solved / out of swaps → Next / Retry / Grid.
- **Reuse:** swap, fall, match and chain logic (`board.gd` already steps deterministically in tests).
- **Build:** no-rise flag, swap counter, undo stack, puzzle file format, **solver test proving each puzzle is
  solvable within N**, original puzzles (none copied), progress per puzzle.
- **Touch:** same horizontal drag; large Undo and Restart buttons below the well; the board can be drawn larger
  because there is no incoming row.

### 6.6 Sealed Tombs (Extra puzzles)

A second puzzle set with a harder rule or new stones. Unlock condition [D-19]; whether it uses the new stones [D-20].
No passwords: progress is saved.

### 6.7 First Scroll (How to Play)

- **Rules:** scripted boards where only the right move is accepted: swap, match, chain, raise, stop, spell, rock.
  Step list [D-21]; forced on first launch or offered [D-22]; idle demo on the title screen [D-23].
- **Flow:** first run → steps with a ghost finger → "done" → menu; replay from Settings.
- **Reuse:** the finger overlay and `demo_*_gesture` drivers in `game_3d.gd`.
- **Build:** script runner, board presets, short captions.
- **Touch:** the ghost finger shows the drag.

### 6.8 Scribe's Lessons (How to Improve)

The original only lets the player watch. Proposed: short drills, each with a demonstration and then a try
[D-86]: top-row stop, skill chain, x3 and x4 setups, combo of
5+, emergency raise, Sequence. Which drills [D-24]; whether passing grants something [D-25]. Reuses puzzle presets
and the demo driver.

### 6.9 Higher difficulties and secrets

- Ascension tiers in the 3D run, per mode [D-26].
- A "no stop" hard rule, as in the original code [D-27].
- Hidden entrances (a gesture on the title screen) [D-28].
- Achievements are fixed at exactly 888, so goals for new modes must replace existing entries or the number must
  change [D-29].

---

## 7. Improvements and new content

Ideas, none adopted. Stones must remain carved stones, effects must transform the stone itself (no stamped
overlays), models stay within 4,000 triangles, and visuals start from documented references. No visual was
produced for this study.

### 7.1 Improvements to what exists

| ID | Improvement | Why | Effort | Decision |
|---|---|---|---|---|
| I-1 | Visible **stop countdown** | The original shows it at all times; it is the core of timing. Today it is invisible in 3D. | S | D-03 |
| I-2 | Longer stop **near the top** | Turns danger into an opportunity; taught by the original's round 3 hint. | S | D-30 |
| I-3 | Manual raise scores 1 point per row | The original cancels the stop (Egistone already does) and scores; today nothing is scored. | S | D-31 |
| I-4 | READY 3-2-1 before runs and after pause/card choice | Avoids resuming blind. | S | D-32 |
| I-5 | Incoming row clearly readable | Lets players plan chains; the original always shows it. | S | D-33 |
| I-6 | Danger state in music and stones, per column | The original changes music and shakes panels. | M | D-34 |
| I-7 | Round/region host lines with one tip each | How the original teaches without a manual. | M | D-35 |
| I-8 | A distinct 3D look for sand stones | The sticky rule exists but the player cannot see which stone it is. | S | D-36 |
| I-9 | End-of-run tally of every chain and combo size | The original's results screen; shows what to practise. | S | D-81 |
| I-10 | Longer, staged clear (flash, hold, one-by-one) | Measured ≈ 1.5 s against ≈ 0.55 s; it is the window for building chains. | M | D-82 |
| I-11 | One rising sound per stone popped | The original ties each pop to its frame; Egistone plays one note per match. | S | D-73 |
| I-12 | Shorter hover before a fall | 0.25 s against 0.13–0.2 s. | S | D-83 |
| I-13 | Slower first phase, much faster late game | Original goes from ~25 s to ~1.2 s per row; Egistone from 12 s to 5 s. | S | D-84 |
| I-14 | Holding the pillar keeps raising | The original scrolls while the button is held. | S | D-85 |
| I-15 | One beep per second at the end of timed play | Readable without looking at the clock. | S | D-87 |

### 7.2 New positive blocks

| ID | Working label | Behaviour | Works in | Decision |
|---|---|---|---|---|
| P-1 | Shen stone | Clearing it freezes the rise for some seconds. | Endless, Sun's Hour, Sand Line | D-37 |
| P-2 | Khepri stone | Clearing it pushes the whole stack down one row. | Endless, Sand Line | D-38 |
| P-3 | Canopic stone | Matching it also removes every stone of that symbol in its row. | Endless, Duel | D-39 |
| P-4 | Lotus bud | Grows while it survives; worth more when finally matched. | Endless, Sun's Hour | D-40 |
| P-5 | Djed stone | Never falls: holds up whatever is above it. | Puzzles, Sand Line | D-41 |
| P-6 | Scribe stone | Matching it returns one swap or one undo. | Puzzles | D-42 |
| P-7 | Hourglass stone | Matching it adds seconds to the clock. | Sun's Hour | D-43 |

Already in the code and not proposed again: radiant, wildcard, gold, sand.

### 7.3 New negative blocks

| ID | Working label | Behaviour | Works in | Decision |
|---|---|---|---|---|
| N-1 | **Coil slab** | A wide slab (several cells) dropped by Apep; it cannot be swapped; a match touching it turns its lowest layer into normal stones, which can chain. This is the original's garbage idea applied to a single-player enemy, and it has no equivalent in Egistone today. | Endless, Duel | D-44 |
| N-2 | Obsidian slab | Like N-1 but only a match of 4+ (or touching two slabs) opens it. | Duel | D-45 |
| N-3 | Sealed cartouche | One stone locked in place until a match happens next to it. | Puzzles, Sand Line | D-46 |
| N-4 | Veiled stone | Symbol hidden under sand until it is moved or a neighbour clears. | Endless, Puzzles | D-47 |
| N-5 | Shifting idol | Changes symbol on a visible cycle. | Endless, Duel | D-48 |
| N-6 | Bound pair | Two stones tied together that move only as one. | Puzzles | D-49 |
| N-7 | Omen stone | A visible count; if not matched in time it turns its neighbours into rocks. | Endless, Sun's Hour | D-50 |

### 7.4 New cards (relics)

All fit the current card flow; values are undecided. Cards marked † need a new modifier in code.

| ID | Working label | Effect | Trade-off | Decision |
|---|---|---|---|---|
| C-1 | Still Water † | Longer stop after combos and chains. | — | D-51 |
| C-2 | Porter's Rope † | Manual raise scores more. | — | D-52 |
| C-3 | Mason's Chisel † | Rocks need fewer taps. | — | D-53 |
| C-4 | Linen Snare † | Red mummies move less often. | — | D-54 |
| C-5 | Seer's Bowl † | Shows one more incoming row. | — | D-55 |
| C-6 | Echo Sistrum † | A chain keeps the Sequence window open. | — | D-56 |
| C-7 | Embalmer's Hook † | Clearing next to a slab opens two layers. | — | D-57 |
| C-8 | Cursed: Restless Sands † | Much bigger chain bonus. | No stop time. | D-58 |
| C-9 | Cursed: Blind Oracle † | Higher score multiplier. | Incoming row hidden. | D-59 |
| C-10 | Cursed: Heavy Offering † | Faster spell charge. | Manual raise disabled. | D-60 |

### 7.5 Mechanics reusable across modes

| ID | Mechanic | Modes that can use it | Decision |
|---|---|---|---|
| M-1 | Height line (win/bonus marker) | Sand Line, Journey, Endless milestones, Daily | D-61 |
| M-2 | Swap budget | Puzzles, lessons, a "calm" Journey stage | D-62 |
| M-3 | Undo | Puzzles, lessons | D-15 |
| M-4 | Coil slabs | Endless, Duel, Journey Trials, Daily | D-44 |
| M-5 | Enemy HP fed by chains/combos | Duel, Journey Trials, Daily boss | D-13 |
| M-6 | Stop meter | every rising mode | D-03 |
| M-7 | Forecast of the next attack | every mode with attacks (already exists) | D-63 |
| M-8 | Daily seed applied to other modes (daily puzzle, daily hour) | Puzzles, Sun's Hour, Sand Line | D-64 |
| M-9 | Replay of the best run or solution (seed + inputs) | Puzzles, lessons, Sun's Hour | D-65 |

### 7.6 New modes beyond the original

| ID | Working label | Idea | Effort | Decision |
|---|---|---|---|---|
| X-1 | Excavation | A buried relic sits in the stack; dig until it reaches the floor. | M | D-66 |
| X-2 | Siege of the Temple | Waves of slabs and mummies; survive between short breaks with a card each. | M | D-67 |
| X-3 | Weighing of the Heart | Two symbol groups must be cleared in balance or the scale tips. | M | D-68 |
| X-4 | One Breath | No clock; a single chain from a prepared board, longest wins. | S–M | D-69 |
| X-5 | Zen Nile | Slow rise, no attacks, no records. | S | D-70 |

### 7.7 Visual improvements (to research and design, not designed here)

| ID | Item | Decision |
|---|---|---|
| V-1 | Combo and chain markers carved in stone, rising from the match, readable at phone size | D-71 |
| V-2 | Stop shown by the world (the sun halts, sand stops) together with the number | D-72 |
| V-3 | Matched stones break one by one, each step audible, like the original's sequential pop | D-73 |
| V-4 | Stage-cleared moment: leftover stones burst in the region's material | D-74 |
| V-5 | A character presence per region that reacts to chains, danger and defeat | D-75 |
| V-6 | Distinct silhouette for every special stone, checked in colour-blind mode | D-76 |
| V-7 | Incoming row and danger columns lit differently from the playable stones | D-77 |
| V-8 | Puzzle and duel screens with their own well frame | D-78 |

---

## 8. Pending creator decisions

One question each. No answer is assumed; unanswered items stay out of the code.

**Modes**

- D-01 Should Endless let the player choose the starting speed?
- D-02 Should Endless have difficulty levels?
- D-03 Should the stop countdown be shown on screen?
- D-04 How long is the timed mode?
- D-05 Do combos and chains pause its clock?
- D-06 Do relic cards appear in the timed mode?
- D-07 Are spells enabled in the timed mode?
- D-08 Does Apep attack in the timed mode?
- D-09 How many line stages, grouped how?
- D-10 How fast is each line stage?
- D-11 What earns stars in a line stage?
- D-12 Is the line mode a Journey goal type, a replacement for Journey goals, or separate?
- D-13 Do chains and combos damage Apep in a duel?
- D-14 Where do duels appear?
- D-15 Do puzzles allow undo?
- D-16 Are spells available in puzzles?
- D-17 How many puzzles at launch?
- D-18 Is failing a puzzle free of any cost?
- D-19 What unlocks the second puzzle set?
- D-20 Does the second set use new stones?
- D-21 Which tutorial steps?
- D-22 Is the tutorial mandatory on first launch?
- D-23 Should the title screen play a demo when idle?
- D-24 Which advanced drills?
- D-25 Do drills give rewards?
- D-26 Which modes get Ascension tiers?
- D-27 Should there be a "no stop" hard rule?
- D-28 Should there be hidden entrances?
- D-29 Do new-mode achievements replace entries, or does 888 change?

**Improvements**

- D-30 Longer stop near the top?
- D-31 Should manual raise score points?
- D-32 Countdown before play resumes?
- D-33 Should the incoming row become more readable?
- D-34 Danger state in music and stones?
- D-35 Region hosts with tips?
- D-36 What should sand stones look like in 3D?
- D-81 Add the chain and combo tally to the results?
- D-82 Should the clear animation be longer?
- D-83 Should the hover before a fall be shorter?
- D-84 Should the rise curve change?
- D-85 Should holding the pillar keep raising?
- D-86 Should lessons be playable, not only watched?
- D-87 Beep on the last seconds of timed play?

**Blocks**

- D-37 Shen stone? · D-38 Khepri stone? · D-39 Canopic stone? · D-40 Lotus bud? · D-41 Djed stone?
  · D-42 Scribe stone? · D-43 Hourglass stone?
- D-44 Coil slab? · D-45 Obsidian slab? · D-46 Sealed cartouche? · D-47 Veiled stone? · D-48 Shifting idol?
  · D-49 Bound pair? · D-50 Omen stone?

(Each ID above is its own yes/no.)

**Cards**

- D-51 Still Water? · D-52 Porter's Rope? · D-53 Mason's Chisel? · D-54 Linen Snare? · D-55 Seer's Bowl?
  · D-56 Echo Sistrum? · D-57 Embalmer's Hook? · D-58 Restless Sands? · D-59 Blind Oracle? · D-60 Heavy Offering?

**Shared mechanics, new modes, visuals**

- D-61 Height line outside the line mode? · D-62 Swap budget outside puzzles? · D-63 Forecast for every attack type?
  · D-64 Daily variants of other modes? · D-65 Replays?
- D-66 Excavation? · D-67 Siege? · D-68 Weighing? · D-69 One Breath? · D-70 Zen Nile?
- D-71 to D-78: should each visual item V-1 to V-8 be researched and prototyped?
  (D-71 V-1, D-72 V-2, D-73 V-3, D-74 V-4, D-75 V-5, D-76 V-6, D-77 V-7, D-78 V-8.)
- D-79 Which names replace the working labels? (to be asked one name at a time)
- D-80 In which order should the adopted items be built?

---

## 9. Sources

- Video: https://www.youtube.com/watch?v=W-kXJa_5R4Y
- [MW] https://www.mariowiki.com/Tetris_Attack
- [HD] https://harddrop.com/wiki/Tetris_Attack
- [TW] https://tetris.wiki/Tetris_Attack
- [WP] https://en.wikipedia.org/wiki/Tetris_Attack
- [PL] https://en.wikipedia.org/wiki/Puzzle_League
- [TAS] https://tasvideos.org/140G
- [SDA] https://speeddemosarchive.com/TetrisAttack.html
- [GM] https://www.gamemite.com/games/tetris-attack/cheats/
- [VZ] https://www.vizzed.com/play/tetris-attack-snes-super-nintendo-8705-cheats-codes
- Other videos: linked in [§1](#1-what-was-watched)

Not readable (refused or paywalled): StrategyWiki, GameFAQs, Tetris Fandom, speedrun.com guide, TV Tropes. No
instruction manual was found. tcrf.net returned text addressed to AI agents instead of game data; it was ignored
and not used.
