extends SceneTree
## Wave 0 fixes in scripts/game_3d.gd: Daily best, manual raise score, gold tiles.

const TIMEOUT_S := 60.0

var passes := 0
var fails := 0
var game
var save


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
	print("TIMEOUT: test_wave0 exceeded %.0f s" % TIMEOUT_S)
	quit(2)


func _run() -> void:
	await process_frame
	var game_script = load("res://scripts/game_3d.gd")
	save = root.get_node("Save")
	var settings: Node = root.get_node("Settings")
	if save.path != "user://test_save.json" or save.run_path != "user://test_run.json" or settings.path != "user://test_settings.cfg":
		save.path = "user://test_save.json"
		save.run_path = "user://test_run.json"
		save._reset_fields()
		settings.path = "user://test_settings.cfg"
		settings.values = settings.DEFAULTS.duplicate(true)
		for p in [save.path, save.run_path, settings.path]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	game = game_script.new("ra", false, {}, "")
	root.add_child(game)
	await _wait(0.2)
	check(save.path == "user://test_save.json", "test uses the test save file")
	_test_gold_tiles()
	_test_daily_finalize()
	await _test_manual_raise()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_gold_tiles() -> void:
	var before: int = game.run_gold
	game.board.gold_cleared.emit(2)
	check(game.run_gold == before + 20, "each cleared gold tile adds 10 gold to the run")
	var expected: String = TranslationServer.translate("POPUP_GOLD") % 20
	var found := false
	for n in game.popups.get_children():
		if n is Label and (n as Label).text == expected:
			found = true
	check(found, "gold tiles show the reward popup wording")


func _test_daily_finalize() -> void:
	save.best = 500
	save.best_daily = 100
	game.daily = true
	game.finalized = false
	game.score = 900
	game.phase = 1
	game.chain_gold = 0
	game.tile_gold = 20
	game.run_gold = 0
	game.relic_mods = {"coin_mult": 0.0}
	game._finalize_run()
	check(save.best == 500, "daily run does not overwrite the Endless best")
	check(save.best_daily == 900, "daily run updates best_daily")
	check(game.prev_best == 100, "daily run compares against best_daily")
	check(game.run_gold == 28, "cleared gold tiles are added to the final run gold")


func _test_manual_raise() -> void:
	game.score = 0
	game.paused = false
	game.game_over = false
	game.choosing_upgrade = false
	var b = game.board
	b.running = true
	b.over = false
	b.push_active = false
	b.rise_offset = 0.0
	b.rise_pause = 999.0
	var base: int = game.score
	game.right_pillar.set_meta("y0", 300.0)
	var ev := InputEventMouseMotion.new()
	ev.position = Vector2(50, 200)
	game._on_right_pillar_input(ev)
	check(game.score == base + 1, "right pillar drag scores 1 point per row raised")
	b.push_active = false
	b.rise_offset = 0.0
	base = game.score
	await game.demo_pillar_drag(400.0, 300.0, 0.05)
	check(game.score == base + 1, "demo_pillar_drag scores 1 point per row raised")
