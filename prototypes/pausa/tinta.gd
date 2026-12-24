extends "res://prototypes/pausa/kit.gd"
## Option 3, "Tinta": a drop of ink pushes the game aside and the comb turns it into marbled paper; on the way back it recomposes itself.

const SHADER := preload("res://prototypes/pausa/tinta.gdshader")

var m: ShaderMaterial
var tops := {}
var extra: Control
var info_y := 0.0
var drop := Vector4()
var blobs: Array = []              # {p, r, to, ink}
var strokes: Array = []            # {p, d}
var last := ""


func build() -> void:
	gate = 1.20
	var info: float = (42.0 if d.goal != "" else 0.0) + (30.0 if d.note != "" else 0.0) + (82.0 if not d.stars.is_empty() else 0.0) + 64.0 * d.rules.size()
	var first := 116.0 if info < 300.0 else 92.0
	var step := 92.0 if info < 300.0 else 76.0
	var head := 118.0 if info < 300.0 else 92.0
	var total: float = head + info + first + step * 4.0
	var mid := 664.0
	var y := mid - total * 0.5
	var title_y := y
	y += head
	info_y = y
	y += info
	for i in IDS.size():
		var h := first if i == 0 else step
		tops[IDS[i]] = [y, h]
		pads[IDS[i]] = Rect2(110, y, 500, h)
		y += h
	d.title_y = title_y
	var ra: bool = d.god != "anubis"
	m = mat(SHADER, {"full": full, "words": page(_words), "at": at, "centre": Vector2(360, mid), "body": Vector2(306.0 if info < 100.0 else 330.0, total * 0.5 + 84.0),
		"main_row": Vector4(tops.resume[0], tops.resume[1], 0, 0)})
	if not ra:
		m.set_shader_parameter("night_ink", Color("1d1330"))
		m.set_shader_parameter("rim_b", Color("6d3350"))
		m.set_shader_parameter("rim_c", Color("48b7b0"))
	veil(m)
	extra = DrawBox.new(_extra, Vector2(W, H))
	extra.modulate.a = 0.0
	add_child(extra)


func _words(ci: Control) -> void:
	var r := Color(1, 0, 0)
	var g := Color(0, 1, 0)
	var y: float = d.title_y
	var big := info_y - y > 100.0
	say(ci, d.title, face("head", 5), 84 if big else 66, Vector2(362, y + (74 if big else 60)), r, 0, 460)
	for s in [-1.0, 1.0]:
		ci.draw_line(Vector2(360 + s * 18, info_y - 14), Vector2(360 + s * 128, info_y - 14), Color(0, 0, 1), 2.0, true)
	ci.draw_colored_polygon(PackedVector2Array([Vector2(360, info_y - 21), Vector2(368, info_y - 14), Vector2(360, info_y - 7), Vector2(352, info_y - 14)]), Color(0, 0, 1))
	y = info_y
	if d.note != "":
		say(ci, d.note, face("num", 1), 24, Vector2(360, y + 25), Color(0, 0, 1), 0, 480)
		y += 30.0
	if d.goal != "":
		say(ci, d.goal, face("body"), 25, Vector2(360, y + 30), g, 0, 500)
		y += 42.0
	if not d.stars.is_empty():
		for i in d.stars.size():
			say(ci, d.stars[i][0], face("num"), 24, Vector2(360 + (i - 1) * 172, y + 68), g if d.stars[i][1] else Color(0, 0.5, 0), 0, 160)
		y += 82.0
	for q in d.rules:
		say(ci, q[1], face("head"), 27, Vector2(146, y + 24), g, -1, 480)
		say(ci, q[2], face("body"), 17, Vector2(146, y + 46), g, -1, 482)
		y += 64.0
	for i in IDS.size():
		var h: float = tops[IDS[i]][1]
		var px := 64 if i == 0 else 46
		if h < 80.0 or (i == 0 and h < 100.0):
			px = 52 if i == 0 else 40
		say(ci, d.items[i][1], face("head", 1), px, Vector2(360, tops[IDS[i]][0] + h * 0.5 + px * 0.28), r, 0, 440)


func _extra(ci: Control) -> void:
	var y := info_y + (30.0 if d.note != "" else 0.0) + (42.0 if d.goal != "" else 0.0)
	if not d.stars.is_empty():
		for i in d.stars.size():
			draw_star(ci, Vector2(360 + (i - 1) * 172, y + 25), 20.0, d.stars[i][1], Color("150d1c"))
		y += 82.0
	for q in d.rules:
		preload("res://scripts/ui/crayon_glyphs.gd").draw(ci, q[0], Vector2(112, y + 29), 42.0, Color("fbe9d2"))
		y += 64.0


