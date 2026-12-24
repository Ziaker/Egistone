extends "res://prototypes/pausa/kit.gd"
## Option 5, "Lacre": the doors of a gilded shrine shut on the board, a cord is tied and a seal is pressed on it. To play on, break the seal.

const SHADER := preload("res://prototypes/pausa/lacre.gdshader")
const CORD := preload("res://prototypes/pausa/corda.gdshader")
const SEAL := preload("res://prototypes/pausa/selo.gdshader")
const PAPER := preload("res://scripts/fx/torn_paper.gdshader")
const SEAL_BOX := Vector2(260, 220)

const LINTEL := 206.0
const GOLD_ := Color(0, 0, 0)              # in the tone drawing black is gold

var m: ShaderMaterial
var plates: Array = []             # every material of gold
var inks := {}                     # lapis, turquoise, carnelian, ebony, ivory
var panels := {}                   # id -> Rect2
var seal_at := Vector2(360, 560)
var bolt_r := Rect2()
var doors: ColorRect
var lintel: ColorRect
var bolt: ColorRect
var bolt_m: ShaderMaterial
var front: Control                 # cord, seal, docket: it shakes with the doors
var cords: Array = []              # {line, pts, shadow}
var seal: ColorRect
var seal_m: ShaderMaterial
var shards: Array = []
var docket: Control
var specks: Array = []
var dust: Control
var shake := 0.0
var rng := RandomNumberGenerator.new()
var last := ""
var heavy := false
var tint := Color.WHITE
var frieze := Rect2()
var wing_r := Rect2()              # the winged scarab
var over := 0.0                    # tall phones: the lintel stands at the top of the glass and a plinth fills the foot
var plinth: ColorRect


func build() -> void:
	gate = 1.47
	rng.seed = 9
	heavy = d.rules.size() > 0
	var info: bool = d.goal != "" or heavy
	inks = {"lapis": Color(0.035, 0.115, 0.270), "sky": Color(0.060, 0.400, 0.440), "red": Color(0.560, 0.120, 0.065), "ebony": Color(0.095, 0.052, 0.050), "ivory": Color(0.80, 0.72, 0.58)}
	if d.god == "anubis":
		inks.lapis = Color(0.105, 0.070, 0.235)
		inks.sky = Color(0.085, 0.330, 0.400)
		inks.red = Color(0.400, 0.105, 0.220)
	tint = Color(0.72, 0.70, 0.95) if d.night else Color(1, 1, 1)
	seal_at = Vector2(360, 474.0 if not info else (548.0 if not heavy else 742.0))
	bolt_r = Rect2(52, seal_at.y + 122.0, 616, 112 if not heavy else 86)
	var y := bolt_r.end.y + 26.0
	var ph := (1258.0 - y - 16.0) * 0.5
	for i in 4:
		panels[IDS[i + 1]] = Rect2(26 + (i % 2) * 342, y + floorf(i / 2.0) * (ph + 16.0), 326, ph)
		pads[IDS[i + 1]] = panels[IDS[i + 1]]
	pads["resume"] = Rect2(52, seal_at.y - 100, 616, bolt_r.end.y - seal_at.y + 108)
	over = clampf(-cam.y, 0.0, 200.0)
	frieze = Rect2(26, LINTEL + 22.0, 668, seal_at.y - 104.0 - LINTEL - 22.0)
	if not info:
		wing_r = Rect2(26, LINTEL + 22.0 - over, 668, frieze.end.y - LINTEL - 22.0 + over)
		if over > 90.0:                                        # room for both
			frieze = Rect2(26, wing_r.end.y - 98.0, 668, 98.0)
			wing_r.size.y -= 98.0 + 14.0
		else:
			frieze = Rect2()
	elif over > 90.0:
		wing_r = Rect2(26, LINTEL + 22.0 - over, 668, over - 14.0)
	m = _gold(_leaves, Vector2(W, H), Vector2.ZERO)
	m.set_shader_parameter("leaves", true)
	m.set_shader_parameter("top", LINTEL - 6.0 - over)
	m.set_shader_parameter("casts", PackedVector4Array([Vector4(bolt_r.position.x, bolt_r.position.y, bolt_r.size.x, bolt_r.size.y), Vector4(-40, -over, 800, LINTEL)]))
	doors = veil(m)
	front = Control.new()
	front.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(front)
	_rope()
	seal_m = _seal_mat(-1.0)
	seal = _seal_quad(seal_m)
	bolt_m = _gold(_bolt, bolt_r.size + Vector2(24, 24), bolt_r.position - Vector2(12, 12))
	bolt = _plate_quad(bolt_m, bolt_r.grow(12.0))
	front.add_child(bolt)
	front.move_child(bolt, 0)
	var sm := _gold(_staples, Vector2(W, 160), Vector2(0, bolt_r.get_center().y - 80))
	var st := _plate_quad(sm, Rect2(0, bolt_r.get_center().y - 80, W, 160))
	front.add_child(st)
	front.move_child(st, 1)
	st.name = "Staples"
	if over > 1.0:
		plinth = _plate_quad(_gold(_plinth, Vector2(W, over + 24.0), Vector2(0, H - 12.0)), Rect2(0, H - 12.0, W, over + 24.0))
		add_child(plinth)
	var lm := _gold(_lintel, Vector2(W, LINTEL + 12.0), Vector2(0, -over))
	lintel = _plate_quad(lm, Rect2(0, -over, W, LINTEL + 12.0))
	add_child(lintel)
	if info:
		_docket()
	dust = DrawBox.new(_draw_dust, Vector2(W, H))
	add_child(dust)


