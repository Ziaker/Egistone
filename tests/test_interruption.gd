extends SceneTree
## Interruptions and saves (creator, 2026-12-21): focus loss pauses and saves, Journey stages resume from the title,
## "Quit to menu" only suspends the run, a run is paid once, and a save survives a crash at any step of the write.
## Only test files are touched. Run:
## godot --headless --path . -s res://tests/test_interruption.gd -- --fresh

const TIMEOUT_S := 120.0

var passes := 0
var fails := 0
var save
var settings
var G


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _until(cond: Callable, s: float) -> bool:
	var end := Time.get_ticks_msec() + int(s * 1000.0)
	while not cond.call():
		if Time.get_ticks_msec() > end:
			return false
		await process_frame
	return true


func _initialize() -> void:
	create_timer(TIMEOUT_S, true, false, true).timeout.connect(func():
		print("TIMEOUT: test_interruption")
		quit(2))
	_run.call_deferred()


func _write(p: String, text: String) -> void:
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(text)
	f.close()


func _game(data: Dictionary = {}, stage := "", skip := true):
	var g = G.new(String(data.get("god", "ra")), bool(data.get("daily", false)), data, stage)
	root.add_child(g)
	if skip:
		g.skip_intro()
	return g


func _press(g, key: String) -> bool:
	if not g.paused:
		g._toggle_pause()
	g.pause_layer.finish()
	for b in g.pause_layer.find_children("*", "Button", true, false):
		if tr(key) in (b as Button).text:
			b.pressed.emit()
			g.pause_layer.finish()
			return true
	return false


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	settings = root.get_node("Settings")
	if save.path != "user://test_save.json" or save.run_path != "user://test_run.json":
		print("FAIL run with -- --fresh")
		quit(1)
		return
	G = load("res://scripts/game_3d.gd")
	_test_files()
	await _test_focus()
	await _test_aim()
	await _test_quit()
	await _test_stage()
	await _test_choice()
	_test_close_suspended()
	_test_journey_closed()
	save.clear_all_runs()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_files() -> void:
	var p := "user://test_atomic.json"
	save.remove_file(p)
	check(save.read_json(p).is_empty(), "no file reads as empty")
	save.write_atomic(p, '{"n":1}')
	save.write_atomic(p, '{"n":2}')
	check(int(save.read_json(p).n) == 2 and FileAccess.file_exists(p + ".bak"), "second write keeps the previous copy")
	_write(p + ".tmp", '{"n":3')
	check(int(save.read_json(p).n) == 2, "crash while writing the new file: the current one is read")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(p + ".tmp"))
	DirAccess.rename_absolute(ProjectSettings.globalize_path(p), ProjectSettings.globalize_path(p + ".tmp"))
	check(int(save.read_json(p).n) == 2, "crash between the two renames: the new file is read")
	save.write_atomic(p, '{"n":4}')
	check(int(save.read_json(p).n) == 4, "writing works after that crash")
	_write(p, "")
	check(int(save.read_json(p).get("n", 0)) == 2 or int(save.read_json(p).get("n", 0)) == 1, "emptied file: a previous copy is read")
	save.remove_file(p)
	check(not FileAccess.file_exists(p) and not FileAccess.file_exists(p + ".bak") and not FileAccess.file_exists(p + ".tmp"),
		"removing takes every copy")
	# the real profile path, end to end
	save.coins = 777
	save.save_data()
	save.save_data()
	_write(save.path, "{broken")
	save._reset_fields()
	save.load_data()
	check(save.coins == 777, "corrupted profile: progress comes back from the safety copy")
	settings.set_value("volume_music", 0.33)
	settings.save()
	_write(settings.path, "")
	settings.values = settings.DEFAULTS.duplicate(true)
	settings._load()
	check(is_equal_approx(float(settings.get_value("volume_music")), 0.33), "emptied settings come back from the safety copy")
	save._reset_fields()
	save.save_data()


