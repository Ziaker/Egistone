extends SceneTree
## Runtime tests of Sobek's four spells in the real 3D run (creator, 2026-12-26): exact points, aim by column,
## refusals, scaly pick, the crocodile stopping the clock and the waves, hungry wave by tap and by time, jaws by time,
## save and load. Run: godot --headless --path . -s res://tests/test_sobek_run.gd

const DataScript = preload("res://scripts/data.gd")
const RunStateScript = preload("res://scripts/run_state.gd")
const DT := 1.0 / 60.0

var passes := 0
var fails := 0
var game
var save
var data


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
	game = load("res://scripts/game_3d.gd").new("sobek")
	root.add_child(game)
	save = root.get_node("Save")
	data = root.get_node("Data")
	_run.call_deferred()


func _reset_board() -> void:
	game.demo_reset(11, 8)
	game.board.sobek.reset()
	game.board.rise_speed = 0.0
	game.board.rise_pause = 1e9
	game.apep_timer = 1e9
	game.score = 0
	game.shown_score = 0.0
	game.spells.next_upgrade_score = 100000000
	game.choosing_upgrade = false
	game.paused = false
	game.game_over = false
	game.intro_active = false
	game.counting = false
	game.phase = 1
	game.live_mode = true
	game.relics.clear()
	game._recompute_relic_mods()
	game.seq_level = 0
	game.seq_timer = 0.0
	game._active_power_score_mult = 1.0
	game.board.chain = 1
	game.board.running = true
	game.board.over = false


func _fill_normals() -> void:
	game.board._empty_grid()
	for r in game.board.ROWS:
		for c in game.board.COLS:
			game.board.grid[r][c] = game.board.new_block((c + r) % 6)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 1e9
	game.board.running = true
	game.board.over = false
	game.board.chain = 1


func _fill5() -> void:
	game.board._empty_grid()
	for r in game.board.ROWS:
		for c in game.board.COLS:
			game.board.grid[r][c] = game.board.new_block(1 + (r + c * 2) % 5)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 1e9
	game.board.running = true
	game.board.over = false


func _set_sp(cell: Vector2i, sp: String) -> void:
	var b = game.board.grid[cell.y][cell.x]
	b.sp = sp


func _charge(sid: String) -> void:
	game.spells.spells[sid].charge = 100.0
	game.spells.spells[sid].cooldown = 0.0


func _draw_mid() -> Vector2:
	return game.BOARD_POS + Vector2(float(game.board.COLS), float(game.board.ROWS)) * game.board.CELL * 0.5


func _aim_draw(sid: String) -> bool:
	_charge(sid)
	game._begin_spell_aim(sid)
	if game.spells.aiming_spell != sid:
		return false
	var mid: Vector2 = _draw_mid()
	game.aim_strokes = game.spells.stencil_segments(sid).map(func(s): return [mid + s[0], mid + s[1]])
	game._cast_drawing_spell(sid)
	return true


func _tick(n: int = 1, step: float = DT) -> void:
	for i in n:
		game._process(step)
		if game.board.running and not game.board.over:
			game.board.step(step)


func _mouse(pos: Vector2) -> InputEventMouseButton:
	var ev: InputEventMouseButton = InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = pos
	return ev


func _has_block(block) -> bool:
	for r in game.board.ROWS:
		for c in game.board.COLS:
			if is_same(game.board.grid[r][c], block):
				return true
	return false


