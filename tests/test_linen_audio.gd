extends SceneTree
## Anubis spell 2 "Linen Bindings" audio integration (creator's pick, 2026-12-19: kit B "Tranca do Sarcofago").
## Headless: godot --headless --path . -s res://tests/test_linen_audio.gd -- --fresh
## Checks the 5 shipped WAVs, SoundMix channels / defaults / labels, the looped stream, and the in-game flow:
## aim -> 3-loop stroke cast -> loop bed with fade in/out -> per-second ticks (last at +16%) -> end on expiry.

const WAVS := {"anubis_linen_aim": 0.96, "anubis_linen_cast": 0.86, "anubis_linen_loop": 2.00,
	"anubis_linen_tick": 0.17, "anubis_linen_end": 0.78}
const LABELS := ["SND_ANUBIS_LINEN_AIM", "SND_ANUBIS_LINEN_CAST", "SND_ANUBIS_LINEN_LOOP",
	"SND_ANUBIS_LINEN_TICK", "SND_ANUBIS_LINEN_END"]
const MID := Vector2(360, 690)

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
	create_timer(40.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_linen_audio")
		quit(2))
	game = load("res://scripts/game_3d.gd").new("anubis")
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _btn(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	return e


func _motion(pos: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	return e


## The 3-loop coil stroke on the real stencil (61 points, exact formula of SpellCtrl.stencil_segments).
func _spring_stroke() -> Array:
	var pts := []
	var a := 11.5
	var b := 94.0
	var turns := 3.0
	var x_shift := a * turns * TAU * 0.5
	for i in 61:
		var u := turns * TAU * float(i) / 60.0
		pts.append(MID + Vector2(a * u - b * sin(u) - x_shift, -b * cos(u)))
	return pts


func _draw(points: Array) -> void:
	game._on_aim_input(_btn(points[0], true))
	for i in range(1, points.size()):
		game._on_aim_input(_motion(points[i]))
	game._on_aim_input(_btn(points[points.size() - 1], false))


func _prep() -> void:
	game.demo_reset(11, 8)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.score = 0
	game.spells.next_upgrade_score = 100000000
	game.relic_offers_pending = 0
	game.choosing_upgrade = false
	Engine.time_scale = 1.0


func _charge(lv: int) -> void:
	game.spells.spells["linen_wrap"].charge = 100.0
	game.spells.spells["linen_wrap"].cooldown = 0.0
	game.spells.spells["linen_wrap"].level = lv


func _has_pitch(name: String, want: float) -> bool:
	var st = game.sfx.get(name)
	if st == null:
		return false
	for p in game.sfx_players:
		if p.playing and p.stream == st and absf(p.pitch_scale - want) < 0.001:
			return true
	return false


func _run() -> void:
	game.probe_lock = true
	await _wait(0.35)
	var SoundMix = load("res://scripts/sound_mix.gd")
	var Settings = root.get_node("Settings")
	var Locale = root.get_node("Locale")
	# 1. shipped WAVs + lengths
	for name in WAVS:
		var st = game.sfx.get(name)
		check(st is AudioStreamWAV, "%s is loaded from assets/audio/duat" % name)
		if st is AudioStreamWAV:
			var ln: float = st.get_length()
			check(absf(ln - float(WAVS[name])) < 0.04, "%s length %.2f s (expected %.2f)" % [name, ln, float(WAVS[name])])
	# 2. loop stream + dedicated loop player
	var st_loop: AudioStreamWAV = game.sfx.get("anubis_linen_loop")
	check(st_loop != null and st_loop.loop_mode == AudioStreamWAV.LOOP_FORWARD, "anubis_linen_loop is set to LOOP_FORWARD")
	check(st_loop != null and absf(float(st_loop.loop_end) - float(st_loop.get_length() * st_loop.mix_rate)) < 4.0,
		"loop_end covers the whole 2.0 s stream (loop_end)")
	check(game.linen_loop_player != null and game.linen_loop_player.stream == st_loop, "game_3d builds the dedicated linen loop player")
	check(game.linen_loop_player != null and game.linen_loop_player.bus == "SFX", "linen loop player lives on the SFX bus")
	# 3. SoundMix channels, defaults, labels
	var ids: Array = SoundMix.ids()
	for name in WAVS:
		check(SoundMix.sfx_channel(name) == name, "%s maps to its own channel" % name)
		check(name in ids, "%s is listed in the advanced sound options" % name)
		check(Settings.DEFAULTS.has("snd_" + name) and is_equal_approx(float(Settings.DEFAULTS["snd_" + name]), 1.0),
			"snd_%s defaults to 1.0" % name)
	Settings.set_value("snd_anubis_linen_loop", 0.5)
	check(is_equal_approx(SoundMix.gain("anubis_linen_loop"), 0.5), "anubis_linen_loop gain follows its settings slider")
	Settings.set_value("snd_anubis_linen_loop", 1.0)
	for key in LABELS:
		check(Locale.text_in("en", key) != "" and Locale.text_in("pt_BR", key) != "", "%s has EN and PT labels" % key)

	# 4. in-game flow (Lv.1: 5 s wrap)
	_prep()
	await _wait(0.25)
	_charge(1)
	var cutin_before: float = float(game.sfx_last.get("cutin", -1.0))
	var land_before: float = float(game.sfx_last.get("land", -1.0))
	game._begin_spell_aim("linen_wrap")
	check(game.sfx_last.has("anubis_linen_aim"), "aim plays anubis_linen_aim")
	check(_has_pitch("anubis_linen_aim", 1.0), "aim plays at pitch 1.0")
	check(float(game.sfx_last.get("cutin", -1.0)) == cutin_before, "aim no longer plays the cutin placeholder")
	_draw(_spring_stroke())
	check(game.sfx_last.has("anubis_linen_cast"), "the 3-loop release plays anubis_linen_cast")
	check(float(game.sfx_last.get("land", -1.0)) == land_before, "cast no longer plays the land placeholder")
	check(absf(game.spells.wrap_total - 5.0) < 0.01 and absf(game.spells.wrap_left - 5.0) < 0.15, "cast starts the 5 s wrap (Lv.1)")
	check(not game.choosing_upgrade and is_equal_approx(Engine.time_scale, 1.0), "aim slow-mo ends after the cast")
	await _wait(0.30)
	check(game.linen_loop_player.playing and not game.linen_loop_player.stream_paused, "the loop bed plays during the wrap")
	check(absf(game.linen_loop_player.volume_db - (-10.0)) < 0.8, "loop bed reaches its -10 dB base after the 0.2 s fade-in (%.2f dB)" % game.linen_loop_player.volume_db)
	check(game._linen_was_active and game._linen_prev_secs == 5, "wrap tracking starts at 5 seconds")
	# first pip tick at the 1 s boundary (4 s left, pitch 1.0)
	var waited := 0.0
	while game._linen_prev_secs == 5 and waited < 2.0:
		await _wait(0.01)
		waited += 0.01
	check(game._linen_prev_secs == 4, "after 1 s the second pip goes out (prev_secs 4)")
	check(game.sfx_last.has("anubis_linen_tick") and _has_pitch("anubis_linen_tick", 1.0), "the tick plays at pitch 1.0 for pips 4..2")
	# last second tick at pitch 1.16 (one second left)
	waited = 0.0
	while game._linen_prev_secs > 1 and waited < 4.5:
		await _wait(0.01)
		waited += 0.01
	check(game._linen_prev_secs == 1, "when one second is left prev_secs is 1")
	check(_has_pitch("anubis_linen_tick", 1.16), "the last-second tick plays at pitch 1.16")
	# fade-out follows wrap_left / 0.35 s
	waited = 0.0
	while game.spells.wrap_left > 0.16 and waited < 1.5:
		await _wait(0.005)
		waited += 0.005
	check(game.linen_loop_player.playing and game.linen_loop_player.volume_db < -13.0,
		"loop bed fades out with the last 0.35 s (%.2f dB at left %.2f)" % [game.linen_loop_player.volume_db, game.spells.wrap_left])
	# expiry -> release sound, loop stops
	waited = 0.0
	while game.spells.wrap_left > 0.0 and waited < 1.2:
		await _wait(0.01)
		waited += 0.01
	await process_frame
	await process_frame
	check(game.sfx_last.has("anubis_linen_end"), "wrap expiry plays anubis_linen_end")
	check(not game._linen_was_active and not game.linen_loop_player.playing, "loop bed stops when the wrap ends")
	check(absf(float(game.sfx_last.get("land", -1.0)) - land_before) < 0.0001, "no placeholder land sound during the whole spell")

	# 5. a mid-wrap reset (demo_reset) stops the loop silently (no release sound)
	_prep()
	await _wait(0.2)
	_charge(1)
	game._begin_spell_aim("linen_wrap")
	_draw(_spring_stroke())
	await _wait(0.25)
	check(game.linen_loop_player.playing, "second cast: loop bed playing")
	var end_before: float = float(game.sfx_last.get("anubis_linen_end", -1.0))
	game.demo_reset(11, 8)
	await process_frame
	await process_frame
	check(not game.linen_loop_player.playing and not game._linen_was_active, "demo_reset stops the loop bed")
	check(float(game.sfx_last.get("anubis_linen_end", -1.0)) == end_before, "demo_reset mid-wrap does not play the release sound")

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
