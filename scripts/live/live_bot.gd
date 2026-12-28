class_name LiveBot
extends Node
## Simple heuristic autoplay bot for the livestream MVP (only instantiated with --live / --autoplay).

signal bot_action(kind: String, detail: String)

const POSITIVE_SPECIALS := ["radiant", "wild", "light_burst"]
const ADJACENT_NEGATIVES := ["scale", "mummy"]
const NEGATIVE_TAPS := ["seal", "scale", "mummy"]
const TAP_KINDS := {"seal": "tap_seal", "scale": "tap_rock", "mummy": "tap_mummy"}
const W_MATCH := 10.0
const W_ROW := 0.5
const W_POSITIVE := 4.0
const W_ADJ_NEGATIVE := 3.0
const W_EQUAL := 6.0            # fallback move: puts two equal blocks side by side
const W_TALLEST := 8.0          # fallback move: takes a block from the tallest column
const PLAN_MAX_DEPTH := 3
const SEARCH_BUDGET_USEC := 4000
const SEARCH_MAX_SLICES := 90    # per position: about 1.5 s at 60 fps (one 4 ms slice per frame)
## Real seconds (not scaled by Engine.time_scale) each screen stays before the bot acts on it.
const CHOICE_WAIT := 1.6        # a spell / relic card choice
const FAIR_WAIT := 1.2          # the Feira do Nilo (gate and offers)
const RESULTS_WAIT := 2.2       # the continue offer and the final results
const INK_WAIT := 0.9           # the Living Ink waiting for a side (3 s window)
const ANKH_CHOOSE_WAIT := 0.8   # the Ankh destroyed-block picker (3 s window)
const ANKH_PLACE_WAIT := 0.5    # the chosen block before it is placed

const DataScript = preload("res://scripts/data.gd")
const SpellCtrl = preload("res://scripts/spells/spell_controller.gd")
const RhythmGameScript = preload("res://scripts/modes/rhythm_game.gd")
const ShopCatalog = preload("res://scripts/ui/shop_catalog.gd")

var board: Board
var game = null                 # the run (game_3d.gd) when the bot plays alone; null = board only
var action_interval := 0.9
var rng := RandomNumberGenerator.new()
var _cooldown := 0.0
var _state_key := ""
var _state_time := 0.0
var _ribbon_kind := ""
var _ribbon_time := 0.0
var _pending_spell := ""
var _asked_again := false
var _seen_positions := {}
var _last_pos_hash := -1
var _expected_pos_hash := -1
var _plan: Array = []
var _plans_found := 0
var _checks_run := 0
var _slices_run := 0
var _search_active := false
var _search_root_hash := -1
var _search_checks_hash := -1
var _search_root_grid: Array = []
var _search_level := 1
var _search_frontier: Array = []
var _search_next: Array = []
var _search_index := 0
var _search_cursor := 0
var _search_slices := 0
var _search_done_hash := -1


func setup(p_board: Board, p_interval: float = 0.9, p_game = null) -> void:
	board = p_board
	game = p_game
	action_interval = maxf(0.05, p_interval)
	_cooldown = 0.0
	_state_key = ""
	_state_time = 0.0
	_ribbon_kind = ""
	_ribbon_time = 0.0
	_pending_spell = ""
	_asked_again = false
	_seen_positions.clear()
	_last_pos_hash = -1
	_expected_pos_hash = -1
	_plan.clear()
	_plans_found = 0
	_checks_run = 0
	_slices_run = 0
	_search_reset()
	if not board.blocks_cleared.is_connected(_on_blocks_cleared):
		board.blocks_cleared.connect(_on_blocks_cleared)
	rng.randomize()


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> bool:
	if not is_instance_valid(board):
		return false
	var real_delta := delta / maxf(0.05, Engine.time_scale)
	_cooldown = maxf(0.0, _cooldown - real_delta)
	if game == null:
		return _board_step()
	if not is_instance_valid(game) or not bool(game.is_built):
		return false
	return _game_step(real_delta)


