extends SceneTree
## Journey rework (creator, 2026-12-21): Ra + Anubis + Duat, 9 stages; save migration from the 33-stage map;
## Journey achievements recalculated (stars per region 6/6/3, stages 1-9).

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
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var save = root.get_node("Save")
	var ach = root.get_node("Achievements")
	save.path = "user://test_save.json"
	save.run_path = "user://test_run.json"
	save._reset_fields()

	# structure (legacy Apep Trials with boss_trials=false)
	var old_boss_trials: bool = Journey.boss_trials
	Journey.boss_trials = false
	var st: Array = Journey.stages()
	check(st.size() == 9, "9 stages")
	check(Journey.REGIONS == ["ra", "anubis"], "regions are Ra and Anubis")
	var ids := []
	for s in st:
		ids.append(String(s.id))
	check(ids == ["ra_1", "ra_2", "ra_3", "ra_trial", "anubis_1", "anubis_2", "anubis_3", "anubis_trial", "duat_belly"], "stage order %s" % str(ids))
	var by := {}
	for s in st:
		by[s.id] = s
	check(by["ra_1"].goal.type == "score" and int(by["ra_1"].goal.target) == 1500 and by["ra_1"].level == 1 and absf(by["ra_1"].par - 90.0) < 0.01, "Ra 1: 1,500 points, level 1, par 90")
	check(by["ra_2"].goal.type == "symbol" and int(by["ra_2"].goal.symbol) == 0 and int(by["ra_2"].goal.count) == 15 and by["ra_2"].level == 1 and absf(by["ra_2"].par - 100.0) < 0.01, "Ra 2: 15 suns, level 1, par 100")
	check(by["ra_3"].goal.type == "chains" and int(by["ra_3"].goal.count) == 3 and by["ra_3"].level == 2 and absf(by["ra_3"].par - 120.0) < 0.01, "Ra 3: 3 chains, level 2, par 120")
	check(by["ra_trial"].goal.type == "survive" and int(by["ra_trial"].goal.seconds) == 60 and int(by["ra_trial"].goal.scales) == 4 and by["ra_trial"].level == 2 and absf(by["ra_trial"].apep - 12.0) < 0.01, "Ra Trial: survive 60 s, 4 scales, level 2, Apep 12 s")
	check(int(by["anubis_1"].goal.target) == 2200 and by["anubis_1"].level == 2, "Anubis 1: 2,200 points, level 2")
	check(int(by["anubis_2"].goal.symbol) == 1 and int(by["anubis_2"].goal.count) == 18 and by["anubis_2"].level == 2, "Anubis 2: 18 pyramids, level 2")
	check(int(by["anubis_3"].goal.count) == 3 and by["anubis_3"].level == 3, "Anubis 3: 3 chains, level 3")
	check(int(by["anubis_trial"].goal.seconds) == 70 and int(by["anubis_trial"].goal.scales) == 5 and by["anubis_trial"].level == 3 and absf(by["anubis_trial"].apep - 12.0) < 0.01, "Anubis Trial: survive 70 s, 5 scales, level 3, Apep 12 s")
	Journey.boss_trials = old_boss_trials
	check(Journey.boss_trials, "boss Trials are on by default")
	check(Journey.stage("ra_trial").goal.type == "boss" and Journey.stage("anubis_trial").goal.type == "boss", "boss Trials replace both Trial stages")
	check(by["duat_belly"].region == "duat" and String(by["duat_belly"].god) == "" and int(by["duat_belly"].goal.seconds) == 150 and int(by["duat_belly"].goal.scales) == 16 and by["duat_belly"].level == 10 and absf(by["duat_belly"].apep - 9.0) < 0.01, "Duat: no fixed god, survive 150 s, 16 scales, level 10, Apep 9 s")
	check(Journey.next_god("ra") == "anubis" and Journey.next_god("anubis") == "" and Journey.next_god("duat") == "", "Ra's Trial frees Anubis; nothing after")
	check(Journey.is_open("duat_belly", {"anubis_trial": 1}) and not Journey.is_open("duat_belly", {"anubis_3": 1}), "the Duat opens with 1 star on Anubis's Trial")
	check(Journey.is_open("anubis_1", {"ra_trial": 1}) and not Journey.is_open("anubis_1", {"ra_3": 3}), "Anubis 1 opens with Ra's Trial")

	# god unlock: Anubis and Set are bought with gold now; the old rule (Ra's Trial, phase 3) opens nothing
	save.reset_progress()
	save.best_level = 0
	save.journey = {}
	check(not save.is_god_unlocked("anubis") and not save.is_god_unlocked("set"), "Anubis and Set locked from zero")
	save.journey = {"ra_trial": 1}
	check(not save.is_god_unlocked("anubis"), "Ra's Trial no longer frees Anubis")
	save.journey = {}
	save.best_level = 3
	check(not save.is_god_unlocked("anubis") and not save.is_god_unlocked("set"), "phase 3 in Endless opens neither Anubis nor Set")
	save.best_level = 0

	# achievements recalculated: stars per region 6 / 6 / 3 and stages 1-9
	var stars: Array = ach.defs.filter(func(d): return d.family == "stars")
	var stages: Array = ach.defs.filter(func(d): return d.family == "stages")
	check(stars.size() == 15, "15 star achievements (6 + 6 + 3), got %d" % stars.size())
	check(stages.size() == 9, "9 stage achievements, got %d" % stages.size())
	check(ach.get_def("stars_duat_3").target == 3 and ach.get_def("stars_duat_1").target == 1, "Duat star tiers are 1, 2 and 3")
	check(ach.get_def("stars_duat_4").is_empty() and ach.get_def("stars_isis_1").is_empty() and ach.get_def("stages_10").is_empty(), "no achievement for removed regions or stages")
	check(ach.get_def("stars_ra_6").target == 12 and ach.get_def("stars_anubis_6").target == 12, "Ra and Anubis star tiers reach 12")
	check(ach.defs.size() == ach.TOTAL, "TOTAL (%d) matches the generated achievements (%d)" % [ach.TOTAL, ach.defs.size()])
	var reachable := true
	for d in stars:
		if d.region == "duat" and int(d.target) > 3:
			reachable = false
		if d.region != "duat" and int(d.target) > 12:
			reachable = false
	check(reachable, "every star achievement is reachable")

	# migration from a v2 save
	save.journey = {"ra_1": 3, "ra_trial": 2, "isis_1": 3, "duat_belly": 1}
	save.stats = {"journey_stars_ra": 5, "journey_stars_isis": 3, "journey_stages": 4, "runs": 9, "scales_cracked": 40}
	save.achievements = {"stars_ra_1": 1000, "stars_isis_2": 1001, "stages_3": 1002, "runs_1": 1003}
	save.selected_god = "ra"
	save.migrate_journey_v3()
	check(save.journey.is_empty(), "migration zeroes the Journey stars")
	check(not save.stats.has("journey_stars_ra") and not save.stats.has("journey_stars_isis") and not save.stats.has("journey_stages"), "migration clears the Journey stats")
	check(save.stat("runs") == 9 and save.stat("scales_cracked") == 40, "migration keeps the other stats")
	check(not save.achievements.has("stars_ra_1") and not save.achievements.has("stars_isis_2") and not save.achievements.has("stages_3"), "migration drops the Journey achievements for recalculation")
	check(save.achievements.has("runs_1"), "migration keeps the other achievements")
	check(save.VERSION == 4, "save version is 4")

	# loading a version-2 file migrates it
	var f := FileAccess.open("user://test_save.json", FileAccess.WRITE)
	f.store_string(JSON.stringify({"version": 2, "coins": 200, "journey": {"ra_1": 3}, "stats": {"journey_stars_ra": 3, "runs": 4},
		"achievements": {"stars_ra_1": 5, "runs_1": 6}, "selected_god": "ra", "runs": 4}))
	f.close()
	save._reset_fields()
	save.load_data()
	check(save.journey.is_empty() and not save.achievements.has("stars_ra_1") and save.achievements.has("runs_1") and save.coins == 200, "loading a v2 file migrates it and keeps gold")
	check(save.unlocked_gods == ["set"] and save.is_god_unlocked("set") and not save.is_god_unlocked("anubis"),
		"the v2 migration keeps Set only (the old rule opens no Anubis)")
	var g = FileAccess.open("user://test_save.json", FileAccess.READ)
	var d2 = JSON.parse_string(g.get_as_text())
	g.close()
	check(int(d2.get("version", 0)) == 4, "the migrated file is written back as version 4")
	# a v3 file keeps its Journey stars and only migrates the gods
	var f3 := FileAccess.open("user://test_save.json", FileAccess.WRITE)
	f3.store_string(JSON.stringify({"version": 3, "coins": 50, "journey": {"ra_1": 2}, "selected_god": "ra", "runs": 1}))
	f3.close()
	save._reset_fields()
	save.load_data()
	check(int(save.journey.get("ra_1", 0)) == 2 and save.unlocked_gods == ["set"] and not save.is_god_unlocked("anubis"),
		"a v3 file keeps its Journey stars and only migrates the gods")
	save.save_data()
	save._reset_fields()
	save.load_data()
	check(int(save.journey.get("ra_1", 0)) == 2 and save.unlocked_gods == ["set"], "a v4 file is not migrated again")

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
