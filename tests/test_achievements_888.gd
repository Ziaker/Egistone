extends SceneTree
## The 926 achievements (888 until Horus, 2026-12-23; the 10 of the Altar left on 2026-12-26) (docs/settings-and-app-basics.md §5): the table of families, each one reached by its own stat, the
## counters written by a real run (scripts/modes/run_tally.gd), old profiles, bursts, and the list drawn on demand.
## Run:
##   godot --headless --path . -s res://tests/test_achievements_888.gd -- --fresh

const TABLE := {"score_endless": 72, "score_daily": 72, "score_total": 24, "chain": 48, "combo": 36, "cleared": 72, "stars": 15,
	"stages": 9, "scales": 16, "relics_distinct": 10, "relics_picked": 16, "phase": 60, "streak": 12, "daily_played": 12,
	"runs": 20, "gold": 20, "ascension": 12,
	"blocks": 105, "spell": 80, "drawings": 10, "sequence": 9, "matches": 12, "chain_mode": 18, "boss": 8, "boss_god": 12,
	"boss_endless": 6, "boss_clean": 6, "daily_star": 3, "daily_stars": 10, "daily_perfect": 5, "daily_boss": 6, "modifier": 15,
	"shop_visits": 9, "shop_bought": 9, "shop_card": 11, "curiosities": 6, "transitions": 3, "bases": 4, "synergy": 3,
	"synergies": 5, "cursed": 10, "deep": 14, "known": 7, "hours": 8, "ascension_deep": 6}

var passes := 0
var fails := 0
var ach: Node
var save: Node
var data: Node


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_achievements_888")
		quit(2))
	_run.call_deferred()


func _blank() -> void:
	save._reset_fields()


func _run() -> void:
	await process_frame
	ach = root.get_node("Achievements")
	save = root.get_node("Save")
	data = root.get_node("Data")
	_test_table()
	_test_each_family()
	_test_old_profile()
	await _test_counters()
	await _test_burst()
	await _test_list()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_table() -> void:
	var by := {}
	var idle := 0
	for d in ach.defs:
		by[d.family] = int(by.get(d.family, 0)) + 1
		idle += int(d.god != "" and not d.god in data.ACTIVE_GOD_IDS)
	var wrong := []
	for f in TABLE:
		if int(by.get(f, 0)) != TABLE[f]:
			wrong.append("%s %d" % [f, by.get(f, 0)])
	check(wrong.is_empty() and by.size() == TABLE.size(), "every family has the count of the table %s" % str(wrong))
	check(ach.defs.size() == 926 and ach.TOTAL == 926, "926 in all (%d)" % ach.defs.size())
	check(idle == 144 and ach.available_defs().size() == 758, "144 wait for the three gods nobody can play yet and 24 Journey ones wait for the Journey")
	var ids := {}
	var names := {}
	var twice := []
	for lang in ["en", "pt_BR"]:
		root.get_node("Locale").apply(lang)
		names.clear()
		for d in ach.defs:
			ids[d.id] = true
			var both: String = ach.title(d) + "|" + ach.description(d)
			if names.has(both) or both.contains("ACH_") or both.contains("MOD_") or both.contains("%"):
				twice.append(both)
			names[both] = true
	check(ids.size() == 926 and twice.is_empty(), "no two alike, no raw key, in both languages %s" % str(twice.slice(0, 4)))
	# tiers climb, and gold follows 10 + 5 * tier
	var bad := []
	for st in ach._by_stat:
		var last := 0
		for d in ach._by_stat[st]:
			if int(d.target) <= last:
				bad.append(d.id)
			last = int(d.target)
	for d in ach.defs:
		if int(d.reward) != 10 + 5 * int(d.tier) or int(d.tier) < 1 or int(d.tier) > 24:
			bad.append(d.id)
	check(bad.is_empty(), "targets climb and rewards are 10 + 5 x tier %s" % str(bad.slice(0, 5)))
	check(ach.PLAYED_GODS == data.STORY_GOD_IDS, "the new families follow the gods the story tells (the list the 926 were counted with)")
	var spells := []
	for g in data.STORY_GOD_IDS:
		spells.append_array(data.spell_order(g))
	var cursed_ids: Array = data.CURSED_RELICS.map(func(r): return r.id)
	check(ach.SPELLS == spells and ach.SYNERGY_IDS == data.SYNERGIES.map(func(s): return s.id) and ach.CURSES == ["red_crown_of_set", "restless_sands"]
		and ach.CURSES.all(func(id): return id in cursed_ids),
		"spells, synergies and cursed relics are the ones of the game (the 3 new cursed relics have no achievements)")
	check(ach.SHOP_CARDS == load("res://scripts/ui/shop_catalog.gd").CARDS.map(func(c): return c.id), "and so are the cards of the shop")
	check(ach.CURIOSITIES[-1] == load("res://scripts/transitions/facts_data.gd").ALL.size() and ach.BASES[-1] == save.BASE_IDS.size()
		and ach.TRANSITIONS[-1] == load("res://scripts/transitions/trans_data.gd").ALL.size(), "curiosities match what exists; transitions and bases stop at what exists")
	var most: int = data.RELICS.size() + data.CURSED_RELICS.size() + spells.size() + ach.BLOCKS.size()
	check(ach.KNOWN[-1] <= most, "the Book of Thoth can be filled (%d of %d)" % [ach.KNOWN[-1], most])


