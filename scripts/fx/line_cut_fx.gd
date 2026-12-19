extends "res://scripts/fx/vfx_kit.gd"
## Line cut (universal spell, Item 5): the whip of light (creator's choice, 2026-12-09). Same grammar as the
## Sun Beam (docs/art-references.md §11):
##   ANTICIPATION  a bead is drawn back along the drawn stroke, leaving a dim thread, and swells at its start
##   IMPACT        the bead is launched and a snaking whip of light cracks along the stroke in ~0.3 s; every stone
##                 bursts as it passes (ring + sparks), the whip ends in a flare and a ring
##   DISSIPATION   the tail catches the head, the whip loosens and is eaten away
## Stones are broken by the board: on_impact(plan) casts the spell, the plan says how/when each stone breaks.

const Z := 0.3
const FRONT := 0.85
const CHARGE := 0.32
const SWEEP := 0.30
const FADE := 0.45
const SPARK_GOLD := Color(1.0, 0.76, 0.3)
const SPARK_HOT := Color(1.0, 0.95, 0.8)
const WHIP := [Color("4a0c04"), Color("d8431c"), Color("ff9a3a"), Color("fff0c8")]

var game


func setup(g) -> void:
	game = g
	speed = 1.35   # creator, 2026-12-08: spell effects 1.35x faster


func _cell_pos(c: Vector2i) -> Vector3:
	return Vector3(c.x + 0.5, -(c.y + 0.5), Z)


## For every cell: where along the stroke it sits (u, 0..1) and the stroke's angle there.
func _info(paths: Array, cells: Array) -> Dictionary:
	var out := {}
	for c in cells:
		var p := _cell_pos(c)
		var best := 1e9
		var rec := {"u": 0.0, "ang": 0.0, "path": 0}
		for pi in paths.size():
			var path: PackedVector3Array = paths[pi]
			var total := 0.0
			for i in range(1, path.size()):
				total += path[i].distance_to(path[i - 1])
			var cum := 0.0
			for i in path.size():
				if i > 0:
					cum += path[i].distance_to(path[i - 1])
				var d := Vector2(path[i].x - p.x, path[i].y - p.y).length()
				if d < best:
					best = d
					var t := path[mini(i + 1, path.size() - 1)] - path[maxi(i - 1, 0)]
					rec = {"u": cum / maxf(total, 0.001), "ang": atan2(t.y, t.x), "path": pi}
		out[c] = rec
	return out


func play(strokes: Array, cells: Array, on_impact: Callable) -> void:
	var paths: Array = []
	for st in strokes:
		var pts: Array = []
		for v in st:
			pts.append(Vector3(v.x, v.y, Z + FRONT))
		paths.append(resample(pts))
	var info := _info(paths, cells)
	_whip(paths, cells, info, on_impact)


func _at(path: PackedVector3Array, u: float) -> Vector3:
	return path[clampi(int(u * float(path.size() - 1)), 0, path.size() - 1)]


func _sparks(at: Vector3, col: Color, n: int, v: float, life := 0.3, s := 0.14) -> void:
	for i in n:
		var a := randf() * TAU
		game._spark(at, col, Vector3(cos(a), sin(a), randf_range(0.1, 0.6)) * randf_range(0.4, 1.0) * v, life * randf_range(0.7, 1.2), s)


func _ring(at: Vector3, size: float, grad: Array, dur := 0.35) -> void:
	var r := quad(Vector2(size, size), material(T_RING, grad, {}), at)
	anim(dur, func(k: float) -> void:
		r.scale = Vector3.ONE * lerpf(0.35, 1.0, k)
		setp(r, "intensity", lerpf(2.2, 0.0, k))
		setp(r, "erode", k * 0.8))
	free_after(r, dur + 0.05)


# =====================================================================================================
# B: Whip of light
# =====================================================================================================

