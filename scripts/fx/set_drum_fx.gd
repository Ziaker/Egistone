extends Node3D
## Set, spell 2: while the drumming lasts every block keeps the beat (its face is a beaten skin inside the zigzag of the drum; the
## zigzag writes itself round the block when the spell comes, and runs out like a clock in the last 2 s, with the beat twice as fast)
## and every match goes in one of five ways, never the same twice in a row:
##   1 pele     the face swells as a beaten hide, tears in petals that curl over the edge, and the hollow of a drum shows under it
##   2 areia    the block is left as bare hide and its paint dances on it in grains, in the still lines of a beaten skin
##   3 onda     the block opens in seven bars that rise and fall as a sound wave
##   4 eco      the block is knocked three times; at each one it loses a size and the triangles of the zigzag leap off its edge
##   5 cintura  the block is squeezed at the waist as a talking drum, twice, and snaps in two
## Two more belong to the musical blocks of spell 4: 6 cordas (the face frays into strings that ring and snap), 7 pele with the ring
## and the jingles flying.
## A break always ends before the blocks above can fall into its cell: `room` is the time it has, and the pieces play faster if needed.

const STYLES := ["pele", "areia", "onda", "eco", "cintura"]
const CORDAS := 5
const PELE_ARO := 6
const LEAD := 0.12                                         # s of the match in which the zigzag lets go, before the block opens
const LENGTH := [0.58, 0.60, 0.60, 0.62, 0.58, 0.60, 0.58] # s each break takes, per style
const STAGGER := 0.045                                     # s between neighbours: the sound runs along the match
const GRAINS := 196
const KNOCK := 0.15                                        # s between the three knocks of the echo
## Two figures of a round skin [diameters, circles] for each set of grains: the modes of a beaten membrane, and where J_d is zero.
const FIGURES := [[[2, 1], [0, 2]], [[1, 2], [2, 1]], [[3, 1], [1, 2]]]
const ZEROS := {"12": 7.016, "21": 5.136, "31": 6.380, "02": 5.520}

var fx
var game
var only := 0
var jobs := {}                          # uid -> {style, order, begun}
var level := 0.0                        # 0..1 the drumming fading in and out
var shine := 0.25                       # how bright the beat runs over the faces (1 = as first made; a quarter: creator, 2026-12-25)
var _bag: Array = []
var _last := -1
var _grain_mesh: Array = []
var _grain_mats := {}
var _grain_pool: Array = []
var _petals: ArrayMesh
var _strings: ArrayMesh
var _teeth: ArrayMesh
var _teeth_mats := {}
var _teeth_pool: Array = []


func setup() -> void:
	for f in FIGURES:
		_grain_mesh.append(_make_grains(f, _grain_mesh.size()))
	_petals = _make_petals()
	_strings = _make_strings()
	_teeth = _make_teeth()


func tick(delta: float) -> void:
	for uid in jobs.keys():
		if fx.piece_of(uid) == null:
			jobs.erase(uid)
	var on: bool = game.spells.is_drumming_active()
	if on and game.spells.drum_left < 2.0:
		level = minf(level, game.spells.drum_left / 2.0)
	else:
		level = move_toward(level, 1.0 if on else 0.0, delta * 3.0)


func next_style() -> int:
	if only > 0:
		return only - 1
	if _bag.is_empty():
		_bag = range(STYLES.size())
		_bag.shuffle()
		if _bag[-1] == _last:
			_bag.push_front(_bag.pop_back())
	_last = _bag.pop_back()
	return _last


