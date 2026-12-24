class_name StoneUi
extends RefCounted
## Option B "Pedra Viva" (creator's pick, 2026-12-11; prototype docs/art-previews/hud-options/index.html, direction B):
## every menu panel is a carved sandstone or lapis slab with depth, engraved type, a sheen that sweeps it and a tilt
## that follows the finger; slabs drop in and thud, numbers roll, cards flip in, and the cards you leave break in
## "estilhaço". Textures come from tools/art/stone_ui_textures.py. `speed` scales every timing (the creator asked the
## Pause and Settings screens to run 1.6x faster).

## Nilo redesign (2026-12-18, kit Egistone-Nilo-3D.html): same slab API, the textures are the kit's paper ribbons
## (tools/art/nilo_ui_assets.py). The old carved-stone set stays in assets/ui/stone.
const DIR := "res://assets/ui/stone_nilo/"
const SHEEN = preload("res://assets/shaders/ui/stone_sheen.gdshader")
const Elastic = preload("res://scripts/ui/elastic_button.gd")
# Text on the slabs must read at a glance (creator, 2026-12-12): near-black brown, no doubled "engraved" shadow.
const ENGRAVE := Color("402433")
const ENGRAVE_LIGHT := Color(1.0, 0.93, 0.8, 0.0)
const CREAM := Color("fff0ca")
const LAPIS_SHADOW := Color("0c1a3a")
const GOLD := Color("f5bf64")
const FAST := 1.6          # Pause and Settings: 60% faster (creator, 2026-12-11)

static var _styles := {}
static var _tex := {}


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load(DIR + name + ".png")
	return _tex[name]


## A 9-slice slab: the control's rect is the lit face; the extruded side and the cast shadow hang below it.
static func style(kind := "sand", pad := 16.0) -> StyleBoxTexture:
	var key := "%s_%d" % [kind, int(pad)]
	if _styles.has(key):
		return _styles[key]
	var s := StyleBoxTexture.new()
	s.texture = tex("slab_" + kind)
	# the source has a 4 px transparent border (anti-aliased edges when a slab leans: see stone_ui_textures.py)
	s.texture_margin_left = 22
	s.texture_margin_right = 22
	s.texture_margin_top = 22
	s.texture_margin_bottom = 58            # 16 px of face + 12 px side + 26 px shadow + 4 px border
	s.expand_margin_bottom = 42             # the side and the shadow are drawn below the rect
	s.expand_margin_left = 4
	s.expand_margin_right = 4
	s.expand_margin_top = 4
	s.set_content_margin_all(pad)
	s.axis_stretch_horizontal = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	s.axis_stretch_vertical = StyleBoxTexture.AXIS_STRETCH_MODE_STRETCH
	_styles[key] = s
	return s


## Same slab pressed into the page: the face sits lower (the button "clicks").
static func style_pressed(kind := "sand", pad := 16.0) -> StyleBoxTexture:
	var s: StyleBoxTexture = style(kind, pad).duplicate()
	s.expand_margin_top = -2
	s.expand_margin_bottom = 36
	s.content_margin_top = pad + 6
	return s


static func sheen_material(size: Vector2) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHEEN
	m.set_shader_parameter("size", size)
	return m


## A slab panel at a fixed rect (in the 720 x 1280 layout).
static func panel(kind: String, pos: Vector2, size: Vector2) -> Panel:
	var p := Panel.new()
	p.add_theme_stylebox_override("panel", style(kind))
	p.position = pos
	p.size = size
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


## Text cut into the stone: dark ink with a pale lower lip on sandstone, cream with a deep shadow on lapis.
static func engraved(text: String, font_size: int, kind := "head", on_lapis := false) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", Ui.font(kind))
	l.add_theme_font_size_override("font_size", Ui.fs(font_size))
	l.add_theme_color_override("font_color", CREAM if on_lapis else ENGRAVE)
	if on_lapis:
		l.add_theme_color_override("font_shadow_color", Color(LAPIS_SHADOW, 0.8))
		l.add_theme_constant_override("shadow_offset_x", 0)
		l.add_theme_constant_override("shadow_offset_y", 2)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Shrinks a one-line label's font until its text fits `max_w` pixels (long names never spill out of a slab).
static func fit(l: Label, max_w: float) -> void:
	var f: Font = l.get_theme_font("font")
	var sz := l.get_theme_font_size("font_size")
	while sz > 12 and f.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > max_w:
		sz -= 1
	l.add_theme_font_size_override("font_size", sz)


