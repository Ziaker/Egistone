extends SceneTree
## The 2 s reflex timer at the top of the tower and the Shen Ring relic that lengthens it.
## Run: godot --headless --path . -s res://tests/test_top_out_grace.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const RunState = preload("res://scripts/run_state.gd")
const DT := 1.0 / 60.0
const TIMEOUT_S := 150.0

var passes := 0
var fails := 0
var topped := 0
var save
var data
var loc


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _on_topped() -> void:
	topped += 1


func _initialize() -> void:
	create_timer(TIMEOUT_S, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var settings: Node = root.get_node("Settings")
	save = root.get_node("Save")
	data = root.get_node("Data")
	loc = root.get_node("Locale")
	if save.path != "user://test_save.json" or save.run_path != "user://test_run.json" or settings.path != "user://test_settings.cfg":
		save.path = "user://test_save.json"
		save.run_path = "user://test_run.json"
		save._reset_fields()
		settings.path = "user://test_settings.cfg"
		settings.values = settings.DEFAULTS.duplicate(true)
		for p in [save.path, save.run_path, settings.path]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	Engine.time_scale = 1.0
	_test_board_alone()
	_test_game_relics()
	_test_altar_and_offer()
	_test_paused_and_choice()
	_test_run_state()
	Engine.time_scale = 1.0
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _stack_board(grace_time := -1.0):
	var b = BoardScript.new()
	b.rng.seed = 7
	b._empty_grid()
	b.rise_speed = 0.0
	b.over = false
	b.grace = 0.0
	b.rise_pause = 0.0
	b.push_active = false
	b.top_wrap = false
	b.time_stop = false
	for r in b.ROWS:
		b.grid[r][0] = b.new_block(r % 2)
	if grace_time > 0.0:
		b.grace_time = grace_time
	return b


func _step_s(b, seconds: float) -> void:
	for i in int(round(seconds / DT)):
		b.step(DT)


func _test_board_alone() -> void:
	check(is_equal_approx(BoardScript.GRACE_TIME, 2.0), "GRACE_TIME is 2.0 s")
	var b = _stack_board()
	check(is_equal_approx(b.grace_time, 2.0), "a board starts with 2.0 s of grace")
	topped = 0
	b.topped_out.connect(_on_topped)
	_step_s(b, 1.9)
	check(not b.over, "row 0 occupied: alive after 1.9 s")
	_step_s(b, 0.2)
	check(b.over and topped == 1, "row 0 occupied: over by 2.1 s, topped_out emitted once")
	b.free()

	for gt in [3.0, 4.0, 5.0]:
		b = _stack_board(gt)
		topped = 0
		b.topped_out.connect(_on_topped)
		_step_s(b, gt - 0.1)
		check(not b.over, "grace_time %.0f: alive 0.1 s before" % gt)
		_step_s(b, 0.2)
		check(b.over and topped == 1, "grace_time %.0f: over 0.1 s after" % gt)
		b.free()

	b = _stack_board()
	_step_s(b, 1.8)
	check(not b.over and b.grace > 1.7, "row 0 occupied for 1.8 s: the grace clock is running")
	b.grid[0][0] = null
	b.step(DT)
	check(is_zero_approx(b.grace), "row 0 emptied: grace is 0 after the next step")
	check(b.raise_now(), "row 0 emptied: the stack can be raised")
	var guard := 0
	while b.push_active and guard < 240:
		b.step(DT)
		guard += 1
	check(b.row_occupied(0) and not b.push_active, "row 0 emptied: the raised stack is back at row 0")
	topped = 0
	b.topped_out.connect(_on_topped)
	_step_s(b, 1.9)
	check(not b.over, "the stack back at row 0 has the whole time again (alive at 1.9 s)")
	_step_s(b, 0.2)
	check(b.over and topped == 1, "the stack back at row 0 tops out after the whole time")
	b.free()

	for from in [0.0, 37.0]:     # a push of a tower that had already climbed a part of the row
		b = _stack_board()
		b.grid[0][0] = null
		b.step(DT)
		b.rise_offset = from
		b.raise_now()
		var highest := 0.0
		guard = 0
		while b.push_active and guard < 240:
			b.step(DT)
			highest = maxf(highest, b.rise_offset)
			guard += 1
		check(highest < b.CELL and b.row_occupied(0), "push from %d px: the stone never goes through the brim" % int(from))
		check(is_zero_approx(b.rise_offset) and guard * DT < b.PUSH_TIME, "push from %d px: it stops where it meets the brim" % int(from))
		b.free()

	b = _stack_board()
	b.grace = 1.8
	b.rise_pause = 2.0
	b.grid[0][0] = null
	b.step(DT)
	check(is_zero_approx(b.grace), "row 0 emptied while rise_pause holds: grace is 0 after one step")
	b.free()

	b = _stack_board()
	b.grace = 1.8
	b.push_active = true
	b.push_t = 0.0
	b.push_from = 0.0
	b.grid[0][0] = null
	b.step(DT)
	check(is_zero_approx(b.grace), "row 0 emptied while push_active: grace is 0 after one step")
	b.free()

	b = _stack_board()
	b.grace = 1.8
	b.grid[0][0] = null
	var clearing = b.new_block(0)
	clearing.s = b.S.CLEAR
	clearing.timer = 10.0
	b.grid[5][2] = clearing
	b.step(DT)
	check(is_zero_approx(b.grace), "row 0 emptied while a block elsewhere clears: grace is 0 after one step")
	b.free()

	b = _stack_board()
	topped = 0
	b.topped_out.connect(_on_topped)
	b.top_wrap = true
	_step_s(b, 10.0)
	check(not b.over and topped == 0 and is_zero_approx(b.grace), "top_wrap: 10 s at the top without losing, grace 0")
	b.top_wrap = false
	_step_s(b, 1.9)
	check(not b.over, "top_wrap ended: alive after 1.9 s")
	_step_s(b, 0.2)
	check(b.over and topped == 1, "top_wrap ended: over after the full 2.0 s, emitted once")
	b.free()

	b = _stack_board()
	b.grace = 0.8
	b.time_stop = true
	_step_s(b, 5.0)
	check(is_equal_approx(b.grace, 0.8) and not b.over, "time_stop: grace stays exactly as it was for 5 s")
	b.time_stop = false
	_step_s(b, 1.1)
	check(not b.over, "time_stop over: the grace clock goes on (alive at 1.9 s)")
	_step_s(b, 0.2)
	check(b.over, "time_stop over: tops out when the grace runs out")
	b.free()

	b = _stack_board()
	b.over = true
	b.grace = 1.9
	b.revive()
	check(not b.over and is_zero_approx(b.grace), "revive clears the grace clock and the top-out")
	b.free()


func _game(resume := {}, stage := ""):
	var g = load("res://scripts/game_3d.gd").new("ra", false, resume, stage)
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	for k in ["apep", "mummy", "sand", "seal", "ink", "metal"]:
		g.set(k + "_timer", 1e9)
	return g


func _tick(g, s: float, until := Callable()) -> float:
	var t := 0.0
	while t < s - 0.0001 and not (until.is_valid() and until.call()):
		g._process(DT * Engine.time_scale)
		g.board._process(DT * Engine.time_scale)
		t += DT
	return t


func _fill_game_top(g) -> void:
	for r in g.board.ROWS:
		for c in g.board.COLS:
			g.board.grid[r][c] = null
	for r in g.board.ROWS:
		g.board.grid[r][0] = g.board.new_block(r % 2)


func _test_game_relics() -> void:
	var g = _game()
	g.relics = []
	g._recompute_relic_mods()
	check(is_equal_approx(g.board.grace_time, 2.0), "no Shen Ring: board grace_time is 2.0")
	check(g._relic_usable("shen_ring"), "Shen Ring is offered with 0 copies")
	for n in [1, 2, 3]:
		g.relics.append("shen_ring")
		g._recompute_relic_mods()
		check(is_equal_approx(g.board.grace_time, 2.0 + float(n)), "%d Shen Ring copies: board grace_time %.0f" % [n, 2.0 + n])
		check(g._relic_usable("shen_ring") == (n < 3), "%d Shen Ring copies: offered = %s" % [n, str(n < 3)])
	g.relics = []
	g._recompute_relic_mods()
	check(is_equal_approx(g.board.grace_time, 2.0), "removing the Shen Rings goes back to 2.0")
	g.free()
	var sr: Dictionary = data.relic("shen_ring")
	check(sr.get("rarity", "") == "rare" and bool(sr.get("stack", false)) and int(sr.get("max_copies", 0)) == 3
		and is_equal_approx(float(sr.get("mods", {}).get("grace_bonus", 0.0)), 1.0),
		"shen_ring: rare, stackable, max 3 copies, +1 s of grace")
	check(loc.text_in("en", "RELIC_SHEN_RING_NAME") == "Shen Ring"
		and loc.text_in("pt_BR", "RELIC_SHEN_RING_NAME") == "Anel Shen"
		and loc.text_in("en", "RELIC_SHEN_RING_DESC") != ""
		and loc.text_in("en", "RELIC_SHEN_RING_DESC") != "RELIC_SHEN_RING_DESC"
		and loc.text_in("pt_BR", "RELIC_SHEN_RING_DESC") != ""
		and loc.text_in("pt_BR", "RELIC_SHEN_RING_DESC") != "RELIC_SHEN_RING_DESC",
		"shen_ring has a name and description in English and Portuguese")
	check(loc.text_in("en", "CODEX_LORE_SHEN_RING") != "" and loc.text_in("pt_BR", "CODEX_LORE_SHEN_RING") != "",
		"shen_ring has Codex lore in English and Portuguese")


func _test_altar_and_offer() -> void:
	check(not ("shen_ring" in data.STARTING_RELICS), "shen_ring is not a starting relic")
	save.unlocked = []
	for r in data.RELICS:
		if r.id != "shen_ring":
			save.unlocked.append(r.id)
	save.coins = 100000
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var got := false
	for i in 200:
		save.spin_altar(rng)
		if "shen_ring" in save.unlocked:
			got = true
			break
	check(got, "shen_ring unlocks at the Altar")
	save.unlocked = ["shen_ring"]
	var g = _game()
	g.relics = []
	g.phase = 1
	g.rng_relics.seed = 7
	var offer: Array = g._roll_relic_offer()
	check("shen_ring" in offer, "an unlocked shen_ring appears in _roll_relic_offer (%s)" % str(offer))
	g.free()


func _test_paused_and_choice() -> void:
	var g = _game()
	_fill_game_top(g)
	check(g.board.row_occupied(0), "the game board has row 0 occupied")
	g.board.rise_pause = 0.0
	g.board.grace = 0.5
	g._toggle_pause()
	check(g.paused and not g.board.running, "the game's pause path stops the board")
	_tick(g, 1.0)
	check(is_equal_approx(g.board.grace, 0.5) and not g.board.over, "paused: grace does not move")
	g.free()

	g = _game()
	_fill_game_top(g)
	g.board.rise_pause = 0.0
	g.board.grace = 0.5
	g._open_upgrade_modal(g.spells.eligible_upgrades())
	check(g.choosing_upgrade and not g.board.running and g.upgrade_layer != null, "the game's upgrade choice is open")
	_tick(g, 1.0)
	check(is_equal_approx(g.board.grace, 0.5) and not g.board.over, "choice open: grace does not move")
	g.free()


func _test_run_state() -> void:
	var g = _game()
	g.relics = ["shen_ring", "shen_ring"]
	g._recompute_relic_mods()
	check(is_equal_approx(g.board.grace_time, 4.0), "two Shen Rings in the run: grace_time 4.0")
	g.board.grace = 1.3
	var d: Dictionary = RunState.serialize(g)
	var g2 = _game()
	RunState.restore(g2, d)
	check(is_equal_approx(g2.board.grace_time, 4.0), "restored run with two Shen Rings: grace_time 4.0")
	check(is_equal_approx(g2.board.grace, 1.3), "restored run keeps grace 1.3")
	g.free()
	g2.free()