## Blocks that started to go this frame (game_3d.new_clears): one match, one way of breaking. Musical blocks keep their own.
func matched(cells: Array) -> void:
	var on: bool = game.spells.is_drumming_active()
	var style := -1
	var order := 0
	var sorted: Array = cells.duplicate()
	sorted.sort_custom(func(a, b): return a.x < b.x if a.x != b.x else a.y < b.y)
	var mine: Array = []
	for c in sorted:
		var b = game.board.grid[c.y][c.x]
		if b == null or game.break_plan.has(c):
			continue
		var P = fx.piece_of(int(b.uid))
		if P == null or not fx.plain(P.key):
			continue
		var music: bool = float(b.get("music", 0.0)) > 0.0
		if not on and not music:
			continue
		var s := 0
		if music:
			s = CORDAS if fx.rhythm.look == 1 else PELE_ARO
		else:
			if style < 0:
				style = next_style()
			s = style
		jobs[int(b.uid)] = {"style": s, "order": order, "begun": false}
		mine.append(c)
		order += 1
	if not mine.is_empty():
		fx.drum_break.emit(style if style >= 0 else (CORDAS if fx.rhythm.look == 1 else PELE_ARO), mine)


func pose(P: Dictionary, b, _delta: float) -> Array:
	var J = jobs.get(int(b.uid))
	if J != null and b.s == Board.S.CLEAR:
		return _pose_job(P, J, float(b.timer))
	if level <= 0.0 or not fx.plain(P.key) or P.key != game.NAMES[int(b.t)]:
		return []
	# the drumming is on: the beat goes up the board as a wave through every block
	var last: bool = game.spells.drum_left < 2.0 and game.spells.is_drumming_active()
	var late: float = (Board.ROWS - 1 - P.cell.y) * 0.035 + absf(P.cell.x - 2.5) * 0.03
	var k: float = fx.pulse(late, last)
	var x := fposmod((fx.beat_t - late) * (2.0 if last else 1.0), 1.0)
	var drawn := clampf(level * 1.5 - late, 0.0, 1.0)
	fx.wear(P, 1, 0, k * shine, drawn, x)
	if Settings.reduce_motion():
		return []
	if k > 0.8 and randf() < 0.05:
		fx.grains(Vector3(P.pos.x, P.pos.y - 0.36, P.pos.z + fx.FACE_Z), 2, 0.2, 0.7, [fx.SKIN, Color("a8703c")], 0.2, 1.8, 0.05)
	var up: float = k * minf(1.0, drawn * 4.0) * (1.35 if last else 1.0)
	return [Vector3(0, 0.02 * up, 0.14 * up), Vector3.ZERO, Vector3(1.0 + 0.095 * up, 1.0 + 0.095 * up, 1.0)]


## The match: the zigzag lets go of the block in a short breath, then the block opens and its own mesh steps aside.
func _pose_job(P: Dictionary, J: Dictionary, left: float) -> Array:
	var t: float = P.clear_t - J.order * STAGGER
	game._ip(P.mi, "flash", 0.0)
	if t >= LEAD and not J.begun:
		J.begun = true
		burst(J.style, P, left + game.board.hang_time)
	if J.begun:
		P.mi.visible = false
		return [Vector3.ZERO, Vector3.ZERO, Vector3.ONE]
	var k := clampf(t / LEAD, 0.0, 1.0)
	game._ip(P.mi, "heat", 0.0)                   # its warm light turns a blue symbol grey
	game._ip(P.mi, "hover", 0.0)
	var band := 1.0 - k if J.style != 1 else 1.0          # the sand dances inside the rim of the drum: it keeps it
	match int(J.style):
		CORDAS:
			fx.wear(P, 3, 1, k, band, 0.0, fx.rhythm.MARCH)
		PELE_ARO:
			fx.wear(P, 1, 2, 0.5 + 0.5 * k, band, k)
		_:
			fx.wear(P, 1, 0, 0.6 * (1.0 - k), band, k)
	# undo the swell and the shiver of an ordinary match (up to 1.26), then the breath of this one
	var calm := 1.0 / (1.0 + 0.26 * minf(1.0, P.clear_t / 0.06)) if P.clear_t < 0.06 else 1.0 / (1.24 - 0.12 * minf(1.0, (P.clear_t - 0.06) / 0.12))
	var swell := 0.08 * sin(k * PI)
	return [Vector3(0, 0, 0.6 * swell), Vector3.ZERO, Vector3.ONE * calm * (1.0 + swell)]


