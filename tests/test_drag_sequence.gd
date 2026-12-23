extends SceneTree
## Fixes of 2026-12-22: a whole drag of one stone (press to release) is ONE move of the Sequence, judged when the finger
## lets go; the Sequence multiplier stops at x16; with Restless Sands the walking mummies still march for as long as the
## stop would have lasted, while the stack keeps rising.
## Run: godot --headless --path . -s res://tests/test_drag_sequence.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const RunStateScript = preload("res://scripts/run_state.gd")
const DT := 1.0 / 60.0

var passes := 0
var fails := 0
var failed := 0                  # move_failed emissions of the board under test
var matches: Array = []          # [stones, from the player's move, further match of the same drag]


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _fill(b, rows: Array) -> void:
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = null
	for i in rows.size():
		for c in b.COLS:
			var ch: String = rows[i][c]
			if ch != ".":
				b.grid[b.ROWS - rows.size() + i][c] = b.new_block(int(ch))


func _board(rows: Array):
	var b = BoardScript.new()
	b.rng.seed = 7
	b.rise_speed = 0.0
	_fill(b, rows)
	failed = 0
	matches = []
	b.move_failed.connect(func(): failed += 1)
	b.blocks_cleared.connect(func(n, _l, power, _c, _s):
		if not power:
			matches.append([n, b.last_clear_from_move, b.last_clear_same_move]))
	return b


func _steps(b, secs: float) -> void:
	for i in int(round(secs / DT)):
		b.step(DT)


func _at(b, c: int, r := 11) -> Vector2:
	return b.cell_center(Vector2i(c, r))


func _run() -> void:
	await process_frame
	_test_one_move()
	_test_match_on_the_way()
	_test_quick_moves()
	_test_other_rules()
	await _test_game_sequence()
	await _test_cap()
	await _test_restless_mummies()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_one_move() -> void:
	# the 0 of column 0 has to reach column 2 to close 0-0-0
	var b = _board(["012003"])
	b.press(_at(b, 0))
	b.drag(_at(b, 1))
	_steps(b, 0.6)
	check(failed == 0 and not b.move_pending(), "a stone resting on the middle column does not end the move, nor holds the clock")
	b.drag(_at(b, 2))
	_steps(b, 0.2)
	b.release()
	_steps(b, 0.3)
	check(matches == [[3, true, false]] and failed == 0, "slow two-column drag: one match of the player, no failed move (%s, %d)" % [str(matches), failed])
	b.free()
	# the same drag with nothing to match
	b = _board(["012340"])
	b.press(_at(b, 0))
	for c in [1, 2, 3]:
		b.drag(_at(b, c))
		_steps(b, 0.3)
	check(failed == 0, "nothing matched yet: the move is still open while the finger holds the stone")
	b.release()
	check(failed == 1, "and it fails when the finger lets go")
	_steps(b, 0.3)
	check(failed == 1 and matches.is_empty(), "only once")
	# let go while the last step is still settling: judged as soon as it rests
	b.press(_at(b, 0))
	b.drag(_at(b, 1))
	_steps(b, 0.3)
	b.drag(_at(b, 2))
	b.release()
	check(failed == 1, "released in the middle of a swap: waits for it")
	_steps(b, 0.3)
	check(failed == 2, "and fails once it settles, once")
	b.free()
	# last step settles into the match after the release
	b = _board(["012003"])
	b.press(_at(b, 0))
	b.drag(_at(b, 1))
	_steps(b, 0.3)
	b.drag(_at(b, 2))
	b.release()
	_steps(b, 0.3)
	check(matches == [[3, true, false]] and failed == 0, "released during the last step: the match still belongs to the move")
	b.free()
	# a press with no swap is no move
	b = _board(["012340"])
	b.press(_at(b, 0))
	_steps(b, 0.3)
	b.release()
	_steps(b, 0.3)
	check(failed == 0, "holding a stone without moving it is not a move")
	b.free()


