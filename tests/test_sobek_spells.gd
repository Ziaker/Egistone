extends SceneTree
## Unit tests for Sobek's board rules (creator): high_tide, hungry_wave, scaly_block and open_jaws.
## Run through python tools/debug/dbg.py test sobek_spells.

const BoardScript = preload("res://scripts/board.gd")
const SobekRules = preload("res://scripts/spells/sobek_rules.gd")
const DT := 1.0 / 60.0

var passes := 0
var fails := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _make_board():
	var b = BoardScript.new()
	b.rng.seed = 42
	b._empty_grid()
	b.rise_speed = 0.0
	b.grace_time = 999.0
	return b


func _fill(b) -> void:
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = b.new_block((r + c * 2) % 6)


func _fill5(b) -> void:
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = b.new_block(1 + (r + c * 2) % 5)


func _cell_pos(b, cell: Vector2i) -> Vector2:
	return Vector2(cell.x * b.CELL + b.CELL * 0.5, cell.y * b.CELL - b.rise_offset + b.CELL * 0.5)


func _steps(b, n: int) -> void:
	for i in n:
		b.step(DT)


func _run() -> void:
	test_take()
	test_tide()
	test_tide_order()
	test_tide_rise()
	test_tide_targets_empty()
	test_wave()
	test_wave_fall()
	test_wave_tap()
	test_wave_tap_stone()
	test_wave_tap_below()
	test_wave_tap_falling()
	test_wave_other_column()
	test_wave_end()
	test_wave_save()
	test_scaly_make()
	test_scaly_croc()
	test_scaly_croc_stone()
	test_scaly_croc_levels()
	test_scaly_croc_drag()
	test_scaly_croc_destroyed_prey()
	test_scaly_croc_no_prey()
	test_scaly_two_crocs()
	test_scaly_time_stop()
	test_scaly_destroy_cells()
	test_jaws()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func test_take() -> void:
	var b = _make_board()
	_fill5(b)
	var sb = b.sobek
	var taken_list: Array = []
	var coins: Array = []
	var golds: Array = []
	var shops: Array = []
	var scales: Array = []
	var mummies: Array = []
	var destroyed: Array = []
	sb.taken.connect(func(cell: Vector2i, block: Dictionary, source: String): taken_list.append({"cell": cell, "block": block, "source": source}))
	b.coins_cleared.connect(func(cells: Array): coins.append(cells))
	b.gold_cleared.connect(func(count: int): golds.append(count))
	b.shop_cleared.connect(func(cell: Vector2i, sp: String, t: int, reason: String): shops.append([cell, sp, t, reason]))
	b.scales_cracked.connect(func(count: int, chain_level: int): scales.append([count, chain_level]))
	b.mummies_removed.connect(func(cells: Array, reason: String): mummies.append([cells, reason]))
	b.cells_destroyed.connect(func(count: int, symbol_counts: Dictionary, radiant_counts: Dictionary, source_spell: String, is_true_match: bool, center: Vector2): destroyed.append(source_spell))

	var coin_cell := Vector2i(0, 11)
	var coin = b.grid[11][0]
	coin.sp = "coin"
	var got: Dictionary = sb.take(coin_cell, "test", false)
	check(not got.is_empty() and is_same(got, coin), "take returns the block whole and at once")
	check(b.grid[11][0] == null, "take empties the grid cell")
	check(coins.is_empty(), "a coin does not pay without pays")
	check(taken_list.size() == 1 and is_same(taken_list[0].block, coin) and String(taken_list[0].source) == "test", "taken carries the block and the source, last")
	check(bool(b.grid[10][0].chain) and bool(b.grid[0][0].chain), "the blocks above get chain")
	check(destroyed.is_empty(), "take emits no cells_destroyed")

	b.grid[8][5] = null
	sb.take(Vector2i(5, 10), "test", false)
	check(bool(b.grid[9][5].chain) and not bool(b.grid[7][5].chain), "chain stops at the first gap")

	b.grid[11][1].sp = "coin"
	sb.take(Vector2i(1, 11), "test", true)
	check(coins.size() == 1 and (coins[0] as Array) == [Vector2i(1, 11)], "a coin pays with pays")

	b.grid[11][2].sp = "gold"
	sb.take(Vector2i(2, 11), "test", false)
	check(golds.is_empty(), "a gold block does not pay without pays")
	b.grid[11][3].sp = "gold"
	sb.take(Vector2i(3, 11), "test", true)
	check(golds == [1], "a gold block pays one with pays")

	b.grid[11][4].sp = "eclipse"
	sb.take(Vector2i(4, 11), "test", false)
	check(shops.is_empty(), "a shop block does not pay without pays")
	b.grid[11][5].sp = "vessel"
	var vessel_t: int = int(b.grid[11][5].t)
	sb.take(Vector2i(5, 11), "test", true)
	check(shops.size() == 1 and (shops[0] as Array)[0] == Vector2i(5, 11) and String((shops[0] as Array)[1]) == "vessel" and int((shops[0] as Array)[2]) == vessel_t and String((shops[0] as Array)[3]) == "power", "a shop block pays with pays")

	b.grid[10][0].sp = "scale"
	b.grid[9][0].sp = "scale"
	var stone_nb = b.grid[9][0]
	sb.take(Vector2i(0, 10), "test", false)
	check(scales.is_empty() and String(stone_nb.sp) == "scale" and is_equal_approx(float(stone_nb.crack_t), 0.0), "a stone is taken whole and its neighbours are not cracked")
	b.grid[8][0].sp = "scale"
	sb.take(Vector2i(0, 8), "test", true)
	check(scales == [[1, 1]], "a stone pays one scale with pays")
	b.grid[7][0].sp = "mummy"
	sb.take(Vector2i(0, 7), "test", true)
	check(mummies.size() == 1 and (mummies[0] as Array)[0] == [Vector2i(0, 7)] and String((mummies[0] as Array)[1]) == "power", "a mummy pays with pays")

	b.grid[6][0].sp = "light_burst"
	var lb = b.grid[6][0]
	var lb_got: Dictionary = sb.take(Vector2i(0, 6), "test", false)
	check(String(lb_got.sp) == "light_burst" and destroyed.is_empty(), "a light_burst does not burst when taken")

	b.grid[5][2] = null
	check(sb.take(Vector2i(2, 5), "test", false).is_empty(), "take ignores an empty cell")
	b.grid[6][2].s = b.S.CLEAR
	var clearing = b.grid[6][2]
	check(sb.take(Vector2i(2, 6), "test", false).is_empty() and is_same(b.grid[6][2], clearing), "take ignores a block in CLEAR")
	b.grid[7][2].sky = true
	b.grid[7][2].fy = -b.CELL * 2.0
	var arriving = b.grid[7][2]
	check(b._arriving(7, 2) and sb.take(Vector2i(2, 7), "test", false).is_empty() and is_same(b.grid[7][2], arriving), "take ignores a block arriving from the sky")
	check(sb.take(Vector2i(-1, 3), "test", false).is_empty() and sb.take(Vector2i(3, 12), "test", false).is_empty(), "take ignores cells outside the grid")

	b.drag_active = true
	b.drag_cell = Vector2i(3, 5)
	b._seal_tap_cell = Vector2i(3, 5)
	var dragged_got: Dictionary = sb.take(Vector2i(3, 5), "test", false)
	check(not dragged_got.is_empty() and not b.drag_active and b._seal_tap_cell == Vector2i(-1, -1), "take drops the drag holding that cell")
	b.drag_active = true
	b.drag_cell = Vector2i(4, 4)
	sb.take(Vector2i(2, 4), "test", false)
	check(b.drag_active and b.drag_cell == Vector2i(4, 4), "take does not drop a drag on another cell")
	b.drag_active = false
	b.free()


