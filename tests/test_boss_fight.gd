extends SceneTree
## Boss fight tests (GDD §8.4, creator 2026-12-21): the four curses of Anubis on the board, the clock and the draw of the
## curses, the reactions of the boss's icon, no waves during the fight, the 90 % mark, the victory after the defeat scene,
## save / load, the HUD (place of the two portraits, timer of the next curse), and the Endless boss phase.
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
	_test_ra_curses()
	_test_marked_columns()
	await _test_fight()
	await _test_ra_fight()
	await _test_hud()
	await _test_burn()
	await _test_endless()
	await _test_endless_save()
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


## The columns are drawn when the comets leave, and each mummy comes out of its burst.
func _test_marked_columns() -> void:
	var b = make()
	fill(b, ["1.....", "2.....", "3....."])
	var cols: Array = b.pick_mummy_cols(2)
	check(cols.size() == 2 and cols[0] != cols[1], "comets: two different columns %s" % [cols])
	check(b.drop_mummies(2, true, cols) == 2, "comets: 2 fall")
	var ok := true
	for c in cols:
		var r: int = b.column_top(c)
		var m = b.grid[r][c]
		ok = ok and m.sp == "mummy" and m.fire and m.fy < 0.0 and is_equal_approx(m.fy + 80.0 * (r + 0.5), BoardScript.MUMMY_BURST_Y)
	check(ok, "comets: each mummy is in its column and starts at the burst")
	b.free()
	b = make()
	for c in 6:
		for r in range(0 if c < 4 else 2, 12):
			b.grid[r][c] = b.new_block((r + c) % 5)
	cols = b.pick_mummy_cols(2)
	cols.sort()
	check(cols == [4, 5], "comets: a full column is never drawn")
	check(b._mummy_burst_start(4) == 40.0, "comets: over a high pile the mummy starts right above it")
	for r in 2:
		b.grid[r][4] = b.new_block(r)
	check(b.drop_mummies(2, true, cols) == 1 and b.grid[1][5].sp == "mummy" and b.grid[1][5].fy < 0.0, "comets: a column that filled up meanwhile gets no mummy")
	b.free()


## The comets in the game: over the cards and under the notices, still in the pause, the banner after them, gone with the boss.
func _test_comets(f) -> void:
	game.board.setup(5, 5)
	game.boss_curse_t = 8.0
	for ch in game.callouts.get_children():
		ch.free()
	f._throw_comets()
	var c = f.comets
	check(game.sfx.get("anubis_comet_throw") is AudioStreamWAV and game.SoundMix.sfx_channel("anubis_comet_throw") == "anubis_duat_cast"
		and game.sfx_players.any(func(p) -> bool: return p.playing and p.stream == game.sfx.anubis_comet_throw), "comets: the shot is heard as they leave")
	check(c.get_parent() == game.hud and c.get_index() > game.hud_top.get_index() and c.get_index() < game.callouts.get_index(),
		"comets: over the cards, under the notices")
	while c.t < 0.2:
		await process_frame
	game.paused = true
	var at: float = c.t
	await _frames(5)
	check(is_equal_approx(c.t, at), "comets: they wait in the pause")
	game.paused = false
	var banner := func() -> bool: return game.callouts.get_children().any(func(ch) -> bool: return ch.has_meta("banner"))
	var before: int = game.board.mummy_count()
	var early := false
	while c.flying():
		early = early or banner.call()
		early = early or game.board.mummy_count() != before
		await process_frame
	check(not early and game.board.mummy_count() == before + 2, "comets: the mummies fall at the bursts, not before")
	check(banner.call() and game.callouts.get_child(0).has_meta("banner") and c.get_index() == 1, "comets: the banner opens with the bursts, behind their fire")
	game._callout("X", 4, Vector2(360, 900))
	check(game.callouts.get_child(-1).has_meta("callout") and is_equal_approx(float(game.callouts.get_child(-1).get_meta("callout")), 392.0), "comets: a callout still opens below the banner")
	await create_timer(1.0).timeout
	check(not is_instance_valid(c), "comets: nothing left behind")
	f._throw_comets()
	c = f.comets
	f._drop_comets()
	await _frames(2)
	check(not is_instance_valid(c), "comets: they leave with the boss")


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
	if g.boss != null and (g.boss.waiting or g.boss.enter_t < g.boss.ENTER):
		g.boss._process(1.0 / 60.0)
		check(not g.boss.timer.visible, "hud: no timer before the boss arrives")
	if g.boss_scene != null:
		g.boss_scene.skip()
	await _frames(3)
	var waited := 0.0
	while g.boss_scene != null and waited < 8.0:
		await create_timer(0.05, true, false, true).timeout
		waited += 0.05
	return g


## Waits for the Endless notice and its cutscene, skips the cutscene and waits for the fight to stand.
func _opening(g, limit := 240) -> void:
	var n := 0
	while g.boss_scene == null and n < limit:
		n += 1
		await create_timer(0.05, true, false, true).timeout
	if g.boss_scene != null:
		g.boss_scene.skip()
	var m := 0
	while g.boss_scene != null and m < 120:
		m += 1
		await create_timer(0.05, true, false, true).timeout


