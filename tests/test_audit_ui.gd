extends SceneTree
## Audit UI proofs: BUG 57 (achievement ribbons/arrow after skipping the results show),
## BUG 58 (ascension plug shake cancelled mid-tween) and BUG 66 (elastic capture icon on re-press
## during rebound). Run: godot --headless --path . -s res://tests/test_audit_ui.gd -- --fresh

var ra_script: GDScript
var DialScript: GDScript
var Elastic: GDScript
var passes := 0
var fails := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _initialize() -> void:
	var killer := create_timer(120.0, true, false, true)
	killer.timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	ra_script = load("res://scripts/ui/results_achievements.gd")
	DialScript = load("res://scripts/ui/ascension_dial.gd")
	Elastic = load("res://scripts/ui/elastic_button.gd")
	root.size = Vector2i(720, 1280)
	var st: Node = root.get_node("Settings")
	var saved_reduce = st.values.get("reduce_motion", "auto")
	st.values["reduce_motion"] = "off"
	await _test_bug58()
	await _test_bug66()
	await _test_bug57()
	st.values["reduce_motion"] = saved_reduce
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_bug58() -> void:
	var dial = DialScript.new()
	dial.setup(0, 1)
	root.add_child(dial)
	await _frames(2)
	dial.choose(2)
	await _wait(0.10)
	check(float(dial._shake) > 0.05, "BUG 58: locked socket is mid-shake before choosing an open level (%.2f)" % float(dial._shake))
	dial.choose(1)
	check(is_equal_approx(float(dial._shake), 0.0), "BUG 58: choosing an open level kills the hint and resets the shake (%.2f)" % float(dial._shake))
	await _wait(0.35)
	check(is_equal_approx(float(dial._shake), 0.0), "BUG 58: the plug stays on its socket after the slide redraw")
	dial.queue_free()
	await _frames(2)


func _proxy_icon(e) -> TextureRect:
	var sv: SubViewport = e._capture
	if sv == null or not is_instance_valid(sv) or sv.get_child_count() == 0:
		return null
	var stage: Node = sv.get_child(0)
	if stage.get_child_count() == 0:
		return null
	var proxy: Node = stage.get_child(0)
	for c in proxy.get_children():
		if c is TextureRect:
			return c as TextureRect
	return null


func _test_bug66() -> void:
	var layer := Control.new()
	layer.size = Vector2(720, 1280)
	root.add_child(layer)
	var b := StoneUi.button("Teste", "lapis", 40)
	b.position = Vector2(100, 300)
	b.size = Vector2(483, 87)
	var ic := TextureRect.new()
	ic.name = "Icon"
	ic.position = Vector2(20, 20)
	ic.size = Vector2(36, 36)
	b.add_child(ic)
	layer.add_child(b)
	await _frames(4)
	var e = Elastic.of(b)
	check(e != null, "BUG 66: ribbon button is wired")
	if e == null:
		layer.queue_free()
		await _frames(2)
		return
	var guard: int = 0
	while not e.capture_ready() and guard < 40:
		await _frames(1)
		guard += 1
	check(e.capture_ready(), "BUG 66: capture is prewarmed")
	e.manual_clock = true
	var down := InputEventMouseButton.new()
	down.button_index = MOUSE_BUTTON_LEFT
	down.pressed = true
	down.position = Vector2(240.0, 43.0)
	e._on_gui_input(down)
	check(e.state_name() == "pressing", "BUG 66: first press starts")
	var up := InputEventMouseButton.new()
	up.button_index = MOUSE_BUTTON_LEFT
	up.pressed = false
	up.position = down.position
	e._on_gui_input(up)
	check(e.state_name() == "releasing", "BUG 66: first release starts the rebound")
	e._on_gui_input(down)
	check(e.state_name() == "pressing", "BUG 66: a re-press during the rebound starts a new contact")
	var proxy_icon := _proxy_icon(e)
	check(proxy_icon != null, "BUG 66: capture proxy has the icon child")
	check(proxy_icon != null and proxy_icon.visible, "BUG 66: proxy icon stays visible when contact rebuilds during rebound")
	check(not ic.visible, "BUG 66: original icon stays hidden under the pressed overlay")
	e._on_gui_input(up)
	e.advance_ms(900.0)
	check(e.state_name() == "idle" and ic.visible and b.self_modulate == Color.WHITE, "BUG 66: button returns to idle with its icon restored")
	layer.queue_free()
	await _frames(2)


func _test_bug57() -> void:
	var save: Node = root.get_node("Save")
	save.reset_progress()
	var game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	await _wait(0.9)
	var ach: Node = root.get_node("Achievements")
	var defs: Array = [ach.get_def("combo_ra_6"), ach.get_def("score_endless_ra_3")]
	game.run_achievements = defs
	game._summary_pending = true
	game.finalized = true
	game.score = 2600
	game.chain_peak = 3
	game.phase = 4
	game.run_gold = 33
	game.prev_best = 2000
	game.game_over = true
	game.board.running = false
	game._show_results()
	await _frames(4)
	var poster = null
	var shelf = null
	if game.results != null:
		for n in game.results.get_children():
			if n.has_method("shelf_time") and n.has_method("finish"):
				poster = n
			elif n.get_script() == ra_script:
				shelf = n
	check(poster != null and shelf != null, "BUG 57: results poster and ribbon shelf are mounted")
	if poster == null or shelf == null:
		game.queue_free()
		await _frames(2)
		return
	var arrow = shelf.arrow_node()
	check(arrow != null, "BUG 57: shelf has the arrow")
	if arrow != null:
		check(arrow.modulate.a < 0.01, "BUG 57: arrow starts hidden before the poster lands")
		check(arrow.mouse_filter == Control.MOUSE_FILTER_IGNORE, "BUG 57: hidden arrow does not catch taps")
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = Vector2(360.0, 600.0)
	poster._gui_input(ev)
	check(poster.landed, "BUG 57: tapping the poster skips the show and lands it")
	await _wait(1.0)
	check(float(shelf._front.modulate.a) >= 0.95, "BUG 57: front ribbon shows right after skipping the show (alpha %.2f)" % float(shelf._front.modulate.a))
	if shelf._back != null:
		check(float(shelf._back.modulate.a) >= 0.9, "BUG 57: back ribbon shows right after skipping the show (alpha %.2f)" % float(shelf._back.modulate.a))
	if arrow != null:
		check(arrow.modulate.a >= 0.95 and arrow.mouse_filter == Control.MOUSE_FILTER_STOP, "BUG 57: revealed arrow is visible and clickable")
	game.queue_free()
	await _frames(2)
