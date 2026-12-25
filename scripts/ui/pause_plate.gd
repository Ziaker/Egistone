extends "res://scripts/ui/pause_base.gd"
## "Gravura" (creator, 2026-12-24): the game becomes a plate of the Description de l'Égypte. A ruling machine crosses the screen, the picture
## draws back into its frame and the words are engraved under it. On a page the picture is the band at the top of the plate.

const SHADER := preload("res://scripts/fx/pause_plate.gdshader")
const REVEAL := preload("res://scripts/fx/pause_page.gdshader")
const INK := Color("2a1a18")
const PAPER := Color(0.980, 0.926, 0.838)
const TOP := 132.0
const FOOT := 1234.0
const BAND := Rect2(44, 132, 632, 118)      # the picture over a page
const TIP := 0.236                          # rows of the painted Nile (game.nile_bg), as parts of its height: the top of the great pyramid,
const SHORE := 0.320                        # where the river begins
const WAVES := 0.326                        # and where it moves
const FRIEZE := 46.0                        # what the frieze takes above the brim (scripts/fx/brim_frieze.gd), with some air
const LEAST := 118.0                        # the picture of the choices is never lower than the band
const BACK := Rect2(44, 1146, 632, 88)
const LOOK := 0                             # for the shaders both looks share
const REST := {"hud": 0.0, "rule_k": 1.0, "plate_k": 1.0, "ink_k": 1.0, "head_k": 1.0, "dry": 1.0, "back_k": 0.0}

var m: ShaderMaterial
var reveal: ShaderMaterial
var frame := Rect2(44, 132, 632, 592)       # where the picture is now
var info_y := 0.0
var hand: Control                           # what is coloured by hand: stars, stamps of the rules
var sky: Control                            # the birds do not leave the picture
var flock: Control
var _rows := {}                             # id -> [y, height]
var _asks := {}                             # y of the stars and of each rule


func build() -> void:
	gate = 1.10
	var stack := PackedFloat32Array()
	for c in 6:
		var y := H
		for r in game.board.ROWS:
			if game.board.grid[r][c] != null:
				y = game.board.position.y + r * 80.0 - position.y
				break
		stack.append(y)
	m = mat(SHADER, {"accent": accent(), "stack": stack, "expo": 2.1 if info.night else 1.0, "alive": 0.0 if still else 1.0, "river_y": _row_of(WAVES)})
	veil(m)
	sky = Control.new()
	sky.clip_contents = true
	sky.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(sky)
	flock = DrawBox.new(_flock, Vector2(BAND.size.x, H))
	sky.add_child(flock)
	hand = DrawBox.new(_hand, Vector2(W, H))
	hand.modulate.a = 0.0
	add_child(hand)
	reveal = mat(REVEAL, {"look": LOOK})


func pictures(shot: Texture2D, full: Texture2D) -> void:
	m.set_shader_parameter("shot", shot)
	m.set_shader_parameter("full", full)


func wants_place() -> bool:
	return true


# ---------------- writing ----------------

func write() -> void:
	_clear()
	if page == "":
		_write_choices()
	else:
		word("title", (tr("PAUSE_POWERS") if page == "powers" else tr("MENU_SETTINGS")).to_upper(), face("head", 9), _fixed(72), Vector2(364, 102), Color(0, 1, 0), 0, 600)
		_row("back", BACK.position.y, BACK.size.y, 45)
	_wrote()


