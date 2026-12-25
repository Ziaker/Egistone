extends MeshInstance3D
## The frieze of the brim breaks while the reflex time runs (Board.grace of Board.grace_time): from above the stone that touched it, away towards
## the walls, one piece after the other at an even pace, so what is left of the bar is the time that is left. When the tower is saved the pieces
## go back to their places. The bar is cut into real pieces: the painted face in relief, the pale plaster of the broken sides, an ink line around
## each one. They fall behind the stones. One mesh and two passes for all of them (brim_break.gdshaderinc); at rest the whole bar is drawn instead.

const BrimFrieze = preload("res://scripts/fx/brim_frieze.gd")
const X0 := -0.34                     # the pieces go a little into the walls
const X1 := 6.34
const TOP := 0.48
const BACK := -0.05
const SLOTS := 128                    # the arrays of the shader: the pieces, then the crumbs
const CRUMBS := 92
const CHIPS := 18                     # the last crumbs are big: what the hit knocks off the bar
const FIRST := 0.10                   # share of the time at which the first piece falls, and the last: the end is seen before the offer covers it
const LAST := 0.90
const LOOSE := 0.34                   # share of the time a piece hangs loose before it falls
const G := 17.0
const HEAL := 0.42                    # seconds to go back to its place
const KNOCK := 0.90                   # how hard the screen shakes when a stone hits the brim, 0 to 1 (game._shake)
const JOLT := 0.075                   # how far the hit throws the bar up, in cells
const DEEP := -13.0                   # below the board
const PLASTER := [Color("d8b683"), Color("e8d3a8"), Color("c79c66"), Color("b5462c"), Color("2f5ea6"), Color("3a9a95")]

enum { HOLD, HANG, FALL, HOME }

class Piece:
	var c := Vector2.ZERO             # its middle, in the bar
	var at := 0.0                     # share of the time at which it falls
	var s := HOLD
	var t := 0.0
	var v := Vector3.ZERO
	var w := Vector3.ZERO
	var off := Vector3.ZERO
	var rot := Vector3.ZERO
	var hang := Vector3.ZERO          # where it slips to while it is loose
	var tilt := 0.0
	var from := Vector3.ZERO
	var from_rot := Vector3.ZERO
	var lag := 0.0

class Crumb:
	var on := false
	var p := Vector3.ZERO
	var v := Vector3.ZERO
	var r := Vector3.ZERO
	var w := Vector3.ZERO

static var _cut: ArrayMesh            # the same cut in every run
static var _middles := PackedVector2Array()

var game
var pieces: Array[Piece] = []
var crumbs: Array[Crumb] = []
var next_crumb := 0
var next_chip := 0
var shift := PackedVector4Array()
var spin := PackedVector4Array()
var rng := RandomNumberGenerator.new()
var active := false                   # the pieces stand in the place of the bar
var counting := false
var jolt := 9.0                       # seconds since the last hit
var gone := [0.0, 0.0]                # 1: the end of the bar at that wall has fallen. The dark of the serpent takes its place (apep_alarm.gd)


func setup(g) -> void:
	game = g
	if _cut == null:
		_make_cut()
	mesh = _cut
	for c in _middles:
		var p := Piece.new()
		p.c = c
		pieces.append(p)
	for i in CRUMBS:
		crumbs.append(Crumb.new())
	shift.resize(SLOTS)
	spin.resize(SLOTS)
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/brim_break.gdshader")
	m.set_shader_parameter("paint", load("res://assets/art/well/brim_frieze.png"))
	var ink := ShaderMaterial.new()
	ink.shader = load("res://scripts/fx/brim_break_ink.gdshader")
	ink.set_shader_parameter("ink", BrimFrieze.INK)
	m.next_pass = ink
	material_override = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	custom_aabb = AABB(Vector3(-2, -15, -2), Vector3(10, 17, 4))
	visible = false
	rng.seed = 21
	_lay()


## How many pieces are out of the bar.
func fallen() -> int:
	return pieces.reduce(func(n: int, p: Piece) -> int: return n + int(p.s == FALL), 0)


