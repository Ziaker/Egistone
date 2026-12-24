extends SceneTree
## Arriving blocks (the seven waves falling from the sky) take no room until their drawing reaches the cell.
## Run: godot --headless --path . -s res://tests/test_arriving_blocks.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const RunState = preload("res://scripts/run_state.gd")
const DT := 1.0 / 60.0
const KINDS := [
	{"drop": "scales", "sp": "scale"},
	{"drop": "mummies", "sp": "mummy"},
	{"drop": "sand", "sp": "sand"},
	{"drop": "seal", "sp": "seal"},
	{"drop": "ink", "sp": "ink"},
	{"drop": "metal", "sp": "metal"},
	{"drop": "chameleon", "sp": "chameleon"},
]

var passes := 0
var fails := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_test_save_old()
	for entry in KINDS:
		_test_using(entry)
	_test_metal_beside_arriving()
	_test_two_in_column()
	_test_stone_under_over_gap()
	_test_full_column_refuses()
	_test_only_arriving_or_empty_refused()
	_test_diagonal_and_vertical()
	_test_drag_over_arriving()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _make_board():
	var b = BoardScript.new()
	b.rng.seed = 7
	b._empty_grid()
	b.rise_speed = 0.0
	b.grace_time = 999.0
	b.running = true
	b.over = false
	b.allow_vertical_swap = false
	b.allow_diagonal_swap = false
	return b


func _controlled_drop(b, entry: Dictionary, count: int = 1, top_row: int = 9, cols: Array = [2]) -> Array:
	for c in b.COLS:
		if not cols.has(c):
			b.grid[0][c] = b.new_block((c + 1) % b.types)
	for c in cols:
		for r in range(top_row, b.ROWS):
			b.grid[r][c] = b.new_block((r + 2 * c) % b.types)
	var made := int(b.call("drop_" + String(entry["drop"]), count))
	for c in b.COLS:
		if not cols.has(c):
			b.grid[0][c] = null
	var out := []
	if made > 0:
		for c in cols:
			for r in range(0, top_row):
				var blk = b.grid[r][c]
				if blk != null and String(blk.sp) == String(entry["sp"]):
					out.append([blk, r, c])
	return out


func _cell_of(b, blk) -> Vector2i:
	for r in b.ROWS:
		for c in b.COLS:
			if b.grid[r][c] != null and is_same(b.grid[r][c], blk):
				return Vector2i(c, r)
	return Vector2i(-1, -1)


func _count_ref(b, blk) -> int:
	var n := 0
	for r in b.ROWS:
		for c in b.COLS:
			if b.grid[r][c] != null and is_same(b.grid[r][c], blk):
				n += 1
	return n


func _block_count(b) -> int:
	var n := 0
	for r in b.ROWS:
		for c in b.COLS:
			if b.grid[r][c] != null:
				n += 1
	return n


func _has_duplicate(b) -> bool:
	var seen := []
	for r in b.ROWS:
		for c in b.COLS:
			var x = b.grid[r][c]
			if x == null:
				continue
			for y in seen:
				if is_same(x, y):
					return true
			seen.append(x)
	return false


func _drawn_y(b, blk) -> float:
	var p := _cell_of(b, blk)
	if p.x < 0:
		return INF
	return float(p.y) * b.CELL + float(blk.fy)


func _spare_type(b, avoid: Array) -> int:
	for t in b.types:
		if not avoid.has(t):
			return t
	return 0


func _test_save_old() -> void:
	var b = _make_board()
	var blk = b.new_block(2)
	blk.sp = "sand"
	blk.sky = true
	var d: Dictionary = RunState._block_to_dict(blk)
	check(bool(d.get("sky", false)), "save keeps the arriving flag")
	var back = RunState._block_from_dict(b, d)
	check(bool(back.get("sky", false)), "restore reads the arriving flag")
	var old := d.duplicate()
	old.erase("sky")
	var oldb = RunState._block_from_dict(b, old)
	check(not bool(oldb.get("sky", true)) and is_equal_approx(float(oldb.fy), 0.0), "old save without the flag restores safely")
	b.free()


