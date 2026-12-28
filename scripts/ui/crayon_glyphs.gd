extends RefCounted
## Pencil glyphs of the daily modifiers, in the language of the HUD B cards (game_3d.gd _hudb_glyph): a 40-unit box, strokes of
## 2.6 that boil on summed sines, a sepia line dropped under the coloured one. Drawn outside a run too (the event screen).

const SEPIA := Color("3a1c18")
const PAPERS := {                          # the colour of the scrap of paper each one is drawn on: its material
	"metal": Color("66747f"), "red": Color("b8331f"), "blue": Color("3f6fa8"), "gold": Color("d58a2c"),
	"petrol": Color("1f6f78"), "clay": Color("a9593a"), "wine": Color("6d3350")}
const KIND := {1: "metal", 2: "clay", 3: "wine", 4: "gold", 5: "metal", 6: "petrol", 7: "clay", 8: "blue", 9: "red", 10: "petrol",
	11: "petrol", 12: "metal", 13: "red", 14: "red", 15: "gold", 19: "wine"}

static var _made := {}


static func paper_of(mod: int) -> Color:
	return PAPERS[KIND.get(mod, "clay")]


static func ring(c: Vector2, rx: float, ry: float, n := 28, from := 0.0, to := TAU) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in n + 1:
		var a := lerpf(from, to, float(k) / float(n))
		out.append(c + Vector2(cos(a) * rx, sin(a) * ry))
	return out


static func _box(r: Rect2) -> PackedVector2Array:   # a hand-cut stone: its corners are never quite square
	return PackedVector2Array([r.position + Vector2(0.4, 0.8), Vector2(r.end.x, r.position.y), r.end - Vector2(0.4, 0.6),
		Vector2(r.position.x + 0.3, r.end.y), r.position + Vector2(0.4, 0.8)])


static func _l(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, a.size(), 2):
		out.append(Vector2(a[i], a[i + 1]))
	return out


## A standing mummy: the wrapped body, its bands and the two eyes, `x` = its middle.
static func _mummy(x: float, lean := 0.0) -> Array:
	var body := PackedVector2Array()
	for k in 13:
		body.append(Vector2(x + lean, 12) + Vector2.from_angle(PI + PI * k / 12.0) * 6.5)
	for k in 13:
		body.append(Vector2(x, 29) + Vector2.from_angle(PI * k / 12.0) * 6.5)
	body.append(body[0])
	var st := [body]
	for b in [[14.0, -1.5], [20.0, -1.5], [26.0, -1.5]]:
		var o: float = lean * (29.0 - b[0]) / 17.0
		st.append(_l([x - 6.5 + o, b[0] + 1.5, x + 6.5 + o, b[0] + b[1]]))
	st.append(_l([x - 3.2 + lean, 10, x - 1.2 + lean, 10]))
	st.append(_l([x + 1.4 + lean, 10, x + 3.4 + lean, 10]))
	return st


static func glyph(mod: int) -> Dictionary:
	if not _made.has(mod):
		_made[mod] = _make(mod)
	return _made[mod]


