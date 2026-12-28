extends SceneTree
## Red mummy block tests. Run:
## godot --headless --path . -s res://tests/test_mummy.gd

const BoardScript = preload("res://scripts/board.gd")
const SpellCtrl = preload("res://scripts/spells/spell_controller.gd")
const DataScript = preload("res://scripts/data.gd")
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


func make():
	var b = BoardScript.new()
	b.rng.seed = 7
	b._empty_grid()
	b.rise_speed = 0.0
	return b


func run_for(b, secs: float) -> void:
	var t := 0.0
	while t < secs:
		b.step(DT)
		t += DT


func place(b, r: int, c: int, t: int):
	var blk = b.new_block(t)
	b.grid[r][c] = blk
	return blk


func place_mummy(b, r: int, c: int, t: int = 0):
	var m = b.new_block(t)
	m.sp = "mummy"
	b.grid[r][c] = m
	return m


func fill_no_match(b, from_row: int) -> void:
	for r in range(from_row, b.ROWS):
		for c in b.COLS:
			place(b, r, c, (r + 2 * c) % 5)


func mummies_in(b) -> Array:
	var out := []
	for r in b.ROWS:
		for c in b.COLS:
			var blk = b.grid[r][c]
			if blk != null and blk.sp == "mummy":
				out.append(Vector2i(c, r))
	return out


func _init() -> void:
	test_drop_and_no_match()
	test_not_swappable_by_player()
	test_taps_break_mummy()
	test_match_adjacency()
	test_cascade_adjacent_mummy()
	test_destroy_cells_and_spells()
	test_auto_move_timer_and_swaps()
	test_anti_match_ai()
	test_swap_partner_rules()
	test_wave_schedule()
	test_mummy_path_timeout()
	test_walking_mummies_material()
	test_walking_metal_crush_on_fall()
	test_walking_sand_steps_wear()
	test_walking_sand_fall_crush()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func test_drop_and_no_match() -> void:
	var b = make()
	fill_no_match(b, 8)
	check(b.find_matches().is_empty(), "mummy: drop board has no ready match")
	var made: int = b.drop_mummies(3)
	check(made == 3 and b.mummy_count() == 3, "mummy: drop_mummies(3) creates 3 mummies")
	var found: Array = mummies_in(b)
	var all_entering := found.size() == 3
	for p in found:
		var blk = b.grid[p.y][p.x]
		if blk.fy >= 0.0 or blk.s != b.S.IDLE:
			all_entering = false
		if absf(blk.fy - (-b.CELL * float(p.y + 2))) > 0.01:
			all_entering = false
	check(all_entering, "mummy: dropped mummies start with fy = -CELL * (r + 2), idle, entering from above")
	run_for(b, 1.2)
	var settled := true
	for p in found:
		var blk = b.grid[p.y][p.x]
		if blk == null or blk.sp != "mummy" or blk.s != b.S.IDLE or blk.fy != 0.0:
			settled = false
		if p.y != 7 or b.grid[p.y + 1][p.x] == null:
			settled = false
	check(settled and b.mummy_count() == 3, "mummy: after falling they settle idle on top of the stack (row 7)")
	check(b.find_matches().is_empty(), "mummy: dropped mummies never form matches")
	b.free()

	# Three aligned mummies (row and column) never match and are not counted as symbols.
	var b2 = make()
	fill_no_match(b2, 6)
	place_mummy(b2, 11, 0)
	place_mummy(b2, 11, 1)
	place_mummy(b2, 11, 2)
	place_mummy(b2, 8, 4)
	place_mummy(b2, 9, 4)
	place_mummy(b2, 10, 4)
	check(b2.find_matches().is_empty(), "mummy: a horizontal or vertical line of 3 mummies is ignored by find_matches")
	var normal_count := 0
	for r in range(6, 12):
		for c in 6:
			var blk = b2.grid[r][c]
			if blk != null and blk.sp != "mummy":
				normal_count += 1
	var count_sum := 0
	for n in b2.idle_counts():
		count_sum += int(n)
	check(count_sum == normal_count, "mummy: idle_counts excludes mummies (%d vs %d)" % [count_sum, normal_count])
	b2.free()


func test_not_swappable_by_player() -> void:
	var b = make()
	fill_no_match(b, 6)
	var m = place_mummy(b, 10, 2)
	var left_blk = b.grid[10][1]
	var right_blk = b.grid[10][3]
	var up_blk = b.grid[9][2]
	check(not b._swappable(m), "mummy: _swappable is false for a mummy")
	check(not b.try_swap(10, 2), "mummy: player cannot swap a mummy to the right")
	check(not b.try_swap(10, 1), "mummy: player cannot swap a block with a mummy on its right")
	b.allow_vertical_swap = true
	check(not b.try_swap_vertical(10, 2, 1), "mummy: player cannot swap a mummy vertically down")
	check(not b.try_swap_vertical(10, 2, -1), "mummy: player cannot swap a mummy vertically up")
	b.allow_vertical_swap = false
	check(b.grid[10][2] == m and b.grid[10][1] == left_blk and b.grid[10][3] == right_blk and b.grid[9][2] == up_blk,
		"mummy: rejected swaps leave the grid untouched")
	check(not b.move_pending(), "mummy: rejected swaps do not register a player move")
	var fo: Array = b.find_matchable_cells()
	check(not fo.has(Vector2i(2, 10)), "mummy: find_matchable_cells ignores the mummy cell")
	b.free()


