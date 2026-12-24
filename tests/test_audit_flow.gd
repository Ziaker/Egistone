extends SceneTree
## Focus loss during the staged loading and the right-pillar drag across pause / choice.
## Run: godot --headless --path . -s res://tests/test_audit_flow.gd -- --fresh

const TIMEOUT_S := 120.0
const DT := 1.0 / 30.0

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
		print("TIMEOUT: test_audit_flow")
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
	await _test_staged_focus()
	_test_pillar_drag()
	_clean()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_staged_focus() -> void:
	_clean()
	settings.values["infinite_loading"] = false
	settings.values["reduce_motion"] = "off"
	var main = load("res://scripts/main.gd").new()
	root.add_child(main)
	var host = main.transition_host
	host.without_screen = true
	host.set_process(false)
	main.start_game("ra")
	var guard := 0
	while guard < 1500 and not (host._run != null and host._run.is_built):
		host._process(DT)
		await process_frame
		guard += 1
	var run = host._run
	if run == null or not run.is_built:
		check(false, "the run was built behind the loading")
		main.free()
		return
	check(run.staged, "the run is still staged behind the loading")
	run.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(run.pause_after_intro, "focus loss during the staged loading is remembered")
	run.enter_play()
	run.skip_intro()
	await _wait(0.1)
	check(run.paused and run.pause_layer != null and not run.board.running, "the run waits on the pause menu when the loading ends")
	main.free()
	_clean()


func _test_pillar_drag() -> void:
	_clean()
	var g = G.new("ra")
	root.add_child(g)
	g.skip_intro()
	await _wait(0.1)
	check(not g.paused and g.board.running, "the run is playing")
	var press := InputEventMouseButton.new()
	press.button_index = MOUSE_BUTTON_LEFT
	press.pressed = true
	press.position = Vector2(20, 300)
	g._on_right_pillar_input(press)
	check(float(g.right_pillar.get_meta("y0")) == 300.0 and g.rp_y == 300.0, "the pillar holds the press")
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(g.paused, "focus loss pauses the run")
	var release := InputEventMouseButton.new()
	release.button_index = MOUSE_BUTTON_LEFT
	release.pressed = false
	release.position = Vector2(20, 300)
	g._on_right_pillar_input(release)
	g._toggle_pause()
	check(not g.paused, "the player resumes")
	check(float(g.right_pillar.get_meta("y0")) < 0.0 and g.rp_y < 0.0, "the pause cancels the held drag")
	var score0: int = g.score
	var up := InputEventMouseMotion.new()
	up.position = Vector2(20, 200)
	g._on_right_pillar_input(up)
	check(g.score == score0, "moving the mouse over the pillar no longer raises the stack")
	var press2 := InputEventMouseButton.new()
	press2.button_index = MOUSE_BUTTON_LEFT
	press2.pressed = true
	press2.position = Vector2(20, 260)
	g._on_right_pillar_input(press2)
	check(float(g.right_pillar.get_meta("y0")) == 260.0, "the pillar holds another press")
	g._open_relic_modal(["ink_pot", "feather_of_maat"])
	check(g.choosing_upgrade and float(g.right_pillar.get_meta("y0")) < 0.0 and g.rp_y < 0.0, "a choice opening cancels the held drag")
	g.free()
