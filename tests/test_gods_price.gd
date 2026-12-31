extends SceneTree
## Gods bought with gold (creator, 2026-12-31): Anubis 1000, Set 5000, Ra free; the old phase/Trial rule only migrates
## old profiles once; a locked selected god goes back to Ra; the Journey stays closed with its achievements hidden and
## the weekly STAGES mission out of the draw.
## Run: godot --headless --path . -s res://tests/test_gods_price.gd -- --fresh

var save
var data
var ach
var M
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
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _at(y: int, m: int, d: int, h := 0, mi := 0, s := 0) -> int:
	return int(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": d, "hour": h, "minute": mi, "second": s}))


func _load_dict(d: Dictionary) -> void:
	save.write_atomic(save.path, JSON.stringify(d))
	save._reset_fields()
	save.load_data()


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	data = root.get_node("Data")
	ach = root.get_node("Achievements")
	M = load("res://scripts/modes/missions.gd")
	_prices()
	_new_profile()
	_old_rule_opens_nothing()
	_buying()
	_lesson()
	_persist()
	_migration()
	_damaged_and_selection()
	_journey_achievements()
	_weekly()
	await _gods_screen()
	M.forced_now = -1
	save.reset_progress()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _prices() -> void:
	check(not bool(data.JOURNEY_OPEN), "the Journey is closed for now")
	check(int(data.GOD_PRICE.get("anubis", 0)) == 1000 and int(data.GOD_PRICE.get("set", 0)) == 5000 and data.GOD_PRICE.size() == 2,
		"Anubis costs 1000 gold, Set 5000, and no other god is sold")


func _new_profile() -> void:
	save.reset_progress()
	check(save.unlocked_gods.is_empty(), "a new profile owns no bought god")
	check(save.is_god_unlocked("ra") and not save.is_god_unlocked("anubis") and not save.is_god_unlocked("set"),
		"only Ra is open on a new profile")
	save.remove_file(save.path)
	save._reset_fields()
	save.load_data()
	check(save.unlocked_gods.is_empty() and not save.is_god_unlocked("anubis") and not save.is_god_unlocked("set"),
		"a brand-new profile (no file) gets no god")


func _old_rule_opens_nothing() -> void:
	save.reset_progress()
	save.best_level = 12
	save.journey = {"ra_trial": 1, "anubis_trial": 1}
	check(not save.is_god_unlocked("anubis") and not save.is_god_unlocked("set"),
		"phase 3+ in Endless and the Trials open neither Anubis nor Set")
	check(not save.is_god_unlocked("isis"), "Isis is not unlocked by any rule either")


func _buying() -> void:
	save.reset_progress()
	save.coins = 999
	check(not save.buy_god("anubis") and save.coins == 999 and save.stat("gold_spent") == 0 and not save.is_god_unlocked("anubis"),
		"999 gold cannot buy Anubis and nothing is charged")
	save.coins = 4999
	check(not save.buy_god("set") and save.coins == 4999 and save.stat("gold_spent") == 0 and not save.is_god_unlocked("set"),
		"4999 gold cannot buy Set and nothing is charged")
	save.reset_progress()
	save.coins = 1000
	check(save.buy_god("anubis"), "1000 gold buys Anubis")
	check(save.coins == 0 and save.stat("gold_spent") == 1000 and save.is_god_unlocked("anubis"), "Anubis is charged exactly 1000 once")
	save.coins = 1000
	check(not save.buy_god("anubis") and save.coins == 1000 and save.stat("gold_spent") == 1000,
		"a second purchase of Anubis is refused and charges nothing")
	check(not save.buy_god("ra") and not save.buy_god("isis"), "a god that is not sold cannot be bought")
	save.coins = 5000
	check(save.buy_god("set"), "5000 gold buys Set")
	check(save.coins == 0 and save.stat("gold_spent") == 6000 and save.is_god_unlocked("set"), "Set is charged exactly 5000 once")
	save.coins = 5000
	check(not save.buy_god("set") and save.coins == 5000 and save.stat("gold_spent") == 6000,
		"a second purchase of Set is refused and charges nothing")


func _lesson() -> void:
	save.reset_progress()
	save.coins = 5000
	var lesson_node := Node.new()
	save.lesson = lesson_node
	check(not save.buy_god("anubis") and save.coins == 5000 and not save.is_god_unlocked("anubis"), "no god is bought during the first lesson")
	save.lesson = null
	lesson_node.free()


func _persist() -> void:
	save.reset_progress()
	save.coins = 6000
	check(save.buy_god("anubis") and save.buy_god("set"), "both gods can be bought with 6000 gold")
	save.save_data()
	save._reset_fields()
	save.load_data()
	check(save.unlocked_gods == ["anubis", "set"] and save.is_god_unlocked("anubis") and save.is_god_unlocked("set") and save.coins == 0,
		"the bought gods survive save and load")


func _migration() -> void:
	save.reset_progress()
	_load_dict({"version": 3, "coins": 50, "best_level": 3, "runs": 4})
	check(save.is_god_unlocked("anubis") and save.is_god_unlocked("set") and save.unlocked_gods == ["anubis", "set"],
		"an old profile that reached phase 3 keeps Anubis and Set")
	var disk: Dictionary = save.read_json(save.path)
	check(int(disk.get("version", 0)) == 4, "the migrated profile is written back as version 4")
	save._reset_fields()
	save.load_data()
	check(save.unlocked_gods == ["anubis", "set"], "loading the migrated profile again keeps them")
	save.reset_progress()
	_load_dict({"version": 3, "coins": 10, "best_level": 0, "journey": {}, "runs": 2})
	check(save.is_god_unlocked("set") and not save.is_god_unlocked("anubis") and save.unlocked_gods == ["set"],
		"an old profile without phase 3 keeps Set and not Anubis")
	save.reset_progress()
	_load_dict({"version": 3, "coins": 10, "best_level": 0, "journey": {"ra_trial": 2}, "runs": 2})
	check(save.is_god_unlocked("anubis") and save.unlocked_gods == ["anubis", "set"],
		"an old profile with Ra's Trial keeps Anubis too")
	save.reset_progress()
	_load_dict({"version": 2, "coins": 10, "best_level": 0, "journey": {"ra_trial": 2}, "runs": 2})
	check(save.journey.is_empty() and save.unlocked_gods == ["set"] and not save.is_god_unlocked("anubis"),
		"the v3 migration runs first: a v2 profile's old Trial stars keep no Anubis")
	save.reset_progress()
	_load_dict({"version": 4, "coins": 10, "best_level": 9, "journey": {"ra_trial": 1}, "unlocked_gods": [], "runs": 2})
	check(save.unlocked_gods.is_empty() and not save.is_god_unlocked("anubis") and not save.is_god_unlocked("set"),
		"a version-4 profile without them does not get them back (the migration runs once)")
	_load_dict({"version": 4, "coins": 10, "best_level": 9, "journey": {"ra_trial": 1}, "unlocked_gods": ["set"], "runs": 2})
	check(save.unlocked_gods == ["set"] and save.is_god_unlocked("set") and not save.is_god_unlocked("anubis"),
		"a version-4 profile keeps exactly the gods it bought")


func _damaged_and_selection() -> void:
	save.reset_progress()
	_load_dict({"version": 4, "coins": 10, "unlocked_gods": ["anubis", 7, "", null, "ra", "sobek", "anubis", "set"], "runs": 1})
	check(save.unlocked_gods == ["anubis", "set"], "damaged unlocked_gods keep only the ids sold, once each")
	_load_dict({"version": 4, "coins": 10, "unlocked_gods": "nope", "runs": 1})
	check(save.unlocked_gods.is_empty(), "unlocked_gods of the wrong type becomes empty")
	_load_dict({"version": 4, "coins": 10, "selected_god": "set", "unlocked_gods": [], "runs": 1})
	check(save.selected_god == "ra" and not save.is_god_unlocked("set"), "a locked selected god falls back to Ra on load")
	_load_dict({"version": 4, "coins": 10, "selected_god": "set", "unlocked_gods": ["set"], "runs": 1})
	check(save.selected_god == "set" and save.is_god_unlocked("set"), "a bought selected god stays selected on load")
	_load_dict({"version": 3, "coins": 10, "selected_god": "anubis", "best_level": 3, "runs": 1})
	check(save.selected_god == "anubis" and save.is_god_unlocked("anubis"), "an old profile keeps its selected Anubis after the migration")


func _journey_achievements() -> void:
	save.reset_progress()
	var stars: Array = ach.defs.filter(func(d): return String(d.family) == "stars")
	var stages: Array = ach.defs.filter(func(d): return String(d.family) == "stages")
	check(stars.size() == 15 and stages.size() == 9, "the Journey has 24 achievements (15 stars, 9 stages)")
	var hidden := true
	for d in stars + stages:
		if ach.available(d):
			hidden = false
	check(hidden, "all 24 Journey achievements are hidden while the Journey is closed")
	check(ach.available_defs().size() == ach.defs.size() - 144 - 24, "the list leaves out the locked gods and the Journey achievements")
	save.achievements["stars_ra_1"] = 1
	check(ach.available(ach.get_def("stars_ra_1")) and ach.available_defs().any(func(d): return String(d.id) == "stars_ra_1"),
		"a Journey achievement already earned stays visible")
	check(not ach.available(ach.get_def("stages_1")), "the other Journey achievements stay hidden")
	save.stats["journey_stars_ra"] = 12
	save.stats["journey_stages"] = 9
	save.stats["matches"] = 250
	ach.check()
	check(not ach.is_unlocked("stages_1") and not ach.is_unlocked("stars_ra_2"), "a hidden Journey achievement is not unlocked by its stat")
	check(ach.closest(200).all(func(d): return not (String(d.family) in ["stars", "stages"]) or String(d.id) == "stars_ra_1"),
		"closest never offers a hidden Journey achievement")
	save.reset_progress()


func _weekly() -> void:
	save.reset_progress()
	var day: int = M._day_of(20261227)
	var bad := 0
	for i in 200:
		var ms: Array = M.missions("weekly", M._date_id(day + 7 * i))
		if ms.size() != 8:
			bad += 1
			continue
		var seen := {}
		var sum := 0
		for m in ms:
			var tpl := String(m.tpl)
			seen[tpl] = true
			sum += int(m.reward)
			if tpl == "STAGES" or int(m.reward) <= 0:
				bad += 1
		if seen.size() != 8 or sum < 1100 or sum > 1500 or sum % 100 != 0:
			bad += 1
	check(bad == 0, "200 weeks with the Journey closed: never STAGES, always 8 different templates and the reward total intact")


func _gods_screen() -> void:
	await process_frame
	root.size = Vector2i(720, 1280)
	save.reset_progress()
	save.coins = 999
	var m = load("res://scripts/menu.gd").new()
	m.stack = ["gods"]
	m.gods_view = "anubis"
	root.add_child(m)
	for i in 3:
		await process_frame
	var act: Button = m.screen.find_child("GodAction", true, false) as Button
	check(act != null and act.disabled, "999 gold: the action of Anubis is disabled")
	m.free()
	save.reset_progress()
	save.coins = 1000
	m = load("res://scripts/menu.gd").new()
	m.stack = ["gods"]
	m.gods_view = "anubis"
	root.add_child(m)
	for i in 3:
		await process_frame
	act = m.screen.find_child("GodAction", true, false) as Button
	check(act != null and not act.disabled, "1000 gold: the action of Anubis is enabled")
	act.pressed.emit()
	await process_frame
	check(save.coins == 0 and save.is_god_unlocked("anubis"), "one press on GodAction buys Anubis and charges 1000")
	check(save.selected_god == "ra" and m.selected == "ra", "Anubis is bought but not selected yet")
	act = m.screen.find_child("GodAction", true, false) as Button
	check(act != null and not act.disabled and String(act.text) == String(m.tr("GODS_SELECT")), "the rebuilt GodAction offers Anubis")
	act.pressed.emit()
	await process_frame
	check(save.selected_god == "anubis" and m.selected == "anubis", "the next press on GodAction selects Anubis")
	m.free()
	save.reset_progress()
	save.coins = 4999
	m = load("res://scripts/menu.gd").new()
	m.stack = ["gods"]
	m.gods_view = "set"
	root.add_child(m)
	for i in 3:
		await process_frame
	act = m.screen.find_child("GodAction", true, false) as Button
	check(act != null and act.disabled, "4999 gold: the action of Set is disabled")
	m.free()
	save.reset_progress()
	m = load("res://scripts/menu.gd").new()
	root.add_child(m)
	for i in 3:
		await process_frame
	var journey_btn: Button = m.screen.find_child("Mode_JOURNEY", true, false) as Button
	var soon: String = String(m.tr("MENU_SOON"))
	check(journey_btn != null and journey_btn.disabled and String(journey_btn.text).ends_with(" · " + soon), "the Journey ribbon is disabled and marked as coming soon")
	if journey_btn != null:
		journey_btn.pressed.emit()
	await process_frame
	check(m.stack.is_empty(), "pressing the closed Journey ribbon opens nothing")
	m.free()
