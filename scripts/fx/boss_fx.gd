extends "res://scripts/fx/vfx_kit.gd"
## Board side of a boss fight (GDD §8.4): the comets between the portraits and the board, the fire of the burning blocks and
## of the blue mummies, the linen of a wrapped row and the red embers of the third curse. The rules live in
## scripts/board.gd (boss curses); this node only reads them.

const FLAME_SHADER = preload("res://scripts/fx/boss_flame.gdshader")
const LINEN_SHADER = preload("res://scripts/fx/boss_linen.gdshader")
const BLUE_GRAD := [Color("050b3a"), Color("1746d8"), Color("4fb4ff"), Color("e6f8ff")]
const RED_GRAD := [Color("2a0505"), Color("9a1f16"), Color("ff5a34"), Color("ffe0c0")]
const LINEN_COLS := [Color(0.86, 0.79, 0.64), Color(0.66, 0.56, 0.42), Color(0.42, 0.33, 0.25)]
const RED_LINEN := [Color("8e2a22"), Color("b23a2a"), Color("5c1712")]
const MAX_FLAMES := 48
const MAX_LINEN := 36
const SWEEP := 0.26          # s for the linen to cross the well
const TEAR := 0.34           # s for the linen to burn away
const STILL := [Vector3.ZERO, 0.0, 1.0]

var game
var shots: Array = []        # {from, to, block, t, dur, side, kind, power, cb}
var strips := {}             # uid of a wrapped block -> {t, out, seed, tug, pos, hit}
var _flame_mm: MultiMesh
var _linen_mm: MultiMesh
var _ember := 0.0


func setup(p_game) -> void:
	game = p_game
	_flame_mm = _instances(FLAME_SHADER, MAX_FLAMES)
	_linen_mm = _instances(LINEN_SHADER, MAX_LINEN)


func _instances(sh: Shader, n: int) -> MultiMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var m := ShaderMaterial.new()
	m.shader = sh
	m.set_shader_parameter("noise_tex", T_EROSION)
	q.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	return mm


func clear() -> void:
	shots.clear()
	strips.clear()


## A comet from `from` to a point or to a block (followed while it moves); `cb` runs when it lands.
func shoot(from: Vector3, to, dur: float, kind: String, power: float, cb: Callable, delay := 0.0) -> void:
	shots.append({"from": from, "to": to if to is Vector3 else Vector3.ZERO, "block": null if to is Vector3 else to,
		"t": -delay, "dur": dur, "side": randf_range(-1.0, 1.0), "kind": kind, "power": power, "cb": cb, "last": from})


func block_pos(b) -> Vector3:
	var P = game.pieces.get(b.uid) if b != null else null
	return P.pos if P != null and P.has("pos") else Vector3(3.0, -6.0, 0.3)


func ring(at: Vector3, grad: Array, size: float, dur := 0.34) -> void:
	var mi := quad(Vector2.ONE * size, material(T_RING, grad, {"mask_boost": 1.3}), at + Vector3(0, 0, 0.45))
	mi.scale = Vector3.ONE * 0.25
	anim(dur, func(k: float) -> void:
		if is_instance_valid(mi):
			mi.scale = Vector3.ONE * lerpf(0.25, 1.0, k)
			setp(mi, "intensity", (1.0 - k) * 1.5 * maxf(0.4, Settings.flash_scale())))
	free_after(mi, dur + 0.05)


func sparks(at: Vector3, col: Color, n: int, power: float) -> void:
	for i in n:
		var a := TAU * (float(i) + randf()) / float(n)
		game._spark(at + Vector3(0, 0, 0.35), col, Vector3(cos(a), sin(a), 0.25) * randf_range(1.4, 3.6) * power,
			randf_range(0.28, 0.55), randf_range(0.11, 0.22))


func _process(delta: float) -> void:
	if game == null or game.paused:
		return
	_update_shots(delta)
	_update_embers(delta)
	_draw_flames()
	_draw_linen(delta)


func _update_shots(delta: float) -> void:
	var i := 0
	while i < shots.size():
		var s: Dictionary = shots[i]
		s.t = float(s.t) + delta
		if float(s.t) < 0.0:
			i += 1
			continue
		if s.block != null:
			s.to = block_pos(s.block)
		var u := clampf(float(s.t) / float(s.dur), 0.0, 1.0)
		var k := u * u * (1.6 - 0.6 * u)   # it leaves slowly and arrives fast
		var from: Vector3 = s.from
		var to: Vector3 = s.to
		var d := to - from
		var mid := from + d * 0.4 + Vector3(-d.y, d.x, 0.0) * 0.22 * float(s.side) + Vector3(0, 0, 0.9)
		s.at = from.lerp(mid, k).lerp(mid.lerp(to, k), k)
		var col: Color = _shot_col(String(s.kind))
		var steps := clampi(int((s.at as Vector3).distance_to(s.last) / 0.11), 1, 10)
		for j in steps:
			var p: Vector3 = (s.last as Vector3).lerp(s.at, float(j + 1) / float(steps))
			game._spark(p + Vector3(randf_range(-0.05, 0.05), randf_range(-0.05, 0.05), 0.1), col,
				Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), 0.0), 0.26, (0.20 + 0.18 * k) * float(s.power))
			if String(s.kind) == "red":
				_scrap(p, Vector3(randf_range(-0.5, 0.5), randf_range(-0.2, 0.6), 0.2))
		s.last = s.at
		if u >= 1.0:
			shots.remove_at(i)
			(s.cb as Callable).call()
			continue
		i += 1


