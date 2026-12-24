extends RefCounted
## Night mode of the paper screens (creator, 2026-12-23: "um modo noite nestas huds claras com um icone de meia lua"): the half
## moon beside the back arrow turns it on and off, Settings > Night mode colour picks the tone (purple is the base).
## A screen is built as by day; dress() then turns its ground, papers and ink. Coloured ribbons keep their colour. The title, the
## Duat and the map of the Journey are paintings: they do not change. Pages that write while they are open (ach_rows.gd) ask kind().
## The gods are multiplied over the paper by day; at night they come from assets/ui/nilo/night (tools/art/night_assets.py).

const TONES := {
	"purple": {"ground": Color("271d3d"), "bar": Color("1e1630"), "sheet": Color("4e3b5e"), "off": Color("362a47")},
	"blue": {"ground": Color("14293b"), "bar": Color("0f2030"), "sheet": Color("30505c"), "off": Color("203844")},
	"brown": {"ground": Color("2b1c20"), "bar": Color("211518"), "sheet": Color("533a36"), "off": Color("3c2829")},
}
## The torn papers of the pages (Archive.TAG_ON, SHEET, TAG_OFF and event_kit.PAPER_COL); any other colour means something and stays.
const PAPERS := ["f8e3c4", "f6dfbd", "f4dcc0", "d8b586"]
const FIGURE := """shader_type canvas_item;
uniform float from = 0.8;
uniform float to = 1.0;
void fragment() {
	COLOR.a *= 1.0 - smoothstep(from, to, UV.y);
}"""                                       # event_screen.FIGURE_SHADER for a cut-out: it fades instead of turning white
const MOON := Vector2(56, 88)              # the disc, and the height of its touch area

static var _figure: Shader


