extends SceneTree
## BUG 33: Reset progress leaves the previously selected locked god active in the menu and playable.
## Run: godot --headless --path . -s res://tests/test_audit_menu1.gd -- --fresh

var passes := 0
var fails := 0
var menu
var save
var settings
var locale
var data


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func _initialize() -> void:
	create_timer(90.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_audit_menu1")
		quit(2))
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _until(cond: Callable, max_s: float) -> bool:
	var t := 0.0
	while t < max_s:
		if cond.call():
			return true
		await _wait(0.02)
		t += 0.02
	return cond.call()


func _button(screen: Control, text: String) -> Button:
	for c in screen.find_children("*", "Button", true, false):
		if (c as Button).text == text:
			return c as Button
	return null


func _run() -> void:
	await process_frame
	root.size = Vector2i(720, 1280)
	save = root.get_node("Save")
	settings = root.get_node("Settings")
	locale = root.get_node("Locale")
	data = root.get_node("Data")
	settings.reset_to_defaults()
	settings.set_value("language", "en")
	locale.apply("en")
	save.path = "user://test_audit_menu1_save.json"
	save.run_path = "user://test_audit_menu1_run.json"
	save._reset_fields()
	save.best_level = 3
	save.coins = 1000
	check(save.buy_god("anubis"), "setup: Anubis is bought with 1000 gold")
	save.selected_god = "anubis"
	save.tutorial_done = true
	check(save.is_god_unlocked("anubis"), "setup: Anubis is unlocked")
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await process_frame
	check(menu.selected == "anubis", "setup: menu starts on the selected Anubis")
	menu.open("settings")
	var opened: bool = await _until(func() -> bool:
		return menu.stack.back() == "settings" and menu.screen.get_meta("of", "") == "settings" and not menu.wipe.visible, 3.0)
	check(opened, "settings is open")
	var btn := _button(menu.screen, TranslationServer.translate("SET_RESET_PROGRESS"))
	check(btn != null, "Reset progress button is there")
	if btn != null:
		btn.pressed.emit()
		btn.pressed.emit()
	check(save.best_level == 0 and save.selected_god == "ra", "reset cleared the progress and the saved god")
	check(not save.is_god_unlocked("anubis"), "Anubis is locked again")
	check(menu.selected == "ra", "menu selected god is Ra after Reset progress")
	check(menu.accent == data.god("ra").accent, "menu accent is Ra again")
	var lesson := [""]
	menu.lesson_pressed.connect(func(gid: String) -> void: lesson[0] = gid)
	var replay := _button(menu.screen, TranslationServer.translate("SET_REPLAY_TUTORIAL"))
	check(replay != null, "Replay the tutorial button is there")
	if replay != null:
		replay.pressed.emit()
	check(lesson[0] == "ra", "Replay the tutorial asks for Ra, not the locked Anubis (%s)" % lesson[0])
	menu.back()
	var back_ok: bool = await _until(func() -> bool:
		return menu.stack.is_empty() and not menu.wipe.visible, 3.0)
	check(back_ok, "back to the title")
	var played := [""]
	menu.play_pressed.connect(func(gid: String, _daily: bool) -> void: played[0] = gid)
	var endless: Button = null
	for c in menu.screen.find_children("*", "Button", true, false):
		if (c as Button).text.to_upper().contains("ENDLESS"):
			endless = c as Button
	check(endless != null, "Endless ribbon is on the title")
	if endless != null:
		endless.pressed.emit()
	check(played[0] == "ra", "Play emits Ra, not the locked Anubis (%s)" % played[0])
	menu.queue_free()
	await process_frame
	settings.reset_to_defaults()
	locale.apply(settings.get_value("language"))
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)