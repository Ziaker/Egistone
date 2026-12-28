extends Node
## Puzzle modifiers of the daily event (GDD §8.2): rules that change how the board behaves, 1 to 3 per event. Created by
## game_3d when `event_mods` is not empty; the event itself (date, seed, god, draw) is scripts/modes/daily_event.gd.
## The rules live here, on top of the board; what the player sees of them is scripts/fx/modifier_fx.gd (the stones themselves
## tremble, turn and take the new material). `--mods=1,5` on the command line switches them on in any run.
##
## Luck: each modifier draws from its own generator, seeded with the board of the run. The n-th match of the event has the same
## luck for everyone (what is drawn out of the blocks of the player spends a die of its own: `_die`), and the rows that rise are
## the same with any set.

const Cli = preload("res://scripts/util/cli.gd")
const Fx = preload("res://scripts/fx/modifier_fx.gd")

const IDS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 19]
const RNG_SALT := 104729
const METAL_EVERY := 10.0        # s, modifier 1
const ROW_EVERY := 20.0          # s, modifier 5
const ROW_METAL_DURATION := 15.0 # s, modifier 5: the row returns to normal after this time
const ROW_MIN := 4               # blocks a row needs for modifiers 5 and 12
const MATCH_CHANCE := 0.3        # modifiers 6, 8 and 9
const WARN := 0.6                # s a block trembles and heats before modifiers 1, 4, 5 and 12 change it
const SWEEP := 0.05              # s between neighbours of a row (or of the five blocks) that change together
const SCRAMBLE := 5              # blocks of modifier 4
const WAVE_FACTOR := 2           # modifier 7: waves this many times as often, with this many times the blocks
const WAVES := ["mummy", "sand", "seal", "metal", "apep"]   # ink is a special block, not a negative one
const RETRY := 0.5              # s until modifiers 1 and 5 look again for a change that leaves the player a move
const CAST_REST := 0.25          # s after a spell landed before the board answers to it
const CAST_LIMIT := 4.0          # s it waits at most for the board to settle
## What modifier 4 can turn a block into ("" = a plain block of another symbol).
const KINDS := ["", "sand", "metal", "mummy", "seal", "scale", "gold", "coin", "radiant", "ink", "wild"]

## Pairs that never fall together: 1 with 5 (metal by the clock), 13 with 14, 8 with 9, 6 with 19 (a raise on a stopped
## stack), 5 with 12 (two row-to-metal effects); and at most one of the three that answer to a cast when the spells are
## drawn (3).
const NEVER := [[1, 5], [13, 14], [8, 9], [6, 19], [5, 12]]
const ON_CAST := [4, 12, 15]

var game
var board
var ids: Array = []
var fx: Fx
var rngs := {}
var metal_clock := 0.0
var row_clock := 0.0
var counted_move := 0          # board.move_serial of the last move whose match was counted
var shuffle_due := false       # 2: the sequence window has a match to answer to
var raises := 0                # 6
var casts := 0                 # 4 / 12 / 15: casts still to be answered
var cast_t := 0.0
var drawn_phase := 0           # 3: phase the current spells were drawn for
var seating := false           # 3: the cards are turning and the new spells have not sat down yet
var jobs: Array = []           # blocks about to change: {uid, to, sym (-1 = the one it has then), t (s left), only_plain, row_metal}
var waves := {}                # 7: what the wave clocks showed in the last frame
var row_reverts := {}          # 5: uid -> {uid, t_left, old} state before the row turned into metal
var seq_goal_phase := 0        # 19: phase the sequence goal clock belongs to
var seq_goal_t := 0.0          # 19: seconds left to reach the target sequence


## True when these modifiers can be drawn together (`boss`: in a boss fight, where some would make it impossible).
static func can_join(set_ids: Array, boss := false) -> bool:
	for pair in NEVER:
		if pair[0] in set_ids and pair[1] in set_ids:
			return false
	if 3 in set_ids and set_ids.filter(func(id): return id in ON_CAST).size() > 1:
		return false
	return not boss or _fair_fight(set_ids)


static func _fair_fight(set_ids: Array) -> bool:
	if 7 in set_ids:
		return false
	# only red mummies are faster: the walking ones of 8 are the player's and keep their pace
	if (13 in set_ids or 14 in set_ids) and not (4 in set_ids or 9 in set_ids):
		return false
	return true


## The modifiers asked for on the command line (tests and films): `--mods=1,5`.
static func from_args() -> Array:
	for a in Cli.user_args():
		if a.begins_with("--mods="):
			var out := []
			for part in a.trim_prefix("--mods=").split(",", false):
				if part.is_valid_int() and int(part) in IDS and not int(part) in out:
					out.append(int(part))
			return out
	return []


