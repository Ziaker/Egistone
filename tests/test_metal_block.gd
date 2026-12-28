extends SceneTree
## Negative metal block tests (creator, 2026-12-21): matches only with its own symbol; when it falls it crushes ONE block
## right below (any but another metal block, also the one it was resting on) and stops; the crushed block just vanishes (no
## points, no tally, not kept for the Ankh); it hangs 0.10 s; it slides sideways into an empty cell whatever stands on its
## other side and never trades places with a block (metal, stone and mummy share this heavy rule, see _test_moves);
## one match or any power destroys it; own wave from phase 9; save / load.
## Run: godot --headless --path . -s res://tests/test_metal_block.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const DT := 1.0 / 60.0

var fails := 0
var passes := 0
var crushes: Array = []
var lands: Array = []
var clears: Array = []
var destroyed: Array = []
var blocks: Array = []
var others: Array = []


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
	crushes = []
	lands = []
	clears = []
	destroyed = []
	blocks = []
	others = []
	b.metal_crushed.connect(func(cell, victim): crushes.append([cell, victim]))
	b.metal_landed.connect(func(cell, crushed): lands.append([cell, crushed]))
	b.metal_cleared.connect(func(cells, reason): clears.append([cells, reason]))
	b.cells_destroyed.connect(func(n, sym, _rad, src, _tm, _c): destroyed.append([n, sym, src]))
	b.blocks_cleared.connect(func(n, lvl, power, _c, sym): blocks.append([n, lvl, power, sym]))
	b.sand_crumbled.connect(func(_c, r): others.append("sand:" + r))
	b.seal_broken.connect(func(_c, r): others.append("seal:" + r))
	b.mummies_removed.connect(func(_c, r): others.append("mummy:" + r))
	b.scales_cracked.connect(func(_n, _l): others.append("scale"))
	b.ink_cleared.connect(func(_c, r): others.append("ink:" + r))
	b.gold_cleared.connect(func(_n): others.append("gold"))
	b.coins_cleared.connect(func(_c): others.append("coin"))
	return b


func run_for(b, secs: float) -> void:
	var t := 0.0
	while t < secs - 0.0001:
		b.step(DT)
		t += DT


func place(b, r: int, c: int, t: int, sp := ""):
	var blk = b.new_block(t)
	blk.sp = sp
	b.grid[r][c] = blk
	return blk


func count_blocks(b) -> int:
	var n := 0
	for r in b.ROWS:
		for c in b.COLS:
			if b.grid[r][c] != null:
				n += 1
	return n


func _init() -> void:
	_test_match()
	_test_crush()
	_test_crush_kinds()
	_test_stack_and_hang()
	_test_chain()
	_test_moves()
	_test_powers()
	_test_other_mechanics()
	_test_drop()
	_run_game_tests.call_deferred()


func _test_match() -> void:
	var b = make()
	place(b, 11, 0, 2)
	place(b, 11, 1, 2)
	place(b, 11, 2, 2, "metal")
	check(b.find_matches().size() == 3, "A A metal(A) is a match: the metal block matches with its own symbol")
	run_for(b, 1.0)
	check(count_blocks(b) == 0, "one single match destroys the metal block")
	check(clears.size() == 1 and clears[0][1] == "match" and clears[0][0] == [Vector2i(2, 11)], "metal_cleared(\"match\") with its cell")
	check(destroyed.size() == 1 and int(destroyed[0][1].get(2, 0)) == 3, "a matched metal block counts in the tally of its symbol")
	b.free()

	b = make()
	place(b, 11, 0, 2)
	place(b, 11, 1, 2)
	place(b, 11, 2, 3, "metal")
	check(b.find_matches().is_empty(), "A A metal(B) is not a match: the metal block is not universal")
	b.free()

	b = make()
	place(b, 11, 0, 1, "metal")
	place(b, 11, 1, 1, "metal")
	place(b, 11, 2, 1, "metal")
	check(b.find_matches().size() == 3, "three metal blocks of the same symbol match")
	b.free()

	b = make()
	place(b, 11, 0, 4)
	place(b, 11, 1, 0, "wild")
	place(b, 11, 2, 4, "metal")
	run_for(b, 1.0)
	check(count_blocks(b) == 0, "a wildcard completes a pair with a metal block of that symbol")
	b.free()

	b = make()
	place(b, 11, 0, 0, "ink")
	place(b, 11, 1, 3, "metal")
	place(b, 11, 2, 3)
	check(b.find_matches().size() == 3, "the universal ink block matches with a metal block")
	b.free()


