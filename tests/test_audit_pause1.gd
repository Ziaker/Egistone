extends SceneTree
## Pause and choice freeze the piece pose timers (clear flash, spawn, settle), ink charge/drops, heartbeat and live clock.
## Run: godot --headless --path . -s res://tests/test_audit_pause1.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const DT := 1.0 / 60.0

var passes := 0
var fails := 0
var save
var G


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT: test_audit_pause1")
		quit(2))
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _game():
	var g = G.new("ra", false, {}, "")
	root.add_child(g)
	g.skip_intro()
	g.live_mode = true
	return g


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	save.clear_all_runs()
	G = load("res://scripts/game_3d.gd")
	await _test_pose()
	await _test_ink()
	await _test_heart()
	await _test_clock()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_pose() -> void:
	var g = _game()
	await _wait(0.1)
	var b = null
	for r in g.board.ROWS:
		if b != null:
			break
		for c in g.board.COLS:
			var x = g.board.grid[r][c]
			if x != null and g.pieces.has(x.uid):
				b = x
				break
	check(b != null, "a posed piece is on the board")
	if b == null:
		g.free()
		return
	var P: Dictionary = g.pieces[b.uid]
	P["born"] = 0.5
	P["settle"] = 0.2
	g.paused = true
	g.board.running = false
	g._process(0.5)
	check(float(P["born"]) > 0.45 and float(P["settle"]) > 0.15, "paused: spawn and settle pose timers keep their time")
	P["state"] = -1
	P["clear_t"] = 0.0
	b.s = BoardScript.S.CLEAR
	g._process(0.05)
	g._process(0.2)
	check(float(P["clear_t"]) < 0.05, "paused: the match clear flash does not advance")
	b.s = BoardScript.S.IDLE
	g.free()


func _test_ink() -> void:
	var g = _game()
	await _wait(0.1)
	g.ink_charge_left = 0.3
	g.ink_shots = [{"from": Vector3.ZERO, "to": Vector3.ZERO, "delay": 0.1, "dur": 1.0, "t": 0.0, "c": Color(1, 0, 0)}]
	g.paused = true
	g.board.running = false
	g._process(0.5)
	var shot: Dictionary = g.ink_shots[0] if not g.ink_shots.is_empty() else {}
	check(g.ink_charge_left > 0.25 and not shot.is_empty() and float(shot.t) < 0.05,
		"paused: ink charge and pigment drops do not run down")
	g.free()


func _test_heart() -> void:
	var g = _game()
	await _wait(0.1)
	g.board.grid[0][0] = g.board.new_block(2)
	g.danger = 1.0
	g.heart_t = 2.0
	g.beat = 1.0
	g.paused = true
	g.board.running = false
	g._process(1.0)
	check(g.heart_t > 1.8 and g.beat > 0.5, "paused: the danger heartbeat and vignette beat freeze")
	g.free()
	g = _game()
	await _wait(0.1)
	g.board.grid[0][0] = g.board.new_block(2)
	g.danger = 1.0
	g.heart_t = 2.0
	g.beat = 1.0
	g.choosing_upgrade = true
	g.board.running = false
	g._process(1.0)
	check(g.heart_t > 1.8 and g.beat > 0.5, "choice: the danger heartbeat and vignette beat freeze")
	g.free()


func _test_clock() -> void:
	var g = _game()
	await _wait(0.1)
	g.phase = 1
	g.mummy_timer = 100.0
	g.paused = true
	g.board.running = false
	g._process(21.0)
	g.paused = false
	g.board.running = true
	g._process(0.1)
	check(g.mummy_timer > 99.95 and not g._threat_wave_live("mummy"),
		"phase 1 after a 21 s pause: the red mummy time bypass is not armed")
	g.last_move = 0.0
	g.hint_check = 0.0
	g._update_hint(DT)
	check(g.hint_cells.is_empty(), "after the pause the idle hint is not armed by the pause time")
	g.free()
