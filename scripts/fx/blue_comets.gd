extends Control
## The magic of the blue mummies (creator's pick "Cometas", 2026-12-22): two comets of blue fire leave the hands of the boss,
## sweep under the portraits, over the HUD, and burst in the well, each one where its mummy will fall. `land` is called at the
## bursts. Built by boss_fight, in the space of the HUD layer.

const COMET := preload("res://scripts/fx/blue_comet.gdshader")
const BURST := preload("res://scripts/fx/blue_burst.gdshader")
const NOISE := "res://assets/ui/nilo/alive/noise.png"
const FLY := 0.52                # s from the hands to the well
const STEP := 0.05               # s between the two
const LAND := FLY + STEP
const BLAZE := 0.46              # s of a burst
const LIFE := LAND + 0.75        # the last sparks go out
const SWEEP := Vector2(215, 34)  # how far to the side they swing before they dive
const WIDTH := 92.0
const TAIL := 0.52               # share of the flight that the tail shows
const RIBS := 26

var game
var land: Callable
var t := 0.0
var _shots: Array = []           # {from, ctrl, to, t0, node, burst}
var _marks: Array = []           # sparks {p, v, l, m, s}
var _over: Control
var _landed := false
var _rng := RandomNumberGenerator.new()


## From the hands to one point per mummy.
func setup(p_game, hands: Vector2, targets: Array) -> void:
	game = p_game
	mouse_filter = MOUSE_FILTER_IGNORE
	_rng.randomize()
	targets = targets.duplicate()
	targets.sort_custom(func(a, b): return a.x < b.x)
	for i in targets.size():
		var side := Vector2(-1.0 if i == 0 else 1.0, 1.0)
		var node := Control.new()
		node.mouse_filter = MOUSE_FILTER_IGNORE
		node.material = _mat(COMET, 0.31 * i)
		add_child(node)
		var s := {"from": hands + Vector2(16, 0) * side, "ctrl": hands + SWEEP * side, "to": targets[i], "t0": STEP * i,
			"node": node, "burst": null}
		node.draw.connect(_draw_comet.bind(s))
		_shots.append(s)
	_over = Control.new()
	_over.mouse_filter = MOUSE_FILTER_IGNORE
	_over.draw.connect(_draw_sparks)
	add_child(_over)


func _mat(shader: Shader, seed_v: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("noise_tex", load(NOISE))
	m.set_shader_parameter("seed", seed_v)
	m.set_shader_parameter("glare", Settings.flash_scale())
	return m


func flying() -> bool:
	return not _landed


func _process(delta: float) -> void:
	if game.game_over:
		queue_free()
	if game.paused or game.choosing_upgrade or game.game_over:
		return
	t += delta
	for s in _shots:
		s.node.material.set_shader_parameter("t", t)
		s.node.queue_redraw()
		var after: float = t - float(s.t0) - FLY
		if after < 0.0:
			continue
		if s.burst == null:
			s.burst = _burst(s.to)
		s.burst.material.set_shader_parameter("k", clampf(after / BLAZE, 0.0, 1.0))
		s.burst.visible = after < BLAZE
	for q in _marks:
		q.l -= delta
		q.v *= 1.0 - minf(1.0, 2.4 * delta)
		q.p += q.v * delta
	_marks = _marks.filter(func(q): return q.l > 0.0)
	_over.queue_redraw()
	if not _landed and t >= LAND:
		_landed = true
		land.call()
	if t >= LIFE:
		queue_free()


func _burst(at: Vector2) -> ColorRect:
	var r := ColorRect.new()
	r.mouse_filter = MOUSE_FILTER_IGNORE
	r.size = Vector2(290, 290)
	r.position = at - r.size * 0.5
	r.material = _mat(BURST, _rng.randf())
	r.material.set_shader_parameter("px", r.size)
	add_child(r)
	move_child(_over, -1)
	for i in 26:
		var a := _rng.randf_range(0.0, TAU)
		var l := _rng.randf_range(0.30, 0.62)
		_marks.append({"p": at, "v": Vector2(cos(a), sin(a)) * _rng.randf_range(120.0, 620.0), "l": l, "m": l,
			"s": _rng.randf_range(3.0, 8.0)})
	return r


func _at(s: Dictionary, u: float) -> Vector2:
	var k := u * u * (1.55 - 0.55 * u)      # it leaves slowly and arrives fast
	return (s.from as Vector2).lerp(s.ctrl, k).lerp((s.ctrl as Vector2).lerp(s.to, k), k)


## A ribbon along the last instants of the flight: UV.x 0 at the head, 1 at the end of the tail.
func _draw_comet(s: Dictionary) -> void:
	var u := (t - float(s.t0)) / FLY
	if u <= 0.0 or u >= 1.0 + TAIL:
		return
	var pts: Array = []
	for i in RIBS + 1:
		pts.append(_at(s, clampf(u - TAIL * float(i) / RIBS, 0.0, 1.0)))
	var half := WIDTH * 0.5 * clampf(u / 0.16, 0.25, 1.0)
	var white := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	for i in RIBS:
		var a: Vector2 = pts[i]
		var b: Vector2 = pts[i + 1]
		if a.distance_squared_to(b) < 0.01:
			continue
		var da: Vector2 = ((pts[maxi(i - 1, 0)] as Vector2) - b).normalized().orthogonal() * half
		var db: Vector2 = (a - (pts[mini(i + 2, RIBS)] as Vector2)).normalized().orthogonal() * half
		var u0 := float(i) / RIBS
		var u1 := float(i + 1) / RIBS
		s.node.draw_primitive(PackedVector2Array([a + da, b + db, b - db]), white,
			PackedVector2Array([Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1)]))
		s.node.draw_primitive(PackedVector2Array([a + da, b - db, a - da]), white,
			PackedVector2Array([Vector2(u0, 0), Vector2(u1, 1), Vector2(u0, 1)]))


func _draw_sparks() -> void:
	for q in _marks:
		var k: float = float(q.l) / float(q.m)
		var way: Vector2 = (q.v as Vector2).normalized() * float(q.s) * (0.5 + 0.5 * k)
		if way.length() < 0.6:
			continue
		for c in [[1.4, Color("0a1a6a")], [1.0, Color("3f9bff").lerp(Color("dcf6ff"), k)]]:
			var w: Vector2 = way * float(c[0])
			_over.draw_colored_polygon(PackedVector2Array([q.p + w * 1.6, q.p + w.orthogonal() * 0.7, q.p - w * 2.4,
				q.p - w.orthogonal() * 0.7]), c[1])