func test_tide() -> void:
	for cfg in [[2, 100], [3, 200], [4, 300]]:
		var rows: int = cfg[0]
		var pts: int = cfg[1]
		var b = _make_board()
		_fill(b)
		var sb = b.sobek
		var won: Array = []
		var taken_list: Array = []
		var ended: Array = []
		var started: Array = []
		var destroyed: Array = []
		var cleared: Array = []
		sb.points_won.connect(func(points: int, count: int, cell: Vector2i): won.append([points, count, cell]))
		sb.taken.connect(func(cell: Vector2i, block: Dictionary, source: String): taken_list.append([cell, block, source]))
		sb.tide_started.connect(func(r: int): started.append(r))
		sb.tide_ended.connect(func(count: int): ended.append(count))
		b.cells_destroyed.connect(func(count: int, symbol_counts: Dictionary, radiant_counts: Dictionary, source_spell: String, is_true_match: bool, center: Vector2): destroyed.append([count, source_spell, is_true_match]))
		b.blocks_cleared.connect(func(count: int, chain_level: int, from_power: bool, center: Vector2, symbol: int): cleared.append(from_power))
		var bottom: int = b.ROWS - 1
		var top_tide: int = b.ROWS - rows
		for c in b.COLS:
			b.grid[bottom][c].sp = "scale" if c == 1 else "metal"
		for r in range(top_tide, bottom):
			b.grid[r][1].sp = "metal"
		var above := Vector2i(3, top_tide - 1)
		b.grid[above.y][above.x].sp = "mummy"
		var above_blk = b.grid[above.y][above.x]
		var total: int = 6 + (rows - 1)
		var targets: Array = sb.tide_targets(rows)
		check(targets.size() == total, "rows %d: tide_targets finds the %d negatives in the bottom rows" % [rows, total])
		check(not targets.has(above) and targets.has(Vector2i(1, top_tide)), "rows %d: a negative above the rows is not a target" % rows)
		sb.start_tide(rows, pts)
		check(started == [rows], "rows %d: tide_started carries the rows" % rows)
		_steps(b, 55)
		check(ended == [total], "rows %d: tide_ended counts the %d blocks" % [rows, total])
		check(taken_list.size() == total, "rows %d: tide takes every negative block in those rows" % rows)
		var sum := 0
		var all_source := true
		var all_pts := true
		var has_stone := false
		var has_metal := false
		for rec in taken_list:
			if String(rec[2]) != "high_tide":
				all_source = false
			var blk = rec[1]
			if String(blk.sp) == "scale":
				has_stone = true
			if String(blk.sp) == "metal":
				has_metal = true
		for w in won:
			sum += int(w[0]) * int(w[1])
			if int(w[0]) != pts or int(w[1]) != 1:
				all_pts = false
		check(all_source, "rows %d: every block leaves with source high_tide" % rows)
		check(has_stone and has_metal, "rows %d: stones and metal are taken whole" % rows)
		check(all_pts and sum == pts * total and won.size() == total, "rows %d: each block gives %d points, never multiplied" % [rows, pts])
		var tide_accounts: Array = []
		for e in destroyed:
			if String(e[1]) == "high_tide":
				tide_accounts.append(e)
		check(tide_accounts.size() == 1 and int(tide_accounts[0][0]) == total and not bool(tide_accounts[0][2]), "rows %d: _account reports the tide once with scores false" % rows)
		var power_cleared := false
		for fp in cleared:
			if bool(fp):
				power_cleared = true
		check(not power_cleared, "rows %d: the tide gives no usual 25 %% score" % rows)
		var still_there := false
		for r in b.ROWS:
			for c in b.COLS:
				if is_same(b.grid[r][c], above_blk):
					still_there = true
		check(still_there and String(above_blk.sp) == "mummy", "rows %d: the negative above the rows is untouched" % rows)
		b.free()


func test_tide_order() -> void:
	var b = _make_board()
	_fill(b)
	var sb = b.sobek
	var order: Array = []
	var ended: Array = []
	sb.taken.connect(func(cell: Vector2i, block: Dictionary, source: String): order.append(cell))
	sb.tide_ended.connect(func(count: int): ended.append(count))
	b.grid[11][0].sp = "metal"
	b.grid[11][5].sp = "metal"
	sb.start_tide(2, 100)
	var wait_frames: int = int(round(SobekRules.TIDE_WAIT / DT))
	_steps(b, wait_frames - 1)
	check(order.is_empty() and b.grid[11][0] != null and b.grid[11][5] != null, "no negative leaves before TIDE_WAIT")
	_steps(b, 2)
	check(order.size() == 1 and order[0] == Vector2i(0, 11) and b.grid[11][5] != null, "the left column leaves right after TIDE_WAIT, before the right one")
	_steps(b, 30)
	check(order.size() == 2 and order[1] == Vector2i(5, 11), "the right column is taken later, left first")
	check(ended == [2], "tide_ended counts two")
	b.free()


