extends Node3D
## Special chameleon block visuals (creator, 2026-12-22): the coat of scales over each symbol's own stone (materials; the coat
## itself is drawn by scripts/fx/chameleon_scales.gdshaderinc), the change of the coat (from the centre outwards, one symbol
## into another), the coat that comes off after a tap, and the loose scales that fall.

const Cli = preload("res://scripts/util/cli.gd")
const PIECE = preload("res://scripts/fx/chameleon_piece.gdshader")
const COL := Color("5c8a3a")      # moss green of the card and the banner
const VIOLET := Color("6f4a9c")   # what the moss turns into
## Colour of the painted field of each stone (measured on assets/art/stones/stone_*_albedo.png).
const PAINT := [Color("a43f2d"), Color("d6a23e"), Color("4b8756"), Color("37968f"), Color("2b58a2"), Color("e8dfca")]
const LOOKS := ["A", "B", "C"]
const DEFAULT_LOOK := 1
const CHANGE_TIME := [0.74, 0.78, 0.82]   # s the coat takes to turn, per look (the symbol has turned by Board.CHAMELEON_TURN_TIME)
const SHED_TIME := [0.56, 0.58, 0.60]     # s it takes to come off after a tap
const BRISTLE := 0.16                     # part of that time the scales stand up, still in the old colour: the warning (same in the shader)
const MAX_FLAKES := 120

var game
var look := DEFAULT_LOOK
var anims := {}             # uid of a changing block -> {t, dur, from, to, shed, made}
var flakes: Array = []      # loose scales {p, v, r, w, life, max, s, c}
var _mm: MultiMesh


## The card turns from moss to violet around the colour wheel, as a skin does: a straight mix would go through grey.
static func card_color(k: float) -> Color:
	return Color.from_hsv(lerpf(COL.h, VIOLET.h, k), lerpf(COL.s, VIOLET.s, k), lerpf(COL.v, VIOLET.v, k))


static func key(t: int, names: Array) -> String:
	return "chameleon_" + String(names[clampi(t, 0, names.size() - 1)])


func setup(p_game) -> void:
	game = p_game
	for a in Cli.user_args():
		if a.begins_with("--chameleon-look="):
			look = maxi(0, LOOKS.find(a.trim_prefix("--chameleon-look=").to_upper()))
	for i in game.NAMES.size():
		var n: String = game.NAMES[i]
		var k := key(i, game.NAMES)
		game.meshes[k] = game.meshes[n]
		game.mats[k] = _material(i, i)
		game.ghost_mats[k] = game.ghost_mats[n]
		game.raw_ghosts[k] = game.raw_ghosts[n]
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.mesh = _scale_mesh()
	_mm.instance_count = MAX_FLAKES
	_mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = _mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


func set_look(v: int) -> void:
	look = clampi(v, 0, LOOKS.size() - 1)
	for k in game.mats:
		if String(k).begins_with("chameleon_"):
			(game.mats[k] as ShaderMaterial).set_shader_parameter("look", float(look))


func _material(from: int, to: int) -> ShaderMaterial:
	var a: ShaderMaterial = game.mats[game.NAMES[from]]
	var b: ShaderMaterial = game.mats[game.NAMES[to]]
	var m := ShaderMaterial.new()
	m.shader = PIECE
	for pn in ["albedo_tex", "normal_tex", "fx_tex", "own_color", "noise_tex", "night"]:
		m.set_shader_parameter(pn, b.get_shader_parameter(pn))
	m.set_shader_parameter("prev_albedo", a.get_shader_parameter("albedo_tex"))
	m.set_shader_parameter("prev_normal", a.get_shader_parameter("normal_tex"))
	m.set_shader_parameter("prev_fx", a.get_shader_parameter("fx_tex"))
	m.set_shader_parameter("paint", PAINT[to])
	m.set_shader_parameter("prev_paint", PAINT[from])
	m.set_shader_parameter("look", float(look))
	m.set_shader_parameter("coat_ripple", 0.0 if Settings.reduce_motion() else 1.0)
	m.next_pass = b.next_pass
	return m


## The material that carries both symbols of a change; made the first time that pair comes up.
func _pair(from: int, to: int) -> ShaderMaterial:
	var k := "chameleon_%d>%d" % [from, to]
	if not game.mats.has(k):
		game.mats[k] = _material(from, to)
	return game.mats[k]


func changing(uid: int) -> bool:
	return anims.has(uid)


## The block at `cell` starts to change (the board already gave it the new symbol). `shed` = tapped: the coat comes off.
func change(cell: Vector2i, from: int, to: int, made: int, shed: bool) -> void:
	var b = game.board.grid[cell.y][cell.x]
	if b == null:
		return
	var dur: float = (SHED_TIME if shed else CHANGE_TIME)[look]
	if Settings.reduce_motion():
		dur = 0.12
	anims[int(b.uid)] = {"t": 0.0, "dur": dur, "from": from, "to": to, "shed": shed, "made": made, "burst": false}


