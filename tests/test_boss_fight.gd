extends SceneTree
## Boss fight tests (GDD §8.4, creator 2026-12-21): the four curses of Anubis on the board, the clock and the draw of the
## curses, the reactions of the boss's icon, no waves during the fight, the 90 % mark, the victory after the defeat scene,
## save / load, and the Endless boss phase.
## Run: godot --headless --path . -s res://tests/test_boss_fight.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const DT := 1.0 / 60.0

var fails := 0
var passes := 0
var game


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func make():
	var b = BoardScript.new()
	b.rng.seed = 11
	b._empty_grid()
	b.rise_speed = 0.0
	return b


## Fills the board from the bottom with rows of symbols ("." = empty).
func fill(b, rows: Array) -> void:
	for i in rows.size():
		var r: int = Board_ROWS() - rows.size() + i
		for c in 6:
			var ch: String = rows[i][c]
			b.grid[r][c] = null if ch == "." else b.new_block(int(ch))


func Board_ROWS() -> int:
	return BoardScript.ROWS


func run_for(b, secs: float) -> void:
	var t := 0.0
	while t < secs - 0.0001:
		b.step(DT)
		t += DT


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_scorch()
	_test_bind()
	_test_doom()
	_test_blue()
	await _test_fight()
	await _test_endless()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_scorch() -> void:
	var b = make()
	fill(b, ["012012", "120120"])
	var cells: Array = b.pick_scorch(2)
	check(cells.size() == 2 and cells[0] != cells[1], "burn: picks 2 different blocks")
	var t0: int = b.grid[cells[0].y][cells[0].x].t
	check(b.scorch(cells[0]) and not b.scorch(cells[0]), "burn: a block already burning is not burnt again")
	run_for(b, 1.9)
	check(b.grid[cells[0].y][cells[0].x].sp == "", "burn: still a normal block before 2 s")
	run_for(b, 0.2)
	var m = b.grid[cells[0].y][cells[0].x]
	check(m.sp == "metal" and m.t == t0, "burn: metal after 2 s, with the same symbol")
	# saved by a match
	b = make()
	fill(b, ["001034", "340412"])
	b.scorch(Vector2i(0, 10))
	b.try_swap(10, 2)
	run_for(b, 3.0)
	check(b.metal_count() == 0, "burn: a match before the 2 s saves the block (no metal)")
	b = make()
	fill(b, ["012012"])
	b.grid[11][0].sp = "gold"
	b.grid[11][1].sp = "seal"
	check(not b.scorch(Vector2i(0, 11)) and not b.scorch(Vector2i(1, 11)), "burn: special and negative blocks do not burn")
	b.free()


func _test_bind() -> void:
	var b = make()
	fill(b, ["01....", "120120", "012012"])
	var refused := []
	b.bind_refused.connect(func(c): refused.append(c))
	check(b.pick_bind_row() in [10, 11], "wrap: picks a complete row")
	check(b.bind_row(10).size() == 6 and b.bound_count() == 6, "wrap: every block of the row is wrapped")
	check(not b.try_swap(10, 2) and b.try_swap(11, 2), "wrap: its blocks cannot be moved, the others can")
	run_for(b, 0.3)
	b.press(b.cell_center(Vector2i(2, 10)))
	check(refused == [Vector2i(2, 10)] and not b.drag_active, "wrap: a press on it is refused")
	b.grid[10][4].sp = "mummy"
	b.press(b.cell_center(Vector2i(4, 10)))
	check(int(b.grid[10][4].hits) == 0, "wrap: taps on its blocks do nothing")
	run_for(b, 3.5)
	check(b.bound_count() == 6, "wrap: still holding before 4 s")
	run_for(b, 0.3)
	check(b.bound_count() == 0 and b.try_swap(10, 2), "wrap: released after 4 s")
	# still matches in a vertical line
	b = make()
	fill(b, ["10....", "041234", "012341"])
	b.bind_row(10)
	b.grid[9][0].t = 0
	b.grid[9][0].sp = ""
	b.grid[10][0].t = 0
	run_for(b, 0.05)
	check(b.grid[10][0].s == BoardScript.S.CLEAR, "wrap: its blocks still match in a vertical line")
	b.free()


