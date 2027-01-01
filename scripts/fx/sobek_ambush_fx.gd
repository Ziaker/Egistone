extends Node3D
## Tocaia, "A Sombra" (creator, 2026-12-30): the crocodile is only a shadow on the pillars and the stones. It passes over each special block and
## leaves a ring of stone teeth round it; the rings clench while it waits above; then it comes down, and bite after bite the rings shut. Film:
## docs/art-previews/tocaia-2026-12-30. F is the picture of that film (60 a second): cast at 38, first bite at 158, one more every 7.2.

signal said(part: String)

const BODY := preload("res://assets/models/sobek/shadow.res")
const START := 38.0
const JUMP := 158.0
const STEP := 7.2
const SC := 0.5                         # size of the animal: 5.4 cells from snout to tail
const RECT := Rect2(-2.0, -14.5, 10.0, 17.0)
const PX_UNIT := 26
const TEETH_MAX := 480
const HOLE := [Vector2(-0.70, -0.70), Vector2(6.72, -1.07)]

var fx
var game
var _on := false
var _f := 0.0
var _side := -1
var _marks: Array = []                  # {uid, pos, t0, bite, due, gone}
var _taken := {}
var _bites := 0
var _end := -1.0                        # picture of the last bite; the shadow leaves after it
var _ways: Array = []                   # [picture, place, uid or -1]
var _trail: Array[Vector2] = []         # where the head has been, newest first, one point each picture
var _walked := 0.0
var _told := {}
var _view: SubViewport
var _mats: Array[ShaderMaterial] = []
var _shade: MeshInstance3D
var _rings: Array[MultiMesh] = []
var _ring: Array = []                   # {at, way, size, jaw}


func ready_up() -> void:
	_view = SubViewport.new()
	_view.size = Vector2i(RECT.size * PX_UNIT)
	_view.own_world_3d = true
	_view.transparent_bg = false
	_view.msaa_3d = Viewport.MSAA_2X
	_view.positional_shadow_atlas_size = 0
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color.BLACK
	_view.add_child(env)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.keep_aspect = Camera3D.KEEP_HEIGHT
	cam.size = RECT.size.y
	cam.position = Vector3(RECT.get_center().x, RECT.get_center().y, 20)
	cam.far = 40.0
	_view.add_child(cam)
	cam.current = true
	var n := MeshInstance3D.new()
	n.mesh = BODY
	n.custom_aabb = AABB(Vector3(-50, -50, -10), Vector3(100, 100, 30))
	for i in 2:
		var m := ShaderMaterial.new()
		m.shader = [preload("res://scripts/fx/sobek_croc.gdshader"), preload("res://scripts/fx/sobek_croc_eye.gdshader")][i]
		m.set_shader_parameter("col", Color.WHITE if i == 0 else Color.BLACK)
		n.set_surface_override_material(i, m)
		_mats.append(m)
	_view.add_child(n)
	_shade = MeshInstance3D.new()
	_shade.mesh = QuadMesh.new()
	_shade.mesh.size = Vector2.ONE
	_shade.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sm := ShaderMaterial.new()
	sm.shader = preload("res://scripts/fx/sobek_shade.gdshader")
	sm.render_priority = 9
	sm.set_shader_parameter("shape", _view.get_texture())
	sm.set_shader_parameter("texel", Vector2.ONE / Vector2(_view.size))
	_shade.material_override = sm
	var z := 3.6
	var k: float = fx.nearer(z)
	_shade.position = fx.over(Vector3(RECT.get_center().x, RECT.get_center().y, game.Z_PIECE), z)
	_shade.scale = Vector3(RECT.size.x * k, RECT.size.y * k, 1.0)
	_shade.visible = false
	add_child(_shade)
	for s in [1.0, -1.0]:
		for i in 4:
			var x: float = [-0.36, -0.12, 0.12, 0.36][i]
			_ring.append({"at": Vector2(x, 0.475 * s), "way": Vector2(-x * 0.22, -s), "size": [1.12, 0.92, 0.92, 1.12][i], "jaw": s})
		for sx in [-1.0, 1.0]:
			_ring.append({"at": Vector2(0.475 * sx, 0.20 * s), "way": Vector2(-sx, -s * 0.38), "size": 0.84, "jaw": s})
	for i in 2:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = _make_tooth(i)
		mm.instance_count = TEETH_MAX / 2
		mm.visible_instance_count = 0
		var r := MultiMeshInstance3D.new()
		r.multimesh = mm
		r.material_override = fx.trade._mat.tooth
		r.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		r.custom_aabb = AABB(Vector3(-4, -16, -2), Vector3(14, 22, 8))
		add_child(r)
		_rings.append(mm)


