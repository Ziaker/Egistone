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
	_test_altar_and_offer()
	_test_djed_pillar_stacks()
	check(root.get_node("Achievements").defs.size() == 888, "achievements are exactly 888 (creator's target for 1.0)")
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
	check(mc.get("rarity", "") == "legendary" and not bool(mc.get("stack", false))
		and int(mc.get("mods", {}).get("rock_hits", 0)) == 6,
		"masons_chisel: legendary, non-stackable, rock breaks in 6 taps")
	check(es.get("rarity", "") == "legendary" and not bool(es.get("stack", false))
		and bool(es.get("mods", {}).get("echo_sistrum", false)),
		"echo_sistrum: legendary, non-stackable, chain restarts Sequence")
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
	check(game.board.rock_hits == 6, "masons_chisel sets Apep rock to 6 taps")
	var b = _make_board()
	b.rock_hits = game.board.rock_hits
	b.grid[11][0] = b.new_block(1)
	b.grid[11][0].sp = "scale"
	for i in 5:
		b.tap_rock(Vector2i(0, 11))
	check(b.grid[11][0] != null and b.grid[11][0].hits == 5, "rock survives the first 5 taps")
	b.tap_rock(Vector2i(0, 11))
	check(b.grid[11][0] == null, "6th tap breaks the rock")
	b.free()


func _test_echo_sistrum() -> void:
	_set_relic("echo_sistrum")
	game.score = 0
	game.phase = 1
	game.choosing_upgrade = false
	game.game_over = false
	game.seq_level = 1
	game.seq_timer = 0.5
	game.board.last_clear_from_move = false
	game._on_cleared(3, 2, false, Vector2(300, 600), 0)
	check(game.seq_level == 1, "echo_sistrum: a chain leaves the sequence level open")
	check(is_equal_approx(game.seq_timer, game._seq_window()),
		"echo_sistrum: a chain restarts the Sequence window (%.2f s)" % game.seq_timer)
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


func _test_altar_and_offer() -> void:
	for id in ["still_water", "masons_chisel", "echo_sistrum"]:
		save.unlocked = []
		for r in data.RELICS:
			if r.id != id:
				save.unlocked.append(r.id)
		save.coins = 100000
		var rng := RandomNumberGenerator.new()
		rng.seed = 4242
		var got := false
		for i in 200:
			save.spin_altar(rng)
			if id in save.unlocked:
				got = true
				break
		check(got, "%s unlocks at the Altar" % id)
	save.coins = 100000
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 99
	for i in 10:
		save.spin_altar(rng2)
	check(not ("restless_sands" in save.unlocked), "cursed Restless Sands is not unlocked at the Altar")
	save.unlocked = ["still_water", "masons_chisel", "echo_sistrum"]
	game.relics = []
	game.phase = 1
	game.rng_relics.seed = 7
	var offer: Array = game._roll_relic_offer()
	check("still_water" in offer and "masons_chisel" in offer and "echo_sistrum" in offer,
		"unlocked new relics are offered on phase change")
	game.relics = ["red_crown_of_set"]
	game.phase = 3
	game.rng_relics.seed = 7
	offer = game._roll_relic_offer()
	check("restless_sands" in offer, "cursed Restless Sands is offered from phase 3")
	# the fourth card is drawn: it was always the Red Crown until taken (2026-12-22)
	game.relics = []
	game._recompute_relic_mods()
	var seen := {}
	for i in 40:
		offer = game._roll_relic_offer()
		var cursed: Array = offer.filter(func(id): return bool(data.relic(id).get("cursed", false)))
		if cursed.size() == 1 and offer.back() == cursed[0]:
			seen[cursed[0]] = int(seen.get(cursed[0], 0)) + 1
	check(seen.size() == data.CURSED_RELICS.size() and seen.values().min() >= 8, "one cursed relic per offer, any of them %s" % seen)
	game.rng_relics.seed = 7
	var first: Array = game._roll_relic_offer()
	game.rng_relics.seed = 7
	check(first == game._roll_relic_offer(), "the same seed draws the same offer")
	game.phase = 2
	check(game._roll_relic_offer().all(func(id): return not bool(data.relic(id).get("cursed", false))), "no cursed relic before phase 3")
	game.phase = 3
	game.relics = []
	game._recompute_relic_mods()
