extends Node3D
## Troca da Maré, "O Friso Cospe" (creator, 2026-12-30): the two blocks get wet and melt into water with their paint floating inside; the water
## pours backwards, climbs behind the tower in two streams to the painted frieze, which lifts two of its stones like lips, looks with its eyes and
## spits the two negative blocks. Film: docs/art-previews/troca-da-mare-2026-12-29. F below is the picture of that film (60 a second): the
## curse starts at picture 38.

signal said(part: String)

const MELTED := preload("res://scripts/fx/sobek_melted.gdshader")
const BEGIN := 38.0
const Z_BACK := -0.24                   # the streams climb between the map and the stones
const CREAM := Color("fbeccb")
const ROCK := [Color("a9764c"), Color("dcb083"), Color("8a5a3a")]
const LIP_UP := [[1, 0.0], [61, 0.0], [63, 0.05], [66, 0.035], [69, 0.06], [72, 0.25], [74, 0.31], [76, 0.26], [77.5, 0.37], [80, 0.35], [83, 0.33], [85, -0.045], [86.5, 0.02], [88, -0.012], [90, 0.0]]
const LIP_TURN := [[1, 0.0], [61, 0.0], [63, -0.10], [67, -0.08], [72, -0.66], [74, -0.88], [76, -0.72], [77.5, -1.08], [80, -0.98], [83, -0.82], [85, 0.06], [88, -0.02], [90, 0.0]]
const LID := [[1, 1.0], [62.5, 1.0], [66, 0.35], [69, 0.12], [73, 0.0], [75, 0.22], [77, 0.4], [80, 0.18], [82.5, 0.42], [85, 1.0]]
const TEETH := [[-0.395, 0.30, 0.096], [-0.225, 0.15, 0.068], [-0.02, 0.125, 0.062], [0.19, 0.16, 0.070], [0.395, 0.285, 0.092]]

var fx
var game
var _on := false
var _f := 0.0                           # picture of the film
var _blocks: Array = []                 # {uid, i, way, sym, pos, water, gone, loose: MeshInstance3D}
var _streams: Array = []                # {liq, path, len, i}
var _mouths: Array = []                 # {col, f, lag, node, lip, teeth, eye, up, low, gum, hole, uid, spat, lag}
var _falling := {}                      # uid -> true: a negative that comes out of a mouth
var _taken := {}
var _melted := {}                       # symbol -> material
var _told := {}
var _tooth: Array[ArrayMesh] = []
var _mat := {}


func ready_up() -> void:
	for sym in game.NAMES:
		var m := ShaderMaterial.new()
		m.shader = MELTED
		m.render_priority = 2
		m.set_shader_parameter("noise_tex", game.STONE_NOISE)
		for pn in ["albedo_tex", "fx_tex"]:
			m.set_shader_parameter(pn, game.mats[sym].get_shader_parameter(pn))
		_melted[sym] = m
	for i in 3:
		_tooth.append(_make_tooth(i))
	var ink := StandardMaterial3D.new()
	ink.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ink.albedo_color = Color("2a1512")
	ink.cull_mode = BaseMaterial3D.CULL_FRONT
	ink.grow = true
	ink.grow_amount = 0.012
	for c in [["tooth", Color.WHITE], ["raw", Color("c08e62")], ["lid", Color("56755a")]]:
		var m := StandardMaterial3D.new()
		m.albedo_color = c[1]
		m.vertex_color_use_as_albedo = c[0] == "tooth"
		m.vertex_color_is_srgb = true
		m.roughness = 0.85
		m.metallic_specular = 0.3
		m.next_pass = ink
		_mat[c[0]] = m
	var dark := StandardMaterial3D.new()
	dark.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dark.albedo_color = Color("2b1716")
	_mat.hole = dark
	var eye := ShaderMaterial.new()
	eye.shader = preload("res://scripts/fx/sobek_eye.gdshader")
	_mat.eye = eye


func wire(b) -> void:
	b.sobek.trade_started.connect(_on_start)
	b.sobek.trade_done.connect(_on_done)
	b.sobek.taken.connect(func(_cell, block, source):
		if source == "tide_trade":
			_taken[int(block.uid)] = true)


func looks() -> Array:
	return ["trade"] if _on else []