func _test_crush() -> void:
	# four blocks in the column, a gap, the metal block above
	var b = make()
	place(b, 11, 2, 0)
	place(b, 10, 2, 1)
	place(b, 9, 2, 2)
	var metal = place(b, 6, 2, 3, "metal")
	run_for(b, 1.5)
	check(crushes.size() == 1 and crushes[0][0] == Vector2i(2, 9) and int(crushes[0][1].t) == 2, "falls on the column and crushes the block right below")
	check(b.grid[9][2] == metal and metal.s == b.S.IDLE, "it stops in the cell of the crushed block")
	check(b.grid[10][2] != null and b.grid[11][2] != null and count_blocks(b) == 3, "only ONE block is destroyed: the rest of the column is intact")
	check(lands.size() == 1 and lands[0] == [Vector2i(2, 9), true], "metal_landed once, with crushed = true")
	check(blocks.is_empty() and destroyed.is_empty(), "the crush gives no points and no symbol tally")
	check(b.destroyed_history.is_empty(), "the crushed block is not kept for the Ankh of Return")
	run_for(b, 3.0)
	check(crushes.size() == 1, "at rest it never crushes again")
	b.free()

	b = make()
	place(b, 11, 2, 0, "metal")
	var top = place(b, 7, 2, 1, "metal")
	run_for(b, 1.5)
	check(crushes.is_empty() and b.grid[10][2] == top, "it does not crush another metal block: it rests on top of it")
	check(lands.size() == 1 and lands[0] == [Vector2i(2, 10), false], "metal_landed with crushed = false on metal")
	b.free()

	b = make()
	var lone = place(b, 5, 1, 0, "metal")
	run_for(b, 1.5)
	check(b.grid[11][1] == lone and crushes.is_empty() and lands.size() == 1, "on an empty column it falls to the floor and crushes nothing")
	b.free()

	# two metal blocks falling together on a column: the lower one crushes, the upper one stays on it
	b = make()
	place(b, 11, 3, 0)
	place(b, 10, 3, 1)
	place(b, 6, 3, 2, "metal")
	place(b, 5, 3, 3, "metal")
	run_for(b, 1.5)
	check(crushes.size() == 1 and count_blocks(b) == 3 and b.grid[9][3].sp == "metal" and b.grid[10][3].sp == "metal", "two stacked metal blocks: only the lower one crushes")
	b.free()

	# a normal block riding on the metal block lands on it, untouched
	b = make()
	place(b, 11, 0, 0)
	place(b, 10, 0, 1)
	place(b, 7, 0, 2, "metal")
	var rider = place(b, 6, 0, 3)
	run_for(b, 1.5)
	check(b.grid[9][0] == rider and b.grid[10][0].sp == "metal", "the block above the metal follows it down and lands on it")
	b.free()


func _test_crush_kinds() -> void:
	for sp in ["", "sand", "seal", "scale", "mummy", "ink", "gold", "coin", "wild", "radiant", "light_burst"]:
		var b = make()
		place(b, 11, 2, 0)
		var victim = place(b, 10, 2, 1, sp)
		var metal = place(b, 7, 2, 3, "metal")
		run_for(b, 1.2)
		var name: String = sp if sp != "" else "normal"
		check(crushes.size() == 1 and crushes[0][1] == victim and b.grid[10][2] == metal and count_blocks(b) == 2, "crushes a %s block and only that one" % name)
		check(blocks.is_empty() and destroyed.is_empty() and others.is_empty() and b.destroyed_history.is_empty(), "the crushed %s block just vanishes (no points, tally, payout or history)" % name)
		b.free()


