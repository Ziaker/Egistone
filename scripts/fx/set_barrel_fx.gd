extends Node3D
## The drum blocks of Set: the War Barrel (creator's choice, 2026-12-24). The block itself is the drum, its own piece with another shape and
## paint (set_barrel.gdshaderinc), so it falls, swaps and is held like any other block and keeps its symbol and its colour.
##   spell 3    the mallet strikes a block, the stone swells into a barrel and beats low while it waits; the tap presses the skin in, it bursts,
##              the sound reaches the 8 neighbours and the barrel stays torn; a match throws its staves
##   curse 1    the drum of the boss: burnt hide and black wood. An ember runs along its zigzag and arrives with each beat, and one ember goes
##              out on its skin per beat. The blocks around it crack a little deeper each time (set_cracks.gdshaderinc). A tap tears it.
## It only reads the board (`drum`, `war_drum`, `war_drum_t`, `weak`) and its signals; no rule lives here.

const BARREL = preload("res://scripts/fx/set_barrel.gdshader")
const BARREL_LINE = preload("res://scripts/fx/set_barrel_line.gdshader")
const TORN = preload("res://scripts/fx/set_barrel_torn.gdshader")
const TORN_LINE = preload("res://scripts/fx/set_barrel_torn_line.gdshader")
const ART := "res://assets/art/set_fx/"

const EMBER := Color("ff6a24")
const ASH := Color("3a2226")
const HIT_AT := 0.10                    # s from the tap to the skin giving way
const WAVE := 8.5                       # cells per second of the beat
const REACH := 1.62                     # cells: the ring ends on the corners of the 8 neighbours
const SETTLE := deg_to_rad(6.0)         # the torn drum never stands straight again
const CAST_GAP := 0.17                  # s between two drums of one cast
const COMET := 0.34                     # s from the boss to the block
const TAKEN := ["sand", "seal", "mummy", "ink", "metal", "chameleon", "scale"]   # what the beat of a drum breaks
const FLY := 0.66                       # s the staves take to go
const SEEN := 0.082                     # rad: how far from above the drum was seen in the drawing the creator chose. The camera of the board
                                        # looks down on the low rows, up to 18 degrees: there the drum stands up straighter, or its belly
                                        # would hide the foot of the symbol and the wooden rim

## Keys of the shapes, read from the scene of the creator's choice: [s, value]
const TURN := [[0.0, 0.0], [0.24, 1.10], [0.38, 0.97], [0.50, 1.0]]
const TURN_X := [[0.0, 1.10], [0.17, 0.90], [0.32, 1.06], [0.48, 1.0]]
const TURN_Y := [[0.0, 0.82], [0.17, 1.12], [0.32, 0.96], [0.48, 1.0]]
const TURN_Z := [[0.0, 0.0], [0.14, 0.10], [0.32, -0.05], [0.48, 0.0]]
const IDLE_SKIN := [[0.0, 0.0], [0.08, -0.55], [0.17, 0.12], [0.29, -0.75], [0.375, 0.18], [0.54, 0.0]]
const IDLE_SIZE := [[0.0, 1.0], [0.08, 0.955], [0.17, 1.045], [0.29, 0.955], [0.375, 1.06], [0.58, 1.0]]
const IDLE_TILT := [[0.0, 0.0], [0.17, 0.085], [0.375, -0.085], [0.58, 0.0]]
const IDLE_LIT := [[0.0, 0.0], [0.08, 0.0], [0.17, 0.6], [0.29, 0.2], [0.375, 1.0], [0.67, 0.0]]
const TAP_SIZE := [[0.0, 1.0], [0.06, 0.86], [HIT_AT, 1.13], [0.27, 0.94], [0.43, 1.02], [0.60, 1.0]]
const TAP_SKIN := [[0.0, 0.0], [0.05, -1.0], [HIT_AT, 1.0]]
const OPEN := [[0.0, 0.0], [0.16, 1.18], [0.33, 0.90], [0.50, 1.0]]
const TORN_TILT := [[0.0, 0.0], [0.12, 1.9], [0.29, 0.4], [0.46, 1.15], [0.60, 1.0]]
const BEAT_SKIN := [[0.0, 0.95], [0.05, -1.25], [0.15, 0.65], [0.26, -0.35], [0.38, 0.15], [0.50, 0.0]]
const BEAT_SIZE := [[0.0, 1.10], [0.05, 0.86], [0.15, 1.14], [0.27, 0.97], [0.42, 1.0]]

var fx
var game
var drums := {}                         # uid -> {boss, look, t, hit, ...} blocks that are a drum now
var weak := {}                          # uid -> {lv, to, side, wait}
var _waves: Array = []                  # {at, t, boss}
var _whole: Mesh
var _torn: Mesh
var _mats := {}
var _cracked := {}
var _warmed := false
var _pool: Array = []
var _rings: Array = []
var _ring_mat: ShaderMaterial
var _mallets: Array = []                # {S, uid}
var _comets: Array = []
var _wired = null
var _frame := -1
var _hush := {}                         # uid -> s until the sound gets to a negative block that the tap already took
var _born_now := 0