func _board_step() -> bool:
	if not _board_ready():
		return false
	var pos_hash := _sync_position()
	if _cooldown > 0.0:
		return false
	var skip_checks := _search_active and pos_hash == _search_root_hash and pos_hash == _search_checks_hash
	if not skip_checks:
		var move := _best_swap()
		if not move.is_empty():
			_drop_plan()
			return _play_swap(move)
		var target := _pick_negative_tap()
		if not target.is_empty():
			var cell: Vector2i = target["cell"]
			var sp := String(target["sp"])
			var ok := false
			match sp:
				"seal":
					ok = board.tap_seal(cell)
				"scale":
					ok = board.tap_rock(cell)
				"mummy":
					ok = board.tap_mummy(cell)
				_:
					return false
			if not ok:
				return false
			_cooldown = action_interval
			bot_action.emit(String(TAP_KINDS.get(sp, "tap")), "%d,%d" % [cell.y, cell.x])
			return true
	if not _plan.is_empty():
		return _play_plan_step()
	if pos_hash == _search_done_hash:
		var fallback := _fallback_swap()
		if fallback.is_empty():
			return false
		return _play_swap(fallback)
	if not _search_active:
		_search_checks_hash = pos_hash
		_search_begin(_light_snapshot(), pos_hash)
		return false
	var res := _search_step(SEARCH_BUDGET_USEC, [], pos_hash)
	var plan: Array = res.get("plan", [])
	if not plan.is_empty():
		_plans_found += 1
		_plan = plan
		return _play_plan_step()
	if not bool(res.get("done", false)):
		return false
	var fallback := _fallback_swap()
	if fallback.is_empty():
		return false
	return _play_swap(fallback)


func _play_plan_step() -> bool:
	var move: Dictionary = _plan[0]
	if not _play_swap(move):
		_drop_plan()
		return false
	_plan.remove_at(0)
	return true


func _drop_plan() -> void:
	_plan.clear()
	_search_reset()


func _play_swap(move: Dictionary) -> bool:
	var r: int = int(move.get("r", -1))
	var c: int = int(move.get("c", -1))
	if r < 0 or c < 0:
		return false
	var expected := int(move.get("hash", -1))
	if expected < 0:
		expected = _hash_after_swap(r, c)
	var from_hash := _last_pos_hash if _last_pos_hash >= 0 else _position_hash(board.grid)
	if not board.try_swap(r, c):
		return false
	_seen_positions[from_hash] = true
	_seen_positions[expected] = true
	_expected_pos_hash = expected
	_cooldown = action_interval
	bot_action.emit("swap", "%d,%d" % [r, c])
	return true


func _sync_position() -> int:
	var h := _position_hash(board.grid)
	if _expected_pos_hash >= 0:
		var reached := h == _expected_pos_hash
		_expected_pos_hash = -1
		if not reached:
			_seen_positions.clear()
			_drop_plan()
	elif _last_pos_hash >= 0 and h != _last_pos_hash:
		_seen_positions.clear()
		_drop_plan()
	_last_pos_hash = h
	return h


func _on_blocks_cleared(_count: int, _chain_level: int, _from_power: bool, _center: Vector2, _symbol: int) -> void:
	_seen_positions.clear()
	_drop_plan()


func _light_snapshot() -> Array:
	var light: Array = []
	for r in Board.ROWS:
		var row: Array = []
		for c in Board.COLS:
			row.append(null if board._arriving(r, c) else board.grid[r][c])
		light.append(row)
	return light


func _search_reset() -> void:
	_search_active = false
	_search_root_hash = -1
	_search_checks_hash = -1
	_search_root_grid = []
	_search_level = 1
	_search_frontier = []
	_search_next = []
	_search_index = 0
	_search_cursor = 0
	_search_slices = 0
	_search_done_hash = -1


func _search_begin(root: Array, root_hash: int) -> void:
	_search_active = true
	_search_root_hash = root_hash
	_search_root_grid = root
	_search_level = 1
	_search_frontier = [{"moves": [], "hashes": {root_hash: true}, "light": root}]
	_search_next = []
	_search_index = 0
	_search_cursor = 0
	_search_slices = 0


