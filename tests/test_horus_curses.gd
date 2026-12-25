extends SceneTree
## Curses of Horus (GDD ?8.4, creator 2026-12-25): cross_bar, string_yank, set_doll, snare_string, the boss draw and save.
## Run through python tools/debug/dbg.py test horus_curses.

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


func make():
	var b = BoardScript.new()
	b.rng.seed = 77
	b._empty_grid()
	b.rise_speed = 0.0
	b.rise_held = true
	return b


func fill(b, rows: Array) -> void:
	for i in rows.size():
		var r: int = BoardScript.ROWS - rows.size() + i
		for c in 6:
			var ch: String = rows[i][c]
			b.grid[r][c] = null if ch == "." else b.new_block(int(ch))


func run_for(b, secs: float) -> void:
	var t := 0.0
	while t < secs - 0.0001:
		b.step(DT)
		t += DT


func _tap(b, cell: Vector2i) -> void:
	var p: Vector2 = b.cell_center(cell)
	b.press(p)
	b.release()


func _tap_drag(b, cell: Vector2i) -> void:
	var p: Vector2 = b.cell_center(cell)
	b.press(p)
	b.drag(p + Vector2(20, 0))
	b.release()


func _run() -> void:
	_test_cross_bar()
	_test_string_yank()
	_test_string_yank_match()
	_test_set_doll()
	_test_set_doll_shuffle_drop()
	_test_snare_string()
	_test_castable_and_journey()
	_test_save_fields()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_cross_bar() -> void:
	var b = make()
	b._empty_grid()
	var pa := Vector2i(0, 5)
	var pb := Vector2i(4, 10)
	var ba = b.new_block(0)
	var bb = b.new_block(1)
	b.grid[pa.y][pa.x] = ba
	b.grid[pb.y][pb.x] = bb
	check(b.can_cast_horus("cross_bar") and b.cast_cross_bar(), "cross_bar: cast ties the two plain blocks")
	var ca: Vector2i = b.set_block_cell(b.cross_a)
	var cb: Vector2i = b.set_block_cell(b.cross_b)
	check(b.cross_bar_count() == 1 and absf(b.cross_t - 5.0) < 0.001 and int(ba.cross_bar) == 1 and int(bb.cross_bar) == 1, "cross_bar: ties 2 distant blocks for 5 s and marks both")
	check(maxi(absi(ca.x - cb.x), absi(ca.y - cb.y)) >= 2, "cross_bar: the two tied blocks are distant")
	check(b.try_swap(5, 0), "cross_bar: one tied block moves to the right")
	check(is_same(b.grid[5][1], ba) and is_same(b.grid[10][5], bb), "cross_bar: moving one tied block moves the other along the same direction")
	b._update_swaps(1.0)
	b.grid[5][0] = b.new_block(0)
	b.grid[5][2] = b.new_block(0)
	b._start_matches()
	check(b.cross_bar_count() == 0 and int(ba.cross_bar) == 0 and int(bb.cross_bar) == 0, "cross_bar: matching either block cuts the string")
	b.free()
	var bt = make()
	fill(bt, ["012345", "123450", "234501", "345012"])
	check(bt.cast_cross_bar(), "cross_bar: cast on a full board")
	run_for(bt, 4.9)
	check(bt.cross_bar_count() == 1, "cross_bar: still tied before 5 s")
	run_for(bt, 0.2)
	check(bt.cross_bar_count() == 0 and bt.cross_t == 0.0, "cross_bar: the string ends after 5 s")
	bt.free()


