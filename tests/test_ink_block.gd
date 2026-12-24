extends SceneTree
## Special ink block tests (creator, 2026-12-21): paints its 8 neighbours every 8 s (one global clock) with random
## symbols (may repeat), turns special neighbours into plain blocks, never touches negatives, matches with any
## symbol (universal), vanishes like a normal block in a match, is destroyed by powers, paints into chains.
## Run: godot --headless --path . -s res://tests/test_ink_block.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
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
	b.rng.seed = 11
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


func place_ink(b, r: int, c: int):
	var blk = b.new_block(0)
	blk.sp = "ink"
	b.grid[r][c] = blk
	return blk


func place_sp(b, r: int, c: int, t: int, sp: String):
	var blk = place(b, r, c, t)
	blk.sp = sp
	return blk


## A no-match background: symbol = (r + 2c) % 5 (never three in a row), from `from_row` to the bottom.
func fill_no_match(b, from_row: int) -> void:
	for r in range(from_row, b.ROWS):
		for c in b.COLS:
			place(b, r, c, (r + 2 * c) % 5)


func matches_of(b) -> Dictionary:
	return b.find_matches()


func _init() -> void:
	# ---------- universal match ----------
	var b = make()
	place(b, 11, 0, 1)
	place(b, 11, 1, 1)
	place_ink(b, 11, 2)
	var m: Dictionary = matches_of(b)
	check(m.size() == 3 and m.has(Vector2i(2, 11)), "A A ink forms a match that includes the ink block")
	b.free()

	b = make()
	place_ink(b, 11, 0)
	place(b, 11, 1, 3)
	place(b, 11, 2, 3)
	check(matches_of(b).size() == 3, "ink A A also matches (ink at the start)")
	b.free()

	b = make()
	place(b, 11, 0, 2)
	place_ink(b, 11, 1)
	place(b, 11, 2, 2)
	check(matches_of(b).size() == 3, "A ink A matches (ink in the middle)")
	b.free()

	b = make()
	place(b, 11, 0, 1)
	place_ink(b, 11, 1)
	place(b, 11, 2, 2)
	check(matches_of(b).is_empty(), "A ink B does not match")
	b.free()

	b = make()
	place_ink(b, 11, 0)
	place_ink(b, 11, 1)
	place_ink(b, 11, 2)
	check(matches_of(b).is_empty(), "ink ink ink alone never matches (needs a real block)")
	b.free()

	b = make()
	place(b, 11, 0, 1)
	place(b, 11, 1, 1)
	place_ink(b, 11, 2)
	place(b, 11, 3, 4)
	place(b, 11, 4, 4)
	check(matches_of(b).size() == 5, "A A ink B B: the ink completes both runs (5 blocks)")
	b.free()

	b = make()
	place(b, 9, 3, 2)
	place(b, 10, 3, 2)
	place_ink(b, 11, 3)
	check(matches_of(b).size() == 3, "vertical A A ink matches")
	b.free()

	b = make()
	place(b, 11, 0, 1)
	place(b, 11, 1, 1)
	var ink = place_ink(b, 11, 2)
	ink.s = b.S.FALL
	check(matches_of(b).is_empty(), "a falling ink block does not match")
	b.free()

	b = make()
	place(b, 11, 0, 1)
	place_sp(b, 11, 1, 1, "scale")
	place_ink(b, 11, 2)
	place(b, 11, 3, 1)
	check(matches_of(b).is_empty(), "Apep's rock still blocks a run (A rock ink A)")
	b.free()

	# ---------- clearing ----------
	b = make()
	place(b, 11, 0, 1)
	place(b, 11, 1, 1)
	place_ink(b, 11, 2)
	var cleared := []
	var sym_seen := [-9]
	b.ink_cleared.connect(func(cells: Array, reason: String): cleared.append([cells, reason]))
	b.blocks_cleared.connect(func(_n, _lvl, _pw, _ctr, symbol): sym_seen[0] = symbol)
	run_for(b, 1.2)
	check(b.ink_count() == 0 and b.grid[11][2] == null, "the ink block leaves the board in the match like a normal block")
	check(cleared.size() == 1 and cleared[0][1] == "match", "ink_cleared('match') is emitted once")
	check(sym_seen[0] == 1, "the match symbol is the real blocks' symbol, not the ink's")
	b.free()

	# power destroys it
	b = make()
	place_ink(b, 11, 2)
	place(b, 11, 1, 0)
	cleared = []
	b.ink_cleared.connect(func(cells: Array, reason: String): cleared.append([cells, reason]))
	var n: int = b.destroy_cells([Vector2i(2, 11)], "line_cut", false)
	run_for(b, 1.2)
	check(n == 1 and b.ink_count() == 0, "powers and spells destroy the ink block")
	check(cleared.size() == 1 and cleared[0][1] == "power", "ink_cleared('power') on destruction by a power")
	b.free()

	# ---------- the pulse ----------
	b = make()
	fill_no_match(b, 7)
	var origin := Vector2i(2, 9)
	place_ink(b, origin.y, origin.x)
	var before := {}
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var q := origin + Vector2i(dx, dy)
			if dx != 0 or dy != 0:
				before[q] = int(b.grid[q.y][q.x].t)
	var fired := []
	var painted := []
	var charging := [0]
	b.ink_fired.connect(func(o: Array, lat: Array, dia: Array): fired.append([o, lat, dia]))
	b.ink_painted.connect(func(c: Vector2i, ft: int, fsp: String, tt: int): painted.append([c, ft, fsp, tt]))
	b.ink_charging.connect(func(_c: Array): charging[0] += 1)
	run_for(b, 7.4)
	check(fired.is_empty() and painted.is_empty() and charging[0] == 0, "nothing before the last 0.4 s")
	run_for(b, 0.4)
	check(fired.is_empty() and painted.is_empty(), "no pulse before 8 s")
	check(charging[0] == 1, "ink_charging fires once in the last 0.4 s")
	run_for(b, 0.25)
	check(fired.size() == 1, "one pulse at 8 s")
	check(fired[0][1].size() == 4 and fired[0][2].size() == 4, "4 lateral + 4 diagonal neighbours")
	var lateral_painted := 0
	for rec in painted:
		var d: Vector2i = rec[0] - origin
		if d.x == 0 or d.y == 0:
			lateral_painted += 1
	check(lateral_painted == 4, "the 4 lateral neighbours change at the pulse, diagonals 0.125 s later")
	run_for(b, 0.2)
	check(painted.size() == 8, "all 8 neighbours painted after the diagonal delay")
	var types_ok := true
	for rec in painted:
		if int(rec[3]) < 0 or int(rec[3]) >= b.types:
			types_ok = false
	check(types_ok, "painted symbols are valid symbols")
	var all_plain := true
	for rec in painted:
		var nb = b.grid[rec[0].y][rec[0].x]
		if nb != null and String(nb.sp) != "":
			all_plain = false
	check(all_plain, "painted blocks are plain blocks")
	b.free()

	# special neighbours become plain, negatives stay, ink neighbours stay
	b = make()
	fill_no_match(b, 7)
	place_ink(b, 9, 2)
	place_sp(b, 8, 2, 4, "gold")
	place_sp(b, 8, 3, 2, "wild")   # on the diagonal: in line with the ink a wildcard would match
	place_sp(b, 9, 3, 2, "mummy")
	place_sp(b, 10, 2, 3, "sand")
	place_sp(b, 8, 1, 3, "seal")
	place_sp(b, 10, 3, 3, "scale")
	place_ink(b, 10, 1)
	place_sp(b, 9, 1, 2, "light_burst")
	var froms := {}
	b.ink_painted.connect(func(c: Vector2i, _ft: int, fsp: String, _tt: int): froms[c] = fsp)
	run_for(b, 8.16)
	check(String(b.grid[8][2].sp) == "" and String(b.grid[8][3].sp) == "" and froms.get(Vector2i(2, 8)) == "gold" and froms.get(Vector2i(3, 8)) == "wild", "gold and wild neighbours become plain blocks")
	check(String(b.grid[9][1].sp) == "" and froms.get(Vector2i(1, 9)) == "light_burst", "light burst neighbour becomes a plain block")
	var sp_count := {}
	for rr_ in b.ROWS:
		for cc_ in b.COLS:
			var blk = b.grid[rr_][cc_]
			if blk != null and String(blk.sp) != "":
				sp_count[String(blk.sp)] = int(sp_count.get(String(blk.sp), 0)) + 1
	check(int(sp_count.get("mummy", 0)) == 1 and int(sp_count.get("sand", 0)) == 1, "mummy and sand neighbours are untouched (still negatives)")
	check(int(sp_count.get("seal", 0)) == 1 and int(sp_count.get("scale", 0)) == 1, "seal and Apep rock neighbours are untouched")
	check(int(sp_count.get("ink", 0)) == 2, "another ink block next to it is untouched")
	check(not froms.has(Vector2i(3, 9)) and not froms.has(Vector2i(2, 10)) and not froms.has(Vector2i(1, 8)) and not froms.has(Vector2i(3, 10)) and not froms.has(Vector2i(1, 10)), "negatives and ink never emit ink_painted")
	b.free()

	# a match formed by the paint resolves by itself and counts as a chain (level 2+), never as a player move
	var chained := 0
	var level1 := 0
	for seed_j in 60:
		b = make()
		b.rng.seed = 500 + seed_j
		fill_no_match(b, 7)
		place_ink(b, 9, 2)
		var lv := [0, 0]
		b.blocks_cleared.connect(func(_n, lvl, _pw, _ctr, _symbol):
			if lvl >= 2:
				lv[0] += 1
			else:
				lv[1] += 1)
		run_for(b, 8.6)
		chained += lv[0]
		level1 += lv[1]
		b.free()
	check(chained > 0, "a match formed by the paint clears by itself as a chain (%d of 60 pulses)" % chained)
	check(level1 == 0, "no painted match is credited as a plain level-1 match / player move")
	var repeats := 0
	for seed_i in 30:
		b = make()
		b.rng.seed = 100 + seed_i
		fill_no_match(b, 7)
		place_ink(b, 9, 2)
		var rr := [0]
		b.ink_painted.connect(func(_c: Vector2i, ft: int, _fsp: String, tt: int):
			if ft == tt:
				rr[0] += 1)
		run_for(b, 8.3)
		repeats += rr[0]
		b.free()
	check(repeats > 0, "the random symbol may repeat the old one (%d repeats in 30 pulses)" % repeats)

	# ---------- global clock ----------
	b = make()
	fill_no_match(b, 7)
	place_ink(b, 9, 1)
	place_ink(b, 9, 4)
	var pulses := [0]
	var origins_n := [0]
	b.ink_fired.connect(func(o: Array, _l: Array, _d: Array):
		pulses[0] += 1
		origins_n[0] = o.size())
	run_for(b, 8.2)
	check(pulses[0] == 1 and origins_n[0] == 2, "two ink blocks pulse together once per 8 s (global clock)")
	b.free()
	b = make()
	place_ink(b, 11, 0)
	place_ink(b, 11, 5)
	var pulses2 := [0]
	b.ink_fired.connect(func(_o: Array, _l: Array, _d: Array): pulses2[0] += 1)
	run_for(b, 24.3)
	check(pulses2[0] == 3, "the clock repeats every 8 s while ink blocks exist (3 pulses in 24.3 s)")
	b.free()

	# the clock does not run while the ink block is still falling in from the sky
	b = make()
	fill_no_match(b, 7)
	var falling = place_ink(b, 6, 2)
	falling.fy = -400.0
	falling.s = b.S.IDLE
	b._update_ink(0.0)
	b.ink_clock = 0.0
	for i in 300:
		b._update_ink(DT)
		falling.fy = -400.0
	check(b.ink_clock == 0.0, "the clock waits for the first ink block to land")
	b.free()

	# no ink: clock resets
	b = make()
	b.ink_clock = 5.0
	b._update_ink(DT)
	check(b.ink_clock == 0.0, "without ink blocks the clock is reset")
	b.free()

	# ---------- wave helper ----------
	b = make()
	var made: int = b.drop_ink(2)
	check(made == 2 and b.ink_count() == 2, "drop_ink creates ink blocks from the sky")
	var any_neg := false
	for r in b.ROWS:
		for c in b.COLS:
			var blk = b.grid[r][c]
			if blk != null and blk.sp == "ink" and blk.fy >= 0.0:
				any_neg = true
	check(not any_neg, "dropped ink blocks start above the well (fy < 0)")
	b.free()

	# idle counts ignore ink
	b = make()
	place_ink(b, 11, 0)
	place(b, 11, 1, 2)
	var ic: Array = b.idle_counts()
	check(ic[0] == 0 and ic[2] == 1, "idle_counts ignores the ink block")
	b.free()

	print("---")
	print("passes: ", passes, "  fails: ", fails)
	quit(1 if fails > 0 else 0)