## Text that sits straight on the scene (group titles, notes): cream with a dark outline, readable on any picture.
static func outlined(text: String, font_size: int, kind := "body", color := CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", Ui.font(kind))
	l.add_theme_font_size_override("font_size", Ui.fs(font_size))
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_outline_color", Color("1c0f06"))
	l.add_theme_constant_override("outline_size", maxi(3, font_size / 6))
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


## Recolours every label inside a slab so it reads on sandstone (dark brown, no shadow), keeping lapis ones cream.
static func engrave_all(root: Node) -> void:
	var labels: Array = root.find_children("*", "Label", true, false)
	if root is Label:
		labels.append(root)
	for n in labels:
		var l := n as Label
		l.add_theme_color_override("font_color", ENGRAVE)
		l.add_theme_constant_override("shadow_offset_y", 0)
		l.add_theme_constant_override("outline_size", 0)


## A slab button: sandstone (or lapis for the main action), engraved label, presses into the page.
## Text colour that reads on a slab kind: brown ink on the light ribbons (paper, gold), cream on the dark ones.
static func ink_for(kind: String) -> Color:
	return ENGRAVE if kind in ["sand", "sand_hot", "gold", "coral"] else CREAM


static func button(text: String, kind := "sand", font_size := 34) -> Button:
	var b := Button.new()
	b.text = text
	var lapis := kind == "lapis"
	b.add_theme_stylebox_override("normal", style(kind))
	b.add_theme_stylebox_override("hover", style("sand_hot" if kind == "sand" else kind))
	b.add_theme_stylebox_override("pressed", style_pressed(kind))
	b.add_theme_stylebox_override("hover_pressed", style_pressed(kind))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("disabled", style(kind))
	b.add_theme_font_override("font", Ui.font("head"))
	b.add_theme_font_size_override("font_size", Ui.fs(font_size))
	# Nilo ribbons: paper and gold carry brown text, the dark ribbons (petrol, red, plum) carry cream
	var fc := ink_for(kind)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)
	b.add_theme_color_override("font_disabled_color", Color(fc, 0.62))
	b.pressed.connect(func():
		var st := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Settings")
		if st:
			st.haptic(12, 0.3))
	# elastic band feedback (approved options B + C mixed, creator 2026-12-19): the band itself bends under the finger
	Elastic.wire(b, kind)
	return b


## Theme for stock controls inside stone screens (menu settings): slab buttons and option buttons, a carved groove
## with a gold knob for sliders, engraved labels.
static func theme() -> Theme:
	var th := Ui.make_theme(GOLD)
	for cls in ["Button", "OptionButton"]:
		th.set_stylebox("normal", cls, style("lapis", 12))
		th.set_stylebox("hover", cls, style("lapis", 12))
		th.set_stylebox("pressed", cls, style_pressed("lapis", 12))
		th.set_stylebox("hover_pressed", cls, style_pressed("lapis", 12))
		th.set_stylebox("focus", cls, StyleBoxEmpty.new())
		for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
			th.set_color(k, cls, CREAM)
		th.set_font("font", cls, Ui.font("body"))
	var groove := StyleBoxTexture.new()
	groove.texture = tex("groove")
	groove.texture_margin_left = 8
	groove.texture_margin_right = 8
	groove.texture_margin_top = 6
	groove.texture_margin_bottom = 6
	groove.content_margin_top = 8
	groove.content_margin_bottom = 8
	th.set_stylebox("slider", "HSlider", groove)
	var empty := StyleBoxEmpty.new()
	th.set_stylebox("grabber_area", "HSlider", empty)
	th.set_stylebox("grabber_area_highlight", "HSlider", empty)
	th.set_icon("grabber", "HSlider", tex("knob"))
	th.set_icon("grabber_highlight", "HSlider", tex("knob"))
	th.set_color("font_color", "Label", ENGRAVE)
	return th


# ---------------------------------------------------------------------------------------------------------------
# Motion (all through the visual-only offset transform, so containers keep their layout)
# ---------------------------------------------------------------------------------------------------------------

static var still := false                  # menu._show redraws a screen without its entrance


static func _prep(c: Control) -> void:
	c.offset_transform_enabled = true
	c.offset_transform_visual_only = true
	c.offset_transform_pivot_ratio = Vector2(0.5, 1.0)


