# Visual Design: EGISTONE

**Concept-Derived Visual Tags**: #render-ink-stipple (material: ink, stippling and watercolor),
#composition-negative-space (atmosphere: immense desert, empty sky), #lighting-backlit-haze (value layers:
dark foreground, hazy middle, glowing background).

All shapes and palettes must trace back to a reference in [docs/art-references.md](docs/art-references.md).

## 1. Visual Concept

"Ink-drawn stones in a breathing desert": each tile is a stone tablet painted like an Egyptian tomb wall (flat
color, black contour, patterns); the world around it is built from Arzach-style fields of one dominant hue with
a warm × cool complement, stippled rock, wet-in-wet skies and Primal-style value layers. The board (center) is
calm; life and texture stay at the edges.

## 2. Color Palette

| Role | Color | Hex | Usage |
|:---|:---|:---|:---|
| Ink (structure) | ink | #2a1f1a | every contour, stipple and hatch; text on papyrus |
| Stone identity | 6 symbol colors | #dd8a7b #e6c79c #9fc2a1 #8fc7c0 #93a9cf #a99bc9 | only tiles use this family; nothing else on the board (to be re-derived from tomb-painting pigments: ochre, malachite, Egyptian blue, carbon black) |
| Reward / light | solar gold | #f2d27a | match glow, chain, power ready, gold |
| Apep | serpent blue + carbon spots | #9898b8 / #2e2626 (shade #495372) | Apep's body, sampled from the Inherkhau tomb painting (MET 30.4.1, CC0) |
| Background | region sky and dunes | Inherkhau pigments: red ochre #9a3d2f, orange ochre #d2843d, yellow ochre #dc994b, serpent blue #9898b8, deep blue #495372, green earth #718d79, carbon #2e2626, gypsum #e6d8d7 | one dominant hue + complement per region (art-references.md §8); always dimmed ~80% behind the board |

## 3. Layers

1. Sky (wet-in-wet wash), celestial bodies, colossus (silhouette from a real piece, backlit haze).
2. Dunes and rocks (stippled, eroded shapes), side obelisks.
3. Board well (translucent violet shadow) and tiles (strong contour, painted color).
4. Effects: transformation of the tile itself (creator's rule), sand dust at the edges, gold light in the HUD.

## 4. Feedback Mapping

| Event | Response |
|:---|:---|
| Trio | the tiles in the line glow gold and dissolve through their own symbol (fire, sand, leaves, water, lightning, petals) |
| Chain | longer dissolve + light shake + a higher musical note per step |
| Combo 4+ | the tile turns into the next level of its family (flame → eruption) |
| Danger | Apep comes down as the tower grows: two loops behind it at the third row from the top, a coil and the head on the pillars at the second, the jaws open at the brim ([recipe](docs/receitas-visuais/apep.md)); a low heartbeat |
| Stone | plain grey stone; next to a match it cracks along ink lines and reveals its color |
| Power ready | the bar becomes a breathing golden cartouche |
| Defeat | sand covers the board from top to bottom |

## 7. AI-Generated Look Suppression Rules

### 7.1 Visual Hierarchy Rules

- Protagonist: the stone under the finger (lifts, casts a shadow, thicker contour).
- Threat: Apep at the top of the well (the only dark, spotted shape) and the plain grey stones.
- Reward: the gold light running along the line about to clear.
- 2-second recognition check: without HUD, a capture shows painted stones (playable), plain grey stones (threat), a serpent hanging from the dark at the top (danger).

### 7.2 Limits on Familiar Template Symbols

- Adopted familiar elements (max 2): classic hieroglyphs on the stones (sun, pyramid, scarab, ankh, eye, lotus); cartouche frames.
- Replaced unique element: a generic "health bar" becomes the rising sand and Apep; the power bar becomes a royal cartouche that lights up.

### 7.3 UI-Independent Feedback

| Event | Non-UI visual response | Intensity (Low/Med/High) |
| :---- | :--------------------- | :----------------------- |
| Score | stones dissolving with gold light | Low (trio) / Med (combo) / High (chain 3+) |
| Tall tower | Apep hanging from the dark, lower at each of the last three rows; the head looks at the highest stone and strikes at the brim | Med |
| Near miss (not in the game) | stack touching the top and receding: gold flash in the well | Low |

### 7.4 Composition and Gaze Guidance

- Initial focal point: the highest stone of the stack.
- Visual flow: from the top of the well (danger) down to where the next row enters.
- Anti-center-clutter implementation: nothing is drawn over the well except the tiles themselves; particles and text stay outside the board or above it in bands.
