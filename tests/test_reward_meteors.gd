extends SceneTree
## The notice of a reward on the board (scripts/ui/reward_meteors.gd; decisions.md §62) on the real game: the slow
## motion over a clear, its clocks, the stops that end it and the reduced motion path.
## Run: godot --headless --path . -s res://tests/test_reward_meteors.gd -- --fresh

const DT := 1.0 / 60.0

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

func _item(ids: Array) -> Dictionary:
	return {"kind": "relic", "n": 1, "ids": ids, "cursed": ""}

func _clear(g, cols: Array, row := Board.ROWS - 1) -> void:
	for c in cols:
		var b: Dictionary = g.board.grid[row][c]
		b.s = Board.S.CLEAR
		b.pop = Board.POP_TIME
	g.reward_meteors.note_clear()

func _ticks(g, s: float) -> void:
	for i in int(ceil(s / DT - 0.0001)):
		g.reward_meteors.tick(DT)

func _done(g) -> void:
	Engine.time_scale = 1.0
	g.free()

func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	save.path = "user://test_save.json"
	save.run_path = "user://test_run.json"
	save._reset_fields()
	save.clear_all_runs()
	var st = root.get_node("Settings")
	var motion = st.values.get("reduce_motion", "auto")
	st.values["reduce_motion"] = "off"
	_test_no_clear()
	_test_clear()
	_test_sound()
	_test_dark()
	_test_veil_under_ribbon()
	_test_landings()
	_test_single_tick()
	_test_pause()
	_test_choosing_upgrade()
	_test_aiming()
	_test_aim_mid()
	_test_drag()
	_test_reduce_motion(st)
	_test_five_stones()
	Engine.time_scale = 1.0
	st.values["reduce_motion"] = motion
	save.clear_all_runs()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(0 if fails == 0 else 1)

func _test_no_clear() -> void:
	var g = _game()
	g.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	_ticks(g, 0.2)
	check(g.reward_meteors.t == -1.0, "without a clear the notice never starts")
	check(Engine.time_scale == 1.0, "without a clear the clock stays normal")
	check(not g.sfx_last.has("choice_notice"), "without a clear the trumpet does not play")
	_done(g)

func _test_clear() -> void:
	var g = _game()
	_clear(g, [1, 2, 3])
	g.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	check(g.reward_meteors.t == 0.0 and g.reward_meteors.visible, "a clear with a reward starts the notice at once")
	check(is_equal_approx(Engine.time_scale, 0.15), "the notice slows the game to 0.15")
	check(g.rewards.announced and absf(g.rewards.arriving - 0.52) < 0.02, "the ribbon waits for the notice (0.52 s)")
	_ticks(g, 0.40)
	check(is_equal_approx(Engine.time_scale, 1.0), "the slow motion is over after 0.40 s")
	_ticks(g, 1.90)
	check(g.reward_meteors.t == -1.0 and not g.reward_meteors.visible, "the notice is gone after 2.3 s")
	_done(g)

func _test_sound() -> void:
	var g = _game()
	check(g.sfx.has("choice_notice"), "the game loads the trumpet of the notice")
	check(load("res://scripts/sound_mix.gd").sfx_channel("choice_notice") == "ui_cards", "the trumpet plays on the ui_cards channel")
	_clear(g, [1, 2, 3])
	check(not g.sfx_last.has("choice_notice"), "before the reward the trumpet has not played")
	g.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	check(g.sfx_last.has("choice_notice"), "the trumpet plays when the reward starts the notice")
	_done(g)

func _test_dark() -> void:
	var g = _game()
	_clear(g, [1, 2, 3])
	g.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	_ticks(g, 0.10)
	check(absf(g.reward_meteors._dark - 0.20) < 0.01 and g.reward_meteors._veil.visible, "after 0.10 s the screen is 20 % darker")
	_ticks(g, 0.40)
	check(absf(g.reward_meteors._dark - 0.20) < 0.01, "the dark holds at 0.50 s, while the cards are still in their cells")
	_ticks(g, 0.30)
	check(g.reward_meteors._dark == 0.0 and not g.reward_meteors._veil.visible, "the dark is gone 0.18 s after the first card leaves (0.80 s)")
	_done(g)

func _test_veil_under_ribbon() -> void:
	var g = _game()
	var veil: Control = g.reward_meteors._veil
	check(veil.get_parent() == g.hud and g.reward_ribbon.get_parent() == g.hud, "the dark and the ribbon share the HUD as parent")
	check(veil.get_index() < g.reward_ribbon.get_index(), "the dark is drawn under the ribbon")
	_done(g)

