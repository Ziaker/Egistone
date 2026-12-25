extends Node3D
## Curses 2, 3 and 4 of Set as a boss (GDD §8.4). Curse 1 is a drum and lives in set_barrel_fx.gd. Each one has one look of its own:
##   signal   an ember from the boss falls on a block and it calls: it jumps at the player and throws a ring, faster and faster, while the grey of
##            the game's stone turns round its face like the hand of a clock. A tap breaks the stone off; at the end the block is that stone.
##            Tapped or lost, the ember jumps from there to the next one.
##   mallet   Set throws his mallet under the lowest column. The rest of the board steps back while it winds up; it hits the column from below,
##            the blow runs up it as on a strength tester, and the whole column jumps a cell. It draws back and hits it up once more.
##   order    a violet spark jumps on three blocks, one after the other, and each one stands up as a gong: the first is the tallest, the last the
##            smallest. It keeps jumping on them in that order while the light in them sinks with the time left. A gong tapped in its turn
##            goes down, dark, with rim and pegs of brass.
## It only reads the board (`signal_t`, `order_lit`, `order_bonus`, `mallet_col`...) and its signals; no rule lives here.

const SHADER = preload("res://scripts/fx/set_curse.gdshader")
const EMBER := Color("ff6a24")
const VIOLET := Color("a765ff")
const LILAC := Color("d9b4ff")
const ROCK := [Color("8f8f8b"), Color("73736f"), Color("a7a6a0")]
const COMET := 0.34                     # s from the boss to a block, as the drum of curse 1
const CALL_COMET := 0.22                # the same for the signal: its 3 s already run while the ember flies, so it flies fast
const NEXT := 0.16                      # s of the ember from one signal to the next
const HOP := 0.26                       # s of a jump of the violet spark
const REST := 0.50                      # s between two rounds of it
const STAIR := [1.26, 1.03, 0.80]       # size of the gongs, from the next one to tap to the last
const STAIR_Z := [0.62, 0.30, 0.0]
const FLIGHT := 0.44                    # s of the mallet from the boss to the column
const SWING := 0.13                     # s of the last part of the blow
const BIG := 1.10                       # the mallet, next to the one of spell 1
const FRONT := 6.9                      # depth of the mallet: in front of the dune, that hides everything under the board
const HEAD := 0.417                     # half the head of the mallet
## How far under the column its head is, after each blow [s, cells]: it goes up with the column, draws back and comes again at MALLET_STEP.
const PUSH := [[0.0, 0.0], [0.06, -0.36], [0.17, -0.20], [0.29, 0.26], [0.39, 0.38], [0.50, 0.0]]
const PUSH_LAST := [[0.0, 0.0], [0.07, -0.32], [0.24, 0.06], [0.34, 0.12]]
const LIFT := [[0.0, 0.0], [0.045, -0.07], [0.17, 1.10], [0.27, 0.965], [0.36, 1.0]]

## For the sound, at the frame of the picture; the rest comes from the signals of the board.
signal called(cell: Vector2i, left: float)       # one call of the signal block, and the seconds left
signal mallet_thrown(col: int)
signal mallet_struck(col: int, blow: int)        # 1 the blow, 2 the shove
signal order_struck(cell: Vector2i, rank: int)   # the violet spark lands on the block

var fx
var game
var signals := {}                       # uid -> {t, wait, beat, next, out, k}
var gongs := {}                         # uid -> {rank, t, on, kick, tap, out, high, size}
var prizes := {}                        # uid -> s since it was won
var shade := 0.0                        # the board steps back for the mallet
var _shaded := false
var _round = null                       # the order being played {uids, t, loop, at, last}
var _mallet = null                      # {n, col, t, from, out}
var _rises: Array = []                  # {col, t, step}
var _comets: Array = []
var _rings: Array = []
var _ring_mats := {}
var _mats := {}
var _wired = null
var _last_at = null                     # where the signal was, and how long ago
var _last_age := 9.0
var _dust: Array = []                   # violet grains in the air: they go out with the order


func ready_up() -> void:
	for look in [[0, 0], [1, 0]]:                 # the call and the gong: the first of each must not wait for its material
		_skin("sun", look[0], look[1])
	for kind in ["ember", "violet", "dust", "hide"]:
		var m := ShaderMaterial.new()
		m.shader = fx.CALL
		var c: Array = {"ember": ["ff8a3c", "b3261a", "1d0608"], "violet": ["e4c8ff", "8444e0", "170a33"], "dust": ["d8d2c6", "8d8880", "2a2724"], "hide": ["ffe6bd", "e6a86b", "33141a"]}[kind]
		m.set_shader_parameter("lit", Color(c[0]))
		m.set_shader_parameter("body_c", Color(c[1]))
		m.set_shader_parameter("shade", Color(c[2]))
		_ring_mats[kind] = m


func _wire() -> void:
	if game.board == null or _wired == game.board:
		return
	_wired = game.board
	_wired.set_signal_started.connect(_on_signal)
	_wired.set_signal_safe.connect(_on_signal_end.bind("safe"))
	_wired.set_signal_turned.connect(_on_signal_end.bind("lost"))
	_wired.set_mallet_started.connect(_on_mallet)
	_wired.set_mallet_rise.connect(_on_rise)
	_wired.set_order_started.connect(_on_order)
	_wired.set_order_done.connect(_on_order_done)


func tick(delta: float) -> void:
	_wire()
	_last_age += delta
	for d in [signals, gongs, prizes]:
		for uid in d.keys():
			if fx.piece_of(uid) == null:
				d.erase(uid)
	for R in _rises:
		R.t += delta
	_rises = _rises.filter(func(R): return R.t < 0.8)
	_fly(delta)
	_play_order(delta * fx.clock)
	_move_mallet(delta * fx.clock)
	shade = move_toward(shade, 1.0 if _mallet != null and not _mallet.struck else 0.0, delta * 5.0)


