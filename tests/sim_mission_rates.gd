extends SceneTree
## Headless simulator of mission metric rates in Endless mode.
## Reuses the player bots of tests/sim_boss_modifiers.gd and tests/sim_sequence_cap.gd, drives the real board,
## spells, first-offered relics, coin blocks and Endless waves faster than real time, and reads the missions' inputs
## from the difference of save.stats keys plus board.blocks_cleared.
## Run: godot --headless --path . -s res://tests/sim_mission_rates.gd -- --fresh [--runs 6] [--minutes 10] [--level median|skilled|both] [--god ra|anubis]

const BoardScript = preload("res://scripts/stone_board.gd")
const SpellCtrl = preload("res://scripts/spells/spell_controller.gd")
const FairDraw = preload("res://scripts/modes/fair_draw.gd")
const DT := 1.0 / 30.0
const RISE_SPR_P1 := 14.0
const SEQ_WINDOW := 2.0
const SEED_BASE := 4000
const THREAT_LEAD_TIME := 10.0
## Human-limited bots from the existing simulators: median = nearest match at 1.2 s with hesitation and mistakes;
## skilled = the planning bot (`--smart`) at 0.8 s, also one move in ten wrong (`--miss 0.1`).
const LEVEL_CFG := {
	"median": {"move": 1.2, "smart": false, "miss": 0.10, "slip": 6, "keep": 7},
	"skilled": {"move": 0.8, "smart": true, "miss": 0.10, "slip": 0, "keep": 7}
}

var save
var data
var runs := 6
var minutes := 10.0
var level_arg := "both"
var god_arg := "ra"

var Missions
var RunTally
var GameScript
var g
var board
var run_tally
var run_god := "ra"
var cfg := {}
var bot_rng := RandomNumberGenerator.new()
var run_active := false
var run_blocks := 0
var run_best_chain := 1
var run_best_seq := 0
var _active_power_score_mult := 1.0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		var x := a[i]
		if x.begins_with("--runs="):
			runs = int(x.trim_prefix("--runs="))
		elif x == "--runs" and i + 1 < a.size():
			runs = int(a[i + 1])
		elif x.begins_with("--minutes="):
			minutes = float(x.trim_prefix("--minutes="))
		elif x == "--minutes" and i + 1 < a.size():
			minutes = float(a[i + 1])
		elif x.begins_with("--level="):
			level_arg = x.trim_prefix("--level=")
		elif x == "--level" and i + 1 < a.size():
			level_arg = a[i + 1]
		elif x.begins_with("--god="):
			god_arg = x.trim_prefix("--god=")
		elif x == "--god" and i + 1 < a.size():
			god_arg = a[i + 1]
	if not (level_arg in ["median", "skilled", "both"]):
		level_arg = "both"
	if not (god_arg in ["ra", "anubis"]):
		god_arg = "ra"
	_go.call_deferred()


func _go() -> void:
	await process_frame
	save = root.get_node("Save")
	data = root.get_node("Data")
	Missions = load("res://scripts/modes/missions.gd")
	RunTally = load("res://scripts/modes/run_tally.gd")
	GameScript = load("res://scripts/game_3d.gd")
	if not ("--fresh" in OS.get_cmdline_user_args()):
		save.path = "user://test_save.json"
		save.run_path = "user://test_run.json"
		save._reset_fields()
	var ach_cb := Callable(root.get_node("Achievements"), "_queue_check")
	if save.stats_changed.is_connected(ach_cb):
		save.stats_changed.disconnect(ach_cb)
	_cap_current_missions()
	var levels: Array = ["median", "skilled"] if level_arg == "both" else [level_arg]
	print("== %d Endless runs per level, %.1f min, god %s, seeds %d..%d" % [runs, minutes, god_arg, SEED_BASE, SEED_BASE + runs - 1])
	for level in levels:
		var rows: Array = []
		for r in runs:
			rows.append(_run_one(String(level), r + 1, SEED_BASE + r))
		print("RATES %s %s" % [level, JSON.stringify(_aggregate(rows))])
	print("RESULT ok")
	quit(0)


