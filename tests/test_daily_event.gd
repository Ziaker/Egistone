extends SceneTree
## The daily event (GDD §8.2): noon to noon of the local clock, the same event for everyone, the draw of its modifiers, a boss
## each Saturday; attempts, ads, stars, the suspended run and its closing; the screen, the pause and the results.
## Run: godot --headless --path . -s res://tests/test_daily_event.gd -- --fresh

const NOON := 12 * 3600

var E                                      # by path: they need the autoloads
var Book
var Mods
var save
var passes := 0
var fails := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(400.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


## Skips the boss opening cutscene and drives it to its end.
func _cutscene(g) -> void:
	if g.boss_scene == null:
		return
	g.boss_scene.skip()
	var n := 0
	while g.boss_scene != null and n < 600:
		g.boss_scene._process(1.0 / 60.0)
		n += 1


func _at(y: int, m: int, d: int, h := 0, mi := 0, s := 0) -> int:
	return int(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": d, "hour": h, "minute": mi, "second": s}))


func _run() -> void:
	await process_frame
	E = load("res://scripts/modes/daily_event.gd")
	Book = load("res://scripts/modes/daily_book.gd")
	Mods = load("res://scripts/modes/modifiers.gd")
	save = root.get_node("Save")
	root.get_node("Locale").apply("pt_BR")
	root.get_node("Settings").values["reduce_motion"] = "off"
	_window()
	_draw()
	_no_repeat_long()
	_texts()
	_attempts()
	_stars()
	_streak()
	await _resume()
	await _closing()
	_clock_moves()
	await _announced()
	await _run_stars()
	await _fight()
	await _routes()
	await _screens()
	_same_rows()
	_same_dice()
	await _noon_edges()
	await _taps()
	await _toast_time()
	_lines_kept()
	_fight_pause()
	_fight_papers()
	E.forced_now = -1
	save.reset_progress()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


# ---------------- the calendar ----------------

func _window() -> void:
	var a: Dictionary = E.event_at(_at(2026, 12, 22, 11, 59, 59))
	var b: Dictionary = E.event_at(_at(2026, 12, 22, 12, 0, 0))
	check(a.id == 20261221 and b.id == 20261222, "11:59:59 is still yesterday's event, 12:00:00 opens today's (%d, %d)" % [a.id, b.id])
	check(b.opens == _at(2026, 12, 22, 12) and b.closes == _at(2026, 12, 23, 12) and a.closes == b.opens, "it lasts 24 h and there is always one open")
	check(E.event_at(_at(2027, 1, 1, 3)).id == 20261231 and E.event_at(_at(2028, 2, 29, 12)).id == 20280229, "year's end and leap day")
	check(E.is_open(20261222, _at(2026, 12, 23, 11, 59)) and not E.is_open(20261222, _at(2026, 12, 23, 12)), "is_open follows the same edges")
	check(E.for_id(20261222) == b, "an event is found again by its id")
	check(b.seed == b.id, "the seed is the date, so the streak and the board know the day")
	# the whole event says the same at any second of it
	var same := true
	for h in range(0, 24, 3):
		same = same and E.event_at(int(b.opens) + h * 3600 + 7) == b
	check(same, "the same event from its first to its last hour")
	# "same for everyone": nothing remembered may change the answer
	var before: Array = []
	for i in 40:
		before.append(E._event(20800 + i))
	E._mods_cache.clear()
	var after: Array = []
	for i in range(39, -1, -1):
		after.push_front(E._event(20800 + i))
	check(before == after, "the draw does not depend on the order the days are asked in")


func _draw() -> void:
	var count := {1: 0, 2: 0, 3: 0}
	var gods := {}
	var seen := {}
	var saturdays_ok := true
	var no_repeat := true
	var blocked := 0
	var empty := 0
	var points_ok := true
	var prev := []
	var day0 := int(_at(2026, 12, 1) / 86400)
	for i in 400:
		var ev: Dictionary = E._event(day0 + i)
		var sat: bool = Time.get_datetime_dict_from_unix_time(int(ev.opens)).weekday == Time.WEEKDAY_SATURDAY
		saturdays_ok = saturdays_ok and (String(ev.boss) != "") == sat
		if sat:
			points_ok = points_ok and ev.points == [6000, 7000, 8000][ev.mods.size() - 1] and ev.boss != ev.god and ev.par == 30.0 + ev.points * 0.03
		for m in ev.mods:
			no_repeat = no_repeat and not (m in prev)
			seen[m] = int(seen.get(m, 0)) + 1
		if not Mods.can_join(ev.mods, sat):
			blocked += 1
		if ev.mods.is_empty() or ev.mods.size() > 3:
			empty += 1
		gods[ev.god] = int(gods.get(ev.god, 0)) + 1
		prev = ev.mods
	check(saturdays_ok, "400 days: a boss each Saturday and only then")
	check(points_ok, "the fight asks 6,000 / 7,000 / 8,000 points with 1 / 2 / 3 modifiers, against the other god")
	check(no_repeat, "no modifier of the event before")
	check(blocked == 0 and empty == 0, "no blocked set, always 1 to 3 modifiers")
	check(seen.size() == Mods.IDS.size(), "every modifier shows up (%s)" % [seen])
	var active: Array = root.get_node("Data").ACTIVE_GOD_IDS
	check(gods.size() == active.size() and gods.keys().all(func(g): return gods[g] > 400 / active.size() / 2), "every active god has its days (%s)" % [gods])
	var r := RandomNumberGenerator.new()
	r.seed = 5
	for i in 20000:
		count[E.wanted(r)] += 1
	check(absf(count[1] / 200.0 - 60.0) < 1.5 and absf(count[2] / 200.0 - 30.0) < 1.5 and absf(count[3] / 200.0 - 10.0) < 1.0, "odds 60 / 30 / 10 (%s of 20,000)" % [count])
	var real := {1: 0, 2: 0, 3: 0}
	for i in 1200:
		if not E.is_boss_day(day0 + i):
			real[E.mods_of(day0 + i).size()] += 1
	var n: float = (real[1] + real[2] + real[3]) / 100.0
	check(absf(real[1] / n - 60.0) < 7.0 and absf(real[2] / n - 30.0) < 7.0 and absf(real[3] / n - 10.0) < 5.0, "and the calendar keeps them (%s)" % [real])


func _no_repeat_long() -> void:
	var day0 := int(_at(2026, 12, 1) / 86400)
	var prev := []
	var bad := []
	var seen := {}
	for i in 520:
		var mods: Array = E.mods_of(day0 + i)
		for m in mods:
			if m in prev:
				bad.append([day0 + i, m])
			seen[int(m)] = int(seen.get(int(m), 0)) + 1
		if not Mods.can_join(mods, E.is_boss_day(day0 + i)):
			bad.append([day0 + i, "blocked"])
		prev = mods
	check(bad.is_empty(), "520 days: no modifier repeats on the next day and no blocked set (%s)" % [bad.slice(0, 4)])
	check(Mods.IDS.size() == 16 and 19 in Mods.IDS and seen.size() == Mods.IDS.size()
		and Mods.IDS.all(func(m): return int(seen.get(int(m), 0)) > 0),
		"520 days: every one of the 16 modifiers appears, 19 included (%s)" % [seen])
	check(not Mods.can_join([6, 19]) and not Mods.can_join([5, 12]) and not Mods.can_join([1, 5])
		and not Mods.can_join([13, 14]) and not Mods.can_join([8, 9]),
		"daily pairs: [6,19] and [5,12] never fall together, as the older forbidden pairs")


func _texts() -> void:
	check(E.span(5 * 3600 + 20 * 60) == "5 h 20 min" and E.span(3600) == "1 h" and E.span(1190) == "20 min" and E.span(3) == "1 min", "time left in whole minutes")
	check(E.stars_for_phase(3) == 0 and E.stars_for_phase(4) == 1 and E.stars_for_phase(7) == 1 and E.stars_for_phase(8) == 2 and E.stars_for_phase(15) == 3, "phases 4 / 8 / 12 give 1 / 2 / 3 stars")
	for lang in ["en", "pt_BR"]:
		root.get_node("Locale").apply(lang)
		var ok := true
		for m in Mods.IDS:
			for k in ["NAME", "DESC"]:
				var key := "MOD_%d_%s" % [m, k]
				ok = ok and String(TranslationServer.translate(key)) != key
		check(ok, "%s: the %d modifiers have a name and a rule" % [lang, Mods.IDS.size()])
	check(E.star_texts(E.event_at(_at(2026, 12, 22, 13))) == ["Fase 4", "Fase 8", "Fase 12"], "a normal day names the phases")
	check(E.star_texts(_boss_event())[0] == "Vencer" and String(E.star_texts(_boss_event())[2]).begins_with("Até "), "a boss day names the times (%s)" % [E.star_texts(_boss_event())])
	var glyphs: Script = load("res://scripts/ui/crayon_glyphs.gd")
	check(Mods.IDS.all(func(m): return glyphs.glyph(m).strokes.size() >= 2 and glyphs.KIND.has(m)), "each modifier has its own drawing")


func _boss_event() -> Dictionary:
	return E.event_at(_at(2026, 12, 26, 13))       # a Saturday


# ---------------- the book ----------------

func _attempts() -> void:
	save.reset_progress()
	var id := 20261222
	check(Book.left(id) == 3, "3 attempts per event")
	check(Book.spend(id) and Book.spend(id) and Book.spend(id) and Book.left(id) == 0, "each run spends one")
	check(not Book.spend(id) and int(Book.record(id).used) == 3, "without attempts nothing is spent")
	Book.add_attempt(id)
	Book.add_attempt(id)
	check(Book.left(id) == 2, "+1 for each ad")
	check(Book.left(20261223) == 3, "the next event starts with 3")
	save.load_data()
	check(Book.left(id) == 2, "attempts are on disk")
	for i in 12:
		Book.spend(20270101 + i)
	check(save.daily_events.size() == Book.KEEP and Book.left(20270112) == 2, "only the last events are kept")
	# a profile from before the event has no book and loses nothing
	var d: Dictionary = save.to_dict()
	d.erase("daily_events")
	d["best_daily"] = 777
	d["daily_streak"] = 4
	save.write_atomic(save.path, JSON.stringify(d))
	save._reset_fields()
	save.load_data()
	check(save.best_daily == 777 and save.daily_streak == 4 and Book.left(id) == 3, "an older profile keeps its daily record and streak")


func _stars() -> void:
	save.reset_progress()
	var ev := {"id": 20261222, "mods": [5, 10], "boss": ""}
	check(Book.award(ev, 0) == 0 and save.stat("daily_stars") == 0, "no star, nothing counted")
	check(Book.award(ev, 1) == 1 and save.stat("daily_star_1") == 1 and save.stat("mod_won_5") == 1 and save.stat("mod_won_10") == 1, "the first star wins the event with its modifiers")
	check(Book.award(ev, 1) == 0 and save.stat("daily_star_1") == 1, "the same star again counts once")
	check(Book.award(ev, 3) == 2 and save.stat("daily_star_2") == 1 and save.stat("daily_star_3") == 1 and save.stat("daily_stars") == 3 and save.stat("mod_won_5") == 1, "a better run adds only the missing ones")
	Book.award(ev, 2)
	check(Book.stars(20261222) == 3 and save.stat("daily_boss_wins") == 0, "the best number of stars stays")
	var fight := {"id": 20261226, "mods": [2], "boss": "anubis"}
	Book.award(fight, 1, 400.0)
	Book.award(fight, 3, 190.0)
	Book.award(fight, 2, 260.0)
	check(save.stat("daily_boss_wins") == 1 and Book.best_time(20261226) == 190.0 and save.stat("daily_star_1") == 2, "a fight is won once and keeps its best time")


func _streak() -> void:
	save.reset_progress()
	E.forced_now = _at(2026, 12, 22, 13)
	save.record_run(900, 2, "ra", 1, 20261221, true)
	check(save.daily_streak == 1 and Book.streak(E.current()) == 1, "yesterday's event keeps the streak alive today")
	Book.spend(20261222)
	save.record_run(1500, 2, "ra", 1, 20261222, true)
	check(save.daily_streak == 2 and Book.best(20261222) == 1500, "two events in a row, and the best score of this one")
	save.record_run(900, 2, "ra", 1, 20261222, true)
	check(save.daily_streak == 2 and Book.best(20261222) == 1500, "a second attempt of the same event changes neither")
	E.forced_now = _at(2026, 12, 24, 13)
	check(Book.streak(E.current()) == 0, "a missed event ends the streak on the screen")


# ---------------- the run ----------------

func _game(resume := {}):
	var g = load("res://scripts/game_3d.gd").new(String(E.current().god) if resume.is_empty() else String(resume.god), true, resume)
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	return g


func _resume() -> void:
	save.reset_progress()
	E.forced_now = _at(2026, 12, 22, 13)
	var ev: Dictionary = E.current()
	var g = _game()
	check(g.board_seed == ev.seed and g.event_mods == ev.mods and g.event_run.event == ev, "the run carries the event: seed and modifiers")
	check(Book.left(ev.id) == 2, "the attempt is spent when the run starts")
	check(int(Book.suspended(ev).get("event", {}).get("id", 0)) == ev.id, "and the run can be resumed from its first second")
	var first: Array = [g.board.next_row.duplicate(), root.get_node("Data").waves_dice()]
	g.free()
	g = _game()
	check([g.board.next_row, root.get_node("Data").waves_dice()] == first and Book.left(ev.id) == 1, "another attempt starts on the same board, with the same waves")
	g.skip_intro()
	g.score = 13000
	g.phase = 4
	root.get_node("Data").sand_count_for_phase(4)
	var dice: Array = root.get_node("Data").waves_dice()
	g._save_run()
	var d: Dictionary = save.load_run()
	g.free()
	root.get_node("Data").waves_dice(["1"])
	g = _game(d)
	check(Book.left(ev.id) == 1, "resuming is free")
	check(g.score == 13000 and g.event_run.event == ev and g.event_mods == ev.mods and root.get_node("Data").waves_dice() == dice, "the resumed run is the same event, with its waves where they were")
	g.free()
	# noon passes while it is played: it keeps its event
	E.forced_now = _at(2026, 12, 23, 13)
	g = _game(d)
	check(g.event_run.event.id == ev.id, "a run open at noon goes on with the event it started in")
	g.finalized = true
	g.free()


func _closing() -> void:
	save.reset_progress()
	E.forced_now = _at(2026, 12, 22, 13)
	var g = _game()
	g.score = 5000
	g.phase = 2
	g._save_run()
	g.finalized = true
	g.free()
	check(not Book.close_expired() and save.has_run(), "an open event keeps its suspended run")
	E.forced_now = _at(2026, 12, 23, 12)
	var coins: int = save.coins
	var menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await process_frame
	check(not save.has_run() and save.coins >= coins + int(floor(5000 / 150.0 + 4)) and save.stat("daily_played") == 1, "past noon the suspended run is closed and paid")
	check(menu.find_children("*", "Label", true, false).any(func(l): return l.text == menu.tr("EVENT_CLOSED_TOAST")), "and the menu says so")
	check(not Book.close_expired() and save.stat("daily_played") == 1, "only once")
	check(Book.best(20261222) == 5000, "its score is the best of its own event")
	menu.free()
	# a run saved by the old daily (no event in the file) is closed the same way; a free run never is
	save.save_run({"daily": true, "god": "ra", "score": 300, "phase": 1, "board_seed": 20261222, "saved_at": 1.0})
	check(Book.close_expired() and save.stat("daily_played") == 2, "a run of the old daily is closed and paid")
	save.save_run({"daily": false, "god": "ra", "score": 300, "phase": 1, "board_seed": 9, "saved_at": 1.0})
	check(not Book.close_expired() and save.has_run(), "a free run stays")
	save.clear_all_runs()


## The clock of the phone moves: a trip, a hand that sets it back, the end of the year.
func _clock_moves() -> void:
	save.reset_progress()
	E.forced_now = _at(2026, 12, 31, 13)
	var g = _game()
	g.score = 4000
	g.phase = 2
	g._save_run()
	g.finalized = true
	g.free()
	check(int(E.current().id) == 20261231 and Book.left(20261231) == 2, "31 December at 13:00 is its own event")
	E.forced_now = _at(2026, 12, 31, 10)      # three hours to the west: the event of the 30th is open again
	check(int(E.current().id) == 20261230 and not Book.close_expired() and save.has_run(), "the clock goes back over noon: the run is not thrown away")
	check(not Book.is_expired(save.load_run()), "and it can be resumed")
	check(Book.left(20261231) == 2 and Book.left(20261230) == 3, "each event keeps its own attempts")
	g = _game(save.load_run())
	check(int(g.event_run.event.id) == 20261231 and Book.left(20261231) == 2, "resumed under the older clock it is still the event of the 31st, for free")
	g._finalize_run()
	check(save.daily_last_day == 20261231, "and it counts for the 31st")
	g.free()
	E.forced_now = _at(2027, 1, 1, 11, 59)
	check(int(E.current().id) == 20261231 and Book.left(20261231) == 2, "back to the right time: the same attempts, up to noon of the first of January")
	E.forced_now = _at(2027, 1, 1, 12)
	check(int(E.current().id) == 20270101 and Book.left(20270101) == 3, "then the event of the new year opens")
	save.record_run(900, 2, "ra", 1, 20270101, true)
	check(save.daily_streak == 2, "the streak goes over the end of the year")


## The rules of the day are said at the start, one paper each, whole, and gone by the first move.
func _announced() -> void:
	save.reset_progress()
	var day := int(_at(2026, 12, 20) / 86400)
	while E.mods_of(day).size() != 3 or E.is_boss_day(day):
		day += 1
	E.forced_now = day * 86400 + NOON + 60
	for size in [0, 2]:
		root.get_node("Settings").values["text_size"] = size
		var g = _game()
		g.skip_intro()
		var said: Array = g.callouts.get_children().filter(func(c): return c.has_meta("event_rule"))
		check(said.map(func(c): return c.get_meta("event_rule")) == E.current().mods, "text %d: the start says the three rules" % size)
		check(said.all(func(c): return c.find_children("*", "Label", true, false).size() == 2), "text %d: each with its line, not only its name" % size)
		var end := 0.0
		var apart := true
		for q in said:
			apart = apart and q.position.y + 28.0 >= end
			end = q.position.y + q.size.y - 28.0
			for l in q.find_children("*", "Label", true, false):
				apart = apart and l.position.y >= 20.0 and l.position.y + l.size.y <= q.size.y - 20.0
		var numbers: float = root.get_visible_rect().size.y * 0.5 - 110.0 - g.layout_y
		check(apart and end <= numbers and said[0].position.y + 28.0 >= 170.0, "text %d: one under the other, each text on its paper, between the portrait and the numbers of the start (%d of %d)" % [size, end, numbers])
		var t := 0.0
		while t < 9.0 and g.callouts.get_children().any(func(c): return c.has_meta("event_rule")):
			await _wait(0.2)
			t += 0.2
		check(g.callouts.get_children().filter(func(c): return c.has_meta("event_rule")).is_empty(), "text %d: and leave before the first move" % size)
		g.finalized = true
		g.free()
	root.get_node("Settings").values["text_size"] = 0


func _run_stars() -> void:
	save.reset_progress()
	E.forced_now = _at(2026, 12, 22, 13)
	var ev: Dictionary = E.current()
	var g = _game()
	g.skip_intro()
	var hold: float = g.PHASE_HOLD
	g.score = root.get_node("Data").phase_start_points(3)
	g._check_phase()
	check(Book.stars(ev.id) == 0 and is_equal_approx(g.phase_hold, hold), "phase 3: no star")
	g.score = root.get_node("Data").phase_start_points(4)
	g._check_phase()
	check(Book.stars(ev.id) == 1 and save.stat("daily_star_1") == 1 and not g.game_over, "phase 4 pays the first star at once and the run goes on")
	check(g.phase_hold > hold, "the choice of the phase waits for the ribbon")
	var ribbons := func(): return g.callouts.get_children().filter(func(c): return c.has_meta("event_star") and not c.is_queued_for_deletion())
	g.event_run._process(0.0)
	check(ribbons.call().is_empty(), "the ribbon lets the phase banner be read first")
	g.paused = true
	g.phase_hold = 0.5
	g.event_run._process(0.0)
	check(ribbons.call().is_empty(), "and waits while the game is paused")
	g.paused = false
	g.event_run._process(0.0)
	check(ribbons.call().size() == 1 and ribbons.call()[0].get_meta("event_star") == 1, "the ribbon of the first star")
	g._save_run()
	g.phase_hold = 0.0
	g.relic_offers_pending = 0
	# the pause names the rules of the day
	g._toggle_pause()
	var layer: Control = g.pause_layer
	layer.finish()
	var said := " ".join(layer.lines.filter(func(l): return String(l.key).begins_with("rule")).map(func(l): return l.text))
	check(ev.mods.all(func(m): return said.contains(g.tr("MOD_%d_NAME" % m)) and said.contains(g.tr("MOD_%d_DESC" % m))), "the pause lists the modifiers")
	var again: Button = layer.buttons["restart"]
	check(again.text == g.tr("EVENT_PAUSE_RESTART") % 2 and not again.disabled, "Restart says how many attempts are left")
	Book.spend(ev.id)
	Book.spend(ev.id)
	g._toggle_pause()
	g._toggle_pause()
	layer = g.pause_layer
	layer.finish()
	again = layer.buttons["restart"]
	check(again.text == g.tr("EVENT_PAUSE_RESTART") % 0 and again.disabled, "and it is off without attempts")
	g._toggle_pause()
	# the end: stars of the event, and an ad instead of a fourth run
	g._finalize_run()
	g.game_over = true
	g._show_results()
	await _wait(0.1)
	var row: Array = g.results.get_children().filter(func(c): return c.has_meta("event_star_row"))
	check(row.size() == 3 and row.map(func(c): return c.get_meta("event_star_row")) == [true, false, false], "the results show the stars of the event")
	check(_buttons(g.results) == [g.tr("EVENT_AD"), g.tr("OVER_MENU")], "no attempts: one ad gives another (%s)" % [_buttons(g.results)])
	Book.add_attempt(ev.id)
	g._show_results()
	await process_frame
	check(_buttons(g.results)[0] == "Tentar de novo (1)", "with attempts the button says how many")
	E.forced_now = _at(2026, 12, 23, 12, 1)
	g._show_results()
	await process_frame
	check(_buttons(g.results)[0] == g.tr("EVENT_NEW"), "past noon it leads to the new event")
	g.free()
	# a normal event is not a boss day: the free god must not be given by the fight's level
	save.reset_progress()
	save.record_run(6000, 3, "ra", 1, int(_boss_event().id), true)
	check(save.best_level <= 1 and not save.is_god_unlocked("anubis") and not save.is_god_unlocked("set"), "the board level of the fight unlocks no god")


func _buttons(n: Node) -> Array:
	return n.find_children("*", "Button", true, false).filter(func(b): return not b.is_queued_for_deletion()).map(func(b): return b.text)


func _fight() -> void:
	save.reset_progress()
	E.forced_now = _at(2026, 12, 26, 13)
	var ev: Dictionary = E.current()
	var g = _game()
	check(g.boss != null and g.boss.id == ev.boss and g.boss.target == ev.points and g._goal_target() == ev.points, "Saturday: the run is the fight, %d points against %s" % [ev.points, ev.boss])
	check(g.board.types == 6, "with all six symbols")
	g.skip_intro()
	_cutscene(g)
	g.score = 1234
	g._save_run()
	check(not FileAccess.file_exists(save.stage_run_path()) and Book.suspended(ev).get("stage", "x") == "", "it is suspended in the slot of the event, not of the Journey")
	var d: Dictionary = save.load_run()
	g.finalized = true
	g.free()
	g = _game(d)
	g.skip_intro()
	check(g.boss_scene == null, "a resumed fight opens without the cutscene")
	check(g.boss != null and g.score == 1234 and Book.left(ev.id) == 2, "and comes back as the same fight")
	g.score = int(ev.points)
	g.boss.win_time = float(ev.par) + 5.0
	g._stage_won()
	await _wait(0.1)
	check(Book.stars(ev.id) == 2 and save.stat("daily_boss_wins") == 1 and Book.best_time(ev.id) == float(ev.par) + 5.0, "over the par time: 2 stars")
	check(save.journey.is_empty() and save.stat("daily_played") == 1 and save.coins > 0 and not save.has_run(), "paid as a daily run, never as a Journey stage")
	check(_buttons(g.results)[0] == "Tentar de novo (2)", "the poster offers the attempts left (%s)" % [_buttons(g.results)])
	g._close_results()
	g.free()
	g = _game()
	g.skip_intro()
	_cutscene(g)
	g.score = 2000
	g._stage_lost()
	await _wait(0.1)
	check(Book.stars(ev.id) == 2 and not (g.tr("OVER_CONTINUE_AD") in _buttons(g.results)), "a lost fight keeps the stars and offers no continue")
	g.free()


func _routes() -> void:
	save.reset_progress()
	E.forced_now = _at(2026, 12, 22, 13)
	var ev: Dictionary = E.current()
	var m = load("res://scripts/main.gd").new()
	root.add_child(m)
	await _wait(0.2)
	for n in m.get_children():
		if n != m.current and n is Control:
			n.queue_free()
	for i in 3:
		Book.spend(ev.id)
	m.current = null
	root.get_node("Save").tutorial_done = true   # a new player gets the first lesson before anything else
	m.start_game("ra", true)
	await _wait(0.1)
	check(m.current != null and m.current.get("stack") == ["event"], "without attempts the run does not start: the screen of the event")
	var stale := {"daily": true, "god": "ra", "event": {"id": 20261220}, "score": 10, "phase": 1}
	m.current.free()
	m.current = null
	m.continue_game(stale)
	await _wait(0.1)
	check(m.current != null and m.current.get("stack") == ["event"], "a run of a closed event cannot be resumed")
	m.free()
	await process_frame


# ---------------- the screen ----------------

func _line(l: Label, space: Control) -> Rect2:
	var fs := l.get_theme_font_size("font_size")
	var f := l.get_theme_font("font")
	var w := l.size.x if l.autowrap_mode != TextServer.AUTOWRAP_OFF else f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var x: float = [0.0, (l.size.x - w) * 0.5, l.size.x - w, 0.0][l.horizontal_alignment]
	var xf: Transform2D = space.get_global_transform().affine_inverse() * l.get_global_transform()
	return Rect2(xf * Vector2(x, l.size.y * 0.16), Vector2(w, l.size.y * 0.68))


func _screens() -> void:
	var settings = root.get_node("Settings")
	save.reset_progress()
	var worst := {"day": 0, "n": 0}
	var day0 := int(_at(2026, 12, 20) / 86400)
	for i in 60:                               # a normal day and a boss day with the longest list of rules
		if E._event(day0 + i).mods.size() > worst.n and not E.is_boss_day(day0 + i):
			worst = {"day": day0 + i, "n": E._event(day0 + i).mods.size()}
	var boss := day0
	while not E.is_boss_day(boss) or E.mods_of(boss).size() < 2:
		boss += 1
	for d in [worst.day, boss]:
		E.forced_now = int(d) * 86400 + NOON + 1111
		var id: int = E.current().id
		save.daily_last_day = id
		save.daily_streak = 12
		save.daily_events = {str(id): {"used": 1, "best": 123450, "time": 201.0, "stars": 2}}
		save.save_run({"daily": true, "god": E.current().god, "score": 123450, "phase": 12, "event": {"id": id}, "saved_at": 1.0})
		for h in [1280, 1600]:
			for lang in ["pt_BR", "en"]:
				for size in [0, 2]:
					settings.values["text_size"] = size
					root.get_node("Locale").apply(lang)
					root.size = Vector2i(720, h)
					await process_frame
					var menu = load("res://scripts/menu.gd").new()
					menu.stack = ["event"]
					root.add_child(menu)
					for i in 3:
						await process_frame
					var s = menu.screen.get_children().filter(func(c): return c.get_script() == load("res://scripts/ui/event_screen.gd"))[0]
					var what := "%s %d %s text %d" % ["boss" if String(E.current().boss) != "" else "day", h, lang, size]
					var bad := ""
					var ls: Array = s.page.find_children("*", "Label", true, false)
					for i in ls.size():
						var a := _line(ls[i], s.page)
						if a.position.x < 8.0 or a.end.x > 712.0 or ls[i].get_theme_font_size("font_size") < 18:
							bad += " [%s] out or tiny" % ls[i].text
						for k in range(i + 1, ls.size()):
							if a.intersects(_line(ls[k], s.page)):
								bad += " [%s] over [%s]" % [ls[i].text, ls[k].text]
					check(bad == "", "%s: every line is whole and clear%s" % [what, bad])
					var over: float = s.page.custom_minimum_size.y - s.scroll.size.y
					check(size == 2 and h == 1280 or over <= 0.5, "%s: all of it on one screen (%d px over)" % [what, over])
					check((over > 1.0) == (s.thumb != null), "%s: the scroll mark is there when something is hidden" % what)
					check(s.main_button.text == menu.tr("EVENT_RESUME") and s.second_button.text == menu.tr("EVENT_RESTART") % 2, "%s: resume first, another attempt below" % what)
					menu.free()
	# what the buttons are in each state
	settings.values["text_size"] = 0
	root.get_node("Locale").apply("pt_BR")
	root.size = Vector2i(720, 1280)
	save.reset_progress()
	E.forced_now = _at(2026, 12, 22, 13)
	var id2: int = E.current().id
	var menu2 = load("res://scripts/menu.gd").new()
	var played := []
	menu2.play_pressed.connect(func(g, d): played.append([g, d]))
	root.add_child(menu2)
	await process_frame
	menu2.open("event")
	var screen: Control = await _event_screen(menu2)
	check(screen.main_button.text == "Jogar" and screen.second_button == null, "with attempts: Play")
	screen.main_button.pressed.emit()
	check(played == [[E.current().god, true]], "which starts the run of the event's god")
	for i in 3:
		Book.spend(id2)
	menu2._show(menu2._build("event"), false)
	await process_frame
	screen = menu2.screen.get_children()[-1]
	check(screen.main_button.text == menu2.tr("EVENT_AD") and screen.second_button == null, "without attempts: the ad")
	check(screen.main_button.mouse_filter == Control.MOUSE_FILTER_STOP, "a screen redrawn in its place takes a tap at once")
	screen.main_button.pressed.emit()
	await _wait(2.4)
	screen = menu2.screen.get_children()[-1]
	check(Book.left(id2) == 1 and screen.main_button.text == "Jogar", "the ad gives one attempt and Play comes back")
	E.forced_now = _at(2026, 12, 23, 12)
	screen._tick()
	await process_frame
	screen = menu2.screen.get_children()[-1]
	check(int(screen.ev.id) == 20261223 and Book.left(20261223) == 3, "noon with the screen open: the new event takes its place")
	menu2.free()


# ---------------- the same for everyone ----------------

## Rows, coins, radiant blocks: only the number of the row decides, whatever the player did before.
func _same_rows() -> void:
	save.reset_progress()
	E.forced_now = _at(2026, 12, 22, 13)
	var lines := []
	var resumed := {}
	for k in 3:
		var g = _game(resumed if k == 2 else {})
		g.skip_intro()
		g.board.radiant_rate = 0.3
		g.board.running = true
		var line := []
		for i in 30:
			if k == 1:                      # another player: other luck spent, other blocks standing
				for j in 1 + i % 5:
					g.board.rng.randi()
				g.board.types = 6 if i > 14 else 5      # and the third phase at another row than the first player
				for r in 9:
					for c in g.board.COLS:
						g.board.grid[r][c] = null
				for c in g.board.COLS:             # the foot of the stack moved about
					g.board.grid[10 + (i + c) % 2][c].t = (c + i) % 5
			else:
				g.board.types = 6 if i > 7 else 5
				for r in 8:
					for c in g.board.COLS:
						g.board.grid[r][c] = null
			if k == 2 and i < 10:
				line.append(lines[0][i])      # this one comes back from the file at row 10
				continue
			if k == 0 and i == 10:
				resumed = JSON.parse_string(JSON.stringify(load("res://scripts/run_state.gd").serialize(g)))
			line.append([g.board.next_row.duplicate(), g.board.next_seeds.duplicate(), g.board.next_coin_col])
			g.board._shift_up()
			line[-1].append(g.board.grid[g.board.ROWS - 1].map(func(b): return b.sp))
		lines.append(line)
		g.finalized = true
		g.free()
	for i in 30:
		if i in range(7, 16):              # while only one of them has the lotus, the rows differ just where it stands
			for c in 6:
				if lines[0][i][0][c] == 5 or lines[1][i][0][c] == 5:
					lines[1][i][0][c] = lines[0][i][0][c]
	check(lines.all(func(l): return l.all(func(row): return range(4).all(func(c): return row[0][c] != row[0][c + 1] or row[0][c] != row[0][c + 2]))), "no row brings a line of its own")
	check(lines[0] == lines[1], "two players of the event get the same 30 rows, coins and radiant blocks")
	check(lines[0] == lines[2], "and so does a run that was closed and resumed")
	check(lines[0].any(func(l): return l[2] >= 0) and lines[0].any(func(l): return "radiant" in l[3]), "with coins and radiant blocks among them")
	var other := []
	E.forced_now = _at(2026, 12, 23, 13)
	var h = _game()
	h.skip_intro()
	for i in 30:
		other.append(h.board.next_row.duplicate())
		h.board._shift_up()
	check(other != lines[0].map(func(l): return l[0]), "another day brings other rows")
	h.finalized = true
	h.free()


## Waves, coins and curses: one die for each, saved with the run.
func _same_dice() -> void:
	var data = root.get_node("Data")
	data.waves_dice(["77"])
	var a := range(12).map(func(i): return data.sand_count_for_phase(9))
	data.waves_dice(["77"])
	var b := range(12).map(func(i):
		data.metal_count_for_phase(14)
		data.seal_count_for_phase(9)
		return data.sand_count_for_phase(9))
	check(a == b, "the n-th sand wave is the same whatever other waves came")
	E.forced_now = _at(2026, 12, 26, 13)
	var g = _game()
	g.skip_intro()
	g.rng_coins.randi()
	g.rng_curses.randi()
	var d: Dictionary = JSON.parse_string(JSON.stringify(load("res://scripts/run_state.gd").serialize(g)))
	var next := [g.rng_coins.randi(), g.rng_curses.randi()]
	g.finalized = true
	g.free()
	g = _game(d)
	g.skip_intro()
	check([g.rng_coins.randi(), g.rng_curses.randi()] == next, "coins and curses go on from where they were")
	g.finalized = true
	g.free()
	# against Ra: a player with nothing to steal gets another curse only in the turn of the falcon
	var fight = load("res://scripts/boss_fight.gd")
	var casts := []
	for rich in [true, false]:
		var fake := FakeFight.new()
		fake.rng_curses.seed = 5
		var f = fight.new()
		f.id = "ra"
		f.game = fake
		f.ra = FakeRa.new()
		f.ra.rich = rich
		var line := []
		for i in 60:
			line.append(f.next_curse())
			fake.boss_last_curse = line[-1]
		casts.append(line)
		f.ra.free()
		f.ra = null
		f.free()
		fake.free()
	var same := true
	var twice := false
	for i in 60:
		same = same and (casts[0][i] == casts[1][i] or casts[0][i] == "falcon")
		twice = twice or (i > 0 and (casts[0][i] == casts[0][i - 1] or casts[1][i] == casts[1][i - 1]))
	check(same and not twice and "falcon" in casts[0] and not ("falcon" in casts[1]), "the n-th curse of Ra is the same for everyone, and never twice in a row")


class FakeFight extends Node:
	var rng_curses := RandomNumberGenerator.new()
	var boss_last_curse := ""
	var boss_last_drawn := ""


class FakeRa extends Node3D:
	var rich := false
	func can_cast(c: String) -> bool:
		return rich or c != "falcon"


# ---------------- noon at the worst moment ----------------

## The screen of the event, once the menu has cut to it (the cut takes its time from the frames, which may be slow here).
func _event_screen(m: Node) -> Control:
	for i in 60:
		for n in m.screen.get_children():
			if n.get_script() != null and "closes_lbl" in n:
				return n
		await _wait(0.1)
	return null


func _noon_edges() -> void:
	save.reset_progress()
	save.tutorial_done = true
	var ads = root.get_node("Ads")
	E.forced_now = _at(2026, 12, 22, 23)
	var ev: Dictionary = E.current()
	# the run belongs to the event it was asked for, even when noon passes behind the loading picture
	var g = load("res://scripts/game_3d.gd").new(ev.god, true)
	g.event_id = int(ev.id)
	E.forced_now = _at(2026, 12, 23, 12, 1)
	root.add_child(g)
	check(int(g.event_run.event.id) == int(ev.id), "noon during the loading: the run is of the event that was asked for")
	# the buttons of the results were drawn before noon
	var out := []
	g.open_event.connect(func(): out.append("event"))
	g.play_again.connect(func(_g, _d): out.append("again"))
	g.event_run._again()
	E.forced_now = _at(2026, 12, 23, 11)
	g.event_run._again()
	check(out == ["event", "again"], "Try again after noon opens the new event instead of spending an attempt on it (%s)" % [out])
	# Restart in a pause that was open at noon
	g.skip_intro()
	g._toggle_pause()
	var layer: Control = g.pause_layer
	layer.finish()
	var b: Button = layer.buttons["restart"]
	E.forced_now = _at(2026, 12, 23, 12, 1)
	layer.take("restart")
	layer.finish()
	check(not g.finalized and b.disabled and b.text == g.tr("EVENT_PAUSE_RESTART") % 0 and out.size() == 2, "Restart after noon does not end the run")
	check(layer.said("note") == g.tr("EVENT_LEFT_NONE"), "and the line of the attempts says none left")
	g._toggle_pause()
	g.finalized = true
	g.free()
	# the ad of the screen
	E.forced_now = _at(2026, 12, 22, 13)
	save.reset_progress()
	var m = load("res://scripts/menu.gd").new()
	root.add_child(m)
	m.open("event")
	await _wait(0.4)
	for i in 3:
		Book.spend(int(ev.id))
	var scr: Control = await _event_screen(m)
	scr._watch_ad()
	m._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(m.stack == ["event"] and ads.busy, "Back does nothing under an ad")
	E.forced_now = _at(2026, 12, 23, 12, 1)
	scr._tick()
	check(is_instance_valid(scr) and not scr.is_queued_for_deletion(), "nor does noon change the screen under it")
	E.forced_now = _at(2026, 12, 22, 13)
	m.free()
	await _wait(2.4)
	check(Book.left(int(ev.id)) == 1, "the attempt of a watched ad is paid even if the menu is gone")
	# noon passes on the title: the screen opens on the new event, and the old run is closed there
	save.save_run({"daily": true, "god": "ra", "score": 900, "phase": 1, "board_seed": int(ev.id), "event": {"id": int(ev.id)}, "saved_at": 1.0, "counters": {}})
	m = load("res://scripts/menu.gd").new()
	root.add_child(m)
	await process_frame
	E.forced_now = _at(2026, 12, 23, 12, 1)
	m.open("event")
	await _event_screen(m)
	await process_frame
	check(not save.has_run() and m.find_children("*", "Label", true, false).any(func(l): return l.text == m.tr("EVENT_CLOSED_TOAST")), "noon on the title: the run is closed when the screen opens, and the menu says so")
	m.free()
	E.forced_now = _at(2026, 12, 22, 13)
	# a key on the button under the loading picture
	var mm = load("res://scripts/main.gd").new()
	var host := FakeHost.new()
	mm.transition_host = host
	save.save_run({"daily": true, "god": "ra", "score": 900, "phase": 1, "board_seed": int(ev.id), "event": {"id": int(ev.id)}, "saved_at": 1.0, "counters": {}})
	mm.start_game("ra", true)
	mm.start_stage("ra_1", "ra")
	check(save.has_run(), "a second Play during the loading does not close the run being loaded")
	mm.free()
	host.free()
	# noon with the screen open and a run saved: the toast is over the new screen
	save.save_run({"daily": true, "god": "ra", "score": 900, "phase": 1, "board_seed": int(ev.id), "event": {"id": int(ev.id)}, "saved_at": 1.0, "counters": {}})
	m = load("res://scripts/menu.gd").new()
	root.add_child(m)
	m.open("event")
	await _wait(0.4)
	m._ask_suspended(false, func(): pass)
	check(m.has_node("RunBox"), "the box asks about the saved run")
	E.forced_now = _at(2026, 12, 23, 12, 1)
	(await _event_screen(m))._tick()
	await process_frame
	var toast: Array = m.find_children("*", "Label", true, false).filter(func(l): return l.text == m.tr("EVENT_CLOSED_TOAST"))
	check(toast.size() == 1 and toast[0].get_parent().get_index() > m.screen.get_index() and not m.has_node("RunBox"), "noon: the box leaves and the notice is over the new screen")
	m.free()


class FakeHost extends CanvasLayer:
	var busy := true
	func is_busy() -> bool:
		return busy


class FakeMain extends Node:
	var transition_host: FakeHost


# ---------------- the finger ----------------

func _tap(at: Vector2) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		root.push_input(e, true)
		await _wait(0.03)


func _mid(b: Control) -> Vector2:
	return b.get_global_transform_with_canvas() * (b.size * 0.5)


func _taps() -> void:
	root.size = Vector2i(720, 1280)
	save.reset_progress()
	save.tutorial_done = true
	E.forced_now = _at(2026, 12, 22, 13)
	var old: int = E.current().id
	var noon := _at(2026, 12, 23, 12, 1)
	var played := []
	var resumed := []
	var m = load("res://scripts/menu.gd").new()
	m.play_pressed.connect(func(_g, _d): played.append(int(E.current().id)))
	m.continue_pressed.connect(func(_d): resumed.append(true))
	root.add_child(m)
	m.open("event")
	var s: Control = await _event_screen(m)
	# noon passes and Play is tapped before the 5 s tick
	E.forced_now = noon
	s.main_button.pressed.emit()
	var s2: Control = m.screen.get_children()[-1]
	check(played.is_empty() and int(s.ev.id) == old and int(s2.ev.id) == 20261223, "noon before the tap: Play shows the new event instead of starting it unseen")
	check(s2.main_button.modulate.a < 0.5, "and the new event comes in with its entrance")
	s2.main_button.pressed.emit()
	check(played == [20261223], "Play on the new screen starts it")
	# the same with the question of the saved run open
	E.forced_now = _at(2026, 12, 22, 13)
	save.save_run({"daily": false, "god": "ra", "saved_at": 1.0, "score": 900, "phase": 2})
	m._show(m._build("event"), false)
	s = m.screen.get_children()[-1]
	check(s.main_button.modulate.a == 1.0 and s.main_button.offset_transform_position == Vector2.ZERO, "a screen redrawn without entrance is in place at once")
	s.main_button.pressed.emit()
	var box: Control = m.get_node("RunBox")
	check(box.find_children("*", "Label", true, false).any(func(l): return m.tr("EVENT_LEFT") % 3 in l.text), "the question says how many attempts the event has")
	check(m.screen.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_DISABLED, "the keyboard stays in the question")
	E.forced_now = noon
	box.find_children("*", "Button", true, false)[1].pressed.emit()
	check(played.size() == 1 and int(m.screen.get_children()[-1].ev.id) == 20261223, "noon under the question: another run does not start the event nobody saw")
	m.free()
	# double taps: on the title with a run of the event saved, whose Continue comes in under the finger
	E.forced_now = _at(2026, 12, 22, 13)
	Book.spend(old)
	save.save_run({"daily": true, "god": "ra", "score": 900, "phase": 1, "board_seed": old, "event": {"id": old}, "saved_at": 1.0, "counters": {}})
	for gap in [0.02, 0.2]:
		m = load("res://scripts/menu.gd").new()
		m.continue_pressed.connect(func(_d): resumed.append(true))
		root.add_child(m)
		await _wait(0.5)
		var daily: Button = m.screen.find_child("Mode_DAILY", true, false) as Button
		var at: Vector2 = _mid(daily)
		await _tap(at)
		await _wait(gap)
		await _tap(at)
		s = await _event_screen(m)
		check(m.stack == ["event"] and resumed.is_empty(), "double tap on the title (%.2f s): the screen of the event opens once and nothing starts" % gap)
		if gap < 0.1:
			m.free()
	await _wait(1.0)
	m.back()
	await _wait(0.6)
	m.open("event")
	await _wait(0.05)
	m.open("gods")
	await _wait(0.12)
	check(m.wipe.visible and m.wipe.position.x < 0.0, "two buttons in a row: one sweep, of the last one")
	await _wait(0.6)
	check(m.stack == ["event", "gods"] and not m.wipe.visible, "and it ends on the screen of the last one")
	m.back()
	s = await _event_screen(m)
	await _wait(1.0)
	# double tap on a button that asks: the question stays; later the veil closes it
	at_second(s)
	var p := _mid(s.second_button)
	await _tap(p)
	await _wait(0.1)
	await _tap(p)
	await process_frame
	check(m.has_node("RunBox"), "double tap on Start another: the question stays")
	await _wait(0.45)
	await _tap(Vector2(20, 1260))
	await process_frame
	check(not m.has_node("RunBox") and m.screen.focus_behavior_recursive == Control.FOCUS_BEHAVIOR_INHERITED, "and a tap outside still closes it")
	# a finger is wider than the smaller buttons
	await _tap(p + Vector2(0, -42))
	await process_frame
	check(m.has_node("RunBox"), "a tap at the edge of the second button counts")
	m.get_node("RunBox").free()
	await _tap(Vector2(24, 65))
	await _wait(0.6)
	check(m.stack.is_empty(), "and one beside the round back button too")
	m.free()
	save.clear_run()


## With a run saved the screen says what the number of the second button counts, and that the points are of the saved run.
func at_second(s: Control) -> void:
	var said: Array = s.get_children().filter(func(c): return c is Label).map(func(l): return l.text)
	check(said.any(func(t): return t.begins_with("Partida guardada") and t.ends_with(s.tr("EVENT_LEFT") % 2)), "a saved run and the attempts left are both told (%s)" % [said])


# ---------------- time to read ----------------

func _toast_time() -> void:
	E.forced_now = _at(2026, 12, 23, 12, 1)
	save.save_run({"daily": true, "god": "ra", "score": 900, "phase": 1, "board_seed": 20261222, "event": {"id": 20261222}, "saved_at": 1.0, "counters": {}})
	var home := FakeMain.new()
	home.transition_host = FakeHost.new()
	home.add_child(home.transition_host)
	root.add_child(home)
	var m = load("res://scripts/menu.gd").new()
	home.add_child(m)
	var toast := func(): return m.find_children("*", "Label", true, false).filter(func(l): return l.text == m.tr("EVENT_CLOSED_TOAST"))
	await _wait(0.4)
	check(not save.has_run() and toast.call().is_empty(), "the notice of a closed run waits for the loading picture")
	home.transition_host.busy = false
	var t0 := Time.get_ticks_msec()
	while toast.call().is_empty() and Time.get_ticks_msec() - t0 < 5000:
		await process_frame
	t0 = Time.get_ticks_msec()
	while not toast.call().is_empty() and Time.get_ticks_msec() - t0 < 12000:
		await process_frame
	var secs := (Time.get_ticks_msec() - t0) / 1000.0
	var letters: int = m.tr("EVENT_CLOSED_TOAST").length()
	check(secs >= 0.4 + 0.05 * letters and secs < 10.0, "and stays long enough for its %d letters (%.1f s)" % [letters, secs])
	home.free()


# ---------------- the pause of the fight ----------------

func _fight_pause() -> void:
	save.reset_progress()
	E.forced_now = _at(2026, 12, 26, 13)
	var ev: Dictionary = E.current()
	for size in [0, 2]:
		save.reset_progress()
		root.get_node("Settings").values["text_size"] = size
		var g = _game()
		g.skip_intro()
		_cutscene(g)
		g.event_mods = [4, 9, 12]              # the longest list
		g.run_time = float(ev.par) - 5.0
		for late in [false, true]:
			if late:
				g.run_time = float(ev.par) + 5.0
			g._toggle_pause()
			var layer: Control = g.pause_layer
			layer.finish()
			check(layer.said("goal") == load("res://scripts/journey.gd").goal_text(g.stage) and E.star_texts(ev).all(func(t): return layer.info.stars.any(func(s): return s[0] == t)), "text %d: the pause of the fight says the goal and the three stars" % size)
			var dull: int = layer.info.stars.filter(func(s): return not bool(s[1])).size()
			check(dull == (1 if late else 0), "text %d: a star that time has taken is dull (%d)" % [size, dull])
			check(layer.said("note") == g.tr("EVENT_LEFT") % Book.left(ev.id), "text %d: and how many attempts Restart can use" % size)
			var ids: Array = ["resume", "restart", "powers", "settings", "quit"]
			var clear: bool = layer.pads[ids[-1]].end.y <= 1262.0
			for i in ids.size() - 1:
				clear = clear and layer.pads[ids[i]].end.y <= layer.pads[ids[i + 1]].position.y + 0.1
			var low := 0.0
			for l in layer.lines:
				if String(l.key) == "goal" or String(l.key) == "note" or String(l.key).begins_with("star") or String(l.key).begins_with("rule"):
					low = maxf(low, l.at.y + l.font.get_descent(l.px))
			check(clear and low <= layer.pads["resume"].position.y, "text %d: everything fits, nothing over the buttons (%.1f <= %.1f, last ends at %.1f)" % [size, low, layer.pads["resume"].position.y, layer.pads[ids[-1]].end.y])
			E.forced_now = _at(2026, 12, 27, 12)
			layer.take("restart")
			layer.finish()
			check(layer.buttons["restart"].disabled and layer.buttons["restart"].text == g.tr("EVENT_PAUSE_RESTART") % 0 and layer.said("note") == g.tr("EVENT_LEFT_NONE") and not layer.said("note") == g.tr("EVENT_LEFT") % Book.left(ev.id), "text %d: noon under the pause: Restart and the line under the title say the same" % size)
			E.forced_now = _at(2026, 12, 26, 13)
			g._toggle_pause()
		g.finalized = true
		g.free()
	root.get_node("Settings").values["text_size"] = 0


## Every three rules that can fall on the same day keep their lines at the start, in the large texts too.
func _lines_kept() -> void:
	save.reset_progress()
	E.forced_now = _at(2026, 12, 22, 13)
	var Mods = load("res://scripts/modes/modifiers.gd")
	for size in [1, 2]:
		root.get_node("Settings").values["text_size"] = size
		var g = _game()
		g.skip_intro()
		var lost := []
		var n := 0
		var ids_all: Array = Mods.IDS
		for ai in range(ids_all.size()):
			for bi in range(ai + 1, ids_all.size()):
				for ci in range(bi + 1, ids_all.size()):
					var trio := [int(ids_all[ai]), int(ids_all[bi]), int(ids_all[ci])]
					if not Mods.can_join(trio):
						continue
					n += 1
					g.event_mods = trio
					for q in g.callouts.get_children():
						if q.has_meta("event_rule"):
							q.free()
					g.event_run.announce_rules()
					if g.callouts.get_children().any(func(q): return q.has_meta("event_rule") and q.find_children("*", "Label", true, false).size() < 2):
						lost.append(trio)
		check(n > 300 and lost.is_empty(), "text %d: none of %d sets of three loses its lines %s" % [size, n, lost.slice(0, 4)])
		g.finalized = true
		g.free()
	root.get_node("Settings").values["text_size"] = 0


# ---------------- the fight in the papers ----------------

func _fight_papers() -> void:
	save.reset_progress()
	E.forced_now = _at(2026, 12, 26, 13)
	var ev: Dictionary = E.current()
	var run := {"daily": true, "god": ev.god, "score": 1500, "phase": 3, "board_seed": int(ev.id), "event": {"id": int(ev.id)}, "saved_at": 1.0,
		"relics": [], "counters": {"run_coins": 40}, "shop": {}}
	save.save_run(run)
	var m = load("res://scripts/menu.gd").new()
	root.add_child(m)
	m._ask_suspended(false, func(): pass)
	var said: String = " ".join(m.get_node("RunBox").find_children("*", "Label", true, false).map(func(l): return l.text)).to_lower()
	check("luta da semana" in said and "/ " in said and not ("fase" in said), "the saved fight is told by its points, not by a phase (%s)" % said.left(120))
	m.free()
	var gold: int = save.coins
	var purse: int = save.shop_coins
	save.close_suspended(false)
	check(save.shop_coins == purse and int(save.history[0].gold) == int(floor(1500 / 150.0 + 6)) + 40 and save.coins >= gold + 56, "a closed fight pays its coins in gold, like one played to the end (%d, %d, %s)" % [save.coins - gold, save.shop_coins - purse, save.history])
	check(save.best_level <= 1, "and its phase opens nothing")
	var book = load("res://scripts/ui/archive.gd").new()
	var line: Dictionary = book.run_line(save.history[-1])
	var line0: Dictionary = book.run_line(save.history[0])
	check("Luta da semana" in String(line.title) or "Luta da semana" in String(line0.title), "the history calls it by its name (%s)" % line.title)
	book.free()
	var g = _game()
	g.skip_intro()
	for i in 90:
		g.goal_ui._process(1.0 / 30.0)
	check(g.goal_ui.ribbon == null, "boss day: no goal ribbon over the rules")
	g.finalized = true
	g.free()