func _test_doom() -> void:
	var b = make()
	fill(b, ["001034", "340412", "123401"])
	var called := []
	b.doom_triggered.connect(func(n, _c): called.append(n))
	b.doom_armed = true
	b.try_swap(9, 2)
	run_for(b, 0.4)
	check(called == [3] and not b.doom_armed, "call: the player's match of 3 calls 3 (%s)" % str(called))
	run_for(b, 0.9)
	check(b.mummy_count() == 3, "call: 3 red mummies fell (%d)" % b.mummy_count())
	run_for(b, 0.5)
	check(b.doom_left == 0, "call: nothing left to fall")
	# more blocks than columns: they come in two loads
	b = make()
	fill(b, ["120120"])
	b.doom_left = 8
	b.doom_t = 0.0
	run_for(b, 0.05)
	check(b.mummy_count() == 6 and b.doom_left == 2, "call: one per column at a time")
	run_for(b, 0.7)
	check(b.mummy_count() == 8, "call: the rest falls right after (%d)" % b.mummy_count())
	# a cascade alone does not spend it
	b = make()
	fill(b, ["000120"])
	b.doom_armed = true
	run_for(b, 0.2)
	check(b.doom_armed, "call: a match that is not the player's does not spend the curse")
	b.free()


func _test_blue() -> void:
	var b = make()
	fill(b, ["120120", "012012"])
	check(b.drop_mummies(2, true) == 2, "blue: 2 fall")
	run_for(b, 1.2)
	var blue = null
	var cell := Vector2i(-1, -1)
	for r in 12:
		for c in 6:
			if b.grid[r][c] != null and b.grid[r][c].sp == "mummy":
				blue = b.grid[r][c]
				cell = Vector2i(c, r)
	check(blue != null and bool(blue.fire), "blue: they are mummies on fire")
	check(absf(b.mummy_cycle(blue) - BoardScript.MUMMY_CYCLE / 2.0) < 0.001, "blue: they move twice as fast (2 s)")
	var red = b.new_block(0)
	red.sp = "mummy"
	check(absf(b.mummy_cycle(red) - 4.0) < 0.001, "blue: the red ones keep their 4 s")
	var moved := []
	b.mummy_moved.connect(func(_f, _t): moved.append(1))
	run_for(b, 2.2)
	check(moved.size() >= 2, "blue: both moved within one 2 s cycle (%d)" % moved.size())
	for r in 12:
		for c in 6:
			if b.grid[r][c] != null and b.grid[r][c].sp == "mummy" and b.grid[r][c].s == BoardScript.S.IDLE:
				cell = Vector2i(c, r)
	var n: int = b.mummy_count()
	for i in 5:
		b.tap_mummy(cell)
	check(b.mummy_count() == n - 1, "blue: 5 taps break one")
	b.free()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _open(god: String, stage: String):
	var g = load("res://scripts/game_3d.gd").new(god, false, {}, stage)
	g.probe_lock = true
	root.add_child(g)
	await _frames(3)
	g.skip_intro()
	await _frames(3)
	return g