func _load() -> void:
	_whole = fx.mesh_of(ART + "barrel.glb")
	_torn = fx.mesh_of(ART + "barrel_torn.glb")
	_ring_mat = ShaderMaterial.new()
	_ring_mat.shader = fx.CALL
	_ring_mat.set_shader_parameter("lit", Color("ff8a3c"))
	_ring_mat.set_shader_parameter("body_c", Color("b3261a"))
	_ring_mat.set_shader_parameter("shade", Color("1d0608"))


func _wire() -> void:
	if game.board == null or _wired == game.board:
		return
	_wired = game.board
	_wired.set_drum_beat.connect(_on_beat)
	_wired.set_drum_ended.connect(_on_ended)


## Two seconds of waiting are never spent reading files in the middle of a match: called when a drum can appear.
func ready_up() -> void:
	if _whole == null:
		_load()


## Every look a drum and a crack can have, made before the first of them: `boss` = his drums, else the ones of the spell.
func make_all(boss: bool) -> void:
	for sym in game.NAMES:
		_mat(sym, boss, false)
		_mat(sym, boss, true)
		await game._breathe()
	for key in game.meshes:
		if game.mats.has(key):
			_cracked_mat(key)
	await game._breathe()


## Each mesh with what it wears, for the warm-up of the loading.
func pairs() -> Array:
	var boss: bool = game.god_id != "set"
	var out := [[_whole, _mat("sun", boss, false)], [_torn, _mat("sun", boss, true)]]
	for key in game.meshes:
		if game.mats.has(key) and _cracked_mat(key) != null:
			out.append([game.meshes[key], _cracked_mat(key)])
	return out


func tick(delta: float) -> void:
	_wire()
	_born_now = 0
	for w in _waves:
		w.t += delta
	_waves = _waves.filter(func(w): return w.t < 0.6)
	for M in _mallets:
		M.S.t += delta
		var P = fx.piece_of(M.uid)
		if P != null and M.S.t < 0.0:
			M.S.at = Vector3(P.pos.x, P.pos.y, game.Z_PIECE)
		fx.copy._pose_mallet(M.S)
		if M.S.t > 0.45:
			M.S.n.queue_free()
	_mallets = _mallets.filter(func(M): return M.S.t <= 0.45)
	_fly_comets(delta)
	for uid in weak.keys():
		if fx.piece_of(uid) == null:
			weak.erase(uid)
	for uid in drums.keys():
		if fx.piece_of(uid) == null:
			drums.erase(uid)
	for uid in _hush.keys():
		if fx.piece_of(uid) == null:
			_hush.erase(uid)


## What is on the board now, for the debug scenes: "wait", "torn", "boss wait"... and the depth of the cracks of each weakened block.
func looks() -> Array:
	var out := drums.values().map(func(D): return ("boss " if D.boss else "") + String(D.look))
	out.sort()
	return out


func cracks() -> Array:
	return weak.values().map(func(W): return W.lv)


func is_drum(cell: Vector2i) -> bool:
	var b = game.board.grid[cell.y][cell.x]
	return b != null and drums.has(int(b.uid))


# =====================================================================================================
# The block that is a drum
# =====================================================================================================

static func _key(k: Array, t: float) -> float:
	if t <= k[0][0]:
		return k[0][1]
	for i in range(1, k.size()):
		if t < k[i][0]:
			var x: float = (t - k[i - 1][0]) / (k[i][0] - k[i - 1][0])
			return lerpf(k[i - 1][1], k[i][1], x * x * (3.0 - 2.0 * x))
	return k[-1][1]


## [offset, rotation, scale] of a drum, or [] for any other block.
func pose(P: Dictionary, b, delta: float) -> Array:
	var out := _pose(P, b, delta)
	if not out.is_empty() and P.has("bar"):
		var D = drums.get(int(b.uid))
		out[1].x -= (_from_above(P.pos.y) - SEEN) * (clampf(D.turn, 0.0, 1.0) if D != null else 0.0)
	return out


## The angle at which the camera looks down on a block at this height.
func _from_above(y: float) -> float:
	return atan2(game.EYE_Y - y, game.CAM_D + game.Z_MAP - game.Z_PIECE)