func test_taps_break_mummy() -> void:
	var b = make()
	var above = place(b, 10, 3, 2)
	var m = place_mummy(b, 11, 3)
	b.running = true
	var hit_log := []
	var removed := []
	b.mummy_hit.connect(func(cell, hits, broken): hit_log.append([cell, hits, broken]))
	b.mummies_removed.connect(func(cells, reason): removed.append([cells.duplicate(), reason]))
	var pos := Vector2(3 * b.CELL + 40, 11 * b.CELL + 40 - b.rise_offset)
	check(b.MUMMY_HITS == 5 and b.ROCK_HITS == 10, "mummy: MUMMY_HITS is 5 and ROCK_HITS stays 10")
	b.press(pos)
	check(b.drag_active and b.grid[11][3] == m and m.hits == 0, "mummy: press starts a drag without counting the tap")
	b.release()
	for i in 3:
		b.press(pos)
		b.release()
	check(b.grid[11][3] == m and m.hits == 4 and m.s == b.S.IDLE, "mummy: survives 4 taps with hits == 4")
	check(not b.drag_active, "mummy: the drag ends on release")
	check(hit_log.size() == 4 and hit_log[3][0] == Vector2i(3, 11) and hit_log[3][1] == 4 and hit_log[3][2] == false,
		"mummy: each tap emits mummy_hit with the hit count, not broken yet")
	check(m.pop > 0.0, "mummy: tap gives pop feedback")
	check(removed.is_empty(), "mummy: no removal signal before the fifth tap")
	b.press(pos)
	check(b.grid[11][3] == m and m.hits == 4, "mummy: the press alone does not count the fifth tap")
	b.release()
	check(b.grid[11][3] == null, "mummy: the 5th tap (release without dragging) removes it from the grid")
	check(hit_log.size() == 5 and hit_log[4][1] == 5 and hit_log[4][2] == true, "mummy: 5th tap emits mummy_hit broken")
	check(removed.size() == 1 and removed[0][1] == "tap" and removed[0][0].has(Vector2i(3, 11)),
		"mummy: 5th tap emits mummies_removed with reason tap")
	run_for(b, 1.2)
	check(b.grid[11][3] == above and b.grid[11][3] != null and b.grid[11][3].s == b.S.IDLE,
		"mummy: the block above falls into the gap after the break")
	b.free()

	# Taps only work on an idle mummy (falling/clearing/swapping are ignored, like the rock).
	var states := [["FALL", BoardScript.S.FALL], ["CLEAR", BoardScript.S.CLEAR], ["SWAP", BoardScript.S.SWAP]]
	for entry in states:
		var b2 = make()
		fill_no_match(b2, 6)
		var m2 = place_mummy(b2, 10, 2)
		m2.s = entry[1]
		m2.timer = 5.0
		b2.tap_mummy(Vector2i(2, 10))
		check(m2.hits == 0, "mummy: tap ignored while state is " + String(entry[0]))
		b2.free()

	# Dragging a mummy into the empty cell beside it slides it and is never a tap; a refused drag counts no tap either.
	var d = make()
	d.running = true
	var dm = place_mummy(d, 11, 3)
	d.press(d.cell_center(Vector2i(3, 11)))
	d.drag(d.cell_center(Vector2i(4, 11)))
	d.release()
	check(d.grid[11][4] == dm and int(dm.hits) == 0, "mummy: a drag into the empty cell slides it and counts no tap")
	d.free()

	var r = make()
	r.running = true
	var rm = place_mummy(r, 11, 3)
	place(r, 11, 4, 2)
	r.press(r.cell_center(Vector2i(3, 11)))
	r.drag(r.cell_center(Vector2i(4, 11)))
	r.release()
	check(r.grid[11][3] == rm and int(rm.hits) == 0, "mummy: a refused drag counts no tap")
	r.free()

	var s = make()
	s.running = true
	var sm = place_mummy(s, 11, 2)
	s.press(s.cell_center(Vector2i(2, 11)))
	check(s.drag_active and int(sm.hits) == 0, "mummy: press starts a drag without counting the tap")
	s.release()
	check(not s.drag_active and int(sm.hits) == 1 and s.grid[11][2] == sm, "mummy: press + release = one tap")
	s.free()

	# A mummy held by the finger that walks by itself: the press counts the tap first, then the drag is dropped and it walks.
	var w = make()
	w.running = true
	var wm = place_mummy(w, 11, 2)
	var wp = place(w, 11, 3, 1)
	w.rng.seed = 123
	var walked := []
	w.mummy_moved.connect(func(from, to): walked.append([from, to]))
	w.press(w.cell_center(Vector2i(2, 11)))
	check(w.drag_active and int(wm.hits) == 0, "mummy walk: press holds the mummy")
	wm.mummy_t = w.MUMMY_CYCLE - 0.01
	w.step(DT)
	check(walked.size() == 1 and walked[0] == [Vector2i(2, 11), Vector2i(3, 11)] and w.grid[11][3] == wm and w.grid[11][2] == wp,
		"mummy walk: the held mummy counts the tap, lets go and walks to its neighbour")
	check(int(wm.hits) == 1 and not w.drag_active and w._seal_tap_cell.x < 0, "mummy walk: the finger no longer holds the mummy or the neighbour")
	w.release()
	check(int(wm.hits) == 1, "mummy walk: the later release does not count another tap")
	w.free()

	# Held mummy that was already dragged: just drop the drag and walk, with no tap.
	var g = make()
	g.running = true
	var gm = place_mummy(g, 11, 2)
	var gp = place(g, 11, 4, 1)
	g.press(g.cell_center(Vector2i(2, 11)))
	g.drag(g.cell_center(Vector2i(3, 11)))
	check(g.grid[11][3] == gm and g.drag_active and g._seal_tap_moved, "mummy walk: the finger drags the mummy into the empty cell")
	for i in 20:
		g.step(DT)
	var gwalked := []
	g.mummy_moved.connect(func(from, to): gwalked.append([from, to]))
	gm.mummy_t = g.MUMMY_CYCLE - 0.01
	g.step(DT)
	check(gwalked.size() == 1 and g.grid[11][4] == gm and g.grid[11][3] == gp and not g.drag_active,
		"mummy walk: an already dragged mummy drops the drag and walks without a tap")
	check(int(gm.hits) == 0 and g._seal_tap_cell.x < 0, "mummy walk: the dragged mummy takes no tap")
	g.release()
	check(int(gm.hits) == 0, "mummy walk: release after the drag adds no tap")
	g.free()

	# If the tap of the held mummy breaks it, it does not walk.
	var k = make()
	k.running = true
	var km = place_mummy(k, 11, 2)
	place(k, 11, 3, 1)
	km.hits = k.MUMMY_HITS - 1
	var kwalked := []
	k.mummy_moved.connect(func(from, to): kwalked.append([from, to]))
	k.press(k.cell_center(Vector2i(2, 11)))
	km.mummy_t = k.MUMMY_CYCLE - 0.01
	k.step(DT)
	check(k.grid[11][2] == null and kwalked.is_empty() and not k.drag_active and k._seal_tap_cell.x < 0,
		"mummy walk: the fifth tap breaks the held mummy and it does not walk")
	k.release()
	k.free()


