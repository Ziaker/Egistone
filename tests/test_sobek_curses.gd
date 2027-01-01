extends SceneTree
## Curses of Sobek (creator, 2026-12-26): tide_trade, riptide, ambush, underwater, the boss draw and save.
## Run through python tools/debug/dbg.py test sobek_curses.

const BoardScript = preload("res://scripts/board.gd")
const JourneyScript = preload("res://scripts/journey.gd")
const DT := 1.0 / 60.0

var fails := 0
var passes := 0


class FakeGame:
	var rng_curses: RandomNumberGenerator = RandomNumberGenerator.new()
	var boss_last_drawn: String = ""
	var boss_last_curse: String = ""
	var board = null
	var sfx: Array = []

	func _sfx(name: String, _vol: float, _db: float) -> void:
		sfx.append(name)

	func _shake(_amount: float) -> void:
		pass


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func _initialize() -> void:
	_run.call_deferred()


func make() -> Board:
	var b: Board = BoardScript.new()
	b.rng.seed = 77
	b._empty_grid()
	b.rise_speed = 0.0
	b.rise_held = true
	return b


func fill(b: Board, rows: Array) -> void:
	for i in rows.size():
		var r: int = BoardScript.ROWS - rows.size() + i
		var row: String = String(rows[i]).replace(" ", "")
		for c in 6:
			var ch: String = row[c]
			b.grid[r][c] = null if ch == "." else b.new_block(int(ch))


func run_for(b: Board, secs: float) -> void:
	var t := 0.0
	while t < secs - 0.0001:
		b.step(DT)
		t += DT


func watch_bad(b: Board) -> Dictionary:
	var bad := {}
	b.blocks_cleared.connect(func(_a, _b, _c, _d, _e) -> void: bad["blocks_cleared"] = 1)
	b.cells_destroyed.connect(func(_a, _b, _c, _d, _e, _f) -> void: bad["cells_destroyed"] = 1)
	b.coins_cleared.connect(func(_a) -> void: bad["coins_cleared"] = 1)
	b.gold_cleared.connect(func(_a) -> void: bad["gold_cleared"] = 1)
	b.sobek.points_won.connect(func(_a, _b, _c) -> void: bad["points_won"] = 1)
	return bad


func _ambush_cells(log: Array) -> Array:
	var out: Array = []
	for rec in log:
		if String(rec[1]) == "ambush":
			out.append(rec[0])
	return out


func copy_into(src: Board, dst: Board) -> void:
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			var sb = src.grid[r][c]
			if sb == null:
				dst.grid[r][c] = null
			else:
				var d: Dictionary = sb.duplicate()
				dst.grid[r][c] = d


func _run() -> void:
	_test_tide_trade()
	_test_tide_falls()
	_test_tide_replacement()
	_test_tide_marked()
	_test_riptide()
	_test_riptide_rest()
	_test_riptide_match()
	_test_riptide_flight()
	_test_ambush()
	_test_ambush_order()
	_test_ambush_used()
	_test_ambush_skipped()
	_test_special()
	_test_underwater()
	_test_slow_swap()
	_test_slow_wait()
	_test_slow_drag()
	_test_slow_time_stop()
	_test_can_cast_and_clear()
	_test_save_load()
	_test_save_sw_dur()
	_test_sobek_draw()
	_test_other_draws()
	_test_boss_wiring()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_tide_trade() -> void:
	var b: Board = make()
	fill(b, ["0 0 2 3 4 5"])
	var bad := watch_bad(b)
	var started: Array = []
	var done: Array = []
	b.sobek.trade_started.connect(func(cells: Array) -> void: started.append(cells.duplicate()))
	b.sobek.trade_done.connect(func(cells: Array, kinds: Array) -> void:
		done.append([cells.duplicate(), kinds.duplicate(), b.scale_count() + b.mummy_count() + b.sand_count() + b.seal_count() + b.metal_count()]))
	var ba = b.grid[11][0]
	var bb = b.grid[11][1]
	check(b.sobek.can_cast("tide_trade"), "tide_trade: castable with 2 plain blocks and a free column")
	check(b.sobek.cast("tide_trade"), "tide_trade: cast starts the trade")
	check(not b.sobek.can_cast("tide_trade"), "tide_trade: not castable while at work")
	check(started.size() == 1 and started[0].size() == 2, "tide_trade: trade_started carries 2 cells")
	check(started.size() == 1 and started[0].has(Vector2i(0, 11)) and started[0].has(Vector2i(1, 11)), "tide_trade: picks the only same-symbol pair side by side")
	run_for(b, 0.5)
	check(b.set_block_cell(ba).x >= 0 and b.set_block_cell(bb).x >= 0, "tide_trade: the pair still stands before TRADE_TIME")
	run_for(b, 0.2)
	check(b.set_block_cell(ba).x < 0 and b.set_block_cell(bb).x < 0, "tide_trade: TRADE_TIME later the 2 blocks are taken")
	check(done.size() == 1 and done[0][0].size() == 2, "tide_trade: trade_done reports 2 cells")
	check(done.size() == 1 and done[0][0].has(Vector2i(0, 11)) and done[0][0].has(Vector2i(1, 11)), "tide_trade: trade_done reports the cells taken")
	check(done.size() == 1 and int(done[0][2]) == 2, "tide_trade: 2 negative blocks fall")
	var kinds_ok := false
	if done.size() == 1:
		kinds_ok = done[0][1].size() == 2
		for k in done[0][1]:
			kinds_ok = kinds_ok and String(k) in ["scale", "mummy", "sand", "seal", "metal"]
	check(kinds_ok, "tide_trade: the 2 kinds are stone, red mummy, sand, seal or metal")
	check(bad.is_empty(), "tide_trade: nothing taken emits points, clears, coins or gold")
	b.free()


func _negs_in_col(b: Board, col: int) -> int:
	var n := 0
	for r in BoardScript.ROWS:
		var blk = b.grid[r][col]
		if blk != null and String(blk.get("sp", "")) in ["scale", "mummy", "sand", "seal", "metal"]:
			n += 1
	return n


