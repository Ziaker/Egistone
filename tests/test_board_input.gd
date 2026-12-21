extends SceneTree
## Pointer input on the board (regression: commit a9467a6 / the 2D purge deleted Board._gui_input, so no drag ever
## reached the board). Headless:
## godot --headless --path . -s res://tests/test_board_input.gd -- --fresh
## Checks the handler exists, routes left-button press / motion / release through press()/drag()/release(), ignores
## other buttons, and that a real mouse drag over the viewport (root.push_input) swaps the two blocks and clears a
## match.

const StoneBoard = preload("res://scripts/stone_board.gd")
const DT := 1.0 / 60.0

var passes := 0
var fails := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


## Row 11: A B A A -> swapping (0,11) and (1,11) makes A A A at columns 1-3 (a match), so the drag is productive.
func _make_board() -> StoneBoard:
	var b := StoneBoard.new()
	b.rng.seed = 7
	b._empty_grid()
	b.rise_speed = 0.0
	b.running = true
	b.grid[11][0] = b.new_block(0)
	b.grid[11][1] = b.new_block(1)
	b.grid[11][2] = b.new_block(0)
	b.grid[11][3] = b.new_block(0)
	return b


func _mouse_button(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = pos
	ev.global_position = pos
	if pressed:
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	return ev


func _mouse_motion(pos: Vector2, rel: Vector2) -> InputEventMouseMotion:
	var ev := InputEventMouseMotion.new()
	ev.position = pos
	ev.global_position = pos
	ev.relative = rel
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	return ev


func _step_for(b: StoneBoard, secs: float) -> void:
	var t := 0.0
	while t < secs:
		b.step(DT)
		t += DT


func _initialize() -> void:
	create_timer(40.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_board_input")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame

	# 1. handler presence + non-left button ignored
	var b := _make_board()
	check(b.has_method("_gui_input"), "Board defines _gui_input (pointer events reach the board)")
	check(b.mouse_filter == Control.MOUSE_FILTER_STOP, "board Control keeps MOUSE_FILTER_STOP")
	var right := _mouse_button(b.cell_center(Vector2i(0, 11)), true)
	right.button_index = MOUSE_BUTTON_RIGHT
	b._gui_input(right)
	check(not b.drag_active and b.drag_cell == Vector2i(-1, -1), "right click is ignored by the board")
	check(b.find_matches().is_empty(), "crafted row has no match before the drag")

	# 2. direct handler: press -> drag -> release on (0,11) -> (1,11)
	var a_pos: Vector2 = b.cell_center(Vector2i(0, 11))
	var b_pos: Vector2 = b.cell_center(Vector2i(1, 11))
	var cleared := [0]
	b.blocks_cleared.connect(func(count: int, _chain: int, _pow: bool, _center: Vector2, _sym: int) -> void:
		cleared[0] += count)
	b._gui_input(_mouse_button(a_pos, true))
	check(b.drag_active and b.drag_cell == Vector2i(0, 11), "left press starts a drag on the touched cell")
	b._gui_input(_mouse_motion(a_pos.lerp(b_pos, 0.5), Vector2(40, 0)))
	check(b.drag_active, "motion while held keeps the drag active")
	b._gui_input(_mouse_motion(b_pos, Vector2(40, 0)))
	b._gui_input(_mouse_button(b_pos, false))
	check(not b.drag_active, "release ends the drag")
	_step_for(b, 1.6)
	check(cleared[0] >= 3, "the dragged swap completes a match and clears %d blocks" % cleared[0])
	check(b.grid[11][0] != null and b.grid[11][0].t == 1 and b.grid[11][1] == null and b.grid[11][2] == null and b.grid[11][3] == null,
		"after the drag the swapped-in B stays at (0,11) and the three A blocks were cleared")

	# 3. real viewport routing: push_input uses GUI hit testing, as the player's mouse/touch does
	var g := _make_board()
	root.add_child(g)
	g.position = Vector2(120, 210)
	await process_frame
	var cleared2 := [0]
	g.blocks_cleared.connect(func(count: int, _chain: int, _pow: bool, _center: Vector2, _sym: int) -> void:
		cleared2[0] += count)
	var ga: Vector2 = g.position + g.cell_center(Vector2i(0, 11))
	var gb: Vector2 = g.position + g.cell_center(Vector2i(1, 11))
	root.push_input(_mouse_motion(ga, Vector2.ZERO), true)
	root.push_input(_mouse_button(ga, true), true)
	await process_frame
	check(g.drag_active and g.drag_cell == Vector2i(0, 11),
		"viewport routes a real press to the board (drag_active=%s cell=%s)" % [str(g.drag_active), str(g.drag_cell)])
	for i in 8:
		var p := ga.lerp(gb, float(i + 1) / 8.0)
		root.push_input(_mouse_motion(p, (gb - ga) / 8.0), true)
		await process_frame
	root.push_input(_mouse_button(gb, false), true)
	await process_frame
	check(not g.drag_active, "viewport release ends the drag")
	_step_for(g, 1.6)
	check(cleared2[0] >= 3, "the real input drag cleared a match through the board (%d blocks)" % cleared2[0])

	# 4. touch-to-mouse emulation path: the project emulates mouse from touch, so a touch drag arrives as mouse events
	var t := _make_board()
	root.add_child(t)
	t.position = Vector2(120, 210)
	await process_frame
	t._gui_input(_mouse_button(t.cell_center(Vector2i(0, 11)), true))
	t._gui_input(_mouse_motion(t.cell_center(Vector2i(1, 11)), Vector2(80, 0)))
	t._gui_input(_mouse_button(t.cell_center(Vector2i(1, 11)), false))
	check(ProjectSettings.get_setting("input_devices/pointing/emulate_mouse_from_touch", false),
		"emulate_mouse_from_touch is on, so touch drags use the same _gui_input path")
	check(not t.drag_active, "touch-emulated drag release ends cleanly")
	for n in [b, g, t]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	await process_frame

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
