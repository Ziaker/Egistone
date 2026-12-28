extends SceneTree
## The opening cutscene of a boss fight (creator, 2026-12-28): in Endless the stack starts over behind the posters while the
## score, phase, cards, coins and spells stay, and the boss enters on revealed; the Journey keeps its board; a resumed fight
## has no cutscene. Run: godot --headless --path . -s res://tests/test_boss_opening.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const DT := 1.0 / 60.0

var passes := 0
var fails := 0
var save
var settings
var data
var bf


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


func _game(resume := {}, stage := "", skip := true):
	var g = load("res://scripts/game_3d.gd").new("ra", false, resume, stage)
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	g.spells.next_upgrade_score = 1 << 30
	for k in ["apep", "mummy", "sand", "seal", "ink", "metal"]:
		g.set(k + "_timer", 1e9)
	if skip and g.intro_active:
		g.skip_intro()
	return g


func _endless_ready(g, score: int) -> void:
	g.phase = 10
	g.boss_beaten = 0
	g.score = score
	g.shown_score = float(score)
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
	g.count_back = false
	g.board.running = true
	g.board.chain = 1
	g.board.over = false
	g.board.grace = 0.0
	g.board.rise_pause = 1e9


func _grid_ids(g) -> Array:
	var out := []
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			var b = g.board.grid[r][c]
			out.append(-1 if b == null else int(b.uid))
	return out


func _saved_ids(d: Dictionary) -> Array:
	var out := []
	for row in d.get("grid", []):
		for cell in row:
			out.append(-1 if cell == null else int(cell.get("uid", -1)))
	return out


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


## Drives the 5 s notice of an Endless boss to the cutscene.
func _through_notice(g, limit := 500) -> void:
	var n := 0
	while g.boss_notice != null and g.boss_scene == null and n < limit:
		n += 1
		g._process(DT)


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
	Engine.time_scale = 1.0
	_test_restart_seed()
	_test_endless_opening()
	_test_skip()
	_test_count_back()
	_test_resume()
	_test_win()
	_test_journey_new()
	_test_journey_resume()
	await _test_free_mid()
	Engine.time_scale = 1.0
	settings.reset_to_defaults()
	save.clear_all_runs()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(0 if fails == 0 else 1)


func _test_restart_seed() -> void:
	var b = BoardScript.new()
	b.row_seed = 424242
	b.types = 5
	b.rng.seed = 11
	b.setup(3, 6)
	b.restart_stack()
	b.restart_stack()
	check(b.row_seed == 424242, "restart_stack: row_seed stays")
	b.drawn_rows = [[[0, 1, 2, 3, 4, 0], [0, 1, 2, 3, 4, 0]], [[0, 1, 2, 3, 4, 0], [0, 1, 2, 3, 4, 0]]]
	b.row_no = 7
	b.rng.seed = 1
	var row_a: Array = b._seeded_row()
	b.drawn_rows = [[[0, 1, 2, 3, 4, 0], [0, 1, 2, 3, 4, 0]], [[0, 1, 2, 3, 4, 0], [0, 1, 2, 3, 4, 0]]]
	b.row_no = 7
	b.rng.seed = 999
	var row_b: Array = b._seeded_row()
	check(row_a == row_b, "restart_stack: the rows after it still come from the seed, not the dice")
	for i in 3:
		var fresh := [[[0, 1, 2, 3, 4, 0], [0, 1, 2, 3, 4, 0]], [[0, 1, 2, 3, 4, 0], [0, 1, 2, 3, 4, 0]]]
		b.row_no = 10 + i
		b.drawn_rows = fresh.duplicate(true)
		b.rng.seed = 100 + i
		var a: Array = b._gen_next_row()
		b.row_no = 10 + i
		b.drawn_rows = fresh.duplicate(true)
		b.rng.seed = 500 + i
		var c: Array = b._gen_next_row()
		check(a == c, "restart_stack: seed row %d ignores the dice" % i)
	b.free()