func _test_focus() -> void:
	save.clear_all_runs()
	var g = _game()
	await _wait(0.1)
	check(g.sfx.size() >= 90 and g.sfx.has("music_calm"), "run sounds loaded (%d)" % g.sfx.size())
	g.score = 900
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(g.paused and g.pause_layer != null and not g.board.running, "focus loss opens the pause menu")
	check(int(save.load_run().get("score", 0)) == 900, "focus loss saves the run")
	g.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	check(g.paused, "a second interruption does not resume")
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_IN)
	await _wait(0.1)
	check(g.paused, "coming back stays on the pause menu")
	var p = g.pause_layer
	p.finish()
	p.take("resume")
	# leave() sets leaving at once: interrupting without waiting frames keeps the focus loss inside the way back
	check(p.leaving, "the way back is under way before the app is left")
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var at_rest := func() -> bool:
		return g.paused and g.pause_layer == p and not p.leaving and not p.busy and not g.board.running
	check(await _until(at_rest, 15.0), "leaving during the way back keeps the pause at rest")
	await _wait(0.5)
	check(at_rest.call(), "the pause stays at rest after the interruption")
	p.take("resume")
	p.finish()
	check(not g.paused and g.pause_layer == null and g.board.running, "Continue works afterwards")
	g.live_mode = true
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not g.paused, "live mode never pauses by itself")
	g.free()
	g = _game({}, "", false)
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	check(not g.paused, "during the entrance nothing opens yet")
	g.skip_intro()
	await _wait(0.1)
	check(g.paused, "the pause menu opens when the entrance ends")
	g.free()


## A pause, a relic, an upgrade or the landing of the last spell in the middle of an aim: it goes on, still in slow motion.
func _test_aim() -> void:
	save.clear_all_runs()
	var g = _game()
	await _wait(0.1)
	var sid: String = g.spells.order[0]
	g.spells.spells[sid].charge = 100.0
	g._begin_spell_aim(sid)
	var slow := Engine.time_scale
	g._toggle_pause()
	check(slow < 1.0 and is_equal_approx(Engine.time_scale, 1.0), "the pause menu runs at normal speed")
	g._toggle_pause()
	check(g.spells.aiming_spell == sid and is_equal_approx(Engine.time_scale, slow), "back from the pause the aim is still slow")
	for choice in ["relic", "upgrade"]:
		if choice == "relic":
			g._open_relic_modal(["ink_pot", "feather_of_maat"])
		else:
			g._open_upgrade_modal([sid])
		var cards = g.relic_layer if choice == "relic" else g.upgrade_layer
		var open: bool = g.choosing_upgrade and is_equal_approx(Engine.time_scale, 1.0)
		while not cards.can_pick():
			await process_frame
		cards.choose(0)
		cards.finish()
		check(open and not g.choosing_upgrade and g.spells.aiming_spell == sid and is_equal_approx(Engine.time_scale, slow),
			"back from the %s choice too" % choice)
		await _wait(0.1)
	g._drop_aim()
	check(is_equal_approx(Engine.time_scale, 1.0), "full speed again when the aim ends")
	# a spell lands a moment after its cast: the one that is being aimed by then goes on
	for pair in [["sun_beam", "line_cut"], ["line_cut", "sun_beam"]]:
		for s in pair:
			g.spells.spells[s].charge = 100.0
		g._begin_spell_aim(pair[0])
		if pair[0] == "sun_beam":
			g._fire_sun_beam(1)
		else:
			g.aim_strokes = [[Vector2(140, 1100), Vector2(560, 1100)]]
			g._finish_line_cut()
		var spent: bool = g.spells.get_charge(pair[0]) == 0.0 and not g.spells._paid.is_empty()
		g._begin_spell_aim(pair[1])
		await _wait(0.6)
		check(spent and g.spells._paid.is_empty() and g.spells.aiming_spell == pair[1] and g.spells.get_charge(pair[1]) == 100.0
			and g.aim_overlay.visible and is_equal_approx(Engine.time_scale, slow), "%s lands and the aim of %s goes on" % pair)
		g._drop_aim()
	g.free()


