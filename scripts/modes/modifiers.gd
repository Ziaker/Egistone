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

const IDS := [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15]
const RNG_SALT := 104729
const METAL_EVERY := 10.0        # s, modifier 1
const ROW_EVERY := 20.0          # s, modifier 5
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

## Pairs that never fall together: 1 with 5 (metal by the clock), 13 with 14, 8 with 9; and at most one of the three that
## answer to a cast when the spells are drawn (3).
const NEVER := [[1, 5], [13, 14], [8, 9]]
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
var jobs: Array = []           # blocks about to change: {uid, to, sym (-1 = the one it has then), t (s left), only_plain}
var waves := {}                # 7: what the wave clocks showed in the last frame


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
	board.mummy_speed = 4.0 if 14 in ids else (2.0 if 13 in ids else 1.0)
	board.blocks_cleared.connect(_on_cleared)
	board.mummy_wrapped.connect(fx.red_mummy_ready)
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
	board.mummy_speed = 1.0
	board.blocks_cleared.disconnect(_on_cleared)
	board.mummy_wrapped.disconnect(fx.red_mummy_ready)


func has(id: int) -> bool:
	return id in ids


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
	_raise_stack()
	_shuffle_types()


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
				_plan(p, "metal", METAL_EVERY - metal_clock)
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
				_plan(p, "metal", ROW_EVERY - row_clock + SWEEP * p.x, false)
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

func _plan(p: Vector2i, to: String, wait: float, only_plain := true, sym := -1) -> void:
	var b = board.grid[p.y][p.x]
	if not only_plain:
		jobs = jobs.filter(func(job): return int(job.uid) != int(b.uid))   # one change at a time: a row has no hole
	jobs.append({"uid": int(b.uid), "to": to, "sym": sym, "t": wait, "only_plain": only_plain})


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
		_change(p, b, String(job.to), int(b.t) if int(job.sym) < 0 else int(job.sym))   # ink or a tap may have painted it meanwhile
	jobs = keep
	fx.warn(jobs, WARN)


## The block becomes another one and stays the same piece (same uid), so its stone is what changes.
func _change(p: Vector2i, b: Dictionary, to: String, sym: int) -> void:
	var was: Dictionary = b.duplicate()
	var sp := to.trim_prefix("any:")
	var nb: Dictionary = board.new_block(sym, int(b.seed))
	nb.uid = b.uid
	nb.bound = b.bound                          # the linen and the sun of the boss stay on the stone
	nb.lit = bool(b.lit) and sp == ""
	nb.sp = sp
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

## Plain blocks at rest: nothing special, negative, bandaged, burning or walking.
func _plain_cells() -> Array:
	var out := []
	for r in Board.ROWS:
		for c in Board.COLS:
			if board._scorchable(board.grid[r][c]) and not _planned(board.grid[r][c]):
				out.append(Vector2i(c, r))
	return out


## Every block at rest that is not walking, being wrapped or burning.
func _still_cells() -> Array:
	var out := []
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = board.grid[r][c]
			if b != null and b.s == Board.S.IDLE and b.fy >= 0.0 and int(b.walk) == 0 and int(b.wrap_to) == 0 \
					and not bool(b.burn) and float(b.scorch) <= 0.0 and b.sp != "light_burst" and not _planned(b):
				out.append(Vector2i(c, r))
	return out


func _planned(b: Dictionary) -> bool:
	return jobs.any(func(job): return int(job.uid) == int(b.uid))


## `n` plain blocks; `to`: the material they will take, so blocks that hold the last move are passed over.
func _pick_plain(n: int, g: RandomNumberGenerator, to := "") -> Array:
	var pool := _plain_cells()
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
	return {"metal_clock": metal_clock, "row_clock": row_clock, "shuffle_due": shuffle_due, "raises": raises, "casts": casts,
		"cast_t": cast_t, "drawn_phase": -1 if seating else drawn_phase,   # closed while the cards turn: the draw comes again
		"jobs": jobs.duplicate(true), "luck": luck}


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
		jobs.append({"uid": int(job.uid), "to": String(job.to), "sym": int(job.sym), "t": float(job.t), "only_plain": bool(job.only_plain)})
	var luck: Dictionary = d.get("luck", {})
	for id in rngs:
		if luck.has(str(id)):
			rngs[id].state = String(luck[str(id)]).to_int()
	if 7 in ids:
		_read_waves()
