extends Button
## Ribbon of the missions, under the gold of the title: living cloth with the papyrus icon, a tag with how many rewards wait,
## and the board behind it. Look: the green flag (option A, creator, 2026-12-23).

const SHADER := preload("res://scripts/ui/missions_ribbon.gdshader")
const LOOK := {"dye": Color("0c9a66"), "deep": Color("05402f"), "thread": Color("ffe7a3")}
## The same cloth over the whole screen is darker, so that it does not dazzle: by day, by night.
const SWEEP_DYE := [Color("0b7450"), Color("0b3f2e")]
const SWEEP_DEEP := [Color("053325"), Color("03170f")]

var waiting := 0
var clock := 0.0
var mat: ShaderMaterial
var cloth := Rect2()
var tag: Control
var _still := false
var _vp: SubViewport


func setup(menu, p_waiting: int) -> void:
	waiting = p_waiting
	_still = Settings.reduce_motion()
	flat = true
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		add_theme_stylebox_override(st, StyleBoxEmpty.new())
	tooltip_text = tr("MENU_MISSIONS")
	var word := Ui.font("head").get_string_size(tr("MENU_MISSIONS"), HORIZONTAL_ALIGNMENT_LEFT, -1, Ui.fs(31)).x
	var w := clampf(word + 84.0, 190.0, 240.0)
	position = Vector2(720.0 - w - 26.0, 270)
	size = Vector2(w + 26.0, 116)
	cloth = Rect2(26, 25, w + 6.0, 62)
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	for k in LOOK:
		mat.set_shader_parameter(k, LOOK[k])
	mat.set_shader_parameter("size", size)
	mat.set_shader_parameter("cloth", Vector4(cloth.position.x, cloth.position.y, cloth.size.x, cloth.size.y))
	mat.set_shader_parameter("live", 0.35 if _still else 1.0)
	mat.set_shader_parameter("glow", 1.0 if waiting > 0 else 0.0)
	mat.set_shader_parameter("face", _face())
	var c := ColorRect.new()
	c.material = mat
	c.size = size
	c.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(c)
	if waiting > 0:
		_tag(cloth.position + Vector2(12, 2))
	pivot_offset = Vector2(size.x, 30)
	button_down.connect(func(): create_tween().tween_property(self, "scale", Vector2(0.94, 0.94), 0.07))
	button_up.connect(func(): create_tween().tween_property(self, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT))
	pressed.connect(func():
		Settings.haptic(12, 0.3)
		menu.open("missions"))
	if not _still:
		# it arrives like cloth: thrown in from the edge
		scale = Vector2(0.05, 0.7)
		var tw := create_tween()
		tw.tween_interval(0.55)
		tw.tween_property(self, "scale", Vector2.ONE, 0.75).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_process(0.0)


## Icon and word, drawn once in a texture of the size of the cloth, so that they bend with it.
func _face() -> ViewportTexture:
	_vp = SubViewport.new()
	_vp.size = Vector2i(cloth.size * 2.0)
	_vp.size_2d_override = Vector2i(cloth.size)
	_vp.size_2d_override_stretch = true
	_vp.transparent_bg = true
	_vp.disable_3d = true
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(_vp)
	var ic := TextureRect.new()
	ic.texture = Nilo.icon("scroll")
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.modulate = Color("fff6dc")
	var l := Label.new()
	l.text = tr("MENU_MISSIONS")
	l.add_theme_font_override("font", Ui.font("head"))
	l.add_theme_font_size_override("font_size", Ui.fs(31))
	l.add_theme_color_override("font_color", Color("fff6dc"))
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ic.position = Vector2(32, cloth.size.y * 0.5 - 16.0)
	ic.size = Vector2(32, 32)
	l.position = Vector2(71, -2)
	l.size = Vector2(cloth.size.x - 74.0, cloth.size.y)      # clear of the tail
	StoneUi.fit(l, l.size.x)
	_vp.add_child(ic)
	_vp.add_child(l)
	return _vp.get_texture()


## How many rewards wait to be collected.
func _tag(at: Vector2) -> void:
	tag = Control.new()
	tag.position = at
	tag.mouse_filter = MOUSE_FILTER_IGNORE
	tag.set_meta("missions_tag", waiting)
	var f := Ui.font("num")
	tag.draw.connect(func():
		tag.draw_circle(Vector2(1, 3), 18.0, Color(0.1, 0.05, 0.08, 0.35))
		tag.draw_circle(Vector2.ZERO, 18.0, Color("6b3a16"))
		tag.draw_circle(Vector2.ZERO, 16.0, Color("ffd467"))
		var s := str(waiting)
		var w := f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 25).x
		tag.draw_string(f, Vector2(-w * 0.5, 9), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 25, Color("4a2410")))
	add_child(tag)


func _process(delta: float) -> void:
	if mat == null:
		return
	clock += delta * (0.25 if _still else 1.0)
	mat.set_shader_parameter("clock", clock)
	if tag != null and not _still:
		var k := fmod(clock, 2.4)
		tag.scale = Vector2.ONE * (1.0 + 0.20 * exp(-k * 5.0) * absf(sin(k * 13.0)))
