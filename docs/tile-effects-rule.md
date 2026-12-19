# CREATOR'S RULE — visual effects on tiles

> Set by the creator (2026-11-29). This rule is mandatory and permanent.

- **Effects MUST be animations of the tile itself.** The tile transforms: it changes geometry, color,
  shape, rotates, pulses, melts, burns, turns into a drop/shard/petal.
- **It is FORBIDDEN to draw things on top of the tile** (overlays, stamps, icons, particles at the tile's
  position, extra decorative outlines) to represent the effect.
- The effect cannot "paste" a drawing on the tile: it has to look like **the tile itself became** the effect.
- The tile **cannot vanish abruptly**. It needs a readable transformation animation before disappearing.
- This applies to: god powers, combos by color/size, special tiles (gold, sand, wildcard) and any new
  visual effect.

Correct implementation in `board.gd`: `_draw_fx_block` and `ComboFx.draw_detonation` draw the geometry **in
place of** the block (`_draw_block` returns before drawing the stone).

WRONG implementation (already fixed): drawing the effect after the stone, with `draw_rect` / `draw_arc` /
particles / stamps on top.
