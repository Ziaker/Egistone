# Audio credits

## Ra — "Ancestral Falcon" signature vocalization
- File: `assets/audio/gods/ra/Ra-Ancestral-Falcon.wav` (0.65 s), chosen by the creator and used unmodified.
- Combines a deep ancestral resonance with the call of a peregrine falcon.
- Falcon source recording: *매 (Falco peregrinus Tunstall)* by 국립생물자원관 (National Institute of Biological Resources, Korea),
  licensed under **KOGL Type 1** (Korea Open Government License).
  https://commons.wikimedia.org/wiki/File:매(Falco_peregrinus_Tunstall).ogg

## Anubis — "Uivo do Lobo" + "Uivo do Guardião" (combo vocalization, 50/50, creator's pick 2026-12-20)
- Files: `assets/audio/gods/anubis/Anubis-Uivo-do-Lobo.wav` (0.770 s) and `Anubis-Uivo-do-Guardiao.wav` (0.791 s), both
  <= 0.8 s (creator's limit). `SoundMix.CHARACTER_VOICES["anubis"]` lists both; `_god_voice` (chain >= 4) picks one with
  equal 50% chance on every play on the dedicated `god_voice_player` (SFX bus, pitch 1.0, `GOD_VOICE_DB` 0 dB + channel
  `voice_anubis` — its "Voz - Anúbis" slider in Advanced sound options). The third audition, C "Alcateia do Duat", was
  not shipped.
- Source recording: **"11wolf.wav"** by Data Clock (2022-10-04), licensed **CC BY 4.0**, via Wikimedia Commons:
  https://commons.wikimedia.org/wiki/File:11wolf.wav (license: https://creativecommons.org/licenses/by/4.0/).
  Changes were made (both files derive from it): trimmed to the strongest 0.77 s of the howl, high-pass 85 Hz, presence
  lift 1.3-3.8 kHz and short fades (A); the same stretch (0.56 s) pitched down 4 semitones (0.70 s) + 40-64 Hz sub boom,
  rumble and a short dark echo (B). Script: `tools/audio/anubis_voice_v3_sfx.py`; review page:
  `docs/art-previews/anubis-voz-combo-v3-2026-12-20/index.html` (round 3; rounds 1 and 2 are linked from there).
- Tests: `tests/test_anubis_voice.gd` (20 ok) and `tests/test_sound_mix.gd` (45 ok).

## Character-selection themes (Gods screen, creator's pack 2026-12-20)
- Files: `assets/audio/themes/theme_ra.mp3` (1:17, 104 BPM, barqueiro ensolarado e gingado) and
  `assets/audio/themes/theme_anubis.mp3` (1:21, 108 BPM, guia severo de lanterna), copied byte-identical from the
  creator's pack `egistone-themes-selecao-volume-igualado.zip` (MP3 192 kbps, stereo, 48 kHz, instrumental, no
  vocals; loudness-matched across the five pack tracks at about -11.3 to -11.7 LUFS; not cut, normalized or
  reprocessed). The pack lists no external artist or license.
