extends Node3D
## Feedback of a tall tower, in the stone of the well itself: carmine ink soaks down from the brim along the pillars, the stones of
## the high rows shiver and grit falls from the ledges. It grows with the row the tower has reached and never tells how much of the
## reflex time (Board.grace) is left. Off while Anubis's linen holds the brim.

const Alarm = preload("res://scripts/fx/tower_alarm.gdshader")
const ROW_LEVEL := [1.0, 0.65, 0.4]     # row 0 (the brim), 1, 2
const RISE_RATE := 2.2                  # level per second
const FALL_RATE := 1.6
const BREATH_HZ := 0.8                  # slow: a swell, not a blink

var target := 0.0
var level := 0.0
var mat: ShaderMaterial
var stain: MeshInstance3D
var grit: Array = []
var _t := 0.0


func _init() -> void:
	name = "TowerAlarm"
	mat = ShaderMaterial.new()
	mat.shader = Alarm
	var q := QuadMesh.new()
	q.size = Vector2(10.4, 7.6)
	stain = MeshInstance3D.new()
	stain.mesh = q
	stain.position = Vector3(3.0, -2.4, 0.66)
	stain.material_override = mat
	stain.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	stain.visible = false
	add_child(stain)
	for x in [0.02, 5.98]:
		grit.append(_grit(x))


## What the tower asks for now.
static func wanted(board, lost: bool) -> float:
	if lost or board.over or board.top_wrap:
		return 0.0
	for r in ROW_LEVEL.size():
		if board.row_occupied(r):
			return ROW_LEVEL[r]
	return 0.0


func update(delta: float, board, lost: bool, frozen: bool, hour: float) -> void:
	target = wanted(board, lost)
	level = move_toward(level, target, delta * (RISE_RATE if target > level else FALL_RATE))
	stain.visible = level > 0.001
	var calm := Settings.reduce_motion()
	var falls := level > 0.5 and not calm and not frozen and Settings.gfx("gfx_ambient")
	for g in grit:
		g.emitting = falls
	if not stain.visible:
		return
	if not frozen and not calm:
		_t += delta
	var swell := {"normal": 1.0, "reduced": 0.45}.get(Settings.flash_mode(), 0.0) as float
	if calm:
		swell = 0.0
	mat.set_shader_parameter("level", level)
	mat.set_shader_parameter("night", smoothstep(0.15, 1.0, hour))
	mat.set_shader_parameter("breath", swell * level * (0.5 - 0.5 * cos(TAU * BREATH_HZ * _t)))


## Shiver of the stone in row `r`: the higher the tower, the stronger; the lower rows only feel an echo of it.
func shiver(r: int, c: int) -> Vector2:
	if level <= 0.02 or r > 2 or Settings.reduce_motion():
		return Vector2.ZERO
	var k: float = level * level * [1.0, 0.7, 0.45][r]
	return Vector2(sin(_t * 41.0 + c * 3.1) * 0.028, cos(_t * 37.0 + c) * 0.022) * k


func _grit(x: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = 14
	p.lifetime = 1.3
	p.randomness = 0.6
	p.position = Vector3(x, 0.1, 0.75)
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-1, -6, -1), Vector3(2, 7, 2))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(0.12, 0.2, 0.05)
	pm.direction = Vector3(0.0, -1.0, 0.0)
	pm.spread = 12.0
	pm.initial_velocity_min = 0.2
	pm.initial_velocity_max = 0.8
	pm.gravity = Vector3(0.0, -4.2, 0.0)
	pm.angle_min = 0.0
	pm.angle_max = 180.0
	pm.scale_min = 0.5
	pm.scale_max = 1.5
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 0.95))
	fade.set_color(1, Color(1, 1, 1, 0))
	fade.add_point(0.65, Color(1, 1, 1, 0.85))
	var gt := GradientTexture1D.new()
	gt.gradient = fade
	pm.color_ramp = gt
	p.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(0.045, 0.03)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color("d79a74")
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	q.material = m
	p.draw_pass_1 = q
	p.emitting = false
	add_child(p)
	return p