func _search_step(budget_usec: int = SEARCH_BUDGET_USEC, root_grid: Array = [], pos_hash: int = -1) -> Dictionary:
	var root: Array = root_grid
	var root_hash: int = pos_hash
	if root_hash < 0:
		root = _light_snapshot()
		root_hash = _position_hash(root)
	if _search_done_hash >= 0:
		if root_hash == _search_done_hash:
			return {"plan": [], "done": true}
		_search_done_hash = -1
	if _search_active and root_hash != _search_root_hash:
		_search_reset()
	if not _search_active:
		if root.is_empty():
			root = _light_snapshot()
		_search_begin(root, root_hash)
	_search_slices += 1
	_slices_run += 1
	var start := Time.get_ticks_usec()
	var per_row: int = Board.COLS - 1
	var total: int = Board.ROWS * per_row
	while _search_active:
		if _search_index >= _search_frontier.size():
			if _search_level >= PLAN_MAX_DEPTH or _search_next.is_empty():
				_search_reset()
				_search_done_hash = root_hash
				return {"plan": [], "done": true}
			_search_frontier = _search_next
			_search_next = []
			_search_level += 1
			_search_index = 0
			_search_cursor = 0
			continue
		if Time.get_ticks_usec() - start >= budget_usec:
			if _search_slices >= SEARCH_MAX_SLICES:
				_search_reset()
				_search_done_hash = root_hash
				return {"plan": [], "done": true}
			return {"plan": [], "done": false}
		var state: Dictionary = _search_frontier[_search_index]
		var moves: Array = state["moves"]
		var light: Array = state["light"]
		var leaf: bool = _search_level >= PLAN_MAX_DEPTH
		var hashes: Dictionary = {}
		if not leaf:
			hashes = state["hashes"]
		while _search_cursor < total:
			if Time.get_ticks_usec() - start >= budget_usec:
				if _search_slices >= SEARCH_MAX_SLICES:
					_search_reset()
					_search_done_hash = root_hash
					return {"plan": [], "done": true}
				return {"plan": [], "done": false}
			var r: int = Board.ROWS - 1 - (_search_cursor / per_row)
			var c: int = _search_cursor % per_row
			_search_cursor += 1
			var a = light[r][c]
			var b = light[r][c + 1]
			if _useless_swap(a, b) or not _light_can_swap(light, r, c):
				continue
			var matched := false
			var swap_hash := -1
			var next_light: Array = []
			if a != null and b != null:
				light[r][c] = b
				light[r][c + 1] = a
				matched = _light_has_match_around(light, r, c)
				if matched or not leaf:
					swap_hash = _position_hash(light)
				if not matched and not leaf:
					next_light = _copy_grid(light)
				light[r][c] = a
				light[r][c + 1] = b
			else:
				var next_grid := _swap_and_settle(light, r, c)
				matched = _light_has_match(next_grid)
				if matched or not leaf:
					swap_hash = _position_hash(next_grid)
				next_light = next_grid
			if not matched and leaf:
				continue
			if not leaf and (_seen_positions.has(swap_hash) or hashes.has(swap_hash)):
				continue
			var move := {"r": r, "c": c, "hash": swap_hash}
			var path: Array = moves.duplicate()
			path.append(move)
			if matched:
				_search_reset()
				return {"plan": path, "done": true}
			var child := {"moves": path, "light": next_light}
			if not leaf and _search_level + 1 < PLAN_MAX_DEPTH:
				var next_hashes: Dictionary = hashes.duplicate()
				next_hashes[swap_hash] = true
				child["hashes"] = next_hashes
			_search_next.append(child)
		_search_index += 1
		_search_cursor = 0
	return {"plan": [], "done": true}


func _useless_swap(a, b) -> bool:
	if a == null and b == null:
		return true
	if a == null or b == null:
		return false
	return String(a.get("sp", "")) == String(b.get("sp", "")) and int(a.t) == int(b.t)


func _copy_grid(src: Array) -> Array:
	var dst: Array = []
	for r in Board.ROWS:
		dst.append(src[r].duplicate())
	return dst


func _swap_and_settle(light: Array, r: int, c: int) -> Array:
	var next := _copy_grid(light)
	var a = next[r][c]
	next[r][c] = next[r][c + 1]
	next[r][c + 1] = a
	_settle_light(next)
	return next


func _settle_light(light: Array) -> void:
	for c in Board.COLS:
		var write: int = Board.ROWS - 1
		for r in range(Board.ROWS - 1, -1, -1):
			var b = light[r][c]
			if b == null:
				continue
			if write != r:
				light[write][c] = b
				light[r][c] = null
			write -= 1


func _light_can_swap(light: Array, r: int, c: int) -> bool:
	if r < 0 or r >= Board.ROWS or c < 0 or c + 1 >= Board.COLS:
		return false
	var a = light[r][c]
	var b = light[r][c + 1]
	if a == null and b == null:
		return false
	if _walking_block(a) or _walking_block(b):
		return false
	if _light_heavy(a) or _light_heavy(b):
		if a != null and b != null:
			return false
		return _light_free(a) and _light_free(b)
	return _light_swappable(a) and _light_swappable(b)


func _walking_block(b) -> bool:
	return b != null and (int(b.get("walk", 0)) != 0 or int(b.get("wrap_to", 0)) != 0)


func _light_heavy(b) -> bool:
	return b != null and String(b.get("sp", "")) in Board.HEAVY_SPS


func _light_free(b) -> bool:
	if b == null:
		return true
	if bool(b.get("sky", false)) and float(b.get("fy", 0.0)) <= -Board.CELL:
		return false
	if float(b.get("bound", 0.0)) > 0.0 or board._is_doll_block(b):
		return false
	return b.s == Board.S.IDLE or b.s == Board.S.SWAP


func _light_swappable(b) -> bool:
	if b != null and String(b.get("sp", "")) in ["scale", "mummy"]:
		return false
	return _light_free(b)


func _light_key(b) -> int:
	if b == null or b.s != Board.S.IDLE:
		return -1
	var sp := String(b.get("sp", ""))
	if sp == "ink":
		return Board.INK_WILD
	if sp == "scale" or sp == "mummy" or sp == "seal":
		return -1
	if float(b.get("morph", 0.0)) > 0.0 and not board._see_morphs:
		return -1
	return int(b.t)