## A worn tooth of stone: the tip at +x, the root at 0.
func _make_tooth(sd: int) -> ArrayMesh:
	var rn := RandomNumberGenerator.new()
	rn.seed = sd + 31
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prof := [[-0.05, 0.062], [-0.02, 0.092], [0.05, 0.094], [0.12, 0.074], [0.19, 0.046], [0.235, 0.022], [0.25, 0.002]]
	var seg := 9
	var ring: Array = []
	for p in prof:
		var row: Array = []
		for j in seg:
			var a := TAU * j / seg
			var q: float = p[1] * rn.randf_range(0.93, 1.06)
			row.append(Vector3(p[0], q * cos(a) + 0.03 * pow(maxf(p[0], 0.0) / 0.24, 2.0) * (1.0 if sd == 1 else -1.0), q * 0.82 * sin(a)))
		ring.append(row)
	for j in prof.size() - 1:
		for i in seg:
			var k := (i + 1) % seg
			for v in [[j, i], [j + 1, k], [j, k], [j, i], [j + 1, i], [j + 1, k]]:
				var x: float = prof[v[0]][0]
				var c := Color("d9a878").lerp(Color("f0d3a6"), rn.randf())
				c = c.lerp(Color("b4603f"), 0.85 * (1.0 - smoothstep(-0.03, 0.05, x))).lerp(Color("fff0cf"), 0.6 * smoothstep(0.12, 0.24, x))
				st.set_color(c)
				st.set_smooth_group(1)
				st.add_vertex(ring[v[0]][v[1]])
	st.generate_normals()
	return st.commit()


func wire(b) -> void:
	b.sobek.ambush_started.connect(_on_start)
	b.sobek.ambush_ended.connect(_on_ended)
	b.sobek.taken.connect(func(_cell, block, source):
		if source == "ambush":
			_taken[int(block.uid)] = true)


func looks() -> Array:
	return ["ambush"] if _on else []


func let_go() -> void:
	_on = false
	_marks.clear()
	_taken.clear()
	_shade.visible = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	for m in _rings:
		m.visible_instance_count = 0


func _say(part: String, id := "") -> void:
	if not _told.has(part + id):
		_told[part + id] = true
		said.emit(part)


## The film goes from left to right; a hunt from the right is its mirror.
func _at(x: float, y: float) -> Vector2:
	return Vector2(x if _side < 0 else 6.0 - x, y)