func _pose(P: Dictionary, b, _delta: float) -> Array:
	var uid := int(b.uid)
	var D = drums.get(uid)
	var own := int(b.get("drum", 0))
	var war := int(b.get("war_drum", 0))
	if D == null:
		if own <= 0 and war <= 0 or not fx.plain(P.key):
			P.was_stone = true
			return []
		D = _new_drum(P, b, own, war)
	var gone: bool = b.s == Board.S.CLEAR
	if not D.boss and own == 0 and not gone or not fx.plain(P.key):
		undress(P, uid)
		return []
	if D.boss and fx.still:
		_delta = 0.0
	if D.boss and own > 0:                       # Set's own drum took the place of the boss's
		D.boss = false
		D.look = "wait" if own == 1 else "torn"
		D.hit = 9.0
	D.t += _delta
	if D.look == "born" and D.t < 0.0 and own != 2:
		return _waiting_for_blow(P, D)
	if not D.boss and own == 2 and D.look != "torn":
		_tear(P, D, b)
	elif D.boss and war == 0 and not gone and D.look in ["born", "wait"]:
		D.look = "back"                           # beaten out, or the boss fell: it is a stone again
		D.back = -0.55 if float(D.beat) < 0.1 else 0.0
	if D.look == "back":
		return _pose_back(P, D, _delta, uid)
	if D.look == "torn":
		return _pose_torn(P, D, _delta)
	return _pose_whole(P, D, b, _delta)


func _new_drum(P: Dictionary, b, own: int, war: int) -> Dictionary:
	ready_up()
	var fresh: bool = P.get("was_stone", false) and (own == 1 or war > 0)
	var D := {"boss": own <= 0, "look": "torn" if own == 2 else "wait", "t": 0.0, "hit": 9.0, "beat": 9.0, "lean": 1.0 if randf() < 0.5 else -1.0,
		"phase": 0.13 * float((P.cell.x * 2 + P.cell.y) % 5), "born": 9.0, "struck": false, "turn": 1.0}
	if fresh:
		D.look = "born"
		if D.boss:
			D.t = -COMET
			_throw(P)
		else:
			D.t = -fx.copy.HIT - CAST_GAP * _born_now
			var n := MeshInstance3D.new()
			n.mesh = fx.copy._mallet_mesh
			n.material_override = fx.copy._mallet_mat
			n.visible = false
			fx.add_child(n)
			_mallets.append({"uid": int(b.uid), "S": {"at": P.pos, "t": D.t, "side": -1.0 if P.cell.x >= 3 else 1.0, "n": n, "smear": null}})
			_born_now += 1
	drums[int(b.uid)] = D
	return D


## The stone feels what is coming: it sinks a little before the blow. It is still a plain block.
func _waiting_for_blow(P: Dictionary, D: Dictionary) -> Array:
	if D.boss:
		var k := clampf(1.0 + D.t / COMET, 0.0, 1.0)
		var s := sin(D.t * 70.0) * k * k
		return [Vector3(0.018 * s, 0, 0), Vector3(0, 0, 0.03 * s), Vector3.ONE * (1.0 - 0.05 * k)]
	return [Vector3(0, 0, -0.03 * smoothstep(-0.12, 0.0, D.t)), Vector3.ZERO, Vector3.ONE]


func _dress(P: Dictionary, D: Dictionary, torn: bool) -> void:
	var id := "%s_%s_%s" % [P.key, D.boss, torn]
	if P.get("bar", "") == id and P.mi.material_override == _mats.get(id):
		return
	P.erase("set_mat")
	P.bar = id
	P.mi.mesh = _torn if torn else _whole
	P.mi.material_override = _mat(P.key, D.boss, torn)
	P.mi.extra_cull_margin = 0.6
	game._ipc.erase(P.mi.get_instance_id())      # the shader changed: every value has to be sent again
	for pn in ["flash", "heat", "glow", "hover", "dim", "crack", "alarm"]:
		game._ip(P.mi, pn, 0.0)


## The piece is a stone again.
func undress(P: Dictionary, uid: int) -> void:
	drums.erase(uid)
	if not P.has("bar"):
		return
	P.erase("bar")
	P.mi.mesh = game.meshes[P.key]
	P.mi.material_override = game.mats[P.key]
	game._ipc.erase(P.mi.get_instance_id())


func _mat(sym: String, boss: bool, torn: bool) -> ShaderMaterial:
	var id := "%s_%s_%s" % [sym, boss, torn]
	if not _mats.has(id):
		var m := ShaderMaterial.new()
		m.shader = TORN if torn else BARREL
		m.set_shader_parameter("body_tex", load(ART + "barrel_%s.png" % sym))
		m.set_shader_parameter("skin_tex", load(ART + "barrel_skin.png"))
		m.set_shader_parameter("stone_tex", game.mats[sym].get_shader_parameter("albedo_tex"))
		m.set_shader_parameter("own_color", game.mats[sym].get_shader_parameter("own_color"))
		m.set_shader_parameter("noise_tex", game.STONE_NOISE)
		m.set_shader_parameter("boss", 1.0 if boss else 0.0)
		_crack_maps(m)
		var line := ShaderMaterial.new()
		line.shader = TORN_LINE if torn else BARREL_LINE
		m.next_pass = line
		_mats[id] = m
	return _mats[id]


