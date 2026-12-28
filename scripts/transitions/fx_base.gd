extends Control
const Facts = preload("res://scripts/transitions/facts.gd")
## Contract of a transition. Every one is a pure function of two clocks, so it can wait in the middle for as long as the
## loading takes: `ti` = seconds since the old panel started to come apart, `to` = seconds since the new one started to
## build (negative while loading).

var in_len := 0.8        # the old panel is gone after this
var out_len := 0.8       # the new panel is whole after this
var short_lag := 0.25    # panel to panel with nothing to wait for: `to` starts this long after `ti`
var long_trip := false
var night := false       # Anubis: moonlight instead of sun
var own := {}            # inks of the god that are not of the shaders: words, words_page, lobes (inks.gd)
var area := Vector2(720, 1280)
var touch := Vector2(360, 850)
var mats: Array = []
var fact := ""           # photograph and curiosity of this wait ("" = none; short trips have no time to read one)
var _entry_sink := 0.0
var row_gap := 26.0      # from the end of the words to the middle of the dots of the drawing; -1 = it has none
var row_up := -1.0       # those dots, from the bottom of the screen
const WORDS_FOOT := 80.0      # the words end this far from the bottom, above the strip of the buttons (loading_band.gdshader)
var _words_vp: SubViewport
var card_from := 1.10    # `ti` when it starts to come
var card_len := 1.1      # seconds until it can be read
var photo_max := Vector2(560, 560)
var words_w := 600.0
var card_t := -1.0
static var _shaders := {}      # kept for the whole session: freed ones would be compiled again at every tap


func setup(p_area: Vector2, a: Texture2D, p_touch: Vector2, is_long: bool, inks: Dictionary = {}) -> void:
	area = p_area
	touch = p_touch
	long_trip = is_long
	size = area
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	for k in inks:
		if inks[k] is Array:
			own[k] = inks[k]
	night = inks.has("ink_1") and own.is_empty()
	_build()
	put("size", area)
	put("origin", touch)
	put("tex_a", a)
	put("tex_b", a)
	for k in inks:
		if not own.has(k):
			put(k, inks[k])
	pose(0.0, -1000.0, 0.0)


func set_b(b: Texture2D) -> void:
	put("tex_b", b)


## The real photograph and its words. Each transition brings them in with its own material and says where they go.
func set_fact(id: String, lang := "pt") -> void:
	fact = id
	_entry_sink = float(Facts.ALL[id].get("sink", 30.0))
	var ph := Facts.photo(id)
	if _words_vp != null:
		_words_vp.queue_free()
	var vp := Facts.words(self, id, lang, words_w, _word_inks())
	_words_vp = vp
	var room := _room(Facts.ALL[id].cut)
	var s := minf(room.x / maxf(1.0, ph.get_width()), room.y / maxf(1.0, ph.get_height()))
	put("photo", ph)
	put("words", vp.get_texture())
	put("cut_out", 1.0 if Facts.ALL[id].cut else 0.0)
	put("rooted", 1.0 if Facts.ALL[id].has("sink") else 0.0)
	_place(Vector2(ph.get_size()) * s * 0.5, Vector2(vp.size_2d_override) * 0.5)


## Sets any curiosity entry from facts_data.gd (all 102 items: 44 with real PD photos + 58 text-only).
func set_fact_entry(entry: Dictionary, lang := "pt") -> void:
	var id := String(entry.get("id", ""))
	if Facts.ALL.has(id):
		set_fact(id, lang)
		return
	fact = id
	var ppath := String(entry.get("photo", ""))
	var has_ph := ppath != ""
	var is_cut := bool(entry.get("cut", false))
	_entry_sink = float(entry.get("sink", 0.0))
	var ph := Facts.photo_at(ppath)
	if _words_vp != null:
		_words_vp.queue_free()
	var vp := Facts.words_from_entry(self, entry, lang, words_w, _word_inks())
	_words_vp = vp
	var room := _room(is_cut)
	var s := minf(room.x / maxf(1.0, ph.get_width()), room.y / maxf(1.0, ph.get_height())) if has_ph else 0.0
	put("photo", ph)
	put("words", vp.get_texture())
	put("cut_out", 1.0 if is_cut else 0.0)
	put("rooted", 1.0 if _entry_sink > 0.0 else 0.0)
	_place(Vector2(ph.get_size()) * s * 0.5 if has_ph else Vector2(1.0, 1.0), Vector2(vp.size_2d_override) * 0.5)


## Largest size of the photograph; `cut` = the piece is cut out of its background.
func _room(_cut: bool) -> Vector2:
	return photo_max


## Kicker, title, body, credits.
func _word_inks() -> Array:
	if own.has("words"):
		return own.words
	if night:
		return [Color("a9c4ff"), Color("efe7f4"), Color("efe7f4"), Color("b3a8d8")]
	return [Color("f5bf64"), Color("fff0ca"), Color("fff0ca"), Color("d9b98c")]


## Photograph above, words below, centred on any screen height.
func _place(half: Vector2, words_half: Vector2) -> void:
	var top := (area.y - 1280.0) * 0.5
	put("photo_box", Vector4(area.x * 0.5, top + 400.0, half.x, half.y))
	put("words_box", Vector4(area.x * 0.5, _words_y(top + 758.0, words_half.y), words_half.x, words_half.y))


## Centre of the words for a given top: a long text on a short screen starts higher, so that it ends above the row of the controls.
func _words_y(top: float, half: float) -> float:
	return minf(top, area.y - WORDS_FOOT - half * 2.0) + half


func pose(ti: float, to: float, load_k: float) -> void:
	put("ti", ti)
	put("to", to)
	put("clock", ti)
	card_t = ti - card_from if fact != "" else -1.0
	put("card_t", card_t)
	put("load_card", load_k)
	_pose(ti, to, load_k)


## True when the picture of the hold is at rest and the next panel may start to build (the grains wait for a finished figure).
func resting() -> bool:
	return fact == "" or card_t >= card_len


func put(k: String, v) -> void:
	if k == "words_box":
		row_up = area.y - v.y - v.w - row_gap if row_gap > 0.0 else -1.0
	for m in mats:
		m.set_shader_parameter(k, v)


func _build() -> void:
	pass


func _pose(_ti: float, _to: float, _load_k: float) -> void:
	pass


## `n` marks drawn by the vertex shader from INSTANCE_ID; the identity transforms go in as one block, not one by one.
func _marks(n: int) -> MultiMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.mesh = q
	mm.instance_count = n
	var b := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0])
	while b.size() < n * 8:
		b.append_array(b)
	b.resize(n * 8)
	mm.buffer = b
	return mm


func _mat(path: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	if not _shaders.has(path):
		_shaders[path] = load(path)
	m.shader = _shaders[path]
	mats.append(m)
	return m


func _full_rect(m: Material) -> ColorRect:
	var r := ColorRect.new()
	r.size = area
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.material = m
	add_child(r)
	return r