func _drops(v: float, i: int) -> void:
	drop[i] = v
	m.set_shader_parameter("drops", drop)


func enter() -> void:
	go(_drops.bind(0), 0.0, 1.0, 0.0, 0.16, Tween.TRANS_BACK, Tween.EASE_OUT)
	go(_drops.bind(1), 0.0, 1.0, 0.10, 0.62, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(_drops.bind(2), 0.0, 1.0, 0.24, 0.78, Tween.TRANS_BACK, Tween.EASE_OUT)
	go(_drops.bind(3), 0.0, 1.0, 0.52, 0.70, Tween.TRANS_BACK, Tween.EASE_OUT)
	go(put.bind(m, "comb_k"), 0.0, 1.0, 0.16, 1.05, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(put.bind(m, "curl_k"), 0.0, 1.0, 0.34, 1.05, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(put.bind(m, "flat_k"), 0.0, 1.0, 0.45, 0.80, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	go(put.bind(m, "petal_k"), 0.0, 1.0, 0.78, 0.85, Tween.TRANS_BACK, Tween.EASE_OUT)
	go(put.bind(m, "ink_k"), 0.0, 1.0, 0.70, 0.80, Tween.TRANS_CUBIC, Tween.EASE_OUT)
	go(func(v: float) -> void: extra.modulate.a = v, 0.0, 1.0, 1.25, 0.3)


func tick(dt: float) -> void:
	for id in IDS:
		if heat[id] > 0.0 and (held == id or last == id):
			last = id
			m.set_shader_parameter("touch", Vector4(tops[id][0], tops[id][1], finger.x, heat[id]))
	if held == "" and last != "" and heat[last] <= 0.0:
		m.set_shader_parameter("touch", Vector4(0, 0, 0, 0))
		last = ""
	for b in blobs:
		b.r = lerpf(b.r, b.to, 1.0 - exp(-dt * 7.0))
		b.t += dt
		if b.t > 1.4:
			b.to = 0.0
	blobs = blobs.filter(func(b): return b.t < 1.4 or b.r > 0.6)
	var a := PackedVector4Array()
	for i in 6:
		a.append(Vector4(blobs[i].p.x, blobs[i].p.y, blobs[i].r, blobs[i].ink) if i < blobs.size() else Vector4(0, 0, 0, 0))
	m.set_shader_parameter("blob", a)
	var s := PackedVector4Array()
	for i in 4:
		s.append(Vector4(strokes[i].p.x, strokes[i].p.y, strokes[i].d.x, strokes[i].d.y) if i < strokes.size() else Vector4(0, 0, 0, 0))
	m.set_shader_parameter("stroke", s)


func touched(p: Vector2) -> void:
	if pad_at(p) == "":
		strokes.push_front({"p": p, "d": Vector2.ZERO})
		if strokes.size() > 4:
			strokes.pop_back()


func dragged(_from: Vector2, to: Vector2) -> void:
	if not strokes.is_empty() and held == "" and pad_at(strokes[0].p) == "":
		strokes[0].d = to - strokes[0].p


func leave(id: String) -> void:
	if id != "resume":
		after(0.3, func(): chosen.emit(id))
		return
	for q in strokes:
		var q0: Vector2 = q.d
		go(func(v: float) -> void: q.d = q0 * v, 1.0, 0.0, 0.0, 0.3)
	go(func(v: float) -> void: extra.modulate.a = v, 1.0, 0.0, 0.0, 0.12)
	go(put.bind(m, "ink_k"), 1.0, 0.0, 0.0, 0.34, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(put.bind(m, "petal_k"), 1.0, 0.0, 0.05, 0.30, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(_drops.bind(3), 1.0, 0.0, 0.15, 0.40, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(_drops.bind(2), 1.0, 0.0, 0.12, 0.62, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(_drops.bind(1), 1.0, 0.0, 0.26, 0.58, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(_drops.bind(0), 1.0, 0.0, 0.72, 0.16, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(put.bind(m, "flat_k"), 1.0, 0.0, 0.05, 0.60, Tween.TRANS_SINE)
	go(put.bind(m, "curl_k"), 1.0, 0.0, 0.08, 0.72, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(put.bind(m, "comb_k"), 1.0, 0.0, 0.16, 0.74, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	after(0.92, func():
		chosen.emit(id)
		gone.emit()
		visible = false)