func _window_match(a: int, b: int, d: int) -> bool:
	if a == -1 or b == -1 or d == -1:
		return false
	var sym := -1
	if a >= 0:
		sym = a
	if b >= 0:
		if sym >= 0 and b != sym:
			return false
		sym = b
	if d >= 0:
		if sym >= 0 and d != sym:
			return false
		sym = d
	return sym >= 0


func _light_has_match(light: Array) -> bool:
	for r in Board.ROWS:
		for c in range(Board.COLS - 2):
			if _window_match(_light_key(light[r][c]), _light_key(light[r][c + 1]), _light_key(light[r][c + 2])):
				return true
	for c in Board.COLS:
		for r in range(Board.ROWS - 2):
			if _window_match(_light_key(light[r][c]), _light_key(light[r + 1][c]), _light_key(light[r + 2][c])):
				return true
	return false


func _light_has_match_around(light: Array, r: int, c: int) -> bool:
	for s in range(maxi(0, c - 2), mini(Board.COLS - 3, c + 1) + 1):
		if _window_match(_light_key(light[r][s]), _light_key(light[r][s + 1]), _light_key(light[r][s + 2])):
			return true
	for col: int in [c, c + 1]:
		for s in range(maxi(0, r - 2), mini(Board.ROWS - 3, r) + 1):
			if _window_match(_light_key(light[s][col]), _light_key(light[s + 1][col]), _light_key(light[s + 2][col])):
				return true
	return false


func _position_hash(grid: Array) -> int:
	var h: int = 17
	for c in Board.COLS:
		h = (h * 131 + c + 1) & 0x7fffffff
		var n := 0
		for r in range(Board.ROWS - 1, -1, -1):
			var b = grid[r][c]
			if b == null:
				continue
			n += 1
			var sp := String(b.get("sp", ""))
			h = (h * 131 + int(b.t) * 17 + sp.length() * 7 + 5) & 0x7fffffff
			for i in sp.length():
				h = (h * 131 + sp.unicode_at(i)) & 0x7fffffff
		h = (h * 131 + n) & 0x7fffffff
	return h


func _hash_after_swap(r: int, c: int) -> int:
	var hidden: Array = board._hide_arriving()
	var a = board.grid[r][c]
	var b = board.grid[r][c + 1]
	board.grid[r][c] = b
	board.grid[r][c + 1] = a
	var h := _position_hash(board.grid)
	board.grid[r][c] = a
	board.grid[r][c + 1] = b
	board._restore_arriving(hidden)
	return h


# ---------------- the run (game_3d) ----------------

## Next god of Data.ACTIVE_GOD_IDS, in turn (after the last one, the first).
static func next_god_id(god_id: String) -> String:
	var ids: Array = DataScript.ACTIVE_GOD_IDS
	if ids.is_empty():
		return god_id
	var i: int = ids.find(god_id)
	return String(ids[(i + 1) % ids.size()])


func _can_act() -> bool:
	return _cooldown <= 0.0


func _dwell(key: String, real_delta: float) -> void:
	if key != _state_key:
		_state_key = key
		_state_time = 0.0
	else:
		_state_time += real_delta


func _game_step(real_delta: float) -> bool:
	var g = game
	if g.paused or g.pause_layer != null or g.intro_active or g.counting or g.staged:
		_dwell("wait", real_delta)
		return false
	if g.game_over:
		return _over_step(real_delta)
	var sp = g.spells
	if _pending_spell != "" and String(sp.aiming_spell) != _pending_spell:
		_pending_spell = ""
	if String(sp.ankh_phase) != "":
		return _ankh_step(real_delta)
	var layer = _choice_layer()
	if layer != null:
		return _choice_step(layer, real_delta)
	if g.shop != null and g.shop.visiting():
		return _fair_step(real_delta)
	if g.shop != null and not g.shop.ink_choice.is_empty():
		return _ink_step(real_delta)
	if g.rhythm_game != null:
		return _rhythm_step(real_delta)
	if String(sp.aiming_spell) != "":
		if String(sp.aiming_spell) == _pending_spell:
			return _finish_cast_step(real_delta)
		_dwell("wait", real_delta)
		return false
	if g.reward_layer != null and is_instance_valid(g.reward_layer):
		return _reward_step(g.reward_layer, real_delta)
	if _ribbon_step(real_delta):
		return true
	if g.choosing_upgrade or g.banner_left > 0.0 or g.phase_held() or g.board.drag_active or (g.boss_notice != null and g.boss_locked()):
		_dwell("wait", real_delta)
		return false
	var sid := _ready_spell()
	if sid != "":
		return _begin_cast_step(sid, real_delta)
	return _board_step()