## One stat at a time on an empty profile: just under each target the achievement stays locked, at the target it opens.
func _test_each_family() -> void:
	var stuck := []
	var early := []
	for d in ach.available_defs():
		_blank()
		_give(d.stat, int(d.target) - 1)
		ach.check()
		if ach.is_unlocked(d.id):
			early.append(d.id)
		_give(d.stat, int(d.target))
		ach.check()
		if not ach.is_unlocked(d.id):
			stuck.append(d.id)
	check(stuck.is_empty(), "each of the %d listed opens when its stat gets there %s" % [ach.available_defs().size(), str(stuck.slice(0, 5))])
	check(early.is_empty(), "and not one step before %s" % str(early.slice(0, 5)))
	_blank()


func _give(stat: String, n: int) -> void:
	match stat:
		"relics_distinct", "known":
			for i in n:
				save.stats["relic_seen_%d" % i] = 1
		"curiosities_read":
			save.seen_curiosities = range(n)
		"transitions_owned":
			save.unlocked_transitions = range(n)
		"bases_owned":
			save.unlocked_bases = range(n)
		_:
			save.stats[stat] = n


## A save written before the 888: the new counters start from what it already tells, once and without announcements.
func _test_old_profile() -> void:
	var heard := []
	var hear := func(d): heard.append(d.id)
	ach.unlocked.connect(hear)
	_blank()
	var d: Dictionary = save.to_dict()
	d.erase("ach_rev")
	d.stats = {"coin_blocks": 120, "rocks_broken": 30, "scales_cracked": 12, "phase_best_ra": 11, "relic_seen_hourglass": 1, "runs": 3}
	d.history = [{"score": 1, "level": 3, "god": "ra", "chain": 5, "seed": 1, "daily": false}, {"score": 1, "level": 3, "god": "ra", "chain": 4, "seed": 1, "daily": true}]
	d.seen_curiosities = range(13).map(func(i): return "c%d" % i)
	save.write_atomic(save.path, JSON.stringify(d))
	save.load_data()
	check(save.ach_rev < save.ACH_REV, "an old profile is recognized")
	ach.check()
	check(heard.is_empty(), "nothing is announced for what an old profile already had (%d)" % heard.size())
	check(save.stat("blocks_coin") == 120 and save.stat("blocks_scale") == 42 and save.stat("phases_deep_ra") == 3
		and save.stat("chain_mode_endless") == 5 and save.stat("chain_mode_daily") == 4, "the counters start from the profile")
	check(ach.is_unlocked("blocks_coin_3") and ach.is_unlocked("deep_ra_2") and ach.is_unlocked("curiosities_2") and save.coins > d.coins, "and what they reach is paid")
	save.load_data()
	check(save.ach_rev == save.ACH_REV, "it happens once: the save remembers")
	save.stat_max("seq_best", 4)
	ach.check()
	check(heard == ["sequence_1"], "from then on each one is announced %s" % str(heard))
	ach.unlocked.disconnect(hear)
	_blank()


