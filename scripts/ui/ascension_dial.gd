extends Control
## Ascension on the gods screen (GDD §8.1): a carved sandstone plate with four sockets, 0 to 3. The gold disc sits on the level
## the next Endless run will have and slides along the channel to the one the player taps (or drags it to); a level that is
## still locked keeps its socket closed by a stone plug, with the phase that opens it below. One line says what the level does.
## Art: tools/art/ascension_dial.py.

signal chosen(level: int)

const PLATE := preload("res://assets/ui/stone_nilo/asc_plate.png")
const PLUG := preload("res://assets/ui/stone_nilo/asc_plug.png")
const DISC := preload("res://assets/ui/stone_nilo/asc_disc.png")
const SIZE := Vector2(640, 140)
const PLATE_AT := Vector2(214, 0)          # the texture's 424 x 92 on this control
const AT := [56.0, 160.0, 264.0, 368.0]    # the sockets on the plate (tools/art/ascension_dial.py)
const CY := 43.0
const PIECE := Vector2(68, 68)
const DIGIT := 36
const SLIDE := 0.24                        # s, the disc from one socket to the next choice
const HINT_TIME := 2.6                     # s that the hint of a locked level stays on the line

var level := 0
var unlocked := 0
var _x := 0.0                              # where the disc is, in sockets
var _shake := 0.0                          # 1 -> 0, the plug that was tapped trembles
var _shaken := -1
var _held := false
var _tried := -1                           # the locked level of this touch: one hint per touch
var _line: Label
var _slide: Tween
var _hint: Tween


func setup(p_level: int, p_unlocked: int) -> void:
	unlocked = clampi(p_unlocked, 0, Data.ASCENSION_MAX)
	level = clampi(p_level, 0, unlocked)
	_x = float(level)
	size = SIZE
	custom_minimum_size = SIZE
	focus_mode = Control.FOCUS_ALL
	_text(tr("ASC_TITLE"), 38, "head", Rect2(0, 16, 206, 54)).name = "Title"
	for n in range(unlocked + 1, Data.ASCENSION_MAX + 1):
		var note := _text(tr("ASC_OPENS_SHORT") % Data.ascension_phase(n), 20, "num", Rect2(PLATE_AT.x + AT[n] - 52.0, 82, 104, 26))
		note.name = "Note%d" % n
		note.add_theme_color_override("font_color", Color(Nilo.BROWN, 0.72))
	_line = _text(effect_text(level), 22, "body", Rect2(0, 107 if unlocked < Data.ASCENSION_MAX else 98, SIZE.x, 32))
	_line.name = "Effect"


## What the level does, in one line.
func effect_text(n: int) -> String:
	if n <= 0:
		return tr("ASC_EFFECT_0")
	return tr("ASC_EFFECT") % [roundi(Data.ASCENSION_RISE * n * 100.0), roundi(Data.ASCENSION_GOLD * n * 100.0)]


func _text(text: String, sz: int, font: String, r: Rect2) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Ui.font(font))
	l.add_theme_font_size_override("font_size", Ui.fs(sz))
	l.add_theme_color_override("font_color", Nilo.BROWN)
	l.add_theme_constant_override("outline_size", 0)
	l.add_theme_constant_override("shadow_offset_y", 0)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	StoneUi.fit(l, r.size.x)
	add_child(l)
	l.size = r.size
	l.position = r.get_center() - l.size * 0.5
	return l


func _say(text: String) -> void:
	_line.add_theme_font_size_override("font_size", Ui.fs(22))
	_line.text = text
	StoneUi.fit(_line, SIZE.x)