func setup(p_game, p_ids: Array, resumed := false) -> void:
	game = p_game
	board = game.board
	ids = p_ids
	fx = Fx.new()
	add_child(fx)
	fx.setup(game)
	for id in ids:
		var g := RandomNumberGenerator.new()
		g.seed = int(game.board_seed) + RNG_SALT * int(id)
		rngs[int(id)] = g
	counted_move = board.move_serial - (1 if board.move_pending() else 0)
	board.allow_diagonal_swap = 10 in ids
	board.allow_vertical_swap = 11 in ids
	board.freeze_rise = 19 in ids
	board.mummy_speed = 4.0 if 14 in ids else (2.0 if 13 in ids else 1.0)
	board.blocks_cleared.connect(_on_cleared)
	board.mummy_wrapped.connect(fx.red_mummy_ready)
	if 19 in ids:
		seq_goal_phase = maxi(1, int(game.phase) if game != null else 1)
		seq_goal_t = seq_goal_total()
	else:
		seq_goal_phase = 0
		seq_goal_t = 0.0
	if 7 in ids:
		if not resumed:
			_first_waves()
		_read_waves()
	if 3 in ids and not resumed:
		_draw_spells()   # the first phase too, before anything is seen


## Hands the board back as it was (a new set takes over, or none).
func leave() -> void:
	board.allow_diagonal_swap = false
	board.allow_vertical_swap = false
	board.freeze_rise = false
	board.mummy_speed = 1.0
	board.blocks_cleared.disconnect(_on_cleared)
	board.mummy_wrapped.disconnect(fx.red_mummy_ready)


func has(id: int) -> bool:
	return id in ids


func seq_goal_active() -> bool:
	return 19 in ids


func seq_goal_target() -> int:
	return mini(10, 1 + maxi(1, int(game.phase) if game != null else 1))


func seq_goal_total() -> float:
	return maxf(5.0, 21.0 - float(maxi(1, int(game.phase) if game != null else 1)))


func seq_goal_left() -> float:
	return seq_goal_t


func reset_seq_goal_timer() -> void:
	if seq_goal_active():
		seq_goal_phase = maxi(1, int(game.phase) if game != null else 1)
		seq_goal_t = seq_goal_total()


func _rng(id: int) -> RandomNumberGenerator:
	return rngs[id]


## A die for one answer of this modifier. How many times it is thrown depends on the board of each player; the luck of the
## next match or cast does not.
func _die(id: int) -> RandomNumberGenerator:
	var g := RandomNumberGenerator.new()
	g.seed = hash([RNG_SALT, _rng(id).randi()])
	return g


# =====================================================================================================
# Clock (called by game_3d only while the run is live: it stops in the pause, the choices and the Ankh)
# =====================================================================================================

func update(delta: float) -> void:
	if 7 in ids:
		_watch_waves()
	if 3 in ids and game.phase != drawn_phase and _hands_free():
		_draw_spells(true)
	if not board.running or board.over:
		return
	_tick_clocks(delta)
	_answer_casts(delta)
	_run_jobs(delta)
	_tick_row_reverts(delta)
	_raise_stack()
	_shuffle_types()
	_tick_seq_goal(delta)


func _tick_clocks(delta: float) -> void:
	if 1 in ids:
		var before := metal_clock
		metal_clock += delta
		if before < METAL_EVERY - WARN and metal_clock >= METAL_EVERY - WARN:
			var luck: int = _rng(1).state
			var one := _pick_plain(1, _die(1), "metal")
			if one.is_empty():
				_rng(1).state = luck                # the next try is still this one
				metal_clock = METAL_EVERY - WARN - RETRY
			for p in one:
				var tb = board.grid[p.y][p.x]
				var plain: bool = tb != null and String(tb.sp) == "" and int(tb.get("walk", 0)) == 0 and int(tb.get("wrap_to", 0)) == 0
				_plan(p, "metal", METAL_EVERY - metal_clock, plain)
		if metal_clock >= METAL_EVERY:
			metal_clock -= METAL_EVERY
	if 5 in ids:
		var before := row_clock
		row_clock += delta
		if before < ROW_EVERY - WARN and row_clock >= ROW_EVERY - WARN:
			var luck: int = _rng(5).state
			var r := _pick_row(_die(5), "metal")
			if r < 0:
				_rng(5).state = luck
				row_clock = ROW_EVERY - WARN - RETRY
			for p in _row_cells(r, "metal"):
				_plan(p, "metal", ROW_EVERY - row_clock + SWEEP * p.x, false, -1, true)
		if row_clock >= ROW_EVERY:
			row_clock -= ROW_EVERY


# =====================================================================================================
# Matches of the player (2, 6, 8, 9): a move and all its chain count once
# =====================================================================================================

func _on_cleared(_count: int, chain_level: int, from_power: bool, _center: Vector2, _symbol: int) -> void:
	if from_power:
		return
	var mine: bool = board.last_clear_from_move
	if not mine and chain_level >= 2 and board.move_pending() and board.move_serial != counted_move:
		mine = true   # the move closed its line inside a chain that was already falling
	if not mine or board.last_clear_same_move or board.move_serial == counted_move:   # the next matches of one long drag belong to a move already counted
		return
	counted_move = board.move_serial
	if 2 in ids:
		shuffle_due = true
	if 6 in ids and _rng(6).randf() < MATCH_CHANCE:
		raises += 1
	for id in [8, 9]:
		if id in ids and _rng(id).randf() < MATCH_CHANCE:
			for p in _pick_plain(1, _die(id), "mummy" if id == 9 else ""):
				if id == 8:
					board.make_walk_mummy(p)
				else:
					board.make_red_mummy(p)
				fx.wrapped(p)


