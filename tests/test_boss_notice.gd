extends SceneTree
## The 5 s notice before an Endless boss (creator, 2026-12-28; scripts/ui/boss_notice.gd): the rules live in
## scripts/game_3d.gd and scripts/modes/reward_queue.gd. Run:
## godot --headless --path . -s res://tests/test_boss_notice.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const DT := 1.0 / 60.0

var passes := 0
var fails := 0
var save
var settings
var data
var bf
var journey


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _clean() -> void:
	save.clear_all_runs()


func _game(resume := {}, stage := ""):
	var g = load("res://scripts/game_3d.gd").new("ra", false, resume, stage)
	g.probe_lock = true
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	g.spells.next_upgrade_score = 1 << 30
	for k in ["apep", "mummy", "sand", "seal", "ink", "metal", "chameleon"]:
		g.set(k + "_timer", 1e9)
	return g


## An Endless board ready for the boss phase: nothing owed, nothing moving, top row empty.
func _ready_phase(g, ph: int) -> void:
	g.phase = ph
	g.boss_beaten = 0
	g.score = data.phase_start_points(ph) + 123
	g.shown_score = float(g.score)
	g.phase_hold = 0.0
	g.phase_banner_due = false
	g.banner_left = 0.0
	g.callout_left = 0.0
	g.relic_offers_pending = 0
	g.upgrade_due = false
	g.shop_pending = false
	g.rewards.items.clear()
	g.rewards.prizes.clear()
	g.rewards.showing = ""
	g.rewards.left = 0.0
	g.rewards._gap = 0.0
	g.rewards.arriving = 0.0
	g.rewards.announced = false
	g.rewards.early = false
	g.spells.next_upgrade_score = 1 << 30
	g.spells.aiming_spell = ""
	g.spells.ankh_phase = ""
	g.count_back = false
	g.counting = false
	g.choosing_upgrade = false
	g.board.running = true
	g.board.chain = 1
	g.board.over = false
	g.board.grace = 0.0
	g.board.rise_pause = 0.0
	g.board.rise_offset = 0.0
	g.board.drag_active = false
	g.board.input_locked = false
	g.board.rise_held = false
	for k in ["apep", "mummy", "sand", "seal", "ink", "metal", "chameleon"]:
		g.set(k + "_timer", 1e9)


func _connect_scene(scene, seen: Array) -> void:
	scene.covered.connect(func() -> void: seen.append("covered"))
	scene.revealed.connect(func() -> void: seen.append("revealed"))
	scene.finished.connect(func() -> void: seen.append("finished"))


func _drive(scene, seen: Array, name: String, limit := 600) -> int:
	var steps := 0
	while not seen.has(name) and steps < limit:
		scene._process(DT)
		steps += 1
	return steps


## Drives a cutscene on screen to finished and returns the signals seen.
func _finish_cutscene(g) -> Array:
	var seen := []
	if g.boss_scene == null:
		return seen
	var scene = g.boss_scene
	scene.set_process(false)
	_connect_scene(scene, seen)
	scene.skip()
	_drive(scene, seen, "finished")
	return seen


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	save.path = "user://test_save.json"
	save.run_path = "user://test_run.json"
	save._reset_fields()
	save.clear_all_runs()
	settings = root.get_node("Settings")
	settings.reset_to_defaults()
	data = root.get_node("Data")
	bf = load("res://scripts/boss_fight.gd")
	journey = load("res://scripts/journey.gd")
	journey.boss_trials = true
	Engine.time_scale = 1.0
	_test_starts()
	_test_waits()
	_test_rival_and_cutscene()
	_test_rise()
	_test_swap()
	_test_clocks()
	_test_no_waves()
	_test_timing_and_lock()
	_test_reward_during_notice()
	_test_save_restore()
	_test_dropped()
	_test_sounds()
	Engine.time_scale = 1.0
	settings.reset_to_defaults()
	save.clear_all_runs()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(0 if fails == 0 else 1)


