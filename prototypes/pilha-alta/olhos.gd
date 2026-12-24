extends Node
## Option 2, the eyes. The gods sleep inside heads of stone (GDD, section 1): the two pillars become the face of one of them. The eyes are those
## painted on the coffin of Khnumnakht (MET 15.2.2), put there so that the dead could look out. They open as the tower grows, look at the highest
## stone, and at the brim they weep sand along the falcon marks.

const Mount := preload("res://prototypes/pilha-alta/mount.gd")
const Grains := preload("res://prototypes/pilha-alta/graos.gd")
const SAND := Color("f0c27c")
const K := 0.47                          # px of the screen for each px of the picture (half the photograph)
const UP := 50.0                         # the brow starts this far above the brim
const TEX := Vector2(434, 388)
const SIDES := {
	"e": {"x0": 0.0, "w": 116.0, "beak": 428.0, "at": 117.0, "rest": Vector2(282.0, 136.0), "corner": Vector2(136.0, 375.0), "inner": 1.0, "bar": 291.0, "fall": 110.0, "life": 1.3},
	"d": {"x0": 604.0, "w": 116.0, "beak": 15.0, "at": -1.0, "rest": Vector2(157.0, 139.0), "corner": Vector2(69.0, 298.0), "inner": -1.0, "bar": 146.0, "fall": 58.0, "life": 0.28},     # it stops above the arrow that pushes the tower
}

var game
var eyes := {}
var sand: Node2D
var t := 0.0
var clock := 0.0
var open := 0.0
var speed := 0.0
var drawn := 0.0
var marks := 0.0
var fire := 0.0
var tears := 0.0
var pupil := 0.42
var brow := Vector2.ZERO
var gaze := {"e": Vector2.ZERO, "d": Vector2.ZERO}
var look := Vector2(360, 300)
var blink := -1.0
var next_blink := 2.6
var jump := 0.0
var off := Vector2.ZERO
var old_step := 0
var rng := RandomNumberGenerator.new()


func setup(_back: CanvasLayer, front: CanvasLayer, g) -> void:
	game = g
	rng.seed = 5
	var grain: Texture2D = load("res://assets/art/vfx/vfx_erosion.png")
	var iris := Mount.art("olho_iris.png")
	for id in SIDES:
		var s: Dictionary = SIDES[id]
		var r := ColorRect.new()
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.size = Vector2(s.w, 290.0)
		var m := ShaderMaterial.new()
		m.shader = load("res://prototypes/pilha-alta/olhos.gdshader")
		var raw := FileAccess.get_file_as_bytes("res://prototypes/pilha-alta/art/olho_%s_curvas.bin" % id)
		m.set_shader_parameter("curves", ImageTexture.create_from_image(Image.create_from_data(raw.size() / 16, 1, false, Image.FORMAT_RGBAF, raw)))
		for q in [["paint_t", "tinta"], ["brow_t", "testa"], ["kohl_t", "kohl"], ["white_t", "branco"]]:
			m.set_shader_parameter(q[0], Mount.art("olho_%s_%s.png" % [id, q[1]]))
		m.set_shader_parameter("iris_t", iris)
		m.set_shader_parameter("grain", grain)
		m.set_shader_parameter("box", r.size)
		m.set_shader_parameter("org", Vector2(s.at - s.beak * K, 0.0))
		m.set_shader_parameter("k", K)
		m.set_shader_parameter("tex", TEX)
		m.set_shader_parameter("rest", s.rest)
		m.set_shader_parameter("corner", s.corner)
		m.set_shader_parameter("inner", s.inner)
		m.set_shader_parameter("bar_x", s.at + (s.bar - s.beak) * K)
		m.set_shader_parameter("fall_len", s.fall)
		r.material = m
		r.visible = false
		front.add_child(r)
		eyes[id] = r
	sand = Grains.new()
	front.add_child(sand)