## 6: one row up as soon as the board rests. It never kills: a stack that would reach the top row stays where it is.
func _raise_stack() -> void:
	if raises <= 0 or board.push_active or board.any_clearing() or board._board_settling():
		return
	raises -= 1
	if board.row_occupied(0) or board.row_occupied(1):
		return
	var stop: float = board.rise_pause
	var march: float = board.walk_stop
	if board.raise_now():
		board.rise_pause = stop   # the time stop the player earned is still his
		board.walk_stop = march
		fx.raised()


## 2: the window of the sequence closed: every plain block takes another symbol. No line is born ready and there is always a
## move; without such a board (almost no plain blocks) nothing changes.
func _shuffle_types() -> void:
	if not shuffle_due or game.seq_level > 0 or board.any_clearing() or board.push_active or board._board_settling():
		return
	shuffle_due = false
	var g := _die(2)
	var cells := _plain_cells()
	if cells.is_empty():
		return
	var old := []
	for p in cells:
		old.append(int(board.grid[p.y][p.x].t))
	if not _find_shuffle(cells, old, true, g) and not _find_shuffle(cells, old, false, g):
		for i in cells.size():
			board.grid[cells[i].y][cells[i].x].t = old[i]
		return
	for i in cells.size():
		var b = board.grid[cells[i].y][cells[i].x]
		if int(b.t) != old[i]:
			var was: Dictionary = b.duplicate()
			was.t = old[i]
			fx.turn(b, was, fx.SHUFFLE_SWEEP * float(Board.ROWS - 1 - cells[i].y) / float(Board.ROWS), true)
	fx.shuffled()


## Gives every cell a random symbol and repairs the ready lines one block at a time. `all_new`: never the symbol it had.
func _find_shuffle(cells: Array, old: Array, all_new: bool, g: RandomNumberGenerator) -> bool:
	var index := {}
	for i in cells.size():
		index[cells[i]] = i
	var roll := func(i: int, avoid: int) -> void:
		var pool := range(board.types).filter(func(t): return t != avoid and not (all_new and t == old[i]))
		board.grid[cells[i].y][cells[i].x].t = pool[g.randi_range(0, pool.size() - 1)]
	for attempt in 6:
		for i in cells.size():
			roll.call(i, -1)
		for step in 60:
			var hit: Array = board.find_matches().keys().filter(func(p): return index.has(p))
			if hit.is_empty() and board._wildcard_ready():
				hit = cells
			if hit.is_empty():
				break
			var i: int = index[hit[g.randi_range(0, hit.size() - 1)]]
			roll.call(i, int(board.grid[cells[i].y][cells[i].x].t))
		if board.find_matches().is_empty() and not board._wildcard_ready() and not board.find_player_move().is_empty():
			return true
	return false


# =====================================================================================================
# Casts (4, 12, 15)
# =====================================================================================================

func on_cast() -> void:
	if ids.any(func(id): return id in ON_CAST):
		casts += 1


## No spell being aimed, flying, choosing its block, or still at work on the board (Set's drumming, the rhythm mini-game).
func _hands_free() -> bool:
	var s = game.spells
	return s.aiming_spell == "" and s.ankh_phase == "" and s._paid.is_empty() \
		and not s.is_drumming_active() and game.rhythm_game == null


func _answer_casts(delta: float) -> void:
	if casts <= 0 or not game.spells._paid.is_empty() or game.spells.ankh_phase != "":
		return
	cast_t += delta
	if cast_t < CAST_REST or (cast_t < CAST_LIMIT and (board.any_clearing() or board._board_settling())):
		return
	casts -= 1
	cast_t = 0.0
	if 12 in ids:                      # before 4, whose five blocks are then drawn outside this row
		var g := _die(12)
		var to: String = ["metal", "sand"][g.randi_range(0, 1)]
		var r := _pick_row(g, to, true)
		if r < 0 and to == "metal":
			to = "sand"                # no row can harden without taking the last move: sand still moves
			r = _pick_row(g, to, true)
		for p in _row_cells(r, to):
			_plan(p, to, WARN + SWEEP * p.x, false)
	if 4 in ids:
		var five := []
		var g := _die(4)
		var had := _after([])
		for attempt in 12:             # a set of five that would leave no move is drawn again
			five = _scramble(g)
			if not had or _after(five):
				break
		if had and not _after(five):
			five = []
		for i in five.size():
			_plan(five[i][0], "any:" + String(five[i][1]), WARN + SWEEP * i, false, int(five[i][2]))
	if 15 in ids:
		# a wildcard that would close a line by itself is spent before the player sees it: the others come first
		var g := _die(15)
		var pool := _plain_cells()
		var kept := pool.filter(func(p): return not _wild_closes(p))
		if not kept.is_empty():
			_plan(kept[g.randi_range(0, kept.size() - 1)], "wild", 0.0)


