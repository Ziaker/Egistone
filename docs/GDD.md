# EGISTONE — Overhaul GDD (v2)

> Creator authorization (2026-12-06): *"quero um overhaul EXTREMO … mude e melhore tudo pra ser um jogo
> comercial completo seguindo a ideia estética de Arzach (Moebius) e Tartakovsky, Duna, com deuses egípcios"*
> and *"ignore todas decisões, eu quero que você faça tudo sem me perguntar nada"*. Every choice below was made
> under that authorization. **The creator validates the visuals and the sound.**
>
> Later requirements (2026-12-06): everything in **English** (source language), standard **mobile settings**
> and **888 achievements** — see [settings-and-app-basics.md](settings-and-app-basics.md). Art must come from
> real references — see [art-references.md](art-references.md).

## 1. Premise

On a nameless desert planet, the gods of Egypt sleep inside colossal stone heads half buried in the dunes.
Beneath the sand swims **Apep**, the Serpent of Chaos (in Egyptian painting: a blue-grey serpent with black
spots, coiled in loops), who pushes the **living stones** — the *egistones* — upward, trying to swallow the
temples. The player is **the Scribe**, a lone rider on a long-winged bird (an Arzach homage) who crosses the
desert and wakes each god by ordering the stones: every aligned trio gives a little light back to the temple.

The rising stack **is** the sand advancing over the temple. Losing means the temple is swallowed.

## 2. Pillars

1. **Instant readability** — the board is the calmest part of the screen; visual noise stays at the edges.
2. **Every tile is a living object** — effects are transformations of the tile itself (creator's rule,
   [tile-effects-rule.md](tile-effects-rule.md)).
3. **Illustration, not interface** — every panel is papyrus, stone or painted sky; no generic boxes.
4. **Short run, long journey** — runs of 3–8 min; permanent progress through the Journey.

## 3. Art direction

| Source | What we take |
|---|---|
| **Arzach / Moebius** | fine ink line, stippling and short marks for texture, form-following hatching, one dominant saturated hue per scene with a warm × cool complement, wet-in-wet skies, big empty fields. |
| **Tartakovsky** (Primal, Samurai Jack; backgrounds by Scott Wills) | strong silhouettes, value layers (dark foreground, hazy middle, glowing background), limited palette with one accent, cinematic negative space. |
| **Dune** | monumental scale, endless dunes, solid black masses for drama. |
| **Egypt** | silhouettes taken from real museum pieces (CC0/public domain), canonical profiles, flat-color painting with black contour and patterns for tiles and icons. |

**Production:** art is *baked* offline by `tools/art/` (Python + NumPy + OpenCV): an ink-and-watercolor
renderer (paper fiber, granulating washes with dark edges, pressure-sensitive strokes, tone-driven hatching,
stippling). Output goes to `assets/art/` (2× PNG). No flat primitives at runtime.

**Creator rule (2026-12-06):** every shape, palette and texture starts from a real reference listed in
[art-references.md](art-references.md). Nothing invented, nothing that looks AI-made. The Ra scene v1–v4 was
discarded by the diagnosis in section 3 of that document.

**Typography** (OFL, in `assets/fonts/`): Italiana (logo and large titles), Young Serif (headings), Jura (body),
Big Shoulders (numbers).

## 4. Core loop (kept and tested)

> **Board and HUD redesign (2026-12-07):** the board becomes one day of the sun under the sky goddess Nut —
> Nut's body frames the stack, Ra's barque crossing her body is the phase clock (day/night, Apep at the 7th hour),
> rows are registers (higher rows score more), tiles are carved sunk relief lit by the moving sun, matched glyphs
> come alive, the power meter is the Weighing of the Heart. Full researched concept:
> [board-hud-concept.md](board-hud-concept.md).

A 6×12 stack rises nonstop; dragging swaps tiles (horizontally and vertically); 3+ equal tiles clear; tiles
above a gap hang briefly before falling (deliberate chains); combos/chains freeze the rise; swiping up on a
pillar raises the stack (+1 point). The god's power charges with matches. Items fall from the sky and are tapped.

### New: Apep's Scales
Petrified tiles (dark stone with scales). They cannot be matched or dragged. When a match happens next to one,
the scale **cracks and turns into a normal tile**. Apep drops them on top of the columns: in Journey Trials and,
in Endless, from phase 4 on (periodic attacks, announced by a tremor and the serpent crossing the background).

## 5. Pantheon (8 gods)

