extends SceneTree
## The way out of the loading screen into the board, without waiting for the loading: the real scripts/main.gd opens a run and the clock of the
## loading jumps to its last half second (docs/decisions.md §23).
##   --time            real clock, no pictures: prints every frame longer than 50 ms, with the second it happened and what was on screen
##   --tail N          for a film: every frame as s000.jpg, until N frames after the countdown has started (--write-movie gives the sound; its
##                     picture has the size of the window in project.godot, not 720 x 1280)
##   --stills DIR      stepped clock (start the game with --fixed-fps 30): one picture every 0.1 s, from the hold to the first number of the countdown
##   --fx NAME         desert (default), grains, marble, suns; --reduced: "Reduzir movimento"
##   --god anubis, --stage ID (a Journey stage), --tall (720 x 1600), --lesson (a new player), --cold: also waits for the shaders of the first entry
##   --fact ID         the curiosity on the screen (scripts/transitions/facts.gd: the ones with a photograph)
##   --again           "play again": the screen before it is another run, not the menu
##   --offer           a run closed on its offer to go on: it has no entrance, so it comes up as the next panel
##   --skip S          infinite loading on, and the player presses "Pular" S seconds after the loading opened
## Several at once: CC_PROBE=tests/probe_loading_exit.gd python tools/art/_cc_run.py NAME ARGS + NAME ARGS

var main
var host
var stills := ""
var t0 := 0
var last := 0
var frames: Array = []
var rec := false
var saving: Array = []


func _initialize() -> void:
	seed(5)
	_run.call_deferred()


func _arg(n: String, d := "") -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find(n)
	return d if i < 0 or i + 1 >= a.size() else a[i + 1]


func _has(n: String) -> bool:
	return n in OS.get_cmdline_user_args()


func _state() -> String:
	var g = main.current
	var s := "exit" if host._exiting else ("load" if host.is_busy() else "board")
	if g != null and is_instance_valid(g) and g.get("board") != null:
		var w = g.intro_ctrl
		s += " wind=%.2f" % w.t if w != null and is_instance_valid(w) else " wind=-"
		s += " count=%s" % ("on" if g.count_layer != null else "off")
	return s


func _process(_d: float) -> bool:
	var n := Time.get_ticks_usec()
	if rec:
		frames.append([(last - t0) / 1e6, (n - last) / 1000.0, _state()])
	last = n
	return false


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	while not host.visible:      # the board is being drawn for the transition, without being shown
		await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	var path := stills.path_join(n + ".png")
	saving.append(WorkerThreadPool.add_task(func() -> void: img.save_png(path)))


func _run() -> void:
	stills = _arg("--stills")
	if _has("--time"):
		stills = ""
	var tall := _has("--tall")
	root.borderless = true
	root.size = Vector2i(720, 1600 if tall else 1280)
	root.position = Vector2i(-3000, 0)
	var save = root.get_node("Save")
	var settings = root.get_node("Settings")
	save.tutorial_done = true
	save.active_transition = _arg("--fx", "desert")
	root.get_node("Locale").apply("pt_BR")
	settings.values["reduce_motion"] = "on" if _has("--reduced") else "off"
	settings.values["infinite_loading"] = _has("--skip")
	var offer := {}
	if _has("--offer"):
		var g = load("res://scripts/game_3d.gd").new("ra")
		root.add_child(g)
		await create_timer(0.3).timeout
		g.skip_intro()
		g.score = 7000
		g.phase = 3
		g._on_topped_out()
		g.free()
		offer = save.load_run()
		print("mark offer %s" % offer.get("continue_offer"))
	main = load("res://scripts/main.gd").new()
	root.add_child(main)
	host = main.transition_host
	await create_timer(1.2).timeout
	var god := _arg("--god", "ra")
	if _has("--again"):
		main._replace_current(load("res://scripts/game_3d.gd").new("anubis"))
		await create_timer(2.0).timeout
	t0 = Time.get_ticks_usec()
	last = t0
	rec = true
	if _arg("--stage") != "":
		main.start_stage(_arg("--stage"), god)
	elif _has("--offer"):
		main.continue_game(offer)
	else:
		save.tutorial_done = not _has("--lesson")
		main.start_game(god)
	if not host.is_busy():
		print("FAIL the loading did not open")
		quit(1)
		return
	if _arg("--fact") != "":
		host._fx.set_fact_entry(load("res://scripts/transitions/facts_data.gd").by_id(_arg("--fact")), "pt")
	if not _has("--cold"):
		host._warmed = true
		host._drop_warm()
	if _has("--skip"):
		await create_timer(float(_arg("--skip", "9.0"))).timeout
		host._controls.skip_pressed.emit()
	else:
		await create_timer(0.3).timeout
		host._ti = maxf(host._ti, 3.6)
		host._elapsed = maxf(host._elapsed, 7.4)
	print("mark jump %.2f" % [(Time.get_ticks_usec() - t0) / 1e6])
	var i := 0
	var counted := 0
	var tail := int(_arg("--tail", "6"))
	while counted < tail and i < 400:
		if stills != "":
			var g = main.current
			if _has("--tail"):
				await RenderingServer.frame_post_draw
				var img := root.get_texture().get_image()
				var path := stills.path_join("s%03d.jpg" % i)
				saving.append(WorkerThreadPool.add_task(func() -> void: img.save_jpg(path, 0.95)))
			elif i % 3 == 0:
				print("mark %03d %s" % [i, _state()])
				await _shot("s%03d" % i)
			else:
				await process_frame
		else:
			await process_frame
		if not host.is_busy() and (main.current.get("count_layer") != null or not main.current.intro_active):
			counted += 1
		if stills == "" and i >= 390:
			i = 380
			if (Time.get_ticks_usec() - t0) / 1e6 > 25.0:
				break
		i += 1
	rec = false
	for f in frames:
		if f[1] > 50.0:
			print("mark long %.2f s  %.0f ms  %s" % [f[0], f[1], f[2]])
	for id in saving:
		WorkerThreadPool.wait_for_task_completion(id)
	print("mark done %d frames, %.1f s" % [frames.size(), (Time.get_ticks_usec() - t0) / 1e6])
	quit(0)
