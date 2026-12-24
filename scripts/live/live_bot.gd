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

var board: Board
var action_interval := 0.9
var _cooldown := 0.0


func setup(p_board: Board, p_interval: float = 0.9) -> void:
	board = p_board
	action_interval = maxf(0.05, p_interval)
	_cooldown = 0.0


func _process(delta: float) -> void:
	step(delta)


func step(delta: float) -> bool:
	if not is_instance_valid(board):
		return false
	_cooldown = maxf(0.0, _cooldown - delta)
	if _cooldown > 0.0 or not _board_ready():
		return false
	var move := _best_swap()
	if not move.is_empty():
		var r: int = int(move["r"])
		var c: int = int(move["c"])
		if not board.try_swap(r, c):
			return false
		_cooldown = action_interval
		bot_action.emit("swap", "%d,%d" % [r, c])
		return true
	var target := _pick_negative_tap()
	if target.is_empty():
		return false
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


func _board_ready() -> bool:
	if not board.running or board.over or board.drag_active:
		return false
	if board._board_settling() or board.any_clearing():
		return false
	return true

func _best_swap() -> Dictionary:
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
