extends Node3D
## Building blocks for Ra's spell VFX (docs/art-references.md §11): every element is a mesh or a GPU particle burst
## drawn by the master VFX shader (assets/shaders/fx/vfx_master.gdshader) with a grayscale mask, a gradient map and
## an erosion texture made in Blender (tools/art/vfx_textures.py). Effects only compose these pieces and animate
## intensity / alpha / erode / transform through tweens that ignore Engine.time_scale (they run in real time even
## while a spell's slow motion is on).

const MASTER = preload("res://assets/shaders/fx/vfx_master.gdshader")
const T_STREAK = preload("res://assets/art/vfx/vfx_streak.png")
const T_EROSION = preload("res://assets/art/vfx/vfx_erosion.png")
const T_RING = preload("res://assets/art/vfx/vfx_ring.png")
const T_SPARK = preload("res://assets/art/vfx/vfx_spark.png")
const T_FLARE = preload("res://assets/art/vfx/vfx_flare.png")
const T_CIRCLE = preload("res://assets/art/vfx/vfx_sun_circle.png")
const INK = preload("res://assets/shaders/fx/vfx_ink.gdshader")
const T_SLASH = preload("res://assets/art/vfx/vfx_slash.png")
const T_DISC = preload("res://assets/art/vfx/vfx_disc.png")

## Gradient maps (dark → hot): Ra's gold, a white-hot core, ember orange.
const GOLD := [Color("5a1e05"), Color("e07a1a"), Color("ffc24a"), Color("fff3d0")]
const CORE := [Color("c86a14"), Color("ffcf6a"), Color("fff0c8"), Color("ffffff")]
const EMBER := [Color("3a0c02"), Color("b8360c"), Color("ff8a2a"), Color("ffd890")]
const SAND := [Color("4a2a14"), Color("a8703c"), Color("e0b07a"), Color("f6dcb0")]


## Global tempo of an effect: every duration, delay, particle and texture scroll runs this many times faster.
var speed := 1.0
static var _scale_curve_tex: CurveTexture
static var _ramp_cache := {}
static var _part_mat_cache := {}


func tw() -> Tween:
	var t := create_tween()
	t.set_ignore_time_scale(true)
	return t


func anim(dur: float, fn: Callable, delay := 0.0, ease_fn := Tween.EASE_OUT, trans := Tween.TRANS_CUBIC) -> Tween:
	var t := tw()
	if delay > 0.0:
		t.tween_interval(delay / speed)
	t.tween_method(fn, 0.0, 1.0, maxf(0.001, dur / speed)).set_ease(ease_fn).set_trans(trans)
	return t


func later(t: float, fn: Callable) -> void:
	var x := tw()
	x.tween_interval(t / speed)
	x.tween_callback(fn)


func free_after(n: Node, t: float) -> void:
	later(t, func() -> void:
		if is_instance_valid(n):
			n.queue_free())