func _test_tide_falls() -> void:
	var b: Board = make()
	fill(b, ["0 0 2 3 4 5"])
	var live_ok := [false]
	var done_falls: Array = []
	var done_kinds: Array = []
	b.sobek.trade_done.connect(func(_cells: Array, kinds: Array) -> void:
		live_ok[0] = b.sobek.trade_falls.size() == 2
		done_falls.append(b.sobek.trade_falls.duplicate(true))
		done_kinds.append(kinds.duplicate()))
	check(b.sobek.cast("tide_trade"), "trade_falls: cast draws the 2 falls")
	var falls: Array = b.sobek.trade_falls.duplicate(true)
	var cast_ok: bool = falls.size() == 2
	if cast_ok:
		for item in falls:
			cast_ok = cast_ok and String(item.get("kind", "")) in ["scale", "mummy", "sand", "seal", "metal"]
			var ic: int = int(item.get("col", -1))
			cast_ok = cast_ok and ic >= 0 and ic < 6 and b.column_top(ic) != 0
		cast_ok = cast_ok and int(falls[0]["col"]) != int(falls[1]["col"])
	check(cast_ok, "trade_falls: at the cast 2 valid kinds on 2 free columns, different columns")
	var before: Array = []
	for c in 6:
		before.append(_negs_in_col(b, c))
	run_for(b, 0.7)
	var on_cols := true
	var got_total := 0
	for c in 6:
		var got: int = _negs_in_col(b, c) - int(before[c])
		got_total += got
		var want := 0
		for item in falls:
			if int(item["col"]) == c:
				want += 1
		on_cols = on_cols and got == want
	check(on_cols and got_total == 2, "trade_falls: the 2 new negatives are on the drawn columns")
	var same: bool = done_falls.size() == 1 and done_falls[0].size() == 2
	if same:
		for i in 2:
			same = same and String(done_falls[0][i]["kind"]) == String(falls[i]["kind"]) and int(done_falls[0][i]["col"]) == int(falls[i]["col"])
	check(live_ok[0] and same, "trade_falls: readable during trade_done with the columns the blocks fell on")
	check(done_kinds.size() == 1 and done_kinds[0].size() == 2, "trade_falls: the 2 drawn kinds fell")
	check(b.sobek.trade_falls.is_empty(), "trade_falls: cleared right after trade_done")
	b.free()
	var f: Board = make()
	fill(f, ["0 0 2 3 4 5"])
	check(f.sobek.cast("tide_trade"), "trade_falls: cast to fill a drawn column")
	var chosen: int = int(f.sobek.trade_falls[0]["col"])
	for r in BoardScript.ROWS - 1:
		f.grid[r][chosen] = f.new_block(r % 6)
	var res: Array = []
	f.sobek.trade_done.connect(func(_cells: Array, _kinds: Array) -> void: res.append(f.sobek.trade_falls.duplicate(true)))
	run_for(f, 0.7)
	var moved: bool = res.size() == 1 and res[0].size() == 2
	var other: int = -1
	if moved:
		other = int(res[0][0]["col"])
		moved = other >= 0 and other != chosen and other < 6 and _negs_in_col(f, other) >= 1
	check(moved, "trade_falls: a drawn column filled meanwhile makes the block fall on another column")
	f.free()
	var s: Board = make()
	fill(s, ["0 0 2 3 4 5"])
	check(s.sobek.cast("tide_trade"), "trade_falls: cast to save in the middle")
	run_for(s, 0.3)
	var s_copy: Board = make()
	copy_into(s, s_copy)
	s_copy.sobek.from_dict(s.sobek.to_dict())
	var kept: bool = s_copy.sobek._trade_on and s_copy.sobek.trade_falls.size() == 2
	if kept:
		for i in 2:
			kept = kept and String(s_copy.sobek.trade_falls[i]["kind"]) == String(s.sobek.trade_falls[i]["kind"]) and int(s_copy.sobek.trade_falls[i]["col"]) == int(s.sobek.trade_falls[i]["col"])
	check(kept, "trade_falls: save and load in the middle keeps the 2 falls")
	var before_c: Array = []
	for c in 6:
		before_c.append(_negs_in_col(s_copy, c))
	var out: Array = []
	s_copy.sobek.trade_done.connect(func(_cells: Array, kinds: Array) -> void: out.append([kinds.duplicate(), s_copy.sobek.trade_falls.duplicate(true)]))
	run_for(s_copy, 0.5)
	var placed: bool = out.size() == 1 and out[0][1].size() == 2
	if placed:
		for item in out[0][1]:
			var lc: int = int(item["col"])
			placed = placed and lc >= 0 and lc < 6 and _negs_in_col(s_copy, lc) - int(before_c[lc]) >= 1
	check(placed, "trade_falls: loaded trade drops the negatives on the kept columns")
	s.free()
	s_copy.free()


func _test_tide_replacement() -> void:
	var b: Board = make()
	fill(b, ["0 . . . . .", "0 1 2 3 4 5"])
	var started: Array = []
	b.sobek.trade_started.connect(func(cells: Array) -> void: started.append(cells.duplicate()))
	check(b.sobek.cast("tide_trade"), "tide_trade: cast with one above the other")
	check(started.size() == 1 and started[0].has(Vector2i(0, 10)) and started[0].has(Vector2i(0, 11)), "tide_trade: picks the same-symbol pair one above the other")
	b.free()
	var b2: Board = make()
	fill(b2, ["0 0 2 3 4 5"])
	var done: Array = []
	b2.sobek.trade_done.connect(func(cells: Array, kinds: Array) -> void: done.append(cells.duplicate()))
	check(b2.sobek.cast("tide_trade"), "tide_trade: cast to test the replacement")
	var pair: Array = b2.sobek._trade_cells.duplicate()
	var used_cell: Vector2i = pair[0]
	var other_cell: Vector2i = pair[1]
	b2.sobek.take(used_cell, "player", false)
	run_for(b2, 0.7)
	check(done.size() == 1 and done[0].size() == 2, "tide_trade: a block used meanwhile is replaced by another plain one")
	check(done.size() == 1 and done[0].has(other_cell), "tide_trade: the other marked block is still taken")
	b2.free()
	var b3: Board = make()
	fill(b3, ["0 1 2 3 4 5"])
	var st3: Array = []
	b3.sobek.trade_started.connect(func(cells: Array) -> void: st3.append(cells.duplicate()))
	check(b3.sobek.cast("tide_trade"), "tide_trade: cast with no pair")
	check(st3.size() == 1 and st3[0].size() == 2 and st3[0][0] != st3[0][1], "tide_trade: with no pair, 2 plain blocks at random")
	b3.free()


func _test_tide_marked() -> void:
	var b: Board = make()
	fill(b, ["0 0 2 3 4 5"])
	check(b.sobek.cast("underwater") and b.sobek.cast("tide_trade"), "tide_trade: cast underwater and the trade together")
	var first = b.grid[11][0]
	var second = b.grid[11][1]
	var taken: Array = []
	var done: Array = []
	b.sobek.taken.connect(func(cell: Vector2i, block: Dictionary, source: String) -> void:
		if source == "tide_trade":
			taken.append([cell, block]))
	b.sobek.trade_done.connect(func(cells: Array, kinds: Array) -> void: done.append(cells.duplicate()))
	check(b.try_swap(11, 1), "tide_trade: a slow swap takes one marked block away from its cell")
	check(b.sobek.is_slow(second) and second.s == BoardScript.S.SWAP and not b.sobek.is_slow(first), "tide_trade: the marked block slides in a swap")
	run_for(b, 0.7)
	var got_first := false
	var got_second := false
	for rec in taken:
		var blk = rec[1]
		got_first = got_first or is_same(blk, first)
		got_second = got_second or is_same(blk, second)
	check(done.size() == 1 and taken.size() == 2 and got_first and got_second, "tide_trade: marked blocks sliding in a swap are the ones taken")
	b.free()
	var c: Board = make()
	fill(c, ["0 0 2 3 4 5"])
	check(c.sobek.cast("tide_trade"), "tide_trade: cast to test a marked block turned coin")
	var coin = c.grid[11][0]
	coin.sp = "coin"
	var done2: Array = []
	c.sobek.trade_done.connect(func(cells: Array, kinds: Array) -> void: done2.append(cells.duplicate()))
	run_for(c, 0.7)
	check(done2.size() == 1 and done2[0].size() == 2, "tide_trade: a marked block turned coin is replaced, not taken")
	check(c.set_block_cell(coin) == Vector2i(0, 11) and coin.sp == "coin", "tide_trade: the coin stays on the board")
	check(done2.size() == 1 and not done2[0].has(Vector2i(0, 11)), "tide_trade: the coin cell is not taken")
	c.free()