func _write_choices() -> void:
	const RED := Color(1, 0, 0)            # r: ink. g: the title, in open letters
	var k := Ui.fs(100) / 100.0            # the player's text size: the words grow and the picture gives way
	word("title", tr("PAUSE_TITLE").to_upper(), face("head", 9), _fixed(78), Vector2(364, 110), Color(0, 1, 0), 0, 300)
	word("left", info.left[0], face("head", 1), 31, Vector2(46, 92), RED, -1, 150)
	word("left", info.left[1], face("num", 2), 17, Vector2(46, 114), RED, -1, 150)
	word("right", info.right[0], face("head", 1), 31, Vector2(674, 92), RED, 1, 150)
	word("right", info.right[1], face("num", 2), 17, Vector2(674, 114), RED, 1, 150)
	# from the bottom up: the five choices, then what the run has to say, then the picture with what is left
	var rule_h := []
	var tall := 0.0
	for q in info.rules:
		rule_h.append(28.0 * k + 17.0 + split(q[2], face("body"), Ui.fs(18), 545.0).size() * 18.0 * k * 1.24)
		tall += rule_h[-1]
	tall += (34.0 * k if info.note != "" else 0.0) + (46.0 * k if info.goal != "" else 0.0) + (61.0 + 25.0 * k if not info.stars.is_empty() else 0.0)
	var first := (112.0 if tall <= 300.0 else 96.0) * (1.0 + 0.45 * (k - 1.0))
	var step := (92.0 if tall <= 300.0 else 82.0) * (1.0 + 0.45 * (k - 1.0))
	var gap := 20.0 if tall > 0.0 else 16.0
	var squeeze := minf(1.0, (FOOT - TOP - LEAST - gap - tall) / (first + step * 4.0))
	first *= squeeze
	step *= squeeze
	var y := FOOT - first - step * 4.0
	info_y = y - tall
	frame = Rect2(BAND.position.x, TOP, BAND.size.x, info_y - TOP - gap)
	_asks = {"stars": 0.0, "rules": []}
	var to := info_y
	if info.note != "":
		word("note", info.note, face("num", 1), 25, Vector2(360, to + 26.0 * k), RED, 0, 600)
		to += 34.0 * k
	if info.goal != "":
		word("goal", info.goal, face("head"), 33, Vector2(360, to + 33.0 * k), RED, 0, 600)
		to += 46.0 * k
	if not info.stars.is_empty():
		_asks.stars = to
		for i in info.stars.size():
			word("star%d" % i, info.stars[i][0], face("num"), 25, Vector2(382 + (i - 1) * 206, to + 27.0 + 18.0 * k), RED, 0, 140)
		to += 61.0 + 25.0 * k
	for i in info.rules.size():
		_asks.rules.append(to)
		word("rule%d" % i, info.rules[i][1], face("head"), 28, Vector2(126, to + 24.0 * k), RED, -1, 540)
		words("rule%d" % i, info.rules[i][2], face("body"), 18, Vector2(126, to + 48.0 * k), RED, -1, 545)
		to += rule_h[i]
	for i in IDS.size():
		_row(IDS[i], y, first if i == 0 else step, 66 if i == 0 else 45)
		y += first if i == 0 else step
	hand.queue_redraw()


## A size that does not follow the size of the text: the title is already large, and beside it there are the corners.
func _fixed(px: int) -> int:
	return int(px * 100.0 / Ui.fs(100))


func _row(id: String, y: float, h: float, px: int) -> void:
	_rows[id] = [y, h]
	pad(id, Rect2(BAND.position.x, y, BAND.size.x, h))
	var sz := mini(px, int(h * 0.60 / (Ui.fs(100) / 100.0)))
	word(id, label_of(id), face("head", 1), sz, Vector2(360, y + h * 0.5 + Ui.fs(sz) * 0.29), Color(1, 0, 0) if open_to(id) else Color(0.4, 0, 0), 0, 440)


func marks(ci: Control) -> void:
	const RED := Color(1, 0, 0)
	for id in pads:
		var y: float = _rows[id][0]
		var h: float = _rows[id][1]
		if id != "resume" or info_y < y - 1.0:
			ci.draw_line(Vector2(66, y), Vector2(338, y), RED, 1.3, true)
			ci.draw_line(Vector2(382, y), Vector2(654, y), RED, 1.3, true)
			diamond(ci, Vector2(360, y), 7, 5, RED)
		draw_sign(ci, id, Vector2(98, y + h * 0.5 + 1), minf(50.0 if id == "resume" else 40.0, h * 0.5), RED, 2.9)


func _hand(ci: Control) -> void:
	for i in info.stars.size():
		var w := 0.0
		for l in lines:
			w = l.size.x if l.key == "star%d" % i else w
		draw_star(ci, Vector2(382 + (i - 1) * 206 - w * 0.5 - 30, _asks.stars + 36), 21.0, info.stars[i][1])
	for i in info.rules.size():
		Glyphs.draw(ci, info.rules[i][0], Vector2(88, _asks.rules[i] + 29), 44.0, Color("7a2a18"))