func _test_string_yank() -> void:
	var b = make()
	b._empty_grid()
	var cells := [Vector2i(0, 11), Vector2i(2, 11), Vector2i(4, 11), Vector2i(5, 11)]
	for i in 4:
		var blk = b.new_block(i)
		b.grid[cells[i].y][cells[i].x] = blk
	check(b.can_cast_horus("string_yank") and b.cast_string_yank(), "string_yank: cast lifts 2 pairs of non-negative blocks")
	check(b.string_yank_count() == 2 and absf(b.yank_t - 2.0) < 0.001, "string_yank: 2 pairs for 2 s")
	var blocks := []
	var old_cells := []
	var all_marked := true
	for pair in b.yank_pairs:
		blocks.append([pair[0], pair[1]])
		old_cells.append([b.set_block_cell(pair[0]), b.set_block_cell(pair[1])])
		all_marked = all_marked and int(pair[0].yank) == 1 and int(pair[1].yank) == 1
	check(all_marked, "string_yank: every lifted block is marked yank 1")
	run_for(b, 1.9)
	check(b.string_yank_count() == 2, "string_yank: no pair swaps before 2 s")
	run_for(b, 0.2)
	var swapped_ok: bool = b.string_yank_count() == 0 and b.yank_t == 0.0
	for i in blocks.size():
		swapped_ok = swapped_ok and b.set_block_cell(blocks[i][0]) == old_cells[i][1] and b.set_block_cell(blocks[i][1]) == old_cells[i][0]
		swapped_ok = swapped_ok and int(blocks[i][0].yank) == 0 and int(blocks[i][1].yank) == 0
	check(swapped_ok, "string_yank: when time runs out each unresolved pair swaps remotely and clears its mark")
	b.free()


func _test_string_yank_match() -> void:
	var bm = make()
	bm._empty_grid()
	var m_cells := [Vector2i(0, 11), Vector2i(2, 11), Vector2i(4, 11), Vector2i(5, 11)]
	for i in 4:
		bm.grid[m_cells[i].y][m_cells[i].x] = bm.new_block(i)
	check(bm.cast_string_yank(), "string_yank: cast for the matched-block check")
	var chosen_blk = bm.yank_pairs[0][0]
	var with_tag := -1
	for i in bm.yank_pairs.size():
		if is_same(bm.yank_pairs[i][0], chosen_blk) or is_same(bm.yank_pairs[i][1], chosen_blk):
			with_tag = i
			break
	check(with_tag >= 0, "string_yank: the chosen block belongs to a pair")
	var ccell: Vector2i = bm.set_block_cell(chosen_blk)
	var sym := int(chosen_blk.t)
	bm.grid[10][ccell.x] = bm.new_block(sym)
	bm.grid[9][ccell.x] = bm.new_block(sym)
	bm._start_matches()
	check(bm.string_yank_count() == 1, "string_yank: a block matched before 2 s saves its pair from swapping")
	var remaining: Array = bm.yank_pairs[0]
	var rc0: Vector2i = bm.set_block_cell(remaining[0])
	var rc1: Vector2i = bm.set_block_cell(remaining[1])
	run_for(bm, 2.1)
	check(bm.string_yank_count() == 0 and bm.set_block_cell(remaining[0]) == rc1 and bm.set_block_cell(remaining[1]) == rc0, "string_yank: only the unmatched pair swaps remotely")
	bm.free()


func _test_set_doll() -> void:
	var b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	check(b.can_cast_horus("set_doll") and b.cast_set_doll(), "set_doll: descends on 1 non-negative block")
	var cell: Vector2i = b.doll_cell
	var tgt = b.doll_block
	check(b.set_doll_count() == 1 and b.doll_strings_left() == 3 and int(tgt.doll) == 3 and absf(float(tgt.doll_t) - 3.0) < 0.001, "set_doll: 3 strings and a 3 s shuffle clock")
	check(b.set_block_cell(tgt) == cell, "set_doll: the block stays under the doll")
	var pos: Vector2 = b.cell_center(cell)
	b.press(pos)
	b.drag(pos + Vector2(BoardScript.CELL, 0.0))
	b.release()
	check(b.set_block_cell(tgt) == cell and b.doll_strings_left() == 3, "set_doll: the doll blocks drag and counts no tap")
	_tap_drag(b, cell)
	check(b.doll_strings_left() == 3, "set_doll: a drag over the doll is not a tap")
	_tap(b, cell)
	check(b.doll_strings_left() == 2 and int(tgt.doll) == 2 and int(tgt.doll_taps) == 1, "set_doll: 1 tap cuts 1 of the 3 strings")
	_tap(b, cell)
	check(b.doll_strings_left() == 1 and int(tgt.doll) == 1, "set_doll: 2 taps cut 2 strings")
	_tap(b, cell)
	check(b.set_doll_count() == 0 and int(tgt.doll) == 0 and int(tgt.doll_taps) == 0, "set_doll: the 3rd tap drops the doll and frees the block")
	b.free()


