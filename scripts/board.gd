class_name Board
extends Control
## Board: a rising stack, swaps by dragging, matches, gravity, chains, combos, Apep's scales and red mummies.

const TileFx = preload("res://scripts/tile_fx.gd")

## A tile transforms itself; nothing is drawn on top of it (docs/tile-effects-rule.md).
const FX_TIME := 0.45

signal blocks_cleared(count: int, chain_level: int, from_power: bool, center: Vector2, symbol: int)
signal cells_destroyed(count: int, symbol_counts: Dictionary, radiant_counts: Dictionary, source_spell: String, is_true_match: bool, center: Vector2)
signal chain_finished(chain_level: int)
## A swap made by the player settled without making a match.
signal move_failed
signal topped_out
signal gold_cleared(count: int)
## Coin blocks left the board (detonated): their cells (Vector2i), for the payout VFX.
signal coins_cleared(cells: Array)
## Apep's scales cracked back into normal tiles. `chain_level` is the chain that cracked them.
signal scales_cracked(count: int, chain_level: int)
## A tap on Apep's rock: `hits` so far; `broken` when it reached ROCK_HITS and left the board.
signal rock_hit(cell: Vector2i, hits: int, broken: bool)
## A tap on a red mummy: `hits` so far; `broken` when it reached MUMMY_HITS and left the board.
signal mummy_hit(cell: Vector2i, hits: int, broken: bool)
## Red mummies destroyed: `cells` (Vector2i) and `reason` ("match", "tap" or "power").
signal mummies_removed(cells: Array, reason: String)
## A red mummy swapped places with an orthogonal neighbour on its own cycle (no player move).
signal mummy_moved(from: Vector2i, to: Vector2i)
## A red mummy entered the last MUMMY_THROW seconds of its cycle and locked the orthogonal partner it
## is lashing with its bandages (the same partner it swaps with at MUMMY_CYCLE when still valid).
signal mummy_throw_started(cell: Vector2i, target: Vector2i)
## Negative sand block: worn by a player swap (moves 1..SAND_MOVES) and crumbled when the third swap ends, when a
## falling block lands on it, or when a power/spell destroys it. `reason`: "moves", "fall" or "power".
signal sand_worn(cell: Vector2i, moves: int)
signal sand_crumbled(cells: Array, reason: String)

## Negative seal block (universal: no figure, no symbol colour): broken by 6 taps; while one is on the board the
## player cannot cast any spell. `seal_hit` fires on every tap (broken = 6th), `seal_broken` when it leaves the board.
signal seal_hit(cell: Vector2i, hits: int, broken: bool)
signal seal_broken(cells: Array, reason: String)
## Anubis spell 1: a wrapped block finished its 1.5 s bandaging animation and is now a walking mummy.
signal walker_ready(cell: Vector2i, white: bool)
## Anubis spell 1: a walking mummy starts one step (grid swap begins) while the rise is stopped.
signal walker_stepped(cell: Vector2i, white: bool)


const COLS := 6
const ROWS := 12
const CELL := 80.0
const SWAP_TIME := 0.08
const CLEAR_TIME := 0.45
const CLEAR_STAGGER := 0.05
const FALL_STEP := 0.05
const HANG_TIME := 0.25          # a block hangs before falling (tunable)
const GRACE_TIME := 1.6
const MAX_STOP := 4.0
const DRAG_LEAN := 0.3           # how much the dragged block follows the finger (fraction of a cell)
const POP_TIME := 0.22           # squash & stretch when clearing (tunable)
const PUSH_TIME := 0.2           # smooth manual raise (tunable)
const CRACK_TIME := 0.5          # a scale breaking open
const ROCK_HITS := 10            # taps that break Apep's rock (creator, 2026-12-12: "10 toques por ora")
const MUMMY_HITS := 5            # taps that break a red mummy
const MUMMY_CYCLE := 4.0         # s: red mummy self-move cycle
const MUMMY_WARN := 2.0          # s: from here to MUMMY_CYCLE the mummy shakes as a warning
const MUMMY_THROW := 0.45        # s: last window before the self-swap in which it locks the partner
## Negative sand block: self-destructs after this many player swaps (and when a block falls on top of it).
const SAND_MOVES := 3

## Negative seal block: taps that break it (creator: "destruido tocando 6 vezes").
const SEAL_HITS := 6
## Orthogonal neighbours only: a red mummy never moves diagonally.
const MUMMY_DIRS := [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, -1), Vector2i(0, 1)]
## Anubis spell 1 (walking mummies). A chosen block is bandaged for WRAP_TIME (1.5 s) before becoming a mummy;
## after that the mummies only walk while the rise is stopped by the player's match (rise_pause > 0), one slow
## step at a time (WALK_STEP seconds apart, each step taking WALK_ANIM seconds).
const WRAP_TIME := 1.5
const WALK_STEP := 0.46
const WALK_ANIM := 0.30
const WALK_FIRST := 0.10
## Anubis spell 3 (Ankh): how many destroyed blocks the history keeps.
const HISTORY_MAX := 24

enum S { IDLE, SWAP, FALL, CLEAR }

var grid: Array = []
var next_row: Array = []
var next_seeds: Array = []
var types := 5
var rise_offset := 0.0
var push_active := false
var push_t := 0.0
var push_from := 0.0
var rise_speed := 10.0
var rise_mult := 1.0
var rise_pause := 0.0
var freeze_mult := 1.0           # Thoth's passive: combos freeze the rise longer
var no_stop := false             # Restless Sands: combos and chains give no stop time
var rock_hits := ROCK_HITS       # taps that break Apep's rock (Mason's Chisel sets 6)
var draw_background := true      # subclasses that paint their own well turn this off
var hang_time := HANG_TIME
var grace_time := GRACE_TIME
var running := true
var over := false
var grace := 0.0
var chain := 1
## True while the clear being emitted came from the player's own swap (not a cascade or a power).
var last_clear_from_move := false
var _pending_move := false
var _pending_cols: Array = []
var rng := RandomNumberGenerator.new()
const INPUT_BUFFER := 0.12       # s: short tap buffer when grabbing a stone right before it finishes falling
var drag_active := false
var drag_cell := Vector2i(-1, -1)
var drag_px := 0.0
var drag_start := Vector2.ZERO
var _seal_tap_cell := Vector2i(-1, -1)   # negative seal block pressed: a release without dragging counts as a tap
var _seal_tap_pos := Vector2.ZERO
var _seal_tap_moved := false
var _buf_active := false
var _buf_pos := Vector2.ZERO
var _buf_t := 0.0
## Up/down swaps are off: blocks only move left and right (creator, 2026-12-12). Kept for a character that may
## use them later; turn this on for that character.
var allow_vertical_swap := false
var anim_time := 0.0
var colors: Array = [Color("d9452f"), Color("e3b23c"), Color("3d9a4b"), Color("2db3ab"), Color("2f5fc8"), Color("8e4fc2")]
var particles: Array = []
var radiant_enabled := false
## Coin block: one coin rises in the incoming row about every `coin_every` rows (0 = off). Decided when the
## row is generated, so the coin is already visible coming up from below before it enters the board.
var coin_every := 0
var next_coin_col := -1
var coin_gap := -1
var _styles := {}
## Anubis spell 2 (linen wrap): while true the rise locks at the top and reaching it never tops out.
var top_wrap := false
## Anubis spell 3 (Ankh): recent destroyed blocks [{t, sp}], oldest first.
var destroyed_history: Array = []



func _init() -> void:
	custom_minimum_size = Vector2(COLS * CELL, ROWS * CELL)
	size = custom_minimum_size
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_empty_grid()
	for c in COLS:
		next_row.append(c % types)
		next_seeds.append(c * 7919)


func _empty_grid() -> void:
	grid.clear()
	for r in ROWS:
		var row := []
		row.resize(COLS)
		grid.append(row)


func new_block(t: int, seed_value: int = -1) -> Dictionary:
	if seed_value < 0:
		seed_value = rng.randi()
	return {"t": t, "s": S.IDLE, "timer": 0.0, "chain": false, "sx": 0.0, "sx0": 0.0,
		"fy": 0.0, "fall": 0.0, "sy": 0.0, "sy0": 0.0,
		"seed": seed_value, "pop": 0.0, "sp": "",
		"mode": "", "fx_t": 0.0, "fx_total": FX_TIME, "crack_t": 0.0, "hits": 0,
		"mummy_t": 0.0, "mummy_cause": "", "mummy_target": Vector2i(-1, -1), "throw_armed": false,
		"walk": 0, "walk_t": 0.0, "burn": false, "wrap_to": 0, "wrap_t": 0.0, "sw_dur": SWAP_TIME,
		"sand_moves": 0}


## Starting stack with uneven heights, no ready-made matches and at least one possible move.
func setup(seed_value: int = -1, start_height: int = 6) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	over = false
	grace = 0.0
	chain = 1
	_pending_move = false
	_pending_cols.clear()
	last_clear_from_move = false
	rise_offset = 0.0
	for attempt in 12:
		_generate_stack(start_height)
		if has_productive_swap():
			return
	# Rare: keep the last generation even without an obvious swap.


func _generate_stack(start_height: int) -> void:
	_empty_grid()
	var max_h := start_height + 1
	for r in range(ROWS - 1, ROWS - 1 - max_h, -1):
		for c in COLS:
			grid[r][c] = new_block(_pick_type(r, c))
	for c in COLS:
		var h := rng.randi_range(start_height - 2, max_h)
		for r in range(0, ROWS - h):
			grid[r][c] = null
	coin_gap = -1
	_new_next_row()


## Is there a horizontal swap that would make a match? Tests idle blocks without changing the final grid.
func has_productive_swap() -> bool:
	for r in ROWS:
		for c in range(COLS - 1):
			if not _is_idle(r, c) or not _is_idle(r, c + 1):
				continue
			var a = grid[r][c]
			var b = grid[r][c + 1]
			grid[r][c] = b
			grid[r][c + 1] = a
			var ok := not find_matches().is_empty()
			grid[r][c] = a
			grid[r][c + 1] = b
			if ok:
				return true
	return false


func _type_at(r: int, c: int) -> int:
	if r < 0 or r >= ROWS or c < 0 or c >= COLS:
		return -1
	var b = grid[r][c]
	return -1 if b == null else b.t


func _pick_type(r: int, c: int) -> int:
	var t := 0
	for i in 40:
		t = rng.randi_range(0, types - 1)
		if c >= 2 and _type_at(r, c - 1) == t and _type_at(r, c - 2) == t:
			continue
		if _type_at(r + 1, c) == t and _type_at(r + 2, c) == t:
			continue
		break
	return t


func _gen_next_row() -> Array:
	var row := []
	for c in COLS:
		var t := 0
		for i in 40:
			t = rng.randi_range(0, types - 1)
			if c >= 2 and row[c - 1] == t and row[c - 2] == t:
				continue
			if _type_at(ROWS - 1, c) == t and _type_at(ROWS - 2, c) == t:
				continue
			break
		row.append(t)
	return row


func _new_next_row() -> void:
	next_row = _gen_next_row()
	next_seeds.clear()
	for c in COLS:
		next_seeds.append(rng.randi())
	_roll_next_coin()


## Average gap of `coin_every` rows with a small jitter, so the coin does not tick like a metronome.
func _coin_gap_roll() -> int:
	return rng.randi_range(maxi(2, coin_every - 2), coin_every + 2)


func _roll_next_coin() -> void:
	next_coin_col = -1
	if coin_every <= 0:
		return
	if coin_gap < 0:
		coin_gap = _coin_gap_roll()
	coin_gap -= 1
	if coin_gap <= 0:
		next_coin_col = rng.randi_range(0, COLS - 1)
		coin_gap = _coin_gap_roll()


