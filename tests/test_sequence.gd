extends SceneTree
## Sequence mechanic (scripts/board.gd + scripts/game_3d.gd), creator 2026-12-16: a match made by the player's move
## opens a 2 s window; the next match in it, natural cascades included, doubles the points (x2, x4, ...); the sequence
## ends when the window runs out or when a move makes no match. Run:
## godot --headless --path . -s res://tests/test_sequence.gd -- --fresh

var fails := 0
var passes := 0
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
	game = load("res://scripts/game_3d.gd").new("ra")
	root.add_child(game)
	_run.call_deferred()


func _place(r: int, c: int, t: int) -> void:
	game.board.grid[r][c] = game.board.new_block(t)


## Fixed board with three independent matching swaps: (11,0), then (11,1), then (10,4).
func _stage() -> void:
	var b = game.board
	b._empty_grid()
	_place(9, 0, 0); _place(10, 0, 0); _place(11, 0, 1); _place(11, 1, 0)
	_place(9, 2, 1); _place(10, 2, 1); _place(11, 2, 2)
	_place(9, 5, 3); _place(11, 5, 3); _place(10, 4, 3); _place(10, 5, 4)
	_place(11, 3, 2); _place(11, 4, 3)
	b.rise_pause = 1e9


func _run() -> void:
	await _wait(0.6)
	game.demo_reset(11, 8)
	var b = game.board
	await _wait(0.2)

	# --- consecutive matching moves multiply the points: x1, x2, x4 ---
	_stage()
	var s0: int = game.score
	check(b.try_swap(11, 0), "first swap accepted")
	await _wait(0.15)
	check(game.seq_level == 1, "first matching move opens sequence level 1 (%d)" % game.seq_level)
	check(game.seq_timer > 1.5 and game.seq_widget.visible, "2 s timeline runs and the HUD widget is visible (%.2f s)" % game.seq_timer)
	check(game.score - s0 == 30, "first trio scores base 30 (%d)" % (game.score - s0))
	check(game.sfx_last.has("note_00"), "first match plays the base stone note_00")
	var n00_before: float = float(game.sfx_last.get("note_00", -1.0))
	var s1: int = game.score
	check(b.try_swap(11, 1), "second swap accepted")
	await _wait(0.15)
	check(game.seq_level == 2, "second matching move in the window reaches level 2 (%d)" % game.seq_level)
	check(game.score - s1 == 60, "second trio doubles to 60 (%d)" % (game.score - s1))
	check(game.sfx_last.has("note_02") and is_equal_approx(float(game.sfx_last.get("note_00", -1.0)), n00_before),
		"sequence match 2 climbs the ladder to note_02 instead of repeating note_00")
	check(game.seq_timer > 1.7, "window resets to 2 s after the second match (%.2f s)" % game.seq_timer)
	var s2: int = game.score
	var n02_before: float = float(game.sfx_last.get("note_02", -1.0))
	check(b.try_swap(10, 4), "third swap accepted")
	await _wait(0.15)
	check(game.seq_level == 3, "third matching move reaches level 3 (%d)" % game.seq_level)
	check(game.score - s2 == 120, "third trio doubles again to 120 (%d)" % (game.score - s2))
	check(game.sfx_last.has("note_04") and float(game.sfx_last.get("note_02", -1.0)) <= n02_before + 0.001,
		"sequence match 3 climbs to note_04 (no repeated note_02)")

	# --- a move without a match ends the sequence right away ---
	var s3: int = game.score
	check(b.try_swap(11, 3), "non-matching swap accepted")
	await _wait(0.2)
	check(game.seq_level == 0, "move without a match ends the sequence")
	check(game.score == s3, "move without a match scores nothing")
	check(game.seq_timer == 0.0, "sequence timer cleared when the move fails")
	await _wait(0.6)
	check(not game.seq_widget.visible, "and the reflection fades out")

	# --- the 2 s window: alive before it ends, gone after it ---
	_stage()
	check(b.try_swap(11, 0), "restart swap accepted")
	await _wait(0.2)
	check(game.seq_level == 1 and game.seq_widget.visible, "new sequence starts at level 1")
	var s4: int = game.score
	await _wait(1.2)
	check(game.seq_level == 1 and game.seq_timer > 0.3, "sequence still alive before 2 s (%.2f s left)" % game.seq_timer)
	await _wait(1.1)
	check(game.seq_level == 0, "sequence ends when the 2 s window runs out (level %d)" % game.seq_level)
	await _wait(0.6)
	check(not game.seq_widget.visible, "and the reflection fades out with it")
	check(game.score == s4, "expiring scores nothing")

	# --- the reflection: x N over the pile, or beside the portrait when the river is full ---
	var data = root.get_node("Data")
	for rows in [4, 7, 10]:
		game.demo_reset(12, rows)
		b = game.board
		b.rise_pause = 1e9
		b.running = false
		await _wait(0.9)
		for lv in [1, 5, 12, 30]:
			game.seq_level = lv
			game.seq_timer = game._seq_window()
			await _wait(0.1)
			check(game.seq_widget.visible and game.seq_widget.word.text == "×%d" % data.seq_mult(lv), "level %d: reflection writes ×%d" % [lv, data.seq_mult(lv)])
			check(game.seq_widget.word.size.x <= game.seq_widget.AREA.x, "×%d fits the river" % data.seq_mult(lv))
		await _wait(0.6)
		var w: Control = game.seq_widget
		var off: bool = b.row_occupied(0) or b.row_occupied(1)
		if off:
			game.seq_timer = game._seq_window()
			await _wait(1.2)
		check(w.beside == off, "%d rows: beside is %s" % [rows, w.beside])
		if off:
			check(w.get_parent() == game.hud, "%d rows: the word is in the HUD" % rows)
			var mid: Vector2 = w.position + w.AREA * 0.5 * w.scale.x
			check(mid.distance_to(w.BESIDE + Vector2(0, game.BOARD_POS.y)) <= 3.0, "%d rows: the word sits beside the portrait (%.0f, %.0f)" % [rows, mid.x, mid.y])
			check(absf(w.scale.x - w.BESIDE_SCALE) <= 0.01, "%d rows: the word beside the portrait is small (%.2f)" % [rows, w.scale.x])
		else:
			var top := 2000.0
			for uid in game.pieces:
				var P = game.pieces[uid]
				if P.mi.visible:
					top = minf(top, b.position.y - P.mi.global_position.y * 80.0 - 40.0)
			var glyph_foot: float = w.position.y + w.scale.y * 256.0
			check(glyph_foot <= top + 2.0, "%d rows: the word ends over the pile (%.0f, pile %.0f)" % [rows, glyph_foot, top])
			check(w.position.y > 180.0, "%d rows: and under the portrait (%.0f)" % [rows, w.position.y])
			check(w.get_parent() == w.river, "%d rows: the word stays on the river" % rows)
	game.demo_reset(12, 10)
	b = game.board
	b.rise_pause = 1e9
	b.running = false
	await _wait(0.9)
	game.seq_level = 2
	game.seq_timer = game._seq_window()
	await _wait(1.2)
	game.demo_reset(12, 4)
	b = game.board
	b.rise_pause = 1e9
	b.running = false
	game.seq_level = 2
	game.seq_timer = game._seq_window()
	await _wait(0.9)
	check(not game.seq_widget.beside, "back to a low pile: the word leaves the portrait")
	check(game.seq_widget.get_parent() == game.seq_widget.river, "back to a low pile: the word returns to the river")
	# stones that drop in from the sky pass in front of the word, they do not push it
	game.demo_reset(12, 4)
	b = game.board
	b.rise_pause = 1e9
	b.running = false
	game.seq_level = 2
	game.seq_timer = game._seq_window()
	await _wait(0.9)
	var rest_y: float = game.seq_widget.position.y
	for c in 6:
		if b.grid[8][c] == null:
			_place(8, c, 0)
		b.grid[8][c].fy = -560.0
	await _wait(0.6)
	check(is_equal_approx(game.seq_widget.scale.x, 1.0) and absf(game.seq_widget.position.y - rest_y) < 1.0, "falling stones do not push the reflection (%.0f, %.0f)" % [rest_y, game.seq_widget.position.y])
	# "reduce motion": the light still goes back with the time, nothing sways, swells or beats
	var settings = root.get_node("Settings")
	var kept = settings.get_value("reduce_motion")
	settings.set_value("reduce_motion", "on")
	var still_t: float = game.seq_widget.t
	game.seq_level = 3
	game.seq_timer = game._seq_window()
	await _wait(0.1)
	check(game.seq_widget.word.text == "×4" and game.seq_widget.pop == 0.0 and game.seq_widget.t == still_t, "reduce motion: the reflection does not move")
	game.seq_timer = 0.5 * game._seq_window()
	await _wait(0.1)
	check(absf(game.seq_widget.frac - game._seq_fraction()) < 0.05, "reduce motion: and still shows the time left")
	settings.set_value("reduce_motion", kept)
	game.game_over = true
	await _wait(0.6)
	check(not game.seq_widget.visible, "the end of the run puts the reflection out")
	game.game_over = false
	game._end_sequence()

	# --- powers never advance the sequence; natural cascades count while it is open ---
	game.demo_reset(11, 8)
	b = game.board
	await _wait(0.2)
	_stage()
	b.try_swap(11, 0)
	await _wait(0.2)
	check(game.seq_level == 1, "sequence active before the power")
	var lvl0: int = game.seq_level
	var t0: float = game.seq_timer
	var s5: int = game.score
	var cleared: int = b.destroy_cells([Vector2i(2, 11), Vector2i(3, 11), Vector2i(4, 11), Vector2i(5, 11)], "test", false)
	await _wait(0.15)
	check(cleared == 4 and game.seq_level == lvl0, "spell clear does not change the sequence level (%d)" % game.seq_level)
	check(game.seq_timer <= t0 + 0.01 and game.seq_timer > 0.0, "spell clear does not reset the timeline (%.2f s)" % game.seq_timer)
	var power_raw := float(cleared * 10)
	if cleared > 3:
		power_raw += float((cleared - 3) * 30)
	var power_pts: int = int(round(power_raw * root.get_node("Data").UNIT_DESTROY_SCORE_MULT))
	check(game.score - s5 == power_pts, "spell clear scores the normal power points (%d vs %d)" % [game.score - s5, power_pts])
	# A chain (cascade) clear while a sequence is open counts as the next match: level 3, its multiplier, window reset.
	game.seq_level = 2
	game.seq_timer = 1.5
	b.last_clear_from_move = false
	b.last_clear_same_move = false
	var n04_saved: float = float(game.sfx_last.get("note_04", -1.0))
	var s6: int = game.score
	game._on_cleared(3, 2, false, Vector2(300, 600), 0)
	await _wait(0.15)
	check(game.score - s6 == 230 * root.get_node("Data").seq_mult(3), "chain clear takes the sequence multiplier (%d)" % (game.score - s6))
	check(float(game.sfx_last.get("note_04", -1.0)) > n04_saved, "chain clear on sequence 3 climbs to note_04")
	check(game.seq_level == 3, "chain clear advances the sequence (%d)" % game.seq_level)
	check(game.seq_timer > 1.7, "chain clear resets the timeline (%.2f s)" % game.seq_timer)

	await _test_clepsydra()

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _set_clepsydra_copies(n: int) -> void:
	game.relics.clear()
	for i in n:
		game.relics.append("clepsydra")
	game._recompute_relic_mods()


