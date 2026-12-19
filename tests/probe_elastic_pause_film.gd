extends SceneTree
## Elastic band buttons -- frame-accurate stills on the real pause panel (720x1280, pt_BR, --fresh).
##   godot --path . -s res://tests/probe_elastic_pause_film.gd -- --fresh --out=res://captures/elastic_pause/
## Opens a real run, pauses with a real click on the HUD pause button, then steps each of the 5 pause ribbons
## (Continuar, Recomecar, Poderes, Ajustes, Sair para o menu) through press/hold/release with the manual clock.

var out_dir := "res://captures/elastic_pause/"
var game
var log_file: FileAccess
var t_clock := 0.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	if out_dir.begins_with("res://"):
		out_dir = ProjectSettings.globalize_path(out_dir)
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String, e) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	var smp: Dictionary = e.sample()
	log_file.store_line(JSON.stringify({"frame": name, "state": smp.state, "u": smp.u, "v": smp.v, "amp": smp.amp,
		"ink_r": smp.ink_r, "ink_edge": smp.ink_edge, "t_ms": smp.t_ms, "release_ms": smp.release_ms}))
	print("SHOT ", name, " ", smp.state, " v=%.4f ink=%.3f edge=%.3f" % [smp.v, smp.ink_r, smp.ink_edge])


func _canvas_to_window(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func _mouse(pos_canvas: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = _canvas_to_window(pos_canvas)
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(ev)


func _hover(pos_canvas: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _canvas_to_window(pos_canvas)
	ev.global_position = ev.position
	ev.button_mask = 0
	ev.relative = Vector2.ZERO
	Input.parse_input_event(ev)


func _local_to_canvas(b: Button, local: Vector2) -> Vector2:
	return b.get_global_transform() * local


func _set_time(e, abs_ms: float) -> void:
	var smp: Dictionary = e.sample()
	var cur: float = smp.t_ms if smp.state in ["pressing", "holding"] else smp.release_ms
	if abs_ms > cur:
		e.advance_ms(abs_ms - cur)


func _run() -> void:
	await process_frame
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(720, 1280))
	root.size = Vector2i(720, 1280)
	await _frames(2)
	var st = root.get_node_or_null("Settings")
	if st != null:
		st.values["language"] = "pt_BR"
		st.values["reduce_motion"] = "off"
	var loc = root.get_node_or_null("Locale")
	if loc != null:
		loc.apply("pt_BR")
	log_file = FileAccess.open(out_dir.path_join("log.jsonl"), FileAccess.WRITE)
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	await _frames(2)
	var guard := 0.0
	while bool(game.intro_active) and guard < 5.0:
		await _frames(1)
		guard += 1.0 / 30.0
	await _wait(0.7)
	# real click on the HUD pause button (center of the 72x72 touch area at 651,3)
	_mouse(Vector2(687, 39), true)
	await _frames(2)
	_mouse(Vector2(687, 39), false)
	await _wait(1.3)
	print("paused=", game.paused, " layer=", game.pause_layer != null)
	if game.pause_layer == null:
		quit(1)
		return
	var names := ["PAUSE_RESUME", "PAUSE_RESTART", "PAUSE_POWERS", "PAUSE_SETTINGS", "PAUSE_QUIT"]
	var layout := {}
	var buttons: Array = []
	for b in game.pause_layer.find_children("*", "Button", true, false):
		if not (b as Button).has_meta("elastic_button"):
			continue   # accessibility proxy buttons mirror the real controls; only the real ribbons count
		for key in names:
			if (b as Button).text == tr(key):
				buttons.append([key, b])
				var r: Rect2 = (b as Button).get_global_rect()
				layout[key] = {"x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y, "text": (b as Button).text}
	var lf := FileAccess.open(out_dir.path_join("layout.json"), FileAccess.WRITE)
	lf.store_string(JSON.stringify(layout))
	lf.close()
	print("pause buttons found: ", buttons.size(), " layout=", layout.keys())
	if buttons.is_empty():
		quit(1)
		return
	for pair in buttons:
		for conn in (pair[1] as Button).pressed.get_connections():
			(pair[1] as Button).pressed.disconnect(conn.callable)
	await _shot("pause_rest", (buttons[0][1] as Button).get_meta("elastic_button"))
	for pair in buttons:
		var key: String = pair[0]
		var b: Button = pair[1]
		var e = b.get_meta("elastic_button")
		e.manual_clock = true
		var W: float = b.size.x
		var H: float = b.size.y
		var c := _local_to_canvas(b, Vector2(W * 0.5, H * 0.5))
		_mouse(c, true)
		await _frames(2)
		await _shot("%s_p000" % key, e)
		for tm in [32.0, 64.0, 96.0, 128.0, 250.0, 500.0, 1000.0]:
			_set_time(e, tm)
			await _frames(1)
			await _shot("%s_p%04d" % [key, int(tm)], e)
		_mouse(c, false)
		await _frames(2)
		await _shot("%s_r000" % key, e)
		for rm in [50.0, 100.0, 125.0, 200.0, 250.0, 375.0, 500.0, 720.0]:
			_set_time(e, rm)
			await _frames(1)
			await _shot("%s_r%04d" % [key, int(rm)], e)
		await _frames(1)
		_hover(Vector2(360, 205))     # neutral spot of the pause sheet (no button under the pointer)
		await _frames(2)
		await _shot("%s_home" % key, e)
	log_file.close()
	print("PAUSE FILM DONE")
	quit(0)


func _process(_d: float) -> bool:
	t_clock += _d
	if t_clock > 90.0:
		print("TIMEOUT probe_elastic_pause_film")
		quit(2)
		return true
	return false