## The report path stays fully live, but current mission goals are already capped in memory so the simulator can
## measure what the game sends without writing the profile on every block.
func _cap_current_missions() -> void:
	for kind in ["daily", "weekly"]:
		var ms: Array = Missions.missions(kind)
		if ms.is_empty():
			continue
		var rec: Dictionary = Missions._open(kind, Missions._current_id(kind), ms.size())
		var p: Array = rec["p"]
		for i in ms.size():
			p[i] = int(ms[i].goal)


func _run_one(level: String, index: int, seed_v: int) -> Dictionary:
	cfg = LEVEL_CFG[level]
	run_god = god_arg
	data.waves_dice([str(seed_v)])
	board = BoardScript.new()
	board.radiant_enabled = true
	board.setup(seed_v)
	board.rise_speed = board.CELL / RISE_SPR_P1
	board.running = true
	board.top_wrap = false
	g = GameScript.new(run_god, false, {}, "")
	g.board = board
	g.spells = SpellCtrl.new(run_god)
	g.god_id = run_god
	g.daily = false
	g.stage = {}
	g.pending_run = {}
	g.relics = []
	g.free_retries = 0
	g.score = 0
	g.phase = 1
	g.seq_level = 0
	g.seq_timer = 0.0
	g.chain_peak = 1
	g.max_combo = 0
	g.ad_continue_used = false
	g.upgrade_owed = []
	g.ascension = 0
	g.shop = null
	g.tutorial = null
	g.game_over = false
	g.choosing_upgrade = false
	g.rng_relics.seed = seed_v + GameScript.RELIC_RNG_SALT
	g._recompute_relic_mods()
	run_tally = RunTally.new()
	run_tally.setup(g)
	run_active = true
	run_blocks = 0
	run_best_chain = 1
	run_best_seq = 0
	_active_power_score_mult = 1.0
	board.blocks_cleared.connect(_on_blocks_cleared)
	board.cells_destroyed.connect(_on_cells_destroyed)
	board.coins_cleared.connect(_on_coins_cleared)
	board.move_failed.connect(_on_move_failed)
	board.scales_cracked.connect(func(count: int, _lvl: int): save.stat_add("scales_cracked", count))
	run_tally._process(0.0)
	bot_rng.seed = seed_v + 9176
	var before: Dictionary = save.stats.duplicate(true)
	var limit := minutes * 60.0
	var t_sim := 0.0
	var move_t := 1.0
	var phase5 := -1
	var phase10 := -1
	var waves := {
		"apep_t": 30.0, "apep_interval": 36.0, "apep_next": 1, "apep_armed": false,
		"mummy_t": 22.0, "mummy_interval": 30.0, "mummy_next": 1,
		"sand_t": 30.0, "sand_interval": 32.0, "sand_next": 1, "sand_armed": false,
		"seal_t": 38.0, "seal_interval": 46.0, "seal_next": 1,
		"ink_t": 40.0, "ink_interval": 50.0, "ink_next": 1,
		"metal_t": 60.0, "metal_interval": 60.0, "metal_next": 0,
		"chameleon_t": 36.0, "chameleon_interval": 48.0, "chameleon_next": 1
	}
	while t_sim < limit and not board.over:
		t_sim += DT
		board.top_wrap = g.spells.is_wrap_active()
		board.step(DT)
		if board.over:
			if int(g.free_retries) > 0:
				g.free_retries -= 1
				board.revive()
			else:
				break
		_update_sequence(DT)
		g.spells.tick(DT, DT)
		board.top_wrap = g.spells.is_wrap_active()
		if not board._board_settling() and not board.over and board.seal_count() == 0:
			_cast_ready_spell()
		_step_waves(t_sim, DT, waves)
		if not board.push_active and not board._board_settling() and _tallest() < int(cfg.keep):
			board.raise_now()          # a person pulls the stack up when there is little left to match
		move_t -= DT
		if move_t <= 0.0 and not board._board_settling() and not board.over:
			move_t = float(cfg.move)
			if bot_rng.randf() < float(cfg.miss) and _wrong_move():
				pass
			elif bool(cfg.smart):
				_smart()
			else:
				_move()
			if int(cfg.slip) > 0 and bot_rng.randi_range(1, int(cfg.slip)) == 1:
				move_t = SEQ_WINDOW + 0.3
		if phase5 < 0 and t_sim >= 300.0:
			phase5 = g.phase
		if phase10 < 0 and t_sim >= 600.0:
			phase10 = g.phase
		run_tally._process(DT)
	run_active = false
	var mins := maxf(0.001, t_sim / 60.0)
	if phase5 < 0:
		phase5 = g.phase
	if phase10 < 0:
		phase10 = g.phase
	var matches := _delta(before, "matches")
	var cleared := 0
	for sym in data.SYMBOLS:
		cleared += _delta(before, "cleared_" + String(sym))
	var one_symbol := float(cleared) / float(data.SYMBOLS.size())
	var spells_cast := 0
	for k in save.stats.keys():
		var ks := String(k)
		if ks.begins_with("spell_cast_"):
			spells_cast += _delta(before, ks)
	var coins := _delta(before, "coin_blocks")
	var relics := _delta(before, "relics_picked")
	var phases := maxi(0, g.phase - 1)
	print("RUN %s %d god=%s seed=%d minutes=%.2f phase=%d phases=%d score=%d matches=%d blocks=%d one_symbol=%.2f spells=%d coins=%d relics=%d best_seq=%d best_chain=%d perfect=null" % [
		level, index, run_god, seed_v, mins, g.phase, phases, g.score, matches, run_blocks, one_symbol, spells_cast, coins, relics,
		run_best_seq, run_best_chain])
	var out := {
		"matches": float(matches) / mins,
		"blocks": float(run_blocks) / mins,
		"one_symbol": one_symbol / mins,
		"score": float(g.score) / mins,
		"spells": float(spells_cast) / mins,
		"coins": float(coins) / mins,
		"relics": float(relics) / mins,
		"phases": float(phases) / mins,
		"phase_at_5": phase5,
		"phase_at_10": phase10,
		"best_seq": run_best_seq,
		"best_chain": run_best_chain,
		"minutes_survived": mins
	}
	board.free()
	run_tally.free()
	g.free()
	board = null
	run_tally = null
	g = null
	return out


