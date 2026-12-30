extends Control
## Living title background: painting + drifting clouds, sun/moon halo, water, blue flame,
## wind-blown sand and the ambience that follows the same gusts. The paintings are the game's own files, untouched.
## Follows Settings.reduce_motion() (only the halo breathes, weaker) and Settings gfx_quality.

const BG_SHADER := preload("res://scripts/fx/title_bg.gdshader")
const SET_SHADER := preload("res://scripts/fx/title_set.gdshader")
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
	# his own shader (title_set.gdshader): the drum; layers made by tools/art/title_alive/set_layers.py
	"set": {
		"mask": "set_mask.png", "drum": true, "gusts": Vector2(5.5, 8.5), "grains": 2.0,     # sandstorms, one after the other
		"sand": [Color("b8692e"), Color("d08a45"), Color("a4502a"), Color("e8b776")],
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
## Set strikes his drum: a phrase of two blows, start-to-start interval, when each falls, how strong, and the hand's rise.
const BEAT_MIN := 5.5
const BEAT_MAX := 8.5
const BEAT_AT := [0.55, 1.30]
const BEAT_AMP := [0.72, 1.0]
const BEAT_RISE := 0.42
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
## Set's drum: seconds since the last two blows (x the newest), their strength, and how far up the hand is.
var beat_age := Vector2(100, 100)
var beat_amp := Vector2.ZERO
var beats := 0                # blows so far: the ribbons throw their dust when it changes
var lift := 0.0
var _phrase := 100.0          # seconds into the current phrase
var _struck := 2
var _next_phrase := 1.6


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
		beat_age = Vector2(100, 100)
		beat_amp = Vector2.ZERO
		lift = 0.0
		_phrase = 100.0
		_struck = BEAT_AT.size()
		_next_phrase = 1.6
		refresh()
	ambience.set_god(g, fade)


## Leaving the title: the picture is hidden by the caller, the sound fades.
func leave(fade := 0.35) -> void:
	ambience.leave(fade)


## The clocks the menu ribbons follow (scripts/ui/title_ribbons.gd).
func clock() -> float:
	return _t


func gust_age() -> float:
	return _gust_age


func travel() -> float:
	return _travel


## The wind-blown grains' material: whoever draws more of them shares its clock.
func sand_material() -> ShaderMaterial:
	return _sm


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
	var drum: bool = d.get("drum", false)
	_bm.shader = SET_SHADER if drum else BG_SHADER
	if drum:
		var own := {
			"art": art, "mask": load(ART + String(d.mask)), "art_size": art.get_size(), "sky_tex": load(ART + "set_sky.webp"),
			"hand_tex": load(ART + "set_hand.png"), "skin_tex": load(ART + "set_skin.png"), "noise_tex": load(ART + "noise.png"), "dust_tex": load(ART + "set_dust.png"),
			"rect_size": size, "clouds_on": moving and quality != "low", "heat_on": moving and quality == "high", "beat_on": moving, "storm_on": moving and quality != "low",
			"halo_amt": 0.0 if not effects else (0.55 if reduced else 1.0),
		}
		for k in own:
			_bm.set_shader_parameter(k, own[k])
		_sm.set_shader_parameter("mask", own.mask)
		_sm.set_shader_parameter("art_size", own.art_size)
		_sand.visible = moving
		if moving:
			_fill_sand(d.sand)
		ambience.set_reduced(reduced)
		_push()
		return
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
	mm.instance_count = int(GRAINS[quality] * float(GODS[god].get("grains", 1.0)))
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
	var every: Vector2 = GODS.get(god, {}).get("gusts", Vector2(GUST_MIN, GUST_MAX))
	_next_gust = rng.randf_range(every.x, every.y)


func start_heat() -> void:
	_heat_age = 0.0
	_next_heat = rng.randf_range(HEAT_MIN, HEAT_MAX)


func start_beat() -> void:
	_phrase = 0.0
	_struck = 0
	_next_phrase = rng.randf_range(BEAT_MIN, BEAT_MAX)


func _drum(dt: float) -> void:
	_next_phrase -= dt
	_phrase += dt
	beat_age += Vector2(dt, dt)
	if _next_phrase <= 0.0:
		start_beat()
	while _struck < BEAT_AT.size() and _phrase >= float(BEAT_AT[_struck]):
		beat_age = Vector2(_phrase - float(BEAT_AT[_struck]), beat_age.x)
		beat_amp = Vector2(float(BEAT_AMP[_struck]), beat_amp.x)
		ambience.strike(float(BEAT_AMP[_struck]))
		_struck += 1
		beats += 1
	if _struck < BEAT_AT.size():
		# up slowly, then down hard: on the skin exactly when the blow sounds
		var left: float = float(BEAT_AT[_struck]) - _phrase
		lift = smoothstep(BEAT_RISE, 0.14, left) * (1.0 - pow(1.0 - clampf(left / 0.075, 0.0, 1.0), 2.0)) * lerpf(0.7, 1.0, float(BEAT_AMP[_struck]))
	else:
		lift = 0.0
	if lift < 0.02 and beat_age.x < 0.34:
		lift = beat_amp.x * (-0.16 * exp(-beat_age.x * 30.0) + 0.13 * sin(clampf((beat_age.x - 0.05) / 0.29, 0.0, 1.0) * PI))      # it sinks in and springs back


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
		if god == "set":
			_drum(dt)
	else:
		gust = 0.0
		pulse = 0.0
		beat_age = Vector2(100, 100)
		lift = 0.0
	ambience.set_gust(gust)
	_push()


func _push() -> void:
	_bm.set_shader_parameter("t", _t)
	_sm.set_shader_parameter("t", _t)
	_sm.set_shader_parameter("travel", _travel)
	_sm.set_shader_parameter("gust_age", _gust_age)
	_bm.set_shader_parameter("gust", gust)
	_bm.set_shader_parameter("cycle", _cycle)
	if god == "set":
		_bm.set_shader_parameter("beat_age", beat_age)
		_bm.set_shader_parameter("beat_amp", beat_amp)
		_bm.set_shader_parameter("lift", lift)
		_bm.set_shader_parameter("travel", _travel)
		_bm.set_shader_parameter("gust_age", _gust_age)
		return
	_bm.set_shader_parameter("far_off", _far)
	_bm.set_shader_parameter("near_off", _near)
	_bm.set_shader_parameter("pulse", pulse)
	_bm.set_shader_parameter("pulse_age", _heat_age)
