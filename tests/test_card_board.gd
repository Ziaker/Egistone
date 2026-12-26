extends SceneTree
## Board side of the new cards. Run: godot --headless --path . -s res://tests/test_card_board.gd

const DT := 1.0 / 60.0
var fails := 0
var passes := 0
var BoardScript
var RunState

func check(cond: bool, msg: String) -> void:
	if cond: passes += 1
	else:
		fails += 1; print("FAIL ", msg)

func make():
	var b = BoardScript.new()
	b.rng.seed = 7; b._empty_grid(); b.rise_speed = 0.0; b.running = true
	return b

func run_for(b, secs: float) -> void:
	var t := 0.0
	while t < secs:
		b.step(DT); t += DT

func _init() -> void:
	BoardScript = load("res://scripts/board.gd"); RunState = load("res://scripts/run_state.gd")
	test_universal_coin()
	test_turn_to_coins()
	test_burst_first()
	test_shield_ready()
	test_revive_rows()
	test_save()
	print("RESULT: %d ok, %d failures" % [passes, fails]); quit(1 if fails > 0 else 0)

func test_universal_coin() -> void:
	var b = make()
	check(b.new_block(0).coin == false, "bloco novo não nasce como moeda")
	b.free()

	b = make()
	var paid: Array = []
	b.coins_cleared.connect(func(cells): paid.append(cells.duplicate()))
	b.grid[11][0] = b.new_block(3)
	b.grid[11][1] = b.new_block(0)
	b.grid[11][1].sp = "wild"
	b.grid[11][1].coin = true
	b.grid[11][2] = b.new_block(3)
	run_for(b, 1.2)
	check(paid.size() == 1, "uma única emissão de coins_cleared")
	check(paid.size() == 1 and paid[0].size() == 1 and paid[0][0] == Vector2i(1, 11), "célula paga é exatamente Vector2i(1, 11)")
	check(b.grid[11][0] == null and b.grid[11][1] == null and b.grid[11][2] == null, "as três células da linha 11 ficaram vazias")
	b.free()

	var b2 = make()
	var paid2: Array = []
	b2.coins_cleared.connect(func(cells): paid2.append(cells.duplicate()))
	b2.grid[11][0] = b2.new_block(3)
	b2.grid[11][1] = b2.new_block(0)
	b2.grid[11][1].sp = "wild"
	b2.grid[11][1].coin = true
	b2.grid[11][2] = b2.new_block(1)
	run_for(b2, 0.5)
	var mid = b2.grid[11][1]
	check(mid != null, "moeda universal do meio continua no tabuleiro")
	check(mid != null and mid.sp == "wild", "sp do meio continua wild")
	check(mid != null and mid.coin == true, "coin do meio continua true")
	check(paid2.is_empty(), "nada foi pago")
	b2.free()

func test_turn_to_coins() -> void:
	var b = make()
	var coined := []
	b.coined.connect(func(cells): coined.append(cells))
	var kinds := [["", 4], ["sand", 1], ["metal", 2], ["mummy", 0], ["scale", 0], ["seal", 0]]
	for i in 6:
		b.grid[11][i] = b.new_block(int(kinds[i][1])); b.grid[11][i].sp = String(kinds[i][0])
	b.grid[11][3].hits = 3; b.drag_active = true; b.drag_cell = Vector2i(0, 11)
	var dice := RandomNumberGenerator.new(); dice.seed = 5
	var out: Array = b.turn_to_coins(6, dice, false)
	b.drag_active = false
	var out2: Array = b.turn_to_coins(6, dice, false)
	check(out.size() == 5 and not out.has(Vector2i(0, 11)), "out has 5 cells and does not contain Vector2i(0, 11)")
	check(coined.size() == 2 and coined[0] == out and out2 == [Vector2i(0, 11)], "coined has 2 entries, first equals out, and out2 == [Vector2i(0, 11)]")
	check(b.grid[11][0].sp == "coin" and b.grid[11][0].t == 4 and b.grid[11][1].sp == "coin" and b.grid[11][1].t == 1 and b.grid[11][2].sp == "coin" and b.grid[11][2].t == 2, "the three coloured blocks are coin with colours 4, 1, 2")
	check(b.grid[11][3].sp == "wild" and bool(b.grid[11][3].coin) and b.grid[11][3].hits == 0 and b.grid[11][3].t >= 0 and b.grid[11][3].t < b.types, "uncoloured become universal coins, state reset")
	b.free()
	var v = make()
	v.grid[11][0] = v.new_block(4); v.grid[11][1] = v.new_block(1); v.grid[11][1].sp = "scale"
	var only: Array = v.turn_to_coins(5, dice, true)
	check(only == [Vector2i(1, 11)] and v.grid[11][0].sp == "" and v.grid[11][1].sp == "wild" and bool(v.grid[11][1].coin), "only_negative turns only negative blocks")
	v.free()

