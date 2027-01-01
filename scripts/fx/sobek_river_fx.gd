extends Node3D
## Correnteza, "Os Seixos" with the ball of water (creator, 2026-12-30): Sobek throws a ball of clear water in front of the board to one end of the
## row; it bursts into a river that wears the stones into pebbles, rolls them to their new places and goes down. Film:
## docs/art-previews/correnteza-bola-2026-12-30. F is the picture of that film (60 a second): the ball leaves at 19 and lands at 38, which is
## when the rule shuffles the row (0.32 s), and the stones are square and still again at 65, when the rule lets them go (0.45 s).

signal said(part: String)

const RIVER := preload("res://scripts/fx/sobek_river.gdshader")
const BORN := 18.8
const FLY := 23.5
const HIT := 38.0
const DONE := 65.0
const END := 99.0
const Z_BACK := -0.20
const Z_BALL := 3.2
const SIZE := Vector2(6.5, 1.3)
# start, end and the two middle points of the way of each stone, and how high it jumps (the table of the film)
const WAY := [[43.1, 58.5, 0.34, 0.23, 0.66, 0.84, 0.0], [44.6, 59.9, 0.32, 0.24, 0.56, 0.69, 0.0], [43.5, 57.0, 0.34, 0.19, 0.56, 0.81, 0.26],
	[46.9, 61.5, 0.42, 0.37, 0.55, 0.61, 0.26], [47.9, 58.9, 0.30, 0.29, 0.67, 0.82, 0.0], [47.0, 60.6, 0.38, 0.35, 0.56, 0.72, 0.26]]

var fx
var game
var _on := false
var _f := 0.0
var _landed := false
var _cu := 1.0                          # 1 = the river runs to the right
var _row := 0
var _rows_in := 0
var _stones := {}                       # uid -> {from, to, i, way, lane, x, y, r, tt}
var _ball: MeshInstance3D
var _tongues: MeshInstance3D
var _jets: Array = []
var _path: Curve2D
var _len := 1.0
var _quads: Array[MeshInstance3D] = []
var _told := {}
var _next_trail := 0.0
var _dusted := {}


func ready_up() -> void:
	for front in 2:
		var n := MeshInstance3D.new()
		n.mesh = QuadMesh.new()
		n.mesh.size = Vector2.ONE
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = RIVER
		m.render_priority = 4 if front == 1 else 1
		m.set_shader_parameter("noise_tex", game.STONE_NOISE)
		m.set_shader_parameter("front", front)
		m.set_shader_parameter("size", SIZE)
		n.material_override = m
		n.visible = false
		add_child(n)
		_quads.append(n)


func wire(b) -> void:
	b.sobek.riptide_thrown.connect(_on_thrown)
	b.sobek.riptide_started.connect(_on_started)


func looks() -> Array:
	return ["riptide"] if _on else []


## The stones of the row roll: the sound of a swap of the player is not theirs.
func rolls(uid: int) -> bool:
	return _on and _stones.has(uid)


func let_go() -> void:
	_on = false
	_stones.clear()
	for l in [_ball, _tongues]:
		fx.free_liquid(l)
	_ball = null
	_tongues = null
	for q in _quads:
		q.visible = false


func _say(part: String) -> void:
	if not _told.has(part):
		_told[part] = true
		said.emit(part)


func _y() -> float:
	return fx.board_pos(Vector2i(0, maxi(0, _row - (game.board.rows_in - _rows_in)))).y


func _begin(row: int) -> void:
	let_go()
	_on = true
	_landed = false
	_told.clear()
	_dusted.clear()
	_row = row
	_rows_in = game.board.rows_in
	_cu = 1.0 if randf() < 0.5 else -1.0
	_next_trail = FLY + 2.5


func _on_thrown(row: int) -> void:
	_begin(row)
	_f = BORN
	_ball = fx.liquid(Z_BALL, 7)
	_water(_ball, 0.66, 0.56)
	var a := Vector2(fx.over(fx.portrait(), game.Z_PIECE).x, fx.over(fx.portrait(), game.Z_PIECE).y)
	for n in 9:                                       # drops that gather into the ball
		var an := n * 2.4
		var far := randf_range(0.75, 1.15)
		_spray(a + Vector2(cos(an), sin(an)) * far, -Vector2(cos(an), sin(an)) * far * 13.0, randf_range(0.06, 0.10), 0.075, 0.0, randf() * 0.03)
	_say("joga")