func test_tide_rise() -> void:
	var b = _make_board()
	_fill(b)
	var sb = b.sobek
	var taken_list: Array = []
	var won: Array = []
	var ended: Array = []
	sb.taken.connect(func(cell: Vector2i, block: Dictionary, source: String): taken_list.append([cell, block, source]))
	sb.points_won.connect(func(points: int, count: int, cell: Vector2i): won.append([points, count, cell]))
	sb.tide_ended.connect(func(count: int): ended.append(count))
	b.grid[10][3].sp = "metal"
	var kept = b.grid[10][3]
	sb.start_tide(2, 100)
	_steps(b, 3)
	check(is_same(b.grid[10][3], kept) and sb.tide_targets(2).has(Vector2i(3, 10)), "the kept block waits in its cell before its column")
	b._shift_up()
	check(is_same(b.grid[9][3], kept), "the rise lifts the kept block out of the tide rows")
	check(not sb.tide_targets(2).has(Vector2i(3, 9)), "once risen the kept block is no longer in the tide rows")
	b.grid[11][5].sp = "metal"
	_steps(b, 55)
	check(ended == [2], "tide_ended counts the kept and the late negative")
	var cells: Array = []
	for rec in taken_list:
		if String(rec[2]) == "high_tide":
			cells.append(rec[0])
	check(cells.has(Vector2i(3, 9)) and cells.has(Vector2i(5, 11)), "the kept block is taken after rising and the one that entered the rows mid sweep too")
	var sum := 0
	for w in won:
		sum += int(w[0]) * int(w[1])
	check(sum == 200, "both blocks gave 100 each")
	b.free()


func test_tide_targets_empty() -> void:
	var b = _make_board()
	_fill(b)
	var sb = b.sobek
	check(sb.tide_targets(2).is_empty(), "tide_targets is empty with no negatives")
	b.grid[2][0].sp = "metal"
	check(sb.tide_targets(2).is_empty(), "a negative above the tide rows is not a target")
	b.grid[11][0].sp = "metal"
	b.grid[11][0].s = b.S.CLEAR
	check(sb.tide_targets(2).is_empty(), "a clearing negative is not a target")
	b.grid[11][1].sp = "metal"
	b.grid[11][1].sky = true
	b.grid[11][1].fy = -b.CELL * 2.0
	check(sb.tide_targets(2).is_empty(), "an arriving negative is not a target")
	b.grid[11][0].s = b.S.IDLE
	b.grid[11][1].sky = false
	b.grid[11][1].fy = 0.0
	var t: Array = sb.tide_targets(2)
	check(t.size() == 2 and t.has(Vector2i(0, 11)) and t.has(Vector2i(1, 11)), "tide_targets lists the negatives in the bottom rows")
	b.free()


func test_wave() -> void:
	for bites in [2, 3, 4]:
		var b = _make_board()
		_fill(b)
		var sb = b.sobek
		var bits: Array = []
		var ended: Array = []
		var started: Array = []
		sb.wave_started.connect(func(col: int, n: int): started.append([col, n]))
		sb.wave_bit.connect(func(cell: Vector2i, left: int): bits.append([cell, left]))
		sb.wave_ended.connect(func(col: int): ended.append(col))
		check(not sb.wave_active() and sb.wave_cell() == Vector2i(-1, -1), "bites %d: no wave at rest" % bites)
		check(sb.start_wave(4, bites), "bites %d: the wave starts in the chosen column" % bites)
		check(started == [[4, bites]] and sb.wave_active() and sb.wave_cell() == Vector2i(4, 11), "bites %d: wave_started and wave_cell" % bites)
		for i in bites:
			var cell := Vector2i(4, 11 - i)
			check(sb.bite(), "bites %d: bite %d works" % [bites, i + 1])
			check(bits.size() > i and bits[i][0] == cell and int(bits[i][1]) == bites - 1 - i, "bites %d: wave_bit tells the cell and the bites left" % bites)
		check(ended == [4] and not sb.wave_active() and sb.wave_cell() == Vector2i(-1, -1), "bites %d: the last bite ends the wave at once" % bites)
		check(not sb.bite(), "bites %d: no bite after the wave ended" % bites)
		b.free()
	var b2 = _make_board()
	_fill(b2)
	for r in b2.ROWS:
		b2.grid[r][2] = null
	check(not b2.sobek.start_wave(2, 2), "a wave is refused on an empty column")
	check(not b2.sobek.wave_active(), "the refused wave leaves no wave")
	check(not b2.sobek.start_wave(-1, 2) and not b2.sobek.start_wave(6, 2), "a wave is refused outside the board")
	b2.free()
	var b3 = _make_board()
	_fill(b3)
	var sb3 = b3.sobek
	var events: Array = []
	sb3.wave_started.connect(func(col: int, n: int): events.append([col, n]))
	sb3.wave_ended.connect(func(col: int): events.append(col))
	check(sb3.start_wave(4, 3), "a wave starts in column 4")
	check(sb3.start_wave(2, 2), "a wave started while one waits takes its place")
	check(events == [[4, 3], 4, [2, 2]], "the waiting wave ends first, then the new one starts")
	check(sb3.wave_active() and sb3.wave_cell() == Vector2i(2, 11), "the new wave waits over its own column")
	for r in b3.ROWS:
		b3.grid[r][5] = null
	var before: int = events.size()
	check(not sb3.start_wave(5, 2), "a replacing wave is refused when its column has nothing to bite")
	check(events.size() == before and sb3.wave_active() and sb3.wave_cell() == Vector2i(2, 11), "the refused wave leaves the waiting one untouched")
	b3.free()


func test_wave_fall() -> void:
	var b = _make_board()
	_fill(b)
	var sb = b.sobek
	check(sb.start_wave(1, 2), "the wave starts")
	var above = b.grid[10][1]
	check(sb.bite(), "the first bite takes the deepest block")
	check(b.grid[11][1] == null, "the bitten cell is empty")
	_steps(b, 30)
	check(is_same(b.grid[11][1], above), "the block above falls into the gap by gravity")
	check(sb.wave_active() and sb.wave_cell() == Vector2i(1, 11), "the wave waits again over the new deepest block")
	b.free()