func _test_match_on_the_way() -> void:
	# carrying the 3 to the right hands a 0 to column 0 and a 1 to column 1: two matches of one drag
	var b = _board(["01....", "01....", "301240"])
	var carried = b.grid[11][0]
	b.press(_at(b, 0))
	b.drag(_at(b, 1))
	_steps(b, 0.2)
	check(matches == [[3, true, false]], "a match on the way is the match of the move")
	b.drag(_at(b, 2))
	_steps(b, 0.2)
	check(matches == [[3, true, false], [3, true, true]], "a second match of the same drag is the player's too, marked as the same move (%s)" % str(matches))
	b.drag(_at(b, 3))
	_steps(b, 0.3)
	check(is_same(b.grid[11][3], carried), "the finger still holds the same stone")
	b.release()
	_steps(b, 0.6)
	check(failed == 0, "the rest of a drag that already matched cannot fail")
	b.press(_at(b, 4))
	b.drag(_at(b, 5))
	b.release()
	_steps(b, 0.3)
	check(failed == 1, "the next drag is a new move and can fail")
	b.free()
	# the boss curse on the next match sees every real match of the drag
	b = _board(["01....", "01....", "301240"])
	b.press(_at(b, 0))
	b.drag(_at(b, 1))
	_steps(b, 0.2)
	b.doom_armed = true
	b.drag(_at(b, 2))
	_steps(b, 0.1)
	check(not b.doom_armed and b.doom_left == 3, "the curse on the next match sees a second match of the drag")
	b.free()
	# the stone matched and another one fell under the finger: from there on it is another move
	b = _board(["..4...", "012003"])
	b.press(_at(b, 0))
	b.drag(_at(b, 1))
	_steps(b, 0.2)
	b.drag(_at(b, 2))
	_steps(b, 1.5)
	check(matches.size() == 1 and b.grid[11][2] != null and b.grid[11][2].t == 4 and b.drag_active, "the stone above fell under the finger")
	b.drag(_at(b, 3))
	_steps(b, 0.3)
	check(failed == 0, "carrying it is a new move")
	b.release()
	_steps(b, 0.3)
	check(failed == 1, "that fails by itself")
	b.free()


func _test_quick_moves() -> void:
	# a single swap that fails is still judged when it settles, even with the finger already on another stone
	var b = _board(["012340"])
	b.press(_at(b, 0))
	b.drag(_at(b, 1))
	b.release()
	b.press(_at(b, 4))
	_steps(b, 0.2)
	check(failed == 1, "single swap: fails when it settles, with another stone held or not")
	b.release()
	check(failed == 1, "a stone only touched adds no failure")
	b.free()
	# bots and tests swap with no finger: judged on the spot, as before
	b = _board(["012340"])
	b.try_swap(11, 0)
	_steps(b, 0.2)
	check(failed == 1, "a swap with no finger fails when it settles")
	b.free()
	# a matched drag still settling does not lend its immunity to the next one
	b = _board(["0.....", "0.....", "301240"])
	b.press(_at(b, 0))
	b.drag(_at(b, 1))
	_steps(b, 0.2)
	b.drag(_at(b, 2))
	b.release()
	b.press(_at(b, 4))
	b.drag(_at(b, 5))
	_steps(b, 0.3)
	check(failed == 0, "the new drag waits for its own release")
	b.release()
	check(failed == 1, "and fails on its own")
	b.free()


func _test_other_rules() -> void:
	# sand: every step of the drag wears it, the third swap crumbles it
	var b = _board(["012340"])
	b.grid[11][0].sp = "sand"
	b.press(_at(b, 0))
	b.drag(_at(b, 1))
	_steps(b, 0.2)
	b.drag(_at(b, 2))
	_steps(b, 0.2)
	check(int(b.grid[11][2].sand_moves) == 2, "sand: two steps of one drag wear it twice")
	b.drag(_at(b, 3))
	_steps(b, 0.2)
	check(b.grid[11][3] == null, "sand: the third step crumbles it")
	b.release()
	check(failed == 1, "sand: the drag that crumbled it with no match fails on release")
	b.free()
	# seal: a touch is a tap, a drag is not
	b = _board(["012340"])
	b.grid[11][0].sp = "seal"
	b.press(_at(b, 0))
	b.release()
	check(int(b.grid[11][0].hits) == 1 and failed == 0, "seal: a tap still counts, and is no move")
	b.press(_at(b, 0))
	b.drag(_at(b, 1))
	_steps(b, 0.2)
	b.release()
	check(int(b.grid[11][1].hits) == 1 and failed == 1, "seal: carrying it is a move, not a tap")
	b.free()
	# metal: refuses to move among stones, so there is no move to fail
	b = _board(["012340"])
	b.grid[11][1].sp = "metal"
	b.press(_at(b, 1))
	b.drag(_at(b, 2))
	_steps(b, 0.2)
	b.release()
	check(b.grid[11][1].sp == "metal" and failed == 0, "metal: a refused drag is not a move")
	b.free()