func _test_riptide() -> void:
	var b: Board = make()
	fill(b, ["3 4 0 . 5 0", "0 1 5 . 0 2", "2 0 1 5 3 4"])
	var before: Array = []
	for c in 6:
		before.append(b.grid[11][c])
	var rows: Array = []
	var moves: Array = []
	b.sobek.riptide_started.connect(func(row: int, mv: Array) -> void: rows.append([row, mv.duplicate(true)]))
	var thrown: Array = []
	var live_ok := [true]
	b.sobek.riptide_thrown.connect(func(row: int) -> void: thrown.append(row))
	b.sobek.riptide_started.connect(func(_r: int, _m: Array) -> void:
		for i2 in 6:
			var blk2 = b.grid[11][i2]
			live_ok[0] = live_ok[0] and blk2 != null and blk2.s == BoardScript.S.SWAP and is_equal_approx(float(blk2.timer), 0.45)
			live_ok[0] = live_ok[0] and is_equal_approx(float(blk2.sw_dur), 0.45) and is_equal_approx(float(blk2.sx), float(blk2.sx0)) and is_zero_approx(float(blk2.sy)))
	var serial: int = b.move_serial
	check(b.sobek.can_cast("riptide"), "riptide: castable with resting blocks in a row")
	check(b.sobek.cast("riptide"), "riptide: cast throws the ball at the complete row")
	var still := true
	for i0 in 6:
		still = still and is_same(b.grid[11][i0], before[i0]) and before[i0].s == BoardScript.S.IDLE
	check(still and thrown.size() == 1 and int(thrown[0]) == 11 and rows.is_empty() and b.sobek.riptide_row() == 11 and not b.sobek.can_cast("riptide"), "riptide: riptide_thrown comes once with the row 11 and the blocks have not moved")
	var waited := 0.0
	while rows.is_empty() and waited < 0.4:
		b._process(DT)
		waited += DT
	check(rows.size() == 1 and waited >= 0.32 - 0.0001 and waited <= 0.32 + DT + 0.0001, "riptide: the shuffle waits RIPTIDE_FLIGHT (0.32 s) after the ball lands")
	check(rows.size() == 1 and int(rows[0][0]) == 11, "riptide: picks the complete row")
	check(rows.size() == 1 and rows[0][1].size() == 6, "riptide: riptide_started carries the 6 moves")
	var moved := true
	for i1 in 6:
		var blk1 = before[i1]
		var cell: Vector2i = b.set_block_cell(blk1)
		moved = moved and cell.y == 11 and cell.x >= 0 and cell.x != i1
	var perm_ok: bool = rows.size() == 1 and rows[0][1].size() == 6
	if perm_ok:
		var seen_from := [false, false, false, false, false, false]
		var seen_to := [false, false, false, false, false, false]
		for mv in rows[0][1]:
			var f2: Vector2i = mv[0]
			var t2: Vector2i = mv[1]
			perm_ok = perm_ok and f2.y == 11 and t2.y == 11 and f2.x >= 0 and f2.x < 6 and t2.x >= 0 and t2.x < 6
			if perm_ok:
				perm_ok = not seen_from[f2.x] and not seen_to[t2.x] and f2 != t2
				seen_from[f2.x] = true
				seen_to[t2.x] = true
	check(moved, "riptide: every resting block goes to another cell of the row")
	check(live_ok[0], "riptide: at the landing they slide sideways with S.SWAP for RIPTIDE_TIME (0.45 s, sx0, timer, sw_dur)")
	check(perm_ok, "riptide: the moves are [from, to] cells of that row, none staying")
	check(b.move_serial == serial and not b.move_pending(), "riptide: it is not a move of the player")
	run_for(b, 0.5)
	var idle := true
	for i4 in 6:
		idle = idle and b.grid[11][i4].s == BoardScript.S.IDLE and is_zero_approx(float(b.grid[11][i4].sx))
	check(idle, "riptide: the slide ends after 0.45 s")
	b.free()


func _test_riptide_rest() -> void:
	var b: Board = make()
	fill(b, ["1 . . . . .", "1 . 3 . . .", "0 1 2 3 4 5"])
	var fixed = b.grid[11][5]
	fixed.s = BoardScript.S.FALL
	var rows: Array = []
	var thrown: Array = []
	b.sobek.riptide_thrown.connect(func(row: int) -> void: thrown.append(row))
	b.sobek.riptide_started.connect(func(row: int, _mv: Array) -> void: rows.append(row))
	check(b.sobek.can_cast("riptide"), "riptide: castable with a row of 5 resting blocks")
	check(b.sobek.cast("riptide"), "riptide: throws at the row with the most resting blocks when none is complete")
	check(thrown.size() == 1 and int(thrown[0]) == 11 and rows.is_empty(), "riptide: riptide_thrown comes once with the row 11 and nothing moved")
	b.sobek.step_curses(0.4)
	check(rows.size() == 1 and int(rows[0]) == 11, "riptide: the row with most resting blocks is chosen")
	check(b.set_block_cell(fixed) == Vector2i(5, 11) and fixed.s == BoardScript.S.FALL, "riptide: a non-resting block is not moved")
	var moved := true
	for c in 5:
		var bb = b.grid[11][c]
		moved = moved and bb != null and bb.s == BoardScript.S.SWAP
	check(moved, "riptide: only the resting blocks move")
	b.free()


func _test_riptide_match() -> void:
	var b: Board = make()
	fill(b, ["1 . . . . .", "1 . . . . .", "0 1 . . . ."])
	var cleared: Array = []
	b.blocks_cleared.connect(func(count: int, lvl: int, power: bool, center: Vector2, sym: int) -> void:
		cleared.append([count, lvl, power]))
	var serial: int = b.move_serial
	check(b.sobek.can_cast("riptide"), "riptide: castable with 2 resting blocks")
	check(b.sobek.cast("riptide"), "riptide: shuffles 2 resting blocks among their 2 cells")
	run_for(b, 1.0)
	check(not cleared.is_empty() and int(cleared[0][0]) == 3 and not bool(cleared[0][2]), "riptide: the shuffle may close a match, by luck")
	check(b.move_serial == serial, "riptide: the match closed by luck is not a move of the player")
	b.free()