func _test_using(entry: Dictionary) -> void:
	var sp := String(entry["sp"])
	var b = _make_board()
	var got := _controlled_drop(b, entry, 1)
	check(got.size() == 1, "%s: one sky block after the drop" % sp)
	if got.is_empty():
		b.free()
		return
	var sky = got[0][0]
	var r0: int = int(got[0][1])
	var c0: int = int(got[0][2])
	var y0: float = float(r0) * b.CELL + float(sky.fy)
	check(b._arriving(r0, c0) and bool(sky.get("sky", false)), "%s: starts as arriving above the well" % sp)
	var hits0 := int(sky.get("hits", 0))
	var moves0 := int(sky.get("sand_moves", 0))
	b.press(b.cell_center(Vector2i(c0, r0)))
	check(not b.drag_active and not b._buf_active and int(sky.get("hits", 0)) == hits0 \
			and int(sky.get("sand_moves", 0)) == moves0, "%s: press on the arriving block grabs nothing" % sp)
	b.release()
	var nc := c0 - 1 if c0 > 0 else c0 + 1
	var avoid := [int(sky.t)]
	for rr in range(r0 + 1, b.ROWS):
		if b.grid[rr][c0] != null:
			avoid.append(int(b.grid[rr][c0].t))
	var nb = b.new_block(_spare_type(b, avoid))
	b.grid[r0][nc] = nb
	var left := mini(c0, nc)
	check(b.can_swap(r0, left), "%s: the neighbour stone can enter the arriving cell" % sp)
	check(b.try_swap(r0, left), "%s: the swap into the arriving cell is accepted" % sp)
	if sp == "metal":
		check(sky.s == b.S.FALL, "metal: keeps FALL when lifted")
	check(_cell_of(b, sky).x == c0 and is_equal_approx(_drawn_y(b, sky), y0),
		"%s: the lift keeps the column and the drawn y" % sp)
	var prev_y := y0
	var smooth := true
	var col_ok := true
	var max_step: float = b.CELL / b.FALL_STEP * DT + 0.5
	for i in 90:
		b.step(DT)
		var p := _cell_of(b, sky)
		if p.x < 0:
			smooth = false
			break
		if p.x != c0:
			col_ok = false
		var y: float = float(p.y) * b.CELL + float(sky.fy)
		if y < prev_y - 0.01 or y - prev_y > max_step:
			smooth = false
		prev_y = y
	check(smooth and col_ok, "%s: it falls smoothly and keeps its column" % sp)
	if sp == "metal":
		check(is_same(b.grid[r0][c0], sky) and sky.s == b.S.IDLE and _count_ref(b, nb) == 0,
			"metal: crushes the moved stone and stops in its cell")
		check(_count_ref(b, sky) == 1 and not _has_duplicate(b) and _block_count(b) == 4,
			"metal: no block lost or duplicated")
	else:
		check(_count_ref(b, sky) == 1 and _count_ref(b, nb) == 1 and not _has_duplicate(b) and _block_count(b) == 5,
			"%s: both blocks rest, no block lost or duplicated" % sp)
	var arrived := _cell_of(b, sky)
	if sp == "scale" or sp == "mummy":
		var ncol2 := arrived.x - 1 if arrived.x > 0 else arrived.x + 1
		var nb2 = b.new_block(_spare_type(b, [int(sky.t)]))
		b.grid[arrived.y][ncol2] = nb2
		check(not b.can_swap(arrived.y, mini(arrived.x, ncol2)) and not b.try_swap(arrived.y, mini(arrived.x, ncol2)),
			"%s: once arrived it blocks the swap again" % sp)
	elif sp == "metal":
		var ncol3 := arrived.x - 1 if arrived.x > 0 else arrived.x + 1
		var nb3 = b.new_block(_spare_type(b, [int(sky.t)]))
		b.grid[arrived.y][ncol3] = nb3
		check(not b.metal_can_move(arrived.y, arrived.x) and not b.can_swap(arrived.y, mini(arrived.x, ncol3)),
			"metal: a lateral neighbour locks metal_can_move")
		b.grid[arrived.y][ncol3] = null
		check(b.metal_can_move(arrived.y, arrived.x) and b.can_swap(arrived.y, mini(arrived.x, ncol3)),
			"metal: with both sides empty it can move again")
	else:
		var ncol4 := arrived.x - 1 if arrived.x > 0 else arrived.x + 1
		var nb4 = b.new_block(_spare_type(b, [int(sky.t)]))
		b.grid[arrived.y][ncol4] = nb4
		var l4 := mini(arrived.x, ncol4)
		check(b.can_swap(arrived.y, l4) and b.try_swap(arrived.y, l4),
			"%s: once arrived it swaps normally" % sp)
	b.free()


func _test_metal_beside_arriving() -> void:
	var b = _make_board()
	var got := _controlled_drop(b, {"drop": "sand", "sp": "sand"}, 1)
	check(got.size() == 1, "metal beside arriving: sand dropped")
	if got.is_empty():
		b.free()
		return
	var sky = got[0][0]
	var r0: int = int(got[0][1])
	var c0: int = int(got[0][2])
	var mc := c0 - 1 if c0 > 0 else c0 + 1
	var m = b.new_block(_spare_type(b, [int(sky.t)]))
	m.sp = "metal"
	b.grid[r0][mc] = m
	check(b.metal_can_move(r0, mc), "metal: arriving neighbour counts as empty for metal_can_move")
	var away := mc - 1 if mc > 0 else mc + 1
	check(b.can_swap(r0, mini(mc, away)), "metal: can slide away into the empty side beside an arriving block")
	var left_in := mini(mc, c0)
	check(b.can_swap(r0, left_in), "metal: can slide into the arriving block's cell")
	check(b.try_swap(r0, left_in), "metal: the move into the arriving cell is accepted")
	check(is_same(b.grid[r0][c0], m) and is_same(b.grid[r0 - 1][c0], sky) and b._arriving(r0 - 1, c0),
		"metal: moved in, the arriving block was lifted above it")
	b.free()


