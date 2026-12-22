extends Control
## Living title background: painting + drifting clouds, sun/moon halo, water, blue flame,
## wind-blown sand and the ambience that follows the same gusts. The paintings are the game's own files, untouched.
## Follows Settings.reduce_motion() (only the halo breathes, weaker) and Settings gfx_quality.

const BG_SHADER := preload("res://scripts/fx/title_bg.gdshader")
const SAND_SHADER := preload("res://scripts/fx/title_sand.gdshader")
const Ambience := preload("res://scripts/ui/title_ambience.gd")
const ART := "res://assets/ui/nilo/alive/"

const GODS := {
	"ra": {
		"mask": "ra_mask.png", "far": "ra_far.webp", "near": "ra_near.webp", "far_y": 440.0, "near_y": 440.0,
		"cloud_top": Vector2(445, 475), "night": false, "star": Vector2(467, 357), "star_r": 75.0, "water_top": 1110.0, "water": "ra_water.webp", "water_y0": 1216.0,
		"sand": [Color("c98a3e"), Color("b8742f"), Color("dba85c"), Color("9c5f2a")],
	},
	"anubis": {
		"mask": "anubis_mask.png", "far": "anubis_far.webp", "near": "anubis_near.webp", "far_y": 300.0, "near_y": 344.0,
		"cloud_top": Vector2(302, 330), "night": true, "star": Vector2(574, 641), "star_r": 319.0, "water_top": 1600.0,
		"repaint": true, "pad": Vector2(32, 64),
		"sand": [Color("d9c3a4"), Color("bfa9b4"), Color("e6d6bd"), Color("a58d9d")],
	},
}
## Clouds, in art pixels per second (the painting is 941-1125 px wide).
const FAR_SPEED := 6.0
const NEAR_SPEED := 14.0
## Anubis: half the way each layer travels before it is repainted (far, near), same speeds.
const SWING := Vector2(26, 60)
## Gusts: start-to-start interval drawn between these two (creator's choice: every 12 to 20 s).
const GUST_MIN := 12.0
const GUST_MAX := 20.0
## Ra's sun gives off a wave of heat now and then (creator's pick A, 2026-12-21): start-to-start interval and length, in seconds.
const HEAT_MIN := 9.0
const HEAT_MAX := 14.0
const HEAT_LEN := 5.5
const GRAINS := {"high": 640, "medium": 360, "low": 150}

var god := ""
var quality := "high"
var reduced := false
var effects := true            # false = the plain painting, for the performance comparison
var gust := 0.0
var rng := RandomNumberGenerator.new()
var ambience: Node
var _bg: ColorRect
var _bm: ShaderMaterial
var _sand: MultiMeshInstance2D
var _sm: ShaderMaterial
var _t := 0.0
var _far := 0.0
var _near := 0.0
var _far_w := 1.0
var _near_w := 1.0
var _travel := 0.0
var _cycle := 0.5
var _gust_age := 100.0
var _next_gust := 5.0
var pulse := 0.0
var _heat_age := 100.0
var _next_heat := 3.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	rng.randomize()


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	clip_contents = true
	_bg = ColorRect.new()
	_bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bm = ShaderMaterial.new()
	_bm.shader = BG_SHADER
	_bg.material = _bm
	add_child(_bg)
	_bm.set_shader_parameter("noise_tex", load(ART + "noise.png"))
	_sm = ShaderMaterial.new()
	_sm.shader = SAND_SHADER
	_sand = MultiMeshInstance2D.new()
	_sand.material = _sm
	add_child(_sand)
	ambience = Ambience.new()
	add_child(ambience)
	Settings.changed.connect(func(k): if k in ["", "reduce_motion", "gfx_quality"]: refresh())
	resized.connect(_fit)
	_fit()


func set_god(g: String, fade := 0.8) -> void:
	if not GODS.has(g):
		g = "ra"
	if g != god:
		god = g
		_far = 0.0
		_near = 0.0
		_cycle = 0.5
		refresh()
	ambience.set_god(g, fade)


## Leaving the title: the picture is hidden by the caller, the sound fades.
func leave(fade := 0.35) -> void:
	ambience.leave(fade)


## The clocks the menu ribbons follow (scripts/ui/title_ribbons.gd).
func clock() -> float:
	return _t


func pulse_age() -> float:
	return _heat_age


