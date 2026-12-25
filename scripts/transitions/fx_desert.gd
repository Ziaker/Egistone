extends "res://scripts/transitions/fx_base.gd"
## 2 "Travessia" (hatching first): the panel falls back, lies on the ground and turns into hatched dunes; the camera flies
## over them while the game loads; the next panel is dug out of the sand and stands up. Panel to panel: one dune passes
## under the picture and leaves the next one behind it.

const ROWS := 260          # strips of the mesh
const LINES := 170.0       # ink lines drawn on it
const COLS := 72
var sky: ColorRect
var ground: MeshInstance2D
var near: MeshInstance2D        # the rows in front of the monument
var statue: ColorRect
var page: ColorRect
const SPLIT := 118              # first row in front of it
const FLIGHT := 1200.0          # fastest the camera flies, in world pixels a second
static var _meshes := {}


func _init() -> void:
	in_len = 1.05
	out_len = 1.05
	short_lag = 0.0
	card_from = 1.15
	card_len = 1.75
	photo_max = Vector2(600, 640)
	words_w = 610.0


func _build() -> void:
	if not long_trip:
		out_len = 0.80
	sky = _full_rect(_mat("res://scripts/transitions/desert_sky.gdshader"))
	sky.visible = long_trip
	var gm := _mat("res://scripts/transitions/desert_ground.gdshader")
	ground = _strip(0, SPLIT if long_trip else ROWS, gm)
	if long_trip:
		statue = _full_rect(_mat("res://scripts/transitions/desert_photo.gdshader"))
		statue.visible = false
		near = _strip(SPLIT, ROWS, gm)
		page = _full_rect(_mat("res://scripts/transitions/desert_page.gdshader"))
		page.visible = false
	put("rows", LINES)
	put("horizon", area.y * 0.37)


func _strip(from: int, to: int, m: Material) -> MeshInstance2D:
	var n := MeshInstance2D.new()
	var key := Vector2i(from, to)
	if not _meshes.has(key):
		_meshes[key] = _rows_mesh(from, to)
	n.mesh = _meshes[key]
	n.material = m
	add_child(n)
	return n


## The words are written on the sand, so they take the ink of the drawing.
func _word_inks() -> Array:
	if own.has("words_page"):
		return own.words_page
	if night:
		return [Color("4a2a9a"), Color("190f2e"), Color("190f2e"), Color("4b3c78")]
	return [Color("a3301a"), Color("402433"), Color("402433"), Color("6d4438")]


func _place(half: Vector2, words_half: Vector2) -> void:
	row_gap = 20.0
	var y := area.y - words_half.y - WORDS_FOOT
	put("words_box", Vector4(area.x * 0.5, y, words_half.x, words_half.y))
	var crest := y - words_half.y - 62.0
	put("page_y", crest)
	_foot = area.y * (0.37 + 0.97 * pow(float(SPLIT) / ROWS, 1.55))
	_half = half
	_sink = float(Facts.ALL[fact].get("sink", 30.0)) if Facts.ALL.has(fact) else _entry_sink
	out_len = 1.42
	statue.visible = true
	page.visible = true


var _foot := 850.0
var _half := Vector2(250, 300)
var _sink := 30.0          # pixels of the photograph that stay under the sand


func _rows_mesh(from: int, to: int) -> ArrayMesh:
	var uv := PackedVector2Array()
	var pos := PackedVector2Array()
	var idx := PackedInt32Array()
	for r in range(from, to + 1):
		for c in COLS + 1:
			uv.append(Vector2(float(c) / COLS, float(r) / ROWS))
			pos.append(Vector2(uv[-1].x * 720.0, uv[-1].y * 1280.0))
	for r in to - from:
		for c in COLS:
			var a := r * (COLS + 1) + c
			idx.append_array([a, a + 1, a + COLS + 1, a + 1, a + COLS + 2, a + COLS + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_TEX_UV] = uv
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


func _pose(ti: float, to: float, load_k: float) -> void:
	if not long_trip:
		put("pulse", clampf(ti / 0.80, 0.0, 1.0))
		return
	var down := smoothstep(0.0, 1.0, clampf(ti / 0.95, 0.0, 1.0))
	var late := 0.40 if fact != "" else 0.0      # the monument goes first, then the next panel comes out of the sand
	var up := smoothstep(0.0, 1.0, clampf((to - late) / 1.0, 0.0, 1.0))
	put("tilt", down * (1.0 - up))
	put("use_b", 1.0 if to > 0.0 else 0.0)
	put("buried", smoothstep(0.35, 1.35, ti) * (1.0 - smoothstep(late - 0.05, late + 0.45, to)))
	# the camera flies until the monument starts to come up, then only drifts closer
	put("scroll", _flight(ti))
	if fact != "":
		var near_k := 1.0 + 0.010 * maxf(0.0, card_t - 0.6)
		var foot := area.y * 0.37 + (_foot - area.y * 0.37) * near_k
		put("foot", foot)
		put("photo_box", Vector4(area.x * 0.5, foot - _half.y * near_k + _sink, _half.x * near_k, _half.y * near_k))
		put("rise", _spring(clampf(card_t / 1.15, 0.0, 1.0)))
		put("leave", smoothstep(0.0, 1.0, clampf(to / 0.5, 0.0, 1.0)))
		put("page", _spring(clampf((card_t - 0.30) / 0.65, 0.0, 1.0)) * (1.0 - smoothstep(0.0, 1.0, clampf((to - 0.10) / 0.38, 0.0, 1.0))))
	# the star rises with the loading
	put("sun_at", Vector2(area.x * 0.5, area.y * lerpf(0.385, 0.215, ease(load_k, 0.7))))


func _spring(x: float) -> float:
	return 1.0 - pow(1.0 - x, 3.0)


func _flight(ti: float) -> float:
	var t := maxf(0.0, ti - 0.25)
	if fact == "":
		return 900.0 * pow(t, 1.35)
	var stop := card_from + 0.5
	var u := minf(t / stop, 1.0)
	return FLIGHT * stop * (0.5 * u - sin(TAU * u) / (2.0 * TAU)) + 30.0 * maxf(0.0, t - stop)
