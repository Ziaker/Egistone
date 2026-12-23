extends SceneTree
## Movie of the credits: Settings > Credits & licenses, the whole page scrolling, one font license read, back to the credits.
## godot --path . --resolution 720x1280 --write-movie credits.avi --fixed-fps 30 -s res://tests/probe_credits.gd -- --fresh [--xl] [--hold]
## --xl = Extra large text; --hold = only the top of the page and of a license (short run for stills).
## --shots DIR = stills instead (needs a real window); --tall = a 720x1600 phone; --lang en

var menu


func _initialize() -> void:
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _scroll(seconds: float, to := 1.0) -> void:
	var sc: ScrollContainer = menu.screen.find_children("*", "ScrollContainer", true, false)[0]
	var bar := sc.get_v_scroll_bar()
	var tw := create_tween()
	tw.tween_property(sc, "scroll_vertical", int((bar.max_value - bar.page) * to), seconds).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished


func _run() -> void:
	await process_frame
	var args := OS.get_cmdline_user_args()
	root.get_node("Locale").apply(args[args.find("--lang") + 1] if "--lang" in args else "pt_BR")
	root.get_node("Settings").values["text_size"] = 2 if "--xl" in args else 0
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	root.gui_disable_input = true
	await _wait(0.6)
	if "--shots" in args:
		await _stills(args[args.find("--shots") + 1], Vector2i(720, 1600 if "--tall" in args else 1280))
		quit()
		return
	menu.stack.append("settings")
	menu.open("credits")
	await _wait(2.0)
	if not "--hold" in args:
		await _scroll(13.0)
		await _wait(0.8)
	menu.open("license:cormorant")
	await _wait(1.6)
	if not "--hold" in args:
		await _scroll(3.5)
		menu.back()
		await _wait(1.2)
	quit()


func _stills(dir: String, px: Vector2i) -> void:
	DirAccess.make_dir_recursive_absolute(dir)
	menu.queue_free()
	root.size = px
	await _wait(0.4)
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await _wait(0.4)
	menu.open("credits")
	await _wait(1.6)
	await _shot(dir, "creditos_vozes")
	for at in [["creditos_fotos", 0.33], ["creditos_fontes", 0.72], ["creditos_fim", 1.0]]:
		await _scroll(0.2, at[1])
		await _wait(0.2)
		await _shot(dir, at[0])
	menu.open("license:barlow")
	await _wait(1.6)
	await _shot(dir, "licenca_fonte")
	menu.open("license:godot_parts")
	await _wait(3.0)
	await _shot(dir, "licenca_godot")


func _shot(dir: String, n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(n + ".png"))
