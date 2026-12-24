extends RefCounted
## How high the tower stands, for whatever warns the player of a tall tower: the row it has reached and nothing else, never how much of the
## reflex time (Board.grace) is left. 0 while Anubis's linen holds the brim. The warning itself is apep_alarm.gd.

const ROW_LEVEL := [1.0, 0.65, 0.4]     # row 0 (the brim), 1, 2
const RISE_RATE := 2.2                  # level per second
const FALL_RATE := 1.6

var target := 0.0
var level := 0.0


## What the tower asks for now.
static func wanted(board, lost: bool) -> float:
	if lost or board.over or board.top_wrap:
		return 0.0
	for r in ROW_LEVEL.size():
		if board.row_occupied(r):
			return ROW_LEVEL[r]
	return 0.0


## 0 calm, 1 the tower reached the third row, 2 the second, 3 the brim.
func step() -> int:
	return ROW_LEVEL.size() - ROW_LEVEL.find(target) if target > 0.0 else 0


func update(delta: float, board, lost: bool) -> void:
	target = wanted(board, lost)
	level = move_toward(level, target, delta * (RISE_RATE if target > level else FALL_RATE))