func _delta(before: Dictionary, key: String) -> int:
	return int(save.stats.get(key, 0)) - int(before.get(key, 0))


func _aggregate(rows: Array) -> Dictionary:
	var out := {}
	for key in ["matches", "blocks", "one_symbol", "score", "spells", "coins", "relics", "phases"]:
		var sum := 0.0
		for r in rows:
			sum += float((r as Dictionary).get(key, 0.0))
		out[key] = snappedf(sum / maxf(1.0, float(rows.size())), 0.01)
	out["perfect"] = null
	out["phase_at_5"] = _median(_column(rows, "phase_at_5"))
	out["phase_at_10"] = _median(_column(rows, "phase_at_10"))
	out["best_seq"] = _median(_column(rows, "best_seq"))
	out["best_chain"] = _median(_column(rows, "best_chain"))
	out["minutes_survived"] = snappedf(_median(_column(rows, "minutes_survived")), 0.01)
	return out


func _column(rows: Array, key: String) -> Array:
	var out: Array = []
	for r in rows:
		out.append(float((r as Dictionary).get(key, 0.0)))
	return out


func _median(vals: Array) -> float:
	if vals.is_empty():
		return 0.0
	vals.sort()
	var n := vals.size()
	if n % 2 == 1:
		return float(vals[n / 2])
	return (float(vals[n / 2 - 1]) + float(vals[n / 2])) / 2.0


func _seq_window() -> float:
	return clampf(SEQ_WINDOW + float(g.relic_mods.get("seq_bonus", 0.0)), SEQ_WINDOW, data.SEQ_WINDOW_MAX)