func _test_quit() -> void:
	save.clear_all_runs()
	save._reset_fields()
	var coins0: int = save.coins
	var data := {}
	for i in 3:
		var g = _game(data)
		if i == 0:
			g.score = 15000
			g.phase = 4
		check(_press(g, "PAUSE_QUIT"), "quit #%d pressed" % (i + 1))
		check(save.coins == coins0 and save.runs == 0 and save.best == 0, "quit #%d pays and records nothing" % (i + 1))
		data = save.load_run()
		check(int(data.get("score", 0)) == 15000, "quit #%d keeps the run" % (i + 1))
		g.free()
	var g2 = _game(data)
	g2._on_topped_out()
	check(save.runs == 0 and save.has_run(), "the continue on offer pays nothing yet")
	g2.RunRewards._give_up(g2)
	check(save.coins > coins0 and save.runs == 1 and save.best == 15000, "the real end pays once")
	check(not save.has_run(), "a finished run cannot be resumed")
	g2.free()
	var g3 = _game()
	var restarted := [false]
	g3.play_again.connect(func(_a, _b): restarted[0] = true)
	g3.score = 3000
	g3._save_run()
	_press(g3, "PAUSE_RESTART")
	check(restarted[0] and save.runs == 2 and not save.has_run(), "restart ends the free run and drops its save")
	g3.free()


func _test_stage() -> void:
	save.clear_all_runs()
	save._reset_fields()
	var free = _game()
	free.score = 5000
	free._save_run()
	free.free()
	await _wait(0.02)
	var data_node: Node = root.get_node("Data")
	data_node.JOURNEY_OPEN = true
	var g = _game({}, "ra_2")
	g.stage_symbols = 7
	g.time = 33.0
	g.sand_timer = 12.5
	g.seal_timer = 21.0
	g.score = 640
	_press(g, "PAUSE_QUIT")
	check(save.coins == Data_coins() and save.best == 0 and save.runs == 0, "quitting a stage pays and records nothing")
	g.free()
	var d: Dictionary = save.load_run()
	check(String(d.get("stage", "")) == "ra_2", "the title resumes the most recent: the stage")
	var main = load("res://scripts/main.gd").new()
	root.add_child(main)
	await _wait(0.1)
	main.continue_game(d)
	await _wait(1.2)
	var r = main.current
	check(r.get("stage") is Dictionary and String(r.stage.get("id", "")) == "ra_2", "resumed as the same stage")
	check(r.stage_symbols == 7 and r.score == 640 and absf(r.time - 33.0) < 2.0, "goal progress and time restored")
	check(absf(r.sand_timer - 12.5) < 2.0 and absf(r.seal_timer - 21.0) < 2.0, "wave timers restored")
	r.skip_intro()
	var again := []
	for c in r.play_stage.get_connections():
		r.play_stage.disconnect(c.callable)
	for c in r.play_again.get_connections():
		r.play_again.disconnect(c.callable)
	r.play_stage.connect(func(id, god): again.append([id, god]))
	r.play_again.connect(func(_a, _b): again.append("endless"))
	r._save_run()
	_press(r, "PAUSE_RESTART")
	check(again == [["ra_2", "ra"]], "restart in a stage restarts that stage")
	check(int(save.load_run().get("score", 0)) == 5000, "the free run is still there, now the one resumed")
	main.free()
	g = _game({}, "ra_1")
	g._save_run()
	g._stage_lost()
	check(String(save.load_run().get("stage", "")) == "", "a lost stage cannot be resumed")
	g._stage_continue()
	g._save_run()
	check(String(save.load_run().get("stage", "")) == "ra_1", "after the ad continue it is kept again")
	g._stage_won()
	check(String(save.load_run().get("stage", "")) == "", "a won stage cannot be resumed")
	g.free()
	save.save_run({"stage": "removed_stage", "saved_at": 9.0e12, "score": 1})
	check(int(save.load_run().get("score", 0)) == 5000, "a stage that no longer exists is ignored")
	save.clear_run()
	check(not save.has_run(), "nothing else to resume")
	data_node.JOURNEY_OPEN = false


func Data_coins() -> int:
	return int(root.get_node("Data").STARTING_COINS)


func _test_choice() -> void:
	save.clear_all_runs()
	var g = _game()
	g.score = 2600
	g._check_phase()
	check(not g.choosing_upgrade, "the banner of the phase is read before the reward")
	var n := 0
	while g.rewards.showing != "reward" and n < 80:
		n += 1
		await _wait(0.05)
	check(g.rewards.showing == "reward" and g.rewards.items.size() == 1 and not g.choosing_upgrade, "the reward ribbon waits for the tap")
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var d: Dictionary = save.load_run()
	check(int(d.get("counters", {}).get("relic_offers_pending", 0)) == 0 and d.get("rewards", {}).get("items", []).size() == 1, "the save still holds the pending reward")
	g.free()
	g = _game(d)
	await _wait(0.1)
	check(g.rewards.showing == "reward" and g.rewards.items.size() == 1, "the resumed run offers the relic again")
	check(g.rewards.tap() and g.reward_layer != null, "and the tap opens it")
	g.free()


