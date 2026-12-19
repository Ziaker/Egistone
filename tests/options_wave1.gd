extends SceneTree
## Animated visual options for Wave 1 (stop countdown, chain marker, ready count, incoming row), over the real game.
## godot --path . --fixed-fps 30 -s tests/options_wave1.gd -- --fresh --out DIR     (writes DIR/<set>_<n>/f0000.jpg)

const GLYPHS := ["sun", "pyramid", "scarab", "ankh", "eye", "lotus"]
const GOLD := Color("f2b13c")
const GOLD_HI := Color("ffd874")
const INK := Color("2a160a")
const CREAM := Color("fdeccb")
const LAPIS := Color("26407e")
const DUR := {"stop": 3.6, "chain": 2.8, "ready": 4.2, "row": 3.6}
const FPS := 30.0

var ui
var fonts
var game
var out_dir := "user://options/"
var vp: SubViewport


class Draw extends Control:
	var fn: Callable
	var t := 0.0
	func _draw() -> void:
		fn.call(self, t)


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
	_run.call_deferred()


func _run() -> void:
	await process_frame
	root.get_node("Locale").apply("pt_BR")
	ui = load("res://scripts/ui/stone_ui.gd")
	fonts = load("res://scripts/ui.gd")
	game = load("res://scripts/game_3d.gd").new("ra")
	vp = SubViewport.new()
	vp.size = Vector2i(720, 1280)
	vp.own_world_3d = true
	vp.msaa_3d = root.msaa_3d
	vp.msaa_2d = root.msaa_2d
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	vp.add_child(game)
	await process_frame
	game.probe_lock = true
	game.demo_reset(7, 8)
	for i in 90:
		await process_frame
	game.board.running = false
	for set_name in DUR:
		for i in [1, 2, 3]:
			await _record(set_name, i)
	quit(0)


func _record(set_name: String, i: int) -> void:
	var dir := out_dir.path_join("%s_%d" % [set_name, i])
	DirAccess.make_dir_recursive_absolute(dir)
	var layer := CanvasLayer.new()
	layer.layer = 60
	vp.add_child(layer)
	var d := Draw.new()
	d.size = Vector2(720, 1280)
	d.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var opt := Callable(self, "_%s_%d" % [set_name, i])
	d.fn = func(c: Control, t: float) -> void:
		opt.call(c, t)
		_tag(c, "Opção %d" % i)
	layer.add_child(d)
	for f in int(DUR[set_name] * FPS):
		d.t = f / FPS
		if set_name == "row":
			game.board.rise_offset = fmod(d.t * 30.0, 72.0)
		d.queue_redraw()
		await process_frame
		await RenderingServer.frame_post_draw
		vp.get_texture().get_image().save_jpg(dir.path_join("f%04d.jpg" % f), 0.92)
	game.board.rise_offset = 0.0
	layer.queue_free()
	await process_frame


# ---------------- helpers ----------------

func _back(x: float) -> float:
	var k := clampf(x, 0.0, 1.0) - 1.0
	return 1.0 + 2.7 * k * k * k + 1.7 * k * k


func _out(x: float) -> float:
	var k := 1.0 - clampf(x, 0.0, 1.0)
	return 1.0 - k * k * k


func _phase(t: float, a: float, b: float) -> float:
	return clampf((t - a) / (b - a), 0.0, 1.0)


func _text(d: Control, s: String, at: Vector2, size: int, color: Color, kind := "num", outline := 0) -> void:
	var f: Font = fonts.font(kind)
	var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var p := at + Vector2(-w * 0.5, (f.get_ascent(size) - f.get_descent(size)) * 0.5)
	if outline > 0:
		d.draw_string_outline(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, outline, Color(INK, color.a))
	d.draw_string(f, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, size, color)


func _slab(d: Control, kind: String, r: Rect2) -> void:
	d.draw_style_box(ui.style(kind), r)


func _box(d: Control, r: Rect2, color: Color, radius: float, border := 0.0, border_color := GOLD) -> void:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(int(radius))
	b.set_border_width_all(int(border))
	b.border_color = border_color
	b.anti_aliasing = true
	d.draw_style_box(b, r)


func _tag(d: Control, s: String) -> void:
	_box(d, Rect2(14, 176, 150, 46), Color(0.05, 0.03, 0.02, 0.85), 12)
	_text(d, s, Vector2(89, 199), 27, CREAM, "body")


