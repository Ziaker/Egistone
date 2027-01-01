extends "res://scripts/ui/pause_base.gd"
## "Tinta" (creator, 2026-12-24): the pause that comes with the loading Pente de tinta. A drop of ink pushes the game aside and the comb turns
## it into marbled paper; on the way back every stroke is undone and the picture recomposes itself. On a page the drop grows.

const SHADER := preload("res://scripts/fx/pause_ink.gdshader")
const REVEAL := preload("res://scripts/fx/pause_page.gdshader")
const PEN := Color("150d1c")
const CREAM := Color("fbe9d2")
const GOLD := Color("f5bf63")
const RED := Color("b8331f")
const NIGHT := Color("0e1c2d")
const MID := 664.0
const PAGE_DROP := Vector4(360, 648, 420, 708)      # centre and half size of the drop on a page
const BACK := Rect2(110, 1144, 500, 84)
const LOOK := 1
const REST := {"comb_k": 1.0, "curl_k": 1.0, "flat_k": 1.0, "petal_k": 1.0, "ink_k": 1.0, "row_k": 1.0}

var m: ShaderMaterial
var reveal: ShaderMaterial
var info_y := 0.0
var title_y := 0.0
var body := Vector4(360, MID, 306, 470)     # the drop of the choices
var drop := Vector4()                       # how far it comes: falls, travels, grows, rings of the rim
var hand: Control                           # stars, stamps of the rules
var strokes: Array = []                     # {p, d}: the finger drags the marbled paper
var _rows := {}
var _asks := {}
var _over := false                          # the finger is on the paper


func build() -> void:
	gate = 1.20
	m = mat(SHADER, {"at": at})
	if game.god_id == "anubis":
		for q in [["night_ink", "1d1330"], ["rim_b", "6d3350"], ["rim_c", "48b7b0"]]:
			m.set_shader_parameter(q[0], Color(q[1]))
	elif game.god_id == "horus":      # fold of the cloak, lit cloak, ground of the portrait
		for q in [["night_ink", "3f1d44"], ["rim_b", "744482"], ["rim_c", "fe684c"]]:
			m.set_shader_parameter(q[0], Color(q[1]))
	elif game.god_id == "set":      # tip of the ear, shorts, sash (docs/decisions.md §23)
		for q in [["night_ink", "593d37"], ["rim_b", "6f6795"], ["rim_c", "6fa698"]]:
			m.set_shader_parameter(q[0], Color(q[1]))
	veil(m)
	hand = DrawBox.new(_hand, Vector2(W, H))
	hand.modulate.a = 0.0
	add_child(hand)
	reveal = mat(REVEAL, {"look": LOOK, "field": Vector2(FIELD.position.y, FIELD.end.y)})


func pictures(_shot: Texture2D, full: Texture2D) -> void:
	m.set_shader_parameter("full", full)


# ---------------- writing ----------------

func write() -> void:
	_clear()
	if page == "":
		_write_choices()
	else:
		word("title", (tr("PAUSE_POWERS") if page == "powers" else tr("MENU_SETTINGS")).to_upper(), face("head", 5), 66, Vector2(362, 134), Color(1, 0, 0), 0, 440)
		_row("back", BACK.position.y, BACK.size.y, 46)
	_wrote()