func _shot_col(kind: String) -> Color:
	match kind:
		"linen":
			return Color(0.95, 0.86, 0.68) * 0.8
		"red":
			return Color(1.0, 0.22, 0.12)
		"hit":
			return Color(1.0, 0.74, 0.30)
	return Color(0.22, 0.52, 1.0)


## Third curse armed: red embers rain slowly from the mouth of the well until the next match.
func _update_embers(delta: float) -> void:
	if game.board == null or not game.board.doom_armed:
		return
	_ember += delta * 30.0
	while _ember >= 1.0:
		_ember -= 1.0
		_scrap(Vector3(randf_range(0.05, 5.95), randf_range(-0.4, 0.5), 0.7), Vector3(randf_range(-0.5, 0.5), randf_range(-0.9, 0.2), 0.0))
		game._spark(Vector3(randf_range(0.05, 5.95), randf_range(-0.6, 0.35), 0.7), Color(1.0, 0.20, 0.10),
			Vector3(randf_range(-0.35, 0.35), randf_range(-1.9, -0.7), 0.0), randf_range(0.6, 1.1), randf_range(0.09, 0.2))


## A shred of the red mummies' linen: solid, so it reads against the sunset.
func _scrap(at: Vector3, v: Vector3) -> void:
	game._seal_chip(at, v, randf_range(0.5, 0.95), randf_range(0.07, 0.15), RED_LINEN[randi() % RED_LINEN.size()])


## Extra pose of a cursed block: [offset, tilt, scale]. Called by game_3d._pose_piece for every block of the board.
func pose(P: Dictionary, b, delta: float) -> Array:
	var burning: bool = float(b.scorch) > 0.0
	var fire: bool = bool(b.get("fire", false))
	var tied: bool = float(b.bound) > 0.0
	var forge := float(P.get("forge", 0.0))
	if not (burning or fire or tied or forge > 0.0):
		return STILL
	var off := Vector3.ZERO
	var tilt := 0.0
	var sc := 1.0
	var calm := 0.35 if Settings.reduce_motion() else 1.0
	if burning:
		# the shiver grows and the block swells: the player reads how much time is left
		var k: float = 1.0 - float(b.scorch) / Board.SCORCH_TIME
		var amp := (0.006 + 0.034 * k * k) * calm
		off.x = sin(game.time * 61.0 + P.phase) * amp
		off.y = cos(game.time * 53.0 + P.phase * 1.7) * amp * 0.7
		tilt = sin(game.time * 47.0 + P.phase) * amp * 1.5
		sc = 1.0 + 0.07 * smoothstep(0.7, 1.0, k) + 0.018 * k * sin(game.time * (8.0 + 18.0 * k))
		if randf() < delta * (7.0 + 24.0 * k):
			game._spark(P.pos + Vector3(randf_range(-0.42, 0.42), randf_range(-0.42, 0.42), 0.32), Color(0.24, 0.56, 1.0),
				Vector3(randf_range(-0.3, 0.3), randf_range(0.7, 1.8), 0.1), randf_range(0.3, 0.6), randf_range(0.09, 0.17))
	if fire:
		var falling: bool = b.fy < 0.0
		if randf() < delta * (70.0 if falling else 10.0):
			game._spark(P.pos + Vector3(randf_range(-0.4, 0.4), randf_range(-0.1, 0.5), 0.3), Color(0.20, 0.50, 1.0),
				Vector3(randf_range(-0.25, 0.25), randf_range(0.8, 2.2), 0.1), randf_range(0.35, 0.7), randf_range(0.10, 0.22))
	if tied:
		var st: Dictionary = strips.get(b.uid, {})
		var tug := float(st.get("tug", 0.0))
		sc = 0.965
		off.x += sin(game.time * 70.0) * 0.045 * tug * calm
	if forge > 0.0:
		P.forge = maxf(0.0, forge - delta)
		var f := float(P.forge) / 0.32
		sc *= 1.0 + 0.24 * f * f * calm
	return [off, tilt, sc]