func _test_fight() -> void:
	var J = load("res://scripts/journey.gd")
	J.boss_trials = false
	check(J.stage("ra_trial").goal.type == "survive", "journey: the Trials stay as they are until the fight is approved")
	J.boss_trials = true
	var st: Dictionary = J.stage("ra_trial")
	check(st.goal.type == "boss" and st.goal.boss == "anubis" and int(st.goal.target) == 4000, "journey: Ra's Trial is Anubis, 4,000 points")
	check(J.stage("anubis_trial").goal.type == "survive", "journey: Anubis's Trial waits for the curses of Ra")
	check(not st.has("apep"), "journey: no Apep in the fight")
	game = await _open("ra", "ra_trial")
	var f = game.boss
	check(f != null and f.id == "anubis", "fight: the boss is there")
	f.enter_t = f.ENTER
	game.board.rise_speed = 0.0
	# draw: never twice in a row, all four appear
	var seen := {}
	var ok := true
	for i in 200:
		var c: String = f.next_curse()
		ok = ok and c != game.boss_last_curse
		game.boss_last_curse = c
		seen[c] = true
	check(ok and seen.size() == 4, "curses: random, never the same twice in a row, all four")
	# clock
	game.boss_curse_t = 10.0
	f.update(9.9)
	check(f.cast_left == 0.0, "curses: none before 10 s")
	f.update(0.2)
	check(absf(f.cast_left - 1.5) < 0.001 and f.icon() == "spell" and absf(game.boss_curse_t - 10.0) < 0.001, "curses: cast at 10 s, magic icon for 1.5 s")
	f.release_t = -1.0
	f.update(1.4)
	check(f.icon() == "spell", "icon: still magic at 1.4 s")
	game._portrait_emotion_reset()
	f.update(0.2)
	check(f.icon() == "", "icon: back to normal after 1.5 s")
	game._portrait_trigger_emotion("danger", 2.0)
	check(f.icon() == "advantage", "icon: the player in danger puts the boss in advantage")
	game.seq_level = 3
	f.update(0.01)
	check(f.icon() == "advantage", "icon: 3 consecutive matches do not scare it")
	game.seq_level = 4
	f.update(0.01)
	check(f.icon() == "danger", "icon: more than 3 consecutive matches put it in danger")
	game.seq_level = 0
	f.update(2.1)
	game._portrait_emotion_reset()
	check(f.icon() == "", "icon: the scare passes")
	game.score = 3599
	check(f.icon() == "", "icon: normal below 90 %")
	game.score = 3600
	check(f.icon() == "danger", "icon: danger from 90 % of the points")
	# no waves
	game.phase = 12
	var any := false
	for k in ["sand", "apep", "mummy", "seal", "ink", "metal"]:
		any = any or game._threat_wave_live(k)
	check(not any, "waves: none during the fight")
	game.phase = 2
	# save / load
	game.boss_curse_t = 4.25
	game.boss_last_curse = "bind"
	game.board.doom_armed = true
	game.board.bind_row(11)
	var d: Dictionary = JSON.parse_string(JSON.stringify(game.RunState.serialize(game)))
	game.boss_curse_t = 1.0
	game.boss_last_curse = ""
	game.board.doom_armed = false
	game.RunState.restore(game, d)
	check(absf(game.boss_curse_t - 4.25) < 0.001 and game.boss_last_curse == "bind" and game.board.doom_armed and game.board.bound_count() == 6,
		"save: the clock, the last curse and the curses on the board come back")
	# every curse lands without errors
	game.board.doom_armed = false
	f.clear_curses()
	for c in ["scorch", "bind", "doom", "blue"]:
		game.boss_curse_t = 10.0
		f.cast(c)
		f._release()
		f.release_t = -1.0
		await create_timer(1.2).timeout
	check(game.board.doom_armed or game.board.doom_left > 0, "curses: the call is armed after its flight")
	check(game.board.mummy_count() == 2, "curses: 2 blue mummies fell (%d)" % game.board.mummy_count())
	# victory
	game.score = 4000
	game.board.setup(5, 5)
	var n := 0
	while not f.defeated and n < 200:
		n += 1
		await process_frame
	check(f.defeated and f.icon() == "defeat" and not game.game_over, "victory: the defeat scene plays first")
	check(game.choosing_upgrade and not game.board.running, "victory: the board waits")
	await create_timer(3.4).timeout
	check(game.game_over and game.results != null, "victory: then the stage is won")
	check(int(root.get_node("Save").journey.get("ra_trial", 0)) >= 1, "victory: the stars are recorded")
	game.queue_free()
	await _frames(3)


func _test_endless() -> void:
	game = await _open("ra", "")
	game.score = 85000
	game.phase = 9
	game._check_phase()
	check(game.phase == 10 and game.boss == null, "endless: phase 10 opens its choices first")
	for i in 5:
		await process_frame
	if game.upgrade_layer != null and is_instance_valid(game.upgrade_layer):
		game.upgrade_layer.queue_free()
	game.choosing_upgrade = false
	game.relic_offers_pending = 0
	game.board.running = true
	await _frames(4)
	check(game.boss != null and game.boss.target == 15000 and game.boss.from_score == 85000, "endless: then the boss comes, 15,000 points")
	game.boss.enter_t = game.boss.ENTER
	game.score = 100000
	game._check_phase()
	check(game.phase == 10, "endless: the phase does not change under the fight")
	var n := 0
	while game.boss != null and n < 900:
		n += 1
		await process_frame
		if game.choosing_upgrade and game.boss != null and not game.boss.defeated:
			game.choosing_upgrade = false
	check(game.boss == null and game.boss_beaten == 10 and game.phase == 11, "endless: beaten, the run goes on in phase 11")
	game.queue_free()
	await _frames(2)
	game = await _open("anubis", "")
	game.phase = 10
	game.score = 85000
	await _frames(6)
	check(game.boss == null, "endless: no fight against Ra while its curses are not defined")
	game.queue_free()
	await _frames(2)