## Modifier 4: five blocks and what each becomes, [cell, kind, symbol].
func _scramble(g: RandomNumberGenerator) -> Array:
	var pool := _still_cells()
	var out := []
	while out.size() < SCRAMBLE and not pool.is_empty():
		var p: Vector2i = pool.pop_at(g.randi_range(0, pool.size() - 1))
		var b = board.grid[p.y][p.x]
		var kinds := _kinds().filter(func(k): return k == "" or k != b.sp)
		var kind: String = kinds[g.randi_range(0, kinds.size() - 1)]
		var syms := range(board.types).filter(func(t): return t != int(b.t))
		out.append([p, kind, syms[g.randi_range(0, syms.size() - 1)]])
	return out


func _kinds() -> Array:
	return KINDS + ["chameleon"] if board.has_method("drop_chameleon") else KINDS.duplicate()


func _wild_closes(p: Vector2i) -> bool:
	var b = board.grid[p.y][p.x]
	b.sp = "wild"
	var ready: bool = board._wildcard_ready()
	b.sp = ""
	return ready


# =====================================================================================================
# Blocks about to change
# =====================================================================================================

func _plan(p: Vector2i, to: String, wait: float, only_plain := true, sym := -1, row_metal := false) -> void:
	var b = board.grid[p.y][p.x]
	if not only_plain:
		jobs = jobs.filter(func(job): return int(job.uid) != int(b.uid))   # one change at a time: a row has no hole
	jobs.append({"uid": int(b.uid), "to": to, "sym": sym, "t": wait, "only_plain": only_plain, "row_metal": row_metal})


## Counts the warnings down. A block taken by a match before its time is saved; one in the air waits until it rests.
func _run_jobs(delta: float) -> void:
	if jobs.is_empty():
		return
	var at := {}
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = board.grid[r][c]
			if b != null and b.s != Board.S.CLEAR:
				at[int(b.uid)] = Vector2i(c, r)
	var keep := []
	for job in jobs:
		if not at.has(int(job.uid)):
			continue
		var p: Vector2i = at[int(job.uid)]
		var b = board.grid[p.y][p.x]
		if bool(job.only_plain) and (b.sp != "" or int(b.walk) != 0 or int(b.wrap_to) != 0):
			continue
		job.t = float(job.t) - delta
		if float(job.t) > 0.0 or b.s != Board.S.IDLE or b.fy < 0.0:
			keep.append(job)
			continue
		_change(p, b, String(job.to), int(b.t) if int(job.sym) < 0 else int(job.sym), bool(job.get("row_metal", false)))   # ink or a tap may have painted it meanwhile
	jobs = keep
	fx.warn(jobs, WARN)


## Modifier 5: remembers what the block was before the row turned to metal. A block already waiting to return is not
## overwritten with "metal": only its clock is renewed, so the pre-metal state stays intact.
func _note_row_metal(old_state: Dictionary, uid: int) -> void:
	if uid < 0:
		return
	if row_reverts.has(uid):
		row_reverts[uid].t_left = ROW_METAL_DURATION
		return
	row_reverts[uid] = {"uid": uid, "t_left": ROW_METAL_DURATION, "old": _snapshot_state(old_state)}


## Plain copy of the block state the row-metal reversal needs (JSON-safe: mummy_target becomes [x, y]).
func _snapshot_state(b: Dictionary) -> Dictionary:
	var mt = b.get("mummy_target", Vector2i(-1, -1))
	var mt_arr := [-1, -1]
	if mt is Vector2i:
		mt_arr = [int(mt.x), int(mt.y)]
	elif mt is Array and mt.size() >= 2:
		mt_arr = [int(mt[0]), int(mt[1])]
	return {
		"sp": String(b.get("sp", "")), "t": int(b.get("t", 0)),
		"walk": int(b.get("walk", 0)), "walk_t": float(b.get("walk_t", 0.0)),
		"hits": int(b.get("hits", 0)), "sand_moves": int(b.get("sand_moves", 0)),
		"metal_spent": bool(b.get("metal_spent", false)), "coin": bool(b.get("coin", false)),
		"lit": bool(b.get("lit", false)), "bound": float(b.get("bound", 0.0)),
		"scorch": float(b.get("scorch", 0.0)), "burn": bool(b.get("burn", false)),
		"mummy_t": float(b.get("mummy_t", 0.0)), "mummy_cause": String(b.get("mummy_cause", "")),
		"mummy_target": mt_arr, "throw_armed": bool(b.get("throw_armed", false)),
		"drum": int(b.get("drum", 0)), "drum_lv": int(b.get("drum_lv", 0)),
		"puppet": int(b.get("puppet", 0)), "puppet_lv": int(b.get("puppet_lv", 0)),
		"scaly": int(b.get("scaly", 0)), "fire": bool(b.get("fire", false)),
		"crack_t": float(b.get("crack_t", 0.0)), "morph": float(b.get("morph", 0.0)),
		"music": float(b.get("music", 0.0)), "weak": int(b.get("weak", 0)),
		"war_drum": int(b.get("war_drum", 0)), "war_drum_t": float(b.get("war_drum_t", 0.0)),
		"signal_t": float(b.get("signal_t", 0.0)), "order_lit": int(b.get("order_lit", 0)),
		"order_bonus": int(b.get("order_bonus", 0)), "mimics": int(b.get("mimics", 0)),
		"pulled": bool(b.get("pulled", false)), "cross_bar": int(b.get("cross_bar", 0)),
		"yank": int(b.get("yank", 0)), "snare": int(b.get("snare", 0)),
		"wrap_to": int(b.get("wrap_to", 0)), "wrap_t": float(b.get("wrap_t", 0.0)),
		"mode": String(b.get("mode", "")), "doll": int(b.get("doll", 0)),
		"doll_taps": int(b.get("doll_taps", 0)), "doll_t": float(b.get("doll_t", 0.0)),
	}