func _crack_maps(m: ShaderMaterial) -> void:
	m.set_shader_parameter("crack_lines", load(ART + "crack_lines.png"))
	m.set_shader_parameter("crack_shards", load(ART + "crack_shards.png"))


func _pose_whole(P: Dictionary, D: Dictionary, b, delta: float) -> Array:
	var mi: MeshInstance3D = P.mi
	_dress(P, D, false)
	var off := Vector3.ZERO
	var sc := Vector3.ONE
	var tilt := 0.0
	var turn := 1.0
	var skin := 0.0
	var lit := 0.0
	var still: bool = Settings.reduce_motion()
	if D.look == "born":
		if not D.struck:
			D.struck = true
			_blow(P, D)
		turn = _key(TURN, D.t)
		sc = Vector3(_key(TURN_X, D.t), _key(TURN_Y, D.t), 1.0)
		tilt = _key(TURN_Z, D.t)
		skin = 0.5 * sin(clampf((D.t - 0.30) / 0.22, 0.0, 1.0) * TAU) * (1.0 - clampf((D.t - 0.30) / 0.22, 0.0, 1.0))
		if D.t > 0.56:
			D.look = "wait"
	if D.boss:
		D.beat += delta
		var left := float(b.get("war_drum_t", 0.0))
		var beats := float(b.get("war_drum", 0))
		var u := clampf(1.0 - left / Board.DRUM_EVERY, 0.0, 1.0)
		lit = maxf(u, 0.001) if D.look == "wait" or D.t > 0.4 else 0.0
		# the last second: the skin fills, the barrel shakes harder and harder
		var near := clampf(1.0 - left / 1.15, 0.0, 1.0)
		var hum := 0.10 * sin(game.time * 5.0) * (1.0 - near)
		skin += hum + 0.95 * near * near
		if not still:
			var shake := near * near
			off.x += 0.022 * shake * sin(game.time * 74.0)
			tilt += 0.055 * shake * sin(game.time * 61.0 + 1.0)
		sc *= Vector3(1.0 + 0.07 * near, 1.0 + 0.10 * near * near, 1.0)
		if D.beat < 0.55:
			skin = _key(BEAT_SKIN, D.beat)
			var q := _key(BEAT_SIZE, D.beat)
			sc = Vector3(2.0 - q, q, 1.0) if D.beat < 0.10 else Vector3.ONE * q
			game._ip(mi, "flash", 0.35 * exp(-D.beat * 22.0) * Settings.flash_scale())
			lit = maxf(lit, 1.0 - smoothstep(0.04, 0.34, D.beat))
			beats += 1.0 - smoothstep(0.10, 0.45, D.beat)
			off.z += 0.12 * exp(-D.beat * 8.0)
		game._ip(mi, "bt_left", beats)
	elif D.look == "wait" and not still:
		var t: float = fposmod(fx.beat_t * 0.5 - D.phase, 1.0) * fx.BEAT * 2.0     # tum-tum, then a rest: two beats of Set
		skin = _key(IDLE_SKIN, t)
		sc = Vector3(_key(IDLE_SIZE, t), _key(IDLE_SIZE, t), 1.0)
		tilt = _key(IDLE_TILT, t)
		lit = _key(IDLE_LIT, t)
	if b.s == Board.S.CLEAR:
		skin = minf(1.2, 0.3 + P.clear_t * 5.0)
		sc = Vector3.ONE
		tilt = 0.0
		lit = 1.0
	D.turn = turn
	game._ip(mi, "bt_turn", turn)
	game._ip(mi, "bt_skin", skin)
	game._ip(mi, "bt_lit", lit)
	return [off, Vector3(0, 0, tilt), sc]


## The blow that makes the drum: Set's mallet on his own, the ember of the boss on the other.
func _blow(P: Dictionary, D: Dictionary) -> void:
	var at := Vector3(P.pos.x, P.pos.y, P.pos.z + fx.FACE_Z + 0.06)
	if D.boss:
		_ring(at + Vector3(0, 0, 0.5), 0.25, 0.95, 0.34)
		fx.grains(at, 18, 1.8, 3.4, [EMBER, ASH, Color("8e1c14")], 0.30, 1.0, 0.075)
		fx.chips(at, 7, 2.2, [ASH, fx.WOOD, fx.paint(P.key)], 0.09)
		game._shake(0.12)
		Settings.haptic(20, 0.4)
	else:
		fx.ripple(at + Vector3(0, 0, 0.55), 0.30, 1.25, 0.36, 2, 0.30, 0.9)
		fx.grains(at, 14, 2.2, 3.6, [fx.SKIN, fx.SKIN, fx.paint(P.key)], 0.34, 0.9, 0.07)
		fx.chips(at, 6, 2.2, [fx.ZIG, fx.SKIN, fx.WOOD], 0.09)
		game._shake(0.12)
		Settings.haptic(22, 0.45)
	fx.drum_born.emit(P.cell, D.boss)