## Uniforms and material of one piece, every frame; returns [offset, tilt, scale] of the block while it changes.
func pose(P: Dictionary, b, delta: float) -> Array:
	var mi: MeshInstance3D = P.mi
	var A = anims.get(int(b.uid))
	if A == null:
		if b.sp == "chameleon":
			game._ip(mi, "wrap_white", float(b.hits))
		return []
	if game.board.running:   # paused, choosing a card, the Ankh: the scales wait like the rule does (Board._update_morphs)
		A.t += delta
	if A.t >= A.dur or (not A.shed and b.sp != "chameleon") or int(b.t) != int(A.to) or int(b.wrap_to) != 0 or float(b.scorch) > 0.0:
		anims.erase(int(b.uid))
		mi.material_override = game.mats[P.key]
		game._ip(mi, "wrap_white", float(b.hits) if b.sp == "chameleon" else 0.0)
		return []
	var k: float = A.t / A.dur
	if not A.burst and k >= BRISTLE:   # the first scales let go when the colour starts to turn
		A.burst = true
		_burst(P.cell, A.from, 7 if A.shed else 5, 0.8 if A.shed else 0.45)
		if not A.shed:
			_burst(P.cell, A.to, 3, 0.45)
	mi.material_override = _pair(A.from, A.to)
	game._ip(mi, "wrap_white", float(A.made) + (8.0 if A.shed else 0.0))
	game._ip(mi, "sand_wear", maxf(k, 0.0002))
	if Settings.reduce_motion():
		return []
	# it swells while the scales are open and shivers like an animal that shakes its skin
	var open := sin(k * PI)
	var brace := smoothstep(0.0, BRISTLE, k) * (1.0 - k)
	return [Vector3(0.0, 0.0, 0.10 * open), sin(A.t * 40.0) * 0.055 * brace, 1.0 + 0.075 * open]


func clear() -> void:
	anims.clear()
	flakes.clear()


# =====================================================================================================
# Loose scales
# =====================================================================================================

## The block is over (4th match, a spell): the last scales open in a fan and fall.
func fan(cell: Vector2i, t: int) -> void:
	_burst(cell, t, 22, 1.5)


func _burst(cell: Vector2i, t: int, n: int, power: float) -> void:
	if Settings.reduce_motion():
		n = int(ceil(n * 0.4))
	var y: float = cell.y * Board.CELL + 40.0 - game.board.rise_offset
	var at := Vector3((cell.x * Board.CELL + 40.0) / game.PX, -y / game.PX, game.Z_PIECE + 0.30)
	var paint: Color = PAINT[clampi(t, 0, PAINT.size() - 1)]
	for i in n:
		if flakes.size() >= MAX_FLAKES:
			return
		var a := TAU * (float(i) + randf() * 0.8) / float(n)
		var d := Vector3(cos(a), sin(a), 0.0)
		var c := paint.lightened(randf_range(0.10, 0.34))   # the paint of the stone it came from
		flakes.append({"p": at + d * randf_range(0.34, 0.50),   # from the rim: they never cross the symbol
			 "v": Vector3(d.x * 1.5, d.y * 1.3 + 0.9, randf_range(0.4, 1.0)) * power * randf_range(0.7, 1.4),
			"r": Vector3(randf() * TAU, randf() * TAU, a), "w": Vector3(randf_range(3.0, 8.0), randf_range(-3.0, 3.0), randf_range(-2.5, 2.5)),
			"life": randf_range(0.8, 1.25), "max": 1.25, "s": randf_range(0.15, 0.23), "c": c, "ph": randf() * TAU})


func update(delta: float) -> void:
	if not game.paused:
		var i := 0
		while i < flakes.size():
			var f = flakes[i]
			f.life -= delta
			if f.life <= 0.0:
				flakes.remove_at(i)
				continue
			# a light curved thing: it falls slowly and slides from side to side as it turns over
			f.v.y -= 5.2 * delta
			f.v *= 1.0 - 1.9 * delta
			f.v.x += sin(f.life * 9.0 + f.ph) * 2.6 * delta
			f.p += f.v * delta
			f.r += f.w * delta
			i += 1
	var n := 0
	for f in flakes:
		var s: float = f.s * clampf(f.life * 4.0, 0.0, 1.0)
		_mm.set_instance_transform(n, Transform3D(Basis.from_euler(f.r).scaled(Vector3.ONE * s), f.p))
		_mm.set_instance_color(n, f.c)
		n += 1
	_mm.visible_instance_count = n


## One loose scale: a small curved shield, thicker and darker at the root, with a pale lip.
static func _scale_mesh() -> ArrayMesh:
	var v := PackedVector3Array()
	var n := PackedVector3Array()
	var col := PackedColorArray()
	var idx := PackedInt32Array()
	const RINGS := 5
	const SEG := 8
	for r in RINGS + 1:
		var k := float(r) / RINGS                       # 0 root .. 1 tip
		var half := 0.46 * sqrt(maxf(0.0, 1.0 - pow(maxf(0.0, (k - 0.42) / 0.58), 2.2))) * lerpf(0.72, 1.0, minf(1.0, k * 2.6))
		for s in SEG + 1:
			var u := float(s) / SEG * 2.0 - 1.0
			var x := u * half
			v.append(Vector3(x, 0.5 - k, 0.20 * (1.0 - u * u) * (0.55 + 0.45 * sin(k * PI)) - 0.10 * k * k))
			n.append(Vector3(u * 0.75, -0.35 + 0.7 * (1.0 - k), 1.0).normalized())
			var tone := lerpf(0.72, 1.06, k) * (1.0 - 0.28 * exp(-u * u * 60.0))
			col.append(Color(tone, tone, tone).lerp(Color(1.25, 1.22, 1.08), smoothstep(0.80, 1.0, maxf(k, absf(u) * 0.86))))
	for r in RINGS:
		for s in SEG:
			var a := r * (SEG + 1) + s
			for q in [a, a + 1, a + SEG + 1, a + 1, a + SEG + 2, a + SEG + 1]:
				idx.append(q)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_NORMAL] = n
	arr[Mesh.ARRAY_COLOR] = col
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 0.45
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED   # the tones are in the vertices: never a black speck as it turns over
	m.surface_set_material(0, mat)
	return m