func _test_fight() -> void:
	var J = load("res://scripts/journey.gd")
	J.boss_trials = false
	check(J.stage("ra_trial").goal.type == "survive", "journey: the Trials stay as they are until the fight is approved")
	J.boss_trials = true
	var st: Dictionary = J.stage("ra_trial")
	check(st.goal.type == "boss" and st.goal.boss == "anubis" and int(st.goal.target) == 4000 and is_equal_approx(float(st.par), 150.0), "journey: Ra's Trial is Anubis, 4,000 points, par 150 s")
	var st_a: Dictionary = J.stage("anubis_trial")
	check(st_a.goal.type == "boss" and st_a.goal.boss == "ra" and int(st_a.goal.target) == 6000 and is_equal_approx(float(st_a.par), 225.0), "journey: Anubis's Trial is Ra, 6,000 points, par 225 s")
	var st_txt: Array = J.star_texts(st)
	var st_a_txt: Array = J.star_texts(st_a)
	check(String(st_txt[2]).contains("2:30") and String(st_txt[1]).contains("3:45"), "journey: Ra's Trial star texts show par times %s" % [st_txt])
	check(String(st_a_txt[2]).contains("3:45") and String(st_a_txt[1]).contains("5:38"), "journey: Anubis's Trial star texts show par times %s" % [st_a_txt])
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
	game.boss_curse_t = 8.0
	f.update(7.9)
	check(f.cast_left == 0.0, "curses: none before 8 s")
	f.update(0.2)
	check(absf(f.cast_left - 1.5) < 0.001 and f.icon() == "spell" and absf(game.boss_curse_t - 8.0) < 0.001, "curses: cast at 8 s, magic icon for 1.5 s")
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
		game.boss_curse_t = 8.0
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


func _test_ra_curses() -> void:
	# zenith: marks up to 3 highest plain stones in a column, turns them to sand after 2 s, keeps symbol
	var b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	var col: int = b.pick_zenith_col()
	var marked: Array = b.zenith(col)
	check(marked.size() == 3 and b.zenith_col == col, "zenith: marks 3 highest plain stones")
	var syms := []
	for p in marked:
		syms.append(int(b.grid[p.y][p.x].t))
	var fell := []
	b.zenith_fell.connect(func(c, cells): fell.append([c, cells]))
	run_for(b, 1.9)
	check(b.zenith_col == col and b.grid[marked[0].y][marked[0].x].sp == "", "zenith: still plain before 2 s")
	run_for(b, 0.2)
	var ok_sand: bool = fell.size() == 1 and int(fell[0][0]) == col and (fell[0][1] as Array).size() == 3
	for i in marked.size():
		var blk = b.grid[marked[i].y][marked[i].x]
		ok_sand = ok_sand and blk.sp == "sand" and int(blk.t) == int(syms[i])
	check(ok_sand, "zenith: turns marked stones to sand after 2 s keeping symbols")
	b.free()
	# zenith way out: moving a marked stone to another column clears lit
	b = make()
	fill(b, ["012345", "123450", "234501"])
	b.zenith(0)
	var moved_blk = b.grid[11][0]
	b.grid[11][0] = b.grid[11][1]
	b.grid[11][1] = moved_blk
	run_for(b, 0.05)
	check(not bool(moved_blk.lit), "zenith: moving a stone out of the column saves it")
	# zenith way out: special blocks are not marked
	b.zenith_col = -1
	b.grid[9][2].sp = "gold"
	var m2: Array = b.zenith(2)
	check(m2.size() == 2 and not bool(b.grid[9][2].lit), "zenith: special stones are skipped")
	b.free()
	# sunrise: lifts stack by 1 row after 1.5 s, keeping rise_pause
	b = make()
	fill(b, ["012345", "123450"])
	var rose := []
	b.sunrise_ended.connect(func(r): rose.append(r))
	b.rise_pause = 5.0
	b.sunrise()
	run_for(b, 1.4)
	check(b.grid[9][0] == null, "sunrise: waits during the 1.5 s light")
	run_for(b, 0.5)
	check(rose == [true] and b.grid[9][0] != null and b.rise_pause > 2.5, "sunrise: lifts one row and keeps rise_pause (rose=%s r9=%s pause=%.2f)" % [rose, b.grid[9][0] != null, b.rise_pause])
	b.free()
	# sunrise never kills: top row 1 taken -> waits 3 s and gives up without topping out
	b = make()
	for r in range(1, 12):
		for c in 6:
			b.grid[r][c] = b.new_block((r + c) % 5)
	var ended := []
	b.sunrise_ended.connect(func(r): ended.append(r))
	b.sunrise()
	run_for(b, 1.6)
	check(not b.over and ended.is_empty() and b.sunrise_wait > 0.0, "sunrise: waits when top rows are taken")
	run_for(b, 3.2)
	check(not b.over and ended == [false], "sunrise: never kills, gives up after 3 s (over=%s ended=%s wait=%.2f)" % [b.over, ended, b.sunrise_wait])
	b.free()
	# eye: non-matching move adds a rock, at most 3 per opening
	b = make()
	fill(b, ["012345", "123450", "234501", "345012"])
	var struck := []
	b.eye_struck.connect(func(c): struck.append(c))
	b.open_eye()
	for i in 5:
		b._eye_judges()
	check(b.eye_rocks == 3 and struck.size() == 3, "eye: caps at 3 rocks per opening")
	var rock_count := 0
	for p in struck:
		if b.grid[p.y][p.x] != null and b.grid[p.y][p.x].sp == "scale":
			rock_count += 1
	check(rock_count == 3, "eye: struck stones become Apep rocks")
	run_for(b, 4.1)
	check(b.eye_left == 0.0, "eye: closes after 4 s")
	b.free()
	# eye way out: a long drag is one move, judged when the finger lets go; the cells on the way to a match are free
	for lands in [true, false]:
		b = make()
		fill(b, ["412443" if lands else "412303", "301203"])
		b.open_eye()
		b.press(b.cell_center(Vector2i(0, 10)))
		b.drag(b.cell_center(Vector2i(1, 10)))
		run_for(b, 0.4)
		check(b.eye_rocks == 0 and b.drag_active, "eye: the finger still carries the stone, nothing is judged yet")
		if lands:
			b.drag(b.cell_center(Vector2i(2, 10)))
			run_for(b, 0.2)
		b.release()
		run_for(b, 0.4)
		check(b.eye_rocks == (0 if lands else 1), "eye: %s (%d rocks)" % ["a drag that ends in a match costs nothing" if lands else "let go without a match, one rock", b.eye_rocks])
		b.free()
	# the rock never takes the last match of the board: here only the first two stones can make one
	var kept := true
	for i in 30:
		b = make()
		b.rng.seed = 100 + i
		fill(b, ["010023"])
		b.open_eye()
		for k in 4:
			b._eye_judges()
		kept = kept and b.has_productive_swap() and b.grid[11][0].sp == "" and b.grid[11][1].sp == "" and b.eye_rocks == 2
		b.free()
	check(kept, "eye: its rocks never leave the board without a match")