func _apply_snapshot(b: Dictionary, old: Dictionary) -> void:
	b.sp = String(old.get("sp", ""))
	b.t = int(old.get("t", int(b.get("t", 0))))
	b.walk = int(old.get("walk", 0))
	b.walk_t = float(old.get("walk_t", 0.0))
	b.hits = int(old.get("hits", 0))
	b.sand_moves = int(old.get("sand_moves", 0))
	b.metal_spent = bool(old.get("metal_spent", false))
	b.coin = bool(old.get("coin", false))
	b.lit = bool(old.get("lit", false))
	b.bound = float(old.get("bound", 0.0))
	b.scorch = float(old.get("scorch", 0.0))
	b.burn = bool(old.get("burn", false))
	b.mummy_t = float(old.get("mummy_t", 0.0))
	b.mummy_cause = String(old.get("mummy_cause", ""))
	var mt = old.get("mummy_target", [-1, -1])
	if mt is Vector2i:
		b.mummy_target = mt
	elif mt is Array and mt.size() >= 2:
		b.mummy_target = Vector2i(int(mt[0]), int(mt[1]))
	else:
		b.mummy_target = Vector2i(-1, -1)
	b.throw_armed = bool(old.get("throw_armed", false))
	b.drum = int(old.get("drum", 0))
	b.drum_lv = int(old.get("drum_lv", 0))
	b.puppet = int(old.get("puppet", 0))
	b.puppet_lv = int(old.get("puppet_lv", 0))
	b.scaly = int(old.get("scaly", 0))
	b.fire = bool(old.get("fire", false))
	b.crack_t = float(old.get("crack_t", 0.0))
	b.morph = float(old.get("morph", 0.0))
	b.music = float(old.get("music", 0.0))
	b.weak = int(old.get("weak", 0))
	b.war_drum = int(old.get("war_drum", 0))
	b.war_drum_t = float(old.get("war_drum_t", 0.0))
	b.signal_t = float(old.get("signal_t", 0.0))
	b.order_lit = int(old.get("order_lit", 0))
	b.order_bonus = int(old.get("order_bonus", 0))
	b.mimics = int(old.get("mimics", 0))
	b.pulled = bool(old.get("pulled", false))
	b.cross_bar = int(old.get("cross_bar", 0))
	b.yank = int(old.get("yank", 0))
	b.snare = int(old.get("snare", 0))
	b.wrap_to = int(old.get("wrap_to", 0))
	b.wrap_t = float(old.get("wrap_t", 0.0))
	b.mode = String(old.get("mode", ""))
	b.doll = int(old.get("doll", 0))
	b.doll_taps = int(old.get("doll_taps", 0))
	b.doll_t = float(old.get("doll_t", 0.0))


## Modifier 5: the clock of the blocks turned to metal counts down; when it ends, a living block anywhere on the board
## returns to what it was once it rests idle (a destroyed or clearing block never comes back).
func _tick_row_reverts(delta: float) -> void:
	if row_reverts.is_empty():
		return
	var at := {}
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = board.grid[r][c]
			if b != null and b.s != Board.S.CLEAR:
				at[int(b.uid)] = Vector2i(c, r)
	for uid in row_reverts.keys():
		var rec: Dictionary = row_reverts[uid]
		rec.t_left = maxf(0.0, float(rec.get("t_left", 0.0)) - delta)
		if float(rec.t_left) > 0.0:
			continue
		if not at.has(int(uid)):
			row_reverts.erase(uid)
			continue
		var p: Vector2i = at[int(uid)]
		var b = board.grid[p.y][p.x]
		if b == null or b.s != Board.S.IDLE or float(b.get("fy", 0.0)) < 0.0:
			continue
		var oldv = rec.get("old", {})
		var was: Dictionary = b.duplicate()
		_apply_snapshot(b, oldv if oldv is Dictionary else {})
		b.pop = Board.POP_TIME * 0.5
		row_reverts.erase(uid)
		if fx != null:
			fx.turn(b, was, 0.0)


