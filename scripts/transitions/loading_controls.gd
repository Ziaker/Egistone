extends Control
## Approved in-aesthetic bottom dune controls for the loading screen (docs/decisions.md §23):
##   - Left: hand-drawn ∞ mark toggling infinite loading (synced with Settings.infinite_loading)
##   - Center (while loading) / middle (when ready): sand progress dots or "Outra →"
##   - Right: "Outra →" while loading, "Pular »" underlined in vermilion ink once ready & waiting
## Zero technical text, zero modern pills/boxes, zero extra bar.

signal toggle_infinite
signal next_pressed
signal skip_pressed

var ink := Color("6b3322")
var accent := Color("c83e1d")
var strong_ink := Color("3f2018")
var infinite_on := false
var ready_to_enter := false
var progress := 0.0
var _btn_inf: Button
var _btn_next: Button
var _btn_skip: Button
var _dots: Control


func setup(tr_id: String, p_area: Vector2) -> void:
	size = p_area
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_apply_palette(tr_id)
	var row_y := p_area.y - 54.0
	var row_h := 46.0
	var left_x := 64.0
	var right_x := p_area.x - 64.0

	_btn_inf = _make_ink_btn(Vector2(left_x - 18.0, row_y), Vector2(88.0, row_h))
	_btn_inf.pressed.connect(func(): toggle_infinite.emit())
	_btn_inf.draw.connect(_draw_infinity)
	add_child(_btn_inf)

	_dots = Control.new()
	_dots.position = Vector2(p_area.x * 0.5 - 92.0, row_y)
	_dots.size = Vector2(184.0, row_h)
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.draw.connect(_draw_dots)
	add_child(_dots)

	_btn_next = _make_ink_btn(Vector2(right_x - 130.0, row_y), Vector2(142.0, row_h))
	_btn_next.pressed.connect(func(): next_pressed.emit())
	_btn_next.draw.connect(_draw_next)
	add_child(_btn_next)

	_btn_skip = _make_ink_btn(Vector2(right_x - 122.0, row_y), Vector2(134.0, row_h))
	_btn_skip.pressed.connect(func(): skip_pressed.emit())
	_btn_skip.draw.connect(_draw_skip)
	add_child(_btn_skip)

	refresh(false, false, 0.0)


func _apply_palette(tr_id: String) -> void:
	match tr_id:
		"grains":
			ink = Color("d9b98c")
			accent = Color("f2b84b")
			strong_ink = Color("fff0ca")
		"marble":
			ink = Color("4f3126")
			accent = Color("b63a25")
			strong_ink = Color("2b1719")
		"suns":
			ink = Color("f0d29c")
			accent = Color("f3a435")
			strong_ink = Color("fff6e4")
		_:
			ink = Color("6b3322")
			accent = Color("c83e1d")
			strong_ink = Color("3f2018")


func refresh(p_infinite: bool, p_ready: bool, p_progress: float) -> void:
	infinite_on = p_infinite
	ready_to_enter = p_ready
	progress = clampf(p_progress, 0.0, 1.0)
	if _btn_next == null:
		return
	var show_skip := ready_to_enter and infinite_on
	_dots.visible = not show_skip
	_btn_skip.visible = show_skip
	if show_skip:
		_btn_next.position.x = size.x * 0.5 - _btn_next.size.x * 0.5
	else:
		_btn_next.position.x = size.x - 64.0 - 130.0
	_btn_inf.queue_redraw()
	_dots.queue_redraw()
	_btn_next.queue_redraw()
	_btn_skip.queue_redraw()


func _make_ink_btn(pos: Vector2, sz: Vector2) -> Button:
	var b := Button.new()
	b.flat = true
	b.position = pos
	b.size = sz
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	return b


func _draw_infinity() -> void:
	var c := _btn_inf.size * 0.5
	var col := accent if infinite_on else Color(ink.r, ink.g, ink.b, 0.65)
	if infinite_on:
		var pts := PackedVector2Array()
		for i in 32:
			var a := TAU * float(i) / 31.0
			pts.append(c + Vector2(cos(a) * 26.0, sin(a) * 14.0))
		_btn_inf.draw_polyline(pts, Color(accent.r, accent.g, accent.b, 0.9), 2.0, true)
	var loop_pts := PackedVector2Array()
	for i in 40:
		var t := TAU * float(i) / 39.0
		var denom := 1.0 + sin(t) * sin(t)
		var x := 18.0 * cos(t) / denom
		var y := 10.5 * sin(t) * cos(t) / denom
		loop_pts.append(c + Vector2(x, y))
	_btn_inf.draw_polyline(loop_pts, col, 2.8 if infinite_on else 2.2, true)


func _draw_dots() -> void:
	var n := 10
	var gap := 15.0
	var start_x := (_dots.size.x - float(n - 1) * gap) * 0.5
	var cy := _dots.size.y * 0.5
	var lit := int(ceil(progress * float(n)))
	for i in n:
		var p := Vector2(start_x + float(i) * gap, cy)
		if i < lit:
			_dots.draw_circle(p, 4.6, accent)
		else:
			_dots.draw_circle(p, 3.0, Color(ink.r, ink.g, ink.b, 0.28))


func _draw_next() -> void:
	var font := ThemeDB.fallback_font
	var fsz := 20
	var label := tr("LOAD_NEXT")
	var col := ink if ready_to_enter and infinite_on else Color(ink.r, ink.g, ink.b, 0.72)
	var sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
	var x := (_btn_next.size.x - sz.x - 20.0) * 0.5
	var y := (_btn_next.size.y + font.get_ascent(fsz) - font.get_descent(fsz)) * 0.5
	_btn_next.draw_string(font, Vector2(x, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, col)
	var ax := x + sz.x + 6.0
	var ay := _btn_next.size.y * 0.5 + 1.0
	_btn_next.draw_line(Vector2(ax, ay), Vector2(ax + 12.0, ay), col, 2.0, true)
	_btn_next.draw_line(Vector2(ax + 7.0, ay - 5.0), Vector2(ax + 12.5, ay), col, 2.0, true)
	_btn_next.draw_line(Vector2(ax + 7.0, ay + 5.0), Vector2(ax + 12.5, ay), col, 2.0, true)


func _draw_skip() -> void:
	var font := ThemeDB.fallback_font
	var fsz := 21
	var label := tr("LOAD_SKIP")
	var sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
	var x := (_btn_skip.size.x - sz.x - 20.0) * 0.5
	var y := (_btn_skip.size.y + font.get_ascent(fsz) - font.get_descent(fsz)) * 0.5
	_btn_skip.draw_string(font, Vector2(x, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, strong_ink)
	var ax := x + sz.x + 6.0
	var ay := _btn_skip.size.y * 0.5 + 1.0
	for dx in [0.0, 7.0]:
		_btn_skip.draw_line(Vector2(ax + dx, ay - 5.0), Vector2(ax + dx + 5.0, ay), accent, 2.3, true)
		_btn_skip.draw_line(Vector2(ax + dx, ay + 5.0), Vector2(ax + dx + 5.0, ay), accent, 2.3, true)
	var uy := y + 6.0
	var line := PackedVector2Array([
		Vector2(x - 2.0, uy + 1.0),
		Vector2(x + sz.x * 0.45, uy - 1.2),
		Vector2(ax + 13.0, uy + 0.6),
	])
	_btn_skip.draw_polyline(line, accent, 2.1, true)
