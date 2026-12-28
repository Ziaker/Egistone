extends SceneTree
## Reward ribbon, fair ribbon, phase 10 boss order, and save/resume under the ribbons.
## Run: godot --headless --path . -s res://tests/test_reward_fair.gd -- --fresh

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
	create_timer(100.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()

func _game(resume := {}):
	var g = load("res://scripts/game_3d.gd").new("ra", false, resume, "")
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	for k in ["apep", "mummy", "sand", "seal", "ink", "metal"]:
		g.set(k + "_timer", 1e9)
	g.spells.next_upgrade_score = 999999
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

func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	save.path = "user://test_save.json"
	save.run_path = "user://test_run.json"
	save._reset_fields()
	save.clear_all_runs()
	_test_fair_ribbon()
	_test_orders()
	_test_phase10()
	_test_save_ribbon()
	_test_old_saves()
	_test_fair_closed()
	Engine.time_scale = 1.0
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(0 if fails == 0 else 1)

func _test_fair_ribbon() -> void:
	var g = _game()
	g.shop_pending = true
	_tick(g, DT)
	check(g.rewards.showing == "fair" and is_equal_approx(g.rewards.left, 15.0), "fair ribbon: 15 s")
	_tick(g, 15.1)
	check(g.rewards.showing == "" and not g.shop_pending and not g.shop.visiting() and g.shop.visit.is_empty() and not g.choosing_upgrade and g.reward_layer == null, "fair ribbon: 15 s without a tap loses the visit")
	g.free()
	g = _game()
	g.shop_pending = true
	_tick(g, DT)
	check(g.rewards.tap() and g.shop.visiting() and not g.shop.visit.is_empty() and g.rewards.showing == "", "fair ribbon: a tap opens the fair")
	g.free()

func _test_orders() -> void:
	var g = _game()
	g.relic_offers_pending = 1
	g.shop_pending = true
	_tick(g, DT)
	check(g.rewards.showing == "reward" and g.rewards.items.size() == 1, "order: a reward due goes before the fair")
	_tick(g, 7.5)
	check(g.rewards.showing == "reward" and not g.rewards.items.is_empty() and g.shop_pending, "order: the fair waits for the reward ribbon")
	_tick(g, 1.0)
	check(g.rewards.showing != "fair" and g.shop_pending, "order: the fair does not join the drawn card")
	_tick(g, 3.0, func(): return g.rewards.showing == "fair")
	check(g.rewards.showing == "fair" and g.rewards.items.is_empty(), "order: then the fair ribbon comes")
	g.free()
	g = _game()
	g.shop_pending = true
	_tick(g, DT)
	check(g.rewards.showing == "fair", "order: the fair ribbon opens when only the fair is due")
	_tick(g, 2.0)
	g.relic_offers_pending = 1
	_tick(g, DT)
	check(g.rewards.showing == "fair" and g.rewards.items.size() == 1, "order: a reward arriving under the fair waits in the queue")
	var before: float = g.rewards.left
	_tick(g, 1.0)
	check(g.rewards.showing == "fair" and g.rewards.left < before - 0.5, "order: the reward does not restart the fair clock")
	_tick(g, 12.2)
	check(g.rewards.showing != "reward" and g.rewards.showing != "drawn", "order: the fair ends before the reward ribbon")
	_tick(g, 1.0, func(): return g.rewards.showing == "reward")
	check(g.rewards.showing == "reward" and g.rewards.items.size() == 1, "order: then the reward ribbon comes")
	g.free()

func _test_phase10() -> void:
	var J = load("res://scripts/journey.gd")
	J.boss_trials = true
	var g = _game()
	g.phase = 9
	g.score = 85100
	g._check_phase()
	check(g.phase == 10 and g.boss == null, "phase 10: stops before the boss")
	_tick(g, 1.2)
	_tick(g, 2.0, func(): return g.rewards.showing == "reward")
	check(g.rewards.showing == "reward" and g.boss == null, "phase 10: no boss under the reward ribbon")
	g.score = 100000
	g._check_phase()
	_tick(g, 0.5)
	check(g.phase == 10 and g.boss == null, "phase 10: 100,000 points do not pass 10")
	check(g.rewards.tap() and g.reward_layer != null and g.boss == null, "phase 10: no boss under the reward screen")
	var picks := []
	for i in g.rewards.items.size():
		picks.append(String(g.rewards.options(i)[0]) if g.rewards.can_take(i, String(g.rewards.options(i)[0]), picks) else "")
	g.rewards.take_all(picks)
	var layer = g.reward_layer
	layer.closed.emit()
	layer.free()
	_tick(g, 1.0, func(): return g.rewards.showing == "fair")
	check(g.rewards.showing == "fair" and g.boss == null, "phase 10: the fair ribbon comes after the reward")
	g.board.rise_pause = 1e9
	_tick(g, 5.0)
	check(g.rewards.showing == "fair" and g.boss == null and g.phase == 10, "phase 10: no boss under the fair ribbon")
	g._check_phase()
	check(g.phase == 10, "phase 10: 100,000 points still do not pass 10")
	_tick(g, 12.0, func(): return g.boss_notice != null)
	check(g.boss_notice != null and g.boss == null, "phase 10: the notice of the boss comes after the stops")
	_tick(g, 8.0, func(): return g.boss_scene != null or g.boss != null)
	_tick(g, 8.0, func(): return g.boss != null)
	check(g.boss != null and g.phase == 10 and g.rewards.showing == "" and not g.game_over, "phase 10: the boss comes, and the phase is still 10")
	g.free()
	J.boss_trials = false

func _test_save_ribbon() -> void:
	save._reset_fields()
	save.clear_all_runs()
	var g = _game()
	g.relic_offers_pending = 1
	g._try_open_choices()
	var ids: Array = g.rewards.items[0].ids.duplicate()
	_tick(g, DT)
	check(g.rewards.showing == "reward", "save: the reward ribbon is up")
	_tick(g, 2.5)
	check(g.rewards.showing == "reward" and g.rewards.left > 5.0 and g.rewards.left < 6.0, "save: the ribbon is in the middle of its clock")
	g._save_run()
	var d: Dictionary = save.load_run()
	g.free()
	g = _game(d)
	_tick(g, DT)
	check(g.rewards.showing == "reward" and g.rewards.items.size() == 1 and g.rewards.items[0].ids == ids, "save: resumed under the ribbon, the items are kept and the ribbon comes back")
	check(is_equal_approx(g.rewards.left, 8.0), "save: the ribbon gets its full 8 s again")
	g.free()

func _test_old_saves() -> void:
	save.clear_all_runs()
	var g = _game()
	_tick(g, 0.2)
	g._save_run()
	var base: Dictionary = save.load_run()
	g.free()
	var old: Dictionary = base.duplicate(true)
	old.erase("rewards")
	old["counters"]["relic_offers_pending"] = 2
	g = _game(old)
	_tick(g, DT)
	check(g.rewards.showing == "reward" and g.rewards.items.size() == 2, "old save: two pending offers and no rewards give two rows")
	check(g.rewards.tap() and g.reward_layer != null and g.reward_layer.rows.size() == 2, "old save: the reward screen shows two rows")
	g.free()
	var bad: Dictionary = base.duplicate(true)
	bad["rewards"] = {"items": [
		{"kind": "relic", "n": 1, "ids": ["ghost_relic", "hourglass"], "cursed": "ghost_curse"},
		{"kind": "relic", "n": 1, "ids": ["ghost_only"]},
		{"kind": "spell", "n": 1, "ids": ["ghost_spell"]}
	], "luck": ["1", "1"]}
	g = _game(bad)
	check(g.rewards.items.size() == 1 and g.rewards.items[0].ids == ["hourglass"] and g.rewards.items[0].cursed == "", "old save: unknown ids and cursed relic are dropped")
	_tick(g, DT)
	check(g.rewards.showing == "reward" and g.rewards.items.size() == 1, "old save: the known reward keeps its ribbon")
	g.free()

func _test_fair_closed() -> void:
	save._reset_fields()
	var g = _game()
	g.shop_pending = true
	_tick(g, DT)
	check(g.rewards.tap() and g.shop.visiting() and not g.shop.visit.is_empty(), "fair resume: the fair is open in the middle of a visit")
	var fair: Dictionary = save.load_run()
	g.free()
	save.load_data()
	g = _game(fair)
	g.rewards.tick(0.0)
	check(g.shop.visiting() and g.rewards.showing == "" and g.reward_layer == null, "fair resume: a fair closed in the middle of the visit opens at once, without a ribbon")
	g.free()