func _update_sequence(delta: float) -> void:
	if g.seq_level <= 0:
		return
	if board.move_pending():
		if board.drag_carrying() and g.spells.aiming_spell == "":
			g.seq_timer = maxf(0.001, g.seq_timer - delta)
		return
	if g.spells.aiming_spell != "":
		return
	g.seq_timer = maxf(0.0, g.seq_timer - delta)
	if g.seq_timer <= 0.0:
		g.seq_level = 0
		g.seq_timer = 0.0


func _on_move_failed() -> void:
	if not run_active:
		return
	if g.seq_level > 0:
		g.seq_level = 0
		g.seq_timer = 0.0


func _on_blocks_cleared(count: int, chain_level: int, from_power: bool, _center: Vector2, _symbol: int) -> void:
	if not run_active:
		return
	run_blocks += count
	run_best_chain = maxi(run_best_chain, chain_level)
	var seq_hit: bool = board.last_clear_from_move and not from_power
	var seq_mult := 1
	if seq_hit:
		var seq_open: bool = g.seq_level > 0 and g.seq_timer > 0.0
		if not (seq_open and board.last_clear_same_move):
			g.seq_level = (g.seq_level + 1) if seq_open else 1
		save.stat_max("seq_best", g.seq_level)
		run_tally.report_best("seq", g.seq_level)
		g.seq_timer = _seq_window()
		run_best_seq = maxi(run_best_seq, g.seq_level)
		seq_mult = data.seq_mult(g.seq_level)
	if chain_level >= 2 and g.seq_level > 0 and bool(g.relic_mods.get("echo_sistrum", false)):
		g.seq_timer = _seq_window()
	var pts := float(count * 10)
	if count > 3:
		pts += float((count - 3) * 30) * (1.0 + float(g.relic_mods.get("combo_mult", 0.0)))
	if chain_level >= 2:
		var chain_bonus_mult := float(g.relic_mods.get("chain_bonus_mult", 1.0))
		pts += float(50 * chain_level * chain_level) * (1.0 + float(g.relic_mods.get("chain_mult", 0.0))) * chain_bonus_mult
	pts *= 1.0 + float(g.relic_mods.get("score_mult", 0.0))
	if from_power:
		pts *= data.UNIT_DESTROY_SCORE_MULT * _active_power_score_mult
	elif g.spells.divine_light_left > 0.0:
		pts *= 2.0 if g.spells.is_divine_gilded() else 1.5
	if seq_mult > 1:
		pts *= float(seq_mult)
	g.score += int(round(pts))
	g.chain_peak = maxi(g.chain_peak, chain_level)
	g.max_combo = maxi(g.max_combo, count)
	if not from_power:
		save.stat_max("chain_best_" + run_god, chain_level)
		save.stat_max("combo_best_" + run_god, count)
	_check_phase()
	_check_upgrade_milestone()


func _on_cells_destroyed(_count: int, symbol_counts: Dictionary, radiant_counts: Dictionary, source_spell: String,
		is_true_match: bool, _center: Vector2) -> void:
	if not run_active:
		return
	for sym in symbol_counts:
		var s := int(sym)
		if s >= 0 and s < data.SYMBOLS.size():
			var amount := int(symbol_counts[sym])
			save.stat_add("cleared_" + String(data.SYMBOLS[s]), amount)
			run_tally.symbol_cleared(String(data.SYMBOLS[s]), amount)
	g.spells.add_charge_from_clear(symbol_counts, radiant_counts, source_spell, is_true_match)


func _on_coins_cleared(cells: Array) -> void:
	if not run_active:
		return
	for _cell in cells:
		save.stat_add("coin_blocks", 1)
		run_tally.report("coins", 1)


func _check_phase() -> void:
	var next: int = g.phase
	while g.score >= data.phase_start_points(next + 1):
		next += 1
	if next == g.phase:
		return
	var entered: int = next - g.phase
	g.phase = next
	board.types = 6 if g.phase >= data.LOTUS_PHASE else 5
	g._apply_rise()
	for _i in entered:
		_take_first_relic()


