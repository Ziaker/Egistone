extends "res://prototypes/pausa/kit.gd"
## Option 1, "Gravura": the game becomes a plate of the Description de l'Égypte.

const SHADER := preload("res://prototypes/pausa/gravura.gdshader")
const TOP := 132.0
const FOOT := 1234.0

var m: ShaderMaterial
var tops := {}                     # id -> [y, height]
var extra: Control                 # what is coloured by hand: stars, stamps of the rules
var info_y := 0.0
var last := ""
var sky: Control                   # the frame of the picture: the birds do not leave it
var flock: Control


func build() -> void:
	gate = 1.10
	var first := 112.0
	var step := 92.0
	var info := 0.0
	if d.goal != "":
		info += 46.0
	if d.note != "":
		info += 34.0
	if not d.stars.is_empty():
		info += 86.0
	info += 66.0 * d.rules.size()
	if info > 300.0:
		first = 96.0
		step = 82.0
	var y := FOOT - first - step * 4.0
	info_y = y - info
	for i in IDS.size():
		var h := first if i == 0 else step
		tops[IDS[i]] = [y, h]
		pads[IDS[i]] = Rect2(44, y, 632, h)
		y += h
	var pic := Rect2(44, TOP, 632, info_y - TOP - (20.0 if info > 0.0 else 16.0))
	var words := page(_words)
	m = mat(SHADER, {"shot": shot, "full": full, "words": words, "accent": ACCENT.get(d.god, ACCENT.ra), "pic": Vector4(pic.position.x, pic.position.y, pic.size.x, pic.size.y),
		"head_row": Vector4(tops.resume[0], tops.resume[1], 0, 0), "stack": PackedFloat32Array(d.stack), "expo": 2.1 if d.night else 1.0, "src_y": clampf(470.0 - pic.size.y * 0.62, 92.0, 330.0)})
	m.set_shader_parameter("alive", 0.0 if still else 1.0)
	veil(m)
	sky = Control.new()
	sky.position = pic.position
	sky.size = pic.size
	sky.clip_contents = true
	sky.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(sky)
	flock = DrawBox.new(_flock, pic.size)
	sky.add_child(flock)
	extra = DrawBox.new(_extra, Vector2(W, H))
	extra.modulate.a = 0.0
	add_child(extra)


func _words(ci: Control) -> void:
	var r := Color(1, 0, 0)
	say(ci, String(d.title).to_upper(), face("head", 9), 78, Vector2(364, 110), Color(0, 1, 0), 0, 300)
	say(ci, d.points, face("head", 1), 31, Vector2(46, 92), r, -1, 150)
	say(ci, "PONTOS" if TranslationServer.get_locale() != "en" else "POINTS", face("num", 2), 17, Vector2(46, 114), r, -1, 150)
	say(ci, d.phase, face("head", 1), 31, Vector2(674, 92), r, 1, 150)
	say(ci, "PL. " + String(d.phase).get_slice(" ", 1), face("num", 2), 17, Vector2(674, 114), r, 1, 150)
	var y := info_y
	if d.note != "":
		say(ci, d.note, face("num", 1), 25, Vector2(360, y + 26), r, 0, 600)
		y += 34.0
	if d.goal != "":
		say(ci, d.goal, face("head"), 33, Vector2(360, y + 33), r, 0, 600)
		y += 46.0
	if not d.stars.is_empty():
		for i in d.stars.size():
			say(ci, d.stars[i][0], face("num"), 25, Vector2(360 + (i - 1) * 206 + 22, y + 45), r, 0, 140)
		y += 86.0
	for q in d.rules:
		say(ci, q[1], face("head"), 28, Vector2(126, y + 24), r, -1, 540)
		say(ci, q[2], face("body"), 18, Vector2(126, y + 48), r, -1, 545)
		y += 66.0
	for i in IDS.size():
		var top: float = tops[IDS[i]][0]
		var h: float = tops[IDS[i]][1]
		if i > 0 or info_y < top - 1.0:
			ci.draw_line(Vector2(66, top), Vector2(338, top), r, 1.3, true)
			ci.draw_line(Vector2(382, top), Vector2(654, top), r, 1.3, true)
			ci.draw_colored_polygon(PackedVector2Array([Vector2(360, top - 5), Vector2(367, top), Vector2(360, top + 5), Vector2(353, top)]), r)
		var px := 66 if i == 0 else 45
		say(ci, d.items[i][1], face("head", 1), px, Vector2(360, top + h * 0.5 + px * 0.29), r if d.items[i][2] else Color(0.4, 0, 0), 0, 440)
		draw_sign(ci, IDS[i], Vector2(98, top + h * 0.5 + 1), 50.0 if i == 0 else 40.0, r, 2.9)