func _run() -> void:
	await _wait(0.6)
	var guard: int = 0
	while game != null and not game.is_built and guard < 300:
		guard += 1
		await _wait(0.02)
	check(game.god_id == "sobek", "game_3d accepts the sobek god id")
	check(game.spells.god_id == "sobek" and game.spells.order == ["high_tide", "hungry_wave", "scaly_block", "open_jaws"], "the run builds Sobek's 4-spell controller")
	check(save != null and data != null, "autoloads are read through root.get_node")
	_high_tide()
	_hungry_wave()
	_scaly_block()
	_croc_freeze()
	_jaws()
	_run_save_load()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _high_tide() -> void:
	_reset_board()
	_fill_normals()
	_charge("high_tide")
	game._begin_spell_aim("high_tide")
	check(game.spells.aiming_spell == "" and game.spells.get_charge("high_tide") == 100.0 and float(game.spells.spells["high_tide"].cooldown) == 0.0 and game.seal_deny_t > 0.0,
		"high_tide is refused at the card with the charge kept and no cooldown")

	_reset_board()
	_fill_normals()
	_set_sp(Vector2i(0, 11), "metal")
	_charge("high_tide")
	game._begin_spell_aim("high_tide")
	var aimed: bool = game.spells.aiming_spell == "high_tide"
	game.board.grid[11][0] = null
	game._cast_drawing_spell("high_tide")
	check(aimed and game.spells.aiming_spell == "" and game.spells.get_charge("high_tide") == 100.0 and game.score == 0,
		"the high_tide drawing is dropped when the negatives left meanwhile: charge kept, no grade")

	_reset_board()
	_fill_normals()
	_set_sp(Vector2i(0, 11), "metal")
	_set_sp(Vector2i(5, 11), "metal")
	_set_sp(Vector2i(2, 10), "metal")
	check(_aim_draw("high_tide"), "high_tide opens the drawing with negatives in the bottom rows")
	var target_a = game.board.grid[11][0]
	var target_b = game.board.grid[11][5]
	var target_c = game.board.grid[10][2]
	var keep = game.board.grid[11][1]
	game.score = 0
	game.seq_level = 4
	game.seq_timer = 5.0
	_tick(40)
	check(game.score == 300, "high_tide level 1 gives 100 per negative, never multiplied by an open Sequence (%d)" % game.score)
	check(not _has_block(target_a) and not _has_block(target_b) and not _has_block(target_c) and _has_block(keep),
		"high_tide takes the negatives in the last rows and leaves the rest")

	_reset_board()
	_fill_normals()
	game.spells.spells["high_tide"].level = 3
	_set_sp(Vector2i(5, 8), "metal")
	_set_sp(Vector2i(0, 7), "metal")
	check(_aim_draw("high_tide"), "high_tide level 3 opens the drawing")
	var target_d = game.board.grid[8][5]
	var above = game.board.grid[7][0]
	game.score = 0
	game.seq_level = 4
	game.seq_timer = 5.0
	_tick(40)
	check(game.score == 300, "high_tide level 3 gives 300 per negative and no Sequence multiplier (%d)" % game.score)
	check(not _has_block(target_d) and _has_block(above), "high_tide level 3 reaches 4 rows and leaves the negative above")


