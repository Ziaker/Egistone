extends Node3D
## Set, spell 4: the blocks to tap in time, and the musical blocks they turn into. Listens to scripts/modes/rhythm_game.gd.
## Look A "Salto": the lit block hops, then jumps high; it lands, all lit, exactly at its moment, on the beat.
## Look B "Luz que enche": a light opens from the middle of the block's own face up to its zigzag border, and reaches it at the moment.
## In both the light of the moment belongs to the time a tap counts (RHYTHM_WINDOW to each side) and is full at the moment itself.

const RhythmGame = preload("res://scripts/modes/rhythm_game.gd")
const MARCH := 0.30                     # how fast the zigzag walks round a musical block of look B
const LOST := 0.75                      # s a missed block takes to come back

var fx
var game
var look := 0
var shade := 0.0                        # 0..1 the rest of the board stepping back
var now := {}                           # uid -> {i} blocks of the running mini-game
var hits := {}                          # uid -> s since a good tap
var misses := {}                        # uid -> s since it was lost
var _seen = null


func tick(delta: float) -> void:
	var R = game.rhythm_game
	if R != null and R != _seen:
		_seen = R
		map(R)
		R.hit.connect(_on_hit)
		R.missed.connect(_on_miss)
	if R == null:
		_seen = null
		now.clear()
	shade = move_toward(shade, 1.0 if R != null else 0.0, delta * 4.0)
	for d in [hits, misses]:
		for uid in d.keys():
			d[uid] += delta
			if d[uid] > 1.5:
				d.erase(uid)


func map(R) -> void:
	now.clear()
	for i in R.cells.size():
		var c: Vector2i = R.cells[i]
		if game.board.grid[c.y][c.x] != null:
			now[int(game.board.grid[c.y][c.x].uid)] = i


func _on_hit(_i: int, cell: Vector2i) -> void:
	var b = game.board.grid[cell.y][cell.x]
	if b == null:
		return
	hits[int(b.uid)] = 0.0
	fx.rhythm_hit.emit(cell)
	var at: Vector3 = fx.board_pos(cell)
	var own: Color = fx.paint(game.NAMES[int(b.t)])
	if look == 0:
		fx.hoop(at + Vector3(0, 0, 0.42), 0.40, 1.55, 0.55, 0.95)
		fx.chips(at + Vector3(0, 0, 0.3), 6, 2.4, [fx.ZIG, fx.SKIN, own], 0.09)
	else:
		fx.ripple(at + Vector3(0, 0, 0.45), 0.35, 1.75, 0.50, 3, 0.26, 1.0)
	fx.grains(at + Vector3(0, 0, 0.3), 18, 1.8, 3.4, [fx.SKIN, fx.SKIN, own], 0.42, 1.0, 0.075)
	game._shake(0.12)
	Settings.haptic(24, 0.5)


func _on_miss(_i: int, cell: Vector2i) -> void:
	var b = game.board.grid[cell.y][cell.x]
	if b == null:
		return
	misses[int(b.uid)] = 0.0
	fx.rhythm_miss.emit(cell)
	var at: Vector3 = fx.board_pos(cell)
	fx.grains(at + Vector3(0, -0.1, 0.25), 9, 0.3, 0.9, [Color("7d6a5c"), Color("5d5058")], 0.3, 0.2, 0.06)


func pose(P: Dictionary, b, _delta: float) -> Array:
	var uid := int(b.uid)
	var R = game.rhythm_game
	if fx.plain(P.key):
		if misses.has(uid) and misses[uid] < LOST:
			return _pose_miss(P, misses[uid])
		if float(b.get("music", 0.0)) > 0.0 and b.s != Board.S.CLEAR:
			return _pose_music(P, uid)
		if R != null and now.has(uid):
			var i: int = now[uid]
			if R.is_lit(i) and String(R.results[i]) == "":
				return _pose_lit(P, R, i)
	if shade > 0.0:
		game._ip(P.mi, "dim", 0.92 * shade)
	return []