## Closing a suspended run from its file must pay and record exactly what ending it in the game does.
func _test_close_suspended() -> void:
	var results := []
	for by_file in [false, true]:
		save.clear_all_runs()
		save._reset_fields()
		var g = _game()
		g.score = 12345
		g.phase = 5
		g.chain_peak = 6
		g.chain_gold = 11
		g.tile_gold = 7
		g.run_coins = 4
		g.relics = ["copper_bracelet", "oil_lamp", "golden_scarab"]
		g._recompute_relic_mods()
		g._save_run()
		if by_file:
			g.finalized = true
			save.close_suspended(false)
		else:
			g._finalize_run()
		results.append([save.coins, save.shop_coins, save.best, save.runs, save.best_level, save.best_chain, save.total_score, save.stats.duplicate()])
		g.free()
	check(results[0] == results[1] and results[0][3] == 1, "a suspended run closed by a new one pays the same (%s)" % [results[1].slice(0, 7)])
	check(not save.has_run(), "and it is gone")
	save.close_suspended(false)
	check(save.runs == 1, "closing twice pays once")
	save.save_run({"stage": "ra_1", "saved_at": 1.0, "score": 900, "counters": {"run_coins": 3}})
	var data_node: Node = root.get_node("Data")
	data_node.JOURNEY_OPEN = true
	var c: int = save.coins
	save.close_suspended(true)
	check(save.coins == c and save.stat("runs") == 2 and not save.has_run(), "a suspended stage ends without a prize")
	data_node.JOURNEY_OPEN = false
	# a daily started yesterday and closed today counts for yesterday
	save._reset_fields()
	var today := int(root.get_node("Data").daily_run().seed)
	var yday: int = save._previous_day(today)
	save.daily_last_day = save._previous_day(yday)
	save.daily_streak = 3
	save.record_run(100, 1, "ra", 1, yday, true)
	check(save.daily_last_day == yday and save.daily_streak == 4, "yesterday's daily keeps the streak of its own day")
	save.record_run(100, 1, "ra", 1, today, true)
	check(save.daily_last_day == today and save.daily_streak == 5, "today's daily still counts after it")
	save.record_run(100, 1, "ra", 1, yday, true)
	check(save.daily_last_day == today and save.daily_streak == 5, "an older daily closed later changes nothing")


## While the Journey is closed a suspended stage stays on disk, unseen; opening it finds the stage again.
func _test_journey_closed() -> void:
	save.clear_all_runs()
	save._reset_fields()
	var data_node: Node = root.get_node("Data")
	data_node.JOURNEY_OPEN = false
	var stage_file: String = save.stage_run_path()
	save.save_run({"stage": "ra_1", "saved_at": 2.0, "score": 900, "counters": {"run_coins": 3}})
	check(save.load_run().is_empty() and not save.has_run(), "a suspended stage is ignored while the Journey is closed")
	save.save_run({"saved_at": 1.0, "score": 5000})
	var d: Dictionary = save.load_run()
	check(int(d.get("score", 0)) == 5000 and save.has_run(), "a free run beside the ignored stage is still returned")
	var coins0: int = save.coins
	var stats0: Dictionary = save.stats.duplicate(true)
	var hist0: Array = save.history.duplicate(true)
	save.close_suspended(true)
	check(not save.read_json(stage_file).is_empty(), "closing a suspended stage while the Journey is closed leaves its file")
	check(save.coins == coins0 and save.stats == stats0 and save.history == hist0, "and records nothing")
	data_node.JOURNEY_OPEN = true
	d = save.load_run()
	check(String(d.get("stage", "")) == "ra_1" and int(d.get("score", 0)) == 900 and save.has_run(),
		"opening the Journey again finds the suspended stage")
	data_node.JOURNEY_OPEN = false
	save.clear_all_runs()
