extends SceneTree
## Board and game logic tests. Run:
## godot --headless --path . -s res://tests/test_board.gd

const BoardScript = preload("res://scripts/board.gd")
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


func place(b, r: int, c: int, t: int) -> void:
	b.grid[r][c] = b.new_block(t)


func fill_no_match(b, from_row: int) -> void:
	for r in range(from_row, b.ROWS):
		for c in b.COLS:
			place(b, r, c, (r + 2 * c) % 5)


func _init() -> void:
	test_initial_board()
	test_productive_swap()
	test_determinism()
	test_horizontal_clear()
	test_vertical_clear()
	test_rock_taps()
	test_swap_match()
	test_swap_rules()
	test_move_match_tracking()
	test_gravity()
	test_chain()
	test_combo()
	test_rise_shift()
	test_top_out()
	test_drag()
	test_powers()
	test_revive()
	test_data()
	test_hang()
	test_slip_under_hover()
	test_raise_now()
	test_specials()
	test_items()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func test_initial_board() -> void:
	var bad := 0
	var bad_row := 0
	var empty := 0
	for s in 300:
		var b = BoardScript.new()
		b.setup(s)
		if not b.find_matches().is_empty():
			bad += 1
		var nr: Array = b.next_row
		for c in range(2, b.COLS):
			if nr[c] == nr[c - 1] and nr[c] == nr[c - 2]:
				bad_row += 1
		if b.row_occupied(0) or not b.row_occupied(b.ROWS - 1):
			empty += 1
		b.free()
	check(bad == 0, "300 starting stacks without a ready match (%d bad)" % bad)
	check(bad_row == 0, "next row never has a horizontal trio")
	check(empty == 0, "starting stack: empty top and full bottom")


func test_productive_swap() -> void:
	var bad := 0
	for s in 100:
		var b = BoardScript.new()
		b.setup(s)
		if not b.has_productive_swap():
			bad += 1
		b.free()
	check(bad == 0, "100 starting stacks with at least one productive swap (%d bad)" % bad)


func test_determinism() -> void:
	var a = BoardScript.new()
	var b = BoardScript.new()
	a.setup(4242)
	b.setup(4242)
	var same := true
	for r in a.ROWS:
		for c in a.COLS:
			var ta = -1 if a.grid[r][c] == null else a.grid[r][c].t
			var tb = -1 if b.grid[r][c] == null else b.grid[r][c].t
			if ta != tb:
				same = false
	check(same, "same seed makes exactly the same board")
	check(a.next_row == b.next_row, "same seed makes the same next row")
	a.free()
	b.free()


func test_horizontal_clear() -> void:
	var b = make()
	var got := []
	b.blocks_cleared.connect(func(n, l, p, c, s): got.append([n, l, p]))
	place(b, 11, 0, 0); place(b, 11, 1, 0); place(b, 11, 2, 0); place(b, 11, 3, 1)
	run_for(b, 1.2)
	check(got.size() == 1 and got[0][0] == 3 and got[0][1] == 1, "horizontal trio clears (signal 3, chain 1)")
	check(b.grid[11][0] == null and b.grid[11][2] == null and b.grid[11][3] != null, "only the trio was removed")
	b.free()


func test_rock_taps() -> void:
	var b = make()
	b.running = true
	place(b, 11, 3, 1)
	b.grid[11][3].sp = "scale"
	place(b, 10, 3, 2)
	var pos := Vector2(3 * b.CELL + 40, 11 * b.CELL + 40 - b.rise_offset)
	for i in b.ROCK_HITS - 1:
		b.press(pos)
	check(b.grid[11][3] != null and b.grid[11][3].hits == b.ROCK_HITS - 1, "rock survives 9 taps")
	check(not b.drag_active, "tapping a rock never starts a drag")
	b.press(pos)
	check(b.grid[11][3] == null, "the 10th tap breaks the rock")
	b.free()