## Clepsydra relic (creator 2026-12-16): +1 s to the Sequence window per copy, 2 s -> 3 -> 4 -> 5 s,
## and no longer offered once the run reaches 5 s (3 copies).
func _test_clepsydra() -> void:
	var data = root.get_node("Data")
	var save = root.get_node("Save")
	var cd: Dictionary = data.relic("clepsydra")
	check(not cd.is_empty() and cd.rarity == "common" and data.RARITY_WEIGHTS.has(cd.rarity),
		"clepsydra relic exists with a valid rarity")
	check(bool(cd.get("stack", false)) and is_equal_approx(float(cd.get("mods", {}).get("seq_bonus", 0.0)), 1.0),
		"clepsydra stacks +1 s of Sequence window per copy")
	check("clepsydra" in data.STARTING_RELICS and "clepsydra" in save.unlocked, "clepsydra is unlocked from the start")
	check(data.relic_name("clepsydra") != "RELIC_CLEPSYDRA_NAME" and data.relic_desc("clepsydra") != "RELIC_CLEPSYDRA_DESC",
		"clepsydra has localized name and description")

	# Effective window for 0..4 copies: 2, 3, 4, 5 and clamped at 5 s.
	var windows := [2.0, 3.0, 4.0, 5.0]
	for n in 4:
		_set_clepsydra_copies(n)
		check(is_equal_approx(game._seq_window(), windows[n]),
			"%d clepsydra copies -> %.0f s Sequence window (%.2f s)" % [n, windows[n], game._seq_window()])
	_set_clepsydra_copies(4)
	check(game._seq_window() <= data.SEQ_WINDOW_MAX and is_equal_approx(game._seq_window(), 5.0),
		"Sequence window never passes 5 s even with 4 copies (%.2f s)" % game._seq_window())

	# A player clear resets the timeline to the effective window and the timer drains until it ends.
	game.demo_reset(11, 8)
	await _wait(0.15)
	for n in [1, 2, 3]:
		_set_clepsydra_copies(n)
		game._end_sequence()
		game.score = 0
		game.board.last_clear_from_move = true
		game._on_cleared(3, 1, false, Vector2(300, 600), 0)
		var expected := 2.0 + float(n)
		check(game.seq_level == 1 and is_equal_approx(game.seq_timer, expected),
			"player clear with %d clepsydra cop%s starts a %.0f s window (%.2f s)" % [n, "y" if n == 1 else "ies", expected, game.seq_timer])
		game._update_sequence(expected - 0.1)
		check(game.seq_level == 1 and game.seq_timer > 0.0,
			"%.0f s window still alive just before it runs out (%.2f s left)" % [expected, game.seq_timer])
		game._update_sequence(0.2)
		check(game.seq_level == 0 and game.seq_timer == 0.0,
			"%.0f s window ends when it runs out" % expected)

	# HUD bar fraction uses the effective window as its denominator (3, 4 and 5 s).
	for n in [1, 2, 3]:
		_set_clepsydra_copies(n)
		var window := 2.0 + float(n)
		game.seq_level = 1
		game.seq_timer = window
		check(is_equal_approx(game._seq_fraction(), 1.0), "bar starts full on the %.0f s window" % window)
		game.seq_timer = window * 0.5
		check(is_equal_approx(game._seq_fraction(), 0.5), "half of the %.0f s window fills half the bar" % window)
		game.seq_timer = 0.0
		check(game._seq_fraction() == 0.0, "empty timer empties the bar on the %.0f s window" % window)
	game._end_sequence()

	# Offers: available at 0 and 2 copies, gone at 3 copies even while still in Save.unlocked.
	if not ("clepsydra" in save.unlocked):
		save.unlocked.append("clepsydra")
	game.phase = 1
	_set_clepsydra_copies(0)
	game.rng_relics.seed = 20261216
	var seen_zero := false
	for i in 40:
		if "clepsydra" in game._roll_relic_offer():
			seen_zero = true
			break
	check(seen_zero, "clepsydra can be offered with 0 copies")
	_set_clepsydra_copies(2)
	check(game._relic_usable("clepsydra"), "clepsydra is still usable with 2 copies (next copy reaches 5 s)")
	game.rng_relics.seed = 20261216
	var seen_two := false
	for i in 40:
		if "clepsydra" in game._roll_relic_offer():
			seen_two = true
			break
	check(seen_two, "clepsydra can still be offered with 2 copies")
	_set_clepsydra_copies(3)
	check(not game._relic_usable("clepsydra"), "clepsydra is unusable once the run holds 3 copies (5 s cap)")
	game.rng_relics.seed = 20261216
	var seen_three := false
	for i in 200:
		if "clepsydra" in game._roll_relic_offer():
			seen_three = true
			break
	check(not seen_three, "clepsydra never appears in offers with 3 copies, even while in Save.unlocked")
	_set_clepsydra_copies(0)
