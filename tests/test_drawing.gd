extends SceneTree
## Drawing-spell grades in the real 3D run (creator, 2026-12-16): Divine Light (triangle) and Light Burst (X) always
## cast, even when the drawing is wrong or incomplete, and the drawing earns NICE +100, GOOD +500 or PERFECT +1000.
## line_cut and sun_beam are not drawing spells and get no grade. Run:
## godot --headless --path . -s res://tests/test_drawing.gd -- --fresh

var fails := 0
var passes := 0
var game
var mid := Vector2(360, 690)   # BOARD_POS (120, 210) + board half (240, 480)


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
	game = load("res://scripts/game_3d.gd").new("ra")
	root.add_child(game)
	_run.call_deferred()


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


## Draws a polyline through the game's real aim input handler (press, motions, release).
func _draw(points: Array) -> void:
	game._on_aim_input(_btn(points[0], true))
	for i in range(1, points.size()):
		game._on_aim_input(_motion(points[i]))
	game._on_aim_input(_btn(points[points.size() - 1], false))


func _trace(offsets: Array, steps := 8) -> Array:
	var pts := []
	for i in range(1, offsets.size()):
		var a: Vector2 = mid + offsets[i - 1]
		var b: Vector2 = mid + offsets[i]
		for k in steps:
			pts.append(a.lerp(b, float(k) / steps))
	pts.append(mid + offsets[offsets.size() - 1])
	return pts


func _charge(sid: String) -> void:
	game.spells.spells[sid].charge = 100.0
	game.spells.spells[sid].cooldown = 0.0