func _test_starts() -> void:
	_clean()
	var g = _game()
	_ready_phase(g, 10)
	g._process(DT)
	check(g.boss_notice != null and g.boss_scene == null, "phase 10: the notice starts before the cutscene")
	check(g.boss_next != "" and g.boss_next != g.god_id and bf.can_fight(g.boss_next) and g.boss_next in bf.rivals(g.god_id),
		"phase 10: a fightable rival other than the player's god is drawn")
	check(g.board.rise_held, "the stack is held from the first frame of the notice")
	var rival: String = g.boss_next
	var state_after: int = g.rng_curses.state
	for i in 30:
		g._process(DT)
	check(g.boss_next == rival and g.rng_curses.state == state_after, "the rival is drawn once and kept")
	g.free()
	# Death Mask forces the boss at another phase
	_clean()
	var m = _game()
	_ready_phase(m, 4)
	m.cards.mask_phase = 4
	check(m._boss_due(), "Death Mask: the boss is due at phase 4")
	m._process(DT)
	check(m.boss_notice != null and m.boss_next != "" and m.boss_next != m.god_id, "Death Mask: the notice starts at phase 4")
	m.free()
	# Journey, daily event and a resumed fight have no notice
	_clean()
	var j = _game({}, "ra_1")
	_ready_phase(j, 10)
	j._process(DT)
	check(not j._boss_due() and j.boss_notice == null, "Journey: no notice")
	j.free()
	var d = _game()
	_ready_phase(d, 10)
	d.daily = true
	d._process(DT)
	check(not d._boss_due() and d.boss_notice == null and d.boss_scene == null, "daily: no notice")
	d.free()
	var base = _game()
	base.phase = 10
	base.score = data.phase_start_points(10) + 123
	base.boss_beaten = 0
	var rd: Dictionary = JSON.parse_string(JSON.stringify(base.RunState.serialize(base)))
	base.free()
	rd["boss"] = "anubis"
	rd["boss_next"] = ""
	rd["counters"]["boss_beaten"] = 0
	rd["stage"] = ""
	rd["daily"] = false
	rd["phase"] = 10
	rd["score"] = data.phase_start_points(10) + 123
	var r = _game(rd)
	_ready_phase(r, 10)
	r._process(DT)
	check(r.boss_notice == null and r.boss_scene == null and r.boss != null and r.boss.id == "anubis",
		"a resumed fight starts without a notice")
	r.free()


func _test_waits() -> void:
	_clean()
	var g = _game()
	_ready_phase(g, 10)
	g.phase_hold = 2.0
	g.phase_banner_due = true
	for i in 10:
		g._process(DT)
	check(g.boss_notice == null and g.boss_next == "", "the notice waits for the phase banner")
	g.phase_hold = 0.0
	g.phase_banner_due = false
	g.rewards.add({"kind": "relic", "n": 1, "ids": ["vault_of_ptah"], "cursed": ""})
	for i in 10:
		g._process(DT)
	check(g.boss_notice == null and g.boss_next == "", "the notice waits for the rewards")
	check(g.rewards.showing == "reward", "the reward ribbon came in first")
	g.free()


func _test_rival_and_cutscene() -> void:
	_clean()
	var g = _game()
	_ready_phase(g, 10)
	g._process(DT)
	var rival: String = g.boss_next
	var n := 0
	while g.boss_scene == null and n < 400:
		n += 1
		g._process(DT)
	check(g.boss_scene != null, "the cutscene opens after the notice")
	check(g.boss_next == rival, "the cutscene is the rival drawn for the notice")
	check(g.boss_notice != null, "the notice stays behind the cutscene until covered")
	var seen := _finish_cutscene(g)
	check(seen == ["covered", "revealed", "finished"], "the cutscene still runs covered, revealed, finished")
	check(g.boss_notice == null, "covered frees the notice")
	check(g.boss != null and g.boss.id == rival and g.boss_next == "", "the fight is the rival and boss_next is cleared when it starts")
	g.free()


