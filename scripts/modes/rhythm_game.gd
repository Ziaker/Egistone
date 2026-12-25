extends RefCounted
## Set spell 4 (rhythm): 3 / 4 / 5 random plain resting blocks light up one after another; each has one
## right moment. A block tapped within RHYTHM_WINDOW of its moment becomes musical (Board block field `music`).
## No look and no sound here: the signals carry everything the artist needs.

signal lit(i: int, cell: Vector2i)
signal hit(i: int, cell: Vector2i)
signal missed(i: int, cell: Vector2i)
signal finished(hits: int)

const RHYTHM_STEP := 1.04      # s between moments
const RHYTHM_LEAD := 1.04      # s from a block lighting up to its moment
const RHYTHM_WINDOW := 0.18    # s to each side of the moment

var cells: Array = []          # Vector2i plain resting blocks, in playing order
var index := 0                 # first block still without a result (the one that is lit now)
var results: Array = []        # "" pending, "hit" or "miss" for each cell
var time_to_moment := 0.0      # seconds left to the moment of `index` (negative once it passed)
var elapsed := 0.0
var bonus := 0.0               # music bonus a hit block gets (0.20 / 0.35 / 0.50)
var hits := 0
var done := false
var board = null
var _lit: Array = []


static func moment_time(i: int) -> float:
	return float(i) * RHYTHM_STEP + RHYTHM_LEAD


static func lit_time(i: int) -> float:
	return float(i) * RHYTHM_STEP


func _resting_plain(b) -> bool:
	if b == null or b.s != Board.S.IDLE or float(b.fy) < 0.0 or String(b.sp) != "":
		return false
	return int(b.get("walk", 0)) == 0 and int(b.get("wrap_to", 0)) == 0 and not bool(b.get("burn", false)) \
		and not bool(b.get("lit", false)) and float(b.get("morph", 0.0)) <= 0.0 and float(b.get("scorch", 0.0)) <= 0.0 \
		and float(b.get("bound", 0.0)) <= 0.0 and int(b.get("drum", 0)) == 0 and float(b.get("music", 0.0)) <= 0.0


## True when `bd` has at least one plain resting block the mini-game can pick.
func has_targets(bd) -> bool:
	if bd == null:
		return false
	for r in Board.ROWS:
		for c in Board.COLS:
			if _resting_plain(bd.grid[r][c]):
				return true
	return false


## Chooses `count` random plain resting blocks of `board_ref`; the first one lights at once.
func setup(board_ref, count: int, p_bonus: float, rng: RandomNumberGenerator = null) -> Array:
	board = board_ref
	bonus = p_bonus
	cells = []
	results = []
	_lit = []
	var pool := []
	if board != null:
		for r in Board.ROWS:
			for c in Board.COLS:
				var b = board.grid[r][c]
				if _resting_plain(b):
					pool.append(Vector2i(c, r))
	var dice: RandomNumberGenerator = rng if rng != null else (board.rng if board != null else RandomNumberGenerator.new())
	for i in range(pool.size() - 1, 0, -1):
		var j := dice.randi_range(0, i)
		var tmp: Vector2i = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	for i in mini(count, pool.size()):
		cells.append(pool[i])
		results.append("")
		_lit.append(false)
	elapsed = 0.0
	index = 0
	hits = 0
	done = cells.is_empty()
	if done:
		time_to_moment = 0.0
		finished.emit(0)
	else:
		_light_due()
		time_to_moment = moment_time(0)
	return cells


func tick(delta: float) -> void:
	if done or cells.is_empty():
		return
	elapsed += delta
	_light_due()
	for i in cells.size():
		if String(results[i]) == "" and elapsed > moment_time(i) + RHYTHM_WINDOW:
			_resolve(i, false)
	if not done:
		time_to_moment = moment_time(index) - elapsed


func _light_due() -> void:
	for i in cells.size():
		if not bool(_lit[i]) and elapsed >= lit_time(i):
			_lit[i] = true
			lit.emit(i, cells[i])


## Taps a block: only the rhythm cells answer; inside the window is a hit, outside loses only that block.
func tap(cell: Vector2i) -> bool:
	if done:
		return false
	for i in cells.size():
		if cells[i] != cell:
			continue
		if not bool(_lit[i]):
			return false
		if String(results[i]) != "":
			return true
		_resolve(i, absf(elapsed - moment_time(i)) <= RHYTHM_WINDOW)
		return true
	return false


## Console answer for the block that is lit now (no timing): `rhythm hit|miss` in the debug kit.
func answer(ok: bool) -> bool:
	if done or index < 0 or index >= cells.size() or not bool(_lit[index]):
		return false
	_resolve(index, ok)
	return true


func current_cell() -> Vector2i:
	if index < 0 or index >= cells.size():
		return Vector2i(-1, -1)
	return cells[index]


func is_lit(i: int) -> bool:
	return i >= 0 and i < _lit.size() and bool(_lit[i])


func _resolve(i: int, ok: bool) -> void:
	if i < 0 or i >= cells.size() or String(results[i]) != "":
		return
	results[i] = "hit" if ok else "miss"
	if ok:
		hits += 1
		_make_musical(i)
		hit.emit(i, cells[i])
	else:
		missed.emit(i, cells[i])
	while index < cells.size() and String(results[index]) != "":
		index += 1
	if index >= cells.size():
		done = true
		time_to_moment = 0.0
		finished.emit(hits)
	else:
		time_to_moment = moment_time(index) - elapsed


func _make_musical(i: int) -> void:
	if board == null:
		return
	var cell: Vector2i = cells[i]
	var b = board.grid[cell.y][cell.x]
	if b != null:
		b.music = bonus
