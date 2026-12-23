extends SceneTree
## Ascension (GDD §8.1): what opens each level, the faster rise with its floor, the extra gold, the level kept by the run and
## by the resume, the dial of the gods screen, pause and results; and the profile data of the Statistics (time, runs per mode,
## gold spent, the last 10 runs).
## Run: godot --headless --path . -s res://tests/test_ascension.gd -- --fresh

const RunState = preload("res://scripts/run_state.gd")

var passes := 0
var fails := 0
var save
var data
var settings


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(170.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _game(god := "ra", daily := false, resume := {}, stage := ""):
	var g = load("res://scripts/game_3d.gd").new(god, daily, resume, stage)
	g.probe_lock = true
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	return g


func _spr(g) -> float:
	return g.board.CELL / g.board.rise_speed


func _fresh() -> void:
	save.clear_all_runs()
	save._reset_fields()


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	data = root.get_node("Data")
	settings = root.get_node("Settings")
	settings.values["text_size"] = 0
	settings.values["reduce_motion"] = "off"
	root.get_node("Locale").apply("pt_BR")
	_unlock()
	_rise()
	_gold()
	_resume()
	await _dial()
	await _screens()
	_statistics()
	_stage_history()
	_old_profile()
	_fresh()
	save.save_data()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _unlock() -> void:
	_fresh()
	check([1, 2, 3, 4, 5, 6, 20].map(func(p): return data.ascension_unlocked(p)) == [0, 0, 1, 2, 3, 3, 3], "phases 3, 4, 5 open levels 1, 2, 3")
	check([1, 2, 3].map(func(n): return data.ascension_phase(n)) == [3, 4, 5], "each level names its phase")
	save.record_run(9000, 6, "ra", 3, 1, true)
	check(save.ascension_unlocked == 0, "the daily event opens nothing")
	save.record_run(9000, 3, "ra", 3, 1)
	check(save.ascension_unlocked == 1, "phase 3 in Endless opens level 1")
	save.record_run(100, 1, "ra", 1, 1)
	check(save.ascension_unlocked == 1, "a short run closes nothing")
	save.record_run(9000, 5, "anubis", 3, 1, false, {"asc": 1})
	check(save.ascension_unlocked == 3 and save.stat("ascension_1_phase") == 5 and save.stat("ascension_2_phase") == 0, "the best phase goes to the level of the run")


func _rise() -> void:
	_fresh()
	var g = _game()
	check(g.ascension == 0 and absf(_spr(g) - 14.0) < 0.01, "level 0: 14 s per row, as always")
	g.free()
	save.ascension_unlocked = 3
	for n in [1, 2, 3]:
		save.ascension = n
		g = _game("anubis")
		var ok: bool = absf(_spr(g) - 14.0 / (1.0 + 0.1 * n)) < 0.01
		g.phase = 8
		g._apply_rise()
		ok = ok and absf(_spr(g) - 2.5 / (1.0 + 0.1 * n)) < 0.01
		g.phase = 30
		g._apply_rise()
		check(ok and absf(_spr(g) - 1.3) < 0.01, "level %d: %d%% faster from the first row, never under 1.3 s" % [n, n * 10])
		g.free()
	g = _game("ra", true)
	check(g.ascension == 0 and absf(_spr(g) - 14.0) < 0.01, "daily event: no Ascension")
	g.free()
	g = _game("ra", false, {}, "ra_1")
	check(g.ascension == 0 and absf(_spr(g) - g.rise_spr_for_phase(g.phase)) < 0.01, "Journey: no Ascension")
	g.free()
	save.ascension_unlocked = 1
	g = _game()
	check(g.ascension == 1, "never above the open levels")
	g.free()


func _gold() -> void:
	check(data.ascension_gold(100, 0) == 100 and data.ascension_gold(100, 1) == 110 and data.ascension_gold(70, 3) == 91 and data.ascension_gold(9, 1) == 9, "gold: +10% per level, whole coins")
	for n in [0, 2]:
		_fresh()
		save.ascension_unlocked = 3
		save.ascension = n
		var g = _game()
		g.score = 14820
		g.phase = 6
		g.chain_gold = 6
		g.tile_gold = 6
		var had: int = save.coins
		g._finalize_run()
		var want: int = 122 if n == 0 else 146   # floor(14820 / 150 + 12) = 110, + 12
		check(g.run_gold == want and int(save.history[-1].gold) == want and save.coins - had >= want, "a run at level %d pays %d" % [n, want])
		check(save.stat("ascension_2_phase") == (6 if n == 2 else 0), "level %d: its best phase" % n)
		g.free()


func _resume() -> void:
	_fresh()
	save.ascension_unlocked = 3
	save.ascension = 2
	var g = _game()
	g.phase = 4
	g.score = 9000
	g.run_time = 130.6
	g._apply_rise()
	var spr := _spr(g)
	var id: int = g.run_id
	var d: Dictionary = JSON.parse_string(JSON.stringify(RunState.serialize(g)))
	save.save_run(d)
	g.free()
	save.ascension = 0
	g = _game("ra", false, d)
	check(g.ascension == 2 and absf(_spr(g) - spr) < 0.001 and g.run_id == id, "a resumed run keeps its level and its rise (%.2f s)" % spr)
	g.free()
	# another run starts: the suspended one is paid with its own level
	save.close_suspended(false)
	var h: Dictionary = save.history[-1]
	check(int(h.gold) == data.ascension_gold(int(floor(9000 / 150.0 + 8)), 2) and save.stat("ascension_2_phase") == 4, "a suspended run is paid with the gold of its level (%d)" % int(h.gold))
	check(h.asc == 2 and h.dur == 130 and h.rid == id and save.stat("time_played") == 130, "and goes to the history with its level and time")
	var old := d.duplicate(true)
	for k in ["ascension", "run_id"]:
		old.erase(k)
	old.counters.erase("time_logged")
	save.ascension = 3
	g = _game("ra", false, old)
	check(g.ascension == 0 and g.run_id != 0, "a run saved before the Ascension goes on without it")
	g.free()


func _labels(n: Node) -> Array:
	return n.find_children("*", "Label", true, false).filter(func(l): return l.is_visible_in_tree()).map(func(l): return l.text)


func _tap(dial, n: int) -> void:
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = dial.PLATE_AT + Vector2(dial.AT[n], dial.CY)
		dial._gui_input(e)


func _dial() -> void:
	_fresh()
	var menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await process_frame
	menu.stack = ["gods"]
	menu._show(menu._build_gods(), false)
	check(menu.screen.find_child("AscensionDial", true, false) == null, "gods screen: nothing while no level is open")
	save.ascension_unlocked = 2
	menu._show(menu._build_gods(), false)
	var dial = menu.screen.find_child("AscensionDial", true, false)
	var t := _labels(dial)
	check(dial != null and "Ascensão" in t and "Fase 5" in t and not ("Fase 4" in t) and "A areia sobe no ritmo normal." in t, "two open: the third says what opens it %s" % [t])
	_tap(dial, 2)
	check(save.ascension == 2 and "A areia sobe 20% mais rápido. +20% de ouro." in _labels(dial), "a tap chooses, and the line says what it does")
	check(int(save.read_json(save.path).get("ascension", 0)) == 2, "the choice is in the profile at once")
	_tap(dial, 3)
	check(save.ascension == 2 and "Chegue à fase 5 no Infinito para abrir a Ascensão 3." in _labels(dial), "a locked level is refused and says how to open it")
	_tap(dial, 0)
	check(save.ascension == 0, "back to 0")
	# finger dragged from 0 to the end: it stops at the last open level
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = true
	e.position = dial.PLATE_AT + Vector2(dial.AT[0], dial.CY)
	dial._gui_input(e)
	for x in range(60, 380, 20):
		var m := InputEventMouseMotion.new()
		m.position = dial.PLATE_AT + Vector2(x, dial.CY)
		dial._gui_input(m)
	check(save.ascension == 2, "dragged to the end, it stops at the last open level")
	# nothing covers anything, in both languages and text sizes, for each god that can be played
	var bad := ""
	for size in [0, 2]:
		settings.values["text_size"] = size
		for lang in ["pt_BR", "en"]:
			root.get_node("Locale").apply(lang)
			for god in data.ACTIVE_GOD_IDS:
				save.best_level = 6
				menu.gods_view = god
				menu._show(menu._build_gods(), false)
				await process_frame
				await process_frame
				bad += _covered(menu.screen, "%s %d %s" % [lang, size, god])
	check(bad == "", "gods screen: no text covers another%s" % bad)
	settings.values["text_size"] = 0
	root.get_node("Locale").apply("pt_BR")
	menu.queue_free()
	await process_frame


## The rows of the gods screen from the spell names down.
func _covered(screen: Node, how: String) -> String:
	var dial = screen.find_child("AscensionDial", true, false)
	if dial == null:
		return " %s: no dial" % how
	var out := ""
	var spells: Label = null
	for l in screen.find_children("*", "Label", true, false):
		if " · " in l.text and not dial.is_ancestor_of(l):
			spells = l
	var foot := spells.global_position.y + spells.get_line_count() * spells.get_line_height()
	if foot > dial.global_position.y + 6.0:
		out += " %s: spells over the dial by %.0f" % [how, foot - dial.global_position.y - 6.0]
	var act: Button = null
	for b in screen.find_children("*", "Button", true, false):
		if b.text != "":
			act = b
	var line: Label = dial.get_node("Effect")
	if line.get_global_rect().end.y - 3.0 > act.global_position.y:
		out += " %s: the line under the button" % how
	return out


func _finish_results(g) -> Array:
	g.game_over = true
	g._finalize_run()
	g._show_results()
	for n in g.results.get_children():
		if n.has_method("finish"):
			n.finish()
	return _labels(g.results)


func _screens() -> void:
	_fresh()
	save.ascension_unlocked = 1
	save.ascension = 1
	var g = _game()
	g.phase = 4
	g.score = 13000
	check(g._ascension_line() == "Fase IV · Ascensão 1", "line of the pause (%s)" % g._ascension_line())
	g._toggle_pause()
	check("Fase IV · Ascensão 1" in _labels(g.pause_layer), "the pause shows the level")
	g._toggle_pause()
	var t := _finish_results(g)
	check("Ascensão 1 · Fase" in t and "IV" in t and "ASCENSÃO 2 LIBERADA!" in t, "results: the level of the run and what it opened %s" % [t])
	g.free()
	save.ascension = 0
	g = _game()
	g.phase = 4
	g._toggle_pause()
	check(not _labels(g.pause_layer).any(func(s): return "Ascensão" in s), "without Ascension the pause is the usual one")
	g._toggle_pause()
	t = _finish_results(g)
	check("Fase" in t and not t.any(func(s): return "ASCENSÃO" in s.to_upper()), "and so are the results, with nothing announced twice")
	g.free()
	g = _game()
	g.phase = 5
	save.ascension_unlocked = 0
	g._finalize_run()
	check(g._ascension_opened_text() == "Ascensão liberada até o nível 3!", "three at once: one line")
	g.free()
	await process_frame


func _statistics() -> void:
	_fresh()
	for i in 12:
		save.record_run(1000 + i, 2, "ra", 2, i, i == 11, {"dur": 60 + i, "secs": 60 + i, "gold": 9, "rid": 100 + i})
	check(save.stat("runs") == 12 and save.stat("runs_endless") == 11 and save.stat("daily_played") == 1 and save.stat("time_played") == 12 * 60 + 66, "runs per mode and time played")
	check(save.history.size() == 10 and save.history[-1].mode == "daily" and save.history[0].score == 1002, "the last 10 runs, oldest first")
	var h: Dictionary = save.history[0]
	check(["t", "mode", "god", "score", "level", "chain", "dur", "asc", "gold", "stage", "stars", "seed", "daily", "rid"].all(func(k): return h.has(k))
		and absf(float(h.t) - Time.get_unix_time_from_system()) < 5.0, "each with every field of the list")
	check(save.stat("phase_best_ra") == 2 and save.stat("phase_best_daily_ra") == 2, "best phase per god and mode")
	save.coins = 60000
	save.buy_transition("nilo", 20000)
	save.buy_base("nilo")
	check(save.stat("gold_spent") == 25000, "gold spent on transitions and bases (%d)" % save.stat("gold_spent"))
	var had: int = save.coins
	var spent: int = save.stat("gold_spent")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in 40:
		save.spin_altar(rng)
	check(save.stat("gold_spent") - spent == had - save.coins, "and at the Altar, refunds taken off")
	# read back from disk
	save.save_data()
	save._reset_fields()
	save.load_data()
	check(int(save.history[-1].dur) == 71 and save.stat("time_played") == 786 and save.stat("runs_journey") == 0 and save.stat("runs_endless") == 11, "all of it survives the file")
	# the clock of a run counts once even when the run ends twice
	var g = _game()
	g.run_time = 50.7
	check(g._take_time() == 50 and g._take_time() == 0, "time is taken once")
	g.run_time = 62.0
	check(g._take_time() == 12, "then only what was played after")
	g.free()


func _stage_history() -> void:
	_fresh()
	var g = _game("ra", false, {}, "ra_1")
	g.run_time = 40.0
	g.score = 700
	g._stage_lost()
	check(save.stat("runs") == 1 and save.stat("runs_journey") == 1 and save.history.size() == 1 and save.history[0].stars == 0 and save.history[0].stage == "ra_1", "a stage lost is in the history")
	g._stage_continue()
	g.run_time = 70.0
	g.score = 1600
	g._stage_won()
	check(save.stat("runs") == 1 and save.stat("runs_journey") == 1 and save.stat("time_played") == 70, "continued with an ad and won: still one run, 70 s")
	check(save.history.size() == 1 and int(save.history[0].stars) > 0 and save.history[0].dur == 70 and save.history[0].gold > 0, "and one line in the history, the last one")
	g.free()


func _old_profile() -> void:
	_fresh()
	var d := {"version": 3, "coins": 300, "runs": 20, "best_level": 6, "ascension_unlocked": 0,
		"stats": {"runs": 32, "daily_played": 5, "phase_best_ra": 4, "gold_total": 1220}, "history": [{"score": 5, "level": 1, "god": "ra", "chain": 1, "seed": 1, "daily": false}]}
	save.write_atomic(save.path, JSON.stringify(d))
	for i in 2:
		save._reset_fields()
		save.load_data()
		check(save.stat("runs_endless") == 15 and save.stat("runs_journey") == 12 and save.stat("gold_spent") == 1000, "old profile, load %d: what can be told from it" % (i + 1))
		check(save.ascension_unlocked == 2, "old profile, load %d: phase 4 already opens two levels" % (i + 1))
		save.save_data()
	save.record_run(10, 1, "ra", 1, 1)
	check(save.history.size() == 2, "old history lines stay")