func _test_set_doll_shuffle_drop() -> void:
	var b = make()
	b._empty_grid()
	var target = b.new_block(4)
	b.grid[5][2] = target
	check(b.cast_set_doll(), "set_doll: cast on one block")
	var tc: Vector2i = b.doll_cell
	var nbs := []
	for i in 4:
		var d: Vector2i = BoardScript.MUMMY_DIRS[i]
		var nb = b.new_block(i % 3)
		nb.t = i
		b.grid[tc.y + d.y][tc.x + d.x] = nb
		nbs.append(nb)
	var before_syms := []
	for nb in nbs:
		before_syms.append(int(nb.t))
	b._update_set_doll(2.9)
	var unchanged := true
	for i in nbs.size():
		unchanged = unchanged and int(nbs[i].t) == int(before_syms[i])
	check(unchanged, "set_doll: neighbours do not change before 3 s")
	b._update_set_doll(0.2)
	var after_syms := []
	var changed := false
	for i in nbs.size():
		after_syms.append(int(nbs[i].t))
		if int(nbs[i].t) != int(before_syms[i]):
			changed = true
	var sorted_before := before_syms.duplicate()
	var sorted_after := after_syms.duplicate()
	sorted_before.sort()
	sorted_after.sort()
	check(sorted_before == sorted_after and changed and b.find_matches().is_empty(), "set_doll: every 3 s it shuffles the symbols of its 4 orthogonal plain neighbours without a match")
	check(absf(b.doll_t - 3.0) < 0.001 and int(target.doll) == 3, "set_doll: the shuffle restarts the 3 s clock and keeps the strings")
	b.free()
	var bd = make()
	bd._empty_grid()
	var dt = bd.new_block(4)
	bd.grid[5][2] = dt
	check(bd.cast_set_doll(), "set_doll: cast for the adjacent-match drop")
	bd.grid[5][3] = bd.new_block(0)
	bd.grid[5][4] = bd.new_block(0)
	bd.grid[5][5] = bd.new_block(0)
	bd._start_matches()
	check(bd.set_doll_count() == 0 and int(dt.doll) == 0, "set_doll: an orthogonal adjacent match drops it at once")
	bd.free()


func _test_snare_string() -> void:
	var b = make()
	b._empty_grid()
	for c in 6:
		b.grid[11][c] = b.new_block(c)
	check(b.can_cast_horus("snare_string") and b.cast_snare_string(), "snare_string: stretches a string between 2 aligned ends")
	check(b.snare_string_count() == 1 and absf(b.snare_t - 4.0) < 0.001, "snare_string: lasts 4 s")
	var ends: Array = b.snare_ends()
	var mids: Array = b.snare_mid.duplicate()
	check(ends.size() == 2 and mids.size() >= 2 and mids.size() <= 3, "snare_string: spans 2-3 plain blocks between the ends")
	var marked_ok: bool = int(b.snare_a.snare) == 1 and int(b.snare_b.snare) == 1
	for m in mids:
		marked_ok = marked_ok and int(m.snare) == 2
	check(marked_ok, "snare_string: ends and middle blocks carry snare 1 and 2")
	run_for(b, 3.9)
	check(b.snare_string_count() == 1 and String(mids[0].sp) == "", "snare_string: still plain before 4 s")
	run_for(b, 0.2)
	var all_stone: bool = b.snare_string_count() == 0
	for m in mids:
		all_stone = all_stone and (String(m.sp) == "scale" or m.sp == "scale") and int(m.get("snare", 0)) == 0
	check(all_stone, "snare_string: when time expires the blocks in between turn into stones (scale) and the string ends")
	b.free()
	var bs = make()
	bs._empty_grid()
	for c in 6:
		bs.grid[11][c] = bs.new_block(c)
	check(bs.cast_snare_string(), "snare_string: cast for the snapped check")
	var end_cells: Array = bs.snare_ends()
	var snap_mids: Array = bs.snare_mid.duplicate()
	var ea: Vector2i = end_cells[0]
	var ea_blk = bs.grid[ea.y][ea.x]
	var sym: int = int(ea_blk.t)
	bs.grid[ea.y - 1][ea.x] = bs.new_block(sym)
	bs.grid[ea.y - 2][ea.x] = bs.new_block(sym)
	bs._start_matches()
	var saved_plain := true
	for m in snap_mids:
		saved_plain = saved_plain and String(m.sp) == ""
	check(bs.snare_string_count() == 0 and bs.last_match_snare_points == 200 and is_equal_approx(bs.apply_match_bonuses(30.0), 230.0), "snare_string: matching an end before 4 s cuts it and gives +200 points (30 -> 230)")
	check(saved_plain, "snare_string: snapping saves the blocks in between")
	bs.free()
	var bb = make()
	bb._empty_grid()
	var e0 = bb.new_block(0)
	bb.grid[11][0] = e0
	bb.grid[11][4] = bb.new_block(1)
	bb.grid[11][1] = bb.new_block(2)
	var bad_mid = bb.new_block(3)
	bad_mid.sp = "mummy"
	bb.grid[11][2] = bad_mid
	bb.grid[11][3] = bb.new_block(4)
	check(not bb.can_cast_horus("snare_string") and not bb.cast_snare_string(), "snare_string: needs plain blocks in between (a negative block blocks it)")
	bb.free()


