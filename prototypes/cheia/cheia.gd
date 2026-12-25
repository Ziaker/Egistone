extends "res://prototypes/cheia/kit.gd"
## "Cheia": the Nile floods the well and the words are light on the water. Kept for a future use (creator, 2026-12-24): see LEIA.md.

const SHADER := preload("res://prototypes/cheia/cheia.gdshader")

var m: ShaderMaterial
var tops := {}
var extra: Control
var rings: Array = []              # {p, t, k}
var info_y := 0.0
var surf := 262.0
var bubbles: Control
var bub: Array = []
var rng := RandomNumberGenerator.new()
var last := ""
var fish: Array = []               # {p, a, s, len, ph, v}


func build() -> void:
	gate = 0.95
	rng.seed = 4
	var info: float = (44.0 if d.goal != "" else 0.0) + (32.0 if d.note != "" else 0.0) + (84.0 if not d.stars.is_empty() else 0.0) + 66.0 * d.rules.size()
	var first := 150.0 if info < 300.0 else 104.0
	var step := 108.0 if info < 100.0 else (100.0 if info < 300.0 else 84.0)
	var total: float = info + first + step * 4.0
	var y := maxf(surf + 122.0, 1244.0 - total - maxf(0.0, (1244.0 - surf - 122.0 - total) * 0.42))
	info_y = y
	y += info
	for i in IDS.size():
		var h := first if i == 0 else step
		tops[IDS[i]] = [y, h]
		pads[IDS[i]] = Rect2(60, y, 600, h)
		y += h
	m = mat(SHADER, {"shot": shot, "full": full, "words": page(_words), "accent": ACCENT.get(d.god, ACCENT.ra), "night": 1.0 if d.night else 0.0,
		"main_row": Vector4(tops.resume[0], tops.resume[1], 0, 0)})
	veil(m)
	bubbles = DrawBox.new(_bubbles, Vector2(W, H))
	add_child(bubbles)
	extra = DrawBox.new(_extra, Vector2(W, H))
	extra.modulate.a = 0.0
	add_child(extra)


func _words(ci: Control) -> void:
	var r := Color(1, 0, 0)
	var g := Color(0, 1, 0)
	var gap := info_y - surf
	var tpx := 78 if gap > 220.0 else 50
	say(ci, d.title, face("head", 8 if gap > 220.0 else 4), tpx, Vector2(363, surf + gap * 0.5 + tpx * 0.36), g, 0, 560)
	var y := info_y
	if d.note != "":
		say(ci, d.note, face("num", 1), 25, Vector2(360, y + 25), g, 0, 600)
		y += 32.0
	if d.goal != "":
		say(ci, d.goal, face("body"), 27, Vector2(360, y + 31), g, 0, 620)
		y += 44.0
	if not d.stars.is_empty():
		for i in d.stars.size():
			say(ci, d.stars[i][0], face("num"), 26, Vector2(360 + (i - 1) * 206 + 22, y + 45), g if d.stars[i][1] else Color(0, 0.5, 0), 0, 140)
		y += 84.0
	for q in d.rules:
		say(ci, q[1], face("head"), 29, Vector2(130, y + 24), g, -1, 540)
		say(ci, q[2], face("body"), 19, Vector2(130, y + 49), g, -1, 545)
		y += 66.0
	for i in IDS.size():
		var top: float = tops[IDS[i]][0]
		var h: float = tops[IDS[i]][1]
		var px := 92 if i == 0 else 56
		if h < 96.0:
			px = 70 if i == 0 else 48
		# the path of light round each word, in the blue channel: wide in the middle, thin at the ends
		var c := Vector2(360, top + h * 0.5 + px * 0.34)
		var half := 300.0 if i == 0 else 236.0
		for k in 24:
			var u := (k + 0.5) / 24.0 * 2.0 - 1.0
			var tall := (0.36 if i == 0 else 0.22) * h * sqrt(1.0 - u * u)
			ci.draw_rect(Rect2(c.x + (u - 1.0 / 24.0) * half, c.y - tall * 0.5, half / 12.0 + 0.6, tall), Color(0, 0, 1, 0.35 + 0.65 * (1.0 - u * u)))
		say(ci, d.items[i][1], face("head", 1), px, Vector2(360, top + h * 0.5 + px * 0.28), r, 0, 600)