func take(uid: int, P: Dictionary) -> bool:
	var J = jobs.get(uid)
	if J == null:
		return false
	jobs.erase(uid)
	game.break_plan.erase(P.cell)
	if not J.begun:
		burst(J.style, P, game.board.hang_time)
	game._sfx("shatter", randf_range(0.9, 1.15), -9.0, 0.05)
	return true


## room = s until the blocks above can fall into this cell.
func burst(style: int, P: Dictionary, room: float) -> void:
	var at := Vector3(P.pos.x, P.pos.y, P.pos.z)
	var sym: String = P.key
	fx.rush = maxf(1.0, LENGTH[style] / maxf(0.1, room))
	match style:
		0:
			_pele(at, sym, false)
		1:
			_areia(at, sym)
		2:
			_onda(at, sym)
		3:
			_eco(at, P)
		4:
			_cintura(at, sym)
		CORDAS:
			_cordas(at, sym)
		PELE_ARO:
			_pele(at, sym, true)
	fx.rush = 1.0


## The body of the block as the hollow of a drum: it stands under the face, then closes.
func _drum_shell(at: Vector3, sym: String, sc: float, from: float, to: float) -> void:
	for h in fx.cut("hollow", sym, at, sc):
		fx.fly(h, to, 0.0, func(n: MeshInstance3D, _k: float, t: float) -> void:
			var q := smoothstep(from, to, t)
			var ring := exp(-maxf(0.0, t - 0.14) * 9.0) * sin(maxf(0.0, t - 0.14) * 44.0)
			n.scale = Vector3(1.0 + 0.10 * ring, 1.0 - 0.10 * ring, 1.0) * sc * maxf(0.001, 1.0 - q * q)
			n.position = at + h.off * (1.0 - q) + Vector3(0, 0, -0.10 * q))


## 1. The painted face is a hide: it swells twice as big as it can hold, tears from the middle and its petals roll over the edge.
func _pele(at: Vector3, sym: String, rim: bool) -> void:
	var sc: float = game.PIECE_SCALE
	_drum_shell(at, sym, sc, 0.36, 0.55)
	fx.free_skin(fx.skin(sym, 5, at, sc, _petals), 0.58, func(n: MeshInstance3D, _k: float, t: float) -> void:
		var swell := smoothstep(0.0, 0.15, t) * (1.0 - 0.75 * smoothstep(0.16, 0.24, t))
		var tear := 1.0 - exp(-maxf(0.0, t - 0.15) * 11.0)
		fx.keys(n, swell, tear, smoothstep(0.34, 0.57, t)))
	fx.grains(at + Vector3(0, 0, fx.FACE_Z), 7, 1.2, 2.6, [fx.SKIN, fx.ink_of(sym), Color("a8703c")], 0.08, 1.4, 0.07)
	if rim:
		fx.hoop(at + Vector3(0, 0, 0.5), 0.42, 0.66, 0.34, 0.42, 0.14)
		fx.chips(at + Vector3(0, 0, 0.25), 10, 2.6, [fx.BRASS, fx.BRASS, fx.WOOD], 0.095)     # the jingles fly off