func test_vertical_clear() -> void:
	var b = make()
	place(b, 9, 4, 2); place(b, 10, 4, 2); place(b, 11, 4, 2)
	run_for(b, 1.2)
	check(b.grid[9][4] == null and b.grid[10][4] == null and b.grid[11][4] == null, "vertical trio clears")
	b.free()


func test_swap_match() -> void:
	var b = make()
	place(b, 11, 0, 0); place(b, 11, 1, 0); place(b, 11, 2, 1); place(b, 11, 3, 0)
	check(b.find_matches().is_empty(), "no match before the swap")
	check(b.try_swap(11, 2), "swap accepted")
	run_for(b, 1.2)
	check(b.grid[11][0] == null and b.grid[11][1] == null and b.grid[11][2] == null, "swap made a trio and cleared it")
	check(b.grid[11][3] != null and b.grid[11][3].t == 1, "swapped block stayed in column 3")
	b.free()


func test_swap_rules() -> void:
	var b = make()
	check(not b.try_swap(11, 0), "no swap of two empty cells")
	check(not b.try_swap(11, 5), "no swap past the edge")
	place(b, 11, 0, 1)
	b.grid[11][0].s = b.S.CLEAR
	place(b, 11, 1, 2)
	check(not b.try_swap(11, 0), "no swap with a clearing block")
	b.free()
	var v = make()
	place(v, 10, 2, 1)
	place(v, 11, 2, 2)
	check(not v.allow_vertical_swap, "vertical swaps are off by default")
	v.allow_vertical_swap = true
	check(v.try_swap_vertical(10, 2, 1), "vertical swap accepted when a character turns it on")
	check(v.grid[10][2].t == 2 and v.grid[11][2].t == 1, "vertical swap exchanges the cells")
	check(not v.try_swap_vertical(11, 2, 1), "no vertical swap past the edge")
	v.free()


func test_move_match_tracking() -> void:
	# A swap that makes a trio is credited to the player's move (sequence); its cascade is not.
	var b = make()
	var kinds := []
	b.blocks_cleared.connect(func(_n, _l, _p, _c, _s): kinds.append(b.last_clear_from_move))
	var failed := [0]
	b.move_failed.connect(func(): failed[0] += 1)
	place(b, 11, 0, 0); place(b, 11, 1, 0); place(b, 11, 2, 1); place(b, 11, 3, 0)
	check(b.try_swap(11, 2), "sequence: matching swap accepted")
	check(b.move_pending(), "sequence: swap stays pending until it settles")
	run_for(b, 0.3)
	check(kinds.size() == 1 and kinds[0] == true, "sequence: direct match credited to the player's move")
	check(not b.move_pending() and failed[0] == 0, "sequence: pending swap resolved by the match, no failure reported")
	b.free()
	# A swap with no match reports move_failed once.
	b = make()
	failed = [0]
	b.move_failed.connect(func(): failed[0] += 1)
	var none := []
	b.blocks_cleared.connect(func(_n, _l, _p, _c, _s): none.append(1))
	place(b, 11, 0, 2); place(b, 11, 1, 3); place(b, 11, 2, 4); place(b, 11, 3, 0)
	check(b.try_swap(11, 0), "sequence: non-matching swap is still a legal move")
	check(b.move_pending(), "sequence: non-matching swap pending while animating")
	run_for(b, 0.4)
	check(failed[0] == 1 and none.is_empty(), "sequence: swap without a match reports move_failed once (%d)" % failed[0])
	check(not b.move_pending(), "sequence: failed swap no longer pending")
	b.free()
	# Spontaneous and cascade (chain) matches are never credited to a move.
	b = make()
	var chain_kinds := []
	b.blocks_cleared.connect(func(_n, _l, _p, _c, _s): chain_kinds.append(b.last_clear_from_move))
	var bottom := [2, 2, 1, 1, 1, 3]
	var above := [4, 3, 2, 0, 4, 0]
	for c in 6:
		place(b, 11, c, bottom[c])
		place(b, 10, c, above[c])
	run_for(b, 4.0)
	check(chain_kinds.size() >= 2 and chain_kinds[0] == false and chain_kinds[1] == false,
		"sequence: spontaneous and cascade matches not credited to a move (%s)" % str(chain_kinds))
	b.free()
	# A power clear is not credited to a move either.
	b = make()
	fill_no_match(b, 6)
	var power_kind := [true]
	b.blocks_cleared.connect(func(_n, _l, _p, _c, _s): power_kind[0] = b.last_clear_from_move)
	b.power_clear_most_common()
	check(power_kind[0] == false, "sequence: power clear is not a player-move match")
	b.free()
	# Three independent swaps in one board (the staged sequence used by tests and probes).
	b = make()
	var seq_kinds := []
	var seq_chain := []
	b.blocks_cleared.connect(func(_n, l, _p, _c, _s):
		seq_kinds.append(b.last_clear_from_move)
		seq_chain.append(l))
	place(b, 9, 0, 0); place(b, 10, 0, 0); place(b, 11, 0, 1); place(b, 11, 1, 0)
	place(b, 9, 2, 1); place(b, 10, 2, 1); place(b, 11, 2, 2)
	place(b, 9, 5, 3); place(b, 11, 5, 3); place(b, 10, 4, 3); place(b, 10, 5, 4)
	place(b, 11, 3, 2); place(b, 11, 4, 3)
	check(b.find_matches().is_empty(), "sequence board: no ready match at start")
	check(b.try_swap(11, 0), "sequence board: first swap")
	run_for(b, 0.6)
	check(b.try_swap(11, 1), "sequence board: second swap")
	run_for(b, 0.6)
	check(b.try_swap(10, 4), "sequence board: third swap")
	run_for(b, 0.6)
	check(seq_kinds == [true, true, true] and seq_chain == [1, 1, 1],
		"sequence board: three matching swaps, all credited to moves, all chain 1 (%s %s)" % [str(seq_kinds), str(seq_chain)])
	b.free()


