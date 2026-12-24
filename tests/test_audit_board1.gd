extends SceneTree
## Auditoria board 1: BUG 21 (raise during Eclipse / phase hold), BUG 22 (swap into row 0 during push),
## BUG 24 (silent revive light-burst). Run: godot --headless --path . -s res://tests/test_audit_board1.gd

const BoardScript = preload("res://scripts/board.gd")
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


func _initialize() -> void:
	create_timer(60.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	_test_bug21_raise_now()
	_test_bug21_step_push()
	_test_bug22_swap_into_top_during_push()
	_test_bug24_silent_revive_burst()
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
	b._new_next_row()
	return b


func _test_bug21_raise_now() -> void:
	var b = _make_board()
	b.time_stop = true
	check(not b.raise_now() and not b.push_active, "bug21: Eclipse stops raise_now")
	b.time_stop = false
	b.rise_held = true
	check(not b.raise_now() and not b.push_active, "bug21: rise_held stops raise_now")
	b.rise_held = false
	check(b.raise_now(), "bug21: raise_now works when time is running")
	b.free()


func _test_bug21_step_push() -> void:
	var b = _make_board()
	check(b.raise_now(), "bug21: raise starts")
	b.time_stop = true
	var rows: int = b.rows_in
	for i in 20:
		b.step(DT)
	check(b.push_active and b.rows_in == rows, "bug21: the push holds during Eclipse")
	b.time_stop = false
	b.push_active = false
	b.rise_offset = 0.0
	check(b.raise_now(), "bug21: second raise starts")
	b.rise_held = true
	rows = b.rows_in
	for i in 20:
		b.step(DT)
	check(b.push_active and b.rows_in == rows, "bug21: the push holds during rise_held")
	b.free()


func _test_bug22_swap_into_top_during_push() -> void:
	var b = _make_board()
	b.grid[1][2] = b.new_block(3)
	b.allow_vertical_swap = true
	check(b.raise_now() and b.push_active, "bug22: push starts with row 0 empty")
	check(b.try_swap_vertical(1, 2, -1), "bug22: block swaps up into row 0 during the push")
	var moved = b.grid[0][2]
	check(moved != null and int(moved.t) == 3, "bug22: block is in row 0 while the push runs")
	for i in 20:
		b.step(DT)
	check(b.grid[0][2] != null and is_same(b.grid[0][2], moved) and not b.push_active,
		"bug22: the block in row 0 is not overwritten when the push lands")
	check(is_equal_approx(float(b.rise_offset), float(b.push_from)), "bug22: the aborted push snaps back")
	b.free()


func _test_bug24_silent_revive_burst() -> void:
	var b = _make_board()
	b.grid[0][0] = b.new_block(0)
	b.grid[3][2] = b.new_block(3)
	b.grid[3][2].sp = "light_burst"
	b.grid[4][2] = b.new_block(4)
	var blocks: Array = []
	var destroyed: Array = []
	b.blocks_cleared.connect(func(count: int, chain_level: int, from_power: bool, center: Vector2, symbol: int):
		blocks.append([count, chain_level, from_power, center, symbol]))
	b.cells_destroyed.connect(func(count: int, symbol_counts: Dictionary, radiant_counts: Dictionary, source_spell: String, is_true_match: bool, center: Vector2):
		destroyed.append([count, source_spell]))
	b.revive()
	check(blocks.is_empty() and destroyed.is_empty(), "bug24: revive light-burst neighbours clear without signals")
	check(b.grid[4][2] != null and b.grid[4][2].s == b.S.CLEAR, "bug24: the neighbour outside the top rows is still cleared")
	check(b.last_bursts.is_empty(), "bug24: no burst FX events during the silent revive")
	b.free()
