class_name Ui
extends RefCounted
## Tema, estilos e desenho dos símbolos (arte provisória feita em código).

const GOLD := Color("e6b84a")
const CREAM := Color("f6ead0")
const DARK := Color("140e09")


static func box(bg: Color, border: Color, bw: int, radius: int, pad: int = 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.set_content_margin_all(pad)
	s.anti_aliasing = true
	return s


static func make_theme() -> Theme:
	var th := Theme.new()
	th.default_font_size = 26
	th.set_stylebox("normal", "Button", box(Color("3a2a18"), GOLD.darkened(0.35), 3, 14))
	th.set_stylebox("hover", "Button", box(Color("4a3620"), GOLD, 3, 14))
	th.set_stylebox("pressed", "Button", box(Color("5a3f1c"), GOLD, 4, 14))
	th.set_stylebox("hover_pressed", "Button", box(Color("5a3f1c"), GOLD.lightened(0.2), 4, 14))
	th.set_stylebox("disabled", "Button", box(Color("2a2118"), Color("5a4a35"), 3, 14))
	th.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	th.set_color("font_color", "Button", CREAM)
	th.set_color("font_hover_color", "Button", Color.WHITE)
	th.set_color("font_pressed_color", "Button", GOLD.lightened(0.3))
	th.set_color("font_hover_pressed_color", "Button", GOLD.lightened(0.3))
	th.set_color("font_disabled_color", "Button", Color("7a6a55"))
	th.set_color("font_color", "Label", CREAM)
	th.set_stylebox("panel", "PanelContainer", box(Color(0.09, 0.06, 0.04, 0.97), GOLD, 4, 18, 28))
	th.set_stylebox("background", "ProgressBar", box(Color("2a1e12"), GOLD.darkened(0.4), 2, 10, 0))
	th.set_stylebox("fill", "ProgressBar", box(GOLD.darkened(0.1), Color(0, 0, 0, 0), 0, 10, 0))
	return th


static func label(text: String, font_size: int = 26, color: Color = CREAM) -> Label:
	var l := Label.new()
	l.text = text
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_size_override("font_size", font_size)
	l.add_theme_color_override("font_color", color)
	return l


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


## Desenha o símbolo t centrado em c, com meia-largura s.
## col = cor principal; detail = cor de recortes internos.
static func draw_symbol(ci: CanvasItem, c: Vector2, t: int, s: float, col: Color, detail: Color) -> void:
	var w := maxf(2.0, s * 0.16)
	match t:
		0: # Sol de Rá: disco com anel
			ci.draw_circle(c, s * 0.55, col)
			ci.draw_arc(c, s * 0.9, 0.0, TAU, 40, col, w, true)
		1: # Pirâmide com face sombreada
			var a := c + Vector2(0, -s * 0.95)
			var l := c + Vector2(-s * 1.05, s * 0.8)
			var r := c + Vector2(s * 1.05, s * 0.8)
			var m := c + Vector2(s * 0.2, s * 0.8)
			ci.draw_colored_polygon(PackedVector2Array([a, l, r]), col)
			ci.draw_colored_polygon(PackedVector2Array([a, m, r]), col.lerp(detail, 0.45))
		2: # Escaravelho: patas, corpo, cabeça
			for side in [-1.0, 1.0]:
				for k in 3:
					var y := c.y - s * 0.15 + k * s * 0.38
					ci.draw_line(Vector2(c.x + side * s * 0.3, y),
						Vector2(c.x + side * s * 0.95, y + (k - 1) * s * 0.28), col, w * 0.8, true)
			ci.draw_colored_polygon(ellipse(c + Vector2(0, s * 0.18), s * 0.52, s * 0.68), col)
			ci.draw_colored_polygon(ellipse(c + Vector2(0, -s * 0.66), s * 0.3, s * 0.22), col)
			ci.draw_line(c + Vector2(0, -s * 0.3), c + Vector2(0, s * 0.8), detail, w * 0.6, true)
		3: # Ankh: laço, travessa e haste
			ci.draw_polyline(_closed(ellipse(c + Vector2(0, -s * 0.5), s * 0.34, s * 0.42)), col, w * 1.3, true)
			ci.draw_rect(Rect2(c.x - s * 0.85, c.y - s * 0.12, s * 1.7, s * 0.26), col)
			ci.draw_rect(Rect2(c.x - s * 0.14, c.y, s * 0.28, s * 0.98), col)
		4: # Olho de Hórus: sobrancelha, amêndoa, íris, marcas
			# Olho em amêndoa grande, sobrancelha em arco e uma gota (sem traços finos
			# que, em tamanho pequeno, pareciam algarismos).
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
		5: # Lótus: três pétalas e base
			ci.draw_colored_polygon(ellipse(c + Vector2(-s * 0.45, 0), s * 0.24, s * 0.6, -0.6), col)
			ci.draw_colored_polygon(ellipse(c + Vector2(s * 0.45, 0), s * 0.24, s * 0.6, 0.6), col)
			ci.draw_colored_polygon(ellipse(c + Vector2(0, -s * 0.2), s * 0.28, s * 0.72), col)
			ci.draw_rect(Rect2(c.x - s * 0.75, c.y + s * 0.58, s * 1.5, s * 0.2), col)
