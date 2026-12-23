extends Node3D
## Ra's spell VFX in 3D (Items 5, 14, 15, 16). Three looks per spell are kept side by side until the creator picks
## one (prototypes/spell_showcase.gd plays them all). Every effect follows the same grammar, from the VFX research
## in docs/art-references.md §11: a readable ANTICIPATION (charge, tension, a held beat), a short IMPACT (the
## brightest frame, hit-stop, shake), then a quick DISSIPATION so the board is readable again.
##
## The FX never removes stones itself: at the impact it calls `on_impact`, which casts the spell on the board, and
## hands the game a break plan (per cell: break style, delay, extra) so each stone breaks when the light reaches it.

const BEAM_SHADER = preload("res://assets/shaders/fx/fx_beam.gdshader")
const RING_SHADER = preload("res://assets/shaders/fx/fx_ring.gdshader")
const DISK_SHADER = preload("res://assets/shaders/fx/fx_disk.gdshader")
const RIBBON_SHADER = preload("res://assets/shaders/fx/fx_ribbon.gdshader")

const GOLD := Color(1.0, 0.62, 0.18)
const WHITE_GOLD := Color(1.0, 0.92, 0.7)
const EMBER := Color(1.0, 0.42, 0.12)
const FRONT := 0.75          # z in front of the stones
const Z := 0.3               # stones plane (game_3d Z_PIECE)
const RIB_W := 2.2           # stroke ribbons read at phone size only when bold

## Chosen look per spell (0 = A, 1 = B, 2 = C). The creator picks; until then the showcase switches them.
const LOOK_NAMES := {
	"line_cut": ["Chicote de luz", "Chicote de luz", "Chicote de luz"],
	"sun_beam": ["Círculo de Rá", "Círculo de Rá", "Círculo de Rá"],
	"divine_light": ["Alvorada divina", "Alvorada divina", "Alvorada divina"],
}
var look := {"line_cut": 0, "sun_beam": 0, "divine_light": 0}
var game                      # game_3d.gd
var _ribbon_mat: ShaderMaterial
var _sun: MeshInstance3D      # the aiming sun (Sun Beam)
var _sun_mat: ShaderMaterial
var _cone: MeshInstance3D
var _sun_col := 2.0
var _sun_t := 0.0
var _sun_charge := 0.0


var sun_beam_fx      # scripts/fx/sun_beam_fx.gd (the redone Sun Beam)


## Waits between the four only while the run is put together behind the loading screen (game_3d._breathe).
func setup(g) -> void:
	game = g
	sun_beam_fx = load("res://scripts/fx/sun_beam_fx.gd").new()
	add_child(sun_beam_fx)
	sun_beam_fx.setup(g)
	await g._breathe()
	line_cut_fx = load("res://scripts/fx/line_cut_fx.gd").new()
	add_child(line_cut_fx)
	line_cut_fx.setup(g)
	await g._breathe()
	divine_fx = load("res://scripts/fx/divine_fx.gd").new()
	add_child(divine_fx)
	divine_fx.setup(g)
	await g._breathe()
	light_burst_fx = load("res://scripts/fx/light_burst_fx.gd").new()
	add_child(light_burst_fx)
	light_burst_fx.setup(g)
	_ribbon_mat = ShaderMaterial.new()
	_ribbon_mat.shader = RIBBON_SHADER


func _process(delta: float) -> void:
	var rd := delta / maxf(0.05, Engine.time_scale)
	_sun_t += rd
	if _sun != null and _sun.visible:
		var target_x := _sun_col + 0.5
		_sun.position.x = lerpf(_sun.position.x, target_x, 1.0 - exp(-rd * 14.0))
		_sun.position.y = -0.62 + sin(_sun_t * 2.2) * 0.05
		_sun_mat.set_shader_parameter("spin", _sun_t * 1.5)
		_sun_mat.set_shader_parameter("charge", _sun_charge)
		if _cone != null and _cone.visible:
			_cone.position.x = _sun.position.x


# =====================================================================================================
# Primitives
# =====================================================================================================

func _tw() -> Tween:
	var t := create_tween()
	t.set_ignore_time_scale(true)
	return t


