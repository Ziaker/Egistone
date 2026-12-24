extends "res://scripts/fx/vfx_kit.gd"
class_name CoinFx
## Coin block payout in 3D (vfx_kit + vfx_master): the detonation (flare, eroding ring, gold sparkles) and one
## small bright streak per coin that flies straight to the coin counter under the score. No big loop.
## Three looks behind `--coin-fx=a|b|c` (default c, the creator's choice, 2026-12-19):
##   a  short comet brush stroke: curved short tail fading behind a pulsing head + a few glow sparkles
##   b  chisel tracer: a thin taut line drawn fast from the coin to the counter, then eaten away by erosion
##   c  travelling spark: a small twinkling glint on a random arc (each coin bows its own way) with a short
##      tail and a denser sparkle trail
## Core is white-hot gold, edges/tail dim through the dark->hot gradient so the streak never blows out to a
## flat white line. Each streak that reaches the counter calls `on_land(i)` (counter, clink, pop).
## Reduce motion keeps the payout but drops curves, flare, ring and bursts (short straight stroke).

const Cli = preload("res://scripts/util/cli.gd")
const STAGGER := 0.055
const Z_FX := 1.30                       # in front of the stone plane (Z_PIECE + 1.30 = 1.60): in front of the pillars
const LOOKS := ["a", "b", "c"]
## Warm gold for the streaks/sparkles: the kit's GOLD ends almost white and additive over the sunset sky
## washes it out; this ramp keeps the orange/gold body and only the hot core goes pale.
const GOLD_STREAK := [Color("6e2404"), Color("d96a0e"), Color("ffab24"), Color("ffe08c")]

var look := "c"
var game
var reduce := false
var ribbons: Array = []
var _rng := RandomNumberGenerator.new()
var _star_mat_gold: ShaderMaterial
var _star_mat_hot: ShaderMaterial


func _init() -> void:
	_rng.randomize()
	for a in Cli.user_args():
		if a.begins_with("--coin-fx="):
			var v := a.trim_prefix("--coin-fx=").to_lower()
			if v in LOOKS:
				look = v
	set_process(false)


func set_look(v: String) -> void:
	if v in LOOKS:
		look = v


## Coin block itself: a twinkling star glint on the struck gold (called by the game while the coin sits on the
## board / rises in the incoming row; `hot` while it is clearing). Additive 4-point star + one or two specks.
func coin_twinkle(at: Vector3, hot := false) -> void:
	if reduce:
		return
	if _star_mat_gold == null:
		_star_mat_gold = material(T_FLARE, GOLD_STREAK, {"billboard": true})
		_star_mat_hot = material(T_FLARE, CORE, {"billboard": true})
	var sz := _rng.randf_range(0.36, 0.56) * (1.28 if hot else 1.0)
	var q := quad(Vector2(sz, sz), _star_mat_hot if hot else _star_mat_gold, at)
	setp(q, "intensity", 0.0)
	var seed_a := _rng.randf() * TAU
	anim(0.36, func(k: float) -> void:
		if not is_instance_valid(q):
			return
		var rise := sin(k * PI)
		q.scale = Vector3.ONE * lerpf(0.32, 1.14, pow(k, 0.45))
		setp(q, "intensity", (3.6 if hot else 3.0) * rise * (0.82 + 0.18 * sin(k * 26.0 + seed_a)))
	, 0.0, Tween.EASE_OUT, Tween.TRANS_CUBIC)
	free_after(q, 0.40)
	if _rng.randf() < (0.85 if hot else 0.6):
		_twinkle(at + Vector3(_rng.randf_range(-0.1, 0.1), _rng.randf_range(-0.08, 0.12), 0.02),
			2 if hot else 1, 0.13 if hot else 0.10, 0.18)


func busy() -> bool:
	return not ribbons.is_empty()