func _over_step(real_delta: float) -> bool:
	var g = game
	if g.collapse and g.results == null:
		_dwell("collapse", real_delta)
		return false
	if g.continue_offer:
		_dwell("continue", real_delta)
		if _can_act() and g.results != null and _state_time >= RESULTS_WAIT:
			load("res://scripts/modes/run_rewards.gd")._give_up(g)
			if not g.continue_offer:
				_cooldown = action_interval
				bot_action.emit("continue_declined", "")
				return true
		return false
	if g.results != null:
		_dwell("results:" + str(g.results.get_instance_id()), real_delta)
		if _can_act() and _state_time >= RESULTS_WAIT and not _asked_again:
			_asked_again = true
			_cooldown = action_interval
			var next := next_god_id(String(g.god_id))
			bot_action.emit("play_again", next)
			g.play_again.emit(next, false)
			return true
		return false
	_dwell("over", real_delta)
	return false


func _choice_layer():
	if game.upgrade_layer != null and is_instance_valid(game.upgrade_layer):
		return game.upgrade_layer
	if game.relic_layer != null and is_instance_valid(game.relic_layer):
		return game.relic_layer
	return null


func _choice_step(layer, real_delta: float) -> bool:
	_dwell("choice:" + str(layer.get_instance_id()), real_delta)
	if not bool(layer.can_pick()) or _state_time < CHOICE_WAIT or not _can_act():
		return false
	var n: int = layer.cards.size()
	if n <= 0:
		return false
	var i: int = rng.randi_range(0, n - 1)
	var id := String(layer.cards[i].get("id", ""))
	var kind := "relic" if layer == game.relic_layer else "spell"
	_cooldown = action_interval
	layer.choose(i)
	bot_action.emit("pick_" + kind, id)
	return true


func _ribbon_step(real_delta: float) -> bool:
	var rewards = game.rewards
	if rewards == null:
		return false
	var kind := String(rewards.showing)
	if kind != "reward" and kind != "fair":
		_ribbon_kind = ""
		return false
	if kind != _ribbon_kind:
		_ribbon_kind = kind
		_ribbon_time = 0.0
	else:
		_ribbon_time += real_delta
	var wait: float = CHOICE_WAIT if kind == "reward" else FAIR_WAIT
	if _ribbon_time < wait or not _can_act():
		return false
	if not rewards.tap():
		return false
	_cooldown = action_interval
	bot_action.emit("open_rewards" if kind == "reward" else "open_fair", "")
	return true


func _reward_step(layer, real_delta: float) -> bool:
	_dwell("reward:" + str(layer.get_instance_id()), real_delta)
	if not bool(layer.can_pick()) or _state_time < CHOICE_WAIT or not _can_act():
		return false
	if bool(layer.complete()):
		_cooldown = action_interval
		layer.confirm()
		_state_time = 0.0
		return true
	var rewards = game.rewards
	var picks: Array = layer.picks
	for row in rewards.items.size():
		if row < picks.size() and String(picks[row]) != "":
			continue
		var allowed: Array = []
		for id in rewards.options(row):
			if rewards.can_take(row, String(id), picks):
				allowed.append(String(id))
		if allowed.is_empty():
			continue
		var id: String = String(allowed[rng.randi_range(0, allowed.size() - 1)])
		_cooldown = action_interval
		layer.pick(row, id)
		_state_time = 0.0
		bot_action.emit("pick_relic" if String(rewards.items[row].get("kind", "")) == "relic" else "pick_spell", id)
		return true
	return false


func _fair_step(real_delta: float) -> bool:
	var visit = game.shop.visit_ui
	if visit == null or not is_instance_valid(visit):
		return false
	var ui = visit.ui
	if ui == null or not is_instance_valid(ui):
		return false
	var st := String(ui.state)
	_dwell("fair:" + st, real_delta)
	if st != "gate" and st != "shop":
		return false
	if bool(ui.locked) or _state_time < FAIR_WAIT or not _can_act():
		return false
	if st == "gate":
		_cooldown = action_interval
		ui._enter_shop()
		bot_action.emit("enter_fair", "")
		return true
	for i in ui.offers.size():
		var o: Dictionary = ui.offers[i]
		if bool(o.sold) or float(o.get("reveal", 0.0)) < 0.86:
			continue
		var card: Dictionary = o.card
		var price := ShopCatalog.next_price(card, int(ui.owned.get(String(card.id), 0)))
		if price >= 0 and int(ui.coins) >= price:
			_cooldown = action_interval
			ui._try_buy(i)
			bot_action.emit("buy_fair", String(card.id))
			return true
	for o in ui.offers:
		if not bool(o.sold) and float(o.get("reveal", 0.0)) < 0.86:
			return false
	_cooldown = action_interval
	visit.request_exit()
	bot_action.emit("leave_fair", "")
	return true


