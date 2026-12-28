extends SceneTree
## The rules of the run's reward ribbon (scripts/modes/reward_queue.gd; decisions.md §60) on the real game: the 8 s clock,
## the draw at time over with its own dice, the clock stopped by the run's pauses, the tap that opens the single screen and
## the rows' rules and take_all.
## Run: godot --headless --path . -s res://tests/test_reward_ribbon.gd -- --fresh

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

func _game(resume := {}, stage := ""):
	var g = load("res://scripts/game_3d.gd").new("ra", false, resume, stage)
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	g.spells.next_upgrade_score = 1 << 30
	for k in ["apep", "mummy", "sand", "seal", "ink"]:
		g.set(k + "_timer", 1e9)
	return g

func _tick(g, s: float, until := Callable()) -> float:
	var t := 0.0
	while t < s - 0.0001 and not (until.is_valid() and until.call()):
		g._process(DT * Engine.time_scale)
		g.board._process(DT * Engine.time_scale)
		t += DT
	return t

func _relic(n: int, ids: Array, cursed := "") -> Dictionary:
	return {"kind": "relic", "n": n, "ids": ids, "cursed": cursed}

func _spell(n: int, ids: Array) -> Dictionary:
	return {"kind": "spell", "n": n, "ids": ids, "cursed": ""}

func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	save.path = "user://test_save.json"
	save.run_path = "user://test_run.json"
	save._reset_fields()
	save.clear_all_runs()
	_test_clock()
	_test_notice()
	_test_draw()
	_test_seed()
	_test_stops()
	_test_tap()
	_test_take_all()
	Engine.time_scale = 1.0
	save.clear_all_runs()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(0 if fails == 0 else 1)

func _test_clock() -> void:
	var g = _game()
	g.phase = 2
	g.board.rise_pause = 0.0
	g.mummy_timer = 500.0
	g.sand_timer = 500.0
	g.rewards.add(_relic(1, ["feather_of_maat", "hourglass"]))
	_tick(g, DT)
	check(g.rewards.showing == "reward" and is_equal_approx(g.rewards.left, 8.0), "the reward ribbon starts with 8 s")
	check(g.board.running, "the board runs under the ribbon")
	var rise0: float = g.board.rise_offset
	var wave0 := [g.mummy_timer, g.sand_timer]
	_tick(g, 0.5)
	check(g.board.rise_offset > rise0, "the stack rises under the ribbon")
	check(g.mummy_timer < wave0[0] - 0.3 and g.sand_timer < wave0[1] - 0.3, "the wave timers run under the ribbon")
	_tick(g, 7.4)
	check(g.rewards.showing == "reward" and absf(g.rewards.left - 0.1) < 0.05, "still up at 7.9 s (%.2f s left)" % g.rewards.left)
	g.rewards.add(_relic(2, ["papyrus_sandals", "oil_lamp"]))
	check(is_equal_approx(g.rewards.left, 8.0), "a second reward at 7.9 s restarts the ribbon to 8 s")
	var t := _tick(g, 8.5, func(): return g.rewards.showing == "drawn")
	check(g.rewards.showing == "drawn" and t >= 7.95 and t <= 8.15, "the draw comes 8 s after the restart (%.2f s)" % t)
	check(g.rewards.prizes.size() == 2 and g.board.running, "one card for each reward, the board goes on")
	g.free()

