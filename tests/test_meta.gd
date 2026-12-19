extends SceneTree
## Meta tests: achievements (exactly 870), localization, settings, save migration, Apep's scales,
## new gods' powers and items. Run:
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
	test_new_items()
	test_new_powers()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


# ---------------- achievements ----------------

func test_achievements(ach, loc, data) -> void:
	check(ach.defs.size() == 870, "exactly 870 achievements (%d)" % ach.defs.size())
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
			if a is String and a.begins_with("@") and not keys.has(a.substr(1)):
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
	check(hidden == 49, "49 secret achievements (%d)" % hidden)
	# every stat the achievements read is incremented somewhere in the game scripts
	var src := ""
	for f in ["res://scripts/game.gd", "res://scripts/save.gd", "res://scripts/journey.gd"]:
		if FileAccess.file_exists(f):
			src += FileAccess.get_file_as_string(f)
	var not_written := []
	for prefix in ach.stat_prefixes():
		if not src.contains(prefix):
			not_written.append(prefix)
	check(not_written.is_empty(), "every achievement stat is written by the game %s" % str(not_written))
	# targets are reachable: below the theoretical maximum of each stat
	var cells: int = BoardScript.COLS * BoardScript.ROWS
	var bad := []
	for d in ach.defs:
		var st: String = d.stat
		if st.begins_with("combo_best_") and int(d.target) > cells:
			bad.append(d.id)
		if st.begins_with("journey_stars_") and int(d.target) > 12:
			bad.append(d.id)
		if st == "journey_stages" and int(d.target) > 33:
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
	# data-driven keys (gods, items, relics, symbols)
	var data = root.get_node("Data")
	var data_keys := []
	for g in data.GOD_IDS:
		data_keys.append("GOD_%s_NAME" % g.to_upper())
		data_keys.append("GOD_%s_TITLE" % g.to_upper())
		if data.has_power(g):
			for pat in ["POWER_%s_NAME", "POWER_%s_DESC"]:
				data_keys.append(pat % g.to_upper())
		if data.has_passive(g):
			data_keys.append("PASSIVE_%s" % g.to_upper())
	check(data.ITEMS["anubis"].is_empty() and not data.has_power("anubis") and not data.has_passive("anubis")
		and data.symbol_info("anubis").is_empty() and data.pick_item("anubis", 5, RandomNumberGenerator.new()) == "",
		"Anubis is zeroed: no power, passive or items")
	for id in data.all_item_ids():
		data_keys.append("ITEM_%s_NAME" % id.to_upper())
		data_keys.append("ITEM_%s_DESC" % id.to_upper())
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
	check(animated == 15, "15 relics have an animated badge (%d)" % animated)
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
	# v1 profile with Portuguese relic ids migrates to v2
	var v1 := {"coins": 123, "best": 900, "unlocked": ["pena_maat", "cetro_was", "coroa_dupla"], "runs": 4,
		"total_score": 5000}
	save.write_atomic(save.path, JSON.stringify(v1))
	save.load_data()
	check(save.coins == 123 and save.unlocked.has("feather_of_maat") and save.unlocked.has("was_scepter")
		and save.unlocked.has("double_crown"), "v1 save migrates relic ids to English")
	check(save.stat("runs") == 4 and save.stat("score_total") == 5000, "v1 counters seed the lifetime stats")
	check(not FileAccess.file_exists(save.path + ".tmp"), "atomic write leaves no temp file")
	# a run record feeds the stats and the achievements (targets rebalanced: no instant first-run unlocks)
	save.reset_progress()
	var gold_before: int = save.coins
	save.record_run(9000, 8, "horus", 6, 99, false)
	check(save.stat("score_best_endless_horus") == 9000 and save.stat("phase_best_horus") == 8, "run record writes the best score and phase")
	var news: Array = ach.check()
	var ids := []
	for d in news:
		ids.append(d.id)
	check(ids.has("score_endless_horus_3") and ids.has("phase_horus_4"), "achievements unlock from the stats")
	check(not ids.has("runs_1") and not ids.has("altar_1"), "a single run no longer unlocks the first runs/altar tiers")
	check(save.coins > gold_before, "unlocked achievements credit gold")
	check(ach.check().is_empty(), "an achievement unlocks only once")
	for i in 4:
		save.record_run(10, 1, "horus", 1, 200 + i, false)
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
	place(b, 11, 0, 1); place(b, 11, 1, 1); place(b, 11, 2, 1, "scale")
	check(b.find_matches().is_empty(), "a scale never completes a match")
	check(not b.try_swap(11, 2), "a scale cannot be swapped")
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
	check(b3.crack_all_scales() == 3 and b3.scale_count() == 0, "Thoth cracks every scale")
	b3.free()
	var b4 = make()
	fill_no_match(b4, 6)
	b4.grid[8][2].sp = "scale"
	var hit: int = b4.apply_item("flame", Vector2i(2, 8))
	check(hit == 8 and b4.grid[8][2].sp == "", "an item hit cracks a scale instead of destroying it (%d)" % hit)
	b4.free()