static func _make(mod: int) -> Dictionary:
	match mod:
		1:   # the anvil of the metal block
			return {"strokes": [_l([4, 14, 12, 14, 13, 11, 34, 11, 30, 19, 24, 21, 25, 28, 33, 33, 7, 33, 15, 28, 16, 21, 10, 19, 4, 14]),
				_l([15, 14, 29, 14])], "dots": []}
		2:   # a stone between two arrows that chase each other
			return {"strokes": [_box(Rect2(13, 13, 14, 14)), ring(Vector2(20, 20), 16, 16, 18, PI * 1.05, PI * 1.72), _l([27.5, 1.8, 30.6, 7.8, 24, 9.6]),
				ring(Vector2(20, 20), 16, 16, 18, PI * 0.05, PI * 0.72), _l([12.5, 38.2, 9.4, 32.2, 16, 30.4])], "dots": [Vector3(20, 20, 2.4)]}
		3:   # two cards of different gods: a sun and an ankh
			return {"strokes": [_l([3, 9, 18, 5, 23, 27, 8, 31, 3, 9]), ring(Vector2(12.4, 16.4), 3.8, 3.8, 16), _l([20, 11, 37, 13, 34, 36, 17, 34, 18.2, 25.5]),
				ring(Vector2(28.4, 18.6), 2.7, 3.6, 14), _l([27.9, 22.4, 26.9, 31]), _l([23.6, 24.6, 31.8, 25.6])], "dots": []}
		4:   # five stones thrown by one spark
			return {"strokes": [_l([20, 13.5, 20, 26.5]), _l([13.5, 20, 26.5, 20]), _l([15.8, 15.8, 24.2, 24.2]), _l([24.2, 15.8, 15.8, 24.2]), _box(Rect2(4, 4, 8, 8)),
				_box(Rect2(28, 4, 8, 8)), _box(Rect2(4, 28, 8, 8)), _box(Rect2(28, 28, 8, 8))], "dots": []}
		5:   # a whole course of iron: riveted plates under a hammer blow
			return {"strokes": [_box(Rect2(2, 19, 36, 12)), _l([14, 19, 14, 31]), _l([26, 19, 26, 31]), _l([20, 4, 20, 13]), _l([10, 7, 13, 14]), _l([30, 7, 27, 14])],
				"dots": [Vector3(8, 25, 1.7), Vector3(20, 25, 1.7), Vector3(32, 25, 1.7)]}
		6:   # the stack goes up on the water of the flood
			return {"strokes": [_l([20, 22, 20, 4]), _l([12.5, 11, 20, 3.5, 27.5, 11]), _wave(28), _wave(35)], "dots": []}
		7:   # two rocks falling at once
			return {"strokes": [_l([4, 21, 16, 19, 18, 33, 5, 35, 4, 21]), _l([10.4, 20, 12.5, 25, 9.5, 29]), _l([23, 14, 35, 12, 36.5, 25, 24, 27, 23, 14]),
				_l([30, 13, 28.4, 18, 31.5, 22]), _l([7, 6, 7.6, 14]), _l([13.4, 5, 13.8, 13]), _l([26, 2.4, 26.4, 8]), _l([33, 2, 33.2, 7])], "dots": []}
		8:   # Anubis's mummy walks: the steps it leaves behind
			return {"strokes": _mummy(25, 2.5) + [_l([3, 34, 8, 34]), _l([10, 36.5, 15, 36.5]), _l([7, 17, 12, 17]), _l([5, 23, 12, 23])], "dots": []}
		9:   # a red mummy comes out of a match
			return {"strokes": _mummy(20) + [_l([5, 9, 9, 12]), _l([4, 21, 8.5, 21]), _l([5, 33, 9, 30]), _l([35, 9, 31, 12]), _l([36, 21, 31.5, 21]), _l([35, 33, 31, 30])],
				"dots": []}
		10:  # a stone that steps to the corner
			return {"strokes": [_box(Rect2(4, 22, 14, 14)), _l([21, 19, 35, 5]), _l([25.5, 4.6, 35.6, 4.4, 35.2, 14.5]), _l([22.5, 22, 36, 22, 36, 35.5])], "dots": []}
		11:  # a stone that goes up and down
			return {"strokes": [_box(Rect2(13, 14, 14, 12)), _l([20, 11, 20, 2.5]), _l([14.8, 7, 20, 2, 25.2, 7]), _l([20, 29, 20, 37.5]), _l([14.8, 33, 20, 38, 25.2, 33])],
				"dots": []}
		12:  # a course that is half iron, half sand
			return {"strokes": [_box(Rect2(2, 14, 36, 13)), _l([20, 14, 18.4, 18, 21.4, 22, 20, 27]), _l([5, 24, 11, 17]), _l([10, 24, 16, 17]), _l([14, 34, 26, 34])],
				"dots": [Vector3(25, 18, 1.5), Vector3(30.5, 22.5, 1.6), Vector3(34, 17.6, 1.4), Vector3(26, 24, 1.3), Vector3(20, 6, 2.2), Vector3(12, 8, 1.6), Vector3(28, 8, 1.6)]}
		13:  # a mummy that runs
			return {"strokes": _mummy(27, 4.0) + [_l([4, 13, 15, 13]), _l([8, 24, 16, 24])], "dots": []}
		14:  # and one that nobody catches
			return {"strokes": _mummy(28, 6.5) + [_l([2, 8, 16, 8]), _l([5, 14.5, 18, 14.5]), _l([1, 21, 17, 21]), _l([6, 27.5, 18, 27.5]), _l([3, 34, 19, 34])], "dots": []}
		15:  # the universal stone: every symbol in one star
			return {"strokes": [_box(Rect2(4, 5, 32, 31)), _star(Vector2(20, 20.6), 11.0, 4.6)], "dots": [Vector3(20, 20.6, 1.9)]}
		19:  # the stopped stack and its clock: the sequence must close in time
			return {"strokes": [_box(Rect2(4, 4, 32, 32)), _l([12, 11, 28, 11, 20, 20, 28, 29, 12, 29, 20, 20, 12, 11]),
				ring(Vector2(20, 20), 15.0, 15.0, 20, PI * 1.5, PI * 1.5 + TAU * 0.7)], "dots": [Vector3(20, 20, 1.7)]}
	return {"strokes": [], "dots": []}


