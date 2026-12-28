extends RefCounted
## Serializes/restores a 3D run for Resume: every block field of the board grid, board/relic RNG
## states, score, phase, spells, relics and the run counters. Static helpers only.

const INT_BLOCK := ["t", "s", "seed", "hits", "walk", "wrap_to", "sand_moves", "drum", "drum_lv", "weak", "war_drum", "order_lit", "order_bonus", "puppet", "puppet_lv", "mimics", "doll", "doll_taps", "cross_bar", "yank", "snare", "scaly"]
const FLOAT_BLOCK := ["timer", "sx", "sx0", "fy", "fall", "sy", "sy0", "pop", "fx_t", "fx_total", "crack_t", "mummy_t", "walk_t", "wrap_t", "scorch", "bound", "morph", "music", "war_drum_t", "signal_t", "doll_t", "sw_dur"]
const STR_BLOCK := ["sp", "mode", "mummy_cause"]
const BOOL_BLOCK := ["chain", "throw_armed", "burn", "metal_spent", "fire", "lit", "sky", "pulled", "coin"]
const COUNTER_I := ["chain_peak", "max_combo", "chains_made", "scales_run", "free_retries", "chain_gold", "tile_gold", "relic_offers_pending", "run_coins",
	"stage_symbols", "sand_next_count", "seal_next_count", "metal_next_count", "chameleon_next_count", "boss_beaten"]
const COUNTER_F := ["seq_timer", "run_time", "time", "hour", "apep_timer", "apep_interval", "mummy_timer",
	"mummy_interval", "ink_timer", "ink_interval", "sand_timer", "sand_interval", "seal_timer", "seal_interval", "metal_timer", "metal_interval", "chameleon_timer", "chameleon_interval", "boss_curse_t", "time_logged"]
const COUNTER_B := ["shop_pending", "ad_continue_used", "continue_offer", "apep_armed", "sand_armed"]
## Curses of Ra still at work on the board (scripts/board.gd), with their values at rest.
const BOARD_RA := {"zenith_col": -1, "zenith_t": 0.0, "sunrise_t": 0.0, "sunrise_wait": 0.0, "eye_left": 0.0, "eye_rocks": 0}
## Curses of Set still at work on the board (scripts/board.gd), with their values at rest.
const BOARD_SET := {"mallet_col": -1, "mallet_left": 0, "mallet_t": 0.0, "order_stage": 0, "order_t": 0.0, "order_lit_n": 0, "order_taps": 0, "signal_t": 0.0}
const BOARD_FLAGS := ["burst_first", "shield_ready"]

static func board_flags(board) -> Dictionary:
	var out := {}
	for k in BOARD_FLAGS:
		out[k] = bool(board.get(k))
	return out

static func restore_board_flags(board, d: Dictionary) -> void:
	for k in BOARD_FLAGS:
		board.set(k, bool(d.get(k, false)))


static func _cell_arr(p: Vector2i) -> Array:
	return [p.x, p.y]


static func _arr_cell(v, fallback: Vector2i = Vector2i(-1, -1)) -> Vector2i:
	if v is Array and v.size() >= 2:
		return Vector2i(int(v[0]), int(v[1]))
	return fallback


static func _block_to_dict(b: Dictionary) -> Dictionary:
	var mt: Vector2i = b.get("mummy_target", Vector2i(-1, -1))
	var out := {"uid": int(b.get("uid", 0)), "mummy_target": [mt.x, mt.y]}
	for k in INT_BLOCK:
		out[k] = int(b.get(k, 0))
	for k in FLOAT_BLOCK:
		out[k] = float(b.get(k, 0.0))
	out["sw_dur"] = float(b.get("sw_dur", Board.SWAP_TIME))
	for k in STR_BLOCK:
		out[k] = String(b.get(k, ""))
	for k in BOOL_BLOCK:
		out[k] = bool(b.get(k, false))
	return out


static func _block_from_dict(board, d: Dictionary) -> Dictionary:
	var b: Dictionary = board.new_block(int(d.get("t", 0)), int(d.get("seed", 0)))
	for k in INT_BLOCK:
		if k != "t" and k != "seed":
			b[k] = int(d.get(k, 0))
	for k in FLOAT_BLOCK:
		if k != "sw_dur":
			b[k] = float(d.get(k, 0.0))
	b["sw_dur"] = float(d.get("sw_dur", b.get("sw_dur", Board.SWAP_TIME)))
	for k in STR_BLOCK:
		b[k] = String(d.get(k, ""))
	for k in BOOL_BLOCK:
		b[k] = bool(d.get(k, false))
	b["uid"] = int(d.get("uid", b.get("uid", 0)))
	if board.get("_uid") != null:
		board.set("_uid", maxi(int(board.get("_uid")), int(b.get("uid", 0))))
	var mt = d.get("mummy_target", [-1, -1])
	if mt is Array and mt.size() >= 2:
		b["mummy_target"] = Vector2i(int(mt[0]), int(mt[1]))
	return b