## The fight is over, or the stack fell: nothing of his hangs in the air and no gong stays up. What a block won or lost stays on it.
func let_go() -> void:
	for G in gongs.values():
		if G.out == "":
			G.out = "out"
			G.t = 0.0
	for g in _dust:
		g.life = minf(g.life, 0.05)
	_dust.clear()
	_comets.clear()
	_round = null
	if _mallet != null:
		_mallet.n.queue_free()
		_mallet = null


## What is going on, for the debug scenes.
func looks() -> Array:
	var out: Array = signals.values().map(func(S): return "signal " + (S.out if S.out != "" else "on"))
	out.append_array(gongs.values().map(func(G): return "gong " + (G.out if G.out != "" else ("tapped" if G.tap >= 0.0 else "on"))))
	out.append_array(prizes.values().map(func(_t): return "prize"))
	if _mallet != null:
		out.append("mallet")
	out.sort()
	return out


func _calm() -> float:
	return 0.35 if Settings.reduce_motion() else 1.0


func _block(cell: Vector2i):
	if cell.x < 0 or cell.x >= Board.COLS or cell.y < 0 or cell.y >= Board.ROWS:
		return null
	return game.board.grid[cell.y][cell.x]


func _portrait() -> Vector3:
	return game._coin_fx_world(game.boss._portrait_px() + Vector2(0, 24)) if game.boss != null else Vector3(3.8, 0.4, 0.8)


func _banner(key: String, kind: String) -> void:
	if game.boss != null:
		game._banner(tr(key), kind)


# =====================================================================================================
# The block, every frame
# =====================================================================================================

## [offset, rotation, scale] of a block under the signal or the order, or [] for any other.
func pose(P: Dictionary, b, delta: float) -> Array:
	var uid := int(b.uid)
	if fx.still:                                  # the clocks of the board stand: so do these
		delta = 0.0
	if float(b.get("signal_t", 0.0)) > 0.0 or signals.has(uid):
		return _pose_signal(P, b, delta, uid)
	if gongs.has(uid):
		return _pose_gong(P, b, delta, uid)
	if int(b.get("order_bonus", 0)) > 0 and fx.plain(P.key):
		return _pose_prize(P, b, delta, uid)
	return []


func _skin(key: String, mode: int, look: int) -> ShaderMaterial:
	var id := "curse_%s_%d_%d" % [key, mode, look]
	if not _mats.has(id):
		var b: ShaderMaterial = game.mats[key]
		var rock: ShaderMaterial = game.mats["scale"]
		var m := ShaderMaterial.new()
		m.shader = SHADER
		for pn in ["albedo_tex", "normal_tex", "fx_tex", "own_color", "noise_tex"]:
			m.set_shader_parameter(pn, b.get_shader_parameter(pn))
		m.set_shader_parameter("prev_albedo", rock.get_shader_parameter("albedo_tex"))
		m.set_shader_parameter("prev_normal", rock.get_shader_parameter("normal_tex"))
		m.set_shader_parameter("set_mode", mode)
		m.set_shader_parameter("set_look", look)
		fx.barrel._crack_maps(m)
		m.next_pass = b.next_pass
		_mats[id] = m
	return _mats[id]


func _wear(P: Dictionary, mode: int, look: int, k1: float, k2: float, k3 := 0.0) -> void:
	var m := _skin(P.key, mode, look)
	P.set_mat = "curse"
	if P.mi.material_override != m:
		fx.lit_as(m, P.key)
		P.mi.material_override = m
	fx.keys(P.mi, k1, k2, k3)
	game._ip(P.mi, "dim", 0.0)
	game._ip(P.mi, "glow", 0.0)
	var W = fx.barrel.weak.get(_uid(P))
	game._ip(P.mi, "crack", float(W.side) * 10.0 + W.lv if W != null else 0.0)


func _uid(P: Dictionary) -> int:
	var b = _block(P.cell)
	return int(b.uid) if b != null else -1


func _bare(P: Dictionary) -> void:
	if P.has("set_mat"):
		P.erase("set_mat")
		P.mi.material_override = game.mats[P.key]


# ---------------- signal ----------------

func _on_signal(cell: Vector2i) -> void:
	var b = _block(cell)
	if b == null:
		return
	var P = fx.piece_of(int(b.uid))
	var hop: bool = _last_at != null and _last_age < 0.35
	signals[int(b.uid)] = {"t": 0.0, "wait": NEXT if hop else CALL_COMET, "beat": 9.0, "next": 0.0, "out": "", "k": 0.0, "first": not hop}
	if P != null:
		var from: Vector3 = _last_at if hop else _portrait()
		_comets.append({"uid": int(b.uid), "from": from, "last": from, "t": 0.0, "dur": NEXT if hop else CALL_COMET, "bow": -0.9 if P.pos.x > 3.0 else 0.9, "kind": "ember"})


func _on_signal_end(cell: Vector2i, how: String) -> void:
	var b = _block(cell)
	if b == null:
		return
	_last_at = fx.board_pos(cell) + Vector3(0, 0, 0.5)
	_last_age = 0.0
	var S = signals.get(int(b.uid))
	if S == null:
		return
	S.out = how
	S.t = 0.0
	var P = fx.piece_of(int(b.uid))
	if P == null:
		return
	var at: Vector3 = Vector3(P.pos.x, P.pos.y, P.pos.z + fx.FACE_Z + 0.06)
	if how == "safe":
		var own: Color = fx.paint(P.key)
		fx.chips(at, 5 + int(13.0 * S.k), 2.9, ROCK, 0.115)       # the more stone it had, the more falls
		fx.grains(at, 14, 1.8, 3.6, [ROCK[0], own, own], 0.36, 1.0, 0.07)
		_ring(at, 0.56, 1.45, 0.36, "dust", 1.0)
		game._shake(0.10)
		game._hitstop(0.03)
		Settings.haptic(26, 0.5)
	else:
		fx.chips(at, 14, 2.6, [ROCK[0], ROCK[1], Color("4c4b49")], 0.12)
		fx.grains(at + Vector3(0, -0.3, 0), 24, 1.0, 2.8, [ROCK[0], ROCK[2], Color("5b5a57")], 0.40, 0.7, 0.085)
		for i in 9:
			game._spark(at + Vector3(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4), 0.1), Color(1.0, 0.32, 0.08) * 0.8, Vector3(randf_range(-0.9, 0.9), randf_range(0.6, 2.0), 0.3), randf_range(0.35, 0.7), randf_range(0.10, 0.18))
		_ring(at, 0.56, 1.5, 0.40, "dust", 1.25)
		fx.barrel._waves.append({"at": Vector3(P.pos.x, P.pos.y, 0.0), "t": 0.0, "boss": true})
		game._shake(0.28)
		game._hitstop(0.05)
		Settings.haptic(40, 0.8)


