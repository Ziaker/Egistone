extends "res://prototypes/pausa/kit.gd"
## Option 4, "Relógio de sol": the player moves the sun. The shadow of the peg points at what to do and the light of the board follows it.

signal light(angle: float, k: float)       # the game can turn its own sun with the dial

const SHADER := preload("res://prototypes/pausa/relogio.gdshader")
const LIGHT := preload("res://prototypes/pausa/luz.gdshader")
const R := 424.0
const ORDER := ["quit", "settings", "resume", "powers", "restart"]       # from the left
const AT := [-1.274, -0.7243, 0.0, 0.7243, 1.274]                        # middle of each sector
const EDGE := 1.5708

var m: ShaderMaterial
var lm: ShaderMaterial
var slab: ColorRect
var holder: Control                # slab, peg and stars go up together
var peg_box: Control
var extra: Control
var dust: Control
var specks: Array = []
var y0 := 700.0
var top := 0.0                     # the broken rim is deeper on a taller slab
var sz := Vector2(W, 560)
var peg := Vector2(360, 200)
var angle := -1.55
var vel := 0.0
var aim := 0.0
var free := false                  # the opening is over: the shadow follows the finger
var len := 1.0
var light_k := 0.0
var rng := RandomNumberGenerator.new()
var _on := 2
static var _stone := {}


static func _tex(n: String) -> Texture2D:
	if not _stone.has(n):
		var img := Image.load_from_file(ProjectSettings.globalize_path("res://prototypes/pausa/art/%s.png" % n))
		img.generate_mipmaps()
		_stone[n] = ImageTexture.create_from_image(img)
	return _stone[n]


func build() -> void:
	gate = 1.15
	rng.seed = 11
	var info: float = (30.0 if d.note != "" else 0.0) + (44.0 if d.goal != "" else 0.0) + (60.0 if not d.stars.is_empty() else 0.0) + 60.0 * d.rules.size()
	top = info * 0.06
	peg = Vector2(360, 156.0 + info + top)
	sz = Vector2(W, peg.y + R + 92.0)
	y0 = 1272.0 - sz.y - cam.y * 0.6         # tall phones: nearer to the thumb, and more of the well is seen
	lm = mat(LIGHT, {"night": 1.0 if d.night else 0.0})
	veil(lm)
	holder = Control.new()
	holder.size = sz
	holder.position = Vector2(0, 1400 - cam.y)
	holder.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(holder)
	var shadow := DrawBox.new(func(ci: Control) -> void:
		for i in 12:
			ci.draw_rect(Rect2(34 - i * 4, 30 - i * 4, W - 68 + i * 8, sz.y), Color(0.07, 0.02, 0.06, 0.055)), sz)
	holder.add_child(shadow)
	m = ShaderMaterial.new()
	m.shader = SHADER
	_mats.append(m)
	var acc: Color = Color("a85c75") if d.night else ACCENT.get(d.god, ACCENT.ra)      # lighter at night: the word on the wash is read
	for k in [["noise_tex", NOISE], ["stone_n", _tex("laje_nrm")], ["stone_c", _tex("laje_cor")], ["ink", page(_ink, sz)], ["box", sz], ["peg", peg], ["reach", R],
			["accent", acc], ["night", Color(0.74, 0.72, 1.0) if d.night else Color.WHITE], ["seen", -3.0], ["word_k", 0.0], ["angle", angle]]:
		m.set_shader_parameter(k[0], k[1])
	slab = ColorRect.new()
	slab.size = sz
	slab.material = m
	slab.mouse_filter = MOUSE_FILTER_IGNORE
	holder.add_child(slab)
	extra = DrawBox.new(_extra, sz)
	extra.modulate.a = 0.0
	holder.add_child(extra)
	peg_box = DrawBox.new(_peg, sz)
	holder.add_child(peg_box)
	dust = DrawBox.new(_draw_dust, Vector2(W, H))
	add_child(dust)
	for i in 5:
		pads[ORDER[i]] = Rect2(Vector2(-30, y0 - 30) + peg + Vector2(sin(AT[i]), cos(AT[i])) * 250.0, Vector2(60, 60))      # the real shape is in pad_at


func pad_at(p: Vector2) -> String:
	var q := p - Vector2(0, y0) - peg
	if q.y < -26.0 or q.length() > R + 90.0 or q.length() < 26.0:
		return ""
	return ORDER[_sector(clampf(atan2(q.x, q.y), -EDGE, EDGE))]


static func _sector(a: float) -> int:
	return 0 if a < -0.9774 else (1 if a < -0.4712 else (2 if a < 0.4712 else (3 if a < 0.9774 else 4)))


# ---------------- ink ----------------