func _test_castable_and_journey() -> void:
	var J = load("res://scripts/journey.gd")
	var BF = load("res://scripts/boss_fight.gd")
	var b = make()
	check(not b.can_cast_horus("cross_bar") and not b.can_cast_horus("string_yank") and not b.can_cast_horus("set_doll") and not b.can_cast_horus("snare_string"), "nothing: on an empty board his curses have nothing to act on")
	check(not b.cast_cross_bar() and not b.cast_string_yank() and not b.cast_set_doll() and not b.cast_snare_string(), "nothing: casting refuses without targets")
	b.free()
	b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	check(b.can_cast_horus("cross_bar") and b.can_cast_horus("string_yank") and b.can_cast_horus("set_doll") and b.can_cast_horus("snare_string"), "all four Horus curses are castable on a plain board")
	var one = make()
	one._empty_grid()
	one.grid[11][0] = one.new_block(0)
	check(one.can_cast_horus("set_doll") and not one.can_cast_horus("cross_bar") and not one.can_cast_horus("string_yank") and not one.can_cast_horus("snare_string"), "one block: only set_doll has a target")
	one.free()
	check(J.CURSES.get("horus", []) == ["cross_bar", "string_yank", "set_doll", "snare_string"], "Journey.CURSES holds Horus's four curses")
	check(BF.can_fight("horus") and not J.BOSSES.has("horus"), "Horus can fight; Journey rivals are unchanged")
	check(not ("horus" in BF.LIVE_BOSSES) and "set" in BF.LIVE_BOSSES and "ra" in BF.LIVE_BOSSES and "anubis" in BF.LIVE_BOSSES, "Horus stays out of LIVE_BOSSES (the random Endless draw)")
	var ra_rivals: Array = BF.rivals("ra")
	var horus_rivals: Array = BF.rivals("horus")
	check("set" in ra_rivals and "anubis" in ra_rivals and not ("horus" in ra_rivals), "Horus never enters Ra's Endless rivals")
	check("ra" in horus_rivals and "anubis" in horus_rivals and "set" in horus_rivals and not ("horus" in horus_rivals), "as a player Horus draws only the live boss gods")
	var dice := RandomNumberGenerator.new()
	dice.seed = 42
	var got := {}
	var never_horus := true
	for i in 120:
		var id: String = BF.draw_rival("ra", dice)
		never_horus = never_horus and id != "horus"
		got[id] = true
	check(never_horus and got.has("set") and got.has("anubis"), "the Endless draw can pick Set but never Horus")
	b.clear_horus_curses()
	check(b.cross_bar_count() == 0 and b.string_yank_count() == 0 and b.set_doll_count() == 0 and b.snare_string_count() == 0, "clear_horus_curses leaves every board at rest")
	b.free()