func _test_endless_opening() -> void:
	_clean()
	var g = _game()
	var sid: String = g.spells.order[0]
	g.spells.spells[sid].charge = 42.0
	g.spells.spells[sid].level = 2
	g.relics = ["vault_of_ptah"]
	g._recompute_relic_mods()
	g.run_coins = 37
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			if g.board.grid[r][c] == null:
				g.board.grid[r][c] = g.board.new_block((r + c) % g.board.types)
	_endless_ready(g, data.phase_start_points(10) + 123)
	g.run_time = 12.0
	g.boss_curse_t = 3.5
	var phase0: int = g.phase
	var score0: int = g.score
	var ids0 := _grid_ids(g)
	g._sync_pieces(0.0)
	check(g.pieces.size() > 0, "endless: the old stack has pieces on screen")
	var old_pieces := {}
	for uid in g.pieces:
		old_pieces[uid] = g.pieces[uid].mi
	var seen := []
	g._process(DT)
	check(g.boss_notice != null and g.boss_scene == null and g.board.rise_held,
		"endless: the notice starts before the cutscene and holds the stack")
	_through_notice(g)
	check(g.boss_scene != null, "endless: a boss fight opens with the cutscene")
	var cut_time: float = g.run_time
	var cut_curse: float = g.boss_curse_t
	check(g.choosing_upgrade and not g.board.running, "endless: the cutscene holds the input, the pause and the save")
	check(g.boss == null and _grid_ids(g) == ids0, "endless: before covered the old stack is still there")
	var saved: Dictionary = save.load_run()
	var saved_spell: Dictionary = saved.get("spells", {}).get("spells", {}).get(sid, {})
	check(save.has_run() and int(saved.get("phase", -1)) == phase0 and int(saved.get("score", -1)) == score0 \
		and int(saved.get("counters", {}).get("run_coins", -1)) == 37 and Array(saved.get("relics", [])) == ["vault_of_ptah"] \
		and int(saved_spell.get("level", 0)) == 2 and is_equal_approx(float(saved_spell.get("charge", 0.0)), 42.0) \
		and _saved_ids(saved) == ids0,
		"endless: the open cutscene already saved the run with the phase, score, coins, relics, spell level and the old stack")
	var scene = g.boss_scene
	scene.set_process(false)
	_connect_scene(scene, seen)
	_drive(scene, seen, "covered")
	check(seen == ["covered"], "endless: covered comes first, once")
	check(g.boss != null and g.boss.id in bf.rivals(g.god_id), "endless: after covered the rival exists")
	check(g.boss.waiting and g.boss.enter_t == 0.0, "endless: the boss waits for revealed and has not entered")
	var old_visible := false
	for uid in old_pieces:
		if is_instance_valid(old_pieces[uid]) and old_pieces[uid].visible:
			old_visible = true
	check(not old_visible and g.pieces.is_empty(), "endless: the old 3D pieces disappear at once")
	var stack_ok := true
	for c in BoardScript.COLS:
		var h := 0
		for r in BoardScript.ROWS:
			if g.board.grid[r][c] != null:
				h += 1
		stack_ok = stack_ok and h >= 4 and h <= 7
	stack_ok = stack_ok and g.board.grid[0][0] == null and g.board.grid[4][5] == null and g.board.grid[11][0] != null
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			var b = g.board.grid[r][c]
			if b != null:
				stack_ok = stack_ok and String(b.sp) == "" and int(b.get("walk", 0)) == 0 and int(b.get("wrap_to", 0)) == 0 \
					and float(b.get("bound", 0.0)) <= 0.0 and float(b.get("scorch", 0.0)) <= 0.0 \
					and int(b.get("war_drum", 0)) == 0 and int(b.get("drum", 0)) == 0 \
					and int(b.get("cross_bar", 0)) == 0 and int(b.get("yank", 0)) == 0 \
					and int(b.get("snare", 0)) == 0 and int(b.get("doll", 0)) == 0 \
					and int(b.get("weak", 0)) == 0 and int(b.get("puppet", 0)) == 0
	check(stack_ok, "endless: the new stack is at the start height, with no special or cursed block")
	var none_old := true
	for uid in _grid_ids(g):
		if ids0.has(uid):
			none_old = false
	check(none_old, "endless: none of the old stones is left")
	g._save_run()
	var during: Dictionary = save.load_run()
	check(during == saved and _saved_ids(during) == ids0,
		"endless: while the cutscene plays _save_run changes nothing, the saved stack is still the old grid")
	g.boss._process(DT)
	check(g.boss.enter_t == 0.0, "endless: the boss does not enter before revealed")
	_drive(scene, seen, "revealed")
	check(seen == ["covered", "revealed"], "endless: revealed comes second, once")
	check(not g.boss.waiting, "endless: revealed lets the boss enter")
	g.boss._process(DT)
	check(g.boss.enter_t > 0.0, "endless: the boss enters after revealed")
	check(g.choosing_upgrade and not g.board.running, "endless: the board still waits during the cutscene")
	_drive(scene, seen, "finished")
	check(seen == ["covered", "revealed", "finished"], "endless: finished comes last, once")
	check(g.boss_scene == null and not g.choosing_upgrade and g.board.running, "endless: after the cutscene the board runs")
	var resumed: Dictionary = save.load_run()
	var rg = _game(resumed)
	check(rg.phase == 10 and rg.boss == null, "endless: the run saved at the cutscene opens still owing the phase 10 boss")
	_endless_ready(rg, int(resumed["score"]))
	rg._update_boss(DT)
	check(rg.boss_notice != null and rg.boss_next == String(resumed.get("boss_next", "")) and rg.boss_next != "",
		"endless: the resumed run starts the notice again with the saved rival")
	var rn := 0
	while rg.boss_scene == null and rn < 400:
		rn += 1
		rg._update_boss(DT)
	check(rg.boss_scene != null, "endless: the resumed run opens the boss cutscene once more")
	rg.free()
	check(g.score == score0 and g.phase == phase0 and g.run_coins == 37 and g.relics == ["vault_of_ptah"] \
		and is_equal_approx(float(g.spells.get_charge(sid)), 42.0) and int(g.spells.get_level(sid)) == 2,
		"endless: score, phase, coins, relics and spell charge and level stay")
	check(is_equal_approx(g.run_time, cut_time) and is_equal_approx(g.boss_curse_t, cut_curse),
		"endless: the clocks of the run do not advance during the cutscene")
	check(g.boss.from_score == data.phase_start_points(10) and g.boss.target == data.phase_start_points(11) - data.phase_start_points(10),
		"endless: the fight counts from the start of the phase")
	g.free()


