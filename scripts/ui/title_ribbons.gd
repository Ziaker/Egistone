extends Control
## What the god of the title does to the menu ribbons (creator, 2026-12-22):
##   Ra      the heat of the sun reaches them: cloth warms, gold thread lights, the air over them bends
##   Anubis  they slide to the right edge and his lantern hangs in front of them; they arrive whole, catch the blue fire and
##           burn away round it (pick E); the hole stops growing, its rim never stops burning
##   Set     every strike of his drum shakes them; in a sandstorm they wave, the sand heaps up on them and runs off
## Added to the title screen by menu._dress_title(), once everything on it has its place.

const HEAT_SHADER := preload("res://scripts/fx/title_heat.gdshader")
const HAZE_SHADER := preload("res://scripts/fx/title_haze.gdshader")
const BURN_SHADER := preload("res://scripts/fx/title_burn.gdshader")
const LAMP_SHADER := preload("res://scripts/fx/title_lamp.gdshader")
const DRUM_SHADER := preload("res://scripts/fx/title_drum.gdshader")
const SHAKE_STEP := 0.045                      # Set: seconds the jolt takes from one ribbon to the next
const HEADROOM := 24.0                         # Set: room over a ribbon for its wave and for the sand on it
const RUN_OFF := Vector2(3.8, 5.4)             # s of the storm between which the sand runs off
const DIR := "res://assets/ui/nilo/alive/"
const SHIFT := 86.5                           # Anubis: the widest ribbon stops at the right edge, all of them move together
const LAMP_BOX := Rect2(70, 1080, 680, 640)   # the lantern and its light, art px
const FIRE := Vector2(374, 1408)              # where it burns, art px
const CATCH := Vector2(0.7, 2.6)              # s after the title opens: catches fire, burnt as far as it goes

var alive: Control                            # scripts/ui/title_alive.gd, whose clock everything follows
var god := ""
var t := 0.0
var _cloth: ShaderMaterial
var _haze: ColorRect
var _lamp: ShaderMaterial
var _fire := Vector2.ZERO
var _cloths: Array = []                       # Set: one material per ribbon, each shaken a little later
var _boxes: Array = []
var _beats := 0
var _dues: Array = []                         # dust still to jump: {t, box, k}
var _sparks: Array = []
var _gale: MultiMeshInstance2D                # Set: grains of the storm in front of the ribbons
var _rng := RandomNumberGenerator.new()


## `above`: the first node of the screen that must stay over all this (the footer).
func setup(menu: Control, ribbons: Array, above: Node) -> void:
	alive = menu.alive
	god = menu.selected
	mouse_filter = MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	menu.screen.add_child(self)
	menu.screen.move_child(self, above.get_index())
	if god == "ra":
		_heat(menu, ribbons)
	elif god == "anubis":
		_burn(menu, ribbons)
	elif god == "set":
		_shake(menu, ribbons)


## Art px of the god's painting -> screen px.
func _spot(menu: Control, p: Vector2) -> Vector2:
	var art := Nilo.title_bg(god).get_size()
	return menu.global_position + (p - art * 0.5) * _scale(menu) + menu.size * 0.5


func _scale(menu: Control) -> float:
	var art := Nilo.title_bg(god).get_size()
	return maxf(menu.size.x / art.x, menu.size.y / art.y)


func _wear(ribbons: Array, shader: Shader) -> void:
	_cloth = ShaderMaterial.new()
	_cloth.shader = shader
	_cloth.set_shader_parameter("noise_tex", load(DIR + "noise.png"))
	for b in ribbons:
		b.material = _cloth
		for k in b.find_children("*", "CanvasItem", true, false):
			k.use_parent_material = true


func _heat(menu: Control, ribbons: Array) -> void:
	_wear(ribbons, HEAT_SHADER)
	var hm := ShaderMaterial.new()
	hm.shader = HAZE_SHADER
	_haze = ColorRect.new()
	_haze.material = hm
	_haze.mouse_filter = MOUSE_FILTER_IGNORE
	_haze.visible = false
	add_child(_haze)
	var all := Rect2()
	var boxes := []
	for b in ribbons:
		var r := Rect2(b.position, b.size)
		boxes.append(Vector4(r.position.x + menu.screen.global_position.x, r.position.y + menu.screen.global_position.y, r.size.x, r.size.y))
		all = r if boxes.size() == 1 else all.merge(r)
	hm.set_shader_parameter("count", boxes.size())
	while boxes.size() < 4:
		boxes.append(Vector4.ZERO)
	hm.set_shader_parameter("boxes", boxes)
	_haze.position = all.position
	_haze.size = all.size
	for m in [_cloth, hm]:
		m.set_shader_parameter("sun", _spot(menu, alive.GODS.ra.star))
		m.set_shader_parameter("px_scale", _scale(menu))
		m.set_shader_parameter("star_r", alive.GODS.ra.star_r)