func _ink_step(real_delta: float) -> bool:
	_dwell("ink", real_delta)
	if game.shop.ink_choice.is_empty() or _state_time < INK_WAIT or not _can_act():
		return false
	var side: int = -1 if rng.randi() % 2 == 0 else 1
	_cooldown = action_interval
	game.shop.choose_side(side)
	bot_action.emit("ink_side", str(side))
	return true


func _rhythm_step(real_delta: float) -> bool:
	var g = game
	_dwell("rhythm", real_delta)
	var rg = g.rhythm_game
	if rg == null or rg.done or g.paused or g.game_over or g.choosing_upgrade:
		return false
	if rg.index < 0 or rg.index >= rg.cells.size():
		return false
	if not rg.is_lit(rg.index) or String(rg.results[rg.index]) != "":
		return false
	if not _can_act():
		return false
	if rg.time_to_moment > 0.0 or rg.time_to_moment < -float(RhythmGameScript.RHYTHM_WINDOW):
		return false
	var cell: Vector2i = rg.cells[rg.index]
	var at: Vector2 = g.board.position + g.board.cell_center(cell)
	_cooldown = action_interval
	g._input(_click(at))
	bot_action.emit("rhythm", "%d,%d" % [cell.x, cell.y])
	return true


func _ankh_step(real_delta: float) -> bool:
	var g = game
	var sp = g.spells
	var phase := String(sp.ankh_phase)
	_dwell("ankh:" + phase, real_delta)
	if not _can_act():
		return false
	if phase == "choose":
		if _state_time < ANKH_CHOOSE_WAIT or g.ankh_rects.is_empty():
			return false
		var i: int = rng.randi_range(0, g.ankh_rects.size() - 1)
		var r: Rect2 = g.ankh_rects[i]
		g._on_ankh_input(_click(r.get_center()))
		if String(sp.ankh_phase) == "place":
			_cooldown = action_interval
			bot_action.emit("ankh_pick", str(i))
			return true
		return false
	if phase == "place":
		if _state_time < ANKH_PLACE_WAIT:
			return false
		var cell := _ankh_place_cell()
		if cell.x < 0:
			return false
		g._on_ankh_input(_click(g.BOARD_POS + g.board.cell_center(cell)))
		if String(sp.ankh_phase) == "":
			_cooldown = action_interval
			bot_action.emit("ankh_place", "%d,%d" % [cell.x, cell.y])
			return true
		return false
	return false


func _ankh_place_cell() -> Vector2i:
	var plain: Array = []
	var options: Array = []
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = board.grid[r][c]
			if b == null or b.s != Board.S.IDLE or float(b.get("fy", 0.0)) < 0.0:
				continue
			options.append(Vector2i(c, r))
			if String(b.get("sp", "")) == "":
				plain.append(Vector2i(c, r))
	var pool: Array = plain if not plain.is_empty() else options
	if pool.is_empty():
		return Vector2i(-1, -1)
	return pool[rng.randi_range(0, pool.size() - 1)]


func _ready_spell() -> String:
	var g = game
	if g.spells == null or g.seal_blocking():
		return ""
	for sid in g.spells.order:
		var id := String(sid)
		if not g.spells.is_ready(id) or not _spell_targetable(id):
			continue
		return id
	return ""


func _spell_targetable(sid: String) -> bool:
	match sid:
		"mummy_path":
			for r in Board.ROWS:
				for c in Board.COLS:
					if board.can_mummy_target(Vector2i(c, r)):
						return true
			return false
		"copy_beat":
			for r in Board.ROWS:
				for c in Board.COLS:
					if board.can_copy_beat_target(Vector2i(c, r)):
						return true
			return false
		"rhythm":
			return RhythmGameScript.new().has_targets(board)
		"ankh_return":
			return _ankh_has_offer()
		"line_cut":
			return _line_cut_row() >= 0
	return true


func _ankh_has_offer() -> bool:
	var def := {}
	for d in game.spells.defs:
		if String(d.get("id", "")) == "ankh_return":
			def = d
			break
	if def.is_empty():
		return true
	var lvl: int = clampi(game.spells.get_level("ankh_return"), 1, int(def.get("max_level", 1)))
	var history: Array = def.get("history", [3])
	var specials: Array = def.get("specials", [false])
	var n: int = int(history[clampi(lvl - 1, 0, history.size() - 1)])
	var inc: bool = bool(specials[clampi(lvl - 1, 0, specials.size() - 1)])
	return not board.recent_destroyed(n, inc).is_empty()


func _line_cut_row() -> int:
	var best_row := -1
	var best_n := 0
	for r in Board.ROWS:
		var n := 0
		for c in Board.COLS:
			if board.grid[r][c] != null:
				n += 1
		if n > best_n:
			best_n = n
			best_row = r
	return best_row