static func _settings() -> Node:
	return (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Settings")


static func on() -> bool:
	var st := _settings()
	return st != null and bool(st.get_value("night_mode"))


static func tone() -> String:
	var t := String(_settings().get_value("night_color"))
	return t if TONES.has(t) else "purple"


## The ribbon that takes the place of `kind`: by night the paper one is dark.
static func kind(k: String) -> String:
	return "night_" + tone() if on() and k in ["sand", "sand_hot"] else k


static func ground(day: Color) -> Color:
	return TONES[tone()].ground if on() else day


static func dress(root: Node) -> void:
	if on():
		_walk(root, TONES[tone()], true)


## `dark`: what is under this node is night (false on the ribbons that carry brown text).
static func _walk(n: Node, t: Dictionary, dark: bool) -> void:
	if n is Control:
		dark = _boxes(n, t, dark) and not n.has_meta("light_ground")
		if n is TextureRect and n.texture is GradientTexture2D:
			n.visible = false              # the warm haze behind a god ends in a hard line on a night ground
		if n.material is ShaderMaterial:
			_shaded(n, t)
		if dark:
			_ink(n)
	for c in n.get_children(true):
		_walk(c, t, dark)


static func _boxes(n: Control, t: Dictionary, dark: bool) -> bool:
	for st in ["panel", "normal", "hover", "pressed", "hover_pressed", "disabled"]:
		if not n.has_theme_stylebox_override(st):
			continue
		var sb = n.get_theme_stylebox(st)
		if not (sb is StyleBoxTexture) or sb.texture == null:
			continue
		var file := String(sb.texture.resource_path).get_file()
		if file.begins_with("slab_sand"):
			var s: StyleBoxTexture = sb.duplicate()
			s.texture = StoneUi.tex("slab_night_" + tone())
			n.add_theme_stylebox_override(st, s)
			dark = true
			if n is Button and StoneUi.Elastic.of(n) != null:
				StoneUi.Elastic.of(n).set_kind("night_" + tone())      # the ink that floods it under the finger
		elif file == "paper.webp" and n.material == null:      # the header and the sheets; a torn paper has a material
			var s: StyleBoxTexture = sb.duplicate()
			s.modulate_color = t.bar
			n.add_theme_stylebox_override(st, s)
			dark = true
		elif file.begins_with("slab_"):
			dark = StoneUi.ink_for(file.get_basename().trim_prefix("slab_")) != StoneUi.ENGRAVE
	return dark


## Torn papers, the silhouettes of the Codex and the figure of the daily event.
static func _shaded(n: Control, t: Dictionary) -> void:
	var m := n.material as ShaderMaterial
	var col = m.get_shader_parameter("col")
	if col is Color and col.to_html(false) in PAPERS:
		m.set_shader_parameter("col", t.off if col.to_html(false) == PAPERS[-1] else t.sheet)
	if not (n is TextureRect):
		return
	if m.shader.code.contains("blend_mul"):
		var cut := _cut_out(n.texture)
		if cut != null:
			if _figure == null:
				_figure = Shader.new()
				_figure.code = FIGURE
			var f := ShaderMaterial.new()
			f.shader = _figure
			for k in ["from", "to"]:
				f.set_shader_parameter(k, m.get_shader_parameter(k))
			n.material = f
			n.texture = cut
	elif m.get_shader_parameter("ink") == null and m.get_shader_parameter("white_key") != null:
		m.set_shader_parameter("ink", t.sheet.lightened(0.12))      # a shadow of moonlight, not of brown ink
		m.set_shader_parameter("relief", 0.18)


static func _cut_out(tex: Texture2D) -> Texture2D:
	if tex == null:
		return null
	var path := "res://assets/ui/nilo/night/" + tex.resource_path.get_file()
	return load(path) if ResourceLoader.exists(path) else null


## The same ink, readable at night: brown turns cream, rust turns amber, petrol turns aqua.
static func turn(c: Color) -> Color:
	if c.get_luminance() > 0.34 or c.a < 0.05:
		return c
	if c.h > 0.4 and c.h < 0.62 and c.s > 0.5:
		return Color(Nilo.AQUA, c.a)
	return Color(Nilo.HUD_LABEL if c.s > 0.55 else Nilo.CREAM, c.a)


static func _ink(n: Control) -> void:
	if n is Label:
		_turn(n, ["font_color"])
	elif n is Button:
		_turn(n, ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color", "font_disabled_color"])
	elif n is LineEdit:
		_turn(n, ["font_color", "font_placeholder_color", "caret_color", "clear_button_color", "clear_button_color_pressed"])
	elif n is TextureRect:
		var file := "" if n.texture == null else String(n.texture.resource_path).get_file()
		if n.material is CanvasItemMaterial and n.material.blend_mode == CanvasItemMaterial.BLEND_MODE_MUL:
			var cut := _cut_out(n.texture)
			if cut != null:
				n.texture = cut
				n.material = null
		elif file.begins_with("glyph_") or file.ends_with(".svg"):
			n.modulate = turn(n.modulate)
	elif n.get_class() == "Control" and n.draw.get_connections().size() > 0 and n.size.y < 60.0:
		# the rule titles and the dotted lines draw themselves in rust: lifted to amber, whatever they are fading to
		n.self_modulate = Color(Nilo.HUD_LABEL.r / Nilo.RULE.r, Nilo.HUD_LABEL.g / Nilo.RULE.g, Nilo.HUD_LABEL.b / Nilo.RULE.b)


static func _turn(n: Control, names: Array) -> void:
	for k in names:
		n.add_theme_color_override(k, turn(n.get_theme_color(k)))


## The half moon in the header `bar` (Nilo.header), beside the back arrow; the title moves over to give it room.
static func hang_moon(bar: Control, on_tap: Callable) -> Button:
	for c in bar.get_children():
		if c is Label:
			c.position.x = 186.0
			c.size.x = 326.0
			StoneUi.fit(c, 326.0)
	var lit := on()
	var b := Button.new()
	b.name = "Moon"
	b.flat = true
	b.position = Vector2(108, 65 - MOON.y * 0.5)
	b.size = Vector2(88, MOON.y)
	b.tooltip_text = String(TranslationServer.translate("NIGHT_MODE"))
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.draw.connect(func():
		var d := MOON.x
		var c := Vector2(34, MOON.y * 0.5)
		var down := 2.0 if b.is_pressed() else 0.0
		b.draw_circle(c + Vector2(0, 3), d * 0.5, Color("451f20"), true, -1.0, true)
		c.y += down
		b.draw_circle(c, d * 0.5, Color("e7b96e"), true, -1.0, true)
		b.draw_circle(c, d * 0.5 - 3.0, Color("e7b96e") if lit else Color("183949"), true, -1.0, true)
		if b.has_focus():
			b.draw_arc(c, d * 0.5 + 4.0, 0, TAU, 40, Color(Nilo.GOLD, 0.9), 2.5, true)
		b.draw_colored_polygon(_crescent(c, d * 0.27), Color("183949") if lit else Color("ffe0a4")))
	b.button_down.connect(b.queue_redraw)
	b.button_up.connect(b.queue_redraw)
	b.pressed.connect(on_tap)
	bar.add_child(b)
	return b


static func _crescent(c: Vector2, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var a0 := 0.95                         # where the horns are
	for i in 33:
		pts.append(Vector2.from_angle(lerpf(a0, TAU - a0, i / 32.0)) * r)
	var horn := Vector2.from_angle(a0) * r
	var o := Vector2(r * 0.62, 0)          # the centre of the bite
	var a1 := (horn - o).angle()
	for i in range(1, 32):
		pts.append(o + Vector2.from_angle(lerpf(TAU - a1, a1, i / 32.0)) * horn.distance_to(o))
	return Transform2D(-0.45, c + Vector2(r * 0.16, 0)) * pts