func _test_stack_and_hang() -> void:
	# creator: "Esmaga" - resting on X, a cell below X opens, both fall together: X is crushed on landing
	var b = make()
	place(b, 11, 2, 0)
	var x = place(b, 9, 2, 1)
	var metal = place(b, 8, 2, 3, "metal")
	run_for(b, 1.5)
	check(crushes.size() == 1 and crushes[0][1] == x and b.grid[10][2] == metal and count_blocks(b) == 2, "falling together with the block it rests on, it crushes that block on landing")
	b.free()

	# the crush wins over a line the doomed block would complete on landing
	b = make()
	place(b, 11, 2, 0)
	place(b, 11, 0, 3)
	place(b, 11, 1, 4)
	place(b, 10, 0, 1)
	place(b, 10, 1, 1)
	place(b, 9, 2, 1)
	place(b, 8, 2, 3, "metal")
	run_for(b, 1.5)
	check(crushes.size() == 1 and blocks.is_empty(), "the block under it is crushed even if landing would complete a line")
	b.free()

	# 0.10 s hang (a normal block hangs 0.25 s)
	b = make()
	place(b, 5, 1, 0, "metal")
	place(b, 5, 4, 0)
	run_for(b, 0.10)
	check(b.grid[5][1] != null and b.grid[5][4] != null, "still hanging during the first 0.10 s")
	run_for(b, 0.10)
	check(b.grid[5][1] == null and b.grid[5][4] != null, "the metal block starts falling after 0.10 s; a normal block still hangs")
	run_for(b, 0.15)
	check(b.grid[5][4] == null, "a normal block keeps its 0.25 s hang")
	b.free()

	# creator: a block pushed under the hanging metal block is crushed
	b = make()
	place(b, 11, 2, 0)
	place(b, 11, 1, 4)
	place(b, 10, 1, 1)
	var hang = place(b, 9, 2, 3, "metal")
	run_for(b, 0.03)
	check(hang.s == b.S.FALL and b.grid[9][2] == hang, "the metal block is hanging in the air")
	check(b.try_swap(10, 1), "a block can be pushed under the hanging metal block")
	run_for(b, 1.0)
	check(crushes.size() == 1 and int(crushes[0][1].t) == 1 and b.grid[10][2] == hang and b.grid[11][2] != null, "the pushed block is crushed and the metal takes its cell")
	b.free()

	# a dragged block that gets crushed releases the finger
	b = make()
	place(b, 11, 2, 0)
	place(b, 8, 2, 3, "metal")
	b.press(b.cell_center(Vector2i(2, 11)))
	check(b.drag_active, "holding the block under the falling metal")
	run_for(b, 1.0)
	check(not b.drag_active and crushes.size() == 1, "the crush releases the finger")
	b.free()


func _test_chain() -> void:
	# creator: a line formed by the metal block after a crush counts as a chain
	var b = make()
	place(b, 11, 0, 3)
	place(b, 11, 1, 3)
	place(b, 11, 2, 0)
	place(b, 8, 2, 3, "metal")
	run_for(b, 1.2)
	check(crushes.size() == 1 and blocks.size() == 1 and int(blocks[0][0]) == 3 and int(blocks[0][1]) == 2, "crush + line of 3 = chain level 2")
	check(b.rise_pause > 0.0 or b.any_clearing() or count_blocks(b) == 0, "the chain gives the rise stop of a chain")
	b.free()

	b = make()
	place(b, 11, 0, 3)
	place(b, 11, 1, 3)
	place(b, 8, 2, 3, "metal")
	run_for(b, 1.2)
	check(crushes.is_empty() and blocks.size() == 1 and int(blocks[0][1]) == 1, "falling to the floor without crushing: a normal match, no chain")
	b.free()


