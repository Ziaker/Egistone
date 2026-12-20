extends SceneTree
## Amarras de Linho visual prototypes (creator, 2026-12-19): records the SAME in-game flow for --wrap-fx=1|2|3
## (or 0 = discreet strip). Lv.1 (5 s) then Lv.3 (15 s), each cast with the big 3-loop coil gesture.
##   godot --path . --resolution 720x1280 --write-movie captures/anubis/wrap_fx_1.avi --fixed-fps 30 \
##         -s res://tests/probe_wrap_fx.gd -- --fresh --wrap-fx=1

const Mid := Vector2(360, 690)

var game


func _initialize() -> void:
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


func _spring() -> Array:
	var pts := []
	var a := 11.5
	var b := 94.0
	var turns := 3.0
	var x_shift := a * turns * TAU * 0.5
	for i in 61:
		var u := turns * TAU * float(i) / 60.0
		pts.append(Mid + Vector2(a * u - b * sin(u) - x_shift, -b * cos(u)))
	return pts


func _stroke(points: Array, dur: float) -> void:
	game._on_aim_input(_btn(points[0], true))
	await _wait(0.03)
	var total := 0.0
	for i in range(1, points.size()):
		total += (points[i] as Vector2).distance_to(points[i - 1])
	var per_px: float = dur / maxf(1.0, total)
	for i in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var n := maxi(1, int(a.distance_to(b) / 14.0))
		for k in range(1, n + 1):
			game._on_aim_input(_motion(a.lerp(b, float(k) / float(n))))
			await _wait(per_px * a.distance_to(b) / float(n))
	game._on_aim_input(_btn(points[points.size() - 1], false))
	await _wait(0.06)


func _prep_board() -> void:
	game.demo_reset(11, 8)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.sand_timer = 1e9
	game.score = 0
	game.spells.next_upgrade_score = 100000000
	game.relic_offers_pending = 0


func _fill_latin() -> void:
	for r in range(4, 12):
		for c in 6:
			game.board.grid[r][c] = game.board.new_block((r + c * 2) % 5)


func _run() -> void:
	await _wait(0.35)
	game.probe_lock = true
	var ach = root.get_node("Achievements")
	if ach.unlocked.is_connected(game._on_achievement):
		ach.unlocked.disconnect(game._on_achievement)
	if game.aim_overlay.gui_input.is_connected(game._on_aim_input):
		game.aim_overlay.gui_input.disconnect(game._on_aim_input)
	game.skip_intro()
	await _wait(0.75)
	_prep_board()
	_fill_latin()
	print("WRAP PROBE style=", game.wrap_fx_style)
	await _wait(0.45)

	# --- Lv.1: 5 s ---
	game.spells.spells["linen_wrap"].charge = 100.0
	game.spells.spells["linen_wrap"].level = 1
	game._begin_spell_aim("linen_wrap")
	await _wait(0.3)
	await _stroke(_spring(), 0.7)
	await _wait(5.6)

	# --- Lv.3: 15 s (longer countdown: 15 beads) ---
	_prep_board()
	_fill_latin()
	game.spells.upgrade_spell("linen_wrap")
	game.spells.upgrade_spell("linen_wrap")
	await _wait(0.35)
	game.spells.spells["linen_wrap"].charge = 100.0
	game._begin_spell_aim("linen_wrap")
	await _wait(0.3)
	await _stroke(_spring(), 0.7)
	await _wait(7.2)
	print("WRAP PROBE END t=", game.time)
	quit(0)