- Playback (creator's answers 2026-12-20): plays while the god is highlighted on the Gods screen, on the existing
  Music bus (Settings > Music volume applies; no separate channel in Advanced sound options), pitch 1.0, own gain
  0 dB. Switching the highlighted god crossfades in 0.4 s. Each theme plays once (`loop = false`) and stays silent
  at the end until the highlighted god changes; leaving the Gods screen (back) or confirming the god fades it out.
- Planned, not shipped (docs only): Isis (`theme_isis.mp3`, 120 BPM), Set (`theme_set.mp3`, 115 BPM) and Sobek
  (`theme_sobek.mp3`, 82 BPM) for when they become playable.
- Tests: `tests/test_theme_music.gd` (61 ok): MD5 identical to the pack, lengths, loop off, Ra/Anubis-only map,
  live gods screen with crossfade, silence for planned gods, end-of-track silence, no restart on rebuild, fade-out
  on back/confirm, Music volume through the bus.

## Playback rule (scripts/game_3d.gd)
`SoundMix.CHARACTER_VOICES` maps god id -> WAV path, or an array of WAV paths for equal-chance variants (Anubis: 50/50). `_god_voice(chain_level)` is called from `_on_cleared`
before the stone note; plays when `chain_level >= GOD_VOICE_MIN_CHAIN` (4), on the SFX bus, pitch 1.0, never overlapping
itself (cooldown = clip length). `GOD_VOICE_DB` = 0 dB is provisional: relative volume awaits the creator.

## Spell / UI sounds (assets/audio/ui, creator-selected, unmodified)
All play through `scripts/ui/ui_sfx.gd` (`UiSfx`) on the SFX bus at 0 dB, imported as PCM (no lossy compression).
Control-A-Repeat.wav was an audition preview and is not shipped.

| Sound | File | Integration point |
|---|---|---|
| Spell fully charged | Charge-B | `game_3d._spell_audio_watch()`: once per transition to 100% |
| Drawing gesture | Stroke-D (x0.6) | `_on_aim_input` (finger movement) / `_end_aim_ui` (stop); body looped at samples 5085-21184, tail on release |
| Cooldown complete | Ready-B | `_spell_audio_watch()`: once when the failure cooldown ends |
| Chain finished | ChainEnd-D | `_on_chain_finished()`: chain >= 2 (`CHAIN_END_MIN_CHAIN`), waits for Ra's falcon call |
| Upgrade cards | Cards-A | `_open_upgrade_modal()`: one WAV; timing is still the old flip's (knocks at 0.5 / 0.68 / 0.86 s), pending re-time for the Option C light sweep; faded before a knock with no card |
| Pause opens | Pause-C | `_toggle_pause()` (paused) |
| Resume | Resume-C | `_toggle_pause()` (unpaused); not on pause submenus |
| Settings opens | Settings-C | `menu._build_settings()` (not on rebuild) and `game_3d._open_quick_settings()` |
| Settings control | Control-A | slider steps, toggles, option pickers; 45 ms minimum gap, 3 voices |

Tests: `tests/test_ui_sfx.gd` (headless, `-- --fresh`); recording probe: `tests/probe_ui_sfx.gd`.

## Synthesized SFX (assets/audio/duat)
Generated from scratch (no samples). The match/chain set comes from `tools/audio/duat_sfx.py`.
The drawing-grade sounds are **set A (harp & wood)**, chosen by the creator on 2026-12-16 from the three auditioned
sets in `tools/audio/drawing_grade_sfx.py` (`docs/art-previews/drawing-grade-sfx/`): `grade_miss.wav` (two falling
wooden thuds, 0.62 s), `grade_nice.wav` (single damped harp pluck, 0.55 s), `grade_good.wav` (rising fifth D4 → A4
with a soft bell, 0.78 s) and `grade_perfect.wav` (A4–C5–E5–A5 harp arpeggio with bell shimmer, 1.15 s). They are
played by `game_3d._grade_callout()`: miss ("better drawings, more points!"), NICE (+100), GOOD (+500), PERFECT (+1000).

Sun Beam (spell 2) has its own chosen three-part set (creator, 2026-12-16; `tools/audio/sun_beam_sfx.py`,
`docs/art-previews/sun-beam-sfx/`). **Chosen and wired**:
- Fire **Option B "Laser grave afinando"** (9th fire batch) as `sun_beam_fire.wav` — 1.34 s, laser that slides
  down continuously and narrows to the end, modeled on the creator's `laser.mp3` reference: f0 640 → 104 Hz,
  moving resonance ~1856 → 208 Hz, growl 43 Hz + sub-octave, vibrato up to ±2.4%, noisy ignition burst; RMS 0.205,
  crest 4.1, power centroid 333 Hz, 0.2% above 3.5 kHz. Played by `sun_beam_fx._climax()` at pitch 1.0 / 0 dB,
  replacing the old `sun_full` at 0.85 (which stays in the folder for other references).
- Charge **Option C** as `sun_beam_charge.wav` (starts, rises 0.7 s, then loops the constant 1.0 s body while
  aiming; `sun_beam_fx.charge_start/charge_stop()`, stops at the beam climax, paused with the game; constant
  bed at -6 dB).
- Floor hit **Option A** ("light explosion") as `sun_beam_impact.wav` (played when the beam head reaches the
  floor, replacing `shatter`; -1 dB).

The Divine Light (spell 3, pyramid) cast sound is **Option A "Luz morna"**, chosen by the creator on 2026-12-16 from
the warm fourth batch in `tools/audio/divine_light_sfx.py` (`docs/art-previews/divine-light-sfx/`):
`divine_light.wav` (0.80 s, warm G-major chord G4–B4–D5–G5 with soft vibrato and an airy swell, power centroid
~530 Hz, nothing above 2.5 kHz). Played at the cast by `game_3d._cast_drawing_spell()` / `demo_divine_light()`;
matches under Divine Light keep their own `sun_ding`.