func _water(l: MeshInstance3D, deep: float, body: float) -> void:
	var m: ShaderMaterial = l.material_override
	m.set_shader_parameter("round_to", deep)
	m.set_shader_parameter("body", body)
	m.set_shader_parameter("torn", 0.15)
	m.set_shader_parameter("melt", 0.12)
	m.set_shader_parameter("foam", 1.0)


func _spray(at: Vector2, v: Vector2, size: float, life: float, g := 9.0, wait := 0.0) -> void:
	var k: float = fx.nearer(Z_BALL)
	fx.drop(fx.DROP, fx.over(Vector3(at.x, at.y, game.Z_PIECE), Z_BALL), Vector3(v.x, v.y, 0) * k, size * k, life, {"g": g, "wait": wait})


func _on_started(row: int, moves: Array) -> void:
	if not _on:                                       # a run taken up again in the middle of the flight
		_begin(row)
	_row = row
	_rows_in = game.board.rows_in
	_f = HIT
	_landed = true
	fx.free_liquid(_ball)
	_ball = fx.liquid(Z_BALL, 7)
	_water(_ball, 0.48, 0.54)
	_tongues = fx.liquid(Z_BALL + 0.1, 8)
	_water(_tongues, 0.20, 0.50)
	_tongues.material_override.set_shader_parameter("melt", 0.045)
	_jets.clear()
	for an: float in [-0.15, 0.28, 0.62, 0.95, 1.25, 1.62, 1.95, 2.45]:
		_jets.append({"an": an + randf_range(-0.12, 0.12), "v": randf_range(0.27, 0.44) * (1.15 if an > 0.4 and an < 1.8 else 0.72), "r": randf_range(0.10, 0.17),
			"s": 37.4 + randf(), "life": randf_range(9, 12), "bend": randf_range(-0.25, 0.25), "x": randf_range(-0.38, 0.75), "y": randf_range(0.0, 0.24)})
	var down := 0
	var up := 0
	for i in moves.size():
		var from: Vector2i = moves[i][0]
		var to: Vector2i = moves[i][1]
		var b = fx.block(to)
		if b == null:
			continue
		var with := signf(to.x - from.x) == _cu
		# no two stones share a lane, and those that go with the water pass before the others
		var lane := (3.0 + down if with else float(up)) * 0.46
		if with:
			down += 1
		else:
			up += 1
		var order: int = from.x if _cu > 0.0 else Board.COLS - 1 - from.x
		_stones[int(b.uid)] = {"from": from.x, "to": to.x, "i": i, "way": WAY[i % 6], "lane": lane, "x": from.x + 0.5, "y": 0.0, "r": 0.0, "tt": 38.6 + 1.2 * order}
	var end := Vector2(0.5 if _cu > 0.0 else 5.5, _y())
	for n in 22:
		var an := randf_range(-0.35, 2.7)
		var v := randf_range(0.10, 0.27) * 60.0
		_spray(end + Vector2(_cu * cos(an), sin(an)) * 0.3, Vector2(_cu * v * cos(an), v * sin(an) + 1.8) * 0.55, randf_range(0.05, 0.12), randf_range(0.14, 0.26), 30.0, randf() * 0.025)
	game._shake(0.14)
	_say("estoura")
	_say("chega")


func tick(delta: float) -> void:
	if not _on:
		return
	_f += delta * 60.0
	if not _landed:
		_f = minf(_f, HIT - 0.2)
		_fly()
		return
	if _f >= END:
		let_go()
		return
	_burst()
	_river()
	for s in [[43.0, "leva"], [52.0, "cruza"], [63.0, "assenta"], [82.0, "vai"]]:
		if _f >= s[0]:
			_say(s[1])