func _test_landings() -> void:
	var g = _game()
	_clear(g, [1, 2, 3])
	g.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	_ticks(g, 0.90)
	check(g.reward_meteors._landed == 0, "no card has landed 0.90 s into the notice")
	_ticks(g, 0.30)
	check(g.reward_meteors._landed == 3, "the three cards have landed by 1.2 s")
	_done(g)

func _test_single_tick() -> void:
	var g = _game()
	_clear(g, [1, 2, 3])
	g.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	g.reward_meteors.tick(0.33)
	check(g.reward_meteors.t <= 0.05 + 0.00001, "a 0.33 s tick advances the notice by at most 0.05 s")
	_done(g)

func _test_pause() -> void:
	var g = _game()
	_clear(g, [1, 2, 3])
	g.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	g.paused = true
	g.reward_meteors.tick(0.0)
	check(is_equal_approx(Engine.time_scale, 1.0), "a pause gives the clock back")
	check(g.reward_meteors.t >= 0.0, "the notice stays on screen under the pause")
	g.paused = false
	_done(g)

func _test_choosing_upgrade() -> void:
	var g = _game()
	_clear(g, [1, 2, 3])
	g.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	g.choosing_upgrade = true
	g.reward_meteors.tick(DT)
	check(g.reward_meteors.t == -1.0 and is_equal_approx(Engine.time_scale, 1.0), "a choice ends the notice and gives the clock back")
	_done(g)
	var g2 = _game()
	_clear(g2, [1, 2, 3])
	g2.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	_ticks(g2, 0.10)
	g2.choosing_upgrade = true
	g2.reward_meteors.tick(DT)
	check(g2.reward_meteors._dark == 0.0 and not g2.reward_meteors._veil.visible, "a choice during the dark puts the dark out at once")
	_done(g2)

func _test_aiming() -> void:
	var g = _game()
	g.spells.aiming_spell = g.spells.order[0]
	_clear(g, [1, 2, 3])
	g.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	check(g.reward_meteors.t == 0.0 and g.reward_meteors.visible, "the notice shows during an aim")
	check(Engine.time_scale == 1.0, "an aim keeps its clock (the notice does not slow it)")
	_ticks(g, 0.30)
	check(g.reward_meteors._dark == 0.0, "an aim already on before the reward leaves the screen undarkened")
	g.spells.aiming_spell = ""
	_done(g)

func _test_aim_mid() -> void:
	var g = _game()
	_clear(g, [1, 2, 3])
	g.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	_ticks(g, 0.10)
	g.spells.aiming_spell = g.spells.order[0]
	_ticks(g, 0.25)
	check(g.reward_meteors._dark == 0.0, "an aim that starts in the middle of the notice puts the dark out")
	g.spells.aiming_spell = ""
	_done(g)

func _test_drag() -> void:
	var g = _game()
	_clear(g, [1, 2, 3])
	g.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	check(g.board.running, "the slow motion leaves the drag running")
	_ticks(g, 0.4)
	check(g.board.running, "the drag still runs after the slow motion")
	_done(g)

func _test_reduce_motion(st) -> void:
	var was = st.values.get("reduce_motion", "off")
	st.values["reduce_motion"] = "on"
	var g = _game()
	_clear(g, [1, 2, 3])
	g.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	check(Engine.time_scale == 1.0, "with reduce motion the game is not slowed")
	check(absf(g.rewards.arriving - 0.66) < 0.02, "with reduce motion the ribbon waits 0.66 s")
	check(g.sfx_last.has("choice_notice"), "with reduce motion the trumpet still plays")
	_ticks(g, 0.30)
	check(g.reward_meteors._dark == 0.0 and not g.reward_meteors._veil.visible, "with reduce motion the dark stays off in the middle of the notice")
	_ticks(g, 0.40)
	check(g.reward_meteors._dark == 0.0, "with reduce motion the dark stays off to the end")
	check(g.reward_meteors.t == -1.0 and not g.reward_meteors.visible, "with reduce motion the notice is gone after 0.7 s")
	st.values["reduce_motion"] = was
	_done(g)

func _test_five_stones() -> void:
	var g = _game()
	_clear(g, [1, 2, 3, 4, 5])
	g.rewards.add(_item(["feather_of_maat", "hourglass", "papyrus_sandals"]))
	var from: Array = g.reward_meteors._from
	check(from.size() == 3, "three cards pick three of the five stones")
	check(from.size() == 3 and from[0].c.x < from[1].c.x and from[1].c.x < from[2].c.x, "the three cells are ordered left to right")
	var lit: Array = g.reward_meteors._lit
	var all_five := lit.size() == 5
	for c in [1, 2, 3, 4, 5]:
		var b = g.board.grid[Board.ROWS - 1][c]
		all_five = all_five and lit.any(func(f): return is_same(f.b, b))
	check(all_five, "the dark leaves out all five stones of the match, not only the three with cards")
	_done(g)
