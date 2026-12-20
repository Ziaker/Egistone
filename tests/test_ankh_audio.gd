extends SceneTree
## Anubis spell 3 "Ankh of Return" audio integration (creator's pick, 2026-12-19: kit A "Pulso do Ankh").
## Headless: godot --headless --path . -s res://tests/test_ankh_audio.gd -- --fresh
## Checks the 6 shipped WAVs, SoundMix channels / defaults / labels, and the in-game hooks:
## aim -> ankh glyph cast (picker opens) -> pick chip -> place/revive; lose path: warn when the bar turns red
## (last 34%) -> expire; empty history: lighter expire without cast. No placeholders (cutin/land/shatter) left.

const WAVS := {"anubis_ankh_aim": 0.92, "anubis_ankh_cast": 0.84, "anubis_ankh_pick": 0.21,
	"anubis_ankh_place": 0.84, "anubis_ankh_warn": 0.24, "anubis_ankh_expire": 0.66}
const LABELS := ["SND_ANUBIS_ANKH_AIM", "SND_ANUBIS_ANKH_CAST", "SND_ANUBIS_ANKH_PICK",
	"SND_ANUBIS_ANKH_PLACE", "SND_ANUBIS_ANKH_WARN", "SND_ANUBIS_ANKH_EXPIRE"]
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
		print("TIMEOUT test_ankh_audio")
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


func _cell_screen(cell: Vector2i) -> Vector2:
	return Vector2(120.0 + float(cell.x) * 80.0 + 40.0, 210.0 + float(cell.y) * 80.0 + 40.0)


func _draw(points: Array) -> void:
	game._on_aim_input(_btn(points[0], true))
	for i in range(1, points.size()):
		game._on_aim_input(_motion(points[i]))
	game._on_aim_input(_btn(points[points.size() - 1], false))


