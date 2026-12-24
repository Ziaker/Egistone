extends SceneTree
## Audit: Sequence window during entrance/countdown; Ankh FX cleared when its returned block is destroyed.
## Run: godot --headless --path . -s res://tests/test_audit_run.gd -- --fresh

const TIMEOUT_S := 120.0

var passes := 0
var fails := 0
var save
var settings
var G


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _initialize() -> void:
	create_timer(TIMEOUT_S, true, false, true).timeout.connect(func():
		print("TIMEOUT: test_audit_run")
		quit(2))
	_run.call_deferred()


func _clean() -> void:
	save._reset_fields()
	save.clear_all_runs()
	save.tutorial_done = true


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	settings = root.get_node("Settings")
	save.path = "user://test_save.json"
	save.run_path = "user://test_run.json"
	G = load("res://scripts/game_3d.gd")
	await _test_sequence_gates()
	await _test_ankh_fx_cleared()
	_clean()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_sequence_gates() -> void:
	_clean()
	settings.values["reduce_motion"] = "off"
	var g = G.new("ra")
	root.add_child(g)
	var guard := 0
	while guard < 600 and not g.intro_active:
		await process_frame
		guard += 1
	check(bool(g.intro_active), "the run opens with the entrance")
	if g.intro_active:
		g.seq_level = 2
		g.seq_timer = g._seq_window()
		await _wait(0.4)
		check(bool(g.intro_active), "the entrance still plays after 0.4 s")
		check(int(g.seq_level) == 2, "the Sequence stays open during the entrance")
		check(absf(float(g.seq_timer) - float(g._seq_window())) < 0.0001, "the Sequence timer does not drain during the entrance")
	g.skip_intro()
	await _wait(0.15)
	check(not g.intro_active, "the entrance ends with a tap")
	g.board.running = false
	g.board.rise_pause = 1e9
	g.counting = true
	g.seq_level = 3
	g.seq_timer = g._seq_window()
	await _wait(0.4)
	check(g.counting and int(g.seq_level) == 3, "the Sequence stays open during the 3-2-1 countdown")
	check(absf(float(g.seq_timer) - float(g._seq_window())) < 0.0001, "the Sequence timer does not drain during the 3-2-1 countdown")
	g.counting = false
	g.free()


func _test_ankh_fx_cleared() -> void:
	_clean()
	var g = G.new("anubis")
	root.add_child(g)
	var guard := 0
	while guard < 600 and not g.intro_active:
		await process_frame
		guard += 1
	g.skip_intro()
	await _wait(0.15)
	g.board.rise_pause = 1e9
	g.board.grace_time = 999.0
	for k in ["apep", "mummy", "sand", "seal", "ink", "metal", "chameleon"]:
		g.set(k + "_timer", 1e9)
	# clean bottom row: the returned block (col 0) completes a horizontal match
	for uid in g.pieces:
		g.pieces[uid].mi.visible = false
		g.free_mis.append(g.pieces[uid].mi)
	g.pieces.clear()
	g.break_plan.clear()
	g.board._empty_grid()
	g.board._clear_pending()
	g.board.release()
	g.board.chain = 1
	g.board.over = false
	g.board.rise_offset = 0.0
	var b0 = g.board.new_block(0)
	b0.s = g.board.S.IDLE
	b0.fy = 0.0
	var b1 = g.board.new_block(2)
	b1.s = g.board.S.IDLE
	b1.fy = 0.0
	var b2 = g.board.new_block(2)
	b2.s = g.board.S.IDLE
	b2.fy = 0.0
	g.board.grid[11][0] = b0
	g.board.grid[11][1] = b1
	g.board.grid[11][2] = b2
	await _wait(0.1)
	g.spells.ankh_phase = "place"
	g.spells.ankh_choices = [{"t": 2, "sp": ""}]
	g.spells.ankh_pick = 0
	var cell := Vector2i(0, 11)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = g.board.position - Vector2(0.0, g.layout_y) + g.board.cell_center(cell)
	g._on_ankh_input(ev)
	check(g.spells.ankh_phase == "", "the Ankh placed the returned block")
	check(not g.ankh_fx.is_empty(), "the Ankh transform FX started")
	if g.ankh_fx.is_empty():
		g.free()
		return
	var new_uid := int(g.ankh_fx.get("uid", -1))
	await process_frame
	await process_frame
	var P = g.pieces.get(new_uid)
	check(P != null, "the returned block has a piece")
	if P == null:
		g.free()
		return
	var mi: MeshInstance3D = P.mi
	await _wait(0.75)
	check(g.ankh_fx.is_empty(), "the Ankh FX ends when its returned block is destroyed mid-animation")
	check(not g._ipc.has(mi.get_instance_id()), "the returned mesh's shader cache was dropped")
	check(absf(float(mi.get_instance_shader_parameter("hover"))) < 0.0001, "the pooled mesh has no leftover Ankh hover")
	g.free()
