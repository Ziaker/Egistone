extends Control
## Announcement of a curse of Set: the band of his war drum, in the colour of the curse (scripts/fx/set_banner.gdshader). It beats twice when it
## arrives, its zigzag burns to the middle while the words are read; on the third beat it tears down the middle and the two halves, with their
## half of the words, are pulled away. Built by game_3d._banner() for "set_drum", "set_signal", "set_mallet" and "set_order".

const SHADER := preload("res://scripts/fx/set_banner.gdshader")
const WORDS := preload("res://scripts/fx/set_banner_words.gdshader")
const NOISE := preload("res://assets/ui/nilo/alive/noise.png")
const READ := 1.45                          # s with the words whole
const LIFE := READ + 0.50
const PIC := Vector2(860, 190)
const BEATS := [0.17, 0.43, READ - 0.02]    # tum-tum, and the blow that tears it
const CREAM := Color("fdeed6")
## hide, light of the zigzag, outline of the words
const LOOKS := {"set_drum": ["381218", "f0482a", "1c070a"], "set_signal": ["3a1c1d", "ff7a30", "240c0d"], "set_mallet": ["6a372b", "ffd9a0", "2a120d"], "set_order": ["2c1650", "c795ff", "140826"]}

var _parts: Array = []                      # {n, half, band, words}: the whole band, then its two halves
var _still := false


func setup(text: String, kind: String) -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	_still = Settings.reduce_motion()
	size = Vector2(720, 130)
	pivot_offset = Vector2(360, 65)
	rotation = -0.06
	text = text.to_upper()
	var font := Ui.font("num")
	var fs := 66
	while fs > 24 and font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 620.0:
		fs -= 1
	for half in [0, -1, 1]:
		_parts.append(_part(half, text, font, fs, LOOKS[kind]))
	step(0.0)


## One drawing of the band with its words; `half` says which side of the tear it keeps.
func _part(half: int, text: String, font: Font, fs: int, look: Array) -> Dictionary:
	var n := Control.new()
	n.mouse_filter = MOUSE_FILTER_IGNORE
	n.pivot_offset = Vector2(360, 64)
	n.visible = half == 0
	add_child(n)
	var band := ShaderMaterial.new()
	band.shader = SHADER
	band.set_shader_parameter("zigzag_tex", load("res://assets/art/set_fx/zigzag_albedo.png"))
	band.set_shader_parameter("noise_tex", NOISE)
	band.set_shader_parameter("px", PIC)
	band.set_shader_parameter("hide", Color(look[0]))
	band.set_shader_parameter("lit", Color(look[1]))
	var ink := ShaderMaterial.new()
	ink.shader = WORDS
	ink.set_shader_parameter("from", Vector2(70, 26))
	for m in [band, ink]:
		m.set_shader_parameter("tear_noise", NOISE)
		m.set_shader_parameter("half_", float(half))
	var pic := ColorRect.new()
	pic.mouse_filter = MOUSE_FILTER_IGNORE
	pic.size = PIC
	pic.position = Vector2(-70, -22)
	pic.material = band
	n.add_child(pic)
	var words := Label.new()
	words.text = text
	words.mouse_filter = MOUSE_FILTER_IGNORE
	words.material = ink
	words.add_theme_font_override("font", font)
	words.add_theme_font_size_override("font_size", fs)
	words.add_theme_color_override("font_color", CREAM)
	words.add_theme_color_override("font_outline_color", Color(look[2]))
	words.add_theme_constant_override("outline_size", 14)
	words.add_theme_color_override("font_shadow_color", Color(0.05, 0.02, 0.03, 0.6))
	words.add_theme_constant_override("shadow_offset_x", 2)
	words.add_theme_constant_override("shadow_offset_y", 5)
	words.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	words.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	words.size = Vector2(720, 120)
	words.position = Vector2(0, 4)
	words.pivot_offset = words.size * 0.5
	n.add_child(words)
	return {"n": n, "half": half, "band": band, "words": words}


## `v` = seconds since the curse landed.
func step(v: float) -> void:
	var since := 9.0
	for b in BEATS:
		if v >= b:
			since = v - b
	for p in _parts:
		p.band.set_shader_parameter("t", 0.0 if _still else v)
		p.band.set_shader_parameter("fuse", clampf((v - 0.15) / (READ - 0.15), 0.0, 1.0))
	if _still:
		modulate.a = clampf(v * 6.0, 0.0, 1.0) * clampf((LIFE - v) * 6.0, 0.0, 1.0)
		return
	var u := clampf(v / 0.24, 0.0, 1.0) - 1.0
	var back := 1.0 + 2.4 * u * u * u + 1.4 * u * u
	position.x = lerpf(420.0, 0.0, back)
	modulate.a = clampf(v * 9.0, 0.0, 1.0)
	var q := exp(-since * 9.0) * cos(since * 30.0)
	var k := clampf((v - READ) / (LIFE - READ), 0.0, 1.0)
	for p in _parts:
		p.n.visible = (p.half == 0) == (k <= 0.0)
		p.band.set_shader_parameter("beat", since)
		p.words.scale = Vector2(1.0 + 0.09 * q, 1.0 - 0.10 * q) if k <= 0.0 else Vector2.ONE
		if p.half != 0 and k > 0.0:                  # it gives way at once, hangs a moment by its end and is pulled out of the picture
			var go := 0.10 * (1.0 - pow(1.0 - minf(1.0, k * 3.5), 3.0)) + 0.90 * smoothstep(0.22, 1.0, k) * k
			p.band.set_shader_parameter("gone", k)
			p.n.position = Vector2(p.half * 470.0 * go, 26.0 * k * k)
			p.n.rotation = p.half * (0.10 * sin(minf(1.0, k * 2.2) * PI) + 0.16 * k * k)
			p.n.pivot_offset = Vector2(360 + p.half * 380, 64)