## The falcon as it really flies (nothing is called by hand past the cast), and what the curses leave on the screen.
func _test_ra_flights(f) -> void:
	var sid: String = game.spells.order[2]
	for how in ["robbed", "spent"]:
		for s in game.spells.order:
			game.spells.spells[s].charge = 0.0
		game.spells.spells[sid].charge = 80.0
		game.boss_curse_t = 99.0
		f.cast("falcon")
		if how == "spent":
			game.spells.spells[sid].charge = 0.0
		var flew := false
		var n := 0
		while n < 900 and (f.release_t >= 0.0 or (is_instance_valid(f.ra.flyer) and not f.ra.flyer._landed)):
			n += 1
			flew = flew or (is_instance_valid(f.ra.flyer) and f.ra.flyer.has_method("over_board"))
			await process_frame
		var left := float(game.spells.spells[sid].charge)
		check(flew and n < 900, "falcon: the bird crosses the board (%s)" % how)
		check(absf(left - 48.0) < 2.0 if how == "robbed" else left < 2.0, "falcon: %s, charge %.1f" % [how, left])
	await create_timer(1.2).timeout
	# the Eye leaves the xN of the river readable
	game.seq_level = 2
	game.seq_timer = 5.0
	game.board.open_eye()
	await _frames(20)
	var eye: Control = f.ra.eye
	var word: Control = game.seq_widget
	var lid: float = (eye._face.get_global_transform_with_canvas() * Vector2(0, 0.55 * eye.SIZE)).y
	var top: float = (word.get_global_transform_with_canvas() * Vector2(0, 45)).y
	check(lid <= top + 4.0 or eye._face.modulate.a < 0.5, "eye: over the xN of the river, not on it (%.0f, %.0f)" % [lid, top])
	check(eye._marks < 0.05, "eye: the marks under it are not drawn over the xN (%.2f)" % eye._marks)
	game._end_sequence()
	# the fight ends in the middle of a sunrise: no light stays behind the defeat scene
	f.ra._wave = 0.1
	f.ra._light = 0.8
	f.ra._draw_dawn(0.0)
	check(not f.ra._dawn.is_empty(), "sunrise: the sun is there")
	f.ra.clear()
	check(f.ra._dawn.is_empty(), "sunrise: the end of the fight puts the dawn out")
	f.clear_curses()


func _test_ra_fight() -> void:
	var J = load("res://scripts/journey.gd")
	J.boss_trials = true
	game = await _open("anubis", "anubis_trial")
	var f = game.boss
	check(f != null and f.id == "ra" and f.ra != null, "ra fight: Ra is the boss with ra_curses")
	f.enter_t = f.ENTER
	game.board.rise_speed = 0.0
	# falcon: can_cast requires a spell with charge > STEAL_MIN
	for sid in game.spells.order:
		game.spells.spells[sid].charge = 0.0
	check(not f.ra.can_cast("falcon"), "falcon: skipped when no spell is charged enough")
	var rich_sid: String = game.spells.order[0]
	game.spells.spells[rich_sid].charge = 80.0
	check(f.ra.can_cast("falcon") and f.ra.richest_spell() == rich_sid, "falcon: picks richest spell")
	var bird := Control.new()
	bird.set_script(load("res://scripts/fx/ra_falcon.gd"))
	f.ra._land_falcon(rich_sid, bird)
	check(is_equal_approx(float(game.spells.spells[rich_sid].charge), 48.0), "falcon: steals 40%% of richest spell charge (got %.1f)" % float(game.spells.spells[rich_sid].charge))
	bird.free()
	# curses cycle, never twice in a row
	var seen := {}
	var ok := true
	for i in 200:
		var c: String = f.next_curse()
		ok = ok and c != game.boss_last_curse
		game.boss_last_curse = c
		seen[c] = true
	check(ok and seen.size() == 4, "ra curses: random, never twice in a row, all four %s" % [seen.keys()])
	# save / restore of Ra curse state
	game.board.zenith(1)
	game.board.sunrise_t = 0.8
	game.board.eye_left = 2.5
	game.board.eye_rocks = 1
	var snap: Dictionary = JSON.parse_string(JSON.stringify(game.RunState.serialize(game)))
	game.board.zenith_col = -1
	game.board.sunrise_t = 0.0
	game.board.eye_left = 0.0
	game.board.eye_rocks = 0
	game.RunState.restore(game, snap)
	check(game.board.zenith_col == 1 and game.board.eye_rocks == 1 and absf(game.board.eye_left - 2.5) < 0.01 and absf(game.board.sunrise_t - 0.8) < 0.01,
		"ra save: Ra curse state survives save/load")
	f.clear_curses()
	await _test_ra_flights(f)
	# score card bump is reduced while boss is present
	game.hudb_score_pop = 0.65
	game._process(0.0)
	check(game.hudb_score.scale.x < 1.07, "hud: score card bump is reduced during boss fight (%.3f)" % game.hudb_score.scale.x)
	# stats on defeat
	var wins_before: int = root.get_node("Save").stat("boss_wins")
	var ra_before: int = root.get_node("Save").stat("boss_wins_ra")
	game.score = 6000
	game.board.setup(5, 5)
	var n := 0
	while not f.defeated and n < 200:
		n += 1
		await process_frame
	await create_timer(3.4).timeout
	check(root.get_node("Save").stat("boss_wins") == wins_before + 1 and root.get_node("Save").stat("boss_wins_ra") == ra_before + 1,
		"stats: boss_wins and boss_wins_ra increment")
	game.queue_free()
	await _frames(3)
	# daily event boss hook
	var DailyEvent = load("res://scripts/modes/daily_event.gd")
	DailyEvent.forced_now = int(Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 12, "day": 22, "hour": 13, "minute": 0, "second": 0}))
	game = load("res://scripts/game_3d.gd").new("ra", true, {}, "")
	game.probe_lock = true
	root.add_child(game)
	await _frames(3)
	game.skip_intro()
	await _frames(2)
	game._start_event_boss(7000, 262.5)
	check(game.boss != null and game.boss.id == "anubis" and game.boss.target == 7000 and is_equal_approx(float(game.stage.par), 262.5),
		"event boss: _start_event_boss sets target, par and other god")
	game.queue_free()
	await _frames(2)
	DailyEvent.forced_now = -1