func _hungry_wave() -> void:
	_reset_board()
	_fill_normals()
	for r in game.board.ROWS:
		game.board.grid[r][2] = null
	_charge("hungry_wave")
	game._begin_spell_aim("hungry_wave")
	check(game.spells.aiming_spell == "hungry_wave", "hungry_wave opens the aim")
	game._on_aim_input(_mouse(game.BOARD_POS + Vector2(2.0 * game.board.CELL + 40.0, float(game.board.ROWS) * game.board.CELL + 40.0)))
	check(game.spells.aiming_spell == "hungry_wave" and not game.board.sobek.wave_active() and game.spells.get_charge("hungry_wave") == 100.0,
		"an empty column tap does nothing and the aim goes on")
	game._on_aim_input(_mouse(game.BOARD_POS + Vector2(-10.0, 100.0)))
	check(game.spells.aiming_spell == "hungry_wave" and not game.board.sobek.wave_active(), "a tap outside the well does nothing")
	game._on_aim_input(_mouse(game.BOARD_POS + Vector2(4.0 * game.board.CELL + 40.0, float(game.board.ROWS) * game.board.CELL + 60.0)))
	check(game.spells.aiming_spell == "" and game.board.sobek.wave_active() and game.board.sobek.wave_cell().x == 4 and game.spells.get_charge("hungry_wave") == 0.0,
		"a tap below the last row picks the column and casts the wave")
	check(game.board.running, "the board runs again after the hungry_wave cast")
	var deepest: Vector2i = game.board.sobek.deepest(4)
	var deepest_block = game.board.grid[deepest.y][deepest.x]
	game.score = 0
	game.seq_level = 4
	game.seq_timer = 5.0
	game._input(_mouse(game.board.position + Vector2(3.0 * game.board.CELL + 40.0, float(game.board.ROWS) * game.board.CELL + 40.0)))
	check(game.score == 0 and _has_block(deepest_block), "a press under another column does not bite")
	game._input(_mouse(game.board.position + Vector2(4.0 * game.board.CELL + 40.0, float(game.board.ROWS) * game.board.CELL + 40.0)))
	var unit: int = int(round(10.0 * float(DataScript.UNIT_DESTROY_SCORE_MULT)))
	check(game.score == unit and not _has_block(deepest_block) and game.board.grid[deepest.y][deepest.x] == null,
		"a press under the wave's column bites through _input and scores exactly without the Sequence (%d)" % game.score)
	game.score = 0
	game._input(_mouse(game.board.position + Vector2(4.0 * game.board.CELL + 40.0, float(game.board.ROWS) * game.board.CELL + 40.0)))
	check(not game.board.sobek.wave_active(), "the wave ends by its last bite")
	game._process(DT)
	check(not game.spells.is_hungry_wave_active(), "the spell ends too when the board ends the wave by its last bite")

	_reset_board()
	_fill_normals()
	_charge("hungry_wave")
	game._begin_spell_aim("hungry_wave")
	check(game._cast_hungry_wave(4), "the wave opens for the time test")
	_tick(210, 0.05)
	check(not game.spells.is_hungry_wave_active() and not game.board.sobek.wave_active(), "the wave ends by its time on both sides")


func _scaly_block() -> void:
	_reset_board()
	_fill_normals()
	_set_sp(Vector2i(0, 11), "metal")
	check(_aim_draw("scaly_block"), "scaly_block opens the drawing with a target on the board")
	check(game.spells.ankh_phase == "scaly" and not game.board.running and game.spells.get_charge("scaly_block") == 0.0,
		"the scaly pick opens in the Ankh pause and pays the charge")
	var refused: Vector2i = Vector2i(0, 11)
	game._on_ankh_input(_mouse(game.BOARD_POS + game.board.cell_center(refused)))
	check(game.spells.ankh_phase == "scaly" and String(game.board.grid[refused.y][refused.x].get("sp", "")) == "metal",
		"a refused cell changes nothing and the pick stays open")
	var target: Vector2i = Vector2i(3, 11)
	game._on_ankh_input(_mouse(game.BOARD_POS + game.board.cell_center(target)))
	var made = game.board.grid[target.y][target.x]
	check(game.spells.ankh_phase == "" and String(made.get("sp", "")) == "wild" and int(made.get("scaly", 0)) == 1 and game.board.running,
		"a tap on a cell makes it scaly and closes the pick")

	_reset_board()
	_fill_normals()
	check(_aim_draw("scaly_block"), "scaly_block opens the drawing for the pick timeout")
	check(game.spells.ankh_phase == "scaly" and not game.board.running and game.spells.get_charge("scaly_block") == 0.0, "the pick is open with the charge already paid")
	_tick(70, 0.05)
	check(game.spells.ankh_phase == "" and game.spells.get_charge("scaly_block") == 0.0 and game.board.running,
		"the scaly pick runs out: charge lost, board running again")


