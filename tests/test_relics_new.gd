extends SceneTree
## New relics: Still Water, Mason's Chisel, Echo Sistrum and cursed Restless Sands.

const TIMEOUT_S := 60.0
const DT := 1.0 / 60.0
const BoardScript = preload("res://scripts/board.gd")

var passes := 0
var fails := 0
var game
var save
var data
var loc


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
	var killer := create_timer(TIMEOUT_S, true, false, true)
	killer.timeout.connect(_on_timeout)
	_run.call_deferred()


func _on_timeout() -> void:
	print("TIMEOUT: test_relics_new exceeded %.0f s" % TIMEOUT_S)
	quit(2)


func _run() -> void:
	await process_frame
	var settings: Node = root.get_node("Settings")
	save = root.get_node("Save")
	data = root.get_node("Data")
	loc = root.get_node("Locale")
	if save.path != "user://test_save.json" or save.run_path != "user://test_run.json" or settings.path != "user://test_settings.cfg":
		save.path = "user://test_save.json"
		save.run_path = "user://test_run.json"
		save._reset_fields()
		settings.path = "user://test_settings.cfg"
		settings.values = settings.DEFAULTS.duplicate(true)
		for p in [save.path, save.run_path, settings.path]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	await _wait(0.2)
	_test_data()
	_test_still_water()
	_test_masons_chisel()
	_test_echo_sistrum()
	_test_restless_sands()
	_test_offer()
	_test_djed_pillar_stacks()
	check(root.get_node("Achievements").defs.size() == 926, "achievements are exactly 926 (10 of the Altar left on 2026-12-26)")
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


## Djed Pillar (creator, 2026-12-21): +15% spell charge per copy, at most 3 copies; texts say "your spells".
func _test_djed_pillar_stacks() -> void:
	var old_relics: Array = game.relics.duplicate()
	game.relics = []
	game._recompute_relic_mods()
	check(game._relic_usable("djed_pillar"), "Djed Pillar is offered with 0 copies")
	for n in [1, 2, 3]:
		game.relics.append("djed_pillar")
		game._recompute_relic_mods()
		check(absf(game.spells.charge_mult - (1.0 + 0.15 * n)) < 0.001, "%d Djed copies charge x%.2f" % [n, 1.0 + 0.15 * n])
	check(not game._relic_usable("djed_pillar"), "Djed Pillar leaves the offer pool at 3 copies")
	game.relics = old_relics
	game._recompute_relic_mods()
	for id in ["djed_pillar", "ankh_amulet", "double_crown"]:
		check(not TranslationServer.translate("RELIC_%s_DESC" % id.to_upper()).contains("Rá") and not TranslationServer.translate("RELIC_%s_DESC" % id.to_upper()).contains("Ra's"), "%s text does not name Ra" % id)


func _make_board():
	var b = BoardScript.new()
	b.rng.seed = 5
	b._empty_grid()
	b.rise_speed = 0.0
	return b


func _set_relic(id: String) -> void:
	game.relics = []
	if id != "":
		game.relics.append(id)
	game._recompute_relic_mods()


func _test_data() -> void:
	var sw: Dictionary = data.relic("still_water")
	var mc: Dictionary = data.relic("masons_chisel")
	var es: Dictionary = data.relic("echo_sistrum")
	var rs: Dictionary = data.relic("restless_sands")
	check(sw.get("rarity", "") == "common" and bool(sw.get("stack", false))
		and is_equal_approx(float(sw.get("mods", {}).get("stop_time", 0.0)), 0.25),
		"still_water: common, stackable, +25% stop time")
	check(mc.get("rarity", "") == "common" and not bool(mc.get("stack", false))
		and int(mc.get("mods", {}).get("rock_hits", 0)) == 6
		and int(mc.get("mods", {}).get("mummy_hits", 0)) == 3
		and int(mc.get("mods", {}).get("seal_hits", 0)) == 4,
		"masons_chisel: common, non-stackable, rock 6, mummy 3, seal 4 taps")
	check(es.get("rarity", "") == "legendary" and not bool(es.get("stack", false))
		and bool(es.get("mods", {}).get("echo_sistrum", false)),
		"echo_sistrum: legendary, non-stackable, one wrong swap forgiven per Sequence")
	check(bool(rs.get("cursed", false)) and rs.get("rarity", "") == "legendary"
		and not bool(rs.get("stack", false))
		and is_equal_approx(float(rs.get("mods", {}).get("chain_bonus_mult", 0.0)), 2.0)
		and bool(rs.get("mods", {}).get("no_stop", false)),
		"restless_sands: cursed legendary, double chain bonus, no stop time")
	check(loc.text_in("en", "RELIC_STILL_WATER_NAME") == "Still Water"
		and loc.text_in("pt_BR", "RELIC_STILL_WATER_NAME") == "Água Parada"
		and loc.text_in("en", "RELIC_MASONS_CHISEL_NAME") == "Mason's Chisel"
		and loc.text_in("pt_BR", "RELIC_MASONS_CHISEL_NAME") == "Cinzel do Pedreiro"
		and loc.text_in("en", "RELIC_ECHO_SISTRUM_NAME") == "Echo Sistrum"
		and loc.text_in("pt_BR", "RELIC_ECHO_SISTRUM_NAME") == "Sistrum do Eco"
		and loc.text_in("en", "RELIC_RESTLESS_SANDS_NAME") == "Restless Sands"
		and loc.text_in("pt_BR", "RELIC_RESTLESS_SANDS_NAME") == "Areias Inquietas",
		"four relics have English and Portuguese names")


