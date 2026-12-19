extends SceneTree
## Pre-game menu motion probe (Egistone, 2026-12-18). Not headless (needs a GPU).
##
## Diagnosis clips of every out-of-run screen (baseline, no motion flag):
##   godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 \
##     -s tests/probe_pre_game_motion.gd -- --fresh --clip=diag_journey
##   clips: diag_menu diag_journey diag_gods diag_altar diag_achievements diag_settings diag_path
## Pilot comparison (title + transition to Journey and back), identical timeline for baseline and A/B/C:
##   ... -- --fresh --clip=pilot [--ui-motion=a|b|c]
## Reduce-motion proof (same pilot timeline, reduced motion forced in memory):
##   ... -- --fresh --clip=reduce --ui-motion=a
## Always run with --fresh (test save only). The UI language is forced to pt_BR (the creator's language).

var clip := "pilot"
var menu
var neutral := Vector2(360, 520)
var demo_presses := 0
var demo_found := 0
var t_start_ms := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--clip="):
			clip = a.trim_prefix("--clip=")
		if a.begins_with("--ui-motion="):
			pass
	t_start_ms = Time.get_ticks_msec()
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _win(pos: Vector2) -> Vector2:
	return root.get_final_transform() * pos


func _mouse_click(pos: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = _win(pos)
	ev.global_position = ev.position
	Input.parse_input_event(ev)


func _mouse_move(pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	ev.position = _win(pos)
	ev.global_position = ev.position
	Input.parse_input_event(ev)


func _tap(pos: Vector2, hold := 2, after := 1) -> void:
	_mouse_click(pos, true)
	await _frames(hold)
	_mouse_click(pos, false)
	await _frames(after)


## Presses a button, holds, drags off it and releases: shows the press and return feedback
## without firing the action (the screen must not change).
func _press_demo(pos: Vector2) -> void:
	_mouse_click(pos, true)
	await _frames(6)
	_mouse_move(neutral)
	await _frames(2)
	_mouse_click(neutral, false)
	await _frames(9)
	demo_presses += 1


func _find_button(n: Node, needle: String, contains := false) -> Button:
	if n is Button and not (n is OptionButton):
		var b := n as Button
		if b.is_visible_in_tree():
			var t := b.text.to_upper()
			var q := needle.to_upper()
			if (contains and t.find(q) >= 0) or (not contains and t.begins_with(q)):
				return b
	for c in n.get_children():
		var f := _find_button(c, needle, contains)
		if f != null:
			return f
	return null


func _buttons(n: Node, out: Array, only_visible := true) -> Array:
	if n is Button and not (n is OptionButton):
		if not only_visible or (n as Button).is_visible_in_tree():
			out.append(n)
	for c in n.get_children():
		_buttons(c, out, only_visible)
	return out


func _find_back(n: Node) -> Control:
	if n is Control and (n as Control).tooltip_text == "back" and n is Button:
		return n
	for c in n.get_children():
		var f := _find_back(c)
		if f != null:
			return f
	return null


func _find_scroll(n: Node) -> ScrollContainer:
	if n is ScrollContainer and (n as ScrollContainer).is_visible_in_tree():
		return n
	for c in n.get_children():
		var s := _find_scroll(c)
		if s != null:
			return s
	return null


func _center(c: Control) -> Vector2:
	return c.get_global_rect().get_center()


func _scroll_to(sc: ScrollContainer, target: float, dur: float) -> void:
	var tw := sc.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_property(sc, "scroll_vertical", int(target), dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished


func _tap_back(wait_after := 0.9) -> void:
	var bk := _find_back(menu)
	if bk != null:
		await _tap(_center(bk))
	else:
		print("WARN back button not found")
	await _wait(wait_after)


func _run() -> void:
	var loc := root.get_node_or_null("Locale")
	if loc != null:
		loc.apply("pt_BR")   # creator's language; the test save stays untouched
	var st := root.get_node_or_null("Settings")
	if st != null and clip == "reduce":
		st.values["reduce_motion"] = "on"   # in memory only, never saved
		st.apply_all()
	var MenuScript = load("res://scripts/menu.gd")
	menu = MenuScript.new()
	root.add_child(menu)
	match clip:
		"pilot", "reduce":
			await _clip_pilot()
		"diag_menu":
			await _clip_diag_menu()
		"diag_journey":
			await _clip_diag_journey()
		"diag_gods":
			await _clip_diag_gods()
		"diag_altar":
			await _clip_diag_altar()
		"diag_achievements":
			await _clip_diag_achievements()
		"diag_settings":
			await _clip_diag_settings()
		"diag_path":
			await _clip_diag_path()
		_:
			print("WARN unknown clip ", clip)
			await _clip_pilot()
	var info := "CLIP DONE clip=%s mode=%s" % [clip, _mode_name()]
	if clip == "pilot" or clip == "reduce":
		info += " press_demos=%d buttons_found=%d control_plays=%d" % [demo_presses, demo_found, int(UiSfx.plays.get("control", 0))]
	print(info)
	quit()


func _mode_name() -> String:
	if not Engine.has_meta("_probe_uimode"):
		var m := ""
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--ui-motion="):
				m = a.trim_prefix("--ui-motion=").to_lower()
		Engine.set_meta("_probe_uimode", m)
	return String(Engine.get_meta("_probe_uimode"))


# ---------------- pilot: title + transition to Journey and back ----------------

func _title_buttons() -> Array:
	var out := []
	var names := ["MENU_JOURNEY", "MENU_ENDLESS", "MENU_DAILY", "MENU_GODS", "MENU_ACHIEVEMENTS", "MENU_ALTAR", "MENU_SETTINGS"]
	for k in names:
		var b := _find_button(menu, TranslationServer.translate(k))
		if b != null:
			out.append(b)
		else:
			print("WARN missing title button ", k)
	# the god rule under the wordmark (opens the gods gallery)
	var rules := []
	_flat_buttons(menu, rules)
	for b in rules:
		if (b as Button).tooltip_text == TranslationServer.translate("MENU_GODS"):
			out.append(b)
			break
	return out


func _flat_buttons(n: Node, out: Array) -> void:
	if n is Button and (n as Button).flat and (n as Button).is_visible_in_tree() and (n as Button).tooltip_text != "back":
		out.append(n)
	for c in n.get_children():
		_flat_buttons(c, out)


func _clip_pilot() -> void:
	print("pilot start mode=", _mode_name(), " reduce=", root.get_node("Settings").reduce_motion())
	await _frames(60)                      # entrance + settled idle (2.0 s)
	# every title button: press, hold, slide off, return (no action fires)
	var order := ["MENU_JOURNEY", "MENU_ENDLESS", "MENU_DAILY", "rule", "MENU_GODS", "MENU_ACHIEVEMENTS", "MENU_ALTAR", "MENU_SETTINGS"]
	for key in order:
		var b: Button = null
		if key == "rule":
			var rules := []
			_flat_buttons(menu, rules)
			for x in rules:
				if (x as Button).tooltip_text == TranslationServer.translate("MENU_GODS"):
					b = x
					break
		else:
			b = _find_button(menu, TranslationServer.translate(key))
			# footer buttons share the word with nothing else on the title
		if b == null:
			print("WARN pilot button missing ", key)
			continue
		demo_found += 1
		await _press_demo(_center(b))
	await _frames(15)                      # idle beat before the screen change (0.5 s)
	# real tap on the Journey ribbon
	var jb := _find_button(menu, TranslationServer.translate("MENU_JOURNEY"))
	if jb != null:
		await _tap(_center(jb))
	else:
		print("WARN journey ribbon not found")
	await _frames(66)                      # transition + Journey entrance + idle (2.2 s)
	# back to the title (round back button of the Journey header, top-left)
	await _tap(Vector2(66, 65))
	await _frames(90)                      # back transition + title entrance + idle (3.0 s)


# ---------------- diagnosis clips (baseline) ----------------

func _open_screen_via_tap(key: String) -> void:
	var b := _find_button(menu, TranslationServer.translate(key))
	if b != null:
		await _tap(_center(b))
	else:
		print("WARN button not found for ", key)
		menu.open(key.trim_prefix("MENU_").to_lower())


func _clip_diag_menu() -> void:
	await _frames(72)                      # entrance settles, idle holds (2.4 s)
	await _frames(36)                      # idle beat (1.2 s)
	for key in ["MENU_JOURNEY", "MENU_ENDLESS", "MENU_DAILY", "MENU_GODS", "MENU_ACHIEVEMENTS", "MENU_ALTAR", "MENU_SETTINGS"]:
		var b := _find_button(menu, TranslationServer.translate(key))
		if b != null:
			demo_found += 1
			await _press_demo(_center(b))
	await _frames(42)
	demo_presses += 0


func _clip_diag_journey() -> void:
	await _frames(35)
	await _open_screen_via_tap("MENU_JOURNEY")
	await _frames(60)                      # entry animations + settle (2.0 s)
	var sc := _find_scroll(menu.screen)
	if sc != null:
		await _scroll_to(sc, 700.0, 1.0)
		await _frames(36)                  # idle with the next stage pulsing (1.2 s)
		await _scroll_to(sc, 0.0, 0.7)
	await _frames(24)
	await _tap_back(0.9)


func _clip_diag_gods() -> void:
	await _frames(35)
	await _open_screen_via_tap("MENU_GODS")
	await _frames(60)
	# next-god arrow: rightmost 72 px round button without tooltip
	var arrows := []
	for b in _buttons(menu.screen, []):
		var bt := b as Button
		if bt.size.x == 72 and bt.tooltip_text == "":
			arrows.append(bt)
	arrows.sort_custom(func(a, b): return a.get_global_rect().position.x < b.get_global_rect().position.x)
	if arrows.size() >= 2:
		await _tap(_center(arrows[arrows.size() - 1]))
		await _frames(30)                  # static redraw of the gallery (1.0 s)
	# first portrait (Ra) in the row
	var portraits := []
	for b in _buttons(menu.screen, []):
		var bt := b as Button
		if bt.size.x == 107 and bt.size.y == 140:
			portraits.append(bt)
	portraits.sort_custom(func(a, b): return a.get_global_rect().position.x < b.get_global_rect().position.x)
	if portraits.size() > 0:
		await _tap(_center(portraits[0]))
		await _frames(30)
	# press the main ribbon (hold and slide off; selection already on Ra)
	var act := _find_button(menu.screen, TranslationServer.translate("GODS_PLAY_WITH").split("%")[0].strip_edges(), true)
	if act != null:
		await _press_demo(_center(act))
	await _frames(18)
	await _tap_back(0.9)


func _clip_diag_altar() -> void:
	await _frames(35)
	await _open_screen_via_tap("MENU_ALTAR")
	await _frames(60)
	# scroll the relic grid, tap a relic (toast), back to top, spin the altar (reward)
	var sc := _find_scroll(menu.screen)
	if sc != null:
		await _scroll_to(sc, 288.0, 0.8)
		await _frames(12)
	# first relic tile (208 x 196) fully below the header
	var tiles := []
	for b in _buttons(menu.screen, []):
		var bt := b as Button
		if bt.size.x == 208 and bt.size.y == 196:
			tiles.append(bt)
	tiles.sort_custom(func(a, b): return a.get_global_rect().position.y < b.get_global_rect().position.y)
	if tiles.size() > 3:
		await _tap(_center(tiles[3]))      # a visible tile in the second row
		await _frames(36)                  # toast slides in and holds (1.2 s)
		await _frames(45)                  # toast leaves (1.5 s)
	if sc != null:
		await _scroll_to(sc, 0.0, 0.7)
	await _frames(12)
	var spin := _find_button(menu.screen, "Girar", true)
	if spin != null:
		await _tap(_center(spin))
		await _frames(78)                  # transition + reward banner + coin update (2.6 s)
	else:
		print("WARN spin button not found")
	await _tap_back(1.0)


func _clip_diag_achievements() -> void:
	await _frames(35)
	await _open_screen_via_tap("MENU_ACHIEVEMENTS")
	await _frames(66)
	# category chip: Chains (re-renders the list)
	var chip := _find_button(menu.screen, TranslationServer.translate("ACH_CAT_CHAIN"))
	if chip != null:
		await _tap(_center(chip))
		await _frames(30)                  # static redraw (1.0 s)
	var sc := _find_scroll(menu.screen)
	if sc != null:
		await _scroll_to(sc, 760.0, 1.0)
		await _frames(30)                  # idle while scrolled (1.0 s)
		await _scroll_to(sc, 0.0, 0.6)
	await _frames(18)
	await _tap_back(0.9)


func _clip_diag_settings() -> void:
	await _frames(35)
	await _open_screen_via_tap("MENU_SETTINGS")
	await _frames(66)                      # staggered rows slide in (2.2 s)
	# toggle "keep other music" (the 2nd On/Off switch)
	var switches := []
	for b in _buttons(menu.screen, []):
		var bt := b as Button
		var t := bt.text.to_upper()
		if t == TranslationServer.translate("SET_ON").to_upper() or t == TranslationServer.translate("SET_OFF").to_upper():
			switches.append(bt)
	switches.sort_custom(func(a, b): return a.get_global_rect().position.y < b.get_global_rect().position.y)
	if switches.size() >= 2:
		await _tap(_center(switches[1]))
		await _frames(24)
	# drag the master volume slider to ~0.55
	var sliders := []
	_sliders(menu.screen, sliders)
	if sliders.size() > 0:
		var s: HSlider = sliders[0]
		var r := s.get_global_rect()
		var p0 := Vector2(r.position.x + r.size.x * 0.79, r.position.y + r.size.y * 0.5)
		var p1 := Vector2(r.position.x + r.size.x * 0.5, p0.y)
		_mouse_click(p0, true)
		await _frames(2)
		for k in range(1, 13):
			_mouse_move(p0.lerp(p1, k / 12.0))
			await process_frame
		await _frames(2)
		_mouse_click(p1, false)
		await _frames(14)
	# scroll to Gameplay & Accessibility and back
	var sc := _find_scroll(menu.screen)
	if sc != null:
		await _scroll_to(sc, 560.0, 0.9)
		await _frames(30)                  # idle showing "Reduce motion" rows (1.0 s)
		await _scroll_to(sc, 0.0, 0.6)
	await _frames(18)
	await _tap_back(0.9)


func _sliders(n: Node, out: Array) -> void:
	if n is HSlider and (n as HSlider).is_visible_in_tree():
		out.append(n)
	for c in n.get_children():
		_sliders(c, out)


func _clip_diag_path() -> void:
	await _frames(42)
	for key in ["MENU_JOURNEY", "MENU_GODS", "MENU_ALTAR", "MENU_ACHIEVEMENTS", "MENU_SETTINGS"]:
		await _open_screen_via_tap(key)
		await _frames(48)                  # transition lands + entry animations mostly done (1.6 s)
		await _frames(12)                  # a short idle beat (0.4 s)
		await _tap_back(0.35)
		await _frames(35)                  # back transition + title entry settles (1.17 s)
	await _frames(24)
