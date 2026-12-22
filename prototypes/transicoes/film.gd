extends SceneTree
## Films a transition on the real menu and the real run, driven by real taps.
## --write-movie out.avi --fixed-fps 60 -s res://prototypes/transicoes/film.gd -- --fresh --fx=grains --script=ra|anubis|menu [--hold=2.0] [--tail=2.4]
var a := {}
var dir
var finger: Control
var finger_at := Vector2(-200, -200)
var finger_k := 0.0


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _process(dt: float) -> bool:
	if finger != null and finger.visible:
		finger_k -= dt / 0.36
		finger.visible = finger_k > 0.0
		finger.queue_redraw()
	return false


func _wait(s: float) -> void:
	var t := 0.0
	while t < s:
		await process_frame
		t += 1.0 / 60.0


func _tap(p: Vector2) -> void:
	finger_at = p
	finger_k = 1.0
	finger.visible = true
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = p
		ev.global_position = p
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
		root.push_input(ev, true)
		if down:
			await _wait(0.10)


func _idle_after(s: float) -> void:
	while dir.busy:
		await process_frame
	await _wait(s)


func _run() -> void:
	var set_node = root.get_node("Settings")
	set_node.values["reduce_motion"] = "on" if a.has("calm") else "off"
	set_node.values["gfx_quality"] = "high"
	root.get_node("Locale").apply("pt_BR" if a.get("lang", "pt") == "pt" else "en")
	root.get_node("Save").coins = 80
	dir = load("res://prototypes/transicoes/director.gd").new()
	dir.kind = a.get("fx", "grains")
	dir.min_hold = float(a.get("hold", "2.0"))
	dir.lang = a.get("lang", "pt")
	dir.calm = a.has("calm")
	root.add_child(dir)
	var top := CanvasLayer.new()
	top.layer = 100
	root.add_child(top)
	finger = Control.new()
	finger.mouse_filter = Control.MOUSE_FILTER_IGNORE
	finger.draw.connect(func():
		if finger_k > 0.0:
			var e := 1.0 - finger_k
			finger.draw_circle(finger_at, 24.0 + 10.0 * e, Color(1, 1, 1, 0.42 * finger_k))
			finger.draw_arc(finger_at, 30.0 + 26.0 * e, 0, TAU, 48, Color(1, 1, 1, 0.9 * finger_k), 3.0, true))
	top.add_child(finger)
	var god := "anubis" if a.get("script", "ra") == "anubis" else "ra"
	if a.get("script", "ra") == "ra":
		await dir.open_app(god, float(a.get("open", "5.4")))
		await _idle_after(0.9)
	else:
		dir.open_menu(god)
		await _wait(1.0)
	match a.get("script", "ra"):
		"ra":
			await _tap(Vector2(360, 851))                # Jornada
			await _idle_after(0.75)
			await _tap(Vector2(66, 65))                  # voltar
			await _idle_after(0.70)
			await _tap(Vector2(94, 1215))                # Deuses
			await _idle_after(0.75)
			await _tap(Vector2(360, 1205))               # Jogar com Rá
		"menu":
			for p in [Vector2(271, 1215), Vector2(66, 65), Vector2(448, 1215), Vector2(66, 65), Vector2(625, 1215)]:
				await _tap(p)
				await _idle_after(0.6)
		"anubis":
			await _tap(Vector2(420, 960))                # Infinito
	await _wait(0.3)
	await _idle_after(float(a.get("tail", "0.9" if a.get("script", "ra") == "menu" else "1.9")))
	print("FILM done")
	quit()
