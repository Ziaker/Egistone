extends Node
## Option 3, the simoom. "The rising stack is the sand advancing over the temple" (GDD, section 1): as the tower grows, the storm of David
## Roberts's "Approach of the Simoon" (1849) comes from the horizon. First behind the hills, then over the pyramids, then into the temple.

const Mount := preload("res://prototypes/pilha-alta/mount.gd")
const Grains := preload("res://prototypes/pilha-alta/graos.gd")
const SAND := Color("f2c88a")


## A crowd of rolling balls of dust, oldest behind.
class Dust extends MultiMeshInstance2D:
	const N_AGE := 0
	var list: Array = []               # [age, life, x, y, r, seed, roll, spin, shade, worn]
	var left := 60.0                   # where the first ones are born
	var mat: ShaderMaterial

	func start(n: int, ball: Texture2D, grain: Texture2D, ridge: Texture2D) -> void:
		var q := QuadMesh.new()
		q.size = Vector2(2, 2)
		multimesh = MultiMesh.new()
		multimesh.transform_format = MultiMesh.TRANSFORM_2D
		multimesh.use_custom_data = true
		multimesh.mesh = q
		multimesh.instance_count = n
		multimesh.visible_instance_count = 0
		mat = ShaderMaterial.new()
		mat.shader = load("res://prototypes/pilha-alta/simum_poeira.gdshader")
		mat.set_shader_parameter("ball", ball)
		mat.set_shader_parameter("grain", grain)
		mat.set_shader_parameter("ridge", ridge)
		material = mat

	func show_all() -> void:
		list.sort_custom(func(a, b): return a[0] > b[0])
		var i := 0
		for p in list:
			if p[9] >= 1.0 or p[4] < 1.0:
				continue
			multimesh.set_instance_transform_2d(i, Transform2D(0.0, Vector2.ONE * p[4], 0.0, Vector2(p[2], p[3])))
			multimesh.set_instance_custom_data(i, Color(p[6], p[5], p[8], p[9]))
			i += 1
		multimesh.visible_instance_count = i


# one value for each step: calm, third row, second row, brim
const TOP := [372.0, 256.0, 172.0, 20.0]
const BASE := [392.0, 384.0, 424.0, 760.0]
const SIZE := [15.0, 27.0, 46.0, 80.0]
const LIFE := [3.2, 3.6, 4.4, 5.2]
const DRIFT := [6.0, 12.0, 26.0, 44.0]
# the second wall, between a 3D map and the stones: it only comes with the second row
const NEAR_TOP := [470.0, 440.0, 236.0, 20.0]
const NEAR_BASE := [500.0, 500.0, 520.0, 760.0]
const VEIL := [0.0, 0.42, 0.61, 1.0]          # how much of the 3D map the dust in the air hides

var game
var mid: SubViewport                       # between a 3D map and the stones, if the map needs it
var veil: ColorRect
var close: Dust
var wall: Dust
var pillars: Dust
var air: ColorRect
var shade: ColorRect
var lines: ColorRect
var sand: Node2D
var air_mat: ShaderMaterial
var t := 0.0
var lv := 0.0                          # how near the storm is, 0..3, in small steps
var over := 0.0
var gone := 1.0                        # the wind carries it away
var gust := 0.0
var front_k := 0.0
var born := 0
var rng := RandomNumberGenerator.new()