func _fly() -> void:
	var w: Vector3 = fx.over(fx.portrait(), game.Z_PIECE)
	var a := Vector2(w.x, w.y)
	var b := Vector2(0.5 if _cu > 0.0 else 5.5, _y())
	var fall := a.y - b.y
	var p1 := Vector2(maxf(a.x - 1.8, 1.6), a.y + 0.35) if _cu > 0.0 else Vector2(5.25, a.y - 0.05)
	var p2 := Vector2(0.25, b.y + fall * 0.70) if _cu > 0.0 else Vector2(5.75, b.y + fall * 0.60)
	_path = Curve2D.new()                             # the row may rise under the ball: the way always ends on it
	_path.bake_interval = 0.1
	_path.add_point(a, Vector2.ZERO, p1 - a)
	_path.add_point(b, p2 - b, Vector2.ZERO)
	_len = _path.get_baked_length()
	var u := maxf(0.0, (_f - FLY) / (HIT - 0.6 - FLY))
	var at: float = _len * minf(0.72 * u + 0.28 * u * u, 1.02) - 0.09 * fx.bump(_f, 22.6, 1.8)
	var g := clampf((_f - BORN) / 4.0, 0.0, 1.0)
	var R := 0.56 * (1.0 - pow(1.0 - g, 2.4)) * (1.0 + 0.20 * sin(PI * clampf((_f - FLY) / (HIT - FLY), 0.0, 1.0)))
	var ln := R + minf(maxf(at, 0.0) * 0.30, 1.15)
	var st := clampf((ln - R) / 1.2, 0.0, 1.0)
	var out: Array = []
	for j in 11:
		var q := float(j) / 10.0
		var s := at - q * ln
		var p := _path.sample_baked(clampf(s, 0.0, _len)) + (Vector2(0, s) if s < 0.0 else Vector2.ZERO) * 0.0
		var t := (_path.sample_baked(clampf(s + 0.1, 0.0, _len)) - _path.sample_baked(clampf(s - 0.1, 0.0, _len))).normalized()
		var r := R * ((1.0 - st) * sqrt(maxf(0.0, 1.0 - q * q)) + st * pow(maxf(0.0, 1.0 - pow(q, 1.5)), 0.9))
		if s < 0.0:
			r *= 0.6
		p += Vector2(-t.y, t.x) * 0.10 * st * q * sin(s * 4.2 + _f * 0.7)
		out.append(Vector4(p.x, p.y, maxf(r * (1.0 + 0.06 * sin(s * 5.0 - _f * 0.9)), 0.012), 1.0 if j < 10 else 0.0))
	fx.fill(_ball, out)
	var dir := (_path.sample_baked(clampf(at, 0.1, _len)) - _path.sample_baked(clampf(at - 0.1, 0.0, _len))).normalized()
	_ball.material_override.set_shader_parameter("flow", dir * 4.0)
	while _f > _next_trail:                           # drops that the tail leaves on the way
		_next_trail += 0.62 if not Settings.reduce_motion() else 2.0
		var p := _path.sample_baked(clampf(at - minf(at * 0.5, 1.9) * randf_range(0.4, 1.0), 0.0, _len))
		_spray(p + Vector2(randf_range(-0.16, 0.16), randf_range(-0.16, 0.16)), dir * 9.0 + Vector2(-dir.y, dir.x) * randf_range(-2.0, 2.0), randf_range(0.045, 0.10), randf_range(0.12, 0.18), 24.0)