func _test_riptide_flight() -> void:
	var b: Board = make()
	fill(b, ["3 . . . . .", "0 1 2 . . ."])
	var brought = b.grid[10][0]
	var out = b.grid[11][0]
	check(b.sobek.cast("riptide") and not b.sobek.can_cast("riptide") and not b.sobek.cast("riptide"), "riptide: a second riptide cannot be cast while the ball flies")
	check(b.try_swap_vertical(11, 0, -1), "riptide: the hand swaps a block of the target row during the flight")
	run_for(b, 0.5)
	check(b.set_block_cell(brought).y == 11 and b.set_block_cell(out) == Vector2i(0, 10), "riptide: the landing shuffles the blocks resting in the row then, decided by the hand swap")
	b.free()
	var r: Board = make()
	fill(r, ["0 1 2 3 4 5"])
	check(r.sobek.cast("riptide") and r.sobek.riptide_row() == 11, "riptide: the ball flies at row 11")
	r._shift_up()
	check(r.sobek.riptide_row() == 10, "riptide: a rise during the flight moves the target up one row")
	run_for(r, 0.5)
	check(r.sobek.riptide_row() == -1 and r.grid[10][0].s == BoardScript.S.SWAP and r.grid[11][0].s == BoardScript.S.IDLE, "riptide: the ball lands and shuffles the row that moved up")
	r.free()
	var m: Board = make()
	fill(m, ["0 1 2 3 4 5"])
	check(m.sobek.cast("riptide"), "clear_curses: cast riptide with the ball in the air")
	run_for(m, 0.1)
	m.sobek.clear_curses()
	check(m.sobek.riptide_row() == -1 and m.sobek.can_cast("riptide"), "clear_curses: ends the flight and frees riptide")
	run_for(m, 0.5)
	check(m.grid[11][0].s == BoardScript.S.IDLE and m.sobek.riptide_row() == -1, "clear_curses: the ball never lands nor shuffles the row")
	m.free()
	var f: Board = make()
	fill(f, ["0 1 . . . ."])
	var few: Array = []
	f.sobek.riptide_started.connect(func(row: int, mv: Array) -> void: few.append([row, mv.size()]))
	var keep = f.grid[11][1]
	f.sobek.cast("riptide")
	f.sobek.take(Vector2i(0, 11), "player", false)
	run_for(f, 0.4)
	check(few.size() == 1 and int(few[0][0]) == 11 and int(few[0][1]) == 0 and f.set_block_cell(keep) == Vector2i(1, 11) and f.sobek.riptide_row() == -1, "riptide: fewer than 2 resting blocks at landing emit riptide_started with no moves and the block stays")
	f.free()
	var s: Board = make()
	fill(s, ["0 1 2 3 4 5"])
	check(s.sobek.cast("riptide"), "save: cast riptide before saving")
	var c: Board = make()
	copy_into(s, c)
	c.sobek.from_dict(s.sobek.to_dict())
	check(c.sobek._rip_on and c.sobek.riptide_row() == 11 and is_equal_approx(c.sobek._rip_left, s.sobek._rip_left), "save: the flight in the air comes back with its row and time")
	run_for(c, 0.4)
	check(c.sobek.riptide_row() == -1 and c.grid[11][0].s == BoardScript.S.SWAP, "save: the loaded ball lands and shuffles the row")
	s.sobek.from_dict({"wave_col": -1})
	check(not s.sobek._rip_on and s.sobek.riptide_row() == -1, "save: a save without the riptide key loads with no flight")
	s.free()
	c.free()


func _test_ambush() -> void:
	var b: Board = make()
	fill(b, ["0 1 2 3 4 5"])
	var coin = b.grid[11][0]
	coin.sp = "coin"
	var started: Array = []
	var jumps: Array = []
	var ended: Array = []
	var taken: Array = []
	b.sobek.ambush_started.connect(func(side: int, cells: Array) -> void: started.append([side, cells.duplicate()]))
	b.sobek.ambush_jump.connect(func(side: int) -> void: jumps.append(side))
	b.sobek.ambush_ended.connect(func(count: int) -> void: ended.append(count))
	b.sobek.taken.connect(func(cell: Vector2i, block: Dictionary, source: String) -> void: taken.append([cell, source]))
	var bad := watch_bad(b)
	check(b.sobek.is_special(coin), "ambush: a coin block is special")
	check(b.sobek.can_cast("ambush"), "ambush: castable with a special block")
	check(b.sobek.cast("ambush"), "ambush: cast marks the special blocks")
	check(started.size() == 1 and int(started[0][0]) in [-1, 1] and started[0][1] == [Vector2i(0, 11)], "ambush: ambush_started carries the side and the marked cell")
	check(not b.sobek.can_cast("ambush"), "ambush: not castable while at work")
	run_for(b, 1.5)
	check(b.set_block_cell(coin).x >= 0 and jumps.is_empty(), "ambush: the marked block waits AMBUSH_TIME")
	run_for(b, 0.7)
	check(jumps.size() == 1 and int(jumps[0]) == int(started[0][0]), "ambush: after 2 s the crocodile jumps from its side")
	check(b.set_block_cell(coin).x < 0, "ambush: the marked block is taken after the jump")
	check(ended.size() == 1 and int(ended[0]) == 1, "ambush: ambush_ended counts 1")
	var ac: Array = _ambush_cells(taken)
	check(ac.size() == 1 and ac[0] == Vector2i(0, 11), "ambush: the block is taken in its cell")
	check(bad.is_empty(), "ambush: nothing taken emits points, clears, coins or gold")
	b.free()


func _test_ambush_order() -> void:
	var b: Board = make()
	fill(b, ["0 1 2 3 4 5"])
	b.grid[11][0].sp = "coin"
	b.grid[11][2].sp = "wild"
	b.grid[11][4].sp = "gold"
	var started: Array = []
	var taken: Array = []
	var ended: Array = []
	b.sobek.ambush_started.connect(func(side: int, cells: Array) -> void: started.append([side, cells.duplicate()]))
	b.sobek.ambush_ended.connect(func(count: int) -> void: ended.append(count))
	b.sobek.taken.connect(func(cell: Vector2i, block: Dictionary, source: String) -> void: taken.append([cell, source]))
	check(b.sobek.cast("ambush"), "ambush: cast with 3 special blocks")
	b.grid[11][1].sp = "coin"
	var side: int = int(started[0][0])
	run_for(b, 2.05)
	var ac1: Array = _ambush_cells(taken)
	check(ac1.size() == 1, "ambush: the first bite comes at the jump")
	run_for(b, 0.12)
	var ac2: Array = _ambush_cells(taken)
	check(ac2.size() == 2, "ambush: the second bite comes AMBUSH_BITE (0.12 s) later")
	run_for(b, 0.15)
	var ac3: Array = _ambush_cells(taken)
	check(ac3.size() == 3 and ended.size() == 1 and int(ended[0]) == 3, "ambush: one bite every 0.12 s until all marked are taken")
	var order_ok: bool = ac3.size() == 3
	if order_ok:
		for i in 3:
			var c1: Vector2i = ac3[i]
			order_ok = order_ok and c1.y == 11
			if i > 0:
				var c0: Vector2i = ac3[i - 1]
				order_ok = order_ok and (c1.x > c0.x if side < 0 else c1.x < c0.x)
	check(order_ok, "ambush: takes from its side to the other (-1 left, 1 right)")
	check(b.grid[11][1] != null and b.set_block_cell(b.grid[11][1]) == Vector2i(1, 11) and String(b.grid[11][1].sp) == "coin", "ambush: a special created after the cast is not marked")
	b.free()


func _test_ambush_used() -> void:
	var b: Board = make()
	fill(b, ["0 1 2 3 4 5"])
	b.grid[11][0].sp = "coin"
	var ended: Array = []
	var taken: Array = []
	b.sobek.ambush_ended.connect(func(count: int) -> void: ended.append(count))
	b.sobek.taken.connect(func(cell: Vector2i, block: Dictionary, source: String) -> void: taken.append([cell, source]))
	check(b.sobek.cast("ambush"), "ambush: cast to test a block used before the jump")
	run_for(b, 0.5)
	b.sobek.take(Vector2i(0, 11), "player", false)
	run_for(b, 2.2)
	check(_ambush_cells(taken).is_empty(), "ambush: a special used before the jump is not taken")
	check(ended.size() == 1 and int(ended[0]) == 0, "ambush: ambush_ended counts 0 when the marked block is gone")
	b.free()