func _process(dt: float) -> void:
	var b = game.board
	if not active and b.grace <= 0.0:
		return
	_tick(0.0 if game.paused or game.choosing_upgrade else dt, b)


# ---------------------------------------------------------------------------------------------------- the breaking

func _tick(dt: float, b) -> void:
	var still: bool = Settings.reduce_motion()
	var lost: bool = b.over
	var on: bool = b.grace > 0.0 or lost
	if on and not counting:
		_plan(b)
		if b.grace < 0.1:             # a run that goes on from a save, with the stone already there, was not hit now
			_hit(b)
	elif counting and not on:
		_save()
	counting = on
	_whole(false)
	var k: float = 1.0 if lost else clampf(b.grace / b.grace_time, 0.0, 1.0)
	var busy := on
	for p in pieces:
		p.t += dt
		match p.s:
			HOLD:
				if on and k >= p.at - LOOSE:
					p.s = HANG
					p.t = 0.0
					_crumble(p, 2)
			HANG:
				var u := minf(p.t / 0.10, 1.0)
				p.off = p.hang * u
				p.rot = Vector3(0, 0, p.tilt * u)
				if not still:
					p.rot.z += sin(p.t * 46.0 + p.c.x * 9.0) * 0.022 * exp(-p.t * 7.0)
				if k >= p.at:
					p.s = FALL
					p.t = 0.0
					p.v = Vector3(rng.randf_range(-0.35, 0.35), rng.randf_range(-0.2, 0.7), 0)
					p.w = Vector3(rng.randf_range(-2.2, 2.2), rng.randf_range(-2.2, 2.2), rng.randf_range(-5.0, 5.0))
					_crumble(p, 4)
			FALL:
				p.v.y -= G * dt
				p.off += p.v * dt
				p.off.y = maxf(p.off.y, DEEP - 1.0)
				p.off.z = move_toward(p.off.z, -0.30, dt * 2.0)          # behind the stones
				p.rot += p.w * dt
			HOME:
				busy = true
				var e := 1.0 - pow(1.0 - _healed(p), 3.0)
				p.off = p.from * (1.0 - e)
				p.rot = p.from_rot * (1.0 - e)
				if e >= 1.0:
					p.s = HOLD
	busy = _fall_crumbs(dt) or busy
	_end(dt)
	jolt += dt
	get_parent().bump = JOLT * exp(-jolt * 8.0) * sin(jolt * 46.0) if not still else 0.0
	_lay()
	if not busy:
		_whole(true)


## When each piece falls: the nearest to a stone that touches the brim goes first.
func _plan(b) -> void:
	var touch: Array[float] = []
	for c in 6:
		if b.grid[0][c] != null:
			touch.append(c + 0.5)
	var near := func(p: Piece) -> float:
		return touch.reduce(func(d: float, x: float) -> float: return minf(d, absf(clampf(p.c.x, 0.0, 6.0) - x)), 9.0)
	var queue := pieces.duplicate()
	queue.sort_custom(func(a: Piece, z: Piece) -> bool: return near.call(a) < near.call(z))
	for i in queue.size():
		var p: Piece = queue[i]
		p.at = clampf(lerpf(FIRST, LAST, i / (queue.size() - 1.0)) + rng.randf_range(-0.025, 0.025), 0.08, 0.91)
		p.tilt = rng.randf_range(-0.10, 0.10)
		p.hang = Vector3(rng.randf_range(-0.012, 0.012), -rng.randf_range(0.012, 0.035), rng.randf_range(0.0, 0.02))


## A stone hits the bar from below: the screen shakes, the bar jumps, the stone is squashed and plaster flies to both sides, with a sound of its own.
func _hit(b) -> void:
	jolt = 0.0
	game._shake(KNOCK)
	game._sfx("brim_hit", 1.0, 0.0, 0.3)
	Settings.haptic(45, 0.8)
	var hits := range(6).filter(func(c: int) -> bool: return b.grid[0][c] != null)
	for c in hits:
		var uid = b.grid[0][c].uid
		if game.pieces.has(uid):
			game.pieces[uid].land = 0.28
			game.pieces[uid]["land_amp"] = 1.0
		for i in CHIPS / hits.size() + 4:
			var side := -1.0 if i % 2 == 0 else 1.0
			_crumb_at(Vector3(c + 0.5 + side * rng.randf_range(0.15, 0.5), rng.randf_range(-0.02, 0.10), 0.24), Vector3(side * rng.randf_range(0.6, 2.9), rng.randf_range(0.8, 3.0), 0), i >= 4)


