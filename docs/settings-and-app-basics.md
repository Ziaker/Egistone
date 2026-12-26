# Egistone — Settings, localization and mobile app basics (spec)

> Creator requirements (2026-12-06, relayed from a side chat):
> 1. *"deixe absolutamente tudo em inglês e implemente também outras coisas básicas de configuração que um
>    aplicativo jogo de celular tem como idioma automático e outras coisas, pesquisa por elas"*
> 2. *"adicione também 888 achievements"* — official target 888 by 1.0; 488 implemented today (551 before the Journey rework of 2026-12-21; 870 before the 2D
>    purge of 2026-12-20; see §5)
>
> **English is the source language** of the project: UI text, data, docs, code comments, identifiers, test
> messages and captured screens. Other languages are translations of the English strings.

> **Rule (creator, 2026-12-20): every ambiguity is a question — ask the creator, one question per decision; never assume.**

## 1. Research summary (what platform guidance says)

| Source | Rule we adopt |
|---|---|
| [Apple HIG — Designing for games](https://developer.apple.com/design/human-interface-guidelines/designing-for-games.md) | Ship good defaults: a player must be able to start without touching Settings. |
| [Apple HIG — Settings](https://developer.apple.com/design/human-interface-guidelines/settings.md), [Accessibility](https://developer-rno.apple.com/design/human-interface-guidelines/foundations/accessibility) | Respect system-wide settings (Reduce Motion, larger text, language); don't duplicate them needlessly — in-game options *follow* the system value by default. |
| [Apple HIG — Playing audio](https://developer.apple.com/design/human-interface-guidelines/playing-audio.md) | Use the system interruption behavior; decide whether to resume after an interruption (we pause and wait for the player); pause when headphones disconnect. |
| [Apple HIG — Playing haptics](https://developer-mdn.apple.com/design/human-interface-guidelines/patterns/playing-haptics) | Use haptics consistently and sparingly, only for significant moments; always allow turning them off. |
| [Android — Per-app language preferences](https://developer.android.com/guide/topics/resources/app-languages) | Declare supported locales (`localeConfig`) so the system per-app language picker works on Android 13+; keep an in-app picker for older versions. |
| [Google Play — Account/data deletion](https://support.google.com/googleplay/android-developer/answer/13327111?hl=en) | If accounts ever exist, a deletion path is mandatory; today we have no accounts, but offer "Delete all local data". |
| [Game Accessibility Guidelines — basic](https://gameaccessibilityguidelines.com/basic/), [Xbox Accessibility Guidelines](https://learn.microsoft.com/en-us/gaming/accessibility/guidelines), [Unity accessibility basics](https://unity.com/blog/video-game-accessibility-basics) | Readable default text + text size option; never convey information by color alone (symbols differ by shape); option to reduce/disable screen shake; avoid flashing patterns (photosensitivity, XAG 118). |

## 2. Language (auto + manual)

- **First launch:** `OS.get_locale_language()` → if it is a supported language, use it; otherwise **English**.
- Setting **Language**: `System default` (follows the device) / `English` / `Português (Brasil)`. Changing it
  applies immediately (`TranslationServer.set_locale`) and re-labels every screen.
- Implementation: every user-facing string is a key looked up through Godot `tr()`; translations live in
  `locale/strings.csv` (columns `keys,en,pt_BR`). The CSV is kept as a plain file (`strings.csv.import` uses the
  `keep` importer) and parsed at startup by `scripts/locale.gd`, so it works the same in the editor, headless
  tests and exports. English column is mandatory; `tests/test_meta.gd` fails if any key misses a column or if a
  `tr("KEY")` in the scripts has no row.
- Numbers use the locale's digit grouping; no text baked into images.

## 3. Settings screen (grouped)

| Group | Option | Default | Godot implementation |
|---|---|---|---|
| **Audio** | Master / Music / Effects volume sliders | 80 / 70 / 80 % | `AudioServer.set_bus_volume_db` with `linear_to_db` on buses Master, Music, SFX |
| | Advanced sound options: one slider (0–100%) for every sound heard in a run, one per character voice from `SoundMix.CHARACTER_VOICES`, with a search field filtering by name/group | 100 % each (base match note already 30% lower) | per-channel gain stored in Settings as `snd_<id>`, added on top of the sound's own base mix; Master / Music / Effects and Mute all still apply. The Shop group (9 channels `shop_*`, Feira do Nilo) comes from `scripts/ui/shop_feira_fx.gd` / `assets/audio/shop` |
| | Mute all | off | `AudioServer.set_bus_mute(0, ...)` |
| | Keep other apps' music (music off while another app plays) | on | Android/iOS audio session placeholder; in-game music bus muted when the flag is on and the OS reports external playback (export-time plugin) |
| **Gameplay** | Screen shake intensity 0–100 % | 100 % | multiplies trauma |
| | Reduce motion (no shake, shorter transitions) | follows system | |
| | Reduce flashes (no full-screen flash, ≤ 3 flashes/s always) | off | |
| | Haptics / vibration | on | `Input.vibrate_handheld(ms, amplitude)` |
| | Colorblind-safe tiles (stronger symbol contrast, patterns per symbol) | off | tile texture variant |
| | Text size: Normal / Large / Extra large | Normal | theme font size multiplier 1.0 / 1.15 / 1.3 |
| | Night mode colour: Purple / Blue / Brown | Purple | used while night mode is on; the half moon in the header of the paper screens turns it on and off (`night_mode`, off by default) |
| **Performance** | Frame rate: 30 / 60 FPS | 60 | `Engine.max_fps` |
| | Battery saver (30 FPS, fewer particles, no paper-grain shader) | off | |
| | Keep screen awake during a run | on | `DisplayServer.screen_set_keep_on(true)` while playing |
| **Notifications** | Daily run reminder | off | placeholder until export (local notification plugin) |
| **Language** | System default / English / Português (Brasil) | System default | see §2 |
| **Privacy & data** | Personalized ads (consent) | asked on first launch where required | GDPR/UMP consent placeholder; ads stay rewarded-only |
| | Privacy policy, Terms of service | links | `OS.shell_open(url)` |
| | Age gate (birth year on first launch, for ad personalization) | — | placeholder screen |
| | Backup progress (export save to a file) / Restore | — | copies `user://save.json` |
| | Cloud save | placeholder | Play Games Services / Game Center at export |
| | Reset progress | — | two-step confirm |
| | Delete all local data | — | two-step confirm, then quits to title |
| **Support** | Replay tutorial | — | |
| | Rate the game | — | store page link placeholder |
| | Contact support | — | `mailto:` placeholder |
| | Restore purchases | placeholder | no purchases in this version |
| | Credits & licenses | — | game credits, OFL font licenses, GitHub skill licenses (`.claude/skills/SOURCES.md`), museum CC0 image credits |
| | Version and build number | — | `ProjectSettings application/config/version` + build date |

## 4. App lifecycle and device

- **Portrait lock** (`display/window/handheld/orientation = portrait`).
- **Safe areas / notches:** `scripts/ui/screen_fit.gd` turns `DisplayServer.get_display_safe_area()` into top/bottom
  margins (phones only, 0 elsewhere, never more than the height beyond 1280). HUD cards, portrait and menu headers
  start below the cutout; menu footers stay above the bottom bar.
- **Tall screens (creator, 2026-12-21):** the board sits in the middle of the extra height (option B) at the same
  block size; walls, sand and window veils reach the edges, menu lists use the full height and the run's windows
  are centred. The layout follows a change of screen size. Test: `tests/test_tall_screen.gd`.
- **Back button (Android) / `ui_cancel`:** `NOTIFICATION_WM_GO_BACK_REQUEST` → in a run: pause menu; in the pause: out of
  Powers or Settings, then back to the run; in a sub-screen: go back one screen; on the title screen: "Quit Egistone?" confirm. Project setting
  `application/config/quit_on_go_back = false`.
- **Interruptions:** `NOTIFICATION_APPLICATION_FOCUS_OUT` / `PAUSED` → pause the run, duck/mute audio;
  on return the pause menu is shown (never auto-resume a run, not even when Continue had just been touched). During the entrance the pause menu opens when it
  ends; live mode never pauses by itself; the mute on focus loss applies to phones only.
- **Save safety:** profile, settings and runs are saved atomically (write a temp file, keep the previous one as
  `.bak`, rename); a missing or corrupted file is read back from the temp or `.bak` copy. Run state saved every 3 s
  while playing, on pause, on quitting and on focus loss. Test: `tests/test_interruption.gd`.

## 5. Achievements — 926 implemented (creator, 2026-12-26)

> **2026-12-26:** the total is **926**, 782 within reach: the 10 of spinning the Altar left the game with the draw ("Tirar as 10").

> **2026-12-23:** the total is **936**: the 888 plus the 48 of Horus (12 + 12 score, 8 chain, 6 combo, 10 phases). 792 can be earned
> today (Set became playable on 2026-12-25); 144 wait for the three gods not playable yet. The count by family is pinned in `tests/test_achievements_888.gd`; the table
> below is the older list of 488.

- Data-driven generator (`scripts/achievements.gd`) builds the list from families × tiers; **count is pinned
  by the test** (551 after the 2D purge of 2026-12-20 removed the 4 gods without art, the item/power families
  and the secret families that only the 2D game wrote). The creator's official target remains **888 by the 1.0
  release**: the missing entries come back as content not yet in the game (gods, items/powers if they return,
  secrets) is added. Each entry: `id`, `name_key`, `desc_key`, `condition`
  (`stat`, `target`, optional `god`/`mode`/`region`), `reward_gold`, `tier`, `hidden`.
- Families (target counts):

| Family | Scope | Tiers (targets after the 2026-12-19 rebalance) | Count |
|---|---|---|---|
| Best score in one run | per mode (Endless, Daily) × per god (5) | 12 (1,500 → 110,000) | 120 |
| Total score (lifetime) | global | 24 (8,000 → 22,000,000) | 24 |
| Longest chain | per god (5) | 8 (x3 → x10) | 40 |
| Biggest combo | per god (5) | 6 (6 → 18 tiles) | 30 |
| Tiles cleared per symbol | 6 symbols | 12 (100 → 11,000) | 72 |
| Journey stars | per region: Ra 6 (2 → 12 stars), Anubis 6 (2 → 12), Duat 3 (1 → 3) | 6 / 6 / 3 | 15 |
| Journey stages cleared | global | 9 stages (one per stage) | 9 |
| Stones cracked | global | 16 (10 → 15,000) | 16 |
| Relics collected (distinct) / picked (total) | global | 10 (3 → 28) + 16 (10 → 2,600) | 26 |
| Phases reached in Endless | per god (5) | 10 (4 → 32) | 50 |
| Daily run streak / daily runs played | global | 12 (3 → 180 days) + 12 (5 → 550) | 24 |
| Runs played | global | 20 (5 → 2,500) | 20 |
| Gold earned (lifetime) | global | 20 (250 → 360,000) | 20 |

| Ascension levels cleared | 3 levels × phases | 4 (phases 5 / 8 / 11 / 14) | 12 |
| **Total** | | | **488** |

- **Rebalance (2026-12-19, creator):** "any little thing" was unlocking an achievement — first tiers used to be 1 item / 1 power / 1 scale / 1 relic / first run / phase 2 / 1-star etc. The tier arrays in `scripts/achievements.gd` now start a few sessions in (see the table) and scale up; counts, ids pattern, texts and rewards are unchanged.

- Progress lives in the profile save (`achievements: {id: unlocked_unix_time}` + the lifetime stats they read).
- **Achievements screen:** filters (All / Unlocked / Locked / per god / per mode), overall progress bar
  (`n / 488`), each row shows progress toward the target.
- **Unlock toast:** non-blocking banner at the top (stacked, max 3 visible), sound cue, gold credited at once. During play an unlock appears only as this toast; when a free run ends and the summary opens, any toast still in flight is cleared and the run's achievements are listed in the summary as gold **ribbons** below the record line (tier seal with Roman level, title, reward): a compact ribbon deck with a second ribbon peeking plus a bouncing down-arrow that opens a scrollable stone panel with every ribbon of the run (wheel / drag / touch). Single achievement → centred ribbon, no arrow. `scripts/ui/results_achievements.gd`, hooked in `game_3d._show_results()`; tests `tests/test_ach_ribbons.gd` (33 ok).
- **Tests:** count == 488; ids unique; every name/description key exists in English; every condition targets a
  stat that the game actually increments and a reachable value (target ≤ theoretical max per stat).

## 6. Out of scope until the Android/iOS export

Real ad SDK + UMP consent, local notifications, cloud save, store rating API, IAP restore. Each has a
placeholder entry point so wiring it later does not change the UI.
