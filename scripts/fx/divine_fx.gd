extends "res://scripts/fx/vfx_kit.gd"
## Divine Light (Ra, Item 15): the divine dawn (creator's choice, 2026-12-09). While the spell is up, a true match
## is obliterated by a light detonation (creator chose F, 2026-12-16; no slanted rays):
##   IMPACT        the stone shrinks into a white point of light and pops into one thin ring
## `match(cells, gold)` returns the plan (cell -> {style, delay, ...}) that the board applies to the clear.

const Z := 0.3
const ANTIC := 0.24
const SPARK_GOLD := Color(1.0, 0.76, 0.3)
const SPARK_HOT := Color(1.0, 0.95, 0.8)

var game


func setup(g) -> void:
	game = g
	speed = 1.35


func _cell(c: Vector2i) -> Vector3:
	return Vector3(c.x + 0.5, -(c.y + 0.5) + game.board.rise_offset / Board.CELL, Z)


func _sparks_up(at: Vector3, n: int, v: float) -> void:
	for i in n:
		game._spark(at + Vector3(randf_range(-0.35, 0.35), randf_range(-0.35, 0.35), 0.3), SPARK_GOLD,
			Vector3(randf_range(-0.25, 0.25), randf_range(1.0, v), 0.2), randf_range(0.45, 0.8), 0.14)


func _ring(at: Vector3, size: float, grad: Array, dur := 0.35) -> void:
	var r := quad(Vector2(size, size), material(T_RING, grad, {}), at)
	anim(dur, func(k: float) -> void:
		r.scale = Vector3.ONE * lerpf(0.35, 1.0, k)
		setp(r, "intensity", lerpf(2.0, 0.0, k))
		setp(r, "erode", k * 0.8))
	free_after(r, dur + 0.05)


## Ra's seal flashes over the stone for an instant and spins away.
func _seal(at: Vector3, size := 1.5) -> void:
	var s := quad(Vector2(size, size), material(T_CIRCLE, GOLD, {"bands": 4.0}), at)
	setp(s, "intensity", 2.2)
	var rot0 := randf() * TAU
	anim(0.45, func(k: float) -> void:
		s.rotation.z = rot0 + k * 2.4
		s.scale = Vector3.ONE * lerpf(0.5, 1.15, k)
		setp(s, "intensity", lerpf(2.2, 0.0, k))
		setp(s, "erode", k * 0.8))
	free_after(s, 0.5)


## The cast itself: a ring of gold sweeps the whole board once, and the matchable stones answer in the shader.
func cast_pulse() -> void:
	_ring(Vector3(3.0, -6.0, Z + 0.9), 11.0, GOLD, 0.7)
	game._shake(0.12)


func match(cells: Array, gold: bool) -> Dictionary:
	var plan := {}
	if cells.is_empty():
		return plan
	_dawn(cells, gold, plan)
	game._sfx("sun_ding", 1.25, -4.0)
	return plan


# =====================================================================================================
# C: Divine dawn
# =====================================================================================================

func _dawn(cells: Array, gold: bool, plan: Dictionary) -> void:
	var sd: Vector3 = game.sun_dir_now
	var dir := Vector2(sd.x, sd.y).normalized()
	if dir.length() < 0.1:
		dir = Vector2(-0.6, 0.8)
	var ordered := cells.duplicate()
	ordered.sort_custom(func(a, b) -> bool: return a.x < b.x)
	for i in ordered.size():
		var c: Vector2i = ordered[i]
		var p := _cell(c)
		var d := i * 0.07
		# the stone implodes into a point of light (creator's choice F, 2026-12-16), then pops into one thin ring
		plan[c] = {"style": 0, "delay": (ANTIC + 0.16 + d) / speed, "light": true, "implode": true}
		later(ANTIC + d + 0.16 + 0.27, func() -> void:
			_implosion_pop(p + Vector3(0, 0, 1.0)))


## F: when the stone has shrunk to a point, it pops into one thin ring and nothing else.
func _implosion_pop(p: Vector3) -> void:
	var hot := quad(Vector2(0.5, 0.5), material(T_DISC, CORE, {}), p + Vector3(0, 0, 0.08))
	anim(0.16, func(k: float) -> void:
		hot.scale = Vector3.ONE * lerpf(1.0, 0.4, k)
		setp(hot, "intensity", lerpf(2.4, 0.0, k)))
	free_after(hot, 0.2)
	var ring := quad(Vector2(2.4, 2.4), material(T_RING, CORE, {}), p + Vector3(0, 0, 0.02))
	anim(0.42, func(k: float) -> void:
		ring.scale = Vector3.ONE * lerpf(0.2, 1.0, k)
		setp(ring, "intensity", lerpf(3.2, 0.0, k))
		setp(ring, "erode", k * 0.8), 0.0, Tween.EASE_OUT, Tween.TRANS_QUAD)
	free_after(ring, 0.47)