func _game(god := "ra"):
	var g = load("res://scripts/game_3d.gd").new(god, false, {}, "")
	g.probe_lock = true
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	g.board.running = true
	g.board.rise_pause = 1e9
	return g


func _run_game(g, secs: float) -> void:
	for i in int(round(secs / DT)):
		g.board.step(DT)
		g._update_sequence(DT)


func _sequence(g, level: int) -> void:
	g.seq_level = level
	g.seq_timer = 2.0


func _test_game_sequence() -> void:
	var g = _game()
	var b = g.board
	_fill(b, ["012003"])
	_sequence(g, 3)
	b.press(_at(b, 0))
	b.drag(_at(b, 1))
	_run_game(g, 0.5)
	check(g.seq_level == 3, "game: the xN survives the middle column")
	check(g.seq_timer < 1.65 and g.seq_timer > 1.4, "game: and its clock ran while the stone was held (%.2f s)" % g.seq_timer)
	b.drag(_at(b, 2))
	_run_game(g, 0.2)
	b.release()
	check(g.seq_level == 4 and g.seq_timer > 1.8, "game: the match of the slow drag raises the Sequence once (%d)" % g.seq_level)
	# held forever: the window runs out by itself
	_fill(b, ["012340"])
	_sequence(g, 3)
	b.press(_at(b, 0))
	b.drag(_at(b, 1))
	_run_game(g, 2.3)
	check(g.seq_level == 0, "game: a held stone does not freeze the window")
	b.release()
	# carrying it back and forth does not hold the window open either
	_fill(b, ["012340"])
	_sequence(g, 3)
	b.press(_at(b, 0))
	var t := 0.0
	while g.seq_level > 0 and t < 6.0:
		for c in [1, 0]:
			b.drag(_at(b, c))
			_run_game(g, 0.1)
			t += 0.1
	check(t < 2.6, "game: nor does carrying it back and forth (%.1f s)" % t)
	b.release()
	# two matches of one drag: one step of the Sequence, both with its multiplier, both renew the light
	_fill(b, ["01....", "01....", "301240"])
	_sequence(g, 1)
	b.press(_at(b, 0))
	var s0: int = g.score
	b.drag(_at(b, 1))
	_run_game(g, 0.5)
	check(g.seq_level == 2 and g.score - s0 == 60, "game: first match of the drag is x2 (%d)" % (g.score - s0))
	s0 = g.score
	b.drag(_at(b, 2))
	_run_game(g, 0.12)
	check(g.seq_level == 2 and g.score - s0 == 60 and g.seq_timer > 1.8,
		"game: the second one keeps the x2 and renews the light (level %d, %d, %.2f s)" % [g.seq_level, g.score - s0, g.seq_timer])
	b.release()
	_run_game(g, 0.4)
	# and a whole drag with no match ends it
	_fill(b, ["012340"])
	_sequence(g, 3)
	b.press(_at(b, 0))
	b.drag(_at(b, 1))
	_run_game(g, 0.2)
	b.drag(_at(b, 2))
	_run_game(g, 0.2)
	check(g.seq_level == 3, "game: open until the finger lets go")
	b.release()
	check(g.seq_level == 0, "game: a whole drag with no match ends the Sequence")
	g.queue_free()
	await process_frame


