extends SceneTree
## Fixes of 2026-12-22: the stage clock stops with the board, a double match counts each stone for its own symbol, the idle
## hint shows with a red mummy on the board, Ink Pot / Sun Lens are only offered to a god that has the spell, and Solar
## Slash level 2+ cuts with a single stroke when the aim time ends. The sequence clock stops while a spell is aimed.
## Run: godot --headless --path . -s res://tests/test_fair_play.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const Journey = preload("res://scripts/journey.gd")
const DT := 1.0 / 30.0

var passes := 0
var fails := 0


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


func _game(god := "ra", stage := ""):
	var g = load("res://scripts/game_3d.gd").new(god, false, {}, stage)
	g.probe_lock = true
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	return g


func _fill(b, rows: Array) -> void:
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = null
	for i in rows.size():
		for c in b.COLS:
			var ch: String = rows[i][c]
			if ch != ".":
				b.grid[b.ROWS - rows.size() + i][c] = b.new_block(int(ch))


func _run() -> void:
	await process_frame
	_test_clock()
	_test_symbols()
	_test_hint()
	_test_relics()
	_test_one_stroke()
	_test_sequence_aim()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_clock() -> void:
	var trial := ""
	for st in Journey.stages():
		if String(st.goal.type) == "survive":
			trial = String(st.id)
			break
	var g = _game("ra", trial)
	g.board.running = false
	g.run_time = 5.0
	g.paused = true
	for i in 90 * 30:
		g._process(DT)
	check(absf(g.run_time - 5.0) < 0.001 and not g.game_over, "%s: 90 s paused do not advance the goal nor win it" % trial)
	g.paused = false
	g.choosing_upgrade = true
	for i in 30:
		g._process(DT)
	check(absf(g.run_time - 5.0) < 0.001, "an open relic / upgrade choice stops the clock too")
	g.choosing_upgrade = false
	for i in 30:
		g._process(DT)
	check(absf(g.run_time - 6.0) < 0.05 and g._goal_value() == int(g.run_time), "playing advances it (%.2f s)" % g.run_time)
	g.time = 500.0
	check(g._goal_value() < 10, "the animation clock does not count")
	g.run_time = float(g._goal_target()) + 0.1
	g._check_stage()
	check(g.game_over, "the goal is still won by surviving")
	g.free()
	# stars of a timed stage
	var s = _game("ra", "ra_1")
	s.time = 9999.0
	s.run_time = 10.0
	s._stage_won()
	check(int(root.get_node("Save").journey.get("ra_1", 0)) == 3, "a long pause no longer costs stars")
	s.free()


func _test_symbols() -> void:
	var save: Node = root.get_node("Save")
	var g = _game("ra", "ra_2")
	var sun := int(g.stage.goal.symbol)
	var other := (sun + 1) % 5
	for order in [[sun, other], [other, sun]]:
		g.stage_symbols = 0
		var keys := ["cleared_" + root.get_node("Data").SYMBOLS[sun], "cleared_" + root.get_node("Data").SYMBOLS[other]]
		var before := [save.stat(keys[0]), save.stat(keys[1])]
		_fill(g.board, ["%d%d%d%d%d%d" % [order[0], order[0], order[0], order[1], order[1], order[1]]])
		g.board._start_matches()
		check(g.stage_symbols == 3, "3 suns + 3 others in one clear: the goal goes up by 3 (%d)" % g.stage_symbols)
		check(save.stat(keys[0]) - before[0] == 3 and save.stat(keys[1]) - before[1] == 3, "each symbol keeps its own 3 stones")
	g.free()


func _test_hint() -> void:
	var g = _game()
	var b = g.board
	_fill(b, ["2.....", "343434", "001012"])
	b.grid[b.ROWS - 3][0].sp = "mummy"
	g.last_move = 0.0
	g.time = 10.0
	g._sync_pieces(DT)
	# the mummy swaps by itself with its neighbour: not a player move
	b.grid[b.ROWS - 3][0].s = BoardScript.S.SWAP
	g._sync_pieces(DT)
	check(g.last_move == 0.0, "a swap the player did not make does not delay the hint")
	b.grid[b.ROWS - 3][0].s = BoardScript.S.IDLE
	g._sync_pieces(DT)
	g.hint_check = 0.0
	g._update_hint(DT)
	check(g.hint_cells.size() == 2, "the hint shows with a red mummy on the board %s" % str(g.hint_cells))
	g.time = 20.0
	check(b.try_swap(b.ROWS - 2, 0), "the player swaps")
	g._sync_pieces(DT)
	check(g.last_move == 20.0 and g.hint_cells.is_empty(), "the player's own swap resets the wait and hides the hint")
	g.free()