func _burn(menu: Control, ribbons: Array) -> void:
	_wear(ribbons, BURN_SHADER)
	_fire = _spot(menu, FIRE)
	_cloth.set_shader_parameter("heart", _fire)
	var art := Nilo.title_bg(god)
	_lamp = ShaderMaterial.new()
	_lamp.shader = LAMP_SHADER
	var vals := {"art": art, "cut": load(DIR + "anubis_lamp_cut.png"), "flame_tex": load(DIR + "anubis_flame.png"),
		"flame_clean": load(DIR + "anubis_flame_clean.png"), "flame_mask": load(DIR + "anubis_flame_mask.png"),
		"noise_tex": load(DIR + "noise.png"), "art_size": art.get_size(), "glow": 0.75}
	for k in vals:
		_lamp.set_shader_parameter(k, vals[k])
	var lamp := ColorRect.new()
	lamp.material = _lamp
	lamp.mouse_filter = MOUSE_FILTER_IGNORE
	lamp.show_behind_parent = true            # the sparks fly in front of it
	add_child(lamp)
	lamp.position = _spot(menu, LAMP_BOX.position) - menu.screen.global_position
	lamp.size = LAMP_BOX.size * _scale(menu)
	_fire -= menu.screen.global_position


## Set's drum reaches the ribbons: the ones level with the drum first, then the others.
func _shake(menu: Control, ribbons: Array) -> void:
	_beats = alive.beats
	var drum: float = _spot(menu, Vector2(650, 1090)).y - menu.screen.global_position.y
	var order := ribbons.duplicate()
	order.sort_custom(func(a, b): return absf(a.position.y + a.size.y * 0.5 - drum) < absf(b.position.y + b.size.y * 0.5 - drum))
	for i in order.size():
		var b: Button = order[i]
		var m := ShaderMaterial.new()
		m.shader = DRUM_SHADER
		m.set_shader_parameter("wait", SHAKE_STEP * i)
		m.set_shader_parameter("seed", 1.7 * i)
		m.set_shader_parameter("high", b.size.y)
		m.set_shader_parameter("noise_tex", load(DIR + "noise.png"))
		m.set_shader_parameter("dust_tex", load(DIR + "set_dust.png"))
		m.set_shader_parameter("art_size", Nilo.title_bg(god).get_size())
		m.set_shader_parameter("stage", Vector4(menu.global_position.x, menu.global_position.y, menu.size.x, menu.size.y))
		m.set_shader_parameter("left", menu.screen.global_position.x + b.position.x)
		m.set_shader_parameter("right", menu.screen.global_position.x + b.position.x + b.size.x)
		b.material = m
		_head_room(b)
		for k in b.find_children("*", "CanvasItem", true, false):
			k.use_parent_material = true
		_cloths.append(m)
		_boxes.append(Rect2(b.position, b.size))
	_fire = _spot(menu, Vector2(690, 1000)) - menu.screen.global_position
	_blow_grains(menu)


## The same slab drawn on a taller quad: the empty rows over it are where the wave and the sand go.
func _head_room(b: Button) -> void:
	for st in ["normal", "hover", "disabled"]:
		var box := b.get_theme_stylebox(st).duplicate() as StyleBoxTexture
		if box == null:
			continue
		var size: Vector2 = box.texture.get_size()
		box.region_rect = Rect2(0.0, -HEADROOM, size.x, size.y + HEADROOM)
		box.texture_margin_top += HEADROOM
		box.expand_margin_top += HEADROOM
		b.add_theme_stylebox_override(st, box)


## Grains of the storm that fly in front of the ribbons, on the clock of the others (title_sand.gdshader).
func _blow_grains(menu: Control) -> void:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = 60
	var cols: Array = alive.GODS.set.sand
	var top: float = _boxes[0].position.y
	var low: float = top
	for b in _boxes:
		top = minf(top, b.position.y)
		low = maxf(low, b.end.y)
	var tall: float = menu.size.y * 1.02
	for i in mm.instance_count:
		mm.set_instance_transform_2d(i, Transform2D.IDENTITY)
		var c: Color = cols[i % cols.size()]
		c.a = 1.0
		mm.set_instance_color(i, c)
		mm.set_instance_custom_data(i, Color(_rng.randf(), _rng.randf_range(top - 150.0, low - 60.0) / tall, _rng.randf_range(0.35, 0.95), _rng.randf()))      # only when it blows
	_gale = MultiMeshInstance2D.new()
	_gale.multimesh = mm
	_gale.material = alive.sand_material()
	_gale.position = menu.global_position - menu.screen.global_position
	_gale.show_behind_parent = true
	add_child(_gale)


