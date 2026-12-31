extends SceneTree
## Meta tests: achievements (exactly 926), localization, settings, save migration, Apep's scales.
## Run:
## godot --headless --path . -s res://tests/test_meta.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const DT := 1.0 / 60.0

var fails := 0
var passes := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func _init() -> void:
	# autoloads are ready on the first frame
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var ach = root.get_node("Achievements")
	var loc = root.get_node("Locale")
	var data = root.get_node("Data")
	var save = root.get_node("Save")
	var settings = root.get_node("Settings")
	test_achievements(ach, loc, data)
	test_locale(loc)
	test_settings(settings, loc)
	test_save(save, data, ach)
	test_scales()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


# ---------------- achievements ----------------

func test_achievements(ach, loc, data) -> void:
	check(ach.defs.size() == 926, "exactly 926 achievements (%d)" % ach.defs.size())
	var ids := {}
	var dup := 0
	for d in ach.defs:
		if ids.has(d.id):
			dup += 1
		ids[d.id] = true
	check(dup == 0, "achievement ids are unique (%d duplicates)" % dup)
	var keys := {}
	for k in loc.keys():
		keys[k] = true
	var missing := []
	for d in ach.defs:
		for k in [d.name_key, d.desc_key]:
			if not keys.has(k) or loc.text_in("en", k) == "" or loc.text_in("pt_BR", k) == "":
				missing.append(k)
		for a in d.name_args + d.desc_args:
			if a is String and a.begins_with("@") and not keys.has(a.substr(1)) and not keys.has("ACH_" + a.substr(1)):
				missing.append(a.substr(1))
	check(missing.is_empty(), "every achievement text key exists in en and pt_BR %s" % str(missing.slice(0, 5)))
	var fmt_errors := 0
	for d in ach.defs:
		var t: String = ach.title(d)
		var s: String = ach.description(d)
		if t.contains("%") or s.contains("%") or t == "" or s == "":
			fmt_errors += 1
	check(fmt_errors == 0, "every achievement title and description formats cleanly (%d bad)" % fmt_errors)
	var hidden := 0
	for d in ach.defs:
		if d.hidden:
			hidden += 1
	check(hidden == 0, "no hidden secret achievements left after the 2D purge (%d)" % hidden)
	# every stat the achievements read is incremented somewhere in the game scripts
	var src := ""
	for f in ["res://scripts/game_3d.gd", "res://scripts/save.gd", "res://scripts/journey.gd", "res://scripts/modes/run_tally.gd"]:
		if FileAccess.file_exists(f):
			src += FileAccess.get_file_as_string(f)
	var not_written := []
	for prefix in ach.stat_prefixes():
		if not src.contains(prefix):
			not_written.append(prefix)
	check(not_written.is_empty(), "every achievement stat is written by the game %s" % str(not_written))
	# and every stat is on one of the two lists: written by the game, or promised by a part that is built beside this one
	var orphans := []
	for d in ach.defs:
		if d.stat in ["known", "curiosities_read", "transitions_owned", "bases_owned", "relics_distinct"]:
			continue   # computed from the profile
		var promised: bool = ach.PROMISED.keys().any(func(k): return d.stat == k or (k.ends_with("_") and d.stat.begins_with(k)))
		if not promised and not ach.stat_prefixes().any(func(p): return d.stat.begins_with(p.replace("\"", ""))):
			orphans.append(d.stat)
	check(orphans.is_empty(), "no achievement reads a stat that nobody writes %s" % str(orphans.slice(0, 5)))
	# targets are reachable: below the theoretical maximum of each stat
	var cells: int = BoardScript.COLS * BoardScript.ROWS
	var bad := []
	for d in ach.defs:
		var st: String = d.stat
		if st.begins_with("combo_best_") and int(d.target) > cells:
			bad.append(d.id)
		if st.begins_with("journey_stars_") and int(d.target) > (3 if st == "journey_stars_duat" else 12):
			bad.append(d.id)
		if st == "journey_stages" and int(d.target) > 9:
			bad.append(d.id)
		if st == "relics_distinct" and int(d.target) > data.RELICS.size() + data.CURSED_RELICS.size():
			bad.append(d.id)
		if st.begins_with("ascension_") and int(st.substr(10, 1)) > data.ASCENSION_MAX:
			bad.append(d.id)
	check(bad.is_empty(), "every achievement target is reachable %s" % str(bad.slice(0, 5)))
	var rewards_ok := true
	for d in ach.defs:
		if int(d.reward) <= 0:
			rewards_ok = false
	check(rewards_ok, "every achievement gives gold")
	# those of gods nobody can play yet wait out of sight, by rule (2026-12-22), and so do the Journey ones while it is closed
	var save = root.get_node("Save")
	var shown: Array = ach.available_defs()
	var wrong := []
	var away := 0
	var closed := 0
	for d in ach.defs:
		var idle: bool = d.god != "" and not (d.god in data.ACTIVE_GOD_IDS)
		var journey: bool = (String(d.family) == "stars" or String(d.family) == "stages") and not bool(data.JOURNEY_OPEN)
		away += int(idle)
		closed += int(journey)
		if (idle or journey) == (d in shown):
			wrong.append(d.id)
	check(wrong.is_empty() and away == 144 and closed == 24, "only what can be earned today is listed: %d of %d %s" % [shown.size(), ach.defs.size(), wrong.slice(0, 5)])
	check(shown.filter(func(d): return d.family == "ascension").size() == 12, "the 12 of Ascension stay listed")
	var isis: Dictionary = ach.defs.filter(func(d): return d.god == "isis")[0]
	save.stats[isis.stat] = int(isis.target)
	ach.check()
	check(not ach.is_unlocked(isis.id), "a hidden one is not announced")
	save.achievements = {isis.id: 1, "gone_from_the_game": 1}
	check(ach.available(isis) and ach.unlocked_count() == 1, "one already earned shows and counts; ids that left the game do not")
	save.achievements = {}
	save.stats = {}
	var menu = load("res://scripts/menu.gd").new()
	var listed := 0
	for f in menu.ACH_FILTERS:
		menu.ach_filter = f[0]
		listed += menu._ach_filtered().size()
	check(listed == ach.available_defs().size(), "the filters of the menu add up to the counter (%d)" % listed)
	menu.free()
	check(loc.text_in("pt_BR", "SET_PILLAR_STYLE") == "Pilares" and loc.text_in("en", "SET_PILLAR_STYLE") == "Pillars", "the pillars are no longer a test")