func let_go() -> void:
	for B in _blocks:
		B.loose.queue_free()
	_blocks.clear()
	for S in _streams:
		fx.free_liquid(S.liq)
	_streams.clear()
	_shut()
	_falling.clear()
	_on = false


func _shut() -> void:
	for M in _mouths:
		M.node.queue_free()
	_mouths.clear()
	if game.brim_frieze != null:
		game.brim_frieze.open([])


func _on_start(cells: Array) -> void:
	let_go()
	_on = true
	_f = BEGIN
	_told.clear()
	var upright: bool = cells.size() > 1 and cells[0].x == cells[1].x
	for i in cells.size():
		var b = fx.block(cells[i])
		if b == null:
			continue
		_add_block(b, i, -1.0 if upright else 1.0, fx.board_pos(cells[i]))
	_say("marca")
	if game.brim_frieze == null or not game.brim_frieze.visible or game.brim_frieze.broken.active:
		return                                       # the bar is falling to pieces: no mouth can open in it
	var cols: Array = []
	for i in game.board.sobek.trade_falls.size():
		var c := int(game.board.sobek.trade_falls[i].col)
		if c >= 0 and not cols.has(c):
			cols.append(c)
			_add_mouth(c, i)
	game.brim_frieze.open(cols)


func _add_block(b, i: int, way: float, at: Vector3) -> Dictionary:
	var sym: String = game.NAMES[clampi(int(b.t), 0, game.NAMES.size() - 1)]
	var n := MeshInstance3D.new()
	n.mesh = game.meshes[sym]
	n.material_override = _melted[sym]
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.visible = false
	add_child(n)
	var B := {"uid": int(b.uid), "i": i, "way": way, "sym": sym, "pos": at, "loose": n, "poured": false}
	_blocks.append(B)
	return B


func _on_done(_cells: Array, _kinds: Array) -> void:
	for M in _mouths:                                 # the column filled up in the meantime: this mouth stays shut and another stone falls
		M.uid = -1
	for item in game.board.sobek.trade_falls:
		var c := int(item.col)
		if c < 0:
			continue
		var top: int = game.board.column_top(c)
		var b = fx.block(Vector2i(c, maxi(top, 0)))
		if b == null:
			continue
		for M in _mouths:
			if M.col == c and M.uid < 0:
				M.uid = int(b.uid)
				_falling[M.uid] = true
				break


func _say(part: String) -> void:
	if not _told.has(part):
		_told[part] = true
		said.emit(part)


## A block of the curse left the board: it is water by now. One that was called at the last moment goes in a splash.
func take(uid: int, P: Dictionary) -> bool:
	if not _taken.erase(uid):
		for B in _blocks.duplicate():
			if B.uid == uid and not B.poured:         # it left in a match: it breaks as it always does
				B.loose.queue_free()
				_blocks.erase(B)
		return false
	for B in _blocks:
		if B.uid == uid:
			if not B.poured:
				_pour(B)
			return true
	var b := {"uid": uid, "t": P.t}
	_pour(_add_block(b, _streams.size(), 1.0, P.pos))
	return true


# ---------------- the block that melts ----------------