## The ball breaks: its body runs low into the row, tongues of water jump out of it.
func _burst() -> void:
	var y := _y()
	var out: Array = []
	if _f < 45.0:
		var ahead: float = fx.spl([[37, 1.05], [38, 1.25], [39.5, 1.75], [42, 3.3], [45, 6.0]], _f)
		var high: float = fx.spl([[37, 0.55], [38, 0.54], [40, 0.44], [41, 0.32], [42, 0.16], [45, 0.02]], _f)
		var back: float = fx.spl([[37, 0.05], [40, 0.12], [42, 1.3], [45, 4.6]], _f)
		var e := -0.05 if _cu > 0.0 else 6.05
		for j in 12:
			var u := float(j) / 11.0
			var x := lerpf(back, ahead, u)
			var r := high * sqrt(maxf(0.0, 1.0 - pow(absf(2.0 * u - 1.0), 2.6)))
			out.append(Vector4(e + _cu * x, y + 0.05 * sin(x * 4.0 + _f), maxf(r * 0.92, 0.012), 1.0 if j < 11 else 0.0))
	fx.fill(_ball, out)
	out = []
	var c := Vector2(0.5 if _cu > 0.0 else 5.5, y)
	for J in _jets:
		var t: float = _f - J.s
		if t <= 0.3 or t >= J.life:
			continue
		var low: float = 0.15 + 0.60 * smoothstep(2.5, 7.0, t)
		for j in 3:
			var q := lerpf(low, 1.0, j / 2.0)
			var an: float = J.an + J.bend * (1.0 - q)
			var sp: float = J.v * q * (1.0 - exp(-t / 5.5)) * 5.5
			var r: float = J.r * minf(t / 1.5, 1.0) * sqrt(1.0 - t / J.life) * [0.45, 0.75, 1.0][j]
			out.append(Vector4(c.x + _cu * (J.x + sp * cos(an)), c.y + J.y + sp * sin(an) - 0.0075 * t * t * (0.6 + 0.4 * q), maxf(r, 0.012), 1.0 if j < 2 else 0.0))
	fx.fill(_tongues, out)


func _river() -> void:
	var y := _y()
	var arr := PackedVector4Array()
	for uid in _stones:
		var S: Dictionary = _stones[uid]
		if arr.size() < 6:
			arr.append(Vector4(S.x, S.y - y, S.r, smoothstep(0.35, 0.9, S.r)))
		if _f >= S.tt and not _dusted.has(uid):        # its corners go: dust and crumbs with the current
			_dusted[uid] = true
			for n in 2:
				fx.drop(fx.DUST, fx.over(Vector3(S.x + _cu * 0.3, y + randf_range(-0.25, 0.3), game.Z_PIECE), 2.9), Vector3(_cu * randf_range(1.6, 2.6), 0.1, 0), 0.26, 0.22, {"a": 0.55, "flat": 0.6})
			for n in 2:
				game._seal_chip(Vector3(S.x + _cu * 0.3, y + 0.34, 0.9), Vector3(_cu * randf_range(2.5, 5.0), randf_range(0.5, 2.5), 0.3), 0.30, 0.06, Color("c99a6c").srgb_to_linear())
			_spray(Vector2(S.x, y + 0.42), Vector2(_cu * randf_range(2.0, 4.5), randf_range(2.5, 4.5)), randf_range(0.03, 0.05), 0.2, 26.0)
			fx.drop(fx.BUBBLE, fx.over(Vector3(S.x, y + randf_range(-0.4, 0.1), game.Z_PIECE), 2.9), Vector3(_cu * 7.0, 0.3, 0), 0.032, 0.30, {"wait": 0.06, "sway": 0.03})
	while arr.size() < 6:
		arr.append(Vector4(-9, 0, 0, 0))
	for i in 2:
		var q := _quads[i]
		var z := Z_BACK if i == 0 else 3.0
		var k: float = fx.nearer(z)
		q.visible = true
		q.position = fx.over(Vector3(3.0, y, game.Z_PIECE), z)
		q.scale = Vector3(SIZE.x * k, SIZE.y * k, 1.0)
		var m: ShaderMaterial = q.material_override
		m.set_shader_parameter("peb", arr)
		m.set_shader_parameter("f", _f)
		m.set_shader_parameter("cu", _cu)
		m.set_shader_parameter("bed", -0.36 if y < 0.6 - Board.ROWS else -0.47)
		m.set_shader_parameter("head", fx.spl([[37, -0.15], [38, 0.35], [39.5, 1.35], [42, 3.5], [45, 6.4], [48, 9.5]], _f))
		m.set_shader_parameter("lv", fx.spl([[60, 1.0], [65, 0.90], [71, 0.46], [76, 0.19], [82, 0.085], [90, 0.05], [97, -0.02]], _f))
		m.set_shader_parameter("am", fx.spl([[62, 1.0], [72, 0.55], [86, 0.15], [99, 0.0]], _f) * (0.4 if Settings.reduce_motion() else 1.0))