func _pose_signal(P: Dictionary, b, delta: float, uid: int) -> Array:
	var S = signals.get(uid)
	if S == null:                                 # a fight that was loaded
		S = {"t": 1.0, "wait": 0.0, "beat": 9.0, "next": 0.0, "out": "", "k": 0.0, "first": false}
		signals[uid] = S
	S.t += delta
	S.beat += delta
	if S.out == "lost" or P.key == "scale":
		return _pose_stone(P, S, uid)
	if not fx.plain(P.key):
		signals.erase(uid)
		_bare(P)
		return []
	if S.out == "safe":
		var t: float = S.t
		if t > 0.62:
			signals.erase(uid)
			_bare(P)
			return []
		_wear(P, 0, 0, S.k, exp(-t * 7.0), clampf(t / 0.24, 0.0, 1.0))
		game._ip(P.mi, "flash", 0.45 * exp(-t * 18.0) * Settings.flash_scale())
		var up := sin(clampf((t - 0.05) / 0.30, 0.0, 1.0) * PI)
		var q := exp(-t * 9.0) * cos(t * 30.0)
		var end := 0.0 if t < 0.35 else exp(-(t - 0.35) * 14.0) * sin((t - 0.35) * 34.0)
		return [Vector3(0, 0.10 * up * _calm(), 0.55 * up + 0.05), Vector3(0, 0, 0.10 * sin(t * 26.0) * exp(-t * 6.0) * _calm()),
			Vector3(1.0 + 0.14 * q + 0.10 * up + 0.05 * end, 1.0 - 0.16 * q + 0.12 * up - 0.07 * end, 1.0)]
	if float(b.signal_t) <= 0.0:                  # it left in some other way
		signals.erase(uid)
		_bare(P)
		return []
	if S.t < S.wait:                              # the ember is on its way: the block already feels it
		var w: float = S.t / S.wait
		return [Vector3(0.018 * sin(S.t * 70.0) * w, 0, 0), Vector3(0, 0, 0.03 * sin(S.t * 63.0) * w), Vector3.ONE * (1.0 - 0.06 * w)]
	var left: float = float(b.signal_t) / Board.SIGNAL_TIME
	S.k = clampf(1.0 - float(b.signal_t) / (Board.SIGNAL_TIME - S.wait), 0.0, 1.0)     # the hand leaves when the ember lands
	if b.s == Board.S.CLEAR:
		_wear(P, 0, 0, S.k, 1.0)
		return [Vector3.ZERO, Vector3.ZERO, Vector3.ONE]
	S.next -= delta * fx.clock
	if S.next <= 0.0 and not fx.still:
		var first: bool = S.beat > 5.0
		S.beat = 0.0
		S.next = lerpf(0.20, 0.60, left)
		_call_out(P, left, first and S.first)
	# the call: it draws back, jumps at the player and shakes; near the end it never comes to rest
	var t: float = S.beat
	var jump := sin(clampf(t / 0.20, 0.0, 1.0) * PI) if t < 0.20 else 0.0
	var ring := exp(-t * 8.0) * cos(t * 34.0)
	var near := 1.0 - smoothstep(0.0, 0.34, left)
	var c := _calm()
	var peak := exp(-t * 6.5)
	_wear(P, 0, 0, S.k, peak)
	var shake := near * 0.030 * c
	return [Vector3(sin(game.time * 71.0) * shake, cos(game.time * 63.0) * shake * 0.7 + 0.05 * jump * c, 0.40 + 0.50 * jump),
		Vector3(0, 0, (0.11 * ring + near * 0.05 * sin(game.time * 57.0)) * c),
		Vector3.ONE * (1.05 + (0.21 + 0.05 * near) * jump * lerpf(0.5, 1.0, c) + 0.03 * ring)]


func _call_out(P: Dictionary, left: float, first: bool) -> void:
	var at := Vector3(P.pos.x, P.pos.y, P.pos.z + fx.FACE_Z + 0.30)
	_ring(Vector3(P.pos.x, P.pos.y, P.pos.z + fx.FACE_Z), 0.52, 1.25, 0.36, "ember", 0.60)
	for i in 5:
		var a := TAU * randf()
		game._spark(at + Vector3(cos(a), sin(a), 0.0) * 0.46, Color(1.0, 0.36, 0.10) * 0.8, Vector3(cos(a), sin(a), 0.1) * randf_range(0.8, 1.9), 0.32, 0.13)
	if first:
		fx.grains(at, 14, 1.6, 3.2, [EMBER, Color("3a2226"), Color("8e1c14")], 0.30, 1.0, 0.07)
		game._shake(0.10)
	Settings.haptic(12, 0.3)
	called.emit(P.cell, left * Board.SIGNAL_TIME)


## Out of time: the stone closed and the block is the grey stone of the game. It drops with its new weight and its seams cool down.
func _pose_stone(P: Dictionary, S: Dictionary, uid: int) -> Array:
	var t: float = S.t
	if t > 0.75:
		signals.erase(uid)
		return []
	game._ip(P.mi, "flash", 0.35 * exp(-t * 20.0) * Settings.flash_scale())
	game._ip(P.mi, "crack", 0.42 * (1.0 - smoothstep(0.10, 0.75, t)))
	var fall := 1.0 - smoothstep(0.03, 0.14, t)
	var q := 0.0 if t < 0.14 else exp(-(t - 0.14) * 13.0) * cos((t - 0.14) * 32.0)
	return [Vector3(0, -0.05 * q, 0.55 * fall), Vector3(0, 0, 0.05 * fall), Vector3(1.0 + 0.16 * fall + 0.13 * q, 1.0 + 0.16 * fall - 0.15 * q, 1.0)]