## A plate of gold from its two drawings: `draw(ci, tone)` paints heights, then colours.
func _gold(draw: Callable, sz: Vector2, p: Vector2) -> ShaderMaterial:
	var q := mat(SHADER, {"high": page(func(ci: Control) -> void: draw.call(ci, false), sz, 1.5), "tone": page(func(ci: Control) -> void: draw.call(ci, true), sz, 1.5),
		"sheet": sz, "at": p, "night": tint})
	plates.append(q)
	return q


func _plate_quad(q: ShaderMaterial, r: Rect2) -> ColorRect:
	var c := ColorRect.new()
	c.position = r.position
	c.size = r.size
	c.material = q
	c.mouse_filter = MOUSE_FILTER_IGNORE
	return c


func _all(v: Variant, k: String) -> void:
	for q in plates:
		q.set_shader_parameter(k, v)


# ---------------- the drawing of the leaves ----------------

static func _oval(c: Vector2, r: Vector2, n := 40, from := 0.0, to := TAU) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n + 1:
		var a := lerpf(from, to, float(i) / n)
		out.append(c + Vector2(cos(a) * r.x, sin(a) * r.y))
	return out


static func _frame(ci: CanvasItem, r: Rect2, w: float, col: Color) -> void:
	for q in [Rect2(r.position, Vector2(r.size.x, w)), Rect2(r.position + Vector2(0, r.size.y - w), Vector2(r.size.x, w)),
			Rect2(r.position, Vector2(w, r.size.y)), Rect2(r.position + Vector2(r.size.x - w, 0), Vector2(w, r.size.y))]:
		ci.draw_rect(q, col)


static func _hi(v: float, burnished := 0.0) -> Color:
	return Color(v, burnished, 0.0)


## The pillar of Osiris and the knot of Isis, side by side as on the outermost shrine.
static func _djed(ci: CanvasItem, c: Vector2, k: float, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-5, -10) * k, c + Vector2(5, -10) * k, c + Vector2(7, 30) * k, c + Vector2(-7, 30) * k]), col)
	ci.draw_rect(Rect2(c + Vector2(-11, 27) * k, Vector2(22, 6) * k), col)
	for i in 4:
		ci.draw_rect(Rect2(c + Vector2(-12 + i * 0.6, -31 + i * 7.4) * k, Vector2(24 - i * 1.2, 4.6) * k), col)
	ci.draw_rect(Rect2(c + Vector2(-5, -33) * k, Vector2(10, 26) * k), col)


static func _tyet(ci: CanvasItem, c: Vector2, k: float, col: Color) -> void:
	ci.draw_polyline(_oval(c + Vector2(0, -19) * k, Vector2(8.6, 11.5) * k, 26), col, 5.0 * k, true)
	ci.draw_rect(Rect2(c + Vector2(-7.5, -9) * k, Vector2(15, 7) * k), col)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-4, -4) * k, c + Vector2(4, -4) * k, c + Vector2(7.5, 33) * k, c + Vector2(-7.5, 33) * k]), col)
	for s in [-1.0, 1.0]:
		ci.draw_polyline(PackedVector2Array([c + Vector2(5 * s, -5) * k, c + Vector2(12.5 * s, 0) * k, c + Vector2(12.5 * s, 22) * k]), col, 4.8 * k, true)


## Cavetto cornice with its painted leaves, the round moulding, and the title under a winged sun.
func _lintel(ci: Control, tone: bool) -> void:
	var gold := GOLD_ if tone else _hi(1.0)
	ci.draw_rect(Rect2(0, 0, W, LINTEL), GOLD_ if tone else _hi(0.5))
	var n := 37
	var w := W / n
	for i in n:
		var x := i * w
		var leaf := PackedVector2Array([Vector2(x + 1.6, 70), Vector2(x + 1.6, 16), Vector2(x + w * 0.5, 5), Vector2(x + w - 1.6, 16), Vector2(x + w - 1.6, 70)])
		ci.draw_colored_polygon(leaf, [inks.lapis, inks.sky, inks.lapis, inks.red][i % 4] if tone else _hi(0.38))
	ci.draw_rect(Rect2(0, 72, W, 13), gold)
	for i in 60:
		ci.draw_line(Vector2(i * 12.4 - 6, 85), Vector2(i * 12.4 + 3, 72), GOLD_ if tone else _hi(0.62), 2.0, true)
	ci.draw_rect(Rect2(0, 92, W, LINTEL - 104.0), inks.lapis if tone else _hi(0.34))
	ci.draw_rect(Rect2(0, LINTEL - 9.0, W, 9), gold)
	_wings(ci, Vector2(360, 52), 330.0, tone)
	say(ci, String(d.title).to_upper(), face("head", 15), 62, Vector2(367, LINTEL - 26.0), GOLD_ if tone else _hi(1.0, 1.0), 0, 420, 2)
	for s in [-1.0, 1.0]:
		for i in 4:
			var c := Vector2(360 + s * (202 + i * 41), LINTEL - 57.0)
			if i % 2 == 0:
				_djed(ci, c, 1.02, gold)
			else:
				_tyet(ci, c, 1.02, gold)