## 2. The block stays as the top of a drum, bare hide in its zigzag rim; its own paint dances on it in two figures and is thrown off.
func _areia(at: Vector3, sym: String) -> void:
	var sc: float = game.PIECE_SCALE
	fx.free_skin(fx.skin(sym, 7, at, sc, game.meshes[sym]), 0.60, func(b: MeshInstance3D, _k: float, t: float) -> void:
		fx.keys(b, smoothstep(0.0, 0.10, t), 1.0, 0.0)
		var beat := exp(-fposmod(t, 0.25) * 16.0) * (1.0 - smoothstep(0.42, 0.50, t))
		var shut := smoothstep(0.45, 0.59, t)
		b.scale = Vector3.ONE * sc * (1.0 + 0.06 * beat) * maxf(0.001, 1.0 - shut * shut)
		b.position = at + Vector3(0.012 * sin(t * 88.0) * (1.0 - shut), 0, -0.1 * shut))
	var n: MeshInstance3D = _grain_pool.pop_back() if not _grain_pool.is_empty() else null
	if n == null:
		n = MeshInstance3D.new()
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.custom_aabb = AABB(Vector3(-2, -3, -1), Vector3(4, 5, 3))
		add_child(n)
	if not _grain_mats.has(sym):
		var m := ShaderMaterial.new()
		m.shader = preload("res://scripts/fx/set_grains.gdshader")
		m.set_shader_parameter("tone_a", fx.ink_of(sym).darkened(0.28))
		m.set_shader_parameter("tone_b", fx.ink_of(sym).darkened(0.62))
		_grain_mats[sym] = m
	n.mesh = _grain_mesh[randi() % _grain_mesh.size()]
	n.material_override = _grain_mats[sym]
	n.position = at
	n.rotation = Vector3.ZERO
	fx.act(n, 0.60, 0.0, _grain_pool, func(q: MeshInstance3D, _k: float, t: float) -> void:
		q.set_instance_shader_parameter("t", t))


## 3. Seven bars, each with its own moment of the wave; the wave grows, then every bar closes on its middle.
func _onda(at: Vector3, sym: String) -> void:
	var sc: float = game.PIECE_SCALE
	for g in fx.cut("slat", sym, at, sc):
		var off: Vector3 = g.off
		var i: int = g.i
		fx.fly(g, 0.60, 0.0, func(n: MeshInstance3D, k: float, t: float) -> void:
			var grow := smoothstep(0.0, 0.22, k)
			var end := smoothstep(0.62, 1.0, k)
			var wave := sin(t * 21.0 - i * 0.95)
			n.scale = Vector3(sc * (1.0 - 0.25 * grow), sc * (1.0 + 0.40 * wave * grow) * (1.0 - 0.97 * end), sc)
			n.position = at + Vector3(off.x * (1.0 + 0.30 * grow), off.y + 0.20 * wave * grow, off.z + 0.25 * grow)
			game._ip(n, "heat", 0.5 * maxf(0.0, wave) * grow)
			fx.fade(n, smoothstep(0.92, 1.0, k)))
	for i in 7:
		fx.grains(at + Vector3((i - 3) * 0.15, 0.3, fx.FACE_Z), 1, 0.1, 0.4, [fx.SKIN, fx.paint(sym)], 0.0, 3.2, 0.07)


## 4. Three knocks: at each one the block loses a size and the triangles of the drum leap off its edge, and at the last they fly.
func _eco(at: Vector3, P: Dictionary) -> void:
	var sym: String = P.key
	var sc: float = game.PIECE_SCALE
	fx.free_skin(fx.skin(sym, 1, at, sc, P.mi.mesh), 3.0 * KNOCK + 0.10, func(n: MeshInstance3D, _k: float, t: float) -> void:
		var i := mini(int(t / KNOCK), 3)
		var u := t - i * KNOCK
		var hit := exp(-u * 20.0) if i < 3 else 0.0
		var size: float = lerpf([1.0, 0.86, 0.68, 0.48][i], [0.86, 0.68, 0.48, 0.001][i], smoothstep(0.0, 0.09, u))
		n.scale = Vector3.ONE * sc * size
		n.position = at + Vector3(0, -0.035 * hit * sin(u * 60.0), 0.05 - 0.12 * hit)
		n.rotation.z = [0.10, -0.12, 0.14, 0.0][i] * hit * float(1 - 2 * (P.cell.x % 2))
		fx.keys(n, 0.75 * exp(-u * 12.0) * float(i < 3), 0.0, minf(1.0, u / KNOCK)))
	if not _teeth_mats.has(sym):
		var m := ShaderMaterial.new()
		m.shader = preload("res://scripts/fx/set_teeth.gdshader")
		m.set_shader_parameter("own", fx.ZIG)
		m.set_shader_parameter("knock", KNOCK)
		_teeth_mats[sym] = m
	var q: MeshInstance3D = _teeth_pool.pop_back() if not _teeth_pool.is_empty() else null
	if q == null:
		q = MeshInstance3D.new()
		q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		q.custom_aabb = AABB(Vector3(-1.5, -1.5, -1), Vector3(3, 3, 3))
		add_child(q)
	q.mesh = _teeth
	q.material_override = _teeth_mats[sym]
	q.position = at
	fx.act(q, 3.0 * KNOCK + 0.17, 0.0, _teeth_pool, func(m: MeshInstance3D, _k: float, t: float) -> void:
		m.set_instance_shader_parameter("t", t))