func _test_rise() -> void:
	_clean()
	var g = _game()
	_ready_phase(g, 10)
	g._process(DT)
	check(g.boss_notice != null and g.board.rise_held, "rise: the notice holds the stack")
	var off0: float = g.board.rise_offset
	var rows0: int = g.board.rows_in
	var held := true
	var refused := true
	var n := 0
	while g.boss_scene == null and n < 400:
		n += 1
		held = held and g.board.rise_held
		refused = refused and not g.board.raise_now()
		g._process(DT)
		g.board._update_rise(DT)
	check(held, "rise: rise_held stays true over the whole notice")
	check(refused, "rise: raise_now is refused during the notice")
	check(is_equal_approx(g.board.rise_offset, off0) and g.board.rows_in == rows0,
		"rise: rise_offset and rows_in do not move over the 5 s (%s / %d)" % [str(g.board.rise_offset), g.board.rows_in])
	check(g.boss_scene != null, "rise: the cutscene opens at the end")
	_finish_cutscene(g)
	check(g.boss != null and not g.board.rise_held and g.board.running, "rise: the fight's board is not held")
	g.board.rise_pause = 0.0
	g.board.rise_offset = 0.0
	check(g.board.raise_now(), "rise: the stack rises again in the fight")
	g.board.step(DT)
	check(g.board.push_active or g.board.rise_offset > 0.0, "rise: the raise moves the stack")
	g.free()


func _test_swap() -> void:
	_clean()
	var g = _game()
	_ready_phase(g, 10)
	g._process(DT)
	check(g.boss_notice != null and not g.board.input_locked, "swap: the notice is up and the player can still play")
	var cell := Vector2i(-1, -1)
	for r in range(BoardScript.ROWS - 1, 0, -1):
		for c in range(BoardScript.COLS - 1):
			if g.board.can_swap(r, c):
				cell = Vector2i(c, r)
				break
		if cell.x >= 0:
			break
	check(cell.x >= 0, "swap: a swap is available")
	var a0 = g.board.grid[cell.y][cell.x]
	var b0 = g.board.grid[cell.y][cell.x + 1]
	check(g.board.try_swap(cell.y, cell.x), "a swap works during the notice")
	check(is_same(g.board.grid[cell.y][cell.x], b0) and is_same(g.board.grid[cell.y][cell.x + 1], a0),
		"swap: the stones really traded places")
	g.free()


func _test_clocks() -> void:
	_clean()
	var g = _game()
	_ready_phase(g, 10)
	g._process(DT)
	check(g.boss_notice != null, "clocks: the notice is up")
	for i in 12:
		g._process(DT)
	var t0: float = g.boss_notice_t
	check(t0 > 0.15, "clocks: the notice runs while the player plays")
	g.paused = true
	for i in 60:
		g._process(DT)
	check(is_equal_approx(g.boss_notice_t, t0), "the notice stands still during the pause")
	g.paused = false
	var sid: String = g.spells.order[0]
	g._open_upgrade_modal([sid])
	check(g.choosing_upgrade and g.upgrade_layer != null, "clocks: a card choice is open")
	for i in 60:
		g._process(DT)
	check(is_equal_approx(g.boss_notice_t, t0), "the notice stands still during a card choice")
	var layer = g.upgrade_layer
	layer.closed.emit(sid)
	layer.free()
	g._process(DT)
	check(g.boss_notice != null and g.boss_notice_t > t0, "the notice goes on after the choice")
	g.free()


func _test_no_waves() -> void:
	_clean()
	var g = _game()
	_ready_phase(g, 10)
	for k in ["apep", "mummy", "sand", "seal", "ink", "metal", "chameleon"]:
		g.set(k + "_timer", 0.1)
	g._process(DT)
	check(g.boss_notice != null, "waves: the notice is up")
	for i in 90:
		g._process(DT)
	var still := true
	for k in ["apep", "mummy", "sand", "seal", "ink", "metal", "chameleon"]:
		still = still and is_equal_approx(float(g.get(k + "_timer")), 0.1)
	check(still, "no wave clock runs during the notice")
	var special := 0
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			var b = g.board.grid[r][c]
			if b != null and String(b.get("sp", "")) != "":
				special += 1
	check(special == 0, "no wave dropped a block during the notice")
	g.free()


