extends "res://scripts/fx/ra_comets.gd"
## The Flight of the Falcon (fourth curse of Ra, GDD §8.4): the bird leaves the hands of the boss, stoops over the board, strikes the
## card of the player's fullest spell and flies home with part of its charge. The bird is cut from a real pectoral of the
## Twelfth Dynasty (The Met, CC0): tools/art/make_ra_falcon.py. `land` is called at the strike.

const BIRD := preload("res://scripts/fx/ra_falcon.gdshader")
const T_BODY := preload("res://assets/art/vfx/ra_falcon_body.png")
const T_WING := preload("res://assets/art/vfx/ra_falcon_wing.png")
const SHOULDER := Vector2(120, 148)      # of the wing, in its picture
const HEART := Vector2(180, 268)         # of the body, between the shoulders
const BIRTH := 0.28
const HIT := 1.20
const HOME := 0.62
const REST := 0.35                       # the last sparks go out
const BIG := 0.42                        # scale of the pictures over the board

var loot_col := Color("ffd070")          # the colour of the spell it robs
var stole := false                       # set by `land`: nothing is carried home when the spell got away
var _bird: Control
var _wings: Array = []
var _body: Control
var _path_a: Array = []                  # cubic to the card
var _path_b: Array = []                  # cubic home
var _tails: Array = []
var _trail: Array = []                   # last places of the bird {p, t}
var _blaze_node: ColorRect = null
var _blaze_t := 0.0
var _low := false                        # under the portraits and the timer, where it leaves and where it comes home


func fly(p_game, hands: Vector2, card: Vector2, col: Color) -> void:
	game = p_game
	loot_col = col
	mouse_filter = MOUSE_FILTER_IGNORE
	_rng.randomize()
	# down the right pillar and home up the left one: the xN of the river stays in sight between the two
	_path_a = [hands, Vector2(740, hands.y - 20), Vector2(790, card.y + 330), card]
	_path_b = [card, Vector2(-70, card.y - 260), Vector2(40, hands.y + 20), hands]
	for i in 3:
		var tail := Control.new()
		tail.mouse_filter = MOUSE_FILTER_IGNORE
		tail.material = _mat(COMET, 0.37 * i)
		tail.draw.connect(_draw_tail.bind(tail, i))
		add_child(tail)
		_tails.append(tail)
	_bird = Control.new()
	_bird.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_bird)
	for side in [1.0, -1.0]:
		var w := _part(T_WING, SHOULDER, 0.13 * side)
		w.position = Vector2(26.0 * side, 0)
		w.scale.x = side
		_wings.append(w)
	_body = _part(T_BODY, HEART, 0.4)
	_over = Control.new()
	_over.mouse_filter = MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_sparks)
	add_child(_over)
	_pose(0.0)


## One piece of the bird, drawn wider than its picture: room for the flames behind it.
func _part(tex: Texture2D, at: Vector2, seed_v: float) -> Control:
	var c := Control.new()
	c.mouse_filter = MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = BIRD
	m.set_shader_parameter("noise_tex", load(NOISE))
	m.set_shader_parameter("seed", seed_v)
	c.material = m
	var sz := tex.get_size()
	var g := Rect2(-at - sz * 0.25, sz * 1.5)
	c.draw.connect(func() -> void:
		c.draw_polygon(PackedVector2Array([g.position, Vector2(g.end.x, g.position.y), g.end, Vector2(g.position.x, g.end.y)]),
			PackedColorArray([Color.WHITE]),
			PackedVector2Array([Vector2(-0.25, -0.25), Vector2(1.25, -0.25), Vector2(1.25, 1.25), Vector2(-0.25, 1.25)]), tex))
	_bird.add_child(c)
	return c


static func _cubic(p: Array, u: float) -> Vector2:
	return (p[0] as Vector2).bezier_interpolate(p[1], p[2], p[3], u)


