extends Control
## The foot of the loading screen (docs/decisions.md §23, creator 2026-12-24): a strip in the dark ink of the drawing, cut by its own stroke, with
##   - left: an hourglass. Standing, "Starts by itself"; lying down, "Waits for you" (Settings.infinite_loading)
##   - middle: the dots of the loading; once it is ready and waiting, "Another curiosity" takes their place
##   - right: "Another curiosity" with its sheets while it loads, then "Skip »"
## Everything is drawn by hand in the ink of the drawing: no boxes, no technical text.

signal toggle_infinite
signal next_pressed
signal skip_pressed

const BAND_H := 128.0
const BTN := Vector2(158, 50)
const BTN_UP := 53.0         # top of the buttons, from the bottom of the screen
const MARGIN := 40.0
const FS := 23               # two short lines beside each icon
const ROW_UP := 46.0         # where the dots of the drawing go when the strip would cut them
const ROW_CLEAR := 86.0      # the strip never reaches this height in the middle
const KINDS := ["desert", "grains", "marble", "suns"]

var ink: Color               # words and lines of the icons
var mark: Color              # what is alive in them: the sand, the writing
var accent: Color            # dots and "Skip"
var infinite_on := false
var ready_to_enter := false
var progress := 0.0
var _kind := 0
var _calm := false
var _band_mat: ShaderMaterial
var _btn_inf: Button
var _btn_next: Button
var _btn_skip: Button
var _dots: Control


func setup(tr_id: String, p_area: Vector2, god := "ra", calm := false) -> void:
	size = p_area
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_calm = calm
	_kind = 4 if calm else maxi(KINDS.find(tr_id), 0)
	_build_band(god == "anubis")
	var y := p_area.y - BTN_UP

	_btn_inf = _make_ink_btn(Vector2(MARGIN, y), BTN)
	_btn_inf.pressed.connect(func(): toggle_infinite.emit())
	_btn_inf.draw.connect(_draw_glass)

	_dots = Control.new()
	_dots.position = Vector2(p_area.x * 0.5 - 92.0, p_area.y - 54.0)
	_dots.size = Vector2(184.0, 46.0)
	_dots.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dots.draw.connect(_draw_dots)
	add_child(_dots)

	_btn_next = _make_ink_btn(Vector2(p_area.x - MARGIN - BTN.x, y), BTN)
	_btn_next.pressed.connect(func(): next_pressed.emit())
	_btn_next.draw.connect(_draw_next)

	_btn_skip = _make_ink_btn(Vector2(p_area.x - 186.0, p_area.y - 54.0), Vector2(134.0, 46.0))
	_btn_skip.pressed.connect(func(): skip_pressed.emit())
	_btn_skip.draw.connect(_draw_skip)

	refresh(false, false, 0.0)


func _build_band(night: bool) -> void:
	var warm := _kind in [0, 2]      # drawn on light paper: their dark ink is plum; the others are already dark
	var ground := (Color("190f2e") if warm else Color("0b0e24")) if night else (Color("402433") if warm else Color("0e1c28"))
	ink = Color("efe7f4") if night else Color("fff0ca")
	mark = Color("7fb0ff") if night else Color("f2b84b")
	accent = Color("ff5a33") if warm else mark
	var day_trim := [Color("e8a35c"), Color("c39a52"), Color("ff3a12"), Color("f2b84b"), Color("fff0ca")]
	var night_trim := [Color("a898d8"), Color("a79dbb"), Color("4f8dff"), Color("c9b8ee"), Color("efe7f4")]
	_band_mat = ShaderMaterial.new()
	_band_mat.shader = load("res://scripts/transitions/loading_band.gdshader")
	_band_mat.set_shader_parameter("kind", _kind)
	_band_mat.set_shader_parameter("area", Vector2(size.x, BAND_H))
	_band_mat.set_shader_parameter("ink", ground)
	_band_mat.set_shader_parameter("trim", (night_trim if night else day_trim)[_kind])
	_band_mat.set_shader_parameter("lit", Color("4f8dff") if night else Color("ff3a12"))
	var band := ColorRect.new()
	band.material = _band_mat
	band.mouse_filter = Control.MOUSE_FILTER_IGNORE
	band.position = Vector2(0, size.y - BAND_H)
	band.size = Vector2(size.x, BAND_H)
	add_child(band)


## 0 = still out of the screen, 1 = in its place: it comes up with the drawing (a fade with reduced motion), never at once over the menu.
func enter(k: float) -> void:
	if _calm:
		modulate.a = k
	else:
		position.y = BAND_H * pow(1.0 - k, 3.0)


## The dots of the drawing: `up` = their height from the bottom of the screen, -1 when the drawing has none. True when they are drawn
## here, or by nobody because the button is in their place: the drawing then leaves its own out.
func take_row(up: float, alpha: float) -> bool:
	var here := up > 0.0 and up < ROW_CLEAR and _dots.visible
	_band_mat.set_shader_parameter("row_y", ROW_UP if here else -1.0)
	_band_mat.set_shader_parameter("row_a", alpha)
	return here or not _dots.visible


func refresh(p_infinite: bool, p_ready: bool, p_progress: float) -> void:
	infinite_on = p_infinite
	ready_to_enter = p_ready
	progress = clampf(p_progress, 0.0, 1.0)
	if _btn_next == null:
		return
	var waiting := ready_to_enter and infinite_on
	_dots.visible = not waiting
	_btn_skip.visible = waiting
	_btn_next.position.x = (size.x - BTN.x) * 0.5 if waiting else size.x - MARGIN - BTN.x
	_band_mat.set_shader_parameter("load_k", progress)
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
	add_child(b)
	return b