func refresh() -> void:
	reduced = Settings.reduce_motion()
	quality = String(Settings.get_value("gfx_quality"))
	if not GRAINS.has(quality):
		quality = String(Settings.get_value("gfx_detail"))   # "custom": the detail switch decides
	if not GRAINS.has(quality):
		quality = "high"
	if god == "":
		return
	var d: Dictionary = GODS[god]
	var art := Nilo.title_bg(god)
	var moving := effects and not reduced
	var clouds := moving and quality != "low"
	var far: Texture2D = load(ART + String(d.far)) if clouds else null
	var near: Texture2D = load(ART + String(d.near)) if clouds else null
	var on := {
		"art": art, "mask": load(ART + String(d.mask)), "art_size": art.get_size(),
		"far_tex": far, "near_tex": near, "far_y": d.far_y, "near_y": d.near_y, "cloud_top": d.cloud_top,
		"night": d.night, "star_pos": d.star, "star_r": d.star_r, "water_top": d.water_top,
		"repaint": d.get("repaint", false), "pad": d.get("pad", Vector2.ZERO), "swing": SWING,
		"clouds_on": clouds, "water_on": moving, "rings_on": moving and quality != "low",
		"heat_on": moving and quality == "high", "detail_on": quality != "low",
		"flame_on": moving and god == "anubis", "sway_on": moving and god == "anubis" and quality != "low",
		"water_y0": float(d.get("water_y0", 0.0)) if moving else 0.0, "halo_amt": 0.0 if not effects else (0.55 if reduced else 1.0),
	}
	if clouds:
		on["far_size"] = far.get_size()
		on["near_size"] = near.get_size()
		_far_w = far.get_width()
		_near_w = near.get_width()
	on["water_tex"] = load(ART + String(d.water)) if moving and d.has("water") else null
	on["sway_tex"] = load(ART + "anubis_sway.png") if on.sway_on else null
	if on.flame_on:
		on["flame_tex"] = load(ART + "anubis_flame.png")
		on["flame_clean"] = load(ART + "anubis_flame_clean.png")
		on["flame_mask"] = load(ART + "anubis_flame_mask.png")
	for k in on:
		_bm.set_shader_parameter(k, on[k])
	_sm.set_shader_parameter("mask", on.mask)
	_sm.set_shader_parameter("art_size", on.art_size)
	_sand.visible = moving
	if moving:
		_fill_sand(d.sand)
	ambience.set_reduced(reduced)
	_push()


func _fill_sand(cols: Array) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 7
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_2D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = q
	mm.instance_count = int(GRAINS[quality])
	for i in mm.instance_count:
		mm.set_instance_transform_2d(i, Transform2D.IDENTITY)
		var c: Color = cols[r.randi() % cols.size()]
		c.a = 1.0 if r.randf() < 0.28 else 0.0     # the share that passes in front of the character
		mm.set_instance_color(i, c)
		mm.set_instance_custom_data(i, Color(r.randf(), r.randf(), r.randf(), r.randf()))
	_sand.multimesh = mm


func _fit() -> void:
	if _bm != null:
		_bm.set_shader_parameter("rect_size", size)
		_sm.set_shader_parameter("rect_size", size)


func start_gust() -> void:
	_gust_age = 0.0
	_next_gust = rng.randf_range(GUST_MIN, GUST_MAX)


func start_heat() -> void:
	_heat_age = 0.0
	_next_heat = rng.randf_range(HEAT_MIN, HEAT_MAX)


static func heat_envelope(a: float) -> float:
	return smoothstep(0.0, 1.3, a) * (1.0 - smoothstep(2.6, HEAT_LEN, a))


static func envelope(a: float) -> float:
	return smoothstep(0.0, 1.5, a) * (1.0 - smoothstep(2.3, 4.7, a))


func _process(dt: float) -> void:
	if not visible or god == "" or not effects:
		return
	_t += dt * (0.6 if reduced else 1.0)
	if not reduced:
		_next_gust -= dt
		_gust_age += dt
		if _next_gust <= 0.0:
			start_gust()
		gust = envelope(_gust_age - 0.4)
		_far = fposmod(_far + FAR_SPEED * dt * (1.0 + 1.6 * gust), _far_w)     # wrapped: the layers tile
		_near = fposmod(_near + NEAR_SPEED * dt * (1.0 + 1.6 * gust), _near_w)
		_cycle = fposmod(_cycle + dt * NEAR_SPEED / (2.0 * SWING.y) * (1.0 + 0.6 * gust), 1.0)
		_travel += dt * lerpf(0.075, 0.62, gust)
		_next_heat -= dt
		_heat_age += dt
		if _next_heat <= 0.0:
			start_heat()
		pulse = heat_envelope(_heat_age) if god == "ra" else 0.0
	else:
		gust = 0.0
		pulse = 0.0
	ambience.set_gust(gust)
	_push()


func _push() -> void:
	_bm.set_shader_parameter("t", _t)
	_bm.set_shader_parameter("far_off", _far)
	_bm.set_shader_parameter("near_off", _near)
	_bm.set_shader_parameter("cycle", _cycle)
	_sm.set_shader_parameter("t", _t)
	_sm.set_shader_parameter("travel", _travel)
	_sm.set_shader_parameter("gust_age", _gust_age)
	_bm.set_shader_parameter("gust", gust)
	_bm.set_shader_parameter("pulse", pulse)
	_bm.set_shader_parameter("pulse_age", _heat_age)