func pose(P: Dictionary, b, _delta: float) -> Array:
	var uid := int(b.uid)
	if _falling.has(uid):
		return _come_out(P, b, uid)
	if not _on or not fx.plain(P):
		return []
	for B in _blocks:
		if B.uid != uid or B.poured:
			continue
		if b.s == Board.S.CLEAR:
			B.loose.visible = false
			fx.undress(P)
			return []
		var f := _f
		var i := float(B.i)
		var front: float
		if B.way > 0.0:
			var s0 := 46.0 + 2.0 * i
			front = fx.spl([[s0, -0.75], [s0 + 4, -0.40], [s0 + 9, -0.05], [s0 + 12, 0.06], [s0 + 16, 0.62], [s0 + 18, 0.85]], f)
		else:
			var s0 := 45.0 + 4.0 * i
			front = fx.spl([[s0, 0.75], [s0 + 3, 0.42], [s0 + 7, 0.02], [s0 + 9, -0.08], [s0 + 13, -0.65], [s0 + 14, -0.85]], f)
		fx.dress(P, 0)
		var mi: MeshInstance3D = P.mi
		mi.set_instance_shader_parameter("k_front", front)
		mi.set_instance_shader_parameter("k_way", B.way)
		mi.set_instance_shader_parameter("k_wet", clampf((f - 38.0) / 3.0, 0.0, 1.0))
		mi.set_instance_shader_parameter("k_wear", 0.0)
		mi.set_instance_shader_parameter("k_seed", i * 2.7)
		mi.set_instance_shader_parameter("k_dim", 0.0)
		var n: MeshInstance3D = B.loose
		n.visible = f > 45.0
		n.position = P.pos
		n.rotation = P.rot
		n.scale = P.sc
		n.set_instance_shader_parameter("k_front", front)
		n.set_instance_shader_parameter("k_way", B.way)
		n.set_instance_shader_parameter("k_paint", fx.spl([[56, 1.0], [62, 0.82], [66, 0.55], [70, 0.15]], f))
		n.set_instance_shader_parameter("k_loose", smoothstep(52.0, 64.0, f))
		n.set_instance_shader_parameter("k_seed", i * 2.7)
		B.pos = P.pos
		var c: float = fx.calm()
		var tr: float = (0.012 * sin(f * 2.4 + i) + 0.007 * sin(f * 3.9)) * smoothstep(39.0, 41.0, f) * (1.0 - smoothstep(46.0, 56.0, f)) * c
		var sink: float = -0.035 * smoothstep(38.0, 42.0, f) + 0.012 * fx.bump(f, 45.0, 2.0)
		return [Vector3(tr, sink * 0.7, sink * 1.5), Vector3(0, 0, tr * 0.9), Vector3.ONE * (1.0 - 0.035 * smoothstep(38.0, 42.0, f))]
	return []


## The negative block comes out of the mouth: nothing of it is seen over the frieze, it is pressed through the gap.
func _come_out(_P: Dictionary, b, uid: int) -> Array:
	var c := -1
	var r := -1
	for M in _mouths:
		if M.uid == uid:
			c = M.col
	if c >= 0:
		for y in Board.ROWS:
			var q = game.board.grid[y][c]
			if q != null and int(q.uid) == uid:
				r = y
	if r < 0:
		_falling.erase(uid)
		return []
	var mid: float = fx.board_pos(Vector2i(c, r)).y - float(b.fy) / Board.CELL
	var low := mid - 0.45
	var high := minf(mid + 0.45, 0.34)
	if mid + 0.45 <= 0.05:
		_falling.erase(uid)
		return []
	if high - low < 0.06:
		return [Vector3.ZERO, Vector3.ZERO, Vector3.ONE * 0.001]
	var k := (high - low) / 0.9
	return [Vector3(0, (high + low) * 0.5 - mid, -0.10 * (1.0 - k)), Vector3.ZERO, Vector3(1.0 - 0.10 * (1.0 - k), k, 1.0)]


# ---------------- the water that climbs ----------------

