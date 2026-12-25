extends SceneTree
## Curses of Set (GDD §8.4, creator 2026-12-24): weakened blocks, drumbeat, signal, mallet, order, the curse draw and
## Endless rival, save/restore with old saves, and the fight without Set's art or sound.
## Run: godot --headless --path . -s res://tests/test_set_curses.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const RunState = preload("res://scripts/run_state.gd")
const DT := 1.0 / 60.0

var fails := 0
var passes := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_weakened()
	_test_drumbeat()
	_test_signal()
	_test_mallet()
	_test_order()
	_test_castable()
	await _test_set_save_after_rise()
	await _test_fight_save()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func make():
	var b = BoardScript.new()
	b.rng.seed = 77
	b._empty_grid()
	b.rise_speed = 0.0
	b.rise_held = true
	return b


## Fills the board from the bottom with rows of symbols ("." = empty).
func fill(b, rows: Array) -> void:
	for i in rows.size():
		var r: int = BoardScript.ROWS - rows.size() + i
		for c in 6:
			var ch: String = rows[i][c]
			b.grid[r][c] = null if ch == "." else b.new_block(int(ch))


func _heights(b, hs: Array) -> void:
	for r in BoardScript.ROWS:
		for c in 6:
			b.grid[r][c] = null
	for c in 6:
		for i in int(hs[c]):
			var r: int = BoardScript.ROWS - 1 - i
			b.grid[r][c] = b.new_block((i * 2 + c) % 5)


func run_for(b, secs: float) -> void:
	var t := 0.0
	while t < secs - 0.0001:
		b.step(DT)
		t += DT


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _weak_sum(b) -> int:
	var n := 0
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			var blk = b.grid[r][c]
			if blk != null:
				n += int(blk.get("weak", 0))
	return n


func _first_positive(b, key: String) -> Vector2i:
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			var blk = b.grid[r][c]
			if blk != null and int(blk.get(key, 0)) > 0:
				return Vector2i(c, r)
	return Vector2i(-1, -1)


func _tap(b, cell: Vector2i) -> void:
	var p: Vector2 = b.cell_center(cell)
	b.press(p)
	b.release()


func _tap_drag(b, cell: Vector2i) -> void:
	var p: Vector2 = b.cell_center(cell)
	b.press(p)
	b.drag(p + Vector2(20, 0))
	b.release()


## JSON gives numbers back as floats; [3.0, 4.0] == [3, 4] is false for arrays, so pairs are read as integers.
func _int_pairs(v) -> Array:
	var out := []
	if v is Array:
		for a in v:
			if a is Array and a.size() >= 2:
				out.append([int(a[0]), int(a[1])])
	return out


func _test_weakened() -> void:
	# a match of 3 cells: one weak block takes its units' 15 % of that cell's share (1/3) of the points
	for w in [1, 2, 3, 7]:
		var b = make()
		fill(b, ["000123"])
		b.grid[11][0].weak = w
		b._start_matches()
		var share: float = minf(1.0, 0.15 * float(w)) / 3.0
		check(is_equal_approx(b.last_match_weak_share, share) and is_equal_approx(b.apply_match_bonuses(30.0), 30.0 * (1.0 - share)),
			"weak: %d unit(s) take %.0f%% of the block's share of the match, never below 0" % [w, minf(100.0, 15.0 * w)])
		b.free()
	# 2 units on two cells of the match add their shares
	var wb = make()
	fill(wb, ["000123"])
	wb.grid[11][0].weak = 2
	wb.grid[11][1].weak = 2
	wb._start_matches()
	var share2: float = (minf(1.0, 0.15 * 2.0) + minf(1.0, 0.15 * 2.0)) / 3.0
	check(is_equal_approx(wb.last_match_weak_share, share2) and is_equal_approx(wb.apply_match_bonuses(30.0), 30.0 * (1.0 - share2)),
		"weak: two blocks of 2 units add their shares in a match of 3")
	wb.free()
	var b2 = make()
	fill(b2, ["000123"])
	b2.grid[11][1].order_bonus = 1
	b2._start_matches()
	check(b2.last_match_order_points == 200 and is_equal_approx(b2.apply_match_bonuses(30.0), 230.0),
		"order: order_bonus adds 200 points in a match")
	b2.free()
	# saved with the block
	var b3 = make()
	var blk = b3.new_block(2)
	blk.weak = 3
	blk.war_drum = 2
	blk.war_drum_t = 1.25
	blk.order_bonus = 1
	blk.order_lit = 2
	blk.signal_t = 0.75
	var back = RunState._block_from_dict(b3, JSON.parse_string(JSON.stringify(RunState._block_to_dict(blk))))
	check(int(back.weak) == 3 and int(back.war_drum) == 2 and is_equal_approx(float(back.war_drum_t), 1.25)
		and int(back.order_bonus) == 1 and int(back.order_lit) == 2 and is_equal_approx(float(back.signal_t), 0.75),
		"blocks: weak, war_drum and order fields are saved with the block")
	b3.free()