# ---------------- order ----------------

func _on_order(cells: Array) -> void:
	_begin_order(cells, 0.0)
	var from := _portrait()
	_comets.append({"uid": _round.uids[0], "from": from, "last": from, "t": 0.0, "dur": COMET, "bow": -1.1 if fx.board_pos(cells[0]).x > 3.0 else 1.1, "kind": "violet"})


func _begin_order(cells: Array, t: float) -> void:
	_round = {"uids": [], "t": t, "loop": 0.0, "last": null, "told": t > 0.0}
	for i in cells.size():
		var b = _block(cells[i])
		if b == null:
			continue
		var uid := int(b.uid)
		_round.uids.append(uid)
		prizes.erase(uid)
		gongs[uid] = {"rank": i, "on": 0.0 if t <= 0.0 else 1.0, "kick": 9.0, "tap": -1.0, "out": "", "t": 0.0, "size": 1.0, "z": 0.0}


## Second of the show in which gong `rank` lights up. The rules light one every ORDER_GAP; the picture follows them as far behind as the spark
## takes to come from the boss, so the three have the same time each.
func _lit_at(rank: int) -> float:
	return COMET + rank * Board.ORDER_GAP


func _play_order(delta: float) -> void:
	var b = game.board
	if b.order_stage == 0:
		if _round != null:
			for g in _dust:                       # the spark and its trail go out with the curse
				g.life = minf(g.life, 0.05)
			_dust.clear()
			_comets = _comets.filter(func(C): return C.kind != "violet")
		_round = null
		return
	if _round == null:
		_begin_order(b.order_cells, 9.0)          # a fight that was loaded
	if delta <= 0.0:
		return
	_round.t += delta
	var last: int = _round.uids.size() - 1
	if _round.t < _lit_at(last) + 0.12 and gongs.values().all(func(G): return G.tap < 0.0):
		for i in range(1, last + 1):
			var u: float = (_round.t - _lit_at(i) + HOP) / HOP
			if u >= 0.0 and u <= 1.0:
				_spark_to(_round.uids[i - 1], _round.uids[i], u)
				return
		_round.last = null
		return
	if not _round.told:                             # the words come when it is the turn of the player: before, the eyes are on the blocks
		_round.told = true
		_banner("BANNER_CURSE_ORDER", "set_order")
	var open: Array = _round.uids.filter(func(u): return gongs.has(u) and gongs[u].tap < 0.0)
	_round.loop += delta
	var t: float = _round.loop - REST
	if t < 0.0 or open.is_empty() or (_round.get("leg", -1) < 0 and b.order_t < open.size() * HOP + 0.35):     # no round that the end would cut
		_round.last = null
		return
	var leg := int(t / HOP)
	if leg >= open.size():
		_round.loop = 0.0
		_round.last = null
		return
	var u := t / HOP - float(leg)
	if leg != _round.get("leg", -1):
		if leg > 0:
			_kick(open[leg - 1])
		_round.leg = leg
	if leg == 0:
		_spark_to(null, open[0], u)
	else:
		_spark_to(open[leg - 1], open[leg], u)
	if leg == open.size() - 1 and u + delta / HOP >= 1.0:
		_kick(open[leg])
		_round.leg = -1
		_round.loop = 0.0
		_round.last = null


## The violet spark between two gongs (from = null: it drops in from above), in an arc over the board.
func _spark_to(from, to: int, u: float) -> void:
	var B = fx.piece_of(to)
	if B == null:
		return
	var b: Vector3 = B.pos + Vector3(0, 0, 0.45)
	var a: Vector3 = b + Vector3(0.0, 1.5, 0.5)
	if from != null and fx.piece_of(from) != null:
		a = fx.piece_of(from).pos + Vector3(0, 0, 0.45)
	var k := u * u * (3.0 - 2.0 * u) if from != null else u * u
	var at := a.lerp(b, k)
	if from != null:
		at += Vector3(0.0, 0.30 + 0.22 * a.distance_to(b), 0.9) * 4.0 * k * (1.0 - k) * 0.8
	var last = _round.last if _round.last != null else at
	_trail(last, at, "violet", 0.9)
	_round.last = at


func _kick(uid: int) -> void:
	var G = gongs.get(uid)
	var P = fx.piece_of(uid)
	if G == null or P == null:
		return
	G.kick = 0.0
	var at := Vector3(P.pos.x, P.pos.y, P.pos.z + fx.FACE_Z + 0.35)
	for i in 7:
		var a := TAU * (float(i) + randf()) / 7.0
		game._spark(at + Vector3(cos(a), sin(a), 0) * 0.25, Color(0.66, 0.36, 1.0) * 0.8, Vector3(cos(a), sin(a), 0.2) * randf_range(1.2, 2.4), 0.30, 0.14)
	order_struck.emit(P.cell, G.rank)


