extends SceneTree
## Anubis spell 1 "Mummy Path" audio integration (creator's pick, 2026-12-19: kit C "Sopro do Duat").
## Headless: godot --headless --path . -s res://tests/test_mummy_audio.gd -- --fresh
## Checks the 5 shipped WAVs, their SoundMix channels / defaults / labels, and the in-game hooks:
## aim -> pick -> cast/wrap (1.5 s) -> ready -> walking steps (Board.walker_stepped) -> white ready pitch.

const WAVS := {"anubis_mummy_aim": 1.00, "anubis_mummy_pick": 0.20, "anubis_mummy_wrap": 1.50,
	"anubis_mummy_ready": 0.36, "anubis_mummy_step": 0.26}
const LABELS := ["SND_ANUBIS_MUMMY_AIM", "SND_ANUBIS_MUMMY_PICK", "SND_ANUBIS_MUMMY_WRAP",
	"SND_ANUBIS_MUMMY_READY", "SND_ANUBIS_MUMMY_STEP"]

var passes := 0
var fails := 0
var game
var _steps: Array = []


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(30.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_mummy_audio")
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


func _cell_screen(cell: Vector2i) -> Vector2:
	return Vector2(120.0 + float(cell.x) * 80.0 + 40.0, 210.0 + float(cell.y) * 80.0 + 40.0)


func _fill_latin() -> void:
	for r in 12:
		for c in 6:
			game.board.grid[r][c] = null if r < 4 else game.board.new_block((r + c * 2) % 5)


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
	_fill_latin()
	game.board.grid[11][0].t = 2
	game.board.grid[11][3].t = 1
	game.board.grid[11][4].t = 2
	game.board.grid[11][5].t = 2


func _charge(sid: String, lv: int) -> void:
	game.spells.spells[sid].charge = 100.0
	game.spells.spells[sid].cooldown = 0.0
	game.spells.spells[sid].level = lv


func _on_step(cell: Vector2i, white: bool) -> void:
	_steps.append([cell, white])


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
	# 2. SoundMix channels, defaults, labels
	var ids: Array = SoundMix.ids()
	for name in WAVS:
		check(SoundMix.sfx_channel(name) == name, "%s maps to its own channel" % name)
		check(name in ids, "%s is listed in the advanced sound options" % name)
		check(Settings.DEFAULTS.has("snd_" + name) and is_equal_approx(float(Settings.DEFAULTS["snd_" + name]), 1.0),
			"snd_%s defaults to 1.0" % name)
	Settings.set_value("snd_anubis_mummy_step", 0.5)
	check(is_equal_approx(SoundMix.gain("anubis_mummy_step"), 0.5), "anubis_mummy_step gain follows its settings slider")
	Settings.set_value("snd_anubis_mummy_step", 1.0)
	check(is_equal_approx(SoundMix.gain("anubis_mummy_step"), 1.0), "anubis_mummy_step gain restored to 1.0")
	for key in LABELS:
		check(Locale.text_in("en", key) != "" and Locale.text_in("pt_BR", key) != "", "%s has EN and PT labels" % key)

	# 3. in-game flow (Lv.1, one pick)
	_prep()
	await _wait(0.45)
	game.board.walker_stepped.connect(_on_step)
	_charge("mummy_path", 1)
	var cutin_before: float = float(game.sfx_last.get("cutin", -1.0))
	var land_before: float = float(game.sfx_last.get("land", -1.0))
	game._begin_spell_aim("mummy_path")
	check(game.sfx_last.has("anubis_mummy_aim"), "aim plays anubis_mummy_aim")
	check(float(game.sfx_last.get("cutin", -1.0)) == cutin_before, "aim no longer plays the cutin placeholder")
	check(absf(float(game.sfx_last.get("land", -1.0)) - land_before) < 0.0001, "aim does not touch land")
	check(_has_pitch("anubis_mummy_aim", 1.0), "aim plays at pitch 1.0")
	await _wait(0.2)
	game._on_aim_input(_btn(_cell_screen(Vector2i(0, 11)), true))
	check(_has_pitch("anubis_mummy_pick", 1.0), "pick plays anubis_mummy_pick at pitch 1.0")
	check(game.sfx_last.has("anubis_mummy_wrap"), "cast plays anubis_mummy_wrap")
	check(float(game.sfx_last.get("cutin", -1.0)) == cutin_before, "cast no longer plays the cutin placeholder")
	check(absf(float(game.sfx_last.get("land", -1.0)) - land_before) < 0.0001, "pick/cast no longer play the land placeholder")
	check(game.board.wrap_count() == 1 and not game.choosing_upgrade and is_equal_approx(Engine.time_scale, 1.0),
		"cast started the 1.5 s wrap and ended the aim slow-mo")
	# wrap -> ready
	var waited := 0.0
	while game.board.walk_count() == 0 and waited < 2.4:
		await _wait(0.05)
		waited += 0.05
	check(game.board.walk_count() == 1, "after the 1.5 s wrap the block is a walking mummy")
	check(game.sfx_last.has("anubis_mummy_ready"), "ready plays anubis_mummy_ready")
	check(float(game.sfx_last.get("land", -1.0)) == land_before, "ready no longer plays the land placeholder")
	check(_has_pitch("anubis_mummy_ready", 1.0), "normal ready plays at pitch 1.0")
	# walking during a rise stop: Board.walker_stepped -> step sound
	check(_steps.is_empty(), "no step before the rise stop")
	game.board.rise_pause = 2.6
	waited = 0.0
	while _steps.size() < 2 and waited < 2.4:
		await _wait(0.05)
		waited += 0.05
	check(_steps.size() >= 2, "Board.walker_stepped emitted for each walking step (%d)" % _steps.size())
	check(_steps.size() >= 2 and _steps[0][0] == Vector2i(0, 11) and _steps[1][0] == Vector2i(1, 11) and not bool(_steps[0][1]),
		"first steps are the normal mummy at (0,11) then (1,11)")
	check(game.sfx_last.has("anubis_mummy_step"), "each step plays anubis_mummy_step")
	check(game._mummy_step_i >= 2, "step pitch cycle advanced (%d)" % int(game._mummy_step_i))
	check(float(game.sfx_last.get("land", -1.0)) == land_before, "steps do not fall back to land")
	# white mummy ready pitch (Lv.3 negative conversion / wildcard): 0.82
	game._on_walker_ready(Vector2i(5, 10), true)
	check(_has_pitch("anubis_mummy_ready", 0.82), "white ready variant plays at pitch 0.82")

	# 4. pick pitch progression (Lv.2: 2 picks -> 1.0 then 1.08)
	_prep()
	await _wait(0.3)
	_charge("mummy_path", 2)
	game._begin_spell_aim("mummy_path")
	await _wait(0.15)
	game._on_aim_input(_btn(_cell_screen(Vector2i(0, 11)), true))
	check(_has_pitch("anubis_mummy_pick", 1.0), "first pick at pitch 1.0")
	await _wait(0.15)
	game._on_aim_input(_btn(_cell_screen(Vector2i(2, 10)), true))
	check(_has_pitch("anubis_mummy_pick", 1.08), "second pick at pitch 1.08")
	check(game.board.wrap_count() == 2, "Lv.2 wrapped both picked blocks")

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