func _wings(ci: CanvasItem, c: Vector2, span: float, tone: bool) -> void:
	var gold := GOLD_ if tone else _hi(1.0)
	ci.draw_circle(c, 39.0, gold, true, -1.0, true)
	ci.draw_circle(c, 33.0, inks.red if tone else _hi(0.80), true, -1.0, true)
	for s in [-1.0, 1.0]:
		ci.draw_polyline(PackedVector2Array([c + Vector2(s * 33, 20), c + Vector2(s * 47, 30), c + Vector2(s * 45, 14), c + Vector2(s * 55, 5), c + Vector2(s * 60, 14)]), gold, 6.0, true)


## The scarab with open wings of the pectorals of Tutankhamun, gold with glass set in it. The seam of the doors runs between its wing cases:
## when they open, the beetle parts.
func _winged(ci: CanvasItem, r: Rect2, tone: bool) -> void:
	var gold := GOLD_ if tone else _hi(1.0)
	for s in 2:
		var q := Rect2(r.position.x + s * 342, r.position.y, 326, r.size.y)
		ci.draw_rect(q, inks.sky if tone else _hi(0.34))
		_frame(ci, q, 4.0, gold)
	var k := minf(r.size.y / 142.0, 1.22)
	var c := r.get_center() + Vector2(0, 5.0 * k)
	for s in [-1.0, 1.0]:
		var up := func(u: float) -> Vector2: return c + Vector2(s * lerpf(16.0 * k, 306.0, u), (-22.0 - 27.0 * sin(PI * minf(1.0, u * 1.25) * 0.62)) * k)
		var lo := func(u: float) -> Vector2: return c + Vector2(s * lerpf(20.0 * k, 302.0, u), (52.0 * pow(1.0 - u, 0.60) - 27.0 * u) * k)
		var rim := PackedVector2Array()
		for i in 25:
			rim.append(up.call(i / 24.0))
		for i in 25:
			rim.append(lo.call(1.0 - i / 24.0))
		ci.draw_colored_polygon(rim, gold)
		for band in [[0.09, 0.36, 12], [0.45, 0.95, 17]]:           # the short feathers, then the long ones
			var n: int = band[2]
			for i in n:
				var a := 0.075 + 0.90 * i / n + 0.007
				var b := 0.075 + 0.90 * (i + 1.0) / n - 0.007
				var cell := PackedVector2Array([up.call(a).lerp(lo.call(a), band[0]), up.call(b).lerp(lo.call(b), band[0]), up.call(b).lerp(lo.call(b), band[1]), up.call(a).lerp(lo.call(a), band[1])])
				ci.draw_colored_polygon(cell, ([inks.red, inks.lapis, inks.ivory] if n == 12 else [inks.lapis, inks.lapis, inks.red])[i % 3] if tone else _hi(0.70))
	# legs, then the body in a dome of many low steps
	for s in [-1.0, 1.0]:
		ci.draw_polyline(PackedVector2Array([c + Vector2(s * 14, -28) * k, c + Vector2(s * 27, -42) * k, c + Vector2(s * 17, -57) * k]), gold, 5.0 * k, true)
		ci.draw_polyline(PackedVector2Array([c + Vector2(s * 20, 34) * k, c + Vector2(s * 31, 48) * k, c + Vector2(s * 22, 60) * k]), gold, 5.0 * k, true)
	for part in [[Vector2(0, -38), Vector2(13, 10), inks.lapis], [Vector2(0, -20), Vector2(28, 15), inks.lapis], [Vector2(0, 17), Vector2(31, 37), inks.lapis]]:
		var o: Vector2 = c + part[0] * k
		ci.draw_colored_polygon(_oval(o, (part[1] + Vector2(4, 4)) * k), gold)
		for j in 12:
			var u := j / 12.0
			ci.draw_colored_polygon(_oval(o, part[1] * k * sqrt(1.0 - u * u)), part[2] * 1.55 if tone else _hi(0.70 + 0.27 * u))