func test_wave_tap() -> void:
	var b = _make_board()
	_fill(b)
	var sb = b.sobek
	var bits: Array = []
	sb.wave_bit.connect(func(cell: Vector2i, left: int): bits.append(left))
	check(sb.start_wave(3, 2), "the wave starts")
	b.press(_cell_pos(b, Vector2i(3, 11)))
	b.release()
	check(b.grid[11][3] == null and sb.wave_active() and not b.drag_active, "a short tap on the deepest block bites it")
	check(bits == [1] and sb.wave_cell() == Vector2i(3, 10), "one bite less and the wave waits over the next block")
	var moved = b.grid[10][3]
	b.press(_cell_pos(b, Vector2i(3, 10)))
	b.drag(_cell_pos(b, Vector2i(4, 10)))
	b.release()
	check(is_same(b.grid[10][4], moved) and not is_same(b.grid[10][3], moved), "a drag moves the deepest block instead of biting")
	check(bits.size() == 1 and sb.wave_active(), "the drag spends no bite")
	check(sb.bite() and bits == [1, 0] and not sb.wave_active(), "the wave kept its last bite after the drag")
	b.free()
	var b_sw = _make_board()
	_fill(b_sw)
	var sb_sw = b_sw.sobek
	var bits_sw: Array = []
	sb_sw.wave_bit.connect(func(cell: Vector2i, left: int): bits_sw.append(left))
	check(sb_sw.start_wave(3, 3), "the wave starts for the swap check")
	b_sw.grid[11][3].s = b_sw.S.SWAP
	check(not sb_sw.press(_cell_pos(b_sw, Vector2i(3, 11))), "press answers false on the deepest block while it settles a swap")
	check(bits_sw.is_empty() and b_sw.grid[11][3] != null and sb_sw.wave_cell() == Vector2i(3, 11), "the block settling a swap is not bitten at once")
	b_sw.press(_cell_pos(b_sw, Vector2i(3, 11)))
	b_sw.release()
	check(b_sw.grid[11][3] == null and bits_sw == [2], "a tap on the settling swap block bites on release")
	b_sw.free()
	var b_sw2 = _make_board()
	_fill(b_sw2)
	var sb_sw2 = b_sw2.sobek
	check(sb_sw2.start_wave(3, 3), "the wave starts for the swap drag check")
	b_sw2.grid[11][3].s = b_sw2.S.SWAP
	var moved_sw = b_sw2.grid[11][3]
	b_sw2.press(_cell_pos(b_sw2, Vector2i(3, 11)))
	b_sw2.drag(_cell_pos(b_sw2, Vector2i(4, 11)))
	b_sw2.release()
	check(is_same(b_sw2.grid[11][4], moved_sw) and sb_sw2.wave_active() and sb_sw2.wave_cell() == Vector2i(3, 11), "a settling swap block drags like one at rest")
	b_sw2.free()


func test_wave_tap_stone() -> void:
	var b = _make_board()
	_fill(b)
	var sb = b.sobek
	var rock_hits: Array = []
	b.rock_hit.connect(func(cell: Vector2i, hits: int, broken: bool): rock_hits.append(cell))
	var taken_src: Array = []
	sb.taken.connect(func(cell: Vector2i, block: Dictionary, source: String): taken_src.append([cell, block, source]))
	b.grid[11][2].sp = "scale"
	check(sb.start_wave(2, 3), "the wave starts")
	b.press(_cell_pos(b, Vector2i(2, 11)))
	b.release()
	check(b.grid[11][2] == null and rock_hits.is_empty(), "a tap on a stone bites it instead of chipping it")
	check(taken_src.size() == 1 and String(taken_src[0][2]) == "hungry_wave" and String(taken_src[0][1].sp) == "scale", "the stone leaves whole with the wave")
	b.grid[10][2].sp = "metal"
	b.press(_cell_pos(b, Vector2i(2, 10)))
	b.release()
	check(b.grid[10][2] == null and taken_src.size() == 2 and String(taken_src[1][2]) == "hungry_wave" and String(taken_src[1][1].sp) == "metal", "a tap on a metal block also bites it")
	b.free()


func test_wave_tap_below() -> void:
	var b = _make_board()
	_fill(b)
	var sb = b.sobek
	check(sb.start_wave(0, 2), "the wave starts")
	b.press(Vector2(b.CELL * 0.5, b.ROWS * b.CELL + 10.0))
	check(b.grid[11][0] == null and not b.drag_active, "a tap below the last row bites the wave and starts no drag")
	b.release()
	check(sb.wave_active() and sb.wave_cell() == Vector2i(0, 10), "the wave waits over the next deepest block")
	b.free()


func test_wave_tap_falling() -> void:
	var b = _make_board()
	_fill(b)
	var sb = b.sobek
	check(sb.start_wave(5, 3), "the wave starts")
	b.press(_cell_pos(b, Vector2i(5, 11)))
	b.release()
	check(b.grid[11][5] == null, "the first tap bites the bottom block")
	_steps(b, 2)
	check(int(b.grid[10][5].s) == b.S.FALL, "the block above is falling")
	b.press(_cell_pos(b, Vector2i(5, 10)))
	check(b.grid[10][5] == null and not b.drag_active, "a second tap while the column falls bites at once")
	b.release()
	check(sb.wave_cell() == Vector2i(5, 9), "the wave waits over the next block")
	b.free()


func test_wave_other_column() -> void:
	var b = _make_board()
	_fill(b)
	var sb = b.sobek
	check(sb.start_wave(1, 2), "the wave starts")
	var block = b.grid[11][2]
	b.press(_cell_pos(b, Vector2i(2, 11)))
	b.release()
	check(is_same(b.grid[11][2], block) and sb.wave_cell() == Vector2i(1, 11), "a tap in another column does nothing")
	b.press(Vector2(b.CELL * 2.5, b.ROWS * b.CELL + 10.0))
	b.release()
	check(is_same(b.grid[11][2], block), "a tap below the last row of another column does nothing")
	b.free()


func test_wave_end() -> void:
	var b = _make_board()
	_fill(b)
	var sb = b.sobek
	var events: Array = []
	sb.wave_started.connect(func(col: int, n: int): events.append("started"))
	sb.wave_ended.connect(func(col: int): events.append(col))
	check(sb.start_wave(2, 4), "the wave starts")
	sb.end_wave()
	check(events == ["started", 2] and not sb.wave_active() and sb.wave_cell() == Vector2i(-1, -1), "end_wave ends the wave and tells its column")
	sb.end_wave()
	check(events.size() == 2, "end_wave with no wave does nothing")
	check(not sb.bite(), "no bite after end_wave")
	b.free()