func _take_first_relic() -> void:
	var offer: Array = g._roll_relic_offer()
	var id := ""
	for x in offer:
		if String(x) != "":
			id = String(x)
			break
	if id == "":
		return
	g.relics.append(id)
	save.stat_add("relics_picked")
	run_tally.report("relics", 1)
	save.stat_max("relic_seen_" + id, 1)
	var m: Dictionary = data.relic(id).mods
	if m.has("power_now"):
		for sid in g.spells.order:
			if g.spells.spells.has(sid):
				g.spells.spells[sid].charge = minf(100.0, float(g.spells.spells[sid].charge) + float(m["power_now"]))
	if m.has("free_retry"):
		g.free_retries += int(m["free_retry"])
	g._recompute_relic_mods()
	g._apply_rise()


func _check_upgrade_milestone() -> void:
	while g.score >= g.spells.next_upgrade_score and not g.spells.eligible_upgrades().is_empty():
		var eligible: Array = g.spells.check_upgrade_milestone(g.score)
		if eligible.is_empty():
			break
		var drawn: Dictionary = FairDraw.upgrades(g.rng_relics, eligible, g.upgrade_owed)
		g.upgrade_owed = drawn.owed
		var picks: Array = drawn.picks
		if picks.is_empty():
			break
		g.spells.upgrade_spell(String(picks[0]))


func _cast_ready_spell() -> bool:
	for sid in g.spells.order:
		var id := String(sid)
		if g.spells.is_ready(id) and _cast_spell(id):
			return true
	return false


func _cast_spell(sid: String) -> bool:
	match sid:
		"line_cut":
			var cells := _line_cut_cells()
			if cells.is_empty() or not g.spells.begin_aim(sid):
				return false
			_active_power_score_mult = 1.35 if g.spells.get_level(sid) >= 3 else 1.0
			g.spells.cast_line_cut(board, cells)
			_active_power_score_mult = 1.0
			return true
		"sun_beam":
			if not g.spells.begin_aim(sid):
				return false
			g.spells.cast_sun_beam(board, _sun_beam_col())
			return true
		"divine_light":
			if not g.spells.begin_aim(sid):
				return false
			g.spells.cast_divine_light(board)
			return true
		"light_burst":
			if not g.spells.begin_aim(sid):
				return false
			g.spells.cast_light_burst(board)
			return true
		"mummy_path":
			var picks := _mummy_picks()
			if picks.is_empty() or not g.spells.begin_aim(sid):
				return false
			g.spells.cast_mummy_path(board, picks)
			return true
		"linen_wrap":
			if not g.spells.begin_aim(sid):
				return false
			g.spells.cast_linen_wrap(board)
			board.top_wrap = true
			return true
		"ankh_return":
			if not _ankh_has_choices() or not g.spells.begin_aim(sid):
				return false
			var choices: Array = g.spells.begin_ankh_choose(board)
			if choices.is_empty():
				return true
			g.spells.ankh_pick_choice(0)
			var dst := _ankh_dest()
			if dst.x >= 0:
				g.spells.ankh_place(board, dst)
			else:
				g.spells.cancel_ankh()
			return true
		"duat_flames":
			if not g.spells.begin_aim(sid):
				return false
			g.spells.cast_duat_flames(board)
			return true
	return false


func _line_cut_cells() -> Array:
	var best_row := -1
	var best_n := 0
	for r in range(board.ROWS - 1, -1, -1):
		var n := 0
		for c in board.COLS:
			var b = board.grid[r][c]
			if b != null and b.s == board.S.IDLE:
				n += 1
		if n > best_n:
			best_n = n
			best_row = r
	if best_row < 0 or best_n < 3:
		return []
	var out: Array = []
	for c in board.COLS:
		var b = board.grid[best_row][c]
		if b != null and b.s == board.S.IDLE:
			out.append(Vector2i(c, best_row))
	return out


func _sun_beam_col() -> int:
	var best := 0
	var best_n := -1
	for col in board.COLS:
		var info: Dictionary = g.spells.sun_beam_cols(col)
		var seen := {}
		var n := 0
		for c in info["cols"]:
			var ci := int(c)
			seen[ci] = true
			for r in board.ROWS:
				var b = board.grid[r][ci]
				if b != null and b.s == board.S.IDLE:
					n += 1
		if bool(info["bottom_row"]):
			for c in board.COLS:
				if not seen.has(c):
					var b = board.grid[board.ROWS - 1][c]
					if b != null and b.s == board.S.IDLE:
						n += 1
		if n > best_n:
			best_n = n
			best = col
	return clampi(best, 0, board.COLS - 1)