## The tower was saved: every piece goes back to its place.
func _save() -> void:
	for p in pieces:
		if p.s == HANG or p.s == FALL:
			p.s = HOME
			p.t = 0.0
			p.off.y = maxf(p.off.y, -4.5)
			p.from = p.off
			p.from_rot = Vector3(wrapf(p.rot.x, -PI, PI), wrapf(p.rot.y, -PI, PI), wrapf(p.rot.z, -PI, PI))
			p.lag = rng.randf_range(0.0, 0.12)


static func _healed(p: Piece) -> float:
	return clampf((p.t - p.lag) / HEAL, 0.0, 1.0)


## The whole bar, or its pieces in the same place.
func _whole(on: bool) -> void:
	active = not on
	visible = not on
	(get_parent() as MeshInstance3D).layers = 1 if on else 0
	if on:
		gone = [0.0, 0.0]
		get_parent().bump = 0.0


## The dark comes down to the brim where the end of the bar has fallen, and waits for the pieces to be back before it leaves.
func _end(dt: float) -> void:
	for e in 2:
		var out := true
		for p in pieces:
			if (p.c.x < 0.35 if e == 0 else p.c.x > 5.65) and p.s != FALL and not (p.s == HOME and p.from.y < -0.3 and _healed(p) < 0.6):
				out = false
		gone[e] = move_toward(gone[e], 1.0 if out else 0.0, dt / 0.18)


func _crumble(p: Piece, n: int) -> void:
	for i in n:
		_crumb_at(Vector3(p.c.x + rng.randf_range(-0.15, 0.15), p.c.y + rng.randf_range(-0.2, 0.05), 0.02), Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.3, 0.9), 0))


func _crumb_at(p: Vector3, v: Vector3, chip := false) -> void:
	if Settings.reduce_motion() or not Settings.gfx("gfx_ambient"):
		return
	var d := crumbs[CRUMBS - CHIPS + next_chip if chip else next_crumb]
	if chip:
		next_chip = (next_chip + 1) % CHIPS
	else:
		next_crumb = (next_crumb + 1) % (CRUMBS - CHIPS)
	d.on = true
	d.p = p
	d.v = v
	d.r = Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU
	d.w = Vector3(rng.randf_range(-9, 9), rng.randf_range(-9, 9), rng.randf_range(-9, 9))


func _fall_crumbs(dt: float) -> bool:
	var any := false
	for d in crumbs:
		if d.on:
			d.v.y -= G * 0.8 * dt
			d.p += d.v * dt
			d.p.z = move_toward(d.p.z, -0.25, dt)
			d.r += d.w * dt
			d.on = d.p.y > DEEP + 1.0
			any = any or d.on
	return any


## Tells the shader where everything is.
func _lay() -> void:
	var still: bool = Settings.reduce_motion()
	for i in pieces.size():
		var p := pieces[i]
		var loose := 0.0
		match p.s:
			HANG: loose = minf(p.t / 0.10, 1.0)
			FALL: loose = 1.0
			HOME: loose = 1.0 - _healed(p)
		_put(i, p.off if p.off.y > DEEP and not (still and p.s == FALL) else Vector3(0, -99, 0), p.rot, loose)
	for i in CRUMBS:
		_put(pieces.size() + i, crumbs[i].p if crumbs[i].on else Vector3(0, -99, 0), crumbs[i].r, 0.0)
	for m in [material_override, material_override.next_pass]:
		m.set_shader_parameter("shift", shift)
		m.set_shader_parameter("spin", spin)