## Modifier 19: while alive, the sequence timer restarts each time the player reaches the phase's target sequence;
## otherwise it counts down (game_3d turns the zero into the normal defeat flow).
func _seq_goal_alive() -> bool:
	if game == null or board == null:
		return false
	if not board.running or board.over or bool(game.game_over) or bool(game.paused) or bool(game.choosing_upgrade):
		return false
	if bool(game.intro_active) or bool(game.counting):
		return false
	if game.spells != null and String(game.spells.ankh_phase) != "":
		return false
	return game.rhythm_game == null


func _tick_seq_goal(delta: float) -> void:
	if not seq_goal_active() or not _seq_goal_alive():
		return
	var phase := maxi(1, int(game.phase))
	if phase != seq_goal_phase:
		seq_goal_phase = phase
		seq_goal_t = seq_goal_total()
		return
	if int(game.seq_level) >= seq_goal_target():
		seq_goal_t = seq_goal_total()
		return
	seq_goal_t = maxf(0.0, seq_goal_t - delta)


## The block becomes another one and stays the same piece (same uid), so its stone is what changes.
func _change(p: Vector2i, b: Dictionary, to: String, sym: int, row_metal := false) -> void:
	var was: Dictionary = b.duplicate()
	var sp := to.trim_prefix("any:")
	if row_metal and sp == "metal":
		_note_row_metal(was, int(b.get("uid", -1)))
	var nb: Dictionary = board.new_block(sym, int(b.seed))
	nb.uid = b.uid
	nb.bound = b.bound                          # the linen and the sun of the boss stay on the stone
	nb.lit = bool(b.lit) and sp == ""
	nb.sp = sp
	if sp in ["sand", "metal"] and int(was.get("walk", 0)) != 0:
		nb.walk = int(was.get("walk", 0))
		nb.walk_t = float(was.get("walk_t", 0.0))
		if sp == "sand":
			nb.sand_moves = 0
		else:
			nb.metal_spent = false
	board.grid[p.y][p.x] = nb
	if is_same(board._drag_stone, b):
		board._drag_stone = nb                  # still the stone the finger holds: its matches are of the same move
	if board.drag_active and board.drag_cell == p and sp in ["metal", "mummy", "scale"]:
		board._drop_drag()
	if to.begins_with("any:") or to == "wild":
		fx.turn(nb, was, 0.0)
		fx.turned(p)
	else:
		fx.forged(p, nb, sp)
		if sp == "sand" and was.sp != "":
			fx.turn(nb, was)       # a block with a shape of its own turns into the sand block; the veil alone only suits a plain one
	if sp == "seal" and game.spells.aiming_spell != "":
		game._drop_aim()                        # sealed: as when the wave of seals falls during an aim


# =====================================================================================================
# Spells of every god (3)
# =====================================================================================================

## Four spells of the twelve, never two that charge with the same symbol. One that stays keeps its slot; each slot keeps its
## charge and level.
func _draw_spells(show := false) -> void:
	drawn_phase = game.phase
	var g := RandomNumberGenerator.new()
	g.seed = hash([int(game.board_seed), RNG_SALT * 3, drawn_phase])
	var all := []
	for god in Data.ACTIVE_GOD_IDS:
		all.append_array(Data.spell_order(god))
	var now: Array = game.spells.order
	var next: Array = now
	for attempt in 8:
		var pool := all.duplicate()
		var pick := []
		var syms := {}
		while pick.size() < now.size() and not pool.is_empty():
			var id: String = pool.pop_at(g.randi_range(0, pool.size() - 1))
			var sym := int(Data.spell_def(id).symbol)
			if not syms.has(sym):
				syms[sym] = true
				pick.append(id)
		if pick.size() == now.size() and pick.any(func(id): return not id in now):
			next = _seat(pick, now)
			break
	if next == now:
		return
	if show:
		seating = true
		fx.flip_cards(_seat_spells.bind(next, true))
	else:
		_seat_spells(next)


func _seat(pick: Array, now: Array) -> Array:
	var out := now.duplicate()
	var fresh := pick.filter(func(id): return not id in now)
	for i in out.size():
		if not out[i] in pick:
			out[i] = fresh.pop_front()
	return out


## `flipped`: the cards turned over first; a spell the player took up meanwhile stays his, and the draw comes again after it.
func _seat_spells(next: Array, flipped := false) -> void:
	seating = false
	if flipped and not _hands_free():
		drawn_phase = -1
		return
	game.spells.set_order(next)
	game._spell_audio_watch(true)   # the new cards take the charge over in silence
	if next.any(func(id): return id in Data.SET_SPELL_ORDER) and game.set_fx == null:
		game._build_set_fx()        # debug `mods 3` in a run whose kit is not built yet


# =====================================================================================================
# Waves (7): the clocks and counts of game_3d, watched, so every wave keeps its own card, banner and rules
# =====================================================================================================