# ---------------- the tap ----------------

func _tear(P: Dictionary, D: Dictionary, _b) -> void:
	D.look = "torn"
	D.turn = 1.0
	D.hit = 0.0
	D.burst = false
	if not D.boss:
		_beat_neighbours(P.cell, HIT_AT)


## The drum beside this cell that was tapped in this very frame, or (-1, -1).
func _struck_by(cell: Vector2i) -> Vector2i:
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var q := cell + Vector2i(dx, dy)
			if q.x < 0 or q.x >= Board.COLS or q.y < 0 or q.y >= Board.ROWS:
				continue
			var b = game.board.grid[q.y][q.x]
			if b != null and int(b.get("drum", 0)) == 2 and drums.has(int(b.uid)) and drums[int(b.uid)].look != "torn":
				return q
	return Vector2i(-1, -1)


## The negatives that the rules took with the tap break when the sound gets to them.
func _beat_neighbours(cell: Vector2i, wait: float) -> void:
	var plan := {}
	var first := 9.0
	for dx in [-1, 0, 1]:
		for dy in [-1, 0, 1]:
			var q := cell + Vector2i(dx, dy)
			if q == cell or q.x < 0 or q.x >= Board.COLS or q.y < 0 or q.y >= Board.ROWS:
				continue
			var b = game.board.grid[q.y][q.x]
			if b != null and b.s == Board.S.CLEAR and String(b.sp) in TAKEN:
				var when := wait + (Vector2(dx, dy).length() - 0.35) / WAVE
				first = minf(first, when)
				plan[q] = {"style": 0, "delay": when, "burst": 1.35}
				_hush[int(b.uid)] = when
	game._apply_plan(plan)
	if plan.is_empty():
		return
	for n in game.popups.get_children():          # their points are read when they break, not when the finger lands
		if n is Label and n.scale.x < 0.75 and n.visible:
			n.visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
			get_tree().create_timer(first).timeout.connect(func() -> void:
				if is_instance_valid(n):
					n.visible = true
					n.process_mode = Node.PROCESS_MODE_INHERIT)


func _pose_torn(P: Dictionary, D: Dictionary, delta: float) -> Array:
	var mi: MeshInstance3D = P.mi
	D.hit += delta
	if D.hit < HIT_AT:                            # the skin goes in under the finger
		_dress(P, D, false)
		game._ip(mi, "bt_turn", 1.0)
		game._ip(mi, "bt_skin", _key(TAP_SKIN, D.hit))
		game._ip(mi, "bt_lit", 1.0 - D.hit / HIT_AT if D.boss else D.hit / HIT_AT)
		game._ip(mi, "bt_left", D.get("left", 0.0))
		var s := _key(TAP_SIZE, D.hit)
		return [Vector3.ZERO, Vector3.ZERO, Vector3(2.0 - s, s, 1.0)]
	_dress(P, D, true)
	if not D.get("burst", true):
		D.burst = true
		_gives_way(P, D)
	var t: float = D.hit - HIT_AT
	game._ip(mi, "bt_open", _key(OPEN, t))
	game._ip(mi, "bt_fly", 0.0)
	game._ip(mi, "bt_lit", 0.0)
	var sc := _key(TAP_SIZE, D.hit)
	var tilt: float = SETTLE * _key(TORN_TILT, t)
	if P.clear_t > 0.0 and P.state == Board.S.CLEAR:
		sc *= 1.0 + 0.05 * sin(P.clear_t * 60.0)
	return [Vector3(0, 0, 0.16 * exp(-t * 7.0)), Vector3(0, 0, tilt), Vector3(sc, sc, 1.0)]


func _gives_way(P: Dictionary, D: Dictionary) -> void:
	var at := Vector3(P.pos.x, P.pos.y, P.pos.z + fx.FACE_Z + 0.06)
	var top := at + Vector3(0, 0.30, 0.10)
	if D.boss:                                    # silenced: the ember goes out and nothing reaches the others
		for i in 10:
			game._spark(top + Vector3(randf_range(-0.22, 0.22), 0, 0), Color(1.0, 0.36, 0.10) * 0.8, Vector3(randf_range(-0.7, 0.7), randf_range(0.9, 2.2), 0.4), randf_range(0.3, 0.6), randf_range(0.10, 0.18))
		fx.grains(top, 20, 0.8, 2.2, [ASH, ASH, Color("6b4a48")], 0.22, 2.4, 0.08)
		fx.chips(at, 8, 2.4, [ASH, Color("1c0c0e"), fx.WOOD], 0.10)
		game._shake(0.10)
	else:
		fx.hoop(at + Vector3(0, 0, 0.45), 0.42, REACH, 0.40, 1.0)
		fx.ripple(at + Vector3(0, 0, 0.55), 0.30, REACH + 0.15, 0.34, 2, 0.34, 1.0)
		fx.grains(top, 16, 2.6, 4.4, [fx.SKIN, fx.SKIN, fx.ZIG], 0.25, 1.6, 0.07)
		fx.chips(at, 9, 3.0, [fx.WOOD, fx.SKIN, fx.paint(P.key)], 0.10)
		_waves.append({"at": at, "t": 0.0, "boss": false})
		game._shake(0.22)
		game._hitstop(0.035)
	Settings.haptic(30, 0.6)
	fx.drum_torn.emit(P.cell, D.boss)


