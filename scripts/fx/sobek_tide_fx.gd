extends Node3D
## Maré Alta, "O Dorso" (creator, 2026-12-28; sounds A of sons-mare-alta-2026-12-29): the Nile rises over the bottom rows and a crocodile made of clear
## water crosses them, tearing out the negatives; the slap of its tail lets the water go. Film: docs/art-previews/efeitos-sobek-2026-12-28, effect B.
## F is the picture of that film (60 a second): cast at 14, the column c loses its negatives at 30 + 5c. The film was made over three rows: with two or
## four everything is smaller or bigger, from the foot of the board.

signal said(part: String)

const ANIMAL := preload("res://assets/models/sobek/tide.res")
const CAST := 14.0
const FIRST := 30.0
const COL := 5.0
const LAST := 118.0
const Z := 0.56                         # right over the faces of the stones: the sand of the foot stands in front
const Z_ANIMAL := 0.68
const Z_PREY := 0.76
const BONES := 18
const MAX_PREY := 30
const LAYER := 1 << 18                  # what is drawn here stays out of the photo of the blocks
const PHOTO_PX := 86
const KINDS := {"sand": 0, "seal": 1, "mummy": 2, "scale": 3, "metal": 4}
const NOISES := ["areia", "selo", "mumia", "pedra", "metal"]
const HX := [[1, 1.0], [15, 1.0], [19, 3.0], [23, 4.25], [26, 4.28], [28.6, 3.86], [32, 4.58], [35, 5.22], [40, 6.2], [50, 8.2], [60, 10.25], [70, 12.7], [78, 14.55], [85, 15.95],
	[90, 17.2], [97, 20.6], [118, 30.0]]
const LEV := [[1, 0.3], [14, 0.3], [19, 1.75], [24, 2.35], [28, 2.15], [34, 2.55], [45, 2.80], [60, 2.75], [76, 2.45], [86, 2.15], [92, 1.70], [100, 0.72], [105, 0.3], [118, 0.3]]
const BIA := [[14, 0.0], [19, 0.75], [24, 0.25], [28, 0.12], [34, 0.0]]
const BOW := [[28, 0.0], [35, 0.42], [55, 0.40], [66, 0.0]]
const RIP := [[1, 0.5], [30, 0.8], [45, 1.2], [82, 1.0], [89, 3.2], [96, 1.8], [108, 0.4]]
const LID := [[19, 1.0], [23, 0.05], [26, 0.10], [28, 0.55], [31, 0.30], [34, 0.12], [118, 0.15]]
const FAN := [[86, 0.0], [90, 0.86], [92, 1.0], [95, 0.72], [99, 0.10]]

var fx
var game
var _on := false
var _f := CAST
var _s := 1.0
var _rows := 3
var _told := {}
var _taken := {}                        # uid -> true: the spell took it, its piece is about to go
var _shot := {}                         # uid -> where its face is in the photo
var _shoot := false
var _skel: Skeleton3D
var _rig: Node3D
var _water: MeshInstance3D
var _fan: MeshInstance3D
var _view: SubViewport
var _lens: Camera3D
var _rect := Rect2()
var _mats: Array[ShaderMaterial] = []    # everything that follows the picture of the film
var _eye: ShaderMaterial
var _prey_mesh: Array[Mesh] = []
var _prey_mat: Array[ShaderMaterial] = []
var _idle: Array[MeshInstance3D] = []
var _prey: Array = []                   # {n, t0}
var _splash: Array = []                 # drops still to come: [picture, x, y, vx, vy, radius] of the film, y < 0 = from the tail


