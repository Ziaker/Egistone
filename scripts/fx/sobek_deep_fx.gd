extends Node3D
## Debaixo d'Água, "O Aquário" (creator, 2026-12-31): clear water stands over the bottom three rows; a pair swapped in it floats off its bed, goes
## round slowly and sinks into place. Film: docs/art-previews/debaixo-dagua-2026-12-30. F is the picture of that film (60 a second): cast at 38,
## the rule lets the water go at 518, the last of it is gone at 549.

signal said(part: String)
signal bed(on: bool)                    # the quiet sound of the water that stands

const LEVEL := [[37, 0.30], [44, 1.35], [56, 3.35], [64, 3.92], [72, 3.66], [81, 3.77], [90, 3.74], [516, 3.74], [521, 3.80], [530, 2.75], [541, 1.05], [549, 0.30]]
const FOOT := 0.625                     # height of the foot of the board in the film
const SIZE := Vector2(6.0, 4.1)
const LOW := -0.45
const Z := 1.75
const GO := 518.0
const END := 549.0

var fx
var game
var _on := false
var _f := 0.0
var _secs := 0.0
var _quad: MeshInstance3D
var _mat: ShaderMaterial
var _moving := {}                       # uid -> {u, x, y, next}
var _stir: Array = []                   # {x, y, k, uid}
var _swaps := 0
var _said_at := -1
var _next := 0.0
var _told := {}


func ready_up() -> void:
	_quad = MeshInstance3D.new()
	_quad.mesh = QuadMesh.new()
	_quad.mesh.size = Vector2.ONE
	_quad.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mat = ShaderMaterial.new()
	_mat.shader = preload("res://scripts/fx/sobek_deep.gdshader")
	_mat.render_priority = -20              # first of what is see-through: the glow of a special block stays over it
	_mat.set_shader_parameter("noise_tex", game.STONE_NOISE)
	_mat.set_shader_parameter("size", SIZE)
	_mat.set_shader_parameter("foot", LOW)
	_quad.material_override = _mat
	var k: float = fx.nearer(Z)
	_quad.position = fx.over(Vector3(3.0, -Board.ROWS + LOW + SIZE.y * 0.5, game.Z_PIECE), Z)
	_quad.scale = Vector3(SIZE.x * k, SIZE.y * k, 1.0)
	_quad.visible = false
	add_child(_quad)


func wire(b) -> void:
	b.sobek.underwater_started.connect(func(): _begin(38.0))
	b.sobek.underwater_ended.connect(func():
		if _on:
			_f = maxf(_f, GO))


func looks() -> Array:
	return ["underwater"] if _on else []


func _begin(f: float) -> void:
	_on = true
	_f = f
	_moving.clear()
	_stir.clear()
	_told.clear()
	_next = 0.0
	if f < 40.0:
		_say("sobe")
		for i in 26:
			_bubble(randf_range(0.2, 5.8), randf_range(0.0, 0.4), randf_range(0.03, 0.09), randf_range(2.7, 4.5), randf() * 0.3)


## The fight is over: the water runs off, it does not vanish.
func let_go() -> void:
	_moving.clear()
	if _on:
		_f = maxf(_f, GO)


func _say(part: String) -> void:
	if not _told.has(part):
		_told[part] = true
		said.emit(part)


func _level() -> float:
	return float(fx.spl(LEVEL, _f)) - FOOT


## x and y over the foot of the board.
func _bubble(x: float, y: float, r: float, v: float, wait := 0.0) -> void:
	var k: float = fx.nearer(Z + 0.1)
	var at: Vector3 = fx.over(Vector3(clampf(x, 0.12, 5.88), y - Board.ROWS, game.Z_PIECE), Z + 0.1)
	var top: Vector3 = fx.over(Vector3(x, _top() - r * 0.8 - Board.ROWS, game.Z_PIECE), Z + 0.1)
	fx.drop(fx.BUBBLE, at, Vector3(0, v * k, 0), r * k, 3.0, {"sway": 0.06, "top": top.y, "wait": wait})


func _top() -> float:
	return _level() if _f > 60.0 else 3.1


