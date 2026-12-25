extends SceneTree
## Logic checks of Set's effects without pictures: held points, changed board, busy cast, freeze, cleanup, resume fields.

const BoardScript = preload("res://scripts/board.gd")
const SpellCtrl = preload("res://scripts/spells/spell_controller.gd")
const RunStateScript = preload("res://scripts/run_state.gd")
const DT := 1.0 / 60.0

var passes := 0
var fails := 0
var game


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
	game = load("res://scripts/game_3d.gd").new("set")
	root.add_child(game)
	_run.call_deferred()


func _reset_board() -> void:
	game.demo_reset(11, 8)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.score = 0
	game.shown_score = 0.0
	game.spells.next_upgrade_score = 100000000
	game.choosing_upgrade = false
	game.relics.clear()
	game._recompute_relic_mods()
	game.seq_level = 0
	game.seq_timer = 0.0
	game.board.chain = 1
	game.spells.drum_left = 0.0
	game.spells._paid.clear()


func _clear_copy() -> void:
	var c = game.set_fx.copy
	for S in c.strikes:
		if S.n != null and is_instance_valid(S.n) and not S.n.is_queued_for_deletion():
			S.n.queue_free()
	for n in c._notes:
		if is_instance_valid(n) and not n.is_queued_for_deletion():
			n.queue_free()
	c.strikes.clear()
	c.turning.clear()
	c.xs.clear()
	c.gone.clear()
	c._notes.clear()
	c._kept.clear()
	c.held_points = 0
	c._t = 0.0
	c._x_from = -1.0
	c._x_to = -1.0
	c._landing = false
	game.spells._paid.clear()
	game.spells.aiming_spell = ""
	game.spells.aim_time_left = 0.0
	game.copy_beat_pick.clear()


func _isolate() -> void:
	game.paused = false
	game.choosing_upgrade = false
	game.game_over = false
	game.intro_active = false
	game.counting = false
	game.collapse = false
	game.board.running = false
	game.board.over = false
	game.board._empty_grid()
	game.board.rise_speed = 0.0
	game.board.rise_pause = 1e9
	game.board.chain = 1
	game.spells.drum_left = 0.0
	game.board.drumming_active = false
	game.rhythm_game = null
	game.score = 0
	game.shown_score = 0.0
	game.seq_level = 0
	game.seq_timer = 0.0
	game.break_plan.clear()
	if game.set_fx != null:
		_clear_copy()
		game.set_fx.drum.jobs.clear()
		game.set_fx.barrel.drums.clear()
		game.set_fx.barrel.weak.clear()


func _put(cell: Vector2i, t: int) -> Dictionary:
	var b = game.board.new_block(t)
	game.board.grid[cell.y][cell.x] = b
	return b


func _diag_setup(pick: Vector2i, src: int, other: int) -> void:
	_put(pick, src)
	for d in [Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1)]:
		var q: Vector2i = pick + d
		if q.x >= 0 and q.x < BoardScript.COLS and q.y >= 0 and q.y < BoardScript.ROWS:
			_put(q, other)


func _cast_and_land(picks: Array) -> bool:
	var ok: bool = game.set_fx.copy.cast(picks)
	if ok:
		game.set_fx.copy._land()
		for S in game.set_fx.copy.strikes:
			S.done = true
	return ok