func _sun_beam_col() -> int:
	var best := 0
	var best_n := -1
	for c in Board.COLS:
		var info: Dictionary = game.spells.sun_beam_cols(c)
		var n := 0
		for col in info.get("cols", []):
			for r in Board.ROWS:
				if board.grid[r][int(col)] != null:
					n += 1
		if n > best_n:
			best_n = n
			best = c
	return best


func _begin_cast_step(sid: String, real_delta: float) -> bool:
	var g = game
	_dwell("spell_begin:" + sid, real_delta)
	if not _can_act() or not _board_ready():
		return false
	g._begin_spell_aim(sid)
	if sid == "rhythm":
		if g.rhythm_game == null:
			return false
		_cooldown = action_interval
		bot_action.emit("cast", sid)
		return true
	if String(g.spells.aiming_spell) != sid:
		return false
	_pending_spell = sid
	_cooldown = action_interval
	bot_action.emit("aim", sid)
	return true


func _finish_cast_step(real_delta: float) -> bool:
	var g = game
	var sid := _pending_spell
	_dwell("spell_cast:" + sid, real_delta)
	if not _can_act():
		return false
	if String(g.spells.aiming_spell) != sid:
		_pending_spell = ""
		return false
	match sid:
		"line_cut":
			var row := _line_cut_row()
			if row < 0:
				g._drop_aim()
				_pending_spell = ""
				return false
			g.aim_strokes = [[g.BOARD_POS + g.board.cell_center(Vector2i(0, row)),
				g.BOARD_POS + g.board.cell_center(Vector2i(Board.COLS - 1, row))]]
			g._finish_line_cut()
		"sun_beam":
			g._fire_sun_beam(_sun_beam_col())
		"mummy_path":
			var masked := _pick_cells(func(cell: Vector2i) -> bool: return board.can_mummy_target(cell), g.spells.mummy_target_count())
			for cell in masked:
				g._on_aim_input(_click(g.BOARD_POS + g.board.cell_center(cell)))
		"copy_beat":
			var copied := _pick_cells(func(cell: Vector2i) -> bool: return board.can_copy_beat_target(cell), g.spells.copy_beat_target_count())
			for cell in copied:
				g._on_aim_input(_click(g.BOARD_POS + g.board.cell_center(cell)))
		_:
			var segs: Array = SpellCtrl.stencil_segments(sid)
			if segs.is_empty():
				g._drop_aim()
				_pending_spell = ""
				_cooldown = action_interval
				return false
			var mid: Vector2 = g._draw_mid()
			var strokes: Array = []
			for seg in segs:
				strokes.append([mid + seg[0], mid + seg[1]])
			g.aim_strokes = strokes
			g._cast_drawing_spell(sid)
	_pending_spell = ""
	if String(g.spells.aiming_spell) != "":
		g._drop_aim()
	_cooldown = action_interval
	if float(g.spells.get_charge(sid)) >= 100.0:
		return false
	bot_action.emit("cast", sid)
	return true


