extends SceneTree
## The missions on the menu: the two ribbons of the title and their tags, the change of screen, the boards in every size,
## language and day or night, collecting a reward once, midnight with the board open, reduced motion.
## Run: godot --headless --path . -s res://tests/test_missions_menu.gd -- --fresh

var M
var save
var settings
var passes := 0
var fails := 0


func check(cond: bool, label: String) -> void:
	passes += 1 if cond else 0
	fails += 0 if cond else 1
	print("ok   " if cond else "FAIL ", label)


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


## Waits frame by frame until `cond` is true: at most `limit` seconds of wall clock.
func _until(cond: Callable, limit := 6.0) -> bool:
	var t0 := Time.get_ticks_msec()
	while not cond.call():
		if Time.get_ticks_msec() - t0 >= int(limit * 1000.0):
			return false
		await process_frame
	return true


func _has_board(m) -> bool:
	return m.screen != null and m.screen.get_children().any(func(c): return c.get_script() == load("res://scripts/ui/missions_board.gd"))


## The board is on the screen and its claim buttons have finished flipping in.
func _board_ready(m) -> bool:
	return _has_board(m) and _claims(m).all(func(b): return b.scale.is_equal_approx(Vector2.ONE) and b.modulate.a == 1.0)


func _at(text: String) -> int:
	return int(Time.get_unix_time_from_datetime_string(text))


## Every mission of today and of the week half done; `done` of each kind finished.
func _fill(done_daily: int, done_weekly: int) -> void:
	save.reset_progress()
	for k in ["daily", "weekly"]:
		var ms: Array = M.list(k)
		var n := done_daily if k == "daily" else done_weekly
		save.missions[k] = {str(M.day_id() if k == "daily" else M.week_id()): {
			"p": range(ms.size()).map(func(i): return int(ms[i].goal) if i < n else int(ms[i].goal) / 2),
			"c": range(ms.size()).map(func(_i): return 0)}}


func _menu(stack := []):
	var m = load("res://scripts/menu.gd").new()
	m.stack = stack
	root.add_child(m)
	for i in 3:
		await process_frame
	return m


func _board(m) -> Control:
	return m.screen.get_children().filter(func(c): return c.get_script() == load("res://scripts/ui/missions_board.gd"))[0]


func _claims(m) -> Array:
	return m.screen.find_children("Claim", "Button", true, false).filter(func(b): return not b.is_queued_for_deletion())


## Where the letters of a label are, on the screen.
func _line(l: Label) -> Rect2:
	var w := minf(l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.get_theme_font_size("font_size")).x, l.size.x)
	var h := l.get_theme_font_size("font_size") * 0.8
	var x := 0.0 if l.horizontal_alignment == HORIZONTAL_ALIGNMENT_LEFT else ((l.size.x - w) * (0.5 if l.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER else 1.0))
	return Rect2(l.global_position + Vector2(x, (l.size.y - h) * 0.5), Vector2(w, h))


## Every label of `ls` is inside the safe width and the height, big enough, translated, and no two lines touch.
func _bad_lines(ls: Array, h: int) -> String:
	var bad := ""
	for i in ls.size():
		var a := _line(ls[i])
		if a.position.x < 8.0 or a.end.x > 712.0 or a.end.y > h - 8.0 or ls[i].get_theme_font_size("font_size") < 17 or "MISSION" in ls[i].text:
			bad += " [%s] out, tiny or untranslated" % ls[i].text
		for k in range(i + 1, ls.size()):
			if a.intersects(_line(ls[k])):
				bad += " [%s] over [%s]" % [ls[i].text, ls[k].text]
	return bad