static func serialize(game) -> Dictionary:
	var grid := []
	for r in Board.ROWS:
		var row := []
		for c in Board.COLS:
			var b = game.board.grid[r][c]
			row.append(null if b == null else _block_to_dict(b))
		grid.append(row)
	var ct := {
		"chain_peak": game.chain_peak, "max_combo": game.max_combo, "chains_made": game.chains_made,
		"scales_run": game.scales_run, "free_retries": game.free_retries, "chain_gold": game.chain_gold,
		"tile_gold": game.tile_gold, "relic_offers_pending": game.relic_offers_pending, "run_coins": game.run_coins,
		"ad_continue_used": game.ad_continue_used, "seq_level": game.seq_level, "seq_timer": game.seq_timer,
		"seq_forgiven": game.seq_forgiven,
		"run_time": game.run_time, "time": game.time, "hour": game.hour, "run_gold": game.run_gold,
		"apep_timer": game.apep_timer, "apep_interval": game.apep_interval, "apep_next_count": game.apep_next_count,
		"mummy_timer": game.mummy_timer, "mummy_interval": game.mummy_interval,
		"mummy_next_count": game.mummy_next_count,
		"ink_next_count": game.ink_next_count, "ink_clock": game.board.ink_clock,
		"boss_last_curse": game.boss_last_curse, "boss_last_drawn": game.boss_last_drawn, "doom_armed": game.board.doom_armed, "doom_left": game.board.doom_left, "doom_t": game.board.doom_t,
		"burst_first": game.board.burst_first, "shield_ready": game.board.shield_ready,
	}
	for list in [COUNTER_I, COUNTER_F, COUNTER_B]:
		for k in list:
			if not ct.has(k):
				ct[k] = game.get(k)
	for k in BOARD_RA:
		ct[k] = game.board.get(k)
	for k in BOARD_SET:
		ct[k] = game.board.get(k)
	var hs: Dictionary = game.board.horus_save_state()
	return {
		"version": 1, "stage": "" if game.daily else String(game.stage.get("id", "")), "saved_at": Time.get_unix_time_from_system(),
		"god": game.god_id, "board_seed": game.board_seed, "daily": game.daily,
		"ascension": game.ascension, "run_id": game.run_id,
		"boss": game.boss.id if game.boss != null else game.boss_resume,
		"boss_next": game.boss_next,
		"set_signal_cur": _cell_arr(game.board.set_block_cell(game.board.signal_block) if game.board.signal_block != null else game.board.signal_cur),
		"set_signal_queue": game.board.signal_queue.map(func(b) -> Array: return _cell_arr(game.board.set_block_cell(b))),
		"set_order_cells": game.board.order_blocks.map(func(b) -> Array: return _cell_arr(game.board.set_block_cell(b))),
		"sobek": game.board.sobek.to_dict(),
		"horus": hs,
		"horus_cross_bar": hs.cross_cells, "horus_cross_a": (hs.cross_cells[0] if hs.cross_cells.size() >= 2 else [-1, -1]), "horus_cross_b": (hs.cross_cells[1] if hs.cross_cells.size() >= 2 else [-1, -1]), "horus_cross_t": hs.cross_t,
		"horus_yank_pairs": hs.yank_pairs, "horus_yank_t": hs.yank_t,
		"horus_doll_cell": hs.doll_cell, "horus_doll_t": hs.doll_t,
		"horus_doll_strings": hs.doll_strings, "horus_doll_taps": hs.doll_taps,
		"horus_snare_ends": hs.snare_ends, "horus_snare_mid": hs.snare_mid, "horus_snare_t": hs.snare_t,
		"horus_taut_pairs": hs.taut_pairs, "horus_pull_bonus_pending": hs.pull_bonus_pending,
		"event": game.event_run.to_dict() if game.event_run != null else {},
		"score": game.score, "phase": game.phase, "relics": game.relics.duplicate(), "upgrade_owed": game.upgrade_owed.duplicate(),
		"spells": game.spells.to_dict(), "grid": grid,
		"next_row": game.board.next_row.duplicate(), "next_seeds": game.board.next_seeds.duplicate(),
		"types": game.board.types, "rise_offset": game.board.rise_offset,
		"next_coin_col": game.board.next_coin_col, "coin_gap": game.board.coin_gap,
		"rise_pause": game.board.rise_pause, "walk_stop": game.board.walk_stop, "walk_window": game.board.walk_window, "grace": game.board.grace, "chain": game.board.chain,
		"board_rng": [str(game.board.rng.seed), str(game.board.rng.state)],
		"relic_rng": [str(game.rng_relics.seed), str(game.rng_relics.state)],
		"coin_rng": [str(game.rng_coins.seed), str(game.rng_coins.state)],
		"curse_rng": [str(game.rng_curses.seed), str(game.rng_curses.state)],
		"row_no": game.board.row_no, "drawn_rows": game.board.drawn_rows.duplicate(true),
		"history": game.board.destroyed_history.duplicate(true),
		"counters": ct, "shop": game.shop.to_dict(), "rewards": game.rewards.to_dict(), "cards": game.cards.to_dict(),
		"event_mods": game.event_mods.duplicate(),
		"modifiers": game.modifiers.to_dict() if game.modifiers != null else {},
	}