func _test_still_water() -> void:
	_set_relic("still_water")
	check(is_equal_approx(game.board.freeze_mult, 1.25), "still_water sets board stop multiplier to 1.25")
	var b = _make_board()
	b.freeze_mult = game.board.freeze_mult
	for c in 4:
		b.grid[11][c] = b.new_block(0)
	b.step(DT)
	check(absf(b.rise_pause - 0.5) < 0.01,
		"still_water makes a 4-tile combo stop the rise 25%% longer, held until settled (%.2f s)" % b.rise_pause)
	b.free()


func _test_masons_chisel() -> void:
	_set_relic("masons_chisel")
	check(game.board.rock_hits == 6 and game.board.mummy_hits == 3 and game.board.seal_hits == 4,
		"masons_chisel sets Apep rock to 6 taps, mummy to 3 and seal to 4")
	var b = _make_board()
	b.rock_hits = game.board.rock_hits
	b.grid[11][0] = b.new_block(1)
	b.grid[11][0].sp = "scale"
	for i in 5:
		b.tap_rock(Vector2i(0, 11))
	check(b.grid[11][0] != null and b.grid[11][0].hits == 5, "rock survives the first 5 taps")
	b.tap_rock(Vector2i(0, 11))
	check(b.grid[11][0] == null, "6th tap breaks the rock")
	# red mummy: 2 taps do not break it, the 3rd does
	b.mummy_hits = game.board.mummy_hits
	b.grid[11][1] = b.new_block(1)
	b.grid[11][1].sp = "mummy"
	for i in 2:
		b.tap_mummy(Vector2i(1, 11))
	check(b.grid[11][1] != null and int(b.grid[11][1].hits) == 2, "masons_chisel: mummy survives 2 taps")
	b.tap_mummy(Vector2i(1, 11))
	check(b.grid[11][1] == null, "masons_chisel: 3rd tap breaks the mummy")
	# seal: 3 taps do not break it, the 4th does
	b.seal_hits = game.board.seal_hits
	b.grid[11][2] = b.new_block(1)
	b.grid[11][2].sp = "seal"
	for i in 3:
		b.tap_seal(Vector2i(2, 11))
	check(b.grid[11][2] != null and int(b.grid[11][2].hits) == 3, "masons_chisel: seal survives 3 taps")
	b.tap_seal(Vector2i(2, 11))
	check(b.grid[11][2] == null, "masons_chisel: 4th tap breaks the seal")
	b.free()
	# without the relic: 4 taps do not break the mummy, 5 do; 5 do not break the seal, 6 do
	_set_relic("")
	check(game.board.mummy_hits == 5 and game.board.seal_hits == 6, "without the relic: mummy 5 taps, seal 6 taps")
	b = _make_board()
	b.grid[11][1] = b.new_block(1)
	b.grid[11][1].sp = "mummy"
	for i in 4:
		b.tap_mummy(Vector2i(1, 11))
	check(b.grid[11][1] != null and int(b.grid[11][1].hits) == 4, "mummy survives 4 taps without the relic")
	b.tap_mummy(Vector2i(1, 11))
	check(b.grid[11][1] == null, "5th tap breaks the mummy without the relic")
	b.grid[11][2] = b.new_block(1)
	b.grid[11][2].sp = "seal"
	for i in 5:
		b.tap_seal(Vector2i(2, 11))
	check(b.grid[11][2] != null and int(b.grid[11][2].hits) == 5, "seal survives 5 taps without the relic")
	b.tap_seal(Vector2i(2, 11))
	check(b.grid[11][2] == null, "6th tap breaks the seal without the relic")
	b.free()