func _test_ambush_skipped() -> void:
	var b: Board = make()
	fill(b, ["0 1 2 3 4 5"])
	var coin = b.grid[11][0]
	coin.sp = "coin"
	b.grid[11][4].sp = "chameleon"
	var started: Array = []
	var taken: Array = []
	var ended: Array = []
	b.sobek.ambush_started.connect(func(side: int, cells: Array) -> void: started.append([side, cells.duplicate()]))
	b.sobek.ambush_ended.connect(func(count: int) -> void: ended.append(count))
	b.sobek.taken.connect(func(cell: Vector2i, block: Dictionary, source: String) -> void: taken.append([cell, source]))
	check(b.sobek.cast("ambush"), "ambush: cast with a coin and a chameleon")
	coin.sp = ""
	run_for(b, 2.05)
	var ac: Array = _ambush_cells(taken)
	check(ac.size() == 1 and ac[0] == Vector2i(4, 11), "ambush: a marked block no longer special is skipped without spending the bite")
	check(b.set_block_cell(coin) == Vector2i(0, 11) and String(coin.sp) == "", "ambush: the skipped block stays on the board")
	run_for(b, 0.15)
	check(ended.size() == 1 and int(ended[0]) == 1 and _ambush_cells(taken).size() == 1, "ambush: the skipped block is not counted nor taken later")
	b.free()


func _test_special() -> void:
	var b: Board = make()
	fill(b, ["0 1 2 3 4 5"])
	var x = b.grid[11][0]
	var other = b.grid[11][1]
	check(not b.sobek.is_special(null), "is_special: null is not special")
	check(not b.sobek.is_special(x), "is_special: a plain block is not special")
	var specials := ["coin", "gold", "radiant", "chameleon", "ink", "wild", "light_burst", "eclipse", "vessel", "livingink"]
	var sp_ok := true
	for sp in specials:
		x.sp = sp
		sp_ok = sp_ok and b.sobek.is_special(x)
	x.sp = ""
	check(sp_ok, "is_special: every special sp (coin, gold, radiant, chameleon, ink, wild, light_burst, the shop's) is special")
	var negs := ["scale", "mummy", "sand", "seal", "metal"]
	var neg_ok := true
	for sp2 in negs:
		x.sp = sp2
		neg_ok = neg_ok and not b.sobek.is_special(x)
	x.sp = ""
	check(neg_ok, "is_special: negative blocks are never special")
	var spell_ok := true
	x.walk = 1
	spell_ok = spell_ok and b.sobek.is_special(x)
	x.walk = 0
	x.wrap_to = 1
	spell_ok = spell_ok and b.sobek.is_special(x)
	x.wrap_to = 0
	x.burn = true
	spell_ok = spell_ok and b.sobek.is_special(x)
	x.burn = false
	x.drum = 1
	spell_ok = spell_ok and b.sobek.is_special(x)
	x.drum = 0
	x.music = 0.5
	spell_ok = spell_ok and b.sobek.is_special(x)
	x.music = 0.0
	x.puppet = 1
	spell_ok = spell_ok and b.sobek.is_special(x)
	x.puppet = 0
	check(spell_ok, "is_special: a block a player's spell made (walk, wrap_to, burn, drum, music, puppet) is special")
	b.taut_strings.append({"a": x, "b": other, "lvl": 1})
	check(b.sobek.is_special(x) and b.sobek.is_special(other), "is_special: an end of a taut string is special")
	b.taut_strings.clear()
	var marks_ok := true
	for k in ["scorch", "bound", "signal_t"]:
		x[k] = 1.0
		marks_ok = marks_ok and not b.sobek.is_special(x)
		x[k] = 0.0
	for k2 in ["weak", "war_drum", "order_lit", "doll", "cross_bar", "yank", "snare"]:
		x[k2] = 1
		marks_ok = marks_ok and not b.sobek.is_special(x)
		x[k2] = 0
	x.lit = true
	marks_ok = marks_ok and not b.sobek.is_special(x)
	x.lit = false
	check(marks_ok, "is_special: never for what a boss marks (scorch, bound, lit, weak, war_drum, signal, order, doll, cross_bar, yank, snare)")
	b.free()


func _test_underwater() -> void:
	var b: Board = make()
	fill(b, ["4 5 0 1 2 3", "5 0 1 2 3 4"])
	var starts: Array = []
	var ends: Array = []
	b.sobek.underwater_started.connect(func() -> void: starts.append(true))
	b.sobek.underwater_ended.connect(func() -> void: ends.append(true))
	check(is_equal_approx(b.sobek.swap_time(Vector2i(0, 9), Vector2i(1, 9)), BoardScript.SWAP_TIME), "underwater: a normal swap time out of the water")
	check(b.sobek.can_cast("underwater"), "underwater: castable")
	check(b.sobek.cast("underwater"), "underwater: cast")
	check(starts.size() == 1, "underwater: underwater_started")
	check(not b.sobek.can_cast("underwater"), "underwater: not castable while at work")
	check(is_equal_approx(b.sobek.swap_time(Vector2i(0, 9), Vector2i(1, 9)), 1.08), "underwater: a swap in the bottom 3 rows takes 1.08 s")
	check(is_equal_approx(b.sobek.swap_time(Vector2i(0, 11), Vector2i(1, 11)), 1.08), "underwater: the bottom row is under water")
	check(is_equal_approx(b.sobek.swap_time(Vector2i(0, 8), Vector2i(1, 8)), 0.08), "underwater: the row above is dry")
	run_for(b, 7.9)
	check(ends.is_empty(), "underwater: still on before 8 s")
	run_for(b, 0.2)
	check(ends.size() == 1, "underwater: underwater_ended after 8 s")
	check(is_equal_approx(b.sobek.swap_time(Vector2i(0, 9), Vector2i(1, 9)), 0.08), "underwater: dry again")
	b.free()


func _test_slow_swap() -> void:
	var b: Board = make()
	fill(b, ["4 5 0 1 2 3", "5 0 1 2 3 4"])
	b.sobek.cast("underwater")
	check(b.try_swap(11, 0), "underwater: the player swaps in the bottom 3 rows")
	var a = b.grid[11][1]
	var c = b.grid[11][0]
	check(a.s == BoardScript.S.SWAP and is_equal_approx(float(a.timer), 1.08) and is_equal_approx(float(a.sw_dur), 1.08), "underwater: the slow swap takes 1.08 s (timer and sw_dur)")
	check(c.s == BoardScript.S.SWAP and is_equal_approx(float(c.timer), 1.08) and is_equal_approx(float(c.sw_dur), 1.08), "underwater: both blocks take 1.08 s")
	check(b.sobek.is_slow(a) and b.sobek.is_slow(c), "underwater: the slow blocks are kept in slow")
	run_for(b, 1.0)
	check(b.sobek.is_slow(a) and a.s == BoardScript.S.SWAP, "underwater: the slow swap is not over before 1.08 s")
	run_for(b, 0.1)
	check(not b.sobek.is_slow(a) and a.s == BoardScript.S.IDLE and b.sobek.slow.is_empty(), "underwater: the slow swap ends at 1.08 s")
	b.free()
	var n: Board = make()
	fill(n, ["4 5 0 1 2 3"])
	check(n.try_swap(11, 0), "swap: a normal swap on dry land")
	var na = n.grid[11][1]
	check(na.s == BoardScript.S.SWAP and is_equal_approx(float(na.timer), 0.08) and is_equal_approx(float(na.sw_dur), 0.08), "swap: a normal swap takes 0.08 s")
	check(not n.sobek.is_slow(na), "swap: a normal swap is not slow")
	run_for(n, 0.05)
	check(na.s == BoardScript.S.SWAP, "swap: still sliding at 0.05 s")
	run_for(n, 0.05)
	check(na.s == BoardScript.S.IDLE, "swap: a normal swap ends at 0.08 s")
	n.free()