func _write_choices() -> void:
	const BIG := Color(1, 0, 0)            # r: cream. g: the same, smaller. b: gold
	const SMALL := Color(0, 1, 0)
	const GOLDEN := Color(0, 0, 1)
	var k := Ui.fs(100) / 100.0
	var rule_h := []
	var tall := 0.0
	for q in info.rules:
		rule_h.append(27.0 * k + 15.0 + split(q[2], face("body"), Ui.fs(18), 486.0).size() * 18.0 * k * 1.24)
		tall += rule_h[-1]
	tall += (42.0 * k if info.goal != "" else 0.0) + (30.0 * k if info.note != "" else 0.0) + (58.0 + 24.0 * k if not info.stars.is_empty() else 0.0)
	var grown := 1.0 + 0.45 * (k - 1.0)
	var first := (116.0 if tall < 300.0 else 92.0) * grown
	var step := (92.0 if tall < 300.0 else 76.0) * grown
	var head := (118.0 if tall < 300.0 else 92.0) * grown
	var squeeze := minf(1.0, (1090.0 - tall) / (head + first + step * 4.0))
	first *= squeeze
	step *= squeeze
	head *= squeeze
	var total := head + tall + first + step * 4.0
	title_y = MID - total * 0.5
	info_y = title_y + head
	body = Vector4(360, MID, 306.0 if tall < 100.0 else 330.0, total * 0.5 + 84.0)
	word("title", tr("PAUSE_TITLE"), face("head", 5), 84 if tall < 300.0 else 66, Vector2(362, title_y + head * 0.64), BIG, 0, 460)
	var to := info_y
	_asks = {"stars": 0.0, "rules": []}
	if info.note != "":
		word("note", info.note, face("num", 1), 24, Vector2(360, to + 25.0 * k), GOLDEN, 0, 480)
		to += 30.0 * k
	if info.goal != "":
		word("goal", info.goal, face("body"), 25, Vector2(360, to + 30.0 * k), SMALL, 0, 500)
		to += 42.0 * k
	if not info.stars.is_empty():
		_asks.stars = to
		for i in info.stars.size():
			word("star%d" % i, info.stars[i][0], face("num"), 24, Vector2(360 + (i - 1) * 172, to + 50.0 + 18.0 * k), SMALL if info.stars[i][1] else Color(0, 0.5, 0), 0, 160)
		to += 58.0 + 24.0 * k
	for i in info.rules.size():
		_asks.rules.append(to)
		word("rule%d" % i, info.rules[i][1], face("head"), 27, Vector2(146, to + 24.0 * k), SMALL, -1, 480)
		words("rule%d" % i, info.rules[i][2], face("body"), 18, Vector2(146, to + 47.0 * k), SMALL, -1, 486)
		to += rule_h[i]
	for i in IDS.size():
		_row(IDS[i], to, first if i == 0 else step, 64 if i == 0 else 46)
		to += first if i == 0 else step
	hand.queue_redraw()


func _row(id: String, y: float, h: float, px: int) -> void:
	_rows[id] = [y, h]
	pad(id, Rect2(110, y, 500, h))
	var sz := mini(px, int(h * 0.56 / (Ui.fs(100) / 100.0)))
	word(id, label_of(id), face("head", 1), sz, Vector2(360, y + h * 0.5 + Ui.fs(sz) * 0.28), Color(1, 0, 0) if open_to(id) else Color(0.4, 0, 0), 0, 440)


func marks(ci: Control) -> void:
	const GOLDEN := Color(0, 0, 1)
	var y := info_y - 14.0 if page == "" else 168.0
	for s in [-1.0, 1.0]:
		ci.draw_line(Vector2(360 + s * 18, y), Vector2(360 + s * 128, y), GOLDEN, 2.0, true)
	diamond(ci, Vector2(360, y), 8, 7, GOLDEN)


func _hand(ci: Control) -> void:
	for i in info.stars.size():
		draw_star(ci, Vector2(360 + (i - 1) * 172, _asks.stars + 25), 20.0, info.stars[i][1], PEN)
	for i in info.rules.size():
		Glyphs.draw(ci, info.rules[i][0], Vector2(112, _asks.rules[i] + 29), 42.0, CREAM)


# ---------------- movement ----------------

func _u(v: Variant, k: String) -> void:
	m.set_shader_parameter(k, v)


func _drops(v: float, i: int) -> void:
	drop[i] = v
	m.set_shader_parameter("drops", drop)


func _body(v: Vector4) -> void:
	m.set_shader_parameter("centre", Vector2(v.x, v.y))
	m.set_shader_parameter("body", Vector2(v.z, v.w))
	m.set_shader_parameter("fringe", lerpf(0.26, 0.13, clampf((v.z - body.z) / maxf(1.0, PAGE_DROP.z - body.z), 0.0, 1.0)))


func _line_now() -> Vector2:
	var id := "resume" if page == "" else "back"
	return Vector2(_rows[id][0], _rows[id][1])