func _run() -> void:
	await process_frame
	M = load("res://scripts/modes/missions.gd")
	save = root.get_node("Save")
	settings = root.get_node("Settings")
	M.forced_now = _at("2026-12-23T18:40:00")
	settings.values["reduce_motion"] = "off"
	root.size = Vector2i(720, 1280)
	await _title()
	await _sizes()
	await _collect()
	await _midnight()
	await _first_steps()
	await _calm()
	M.forced_now = -1
	save.reset_progress()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _title() -> void:
	for look in ["day", "night"]:
		_fill(1, 2)
		save.stats["seq_best"] = 6
		save.stats["matches"] = 1000
		settings.values.night_mode = look == "night"
		var m = load("res://scripts/menu.gd").new()
		root.add_child(m)
		await _until(func():
			var a: Button = m.screen.find_child("Missions", true, false) as Button
			var b: Button = m.screen.find_child("FirstSteps", true, false) as Button
			return a != null and b != null and a.scale.is_equal_approx(Vector2.ONE) and b.scale.is_equal_approx(Vector2.ONE))
		var missions_btn: Button = m.screen.find_child("Missions", true, false) as Button
		var first_btn: Button = m.screen.find_child("FirstSteps", true, false) as Button
		check(missions_btn != null and first_btn != null, "look %s: both mission ribbons are on the title" % look)
		check(int(missions_btn.tag.get_meta("missions_tag")) == 3, "look %s: the Missions tag counts only the day and the week" % look)
		check(int(first_btn.tag.get_meta("missions_tag")) == 2, "look %s: the First steps tag counts only its own rewards" % look)
		for b in [missions_btn, first_btn]:
			var btn: Button = b as Button
			check(btn.size.x >= 88.0 and btn.size.y >= 88.0, "look %s: room for a finger on %s" % [look, btn.name])
			check(btn.position.y >= 236.0 and btn.position.x + btn.size.x <= 721.0, "look %s: %s is under the gold, inside the screen" % [look, btn.name])
		await _opens(m, missions_btn, "missions", ["daily0", "daily1", "daily2", "weekly0", "weekly1", "weekly2", "weekly3", "weekly4", "weekly5", "weekly6", "weekly7"], "look %s missions" % look)
		await _opens(m, m.screen.find_child("FirstSteps", true, false) as Button, "first_steps", ["first0", "first1", "first2", "first3", "first4", "first5", "first6", "first7", "first8", "first9"], "look %s first steps" % look)
		m.free()
	settings.values.night_mode = false
	_fill(0, 0)
	var m2 = await _menu()
	var mission_ribbon: Button = m2.screen.find_child("Missions", true, false) as Button
	var first_ribbon: Button = m2.screen.find_child("FirstSteps", true, false) as Button
	var quiet: bool = mission_ribbon != null and first_ribbon != null and mission_ribbon.tag == null and first_ribbon.tag == null
	check(quiet, "nothing to collect: no tag on either ribbon")
	m2.free()

## Taps a title ribbon twice: its own screen opens once, with the rows of that board; Back returns to the title.
func _opens(m, b: Button, target: String, want: Array, what: String) -> void:
	if b == null:
		check(false, "%s: the ribbon is not on the title" % what)
		return
	b.pressed.emit()
	b.pressed.emit()
	check(m.stack == [target], "%s: a double tap opens the board once" % what)
	await _until(func(): return _has_board(m) and not m.has_node("Sweep"))
	var board: Control = _board(m) if _has_board(m) else null
	check(board != null and not m.has_node("Sweep"), "%s: the cloth passes and the board stays" % what)
	var rows_ok: bool = board != null and board.rows.size() == want.size() and board.find_child("Tab_first", true, false) == null and board.find_child("Tab_period", true, false) == null
	if board != null:
		for k in want:
			var key: String = String(k)
			if not board.rows.has(key):
				rows_ok = false
	check(rows_ok, "%s: its own rows are on the board, and no plaques" % what)
	m.back()
	await _until(func():
		return m.stack.is_empty() and m.screen.find_child("Missions", true, false) != null and m.screen.find_child("FirstSteps", true, false) != null and not m.has_node("Sweep"))
	var back_ok: bool = m.stack.is_empty() and m.screen.find_child("Missions", true, false) != null and m.screen.find_child("FirstSteps", true, false) != null and not m.has_node("Sweep")
	check(back_ok, "%s: Back returns to the title" % what)


