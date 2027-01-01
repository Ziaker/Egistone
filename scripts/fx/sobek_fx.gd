extends Node3D
## The look of the four curses of Sobek as a boss (GDD §8.4; films approved by the creator in docs/art-previews: troca-da-mare, correnteza-bola,
## tocaia, debaixo-dagua). One part per curse; what they share is here: the clear water in flight, the drops, the curves of the films.
## It only reads the board (`board.sobek`) and listens to its signals; no rule lives here. The films run at 60 pictures a second: the
## numbers of the parts are seconds from the start of each curse.

const TradeFx = preload("res://scripts/fx/sobek_trade_fx.gd")
const RiverFx = preload("res://scripts/fx/sobek_river_fx.gd")
const AmbushFx = preload("res://scripts/fx/sobek_ambush_fx.gd")
const DeepFx = preload("res://scripts/fx/sobek_deep_fx.gd")
const LIQUID := preload("res://scripts/fx/sobek_liquid.gdshader")
const DROPS := preload("res://scripts/fx/sobek_drops.gdshader")
const STONE := preload("res://scripts/fx/sobek_stone.gdshader")
const LINE := preload("res://scripts/fx/sobek_stone_line.gdshader")
const FACE_Z := 0.21                    # from the centre of a block to its face, at the scale of the board
const MAX_DROPS := 160
enum { DROP, BUBBLE, RING, DUST, CLEAR }

var game
var trade
var river
var ambush
var deep
var parts: Array = []
var still := false                      # the game is stopped (pause, choice, 3-2-1, shop, end of the run): what the boss does stands too
var drops_over := 6                     # what the drops are drawn over (render priority)
var _over := false
var _wired = null
var _drops: Array = []                  # {k, p, v, g, t, life, s, grow, a, seed, hang, sway, top}
var _mm: MultiMesh
var _skins := {}                        # symbol + mode -> material
var _liquids: Array = []                # free bodies of water


func setup(p_game) -> void:
	game = p_game
	_make_parts()
	for part in parts:
		part.fx = self
		part.game = game
		add_child(part)
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_custom_data = true
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_mm.mesh = q
	_mm.instance_count = MAX_DROPS
	_mm.visible_instance_count = 0
	var n := MultiMeshInstance3D.new()
	n.multimesh = _mm
	var m := ShaderMaterial.new()
	m.shader = DROPS
	m.render_priority = drops_over
	m.set_shader_parameter("noise_tex", game.STONE_NOISE)
	n.material_override = m
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.custom_aabb = AABB(Vector3(-4, -16, -2), Vector3(14, 22, 8))
	add_child(n)
	for part in parts:
		part.ready_up()
		await game._breathe()
	for sym in game.NAMES if river != null else []:      # no curse waits for its materials in the middle of play
		for mode in 2:
			skin(sym, mode)
	await game._breathe()


func _make_parts() -> void:
	trade = TradeFx.new()
	river = RiverFx.new()
	ambush = AmbushFx.new()
	deep = DeepFx.new()
	parts = [trade, river, ambush, deep]


## What makes the sounds: [part, the beginning of their names].
func voices() -> Array:
	return [[trade, "troca_"], [river, "corrente_"], [ambush, "tocaia_"], [deep, "fundo_"]]


## Meshes and materials that the loading draws once (scripts/transitions/warmup.gd).
func pairs() -> Array:
	return []


## Nothing of this may stay on the board any more.
func _done() -> bool:
	return game.collapse or game.boss == null or game.boss.defeated


func _process(delta: float) -> void:
	if game == null or game.board == null:
		return
	var fell: bool = game.boss != null and game.boss.defeated
	if _done() != _over:
		_over = not _over
		if _over:
			for part in parts:
				part.let_go()
	still = game.paused or (game.choosing_upgrade and not fell) or game.game_over or game.intro_active or game.counting \
		or game.spells.ankh_phase != "" or (game.shop != null and game.shop.visiting())
	if _wired != game.board:
		_wired = game.board
		for part in parts:
			part.wire(game.board)
	if still and not game.collapse:
		return
	for part in parts:
		part.tick(delta)
	_flow(delta)