## The boss casts with its own voice, the one its god has on a sequence of 4, and never cuts the voice of the player's god.
func _test_voice(f) -> void:
	var paths: Array = game.SoundMix.CHARACTER_VOICES["anubis"]
	var heard := {}
	var loud := true
	for i in 60:
		f.voice.stop()
		f.cast(["scorch", "bind", "doom", "blue"][i % 4])
		f.release_t = -1.0   # only the cast is under test
		loud = loud and f.voice.playing and is_equal_approx(f.voice.volume_db, game.GOD_VOICE_DB + game.SoundMix.db("voice_anubis"))
		heard[f.voice.stream.resource_path] = true
	check(loud and f.voice.bus == "SFX", "voice: every curse is cast with it, at the level of its own channel")
	check(heard.size() == 2 and heard.has(paths[0]) and heard.has(paths[1]), "voice: both howls of Anubis are used %s" % [heard.keys()])
	game._god_voice(4)
	f.cast("doom")
	f.release_t = -1.0
	check(game.god_voice_player.playing and f.voice.playing and game.god_voice_player != f.voice
		and "ra" in String(game.god_voice_player.stream.resource_path).get_file().to_lower(), "voice: Ra and Anubis are heard together")
	f.voice.stop()
	game.boss_curse_t = 7.0
	f.update(0.5)
	check(not f.voice.playing, "voice: silent between two curses")
	await _frames(1)


## The lowest points of a banner over the width of a callout, in the space of the callouts: the foot of its ribbon or of
## every bandage, and the two long drips of the ink once they ran down (measured on assets/fx/ink_surge.webp).
func _feet(kind: String, banner: Control) -> Array:
	if kind == "inkwave":
		return [Vector2(265, 446), Vector2(410, 446)]
	var to_local: Transform2D = game.callouts.get_global_transform_with_canvas().affine_inverse() * banner.get_global_transform_with_canvas()
	var out := []
	if kind == "sand":
		var slab: Control = banner.find_children("*", "Panel", true, false)[0]
		for x in [0.3, 0.5, 0.7]:
			out.append(to_local * (slab.position + slab.size * Vector2(x, 1.0)))
		return out
	for s in game.MUMMY_STRIPS:
		for k in 21:
			out.append(to_local * ((s[0] as Vector2).lerp(s[1], k / 20.0) + Vector2(-90, -10 + float(s[2]) * 0.5)))
	return out


## A callout and a banner together, whichever opens first: the callout rests below the lowest edge of the banner.
func _test_together(where: String) -> void:
	for still in [false, true]:
		root.get_node("Settings").values["reduce_motion"] = "on" if still else "off"
		for kind in ["sand", "mummy", "mummyblue", "inkwave"]:
			for callout_first in [false, true]:
				var box: Control = null
				var banner: Control = null
				for i in 8:   # a long frame of a busy computer can carry the notices from their opening to their end
					_clear_callouts()
					if callout_first:
						game._callout("X", 4, Vector2(360, 900))
						game._banner("X", kind)
					else:
						game._banner("X", kind)
						game._callout("X", 4, Vector2(360, 900))
					box = game.callouts.get_children().filter(func(ch) -> bool: return ch.has_meta("callout"))[0]
					banner = game.callouts.get_children().filter(func(ch) -> bool: return ch.has_meta("banner"))[0]
					await create_timer(0.35, true, false, true).timeout
					await process_frame
					if is_instance_valid(box) and is_instance_valid(banner):
						break
				var slab: Control = box.find_children("*", "Panel", true, false)[0]
				var xf: Transform2D = game.callouts.get_global_transform_with_canvas().affine_inverse() * slab.get_global_transform_with_canvas()
				var l := xf * Vector2.ZERO
				var r := xf * Vector2(slab.size.x, 0)
				var gap := 999.0
				for foot in _feet(kind, banner):
					if foot.x >= l.x and foot.x <= r.x:
						gap = minf(gap, lerpf(l.y, r.y, (foot.x - l.x) / (r.x - l.x)) - foot.y)
				check(gap >= 0.0 and gap < 60.0, "%s: %s banner%s%s, the callout is just below it (%.0f px)" % [where, kind,
					", callout first" if callout_first else "", ", reduced motion" if still else "", gap])
	root.get_node("Settings").values["reduce_motion"] = "off"
	_clear_callouts()
	game._callout("X", 4, Vector2(360, 900))
	check(is_equal_approx(float(game.callouts.get_child(-1).get_meta("callout")), 260.0), "%s: alone, the callout opens in its old place" % where)
	_clear_callouts()
	game._banner("X")
	game._callout("X", 4, Vector2(360, 300))
	check(is_equal_approx(float(game.callouts.get_child(-1).get_meta("callout")), 760.0), "%s: a match high on the board keeps its callout on the lower half" % where)
	_clear_callouts()
	game._banner("X", "mummyblue")
	var fire = game.callouts.get_child(-1).get_child(0)
	fire.step(fire.READ + fire.BURN)
	game._callout("X", 4, Vector2(360, 900))
	check(is_equal_approx(float(game.callouts.get_child(-1).get_meta("callout")), 260.0), "%s: over a banner that burned up, the callout opens in its old place" % where)
	_clear_callouts()
	await _frames(1)