func _ink(ci: Control) -> void:
	var k := Color(1, 0, 0)
	var o := Color(0, 1, 0)
	say(ci, d.title, face("head", 6), 64, Vector2(362, 114 + top), Color(0, 0, 1), 0, 500)
	var y := 126.0 + top
	if d.note != "":
		say(ci, d.note, face("num", 1), 24, Vector2(360, y + 24), o, 0, 520)
		y += 30.0
	if d.goal != "":
		say(ci, d.goal, face("head"), 32, Vector2(360, y + 32), Color(0, 0, 1), 0, 590)
		y += 44.0
	if not d.stars.is_empty():
		for i in d.stars.size():
			var w := wide(d.stars[i][0], face("num"), 26)
			say(ci, d.stars[i][0], face("num"), 26, Vector2(360 + (i - 1) * 196 + 20, y + 38), Color(0, 0, 1) if d.stars[i][1] else Color(0, 0, 0.5), 0, 130)
		y += 60.0
	for q in d.rules:
		preload("res://scripts/ui/crayon_glyphs.gd").draw(ci, q[0], Vector2(92, y + 28), 42.0, o)
		say(ci, q[1], face("head"), 28, Vector2(132, y + 24), Color(0, 0, 1), -1, 520)
		say(ci, q[2], face("body"), 18, Vector2(132, y + 47), Color(0, 0, 1), -1, 530)
		y += 60.0
	# the dial: line, arc, hours, and the dots of the half hours; the sides of the flake cut it
	const SIDE := 316.0
	ci.draw_line(peg + Vector2(-SIDE, 0), peg + Vector2(SIDE, 0), k, 3.6, true)
	var cut := acos(SIDE / R)
	ci.draw_arc(peg, R, cut, PI - cut, 90, k, 3.6, true)
	ci.draw_arc(peg, R - 12.0, acos(SIDE / (R - 12.0)), PI - acos(SIDE / (R - 12.0)), 90, o, 1.7, true)
	for a in [-0.9774, -0.4712, 0.4712, 0.9774]:
		var v := Vector2(sin(a), cos(a))
		ci.draw_line(peg + v * 30.0, peg + v * minf(R, SIDE / absf(v.x)), k, 2.8, true)
	# four parts in the hour of "Continue", two in the others: a long stroke on the hour, a short one between, a dot in the middle
	var cuts := [-0.9774, -0.7243, -0.4712, -0.2356, 0.0, 0.2356, 0.4712, 0.7243, 0.9774]
	for i in cuts.size():
		var v := Vector2(sin(cuts[i]), cos(cuts[i]))
		if absf(v.x) * R < SIDE:
			ci.draw_line(peg + v * (R - 12.0), peg + v * (R + (14.0 if i % 2 == 0 else 8.0)), k, 2.4, true)
		if i > 0:
			var c: float = (cuts[i] + cuts[i - 1]) * 0.5
			var v2 := Vector2(sin(c), cos(c))
			if absf(v2.x) * R < SIDE:
				ci.draw_circle(peg + v2 * (R - 26.0), 2.6, o, true, -1.0, true)
	_sector_words(ci, 2, Vector2(0, 186), 104.0, Vector2(0, 336), 74, 330.0)
	_sector_words(ci, 1, Vector2(-196, 180), 72.0, Vector2(-216, 262), 33, 168.0)
	_sector_words(ci, 3, Vector2(196, 180), 72.0, Vector2(216, 262), 33, 168.0)
	_sector_words(ci, 0, Vector2(-230, 35), 46.0, Vector2(-226, 92), 31, 136.0)
	_sector_words(ci, 4, Vector2(226, 35), 46.0, Vector2(214, 92), 31, 136.0)


func _sector_words(ci: Control, i: int, c: Vector2, s: float, w: Vector2, px: int, room: float) -> void:
	var id: String = ORDER[i]
	var it: Array = d.items[IDS.find(id)]
	var col := Color(0, 0, 1) if it[2] else Color(0, 0, 0.42)
	draw_sign(ci, id, peg + c, s, Color(0, 1, 0) if it[2] else col, 3.0)
	var f := face("head")
	if wide(it[1], f, px) <= room or not String(it[1]).contains(" "):
		say(ci, it[1], f, px, peg + w, col, 0, room)
		return
	var two := halves(it[1], f, px)                    # two even lines, as large as the others
	for j in 2:
		say(ci, two[j], f, px, peg + w + Vector2(0, (j - 0.12) * px * 0.86), col, 0, room)


func _extra(ci: Control) -> void:
	var y := 126.0 + top + (30.0 if d.note != "" else 0.0) + (44.0 if d.goal != "" else 0.0)
	for i in d.stars.size():
		var w := wide(d.stars[i][0], face("num"), 26)
		draw_star(ci, Vector2(360 + (i - 1) * 196 + 20 - w * 0.5 - 28, y + 29), 20.0, d.stars[i][1])


## A copper pin that comes out towards the player: its head stands a little above its foot.
func _peg(ci: Control) -> void:
	var out := Vector2(-sin(angle) * 4.0, -19.0)
	var sun := -Vector2(sin(angle), cos(angle))
	for i in 13:
		var u := i / 12.0
		ci.draw_circle(peg + out * u, lerpf(9.0, 12.0, u), Color("3b1b12").lerp(Color("8f4a26"), 0.25 + 0.4 * u), true, -1.0, true)
	ci.draw_circle(peg + out, 14.0, Color("54271a"), true, -1.0, true)
	ci.draw_circle(peg + out, 12.4, Color("c57a3f"), true, -1.0, true)
	ci.draw_circle(peg + out + sun * 3.0, 8.2, Color("eaa968"), true, -1.0, true)
	ci.draw_circle(peg + out + sun * 5.6, 3.2, Color("fff0cf"), true, -1.0, true)