# ---------------- localization ----------------

func test_locale(loc) -> void:
	var keys := {}
	for k in loc.keys():
		keys[k] = true
	var empty := []
	for k in loc.keys():
		if loc.text_in("en", k) == "" or loc.text_in("pt_BR", k) == "":
			empty.append(k)
	check(empty.is_empty(), "every CSV key has English and Portuguese text %s" % str(empty.slice(0, 5)))
	# every literal tr("KEY") in the scripts exists in the CSV
	var used := {}
	var re := RegEx.create_from_string("tr\\(\"([A-Z0-9_]+)\"\\)")
	var dir := DirAccess.open("res://scripts")
	for f in dir.get_files():
		if f.ends_with(".gd"):
			for m in re.search_all(FileAccess.get_file_as_string("res://scripts/" + f)):
				used[m.get_string(1)] = true
	var unknown := []
	for k in used:
		if not keys.has(k):
			unknown.append(k)
	check(unknown.is_empty(), "every tr() key used in the scripts exists %s" % str(unknown))
	# data-driven keys (gods, relics, symbols)
	var data = root.get_node("Data")
	var data_keys := []
	check(data.GOD_IDS == ["ra", "isis", "anubis", "set", "sobek", "horus"] and data.ACTIVE_GOD_IDS == ["ra", "anubis", "set"] and data.STORY_GOD_IDS == ["ra", "anubis"],
		"six gods have art; Ra, Anubis and Set are the playable ones and the story still tells Ra and Anubis")
	for g in data.GOD_IDS:
		data_keys.append("GOD_%s_NAME" % g.to_upper())
		data_keys.append("GOD_%s_TITLE" % g.to_upper())
	for r in data.RELICS + data.CURSED_RELICS:
		data_keys.append("RELIC_%s_NAME" % r.id.to_upper())
		data_keys.append("RELIC_%s_DESC" % r.id.to_upper())
	for s in data.SYMBOLS:
		data_keys.append("SYMBOL_" + s.to_upper())
	var miss := []
	for k in data_keys:
		if not keys.has(k):
			miss.append(k)
	check(miss.is_empty(), "every data text key exists %s" % str(miss.slice(0, 5)))
	var animated := 0
	for r in data.RELICS + data.CURSED_RELICS:
		if Art.relic_anim(r.id) != null:
			animated += 1
	check(animated == 14, "14 relics have an animated badge (%d)" % animated)
	check(bool(root.get_node("Settings").get_value("relic_anim")), "animated relic icons are on by default")
	root.get_node("Settings").set_value("relic_anim", false)
	check(not Art._relic_anim_on(), "turning the setting off stops the animated badges")
	root.get_node("Settings").set_value("relic_anim", true)
	check(Art._relic_anim_on(), "turning the setting back on restores them")
	check(loc.resolve("en") == "en" and loc.resolve("pt_BR") == "pt_BR", "explicit language choice is kept")
	check(loc.resolve("auto") in loc.SUPPORTED, "auto language resolves to a supported locale (%s)" % loc.resolve("auto"))
	loc.apply("pt_BR")
	check(TranslationServer.translate("PAUSE_TITLE") == "PAUSA", "switching to Portuguese re-labels the text")
	loc.apply("en")
	check(TranslationServer.translate("PAUSE_TITLE") == "PAUSED", "switching back to English")


