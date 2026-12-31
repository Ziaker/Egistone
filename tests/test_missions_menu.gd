extends SceneTree
## The missions on the menu: the ribbon of the title and its tag, the change of screen, the board in every size and language,
## collecting a reward once, midnight with the board open, reduced motion.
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
	_fill(1, 2)
	for look in ["day", "night"]:
		var m = load("res://scripts/menu.gd").new()
		settings.values.night_mode = look == "night"
		root.add_child(m)
		await _until(func():
			var btn: Button = m.screen.find_child("Missions", true, false)
			return btn != null and btn.scale.is_equal_approx(Vector2.ONE))
		var b: Button = m.screen.find_child("Missions", true, false)
		check(b != null and int(b.tag.get_meta("missions_tag")) == 3, "look %s: the tag counts the rewards that wait" % look)
		check(b.size.x >= 88.0 and b.size.y >= 88.0, "look %s: room for a finger" % look)
		check(b.position.y >= 236.0 and b.position.x + b.size.x <= 721.0, "look %s: under the gold, inside the screen" % look)
		b.pressed.emit()
		b.pressed.emit()
		check(m.stack == ["missions"], "look %s: a double tap opens the board once" % look)
		await _until(func(): return _has_board(m) and not m.has_node("Sweep"))
		check(_board(m) != null and not m.has_node("Sweep"), "look %s: the cloth passes and the board stays" % look)
		m.back()
		await _until(func(): return m.stack.is_empty() and m.screen.find_child("Missions", true, false) != null and not m.has_node("Sweep"))
		check(m.stack.is_empty() and m.screen.find_child("Missions", true, false) != null and not m.has_node("Sweep"), "look %s: Back returns to the title" % look)
		m.free()
	_fill(0, 0)
	var m2 = await _menu()
	check(m2.screen.find_child("Missions", true, false).tag == null, "nothing to collect: no tag")
	m2.free()


func _sizes() -> void:
	for day in ["2026-12-23T18:40:00", "2026-12-28T00:00:10", "2027-01-05T09:00:00"]:
		M.forced_now = _at(day)
		for v in [[1280, "pt_BR", 0], [1280, "en", 2], [1600, "pt_BR", 2], [1280, "pt_BR", 2]]:
			_fill(1, 2)
			root.size = Vector2i(720, v[0])
			root.get_node("Locale").apply(v[1])
			settings.values["text_size"] = v[2]
			var m = await _menu(["missions"])
			await _until(func(): return _has_board(m))
			m._show(m._build("missions"), false)
			await process_frame
			await process_frame
			var what := "%s %s" % [day.left(10), v]
			var ls: Array = m.screen.find_children("*", "Label", true, false)
			var bad := _bad_lines(ls, int(v[0]))
			check(ls.size() > 30 and bad == "", "%s: every line is whole and clear%s" % [what, bad])
			check(_claims(m).size() == 3 and _board(m).rows.size() == 11, "%s: eleven missions, three to collect" % what)
			m.free()
	M.forced_now = _at("2026-12-23T18:40:00")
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
	var B = load("res://scripts/ui/missions_board.gd")
	M.forced_now = _at("2026-12-23T18:40:00")
	B.page = ""
	save.reset_progress()
	var m = await _menu(["missions"])
	await _until(func(): return _has_board(m))
	m._show(m._build("missions"), false)
	await process_frame
	await process_frame
	var b = _board(m)
	var ten := true
	for i in 10:
		if not b.rows.has("first%d" % i):
			ten = false
	check(ten and b.rows.size() == 10, "nothing finished: the board opens on the ten first steps")
	check(B.page == "first" and b.find_child("Tab_first", true, false) != null and b.find_child("Tab_period", true, false) != null,
		"nothing finished: the first and the period tabs are on the board")
	var tab_period = b.find_child("Tab_period", true, false)
	tab_period.pressed.emit()
	await process_frame
	await process_frame
	b = _board(m)
	check(B.page == "period" and b.rows.size() == 11 and b.rows.has("daily0") and b.rows.has("weekly7") and not b.rows.has("first0"),
		"Tab_period changes the rows to the day and the week")
	var tab_first = b.find_child("Tab_first", true, false)
	tab_first.pressed.emit()
	await process_frame
	await process_frame
	b = _board(m)
	check(B.page == "first" and b.rows.size() == 10 and b.rows.has("first0") and b.rows.has("first9") and not b.rows.has("daily0"),
		"Tab_first changes the rows back to the first steps")
	m.free()
	B.page = ""
	save.reset_progress()
	_fill(1, 0)
	m = await _menu(["missions"])
	await _until(func(): return _has_board(m))
	m._show(m._build("missions"), false)
	await process_frame
	await process_frame
	b = _board(m)
	check(B.page == "period" and b.rows.size() == 11 and b.rows.has("daily0") and b.rows.has("weekly7"),
		"an empty page with only a daily reward waiting opens on the period")
	m.free()
	for v in [[1280, "pt_BR", 0], [1280, "en", 2], [1600, "pt_BR", 2], [1280, "pt_BR", 2]]:
		B.page = ""
		save.reset_progress()
		root.size = Vector2i(720, int(v[0]))
		root.get_node("Locale").apply(v[1])
		settings.values["text_size"] = int(v[2])
		m = await _menu(["missions"])
		await _until(func(): return _has_board(m))
		m._show(m._build("missions"), false)
		await process_frame
		await process_frame
		var ls: Array = m.screen.find_children("*", "Label", true, false)
		var bad := _bad_lines(ls, int(v[0]))
		check(B.page == "first" and _board(m).rows.size() == 10 and ls.size() > 30 and bad == "",
			"first page %s: every line is whole and clear%s" % [str(v), bad])
		m.free()
	B.page = ""
	save.reset_progress()
	save.stats["seq_best"] = 6
	save.stats["matches"] = 1000
	m = await _menu(["missions"])
	await _until(func(): return _has_board(m))
	m._show(m._build("missions"), false)
	await process_frame
	await process_frame
	b = _board(m)
	check(_claims(m).size() == 2 and B.page == "first", "two finished steps: two claim buttons on the first page")
	var before: int = save.coins
	var btn = _claims(m)[0]
	btn.pressed.emit()
	btn.pressed.emit()
	check(save.coins == before + 1000 and M.claimable() == 1, "a finished step pays 1000 once even on a second press")
	m.free()
	B.page = ""
	save.reset_progress()
	var ids: Array = []
	for step in M.FIRST_STEPS:
		ids.append(String(step.id))
	save.missions["first"] = {"c": ids}
	m = await _menu(["missions"])
	await _until(func(): return _has_board(m))
	m._show(m._build("missions"), false)
	await process_frame
	await process_frame
	b = _board(m)
	check(b.find_child("Tab_first", true, false) == null and b.find_child("Tab_period", true, false) == null,
		"all ten steps claimed: no tab buttons")
	check(b.rows.size() == 11 and b.rows.has("daily0") and b.rows.has("weekly7") and not b.rows.has("first0"),
		"all ten steps claimed: the eleven day and week rows are shown")
	m.free()
	B.page = ""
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