func setup(back: CanvasLayer, front: CanvasLayer, g) -> void:
	game = g
	rng.seed = 8
	var ball := Mount.art("simum_bolha.png")
	var grain := Mount.art("simum_grao.png")
	var raw := FileAccess.get_file_as_bytes("res://prototypes/pilha-alta/art/nilo_linha.bin")
	var ridge := ImageTexture.create_from_image(Image.create_from_data(raw.size() / 8, 1, false, Image.FORMAT_RGF, raw))
	air = ColorRect.new()
	air.mouse_filter = Control.MOUSE_FILTER_IGNORE
	air_mat = ShaderMaterial.new()
	air_mat.shader = load("res://prototypes/pilha-alta/simum_ceu.gdshader")
	air_mat.set_shader_parameter("litho", Mount.art("simum_ceu.png"))
	air_mat.set_shader_parameter("grain", grain)
	air_mat.set_shader_parameter("ridge", ridge)
	air.material = air_mat
	back.add_child(air)
	wall = Dust.new()
	back.add_child(wall)
	wall.start(104, ball, grain, ridge)
	for i in 104:
		wall.list.append(_new(wall, rng.randf()))
	lines = ColorRect.new()
	lines.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lines.material = ShaderMaterial.new()
	lines.material.shader = load("res://prototypes/pilha-alta/simum_vento.gdshader")
	lines.material.set_shader_parameter("grain", grain)
	if mid != null:
		veil = ColorRect.new()
		veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
		veil.material = ShaderMaterial.new()
		veil.material.shader = load("res://prototypes/pilha-alta/simum_veu.gdshader")
		veil.material.set_shader_parameter("litho", Mount.art("simum_ceu.png"))
		veil.material.set_shader_parameter("grain", grain)
		mid.add_child(veil)
		close = Dust.new()
		mid.add_child(close)
		close.left = -30.0
		close.start(118, ball, grain, ridge)
		close.mat.set_shader_parameter("over", 3.0)
		for i in 118:
			close.list.append(_new(close, rng.randf()))
	(back if mid == null else mid).add_child(lines)
	# the light of the storm on the pillars, and the dust that rolls over their tops
	shade = ColorRect.new()
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load("res://prototypes/pilha-alta/simum_luz.gdshader")
	m.set_shader_parameter("grain", grain)
	shade.material = m
	front.add_child(shade)
	pillars = Dust.new()
	front.add_child(pillars)
	pillars.start(64, ball, grain, ridge)
	pillars.mat.set_shader_parameter("over", 3.0)
	for i in 64:
		pillars.list.append([rng.randf(), rng.randf_range(2.6, 4.2), 0.0, 0.0, 0.0, rng.randf(), rng.randf() * TAU, 0.0, 0.0, 1.0, i % 2, rng.randf(), rng.randf_range(0.75, 1.25)])
	sand = Grains.new()
	sand.pull = Vector2(420, 20)
	sand.cap = 110
	front.add_child(sand)


func _of(a: Array) -> float:
	var i := clampi(int(lv), 0, 2)
	return lerpf(a[i], a[i + 1], lv - i)


func _new(w: Dust, age: float) -> Array:
	var r := rng.randf_range(0.76, 1.28)
	born += 1                                # spread evenly from side to side, and to the left of where they will be seen: the wind carries them
	var x := lerpf(w.left, 660.0, fposmod(born * 0.61803, 1.0)) - _of(DRIFT) * _of(LIFE) * 0.55
	return [age, _of(LIFE) * rng.randf_range(0.8, 1.25), x, 0.0, 0.0, rng.randf(), rng.randf() * TAU, rng.randf_range(0.8, 1.7), 0.0, 0.0, r, rng.randf_range(-1, 1)]


