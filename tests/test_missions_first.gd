extends SceneTree
## Starter missions ("first steps"): the ten definitions, progress derived from the lifetime profile, claiming once,
## first_open, claims saved and loaded, damaged records, clock moves leaving them alone, daily and weekly unchanged,
## and the sentences of both languages.
## Run: godot --headless --path . -s res://tests/test_missions_first.gd -- --fresh

var M
var save
var loc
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
	create_timer(200.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _at(y: int, m: int, d: int, h := 0, mi := 0, s := 0) -> int:
	return int(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": d, "hour": h, "minute": mi, "second": s}))


func _mission(id: String) -> Dictionary:
	for m in M.list("first"):
		if String(M.FIRST_STEPS[int(m.index)].id) == id:
			return m
	return {}


func _set_source(id: String, v: int) -> void:
	match id:
		"seq":
			save.stats["seq_best"] = v
		"god":
			save.unlocked_gods = [] if v <= 0 else ["anubis"]
		"phase":
			save.stats["phase_best_ra"] = v
		"matches":
			save.stats["matches"] = v
		"mummies", "mummies2":
			save.stats["blocks_mummy"] = v
			save.stats["blocks_mummyblue"] = 0
		"chain":
			save.stats["chain_best_sobek"] = v
		"perfect":
			save.stats["drawings_perfect"] = v
		"daily":
			save.stats["daily_stars"] = v
		"spells":
			var old_spells: Array = save.stats.keys().filter(func(k): return String(k).begins_with("spell_cast_"))
			for k in old_spells:
				save.stats.erase(k)
			save.stats["spell_cast_line_cut"] = v


func _run() -> void:
	await process_frame
	M = load("res://scripts/modes/missions.gd")
	save = root.get_node("Save")
	loc = root.get_node("Locale")
	_defs()
	_progress()
	_claim()
	_first_open()
	_persist()
	_damaged()
	_clock()
	_others()
	_texts()
	M.forced_now = -1
	save.reset_progress()
	loc.apply("en")
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _defs() -> void:
	check(M.FIRST == "first" and M.FIRST_REWARD == 1000, "the kind and the reward are fixed")
	check(M.FIRST_STEPS.size() == 10, "ten starter missions")
	var ids := {}
	var steps_ok := true
	for step in M.FIRST_STEPS:
		ids[String(step.id)] = true
		if String(step.tpl) == "" or String(step.metric) == "" or int(step.goal) <= 0:
			steps_ok = false
	check(ids.size() == 10, "the ten ids are unique")
	check(steps_ok, "every step has a template, a metric and a positive goal")
	var ms: Array = M.missions("first")
	check(ms.size() == 10, "missions(\"first\") lists ten")
	var shape_ok := true
	for m in ms:
		if int(m.reward) != 1000 or int(m.level) != 0 or String(m.arg) != "" \
			or not m.has("tpl") or not m.has("metric") or not m.has("goal"):
			shape_ok = false
	check(shape_ok, "every mission has the same shape, 1000 gold, level 0 and empty arg")
	check(M.missions("first") == ms, "the definitions do not depend on the date or the clock")
	check(M.total("first") == 10000, "the ten missions add up to 10000")
	check(M.closes_in("first") == 0, "the starter missions never close")
	save.reset_progress()
	var l: Array = M.list("first")
	var list_ok := l.size() == 10
	for m in l:
		if String(m.kind) != "first" or int(m.index) < 0 or int(m.progress) != 0 or bool(m.done) or bool(m.claimed):
			list_ok = false
	check(list_ok, "list(\"first\") adds kind, index, progress, done and claimed")
	check(M.first_open(), "first_open starts true")


func _progress() -> void:
	var bad := 0
	for step in M.FIRST_STEPS:
		var id := String(step.id)
		var goal := int(step.goal)
		save.reset_progress()
		_set_source(id, goal - 1)
		var below := _mission(id)
		if int(below.progress) != goal - 1 or bool(below.done) or bool(below.claimed):
			bad += 1
		_set_source(id, goal)
		var at := _mission(id)
		if int(at.progress) != goal or not bool(at.done) or bool(at.claimed):
			bad += 1
		_set_source(id, goal + 25)
		var over := _mission(id)
		if int(over.progress) != goal or not bool(over.done):
			bad += 1
	check(bad == 0, "each mission is not done one below its goal and done at its goal from its own source")
	save.reset_progress()
	save.stats["blocks_mummy"] = 12
	save.stats["blocks_mummyblue"] = 8
	check(int(_mission("mummies").progress) == 20 and bool(_mission("mummies").done),
		"the mummies mission counts both mummy kinds together")
	save.reset_progress()
	save.stats["chain_best_horus"] = 5
	check(bool(_mission("chain").done), "the chain mission takes the best chain of any god")
	save.reset_progress()
	save.stats["phase_best_anubis"] = 6
	check(bool(_mission("phase").done), "the phase mission takes the best Endless phase of any god")
	save.reset_progress()
	save.unlocked_gods = ["set"]
	check(not bool(_mission("god").done), "the god mission is not done by Set alone")
	save.unlocked_gods.append("anubis")
	check(bool(_mission("god").done), "the god mission is done when Anubis is unlocked")
	save.reset_progress()
	save.stats["spell_cast_sun_beam"] = 500
	save.stats["spell_cast_mummy_path"] = 300
	check(int(_mission("spells").progress) == 800 and bool(_mission("spells").done), "the spells mission sums every spell_cast stat")


func _claim() -> void:
	save.reset_progress()
	M.forced_now = _at(2026, 12, 24, 13)
	check(M.claim("first", 0) == 0, "a mission not done pays nothing")
	check(M.claim("first", -1) == 0 and M.claim("first", 10) == 0, "an index out of range pays nothing")
	for step in M.FIRST_STEPS:
		_set_source(String(step.id), int(step.goal))
	check(M.claimable() == 10, "all ten done count as claimable")
	var gold: int = save.coins
	check(M.claim("first", 0) == 1000 and save.coins == gold + 1000, "claiming pays 1000")
	check(M.claim("first", 0) == 0 and save.coins == gold + 1000, "the same mission pays only once")
	check(bool(M.list("first")[0].claimed), "the claimed mission is marked as claimed")
	check(M.claimable() == 9, "claimable drops by one after the claim")
	check(M.claim("first", -1) == 0 and M.claim("first", 10) == 0, "out of range still pays nothing when some are done")
	var paid: int = 1000
	for i in range(1, 10):
		paid += M.claim("first", i)
	check(paid == 10000 and save.coins == gold + 10000, "the ten claims pay 10000 in total")
	check(M.claimable() == 0, "nothing is left to claim")
	var want: Array = []
	for step in M.FIRST_STEPS:
		want.append(String(step.id))
	check(save.missions.get("first", {}).get("c", []) == want, "the claims are saved as ids in order")
	save.reset_progress()
	for step in M.FIRST_STEPS:
		_set_source(String(step.id), int(step.goal))
	var lesson_node := Node.new()
	save.lesson = lesson_node
	check(M.claim("first", 0) == 0 and not bool(M.list("first")[0].claimed), "no starter claim during the first lesson")
	save.lesson = null
	lesson_node.free()
	check(M.claim("first", 0) == 1000, "after the lesson the claim works")


func _first_open() -> void:
	save.reset_progress()
	check(M.first_open(), "first_open is true with nothing claimed")
	for step in M.FIRST_STEPS:
		_set_source(String(step.id), int(step.goal))
	for i in 10:
		M.claim("first", i)
		if i < 9 and not M.first_open():
			check(false, "first_open stays true before the tenth claim (claimed %d)" % (i + 1))
			return
	check(not M.first_open(), "first_open becomes false only after the tenth claim")


func _persist() -> void:
	save.reset_progress()
	for step in M.FIRST_STEPS:
		_set_source(String(step.id), int(step.goal))
	M.claim("first", 0)
	M.claim("first", 5)
	save.save_data()
	var coins_before: int = save.coins
	save._reset_fields()
	save.load_data()
	check(save.missions.has("first") and save.missions["first"].get("c", []) == ["seq", "chain"],
		"the starter claims survive save and load")
	check(bool(M.list("first")[0].claimed) and bool(M.list("first")[5].claimed) and not bool(M.list("first")[1].claimed),
		"the loaded profile shows the same claims")
	check(M.claim("first", 0) == 0 and save.coins == coins_before, "the loaded claims pay nothing again")
	check(M.first_open() and not bool(_mission("matches").claimed), "the missing ones stay open after loading")


func _damaged() -> void:
	save.reset_progress()
	var clean: Dictionary = save._clean_missions({})
	check(not clean.has("first"), "no first record is written when there is none")
	clean = save._clean_missions({"first": {"c": ["seq", 7, "", null, "nope", "seq", "boss", "ra", "anubis", "spells"]}})
	check(clean.get("first", {}).get("c", []) == ["seq", "spells"], "damaged claim lists keep only unique current ids and drop the removed ones")
	for raw in [["bad", 1], "x", 12, null]:
		var c2: Dictionary = save._clean_missions({"first": raw})
		check(c2.has("first") and c2["first"].get("c", []) == [], "a damaged first record of another type becomes an empty list")
	var c3: Dictionary = save._clean_missions({"first": {"c": "nope"}})
	check(c3.get("first", {}).get("c", []) == [], "a claim list of the wrong type becomes an empty list")
	_set_source("matches", 1000)
	var d: Dictionary = save.to_dict()
	d["missions"] = {"first": {"c": ["great", "matches", "matches", 3, ""]}}
	save.write_atomic(save.path, JSON.stringify(d))
	save._reset_fields()
	save.load_data()
	check(save.missions.get("first", {}).get("c", []) == ["matches"], "loading a damaged first record drops unknown ids")
	var l: Array = M.list("first")
	check(l.size() == 10 and bool(l[3].claimed) and not bool(l[0].claimed), "the list still answers from a damaged record")
	check(M.claim("first", 3) == 0, "a mission claimed in the loaded record pays nothing")


func _clock() -> void:
	save.reset_progress()
	M.forced_now = _at(2026, 12, 21, 13)
	for step in M.FIRST_STEPS:
		_set_source(String(step.id), int(step.goal))
	M.claim("first", 0)
	var c_before: Array = save.missions["first"]["c"].duplicate()
	var day_sum: int = M.total("daily")
	for m in M.missions("daily"):
		M.report(String(m.metric), int(m.goal), "endless")
	M.forced_now = _at(2026, 12, 22, 13)
	var paid: int = M.sync()
	check(paid == day_sum, "sync still pays the past day's daily missions")
	check(save.missions.get("first", {}).get("c", []) == c_before, "the starter claims are untouched by the next day's sync")
	M.forced_now = _at(2026, 12, 27, 13)
	M.sync()
	check(save.missions.get("first", {}).get("c", []) == c_before, "the starter claims are untouched by the next week's sync")
	check(M.claim("first", 1) == 1000 and M.claim("first", 0) == 0,
		"claiming still works after the clock moves and the claimed one stays paid")
	check(M.list("first").all(func(m): return bool(m.done)), "the lifetime progress is still derived after the clock moves")


func _others() -> void:
	save.reset_progress()
	M.forced_now = _at(2026, 12, 24, 13)
	check(M.missions("daily").size() == 3 and M.missions("weekly").size() == 8, "daily and weekly draws are unchanged")
	var daily: Array = M.list("daily")
	check(daily.size() == 3 and daily.all(func(m): return int(m.progress) == 0 and not bool(m.done) and not bool(m.claimed)),
		"a fresh day has three daily missions at zero")
	var weekly: Array = M.list("weekly")
	check(weekly.size() == 8 and weekly.all(func(m): return int(m.progress) == 0 and not bool(m.done)),
		"a fresh week has eight weekly missions at zero")
	for m in M.missions("daily"):
		M.report(String(m.metric), int(m.goal), "endless")
	check(M.list("daily").all(func(m): return bool(m.done)), "daily missions still fill with report")
	check(M.claimable() == 3, "claimable counts the three daily missions when no starter mission is done")
	check(M.claimable([M.DAILY]) == 3 and M.claimable([M.WEEKLY]) == 0 and M.claimable([M.FIRST]) == 0,
		"claimable counts only the kinds asked for")
	var gold: int = save.coins
	var paid: int = 0
	for i in 3:
		paid += M.claim("daily", i)
	check(paid == M.total("daily") and save.coins == gold + paid, "claiming daily rewards still works")
	check(M.claim("daily", 0) == 0, "a daily mission still pays only once")
	save.reset_progress()
	M.forced_now = _at(2026, 12, 21, 13)
	var day_sum: int = M.total("daily")
	for m in M.missions("daily"):
		M.report(String(m.metric), int(m.goal), "endless")
	M.forced_now = _at(2026, 12, 22, 13)
	var auto: int = M.sync()
	check(auto == day_sum, "sync still pays the past day's done daily missions")
	check(M.list("daily").all(func(m): return not bool(m.done)), "the new day starts at zero")
	save.reset_progress()
	M.forced_now = _at(2026, 12, 24, 13)
	for m in M.missions("weekly"):
		M.report(String(m.metric), 1, "journey")
	check(M.list("weekly").all(func(m): return int(m.progress) == 1), "weekly missions still count in every mode")


func _texts() -> void:
	for lang in ["en", "pt_BR"]:
		loc.apply(lang)
		var missing := []
		var left := []
		for m in M.missions("first"):
			var key := "MISSION_" + String(m.tpl)
			var s := String(TranslationServer.translate(key))
			if s == key or s == "":
				missing.append(key)
			var sent: String = M.text(m)
			if sent.contains("%s") or sent == "" or sent == key:
				left.append([key, sent])
		check(missing.is_empty(), "%s: every starter mission key is translated %s" % [lang, str(missing)])
		check(left.is_empty(), "%s: no %%s is left in the starter mission text %s" % [lang, str(left)])
		for m in M.missions("first"):
			if int(m.goal) == 1:
				var one_key := "MISSION_" + String(m.tpl)
				check(M.text(m) == String(TranslationServer.translate(one_key)),
					"%s: %s goal one has no format operator" % [lang, one_key])
