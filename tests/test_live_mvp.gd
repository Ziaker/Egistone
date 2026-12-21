extends SceneTree
## Headless unit test for the livestream MVP: LiveBot finds/executes a valid swap and falls back to negative taps;
## LiveGiftSim queues gifts with a cooldown and respects the negative-block cap.
## Run: godot --headless --path . -s res://tests/test_live_mvp.gd

const BoardScript = preload("res://scripts/board.gd")
const LiveBotScript = preload("res://scripts/live/live_bot.gd")
const LiveGiftSimScript = preload("res://scripts/live/live_gift_sim.gd")
const DT := 1.0 / 60.0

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
	create_timer(30.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_live_mvp")
		quit(1))
	_run.call_deferred()


func _make_board() -> Board:
	var b := Board.new()
	b.rng.seed = 7
	b._empty_grid()
	b.rise_speed = 0.0
	b.running = true
	b.over = false
	return b


func _count_sp(b: Board, sp_name: String) -> int:
	var n := 0
	for r in Board.ROWS:
		for c in Board.COLS:
			var blk = b.grid[r][c]
			if blk != null and String(blk.get("sp", "")) == sp_name:
				n += 1
	return n


func _count_negatives(b: Board) -> int:
	var n := 0
	for sp_name in ["scale", "mummy", "sand", "seal"]:
		n += _count_sp(b, sp_name)
	return n


func _run() -> void:
	await process_frame
	_test_bot()
	_test_bot_rules()
	_test_gifts()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)

func _test_bot() -> void:
	var b := _make_board()
	b.grid[11][0] = b.new_block(0)
	b.grid[11][1] = b.new_block(1)
	b.grid[11][2] = b.new_block(0)
	b.grid[11][3] = b.new_block(0)
	check(b.find_matches().is_empty(), "bot board starts without a match")
	var bot := LiveBotScript.new()
	bot.setup(b)
	var actions: Array = []
	bot.bot_action.connect(func(kind: String, detail: String) -> void:
		actions.append([kind, detail]))
	var cleared := [0]
	b.blocks_cleared.connect(func(count: int, _chain: int, _pow: bool, _center: Vector2, _sym: int) -> void:
		cleared[0] += count)

	b.drag_active = true
	check(not bot.step(0.5), "bot does nothing while a drag is active")
	check(actions.is_empty() and b.grid[11][0].t == 0, "no swap happened during the drag")
	b.drag_active = false

	check(bot.step(0.0), "bot acts on a ready board with a valid swap")
	check(actions.size() == 1 and String(actions[0][0]) == "swap", "bot emits bot_action swap")
	check(b.grid[11][0] != null and b.grid[11][1] != null and b.grid[11][0].t == 1 and b.grid[11][1].t == 0,
		"bot executed the productive swap (0,11) <-> (1,11)")
	check(not bot.step(0.1), "bot respects its action interval")

	var t := 0.0
	while t < 1.6:
		b.step(DT)
		t += DT
	check(cleared[0] >= 3, "the bot swap clears the 3-block match (%d)" % cleared[0])
	bot.free()
	b.free()

	var tb := _make_board()
	var seal := tb.new_block(0)
	seal.sp = "seal"
	tb.grid[11][0] = seal
	var bot2 := LiveBotScript.new()
	bot2.setup(tb)
	var acts2: Array = []
	bot2.bot_action.connect(func(kind: String, detail: String) -> void:
		acts2.append([kind, detail]))
	check(bot2.step(0.0), "bot falls back to a negative tap when no swap exists")
	check(acts2.size() == 1 and String(acts2[0][0]) == "tap_seal", "bot taps the seal and emits tap_seal")
	check(int(tb.grid[11][0].get("hits", 0)) == 1, "the seal took one tap")
	bot2.free()
	tb.free()