func test_match_adjacency() -> void:
	for n in [3, 4, 5]:
		var b = make()
		# Bottom row: n zeros (the match) then distinct non-matching tail cells.
		for c in n:
			place(b, 11, c, 0)
		for c in range(n, 6):
			place(b, 11, c, c - n + 1)
		var m = place_mummy(b, 10, 0)
		# A far mummy on column 5, supported by a normal block at (10,5).
		place(b, 10, 5, 4)
		var far = place_mummy(b, 9, 5)
		check(b.find_matches().size() == n, "mummy: board has exactly the horizontal match of %d" % n)
		var clears := []
		var destroyed := []
		var removed := []
		b.blocks_cleared.connect(func(cnt, lvl, pow, _center, _sym): clears.append([cnt, lvl, pow]))
		b.cells_destroyed.connect(func(cnt, syms, _rads, _src, is_match, _center): destroyed.append([cnt, syms.duplicate(), is_match]))
		b.mummies_removed.connect(func(cells, reason): removed.append([cells.duplicate(), reason]))
		run_for(b, 1.2)
		check(clears.size() == 1 and clears[0][0] == n and clears[0][1] == 1,
			"mummy: match of %d counts only its %d normal blocks" % [n, n])
		check(destroyed.size() == 1 and destroyed[0][0] == n and destroyed[0][1] == {0: n} and destroyed[0][2] == true,
			"mummy: match of %d tally/points exclude the mummy" % n)
		check(removed.size() == 1 and removed[0][1] == "match" and removed[0][0] == [Vector2i(0, 10)],
			"mummy: match of %d removes the orthogonally adjacent mummy (reason match)" % n)
		check(b.grid[10][0] == null and b.grid[9][5] == far and far.sp == "mummy" and b.mummy_count() == 1,
			"mummy: match of %d leaves the far mummy untouched" % n)
		check(not b.last_clear_from_move and b.find_matches().is_empty(),
			"mummy: match of %d is not a player move and leaves no stray match" % n)
		b.free()

	# Multiple adjacent mummies are all removed together by one match (single mummies_removed batch).
	var bm = make()
	for c in 6:
		place(bm, 11, c, [0, 0, 0, 1, 2, 3][c])
	var mm1 = place_mummy(bm, 10, 0)
	var mm2 = place_mummy(bm, 10, 2)
	var mrem := []
	bm.mummies_removed.connect(func(cells, reason): mrem.append([cells.duplicate(), reason]))
	check(bm.find_matches().size() == 3, "mummy: multi-mummy board has only the trio")
	run_for(bm, 1.2)
	var cells0: Array = mrem[0][0] if mrem.size() == 1 else []
	check(mrem.size() == 1 and mrem[0][1] == "match" and cells0.size() == 2
		and cells0.has(Vector2i(0, 10)) and cells0.has(Vector2i(2, 10)),
		"mummy: one match removes every orthogonally adjacent mummy in a single mummies_removed signal")
	check(bm.grid[10][0] == null and bm.grid[10][2] == null and bm.mummy_count() == 0,
		"mummy: both adjacent mummies leave the grid")
	bm.free()

	# Diagonal neighbour is NOT removed.
	var bd = make()
	place(bd, 11, 0, 0); place(bd, 11, 1, 0); place(bd, 11, 2, 0)
	place(bd, 11, 3, 1); place(bd, 11, 4, 2); place(bd, 11, 5, 3)
	var diag = place_mummy(bd, 10, 3)
	var removed_d := []
	var clears_d := []
	bd.mummies_removed.connect(func(cells, reason): removed_d.append([cells.duplicate(), reason]))
	bd.blocks_cleared.connect(func(cnt, _lvl, _pow, _center, _sym): clears_d.append(cnt))
	check(bd.find_matches().size() == 3, "mummy: diagonal test board has only the trio")
	run_for(bd, 1.2)
	check(clears_d.size() == 1 and clears_d[0] == 3, "mummy: diagonal test trio still clears normally")
	check(removed_d.is_empty() and bd.grid[10][3] == diag and diag.sp == "mummy",
		"mummy: a mummy diagonal to the match is not removed")
	bd.free()


