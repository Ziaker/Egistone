extends SceneTree
## BUG 59: largada.wav keeps sounding for ~0.55 s after the 3-2-1 vanishes; pausing inside that tail must silence it.
## Run: godot --headless --path . -s res://tests/test_audit_pause3.gd -- --fresh

const DT := 1.0 / 30.0

var passes := 0
var fails := 0
var save


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(60.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _game():
	var g = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	g.count_back = true
	return g


func _tick(g, s: float) -> void:
	for i in roundi(s / DT):
		var cd = g.count_layer
		if cd != null:
			cd.set_process(false)
			cd._process(DT)
		g._process(DT * Engine.time_scale)
		g.board._process(DT * Engine.time_scale)


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	save.path = "user://test_save.json"
	save.run_path = "user://test_run.json"
	save._reset_fields()
	save.clear_all_runs()
	_test_tail_pause()
	save.clear_all_runs()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_tail_pause() -> void:
	var g = _game()
	var done_calls := [0]
	g._count_in(func() -> void: done_calls[0] += 1)
	var cd = g.count_layer
	var voice: AudioStreamPlayer = cd._player
	cd.set_process(false)
	_tick(g, 3.1)
	check(done_calls[0] == 1 and not g.counting, "the 3-2-1 finished")
	check(g.count_layer != null and is_instance_valid(cd) and voice != null and voice.playing,
		"the countdown layer stays alive while the launch tail sounds")
	g._toggle_pause()
	check(g.paused and voice != null and not voice.playing, "pausing in the clip tail silences the launch sound")
	g._toggle_pause()
	check(not g.paused and voice != null and not voice.playing, "unpausing does not play the finished countdown again")
	g.free()
