extends SceneTree
## Movie Maker video of the elastic band buttons (approved mix of options B + C) with real mouse events.
##   godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 \
##       -s res://tests/probe_elastic_video.gd -- --fresh --clip=menu|pause
## clip=menu : title -> Jornada (press, hold, drag, release -> Journey) -> back -> Desafio diario (press, drag out =
##             cancel) -> Infinito (press, hold, drag, release -> starts the run, entrance, playable board).
## clip=pause: run -> HUD pause -> Continuar (real resume + re-pause) -> Recomecar (cancel) -> Poderes (open, back) ->
##             Ajustes (open, back) -> Sair para o menu -> title.

var clip := "menu"
var main
var t_clock := 0.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--clip="):
			clip = a.trim_prefix("--clip=")
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _canvas_to_window(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func _mouse_btn(pos_canvas: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = _canvas_to_window(pos_canvas)
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(ev)


func _mouse_move(pos_canvas: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _canvas_to_window(pos_canvas)
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	ev.relative = Vector2(6, 0)
	Input.parse_input_event(ev)


func _local(b: Button, u: float, v := 0.5) -> Vector2:
	return b.get_global_transform() * Vector2(b.size.x * u, b.size.y * v)


func _click(b: Button, u := 0.5, hold_frames := 20) -> void:
	var p := _local(b, u)
	_mouse_btn(p, true)
	await _frames(hold_frames)
	_mouse_btn(p, false)
	await _frames(2)


func _find(root_node: Node, part: String) -> Button:
	for b in root_node.find_children("*", "Button", true, false):
		if (b as Button).has_meta("elastic_button") and part in (b as Button).text:
			return b
	return null


func _run() -> void:
	await process_frame
	var st = root.get_node_or_null("Settings")
	if st != null:
		st.values["language"] = "pt_BR"
		st.values["reduce_motion"] = "off"
	var loc = root.get_node_or_null("Locale")
	if loc != null:
		loc.apply("pt_BR")
	main = load("res://scripts/main.gd").new()
	root.add_child(main)
	await _frames(2)
	print("WINDOW ", DisplayServer.window_get_size(), " root=", root.size, " final=", root.get_final_transform(), " clip=", clip)
	if clip == "menu":
		await _clip_menu()
	else:
		await _clip_pause()
	print("VIDEO DONE")
	quit(0)


func _clip_menu() -> void:
	await _frames(85)   # title settles
	var menu = main.current
	var journey := _find(menu.screen, "Jornada")
	var endless := _find(menu.screen, "Infinito")
	var daily := _find(menu.screen, "Desafio")
	# 1) Jornada: press centre, hold, drag left/right, release -> Journey
	var p := _local(journey, 0.5)
	_mouse_btn(p, true)
	await _frames(10)
	for k in 10:
		_mouse_move(_local(journey, 0.5 + 0.014 * k))
		await _frames(1)
	await _frames(12)
	for k in 14:
		_mouse_move(_local(journey, 0.64 - 0.02 * k))
		await _frames(1)
	await _frames(12)
	_mouse_move(_local(journey, 0.5))
	await _frames(3)
	_mouse_btn(_local(journey, 0.5), false)
	await _frames(52)   # wipe + Journey screen entrance
	# 2) back (round header button) -> title
	var back: Button = null
	for b in menu.screen.find_children("*", "Button", true, false):
		if (b as Button).tooltip_text == "back" and not (b as Button).has_meta("elastic_button"):
			back = b
			break
	if back != null:
		var c: Vector2 = back.get_global_transform() * (back.size * 0.5)
		_mouse_btn(c, true)
		await _frames(4)
		_mouse_btn(c, false)
		await _frames(52)
	# the screen was rebuilt on return: grab the fresh title ribbons
	daily = _find(menu.screen, "Desafio")
	endless = _find(menu.screen, "Infinito")
	# 3) Desafio diario: press at 30%, hold, drag to 75%, drag out -> cancel (daily run not started)
	p = _local(daily, 0.3)
	_mouse_btn(p, true)
	await _frames(14)
	for k in 12:
		_mouse_move(_local(daily, 0.3 + 0.035 * k))
		await _frames(1)
	await _frames(10)
	_mouse_move(_local(daily, 0.84))
	await _frames(2)
	_mouse_move(_local(daily, 1.06))
	await _frames(28)   # cancel fade + rest
	_mouse_btn(_local(daily, 1.06), false)
	await _frames(10)
	# 4) Infinito: press 20%, hold, drag to 55%, release -> starts the run
	p = _local(endless, 0.2)
	_mouse_btn(p, true)
	await _frames(16)
	for k in 16:
		_mouse_move(_local(endless, 0.2 + 0.022 * k))
		await _frames(1)
	await _frames(14)
	_mouse_btn(_local(endless, 0.55), false)
	await _frames(160)  # swap wipe + entrance + settle into play


func _clip_pause() -> void:
	await _frames(12)
	root.get_node("Save").tutorial_done = true
	main.start_game("ra")
	await _frames(15)
	var g = main.current
	var guard := 0
	while g != null and is_instance_valid(g) and bool(g.intro_active) and guard < 150:
		await _frames(1)
		guard += 1
	await _frames(28)
	# HUD pause (real click on the 72x72 touch area at 651,3)
	_mouse_btn(Vector2(687, 39), true)
	await _frames(3)
	_mouse_btn(Vector2(687, 39), false)
	await _frames(50)   # sheet drops in
	var cont := _find(g.pause_layer, "Continuar")
	# 1) Continuar: real hold + release -> resumes; wait; re-pause with the HUD button
	_mouse_btn(_local(cont, 0.5), true)
	await _frames(26)
	_mouse_btn(_local(cont, 0.5), false)
	await _frames(26)   # sheet sinks + game resumes
	_mouse_btn(Vector2(687, 39), true)
	await _frames(3)
	_mouse_btn(Vector2(687, 39), false)
	await _frames(50)
	# 2) Recomecar: press, hold, drag out below -> cancel (restart not triggered)
	var restart := _find(g.pause_layer, "Recome")
	_mouse_btn(_local(restart, 0.65), true)
	await _frames(16)
	for k in 8:
		_mouse_move(_local(restart, 0.65 - 0.03 * k, 0.5 + 0.05 * k))
		await _frames(1)
	_mouse_move(_local(restart, 0.38, 1.35))
	await _frames(30)
	_mouse_btn(_local(restart, 0.38, 1.35), false)
	await _frames(8)
	# 3) Poderes: press, hold, release -> sub-screen; back button -> pause panel
	var powers := _find(g.pause_layer, "Poderes")
	_mouse_btn(_local(powers, 0.5), true)
	await _frames(22)
	for k in 8:
		_mouse_move(_local(powers, 0.5 + 0.025 * k))
		await _frames(1)
	await _frames(8)
	_mouse_btn(_local(powers, 0.7), false)
	await _frames(42)
	var back1 := _find(g.pause_layer, "Voltar")
	if back1 != null:
		_mouse_btn(_local(back1, 0.5), true)
		await _frames(20)
		_mouse_btn(_local(back1, 0.5), false)
		await _frames(24)
	# 4) Ajustes: press, hold, release -> quick settings; back button -> pause panel
	var settings_btn := _find(g.pause_layer, "Ajustes")
	_mouse_btn(_local(settings_btn, 0.4), true)
	await _frames(22)
	_mouse_btn(_local(settings_btn, 0.4), false)
	await _frames(42)
	var back2 := _find(g.pause_layer, "Voltar")
	if back2 != null:
		_mouse_btn(_local(back2, 0.5), true)
		await _frames(20)
		_mouse_btn(_local(back2, 0.5), false)
		await _frames(24)
	# 5) Sair para o menu: press, hold, release -> title
	var quit := _find(g.pause_layer, "Sair")
	_mouse_btn(_local(quit, 0.5), true)
	await _frames(24)
	_mouse_btn(_local(quit, 0.5), false)
	await _frames(95)   # swap back to the title, ribbons settle


func _process(d: float) -> bool:
	t_clock += d
	if t_clock > 70.0:
		print("TIMEOUT probe_elastic_video")
		quit(2)
		return true
	return false
