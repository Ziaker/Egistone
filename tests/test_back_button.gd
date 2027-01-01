extends SceneTree
## Back button (NOTIFICATION_WM_GO_BACK_REQUEST): the results poster's visible "menu" button and its guards, the menu
## covered by the loading / transition, the staged run behind it, and the menu and pause that still answer to back.
## Run: godot --headless --path . -s res://tests/test_back_button.gd -- --fresh

const BACK := Node.NOTIFICATION_WM_GO_BACK_REQUEST

var passes := 0
var fails := 0
var save
var settings


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _reset() -> void:
	save._reset_fields()
	save.clear_all_runs()
	save.tutorial_done = true


func _game():
	var g = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	return g


func _finish_poster(g) -> void:
	if g.results == null:
		return
	for c in g.results.get_children():
		if c.has_method("finish") and c.has_method("when"):
			c.call("finish")
			return


func _menu_button(g) -> Button:
	if g.results == null:
		return null
	for c in g.results.get_children():
		if c is Button and (c as Button).text == g.tr("OVER_MENU"):
			return c
	return null


func _results_game(offer := false):
	var g = _game()
	g.score = 1234
	g.phase = 3
	if offer:
		g._on_topped_out()
	else:
		g.game_over = true
		g.run_gold = 50
		g.prev_best = 1000
		g._show_results()
	return g


func _test_results() -> void:
	_reset()
	var g = _results_game()
	var hits := [0]
	g.back_to_menu.connect(func(): hits[0] += 1)
	g.notification(BACK)
	check(hits[0] == 0, "back before the poster's menu button can be pressed does nothing")
	_finish_poster(g)
	var b := _menu_button(g)
	check(b != null and b.is_visible_in_tree() and not b.disabled, "the poster shows its menu button")
	g.notification(BACK)
	check(hits[0] == 1, "back does what the visible menu button does")
	g.notification(BACK)
	check(hits[0] == 1, "a second back does nothing")
	g.free()
	var g2 = _results_game()
	_finish_poster(g2)
	var h2 := [0]
	g2.back_to_menu.connect(func(): h2[0] += 1)
	var b2 := _menu_button(g2)
	b2.pressed.emit()
	check(h2[0] == 1, "the visible menu button emits the same signal")
	g2.free()


func _test_offer() -> void:
	_reset()
	var g = _results_game(true)
	var hits := [0]
	g.back_to_menu.connect(func(): hits[0] += 1)
	_finish_poster(g)
	check(g.game_over and g.continue_offer and g.results != null and _menu_button(g) == null, "the continue offer poster has no menu button")
	g.notification(BACK)
	check(hits[0] == 0 and g.continue_offer and g.game_over and save.has_run(), "back on a continue offer skips neither the offer nor the payment")
	g.free()


func _test_choice() -> void:
	_reset()
	var g = _game()
	var hits := [0]
	g.back_to_menu.connect(func(): hits[0] += 1)
	g._open_relic_modal(["feather_of_maat"])
	g.notification(BACK)
	check(hits[0] == 0 and not g.paused and g.relic_layer != null, "back does not skip a waiting choice nor pause it")
	g.free()


func _test_menu_loading() -> void:
	_reset()
	var main = load("res://scripts/main.gd").new()
	root.add_child(main)
	await process_frame
	var host = main.transition_host
	host.without_screen = true
	host.set_process(false)
	var menu = main.current
	main.start_game("ra")
	check(host.is_busy() and main.current == menu, "the loading covers the menu")
	menu._notification(BACK)
	check(not menu.has_node("QuitBox") and menu.stack.is_empty(), "back under the loading opens nothing on the menu")
	var run = host._run
	host._mount_run()
	check(run != null and run.is_inside_tree() and run.staged, "the run is put together behind the loading, asleep")
	run.notification(BACK)
	check(not run.paused and not save.has_run(), "back on the staged run does nothing")
	menu._notification(BACK)
	check(not menu.has_node("QuitBox") and main.current == menu, "and the menu under it still ignores back")
	main.free()
	await process_frame


func _test_menu_walk() -> void:
	_reset()
	var menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await process_frame
	menu.stack = ["settings"]
	menu._show(menu._build("settings"), false)
	await process_frame
	menu._notification(BACK)
	check(menu.stack.is_empty() and not menu.has_node("QuitBox"), "back walks the menu back")
	menu._notification(BACK)
	check(menu.has_node("QuitBox"), "back at the title asks to quit")
	menu.queue_free()
	await process_frame


func _test_pause() -> void:
	_reset()
	var g = _game()
	g.notification(BACK)
	check(g.paused and g.pause_layer != null, "back still pauses a run")
	g.free()


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	settings = root.get_node("Settings")
	save.path = "user://test_save.json"
	save.run_path = "user://test_run.json"
	settings.values["reduce_motion"] = "off"
	settings.values["infinite_loading"] = false
	_test_results()
	_test_offer()
	_test_choice()
	await _test_menu_loading()
	await _test_menu_walk()
	_test_pause()
	_reset()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
