extends "res://tests/test_modifiers.gd"
## What the player sees of a block that a daily modifier changes (scripts/fx/modifier_fx.gd): the warning without motion, the new
## face during the turn, and a turn that a line interrupts.


func _run() -> void:
	await process_frame
	Mods = load("res://scripts/modes/modifiers.gd")
	RunState = load("res://scripts/run_state.gd")
	root.get_node("Settings").values["reduce_motion"] = "off"
	_test_same_stone()
	_test_taken()
	_test_sand_shape()
	_test_still()
	print("RESULT modifier look: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


## Gold, sand and the wildcard use the stone of the plain block: their look has to come in the turn, not after it.
func _test_same_stone() -> void:
	var g = _game([15], 5)
	_fill(g.board, STABLE)
	_go(g, 0.1)
	var b = g.board.grid[8][3]
	var was: Dictionary = b.duplicate()
	b.sp = "wild"
	g.modifiers.fx.turn(b, was)
	var seen := []
	for i in 40:
		_go(g, DT)
		if g.modifiers.fx.turns.has(int(b.uid)):
			var T: Dictionary = g.modifiers.fx.turns[int(b.uid)]
			if not T.shown in seen:
				seen.append(T.shown)
	check(seen == ["old", "new"], "a plain block shows its wildcard face before it lands (%s)" % str(seen))
	g.free()


## A changed block that closes a line at once: the turn is hurried, never skipped, and ends before the block breaks.
func _test_taken() -> void:
	var g = _game([4], 5)
	_fill(g.board, STABLE)
	_go(g, 0.1)
	var b = g.board.grid[8][3]
	var was: Dictionary = b.duplicate()
	b.sp = "wild"
	g.modifiers.fx.turn(b, was)
	_go(g, DT)
	g.board._mark_clear([Vector2i(3, 8)], int(b.t), 1, "match")
	var shown := false
	var landed := -1.0
	for i in 40:
		if b.s != g.board.S.CLEAR or float(b.timer) <= 0.0:
			break
		_go(g, DT)
		if g.modifiers.fx.turns.has(int(b.uid)):
			shown = shown or g.modifiers.fx.turns[int(b.uid)].shown == "new"
		elif landed < 0.0:
			landed = float(b.timer)
	check(shown, "a block taken by a line in its turn still shows what it became")
	check(landed > 0.10, "and stands still before it breaks (%.2f s)" % landed)
	g.free()


## Sand over a block with a shape of its own makes the turn; over a plain one the veil falls.
func _test_sand_shape() -> void:
	var g = _game([12], 5)
	_fill(g.board, STABLE)
	g.board.grid[8][1].sp = "coin"
	_go(g, 0.1)
	for c in 2:
		g.modifiers._change(Vector2i(c, 8), g.board.grid[8][c], "sand", int(g.board.grid[8][c].t))
	var fx = g.modifiers.fx
	var plain := int(g.board.grid[8][0].uid)
	var coin := int(g.board.grid[8][1].uid)
	check(fx.veil.has(plain) and not fx.turns.has(plain), "sand falls over the face of a plain block")
	check(fx.turns.has(coin) and not fx.veil.has(coin), "a coin turns into the sand block")
	g.free()


func _test_still() -> void:
	root.get_node("Settings").values["reduce_motion"] = "on"
	var g = _game([3, 5], 99)
	_fill(g.board, STABLE)
	g.board.grid[8][2].sp = "scale"
	_go(g, 0.1)
	var fx = g.modifiers.fx
	for c in [2, 3]:
		fx.heating[int(g.board.grid[8][c].uid)] = 1.0
	var rock: Array = fx.pose({"phase": 0.0}, g.board.grid[8][2], DT)
	var plain: Array = fx.pose({"phase": 0.0}, g.board.grid[8][3], DT)
	check(rock[4] > 0.5 and rock[1] == 0.0, "reduced motion: bare stone brightens instead of trembling")
	check(plain[4] == 0.0 and plain[3] > 0.9, "reduced motion: a symbol goes on filling with light")
	var held: Array = g.spells.order.duplicate()
	g.phase = 2
	_go(g, 0.04)
	check(fx.flipping() and g.spells.order == held, "reduced motion: the spell cards fade before they change")
	_flip_done(g)
	check(g.spells.order != held and g.hudb_left_cards.all(func(card): return card.modulate.a == 1.0 and card.scale.x == 1.0), "and come back whole with the new spells")
	g.free()
	root.get_node("Settings").values["reduce_motion"] = "off"