func tick(dt: float, s) -> void:
	var step: int = 0 if s.lost else s.step
	var calm: bool = s.still
	var run := 0.0 if calm else dt
	t += run
	var was := lv
	# it comes at a walk and leaves in one gust
	lv = lerpf(lv, float(step), 1.0 - exp(-dt * (2.1 if step > lv else 2.6)))
	if absf(lv - step) < 0.004:
		lv = float(step)
	gust = lerpf(gust, 1.0 if step < lv - 0.05 else 0.0, 1.0 - exp(-dt * 4.0))
	gone = move_toward(gone, 1.0 if step == 0 else 0.0, dt * (0.85 if step == 0 else 2.2))
	over = move_toward(over, clampf(lv, 1.0, 2.0) * 2.0 - 2.0, dt * 1.6)
	var desert: bool = game._map_style() == "deserto"
	var grow := exp((log(_of(SIZE)) - log(lerpf(SIZE[clampi(int(was), 0, 2)], SIZE[clampi(int(was), 0, 2) + 1], was - clampi(int(was), 0, 2)))))
	# where the painting lies (game_3d.gd: keeps its proportion and covers its box)
	var k: float = maxf(game.nile_bg.size.x / 941.0, game.nile_bg.size.y / 1672.0)
	var size := Vector2(941, 1672) * k
	var paint := Vector4((game.nile_bg.size.x - size.x) * 0.5, (game.nile_bg.size.y - size.y) * 0.5, size.x, size.y)
	var sun := Vector2(paint.x + 0.4985 * size.x, paint.y + 0.1453 * size.y)
	var low := paint.y + 0.302 * size.y - 386.0             # on taller phones the horizon is lower
	var top := _of(TOP) + low
	var base := _of(BASE) + low
	var tint := Color(1, 1, 1).lerp(Color(0.40, 0.36, 0.62), s.night)
	air.visible = gone < 1.0
	wall.visible = air.visible
	lines.visible = air.visible and not calm
	if air.visible:
		air.size = Vector2(720, s.vis.y)
		var show := clampf(lv, 0.0, 1.0)
		for q in [["box", air.size], ["paint", paint], ["over", over if desert else 3.0], ["sky", [0.0, 0.55, 0.92, 1.0][int(lv)] if lv == int(lv) else lerpf([0.0, 0.55, 0.92, 1.0][int(lv)], [0.0, 0.55, 0.92, 1.0][int(lv) + 1], lv - int(lv))],
				["body", show * clampf(1.0 - gone * 2.4, 0.0, 1.0)], ["top", top], ["base", base], ["river", clampf(lv - 1.0, 0.0, 1.0) * 0.8 + show * 0.12 if desert else 0.0], ["near", clampf(lv - 2.0, 0.0, 1.0)],
				["clear", gone], ["t", t], ["sun", sun], ["sun_r", 0.1015 * size.x], ["tint", tint]]:
			air_mat.set_shader_parameter(q[0], q[1])
		_roll(wall, run, grow, top, base, smoothstep(0.0, 0.7, lv), step)
		wall.show_all()
		for q in [["paint", paint], ["over", over if desert else 3.0], ["sun", sun], ["tint", tint], ["haze", 0.20 * (1.0 - clampf(lv - 1.0, 0.0, 1.0))], ["near", clampf(lv - 1.7, 0.0, 1.3) / 1.3]]:
			wall.mat.set_shader_parameter(q[0], q[1])
		if mid != null:
			_close_in(run, grow, low, step, tint, sun)
		lines.size = air.size
		for q in [["box", air.size], ["from", top - 40.0], ["to", base + 40.0], ["wind", clampf(lv - 1.3, 0.0, 1.0) * (1.0 - gone)], ["t", t], ["tint", tint]]:
			lines.material.set_shader_parameter(q[0], q[1])
	# over the pillars
	front_k = lerpf(front_k, clampf(lv - 1.35, 0.0, 1.65) / 1.65, 1.0 - exp(-dt * 3.0))
	pillars.visible = front_k > 0.01
	shade.visible = lv > 0.02
	shade.size = Vector2(720, s.brim + 260.0)
	shade.material.set_shader_parameter("box", shade.size)
	shade.material.set_shader_parameter("amount", clampf(lv / 3.0, 0.0, 1.0) * lerpf(1.0, 0.6, s.night))
	shade.material.set_shader_parameter("brim", s.brim)
	shade.material.set_shader_parameter("tops", Vector2(s.tops[0], s.tops[5]) - Vector2(2, 2))
	if pillars.visible:
		for p in pillars.list:
			p[0] += run / p[1] * (1.0 + gust)
			if p[0] >= 1.0:
				p[0] = 0.0
				p[5] = rng.randf()
				p[6] = rng.randf() * TAU
				p[11] = rng.randf()
			var a: float = p[0]
			var left: bool = p[10] == 0
			var deep: float = p[11]                   # 0 at the top of the pillar, 1 lower, where only the outer edge is reached
			var x := lerpf(-46.0, lerpf(104.0, 30.0, deep * deep), 1.0 - pow(1.0 - a, 1.6))
			x -= (1.0 - front_k) * 96.0
			p[2] = x if left else 720.0 - x
			p[2] += gust * 160.0 * a
			p[3] = s.brim - 104.0 + deep * 170.0 + a * a * 34.0
			p[4] = lerpf(46.0, 34.0, deep) * p[12] * 1.30 * lerpf(0.7, 1.0, front_k) * (0.55 + 0.45 * smoothstep(0.0, 0.5, a))
			p[6] += 1.2 * run
			p[8] = lerpf(0.06, -0.20, deep)
			p[9] = maxf(smoothstep(0.70, 1.0, a), gone)
		pillars.show_all()
		pillars.mat.set_shader_parameter("near", clampf(lv - 1.7, 0.0, 1.3) / 1.3)
		pillars.mat.set_shader_parameter("sun", sun)
		pillars.mat.set_shader_parameter("tint", tint)
		pillars.mat.set_shader_parameter("well", Vector4(116.0, 604.0, s.brim - 4.0, 0.0))
	if step >= 2 and not calm and s.ambient and run > 0.0:
		var n := 0.6 if step == 3 else 0.2
		while n > 0.0:
			if rng.randf() < n:
				sand.puff(1, Rect2(-20, s.brim - 110.0, 10, 100.0), Vector2(680, -10), Vector2(190, 20), 1.0, 1.5, Color("d99a63") * tint)
			n -= 1.0
	sand.tick(run)


