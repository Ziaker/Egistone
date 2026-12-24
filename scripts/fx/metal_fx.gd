extends "res://scripts/fx/vfx_kit.gd"
## Negative metal block visuals (creator, 2026-12-21, "Mix D"): the block mesh (the symbol's own stone inside a thick
## chamfered steel frame), its cold glints, the white vertical speed lines while it falls, and the block it crushes.
## The crushed block is never swapped for an effect: its own mesh is pressed under the metal, in step with the metal
## sinking into its cell (Board.METAL_CRUSH_TIME), and then comes apart in one of three ways (crush_style):
##   0 "A" pressed flat like a plate that spreads and snaps into thin slabs
##   1 "B" bursts sideways into its own stone fragments
##   2 "C" ground from the top down into powder of its own colour, the metal closing over it

const STREAK_SHADER = preload("res://scripts/fx/metal_streak.gdshader")
const STEEL := [Color("2c3a4e"), Color("7f95b4"), Color("cfe0f6"), Color("ffffff")]
const COLD := Color(0.78, 0.89, 1.0)
const MAX_STREAKS := 160
const HALF := 0.45          # half height of a drawn block (PIECE_SCALE * 0.5)
const FRAME_HALF := 0.468   # half height of the metal frame as drawn

## Frame bars in block units (the approved Blender sizes): [centre, half size]. Chamfer FRAME_BEVEL.
const FRAME_BARS := [
	[Vector3(-0.478, 0.0, 0.0), Vector3(0.044, 0.495, 0.255)],
	[Vector3(0.478, 0.0, 0.0), Vector3(0.044, 0.495, 0.255)],
	[Vector3(0.0, 0.478, 0.0), Vector3(0.495, 0.042, 0.255)],
	[Vector3(0.0, -0.478, 0.0), Vector3(0.495, 0.042, 0.255)],
]
const FRAME_BEVEL := 0.014

var game
var crush_style := 0
var pending := {}           # uid of a crushed block -> {cell, metal}, until its piece leaves the board this frame
var victims: Array = []
var streaks: Array = []
var _streak_acc := {}       # metal uid -> fraction of a streak still owed
var _fall_y := {}           # metal uid -> its height in the previous frame
var _fall_v := {}           # metal uid -> speed (units / s) of the blocks that are falling this frame
var _mm: MultiMesh
var _rng := RandomNumberGenerator.new()
var _star_mat: ShaderMaterial


func setup(p_game) -> void:
	game = p_game
	_rng.randomize()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	var m := ShaderMaterial.new()
	m.shader = STREAK_SHADER
	q.material = m
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = q
	_mm.instance_count = MAX_STREAKS
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


# =====================================================================================================
# Mesh
# =====================================================================================================

