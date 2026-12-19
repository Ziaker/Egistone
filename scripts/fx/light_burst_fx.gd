extends "res://scripts/fx/vfx_kit.gd"
## Light Burst (Ra, Item 16): the sun star (creator's choice, 2026-12-16, Blender design option A).
## A marked stone that is matched detonates its 4 diagonal neighbours. The star has three beats:
##   ANTICIPATION  a ring of 24 Aten ray ticks is pulled in toward the marked stone
##   IMPACT        a white-hot disc, a four-point flare, Ra's seal and four long diagonal rays (the X) strike at once;
##                 the diagonal stones break when the ray reaches them
##   DISSIPATION   the rays retract into their tips while the tick ring is flung outward and eaten away
## `mark(cells)` is the cast (the stones get their seal); `detonate(bursts)` returns the break plan.

const Z := 0.3
const ANTIC := 0.26
const TICKS := 24
const SPARK_GOLD := Color(1.0, 0.76, 0.3)
const SPARK_HOT := Color(1.0, 0.95, 0.8)

var game


## Creator, 2026-12-16: every layer of this effect is 30 % less opaque (less visual clutter).
const OPACITY := 0.7


func setup(g) -> void:
	game = g
	speed = 1.35


func setp(mi: GeometryInstance3D, k: StringName, v) -> void:
	super.setp(mi, k, v * OPACITY if k == &"intensity" else v)


func _cell(c: Vector2i) -> Vector3:
	return Vector3(c.x + 0.5, -(c.y + 0.5) + game.board.rise_offset / Board.CELL, Z)


## The cast: every marked stone gets Ra's seal and a ring of ticks that collapses onto it.
func mark(cells: Array) -> void:
	for c in cells:
		var p := _cell(c) + Vector3(0, 0, 0.95)
		var tk := _tick_ring(p)
		anim(0.45, func(k: float) -> void:
			tk.root.scale = Vector3.ONE * lerpf(1.7, 0.5, k)
			for t in tk.ticks:
				setp(t, "intensity", lerpf(0.0, 3.0, sin(k * PI)))
		, 0.0, Tween.EASE_IN_OUT, Tween.TRANS_SINE)
		free_after(tk.root, 0.55)
		_seal(p + Vector3(0, 0, 0.05), 1.7, 0.5)
	game._shake(0.1)


## Returns {cell: plan} for the diagonal stones of every burst: [{origin: Vector2i, cells: Array[Vector2i]}].
func detonate(bursts: Array) -> Dictionary:
	var plan := {}
	for b in bursts:
		var origin: Vector2i = b.origin
		for c in b.cells:
			var d := Vector2(c - origin).length()
			plan[c] = {"style": 0, "burst": 1.6, "delay": (ANTIC + 0.05 + 0.03 * d) / speed}
		_star(origin)
	game._sfx("sun_ding", 0.85, -3.0)
	return plan


# =====================================================================================================
# Pieces
# =====================================================================================================

## 24 thin Aten ray ticks around `at`, as children of a root that is scaled in and out. Returns {root, ticks}.
func _tick_ring(at: Vector3) -> Dictionary:
	var root := Node3D.new()
	add_child(root)
	root.position = at
	var ticks := []
	for i in TICKS:
		var a := float(i) / TICKS * TAU
		var dir := Vector3(cos(a), sin(a), 0.0)
		var far := 2.05 if i % 2 == 0 else 1.85
		var t := ribbon(PackedVector3Array([dir * 1.5, dir * far]), func(_u: float) -> float: return 0.07,
			material(T_STREAK, GOLD, {"mask_boost": 2.6, "across_pow": 0.8}))
		t.reparent(root, false)
		setp(t, "intensity", 0.0)
		ticks.append(t)
	return {"root": root, "ticks": ticks}


func _seal(at: Vector3, size: float, dur := 0.5) -> void:
	var s := quad(Vector2(size, size), material(T_CIRCLE, GOLD, {"bands": 4.0}), at)
	setp(s, "intensity", 2.2)
	var rot0 := randf() * TAU
	anim(dur, func(k: float) -> void:
		s.rotation.z = rot0 + k * 2.6
		s.scale = Vector3.ONE * lerpf(0.5, 1.15, k)
		setp(s, "intensity", lerpf(2.2, 0.0, k))
		setp(s, "erode", k * 0.8))
	free_after(s, dur + 0.05)


## One ray: a tapered ribbon from the centre to `dir * length`, wide at the base and pointed at the tip.
func _blade(p: Vector3, dir: Vector3, length: float, hw: float, grad: Array, k_int: float, opts := {}) -> MeshInstance3D:
	var o := {"uv_scale": Vector2(1.0, 1.0), "mask_boost": 2.6, "across_pow": 0.9, "bands": 5.0}
	o.merge(opts, true)
	var r := ribbon(PackedVector3Array([Vector3.ZERO, dir * length]),
		func(u: float) -> float: return hw * pow(1.0 - u, 0.85) * (0.35 + 0.65 * smoothstep(0.0, 0.15, u)),
		material(T_STREAK, grad, o))
	r.position = p
	setp(r, "intensity", k_int)
	setp(r, "clip_a", 0.0)
	setp(r, "clip_b", 0.0)
	return r


