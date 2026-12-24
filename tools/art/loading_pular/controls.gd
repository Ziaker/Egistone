extends "res://scripts/transitions/loading_controls.gd"
## Prototype: "Skip" with an icon in the stroke of the hourglass and the sheets. look: "a" doorway, "b" fast forward, "c" the board.
var look := "a"


func setup(tr_id: String, p_area: Vector2, god := "ra", calm := false) -> void:
	super(tr_id, p_area, god, calm)
	_btn_skip.size = BTN
	_btn_skip.position = Vector2(p_area.x - MARGIN - BTN.x, p_area.y - BTN_UP)


func _draw_skip() -> void:
	if look == "now":
		_btn_skip.draw_set_transform(Vector2(12, -1))
		super()
		_btn_skip.draw_set_transform(Vector2.ZERO)
		return
	var b := _btn_skip
	var word := tr("LOAD_SKIP")
	var font: Font = Ui.font("num")
	var x := BTN.x - font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, FS).x
	b.draw_string(font, Vector2(x, 33), word, HORIZONTAL_ALIGNMENT_LEFT, -1, FS, ink)
	var c := Vector2(x - 33.0, 25)
	match look:
		"a":      # a temple doorway and the way in
			_pen(b, _at(c, [[-13, 18], [-10, -11], [16, -11], [19, 18]]), ink, 2.6)
			_pen(b, _at(c, [[-14, -17.6], [20, -18]]), ink, 3.6)
			_pen(b, _at(c, [[-16, 18.4], [-3, 18]]), ink, 2.6)
			_pen(b, _at(c, [[9, 18], [22, 18.3]]), ink, 2.6)
			_pen(b, _at(c, [[-20, 4], [8, 4]]), mark, 3.0)
			_pen(b, _at(c, [[2, -3], [9, 4], [2, 11]]), mark, 3.0)
		"b":      # fast forward, filled with the sand of the hourglass
			for dx in [-17.0, 0.0]:
				b.draw_colored_polygon(_at(c + Vector2(dx, 0), [[3, -8], [3, 8], [12, 0]]), mark)
				for side in [[[0, -14], [0, 14]], [[0, 14], [16, 0]], [[16, 0], [0, -14]]]:
					_pen(b, _at(c + Vector2(dx, 0), side), ink, 2.6)
			_pen(b, _at(c, [[21, -15], [21, 15]]), ink, 3.6)
		"c":      # the board: stones at rest and the next one falling in
			_pen(b, _at(c, [[-17, -8], [-17, 18], [17, 18], [17, -8]]), ink, 2.6)
			for q in [[-13, 6], [-4, 6], [5, 6], [-13, -3]]:
				b.draw_rect(Rect2(c + Vector2(q[0], q[1]), Vector2(8, 8)), mark)
			b.draw_rect(Rect2(c + Vector2(5, -11), Vector2(8, 8)), mark)
			_pen(b, _at(c, [[6, -19], [6, -15]]), ink, 2.2)
			_pen(b, _at(c, [[12, -19], [12, -15]]), ink, 2.2)


func _at(c: Vector2, pts: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in pts:
		out.append(c + Vector2(p[0], p[1]))
	return out