func _test_moves() -> void:
	var b = make()
	for c in 5:
		place(b, 11, c, (c * 2) % 5)
	var m = place(b, 10, 2, 0, "metal")
	check(b.try_swap(10, 2), "moves right into an empty cell")
	run_for(b, 0.5)
	check(b.grid[10][3] == m and b.grid[10][2] == null, "the metal block is one cell to the right")
	check(b.try_swap(10, 2), "moves left into an empty cell")
	run_for(b, 0.5)
	check(b.grid[10][2] == m, "the metal block is back")
	place(b, 10, 1, 1)
	check(not b.try_swap(10, 1), "the neighbour cannot be swapped with it either")
	check(b.try_swap(10, 2), "a block on the left does not lock it toward the empty right")
	run_for(b, 0.5)
	check(b.grid[10][3] == m and b.grid[10][2] == null, "it moved right with a block on its other side")
	b.free()

	b = make()
	place(b, 11, 1, 3)
	place(b, 11, 2, 4)
	var m2 = place(b, 10, 2, 0, "metal")
	place(b, 10, 3, 1)
	check(not b.try_swap(10, 2), "it never swaps with a block on the right")
	check(b.try_swap(10, 1), "a block on the right does not lock it toward the empty left")
	run_for(b, 0.5)
	check(b.grid[10][1] == m2 and b.grid[10][2] == null, "it moved left with a block on its other side")
	place(b, 10, 0, 2)
	place(b, 10, 2, 1)
	check(not b.try_swap(10, 0) and not b.try_swap(10, 1), "locked between two blocks")
	check(b.grid[10][1] == m2 and m2.s == b.S.IDLE, "a refused move leaves it in place")
	b.free()

	# walls are not blocks
	b = make()
	place(b, 11, 0, 0)
	place(b, 11, 1, 1)
	var w = place(b, 10, 0, 2, "metal")
	check(b.try_swap(10, 0), "in the first column it can still move into the empty right")
	run_for(b, 0.5)
	check(b.grid[10][1] == w, "moved away from the wall")
	b.free()

	b = make()
	place(b, 11, 4, 0)
	place(b, 11, 5, 1)
	var wl = place(b, 10, 5, 2, "metal")
	check(b.try_swap(10, 4), "in the last column it can still move into the empty left")
	run_for(b, 0.5)
	check(b.grid[10][4] == wl, "moved away from the right wall")
	b.free()

	# dragging across several empty cells; the row under it is full of metal so nothing is crushed on the way
	b = make()
	for c in 6:
		place(b, 11, c, c % 5, "metal")
	var d = place(b, 10, 0, 2, "metal")
	b.press(b.cell_center(Vector2i(0, 10)))
	b.drag(b.cell_center(Vector2i(4, 10)))
	b.release()
	run_for(b, 0.5)
	check(b.grid[10][4] == d, "a drag carries it across several empty cells")
	b.free()

	b = make()
	for c in 6:
		place(b, 11, c, c % 5, "metal")
	place(b, 10, 3, 4)
	var d2 = place(b, 10, 0, 2, "metal")
	b.press(b.cell_center(Vector2i(0, 10)))
	b.drag(b.cell_center(Vector2i(5, 10)))
	b.release()
	run_for(b, 0.5)
	check(b.grid[10][2] == d2, "a drag stops beside the first block")
	b.free()

	# moved over a gap it falls and crushes
	b = make()
	place(b, 11, 1, 0)
	place(b, 11, 2, 1)
	place(b, 10, 1, 2)
	place(b, 9, 1, 3)
	var f = place(b, 8, 1, 4, "metal")
	check(b.try_swap(8, 1), "slides off the stack over a lower column")
	run_for(b, 1.2)
	check(crushes.size() == 1 and b.grid[11][2] == f, "falls down the lower column and crushes the block under it")
	b.free()

	b = make()
	place(b, 11, 0, 0)
	place(b, 11, 2, 1)
	place(b, 10, 2, 1, "metal")
	b.allow_vertical_swap = true
	check(not b.try_swap_vertical(11, 2, -1) and not b.try_swap_vertical(10, 2, 1), "it never swaps vertically")
	b.free()

	# every heavy kind (metal, stone and mummy) follows the same rule
	for sp in ["metal", "scale", "mummy"]:
		b = make()
		var left = place(b, 10, 2, 1, sp)
		place(b, 10, 3, 4)
		check(b.can_swap(10, 1) and b.try_swap(10, 1), "%s: moves left into an empty cell with a block on the right" % sp)
		check(b.grid[10][1] == left and b.grid[10][2] == null, "%s: left move done" % sp)
		b.free()

		b = make()
		var right = place(b, 10, 1, 1, sp)
		place(b, 10, 0, 4)
		check(b.can_swap(10, 1) and b.try_swap(10, 1), "%s: moves right into an empty cell with a block on the left" % sp)
		check(b.grid[10][2] == right and b.grid[10][1] == null, "%s: right move done" % sp)
		b.free()

		b = make()
		place(b, 10, 2, 1, sp)
		place(b, 10, 1, 3)
		place(b, 10, 3, 4)
		check(not b.can_swap(10, 1) and not b.can_swap(10, 2) and not b.try_swap(10, 2),
			"%s: is refused toward a block and a neighbour is refused toward it" % sp)
		b.free()

		b = make()
		var tied = place(b, 10, 2, 1, sp)
		place(b, 10, 3, 4)
		tied.bound = 3.0
		check(not b.can_swap(10, 1) and not b.try_swap(10, 1), "%s: refused while bound > 0" % sp)
		b.free()

		b = make()
		var first = place(b, 10, 0, 1, sp)
		check(b.try_swap(10, 0) and b.grid[10][1] == first and b.grid[10][0] == null,
			"%s: in the first column it slides right into the empty cell" % sp)
		b.free()

		b = make()
		var last = place(b, 10, 5, 1, sp)
		check(b.try_swap(10, 4) and b.grid[10][4] == last and b.grid[10][5] == null,
			"%s: in the last column it slides left into the empty cell" % sp)
		b.free()

		b = make()
		for c in 6:
			place(b, 11, c, [0, 1, 2, 3, 4, 0][c])
		place(b, 10, 3, 4)
		var across = place(b, 10, 0, 2, sp)
		b.press(b.cell_center(Vector2i(0, 10)))
		b.drag(b.cell_center(Vector2i(5, 10)))
		b.release()
		run_for(b, 0.5)
		check(b.grid[10][2] == across, "%s: a drag across empty cells stops beside the first block" % sp)
		if sp != "metal":
			check(int(across.get("hits", 0)) == 0, "%s: that drag is not a tap" % sp)
		b.free()

		b = make()
		place(b, 11, 1, 0)
		place(b, 11, 2, 1)
		place(b, 10, 1, 2)
		place(b, 9, 1, 3)
		var over = place(b, 8, 1, 4, sp)
		check(b.try_swap(8, 1), "%s: slides off the stack over a lower column" % sp)
		run_for(b, 1.2)
		if sp == "metal":
			check(b.grid[11][2] == over, "metal: falls down the lower column and crushes the block under it")
		else:
			check(b.grid[10][2] == over and b.grid[11][2] != null, "%s: falls onto the block under the gap" % sp)
		b.free()

		b = make()
		place(b, 11, 2, 0)
		place(b, 10, 2, 1, sp)
		b.allow_vertical_swap = true
		b.allow_diagonal_swap = true
		check(not b.try_swap_vertical(10, 2, -1) and not b.try_swap_vertical(10, 2, 1)
				and not b.can_swap_diagonal(Vector2i(2, 10), Vector2i(1, 1)) and not b.can_swap_diagonal(Vector2i(2, 10), Vector2i(-1, 1)),
			"%s: never moves vertically or on the diagonal" % sp)
		b.free()

	# hints and simulated swaps never use an illegal metal move
	b = make()
	place(b, 11, 0, 1)
	place(b, 11, 1, 1)
	place(b, 11, 2, 0)
	place(b, 11, 3, 1, "metal")
	check(b.find_matchable_cells().is_empty() and not b.has_productive_swap(), "a swap with the metal block is never offered as a possible match")
	var bot = load("res://scripts/live/live_bot.gd").new()
	bot.setup(b, 0.1)
	check(bot._best_swap().is_empty(), "the live bot never tries an illegal metal move")
	bot.free()
	b.free()


