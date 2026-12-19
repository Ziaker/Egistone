class_name Ui
extends RefCounted
## Theme, styles and symbol drawing (provisional code-drawn art).

const GOLD := Color("e6b84a")
const CREAM := Color("f6ead0")
const DARK := Color("140e09")
## UI palette (docs/ui-motion-direction.md): ink + papyrus, plus ONE accent per screen (the god's).
const INK := Color("2a1f1a")
const PAPYRUS := Color("efe4cc")
const PAPYRUS_DIM := Color("cdbf9f")
## Panels and buttons are cut on a diagonal like broken stelae: skew instead of rounded corners.
const SKEW := 0.22

## Nilo redesign (2026-12-18): Cormorant Garamond Bold for titles and names, Barlow Condensed Bold for numbers,
## notices and labels, Lato Bold for running text (kit Egistone-Nilo-3D.html).
const FONT_PATHS := {
	"title": "res://assets/fonts/nilo/CormorantGaramond_700Bold.ttf",
	"head": "res://assets/fonts/nilo/CormorantGaramond_700Bold.ttf",
	"body": "res://assets/fonts/nilo/Lato_700Bold.ttf",
	"light": "res://assets/fonts/nilo/Lato_700Bold.ttf",
	"num": "res://assets/fonts/nilo/BarlowCondensed_700Bold.ttf",
}
static var _fonts := {}


static func font(kind: String) -> Font:
	if not _fonts.has(kind):
		var f = load(FONT_PATHS.get(kind, FONT_PATHS.body))
		_fonts[kind] = f if f != null else ThemeDB.fallback_font
	return _fonts[kind]


## Font size after the player's text size setting.
static func fs(base: int) -> int:
	var k := 1.0
	if Engine.get_main_loop() != null and (Engine.get_main_loop() as SceneTree).root.has_node("Settings"):
		k = (Engine.get_main_loop() as SceneTree).root.get_node("Settings").text_scale()
	return int(round(float(base) * k))


