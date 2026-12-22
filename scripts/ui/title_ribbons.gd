extends Control
## What the god of the title does to the menu ribbons (creator, 2026-12-22):
##   Ra      the heat of the sun reaches them: cloth warms, gold thread lights, the air over them bends
##   Anubis  they slide to the right edge and his lantern hangs in front of them; they arrive whole, catch the blue fire and
##           burn away round it (pick E); the hole stops growing, its rim never stops burning
## Added to the title screen by menu._dress_title(), once everything on it has its place.

const HEAT_SHADER := preload("res://scripts/fx/title_heat.gdshader")
const HAZE_SHADER := preload("res://scripts/fx/title_haze.gdshader")
const BURN_SHADER := preload("res://scripts/fx/title_burn.gdshader")
const LAMP_SHADER := preload("res://scripts/fx/title_lamp.gdshader")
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
var _sparks: Array = []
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


func _process(dt: float) -> void:
	t += dt
	var still: bool = Settings.reduce_motion()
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
		var k: float = q.t / q.l
		draw_circle(q.p, q.r, Color(0.62 - 0.50 * k, 0.86 - 0.55 * k, 1.0, 1.0 - k), true, -1.0, true)