func _test_powers() -> void:
	var b = make()
	place(b, 11, 2, 1, "metal")
	check(b.destroy_cells([Vector2i(2, 11)], "sun_beam", false) == 1, "a spell destroys the metal block")
	run_for(b, 1.0)
	check(b.grid[11][2] == null and clears.size() == 1 and clears[0][1] == "power", "metal_cleared(\"power\")")
	check(b.destroyed_history.size() == 1 and String(b.destroyed_history[0].sp) == "metal", "a destroyed metal block is kept for the Ankh like any other block")
	b.free()

	b = make()
	place(b, 11, 0, 1, "metal")
	place(b, 11, 3, 2)
	b.power_clear_top(4, true)
	run_for(b, 1.0)
	check(count_blocks(b) == 0, "the revive clear destroys it too")
	b.free()


func _test_other_mechanics() -> void:
	var b = make()
	place(b, 11, 0, 1, "metal")
	place(b, 11, 1, 2)
	check(b.negative_cells() == [Vector2i(0, 11)], "negative_cells lists the metal block")
	check(b.can_mummy_target(Vector2i(0, 11)), "the Wandering Mummy can now target metal")
	check(b.make_walk_mummy(Vector2i(0, 11), true), "Lv.3 converts it into a white mummy")
	run_for(b, 1.7)
	check(b.grid[11][0].sp == "wild" and int(b.grid[11][0].walk) == 2, "the converted metal block is a universal walking mummy")
	b.free()

	b = make()
	place(b, 11, 0, 0, "mummy")
	place(b, 11, 1, 1, "metal")
	check(b._mummy_safe_targets(Vector2i(0, 11)).is_empty(), "a red mummy does not swap with it")
	b.free()

	b = make()
	for c in 6:
		place(b, 11, c, [0, 1, 2, 0, 1, 2][c])
	b.grid[11][1].sp = "metal"
	place(b, 11, 0, 4)
	b.grid[11][0].walk = 1
	place(b, 11, 2, 4)
	place(b, 11, 3, 4)
	check(b.walk_next_cell(Vector2i(0, 11), b.grid[11][0]).x < 0, "the walking mummy does not cross it")
	b.free()

	b = make()
	place(b, 11, 0, 0, "ink")
	var keep = place(b, 11, 1, 3, "metal")
	run_for(b, 8.5)
	check(b.grid[11][1] == keep and keep.sp == "metal" and int(keep.t) == 3, "the ink never paints it")
	b.free()

	b = make()
	place(b, 11, 0, 1)
	b.grid[11][0].burn = true
	place(b, 11, 1, 1)
	place(b, 11, 2, 1)
	place(b, 11, 5, 1, "metal")
	run_for(b, 1.0)
	check(b.grid[11][5] != null, "the Duat blast only detonates normal blocks (same rule as sand)")
	b.free()