func _test_timing_and_lock() -> void:
	_clean()
	var g = _game()
	_ready_phase(g, 10)
	g._process(DT)
	var frames := 0
	while g.boss_scene == null and frames < 400:
		frames += 1
		g._process(DT)
	check(g.boss_scene != null and absf(float(frames) - 300.0) <= 2.0,
		"the cutscene opens at 5 s, +-2 frames (%d frames)" % frames)
	g.free()
	# a match still clearing holds the cutscene after 5 s
	_clean()
	var h = _game()
	_ready_phase(h, 10)
	h._process(DT)
	for i in 60:
		h._process(DT)
	h.board.chain = 2
	var guard := 0
	while h.boss_scene == null and guard < 360:
		guard += 1
		h._process(DT)
	check(h.boss_scene == null and h.boss_notice != null and h.boss_locked(),
		"a match still clearing holds the cutscene after 5 s")
	var cell := Vector2i(-1, -1)
	for r in range(BoardScript.ROWS - 1, 0, -1):
		for c in range(BoardScript.COLS - 1):
			if h.board.can_swap(r, c):
				cell = Vector2i(c, r)
				break
		if cell.x >= 0:
			break
	check(cell.x >= 0, "lock: a swap was possible on the board")
	check(not h.board.try_swap(cell.y, cell.x), "no swap is taken after 5 s")
	var pos: Vector2 = h.board.cell_center(cell)
	h.board.press(pos)
	check(not h.board.drag_active, "no drag starts after 5 s")
	h.board.drag(pos + Vector2(40, 0))
	check(not h.board.drag_active, "a drag does not move a stone after 5 s")
	var sid: String = h.spells.order[0]
	h.spells.spells[sid].charge = 100.0
	h.spells.spells[sid].cooldown = 0.0
	check(h.spells.is_ready(sid), "lock: the spell is ready")
	h._begin_spell_aim(sid)
	check(h.spells.aiming_spell == "", "no spell aim opens after 5 s")
	h.board.chain = 1
	h._process(DT)
	check(h.boss_scene != null, "the cutscene opens as soon as the stones are at rest")
	h.free()


func _test_reward_during_notice() -> void:
	_clean()
	var g = _game()
	_ready_phase(g, 10)
	g._process(DT)
	for i in 60:
		g._process(DT)
	g.rewards.add({"kind": "relic", "n": 1, "ids": ["vault_of_ptah"], "cursed": ""})
	g._process(DT)
	check(g.rewards.showing == "reward", "the reward ribbon comes in during the notice")
	var left0: float = g.rewards.left
	for i in 30:
		g._process(DT)
	check(is_equal_approx(g.rewards.left, left0), "the ribbon clock waits during the notice")
	check(g.rewards.tap() and g.reward_layer != null and g.choosing_upgrade,
		"a tap still opens the reward screen during the notice")
	var t_choice: float = g.boss_notice_t
	for i in 30:
		g._process(DT)
	check(is_equal_approx(g.boss_notice_t, t_choice), "the notice stands still during the reward screen")
	var rl = g.reward_layer
	rl.closed.emit()
	rl.queue_free()
	g._process(DT)
	check(g.boss_notice != null and g.boss_notice_t > t_choice, "the notice goes on after the reward screen")
	var frames := 0
	while g.boss_scene == null and frames < 400:
		frames += 1
		g._process(DT)
	check(g.boss_scene != null, "the reward does not delay the cutscene")
	check(g.rewards.showing == "" and is_equal_approx(g.rewards.left, 0.0) and g.rewards.items.size() == 1,
		"the cutscene resets the ribbon and keeps the reward")
	_finish_cutscene(g)
	var n := 0
	while g.rewards.showing != "reward" and n < 120:
		n += 1
		g._process(DT)
	check(g.rewards.showing == "reward" and g.rewards.items.size() == 1,
		"the ribbon comes in again after the cutscene and the reward is not lost")
	check(g.boss != null and g.reward_ribbon != null and g.reward_ribbon._short,
		"the ribbon comes in its fight size")
	g.free()