func _clear_callouts() -> void:
	for ch in game.callouts.get_children():
		ch.free()


## No opaque pixel of any icon, at rest, over the score, coin and goal cards, and the two icons never touch.
func _test_clear_of_cards(f) -> void:
	var cards := {"score": [game.hudb_score, Rect2(0, 0, 214, 100)], "coins": [game.coin_card, Rect2(0, 0, 128, 54)],
		"goal": [game.hudb_phase, Rect2(0, 0, 182, 100)]}
	var mine := 0.0       # right edge of the player's icons
	var his := 720.0      # left edge of the boss's
	for boss_side in [true, false]:
		var god: String = f.id if boss_side else game.god_id
		var paths := {"normal": "res://assets/ui/hud_b/portrait_%s.png" % god}
		paths.merge(game.PORTRAIT_REACTIONS[god])
		var centre: Vector2 = f.BOSS_POS + Vector2(76, 110) if boss_side else game.HUDB_PORTRAIT_POS + f.PLAYER_OFF + Vector2(76, 110)
		var hits := []
		for icon in paths:
			var im: Image = (load(paths[icon]) as Texture2D).get_image()
			if im.is_compressed():
				im.decompress()
			var k := 184.0 / im.get_width()
			for y in range(0, im.get_height(), 3):
				for x in range(0, im.get_width(), 3):
					if im.get_pixel(x, y).a < 0.4:
						continue
					var d: Vector2 = (Vector2(x, y) * k - Vector2(16, 16) - Vector2(76, 110)) * f.SMALL
					var at := centre + Vector2(-d.x if boss_side else d.x, d.y)
					if boss_side and icon == "victory":
						at += f.VICTORY_NUDGE
					if boss_side:
						his = minf(his, at.x)
					else:
						mine = maxf(mine, at.x)
					for c in cards:
						var node: Control = cards[c][0]
						if (cards[c][1] as Rect2).has_point((game.hud_top.get_global_transform().affine_inverse() * node.get_global_transform()).affine_inverse() * at) 								and not hits.has(icon + " on " + c):
							hits.append(icon + " on " + c)
		check(hits.is_empty(), "hud: no icon of %s covers a card %s" % ["the boss" if boss_side else "the player", hits])
	check(mine < his, "hud: the two portraits never touch (%.0f, %.0f)" % [mine, his])


## Centre of a portrait on the screen (the idle bob moves it up to 3 px).
func _centre(portrait: Control) -> Vector2:
	return portrait.get_global_transform_with_canvas() * Vector2(76, 110)


func _near(a: Vector2, b: Vector2) -> bool:
	return absf(a.x - b.x) <= 3.0 and absf(a.y - b.y) <= 4.5


## Where the first row starts on the screen.
func _board_top() -> float:
	return game.board.get_global_transform_with_canvas().origin.y


## Opens a banner, a sequence callout and the widest grade, one at a time, and says whether the slanted top edge of each one
## rests under every mark [right edge, foot].
func _open_under(marks: Array) -> bool:
	var ok := true
	for notice in [func() -> void: game._banner("X"),
			func() -> void: game._callout("X", 4, Vector2(360, 900)),
			func() -> void: game._grade_callout(game.SpellCtrl.GRADE_TRY_AGAIN, Vector2(360, 900))]:
		var box = null
		for i in 8:   # a long frame of a busy computer can carry a notice from its opening to its end: then it opens again
			notice.call()
			box = game.callouts.get_child(-1)
			await create_timer(0.4, true, false, true).timeout   # past the slam-in
			await process_frame
			if is_instance_valid(box):
				break
		var slab: Control = box.find_children("*", "Panel", true, false)[0]
		var a := slab.get_global_transform_with_canvas() * Vector2.ZERO
		var b := slab.get_global_transform_with_canvas() * Vector2(slab.size.x, 0)
		for m in marks:
			ok = ok and lerpf(a.y, b.y, (m[0] - a.x) / (b.x - a.x)) >= m[1]
		box.queue_free()
	game._banner("X", "mummy")   # the bandages have no panel: they hang from the height of the ribbon
	return ok and is_equal_approx(game.callouts.get_child(-1).position.y, 228.0)


