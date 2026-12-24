extends "res://scripts/transitions/loading_controls.gd"
## Prototype (2026-12-24): the two buttons of the loading, three ways. look = "now" | "a" | "b" | "c"
var look := "now"
var pt := true
var c_ink := Color.BLACK
var c_mark := Color.RED
var c_halo := Color.WHITE      # the ground of the drawing, kept clear around the ink
const W := 158.0
var finish := 0      # 0 straight strip; 1, 2, 3 see band.gdshader
var kind := 0
var night := false
var row_y := -1.0
var row_lit := Color.RED
var _band: ColorRect
var shade := 0.0      # black over the drawing, behind the buttons
const BAND := 62.0      # the words of the curiosity end right above it
const H := 50.0


func colours(tr_id: String, night: bool) -> void:
	var light: bool = tr_id in ["grains", "suns"]      # light ink on a dark ground
	c_halo = Color("0b0e24") if light and night else Color("0e1c28") if light else Color("e7ddf3") if night else Color("ffe9b2")
	if night:
		c_ink = Color("efe7f4") if light else Color("190f2e")
		c_mark = Color("7fb0ff") if light else Color("2456c8")
	else:
		c_ink = Color("fff0ca") if light else Color("402433")
		c_mark = Color("f2b84b") if light else Color("b3301a")


func refresh(p_infinite: bool, p_ready: bool, p_progress: float) -> void:
	super(p_infinite, p_ready, p_progress)
	if look == "now" or _btn_next == null:
		return
	var top := size.y - (53.0 if finish > 0 else 56.0)
	_btn_inf.position = Vector2(40, top)
	_btn_inf.size = Vector2(W, H)
	_btn_next.size = Vector2(W, H)
	_btn_next.position.y = top
	_btn_next.position.x = size.x * 0.5 - W * 0.5 if _btn_skip.visible else size.x - 40.0 - W


func words() -> Array:
	var on := infinite_on
	if look == "b":
		if pt:
			return [["Espera", "por você"] if on else ["Entra", "sozinho"], ["Outra", "curiosidade"]]
		return [["Waits", "for you"] if on else ["Starts", "by itself"], ["Another", "curiosity"]]
	if pt:
		return [["Ler sem", "pressa"], ["Outra", "curiosidade"]]
	return [["Read at", "my pace"], ["Another", "curiosity"]]