func _sun(d: Control, c: Vector2, r: float, rays: int, spin: float, alpha := 1.0) -> void:
	if r <= 2.0:
		return
	for k in rays:
		var dir := Vector2.from_angle(TAU * k / rays + spin)
		var side := dir.orthogonal() * r * 0.11
		d.draw_colored_polygon(PackedVector2Array([c + dir * r * 1.04 + side, c + dir * r * 1.38, c + dir * r * 1.04 - side]), Color(GOLD, alpha))
	d.draw_circle(c + Vector2(0, 8), r, Color(0, 0, 0, 0.35 * alpha), true, -1.0, true)
	d.draw_circle(c, r, Color(Color("c8741f"), alpha), true, -1.0, true)
	d.draw_circle(c + Vector2(0, -3), r * 0.9, Color(GOLD, alpha), true, -1.0, true)
	d.draw_circle(c + Vector2(0, -6), r * 0.72, Color(GOLD_HI, alpha), true, -1.0, true)


## Little squares of the slab's colour flying out from a point, with gravity.
func _burst(d: Control, c: Vector2, t: float, n: int, color: Color, speed: float, size: float) -> void:
	if t <= 0.0 or t >= 0.7:
		return
	for k in n:
		var dir := Vector2.from_angle(TAU * k / n + (k % 3) * 0.23)
		var p := c + dir * speed * (0.6 + (k % 4) * 0.17) * t + Vector2(0, 900.0 * t * t)
		var s := size * (1.0 - t / 0.7) * (0.6 + (k % 3) * 0.3)
		d.draw_set_transform(p, t * 9.0 + k, Vector2.ONE)
		d.draw_rect(Rect2(-s * 0.5, -s * 0.5, s, s), color)
		d.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## Seconds left (3, 2, 1) and how far into the current second.
func _count(t: float, start: float) -> Vector2:
	var k := t - start
	return Vector2(3.0 - floorf(k), k - floorf(k))


# ---------------- stop countdown ----------------

func _stop_1(d: Control, t: float) -> void:
	var s := _back(_phase(t, 0.1, 0.45)) * (1.0 - _phase(t, 3.2, 3.45))
	if s <= 0.01 or t < 0.1:
		return
	var n := _count(t, 0.2)
	var left := 1.0 - _phase(t, 0.2, 3.2)
	var punch := 1.0 + 0.16 * (1.0 - _phase(n.y, 0.0, 0.25))
	d.draw_set_transform(Vector2(360, 160), 0.0, Vector2.ONE * s * punch)
	d.draw_circle(Vector2(0, 6), 56.0, Color(0, 0, 0, 0.35), true, -1.0, true)
	d.draw_circle(Vector2.ZERO, 56.0, Color("24325f"), true, -1.0, true)
	d.draw_arc(Vector2.ZERO, 47.0, -PI / 2.0, -PI / 2.0 + TAU * left, 64, GOLD, 10.0, true)
	for k in 12:
		var dir := Vector2.from_angle(TAU * k / 12.0)
		d.draw_line(dir * 34.0, dir * 39.0, Color(CREAM, 0.45), 3.0, true)
	_text(d, str(clampi(int(n.x), 1, 3)), Vector2.ZERO, 54, CREAM)
	d.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _stop_2(d: Control, t: float) -> void:
	if t < 0.1:
		return
	var y := lerpf(150.0, 248.0, _back(_phase(t, 0.1, 0.5)))
	var alpha := 1.0 - _phase(t, 3.25, 3.5)
	y += _phase(t, 3.2, 3.5) * _phase(t, 3.2, 3.5) * 120.0
	d.modulate.a = alpha
	_slab(d, "sand", Rect2(128, y, 464, 46))
	d.draw_rect(Rect2(146, y + 14, 428, 18), Color("5b3416"))
	var w := 428.0 * (1.0 - _phase(t, 0.3, 3.2))
	d.draw_rect(Rect2(360 - w * 0.5, y + 14, w, 18), GOLD)
	d.draw_rect(Rect2(360 - w * 0.5, y + 14, w, 5), GOLD_HI)
	if w > 4.0 and t > 0.4:
		for side in [-1.0, 1.0]:
			for k in 6:
				var q := fmod(t * 2.2 + k / 6.0, 1.0)
				d.draw_circle(Vector2(360 + side * (w * 0.5 + 3.0 + k % 3), y + 30 + q * q * 66.0), 3.0 * (1.0 - q) + 0.8, GOLD)
	var n := _count(t, 0.3)
	var flip := absf(cos(PI * (1.0 - _phase(n.y, 0.0, 0.18))))
	d.draw_set_transform(Vector2(360, y + 21), 0.0, Vector2(1.0, maxf(flip, 0.08)))
	_slab(d, "lapis", Rect2(-42, -31, 84, 62))
	_text(d, str(clampi(int(n.x), 1, 3)), Vector2.ZERO, 46, CREAM)
	d.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _stop_3(d: Control, t: float) -> void:
	if t < 0.15 or t > 3.5:
		return
	var n := _count(t, 0.15)
	var alpha := 1.0 - _phase(t, 3.2, 3.45)
	var hit := _out(_phase(n.y, 0.0, 0.22))
	if t < 3.15:
		var ring := _phase(n.y, 0.1, 0.8)
		d.draw_arc(Vector2(360, 295), 60.0 + ring * 190.0, 0.0, TAU, 64, Color(GOLD_HI, (1.0 - ring) * 0.8), 10.0 * (1.0 - ring) + 1.0, true)
	for k in 4:
		d.draw_circle(Vector2(360, 295), 96.0 - k * 14.0, Color(1.0, 0.78, 0.3, 0.14 * alpha), true, -1.0, true)
	d.draw_set_transform(Vector2(360, 295), 0.0, Vector2.ONE * lerpf(1.9, 1.0, hit))
	_text(d, str(clampi(int(n.x), 1, 3)), Vector2.ZERO, 170, Color(CREAM, alpha * hit), "num", 26)
	d.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	_text(d, "PARADA", Vector2(360, 415), 30, Color(CREAM, alpha * _phase(t, 0.3, 0.6)), "head", 8)