func _mummy_picks() -> Array:
	var want: int = g.spells.mummy_target_count()
	var out: Array = []
	for r in range(board.ROWS - 1, -1, -1):
		for c in board.COLS:
			if out.size() >= want:
				return out
			var p := Vector2i(c, r)
			if board.can_mummy_target(p):
				out.append(p)
	return out


func _ankh_has_choices() -> bool:
	var def: Dictionary = data.spell_def("ankh_return")
	var lv: int = g.spells.get_level("ankh_return")
	return not board.recent_destroyed(int(def["history"][lv - 1]), bool(def["specials"][lv - 1])).is_empty()


func _ankh_dest() -> Vector2i:
	for r in range(board.ROWS - 1, -1, -1):
		for c in board.COLS:
			var b = board.grid[r][c]
			if b != null and b.s == board.S.IDLE and b.fy >= 0.0 and String(b.sp) != "mummy" \
					and String(b.sp) != "scale" and String(b.sp) != "sand" and String(b.sp) != "seal" \
					and String(b.sp) != "ink" and String(b.sp) != "metal":
				return Vector2i(c, r)
	return Vector2i(-1, -1)


func _step_waves(t_now: float, delta: float, w: Dictionary) -> void:
	if g.phase >= data.APEP_FIRST_LEVEL:
		if not bool(w["apep_armed"]):
			w["apep_armed"] = true
			w["apep_next"] = data.apep_count_for_phase(g.phase)
		w["apep_t"] = float(w["apep_t"]) - delta
		if float(w["apep_t"]) <= 0.0:
			w["apep_interval"] = data.apep_interval_for_phase(g.phase)
			w["apep_t"] = float(w["apep_interval"])
			board.drop_scales(int(w["apep_next"]))
			w["apep_next"] = data.apep_count_for_phase(g.phase)
	if data.mummy_wave_active(g.phase, t_now):
		w["mummy_t"] = float(w["mummy_t"]) - delta
		if float(w["mummy_t"]) <= 0.0:
			w["mummy_interval"] = data.mummy_interval_for_phase(g.phase)
			w["mummy_t"] = float(w["mummy_interval"])
			board.drop_mummies(int(w["mummy_next"]))
			w["mummy_next"] = data.mummy_count_for_phase(g.phase)
	if data.sand_wave_active(g.phase, t_now):
		if not bool(w["sand_armed"]):
			w["sand_armed"] = true
			w["sand_next"] = data.sand_count_for_phase(g.phase)
		w["sand_t"] = float(w["sand_t"]) - delta
		if float(w["sand_t"]) <= 0.0:
			w["sand_interval"] = data.sand_interval_for_phase(g.phase)
			w["sand_t"] = float(w["sand_interval"])
			board.drop_sand(int(w["sand_next"]))
			w["sand_next"] = data.sand_count_for_phase(g.phase)
	if data.seal_wave_active(g.phase, t_now):
		w["seal_t"] = float(w["seal_t"]) - delta
		if float(w["seal_t"]) <= 0.0:
			w["seal_interval"] = data.seal_interval_for_phase(g.phase)
			w["seal_t"] = float(w["seal_interval"])
			board.drop_seal(int(w["seal_next"]))
			w["seal_next"] = data.seal_count_for_phase(g.phase)
	if data.ink_wave_active(g.phase, t_now):
		w["ink_t"] = float(w["ink_t"]) - delta
		if float(w["ink_t"]) <= 0.0:
			w["ink_interval"] = data.ink_interval_for_phase(g.phase)
			w["ink_t"] = float(w["ink_interval"])
			board.drop_ink(int(w["ink_next"]))
			w["ink_next"] = data.ink_count_for_phase(g.phase)
	if data.metal_wave_active(g.phase, t_now):
		w["metal_t"] = float(w["metal_t"]) - delta
		if float(w["metal_t"]) <= THREAT_LEAD_TIME and int(w["metal_next"]) <= 0:
			w["metal_next"] = data.metal_count_for_phase(g.phase)
		if float(w["metal_t"]) <= 0.0:
			w["metal_interval"] = data.metal_interval_for_phase(g.phase)
			w["metal_t"] = float(w["metal_interval"])
			board.drop_metal(int(w["metal_next"]))
			w["metal_next"] = 0
	if data.chameleon_wave_active(g.phase, t_now):
		w["chameleon_t"] = float(w["chameleon_t"]) - delta
		if float(w["chameleon_t"]) <= 0.0:
			w["chameleon_interval"] = data.chameleon_interval_for_phase(g.phase)
			w["chameleon_t"] = float(w["chameleon_interval"])
			board.drop_chameleon(int(w["chameleon_next"]))
			w["chameleon_next"] = data.chameleon_count_for_phase(g.phase)


