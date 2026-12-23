extends SceneTree
## Special chameleon block tests (creator, 2026-12-22): matches with its own symbol, stays and changes symbol in its first 3 matches,
## clears in the 4th; a tap spends it into a plain block; dragging, gravity, spells, mummies, ink, metal, Ankh, waves, save, HUD.
## Run: godot --headless --path . -s res://tests/test_chameleon_block.gd -- --fresh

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


func make(seed_v := 11):
	var b = BoardScript.new()
	b.rng.seed = seed_v
	b._empty_grid()
	b.rise_speed = 0.0
	return b


func run_for(b, secs: float) -> void:
	var t := 0.0
	while t < secs:
		b.step(DT)
		t += DT


func place(b, r: int, c: int, t: int, sp := ""):
	var blk = b.new_block(t)
	blk.sp = sp
	b.grid[r][c] = blk
	return blk


## A no-match background: symbol = (r + 2c) % 5, from `from_row` to the bottom.
func fill_no_match(b, from_row: int) -> void:
	for r in range(from_row, b.ROWS):
		for c in b.COLS:
			place(b, r, c, (r + 2 * c) % 5)


func _init() -> void:
	_run.call_deferred()


func _run() -> void:
	_matches()
	_tap()
	_others()
	_waves()
	await _in_game()
	print("RESULT test_chameleon_block: %d ok, %d failed" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _matches() -> void:
	var b = make()
	place(b, 11, 0, 1)
	place(b, 11, 1, 1)
	var ch = place(b, 11, 2, 1, "chameleon")
	check(b.find_matches().size() == 3, "A A chameleon(A) is a match")
	ch.t = 2
	check(b.find_matches().is_empty(), "A A chameleon(B) is not: it only matches with its own symbol")
	ch.t = 1
	var changes := []
	var cleared := []
	var ends := []
	b.chameleon_changed.connect(func(c, f, t, m): changes.append([c, f, t, m]))
	b.blocks_cleared.connect(func(n, lvl, pw, ctr, sym): cleared.append([n, lvl, pw, ctr, sym]))
	b.chameleon_cleared.connect(func(cs, why): ends.append([cs, why]))
	b.step(DT)
	check(b.grid[11][0].s == b.S.CLEAR and b.grid[11][1].s == b.S.CLEAR and ch.s == b.S.IDLE, "the two stones clear, the chameleon stays")
	check(ch.t != 1 and int(ch.hits) == 1 and ch.sp == "chameleon", "it became another symbol and has one change less")
	check(changes == [[Vector2i(2, 11), 1, int(ch.t), 1]], "chameleon_changed tells the cell, both symbols and the changes made")
	check(cleared.size() == 1 and cleared[0][0] == 3 and cleared[0][4] == 1, "the match keeps its full size (3) and the symbol it was made with")
	check((cleared[0][3] as Vector2).distance_to(b.cell_center(Vector2i(1, 11))) < 0.1, "the centre of the match counts the chameleon")
	run_for(b, 0.8)
	check(b.grid[11][0] == null and b.grid[11][1] == null and b.grid[11][2] == ch and changes.size() == 1, "after the clear only the chameleon is left, and it does not change again by itself")
	check(b.destroyed_history.size() == 2, "the Ankh history keeps only the stones that really left")
	for i in 2:
		check(float(ch.morph) == 0.0, "it has finished changing")
		place(b, 11, 0, int(ch.t))
		place(b, 11, 1, int(ch.t))
		run_for(b, 0.8)
	check(changes.size() == 3 and int(ch.hits) == 3 and b.grid[11][2] == ch and ends.is_empty(), "it survives 3 matches, changing in each one (CHAMELEON_LIVES)")
	for rec in changes:
		check(rec[1] != rec[2], "change %d never repeats the symbol it had (%d -> %d)" % [rec[3], rec[1], rec[2]])
	place(b, 11, 0, int(ch.t))
	place(b, 11, 1, int(ch.t))
	b.step(DT)
	check(ch.s == b.S.CLEAR, "in the 4th match it clears like any stone")
	run_for(b, 0.8)
	check(b.grid[11][2] == null and ends == [[[Vector2i(2, 11)], "match"]] and changes.size() == 3, "and leaves the board with chameleon_cleared(match)")
	b.free()

	# never a ready match by itself, on a crowded board, whatever the seed
	var ready := 0
	for i in 60:
		b = make(300 + i)
		fill_no_match(b, 6)
		var cell := Vector2i(1 + i % 4, 8 + i % 3)
		var c2 = b.grid[cell.y][cell.x]
		c2.sp = "chameleon"
		b.grid[cell.y][cell.x - 1].t = c2.t
		b.grid[cell.y][cell.x + 1].t = c2.t
		b._start_matches()
		ready += 1 if b.find_matches().has(cell) else 0
		b.free()
	check(ready == 0, "the new symbol never makes a ready match where it stands (60 boards)")

	# it falls with the gravity, and a line it closes on the way is a chain
	b = make()
	var top = place(b, 8, 3, 2, "chameleon")
	place(b, 9, 3, 2)
	place(b, 10, 3, 2)
	place(b, 11, 3, 4)
	b.step(DT)
	check(top.s != b.S.CLEAR and b.grid[9][3].s == b.S.CLEAR, "vertical match with the chameleon on top")
	var n: int = top.t
	place(b, 11, 2, 0)
	place(b, 10, 2, n)
	place(b, 11, 4, 0)
	place(b, 10, 4, n)
	var lv := [0]
	b.blocks_cleared.connect(func(_n, lvl, _p, _c, _s): lv[0] = maxi(lv[0], lvl))
	run_for(b, 1.4)
	check(lv[0] == 2 and int(top.hits) == 2, "it falls into the gap; the line it closes there is a chain and changes it again")
	b.free()

	_turning()

	# two chameleons in one match: both stay
	b = make()
	var x = place(b, 11, 0, 3, "chameleon")
	place(b, 11, 1, 3)
	var y = place(b, 11, 2, 3, "chameleon")
	run_for(b, 0.7)
	check(b.grid[11][0] == x and b.grid[11][2] == y and b.grid[11][1] == null and x.t != 3 and y.t != 3, "two chameleons in the same match both stay and change")
	b.free()

	# a rock of Apep next to it cracks, a red mummy next to it dies, as in any match
	b = make()
	place(b, 11, 0, 3)
	place(b, 11, 1, 3)
	place(b, 11, 2, 3, "chameleon")
	place(b, 11, 3, 1, "scale")
	place(b, 10, 2, 1, "mummy")
	run_for(b, 0.8)
	check(b.grid[11][3] != null and b.grid[11][3].sp == "" and b.mummy_count() == 0, "it still cracks the rock and kills the red mummy beside it")
	b.free()


## What the stone shows is what it matches with: while the scales turn, the new symbol does not count yet.
func _turning() -> void:
	var b = make()
	place(b, 11, 0, 1)
	place(b, 11, 1, 1)
	var ch = place(b, 11, 2, 1, "chameleon")
	b.step(DT)
	var n: int = ch.t
	place(b, 11, 3, n)
	place(b, 11, 4, n)
	check(b.find_matches().is_empty(), "a line with the new symbol does not go while the scales are turning")
	run_for(b, 0.40)
	check(int(ch.hits) == 1 and b.grid[11][3] != null and b.grid[11][3].s == b.S.IDLE, "not before CHAMELEON_TURN_TIME")
	run_for(b, 0.12)
	check(int(ch.hits) == 2 and b.grid[11][3].s == b.S.CLEAR, "and goes as soon as the new symbol is on the stone")
	b.free()

	# the player's move into that line is not a failed move
	b = make()
	place(b, 11, 0, 1)
	place(b, 11, 1, 1)
	ch = place(b, 11, 2, 1, "chameleon")
	b.step(DT)
	n = ch.t
	place(b, 11, 3, n)
	place(b, 11, 5, n)
	var rec := [0, 0]
	b.move_failed.connect(func(): rec[0] += 1)
	b.blocks_cleared.connect(func(_n, _l, _p, _c, _s): rec[1] += 1 if b.last_clear_from_move else 0)
	check(b.try_swap(11, 4), "the player closes the line while it is still turning")
	run_for(b, 0.9)
	check(rec == [0, 1] and int(ch.hits) == 2, "the move waits for the scales and is credited as a match (failed %d, credited %d)" % rec)
	b.free()

	# a wildcard does not pair with a symbol that is not on the stone yet
	b = make()
	ch = place(b, 11, 2, 1, "chameleon")
	ch.morph = 0.3
	place(b, 11, 3, 1)
	var w = place(b, 11, 4, 5, "wild")
	b._resolve_wildcards()
	check(w.sp == "wild", "a wildcard waits for the scales too")
	b.free()

	# two chameleons side by side that change together never pick a ready match between them
	var ready := 0
	for i in 60:
		b = make(700 + i)
		place(b, 11, 0, 2, "chameleon")
		place(b, 11, 1, 2, "chameleon")
		place(b, 11, 2, 2, "chameleon")
		run_for(b, 1.2)
		for c in 3:
			ready += 1 if int(b.grid[11][c].hits) != 1 else 0
		b.free()
	check(ready == 0, "three chameleons that match together never line up again by themselves (60 boards)")

	# the finger was down on it when a match changed it: letting go does not spend the new symbol
	b = make()
	ch = place(b, 11, 2, 1, "chameleon")
	place(b, 11, 1, 1)
	b.press(b.cell_center(Vector2i(2, 11)))
	place(b, 11, 0, 1)
	b.step(DT)
	b.release()
	check(ch.sp == "chameleon" and int(ch.hits) == 1, "a match under the finger does not turn the release into a tap")
	check(not b.tap_chameleon(Vector2i(2, 11)), "and it cannot be tapped while the scales turn")
	b.free()

	# a boss curse does not fall on a tapped block that is still changing
	b = make()
	place(b, 11, 2, 1, "chameleon")
	b.tap_chameleon(Vector2i(2, 11))
	check(b.pick_scorch(1).is_empty(), "the boss does not burn a block that is still changing")
	b.free()


func _tap() -> void:
	var b = make()
	var ch = place(b, 11, 2, 1, "chameleon")
	var taps := []
	b.chameleon_tapped.connect(func(c, f, t): taps.append([c, f, t]))
	b.press(b.cell_center(Vector2i(2, 11)))
	check(ch.sp == "chameleon", "pressing it does nothing yet")
	b.release()
	check(ch.sp == "" and ch.t != 1 and taps == [[Vector2i(2, 11), 1, int(ch.t)]], "a tap spends it: a plain block of another symbol")
	b.free()

	b = make()
	ch = place(b, 11, 2, 1, "chameleon")
	place(b, 11, 1, 0)
	b.press(b.cell_center(Vector2i(2, 11)))
	b.drag(b.cell_center(Vector2i(3, 11)))
	b.release()
	check(ch.sp == "chameleon" and b.grid[11][3] == ch, "dragging moves it like a normal stone and never spends it")
	run_for(b, 0.3)
	b.press(b.cell_center(Vector2i(3, 11)))
	b.drag(b.cell_center(Vector2i(3, 11)) + Vector2(9, 5))
	b.release()
	check(ch.sp == "", "a finger that trembles a few pixels still taps")
	b.free()

	# the pile rises one row while the finger is down
	b = make()
	ch = place(b, 11, 2, 1, "chameleon")
	b.press(b.cell_center(Vector2i(2, 11)))
	b._shift_up()
	b.release()
	check(ch.sp == "" and b.grid[10][2] == ch, "the tap finds the block even if its row went up under the finger")
	b.free()

	# a line closed by the tap is a chain, never credited to a move; the change is seen first
	var chains := 0
	var early := 0
	var moves := 0
	for i in 40:
		b = make(900 + i)
		ch = place(b, 11, 2, 1, "chameleon")
		for t in [[11, 0, 2], [11, 1, 2], [11, 3, 3], [11, 4, 3], [10, 2, 4], [9, 2, 4]]:
			place(b, t[0], t[1], t[2])
		var rec := [0, 0]
		b.blocks_cleared.connect(func(_n, lvl, _p, _c, _s):
			rec[0] = lvl
			rec[1] += 1 if b.last_clear_from_move else 0)
		b.tap_chameleon(Vector2i(2, 11))
		run_for(b, 0.2)
		early += 1 if rec[0] > 0 else 0
		run_for(b, 0.5)
		chains += 1 if rec[0] == 2 else 0
		moves += rec[1]
		b.free()
	check(chains > 10 and moves == 0, "a line closed by the tap clears as a chain (%d of 40 taps)" % chains)
	check(early == 0, "and only after the block has shown its new symbol (CHAMELEON_TAP_TIME)")

	b = make()
	ch = place(b, 11, 2, 1, "chameleon")
	ch.bound = 3.0
	b.press(b.cell_center(Vector2i(2, 11)))
	b.release()
	check(ch.sp == "chameleon", "wrapped by the boss it cannot be tapped")
	ch.bound = 0.0
	ch.s = b.S.FALL
	check(not b.tap_chameleon(Vector2i(2, 11)), "nor while it falls")
	b.free()


func _others() -> void:
	var b = make()
	place(b, 11, 2, 1, "chameleon")
	var ends := []
	b.chameleon_cleared.connect(func(cs, why): ends.append([cs, why]))
	b.destroy_cells([Vector2i(2, 11)], "line_cut", false)
	run_for(b, 0.8)
	check(b.grid[11][2] == null and ends == [[[Vector2i(2, 11)], "power"]], "a destructive spell destroys it, whatever changes it had left")
	check(String(b.destroyed_history[0].sp) == "chameleon", "the Ankh remembers it")
	place(b, 11, 0, 3)
	check(b.replace_block_with(Vector2i(0, 11), b.recent_destroyed(3, true)[0]) and b.grid[11][0].sp == "chameleon" and b.chameleon_lives(b.grid[11][0]) == 3, "the Ankh Lv.3 brings it back with its 3 changes")
	check(b.recent_destroyed(3, false).is_empty(), "the lower levels do not offer it")
	b.free()

	b = make()
	place(b, 11, 2, 1, "chameleon")
	check(not b.can_mummy_target(Vector2i(2, 11)) and not b.make_walk_mummy(Vector2i(2, 11), false), "the Wandering Mummy cannot pick it")
	check(b._mummy_partner_ok(b.grid[11][2]), "a red mummy can trade places with it")
	check(b.negative_cells().is_empty(), "it is not a negative block")
	b.free()

	b = make()
	place(b, 11, 2, 1, "chameleon").hits = 2
	place(b, 11, 3, 0, "ink")
	check(b._ink_paintable(Vector2i(2, 11)), "the ink can paint it")
	b._ink_apply(Vector2i(2, 11), 4)
	check(b.grid[11][2].sp == "" and b.grid[11][2].t == 4 and int(b.grid[11][2].hits) == 0, "and leaves a plain block")
	b.free()

	b = make()
	place(b, 11, 2, 1, "chameleon")
	var m = place(b, 8, 2, 3, "metal")
	run_for(b, 1.2)
	check(b.grid[11][2] == m and b.chameleon_count() == 0, "a falling metal block crushes it")
	b.free()

	b = make()
	place(b, 11, 0, 1, "chameleon")
	place(b, 11, 1, 5, "wild")
	place(b, 11, 2, 1)
	b.step(DT)
	check(b.grid[11][1].s == b.S.CLEAR and int(b.grid[11][0].hits) == 1, "a wildcard completes a trio with it")
	b.free()

	b = make()
	place(b, 11, 0, 1)
	place(b, 11, 1, 1)
	place(b, 11, 2, 1, "chameleon")
	b.doom_armed = true
	b._pending_move = true
	var called := [0]
	b.doom_triggered.connect(func(n, _c): called[0] = n)
	b.step(DT)
	check(called[0] == 2, "the call of the boss counts the blocks destroyed, not the chameleon that stayed")
	b.free()


func _waves() -> void:
	var b = make()
	fill_no_match(b, 7)
	check(b.drop_chameleon(2) == 2 and b.chameleon_count() == 2, "drop_chameleon brings blocks from the sky")
	var ok := true
	for r in b.ROWS:
		for c in b.COLS:
			var blk = b.grid[r][c]
			if blk != null and blk.sp == "chameleon" and (blk.fy >= 0.0 or b.chameleon_lives(blk) != 3):
				ok = false
	check(ok and b.find_matches().is_empty(), "above the well, with 3 changes, never as a ready match")
	b.free()
	b = make()
	for r in b.ROWS:
		for c in b.COLS:
			place(b, r, c, (r + 2 * c) % 5)
	check(b.drop_chameleon(1) == 0, "nowhere to fall on a full board")
	b.free()
	var D = root.get_node("Data")
	check(not D.chameleon_wave_active(6, 999.0) and D.chameleon_wave_active(7, 0.0), "waves from phase 7")
	check(D.CHAMELEON_FIRST_TIMER == 36.0 and D.chameleon_interval_for_phase(7) == 48.0 and D.chameleon_interval_for_phase(10) == 57.0, "first at 36 s, then 48 s + 3 s per phase")
	check(is_equal_approx(D.chameleon_two_chance(7), 0.05) and is_equal_approx(D.chameleon_two_chance(10), 0.08) and is_equal_approx(D.chameleon_two_chance(40), 0.15), "two blocks: 5% + 1% per phase, cap 15%")
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var two := 0
	for i in 4000:
		var n: int = D.chameleon_roll_count(17, rng)
		two += 1 if n == 2 else (0 if n == 1 else 100000)
	check(two > 480 and two < 720, "the roll follows the odds and never brings 3 (%d of 4000 at 15%%)" % two)


func _in_game() -> void:
	game = load("res://scripts/game_3d.gd").new("ra")
	game.probe_lock = true
	root.add_child(game)
	await process_frame
	await process_frame
	game.skip_intro()
	game.demo_reset(7, 5)
	var B = game.board
	var Save = root.get_node("Save")
	game.phase = 7
	check(game._threat_wave_live("chameleon"), "the card is live at phase 7")
	game.phase = 6
	check(not game._threat_wave_live("chameleon"), "no chameleon card at phase 6")
	game.phase = 7
	game.chameleon_next_count = 2
	game.chameleon_timer = 9.5
	await process_frame
	await process_frame
	check(game.chameleon_widget.visible and int(game._threat_secs["chameleon"]) == 10 and int(game._threat_count["chameleon"]) == 2, "card in the last 10 s, with the count and the seconds")
	game.chameleon_timer = 0.001
	var before: int = B.chameleon_count()
	await process_frame
	await process_frame
	check(B.chameleon_count() == before + 2 and is_equal_approx(game.chameleon_interval, 48.0), "the wave drops what the card announced and starts the next interval")
	var texts := ""
	for l in game.callouts.find_children("*", "Label", true, false):
		texts += (l as Label).text
	var want := String(TranslationServer.translate("BANNER_CHAMELEONS_ATTACK"))
	check(texts.contains(want.to_upper().replace(" ", "")), "plural banner for two blocks (%s)" % want)
	check(TranslationServer.translate("BLOCK_CHAMELEON_NAME") != &"BLOCK_CHAMELEON_NAME" and TranslationServer.translate("BLOCK_CHAMELEON_DESC") != &"BLOCK_CHAMELEON_DESC", "codex texts exist")

	# real pieces: the change animation runs on the piece of the block and ends by itself
	game.phase = 1
	game.demo_reset(7, 5)
	for r in B.ROWS:
		for c in B.COLS:
			B.grid[r][c] = null
	B.running = false
	var ch = place(B, 11, 2, 1, "chameleon")
	place(B, 11, 1, 1)
	place(B, 11, 0, 1)
	await process_frame
	await process_frame
	var P = game.pieces[ch.uid]
	check(String(P.key) == "chameleon_pyramid" and P.mi.material_override == game.mats["chameleon_pyramid"], "the piece wears the scales of its symbol")
	B.step(DT)
	B.running = true
	await process_frame
	await process_frame
	check(game.chameleon_fx.changing(int(ch.uid)) and P.mi.material_override != game.mats[P.key], "during the change the piece carries both symbols")
	check(float(game._ipc[P.mi.get_instance_id()].get("wrap_white", 0.0)) == 1.0, "the shader gets the changes made (patches of bare stone)")
	await create_timer(1.6).timeout
	check(not game.chameleon_fx.changing(int(ch.uid)) and P.mi.material_override == game.mats[P.key] and String(P.key) == "chameleon_" + game.NAMES[ch.t], "the change ends on the material of the new symbol")
	var stat0: int = Save.stat("blocks_chameleon")
	B.tap_chameleon(_cell_of(ch))
	await process_frame
	await process_frame
	check(game.chameleon_fx.changing(int(ch.uid)) and Save.stat("blocks_chameleon") == stat0 + 1, "a tap sheds the coat and counts in blocks_chameleon")
	await create_timer(1.2).timeout
	check(P.mi.material_override == game.mats[game.NAMES[ch.t]], "and leaves the plain stone")

	# pause: neither the scales nor the rule go on while the game is paused
	place(B, 11, 4, 0)
	place(B, 11, 5, 0)
	var pch = place(B, 11, 3, 0, "chameleon")
	await process_frame
	await process_frame
	await process_frame
	check(game.chameleon_fx.changing(int(pch.uid)), "it is changing when the game pauses")
	game.paused = true
	B.running = false
	await process_frame
	var pt: float = game.chameleon_fx.anims[int(pch.uid)].t
	var pm: float = pch.morph
	for i in 12:
		await process_frame
	check(is_equal_approx(float(game.chameleon_fx.anims[int(pch.uid)].t), pt) and is_equal_approx(float(pch.morph), pm), "pause holds the scales and the rule")
	var mid: Dictionary = JSON.parse_string(JSON.stringify(load("res://scripts/run_state.gd").serialize(game)))
	load("res://scripts/run_state.gd").restore(game, mid)
	var back = B.grid[11][3]
	check(back != null and back.sp == "chameleon" and int(back.t) == int(pch.t) and is_equal_approx(float(back.morph), pm), "saved in the middle of a change it comes back with the new symbol")
	game.paused = false
	B.running = true
	await create_timer(1.2).timeout
	for r in B.ROWS:
		for c in B.COLS:
			B.grid[r][c] = null

	# save and resume
	var RunState = load("res://scripts/run_state.gd")
	var s2 = place(B, 11, 5, 3, "chameleon")
	s2.hits = 2
	game.chameleon_timer = 21.5
	game.chameleon_interval = 54.0
	game.chameleon_next_count = 2
	var d: Dictionary = JSON.parse_string(JSON.stringify(RunState.serialize(game)))
	game.chameleon_timer = 0.0
	game.chameleon_next_count = 0
	B.grid[11][5] = null
	RunState.restore(game, d)
	var rb = B.grid[11][5]
	check(rb != null and rb.sp == "chameleon" and B.chameleon_lives(rb) == 1, "save/load keeps the block and the changes it has left")
	check(is_equal_approx(game.chameleon_timer, 21.5) and is_equal_approx(game.chameleon_interval, 54.0) and int(game.chameleon_next_count) == 2, "and the wave clock")
	var mix = load("res://scripts/sound_mix.gd")
	for part in ["wave", "change", "tap", "end"]:
		check(ResourceLoader.exists("res://assets/audio/duat/chameleon_%s.wav" % part) and mix.sfx_channel("chameleon_" + part) == "shatter", "sound chameleon_%s exists and has a slider" % part)


func _cell_of(b) -> Vector2i:
	for r in game.board.ROWS:
		for c in game.board.COLS:
			if game.board.grid[r][c] == b:
				return Vector2i(c, r)
	return Vector2i(-1, -1)