func _sizes() -> void:
	for day in ["2026-12-23T18:40:00", "2026-12-28T00:00:10", "2027-01-05T09:00:00"]:
		var moment: String = String(day)
		M.forced_now = _at(moment)
		for dark in [false, true]:
			settings.values.night_mode = bool(dark)
			for v in [[1280, "pt_BR", 0], [1280, "en", 2], [1600, "pt_BR", 2], [1280, "pt_BR", 2]]:
				var height: int = int(v[0])
				var lang: String = String(v[1])
				var text_size: int = int(v[2])
				_fill(1, 2)
				save.stats["seq_best"] = 6
				save.stats["matches"] = 1000
				root.size = Vector2i(720, height)
				root.get_node("Locale").apply(lang)
				settings.values["text_size"] = text_size
				for screen in ["missions", "first_steps"]:
					var screen_name: String = String(screen)
					var m = await _menu([screen_name])
					await _until(func(): return _has_board(m))
					m._show(m._build(screen_name), false)
					await process_frame
					await process_frame
					var what: String = "%s %s %s night=%s" % [moment.left(10), screen_name, v, str(dark)]
					var ls: Array = m.screen.find_children("*", "Label", true, false)
					var bad: String = _bad_lines(ls, height)
					check(ls.size() > 30 and bad == "", "%s: every line is whole and clear%s" % [what, bad])
					if screen_name == "missions":
						check(_claims(m).size() == 3 and _board(m).rows.size() == 11, "%s: eleven missions, three to collect" % what)
					else:
						check(_claims(m).size() == 2 and _board(m).rows.size() == 10, "%s: ten first steps, two to collect" % what)
					m.free()
	M.forced_now = _at("2026-12-23T18:40:00")
	settings.values.night_mode = false
	settings.values["text_size"] = 0
	root.size = Vector2i(720, 1280)
	root.get_node("Locale").apply("pt_BR")


func _collect() -> void:
	_fill(1, 2)
	var m = await _menu(["missions"])
	await _until(func(): return _board_ready(m))
	var due: int = M.list("daily")[0].reward + M.list("weekly")[0].reward + M.list("weekly")[1].reward
	var before: int = save.coins
	for b in _claims(m):
		b.pressed.emit()
		b.pressed.emit()                   # two fingers, one reward
	check(save.coins == before + due and M.claimable() == 0, "each reward is paid once (%d)" % due)
	await _until(func(): return _board(m).coin_lbl.text == StoneUi.group(save.coins) and _claims(m).is_empty() and _board(m).fx.get_child_count() == 0)
	check(_board(m).coin_lbl.text == StoneUi.group(save.coins), "the purse ends on the real gold (%s)" % _board(m).coin_lbl.text)
	check(_claims(m).is_empty() and _board(m).fx.get_child_count() == 0, "no button and no coin is left behind")
	before = save.coins                    # achievements may have paid their own gold
	m._show(m._build("missions"), false)
	await process_frame
	check(_claims(m).is_empty() and save.coins == before, "reopened: still paid")
	# leaving in the middle of the coins
	_fill(1, 0)
	m._show(m._build("missions"), false)
	await process_frame
	before = save.coins
	var r: int = M.list("daily")[0].reward
	_claims(m)[0].pressed.emit()
	m.back()
	await _until(func(): return m.stack.is_empty() and m.screen.find_child("Missions", true, false) != null and not m.has_node("Sweep"))
	check(save.coins == before + r and m.stack.is_empty(), "Back during the coins: the gold is already in the save")
	m.free()


func _midnight() -> void:
	M.forced_now = _at("2026-12-23T23:59:58")
	_fill(1, 0)
	var r: int = M.list("daily")[0].reward
	var before: int = save.coins
	var m = await _menu(["missions"])
	var old: String = M.text(M.list("daily")[0]) + M.text(M.list("daily")[1])
	M.forced_now = _at("2026-12-24T00:00:01")
	_claims(m)[0].pressed.emit()
	check(save.coins == before, "a tap in the first second of the day collects nothing of the new one")
	_board(m)._tick()
	await process_frame
	check(save.coins == before + r, "midnight pays what was finished (%d)" % r)
	check(_claims(m).is_empty() and M.text(M.list("daily")[0]) + M.text(M.list("daily")[1]) != old, "and the new missions are on the board")
	_board(m)._tick()
	check(save.coins == before + r, "only once")
	m.free()
	M.forced_now = _at("2026-12-26T23:59:00")
	_fill(0, 1)
	r = M.list("weekly")[0].reward
	before = save.coins
	m = await _menu()
	M.forced_now = _at("2026-12-27T00:00:10")
	m.open("missions")
	await _until(func(): return _has_board(m) and not m.has_node("Sweep"))
	check(save.coins == before + r, "Sunday arrives with the title open: the board pays the week that ended")
	m.free()


