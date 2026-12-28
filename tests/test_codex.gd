extends SceneTree
## Tests for the scribe's archive: Codex entries, Data-driven numbers, unseen rule, tabs, and empty Statistics.
## Run: godot --headless --path . -s res://tests/test_codex.gd -- --fresh

var Entries
var Archive
var NiloRef
const SpellCtl := preload("res://scripts/spells/spell_controller.gd")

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


func _reset_save() -> void:
	var save = root.get_node("Save")
	var settings = root.get_node("Settings")
	save.path = "user://test_codex_save.json"
	save.run_path = "user://test_codex_run.json"
	save._reset_fields()
	settings.path = "user://test_codex_settings.cfg"
	settings.values = settings.DEFAULTS.duplicate(true)
	for p in [save.path, save.run_path, settings.path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _has_raw_key(s: String) -> bool:
	return s.begins_with("CODEX_") or s.begins_with("SPELL_") or s.begins_with("RELIC_") or s.begins_with("BLOCK_")


func _run() -> void:
	await process_frame
	Entries = load("res://scripts/ui/codex_data.gd")
	Archive = load("res://scripts/ui/archive.gd")
	NiloRef = load("res://scripts/ui/nilo.gd")
	_reset_save()
	_test_entries_and_art()
	_test_numbers_from_data()
	_test_unseen_rule()
	await _test_tabs_and_empty_stats()
	await _test_finger_and_pictures()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_entries_and_art() -> void:
	var loc = root.get_node("Locale")
	for l in ["pt_BR", "en"]:
		loc.apply(l)
		var bad_text := []
		var bad_art := []
		for g in Entries.GROUPS:
			var list: Array = Entries.entries(g)
			check(not list.is_empty(), "%s group has entries in %s (%d)" % [g, l, list.size()])
			for e in list:
				for f in ["name", "tag", "what", "lore", "hint"]:
					var s := String(e.get(f, ""))
					if s == "" or _has_raw_key(s) or s.contains("%d") or s.contains("%s") or s.contains("%f"):
						bad_text.append("%s.%s=%s" % [e.id, f, s])
				var a: Dictionary = e.art
				match a.kind:
					"stone":
						if not ResourceLoader.exists(Entries.STONE % String(a.id)):
							bad_art.append(a.id)
					"god":
						if NiloRef.full(String(a.id)) == null:
							bad_art.append(a.id)
					"boss":
						if not ResourceLoader.exists("res://assets/ui/hud_b/reactions/%s_magia.png" % String(a.id)):
							bad_art.append(a.id)
		check(bad_text.is_empty(), "all Codex texts valid in %s %s" % [l, str(bad_text.slice(0, 5))])
		check(bad_art.is_empty(), "all Codex art exists in %s %s" % [l, str(bad_art.slice(0, 5))])
		var listed_boss: Array = Entries.entries("enemies").filter(func(e): return String(e.id).begins_with("boss_")).map(func(e): return String(e.id))
		var pictured_boss := []
		for g in Data.GOD_IDS:
			if Journey.CURSES.has(g) and ResourceLoader.exists("res://assets/ui/hud_b/reactions/%s_magia.png" % g):
				pictured_boss.append("boss_" + g)
		check(listed_boss == pictured_boss, "a boss is listed only when his picture exists in %s %s" % [l, str(listed_boss)])
		var bad_boss := []
		for e in Entries.entries("enemies"):
			if not String(e.id).begins_with("boss_"):
				continue
			for f in ["name", "tag", "what", "lore", "hint"]:
				var sb := String(e.get(f, ""))
				for key in ["CODEX_", "SPELL_", "RELIC_", "BLOCK_", "CURSE_"]:
					if sb.contains(key):
						bad_boss.append("%s.%s=%s" % [e.id, f, sb])
						break
		check(bad_boss.is_empty(), "no boss text shows a raw key in %s %s" % [l, str(bad_boss.slice(0, 5))])


	# every kind the board can create has its page (a missing picture would hide it in silence)
	var blind: Array = Entries.BLOCKS.filter(func(id): return not Entries.block_known(id) or not ResourceLoader.exists(Entries.STONE % id))
	check(blind.is_empty(), "every block of the game has its picture %s" % str(blind))
	for sp in Board.SHOP_SPS + ["chameleon"]:
		check(sp in Entries.BLOCKS, "the Codex knows the block %s by the name the board gives it" % sp)


func _test_numbers_from_data() -> void:
	var loc = root.get_node("Locale")
	loc.apply("en")
	var data = root.get_node("Data")
	var game_consts: Dictionary = (load("res://scripts/game_3d.gd") as Script).get_script_constant_map()
	var by_id := {}
	for g in Entries.GROUPS:
		for e in Entries.entries(g):
			by_id[String(e.id)] = e
	check(String(by_id["gold"].what).contains(str(int(game_consts.GOLD_PER_BLOCK))), "gold entry uses Data GOLD_PER_BLOCK")
	check(String(by_id["coin"].what).contains(str(int(game_consts.COIN_MIN))) and String(by_id["coin"].what).contains(str(int(game_consts.COIN_MAX))), "coin entry uses COIN_MIN/COIN_MAX")
	check(String(by_id["mummy"].what).contains(str(Board.MUMMY_HITS)) and String(by_id["mummy"].what).contains(str(int(Board.MUMMY_CYCLE))), "mummy entry uses Board.MUMMY_HITS/MUMMY_CYCLE")
	check(String(by_id["sand"].what).contains(str(Board.SAND_MOVES)), "sand entry uses Board.SAND_MOVES")
	check(String(by_id["seal"].what).contains(str(Board.SEAL_HITS)), "seal entry uses Board.SEAL_HITS")
	check(String(by_id["scale"].what).contains(str(Board.ROCK_HITS)), "scale entry uses Board.ROCK_HITS")
	check(String(by_id["lotus"].tag).contains(str(data.LOTUS_PHASE)), "lotus tag uses Data.LOTUS_PHASE")
	check(String(by_id["sun_beam"].what).contains(str(data.spell_def("sun_beam").cols[2])), "sun_beam entry uses Data cols")
	check(String(by_id["light_burst"].what).contains(str(data.spell_def("light_burst").ring_neighbors)), "light_burst uses Data ring_neighbors")
	check(String(by_id["apep"].tag).contains(str(data.APEP_FIRST_LEVEL)), "apep tag uses Data.APEP_FIRST_LEVEL")
	check(Entries.block_id({"sp": "mummy", "fire": true}) == "mummyblue", "block_id distinguishes blue mummy")
	check(Entries.block_id({"sp": "mummy", "fire": false}) == "mummy", "block_id maps red mummy")
	check(Entries.block_id({"t": 0, "walk": 1}) == "walk", "block_id maps walking mummy")
	check(Entries.block_id({"t": 0, "burn": true}) == "burn", "block_id maps burned block")


func _test_unseen_rule() -> void:
	_reset_save()
	var save = root.get_node("Save")
	check(not Entries.block_met("gold"), "unseen gold block starts hidden")
	check(not Entries.boss_met("anubis"), "unseen anubis boss starts hidden")
	check(not Entries.god_met("anubis"), "locked anubis starts hidden")
	var set_page: Dictionary = Entries.entries("gods").filter(func(e): return e.id == "set")[0]
	check(String(set_page.what) == String(Entries._tr("CODEX_HINT_GOD_SOON")) and String(set_page.hint) == String(set_page.what) and not bool(set_page.met),
		"Set is playable now, but the Codex still says he has not arrived")
	var data = root.get_node("Data")
	var codex_spells: Array = Entries.entries("spells").map(func(e): return e.id)
	var story_spells := []
	for g in data.STORY_GOD_IDS:
		story_spells.append_array(data.spell_order(g))
	check(codex_spells == story_spells and codex_spells.size() == 8 and not codex_spells.any(func(id): return id in data.SET_SPELL_ORDER),
		"the Codex lists the 8 spells of Ra and Anubis only")
	Entries.note_block({"t": 0, "sp": "gold"})
	check(save.stat("block_seen_gold") == 1 and Entries.block_met("gold"), "note_block unlocks gold block in Codex")
	Entries.note_boss("anubis")
	check(save.stat("boss_seen_anubis") == 1 and Entries.boss_met("anubis") and Entries.god_met("anubis"), "note_boss unlocks boss and god")
	var relic_id := String(data.RELICS[0].id)
	check(relic_id != "" and not Entries.relic_met(relic_id), "unseen relic starts hidden")
	var unseen_entry: Dictionary = Entries.entries("relics").filter(func(e): return String(e.id) == relic_id)[0]
	check(String(unseen_entry.hint) == String(Entries._tr("CODEX_HINT_RELIC")),
		"an unmet normal relic always shows the normal hint")
	save.stat_max("relic_seen_" + relic_id, 1)
	check(Entries.relic_met(relic_id), "relic_seen stat unlocks relic")


func _test_tabs_and_empty_stats() -> void:
	_reset_save()
	var menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await process_frame
	menu.stack = ["achievements"]
	menu.archive_tab = "achievements"
	menu._show(menu._build("achievements"), false)
	await process_frame
	var arch: Control = menu.screen.get_node_or_null("Archive")
	check(arch != null, "Archive hangs on achievements screen")
	check(arch.get_node_or_null("Tab_achievements") != null and arch.get_node_or_null("Tab_codex") != null and arch.get_node_or_null("Tab_stats") != null, "all 3 archive tabs exist")
	arch.show_tab("codex")
	await process_frame
	check(menu.archive_tab == "codex", "switched to Codex tab")
	check(menu.screen.find_child("Group_blocks", true, false) != null, "Codex renders group buttons")
	arch = menu.screen.get_node("Archive")
	arch.show_tab("stats")
	await process_frame
	check(menu.archive_tab == "stats", "switched to Statistics tab")
	check(menu.screen.find_child("Blank", true, false) != null, "empty profile shows empty note in Statistics")
	check(menu.screen.find_child("Bar_sun", true, false) != null, "symbol bar chart renders on empty profile")
	arch = menu.screen.get_node("Archive")
	arch.show_tab("achievements")
	await process_frame
	check(menu.archive_tab == "achievements", "switched back to Achievements tab")
	menu.free()


func _press(at: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = at
	ev.global_position = at
	root.push_input(ev, true)


## The tags answer to a finger where they are seen, a sideways swipe turns the page (and a scroll does not), the back button
## leaves, and the crayon cards keep the papers they paint (a texture nobody holds is painted as a white square).
func _test_finger_and_pictures() -> void:
	_reset_save()
	root.size = Vector2i(720, 1280)
	root.get_node("Settings").values["reduce_motion"] = "on"
	var save = root.get_node("Save")
	for k in ["boss_seen_anubis", "block_seen_scale"]:
		save.stats[k] = 1
	var menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await process_frame
	menu.stack = ["achievements"]
	menu._show(menu._build("achievements"), false)
	await process_frame
	for id in ["codex", "stats", "achievements", "codex"]:
		var b: Control = menu.screen.get_node("Archive/Tab_" + id)
		var at := b.get_global_rect().get_center() + Vector2(0, 14)
		_press(at, true)
		_press(at, false)
		await process_frame
		await process_frame
		check(menu.archive_tab == id, "a tap on the tag opens %s" % id)
	for move in [[Vector2(560, 800), Vector2(180, 815), "stats"], [Vector2(360, 1000), Vector2(330, 500), "stats"], [Vector2(180, 800), Vector2(560, 790), "codex"]]:
		_press(move[0], true)
		for k in 6:
			var ev := InputEventMouseMotion.new()
			ev.button_mask = MOUSE_BUTTON_MASK_LEFT
			ev.position = (move[0] as Vector2).lerp(move[1], (k + 1) / 6.0)
			ev.global_position = ev.position
			root.push_input(ev, true)
		_press(move[1], false)
		await process_frame
		await process_frame
		check(menu.archive_tab == move[2], "%s to %s leaves %s open" % [move[0], move[1], move[2]])
	var cards := 0
	var held := 0
	for g in ["spells", "enemies"]:
		menu.codex_group = g
		menu._show(menu._build("achievements"), false)
		await process_frame
		for n in menu.screen.find_children("*", "Control", true, false):
			if n.has_meta("papers"):
				cards += 1
				held += 1 if (n.get_meta("papers") as Dictionary).size() >= 3 else 0
	check(cards == 9 and held == cards, "the 8 spells and Apep hold the papers of their cards (%d of %d)" % [held, cards])
	menu.free()
