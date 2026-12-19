extends SceneTree
## Elastic band buttons (approved mix of options B + C of Egistone-Botoes.html) -- frame-accurate stills on the real
## title screen (720x1280, pt_BR, --fresh).
##   godot --path . -s res://tests/probe_elastic_film.gd -- --fresh --out=res://captures/elastic_film/
## The clock of each tested button is frozen (manual_clock) and stepped to the HTML comparison instants; real mouse
## events (Input.parse_input_event) press, drag and release, so the whole input path runs. The pressed action is
## disconnected for the stills so the screen stays put. Writes PNGs + log.jsonl (state/u/v/amp/ink/edge per shot).

var out_dir := "res://captures/elastic_film/"
var menu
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
	var line := {"frame": name, "state": smp.state, "u": smp.u, "v": smp.v, "amp": smp.amp,
		"ink_r": smp.ink_r, "ink_edge": smp.ink_edge, "t_ms": smp.t_ms, "release_ms": smp.release_ms}
	log_file.store_line(JSON.stringify(line))
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height(), " ", smp.state, " v=%.4f ink=%.3f edge=%.3f" % [smp.v, smp.ink_r, smp.ink_edge])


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


func _move(pos_canvas: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _canvas_to_window(pos_canvas)
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	ev.relative = Vector2(4, 0)
	Input.parse_input_event(ev)


func _hover(pos_canvas: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _canvas_to_window(pos_canvas)
	ev.global_position = ev.position
	ev.button_mask = 0
	ev.relative = Vector2(0, 0)
	Input.parse_input_event(ev)


func _find_button(part: String) -> Button:
	for b in menu.screen.find_children("*", "Button", true, false):
		if part in (b as Button).text:
			return b
	return null


func _disconnect_pressed(b: Button) -> void:
	for conn in b.pressed.get_connections():
		b.pressed.disconnect(conn.callable)


func _local_to_canvas(b: Button, local: Vector2) -> Vector2:
	return b.get_global_transform() * local


func _set_time(e, abs_ms: float) -> void:
	var cur: float = e.sample().t_ms if e.sample().state in ["pressing", "holding"] else e.sample().release_ms
	if abs_ms > cur:
		e.advance_ms(abs_ms - cur)


func _run() -> void:
	log_file = FileAccess.open(out_dir.path_join("log.jsonl"), FileAccess.WRITE)
	await process_frame
	# real 720x1280 frames: borderless + explicit size (the desktop work area clamps a 1280-tall window)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(720, 1280))
	root.size = Vector2i(720, 1280)
	await process_frame
	await process_frame
	var st = root.get_node_or_null("Settings")
	if st != null:
		st.values["language"] = "pt_BR"
		st.values["reduce_motion"] = "off"   # in memory only, never saved
	var loc = root.get_node_or_null("Locale")
	if loc != null:
		loc.apply("pt_BR")
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await process_frame
	await process_frame
	print("window=", DisplayServer.window_get_size(), " root.size=", root.size, " final=", root.get_final_transform())
	print("reduce=", st.reduce_motion() if st != null else "?")
	await _wait(1.6)
	var journey := _find_button("Jornada")
	var endless := _find_button("Infinito")
	var daily := _find_button("Desafio diário")
	print("buttons: ", journey != null, " ", endless != null, " ", daily != null)
	if journey == null or endless == null or daily == null:
		quit(1)
		return
	for b in [journey, endless, daily]:
		_disconnect_pressed(b)
		Elastic_manual(b)
	await _shot("title_rest", journey.get_meta("elastic_button"))

	# ---- TESTE 01: central press 1.5 s, release (Jornada, dark ribbon -> gold ink) ----
	var e = journey.get_meta("elastic_button")
	var c := _local_to_canvas(journey, Vector2(journey.size.x * 0.5, journey.size.y * 0.5))
	_mouse(c, true)
	await _frames(2)
	await _shot("jornada_p000", e)
	for tm in [32.0, 64.0, 96.0, 128.0, 250.0, 500.0, 1000.0, 1500.0]:
		_set_time(e, tm)
		await _frames(1)
		await _shot("jornada_p%04d" % int(tm), e)
	_mouse(c, false)
	await _frames(2)
	await _shot("jornada_r000", e)
	for rm in [50.0, 100.0, 125.0, 200.0, 250.0, 375.0, 500.0, 720.0]:
		_set_time(e, rm)
		await _frames(1)
		await _shot("jornada_r%04d" % int(rm), e)
	await _frames(2)
	await _shot("jornada_back_to_rest", e)
	# park the pointer on a neutral spot (leaves the native hover state) and check the exact home look
	_hover(Vector2(6, 6))
	await _frames(2)
	await _shot("jornada_home", e)

	# ---- TESTE 04: horizontal drag 20% -> 80% -> centre, release (Jornada) ----
	var W: float = journey.size.x
	var H: float = journey.size.y
	var c20 := _local_to_canvas(journey, Vector2(W * 0.2, H * 0.5))
	_mouse(c20, true)
	await _frames(2)
	await _shot("jornada_drag_p020_000", e)
	_set_time(e, 64.0)
	await _frames(1)
	_move(_local_to_canvas(journey, Vector2(W * 0.5, H * 0.5)))
	await _frames(2)
	await _shot("jornada_drag_p050_064", e)
	_set_time(e, 128.0)
	await _frames(1)
	_move(_local_to_canvas(journey, Vector2(W * 0.8, H * 0.5)))
	await _frames(2)
	await _shot("jornada_drag_p080_128", e)
	_set_time(e, 192.0)
	await _frames(1)
	_move(_local_to_canvas(journey, Vector2(W * 0.5, H * 0.5)))
	await _frames(2)
	await _shot("jornada_drag_p050_192", e)
	_mouse(_local_to_canvas(journey, Vector2(W * 0.5, H * 0.5)), false)
	await _frames(2)
	await _shot("jornada_drag_r000", e)
	for rm in [100.0, 125.0, 250.0, 375.0, 720.0]:
		_set_time(e, rm)
		await _frames(1)
		await _shot("jornada_drag_r%04d" % int(rm), e)
	await _frames(1)

	# ---- TESTE 05: quick tap (60 ms) on Jornada ----
	_mouse(_local_to_canvas(journey, Vector2(W * 0.5, H * 0.5)), true)
	await _frames(2)
	_set_time(e, 32.0)
	await _frames(1)
	await _shot("jornada_tap_p032", e)
	_set_time(e, 60.0)
	await _frames(1)
	await _shot("jornada_tap_p060", e)
	_mouse(_local_to_canvas(journey, Vector2(W * 0.5, H * 0.5)), false)
	await _frames(2)
	await _shot("jornada_tap_r000", e)
	for rm in [50.0, 100.0, 125.0, 200.0, 375.0, 720.0]:
		_set_time(e, rm)
		await _frames(1)
		await _shot("jornada_tap_r%04d" % int(rm), e)
	await _frames(1)

	# ---- TESTE 07: cancel (press at centre, drag outside after 250 ms) on Jornada ----
	_mouse(_local_to_canvas(journey, Vector2(W * 0.5, H * 0.5)), true)
	await _frames(2)
	_set_time(e, 250.0)
	await _frames(1)
	await _shot("jornada_cancel_p250", e)
	_move(_local_to_canvas(journey, Vector2(W + 70.0, H * 0.5)))
	await _frames(2)
	await _shot("jornada_cancel_r000", e)
	for rm in [50.0, 100.0, 160.0, 185.0]:
		_set_time(e, rm)
		await _frames(1)
		await _shot("jornada_cancel_r%04d" % int(rm), e)
	_mouse(_local_to_canvas(journey, Vector2(W + 70.0, H * 0.5)), false)
	await _frames(2)
	_hover(Vector2(6, 6))
	await _frames(2)
	await _shot("jornada_after_all", e)

	# ---- TESTE 02: Infinito (lapis, dark -> gold ink), press 20% ----
	var e2 = endless.get_meta("elastic_button")
	var W2: float = endless.size.x
	var H2: float = endless.size.y
	_mouse(_local_to_canvas(endless, Vector2(W2 * 0.2, H2 * 0.5)), true)
	await _frames(2)
	await _shot("infinito_p000", e2)
	for tm in [32.0, 64.0, 128.0, 250.0, 1000.0]:
		_set_time(e2, tm)
		await _frames(1)
		await _shot("infinito_p%04d" % int(tm), e2)
	_mouse(_local_to_canvas(endless, Vector2(W2 * 0.2, H2 * 0.5)), false)
	await _frames(2)
	await _shot("infinito_r000", e2)
	for rm in [100.0, 125.0, 250.0, 375.0, 720.0]:
		_set_time(e2, rm)
		await _frames(1)
		await _shot("infinito_r%04d" % int(rm), e2)
	await _frames(1)
	_hover(Vector2(6, 6))
	await _frames(2)
	await _shot("infinito_home", e2)

	# ---- TESTE 03: Desafio diário (sand, light -> teal ink / cream ink), press 80% ----
	var e3 = daily.get_meta("elastic_button")
	var W3: float = daily.size.x
	var H3: float = daily.size.y
	_mouse(_local_to_canvas(daily, Vector2(W3 * 0.8, H3 * 0.5)), true)
	await _frames(2)
	await _shot("desafio_p000", e3)
	for tm in [32.0, 64.0, 96.0, 128.0, 250.0, 1000.0]:
		_set_time(e3, tm)
		await _frames(1)
		await _shot("desafio_p%04d" % int(tm), e3)
	_mouse(_local_to_canvas(daily, Vector2(W3 * 0.8, H3 * 0.5)), false)
	await _frames(2)
	await _shot("desafio_r000", e3)
	for rm in [50.0, 100.0, 125.0, 200.0, 250.0, 375.0, 500.0, 720.0]:
		_set_time(e3, rm)
		await _frames(1)
		await _shot("desafio_r%04d" % int(rm), e3)
	await _frames(1)
	_hover(Vector2(6, 6))
	await _frames(2)
	await _shot("desafio_home", e3)

	log_file.close()
	print("FILM DONE")
	quit(0)


func Elastic_manual(b: Button) -> void:
	var e = b.get_meta("elastic_button")
	e.manual_clock = true


func _process(_d: float) -> bool:
	t_clock += _d
	if t_clock > 60.0:
		print("TIMEOUT probe_elastic_film")
		quit(2)
		return true
	return false