## 5. A talking drum: hands squeeze the waist of the block, once, harder, and it snaps; the two cups go up and down.
func _cintura(at: Vector3, sym: String) -> void:
	var sc: float = game.PIECE_SCALE
	fx.free_skin(fx.skin(sym, 4, at, sc), 0.58, func(n: MeshInstance3D, _k: float, t: float) -> void:
		var pinch := 0.62 * _bump(t, 0.0, 0.10, 0.20) - 0.16 * _bump(t, 0.16, 0.22, 0.29) + 0.98 * smoothstep(0.24, 0.40, t)
		var part := smoothstep(0.40, 0.58, t)
		fx.keys(n, pinch, smoothstep(0.0, 0.08, t), part)
		var hum := sin(t * 75.0) * 0.018 * (1.0 - part)
		n.position = at + Vector3(hum, 0, 0.12 * smoothstep(0.0, 0.1, t)))
	fx.grains(at + Vector3(0, 0, fx.FACE_Z), 6, 1.2, 2.0, [fx.ZIG, fx.SKIN, fx.ink_of(sym)], 0.40, 0.6, 0.06)


## Rises from a to b and is gone at c.
static func _bump(t: float, a: float, b: float, c: float) -> float:
	return smoothstep(a, b, t) * (1.0 - smoothstep(b, c, t))


## The musical block of look B: its lit face frays into strings held by the two sides of the block; they swing wider and snap.
func _cordas(at: Vector3, sym: String) -> void:
	var sc: float = game.PIECE_SCALE
	_drum_shell(at, sym, sc, 0.46, 0.59)
	fx.free_skin(fx.skin(sym, 6, at, sc, _strings), 0.60, func(n: MeshInstance3D, _k: float, t: float) -> void:
		fx.keys(n, smoothstep(0.0, 0.09, t), smoothstep(0.04, 0.26, t), smoothstep(0.26, 0.59, t)))
	fx.grains(at + Vector3(0, 0, 0.4), 8, 1.6, 3.0, [fx.SKIN, fx.SKIN, fx.ink_of(sym)], 0.35, 1.2, 0.06)


# =====================================================================================================
# Meshes of the breaks, made once
# =====================================================================================================

func _mesh(v: PackedVector3Array, nr: PackedVector3Array, u1: PackedVector2Array, u2: PackedVector2Array, c0: PackedFloat32Array, idx: PackedInt32Array, tangents := false) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = nr
	arr[Mesh.ARRAY_TEX_UV] = u1
	if not u2.is_empty():
		arr[Mesh.ARRAY_TEX_UV2] = u2
	if tangents:
		var tg := PackedFloat32Array()
		for i in v.size():
			tg.append_array(PackedFloat32Array([1.0, 0.0, 0.0, 1.0]))
		arr[Mesh.ARRAY_TANGENT] = tg
	arr[Mesh.ARRAY_CUSTOM0] = c0
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT)
	return m


## Where a point of the face (-0.5..0.5) is in the maps of a block.
static func _face_uv(p: Vector2) -> Vector2:
	return Vector2((p.x + 0.5) * 0.725, 0.275 + (0.5 - p.y) * 0.725)


