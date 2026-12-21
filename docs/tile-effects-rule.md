# CREATOR'S RULE — visual effects on tiles

> Set by the creator (2026-11-29). This rule is mandatory and permanent.

> **Rule (creator, 2026-12-20): every ambiguity is a question — ask the creator, one question per decision; never assume.**

- **Effects MUST be animations of the tile itself.** The tile transforms: it changes geometry, color,
  shape, rotates, pulses, melts, burns, turns into a drop/shard/petal.
- **It is FORBIDDEN to draw things on top of the tile** (overlays, stamps, icons, particles at the tile's
  position, extra decorative outlines) to represent the effect.
- The effect cannot "paste" a drawing on the tile: it has to look like **the tile itself became** the effect.
- The tile **cannot vanish abruptly**. It needs a readable transformation animation before disappearing.
- This applies to: spells, combos by color/size, negative blocks (sand, seal, red mummy, Apep rock), special
  blocks (gold, coin, wild, radiant) and any new visual effect.

In the 3D game the effect lives on the piece itself: its shader branch (`prototypes/egistone/stone_common.gdshaderinc`,
per-piece instance uniforms) and its 3D mesh/animation in `scripts/game_3d.gd` / `scripts/fx/` — never as an
overlay drawn on top of a normal tile. The old 2D canvas drawing code was removed with the 2D version purge
(2026-12-20).