func _put(i: int, at: Vector3, r: Vector3, loose: float) -> void:
	var q := Quaternion.from_euler(r)
	shift[i] = Vector4(at.x, at.y, at.z, loose)
	spin[i] = Vector4(q.x, q.y, q.z, q.w)


# ---------------------------------------------------------------------------------------------------- the cut

## A loose row of points, some wide and some small, and the piece around each one; the crumbs come after them, at the origin.
static func _make_cut() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var seeds := PackedVector2Array()
	var x := X0 + 0.05
	var k := 0
	while x < X1:
		var wide := r.randf_range(0.26, 0.44)
		if k % 3 == 1:
			seeds.append(Vector2(x + wide * 0.5, r.randf_range(0.18, 0.30)))
		else:
			var h := r.randf_range(0.20, 0.30)
			seeds.append(Vector2(x + wide * r.randf_range(0.25, 0.75), h * 0.5 - 0.02))
			seeds.append(Vector2(x + wide * r.randf_range(0.25, 0.75), h + 0.13))
		x += wide
		k += 1
	_middles = PackedVector2Array()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	for i in seeds.size():
		var poly := PackedVector2Array([Vector2(X0, 0), Vector2(X1, 0), Vector2(X1, TOP), Vector2(X0, TOP)])
		for j in seeds.size():
			if j != i and absf(seeds[j].x - seeds[i].x) < 1.6 and poly.size() > 2:
				poly = _half(poly, (seeds[i] + seeds[j]) * 0.5, seeds[j] - seeds[i])
		if poly.size() > 2:
			_piece(st, _rough(poly))
	for i in CRUMBS:
		_crumb(st, _middles.size() + i, r.randf_range(0.022, 0.060) if i < CRUMBS - CHIPS else r.randf_range(0.10, 0.19), PLASTER[r.randi() % 3 if r.randf() < 0.65 else r.randi_range(3, 5)])
	assert(_middles.size() + CRUMBS <= SLOTS)
	_cut = st.commit()