## Runs fn(k) for k 0 → 1 over dur seconds (real time), then frees `owner_node` if given.
func _anim(dur: float, fn: Callable, delay := 0.0, ease_fn := Tween.EASE_IN_OUT, trans := Tween.TRANS_SINE) -> Tween:
	var t := _tw()
	if delay > 0.0:
		t.tween_interval(delay)
	t.tween_method(fn, 0.0, 1.0, dur).set_ease(ease_fn).set_trans(trans)
	return t


func _kill_later(n: Node, t: float) -> void:
	var tw := _tw()
	tw.tween_interval(t)
	tw.tween_callback(n.queue_free)


func _beam(from: Vector3, to: Vector3, radius: float, col: Color, intensity := 3.0) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = 1.0
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 20
	cm.rings = 1
	var m := ShaderMaterial.new()
	m.shader = BEAM_SHADER
	m.set_shader_parameter("color", Vector3(col.r, col.g, col.b))
	m.set_shader_parameter("intensity", intensity)
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_place_beam(mi, from, to)
	return mi


## Cylinder local +Y points from `to` to `from` so that UV.y = 0 sits at `from`.
func _place_beam(mi: MeshInstance3D, from: Vector3, to: Vector3) -> void:
	var d := from - to
	var l := maxf(0.001, d.length())
	var y := d / l
	var x := y.cross(Vector3.FORWARD)
	if x.length() < 0.01:
		x = y.cross(Vector3.RIGHT)
	x = x.normalized()
	var z := x.cross(y).normalized()
	mi.transform = Transform3D(Basis(x, y * l, z), (from + to) * 0.5)


func _bset(mi: MeshInstance3D, k: String, v) -> void:
	(mi.material_override as ShaderMaterial).set_shader_parameter(k, v)


func _ring(at: Vector3, size: float, col: Color, facing := Vector3.BACK) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := ShaderMaterial.new()
	m.shader = RING_SHADER
	m.set_shader_parameter("color", Vector3(col.r, col.g, col.b))
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = at
	if facing != Vector3.BACK:
		mi.look_at(at - facing, Vector3.UP if absf(facing.y) < 0.9 else Vector3.FORWARD)
	return mi


func _cell_pos(cell: Vector2i) -> Vector3:
	return Vector3(cell.x + 0.5, -(cell.y + 0.5), Z)


func _sparks_at(at: Vector3, col: Color, n: int, speed: float, life := 0.35, s := 0.16, up := 0.0) -> void:
	for i in n:
		var a := randf() * TAU
		game._spark(at, col, Vector3(cos(a), sin(a) + up, randf_range(0.2, 0.8)) * randf_range(0.4, 1.0) * speed, life * randf_range(0.7, 1.2), s)


# =====================================================================================================
# Sun Beam (Ra, Item 14)
# =====================================================================================================

## The aiming sun appears above the board when the spell opens; the finger slides it over a column.
func sun_aim_show(col: int, cols := 1) -> void:
	sun_beam_fx.aim_show(col, cols)


func sun_aim_move(col: int) -> void:
	sun_beam_fx.aim_move(col)


func sun_aim_hide() -> void:
	sun_beam_fx.aim_hide()


## Sun Beam constant charge (chosen Option C): stop / resume when the run is paused or resumed mid-aim.
func sun_charge_stop() -> void:
	sun_beam_fx.charge_stop()


func sun_charge_resume() -> void:
	sun_beam_fx.charge_resume()


func sun_fire(cols: Array, bottom_row: bool, on_impact: Callable) -> void:
	sun_beam_fx.fire(cols, bottom_row, on_impact)


# =====================================================================================================
# Line cut and Divine Light: the effects live in line_cut_fx.gd and divine_fx.gd
# =====================================================================================================

var line_cut_fx      # scripts/fx/line_cut_fx.gd
var divine_fx        # scripts/fx/divine_fx.gd


func line_cut(strokes: Array, cells: Array, on_impact: Callable) -> void:
	line_cut_fx.play(strokes, cells, on_impact)


func divine_match(cells: Array, gold: bool) -> Dictionary:
	return divine_fx.match(cells, gold)


func divine_cast() -> void:
	divine_fx.cast_pulse()


# =====================================================================================================
# Light Burst: the effect lives in light_burst_fx.gd
# =====================================================================================================

var light_burst_fx   # scripts/fx/light_burst_fx.gd


func light_burst_mark(cells: Array) -> void:
	light_burst_fx.mark(cells)


func light_burst_detonate(bursts: Array) -> Dictionary:
	return light_burst_fx.detonate(bursts)