func test_cascade_adjacent_mummy() -> void:
	# First match clears the 1 trio; the 2 above falls and forms a x2 chain trio next to the mummy, which clears.
	var b = make()
	var bottom := [2, 2, 1, 1, 1, 3]
	for c in 6:
		place(b, 11, c, bottom[c])
	var m = place_mummy(b, 10, 0)
	place(b, 10, 2, 2)
	var clears := []
	var removed := []
	b.blocks_cleared.connect(func(cnt, lvl, _pow, _center, _sym): clears.append([cnt, lvl]))
	b.mummies_removed.connect(func(cells, reason): removed.append([cells.duplicate(), reason]))
	check(b.find_matches().size() == 3, "mummy: cascade board starts with only the first trio")
	run_for(b, 2.5)
	check(clears.size() >= 2 and clears[0] == [3, 1] and clears[1][1] == 2,
		"mummy: cascade match still counts as chain x2 (%s)" % str(clears))
	check(removed.size() == 1 and removed[0][1] == "match" and removed[0][0] == [Vector2i(0, 10)] and b.grid[10][0] == null,
		"mummy: a cascade match also removes the adjacent mummy")
	b.free()


func test_destroy_cells_and_spells() -> void:
	# Direct mixed destroy: mummy counts as destroyed, excludes its hidden symbol from the tally, no crash.
	var b = make()
	fill_no_match(b, 6)
	b.grid[10][0].t = 0
	var m = place_mummy(b, 10, 2, 4)
	m.t = 4
	var removed := []
	var destroyed_sig := []
	b.mummies_removed.connect(func(cells, reason): removed.append([cells.duplicate(), reason]))
	b.cells_destroyed.connect(func(cnt, syms, _rads, _src, is_match, _center): destroyed_sig.append([cnt, syms.duplicate(), is_match]))
	var destroyed: int = b.destroy_cells([Vector2i(0, 10), Vector2i(2, 10)], "sun_beam", false)
	check(destroyed == 2, "mummy: destroy_cells counts a targeted mummy as destroyed (2 of 2)")
	run_for(b, BoardScript.CLEAR_TIME + BoardScript.CLEAR_STAGGER + 0.1)
	check(removed.size() == 1 and removed[0][1] == "power" and removed[0][0] == [Vector2i(2, 10)],
		"mummy: destroy_cells removes the mummy with reason power")
	check(b.mummy_count() == 0, "mummy: targeted mummy leaves the board after the clear timer")
	check(not destroyed_sig.is_empty() and destroyed_sig[0][0] == 2 and destroyed_sig[0][1] == {0: 1}
		and int(destroyed_sig[0][1].get(4, 0)) == 0,
		"mummy: destroyed tally keeps normal symbols and never adds the mummy hidden symbol")
	b.free()

	# Contrast: Apep's scale in destroy_cells still cracks instead of being destroyed.
	var bs = make()
	fill_no_match(bs, 6)
	bs.grid[10][1].sp = "scale"
	var destroyed_scale: int = bs.destroy_cells([Vector2i(1, 10)], "sun_beam", false)
	check(destroyed_scale == 0 and bs.grid[10][1].sp == "", "mummy: scale still cracks instead of being destroyed")
	bs.free()

	# Sun Beam (real spell path).
	var sb = make()
	fill_no_match(sb, 6)
	place_mummy(sb, 11, 2)
	var sb_removed := []
	sb.mummies_removed.connect(func(cells, reason): sb_removed.append([cells.duplicate(), reason]))
	var expected_col := sb.column_height(2)
	var sc = SpellCtrl.new()
	sc.spells["sun_beam"].charge = 100.0
	var res: Dictionary = sc.cast_sun_beam(sb, 2)
	check(bool(res.ok) and int(res.destroyed) == expected_col,
		"mummy: Sun Beam counts the mummy cell as destroyed (%d/%d)" % [int(res.destroyed), expected_col])
	run_for(sb, BoardScript.CLEAR_TIME + (expected_col - 1) * BoardScript.CLEAR_STAGGER + 0.1)
	check(sb_removed.size() == 1 and sb_removed[0][1] == "power" and sb_removed[0][0].has(Vector2i(2, 11))
		and sb.mummy_count() == 0, "mummy: Sun Beam destroys the mummy in its column")
	sb.free()

	# Line Cut (real spell path).
	var lc = make()
	fill_no_match(lc, 6)
	place_mummy(lc, 9, 3)
	var lc_removed := []
	lc.mummies_removed.connect(func(cells, reason): lc_removed.append([cells.duplicate(), reason]))
	var sc2 = SpellCtrl.new()
	sc2.spells["line_cut"].charge = 100.0
	sc2.begin_aim("line_cut")
	var r_line: Dictionary = sc2.cast_line_cut(lc, [Vector2i(3, 9)])
	check(bool(r_line.ok) and int(r_line.destroyed) == 1,
		"mummy: Line Cut targeting the mummy cell destroys it (%d)" % int(r_line.destroyed))
	run_for(lc, 1.0)
	check(lc_removed.size() == 1 and lc_removed[0][1] == "power" and lc_removed[0][0].has(Vector2i(3, 9))
		and lc.mummy_count() == 0, "mummy: Line Cut removes the mummy")
	lc.free()

	# Light Burst ring detonation (real spell path through the marked stone match).
	# Trio on row 10 cols 3..5 with the marked stone at its left end; the mummy at (9,2) is in the ring
	# (diagonal up-left of the marked stone) but NOT orthogonally adjacent to any match cell.
	var lb = make()
	fill_no_match(lb, 6)
	place(lb, 10, 3, 0)
	place(lb, 10, 4, 0)
	place(lb, 10, 5, 0)
	lb.grid[10][3].sp = "light_burst"
	place_mummy(lb, 9, 2)
	check(lb.find_matches().size() == 3, "mummy: Light Burst board has only the marked trio")
	var lb_removed := []
	lb.mummies_removed.connect(func(cells, reason): lb_removed.append([cells.duplicate(), reason]))
	var sc3 = SpellCtrl.new()
	sc3.spells["light_burst"].charge = 100.0
	var r_lb: Dictionary = sc3.cast_light_burst(lb)
	check(bool(r_lb.ok) and r_lb.marked.size() == 1, "mummy: Light Burst marks a stone")
	run_for(lb, 1.5)
	var found_power := false
	for ev in lb_removed:
		if ev[1] == "power" and ev[0].has(Vector2i(2, 9)):
			found_power = true
	check(found_power and lb.mummy_count() == 0, "mummy: Light Burst ring destroys the adjacent mummy (reason power)")
	lb.free()

	# Divine Light highlights only real swap cells, never the mummy cell.
	var dl = make()
	fill_no_match(dl, 6)
	place_mummy(dl, 10, 3)
	var sc4 = SpellCtrl.new()
	sc4.spells["divine_light"].charge = 100.0
	var r_dl: Dictionary = sc4.cast_divine_light(dl)
	check(bool(r_dl.ok) and not r_dl.matchable.has(Vector2i(3, 10)),
		"mummy: Divine Light highlights never include the mummy cell")
	dl.free()