## Chamfered box appended to raw mesh arrays: 24 vertices (3 per corner), smooth across the chamfers. Black vertex
## colour marks it as frame steel for the shader; UVs are planar so the mummy bandages also run over the frame.
static func _add_bar(centre: Vector3, h: Vector3, bevel: float, v: PackedVector3Array, n: PackedVector3Array,
		uv: PackedVector2Array, col: PackedColorArray, tan: PackedFloat32Array, idx: PackedInt32Array) -> void:
	var base := v.size()
	for ci in 8:
		var s := Vector3(1.0 if ci & 1 else -1.0, 1.0 if ci & 2 else -1.0, 1.0 if ci & 4 else -1.0)
		for ax in 3:
			var p := Vector3(s.x * (h.x - bevel), s.y * (h.y - bevel), s.z * (h.z - bevel))
			p[ax] = s[ax] * h[ax]
			var nn := Vector3.ZERO
			nn[ax] = s[ax]
			v.append(centre + p)
			n.append(nn)
			uv.append(Vector2((centre.x + p.x) + 0.5, 0.5 - (centre.y + p.y)).clamp(Vector2.ZERO, Vector2.ONE))
			col.append(Color(0, 0, 0, 1))
			var t := Vector3(1, 0, 0) if ax != 0 else Vector3(0, 0, 1)
			tan.append_array(PackedFloat32Array([t.x, t.y, t.z, 1.0]))
	var tris := []
	for ax in 3:
		var u := (ax + 1) % 3
		var w := (ax + 2) % 3
		for sgn in 2:
			# flat face
			var f := []
			for k in [[0, 0], [1, 0], [1, 1], [0, 1]]:
				f.append(((sgn << ax) | (int(k[0]) << u) | (int(k[1]) << w)) * 3 + ax)
			tris.append([f[0], f[1], f[2]])
			tris.append([f[0], f[2], f[3]])
		# the four chamfers parallel to this axis (between the faces of the two other axes)
		for a in 2:
			for b in 2:
				var c0 := (a << u) | (b << w)
				var c1 := c0 | (1 << ax)
				tris.append([c0 * 3 + u, c1 * 3 + u, c1 * 3 + w])
				tris.append([c0 * 3 + u, c1 * 3 + w, c0 * 3 + w])
	for ci in 8:
		tris.append([ci * 3, ci * 3 + 1, ci * 3 + 2])
	for t in tris:
		var a: Vector3 = v[base + t[0]]
		var b: Vector3 = v[base + t[1]]
		var c: Vector3 = v[base + t[2]]
		var outward := (a + b + c) / 3.0 - centre
		if (c - a).cross(b - a).dot(outward) < 0.0:
			t = [t[0], t[2], t[1]]
		idx.append_array(PackedInt32Array([base + t[0], base + t[1], base + t[2]]))


static func _mesh_from(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, col: PackedColorArray,
		tan: PackedFloat32Array, idx: PackedInt32Array) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_TANGENT] = tan
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


## The symbol's stone plus the four steel bars, in one surface.
static func block_mesh(stone: Mesh) -> ArrayMesh:
	var a := stone.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
	var tan := PackedFloat32Array()
	if a[Mesh.ARRAY_TANGENT] != null:
		tan = a[Mesh.ARRAY_TANGENT]
	else:
		for i in v.size():
			tan.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 1.0]))
	var idx := PackedInt32Array()
	if a[Mesh.ARRAY_INDEX] != null:
		idx = a[Mesh.ARRAY_INDEX]
	else:
		for i in v.size():
			idx.append(i)
	var col := PackedColorArray()
	col.resize(v.size())
	col.fill(Color.WHITE)
	for bar in FRAME_BARS:
		_add_bar(bar[0], bar[1], FRAME_BEVEL, v, n, uv, col, tan, idx)
	return _mesh_from(v, n, uv, col, tan, idx)


## The four bars as loose fragments [mesh, position, raw surface] for the break of a metal block.
static func bar_chunks() -> Array:
	var out := []
	for bar in FRAME_BARS:
		var v := PackedVector3Array()
		var n := PackedVector3Array()
		var uv := PackedVector2Array()
		var col := PackedColorArray()
		var tan := PackedFloat32Array()
		var idx := PackedInt32Array()
		_add_bar(Vector3.ZERO, bar[1], FRAME_BEVEL, v, n, uv, col, tan, idx)
		out.append([_mesh_from(v, n, uv, col, tan, idx), bar[0], -1])
	return out


# =====================================================================================================
# Cold glints and speed lines
# =====================================================================================================

## A cold four-point star glint on the steel (the gold block's twinkle in silver-blue).
func glint(at: Vector3) -> void:
	if Settings.reduce_motion():
		return
	if _star_mat == null:
		_star_mat = material(T_FLARE, STEEL, {"billboard": true})
	var sz := _rng.randf_range(0.34, 0.54)
	var q := quad(Vector2(sz, sz), _star_mat, at)
	setp(q, "intensity", 0.0)
	anim(0.34, func(k: float) -> void:
		if not is_instance_valid(q):
			return
		q.scale = Vector3.ONE * lerpf(0.30, 1.12, pow(k, 0.45))
		setp(q, "intensity", 2.8 * sin(k * PI))
	, 0.0, Tween.EASE_OUT, Tween.TRANS_CUBIC)
	free_after(q, 0.38)