const SHEET_Z := 0.236                  # the face of the block, in its own size

## Eight petals with torn edges, from the middle of the face to its border: 8 x 9 x 4 quads.
func _make_petals() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var rows := 9
	var cols := 4
	var cutline: Array = []             # angle of each tear at each row
	for i in 8:
		var line := []
		for r in rows + 1:
			line.append((i - 0.5) * TAU / 8.0 + (rng.randf_range(-0.10, 0.10) if r > 0 and r < rows else 0.0))
		cutline.append(line)
	var v := PackedVector3Array()
	var nr := PackedVector3Array()
	var u1 := PackedVector2Array()
	var u2 := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var idx := PackedInt32Array()
	for i in 8:
		var d := Vector2.from_angle(i * TAU / 8.0)
		var hold := 0.46 if i % 2 == 0 else 0.56
		var chance := rng.randf()
		var base := v.size()
		for r in rows + 1:
			for c in cols + 1:
				var a: float = lerpf(cutline[i][r], cutline[(i + 1) % 8][r] + (TAU if i == 7 else 0.0), float(c) / cols)
				var ray := Vector2.from_angle(a)
				var p := ray * (0.475 / maxf(absf(ray.x), absf(ray.y))) * float(r) / rows
				v.append(Vector3(p.x, p.y, SHEET_Z))
				nr.append(Vector3(0, 0, 1))
				u1.append(_face_uv(p))
				u2.append(Vector2(p.length() * TAU / 8.0 * minf(c, cols - c) / cols, 0.0))
				c0.append_array(PackedFloat32Array([d.x, d.y, hold, chance]))
				if r < rows and c < cols:
					var q := base + r * (cols + 1) + c
					idx.append_array(PackedInt32Array([q, q + 1, q + cols + 1, q + 1, q + cols + 2, q + cols + 1]))
	return _mesh(v, nr, u1, u2, c0, idx, true)


## Nine strings, each in two halves that hold on the sides of the block.
func _make_strings() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var count := 9
	var steps := 12
	var v := PackedVector3Array()
	var nr := PackedVector3Array()
	var u1 := PackedVector2Array()
	var u2 := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var idx := PackedInt32Array()
	var high := 0.94 / count
	for i in count:
		var y := -0.47 + (i + 0.5) * high
		var late := rng.randf()
		var quick := rng.randf()
		for side in [-1.0, 1.0]:
			var base := v.size()
			for s in steps + 1:
				for e in 3:
					var p := Vector2(side * 0.47 * (1.0 - float(s) / steps), y + (e - 1) * 0.5 * high)
					v.append(Vector3(p.x, p.y, SHEET_Z))
					nr.append(Vector3(0, 0, 1))
					u1.append(_face_uv(p))
					u2.append(Vector2(1.0 - absf(e - 1.0), 0.0))
					c0.append_array(PackedFloat32Array([y, side, late, quick]))
			for s in steps:
				for e in 2:
					var q := base + s * 3 + e
					idx.append_array(PackedInt32Array([q, q + 1, q + 3, q + 1, q + 4, q + 3] if side < 0.0 else [q, q + 3, q + 1, q + 1, q + 3, q + 4]))
	return _mesh(v, nr, u1, u2, c0, idx, true)


## Four triangles on each side of the block, red and hide by turns, as low pyramids.
func _make_teeth() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var v := PackedVector3Array()
	var nr := PackedVector3Array()
	var u1 := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var idx := PackedInt32Array()
	for s in 4:
		var d := Vector2.from_angle(s * PI * 0.5).round()
		for i in 4:
			var place := (i - 1.5) * 0.52
			var chance := rng.randf()
			var foot := [Vector3(-0.115, 0.0, 0.0), Vector3(0.115, 0.0, 0.0), Vector3(0.0, 0.21, 0.0)]
			var top := Vector3(0.0, 0.07, 0.075)
			for f in 3:
				var tri := [foot[f], foot[(f + 1) % 3], top]
				var nn: Vector3 = (tri[1] - tri[0]).cross(tri[2] - tri[0]).normalized()
				for p in tri:
					v.append(p)
					nr.append(nn)
					u1.append(Vector2(float(i % 2), 0.0))
					c0.append_array(PackedFloat32Array([d.x, d.y, place, chance]))
				var b := v.size() - 3
				idx.append_array(PackedInt32Array([b, b + 1, b + 2]))
	return _mesh(v, nr, u1, PackedVector2Array(), c0, idx)