func _test_gifts() -> void:
	var b := _make_board()
	b.grid[11][0] = b.new_block(0)
	b.grid[11][1] = b.new_block(1)
	b.grid[11][2] = b.new_block(2)
	var sim := LiveGiftSimScript.new()
	sim.setup(b, false)
	var announced: Array = []
	var applied: Array = []
	sim.gift_announced.connect(func(label: String, is_positive: bool, color: Color) -> void:
		announced.append([label, is_positive, color]))
	sim.gift_applied.connect(func(label: String, applied_count: int, is_positive: bool) -> void:
		applied.append([label, applied_count, is_positive]))

	check(sim.enqueue_gift("1"), "enqueue_gift accepts tier key 1")
	check(announced.size() == 1 and bool(announced[0][1]), "gift_announced fires immediately for a positive gift")
	check(applied.is_empty(), "gift waits in the queue until step applies it")
	b.grid[11][0].s = Board.S.SWAP
	sim.step(0.0)
	check(applied.is_empty(), "gift is not applied while the board is settling")
	b.grid[11][0].s = Board.S.IDLE
	sim.step(0.0)
	check(applied.size() == 1 and int(applied[0][1]) == 1 and bool(applied[0][2]),
		"tier 1 applies one positive effect once the board is ready")
	check(_count_sp(b, "radiant") == 1, "tier 1 spawns one radiant block")

	check(sim.enqueue_gift("3") and sim.enqueue_gift("3"), "two tier-3 gifts are queued")
	sim.step(0.0)
	check(applied.size() == 1, "cooldown blocks an immediate second application")
	sim.step(1.4)
	check(applied.size() == 1, "cooldown still blocks just before 1.5 s")
	sim.step(0.1)
	check(applied.size() == 2 and int(applied[1][1]) == 1, "first queued gift applies after the 1.5 s cooldown")
	sim.step(1.5)
	check(applied.size() == 3 and int(applied[2][1]) == 1, "second queued gift applies on the next cooldown window")
	sim.free()
	b.free()

	var nb := _make_board()
	for c in Board.COLS:
		var blk := nb.new_block(c % 5)
		blk.sp = "sand"
		nb.grid[11][c] = blk
	var sim2 := LiveGiftSimScript.new()
	sim2.setup(nb, false)
	var announced2: Array = []
	var applied2: Array = []
	sim2.gift_announced.connect(func(label: String, is_positive: bool, color: Color) -> void:
		announced2.append([label, is_positive, color]))
	sim2.gift_applied.connect(func(label: String, applied_count: int, is_positive: bool) -> void:
		applied2.append([label, applied_count, is_positive]))
	check(_count_negatives(nb) == 6 and sim2.negative_count() == 6, "crafted board starts at the negative cap (6)")
	check(sim2.enqueue_gift("2"), "tier 2 (chaos sand) enqueues at the cap")
	sim2.step(0.0)
	check(applied2.size() == 1 and int(applied2[0][1]) == 0, "negative gift is dropped (0) when the cap is reached")
	check(sim2.negative_count() == 6, "the negative cap is respected (still 6)")
	nb.grid[11][0].sp = ""
	check(sim2.negative_count() == 5, "removing one negative leaves room for one more")
	check(sim2.enqueue_gift("2"), "tier 2 enqueues again below the cap")
	sim2.step(0.0)
	check(applied2.size() == 1, "second negative gift waits for the cooldown")
	sim2.step(1.5)
	check(applied2.size() == 2 and int(applied2[1][1]) == 1, "tier 2 applies one sand block below the cap")
	check(sim2.negative_count() == 6, "negative count returns to the cap (6)")

	check(sim2.enqueue_gift("6"), "tier 6 enqueues")
	check(sim2.enqueue_gift("6"), "tier 6 enqueues a second time")
	check(announced2.size() == 4 and String(announced2[2][0]).contains("Apep") and String(announced2[3][0]).contains("Selo"),
		"tier 6 alternates Apep scales and seal announcements")
	check(not sim2.enqueue_gift("nope"), "unknown tier key is rejected")
	sim2.free()
	nb.free()

func _test_bot_rules() -> void:
	var b := _make_board()
	var rad := b.new_block(0)
	rad.sp = "radiant"
	b.grid[11][0] = rad
	b.grid[11][1] = b.new_block(1)
	b.grid[11][2] = b.new_block(0)
	b.grid[11][3] = b.new_block(0)
	var bot := LiveBotScript.new()
	bot.setup(b)
	var move := bot._best_swap()
	check(not move.is_empty() and int(move.get("r", -1)) == 11 and int(move.get("c", -1)) == 0,
		"bot picks the swap that moves radiant into the match")
	check(is_equal_approx(float(move.get("score", 0.0)), 34.0),
		"positive special moved into the match gets the bonus in _score_match (%s)" % str(move.get("score", 0.0)))
	bot.free()
	b.free()

	var wb := _make_board()
	wb.grid[11][0] = wb.new_block(0)
	wb.grid[11][0].walk = 1
	wb.grid[11][1] = wb.new_block(1)
	wb.grid[11][2] = wb.new_block(0)
	wb.grid[11][3] = wb.new_block(0)
	var bot_w := LiveBotScript.new()
	bot_w.setup(wb)
	check(bot_w._best_swap().is_empty(), "a block with walk=1 is ignored by _best_swap")
	wb.grid[11][0].walk = 0
	wb.grid[11][0].wrap_to = 1
	check(bot_w._best_swap().is_empty(), "a block with wrap_to=1 is ignored by _best_swap")
	bot_w.free()
	wb.free()