func _test_notice() -> void:
	var g = _game()
	var got: Array = []
	g.rewards.added.connect(func(item): got.append(item))
	var a := _relic(1, ["feather_of_maat", "hourglass"])
	var b := _spell(1500, [g.spells.order[0]])
	g.rewards.add(a)
	g.rewards.add(b)
	check(got.size() == 2 and got[0] == a and got[1] == b, "added is emitted once per add with that item")
	g.free()
	g = _game()
	g.rewards.announce(0.84)
	check(is_equal_approx(g.rewards.arriving, 0.84) and g.rewards.announced, "announce holds the ribbon for the notice")
	g.rewards.announce(0.2)
	check(is_equal_approx(g.rewards.arriving, 0.84), "a smaller announce does not shorten the wait")
	g.free()
	g = _game()
	g.rewards.add(_relic(1, ["feather_of_maat", "hourglass"]))
	g.rewards.arriving = 0.84
	_tick(g, 0.7)
	check(g.rewards.showing == "", "the ribbon waits while the notice has not arrived")
	_tick(g, 0.16)
	check(g.rewards.showing == "reward" and g.rewards.left > 7.8, "the ribbon comes in shortly after the notice")
	g.free()
	g = _game()
	g.phase_hold = 1.35
	g.rewards.add(_relic(1, ["feather_of_maat", "hourglass"]))
	g.rewards.arriving = 0.0
	g.rewards.announced = true
	_tick(g, DT)
	check(g.rewards.showing == "reward" and g.rewards.early, "the announced ribbon comes in under the phase banner")
	_tick(g, 1.0)
	check(is_equal_approx(g.rewards.left, 8.0), "its clock waits while the banner is read")
	_tick(g, 0.8)
	check(g.rewards.left < 8.0 and g.rewards.left > 7.4, "it counts once the banner is gone (%.2f s left)" % g.rewards.left)
	g.free()
	g = _game()
	g.phase_hold = 1.0
	g.rewards.add(_relic(1, ["feather_of_maat", "hourglass"]))
	g.rewards.arriving = 0.0
	g.rewards.announced = false
	_tick(g, 0.5)
	check(g.rewards.showing == "", "without the notice the ribbon waits for the banner (as today)")
	g.free()
	g = _game()
	g.rewards.add(_relic(1, ["feather_of_maat", "hourglass"]))
	g.rewards.arriving = 0.0
	g.rewards.announced = false
	_tick(g, DT)
	check(g.rewards.showing == "reward", "the ribbon is up before the announce test")
	g.rewards.announce(0.5)
	check(is_equal_approx(g.rewards.arriving, 0.0) and not g.rewards.announced, "announce is ignored while the ribbon is up")
	g.free()
	g = _game()
	g.spells.ankh_phase = "choose"
	g.spells.ankh_choose_left = 3.0
	g.rewards.add(_relic(1, ["feather_of_maat", "hourglass"]))
	g.rewards.arriving = 0.5
	_tick(g, 0.6)
	check(is_equal_approx(g.rewards.arriving, 0.0) and g.rewards.showing == "", "the notice wait goes on during the Ankh choice")
	g.spells.ankh_phase = ""
	_tick(g, DT)
	check(g.rewards.showing == "reward", "the ribbon comes as soon as the Ankh is closed")
	g.free()

func _test_draw() -> void:
	var g = _game()
	var s0: String = g.spells.order[0]
	var s1: String = g.spells.order[1]
	g.rewards.add(_relic(1, ["feather_of_maat", "hourglass"], "red_crown_of_set"))
	g.rewards.add(_spell(1500, [s0, s1]))
	_tick(g, DT)
	g.rng_relics.seed = 4242
	var dice0: int = g.rng_relics.state
	g.rewards.left = 0.0
	_tick(g, DT)
	check(g.rewards.showing == "drawn" and g.rewards.prizes.size() == 2, "time over: one card per reward is shown")
	check(g.rewards.prizes.all(func(p): return (p.id in ["feather_of_maat", "hourglass"] and p.id in g.relics) if p.kind == "relic" else (p.id in [s0, s1] and g.spells.get_level(p.id) == 2)), "each drawn card is normal and applied at once")
	check(not ("red_crown_of_set" in g.relics), "the cursed card is never drawn")
	check(g.rng_relics.seed == 4242 and g.rng_relics.state == dice0, "the draw uses its own dice (rng_relics untouched)")
	check(not g.paused and not g.counting and not g.choosing_upgrade and g.board.running and g.reward_layer == null, "the draw has no pause and no 3-2-1")
	g.free()

func _seeded_draw(board_: int) -> Array:
	var g = _game()
	g.board_seed = board_
	g.rewards.setup(g)
	g.rewards.add(_relic(1, ["feather_of_maat", "hourglass", "papyrus_sandals"]))
	g.rewards.add(_spell(1500, [g.spells.order[0], g.spells.order[1]]))
	_tick(g, DT)
	g.rewards.left = 0.0
	_tick(g, DT)
	var out: Array = []
	for p in g.rewards.prizes:
		out.append(String(p.id))
	g.free()
	return out

func _test_seed() -> void:
	var a := _seeded_draw(123456)
	var b := _seeded_draw(123456)
	check(a.size() == 2 and a == b, "the same seed draws the same (%s)" % [a])

