extends Button
## "Receber" of a finished mission: a plaque of gold leaf cut like the plaques of the headings, with a glint that travels
## its rim (chosen by the creator, 2026-12-24).

const LEAF := {"day": Color("dcae4e"), "night": Color("e3b655")}
const INK := Color("0d3328")

var face: Control
var _night := false
var _calm := false
var _t := 0.0


func setup(words: String, s: Vector2, night: bool, calm: bool) -> void:
	_night = night
	_calm = calm
	size = s
	custom_minimum_size = s
	accessibility_name = words
	for k in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		add_theme_stylebox_override(k, StyleBoxEmpty.new())
	face = Control.new()
	face.size = s
	face.pivot_offset = s * 0.5
	face.mouse_filter = MOUSE_FILTER_IGNORE
	face.draw.connect(_paint)
	add_child(face)
	var l := Label.new()
	l.text = words
	l.add_theme_font_override("font", Ui.font("num"))
	l.add_theme_font_size_override("font_size", Ui.fs(27))
	l.add_theme_color_override("font_color", INK)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = Vector2(22, 4)
	l.size = Vector2(s.x - 46.0, s.y - 8.0)
	l.mouse_filter = MOUSE_FILTER_IGNORE
	StoneUi.fit(l, l.size.x)
	face.add_child(l)
	button_down.connect(_squash.bind(0.93, 0.06))
	button_up.connect(_squash.bind(1.0, 0.18))
	set_process(not calm)


func _process(delta: float) -> void:
	_t += delta
	face.queue_redraw()


func _squash(k: float, dur: float) -> void:
	create_tween().tween_property(face, "scale", Vector2(k, k), dur).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _paint() -> void:
	var r := Rect2(1, 5, size.x - 4.0, size.y - 10.0)
	var pts := _hex(r)
	var under := PackedVector2Array()
	for p in pts:
		under.append(p + Vector2(2, 4))
	face.draw_colored_polygon(under, Color(0, 0.05, 0.03, 0.32))
	face.draw_colored_polygon(pts, LEAF["night" if _night else "day"])
	pts.append(pts[0])
	face.draw_polyline(pts, Color("06140f") if _night else Color("0a2a21"), 2.5, true)
	var rim := _hex(r.grow(-5.0))
	rim.append(rim[0])
	face.draw_polyline(rim, Color("7a4a12"), 1.5, true)
	if _calm:
		return
	var whole := 0.0
	for i in rim.size() - 1:
		whole += rim[i].distance_to(rim[i + 1])
	for j in 10:                             # the glint and its tail
		face.draw_circle(_along(rim, fposmod(_t * 120.0 - j * 2.4, whole)), 2.0 - j * 0.16, Color(1, 0.98, 0.85, 0.9 - j * 0.085), true, -1.0, true)


static func _hex(r: Rect2) -> PackedVector2Array:
	var h := r.size.y * 0.5
	var e := h * 0.62
	return PackedVector2Array([r.position + Vector2(e, 0), Vector2(r.end.x - e, r.position.y), Vector2(r.end.x, r.position.y + h),
		Vector2(r.end.x - e, r.end.y), Vector2(r.position.x + e, r.end.y), Vector2(r.position.x, r.position.y + h)])


static func _along(pts: PackedVector2Array, d: float) -> Vector2:
	for i in pts.size() - 1:
		var s := pts[i].distance_to(pts[i + 1])
		if d <= s:
			return pts[i].lerp(pts[i + 1], d / s)
		d -= s
	return pts[0]