func _whip(paths: Array, cells: Array, info: Dictionary, on_impact: Callable) -> void:
	var thread_m := material(T_STREAK, EMBER, {"uv_scale": Vector2(1.0, 4.0), "pan": Vector2(0.0, -1.5), "mask_boost": 2.6, "across_pow": 1.3})
	var threads: Array = []
	var beads: Array = []
	for p in paths:
		var t := ribbon(p, func(_u: float) -> float: return 0.07, thread_m)
		setp(t, "intensity", 1.6)
		threads.append(t)
		var b := quad(Vector2(1.0, 1.0), material(T_SPARK, CORE, {"billboard": true}), p[p.size() - 1])
		setp(b, "intensity", 1.6)
		beads.append(b)
	game._sfx("swap", 0.5, -3.0)
	anim(CHARGE, func(k: float) -> void:
		for i in paths.size():
			var u := 1.0 - k
			if not is_instance_valid(beads[i]):
				continue
			beads[i].position = _at(paths[i], u)
			setp(threads[i], "clip_b", u)
			beads[i].scale = Vector3.ONE * lerpf(0.6, 1.5, k * k)
			setp(beads[i], "intensity", lerpf(1.2, 3.2, k))
			if randf() < 0.6:
				game._spark(beads[i].position, SPARK_GOLD, Vector3(randf_range(-1, 1), randf_range(-0.5, 1), 0.3), 0.3, 0.12)
	, 0.0, Tween.EASE_IN_OUT, Tween.TRANS_CUBIC)
	later(CHARGE + 0.06, func() -> void:
		_whip_crack(paths, cells, info, on_impact, threads, beads))


func _whip_crack(paths: Array, cells: Array, info: Dictionary, on_impact: Callable, threads: Array, beads: Array) -> void:
	var plan := {}
	for c in cells:
		var d: float = 0.03 + info[c].u * SWEEP
		plan[c] = {"style": 0, "delay": d / speed, "burst": 1.5}
		var at := _cell_pos(c) + Vector3(0, 0, FRONT + 0.15)
		later(d, func() -> void:
			_ring(at, 1.9, GOLD)
			_sparks(at, SPARK_HOT, 7, 3.5, 0.3, 0.13))
	on_impact.call(plan)
	game._shake(0.3)
	game._sfx("cutin", 1.4, -3.0)
	for t in threads:
		t.queue_free()
	var wm := material(T_STREAK, WHIP, {"uv_scale": Vector2(1.0, 3.0), "pan": Vector2(0.0, 3.5), "mask_boost": 2.6, "across_pow": 0.9, "bands": 6.0,
		"wave_amp": 0.22, "wave_freq": 11.0, "wave_speed": 16.0})
	var whips: Array = []
	for p in paths:
		var w := ribbon(p, func(_u: float) -> float: return 0.42, wm)
		setp(w, "intensity", 3.2)
		setp(w, "clip_b", 0.0)
		whips.append(w)
	anim(SWEEP, func(k: float) -> void:
		for i in paths.size():
			setp(whips[i], "clip_b", k)
			setp(whips[i], "clip_a", k - 0.55)
			setp(whips[i], "wave", lerpf(1.0, 0.5, k))
			if not is_instance_valid(beads[i]):
				continue
			beads[i].position = _at(paths[i], k)
			beads[i].scale = Vector3.ONE * 1.6
			setp(beads[i], "intensity", 3.2)
			_sparks(beads[i].position, SPARK_GOLD, 2, 2.5, 0.22, 0.12)
	, 0.0, Tween.EASE_IN, Tween.TRANS_LINEAR)
	later(SWEEP, func() -> void:
		# the crack at the end of the whip
		for i in paths.size():
			var end: Vector3 = paths[i][paths[i].size() - 1]
			var fl := quad(Vector2(3.0, 1.0), material(T_FLARE, CORE, {}), end + Vector3(0, 0, 0.1))
			anim(0.25, func(k: float) -> void:
				fl.scale = Vector3(lerpf(1.3, 0.4, k), lerpf(1.0, 0.3, k), 1.0)
				setp(fl, "intensity", lerpf(2.8, 0.0, k)))
			free_after(fl, 0.3)
			_ring(end, 2.6, GOLD, 0.4)
			_sparks(end, SPARK_HOT, 14, 5.0, 0.35, 0.14)
			free_after(beads[i], 0.1)       # its tween's last tick must not find it freed
		anim(FADE, func(k: float) -> void:
			for i in paths.size():
				setp(whips[i], "clip_a", lerpf(0.45, 1.0, k * k))
				setp(whips[i], "wave", lerpf(0.5, 2.0, k))
				setp(whips[i], "erode", k * 0.6)
				setp(whips[i], "intensity", 3.2 * (1.0 - k)))
		for w in whips:
			free_after(w, FADE + 0.05))