func enter() -> void:
	_body(body)
	_u(_line_now(), "main_row")
	go(_drops.bind(0), 0.0, 1.0, 0.0, 0.16, Tween.TRANS_BACK, Tween.EASE_OUT)
	go(_drops.bind(1), 0.0, 1.0, 0.10, 0.62, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(_drops.bind(2), 0.0, 1.0, 0.24, 0.78, Tween.TRANS_BACK, Tween.EASE_OUT)
	go(_drops.bind(3), 0.0, 1.0, 0.52, 0.70, Tween.TRANS_BACK, Tween.EASE_OUT)
	go(_u.bind("comb_k"), 0.0, 1.0, 0.16, 1.05, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(_u.bind("curl_k"), 0.0, 1.0, 0.34, 1.05, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(_u.bind("flat_k"), 0.0, 1.0, 0.45, 0.80, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	go(_u.bind("petal_k"), 0.0, 1.0, 0.78, 0.85, Tween.TRANS_BACK, Tween.EASE_OUT)
	go(_u.bind("ink_k"), 0.0, 1.0, 0.70, 0.80, Tween.TRANS_CUBIC, Tween.EASE_OUT)
	go(_u.bind("row_k"), 0.0, 1.0, 0.80, 0.40, Tween.TRANS_CUBIC, Tween.EASE_OUT)
	go(_hand_k, 0.0, 1.0, 1.25, 0.3)


func _hand_k(v: float) -> void:
	hand.modulate.a = v


func rest() -> void:
	for k in REST:
		_u(REST[k], k)
	for i in 4:
		_drops(1.0, i)
	_hand_k(1.0)
	_body(body)
	_u(_line_now(), "main_row")


func exit() -> float:
	for q in strokes:
		var q0: Vector2 = q.d
		go(func(v: float) -> void: q.d = q0 * v, 1.0, 0.0, 0.0, 0.3)
	go(_hand_k, 1.0, 0.0, 0.0, 0.12)
	go(_u.bind("ink_k"), 1.0, 0.0, 0.0, 0.34, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(_u.bind("row_k"), 1.0, 0.0, 0.04, 0.26, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(_u.bind("petal_k"), 1.0, 0.0, 0.05, 0.30, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(_drops.bind(3), 1.0, 0.0, 0.15, 0.40, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(_drops.bind(2), 1.0, 0.0, 0.12, 0.62, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(_drops.bind(1), 1.0, 0.0, 0.26, 0.58, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(_drops.bind(0), 1.0, 0.0, 0.72, 0.16, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(_u.bind("flat_k"), 1.0, 0.0, 0.05, 0.60, Tween.TRANS_SINE)
	go(_u.bind("curl_k"), 1.0, 0.0, 0.08, 0.72, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(_u.bind("comb_k"), 1.0, 0.0, 0.16, 0.74, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	return 0.98


## The comb drags the words away, the drop takes its new size with the ribbon in it, and the next words are combed straight.
func turn() -> void:
	var c: Vector2 = m.get_shader_parameter("centre")
	var b: Vector2 = m.get_shader_parameter("body")
	var line: Vector2 = m.get_shader_parameter("main_row")
	var opening := page != ""
	var to_line := Vector2(BACK.position.y, BACK.size.y) if opening else Vector2(_rows.resume[0], _rows.resume[1])
	go(_u.bind("ink_k"), 1.0, 0.0, 0.0, 0.26, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(_hand_k, hand.modulate.a, 0.0, 0.0, 0.12)
	go(_reveal_k, 0.0 if opening else 1.0, 0.0, 0.0, 0.26, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(_body, Vector4(c.x, c.y, b.x, b.y), PAGE_DROP if opening else body, 0.06, 0.66, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(_u.bind("main_row"), line, to_line, 0.08, 0.60, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	after(0.27, func() -> void:
		write()
		go(_u.bind("ink_k"), 0.0, 1.0, 0.16, 0.62, Tween.TRANS_CUBIC, Tween.EASE_OUT)
		if opening:
			go(_reveal_k, 0.0, 1.0, 0.16, 0.66, Tween.TRANS_CUBIC, Tween.EASE_OUT)
		else:
			drop_page()
			go(_hand_k, 0.0, 1.0, 0.42, 0.30)
		after(0.40, touchable.bind(true)))


func _reveal_k(v: float) -> void:
	for q in _mats:
		if q != m:
			q.set_shader_parameter("k", v)
	if page_ui != null:                # the comb drags the letters beyond the column: nothing may cut them there
		var sc: ScrollContainer = page_ui.get_node("Scroll")
		var bar := sc.get_v_scroll_bar()
		sc.clip_contents = v >= 1.0 or (page_ui.find_child("volume_sfx", true, false) != null and bar.max_value > bar.page + 1.0)      # the rods do not fade at the edges


## Half the width of the ribbon under the finger: as wide as the drop is there, and never less than the word.
func _touch_wide(id: String) -> float:
	var d: Vector4 = body if page == "" else PAGE_DROP
	var y: float = (absf(_rows[id][0] + _rows[id][1] * 0.5 - d.y) + _rows[id][1] * 0.42) / (d.w * 0.90)
	var room := d.z * 0.90 * pow(maxf(0.0, 1.0 - pow(minf(y, 1.0), 2.7)), 1.0 / 2.7)
	var said_w := 0.0
	for l in lines:
		said_w = l.size.x if l.key == id else said_w
	return clampf(room, said_w * 0.5 + 24.0, 250.0)


func tick(_dt: float) -> void:
	if last != "" and _rows.has(last):
		m.set_shader_parameter("touch", Vector4(_rows[last][0], _rows[last][1], finger.x, heat[last]))
		m.set_shader_parameter("touch_w", _touch_wide(last))
	else:
		m.set_shader_parameter("touch", Vector4(0, 0, 0, 0))
	var s := PackedVector4Array()
	for i in 4:
		s.append(Vector4(strokes[i].p.x, strokes[i].p.y, strokes[i].d.x, strokes[i].d.y) if i < strokes.size() else Vector4(0, 0, 0, 0))
	m.set_shader_parameter("stroke", s)


## The finger drags the marbled paper around the drop.
func _gui_input(ev: InputEvent) -> void:
	if busy or (t < gate and not still):
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_over = ev.pressed
		if ev.pressed:
			strokes.push_front({"p": ev.position, "d": Vector2.ZERO})
			if strokes.size() > 4:
				strokes.pop_back()
	elif ev is InputEventMouseMotion and _over and not strokes.is_empty():
		strokes[0].d = ev.position - strokes[0].p


# ---------------- the hand of the pages (pause_pages.gd) ----------------

const FIELD := Rect2(88, 184, 544, 932)
const TEXT := CREAM
const SOFT := Color("e6d6c4")
const FIGURE := 104.0
const ROD_EDGE := 25.0

func strong() -> Color:
	if game.god_id == "horus":
		return Color("fda842")
	if game.god_id == "set":
		return Color("fadab0")
	return GOLD if game.god_id != "anubis" else Color("7fd3cb")


func rim() -> Array:                          # the inks of the drop, from the edge in
	if game.god_id == "horus":
		return [Color("fe684c"), Color("744482"), CREAM, Color("3f1d44")]
	if game.god_id == "set":
		return [Color("6fa698"), Color("6f6795"), CREAM, Color("593d37")]
	return [GOLD, RED, CREAM, NIGHT] if game.god_id != "anubis" else [Color("48b7b0"), Color("6d3350"), CREAM, Color("1d1330")]


static func _blot(c: Vector2, r: float, turn_by: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in 49:
		var a := TAU * i / 48.0
		out.append(c + Vector2.from_angle(a) * r * (1.0 + 0.020 * sin(a * 3.0 + turn_by) + 0.014 * sin(a * 5.0 - turn_by * 1.7)))
	return out


## A spell in a small drop of the same inks.
func figure(ci: Control, sid: String, n: int) -> void:
	var c := Vector2(FIGURE, FIGURE) * 0.5
	var inks := rim()
	for i in 4:
		var ring := _blot(c, FIGURE * 0.5 * [0.96, 0.87, 0.76, 0.70][i], n * 1.9)
		ci.draw_colored_polygon(ring.slice(0, -1), inks[i])
		ci.draw_polyline(ring, PEN, 1.4, true)
	draw_emblem(ci, sid, c, FIGURE * 0.44, (game._sym_color(int(Data.spell_def(sid).symbol)) as Color).lightened(0.28), Color(0, 0, 0, 0), 2.9)


func badge(ci: Control, id: String) -> void:
	var c := ci.size * 0.5
	ci.draw_circle(c, 32.0, rim()[0], true, -1.0, true)
	ci.draw_circle(c, 28.5, rim()[2], true, -1.0, true)
	ci.draw_circle(c, 26.0, rim()[3], true, -1.0, true)
	Art.draw_relic_icon(ci, c, 14.0, id)


func line(ci: Control) -> void:
	var y := ci.size.y * 0.5
	for s in [-1.0, 1.0]:
		ci.draw_line(Vector2(ci.size.x * 0.5 + s * 14.0, y), Vector2(ci.size.x * 0.5 + s * 110.0, y), Color(strong(), 0.8), 1.6, true)
	diamond(ci, Vector2(ci.size.x * 0.5, y), 6, 5, strong())


func box(ci: Control) -> void:
	for i in 3:
		var sb := StyleBoxFlat.new()
		sb.draw_center = false
		sb.border_color = rim()[i]
		sb.set_border_width_all(3)
		sb.set_corner_radius_all(26 - i * 4)
		sb.anti_aliasing = true
		ci.draw_style_box(sb, Rect2(Vector2.ZERO, ci.size).grow(-4.0 * i))


func track(ci: Control, k: float) -> void:
	ci.draw_line(Vector2(6, 0), Vector2(6, ci.size.y), Color(CREAM, 0.30), 1.4, true)
	ci.draw_circle(Vector2(6, lerpf(7.0, ci.size.y - 7.0, k)), 7.0, strong(), true, -1.0, true)