func tick(delta: float) -> void:
	var r = game.board.sobek
	if not _on:
		if r._water_on and r._water_left > 0.05:       # a run taken up again with the water standing
			_begin(GO - r._water_left * 60.0)
		else:
			return
	_secs += delta
	_f = maxf(GO - r._water_left * 60.0, _f) if r._water_on and _f < GO else _f + delta * 60.0
	if _f >= 44.0 and _f < GO - 2.0 and not _told.has("bed"):
		_told.bed = true
		bed.emit(true)
	if _f >= GO:
		_say("vai")
		if not _told.has("dry"):
			_told.dry = true
			bed.emit(false)
	if _f >= END:
		_on = false
		_quad.visible = false
		return
	_next -= delta
	if _next <= 0.0 and _f > 60.0 and _f < 500.0:
		_next = randf_range(0.12, 0.34) * (3.0 if Settings.reduce_motion() else 1.0)
		_bubble(randf_range(0.2, 5.8), randf_range(0.1, 0.8), randf_range(0.022, 0.050), randf_range(1.1, 1.7))
	var arr := PackedVector4Array()
	var i := 0
	while i < _stir.size():
		var S: Dictionary = _stir[i]
		var M = _moving.get(S.uid)
		S.k = move_toward(S.k, 0.95 if M != null else 0.0, delta * (6.0 if M != null else 2.1))
		if M == null and S.k <= 0.0:
			_stir.remove_at(i)
			continue
		if arr.size() < 4:
			arr.append(Vector4(S.x, S.y, S.k, 0))
		i += 1
	while arr.size() < 4:
		arr.append(Vector4.ZERO)
	_quad.visible = true
	_mat.set_shader_parameter("stir", arr)
	_mat.set_shader_parameter("level", _level())
	_mat.set_shader_parameter("secs", _secs)
	_mat.set_shader_parameter("amp", 0.5 if Settings.reduce_motion() else 1.0)


func take(uid: int, _P: Dictionary) -> bool:
	_moving.erase(uid)
	return false


## A stone swapped in the water: it rises off its bed, goes round the other one without hurry and sinks into place.
func pose(P: Dictionary, b, delta: float) -> Array:
	var uid := int(b.uid)
	if b.s != Board.S.SWAP or float(b.sw_dur) < 0.9 or not game.board.sobek.is_slow(b):
		if _moving.has(uid):
			_moving.erase(uid)
			_once("assenta")
		return []
	var u := clampf(1.0 - b.timer / b.sw_dur, 0.0, 1.0)
	var home: Vector3 = fx.board_pos(P.cell)
	var from := home + Vector3(b.sx0, -b.sy0, 0.0) / Board.CELL
	var s := -1.0 if b.sx0 < 0.0 or b.sy0 < 0.0 else 1.0
	if not _moving.has(uid):
		_moving[uid] = {"next": 0.06 * randf()}
		if s < 0.0 or _stir.is_empty() or Engine.get_process_frames() != _said_at:
			_stir.append({"uid": uid, "x": (from.x + home.x) * 0.5, "y": (from.y + home.y) * 0.5 + Board.ROWS, "k": 0.0})
		_once("troca")
	var up := minf(smoothstep(0.0, 0.22, u), smoothstep(0.0, 0.20, 1.0 - u))
	var k := smoothstep(0.10, 0.88, u)
	var w := sin(PI * k)
	var calm: float = fx.calm()
	var at := from.lerp(home, k)
	var side := Vector3(0, -s * 0.34 * w, 0) if b.sx0 != 0.0 else Vector3(-s * 0.34 * w, 0, 0)
	if b.sx0 != 0.0 and home.y < 0.6 - Board.ROWS:     # over the ground nothing passes below: one stays, the other goes over it
		side.y = 0.17 * up + (0.0 if s > 0.0 else 0.46) * w
	at += side + Vector3(0, 0.05 * up * sin(u * 9.0 + s) * calm, 0.55 * up - s * 0.28 * w)
	var rot := Vector3(0.20 * up * sin(u * 7.0 + s) * calm, 0.34 * s * w, -s * 0.20 * w + 0.07 * up * sin(u * 11.0) * calm)
	var M: Dictionary = _moving[uid]
	M.next -= delta
	if M.next <= 0.0 and u < 0.92:
		M.next = randf_range(0.05, 0.11) * (2.5 if Settings.reduce_motion() else 1.0)
		var y := at.y + Board.ROWS + randf_range(0.0, 0.42)
		if y < _level() - 0.1:
			_bubble(at.x + randf_range(-0.42, 0.42), y, randf_range(0.03, 0.13) * (1.35 if randf() < 0.25 else 1.0), randf_range(1.7, 2.7))
	return [at, rot, Vector3.ONE * game.PIECE_SCALE, true]


func _once(part: String) -> void:
	var now := Engine.get_process_frames()
	if part == "troca":
		if now == _said_at:
			return                                   # the other stone of the same pair
		_said_at = now
		_swaps += 1
	elif _told.get("sat", -9) >= now - 1:
		return
	else:
		_told.sat = now
	said.emit("%s_%d" % [part, (_swaps - 1 + 4) % 4 + 1])