func _test_stops() -> void:
	var g = _game()
	g.rewards.add(_relic(1, ["feather_of_maat", "hourglass"]))
	_tick(g, DT)
	check(g.rewards.showing == "reward" and g.rewards.left > 7.9, "the ribbon is up for the stops")
	var l: float = g.rewards.left
	g._toggle_pause()
	_tick(g, 1.0)
	check(is_equal_approx(g.rewards.left, l) and g.rewards.showing == "reward", "the clock stops under the pause")
	g._toggle_pause()
	_tick(g, 0.3)
	check(g.rewards.left < l - 0.2, "it runs again after the pause")
	l = g.rewards.left
	g.spells.spells["line_cut"].charge = 100.0
	g._begin_spell_aim("line_cut")
	check(g.spells.aiming_spell == "line_cut", "the player can aim under the ribbon")
	_tick(g, 1.0)
	check(is_equal_approx(g.rewards.left, l) and g.spells.aiming_spell == "line_cut", "the clock stops during the aim")
	g._drop_aim()
	_tick(g, 0.3)
	check(g.rewards.left < l - 0.2, "it runs again after the aim")
	l = g.rewards.left
	g.spells.ankh_phase = "choose"
	g.spells.ankh_choose_left = 3.0
	_tick(g, 1.0)
	check(is_equal_approx(g.rewards.left, l) and g.spells.ankh_phase == "choose", "the clock stops while the Ankh is chosen")
	g.spells.ankh_phase = ""
	_tick(g, 0.3)
	check(g.rewards.left < l - 0.2, "it runs again after the Ankh")
	l = g.rewards.left
	g.counting = true
	g.board.running = false
	_tick(g, 1.0)
	check(is_equal_approx(g.rewards.left, l), "the clock stops during the 3-2-1")
	g.counting = false
	g.board.running = true
	_tick(g, 0.3)
	check(g.rewards.left < l - 0.2, "it runs again after the 3-2-1")
	Engine.time_scale = 1.0
	g.free()

func _test_tap() -> void:
	var g = _game()
	var s0: String = g.spells.order[0]
	var s1: String = g.spells.order[1]
	g.rewards.add(_relic(1, ["heavy_heart", "djed_pillar"], "red_crown_of_set"))
	g.rewards.add(_relic(2, ["heavy_heart", "djed_pillar"]))
	g.rewards.add(_spell(1500, [s0, s1]))
	g.rewards.add(_spell(3000, [s0]))
	_tick(g, DT)
	check(g.rewards.showing == "reward", "the ribbon of rewards is up")
	check(g.rewards.tap(), "a tap opens the single screen")
	check(g.reward_layer != null and not g.board.running and g.choosing_upgrade, "the run stops under the screen")
	var q = g.rewards
	var picks := ["", "", "", ""]
	check(q.can_take(0, "heavy_heart", picks) and q.can_take(1, "heavy_heart", picks), "a non-stackable relic is offered once")
	picks[0] = "heavy_heart"
	check(not q.can_take(1, "heavy_heart", picks), "the same non-stackable relic cannot be picked twice")
	picks[0] = ""
	g.relics.append_array(["djed_pillar", "djed_pillar"])
	check(q.can_take(0, "djed_pillar", picks), "the max_copies relic takes a 3rd copy")
	picks[1] = "djed_pillar"
	check(not q.can_take(0, "djed_pillar", picks), "the pick of another row counts toward max_copies")
	g.relics.resize(g.relics.size() - 2)
	picks = ["", "", "", ""]
	var base: int = g.spells.get_level(s0)
	check(q.spell_level(3, s0, picks) == base, "spell_level starts at the run's level")
	picks[2] = s0
	check(q.spell_level(3, s0, picks) == base + 1, "spell_level counts the pick of the row before")
	check(q.can_take(3, s0, picks), "the same spell can be picked in the row after")
	g.spells.upgrade_spell(s0)
	check(q.spell_level(3, s0, picks) == base + 2, "the next row sees the higher level")
	check(not q.can_take(3, s0, picks), "two rows cannot pass the spell's max level")
	g.free()

func _test_take_all() -> void:
	var g = _game()
	var s0: String = g.spells.order[0]
	var s1: String = g.spells.order[1]
	g.rewards.add(_relic(1, ["heavy_heart", "djed_pillar"]))
	g.rewards.add(_spell(1500, [s0, s1]))
	g.rewards.add(_relic(2, ["feather_of_maat", "hourglass"]))
	_tick(g, DT)
	var lv0: int = g.spells.get_level(s0)
	var lv1: int = g.spells.get_level(s1)
	var n: int = g.relics.size()
	g.rewards.take_all(["heavy_heart", s0, "feather_of_maat"])
	check("heavy_heart" in g.relics and "feather_of_maat" in g.relics and g.relics.size() == n + 2, "take_all applies the relic of every row")
	check(g.spells.get_level(s0) == lv0 + 1 and g.spells.get_level(s1) == lv1, "take_all applies the spell of its row")
	check(g.rewards.items.is_empty() and g.rewards.showing == "", "the rows and the ribbon are closed")
	g.free()