func _streak(uid: int, x: float, y: float, length: float, width: float, life: float, rise: float, a: float) -> void:
	if streaks.size() >= MAX_STREAKS:
		return
	streaks.append({"uid": uid, "p": Vector3(x, y, game.Z_PIECE + 0.42), "l": length, "w": width, "t": 0.0, "life": life, "v": rise, "a": a})


## White vertical speed lines above and beside a falling metal block; called every frame while it really moves.
## The lines are dragged along by the block (they fall at a fraction of its speed), so they stay over and around it.
func falling(uid: int, at: Vector3, delta: float, sinking: bool) -> void:
	if game != null and game.paused:
		return
	if Settings.reduce_motion() or delta <= 0.0:
		return
	if _fall_y.has(uid):
		_fall_v[uid] = minf(0.0, (at.y - float(_fall_y[uid])) / delta)
	_fall_y[uid] = at.y
	var owed: float = float(_streak_acc.get(uid, 0.0)) + delta * (110.0 if sinking else 74.0)
	while owed >= 1.0:
		owed -= 1.0
		var side := _rng.randf() < 0.42
		var x: float
		var y: float
		if side:
			x = (0.54 + _rng.randf() * 0.24) * (1.0 if _rng.randf() < 0.5 else -1.0)
			y = _rng.randf_range(-0.40, 0.45)
		else:
			x = _rng.randf_range(-0.48, 0.48)
			y = _rng.randf_range(0.50, 0.80)
		_streak(uid, at.x + x, at.y + y, _rng.randf_range(0.55, 1.35), _rng.randf_range(0.022, 0.060),
			_rng.randf_range(0.14, 0.24), _rng.randf_range(0.5, 2.0), _rng.randf_range(0.62, 1.0))
	_streak_acc[uid] = owed


## The hit: one last fan of tall lines standing over and around the block.
func impact_lines(at: Vector3) -> void:
	if Settings.reduce_motion():
		return
	for i in 13:
		var u := (float(i) + _rng.randf_range(0.15, 0.85)) / 13.0 * 2.0 - 1.0
		var x := u * 0.80
		var y := _rng.randf_range(0.48, 0.70) if absf(x) < 0.5 else _rng.randf_range(-0.42, 0.10)
		_streak(-1, at.x + x, at.y + y, _rng.randf_range(0.8, 1.7), _rng.randf_range(0.028, 0.070), _rng.randf_range(0.20, 0.32),
			_rng.randf_range(1.2, 2.8), _rng.randf_range(0.75, 1.0))


# =====================================================================================================
# The crushed block
# =====================================================================================================

func expect(cell: Vector2i, victim: Dictionary, metal) -> void:
	pending[int(victim.uid)] = {"cell": cell, "metal": metal, "b": victim}


## The game hands over the piece of a crushed block instead of breaking it. Returns false when it was not crushed.
func take(uid: int, P: Dictionary) -> bool:
	if not pending.has(uid):
		return false
	var rec: Dictionary = pending[uid]
	pending.erase(uid)
	var mi: MeshInstance3D = P.mi
	var key := String(P.key)
	victims.append({"mi": mi, "cell": rec.cell, "metal": rec.metal, "key": key, "kind": _fragment_kind(key), "col": _powder(key, rec.b),
		"style": crush_style, "p": 0.0, "t": 0.0, "burst": false, "rise": game.board.rise_offset,
		"at": Vector3(rec.cell.x + 0.5, mi.position.y, mi.position.z), "h0": mi.scale.y / game.PIECE_SCALE})
	return true


## Whose stone fragments a crushed block breaks into (grey rock for the blocks that have none of their own).
func _fragment_kind(key: String) -> String:
	if key == "seal" or key == "ink":
		return "scale"
	return game._chunk_kind(key.trim_prefix("coin_"))