func test_gravity() -> void:
	var b = make()
	place(b, 3, 0, 1)
	run_for(b, 1.5)
	check(b.grid[3][0] == null and b.grid[11][0] != null and b.grid[11][0].s == b.S.IDLE, "loose block falls to the bottom")
	# Swap into the gap: the block falls
	var b2 = make()
	place(b2, 11, 0, 1); place(b2, 10, 0, 2)
	check(b2.try_swap(10, 0), "can move a block into an empty cell")
	run_for(b2, 1.0)
	check(b2.grid[11][1] != null and b2.grid[11][1].t == 2, "block moved into the gap fell")
	b.free()
	b2.free()


func test_chain() -> void:
	var b = make()
	var got := []
	var finished := []
	b.blocks_cleared.connect(func(n, l, p, c, s): got.append([n, l]))
	b.chain_finished.connect(func(l): finished.append(l))
	# Bottom: 2 2 1 1 1 3 ; above column 2 sits a 2 that falls and closes 2 2 2.
	var bottom := [2, 2, 1, 1, 1, 3]
	var above := [4, 3, 2, 0, 4, 0]
	for c in 6:
		place(b, 11, c, bottom[c])
		place(b, 10, c, above[c])
	run_for(b, 4.0)
	check(got.size() >= 2, "two matches happened (%d)" % got.size())
	if got.size() >= 2:
		check(got[0][1] == 1 and got[1][1] == 2, "second match counts as a x2 chain")
	check(finished == [2], "chain end reported with level 2")
	check(b.chain == 1, "chain counter resets to 1")
	b.free()


func test_combo() -> void:
	var b = make()
	var got := []
	b.blocks_cleared.connect(func(n, l, p, c, s): got.append(n))
	# L of 5 tiles: horizontal 3 + vertical 3 sharing the corner
	place(b, 11, 0, 3); place(b, 11, 1, 3); place(b, 11, 2, 3)
	place(b, 10, 0, 3); place(b, 9, 0, 3)
	b.step(DT)
	check(b.rise_pause > 0.5, "combo pauses the rise (%.2f s)" % b.rise_pause)
	run_for(b, 1.5)
	check(got.size() == 1 and got[0] == 5, "L-shaped combo counts 5 tiles")
	b.free()