func _on_order_done(ok: bool, cells: Array, reason: String) -> void:
	var how := "ok" if ok else ("bad" if reason == "wrong" else "out")
	var mid := Vector3.ZERO
	var n := 0
	for i in cells.size():
		var b = _block(cells[i])
		if b == null or not gongs.has(int(b.uid)):
			continue
		var G: Dictionary = gongs[int(b.uid)]
		G.out = how
		G.t = 0.0
		var P = fx.piece_of(int(b.uid))
		if P == null:
			continue
		var at := Vector3(P.pos.x, P.pos.y, P.pos.z + fx.FACE_Z + 0.06)
		mid += at
		n += 1
		if how == "ok":
			_ring(at, 0.52, 1.60, 0.46, "violet", 1.2)
			fx.grains(at, 14, 1.8, 3.4, [LILAC, VIOLET, fx.paint(P.key)], 0.40, 1.0, 0.075)
			G.kick = 0.0
		elif how == "bad":
			fx.chips(at, 9, 2.7, [Color("3b1a6e"), Color("241046"), EMBER], 0.10)
			var W = fx.barrel.weak.get(int(b.uid))
			if W == null:
				W = {"lv": 0.0, "to": 0, "side": 4 + (int(b.uid) % 4), "wait": 0.0}
				fx.barrel.weak[int(b.uid)] = W
			W.wait = 0.08
			_ring(at, 0.52, 1.15, 0.30, "ember", 0.9)
		else:
			fx.grains(at + Vector3(0, -0.25, 0), 6, 0.2, 0.8, [Color("3b2a5a"), Color("5d5058")], 0.32, 0.2, 0.055)
	for uid in gongs.keys():                      # one of them left the board: the others go out too
		if gongs[uid].out == "":
			gongs[uid].out = how
			gongs[uid].t = 0.0
	if n == 0:
		return
	if how == "ok":
		game._shake(0.16)
		game._hitstop(0.04)
		Settings.haptic(34, 0.7)
	elif how == "bad":
		game._shake(0.30)
		game._hitstop(0.05)
		Settings.haptic(46, 0.9)


func _pose_gong(P: Dictionary, b, delta: float, uid: int) -> Array:
	var G: Dictionary = gongs[uid]
	G.t += delta
	G.kick += delta
	if not fx.plain(P.key):
		gongs.erase(uid)
		_bare(P)
		return []
	if G.out != "":
		return _pose_gong_end(P, b, G, uid)
	var B = game.board
	if G.on <= 0.0:                               # the spark is not here yet
		var early: bool = B.order_stage == 2 and int(b.order_lit) == 0        # tapped before its light came
		var here: bool = _round == null or _round.t >= _lit_at(G.rank) or early
		if not here:
			_bare(P)
			return [Vector3.ZERO, Vector3.ZERO, Vector3.ONE]
		_kick(uid)
		_ring(Vector3(P.pos.x, P.pos.y, P.pos.z + fx.FACE_Z + 0.2), 0.52, 1.25, 0.36, "violet", 1.0)
		game._shake(0.09)
		Settings.haptic(18, 0.4)
	G.on = minf(1.0, G.on + delta / 0.16)
	if G.tap < 0.0 and B.order_stage == 2 and int(b.order_lit) == 0:
		G.tap = 0.0
		if _round != null:
			_round.loop = 0.1
			_round.leg = -1
		var at := Vector3(P.pos.x, P.pos.y, P.pos.z + fx.FACE_Z + 0.06)
		_ring(at, 0.60, 1.45, 0.42, "violet", 1.1)
		fx.grains(at, 12, 1.8, 3.2, [fx.BRASS, fx.BRASS, VIOLET], 0.40, 1.0, 0.07)
		game._shake(0.09)
		Settings.haptic(24, 0.5)
	var level: float = B.order_t / Board.ORDER_TIME if B.order_stage == 2 else 1.0
	var c := _calm()
	if G.tap >= 0.0:                              # done: it sits down pressed, its enamel dark, rim and pegs of brass
		G.tap += delta
		G.size = lerpf(G.size, 0.94, 1.0 - exp(-delta * 16.0))
		G.z = lerpf(G.z, 0.02, 1.0 - exp(-delta * 16.0))
		_wear(P, 1, 3, 1.0, exp(-G.tap * 5.0))
		var q: float = exp(-G.tap * 9.0) * cos(G.tap * 32.0)
		return [Vector3(0, 0, G.z), Vector3.ZERO, Vector3(G.size * (1.0 + 0.12 * q), G.size * (1.0 - 0.14 * q), 1.0)]
	var place := 0
	for other in gongs:
		if gongs[other].tap < 0.0 and gongs[other].rank < G.rank:
			place += 1
	G.size = lerpf(G.size, STAIR[place], 1.0 - exp(-delta * 13.0))
	G.z = lerpf(G.z, STAIR_Z[place], 1.0 - exp(-delta * 13.0))
	var t: float = G.kick
	var hit := exp(-t * 10.0) * cos(t * 30.0) if t < 0.7 else 0.0
	var flare := maxf(exp(-t * 5.0), (0.30 + 0.12 * sin(game.time * 6.0)) if place == 0 else 0.0)
	var late := 1.0 - smoothstep(0.0, 0.25, level)       # the last second and a half: the light flickers
	flare = maxf(0.0, flare - 0.25 * late * (0.5 + 0.5 * sin(game.time * 38.0)))
	_wear(P, 1, 0, level, flare)
	var sway := sin(game.time * 3.0 + G.rank * 1.7) * 0.022 * c
	return [Vector3(sin(game.time * 58.0) * 0.014 * late * c, 0.0, G.z - 0.22 * hit), Vector3(0, 0, sway + 0.06 * hit * c),
		Vector3(G.size * (1.0 + 0.13 * hit), G.size * (1.0 - 0.13 * hit), 1.0)]