func _croc_freeze() -> void:
	_reset_board()
	_fill5()
	_charge("hungry_wave")
	game._begin_spell_aim("hungry_wave")
	check(game._cast_hungry_wave(3), "the wave opens before the crocodile")
	game.score = 0
	game.seq_level = 4
	game.seq_timer = 5.0
	game.phase = 5
	game.apep_timer = 10.0
	var sb = game.board.sobek
	check(sb.make_scaly(Vector2i(1, 11), 1), "the block becomes a level 1 scaly block")
	sb.on_match([Vector2i(1, 11)])
	check(not sb.crocs.is_empty() and game.board.time_stopped(), "the crocodile is running and the board time is stopped")
	var seq0: float = game.seq_timer
	var apep0: float = game.apep_timer
	var wave0: float = game.spells.wave_left
	var frozen: bool = true
	var guard: int = 0
	while not sb.crocs.is_empty() and guard < 120:
		game._process(DT)
		if absf(game.seq_timer - seq0) > 0.0001 or absf(game.apep_timer - apep0) > 0.0001 or absf(game.spells.wave_left - wave0) > 0.0001:
			frozen = false
		if game.board.running and not game.board.over:
			game.board.step(DT)
		guard += 1
	check(sb.crocs.is_empty(), "the crocodile finishes its walk")
	check(frozen, "while a crocodile runs the sequence clock, the apep wave and the hungry wave time stand still")
	check(not game.board.time_stopped(), "the board time runs again when the crocodile is gone")
	check(game.score == 300, "the level 1 crocodile gives 100 per block, never multiplied by the open Sequence (%d)" % game.score)

	_reset_board()
	_fill5()
	_charge("hungry_wave")
	game._begin_spell_aim("hungry_wave")
	check(game._cast_hungry_wave(3), "the wave opens before the second crocodile")
	game.score = 0
	game.seq_level = 4
	game.seq_timer = 5.0
	game.phase = 5
	game.apep_timer = 10.0
	var sb2 = game.board.sobek
	check(sb2.make_scaly(Vector2i(1, 11), 1), "the block becomes a level 1 scaly block for the swap")
	sb2.on_match([Vector2i(1, 11)])
	check(not sb2.crocs.is_empty() and game.board.time_stopped(), "the second crocodile is running and the board time is stopped")
	var swapped: bool = false
	guard = 0
	while not sb2.crocs.is_empty() and guard < 120:
		if guard == 15 and not swapped:
			var left = game.board.grid[11][4]
			var right = game.board.grid[11][5]
			if game.board.try_swap(11, 4):
				swapped = is_same(game.board.grid[11][4], right) and is_same(game.board.grid[11][5], left)
		game._process(DT)
		if game.board.running and not game.board.over:
			game.board.step(DT)
		guard += 1
	check(sb2.crocs.is_empty(), "the second crocodile finishes its walk")
	check(swapped, "the player can still swap while the crocodile runs")
	check(not game.board.time_stopped(), "the board time runs again when the second crocodile is gone")


