extends Node
## Prototype: the frieze of the brim breaks while the reflex time runs (Board.grace / Board.grace_time). film.gd puts it beside the real game.
## opt: "paredes" the pieces fall from both walls towards the middle
##      "pedra"   the pieces fall from above the stone that touched, towards the walls
##      "desaba"  the whole frieze cracks, small pieces fall, and it comes down at the end
## The bar is cut into real pieces: the painted face in relief, the pale plaster of the broken sides, the ink line around each one.

const BrimFrieze = preload("res://scripts/fx/brim_frieze.gd")
const X0 := -0.34                     # the pieces go a little into the walls
const X1 := 6.34
const TOP := 0.48
const BACK := -0.05
const LOOSE := 0.34                   # share of the time a piece hangs loose before it falls
const G := 17.0
const HEAL := 0.42

const INK_CODE := "shader_type spatial;
render_mode unshaded, cull_front, shadows_disabled;
instance uniform float loose = 0.0;
uniform vec3 ink : source_color;
void vertex() { VERTEX += NORMAL * 0.016 * mix(COLOR.r, 1.0, loose); }
void fragment() { ALBEDO = ink; }"

enum { HOLD, HANG, FALL, HOME }

class Piece:
	var mi: MeshInstance3D
	var c := Vector2.ZERO             # its middle, in the bar
	var area := 0.0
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

var opt := "paredes"
var game
var holder: Node3D
var pieces: Array[Piece] = []
var bits: MultiMeshInstance3D
var dust: Array = []                  # crumbs: {p, v, r, w, s, col, t}
var rng := RandomNumberGenerator.new()
var used := 0.0
var last := 0.0
var active := false


func _ready() -> void:
	process_priority = 101            # after the serpent (100): its dark takes the place of what fell


func _find():
	var main = get_tree().current_scene
	var g = main.current if main != null and "current" in main and is_instance_valid(main.current) else null
	return g if g != null and "brim_frieze" in g and g.brim_frieze != null and g.hud != null else null


func _process(dt: float) -> void:
	var g = _find()
	if g == null:
		return
	if g != game or holder == null or not is_instance_valid(holder):
		game = g
		_build()
	_tick(0.0 if game.paused or game.choosing_upgrade else dt)


# ---------------------------------------------------------------------------------------------------- the pieces

func _wob(p: Vector2) -> Vector2:
	return Vector2(sin(p.x * 37.0 + p.y * 61.0) + 0.6 * sin(p.x * 83.0 - p.y * 29.0 + 1.7), sin(p.y * 53.0 - p.x * 41.0 + 0.6) + 0.6 * sin(p.x * 71.0 + p.y * 97.0)) * 0.0085


func _build() -> void:
	pieces.clear()
	dust.clear()
	active = false
	used = 0.0
	last = 0.0
	rng.seed = 7
	holder = Node3D.new()
	game.brim_frieze.add_child(holder)
	holder.visible = false
	# the cut: a loose grid of points, two uneven rows, some wide and some small
	var seeds := PackedVector2Array()
	var x := X0 + 0.05
	var k := 0
	while x < X1:
		var wide := rng.randf_range(0.26, 0.44)
		if k % 3 == 1:
			seeds.append(Vector2(x + wide * 0.5, rng.randf_range(0.18, 0.30)))
		else:
			var h := rng.randf_range(0.20, 0.30)
			seeds.append(Vector2(x + wide * rng.randf_range(0.25, 0.75), h * 0.5 - 0.02))
			seeds.append(Vector2(x + wide * rng.randf_range(0.25, 0.75), h + 0.13))
		x += wide
		k += 1
	var face: StandardMaterial3D = game.brim_frieze.material_override.duplicate()
	face.next_pass = null
	face.cull_mode = BaseMaterial3D.CULL_BACK
	var ink := ShaderMaterial.new()
	ink.shader = Shader.new()
	ink.shader.code = INK_CODE
	ink.set_shader_parameter("ink", BrimFrieze.INK)
	face.next_pass = ink
	var plaster := StandardMaterial3D.new()
	plaster.albedo_color = Color("d8b683")
	plaster.roughness = 1.0
	plaster.metallic_specular = 0.1
	plaster.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in seeds.size():
		var poly := PackedVector2Array([Vector2(X0, 0), Vector2(X1, 0), Vector2(X1, TOP), Vector2(X0, TOP)])
		for j in seeds.size():
			if j == i or absf(seeds[j].x - seeds[i].x) > 1.6:
				continue
			poly = _half(poly, (seeds[i] + seeds[j]) * 0.5, seeds[j] - seeds[i])
			if poly.size() < 3:
				break
		if poly.size() < 3:
			continue
		var p := Piece.new()
		var rough := PackedVector2Array()
		for e in poly.size():
			var a := poly[e]
			var b := poly[(e + 1) % poly.size()]
			var n := maxi(1, roundi(a.distance_to(b) / 0.045))
			for q in n:
				var u := a.lerp(b, float(q) / n)
				var wob := _wob(u)
				if u.y < 0.0005 or u.y > TOP - 0.0005:
					wob.y = 0.0
				if u.x < X0 + 0.0005 or u.x > X1 - 0.0005:
					wob.x = 0.0
				rough.append(u + wob)
		var sum := Vector2.ZERO
		for u in rough:
			sum += u
		p.c = sum / rough.size()
		p.area = _area(rough)
		p.mi = MeshInstance3D.new()
		p.mi.mesh = _solid(rough, p.c)
		p.mi.set_surface_override_material(0, face)
		p.mi.set_surface_override_material(1, plaster)
		p.mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		p.mi.position = Vector3(p.c.x, p.c.y, 0)
		holder.add_child(p.mi)
		pieces.append(p)
	var bit := BoxMesh.new()
	bit.size = Vector3(1.0, 0.7, 0.55)
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.roughness = 1.0
	bit.material = bm
	bits = MultiMeshInstance3D.new()
	bits.multimesh = MultiMesh.new()
	bits.multimesh.transform_format = MultiMesh.TRANSFORM_3D
	bits.multimesh.use_colors = true
	bits.multimesh.mesh = bit
	bits.multimesh.instance_count = 160
	bits.multimesh.visible_instance_count = 0
	bits.custom_aabb = AABB(Vector3(-2, -14, -2), Vector3(10, 16, 4))
	bits.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	holder.add_child(bits)
	var tris := 0
	for p in pieces:
		for s in 2:
			tris += p.mi.mesh.surface_get_array_len(s) / 3
	print("MARK frieze %d pieces, %d tris" % [pieces.size(), tris])


