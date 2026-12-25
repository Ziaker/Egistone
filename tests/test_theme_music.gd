extends SceneTree
## Character-selection themes (scripts/menu.gd, creator 2026-12-20): Ra, Anubis and Set ship their themes now; Isis
## and Sobek stay planned (no files). Headless:
## godot --headless --path . -s res://tests/test_theme_music.gd -- --fresh
## Checks the 3 shipped MP3s (unmodified, durations, loop off), the theme map, and the live gods screen: plays the
## highlighted god on the Music bus, ~0.4 s crossfade on every switch, silence for gods without a theme, stays silent
## once a theme ends, no restart on rebuild, fade-out on back and on confirming the god, Music volume applies.
## Tween waits poll for conditions instead of sampling fixed instants, so a slow windowed frame cannot fake a failure.

const THEMES_DIR := "res://assets/audio/themes/"
const PATH_RA := "res://assets/audio/themes/theme_ra.mp3"
const PATH_ANUBIS := "res://assets/audio/themes/theme_anubis.mp3"
const PATH_SET := "res://assets/audio/themes/theme_set.mp3"
const MD5_RA := "eae6aeab456e3d04179817f7a8aeee43"
const MD5_ANUBIS := "f3eafdbf71b6b88c173c20a374222bfe"
const MD5_SET := "6b6abd680e2e0fe175c9f62f6f661683"
const DUR_RA := 76.846
const DUR_ANUBIS := 80.800
const DUR_SET := 80.104333
const TIMEOUT_S := 150.0

var passes := 0
var fails := 0
var menu
var settings

var MenuScript


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


## Polls `cond` every 20 ms until it holds or `max_s` elapses (frames can hitch in a real window).
func _until(cond: Callable, max_s: float) -> bool:
	var t := 0.0
	while t < max_s:
		if cond.call():
			return true
		await _wait(0.02)
		t += 0.02
	return cond.call()


func _initialize() -> void:
	create_timer(TIMEOUT_S, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_theme_music")
		quit(2))
	_run.call_deferred()


## Opens a menu screen and waits until it replaced the old one: the swap happens in the middle of the wipe, and the title
## already plays the theme of the god, so the theme alone does not tell that the new screen is there.
func _open_screen(screen_name: String) -> bool:
	var old: int = menu.screen.get_instance_id()
	menu.open(screen_name)
	return await _until(func() -> bool:
		return menu.screen.get_instance_id() != old and not menu.wipe.visible, 3.0)


## Steps the fade of a player to its middle by hand and lets it go on; returns the gain there, -1 with no fade running. The fades
## follow the wall clock, so one slow frame of a busy PC can be as long as a whole fade and polling would never see it.
func _half_fade(i: int, dur: float) -> float:
	var tw: Tween = menu._theme_tweens[i] if i >= 0 else null
	if tw == null:
		return -1.0
	tw.pause()
	tw.custom_step(dur * 0.5)
	tw.play()
	return float(menu._theme_gain[i])


func _path_of(p: AudioStreamPlayer) -> String:
	if p == null or p.stream == null:
		return ""
	return p.stream.resource_path


func _theme_playing() -> bool:
	if menu == null:
		return false
	for p in menu._themes:
		if (p as AudioStreamPlayer).playing:
			return true
	return false