# ---------------- settings ----------------

func test_settings(settings, loc) -> void:
	check(settings.path == "user://test_settings.cfg", "tests use their own settings file")
	settings.set_value("volume_music", 0.25)
	var bus := AudioServer.get_bus_index("Music")
	check(bus >= 0 and absf(db_to_linear(AudioServer.get_bus_volume_db(bus)) - 0.25) < 0.01, "music volume reaches the Music bus")
	settings.set_value("shake", 0.5)
	settings.set_value("reduce_motion", "off")
	check(absf(settings.shake_scale() - 0.5) < 0.001, "shake intensity scales trauma")
	settings.set_value("reduce_motion", "on")
	check(settings.shake_scale() == 0.0, "reduce motion turns shake off")
	settings.set_value("battery_saver", true)
	check(Engine.max_fps == 30, "battery saver caps at 30 FPS")
	settings.set_value("battery_saver", false)
	settings.set_value("fps", 60)
	check(Engine.max_fps == 60, "60 FPS restored")
	settings.set_value("language", "pt_BR")
	check(loc.current == "pt_BR", "language setting applies at once")
	settings.set_value("language", "en")
	var cf := ConfigFile.new()
	check(cf.load(settings.path) == OK and float(cf.get_value("settings", "volume_music")) == 0.25, "settings persist to disk")
	settings.reset_to_defaults()
	check(float(settings.get_value("volume_music")) == 0.7, "reset restores the defaults")


# ---------------- save ----------------