func _test_drumbeat() -> void:
	var b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	check(b.can_cast_set("drumbeat") and b.cast_drumbeat(), "drumbeat: castable on plain resting blocks")
	var cell := _first_positive(b, "war_drum")
	var drum = b.grid[cell.y][cell.x]
	var t0 := int(drum.t)
	check(int(drum.war_drum) == 3 and is_equal_approx(float(drum.war_drum_t), 4.0) and int(drum.drum) == 0,
		"drumbeat: war_drum 3 beats, first after 4 s, not the player's drum")
	var before := {}
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			if b.grid[r][c] != null:
				before[Vector2i(c, r)] = int(b.grid[r][c].weak)
	var w0 := _weak_sum(b)
	run_for(b, 3.9)
	check(int(drum.war_drum) == 3 and _weak_sum(b) == w0, "drumbeat: no beat before 4 s")
	run_for(b, 0.2)
	var ok_n := true
	var counted := 0
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var q := cell + Vector2i(dx, dy)
			if q.x < 0 or q.x >= 6 or q.y < 0 or q.y >= 12:
				continue
			if before.has(q):
				ok_n = ok_n and int(b.grid[q.y][q.x].weak) == int(before[q]) + 1
				counted += 1
	check(ok_n and counted > 0 and int(drum.war_drum) == 2, "drumbeat: each beat adds 1 weak to the existing 8 neighbours")
	run_for(b, 8.1)
	check(int(drum.war_drum) == 0 and int(drum.t) == t0, "drumbeat: 3 beats, then plain again with the same symbol")
	b.free()
	# tap tears it
	b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	b.cast_drumbeat()
	cell = _first_positive(b, "war_drum")
	drum = b.grid[cell.y][cell.x]
	_tap(b, cell)
	check(int(drum.war_drum) == 0, "drumbeat: a tap tears it and stops the beats left")
	run_for(b, 8.0)
	check(_weak_sum(b) == 0, "drumbeat: torn drum never beats")
	b.free()
	# drag is not a tap
	b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	b.cast_drumbeat()
	cell = _first_positive(b, "war_drum")
	drum = b.grid[cell.y][cell.x]
	_tap_drag(b, cell)
	check(int(drum.war_drum) == 3, "drumbeat: a swap drag is not a tap (14 px)")
	b.free()
	# match clears it stops
	b = make()
	fill(b, ["000123"])
	b.grid[11][0].war_drum = 3
	b.grid[11][0].war_drum_t = 4.0
	b._start_matches()
	check(int(b.grid[11][0].war_drum) == 0, "drumbeat: a match that clears it stops it")
	run_for(b, 4.2)
	check(_weak_sum(b) == 0, "drumbeat: no beat after it was matched")
	b.free()