func _test_save_restore() -> void:
	_clean()
	var g = _game()
	_ready_phase(g, 10)
	g.probe_lock = false
	g._process(DT)
	var rival: String = g.boss_next
	g._save_run()
	var d: Dictionary = save.load_run()
	check(rival != "" and String(d.get("boss_next", "")) == rival, "a save during the notice keeps the drawn rival")
	check(String(d.get("boss", "")) == "", "a save during the notice has no fight to resume yet")
	g.free()
	_clean()
	var r = _game(d)
	_ready_phase(r, 10)
	check(r.boss_next == rival, "the restored run keeps the drawn rival")
	r._process(DT)
	check(r.boss_notice != null and r.boss_next == rival and is_equal_approx(r.boss_notice_t, 0.0),
		"after the resume the notice starts again from 0 with the same rival")
	r.free()
	var old: Dictionary = d.duplicate(true)
	old.erase("boss_next")
	var o = _game(old)
	_ready_phase(o, 10)
	o._process(DT)
	check(o.boss_notice != null and o.boss_next != "" and o.boss_next != o.god_id,
		"an old save without boss_next draws a rival and works")
	o.free()


func _test_dropped() -> void:
	_clean()
	var g = _game()
	_ready_phase(g, 10)
	g._process(DT)
	check(g.boss_notice != null, "drop: the notice is up")
	g.game_over = true
	g._process(DT)
	check(g.boss_notice == null and not g.board.rise_held, "game over frees the notice and releases the stack")
	g.free()
	var h = _game()
	_ready_phase(h, 10)
	h._process(DT)
	check(h.boss_notice != null, "drop: the notice is up before finalizing")
	h._finalize_run()
	check(h.boss_notice == null and h.boss_next == "", "finalizing the run frees the notice")
	h.free()
	_clean()
	var f = _game()
	_ready_phase(f, 10)
	f._process(DT)
	check(f.boss_notice != null, "drop: the notice is up before the phase changes")
	f.phase = 11
	f._process(DT)
	check(f.boss_notice == null and f.boss_next == "", "the notice is dropped when the boss stops being due")
	f.free()


func _record_times(g, times: Dictionary) -> void:
	for k in 5:
		var nm := "boss_notice_%d" % (k + 1)
		if g.sfx_last.has(nm) and not times.has(nm):
			times[nm] = float(g.time)


func _test_sounds() -> void:
	_clean()
	var g = _game()
	_ready_phase(g, 10)
	for k in 5:
		var nm := "boss_notice_%d" % (k + 1)
		if not g.sfx.has(nm):
			var path := "res://assets/audio/duat/%s.wav" % nm
			g.sfx[nm] = load(path) if ResourceLoader.exists(path) else AudioStreamWAV.new()
	var times := {}
	g._process(DT)
	_record_times(g, times)
	var i := 0
	while g.boss_scene == null and i < 380:
		i += 1
		g._process(DT)
		_record_times(g, times)
	check(times.size() == 5, "the five drums played (%s)" % [times.keys()])
	var order_ok := times.size() == 5
	for k in range(2, 6):
		var a := "boss_notice_%d" % (k - 1)
		var b := "boss_notice_%d" % k
		if times.has(a) and times.has(b):
			order_ok = order_ok and absf(float(times[b]) - float(times[a]) - 1.0) <= 0.05
	check(order_ok, "one drum sound per second of the notice (%s)" % [times])
	var sm = load("res://scripts/sound_mix.gd")
	check(sm.sfx_channel("boss_notice_1") == "ui_cards" and sm.sfx_channel("boss_notice_5") == "ui_cards",
		"the drums go to the ui_cards channel as the cutscene sounds")
	g.free()