# ---------------- sand ----------------

func _pour(n: int, power := 1.0) -> void:
	if still:
		return
	for i in n:
		var x := rng.randf_range(28, 692)
		specks.append({"p": Vector2(x, holder.position.y + rng.randf_range(8, 60)), "v": Vector2(rng.randfn(0, 26), rng.randf_range(-60, 90)) * power, "t": 0.0, "l": rng.randf_range(0.6, 1.3),
			"s": rng.randf_range(1.2, 3.4), "c": [Color("f3a77c"), Color("e08457"), Color("ffcfa3")][rng.randi() % 3]})


func _draw_dust(ci: Control) -> void:
	var nt := Color(0.55, 0.50, 0.95) if d.night else Color.WHITE
	for q in specks:
		ci.draw_line(q.p, q.p - q.v * 0.014, Color(q.c * nt, clampf((q.l - q.t) * 3.0, 0.0, 1.0)), q.s * 1.4, true)


# ---------------- show ----------------

func _place(v: float) -> void:
	holder.position.y = v


func enter() -> void:
	go(_place, 1330.0 - cam.y, y0, 0.0, 0.78, Tween.TRANS_BACK, Tween.EASE_OUT)
	go(func(v: float) -> void: light_k = v, 0.0, 1.0, 0.0, 0.5, Tween.TRANS_SINE)
	go(func(v: float) -> void: angle = v, -1.60, 0.0, 0.42, 1.05, Tween.TRANS_CUBIC, Tween.EASE_IN_OUT)
	go(func(v: float) -> void: m.set_shader_parameter("seen", v), -1.7, 3.0, 0.42, 1.28, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	go(put.bind(m, "word_k"), 0.0, 1.0, 0.70, 0.45, Tween.TRANS_SINE)
	go(func(v: float) -> void: extra.modulate.a = v, 0.0, 1.0, 1.0, 0.3)
	after(1.2, func(): free = true)


func tick(dt: float) -> void:
	if t < 0.8 and not busy and not still:
		_pour(9)
	if free and not busy:
		var want := aim
		if held == "":
			want = 0.050 * sin(t * 0.62) if not still else 0.0
		vel += (want - angle) * 190.0 * dt
		vel *= exp(-17.0 * dt)
		angle = clampf(angle + vel * dt, -1.62, 1.62)
	m.set_shader_parameter("angle", angle)
	m.set_shader_parameter("len", len)
	var h := PackedFloat32Array()
	for i in 5:
		h.append(heat[ORDER[i]])
	m.set_shader_parameter("heat", h)
	lm.set_shader_parameter("angle", angle)
	lm.set_shader_parameter("k", light_k)
	light.emit(angle, light_k)
	peg_box.queue_redraw()
	for q in specks:
		q.t += dt
		q.v.y += 900.0 * dt
		q.p += q.v * dt
	specks = specks.filter(func(q): return q.t < q.l and q.p.y < 1300.0 - cam.y)
	dust.queue_redraw()


func _point(p: Vector2) -> void:
	var q := p - Vector2(0, y0) - peg
	aim = clampf(atan2(q.x, maxf(q.y, 0.0)), -EDGE, EDGE)
	var s := _sector(aim)
	if s != _on:
		_on = s
		Settings.haptic(8, 0.25)


func touched(p: Vector2) -> void:
	if held != "":
		_point(p)


func dragged(_from: Vector2, to: Vector2) -> void:
	held = pad_at(to)                      # the finger may slide from hour to hour before it lets go
	if held != "":
		_point(to)


func take(id: String) -> void:
	if still:
		super.take(id)
		return
	busy = true
	land()
	var to: float = AT[ORDER.find(id)]
	go(func(v: float) -> void: angle = v, angle, to, 0.0, 0.14, Tween.TRANS_BACK, Tween.EASE_OUT)
	leave(id)


func leave(id: String) -> void:
	heat[id] = 1.0
	held = id
	if id != "resume":
		after(0.35, func(): chosen.emit(id))
		return
	go(func(v: float) -> void: len = v, 1.0, 0.0, 0.10, 0.26, Tween.TRANS_CUBIC, Tween.EASE_IN)
	go(func(v: float) -> void: extra.modulate.a = v, 1.0, 0.0, 0.0, 0.2)
	go(func(v: float) -> void: light_k = v, 1.0, 0.0, 0.24, 0.42, Tween.TRANS_SINE)
	go(_place, y0, 1340.0 - cam.y, 0.28, 0.40, Tween.TRANS_BACK, Tween.EASE_IN)
	after(0.34, func(): _pour(60))
	after(0.72, func():
		chosen.emit(id)
		gone.emit()
		visible = false)