func _new_game(god: String, stage := ""):
	var game = load("res://scripts/game_3d.gd").new(god, false, {}, stage)
	game.probe_lock = true
	root.add_child(game)
	await _wait(0.5)
	game.skip_intro()
	game.set_process(false)
	game.board.set_process(false)
	return game


## The counters are written by the game itself.
func _test_counters() -> void:
	_blank()
	var game = await _new_game("ra")
	var board = game.board
	var tally = game.run_tally
	tally._process(0.0)
	var B = load("res://scripts/board.gd")
	# every kind of special block destroyed by a spell
	board._empty_grid()
	var kinds := ["sand", "seal", "ink", "metal", "mummy", "gold", "coin", "wild", "radiant", "chameleon"]
	var cells := []
	for i in kinds.size():
		var b = board.new_block(i % 5)
		b.sp = kinds[i]
		b.hits = 3 if kinds[i] == "chameleon" else 0   # its last life
		cells.append(Vector2i(i % B.COLS, B.ROWS - 1 - i / B.COLS))
		board.grid[cells[-1].y][cells[-1].x] = b
	board.destroy_cells(cells, "line_cut", false)
	for i in 90:
		board._update_clears(1.0 / 60.0)
	var missed := kinds.filter(func(k): return save.stat("blocks_" + k) != 1)
	check(missed.is_empty(), "each kind destroyed counts once %s" % str(missed))
	check(save.stat("matches") == 0, "a spell is not a match")
	# by hand: the rock, the mummies; and a rock cracked open
	board._empty_grid()
	for i in 4:
		var b = board.new_block(i)
		b.sp = ["scale", "mummy", "mummy", "scale"][i]
		b.fire = i == 2
		board.grid[B.ROWS - 1][i] = b
	for i in 10:
		for c in 3:
			board.tap_rock(Vector2i(c, B.ROWS - 1))
			board.tap_mummy(Vector2i(c, B.ROWS - 1))
	board._crack(board.grid[B.ROWS - 1][3])
	check(save.stat("blocks_scale") == 2 and save.stat("rocks_broken") == 1, "rocks count broken or cracked open")
	check(save.stat("blocks_mummy") == 2 and save.stat("blocks_mummyblue") == 1, "red and blue mummies count apart")
	# a real match with a wildcard, made by the player
	board._empty_grid()
	for c in 3:
		board.grid[B.ROWS - 1][c] = board.new_block(1)
	board.grid[B.ROWS - 1][1].sp = "wild"
	board._pending_move = true
	board._resolve_wildcards()
	board._start_matches()
	check(save.stat("matches") == 1 and save.stat("blocks_wild") == 2, "a match and its wildcard")
	check(save.stat("seq_best") == 1 and save.stat("chain_mode_endless") == 1, "the sequence and the chain of the mode")
	# spells, drawings
	for id in game.spells.order:
		game.spells._consume(id)
	game.spells.aiming_spell = "line_cut"
	game.spells.commit_aim("line_cut")
	game.spells._pay("line_cut")
	check(save.stat("spell_cast_line_cut") == 2 and save.stat("spell_cast_sun_beam") == 1, "a cast counts once, when its charge is spent")
	game._award_drawing_grade("perfect", Vector2(360, 600), false)
	game._award_drawing_grade("good", Vector2(360, 600), false)
	check(save.stat("drawings_perfect") == 1, "only the PERFECT drawings")
	# relics and phases
	game.relics = ["papyrus_scroll", "red_crown_of_set"]
	tally._process(0.0)
	check(save.stat("synergies_made") == 0 and save.stat("cursed_phase_red_crown_of_set") == game.phase, "a cursed relic is followed from the phase it was taken in")
	game.relics.append("was_scepter")
	tally._process(0.0)
	tally._process(0.0)
	check(save.stat("synergies_made") == 1 and save.stat("synergy_rhythm_of_the_nile") == 1, "a synergy counts once a run")
	game.phase = 10
	tally._process(0.0)
	check(save.stat("cursed_phase_red_crown_of_set") == 10 and save.stat("phases_deep_ra") == 2, "two phases past the 8th, under the curse")
	# bosses
	tally.boss_won()
	game.ad_continue_used = true
	tally.boss_won()
	check(save.stat("boss_wins_endless") == 2 and save.stat("boss_wins_clean") == 1, "a continue is not a clean victory")
	game.queue_free()
	await process_frame
	# a resumed run does not count again what it had
	_blank()
	game = await _new_game("anubis")
	game.phase = 12
	game.relics = ["papyrus_scroll", "was_scepter", "restless_sands"]
	var again = load("res://scripts/modes/run_tally.gd").new()
	again.game = game
	again._process(0.0)
	check(save.stat("phases_deep_anubis") == 0 and save.stat("synergies_made") == 0, "a resumed run starts from where it was")
	again.free()
	game.queue_free()
	await process_frame
	game = await _new_game("ra", load("res://scripts/journey.gd").stages()[0].id)
	check(game.run_tally.mode() == "journey", "the Journey has its own chain")
	game.queue_free()
	await process_frame
	_blank()