func _pour(B: Dictionary) -> void:
	B.poured = true
	B.loose.visible = false
	var P = fx.piece_of(B.uid)
	if P != null and P.has("sobek_mat"):
		P.mi.set_instance_shader_parameter("k_front", 9.0 * B.way)
	var i := _streams.size()
	var falls: Array = game.board.sobek.trade_falls
	var to_x: float = B.pos.x
	if i < falls.size() and int(falls[i].col) >= 0:
		to_x = float(falls[i].col) + 0.5
	elif i < _mouths.size():
		to_x = _mouths[i].col + 0.5
	var a := Vector2(B.pos.x, B.pos.y)
	var side := signf(to_x - a.x) if absf(to_x - a.x) > 0.2 else (-1.0 if B.i == 0 else 1.0)
	var cv := Curve2D.new()
	var rise := maxf(0.6, 0.2 - a.y)
	cv.add_point(a, Vector2.ZERO, Vector2(side * 0.10, rise * 0.20))
	cv.add_point(Vector2(lerpf(a.x, to_x, 0.30) + side * 0.16, a.y + rise * 0.42), Vector2(-side * 0.04, -rise * 0.16), Vector2(side * 0.04, rise * 0.16))
	cv.add_point(Vector2(lerpf(a.x, to_x, 0.84), a.y + rise * 0.74), Vector2(-side * 0.12, -rise * 0.10), Vector2(side * 0.12, rise * 0.10))
	cv.add_point(Vector2(to_x, 0.20), Vector2(0, -rise * 0.14))
	var liq = fx.liquid(Z_BACK, 1)
	var m: ShaderMaterial = liq.material_override
	m.set_shader_parameter("torn", 0.35)
	m.set_shader_parameter("round_to", 0.15)
	m.set_shader_parameter("ink_a", game.ChameleonFx.PAINT[maxi(0, game.NAMES.find(B.sym))])
	m.set_shader_parameter("ink_b", Color("2b3f86"))
	_streams.append({"liq": liq, "path": cv, "len": cv.get_baked_length(), "t": 0.0, "from": a, "i": i})
	for j in 4:
		fx.drop(fx.DROP, Vector3(a.x + [-0.30, 0.12, 0.32, -0.08][j], a.y + [0.24, 0.33, 0.05, -0.05][j], 0.45), Vector3(0, 0.5, 0), 0.034 + 0.02 * randf(), 0.24, {"g": 18.0, "wait": 0.07 + 0.012 * j, "hang": 0.05})
	for w in [[0.03, -0.02, 0.0, 0.46], [0.13, 0.12, -0.18, 0.34], [0.21, -0.16, -0.10, 0.26]]:
		fx.drop(fx.RING, Vector3(a.x + w[1], a.y + w[2], 0.02), Vector3.ZERO, w[3], 0.28, {"wait": w[0] + 0.10, "flat": 0.42, "a": 0.95})


func _climb(S: Dictionary, delta: float) -> bool:
	S.t += delta
	var f: float = S.t * 60.0                          # pictures since the water let go (66 in the film)
	if f > 20.0:
		fx.free_liquid(S.liq)
		return false
	var out: Array = []
	var gone := smoothstep(1.0, 10.0, f)
	if gone < 0.98:                                    # what is left of the block: nine drops that run into the stream, one after the other
		for a in [-1, 0, 1]:
			for c in [-1, 0, 1]:
				var k := clampf((f - 1.0 - (1 - c) * 1.0) / 8.0, 0.0, 1.0)
				k = k * k
				var p: Vector2 = S.from + Vector2(a, c) * 0.25 * (1.0 - 0.3 * smoothstep(0.0, 4.0, f))
				p = p.lerp(S.path.sample_baked(S.len * 0.34 * k), k)
				out.append(Vector3(p.x + 0.03 * sin(f * 0.9 + a), p.y - 0.05 * fx.bump(f, 1.5, 1.6), 0.25 * (1.0 - 0.85 * k) * (1.0 - smoothstep(0.85, 1.0, k))))
	var head: float = fx.spl([[1, 0.0], [4, 0.22], [7, 0.62], [10, 1.0]], f)
	var tail: float = fx.spl([[6, 0.0], [9.5, 0.32], [13, 0.76], [17, 1.0]], f)
	var n := 15
	if head > 0.02 and tail < 0.99:
		for j in n:
			var u := float(j) / (n - 1)
			var s := lerpf(tail, head, u)
			var p: Vector2 = S.path.sample_baked(S.len * s)
			var r: float = 0.125 * fx.spl([[0.0, 0.25], [0.3, 0.55], [0.76, 1.0], [0.9, 0.75], [1.0, 0.30]], u) * (0.82 + 0.28 * sin(s * 21.0 - f * 0.62 + S.i * 2.0))
			out.append(Vector4(p.x + 0.05 * sin(s * 17.0 + f * 0.5), p.y, r, 1.0 if j < n - 1 else 0.0))
	fx.fill(S.liq, out)
	S.liq.material_override.set_shader_parameter("ink", 1.0 - smoothstep(2.0, 13.0, f))
	return true


# ---------------- the frieze that spits ----------------