func _half(poly: PackedVector2Array, m: Vector2, n: Vector2) -> PackedVector2Array:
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


func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return absf(a) * 0.5


func _depth(y: float) -> float:
	var pr: Array[Vector2] = BrimFrieze.PROFILE
	for i in range(1, pr.size() - 2):
		if y <= pr[i + 1].y:
			return lerpf(pr[i].x, pr[i + 1].x, clampf((y - pr[i].y) / maxf(pr[i + 1].y - pr[i].y, 0.0001), 0.0, 1.0))
	return pr[pr.size() - 2].x


## The painted face follows the relief of the bar; the sides go back to the wall.
func _solid(poly: PackedVector2Array, c: Vector2) -> ArrayMesh:
	var f := SurfaceTool.new()
	f.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pr: Array[Vector2] = BrimFrieze.PROFILE
	var big := PackedVector2Array()
	for u in poly:
		big.append(u * 1000.0)
	for i in range(1, pr.size() - 1):
		var a := pr[i]
		var b := pr[i + 1] if i < pr.size() - 2 else Vector2(pr[i].x, TOP)
		if b.y - a.y < 0.0001:
			continue
		var band := PackedVector2Array([Vector2(-2000, a.y * 1000.0), Vector2(9000, a.y * 1000.0), Vector2(9000, b.y * 1000.0), Vector2(-2000, b.y * 1000.0)])
		var nor := Vector3(0.0, a.x - b.x, b.y - a.y).normalized()
		for part in Geometry2D.intersect_polygons(big, band):
			var tri := Geometry2D.triangulate_polygon(part)
			for q in range(0, tri.size(), 3):
				var t := [part[tri[q]] / 1000.0, part[tri[q + 1]] / 1000.0, part[tri[q + 2]] / 1000.0]
				if (t[1] - t[0]).cross(t[2] - t[0]) > 0.0:         # clockwise seen from the front
					t = [t[0], t[2], t[1]]
				for u: Vector2 in t:
					f.set_normal(nor)
					f.set_color(Color(0, 0, 0))
					f.set_uv(Vector2((u.x - BrimFrieze.PIC.position.x) / BrimFrieze.PIC.size.x, 1.0 - u.y / BrimFrieze.PIC.size.y))
					f.add_vertex(Vector3(u.x - c.x, u.y - c.y, lerpf(a.x, b.x, clampf((u.y - a.y) / (b.y - a.y), 0.0, 1.0))))
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	var turn := 1.0 if _signed(poly) > 0.0 else -1.0
	for i in poly.size():
		var a := poly[i]
		var b := poly[(i + 1) % poly.size()]
		var d := (b - a).normalized() * turn
		var n := Vector3(d.y, -d.x, 0.0)
		var rim := 1.0 if (a.y < 0.001 and b.y < 0.001) or (a.y > TOP - 0.001 and b.y > TOP - 0.001) else 0.0
		var za := _depth(a.y)
		var zb := _depth(b.y)
		var q := [Vector3(a.x, a.y, za), Vector3(b.x, b.y, zb), Vector3(b.x, b.y, BACK), Vector3(a.x, a.y, za), Vector3(b.x, b.y, BACK), Vector3(a.x, a.y, BACK)]
		if (q[1] - q[0]).cross(q[2] - q[0]).dot(n) > 0.0:
			q = [q[0], q[2], q[1], q[3], q[5], q[4]]
		for u: Vector3 in q:
			s.set_normal(n)
			s.set_color(Color(rim, 0, 0))
			s.add_vertex(u - Vector3(c.x, c.y, 0))
	for q in Geometry2D.triangulate_polygon(big):             # the back, that was on the wall
		s.set_normal(Vector3(0, 0, -1))
		s.set_color(Color(0, 0, 0))
		s.add_vertex(Vector3(poly[q].x - c.x, poly[q].y - c.y, BACK))
	var m := ArrayMesh.new()
	f.commit(m)
	s.commit(m)
	return m