func test_wave_save() -> void:
	var b = _make_board()
	_fill(b)
	var sb = b.sobek
	check(sb.start_wave(3, 4), "the wave starts")
	check(sb.bite(), "one bite is spent")
	var parsed = JSON.parse_string(JSON.stringify(sb.to_dict()))
	check(parsed is Dictionary, "to_dict survives JSON")
	var b2 = _make_board()
	_fill(b2)
	var sb2 = b2.sobek
	var sigs: Array = []
	sb2.wave_started.connect(func(col: int, n: int): sigs.append("started"))
	sb2.wave_bit.connect(func(cell: Vector2i, left: int): sigs.append("bit"))
	sb2.wave_ended.connect(func(col: int): sigs.append("ended"))
	sb2.from_dict(parsed)
	check(sigs.is_empty(), "from_dict emits nothing")
	check(sb2.wave_active() and sb2.wave_cell() == Vector2i(3, 11), "the wave column survives the save")
	var bits: Array = []
	sb2.wave_bit.connect(func(cell: Vector2i, left: int): bits.append(left))
	check(sb2.bite() and bits == [2], "the bites left survive the save")
	sigs.clear()
	sb2.from_dict({})
	check(not sb2.wave_active() and sb2.wave_cell() == Vector2i(-1, -1), "from_dict({}) is at rest")
	check(sigs.is_empty(), "from_dict({}) emits nothing")
	b.free()
	b2.free()


func test_scaly_make() -> void:
	var b = _make_board()
	_fill5(b)
	var sb = b.sobek
	var made: Array = []
	sb.scaly_made.connect(func(cell: Vector2i, old: Dictionary, block: Dictionary): made.append([cell, old, block]))
	check(sb.any_scaly_target(), "a full board has a scaly target")
	check(sb.can_make_scaly(Vector2i(0, 11)), "a resting plain block can become scaly")
	b.grid[10][0] = null
	check(not sb.can_make_scaly(Vector2i(0, 10)), "an empty cell is refused")
	for sp in ["mummy", "scale", "sand", "seal", "metal"]:
		b.grid[10][0] = b.new_block(3)
		b.grid[10][0].sp = sp
		check(not sb.can_make_scaly(Vector2i(0, 10)), "a negative block (%s) is refused" % sp)
	var clear_blk = b.new_block(3)
	clear_blk.s = b.S.CLEAR
	b.grid[10][0] = clear_blk
	check(not sb.can_make_scaly(Vector2i(0, 10)), "a clearing block is refused")
	var fall_blk = b.new_block(3)
	fall_blk.s = b.S.FALL
	b.grid[10][0] = fall_blk
	check(not sb.can_make_scaly(Vector2i(0, 10)), "a falling block is refused")
	var hang_blk = b.new_block(3)
	hang_blk.fy = -5.0
	b.grid[10][0] = hang_blk
	check(not sb.can_make_scaly(Vector2i(0, 10)), "a block below its cell is refused")
	b.grid[10][0] = b.new_block(3)
	check(sb.make_scaly(Vector2i(0, 10), 2), "a resting plain block becomes a living scaly block")
	var wild = b.grid[10][0]
	check(String(wild.sp) == "wild" and int(wild.scaly) == 2 and absf(float(wild.pop) - b.POP_TIME) < 0.0001 and int(wild.t) == 3, "the new block is a fresh wild block with the cast level and pop time")
	check(not sb.can_make_scaly(Vector2i(0, 10)) and not sb.make_scaly(Vector2i(0, 10), 1), "a scaly block cannot become scaly again")
	check(made.size() == 1 and made[0][0] == Vector2i(0, 10) and is_same(made[0][2], wild), "scaly_made tells the cell and the new block")
	b.grid[11][4]["uid"] = 777
	check(sb.make_scaly(Vector2i(4, 11), 3), "a second block becomes scaly")
	check(int(b.grid[11][4].get("uid", 0)) == 777 and int(b.grid[11][4].scaly) == 3, "make_scaly keeps uid and stores the level")
	var empty = _make_board()
	check(not empty.sobek.any_scaly_target() and not empty.sobek.can_make_scaly(Vector2i(0, 0)), "an empty board has no scaly target")
	empty.free()
	b.free()


func test_scaly_croc() -> void:
	var b = _make_board()
	_fill5(b)
	var sb = b.sobek
	var started: Array = []
	var moved: Array = []
	var preys: Array = []
	var ends: Array = []
	var taken_list: Array = []
	var won: Array = []
	var cleared: Array = []
	var destroyed: Array = []
	var gone: Array = []
	sb.croc_started.connect(func(from: Vector2i, prey: Vector2i): started.append([from, prey]))
	sb.croc_moved.connect(func(from: Vector2i, to: Vector2i): moved.append([from, to]))
	sb.croc_prey.connect(func(prey: Vector2i): preys.append(prey))
	sb.croc_ended.connect(func(cell: Vector2i, caught: bool): ends.append([cell, caught]))
	sb.taken.connect(func(cell: Vector2i, block: Dictionary, source: String): taken_list.append([cell, block, source]))
	sb.points_won.connect(func(points: int, count: int, cell: Vector2i): won.append([points, count, cell]))
	b.blocks_cleared.connect(func(count: int, chain_level: int, from_power: bool, center: Vector2, symbol: int): cleared.append([count, chain_level, from_power]))
	b.cells_destroyed.connect(func(count: int, symbol_counts: Dictionary, radiant_counts: Dictionary, source_spell: String, is_true_match: bool, center: Vector2): destroyed.append([count, source_spell, is_true_match]))
	b.special_gone.connect(func(sp: String): gone.append(sp))
	b.grid[11][0].t = 0
	b.grid[11][2].t = 0
	b.grid[10][4].t = 0
	b.grid[0][5].t = 0
	check(sb.make_scaly(Vector2i(1, 11), 1), "the block becomes a level 1 scaly block")
	_steps(b, 1)
	check(gone.has("scaly"), "the wildcard reports the scaly block (special_gone scaly)")
	check(started.size() == 1 and started[0][0] == Vector2i(1, 11) and started[0][1] == Vector2i(4, 10), "the crocodile leaves towards the nearest block of the symbol")
	check(sb.crocs.size() == 1 and b.time_stopped(), "the crocodile runs and the time is stopped")
	_steps(b, 49)
	check(ends.size() == 1 and bool(ends[0][1]) and ends[0][0] == Vector2i(4, 10), "the crocodile catches the prey")
	check(sb.crocs.is_empty() and not b.time_stopped(), "the time runs again when the crocodiles are gone")
	var croc_cells: Array = []
	var croc_destroyed: Array = []
	var score_events: Array = []
	var sum := 0
	var all_100 := true
	for rec in taken_list:
		if String(rec[2]) == "scaly_block":
			croc_cells.append(rec[0])
	for w in won:
		sum += int(w[0]) * int(w[1])
		if int(w[0]) != 100 or int(w[1]) != 1:
			all_100 = false
	for e in destroyed:
		if String(e[1]) == "scaly_block":
			croc_destroyed.append(e)
	for e in cleared:
		if bool(e[2]):
			score_events.append(e)
	check(croc_cells == [Vector2i(3, 11), Vector2i(4, 11), Vector2i(4, 10)], "the crocodile empties every cell of its path, prey included")
	check(all_100 and sum == 300, "each block of the path gives 100 points")
	check(moved == [[Vector2i(1, 11), Vector2i(2, 11)], [Vector2i(2, 11), Vector2i(3, 11)], [Vector2i(3, 11), Vector2i(4, 11)], [Vector2i(4, 11), Vector2i(4, 10)]], "the crocodile walks one cell every step, longer axis first")
	check(preys.is_empty(), "the prey never changes")
	check(score_events.is_empty(), "the run pays only its own points and never a power score")
	check(croc_destroyed.size() == 1 and int(croc_destroyed[0][0]) == 3 and not bool(croc_destroyed[0][2]), "the run emits cells_destroyed with source scaly_block")
	check(int(b.grid[0][5].t) == 0 and String(b.grid[0][5].sp) == "", "a farther block of the symbol is not touched")
	b.free()