# ---------------- the drum of the boss ----------------

func _find(cell: Vector2i) -> Array:
	var b = game.board.grid[cell.y][cell.x]
	if b == null:
		return []
	var D = drums.get(int(b.uid))
	var P = fx.piece_of(int(b.uid))
	return [] if D == null or P == null else [P, D, b]


func _on_beat(cell: Vector2i, cells: Array) -> void:
	var f := _find(cell)
	var at: Vector3 = f[0].pos if not f.is_empty() else fx.board_pos(cell)
	if not f.is_empty():
		f[1].beat = 0.0
	at.z += fx.FACE_Z + 0.06
	_waves.append({"at": at, "t": 0.0, "boss": true})
	_ring(at + Vector3(0, 0, 0.55), 0.35, REACH + 0.15, 0.36)
	fx.grains(at + Vector3(0, 0.30, 0), 14, 1.6, 3.4, [EMBER, ASH, Color("8e1c14")], 0.25, 1.8, 0.07)
	game._shake(0.13)
	Settings.haptic(24, 0.5)
	for q in cells:
		var b = game.board.grid[q.y][q.x]
		if b == null:
			continue
		var W = weak.get(int(b.uid))
		var way := Vector2i(signi(cell.x - q.x), signi(q.y - cell.y))
		if W == null:
			W = {"lv": 0.0, "to": 0, "side": _side(way), "wait": 0.0}
			weak[int(b.uid)] = W
		W.wait = (Vector2(way).length() - 0.4) / WAVE
	fx.drum_beat.emit(cell, int(f[2].war_drum) if not f.is_empty() else 0)


func _on_ended(cell: Vector2i, reason: String) -> void:
	if reason != "tap":
		return
	var f := _find(cell)
	if not f.is_empty():
		f[1].left = 0.0
		_tear(f[0], f[1], f[2])


static func _side(way: Vector2i) -> int:
	return {Vector2i(-1, 0): 0, Vector2i(0, -1): 1, Vector2i(1, 0): 2, Vector2i(0, 1): 3,
		Vector2i(-1, -1): 4, Vector2i(1, -1): 5, Vector2i(1, 1): 6, Vector2i(-1, 1): 7}.get(way, 0)


## Beaten out: the barrel goes cold and sinks back into the stone.
func _pose_back(P: Dictionary, D: Dictionary, delta: float, uid: int) -> Array:
	D.beat += delta
	D.back += delta
	_dress(P, D, false)
	var t: float = D.back
	var k := clampf(t / 0.34, 0.0, 1.0)
	if k >= 1.0:
		undress(P, uid)
		P.bump = 0.8
		return [Vector3.ZERO, Vector3.ZERO, Vector3.ONE]
	D.turn = 1.0 - k * k
	game._ip(P.mi, "bt_turn", D.turn)
	game._ip(P.mi, "bt_skin", _key(BEAT_SKIN, D.beat) if t < 0.0 else -0.6 * k)
	game._ip(P.mi, "bt_lit", maxf(0.0, 1.0 - D.beat * 2.4))
	game._ip(P.mi, "bt_left", maxf(0.0, 1.0 - D.beat * 2.4))
	var s := _key(BEAT_SIZE, D.beat) if t < 0.0 else 1.0
	return [Vector3.ZERO, Vector3.ZERO, Vector3(s + 0.10 * sin(k * PI), s - 0.12 * sin(k * PI), 1.0)]


## The curse leaves the boss as a grain of ember that falls on the block.
func _throw(P: Dictionary) -> void:
	_warm(P)
	var from: Vector3 = game._coin_fx_world(game.boss._portrait_px() + Vector2(0, 24)) if game.boss != null else P.pos + Vector3(0, 4, 0)
	_comets.append({"P": P, "from": from, "last": from, "t": 0.0, "bow": -0.9 if P.pos.x > 3.0 else 0.9})


## The cracks come 4 s later: they are drawn once now, on a block too small to be seen, so that the beat itself never waits for their shader.
func _warm(P: Dictionary) -> void:
	if _warmed or _cracked_mat(P.key) == null:
		return
	_warmed = true
	var n := MeshInstance3D.new()
	n.mesh = game.meshes[P.key]
	n.material_override = _cracked_mat(P.key)
	n.scale = Vector3.ONE * 0.001
	n.position = P.pos + Vector3(0, 0, 0.6)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(n)
	get_tree().create_timer(1.0).timeout.connect(n.queue_free)