static func _reduce(c: Node) -> bool:
	return c.is_inside_tree() and c.get_tree().root.has_node("Settings") and c.get_tree().root.get_node("Settings").reduce_motion()


## A slab drops a short way onto the page and thuds (a squash on landing), fading in as it starts to fall.
static func drop(c: Control, delay := 0.0, speed := 1.0, fall := 120.0) -> void:
	_prep(c)
	c.modulate.a = 0.0
	if not c.is_inside_tree():
		c.tree_entered.connect(func(): drop(c, delay, speed, fall), CONNECT_ONE_SHOT)
		return
	if still:
		c.modulate.a = 1.0
		return
	var tw := c.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_interval(delay / speed)
	if _reduce(c):
		tw.tween_property(c, "modulate:a", 1.0, 0.15)
		return
	c.offset_transform_position = Vector2(0, -fall)
	tw.set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.12 / speed)
	tw.tween_property(c, "offset_transform_position", Vector2.ZERO, 0.35 / speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.chain().tween_property(c, "offset_transform_scale", Vector2(1.05, 0.93), 0.05 / speed)
	tw.chain().tween_property(c, "offset_transform_scale", Vector2.ONE, 0.12 / speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## A slab slides in from one side with a slight turn and settles with an overshoot.
static func slide(c: Control, delay := 0.0, speed := 1.0, from_x := -560.0) -> void:
	_prep(c)
	c.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	c.modulate.a = 0.0
	if not c.is_inside_tree():
		c.tree_entered.connect(func(): slide(c, delay, speed, from_x), CONNECT_ONE_SHOT)
		return
	if still:
		c.modulate.a = 1.0
		return
	var tw := c.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_interval(delay / speed)
	if _reduce(c):
		tw.tween_property(c, "modulate:a", 1.0, 0.15)
		return
	c.offset_transform_position = Vector2(from_x, 0)
	c.offset_transform_rotation = deg_to_rad(-4.0 * signf(from_x))
	tw.set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.1 / speed)
	tw.tween_property(c, "offset_transform_position", Vector2.ZERO, 0.45 / speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "offset_transform_rotation", 0.0, 0.45 / speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## A card turns in from edge-on (flip) with an overshoot.
static func flip(c: Control, delay := 0.0, speed := 1.0) -> void:
	_prep(c)
	c.offset_transform_pivot_ratio = Vector2(0.5, 0.5)
	c.modulate.a = 0.0
	if not c.is_inside_tree():
		c.tree_entered.connect(func(): flip(c, delay, speed), CONNECT_ONE_SHOT)
		return
	if still:
		c.modulate.a = 1.0
		return
	var tw := c.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_interval(delay / speed)
	if _reduce(c):
		tw.tween_property(c, "modulate:a", 1.0, 0.15)
		return
	c.offset_transform_scale = Vector2(0.02, 1.0)
	c.offset_transform_position = Vector2(0, -60)
	tw.set_parallel(true)
	tw.tween_property(c, "modulate:a", 1.0, 0.08 / speed)
	tw.tween_property(c, "offset_transform_scale", Vector2.ONE, 0.55 / speed).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "offset_transform_position", Vector2.ZERO, 0.35 / speed).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)


## The sheen crosses the slab every `period` seconds, first after `delay`.
static func sheen(c: CanvasItem, delay := 0.8, period := 3.2) -> void:
	if _reduce(c):
		return
	var m := c.material as ShaderMaterial
	if m == null and c is Control:
		# panels lost their built-in sheen material in the Nilo redesign: attach one on demand (improvements pack, item 10)
		var sz := (c as Control).size
		if sz.x < 1.0 or sz.y < 1.0:
			sz = (c as Control).custom_minimum_size
		m = sheen_material(Vector2(maxf(64.0, sz.x), maxf(32.0, sz.y)))
		c.material = m
	if m == null:
		return
	if not c.is_inside_tree():
		c.tree_entered.connect(func(): sheen(c, delay, period), CONNECT_ONE_SHOT)
		return
	var tw := c.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_interval(delay)
	var loop := c.create_tween()
	loop.set_ignore_time_scale(true)
	loop.set_loops()
	loop.tween_method(func(v: float): m.set_shader_parameter("phase", v), -0.4, 1.4, 0.9)
	loop.tween_interval(maxf(0.1, period - 0.9))
	loop.pause()
	tw.tween_callback(loop.play)