# =====================================================================================================
# Grains on a beaten skin
# =====================================================================================================

## J_d along the radius of the skin, 0..1, in 65 steps.
static func _profile(d: int, zero: float) -> PackedFloat32Array:
	var out := PackedFloat32Array()
	for s in 65:
		var x := zero * s / 64.0
		var sum := 0.0
		for i in 24:                            # 1/pi * integral of cos(d t - x sin t)
			var t := (i + 0.5) / 24.0 * PI
			sum += cos(d * t - x * sin(t))
		out.append(sum / 24.0)
	return out


static func _height(d: int, prof: PackedFloat32Array, p: Vector2) -> float:
	var r := minf(p.length(), 0.999) * 64.0
	return lerpf(prof[int(r)], prof[int(r) + 1], r - floorf(r)) * cos(d * p.angle())


## Where a grain that starts at `p` comes to rest: on a line of the skin that stays still.
static func _settled(d: int, prof: PackedFloat32Array, p: Vector2) -> Vector2:
	var q := p
	for step in 22:
		var f := _height(d, prof, q)
		var g := Vector2(_height(d, prof, q + Vector2(0.02, 0)) - f, _height(d, prof, q + Vector2(0, 0.02)) - f) / 0.02
		var l := g.length_squared()
		if l < 0.002:
			q = (q + Vector2(0.03, 0.017)).limit_length(1.0)
			continue
		q = (q - (g / l * f).limit_length(0.06)).limit_length(1.0)
	return q


func _make_grains(figs: Array, salt: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 91 + salt
	var v := PackedVector3Array()
	var nr := PackedVector3Array()
	var u1 := PackedVector2Array()
	var u2 := PackedVector2Array()
	var c0 := PackedFloat32Array()
	var idx := PackedInt32Array()
	var side := int(sqrt(GRAINS))
	var profs: Array = figs.map(func(f): return _profile(f[0], ZEROS["%d%d" % f]))
	for g in GRAINS:
		var home := Vector2((g % side + rng.randf()) / side - 0.5, clampf((g / side + rng.randf()) / (float(GRAINS) / side) - 0.5, -0.5, 0.5)) * 0.94
		var to: Array = []
		for q in figs.size():
			var p := _settled(figs[q][0], profs[q], home * 1.9) * 0.325
			to.append(p + Vector2(rng.randfn(0.0, 0.007), rng.randfn(0.0, 0.007)))
		var r := rng.randf_range(0.021, 0.031)
		var base := v.size()
		var chance := Vector2(rng.randf(), rng.randf())
		# a pebble: a low pyramid of five sides, seen from the front
		for k in 5:
			var a := TAU * k / 5.0
			v.append(Vector3(cos(a) * r * rng.randf_range(0.8, 1.2), sin(a) * r * rng.randf_range(0.8, 1.2), 0.0))
			nr.append(Vector3(cos(a) * 0.8, sin(a) * 0.8, 0.6).normalized())
		v.append(Vector3(0, 0, r))
		nr.append(Vector3(0, 0, 1))
		for k in 6:
			u1.append(home)
			u2.append(to[0])
			c0.append_array(PackedFloat32Array([to[1].x, to[1].y, chance.x, chance.y]))
		for k in 5:
			idx.append_array(PackedInt32Array([base + 5, base + (k + 1) % 5, base + k]))
	return _mesh(v, nr, u1, u2, c0, idx)