func _test_drop() -> void:
	var b = make()
	for c in 6:
		for r in range(8, 12):
			place(b, r, c, (r + 2 * c) % 5)
	var before := count_blocks(b)
	check(b.drop_metal(3) == 3 and b.metal_count() == 3, "drop_metal(3) creates 3 metal blocks in different columns")
	var cols := {}
	for c in 6:
		for r in 12:
			if b.grid[r][c] != null and b.grid[r][c].sp == "metal":
				cols[c] = r
				check(b.grid[r][c].s == b.S.FALL and b.grid[r][c].fy < 0.0, "column %d: it comes in falling from above" % c)
	check(cols.size() == 3, "never two in the same column")
	run_for(b, 0.2)
	check(crushes.is_empty(), "nothing is crushed before it arrives")
	run_for(b, 1.0)
	check(crushes.size() == 3 and lands.size() == 3, "each metal block of the wave crushes the top of its column")
	check(b.metal_count() == 3 or not clears.is_empty(), "the 3 metal blocks are on the board")
	check(count_blocks(b) <= before, "each one took the cell of the block it crushed")
	b.free()

	b = make()
	for c in 6:
		for r in 12:
			place(b, r, c, (r + 2 * c) % 5)
	check(b.drop_metal(2) == 0, "full columns get none")
	b.free()

	# the floor under it opens while it is still in the sky: no jump, and it lands on the floor
	b = make()
	place(b, 11, 0, 0)
	for c in range(1, 6):
		for r in 12:
			place(b, r, c, (r + 2 * c) % 5)
	b.drop_metal(1)
	run_for(b, 0.1)
	b.grid[11][0] = null
	var last := -99999.0
	var smooth := true
	for i in 90:
		b.step(DT)
		for r in 12:
			var k = b.grid[r][0]
			if k != null:
				var y: float = r * b.CELL + k.fy
				if y < last - 0.01 or (last > -9999.0 and y - last > b.CELL):
					smooth = false
				last = y
	check(smooth and b.grid[11][0] != null and b.grid[11][0].sp == "metal" and crushes.is_empty(), "it falls smoothly to the floor when its column empties in mid air")
	b.free()