func _make_tooth(sd: int) -> ArrayMesh:
	var rn := RandomNumberGenerator.new()
	rn.seed = sd + 5
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var prof := [[0.0, 1.0], [-0.18, 1.0], [-0.38, 0.88], [-0.58, 0.70], [-0.77, 0.50], [-0.91, 0.30], [-1.0, 0.06]]
	var seg := 10
	var ring: Array = []
	for h in prof:
		var row: Array = []
		for i in seg:
			var a := TAU * i / seg
			var q: float = h[1] * (1.0 + 0.06 * cos(3.0 * a + sd) + rn.randf_range(-0.035, 0.035))
			row.append(Vector3(cos(a) * q, h[0], sin(a) * q * 0.85))
		ring.append(row)
	for j in prof.size() - 1:
		for i in seg:
			var k := (i + 1) % seg
			for v in [[j, i], [j + 1, k], [j, k], [j, i], [j + 1, i], [j + 1, k]]:
				st.set_color(CREAM.lerp(Color("7a4c34"), smoothstep(-0.30, 0.0, prof[v[0]][0])))
				st.set_smooth_group(1)
				st.add_vertex(ring[v[0]][v[1]])
	st.generate_normals()
	return st.commit()


func _mesh(parent: Node3D, mesh: Mesh, mat: Material) -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = mesh
	n.material_override = mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(n)
	return n


## Everything stands in the frieze itself, so it keeps its place on the screen and jumps with it.
func _add_mouth(c: int, i: int) -> void:
	var root := Node3D.new()
	root.position = Vector3(c + 0.5, 0, 0)
	game.brim_frieze.add_child(root)
	var hole := QuadMesh.new()
	hole.size = Vector2(1.0, 0.50)
	var h := _mesh(root, hole, _mat.hole)
	h.position = Vector3(0, 0.25, -0.05)
	var lip := _mesh(root, game.brim_frieze.slab(c), game.brim_frieze.material_override)
	var box := BoxMesh.new()
	box.size = Vector3(0.96, 0.085, 0.20)
	var gum := _mesh(lip, box, _mat.raw)
	var teeth: Array = []
	for j in TEETH.size():
		var t := _mesh(lip, _tooth[(j + i) % 3], _mat.tooth)
		t.position = Vector3(TEETH[j][0], -0.05, 0.05)
		teeth.append(t)
	var ball := SphereMesh.new()
	ball.radius = 0.20
	ball.height = 0.40
	ball.radial_segments = 20
	ball.rings = 12
	var socket := Node3D.new()
	var sd := -1.0 if i == 0 else 1.0
	socket.position = Vector3(-sd * 0.02, 0.20, 0.0)
	socket.scale = Vector3(1.50, 0.80, 0.5)
	socket.rotation.z = sd * 0.15
	root.add_child(socket)
	var eye := _mesh(socket, ball, _mat.eye)
	eye.rotation.y = (2.5 - c) * 0.10
	var half := SphereMesh.new()
	half.radius = 0.222
	half.height = 0.222
	half.is_hemisphere = true
	half.radial_segments = 20
	half.rings = 8
	var up := _mesh(socket, half, _mat.lid)
	var low := _mesh(socket, half, _mat.lid)
	_mouths.append({"col": c, "f": BEGIN, "lag": float(i), "node": root, "lip": lip, "gum": gum, "teeth": teeth, "up": up, "low": low, "socket": socket, "uid": -2, "spat": false, "shut": false, "i": i, "wait": 0.0})