func _pose_gong_end(P: Dictionary, b, G: Dictionary, uid: int) -> Array:
	var t: float = G.t
	var c := _calm()
	if G.on <= 0.0:
		gongs.erase(uid)
		_bare(P)
		return []
	if G.out == "ok":
		if t > 0.60 or b.s == Board.S.CLEAR:
			gongs.erase(uid)
			prizes[uid] = 0.0
			return _pose_prize(P, b, 0.0, uid)
		_wear(P, 1, 0 if t < 0.09 else 2, 1.0, maxf(0.10, exp(-t * 4.0)))
		game._ip(P.mi, "flash", 0.35 * exp(-t * 18.0) * Settings.flash_scale())
		var up := sin(clampf(t / 0.34, 0.0, 1.0) * PI)
		var q := 0.0 if t < 0.34 else exp(-(t - 0.34) * 14.0) * cos((t - 0.34) * 32.0)
		var s := lerpf(G.size, 1.0, clampf(t / 0.3, 0.0, 1.0))
		return [Vector3(0, 0.12 * up * c, 0.55 * up), Vector3.ZERO, Vector3(s * (1.0 + 0.12 * up + 0.10 * q), s * (1.0 + 0.12 * up - 0.11 * q), 1.0)]
	var life := 0.50 if G.out == "bad" else 0.45
	if t > life:
		gongs.erase(uid)
		_bare(P)
		return []
	var k := t / life
	var size := lerpf(G.size, 1.0, smoothstep(0.0, 0.7, k))
	var z: float = lerpf(G.z, 0.0, smoothstep(0.0, 0.7, k))
	if G.out == "bad":                            # it says no: the enamel burns off, the block shakes its head and cracks
		_wear(P, 1, 1, 1.0, exp(-t * 6.0), smoothstep(0.10, 0.95, k))
		game._ip(P.mi, "flash", 0.35 * exp(-t * 22.0) * Settings.flash_scale())
		var no := sin(t * 44.0) * exp(-t * 6.0)
		return [Vector3(0.11 * no * lerpf(0.5, 1.0, c), 0, z), Vector3(0, 0, -0.10 * no * c), Vector3.ONE * size]
	_wear(P, 1, 0 if G.tap < 0.0 else 3, 0.0, 0.0, smoothstep(-0.15, 0.9, k))  # out of time: the light touched the bottom, the enamel lets go
	return [Vector3(0, -0.05 * sin(k * PI), z), Vector3.ZERO, Vector3(size, size * (1.0 - 0.05 * sin(k * PI)), 1.0)]


## A block that will give the extra points: it keeps the gong until its match, at rest, with rim and pegs of brass (an order still to be
## tapped is all violet and stands up).
func _pose_prize(P: Dictionary, b, delta: float, uid: int) -> Array:
	prizes[uid] = float(prizes.get(uid, 1.0)) + delta
	var gone: bool = b.s == Board.S.CLEAR
	var x := fposmod(game.time * 0.55 + P.phase * 0.3, 1.0)
	_wear(P, 1, 2, 1.0, 1.0 if gone else 0.10 + 0.45 * exp(-x * 7.0) * smoothstep(0.0, 0.03, x))
	if not gone and randf() < delta * 1.6:
		var side := Vector3(0.40 * (1.0 if randf() < 0.5 else -1.0), 0.40 * (1.0 if randf() < 0.5 else -1.0), 0.36)
		game._spark(P.pos + side, Color(1.0, 0.74, 0.30) * 0.9, Vector3(0, 0.25, 0.1), 0.5, 0.13)
	return [Vector3.ZERO, Vector3.ZERO, Vector3.ONE]


## The block left the board. It breaks as it always does; a prize adds its own ring.
func take(uid: int, P: Dictionary) -> void:
	signals.erase(uid)
	gongs.erase(uid)
	if prizes.erase(uid):
		var at := Vector3(P.pos.x, P.pos.y, P.pos.z + fx.FACE_Z + 0.06)
		_ring(at, 0.52, 1.5, 0.44, "violet", 1.1)
		fx.grains(at, 16, 1.8, 3.8, [fx.BRASS, VIOLET, Color("f1e2ff")], 0.36, 1.4, 0.08)
		fx.chips(at, 6, 2.4, [Color("5b2fb0"), fx.BRASS], 0.09)


# ---------------- mallet ----------------

func _on_mallet(col: int) -> void:
	if _mallet != null:
		_mallet.n.queue_free()
	var n := MeshInstance3D.new()
	n.mesh = fx.copy._mallet_mesh
	n.material_override = fx.copy._mallet_mat
	add_child(n)
	_mallet = {"n": n, "col": col, "t": 0.0, "from": _portrait(), "struck": false, "since": 0.0, "blow": 0, "told": false, "last": null}
	mallet_thrown.emit(col)


## Under the lowest block of the column.
func _foot(col: int) -> Vector3:
	return fx.board_pos(Vector2i(col, Board.ROWS - 1)) + Vector3(0, -0.46, 0)


## The clock of the board (mallet_t) says how much of the wind-up is left: if the column is busy the mallet waits drawn back.
func _move_mallet(delta: float) -> void:
	if _mallet == null:
		if game.board.mallet_col < 0 or game.board.mallet_left < Board.MALLET_LIFTS:
			return
		_on_mallet(game.board.mallet_col)          # a fight that was loaded: it is already there, drawn back
		_mallet.t = FLIGHT
		_mallet.told = true
	var M: Dictionary = _mallet
	M.t += delta
	var at := _foot(M.col)
	var side := -1.0 if M.col >= 3 else 1.0
	if M.struck:
		M.since += delta
		var s: float = M.since
		if M.blow == 1 and s > Board.MALLET_STEP + 0.35 and game.board.mallet_col != M.col:
			M.blow = 2                                 # the second rise never came (the column got busy or full)
			M.since = 0.30
			s = 0.30
		if M.blow == 1:
			var low: float = 0.38 if s > Board.MALLET_STEP + 0.05 else fx.barrel._key(PUSH, s)
			_place(M.n, at, side, low)
			return
		_place(M.n, at, side, fx.barrel._key(PUSH_LAST, s))
		var k := clampf((s - 0.26) / 0.50, 0.0, 1.0)          # done: it flies back to the hand that threw it
		if k >= 1.0:
			M.n.queue_free()
			_mallet = null
		elif k > 0.0:
			_throw(M.n, _portrait(), side, 1.0 - k * k)
		return
	if game.board.mallet_col != M.col:                # called off: the fight is over
		M.n.queue_free()
		_mallet = null
		return
	var left: float = game.board.mallet_t
	if M.t < FLIGHT:                                  # thrown by the boss, turning in the air
		var u: float = M.t / FLIGHT
		_place(M.n, at, side, 0.08)
		var c := _throw(M.n, M.from, side, u * (0.55 + 0.45 * u))
		_trail(M.last if M.last != null else M.from, c, "ember", 0.8)
		M.last = c
		return
	if not M.told:
		M.told = true
		_banner("BANNER_CURSE_MALLET", "set_mallet")
		var land: Vector3 = fx.over(at + Vector3(0, -0.5, 0), FRONT)
		fx.grains(land, 14, 0.8, 2.4, [Color("e0b07a"), Color("a8703c")], 0.40, 1.0, 0.07)
	var w := clampf(1.0 - (left - SWING) / maxf(0.01, game.boss.MALLET_WINDUP - FLIGHT - SWING), 0.0, 1.0) if game.boss != null else 1.0
	if left > SWING:                                  # it draws back under the sand line, and trembles at the end
		_place(M.n, at, side, 0.08 + 0.30 * w * sqrt(w) + 0.02 * sin(M.t * 60.0) * w * _calm())
	else:
		var k := 1.0 - clampf(left / SWING, 0.0, 1.0)
		_place(M.n, at, side, 0.38 * (1.0 - k * k))