## Place on the flight at the time `at`.
func _place(at: float) -> Vector2:
	if at < BIRTH:
		return _path_a[0]
	if at < HIT:
		var u := (at - BIRTH) / (HIT - BIRTH)
		return _cubic(_path_a, u * (0.62 + 0.38 * u * u))      # it opens its wings, then stoops
	var v := clampf((at - HIT) / HOME, 0.0, 1.0)
	return _cubic(_path_b, v * v * (3.0 - 2.0 * v))


## Where the bird is over the board, in cells of the well (x right, y down); far away when it is not there.
func over_board() -> Vector2:
	if t >= HIT + HOME:
		return Vector2(-99, -99)
	var px: Vector2 = game.board.get_global_transform_with_canvas().affine_inverse() * (get_global_transform_with_canvas() * _bird.position)
	return px / Board.CELL


func flying() -> bool:
	return t < HIT


func _process(delta: float) -> void:
	if game.game_over:
		queue_free()
	if game.paused or game.choosing_upgrade or game.game_over or game.spells.ankh_phase != "":
		return
	t += delta
	var low := t < 0.66 or t > HIT + HOME * 0.5
	if low != _low:
		_low = low
		game.hud.move_child(self, game.hud_top.get_index() if low else game.aim_overlay.get_index() - 1)
	_trail.push_front({"p": _place(t), "t": t})
	while _trail.size() > 40 or (_trail.size() > 2 and t - float(_trail[-1].t) > 0.42):
		_trail.pop_back()
	_pose(delta)
	for q in _marks:
		q.l -= delta
		q.v *= 1.0 - minf(1.0, 2.4 * delta)
		q.p += q.v * delta
	_marks = _marks.filter(func(q): return q.l > 0.0)
	if t > BIRTH and t < HIT + HOME * 0.9:
		_shed(delta)
	_over.queue_redraw()
	if _blaze_node == null:
		_blaze(_path_a[0], 0.8)
	_blaze_node.material.set_shader_parameter("k", clampf((t - _blaze_t) / BLAZE, 0.0, 1.0))
	_blaze_node.visible = t - _blaze_t < BLAZE
	if not _landed and t >= HIT:
		_landed = true
		_blaze(_path_a[3], 1.0)
		land.call()
	if t >= HIT + HOME + REST:
		queue_free()


## Embers fall from the feathers; on the way home they have the colour of the stolen charge.
func _shed(delta: float) -> void:
	for i in int(delta * 130.0 + _rng.randf()):
		var l := _rng.randf_range(0.25, 0.55)
		var at := Vector2(_rng.randf_range(-90, 90), _rng.randf_range(-40, 40)).rotated(_bird.rotation)
		var mark := {"p": _bird.position + at, "v": Vector2(_rng.randf_range(-40, 40), _rng.randf_range(20, 160)), "l": l, "m": l,
			"s": _rng.randf_range(2.0, 5.0)}
		if t > HIT and stole:
			mark["col"] = loot_col.lightened(0.25)
			mark["s"] = _rng.randf_range(4.0, 8.0)
		_marks.append(mark)


func _blaze(at: Vector2, size: float) -> void:
	if _blaze_node != null:
		_blaze_node.queue_free()
	_blaze_node = _burst(at)
	_blaze_node.pivot_offset = _blaze_node.size * 0.5
	_blaze_node.scale = Vector2.ONE * size
	_blaze_t = t
	move_child(_blaze_node, _bird.get_index())


