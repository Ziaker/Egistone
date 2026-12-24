extends SceneTree
## Films the pause prototypes in the real game (main.tscn + the debug console of tools/debug): the pause is opened with its own button.
##   -- JOBS.json    each job: {"out": name, "opt": option, "set": console commands, "plan": [[t, what, where]], "sec": length, "stills": [[t, file]]}

var kit
var mount
var jobs: Array = []
var frame := 0
var dot: Control
var dot_at := Vector2.ZERO
var dot_k := 0.0
var down := false


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	jobs = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	kit = load("res://tools/debug/kit.gd").new()
	kit.name = "Debug"
	root.add_child(kit)
	await kit.begin(PackedStringArray())
	mount = load("res://prototypes/pausa/mount.gd").new()
	root.add_child(mount)
	var top := CanvasLayer.new()
	top.layer = 120
	root.add_child(top)
	dot = preload("res://scripts/draw_box.gd").new(func(ci: Control) -> void:
		ci.draw_circle(dot_at, 30.0 - 6.0 * dot_k, Color(1, 1, 1, 0.30 * dot_k), true, -1.0, true)
		ci.draw_arc(dot_at, 31.0 - 6.0 * dot_k, 0, TAU, 40, Color(1, 1, 1, 0.85 * dot_k), 2.6, true), Vector2(720, 1280))
	top.add_child(dot)
	mount.over = [dot]
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	process_frame.connect(func():
		frame += 1
		dot_k = move_toward(dot_k, 1.0 if down else 0.0, 0.16)
		dot.queue_redraw())
	for j in jobs:
		await _film(j)
	for f in 8:
		await process_frame
	quit()


func _film(j: Dictionary) -> void:
	mount.opt = ""
	print(await kit.run(j.get("set", "")))
	mount.opt = j.opt
	while mount.game == null or not mount.game.board.running:
		await process_frame
	for i in 20 + int(60.0 * float(j.get("wait", 0.0))):
		await process_frame
	if j.get("clean", false):                                  # the ribbon that opens a stage
		for ch in mount.game.callouts.get_children():
			ch.queue_free()
		await process_frame
	print("MARK start %s %d" % [j.out, Engine.get_process_frames()])
	var t := 0.0
	var plan: Array = j.plan.duplicate()
	var stills: Array = j.get("stills", []).duplicate()
	while t < float(j.sec):
		while not plan.is_empty() and t >= float(plan[0][0]):
			await _act(plan.pop_front())
		while not stills.is_empty() and t >= float(stills[0][0]):
			await RenderingServer.frame_post_draw
			print("MARK gpu %s %.2f ms" % [j.out, RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())])
			root.get_texture().get_image().save_png(stills.pop_front()[1])
		await process_frame
		t += 1.0 / 60.0
	print("MARK end %s %d" % [j.out, Engine.get_process_frames()])
	if mount.game != null and mount.game.paused:
		if mount.ui != null:
			mount._do("resume")
			mount._clean()


func _act(p: Array) -> void:
	match String(p[1]):
		"cmd":
			kit.run(p[2])
		"back":                        # the button that closes Powers or Settings
			var b: Array = mount.pages.find_children("*", "Button", true, false)
			b[-1].pressed.emit()
		"down":
			dot_at = _place(p[2])
			down = true
			_mouse(dot_at, true)
		"move":
			var to := _place(p[2])
			for i in 8:
				var q := dot_at.lerp(to, 0.35 if i < 7 else 1.0)
				dot_at = q
				var m := InputEventMouseMotion.new()
				m.position = q
				m.global_position = q
				m.button_mask = MOUSE_BUTTON_MASK_LEFT
				root.push_input(m, true)
				await process_frame
		"up":
			down = false
			_mouse(dot_at, false)


func _place(w: Variant) -> Vector2:
	if w is String and mount.ui != null and mount.ui.pads.has(w):
		if mount.opt == "relogio":
			var i: int = mount.ui.ORDER.find(w)
			var a: float = mount.ui.AT[i]
			return mount.ui.position + Vector2(0, mount.ui.y0) + mount.ui.peg + Vector2(sin(a), cos(a)) * 250.0
		return mount.ui.position + (mount.ui.pads[w] as Rect2).get_center()
	if w is String:
		return mount.game.hudb_pause.get_global_transform_with_canvas() * (mount.game.hudb_pause.size * 0.5)
	return Vector2(w[0], w[1])


func _mouse(p: Vector2, press: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = press
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if press else 0
	root.push_input(e, true)