func material(mask: Texture2D, grad: Array, opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = MASTER
	m.set_shader_parameter("mask", mask)
	m.set_shader_parameter("erosion_tex", T_EROSION)
	for i in 4:
		var c: Color = grad[i]
		m.set_shader_parameter("g%d" % i, Vector3(c.r, c.g, c.b))
	for k in opts:
		var v = opts[k]
		if k in ["pan", "pan2"]:
			v = v * speed
		m.set_shader_parameter(k, v)
	return m


func setp(mi: GeometryInstance3D, k: StringName, v) -> void:
	if is_instance_valid(mi):
		mi.set_instance_shader_parameter(k, v)


func quad(size: Vector2, mat: Material, at: Vector3) -> MeshInstance3D:
	var q := QuadMesh.new()
	q.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = at
	return mi


## An open cylinder hanging from `top` down to `bottom` (UV.y 0 at the top).
func tube(top: Vector3, bottom: Vector3, radius: float, mat: Material, top_radius := -1.0) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius if top_radius < 0.0 else top_radius
	cm.bottom_radius = radius
	cm.height = top.distance_to(bottom)
	cm.cap_top = false
	cm.cap_bottom = false
	cm.radial_segments = 24
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.position = (top + bottom) * 0.5
	return mi


func _ramp(cols: Array, alphas: Array) -> GradientTexture1D:
	var key := "%s|%s" % [str(cols), str(alphas)]
	if _ramp_cache.has(key):
		return _ramp_cache[key]
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cs := PackedColorArray()
	for i in cols.size():
		var c: Color = cols[i]
		c.a = alphas[i]
		offs.append(float(i) / (cols.size() - 1))
		cs.append(c)
	g.offsets = offs
	g.colors = cs
	var t := GradientTexture1D.new()
	t.gradient = g
	_ramp_cache[key] = t
	return t


static func _shared_scale_curve() -> CurveTexture:
	if _scale_curve_tex == null:
		var sc := Curve.new()
		sc.add_point(Vector2(0, 1))
		sc.add_point(Vector2(1, 0))
		_scale_curve_tex = CurveTexture.new()
		_scale_curve_tex.curve = sc
	return _scale_curve_tex


static func _shared_part_mat(kind: String) -> StandardMaterial3D:
	if _part_mat_cache.has(kind):
		return _part_mat_cache[kind]
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = T_SPARK
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.cull_mode = BaseMaterial3D.CULL_DISABLED
	if kind == "dust":
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_MIX
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	elif kind == "glow":
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	else:
		sm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	_part_mat_cache[kind] = sm
	return sm


## One-shot GPU particle burst. kind: "spark" (stretched along velocity, additive), "glow" (soft dots, additive),
## "dust" (soft, alpha-blended sand).
func burst(at: Vector3, amount: int, opts: Dictionary) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.one_shot = true
	p.explosiveness = float(opts.get("explosiveness", 0.95))
	p.lifetime = float(opts.get("life", 0.6))
	p.local_coords = false
	p.fixed_fps = 0
	p.interpolate = false
	p.visibility_aabb = AABB(Vector3(-20, -20, -20), Vector3(40, 40, 40))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = int(opts.get("shape", ParticleProcessMaterial.EMISSION_SHAPE_SPHERE))
	pm.emission_sphere_radius = float(opts.get("radius", 0.2))
	pm.emission_box_extents = opts.get("box", Vector3(0.2, 0.2, 0.05))
	pm.direction = opts.get("dir", Vector3(0, 1, 0))
	pm.spread = float(opts.get("spread", 60.0))
	pm.initial_velocity_min = float(opts.get("v0", 2.0))
	pm.initial_velocity_max = float(opts.get("v1", 5.0))
	pm.gravity = opts.get("gravity", Vector3(0, -6, 0))
	pm.damping_min = float(opts.get("damp", 2.0))
	pm.damping_max = float(opts.get("damp", 2.0)) * 1.5
	pm.radial_accel_min = float(opts.get("radial", 0.0))
	pm.radial_accel_max = float(opts.get("radial", 0.0))
	pm.scale_min = float(opts.get("s0", 0.6))
	pm.scale_max = float(opts.get("s1", 1.2))
	pm.scale_curve = _shared_scale_curve()
	var kind: String = opts.get("kind", "spark")
	var cols: Array = opts.get("grad", GOLD)
	pm.color_ramp = _ramp([cols[3], cols[2], cols[1], cols[0]], [1.0, 1.0, 0.7, 0.0])
	if kind == "spark":
		pm.particle_flag_align_y = true
	p.process_material = pm
	var q := QuadMesh.new()
	if kind == "dust":
		q.size = Vector2.ONE * float(opts.get("size", 0.5))
	elif kind == "glow":
		q.size = Vector2.ONE * float(opts.get("size", 0.18))
	else:
		q.size = opts.get("quad", Vector2(0.06, 0.5))
	q.material = _shared_part_mat(kind)
	p.draw_pass_1 = q
	add_child(p)
	p.global_position = at
	p.speed_scale = speed
	p.emitting = true
	free_after(p, p.lifetime + 0.3)
	return p


## Resamples a polyline of Vector3 to roughly even steps so ribbons bend smoothly.
static func resample(pts: Array, step := 0.07) -> PackedVector3Array:
	var out := PackedVector3Array()
	if pts.is_empty():
		return out
	out.append(pts[0])
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var n := maxi(1, int(a.distance_to(b) / step))
		for k in range(1, n + 1):
			out.append(a.lerp(b, float(k) / n))
	return out


## A flat ribbon along `pts` facing the camera. UV.x runs across it (0..1), UV.y along it (0..1 by arc length);
## COLOR.rg carries the across direction (0..1 encoded) for the shader's whip wave. width_fn(u) = half width.
func ribbon(pts: PackedVector3Array, width_fn: Callable, mat: Material) -> MeshInstance3D:
	var n := pts.size()
	var cum := PackedFloat32Array([0.0])
	for i in range(1, n):
		cum.append(cum[i - 1] + pts[i].distance_to(pts[i - 1]))
	var total := maxf(0.001, cum[n - 1])
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in n:
		var u := cum[i] / total
		var a: Vector3 = pts[maxi(i - 1, 0)]
		var b: Vector3 = pts[mini(i + 1, n - 1)]
		var t := b - a
		t.z = 0.0
		t = t.normalized()
		var nrm := Vector3(-t.y, t.x, 0.0)
		var w: float = width_fn.call(u)
		verts.append(pts[i] + nrm * w)
		verts.append(pts[i] - nrm * w)
		uvs.append(Vector2(0.0, u))
		uvs.append(Vector2(1.0, u))
		var c := Color(nrm.x * 0.5 + 0.5, nrm.y * 0.5 + 0.5, 0.0, 1.0)
		cols.append(c)
		cols.append(c)
		if i > 0:
			var k := (i - 1) * 2
			idx.append_array(PackedInt32Array([k, k + 2, k + 1, k + 1, k + 2, k + 3]))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.set_meta("len", total)
	add_child(mi)
	return mi


func ink_material(opts := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = INK
	m.set_shader_parameter("streak", T_STREAK)
	m.set_shader_parameter("erosion_tex", T_EROSION)
	for k in opts:
		m.set_shader_parameter(k, opts[k])
	return m