func _test_echo_sistrum() -> void:
	_set_relic("echo_sistrum")
	game.score = 0
	game.phase = 1
	game.choosing_upgrade = false
	game.game_over = false
	game.seq_level = 3
	game.seq_timer = 1.2
	game.seq_forgiven = false
	game._on_move_failed()
	check(game.seq_level == 3 and is_equal_approx(game.seq_timer, 1.2) and game.seq_forgiven,
		"echo_sistrum: the first wrong swap keeps the Sequence and its timer (%d, %.2f s)" % [game.seq_level, game.seq_timer])
	game.board.last_clear_from_move = true
	game.board.last_clear_same_move = false
	game._on_cleared(3, 1, false, Vector2(300, 600), 0)
	check(game.seq_level == 4 and game.seq_forgiven,
		"echo_sistrum: a match in between raises the level and keeps the chance spent (%d)" % game.seq_level)
	game._on_move_failed()
	check(game.seq_level == 0 and not game.seq_forgiven,
		"echo_sistrum: the second wrong swap ends the Sequence (%d)" % game.seq_level)
	game.board.last_clear_from_move = true
	game.board.last_clear_same_move = false
	game._on_cleared(3, 1, false, Vector2(300, 600), 0)
	check(game.seq_level == 1 and not game.seq_forgiven,
		"echo_sistrum: a new player Sequence has its chance again (%d)" % game.seq_level)
	game.seq_timer = 1.0
	game._on_move_failed()
	check(game.seq_level == 1 and game.seq_forgiven,
		"echo_sistrum: the new Sequence forgives its first wrong swap (%d)" % game.seq_level)
	game._end_sequence()
	game.seq_level = 2
	game.seq_timer = 0.4
	game.seq_forgiven = false
	game.intro_active = false
	game.counting = false
	game._update_sequence(10.0)
	check(game.seq_level == 0 and not game.seq_forgiven,
		"echo_sistrum: the window running out ends the Sequence even with the chance unused (%d)" % game.seq_level)
	game.seq_level = 2
	game.seq_timer = 5.0
	game.seq_forgiven = false
	game.relics.clear()
	game._recompute_relic_mods()
	game._on_move_failed()
	check(game.seq_level == 0,
		"echo_sistrum: without the relic the first wrong swap ends the Sequence (%d)" % game.seq_level)
	game._end_sequence()


func _test_restless_sands() -> void:
	_set_relic("restless_sands")
	check(game.board.no_stop and is_equal_approx(float(game.relic_mods.get("chain_bonus_mult", 0.0)), 2.0),
		"restless_sands disables combo/chain stop and doubles chain bonus")
	game.score = 0
	game.phase = 1
	game.choosing_upgrade = false
	game.game_over = false
	game.seq_level = 0
	game.seq_timer = 0.0
	game.board.last_clear_from_move = false
	game._on_cleared(3, 2, false, Vector2(300, 600), 0)
	check(game.score == 430, "restless_sands: chain x2 pays 430 instead of 230 (%d)" % game.score)
	var b = _make_board()
	b.no_stop = game.board.no_stop
	for c in 4:
		b.grid[11][c] = b.new_block(0)
	b.step(DT)
	check(b.rise_pause == 0.0, "restless_sands: combos give no stop time")
	b.free()


func _test_offer() -> void:
	# No relic is locked: the new ones can be offered from the first run.
	game.relics = []
	game.phase = 1
	var offer: Array = []
	var seen_new := {}
	for i in 300:
		offer = game._roll_relic_offer()
		for id in ["still_water", "masons_chisel", "echo_sistrum"]:
			if id in offer:
				seen_new[id] = true
		if seen_new.size() == 3:
			break
	check(seen_new.size() == 3, "new relics can be offered from the first run %s" % str(seen_new.keys()))
	game.relics = ["red_crown_of_set"]
	game.phase = 3
	var saw_restless := false
	for i in 300:
		if "restless_sands" in game._roll_relic_offer():
			saw_restless = true
			break
	check(saw_restless, "cursed Restless Sands is offered from phase 3")
	# the fourth card is drawn: any cursed relic, one per offer (2026-12-22; 5 cursed now)
	game.relics = []
	game._recompute_relic_mods()
	var seen := {}
	for i in 300:
		offer = game._roll_relic_offer()
		var cursed: Array = offer.filter(func(id): return bool(data.relic(id).get("cursed", false)))
		if cursed.size() == 1 and offer.back() == cursed[0]:
			seen[cursed[0]] = int(seen.get(cursed[0], 0)) + 1
	check(seen.size() == data.CURSED_RELICS.size() and seen.values().min() >= 24, "one cursed relic per offer, any of them %s" % seen)
	game.rng_relics.seed = 7
	var first: Array = game._roll_relic_offer()
	game.rng_relics.seed = 7
	check(first == game._roll_relic_offer(), "the same seed draws the same offer")
	game.phase = 2
	check(game._roll_relic_offer().all(func(id): return not bool(data.relic(id).get("cursed", false))), "no cursed relic before phase 3")
	game.phase = 3
	game.relics = []
	game._recompute_relic_mods()
