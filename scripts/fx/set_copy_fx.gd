extends Node3D
## Set, spell 1: the mallet beats a block, the sound opens in a ring and the four diagonal blocks turn into copies.
## Look A "Pele e areia": the board answers like a skin; the wave shakes the paint of the diagonal blocks loose and it settles as the
## new symbol. Look B "Aro e giro": the rim of the drum jumps out as a ring and knocks the diagonal blocks over; they land as copies.
## At Lv.3 the X lights up once the copies are done and goes off from the middle outwards.

const RAISE := 0.21                     # s the mallet is up
const HIT := 0.30                       # s from the cast to the hit
const SECOND := 0.13                    # s between two blocks of one cast
const WAVE := 4.3                       # cells per second of the ring of sound
const FLIP := 0.46                      # s a block takes to turn over (look B)
const X_HOLD := 0.13                    # s the finished X stands lit before it goes (Lv.3)
const X_OPEN := 0.30                    # s a block of the X is already opening before the board lets go of it
const CHANGE := 0.24                    # s from the hit until the first neighbour changes (look A): the ring has gone by
const CHANGE_TIME := 0.52               # s its new paint takes to cross the face
const LEN := 2.31                       # the mallet, from the middle of its head to the end of the stick

var fx
var game
var look := 0
var strikes: Array = []                 # {uid, at, t, mirror, n, done, smear}
var turning := {}                       # uid of a new copy -> {strike, from, dist, ang, landed}
var gone := {}                          # uid of the block a copy replaced
var xs := {}                            # uid -> {t, order} blocks of the X of Lv.3
var _t := 0.0
var _x_from := -1.0                     # time the X lights up
var _x_to := -1.0
var _notes: Array = []                  # points and banner of the X, held until it goes
var _landing := false                   # the rules are answering the mallet right now
var _kept: Array = []                   # the blow of the combo and its gain, played when the X goes
var held_points := 0                    # points of the X the counter does not show yet
var _mallet_mesh: Mesh
var _mallet_mat: StandardMaterial3D
var _smear_mat: ShaderMaterial


func setup() -> void:
	_mallet_mesh = fx.mesh_of("res://assets/art/set_fx/mallet.glb")
	_mallet_mat = StandardMaterial3D.new()
	_mallet_mat.albedo_texture = load("res://assets/art/set_fx/mallet_albedo.png")
	_mallet_mat.roughness = 0.85
	_mallet_mat.emission_enabled = true
	_mallet_mat.emission_texture = _mallet_mat.albedo_texture
	_mallet_mat.emission = Color.WHITE
	_mallet_mat.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
	_mallet_mat.emission_energy_multiplier = 0.22
	_mallet_mat.next_pass = game.mats["sun"].next_pass   # the same ink line as the blocks
	_smear_mat = ShaderMaterial.new()
	_smear_mat.shader = preload("res://scripts/fx/set_smear.gdshader")
	_smear_mat.set_shader_parameter("streak", fx.T_STREAK)


## Starts the cast: the card is paid now, the board answers when the mallet lands. False = nothing to hit, the game deals with it.
func cast(picks: Array) -> bool:
	var ok: Array = picks.filter(func(c): return game.board.can_copy_beat_target(c))
	if ok.is_empty() or not strikes.is_empty():
		return false
	game.spells.commit_aim("copy_beat")
	game._end_aim_ui()
	game._spell_was_cast()
	for i in ok.size():
		var c: Vector2i = ok[i]
		var n := MeshInstance3D.new()
		n.mesh = _mallet_mesh
		n.material_override = _mallet_mat
		n.visible = false
		add_child(n)
		strikes.append({"uid": int(game.board.grid[c.y][c.x].uid), "at": fx.board_pos(c), "t": -HIT - i * SECOND, "side": -1.0 if c.x >= 3 else 1.0,
			"n": n, "done": false, "smear": null})
	return true


func casting() -> bool:
	return not strikes.is_empty()


func _cell_of(uid: int) -> Vector2i:
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = game.board.grid[r][c]
			if b != null and int(b.uid) == uid:
				return Vector2i(c, r)
	return Vector2i(-1, -1)