func ready_up() -> void:
	var ink := _mat("ink", 6)
	ink.next_pass = _mat("body", 7)
	ink.next_pass.next_pass = _mat("skin", 9)
	var teeth := _mat("face", 9)
	_eye = _mat("face", 10)
	_eye.set_shader_parameter("part", 1)
	var nostril := _mat("face", 10)
	nostril.set_shader_parameter("part", 2)
	_rig = Node3D.new()
	add_child(_rig)
	_skel = Skeleton3D.new()
	for i in BONES:
		_skel.add_bone("b%d" % i)
	_rig.add_child(_skel)
	var n := MeshInstance3D.new()
	n.mesh = ANIMAL
	n.skin = _skel.create_skin_from_rest_transforms()
	n.custom_aabb = AABB(Vector3(-40, -40, -10), Vector3(90, 80, 20))
	for i in 4:
		n.set_surface_override_material(i, [ink, teeth, _eye, nostril][i])
	_plain(n)
	_skel.add_child(n)
	n.skeleton = NodePath("..")
	_water = MeshInstance3D.new()
	_water.mesh = QuadMesh.new()
	_water.mesh.size = Vector2.ONE
	_water.material_override = _mat("water", 5)
	_plain(_water)
	add_child(_water)
	_fan = MeshInstance3D.new()
	_fan.mesh = _make_fan()
	_fan.material_override = _mat("fan", 11)
	_plain(_fan)
	_rig.add_child(_fan)
	_view = SubViewport.new()
	_view.size = Vector2i(PHOTO_PX * 6, PHOTO_PX * 4)
	_view.world_3d = game.get_viewport().world_3d
	_view.transparent_bg = true                      # only the stones: what is between them stays out
	_view.positional_shadow_atlas_size = 0
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_lens = Camera3D.new()
	_lens.cull_mask = 0xFFFFF & ~LAYER
	_lens.projection = Camera3D.PROJECTION_FRUSTUM
	_lens.keep_aspect = Camera3D.KEEP_HEIGHT
	_lens.near = 0.5
	_lens.far = 60.0
	_lens.environment = game.env.duplicate()
	_lens.environment.glow_enabled = false
	_view.add_child(_lens)
	_lens.current = true
	for i in 5:
		var m := _mat("prey", 8)
		m.set_shader_parameter("kind", i)
		m.set_shader_parameter("photo", _view.get_texture())
		_prey_mat.append(m)
	_prey_mesh.assign([_make_quad(0.0), _make_quad(1.0), _make_strips(), _make_shards(), null])
	_prey_mesh[4] = _prey_mesh[3]
	var k: float = fx.nearer(Z_PREY)
	for i in MAX_PREY:
		var p := MeshInstance3D.new()
		_plain(p)
		p.custom_aabb = AABB(Vector3(-4, -16, -2), Vector3(20, 22, 4))
		p.position = Vector3(3.0 - 3.0 * k, game.EYE_Y * (1.0 - k), Z_PREY)
		p.scale = Vector3(k, k, k)
		p.visible = false
		add_child(p)
		_idle.append(p)
	let_go()


func _mat(shader: String, prio: int) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/sobek_tide_%s.gdshader" % shader)
	m.render_priority = prio - 20           # first of what is see-through: the dune of the foot and the glow of a special block stay over it
	m.set_shader_parameter("noise_tex", game.STONE_NOISE)
	_mats.append(m)
	return m


func _plain(n: GeometryInstance3D) -> void:
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.layers = LAYER


## What the loading draws once, so that the first cast makes nothing wait.
func pairs() -> Array:
	var n: MeshInstance3D = _skel.get_child(0)
	var on: Array = []
	for i in 4:
		on.append(n.get_surface_override_material(i))
	var out: Array = [[ANIMAL, on], [_water.mesh, _water.material_override], [_fan.mesh, _fan.material_override]]
	for i in 5:
		out.append([_prey_mesh[i], _prey_mat[i]])
	return out


# ---------------- the meshes ----------------

func _make_fan() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 57:
		for j in 13:
			var a := deg_to_rad(172.0 - 164.0 * i / 56.0)
			var r := 0.15 + 2.3 * j / 12.0
			st.set_uv(Vector2(i / 56.0, j / 12.0))
			st.add_vertex(Vector3(6.0 + r * cos(a) * 1.05, 1.80 + r * sin(a), 0.0))
	for i in 56:
		for j in 12:
			var a := i * 13 + j
			for v in [a, a + 1, a + 14, a, a + 14, a + 13]:
				st.add_index(v)
	return st.commit()


