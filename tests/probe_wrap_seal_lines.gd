extends SceneTree
## Amarras de Linho: Option C refined "Talismã em Linhas" (--wrap-fx=7) with BLUE-FIRE SEALS on Option B.
## Records the three levels with the REAL stack behaviour of the spell: the stack KEEPS RISING during the wrap,
## reaches the top (no space left), stays locked there without topping out while the wrap lasts, and only after
## the wrap expires does the board resume (the probe resets just before the top-out grace ends).
##   Lv.1 (5 s, 1 strip of 5 seals):  stack from row 4 -> reaches top ~3.4 s into the wrap, holds ~1.6 s
##   Lv.2 (10 s, 2 strips of 5 seals): stack from row 5 -> reaches top ~6.6 s into the wrap, holds ~3.4 s
##   Lv.3 (15 s, 3 strips of 5 seals): stack from row 6 -> reaches top ~11.8 s into the wrap, holds ~3.2 s
##   godot --path . --resolution 720x1280 --write-movie captures/anubis/wrap_seal_lines.avi --fixed-fps 30 \
##         -s res://tests/probe_wrap_seal_lines.gd -- --fresh --wrap-fx=7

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


## Fresh staged stack: flat latin rows top_row..11 (top_row empty rows above), timers off, and the REAL rise
## running at `spr` seconds per row (top_row rows to climb until the top locks under the wrap).
func _prep_board(top_row: int, spr: float) -> void:
	game.demo_reset(11, 9)
	game.board.rise_speed = 80.0 / spr
	game.board.rise_pause = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.sand_timer = 1e9
	game.score = 0
	game.spells.next_upgrade_score = 100000000
	game.relic_offers_pending = 0
	for r in range(0, top_row):
		for c in 6:
			game.board.grid[r][c] = null
	for r in range(top_row, 12):
		for c in 6:
			game.board.grid[r][c] = game.board.new_block((r + c * 2) % 5)


func _cast(total: float, label: String) -> void:
	print("MARK aim_", label, " f=", Engine.get_frames_drawn(), " t=", game.time)
	game.spells.spells["linen_wrap"].charge = 100.0
	game._begin_spell_aim("linen_wrap")
	await _wait(0.3)
	await _stroke(_spring(), 0.7)
	print("MARK cast_", label, " f=", Engine.get_frames_drawn(), " t=", game.time)
	while game.spells.is_wrap_active():
		await process_frame
	print("MARK end_", label, " f=", Engine.get_frames_drawn(), " t=", game.time, " over=", game.board.over, " top=", game.board.row_occupied(0))
	# hold a little after the wrap expires (before the 1.6 s top-out grace ends) so the cut shows the wrap gone
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 700:
		await process_frame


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
	print("WRAP SEAL LINES style=", game.wrap_fx_style, " rise=", game.board.rise_speed)
	await _wait(0.35)

	# --- Lv.1: 5 s, 1 strip of 5 seals; stack climbs 4 rows at 1.2 s/row ---
	_prep_board(4, 1.2)
	game.spells.spells["linen_wrap"].level = 1
	await _wait(0.35)
	await _cast(5.0, "lv1")

	# --- Lv.2: 10 s, 2 strips of 5 seals; stack climbs 5 rows at 1.6 s/row ---
	_prep_board(5, 1.6)
	game.spells.upgrade_spell("linen_wrap")
	await _wait(0.35)
	await _cast(10.0, "lv2")

	# --- Lv.3: 15 s, 3 strips of 5 seals; stack climbs 6 rows at 2.2 s/row ---
	_prep_board(6, 2.2)
	game.spells.upgrade_spell("linen_wrap")
	game.spells.upgrade_spell("linen_wrap")
	await _wait(0.35)
	await _cast(15.0, "lv3")

	print("WRAP SEAL LINES END t=", game.time, " over=", game.board.over, " top_row_occ=", game.board.row_occupied(0))
	quit(0)