## k = 0 when it lights up, 1 at the moment.
func _pose_lit(P: Dictionary, R, i: int) -> Array:
	var left: float = R.moment_time(i) - R.elapsed
	var k: float = 1.0 - left / RhythmGame.RHYTHM_LEAD
	var w: float = RhythmGame.RHYTHM_WINDOW
	var hot := smoothstep(w, 0.03, left) if left > 0.0 else 1.0 - smoothstep(0.10, w, -left)
	game._ip(P.mi, "dim", 0.0)
	game._ip(P.mi, "glow", 0.0)                   # the game's own glow is orange and turns a blue symbol grey
	fx.wear(P, 2, look, clampf(k, 0.0, 1.0 if look == 0 else 1.2), hot, 0.0)
	if look == 0:
		var z := 0.0
		var sq := 0.0
		if k < 0.40:                              # the small hop counts the beat in
			var u := k / 0.40
			z = 0.30 * 4.0 * u * (1.0 - u)
		elif k < 0.50:                            # crouch
			sq = sin((k - 0.40) / 0.10 * PI)
		elif k < 1.0:                             # the jump: it touches the board at the moment
			var u := pow((k - 0.50) / 0.50, 0.75)    # up slowly, down fast: the light comes with the fall
			z = 4.0 * u * (1.0 - u)
		else:
			sq = exp(-(k - 1.0) * 14.0)
		return [Vector3(0, 0.30 * z, 0.35 + 0.9 * z), Vector3.ZERO,
			Vector3((1.0 + 0.24 * z) * (1.0 + 0.16 * sq), (1.0 + 0.24 * z) * (1.0 - 0.18 * sq), 1.0)]
	var up := 0.10 * smoothstep(0.0, 0.12, k)
	return [Vector3(0, 0, 0.30), Vector3.ZERO, Vector3.ONE * (1.0 + up + 0.10 * hot)]


func _pose_miss(P: Dictionary, t: float) -> Array:
	var k := smoothstep(0.0, 0.08, t) * (1.0 - smoothstep(LOST * 0.55, LOST, t))
	fx.wear(P, 2, look, 1.0, -1.0, k)
	game._ip(P.mi, "dim", 0.35 * k)
	var tilt := (0.16 if P.phase > PI else -0.16) * k
	return [Vector3(0, -0.09 * k + 0.02 * sin(t * 70.0) * exp(-t * 14.0), 0.02), Vector3(0, 0, tilt), Vector3(1.0 + 0.04 * k, 1.0 - 0.10 * k, 1.0)]


## A musical block on the board: it keeps the beat by itself until it is matched.
func _pose_music(P: Dictionary, uid: int) -> Array:
	var t: float = hits.get(uid, 9.0)
	var slam: float = exp(-t * 8.0) * cos(t * 30.0) if t < 0.8 else 0.0
	var calm := 0.35 if Settings.reduce_motion() else 1.0
	var late: float = P.phase / TAU * 0.12
	var k: float = fx.pulse(late)
	game._ip(P.mi, "dim", 0.0)
	var sc := Vector3(1.0 + 0.20 * slam, 1.0 - 0.18 * slam, 1.0)
	if t < 0.5:
		game._ip(P.mi, "flash", 0.35 * exp(-t * 16.0) * Settings.flash_scale())
	if look == 0:
		# a frame drum in a hand: tipped to one side per beat, with a quick rattle of its jingles
		fx.wear(P, 1, 2, maxf(k, exp(-t * 5.0)), 1.0, fposmod(fx.beat_t - late, 1.0))
		var x: float = fposmod(fx.beat_t - late, 1.0)
		var sway: float = sin((fx.beat_t - late) * PI) * 0.10 * calm + sin(x * 44.0) * exp(-x * 6.0) * 0.07 * calm
		var hop: float = absf(sin((fx.beat_t - late) * PI)) * 0.035 * calm
		return [Vector3(0, hop, 0.10 + 0.10 * absf(slam)), Vector3(0, 0, sway), sc * (1.0 + 0.03 * k * calm)]
	# the face stays lit as it was at the moment: bare hide, the symbol in ink, the zigzag walking round it; the beat swells it
	var x: float = fposmod(fx.beat_t - late, 1.0)
	fx.wear(P, 3, 1, maxf(k, exp(-t * 5.0)), 1.0, x, MARCH)
	var nod: float = 0.05 * sin((fx.beat_t - late) * PI) * calm
	return [Vector3(0, 0, 0.10 + 0.14 * k * calm), Vector3(0, 0, nod), sc * (1.0 + 0.10 * k * calm)]