func _process(delta: float) -> void:
	if running and not over:
		step(delta)
	anim_time += delta
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.pop > 0.0:
				b.pop = maxf(0.0, b.pop - delta)
			if b != null and b.crack_t > 0.0:
				b.crack_t = maxf(0.0, b.crack_t - delta)
			if b != null and b.fx_t > 0.0:
				b.fx_t = maxf(0.0, b.fx_t - delta)
				if b.fx_t <= 0.0:
					b.mode = ""
	_update_particles(delta)
	queue_redraw()


func step(delta: float) -> void:
	if over:
		return
	_update_push(delta)
	_update_swaps(delta)
	_update_clears(delta)
	_update_gravity(delta)
	_update_input_buffer(delta)
	_resolve_wildcards()
	_start_matches()
	_resolve_pending_move()
	# Runs after _start_matches so newly matched blocks are already CLEAR (not candidates) and no stale
	# match makes every swap simulation look unsafe. It is called from step(), so paused boards (running=false
	# skip step in _process, and _update_mummies also guards running) do not advance or move.
	_update_mummies(delta)
	_update_walk_mummies(delta)
	_update_chain_flags()
	_update_rise(delta)


## Manual raise with slow in/out and a slight follow-through ("back" curve) before settling.
func _update_push(delta: float) -> void:
	if not push_active:
		return
	push_t += delta
	var k: float = clampf(push_t / PUSH_TIME, 0.0, 1.0)
	var m := k - 1.0
	var c1 := 1.2
	var c3 := c1 + 1.0
	var e := 1.0 + c3 * m * m * m + c1 * m * m
	rise_offset = push_from + CELL * e
	if k >= 1.0:
		push_active = false
		_shift_up()


func _update_swaps(delta: float) -> void:
	var crumbled := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.s != S.SWAP:
				continue
			b.timer -= delta
			if b.timer <= 0.0:
				b.s = S.IDLE
				b.sx = 0.0
				b.sy = 0.0
				# negative sand block: the third swap is its last — it crumbles as soon as the swap settles
				if b.sp == "sand" and int(b.get("sand_moves", 0)) >= SAND_MOVES:
					crumbled.append(Vector2i(c, r))
			else:
				var swd: float = maxf(0.001, float(b.get("sw_dur", SWAP_TIME)))
				b.sx = b.sx0 * (b.timer / swd)
				b.sy = b.sy0 * (b.timer / swd)
	for cell in crumbled:
		var sb = grid[cell.y][cell.x]
		if sb == null or sb.sp != "sand":
			continue
		_remember_destroyed(sb)
		grid[cell.y][cell.x] = null
		# blocks above drop into the gap and can chain, like after any cleared stone
		var rr: int = cell.y - 1
		while rr >= 0:
			var ab = grid[rr][cell.x]
			if ab == null or ab.s == S.CLEAR:
				break
			ab.chain = true
			rr -= 1
		sand_crumbled.emit([cell], "moves")


func _update_clears(delta: float) -> void:
	var removed := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.CLEAR:
				b.timer -= delta
				if b.timer <= 0.0:
					removed.append(Vector2i(c, r))
	var gold_count := 0
	var coin_cells := []
	var cracked := 0
	var mummies_out := {}
	var sand_out := []
	var seal_out := []
	for p in removed:
		var b = grid[p.y][p.x]
		_remember_destroyed(b)
		if b.sp == "mummy":
			var cause := String(b.get("mummy_cause", ""))
			if cause == "":
				cause = "power"
			if not mummies_out.has(cause):
				mummies_out[cause] = []
			mummies_out[cause].append(p)
		elif b.sp == "sand":
			sand_out.append(p)
		elif b.sp == "seal":
			seal_out.append(p)
		elif b.sp == "gold":
			gold_count += 1
		elif b.sp == "coin":
			coin_cells.append(p)
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + d
			if q.x >= 0 and q.x < COLS and q.y >= 0 and q.y < ROWS:
				var nb = grid[q.y][q.x]
				if nb != null and nb.sp == "scale" and nb.s == S.IDLE and not removed.has(q):
					cracked += _crack(nb)
		grid[p.y][p.x] = null
	if gold_count > 0:
		gold_cleared.emit(gold_count)
	if not coin_cells.is_empty():
		coins_cleared.emit(coin_cells)
	if cracked > 0:
		scales_cracked.emit(cracked, chain)
	for cause in mummies_out:
		mummies_removed.emit(mummies_out[cause], cause)
	if not sand_out.is_empty():
		sand_crumbled.emit(sand_out, "power")
	if not seal_out.is_empty():
		seal_broken.emit(seal_out, "power")
	# Blocks above a removed block can make a chain when they fall.
	for p in removed:
		var r: int = p.y - 1
		while r >= 0:
			var b = grid[r][p.x]
			if b == null or b.s == S.CLEAR:
				break
			b.chain = true
			r -= 1


func _update_gravity(delta: float) -> void:
	var crushed := []
	for r in range(ROWS - 2, -1, -1):
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.s == S.SWAP or b.s == S.CLEAR:
				continue
			var below = grid[r + 1][c]
			# Negative sand block: a block falling onto it crushes it; the falling block drops into the gap.
			if below != null and below.sp == "sand" and below.s == S.IDLE and b.s == S.FALL:
				crushed.append([Vector2i(c, r + 1), below])
				grid[r + 1][c] = null
				below = null
			var below_falling: bool = below != null and below.s == S.FALL
			if below == null or below_falling:
				if b.s != S.FALL:
					b.s = S.FALL
					# Starts hanging; if the one below is already falling, follow its rhythm.
					b.fall = below.fall if below_falling else -hang_time
				b.fall += delta
				if below == null and b.fall >= FALL_STEP:
					b.fall -= FALL_STEP
					grid[r + 1][c] = b
					grid[r][c] = null
					b.fy = -CELL
			elif b.s == S.FALL:
				b.s = S.IDLE
				b.fall = 0.0
				b.pop = POP_TIME * 0.5
	if not crushed.is_empty():
		var cells := []
		for rec in crushed:
			var cell: Vector2i = rec[0]
			_remember_destroyed(rec[1])
			cells.append(cell)
			var rr: int = cell.y - 1
			while rr >= 0:
				var ab = grid[rr][cell.x]
				if ab == null or ab.s == S.CLEAR:
					break
				ab.chain = true
				rr -= 1
		sand_crumbled.emit(cells, "fall")
	for c in COLS:
		var b = grid[ROWS - 1][c]
		if b != null and b.s == S.FALL:
			b.s = S.IDLE
			b.fall = 0.0
			b.pop = POP_TIME * 0.5
	var fy_speed := CELL / FALL_STEP
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.fy < 0.0:
				b.fy = minf(0.0, b.fy + fy_speed * delta)


func _idle_type(r: int, c: int) -> int:
	var b = grid[r][c]
	if b == null or b.s != S.IDLE or b.sp == "scale" or b.sp == "mummy" or b.sp == "sand" or b.sp == "seal":
		return -1
	return b.t


## Cells (Vector2i) that form lines of 3+ equal idle blocks. Apep's scales, red mummies, sand and seal never match.
func find_matches() -> Dictionary:
	var mark := {}
	for r in ROWS:
		var c := 0
		while c < COLS:
			var t := _idle_type(r, c)
			if t < 0:
				c += 1
				continue
			var e := c + 1
			while e < COLS and _idle_type(r, e) == t:
				e += 1
			if e - c >= 3:
				for k in range(c, e):
					mark[Vector2i(k, r)] = true
			c = e
	for c in COLS:
		var r := 0
		while r < ROWS:
			var t := _idle_type(r, c)
			if t < 0:
				r += 1
				continue
			var e := r + 1
			while e < ROWS and _idle_type(e, c) == t:
				e += 1
			if e - r >= 3:
				for k in range(r, e):
					mark[Vector2i(c, k)] = true
			r = e
	return mark


## Wild tile: completes a trio in any position (A W A, A A W or W A A).
func _resolve_wildcards() -> void:
	var at := func(p: Vector2i):
		if p.x < 0 or p.x >= COLS or p.y < 0 or p.y >= ROWS:
			return null
		return grid[p.y][p.x]
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.s != S.IDLE or b.sp != "wild":
				continue
			var here := Vector2i(c, r)
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				var pairs := []
				pairs.append([Vector2i(here.x - d.x, here.y - d.y), Vector2i(here.x + d.x, here.y + d.y)])
				pairs.append([Vector2i(here.x - d.x, here.y - d.y), Vector2i(here.x - d.x * 2, here.y - d.y * 2)])
				pairs.append([Vector2i(here.x + d.x, here.y + d.y), Vector2i(here.x + d.x * 2, here.y + d.y * 2)])
				for pair in pairs:
					var b1 = at.call(pair[0])
					var b2 = at.call(pair[1])
					var ok: bool = b1 != null and b2 != null and b1.s == S.IDLE and b2.s == S.IDLE
					if ok and b1.sp == "" and b2.sp == "" and b1.t == b2.t:
						b.t = b1.t
						b.sp = ""
						break
				if b.sp == "":
					break