func test_rise_shift() -> void:
	var b = make()
	b.next_row = [0, 1, 2, 3, 4, 0]
	place(b, 11, 0, 4); place(b, 11, 1, 3)
	b.rise_speed = 60.0
	b.rise_offset = b.CELL - 0.5
	b.step(DT)
	check(b.grid[10][0] != null and b.grid[10][0].t == 4, "row rises one line")
	check(b.grid[11][2] != null and b.grid[11][2].t == 2, "new row enters from below")
	check(b.rise_offset < 2.0, "offset resets after rising")
	b.free()


func test_top_out() -> void:
	var b = make()
	var topped := [false]
	b.topped_out.connect(func(): topped[0] = true)
	fill_no_match(b, 1)
	check(b.find_matches().is_empty(), "fill pattern has no match")
	b.rise_speed = 400.0
	run_for(b, 1.0)
	check(not topped[0], "grace: not lost yet after 1 s")
	run_for(b, 2.5)
	check(topped[0] and b.over, "loses when the stack touches the top")
	b.free()


func test_drag() -> void:
	var b = make()
	var row := [0, 1, 2, 3, 4, 1]
	for c in 6:
		place(b, 11, c, row[c])
	b.press(Vector2(40, 11 * 80 + 40))
	check(b.drag_active, "touch starts a drag")
	b.drag(Vector2(40 + 80 * 3, 11 * 80 + 40))
	check(b.grid[11][3] != null and b.grid[11][3].t == 0, "dragging 3 columns carries the block along")
	check(b.grid[11][0].t == 1 and b.grid[11][1].t == 2 and b.grid[11][2].t == 3, "the others slide one cell")
	b.free()


func test_powers() -> void:
	var b = make()
	var got := []
	b.blocks_cleared.connect(func(n, l, p, c, s): got.append([n, p]))
	fill_no_match(b, 6)
	var counts: Array = b.idle_counts()
	var most: int = counts.max()
	var n: int = b.power_clear_most_common()
	check(n == most and got.size() == 1 and got[0][1] == true, "Ra clears the most common symbol (%d)" % n)
	b.free()

	var b2 = make()
	fill_no_match(b2, 6)
	var before: Array = b2.idle_counts()
	var changed: int = b2.power_transmute()
	var after: Array = b2.idle_counts()
	var present := 0
	for x in after:
		if x > 0:
			present += 1
	check(changed > 0 and present == 4, "Isis converts a whole symbol (%d tiles)" % changed)
	b2.free()

	var b3 = make()
	fill_no_match(b3, 5)
	var cleared: int = b3.power_clear_top(3)
	run_for(b3, 2.0)
	check(cleared == 18, "Anubis marks 3 rows (18 tiles)")
	check(not b3.row_occupied(5) and not b3.row_occupied(7) and b3.row_occupied(8), "top rows disappeared")
	b3.free()


func test_revive() -> void:
	var b = make()
	fill_no_match(b, 0)
	b.over = true
	b.revive()
	check(not b.over and b.rise_pause >= 3.0, "continue reopens the game and freezes the rise")
	run_for(b, 2.2)
	check(not b.row_occupied(0) and not b.row_occupied(3) and b.row_occupied(4), "continue clears the top 4 rows")
	b.free()