# ---------------- chain marker (x2, x3, x4) ----------------

func _link(t: float) -> Vector3:
	var starts := [0.15, 0.95, 1.75]
	var i := 0
	for k in 3:
		if t >= starts[k]:
			i = k
	return Vector3(i + 2, t - float(starts[i]), i)


func _chain_1(d: Control, t: float) -> void:
	if t < 0.15 or t > 2.7:
		return
	var l := _link(t)
	var rise := _back(_phase(l.y, 0.0, 0.3))
	var y := 640.0 - rise * 40.0 - l.z * 26.0 - _phase(t, 2.4, 2.65) * 60.0
	var grow := 1.0 + l.z * 0.12
	var flip := maxf(absf(cos(PI * (1.0 - _phase(l.y, 0.0, 0.2)))), 0.08)
	d.modulate.a = 1.0 - _phase(t, 2.4, 2.65)
	_burst(d, Vector2(360, y), l.y - 0.08, 10, Color("b8713f"), 260.0, 14.0)
	d.draw_set_transform(Vector2(360, y), sin(l.y * 16.0) * 0.06 * (1.0 - _phase(l.y, 0.0, 0.5)), Vector2(grow * flip, grow))
	_slab(d, "sand", Rect2(-78, -56, 156, 112))
	_text(d, "×%d" % int(l.x), Vector2(0, -14), 66, INK)
	_text(d, "corrente", Vector2(0, 32), 22, INK, "head")
	d.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _chain_2(d: Control, t: float) -> void:
	if t < 0.15 or t > 2.7:
		return
	var l := _link(t)
	var pop := _back(_phase(l.y, 0.0, 0.32))
	var r := (52.0 + l.z * 11.0) * lerpf(0.55, 1.0, pop) * (1.0 - _phase(t, 2.45, 2.65))
	var c := Vector2(360, 620 - l.z * 22.0)
	var ring := _phase(l.y, 0.0, 0.45)
	d.draw_arc(c, r + ring * 90.0, 0.0, TAU, 64, Color(GOLD_HI, (1.0 - ring) * 0.9), 12.0 * (1.0 - ring) + 1.0, true)
	_burst(d, c, l.y, 12 + int(l.z) * 6, GOLD_HI, 340.0, 12.0)
	_sun(d, c, r, 10 + int(l.z) * 4, t * 0.9)
	if r > 20.0:
		_text(d, "×%d" % int(l.x), c + Vector2(0, -5), int(r * 0.92), INK)


