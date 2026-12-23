extends "res://scripts/board.gd"
## Board logic for the 3D Egistone mode: inherits all rules from scripts/board.gd, adding a stable uid per block
## and visual_pos() so the 3D presenter (scripts/game_3d.gd) aligns pieces exactly with 2D input.

var _uid := 0
var scripted_rows: Array = []   # rows that must come up next, before the random ones (the first lesson)


func new_block(t: int, seed_value: int = -1) -> Dictionary:
	var b := super.new_block(t, seed_value)
	_uid += 1
	b["uid"] = _uid
	return b


func _gen_next_row() -> Array:
	return super._gen_next_row() if scripted_rows.is_empty() else scripted_rows.pop_front()


func visual_pos(r: int, c: int, b) -> Vector2:
	var p := Vector2(c * CELL + b.sx, r * CELL - rise_offset + b.fy + b.sy)
	if drag_active and Vector2i(c, r) == drag_cell and b.s == S.IDLE:
		p.x += clampf(drag_px - (c * CELL + CELL * 0.5), -CELL * DRAG_LEAN, CELL * DRAG_LEAN)
		if allow_vertical_swap or allow_diagonal_swap:
			p.y += clampf(drag_py - cell_center(drag_cell).y, -CELL * DRAG_LEAN, CELL * DRAG_LEAN)
	return p