## `low`: how far it hangs under the block (the seal melts downwards).
func _make_quad(low: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in [Vector2(0, 0), Vector2(1, 0), Vector2(1, 1), Vector2(0, 0), Vector2(1, 1), Vector2(0, 1)]:
		st.set_uv(p)
		st.set_uv2(Vector2.ZERO)
		st.add_vertex(Vector3(p.x - 0.5, p.y * (1.0 + low) - 0.5 - low, 0.0))
	return st.commit()


func _make_strips() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 6:
		for q in 16:
			for v in [[0, 0], [1, 0], [1, 1], [0, 0], [1, 1], [0, 1]]:
				var u: float = (q + v[0]) / 16.0
				st.set_uv(Vector2(u, (i + v[1]) / 6.0))
				st.set_uv2(Vector2(v[1], i))
				st.add_vertex(Vector3(u - 0.5, (v[1] - 0.5) / 6.0, 0.0))
	return st.commit()


## The face in nine pieces; CUSTOM0 = the middle of the piece and its number, CUSTOM1 = the pebble that it becomes.
func _make_shards() -> ArrayMesh:
	var rn := RandomNumberGenerator.new()
	rn.seed = 5
	var g: Array = []
	for j in 4:
		for i in 4:
			g.append(Vector2(i / 3.0 + (rn.randf_range(-0.09, 0.09) if i in [1, 2] else 0.0), j / 3.0 + (rn.randf_range(-0.09, 0.09) if j in [1, 2] else 0.0)))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	st.set_custom_format(1, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for j in 3:
		for i in 3:
			var corners := [g[j * 4 + i], g[j * 4 + i + 1], g[j * 4 + i + 5], g[j * 4 + i + 4]]
			var edge: Array = []
			var mid := Vector2.ZERO
			for a in 4:
				for q in 4:
					edge.append((corners[a] as Vector2).lerp(corners[(a + 1) % 4], q / 4.0))
			for p in edge:
				mid += p / 16.0
			for q in 16:
				var z := (q + 1) % 16
				for v in [[q, 0.0], [z, 0.8], [q, 0.8], [q, 0.8], [z, 0.8], [z, 1.0], [q, 0.8], [z, 1.0], [q, 1.0]]:
					var way: Vector2 = edge[v[0]] - mid
					var on := way.normalized() * float(v[1])
					var at: Vector2 = mid + way * float(v[1])
					st.set_uv(at)
					st.set_uv2(Vector2(v[1], on.y))
					st.set_custom(0, Color(mid.x, mid.y, 0.0, j * 3 + i))
					st.set_custom(1, Color(on.x, on.y, 0.0, 0.0))
					st.add_vertex(Vector3(at.x - mid.x, at.y - mid.y, 0.0))
	return st.commit()


# ---------------- the rule ----------------

func wire(b) -> void:
	b.sobek.tide_started.connect(_on_start)
	b.sobek.taken.connect(func(_cell, block, source):
		if source == "high_tide":
			_taken[int(block.uid)] = String(block.sp))


func looks() -> Array:
	return ["high_tide"] if _on else []


func let_go() -> void:
	_on = false
	_taken.clear()
	_shot.clear()
	_splash.clear()
	for p in _prey:
		p.n.visible = false
		_idle.append(p.n)
	_prey.clear()
	_rig.visible = false
	_water.visible = false
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED


func _on_start(rows: int) -> void:
	let_go()
	_on = true
	_rows = rows
	_s = rows / 3.0
	_f = CAST
	_told.clear()
	_shoot = true
	for i in 9:
		_splash.append([randf_range(18, 22), randf_range(2.0, 4.2), 2.9, randf_range(-0.03, 0.06), randf_range(0.08, 0.16), randf_range(0.04, 0.10)])
	for i in 24:
		var f := 31.0 + i * 1.5 + randf()
		var x: float = fx.spl(HX, f) - randf_range(0.2, 3.5)
		if x < 7.4:
			_splash.append([f, x, 3.35, randf_range(-0.02, 0.13), randf_range(0.09, 0.19), randf_range(0.035, 0.115)])
	for i in 12:                                     # thrown by the tail on its way up
		var a := deg_to_rad(randf_range(85, 150))
		var v := randf_range(0.10, 0.19)
		_splash.append([79.0 + i * 0.55, 0.0, -1.0, v * cos(a), v * sin(a), randf_range(0.05, 0.12)])
	for i in 20:                                     # the slap
		var a := deg_to_rad(randf_range(35, 150))
		var v := randf_range(0.11, 0.24)
		_splash.append([randf_range(87.5, 90.5), 6.0 + cos(a), 2.15, v * cos(a), v * sin(a), randf_range(0.05, 0.10) if i % 4 else randf_range(0.12, 0.17)])


func tick(delta: float) -> void:
	if not _on:
		return
	var r = game.board.sobek
	if _shoot:
		_shoot = false
		_photo()
	_f = FIRST + r._tide_elapsed * 60.0 if r._tide_active else _f + delta * 60.0      # while it lasts, the rule keeps the time
	if _f >= LAST:
		let_go()
		return
	for c in [["sobe", CAST], ["bote", FIRST - 3.0], ["cauda", 81.2], ["escoa", 90.0]]:
		if _f >= c[1] and not _told.has(c[0]):
			_told[c[0]] = true
			said.emit(c[0])
	_draw_all()
	_throw()


## Where the animal stands: a point of the film -> the board.
func _shift() -> float:
	return fx.spl(HX, _f) + 11.2 * (_s - 1.0) * smoothstep(50.0, 88.0, _f) - 1.5


func _seen(x: float, y: float) -> Vector2:
	return Vector2(_s * (x - fx.spl(HX, _f)) + _shift(), -12.0 + _s * (y - 0.625))


func _draw_all() -> void:
	var lev: float = fx.spl(LEV, _f)
	for m in _mats:
		for p in [["f", _f], ["s", _s], ["head_x", _shift()], ["lev", lev - 0.625], ["bia", fx.spl(BIA, _f)], ["bow", fx.spl(BOW, _f)], ["rip", fx.spl(RIP, _f) * (1.0 if fx.calm() == 1.0 else 0.5)]]:
			m.set_shader_parameter(p[0], p[1])
	_eye.set_shader_parameter("lid", fx.spl(LID, _f))
	var k: float = fx.nearer(Z_ANIMAL)
	var o := _seen(0.0, 0.0)
	_rig.visible = _f > CAST + 1.0
	_rig.position = fx.over(Vector3(o.x, o.y, game.Z_PIECE), Z_ANIMAL)
	_rig.scale = Vector3.ONE * (_s * k)
	var poses: PackedFloat32Array = ANIMAL.get_meta("poses")
	var q := clampf(_f - 1.0, 0.0, 117.0)
	var a := mini(int(q), 116)
	for i in BONES:
		var j := (a * BONES + i) * 3
		var z := j + BONES * 3
		var u := q - a
		_skel.set_bone_pose_position(i, Vector3(lerpf(poses[j + 1], poses[z + 1], u), lerpf(poses[j + 2], poses[z + 2], u), 0.0))
		_skel.set_bone_pose_rotation(i, Quaternion(Vector3(0, 0, 1), lerp_angle(poses[j], poses[z], u)))
	_fan.visible = _f >= 86.0 and _f < 100.0
	_fan.position.y = 0.0 if _f < 90.0 else lev - float(fx.spl(LEV, 90.0))
	_fan.material_override.set_shader_parameter("tall", fx.spl(FAN, _f))
	_water.visible = true
	var w: ShaderMaterial = _water.material_override
	w.set_shader_parameter("ring", clampf((_f - 88.0) / 19.0, 0.0, 1.0))
	w.set_shader_parameter("ring_x", 5.0)
	var h := 3.4 * _s + 0.3
	k = fx.nearer(Z)
	_water.position = fx.over(Vector3(3.0, -12.15 + h * 0.5, game.Z_PIECE), Z)
	_water.scale = Vector3(6.3 * k, h * k, 1.0)
	var i := 0
	while i < _prey.size():
		var p: Dictionary = _prey[i]
		var since: float = _f - p.t0
		if since > 60.0:
			p.n.visible = false
			_idle.append(p.n)
			_prey.remove_at(i)
			continue
		p.n.set_instance_shader_parameter("since", since)
		i += 1


func _throw() -> void:
	var i := 0
	while i < _splash.size():
		var d: Array = _splash[i]
		if _f < d[0]:
			i += 1
			continue
		_splash.remove_at(i)
		if fx.calm() < 1.0 and i % 2 == 0:
			continue
		var at := Vector2(d[1] - 1.5, -12.0 + _s * (d[2] - 0.625))
		if d[2] < 0.0:                                # the end of the tail
			var b := _skel.get_bone_pose(14) * Vector3(-10.7, 0.0, 0.0)
			at = _seen(b.x, b.y)
		if at.x < 0.0 or at.x > 6.0:
			continue
		var late: bool = d[0] > 78.0
		fx.drop(fx.CLEAR, fx.over(Vector3(at.x, at.y, game.Z_PIECE), 3.0), Vector3(d[3], d[4], 0.0) * 60.0, d[5], minf(0.667, (104.0 - d[0]) / 60.0),
			{"g": 54.0 if late else 30.6, "low": fx.over(Vector3(0.0, -12.0 + _s * 0.575, game.Z_PIECE), 3.0).y})


# ---------------- the blocks ----------------

## The place of the board where the face of a block is seen.
func _face(p: Vector3) -> Vector2:
	var k: float = 1.0 / fx.nearer(game.Z_PIECE + fx.FACE_Z)
	return Vector2(3.0 + (p.x - 3.0) * k, game.EYE_Y + (p.y - game.EYE_Y) * k)


## A photo of the rows as they are now: each negative goes to pieces with its own face.
func _photo() -> void:
	_rect = Rect2(0.0, -12.0, 6.0, _rows + 0.2)
	_view.size = Vector2i(_rect.size * PHOTO_PX)
	var d: float = game.CAM_D + game.Z_MAP - game.Z_PIECE
	_lens.size = _rect.size.y * _lens.near / d
	_lens.frustum_offset = Vector2(_rect.get_center().x - 3.0, _rect.get_center().y - game.EYE_Y) * _lens.near / d
	_lens.position = Vector3(3.0, game.EYE_Y, game.CAM_D + game.Z_MAP)
	_view.render_target_update_mode = SubViewport.UPDATE_ONCE
	for c in game.board.sobek.tide_targets(_rows):
		var b = fx.block(c)
		var P = fx.piece_of(int(b.uid)) if b != null else null
		if P == null:
			continue
		var at := _face(P.pos)
		_shot[int(b.uid)] = Vector4((at.x - 0.525 - _rect.position.x) / _rect.size.x, (_rect.end.y - at.y - 0.535) / _rect.size.y, 1.05 / _rect.size.x, 1.07 / _rect.size.y)


## They tremble when the head is over them.
func pose(P: Dictionary, b, _delta: float) -> Array:
	if not _on or _f > 60.0 or b == null or not KINDS.has(String(b.sp)) or not _shot.has(int(b.uid)):
		return []
	var t: float = _f - (FIRST + COL * floorf(P.pos.x))
	var k := smoothstep(-9.0, -3.0, t) * (1.0 - smoothstep(-2.0, 0.0, t))
	return [] if k <= 0.0 else [Vector3.ZERO, Vector3(0, 0, 0.05 * sin(t * 1.5) * k), Vector3.ONE]


func take(uid: int, P: Dictionary) -> bool:
	if not _taken.has(uid):
		return false
	var kind: int = KINDS.get(_taken[uid], -1)
	_taken.erase(uid)
	if not _on or kind < 0:
		return false
	var col := int(floorf(P.pos.x))
	var id := "%s%d" % [NOISES[kind], col]
	if not _told.has(id):
		_told[id] = true
		said.emit("leva_" + NOISES[kind])
	if not _shot.has(uid) or _idle.is_empty():
		return false                                 # it came after the photo: it breaks as any other
	var n: MeshInstance3D = _idle.pop_back()
	n.mesh = _prey_mesh[kind]
	n.material_override = _prey_mat[kind]
	n.set_instance_shader_parameter("home", _face(P.pos))
	n.set_instance_shader_parameter("cut", _shot[uid])
	n.set_instance_shader_parameter("dice", float(uid % 97) / 97.0)
	n.set_instance_shader_parameter("since", 0.0)
	n.visible = true
	_prey.append({"n": n, "t0": _f})
	return true