func _copy_points_held() -> void:
	_isolate()
	game.spells.spells["copy_beat"].charge = 100.0
	game.spells.spells["copy_beat"].level = 3
	var pick := Vector2i(2, 5)
	_diag_setup(pick, 1, 2)
	var before: int = game.score
	var ok: bool = game.set_fx.copy.cast([pick])
	var c = game.set_fx.copy
	check(ok, "copy_beat casts with the mallet")
	check(game.spells.get_charge("copy_beat") == 0.0, "the cast spends its charge at the tap")
	c._land()
	for S in c.strikes:
		S.done = true
	check(game.score > before, "the diagonal run adds its points")
	check(c.held_points == game.score - before, "the new points are held until the X goes")
	var notes: Array = c._notes.duplicate()
	check(not notes.is_empty() and c._kept.size() > 0, "the points popup and gain are held")
	var hidden_ok := true
	for n in notes:
		hidden_ok = hidden_ok and is_instance_valid(n) and not n.visible
	check(hidden_ok, "held popups stay hidden until the X goes")
	c.tick(0.05)
	check(c.held_points > 0 and game.score == before + c.held_points, "nothing is released before the X goes")
	var after: int = game.score
	c.tick(2.0)
	check(c.held_points == 0 and c._notes.is_empty() and c._kept.is_empty(), "the X releases every held point when it goes")
	check(game.score == after, "the score is never counted twice")
	var shown_ok := true
	for n in notes:
		if is_instance_valid(n):
			shown_ok = shown_ok and n.visible
	check(shown_ok, "the held popups show once when the X goes")
	_clear_copy()
	game.shown_score = 0.0
	for i in 180:
		if absf(game.shown_score - float(game.score)) < 0.5:
			break
		await process_frame
	check(absf(game.shown_score - float(game.score)) < 0.5, "the shown counter reaches game.score")


func _copy_normal_match_while_held() -> void:
	_isolate()
	game.spells.spells["copy_beat"].charge = 100.0
	game.spells.spells["copy_beat"].level = 3
	var pick := Vector2i(2, 5)
	_diag_setup(pick, 1, 2)
	_cast_and_land([pick])
	var c = game.set_fx.copy
	var held: int = c.held_points
	var score0: int = game.score
	check(held > 0, "the X starts holding its points")
	for i in 3:
		_put(Vector2i(i, 10), 4)
	var steps: int = 0
	var held_ok := true
	while game.score == score0 and steps < 120:
		game.board.step(DT)
		steps += 1
		held_ok = held_ok and c.held_points == held
	check(game.score == score0 + 30, "a normal match during the X adds its own 30 points")
	check(held_ok and c.held_points == held, "the held points do not change with the normal match")
	check(game.score - c.held_points == score0 - held + 30, "the counter target moves by the normal match only")
	for i in 30:
		game.board.step(DT)
		held_ok = held_ok and c.held_points == held
	check(game.score == score0 + 30 and held_ok and c.held_points == held, "the normal match pays exactly once while the X holds")
	_clear_copy()


func _copy_busy_second_cast() -> void:
	_isolate()
	game.spells.spells["copy_beat"].charge = 100.0
	game.spells.spells["copy_beat"].level = 1
	var pick := Vector2i(2, 5)
	_diag_setup(pick, 1, 2)
	var ok: bool = game.set_fx.copy.cast([pick])
	check(ok and game.spells.get_charge("copy_beat") == 0.0, "the first cast is on its way")
	var c = game.set_fx.copy
	game.spells.spells["copy_beat"].charge = 100.0
	game.spells.aiming_spell = "copy_beat"
	game.copy_beat_pick = [game.board.grid[pick.y][pick.x]]
	game._cast_copy_beat()
	check(c.strikes.size() == 1, "a second cast while the mallet is in the air does not stack a second mallet")
	check(game.spells.get_charge("copy_beat") == 100.0, "the refused cast keeps its charge")
	check(game.spells.aiming_spell == "", "the refused aim is closed")
	check(game.spells._paid.has("copy_beat"), "the paid flag of the first cast stays for its landing")
	check(int(game.board.grid[pick.y - 1][pick.x - 1].t) == 2, "the refused cast does not copy on the board")
	_clear_copy()


