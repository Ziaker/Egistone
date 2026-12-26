extends SceneTree
## After a choice (spell, relic, fair) the board comes back with a 3-2-1 (creator, 2026-12-23): 3 s in which the player finds their place
## and nothing of the run moves. Pause, focus loss, save, two choices in a row, an aim and a stage already won. The clock is stepped by hand.
## Run: godot --headless --path . -s res://tests/test_count_back.gd -- --fresh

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
	_run.call_deferred()


func _game(resume := {}, stage := ""):
	var g = load("res://scripts/game_3d.gd").new("ra", false, resume, stage)
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	g.count_back = true
	return g


func _tick(g, s: float) -> void:
	for i in roundi(s / DT):
		var cd = g.count_layer
		if cd != null:
			cd.set_process(false)
			cd._process(DT)
		g._process(DT * Engine.time_scale)
		g.board._process(DT * Engine.time_scale)


## Takes a card without the show of the pick.
func _take(layer, id: String) -> void:
	layer.closed.emit(id)
	layer.free()


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	save.path = "user://test_save.json"
	save.run_path = "user://test_run.json"
	save._reset_fields()
	save.clear_all_runs()
	await _test_tail()   # the only one that waits for frames
	_test_count()
	_test_two()
	_test_pause()
	_test_save()
	_test_aim()
	_test_fair()
	_test_won()
	save.clear_all_runs()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_count() -> void:
	var g = _game()
	var sid: String = g.spells.order[0]
	g.phase = 6
	g.time = 400.0
	g.board.rise_offset = 20.0
	g.board.rise_pause = 0.0
	g.seq_level = 3
	g.seq_timer = 1.2
	g.mummy_timer = 9.0
	g.spells.divine_light_left = 5.0
	var time0: float = g.run_time
	g._open_upgrade_modal([sid])
	_take(g.upgrade_layer, sid)
	check(g.counting and g.count_layer != null and g.count_layer._lbl.text == "3" and not g.board.running, "the choice closes on a 3, the board waits")
	check(not g.count_layer.disc, "no dark disc over the stones")
	check(g.count_layer.find_children("*", "Control", true, false)[0].mouse_filter == Control.MOUSE_FILTER_STOP, "no tap reaches the board")
	_tick(g, 1.5)
	check(g.count_layer._lbl.text == "2", "then 2")
	_tick(g, 1.0)
	check(g.count_layer._lbl.text == "1", "then 1")
	_tick(g, 0.4)
	check(g.counting and not g.board.running, "2.9 s: still waiting")
	check(g.board.rise_offset == 20.0 and g.seq_timer == 1.2 and g.mummy_timer == 9.0 and g.spells.divine_light_left == 5.0 and g.run_time == time0,
		"nothing of the run moved: rise, sequence, waves, spell, clock")
	_tick(g, 0.2)
	check(not g.counting and not g.choosing_upgrade and g.board.running and (g.count_layer == null or not g.count_layer.visible), "3 s: the run goes on")
	_tick(g, 0.5)
	check(g.mummy_timer < 9.0 and g.seq_timer < 1.2 and g.spells.divine_light_left < 5.0 and g.run_time > time0, "and everything moves again")
	g.spells.divine_light_left = 0.0
	_tick(g, 1.0)
	check(g.board.rise_offset != 20.0, "the stack rises again too")
	g.free()


func _test_two() -> void:
	var g = _game()
	g.score = 5000
	g.spells.next_upgrade_score = 5000
	g.relic_offers_pending = 1
	g._try_open_choices()
	check(g.rewards.items.size() == 2, "two rewards wait on the one screen")
	var picks := []
	for i in g.rewards.items.size():
		picks.append(String(g.rewards.options(i)[0]))
	g._open_rewards()
	var layer = g.reward_layer
	g.rewards.take_all(picks)
	layer.closed.emit()
	layer.free()
	check(g.counting and g.count_layer._lbl.text == "3", "two choices in a row: one 3-2-1 after both")
	check(picks[0] in g.relics and g.spells.get_level(picks[1]) == 2, "both rewards were applied")
	g.free()


func _test_pause() -> void:
	var g = _game()
	g._open_relic_modal(["feather_of_maat"])
	g.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not g.paused, "the back button does not pause the choice")
	_take(g.relic_layer, "feather_of_maat")
	_tick(g, 2.0)
	g.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(g.paused and g.pause_layer != null and not g.count_layer.visible, "but it pauses the 3-2-1, which leaves the screen to the menu")
	_tick(g, 4.0)
	check(g.counting and not g.board.running, "and does not run out under it")
	g._toggle_pause()
	check(g.count_layer.visible and g.count_layer._lbl.text == "3" and not g.board.running, "back from the pause it starts again from 3")
	_tick(g, 2.9)
	check(not g.board.running, "3 whole seconds")
	_tick(g, 0.2)
	check(g.board.running, "and the run goes on")
	g.free()