func _test_skip() -> void:
	_clean()
	var g = _game()
	_endless_ready(g, data.phase_start_points(10) + 123)
	g._process(DT)
	_through_notice(g)
	check(g.boss_scene != null, "skip: the cutscene opens")
	var scene = g.boss_scene
	scene.set_process(false)
	var seen := []
	_connect_scene(scene, seen)
	var t0 := Time.get_ticks_usec()
	scene.skip()
	var steps := _drive(scene, seen, "finished", 600)
	var elapsed := float(Time.get_ticks_usec() - t0) / 1000000.0
	check(seen == ["covered", "revealed", "finished"], "skip: still covered, revealed, finished, once each")
	check(elapsed < 1.6, "skip: it ends at once (%.2f s)" % elapsed)
	check(steps < 200, "skip: fewer steps than the whole cutscene (%d)" % steps)
	check(g.boss != null and g.boss_scene == null and not g.choosing_upgrade and g.board.running,
		"skip: the fight is there and the board runs")
	g.free()


func _test_count_back() -> void:
	_clean()
	var g = _game()
	_endless_ready(g, data.phase_start_points(10) + 123)
	g.count_back = true
	g._process(DT)
	_through_notice(g)
	var scene = g.boss_scene
	scene.set_process(false)
	var seen := []
	_connect_scene(scene, seen)
	scene.skip()
	_drive(scene, seen, "finished")
	check(g.boss_scene == null and g.counting and g.count_layer != null and g.choosing_upgrade and not g.board.running,
		"count_back: the 3-2-1 follows the cutscene")
	if g.count_layer != null:
		g.count_layer.set_process(false)
	var n := 0
	while g.counting and n < 400:
		n += 1
		if is_instance_valid(g.count_layer):
			g.count_layer._process(DT)
		g._process(DT)
	check(not g.counting and not g.choosing_upgrade and g.board.running,
		"count_back: after the 3-2-1 the board runs")
	g.free()