func test_auto_move_timer_and_swaps() -> void:
	# Horizontal: mummy at (11,2), safe normal neighbour at (11,3), nothing else.
	var b = make()
	var m = place_mummy(b, 11, 2, 0)
	var partner = place(b, 11, 3, 0)
	b.rng.seed = 123
	var moved := []
	var cleared := []
	var failed := [0]
	b.mummy_moved.connect(func(from, to): moved.append([from, to]))
	b.blocks_cleared.connect(func(_n, _l, _p, _c, _s): cleared.append(1))
	b.move_failed.connect(func(): failed[0] += 1)
	check(m.mummy_t == 0.0 and not b.mummy_shake(m), "mummy: new block starts calm with timer 0")
	b.running = false
	run_for(b, 2.5)
	check(m.mummy_t == 0.0 and not b.mummy_shake(m) and b.grid[11][2] == m,
		"mummy: paused board (running=false) does not advance the cycle or move")
	b.running = true
	run_for(b, 1.9)
	check(absf(m.mummy_t - 1.9) < 0.05 and not b.mummy_shake(m),
		"mummy: calm before 2 s (timer %.2f, no warning)" % m.mummy_t)
	check(b.grid[11][2] == m and moved.is_empty(), "mummy: does not move before the 4 s cycle ends")
	run_for(b, 0.25)
	check(b.mummy_shake(m), "mummy: warns (shake state exposed) from 2 s on")
	check(b.grid[11][2] == m, "mummy: still on its cell during the warning half")
	# Step until the cycle fires; check the horizontal SWAP animation fields.
	var saw_swap := false
	var guard := 0
	while guard < 300 and moved.is_empty():
		b.step(DT)
		guard += 1
		if b.grid[11][3] == m and not saw_swap:
			saw_swap = m.s == b.S.SWAP and m.sx0 < 0.0 and absf(m.sy0) < 0.001 and m.timer > 0.0
	check(moved.size() == 1 and moved[0][0] == Vector2i(2, 11) and moved[0][1] == Vector2i(3, 11),
		"mummy: after 4 s it swaps with the safe orthogonal neighbour (horizontal)")
	check(saw_swap, "mummy: horizontal auto-swap enters S.SWAP with negative sx0 (animated)")
	check(b.grid[11][3] == m and b.grid[11][2] == partner, "mummy: blocks exchanged cells")
	check(m.mummy_t == 0.0, "mummy: timer resets when the swap starts")
	run_for(b, 0.2)
	check(m.s == b.S.IDLE and partner.s == b.S.IDLE and m.sx == 0.0 and m.sy == 0.0 and partner.sx == 0.0,
		"mummy: both blocks settle idle after the swap animation")
	check(b.find_matches().is_empty() and cleared.is_empty() and failed[0] == 0 and not b.last_clear_from_move and not b.move_pending(),
		"mummy: self-move creates no match, emits no move_failed and is not a player move")
	b.free()

	# Vertical: mummy at (10,2) supported by the only neighbour at (11,2); player vertical swaps stay off.
	var v = make()
	var vm = place_mummy(v, 10, 2, 0)
	var vpartner = place(v, 11, 2, 1)
	v.rng.seed = 321
	var vmoved := []
	v.mummy_moved.connect(func(from, to): vmoved.append([from, to]))
	check(not v.allow_vertical_swap, "mummy: vertical swaps are off for the player by default")
	var guard_v := 0
	var saw_vswap := false
	while guard_v < 400 and vmoved.is_empty():
		v.step(DT)
		guard_v += 1
		if v.grid[11][2] == vm and not saw_vswap:
			saw_vswap = vm.s == v.S.SWAP and absf(vm.sy0 + v.CELL) < 0.001 and absf(vm.sx0) < 0.001 and vm.timer > 0.0
	check(vmoved.size() == 1 and vmoved[0][0] == Vector2i(2, 10) and vmoved[0][1] == Vector2i(2, 11),
		"mummy: after 4 s it also swaps vertically with a safe neighbour below (player vertical swap stays off)")
	check(saw_vswap, "mummy: vertical auto-swap enters S.SWAP with sy0 = -CELL (animated)")
	check(guard_v >= 230 and guard_v <= 260, "mummy: vertical swap fires around the 4 s cycle (%d steps)" % guard_v)
	check(v.grid[11][2] == vm and v.grid[10][2] == vpartner, "mummy: vertical swap exchanges the cells")
	run_for(v, 0.2)
	check(vm.s == v.S.IDLE and vpartner.s == v.S.IDLE and vm.sy == 0.0 and vpartner.sy == 0.0 and vm.sx == 0.0,
		"mummy: vertical swap settles both blocks idle")
	check(v.find_matches().is_empty() and not v.allow_vertical_swap, "mummy: vertical self-move creates no match")
	v.free()


