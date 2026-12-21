extends Control
## Sand reference C (HUD forecast strip, 2026-12-21): a row with the icons of the next blocks that are coming
## from below. Shown only with sand option 1 + reference mode 3 (sand covers the incoming row; the strip lives on
## its own CanvasLayer above the HUD). Reads board.next_row every frame so it follows the real incoming row.
var icons: Array = []
var board: Node
var game: Node


func _process(_delta: float) -> void:
	if visible:
		queue_redraw()


func _draw() -> void:
	if board == null or icons.is_empty():
		return
	var w := size.x
	var h := size.y
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.055, 0.045, 0.035, 0.88)
	sb.border_color = Color(1.0, 0.76, 0.29, 0.92)
	sb.set_border_width_all(2)
	sb.set_corner_radius_all(14)
	draw_style_box(sb, Rect2(0, 0, w, h))
	var f := get_theme_default_font()
	draw_string(f, Vector2(16, 19), "A SEGUIR", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1.0, 0.82, 0.45))
	var n: int = int(board.COLS)
	var tile := 62.0
	var gap := 8.0
	var total := n * tile + (n - 1) * gap
	var x0 := (w - total) * 0.5
	var y0 := h - tile - 8.0
	for c in n:
		var t: int = clampi(int(board.next_row[c]), 0, icons.size() - 1)
		var x := x0 + c * (tile + gap)
		var col: Color = game._sym_color(t) if game != null else Color.WHITE
		var base := StyleBoxFlat.new()
		base.bg_color = col.darkened(0.45)
		base.border_color = Color(0.14, 0.11, 0.08, 0.95)
		base.set_border_width_all(2)
		base.set_corner_radius_all(10)
		draw_style_box(base, Rect2(x, y0, tile, tile))
		draw_texture_rect(icons[t], Rect2(x + 2, y0 + 2, tile - 4, tile - 4), false)
		draw_rect(Rect2(x + 10, y0 + tile - 5, tile - 20, 3), col)