func _copy_changed_board_refund() -> void:
	_isolate()
	game.spells.spells["copy_beat"].charge = 100.0
	game.spells.spells["copy_beat"].level = 1
	var pick := Vector2i(2, 5)
	_diag_setup(pick, 1, 2)
	var ok: bool = game.set_fx.copy.cast([pick])
	check(ok and game.spells.get_charge("copy_beat") == 0.0, "the cast is paid at the tap")
	_put(pick, 3)
	game.set_fx.copy._land()
	check(game.spells.get_charge("copy_beat") == 100.0, "a target replaced before the blow gives the charge back")
	check(game.spells._paid.is_empty(), "nothing stays paid for a cast that never landed")
	check(game.score == 0, "no points come from a cast that never landed")
	check(int(game.board.grid[pick.y - 1][pick.x - 1].t) == 2, "nothing is copied on the changed board")
	_clear_copy()

	_isolate()
	game.spells.spells["copy_beat"].charge = 100.0
	game.spells.spells["copy_beat"].level = 1
	var from := Vector2i(2, 4)
	var to := Vector2i(2, 8)
	_put(from, 1)
	for d in [Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1)]:
		_put(to + d, 2)
	var ok2: bool = game.set_fx.copy.cast([from])
	check(ok2 and game.spells.get_charge("copy_beat") == 0.0, "the cast with a block that will move is paid at the tap")
	var moved = game.board.grid[from.y][from.x]
	game.board.grid[from.y][from.x] = null
	game.board.grid[to.y][to.x] = moved
	game.set_fx.copy._land()
	check(game.spells.get_charge("copy_beat") == 0.0, "a block moved before the blow keeps the charge spent")
	check(int(game.board.grid[to.y - 1][to.x - 1].t) == 1 and int(game.board.grid[to.y - 1][to.x + 1].t) == 1
		and int(game.board.grid[to.y + 1][to.x - 1].t) == 1 and int(game.board.grid[to.y + 1][to.x + 1].t) == 1,
		"a block moved before the blow copies around its new cell")
	_clear_copy()

	_isolate()
	game.spells.spells["copy_beat"].charge = 100.0
	game.spells.spells["copy_beat"].level = 2
	var a := Vector2i(2, 4)
	var b := Vector2i(4, 4)
	_put(a, 1)
	_put(b, 1)
	for q in [Vector2i(1, 3), Vector2i(1, 5), Vector2i(3, 3), Vector2i(3, 5), Vector2i(5, 3), Vector2i(5, 5)]:
		_put(q, 2)
	var ok3: bool = game.set_fx.copy.cast([a, b])
	check(ok3 and game.spells.get_charge("copy_beat") == 0.0, "the two-pick cast is paid at the tap")
	game.board.grid[b.y][b.x] = null
	game.set_fx.copy._land()
	check(game.spells.get_charge("copy_beat") == 0.0, "with one pick gone the charge stays spent")
	check(int(game.board.grid[3][3].t) == 1 and int(game.board.grid[5][3].t) == 1
		and int(game.board.grid[3][5].t) == 2 and int(game.board.grid[5][5].t) == 2,
		"with one pick gone the other pick still copies only around itself")
	_clear_copy()


func _copy_overlap_points() -> void:
	_isolate()
	game.spells.spells["copy_beat"].charge = 100.0
	game.spells.spells["copy_beat"].level = 3
	var a := Vector2i(2, 4)
	var b := Vector2i(4, 4)
	_put(a, 1)
	_put(b, 1)
	for q in [Vector2i(1, 3), Vector2i(1, 5), Vector2i(3, 3), Vector2i(3, 5), Vector2i(5, 3), Vector2i(5, 5)]:
		_put(q, 2)
	var before: int = game.score
	var ok: bool = _cast_and_land([a, b])
	var c = game.set_fx.copy
	check(ok and game.score > before, "two X that overlap add their points once")
	check(c.held_points == game.score - before, "the whole gain of the overlapping X is held once")
	check(c.xs.size() > 0, "the overlapping X lights its cells")
	var after: int = game.score
	c.tick(2.0)
	check(c.held_points == 0 and game.score == after, "the overlapping X releases the points once without doubling them")
	_clear_copy()


