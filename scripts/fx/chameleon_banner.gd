extends Control
## Announcement of a chameleon wave (2026-12-22): a strip of skin whose scales open from the left, turn from moss green to violet in
## a wave that crosses the words, and fall off at the end (scripts/fx/chameleon_banner.gdshader).

const SHADER := preload("res://scripts/fx/chameleon_banner.gdshader")
const LIFE := 2.30
const PIC := Vector2(800, 260)
const CREAM := Color("fbf1dc")
const INK := Color("1f1a26")

var _mat: ShaderMaterial
var _letters: Array = []   # {l: Label, x: centre}
var _still := false


func setup(text: String) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(720, 130)
	pivot_offset = Vector2(360, 65)
	rotation = -0.05
	_still = Settings.reduce_motion()
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("px", PIC)
	_mat.set_shader_parameter("still", 1.0 if _still else 0.0)
	var pic := ColorRect.new()
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.size = PIC
	pic.position = Vector2(-40, -66)
	pic.material = _mat
	add_child(pic)
	_words(text.to_upper())
	step(0.0)


func _words(text: String) -> void:
	var font := Ui.font("num")
	var fs := 60
	while fs > 24 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 2.0 * text.length() > 640.0:
		fs -= 1
	var x := (720.0 - font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x - 2.0 * (text.length() - 1)) * 0.5
	for ch in text:
		var w := font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		if ch != " ":
			var l := Label.new()
			l.text = ch
			l.mouse_filter = Control.MOUSE_FILTER_IGNORE
			l.add_theme_font_override("font", font)
			l.add_theme_font_size_override("font_size", fs)
			l.add_theme_color_override("font_color", CREAM)
			l.add_theme_color_override("font_outline_color", INK)
			l.add_theme_constant_override("outline_size", 14)
			l.add_theme_color_override("font_shadow_color", Color(0.05, 0.04, 0.08, 0.6))
			l.add_theme_constant_override("shadow_offset_x", 2)
			l.add_theme_constant_override("shadow_offset_y", 5)
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.size = Vector2(110, 110)
			l.pivot_offset = l.size * 0.5
			add_child(l)
			_letters.append({"l": l, "x": x + w * 0.5})
		x += w + 2.0


## `v` = seconds since the wave fell.
func step(v: float) -> void:
	_mat.set_shader_parameter("t", v)
	for g in _letters:
		var l: Label = g.l
		var way: float = (g.x + 40.0) / PIC.x
		var k := clampf((v - 0.10 - way * 0.26) / 0.22, 0.0, 1.0)
		var m := k - 1.0
		var pop := 1.0 + 2.2 * m * m * m + 1.2 * m * m                             # overshoots and settles
		var turn := clampf((v - 0.50 - way * 0.62) / 0.34, 0.0, 1.0)              # the wave lifts it as it goes by
		var off := maxf(0.0, v - 1.70 - way * 0.26)
		l.modulate.a = clampf(k * 3.0, 0.0, 1.0) * clampf(1.0 - off * 3.2, 0.0, 1.0)
		if _still:
			l.modulate.a = clampf(v * 6.0, 0.0, 1.0) * clampf((LIFE - v) * 6.0, 0.0, 1.0)
			pop = 1.0
			turn = 0.0
			off = 0.0
		l.scale = Vector2.ONE * maxf(0.01, pop)
		l.position = Vector2(g.x - 55.0, 13.0 - 11.0 * sin(turn * PI) + 900.0 * off * off)
	if _still:
		modulate.a = clampf(v * 6.0, 0.0, 1.0) * clampf((LIFE - v) * 6.0, 0.0, 1.0)