## The foot of the shrine on tall phones: the niches of a palace front.
func _plinth(ci: Control, tone: bool) -> void:
	var gold := GOLD_ if tone else _hi(1.0)
	var h := over + 24.0
	ci.draw_rect(Rect2(0, 0, W, h), GOLD_ if tone else _hi(0.5))
	ci.draw_rect(Rect2(0, 0, W, 11), gold)
	ci.draw_rect(Rect2(0, 18, W, 5), gold)
	var n := 18
	for i in n:
		var r := Rect2(i * W / n + 4.0, 32, W / n - 8.0, h)
		_frame(ci, r.grow(1.5), 3.0, gold)
		ci.draw_rect(r.grow(-3.5), [inks.lapis, inks.sky, inks.lapis, inks.red][i % 4] if tone else _hi(0.36))
		ci.draw_rect(Rect2(r.get_center().x - 5.5, 48, 11, h), gold)
		ci.draw_rect(Rect2(r.get_center().x - 2.0, 56, 4, h), inks.ebony if tone else _hi(0.30))


func _leaves(ci: Control, tone: bool) -> void:
	var gold := GOLD_ if tone else _hi(1.0)
	ci.draw_rect(Rect2(0, 0, W, H), GOLD_ if tone else _hi(0.5))
	for s in 2:
		var x0 := s * 360.0
		_frame(ci, Rect2(x0 + 4, LINTEL - 40 - over, 352, H - LINTEL + 36 + over), 8.0, gold)
	if wing_r.size.y > 60.0:
		_winged(ci, wing_r, tone)
	if frieze.size.y > 60.0:
		var rows := maxi(1, int(frieze.size.y / 92.0))
		for s in 2:
			var r := Rect2(26 + s * 342, frieze.position.y, 326, frieze.size.y)
			ci.draw_rect(r, inks.sky if tone else _hi(0.34))
			_frame(ci, r, 4.0, gold)
			for j in rows:
				var y := r.position.y + r.size.y * (j + 0.5) / rows
				if j > 0:
					ci.draw_rect(Rect2(r.position.x, y - r.size.y / rows * 0.5 - 1.6, r.size.x, 3.2), gold)
				for i in 8:
					var c := Vector2(r.position.x + r.size.x * (i + 0.5) / 8.0, y)
					if i % 2 == s:
						_djed(ci, c, 1.06, gold)
					else:
						_tyet(ci, c, 1.06, gold)
	for s in [-1.0, 1.0]:
		var c := seal_at + Vector2(132 * s, 0)
		ci.draw_circle(c, 24.0, gold, true, -1.0, true)
		ci.draw_circle(c, 15.0, GOLD_ if tone else _hi(0.40), true, -1.0, true)
	for i in 4:
		var id: String = IDS[i + 1]
		var r: Rect2 = panels[id]
		_frame(ci, r, 7.0, gold)
		ci.draw_rect(r.grow(-13.0), inks.lapis if tone else _hi(0.36))
		_frame(ci, r.grow(-13.0), 3.0, gold)
		# little blocks of glass in the border
		var nx := int(r.size.x / 22.0)
		for j in nx:
			for yy in [r.position.y + 7.5, r.end.y - 12.5]:
				if j % 2 == 0:
					ci.draw_rect(Rect2(r.position.x + 9 + j * (r.size.x - 18) / nx, yy, 11, 5), inks.red if tone else _hi(0.42))
		var on: bool = d.items[i + 1][2]
		var ink: Color = (GOLD_ if tone else _hi(1.0, 1.0)) if on else (Color(0.20, 0.20, 0.26) if tone else _hi(0.55))
		var small := r.size.y < 176.0
		var sz := clampf(r.size.y * 0.44, 46.0, 108.0)
		if small:
			draw_sign(ci, id, Vector2(r.position.x + 62, r.get_center().y), sz, ink, 4.2)
			_label(ci, d.items[i + 1][1], Vector2(r.position.x + 200, r.get_center().y), 188.0, 36, ink)
		else:
			draw_sign(ci, id, Vector2(r.get_center().x, r.position.y + 30 + sz * 0.5), sz, ink, 3.7)
			_label(ci, d.items[i + 1][1], Vector2(r.get_center().x, r.end.y - 50), 252.0, 44, ink)


## The ebony bolt that carries "Continue".
func _bolt(ci: Control, tone: bool) -> void:
	var gold := GOLD_ if tone else _hi(1.0)
	var r := Rect2(Vector2(12, 12), bolt_r.size)
	ci.draw_rect(r, inks.ebony if tone else _hi(0.80))
	ci.draw_rect(Rect2(r.position + Vector2(0, 2), Vector2(r.size.x, 4)), gold)
	ci.draw_rect(Rect2(r.position + Vector2(0, r.size.y - 6), Vector2(r.size.x, 4)), gold)
	for s in [0.0, 1.0]:
		var x: float = r.position.x + s * (r.size.x - 26.0)
		ci.draw_rect(Rect2(x, r.position.y, 26, r.size.y), gold)
		ci.draw_rect(Rect2(x + 7, r.position.y + 10, 12, r.size.y - 20), inks.red if tone else _hi(0.82))
	var px := 76 if not heavy else 60
	var on: bool = d.items[0][2]
	say(ci, d.items[0][1], face("head", 3), px, Vector2(r.get_center().x, r.get_center().y + px * 0.27), (GOLD_ if tone else _hi(1.0, 1.0)) if on else (Color(0.3, 0.28, 0.27) if tone else _hi(0.9)), 0, 400)


