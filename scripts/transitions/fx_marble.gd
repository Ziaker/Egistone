extends "res://scripts/transitions/fx_base.gd"
## 3 "Pente de tinta" (psychedelia first): the painting floats as ink on water and is combed into feathers; the next panel is
## combed back out of them. Panel to panel: a single comb crosses the picture and the next panel follows it.
## The photograph opens inside concentric drops, pulled into petals by a needle as the game loads.

const RINGS := [246.0, 249.0, 260.0, 275.0, 283.0, 306.0]      # window, line, gold, red, paper, Nile
const PETALS := 18.0


func _init() -> void:
	in_len = 1.10
	out_len = 1.40
	short_lag = 0.0
	card_from = 1.20
	card_len = 1.45


func _build() -> void:
	if not long_trip:
		out_len = 0.95
	_full_rect(_mat("res://scripts/transitions/marble.gdshader"))
	put("long_trip", 1.0 if long_trip else 0.0)
	put("eye_at", area * 0.5)


func _room(cut: bool) -> Vector2:
	return Vector2(570, 420) if cut else Vector2(600, 600)      # a cut-out piece stands over the rim, a photograph fills it


func _word_inks() -> Array:
	if own.has("words_page"):
		return own.words_page
	if night:
		return [Color("4a2a9a"), Color("190f2e"), Color("190f2e"), Color("4b3c78")]
	return [Color("a3301a"), Color("402433"), Color("402433"), Color("6d4438")]


func _place(half: Vector2, words_half: Vector2) -> void:
	row_gap = 24.0
	var top := (area.y - 1280.0) * 0.5
	var c := Vector2(area.x * 0.5, top + 372.0)
	put("photo_box", Vector4(c.x, c.y, half.x, half.y))
	put("words_box", Vector4(c.x, _words_y(top + 768.0, words_half.y), words_half.x, words_half.y))
	put("eye_at", c)


func _k(t: float, a: float, b: float) -> float:
	var x := clampf((t - a) / (b - a), 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


func _pose(ti: float, to: float, load_k: float) -> void:
	if not long_trip:
		return
	to = to * 0.867 if to > 0.0 else to
	put("to", to)
	put("rush", maxf(1.0 - _k(ti, 1.0, 1.7), _k(to, 0.0, 0.12) * (1.0 - _k(to, 0.95, 1.25))))
	put("eye", _k(ti, 0.72, 1.75) * (1.0 - _k(to, 0.00, 0.50)))
	put("inked", _k(ti, 0.16, 0.86) * (1.0 - _k(to, 0.34, 1.05)))
	put("swap", _k(to, 0.0, 0.52) * 1.05)
	# the inks run at first and then only slide
	var t := maxf(0.0, ti - 0.3)
	put("drift", (24.0 * t + 60.0 * (1.0 - exp(-t * 1.6))) * (1.0 - _k(to, 0.0, 1.1)))
	put("load_k", load_k)
	if fact == "":
		return
	var out := _k(to, 0.0, 0.46)
	var sum := 0.0
	var was := 0.0
	var rr := PackedFloat32Array()
	for i in 6:
		# the widest drop falls first, the window last
		var g := 1.0 - pow(1.0 - clampf((card_t - 0.08 * (5 - i)) / 0.55, 0.0, 1.0), 3.0)
		sum += (RINGS[i] * RINGS[i] - was * was) * g * (1.0 - out)
		was = RINGS[i]
		rr.append(sqrt(sum))
	put("rings", rr)
	put("needle", PETALS * minf(load_k, clampf((card_t - 0.55) / 1.2, 0.0, 1.0)))
	put("tangle", maxf(1.0 - _k(card_t, 0.42, 1.25), _k(to, 0.0, 0.34)))
	put("knot", maxf(1.0 - _k(card_t, 0.55, 1.35), _k(to, 0.0, 0.40)))
	put("slip", _k(card_t, 0.40, 0.85) * (1.0 - _k(to, 0.10, 0.42)))