func _jaws() -> void:
	_reset_board()
	_fill_normals()
	for c in 3:
		_set_sp(Vector2i(c, 0), "metal")
	for c in range(3, game.board.COLS):
		game.board.grid[0][c] = null
	var top_blocks: Array = []
	for c in 3:
		top_blocks.append(game.board.grid[0][c])
	var below = game.board.grid[1][0]
	check(_aim_draw("open_jaws"), "open_jaws opens the drawing")
	game.score = 0
	game.seq_level = 4
	game.seq_timer = 5.0
	_tick(1)
	var unit: int = int(round(30.0 * float(DataScript.UNIT_DESTROY_SCORE_MULT)))
	check(game.score == 300 + unit, "open_jaws level 1 gives 100 per negative, exact clear score and no Sequence multiplier (%d)" % game.score)
	var all_gone: bool = true
	for b in top_blocks:
		if _has_block(b):
			all_gone = false
	check(all_gone and _has_block(below), "open_jaws takes the top row and leaves the row below")
	check(game.spells.is_open_jaws_active() and game.board.sobek._jaws_on, "the jaws are open after the cast")
	_tick(160, 0.05)
	check(not game.spells.is_open_jaws_active() and not game.board.sobek._jaws_on, "the jaws end by time")

	_reset_board()
	_fill_normals()
	for c in 3:
		_set_sp(Vector2i(c, 0), "metal")
	for c in range(3, game.board.COLS):
		game.board.grid[0][c] = null
	game.spells.spells["open_jaws"].level = 3
	check(_aim_draw("open_jaws"), "open_jaws level 3 opens the drawing")
	game.score = 0
	game.seq_level = 4
	game.seq_timer = 5.0
	_tick(1)
	check(game.score == 900 + unit, "open_jaws level 3 gives 300 per negative and no Sequence multiplier (%d)" % game.score)

	_reset_board()
	_fill_normals()
	for c in 3:
		_set_sp(Vector2i(c, 0), "metal")
	check(_aim_draw("open_jaws"), "open_jaws opens the drawing for the block report count")
	var reports := {"cleared": 0, "won": 0}
	game.board.blocks_cleared.connect(func(count: int, _lvl: int, _power: bool, _center: Vector2, _sym: int) -> void:
		reports["cleared"] = int(reports["cleared"]) + count)
	game.board.sobek.points_won.connect(func(_points: int, count: int, _cell: Vector2i) -> void:
		reports["won"] = int(reports["won"]) + count)
	_tick(1)
	check(int(reports["cleared"]) == 6 and int(reports["won"]) == 0 and int(reports["cleared"]) + int(reports["won"]) == 6,
		"open_jaws reports each block of the top row once: 3 metal and 3 ordinary sum 6 in the mission reports (%d + %d)" % [int(reports["cleared"]), int(reports["won"])])


func _run_save_load() -> void:
	_reset_board()
	_fill_normals()
	_charge("hungry_wave")
	game._begin_spell_aim("hungry_wave")
	check(game._cast_hungry_wave(1), "the wave opens for the save")
	_tick(20)
	var saved_wave: Dictionary = RunStateScript.serialize(game)
	var saved_left: float = game.spells.wave_left
	var saved_col: int = game.board.sobek.wave_cell().x
	game.demo_reset(11, 8)
	game.board.running = true
	RunStateScript.restore(game, saved_wave)
	check(game.board.sobek.wave_active() and saved_col == 1 and game.board.sobek.wave_cell().x == 1,
		"the wave column survives the save and load")
	check(game.spells.is_hungry_wave_active() and absf(game.spells.wave_left - saved_left) < 0.1,
		"the wave time survives the save and load (%f vs %f)" % [game.spells.wave_left, saved_left])
	check(game.board.running, "the board runs after the restore")
	_tick(230, 0.05)
	check(not game.spells.is_hungry_wave_active() and not game.board.sobek.wave_active(), "the restored wave ends by time")

	_reset_board()
	_fill_normals()
	check(_aim_draw("open_jaws"), "open_jaws opens the drawing for the save")
	_tick(1)
	check(game.spells.is_open_jaws_active() and game.board.sobek._jaws_on, "the jaws are open before the save")
	var saved_jaws: Dictionary = RunStateScript.serialize(game)
	var saved_jaws_left: float = game.spells.jaws_left
	game.demo_reset(11, 8)
	game.board.running = true
	RunStateScript.restore(game, saved_jaws)
	check(game.spells.is_open_jaws_active() and absf(game.spells.jaws_left - saved_jaws_left) < 0.1,
		"the jaws time survives the save and load")
	_tick(1)
	check(game.board.sobek._jaws_on, "the restored jaws are synced back to the board")
	_tick(160, 0.05)
	check(not game.spells.is_open_jaws_active() and not game.board.sobek._jaws_on, "the restored jaws end by time")