func tick(dt: float, s) -> void:
	var step: int = 0 if s.lost else s.step
	var calm: bool = s.still
	if not calm:
		t += dt
	clock += dt
	# the lids are stone: they start with a grind and arrive slowly; in fright they jump
	var want: float = [0.0, 0.46, 1.0, 1.32][step]
	if step > old_step:
		_dust(step, s)
	if step != old_step and step == 3:
		speed += 5.0
	old_step = step
	var stiff := 46.0 if step >= 2 else (18.0 if step == 1 else 30.0)
	for i in 3:
		speed += ((want - open) * stiff - speed * (9.0 if step != 1 else 7.4)) * dt / 3.0
		open += speed * dt / 3.0
	var rub := 0.0 if calm else sin(t * 47.0) * 0.012 * clampf(absf(speed) * 1.6, 0.0, 1.0)
	drawn = move_toward(drawn, 1.0 if step > 0 or open > 0.10 else 0.0, dt * (2.6 if step > 0 else 2.0))
	marks = move_toward(marks, 1.0 if step >= 2 else 0.0, dt * (1.5 if step >= 2 else 1.9))
	fire = move_toward(fire, 1.0 if step == 3 else 0.0, dt * 2.6)
	tears = move_toward(tears, 1.0 if step == 3 else 0.0, dt * (1.5 if step == 3 else 2.4))
	pupil = lerpf(pupil, [0.46, 0.44, 0.34, 0.13][step], 1.0 - exp(-dt * 9.0))
	brow = brow.lerp([Vector2(-3, -2), Vector2(-3, -2), Vector2(2, 1), Vector2(11, 2)][step], 1.0 - exp(-dt * 8.0))
	# the look: the highest stone, with small jumps of a living eye
	jump -= dt
	if jump <= 0.0:
		jump = rng.randf_range(0.25, 0.7) if step == 3 else rng.randf_range(0.7, 1.9)
		off = Vector2(rng.randf_range(-34, 34), rng.randf_range(-26, 26)) * (1.0 if step < 3 else 0.6)
		if step == 1 and rng.randf() < 0.3:
			off += Vector2(rng.randf_range(-150, 150), 120)
	look = s.focus + (Vector2.ZERO if calm else off)
	if blink >= 0.0:
		blink += dt / 0.30
		if blink >= 1.0:
			blink = -1.0
	else:
		next_blink -= dt
		if next_blink <= 0.0 and step > 0 and not calm:
			blink = 0.0
			next_blink = rng.randf_range(2.2, 4.6) if step < 3 else rng.randf_range(1.4, 2.6)
	var shut := 0.0 if blink < 0.0 else smoothstep(0.0, 0.36, blink) * (1.0 - smoothstep(0.46, 1.0, blink))
	var djed: bool = game._pillar_style() == "djed"                   # it only starts lower, and its top is narrow: the brow rests on the first ring
	var top: float = s.brim - UP + (62.0 if djed else 0.0)
	var tint := Color(1, 1, 1).lerp(Color(0.62, 0.60, 0.86), s.night)
	for id in eyes:
		var d: Dictionary = SIDES[id]
		var r: ColorRect = eyes[id]
		r.visible = drawn > 0.001 or open > 0.02
		if not r.visible:
			continue
		r.position = Vector2(d.x0, top)
		var c := Vector2(d.x0 + d.at + (d.rest.x - d.beak) * K, top + d.rest.y * K)
		var to: Vector2 = look - c
		var g := Vector2(clampf(to.x / 260.0, -1.0, 1.0) * 15.0, clampf(to.y / 200.0, -0.8, 1.0) * 7.0)
		gaze[id] = (gaze[id] as Vector2).lerp(g, 1.0 - exp(-dt * 26.0))
		var shake := Vector2.ZERO if calm or step < 3 else Vector2(sin(t * 61.0), cos(t * 53.0)) * 0.7
		var m: ShaderMaterial = r.material
		m.set_shader_parameter("open", maxf(0.0, (open + rub) * (1.0 - shut * 0.96)))
		m.set_shader_parameter("drawn", drawn)
		m.set_shader_parameter("marks", marks)
		m.set_shader_parameter("brow", brow + (Vector2(-15, 0) if djed else Vector2.ZERO) + (Vector2.ZERO if calm else Vector2(sin(t * 3.1), 0.0) * fire * 1.4))
		m.set_shader_parameter("gaze", (gaze[id] as Vector2) + shake)
		m.set_shader_parameter("pupil", pupil)
		m.set_shader_parameter("fire", fire * lerpf(0.55, 1.0, s.flash))
		m.set_shader_parameter("shine", s.night * 0.8)
		m.set_shader_parameter("tears", tears)
		var short: bool = djed and id == "d"                          # lower eye: the arrow is right under the mark
		m.set_shader_parameter("fall_len", 17.0 if short else d.fall)
		m.set_shader_parameter("worn", 1.0 if djed else 0.0)
		m.set_shader_parameter("wave", 0.0 if calm else fire)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("tint", tint)
		if tears > 0.85 and not short and not calm and s.ambient:
			var x: float = d.x0 + d.at + (d.bar - d.beak) * K
			for i in 3:
				if rng.randf() < dt * 30.0:
					sand.puff(1, Rect2(x - 9.0, top + 376.0 * K, 18.0, 30.0), Vector2(0, 90), Vector2(12, 40), d.life, 2.4, SAND * Color(1, 1, 1).lerp(tint, 0.45))
	sand.tick(dt)


## The stone cracks open: dust from the lids of both eyes.
func _dust(step: int, s) -> void:
	if s.still or not s.ambient:
		return
	for id in SIDES:
		var d: Dictionary = SIDES[id]
		var x: float = d.x0 + d.at + (d.rest.x - d.beak) * K
		sand.puff([0, 16, 12, 20][step], Rect2(x - 46.0, s.brim + 14.0, 92.0, 6.0), Vector2(0, 26), Vector2(22, 24), 0.85, 2.8, SAND * Color(1, 1, 1).lerp(Color(0.62, 0.60, 0.86), s.night * 0.45))