| God | Power | Passive | Sky items |
|---|---|---|---|
| **Ra** | Solar Fury — clears the most common symbol | +15% score | Sun Ray (column), Flaming Disk (row), Fire Rain (6 tiles at the top) |
| **Isis** | Transmutation — the rarest symbol becomes the most common | chains charge +50% power | Tyet Knot (neighbors become the tapped symbol), Nile Water (top row), Wings of Isis (levels the stack) |
| **Anubis** | 4 spells (same system as Ra: symbol charge, Lv.1-3, 5000-point upgrades, 4 s slow-mo): Wandering Mummy (walking mummy that seeks a match), Linen Bindings (locks the rise at the top for 5/10/15 s), Ankh of Return (revive one of the last destroyed blocks in 3 s), Duat Flames (burned bottom blocks detonate their symbol) | - (no passive: spells only) | - (no sky items: spells only) |
| **Horus** | Falcon's Flight — clears the 2 tallest columns | items fall 25% more often | Falcon Feather (column), Wedjat Eye (cross), Talon (2×2 + neighbors) |
| **Thoth** | Word of Thoth — freezes 10 s and cracks every scale | combos freeze +50% longer | Crescent Moon (freeze 6 s), Ibis (cracks scales), Scribe's Reed (tapped row) |
| **Sekhmet** | Roar — clears 12 tiles in the upper half | 4+ combos score +50% | Flame (3×3), Spear (column), Hot Breath (top 2 rows) |
| **Set** | Storm — shuffles the upper half and clears 2 symbols | +40% score, rise +15% | Whirlwind (shuffles the top), Set's Bolt (diagonal), Red Sand (tapped symbol) |
| **Bastet** | Nine Lives — 1 extra save per run + clears the top | +25% gold | Sistrum (neighbors become the tapped symbol), Yarn (row), Feline Gaze (rarest symbol) |

Ra starts unlocked. Each completed Journey region frees the next god.

## 6. Modes

- **Journey** — a desert map with 8 regions (one per god) + the Duat. Each region: 3 stages and 1 Trial
  (Apep attacks). Goals: score, clear N of a symbol, make chains, survive Apep. 1–3 stars. Rewards: gold and
  freeing gods. Finale: **The Belly of Apep** (every mechanic).
- **Endless** — the current roguelite loop: phases by score, relic cards, chambers, rerolls, ascension, best
  score, seed in the summary.
- **Daily run** — seed of the day, random god, separate best score.

## 7. Meta

- **Gold** (single currency) → **Altar of Thoth** (relic draws; never bought with real money).
- **Relics**: 18 normal + 2 cursed, rarities Common / Rare / Legendary, synergies.
- **Achievements**: **870** currently — 888 originally, minus the 12 item and 6 power entries of
  Anubis, zeroed on 2026-12-19 — data-driven, with gold rewards, filters and unlock toasts
  (spec in [settings-and-app-basics.md](settings-and-app-basics.md) §5).
- **Codex**: illustrated entries for gods, items, relics and Apep, unlocked on discovery.
- **Statistics** and run history.

## 8. Monetization (ethical)

Only **rewarded, optional** ads: continue after losing (once), extra reroll, double the end-of-run gold. No
forced ads, energy timers, paid loot boxes or purchasable power
(`.claude/skills/ethical-monetization-patterns`). The real SDK + consent flow arrive with the Android export
(simulated today).

## 9. Sound

Generated by code (`tools/audio/`, NumPy): Hijaz scale, oud (Karplus-Strong), ney (breath + additive),
darbuka (doum/tek/ka), gong, wind. Layered music (calm / danger) with crossfade; SFX with pitch variation.
Buses Master / Music / SFX with volume in Settings.

## 10. Settings, accessibility and app basics

Full list in [settings-and-app-basics.md](settings-and-app-basics.md): automatic language (device locale,
English fallback) with manual override, audio sliders and mute, shake intensity, reduce motion/flashes,
haptics, colorblind-safe tiles, text size, FPS cap / battery saver, keep screen awake, safe areas, back button,
pause on interruption, privacy and data options, credits and licenses, version number.

## 11. First-time experience

Interactive tutorial on the first run (5 steps: swap, chain, raise the stack, power, sky item) on a scripted
board. Can be replayed from Settings.

## 12. Out of scope for this version

Android/iOS export with real ad SDK, consent, notifications and cloud save; multiplayer. Each has a
placeholder entry point.