func test_burst_first() -> void:
	var b = make()
	var burst := []
	b.first_burst.connect(func(cell): burst.append(cell))
	b.burst_first = true
	for c in 3: b.grid[11][c] = b.new_block(0)
	b.grid[10][0] = b.new_block(0); b.grid[10][1] = b.new_block(1)
	run_for(b, 1.2)
	check(burst.size() == 1 and not b.burst_first, "first_burst emits a cell and clears the flag")
	check(b.grid[11][0] == null and b.grid[10][0] == null and b.grid[11][1] != null and b.grid[11][1].t == 1, "burst detonates the matched colour only")
	b.free()

func test_shield_ready() -> void:
	var b = make()
	var used := []
	var rocks := []
	b.shield_used.connect(func(cell): used.append(cell))
	b.rock_hit.connect(func(cell, hits, broken): rocks.append([hits, broken]))
	var ok_all := true
	for rec in [["scale", "tap_rock", b.ROCK_HITS], ["mummy", "tap_mummy", b.mummy_hits], ["seal", "tap_seal", b.SEAL_HITS]]:
		b.grid[11][2] = b.new_block(1); b.grid[11][2].sp = String(rec[0]); b.grid[11][2].hits = 2
		b.shield_ready = true
		if not b.call(rec[1], Vector2i(2, 11)) or b.grid[11][2] != null or b.shield_ready or used != [Vector2i(2, 11)]: ok_all = false
		used.clear()
	check(ok_all and rocks == [[b.ROCK_HITS, true]], "shield breaks rock, mummy and seal at once with the last-tap signals")
	b.shield_ready = true
	check(not b.tap_seal(Vector2i(0, 11)) and b.shield_ready, "refused tap does not spend the shield")
	b.free()

func test_revive_rows() -> void:
	for rec in [[2, 8, false], [4, 10, true]]:
		var b = make()
		for r in range(6, b.ROWS): b.grid[r][0] = b.new_block(r % b.types)
		if bool(rec[2]): b.revive()
		else: b.revive_rows(int(rec[0]))
		run_for(b, 1.2)
		check(b.grid[6][0] == null and b.grid[int(rec[1]) - 1][0] == null and b.grid[int(rec[1])][0] != null, "clears %d rows" % int(rec[0]))
		b.free()

func test_save() -> void:
	var b = make()
	b.grid[11][0] = b.new_block(2); b.grid[11][0].sp = "wild"; b.grid[11][0].coin = true
	var back: Dictionary = RunState._block_from_dict(b, JSON.parse_string(JSON.stringify(RunState._block_to_dict(b.grid[11][0]))))
	var old: Dictionary = RunState._block_from_dict(b, {"t": 2, "sp": "wild"})
	check(bool(back.get("coin", false)) and not bool(old.get("coin", true)), "coin flag round-trips; old save reads false")
	b.burst_first = true; b.shield_ready = true
	var b2 = make()
	RunState.restore_board_flags(b2, RunState.board_flags(b))
	var ok: bool = b2.burst_first and b2.shield_ready
	RunState.restore_board_flags(b2, {})
	check(ok and not b2.burst_first and not b2.shield_ready, "board flags restore; old save reads flags false")
	b.free(); b2.free()