## The mallet on its way between the boss (k = 0) and where it stands now (k = 1), turning around its middle and growing as it comes.
func _throw(n: MeshInstance3D, from: Vector3, side: float, k: float) -> Vector3:
	var rest: Transform3D = n.transform
	var c: Vector3 = from.lerp(rest.origin, k) + Vector3(-side * 1.1, 0.6, 1.4) * 2.0 * k * (1.0 - k)
	var full: float = rest.basis.get_scale().x
	var size := lerpf(0.27 * full, full, smoothstep(0.0, 0.8, k))
	var turn := Basis(Vector3(0, 0, 1), side * (1.0 - k) * TAU * 1.75) * rest.basis.orthonormalized()
	n.transform = Transform3D(turn.scaled(Vector3.ONE * size), c - turn.y * size * 0.9 * (1.0 - k))
	return c


## The mallet lies along the sand with its head under the column, and turns around the hand at the other end: `low` = cells from the head to the
## column (0 = touching it, below 0 = carrying it up). It stands in front of the dune, as big and where it would be seen at the board.
func _place(n: MeshInstance3D, at: Vector3, side: float, low: float) -> void:
	var reach: float = fx.copy.LEN * BIG
	var touch := at + Vector3(0, -HEAD * BIG, 0)
	var hand := touch + Vector3(cos(0.09) * side, sin(0.09), 0.0) * reach
	var up := asin(clampf(sin(0.09) + low / reach, -0.9, 0.9))
	var d := Vector3(cos(up) * side, sin(up), 0.10).normalized()
	var head: Vector3 = fx.over(hand - d * reach, FRONT)
	var x := d.cross(Vector3(0, 0, 1)).normalized()
	n.transform = Transform3D(Basis(x, d, x.cross(d)).scaled(Vector3.ONE * BIG * fx.nearer(FRONT)), head)


func _on_rise(col: int, step: int) -> void:
	_rises = _rises.filter(func(R): return R.col != col)
	_rises.append({"col": col, "t": 0.0, "step": step, "down": false})
	if _mallet != null and _mallet.col == col:
		_mallet.struck = true
		_mallet.since = 0.0
		_mallet.blow = step
	var foot := _foot(col)
	var at: Vector3 = fx.over(foot, FRONT + 0.6)
	var first := step == 1
	_ring(foot + Vector3(0, 0, fx.FACE_Z), 0.60, 2.0 if first else 1.6, 0.42, "hide", 1.0, 3.0 if first else 2.0, 0.0)
	fx.grains(at, 24 if first else 16, 1.6, 3.8, [fx.SKIN, Color("e0b07a"), Color("c98a52"), Color("8a5a36")], 0.36, 2.6, 0.07)
	fx.chips(at, 9 if first else 6, 2.6, [fx.ZIG, fx.SKIN, fx.WOOD, Color("b79a72")], 0.08)
	fx.barrel._waves.append({"at": Vector3(foot.x, foot.y + 0.46, 0.0), "t": 0.0, "boss": true})
	for r in range(Board.ROWS - game.board.column_height(col), Board.ROWS):       # sand shaken out of the gaps at both sides
		for s in [-1.0, 1.0]:
			game._sand_grain(Vector3(col + 0.5 + 0.47 * s, fx.board_pos(Vector2i(col, r)).y + randf_range(-0.4, 0.4), 0.62), Vector3(0.5 * s * randf(), randf_range(-0.2, 0.9), 0.4), randf_range(0.4, 0.8), randf_range(0.05, 0.09))
	game._shake(0.42 if first else 0.26)
	game._hitstop(0.07 if first else 0.035)
	Settings.haptic(60 if first else 36, 1.0 if first else 0.7)
	mallet_struck.emit(col, step)