func _chain_3(d: Control, t: float) -> void:
	if t < 0.15 or t > 2.7:
		return
	var l := _link(t)
	var open := _out(_phase(t, 0.15, 0.45)) * (1.0 - _phase(t, 2.45, 2.65))
	if open <= 0.02:
		return
	var stamp := lerpf(1.55, 1.0, _out(_phase(l.y, 0.0, 0.16)))
	var w := (170.0 + l.z * 26.0) * open
	var h := 100.0 + l.z * 8.0
	var c := Vector2(360, 618 - l.z * 20.0)
	_burst(d, c, l.y, 8, GOLD, 420.0, 11.0)
	d.draw_set_transform(c, -0.045, Vector2.ONE)
	_box(d, Rect2(-w * 0.5, -h * 0.5 + 9.0, w, h), Color(0, 0, 0, 0.35), h * 0.5)
	_box(d, Rect2(-w * 0.5, -h * 0.5, w, h), LAPIS, h * 0.5, 8.0)
	var sweep := _phase(l.y, 0.12, 0.55)
	if sweep > 0.0 and sweep < 1.0 and w > 80.0:
		var x := lerpf(-w * 0.5 + 24.0, w * 0.5 - 40.0, sweep)
		d.draw_colored_polygon(PackedVector2Array([Vector2(x + 14, -h * 0.5 + 10), Vector2(x + 30, -h * 0.5 + 10),
			Vector2(x + 16, h * 0.5 - 10), Vector2(x, h * 0.5 - 10)]), Color(1, 1, 1, 0.28))
	if open > 0.7:
		d.draw_set_transform(c, -0.045, Vector2.ONE * stamp)
		_text(d, "×%d" % int(l.x), Vector2.ZERO, 66, CREAM)
	d.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# ---------------- ready 3-2-1 ----------------

func _shade(d: Control, t: float) -> void:
	d.draw_rect(Rect2(0, 0, 720, 1280), Color(0.06, 0.03, 0.02, 0.45 * _phase(t, 0.0, 0.25) * (1.0 - _phase(t, 3.3, 3.6))))


func _ready_1(d: Control, t: float) -> void:
	_shade(d, t)
	var fall := _phase(t, 0.05, 0.32)
	var y := lerpf(-200.0, 625.0, fall * fall)
	var squash := sin(PI * _phase(t, 0.32, 0.5)) * 0.12
	var n := _count(t, 0.35)
	if t < 3.35:
		var hit := sin(PI * _phase(n.y, 0.0, 0.2)) * (0.07 if t > 1.0 else 0.0)
		var sh := Vector2(sin(t * 90.0), cos(t * 73.0)) * 7.0 * (1.0 - _phase(n.y, 0.0, 0.22)) * (1.0 if t > 1.3 else 0.0)
		d.draw_set_transform(Vector2(360, y) + sh, 0.0, Vector2(1.0 + squash + hit, 1.0 - squash + hit))
		_slab(d, "sand", Rect2(-130, -125, 260, 250))
		_text(d, str(clampi(int(n.x), 1, 3)), Vector2(0, -4), 190, INK)
		d.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		_burst(d, Vector2(360, 750), t - 0.32, 18, Color("d8a066"), 420.0, 18.0)
	else:
		_burst(d, Vector2(360, 625), t - 3.35, 34, Color("c8884f"), 640.0, 44.0)
		_text(d, "Vai!", Vector2(360, 610), 110, Color(CREAM, 1.0 - _phase(t, 3.6, 3.8)), "head", 18)


func _ready_2(d: Control, t: float) -> void:
	_shade(d, t)
	_text(d, "Prepare-se", Vector2(360, 500), 44, Color(CREAM, _phase(t, 0.1, 0.35) * (1.0 - _phase(t, 3.2, 3.4))), "head", 10)
	var lit := clampi(int(floorf(t - 0.35)), -1, 3)
	for k in 3:
		var fall := _back(_phase(t, 0.05 + k * 0.1, 0.4 + k * 0.1))
		var away := _phase(t, 3.35, 3.68)
		var x := 218.0 + k * 142.0 + (k - 1) * away * away * 640.0
		var y := lerpf(-90.0, 624.0, fall) - (away * away * 760.0 if k == 1 else 0.0)
		var on := lit == k
		var p := sin(PI * _phase(t - 0.35 - k, 0.0, 0.3)) if on else 0.0
		d.draw_set_transform(Vector2(x, y - p * 26.0), (k - 1) * away * 1.6, Vector2.ONE * (1.0 + p * 0.14 + (0.08 if on else 0.0)))
		_slab(d, "gold" if (on or (lit > k and t < 3.35)) else "sand", Rect2(-59, -64, 118, 128))
		_text(d, str(3 - k), Vector2(0, -2), 82, INK)
		d.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if t > 3.68:
		_text(d, "Vai!", Vector2(360, 610), 110, Color(CREAM, _phase(t, 3.68, 3.76) * (1.0 - _phase(t, 4.0, 4.18))), "head", 18)