func _test_signal() -> void:
	var b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	check(b.cast_signal(), "signal: cast on plain resting blocks")
	check(b.signal_block != null and b.signal_queue.size() == 2 and is_equal_approx(b.signal_t, 3.0) and b.signal_count() == 1,
		"signal: 3 blocks, one at a time, 3 s each")
	var first = b.signal_block
	var sym := int(first.t)
	run_for(b, 3.1)
	check(first.sp == "scale" and int(first.t) == sym and b.signal_block != null and not is_same(b.signal_block, first),
		"signal: untapped block becomes a stone hiding its symbol; next begins")
	var second = b.signal_block
	_tap(b, b.signal_cur)
	check(second.sp == "" and b.signal_block != null and not is_same(b.signal_block, second),
		"signal: a tap during its 3 s saves it")
	var third = b.signal_block
	run_for(b, 3.1)
	check(third.sp == "scale" and b.signal_block == null and b.signal_t <= 0.0,
		"signal: the third follows the same rule")
	b.free()
	# drag is not a tap
	b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	b.cast_signal()
	var cur = b.signal_block
	var cur_cell: Vector2i = b.signal_cur
	_tap_drag(b, cur_cell)
	check(cur.sp == "" and is_same(b.signal_block, cur), "signal: a swap drag is not a tap (14 px)")
	run_for(b, 3.1)
	check(cur.sp == "scale", "signal: a dragged signal still becomes a stone")
	b.free()
	# leaving the board skips
	b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	b.cast_signal()
	cur = b.signal_block
	cur_cell = b.signal_cur
	var queued = b.signal_queue.duplicate()
	b.grid[cur_cell.y][cur_cell.x] = null
	# the blocks above the hole hang 0.25 s and then fall one cell per 0.05 s, so the next of the queue waits until then
	run_for(b, 0.6)
	check(cur.sp == "" and b.signal_block != null and is_same(b.signal_block, queued[0])
		and b.signal_queue.size() == 1 and is_same(b.signal_queue[0], queued[1]) and b.signal_t > 2.0,
		"signal: a block that leaves the board is skipped and the next of the queue begins once it rests")
	b.free()
	# matching during its turn skips
	b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	b.cast_signal()
	cur = b.signal_block
	cur_cell = b.signal_cur
	var sym2 := int(b.grid[cur_cell.y][(cur_cell.x + 1) % 6].t)
	for cc in 6:
		if cc != cur_cell.x:
			b.grid[cur_cell.y][cc].t = sym2
	b.grid[cur_cell.y][cur_cell.x].t = sym2
	b._start_matches()
	run_for(b, 0.05)
	check(cur.s == BoardScript.S.CLEAR and b.signal_block != null and not is_same(b.signal_block, cur),
		"signal: a block that matches during its turn is skipped and the next begins")
	b.free()
	# bandaged or walking during its turn skips instead of becoming a stone that walks
	for kind in ["walk", "wrap_to"]:
		b = make()
		fill(b, ["012345", "123450", "234501", "345012"])
		b.cast_signal()
		cur = b.signal_block
		cur_cell = b.signal_cur
		if kind == "walk":
			cur.walk = 1
		else:
			cur.wrap_to = 1
			cur.wrap_t = 1.5
		run_for(b, 0.05)
		check(cur.sp == "" and int(cur.get(kind, 0)) != 0 and b.signal_block != null and not is_same(b.signal_block, cur),
			"signal: a block with %s during its turn is skipped and does not turn into a stone" % kind)
		b.free()
	# a rise: the signal follows its block
	b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	b.cast_signal()
	cur = b.signal_block
	cur_cell = b.signal_cur
	var next_block = b.signal_queue[0]
	var next_cell: Vector2i = b.set_block_cell(next_block)
	b._shift_up()
	run_for(b, 0.05)
	check(b.signal_cur == cur_cell + Vector2i(0, -1) and is_same(b.signal_block, cur),
		"signal: after a rise the signal follows its block")
	run_for(b, 3.1)
	check(cur.sp == "scale" and is_same(b.signal_block, next_block) and b.signal_cur == next_cell + Vector2i(0, -1),
		"signal: the next in the queue follows its block too")
	b.free()