func _powder(key: String, b: Dictionary) -> Color:
	match key:
		"scale":
			return Color("8a8a86")
		"seal":
			return Color("b26a3c")
		"mummy":
			return Color("b5473a")
		"ink":
			return game.INK_PIG_COLS[randi() % game.INK_PIG_COLS.size()]
	if String(b.sp) == "sand":
		return Color("d9a24c")
	if String(b.sp) == "gold" or key.begins_with("coin_"):
		return Color("f2b84a")
	return game._sym_color(int(b.t))


func update(delta: float) -> void:
	if game != null and game.paused:
		return
	pending.clear()
	_update_victims(delta)
	_update_streaks(delta)


func _update_victims(delta: float) -> void:
	var i := 0
	while i < victims.size():
		var V: Dictionary = victims[i]
		V.t += delta
		# press = how far the metal has sunk into the cell: read from the block itself, so both always touch
		var press := clampf(float(V.t) / Board.METAL_CRUSH_TIME, 0.0, 1.0)
		var m = V.metal
		if m != null and int(m.s) == Board.S.FALL and bool(m.metal_spent):
			press = clampf(1.0 + float(m.fy) / Board.CELL, 0.0, 1.0)
		V.p = maxf(float(V.p), press)
		var dr: float = game.board.rise_offset - float(V.rise)
		if dr < 0.0:
			dr += Board.CELL
		V.at.y += dr / game.PX
		V.rise = game.board.rise_offset
		if _press_step(V, delta):
			var mi: MeshInstance3D = V.mi
			mi.visible = false
			game.free_mis.append(mi)
			victims.remove_at(i)
			continue
		i += 1


## One frame of the press. The gap under the metal is what is left of the cell; the block fills it from the floor up.
func _press_step(V: Dictionary, delta: float) -> bool:
	var mi: MeshInstance3D = V.mi
	var p: float = V.p
	var gap := maxf(0.0, (1.0 - p) - (FRAME_HALF - HALF))
	var h := minf(1.0, gap / (HALF * 2.0))
	var at: Vector3 = V.at
	var floor_y := at.y - HALF
	var s: float = game.PIECE_SCALE
	match int(V.style):
		0:   # A: a plate that spreads as it flattens, then snaps into thin slabs
			var hh := maxf(h, 0.10)
			var spread := 1.0 + 0.34 * smoothstep(0.0, 0.9, 1.0 - h)
			mi.rotation = Vector3.ZERO
			mi.scale = Vector3(s * spread, s * hh, s * (1.0 + 0.30 * (1.0 - h)))
			mi.position = Vector3(at.x, floor_y + HALF * hh, at.z + 0.10 * (1.0 - h))
			game._ip(mi, "crack", 0.0)
			if p >= 1.0:
				_slabs(V)
				return true
		1:   # B: holds for a moment, cracks and bursts out to both sides
			mi.rotation = Vector3(0, 0, 0.05 * sin(float(V.t) * 190.0) * p)
			mi.scale = Vector3(s * (1.0 + 0.16 * (1.0 - h)), s * maxf(h, 0.2), s)
			mi.position = Vector3(at.x, floor_y + HALF * maxf(h, 0.2), at.z)
			if p >= 0.36:
				_side_burst(V)
				return true
		_:   # C: it stays whole and shudders while the metal grinds it away from the top down and closes over it
			mi.rotation = Vector3(0, 0, 0.030 * sin(float(V.t) * 230.0))
			mi.scale = Vector3.ONE * s * 0.955
			mi.position = Vector3(at.x + 0.018 * sin(float(V.t) * 310.0), at.y - 0.02, at.z - 0.07)
			_grind(V, delta, floor_y + HALF * 2.0 * h)
			if p >= 1.0:
				_powder_cloud(V)
				return true
	return false


func _fragments(V: Dictionary, fn: Callable) -> void:
	for part in game.chunk_src.get(V.kind, game.chunk_src.get("scale", [])):
		var mi: MeshInstance3D = game._ghost(part[0], V.kind, Transform3D.IDENTITY)
		if part[2] >= 0:
			mi.set_surface_override_material(part[2], game.raw_ghosts.get(V.kind, game.raw_ghosts["sun"]))
		var c: Dictionary = fn.call(mi, part[1])
		c.merge({"mi": mi, "style": "burst", "t": 0.0, "light": false})
		game.chunks.append(c)


