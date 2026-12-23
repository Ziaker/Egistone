extends SceneTree
## Video of the way into the Duat through the real main scene, with real taps: the title -> the Journey map on the open gate ->
## the choice (Ra held, then Anubis) -> "Entrar com Anúbis" -> the gate opens -> the stage begins with Anubis.
## gd.py movie <stream> res://tests/probe_duat_flow.gd out.mp4 --frames 900

var main


func _initialize() -> void:
	main = load("res://scripts/main.gd").new()
	root.add_child(main)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _touch(at: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = at
	ev.global_position = at
	root.push_input(ev, true)


func _tap(c: Control, hold := 5) -> void:
	var at := c.get_global_rect().get_center()
	_touch(at, true)
	await _frames(hold)
	_touch(at, false)


func _run() -> void:
	var save = root.get_node("Save")
	root.get_node("Locale").apply("pt_BR")
	save.journey = {"ra_1": 3, "ra_2": 2, "ra_3": 3, "ra_trial": 2, "anubis_1": 1, "anubis_2": 2, "anubis_3": 1, "anubis_trial": 1}
	save.selected_god = "ra"
	for i in 400:
		await process_frame
		if main.current != null and main.current.has_method("open"):
			break
	await _frames(45)
	print("RESULT title at frame ", Engine.get_process_frames())
	var menu = main.current
	menu.open("journey")
	await _frames(6)
	var sc: ScrollContainer = menu.screen.find_children("*", "ScrollContainer", true, false)[0]
	await _frames(2)
	var end := sc.scroll_vertical
	for i in 60:                                      # the way walked so far, down to the gate
		sc.scroll_vertical = int(lerpf(end - 900.0, end, smoothstep(0.0, 1.0, i / 59.0)))
		await process_frame
	await _frames(40)
	await _tap(menu.screen.find_child("Stage_duat_belly", true, false))
	await _frames(55)
	var dc = menu.screen.find_child("DuatChoice", true, false)
	print("RESULT choice open: ", dc != null)
	await _tap(dc.find_child("Half_ra", true, false), 20)
	await _frames(35)
	await _tap(dc.find_child("Half_anubis", true, false), 20)
	await _frames(45)
	print("RESULT chosen: ", dc.god)
	await _tap(dc.find_child("Enter", true, false))
	await _frames(300)
	print("RESULT stage: ", main.current.stage.id, " god ", main.current.god_id, " selected ", save.selected_god)
	save.clear_all_runs()                             # the stage left half way is not for the next run
	quit()