func _test_mallet() -> void:
	var b = make()
	_heights(b, [3, 5, 2, 4, 2, 1])
	check(b.cast_mallet() and b.mallet_col == 5, "mallet: picks the lowest column")
	var before := []
	for c in 6:
		before.append(b.column_height(c))
	run_for(b, 0.05)
	check(b.column_height(5) == 2 and b.column_height(0) == before[0] and b.column_height(1) == before[1] and b.mallet_col == 5 and b.mallet_rises == 1,
		"mallet: that column alone rises one cell")
	run_for(b, 0.6)
	check(b.column_height(5) == 3 and b.column_height(1) == before[1] and b.mallet_col == -1 and b.mallet_rises == 2,
		"mallet: rises twice, one cell at a time")
	var nb = b.grid[11][5]
	check(nb != null and int(nb.t) >= 0 and int(nb.t) < b.types and String(nb.sp) == "",
		"mallet: a new random active-symbol block enters below each time")
	b.free()
	# ties
	var ok_tie := true
	for seed_v in [3, 9, 21]:
		b = make()
		b.rng.seed = seed_v
		_heights(b, [4, 2, 4, 2, 4, 2])
		b.cast_mallet()
		ok_tie = ok_tie and (b.mallet_col == 1 or b.mallet_col == 3 or b.mallet_col == 5)
		b.free()
	check(ok_tie, "mallet: at random among equally low columns")
	# a column of height 10 rises once and row 0 stays empty
	b = make()
	for c in 5:
		for r in 12:
			b.grid[r][c] = b.new_block((r + c) % 5)
	for r in range(2, 12):
		b.grid[r][5] = b.new_block((r * 2) % 5)
	check(b.can_cast_set("mallet") and b.cast_mallet() and b.mallet_col == 5, "mallet: picks the only column with room")
	run_for(b, 0.6)
	check(b.mallet_rises == 1 and b.mallet_col == -1 and not b.over and b.grid[0][5] == null and b.grid[1][5] != null,
		"mallet: a column of height 10 rises once and row 0 stays empty")
	b.free()
	# height 10 has room once; height 11 is full for the mallet
	for h in [10, 11]:
		b = make()
		for c in 6:
			if c == 2:
				continue
			for r in 12:
				b.grid[r][c] = b.new_block((r + c) % 5)
		for r in range(12 - h, 12):
			b.grid[r][2] = b.new_block((r * 2) % 5)
		var room: bool = h < 11
		check(b.can_cast_set("mallet") == room and b.cast_mallet() == room and b._mallet_step(2) == room and b.grid[0][2] == null,
			"mallet: a column of height %d %s" % [h, "rises and leaves row 0 empty" if room else "is full and row 0 stays empty"])
		b.free()
	# never born with a ready match when avoidable
	b = make()
	b.grid[10][5] = b.new_block(0)
	b.grid[11][5] = b.new_block(0)
	b.grid[11][3] = b.new_block(0)
	b.grid[11][4] = b.new_block(0)
	check(b._mallet_step(5), "mallet: the column step fills the bottom")
	check(int(b.grid[11][5].t) != 0 and not b.find_matches().has(Vector2i(5, 11)),
		"mallet: the new block is never born with a ready match when it can be avoided")
	b.free()
	# nothing to act on
	b = make()
	for c in 6:
		for r in 12:
			b.grid[r][c] = b.new_block((r + c) % 5)
	check(not b.can_cast_set("mallet") and not b.cast_mallet(), "mallet: a full board has nothing to act on")
	b.free()