func test_anti_match_ai() -> void:
	# All four orthogonal neighbours would create a match if swapped into the centre: mummy must stay put.
	var b = make()
	fill_no_match(b, 2)
	place_mummy(b, 6, 2)
	for q in [Vector2i(0, 6), Vector2i(1, 6), Vector2i(3, 6), Vector2i(4, 6),
			Vector2i(2, 4), Vector2i(2, 5), Vector2i(2, 7), Vector2i(2, 8)]:
		place(b, q.y, q.x, 0)
	check(b.find_matches().is_empty(), "mummy AI: all-neighbours-unsafe board starts without matches")
	b.rng.seed = 11
	var moved := []
	b.mummy_moved.connect(func(from, to): moved.append([from, to]))
	var center = b.grid[6][2]
	run_for(b, 4.3)
	check(b.grid[6][2] == center and center.sp == "mummy", "mummy AI: with every neighbour unsafe it stays in the same cell")
	check(moved.is_empty(), "mummy AI: no move signal when every swap is rejected")
	check(center.mummy_t >= 0.0 and center.mummy_t < 0.6, "mummy AI: timer restarts for the next cycle after a skipped move")
	check(b.find_matches().is_empty(), "mummy AI: board still has no matches after the skipped cycle")
	b.free()

	# One forbidden neighbour (swapping left makes a trio), one safe neighbour (right): chooses the safe one.
	var b2 = make()
	place(b2, 11, 0, 1)
	place(b2, 11, 1, 0)
	var m2 = place_mummy(b2, 11, 2)
	place(b2, 11, 3, 0)
	place(b2, 11, 4, 0)
	place(b2, 11, 5, 1)
	b2.rng.seed = 5
	var moved2 := []
	b2.mummy_moved.connect(func(from, to): moved2.append([from, to]))
	check(b2.find_matches().is_empty(), "mummy AI: forbidden-vs-safe board has no ready match")
	check(b2._swap_would_match(Vector2i(2, 11), Vector2i(1, 11)), "mummy AI: swapping left would create a match")
	check(not b2._swap_would_match(Vector2i(2, 11), Vector2i(3, 11)), "mummy AI: swapping right is safe")
	run_for(b2, 4.3)
	check(moved2.size() == 1 and moved2[0][0] == Vector2i(2, 11) and moved2[0][1] == Vector2i(3, 11),
		"mummy AI: with one forbidden and one safe neighbour it chooses the safe one")
	check(b2.grid[11][3] == m2 and b2.grid[11][2] != null and b2.grid[11][2].t == 0 and b2.find_matches().is_empty(),
		"mummy AI: mummy lands in the safe cell and the grid stays match-free")
	b2.free()

	# A swap that would let a wildcard complete a pair on the next step is also rejected.
	var bw = make()
	place(bw, 11, 0, 0)
	var wild = place(bw, 11, 1, 4)
	wild.sp = "wild"
	place_mummy(bw, 11, 2)
	place(bw, 11, 3, 0)
	check(bw.find_matches().is_empty(), "mummy AI: wildcard safety board starts without matches")
	check(bw._swap_would_match(Vector2i(2, 11), Vector2i(3, 11)),
		"mummy AI: a swap that would let a wildcard complete a pair is rejected")
	bw.free()