func _run() -> void:
	await _wait(0.6)
	game.demo_reset(11, 8)
	game.board.rise_pause = 1e9
	game.apep_timer = 1e9
	game.spells.spells.divine_light.charge = 0.0
	await _wait(0.2)
	for k in ["grade_miss", "grade_nice", "grade_good", "grade_perfect", "divine_light"]:
		check(game.sfx.has(k), "sound loaded: %s" % k)
	var tri := [Vector2(0, -110), Vector2(110, 90), Vector2(-110, 90)]
	var tri_closed := [tri[0], tri[1], tri[2], tri[0]]
	var x1 := [Vector2(-95, -95), Vector2(95, 95)]
	var x2 := [Vector2(95, -95), Vector2(-95, 95)]

	# --- Divine Light: clean triangle = PERFECT +1000 ---
	_charge("divine_light")
	game.score = 0
	game._begin_spell_aim("divine_light")
	await _wait(0.05)
	check(game.spells.aiming_spell == "divine_light", "divine_light aim starts")
	var sun_before: float = float(game.sfx_last.get("sun_full", -1.0))
	_draw(_trace(tri_closed))
	await _wait(0.2)
	check(game.spells.aiming_spell == "" and game.spells.divine_light_left > 0.0, "clean triangle casts Divine Light normally")
	check(game.sfx_last.has("divine_light") and float(game.sfx_last.get("sun_full", -1.0)) <= sun_before + 0.001,
		"Divine Light cast plays its own sound (Option A), not the old sun_full")
	check(game.score == 1000, "PERFECT triangle adds 1000 points (%d)" % game.score)
	check(game.spells.get_charge("divine_light") == 0.0, "Divine Light charge is spent on the cast")
	check(game.sfx_last.has("grade_perfect"), "PERFECT plays the chosen set A sound (grade_perfect)")

	# --- Divine Light: open triangle (2 of 3 sides) = GOOD +500 ---
	game.spells.divine_light_left = 0.0
	_charge("divine_light")
	game.score = 0
	game._begin_spell_aim("divine_light")
	await _wait(0.05)
	_draw(_trace(tri))
	await _wait(0.2)
	check(game.spells.aiming_spell == "" and game.spells.divine_light_left > 0.0, "half-traced triangle still casts Divine Light")
	check(game.score == 500, "GOOD triangle adds 500 points (%d)" % game.score)
	check(game.sfx_last.has("grade_good"), "GOOD plays the chosen set A sound (grade_good)")

	# --- Divine Light: one side of the triangle (~45% correct) = NICE +100 ---
	game.spells.divine_light_left = 0.0
	_charge("divine_light")
	game.score = 0
	game._begin_spell_aim("divine_light")
	await _wait(0.05)
	_draw(_trace([tri[0], tri[1]]))
	await _wait(0.2)
	check(game.spells.aiming_spell == "" and game.spells.divine_light_left > 0.0, "partial triangle casts Divine Light normally")
	check(game.score == 100, "NICE (about 25%% correct) adds 100 points (%d)" % game.score)
	check(game.sfx_last.has("grade_nice"), "NICE plays the chosen set A sound (grade_nice)")
	check(not game.sfx_last.has("grade_miss"), "NICE does not play the miss sound")

	# --- Divine Light: wrong drawing far from the stencil = Try again!, no points, spell still casts ---
	game.spells.divine_light_left = 0.0
	_charge("divine_light")
	game.score = 0
	game._begin_spell_aim("divine_light")
	await _wait(0.05)
	var miss_before: float = float(game.sfx_last.get("grade_miss", -1.0))
	_draw([Vector2(200, 300), Vector2(300, 300), Vector2(400, 300)])
	await _wait(0.2)
	check(game.spells.aiming_spell == "" and game.spells.divine_light_left > 0.0, "wrong drawing still casts Divine Light normally")
	check(game.score == 0, "a drawing that does not attempt the stencil earns no NICE and no points (%d)" % game.score)
	check(game.sfx_last.has("grade_miss") and float(game.sfx_last.get("grade_miss", -1.0)) > miss_before, "the missed drawing plays the chosen set A miss sound (grade_miss)")
	check(game.tr("GRADE_TRY_AGAIN") == "better drawings, more points!", "missed drawing shows 'better drawings, more points!' (%s)" % game.tr("GRADE_TRY_AGAIN"))

	# --- Light Burst: X as two strokes = PERFECT +1000; the first stroke does not cast yet ---
	_charge("light_burst")
	game.score = 0
	game._begin_spell_aim("light_burst")
	await _wait(0.05)
	_draw(_trace(x1))
	await _wait(0.05)
	check(game.spells.aiming_spell == "light_burst", "first diagonal keeps Light Burst aiming (waits for the second stroke)")
	var gp_before: float = float(game.sfx_last.get("grade_perfect", -1.0))
	_draw(_trace(x2))
	await _wait(0.2)
	check(game.spells.aiming_spell == "" and game.spells.get_charge("light_burst") == 0.0, "X drawn in two strokes casts Light Burst")
	check(game.score == 1000, "PERFECT X adds 1000 points (%d)" % game.score)
	check(float(game.sfx_last.get("grade_perfect", -1.0)) > gp_before, "PERFECT X plays grade_perfect again")
	var marked := 0
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = game.board.grid[r][c]
			if b != null and b.sp == "light_burst":
				marked += 1
	check(marked >= 1, "Light Burst marked a block after the graded cast (%d)" % marked)

	# --- Light Burst: one full diagonal + half of the other = GOOD +500 ---
	_charge("light_burst")
	game.score = 0
	game._begin_spell_aim("light_burst")
	await _wait(0.05)
	_draw(_trace(x1))
	_draw(_trace([x2[0], Vector2(0, 0)]))
	await _wait(0.2)
	check(game.spells.aiming_spell == "", "incomplete X (two strokes) still casts Light Burst")
	check(game.score == 500, "GOOD incomplete X adds 500 points (%d)" % game.score)

	# --- Light Burst: a single diagonal left alone still casts after the grace pause ---
	_charge("light_burst")
	game.score = 0
	game._begin_spell_aim("light_burst")
	await _wait(0.05)
	_draw(_trace(x1))
	await _wait(0.2)
	check(game.spells.aiming_spell == "light_burst" and game.score == 0, "single diagonal waits for the second stroke")
	await _wait(1.0)
	check(game.spells.aiming_spell == "" and game.spells.get_charge("light_burst") == 0.0, "single-stroke Light Burst still comes out after the pause")
	check(game.score == 500, "single clean diagonal = GOOD +500 (%d)" % game.score)

	# --- Light Burst: wrong drawing (two lines far from the X) still casts, Try again!, no points ---
	_charge("light_burst")
	game.score = 0
	game._begin_spell_aim("light_burst")
	await _wait(0.05)
	var miss_before2: float = float(game.sfx_last.get("grade_miss", -1.0))
	_draw([Vector2(200, 350), Vector2(350, 350)])
	_draw([Vector2(400, 350), Vector2(500, 350)])
	await _wait(0.2)
	check(game.spells.aiming_spell == "" and game.spells.get_charge("light_burst") == 0.0, "wrong drawing still casts Light Burst normally")
	check(game.score == 0, "Light Burst wrong drawing = miss, no bonus points (%d)" % game.score)
	check(game.sfx_last.has("grade_miss") and float(game.sfx_last.get("grade_miss", -1.0)) > miss_before2, "Light Burst missed drawing plays grade_miss")

	# --- line_cut (draw to cut) has no drawing grade: no bonus ---
	game.board._empty_grid()
	_charge("line_cut")
	game.score = 0
	game._begin_spell_aim("line_cut")
	await _wait(0.05)
	game.spells.ink_budget = 99.0
	_draw([Vector2(200, 700), Vector2(300, 700), Vector2(400, 700), Vector2(500, 700)])
	await _wait(0.3)
	check(game.spells.aiming_spell == "", "line_cut casts normally")
	check(game.score == 0, "line_cut awards no drawing grade bonus (%d)" % game.score)

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