## With a tall tower the xN goes to the left of the player's portrait, clear of it and of the boss's timer (creator, 2026-12-25).
func _test_word_beside(f) -> void:
	var w = game.seq_widget
	var old_running: bool = game.board.running
	var old_rise_pause: float = game.board.rise_pause
	var saved: Array = []
	for row in game.board.grid:
		saved.append(row.duplicate())
	game.board.running = false
	game.board.rise_pause = 1e9
	var rows: Array = []
	for r in Board_ROWS():
		rows.append("010101" if r % 2 == 0 else "101010")
	fill(game.board, rows)
	game.seq_level = 5
	game.seq_timer = 5.0
	await _frames(80)
	game.seq_timer = 5.0
	var at: Vector2 = w.FIGHT + Vector2(0.0, game.BOARD_POS.y)
	var small: float = w.FIGHT_SCALE
	var mid: Vector2 = w.position + w.AREA * 0.5 * w.scale.x
	check(w.beside, "word beside: a full board takes the xN out of the river")
	check(w.get_parent() == game.hud, "word beside: it lives in the HUD (parent %s)" % w.get_parent())
	check(mid.distance_to(at) <= 3.0, "word beside: in a fight the middle rests at %s (is %s)" % [at, mid])
	check(absf(w.scale.x - small) <= 0.01 and absf(w.scale.y - small) <= 0.01, "word beside: in a fight it is taken down to %.2f (is %.3f)" % [small, w.scale.x])
	var hud_inv: Transform2D = game.hud_top.get_global_transform_with_canvas().affine_inverse()
	var ink: Rect2 = hud_inv * w.get_global_transform_with_canvas() * Rect2(Vector2(w.word.position.x, w.AREA.y * 0.5 - 90.0), Vector2(w.word.size.x, 180.0))
	var face: Rect2 = Rect2(hud_inv * _centre(game.hudb_portrait) - Vector2(64.0, 64.0), Vector2(128.0, 128.0))
	var tc: Vector2 = f.TIMER_AT
	var timer_box: Rect2 = Rect2(tc - Vector2(34.0, 34.0), Vector2(68.0, 68.0))
	check(not ink.intersects(face), "word beside: the xN does not cross the player's portrait (word %s, portrait %s)" % [ink, face])
	check(not ink.intersects(timer_box), "word beside: the xN does not cross the timer (word %s, timer %s)" % [ink, timer_box])
	check(ink.position.x >= 0.0, "word beside: the xN starts inside the screen (left edge %.1f)" % ink.position.x)
	game._end_sequence()
	await _frames(40)
	for r in saved.size():
		for c in 6:
			game.board.grid[r][c] = saved[r][c]
	game.board.running = old_running
	game.board.rise_pause = old_rise_pause


func _test_hud() -> void:
	game = await _open("ra", "")
	check(_near(_centre(game.hudb_portrait), Vector2(360, 144)), "hud: normal run, the portrait 30 px lower %s" % _centre(game.hudb_portrait))
	# the lowest art of an icon ends 217 px below the top of its box (the magic of Ra), the xN stamp 204
	var top: float = game.HUDB_PORTRAIT_POS.y
	check(await _open_under([[436.0, top + 217.0], [462.0, top + 204.0]]), "hud: normal run, the banners and callouts open under the portrait")
	game._banner("X", "inkwave")
	check((game.callouts.get_child(-1).get_global_transform_with_canvas() * Vector2.ZERO).y >= top + 222.0, "hud: normal run, the ink banner opens under it too")
	check(top + 222.0 < _board_top(), "hud: normal run, the tallest icon ends above the board (%.0f)" % _board_top())
	var gain_at: int = game.gain_lbl.get_index()
	game.queue_free()
	await _frames(3)
	game = await _open("ra", "ra_trial")
	var f = game.boss
	game.board.rise_speed = 0.0
	var n := 0
	while f.enter_t < f.ENTER and n < 600:
		n += 1
		await process_frame
	for i in 40:   # the portraits come to rest
		await process_frame
	var me := _centre(game.hudb_portrait)
	var foe := _centre(f.slot)
	check(f.slot.is_visible_in_tree() and game.hudb_portrait.is_visible_in_tree() and _near(me, Vector2(258, 174)) and _near(foe, Vector2(428, 174)), "hud: both portraits between the score and goal cards %s %s" % [me, foe])
	_test_clear_of_cards(f)
	check(f.timer.visible, "hud: the timer of the next curse is on")
	var want := {8.0: 8, 7.01: 8, 7.0: 7, 3.2: 4, 0.4: 1, 0.0: 1}
	var ok := true
	for left in want:
		game.boss_curse_t = left
		ok = ok and f.timer_secs() == want[left]
	check(ok, "timer: counts 8 to 1")
	game.boss_curse_t = 0.01
	f.update(0.02)
	check(f.timer_secs() == 8 and f.cast_left > 0.0, "timer: starts over when the boss casts")
	await _test_voice(f)
	await _test_comets(f)
	# a hit-stop starts with the delta of the frame before it: the HUD must not jump
	f._timer_pop = 1.0
	Engine.time_scale = 0.05
	f._process(0.016)
	Engine.time_scale = 1.0
	check(f._timer_pop > 0.85, "hud: no jump when a hit-stop starts")
	# nothing opens over the portraits (the art and the magic of the boss) or the timer
	check(await _open_under([[330.0, 268.0], [492.0, 255.0], [498.0, 268.0], [f.TIMER_AT.x + 34.0, f.TIMER_AT.y + 38.0]]),
		"hud: in a fight, the banners and callouts open under the portraits and the timer")
	await _test_together("hud, in a fight")
	check(268.0 < _board_top() and f.TIMER_AT.y + 38.0 < _board_top(), "hud: in a fight, the icons and the timer end above the board")
	await _test_word_beside(f)
	# the last points come while a spell is being aimed and a banner is open: both leave, and the spell keeps its charge
	var sid: String = game.spells.order[0]
	game.spells.spells[sid].charge = 100.0
	game._begin_spell_aim(sid)
	var aimed: bool = game.spells.aiming_spell == sid
	game._banner("X")
	var last = game.callouts.get_child(-1)
	f.defeat(func() -> void: pass)
	check(aimed and game.spells.aiming_spell == "" and is_equal_approx(Engine.time_scale, 1.0) and float(game.spells.get_cooldown(sid)) == 0.0
		and float(game.spells.get_charge(sid)) == 100.0, "defeat: the aim ends without a cast, the charge stays")
	await create_timer(0.3, true, false, true).timeout
	await _frames(2)   # timers fire before the tweens of their frame
	check(not is_instance_valid(last) or last.modulate.a < 0.05, "defeat: an open banner leaves before the scene")
	check(not f.timer.visible and not f.slot.visible, "hud: the timer leaves with the boss")
	# the magic the player gathers for the last blow is heard until the blow, not over the victory
	var scene = game.find_children("*", "Control", true, false).filter(func(c) -> bool: return c.get_script() == f.BossDefeat)[0]
	n = 0
	while (scene.charge == null or scene.t < scene.T_HIT - 0.1) and n < 2000:
		n += 1
		await process_frame
	check(not scene.hit and scene.charge.stream != null and scene.charge.playing, "defeat: the magic is heard until the blow")
	while not scene.hit and n < 2000:
		n += 1
		await process_frame
	await create_timer(0.15, true, false, true).timeout
	check(scene.hit and not scene.charge.playing and not game.sfx_players.any(func(p) -> bool: return p.playing and p.stream == game.sfx.sun_beam_charge),
		"defeat: its sound ends with the blow")
	n = 0
	while game.choosing_upgrade and n < 2000:
		n += 1
		await process_frame
	# back to a normal run (Endless): everything returns to its place
	var parts := [f.slot, f.veil, f.timer, f.fx]
	f.leave()
	game.boss = null
	await _frames(3)
	check(not parts.any(func(p) -> bool: return is_instance_valid(p)), "hud: nothing of the fight stays on the screen")
	check(game.hudb_portrait.is_visible_in_tree() and _near(_centre(game.hudb_portrait), Vector2(360, 144)) and game.hudb_portrait.scale.is_equal_approx(Vector2.ONE), "hud: after the fight the portrait is back")
	check(is_equal_approx(game.gain_y, 104.0), "hud: the points rise from their old place again")
	check(game.hudb_phase.position.is_equal_approx(Vector2(470, 14))
		and is_equal_approx(game.gain_lbl.position.x, 150.0) and game.gain_lbl.get_index() == gain_at, "hud: and the cards too")
	# a stage lost while aiming: its continue brings the board back without the old aim
	game._begin_spell_aim(sid)
	aimed = game.spells.aiming_spell == sid
	game._stage_lost()
	check(aimed and game.spells.aiming_spell == "", "stage lost: the aim ends with it")
	game.queue_free()
	await _frames(3)


