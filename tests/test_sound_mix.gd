extends SceneTree
## Advanced sound options (scripts/sound_mix.gd): catalog, Settings defaults, per-channel gain on playback and the
## Settings > Advanced sound options screen. Run:
## godot --headless --path . -s res://tests/test_sound_mix.gd -- --fresh

const SoundMix = preload("res://scripts/sound_mix.gd")
const SetSounds = preload("res://scripts/fx/set_sounds.gd")
const TIMEOUT_S := 90.0

var passes := 0
var fails := 0
var settings
var loc
var game


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _initialize() -> void:
	var killer := create_timer(TIMEOUT_S, true, false, true)
	killer.timeout.connect(func():
		print("TIMEOUT: test_sound_mix exceeded %.0f s" % TIMEOUT_S)
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	settings = root.get_node("Settings")
	loc = root.get_node("Locale")
	settings.reset_to_defaults()
	_test_catalog()
	game = load("res://scripts/game_3d.gd").new("ra")
	root.add_child(game)
	await _wait(0.5)
	game.demo_reset(5, 6)
	game.board.running = false
	await _wait(0.2)
	await _test_game_playback()
	await _test_voices()
	await _test_modifier_sounds()
	await _test_ui_playback()
	await _test_menu_screen()
	settings.reset_to_defaults()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_catalog() -> void:
	var ids := SoundMix.ids()
	var seen := {}
	var dup := []
	for id in ids:
		if seen.has(id):
			dup.append(id)
		seen[id] = true
	check(dup.is_empty(), "channel ids are unique (%d channels)" % ids.size())
	var grps: Array = SoundMix.groups()
	check(grps.size() == 8, "eight groups in the advanced screen (%d)" % grps.size())
	var miss_def := []
	var labels := ["SET_ADVANCED_SOUND", "SET_ADVANCED_SOUND_NOTE", "SET_SND_SEARCH", "SET_SND_SEARCH_NONE"]
	for g in grps:
		labels.append(String(g["key"]))
		for it in g["items"]:
			labels.append(String(it[1]))
	check(loc.text_in("en", "SND_VOICE_FMT").contains("%s"), "character voice label takes the character's name")
	check(SoundMix.CHARACTER_VOICES.has("ra") and SoundMix.voice_channel("ra") == "voice_ra"
		and ("voice_ra" in ids) and settings.DEFAULTS.has("snd_voice_ra"),
		"character voices come from CHARACTER_VOICES: Ra has its own voice_ra channel and setting")
	check(SoundMix.CHARACTER_VOICES.has("anubis") and SoundMix.voice_channel("anubis") == "voice_anubis"
		and ("voice_anubis" in ids) and settings.DEFAULTS.has("snd_voice_anubis"),
		"Anubis has its own voice_anubis channel and setting (two approved howls)")
	check(SoundMix.CHARACTER_VOICES.has("set") and SoundMix.voice_channel("set") == "voice_set"
		and ("voice_set" in ids) and settings.DEFAULTS.has("snd_voice_set"),
		"Set has its own voice_set channel and setting")
	check(SoundMix.gain("voice_future_character") == 1.0, "a future character voice without a setting yet defaults to 100%")
	for id in ids:
		var key: String = SoundMix.setting(String(id))
		if not settings.DEFAULTS.has(key) or not is_equal_approx(float(settings.DEFAULTS[key]), 1.0):
			miss_def.append(key)
	check(miss_def.is_empty(), "every channel has a 1.0 default in Settings %s" % str(miss_def.slice(0, 4)))
	var miss_en := []
	var miss_pt := []
	for k in labels:
		if loc.text_in("en", k) == "":
			miss_en.append(k)
		if loc.text_in("pt_BR", k) == "":
			miss_pt.append(k)
	check(miss_en.is_empty(), "every advanced sound label has English text %s" % str(miss_en.slice(0, 4)))
	check(miss_pt.is_empty(), "every advanced sound label has Portuguese text %s" % str(miss_pt.slice(0, 4)))
	check(absf(SoundMix.db("match_notes")) < 0.001, "default gain is 100% (0 dB)")
	settings.set_value("snd_match_notes", 0.5)
	check(absf(SoundMix.db("match_notes") - linear_to_db(0.5)) < 0.01, "50%% gain adds %.2f dB" % SoundMix.db("match_notes"))
	settings.set_value("snd_match_notes", 0.0)
	check(SoundMix.db("match_notes") <= -79.9, "0% gain reaches -80 dB")
	settings.set_value("snd_match_notes", 1.0)
	check(SoundMix.sfx_channel("note_07") == "match_notes" and SoundMix.sfx_channel("coin_a1_ching") == "coin_ching"
		and SoundMix.sfx_channel("coin_clink_3") == "coin_clink" and SoundMix.sfx_channel("grade_miss") == "grade_miss",
		"families map to their channel (notes, coin ching/clink, grade)")
	var set_wrong := []
	for part in SetSounds.PARTS:
		var n := "set_" + String(part)
		var want := "shatter" if n.begins_with("set_boss_") or n.begins_with("set_quebra_") or n.begins_with("set_musical_") else "divine_light"
		if SoundMix.sfx_channel(n) != want or not (want in ids):
			set_wrong.append(n)
	check(SetSounds.PARTS.size() == 29 and set_wrong.is_empty(),
		"Set's 29 sounds map to existing shatter / divine_light channels %s" % str(set_wrong.slice(0, 4)))
	var silent := []
	for key in settings.DEFAULTS:
		if String(key).begins_with("snd_") and not String(key).trim_prefix("snd_") in ids:
			silent.append(key)
	check(silent.is_empty(), "every volume in Settings has its slider %s" % str(silent))
	check(SoundMix.ui_channel("chain_end") == "ui_chain_end", "UiSfx keys map to ui_ channels")


func _stop_players() -> void:
	for p in game.sfx_players:
		p.stop()


func _playing_stream(stream: AudioStream) -> AudioStreamPlayer:
	for p in game.sfx_players:
		if p.playing and p.stream == stream:
			return p
	return null


func _test_game_playback() -> void:
	# every WAV the 3D run loads maps to one of the screen's channels (music tracks included)
	var unmapped := []
	var ids := SoundMix.ids()
	for k in game.sfx:
		var ch: String = SoundMix.sfx_channel(String(k))
		if ch == "" or not (ch in ids):
			unmapped.append(k)
	check(unmapped.is_empty(), "every run WAV maps to a channel in the advanced screen %s" % str(unmapped.slice(0, 4)))

	# base match note: 30% quieter than the old -3.0 dB base (x0.70 amplitude)
	check(absf(game.MATCH_NOTE_DB - (-3.0 + linear_to_db(0.7))) < 0.02,
		"base match note is 30%% quieter than -3.0 dB (%.2f dB, x%.2f)" % [game.MATCH_NOTE_DB, db_to_linear(game.MATCH_NOTE_DB + 3.0)])
	var note: AudioStream = game.sfx["note_00"]
	_stop_players()
	game._sfx("note_00", 1.0, game.MATCH_NOTE_DB)
	var p := _playing_stream(note)
	check(p != null and absf(p.volume_db - game.MATCH_NOTE_DB) < 0.01, "match note plays at the reduced base level (%.2f dB)" % (p.volume_db if p != null else 999.0))
	_stop_players()
	settings.set_value("snd_match_notes", 0.5)
	game._sfx("note_00", 1.0, game.MATCH_NOTE_DB)
	p = _playing_stream(note)
	check(p != null and absf(p.volume_db - (game.MATCH_NOTE_DB + linear_to_db(0.5))) < 0.01,
		"match notes slider 50%% lowers the note 6.02 dB (%.2f dB)" % (p.volume_db if p != null else 999.0))
	settings.set_value("snd_match_notes", 1.0)

	# real match: _on_cleared plays note_00 through the same channel and base level
	_stop_players()
	game.board.last_clear_from_move = false
	game.seq_level = 0
	game.seq_timer = 0.0
	var before_score: int = game.score
	game._on_cleared(3, 1, false, Vector2(300, 500), 0)
	p = _playing_stream(note)
	check(p != null and absf(p.volume_db - game.MATCH_NOTE_DB) < 0.01,
		"a real 3-match plays the note through the channel at the reduced base (%.2f dB)" % (p.volume_db if p != null else 999.0))
	check(game.score > before_score, "the match still scores")

	# another family channel: swap
	_stop_players()
	settings.set_value("snd_swap", 0.5)
	game._sfx("swap", 1.0, -4.0)
	p = _playing_stream(game.sfx["swap"])
	check(p != null and absf(p.volume_db - (-4.0 + linear_to_db(0.5))) < 0.01,
		"swap slider 50%% applies on its own base (%.2f dB)" % (p.volume_db if p != null else 999.0))
	settings.set_value("snd_swap", 1.0)

	# coins: ching and clink are separate channels (shipped names and audition variants)
	_stop_players()
	settings.set_value("snd_coin_ching", 0.5)
	settings.set_value("snd_coin_clink", 0.25)
	game._sfx("coin_ching", 1.0, -3.0)
	p = _playing_stream(game.sfx["coin_ching"])
	check(p != null and absf(p.volume_db - (-3.0 + linear_to_db(0.5))) < 0.01, "coin ching uses its channel (%.2f dB)" % (p.volume_db if p != null else 999.0))
	game._sfx("coin_clink_2", 1.0, -7.0)
	p = _playing_stream(game.sfx["coin_clink_2"])
	check(p != null and absf(p.volume_db - (-7.0 + linear_to_db(0.25))) < 0.01, "coin clink uses its channel (%.2f dB)" % (p.volume_db if p != null else 999.0))
	settings.set_value("snd_coin_ching", 1.0)
	settings.set_value("snd_coin_clink", 1.0)

	# character voice channel (Ra; future characters get their own voice_<id> channels)
	game.god_voice_player.stop()
	settings.set_value("snd_voice_ra", 0.5)
	game._god_voice(4)
	check(game.god_voice_player.playing
		and absf(game.god_voice_player.volume_db - SoundMix.db(SoundMix.voice_channel("ra"))) < 0.01,
		"Ra voice slider 50%% lowers the vocalization (%.2f dB)" % game.god_voice_player.volume_db)
	settings.set_value("snd_voice_ra", 1.0)
	game.god_voice_player.stop()

	# music: the run song and calm channels shift the running mix
	var p0: AudioStreamPlayer = game.run_music.players[0]
	game.run_music.play_song("waters_day")
	for i in 240:
		if String(game.run_music.song) == "waters_day":
			break
		await process_frame
	await process_frame
	await process_frame
	var run0: float = p0.volume_db
	settings.set_value("snd_music_run", 0.5)
	await process_frame
	await process_frame
	check(absf((p0.volume_db - run0) - linear_to_db(0.5)) < 0.01,
		"run music slider 50%% lowers its mix 6.02 dB (%.2f)" % (p0.volume_db - run0))
	settings.set_value("snd_music_run", 1.0)
	game.run_music.play_song("calm")
	for i in 240:
		if String(game.run_music.song) == "calm":
			break
		await process_frame
	await process_frame
	await process_frame
	var calm0: float = p0.volume_db
	settings.set_value("snd_music_calm", 0.5)
	await process_frame
	await process_frame
	check(absf((p0.volume_db - calm0) - linear_to_db(0.5)) < 0.01,
		"calm music slider 50%% lowers its mix 6.02 dB (%.2f)" % (p0.volume_db - calm0))
	settings.set_value("snd_music_calm", 1.0)

	# Sun Beam charge bed (own AudioStreamPlayer in scripts/fx/sun_beam_fx.gd)
	game.spell_fx.sun_beam_fx.charge_player.stop()
	settings.set_value("snd_sun_beam_charge", 0.5)
	game.spell_fx.sun_beam_fx.charge_start()
	var want_charge: float = -6.0 + linear_to_db(0.5)   # Sun Beam charge base is -6.0 dB
	check(absf(game.spell_fx.sun_beam_fx.charge_player.volume_db - want_charge) < 0.01,
		"Sun Beam charge slider 50%% lowers the charge bed (%.2f dB)" % game.spell_fx.sun_beam_fx.charge_player.volume_db)
	game.spell_fx.sun_beam_fx.charge_stop(0.0)
	settings.set_value("snd_sun_beam_charge", 1.0)


## Every voice busy: the sound closest to its end gives its voice; the note of the match keeps its own.
func _test_voices() -> void:
	_stop_players()
	await process_frame
	var n: int = game.sfx_players.size()
	game._sfx("swap")
	await _wait(0.06)
	for i in n - 1:
		game._sfx("res_star_1")
	await process_frame
	game._sfx("note_00")
	check(_playing_stream(game.sfx["swap"]) == null and _count(game.sfx["res_star_1"]) == n - 1 and _count(game.sfx["note_00"]) == 1,
		"busy voices: the note takes the one closest to its end")
	for i in n * 3:
		game._sfx("res_star_2")
	check(_count(game.sfx["note_00"]) == 1, "%d more sounds in the frame of the note do not cut it" % (n * 3))
	await process_frame
	_stop_players()
	await process_frame
	game._sfx("sand_crumble")
	for i in n - 1:
		game._sfx("res_star_1")
	check(game._sfx("note_01") != null and _count(game.sfx["note_01"]) == 1, "a note that comes last in a full frame is heard too")
	# blocks that break together share one sound
	for ev in [["sand_crumble", func(): game._on_sand_crumbled([Vector2i(0, 9), Vector2i(1, 9), Vector2i(2, 9)], "match")],
			["metal_crush", func(): for c in 3: game._metal_sfx("crush", 1.0, 0.0, 0.08)]]:
		_stop_players()
		game.sfx_last.erase(ev[0])
		(ev[1] as Callable).call()
		check(_count(game.sfx[ev[0]]) == 1, "three blocks in one frame: one %s (%d)" % [ev[0], _count(game.sfx[ev[0]])])
	_stop_players()


func _count(stream: AudioStream) -> int:
	return game.sfx_players.filter(func(p): return p.playing and p.stream == stream).size()


## Daily modifiers: the linen goes quiet with a block that left; reduced motion keeps the sound of the changed spells.
func _test_modifier_sounds() -> void:
	var fx = load("res://scripts/fx/modifier_fx.gd").new()
	fx.setup(game)
	game.add_child(fx)
	var wrap: AudioStream = game.sfx["anubis_mummy_wrap"]
	var cells := []
	for c in game.board.COLS:
		if game.board.grid[game.board.ROWS - 1][c] != null and cells.size() < 2:
			cells.append(Vector2i(c, game.board.ROWS - 1))
	for p in cells:
		fx.wrapped(p)
	await _wait(0.2)
	check(cells.size() == 2 and _count(wrap) == 2, "two linens closing: two sounds")
	game.board.grid[cells[0].y][cells[0].x] = null
	await _wait(0.2)
	check(_count(wrap) == 1 and fx.linen.size() == 1, "a block that left takes the sound of its linen along, the other goes on (%d)" % _count(wrap))
	var voice: AudioStreamPlayer = fx.linen[0].voice
	voice.stop()
	voice.stream = game.sfx["note_00"]
	voice.volume_db = -5.0
	voice.play()
	game.sfx_used[voice] = [-5, "note_00"]
	game.board.grid[cells[1].y][cells[1].x] = null
	await _wait(0.1)
	check(voice.playing and voice.volume_db == -5.0 and fx.linen.is_empty(), "a voice that went to another sound is left alone")
	_stop_players()
	settings.set_value("reduce_motion", "on")
	var seated := [false]
	fx.flip_cards(func(): seated[0] = true)
	check(_count(game.sfx["card_pick"]) == 1, "reduced motion: the new spells have their sound at once")
	fx.flip.custom_step(1.0)
	check(seated[0], "reduced motion: and they are seated when the fade ends")
	settings.set_value("reduce_motion", "auto")
	_stop_players()
	fx.free()


func _test_ui_playback() -> void:
	settings.set_value("snd_ui_pause", 0.5)
	UiSfx.play("pause")
	check(absf((UiSfx._players["pause"] as AudioStreamPlayer).volume_db - linear_to_db(0.5)) < 0.01,
		"pause sound slider 50%% applies (%.2f dB)" % (UiSfx._players["pause"] as AudioStreamPlayer).volume_db)
	settings.set_value("snd_ui_pause", 1.0)
	settings.set_value("snd_ui_charge", 0.25)
	UiSfx.play("charge")
	check(absf((UiSfx._players["charge"] as AudioStreamPlayer).volume_db - linear_to_db(0.25)) < 0.01,
		"spell charge sound slider 25%% applies (%.2f dB)" % (UiSfx._players["charge"] as AudioStreamPlayer).volume_db)
	settings.set_value("snd_ui_charge", 1.0)
	settings.set_value("snd_ui_stroke", 0.5)
	UiSfx.stroke_move()
	check(absf(UiSfx._stroke.volume_db - (linear_to_db(0.5) + linear_to_db(UiSfx.STROKE_GAIN))) < 0.02,
		"drawing gesture slider 50%% applies on the stroke gain (%.2f dB)" % UiSfx._stroke.volume_db)
	UiSfx.stroke_stop(true)
	await _wait(0.25)
	settings.set_value("snd_ui_stroke", 1.0)
	settings.set_value("snd_ui_control", 0.0)
	await _wait(0.08)
	UiSfx.control()
	check((UiSfx._control[0] as AudioStreamPlayer).volume_db <= -79.0,
		"control tap slider 0%% silences the knock (%.2f dB)" % (UiSfx._control[0] as AudioStreamPlayer).volume_db)
	settings.set_value("snd_ui_control", 1.0)


func _test_menu_screen() -> void:
	settings.reset_to_defaults()
	settings.set_value("language", "en")
	var m = load("res://scripts/menu.gd").new()
	root.add_child(m)
	await _wait(0.4)
	m.open("settings")
	await _wait(1.6)
	var adv: Button = null
	for b in m.screen.find_children("*", "Button", true, false):
		if b is Button and (b as Button).text == loc.text_in("en", "SET_ADVANCED_SOUND"):
			adv = b
	check(adv != null, "Settings has an Advanced sound options entry")
	if adv != null:
		adv.pressed.emit()
		await _wait(1.4)
		check(m.stack.back() == "settings_sound", "Advanced sound options opens from Settings")
		var sliders: Array = m.screen.find_children("*", "HSlider", true, false)
		check(sliders.size() == SoundMix.ids().size(),
			"advanced screen shows one slider per in-game sound channel (%d/%d)" % [sliders.size(), SoundMix.ids().size()])
		var found: HSlider = null
		for s in sliders:
			var row: Node = (s as HSlider).get_parent()
			if row != null and row.get_child_count() > 0 and row.get_child(0) is Label \
				and (row.get_child(0) as Label).text == loc.text_in("en", "SND_MATCH_NOTES"):
				found = s
		check(found != null, "match notes slider is on the advanced screen")
		if found != null:
			found.value = 0.35
			check(absf(float(settings.get_value("snd_match_notes")) - 0.35) < 0.001,
				"moving the slider writes the channel gain to Settings (%.2f)" % float(settings.get_value("snd_match_notes")))
		var le: LineEdit = null
		for n in m.screen.find_children("*", "LineEdit", true, false):
			if n is LineEdit:
				le = n
		check(le != null and le.placeholder_text == loc.text_in("en", "SET_SND_SEARCH"),
			"advanced screen has the search field with localized placeholder")
		if le != null:
			var vis_count := func() -> int:
				var c := 0
				for s in sliders:
					if (s as HSlider).is_visible_in_tree():
						c += 1
				return c
			le.text = "coin"
			le.text_changed.emit("coin")
			check(vis_count.call() == 2, "search 'coin' filters to the 2 coin sliders (%d)" % vis_count.call())
			le.text = "music"
			le.text_changed.emit("music")
			check(vis_count.call() == 3, "search 'music' finds the 3 music sliders via the group name (%d)" % vis_count.call())
			check(m._sound_norm("Música") == "musica" and m._sound_norm("Voz - Rá") == "voz - ra",
				"search normalizer folds case and accents")
			le.text = "character"
			le.text_changed.emit("character")
			check(vis_count.call() == SoundMix.CHARACTER_VOICES.size(),
				"search 'character' finds the %d character voice sliders (%d)" % [SoundMix.CHARACTER_VOICES.size(), vis_count.call()])
			le.text = "shop"
			le.text_changed.emit("shop")
			check(vis_count.call() == 9, "search 'shop' finds the 9 shop sound sliders (%d)" % vis_count.call())
			var none: Label = null
			for n in m.screen.find_children("*", "Label", true, false):
				if n is Label and (n as Label).text == loc.text_in("en", "SET_SND_SEARCH_NONE"):
					none = n
			le.text = "zzzz"
			le.text_changed.emit("zzzz")
			check(none != null and none.visible and vis_count.call() == 0, "no-result search hides every slider and shows the empty message")
			le.text = ""
			le.text_changed.emit("")
			check(vis_count.call() == sliders.size() and (none == null or not none.visible),
				"clearing the search restores every slider (%d/%d)" % [vis_count.call(), sliders.size()])
		m.back()
		await _wait(1.4)
		check(m.stack.back() == "settings", "back from advanced sound returns to Settings")
	m.queue_free()
	await process_frame
