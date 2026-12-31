extends SceneTree
## Headless checks for the pre-game menu motion pilot (scripts/ui/ui_motion.gd), run for every language.
## godot --headless --path . -s res://tests/test_ui_motion.gd -- --fresh
## Checks per mode (baseline "" and --ui-motion=a|b|c): flag parsing, every title button wired, press moves and
## returns, press plays the existing UiSfx control knock, transitions reach the next screen and come back, reduce
## motion removes the movement. No save file is written (baseline/--fresh test save only).

const TIMEOUT_S := 120.0
const MODES := ["", "a", "b", "c"]

var fails := 0
var passes := 0
var menu_script
var motion
var menu
var saved_reduce = "auto"


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	var killer := create_timer(TIMEOUT_S, true, false, true)
	killer.timeout.connect(func():
		print("TIMEOUT test_ui_motion")
		quit(2))
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _title_buttons(m) -> Array:
	var out := []
	# locate buttons by text on the live title screen; the closed Journey ribbon ends with " · " + MENU_SOON
	var soon: String = String(TranslationServer.translate("MENU_SOON"))
	var want := [
		TranslationServer.translate("MENU_JOURNEY"), TranslationServer.translate("MENU_ENDLESS"),
		TranslationServer.translate("MENU_DAILY"), TranslationServer.translate("MENU_GODS"),
		TranslationServer.translate("MENU_ACHIEVEMENTS"), TranslationServer.translate("MENU_ALTAR"),
		TranslationServer.translate("MENU_SETTINGS"),
	]
	var all := []
	_collect_buttons(m, all)
	for b in all:
		var bt: Button = b as Button
		var label: String = bt.text.strip_edges().to_upper()
		for w in want:
			var word: String = String(w).to_upper()
			if label == word or label == word + " · " + soon.to_upper():
				out.append(bt)
				break
		if bt.tooltip_text == TranslationServer.translate("MENU_GODS") and bt.flat and bt.text == "":
			out.append(bt)
	return out


func _collect_buttons(n: Node, out: Array) -> void:
	if n is Button and not (n is OptionButton):
		out.append(n)
	for c in n.get_children():
		_collect_buttons(c, out)


func _in_list(arr: Array, v) -> bool:
	for x in arr:
		if x == v:
			return true
	return false