# =====================================================================================================
# The star
# =====================================================================================================

func _star(origin: Vector2i) -> void:
	var p := _cell(origin) + Vector3(0, 0, 0.95)

	# ANTICIPATION: the tick ring is pulled in toward the stone.
	var tk := _tick_ring(p)
	anim(ANTIC, func(k: float) -> void:
		tk.root.scale = Vector3.ONE * lerpf(1.5, 0.55, k)
		for t in tk.ticks:
			setp(t, "intensity", lerpf(0.0, 3.2, k))
	, 0.0, Tween.EASE_IN, Tween.TRANS_QUAD)

	later(ANTIC, func() -> void:
		_impact(p, tk))


func _impact(p: Vector3, tk: Dictionary) -> void:
	# the tick ring is flung outward and eaten away (big to small elements strike, small to big ones grow)
	anim(0.45, func(k: float) -> void:
		tk.root.scale = Vector3.ONE * lerpf(0.55, 2.4, k)
		for t in tk.ticks:
			setp(t, "intensity", lerpf(3.2, 0.0, k))
			setp(t, "erode", k * 0.8)
	)
	free_after(tk.root, 0.5)

	# the white-hot centre
	var hot := quad(Vector2(0.95, 0.95), material(T_DISC, CORE, {}), p + Vector3(0, 0, 0.08))
	var gold := quad(Vector2(1.5, 1.5), material(T_DISC, GOLD, {"bands": 4.0}), p + Vector3(0, 0, 0.04))
	anim(0.3, func(k: float) -> void:
		hot.scale = Vector3.ONE * lerpf(0.7, 1.2, k)
		gold.scale = Vector3.ONE * lerpf(0.5, 1.1, k)
		setp(hot, "intensity", lerpf(2.0, 0.0, k * k))
		setp(gold, "intensity", lerpf(1.7, 0.0, k))
		setp(gold, "erode", k * 0.8))
	free_after(hot, 0.4)
	free_after(gold, 0.4)

	# the four-point flare
	for r in [0.0, PI * 0.5]:
		var fl := quad(Vector2(4.8, 1.5), material(T_FLARE, GOLD, {}), p + Vector3(0, 0, 0.12))
		fl.rotation.z = r
		anim(0.32, func(k: float) -> void:
			fl.scale = Vector3(lerpf(0.5, 1.0, k), lerpf(1.0, 0.4, k), 1.0)
			setp(fl, "intensity", lerpf(2.4, 0.0, k)))
		free_after(fl, 0.38)

	# Ra's seal and the shockwave ring
	_seal(p + Vector3(0, 0, 0.1), 2.4, 0.5)
	var ring := quad(Vector2(4.0, 4.0), material(T_RING, CORE, {}), p + Vector3(0, 0, 0.02))
	anim(0.4, func(k: float) -> void:
		ring.scale = Vector3.ONE * lerpf(0.2, 1.1, k)
		setp(ring, "intensity", lerpf(2.4, 0.0, k))
		setp(ring, "erode", k * 0.8)
	, 0.0, Tween.EASE_OUT, Tween.TRANS_QUAD)
	free_after(ring, 0.45)

	# the diagonal rays were removed (creator, 2026-12-16: less visual clutter): only a few sparks leave along the X
	for k in 4:
		var a := PI * 0.25 + k * PI * 0.5
		var dir := Vector3(cos(a), sin(a), 0.0)
		for j in 3:
			var at := p + dir * randf_range(0.4, 1.4)
			game._spark(at, SPARK_GOLD if j % 2 == 0 else SPARK_HOT, (dir * randf_range(2.0, 4.0)) + Vector3(randf_range(-0.6, 0.6), randf_range(-0.6, 0.6), 0.3),
				randf_range(0.35, 0.6), 0.12)

	# the minor cardinal rays, short and gold
	for k in 4:
		var a := k * PI * 0.5
		var dir := Vector3(cos(a), sin(a), 0.0)
		var m := _blade(p, dir, 1.05, 0.16, GOLD, 2.0)
		anim(0.08, func(t: float) -> void:
			setp(m, "clip_b", t), 0.0, Tween.EASE_OUT, Tween.TRANS_QUAD)
		anim(0.26, func(t: float) -> void:
			setp(m, "clip_a", t * 0.96)
			setp(m, "intensity", 2.0 * (1.0 - t)), 0.1, Tween.EASE_IN, Tween.TRANS_QUAD)
		free_after(m, 0.5)

	game._shake(0.3)
	game._hitstop(0.04)