func _test_order() -> void:
	var b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	check(b.can_cast_set("order") and b.cast_order(), "order: cast lights 3 blocks in an order")
	check(b.order_cells.size() == 3 and b.order_lit_n == 1, "order: first block lights at once")
	var c0: Vector2i = b.order_cells[0]
	check(int(b.grid[c0.y][c0.x].order_lit) == 1 and int(b.grid[b.order_cells[1].y][b.order_cells[1].x].order_lit) == 0,
		"order: only the first is lit")
	run_for(b, 0.3)
	check(b.order_lit_n == 1, "order: the second waits its 0.6 s")
	run_for(b, 0.31)
	check(b.order_lit_n == 2 and int(b.grid[b.order_cells[1].y][b.order_cells[1].x].order_lit) == 2,
		"order: the second lights 0.6 s later")
	run_for(b, 0.61)
	check(b.order_lit_n == 3 and b.order_stage == 2 and absf(b.order_t - 6.0) < 0.05,
		"order: then the player has 6 s")
	check(int(b.grid[b.order_cells[2].y][b.order_cells[2].x].order_lit) == 3, "order: the third lights third")
	var cells: Array = b.order_cells.duplicate()
	var other := Vector2i(-1, -1)
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			var p := Vector2i(c, r)
			if b.grid[r][c] != null and not cells.has(p):
				other = p
	_tap(b, other)
	check(b.order_stage == 2 and b.order_taps == 0, "order: taps on other blocks do not count")
	_tap(b, cells[1])
	check(b.order_stage == 0 and int(b.grid[cells[0].y][cells[0].x].weak) == 1
		and int(b.grid[cells[1].y][cells[1].x].weak) == 1 and int(b.grid[cells[2].y][cells[2].x].weak) == 1
		and int(b.grid[cells[0].y][cells[0].x].order_bonus) == 0,
		"order: a wrong tap on one of the 3 ends it and gives weak +1 to each")
	b.free()
	# all right
	b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	b.cast_order()
	run_for(b, 1.3)
	cells = b.order_cells.duplicate()
	for p in cells:
		_tap(b, p)
	check(b.order_stage == 0 and int(b.grid[cells[0].y][cells[0].x].order_bonus) == 1
		and int(b.grid[cells[1].y][cells[1].x].order_bonus) == 1 and int(b.grid[cells[2].y][cells[2].x].order_bonus) == 1,
		"order: all right gives order_bonus to each of the 3")
	check(_weak_sum(b) == 0 and int(b.grid[cells[0].y][cells[0].x].order_lit) == 0,
		"order: all right gives no weak and clears the lights")
	b.free()
	# timeout
	b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	b.cast_order()
	run_for(b, 1.3)
	cells = b.order_cells.duplicate()
	run_for(b, 6.1)
	check(b.order_stage == 0 and int(b.grid[cells[0].y][cells[0].x].order_bonus) == 0
		and int(b.grid[cells[0].y][cells[0].x].weak) == 0 and int(b.grid[cells[0].y][cells[0].x].order_lit) == 0,
		"order: 6 s with no wrong tap go back to normal, no bonus and no penalty")
	b.free()
	# leaves first
	b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	b.cast_order()
	cells = b.order_cells.duplicate()
	run_for(b, 0.1)
	b.grid[cells[0].y][cells[0].x] = null
	run_for(b, 0.05)
	check(b.order_stage == 0 and int(b.grid[cells[1].y][cells[1].x].order_bonus) == 0
		and int(b.grid[cells[1].y][cells[1].x].weak) == 0 and int(b.grid[cells[1].y][cells[1].x].order_lit) == 0,
		"order: a block that leaves the board first ends it as if the time had run out")
	b.free()
	# drag is not a tap
	b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	b.cast_order()
	run_for(b, 1.3)
	cells = b.order_cells.duplicate()
	_tap_drag(b, cells[0])
	check(b.order_stage == 2 and b.order_taps == 0, "order: a swap drag is not a tap (14 px)")
	b.free()


func _test_castable() -> void:
	var BossFight = load("res://scripts/boss_fight.gd")
	var b = make()
	check(not b.can_cast_set("drumbeat") and not b.can_cast_set("signal") and not b.can_cast_set("order"),
		"nothing: on an empty board his curses have nothing to act on")
	check(not b.cast_drumbeat() and not b.cast_signal() and not b.cast_order(), "nothing: casting refuses without targets")
	b.free()
	b = make()
	b.grid[11][0] = b.new_block(0)
	b.grid[11][1] = b.new_block(1)
	check(b.can_cast_set("drumbeat") and not b.can_cast_set("signal") and not b.can_cast_set("order"),
		"nothing: signal and order need 3 plain resting blocks")
	b.free()
	var J = load("res://scripts/journey.gd")
	check(J.CURSES.get("set", []) == ["drumbeat", "signal", "mallet", "order"], "set: Journey.CURSES holds his four curses")
	check(BossFight.can_fight("set") and not J.BOSSES.has("set"), "set: can fight; the Journey rivals are unchanged")
	var ra_rivals: Array = BossFight.rivals("ra")
	var an_rivals: Array = BossFight.rivals("anubis")
	var set_rivals: Array = BossFight.rivals("set")
	check("set" in ra_rivals and "set" in an_rivals and not ("set" in set_rivals) and "ra" in set_rivals and "anubis" in set_rivals,
		"set: enters the random draw of Endless for every other god")
	var dice := RandomNumberGenerator.new()
	dice.seed = 42
	var got := {}
	for i in 40:
		got[BossFight.draw_rival("ra", dice)] = true
	check(got.has("set") and got.has("anubis"), "set: the Endless draw can pick Set")


func _game():
	var g = load("res://scripts/game_3d.gd").new("set", false, {}, "")
	g.probe_lock = true
	root.add_child(g)
	await _frames(3)
	g.skip_intro()
	await _frames(3)
	return g