func _run() -> void:
	await process_frame
	MenuScript = load("res://scripts/menu.gd")
	settings = root.get_node("Settings")
	settings.reset_to_defaults()
	settings.set_value("language", "en")
	var save = root.get_node("Save")
	var data = root.get_node("Data")
	save.selected_god = "ra"
	await _wait(0.05)

	# 1. the three shipped themes: byte-identical to the creator's pack, unmodified, loop off
	check(FileAccess.file_exists(PATH_RA) and FileAccess.file_exists(PATH_ANUBIS) and FileAccess.file_exists(PATH_SET),
		"theme_ra.mp3, theme_anubis.mp3 and theme_set.mp3 are in assets/audio/themes")
	check(FileAccess.get_md5(PATH_RA).to_lower() == MD5_RA, "theme_ra.mp3 is byte-identical to the pack file (MD5)")
	check(FileAccess.get_md5(PATH_ANUBIS).to_lower() == MD5_ANUBIS, "theme_anubis.mp3 is byte-identical to the pack file (MD5)")
	check(FileAccess.get_md5(PATH_SET).to_lower() == MD5_SET, "theme_set.mp3 is byte-identical to the pack file (MD5)")
	for planned in ["isis", "sobek"]:
		check(not FileAccess.file_exists(THEMES_DIR + "theme_" + planned + ".mp3"),
			"theme_%s.mp3 is not shipped (planned only, no file in the project)" % planned)
	check(MenuScript.THEMES.size() == 3 and MenuScript.THEMES.get("ra") == PATH_RA and MenuScript.THEMES.get("anubis") == PATH_ANUBIS
		and MenuScript.THEMES.get("set") == PATH_SET, "menu theme map has exactly Ra, Anubis and Set")
	check(not MenuScript.THEMES.has("isis") and not MenuScript.THEMES.has("sobek"),
		"Isis and Sobek have no theme mapping yet")
	check(is_equal_approx(MenuScript.THEME_CROSSFADE, 0.4), "crossfade constant is 0.4 s (%.2f)" % MenuScript.THEME_CROSSFADE)
	var sr: AudioStreamMP3 = load(PATH_RA)
	var sa: AudioStreamMP3 = load(PATH_ANUBIS)
	var ss: AudioStreamMP3 = load(PATH_SET)
	check(sr != null and sr is AudioStreamMP3 and sa != null and sa is AudioStreamMP3 and ss != null and ss is AudioStreamMP3,
		"all three files import as AudioStreamMP3")
	if sr != null and sa != null and ss != null:
		check(absf(sr.get_length() - DUR_RA) < 0.15, "Ra theme length %.2f s (expected %.2f)" % [sr.get_length(), DUR_RA])
		check(absf(sa.get_length() - DUR_ANUBIS) < 0.15, "Anubis theme length %.2f s (expected %.2f)" % [sa.get_length(), DUR_ANUBIS])
		check(absf(ss.get_length() - DUR_SET) < 0.15, "Set theme length %.2f s (expected %.2f)" % [ss.get_length(), DUR_SET])
		check(not sr.loop and not sa.loop and not ss.loop, "all three import with loop off")

	# 2. menu starts on the title playing the selected god's theme (Ra) with fade-in
	menu = MenuScript.new()
	root.add_child(menu)
	check(menu._themes.size() == 2, "menu owns 2 theme players for the crossfade")
	var music_bus := AudioServer.get_bus_index("Music")
	check(music_bus >= 0, "Music bus exists")
	for p in menu._themes:
		check((p as AudioStreamPlayer).bus == "Music", "theme player is routed to the Music bus")
	var title_on: bool = await _until(func() -> bool:
		return menu.stack.is_empty() and menu._theme_god == "ra" and menu._theme_active >= 0 \
			and (menu._themes[menu._theme_active] as AudioStreamPlayer).playing \
			and absf((menu._themes[menu._theme_active] as AudioStreamPlayer).volume_db) < 0.05, 3.0)
	check(title_on, "title screen plays the selected god's theme (Ra) faded in to 0 dB")
	var title_idx: int = menu._theme_active
	var ptitle: AudioStreamPlayer = menu._themes[title_idx] if title_idx >= 0 else null
	var title_pos0: float = ptitle.get_playback_position() if ptitle != null else -1.0

	# 3. opening the gods screen keeps the selected god's theme (Ra) playing seamlessly without restart
	var swapped: bool = await _open_screen("gods")
	var opened: bool = swapped and await _until(func() -> bool:
		return menu.stack.back() == "gods" and menu._theme_god == "ra" and menu._theme_active >= 0 \
			and (menu._themes[menu._theme_active] as AudioStreamPlayer).playing \
			and absf((menu._themes[menu._theme_active] as AudioStreamPlayer).volume_db) < 0.05, 3.0)
	check(opened, "gods screen is open with Ra's theme faded in to 0 dB")
	check(menu.stack.back() == "gods", "gods screen is on top of the stack")
	check(menu._theme_god == "ra" and menu._theme_active == title_idx, "opening gods keeps the same theme player when god matches")
	var ra_idx: int = menu._theme_active
	var pra: AudioStreamPlayer = menu._themes[ra_idx] if ra_idx >= 0 else null
	var kept_from_title: bool = await _until(func() -> bool:
		return pra != null and pra.playing and pra.get_playback_position() > title_pos0 + 0.05, 1.5)
	check(kept_from_title, "Ra theme continues playing from title to gods without restart")
	check(_path_of(pra) == PATH_RA, "the playing stream is theme_ra.mp3")
	check(pra != null and absf(pra.volume_db - 0.0) < 0.05, "Ra theme faded in to 0 dB on the Music bus (%.2f dB)" % (pra.volume_db if pra != null else 99.0))
	check(pra != null and is_equal_approx(pra.pitch_scale, 1.0), "theme plays at pitch 1.0 (no pitch/speed change)")
	check(pra != null and pra.stream is AudioStreamMP3 and not (pra.stream as AudioStreamMP3).loop, "the loaded theme keeps loop off (plays once then stays silent)")
	if ra_idx >= 0:
		var other: AudioStreamPlayer = menu._themes[1 - ra_idx]
		check(not other.playing, "the other player stays silent while only one theme is shown")

	# 4. Music volume slider in Settings applies through the bus (theme's own gain stays 0 dB)
	settings.set_value("volume_music", 0.5)
	await process_frame
	check(absf(AudioServer.get_bus_volume_db(music_bus) - linear_to_db(0.5)) < 0.02,
		"Music volume 50%% sets the Music bus to -6.02 dB (%.2f dB)" % AudioServer.get_bus_volume_db(music_bus))
	check(pra != null and absf(pra.volume_db - 0.0) < 0.05, "theme player gain itself is unchanged (0 dB); the Music bus turns it down")
	settings.set_value("volume_music", 0.7)
	await process_frame

	# 5. switching the highlighted god to Anubis crossfades (~0.4 s) instead of a hard cut
	menu.gods_view = "anubis"
	menu._show(menu._build_gods(), false)
	var an_idx: int = menu._theme_active
	var pan: AudioStreamPlayer = menu._themes[an_idx] if an_idx >= 0 else null
	check(menu._theme_god == "anubis" and an_idx >= 0 and an_idx != ra_idx, "highlighting Anubis switches the theme layer to the other player")
	check(pan != null and pan.playing and _path_of(pan) == PATH_ANUBIS, "Anubis theme starts from the beginning")
	check(pra != null and pra.playing, "Ra theme keeps playing at the start of the crossfade (no hard cut)")
	check(pan != null and pan.volume_db < -30.0, "Anubis theme starts near silence (%.2f dB)" % (pan.volume_db if pan != null else 0.0))
	var g_out := _half_fade(ra_idx, MenuScript.THEME_CROSSFADE)
	var g_in := _half_fade(an_idx, MenuScript.THEME_CROSSFADE)
	check(absf(g_out - 0.5) < 0.01 and pra.playing and absf(pra.volume_db - linear_to_db(0.5)) < 0.2, "mid-crossfade Ra is fading down (gain %.2f)" % g_out)
	check(absf(g_in - 0.5) < 0.01 and pan.playing and absf(pan.volume_db - linear_to_db(0.5)) < 0.2, "mid-crossfade Anubis is fading up (gain %.2f)" % g_in)
	var settled: bool = await _until(func() -> bool:
		return pan != null and pan.playing and absf(pan.volume_db) < 0.05 and pra != null and not pra.playing, 2.5)
	check(settled, "Anubis reaches full theme gain and Ra's player stops within 2.5 s")
	check(pra != null and not pra.playing and float(menu._theme_gain[ra_idx]) == 0.0, "after the crossfade Ra's player is stopped at gain 0")

	# 6. switching to a god without a shipped theme (Isis) fades out to silence
	menu.gods_view = "isis"
	menu._show(menu._build_gods(), false)
	check(menu._theme_god == "isis" and not menu._theme_god in MenuScript.THEMES, "highlighting Isis loads no theme")
	var g_isis := _half_fade(an_idx, MenuScript.THEME_CROSSFADE)
	check(absf(g_isis - 0.5) < 0.01 and pan.playing and pan.volume_db < -0.5,
		"Anubis theme is fading out on switching to Isis (%.2f dB)" % (pan.volume_db if pan != null else 0.0))
	var silent: bool = await _until(func() -> bool:
		return not _theme_playing() and float(menu._theme_gain[0]) == 0.0 and float(menu._theme_gain[1]) == 0.0, 2.5)
	check(silent, "after the fade Isis leaves complete silence")
	check(menu._theme_active == -1, "no active theme player while a planned god is highlighted")

	# 7. switching back to Ra restarts Ra from the beginning
	menu.gods_view = "ra"
	menu._show(menu._build_gods(), false)
	var ra_on: bool = await _until(func() -> bool:
		return menu._theme_active >= 0 \
			and _path_of(menu._themes[menu._theme_active]) == PATH_RA \
			and (menu._themes[menu._theme_active] as AudioStreamPlayer).playing \
			and absf((menu._themes[menu._theme_active] as AudioStreamPlayer).volume_db) < 0.05, 2.5)
	var ra_idx2: int = menu._theme_active
	var pra2: AudioStreamPlayer = menu._themes[ra_idx2] if ra_idx2 >= 0 else null
	check(menu._theme_god == "ra" and pra2 != null and pra2.playing and _path_of(pra2) == PATH_RA,
		"highlighting Ra again plays Ra's theme")
	check(ra_on, "Ra fades back in to 0 dB after the crossfade")
	check(pra2 != null and pra2.get_playback_position() < 1.5 and pra2.get_playback_position() > 0.05,
		"Ra restarts from the beginning (position %.2f s)" % (pra2.get_playback_position() if pra2 != null else -1.0))

	# 8. rebuilding the screen on the same god (e.g. language change) does not restart the theme
	var pos0: float = pra2.get_playback_position() if pra2 != null else -1.0
	menu._rebuild()
	var kept: bool = await _until(func() -> bool:
		return pra2 != null and pra2.playing and pra2.get_playback_position() > pos0 + 0.1, 1.5)
	check(menu.stack.back() == "gods" and menu._theme_god == "ra", "language rebuild stays on the gods screen with Ra")
	check(kept, "same god after rebuild keeps playing without restart (%.2f s onward)" % pos0)

	# 9. at the end of the track it stays silent (no restart) until the highlighted god changes
	if pra2 != null:
		pra2.seek(maxf(0.0, pra2.stream.get_length() - 0.25))
	var ended: bool = await _until(func() -> bool:
		return pra2 != null and not pra2.playing, 2.5)
	check(ended, "theme stops when it reaches the end")
	await _wait(0.4)
	check(pra2 != null and not pra2.playing and menu._theme_god == "ra" and not _theme_playing(),
		"after ending it stays silent on the same god (no loop/restart)")
	menu.gods_view = "anubis"
	menu._show(menu._build_gods(), false)
	var an_after: bool = await _until(func() -> bool:
		return menu._theme_active >= 0 and _path_of(menu._themes[menu._theme_active]) == PATH_ANUBIS \
			and (menu._themes[menu._theme_active] as AudioStreamPlayer).playing \
			and absf((menu._themes[menu._theme_active] as AudioStreamPlayer).volume_db) < 0.05, 2.5)
	check(an_after, "changing the god after a finished theme starts the new god's theme")
	menu.gods_view = "ra"
	menu._show(menu._build_gods(), false)
	var ra_again: bool = await _until(func() -> bool:
		return menu._theme_active >= 0 and _path_of(menu._themes[menu._theme_active]) == PATH_RA \
			and (menu._themes[menu._theme_active] as AudioStreamPlayer).playing \
			and absf((menu._themes[menu._theme_active] as AudioStreamPlayer).volume_db) < 0.05, 2.5)
	check(ra_again, "returning to Ra after a finished theme starts it again from the beginning")

	# 10. back to the title keeps the selected god's theme playing; opening another menu screen fades it out
	var prb: AudioStreamPlayer = menu._themes[menu._theme_active]
	var bi: int = menu._theme_active
	var pos_back: float = prb.get_playback_position()
	menu.back()
	var kept_on_title: bool = await _until(func() -> bool:
		return menu.stack.is_empty() and menu._theme_god == "ra" and menu._theme_active == bi \
			and prb.playing and prb.get_playback_position() > pos_back + 0.05, 2.5)
	check(kept_on_title, "back from gods to title keeps Ra's theme playing without restart")
	menu.open("settings")
	check(menu._theme_god == "", "opening settings releases the theme state immediately")
	check(absf(_half_fade(bi, MenuScript.THEME_LEAVE_FADE) - 0.5) < 0.01 and prb.playing, "opening settings starts the fade-out immediately (player still sounding)")
	var stopped: bool = await _until(func() -> bool:
		return not prb.playing and float(menu._theme_gain[bi]) == 0.0, 2.5)
	check(stopped, "theme is stopped after opening settings")
	menu.back()
	var back_title_on: bool = await _until(func() -> bool:
		return menu.stack.is_empty() and menu._theme_god == "ra" and menu._theme_active >= 0 \
			and (menu._themes[menu._theme_active] as AudioStreamPlayer).playing \
			and absf((menu._themes[menu._theme_active] as AudioStreamPlayer).volume_db) < 0.05, 3.0)
	check(back_title_on, "returning from settings to title fades Ra's theme back in")

	# 11. confirming the highlighted god (Play as Ra) fades out during the screen wipe
	swapped = await _open_screen("gods")
	var reopened: bool = swapped and await _until(func() -> bool:
		return menu.stack.back() == "gods" and menu._theme_god == "ra" and menu._theme_active >= 0 \
			and (menu._themes[menu._theme_active] as AudioStreamPlayer).playing \
			and absf((menu._themes[menu._theme_active] as AudioStreamPlayer).volume_db) < 0.05, 3.0)
	check(reopened, "gods screen reopened with Ra's theme faded in")
	var act: Button = null
	for ch in menu.screen.get_children():
		if ch is Button:
			act = ch   # arrows first, the action ribbon last
	check(act != null and act.text == (TranslationServer.translate("GODS_PLAY_WITH") % data.god_name("ra")),
		"gods screen action button reads Play as Ra (%s)" % (act.text if act != null else "null"))
	var played := [false]
	menu.play_pressed.connect(func(gid: String, daily: bool) -> void:
		if gid == "ra" and not daily:
			played[0] = true)
	var prc: AudioStreamPlayer = menu._themes[menu._theme_active]
	var gi: int = menu._theme_active
	if act != null:
		act.pressed.emit()
	await _wait(0.03)
	check(played[0], "confirming Ra emits play_pressed(ra, false)")
	check(menu._theme_god == "", "confirming releases the theme state")
	var cstop: bool = await _until(func() -> bool:
		return not prc.playing and float(menu._theme_gain[gi]) == 0.0, 1.5)
	check(cstop, "theme stopped by the time the wipe ends (short fade-out)")

	# 12. advanced sound options untouched: themes follow the Music slider, no extra in-run channels
	var SoundMix = load("res://scripts/sound_mix.gd")
	var theme_channels := 0
	for id in SoundMix.ids():
		if String(id).contains("theme"):
			theme_channels += 1
	check(theme_channels == 0, "no theme channel added to Advanced sound options (Music slider controls them)")

	settings.reset_to_defaults()
	menu.queue_free()
	await process_frame
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