func test_scaly_croc_stone() -> void:
	var b = _make_board()
	_fill5(b)
	var sb = b.sobek
	var ends: Array = []
	var taken_list: Array = []
	var won: Array = []
	sb.croc_ended.connect(func(cell: Vector2i, caught: bool): ends.append([cell, caught]))
	sb.taken.connect(func(cell: Vector2i, block: Dictionary, source: String): taken_list.append([cell, block, source]))
	sb.points_won.connect(func(points: int, count: int, cell: Vector2i): won.append([points, count, cell]))
	b.grid[11][0].t = 0
	b.grid[11][2].t = 0
	b.grid[11][5].t = 0
	b.grid[11][4].sp = "scale"
	var stone = b.grid[11][4]
	b.grid[10][4].sp = "scale"
	var stone_nb = b.grid[10][4]
	check(sb.make_scaly(Vector2i(1, 11), 2), "the block becomes a level 2 scaly block")
	_steps(b, 1)
	check(ends.is_empty() and sb.crocs.size() == 1, "the crocodile runs towards the prey")
	_steps(b, 32)
	var stone_found := false
	var pickups: Array = []
	for rec in taken_list:
		if String(rec[2]) == "scaly_block":
			pickups.append(rec[0])
		if rec[0] == Vector2i(4, 11) and String(rec[2]) == "scaly_block":
			stone_found = is_same(rec[1], stone) and String(rec[1].sp) == "scale"
	check(stone_found, "the stone on the path is taken whole with source scaly_block")
	check(pickups == [Vector2i(3, 11), Vector2i(4, 11)], "the path is emptied cell by cell")
	check(String(stone_nb.sp) == "scale" and is_equal_approx(float(stone_nb.crack_t), 0.0), "the stone next to it is not cracked")
	_steps(b, 12)
	check(ends.size() == 1 and bool(ends[0][1]) and ends[0][0] == Vector2i(5, 11), "the crocodile catches the prey at the end of the path")
	var sum := 0
	var all_250 := true
	for w in won:
		sum += int(w[0]) * int(w[1])
		if int(w[0]) != 250 or int(w[1]) != 1:
			all_250 = false
	check(all_250 and sum == 750 and won.size() == 3, "a level 2 crocodile gives 250 per block")
	b.free()


func test_scaly_croc_levels() -> void:
	var b = _make_board()
	_fill5(b)
	var sb = b.sobek
	var won: Array = []
	var ends: Array = []
	sb.points_won.connect(func(points: int, count: int, cell: Vector2i): won.append([points, count, cell]))
	sb.croc_ended.connect(func(cell: Vector2i, caught: bool): ends.append([cell, caught]))
	b.grid[11][0].t = 0
	b.grid[11][2].t = 0
	b.grid[10][1].t = 0
	check(sb.make_scaly(Vector2i(1, 11), 3), "the block becomes a level 3 scaly block")
	_steps(b, 15)
	check(ends.size() == 1 and bool(ends[0][1]) and ends[0][0] == Vector2i(1, 10), "the crocodile catches the prey above in one step")
	check(won.size() == 1 and int(won[0][0]) == 350 and int(won[0][1]) == 1 and won[0][2] == Vector2i(1, 10), "a level 3 block gives 350 points")
	b.free()


func test_scaly_croc_drag() -> void:
	var b = _make_board()
	_fill5(b)
	var sb = b.sobek
	var ends: Array = []
	var preys: Array = []
	var taken_list: Array = []
	var won: Array = []
	sb.croc_ended.connect(func(cell: Vector2i, caught: bool): ends.append([cell, caught]))
	sb.croc_prey.connect(func(prey: Vector2i): preys.append(prey))
	sb.taken.connect(func(cell: Vector2i, block: Dictionary, source: String): taken_list.append([cell, block, source]))
	sb.points_won.connect(func(points: int, count: int, cell: Vector2i): won.append([points, count, cell]))
	b.grid[11][0].t = 0
	b.grid[11][2].t = 0
	b.grid[10][1].t = 0
	var prey = b.grid[10][1]
	check(sb.make_scaly(Vector2i(1, 11), 1), "the block becomes scaly")
	_steps(b, 1)
	check(sb.crocs.size() == 1, "the crocodile starts after the prey above")
	b.grid[10][1] = null
	b.grid[10][4] = prey
	_steps(b, 49)
	check(preys.is_empty(), "moving the prey block is not losing it")
	check(ends.size() == 1 and bool(ends[0][1]) and ends[0][0] == Vector2i(4, 10), "the crocodile follows the prey block to its new cell")
	var cells: Array = []
	var prey_taken := false
	for rec in taken_list:
		if String(rec[2]) == "scaly_block":
			cells.append(rec[0])
			if rec[0] == Vector2i(4, 10):
				prey_taken = is_same(rec[1], prey)
	check(cells == [Vector2i(3, 11), Vector2i(4, 11), Vector2i(4, 10)] and prey_taken, "it walks to the dragged prey and empties its path")
	var sum := 0
	for w in won:
		sum += int(w[0]) * int(w[1])
	check(sum == 300, "the three blocks of the path give 100 each")
	b.free()