## The river rolls this stone: it is not a swap of the player.
func rolls(uid: int) -> bool:
	return river != null and river.rolls(uid)


## Called for every block, every frame, after the board posed it: [offset, rotation, scale], [position, rotation, scale, true] or [].
func pose(P: Dictionary, b, delta: float) -> Array:
	var out: Array = []
	for part in parts:
		var a: Array = part.pose(P, b, 0.0 if still else delta)
		if a.is_empty():
			continue
		if a.size() > 3:
			return a
		out = a if out.is_empty() else [out[0] + a[0], out[1] + a[1], out[2] * a[2]]
	return out


## The block left the board: true when a curse already shows how it goes.
func take(uid: int, P: Dictionary) -> bool:
	for part in parts:
		if part.take(uid, P):
			undress(P)
			P.mi.visible = false
			game.free_mis.append(P.mi)
			return true
	undress(P)
	return false


## What is going on, for the debug scenes.
func looks() -> Array:
	var out: Array = []
	for part in parts:
		out.append_array(part.looks())
	out.sort()
	return out


# =====================================================================================================
# The block itself
# =====================================================================================================

func skin(sym: String, mode: int) -> ShaderMaterial:
	var id := "%s_%d" % [sym, mode]
	if not _skins.has(id):
		var m := ShaderMaterial.new()
		m.shader = STONE
		for pn in ["albedo_tex", "normal_tex", "noise_tex"]:
			m.set_shader_parameter(pn, game.mats[sym].get_shader_parameter(pn))
		m.set_shader_parameter("mode", mode)
		var l := ShaderMaterial.new()
		l.shader = LINE
		l.set_shader_parameter("mode", mode)
		l.set_shader_parameter("noise_tex", game.STONE_NOISE)
		m.next_pass = l
		_skins[id] = m
	return _skins[id]


func plain(P: Dictionary) -> bool:
	return String(P.key) in game.NAMES


func dress(P: Dictionary, mode: int) -> void:
	var m := skin(P.key, mode)
	P.sobek_mat = true
	if P.mi.material_override != m:
		P.mi.material_override = m


func undress(P: Dictionary) -> void:
	if P.has("sobek_mat"):
		P.erase("sobek_mat")
		P.mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		P.mi.material_override = game.mats[P.key]
		game._ipc.erase(P.mi.get_instance_id())       # the two shaders keep different things in the same places
		for p in ["flash", "heat", "glow", "hover", "dim", "gilded", "wild", "crack", "dissolve"]:
			game._ip(P.mi, p, 0.0)


## A stone carried in front of the others leaves no shadow on the ground: what cast it is kept, and casts again when it is back.
func shade(P: Dictionary, on: bool) -> void:
	if on == not P.has("sobek_shade"):
		return
	if on:
		for m in P.sobek_shade:
			if is_instance_valid(m):
				m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		P.erase("sobek_shade")
		return
	P.sobek_shade = []
	for m in [P.mi] + P.mi.find_children("*", "GeometryInstance3D", true, false):
		if m is GeometryInstance3D and m.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON:
			m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			P.sobek_shade.append(m)


func piece_of(uid: int):
	return game.pieces.get(uid)


func block(cell: Vector2i):
	if cell.x < 0 or cell.x >= Board.COLS or cell.y < 0 or cell.y >= Board.ROWS:
		return null
	return game.board.grid[cell.y][cell.x]


func board_pos(cell: Vector2i) -> Vector3:
	var xy: Vector2 = game._cell_xy(cell)
	return Vector3(xy.x, xy.y, game.Z_PIECE)


## The point that hides `p` from the camera at another depth: what is drawn there is seen exactly over it.
func over(p: Vector3, z: float) -> Vector3:
	var k := nearer(z) / nearer(p.z)
	return Vector3(3.0 + (p.x - 3.0) * k, game.EYE_Y + (p.y - game.EYE_Y) * k, z)


func nearer(z: float) -> float:
	return (game.CAM_D + game.Z_MAP - z) / (game.CAM_D + game.Z_MAP - game.Z_PIECE)


func portrait() -> Vector3:
	return game._coin_fx_world(game.boss._portrait_px() + Vector2(0, 24)) if game.boss != null else Vector3(3.8, 0.4, 0.8)


