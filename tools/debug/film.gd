extends SceneTree
## Films the real game (main.tscn + the debug console of tools/debug) following a script: film.py opens it.   -- JOBS.json
##   each job: {"out": name, "set": console commands, "plan": [[t, what, value]], "sec": length, "stills": [[t, file]], "measure": from t}
##   "node": a script of a prototype that lives beside the game while its films run, "opt": what it shows (its variable `opt`)
##   what: "opt" changes it, "cmd" a console command, "up" one push of the tower with the row that comes in, "conf" settings, "swap" [column, row, side] a finger

var kit
var extra: Node                    # the prototype
var jobs: Array = []
var dot: Control
var dot_at := Vector2.ZERO
var dot_k := 0.0
var down := false
var reel: FileAccess               # the frames of the film as the game draws them: the film of the engine itself is only 450x800


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	await process_frame
	jobs = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	kit = load("res://tools/debug/kit.gd").new()
	kit.name = "Debug"
	root.add_child(kit)
	await kit.begin(PackedStringArray())
	var top := CanvasLayer.new()
	top.layer = 120
	root.add_child(top)
	dot = preload("res://scripts/draw_box.gd").new(func(ci: Control) -> void:
		ci.draw_circle(dot_at, 30.0 - 6.0 * dot_k, Color(1, 1, 1, 0.30 * dot_k), true, -1.0, true)
		ci.draw_arc(dot_at, 31.0 - 6.0 * dot_k, 0, TAU, 40, Color(1, 1, 1, 0.85 * dot_k), 2.6, true), Vector2(720, 1600))
	dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_child(dot)
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	process_frame.connect(func():
		dot_k = move_toward(dot_k, 1.0 if down else 0.0, 0.16)
		dot.queue_redraw())
	RenderingServer.frame_post_draw.connect(func():
		if reel != null:
			reel.store_buffer(root.get_texture().get_image().save_jpg_to_buffer(0.93)))
	for d in root.get_node("Achievements").defs:          # no medal is carved on the pillars in the middle of a film
		root.get_node("Save").achievements[d.id] = 1780000000
	for j in jobs:
		await _film(j)
	for f in 6:
		await process_frame
	quit()


func _game():
	var main = current_scene
	var g = main.current if main != null and "current" in main and is_instance_valid(main.current) else null
	return g if g != null and "tower_alarm" in g and g.hud != null else null


func _film(j: Dictionary) -> void:
	_conf({"map_style": "deserto", "pillar_style": "rock", "reduce_motion": false, "flash_mode": "normal"})      # what an earlier film changed
	if j.has("node") and extra == null:
		extra = load(j.node).new()
		root.add_child(extra)
	if extra != null:
		extra.opt = j.get("opt", "")
	print(await kit.run(j.get("set", "")))
	while not j.get("menu", false) and (_game() == null or not _game().board.running):       # "menu": a film of the menus, without a match
		await process_frame
	for i in 12 + int(60.0 * float(j.get("wait", 0.0))):
		await process_frame
	print("MARK start %s %d" % [j.out, Engine.get_process_frames()])
	if j.has("reel"):
		reel = FileAccess.open(j.reel, FileAccess.WRITE)
	var t := 0.0
	var cost := Vector3.ZERO
	var seen := 0
	var plan: Array = j.get("plan", []).duplicate()
	var stills: Array = j.get("stills", []).duplicate()
	while t < float(j.sec):
		while not plan.is_empty() and t >= float(plan[0][0]):
			_act(plan.pop_front())
		while not stills.is_empty() and t >= float(stills[0][0]):
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png(stills.pop_front()[1])
		if _game() != null:
			_game().last_move = _game().time       # the game does not suggest moves while it is filmed
		await process_frame
		t += 1.0 / 60.0
		if t > float(j.get("measure", 1e9)):       # the cost of one frame, on average
			var vp := root.get_viewport_rid()
			cost += Vector3(RenderingServer.viewport_get_measured_render_time_gpu(vp), RenderingServer.viewport_get_measured_render_time_cpu(vp), Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0)
			seen += 1
	reel = null
	if seen > 0:
		print("MARK cost %s: gpu %.2f  cpu draw %.2f  process %.2f ms, %d frames" % [j.out, cost.x / seen, cost.y / seen, cost.z / seen, seen])
	print("MARK end %s %d  gpu %.2f ms" % [j.out, Engine.get_process_frames(), RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())])


func _act(p: Array) -> void:
	var b = _game().board if _game() != null else null
	match String(p[1]):
		"opt":
			extra.opt = p[2]
		"cmd":
			kit.run(p[2])
		"up":                          # one push, with the row that comes in given by the film
			if p.size() > 2 and String(p[2]) != "":
				b.next_row = Array(String(p[2]).split("")).map(func(x): return int(x))
			b.raise_now()
			b.rise_pause = 1e9
		"conf":                        # {"pillar_style": "ra", "map_style": "nilo", "reduce_motion": "on" ...}: kept in the folder of the tests
			_conf(p[2])
		"swap":                        # a finger that drags the stone to its right neighbour
			_drag(int(p[2][0]), int(p[2][1]), int(p[2][2]) if p[2].size() > 2 else 1)


func _conf(d: Dictionary) -> void:
	root.get_node("Save").unlocked_pillars = root.get_node("Save").PILLAR_IDS.duplicate()
	for k in d:
		if str(root.get_node("Settings").get_value(k)) != str(d[k]):
			root.get_node("Settings").set_value(k, d[k])


func _drag(c: int, r: int, to: int) -> void:
	var b = _game().board
	var o: Vector2 = b.position + Vector2(40, 40)
	var a := o + Vector2(c, r) * 80.0
	var z := a + Vector2(80.0 * to, 0)
	dot_at = a
	down = true
	for i in 7:
		await process_frame
	_mouse(a, true)
	for i in 14:
		await process_frame
		dot_at = a.lerp(z, smoothstep(0.0, 1.0, (i + 1) / 14.0))
		var m := InputEventMouseMotion.new()
		m.position = dot_at
		m.global_position = dot_at
		m.button_mask = MOUSE_BUTTON_MASK_LEFT
		root.push_input(m, true)
	await process_frame
	_mouse(z, false)
	down = false


func _mouse(p: Vector2, press: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = press
	e.position = p
	e.global_position = p
	e.button_mask = MOUSE_BUTTON_MASK_LEFT if press else 0
	root.push_input(e, true)