func _test_save_fields() -> void:
	var b = make()
	var blk = b.new_block(2)
	blk.doll = 3
	blk.doll_t = 2.35
	blk.doll_taps = 1
	blk.cross_bar = 1
	blk.yank = 1
	blk.snare = 2
	blk.puppet = 1
	blk.puppet_lv = 2
	blk.mimics = 4
	blk.pulled = true
	var back = RunState._block_from_dict(b, JSON.parse_string(JSON.stringify(RunState._block_to_dict(blk))))
	check(int(back.get("doll", 0)) == 3 and is_equal_approx(float(back.get("doll_t", 0.0)), 2.35) and int(back.get("doll_taps", 0)) == 1, "blocks: doll, doll_t and doll_taps are saved with the block")
	check(int(back.get("cross_bar", 0)) == 1 and int(back.get("yank", 0)) == 1 and int(back.get("snare", 0)) == 2, "blocks: cross_bar, yank and snare marks are saved with the block")
	check(int(back.get("puppet", 0)) == 1 and int(back.get("puppet_lv", 0)) == 2 and int(back.get("mimics", 0)) == 4 and bool(back.get("pulled", false)), "blocks: puppet, mimics and pulled are saved with the block")
	var old = RunState._block_from_dict(b, {"t": 1, "sp": ""})
	check(int(old.get("doll", -1)) == 0 and int(old.get("cross_bar", -1)) == 0 and int(old.get("yank", -1)) == 0 and int(old.get("snare", -1)) == 0 and int(old.get("puppet", -1)) == 0 and not bool(old.get("pulled", false)), "an old save block loads with the Horus fields at rest")
	b.free()
	var bs = make()
	fill(bs, ["012345", "123450", "234501", "345012"])
	bs.cross_a = bs.grid[8][0]
	bs.cross_b = bs.grid[8][5]
	bs.cross_t = 2.5
	bs._set_block_field(bs.cross_a, "cross_bar", 1)
	bs._set_block_field(bs.cross_b, "cross_bar", 1)
	bs.yank_pairs = [[bs.grid[9][0], bs.grid[9][1]], [bs.grid[9][2], bs.grid[9][3]]]
	bs.yank_t = 1.5
	for pair in bs.yank_pairs:
		bs._set_block_field(pair[0], "yank", 1)
		bs._set_block_field(pair[1], "yank", 1)
	bs.doll_block = bs.grid[10][2]
	bs.doll_cell = Vector2i(2, 10)
	bs.doll_strings = 2
	bs.doll_t = 1.2
	bs.doll_taps = 1
	bs._set_block_field(bs.doll_block, "doll", 2)
	bs._set_block_field(bs.doll_block, "doll_t", 1.2)
	bs._set_block_field(bs.doll_block, "doll_taps", 1)
	bs.snare_a = bs.grid[11][0]
	bs.snare_b = bs.grid[11][4]
	bs.snare_mid = [bs.grid[11][1], bs.grid[11][2], bs.grid[11][3]]
	bs.snare_t = 3.0
	bs._set_block_field(bs.snare_a, "snare", 1)
	bs._set_block_field(bs.snare_b, "snare", 1)
	for m in bs.snare_mid:
		bs._set_block_field(m, "snare", 2)
	var state: Dictionary = JSON.parse_string(JSON.stringify(bs.horus_save_state()))
	var bs2 = make()
	fill(bs2, ["012345", "123450", "234501", "345012"])
	bs2.horus_restore_state(state)
	check(bs2.cross_bar_count() == 1 and absf(bs2.cross_t - 2.5) < 0.001 and bs2.set_block_cell(bs2.cross_a) == Vector2i(0, 8) and bs2.set_block_cell(bs2.cross_b) == Vector2i(5, 8), "save: cross_bar tie and timer come back")
	check(bs2.string_yank_count() == 2 and absf(bs2.yank_t - 1.5) < 0.001 and bs2.set_block_cell(bs2.yank_pairs[0][0]) == Vector2i(0, 9) and bs2.set_block_cell(bs2.yank_pairs[1][1]) == Vector2i(3, 9), "save: both yanked pairs and timer come back")
	check(bs2.set_doll_count() == 1 and bs2.doll_strings_left() == 2 and int(bs2.doll_block.doll_taps) == 1 and bs2.doll_cell == Vector2i(2, 10) and absf(bs2.doll_t - 1.2) < 0.001, "save: the doll, its strings, taps and timer come back")
	check(bs2.snare_string_count() == 1 and absf(bs2.snare_t - 3.0) < 0.001 and bs2.set_block_cell(bs2.snare_a) == Vector2i(0, 11) and bs2.set_block_cell(bs2.snare_b) == Vector2i(4, 11) and bs2.snare_mid_cells() == [Vector2i(1, 11), Vector2i(2, 11), Vector2i(3, 11)], "save: snare ends, middle blocks and timer come back")
	bs2.horus_restore_state({})
	check(bs2.cross_bar_count() == 0 and bs2.string_yank_count() == 0 and bs2.set_doll_count() == 0 and bs2.snare_string_count() == 0, "an old save without Horus state loads with every curse at rest")
	bs.free()
	bs2.free()