func calm() -> float:
	return 0.35 if Settings.reduce_motion() else 1.0


# =====================================================================================================
# The curves of the films
# =====================================================================================================

static func ease01(t: float, a: float, b: float) -> float:
	return smoothstep(a, b, t)


static func bump(t: float, c: float, w: float) -> float:
	return exp(-pow((t - c) / w, 2.0))


## Smooth curve through [t, value] keys without overshoot between them, the same of the films (kit3.py, spl).
static func spl(keys: Array, t: float) -> float:
	var n := keys.size()
	if t <= keys[0][0]:
		return keys[0][1]
	if t >= keys[n - 1][0]:
		return keys[n - 1][1]
	var i := 0
	while i < n - 2 and t > keys[i + 1][0]:
		i += 1
	var h: float = keys[i + 1][0] - keys[i][0]
	var u: float = (t - keys[i][0]) / h
	var m0 := _slope(keys, i)
	var m1 := _slope(keys, i + 1)
	return keys[i][1] * (2.0 * u * u * u - 3.0 * u * u + 1.0) + m0 * h * (u * u * u - 2.0 * u * u + u) \
		+ keys[i + 1][1] * (3.0 * u * u - 2.0 * u * u * u) + m1 * h * (u * u * u - u * u)


static func _slope(k: Array, i: int) -> float:
	if i <= 0 or i >= k.size() - 1:
		return 0.0
	var h0: float = k[i][0] - k[i - 1][0]
	var h1: float = k[i + 1][0] - k[i][0]
	var d0: float = (k[i][1] - k[i - 1][1]) / h0
	var d1: float = (k[i + 1][1] - k[i][1]) / h1
	if d0 * d1 <= 0.0:
		return 0.0
	var w1 := 2.0 * h1 + h0
	var w2 := h1 + 2.0 * h0
	return (w1 + w2) / (w1 / d0 + w2 / d1)


# =====================================================================================================
# Water in flight
# =====================================================================================================

## A body of water at depth z: fill() gives it its drops every frame, in the plane where it is drawn.
func liquid(z: float, prio := 4) -> MeshInstance3D:
	var n: MeshInstance3D
	if _liquids.is_empty():
		n = MeshInstance3D.new()
		n.mesh = QuadMesh.new()
		n.mesh.size = Vector2.ONE
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var m := ShaderMaterial.new()
		m.shader = LIQUID
		m.set_shader_parameter("noise_tex", game.STONE_NOISE)
		n.material_override = m
		add_child(n)
	else:
		n = _liquids.pop_back()
	n.position = Vector3(0, 0, z)
	n.material_override.render_priority = prio
	n.visible = false
	for p in [["melt", 0.10], ["round_to", 0.24], ["body", 0.30], ["torn", 0.0], ["ink", 0.0], ["foam", 0.0], ["flow", Vector2(0, 2)]]:
		n.material_override.set_shader_parameter(p[0], p[1])
	return n


func free_liquid(n: MeshInstance3D) -> void:
	if n != null:
		n.visible = false
		_liquids.append(n)


## drops: Vector3(x, y, radius), or Vector4 with 1 at the end = joined to the next one as a rope; where they are seen on the board; the body is drawn at its own depth, exactly over that.
func fill(n: MeshInstance3D, drops: Array) -> void:
	var z: float = n.position.z
	var k := nearer(z)
	var arr := PackedVector4Array()
	var box := Rect2()
	for d in drops:
		if d.z < 0.006 or arr.size() >= 24:
			continue
		var p: Vector3 = over(Vector3(d.x, d.y, game.Z_PIECE), z)
		var r: float = d.z * k
		var q := Rect2(p.x - r - 0.2, p.y - r - 0.2, 2.0 * r + 0.4, 2.0 * r + 0.4)
		box = q if arr.is_empty() else box.merge(q)
		arr.append(Vector4(p.x, p.y, r, d.w if d is Vector4 else 0.0))
	n.visible = not arr.is_empty()
	if arr.is_empty():
		return
	var count := arr.size()
	arr.resize(24)
	n.material_override.set_shader_parameter("drops", arr)
	n.material_override.set_shader_parameter("count", count)
	n.position = Vector3(box.get_center().x, box.get_center().y, z)
	n.scale = Vector3(box.size.x, box.size.y, 1.0)