## Added to whatever the block is doing: the marked column trembles before the blow and is thrown up by it. [offset, rotation, scale] or [].
func column(P: Dictionary, b, _delta: float) -> Array:
	var mine: bool = _mallet != null and P.cell.x == _mallet.col
	if shade > 0.0 or P.has("back"):
		if shade <= 0.0:
			P.erase("back")
			game._ip(P.mi, "dim", 0.0)
		elif not mine and not signals.has(int(b.uid)) and not gongs.has(int(b.uid)):
			P.back = true
			game._ip(P.mi, "dim", 1.15 * shade)
	var up := float(Board.ROWS - 1 - P.cell.y)
	var c := _calm()
	# a blue lotus on white would go out in the light of the blow: a block with pale paint takes less of it
	var shy := 1.0 - 0.80 * smoothstep(0.55, 0.80, fx.paint(P.key).get_luminance()) if fx.plain(P.key) else 1.0
	if mine and not _mallet.struck and _mallet.t > FLIGHT * 0.7:
		var w := clampf((_mallet.t - FLIGHT * 0.7) / 0.5, 0.0, 1.0)
		# a light climbs it again and again, the way the blow will go
		var x := fposmod(_mallet.t * 11.0 - up, 9.0)
		game._ip(P.mi, "heat", w * (0.10 + 0.40 * exp(-x * 0.7)) * shy)
		return [Vector3(sin(game.time * 66.0 + up) * 0.018 * w * c, 0.0, 0.10 * w), Vector3(0, 0, sin(game.time * 58.0 + up * 2.0) * 0.016 * w * c), Vector3.ONE * (1.0 + 0.05 * w)]
	for R in _rises:
		if R.col != P.cell.x:
			continue
		P.born = 0.0
		var t: float = R.t
		var e: float = fx.barrel._key(LIFT, t - up * 0.004)
		if not R.down and t > 0.27:                      # the column comes down on its seat
			R.down = true
			game._shake(0.12)
			var foot := _foot(R.col) + Vector3(0, 0, 0.3)
			fx.grains(foot, 12, 0.8, 2.2, [Color("e0b07a"), Color("a8703c")], 0.40, 0.8, 0.075)
		var wave := t - up * 0.020
		if wave > 0.0 and wave < 0.4:
			game._ip(P.mi, "heat", 0.5 * exp(-wave * 9.0) * shy)
			game._ip(P.mi, "flash", 0.25 * exp(-wave * 20.0) * Settings.flash_scale() * shy)
		var speed := exp(-pow((t - 0.10) / 0.055, 2.0))
		var seat := 0.0 if t < 0.27 else exp(-(t - 0.27) * 15.0) * cos((t - 0.27) * 36.0)
		var press := exp(-pow(t / 0.035, 2.0)) * maxf(0.0, 1.0 - up * 0.25)     # the lowest blocks take the blow
		return [Vector3(0.0, e - 1.0, 0.16 * smoothstep(0.0, 0.05, t) * (1.0 - smoothstep(0.24, 0.32, t))),
			Vector3(0, 0, 0.05 * c * exp(-t * 9.0) * sin(t * 48.0 + up * 1.9)),
			Vector3(1.0 - 0.07 * speed + 0.07 * seat + 0.16 * press, 1.0 + 0.10 * speed - 0.08 * seat - 0.18 * press, 1.0)]
	return []


# =====================================================================================================
# What flies
# =====================================================================================================

func _fly(delta: float) -> void:
	for C in _comets:
		C.t += delta
		var P = fx.piece_of(C.uid)
		if P == null:
			C.t = C.dur
			continue
		var u := clampf(C.t / C.dur, 0.0, 1.0)
		var k := u * u * (1.6 - 0.6 * u)
		var to: Vector3 = P.pos + Vector3(0, 0, fx.FACE_Z + 0.1)
		var at: Vector3 = C.from.lerp(to, k) + Vector3(C.bow, 0.0, 0.8) * 4.0 * k * (1.0 - k) * 0.5
		_trail(C.last, at, C.kind, 1.0 + 0.3 * k)
		C.last = at
		if u >= 1.0 and C.from.y > 0.0 and C.kind == "ember" and not C.has("told"):
			C.told = true
			_banner("BANNER_CURSE_SIGNAL", "set_signal")
	_comets = _comets.filter(func(C): return C.t < C.dur)


func _trail(a: Vector3, b: Vector3, kind: String, power: float) -> void:
	var col := Color(1.0, 0.30, 0.08) if kind == "ember" else Color(0.58, 0.26, 1.0)
	var steps := clampi(int(a.distance_to(b) / 0.09), 1, 14)
	for i in steps:
		var p := a.lerp(b, float(i + 1) / steps)
		# light adds up to white over the blue of the board: the colour of the trail comes from solid flakes, the light only warms them
		game._spark(p, col * 0.05, Vector3.ZERO, 0.20, 0.50 * power)
		if game.sand_grains.size() < game.MAX_SAND_GRAINS:
			var life := randf_range(0.26, 0.52)
			var g := {"p": p + Vector3(randf_range(-0.07, 0.07), randf_range(-0.07, 0.07), 0.0), "v": Vector3(randf_range(-0.5, 0.5), randf_range(-0.3, 0.7), 0.2),
				"life": life, "max": life, "s": randf_range(0.08, 0.17) * power,
				"c": fx._flat([EMBER, EMBER, fx.BRASS, Color("7a2a18")] if kind == "ember" else [VIOLET, VIOLET, LILAC, Color("5b2fb0")])}
			game.sand_grains.append(g)
			if kind == "violet":
				_dust.append(g)
				if _dust.size() > 160:
					_dust = _dust.slice(80)
	game._spark(b, (Color(1.0, 0.60, 0.22) if kind == "ember" else Color(0.70, 0.44, 1.0)) * 0.55, Vector3.ZERO, 0.05, 0.50 * power)


## A ring that leaves from the outline of a block (square 1) or from a point (0), at `at`, the middle of what sends it.
func _ring(at: Vector3, r0: float, reach: float, dur: float, kind: String, wide: float, ridges := 0.0, square := 1.0) -> void:
	var n: MeshInstance3D = _rings.pop_back() if not _rings.is_empty() else null
	if n == null:
		n = MeshInstance3D.new()
		n.mesh = fx._ripple_quad
		n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(n)
	n.material_override = _ring_mats[kind]
	n.position = at
	n.set_instance_shader_parameter("ridges", ridges if ridges > 0.0 else (1.0 if kind != "violet" else 2.0))
	n.set_instance_shader_parameter("gap", 0.24)
	n.set_instance_shader_parameter("wide", wide)
	n.set_instance_shader_parameter("inner", r0 - 0.03)
	fx.act(n, dur, 0.0, _rings, func(m: MeshInstance3D, k: float, _t: float) -> void:
		m.set_instance_shader_parameter("front", lerpf(r0, reach, 1.0 - (1.0 - k) * (1.0 - k)))
		m.set_instance_shader_parameter("square", square * (1.0 - smoothstep(0.0, 0.5, k)))
		m.set_instance_shader_parameter("power", 1.0 - smoothstep(0.50, 1.0, k)))