func _pick_cells(pred: Callable, count: int) -> Array:
	var cells: Array = []
	for r in Board.ROWS:
		for c in Board.COLS:
			var cell := Vector2i(c, r)
			if bool(pred.call(cell)):
				cells.append(cell)
	for i in range(cells.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var tmp = cells[i]
		cells[i] = cells[j]
		cells[j] = tmp
	return cells.slice(0, mini(count, cells.size()))


func _click(at: Vector2) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = at
	ev.global_position = at
	return ev


func _board_ready() -> bool:
	if not board.running or board.over or board.drag_active:
		return false
	if board._board_settling() or board.any_clearing():
		return false
	return true

func _best_swap() -> Dictionary:
	_checks_run += 1
	var best := {}
	var best_score: float = -INF
	var grid: Array = board.grid
	var hidden: Array = board._hide_arriving()
	for r in Board.ROWS:
		for c in range(Board.COLS - 1):
			var a = grid[r][c]
			var b = grid[r][c + 1]
			if not board.can_swap(r, c):
				continue
			if a != null and (int(a.get("walk", 0)) != 0 or int(a.get("wrap_to", 0)) != 0):
				continue
			if b != null and (int(b.get("walk", 0)) != 0 or int(b.get("wrap_to", 0)) != 0):
				continue
			grid[r][c] = b
			grid[r][c + 1] = a
			var mark: Dictionary = board.find_matches()
			if mark.is_empty() or (not mark.has(Vector2i(c, r)) and not mark.has(Vector2i(c + 1, r))):
				grid[r][c] = a
				grid[r][c + 1] = b
				continue
			var score := _score_match(mark)
			grid[r][c] = a
			grid[r][c + 1] = b
			if score > best_score:
				best_score = score
				best = {"r": r, "c": c, "score": score}
	board._restore_arriving(hidden)
	return best


func _score_match(mark: Dictionary) -> float:
	var score := float(mark.size()) * W_MATCH
	for key in mark.keys():
		var p: Vector2i = key
		var blk = board.grid[p.y][p.x]
		if blk != null and String(blk.get("sp", "")) in POSITIVE_SPECIALS:
			score += W_POSITIVE
		if _adjacent_to_negative(p):
			score += W_ADJ_NEGATIVE
		score += float(Board.ROWS - 1 - p.y) * W_ROW
	return score


func _adjacent_to_negative(cell: Vector2i) -> bool:
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var q: Vector2i = cell + d
		if q.x < 0 or q.x >= Board.COLS or q.y < 0 or q.y >= Board.ROWS:
			continue
		var nb = board.grid[q.y][q.x]
		if nb != null and String(nb.get("sp", "")) in ADJACENT_NEGATIVES:
			return true
	return false

func _pick_negative_tap() -> Dictionary:
	for sp in NEGATIVE_TAPS:
		var cell := _find_negative(sp)
		if cell.x >= 0:
			return {"sp": sp, "cell": cell}
	return {}


func _find_negative(sp_name: String) -> Vector2i:
	for r in Board.ROWS:
		for c in Board.COLS:
			var blk = board.grid[r][c]
			if blk == null:
				continue
			if String(blk.get("sp", "")) == sp_name and blk.s == Board.S.IDLE and float(blk.get("fy", 0.0)) >= 0.0:
				return Vector2i(c, r)
	return Vector2i(-1, -1)


## No swap makes a match and there is no negative to tap: move a stone that puts two equal blocks side by side,
## or takes a block from the tallest column. Never returns an illegal swap.
func _fallback_swap() -> Dictionary:
	var grid: Array = board.grid
	var hidden: Array = board._hide_arriving()
	var base_hash: int = _last_pos_hash
	if base_hash < 0:
		base_hash = _position_hash(grid)
	_seen_positions[base_hash] = true
	var max_blocks := _max_column_blocks()
	var best := {}
	var best_hash := 0
	var best_score: float = -INF
	for r in range(Board.ROWS - 1, -1, -1):
		for c in range(Board.COLS - 1):
			if not board.can_swap(r, c):
				continue
			var a = grid[r][c]
			var b = grid[r][c + 1]
			if a != null and (int(a.get("walk", 0)) != 0 or int(a.get("wrap_to", 0)) != 0):
				continue
			if b != null and (int(b.get("walk", 0)) != 0 or int(b.get("wrap_to", 0)) != 0):
				continue
			if not _fallback_stone(a) and not _fallback_stone(b):
				continue
			if a != null and b != null and int(a.t) == int(b.t) and String(a.get("sp", "")) == String(b.get("sp", "")):
				continue
			var links0 := _equal_links(r, c)
			grid[r][c] = b
			grid[r][c + 1] = a
			var links1 := _equal_links(r, c)
			var max_after := _max_column_blocks()
			var cand_hash := _position_hash(grid)
			grid[r][c] = a
			grid[r][c + 1] = b
			if _seen_positions.has(cand_hash):
				continue
			var score := float(links1 - links0) * W_EQUAL + (W_TALLEST if max_after < max_blocks else 0.0)
			if score > best_score:
				best_score = score
				best = {"r": r, "c": c, "score": score}
				best_hash = cand_hash
	board._restore_arriving(hidden)
	if not best.is_empty():
		_seen_positions[best_hash] = true
	return best


func _fallback_stone(b) -> bool:
	if b == null or b.s != Board.S.IDLE or float(b.get("fy", 0.0)) < 0.0:
		return false
	var sp := String(b.get("sp", ""))
	return sp == "" or sp in POSITIVE_SPECIALS or sp == "coin" or sp == "gold"


func _equal_links(r: int, c: int) -> int:
	var cells: Array = [Vector2i(c, r), Vector2i(c + 1, r)]
	var n := 0
	for cell in cells:
		var p: Vector2i = cell
		var b = board.grid[p.y][p.x]
		if b == null:
			continue
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + d
			if q.x < 0 or q.x >= Board.COLS or q.y < 0 or q.y >= Board.ROWS:
				continue
			var nb = board.grid[q.y][q.x]
			if nb == null or int(nb.t) != int(b.t):
				continue
			if q in cells:
				var k: Vector2i = q
				if p.x > k.x or (p.x == k.x and p.y > k.y):
					continue
			n += 1
	return n


func _max_column_blocks() -> int:
	var m := 0
	for c in Board.COLS:
		var n := 0
		for r in Board.ROWS:
			if board.grid[r][c] != null:
				n += 1
		m = maxi(m, n)
	return m