## Special rewards: turns idle blocks into blocks with an effect.
func spawn_special(kind: String, count: int) -> int:
	var places := []
	for r in ROWS - 2:
		for c in COLS:
			var b = grid[r][c]
			if b == null or (b.s == S.IDLE and b.sp == ""):
				places.append(Vector2i(c, r))
	# Shuffle so they do not always appear in the same corner or the bottom rows.
	for i in range(places.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = places[i]
		places[i] = places[j]
		places[j] = tmp
	var made := 0
	for p in places:
		if made >= count:
			break
		var old = grid[p.y][p.x]
		var t: int = rng.randi_range(0, types - 1) if old == null else int(old.t)
		var b = new_block(t)
		b.sp = kind
		grid[p.y][p.x] = b
		b.pop = POP_TIME
		made += 1
	return made


## Anubis spell 4 (Duat Flames): true while the current blocks_cleared emit came from a burned block detonating its
## symbol (set at the start of _start_matches, cleared at the next _start_matches / destroy_cells emit).
var last_duat_blast := false


func _start_matches() -> void:
	last_duat_blast = false
	var mark := find_matches()
	if mark.is_empty():
		return
	# Anubis spell 4 (Chamas do Duat): a burned block caught in a match detonates every normal block of the
	# same symbol on the whole board (special blocks stay intact). The detonated blocks clear with the match.
	var burn_types := {}
	for p in mark:
		var mb = grid[p.y][p.x]
		if mb != null and bool(mb.get("burn", false)):
			burn_types[int(mb.t)] = true
	if not burn_types.is_empty():
		last_duat_blast = true
		for dr in ROWS:
			for dc in COLS:
				var db = grid[dr][dc]
				if db != null and db.s == S.IDLE and db.fy >= 0.0 and String(db.sp) == "" and burn_types.has(int(db.t)):
					mark[Vector2i(dc, dr)] = true
	var is_chain := false
	for p in mark:
		if grid[p.y][p.x].chain:
			is_chain = true
	var from_move := (not is_chain) and _pending_move
	if from_move:
		_pending_move = false
		_pending_cols.clear()
	last_clear_from_move = from_move
	if is_chain:
		chain += 1
	var n: int = mark.size()
	var symbol := -1
	for p in mark:
		var b0 = grid[p.y][p.x]
		if b0 != null:
			symbol = int(b0.t)
			break
	if symbol < 0:
		symbol = 0
	var match_cells: Array = mark.keys()
	# Red mummies orthogonally next to any matched cell are destroyed too; they never enter the symbol tally,
	# score count or the player-move credit (the match keeps counting as its normal symbols only).
	var mummy_cells: Array = _adjacent_mummies(match_cells)
	var tally := _tally_clear(match_cells)
	var center := _mark_clear(match_cells, symbol, n)
	if not mummy_cells.is_empty():
		_mark_mummy_clear(mummy_cells, "match")
	var lvl := chain if is_chain else 1
	# Original time stop: +0.4 s per tile above 3, +1 s per chain, cap 4 s x freeze_mult (no danger multiplier).
	if not no_stop:
		if n > 3:
			rise_pause = minf(MAX_STOP * freeze_mult, rise_pause + 0.4 * (n - 3) * freeze_mult)
		if lvl > 1:
			rise_pause = minf(MAX_STOP * freeze_mult, rise_pause + 1.0 * freeze_mult)
	blocks_cleared.emit(n, lvl, false, center, symbol)
	cells_destroyed.emit(n, tally.symbol_counts, tally.radiant_counts, "", true, center)
	if not tally.diag_bursts.is_empty():
		last_bursts = tally.bursts
		destroy_cells(tally.diag_bursts, "light_burst", false)


## A player swap is tracked until it settles: only a match that happens meanwhile is credited to the move.
func _note_player_move(cols: Array) -> void:
	_pending_move = true
	for col in cols:
		if not _pending_cols.has(col):
			_pending_cols.append(col)


## Once the swapped columns rest without a match, the move failed (the next step reports it).
func _resolve_pending_move() -> void:
	if not _pending_move:
		return
	for col in _pending_cols:
		for r in ROWS:
			var b = grid[r][col]
			if b != null and (b.s == S.SWAP or b.s == S.FALL):
				return
	_pending_move = false
	_pending_cols.clear()
	move_failed.emit()


func move_pending() -> bool:
	return _pending_move


## Light Burst breaks every stone around the marked one (the whole 3x3 ring, creator 2026-12-16).
const LIGHT_BURST_RING := [Vector2i(-1, -1), Vector2i(0, -1), Vector2i(1, -1), Vector2i(-1, 0), Vector2i(1, 0), Vector2i(-1, 1), Vector2i(0, 1), Vector2i(1, 1)]


## The light bursts of the clear being resolved: [{origin, cells}] (read by the game's VFX on `cells_destroyed`).
var last_bursts := []


func _tally_clear(cells: Array) -> Dictionary:
	var symbol_counts := {}
	var radiant_counts := {}
	var diag_bursts := []
	var bursts := []
	var seen_diag := {}
	for p in cells:
		var b = grid[p.y][p.x]
		if b == null:
			continue
		if b.sp == "mummy" or b.sp == "sand" or b.sp == "seal":
			continue
		var sym := int(b.t)
		symbol_counts[sym] = int(symbol_counts.get(sym, 0)) + 1
		if b.sp == "radiant":
			radiant_counts[sym] = int(radiant_counts.get(sym, 0)) + 1
		elif b.sp == "light_burst":
			var arms := []
			for d in LIGHT_BURST_RING:
				var q: Vector2i = p + d
				if q.x >= 0 and q.x < COLS and q.y >= 0 and q.y < ROWS:
					arms.append(q)
					if not seen_diag.has(q):
						seen_diag[q] = true
						diag_bursts.append(q)
			bursts.append({"origin": p, "cells": arms})
	return {"symbol_counts": symbol_counts, "radiant_counts": radiant_counts, "diag_bursts": diag_bursts, "bursts": bursts}


func _mark_clear(cells: Array, symbol: int = -1, count: int = 0) -> Vector2:
	if cells.is_empty():
		return Vector2.ZERO
	cells.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	var det := "" if symbol < 0 else TileFx.mode_for(symbol, count)
	var center := Vector2.ZERO
	var cracked := 0
	for p in cells:
		for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var q: Vector2i = p + d
			if q.x >= 0 and q.x < COLS and q.y >= 0 and q.y < ROWS and not cells.has(q):
				var nb = grid[q.y][q.x]
				if nb != null and nb.sp == "scale" and nb.s == S.IDLE:
					cracked += _crack(nb)
	if cracked > 0:
		scales_cracked.emit(cracked, chain)
	var i := 0
	for p in cells:
		var b = grid[p.y][p.x]
		b.s = S.CLEAR
		if b.mode == "" and det != "" and b.sp != "mummy" and b.sp != "sand" and b.sp != "seal":
			b.mode = det
		var delay := mini(i, 12) * CLEAR_STAGGER
		b.timer = CLEAR_TIME + delay
		b.fx_total = FX_TIME + delay
		b.fx_t = FX_TIME + delay
		b.chain = false
		b.fall = 0.0
		b.sx = 0.0
		b.pop = POP_TIME
		center += cell_center(p)
		i += 1
	return center / cells.size()


func _update_chain_flags() -> void:
	var active := false
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null:
				continue
			if b.s == S.CLEAR:
				active = true
				continue
			if not b.chain:
				continue
			if b.s == S.IDLE:
				var supported := r == ROWS - 1
				if not supported:
					var below = grid[r + 1][c]
					supported = below != null and below.s != S.CLEAR and below.s != S.FALL
				if supported:
					b.chain = false
					continue
			active = true
	if not active and chain > 1:
		var finished := chain
		chain = 1
		chain_finished.emit(finished)


func any_clearing() -> bool:
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.CLEAR:
				return true
	return false


func row_occupied(r: int) -> bool:
	for c in COLS:
		if grid[r][c] != null:
			return true
	return false


func in_danger() -> bool:
	for r in 3:
		if row_occupied(r):
			return true
	return false


func _update_rise(delta: float) -> void:
	if push_active:
		return
	if rise_pause > 0.0:
		rise_pause = maxf(0.0, rise_pause - delta)
		return
	if any_clearing():
		return
	if row_occupied(0):
		if top_wrap:
			grace = 0.0   # Anubis's linen wrap: the rise stays locked at the top and never tops out while it lasts
			return
		grace += delta
		if grace >= grace_time:
			over = true
			drag_active = false
			topped_out.emit()
		return
	grace = 0.0
	rise_offset += rise_speed * rise_mult * delta
	if rise_offset >= CELL:
		_shift_up()


func _shift_up() -> void:
	for r in range(0, ROWS - 1):
		grid[r] = grid[r + 1]
	var row := []
	for c in COLS:
		row.append(new_block(next_row[c], next_seeds[c]))
	if next_coin_col >= 0 and next_coin_col < COLS:
		row[next_coin_col].sp = "coin"
	if radiant_enabled and rng.randf() < 0.08:
		var rc := rng.randi_range(0, COLS - 1)
		if rc != next_coin_col:
			row[rc].sp = "radiant"
	grid[ROWS - 1] = row
	rise_offset = maxf(0.0, rise_offset - CELL)
	if row_occupied(0):
		rise_offset = 0.0
	if drag_active:
		drag_cell.y -= 1
		if drag_cell.y < 0:
			drag_active = false
	_new_next_row()


## Manual raise (swipe on a pillar): starts a smooth one-row transition. If the previous row is still
## sliding when a raise is requested, that push is landed first so a held pillar can chain rows.
func raise_now() -> bool:
	if over or not running or row_occupied(0) or any_clearing():
		return false
	if push_active:
		_update_push(PUSH_TIME)
		if over or row_occupied(0) or any_clearing():
			return false
	rise_pause = 0.0
	push_from = rise_offset
	push_t = 0.0
	push_active = true
	return true


func _swappable(b) -> bool:
	if b != null and (b.sp == "scale" or b.sp == "mummy"):
		return false
	return b == null or b.s == S.IDLE or b.s == S.SWAP


## Swaps (r, c) with (r, c + 1). Swapping next to falling blocks is allowed, including putting a block
## under one that is hanging.
func try_swap(r: int, c: int) -> bool:
	if over or r < 0 or r >= ROWS or c < 0 or c + 1 >= COLS:
		return false
	var a = grid[r][c]
	var b = grid[r][c + 1]
	if a == null and b == null:
		return false
	if not _swappable(a) or not _swappable(b):
		return false
	grid[r][c] = b
	grid[r][c + 1] = a
	if a != null:
		a.s = S.SWAP
		a.timer = SWAP_TIME
		a.sx0 = -CELL
		a.sx = -CELL
	if b != null:
		b.s = S.SWAP
		b.timer = SWAP_TIME
		b.sx0 = CELL
		b.sx = CELL
	_wear_sand(a, Vector2i(c + 1, r))
	_wear_sand(b, Vector2i(c, r))
	_note_player_move([c, c + 1])
	return true


## Vertical swap (r, c) with (r + dir, c). Same rule as the horizontal swap. Only used when allow_vertical_swap.
func try_swap_vertical(r: int, c: int, dir: int) -> bool:
	var other := r + dir
	if over or c < 0 or c >= COLS or r < 0 or r >= ROWS or other < 0 or other >= ROWS:
		return false
	var a = grid[r][c]
	var b = grid[other][c]
	if a == null and b == null:
		return false
	if not _swappable(a) or not _swappable(b):
		return false
	grid[r][c] = b
	grid[other][c] = a
	if a != null:
		a.s = S.SWAP
		a.timer = SWAP_TIME
		a.sy0 = -CELL * float(dir)
		a.sy = a.sy0
	if b != null:
		b.s = S.SWAP
		b.timer = SWAP_TIME
		b.sy0 = CELL * float(dir)
		b.sy = b.sy0
	_wear_sand(a, Vector2i(c, other))
	_wear_sand(b, Vector2i(c, r))
	_note_player_move([c])
	return true


## Negative sand block: every player swap involving it wears the filter one step (0..SAND_MOVES); the third swap
## crumbles it once the swap animation settles (see _update_swaps).
func _wear_sand(b, cell: Vector2i) -> void:
	if b == null or b.sp != "sand":
		return
	b.sand_moves = int(b.get("sand_moves", 0)) + 1
	sand_worn.emit(cell, int(b.sand_moves))


func idle_counts() -> Array:
	var counts := []
	counts.resize(6)
	counts.fill(0)
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.IDLE and b.sp != "scale" and b.sp != "mummy" and b.sp != "sand" and b.sp != "seal":
				counts[b.t] += 1
	return counts


func _cells_of_type(t: int) -> Array:
	var cells := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.IDLE and b.t == t and b.sp != "scale" and b.sp != "mummy" and b.sp != "sand" and b.sp != "seal":
				cells.append(Vector2i(c, r))
	return cells


func _is_idle(r: int, c: int) -> bool:
	if r < 0 or r >= ROWS or c < 0 or c >= COLS:
		return false
	var b = grid[r][c]
	return b != null and b.s == S.IDLE


## Destroys the given cells (idle blocks only) as a power/spell/item effect. Scales in the area crack instead.
## Supports both legacy signature (cells, silent: bool, mode: String) and spell signature (cells, source_spell: String, is_true_match: bool).
func destroy_cells(cells: Array, arg2 = false, arg3 = "") -> int:
	var silent := false
	var mode := ""
	var source_spell := ""
	var is_true_match := false
	if arg2 is String:
		source_spell = arg2
		is_true_match = bool(arg3) if arg3 is bool else false
	else:
		silent = bool(arg2)
		mode = String(arg3)
	var valid := []
	var cracked := 0
	for p in cells:
		if _is_idle(p.y, p.x) and grid[p.y][p.x].sp == "scale":
			cracked += _crack(grid[p.y][p.x])
		elif _is_idle(p.y, p.x) and not valid.has(p):
			valid.append(p)
	if cracked > 0:
		scales_cracked.emit(cracked, 1)
	if valid.is_empty():
		return 0
	if mode != "":
		for p in valid:
			grid[p.y][p.x].mode = mode
			grid[p.y][p.x].fx_t = FX_TIME
	var tally := _tally_clear(valid)
	var sym := -1
	for p in valid:
		if grid[p.y][p.x].sp != "mummy" and grid[p.y][p.x].sp != "sand" and grid[p.y][p.x].sp != "seal":
			sym = int(grid[p.y][p.x].t)
			break
	if sym < 0:
		sym = int(grid[valid[0].y][valid[0].x].t)
	var center := _mark_clear(valid, sym, valid.size())
	for p in valid:
		var vb = grid[p.y][p.x]
		if vb.sp == "mummy":
			vb.mummy_cause = "power"
	if not silent:
		last_clear_from_move = false
		last_duat_blast = false
		blocks_cleared.emit(valid.size(), 1, not is_true_match, center, sym)
		cells_destroyed.emit(valid.size(), tally.symbol_counts, tally.radiant_counts, source_spell, is_true_match, center)
	if not tally.diag_bursts.is_empty():
		last_bursts = tally.bursts
		destroy_cells(tally.diag_bursts, "light_burst", false)
	return valid.size()


## Returns deduplicated cells on the board that can participate in a match-3 in one swap.
func find_matchable_cells() -> Array:
	var found := {}
	for r in ROWS:
		for c in COLS:
			var a = grid[r][c]
			if not _swappable(a):
				continue
			if c + 1 < COLS:
				var b = grid[r][c + 1]
				if _swappable(b) and (a != null or b != null):
					grid[r][c] = b
					grid[r][c + 1] = a
					var mh := find_matches()
					grid[r][c] = a
					grid[r][c + 1] = b
					for q in mh:
						var orig: Vector2i = q
						if q == Vector2i(c, r):
							orig = Vector2i(c + 1, r)
						elif q == Vector2i(c + 1, r):
							orig = Vector2i(c, r)
						if grid[orig.y][orig.x] != null:
							found[orig] = true
			if allow_vertical_swap and r + 1 < ROWS:
				var d = grid[r + 1][c]
				if _swappable(d) and (a != null or d != null):
					grid[r][c] = d
					grid[r + 1][c] = a
					var mv := find_matches()
					grid[r][c] = a
					grid[r + 1][c] = d
					for q in mv:
						var orig: Vector2i = q
						if q == Vector2i(c, r):
							orig = Vector2i(c, r + 1)
						elif q == Vector2i(c, r + 1):
							orig = Vector2i(c, r)
						if grid[orig.y][orig.x] != null:
							found[orig] = true
	return found.keys()


## Marks up to `count` random idle normal blocks in the bottom 3 rows as `light_burst`.
func mark_light_burst(count: int) -> Array:
	var pool := []
	for r in range(maxi(0, ROWS - 3), ROWS):
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.IDLE and b.sp == "":
				pool.append(Vector2i(c, r))
	if pool.size() < count:
		for r in range(0, maxi(0, ROWS - 3)):
			for c in COLS:
				var b = grid[r][c]
				if b != null and b.s == S.IDLE and b.sp == "":
					pool.append(Vector2i(c, r))
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var marked := []
	for i in mini(count, pool.size()):
		var p: Vector2i = pool[i]
		grid[p.y][p.x].sp = "light_burst"
		grid[p.y][p.x].pop = POP_TIME
		marked.append(p)
	return marked


## Marks `count` idle normal blocks as `radiant` (gives 1.5x base spell charge on clear; see SpellController).
func spawn_radiant(count: int = 1) -> int:
	var pool := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.IDLE and b.sp == "":
				pool.append(Vector2i(c, r))
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var made := 0
	for i in mini(count, pool.size()):
		var p: Vector2i = pool[i]
		grid[p.y][p.x].sp = "radiant"
		grid[p.y][p.x].pop = POP_TIME
		made += 1
	return made


# ---------------- God powers (each god has its own visual signature on the tiles) ----------------

## Ra: clears every tile of the most common symbol.
func power_clear_most_common(mode: String = "") -> int:
	var counts := idle_counts()
	var best := -1
	for t in counts.size():
		if counts[t] > 0 and (best < 0 or counts[t] > counts[best]):
			best = t
	if best < 0:
		return 0
	return destroy_cells(_cells_of_type(best), false, mode)


## Isis: the rarest symbol present becomes the most common one.
func power_transmute() -> int:
	var counts := idle_counts()
	var most := -1
	var least := -1
	for t in counts.size():
		if counts[t] <= 0:
			continue
		if most < 0 or counts[t] > counts[most]:
			most = t
	for t in counts.size():
		if counts[t] <= 0 or t == most:
			continue
		if least < 0 or counts[t] < counts[least]:
			least = t
	if most < 0 or least < 0:
		return 0
	var cells := _cells_of_type(least)
	for p in cells:
		grid[p.y][p.x].t = most
		grid[p.y][p.x].mode = "drop"
		grid[p.y][p.x].fx_t = FX_TIME
	return cells.size()


func is_empty() -> bool:
	for r in ROWS:
		for c in COLS:
			if grid[r][c] != null:
				return false
	return true


func top_idle_row() -> int:
	for r in ROWS:
		for c in COLS:
			if _is_idle(r, c):
				return r
	return -1


## Bastet (and the retry): clears the n highest rows that hold idle blocks.
func power_clear_top(n: int, silent: bool = false, mode: String = "") -> int:
	var top := top_idle_row()
	if top < 0:
		return 0
	var cells := []
	for r in range(top, mini(ROWS, top + n)):
		for c in COLS:
			cells.append(Vector2i(c, r))
	return destroy_cells(cells, silent, mode)


# ---------------- Apep's scales ----------------

## A scale turns back into the normal tile it hides (its symbol `t`), with a crack animation.
func _crack(b) -> int:
	if b == null or b.sp != "scale":
		return 0
	b.sp = ""
	b.crack_t = CRACK_TIME
	b.pop = POP_TIME
	return 1


## Apep's rock (the old scale) is a grey boulder that the finger breaks: every tap chips it, the tenth removes it
## and the stones above fall into the gap. Matches next to it still crack it open (_crack).
func tap_rock(cell: Vector2i) -> void:
	var b = grid[cell.y][cell.x]
	if b == null or b.sp != "scale" or b.s != S.IDLE:
		return
	b.hits = int(b.get("hits", 0)) + 1
	b.pop = POP_TIME * 0.7
	if b.hits >= rock_hits:
		grid[cell.y][cell.x] = null
		rock_hit.emit(cell, b.hits, true)
	else:
		rock_hit.emit(cell, b.hits, false)


func scale_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "scale":
				n += 1
	return n


## Apep drops `count` scales on top of random columns (never on a full column). Returns how many fell.
func drop_scales(count: int) -> int:
	var cols := []
	for c in COLS:
		if column_top(c) != 0:
			cols.append(c)
	var made := 0
	while made < count and not cols.is_empty():
		var c: int = cols.pop_at(rng.randi_range(0, cols.size() - 1))
		var top := column_top(c)
		var r := ROWS - 1 if top < 0 else top - 1
		if r < 0:
			continue
		var b = new_block(rng.randi_range(0, types - 1))
		b.sp = "scale"
		b.fy = -CELL * float(r + 2)
		b.pop = POP_TIME
		grid[r][c] = b
		made += 1
	return made


## Thoth's power and the Ibis: every scale cracks at once.
func crack_all_scales() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "scale" and b.s == S.IDLE:
				n += _crack(b)
	if n > 0:
		scales_cracked.emit(n, 1)
	return n


# ---------------- Red mummies ----------------
# A red mummy is a fully wrapped block (sp == "mummy") that never matches normal symbols and cannot be dragged.
# It is destroyed by 5 taps (reuses `hits`, same as Apep's rock), by any match orthogonally next to it, or by
# powers/spells. Every MUMMY_CYCLE seconds of board time an idle mummy shakes from MUMMY_WARN on and then swaps
# with a safe orthogonal neighbour, never creating a match and never counting as a player move.

## True while a red mummy is in the warning half of its cycle (elapsed >= MUMMY_WARN, before its self-move).
func mummy_shake(b) -> bool:
	return b != null and b.sp == "mummy" and b.s == S.IDLE and float(b.get("mummy_t", 0.0)) >= MUMMY_WARN


func mummy_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "mummy":
				n += 1
	return n


## Red mummies fall from the sky on top of random non-full columns, entering above the well with a negative `fy`
## and settling by the normal gravity/visual path. Returns how many were created.
func drop_mummies(count: int) -> int:
	var cols := []
	for c in COLS:
		if column_top(c) != 0:
			cols.append(c)
	var made := 0
	while made < count and not cols.is_empty():
		var c: int = cols.pop_at(rng.randi_range(0, cols.size() - 1))
		var top := column_top(c)
		var r := ROWS - 1 if top < 0 else top - 1
		if r < 0:
			continue
		var b = new_block(rng.randi_range(0, types - 1))
		b.sp = "mummy"
		b.fy = -CELL * float(r + 2)
		b.pop = POP_TIME
		b.mummy_t = 0.0
		grid[r][c] = b
		made += 1
	return made


## Negative sand blocks fall from the sky on top of random non-full columns, entering above the well with a negative
## `fy` like the mummies. They are swappable but never match; each player swap wears them (3 swaps crumble them)
## and a falling block landing on one crushes it. Returns how many were created.
func drop_sand(count: int) -> int:
	var cols := []
	for c in COLS:
		if column_top(c) != 0:
			cols.append(c)
	var made := 0
	while made < count and not cols.is_empty():
		var c: int = cols.pop_at(rng.randi_range(0, cols.size() - 1))
		var top := column_top(c)
		var r := ROWS - 1 if top < 0 else top - 1
		if r < 0:
			continue
		var b = new_block(rng.randi_range(0, types - 1))
		b.sp = "sand"
		b.fy = -CELL * float(r + 2)
		b.pop = POP_TIME
		b.sand_moves = 0
		grid[r][c] = b
		made += 1
	return made


func sand_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "sand":
				n += 1
	return n


## Drops negative seal blocks from the sky on top of random non-full columns (own wave): universal grey stone
## blocks with no figure and no symbol colour. They fall like any block and stay until tapped 6 times.
func drop_seal(count: int) -> int:
	var cols := []
	for c in COLS:
		if column_top(c) != 0:
			cols.append(c)
	var made := 0
	while made < count and not cols.is_empty():
		var c: int = cols.pop_at(rng.randi_range(0, cols.size() - 1))
		var top := column_top(c)
		var r := ROWS - 1 if top < 0 else top - 1
		if r < 0:
			continue
		var b = new_block(rng.randi_range(0, types - 1))
		b.sp = "seal"
		b.hits = 0
		b.fy = -CELL * float(r + 2)
		b.pop = POP_TIME
		grid[r][c] = b
		made += 1
	return made


func seal_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.sp == "seal":
				n += 1
	return n


## Taps a seal block (only while idle and settled). Each tap emits seal_hit(cell, hits, false); the sixth tap removes
## it from the grid, emits seal_hit(cell, 6, true) and seal_broken([cell], "tap"), and the blocks above fall.
func tap_seal(cell: Vector2i) -> void:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return
	var b = grid[cell.y][cell.x]
	if b == null or b.sp != "seal" or b.s != S.IDLE or b.fy < 0.0:
		return
	b.hits = int(b.get("hits", 0)) + 1
	b.pop = POP_TIME * 0.7
	if b.hits >= SEAL_HITS:
		_remember_destroyed(b)
		grid[cell.y][cell.x] = null
		b.pop = 0.0
		seal_hit.emit(cell, b.hits, true)
		seal_broken.emit([cell], "tap")
	else:
		seal_hit.emit(cell, b.hits, false)


## Taps a red mummy: only while idle. The fifth tap removes it from the grid (`grid[r][c] = null`), the blocks
## above fall, and both mummy_hit and mummies_removed ("tap") are emitted.
func tap_mummy(cell: Vector2i) -> void:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return
	var b = grid[cell.y][cell.x]
	if b == null or b.sp != "mummy" or b.s != S.IDLE:
		return
	b.hits = int(b.get("hits", 0)) + 1
	b.pop = POP_TIME * 0.7
	if b.hits >= MUMMY_HITS:
		grid[cell.y][cell.x] = null
		b.mummy_t = 0.0
		mummy_hit.emit(cell, b.hits, true)
		mummies_removed.emit([cell], "tap")
	else:
		mummy_hit.emit(cell, b.hits, false)


## Advances the self-move cycle of every red mummy. Called from step(delta), the same time path tests use
## (`run_for` calls step). The timer only advances while the board is running and the mummy is idle and settled
## (`fy >= 0`), and resets on landing, on entering/leaving a swap, and whenever the mummy is not idle.
func _update_mummies(delta: float) -> void:
	if not running:
		return
	var due := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.sp != "mummy":
				continue
			if b.s != S.IDLE or b.fy < 0.0:
				b.mummy_t = 0.0
				b.throw_armed = false
				b.mummy_target = Vector2i(-1, -1)
				continue
			b.mummy_t = float(b.get("mummy_t", 0.0)) + delta
			var cell := Vector2i(c, r)
			var armed := bool(b.get("throw_armed", false))
			if armed and not _mummy_target_ok(cell, b.mummy_target):
				# the partner stopped being safe during the throw window: drop the lock (no swap with it)
				b.throw_armed = false
				b.mummy_target = Vector2i(-1, -1)
				armed = false
			if not armed and b.mummy_t >= MUMMY_CYCLE - MUMMY_THROW:
				var safe := _mummy_safe_targets(cell)
				if not safe.is_empty():
					var pick: Vector2i = safe[rng.randi_range(0, safe.size() - 1)]
					b.mummy_target = pick
					b.throw_armed = true
					mummy_throw_started.emit(cell, pick)
			if b.mummy_t >= MUMMY_CYCLE:
				due.append(cell)
	for cell in due:
		var b = grid[cell.y][cell.x]
		if b == null or b.sp != "mummy" or b.s != S.IDLE:
			continue
		var preferred := Vector2i(-1, -1)
		if bool(b.get("throw_armed", false)):
			preferred = b.mummy_target
		b.mummy_t = 0.0
		b.throw_armed = false
		b.mummy_target = Vector2i(-1, -1)
		_mummy_auto_move(cell, preferred)


## A swap partner for a red mummy must be an idle, settled, matchable block: not empty, not a scale, not
## another mummy, not a sand block, not a falling/swapping/clearing block, and not still dropping in from the sky (`fy < 0`).
func _mummy_partner_ok(b) -> bool:
	if b == null or b.s != S.IDLE:
		return false
	if b.sp == "scale" or b.sp == "mummy" or b.sp == "sand" or b.sp == "seal":
		return false
	if b.fy < 0.0:
		return false
	return true


## Safe orthogonal partners for the mummy at `cell`: idle, settled, matchable neighbours whose swap would
## not create a match (including a wildcard completing a pair).
func _mummy_safe_targets(cell: Vector2i) -> Array:
	var safe := []
	for d in MUMMY_DIRS:
		var q: Vector2i = cell + d
		if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS:
			continue
		if not _mummy_partner_ok(grid[q.y][q.x]):
			continue
		if _swap_would_match(cell, q):
			continue
		safe.append(q)
	return safe


## True while `target` is still an orthogonal safe partner of the mummy at `cell` (lock validation).
func _mummy_target_ok(cell: Vector2i, target: Vector2i) -> bool:
	if target.x < 0 or target.x >= COLS or target.y < 0 or target.y >= ROWS:
		return false
	var d := target - cell
	if absi(d.x) + absi(d.y) != 1:
		return false
	if not _mummy_partner_ok(grid[target.y][target.x]):
		return false
	return not _swap_would_match(cell, target)


## Tries the automatic orthogonal swap for the mummy at `cell`; if no neighbour is safe the mummy stays put
## (the caller already reset its timer, so the next cycle warns again). `preferred` is the partner locked
## when the bandage throw started; it is used when it is still a safe orthogonal partner, otherwise a safe
## neighbour is picked now. Returns true when it moved.
func _mummy_auto_move(cell: Vector2i, preferred := Vector2i(-1, -1)) -> bool:
	if preferred.x >= 0 and _mummy_target_ok(cell, preferred):
		_swap_blocks_animated(cell, preferred)
		mummy_moved.emit(cell, preferred)
		return true
	var safe := _mummy_safe_targets(cell)
	if safe.is_empty():
		return false
	var target: Vector2i = safe[rng.randi_range(0, safe.size() - 1)]
	_swap_blocks_animated(cell, target)
	mummy_moved.emit(cell, target)
	return true


## Simulates swapping the blocks at two cells and reports whether the result would form a match (lines of 3+,
## including one created by a wildcard completing a pair). Restores the grid before returning.
func _swap_would_match(a_cell: Vector2i, b_cell: Vector2i) -> bool:
	var a = grid[a_cell.y][a_cell.x]
	var b = grid[b_cell.y][b_cell.x]
	grid[a_cell.y][a_cell.x] = b
	grid[b_cell.y][b_cell.x] = a
	var risky := not find_matches().is_empty() or _wildcard_ready()
	grid[a_cell.y][a_cell.x] = a
	grid[b_cell.y][b_cell.x] = b
	return risky


## True when some idle wildcard would complete a same-symbol pair on the current grid (read-only twin of
## _resolve_wildcards, used to keep mummy swaps from creating a match on the next step).
func _wildcard_ready() -> bool:
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.s != S.IDLE or b.sp != "wild":
				continue
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				var pairs := [
					[Vector2i(c - d.x, r - d.y), Vector2i(c + d.x, r + d.y)],
					[Vector2i(c - d.x, r - d.y), Vector2i(c - d.x * 2, r - d.y * 2)],
					[Vector2i(c + d.x, r + d.y), Vector2i(c + d.x * 2, r + d.y * 2)],
				]
				for pair in pairs:
					var p1: Vector2i = pair[0]
					var p2: Vector2i = pair[1]
					if p1.x < 0 or p1.x >= COLS or p1.y < 0 or p1.y >= ROWS:
						continue
					if p2.x < 0 or p2.x >= COLS or p2.y < 0 or p2.y >= ROWS:
						continue
					var b1 = grid[p1.y][p1.x]
					var b2 = grid[p2.y][p2.x]
					if b1 != null and b2 != null and b1.s == S.IDLE and b2.s == S.IDLE and b1.sp == "" and b2.sp == "" and b1.t == b2.t:
						return true
	return false


## Swaps two blocks with the existing SWAP animation (sx/sx0 for horizontal, sy/sy0 for vertical) and WITHOUT
## registering a player move: no _note_player_move, no move_failed, no sequence/last_clear_from_move credit.
func _swap_blocks_animated(from: Vector2i, to: Vector2i, dur: float = SWAP_TIME) -> void:
	var a = grid[from.y][from.x]
	var b = grid[to.y][to.x]
	grid[from.y][from.x] = b
	grid[to.y][to.x] = a
	var dx := float(to.x - from.x)
	var dy := float(to.y - from.y)
	if a != null:
		a.s = S.SWAP
		a.timer = dur
		a.sw_dur = dur
		a.sx0 = -CELL * dx
		a.sx = a.sx0
		a.sy0 = -CELL * dy
		a.sy = a.sy0
	if b != null:
		b.s = S.SWAP
		b.timer = dur
		b.sw_dur = dur
		b.sx0 = CELL * dx
		b.sx = b.sx0
		b.sy0 = CELL * dy
		b.sy = b.sy0


## Unique red mummy cells orthogonally adjacent (4 neighbours, never diagonal) to any cell in `cells`.
func _adjacent_mummies(cells: Array) -> Array:
	var out := []
	var seen := {}
	for p in cells:
		for d in MUMMY_DIRS:
			var q: Vector2i = p + d
			if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS:
				continue
			if seen.has(q):
				continue
			var nb = grid[q.y][q.x]
			if nb != null and nb.sp == "mummy" and nb.s != S.CLEAR:
				seen[q] = true
				out.append(q)
	return out


## Marks red mummies as CLEAR with `cause` ("match"/"power") so _update_clears removes them, emits
## mummies_removed and lets the blocks above fall (marking their chain flags) just like normal cleared blocks.
func _mark_mummy_clear(cells: Array, cause: String) -> void:
	for p in cells:
		var b = grid[p.y][p.x]
		if b == null or b.sp != "mummy":
			continue
		# Same timer for every mummy in the batch so they are removed in the same _update_clears pass and
		# reported together in one mummies_removed(cells, cause) signal.
		b.s = S.CLEAR
		b.timer = CLEAR_TIME
		b.fx_total = FX_TIME
		b.fx_t = FX_TIME
		b.mode = ""
		b.chain = false
		b.fall = 0.0
		b.sx = 0.0
		b.sx0 = 0.0
		b.sy = 0.0
		b.sy0 = 0.0
		b.pop = POP_TIME
		b.mummy_cause = cause


# =====================================================================================================
# Anubis spell mechanics (creator, 2026-12-19)
# =====================================================================================================

## Records a block that left the board (for Anubis spell 3, Ankh do Retorno).
func _remember_destroyed(b) -> void:
	if b == null:
		return
	destroyed_history.append({"t": int(b.t), "sp": String(b.sp)})
	while destroyed_history.size() > HISTORY_MAX:
		destroyed_history.pop_front()


## Last `n` destroyed blocks, oldest -> newest. Special blocks (sp != "") only when `include_specials`.
func recent_destroyed(n: int, include_specials: bool) -> Array:
	var out := []
	for i in range(destroyed_history.size() - 1, -1, -1):
		var rec: Dictionary = destroyed_history[i]
		if String(rec.get("sp", "")) != "" and not include_specials:
			continue
		out.append({"t": int(rec.get("t", 0)), "sp": String(rec.get("sp", ""))})
		if out.size() >= n:
			break
	out.reverse()
	return out


## Replaces an idle settled block with a fresh block built from `rec` ({t, sp}) - Anubis spell 3 (Ankh).
func replace_block_with(cell: Vector2i, rec: Dictionary) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var old = grid[cell.y][cell.x]
	if old == null or old.s != S.IDLE or old.fy < 0.0:
		return false
	var nb = new_block(int(rec.get("t", 0)))
	nb.sp = String(rec.get("sp", ""))
	if nb.sp == "mummy":
		nb.mummy_t = 0.0
	nb.pop = POP_TIME
	grid[cell.y][cell.x] = nb
	return true


# ---------------- Anubis spell 1: walking mummies ----------------

## True while `cell` holds a block spell 1 (Múmia Viajante) can target: idle settled blocks except coins and
## negative blocks (red mummies, Apep rocks and sand blocks). Wildcards, radiant and gold are allowed.
func can_mummy_target(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or b.s != S.IDLE or b.fy < 0.0:
		return false
	if int(b.get("walk", 0)) != 0:
		return false
	return not (String(b.sp) in ["coin", "mummy", "scale", "sand", "seal"])


## Idle negative blocks on the board (red mummies, Apep rocks, sand and seal blocks), row-major, for Lv.3 conversion.
func negative_cells() -> Array:
	var out := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.IDLE and b.fy >= 0.0 and (b.sp == "mummy" or b.sp == "scale" or b.sp == "sand" or b.sp == "seal"):
				out.append(Vector2i(c, r))
	return out


## Starts Anubis spell 1 on a block: it is wrapped in bandages for WRAP_TIME (1.5 s) and only then becomes a
## walking mummy. Colored target: bands in its own colour, walks to close a match of its colour (sp "").
## Wildcard target or a negative block (`white`): wrapped for a white universal mummy (sp becomes "wild" at the
## end of the wrap so the wildcard resolution closes any pair when it arrives).
func make_walk_mummy(cell: Vector2i, white: bool = false) -> bool:
	if cell.x < 0 or cell.x >= COLS or cell.y < 0 or cell.y >= ROWS:
		return false
	var b = grid[cell.y][cell.x]
	if b == null or b.s != S.IDLE or b.fy < 0.0:
		return false
	if int(b.get("wrap_to", 0)) != 0 or int(b.get("walk", 0)) != 0:
		return false
	var to := 0
	if white:
		if not (b.sp == "mummy" or b.sp == "scale" or b.sp == "sand" or b.sp == "seal"):
			return false
		to = 2
	elif b.sp == "wild":
		to = 2
	else:
		if not can_mummy_target(cell):
			return false
		to = 1
	b.wrap_to = to
	b.wrap_t = WRAP_TIME
	b.mode = ""
	b.pop = POP_TIME
	return true


## Finishes the bandaging animation: the block becomes the walking mummy (white universal if wrap_to == 2).
func _finish_wrap(cell: Vector2i, b) -> void:
	var to := int(b.get("wrap_to", 0))
	b.wrap_to = 0
	b.wrap_t = 0.0
	if to == 2:
		b.sp = "wild"
		b.hits = 0
		b.crack_t = 0.0
		b.mummy_t = 0.0
		b.throw_armed = false
		b.mummy_target = Vector2i(-1, -1)
		b.walk = 2
	else:
		b.sp = ""
		b.walk = 1
	b.walk_t = WALK_FIRST
	b.pop = POP_TIME
	walker_ready.emit(cell, to == 2)


func walk_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and int(b.get("walk", 0)) != 0:
				n += 1
	return n


func wrap_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and int(b.get("wrap_to", 0)) != 0:
				n += 1
	return n


func _update_walk_mummies(delta: float) -> void:
	if not running:
		return
	# 1) bandaging animation: an independent 1.5 s beat right after the cast, before the mummy exists
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or int(b.get("wrap_to", 0)) == 0:
				continue
			b.wrap_t = maxf(0.0, float(b.get("wrap_t", 0.0)) - delta)
			if b.wrap_t <= 0.0:
				_finish_wrap(Vector2i(c, r), b)
	# 2) walking only happens during the rise stop (time stop) granted by the player's own match
	if rise_pause <= 0.0:
		for r in ROWS:
			for c in COLS:
				var b2 = grid[r][c]
				if b2 != null and int(b2.get("walk", 0)) != 0:
					b2.walk_t = WALK_FIRST
		return
	for r in ROWS:
		for c in COLS:
			var b3 = grid[r][c]
			if b3 == null or int(b3.get("walk", 0)) == 0:
				continue
			if b3.s != S.IDLE or b3.fy < 0.0:
				continue
			b3.walk_t = float(b3.get("walk_t", WALK_FIRST)) - delta
			if b3.walk_t > 0.0:
				continue
			var cell := Vector2i(c, r)
			var nxt := walk_next_cell(cell, b3)
			if nxt.x < 0:
				b3.walk_t = WALK_STEP
				continue
			b3.walk_t = WALK_STEP
			walker_stepped.emit(cell, int(b3.get("walk", 0)) == 2)
			_swap_blocks_animated(cell, nxt, WALK_ANIM)


## Next cell of the walking mummy's path to the nearest spot where it closes a match (BFS by path length;
## the final grid of each candidate path is simulated through the wildcard resolution + line check).
## Returns the first step, or (-1, -1) when no reachable block position matches.
func walk_next_cell(cell: Vector2i, mummy) -> Vector2i:
	var types := {}
	var sps := {}
	var idle := {}
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null:
				var p := Vector2i(c, r)
				types[p] = int(b.t)
				sps[p] = String(b.sp)
				idle[p] = b.s == S.IDLE and b.fy >= 0.0
	var queue := [cell]
	var paths := {cell: [cell]}
	var head := 0
	while head < queue.size():
		var p2: Vector2i = queue[head]
		head += 1
		var path: Array = paths[p2]
		if p2 != cell and _walk_path_matches(path, mummy, types, sps, idle):
			return path[1]
		for d in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
			var q: Vector2i = p2 + d
			if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS or paths.has(q):
				continue
			var nb = grid[q.y][q.x]
			if nb == null or nb.s != S.IDLE or nb.fy < 0.0 or int(nb.get("walk", 0)) != 0:
				continue
			if nb.sp == "scale" or nb.sp == "mummy" or nb.sp == "sand" or nb.sp == "seal":
				continue
			paths[q] = path + [q]
			queue.append(q)
	return Vector2i(-1, -1)


## Simulates walking `path` (swapping forward cell by cell) and reports whether the mummy's colour then forms
## a line of 3+ at the destination once wildcards resolve.
func _walk_path_matches(path: Array, mummy, types: Dictionary, sps: Dictionary, idle: Dictionary) -> bool:
	var sim_types := types.duplicate()
	var sim_sps := sps.duplicate()
	var sim_idle := idle.duplicate()
	for i in range(path.size() - 1):
		var a: Vector2i = path[i]
		var b: Vector2i = path[i + 1]
		sim_types[a] = types[b]
		sim_sps[a] = sps[b]
		sim_idle[a] = idle[b]
	var dst: Vector2i = path[path.size() - 1]
	sim_types[dst] = int(mummy.t)
	sim_sps[dst] = String(mummy.sp)
	sim_idle[dst] = true
	# mirror the board pipeline on the simulated grid: resolve wildcards, then look for a line of 3+ at dst
	var changed := true
	while changed:
		changed = false
		for p in sim_types.keys():
			if not bool(sim_idle.get(p, false)) or String(sim_sps.get(p, "")) != "wild":
				continue
			for d in [Vector2i(1, 0), Vector2i(0, 1)]:
				var pairs := [[p - d, p + d], [p - d, p - d * 2], [p + d, p + d * 2]]
				for pair in pairs:
					var p1: Vector2i = pair[0]
					var p2: Vector2i = pair[1]
					if not (sim_types.has(p1) and sim_types.has(p2)):
						continue
					if not (bool(sim_idle.get(p1, false)) and bool(sim_idle.get(p2, false))):
						continue
					if String(sim_sps.get(p1, "")) == "" and String(sim_sps.get(p2, "")) == "" and int(sim_types[p1]) == int(sim_types[p2]):
						sim_types[p] = int(sim_types[p1])
						sim_sps[p] = ""
						changed = true
						break
				if String(sim_sps.get(p, "")) == "":
					break
	var dt: int = int(sim_types.get(dst, -1))
	var run := 1
	for step in [Vector2i(1, 0), Vector2i(-1, 0)]:
		var q1: Vector2i = dst + step
		while _walk_sim_type(q1, sim_types, sim_sps, sim_idle) == dt:
			run += 1
			q1 += step
	if run >= 3:
		return true
	run = 1
	for step in [Vector2i(0, 1), Vector2i(0, -1)]:
		var q2: Vector2i = dst + step
		while _walk_sim_type(q2, sim_types, sim_sps, sim_idle) == dt:
			run += 1
			q2 += step
	return run >= 3


func _walk_sim_type(p: Vector2i, sim_types: Dictionary, sim_sps: Dictionary, sim_idle: Dictionary) -> int:
	if not sim_types.has(p) or not bool(sim_idle.get(p, false)):
		return -1
	var sp := String(sim_sps.get(p, ""))
	if sp == "scale" or sp == "mummy" or sp == "seal":
		return -1
	return int(sim_types[p])


# ---------------- Anubis spell 4: Duat flames ----------------

## Marks up to `count` random bottom blocks (the lowest block of random columns) as burned. Returns the cells.
func mark_duat_blocks(count: int) -> Array:
	var bottoms := []
	for c in COLS:
		for r in range(ROWS - 1, -1, -1):
			var b = grid[r][c]
			if b != null:
				if b.s == S.IDLE and b.fy >= 0.0 and String(b.sp) == "" and int(b.get("walk", 0)) == 0 and not bool(b.get("burn", false)):
					bottoms.append(Vector2i(c, r))
				break
	for i in range(bottoms.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp: Vector2i = bottoms[i]
		bottoms[i] = bottoms[j]
		bottoms[j] = tmp
	var out := []
	for i in mini(count, bottoms.size()):
		var p: Vector2i = bottoms[i]
		var b2 = grid[p.y][p.x]
		b2.burn = true
		b2.pop = POP_TIME
		out.append(p)
	return out


func burn_count() -> int:
	var n := 0
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and bool(b.get("burn", false)):
				n += 1
	return n


## Horus: clears the `n` tallest columns.
func power_clear_tallest(n: int, mode: String = "") -> int:
	var order := []
	for c in COLS:
		if column_height(c) > 0:
			order.append(c)
	order.sort_custom(func(a, b): return column_height(a) > column_height(b))
	var cells := []
	for c in order.slice(0, n):
		for r in ROWS:
			cells.append(Vector2i(c, r))
	return destroy_cells(cells, false, mode)


## Sekhmet: clears `n` random idle tiles in the upper half of the stack.
func power_roar(n: int, mode: String = "") -> int:
	var pool := _upper_half_cells()
	var pick := []
	while pick.size() < n and not pool.is_empty():
		pick.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return destroy_cells(pick, false, mode)


## Set: shuffles the upper half, then clears its two most common symbols there.
func power_storm(mode: String = "") -> int:
	var cells := _upper_half_cells()
	shuffle_cells(cells)
	var counts := {}
	for p in cells:
		var t: int = grid[p.y][p.x].t
		counts[t] = counts.get(t, 0) + 1
	var syms := counts.keys()
	syms.sort_custom(func(a, b): return counts[a] > counts[b])
	var hit := []
	for p in cells:
		if grid[p.y][p.x].t in syms.slice(0, 2):
			hit.append(p)
	# a destructive sky power also blasts the seal blocks resting in the upper half
	var top_s := top_idle_row()
	if top_s >= 0:
		var mid_s := top_s + int(ceil(float(ROWS - top_s) / 2.0))
		for r in range(top_s, mid_s):
			for c in COLS:
				var sb = grid[r][c]
				if sb != null and sb.sp == "seal" and sb.s == S.IDLE:
					var ps := Vector2i(c, r)
					if not hit.has(ps):
						hit.append(ps)
	return destroy_cells(hit, false, mode)


## Idle, non-scale cells in the upper half of the current stack.
func _upper_half_cells() -> Array:
	var top := top_idle_row()
	if top < 0:
		return []
	var mid := top + int(ceil(float(ROWS - top) / 2.0))
	var out := []
	for r in range(top, mid):
		for c in COLS:
			if _is_idle(r, c) and grid[r][c].sp != "scale" and grid[r][c].sp != "seal":
				out.append(Vector2i(c, r))
	return out


## Shuffles the symbols of the given idle cells in place (whirlwind, storm). Never creates a ready match
## on purpose; matches that appear are resolved by the normal flow.
func shuffle_cells(cells: Array) -> int:
	var ts := []
	for p in cells:
		ts.append(grid[p.y][p.x].t)
	for i in range(ts.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = ts[i]
		ts[i] = ts[j]
		ts[j] = tmp
	for i in cells.size():
		var b = grid[cells[i].y][cells[i].x]
		b.t = ts[i]
		b.pop = POP_TIME
	return cells.size()


func rarest_symbol() -> int:
	var counts := idle_counts()
	var least := -1
	for t in counts.size():
		if counts[t] > 0 and (least < 0 or counts[t] < counts[least]):
			least = t
	return least


## Continue after losing: clears the top and freezes the rise.
func revive() -> void:
	over = false
	grace = 0.0
	power_clear_top(4, true)
	rise_pause = 3.0


# ---------------- Sky items ----------------

func column_top(c: int) -> int:
	for r in ROWS:
		if grid[r][c] != null:
			return r
	return -1


func column_height(c: int) -> int:
	var t := column_top(c)
	return 0 if t < 0 else ROWS - t


## Target cell of a tapped item: if the point is empty, use the highest block of the column.
func item_target(cell: Vector2i) -> Vector2i:
	if cell.x < 0 or cell.x >= COLS:
		return Vector2i(-1, -1)
	if cell.y >= 0 and cell.y < ROWS and grid[cell.y][cell.x] != null:
		return cell
	var t := column_top(cell.x)
	if t < 0:
		return Vector2i(-1, -1)
	if cell.y >= 0 and cell.y > t:
		return Vector2i(cell.x, cell.y)
	return Vector2i(cell.x, t)


func apply_item(id: String, cell: Vector2i) -> int:
	var tg := item_target(cell)
	match id:
		"sun_ray", "falcon_feather", "spear":
			return _clear_column(tg)
		"flaming_disk", "scribes_reed", "yarn":
			return _clear_row(tg)
		"fire_rain":
			return _clear_random_top(6, 4)
		"tyet_knot", "sistrum":
			return _convert_neighbours(tg)
		"nile_water":
			return power_clear_top(1)
		"hot_breath":
			return power_clear_top(2)
		"wings_of_isis":
			return level_stack()
		"flame":
			return _clear_area(tg, [-1, 0, 1], [-1, 0, 1])
		"wedjat_eye":
			if tg.x < 0:
				return 0
			var cells := []
			for r in ROWS:
				cells.append(Vector2i(tg.x, r))
			for c in COLS:
				cells.append(Vector2i(c, tg.y))
			return destroy_cells(cells)
		"talon":
			if tg.x < 0:
				return 0
			var x0 := mini(tg.x, COLS - 2)
			var cells := []
			for dy in [-1, 0, 1, 2]:
				for dx in [-1, 0, 1, 2]:
					var corner: bool = (dy == -1 or dy == 2) and (dx == -1 or dx == 2)
					if not corner:
						cells.append(Vector2i(x0 + dx, tg.y + dy))
			return destroy_cells(cells)
		"crescent_moon":
			rise_pause = maxf(rise_pause, 6.0)
			return 1
		"ibis":
			var n := crack_all_scales()
			return n if n > 0 else _clear_random_top(4, 2)
		"whirlwind":
			var top := top_idle_row()
			if top < 0:
				return 0
			var cells := []
			for r in range(top, mini(ROWS, top + 4)):
				for c in COLS:
					if _is_idle(r, c) and grid[r][c].sp == "":
						cells.append(Vector2i(c, r))
			return shuffle_cells(cells)
		"sets_bolt":
			if tg.x < 0:
				return 0
			var cells := []
			for k in range(-ROWS, ROWS):
				cells.append(Vector2i(tg.x + k, tg.y + k))
			return destroy_cells(cells)
		"red_sand":
			if tg.x < 0 or not _is_idle(tg.y, tg.x) or grid[tg.y][tg.x].sp == "scale" or grid[tg.y][tg.x].sp == "seal":
				return 0
			return destroy_cells(_cells_of_type(grid[tg.y][tg.x].t))
		"feline_gaze":
			var t := rarest_symbol()
			return 0 if t < 0 else destroy_cells(_cells_of_type(t))
	return 0


func _clear_column(tg: Vector2i) -> int:
	if tg.x < 0:
		return 0
	var cells := []
	for r in ROWS:
		cells.append(Vector2i(tg.x, r))
	return destroy_cells(cells)


func _clear_row(tg: Vector2i) -> int:
	if tg.x < 0:
		return 0
	var cells := []
	for c in COLS:
		cells.append(Vector2i(c, tg.y))
	return destroy_cells(cells)


func _clear_area(tg: Vector2i, dxs: Array, dys: Array) -> int:
	if tg.x < 0:
		return 0
	var cells := []
	for dr in dys:
		for dc in dxs:
			cells.append(Vector2i(tg.x + dc, tg.y + dr))
	return destroy_cells(cells)


## `n` random idle tiles among the top `rows` rows of the stack.
func _clear_random_top(n: int, rows: int) -> int:
	var top := top_idle_row()
	if top < 0:
		return 0
	var pool := []
	for r in range(top, mini(ROWS, top + rows)):
		for c in COLS:
			if _is_idle(r, c) and grid[r][c].sp != "scale":
				pool.append(Vector2i(c, r))
	var pick := []
	for i in n:
		if pool.is_empty():
			break
		pick.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
	return destroy_cells(pick)


func _convert_neighbours(tg: Vector2i) -> int:
	if tg.x < 0 or not _is_idle(tg.y, tg.x) or grid[tg.y][tg.x].sp == "scale" or grid[tg.y][tg.x].sp == "seal":
		return 0
	var t: int = grid[tg.y][tg.x].t
	var n := 0
	for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
		var p: Vector2i = tg + d
		if _is_idle(p.y, p.x) and grid[p.y][p.x].sp != "scale" and grid[p.y][p.x].sp != "seal":
			grid[p.y][p.x].t = t
			n += 1
	return n


## Wings of Isis: moves blocks from the top of the tallest columns to the lowest ones.
func level_stack() -> int:
	var moves := 0
	for i in 40:
		var hi := -1
		var lo := -1
		for c in COLS:
			var top := column_top(c)
			if top >= 0 and (not _is_idle(top, c) or (grid[top][c] != null and grid[top][c].sp == "seal")):
				continue
			if hi < 0 or column_height(c) > column_height(hi):
				hi = c
			if lo < 0 or column_height(c) < column_height(lo):
				lo = c
		if hi < 0 or lo < 0 or column_height(hi) - column_height(lo) <= 1:
			break
		var from_r := column_top(hi)
		var b = grid[from_r][hi]
		grid[from_r][hi] = null
		var to_r := column_top(lo)
		to_r = ROWS - 1 if to_r < 0 else to_r - 1
		grid[to_r][lo] = b
		b.fy = -CELL * 0.6
		moves += 1
	return moves


# ---------------- Particles ----------------

func burst(at: Vector2, col: Color, amount: int = 10) -> void:
	for i in amount:
		var gold := i % 2 == 0
		var a := rng.randf_range(0.0, TAU)
		var sp := rng.randf_range(80.0, 260.0)
		particles.append({
			"p": at + Vector2(rng.randf_range(-20, 20), rng.randf_range(-20, 20)),
			"v": Vector2(cos(a), sin(a)) * sp + Vector2(0, -120),
			"life": rng.randf_range(0.45, 0.8), "max": 0.8,
			"col": Color("ffd86a") if gold else col.lightened(0.2),
			"size": rng.randf_range(2.5, 4.5) if gold else rng.randf_range(4.0, 7.0),
			"sq": not gold,
		})


func _update_particles(delta: float) -> void:
	var keep := []
	for q in particles:
		q.life -= delta
		if q.life <= 0.0:
			continue
		q.v.y += 520.0 * delta
		q.p += q.v * delta
		keep.append(q)
	particles = keep


# ---------------- Input (dragging) ----------------

func cell_center(p: Vector2i) -> Vector2:
	return Vector2(p.x * CELL + CELL * 0.5, p.y * CELL - rise_offset + CELL * 0.5)


func pos_to_cell(pos: Vector2) -> Vector2i:
	var c := int(floor(pos.x / CELL))
	var r := int(floor((pos.y + rise_offset) / CELL))
	if c < 0 or c >= COLS or r < 0 or r >= ROWS:
		return Vector2i(-1, -1)
	return Vector2i(c, r)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press(event.position)
		else:
			release()
		accept_event()
	elif event is InputEventMouseMotion:
		if drag_active:
			drag(event.position)
			accept_event()
		elif _buf_active:
			_buf_pos = event.position
			accept_event()


func _update_input_buffer(delta: float) -> void:
	if not _buf_active:
		return
	_buf_t -= delta
	if _buf_t <= 0.0 or not running or over:
		_buf_active = false
		return
	var cell := pos_to_cell(_buf_pos)
	if cell.x < 0:
		return
	var b = grid[cell.y][cell.x]
	if b != null and b.s == S.IDLE:
		_buf_active = false
		press(_buf_pos)


func press(pos: Vector2) -> void:
	if not running or over:
		return
	var cell := pos_to_cell(pos)
	if cell.x < 0:
		return
	var b = grid[cell.y][cell.x]
	if b == null or b.s == S.CLEAR:
		return
	if b.s == S.FALL:
		_buf_active = true
		_buf_pos = pos
		_buf_t = INPUT_BUFFER
		return
	_buf_active = false
	if b.sp == "scale":
		tap_rock(cell)
		return
	if b.sp == "mummy":
		tap_mummy(cell)
		return
	# Negative seal block: swappable like a normal block (never matches), but a press without dragging counts as a tap.
	_seal_tap_cell = Vector2i(-1, -1)
	if b.sp == "seal":
		_seal_tap_cell = cell
		_seal_tap_pos = pos
		_seal_tap_moved = false
	drag_active = true
	drag_cell = cell
	drag_px = pos.x
	drag_start = pos


## Release of the pointer: a negative seal block tapped without dragging takes one of its 6 taps.
func release() -> void:
	var was_drag := drag_active
	drag_active = false
	_buf_active = false
	if was_drag and _seal_tap_cell.x >= 0 and not _seal_tap_moved and running and not over:
		tap_seal(_seal_tap_cell)
	_seal_tap_cell = Vector2i(-1, -1)
	_seal_tap_moved = false


func drag(pos: Vector2) -> void:
	if not running or over:
		drag_active = false
		return
	drag_px = pos.x
	if _seal_tap_cell.x >= 0 and (absf(pos.x - _seal_tap_pos.x) > 14.0 or absf(pos.y - _seal_tap_pos.y) > 14.0):
		_seal_tap_moved = true
	var dx := pos.x - drag_start.x
	var dy := pos.y - drag_start.y
	if allow_vertical_swap and absf(dy) > absf(dx) and absf(dy) >= CELL * 0.45:
		if drag_cell.y >= 0 and grid[drag_cell.y][drag_cell.x] != null:
			var vdir := 1 if dy > 0.0 else -1
			if try_swap_vertical(drag_cell.y, drag_cell.x, vdir):
				_seal_tap_moved = true
				drag_cell.y += vdir
				drag_start = pos
		return
	var target := clampi(int(floor(pos.x / CELL)), 0, COLS - 1)
	var guard := 0
	while target != drag_cell.x and guard < COLS:
		guard += 1
		if drag_cell.y < 0 or grid[drag_cell.y][drag_cell.x] == null:
			drag_active = false
			return
		var dir := 1 if target > drag_cell.x else -1
		var left := mini(drag_cell.x, drag_cell.x + dir)
		if try_swap(drag_cell.y, left):
			_seal_tap_moved = true
			drag_cell.x += dir
		else:
			break


# ---------------- Drawing ----------------

func _tile_styles(t: int) -> Array:
	if not _styles.has(t):
		var base: Color = colors[t]
		match t:
			-1: base = Color("d9bd85")  # areia
			-2: base = Color("e8b84a")  # ouro
			-3: base = Color("9a9a9e")  # curinga: cinza
		var outer := StyleBoxFlat.new()
		outer.bg_color = base.darkened(0.6)
		outer.set_corner_radius_all(12)
		outer.anti_aliasing = true
		var inner := StyleBoxFlat.new()
		inner.bg_color = base.darkened(0.08)
		inner.set_corner_radius_all(10)
		inner.border_width_top = 3
		inner.border_width_left = 2
		inner.border_color = base.lightened(0.3)
		inner.anti_aliasing = true
		_styles[t] = [outer, inner]
	return _styles[t]


func _draw() -> void:
	if draw_background:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.165, 0.122, 0.102, 0.9))
		for c in COLS:
			if c % 2 == 0:
				draw_rect(Rect2(c * CELL, 0, CELL, size.y), Color(1, 0.9, 0.7, 0.03))
	var danger_cols := {}
	if in_danger() and draw_background:
		var a := 0.14 + 0.1 * sin(anim_time * 8.0)
		draw_rect(Rect2(0, 0, size.x, CELL * 3), Color(0.9, 0.12, 0.05, a))
		for c in COLS:
			var t := column_top(c)
			if t >= 0 and t <= 2:
				danger_cols[c] = true
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null:
				continue
			var p := Vector2(c * CELL + b.sx, r * CELL - rise_offset + b.fy + b.sy)
			if danger_cols.has(c) and b.s == S.IDLE:
				p.y -= absf(sin(anim_time * 9.0 + c * 0.9)) * 6.0
			if b.s == S.SWAP:
				var k: float = 1.0 - clampf(b.timer / SWAP_TIME, 0.0, 1.0)
				p.y -= sin(k * PI) * 12.0
			if b.sp == "mummy" and mummy_shake(b):
				p.x += sin(anim_time * 38.0 + c * 1.7) * 3.0
				p.y += cos(anim_time * 31.0 + r * 1.3) * 1.5
			if drag_active and Vector2i(c, r) == drag_cell and b.s == S.IDLE:
				p.x += clampf(drag_px - (c * CELL + CELL * 0.5), -CELL * DRAG_LEAN, CELL * DRAG_LEAN)
			var sc := _pop_scale(b)
			var rot := 0.0
			if sc != Vector2.ONE or rot != 0.0:
				draw_set_transform(p + Vector2(CELL * 0.5, CELL * 0.5), rot, sc)
				_draw_block(Vector2(-CELL * 0.5, -CELL * 0.5), b.t, b, b.seed)
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			else:
				_draw_block(p, b.t, b, b.seed)
	for c in COLS:
		var p := Vector2(c * CELL, ROWS * CELL - rise_offset)
		_draw_block(p, next_row[c], null, next_seeds[c])
		draw_rect(Rect2(p, Vector2(CELL, CELL)), Color(0, 0, 0, 0.6))
	if drag_active and drag_cell.y >= 0:
		var b = grid[drag_cell.y][drag_cell.x]
		if b != null:
			var p := Vector2(drag_cell.x * CELL + b.sx, drag_cell.y * CELL - rise_offset + b.fy + b.sy)
			if b.s == S.IDLE:
				p.x += clampf(drag_px - (drag_cell.x * CELL + CELL * 0.5), -CELL * DRAG_LEAN, CELL * DRAG_LEAN)
			draw_rect(Rect2(p + Vector2(1, 1), Vector2(CELL - 2, CELL - 2)), Ui.GOLD, false, 4.0)
	for q in particles:
		var col: Color = q.col
		col.a = clampf(q.life / 0.5, 0.0, 1.0)
		if q.sq:
			draw_rect(Rect2(q.p - Vector2(q.size, q.size) * 0.5, Vector2(q.size, q.size)), col)
		else:
			draw_circle(q.p, q.size, col)


func _pop_scale(b) -> Vector2:
	if b == null or b.pop <= 0.0:
		return Vector2.ONE
	var k: float = clampf(b.pop / POP_TIME, 0.0, 1.0)
	var s := k * k
	return Vector2(1.0 + 0.24 * s, 1.0 - 0.18 * s)


func _draw_block(pos: Vector2, t: int, b, seed_value: int) -> void:
	var rect := Rect2(pos + Vector2(3, 3), Vector2(CELL - 6, CELL - 6))
	var k := 1.0
	# The tile stays visible while it transforms; it only shrinks at the end, slowly.
	if b != null and b.s == S.CLEAR and b.timer < 0.28:
		k = maxf(0.0, b.timer / 0.28)
		if k <= 0.02:
			return
		rect = rect.grow(-(1.0 - k) * rect.size.x * 0.42)
	if b != null and b.mode != "":
		TileFx.draw(self, rect, t, b.mode, clampf(1.0 - b.fx_t / b.fx_total, 0.0, 1.0), anim_time, b.seed)
		return
	if b != null and b.sp == "scale":
		_draw_scale(rect, seed_value, 1.0, 0.0)
		return
	if b != null and b.sp == "mummy":
		_draw_mummy(rect, seed_value, b)
		return
	var is_sand: bool = b != null and b.sp == "sand"
	var is_gold: bool = b != null and b.sp == "gold"
	var is_wild: bool = b != null and b.sp == "wild"
	var style_id := t
	if is_sand:
		style_id = -1
	elif is_gold:
		style_id = -2
	elif is_wild:
		style_id = -3
	var st := _tile_styles(style_id)
	draw_style_box(st[0], rect)
	var face := Rect2(rect.position + Vector2(3, 2), rect.size - Vector2(6, 8))
	draw_style_box(st[1], face)
	var base: Color = colors[style_id] if style_id >= 0 else st[1].bg_color
	# Texture: grainy sand with dunes and cracks, or speckled stone.
	if is_sand and k >= 1.0:
		var h0 := seed_value
		for i in 26:
			h0 = (h0 * 1103515245 + 12345) & 0x7fffffff
			var gx := face.position.x + 4.0 + float(h0 % 1000) / 1000.0 * (face.size.x - 8.0)
			h0 = (h0 * 1103515245 + 12345) & 0x7fffffff
			var gy := face.position.y + 4.0 + fmod(float(h0 % 1000) / 1000.0 * (face.size.y - 8.0) + anim_time * 6.0, face.size.y - 8.0)
			draw_circle(Vector2(gx, gy), 1.0 + float(i % 3) * 0.5,
				Color("8a6a3c") if i % 3 == 0 else Color("f4e3bb"))
		for i in 3:
			var yy := face.position.y + face.size.y * (0.3 + 0.22 * float(i))
			draw_line(Vector2(face.position.x + 5, yy),
				Vector2(face.end.x - 5, yy + sin(float(seed_value + i) * 1.7) * 5.0),
				Color("a8864e"), 1.2, true)
		draw_rect(Rect2(face.position.x, face.end.y - 8.0, face.size.x, 8.0), Color("b8935b"))
	elif k >= 1.0:
		var h := seed_value
		for i in 7:
			h = (h * 1103515245 + 12345) & 0x7fffffff
			var fx := 6.0 + float(h % 1000) / 1000.0 * (face.size.x - 12.0)
			h = (h * 1103515245 + 12345) & 0x7fffffff
			var fy := 6.0 + float(h % 1000) / 1000.0 * (face.size.y - 12.0)
			var dark := i % 2 == 0
			draw_circle(face.position + Vector2(fx, fy), 1.6 + float(i % 3) * 0.6,
				Color(0, 0, 0, 0.16) if dark else Color(1, 1, 1, 0.12))
	# Carved hieroglyph: dark groove, light lower edge and cream inlay.
	var c := face.get_center()
	var s := CELL * 0.27 * k * (1.0 + 0.025 * sin(anim_time * 2.0 + float(seed_value % 100)))
	var groove := base.darkened(0.6)
	Ui.draw_symbol(self, c + Vector2(0, 2.0 * k), t, s * 1.08, base.lightened(0.35), base.lightened(0.35))
	Ui.draw_symbol(self, c, t, s * 1.12, groove, groove)
	Ui.draw_symbol(self, c, t, s, Color("f3e6c8"), base.darkened(0.25))
	if is_gold:
		var spin := anim_time * 1.4 + float(seed_value % 100)
		for i in 3:
			var a := TAU * float(i) / 3.0 + spin
			var bob := sin(anim_time * 3.5 + float(i) * 2.0) * 4.0
			var pc := c + Vector2(cos(a), sin(a)) * s * 0.9 + Vector2(0, bob)
			draw_circle(pc, 5.5, Color("f0c14b"))
			draw_arc(pc, 5.5, 0, TAU, 12, Color("7a5410"), 1.2, true)
		draw_arc(c, s * 1.32, -PI * 0.3 + spin * 0.4, PI * 1.2 + spin * 0.4, 28, Color("ffe7a0"), 2.5, true)
		if fmod(anim_time * 1.6 + float(seed_value % 7) * 0.2, 1.0) < 0.18:
			draw_line(c + Vector2(-s * 1.5, 0), c + Vector2(s * 1.5, 0), Color("fff6c8"), 2.0, true)
			draw_line(c + Vector2(0, -s * 1.5), c + Vector2(0, s * 1.5), Color("fff6c8"), 2.0, true)
	elif is_wild:
		var spin := anim_time * 1.1
		var hue := 0.5 + 0.5 * sin(anim_time * 2.6 + float(seed_value % 100))
		var wc := Color("c8d6e8").lerp(Color("f0d8a0"), hue)
		for i in 4:
			var a := TAU * float(i) / 4.0 + spin
			var p0 := c + Vector2(cos(a), sin(a)) * s * 0.7
			var p1 := c + Vector2(cos(a + 0.5), sin(a + 0.5)) * s * 1.25
			draw_line(p0, p1, wc, 3.0, true)
		draw_circle(c, s * 0.45, Color("6f7480"))
		Ui.draw_symbol(self, c, t, s * 0.5, Color("eef2f6"), Color("6f7480"))
		draw_arc(c, s * 1.38, spin, spin + PI * 1.4, 30, wc, 2.5, true)
		var dot := c + Vector2(cos(spin * 2.0), sin(spin * 2.0)) * s * 1.38
		draw_circle(dot, 3.5, Color("f6ead0"))
	if b != null and b.crack_t > 0.0:
		# the scale's skin splits and falls away from the tile it was hiding
		var q: float = b.crack_t / CRACK_TIME
		_draw_scale(rect, seed_value, q, 1.0 - q)


## Apep's scale, after the Inherkhau tomb painting (MET 30.4.1): serpent blue body, rows of carbon spots
## along the edges, dark contour. `alpha` fades it, `crack` 0..1 opens it along jagged lines.
func _draw_scale(rect: Rect2, seed_value: int, alpha: float, crack: float) -> void:
	var body := Color("9898b8", alpha)
	var shade := Color("495372", alpha)
	var ink := Color("2e2626", alpha)
	var r := rect.grow(-2.0)
	if crack <= 0.0:
		draw_rect(r, body)
		draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.62), Vector2(r.size.x, r.size.y * 0.38)), shade)
		var h := seed_value
		for row in 2:
			for i in 5:
				h = (h * 1103515245 + 12345) & 0x7fffffff
				var x := r.position.x + (float(i) + 0.5 + float(h % 100) / 400.0) * r.size.x / 5.0
				var y := r.position.y + (0.18 if row == 0 else 0.8) * r.size.y + float(h % 7) - 3.0
				draw_circle(Vector2(x, y), 3.2 + float(h % 3) * 0.4, ink)
		draw_rect(r, ink, false, 3.0)
		return
	# cracking: two halves slide apart and fall
	var off := crack * r.size.y * 0.6
	var left := PackedVector2Array([r.position, r.position + Vector2(r.size.x * 0.55, 0),
		r.position + Vector2(r.size.x * 0.4, r.size.y * 0.5), r.position + Vector2(r.size.x * 0.5, r.size.y),
		r.position + Vector2(0, r.size.y)])
	var right := PackedVector2Array([r.position + Vector2(r.size.x * 0.55, 0), r.position + Vector2(r.size.x, 0),
		r.end, r.position + Vector2(r.size.x * 0.5, r.size.y), r.position + Vector2(r.size.x * 0.4, r.size.y * 0.5)])
	for poly_side in [[left, -1.0], [right, 1.0]]:
		var pts: PackedVector2Array = poly_side[0]
		var moved := PackedVector2Array()
		for v in pts:
			moved.append(v + Vector2(poly_side[1] * off * 0.5, off))
		draw_colored_polygon(moved, body)
		moved.append(moved[0])
		draw_polyline(moved, ink, 2.5, true)