func _first_steps() -> void:
	M.forced_now = _at("2026-12-23T18:40:00")
	save.reset_progress()
	var m = await _menu()
	await _until(func(): return m.screen.find_child("FirstSteps", true, false) != null)
	var ribbon: Button = m.screen.find_child("FirstSteps", true, false) as Button
	check(ribbon != null and ribbon.tag == null, "a new profile: the first steps ribbon is there, with nothing to collect")
	ribbon.pressed.emit()
	await _until(func(): return _has_board(m) and not m.has_node("Sweep"))
	check(m.stack == ["first_steps"] and _has_board(m), "the first steps ribbon opens its own screen")
	var b: Control = _board(m)
	var ten: bool = b != null and b.rows.size() == 10
	for i in 10:
		if b == null or not b.rows.has("first%d" % i):
			ten = false
	var alone: bool = ten and b != null and not b.rows.has("daily0") and not b.rows.has("weekly7") and b.find_child("Tab_first", true, false) == null and b.find_child("Tab_period", true, false) == null
	check(alone, "the first steps screen has the ten first steps alone, with no plaques")
	m.back()
	await _until(func(): return m.stack.is_empty() and m.screen.find_child("FirstSteps", true, false) != null and not m.has_node("Sweep"))
	m.open("missions")
	await _until(func(): return _has_board(m) and not m.has_node("Sweep"))
	b = _board(m)
	var period_ok: bool = b != null and b.rows.size() == 11 and b.rows.has("daily0") and b.rows.has("weekly7") and not b.rows.has("first0") and b.find_child("Tab_first", true, false) == null and b.find_child("Tab_period", true, false) == null
	check(period_ok, "the missions screen has the day and the week alone, with no plaques")
	m.free()
	save.reset_progress()
	var ids: Array = []
	for step in M.FIRST_STEPS:
		var step_dict: Dictionary = step
		var sid: String = String(step_dict.get("id", ""))
		ids.append(sid)
	save.missions["first"] = {"c": ids}
	m = await _menu()
	await _until(func(): return m.screen.find_child("Missions", true, false) != null and m.screen.find_child("FirstSteps", true, false) == null)
	check(not M.first_open(), "all ten steps collected: the first steps are closed")
	check(m.screen.find_child("FirstSteps", true, false) == null, "all ten steps collected: no first steps ribbon")
	check(m.screen.find_child("Missions", true, false) != null, "all ten steps collected: the Missions ribbon stays")
	m.free()
	save.reset_progress()
	save.stats["seq_best"] = 6
	save.stats["matches"] = 1000
	m = await _menu(["first_steps"])
	await _until(func(): return _has_board(m))
	m._show(m._build("first_steps"), false)
	await process_frame
	await process_frame
	check(_claims(m).size() == 2, "two finished steps: two claim buttons")
	var before: int = save.coins
	var btn: Button = _claims(m)[0] as Button
	btn.pressed.emit()
	btn.pressed.emit()
	check(save.coins == before + 1000 and M.claimable() == 1, "a finished step pays 1000 once even on a second press")
	m.free()
	root.size = Vector2i(720, 1280)
	settings.values["text_size"] = 0
	root.get_node("Locale").apply("pt_BR")


func _calm() -> void:
	settings.values["reduce_motion"] = "on"
	M.forced_now = _at("2026-12-23T18:40:00")
	_fill(1, 0)
	var m = await _menu()
	m.screen.find_child("Missions", true, false).pressed.emit()
	await process_frame
	check(not m.has_node("Sweep") and m.stack == ["missions"], "reduced motion: no cloth across the screen")
	_claims(m)[0].pressed.emit()
	await _until(func(): return _board(m).coin_lbl.text == StoneUi.group(save.coins) and _claims(m).is_empty())
	check(_board(m).coin_lbl.text == StoneUi.group(save.coins) and _claims(m).is_empty(), "reduced motion: the gold just counts")
	m.free()
	settings.values["reduce_motion"] = "off"