func _extra(ci: Control) -> void:
	var y := info_y + (34.0 if d.note != "" else 0.0) + (46.0 if d.goal != "" else 0.0)
	if not d.stars.is_empty():
		for i in d.stars.size():
			var w := wide(d.stars[i][0], face("num"), 25)
			draw_star(ci, Vector2(360 + (i - 1) * 206 + 22 - w * 0.5 - 30, y + 36), 21.0, d.stars[i][1])
		y += 86.0
	for q in d.rules:
		preload("res://scripts/ui/crayon_glyphs.gd").draw(ci, q[0], Vector2(88, y + 29), 44.0, Color("7a2a18"))
		y += 66.0


## Ibises cross the sky of the plate, with a rest between one flight and the next.
func _flock(ci: Control) -> void:
	if still or t < 1.2:
		return
	var turn := fmod(t - 1.0, 13.0)
	const PLACE := [[0, 0], [-56, -22], [-50, 27], [-113, -39], [-104, 55], [-166, -22], [-178, 36]]
	var lead := Vector2(-30.0 + turn * 104.0, sky.size.y * 0.235 - 26.0 * sin(turn * 0.42))
	for i in PLACE.size():
		var p := lead + Vector2(PLACE[i][0], PLACE[i][1]) + Vector2(sin(t * 0.9 + i * 1.7) * 5.0, cos(t * 1.3 + i * 2.1) * 4.0)
		_ibis(ci, p, 19.0 - 0.9 * i, t * 7.2 + i * 1.15)


## Neck stretched, bill curved down, legs behind, as they fly; the wing beats and bends at the wrist.
func _ibis(ci: Control, p: Vector2, s: float, ph: float) -> void:
	const INK := Color("2a1a18")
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


func enter() -> void:
	go(put.bind(m, "hud"), 1.0, 0.0, 0.10, 0.22, Tween.TRANS_SINE)
	go(put.bind(m, "rule_k"), 0.0, 1.0, 0.04, 0.78, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	go(put.bind(m, "plate_k"), 0.0, 1.0, 0.30, 0.86, Tween.TRANS_QUINT, Tween.EASE_IN_OUT)
	go(put.bind(m, "ink_k"), 0.0, 1.0, 0.72, 0.85, Tween.TRANS_SINE, Tween.EASE_OUT)
	if still:
		put(1.0, m, "dry")
	else:                              # it goes on by itself: a choice does not cut it
		var slow := create_tween().set_ignore_time_scale(true)
		slow.tween_interval(0.75)
		slow.tween_method(put.bind(m, "dry"), 0.0, 1.0, 1.9).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	go(func(v: float) -> void: extra.modulate.a = v, 0.0, 1.0, 1.15, 0.35)


func tick(_dt: float) -> void:
	flock.queue_redraw()
	for id in IDS:
		if heat[id] > 0.0 and (held == id or last == id):
			last = id
			m.set_shader_parameter("touch_row", Vector2(tops[id][0], tops[id][1]))
			m.set_shader_parameter("touch", Vector4(finger.x, finger.y, 60.0 + 640.0 * heat[id], heat[id]))
	if held == "" and last != "" and heat[last] <= 0.0:
		m.set_shader_parameter("touch", Vector4(0, 0, 0, 0))
		last = ""


func leave(id: String) -> void:
	if id != "resume":
		after(0.25, func(): chosen.emit(id))
		return
	m.set_shader_parameter("back_at", finger)
	go(func(v: float) -> void: flock.modulate.a = v, 1.0, 0.0, 0.0, 0.14)
	go(func(v: float) -> void: extra.modulate.a = v, 1.0, 0.0, 0.0, 0.12)
	go(put.bind(m, "back_k"), 0.0, 1.0, 0.0, 0.62, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	go(put.bind(m, "plate_k"), 1.0, 0.0, 0.06, 0.56, Tween.TRANS_QUART, Tween.EASE_IN_OUT)
	go(put.bind(m, "hud"), 0.0, 1.0, 0.50, 0.16, Tween.TRANS_SINE)
	after(0.70, func():
		chosen.emit(id)
		gone.emit()
		visible = false)