## A: the flattened stone leaves as thin slabs sliding out along the floor to both sides.
func _slabs(V: Dictionary) -> void:
	var at: Vector3 = V.at
	var s: float = game.PIECE_SCALE
	_fragments(V, func(mi: MeshInstance3D, off: Vector3) -> Dictionary:
		var side := 1.0 if off.x >= 0.0 else -1.0
		mi.scale = Vector3(s * 1.18, s * 0.26, s * 1.05)
		mi.position = Vector3(at.x + off.x * s * 1.45, at.y - HALF + 0.07 + (off.y + 0.5) * 0.10, at.z + 0.34 + off.z * 0.3)
		return {"dur": _rng.randf_range(0.42, 0.58), "v": Vector3(side * _rng.randf_range(1.0, 2.7), _rng.randf_range(0.2, 1.1), _rng.randf_range(0.3, 1.2)),
			"w": Vector3(_rng.randf_range(-1.6, 1.6), _rng.randf_range(-2.0, 2.0), -side * _rng.randf_range(1.0, 5.0)), "g": 6.0, "fade_from": 0.30})
	_floor_dust(V, 12, 1.0)


## B: every fragment is thrown out sideways from under the metal.
func _side_burst(V: Dictionary) -> void:
	var at: Vector3 = V.at
	var s: float = game.PIECE_SCALE
	_fragments(V, func(mi: MeshInstance3D, off: Vector3) -> Dictionary:
		var side := 1.0 if off.x >= 0.0 else -1.0
		mi.scale = Vector3.ONE * s
		mi.position = Vector3(at.x + off.x * s, at.y + off.y * s * 0.62 - 0.14, at.z + off.z * s + 0.10)
		return {"dur": _rng.randf_range(0.50, 0.68), "v": Vector3(side * _rng.randf_range(2.4, 4.8), _rng.randf_range(-0.2, 1.9), _rng.randf_range(1.6, 3.2)),
			"w": Vector3(_rng.randf_range(-8, 8), _rng.randf_range(-8, 8), -side * _rng.randf_range(4, 11)), "g": 9.8, "fade_from": 0.28})
	for i in 10:
		var side := 1.0 if i % 2 == 0 else -1.0
		game._seal_chip(at + Vector3(side * _rng.randf_range(0.2, 0.45), _rng.randf_range(-0.35, 0.15), 0.30),
			Vector3(side * _rng.randf_range(1.8, 4.2), _rng.randf_range(0.2, 2.2), _rng.randf_range(0.2, 1.0)), _rng.randf_range(0.35, 0.6),
			_rng.randf_range(0.05, 0.10), (V.col as Color).lerp(Color("cdbb9d"), 0.45 if i % 3 == 0 else 0.0))
	_floor_dust(V, 8, 1.15)


## C: powder pours out sideways under the metal while the block gets lower.
func _grind(V: Dictionary, delta: float, top_y: float) -> void:
	var n := int(ceil(delta * 760.0))
	var at: Vector3 = V.at
	for i in n:
		var side := 1.0 if _rng.randf() < 0.5 else -1.0
		var c: Color = (V.col as Color).darkened(_rng.randf_range(0.02, 0.42))
		game._seal_chip(Vector3(at.x + side * _rng.randf_range(0.05, 0.47), top_y + _rng.randf_range(-0.08, 0.02), at.z + _rng.randf_range(0.22, 0.40)),
			Vector3(side * _rng.randf_range(0.5, 2.8), _rng.randf_range(0.1, 1.8), _rng.randf_range(0.0, 0.7)), _rng.randf_range(0.30, 0.62),
			_rng.randf_range(0.026, 0.072), c)