## The balls of one wall: they are born at its foot, roll up its face and wear out at the top.
func _roll(w: Dust, run: float, grow: float, top: float, base: float, seen: float, step: int) -> void:
	for p in w.list:
		p[0] += run / p[1] * (1.0 + gust * 0.8)
		if p[0] >= 1.0:
			var n := _new(w, 0.0)
			for i in n.size():
				p[i] = n[i]
		var a: float = p[0]
		var rise := 1.0 - pow(1.0 - a, 1.35)
		p[2] += (_of(DRIFT) + gust * 460.0) * run
		if grow != 1.0:
			p[2] = 360.0 + (p[2] - 360.0) * lerpf(1.0, grow, 0.5)
		if p[2] > 800.0 and step > 0:             # the wind brings the next ones from the other side
			p[2] -= 880.0
		p[3] = lerpf(base, top + _of(SIZE) * 0.55 + p[11] * _of(SIZE) * 0.6 + sin(p[2] * 0.011 + t * 0.12) * _of(SIZE) * 0.5, rise)
		p[4] = _of(SIZE) * p[10] * 1.30 * (0.52 + 0.48 * smoothstep(0.0, 0.34, a)) * seen
		p[6] += p[7] * run * (1.0 - 0.5 * a)
		p[8] = lerpf(-0.30, 0.04, smoothstep(0.05, 0.95, rise)) - clampf(lv - 1.0, 0.0, 2.0) * lerpf(0.12, -0.02, rise)
		var blown := smoothstep(-0.1, 0.35, gone * 1.35 - p[2] / 720.0)
		p[9] = maxf(maxf(smoothstep(0.90, 1.0, a), 1.0 - smoothstep(0.02, 0.22, a)) * 0.95, blown)     # it gathers out of loose dust and crumbles again at the top


## In front of the buildings of a 3D map: dust in the air first, then a second wall that swallows them.
func _close_in(run: float, grow: float, low: float, step: int, tint: Color, sun: Vector2) -> void:
	veil.visible = air.visible
	veil.size = air.size
	for q in [["box", veil.size], ["amount", _of(VEIL)], ["near", clampf(lv - 1.0, 0.0, 2.0) * 0.5], ["clear", gone], ["t", t], ["tint", tint]]:
		veil.material.set_shader_parameter(q[0], q[1])
	close.visible = air.visible and lv > 1.05
	_roll(close, run, grow, _of(NEAR_TOP) + low, _of(NEAR_BASE) + low, smoothstep(1.05, 1.9, lv), step)
	close.show_all()
	for q in [["sun", sun], ["tint", tint], ["near", clampf(lv - 1.7, 0.0, 1.3) / 1.3]]:
		close.mat.set_shader_parameter(q[0], q[1])
