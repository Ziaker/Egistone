# UI, layout and VFX direction: anti-generic and juicy (2026-12-06)

Creator request: a layout clearly different from generic mobile games, with eye-catching, beautiful
animations that make play compulsive in a healthy way (fun, not dark patterns). References:
Persona 5, Zenless Zone Zero, Sea of Remnants. **The creator validates every visual.**

## What we take from each reference (from research, not invented)

| Reference | Observed technique | Egistone translation |
|---|---|---|
| **Persona 5** (CEDEC 2017 talk, Hashino interviews) | One signature color with no secondary accents; diagonal/angled panels; "central lines" that drag the eye to key info; the important info always sits on the high-contrast side; ransom-note mixed typography; a character model that spins and lands in a pose on every menu. Early builds were unreadable, so they tuned for legibility. | One signature hue per god (Ra = solar gold-red) over ink black and papyrus; panels cut on diagonals like broken stelae; a sun-ray line that guides the eye to the active option; headings built from mixed hieroglyph cartouches; the god pops in and *lands* in a canonical profile pose on each menu. Legibility pass before any style pass. |
| **Zenless Zone Zero** | Strong orange/black/white graphic filter, menus treated as graphic design (stickers, tapes, overlays), anime-cut transitions between scenes. Critics found some menus clunky. | Screen transitions as "cuts": a papyrus tear, a stone door slam, a sand wipe. Board stays clean; graphic noise lives in the frame. Keep menu depth shallow (≤ 2 taps to play). |
| **Sea of Remnants** | Distinctive punk + puppet look; animations with street-art/graffiti marks. Previews criticize too many menus, text-heavy abilities and abrupt transitions. | Hand-drawn ink marks (Moebius hatching) as motion trails and impact frames. Avoid their UI faults: icons over text, smooth transitions, few menu pages. |

## Rules (apply to every screen)