func payout(from: Vector3, target: Callable, count: int, on_land: Callable) -> void:
	var to: Vector3 = target.call()
	var side0 := 1.0 if from.x < to.x else -1.0
	_detonate(from)
	for i in count:
		var frac := (float(i) / float(count - 1) - 0.5) if count > 1 else 0.0
		ribbons.append({
			"i": i, "t": -float(i) * STAGGER, "from": from, "target": target, "on_land": on_land,
			"landed": false, "launched": false, "mode": look, "node": null, "head": null,
			"dur": 0.0, "draw": 0.0, "retract": 0.22, "kind": look,
			"side": (1.0 if i % 2 == 0 else -1.0) * side0, "spread": frac,
			"path": PackedVector3Array(), "cum": PackedFloat32Array(), "total": 1.0,
			"tail": 1.0, "w_head": 0.08, "w_tail": 0.012, "head_size": 0.2,
			"emit": 0.0, "trail_interval": 0.08, "seed": _rng.randf() * TAU, "arrived": false,
		})
	set_process(true)


# =====================================================================================================
# Detonation (shared by every look)
# =====================================================================================================

func _detonate(at: Vector3) -> void:
	if reduce:
		return
	var fl := quad(Vector2(2.6, 1.1), material(T_FLARE, CORE, {"billboard": true}), at + Vector3(0, 0, 0.28))
	setp(fl, "intensity", 3.0)
	anim(0.30, func(k: float) -> void:
		if is_instance_valid(fl):
			fl.scale = Vector3(lerpf(1.35, 0.35, k), lerpf(1.0, 0.3, k), 1.0)
			setp(fl, "intensity", lerpf(3.0, 0.0, k * k)))
	free_after(fl, 0.34)
	var core := quad(Vector2(1.15, 1.15), material(T_FLARE, CORE, {"billboard": true}), at + Vector3(0, 0, 0.30))
	setp(core, "intensity", 2.6)
	anim(0.24, func(k: float) -> void:
		if is_instance_valid(core):
			core.scale = Vector3.ONE * lerpf(0.55, 1.55, k)
			setp(core, "intensity", 2.6 * (1.0 - k)))
	free_after(core, 0.28)
	var r := quad(Vector2(2.1, 2.1), material(T_RING, GOLD_STREAK, {}), at + Vector3(0, 0, 0.18))
	setp(r, "intensity", 2.3)
	anim(0.40, func(k: float) -> void:
		if is_instance_valid(r):
			r.scale = Vector3.ONE * lerpf(0.3, 1.0, k)
			setp(r, "intensity", lerpf(2.3, 0.0, k))
			setp(r, "erode", k * 0.85))
	free_after(r, 0.45)
	# gold sparkle burst: soft glows + velocity-stretched streaks + a few slow embers
	burst(at + Vector3(0, 0, 0.22), 28, {
		"kind": "glow", "grad": GOLD, "size": 0.20, "radius": 0.16, "v0": 1.0, "v1": 4.2,
		"life": 0.55, "gravity": Vector3(0, -2.2, 0), "damp": 2.4, "spread": 180.0, "s0": 0.7, "s1": 1.35})
	burst(at + Vector3(0, 0, 0.22), 18, {
		"kind": "spark", "grad": CORE, "quad": Vector2(0.055, 0.42), "radius": 0.10, "v0": 2.6, "v1": 6.2,
		"life": 0.42, "gravity": Vector3(0, -5.0, 0), "damp": 2.8, "spread": 180.0, "s0": 0.6, "s1": 1.2})
	burst(at + Vector3(0, 0, 0.22), 10, {
		"kind": "glow", "grad": GOLD, "size": 0.13, "radius": 0.15, "v0": 0.25, "v1": 1.3,
		"life": 0.70, "gravity": Vector3(0, 0.4, 0), "damp": 1.0, "spread": 180.0, "s0": 0.5, "s1": 1.0})


func _landing_pop(at: Vector3) -> void:
	if reduce:
		return
	var fl := quad(Vector2(0.9, 0.9), material(T_FLARE, CORE, {"billboard": true}), at + Vector3(0, 0, 0.10))
	setp(fl, "intensity", 2.8)
	anim(0.20, func(k: float) -> void:
		if is_instance_valid(fl):
			fl.scale = Vector3.ONE * lerpf(0.45, 1.4, k)
			setp(fl, "intensity", 2.8 * (1.0 - k)))
	free_after(fl, 0.24)
	burst(at + Vector3(0, 0, 0.10), 4, {
		"kind": "glow", "grad": CORE, "size": 0.16, "radius": 0.05, "v0": 0.6, "v1": 2.0,
		"life": 0.32, "gravity": Vector3(0, -0.6, 0), "damp": 2.0, "spread": 180.0, "s0": 0.6, "s1": 1.2})


