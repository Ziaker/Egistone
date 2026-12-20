extends SceneTree
## Negative seal block SFX integration (creator's pick, 2026-12-20: option A "Barro Seco").
## Headless: godot --headless --path . -s res://tests/test_seal_audio.gd -- --fresh
## Checks the 3 shipped WAVs (seal_tap, seal_break, seal_wave on assets/audio/duat), their channel mapping
## (the existing shatter channel, like the old fallback and the sand-block precedent), and the in-game flow:
## taps 1-5 (pitch 1.00..1.12, -3 dB), 6th tap breaks the block with seal_break (1.0, -1 dB) and no tap;
## power-destroyed seals stay silent; the seal wave plays seal_wave (1.0, -3 dB) instead of the old shatter.

const WAVS := {"seal_tap": 0.22, "seal_break": 0.80, "seal_wave": 1.05}

var passes := 0
var fails := 0
var game


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(70.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_seal_audio")
		quit(2))
	game = load("res://scripts/game_3d.gd").new("anubis")
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _prep() -> void:
	game.demo_reset(11, 8)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 1e9
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.sand_timer = 1e9
	game.seal_timer = 1e9
	game.score = 0
	game.spells.next_upgrade_score = 100000000
	game.relic_offers_pending = 0
	game.choosing_upgrade = false
	game.paused = false
	Engine.time_scale = 1.0


func _put_seal(cell: Vector2i) -> void:
	var s = game.board.new_block(0)
	s.sp = "seal"
	s.hits = 0
	game.board.grid[cell.y][cell.x] = s


func _has_pitch(name: String, want: float) -> bool:
	var st = game.sfx.get(name)
	if st == null:
		return false
	for p in game.sfx_players:
		if p.stream == st and absf(p.pitch_scale - want) < 0.001:
			return true
	return false


func _player_for(name: String, want_pitch := 1.0) -> AudioStreamPlayer:
	var st = game.sfx.get(name)
	if st == null:
		return null
	for p in game.sfx_players:
		if p.stream == st and absf(p.pitch_scale - want_pitch) < 0.001:
			return p
	return null