# =====================================================================================================
# Drops, bubbles, rings, dust
# =====================================================================================================

func drop(kind: int, p: Vector3, v: Vector3, size: float, life: float, o := {}) -> void:
	if _drops.size() >= MAX_DROPS:
		return
	var d := {"k": kind, "p": p, "v": v, "s": size, "life": life, "t": -float(o.get("wait", 0.0)), "g": 0.0, "a": 1.0, "grow": 0.0, "seed": randf(),
		"hang": 0.0, "sway": 0.0, "flat": 1.0, "top": INF, "low": -INF}
	d.merge(o, true)
	_drops.append(d)


func _flow(delta: float) -> void:
	var n := 0
	var i := 0
	while i < _drops.size():
		var d: Dictionary = _drops[i]
		d.t += delta
		if d.t >= d.life or (d.p.y > d.top):
			_drops.remove_at(i)
			continue
		i += 1
		if d.t < 0.0:
			continue
		if d.t >= d.hang:
			d.v.y -= d.g * delta
			d.p += d.v * delta
		var u: float = d.t / d.life
		var s: float = d.s
		var turn := 0.0
		var w := s
		var h: float = s * d.flat
		var a: float = d.a
		match d.k:
			DROP:
				var fast: float = clampf(Vector2(d.v.x, d.v.y).length() * 0.10, 0.0, 0.7)
				var k: float = smoothstep(0.0, 0.03, d.t) * (1.0 - smoothstep(0.75, 1.0, u))
				w = s * k / sqrt(1.0 + fast)
				h = s * k * (1.0 + fast)
				turn = atan2(d.v.x, -d.v.y) if d.t >= d.hang else 0.0       # the round end goes first
			CLEAR:                           # a drop of his spells: glass, with its contour of ink
				var st := clampf(1.0 + Vector2(d.v.x, d.v.y).length() * 0.025, 1.0, 1.4)
				var k: float = clampf(d.t / 0.04, 0.0, 1.0) * (1.0 - smoothstep(0.85, 1.0, u))
				if d.v.y < 0.0:
					k *= smoothstep(float(d.low) - 0.3, float(d.low) + 0.3, d.p.y)
				w = s * k / sqrt(st)
				h = s * k * st * 1.05
				turn = atan2(-d.v.x, d.v.y)
			BUBBLE:
				var k := clampf(d.t / 0.08, 0.0, 1.0)
				var wob := 1.0 + 0.08 * sin(d.t * 30.0 + d.seed * 6.0)
				w = s * k * wob
				h = s * k / wob
			RING:
				var g := 0.30 + 0.75 * (1.0 - (1.0 - u) * (1.0 - u))
				w *= g
				h *= g
				a *= pow(1.0 - u, 1.2)
			DUST:
				var g := 0.45 + 0.55 * (1.0 - pow(1.0 - u, 3.0))
				w *= g
				h *= g
				a *= pow(1.0 - u, 0.8)
		var at: Vector3 = d.p + Vector3(d.sway * sin(d.t * 9.0 + d.seed * 6.0) * clampf(d.t * 5.0, 0.0, 1.0), 0, 0)
		_mm.set_instance_transform(n, Transform3D(Basis(Vector3(0, 0, 1), turn).scaled_local(Vector3(w * 2.0, h * 2.0, 1.0)), at))
		_mm.set_instance_custom_data(n, Color(float(d.k), a, d.seed, u))
		n += 1
	_mm.visible_instance_count = n


## Chips of stone and grains, with the particles of the game.
func chips(at: Vector3, n: int, v: float, colors: Array, size := 0.09) -> void:
	for i in n:
		var a := TAU * randf()
		game._seal_chip(at + Vector3(cos(a), sin(a), 0.0) * 0.30, Vector3(cos(a) * v * randf_range(0.5, 1.2), sin(a) * v * randf_range(0.5, 1.2) + 0.9, randf_range(0.5, 1.8)),
			randf_range(0.35, 0.65), size * randf_range(0.6, 1.4), (colors[randi() % colors.size()] as Color).srgb_to_linear())