## Placeholder red mummy (2D legacy board): crimson wrappings crossed by pale bandage bands; dark chips show
## tap damage. The final art arrives after the prototypes are approved.
func _draw_mummy(rect: Rect2, seed_value: int, b) -> void:
	var outer := Color("4a0f0c")
	var body := Color("b2261c")
	var shade := Color("7e1812")
	var band := Color("e0a48f")
	draw_rect(rect, outer)
	var r := rect.grow(-4.0)
	draw_rect(r, body)
	draw_rect(Rect2(r.position + Vector2(0, r.size.y * 0.58), Vector2(r.size.x, r.size.y * 0.42)), shade)
	var cx := r.get_center().x
	var half := r.size.x * 0.5 - 3.0
	var slant := r.size.y * 0.12
	for i in 4:
		var yy := r.position.y + r.size.y * (float(i) + 0.5) / 4.0
		draw_line(Vector2(cx - half, yy - slant), Vector2(cx + half, yy + slant), band, 5.0, true)
	var hits := int(b.get("hits", 0)) if b != null else 0
	for i in mini(hits, MUMMY_HITS - 1):
		var h := (seed_value + i * 997) & 0x7fffffff
		var q := r.position + Vector2(8.0 + float(h % 1000) / 1000.0 * (r.size.x - 16.0),
			8.0 + float((h / 7) % 1000) / 1000.0 * (r.size.y - 16.0))
		draw_circle(q, 3.0 + float(i % 2), Color(0.12, 0.03, 0.02, 0.75))
	draw_rect(r, outer, false, 2.5)