## The two straps the bolt slides through.
func _staples(ci: Control, tone: bool) -> void:
	var gold := GOLD_ if tone else _hi(1.0)
	var h := bolt_r.size.y + 26.0
	for s in [-1.0, 1.0]:
		var c := Vector2(360 + s * 246, 80)
		var r := Rect2(c - Vector2(21, h * 0.5), Vector2(42, h))
		ci.draw_rect(r, gold)
		ci.draw_rect(r.grow(-6.0), inks.sky if tone else _hi(0.86))
		ci.draw_rect(Rect2(r.position + Vector2(14, 6), Vector2(14, h - 12)), gold)
		for yy in [r.position.y + 13.0, r.end.y - 13.0]:
			ci.draw_circle(Vector2(c.x, yy), 5.0, GOLD_ if tone else _hi(1.0), true, -1.0, true)


func _label(ci: Control, s: String, c: Vector2, room: float, px: int, col: Color) -> void:
	var f := face("head", 1)
	if wide(s, f, px) <= room:
		say(ci, s, f, px, c + Vector2(0, px * 0.30), col, 0, 9999.0, 2)
		return
	var fit := px
	while fit > 27 and wide(s, f, fit) > room:
		fit -= 1
	if wide(s, f, fit) <= room:
		say(ci, s, f, fit, c + Vector2(0, px * 0.30), col, 0, 9999.0, 2)
		return
	var two := halves(s, f, int(px * 0.92))
	for i in 2:
		say(ci, two[i], f, int(px * 0.92), c + Vector2(0, (i - 0.5) * px * 0.84 + px * 0.28), col, 0, room, 2)


# ---------------- cord and seal ----------------

func _cord(pts: PackedVector2Array, w: float) -> void:
	var tile := PlaceholderTexture2D.new()
	tile.size = Vector2(64, 32)
	for k in 2:
		var l := Line2D.new()
		l.width = w * (1.5 if k == 0 else 1.0)
		l.texture = tile
		l.texture_mode = Line2D.LINE_TEXTURE_TILE
		l.joint_mode = Line2D.LINE_JOINT_ROUND
		l.begin_cap_mode = Line2D.LINE_CAP_ROUND
		l.end_cap_mode = Line2D.LINE_CAP_ROUND
		l.round_precision = 5
		var q := ShaderMaterial.new()
		q.shader = CORD
		q.set_shader_parameter("noise_tex", NOISE)
		q.set_shader_parameter("shadow", 1.0 if k == 0 else 0.0)
		q.set_shader_parameter("night", tint)
		l.material = q
		l.position = Vector2(6, 10) if k == 0 else Vector2.ZERO
		front.add_child(l)
		cords.append({"line": l, "pts": pts, "shadow": k == 0})


func _curve(from: Vector2, c1: Vector2, c2: Vector2, to: Vector2, n := 22) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n + 1:
		out.append(from.bezier_interpolate(c1, c2, to, float(i) / n))
	return out


## Wound seven times round the two staples, crossed in the middle, the two ends hanging.
func _rope() -> void:
	var c := seal_at
	for i in 6:
		var y := -25.0 + i * 10.0
		var bow := (i - 2.5) * 5.0
		_cord(_curve(c + Vector2(-128, y * 0.72), c + Vector2(-60, y + bow), c + Vector2(60, y + bow), c + Vector2(128, y * 0.72)), 13.0)
	for s in [-1.0, 1.0]:
		_cord(_curve(c + Vector2(-126 * s, -30), c + Vector2(-50 * s, -34), c + Vector2(40 * s, 40), c + Vector2(122 * s, 32)), 14.0)
	_cord(_curve(c + Vector2(-14, 30), c + Vector2(-40, 78), c + Vector2(-86, 74), c + Vector2(-92, 122)), 12.0)
	_cord(_curve(c + Vector2(16, 30), c + Vector2(34, 84), c + Vector2(92, 66), c + Vector2(84, 116)), 12.0)


func _draw_cords(k: float) -> void:
	for i in cords.size():
		var q: Dictionary = cords[i]
		var own := clampf(k * 1.9 - floorf(i / 2.0) * 0.095, 0.0, 1.0)
		var n: int = q.pts.size()
		var upto := own * (n - 1)
		var out := PackedVector2Array()
		for j in n:
			if j <= upto:
				out.append(q.pts[j])
		if own > 0.0 and own < 1.0 and int(upto) + 1 < n:
			out.append((q.pts[int(upto)] as Vector2).lerp(q.pts[int(upto) + 1], upto - int(upto)))
		q.line.points = out if out.size() > 1 else PackedVector2Array()