func _signed(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		a += p[i].cross(p[(i + 1) % p.size()])
	return a


# ---------------------------------------------------------------------------------------------------- the breaking

## When each piece falls, in shares of the time.
func _plan() -> void:
	var touch: Array[float] = []
	for c in 6:
		if game.board.grid[0][c] != null:
			touch.append(c + 0.5)
	rng.seed = 21
	var order := range(pieces.size())
	for i in range(order.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var q = order[i]
		order[i] = order[j]
		order[j] = q
	# one piece after the other, at an even pace: the nearest to where it starts goes first
	var near := func(p: Piece) -> float:
		var x := clampf(p.c.x, 0.0, 6.0)
		return minf(x, 6.0 - x) if opt == "paredes" else _reach(x, touch)
	var queue := pieces.duplicate()
	queue.sort_custom(func(a, b): return near.call(a) < near.call(b))
	for i in pieces.size():
		var p := pieces[i]
		p.s = HOLD
		p.t = 0.0
		p.off = Vector3.ZERO
		p.rot = Vector3.ZERO
		p.tilt = rng.randf_range(-0.10, 0.10)
		p.hang = Vector3(rng.randf_range(-0.012, 0.012), -rng.randf_range(0.012, 0.035), rng.randf_range(0.0, 0.02))
		var jit := rng.randf_range(-0.025, 0.025)
		match opt:
			"paredes", "pedra":
				p.at = clampf(0.10 + 0.80 * queue.find(p) / (pieces.size() - 1.0) + jit, 0.08, 0.91)
			_:
				var k := float(order[i]) / pieces.size()
				p.at = lerpf(0.22, 0.78, k) if p.area < 0.075 else 0.80 + 0.06 * k       # the end is seen before the offer covers it


func _reach(x: float, touch: Array[float]) -> float:
	var d := 9.0
	for c in touch:
		d = minf(d, absf(x - c))
	return d


func _tick(dt: float) -> void:
	var b = game.board
	var g: float = b.grace
	var still: bool = Settings.reduce_motion()
	if g > 0.0 and not active and not b.over:
		active = true
		_plan()
		holder.visible = true
		_bar(false)
	if not active:
		return
	var lost: bool = b.over or game.game_over
	var k: float = 1.0 if lost else clampf(g / b.grace_time, 0.0, 1.0)
	if g <= 0.0 and not lost and last > 0.0:            # saved: everything goes back to its place
		for p in pieces:
			if p.s != HOLD:
				p.s = HOME
				p.t = 0.0
				p.off.y = maxf(p.off.y, -4.5)
				p.from = p.off
				p.from_rot = Vector3(wrapf(p.rot.x, -PI, PI), wrapf(p.rot.y, -PI, PI), wrapf(p.rot.z, -PI, PI))
				p.lag = rng.randf_range(0.0, 0.12)
	last = 0.0 if lost else g
	var busy := g > 0.0 or lost
	for p in pieces:
		p.t += dt
		match p.s:
			HOLD:
				if k > 0.0 and k >= p.at - (LOOSE if opt != "desaba" else _early(p)):
					p.s = HANG
					p.t = 0.0
					_crumbs(p, 2)
			HANG:
				var u := minf(p.t / 0.10, 1.0)
				var sag := 1.0 if opt != "desaba" else 0.7 + 2.0 * k          # the whole bar opens little by little
				p.off = p.hang * u * sag
				p.rot = Vector3(0, 0, p.tilt * u * sag)
				if not still:
					p.rot.z += sin(p.t * 46.0 + p.c.x * 9.0) * 0.022 * exp(-p.t * 7.0)
				if k >= p.at:
					p.s = FALL
					p.t = 0.0
					var side := signf(p.c.x - 3.0) if opt != "pedra" else 0.0
					p.v = Vector3(rng.randf_range(-0.35, 0.35) - side * 0.15, rng.randf_range(-0.2, 0.7), 0)
					p.w = Vector3(rng.randf_range(-2.2, 2.2), rng.randf_range(-2.2, 2.2), rng.randf_range(-5.0, 5.0))
					_crumbs(p, 4)
			FALL:
				p.v.y -= G * dt
				p.off += p.v * dt
				p.off.z = move_toward(p.off.z, -0.30, dt * 2.0)          # behind the stones
				p.rot += p.w * dt
			HOME:
				busy = true
				var u := clampf((p.t - p.lag) / HEAL, 0.0, 1.0)
				var e := 1.0 - pow(1.0 - u, 3.0)
				p.off = p.from * (1.0 - e)
				p.rot = p.from_rot * (1.0 - e)
				if u >= 1.0:
					p.s = HOLD
					p.t = 0.0
		p.mi.visible = p.off.y > -13.0 and not (still and p.s == FALL)
		p.mi.position = Vector3(p.c.x, p.c.y, 0) + p.off
		p.mi.rotation = p.rot
		var loose: float = 0.0
		match p.s:
			HANG: loose = minf(p.t / 0.10, 1.0)
			FALL: loose = 1.0
			HOME: loose = 1.0 - clampf((p.t - p.lag) / HEAL, 0.0, 1.0)
		p.mi.set_instance_shader_parameter("loose", loose)
	_fall_crumbs(dt)
	_dark(dt)
	if not busy and dust.is_empty():
		active = false
		holder.visible = false
		_bar(true)


## In "desaba" the cracks run over the whole bar in the first part of the time.
func _early(p: Piece) -> float:
	return p.at - (0.04 + 0.62 * fposmod(p.c.x * 0.731 + p.c.y * 2.3, 1.0))


## The dark of the serpent stops above the frieze; where the end of the frieze fell, it comes down to the brim.
var _ends := [0.0, 0.0]

func _dark(dt: float) -> void:
	for e in 2:
		var gone := true
		for p in pieces:
			if (p.c.x < 0.35 if e == 0 else p.c.x > 5.65) and p.s != FALL and not (p.s == HOME and p.t < p.lag + HEAL * 0.6 and p.from.y < -0.3):
				gone = false
		_ends[e] = move_toward(_ends[e], 1.0 if gone else 0.0, dt / 0.18)
		if _ends[e] > 0.0:
			game.apep_alarm.edges[e].size.y = game.board.position.y - BrimFrieze.TALL * (1.0 - _ends[e])


## The whole bar, when nothing is broken: its picture goes away but its children stay.
func _bar(on: bool) -> void:
	game.brim_frieze.layers = 1 if on else 0


func _crumbs(p: Piece, n: int) -> void:
	if Settings.reduce_motion() or not Settings.gfx("gfx_ambient"):
		return
	var cols := [Color("d8b683"), Color("e8d3a8"), Color("c79c66"), Color("b5462c"), Color("2f5ea6"), Color("3a9a95")]
	for i in n:
		if dust.size() >= 160:
			return
		dust.append({"p": Vector3(p.c.x + rng.randf_range(-0.15, 0.15), p.c.y + rng.randf_range(-0.2, 0.05), 0.02), "v": Vector3(rng.randf_range(-0.7, 0.7), rng.randf_range(-0.3, 0.9), 0),
			"r": Vector3(rng.randf() * TAU, rng.randf() * TAU, rng.randf() * TAU), "w": Vector3(rng.randf_range(-9, 9), rng.randf_range(-9, 9), rng.randf_range(-9, 9)),
			"s": rng.randf_range(0.022, 0.060), "c": cols[rng.randi() % 3 if rng.randf() < 0.65 else rng.randi_range(3, 5)]})


func _fall_crumbs(dt: float) -> void:
	var i := 0
	while i < dust.size():
		var d = dust[i]
		d.v.y -= G * 0.8 * dt
		d.p += d.v * dt
		d.p.z = move_toward(d.p.z, -0.25, dt)
		d.r += d.w * dt
		if d.p.y < -12.0:
			dust.remove_at(i)
			continue
		bits.multimesh.set_instance_transform(i, Transform3D(Basis.from_euler(d.r).scaled(Vector3.ONE * d.s), d.p))
		bits.multimesh.set_instance_color(i, d.c)
		i += 1
	bits.multimesh.visible_instance_count = dust.size()