func _test_cap() -> void:
	var data = root.get_node("Data")
	var mults := []
	for lv in [0, 1, 2, 3, 4, 5, 6, 7, 40]:
		mults.append(data.seq_mult(lv))
	check(data.SEQ_MULT_MAX == 16 and mults == [1, 1, 2, 4, 8, 16, 16, 16, 16], "multiplier: x2 x4 x8 x16 and it stays (%s)" % str(mults))
	var g = _game()
	g.score = 0
	g.phase = 60   # no phase change in the middle of the count
	var got := []
	for i in 8:
		g.board.last_clear_from_move = true
		var s0: int = g.score
		g.seq_timer = 0.3
		g._on_cleared(3, 1, false, Vector2(240, 600), 0)
		got.append(g.score - s0)
	check(got == [30, 60, 120, 240, 480, 480, 480, 480], "a trio pays at most x16 (%s)" % str(got))
	check(g.seq_level == 8 and g.seq_timer > 1.9, "the level keeps counting and every match renews the light (%d)" % g.seq_level)
	check(g._hud_phase_value() == "×16", "HUD: %s" % g._hud_phase_value())
	g.seq_widget._process(DT)
	check(g.seq_widget.word.text == "×16", "river: %s" % g.seq_widget.word.text)
	g.queue_free()
	await process_frame


## [mummy steps, seconds with the mummies free to march, highest rise_pause, px the stack rose, walkers left]
func _march(relic: bool, rise: float) -> Array:
	var b = BoardScript.new()
	b.rng.seed = 42
	b._empty_grid()
	b.rise_speed = rise
	b.grace_time = 999.0
	b.no_stop = relic
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = null if r < 4 else b.new_block((r + c * 2) % 5)
	# the 2 of the corner has to walk two cells to the pair; a vertical five opens a stop of 0.8 s
	b.grid[11][0].t = 2
	b.grid[11][3].t = 2
	b.grid[11][4].t = 2
	for r in [5, 6, 8, 9]:
		b.grid[r][2].t = 1
	b.grid[7][2].t = 3
	b.grid[7][3].t = 1
	b.grid[11][0].walk = 1
	var steps := [0]
	b.walker_stepped.connect(func(_c, _w): steps[0] += 1)
	b.try_swap(7, 2)
	var free_t := 0.0
	var top := 0.0
	var t := 0.0
	while t < 6.0:
		b.step(DT)
		t += DT
		top = maxf(top, b.rise_pause)
		free_t += DT if b.walk_active() else 0.0
	var out := [steps[0], free_t, top, b.rise_offset, b.walk_count()]
	b.free()
	return out


func _test_restless_mummies() -> void:
	var plain := _march(false, 0.0)
	var relic := _march(true, 0.0)
	check(plain[2] > 0.5 and relic[2] == 0.0, "Restless Sands: no stop (%.2f s against %.2f s)" % [relic[2], plain[2]])
	check(relic[0] >= 2 and relic[0] == plain[0] and relic[4] == 0, "and the mummy walks to its match all the same (%d steps, %d)" % [relic[0], plain[0]])
	check(absf(float(relic[1]) - float(plain[1])) < 0.02, "for as long as the stop would have lasted (%.2f s, %.2f s)" % [relic[1], plain[1]])
	var rising := _march(true, 10.0)
	var held := _march(false, 10.0)
	check(rising[3] - held[3] > 5.0, "while the stack keeps rising (%.0f px in 6 s, %.0f with the stop)" % [rising[3], held[3]])
	# a plain three opens the same short walk with and without the relic, and nothing walks at rest
	var b = _board(["002013"])
	b.no_stop = true
	check(not b.walk_active(), "at rest nothing walks")
	b.try_swap(11, 2)
	_steps(b, 0.12)
	check(b.walk_active() and b.walk_stop == 0.0, "a plain three opens the short walk window too")
	_steps(b, 1.0)
	check(not b.walk_active(), "and it closes")
	b.free()
	# the march is part of the saved run
	var g = _game("anubis")
	g.board.walk_stop = 0.7
	var d: Dictionary = RunStateScript.serialize(g)
	g.board.walk_stop = 0.0
	RunStateScript.restore(g, d)
	check(is_equal_approx(g.board.walk_stop, 0.7), "saved and restored with the run")
	g.queue_free()
	await process_frame