func _powder_cloud(V: Dictionary) -> void:
	var at: Vector3 = V.at
	var c: Color = V.col
	for side: float in [-1.0, 1.0]:   # matte puffs (alpha-blended, never additive: it is powder, not light)
		burst(Vector3(at.x + side * 0.34, at.y - 0.34, at.z + 0.36), 9, {"kind": "dust",
			"grad": [c.darkened(0.30), c.darkened(0.22), c.darkened(0.12), c.darkened(0.05)],
			"size": 0.62, "radius": 0.12, "dir": Vector3(side, 0.40, 0.1), "spread": 30.0, "v0": 0.5, "v1": 1.9, "life": 0.62,
			"gravity": Vector3(0, -0.4, 0), "damp": 2.4, "s0": 0.6, "s1": 1.25})


## Grey stone dust pushed out along the floor of the cell.
func _floor_dust(V: Dictionary, n: int, power: float) -> void:
	var at: Vector3 = V.at
	for i in n:
		var side := 1.0 if i % 2 == 0 else -1.0
		game._spark(Vector3(at.x + side * _rng.randf_range(0.30, 0.50), at.y - 0.40 + _rng.randf_range(0.0, 0.10), at.z + 0.28),
			Color(0.86, 0.84, 0.82) * 0.42, Vector3(side * _rng.randf_range(0.9, 2.4) * power, _rng.randf_range(0.05, 0.6), 0.3),
			_rng.randf_range(0.32, 0.5), 0.20, 2.2)


func _update_streaks(delta: float) -> void:
	var i := 0
	while i < streaks.size():
		var s: Dictionary = streaks[i]
		s.t += delta
		if s.t >= s.life:
			streaks.remove_at(i)
			continue
		s.p.y += (float(s.v) + 0.62 * float(_fall_v.get(int(s.uid), 0.0))) * delta
		i += 1
	for uid in _fall_y.keys():
		if not _fall_v.has(uid) and not game.pieces.has(uid):
			_fall_y.erase(uid)
			_streak_acc.erase(uid)
	_fall_v.clear()
	for k in streaks.size():
		var s: Dictionary = streaks[k]
		var u: float = float(s.t) / float(s.life)
		# it shoots up to its full length, then its lower end lets go and runs up the line
		var top := float(s.l) * (1.0 - pow(1.0 - clampf(u / 0.45, 0.0, 1.0), 2.0))
		var low := float(s.l) * 0.85 * pow(clampf((u - 0.35) / 0.65, 0.0, 1.0), 1.6)
		var ln := maxf(0.02, top - low)
		var b := Basis().scaled(Vector3(float(s.w), ln, 1.0))
		_mm.set_instance_transform(k, Transform3D(b, s.p + Vector3(0.0, low + ln * 0.5, 0.0)))
		_mm.set_instance_color(k, Color(1, 1, 1, float(s.a) * (1.0 - smoothstep(0.70, 1.0, u))))
	_mm.visible_instance_count = streaks.size()


## Steel splinters and cold sparks of a metal block destroyed by a match or a power.
func shatter(at: Vector3) -> void:
	for i in 12:
		var a := _rng.randf() * TAU
		var d := Vector3(cos(a), sin(a), 0.0)
		var sc := Color("6b7684").lerp(Color("cfd9e6"), _rng.randf())
		game._seal_chip(at + d * _rng.randf_range(0.15, 0.42) + Vector3(0, 0, 0.32), d * _rng.randf_range(1.0, 3.0) + Vector3(0, 0.8, _rng.randf_range(0.2, 1.0)),
			_rng.randf_range(0.4, 0.7), _rng.randf_range(0.045, 0.10), sc)
		game._spark(at + d * 0.35 + Vector3(0, 0, 0.36), COLD * 1.3, d * _rng.randf_range(1.2, 3.2), _rng.randf_range(0.25, 0.45), _rng.randf_range(0.09, 0.16))


func clear() -> void:
	for V in victims:
		(V.mi as MeshInstance3D).visible = false
		game.free_mis.append(V.mi)
	victims.clear()
	pending.clear()
	streaks.clear()
	_streak_acc.clear()
	_fall_y.clear()
	_fall_v.clear()
	if _mm != null:
		_mm.visible_instance_count = 0