func test_scaly_croc_destroyed_prey() -> void:
	var b = _make_board()
	_fill5(b)
	var sb = b.sobek
	var ends: Array = []
	var preys: Array = []
	var taken_list: Array = []
	var won: Array = []
	sb.croc_ended.connect(func(cell: Vector2i, caught: bool): ends.append([cell, caught]))
	sb.croc_prey.connect(func(prey: Vector2i): preys.append(prey))
	sb.taken.connect(func(cell: Vector2i, block: Dictionary, source: String): taken_list.append([cell, source]))
	sb.points_won.connect(func(points: int, count: int, cell: Vector2i): won.append([points, count, cell]))
	b.grid[11][0].t = 0
	b.grid[11][2].t = 0
	b.grid[10][1].t = 0
	b.grid[10][4].t = 0
	check(sb.make_scaly(Vector2i(1, 11), 1), "the block becomes scaly")
	_steps(b, 1)
	sb.take(Vector2i(1, 10), "test", false)
	_steps(b, 50)
	check(preys == [Vector2i(4, 10)], "when the prey is destroyed the crocodile goes after the next nearest one")
	check(ends.size() == 1 and bool(ends[0][1]) and ends[0][0] == Vector2i(4, 10), "it catches the next prey")
	var cells: Array = []
	for rec in taken_list:
		if String(rec[1]) == "scaly_block":
			cells.append(rec[0])
	check(cells == [Vector2i(3, 11), Vector2i(4, 11), Vector2i(4, 10)], "it keeps destroying its way to the next prey")
	var sum := 0
	for w in won:
		sum += int(w[0]) * int(w[1])
	check(sum == 300, "the destroyed prey is not scored, the three blocks of the path are")
	b.free()
	var b_own = _make_board()
	_fill5(b_own)
	var sb_own = b_own.sobek
	var started_own: Array = []
	var preys_own: Array = []
	var ends_own: Array = []
	var taken_own: Array = []
	var won_own: Array = []
	sb_own.croc_started.connect(func(from: Vector2i, prey: Vector2i): started_own.append([from, prey]))
	sb_own.croc_prey.connect(func(prey: Vector2i): preys_own.append(prey))
	sb_own.croc_ended.connect(func(cell: Vector2i, caught: bool): ends_own.append([cell, caught]))
	sb_own.taken.connect(func(cell: Vector2i, block: Dictionary, source: String): taken_own.append([cell, source]))
	sb_own.points_won.connect(func(points: int, count: int, cell: Vector2i): won_own.append([points, count, cell]))
	b_own.grid[11][0].t = 0
	b_own.grid[11][2].t = 0
	b_own.grid[10][4].t = 0
	check(sb_own.make_scaly(Vector2i(1, 11), 1), "the block becomes scaly for the own-cell check")
	_steps(b_own, 1)
	check(started_own.size() == 1 and started_own[0][1] == Vector2i(4, 10), "the crocodile starts towards the prey at (4, 10)")
	sb_own.crocs[0]["t"] = -10.0
	_steps(b_own, 20)
	var own: Vector2i = sb_own.crocs[0]["cell"]
	var sym_own: int = int(sb_own.crocs[0]["sym"])
	b_own.grid[10][4] = null
	b_own.grid[own.y][own.x] = b_own.new_block(sym_own)
	sb_own.crocs[0]["t"] = sb_own.CROC_STEP
	_steps(b_own, 1)
	check(preys_own == [own], "a block of the symbol in the crocodile's own cell becomes the prey at distance 0")
	check(ends_own == [[own, true]] and sb_own.crocs.is_empty(), "the crocodile eats the block of its own cell at once")
	var eaten_here := false
	for rec in taken_own:
		if String(rec[1]) == "scaly_block" and rec[0] == own:
			eaten_here = true
	check(eaten_here and won_own == [[100, 1, own]], "the block eaten in the own cell gives the level 1 points")
	b_own.free()


func test_scaly_croc_no_prey() -> void:
	var b = _make_board()
	_fill5(b)
	var sb = b.sobek
	var started: Array = []
	var ends: Array = []
	sb.croc_started.connect(func(from: Vector2i, prey: Vector2i): started.append([from, prey]))
	sb.croc_ended.connect(func(cell: Vector2i, caught: bool): ends.append([cell, caught]))
	b.grid[11][0].t = 0
	b.grid[11][2].t = 0
	check(sb.make_scaly(Vector2i(1, 11), 1), "the block becomes scaly")
	_steps(b, 2)
	check(started.is_empty(), "no crocodile starts with no other block of the symbol")
	check(ends == [[Vector2i(1, 11), false]], "it leaves at once (croc_ended caught false)")
	check(sb.crocs.is_empty() and not b.time_stopped(), "the board is not stopped without a crocodile")
	b.free()


func test_scaly_two_crocs() -> void:
	var b = _make_board()
	_fill5(b)
	var sb = b.sobek
	var started: Array = []
	var ends: Array = []
	var won: Array = []
	sb.croc_started.connect(func(from: Vector2i, prey: Vector2i): started.append([from, prey]))
	sb.croc_ended.connect(func(cell: Vector2i, caught: bool): ends.append([cell, caught]))
	sb.points_won.connect(func(points: int, count: int, cell: Vector2i): won.append([points, count, cell]))
	b.grid[11][0].t = 0
	b.grid[11][2].t = 0
	b.grid[11][3].t = 0
	b.grid[11][5].t = 0
	b.grid[9][1].t = 0
	b.grid[9][4].t = 0
	check(sb.make_scaly(Vector2i(1, 11), 1), "the first block becomes a level 1 scaly block")
	check(sb.make_scaly(Vector2i(4, 11), 2), "the second block becomes a level 2 scaly block")
	_steps(b, 1)
	check(sb.crocs.size() == 2 and started.size() == 2, "two crocodiles run together")
	check(b.time_stopped(), "the time stops while any crocodile runs")
	var prey_by_from := {}
	for rec in started:
		prey_by_from[rec[0]] = rec[1]
	check(prey_by_from.get(Vector2i(1, 11), Vector2i(-1, -1)) == Vector2i(1, 9) and prey_by_from.get(Vector2i(4, 11), Vector2i(-1, -1)) == Vector2i(4, 9), "each crocodile goes after its own nearest prey")
	_steps(b, 21)
	check(sb.crocs.is_empty(), "both crocodiles end after two steps")
	check(ends.size() == 2, "two croc_ended are emitted")
	var caught_1 := false
	var caught_4 := false
	for rec in ends:
		if bool(rec[1]) and rec[0] == Vector2i(1, 9):
			caught_1 = true
		if bool(rec[1]) and rec[0] == Vector2i(4, 9):
			caught_4 = true
	check(caught_1 and caught_4, "both crocodiles catch their prey")
	var sum := 0
	var n100 := 0
	var n250 := 0
	for w in won:
		sum += int(w[0]) * int(w[1])
		if int(w[0]) == 100:
			n100 += 1
		if int(w[0]) == 250:
			n250 += 1
	check(sum == 700 and n100 == 2 and n250 == 2, "level 1 gives 100 per block and level 2 gives 250")
	check(not b.time_stopped(), "the time runs again when both crocodiles are gone")
	b.free()