func _extra(ci: Control) -> void:
	var y := info_y + (32.0 if d.note != "" else 0.0) + (44.0 if d.goal != "" else 0.0)
	if not d.stars.is_empty():
		for i in d.stars.size():
			var w := wide(d.stars[i][0], face("num"), 26)
			draw_star(ci, Vector2(360 + (i - 1) * 206 + 22 - w * 0.5 - 30, y + 36), 21.0, d.stars[i][1], Color("0a2a33"))
		y += 84.0
	for q in d.rules:
		preload("res://scripts/ui/crayon_glyphs.gd").draw(ci, q[0], Vector2(92, y + 29), 46.0, Color("ffe9b8"))
		y += 66.0


## Air that leaves the stones: rings of light, small ones wobble more.
func _bubbles(ci: Control) -> void:
	for b in bub:
		var a: float = clampf(b.t * 5.0, 0.0, 1.0) * clampf((b.p.y - surf - 6.0) / 40.0, 0.0, 1.0) * b.a
		ci.draw_arc(b.p, b.r, 0, TAU, 20, Color(0.80, 0.96, 0.90, 0.55 * a), maxf(1.2, b.r * 0.16), true)
		ci.draw_arc(b.p, b.r * 0.66, 3.5, 4.7, 8, Color(1, 1, 0.94, 0.95 * a), maxf(1.2, b.r * 0.22), true)


func ring(p: Vector2, k: float) -> void:
	if still:
		return
	rings.push_front({"p": p, "t": 0.0, "k": k})
	if rings.size() > 6:
		rings.pop_back()


func enter() -> void:
	go(put.bind(m, "level"), 1420.0 - cam.y, surf, 0.0, 0.95, Tween.TRANS_BACK, Tween.EASE_OUT)
	go(put.bind(m, "slosh"), 1.0, 0.0, 0.10, 1.7, Tween.TRANS_CUBIC, Tween.EASE_OUT)
	go(put.bind(m, "show_k"), 0.0, 1.0, 0.55, 0.95, Tween.TRANS_SINE, Tween.EASE_OUT)
	go(func(v: float) -> void: extra.modulate.a = v, 0.0, 1.0, 1.0, 0.4)
	if still:
		m.set_shader_parameter("slosh", 0.0)
		return
	for i in 4:
		var left := i % 2 == 0
		fish.append({"p": Vector2(-120.0 if left else 840.0, [560.0, 1120.0, 930.0, 700.0][i]), "a": 0.0 if left else PI, "len": [150.0, 190.0, 116.0, 96.0][i], "ph": i * 1.7,
			"v": [46.0, 38.0, 55.0, 62.0][i], "fear": 0.0, "wait": 0.5 + i * 0.55})
	for i in 34:
		var c := rng.randi_range(0, 5)
		bub.append({"p": Vector2(120 + c * 80 + rng.randf_range(4, 76), rng.randf_range(d.stack[c] + 10, 1200)), "t": -0.35 - rng.randf() * 0.8, "r": rng.randf_range(2.0, 8.5),
			"a": rng.randf_range(0.5, 1.0), "v": rng.randf_range(150, 330), "w": rng.randf() * TAU})