func _test_wave_data() -> void:
	var data = root.get_node("Data")
	check(data.METAL_ACTIVE_LEVEL == 9 and not data.metal_wave_active(8, 9999.0) and data.metal_wave_active(9, 0.0), "wave active from phase 9, no time shortcut")
	check(is_equal_approx(data.METAL_FIRST_TIMER, 60.0) and is_equal_approx(data.METAL_FIRST_INTERVAL, 60.0), "first timer and first interval 60 s")
	var want := {9: 60.0, 10: 57.0, 11: 54.0, 12: 51.0, 13: 48.0, 14: 45.0, 15: 42.0, 16: 40.0, 17: 40.0, 40: 40.0}
	var ok := true
	for ph in want:
		ok = ok and is_equal_approx(data.metal_interval_for_phase(ph), want[ph])
	check(ok, "interval 60 s at phase 9, -3 s per phase, floor 40 s")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var one := true
	for ph in [9, 10, 11, 12]:
		for i in 300:
			one = one and data.metal_roll_count(ph, rng) == 1
	check(one, "phases 9-12: always 1")
	for ph in [13, 20]:
		var hist := {1: 0, 2: 0, 3: 0}
		for i in 6000:
			var n: int = data.metal_roll_count(ph, rng)
			hist[n] = int(hist.get(n, 0)) + 1
		check(hist.size() == 3 and hist[1] > 1800 and hist[2] > 1800 and hist[3] > 1800, "phase %d: uniform 1-3 %s" % [ph, hist])


func _run_game_tests() -> void:
	_test_wave_data()
	var GameScript = load("res://scripts/game_3d.gd")
	var RunState = load("res://scripts/run_state.gd")
	var game = GameScript.new("ra")
	root.add_child(game)
	await process_frame
	game.skip_intro()
	game.demo_reset()
	game.phase = 9
	check(game._threat_wave_live("metal"), "the card is live at phase 9")
	game.phase = 8
	check(not game._threat_wave_live("metal"), "no metal card at phase 8")
	game.phase = 9
	game.board.rise_speed = 0.0
	game.metal_next_count = 0
	game.metal_timer = 10.6
	game._process(0.1)
	check(not game.metal_widget.visible, "card hidden at 10.5 s")
	for i in 8:
		game._process(0.1)
	check(game.metal_widget.visible and int(game._threat_secs["metal"]) == 10 and int(game.metal_next_count) == 1, "card visible in the last 10 s with the countdown and the count %s" % [[game.metal_widget.visible, game._threat_secs["metal"], game.metal_next_count, game.metal_timer]])
	game.metal_timer = 0.05
	game._process(0.1)
	check(game.board.metal_count() == 1, "the wave drops the announced count")
	check(is_equal_approx(game.metal_timer, 60.0), "next wave in 60 s at phase 9")
	var texts := []
	for l in game.callouts.find_children("*", "Label", true, false):
		texts.append(l.text)
	check(TranslationServer.translate("BANNER_METAL_ATTACK") in texts, "banner BANNER_METAL_ATTACK on screen %s" % [texts])
	game.phase = 14
	game.metal_timer = 10.05
	game._process(0.1)
	check(int(game.metal_next_count) >= 1 and int(game.metal_next_count) <= 3, "phase 13+: the count is rolled 1-3 when the card appears")

	# save / load, with a metal block in mid crush
	game.demo_reset()
	game.phase = 11
	game.metal_timer = 33.25
	game.metal_interval = 54.0
	game.metal_next_count = 2
	var mb = game.board.new_block(4)
	mb.sp = "metal"
	mb.s = game.board.S.FALL
	mb.fy = -40.0
	mb.metal_spent = true
	game.board.grid[11][2] = mb
	var d: Dictionary = JSON.parse_string(JSON.stringify(RunState.serialize(game)))
	var g2 = GameScript.new("ra")
	root.add_child(g2)
	await process_frame
	RunState.restore(g2, d)
	var rb = g2.board.grid[11][2]
	check(rb != null and rb.sp == "metal" and int(rb.t) == 4 and bool(rb.metal_spent) and is_equal_approx(rb.fy, -40.0), "save/load keeps the metal block and its fall")
	check(is_equal_approx(g2.metal_timer, 33.25) and is_equal_approx(g2.metal_interval, 54.0) and int(g2.metal_next_count) == 2, "save/load keeps the wave clock and the announced count")
	game.queue_free()
	g2.queue_free()
	await process_frame
	TranslationServer.set_locale("en")
	check(TranslationServer.translate("BANNER_METAL_ATTACK") == "METAL FALLING!", "EN text")
	TranslationServer.set_locale("pt_BR")
	check(TranslationServer.translate("BANNER_METAL_ATTACK") == "METAL CAINDO!", "pt_BR text")
	print("RESULT metal_block: %d ok, %d fail" % [passes, fails])
	quit(1 if fails > 0 else 0)