## The banner of the blue mummies: the words stay whole for 1.5 s, then strips and words burn up where they are, then it is gone.
func _test_burn() -> void:
	game = await _open("ra", "ra_trial")
	game.board.rise_speed = 0.0
	for still in [false, true]:
		var how := "reduced motion" if still else "normal"
		root.get_node("Settings").values["reduce_motion"] = "on" if still else "off"
		game._banner("BLUE MUMMIES!", "mummyblue")
		var box: Control = game.callouts.get_child(-1)
		var fire = box.get_child(0)
		var words: Label = box.find_children("*", "Label", true, false)[0]
		var half: float = fire.BOX.size.x * 0.5
		var w: float = words.get_theme_font("font").get_string_size(words.text, HORIZONTAL_ALIGNMENT_LEFT, -1, 46).x
		await _frames(2)
		check(words.material == fire._mat, "burn banner, %s: the words burn with the strips" % how)
		while is_instance_valid(fire) and fire.t < 1.2:
			await process_frame
		check(fire._front > 0.0 and fire._front < half - w * 0.5 - 60.0 and is_equal_approx(box.modulate.a, 1.0),
			"burn banner, %s: the fire is on the strips and has not reached the words (%.0f px)" % [how, fire._front])
		check(game.banner_fire > 0.9, "burn banner, %s: the flames are heard" % how)
		while is_instance_valid(fire) and fire.t < fire.READ + fire.BURN:
			await process_frame
		check(is_zero_approx(box.modulate.a) if still else (fire._front > half and absf(box.position.x) < 1.0),
			"burn banner, %s: nothing left at the end, and it did not slide away" % how)
		check(game.banner_fire == 0.0, "burn banner, %s: the flames are silent at the end" % how)
		await create_timer(0.7, true, false, true).timeout
		check(not is_instance_valid(box), "burn banner, %s: it is gone" % how)
	root.get_node("Settings").values["reduce_motion"] = "off"
	game._banner("BLUE MUMMIES!", "mummyblue")
	await create_timer(0.8, true, false, true).timeout
	game.callouts.get_child(-1).queue_free()
	await _frames(2)
	check(game.banner_fire == 0.0, "burn banner: cut short, the flames stop too")
	game._banner("RED MUMMIES!", "mummy")
	check(game.callouts.get_child(-1).find_children("*", "Label", true, false)[0].material == null, "burn banner: the red one does not burn")
	game.queue_free()
	await _frames(3)