func _fly_comets(delta: float) -> void:
	for C in _comets:
		C.t += delta
		var u := clampf(C.t / COMET, 0.0, 1.0)
		var k := u * u * (1.6 - 0.6 * u)
		var to: Vector3 = C.P.pos + Vector3(0, 0, fx.FACE_Z + 0.1)
		var at: Vector3 = C.from.lerp(to, k) + Vector3(C.bow, 0.0, 0.8) * 4.0 * k * (1.0 - k) * 0.5
		var steps := clampi(int(at.distance_to(C.last) / 0.09), 1, 14)
		for i in steps:
			var p: Vector3 = C.last.lerp(at, float(i + 1) / steps)
			game._spark(p, Color(1.0, 0.30, 0.08), Vector3(randf_range(-0.3, 0.3), randf_range(-0.2, 0.4), 0.0), 0.22, 0.20 + 0.16 * k)
			if randf() < 0.35 and game.sand_grains.size() < game.MAX_SAND_GRAINS:
				game.sand_grains.append({"p": p, "v": Vector3(randf_range(-0.6, 0.6), randf_range(-0.4, 0.8), 0.2), "life": 0.4, "max": 0.4, "s": randf_range(0.05, 0.09), "c": fx._flat([EMBER, ASH])})
		C.last = at
		if u >= 1.0:
			fx.curses._banner("BANNER_CURSE_DRUM", "set_drum")
	_comets = _comets.filter(func(C): return C.t < COMET)


## A ring of the boss's sound: the ridge of Set's rings, in ember.
func _ring(at: Vector3, r0: float, reach: float, dur: float) -> void:
	var n: MeshInstance3D = _rings.pop_back() if not _rings.is_empty() else null
	if n == null:
		n = MeshInstance3D.new()
		n.mesh = fx._ripple_quad
		n.material_override = _ring_mat
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
	n.position = at
	n.set_instance_shader_parameter("ridges", 3.0)
	n.set_instance_shader_parameter("gap", 0.26)
	n.set_instance_shader_parameter("wide", 0.85)
	n.set_instance_shader_parameter("inner", minf(r0, 0.5))
	fx.act(n, dur, 0.0, _rings, func(m: MeshInstance3D, k: float, _t: float) -> void:
		m.set_instance_shader_parameter("front", lerpf(r0, reach, 1.0 - (1.0 - k) * (1.0 - k)))
		m.set_instance_shader_parameter("power", 1.0 - smoothstep(0.55, 1.0, k)))


# =====================================================================================================
# The blocks around: they feel the beat, and the boss's one cracks them
# =====================================================================================================

## Called for every block after its own pose: [offset, rotation, scale] or [].
func shock(P: Dictionary, b, delta: float) -> Array:
	_crack(P, b, delta)
	if b.s == Board.S.CLEAR and P.clear_t < 0.05 and String(b.sp) in TAKEN and not _hush.has(int(b.uid)):
		var by := _struck_by(P.cell)               # posed before the drum that takes it: it must not light up for a frame
		if by.x >= 0:
			_beat_neighbours(by, HIT_AT)
			game._ip(P.mi, "heat", 0.0)
			game._ip(P.mi, "flash", 0.0)
			return [Vector3.ZERO, Vector3.ZERO, Vector3.ONE / (1.0 + 0.26 * P.clear_t / 0.06)]
	if _hush.has(int(b.uid)):                     # nothing shows on it before the sound arrives
		_hush[int(b.uid)] -= delta
		if _hush[int(b.uid)] > 0.03:
			game._ip(P.mi, "heat", 0.0)
			game._ip(P.mi, "flash", 0.0)
	if _waves.is_empty() or b.s == Board.S.CLEAR:
		return []
	var off := Vector3.ZERO
	var rot := Vector3.ZERO
	var sc := 1.0
	for w in _waves:
		var to := Vector2(P.pos.x - w.at.x, P.pos.y - w.at.y)
		var far := to.length()
		if far < 0.5 or far > 2.3:
			continue
		var near := 1.0 if far < 1.6 else 0.35             # the 8 neighbours, and an echo on the ones behind them
		var t: float = w.t - (far - 0.4) / WAVE
		if t < 0.0:
			continue
		var q := exp(-t * 11.0) * sin(minf(t * 26.0, 30.0)) * near
		var way := Vector3(to.x, to.y, 0.0) / far
		off += way * 0.13 * q
		if w.boss:
			rot.z += 0.10 * q * (1.0 if (P.cell.x + P.cell.y) % 2 == 0 else -1.0)
			sc -= 0.08 * q
		else:
			off.z += 0.22 * maxf(0.0, q)
			sc += 0.08 * q
	return [off, rot, Vector3.ONE * sc]