func _test_slow_wait() -> void:
	var b: Board = make()
	fill(b, ["4 . . . . .", "3 . . . . .", "0 . . . . ."])
	var top_block = b.grid[9][0]
	var above = b.grid[10][0]
	var a = b.grid[11][0]
	b.sobek.cast("underwater")
	check(b.try_swap(11, 0), "underwater: a slow swap into the empty cell beside it")
	check(is_same(b.grid[11][1], a) and a.s == BoardScript.S.SWAP, "underwater: the block slides into the empty cell")
	check(above.s == BoardScript.S.FALL and is_equal_approx(float(above.fall), -1.08), "underwater: the block above the vacated cell hangs for the time of the swap")
	check(not b.can_swap(11, 0) and not b.can_swap(11, 1), "underwater: neither the player nor a heavy slide can take a slow block")
	run_for(b, 0.5)
	check(is_same(b.grid[10][0], above) and above.s == BoardScript.S.FALL and is_same(b.grid[9][0], top_block) and top_block.s == BoardScript.S.FALL, "underwater: the block above waits, and the ones above follow its rhythm")
	run_for(b, 0.7)
	check(is_same(b.grid[11][0], above) and is_same(b.grid[10][0], top_block), "underwater: the block above falls into the vacated cell once the swap ends")
	b.free()


func _test_slow_drag() -> void:
	var b: Board = make()
	fill(b, ["0 1 2 3 4 5"])
	b.sobek.cast("underwater")
	var p: Vector2 = b.cell_center(Vector2i(0, 11))
	b.press(p)
	check(b.drag_active and b.drag_cell == Vector2i(0, 11), "underwater: the finger grabs the block")
	b.drag(p + Vector2(2.0 * BoardScript.CELL, 0.0))
	check(b.drag_cell == Vector2i(1, 11) and b.drag_active, "underwater: the held drag stops at the slow swap")
	run_for(b, 1.1)
	check(b.drag_active and b.drag_cell == Vector2i(2, 11), "underwater: the drag goes on by itself when the slow swap ends")
	b.release()
	check(not b.drag_active, "underwater: the finger lets go at the end")
	b.free()


func _test_slow_time_stop() -> void:
	var b: Board = make()
	fill(b, ["4 5 0 1 2 3", "5 0 1 2 3 4"])
	b.sobek.cast("underwater")
	b.time_stop = true
	check(b.try_swap(11, 0), "time_stop: a slow swap starts with the time stopped")
	var a = b.grid[11][0]
	var c = b.grid[11][1]
	check(b.sobek.is_slow(a) and b.sobek.is_slow(c) and a.s == BoardScript.S.SWAP, "time_stop: the slow blocks are kept in slow")
	run_for(b, 1.0)
	check(b.sobek.is_slow(a) and a.s == BoardScript.S.SWAP and b.time_stop, "time_stop: the slow swap is not over before 1.08 s")
	run_for(b, 0.1)
	check(b.time_stop and a.s == BoardScript.S.IDLE and c.s == BoardScript.S.IDLE, "time_stop: the slow swap ends at 1.08 s with the time still stopped")
	check(not b.sobek.is_slow(a) and not b.sobek.is_slow(c) and b.sobek.slow.is_empty(), "time_stop: the blocks are free again and slow is empty")
	check(b.can_swap(11, 0) and b.can_swap(11, 1), "time_stop: the blocks can be swapped again")
	b.free()
	var d: Board = make()
	fill(d, ["0 1 2 3 4 5"])
	d.sobek.cast("underwater")
	d.time_stop = true
	var p: Vector2 = d.cell_center(Vector2i(0, 11))
	d.press(p)
	check(d.drag_active and d.drag_cell == Vector2i(0, 11), "time_stop: the finger grabs the block")
	d.drag(p + Vector2(2.0 * BoardScript.CELL, 0.0))
	check(d.drag_cell == Vector2i(1, 11) and d.drag_active and d.sobek.slow.size() == 2, "time_stop: the held drag waits at the slow swap")
	run_for(d, 1.0)
	check(d.drag_cell == Vector2i(1, 11) and d.drag_active, "time_stop: the held drag waits while the slow swap goes on")
	run_for(d, 0.1)
	check(d.time_stop and d.drag_active and d.drag_cell == Vector2i(2, 11), "time_stop: the held drag goes on by itself at 1.08 s")
	d.release()
	check(not d.drag_active, "time_stop: the finger lets go at the end")
	d.free()


func _test_can_cast_and_clear() -> void:
	var b: Board = make()
	fill(b, ["0 0 2 3 4 5"])
	b.running = false
	check(not b.sobek.can_cast("tide_trade") and not b.sobek.can_cast("riptide") and not b.sobek.can_cast("ambush") and not b.sobek.can_cast("underwater"), "can_cast: nothing when the board is not running")
	b.running = true
	b.over = true
	check(not b.sobek.can_cast("tide_trade") and not b.sobek.can_cast("riptide") and not b.sobek.can_cast("ambush") and not b.sobek.can_cast("underwater"), "can_cast: nothing when the board is over")
	b.over = false
	check(not b.sobek.can_cast("ambush"), "can_cast: ambush with no special block")
	var n: Board = make()
	fill(n, ["0 . . . . ."])
	check(not n.sobek.can_cast("tide_trade"), "can_cast: tide_trade with fewer than 2 plain blocks")
	var f: Board = make()
	fill(f, ["0 0 . . . ."])
	for c in 6:
		f.grid[0][c] = f.new_block(c)
	check(not f.sobek.can_cast("tide_trade"), "can_cast: tide_trade with no free column on top")
	var c2: Board = make()
	fill(c2, ["0 1 2 3 4 5"])
	c2.grid[11][0].sp = "coin"
	var sigs: Array = []
	c2.sobek.trade_started.connect(func(_a) -> void: sigs.append("trade_started"))
	c2.sobek.trade_done.connect(func(_a, _b2) -> void: sigs.append("trade_done"))
	c2.sobek.ambush_started.connect(func(_a, _b2) -> void: sigs.append("ambush_started"))
	c2.sobek.ambush_jump.connect(func(_a) -> void: sigs.append("ambush_jump"))
	c2.sobek.ambush_ended.connect(func(_a) -> void: sigs.append("ambush_ended"))
	c2.sobek.underwater_started.connect(func() -> void: sigs.append("underwater_started"))
	c2.sobek.underwater_ended.connect(func() -> void: sigs.append("underwater_ended"))
	check(c2.sobek.cast("tide_trade") and c2.sobek.cast("ambush") and c2.sobek.cast("underwater"), "clear_curses: tide_trade, ambush and underwater can be at work at once")
	check(not c2.sobek.can_cast("tide_trade") and not c2.sobek.can_cast("ambush") and not c2.sobek.can_cast("underwater"), "can_cast: false while the same curse is at work")
	sigs.clear()
	c2.sobek.clear_curses()
	check(sigs.is_empty(), "clear_curses: no signal")
	check(not c2.sobek._trade_on and not c2.sobek._ambush_on and not c2.sobek._water_on and c2.sobek.slow.is_empty(), "clear_curses: all four at rest")
	run_for(c2, 3.0)
	check(sigs.is_empty() and not c2.sobek._trade_on and not c2.sobek._ambush_on and not c2.sobek._water_on, "clear_curses: nothing happens afterwards")
	c2.free()
	b.free()
	n.free()
	f.free()