func test_swap_partner_rules() -> void:
	# Two adjacent mummies never swap with each other.
	var b = make()
	var m1 = place_mummy(b, 11, 1, 0)
	var m2 = place_mummy(b, 11, 2, 1)
	var moved := []
	b.mummy_moved.connect(func(from, to): moved.append([from, to]))
	run_for(b, 4.3)
	check(m1 == b.grid[11][1] and m2 == b.grid[11][2] and moved.is_empty(), "mummy: two adjacent mummies never swap with each other")
	b.free()

	# A mummy never swaps with Apep's rock (scale).
	var bs = make()
	var ms = place_mummy(bs, 11, 1, 0)
	var scale = place(bs, 11, 2, 1)
	scale.sp = "scale"
	var moved_s := []
	bs.mummy_moved.connect(func(from, to): moved_s.append([from, to]))
	run_for(bs, 4.3)
	check(bs.grid[11][1] == ms and bs.grid[11][2] == scale and moved_s.is_empty(), "mummy: never swaps with Apep's scale")
	bs.free()

	# A mummy never swaps with a busy (clearing) neighbour.
	var bc = make()
	var mc = place_mummy(bc, 11, 1, 0)
	var busy = place(bc, 11, 2, 0)
	busy.s = bc.S.CLEAR
	busy.timer = 100.0
	var moved_c := []
	bc.mummy_moved.connect(func(from, to): moved_c.append([from, to]))
	run_for(bc, 4.3)
	check(bc.grid[11][1] == mc and bc.grid[11][2] == busy and moved_c.is_empty(),
		"mummy: never swaps with a clearing/busy neighbour")
	bc.free()

	# Partner eligibility rules checked directly for falling/swapping/dropping states.
	var bp = make()
	var normal = bp.new_block(0)
	var falling = bp.new_block(0)
	falling.s = bp.S.FALL
	var swapping = bp.new_block(0)
	swapping.s = bp.S.SWAP
	var dropping = bp.new_block(0)
	dropping.fy = -bp.CELL
	var scale_b = bp.new_block(0)
	scale_b.sp = "scale"
	var mummy_b = bp.new_block(0)
	mummy_b.sp = "mummy"
	check(bp._mummy_partner_ok(normal), "mummy: an idle settled normal block is a valid swap partner")
	check(not bp._mummy_partner_ok(null) and not bp._mummy_partner_ok(falling) and not bp._mummy_partner_ok(swapping)
		and not bp._mummy_partner_ok(dropping) and not bp._mummy_partner_ok(scale_b) and not bp._mummy_partner_ok(mummy_b),
		"mummy: null, falling, swapping, still-dropping, scale and mummy blocks are not valid partners")
	bp.free()


func test_wave_schedule() -> void:
	var d = DataScript.new()
	check(d.MUMMY_FIRST_TIMER == 22.0 and d.MUMMY_FIRST_INTERVAL == 30.0 and d.MUMMY_FIRST_COUNT == 1,
		"mummy waves: initial forecast timer/interval/count constants are 22 s / 30 s / 1")
	check(d.MUMMY_ACTIVE_LEVEL == 2 and d.MUMMY_ACTIVE_TIME == 20.0,
		"mummy waves: wave clock is set to start from phase 2 or after 20 s")
	check(not d.mummy_wave_active(1, 20.0) and d.mummy_wave_active(1, 20.1) and d.mummy_wave_active(2, 0.0),
		"mummy waves: activation rule works")
	check(is_equal_approx(d.mummy_interval_for_phase(1), 30.0) and is_equal_approx(d.mummy_interval_for_phase(2), 30.0)
		and is_equal_approx(d.mummy_interval_for_phase(4), 36.0) and is_equal_approx(d.mummy_interval_for_phase(12), 60.0)
		and is_equal_approx(d.mummy_interval_for_phase(20), 84.0),
		"mummy waves: interval grows 3 s per phase above phase 2 (30 s at phase 2, 36 s at 4, 60 s at 12, 84 s at 20) — rarer with phase")
	check(d.mummy_count_for_phase(1) == 1 and d.mummy_count_for_phase(2) == 1 and d.mummy_count_for_phase(7) == 1
		and d.mummy_count_for_phase(8) == 2 and d.mummy_count_for_phase(12) == 2 and d.mummy_count_for_phase(30) == 2,
		"mummy waves: announced count is 1 up to phase 7, then 2 from phase 8 (max 2)")
	# The announced count is exactly what the wave drops while columns have room; a full board caps it at 0.
	var b = make()
	fill_no_match(b, 9)
	var announced: int = d.MUMMY_FIRST_COUNT
	var made: int = b.drop_mummies(announced)
	check(made == announced and b.mummy_count() == announced,
		"mummy waves: the announced count is the number drop_mummies creates (%d)" % made)
	b.free()
	var b2 = make()
	fill_no_match(b2, 0)
	var partial: int = b2.drop_mummies(d.mummy_count_for_phase(4))
	check(partial == 0 and b2.mummy_count() == 0, "mummy waves: a full board drops 0 without error (%d)" % partial)
	b2.free()
	d.free()


func test_mummy_path_timeout() -> void:
	var sc = SpellCtrl.new("anubis")
	sc.spells["mummy_path"].charge = 100.0
	check(sc.begin_aim("mummy_path"), "mummy_path timeout: aim starts")
	sc.aim_time_left = 0.25
	var res: String = sc.tick(0.30, 0.30)
	check(res == "mummy_path_timeout", "mummy_path timeout: tick returns mummy_path_timeout (%s)" % res)
	check(sc.aiming_spell == "mummy_path" and sc.aim_time_left == 0.0,
		"mummy_path timeout: aim stays open for the game to cast the picks")
	var b = make()
	fill_no_match(b, 8)
	var p := Vector2i(2, 9)
	var made: Dictionary = sc.cast_mummy_path(b, [p])
	check(bool(made.ok) and made.made == [p] and int(b.grid[9][2].get("wrap_to", 0)) == 1
		and sc.get_charge("mummy_path") == 0.0,
		"mummy_path timeout: casting with an already picked block transforms it and spends the charge")
	b.free()
	var sc2 = SpellCtrl.new("anubis")
	sc2.spells["mummy_path"].charge = 100.0
	sc2.begin_aim("mummy_path")
	sc2.tick(4.1, 4.1)
	sc2.fail_aim()
	check(sc2.get_charge("mummy_path") == 100.0 and is_equal_approx(sc2.get_cooldown("mummy_path"), DataScript.SPELL_FAIL_COOLDOWN),
		"mummy_path timeout: no valid pick fails the aim, keeps 100%% charge and starts the 10 s cooldown")