func _first_waves() -> void:
	for k in WAVES:
		_halve(k)
		game.set(k + "_next_count", mini(Board.COLS, int(game.get(k + "_next_count")) * WAVE_FACTOR))


func _halve(k: String) -> void:
	game.set(k + "_timer", float(game.get(k + "_timer")) / WAVE_FACTOR)
	game.set(k + "_interval", float(game.get(k + "_interval")) / WAVE_FACTOR)


func _read_waves() -> void:
	for k in WAVES:
		waves[k] = {"t": float(game.get(k + "_timer")), "n": int(game.get(k + "_next_count")), "armed": game.get(k + "_armed")}


## A clock that jumped up was just wound for the next wave: half of the wait. A count that was just rolled (with the clock, when
## the wave is armed, or when the card of the metal appears) doubles, up to one block per column, before any card shows it.
func _watch_waves() -> void:
	for k in WAVES:
		var w: Dictionary = waves[k]
		var wound: bool = float(game.get(k + "_timer")) > float(w.t) + 0.5
		if wound:
			_halve(k)
		var n := int(game.get(k + "_next_count"))
		if n > 0 and (wound or int(w.n) == 0 or game.get(k + "_armed") != w.armed):
			game.set(k + "_next_count", mini(Board.COLS, n * WAVE_FACTOR))
	_read_waves()


# =====================================================================================================
# Picking cells
# =====================================================================================================

## Plain blocks at rest: nothing special, negative, bandaged, burning or walking. With `to` = "sand"/"metal", red mummies
## and walking mummies are included too (modifier 1 can turn them into sand or metal; `_change` keeps the walking state).
func _plain_cells(to := "") -> Array:
	var out := []
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = board.grid[r][c]
			if to in ["sand", "metal"]:
				if _metal_sand_candidate(b, to):
					out.append(Vector2i(c, r))
			elif board._scorchable(b) and not _planned(b):
				out.append(Vector2i(c, r))
	return out


func _metal_sand_candidate(b, to: String) -> bool:
	if b == null or b.s != Board.S.IDLE or float(b.get("fy", 0.0)) < 0.0 or _planned(b):
		return false
	if String(b.get("sp", "")) == to or int(b.get("wrap_to", 0)) != 0 or bool(b.get("burn", false)) or float(b.get("morph", 0.0)) > 0.0:
		return false
	if board._scorchable(b):
		return true
	if String(b.get("sp", "")) == "mummy" and int(b.get("walk", 0)) == 0 and float(b.get("scorch", 0.0)) <= 0.0:
		return true
	return int(b.get("walk", 0)) != 0


## Every block at rest that is not being wrapped or burning (walking mummies included: modifier 4 can turn them into sand
## or metal).
func _still_cells() -> Array:
	var out := []
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = board.grid[r][c]
			if b != null and b.s == Board.S.IDLE and b.fy >= 0.0 and int(b.wrap_to) == 0 \
					and not bool(b.burn) and float(b.scorch) <= 0.0 and b.sp != "light_burst" and not _planned(b):
				out.append(Vector2i(c, r))
	return out


func _planned(b: Dictionary) -> bool:
	return jobs.any(func(job): return int(job.uid) == int(b.uid))


## `n` plain blocks; `to`: the material they will take, so blocks that hold the last move are passed over.
func _pick_plain(n: int, g: RandomNumberGenerator, to := "") -> Array:
	var pool := _plain_cells(to if to in ["sand", "metal"] else "")
	var out := []
	var had: bool = to != "" and _after([])
	while out.size() < n and not pool.is_empty():
		var p: Vector2i = pool.pop_at(g.randi_range(0, pool.size() - 1))
		if not had or _after([[p, to, -1]]):
			out.append(p)
	return out


## Whether the player has a move once what is already on its way (warned blocks, crimson linen) and these changes ([cell, kind,
## symbol or -1 to keep it]) have happened. Each pick asks it first with no change: a board that would have none anyway is not
## the fault of the modifier. It walks the whole board: ask it as few times as possible.
func _after(changes: Array) -> bool:
	var old := []
	var put := func(b: Dictionary, sp: String, sym: int) -> void:
		old.append([b, b.sp, b.t])
		b.sp = sp
		if sym >= 0:
			b.t = sym
	var due := {}
	for job in jobs:
		due[int(job.uid)] = job
	for row in board.grid:
		for b in row:
			if b == null or b.s == Board.S.CLEAR:
				continue
			if int(b.wrap_to) == 3:
				put.call(b, "mummy", -1)
			if due.has(int(b.uid)):
				var job: Dictionary = due[int(b.uid)]
				if not bool(job.only_plain) or (b.sp == "" and int(b.walk) == 0 and int(b.wrap_to) == 0):
					put.call(b, String(job.to).trim_prefix("any:"), int(job.sym))
	for ch in changes:
		put.call(board.grid[ch[0].y][ch[0].x], ch[1], int(ch[2]))
	var ok: bool = not board.find_player_move().is_empty()
	old.reverse()
	for rec in old:
		rec[0].sp = rec[1]
		rec[0].t = rec[2]
	return ok