func _twinkle(at: Vector3, n: int, size: float, rise: float) -> void:
	burst(at + Vector3(0, 0, 0.08), n, {
		"kind": "glow", "grad": GOLD_STREAK, "size": size, "radius": 0.05, "v0": 0.15, "v1": 0.9,
		"life": _rng.randf_range(0.32, 0.50), "gravity": Vector3(0, rise, 0), "damp": 1.6,
		"spread": 180.0, "s0": 0.7, "s1": 1.3})


# =====================================================================================================
# Streaks
# =====================================================================================================

func _sample_quad(a: Vector3, ctrl: Vector3, b: Vector3, n: int) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in n:
		var t := float(i) / float(n - 1)
		var u := 1.0 - t
		pts.append(a * u * u + ctrl * 2.0 * u * t + b * t * t)
	return pts


func _set_path(R: Dictionary, pts: PackedVector3Array) -> void:
	var cum := PackedFloat32Array([0.0])
	for j in range(1, pts.size()):
		cum.append(cum[j - 1] + pts[j].distance_to(pts[j - 1]))
	R.path = pts
	R.cum = cum
	R.total = maxf(0.001, cum[cum.size() - 1])


func _at_arc(R: Dictionary, s: float) -> Vector3:
	var pts: PackedVector3Array = R.path
	var cum: PackedFloat32Array = R.cum
	s = clampf(s, 0.0, R.total)
	var lo := 0
	var hi := cum.size() - 1
	while hi - lo > 1:
		var mid := (lo + hi) >> 1
		if cum[mid] <= s:
			lo = mid
		else:
			hi = mid
	var span := maxf(0.0001, cum[hi] - cum[lo])
	return pts[lo].lerp(pts[hi], (s - cum[lo]) / span)


## Builds a camera-facing ribbon mesh (same layout as vfx_kit.ribbon) from points tail -> head.
func _ribbon_mesh(pts: PackedVector3Array, widths: PackedFloat32Array) -> ArrayMesh:
	var n := pts.size()
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	for i in n:
		var u := float(i) / float(maxi(1, n - 1))
		var a: Vector3 = pts[maxi(i - 1, 0)]
		var b: Vector3 = pts[mini(i + 1, n - 1)]
		var t := b - a
		t.z = 0.0
		t = t.normalized() if t.length() > 0.00001 else Vector3.RIGHT
		var nrm := Vector3(-t.y, t.x, 0.0)
		var w: float = widths[i]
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
	return mesh