func test_save(save, data, ach) -> void:
	check(save.path == "user://test_save.json", "tests use their own save file")
	# v1 profile with the old relic list: the field is ignored and the rest loads
	var v1 := {"coins": 123, "best": 900, "unlocked": ["pena_maat", "cetro_was", "coroa_dupla"], "runs": 4,
		"total_score": 5000}
	save.write_atomic(save.path, JSON.stringify(v1))
	save.load_data()
	check(save.coins == 123 and not save.to_dict().has("unlocked"),
		"an old relic list loads without error and is dropped")
	check(save.stat("runs") == 4 and save.stat("score_total") == 5000, "v1 counters seed the lifetime stats")
	check(not FileAccess.file_exists(save.path + ".tmp"), "atomic write leaves no temp file")
	# a run record feeds the stats and the achievements (targets rebalanced: no instant first-run unlocks)
	save.reset_progress()
	var gold_before: int = save.coins
	save.record_run(9000, 8, "anubis", 6, 99, false)
	check(save.stat("score_best_endless_anubis") == 9000 and save.stat("phase_best_anubis") == 8, "run record writes the best score and phase")
	var news: Array = ach.check()
	var ids := []
	for d in news:
		ids.append(d.id)
	check(ids.has("score_endless_anubis_3") and ids.has("phase_anubis_4"), "achievements unlock from the stats")
	check(not ids.has("runs_1") and ach.get_def("altar_1").is_empty(), "a single run no longer unlocks the first runs tier; the altar family is gone")
	check(save.coins > gold_before, "unlocked achievements credit gold")
	check(ach.check().is_empty(), "an achievement unlocks only once")
	for i in 4:
		save.record_run(10, 1, "anubis", 1, 200 + i, false)
	var later: Array = ach.check()
	var later_ids := []
	for d in later:
		later_ids.append(d.id)
	check(later_ids.has("runs_1"), "the first runs tier unlocks on the 5th run")
	save.record_run(500, 1, "ra", 1, 1, true)
	check(save.stat("daily_played") == 1 and save.daily_streak == 1, "daily run counts and starts a streak")
	save.reset_progress()
	check(save.stats.is_empty() and save.achievements.is_empty(), "reset progress clears stats and achievements")


# ---------------- board: Apep's scales ----------------

func make():
	var b = BoardScript.new()
	b.rng.seed = 11
	b._empty_grid()
	b.rise_speed = 0.0
	return b


func run_for(b, secs: float) -> void:
	var t := 0.0
	while t < secs:
		b.step(DT)
		t += DT


func place(b, r: int, c: int, t: int, sp: String = "") -> void:
	b.grid[r][c] = b.new_block(t)
	b.grid[r][c].sp = sp


func fill_no_match(b, from_row: int) -> void:
	for r in range(from_row, b.ROWS):
		for c in b.COLS:
			place(b, r, c, (r + 2 * c) % 5)


func test_scales() -> void:
	var b = make()
	place(b, 11, 0, 1); place(b, 11, 1, 1); place(b, 11, 2, 1, "scale"); place(b, 11, 3, 4)
	check(b.find_matches().is_empty(), "a scale never completes a match")
	check(not b.try_swap(11, 2) and not b.try_swap(11, 1), "a scale never trades places with a block")
	b.grid[11][3] = null
	check(b.try_swap(11, 2) and b.grid[11][3].sp == "scale" and b.grid[11][2] == null,
		"a scale slides into the empty cell beside it")
	b.free()
	var b2 = make()
	place(b2, 11, 0, 2); place(b2, 11, 1, 2); place(b2, 11, 2, 2); place(b2, 11, 3, 4, "scale")
	var cracked := []
	b2.scales_cracked.connect(func(n, _c): cracked.append(n))
	b2.step(DT)
	run_for(b2, BoardScript.CLEAR_TIME + 2 * BoardScript.CLEAR_STAGGER + 0.1)
	check(cracked == [1] and b2.grid[11][3] != null and b2.grid[11][3].sp == "", "a match next to a scale cracks it into a tile")
	b2.free()
	var b3 = make()
	fill_no_match(b3, 8)
	var n: int = b3.drop_scales(3)
	check(n == 3 and b3.scale_count() == 3, "Apep drops 3 scales on the stack")
	b3.free()