func _test_save_load() -> void:
	var b: Board = make()
	fill(b, ["0 0 2 3 4 5"])
	b.sobek.cast("tide_trade")
	run_for(b, 0.3)
	var b_copy: Board = make()
	copy_into(b, b_copy)
	b_copy.sobek.from_dict(b.sobek.to_dict())
	check(b_copy.sobek._trade_on and is_equal_approx(b_copy.sobek._trade_left, b.sobek._trade_left) and b_copy.sobek._trade_blocks.size() == 2, "save: tide_trade at work comes back with its time and its 2 blocks")
	var done: Array = []
	b_copy.sobek.trade_done.connect(func(cells: Array, kinds: Array) -> void: done.append(cells.size()))
	run_for(b_copy, 0.5)
	check(done.size() == 1 and int(done[0]) == 2, "save: tide_trade goes on after loading and takes its 2 blocks")
	b.free()
	b_copy.free()
	var gone: Board = make()
	fill(gone, ["0 0 2 3 4 5"])
	check(gone.sobek.cast("tide_trade"), "save: cast tide_trade with a block to lose before saving")
	run_for(gone, 0.3)
	gone.sobek.take(Vector2i(0, 11), "player", false)
	var gone_copy: Board = make()
	copy_into(gone, gone_copy)
	gone_copy.sobek.from_dict(gone.sobek.to_dict())
	check(gone_copy.sobek._trade_on and gone_copy.sobek._trade_blocks.size() == 2, "save: a marked block gone before saving keeps its empty place")
	var done_gone: Array = []
	gone_copy.sobek.trade_done.connect(func(cells: Array, kinds: Array) -> void: done_gone.append(cells.size()))
	run_for(gone_copy, 0.4)
	check(done_gone.size() == 1 and int(done_gone[0]) == 2, "save: the trade still takes 2 blocks after loading")
	gone.free()
	gone_copy.free()
	var old: Board = make()
	old.sobek.from_dict({"wave_col": -1, "wave_bites": 0})
	check(not old.sobek._trade_on and not old.sobek._ambush_on and not old.sobek._water_on and old.sobek.slow.is_empty(), "save: a run saved without the curses loads with them at rest")
	old.sobek.from_dict({})
	check(not old.sobek._trade_on and not old.sobek._ambush_on and not old.sobek._water_on, "save: an empty dictionary loads with them at rest")
	old.free()
	var a: Board = make()
	fill(a, ["0 1 2 3 4 5"])
	a.grid[11][0].sp = "coin"
	a.sobek.cast("ambush")
	run_for(a, 0.5)
	var a_copy: Board = make()
	copy_into(a, a_copy)
	a_copy.sobek.from_dict(a.sobek.to_dict())
	check(a_copy.sobek._ambush_on and a_copy.sobek._ambush_side == a.sobek._ambush_side and is_equal_approx(a_copy.sobek._ambush_left, a.sobek._ambush_left) and a_copy.sobek._ambush_blocks.size() == 1, "save: ambush at work comes back with its side, time and marked block")
	check(a_copy.set_block_cell(a_copy.sobek._ambush_blocks[0]) == Vector2i(0, 11) and a_copy.grid[11][0].sp == "coin", "save: the marked block is found again by its cell")
	var ended: Array = []
	a_copy.sobek.ambush_ended.connect(func(count: int) -> void: ended.append(count))
	run_for(a_copy, 1.8)
	check(ended.size() == 1 and int(ended[0]) == 1 and a_copy.grid[11][0] == null, "save: ambush goes on after loading and takes the marked block")
	a.free()
	a_copy.free()
	var w: Board = make()
	fill(w, ["4 5 0 1 2 3", "5 0 1 2 3 4"])
	w.sobek.cast("underwater")
	run_for(w, 2.0)
	var w_copy: Board = make()
	copy_into(w, w_copy)
	w_copy.sobek.from_dict(w.sobek.to_dict())
	check(w_copy.sobek._water_on and is_equal_approx(w_copy.sobek._water_left, w.sobek._water_left), "save: underwater at work comes back with its time left")
	check(is_equal_approx(w_copy.sobek.swap_time(Vector2i(0, 11), Vector2i(1, 11)), 1.08), "save: the water still slows the bottom rows after loading")
	var dry: Array = []
	w_copy.sobek.underwater_ended.connect(func() -> void: dry.append(true))
	run_for(w_copy, 6.2)
	check(dry.size() == 1 and is_equal_approx(w_copy.sobek.swap_time(Vector2i(0, 11), Vector2i(1, 11)), 0.08), "save: underwater ends after its 8 s once loaded")
	w.free()
	w_copy.free()
	var s: Board = make()
	fill(s, ["3 . . . . .", "4 . 2 3 4 5"])
	s.sobek.cast("underwater")
	s.try_swap(11, 0)
	run_for(s, 0.3)
	var s_copy: Board = make()
	copy_into(s, s_copy)
	s_copy.sobek.from_dict(s.sobek.to_dict())
	check(s_copy.sobek.slow.size() == 1 and s_copy.sobek.is_slow(s_copy.grid[11][1]) and s_copy.grid[11][1].s == BoardScript.S.SWAP, "save: a slow swap comes back slow")
	check(is_equal_approx(float(s_copy.grid[11][1].timer), float(s.grid[11][1].timer)), "save: the slow swap keeps its remaining time")
	var above = s_copy.grid[10][0]
	run_for(s_copy, 0.5)
	check(is_same(s_copy.grid[10][0], above) and above.s == BoardScript.S.FALL, "save: the block above still waits after loading")
	run_for(s_copy, 0.4)
	check(is_same(s_copy.grid[11][0], above) and not s_copy.sobek.is_slow(s_copy.grid[11][1]) and s_copy.sobek.slow.is_empty(), "save: the slow swap and the wait end after loading")
	s.free()
	s_copy.free()


func _test_save_sw_dur() -> void:
	var RunState = load("res://scripts/run_state.gd")
	var b: Board = make()
	fill(b, ["4 5 0 1 2 3", "5 0 1 2 3 4"])
	b.sobek.cast("underwater")
	b.try_swap(11, 0)
	var a = b.grid[11][0]
	check(is_equal_approx(float(a.sw_dur), 1.08), "save: the slow swap block carries sw_dur 1.08")
	var d: Dictionary = RunState._block_to_dict(a)
	check(is_equal_approx(float(d.get("sw_dur", 0.0)), 1.08), "save: sw_dur is written with the block")
	var back: Dictionary = RunState._block_from_dict(b, d)
	check(is_equal_approx(float(back["sw_dur"]), 1.08) and is_equal_approx(float(back.timer), float(a.timer)), "save: the block comes back with its sw_dur and timer")
	var old := d.duplicate()
	old.erase("sw_dur")
	var old_back: Dictionary = RunState._block_from_dict(b, old)
	check(is_equal_approx(float(old_back["sw_dur"]), BoardScript.SWAP_TIME), "save: a block saved before sw_dur comes back with SWAP_TIME, not 0")
	b.free()