# ---- Bots copied and adapted from tests/sim_boss_modifiers.gd and tests/sim_sequence_cap.gd ----

func _hopeful(row: Array, r: int) -> bool:
	for c in 6:
		var x = row[c]
		if x == null:
			continue
		if _same(x, row[c + 1] if c < 5 else null, row[c + 2] if c < 4 else null):
			return true
		var col := []
		for k in range(-2, 3):
			col.append(x if k == 0 else (board.grid[r + k][c] if r + k >= 0 and r + k < 12 else null))
		if _same(col[0], col[1], x) or _same(col[1], x, col[3]) or _same(x, col[3], col[4]):
			return true
	return false


func _same(x, y, z) -> bool:
	if x == null or y == null or z == null:
		return false
	var t := -1
	for k in [x, y, z]:
		if k.sp in ["wild", "ink"]:
			continue
		if t >= 0 and int(k.t) != t:
			return false
		t = int(k.t)
	return true


func _try(r: int, c: int, r2: int, c2: int) -> bool:
	var x = board.grid[r][c]
	var y = board.grid[r2][c2]
	if x == null or y == null or x.s != 0 or y.s != 0 or x.sp == "metal" or y.sp == "metal" \
			or not board._swappable(x) or not board._swappable(y):
		return false
	board.grid[r][c] = y
	board.grid[r2][c2] = x
	var ok: bool = not board.find_matches().is_empty()
	board.grid[r][c] = x
	board.grid[r2][c2] = y
	return ok


func _move() -> void:
	if _level(9):
		return
	for dist in range(1, 6):
		for r in 12:
			for c in 6 - dist:
				var row: Array = board.grid[r]
				var free := true
				for k in range(c, c + dist):
					free = free and row[k] != null and row[k + 1] != null and board.can_swap(r, k)
				if not free:
					continue
				for back in [false, true]:
					var moved := row.duplicate()
					if back:
						moved.insert(c, moved.pop_at(c + dist))
					else:
						moved.insert(c + dist, moved.pop_at(c))
					var ok := _hopeful(moved, r)
					if ok:
						board.grid[r] = moved
						ok = not board.find_matches().is_empty()
						board.grid[r] = row
					if ok:
						for k in dist:
							board.try_swap(r, c + dist - 1 - k if back else c + k)
						return
	for r in 12:
		for c in 6:
			var x = board.grid[r][c]
			if x != null and float(x.bound) <= 0.0 and x.sp in ["mummy", "seal", "scale"]:
				for i in 5:
					if x.sp == "mummy":
						board.tap_mummy(Vector2i(c, r))
					elif x.sp == "seal":
						board.tap_seal(Vector2i(c, r))
					else:
						board.tap_rock(Vector2i(c, r))
				return
	_level(0)


func _symbols() -> PackedInt32Array:
	var m := PackedInt32Array()
	for r in 12:
		for c in 6:
			var x = board.grid[r][c]
			if x == null:
				m.append(-1)
			elif x.sp in ["mummy", "scale", "seal"]:
				m.append(-2)
			else:
				m.append(int(x.t))
	return m