func take(_uid: int, _P: Dictionary) -> bool:
	return false


## The place of a stone of the row while the river has it: [position, rotation, scale, true], in place of the slide of the board.
func pose(P: Dictionary, b, _delta: float) -> Array:
	if not _on or not _landed:
		return []
	var S = _stones.get(int(b.uid))
	if S == null:
		return []
	if _f >= DONE or b.s != Board.S.SWAP:
		if S.r != 0.0 or P.has("sobek_mat"):
			fx.undress(P)
		fx.shade(P, true)
		S.r = 0.0
		S.x = S.to + 0.5
		S.y = _y()
		return []
	var f := _f
	var w: Array = S.way
	var d: float = S.to - S.from
	var sg := signf(d)
	var with := sg == _cu
	var u := clampf((f - w[0]) / (w[1] - w[0]), 0.0, 1.0)
	var keys := [[0.0, 0.0], [0.14, 0.04], [w[2], w[3]], [w[4], w[5]], [0.87, 1.02], [1.0, 1.0]]
	var tt: float = S.tt
	var hit := 1.0 if f > 38.0 else 0.0
	var x: float = S.from + 0.5 + d * fx.spl(keys, u) + _cu * 0.055 * fx.bump(f, tt + 2.2, 1.7) * hit
	var plain: bool = fx.plain(P)
	var late: float = clampf(f - w[1], 0.0, 99.0)
	var rot := -sg * TAU * float(fx.spl(keys, minf(u * 1.03, 1.0)))
	var r: float = smoothstep(tt + 0.5, tt + 4.5, f) * (1.0 - smoothstep(minf(w[1] - 1.5, 59.4), minf(w[1] + 3.0, 64.4), f))
	if not plain:                                      # a special or a negative keeps its shape: it is carried, it does not roll
		rot = -sg * 0.30 * sin(PI * u) * fx.calm()
	rot -= _cu * 0.09 * fx.bump(f, tt + 2.2, 1.6) * hit
	if late > 0.0:
		rot -= sg * 0.085 * sin(late * 1.15) * exp(-late / 3.2) * (1.0 - smoothstep(63.0, 65.0, f))
	var sup := sqrt(pow(0.445 * sin(rot), 2.0) + pow(0.398 * cos(rot), 2.0)) * 0.9
	var hump: float = w[6] * smoothstep(w[0] - 0.5, w[0] + 5.5, f) * (1.0 - smoothstep(w[1] - 6.0, w[1] + 0.5, f))
	var y := _y() + hump
	if with:
		y += ((sup - 0.45) * r if plain else 0.0) + 0.07 * fx.bump(f, (w[0] + w[1]) * 0.5 + 1.0 + int(S.i) % 2, 1.6)
	else:
		y += (-0.02 + 0.02 * sin(f * 0.55 + S.i * 2.0)) * r
	var lane: float = smoothstep(tt + 1.0, tt + 5.0, f) * (1.0 - smoothstep(w[1] - 3.0, minf(w[1] + 2.5, 64.6), f))
	S.x = x
	S.y = y
	S.r = r
	if plain:
		fx.dress(P, 1)
		var mi: MeshInstance3D = P.mi
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if lane > 0.02 else GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		mi.set_instance_shader_parameter("k_wear", r)
		mi.set_instance_shader_parameter("k_wet", smoothstep(tt - 0.3, tt + 2.0, f) * (1.0 - smoothstep(61.0, 65.0, f) * 0.8))
		mi.set_instance_shader_parameter("k_seed", float(S.i) * 1.7 + 1.0)
		mi.set_instance_shader_parameter("k_dim", 0.0)
	else:
		fx.shade(P, lane <= 0.02)
	var z: float = game.Z_PIECE + float(S.lane) * lane
	var s: float = game.PIECE_SCALE * (1.0 + 0.03 * lane * (1.0 if with else -0.7)) * fx.nearer(z)
	return [fx.over(Vector3(x, y, game.Z_PIECE), z), Vector3(0, 0, rot), Vector3.ONE * s, true]