func _on_start(side: int, cells: Array) -> void:
	let_go()
	_on = true
	_side = side
	_f = START
	_end = -1.0
	_bites = 0
	_told.clear()
	var left := cells.duplicate()
	var p := _at(0.0, -2.0)
	while not left.is_empty():                        # it goes to the nearest one each time
		var best := 0
		for i in left.size():
			if _spot(left[i]).distance_to(p) < _spot(left[best]).distance_to(p):
				best = i
		var b = fx.block(left[best])
		p = _spot(left[best])
		left.remove_at(best)
		if b != null:
			_marks.append({"uid": int(b.uid), "pos": p, "t0": 50.0, "bite": -1.0, "due": 999.0, "gone": -1.0})
	var n := _marks.size()
	for i in n:
		_marks[i].t0 = 50.0 + minf(29.0, 10.0 * (n - 1)) * (float(i) / maxi(1, n - 1))
	_ways = [[28.0, _at(-6.1, -0.5), -1], [40.0, _at(-0.5, -1.1), -1]]
	var every := ceili(n / 6.0)
	for i in range(0, n, maxi(1, every)):
		_ways.append([_marks[i].t0, _marks[i].pos, _marks[i].uid])
	for w in [[91.0, 0.25, -6.6], [106.0, 2.6, -1.9], [120.0, 5.05, -1.3], [131.0, 3.8, -0.6], [145.0, 1.0, -2.2]]:
		_ways.append([w[0], _at(w[1], w[2]), -1])
	_ways.append([153.5, _at(-0.35, -6.0), -2])       # down the pillar, beside the first one it will bite
	for i in n:
		_ways.append([JUMP + STEP * i, _at(1.0, -8.0), -10 - i])
	_trail.clear()
	for i in 90:
		_trail.append(_at(-6.1 - 0.1 * i, -0.5))
	_walked = 28.0
	_walk(START)
	_say("passa")


func _spot(c: Vector2i) -> Vector2:
	var v: Vector3 = fx.board_pos(c)
	return Vector2(v.x, v.y)


func _on_ended(_count: int) -> void:
	if not _on or _end >= 0.0:
		return
	_end = _f
	var keep: Array = []
	for w in _ways:
		if w[0] <= _f:
			keep.append(w)
	var at: Vector2 = _trail[0]
	_ways = keep
	_ways.append([_f + 0.5, at, -1])
	var low := minf(at.y + 2.4, -4.4)
	for w in [[6.0, lerpf(at.x, 3.0, 0.5), at.y - 0.55], [14.0, _at(1.8, 0).x, low], [24.0, _at(1.4, 0).x, -3.6], [34.0, _at(-0.35, 0).x, -0.8], [47.0, _at(-6.3, 0).x, -0.3], [60.0, _at(-12.0, 0).x, -0.3]]:
		_ways.append([_f + w[0], Vector2(w[1], w[2]), -1])


## A run taken up again in the middle of the hunt: the rule is there, the shadow starts where it would be.
func _resume() -> void:
	var r = game.board.sobek
	if _on or not r._ambush_on:
		return
	var cells: Array = []
	for b in r._ambush_blocks:
		var c: Vector2i = r._find_block(b)
		if c.x >= 0:
			cells.append(c)
	_on_start(r._ambush_side, cells)


func tick(delta: float) -> void:
	_resume()
	if not _on:
		return
	var r = game.board.sobek
	var to := _f + delta * 60.0
	if r._ambush_on and not r._ambush_jumping:        # the rule keeps the time of the wait
		to = clampf(JUMP - r._ambush_left * 60.0, _f, JUMP)
	_follow(delta)
	_walk(to)
	_f = to
	if _end >= 0.0 and _f > _end + 50.0:
		let_go()
		return
	if _f >= 140.0 and _end < 0.0:
		_say("bote")
	if _end >= 0.0 and _f >= _end + 15.0:
		_say("volta")
	for i in _marks.size():
		if _f >= _marks[i].t0 and i < 6:
			_say("marca", str(i))
	_body()
	_teeth()