## Rolls a number up like an odometer (thousands grouped).
static func roll(l: Label, value: int, delay := 0.0, dur := 1.4) -> void:
	l.text = "0"
	var tw := l.create_tween()
	tw.set_ignore_time_scale(true)
	tw.tween_interval(delay)
	tw.tween_method(func(k: float): l.text = group(int(round(value * k))), 0.0, 1.0, dur).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if not _reduce(l):
		# a small pop when the count lands (1 → 1.08 → 1)
		tw.tween_callback(func():
			l.pivot_offset = l.size * 0.5)
		tw.tween_property(l, "scale", Vector2(1.08, 1.08), 0.08).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(l, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


## "FIM DE JOGO" -> "Fim de jogo": slab titles are set in sentence case.
static func sentence(s: String) -> String:
	if s.is_empty():
		return s
	# Roman numerals (the phase: "FASE III") must stay upper case: only the other words are lowered.
	var rx := RegEx.create_from_string("^M{0,3}(CM|CD|D?C{0,3})(XC|XL|L?X{0,3})(IX|IV|V?I{0,3})$")
	var out := PackedStringArray()
	var words := s.split(" ")
	for i in words.size():
		var w: String = words[i]
		var core := w.rstrip(":,.!?")
		if i > 0 and core.length() >= 1 and core == core.to_upper() and rx.search(core) != null:   # "Fase I" too (and English "I")
			out.append(w)
		else:
			out.append(w.to_lower())
	var joined := " ".join(out)
	return joined.substr(0, 1).to_upper() + joined.substr(1)


static func group(n: int) -> String:
	var s := str(n)
	var sep := "." if TranslationServer.get_locale().begins_with("pt") else ","
	var out := ""
	while s.length() > 3:
		out = sep + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return s + out


## The slab breaks in "estilhaço": angular shards of its colour fly out and fall, fading.
static func shatter(parent: Control, rect: Rect2, color: Color, n := 22) -> void:
	for i in n:
		var sh := Polygon2D.new()
		var s := randf_range(12.0, 34.0)
		sh.polygon = PackedVector2Array([Vector2(randf_range(-0.2, 0.3) * s, -0.5 * s), Vector2(0.5 * s, randf_range(-0.2, 0.3) * s),
			Vector2(randf_range(0.0, 0.4) * s, 0.5 * s), Vector2(-0.5 * s, randf_range(0.0, 0.4) * s)])
		sh.color = color.lightened(randf_range(-0.15, 0.2))
		sh.position = rect.position + Vector2(randf() * rect.size.x, randf() * rect.size.y)
		parent.add_child(sh)
		var v := Vector2(randf_range(-420, 420), randf_range(-420, -120))
		var spin := randf_range(-10.0, 10.0)
		var p0 := sh.position
		var tw := sh.create_tween()
		tw.set_ignore_time_scale(true)
		tw.tween_method(func(k: float):
			if is_instance_valid(sh):
				sh.position = p0 + v * k * 0.9 + Vector2(0, 1500.0 * k * k * 0.81)
				sh.rotation = spin * k
				sh.modulate.a = 1.0 - k, 0.0, 1.0, 0.9)
		tw.tween_callback(sh.queue_free)


## Leans a slab toward the finger (a 2D lean plus the light shifting across its face).
class Tilt extends Node:
	var target: Control
	var amount := 1.6          # degrees at the screen edge
	var wait := 1.0            # real seconds before it starts (the entrance owns the transform until then)
	func _process(_d: float) -> void:
		wait -= _d / maxf(0.05, Engine.time_scale)
		if wait > 0.0 or not is_instance_valid(target) or not target.is_visible_in_tree():
			return
		var vp := target.get_viewport()
		var m := vp.get_mouse_position()
		var r := target.get_global_rect()
		var dx := clampf((m.x - r.get_center().x) / 360.0, -1.0, 1.0)
		# no rotation: slabs stay straight (creator, 2026-12-12); only the light slides across the face
		var mat := target.material as ShaderMaterial
		if mat != null:
			mat.set_shader_parameter("tilt_light", dx)


static func tilt(c: Control, amount := 1.6, wait := 1.0) -> void:
	var t := Tilt.new()
	t.target = c
	t.amount = amount
	t.wait = wait
	c.add_child(t)