## Many at once never cover the game: one carving at a time on the pillar, few waiting, the rest in the ribbons of the results.
func _test_burst() -> void:
	var game = await _new_game("ra")
	for i in 25:
		game._on_achievement(ach.defs[i])
	check(game.wall_carving.queue.size() == 3 and game.run_achievements.size() == 25, "25 at once: one on the pillar, 3 waiting, all in the ribbons")
	game.queue_free()
	await process_frame


func _test_list() -> void:
	_blank()
	save.stats["blocks_sand"] = 200
	save.stats["runs"] = 11
	save.stats["scales_cracked"] = 7
	ach.check()
	save.stats.erase("gold_total")
	var near: Array = ach.closest(3).map(func(d): return d.id)
	check(near == ["runs_2", "blocks_sand_3", "scales_1"], "the three closest, one per stat %s" % str(near))
	var menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await process_frame
	menu.stack = ["achievements"]
	var listed := 0
	var slowest := 0
	for f in menu.ACH_FILTERS:
		menu.ach_filter = f[0]
		var t := Time.get_ticks_usec()
		menu._show(menu._build_achievements(), false)
		slowest = maxi(slowest, Time.get_ticks_usec() - t)
		await process_frame
		await process_frame
		var rows = menu.ach_list.get_child(0)
		listed += rows.defs.size()
		var bad := ""
		var sc: ScrollContainer = menu.ach_list.get_parent()
		if rows.get_child_count() > 12:
			bad = "%d slabs" % rows.get_child_count()
		for at in [0, 700, 5000, 999999]:
			sc.scroll_vertical = at
			await process_frame
			var seen: Array = rows.shown()
			var top := floori(sc.scroll_vertical / rows.PITCH)
			var end := mini(rows.defs.size(), ceili((sc.scroll_vertical + sc.size.y) / rows.PITCH))
			for i in range(top, end):
				if not rows.defs[i] in seen:
					bad = "row %d missing at %d" % [i, at]
		var empty_ok: bool = rows.defs.is_empty() and f[0] == "journey"
		check((rows.defs.size() > 0 or empty_ok) and bad == "", "filter %s: %d rows, always drawn where the scroll is %s" % [f[0], rows.defs.size(), bad])
	check(listed == ach.available_defs().size(), "the filters add up to the counter (%d)" % listed)
	print("     slowest filter: %.1f ms" % (slowest / 1000.0))
	check(slowest < 250000, "a filter opens at once")
	menu.queue_free()
	await process_frame
