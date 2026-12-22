extends SceneTree
## Wave 1 tuning: clear timing, fall hover, phase rise speed, original time stop, swipe-only raise pillar.

const TIMEOUT_S := 60.0
const DT := 1.0 / 60.0
const BoardScript = preload("res://scripts/board.gd")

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


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _initialize() -> void:
	var killer := create_timer(TIMEOUT_S, true, false, true)
	killer.timeout.connect(_on_timeout)
	_run.call_deferred()


func _on_timeout() -> void:
	print("TIMEOUT: test_wave1 exceeded %.0f s" % TIMEOUT_S)
	quit(2)


func _run() -> void:
	await process_frame
	var save = root.get_node("Save")
	var settings: Node = root.get_node("Settings")
	if save.path != "user://test_save.json" or save.run_path != "user://test_run.json" or settings.path != "user://test_settings.cfg":
		save.path = "user://test_save.json"
		save.run_path = "user://test_run.json"
		save._reset_fields()
		settings.path = "user://test_settings.cfg"
		settings.values = settings.DEFAULTS.duplicate(true)
		for p in [save.path, save.run_path, settings.path]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	await _wait(0.2)
	_test_clear_timing()
	_test_hover_time()
	_test_rise_speed()
	_test_time_stop()
	await _test_pillar_swipe()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _make_board():
	var b = BoardScript.new()
	b.rng.seed = 5
	b._empty_grid()
	b.rise_speed = 0.0
	return b


func _clear_secs(count: int) -> float:
	var b = _make_board()
	for c in count:
		b.grid[11][c] = b.new_block(0)
	var t := 0.0
	while t < 5.0:
		b.step(DT)
		t += DT
		var done := true
		for c in count:
			if b.grid[11][c] != null:
				done = false
		if done:
			break
	b.free()
	return t


func _test_clear_timing() -> void:
	var t3 := _clear_secs(3)
	var t4 := _clear_secs(4)
	check(absf(t3 - 0.55) < 0.08, "clear of 3 stones takes about 0.55 s, the original timing (%.2f)" % t3)
	check(t4 > t3 + 0.03, "longer matches take longer to clear (%.2f vs %.2f)" % [t4, t3])


func _test_hover_time() -> void:
	var b = _make_board()
	b.grid[9][2] = b.new_block(3)
	b.grid[10][2] = b.new_block(3)
	b.grid[11][2] = b.new_block(3)
	b.grid[8][2] = b.new_block(1)
	var t := 0.0
	var started := -1.0
	while t < 3.0:
		b.step(DT)
		t += DT
		if started < 0.0 and b.grid[8][2] != null and b.grid[8][2].s == b.S.FALL:
			started = t
		elif started >= 0.0 and b.grid[8][2] == null:
			break
	check(started >= 0.0 and t - started > 0.21 and t - started < 0.34,
		"block hangs before falling (~0.25 s, the original timing; measured %.2f)" % (t - started))
	b.free()


func _test_rise_speed() -> void:
	var old_phase: int = game.phase
	var old_mods: Dictionary = game.relic_mods.duplicate(true)
	game.relic_mods["rise_mult"] = 1.0
	game.relic_mods["rise_curse"] = 0.0
	game.phase = 1
	game._apply_rise()
	var s1: float = game.board.rise_speed
	game.phase = 8
	game._apply_rise()
	var s8: float = game.board.rise_speed
	game.phase = 12
	game._apply_rise()
	var s12: float = game.board.rise_speed
	game.phase = 1
	game.relic_mods["rise_mult"] = 2.0
	game._apply_rise()
	var s1x2: float = game.board.rise_speed
	check(absf(BoardScript.CELL / s1 - 14.0) < 0.01, "phase 1 rises in 14 s per row")
	check(absf(BoardScript.CELL / s8 - 2.5) < 0.01, "phase 8 rises in 2.5 s per row")
	# creator, 2026-12-21: the rise keeps accelerating above phase 8 (x0.94 per phase, floor 1.3 s per row)
	check(absf(BoardScript.CELL / s12 - 2.5 * pow(0.94, 4.0)) < 0.01, "phase 12 rises in 2.5 x 0.94^4 s per row")
	check(absf(s1x2 - s1 * 2.0) < 0.01, "relic rise multiplier still applies")
	game.phase = old_phase
	game.relic_mods = old_mods
	game._apply_rise()


func _combo_pause(close_to_top: bool) -> float:
	var b = _make_board()
	if close_to_top:
		b.grid[0][5] = b.new_block(4)
	b.grid[11][0] = b.new_block(3); b.grid[11][1] = b.new_block(3); b.grid[11][2] = b.new_block(3)
	b.grid[10][0] = b.new_block(3); b.grid[9][0] = b.new_block(3)
	b.step(DT)
	var p: float = b.rise_pause
	b.free()
	return p


func _test_time_stop() -> void:
	var safe := _combo_pause(false)
	var danger := _combo_pause(true)
	check(absf(safe - 0.8) < 0.01,
		"original time stop: 5-tile combo stops the rise 0.8 s (0.4 s per extra tile), held until settled (%.2f s)" % safe)
	check(absf(danger - safe) < 0.01,
		"original time stop: no 1.5x danger multiplier near the top (%.2f vs %.2f)" % [danger, safe])
	# chain +1 s and the original 4 s cap (over several chains)
	var b = _make_board()
	b.rise_pause = 3.8
	b.grid[11][0] = b.new_block(1); b.grid[11][1] = b.new_block(1); b.grid[11][1].chain = true
	b.grid[11][2] = b.new_block(1)
	b._start_matches()
	check(absf(b.rise_pause - 4.0) < 0.01, "original time stop: chain adds +1 s and the cap stays 4 s (%.2f s)" % b.rise_pause)
	b.free()


func _test_pillar_swipe() -> void:
	game.score = 0
	game.paused = false
	game.game_over = false
	game.choosing_upgrade = false
	var b = game.board
	b.running = true
	b.over = false
	b.push_active = false
	b.rise_offset = 0.0
	b.rise_speed = 0.0
	b.rng.seed = 42
	b.rise_pause = 1e9
	b._empty_grid()
	# let a couple of frames pass first: the 1.05 s timer below otherwise eats the long delta left by the synchronous
	# setup above
	await process_frame
	await process_frame
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = Vector2(50, 200)
	game._on_right_pillar_input(down)
	var base: int = game.score
	await _wait(1.05)
	var held: int = game.score - base
	check(held == 0, "holding the raise pillar without dragging raises nothing (got %d in 1.05 s)" % held)
	# swipe up: each 55 px of upward drag raises one row
	for y in [140.0, 146.0, 82.0]:
		var mv := InputEventMouseMotion.new()
		mv.position = Vector2(50, y)
		game._on_right_pillar_input(mv)
	var raised: int = game.score - base
	check(raised == 2, "swiping up the pillar raises one row per 55 px (got %d for two swipes)" % raised)
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = Vector2(50, 82)
	game._on_right_pillar_input(up)