func _pose(delta: float) -> void:
	var ahead := _place(t + 0.02) - _place(t - 0.02)
	if t < BIRTH + 0.03:
		ahead = Vector2(0.6, 0.25)
	elif t > HIT - 0.02 and t < HIT + 0.05:
		ahead = Vector2(-1.0, -0.2)
	_bird.position = _place(t)
	var way := ahead.angle() + PI * 0.5
	_bird.rotation = way if delta <= 0.0 else lerp_angle(_bird.rotation, way, 1.0 - exp(-delta * 26.0))
	# the wings open at birth, fold in the stoop, brake at the strike and beat on the way home
	var fold := 0.0
	var sc := BIG
	var heat := 0.0
	if t < BIRTH:
		var u := t / BIRTH
		fold = lerpf(78.0, -12.0, 1.0 - pow(1.0 - u, 3.0))
		sc = BIG * lerpf(0.12, 0.92, 1.0 - pow(1.0 - u, 2.0))
		heat = 1.0 - u
	elif t < HIT:
		var u := (t - BIRTH) / (HIT - BIRTH)
		fold = lerpf(-12.0, 54.0, smoothstep(0.22, 0.60, u)) - 72.0 * smoothstep(0.86, 1.0, u)
		sc = BIG * lerpf(0.92, 1.12, smoothstep(0.0, 0.5, u)) * lerpf(1.0, 0.86, smoothstep(0.6, 1.0, u))
		heat = 0.35 * smoothstep(0.55, 1.0, u)
	else:
		var u := clampf((t - HIT) / HOME, 0.0, 1.0)
		fold = 14.0 - 34.0 * cos(u * TAU * 2.0) * (1.0 - u * 0.5)
		sc = BIG * lerpf(0.96, 0.10, u * u * u)
		heat = maxf(0.0, 0.8 - u * 4.0)
	_bird.visible = t < HIT + HOME
	_bird.scale = Vector2.ONE * sc
	var a := deg_to_rad(fold)
	for i in 2:
		_wings[i].rotation = a if i == 0 else -a
		_fire(_wings[i], Vector2(0, 1).rotated(-a), T_WING.get_size(), 190.0, heat)
	_fire(_body, Vector2(0, 1), T_BODY.get_size(), 230.0, heat)
	for tail in _tails:
		tail.material.set_shader_parameter("t", t)
		tail.queue_redraw()


func _fire(part: Control, way: Vector2, sz: Vector2, length: float, heat: float) -> void:
	var m: ShaderMaterial = part.material
	m.set_shader_parameter("t", t)
	m.set_shader_parameter("glare", Settings.flash_scale())
	m.set_shader_parameter("heat", heat * Settings.flash_scale())
	m.set_shader_parameter("back", way * length / sz)


## Ribbons of fire along the last instants of the flight: one behind the body, one behind each wing.
func _draw_tail(node: Control, i: int) -> void:
	if _trail.size() < 4 or t >= HIT + HOME:
		return
	var n := _trail.size()
	var k_size: float = _bird.scale.x / BIG
	var half := (34.0 if i == 0 else 15.0) * k_size
	var side := (0.0 if i == 0 else (78.0 if i == 1 else -78.0)) * k_size
	var pts: Array = []
	var ups: Array = []
	for k in n:
		var a: Vector2 = _trail[maxi(k - 1, 0)].p
		var b: Vector2 = _trail[mini(k + 1, n - 1)].p
		var up := (a - b).normalized().orthogonal() if a.distance_squared_to(b) > 0.01 else Vector2.ZERO
		ups.append(up)
		pts.append((_trail[k].p as Vector2) + up * side * (1.0 - 0.5 * float(k) / n))
	var white := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	for k in n - 1:
		var a: Vector2 = pts[k]
		var b: Vector2 = pts[k + 1]
		if a.distance_squared_to(b) < 0.01 or ups[k] == Vector2.ZERO or ups[k + 1] == Vector2.ZERO:
			continue
		var u0 := float(k) / (n - 1)
		var u1 := float(k + 1) / (n - 1)
		var da: Vector2 = ups[k] * half
		var db: Vector2 = ups[k + 1] * half
		node.draw_primitive(PackedVector2Array([a + da, b + db, b - db]), white,
			PackedVector2Array([Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1)]))
		node.draw_primitive(PackedVector2Array([a + da, b - db, a - da]), white,
			PackedVector2Array([Vector2(u0, 0), Vector2(u1, 1), Vector2(u0, 1)]))