func _chew(M: Dictionary, delta: float) -> void:
	var f: float = M.f + delta * 60.0
	if M.uid >= 0 and _falling.has(M.uid) and f > 80.0 and M.wait < 0.5:     # it stays open until the block is out
		M.wait += delta
		f = 80.0
	elif M.uid < 0 and f > 76.0:
		f = maxf(f, 83.0)                                  # nothing to spit
	M.f = f
	f -= M.lag
	var c: float = fx.calm()
	var up: float = fx.spl(LIP_UP, f)
	var tr: float = ((smoothstep(58.0, 62.0, f) * (1.0 - smoothstep(70.0, 72.0, f))) * 0.011 + 0.016 * fx.bump(f, 77.0, 2.0)) * (sin(f * 2.5 + M.i) + 0.6 * sin(f * 4.3)) * c
	var turn: float = fx.spl(LIP_TURN, f)
	var lip: MeshInstance3D = M.lip
	lip.position = Vector3(tr, up, 0.22 * clampf(up / 0.3, 0.0, 1.0))
	lip.rotation = Vector3(turn, 0, tr * 1.3)
	var g: float = fx.spl([[64, 0.0], [70, 1.0], [83.5, 1.0], [86, 0.0]], f)
	M.gum.visible = g > 0.01
	M.gum.position = Vector3(0, 0.05 - 0.075 * g, 0.02)
	M.gum.scale.z = 0.4 + 0.6 * g
	for j in M.teeth.size():
		var d := float((j * 7 + M.i * 3) % 5) * 0.35
		var e: float = fx.spl([[66 + d, 0.0], [71 + d, 1.15], [73.5 + d, 1.0], [82, 1.0], [85, 0.1], [87, 0.0]], f)
		var t: MeshInstance3D = M.teeth[j]
		t.visible = e > 0.03
		t.scale = Vector3(TEETH[j][2], TEETH[j][1] * maxf(e, 0.05), TEETH[j][2])
		t.rotation.x = -turn * 0.75
	var lid: float = fx.spl(LID, f)
	M.socket.visible = f > 61.0 and f < 76.5 + M.lag or f > 80.5 and f < 86.0
	M.socket.position.z = lerpf(-0.20, 0.0, smoothstep(0.06, 0.20, up))      # behind the dark until the stone is out of the way
	M.up.rotation = Vector3(lid * 0.95 - 0.22, 0, 0)
	M.low.rotation = Vector3(0.52 - 0.30 * lid, 0, PI)
	var x: float = M.col + 0.5
	if not M.spat and M.uid >= 0:
		var b = _find(M.uid)
		if b != null and b.y < 0.55:
			M.spat = true
			_spit(x)
	if not M.shut and f >= 85.0:
		M.shut = true
		fx.chips(Vector3(x, 0.0, 0.1), 5, 1.4, ROCK, 0.07)
		for a in [-0.3, 0.02, 0.32]:
			fx.drop(fx.DUST, Vector3(x + a, -0.02, 0.1), Vector3(a * 0.5, -0.1, 0), 0.24, 0.25, {"a": 0.62, "flat": 0.7})
		game._shake(0.10)
		_say("vai")


func _find(uid: int):
	var P = fx.piece_of(uid)
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = game.board.grid[r][c]
			if b != null and int(b.uid) == uid:
				return Vector2(c + 0.5, fx.board_pos(Vector2i(c, r)).y - float(b.fy) / Board.CELL)
	return Vector2(P.pos.x, P.pos.y) if P != null else null


func _spit(x: float) -> void:
	_say("cospe")
	for j in 11:
		var side := -1.0 if randf() < 0.5 else 1.0
		var a := side * randf_range(0.86, 1.12)
		fx.drop(fx.DROP, Vector3(x + a * 0.40, 0.0, 0.5), Vector3(a * 3.0, randf_range(-5.0, 0.6), 0), randf_range(0.026, 0.055), randf_range(0.25, 0.40), {"g": 22.0})
	game._shake(0.16)
	Settings.haptic(26, 0.5)


func tick(delta: float) -> void:
	if not _on:
		return
	_f += delta * 60.0
	if _f >= 48.0:
		_say("derrete")
	if _f >= 66.0:
		for B in _blocks:
			if not B.poured and not _told.has("perdido%d" % B.uid):
				if fx.piece_of(B.uid) != null:
					_pour(B)
		_say("bote")
	if _f >= 70.0 and not _streams.is_empty():
		_say("sobe")
	for S in _streams.duplicate():
		if not _climb(S, delta):
			_streams.erase(S)
	for M in _mouths:
		if _f > 61.0 and _f < 64.0 and randf() < 0.25:
			fx.chips(Vector3(M.col + 0.5, 0.0, 0.1), 1, 0.4, ROCK, 0.06)
		if _f > 69.0 and _f < 76.0 and randf() < 0.35:
			fx.drop(fx.DROP, Vector3(M.col + 0.5 + randf_range(-0.38, 0.38), -0.02, 0.5), Vector3(0, -0.5, 0), 0.034, 0.27, {"g": 24.0, "hang": 0.03})
		_chew(M, delta)
	if _f > 74.0 and not game.board.sobek._trade_on and _streams.is_empty() and _mouths.all(func(M): return M.f > 92.0):
		for B in _blocks:
			B.loose.queue_free()
		_blocks.clear()
		_shut()
		_on = false