func _drags(m: PackedInt32Array, real: bool) -> Array:
	var out := []
	for r in 12:
		for c in 6:
			if m[r * 6 + c] < 0:
				continue
			for dir in [-1, 1]:
				var x: int = c
				while x + dir >= 0 and x + dir < 6:
					var l: int = mini(x, x + dir)
					if m[r * 6 + x + dir] == -2 or (real and not board.can_swap(r, l)):
						break
					var hole: bool = m[r * 6 + x + dir] == -1
					x += dir
					out.append([r, c, x])
					if hole:
						break
	return out


func _play(m0: PackedInt32Array, mv: Array) -> Array:
	var m := m0.duplicate()
	var x: int = int(mv[1])
	while x != int(mv[2]):
		var d: int = signi(int(mv[2]) - x)
		var i: int = int(mv[0]) * 6 + x
		var keep := m[i]
		m[i] = m[i + d]
		m[i + d] = keep
		x += d
	var total := 0
	for step in 6:
		for c in 6:
			var w := 11
			for r in range(11, -1, -1):
				var v := m[r * 6 + c]
				if v != -1:
					m[r * 6 + c] = -1
					m[w * 6 + c] = v
					w -= 1
		var gone := {}
		for r in 12:
			for c in 6:
				var v := m[r * 6 + c]
				if v < 0:
					continue
				if c < 4 and m[r * 6 + c + 1] == v and m[r * 6 + c + 2] == v:
					for k in 3:
						gone[r * 6 + c + k] = true
				if r < 10 and m[(r + 1) * 6 + c] == v and m[(r + 2) * 6 + c] == v:
					for k in 3:
						gone[(r + k) * 6 + c] = true
		if gone.is_empty():
			break
		total += gone.size() * (step + 1)
		for i in gone:
			m[i] = -1
	return [m, total]


func _smart() -> void:
	var m := _symbols()
	var moves := _drags(m, true)
	var best := 0.0
	var pick: Array = []
	var after := []
	for mv in moves:
		var n := _play(m, mv)
		after.append(n[0])
		if float(n[1]) > best:
			best = float(n[1])
			pick = mv
	if pick.is_empty():
		for r in 12:
			for c in 6:
				var x = board.grid[r][c]
				if x != null and x.sp in ["mummy", "scale", "seal"] and float(x.bound) <= 0.0:
					for i in 5:
						if x.sp == "mummy":
							board.tap_mummy(Vector2i(c, r))
						elif x.sp == "scale":
							board.tap_rock(Vector2i(c, r))
						else:
							board.tap_seal(Vector2i(c, r))
					return
		for i in moves.size():
			if absi(int(moves[i][2]) - int(moves[i][1])) > 1:
				continue
			for mv in _drags(after[i], false):
				var v := float(_play(after[i], mv)[1])
				if v > best:
					best = v
					pick = moves[i]
	if pick.is_empty():
		if not board.row_occupied(4):
			board.raise_now()
		else:
			_level(0)
		return
	board.press(board.cell_center(Vector2i(int(pick[1]), int(pick[0]))))
	board.drag(board.cell_center(Vector2i(int(pick[2]), int(pick[0]))))
	board.release()


func _wrong_move() -> bool:
	for i in 20:
		var r: int = board.rng.randi_range(0, 11)
		var c: int = board.rng.randi_range(0, 4)
		if board.grid[r][c] != null and board.grid[r][c + 1] != null and not _try(r, c, r, c + 1) and board.try_swap(r, c):
			return true
	return false


func _level(min_h: int) -> bool:
	var h := []
	for c in 6:
		h.append(0 if board.column_top(c) < 0 else 12 - board.column_top(c))
	var top: int = h.find(h.max())
	if h[top] < min_h:
		return false
	for d in [-1, 1]:
		var q: int = top + d
		if q >= 0 and q < 6 and h[q] <= h[top] - 2 and board.try_swap(12 - h[top], mini(top, q)):
			return true
	return false


func _tallest() -> int:
	var h := 0
	for c in 6:
		h = maxi(h, 0 if board.column_top(c) < 0 else 12 - board.column_top(c))
	return h