func _run() -> void:
	await _frames(2)
	root.size = Vector2i(720, 1280)
	menu_script = load("res://scripts/menu.gd")
	motion = load("res://scripts/ui/ui_motion.gd")
	var settings := root.get_node("Settings")
	saved_reduce = str(settings.values.get("reduce_motion", "auto"))
	# ---- flag parsing (pure) ----
	check(motion.parse_mode(PackedStringArray([])) == "", "no flag -> baseline")
	check(motion.parse_mode(PackedStringArray(["--ui-motion=a"])) == "a", "--ui-motion=a parses")
	check(motion.parse_mode(PackedStringArray(["--ui-motion=B"])) == "b", "--ui-motion=B parses lowercase b")
	check(motion.parse_mode(PackedStringArray(["--ui-motion", "c"])) == "c", "--ui-motion c (two args) parses")
	check(motion.parse_mode(PackedStringArray(["--ui-motion=z"])) == "", "unknown option is ignored")
	var sd: Dictionary = load("res://scripts/settings.gd").DEFAULTS
	check(not sd.has("ui_motion") and not sd.has("ui-motion"), "no player setting for ui-motion (flag only)")
	# ---- each mode ----
	for mode in MODES:
		for reduced in [false, true]:
			await _test_mode(String(mode), reduced, settings)
	settings.values["reduce_motion"] = saved_reduce
	settings.apply_all()
	motion.set_mode_for_test("")
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_mode(mode: String, reduced: bool, settings) -> void:
	var tag := "mode=%s reduce=%s" % [mode if mode != "" else "baseline", str(reduced)]
	settings.values["reduce_motion"] = "on" if reduced else "off"
	motion.set_mode_for_test(mode)
	menu = menu_script.new()
	root.add_child(menu)
	await _frames(2)
	var buttons := _title_buttons(menu)
	# the god chip (flat empty button with the MENU_GODS tooltip) is one of them
	check(buttons.size() == 8, "%s: 8 title buttons wired/found (%d)" % [tag, buttons.size()])
	var soon_upper: String = String(TranslationServer.translate("MENU_SOON")).to_upper()
	var closed: Array = buttons.filter(func(b): return (b as Button).text.to_upper().ends_with(" · " + soon_upper))
	check(closed.size() == 1 and (closed[0] as Button).disabled, "%s: the closed Journey ribbon says coming soon and is disabled" % tag)
	var wired := 0
	for b in buttons:
		if (b as Button).has_meta("uim_wired"):
			wired += 1
	if mode == "":
		check(wired == 0, "%s: baseline leaves buttons untouched" % tag)
	else:
		check(wired == 8, "%s: every title button has press wiring" % tag)
	# let the entrance finish
	await _wait(2.0)
	var jb: Button = buttons[0]
	var before := jb.offset_transform_position
	if mode != "":
		var control0 := int(UiSfx.plays.get("control", 0))
		jb.button_down.emit()
		await _wait(0.10)
		var moved: bool = jb.offset_transform_position.distance_to(before) > 0.4 or absf(jb.offset_transform_scale.x - 1.0) > 0.004 or absf(jb.offset_transform_scale.y - 1.0) > 0.004 or absf(jb.offset_transform_rotation) > 0.004
		if reduced:
			check(not moved, "%s: reduce motion press does not move" % tag)
		else:
			check(moved, "%s: press moves the button" % tag)
		jb.button_up.emit()
		await _wait(0.55)
		var back_ok: bool = jb.offset_transform_position.length() < 0.05 and absf(jb.offset_transform_scale.x - 1.0) < 0.004 and absf(jb.offset_transform_scale.y - 1.0) < 0.004 and absf(jb.offset_transform_rotation) < 0.004
		check(back_ok, "%s: button returns to rest after release" % tag)
		check(int(UiSfx.plays.get("control", 0)) > control0, "%s: press plays existing UiSfx control knock" % tag)
		# every button knocks (spaced past the 45 ms rate limit)
		var c1 := int(UiSfx.plays.get("control", 0))
		var n_ok := 0
		for b in buttons:
			(b as Button).button_down.emit()
			(b as Button).button_up.emit()
			await _wait(0.06)
			n_ok += 1
		check(int(UiSfx.plays.get("control", 0)) >= c1 + 7, "%s: every button plays the knock (%d/%d)" % [tag, int(UiSfx.plays.get("control", 0)) - c1, n_ok])
	else:
		# baseline: no press motion and no sound from the motion layer
		var c0 := int(UiSfx.plays.get("control", 0))
		jb.button_down.emit()
		await _wait(0.10)
		check(jb.offset_transform_position.distance_to(before) < 0.01, "%s: baseline press leaves the transform alone" % tag)
		jb.button_up.emit()
		check(int(UiSfx.plays.get("control", 0)) == c0, "%s: baseline press is silent (no motion knock)" % tag)
	# transition forward and back
	var t0 := Time.get_ticks_msec()
	menu.open("journey")
	var waited := 0.0
	while bool(menu.get_meta("uim_transition_busy", false)) and waited < 2.0:
		await _wait(0.05)
		waited += 0.05
	await _wait(0.15)
	var dt := float(Time.get_ticks_msec() - t0) / 1000.0
	check(String(menu.stack.back()) == "journey" and menu.screen != null, "%s: open(journey) lands on the Journey screen" % tag)
	check(dt < 1.2, "%s: transition forward finishes promptly (%.2f s)" % [tag, dt])
	if mode != "" and not reduced:
		# entering the destination screen actually ran the language transition (overlay children were used)
		check(menu.has_meta("uim_layer"), "%s: transition layer exists" % tag)
	menu.back()
	waited = 0.0
	while bool(menu.get_meta("uim_transition_busy", false)) and waited < 2.0:
		await _wait(0.05)
		waited += 0.05
	await _wait(0.15)
	check(menu.stack.is_empty() and menu.screen != null, "%s: back returns to the title" % tag)
	# title rebuilt by back(): buttons are wired again in every option
	if mode != "" and not reduced:
		var w2 := 0
		for b in _title_buttons(menu):
			if (b as Button).has_meta("uim_wired"):
				w2 += 1
		check(w2 == 8, "%s: rebuilt title wires all 8 buttons (%d)" % [tag, w2])
	menu.queue_free()
	await _frames(2)