func _test_set_save_after_rise() -> void:
	var g = await _game()
	g.board.rise_speed = 0.0
	g.board.rise_held = true
	var b = g.board
	b.clear_set_state()
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			b.grid[r][c] = null
	fill(b, ["012345", "123450", "234501", "345012"])
	check(b.cast_signal() and b.cast_order(), "save: signal and order are running")
	b._shift_up()
	run_for(b, 0.05)
	var cur_cell: Vector2i = b.signal_cur
	var queue_cells := []
	for qb in b.signal_queue:
		queue_cells.append(b.set_block_cell(qb))
	var order_cells: Array = b.order_cells.duplicate()
	var d: Dictionary = JSON.parse_string(JSON.stringify(RunState.serialize(g)))
	var queue_saved: Array = queue_cells.map(func(p: Vector2i) -> Array: return [p.x, p.y])
	var order_saved: Array = order_cells.map(func(p: Vector2i) -> Array: return [p.x, p.y])
	var cur_saved: Array = _int_pairs([d.get("set_signal_cur", [])])
	check(cur_cell == b.set_block_cell(b.signal_block) and queue_cells.size() == 2 \
			and queue_cells.all(func(p: Vector2i) -> bool: return p.x >= 0) \
			and b.signal_block != null and String(b.signal_block.sp) == "" and b.signal_t > 2.0 and b.order_stage == 1 \
		and cur_saved == [[cur_cell.x, cur_cell.y]] and _int_pairs(d.get("set_signal_queue", [])) == queue_saved
		and _int_pairs(d.get("set_order_cells", [])) == order_saved,
		"save: signal and order are saved as the present cells of their blocks after a rise")
	b.clear_set_state()
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			b.grid[r][c] = null
	RunState.restore(g, d)
	var queue_ok: bool = b.signal_queue.size() == queue_cells.size()
	for i in queue_cells.size():
		queue_ok = queue_ok and i < b.signal_queue.size() and is_same(b.signal_queue[i], b.grid[queue_cells[i].y][queue_cells[i].x])
	check(b.signal_cur == cur_cell and b.signal_block != null and is_same(b.signal_block, b.grid[cur_cell.y][cur_cell.x]) and queue_ok,
		"save: signal comes back on its block after a rise")
	check(b.order_cells == order_cells and b.order_blocks.size() == 3
		and b.set_block_cell(b.order_blocks[0]) == order_cells[0]
		and b.set_block_cell(b.order_blocks[1]) == order_cells[1]
		and b.set_block_cell(b.order_blocks[2]) == order_cells[2],
		"save: order comes back on its blocks after a rise")
	g.queue_free()
	await _frames(3)