func _seal_mat(piece: float) -> ShaderMaterial:
	var q := ShaderMaterial.new()
	q.shader = SEAL
	q.set_shader_parameter("noise_tex", NOISE)
	q.set_shader_parameter("box", SEAL_BOX)
	q.set_shader_parameter("piece", piece)
	q.set_shader_parameter("night", tint)
	return q


func _seal_quad(q: ShaderMaterial) -> ColorRect:
	var c := ColorRect.new()
	c.size = SEAL_BOX
	c.position = seal_at - SEAL_BOX * 0.5 + Vector2(0, 2)
	c.pivot_offset = SEAL_BOX * 0.5
	c.material = q
	c.mouse_filter = MOUSE_FILTER_IGNORE
	front.add_child(c)
	return c


## Goal, stars and rules: a papyrus docket hung from the cord, as the scribes of the tomb labelled each chest.
func _docket() -> void:
	var h: float = 34.0 + (44.0 if d.goal != "" else 0.0) + (30.0 if d.note != "" else 0.0) + (62.0 if not d.stars.is_empty() else 0.0) + 62.0 * d.rules.size()
	docket = Control.new()
	docket.position = Vector2(360, LINTEL + 30.0)
	docket.mouse_filter = MOUSE_FILTER_IGNORE
	front.add_child(docket)
	var q := ShaderMaterial.new()
	q.shader = PAPER
	var sz := Vector2(632, h + 56)
	q.set_shader_parameter("noise_tex", NOISE)
	q.set_shader_parameter("grain_tex", preload("res://assets/ui/hud_b/crayon_tile.png"))
	q.set_shader_parameter("hatch_tex", preload("res://assets/ui/hud_b/hatch_tight.png"))
	q.set_shader_parameter("size", sz)
	q.set_shader_parameter("col", Color("f0dab0").lerp(Color("cdbdd0"), 0.5 if d.night else 0.0))
	q.set_shader_parameter("ghost", 0.0)
	q.set_shader_parameter("lift", 0.35)
	q.set_shader_parameter("seed", 3.0)
	var c := ColorRect.new()
	c.size = sz
	c.position = Vector2(-sz.x * 0.5, -28)
	c.material = q
	c.mouse_filter = MOUSE_FILTER_IGNORE
	docket.add_child(c)
	var box := DrawBox.new(func(ci: Control) -> void:
		var ink := Color("35170f")
		var y := 14.0
		if d.note != "":
			say(ci, d.note, face("num", 1), 23, Vector2(300, y + 24), Color("8e2f1c"), 0, 540)
			y += 30.0
		if d.goal != "":
			say(ci, d.goal, face("head"), 32, Vector2(300, y + 32), ink, 0, 540)
			y += 44.0
		if not d.stars.is_empty():
			for i in d.stars.size():
				var w := wide(d.stars[i][0], face("num"), 25)
				var cx: float = 300.0 + (i - 1) * 186
				say(ci, d.stars[i][0], face("num"), 25, Vector2(cx + 20, y + 36), ink if d.stars[i][1] else Color(ink, 0.5), 0, 130)
				draw_star(ci, Vector2(cx - w * 0.5 - 8, y + 27), 19.0, d.stars[i][1])
			y += 62.0
		for q2 in d.rules:
			preload("res://scripts/ui/crayon_glyphs.gd").draw(ci, q2[0], Vector2(38, y + 27), 40.0, Color("8e2f1c"))
			say(ci, q2[1], face("head"), 27, Vector2(74, y + 23), ink, -1, 500)
			say(ci, q2[2], face("body"), 17, Vector2(74, y + 45), Color(ink, 0.86), -1, 505)
			y += 62.0, Vector2(600, h))
	box.position = Vector2(-300, 0)
	docket.add_child(box)
	docket.set_meta("h", h)


# ---------------- dust ----------------

func _burst(p: Vector2, n: int, dir: Vector2, spread: float, speed: float) -> void:
	if still:
		return
	for i in n:
		specks.append({"p": p + Vector2(rng.randf_range(-6, 6), rng.randf_range(-6, 6)), "v": dir.rotated(rng.randfn(0.0, spread)) * speed * rng.randf_range(0.25, 1.0), "t": 0.0,
			"l": rng.randf_range(0.5, 1.5), "s": rng.randf_range(1.4, 4.6), "a": rng.randf() * TAU, "c": [Color("e0b873"), Color("b98a4d"), Color("f4dcae"), Color("7d5230")][rng.randi() % 4]})


## Fine dust: a grain with a soft halo, stretched by its own speed.
func _draw_dust(ci: Control) -> void:
	for q in specks:
		var a: float = clampf((q.l - q.t) / (q.l * 0.6), 0.0, 1.0) * clampf(q.t * 14.0, 0.0, 1.0)
		var c := Color(q.c * tint, a)
		var tail: Vector2 = q.v * 0.020
		ci.draw_line(q.p - tail, q.p, Color(c, a * 0.55), q.s * 0.75, true)
		ci.draw_circle(q.p, q.s * 1.25, Color(c, a * 0.20), true, -1.0, true)
		ci.draw_circle(q.p, q.s * 0.42, Color(c, a * 0.90), true, -1.0, true)