func _two(b: Control, lines: Array, x: float, col: Color, right := false) -> float:
	var f: Font = Ui.font("num")
	var fs := 23
	var w := 0.0
	for l in lines:
		w = maxf(w, f.get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x)
	for i in 2:
		var lw: float = f.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		b.draw_string_outline(f, Vector2(x + (w - lw if right else 0.0), 21 + i * 22), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 12, c_halo)
	for i in 2:
		var lw: float = f.get_string_size(lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		b.draw_string(f, Vector2(x + (w - lw if right else 0.0), 21 + i * 22), lines[i], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
	return w


var _halo := false

func _pen(b: Control, pts: Array, col: Color, w := 2.6, closed := false) -> void:
	var p := PackedVector2Array(pts)
	if closed:
		p.append(p[0])
	if _halo:
		col = c_halo
		w += 9.0
	for i in p.size() - 1:
		b.draw_line(p[i], p[i + 1], col, w, true)
	for q in p:
		b.draw_circle(q, w * 0.5, col, true, -1.0, true)


## Draws `what` twice: the clear ground first, then the ink.
func _ink(what: Callable) -> void:
	_halo = true
	what.call()
	_halo = false
	what.call()


func _curve(a: Vector2, c1: Vector2, c2: Vector2, d: Vector2, n := 12) -> Array:
	var out := []
	for i in n + 1:
		out.append(a.bezier_interpolate(c1, c2, d, i / float(n)))
	return out


func _arrow(b: Control, x: float, y: float, col: Color, l := 20.0) -> void:
	_pen(b, [Vector2(x, y + 0.6), Vector2(x + l * 0.5, y - 0.6), Vector2(x + l, y)], col, 3.0)
	_pen(b, [Vector2(x + l - 8, y - 8), Vector2(x + l, y), Vector2(x + l - 8, y + 8)], col, 3.0)


func _draw_infinity() -> void:
	match look:
		"now":
			super()
		"a":
			var s := [Vector2(6, 12), Vector2(32, 11), Vector2(33, 38), Vector2(7, 39)]
			_ink(func():
				_btn_inf.draw_colored_polygon(PackedVector2Array(s), c_halo)
				_pen(_btn_inf, s, c_ink, 2.8, true)
				if infinite_on:
					_pen(_btn_inf, [Vector2(12, 24), Vector2(18, 32), Vector2(37, 5)], c_mark, 4.6))
			_two(_btn_inf, words()[0], 48, c_ink)
		"b":
			_ink(func(): _glass(_btn_inf, Vector2(22, 25), infinite_on))
			_two(_btn_inf, words()[0], 50, c_ink)
		"c":
			_paper(_btn_inf, "lapis" if infinite_on else "sand", "Ler sem pressa" if pt else "Read at my pace", infinite_on, false)


func _draw_next() -> void:
	var w: Array = words()[1]
	match look:
		"now":
			super()
		"a":
			var tw := _two(_btn_next, w, W - 28 - _wide(w), c_ink, true)
			_ink(func(): _arrow(_btn_next, W - 20, 25, c_mark))
		"b":
			var tw := _wide(w)
			_ink(func(): _sheets(_btn_next, Vector2(W - tw - 32, 25)))
			_two(_btn_next, w, W - tw, c_ink)
		"c":
			_paper(_btn_next, "sand", "Outra curiosidade" if pt else "Another curiosity", false, true)


func _wide(lines: Array) -> float:
	var w := 0.0
	for l in lines:
		w = maxf(w, Ui.font("num").get_string_size(l, HORIZONTAL_ALIGNMENT_LEFT, -1, 23).x)
	return w


## Standing: the sand runs and the game starts by itself. Lying down: time stands still.
func _glass(b: Control, c: Vector2, lying: bool) -> void:
	b.draw_set_transform(c, PI * 0.5 if lying else 0.0)
	var l := _curve(Vector2(-11, -17), Vector2(-11, -6), Vector2(-2, -5), Vector2(-2, 0)) + _curve(Vector2(-2, 0), Vector2(-2, 5), Vector2(-11, 6), Vector2(-11, 17))
	var r: Array = l.map(func(p): return Vector2(-p.x, p.y))
	if _halo:
		b.draw_rect(Rect2(-15, -18, 30, 36), c_halo)
	elif lying:      # half of the sand on each side, at rest on the glass below (x is up when it lies)
		b.draw_colored_polygon(PackedVector2Array([Vector2(1, -15), Vector2(10, -15), Vector2(9, -9), Vector2(4, -5), Vector2(1, -5)]), c_mark)
		b.draw_colored_polygon(PackedVector2Array([Vector2(1, 15), Vector2(10, 15), Vector2(9, 9), Vector2(4, 5), Vector2(1, 5)]), c_mark)
	else:
		b.draw_colored_polygon(PackedVector2Array([Vector2(-8, -9), Vector2(8, -9), Vector2(3, -4), Vector2(0, 0), Vector2(-3, -4)]), c_mark)
		b.draw_colored_polygon(PackedVector2Array([Vector2(-10, 16), Vector2(-5, 10), Vector2(0, 6), Vector2(5, 10), Vector2(10, 16)]), c_mark)
		b.draw_line(Vector2(0, 0), Vector2(0, 8), c_mark, 2.0, true)
	_pen(b, l, c_ink, 2.4)
	_pen(b, r, c_ink, 2.4)
	_pen(b, [Vector2(-15, -18), Vector2(15, -18.6)], c_ink, 3.6)
	_pen(b, [Vector2(-15, 18.4), Vector2(15, 18)], c_ink, 3.6)
	b.draw_set_transform(Vector2.ZERO)


## A written sheet and the next one coming from behind it.
func _sheets(b: Control, c: Vector2) -> void:
	if _halo:
		b.draw_rect(Rect2(c + Vector2(-14, -18), Vector2(29, 36)), c_halo)
	_pen(b, [c + Vector2(-5, -18), c + Vector2(15, -18), c + Vector2(15, 11)], c_ink, 2.4)
	_pen(b, [c + Vector2(-14, -11), c + Vector2(8, -11), c + Vector2(8, 18), c + Vector2(-14, 18)], c_ink, 2.6, true)
	for i in 3:
		_pen(b, [c + Vector2(-9, -4 + i * 7), c + Vector2(3 - (i % 2) * 4, -4 + i * 7)], c_mark, 2.4)


func _paper(b: Control, kind: String, text: String, on: bool, arrow: bool) -> void:
	var s := StyleBoxTexture.new()
	s.texture = StoneUi.tex("slab_" + kind)
	s.region_rect = Rect2(0, 0, 408, 208)
	s.set_texture_margin_all(22)
	var cast: StyleBoxTexture = s.duplicate()
	cast.modulate_color = Color(0.1, 0.03, 0.08, 0.4)
	var left := 0.0 if arrow else -12.0      # away from the row of dots
	var wide := W + 12.0
	b.draw_style_box(cast, Rect2(left + 2, 6, wide, 42))
	b.draw_style_box(s, Rect2(left, 1, wide, 42))
	var f: Font = Ui.font("num")
	var fs := 22
	var w := f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var col := StoneUi.ink_for(kind)
	var x := left + (wide - w) * 0.5
	if on:
		x += 12.0
		_pen(b, [Vector2(x - 24, 22), Vector2(x - 18, 28), Vector2(x - 8, 14)], Color("f2b84b"), 3.6)
	b.draw_string(f, Vector2(x, 30), text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _draw_skip() -> void:      # as it is today; the clear ground is what makes it readable over the suns
	if look != "now":
		var f := ThemeDB.fallback_font
		var sz := f.get_string_size(tr("LOAD_SKIP"), HORIZONTAL_ALIGNMENT_LEFT, -1, 21)
		var at := Vector2((_btn_skip.size.x - sz.x - 20.0) * 0.5, (_btn_skip.size.y + f.get_ascent(21) - f.get_descent(21)) * 0.5)
		_btn_skip.draw_string_outline(f, at, tr("LOAD_SKIP"), HORIZONTAL_ALIGNMENT_LEFT, -1, 21, 12, c_halo)
		_halo = true
		_pen(_btn_skip, [at + Vector2(-2, 7), at + Vector2(sz.x + 19, 6)], c_halo, 1.0)
		for dx in [6.0, 13.0]:
			_pen(_btn_skip, [at + Vector2(sz.x + dx, -12), at + Vector2(sz.x + dx + 5, -7), at + Vector2(sz.x + dx, -2)], c_halo, 1.0)
		_halo = false
	super()


func _draw() -> void:
	if shade > 0.0:
		draw_rect(Rect2(0, size.y - BAND, size.x, BAND), Color(0, 0, 0, shade))


func dress(tr_id: String, p_night: bool, calm: bool) -> void:
	night = p_night
	kind = 4 if calm else ["desert", "grains", "marble", "suns"].find(tr_id)
	row_lit = Color("4f8dff") if night else Color("ff3a12")
	row_y = 42.0 if kind == 0 else -1.0
	if finish == 3:
		var warm: bool = tr_id in ["desert", "marble"] and not calm
		c_halo = (Color("190f2e") if warm else Color("0b0e24")) if night else (Color("402433") if warm else Color("0e1c28"))
		c_ink = Color("efe7f4") if night else Color("fff0ca")
		c_mark = Color("7fb0ff") if night else Color("f2b84b")


func add_band() -> void:
	if finish == 0:
		return
	shade = 0.0
	var sh := Shader.new()
	sh.code = FileAccess.get_file_as_string("res://tools/art/loading_botoes/band.gdshader")
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("finish", finish)
	m.set_shader_parameter("kind", kind)
	m.set_shader_parameter("area", Vector2(size.x, 120.0))
	m.set_shader_parameter("ink", c_halo if finish == 3 else c_ink)
	m.set_shader_parameter("lit", row_lit)
	var trims := [Color("e8a35c"), Color("c39a52"), Color("ff3a12"), Color("f2b84b"), Color.WHITE]
	var trims_night := [Color("a898d8"), Color("a79dbb"), Color("4f8dff"), Color("c9b8ee"), Color.WHITE]
	m.set_shader_parameter("trim", trims_night[kind] if night else trims[kind])
	_band = ColorRect.new()
	_band.material = m
	_band.mouse_filter = MOUSE_FILTER_IGNORE
	_band.position = Vector2(0, size.y - 120.0)
	_band.size = Vector2(size.x, 120.0)
	add_child(_band)
	move_child(_band, 0)
	if finish == 3:      # light words on the dark ink
		strong_ink = c_ink
		ink = c_ink
		accent = Color("ff5a33") if kind in [0, 2] else c_mark


## Where the drawing put its own row of dots; the strip gives it back in front when it reaches that far.
func find_row(mats: Array) -> void:
	row_y = -1.0
	var off: float = [20.0, 26.0, 24.0, -1.0, 26.0][kind]
	for m in mats:
		var wb = m.get_shader_parameter("words_box")
		if off > 0.0 and wb is Vector4 and m.shader.code.contains("wait_dots("):
			var up: float = size.y - (wb.y + wb.w + off)
			if up > 5.0 and up < 72.0:
				row_y = up
	print("ROW kind=%d row_y=%.1f" % [kind, row_y])


func band_state(k: float, waiting: bool) -> void:
	if _band:
		_band.material.set_shader_parameter("load_k", k)
		_band.material.set_shader_parameter("row_y", -1.0 if waiting else row_y)