func _launch(R: Dictionary) -> void:
	R.launched = true
	var from: Vector3 = R.from
	var to: Vector3 = (R.target as Callable).call()
	var kind: String = "simple" if reduce else String(R.kind)
	R.mode = kind
	var side: float = R.side
	var spread: float = R.spread
	if kind == "simple":
		# Reduce motion: short straight stroke, no extras
		R.dur = 0.26
		_set_path(R, _sample_quad(from, from.lerp(to, 0.5), to, 20))
		var sm := material(T_STREAK, GOLD_STREAK, {"uv_scale": Vector2(1.0, 3.0), "pan": Vector2(0.0, -4.0),
			"across_pow": 1.3, "mask_boost": 2.0})
		var sline := ribbon(R.path, func(_u: float) -> float: return 0.04, sm)
		setp(sline, "clip_a", 0.0)
		setp(sline, "clip_b", 0.0)
		setp(sline, "intensity", 1.8)
		R.node = sline
		return
	if kind == "b":
		# Chisel tracer: thin taut line drawn fast, then retracted by erosion
		R.draw = 0.20
		R.dur = R.draw
		var ctrl := from.lerp(to, 0.5) + Vector3(0.0, 0.10 * side, 0.0)
		_set_path(R, _sample_quad(from, ctrl, to, 28))
		var bm := material(T_STREAK, GOLD_STREAK, {"uv_scale": Vector2(1.0, 3.6), "pan": Vector2(0.0, -5.0),
			"across_pow": 1.2, "mask_boost": 2.0})
		var line := ribbon(R.path, func(u: float) -> float: return lerpf(0.032, 0.062, sin(u * PI)), bm)
		setp(line, "clip_a", 0.0)
		setp(line, "clip_b", 0.0)
		setp(line, "intensity", 2.0)
		R.node = line
		var hq := quad(Vector2(0.26, 0.26), material(T_FLARE, CORE, {"billboard": true}), from)
		setp(hq, "intensity", 2.8)
		R.head = hq
		return
	if kind == "c":
		# Travelling spark: small twinkling glint, short tail, denser trail. Every coin gets its own random
		# arc (side bow + height + timing) so a payout of several coins fans out instead of tracing one line.
		R.dur = 0.55 + _rng.randf_range(0.0, 0.22)
		R.tail = 0.65 + _rng.randf_range(0.0, 0.20)
		R.w_head = 0.072
		R.w_tail = 0.012
		R.head_size = 0.40
		R.trail_interval = 0.065
		var dir := to - from
		var perp := Vector3(-dir.y, dir.x, 0.0)
		perp = perp.normalized() if perp.length() > 0.001 else Vector3.RIGHT
		var bend := _rng.randf_range(0.45, 1.55) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var bend2 := bend * _rng.randf_range(-0.8, -0.15) + spread * 1.5
		var cp1 := from + dir * _rng.randf_range(0.18, 0.34) + perp * (bend + spread * 1.1) + Vector3(0.0, _rng.randf_range(0.05, 0.45), 0.0)
		var cp2 := to - dir * _rng.randf_range(0.16, 0.34) + perp * bend2 + Vector3(0.0, -_rng.randf_range(0.15, 0.75), 0.0)
		_set_path(R, _sample_bezier(cp1, cp2, from, to))
	else:
		# Comet brush stroke: short curved tail behind a pulsing head
		R.dur = 0.46 + _rng.randf_range(-0.03, 0.04)
		R.tail = 1.12 + _rng.randf_range(-0.08, 0.14)
		R.w_head = 0.105
		R.w_tail = 0.014
		R.head_size = 0.24
		R.trail_interval = 0.095
		var ap1 := from + Vector3(side * (0.28 + 0.22 * absf(spread)) + spread * 0.55, 0.58, 0.0)
		var ap2 := to + Vector3(spread * 0.65 - side * 0.10, -0.48, 0.0)
		_set_path(R, _sample_bezier(ap1, ap2, from, to))
	var tmat := material(T_STREAK, GOLD_STREAK, {"uv_scale": Vector2(1.0, 2.2), "pan": Vector2(0.0, -3.2),
		"across_pow": 1.05, "mask_boost": 1.9})
	R.mat = tmat
	var mi := MeshInstance3D.new()
	mi.material_override = tmat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	setp(mi, "time_off", _rng.randf() * 8.0)
	setp(mi, "intensity", 1.9)
	R.node = mi
	var hq2 := quad(Vector2(R.head_size, R.head_size), material(T_FLARE, CORE, {"billboard": true}), from)
	setp(hq2, "intensity", 2.8)
	R.head = hq2
	R.emit = 0.0


func _sample_bezier(p1: Vector3, p2: Vector3, p0: Vector3, p3: Vector3) -> PackedVector3Array:
	var pts := PackedVector3Array()
	for i in 48:
		var t := float(i) / 47.0
		var u := 1.0 - t
		pts.append(p0 * u * u * u + p1 * 3.0 * u * u * t + p2 * 3.0 * u * t * t + p3 * t * t * t)
	return pts