static func restore(game, d: Dictionary) -> void:
	if d.is_empty():
		return
	game.board_seed = int(d.get("board_seed", game.board_seed))
	game.daily = bool(d.get("daily", game.daily))
	game.ascension = int(d.get("ascension", 0))
	game.run_id = int(d.get("run_id", game.run_id))
	game.score = int(d.get("score", 0))
	game.shown_score = float(game.score)
	game.phase = int(d.get("phase", 1))
	game.boss_resume = String(d.get("boss", ""))
	game.boss_next = String(d.get("boss_next", ""))
	var rel = d.get("relics", [])
	if rel is Array:
		game.relics = []
		for id in rel:
			game.relics.append(String(id))
	var owed = d.get("upgrade_owed", [])
	if owed is Array:
		game.upgrade_owed = owed.map(func(id): return String(id))
	game._recompute_relic_mods()
	game._apply_rise()
	var sp = d.get("spells", {})
	if sp is Dictionary:
		game.spells.from_dict(sp)
	var g = d.get("grid", [])
	if g is Array and g.size() == Board.ROWS:
		for r in Board.ROWS:
			var row = g[r]
			for c in Board.COLS:
				if row[c] == null:
					game.board.grid[r][c] = null
				else:
					game.board.grid[r][c] = _block_from_dict(game.board, row[c])
	game.board.sobek.from_dict(d.get("sobek", {}))
	if not game.spells.is_hungry_wave_active():
		game.board.sobek.end_wave()
	var nr = d.get("next_row", [])
	if nr is Array and nr.size() == Board.COLS:
		var arr := []
		for v in nr:
			arr.append(int(v))
		game.board.next_row = arr
	var ns = d.get("next_seeds", [])
	if ns is Array and ns.size() == Board.COLS:
		var arr2 := []
		for v in ns:
			arr2.append(int(v))
		game.board.next_seeds = arr2
	game.board.types = int(d.get("types", game.board.types))
	game.board.next_coin_col = int(d.get("next_coin_col", -1))
	game.board.coin_gap = int(d.get("coin_gap", -1))
	game.board.rise_offset = float(d.get("rise_offset", 0.0))
	game.board.rise_pause = float(d.get("rise_pause", 0.0))
	game.board.walk_stop = float(d.get("walk_stop", 0.0))
	game.board.walk_window = float(d.get("walk_window", 0.0))
	game.board.grace = float(d.get("grace", 0.0))
	game.board.chain = maxi(1, int(d.get("chain", 1)))
	var hist = d.get("history", [])
	if hist is Array:
		game.board.destroyed_history = []
		for rec in hist:
			if rec is Dictionary:
				game.board.destroyed_history.append({"t": int(rec.get("t", 0)), "sp": String(rec.get("sp", ""))})
		while game.board.destroyed_history.size() > Board.HISTORY_MAX:
			game.board.destroyed_history.pop_front()
	game.board.top_wrap = game.spells.is_wrap_active()
	game.board.drumming_active = game.spells.is_drumming_active()
	if game.has_method("_sync_swap_flags"):
		game._sync_swap_flags()
	# a run closed in the middle comes back without the rhythm mini-game (hits are in the blocks); the entrance and the
	# 3-2-1 start the board when they end
	if game.get("rhythm_game") != null:
		game.set("rhythm_game", null)
		game.set("rhythm_hits", 0)
		game.board.running = true
	_restore_rng(game.board.rng, d.get("board_rng", []))
	_restore_rng(game.rng_relics, d.get("relic_rng", []))
	_restore_rng(game.rng_coins, d.get("coin_rng", []))
	_restore_rng(game.rng_curses, d.get("curse_rng", []))
	var rew = d.get("rewards", {})
	if rew is Dictionary and not (rew as Dictionary).is_empty():
		game.rewards.from_dict(rew)
	game.board.row_no = int(d.get("row_no", game.board.row_no))
	game.board.start_drawn_rows()
	var drawn = d.get("drawn_rows", [])
	if drawn is Array and drawn.size() == 2:
		game.board.drawn_rows = drawn.map(func(two): return two.map(func(row): return row.map(func(t): return int(t))))
	game.tower_alarm.hold = true      # a run saved while the top rows burst: the warning waits for them to settle
	var ct = d.get("counters", {})
	if ct is Dictionary:
		for k in COUNTER_I:
			game.set(k, int(ct.get(k, game.get(k))))
		for k in COUNTER_F:
			game.set(k, float(ct.get(k, game.get(k))))
		for k in COUNTER_B:
			game.set(k, bool(ct.get(k, game.get(k))))
		game.seq_level = int(ct.get("seq_level", game.seq_level))
		game.seq_forgiven = bool(ct.get("seq_forgiven", false))
		game.run_gold = int(ct.get("run_gold", game.run_gold))
		game.apep_next_count = int(ct.get("apep_next_count", game.apep_next_count))
		game.mummy_next_count = int(ct.get("mummy_next_count", game.mummy_next_count))
		game.ink_next_count = int(ct.get("ink_next_count", game.ink_next_count))
		game.board.ink_clock = float(ct.get("ink_clock", 0.0))
		restore_board_flags(game.board, ct)
		game.boss_last_curse = String(ct.get("boss_last_curse", ""))
		game.boss_last_drawn = String(ct.get("boss_last_drawn", game.boss_last_curse))
		game.board.doom_armed = bool(ct.get("doom_armed", false))
		game.board.doom_left = int(ct.get("doom_left", 0))
		game.board.doom_t = float(ct.get("doom_t", 0.0))
		for k in BOARD_RA:
			game.board.set(k, type_convert(ct.get(k, BOARD_RA[k]), typeof(BOARD_RA[k])))
		for k in BOARD_SET:
			game.board.set(k, type_convert(ct.get(k, BOARD_SET[k]), typeof(BOARD_SET[k])))
		game.board.signal_cur = _arr_cell(d.get("set_signal_cur", null))
		game.board.signal_queue = []
		var sq = d.get("set_signal_queue", [])
		if sq is Array:
			for v in sq:
				game.board.signal_queue.append(_arr_cell(v))
		game.board.order_cells = []
		var oc = d.get("set_order_cells", [])
		if oc is Array:
			for v in oc:
				game.board.order_cells.append(_arr_cell(v))
		game.board.reacquire_set_blocks()
		game.board.last_match_weak_share = 0.0
		game.board.last_match_order_points = 0
		var hs = d.get("horus", {})
		if not (hs is Dictionary) or (hs as Dictionary).is_empty():
			var flat := {}
			for hk in ["horus_cross_bar", "horus_cross_t", "horus_yank_pairs", "horus_yank_t", "horus_doll_cell",
					"horus_doll_t", "horus_doll_strings", "horus_doll_taps", "horus_snare_ends", "horus_snare_mid",
					"horus_snare_t", "horus_taut_pairs", "horus_pull_bonus_pending"]:
				if d.has(hk):
					flat[hk.trim_prefix("horus_")] = d[hk]
			if not flat.has("cross_cells") and d.has("horus_cross_a") and d.has("horus_cross_b"):
				flat["cross_cells"] = [d.get("horus_cross_a"), d.get("horus_cross_b")]
			hs = flat
		game.board.horus_restore_state(hs if hs is Dictionary else {})
		game.board.last_match_puppet_points = 0
		game.board.last_match_snare_points = 0
		game.board.last_match_pull_mult = 1.0
	if not d.has("boss"):
		# a save from before the "boss" key: an Endless boss phase still to be beaten resumes the god's Journey rival
		if game.stage.is_empty() and not game.daily and Journey.boss_trials \
				and game.phase > 0 and game.phase % load("res://scripts/boss_fight.gd").ENDLESS_EVERY == 0 and game.boss_beaten != game.phase:
			game.boss_resume = String(Journey.BOSSES.get(game.god_id, ""))
	var fair = d.get("shop", {})
	if fair is Dictionary:
		game.shop.from_dict(fair)
	fair = d.get("cards", {})
	if fair is Dictionary:
		game.cards.from_dict(fair)
	var em = d.get("event_mods", [])
	if em is Array and not em.is_empty():
		game.event_mods = em.map(func(id): return int(id))
		game.start_modifiers(true)
		game.modifiers.from_dict(d.get("modifiers", {}))


static func _restore_rng(rng: RandomNumberGenerator, pair) -> void:
	if pair is Array and pair.size() >= 2:
		rng.seed = String(pair[0]).to_int()
		rng.state = String(pair[1]).to_int()