func test_scaly_time_stop() -> void:
	var b = _make_board()
	_fill5(b)
	var sb = b.sobek
	var ends: Array = []
	sb.croc_ended.connect(func(cell: Vector2i, caught: bool): ends.append([cell, caught]))
	b.grid[11][0].t = 0
	b.grid[11][2].t = 0
	b.grid[2][1].t = 0
	check(sb.make_scaly(Vector2i(1, 11), 1), "the block becomes scaly")
	b.rise_speed = 10.0
	_steps(b, 1)
	check(b.time_stopped() and not sb.crocs.is_empty(), "the time stops while the crocodile walks")
	_steps(b, 35)
	check(not sb.crocs.is_empty() and b.time_stopped(), "the crocodile still walks after the clear animations end")
	for c in b.COLS:
		b.grid[0][c] = null
	check(not b.row_occupied(0) and not b.any_clearing() and not b.over and b.running, "row 0 is empty and nothing is clearing")
	check(b.time_stopped() and not b.raise_now(), "raise_now is refused while a crocodile runs")
	check(is_equal_approx(b.rise_offset, 0.0), "rise_offset does not move while the crocodile runs")
	var sw_a = b.grid[11][4]
	var sw_b = b.grid[11][5]
	check(b.try_swap(11, 4) and is_same(b.grid[11][4], sw_b) and is_same(b.grid[11][5], sw_a), "the player can still swap while the time is stopped")
	var guard := 0
	while not sb.crocs.is_empty() and guard < 600:
		b.step(DT)
		guard += 1
	check(sb.crocs.is_empty() and not b.time_stopped() and ends.size() == 1 and bool(ends[0][1]), "the crocodile catches the prey and the time runs again")
	var rose := false
	for i in 120:
		b.step(DT)
		if b.rise_offset > 0.0:
			rose = true
			break
	check(rose and not b.time_stopped(), "the rise runs again once the crocodile is gone")
	b.free()


func test_scaly_destroy_cells() -> void:
	var b = _make_board()
	_fill5(b)
	var sb = b.sobek
	var started: Array = []
	sb.croc_started.connect(func(from: Vector2i, prey: Vector2i): started.append([from, prey]))
	check(sb.make_scaly(Vector2i(2, 5), 1), "a block becomes scaly")
	b.destroy_cells([Vector2i(2, 5)], "power")
	_steps(b, 40)
	check(started.is_empty() and sb.crocs.is_empty(), "a scaly block destroyed by destroy_cells sends no crocodile")
	b.free()


func test_jaws() -> void:
	var b = _make_board()
	_fill(b)
	var sb = b.sobek
	var taken_list: Array = []
	var won: Array = []
	var changed: Array = []
	var cleared: Array = []
	var destroyed: Array = []
	sb.taken.connect(func(cell: Vector2i, block: Dictionary, source: String): taken_list.append([cell, source]))
	sb.points_won.connect(func(points: int, count: int, cell: Vector2i): won.append([points, count, cell]))
	sb.jaws_changed.connect(func(on: bool): changed.append(on))
	b.blocks_cleared.connect(func(count: int, chain_level: int, from_power: bool, center: Vector2, symbol: int): cleared.append([count, from_power]))
	b.cells_destroyed.connect(func(count: int, symbol_counts: Dictionary, radiant_counts: Dictionary, source_spell: String, is_true_match: bool, center: Vector2): destroyed.append([count, source_spell, is_true_match]))
	b.grid[0][2].sp = "metal"
	sb.set_jaws(true, 200)
	check(changed == [true], "jaws_changed fires when the jaws turn on")
	sb.set_jaws(true, 200)
	check(changed.size() == 1, "jaws_changed does not fire again while they stay on")
	_steps(b, 1)
	var row0_empty := true
	for c in b.COLS:
		if b.grid[0][c] != null:
			row0_empty = false
	check(row0_empty, "every block resting in row 0 is devoured at once")
	check(taken_list.size() == 6 and String(taken_list[0][1]) == "open_jaws", "the blocks leave with source open_jaws")
	check(won == [[200, 0, Vector2i(2, 0)]], "a negative block devoured in row 0 gives the extra points")
	check(destroyed.size() == 1 and int(destroyed[0][0]) == 6 and String(destroyed[0][1]) == "open_jaws" and not bool(destroyed[0][2]), "one account per step, scores true, never a true match")
	check(cleared.size() == 1 and int(cleared[0][0]) == 6 and bool(cleared[0][1]), "the devoured blocks score the usual 25 % points")
	b.free()

	var b2 = _make_board()
	_fill(b2)
	b2.rise_speed = 800.0
	b2.grace_time = 0.6
	b2.sobek.set_jaws(true, 100)
	var out: Array = []
	b2.topped_out.connect(func(): out.append(true))
	for i in 240:
		b2.step(DT)
		if b2.over:
			break
	check(not b2.over and out.is_empty(), "the board never tops out while the jaws devour row 0 with the rise on")
	check(b2.rows_in >= 5, "the rise kept going while the jaws were on")
	b2.free()

	var b3 = _make_board()
	_fill(b3)
	b3.rise_speed = 0.0
	b3.grace_time = 0.2
	b3.sobek.set_jaws(true, 100)
	b3.sobek.set_jaws(false, 100)
	_steps(b3, 20)
	check(b3.over, "the board tops out when the jaws are off")
	b3.free()