func _draw_board(kind: String) -> Board:
	var b: Board = make()
	match kind:
		"all":
			fill(b, ["0 1 2 3 4 5", "5 4 3 2 1 0"])
			for c in 6:
				b.grid[11][c] = b.new_block(c)
			b.grid[10][0].sp = "coin"
		"tide_off":
			fill(b, ["0 1 2 3 4 5", "5 4 3 2 1 0"])
			for c in 6:
				b.grid[11][c] = b.new_block(c)
			b.grid[10][0].sp = "coin"
			for c2 in 6:
				b.grid[0][c2] = b.new_block(c2)
		"rip_off":
			for c3 in 6:
				var x: Dictionary = b.new_block(c3)
				x.s = BoardScript.S.FALL
				b.grid[0][c3] = x
			b.grid[0][0].sp = "coin"
	return b


func _test_sobek_draw() -> void:
	var BF = load("res://scripts/boss_fight.gd")
	var b: Board = _draw_board("all")
	var bf = BF.new()
	bf.id = "sobek"
	var g = FakeGame.new()
	g.board = b
	bf.game = g
	g.rng_curses.seed = 20261226
	var counts := {"tide_trade": 0, "riptide": 0, "ambush": 0, "underwater": 0}
	var last := ""
	var repeat := false
	for i in 4000:
		var c: String = bf.next_curse()
		if c == last:
			repeat = true
		last = c
		counts[c] = int(counts.get(c, 0)) + 1
	var total: float = 4000.0
	var rip: float = float(counts["riptide"]) / total
	check(rip >= 0.38 and rip <= 0.42, "sobek draw: riptide 38-42%% (%s)" % str(rip))
	var each_ok := true
	for k in ["tide_trade", "ambush", "underwater"]:
		var share: float = float(counts[k]) / total
		each_ok = each_ok and share >= 0.18 and share <= 0.22
	check(each_ok, "sobek draw: each other curse 18-22%% (%s)" % str(counts))
	check(not repeat, "sobek draw: never the same curse twice in a row")
	bf.free()
	b.free()
	var bf2 = BF.new()
	bf2.id = "sobek"
	var g2 = FakeGame.new()
	g2.board = _draw_board("tide_off")
	bf2.game = g2
	g2.rng_curses.seed = 3
	var saw_tide := false
	var heavy_ok := true
	for i in 400:
		var c2: String = bf2.next_curse()
		if g2.boss_last_drawn == "tide_trade":
			saw_tide = true
			heavy_ok = heavy_ok and c2 == "riptide"
	check(saw_tide and heavy_ok, "sobek draw: when the drawn curse has nothing to act on, the heaviest castable takes its turn")
	bf2.free()
	g2.board.free()
	var bf3 = BF.new()
	bf3.id = "sobek"
	var g3 = FakeGame.new()
	g3.board = _draw_board("rip_off")
	bf3.game = g3
	g3.rng_curses.seed = 3
	var saw_tide3 := false
	var tie_ok := true
	for i in 400:
		var c3: String = bf3.next_curse()
		if g3.boss_last_drawn == "tide_trade":
			saw_tide3 = true
			tie_ok = tie_ok and c3 == "ambush"
	check(saw_tide3 and tie_ok, "sobek draw: the first of the heaviest candidates on a tie (ambush)")
	bf3.free()
	g3.board.free()


func _old_drawn(list: Array, dice: RandomNumberGenerator, last: String) -> String:
	var pool: Array = list.filter(func(c): return c != last)
	return pool[dice.randi_range(0, pool.size() - 1)]


func _old_next_curse(bf, game, god: String) -> String:
	var dice: RandomNumberGenerator = game.rng_curses
	var list: Array = JourneyScript.CURSES[god]
	var curse: String = _old_drawn(list, dice, game.boss_last_drawn)
	game.boss_last_drawn = curse
	if bf._castable(curse):
		return curse
	var ahead := RandomNumberGenerator.new()
	ahead.seed = dice.seed
	ahead.state = dice.state
	var after: String = _old_drawn(list, ahead, curse)
	var others: Array = list.filter(func(c): return c != curse and bf._castable(c))
	if others.is_empty():
		return ""
	var free: Array = others.filter(func(c): return c != after)
	return (free if not free.is_empty() else others)[0]


func _test_other_draws() -> void:
	var BF = load("res://scripts/boss_fight.gd")
	var board: Board = make()
	fill(board, ["0 1 2 3 4 5", "1 2 3 4 5 0", "2 3 4 5 0 1", "3 4 5 0 1 2"])
	for god in ["ra", "anubis", "set", "horus"]:
		var bf = BF.new()
		bf.id = String(god)
		var g_new = FakeGame.new()
		g_new.board = board
		bf.game = g_new
		g_new.rng_curses.seed = 987654321
		var list_new: Array = []
		for i in 200:
			var c: String = bf.next_curse()
			list_new.append(c)
			g_new.boss_last_curse = c
		var g_old = FakeGame.new()
		g_old.board = board
		bf.game = g_old
		g_old.rng_curses.seed = 987654321
		var list_old: Array = []
		for i in 200:
			var c2: String = _old_next_curse(bf, g_old, String(god))
			list_old.append(c2)
			g_old.boss_last_curse = c2
		bf.free()
		check(list_new == list_old, "draw: %s's curses with a fixed seed are the same list as the old uniform draw" % String(god))
	board.free()


func _test_boss_wiring() -> void:
	var BF = load("res://scripts/boss_fight.gd")
	check(JourneyScript.CURSES.get("sobek", []) == ["tide_trade", "riptide", "ambush", "underwater"], "boss: Sobek has his 4 curses in the Journey")
	check(BF.LIVE_BOSSES.has("sobek"), "boss: Sobek is in the Endless draw")
	check(not BF.rivals("sobek").has("sobek"), "boss: Sobek is not his own rival")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20260101
	var sobek_drawn: bool = false
	for i in 300:
		if BF.draw_rival("ra", rng) == "sobek":
			sobek_drawn = true
	check(sobek_drawn, "boss: Sobek comes out of the Endless draw")
	check(BF.can_fight("sobek"), "boss: Sobek can fight")
	check(BF.CURSE_WEIGHTS == {"riptide": 4}, "boss: riptide weighs 4")
	var board: Board = make()
	fill(board, ["0 1 2 3 4 5", "5 4 3 2 1 0"])
	var bf = BF.new()
	bf.id = "sobek"
	var g = FakeGame.new()
	g.board = board
	bf.game = g
	check(bf._castable("underwater"), "boss: _castable asks the board rules of Sobek")
	bf.cast("riptide")
	check(g.sfx.is_empty() and bf.casting == "riptide" and is_equal_approx(bf.release_t, 0.3), "boss: Sobek casts with no sound of another god")
	bf._release()
	var sw := 0
	for r in [10, 11]:
		for c in 6:
			if board.grid[r][c] != null and board.grid[r][c].s == BoardScript.S.SWAP:
				sw += 1
	check(board.sobek.riptide_row() >= 0 and sw == 0, "boss: _release throws the riptide ball and no block slides yet")
	run_for(board, 0.5)
	sw = 0
	for r2 in [10, 11]:
		for c2 in 6:
			if board.grid[r2][c2] != null and board.grid[r2][c2].s == BoardScript.S.SWAP:
				sw += 1
	check(sw == 6, "boss: the ball lands and riptide slides the row")
	bf.casting = "underwater"
	bf._release()
	check(board.sobek._water_on, "boss: _release casts the curse named in casting")
	check(not bf._castable("underwater"), "boss: _castable is false while the curse is at work")
	bf.free()
	board.free()