# ---------------- the sky of the plate ----------------

## Ibises cross it, with a rest between one flight and the next.
func _flock(ci: Control) -> void:
	if still or t < 1.2:
		return
	const PLACE := [[0, 0], [-56, -22], [-50, 27], [-113, -39], [-104, 55], [-166, -22], [-178, 36]]
	var turn_t := fmod(t - 1.0, 13.0)
	var k := clampf((sky.size.y - LEAST) / 200.0, 0.0, 1.0)      # smaller and closer together in the band
	var lead := Vector2(-30.0 + turn_t * 104.0, sky.size.y * lerpf(0.40, 0.235, k) - 26.0 * k * sin(turn_t * 0.42))
	for i in PLACE.size():
		var p := lead + (Vector2(PLACE[i][0], PLACE[i][1]) + Vector2(sin(t * 0.9 + i * 1.7) * 5.0, cos(t * 1.3 + i * 2.1) * 4.0)) * lerpf(0.62, 1.0, k)
		_ibis(ci, p, (19.0 - 0.9 * i) * lerpf(0.68, 1.0, k), t * 7.2 + i * 1.15)


## Neck stretched, bill curved down, legs behind, as they fly; the wing beats and bends at the wrist.
func _ibis(ci: Control, p: Vector2, s: float, ph: float) -> void:
	var f := sin(ph)
	var bend := cos(ph) * 0.30
	var up := p + Vector2(0, -f * s * 0.14)
	var far := [Vector2(0.22, -0.06), Vector2(0.02, -0.52 * f - 0.10), Vector2(-0.34, -1.02 * f - bend)]
	var near := [Vector2(0.16, 0.0), Vector2(-0.10, -0.66 * f), Vector2(-0.62, -1.26 * f - bend)]
	ci.draw_polyline(PackedVector2Array(far.map(func(v): return up + v * s)), Color(INK, 0.62), s * 0.13, true)
	for q in [[0.30, 1], [0.17, 2]]:                          # broad near the body, narrow at the tip
		ci.draw_line(up + near[q[1] - 1] * s, up + near[q[1]] * s, INK, s * q[0], true)
		ci.draw_circle(up + near[q[1]] * s, s * q[0] * 0.5, INK, true, -1.0, true)
	ci.draw_colored_polygon(PackedVector2Array([up + Vector2(0.52, -0.07) * s, up + Vector2(0.20, 0.13) * s, up + Vector2(-0.30, 0.12) * s, up + Vector2(-0.62, 0.02) * s, up + Vector2(-0.16, -0.09) * s]), INK)
	ci.draw_polyline(PackedVector2Array([up + Vector2(0.44, -0.02) * s, up + Vector2(0.78, -0.07) * s, up + Vector2(0.98, -0.05) * s, up + Vector2(1.18, 0.04) * s, up + Vector2(1.30, 0.17) * s]), INK, s * 0.10, true)
	ci.draw_circle(up + Vector2(0.93, -0.06) * s, s * 0.085, INK, true, -1.0, true)
	ci.draw_line(up + Vector2(-0.50, 0.04) * s, up + Vector2(-1.02, 0.10) * s, INK, s * 0.07, true)


# ---------------- movement ----------------

func _u(v: Variant, k: String) -> void:
	m.set_shader_parameter(k, v)


## The painting behind the well follows the height of the screen, so its horizon is not always on the same row of the layout.
func _row_of(part: float) -> float:
	return part * game.nile_bg.size.y - position.y


func fit() -> void:
	_u(_row_of(WAVES), "river_y")
	_frame(_frame_now())


## The frame of the picture and the first row of the game in it.
func _frame(v: Vector3) -> void:             # y of its top, height, first row
	m.set_shader_parameter("pic", Vector4(BAND.position.x, v.x, BAND.size.x, v.y))
	m.set_shader_parameter("src_y", v.z)
	sky.position = Vector2(BAND.position.x, v.x)
	sky.size = Vector2(BAND.size.x, v.y)