func test_data() -> void:
	var d = DataScript.new()
	var ids := {}
	var ok := true
	for r in d.RELICS:
		if ids.has(r.id) or not d.RARITY_WEIGHTS.has(r.rarity):
			ok = false
		ids[r.id] = true
	check(ok, "relics have unique ids and valid rarities")
	for id in d.STARTING_RELICS:
		check(ids.has(id), "starting relic exists: " + id)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var tally := {"common": 0, "rare": 0, "legendary": 0}
	for i in 10000:
		tally[d.roll_rarity(rng)] += 1
	check(abs(tally.common - 6000) < 300 and abs(tally.rare - 3000) < 300 and abs(tally.legendary - 1000) < 200,
		"altar roll follows 60/30/10 (%s)" % str(tally))
	# Weights per phase: legendary more likely deeper, without becoming the majority.
	var w1: Dictionary = d.weights_for_level(1)
	var w6: Dictionary = d.weights_for_level(6)
	check(w6.legendary > w1.legendary and w6.common < w1.common, "rarity weights scale with the phase")
	# Item gate: the strongest one does not appear at phase 1.
	var seen_early := {}
	for i in 500:
		seen_early[d.pick_item("ra", 1, rng)] = true
	check(not seen_early.has("fire_rain"), "phase-3 item does not fall at phase 1")
	var seen_late := {}
	for i in 500:
		seen_late[d.pick_item("ra", 3, rng)] = true
	check(seen_late.has("fire_rain"), "phase-3 item appears at phase 3")
	check(d.ascension_unlocked(2) == 0 and d.ascension_unlocked(5) == 3, "ascension unlocks by phase")
	check(d.relic("red_crown_of_set").cursed == true, "cursed relic exists")
	d.free()


func test_hang() -> void:
	var b = make()
	place(b, 9, 0, 4); place(b, 10, 0, 4); place(b, 11, 0, 4)
	place(b, 8, 0, 1)
	run_for(b, 1.05)
	check(b.grid[8][0] != null and b.grid[8][0].s == b.S.FALL, "block hangs after the trio disappears")
	run_for(b, 1.0)
	check(b.grid[11][0] != null and b.grid[11][0].t == 1, "after hanging, it falls to the bottom")
	b.free()


func test_slip_under_hover() -> void:
	# Vertical trio in column 2 clears; the block above hangs. While it hangs the player
	# pushes a block under it, and the fit makes a trio that counts as a chain.
	var b = make()
	var got := []
	b.blocks_cleared.connect(func(n, l, p, c, s): got.append(l))
	place(b, 9, 2, 3); place(b, 10, 2, 3); place(b, 11, 2, 3)
	place(b, 8, 2, 0)
	place(b, 11, 0, 1); place(b, 11, 1, 2); place(b, 11, 3, 4)
	place(b, 10, 3, 0); place(b, 10, 4, 0)
	place(b, 11, 4, 1); place(b, 11, 5, 2)
	run_for(b, 1.15)
	var hovering: bool = b.grid[8][2] != null and b.grid[8][2].s == b.S.FALL
	check(hovering, "block above the trio is hanging")
	# Push block (11,1) into the gap (11,2), under the hanging block.
	check(b.try_swap(11, 1), "can swap under a hanging block")
	run_for(b, 2.0)
	check(got.size() >= 2 and got[1] == 2, "hanging block drops into the slot and makes a x2 chain trio (%s)" % str(got))
	b.free()


func test_raise_now() -> void:
	var b = make()
	b.next_row = [0, 1, 2, 3, 4, 0]
	place(b, 11, 0, 4)
	check(b.raise_now(), "manual raise accepted")
	check(b.push_active, "manual raise starts animated, not instant")
	check(b.grid[11][0] != null, "grid has not changed at the start of the animation")
	run_for(b, 0.3)
	check(not b.push_active, "raise finishes and settles")
	check(b.grid[10][0] != null and b.grid[10][0].t == 4 and b.grid[11][1].t == 1, "manual raise pushes one row")
	fill_no_match(b, 0)
	check(not b.raise_now(), "does not raise with the top occupied")
	b.free()