func _drum(dt: float, still: bool) -> void:
	for m in _cloths:
		m.set_shader_parameter("beat_age", alive.beat_age)
		m.set_shader_parameter("beat_amp", alive.beat_amp)
		m.set_shader_parameter("t", alive.clock())
		m.set_shader_parameter("travel", alive.travel())
		m.set_shader_parameter("gust_age", alive.gust_age())
		m.set_shader_parameter("wind_on", not still)
		m.set_shader_parameter("storm_on", alive.quality != "low")
	_gale.visible = not still
	if still:
		_beats = alive.beats
		_dues.clear()
		if not _sparks.is_empty():
			_sparks.clear()
			queue_redraw()
		return
	if alive.beats != _beats:
		_beats = alive.beats
		var amp: float = alive.beat_amp.x
		for i in 22:                          # sand off the skin
			var a := _rng.randf_range(-2.7, -0.75)
			_grain(_fire + Vector2(_rng.randf_range(-62, 50), _rng.randf_range(-40, 48)), Vector2(cos(a), sin(a)) * _rng.randf_range(90, 290) * amp)
		for i in _boxes.size():
			_dues.append({"t": SHAKE_STEP * i + 0.02, "box": _boxes[i], "k": amp})
	var age: float = alive.gust_age()
	if age > RUN_OFF.x and age < RUN_OFF.y:       # the storm leaves and the sand runs off them
		for box in _boxes:
			if _rng.randf() < dt * 26.0:
				_grain(box.position + Vector2(_rng.randf_range(4.0, box.size.x - 10.0), _rng.randf_range(-6.0, 4.0)), Vector2(_rng.randf_range(-70, -12), _rng.randf_range(-20, 30)))
	for d in _dues:
		d.t -= dt
		if d.t <= 0.0:
			for i in 9:                       # and off the top edge of each ribbon
				var u := sqrt(_rng.randf())   # thicker by the drum
				_grain(Vector2(d.box.position.x + 14.0 + u * (d.box.size.x - 34.0), d.box.position.y + 5.0), Vector2(_rng.randf_range(-60, 40), _rng.randf_range(-190, -70)) * d.k)
	_dues = _dues.filter(func(d): return d.t > 0.0)
	if _sparks.is_empty():
		return
	for q in _sparks:
		q.t += dt
		q.v.y += 520.0 * dt
		q.p += q.v * dt
	_sparks = _sparks.filter(func(q): return q.t < q.l)
	queue_redraw()


func _grain(at: Vector2, v: Vector2) -> void:
	var cols: Array = alive.GODS.set.sand
	_sparks.append({"p": at, "v": v, "t": 0.0, "l": _rng.randf_range(0.45, 0.85), "r": _rng.randf_range(1.2, 3.0), "s": _rng.randf_range(-0.4, 0.4), "c": cols[_rng.randi() % cols.size()]})


func _process(dt: float) -> void:
	t += dt
	var still: bool = Settings.reduce_motion()
	if god == "set":
		_drum(dt, still)
		return
	if god == "ra":
		var on: bool = alive.pulse > 0.002
		if on or _haze.visible:
			for m in [_cloth, _haze.material]:
				m.set_shader_parameter("pulse", alive.pulse)
				m.set_shader_parameter("pulse_age", alive.pulse_age())
		_haze.visible = on
		return
	if god != "anubis":
		return
	_lamp.set_shader_parameter("t", alive.clock())
	_lamp.set_shader_parameter("gust", alive.gust)
	_cloth.set_shader_parameter("t", 0.0 if still else t)
	_cloth.set_shader_parameter("grow", 1.0 if still else smoothstep(CATCH.x, CATCH.y, t))
	if still:
		_sparks.clear()
		queue_redraw()
		return
	if t > CATCH.x and _rng.randf() < dt * (26.0 if t < CATCH.y + 0.2 else 11.0):
		var a := _rng.randf_range(-1.1, 1.1)
		_sparks.append({"p": _fire + Vector2(cos(a) * 88.0, sin(a) * 60.0 - 10.0), "v": Vector2(_rng.randf_range(-12, 14), _rng.randf_range(-70, -30)), "t": 0.0,
			"l": _rng.randf_range(0.7, 1.5), "r": _rng.randf_range(0.9, 2.1), "s": _rng.randf() * 6.0})
	for q in _sparks:
		q.t += dt
		q.p += (q.v + Vector2(sin(q.t * 5.0 + q.s) * 18.0, 0.0)) * dt
	_sparks = _sparks.filter(func(q): return q.t < q.l)
	queue_redraw()


func _draw() -> void:
	for q in _sparks:
		if god == "set":
			var c: Color = q.c
			c.a = 1.0 - smoothstep(0.55, 1.0, q.t / q.l)
			draw_set_transform(q.p, q.s, Vector2(1.35, 0.85))
			draw_circle(Vector2.ZERO, q.r, c, true, -1.0, true)
			continue
		var k: float = q.t / q.l
		draw_circle(q.p, q.r, Color(0.62 - 0.50 * k, 0.86 - 0.55 * k, 1.0, 1.0 - k), true, -1.0, true)
