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
	create_timer(180.0, true, false, true).timeout.connect(func() -> void:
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


func _advance_board(b: Board, seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		b.step(DT)
		t += DT


func _state_key(b: Board) -> String:
	var s := ""
	for c in Board.COLS:
		s += "|"
		for r in range(Board.ROWS - 1, -1, -1):
			var blk = b.grid[r][c]
			if blk != null:
				s += "%d:%s," % [int(blk.t), String(blk.get("sp", ""))]
	return s


func _same_grid_refs(b: Board, before: Array) -> bool:
	for r in Board.ROWS:
		for c in Board.COLS:
			var x = b.grid[r][c]
			var y = before[r][c]
			if x == null or y == null:
				if x != null or y != null:
					return false
			elif not is_same(x, y):
				return false
	return true


func _plain_grid(b: Board) -> Array:
	var g: Array = []
	for r in Board.ROWS:
		var row: Array = []
		for c in Board.COLS:
			var blk = b.grid[r][c]
			row.append(null if blk == null else int(blk.t))
		g.append(row)
	return g


func _plain_copy(g: Array) -> Array:
	var out: Array = []
	for r in Board.ROWS:
		out.append(g[r].duplicate())
	return out


func _plain_settle(g: Array) -> void:
	for c in Board.COLS:
		var write: int = Board.ROWS - 1
		for r in range(Board.ROWS - 1, -1, -1):
			var v = g[r][c]
			if v == null:
				continue
			if write != r:
				g[write][c] = v
				g[r][c] = null
			write -= 1


func _plain_match(g: Array) -> bool:
	for r in Board.ROWS:
		for c in range(Board.COLS - 2):
			var a = g[r][c]
			if a == null:
				continue
			if g[r][c + 1] != null and g[r][c + 2] != null and int(g[r][c + 1]) == int(a) and int(g[r][c + 2]) == int(a):
				return true
	for c in Board.COLS:
		for r in range(Board.ROWS - 2):
			var a = g[r][c]
			if a == null:
				continue
			if g[r + 1][c] != null and g[r + 2][c] != null and int(g[r + 1][c]) == int(a) and int(g[r + 2][c]) == int(a):
				return true
	return false


func _test_search_limit(g: Array, left: int) -> bool:
	if left <= 0:
		return false
	for r in Board.ROWS:
		for c in range(Board.COLS - 1):
			var a = g[r][c]
			var b = g[r][c + 1]
			if a == null and b == null:
				continue
			if a != null and b != null and int(a) == int(b):
				continue
			var next := _plain_copy(g)
			next[r][c] = b
			next[r][c + 1] = a
			_plain_settle(next)
			if _plain_match(next):
				return true
			if left > 1 and _test_search_limit(next, left - 1):
				return true
	return false


func _test_reachable_in(g: Array, max_swaps: int) -> bool:
	for d in range(1, max_swaps + 1):
		if _test_search_limit(g, d):
			return true
	return false


func _bot_track_run(b: Board, steps: int) -> Dictionary:
	var bot := LiveBotScript.new()
	bot.setup(b)
	var acts: Array = []
	bot.bot_action.connect(func(kind: String, detail: String) -> void:
		acts.append([kind, detail]))
	var cleared := [0]
	b.blocks_cleared.connect(func(count: int, _chain: int, _pow: bool, _center: Vector2, _sym: int) -> void:
		cleared[0] += count)
	var seen := {}
	var arm_epoch := true
	var last_swap := ""
	var last_pre_key := ""
	var repeated_swap := false
	var repeated_position := false
	var waiting := false
	var matched := false
	var step_ms: Array = []
	var swaps := 0
	var max_search_slices := 0
	var over_search_slices := false
	var checked_while_searching := false
	var both_in_step := false
	var search_hash := -1
	var search_slices := 0
	var search_open := false
	for i in steps:
		var before_cleared: int = int(cleared[0])
		_advance_board(b, 0.3)
		if cleared[0] != before_cleared:
			matched = true
			seen.clear()
			arm_epoch = true
		if arm_epoch and bot._board_ready():
			seen[_state_key(b)] = true
			arm_epoch = false
		var before_acts := acts.size()
		var pre_key := _state_key(b)
		var checks_before: int = int(bot._checks_run)
		var slices_before: int = int(bot._slices_run)
		var search_before: bool = bool(bot._search_active)
		var root_before: int = int(bot._search_root_hash)
		var pos_before: int = bot._position_hash(b.grid)
		var t0 := Time.get_ticks_usec()
		var moved := bot.step(1.0)
		var call_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		step_ms.append(call_ms)
		var checks_delta: int = int(bot._checks_run) - checks_before
		var slices_delta: int = int(bot._slices_run) - slices_before
		if checks_delta > 0 and slices_delta > 0:
			both_in_step = true
		if search_before and root_before == pos_before and checks_delta > 0:
			checked_while_searching = true
		if slices_delta > 0:
			if not search_open or root_before != search_hash:
				search_hash = root_before
				search_slices = 0
				search_open = true
			search_slices += slices_delta
			max_search_slices = maxi(max_search_slices, search_slices)
			if search_slices > LiveBotScript.SEARCH_MAX_SLICES:
				over_search_slices = true
		if not bot._search_active:
			search_open = false
		if acts.size() > before_acts and String(acts[-1][0]) == "swap":
			swaps += 1
			var pair := String(acts[-1][1])
			var post_key := _state_key(b)
			if pair == last_swap and post_key == last_pre_key:
				repeated_swap = true
			last_swap = pair
			last_pre_key = pre_key
			if seen.has(post_key):
				repeated_position = true
			seen[post_key] = true
		elif not moved and bot._board_ready() and bot._cooldown <= 0.0 and bot._plan.is_empty() and not bot._search_active:
			waiting = true
	var res: Dictionary = {"matched": matched, "repeated_swap": repeated_swap, "repeated_position": repeated_position,
		"waiting": waiting, "step_ms": step_ms, "plans": bot._plans_found, "swaps": swaps,
		"max_search_slices": max_search_slices, "over_search_slices": over_search_slices,
		"checked_while_searching": checked_while_searching, "both_in_step": both_in_step}
	bot.free()
	return res


func _run() -> void:
	await process_frame
	_test_bot()
	_test_bot_rules()
	_test_fallback()
	_test_plan_two_swaps()
	_test_plan_three_swaps()
	_test_fallback_memory()
	_test_plan_search_keeps_grid()
	_test_plan_search_time()
	_test_live_defect_board()
	_test_live_random_boards()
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

func _test_live_defect_board() -> void:
	var b := _make_board()
	b.grid[8][3] = b.new_block(4)
	b.grid[9][0] = b.new_block(2)
	b.grid[9][3] = b.new_block(0)
	b.grid[9][5] = b.new_block(0)
	b.grid[10][0] = b.new_block(1)
	b.grid[10][3] = b.new_block(1)
	b.grid[10][4] = b.new_block(3)
	b.grid[10][5] = b.new_block(4)
	b.grid[11][0] = b.new_block(1)
	b.grid[11][1] = b.new_block(3)
	b.grid[11][3] = b.new_block(0)
	b.grid[11][4] = b.new_block(0)
	b.grid[11][5] = b.new_block(1)
	check(b.find_matches().is_empty(), "the captured defect board starts without a match")
	var reachable := _test_reachable_in(_plain_grid(b), 3)
	check(reachable, "the test search finds a match reachable in three swaps on the captured board")
	var res: Dictionary = _bot_track_run(b, LiveBotScript.SEARCH_MAX_SLICES + 20)
	check(int(res["swaps"]) > 0, "the bot moves on the captured defect board")
	check(not bool(res["repeated_swap"]), "the captured board never undoes its previous swap")
	check(not bool(res["repeated_position"]), "the captured board never repeats a position between two matches")
	if reachable:
		check(bool(res["matched"]), "a match happens on the captured board because three swaps can reach one")
	b.free()


func _test_live_random_boards() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261226
	var needed_plan := 0
	var ended_waiting := 0
	var all_step_ms: Array = []
	var repeated_position := false
	var repeated_swap := false
	var max_search_slices := 0
	var over_search_slices := false
	var checked_while_searching := false
	var both_in_step := false
	var boards := 0
	while boards < 30:
		var b := _make_board()
		for c in Board.COLS:
			var h := rng.randi_range(2, 7)
			for k in h:
				var r: int = Board.ROWS - 1 - k
				b.grid[r][c] = b.new_block(rng.randi_range(0, 4))
		if not b.find_matches().is_empty():
			b.free()
			continue
		boards += 1
		var res: Dictionary = _bot_track_run(b, 20)
		if int(res["plans"]) > 0:
			needed_plan += 1
		if bool(res["waiting"]):
			ended_waiting += 1
		if bool(res["repeated_position"]):
			repeated_position = true
		if bool(res["repeated_swap"]):
			repeated_swap = true
		if bool(res["over_search_slices"]):
			over_search_slices = true
		if bool(res["checked_while_searching"]):
			checked_while_searching = true
		if bool(res["both_in_step"]):
			both_in_step = true
		max_search_slices = maxi(max_search_slices, int(res["max_search_slices"]))
		all_step_ms.append_array(res["step_ms"])
		b.free()
	all_step_ms.sort()
	var p99_ms := 0.0
	var worst_ms := 0.0
	if not all_step_ms.is_empty():
		worst_ms = float(all_step_ms[-1])
		var p99_index: int = clampi(int(ceil(float(all_step_ms.size()) * 0.99)) - 1, 0, all_step_ms.size() - 1)
		p99_ms = float(all_step_ms[p99_index])
	check(not repeated_position, "no position repeats between two matches in any of the 30 random boards")
	check(not repeated_swap, "none of the 30 random boards undoes its previous swap")
	check(not over_search_slices and max_search_slices <= LiveBotScript.SEARCH_MAX_SLICES,
		"no search on any of the 30 boards uses more than SEARCH_MAX_SLICES calls (max %d)" % max_search_slices)
	check(not checked_while_searching, "an active search never runs _best_swap again on an unchanged board across the 30 boards")
	check(not both_in_step, "no step runs both _best_swap and a search slice on any of the 30 boards")
	print("random boards: %d needed a plan, %d ended waiting, p99 step %.2f ms, worst step %.2f ms" % [needed_plan, ended_waiting, p99_ms, worst_ms])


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
	check(announced2.size() == 4 and String(announced2[2][0]).contains("Pedra") and String(announced2[3][0]).contains("Selo"),
		"tier 6 alternates stones and seal announcements")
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

func _test_fallback() -> void:
	var b := _make_board()
	b.grid[11][0] = b.new_block(1)
	b.grid[11][1] = b.new_block(0)
	b.grid[11][2] = b.new_block(2)
	b.grid[11][3] = b.new_block(0)
	b.grid[11][4] = b.new_block(3)
	b.grid[11][5] = b.new_block(4)
	check(b.find_matches().is_empty(), "fallback board starts without a match")
	var bot := LiveBotScript.new()
	bot.setup(b)
	var acts: Array = []
	bot.bot_action.connect(func(kind: String, detail: String) -> void:
		acts.append([kind, detail]))
	check(bot._best_swap().is_empty(), "no match swap on the fallback board")
	check(bot._pick_negative_tap().is_empty(), "no negative to tap on the fallback board")
	check(not bot.step(0.0), "the bot starts the search on the first frame")
	var moved := false
	for i in LiveBotScript.SEARCH_MAX_SLICES + 5:
		if bot.step(0.0):
			moved = true
			break
	check(moved, "the bot still moves on a board with no match swap and no negative")
	check(acts.size() == 1 and String(acts[0][0]) == "swap", "the fallback move is a swap")
	check((b.grid[11][1].t == 0 and b.grid[11][2].t == 0) or (b.grid[11][2].t == 0 and b.grid[11][3].t == 0),
		"the fallback move puts two equal blocks side by side")
	bot.free()
	b.free()

	var tb := _make_board()
	tb.grid[8][0] = tb.new_block(0)
	tb.grid[9][0] = tb.new_block(1)
	tb.grid[10][0] = tb.new_block(2)
	tb.grid[11][0] = tb.new_block(3)
	tb.grid[11][1] = tb.new_block(4)
	var bot2 := LiveBotScript.new()
	bot2.setup(tb)
	var move := bot2._fallback_swap()
	check(not move.is_empty() and int(move.get("c", -1)) == 0 and int(move.get("r", -1)) >= 8 and int(move.get("r", -1)) <= 10,
		"the fallback takes a block from the tallest column to a shorter one")
	check(tb.grid[8][0] != null and tb.grid[11][1] != null, "choosing the fallback move does not change the board")
	bot2.free()
	tb.free()


func _test_plan_two_swaps() -> void:
	var b := _make_board()
	var row := [0, 1, 0, 2, 0, 3]
	for c in Board.COLS:
		b.grid[11][c] = b.new_block(row[c])
	check(b.find_matches().is_empty(), "two-swap board starts without a match")
	var bot := LiveBotScript.new()
	bot.setup(b)
	var cleared := [0]
	b.blocks_cleared.connect(func(count: int, _chain: int, _pow: bool, _center: Vector2, _sym: int) -> void:
		cleared[0] += count)
	var swaps := 0
	for i in LiveBotScript.SEARCH_MAX_SLICES + 5:
		_advance_board(b, 0.3)
		if cleared[0] > 0:
			break
		if bot.step(1.0):
			swaps += 1
	check(cleared[0] >= 3, "the planned pair ends in a match (%d cleared)" % cleared[0])
	check(swaps <= 3, "the planned match happens in at most three swaps (%d)" % swaps)
	bot.free()
	b.free()


func _test_plan_three_swaps() -> void:
	var b := _make_board()
	var row := [0, 1, 2, 0, 3, 0]
	for c in Board.COLS:
		b.grid[11][c] = b.new_block(row[c])
	check(b.find_matches().is_empty(), "three-swap board starts without a match")
	var bot := LiveBotScript.new()
	bot.setup(b)
	var cleared := [0]
	b.blocks_cleared.connect(func(count: int, _chain: int, _pow: bool, _center: Vector2, _sym: int) -> void:
		cleared[0] += count)
	var swaps := 0
	for i in LiveBotScript.SEARCH_MAX_SLICES + 5:
		_advance_board(b, 0.3)
		if cleared[0] > 0:
			break
		if bot.step(1.0):
			swaps += 1
	check(cleared[0] >= 3, "the three-swap plan ends in a match (%d cleared)" % cleared[0])
	check(swaps == 3, "the three-swap board takes three swaps (%d)" % swaps)
	bot.free()
	b.free()


func _test_fallback_memory() -> void:
	var b := _make_board()
	b.grid[11][0] = b.new_block(0)
	b.grid[11][1] = b.new_block(1)
	check(b.find_matches().is_empty(), "memory board starts without a match")
	var bot := LiveBotScript.new()
	bot.setup(b)
	var acts: Array = []
	bot.bot_action.connect(func(kind: String, detail: String) -> void:
		acts.append([kind, detail]))
	var seen := {}
	seen[_state_key(b)] = true
	var last_pair := ""
	var revisited := false
	var repeated := false
	var moves := 0
	for i in 40:
		_advance_board(b, 0.3)
		var before := acts.size()
		bot.step(1.0)
		if acts.size() > before:
			moves += 1
			var pair := String(acts[-1][1])
			if pair == last_pair:
				repeated = true
			last_pair = pair
			var key := _state_key(b)
			if seen.has(key):
				revisited = true
			seen[key] = true
	check(moves > 0 and moves < 40, "the fallback moves and then waits instead of looping (%d moves)" % moves)
	check(not repeated, "fallback does not swap the same pair twice in a row over 40 steps")
	check(not revisited, "fallback never returns to a position it already left over 40 steps")
	_advance_board(b, 0.3)  # settle the last swap so the board is not stuck in SWAP state
	var empty_c := -1
	for c in Board.COLS:
		if b.grid[11][c] == null:
			empty_c = c
			break
	check(empty_c >= 0, "memory board has an empty bottom cell for the new block")
	b.grid[11][empty_c] = b.new_block(2)
	var before_inject := acts.size()
	var moved_again := false
	for i in LiveBotScript.SEARCH_MAX_SLICES + 5:
		if bot.step(1.0):
			moved_again = true
			break
	check(moved_again, "the bot moves again after a new block enters the board")
	check(acts.size() == before_inject + 1, "the move after the new block emits a swap")
	bot.free()
	b.free()


func _test_plan_search_keeps_grid() -> void:
	var b := _make_board()
	var row := [0, 1, 0, 2, 0, 3]
	for c in Board.COLS:
		b.grid[11][c] = b.new_block(row[c])
	var sky := b.new_block(5)
	sky.sky = true
	sky.fy = -Board.CELL * 2.0
	b.grid[0][5] = sky
	var bot := LiveBotScript.new()
	bot.setup(b)
	var before: Array = []
	for r in Board.ROWS:
		before.append(b.grid[r].duplicate())
	var plan: Array = []
	var done := false
	for i in LiveBotScript.SEARCH_MAX_SLICES:
		var res: Dictionary = bot._search_step()
		plan = res.get("plan", [])
		done = bool(res.get("done", false))
		if not plan.is_empty() or done:
			break
	check(not plan.is_empty(), "the search finds the two-swap plan")
	check(plan.size() == 2, "the plan keeps both swaps (%d)" % plan.size())
	check(_same_grid_refs(b, before), "the plan search leaves board.grid exactly as it was")
	check(is_same(b.grid[0][5], sky) and bool(sky.get("sky", false))
		and is_equal_approx(float(sky.get("fy", 0.0)), -Board.CELL * 2.0),
		"the arriving block is restored after the search")
	bot.free()
	b.free()


func _test_plan_search_time() -> void:
	var b := _make_board()
	for r in Board.ROWS:
		for c in Board.COLS:
			b.grid[r][c] = b.new_block(r * Board.COLS + c)
	check(b.find_matches().is_empty(), "full board starts without a match")
	var bot := LiveBotScript.new()
	bot.setup(b)
	var worst_ms := 0.0
	var plan: Array = []
	var done := false
	var calls := 0
	while not done and calls < LiveBotScript.SEARCH_MAX_SLICES + 1:
		var t0 := Time.get_ticks_usec()
		var res: Dictionary = bot._search_step()
		var elapsed_ms := float(Time.get_ticks_usec() - t0) / 1000.0
		worst_ms = maxf(worst_ms, elapsed_ms)
		plan = res.get("plan", [])
		done = bool(res.get("done", false))
		calls += 1
	print("plan search on full board without match: %d slices, worst %.2f ms" % [calls, worst_ms])
	check(plan.is_empty(), "no plan exists on the distinct-symbol full board")
	check(done, "the complete plan search ends on the full board")
	check(calls <= LiveBotScript.SEARCH_MAX_SLICES,
		"the full search never uses more than SEARCH_MAX_SLICES calls (%d slices, max %d)" % [calls, LiveBotScript.SEARCH_MAX_SLICES])
	bot.free()
	b.free()