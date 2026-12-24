extends SceneTree
## Natural matches on an open Sequence count as the next match; a swap closing a line with a chain-flagged block
## is still the player's move. Run:
## godot --headless --path . -s res://tests/test_sequence_natural.gd -- --fresh

const DT := 1.0 / 60.0

var passes := 0
var fails := 0
var clears: Array = []
var failed := 0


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


func _fill(b, rows: Array) -> void:
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = null
	for i in rows.size():
		for c in b.COLS:
			var ch: String = rows[i][c]
			if ch != ".":
				b.grid[b.ROWS - rows.size() + i][c] = b.new_block(int(ch))


func _game():
	var g = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	g.probe_lock = true
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	g.board.running = true
	g.board.rise_pause = 1e9
	g.board.blocks_cleared.connect(func(n, lvl, power, _c, _s):
		if not power:
			clears.append([n, lvl, g.board.last_clear_from_move, g.board.last_clear_same_move]))
	g.board.move_failed.connect(func(): failed += 1)
	return g


func _reset(g, rows: Array) -> void:
	var b = g.board
	b._empty_grid()
	_fill(b, rows)
	b.chain = 1
	b.last_clear_from_move = false
	b.last_clear_same_move = false
	b._clear_pending()
	b.over = false
	b.running = true
	b.rise_pause = 1e9
	g.game_over = false
	g.choosing_upgrade = false
	g._end_sequence()
	g.score = 0
	clears.clear()
	failed = 0


func _play(g, secs: float) -> void:
	for i in int(round(secs / DT)):
		g.board.step(DT)
		g._update_sequence(DT)


func _run_all() -> void:
	var g = _game()
	# (a) player match, then a block falls between two equal ones -> level 2
	_reset(g, [".0....", "12....", "31....", "010..."])
	check(g.board.try_swap(9, 0), "between: matching swap accepted")
	_play(g, 1.8)
	check(g.seq_level == 2, "between: the natural match advances the sequence to 2 (%d)" % g.seq_level)
	check(clears.size() >= 2 and clears[0][2] and not clears[1][2],
		"between: the first match is the move and the fall is natural (%s)" % str(clears))
	# (b) a block falls at the side of two equal ones -> level 2
	_reset(g, ["..0...", "..21..", "..12..", "0013.."])
	check(g.board.try_swap(9, 2), "side: matching swap accepted")
	_play(g, 1.8)
	check(g.seq_level == 2, "side: the natural match at the side advances to 2 (%d)" % g.seq_level)
	# (c) three matches in a row -> level 3
	_reset(g, [".42...", "411232", "001023"])
	check(g.board.try_swap(11, 2), "three in a row: matching swap accepted")
	_play(g, 2.6)
	check(g.seq_level == 3 and clears.size() == 3,
		"three in a row reach level 3 (%d, %d matches)" % [g.seq_level, clears.size()])
	# (d) sand, metal, ink and chameleon, as the fallen block or as the pair
	var base := [".0....", "12....", "31....", "010..."]
	_reset(g, ["203...", "1131.."])
	g.board.grid[10][1].sp = "ink"
	check(g.board.try_swap(11, 2), "ink fallen: swap accepted")
	_play(g, 1.8)
	check(g.seq_level == 2, "ink fallen: level 2")
	check(clears.size() >= 2 and not clears[1][2], "ink fallen: second clear not from move: %s" % str(clears))
	for sp in ["sand", "metal", "chameleon"]:
		_reset(g, base)
		g.board.grid[8][1].sp = sp
		check(g.board.try_swap(9, 0), "%s fallen: swap accepted" % sp)
		_play(g, 1.8)
		check(g.seq_level == 2, "%s as the fallen block counts (%d)" % [sp, g.seq_level])
	for sp in ["sand", "metal", "chameleon"]:
		_reset(g, [".0....", "12....", "31....", "010..."])
		g.board.grid[11][0].sp = sp
		g.board.grid[11][2].sp = sp
		check(g.board.try_swap(9, 0), "%s pair: swap accepted" % sp)
		_play(g, 1.8)
		check(g.seq_level == 2, "%s as the pair counts (%d)" % [sp, g.seq_level])
	# ink: one ink block and a plain 0 with the middle stone the move clears
	_reset(g, base)
	g.board.grid[11][0].sp = "ink"
	check(g.board.try_swap(9, 0), "ink pair: swap accepted")
	_play(g, 1.8)
	check(g.seq_level == 2, "ink as the pair counts (%d)" % g.seq_level)
	# (e) natural match with no Sequence open -> stays 0
	_reset(g, ["432040", "221113"])
	_play(g, 1.8)
	check(g.seq_level == 0 and clears.size() >= 2,
		"natural match with no sequence open stays 0 (%d, %d matches)" % [g.seq_level, clears.size()])
	# (f) spell clear -> does not advance
	_reset(g, ["001030"])
	check(g.board.try_swap(11, 2), "spell: matching swap accepted")
	_play(g, 0.8)
	check(g.seq_level == 1, "spell: the player match opens sequence 1 (%d)" % g.seq_level)
	var t_before: float = g.seq_timer
	var destroyed: int = g.board.destroy_cells([Vector2i(3, 11), Vector2i(4, 11)], "test", false)
	_play(g, 0.1)
	check(destroyed == 2 and g.seq_level == 1 and g.seq_timer <= t_before,
		"spell: a power clear does not advance the sequence (%d, %.2f s)" % [g.seq_level, g.seq_timer])
	# (g) player swap closing a line with a block still flagged chain -> counts, no move_failed
	_reset(g, ["001030"])
	g.board.grid[11][3].chain = true
	check(g.board.try_swap(11, 2), "chain-flagged line: swap accepted")
	_play(g, 0.8)
	check(failed == 0 and g.seq_level == 1, "chain-flagged line: counts as the move and no failure (%d, %d)" % [g.seq_level, failed])
	check(clears.size() == 1 and clears[0][2], "chain-flagged line: the clear belongs to the move (%s)" % str(clears))
	# (h) unrelated chain in other columns while a failed swap is pending -> move_failed still emitted
	_reset(g, ["111234"])
	g.board.grid[11][0].chain = true
	check(g.board.try_swap(11, 4), "unrelated chain: failed swap accepted")
	_play(g, 0.6)
	check(failed == 1, "unrelated chain: the pending swap still fails once (%d)" % failed)
	check(clears.size() == 1 and not clears[0][2] and g.seq_level == 0,
		"unrelated chain: the other column's chain is not the move, sequence stays 0 (%s)" % str(clears))
	# (i) natural match after the window ran out -> stays 0
	_reset(g, ["001030"])
	check(g.board.try_swap(11, 2), "window: matching swap accepted")
	_play(g, 0.8)
	check(g.seq_level == 1, "window: sequence open before it runs out (%d)" % g.seq_level)
	_play(g, 2.1)
	check(g.seq_level == 0, "window: the sequence ends when the window runs out (%d)" % g.seq_level)
	_fill(g.board, ["432040", "221113"])
	g.board.chain = 1
	g.board.last_clear_from_move = false
	clears.clear()
	_play(g, 1.8)
	check(clears.size() >= 2 and g.seq_level == 0,
		"window: a natural match after the window stays 0 (%d, %d matches)" % [g.seq_level, clears.size()])
	g.queue_free()
	await process_frame


func _run() -> void:
	await process_frame
	await _run_all()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