1. **No rectangle-with-rounded-corners panels.** Shapes come from stelae, cartouches, papyrus scrolls, temple pylons.
2. **Diagonal composition**: main menu and results are set on a tilt (8–15°) like P5; the game board stays straight (readability pillar).
3. **One accent color per screen** (the current god's), everything else ink + papyrus.
4. **Every element enters with motion**: overshoot + settle (anticipation, squash, ease-out-back); nothing just "appears".
5. **Impact frames** on big moments (combo ≥4, chain ≥3, god power): 2–4 frames of high-contrast ink silhouette (black/white/accent), then return. Respect *reduce flashes*.
6. **Legibility gate**: every screen passes `auditing-game-screen-readability` before style is called finished.

## Reward loop (healthy "one more run")
- Escalating combo feedback: each chain step raises pitch, size and screen-shake trauma; chain 5+ triggers a god cut-in.
- Juicy currency: gold coins fly to the counter in an arc and tick up.
- Near-miss & progress shown at game over (next god %, best score delta), immediate "Again" button.
- Achievement toasts as stone tablets sliding in from the edge.
- Forbidden: loss-aversion timers, fake scarcity, paid boosts (see ethical-monetization-patterns).

## Sources
- [Siliconera: What makes the UI and menus in Persona games so good](https://www.siliconera.com/what-makes-the-ui-and-menus-in-persona-games-so-good/)
- [PC Gamer: Persona director on flashy menus](https://www.pcgamer.com/games/rpg/persona-series-director-says-atluss-flashy-menus-are-actually-really-annoying-to-design)
- [GamesRadar: Persona 5 menus were impossible to read at first](https://www.gamesradar.com/games/jrpg/persona-director-and-jrpg-veteran-says-the-amazing-menus-in-metaphor-refantazio-were-really-annoying-to-make-just-as-persona-5s-were-impossible-to-read-at-first)
- [The Star: menus designed with da Vinci in mind (Suto, Sex Pistols typography)](https://www.thestar.com.my/tech/tech-news/2024/10/20/exuberant-video-game-menus-designed-with-da-vinci-in-mind)
- [Gfinity: Zenless Zone Zero review](https://gfinityesports.com/reviews/zenless-zone-zero-review)
- [dotgg: Where does ZZZ's unique feel come from](https://dotgg.gg/zenless-zone-zero/?p=1540)
- [Creative Bloq: Sea of Remnants art style](https://www.creativebloq.com/3d/video-game-design/i-never-thought-this-weird-pirate-rpg-would-have-the-most-interesting-art-style-at-playstation-state-of-play)
- [Gaming Trend: Sea of Remnants preview](https://gamingtrend.com/previews/sea-of-remnants-preview/)
- [PC Gamer: Sea of Remnants puppets](https://www.pcgamer.com/games/rpg/i-applaud-this-gacha-game-for-ditching-anime-characters-for-puppets-but-it-still-cant-escape-the-pitfalls-of-a-post-genshin-impact-world)

## Menu screens research (2026-12-11, after the creator rejected the plain Pause / Results / Upgrade / Settings)

The first in-game versions were plain Godot labels and default buttons over a dark tint ("desaprovo
extremamente"). Research for the redo, and what each source gives Egistone:

| Source | Learning | Used in |
|---|---|---|
| Balatro breakdowns (80.lv Unity recreation, blakecrosley.com design guide, godotshaders "Balatro card hover") | Feedback is layered on every event (motion + rolling counter + sound + shake); cards tilt in pseudo-3D toward the pointer and shimmer | B "Pedra Viva": slabs tilt to the finger, sheen sweeps, numbers roll, unchosen cards break |
| Persona 5 / Metaphor (Atlus UI interviews, already in this doc) | A menu is its own program; diagonal cuts, one signature colour, huge type that slams in | A "Corte Solar": gold blade cut, skewed ink strips, big Big Shoulders numerals, inverted impact frame on the pick |
| Hades (Supergiant, "Behind the art of Hades", UI by Josh Barnett) | Each menu is themed to what it presents | Upgrade cards carry each spell's own glyph and colour |
| Monument Valley 2 (uxdesign.cc usability piece) | Pause/settings kept tiny and calm; nothing distracts from the world | C "Crepúsculo": the game's own dusk, one thin gold line, no boxes |
| Arknights / Endfield (Tencent Game Academy, GCores analyses) | Card + shadow layering gives hierarchy to flat panels; diegetic panels | B slabs' hard drop shadow; A strip + offset ember shadow |

Prototypes: `docs/art-previews/hud-options/` (interactive page + videos), awaiting the creator's choice.

Sources: https://80.lv/articles/balatro-s-card-movements-shaders-recreated-in-unity ·
https://blakecrosley.com/guides/design/balatro · https://godotshaders.com/shader/balatro-card-hover/ ·
https://mcvuk.com/business-news/behind-the-art-of-hades-we-value-artistic-integrity-and-excellence-in-artistic-craft-at-supergiant-however-were-first-and-foremost-a-game-design-lead-team/ ·
https://uxdesign.cc/beyond-beauty-best-usability-practices-from-monument-valley-2-fca37ef7c498 ·
https://m.163.com/dy/article/EL89O4QK0526DPBA.html · https://www.gcores.com/articles/112810

Second round (creator: "Me da mais opções diferentes"): D "Areia Viva" (type and icons built from sand grains carried by a gust; the leftovers blow away), E "Teatro de Papel" (pop-up book under an oil lamp: cut-paper layers hinge up, pull-tab buttons, stats hanging on strings; from the Sea of Remnants puppet staging above), F "Mosaico de Pedras" (menus built from the board's own stone tiles that arc up and land; a pick answers like a match and the rest crumbles). Same page, awaiting the creator's choice.

## Card-choice motion (2026-12-16)

- **Chosen entrance: Option C, "Revelação Solar"** (creator, 2026-12-16; prototype page `docs/art-previews/card-motion/index.html` with four entrance options and the destruction study). The dark slabs rise, a vertical sunlight blade sweeps left to right, and where it passes the slab takes its real colour, its glyph or relic icon pops and glows, golden dust drifts off the beam and a sheen crosses the face. Beats: rise 0.14 s + 0.05 s per card, sweep 0.36–0.98 s, rest at 1.18 s.
- **Wired** into both choice modals (spell upgrade and phase relics, including the wide cursed carnelian tablet) through `scripts/ui/card_choice_fx.gd`, called from `scripts/game_3d.gd`; the head slab stays at `z_index 100` above the beam, dust and shards. With **Reduce motion** on, the entrance becomes a short fade and the pick a smooth rise.
- **Destruction wired with Option C**: the chosen card presses in, rises to the centre (1.40× spells, 1.15× relics) with a warm halo, gold pulse ring and sheen; each rejected card is nudged away and trembles while gold cracks spread over a Voronoi mesh, then breaks into textured chunks of its own snapshot (glyph/icon, name, level and description stay on the shards) with stone powder, sand chips and gold sparks; layer fade 1.20–1.42 s. Implementation: `scripts/ui/card_choice_fx.gd`.
- **Sound still pending**: `UiSfx.cards()` / `Cards-A` keeps its old timing (knocks at 0.5 / 0.68 / 0.86 s), which was aligned to the old flip and has not been re-timed to the light sweep. The old `StoneUi.shatter` is no longer used by these two modals.

## God cut-in (2026-12-19)

- Built from the reward-loop line above ("chain 5+ triggers a god cut-in"), on the same ladder as the god's voice
  (`GOD_VOICE_MIN_CHAIN = 4`, sequence steps included) so image and call land together. `scripts/fx/god_cutin.gd`,
  hooked in `Game3D._on_cleared` next to `_god_voice`.
- A slanted cream paper band (kit `paper.webp`, ragged edges like the ribbons, two inner rules) crosses the HUD B band,
  above the well, framed in the colour field of the god's portrait; the approved illustration (head + gesture, cut from
  the 5016 px masters by `tools/art/god_cutin_assets.py`, colour-to-alpha against the paper white, nothing redrawn)
  slides in and its salient element (Ra's disc, Isis's horns, the ears of Anubis and Set) breaks the top edge, as the
  kit's portrait rule asks. Name in Cormorant, functional title in spaced Barlow, from `Data.god_name/god_title`.
- In 0.20 s (back-out), hold 0.62 s, out 0.26 s; a higher level during the cut-in holds it 0.45 s more and punches the
  art. Real time (hitstop does not freeze it). No number, no input, no sound of its own, no new strings; dismissed on
  pause, card modals, top-out and results. Reduce motion: fade only; reduce flashes: no sheen.
- Review page: `docs/art-previews/corte-do-deus-2026-12-19/` (real-run video with audio, frames, previews of Isis,
  Anubis and Set). Awaiting the creator: trigger level 4 or 5, duration, frame colour, on by default or behind a flag
  (`-- --no-cutin` turns it off today).
