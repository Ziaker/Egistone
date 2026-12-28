extends SceneTree
## The banner of a new phase is read whole before the rewards of the phase come by their ribbon (2026-12-26): while it is on
## screen the board goes on (falls, swaps) but the stack does not rise, nobody tops out and no wave drops. Pause, game over,
## the Ankh, an aim, a resumed run, a spell upgrade at the same moment, two phases at once and the boss of phase 10. Also:
## the reward ribbon waits for the phase banner and the boss waits for the rewards to drain.
## Run: godot --headless --path . -s res://tests/test_phase_hold.gd -- --fresh

const DT := 1.0 / 30.0

var passes := 0
var fails := 0
var save


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(150.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _game(resume := {}, stage := ""):
	var g = load("res://scripts/game_3d.gd").new("ra", false, resume, stage)
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	for k in ["apep", "mummy", "sand", "seal", "ink", "metal"]:
		g.set(k + "_timer", 1e9)
	return g


func _cutscene(g) -> void:
	if g.boss_scene == null:
		return
	g.boss_scene.skip()
	var n := 0
	while g.boss_scene != null and n < 600:
		g.boss_scene._process(1.0 / 60.0)
		n += 1


func _tick(g, s: float, until := Callable()) -> float:
	var t := 0.0
	while t < s - 0.0001 and not (until.is_valid() and until.call()):
		g._process(DT * Engine.time_scale)
		g.board._process(DT * Engine.time_scale)
		_cutscene(g)
		t += DT
	return t


func _ribbons(g) -> Array:
	return g.callouts.get_children().filter(func(c): return c.has_meta("banner") and not c.is_queued_for_deletion())


func _words(g) -> String:
	var out := ""
	for r in _ribbons(g):
		for l in r.find_children("*", "Label", true, false):
			out += l.text + "|"
	return out


## Closes the open choice without the show of the pick.
func _close(g) -> void:
	for c in g.hud.find_children("*", "", true, false):
		if c.has_method("can_pick") and not c.is_queued_for_deletion():
			g.choosing_upgrade = false
			g.board.running = true
			g.upgrade_layer = null
			g.relic_layer = null
			c.free()
			return


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	save.path = "user://test_save.json"
	save.run_path = "user://test_run.json"
	save._reset_fields()
	save.clear_all_runs()
	_test_hold()
	_test_rise()
	_test_waves()
	_test_pause()
	_test_over()
	_test_ankh_and_aim()
	_test_resume()
	_test_upgrade()
	_test_two_phases()
	_test_boss()
	_test_queue()
	_test_reduced()
	_test_countdown()
	Engine.time_scale = 1.0
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(0 if fails == 0 else 1)


func _test_hold() -> void:
	var g = _game()
	g.score = 2600
	g._check_phase()
	check(g.phase == 2 and not g.choosing_upgrade, "the phase came, the screen waits")
	check(_ribbons(g).size() == 1, "one ribbon on screen")
	check(g.phase_held() and g.board.running, "the board plays under the banner")
	var t := _tick(g, 3.0, func(): return g.rewards.showing == "reward")
	check(g.rewards.showing == "reward" and not g.choosing_upgrade, "the reward ribbon comes by itself")
	check(t >= 1.25 and t <= 1.5, "as the banner leaves (%.2f s)" % t)
	g.free()


func _fill_top(g) -> void:
	for r in g.board.ROWS:
		for c in g.board.COLS:
			g.board.grid[r][c] = null
	for r in g.board.ROWS:
		g.board.grid[r][0] = g.board.new_block((r / 2) % 2 + 2 * (r % 2))


func _test_rise() -> void:
	var g = _game()
	_tick(g, 0.8)
	g.board.rise_pause = 0.0
	g.score = 2600
	g._check_phase()
	_tick(g, DT)
	var before: float = g.board.rise_offset
	_tick(g, 1.0)
	check(is_equal_approx(g.board.rise_offset, before), "the stack does not rise while the banner is read")
	g.phase_hold = 0.0
	g.relic_offers_pending = 0
	_tick(g, 0.5)
	check(g.board.rise_offset > before, "it rises again after")
	g.free()
	g = _game()
	_fill_top(g)
	g.board.rise_pause = 0.0
	g.board.grace = g.board.grace_time - 0.1
	g.score = 2600
	g._check_phase()
	_tick(g, 3.0, func(): return g.rewards.showing == "reward")
	check(g.rewards.showing == "reward" and not g.game_over and not g.board.over, "a full stack does not top out under the banner")
	g.free()


func _test_waves() -> void:
	var g = _game()
	g.phase = 7
	g.time = 9999.0
	g.score = 55000
	g._check_phase()
	for k in ["apep", "mummy", "sand", "seal", "ink"]:
		g.set(k + "_timer", 0.2)
	_tick(g, 1.2)
	check(g.phase == 8 and _ribbons(g).size() == 1, "no wave opens its ribbon over the phase banner")
	check(is_equal_approx(g.mummy_timer, 0.2) and g.board.mummy_count() == 0, "their clocks wait")
	g.free()
	# two waves due together: one ribbon at a time
	g = _game()
	g.spells.next_upgrade_score = 1 << 30
	g.phase = 7
	g.score = 41000
	g.time = 9999.0
	g.apep_timer = 0.05
	g.mummy_timer = 0.05
	_tick(g, 0.2)
	check(_ribbons(g).size() == 1, "two waves due together: one ribbon")
	check(g.apep_timer > 1.0 and g.mummy_timer > 0.0 and g.mummy_timer < 0.1, "the second waits with its card at the last second")
	_tick(g, 1.5)
	check(g.mummy_timer > 1.0, "and drops once the first was read")
	# a phase that comes just after a wave
	g.banner_left = 1.0
	var n := _ribbons(g).size()
	g.score = 55000
	g._check_phase()
	check(g.phase == 8 and g.phase_banner_due and _ribbons(g).size() == n, "the phase banner waits for the ribbon of the wave")
	_tick(g, 0.5)
	check(g.phase_banner_due and not g.choosing_upgrade, "still being read")
	var t := _tick(g, 4.0, func(): return g.rewards.showing == "reward")
	check(t >= 0.4 + 1.25 and t <= 2.1 and g.rewards.showing == "reward" and not g.choosing_upgrade, "then the phase banner is read whole too (%.2f s)" % t)
	g.free()


func _test_pause() -> void:
	var g = _game()
	g.score = 2600
	g._check_phase()
	_tick(g, 0.4)
	g._toggle_pause()
	check(not g.callouts.can_process(), "the ribbon stops under the pause")
	var left: float = g.phase_hold
	_tick(g, 3.0)
	check(is_equal_approx(g.phase_hold, left) and g.rewards.showing == "" and not g.choosing_upgrade, "the hold stops with the pause")
	g._toggle_pause()
	check(g.callouts.can_process(), "the ribbon goes on after it")
	var t := _tick(g, 3.0, func(): return g.rewards.showing == "reward")
	check(absf(t - left) < 0.1, "the reward ribbon comes after the time that was left (%.2f s)" % t)
	g.free()


func _test_over() -> void:
	var g = _game()
	g.score = 2600
	g._check_phase()
	_tick(g, 0.2)
	g.game_over = true
	_tick(g, 3.0)
	check(not g.choosing_upgrade and g.rewards.showing == "", "no ribbon over a game over")
	g.game_over = false
	_tick(g, 3.0, func(): return g.rewards.showing == "reward")
	check(g.rewards.showing == "reward" and not g.choosing_upgrade, "after a continue the reward ribbon still comes")
	g.free()


func _test_ankh_and_aim() -> void:
	var g = _game()
	g.score = 2600
	g._check_phase()
	_tick(g, 1.0)
	g.spells.ankh_phase = "choose"
	g.spells.ankh_choose_left = 3.0
	_tick(g, 1.0)
	check(not g.choosing_upgrade and g.rewards.showing == "", "the reward ribbon never opens over the picker of the Ankh")
	g.spells.ankh_phase = ""
	_tick(g, 0.3, func(): return g.rewards.showing == "reward")
	check(g.rewards.showing == "reward", "it comes when the Ankh closes")
	g.free()
	g = _game()
	g.spells.spells["line_cut"].charge = 100.0
	g.score = 2600
	g._check_phase()
	g._begin_spell_aim("line_cut")
	check(g.spells.aiming_spell == "line_cut", "the player can aim under the banner")
	_tick(g, 2.0)
	check(not g.choosing_upgrade and g.spells.aiming_spell == "line_cut" and g.rewards.showing == "", "the gesture is not cut by the banner or the ribbon")
	_tick(g, 1.0)
	check(g.rewards.items.size() == 1 and g.rewards.showing == "" and not g.choosing_upgrade and g.reward_layer == null,
		"the reward waits in the queue while the aim goes on")
	g._drop_aim()
	_tick(g, 0.3, func(): return g.rewards.showing == "reward")
	check(g.rewards.showing == "reward", "the ribbon comes when the aim ends")
	g.free()
	Engine.time_scale = 1.0


func _test_resume() -> void:
	save.clear_all_runs()
	var g = _game()
	g.score = 2600
	g._check_phase()
	_tick(g, 0.3)
	g._save_run()
	var d: Dictionary = save.load_run()
	g.free()
	g = _game(d)
	_tick(g, 0.3, func(): return g.rewards.showing == "reward")
	check(g.phase == 2 and g.rewards.showing == "reward" and g.rewards.items.size() == 1, "closed under the banner: the resumed run brings the reward ribbon")
	g.free()
	# only a spell upgrade was due
	g = _game()
	g.score = 2000
	g.spells.next_upgrade_score = 1500
	g.callout_left = 0.5
	g._check_upgrade_milestone()
	check(g.rewards.items.size() == 1 and not g.choosing_upgrade, "an upgrade earned with words on screen waits on the ribbon")
	g._save_run()
	d = save.load_run()
	g.free()
	g = _game(d)
	_tick(g, 0.3, func(): return g.rewards.showing == "reward")
	check(g.rewards.showing == "reward" and g.rewards.items.size() == 1 and String(g.rewards.items[0].kind) == "spell", "and is not lost when the run is closed then")
	g.free()
	save.clear_all_runs()


func _test_upgrade() -> void:
	var g = _game()
	g.score = 6500
	g.phase = 2
	g._check_phase()
	g._check_upgrade_milestone()
	check(not g.choosing_upgrade, "phase and upgrade together: the banner first")
	var t := _tick(g, 3.0, func(): return g.rewards.showing == "reward")
	check(t >= 1.25 and t <= 1.5, "then the reward ribbon (%.2f s)" % t)
	check(g.rewards.items.size() == 2 and g.rewards.tap() and g.reward_layer != null, "one screen holds the relic and the upgrade")
	check(g.reward_layer.rows.size() == 2, "two rows on the sheet")
	g.free()
	# an upgrade right after a wave dropped
	g = _game()
	g._banner("X", "mummy")
	g.score = 5200
	g.phase = 2
	g._check_upgrade_milestone()
	check(g.rewards.items.size() == 1 and not g.choosing_upgrade, "an upgrade over a wave ribbon waits on the queue")
	_tick(g, DT)
	check(g.rewards.showing == "reward" and not g.choosing_upgrade, "the reward ribbon brings it without opening a screen")
	g.free()


func _test_two_phases() -> void:
	var g = _game()
	g.phase = 4
	g.score = 40100
	g._check_phase()
	check(g.phase == 7, "a huge clear crosses more than one phase")
	check(g.relic_offers_pending == 3, "one relic for each phase entered")
	check(g.shop_pending, "the shop of phase 5 is not skipped")
	check(_ribbons(g).size() == 1, "one banner, of the last phase")
	g.free()


func _test_boss() -> void:
	var J = load("res://scripts/journey.gd")
	J.boss_trials = true
	var g = _game()
	g.phase = 9
	g.score = 85100
	g.spells.next_upgrade_score = 999999
	g._check_phase()
	_tick(g, 1.2)
	check(g.phase == 10 and g.boss == null, "phase 10: no boss under the banner")
	_tick(g, 1.0, func(): return g.rewards.showing == "reward")
	check(g.rewards.showing == "reward" and g.rewards.items.size() == 1 and g.boss == null, "no boss under the reward ribbon")
	check(g.rewards.tap() and g.reward_layer != null and g.boss == null, "no boss under the reward screen")
	var pick := String(g.rewards.options(0)[0])
	g.rewards.take_all([pick])
	var layer = g.reward_layer
	layer.closed.emit()
	layer.free()
	g.relic_offers_pending = 0
	g.shop_pending = false
	_tick(g, 2.0, func(): return g.boss_notice != null)
	check(g.boss_notice != null and g.boss == null, "the notice of the boss comes after the stops")
	_tick(g, 8.0, func(): return g.boss_scene != null or g.boss != null)
	_tick(g, 8.0, func(): return g.boss != null)
	check(g.boss != null and g.phase == 10, "the boss comes after the stops")
	g.free()
	J.boss_trials = false


func _test_queue() -> void:
	var g = _game()
	g.score = 2600
	g._check_phase()
	g.news_due.append("Filtro")
	_tick(g, 1.2)
	check(_ribbons(g).size() == 1, "news waits for the phase banner")
	_tick(g, 1.0, func(): return g.rewards.showing == "reward")
	check(g.rewards.showing == "reward" and not g.choosing_upgrade, "the reward ribbon comes first")
	var pick := String(g.rewards.options(0)[0])
	check(g.rewards.tap() and g.reward_layer != null, "the tap opens the reward screen")
	var layer = g.reward_layer
	g.rewards.take_all([pick])
	layer.closed.emit()
	layer.free()
	_tick(g, 0.7, func(): return _words(g).contains("FILTRO"))
	check(_words(g).contains("FILTRO"), "and shows after the reward")
	g.free()


func _test_reduced() -> void:
	var st: Node = root.get_node("Settings")
	st.set_value("reduce_motion", true)
	var g = _game()
	g.score = 2600
	g._check_phase()
	check(is_zero_approx(_ribbons(g)[0].position.x), "reduced motion: the ribbon does not slide")
	var t := _tick(g, 3.0, func(): return g.rewards.showing == "reward")
	check(t >= 1.25 and t <= 1.5 and g.rewards.showing == "reward", "reduced motion: the same reading time (%.2f s)" % t)
	g.free()
	st.set_value("reduce_motion", false)


func _test_countdown() -> void:
	var g = _game({}, "ra_1")
	g.counting = true
	g.board.running = false
	var from: float = g.run_time
	_tick(g, 1.0)
	check(is_equal_approx(g.run_time, from), "the clock of the stars waits for the 3-2-1")
	g._toggle_pause()
	g._toggle_pause()
	check(not g.board.running, "a pause in the 3-2-1 does not start the board")
	g.counting = false
	g.board.running = true
	_tick(g, 1.0)
	check(g.run_time > from + 0.9, "and runs with the board")
	g.free()