## The marks go with their blocks; the places of the bites follow the order of the rule.
func _follow(delta: float) -> void:
	var due: Array = []
	for M in _marks:
		if M.bite >= 0.0 or M.gone >= 0.0:
			continue
		var P = fx.piece_of(M.uid)
		if P == null:
			M.gone = _f
			continue
		M.pos = Vector2(P.pos.x, P.pos.y)
		due.append(M)
	if _end >= 0.0:
		return
	due.sort_custom(func(a, b):
		var ca := floorf(a.pos.x) if _side < 0 else -floorf(a.pos.x)
		var cb := floorf(b.pos.x) if _side < 0 else -floorf(b.pos.x)
		return ca < cb or (ca == cb and a.pos.y > b.pos.y))
	for i in due.size():
		due[i].due = JUMP + STEP * (i + _bites)
	var k := 1.0 - pow(0.02, delta * 6.0)
	for w in _ways:
		if w[0] < _f or w[2] == -1:
			continue
		var to: Vector2 = w[1]
		if w[2] >= 0:
			var P = fx.piece_of(w[2])
			if P != null:
				to = Vector2(P.pos.x, P.pos.y)
		elif w[2] == -2:
			if not due.is_empty():
				to = Vector2(_at(-0.35, 0.0).x, due[0].pos.y + 1.1)
		else:
			var i: int = -10 - int(w[2]) - _bites
			if i >= 0 and i < due.size():
				to = due[i].pos
		w[1] = to if _f < START + 2.0 else (w[1] as Vector2).lerp(to, k)


func _head(f: float) -> Vector2:
	var n := _ways.size()
	var i := 0
	while i < n - 2 and f > _ways[i + 1][0]:
		i += 1
	var a = _ways[maxi(i - 1, 0)]
	var b = _ways[i]
	var c = _ways[i + 1]
	var d = _ways[mini(i + 2, n - 1)]
	var h := maxf(c[0] - b[0], 0.01)
	var u := clampf((f - b[0]) / h, 0.0, 1.0)
	var v0: Vector2 = (c[1] - a[1]) / maxf(c[0] - a[0], 0.01) * h
	var v1: Vector2 = (d[1] - b[1]) / maxf(d[0] - b[0], 0.01) * h
	return b[1] * (2.0 * u * u * u - 3.0 * u * u + 1.0) + v0 * (u * u * u - 2.0 * u * u + u) + c[1] * (3.0 * u * u - 2.0 * u * u * u) + v1 * (u * u * u - u * u)


func _walk(to: float) -> void:
	while _walked < to - 0.01:
		_walked = minf(_walked + 0.5, to)
		_trail.push_front(_head(_walked))
	if _trail.size() > 400:
		_trail.resize(400)


