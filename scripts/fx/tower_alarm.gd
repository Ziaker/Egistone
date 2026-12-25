extends RefCounted
## How high the tower stands, for whatever warns the player of a tall tower: the row it has reached and nothing else, never how much of the
## reflex time (Board.grace) is left. 0 while Anubis's linen holds the brim. The warning itself is apep_alarm.gd.

const ROW_LEVEL := [1.0, 0.65, 0.4]     # row 0 (the brim), 1, 2
const RISE_RATE := 2.2                  # level per second
const FALL_RATE := 1.6

var target := 0.0
var level := 0.0
var hold := false   # keep the warning calm while the top rows burst after a continue


## What the tower asks for now.
static func wanted(board, lost: bool) -> float:
	if lost or board.over or board.top_wrap:
		return 0.0
	for r in ROW_LEVEL.size():
		if board.row_occupied(r):
			return ROW_LEVEL[r]
	return 0.0


## True while any stone of the top rows is still settling: bursting, falling, swapping, or hanging over an empty or bursting cell.
static func _bursting(board) -> bool:
	for r in ROW_LEVEL.size():
		for c in Board.COLS:
			var b = board.grid[r][c]
			if b == null:
				continue
			var st: int = b.s
			if st == Board.S.CLEAR or st == Board.S.FALL or st == Board.S.SWAP:
				return true
			for rr in range(r + 1, board.grid.size()):
				var below = board.grid[rr][c]
				if below == null:
					return true
				var below_st: int = below.s
				if below_st == Board.S.CLEAR:
					return true
	return false


## 0 calm, 1 the tower reached the third row, 2 the second, 3 the brim.
func step() -> int:
	return ROW_LEVEL.size() - ROW_LEVEL.find(target) if target > 0.0 else 0


## Advance the hold and the warning level toward what the tower asks for now.
func update(delta: float, board, lost: bool) -> void:
	hold = hold and _bursting(board)
	target = 0.0 if hold else wanted(board, lost)
	level = move_toward(level, target, delta * (RISE_RATE if target > level else FALL_RATE))