## A random row with at least ROW_MIN blocks, one of them not yet `to`, that leaves the player a move when all of it turns into
## `to`; -1 without one (`any_size`: then the fullest of the smaller rows).
func _pick_row(g: RandomNumberGenerator, to: String, any_size := false) -> int:
	var good := []
	var small := []
	for r in Board.ROWS:
		var n: int = board.grid[r].filter(func(b): return b != null and b.s != Board.S.CLEAR).size()
		if _row_cells(r, to).is_empty():
			continue
		if n >= ROW_MIN:
			good.append(r)
		elif any_size:
			small.append([n, r])
	if good.is_empty() and small.is_empty():
		return -1
	var had := _after([])
	while not good.is_empty():
		var r: int = good.pop_at(g.randi_range(0, good.size() - 1))
		if not had or _row_keeps_move(r, to):
			return r
	small.sort()
	small.reverse()
	for rec in small:
		if not had or _row_keeps_move(rec[1], to):
			return rec[1]
	return -1


## The blocks of a row that will turn into `to`: all of them but the ones that already are.
func _row_cells(r: int, to: String) -> Array:
	var out := []
	for c in Board.COLS:
		var b = board.grid[r][c] if r >= 0 else null
		if b != null and b.s != Board.S.CLEAR and b.sp != to:
			out.append(Vector2i(c, r))
	return out


func _row_keeps_move(r: int, to: String) -> bool:
	return _after(_row_cells(r, to).map(func(p): return [p, to, -1]))


# =====================================================================================================
# Hand: hint and marks of the extra directions (10, 11)
# =====================================================================================================

func hint_pair() -> Array:
	if not (10 in ids or 11 in ids):
		return []
	return board.find_player_move(true)


func draw_drag_marks(ci: Control, breathe: float) -> void:
	if 10 in ids or 11 in ids:
		fx.draw_drag_marks(ci, breathe, 10 in ids, 11 in ids)


func side_focus() -> float:
	return fx.side_focus() if 10 in ids or 11 in ids else 1.0


# =====================================================================================================
# Save and resume
# =====================================================================================================

func to_dict() -> Dictionary:
	var luck := {}
	for id in rngs:
		luck[str(id)] = str(rngs[id].state)
	var reverts := []
	for uid in row_reverts:
		var rec: Dictionary = row_reverts[uid]
		var oldv = rec.get("old", {})
		var old_copy := {}
		if oldv is Dictionary:
			old_copy = oldv.duplicate(true)
		reverts.append({"uid": int(rec.get("uid", uid)), "t_left": float(rec.get("t_left", 0.0)), "old": old_copy})
	return {"metal_clock": metal_clock, "row_clock": row_clock, "shuffle_due": shuffle_due, "raises": raises, "casts": casts,
		"cast_t": cast_t, "drawn_phase": -1 if seating else drawn_phase,   # closed while the cards turn: the draw comes again
		"jobs": jobs.duplicate(true), "luck": luck, "row_reverts": reverts,
		"seq_goal_phase": seq_goal_phase, "seq_goal_left": seq_goal_t}


func from_dict(d) -> void:
	if not d is Dictionary or d.is_empty():
		return
	metal_clock = float(d.get("metal_clock", 0.0))
	row_clock = float(d.get("row_clock", 0.0))
	shuffle_due = bool(d.get("shuffle_due", false))
	raises = int(d.get("raises", 0))
	casts = int(d.get("casts", 0))
	cast_t = float(d.get("cast_t", 0.0))
	drawn_phase = int(d.get("drawn_phase", game.phase))
	jobs = []
	for job in d.get("jobs", []):
		jobs.append({"uid": int(job.uid), "to": String(job.to), "sym": int(job.sym), "t": float(job.t),
			"only_plain": bool(job.only_plain), "row_metal": bool(job.get("row_metal", false))})
	row_reverts = {}
	var rev = d.get("row_reverts", [])
	if rev is Array:
		for rec in rev:
			if rec is Dictionary and rec.has("uid"):
				var ruid := int(rec.get("uid", -1))
				if ruid >= 0:
					var oldv = rec.get("old", {})
					var old_copy := {}
					if oldv is Dictionary:
						old_copy = oldv.duplicate(true)
					row_reverts[ruid] = {"uid": ruid, "t_left": float(rec.get("t_left", 0.0)), "old": old_copy}
	seq_goal_phase = int(d.get("seq_goal_phase", maxi(1, int(game.phase) if game != null else 1)))
	seq_goal_t = maxf(0.0, float(d.get("seq_goal_left", seq_goal_total() if seq_goal_active() else 0.0)))
	var luck: Dictionary = d.get("luck", {})
	for id in rngs:
		if luck.has(str(id)):
			rngs[id].state = String(luck[str(id)]).to_int()
	if 7 in ids:
		_read_waves()