func tick(dt: float) -> void:
	for id in IDS:
		if heat[id] > 0.0 and (held == id or last == id):
			last = id
			m.set_shader_parameter("touch", Vector4(tops[id][0], tops[id][1], finger.x, heat[id]))
	if held == "" and last != "" and heat[last] <= 0.0:
		m.set_shader_parameter("touch", Vector4(0, 0, 0, 0))
		last = ""
	for r in rings:
		r.t += dt
	rings = rings.filter(func(r): return r.t < 2.6)
	var a := PackedVector4Array()
	for i in 6:
		a.append(Vector4(rings[i].p.x, rings[i].p.y, rings[i].t, rings[i].k) if i < rings.size() else Vector4(0, 0, 0, 0))
	m.set_shader_parameter("rings", a)
	for b in bub:
		b.t += dt
		if b.t > 0.0:
			b.p.y -= b.v * dt * (0.5 + 0.5 * minf(1.0, b.t * 2.0))
			b.p.x += sin(b.t * 7.0 + b.w) * 22.0 * dt
	bub = bub.filter(func(b): return b.p.y > surf - 10.0)
	_school(dt)
	if not still and not busy and rng.randf() < dt * 2.2 and t > 1.4:
		var c := rng.randi_range(0, 5)
		bub.append({"p": Vector2(120 + c * 80 + rng.randf_range(4, 76), d.stack[c] + 10.0), "t": 0.0, "r": rng.randf_range(1.6, 5.0), "a": 0.8, "v": rng.randf_range(90, 190), "w": rng.randf() * TAU})
	bubbles.queue_redraw()


## The fish wander in slow curves and dart from the finger.
func _school(dt: float) -> void:
	var pos := PackedVector4Array()
	var tails := Vector4()
	for i in fish.size():
		var f: Dictionary = fish[i]
		f.wait -= dt
		if f.wait <= 0.0:
			f.fear = maxf(0.0, f.fear - dt * 1.1)
			var sp: float = f.v * (1.0 + 7.0 * f.fear * f.fear)
			f.a += sin(t * 0.45 + i * 2.3) * 0.22 * dt + (0.0 - sin(f.a)) * 0.25 * dt * (1.0 if f.p.y > surf + 160.0 and f.p.y < 1230.0 else 0.0)
			if f.p.y < surf + 150.0:
				f.a += angle_difference(f.a, 0.35 if cos(f.a) > 0.0 else PI - 0.35) * dt * 1.4
			elif f.p.y > 1220.0:
				f.a += angle_difference(f.a, -0.35 if cos(f.a) > 0.0 else PI + 0.35) * dt * 1.4
			f.p += Vector2.from_angle(f.a) * sp * dt
			f.ph += dt * (3.4 + sp * 0.030)
			if f.p.x < -160.0 or f.p.x > 880.0:
				f.p.x = clampf(f.p.x, -160.0, 880.0)
				f.a = PI - f.a
				f.wait = 0.8 + 0.6 * i
		pos.append(Vector4(f.p.x, f.p.y, f.a, f.len))
		tails[i] = f.ph
	while pos.size() < 4:
		pos.append(Vector4(0, 0, 0, 0))
	m.set_shader_parameter("fish", pos)
	m.set_shader_parameter("swim", tails)


func touched(p: Vector2) -> void:
	for f in fish:
		var away: Vector2 = f.p - p
		if away.length() < 330.0:
			f.fear = 1.0
			f.a = away.angle()
	if p.y > surf:
		ring(p, 1.0)


func dragged(from: Vector2, to: Vector2) -> void:
	if to.y > surf and from.distance_to(to) > 14.0:
		ring(to, 0.45)


func leave(id: String) -> void:
	ring(finger, 1.6)
	if id != "resume":
		after(0.35, func(): chosen.emit(id))
		return
	go(func(v: float) -> void: extra.modulate.a = v, 1.0, 0.0, 0.0, 0.15)
	go(put.bind(m, "drain"), 0.0, 1.0, 0.0, 0.85, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	go(put.bind(m, "slosh"), 0.0, 0.8, 0.05, 0.5, Tween.TRANS_SINE)
	go(put.bind(m, "level"), surf, 1440.0 - cam.y, 0.06, 0.66, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(func(v: float) -> void: bubbles.modulate.a = v, 1.0, 0.0, 0.0, 0.25)
	after(0.86, func():
		chosen.emit(id)
		gone.emit()
		visible = false)