## The river begins near the middle of the picture; in a low one the pyramids are still whole.
func _frame_now() -> Vector3:
	var h := frame.size.y if page == "" else BAND.size.y
	var tip := _row_of(TIP) - 8.0
	var row := clampf(_row_of(SHORE) - h * 0.52, -position.y, tip)
	# the frieze of the brim is never cut by the frame: whole, or out of it
	var brim: float = game.board.position.y - position.y
	if row > brim - FRIEZE and row < brim + 3.0:
		row = brim + 3.0 if brim + 3.0 <= tip else brim - FRIEZE
	return Vector3(TOP, h, row)


func _line_now() -> Vector2:
	var id := "resume" if page == "" else "back"
	return Vector2(_rows[id][0], _rows[id][1])


func enter() -> void:
	_frame(_frame_now())
	_u(_line_now(), "head_row")
	go(_u.bind("hud"), 1.0, 0.0, 0.10, 0.22, Tween.TRANS_SINE)
	go(_u.bind("rule_k"), 0.0, 1.0, 0.04, 0.78, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	go(_u.bind("plate_k"), 0.0, 1.0, 0.30, 0.86, Tween.TRANS_QUINT, Tween.EASE_IN_OUT)
	go(_u.bind("ink_k"), 0.0, 1.0, 0.72, 0.85, Tween.TRANS_SINE, Tween.EASE_OUT)
	go(_u.bind("head_k"), 0.0, 1.0, 1.06, 0.22, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	go(_hand_k, 0.0, 1.0, 1.15, 0.35)
	_u(1.0 if still else 0.0, "dry")
	if not still:                      # it goes on by itself: a choice does not cut it
		var slow := create_tween().set_ignore_time_scale(true)
		slow.tween_interval(0.75)
		slow.tween_method(_u.bind("dry"), 0.0, 1.0, 1.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func _hand_k(v: float) -> void:
	hand.modulate.a = v


func rest() -> void:
	for k in REST:
		_u(REST[k], k)
	flock.modulate.a = 1.0
	_hand_k(1.0)
	_frame(_frame_now())
	_u(_line_now(), "head_row")


func exit() -> float:
	_u(finger if finger.x >= 0.0 else (pads.get("resume", BACK) as Rect2).get_center(), "back_at")
	go(func(v: float) -> void: flock.modulate.a = v, 1.0, 0.0, 0.0, 0.14)
	go(_hand_k, 1.0, 0.0, 0.0, 0.12)
	go(_u.bind("back_k"), 0.0, 1.0, 0.0, 0.62, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	go(_u.bind("plate_k"), 1.0, 0.0, 0.06, 0.56, Tween.TRANS_QUART, Tween.EASE_IN_OUT)
	go(_u.bind("hud"), 0.0, 1.0, 0.50, 0.12, Tween.TRANS_SINE)
	return 0.74


## The words fade from the bottom up, the picture goes to its new frame and the next words are engraved from the top down.
func turn() -> void:
	var was: Vector4 = m.get_shader_parameter("pic")
	var from := Vector3(was.y, was.w, float(m.get_shader_parameter("src_y")))
	var opening := page != ""
	go(_u.bind("ink_k"), 1.0, 0.0, 0.0, 0.22, Tween.TRANS_SINE, Tween.EASE_IN)
	go(_u.bind("head_k"), 1.0, 0.0, 0.0, 0.18, Tween.TRANS_SINE, Tween.EASE_IN)
	go(_hand_k, hand.modulate.a, 0.0, 0.0, 0.12)
	go(_reveal_k, 0.0 if opening else 1.0, 0.0, 0.0, 0.22, Tween.TRANS_SINE, Tween.EASE_IN)
	go(_frame, from, _frame_now(), 0.04, 0.60, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	after(0.23, func() -> void:
		write()
		_u(_line_now(), "head_row")
		go(_u.bind("ink_k"), 0.0, 1.0, 0.13, 0.62, Tween.TRANS_SINE, Tween.EASE_OUT)
		go(_u.bind("head_k"), 0.0, 1.0, 0.43, 0.22, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
		if opening:
			go(_reveal_k, 0.0, 1.0, 0.24, 0.51, Tween.TRANS_SINE, Tween.EASE_OUT)      # the picture has left the place of the page
		else:
			drop_page()
			go(_hand_k, 0.0, 1.0, 0.43, 0.30)
		after(0.37, touchable.bind(true)))


func _reveal_k(v: float) -> void:
	for q in _mats:
		if q != m:
			q.set_shader_parameter("k", v)


func tick(_dt: float) -> void:
	flock.queue_redraw()
	if last != "" and _rows.has(last):
		m.set_shader_parameter("touch_row", Vector2(_rows[last][0], _rows[last][1]))
		m.set_shader_parameter("touch", Vector4(finger.x, finger.y, 60.0 + 640.0 * heat[last], heat[last]))
	else:
		m.set_shader_parameter("touch", Vector4(0, 0, 0, 0))


# ---------------- the hand of the pages (pause_pages.gd) ----------------

const FIELD := Rect2(44, 262, 632, 876)      # where a page goes
const TEXT := INK
const SOFT := Color("4d3a33")
const FIGURE := 112.0
const ROD_EDGE := 16.0

func strong() -> Color:                       # what must be noticed in a text
	return accent().darkened(0.12)


## A figure of the plate: a ruled square, the disc of the spell coloured by hand and its sign over it.
func figure(ci: Control, sid: String, n: int) -> void:
	var s := FIGURE - 4.0
	var o := Vector2(2, 2)
	var c := o + Vector2(s, s) * 0.5
	var r := s * 0.375
	var y := 7.0
	while y < s - 5.0:
		var half := sqrt(maxf(0.0, r * r - pow(o.y + y - c.y, 2.0))) + 1.5
		var wd := lerpf(1.7, 0.75, y / s)
		if half < 3.0:
			ci.draw_rect(Rect2(o.x + 6, o.y + y, s - 12, wd), Color(INK, 0.86))
		else:
			ci.draw_rect(Rect2(o.x + 6, o.y + y, c.x - half - o.x - 6, wd), Color(INK, 0.86))
			ci.draw_rect(Rect2(c.x + half, o.y + y, o.x + s - 6 - c.x - half, wd), Color(INK, 0.86))
		y += 4.3
	ci.draw_rect(Rect2(o, Vector2(s, s)), INK, false, 1.7)
	ci.draw_rect(Rect2(o + Vector2(4, 4), Vector2(s - 8, s - 8)), INK, false, 0.8)
	var col: Color = game._sym_color(int(Data.spell_def(sid).symbol))
	ci.draw_circle(c + Vector2(1.6, 1.2), r, PAPER.lerp(col, 0.62), true, -1.0, true)      # laid a little off its line, as by hand
	ci.draw_circle(c, r, INK, false, 1.3, true)
	draw_emblem(ci, sid, c, r * 1.42, INK, Color(PAPER, 0.55), 2.7)
	ci.draw_string(face("num", 1), Vector2(0, FIGURE + 22), str(n), HORIZONTAL_ALIGNMENT_CENTER, FIGURE, 20, INK)


func badge(ci: Control, id: String) -> void:
	var c := ci.size * 0.5
	ci.draw_circle(c, 31.0, INK, false, 1.4, true)
	ci.draw_circle(c, 27.5, INK, false, 0.8, true)
	Art.draw_relic_icon(ci, c, 14.0, id)


func line(ci: Control) -> void:               # between two parts of a page
	var y := ci.size.y * 0.5
	ci.draw_line(Vector2(0, y), Vector2(ci.size.x, y), Color(INK, 0.55), 1.0, true)


func box(ci: Control) -> void:                # the frame of the rules
	ci.draw_rect(Rect2(Vector2(1, 1), ci.size - Vector2(2, 2)), INK, false, 1.7)
	ci.draw_rect(Rect2(Vector2(6, 6), ci.size - Vector2(12, 12)), INK, false, 0.8)


func track(ci: Control, k: float) -> void:    # how far down the page is
	ci.draw_line(Vector2(6, 0), Vector2(6, ci.size.y), Color(INK, 0.35), 1.0, true)
	diamond(ci, Vector2(6, lerpf(26.0, ci.size.y - 26.0, k)), 5.0, 26.0, INK)