func _crack(P: Dictionary, b, delta: float) -> void:
	var n := mini(int(b.get("weak", 0)), 3)
	var W = weak.get(int(b.uid))
	if n == 0:
		if W != null and W.lv > 0.0:
			weak.erase(int(b.uid))
			_heal(P)
		return
	if W == null:                                  # a run that was loaded: the cracks are already there
		W = {"lv": float(n), "to": n, "side": int(b.uid) % 8, "wait": 0.0}
		weak[int(b.uid)] = W
	W.wait -= delta
	if n > int(W.to) and W.wait <= 0.0:
		W.to = n
		_chips_off(P, n)
	if W.lv < float(W.to):
		W.lv = minf(float(W.to), W.lv + delta / 0.20)
	if String(b.sp) == "scale" or float(b.crack_t) > 0.0:
		_heal(P)                                   # a grey rock has cracks of its own, from the taps
		return
	if not P.has("bar"):
		if P.has("set_mat"):
			return
		var m = _cracked_mat(P.key)
		if m == null:
			return
		if P.mi.material_override != m:
			fx.lit_as(m, P.key)
			P.mi.material_override = m
		P.crk = true
	game._ip(P.mi, "crack", float(W.side) * 10.0 + W.lv)


func _heal(P: Dictionary) -> void:
	if not P.has("crk"):
		return
	P.erase("crk")
	if not P.has("bar") and not P.has("set_mat"):
		P.mi.material_override = game.mats[P.key]
		game._ip(P.mi, "crack", 0.0)


func _chips_off(P: Dictionary, n: int) -> void:
	var at := Vector3(P.pos.x, P.pos.y, P.pos.z + fx.FACE_Z)
	fx.chips(at, 2 + 2 * n, 1.3 + 0.3 * n, [Color("b79a72"), Color("8d7048"), fx.paint(P.key) if fx.plain(P.key) else Color("9a8a78")], 0.055 + 0.012 * n)
	fx.grains(at, 3 + 2 * n, 0.5, 1.4, [Color("d9c39a"), Color("a08058")], 0.30, 0.6, 0.05)


## The material of the block with the cracks in it: the same shader with SETCRACK on.
func _cracked_mat(key: String):
	if not _cracked.has(key):
		var m: ShaderMaterial = game.mats[key]
		var code: String = m.shader.code
		if not code.contains("stone_common"):
			_cracked[key] = null
			return null
		var id := "sh_" + m.shader.resource_path
		if not _cracked.has(id):
			var s := Shader.new()
			# a shader made here has no folder of its own: its include needs the whole path
			s.code = code.replace("shader_type spatial;", "shader_type spatial;\n#define SETCRACK") \
				.replace("#include \"stone_common", "#include \"%s/stone_common" % m.shader.resource_path.get_base_dir())
			_cracked[id] = s
		var c: ShaderMaterial = m.duplicate()
		c.shader = _cracked[id]
		c.next_pass = m.next_pass
		_crack_maps(c)
		_cracked[key] = c
	return _cracked[key]


# =====================================================================================================
# The end: a match throws the staves
# =====================================================================================================

func take(uid: int, P: Dictionary) -> bool:
	weak.erase(uid)
	var D = drums.get(uid)
	if D == null or not P.has("bar"):
		drums.erase(uid)
		return false
	var torn: bool = D.look == "torn"
	var at: Vector3 = P.mi.position
	var n: MeshInstance3D = _pool.pop_back() if not _pool.is_empty() else null
	if n == null:
		n = MeshInstance3D.new()
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		n.mesh = _torn
		n.extra_cull_margin = 3.0
		add_child(n)
	n.material_override = _mat(P.key, D.boss, true)
	n.transform = Transform3D(Basis.from_euler(P.mi.rotation).scaled(Vector3.ONE * game.PIECE_SCALE), at)
	n.set_instance_shader_parameter("seed", randf())
	fx.act(n, FLY, 0.0, _pool, func(m: MeshInstance3D, k: float, t: float) -> void:
		m.set_instance_shader_parameter("bt_open", 1.0 if torn else _key(OPEN, t * 1.6) * 1.25)
		m.set_instance_shader_parameter("bt_fly", k))
	var front := at + Vector3(0, 0, fx.FACE_Z + 0.06)
	fx.grains(front, 12, 1.4, 3.0, [ASH, EMBER, fx.WOOD] if D.boss else [fx.SKIN, fx.SKIN, fx.ZIG], 0.25, 1.2, 0.07)
	fx.chips(front, 6, 2.2, [fx.WOOD, fx.paint(P.key)], 0.09)
	game.break_plan.erase(P.cell)
	game._sfx("shatter", randf_range(0.9, 1.15), -9.0, 0.05)
	fx.drum_gone.emit(P.cell, torn, D.boss)
	undress(P, uid)
	return true
