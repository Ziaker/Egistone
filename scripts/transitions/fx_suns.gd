extends "res://scripts/transitions/fx_base.gd"
## 4 "Mil sois" (halftone first): the dots of the screen are a sunflower round the finger; the camera falls into it and
## each dot turns out to be an engraved sun. One of them opens on the photograph, and the next panel opens inside it.

const COUNT := 520
const WIN := 240.0              # radius of the window
var dots: MultiMeshInstance2D
var card: ColorRect
var _loop := Vector2(328, 176)      # half size of the cartouche
var _photo := Vector4(360, 372, 250, 250)


func _init() -> void:
	in_len = 0.75
	out_len = 0.85
	short_lag = 0.34
	card_from = 1.00
	card_len = 1.60


func _build() -> void:
	_full_rect(_mat("res://scripts/transitions/suns_plate.gdshader"))
	dots = MultiMeshInstance2D.new()
	dots.multimesh = _marks(COUNT)
	dots.material = _mat("res://scripts/transitions/suns.gdshader")
	add_child(dots)
	if long_trip:
		card = _full_rect(_mat("res://scripts/transitions/suns_card.gdshader"))
		card.visible = false
	put("centre", touch)
	put("centre_out", area * 0.5 if long_trip else touch)
	put("long_trip", 1.0 if long_trip else 0.0)


func _room(cut: bool) -> Vector2:
	return Vector2(560, 400) if cut else Vector2(WIN, WIN) * 2.02


func _place(half: Vector2, words_half: Vector2) -> void:
	row_gap = -1.0      # a bar under the rope instead
	var top := (area.y - 1280.0) * 0.5
	var c := Vector2(area.x * 0.5, top + 372.0)
	_photo = Vector4(c.x, c.y, half.x, half.y)
	var mid := _words_y(top + 790.0, words_half.y)
	put("words_box", Vector4(c.x, mid, words_half.x, words_half.y))
	put("centre_out", c)
	# where its lower side, or the bar under it, would touch the strip of the controls, the cartouche goes down behind it
	var up := mid - words_half.y - 18.0
	var low := mid + words_half.y + 34.0
	if low > area.y - 104.0:
		low = area.y - 16.0
	_loop = Vector2(words_half.x + 28.0, (low - up) * 0.5)
	put("loop_dy", (low + up) * 0.5 - mid)
	card.visible = true


func _k(t: float, a: float, b: float) -> float:
	var x := clampf((t - a) / (b - a), 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _pop(t: float, a: float, b: float) -> float:
	var x := clampf((t - a) / (b - a), 0.0, 1.0) - 1.0
	return 0.0 if x <= -1.0 else 1.0 + 2.0 * x * x * x + x * x


func _pose(ti: float, to: float, load_k: float) -> void:
	var t := maxf(0.0, ti - 0.12)
	# it falls fast at first and then only drifts: there is something to read
	put("travel", 24.0 * (t * t / (t + 0.35)) if not long_trip else 13.0 * _k(t, 0.0, 1.5) + 9.0 * (t * t / (t + 0.35)))
	var far := area.length() * 1.02
	put("load_k", load_k)
	if fact == "":
		put("hole", far * pow(clampf(to / out_len, 0.0, 1.0), 1.7) if to > 0.0 else 0.0)
		return
	# the photograph gives way to the next panel, then the ring runs off the screen
	var w := WIN * _pop(card_t, 0.0, 0.62)
	if to > 0.0:
		w = lerpf(WIN, far, pow(clampf((to - 0.16) / (out_len - 0.16), 0.0, 1.0), 1.8))
	put("win", w)
	# the sun of the photograph comes out of the middle of the sunflower and climbs to its place
	var at := touch.lerp(Vector2(_photo.x, _photo.y), _k(card_t, 0.02, 0.62))
	put("photo_box", Vector4(at.x, at.y, _photo.z, _photo.w))
	put("hole", w if to > 0.0 else 0.0)
	put("hole_k", _k(to, 0.0, 0.30))
	put("shown", _k(card_t, 0.34, 1.05))
	put("gone", clampf(to / 0.24, 0.0, 1.0))
	# a small sun first, then the ring stretches into a cartouche
	var tall := _loop.y * _pop(card_t, 0.56, 0.96)      # after the sun of the photograph has gone by
	var back := _k(to, 0.02, 0.34)
	tall *= 1.0 - back
	var wide := lerpf(tall, _loop.x, _k(card_t, 0.78, 1.24) * (1.0 - back))
	put("loop_half", Vector2(maxf(wide, tall), tall))
	put("loop_r", minf(tall, lerpf(tall, 84.0, _k(card_t, 0.78, 1.24))))
	put("written", _k(card_t, 1.04, 1.56) * (1.0 - _k(to, 0.0, 0.14)))