func _process(delta: float) -> void:
	if game != null and game.paused:
		return
	var keep: Array = []
	for R in ribbons:
		R.t += delta
		if R.t < 0.0:
			keep.append(R)
			continue
		if not R.launched:
			_launch(R)
		var mode: String = R.mode
		if mode == "simple":
			if _update_simple(R):
				keep.append(R)
		elif mode == "b":
			if _update_tracer(R):
				keep.append(R)
		else:
			if _update_curve(R, delta):
				keep.append(R)
	ribbons = keep
	if ribbons.is_empty():
		set_process(false)


func _finish(R: Dictionary) -> void:
	if R.landed:
		return
	R.landed = true
	var to: Vector3 = _at_arc(R, R.total)
	(R.on_land as Callable).call(int(R.i))
	if String(R.mode) != "simple":
		_landing_pop(to)


func _update_simple(R: Dictionary) -> bool:
	var node: MeshInstance3D = R.node
	if R.landed:
		if is_instance_valid(node):
			node.queue_free()
		return false
	var k := clampf(float(R.t) / float(R.dur), 0.0, 1.0)
	if is_instance_valid(node):
		setp(node, "clip_b", k * 1.03)
	if k >= 1.0:
		_finish(R)
		return true
	return true


func _update_tracer(R: Dictionary) -> bool:
	if R.arrived:
		return false
	var node: MeshInstance3D = R.node
	var head: MeshInstance3D = R.head
	var k := clampf(R.t / R.draw, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - k, 2.2)
	if is_instance_valid(node):
		setp(node, "clip_b", e * 1.03)
	var hp := _at_arc(R, e * R.total)
	if is_instance_valid(head):
		head.position = hp
		var tw := 0.82 + 0.18 * sin(R.t * 46.0 + R.seed)
		head.scale = Vector3.ONE * tw
		setp(head, "intensity", 2.8 * tw)
	if k >= 1.0:
		R.arrived = true
		_finish(R)
		anim(0.22, func(q: float) -> void:
			if is_instance_valid(node):
				setp(node, "clip_a", q * 1.03)
				setp(node, "erode", q * 0.55)
				setp(node, "alpha", 1.0 - q)
			if is_instance_valid(head):
				setp(head, "intensity", 2.8 * (1.0 - q))
				head.scale = Vector3.ONE * (1.0 + 0.6 * q))
		free_after(node, 0.28)
		free_after(head, 0.28)
		return true
	return true


func _update_curve(R: Dictionary, delta: float) -> bool:
	if R.landed:
		return false
	var node: MeshInstance3D = R.node
	var head: MeshInstance3D = R.head
	var k := clampf(float(R.t) / float(R.dur), 0.0, 1.0)
	var e := k * k * (3.0 - 2.0 * k)
	var s_head: float = e * float(R.total)
	if is_instance_valid(node):
		var span: float = minf(float(R.tail), s_head)
		var s0: float = s_head - span
		if span < 0.04:
			node.visible = false
		else:
			node.visible = true
			var pts := PackedVector3Array()
			var widths := PackedFloat32Array()
			var n := 12
			for j in n:
				var f := float(j) / float(n - 1)
				pts.append(_at_arc(R, lerpf(s0, s_head, f)))
				var w: float = lerpf(float(R.w_tail), float(R.w_head), pow(f, 0.8)) * minf(1.0, span / 0.22)
				widths.append(w)
			node.mesh = _ribbon_mesh(pts, widths)
	if is_instance_valid(head):
		var hp := _at_arc(R, s_head)
		head.position = hp
		var pulse := 0.86 + 0.22 * sin(R.t * 34.0 + R.seed) + 0.08 * sin(R.t * 71.0)
		head.scale = Vector3.ONE * pulse
		setp(head, "intensity", 2.6 + 0.7 * pulse)
		R.emit -= delta
		if R.emit <= 0.0 and k < 0.95:
			R.emit = R.trail_interval
			if String(R.kind) == "c":
				_twinkle(hp, 4, 0.15, 0.0)
			else:
				_twinkle(hp, 2, 0.11, 0.3)
	if k >= 1.0:
		_finish(R)
		if is_instance_valid(node):
			node.queue_free()
		if is_instance_valid(head):
			head.queue_free()
		return true
	return true
