extends SceneTree
## Ascension in pictures: the gods screen with 0, 1 and 3 levels open, and (--film) the choice of a level, the run that starts
## with it, its pause and its results. Nothing is written to the profile (run it with --fresh).
## Stills: godot --path . --resolution 720x1280 -s tests/probe_ascension.gd -- --out DIR --fresh

var menu
var out_dir := "user://probe/"
var lang := "pt_BR"
var film := false
var save
var finger: Node2D


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
		if a[i] == "--lang" and i + 1 < a.size():
			lang = a[i + 1]
		film = film or a[i] == "--film"
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("shot ", name)


func _gods(god: String) -> void:
	menu.gods_view = god
	menu.stack = ["gods"]
	menu._show(menu._build_gods(), false)
	await _wait(0.5)


func _press(at: Vector2) -> void:
	if finger != null:
		finger.position = at
		finger.visible = true
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		root.push_input(e, true)
		await _wait(0.12)
	if finger != null:
		finger.visible = false


func _socket(n: int) -> Vector2:
	var dial = menu.find_child("AscensionDial", true, false)
	return dial.get_global_transform() * (dial.PLATE_AT + Vector2(dial.AT[n], dial.CY))


func _run() -> void:
	await process_frame
	root.get_node("Locale").apply(lang)
	save = root.get_node("Save")
	save.coins = 1240
	if film:
		await _film()
	else:
		await _stills()
	quit()


func _profile(phase: int, level := 0) -> void:
	save.best_level = phase
	save.stats["phase_best_ra"] = phase
	save.ascension_unlocked = root.get_node("Data").ascension_unlocked(phase)
	save.ascension = level


func _stills() -> void:
	root.gui_disable_input = true
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await _wait(1.0)
	if "--quick" in OS.get_cmdline_user_args():
		_profile(5, 2)
		await _gods("ra")
		await _shot("deuses_tres_niveis")
	else:
		_profile(2)
		await _gods("ra")
		await _shot("deuses_nenhum")
		_profile(3, 1)
		await _gods("ra")
		await _shot("deuses_um_nivel")
		menu.find_child("AscensionDial", true, false).choose(2)
		await _wait(0.5)
		await _shot("deuses_nivel_fechado")
		_profile(5, 2)
		await _gods("ra")
		await _shot("deuses_tres_niveis")
		await _gods("anubis")
		await _shot("deuses_tres_niveis_anubis")
		await _gods("set")
		await _shot("deuses_deus_bloqueado")
		root.get_node("Settings").values["text_size"] = 2
		_profile(3, 0)
		await _gods("anubis")
		await _shot("deuses_texto_grande")
		root.get_node("Settings").values["text_size"] = 0
	menu.queue_free()
	await _poster_still(6, 3, 2, false, "resultado_ascensao_2", true)
	if not "--quick" in OS.get_cmdline_user_args():
		await _poster_still(4, 1, 1, false, "resultado_abriu_nivel")
		await _poster_still(5, 1, 0, true, "resultado_abriu_com_conquistas")
		root.get_node("Settings").values["text_size"] = 2
		await _poster_still(5, 1, 1, true, "resultado_texto_grande", true)


func _game(level: int):
	save.ascension = level
	var g = load("res://scripts/game_3d.gd").new("ra")
	g.probe_lock = true
	root.add_child(g)
	return g


## `open`: levels open before the run that ended.
func _poster_still(phase: int, open: int, level: int, shelf: bool, name: String, pause := false) -> void:
	save.stats.clear()
	save.ascension_unlocked = open
	var g = _game(level)
	await _wait(1.0)
	g.skip_intro()
	g.phase = phase
	g.score = 14820
	g.chain_peak = 5
	if pause:
		g._toggle_pause()
		g.pause_layer.finish()
		await _wait(1.6)
		await _shot(name.replace("resultado", "pausa"))
		g._toggle_pause()
	g.game_over = true
	g._finalize_run()
	g.run_achievements = root.get_node("Achievements").defs.slice(0, 2) if shelf else []
	g._show_results()
	await _wait(6.0)
	await _shot(name)
	g.queue_free()
	await _wait(0.3)


func _film() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 100
	root.add_child(layer)
	finger = Node2D.new()
	finger.draw.connect(func():
		finger.draw_circle(Vector2.ZERO, 26.0, Color(0.1, 0.05, 0.1, 0.28))
		finger.draw_arc(Vector2.ZERO, 26.0, 0.0, TAU, 40, Color(1, 1, 1, 0.8), 3.0, true))
	finger.visible = false
	layer.add_child(finger)
	_profile(4)
	menu = load("res://scripts/menu.gd").new()
	menu.stack = ["gods"]
	var start := [false]
	menu.play_pressed.connect(func(_g, _d): start[0] = true)
	root.add_child(menu)
	menu._show(menu._build_gods(), false)
	await _wait(1.6)
	await _press(_socket(1))
	await _wait(1.2)
	await _press(_socket(3))
	await _wait(2.0)
	await _press(_socket(2))
	await _wait(1.6)
	await _press(Vector2(360, 1204))
	await _wait(0.3)
	print("RESULT play pressed ", start[0], " level ", save.ascension)
	menu.queue_free()
	var g = _game(save.ascension)
	await _wait(5.5)
	g._toggle_pause()
	g.pause_layer.finish()
	await _wait(2.4)
	g._toggle_pause()
	await _wait(1.0)
	g.phase = 5
	g.score = 20350
	g.prev_best = 0
	g.chain_peak = 5
	g._on_topped_out()
	await _wait(9.0)