func _ready_3(d: Control, t: float) -> void:
	_shade(d, t)
	var n := _count(t, 0.4)
	var c := Vector2(360, lerpf(1000.0, 610.0, _back(_phase(t, 0.05, 0.45))))
	if t < 3.4:
		var p := sin(PI * _phase(n.y, 0.0, 0.3)) if t > 0.4 else 0.0
		var ring := _phase(n.y, 0.0, 0.6)
		if t > 0.4:
			d.draw_arc(c, 140.0 + ring * 200.0, 0.0, TAU, 72, Color(GOLD_HI, (1.0 - ring) * 0.7), 14.0 * (1.0 - ring) + 1.0, true)
		_sun(d, c, 128.0 * (1.0 + p * 0.1), 16, t * 0.5)
		_text(d, str(clampi(int(n.x), 1, 3)), c + Vector2(0, -8), 160, INK)
	else:
		var f := _phase(t, 3.4, 3.8)
		d.draw_circle(c, 128.0 + f * 900.0, Color(1.0, 0.86, 0.45, (1.0 - f) * 0.85), true, -1.0, true)
		_text(d, "Vai!", c, 110, Color(INK, 1.0 - _phase(t, 3.65, 3.8)), "head")


# ---------------- incoming row ----------------

## The six coming stones (flat stand-ins: in the game they are the same 3D blocks as the board).
func _tiles(d: Control, y: float, height: float, shade: float, alpha := 1.0, bodies := true) -> void:
	var colors: Array = game.SYM_COLORS
	for c in 6:
		var k := clampi(int(game.board.next_row[c]), 0, 5)
		var x := 120.0 + c * 80.0
		var tint: Color = colors[k]
		if bodies:
			var face := Color(tint.darkened(shade), alpha)
			_box(d, Rect2(x + 3, y, 74, height), face, 9.0)
			d.draw_rect(Rect2(x + 9, y + 2, 62, 4), Color(face.lightened(0.28), alpha))
		var tex: Texture2D = ui.tex("glyph_" + GLYPHS[k])
		var col: Color = Color(CREAM, 0.85 * alpha) if bodies else Color(tint.lightened(0.3), alpha)
		d.draw_texture_rect(tex, Rect2(x + 16, y + (height - 48.0) * 0.5, 48, 48), false, col)


func _row_1(d: Control, t: float) -> void:
	var q := fmod(t * 30.0, 72.0) / 72.0
	_slab(d, "sand", Rect2(108, 1172, 504, 88))
	_box(d, Rect2(116, 1178, 488, 76), Color("3a2214"), 10.0)
	var h := lerpf(30.0, 72.0, q)
	_tiles(d, 1252.0 - h, h, 0.55 - 0.3 * q, 1.0)
	d.draw_rect(Rect2(116, 1178, 488, 6), Color(0, 0, 0, 0.35))
	if q > 0.85:
		d.draw_rect(Rect2(116, 1178, 488, 76), Color(1.0, 0.86, 0.45, (q - 0.85) * 2.0))


func _row_2(d: Control, t: float) -> void:
	var off := fmod(t * 30.0, 72.0)
	var q := off / 72.0
	var h := 26.0 + off * 0.75
	_tiles(d, 1250.0 - h, h, 0.32 - 0.2 * q)
	for k in 8:
		d.draw_rect(Rect2(120, 1222 + k * 5, 480, 5), Color(0.85, 0.55, 0.3, 0.12 * (k + 1)))
	for k in 14:
		var p := fmod(t * 1.3 + k * 0.173, 1.0)
		d.draw_circle(Vector2(128 + fmod(k * 97.0, 464.0), 1250.0 - h + 6.0 - p * 22.0), 3.0 * (1.0 - p) + 0.6, Color(1.0, 0.82, 0.55, 1.0 - p))
	for x in [96.0, 624.0]:
		for k in 2:
			var y := 1200.0 + k * 20.0 - fmod(t * 34.0, 20.0)
			d.draw_polyline(PackedVector2Array([Vector2(x - 14, y + 12), Vector2(x, y), Vector2(x + 14, y + 12)]), Color(CREAM, 0.55 + 0.45 * q), 6.0, true)


func _row_3(d: Control, t: float) -> void:
	var q := fmod(t * 30.0, 72.0) / 72.0
	_box(d, Rect2(116, 1176, 488, 80), Color(0.14, 0.07, 0.04, 0.92), 16.0)
	var pulse := 0.5 + 0.5 * sin(t * (4.0 + q * 10.0))
	for c in 6:
		var k := clampi(int(game.board.next_row[c]), 0, 5)
		d.draw_circle(Vector2(160 + c * 80, 1216), 20.0 + 10.0 * q + 4.0 * pulse, Color(game.SYM_COLORS[k], 0.14 + 0.3 * q), true, -1.0, true)
	_tiles(d, 1180.0, 72.0, 0.3, 0.45 + 0.55 * q, false)
