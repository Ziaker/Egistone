extends "res://scripts/board.gd"
## Board logic for the 3D Egistone mode: inherits all rules from scripts/board.gd, adding a stable uid per block
## and visual_pos() so the 3D presenter (scripts/game_3d.gd) aligns pieces exactly with 2D input.

var _uid := 0


func new_block(t: int, seed_value: int = -1) -> Dictionary:
	var b := super.new_block(t, seed_value)
	_uid += 1
	b["uid"] = _uid
	return b


func _draw() -> void:
	pass


## Top-left of the block in board pixels, matching 2D drag/swap coordinates.
func visual_pos(r: int, c: int, b) -> Vector2:
	var p := Vector2(c * CELL + b.sx, r * CELL - rise_offset + b.fy + b.sy)
	if drag_active and Vector2i(c, r) == drag_cell and b.s == S.IDLE:
		p.x += clampf(drag_px - (c * CELL + CELL * 0.5), -CELL * DRAG_LEAN, CELL * DRAG_LEAN)
	return p