func _copy_freeze() -> void:
	_isolate()
	game.spells.spells["copy_beat"].charge = 100.0
	game.spells.spells["copy_beat"].level = 3
	var pick := Vector2i(2, 5)
	_diag_setup(pick, 1, 2)
	var ok: bool = game.set_fx.copy.cast([pick])
	check(ok, "the cast starts for the freeze checks")
	var c = game.set_fx.copy
	var t0: float = c._t
	var s0: float = c.strikes[0].t
	var b0: float = game.set_fx.beat_t
	game.paused = true
	game.set_fx._process(0.5)
	check(c._t == t0 and c.strikes[0].t == s0 and game.set_fx.beat_t == b0, "nothing advances while paused")
	game.paused = false
	game.choosing_upgrade = true
	game.set_fx._process(0.5)
	check(c._t == t0 and c.strikes[0].t == s0 and game.set_fx.beat_t == b0, "nothing advances while an upgrade or relic choice is open")
	game.choosing_upgrade = false
	game.game_over = true
	game.set_fx._process(0.5)
	check(c._t == t0 and c.strikes[0].t == s0, "nothing advances on the results screen")
	game.game_over = false
	c._land()
	for S in c.strikes:
		S.done = true
	var held: int = c.held_points
	var score0: int = game.score
	check(held > 0, "the cast holds its points at landing")
	game.paused = true
	game.set_fx._process(5.0)
	check(c.held_points == held and game.score == score0, "a pause does not lose the held points")
	game.paused = false
	game.set_fx._process(5.0)
	check(c.held_points == 0 and c._notes.is_empty() and c._kept.is_empty(), "the held points come out when the board runs again")
	_clear_copy()


func _set_memory_and_resume_fields() -> void:
	_isolate()
	var fx = game.set_fx
	fx.drum.jobs[424242] = {"style": 0, "order": 0, "begun": false}
	fx.barrel.drums[424243] = {"boss": false, "look": "wait", "t": 0.0, "hit": 9.0, "beat": 9.0, "lean": 1.0, "phase": 0.0, "born": 9.0, "struck": false}
	fx.barrel.weak[424244] = {"lv": 0.0, "to": 0, "side": 0, "wait": 0.0}
	fx.drum.tick(DT)
	fx.barrel.tick(DT)
	check(not fx.drum.jobs.has(424242), "a drum job whose block left the board is dropped")
	check(not fx.barrel.drums.has(424243), "a drum record whose block left the board is dropped")
	check(not fx.barrel.weak.has(424244), "a weak record whose block left the board is dropped")
	fx.barrel.tick(DT)
	var conns: Array = game.board.get_signal_connection_list("set_drum_beat")
	var n := 0
	for c in conns:
		if c.get("callable") == fx.barrel._on_beat:
			n += 1
	check(n == 1, "the board's drum signals are connected once")

	var b = BoardScript.new()
	b._empty_grid()
	var blk = b.new_block(2)
	blk.drum = 2
	blk.drum_lv = 3
	blk.weak = 2
	blk.war_drum = 4
	blk.war_drum_t = 2.35
	var d: Dictionary = RunStateScript._block_to_dict(blk)
	var b2 = BoardScript.new()
	var back: Dictionary = RunStateScript._block_from_dict(b2, d)
	check(int(back.drum) == 2 and int(back.drum_lv) == 3 and int(back.weak) == 2 and int(back.war_drum) == 4
		and absf(float(back.war_drum_t) - 2.35) < 0.0001, "drum, weak and war-drum values survive the block save round-trip")
	b.free()
	b2.free()
	var sc = SpellCtrl.new("set")
	sc.drum_total = 7.0
	sc.drum_left = 3.5
	var sc2 = SpellCtrl.new("set")
	sc2.from_dict(JSON.parse_string(JSON.stringify(sc.to_dict())))
	check(absf(sc2.drum_left - 3.5) < 0.0001 and absf(sc2.drum_total - 7.0) < 0.0001,
		"the time left of the drumming survives the spell save round-trip")


func _run() -> void:
	await _wait(0.6)
	for i in 300:
		if game.set_fx != null:
			break
		await process_frame
	check(game.set_fx != null, "the run with Set builds set_fx")
	if game.set_fx == null:
		print("RESULT: %d ok, %d failures" % [passes, fails])
		quit(1)
		return
	_reset_board()
	await _wait(0.1)
	game.set_fx.set_process(false)
	await _copy_points_held()
	await _wait(0.1)
	_copy_normal_match_while_held()
	await _wait(0.1)
	_copy_busy_second_cast()
	await _wait(0.1)
	_copy_changed_board_refund()
	await _wait(0.1)
	_copy_overlap_points()
	await _wait(0.1)
	_copy_freeze()
	await _wait(0.1)
	_set_memory_and_resume_fields()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