# ---------------- drawing ----------------

## "Another curiosity" -> two lines, cut at the first space.
static func two_lines(text: String) -> PackedStringArray:
	return text.split(" ", true, 1)


static func words_width(lines: PackedStringArray) -> float:
	var w := 0.0
	for l in lines:
		w = maxf(w, Ui.font("num").get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x)
	return w


func _words(b: Control, lines: PackedStringArray, x: float) -> void:
	for i in lines.size():
		b.draw_string(Ui.font("num"), Vector2(x, 21 + i * 22), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, FS, ink)


## A pen line with round ends.
func _pen(b: Control, pts: PackedVector2Array, col: Color, w: float) -> void:
	b.draw_polyline(pts, col, w, true)
	for q in pts:
		b.draw_circle(q, w * 0.5, col, true, -1.0, true)


func _curve(a: Vector2, c1: Vector2, c2: Vector2, d: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 13:
		out.append(a.bezier_interpolate(c1, c2, d, i / 12.0))
	return out


## Standing, the sand runs and the game starts by itself. Lying down, time stands still.
func _draw_glass() -> void:
	var b := _btn_inf
	b.draw_set_transform(Vector2(22, 25), PI * 0.5 if infinite_on else 0.0)
	var l := _curve(Vector2(-11, -17), Vector2(-11, -6), Vector2(-2, -5), Vector2(-2, 0))
	l.append_array(_curve(Vector2(-2, 0), Vector2(-2, 5), Vector2(-11, 6), Vector2(-11, 17)))
	var r := PackedVector2Array()
	for p in l:
		r.append(Vector2(-p.x, p.y))
	if infinite_on:
		b.draw_colored_polygon(PackedVector2Array([Vector2(1, -15), Vector2(10, -15), Vector2(9, -9), Vector2(4, -5), Vector2(1, -5)]), mark)
		b.draw_colored_polygon(PackedVector2Array([Vector2(1, 15), Vector2(10, 15), Vector2(9, 9), Vector2(4, 5), Vector2(1, 5)]), mark)
	else:
		b.draw_colored_polygon(PackedVector2Array([Vector2(-8, -9), Vector2(8, -9), Vector2(3, -4), Vector2(0, 0), Vector2(-3, -4)]), mark)
		b.draw_colored_polygon(PackedVector2Array([Vector2(-10, 16), Vector2(-5, 10), Vector2(0, 6), Vector2(5, 10), Vector2(10, 16)]), mark)
		b.draw_line(Vector2.ZERO, Vector2(0, 8), mark, 2.0, true)
	_pen(b, l, ink, 2.4)
	_pen(b, r, ink, 2.4)
	_pen(b, PackedVector2Array([Vector2(-15, -18), Vector2(15, -18.6)]), ink, 3.6)
	_pen(b, PackedVector2Array([Vector2(-15, 18.4), Vector2(15, 18)]), ink, 3.6)
	b.draw_set_transform(Vector2.ZERO)
	_words(b, two_lines(tr("LOAD_WAIT" if infinite_on else "LOAD_SELF")), 50.0)


## A written sheet, and the next one behind it.
func _draw_next() -> void:
	var b := _btn_next
	var lines := two_lines(tr("LOAD_NEXT"))
	var x := BTN.x - words_width(lines)
	var c := Vector2(x - 32.0, 25)
	_pen(b, PackedVector2Array([c + Vector2(-5, -18), c + Vector2(15, -18), c + Vector2(15, 11)]), ink, 2.4)
	_pen(b, PackedVector2Array([c + Vector2(-14, -11), c + Vector2(8, -11), c + Vector2(8, 18), c + Vector2(-14, 18), c + Vector2(-14, -11)]), ink, 2.6)
	for i in 3:
		_pen(b, PackedVector2Array([c + Vector2(-9, -4 + i * 7), c + Vector2(3 - (i % 2) * 4, -4 + i * 7)]), mark, 2.4)
	_words(b, lines, x)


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
			_dots.draw_circle(p, 3.0, Color(ink, 0.28))


func _draw_skip() -> void:
	var font := ThemeDB.fallback_font
	var fsz := 21
	var label := tr("LOAD_SKIP")
	var sz := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz)
	var x := (_btn_skip.size.x - sz.x - 20.0) * 0.5
	var y := (_btn_skip.size.y + font.get_ascent(fsz) - font.get_descent(fsz)) * 0.5
	_btn_skip.draw_string(font, Vector2(x, y), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fsz, ink)
	var ax := x + sz.x + 6.0
	var ay := _btn_skip.size.y * 0.5 + 1.0
	for dx in [0.0, 7.0]:
		_btn_skip.draw_line(Vector2(ax + dx, ay - 5.0), Vector2(ax + dx + 5.0, ay), accent, 2.3, true)
		_btn_skip.draw_line(Vector2(ax + dx, ay + 5.0), Vector2(ax + dx + 5.0, ay), accent, 2.3, true)
	var uy := y + 6.0
	_btn_skip.draw_polyline(PackedVector2Array([Vector2(x - 2.0, uy + 1.0), Vector2(x + sz.x * 0.45, uy - 1.2), Vector2(ax + 13.0, uy + 0.6)]), accent, 2.1, true)
