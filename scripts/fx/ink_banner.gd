extends Control
## Announcement of an ink wave, "Enxurrada" (creator's pick A, 2026-12-21): thick ink rushes in, breaks on the edge and
## carries the words; at the end it pours away. The fluid is a simulation baked by tools/art/ink_banner_sim.py.

const SHADER := preload("res://scripts/fx/ink_banner.gdshader")
const LIFE := 2.6
const PIC := Vector2(760, 400)
const FPS := 30.0
const FRAMES := 78
const CREAM := Color("fbf1dc")
const NIGHT := Color("15162f")

var t := 0.0
var _dt := 0.0
var _mat: ShaderMaterial
var _letters: Array = []        # {l: Label, x: centre, w: width}
var _top: Image
var _font: Font
var _fs := 60


func setup(text: String) -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(720, 130)
	pivot_offset = Vector2(360, 65)
	rotation = -0.05
	_font = Ui.font("num")
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("px", PIC)
	_mat.set_shader_parameter("tex", load("res://assets/fx/ink_surge.webp"))
	_top = (load("res://assets/fx/ink_surge_top.png") as Texture2D).get_image()
	var pic := ColorRect.new()
	pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pic.size = PIC
	pic.position = Vector2(-20, -176)
	pic.material = _mat
	add_child(pic)
	_build_labels(text.to_upper())
	step(0.0)


## Splits the words into centred letters no wider than `room`; returns [{ch, x, w}].
func _layout(text: String, want: int, room: float, gap: float) -> Array:
	_fs = want
	while _fs > 24 and _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs).x + gap * text.length() > room:
		_fs -= 1
	var out := []
	var x := (720.0 - _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs).x - gap * (text.length() - 1)) * 0.5
	for ch in text:
		var w := _font.get_string_size(ch, HORIZONTAL_ALIGNMENT_LEFT, -1, _fs).x
		if ch != " ":
			out.append({"ch": ch, "x": x + w * 0.5, "w": w})
		x += w + gap
	return out


func _build_labels(text: String) -> void:
	for g in _layout(text, 74, 620.0, 3.0):
		var l := Label.new()
		l.text = g.ch
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.add_theme_font_override("font", _font)
		l.add_theme_font_size_override("font_size", _fs)
		l.add_theme_color_override("font_color", CREAM)
		l.add_theme_color_override("font_outline_color", NIGHT)
		l.add_theme_constant_override("outline_size", 12)
		l.add_theme_color_override("font_shadow_color", Color(0.05, 0.04, 0.12, 0.55))
		l.add_theme_constant_override("shadow_offset_x", 2)
		l.add_theme_constant_override("shadow_offset_y", 5)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size = Vector2(110, 110)
		l.pivot_offset = l.size * 0.5
		add_child(l)
		_letters.append({"l": l, "x": g.x, "w": g.w})


static func _back(k: float) -> float:
	var m := clampf(k, 0.0, 1.0) - 1.0
	return 1.0 + 2.2 * m * m * m + 1.2 * m * m


func step(v: float) -> void:
	_dt = maxf(v - t, 0.0)
	t = v
	_mat.set_shader_parameter("t", t)
	_mat.set_shader_parameter("frame", clampf(t * FPS, 0.0, FRAMES - 1.0))
	_ride()


## Height of the ink over the shelf at root x, px.
func _depth(x: float, f: int) -> float:
	var u := clampf((x + 20.0) / PIC.x * 48.0 - 0.5, 0.0, 46.99)
	var i := int(u)
	return lerpf(_top.get_pixel(i, f).r, _top.get_pixel(i + 1, f).r, u - float(i)) * 255.0


## The letters surface as the wave reaches them, bob with it and go down with the ink.
func _ride() -> void:
	var f := clampi(int(t * FPS), 0, FRAMES - 1)
	const SHELF := 126.0
	for g in _letters:
		var l: Label = g.l
		var d := (_depth(g.x - 60.0, f) + _depth(g.x - 25.0, f) + _depth(g.x, f) + _depth(g.x + 25.0, f) + _depth(g.x + 60.0, f)) * 0.2
		var slope := (_depth(g.x - 90.0, f) - _depth(g.x + 90.0, f)) / 180.0
		if not g.has("d"):
			if d > 62.0:
				g["d"] = d
				g["born"] = t
				g["rot"] = 0.0
			l.modulate.a = 0.0
			continue
		if t < 1.98:                                   # floats: follows the surface with a little inertia
			g.d = lerpf(g.d, clampf(d, 92.0, 170.0), 1.0 - exp(-8.0 * _dt))
			g.rot = lerpf(g.rot, clampf(slope * 0.55, -0.32, 0.32), 1.0 - exp(-9.0 * _dt))
			g["y"] = SHELF - g.d * 0.5
		else:
			g["vy"] = float(g.get("vy", 0.0)) + (3900.0 + 500.0 * sin(g.x)) * _dt
			g.y += g.vy * _dt
			g.rot += 0.9 * sin(g.x * 1.7) * _dt
		var k := clampf((t - float(g.born)) / 0.20, 0.0, 1.0)
		l.position = Vector2(g.x, g.y) - l.size * 0.5
		l.rotation = g.rot
		l.scale = Vector2.ONE * (0.35 + 0.65 * _back(k))
		l.modulate.a = minf(clampf(k * 3.0, 0.0, 1.0), clampf((2.30 - t) / 0.12, 0.0, 1.0))