func _circle(center: Vector2, rx: float, ry: float, n := 14) -> Array:
	var pts := []
	for k in n + 1:
		var a := TAU * float(k) / float(n)
		pts.append(MID + center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## The big ankh glyph: loop + (crossbar back to centre + stem) = 2 strokes (same as test_anubis_run).
func _draw_ankh() -> void:
	_draw(_circle(Vector2(0, -150), 66, 96))
	_draw([MID + Vector2(-150, -20), MID + Vector2(150, -20), MID + Vector2(0, -20), MID + Vector2(0, -54), MID + Vector2(0, 240)])


func _fill_latin() -> void:
	for r in 12:
		for c in 6:
			game.board.grid[r][c] = null if r < 4 else game.board.new_block((r + c * 2) % 5)


func _prep(with_history := true) -> void:
	game.demo_reset(11, 8)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 1e9
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.score = 0
	game.spells.next_upgrade_score = 100000000
	game.relic_offers_pending = 0
	game.choosing_upgrade = false
	Engine.time_scale = 1.0
	_fill_latin()
	if with_history:
		game.board.destroyed_history.clear()
		game.board.destroy_cells([Vector2i(0, 11), Vector2i(1, 11), Vector2i(2, 11), Vector2i(3, 11)], false, "")


func _charge(lv: int) -> void:
	game.spells.spells["ankh_return"].charge = 100.0
	game.spells.spells["ankh_return"].cooldown = 0.0
	game.spells.spells["ankh_return"].level = lv


func _has_pitch(name: String, want: float) -> bool:
	var st = game.sfx.get(name)
	if st == null:
		return false
	for p in game.sfx_players:
		if p.stream == st and absf(p.pitch_scale - want) < 0.001:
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
	Settings.set_value("snd_anubis_ankh_place", 0.5)
	check(is_equal_approx(SoundMix.gain("anubis_ankh_place"), 0.5), "anubis_ankh_place gain follows its settings slider")
	Settings.set_value("snd_anubis_ankh_place", 1.0)
	for key in LABELS:
		check(Locale.text_in("en", key) != "" and Locale.text_in("pt_BR", key) != "", "%s has EN and PT labels" % key)

	# 3. win path: aim -> cast/picker -> pick -> place
	_prep(true)
	await _wait(1.2)
	check(game.board.destroyed_history.size() >= 4, "destroyed history filled (%d)" % game.board.destroyed_history.size())
	var cutin0: float = float(game.sfx_last.get("cutin", -1.0))
	var land0: float = float(game.sfx_last.get("land", -1.0))
	var shatter0: float = float(game.sfx_last.get("shatter", -1.0))
	_charge(1)
	game._begin_spell_aim("ankh_return")
	check(game.sfx_last.has("anubis_ankh_aim"), "aim plays anubis_ankh_aim")
	check(_has_pitch("anubis_ankh_aim", 1.0), "aim plays at pitch 1.0")
	check(float(game.sfx_last.get("cutin", -1.0)) == cutin0, "aim no longer plays the cutin placeholder")
	_draw_ankh()
	await _wait(0.15)
	check(game.spells.ankh_phase == "choose" and game.spells.aiming_spell == "", "the glyph opens the 3 s destroyed-block picker")
	check(game.sfx_last.has("anubis_ankh_cast"), "cast plays anubis_ankh_cast")
	check(float(game.sfx_last.get("cutin", -1.0)) == cutin0, "cast no longer plays the cutin placeholder")
	check(not game._ankh_warned, "no warning at the start of the 3 s window")
	check(game.ankh_rects.size() == 3, "Lv.1 offers 3 chips inside the board")
	var chip: Rect2 = game.ankh_rects[1]
	var want_t: int = int(game.spells.ankh_choices[1].get("t", 0))
	game._on_ankh_input(_btn(chip.get_center(), true))
	check(game.spells.ankh_phase == "place", "tapping a chip enters the place phase")
	check(game.sfx_last.has("anubis_ankh_pick"), "pick plays anubis_ankh_pick")
	check(float(game.sfx_last.get("land", -1.0)) == land0, "pick no longer plays the land placeholder")
	await _wait(0.12)
	var dst := Vector2i(-1, -1)
	for rr in range(4, 12):
		for cc in 6:
			var bb = game.board.grid[rr][cc]
			if dst.x < 0 and bb != null and bb.s == 0 and bb.fy >= 0.0:
				dst = Vector2i(cc, rr)
	game._on_ankh_input(_btn(_cell_screen(dst), true))
	check(game.spells.ankh_phase == "" and int(game.board.grid[dst.y][dst.x].t) == want_t, "place replaces the block with the chosen destroyed one")
	check(game.sfx_last.has("anubis_ankh_place"), "place plays anubis_ankh_place")
	check(_has_pitch("anubis_ankh_place", 1.0), "place plays at pitch 1.0")
	check(float(game.sfx_last.get("land", -1.0)) == land0 and float(game.sfx_last.get("shatter", -1.0)) == shatter0,
		"win path uses no land/shatter placeholder")

	# 4. lose path: warn at the red bar (last 34%) then expire
	_prep(true)
	await _wait(1.2)
	var shatter_l: float = float(game.sfx_last.get("shatter", -1.0))
	_charge(1)
	game._begin_spell_aim("ankh_return")
	_draw_ankh()
	await _wait(0.1)
	check(game.spells.ankh_phase == "choose", "second offer opened")
	var waited := 0.0
	while not game._ankh_warned and waited < 2.6:
		await _wait(0.02)
		waited += 0.02
	check(game._ankh_warned and game.sfx_last.has("anubis_ankh_warn"), "warn plays once when the time bar turns red (choose_left %.2f s)" % game.spells.ankh_choose_left)
	check(game.spells.ankh_choose_left <= 1.02 + 0.08 and game.spells.ankh_choose_left > 0.5, "warn fires in the last ~1 s of the 3 s window")
	check(_has_pitch("anubis_ankh_warn", 1.0), "warn plays at pitch 1.0")
	var warn_time: float = float(game.sfx_last.get("anubis_ankh_warn", -1.0))
	waited = 0.0
	while game.spells.ankh_phase == "choose" and waited < 1.6:
		await _wait(0.02)
		waited += 0.02
	await process_frame
	await process_frame
	check(game.spells.ankh_phase == "" and game.spells.get_charge("ankh_return") == 0.0, "3 s without a pick expires and loses the charge")
	check(game.sfx_last.has("anubis_ankh_expire"), "expiry plays anubis_ankh_expire")
	check(_has_pitch("anubis_ankh_expire", 1.0), "expire plays at pitch 1.0")
	check(float(game.sfx_last.get("anubis_ankh_warn", -1.0)) == warn_time, "warn did not repeat during the window")
	check(float(game.sfx_last.get("shatter", -1.0)) == shatter_l, "expiry no longer plays the shatter placeholder")
	check(not game._ankh_warned, "warn flag resets when the picker closes")

	# 5. empty history: no cast, lighter expire, no picker
	_prep(true)
	await _wait(1.2)
	game.board.destroyed_history.clear()
	var cast0: float = float(game.sfx_last.get("anubis_ankh_cast", -1.0))
	var expire0: float = float(game.sfx_last.get("anubis_ankh_expire", -1.0))
	_charge(1)
	game._begin_spell_aim("ankh_return")
	_draw_ankh()
	await process_frame
	check(game.spells.ankh_phase == "" and game.spells.get_charge("ankh_return") == 0.0, "empty history: no picker opens and the charge is spent")
	check(float(game.sfx_last.get("anubis_ankh_cast", -1.0)) == cast0, "empty history does not play the cast sound")
	check(float(game.sfx_last.get("anubis_ankh_expire", -1.0)) > expire0, "empty history plays the release (expire) sound")
	check(_has_pitch("anubis_ankh_expire", 1.06), "empty-history release is the lighter/shorter variant (pitch 1.06)")

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