func test_walking_mummies_material() -> void:
	var b = make()
	fill_no_match(b, 6)
	var sand_cell := Vector2i(2, 10)
	var metal_cell := Vector2i(3, 10)
	b.grid[10][2].sp = "sand"
	b.grid[10][2].sand_moves = 2
	b.grid[10][3].sp = "metal"
	b.grid[10][3].metal_spent = true
	var blocked_cell := Vector2i(1, 10)
	check(b.can_mummy_target(sand_cell) and b.can_mummy_target(metal_cell),
		"mummy material: can_mummy_target accepts sand and metal")
	for sp in ["coin", "mummy", "scale", "seal", "ink", "chameleon"]:
		b.grid[blocked_cell.y][blocked_cell.x].sp = sp
		check(not b.can_mummy_target(blocked_cell), "mummy material: %s is still not a target" % sp)
	b.grid[blocked_cell.y][blocked_cell.x].sp = ""
	check(b.make_walk_mummy(sand_cell) and b.make_walk_mummy(metal_cell),
		"mummy material: make_walk_mummy accepts sand and metal")
	run_for(b, 2.0)
	var sm = b.grid[10][2]
	var mm = b.grid[10][3]
	check(sm.sp == "sand" and int(sm.walk) == 1 and int(sm.sand_moves) == 0,
		"mummy material: sand stays sand with walk = 1 and sand_moves reset")
	check(mm.sp == "metal" and int(mm.walk) == 1 and not bool(mm.metal_spent),
		"mummy material: metal stays metal with walk = 1 and metal_spent reset")
	b.free()


func test_walking_metal_crush_on_fall() -> void:
	var b = make()
	var m = b.new_block(0)
	m.sp = "metal"
	m.walk = 1
	m.walk_t = 99.0
	b.grid[10][2] = m
	var victim = place(b, 11, 2, 1)
	var crushed := []
	b.metal_crushed.connect(func(cell, blk): crushed.append([cell, blk]))
	run_for(b, 1.0)
	check(b.grid[11][2] == victim and b.grid[10][2] == m and crushed.is_empty(),
		"mummy metal: resting over a block does not crush it")
	b.grid[10][2] = null
	b.grid[9][2] = m
	m.s = b.S.IDLE
	m.fy = 0.0
	run_for(b, 3.0)
	check(b.grid[11][2] == m and b.grid[10][2] == null and m.s == b.S.IDLE and not bool(m.metal_spent),
		"mummy metal: falling onto the block below crushes it once and lands in its cell")
	check(crushed.size() == 1 and crushed[0][0] == Vector2i(2, 11) and is_same(crushed[0][1], victim),
		"mummy metal: metal_crushed reported the crushed block")
	b.free()


func test_walking_sand_steps_wear() -> void:
	var b = make()
	place(b, 11, 0, 1)
	place(b, 11, 1, 0)
	place(b, 11, 2, 0)
	place(b, 11, 3, 1)
	var m = b.new_block(0)
	m.sp = "sand"
	m.walk = 1
	m.walk_t = 0.0
	b.grid[11][4] = m
	b.rise_pause = 10.0
	var worn := []
	var crumbled := []
	b.sand_worn.connect(func(cell, moves): worn.append([cell, moves]))
	b.sand_crumbled.connect(func(cells, reason): crumbled.append([cells, reason]))
	var ok_steps := true
	for step_i in 3:
		m.walk_t = 0.0
		b._update_walk_mummies(DT)
		ok_steps = ok_steps and worn.size() == step_i + 1 and int(m.sand_moves) == step_i + 1
		b._update_swaps(BoardScript.WALK_ANIM + 0.02)
	check(ok_steps, "mummy sand: each walking step wears it and emits sand_worn (3 steps)")
	check(crumbled.size() == 1 and crumbled[0][1] == "moves" and b.walk_count() == 0,
		"mummy sand: after the third walking step it crumbles like sand")
	b.free()


func test_walking_sand_fall_crush() -> void:
	var b = make()
	var m = b.new_block(0)
	m.sp = "sand"
	m.walk = 1
	m.walk_t = 99.0
	b.grid[11][2] = m
	var faller = place(b, 9, 2, 1)
	b.grid[10][2] = null
	var crumbled := []
	b.sand_crumbled.connect(func(cells, reason): crumbled.append([cells, reason]))
	run_for(b, 2.0)
	check(b.grid[11][2] == faller and b.walk_count() == 0,
		"mummy sand: a falling block crushes the walking sand mummy and drops into its cell")
	check(crumbled.size() == 1 and crumbled[0][0].has(Vector2i(2, 11)) and crumbled[0][1] == "fall",
		"mummy sand: sand_crumbled reported the fall")
	b.free()