func _test_relics() -> void:
	for god in ["ra", "anubis"]:
		var g = _game(god)
		for id in ["ink_pot", "sun_lens"]:
			check(g._relic_usable(id) == (god == "ra"), "%s offered to %s: %s" % [id, god, god == "ra"])
		g.free()
	var save: Node = root.get_node("Save")
	save.unlocked = []
	for r in root.get_node("Data").RELICS:
		save.unlocked.append(r.id)
	var a = _game("anubis")
	var bad := 0
	var short := 0
	for i in 400:
		a.phase = 1 + i % 8
		var offer: Array = a._roll_relic_offer()
		bad += int("ink_pot" in offer or "sun_lens" in offer)
		short += int(offer.size() < 3)
	check(bad == 0 and short == 0, "400 offers for Anubis: always full, never Ra's relics")
	a.free()


func _button(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	return e


func _stroke(g, row: int) -> void:
	var a: Vector2 = g.BOARD_POS + g.board.cell_center(Vector2i(0, row))
	g._on_aim_input(_button(a, true))
	for i in range(1, 9):
		var m := InputEventMouseMotion.new()
		m.position = a + Vector2(BoardScript.CELL * 2.0 * i / 8.0, 0.0)
		g._on_aim_input(m)
	g._on_aim_input(_button(a + Vector2(BoardScript.CELL * 2.0, 0.0), false))


## Runs the aim until it ends; returns the seconds it took.
func _run_aim(g) -> float:
	var t := 0.0
	while g.spells.aiming_spell != "" and t < 6.0:
		g._process(DT * Engine.time_scale)
		t += DT
	return t


func _test_one_stroke() -> void:
	for lv in [2, 3]:
		var g = _game()
		g.board.running = false
		var st: Dictionary = g.spells.spells.line_cut
		st.level = lv
		st.charge = 100.0
		g._begin_spell_aim("line_cut")
		_stroke(g, g.board.ROWS - 1)
		check(g.spells.aiming_spell == "line_cut", "level %d: the second stroke can still be drawn" % lv)
		var t := _run_aim(g)
		check(g.spells._paid.has("line_cut") and st.charge == 0.0 and st.cooldown == 0.0 and Engine.time_scale == 1.0,
			"level %d: one stroke cuts when the time ends (%.1f s), no fail cooldown" % [lv, t])
		# two strokes still cut at once
		g.spells._paid.clear()
		st.charge = 100.0
		g._begin_spell_aim("line_cut")
		_stroke(g, g.board.ROWS - 1)
		_stroke(g, g.board.ROWS - 2)
		check(g.spells.aiming_spell == "" and g.spells._paid.has("line_cut"), "level %d: the second stroke cuts right away" % lv)
		# nothing drawn: still a failed aim
		g.spells._paid.clear()
		st.charge = 100.0
		g._begin_spell_aim("line_cut")
		_run_aim(g)
		check(st.charge == 100.0 and st.cooldown > 9.0 and g.spells._paid.is_empty(), "level %d: no stroke still fails" % lv)
		g.free()


func _test_sequence_aim() -> void:
	for pair in [["ra", "sun_beam"], ["anubis", "mummy_path"]]:
		var g = _game(pair[0])
		g.board.running = false
		g.spells.spells[pair[1]].charge = 100.0
		g.seq_level = 3
		g.seq_timer = 1.5
		g._begin_spell_aim(pair[1])
		for i in 90:
			g._process(DT * Engine.time_scale)
		check(g.spells.aiming_spell == pair[1] and g.seq_level == 3 and is_equal_approx(g.seq_timer, 1.5),
			"%s: 3 s aiming do not spend the sequence (%.2f s left)" % [pair[1], g.seq_timer])
		g._drop_aim()
		for i in 15:
			g._process(DT)
		check(absf(g.seq_timer - 1.0) < 0.05, "%s: it runs again after the aim (%.2f s)" % [pair[1], g.seq_timer])
		for i in 45:
			g._process(DT)
		check(g.seq_level == 0, "%s: and still ends" % pair[1])
		g.free()