func _test_endless() -> void:
	var J = load("res://scripts/journey.gd")
	var BF = load("res://scripts/boss_fight.gd")
	game = await _open("ra", "")
	game.spells.next_upgrade_score = 1000000   # no spell upgrade is due: it would open before the boss, also after a resume
	game.score = 85000
	game.phase = 9
	game._check_phase()
	check(game.phase == 10 and game.boss == null and game.phase_held(), "endless: phase 10 opens its reward before the boss")
	var guard := 0
	var guard2 := 0
	var guard3 := 0
	while game.rewards.showing != "reward" and game.boss == null and guard < 100:
		guard += 1
		await create_timer(0.05, true, false, true).timeout
	check(game.rewards.showing == "reward" and game.rewards.items.size() == 1 and game.boss == null,
		"endless: the reward ribbon keeps the boss waiting")
	check(game.rewards.tap() and game.reward_layer != null, "endless: the ribbon opens the reward screen")
	await _frames(4)
	check(game.boss == null and game.choosing_upgrade and game.reward_layer != null, "endless: the open reward screen keeps the boss waiting")
	var picks := []
	for i in game.rewards.items.size():
		picks.append(String(game.rewards.options(i)[0]))
	game.rewards.take_all(picks)
	var rl = game.reward_layer
	rl.closed.emit()
	rl.queue_free()
	while game.rewards.showing != "fair" and game.boss == null and guard2 < 60:
		guard2 += 1
		await create_timer(0.05, true, false, true).timeout
	check(game.rewards.showing == "fair" and game.boss == null, "endless: the fair ribbon keeps the boss waiting")
	check(game.rewards.tap() and game.shop.visiting(), "endless: the fair opens from its ribbon")
	await _frames(4)
	check(game.boss == null and game.shop.visiting(), "endless: the boss waits for the fair")
	while not game.shop.visit_ui.fx._started:
		await process_frame
	game.shop.visit_ui.request_exit()
	var deadline := Time.get_ticks_msec() + 8000
	while game.shop.visiting() and Time.get_ticks_msec() < deadline:
		await process_frame
	await _opening(game)
	check(game.boss != null and game.boss.id in BF.rivals("ra") and game.boss.target == 15000 and game.boss.from_score == 85000 and not game.shop_pending,
		"endless: then a rival of Ra comes, 15,000 points (%s)" % (game.boss.id if game.boss != null else "none"))
	# the run is closed in the fight and resumed: the boss is only back after the entrance, and no wave may fall before it
	game.mummy_timer = 0.5
	var saved: Dictionary = JSON.parse_string(JSON.stringify(game.RunState.serialize(game)))
	game.queue_free()
	await _frames(3)
	game = load("res://scripts/game_3d.gd").new("ra", false, saved, "")
	game.probe_lock = true
	root.add_child(game)
	var guard4 := 0
	while game.boss == null and guard4 < 80:
		guard4 += 1
		await create_timer(0.05, true, false, true).timeout
	check(game.boss != null and game.boss.id == String(saved.get("boss", "")) and game.board.mummy_count() == 0
		and is_equal_approx(game.mummy_timer, 0.5), "endless: a resumed fight gets the same rival and no wave")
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
	var pools_ok := true
	for g in J.CURSES:
		var god := String(g)
		var pool: Array = BF.rivals(god)
		var want: int = BF.LIVE_BOSSES.filter(func(r): return String(r) != god).size()
		pools_ok = pools_ok and not (god in pool) and pool.size() == want and pool.all(func(r): return BF.LIVE_BOSSES.has(String(r)))
		pools_ok = pools_ok and not ("horus" in pool) and not ("sobek" in pool)
	check(pools_ok, "endless: rivals are the live bosses with curses, never the player's own, and Horus and Sobek stay out")
	var dice := RandomNumberGenerator.new()
	dice.seed = 11
	var draw_ok := true
	var all_rivals_seen := true
	for g in J.CURSES:
		var who := String(g)
		var seen := {}
		var pool2: Array = BF.rivals(who)
		for i in 60:
			var r: String = BF.draw_rival(who, dice)
			draw_ok = draw_ok and r != who and r in pool2
			seen[r] = true
		all_rivals_seen = all_rivals_seen and seen.size() == pool2.size()
	check(draw_ok, "endless: the draw never picks the player's own god and picks only gods with curses")
	check(all_rivals_seen, "endless: every rival of a god can be drawn (random, not fixed)")
	game = await _open("anubis", "")
	check(game.rewards.items.is_empty(), "endless: no reward is queued before the drawn rival")
	game.spells.next_upgrade_score = 1 << 30
	game.phase = 10
	game.score = 85000
	await _frames(6)
	await _opening(game, 400)
	check(game.boss != null and game.boss.id in BF.rivals("anubis") and game.boss.target == 15000,
		"endless: Anubis fights a drawn rival (never himself) on phase 10 (%s)" % (game.boss.id if game.boss != null else "none"))
	game.queue_free()
	await _frames(2)


## Closing the app during the Endless opening keeps the run saved with its phase, score and spells; the fight opens again on resume.
func _test_endless_save() -> void:
	var save = root.get_node("Save")
	save.clear_all_runs()
	game = await _open("ra", "")
	game.spells.next_upgrade_score = 1 << 30
	var sid: String = game.spells.order[0]
	game.spells.spells[sid].charge = 42.0
	game.spells.spells[sid].level = 2
	game.phase = 10
	game.score = 85000
	game.board.rise_pause = 1e9
	game.probe_lock = false
	var n := 0
	while game.boss_scene == null and n < 240:
		n += 1
		await create_timer(0.05, true, false, true).timeout
	check(game.boss_scene != null, "endless save: phase 10 opens the cutscene")
	var saved: Dictionary = save.load_run()
	var sp: Dictionary = saved.get("spells", {})
	check(int(saved.get("phase", 0)) == 10 and int(saved.get("score", 0)) == 85000 and sp.get("order", []) == game.spells.order
		and is_equal_approx(float(sp.get("spells", {}).get(sid, {}).get("charge", 0.0)), 42.0)
		and int(sp.get("spells", {}).get(sid, {}).get("level", 0)) == 2,
		"endless save: closing during the cutscene keeps the phase, score and spells")
	game.probe_lock = true
	game.queue_free()
	await _frames(3)
	game = load("res://scripts/game_3d.gd").new("ra", false, saved, "")
	game.probe_lock = true
	root.add_child(game)
	await _frames(3)
	game.skip_intro()
	check(game.phase == 10 and game.score == 85000 and is_equal_approx(float(game.spells.get_charge(sid)), 42.0)
		and int(game.spells.get_level(sid)) == 2, "endless save: the resumed run keeps the phase, score and spells")
	n = 0
	while game.boss_scene == null and n < 240:
		n += 1
		await create_timer(0.05, true, false, true).timeout
	check(game.boss_scene != null, "endless save: the fight opens again on resume")
	game.queue_free()
	await _frames(2)