# ---------------- show ----------------

func enter() -> void:
	for q in cords:
		q.line.points = PackedVector2Array()
	seal.visible = false
	bolt.position.x = bolt_r.position.x - 12.0 + 760.0
	go(func(v: float) -> void: lintel.position.y = v, -LINTEL - 40.0 - over, -over, 0.10, 0.42, Tween.TRANS_QUAD, Tween.EASE_IN)
	if plinth != null:
		go(func(v: float) -> void: plinth.position.y = v, H + over + 30.0, H - 12.0, 0.14, 0.38, Tween.TRANS_QUAD, Tween.EASE_IN)
	go(func(v: float) -> void: (front.get_node("Staples") as Control).modulate.a = v, 0.0, 1.0, 0.50, 0.06)
	go(put.bind(m, "shut"), 0.0, 0.86, 0.0, 0.46, Tween.TRANS_SINE, Tween.EASE_IN)
	go(put.bind(m, "swing"), 1.95, 0.0, 0.0, 0.56, Tween.TRANS_QUAD, Tween.EASE_IN)
	after(0.56, func():
		shake = 1.0
		for i in 15:
			_burst(Vector2(360, 60 + i * 84), 6, Vector2(0.0, -0.2), 1.6, 260.0)
		for i in 16:
			_burst(Vector2(24 + i * 45, 4 - over), 4, Vector2.DOWN, 0.4, 210.0)
		go(put.bind(m, "swing"), 0.0, 0.050, 0.0, 0.07, Tween.TRANS_QUAD, Tween.EASE_OUT)
		go(put.bind(m, "swing"), 0.050, 0.0, 0.07, 0.10, Tween.TRANS_QUAD, Tween.EASE_IN)
		go(_all.bind("sheen"), -160.0, 1500.0, 0.04, 1.15, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
		go(func(v: float) -> void: bolt.position.x = v, bolt_r.position.x + 748.0, bolt_r.position.x - 12.0, 0.06, 0.36, Tween.TRANS_CUBIC, Tween.EASE_OUT))
	go(_draw_cords, 0.0, 1.0, 0.72, 0.50, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	after(1.20, func():
		seal.visible = true
		seal.modulate.a = 0.0
		go(func(v: float) -> void: seal.modulate.a = v, 0.0, 1.0, 0.0, 0.08)
		go(func(v: float) -> void: seal.scale = Vector2.ONE * v, 1.75, 1.0, 0.0, 0.17, Tween.TRANS_QUAD, Tween.EASE_IN)
		go(put.bind(seal_m, "stamp"), 0.0, 1.0, 0.15, 0.10, Tween.TRANS_QUAD, Tween.EASE_OUT)
		after(0.17, func():
			shake = maxf(shake, 0.62)
			for i in 14:
				_burst(seal_at + Vector2.from_angle(TAU * i / 14.0) * 92.0, 3, Vector2.from_angle(TAU * i / 14.0), 0.35, 190.0)))
	if docket != null:
		docket.modulate.a = 0.0
		go(func(v: float) -> void: docket.modulate.a = v, 0.0, 1.0, 0.86, 0.10)
		go(func(v: float) -> void: docket.position.y = v, 90.0, LINTEL + 30.0, 0.86, 0.45, Tween.TRANS_BACK, Tween.EASE_OUT)
		go(func(v: float) -> void: docket.rotation = v, -0.09, -0.012, 0.86, 0.75, Tween.TRANS_ELASTIC, Tween.EASE_OUT)


func tick(dt: float) -> void:
	shake = maxf(0.0, shake - dt * 3.4) if not still else 0.0
	var o := Vector2(sin(t * 97.0), cos(t * 83.0)) * shake * shake * 9.0
	front.position = o
	doors.position = Vector2(0, -BLEED) + o
	lintel.position.x = o.x
	if plinth != null:
		plinth.position.x = o.x
	if not still:
		_all(Vector2(-0.42 + 0.17 * sin(t * 0.7), -0.86), "sun")
		if not busy and rng.randf() < dt * 5.0 and t > 1.2:
			_burst(Vector2(rng.randf_range(20, 700), 2 - over), 1, Vector2.DOWN, 0.15, 46.0)
	var top := 0.0
	for id in IDS:
		top = maxf(top, heat[id])
		if heat[id] > 0.0 and (held == id or last == id):
			last = id
			if id == "resume":
				bolt_m.set_shader_parameter("press_r", Vector4(bolt_r.position.x, bolt_r.position.y, bolt_r.size.x, bolt_r.size.y))
				bolt_m.set_shader_parameter("press_k", heat[id])
				if not busy:
					bolt.position.x = bolt_r.position.x - 12.0 + 9.0 * heat[id]
				seal_m.set_shader_parameter("heat", heat[id])
				seal_m.set_shader_parameter("crack", heat[id] * 0.35)
				if not busy:
					seal.scale = Vector2.ONE * (1.0 - 0.045 * heat[id])
			else:
				var r: Rect2 = panels[id]
				m.set_shader_parameter("press_r", Vector4(r.position.x, r.position.y, r.size.x, r.size.y))
				m.set_shader_parameter("press_k", heat[id])
	if held == "" and last != "" and heat[last] <= 0.0:
		last = ""
		m.set_shader_parameter("press_k", 0.0)
	_all(Vector4(finger.x, finger.y, 200.0, top * 0.9), "lamp")
	if not still:
		var fire := 0.80 + 0.07 * sin(t * 11.0) * sin(t * 6.3) + 0.05 * sin(t * 23.0 + sin(t * 5.0))
		_all(Vector4(360.0 - 330.0 * cos((t - 1.0) * 0.62), 600.0 - 250.0 * sin((t - 1.0) * 0.41), 310.0, fire * smoothstep(1.0, 2.2, t)), "walk")
		if t > 1.35 and not busy:                  # the loose ends of the cord hang and sway
			for i in range(cords.size() - 4, cords.size()):
				var q: Dictionary = cords[i]
				var out := PackedVector2Array()
				var n: int = q.pts.size()
				for j in n:
					var u := float(j) / (n - 1)
					out.append(q.pts[j] + Vector2(8.0 * sin(t * 1.9 + floorf(i / 2.0) * 0.8), 0.0) * u * u * smoothstep(1.35, 2.2, t))
				q.line.points = out
	for q in specks:
		q.t += dt
		q.v.y += 520.0 * dt
		q.v *= 1.0 - minf(1.0, 1.7 * dt)
		q.p += q.v * dt
	specks = specks.filter(func(q): return q.t < q.l)
	dust.queue_redraw()
	for q in shards:
		q.t += dt
		q.v.y += 1500.0 * dt
		q.n.position += q.v * dt
		q.n.rotation += q.w * dt


func leave(id: String) -> void:
	if id != "resume":
		after(0.28, func(): chosen.emit(id))
		return
	seal_m.set_shader_parameter("crack", 1.0)
	shake = 0.7
	after(0.10, func():
		seal.visible = false
		for i in 3:
			var q := _seal_quad(_seal_mat(float(i)))
			(q.material as ShaderMaterial).set_shader_parameter("heat", 0.4)
			shards.append({"n": q, "v": [Vector2(210, -210), Vector2(-190, -90), Vector2(-120, -330)][i], "w": [2.1, -1.5, -3.0][i], "t": 0.0})
		for i in 26:
			_burst(seal_at + Vector2(rng.randf_range(-60, 60), rng.randf_range(-44, 44)), 2, Vector2(0, -0.5), 1.4, 330.0)
		if docket != null:
			go(func(v: float) -> void: docket.rotation = v, -0.012, 0.5, 0.0, 0.5, Tween.TRANS_QUAD, Tween.EASE_IN)
			go(func(v: float) -> void: docket.position.y = v, LINTEL + 30.0, 1700.0, 0.0, 0.62, Tween.TRANS_QUAD, Tween.EASE_IN))
	# the cord springs apart: each turn flies off its staples
	after(0.16, func():
		for i in cords.size():
			var q: Dictionary = cords[i]
			var side := -1.0 if (i / 2) % 2 == 0 else 1.0
			go(func(v: float) -> void:
				var out := PackedVector2Array()
				var n: int = q.pts.size()
				for j in n:
					var u := float(j) / (n - 1)
					var p: Vector2 = q.pts[j]
					out.append(p + Vector2(side * v * v * (260.0 + 60.0 * u), v * v * 620.0 - v * 90.0) + Vector2(sin(u * 9.0 + v * 7.0 + i), cos(u * 7.0 + v * 6.0)) * 46.0 * v)
				q.line.points = out
				q.line.modulate.a = clampf(2.2 - v * 2.4, 0.0, 1.0), 0.0, 1.0, 0.0, 0.62, Tween.TRANS_SINE, Tween.EASE_IN))
	go(_all.bind("sheen"), -160.0, 1500.0, 0.10, 0.6, Tween.TRANS_SINE)
	go(func(v: float) -> void: bolt.position.x = v, bolt_r.position.x - 3.0, bolt_r.position.x + 760.0, 0.0, 0.34, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(func(v: float) -> void: (front.get_node("Staples") as Control).modulate.a = v, 1.0, 0.0, 0.28, 0.08)
	go(func(v: float) -> void: lintel.position.y = v, -over, -LINTEL - 40.0 - over, 0.40, 0.46, Tween.TRANS_CUBIC, Tween.EASE_IN)
	if plinth != null:
		go(func(v: float) -> void: plinth.position.y = v, H - 12.0, H + over + 30.0, 0.40, 0.40, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(put.bind(m, "swing"), 0.0, 1.95, 0.30, 0.66, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(put.bind(m, "shut"), 0.86, 0.0, 0.34, 0.42, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	after(0.98, func():
		chosen.emit(id)
		gone.emit()
		visible = false)