## The part of a shape on this side of a line.
static func _half(poly: PackedVector2Array, m: Vector2, n: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var da := (a - m).dot(n)
		var db := (b - m).dot(n)
		if da <= 0.0:
			out.append(a)
		if (da < 0.0 and db > 0.0) or (da > 0.0 and db < 0.0):
			out.append(a.lerp(b, da / (da - db)))
	return out


## Uneven edges. The same point moves the same way in both pieces, so they still fit.
static func _rough(poly: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for e in poly.size():
		var a := poly[e]
		var b := poly[(e + 1) % poly.size()]
		var n := maxi(1, roundi(a.distance_to(b) / 0.045))
		for q in n:
			var u := a.lerp(b, float(q) / n)
			var wob := Vector2(sin(u.x * 37.0 + u.y * 61.0) + 0.6 * sin(u.x * 83.0 - u.y * 29.0 + 1.7), sin(u.y * 53.0 - u.x * 41.0 + 0.6) + 0.6 * sin(u.x * 71.0 + u.y * 97.0)) * 0.0085
			if u.y < 0.0005 or u.y > TOP - 0.0005:
				wob.y = 0.0
			if u.x < X0 + 0.0005 or u.x > X1 - 0.0005:
				wob.x = 0.0
			out.append(u + wob)
	return out


static func _depth(y: float) -> float:
	var pr: Array[Vector2] = BrimFrieze.PROFILE
	for i in range(1, pr.size() - 2):
		if y <= pr[i + 1].y:
			return lerpf(pr[i].x, pr[i + 1].x, clampf((y - pr[i].y) / maxf(pr[i + 1].y - pr[i].y, 0.0001), 0.0, 1.0))
	return pr[pr.size() - 2].x


## Three corners, turned so that the side of the normal is the one that shows.
static func _tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, n: Vector3) -> void:
	for u: Vector3 in ([a, c, b] if (b - a).cross(c - a).dot(n) > 0.0 else [a, b, c]):
		st.set_uv(Vector2((u.x - BrimFrieze.PIC.position.x) / BrimFrieze.PIC.size.x, 1.0 - u.y / BrimFrieze.PIC.size.y))
		st.add_vertex(u)


## The painted face follows the relief of the bar; the sides and the back are plaster.
static func _piece(st: SurfaceTool, poly: PackedVector2Array) -> void:
	var c := Vector2.ZERO
	var turn := 0.0
	var big := PackedVector2Array()      # the cutting of the engine rounds small numbers
	for i in poly.size():
		c += poly[i] / poly.size()
		turn += poly[i].cross(poly[(i + 1) % poly.size()])
		big.append(poly[i] * 1000.0)
	var id := float(_middles.size())
	_middles.append(c)
	var pr: Array[Vector2] = BrimFrieze.PROFILE
	st.set_color(Color(0, 0, 0, 0))
	st.set_custom(0, Color(c.x, c.y, id, 0.0))
	for i in range(1, pr.size() - 1):
		var a := pr[i]
		var b := pr[i + 1] if i < pr.size() - 2 else Vector2(pr[i].x, TOP)
		if b.y - a.y < 0.0001:
			continue
		var band := PackedVector2Array([Vector2(-2000, a.y * 1000.0), Vector2(9000, a.y * 1000.0), Vector2(9000, b.y * 1000.0), Vector2(-2000, b.y * 1000.0)])
		var n := Vector3(0.0, a.x - b.x, b.y - a.y).normalized()
		st.set_normal(n)
		for part in Geometry2D.intersect_polygons(big, band):
			var v: Array[Vector3] = []
			for u in part:
				v.append(Vector3(u.x / 1000.0, u.y / 1000.0, lerpf(a.x, b.x, clampf((u.y / 1000.0 - a.y) / (b.y - a.y), 0.0, 1.0))))
			var tri := Geometry2D.triangulate_polygon(part)
			for q in range(0, tri.size(), 3):
				_tri(st, v[tri[q]], v[tri[q + 1]], v[tri[q + 2]], n)
	st.set_color(Color(PLASTER[0].srgb_to_linear(), 1.0))
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var d := (b - a).normalized() * signf(turn)
		var n := Vector3(d.y, -d.x, 0.0)
		var rim := 1.0 if maxf(a.y, b.y) < 0.001 or minf(a.y, b.y) > TOP - 0.001 else 0.0
		st.set_normal(n)
		st.set_custom(0, Color(c.x, c.y, id, rim))
		_tri(st, Vector3(a.x, a.y, _depth(a.y)), Vector3(b.x, b.y, _depth(b.y)), Vector3(b.x, b.y, BACK), n)
		_tri(st, Vector3(a.x, a.y, _depth(a.y)), Vector3(b.x, b.y, BACK), Vector3(a.x, a.y, BACK), n)
	st.set_normal(Vector3(0, 0, -1))
	st.set_custom(0, Color(c.x, c.y, id, 0.0))
	var back := Geometry2D.triangulate_polygon(big)
	for q in range(0, back.size(), 3):
		_tri(st, Vector3(poly[back[q]].x, poly[back[q]].y, BACK), Vector3(poly[back[q + 1]].x, poly[back[q + 1]].y, BACK), Vector3(poly[back[q + 2]].x, poly[back[q + 2]].y, BACK), Vector3(0, 0, -1))


static func _crumb(st: SurfaceTool, id: int, s: float, col: Color) -> void:
	st.set_color(Color(col.srgb_to_linear(), 1.0))
	st.set_custom(0, Color(0, 0, id, 0))
	var h := Vector3(1.0, 0.7, 0.55) * s * 0.5
	for axis in 3:
		for side in [-1.0, 1.0]:
			var n := Vector3.ZERO
			n[axis] = side
			var u := Vector3.ZERO
			u[(axis + 1) % 3] = 1.0
			var w := Vector3.ZERO
			w[(axis + 2) % 3] = 1.0
			st.set_normal(n)
			_tri(st, (n - u - w) * h, (n + u - w) * h, (n + u + w) * h, n)
			_tri(st, (n - u - w) * h, (n + u + w) * h, (n - u + w) * h, n)