func _run() -> void:
	game.probe_lock = true
	await _wait(0.35)
	var SoundMix = load("res://scripts/sound_mix.gd")
	var Settings = root.get_node("Settings")
	var orig_shatter: float = float(Settings.get_value("snd_shatter"))
	Settings.set_value("snd_shatter", 1.0)
	# 1. shipped WAVs + lengths
	for name in WAVS:
		var st = game.sfx.get(name)
		check(st is AudioStreamWAV, "%s is loaded from assets/audio/duat" % name)
		if st is AudioStreamWAV:
			var ln: float = st.get_length()
			check(absf(ln - float(WAVS[name])) < 0.02, "%s length %.2f s (expected %.2f)" % [name, ln, float(WAVS[name])])
	# 2. channel mapping: the existing shatter channel (as the old fallback; sand-block precedent)
	var ids: Array = SoundMix.ids()
	for name in WAVS:
		check(SoundMix.sfx_channel(name) == "shatter", "%s maps to the shatter channel" % name)
	check("shatter" in ids, "the shatter channel is in the advanced sound options")

	# 3. taps 1-5: seal_tap, pitch 1.0 + 0.03*(hits-1), -3 dB; no shatter placeholder
	var cell := Vector2i(2, 11)
	_prep()
	await _wait(0.25)
	_put_seal(cell)
	var shatter0: float = float(game.sfx_last.get("shatter", -1.0))
	for i in 5:
		var hits: int = i + 1
		game.board.tap_seal(cell)
		var want_pitch := 1.0 + 0.03 * float(i)
		check(game.sfx_last.has("seal_tap") and _has_pitch("seal_tap", want_pitch), "tap %d plays seal_tap at pitch %.2f" % [hits, want_pitch])
		var p := _player_for("seal_tap", want_pitch)
		check(p != null and absf(p.volume_db - (-3.0)) < 0.02, "tap %d plays at -3 dB (%.2f dB)" % [hits, p.volume_db if p != null else 99.0])
		check(float(game.sfx_last.get("shatter", -1.0)) == shatter0, "tap %d does not play the shatter placeholder" % hits)
		check(int(game.board.grid[11][2].hits) == hits, "the seal hit counter reaches %d" % hits)

	# 4. 6th tap: no tap sound, seal_break at 1.0 / -1 dB; the block leaves the board; shatter untouched
	var break_before: float = float(game.sfx_last.get("seal_break", -1.0))
	var tap_time: float = float(game.sfx_last.get("seal_tap", -1.0))
	game.board.tap_seal(cell)
	check(game.board.seal_count() == 0 and game.board.grid[11][2] == null, "the sixth tap removes the seal block")
	check(float(game.sfx_last.get("seal_tap", -1.0)) == tap_time, "the sixth tap does not play seal_tap")
	check(game.sfx_last.has("seal_break") and float(game.sfx_last.get("seal_break", -1.0)) > break_before, "the sixth tap plays seal_break")
	check(_has_pitch("seal_break", 1.0), "seal_break plays at pitch 1.0")
	var pb := _player_for("seal_break", 1.0)
	check(pb != null and absf(pb.volume_db - (-1.0)) < 0.02, "seal_break plays at -1 dB (%.2f dB)" % (pb.volume_db if pb != null else 99.0))
	check(float(game.sfx_last.get("shatter", -1.0)) == shatter0, "taps and break never use the shatter placeholder")

	# 5. power/destructive spell destroying a seal uses its own sounds, not seal_break
	_prep()
	await _wait(0.25)
	_put_seal(cell)
	var brk0: float = float(game.sfx_last.get("seal_break", -1.0))
	var reasons: Array = []
	game.board.seal_broken.connect(func(_cells: Array, reason: String) -> void: reasons.append(reason))
	game.board.destroy_cells([cell], "sun_beam", false)
	var waited_p := 0.0
	while game.board.seal_count() > 0 and waited_p < 2.5:
		await _wait(0.02)
		waited_p += 0.02
	check(game.board.seal_count() == 0, "destroy_cells removes the seal block after its clear animation")
	check(reasons.has("power"), "destroy_cells emits seal_broken with reason power (%s)" % str(reasons))
	check(float(game.sfx_last.get("seal_break", -1.0)) == brk0, "a power-destroyed seal plays no seal_break (reason power)")

	# 6. seal wave: seal_wave (1.0, -3 dB) replaces the old shatter fallback
	_prep()
	await _wait(0.25)
	var Data = root.get_node("Data")
	var sh0: float = float(game.sfx_last.get("shatter", -1.0))
	game.time = 31.0
	game.phase = int(Data.SEAL_ACTIVE_LEVEL)   # seal wave only ticks from phase 6 (rule of 2026-12-20)
	game.seal_interval = 46.0
	game.seal_next_count = 2
	game.seal_timer = 0.05
	var waited := 0.0
	while not game.sfx_last.has("seal_wave") and waited < 2.0:
		await _wait(0.02)
		waited += 0.02
	check(game.sfx_last.has("seal_wave"), "the seal wave plays seal_wave")
	check(_has_pitch("seal_wave", 1.0), "seal_wave plays at pitch 1.0")
	var pw := _player_for("seal_wave", 1.0)
	check(pw != null and absf(pw.volume_db - (-3.0)) < 0.02, "seal_wave plays at -3 dB (%.2f dB)" % (pw.volume_db if pw != null else 99.0))
	check(game.board.seal_count() >= 2, "the seal wave dropped 2 seal blocks (%d)" % game.board.seal_count())
	check(float(game.sfx_last.get("shatter", -1.0)) == sh0, "the seal wave no longer plays the shatter placeholder")

	# 7. the shatter channel slider still controls the seal sounds
	_prep()
	await _wait(0.2)
	_put_seal(cell)
	Settings.set_value("snd_shatter", 0.5)
	game.board.tap_seal(cell)
	var p_sl := _player_for("seal_tap", 1.0)
	check(p_sl != null and absf(p_sl.volume_db - (-3.0 + linear_to_db(0.5))) < 0.02,
		"tap follows the shatter channel slider 50%% (%.2f dB)" % (p_sl.volume_db if p_sl != null else 99.0))
	Settings.set_value("snd_shatter", orig_shatter)

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