func test_specials() -> void:
	var b = make()
	var n := b.spawn_special("gold", 2)
	check(n == 2, "reward creates 2 gold tiles")
	n = b.spawn_special("sand", 2)
	check(n == 2, "reward creates 2 sand tiles")
	n = b.spawn_special("wild", 2)
	check(n == 2, "reward creates 2 wild tiles")
	var sand_col: Color = b._tile_styles(-1)[1].bg_color
	var gold_col: Color = b._tile_styles(-2)[1].bg_color
	var wild_col: Color = b._tile_styles(-3)[1].bg_color
	check(sand_col != gold_col and gold_col != wild_col and sand_col != wild_col,
		"each special tile has its own color")
	check(absf(wild_col.r - wild_col.g) < 0.05 and absf(wild_col.g - wild_col.b) < 0.05,
		"wild tile is grey")
	# A wild tile between two equal symbols becomes that symbol.
	b._empty_grid()
	place(b, 11, 0, 3)
	place(b, 11, 2, 3)
	var w = b.new_block(1)
	w.sp = "wild"
	b.grid[11][1] = w
	b._resolve_wildcards()
	check(w.t == 3 and w.sp == "", "wild tile completes the trio and transforms")
	b._empty_grid()
	place(b, 11, 3, 3)
	place(b, 11, 4, 3)
	var w2 = b.new_block(1)
	w2.sp = "wild"
	b.grid[11][5] = w2
	b._resolve_wildcards()
	check(w2.t == 3 and w2.sp == "", "wild tile works at the end of the trio (A A W)")
	# Sand does not fall on its own, but falls after a neighbouring match.
	b._empty_grid()
	var sand = b.new_block(0)
	sand.sp = "sand"
	b.grid[10][0] = sand
	run_for(b, 0.4)
	check(b.grid[10][0] == sand, "sand sticks without a neighbouring match")
	run_for(b, 1.1)
	check(b.grid[10][0] != sand, "sand falls after the time limit without a neighbouring match")
	# Gold reports when it is cleared.
	var got := []
	b.gold_cleared.connect(func(c): got.append(c))
	b._empty_grid()
	var gold = b.new_block(2)
	gold.sp = "gold"
	b.grid[11][3] = gold
	b._mark_clear([Vector2i(3, 11)])
	run_for(b, 1.1)
	check(got.size() == 1 and got[0] == 1, "gold gives coins when it clears")
	b.free()


func test_items() -> void:
	var cases := {
		"sun_ray": 6, "flaming_disk": 6, "flail": 9, "scale_of_maat": 6,
	}
	for id in cases:
		var b = make()
		fill_no_match(b, 6)
		var n: int = b.apply_item(id, Vector2i(2, 8))
		check(n == cases[id], "%s clears %d tiles (%d)" % [id, cases[id], n])
		b.free()
	var b1 = make()
	fill_no_match(b1, 6)
	check(b1.apply_item("fire_rain", Vector2i(0, 0)) == 6, "fire_rain clears 6 tiles")
	b1.free()
	var b2 = make()
	fill_no_match(b2, 6)
	check(b2.apply_item("nile_water", Vector2i(0, 0)) == 6, "nile_water removes the top row")
	b2.free()
	var b3 = make()
	fill_no_match(b3, 6)
	var changed: int = b3.apply_item("tyet_knot", Vector2i(2, 8))
	check(changed == 4 and not b3.find_matches().is_empty(), "tyet_knot converts 4 neighbours and makes a match")
	b3.free()
	var b4 = make()
	for r in range(4, 12):
		place(b4, r, 0, (r + 1) % 5)
	place(b4, 11, 1, 2); place(b4, 11, 2, 3)
	var moved: int = b4.apply_item("wings_of_isis", Vector2i(0, 0))
	var hmax := 0
	var hmin := 99
	for c in 6:
		hmax = maxi(hmax, b4.column_height(c))
		hmin = mini(hmin, b4.column_height(c))
	check(moved > 0 and hmax - hmin <= 1, "wings_of_isis levels the stack (%d moved, %d..%d)" % [moved, hmin, hmax])
	b4.free()
	var b5 = make()
	fill_no_match(b5, 6)
	var jar: int = b5.apply_item("canopic_jar", Vector2i(0, 0))
	check(jar >= 4, "canopic_jar absorbs the most common symbol at the top (%d)" % jar)
	b5.free()
	var b6 = make()
	fill_no_match(b6, 9)
	var n6: int = b6.apply_item("flail", Vector2i(2, 2))
	check(n6 == 6, "item tapped above the stack uses the column's highest block (%d)" % n6)
	b6.free()