func _test_save() -> void:
	save.clear_all_runs()
	var g = _game()
	g.relic_offers_pending = 1
	g._try_open_choices()
	var pick := String(g.rewards.options(0)[0])
	g._open_rewards()
	var layer = g.reward_layer
	g.rewards.take_all([pick])
	layer.closed.emit()
	layer.free()
	check(pick in save.load_run().get("relics", []), "the relic is saved as the 3-2-1 starts")
	_tick(g, 1.0)
	g.score = 777
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	var d: Dictionary = save.load_run()
	check(g.paused and int(d.get("score", 0)) == 777, "a call in the 3-2-1 pauses and saves")
	g.free()
	g = _game(d)
	check(not g.choosing_upgrade and pick in g.relics and g.relic_offers_pending == 0 and g.rewards.items.is_empty(), "the resumed run has the relic and does not ask again")
	g.free()


func _test_aim() -> void:
	var g = _game()
	var sid: String = g.spells.order[0]
	g.spells.spells[sid].charge = 100.0
	g._begin_spell_aim(sid)
	var slow := Engine.time_scale
	var left: float = g.spells.aim_time_left
	g._open_relic_modal(["feather_of_maat"])
	_take(g.relic_layer, "feather_of_maat")
	_tick(g, 2.0)
	check(is_equal_approx(Engine.time_scale, 1.0) and g.spells.aim_time_left == left, "an open aim waits for the 3-2-1")
	_tick(g, 1.1)
	check(slow < 1.0 and is_equal_approx(Engine.time_scale, slow) and g.spells.aiming_spell == sid, "and goes on in slow motion")
	g._drop_aim()
	g.free()


func _test_fair() -> void:
	var g = _game()
	g.phase = 5
	g.shop_pending = true
	g.relic_offers_pending = 1
	g._try_open_choices()
	var pick := String(g.rewards.options(0)[0])
	g._open_rewards()
	var layer = g.reward_layer
	g.rewards.take_all([pick])
	layer.closed.emit()
	layer.free()
	check(g.counting and not g.board.running and not g.shop.visiting() and g.shop_pending, "the reward closes on the 3-2-1, the fair waits")
	_tick(g, 3.1)
	check(not g.counting and g.board.running and not g.shop.visiting() and g.rewards.showing == "", "the run goes on; the fair still waits the gap")
	_tick(g, 0.5)
	check(g.rewards.showing == "fair" and not g.shop.visiting(), "the fair ribbon comes after the reward")
	check(g.rewards.tap() and g.shop.visiting(), "the tap opens the fair")
	g.shop.leave_visit()
	g.shop.resume_run()
	check(g.counting and not g.board.running, "the fair gives the board back on a 3-2-1")
	_tick(g, 3.1)
	check(g.board.running and not g.choosing_upgrade, "and the run goes on")
	g.free()


## The launch of the board sounds in the last 0.55 s of the clip, after the run has started: nothing of the layer is left on screen,
## and it goes away with the sound or with the run.
func _test_tail() -> void:
	for early in [false, true]:
		var g = _game()
		g._open_relic_modal(["feather_of_maat"])
		_take(g.relic_layer, "feather_of_maat")
		var cd = g.count_layer
		var voice: AudioStreamPlayer = cd._player
		cd.set_process(false)
		voice.seek(3.0)
		_tick(g, 3.1)
		check(g.board.running and is_instance_valid(cd) and voice.playing and not cd.visible and cd.find_children("*", "Control", true, false).all(func(c): return not c.is_visible_in_tree()),
			"3 s: the run goes on, the launch is still heard, nothing covers the board")
		if early:
			g.free()
			check(not is_instance_valid(cd) and not is_instance_valid(voice), "a run left in that moment takes the sound along")
			return
		var t0 := Time.get_ticks_msec()
		while is_instance_valid(cd) and Time.get_ticks_msec() - t0 < 3000:
			await process_frame
		check(not is_instance_valid(cd), "the layer goes away when the sound ends (%d ms)" % (Time.get_ticks_msec() - t0))
		g.free()


func _test_won() -> void:
	var g = _game({}, "ra_1")
	g._open_upgrade_modal([g.spells.order[0]])
	g.score = 1 << 24
	g.stage = g.stage.duplicate(true)
	g.stage.goal = {"type": "score", "target": 100}
	_take(g.upgrade_layer, g.spells.order[0])
	check(not g.counting, "a stage already won does not count: the victory comes at once")
	g.free()