## The player asks for a level: an open one is taken, a locked one says what opens it.
func choose(n: int) -> void:
	n = clampi(n, 0, Data.ASCENSION_MAX)
	if n > unlocked:
		_refuse(n)
		return
	if _hint != null:
		_hint.kill()
		_hint = null
	_shake = 0.0
	queue_redraw()
	_say(effect_text(n))
	if n == level:
		return
	level = n
	UiSfx.play("control")
	Settings.haptic(12, 0.3)
	if _slide != null:
		_slide.kill()
	if Settings.reduce_motion() or not is_inside_tree():
		_place(float(n))
	else:
		_slide = create_tween()
		_slide.tween_method(_place, _x, float(n), SLIDE).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	chosen.emit(n)


func _refuse(n: int) -> void:
	_say(tr("ASC_OPENS") % [Data.ascension_phase(n), n])
	Settings.haptic(20, 0.2)
	_shaken = n
	if _hint != null:
		_hint.kill()
	_hint = create_tween()
	if not Settings.reduce_motion():
		_hint.tween_method(func(v: float) -> void:
			_shake = v
			queue_redraw(), 1.0, 0.0, 0.36)
	_hint.tween_interval(HINT_TIME)
	_hint.tween_callback(func() -> void:
		_hint = null
		_say(effect_text(level)))


func _place(v: float) -> void:
	_x = v
	queue_redraw()


func _has_point(p: Vector2) -> bool:
	return Rect2(PLATE_AT - Vector2(0, 8), Vector2(424, 118)).has_point(p)


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		_held = e.pressed
		_tried = -1
		if e.pressed:
			_touch(e.position.x)
		accept_event()
	elif e is InputEventMouseMotion and _held:
		_touch(e.position.x)
		accept_event()
	elif e.is_action_pressed("ui_left") and level > 0:
		choose(level - 1)
		accept_event()
	elif e.is_action_pressed("ui_right") and level < Data.ASCENSION_MAX:
		choose(level + 1)
		accept_event()


func _touch(x: float) -> void:
	var n := clampi(roundi((x - PLATE_AT.x - AT[0]) / (AT[1] - AT[0])), 0, Data.ASCENSION_MAX)
	if n > unlocked:
		if _tried == n:
			return
		_tried = n
	choose(n)


## A digit cut in the stone: the ink and, under it, the lit lower lip.
func _digit(n: int, c: Vector2, ink: Color, lip: Color) -> void:
	var f := Ui.font("num")
	var w := f.get_string_size(str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, DIGIT).x
	var p := c + Vector2(-w * 0.5, (f.get_ascent(DIGIT) - f.get_descent(DIGIT)) * 0.5)
	draw_string(f, p + Vector2(0.6, 1.8), str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, DIGIT, lip)
	draw_string(f, p, str(n), HORIZONTAL_ALIGNMENT_LEFT, -1, DIGIT, ink)


func _draw() -> void:
	draw_texture_rect(PLATE, Rect2(PLATE_AT, Vector2(424, 92)), false)
	for n in Data.ASCENSION_MAX + 1:
		var c := PLATE_AT + Vector2(AT[n], CY)
		if n <= unlocked:
			_digit(n, c, Color("5d3226"), Color(1.0, 0.86, 0.66, 0.38))
			continue
		if n == _shaken:
			c.x += sin(_shake * 26.0) * 3.0 * _shake
		draw_texture_rect(PLUG, Rect2(c - PIECE * 0.5, PIECE), false)
		_digit(n, c, Color(0.36, 0.27, 0.25, 0.62), Color(1.0, 0.95, 0.86, 0.45))
	var at := PLATE_AT + Vector2(lerpf(AT[0], AT[3], _x / 3.0), CY)
	draw_texture_rect(DISC, Rect2(at - PIECE * 0.5, PIECE), false)
	_digit(clampi(roundi(_x), 0, Data.ASCENSION_MAX), at, Color("6a2a1c"), Color(1.0, 0.95, 0.72, 0.8))
	if has_focus() and not Input.get_connected_joypads().is_empty():
		draw_arc(at, 33.0, 0.0, TAU, 40, Color(Nilo.PETROL, 0.9), 2.5, true)