func test_new_items() -> void:
	var cases := {"falcon_feather": 6, "spear": 6, "scribes_reed": 6, "yarn": 6, "flame": 9, "wedjat_eye": 11,
		"hot_breath": 12}
	for id in cases:
		var b = make()
		fill_no_match(b, 6)
		var n: int = b.apply_item(id, Vector2i(2, 8))
		check(n == cases[id], "%s clears %d tiles (%d)" % [id, cases[id], n])
		b.free()
	var b1 = make()
	fill_no_match(b1, 6)
	check(b1.apply_item("talon", Vector2i(2, 8)) == 12, "talon clears a 2x2 block and its neighbours")
	b1.free()
	var b2 = make()
	fill_no_match(b2, 6)
	var diag: int = b2.apply_item("sets_bolt", Vector2i(2, 8))
	check(diag >= 4, "set's bolt clears a diagonal (%d)" % diag)
	b2.free()
	var b3 = make()
	fill_no_match(b3, 6)
	var t: int = b3.grid[8][2].t
	var same: int = b3._cells_of_type(t).size()
	check(b3.apply_item("red_sand", Vector2i(2, 8)) == same, "red sand clears every tile of the tapped symbol")
	b3.free()
	var b4 = make()
	fill_no_match(b4, 6)
	var rare: int = b4.rarest_symbol()
	var rare_n: int = b4._cells_of_type(rare).size()
	check(b4.apply_item("feline_gaze", Vector2i(0, 0)) == rare_n, "feline gaze clears the rarest symbol")
	b4.free()
	var b5 = make()
	fill_no_match(b5, 6)
	check(b5.apply_item("crescent_moon", Vector2i(0, 0)) == 1 and b5.rise_pause >= 6.0, "crescent moon freezes the rise 6 s")
	b5.free()
	var b6 = make()
	fill_no_match(b6, 6)
	check(b6.apply_item("whirlwind", Vector2i(0, 0)) == 24, "whirlwind shuffles the top 4 rows")
	b6.free()
	var b7 = make()
	fill_no_match(b7, 6)
	check(b7.apply_item("ibis", Vector2i(0, 0)) == 4, "ibis without scales clears 4 top tiles")
	b7.free()
	var b8 = make()
	fill_no_match(b8, 6)
	check(b8.apply_item("sistrum", Vector2i(2, 8)) == 4, "sistrum converts 4 neighbours")
	b8.free()


func test_new_powers() -> void:
	var b = make()
	fill_no_match(b, 6)
	for r in range(3, 6):
		place(b, r, 4, (r + 8) % 5)
	check(b.power_clear_tallest(2) == 9 + 6, "Horus clears the two tallest columns")
	b.free()
	var b2 = make()
	fill_no_match(b2, 4)
	check(b2.power_roar(12) == 12, "Sekhmet's roar clears 12 tiles in the upper half")
	b2.free()
	var b3 = make()
	fill_no_match(b3, 4)
	var n: int = b3.power_storm()
	check(n > 0 and n <= 24, "Set's storm shuffles the upper half and clears two symbols (%d)" % n)
	b3.free()
