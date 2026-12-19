extends SceneTree
## Coin block (creator, 2026-12-19): universal coin that takes one symbol's colour and matches with it, rises in
## the incoming row (from below) about every 15 rows (Nub Purse: 12 / 8 / 5, three copies max), pays 2..15 coins
## when it leaves the board (free run: shop coins; journey: gold coins), survives the run save. Test files only.
## godot --headless --path . -s res://tests/test_coin_block.gd -- --fresh

const TIMEOUT_S := 240.0
const BoardScript = preload("res://scripts/board.gd")
var GameScript: GDScript

var passes := 0
var fails := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	var killer := create_timer(TIMEOUT_S, true, false, true)
	killer.timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _new_game(stage_id := ""):
	var g = GameScript.new("ra", false, {}, stage_id)
	root.add_child(g)
	await _frames(3)
	g.probe_lock = false
	return g


## Rows generated until `rows` incoming rows exist; returns how many carried a coin.
func _count_coins(b, rows: int) -> int:
	var n := 0
	for i in rows:
		b._new_next_row()
		if b.next_coin_col >= 0:
			n += 1
	return n


func _run() -> void:
	await process_frame
	GameScript = load("res://scripts/game_3d.gd")
	var save: Node = root.get_node("Save")
	check(save.run_path == "user://test_run.json", "fresh mode: test save files only")

	# --- board rules -----------------------------------------------------------------------------------------
	var b = BoardScript.new()
	root.add_child(b)
	b.setup(5, 6)
	b.coin_every = 0
	check(_count_coins(b, 600) == 0, "coin_every 0: no coin ever rises")
	for every in [15, 12, 8, 5]:
		b.coin_every = every
		b.coin_gap = -1
		var rows := 6000
		var n := _count_coins(b, rows)
		var avg := float(rows) / float(maxi(1, n))
		check(absf(avg - every) < every * 0.12, "coin_every %d: average gap %.2f rows" % [every, avg])
	# minimum spacing: never two coins in consecutive rows, even at the fastest rate
	b.coin_every = 5
	b.coin_gap = -1
	var last := -100
	var min_gap := 999
	for i in 3000:
		b._new_next_row()
		if b.next_coin_col >= 0:
			min_gap = mini(min_gap, i - last)
			last = i
	check(min_gap >= 2, "fastest rate keeps at least 2 rows between coins (min %d)" % min_gap)

	# the coin enters from below: the incoming row decides it, the shift puts it on the bottom row
	b.coin_every = 15
	b.next_coin_col = 3
	var t_in: int = b.next_row[3]
	b._shift_up()
	var bottom = b.grid[BoardScript.ROWS - 1][3]
	check(bottom != null and bottom.sp == "coin", "the incoming coin enters on the bottom row")
	check(bottom != null and int(bottom.t) == t_in, "the coin keeps the incoming symbol (universal colour)")

	# matches like its colour
	b.setup(9, 6)
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			b.grid[r][c] = null
	var R := BoardScript.ROWS - 1
	b.grid[R][0] = b.new_block(2)
	b.grid[R][1] = b.new_block(2)
	b.grid[R][2] = b.new_block(2)
	b.grid[R][2].sp = "coin"
	b.grid[R][3] = b.new_block(1)
	var mark: Dictionary = b.find_matches()
	check(mark.has(Vector2i(2, R)) and mark.size() == 3, "a coin of symbol 2 completes a line of symbol 2")
	b.grid[R][2] = b.new_block(3)
	b.grid[R][2].sp = "coin"
	check(b.find_matches().is_empty(), "a coin of another symbol does not match")
	check(b._swappable(b.grid[R][2]), "the coin can be swapped like a stone")

	# leaving the board emits coins_cleared with the cell
	var got := []
	b.coins_cleared.connect(func(cells: Array): got.append_array(cells))
	b.grid[R][2] = b.new_block(2)
	b.grid[R][2].sp = "coin"
	for c in 3:
		b.grid[R][c].s = BoardScript.S.CLEAR
		b.grid[R][c].timer = 0.0
	b._update_clears(0.016)
	check(got.size() == 1 and got[0] == Vector2i(2, R), "coins_cleared reports the detonated coin's cell")
	b.queue_free()
	await _frames(2)

	# --- Nub Purse card ----------------------------------------------------------------------------------------
	var data_node: Node = root.get_node("Data")
	check(not data_node.relic("nub_purse").is_empty() and data_node.relic("nub_purse").rarity == "rare", "Nub Purse exists, rare")
	check(TranslationServer.translate("RELIC_NUB_PURSE_NAME") != "RELIC_NUB_PURSE_NAME", "Nub Purse has a name string")
	var g = await _new_game()
	var expect := [15, 12, 8, 5]
	for k in 4:
		g.relics.clear()
		for i in k:
			g.relics.append("nub_purse")
		g._recompute_relic_mods()
		check(g.board.coin_every == expect[k], "%d Nub Purse: 1 coin every %d rows (%d)" % [k, expect[k], g.board.coin_every])
		check(g._relic_usable("nub_purse") == (k < 3), "%d Nub Purse: offered again = %s" % [k, k < 3])

	# --- payout, free run (shop coins) -------------------------------------------------------------------------
	g.relics.clear()
	g._recompute_relic_mods()
	g.demo_reset(11, 4)
	var shop0: int = save.shop_coins
	var gold0: int = save.coins
	var lands := [0]
	g._on_coins_cleared([Vector2i(2, 9)])
	var paid: int = g.run_coins
	check(paid >= GameScript.COIN_MIN and paid <= GameScript.COIN_MAX, "one coin block pays 2..15 (%d)" % paid)
	check(g.coin_fx.ribbons.size() == paid, "one ribbon per coin (%d)" % g.coin_fx.ribbons.size())
	for i in 120:
		await process_frame
		if not g.coin_fx.busy():
			break
	check(g.coin_shown == paid, "the counter climbs to the paid amount as the ribbons land (%d)" % g.coin_shown)
	check(g.coin_lbl.text == str(paid), "the counter label shows it")
	# many blocks: amounts spread over the whole range
	var seen := {}
	for i in 300:
		var before: int = g.run_coins
		g.coin_fx = null           # skip the ribbons for the statistics
		g._on_coins_cleared([Vector2i(0, 9)])
		seen[g.run_coins - before] = true
	check(seen.has(2) and seen.has(15) and seen.size() == 14, "amounts cover 2..15 (%d values)" % seen.size())
	var total: int = g.run_coins
	var base_gold: int = int(floor((g.score / 150.0 + g.phase * 2) * (1.0 + float(g.relic_mods.coin_mult)))) + g.chain_gold + g.tile_gold
	g._finalize_run()
	check(save.shop_coins == shop0 + total, "free run: coins go to the shop purse (+%d)" % (save.shop_coins - shop0))
	check(g.run_gold == base_gold, "free run: the run's gold does not include the shop coins (%d vs %d)" % [g.run_gold, base_gold])
	check(save.coins - gold0 >= base_gold, "free run: the gold coins still get the run's gold")
	g.queue_free()
	await _frames(2)

	# --- run save round trip -----------------------------------------------------------------------------------
	g = await _new_game()
	g.demo_reset(11, 4)
	g.run_coins = 37
	g.board.next_coin_col = 4
	g.board.coin_gap = 6
	var data: Dictionary = GameScript.RunState.serialize(g)
	g.queue_free()
	await _frames(2)
	var g2 = GameScript.new("ra", false, data, "")
	root.add_child(g2)
	await _frames(3)
	check(g2.run_coins == 37 and g2.coin_shown == 37, "resume keeps the run's coins and the counter")
	check(g2.board.next_coin_col == 4 and g2.board.coin_gap == 6, "resume keeps the incoming coin and its gap")
	g2.queue_free()
	await _frames(2)

	# --- journey: coins join the gold --------------------------------------------------------------------------
	var stages: Array = Journey.stages()
	if stages.is_empty():
		check(false, "journey has stages")
	else:
		var gj = await _new_game(String(stages[0].id))
		gj.demo_reset(11, 4)
		gj.coin_fx = null
		var shop1: int = save.shop_coins
		gj._on_coins_cleared([Vector2i(1, 9)])
		var jc: int = gj.run_coins
		gj._finalize_run()
		check(save.shop_coins == shop1, "journey: shop purse untouched")
		check(gj.run_gold >= jc and jc >= GameScript.COIN_MIN, "journey: the run's gold includes the %d coins" % jc)
		gj.queue_free()
		await _frames(2)

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