## The fire closed over the block: a white-hot flash, a punch of scale and cold sparks announce the new metal block.
func forged(cell: Vector2i) -> void:
	var b = game.board.grid[cell.y][cell.x]
	var P = game.pieces.get(b.uid) if b != null else null
	if P == null:
		return
	P.forge = 0.32
	P.freed = 0.12
	ring(P.pos, BLUE_GRAD, 2.1)
	sparks(P.pos, Color(0.70, 0.88, 1.0), 14, 1.0)


func tug_row(cell: Vector2i) -> void:
	for c in Board.COLS:
		var b = game.board.grid[cell.y][c]
		if b != null and strips.has(b.uid):
			strips[b.uid].tug = 1.0 if c == cell.x else 0.55


func _draw_flames() -> void:
	var n := 0
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = game.board.grid[r][c]
			if b == null or b.s == Board.S.CLEAR:
				continue
			var fire: bool = bool(b.get("fire", false))
			if not fire and float(b.scorch) <= 0.0:
				continue
			var P = game.pieces.get(b.uid)
			if P == null or n + 2 > MAX_FLAMES:
				continue
			var power: float = 1.0 if fire else 0.45 + 0.55 * (1.0 - float(b.scorch) / Board.SCORCH_TIME)
			var seed_v := float(P.phase) * 0.37
			# behind the stone: it licks around the silhouette and above it; in front: a low fire at its foot
			n = _flame(n, P.pos + Vector3(0, 0.40, -0.10), Vector2(1.42, 1.90), seed_v, power)
			n = _flame(n, P.pos + Vector3(0, -0.22, 0.33), Vector2(1.04, 0.50), seed_v + 0.5, power * 0.62)
	for s in shots:
		if s.has("at") and String(s.kind) == "blue" and n < MAX_FLAMES:
			var d: Vector3 = (s.to as Vector3) - (s.from as Vector3)
			n = _flame(n, s.at, Vector2(0.85, 1.55) * float(s.power), float(s.side), 1.0, atan2(d.x, -d.y), 1.0)
	_flame_mm.visible_instance_count = n


func _flame(i: int, at: Vector3, size: Vector2, seed_v: float, power: float, ang := 0.0, comet := 0.0) -> int:
	_flame_mm.set_instance_transform(i, Transform3D(Basis(Vector3(0, 0, 1), ang).scaled_local(Vector3(size.x, size.y, 1.0)), at))
	_flame_mm.set_instance_custom_data(i, Color(seed_v, clampf(power, 0.0, 1.0), comet, 0.0))
	return i + 1


func _draw_linen(delta: float) -> void:
	var live := {}
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = game.board.grid[r][c]
			if b == null or float(b.bound) <= 0.0 or b.s == Board.S.CLEAR:
				continue
			live[b.uid] = true
			var p2: Vector2 = game.board.visual_pos(r, c, b) + Vector2(40, 40)
			if not strips.has(b.uid):
				strips[b.uid] = {"t": 0.0, "out": -1.0, "seed": float(r) * 1.37, "tug": 0.0, "hit": false}
			var st: Dictionary = strips[b.uid]
			st.pos = Vector3(p2.x / 80.0, -p2.y / 80.0, 0.60)
			st.x = float(c)
	var n := 0
	for uid in strips.keys():
		var st: Dictionary = strips[uid]
		st.t = float(st.t) + delta
		st.tug = maxf(0.0, float(st.tug) - delta * 4.0)
		if not live.has(uid):
			if float(st.out) < 0.0:
				st.out = 0.0
				for i in 5:
					game._seal_chip(st.pos + Vector3(randf_range(-0.45, 0.45), randf_range(-0.35, 0.35), 0.0),
						Vector3(randf_range(-1.2, 1.2), randf_range(0.2, 1.8), randf_range(0.3, 1.0)), randf_range(0.4, 0.8),
						randf_range(0.06, 0.12), LINEN_COLS[randi() % LINEN_COLS.size()])
			st.out = float(st.out) + delta / TEAR
			if float(st.out) >= 1.0:
				strips.erase(uid)
				continue
		var front := lerpf(6.4, -0.5, clampf(float(st.t) / SWEEP, 0.0, 1.0))
		if not bool(st.hit) and front < float(st.x) + 0.5:
			st.hit = true   # the cloth reaches this block and squeezes it
			var P = game.pieces.get(uid)
			if P != null:
				P.land = 0.28
				P.land_amp = 1.1
		if n < MAX_LINEN:
			_linen_mm.set_instance_transform(n, Transform3D(Basis.IDENTITY, st.pos))
			_linen_mm.set_instance_custom_data(n, Color(front, maxf(0.0, float(st.out)), float(st.seed), float(st.tug)))
			n += 1
	_linen_mm.visible_instance_count = n