func _test_fight_save() -> void:
	var g = await _game()
	g.board.rise_speed = 0.0
	g.board.rise_held = true
	var b = g.board
	var cell := Vector2i(-1, -1)
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			if b.grid[r][c] != null:
				cell = Vector2i(c, r)
	var blk = b.grid[cell.y][cell.x]
	blk.weak = 2
	blk.war_drum = 3
	blk.war_drum_t = 2.5
	blk.order_bonus = 1
	blk.order_lit = 2
	blk.signal_t = 1.5
	b.mallet_col = 3
	b.mallet_left = 1
	b.mallet_t = 0.4
	b.order_stage = 2
	b.order_t = 4.5
	b.order_lit_n = 3
	b.order_taps = 1
	b.order_cells = [Vector2i(0, 11), Vector2i(1, 11), Vector2i(2, 11)]
	b.order_blocks = [b.grid[11][0], b.grid[11][1], b.grid[11][2]]
	b.signal_cur = cell
	b.signal_t = 1.5
	b.signal_queue = [b.grid[11][1]]
	var d: Dictionary = JSON.parse_string(JSON.stringify(RunState.serialize(g)))
	blk.weak = 0
	blk.war_drum = 0
	blk.war_drum_t = 0.0
	blk.order_bonus = 0
	blk.order_lit = 0
	blk.signal_t = 0.0
	b.mallet_col = -1
	b.mallet_left = 0
	b.mallet_t = 0.0
	b.order_stage = 0
	b.order_t = 0.0
	b.order_lit_n = 0
	b.order_taps = 0
	b.order_cells = []
	b.signal_cur = Vector2i(-1, -1)
	b.signal_t = 0.0
	b.signal_queue = []
	RunState.restore(g, d)
	var rb = b.grid[cell.y][cell.x]
	check(int(rb.weak) == 2 and int(rb.war_drum) == 3 and is_equal_approx(float(rb.war_drum_t), 2.5)
		and int(rb.order_bonus) == 1 and int(rb.order_lit) == 2 and is_equal_approx(float(rb.signal_t), 1.5),
		"save: block fields weak, war_drum and order come back")
	check(b.mallet_col == 3 and b.mallet_left == 1 and is_equal_approx(b.mallet_t, 0.4)
		and b.order_stage == 2 and is_equal_approx(b.order_t, 4.5) and b.order_lit_n == 3 and b.order_taps == 1
		and b.order_cells == [Vector2i(0, 11), Vector2i(1, 11), Vector2i(2, 11)]
		and b.signal_cur == cell and is_equal_approx(b.signal_t, 1.5)
		and b.signal_queue.size() == 1 and is_same(b.signal_queue[0], b.grid[11][1]) and b.signal_block != null and b.order_blocks.size() == 3,
		"save: mallet, signal queue and order come back")
	# old save without the new fields loads
	var old: Dictionary = d.duplicate(true)
	for row in old["grid"]:
		for bd in row:
			if bd is Dictionary:
				for k in ["weak", "war_drum", "war_drum_t", "order_bonus", "order_lit", "signal_t"]:
					bd.erase(k)
	for k in ["mallet_col", "mallet_left", "mallet_t", "order_stage", "order_t", "order_lit_n", "order_taps", "signal_t"]:
		old["counters"].erase(k)
	for k in ["set_signal_cur", "set_signal_queue", "set_order_cells"]:
		old.erase(k)
	RunState.restore(g, old)
	var ob = b.grid[cell.y][cell.x]
	check(int(ob.weak) == 0 and int(ob.war_drum) == 0 and int(ob.order_bonus) == 0 and int(ob.order_lit) == 0
		and b.mallet_col == -1 and b.order_stage == 0 and b.order_cells.is_empty() and b.signal_queue.is_empty() and b.signal_t == 0.0,
		"save: an old save loads with the Set curses at rest")
	# the boss: draw never twice in a row, all four; each lands without art or sound
	g._start_boss("set", g.score, 5000)
	var f = g.boss
	check(f != null and f.id == "set" and f.ra == null, "fight: Set is the boss without Ra's curses")
	f.enter_t = f.ENTER
	var seen := {}
	var ok := true
	for i in 120:
		var c: String = f.next_curse()
		if c == "":
			ok = false
			break
		ok = ok and c != g.boss_last_curse
		g.boss_last_curse = c
		seen[c] = true
	check(ok and seen.size() == 4, "fight: random curse, never the same twice in a row, all four")
	for curse in ["drumbeat", "signal", "mallet", "order"]:
		b.clear_set_state()
		for r in BoardScript.ROWS:
			for c in BoardScript.COLS:
				var bb = b.grid[r][c]
				if bb != null:
					bb.war_drum = 0
					bb.war_drum_t = 0.0
					bb.signal_t = 0.0
					bb.order_lit = 0
					bb.weak = 0
					bb.order_bonus = 0
		f.cast(curse)
		f._release()
		match curse:
			"drumbeat":
				check(b.war_drum_count() == 1, "fight: drumbeat lands")
			"signal":
				check(b.signal_block != null and b.signal_queue.size() == 2, "fight: signal lands")
			"mallet":
				check(b.mallet_col >= 0 and b.mallet_left == 2, "fight: mallet lands")
			"order":
				check(b.order_stage == 1 and b.order_cells.size() == 3, "fight: order lands")
	# nothing to act on: every column at ROWS - 1 with resting scales (row 0 empty), so no plain block and no room
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			if r == 0:
				b.grid[r][c] = null
			else:
				var sb = b.new_block(0)
				sb.sp = "scale"
				b.grid[r][c] = sb
	b.clear_set_state()
	f.cast_left = 0.0
	f.casting = ""
	g.boss_curse_t = 0.0
	f.update(0.01)
	check(f.casting == "" and b.war_drum_count() == 0 and b.signal_block == null and b.mallet_col == -1 and b.order_stage == 0,
		"fight: a curse with nothing to act on is not cast")
	# on an empty board the mallet still has a column to raise: it is the curse drawn
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			b.grid[r][c] = null
	b.clear_set_state()
	g.boss_last_curse = "drumbeat"
	check(f.next_curse() == "mallet", "fight: on an empty board next_curse gives the mallet")
	g.queue_free()
	await _frames(3)