static func box(bg: Color, border: Color, bw: int, radius: int, pad: int = 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(0)
	s.set_content_margin_all(pad)
	s.anti_aliasing = true
	return s


## A stele cut: skewed box with a hard offset shadow in ink.
static func stele(bg: Color, border: Color, bw: int = 3, pad: int = 14, shadow: float = 6.0, skew: float = SKEW) -> StyleBoxFlat:
	var s := box(bg, border, bw, 0, pad)
	s.skew = Vector2(skew, 0)
	s.content_margin_left = pad + 10
	s.content_margin_right = pad + 10
	if shadow > 0.0:
		s.shadow_color = Color(INK, 0.9)
		s.shadow_size = 1
		s.shadow_offset = Vector2(shadow, shadow)
	return s


static func make_theme(accent: Color = GOLD) -> Theme:
	var th := Theme.new()
	th.default_font = font("body")
	th.default_font_size = fs(26)
	# one carved-stone language for every screen (option B, creator 2026-12-11/12): sandstone slab buttons
	th.set_stylebox("normal", "Button", StoneUi.style("sand", 12))
	th.set_stylebox("hover", "Button", StoneUi.style("sand_hot", 12))
	th.set_stylebox("pressed", "Button", StoneUi.style_pressed("sand", 12))
	th.set_stylebox("hover_pressed", "Button", StoneUi.style_pressed("sand", 12))
	th.set_stylebox("disabled", "Button", StoneUi.style("sand", 12))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", StoneUi.ENGRAVE)
	th.set_color("font_hover_color", "Button", StoneUi.ENGRAVE)
	th.set_color("font_pressed_color", "Button", StoneUi.ENGRAVE)
	th.set_color("font_hover_pressed_color", "Button", StoneUi.ENGRAVE)
	th.set_color("font_disabled_color", "Button", Color(StoneUi.ENGRAVE, 0.5))
	th.set_font("font", "Button", font("head"))
	th.set_color("font_color", "Label", CREAM)
	th.set_stylebox("panel", "PanelContainer", StoneUi.style("sand", 20))
	th.set_stylebox("background", "ProgressBar", box(Color(INK, 0.9), PAPYRUS_DIM, 2, 0, 0))
	th.set_stylebox("fill", "ProgressBar", box(accent, Color(0, 0, 0, 0), 0, 0, 0))
	# sliders and check buttons in ink + accent
	th.set_stylebox("slider", "HSlider", box(Color(INK, 0.9), PAPYRUS_DIM, 2, 0, 4))
	th.set_stylebox("grabber_area", "HSlider", box(accent, Color(0, 0, 0, 0), 0, 0, 4))
	th.set_stylebox("grabber_area_highlight", "HSlider", box(accent.lightened(0.2), Color(0, 0, 0, 0), 0, 0, 4))
	th.set_color("font_color", "CheckButton", CREAM)
	th.set_color("font_hover_color", "CheckButton", Color.WHITE)
	th.set_color("font_pressed_color", "CheckButton", CREAM)
	th.set_stylebox("normal", "OptionButton", StoneUi.style("lapis", 10))
	th.set_stylebox("hover", "OptionButton", StoneUi.style("lapis", 10))
	th.set_stylebox("pressed", "OptionButton", StoneUi.style_pressed("lapis", 10))
	th.set_color("font_color", "OptionButton", StoneUi.CREAM)
	th.set_color("font_hover_color", "OptionButton", StoneUi.CREAM)
	th.set_color("font_pressed_color", "OptionButton", StoneUi.CREAM)
	th.set_stylebox("panel", "PopupMenu", box(INK, PAPYRUS, 3, 0, 10))
	th.set_color("font_color", "PopupMenu", CREAM)
	th.set_color("font_hover_color", "PopupMenu", accent.lightened(0.3))
	th.set_font_size("font_size", "PopupMenu", fs(26))
	th.set_stylebox("panel", "TooltipPanel", box(INK, PAPYRUS, 2, 0, 8))
	return th


static func label(text: String, font_size: int = 26, color: Color = CREAM, kind: String = "body") -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", font(kind))
	l.add_theme_font_size_override("font_size", fs(font_size))
	l.add_theme_color_override("font_color", color)
	# text sits straight on the scene now (no dark panels): a dark outline keeps it readable; slabs remove it
	l.add_theme_color_override("font_outline_color", Color("1c0f06"))
	l.add_theme_constant_override("outline_size", maxi(3, font_size / 7))
	return l


## Every element enters with motion: from `offset`, overshoots and settles (ease-out-back). Uses the
## visual-only offset transform, so it also works inside containers. With reduce motion it only fades in.
static func enter(node: CanvasItem, delay: float = 0.0, offset: Vector2 = Vector2(80, 0), duration: float = 0.38) -> void:
	node.modulate.a = 0.0
	if not node.is_inside_tree():
		node.tree_entered.connect(func(): enter(node, delay, offset, duration), CONNECT_ONE_SHOT)
		return
	var reduce := false
	if node.get_tree().root.has_node("Settings"):
		reduce = node.get_tree().root.get_node("Settings").reduce_motion()
	var tw := node.create_tween()
	tw.tween_interval(delay)
	if reduce or not (node is Control):
		tw.tween_property(node, "modulate:a", 1.0, 0.15)
		return
	var c := node as Control
	c.offset_transform_enabled = true
	c.offset_transform_visual_only = true
	c.offset_transform_position = offset
	tw.set_parallel(true)
	tw.tween_property(c, "offset_transform_position", Vector2.ZERO, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(c, "modulate:a", 1.0, duration * 0.5)


static func ellipse(c: Vector2, rx: float, ry: float, rot: float = 0.0, n: int = 28) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n:
		var a := TAU * i / n
		pts.append(c + Vector2(cos(a) * rx, sin(a) * ry).rotated(rot))
	return pts


static func _closed(pts: PackedVector2Array) -> PackedVector2Array:
	var out := pts.duplicate()
	out.append(pts[0])
	return out


## Draws symbol t centred on c with half-width s.
## col = main color; detail = color of inner cut-outs.
static func draw_symbol(ci: CanvasItem, c: Vector2, t: int, s: float, col: Color, detail: Color) -> void:
	var w := maxf(2.0, s * 0.16)
	match t:
		0: # Sun of Ra: disk with a ring
			ci.draw_circle(c, s * 0.55, col)
			ci.draw_arc(c, s * 0.9, 0.0, TAU, 40, col, w, true)
		1: # Pyramid with a shaded face
			var a := c + Vector2(0, -s * 0.95)
			var l := c + Vector2(-s * 1.05, s * 0.8)
			var r := c + Vector2(s * 1.05, s * 0.8)
			var m := c + Vector2(s * 0.2, s * 0.8)
			ci.draw_colored_polygon(PackedVector2Array([a, l, r]), col)
			ci.draw_colored_polygon(PackedVector2Array([a, m, r]), col.lerp(detail, 0.45))
		2: # Scarab: legs, body, head
			for side in [-1.0, 1.0]:
				for k in 3:
					var y := c.y - s * 0.15 + k * s * 0.38
					ci.draw_line(Vector2(c.x + side * s * 0.3, y),
						Vector2(c.x + side * s * 0.95, y + (k - 1) * s * 0.28), col, w * 0.8, true)
			ci.draw_colored_polygon(ellipse(c + Vector2(0, s * 0.18), s * 0.52, s * 0.68), col)
			ci.draw_colored_polygon(ellipse(c + Vector2(0, -s * 0.66), s * 0.3, s * 0.22), col)
			ci.draw_line(c + Vector2(0, -s * 0.3), c + Vector2(0, s * 0.8), detail, w * 0.6, true)
		3: # Ankh: loop, crossbar and shaft
			ci.draw_polyline(_closed(ellipse(c + Vector2(0, -s * 0.5), s * 0.34, s * 0.42)), col, w * 1.3, true)
			ci.draw_rect(Rect2(c.x - s * 0.85, c.y - s * 0.12, s * 1.7, s * 0.26), col)
			ci.draw_rect(Rect2(c.x - s * 0.14, c.y, s * 0.28, s * 0.98), col)
		4: # Eye of Horus: brow, almond, iris, markings
			# Large almond eye, arched brow and a drop (no thin strokes,
			# which looked like digits at small sizes).
			var e := c + Vector2(0, -s * 0.12)
			var eye := PackedVector2Array()
			for i in 17:
				var x := -1.0 + i / 8.0
				eye.append(e + Vector2(x * s * 1.05, -s * 0.48 * (1.0 - x * x)))
			for i in range(15, 0, -1):
				var x := -1.0 + i / 8.0
				eye.append(e + Vector2(x * s * 1.05, s * 0.36 * (1.0 - x * x)))
			ci.draw_colored_polygon(eye, col)
			ci.draw_circle(e + Vector2(0, -s * 0.04), s * 0.27, detail)
			var brow := PackedVector2Array()
			for i in 9:
				var x := -1.0 + i / 4.0
				brow.append(e + Vector2(x * s * 0.95, -s * 0.72 - s * 0.14 * (1.0 - x * x)))
			ci.draw_polyline(brow, col, w * 1.2, true)
			var drop_c := e + Vector2(-s * 0.05, s * 0.92)
			ci.draw_colored_polygon(PackedVector2Array([e + Vector2(-s * 0.05, s * 0.3),
				drop_c + Vector2(-s * 0.2, 0), drop_c + Vector2(s * 0.2, 0)]), col)
			ci.draw_circle(drop_c, s * 0.2, col)
		5: # Lotus: three petals and a base
			ci.draw_colored_polygon(ellipse(c + Vector2(-s * 0.45, 0), s * 0.24, s * 0.6, -0.6), col)
			ci.draw_colored_polygon(ellipse(c + Vector2(s * 0.45, 0), s * 0.24, s * 0.6, 0.6), col)
			ci.draw_colored_polygon(ellipse(c + Vector2(0, -s * 0.2), s * 0.28, s * 0.72), col)
			ci.draw_rect(Rect2(c.x - s * 0.75, c.y + s * 0.58, s * 1.5, s * 0.2), col)