## Places along the way the head came by: `s` cells behind it, in order.
func _behind(s: PackedFloat32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	var i := 0
	var done := 0.0
	for want in s:
		if want <= 0.0:
			var d := (_trail[0] - _trail[3]).normalized()
			out.append(_trail[0] - d * want)
			continue
		while i < _trail.size() - 2 and done + _trail[i].distance_to(_trail[i + 1]) < want:
			done += _trail[i].distance_to(_trail[i + 1])
			i += 1
		var step := maxf(_trail[i].distance_to(_trail[i + 1]), 1e-5)
		out.append(_trail[i].lerp(_trail[i + 1], clampf((want - done) / step, 0.0, 1.0)))
	return out


func _jaw() -> float:
	var f := _f
	if _end < 0.0 and f < 146.0:
		var v := 0.11
		for M in _marks:
			v = maxf(v, 0.5 * fx.bump(f, M.t0 - 1.0, 2.0))
		return v
	if _end < 0.0 and f < JUMP:
		return fx.spl([[146, 0.2], [152, 0.85], [156, 0.95], [158, 0.30]], f)
	if _end < 0.0:
		var p := fposmod(f - JUMP - 0.6, STEP)
		return 0.04 + 0.86 * pow(sin(PI * clampf((p - 1.2) / (STEP - 1.2), 0.0, 1.0)), 2.0)
	return 0.04 + 0.20 * fx.bump(f, _end + 11.0, 3.0)


func _body() -> void:
	var last := _end if _end >= 0.0 else JUMP + STEP * maxi(0, _marks.size() - 1)
	var roll := [[1, 0.0], [60, 0.0], [72, PI], [80, PI], [94, 0.0], [122, 0.0], [133, PI], [146, PI], [157, 0.0], [maxf(last, 157.5), 0.0], [maxf(last, 157.5) + 9.0, PI]]
	var fed: float = 0.34 * smoothstep(160.0, 184.0, _f)
	var back := PackedFloat32Array()
	for i in 15:
		var u := 2.4 + 0.6 * i
		back.append(u * SC - 0.45 - 0.22)
		back.append(u * SC - 0.45)
		back.append(u * SC - 0.45 + 0.22)
	var order := range(back.size())
	order.sort_custom(func(a, b): return back[a] < back[b])
	var sorted := PackedFloat32Array()
	for i in order:
		sorted.append(back[i])
	var got := _behind(sorted)
	var at := PackedVector2Array()
	at.resize(back.size())
	for i in order.size():
		at[order[i]] = got[i]
	var B: Array[Transform3D] = []
	for i in 15:
		var u := 2.4 + 0.6 * i
		var dir := (at[i * 3] - at[i * 3 + 2]).normalized()
		var th := dir.angle()
		var wave := (0.02 + 0.16 * clampf((u - 2.4) / 6.0, 0.0, 1.0)) * sin(_f * 0.42 - u * 1.15)
		var q := at[i * 3 + 1] + Vector2(-dir.y, dir.x) * wave
		var turn: float = fx.spl(roll, _f - i * 0.8)
		if _side > 0:
			turn = PI - turn
		var basis := Basis(Vector3(0, 0, 1), th) * Basis(Vector3(1, 0, 0), turn) * Basis.from_scale(Vector3(SC, SC * (1.0 + fed * exp(-pow((i - 5) / 2.2, 2.0))), SC))
		B.append(Transform3D(basis, Vector3(q.x, q.y, 0.0)) * Transform3D(Basis.IDENTITY, Vector3(u, 0, 0)))
	var jo := _jaw()
	B[0] = _turned(B[0], Vector3(-2.4, 0, 0), jo * 0.32)
	B.append(_turned(B[0], Vector3(-2.55, -0.10, 0), -jo))
	B.append(_turned(B[2], Vector3(-3.75, -0.746, 0.549), -0.5 + 0.3 * sin(_f * 0.5)))
	B.append(_turned(B[7], Vector3(-6.35, -0.643, 0.503), -0.4 + 0.3 * sin(_f * 0.5 - 1.9)))
	var arr: Array[Projection] = []
	for t in B:
		arr.append(Projection(t))
	for m in _mats:
		m.set_shader_parameter("bones", arr)
	_shade.visible = true
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _turned(parent: Transform3D, p: Vector3, a: float) -> Transform3D:
	return parent * Transform3D(Basis(Vector3(0, 0, 1), a), p) * Transform3D(Basis.IDENTITY, -p)


# ---------------- the rings of teeth ----------------

## How far the jaws of a ring are closed: a clench now and then, each one deeper; wide open just before the bite.
func _closed(M: Dictionary, id: String) -> float:
	var f := _f
	if M.bite >= 0.0:
		return fx.spl([[0, 0.235], [1.6, 0.20], [6, 0.205]], f - M.bite)
	var v := 0.0
	var deep := 0.025
	var q: float = M.t0 + 22.0
	while q < minf(M.due - 16.0, f):
		var to := deep + 0.035
		v = lerpf(v, to, smoothstep(q, q + 3.0, f)) if f < q + 3.0 else lerpf(to, deep, smoothstep(q + 3.0, q + 9.0, f))
		if f >= q + 2.0 and id.to_int() < 4:
			_say("aperta", id + str(int(q)))
		deep += 0.022
		q += 27.0
	return lerpf(v, -0.075, smoothstep(M.due - 12.0, M.due - 4.0, f))


func _teeth() -> void:
	var n := [0, 0]
	for i in _marks.size():
		var M: Dictionary = _marks[i]
		var f := _f
		if f < M.t0 - 1.0 or M.gone >= 0.0 and f > M.gone + 8.0 or M.bite >= 0.0 and f > M.bite + 14.0:
			continue
		if f >= M.t0 + 1.0 and not M.has("dust"):
			M.dust = true
			fx.chips(Vector3(M.pos.x, M.pos.y, 1.0), 5, 2.2, [Color("d9a878"), Color("b4603f")], 0.06)
			fx.drop(fx.DUST, Vector3(M.pos.x, M.pos.y, 0.9), Vector3.ZERO, 0.70, 0.25, {"a": 0.35})
		if M.bite >= 0.0 and f >= M.bite + 6.0 and not M.has("fell"):
			M.fell = true
			fx.chips(Vector3(M.pos.x, M.pos.y, 1.2), 7, 2.6, [Color("d9a878"), Color("b4603f"), Color("f0d3a6")], 0.09)
			fx.drop(fx.DUST, Vector3(M.pos.x, M.pos.y, 1.2), Vector3.ZERO, 0.60, 0.24, {"a": 0.40})
		var cl := _closed(M, str(i))
		var e := clampf(cl / 0.20, 0.0, 1.0)
		var sh := maxf(0.0, (e - 0.5) * 2.0)
		var near: float = M.bite if M.bite >= 0.0 else M.due
		var tr: float = 0.008 * sin(f * 2.7 + i) * clampf((f - near + 12.0) / 6.0, 0.0, 1.0) * (1.0 if M.bite < 0.0 else 0.0) * fx.calm()
		for j in _ring.size():
			var R: Dictionary = _ring[j]
			var jj := j % 6
			var a0: float = M.t0 + 1.1 * (jj if R.jaw > 0.0 else 5 - jj) + (0.0 if R.jaw > 0.0 else 3.0)
			var s: float = fx.spl([[0, 0.0], [4, 1.22], [7, 0.94], [9, 1.0]], f - a0)
			if M.bite >= 0.0:
				s *= 1.0 - clampf((f - M.bite - 6.0 - j * 0.25) / 4.0, 0.0, 1.0)
			elif M.gone >= 0.0:
				s *= 1.0 - clampf((f - M.gone) / 8.0, 0.0, 1.0)
			if s < 0.01:
				continue
			var w: Vector2 = (R.way as Vector2).normalized()
			var side: bool = absf(R.way.x) > 0.6
			var mv := Vector2(w.x * cl * (0.25 if side else 0.0) - (0.0 if side else 0.06 * R.jaw * sh), -R.jaw * cl * (0.25 if side else 1.0))
			var fw := Vector3(w.x * (1.0 - (0.0 if side else sh)), w.y, 0.42 - 0.36 * e).normalized()
			var up := Vector3(0, 0.25, 1)
			up = (up - fw * up.dot(fw)).normalized()
			s *= R.size * (1.0 if side else 1.0 + 0.42 * sh)
			var k := (j + i) % 2
			if n[k] >= TEETH_MAX / 2:
				continue
			var at := Vector3(M.pos.x + R.at.x + mv.x + tr, M.pos.y + R.at.y + mv.y, game.Z_PIECE)
			_rings[k].set_instance_transform(n[k], Transform3D(Basis(fw, up.cross(fw), up).scaled(Vector3.ONE * s), fx.over(at, 1.02)))
			n[k] += 1
	for k in 2:
		_rings[k].visible_instance_count = n[k]


func pose(_P: Dictionary, _b, _delta: float) -> Array:
	return []


## The ring shut on it: the stone goes to pieces behind the teeth.
func take(uid: int, P: Dictionary) -> bool:
	if not _taken.erase(uid):
		return false
	_bites += 1
	for M in _marks:
		if M.uid == uid:
			M.bite = _f
			M.pos = Vector2(P.pos.x, P.pos.y)
	said.emit("morde_%d" % ((_bites - 1) % 4 + 1))
	game._shake(0.12)
	fx.drop(fx.DUST, Vector3(P.pos.x, P.pos.y, 1.2), Vector3.ZERO, 0.65, 0.24, {"a": 0.5})
	game._break_stone(P.mi.transform, game._chunk_kind(String(P.key)), -1, {})
	return true