func _test_resume() -> void:
	_clean()
	var base = _game()
	base.phase = 10
	base.score = data.phase_start_points(10) + 500
	base.board.grid[BoardScript.ROWS - 1][0] = base.board.new_block(4)
	var d: Dictionary = JSON.parse_string(JSON.stringify(base.RunState.serialize(base)))
	base.free()
	_clean()
	d["stage"] = ""
	d["daily"] = false
	d["phase"] = 10
	d["score"] = data.phase_start_points(10) + 500
	d["boss"] = "anubis"
	d["counters"]["boss_beaten"] = 0
	d["counters"]["boss_curse_t"] = 6.0
	d["counters"]["boss_last_curse"] = ""
	var g = _game(d)
	_endless_ready(g, int(d["score"]))
	check(g.boss == null and g.boss_scene == null, "resume: the fight waits with no cutscene")
	g._process(DT)
	check(g.boss_scene == null, "resume: no cutscene is opened")
	check(g.boss_notice == null, "resume: no notice is opened")
	check(g.boss != null and g.boss.id == "anubis" and not g.boss.waiting, "resume: the same boss comes back directly")
	check(_grid_ids(g) == _saved_ids(d), "resume: the saved board is kept")
	g.free()


func _test_win() -> void:
	_clean()
	var g = _game()
	_endless_ready(g, data.phase_start_points(10) + 123)
	g._process(DT)
	_through_notice(g)
	var scene = g.boss_scene
	scene.set_process(false)
	var seen := []
	_connect_scene(scene, seen)
	scene.skip()
	_drive(scene, seen, "finished")
	check(g.boss != null and g.boss_scene == null, "win: the fight is open")
	var before := _grid_ids(g)
	g.score = g.boss.from_score + g.boss.target
	g._boss_defeated()
	check(_grid_ids(g) == before, "win: the run goes on with the stack left from the fight")
	check(g.boss == null and g.board.running, "win: the boss leaves and the board runs")
	g.free()


func _test_journey_new() -> void:
	_clean()
	var g = _game({}, "ra_trial", false)
	var b0 = g.boss
	var ids0 := _grid_ids(g)
	check(g.intro_active and b0 != null and b0.id == "anubis" and b0.waiting,
		"journey: a new trial builds its boss waiting behind the entrance")
	g.skip_intro()
	check(g.boss_scene != null and g.choosing_upgrade and not g.board.running,
		"journey: the cutscene follows the entrance")
	check(g.boss == b0 and b0.waiting and _grid_ids(g) == ids0, "journey: the cutscene keeps the board and the boss")
	var scene = g.boss_scene
	scene.set_process(false)
	var seen := []
	_connect_scene(scene, seen)
	_drive(scene, seen, "finished")
	check(seen == ["covered", "revealed", "finished"], "journey: covered, revealed, finished")
	check(g.boss_scene == null and not g.choosing_upgrade and g.board.running,
		"journey: after the cutscene the run starts")
	check(g.boss == b0 and not b0.waiting, "journey: the same boss enters")
	check(_grid_ids(g) == ids0, "journey: the board is not changed")
	g.free()


func _test_journey_resume() -> void:
	_clean()
	var base = _game()
	base.phase = 2
	base.score = 1234
	base.board.grid[BoardScript.ROWS - 1][2] = base.board.new_block(3)
	var d: Dictionary = JSON.parse_string(JSON.stringify(base.RunState.serialize(base)))
	base.free()
	_clean()
	d["stage"] = "ra_trial"
	var g = _game(d, "ra_trial")
	check(g.boss != null and g.boss.id == "anubis" and not g.boss.waiting,
		"resumed trial: the boss comes back at once")
	check(g.boss_scene == null, "resumed trial: no cutscene")
	check(g.board.running and not g.choosing_upgrade, "resumed trial: the board is back")
	check(_grid_ids(g) == _saved_ids(d), "resumed trial: the saved board is kept")
	g.free()


func _test_free_mid() -> void:
	_clean()
	var g = _game()
	_endless_ready(g, data.phase_start_points(10) + 123)
	g._process(DT)
	_through_notice(g)
	check(g.boss_scene != null, "free: the cutscene is on")
	g.queue_free()
	await process_frame
	await process_frame
	check(not is_instance_valid(g), "free: freeing the game during the cutscene raises no error")