func _test_two_in_column() -> void:
	var b = _make_board()
	for c in b.COLS:
		if c != 2:
			b.grid[0][c] = b.new_block((c + 1) % b.types)
	for r in range(9, b.ROWS):
		b.grid[r][2] = b.new_block((r + 4) % b.types)
	check(int(b.call("drop_sand", 1)) == 1, "two arriving: first sand dropped")
	check(int(b.call("drop_sand", 1)) == 1, "two arriving: second sand dropped in the same column")
	for c in b.COLS:
		if c != 2:
			b.grid[0][c] = null
	var lower = b.grid[8][2]
	var upper = b.grid[7][2]
	check(lower != null and lower.sp == "sand" and upper != null and upper.sp == "sand" \
			and b._arriving(8, 2) and b._arriving(7, 2), "two arriving: both sky blocks are in column 2")
	if lower == null or upper == null:
		b.free()
		return
	for t in b.types:
		if t != int(lower.t) and t != int(upper.t):
			b.grid[9][2].t = t
			break
	var y1 := _drawn_y(b, lower)
	var y2 := _drawn_y(b, upper)
	var avoid := [int(lower.t), int(upper.t), int(b.grid[9][2].t)]
	var nb = b.new_block(_spare_type(b, avoid))
	b.grid[8][1] = nb
	check(b.can_swap(8, 1) and b.try_swap(8, 1), "two arriving: a stone can enter the lower arriving cell")
	check(_cell_of(b, upper) == Vector2i(2, 6) and _cell_of(b, lower) == Vector2i(2, 7),
		"two arriving: both are lifted above the stone in the same order")
	check(is_equal_approx(_drawn_y(b, upper), y2) and is_equal_approx(_drawn_y(b, lower), y1),
		"two arriving: their drawn positions do not jump")
	for i in 90:
		b.step(DT)
	check(_cell_of(b, upper) == Vector2i(2, 6) and _cell_of(b, lower) == Vector2i(2, 7),
		"two arriving: they land stacked in the same order")
	check(_count_ref(b, upper) == 1 and _count_ref(b, lower) == 1 and _count_ref(b, nb) == 1 and not _has_duplicate(b),
		"two arriving: no block lost or duplicated")
	b.free()


func _test_stone_under_over_gap() -> void:
	var b = _make_board()
	var got := _controlled_drop(b, {"drop": "sand", "sp": "sand"}, 1)
	check(got.size() == 1, "under gap: sand dropped")
	if got.is_empty():
		b.free()
		return
	var sky = got[0][0]
	var r0: int = int(got[0][1])
	var c0: int = int(got[0][2])
	b.grid[r0 + 1][c0] = null
	var avoid := [int(sky.t)]
	for rr in range(r0 + 2, b.ROWS):
		if b.grid[rr][c0] != null:
			avoid.append(int(b.grid[rr][c0].t))
	var nc := c0 - 1 if c0 > 0 else c0 + 1
	var nb = b.new_block(_spare_type(b, avoid))
	b.grid[r0][nc] = nb
	var left := mini(c0, nc)
	check(b.can_swap(r0, left) and b.try_swap(r0, left), "under gap: stone enters the arriving cell")
	for i in 90:
		b.step(DT)
	check(is_same(b.grid[r0 + 1][c0], nb) and is_same(b.grid[r0][c0], sky),
		"under gap: the stone falls to the next row and the sky block lands on it")
	check(_count_ref(b, sky) == 1 and _count_ref(b, nb) == 1 and not _has_duplicate(b),
		"under gap: no block lost or duplicated")
	b.free()


func _test_full_column_refuses() -> void:
	var b = _make_board()
	var got := _controlled_drop(b, {"drop": "sand", "sp": "sand"}, 1, 1)
	check(got.size() == 1 and b._arriving(0, 2), "full column: sky block at the top row")
	if got.is_empty():
		b.free()
		return
	var sky = got[0][0]
	var nb = b.new_block(_spare_type(b, [int(sky.t)]))
	b.grid[0][1] = nb
	check(not b.can_swap(0, 1) and not b.try_swap(0, 1), "full column: no room above refuses the move")
	b.free()