static func _wave(y: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in 25:
		out.append(Vector2(3 + 34.0 * k / 24.0, y + sin(k / 24.0 * TAU * 2.0) * 1.9))
	return out


static func _star(c: Vector2, r: float, q: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for k in 17:
		out.append(c + Vector2.from_angle(TAU * k / 16.0 - PI * 0.5) * (r if k % 2 == 0 else q))
	return out


## One glyph centred on `c`, its 40-unit box `size` px wide. `boil` 0..2: which of the three drawings of the line.
static func draw(ci: CanvasItem, mod: int, c: Vector2, size: float, col := Color("fff0ca"), boil := 0) -> void:
	var g := glyph(mod)
	var k := size / 40.0
	var w := 2.6 * k
	for pass_i in 2:
		var off := Vector2(1.6, 1.8) * k if pass_i == 0 else Vector2.ZERO
		var pc := Color(SEPIA, 0.75) if pass_i == 0 else col
		for st in g.strokes:
			_stroke(ci, st, c + off, k, pc, w, boil)
		for d in g.dots:
			ci.draw_circle(c + off + (Vector2(d.x, d.y) - Vector2(20, 20)) * k, d.z * k, pc, true, -1.0, true)


static func _stroke(ci: CanvasItem, pts: PackedVector2Array, c: Vector2, k: float, col: Color, w: float, boil: int) -> void:
	var out := PackedVector2Array()
	for i in pts.size() - 1:
		var n := maxi(1, int(pts[i].distance_to(pts[i + 1]) / 2.0))
		for j in n:
			out.append(pts[i].lerp(pts[i + 1], float(j) / n))
	out.append(pts[pts.size() - 1])
	var ph := boil * 2.1
	for i in out.size():
		var p := out[i]
		out[i] = c + (p + Vector2(sin(p.y * 0.55 + ph) + sin(p.y * 1.3 - ph * 1.7), cos(p.x * 0.6 - ph) + sin(p.x * 1.1 + ph * 1.3)) * 0.22 - Vector2(20, 20)) * k
	ci.draw_polyline(out, col, w, true)
	if pts[0].distance_to(pts[pts.size() - 1]) > 0.01:
		ci.draw_circle(out[0], w * 0.5, col, true, -1.0, true)
		ci.draw_circle(out[out.size() - 1], w * 0.5, col, true, -1.0, true)
