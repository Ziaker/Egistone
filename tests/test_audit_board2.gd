extends SceneTree
## BUG 25-28 fixes from the board audit. Run: godot --headless --path . -s res://tests/test_audit_board2.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const DT: float = 1.0 / 60.0

var passes: int = 0
var fails: int = 0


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
	_test_rock_falling()
	_test_sky_block_not_grabbed()
	_test_mummy_falling()
	_test_mummy_destroyed_history()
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


func _test_rock_falling() -> void:
	var b = _make_board()
	var rock = b.new_block(0)
	rock.sp = "scale"
	rock.sky = true
	rock.fy = -b.CELL * 0.5
	b.grid[10][2] = rock
	check(not b._arriving(10, 2), "rock: mid-air state is outside the sky-arriving guard")
	check(not b.tap_rock(Vector2i(2, 10)), "rock: tap ignored while still falling (fy < 0)")
	check(is_same(b.grid[10][2], rock) and int(rock.get("hits", 0)) == 0, "rock: falling rock is not chipped")
	rock.sky = false
	rock.fy = 0.0
	check(b.tap_rock(Vector2i(2, 10)) and int(rock.get("hits", 0)) == 1, "rock: tap works once landed")
	b.free()


func _test_sky_block_not_grabbed() -> void:
	var b = _make_board()
	var nb = b.new_block(0)
	b.grid[10][1] = nb
	var ink = b.new_block(2)
	ink.sp = "ink"
	ink.sky = true
	ink.fy = -b.CELL * 0.5
	b.grid[10][2] = ink
	check(not b._arriving(10, 2), "sky block: mid-air state is outside the sky-arriving guard")
	b.press(b.cell_center(Vector2i(2, 10)))
	check(not b.drag_active and b._buf_active, "sky block: press while falling buffers instead of grabbing")
	var serial0: int = int(b.move_serial)
	b.drag(b.cell_center(Vector2i(1, 10)))
	check(is_same(b.grid[10][2], ink) and is_same(b.grid[10][1], nb) and int(b.move_serial) == serial0,
		"sky block: dragging inside the buffer does not swap the falling block")
	b.release()
	check(is_same(b.grid[10][2], ink) and int(b.move_serial) == serial0, "sky block: release does not swap it either")
	b.free()


func _test_mummy_falling() -> void:
	var b = _make_board()
	var m = b.new_block(1)
	m.sp = "mummy"
	m.sky = true
	m.fy = -b.CELL * 0.5
	b.grid[10][2] = m
	check(not b._arriving(10, 2), "mummy: mid-air state is outside the sky-arriving guard")
	b.press(b.cell_center(Vector2i(2, 10)))
	check(is_same(b.grid[10][2], m) and int(m.get("hits", 0)) == 0, "mummy: taps ignored while still falling (fy < 0)")
	check(not b.drag_active and b._buf_active, "mummy: press while falling buffers instead of tapping")
	m.sky = false
	m.fy = 0.0
	b.press(b.cell_center(Vector2i(2, 10)))
	check(is_same(b.grid[10][2], m) and int(m.get("hits", 0)) == 0 and not b._buf_active and b.drag_active,
		"mummy: press works once landed and starts a drag without counting the tap")
	b.release()
	check(is_same(b.grid[10][2], m) and int(m.get("hits", 0)) == 1, "mummy: release without dragging counts one tap")
	b.free()


func _test_mummy_destroyed_history() -> void:
	var b = _make_board()
	var m = b.new_block(3)
	m.sp = "mummy"
	b.grid[10][2] = m
	var gone: Array = []
	b.special_gone.connect(func(sp): gone.append(sp))
	for i in b.MUMMY_HITS:
		b.tap_mummy(Vector2i(2, 10))
	check(b.grid[10][2] == null, "mummy history: 5 taps destroy the mummy")
	var hist: Array = b.recent_destroyed(5, true)
	var recorded := false
	if hist.size() == 1:
		var rec: Dictionary = hist[0]
		recorded = String(rec.get("sp", "")) == "mummy"
	check(recorded, "mummy history: tap-destroyed mummy is recorded for the Ankh")
	var gone_once := false
	if gone.size() == 1:
		gone_once = String(gone[0]) == "mummy"
	check(gone_once, "mummy history: special_gone is emitted once as mummy")
	b.free()