func _test_only_arriving_or_empty_refused() -> void:
	var b = _make_board()
	var got := _controlled_drop(b, {"drop": "sand", "sp": "sand"}, 1)
	check(got.size() == 1, "only arriving/empty: sand dropped")
	if not got.is_empty():
		check(not b.can_swap(8, 1) and not b.try_swap(8, 1), "arriving + empty is not a move")
		check(not b.can_swap_diagonal(Vector2i(1, 7), Vector2i(1, 1)), "arriving + empty diagonal is not a move")
	b.free()
	b = _make_board()
	for c in b.COLS:
		if c != 2 and c != 3:
			b.grid[0][c] = b.new_block((c + 1) % b.types)
	for c in [2, 3]:
		for r in range(9, b.ROWS):
			b.grid[r][c] = b.new_block((r + 2 * c) % b.types)
	var made := int(b.call("drop_sand", 2))
	for c in b.COLS:
		if c != 2 and c != 3:
			b.grid[0][c] = null
	check(made == 2 and b._arriving(8, 2) and b._arriving(8, 3), "two arriving: dropped side by side")
	check(not b.can_swap(8, 2) and not b.try_swap(8, 2), "two arriving blocks are not a move")
	b.free()


func _test_drag_over_arriving() -> void:
	for free_drag in [false, true]:
		var b: Variant = _make_board()
		b.allow_diagonal_swap = bool(free_drag)
		var drop: Array = _controlled_drop(b, {"drop": "sand", "sp": "sand"}, 1)
		if drop.is_empty():
			check(false, "drag over arriving sand: drop returned no block (free=%s)" % str(free_drag))
			b.free()
			continue
		var sand: Variant = drop[0][0]
		var r0: int = int(drop[0][1])
		var c0: int = int(drop[0][2])
		var neighbour: Variant = b.new_block(_spare_type(b, [int(sand.t)]))
		b.grid[r0][c0 - 1] = neighbour
		b.drag_active = true
		b.drag_cell = Vector2i(c0, r0)
		b._drag_stone = sand
		b.drag_start = b.cell_center(b.drag_cell)
		var target: Vector2 = b.cell_center(Vector2i(c0 - 1, r0))
		b.drag(target)
		check(b.drag_active == false, "drag over arriving sand must end the drag (free=%s)" % str(free_drag))
		check(is_same(b.grid[r0][c0 - 1], neighbour), "drag over arriving sand must not move the neighbour (free=%s)" % str(free_drag))
		check(is_same(b.grid[r0][c0], sand), "drag over arriving sand must leave the sand in place (free=%s)" % str(free_drag))
		b.free()


func _test_diagonal_and_vertical() -> void:
	var b = _make_board()
	var got := _controlled_drop(b, {"drop": "sand", "sp": "sand"}, 1)
	if got.is_empty():
		check(false, "diagonal: sand dropped")
		b.free()
		return
	var sky = got[0][0]
	var r0: int = int(got[0][1])
	var c0: int = int(got[0][2])
	var y0 := _drawn_y(b, sky)
	var nb = b.new_block(_spare_type(b, [int(sky.t)]))
	b.grid[r0 - 1][c0 - 1] = nb
	b.allow_diagonal_swap = true
	check(b.can_swap_diagonal(Vector2i(c0 - 1, r0 - 1), Vector2i(1, 1)), "diagonal: accepted into the arriving cell")
	check(b.try_swap_diagonal(Vector2i(c0 - 1, r0 - 1), Vector2i(1, 1)), "diagonal: swap succeeds")
	check(is_same(b.grid[r0][c0], nb) and is_same(b.grid[r0 - 1][c0], sky) and _cell_of(b, sky).x == c0 \
			and is_equal_approx(_drawn_y(b, sky), y0),
		"diagonal: the stone moved in and the arriving block was lifted")
	b.free()
	b = _make_board()
	got = _controlled_drop(b, {"drop": "sand", "sp": "sand"}, 1)
	if got.is_empty():
		check(false, "vertical: sand dropped")
		b.free()
		return
	sky = got[0][0]
	r0 = int(got[0][1])
	c0 = int(got[0][2])
	y0 = _drawn_y(b, sky)
	nb = b.new_block(_spare_type(b, [int(sky.t)]))
	b.grid[r0 - 1][c0] = nb
	b.allow_vertical_swap = true
	check(not b.vertical_ok(Vector2i(c0, r0 - 1)), "vertical: arriving counts as empty in vertical_ok")
	check(b.try_swap_vertical(r0 - 1, c0, 1), "vertical: swap down into the arriving cell succeeds")
	check(is_same(b.grid[r0][c0], nb) and is_same(b.grid[r0 - 1][c0], sky) and _cell_of(b, sky).x == c0 \
			and is_equal_approx(_drawn_y(b, sky), y0),
		"vertical: the stone moved in and the arriving block was lifted")
	b.free()