func tick(delta: float) -> void:
	_t += delta
	if _t >= _x_to and not (_notes.is_empty() and _kept.is_empty() and held_points == 0):
		held_points = 0
		for n in _notes:
			if is_instance_valid(n):
				n.visible = true
				n.process_mode = Node.PROCESS_MODE_INHERIT
		_notes.clear()
		var due := _kept.duplicate()
		_kept.clear()
		for f in due:
			f.call()
	if strikes.is_empty():
		return
	for i in strikes.size():
		var S: Dictionary = strikes[i]
		S.t += delta
		var P = fx.piece_of(S.uid)
		if P != null:
			S.at = Vector3(P.pos.x, P.pos.y, game.Z_PIECE)
		if S.t >= 0.0 and not S.done:
			S.done = true
			if i == 0:
				_land()
			_hit(S, i)
		_pose_mallet(S)
	if strikes.all(func(s): return s.t > 2.4):
		for S in strikes:
			S.n.queue_free()
		strikes.clear()
		turning.clear()
		xs.clear()
		_x_from = -1.0
		gone.clear()


## The combo of an X is counted by the rules when the mallet lands, but seen when the X goes: true = it waits.
func keeps(f: Callable) -> bool:
	if _landing:
		_kept.append(f)
	return _landing


## The rules happen at the first hit: the copies are new blocks, so the old ones are remembered to be painted over.
func _land() -> void:
	var cells: Array = []
	var pick_strike: Array = []
	for i in strikes.size():
		var S: Dictionary = strikes[i]
		var c: Vector2i = _cell_of(S.uid)
		if c.x < 0 or not game.board.can_copy_beat_target(c):
			continue
		cells.append(c)
		pick_strike.append(i)
	if cells.is_empty():
		game.spells.refund_paid("copy_beat")
		return
	var before := {}
	for c in cells:
		for d in [Vector2i(-1, -1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(1, 1)]:
			var q: Vector2i = c + d
			if q.x >= 0 and q.x < Board.COLS and q.y >= 0 and q.y < Board.ROWS and game.board.grid[q.y][q.x] != null:
				before[q] = int(game.board.grid[q.y][q.x].uid)
	var shown: Array = game.popups.get_children() + game.callouts.get_children()
	var had: int = game.score
	_landing = true
	var res: Dictionary = game.spells.cast_copy_beat(game.board, cells)
	_landing = false
	held_points = game.score - had
	_notes.clear()
	for n in game.popups.get_children() + game.callouts.get_children():   # the points of the X are read when it goes, not at the hit
		if not shown.has(n):
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED                   # its tween waits with it
			_notes.append(n)
	for q in res.get("copied", []):
		var P = fx.piece_of(before.get(q, -1))
		var b = game.board.grid[q.y][q.x]
		var src: Vector2i = Vector2i(-1, -1)
		var who := 0
		for i in cells.size():
			if absi(cells[i].x - q.x) == 1 and absi(cells[i].y - q.y) == 1:
				src = cells[i]
				who = pick_strike[i]
		if P == null or b == null or not fx.plain(P.key) or String(b.sp) != "" or int(b.get("drum", 0)) > 0:
			continue   # a special block breaks as it always does and the copy grows in its place
		gone[before[q]] = true
		var d := Vector2(src.x - q.x, q.y - src.y)
		turning[int(b.uid)] = {"strike": who, "from": P.key, "ang": fposmod(d.angle(), TAU), "landed": false}
	_light_x(res, cells)


## Lv.3: the X waits for the copies to be read, lights up and goes from the middle outwards.
func _light_x(res: Dictionary, cells: Array) -> void:
	var diag: Array = res.get("diagonal", [])
	if diag.is_empty():
		return
	_x_from = _t + (CHANGE + CHANGE_TIME + 0.10 if look == 0 else 0.72) + (cells.size() - 1) * SECOND
	_x_to = _x_from + X_HOLD
	var plan := {}
	for q in diag:
		var far := 9
		for c in cells:
			far = mini(far, maxi(absi(c.x - q.x), absi(c.y - q.y)))
		var b = game.board.grid[q.y][q.x]
		if b == null:
			continue
		var at := _x_to - _t + far * 0.075 + X_OPEN
		plan[q] = {"style": 0, "delay": at}
		xs[int(b.uid)] = {"at": _t + at - X_OPEN, "far": far, "open": false}
	game._apply_plan(plan)


func _hit(S: Dictionary, i: int) -> void:
	var at: Vector3 = S.at + Vector3(0, 0, fx.FACE_Z + 0.06)
	fx.mallet_hit.emit(_cell_of(S.uid), i)
	game._shake(0.20)
	game._hitstop(0.045)
	Settings.haptic(32, 0.6)
	var P = fx.piece_of(S.uid)
	var own: Color = fx.paint(P.key) if P != null else fx.SKIN
	if look == 0:
		fx.ripple(at + Vector3(0, 0, 0.55), 0.30, 0.30 + WAVE * 0.46, 0.46, 2, 0.34, 1.0)
		fx.grains(at, 16, 2.6, 4.2, [fx.SKIN, fx.SKIN, own], 0.34, 0.8, 0.07)
	else:
		fx.hoop(at + Vector3(0, 0, 0.45), 0.42, 2.35, 0.62, 1.15)
		fx.chips(at, 10, 3.0, [fx.ZIG, fx.SKIN, fx.WOOD, own], 0.10)
		fx.grains(at, 12, 2.0, 3.6, [fx.SKIN, own], 0.34, 0.8, 0.07)


## The mallet swings around the hand that holds it: down from the side, lands on the face, bounces, leaves.
func _pose_mallet(S: Dictionary) -> void:
	var n: MeshInstance3D = S.n
	var t: float = S.t + HIT
	if t < 0.0 or S.t > 0.42:
		n.visible = false
		return
	n.visible = true
	var up := 0.0        # 0 on the block, 1 raised
	var z := 0.0
	var size := 1.0
	var away := 0.0      # 0..1 pulled back by the arm once it bounced
	if t < RAISE:
		var k := t / RAISE
		size = smoothstep(0.0, 0.45, k)
		up = 0.72 + 0.28 * sin(k * PI * 0.5)
		z = 1.0
	elif S.t < 0.0:
		var k := (t - RAISE) / (HIT - RAISE)
		up = 1.0 - k * k
		z = up
	else:
		var k: float = S.t / 0.42
		up = 0.30 * sin(minf(1.0, k * 1.5) * PI * 0.5) + 0.25 * k * k
		if S.t < 0.05:
			up = 0.0
		z = up * 2.0
		away = smoothstep(0.42, 1.0, k)
		size = 1.0 - smoothstep(0.70, 1.0, k)
	var m := 0.92
	var side: float = S.side
	var hit_at: Vector3 = S.at + Vector3(0, 0, fx.FACE_Z + 0.38 * m)
	var dir := Vector3(0.66, 0.60, 0.44).normalized()
	var hand := hit_at + dir * LEN * m + Vector3(0, 0, 0.0)
	var d := dir.rotated(Vector3(0, 0, 1), -up * 1.05)
	var head := hand - d * LEN * m + Vector3(0, 0, 0.7 * z)
	d = (hand - head).normalized()
	head += Vector3(1.7, 1.3, 1.5) * away * away
	if side < 0.0:
		d.x = -d.x
		head.x = 2.0 * S.at.x - head.x
	var y := d
	var x := y.cross(Vector3(0, 0, 1)).normalized()
	n.transform = Transform3D(Basis(x, y, x.cross(y)).scaled(Vector3.ONE * maxf(0.001, m * size)), head)
	if S.t >= -0.05 and S.smear == null:
		_smear(S, hand, dir, m, side)
	if S.smear != null and is_instance_valid(S.smear):
		var k := clampf((S.t + 0.05) / 0.05, 0.0, 1.0)
		S.smear.set_instance_shader_parameter("head", k)
		S.smear.set_instance_shader_parameter("tail", clampf((S.t + 0.02) / 0.16, 0.0, 1.0))


func _smear(S: Dictionary, hand: Vector3, dir: Vector3, m: float, side: float) -> void:
	var pts := PackedVector3Array()
	for i in 15:
		var up := 1.0 - float(i) / 14.0
		var p := hand - dir.rotated(Vector3(0, 0, 1), -up * 1.0) * LEN * m + Vector3(0, 0, 0.7 * up - 0.1)
		if side < 0.0:
			p.x = 2.0 * S.at.x - p.x
		pts.append(p)
	S.smear = fx.ribbon(pts, func(u: float) -> float: return 0.12 + 0.24 * u, _smear_mat)
	fx.free_after(S.smear, 0.35)


func busy(uid: int) -> bool:
	return xs.has(uid) or (turning.has(uid) and not turning[uid].landed)


## Every block near a hit feels the wave; the copies turn; the X lights up.
func pose(P: Dictionary, b, _delta: float) -> Array:
	if strikes.is_empty():
		return []
	var uid := int(b.uid)
	var mi: MeshInstance3D = P.mi
	var off := Vector3.ZERO
	var rot := Vector3.ZERO
	var sc := Vector3.ONE
	for S in strikes:
		if S.uid == uid:
			if S.t >= 0.0 and S.t < 0.5:   # the struck block: pressed flat, then rings
				var q: float = exp(-S.t * 9.0) * cos(S.t * 34.0)
				sc *= Vector3(1.0 + 0.17 * q, 1.0 - 0.15 * q, 1.0 - 0.25 * q)
				off.z -= 0.10 * q
				game._ip(mi, "flash", 0.65 * exp(-S.t * 26.0) * Settings.flash_scale())
			continue
		if S.t < 0.0 or S.t > 0.95:
			continue
		var to := Vector2(P.pos.x - S.at.x, P.pos.y - S.at.y)
		var far := to.length()
		if far > 3.0:
			continue
		var w: float = (0.30 + WAVE * S.t - far) * 2.6
		var lift := exp(-w * w) * (1.0 - far / 3.4)
		off += Vector3(to.x, to.y, 0.0) / far * lift * 0.05
		off.z += lift * 0.22
		sc *= 1.0 + lift * 0.07
	var T = turning.get(uid)
	if T != null:
		P.born = 0.0
		var S: Dictionary = strikes[T.strike]
		var r: Array = _pose_paint(P, T, S) if look == 0 else _pose_flip(P, T, S)
		off += r[0]
		rot += r[1]
		sc *= r[2]
	var X = xs.get(uid)
	if X != null:
		if _t >= X.at and fx.plain(P.key):
			_open_x(P, X, float(b.timer) + game.board.hang_time)
			mi.visible = false
			return [Vector3.ZERO, Vector3.ZERO, Vector3.ONE]
		if _t >= _x_from:
			var k := clampf((_t - _x_from) / 0.10, 0.0, 1.0)
			game._ip(mi, "heat", 0.55 + 0.45 * k)
			var left: float = X.at - _t
			sc *= 1.0 + 0.10 * k + 0.08 * exp(-maxf(0.0, left) * 22.0)
			off.z += 0.18 * k
		else:
			game._ip(mi, "heat", 0.0)
	elif _x_from >= 0.0 and _t >= _x_from:
		game._ip(mi, "dim", maxf(0.0, 0.50 * minf(1.0, (_t - _x_from) / 0.10) * (1.0 - smoothstep(0.25, 0.5, _t - _x_to))))
	return [off, rot, sc]


## Look A: once the ring has gone by, the new paint crosses the face from the corner of the struck block, and the block rises to be
## seen while it changes, then sits down as the copy.
func _pose_paint(P: Dictionary, T: Dictionary, S: Dictionary) -> Array:
	var t: float = S.t - CHANGE
	var k := clampf(t / CHANGE_TIME, 0.0, 1.0)
	if k >= 1.0:
		if not T.landed:
			T.landed = true
			fx.copy_landed.emit(P.cell)
			if P.has("set_mat"):   # only once: from here on the look of a musical copy is rhythm's, and it must stay on
				P.erase("set_mat")
				P.mi.material_override = game.mats[P.key]
		var s := t - CHANGE_TIME
		var q := exp(-s * 13.0) * cos(s * 36.0)
		return [Vector3(0, 0, -0.05 * q), Vector3.ZERO, Vector3(1.0 + 0.10 * q, 1.0 - 0.09 * q, 1.0)]
	var up := smoothstep(0.0, 0.18, k) * (1.0 - smoothstep(0.82, 1.0, k))
	fx.wear(P, 0, 0, k, 0.0, T.ang, 0.0, T.from)
	if k > 0.05 and k < 0.80 and randf() < 0.40:
		var d := Vector2(-cos(T.ang), -sin(T.ang))
		var at := Vector3(P.pos.x, P.pos.y, P.pos.z + fx.FACE_Z + 0.05) + Vector3(d.x, d.y, 0.0) * (k * 2.0 - 0.97) * 0.45 + Vector3(-d.y, d.x, 0.0) * randf_range(-0.42, 0.42)
		if game.sand_grains.size() < game.MAX_SAND_GRAINS:
			var c: Color = fx._flat([fx.paint(T.from), fx.paint(P.key), fx.SKIN])
			game.sand_grains.append({"p": at, "v": Vector3(d.x * 1.2, d.y * 1.2 + randf_range(0.6, 2.0), randf_range(0.4, 1.4)), "life": 0.40, "max": 0.40, "s": randf_range(0.05, 0.09), "c": c})
	return [Vector3(0, 0, 0.30 * up), Vector3(0, 0, 0.045 * sin(t * 40.0) * up), Vector3.ONE * (1.0 + 0.11 * up)]


## Look B: knocked over the axis across the diagonal; the new face comes up on the other side and slams down.
func _pose_flip(P: Dictionary, T: Dictionary, S: Dictionary) -> Array:
	var t: float = S.t - (1.414 - 0.62) / 4.9
	var mi: MeshInstance3D = P.mi
	if t < 0.0:
		_wear_old(P, T)
		return [Vector3.ZERO, Vector3.ZERO, Vector3.ONE]
	var k := clampf(t / FLIP, 0.0, 1.0)
	var out := Vector3(-cos(T.ang), -sin(T.ang), 0.0)
	if k < 1.0:
		var a := k * k * (3.0 - 2.0 * k) * PI
		var old := a < PI * 0.5
		if old:
			_wear_old(P, T)
		elif P.has("set_mat"):
			P.erase("set_mat")
			mi.material_override = game.mats[P.key]
		var turn := a if old else a - PI
		var up := 4.0 * k * (1.0 - k)
		var axis := Vector3(0, 0, 1).cross(out)
		return [Vector3(0.0, 0.16 * up, 0.85 * up) + out * 0.10 * up, Basis(axis, turn).get_euler(), Vector3.ONE * (1.0 + 0.14 * up)]
	if not T.landed:
		T.landed = true
		fx.copy_landed.emit(P.cell)
		var at := Vector3(P.pos.x, P.pos.y, P.pos.z + 0.10)
		fx.chips(at, 6, 1.8, [fx.paint(T.from), fx.SKIN, fx.WOOD], 0.08)
		fx.grains(at, 9, 1.4, 2.4, [fx.SKIN, Color("a8703c")], 0.42, 0.3, 0.06)
		game._shake(0.03)
	var s := t - FLIP
	var q := exp(-s * 13.0) * cos(s * 36.0)
	return [Vector3(0, 0, -0.05 * q), Vector3.ZERO, Vector3(1.0 + 0.13 * q, 1.0 - 0.12 * q, 1.0)]


func _wear_old(P: Dictionary, T: Dictionary) -> void:
	fx.wear(P, 0, 0, 0.0, 0.0, T.ang, 0.0, T.from)


func take(uid: int, P: Dictionary) -> bool:
	if gone.erase(uid):
		return true
	var X = xs.get(uid)
	if X == null or not fx.plain(P.key):
		return false
	xs.erase(uid)
	game.break_plan.erase(P.cell)
	game._sfx("shatter", randf_range(0.9, 1.15), -9.0, 0.05)
	_open_x(P, X, game.board.hang_time)
	return true


func _open_x(P: Dictionary, X: Dictionary, room: float) -> void:
	if X.open:
		return
	X.open = true
	fx.drum.burst(0 if look == 0 else 3, P, room)
	if X.far == 0:
		game._shake(0.18)   # no ring here: it would hide the blocks that break
