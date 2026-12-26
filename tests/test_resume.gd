extends SceneTree
## Resume round trip for the 3D run (scripts/game_3d.gd + scripts/run_state.gd): save the run, rebuild
## it from the saved data and compare board and score. Only test files are touched (never the real save). Run:
## godot --headless --path . -s res://tests/test_resume.gd -- --fresh

const TIMEOUT_S := 120.0

var passes := 0
var fails := 0
var save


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
	print("TIMEOUT: test_resume exceeded %.0f s" % TIMEOUT_S)
	quit(2)


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	if save.path != "user://test_save.json" or save.run_path != "user://test_run.json":
		save.path = "user://test_save.json"
		save.run_path = "user://test_run.json"
		save._reset_fields()
		for p in [save.path, save.run_path]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	check(save.run_path == "user://test_run.json", "test uses the test run file")
	save.clear_run()
	var game_script = load("res://scripts/game_3d.gd")
	var first = game_script.new("ra", false, {})
	root.add_child(first)
	await _wait(0.4)
	first.score = 4321
	first.phase = 3
	var data_node = root.get_node("Data")
	var relic_id := String(data_node.RELICS[0].id)
	first.relics = [relic_id]
	first._recompute_relic_mods()
	first.chain_peak = 5
	first.max_combo = 4
	first.chains_made = 2
	first.board.rng.seed = 12345
	first.board.rng.state = 987654321
	first.spells.spells.line_cut.charge = 100.0
	first.spells.spells.sun_beam.level = 2
	for r in Board.ROWS:
		for c in Board.COLS:
			first.board.grid[r][c] = null
	var b1 = first.board.new_block(2, 777)
	b1.sp = "mummy"
	b1.hits = 3
	b1.mummy_t = 1.5
	b1.mummy_target = Vector2i(4, 5)
	b1.throw_armed = true
	first.board.grid[11][1] = b1
	var b2 = first.board.new_block(4, 888)
	b2.sp = "radiant"
	b2.s = Board.S.CLEAR
	b2.timer = 0.25
	b2.chain = true
	b2.mode = "snap"
	first.board.grid[10][3] = b2
	first.board.grid[9][2] = first.board.new_block(1, 555)
	first.board.next_row = [0, 1, 2, 3, 4, 0]
	first.board.next_seeds = [11, 22, 33, 44, 55, 66]
	first.board.rise_offset = 12.5
	first.board.rise_pause = 1.5
	first._save_run()
	check(save.has_run(), "run file was written")
	var saved: Dictionary = save.load_run()
	check(not saved.is_empty(), "run file is valid JSON")
	var grid_before: Array = saved.get("grid", [])
	first.queue_free()
	await _wait(0.1)

	var second = game_script.new("ra", false, saved)
	root.add_child(second)
	second.board.running = false
	check(second.score == 4321, "score restored")
	check(second.phase == 3, "phase restored")
	check(second.relics == [relic_id], "relics restored")
	check(second.chain_peak == 5 and second.max_combo == 4 and second.chains_made == 2, "counters restored")
	check(is_equal_approx(second.spells.get_charge("line_cut"), 100.0) and second.spells.get_level("sun_beam") == 2,
		"spells restored")
	check(second.board.rng.state == 987654321, "board RNG state restored")
	check(second.board.rise_offset == 12.5 and second.board.next_row == [0, 1, 2, 3, 4, 0],
		"board counters restored")
	var grid_ok := true
	for r in Board.ROWS:
		for c in Board.COLS:
			var want = grid_before[r][c]
			var got = second.board.grid[r][c]
			if want == null:
				grid_ok = grid_ok and got == null
			else:
				grid_ok = grid_ok and got != null and _same_block(want, got)
	check(grid_ok, "board grid and every block field restored")
	second.queue_free()
	await _wait(0.05)

	# the entrance stops the waves with the board: none falls while the warning cards are hidden
	saved.counters.mummy_timer = 0.5
	saved.counters.time = 60.0
	var third = game_script.new("ra", false, saved)
	third.probe_lock = true
	root.add_child(third)
	var frozen: bool = third.intro_active and not third.board.running
	for i in 600:
		if not third.intro_active:
			break
		frozen = frozen and not third.board.running
		await process_frame
	check(frozen, "a resumed run's board stays frozen while the entrance plays")
	check(not third.intro_active and third.board.mummy_count() == 1 and absf(third.mummy_timer - 0.5) < 0.1, "no wave falls during the entrance")
	await _wait(0.8)
	check(third.board.mummy_count() > 1, "it falls when its time comes")
	third.queue_free()
	await _wait(0.05)
	save.clear_run()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _same_block(want: Dictionary, got: Dictionary) -> bool:
	if int(got.uid) != int(want.uid) or int(got.t) != int(want.t) or int(got.s) != int(want.s):
		return false
	for k in ["timer", "sx", "sx0", "fy", "fall", "sy", "sy0", "pop", "fx_t", "fx_total", "crack_t", "mummy_t"]:
		if absf(float(got[k]) - float(want[k])) > 0.0001:
			return false
	for k in ["sp", "mode", "mummy_cause"]:
		if String(got[k]) != String(want[k]):
			return false
	if bool(got.chain) != bool(want.chain) or bool(got.throw_armed) != bool(want.throw_armed):
		return false
	if int(got.hits) != int(want.hits) or int(got.seed) != int(want.seed):
		return false
	var gt: Vector2i = got.mummy_target
	var wm = want.mummy_target
	if not (wm is Array and wm.size() == 2 and int(wm[0]) == gt.x and int(wm[1]) == gt.y):
		return false
	return true
