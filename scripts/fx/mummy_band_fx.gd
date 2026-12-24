extends Node3D
## Red mummy bandage-throw VFX (rebuilt from scratch, 2026-12-16). Plays during the last
## Board.MUMMY_THROW (0.45 s) before a red mummy's automatic orthogonal swap:
##
##   p 0.00-0.30  the wide main band peels off the mummy's wraps and unrolls along a bowed lash
##   p 0.10-0.38  the narrower second band follows on the opposite bow
##   p 0.30-0.52  each band slaps the locked neighbour block and sweeps across its face into a
##                crossed wrap (overshoot + settle); the block takes the hit (game_3d pose reaction)
##   p 0.52-1.00  the bound block trembles while both wraps cinch; when the swap fires the wraps
##                burst into small matte cloth scraps (game_3d calls release_at on mummy_moved)
##
## Everything is painted cloth, opaque and matte, matching the baked crimson mummy tile:
## mummy_cloth.gdshader + assets/art/vfx/mummy_cloth_strip.png, ink contour via vertex edge mask.
## No additive glow, no orange, no lit sprites. The mesh is rebuilt per frame from the board state
## (stateless throws), so probes, pause and resets stay deterministic.

const CLOTH_SHADER = preload("res://assets/shaders/fx/mummy_cloth.gdshader")
const CLOTH_TEX = preload("res://assets/art/vfx/mummy_cloth_strip.png")

const PIECE_SCALE := 0.9
const FACE_HALF := 0.45

# beats inside the 0.45 s throw (p 0..1)
const P_LAND_A := 0.30      # main band hits the target face
const P_LAND_B := 0.38      # second band hits
const P_WRAP_A := 0.44      # main band settles into its wrap
const P_WRAP_B := 0.52      # second band settles into its wrap

# flat bands are painted in the tile-face plane and lifted toward the lens around the camera axis so
# they stay glued to the tile faces in screen space (no parallax slide at the board edges)
const CAM_X := 3.0
const CAM_Y := -1.6
const CAM_Z := 30.4
const REF_Z := 0.512
const Z_WRAP_B := 0.596
const Z_WRAP_A := 0.612
const Z_FLY_B := 0.626
const Z_FLY_A := 0.632
const Z_TATTER := 0.652
const V_REPEAT := 1.0 / 0.62

# Band specs (world units; tile face half-size = 0.45):
#   w width, arc bow of the flight, root/land = face coords along (a) the throw and across (b) it,
#   a0 -> a1 wrap angle sweep relative to the throw direction (deg), len final wrap length,
#   v texture offset, pf/pl/pw flight start / land / wrap-settled p, zf/zw heights, side bow sign.
const BAND_A := {
	"w": 0.36, "arc": 0.24, "root": Vector2(0.30, 0.11), "land": Vector2(-0.05, 0.05),
	"a0": -8.0, "a1": 38.0, "len": 0.96, "v": 0.23, "pf": 0.02, "pl": P_LAND_A, "pw": P_WRAP_A,
	"zf": Z_FLY_A, "zw": Z_WRAP_A, "side": 1.0, "bow_seed": 0.0,
}
const BAND_B := {
	"w": 0.25, "arc": 0.19, "root": Vector2(0.30, -0.13), "land": Vector2(-0.05, -0.06),
	"a0": 12.0, "a1": -58.0, "len": 0.90, "v": 0.61, "pf": 0.10, "pl": P_LAND_B, "pw": P_WRAP_B,
	"zf": Z_FLY_B, "zw": Z_WRAP_B, "side": -1.0, "bow_seed": 1.7,
}


class Buf extends RefCounted:
	var v := PackedVector3Array()
	var uv := PackedVector2Array()
	var c := PackedColorArray()
	var idx := PackedInt32Array()
	var blue := 0.0   # COLOR.b of the strips being added: 1 = the blue linen of a mummy on fire


var _mi: MeshInstance3D
var _mesh: ArrayMesh
var _mat: ShaderMaterial
var _items: Array = []
var _prev_p := {}
var _tatters: Array = []
var _t := 0.0
var frozen := false
var _buf := Buf.new()


func _ready() -> void:
	_ensure()


func _ensure() -> void:
	if _mi != null and is_instance_valid(_mi):
		return
	_mat = ShaderMaterial.new()
	_mat.shader = CLOTH_SHADER
	_mat.set_shader_parameter("cloth_tex", CLOTH_TEX)
	_mesh = ArrayMesh.new()
	_mi = MeshInstance3D.new()
	_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_mi.material_override = _mat
	add_child(_mi)


func clear() -> void:
	_items.clear()
	_prev_p.clear()
	_tatters.clear()
	if _mi != null and is_instance_valid(_mi):
		_mi.mesh = null


func set_throws(items: Array) -> void:
	_ensure()
	_items = items
	# impact puffs as each band lands (edge-detected per throw key; state-free for the caller)
	var alive := {}
	for th in items:
		var key = th.key
		alive[key] = true
		var p: float = th.p
		var lp: float = _prev_p.get(key, -1.0)
		if lp >= 0.0 and p > lp and p - lp < 0.20:
			if lp < P_LAND_A and p >= P_LAND_A:
				_puff(th, 0, 5)
			if lp < P_LAND_B and p >= P_LAND_B:
				_puff(th, 1, 4)
		_prev_p[key] = p
	for key in _prev_p.keys():
		if not alive.has(key):
			_prev_p.erase(key)
	_rebuild()


## Called by game_3d when the automatic swap fires: the wraps snap and their scraps fly off.
func release_at(from_xy: Vector2, to_xy: Vector2, blue := false) -> void:
	_ensure()
	var rng := RandomNumberGenerator.new()
	rng.seed = int(from_xy.x * 7919.0 + from_xy.y * 104729.0 + to_xy.x * 15485863.0) + 31
	for i in 7:
		var at := to_xy if i < 5 else from_xy
		var off := Vector2(rng.randf_range(-0.24, 0.24), rng.randf_range(-0.24, 0.24))
		var dir := (to_xy - from_xy).normalized()
		var spill := dir * rng.randf_range(-0.2, 1.1) if i < 5 else -dir * rng.randf_range(0.2, 0.9)
		var vel := off.normalized() * rng.randf_range(0.7, 1.6) + spill + Vector2(0.0, rng.randf_range(0.15, 0.55))
		_spawn(at + off, vel, rng.randf_range(0.15, 0.24), rng.randf_range(0.055, 0.085),
			rng.randf_range(0.24, 0.36), rng, blue)
	_rebuild()


func _process(delta: float) -> void:
	if frozen:
		return
	_t += delta
	if _tatters.is_empty():
		return
	var changed := false
	for i in range(_tatters.size() - 1, -1, -1):
		var s: Dictionary = _tatters[i]
		s.age = float(s.age) + delta
		changed = true
		if float(s.age) >= float(s.life):
			_tatters.remove_at(i)
			continue
		var vel: Vector2 = s.vel
		vel.y -= 2.4 * delta          # falls back toward the board
		vel *= 1.0 - 1.5 * delta      # cloth drag
		s.vel = vel
		s.pos = (s.pos as Vector2) + vel * delta
		s.ang = float(s.ang) + float(s.spin) * delta
	if changed:
		_rebuild()


# =====================================================================================================
# Plane <-> world helpers
# =====================================================================================================

func _lift(x: float, y: float, z: float) -> Vector3:
	var f := (CAM_Z - z) / (CAM_Z - REF_Z)
	return Vector3(CAM_X + (x - CAM_X) * f, CAM_Y + (y - CAM_Y) * f, z)


## Face coordinate (tile-face units at rest scale: half-size 0.45) -> board plane XY, following the
## tile's live pose (centre, offset, tilt and squash) so wraps ride the block they are glued to.
func _tile_pt(center: Vector2, off: Vector2, rz: float, sc: Vector2, face_pt: Vector2) -> Vector2:
	var kx := sc.x / PIECE_SCALE
	var ky := sc.y / PIECE_SCALE
	return center + off + Vector2(face_pt.x * kx, face_pt.y * ky).rotated(rz)


func _tile_k(sc: Vector2) -> float:
	return (sc.x + sc.y) * 0.5 / PIECE_SCALE


func _bezier(p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, t: float) -> Vector2:
	var u := 1.0 - t
	return u * u * u * p0 + 3.0 * u * u * t * p1 + 3.0 * u * t * t * p2 + t * t * t * p3


func _ease_out_back(t: float, s: float) -> float:
	var u := t - 1.0
	return 1.0 + (s + 1.0) * u * u * u + s * u * u


# =====================================================================================================
# Frame build
# =====================================================================================================

func _rebuild() -> void:
	if _mi == null or not is_instance_valid(_mi):
		return
	var b := _buf
	b.v.clear()
	b.uv.clear()
	b.c.clear()
	b.idx.clear()
	for th in _items:
		b.blue = 1.0 if bool(th.get("blue", false)) else 0.0
		_build_throw(b, th)
	for s in _tatters:
		b.blue = 1.0 if bool(s.get("blue", false)) else 0.0
		_emit_tatter(b, s)
	if b.v.is_empty():
		_mi.mesh = null
		return
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = b.v
	arr[Mesh.ARRAY_TEX_UV] = b.uv
	arr[Mesh.ARRAY_COLOR] = b.c
	arr[Mesh.ARRAY_INDEX] = b.idx
	if _mesh == null:
		_mesh = ArrayMesh.new()
	_mesh.clear_surfaces()
	_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	_mi.mesh = _mesh


func _build_throw(b: Buf, th: Dictionary) -> void:
	var from_c: Vector2 = th.from_c
	var to_c: Vector2 = th.to_c
	var d := to_c - from_c
	if d.length_squared() < 0.01:
		return
	var dir := d.normalized()
	var perp := Vector2(-dir.y, dir.x)
	var alpha := atan2(dir.y, dir.x)
	var p: float = clampf(th.p, 0.0, 1.0)
	# second band first (it lies behind), then the wide main band
	for spec in [BAND_B, BAND_A]:
		if p < float(spec.pl):
			_emit_flight(b, spec, th, dir, perp, p)
		else:
			_emit_wrap(b, spec, th, alpha, p)


# =====================================================================================================
# Flight: a bowed cloth band unrolling from the mummy's face to the locked neighbour
# =====================================================================================================

func _emit_flight(b: Buf, spec: Dictionary, th: Dictionary, dir: Vector2, perp: Vector2, p: float) -> void:
	var pf: float = spec.pf
	if p <= pf:
		return
	var pl: float = spec.pl
	var t := clampf((p - pf) / (pl - pf), 0.0, 1.0)
	var q := maxf(0.08, 1.0 - pow(1.0 - t, 2.0))
	var from_c: Vector2 = th.from_c
	var to_c: Vector2 = th.to_c
	var root_f: Vector2 = dir * (spec.root as Vector2).x + perp * (spec.root as Vector2).y
	var land_f: Vector2 = dir * (spec.land as Vector2).x + perp * (spec.land as Vector2).y
	var root_w := _tile_pt(from_c, th.from_off, th.from_rot, th.from_sc, root_f)
	var land_w := _tile_pt(to_c, th.to_off, th.to_rot, th.to_sc, land_f)
	var arc: float = float(spec.arc) * float(spec.side)
	var c1 := root_w.lerp(land_w, 0.34) + perp * arc
	var c2 := root_w.lerp(land_w, 0.72) + perp * arc * 0.95
	var ph: float = float(th.get("phase", 0.0))
	var w: float = spec.w
	var v_off: float = spec.v
	var flutter := sin(PI * q)
	var n := 14
	var pts := PackedVector2Array()
	var hws := PackedFloat32Array()
	var vvs := PackedFloat32Array()
	var tones := PackedFloat32Array()
	var acc := 0.0
	for i in n + 1:
		var r := float(i) / float(n)
		var s := q * r
		var c := _bezier(root_w, c1, c2, land_w, s)
		# cloth flutter: an S-wave rolling along the band, stronger at the flying head, gone at landing
		var wob := 0.045 * sin(r * 7.0 + ph * 5.0 - _t * 34.0) * sin(PI * r) * flutter
		var pt := c + perp * wob
		pts.append(pt)
		if i > 0:
			acc += pt.distance_to(pts[i - 1])
		# bunched where it leaves the mummy's wraps, full width once unrolled
		hws.append(0.5 * w * (0.58 + 0.42 * smoothstep(0.0, 0.24, s)))
		vvs.append(acc * V_REPEAT + v_off)
		tones.append(0.82 + 0.20 * smoothstep(0.0, 0.30, s) + 0.06 * sin(s * 9.0 + ph * 4.0))
	_add_strip(b, pts, hws, vvs, tones, spec.zf, 0.050)


# =====================================================================================================
# Wrap: the band lashes across the target face and settles into a crossed bind
# =====================================================================================================

func _emit_wrap(b: Buf, spec: Dictionary, th: Dictionary, alpha: float, p: float) -> void:
	var pl: float = spec.pl
	var pw: float = spec.pw
	var wt := clampf((p - pl) / (pw - pl), 0.0, 1.0)
	var over := _ease_out_back(wt, 1.05)
	var settle := smoothstep(pw, pw + 0.12, p)
	var cinch := smoothstep(0.56, 0.90, p)
	var ph: float = float(th.get("phase", 0.0))
	var ang := alpha + deg_to_rad(lerpf(float(spec.a0), float(spec.a1), over))
	ang += deg_to_rad(1.5) * sin(_t * 43.0 + ph * 6.0) * settle * (0.55 + 0.45 * cinch)
	var e_len := 1.0 - pow(1.0 - wt, 3.0)
	var length: float = lerpf(0.58, float(spec.len), e_len)
	length *= 1.0 - 0.035 * cinch + 0.008 * sin(_t * 41.0 + ph * 5.0) * settle
	var width: float = float(spec.w) * lerpf(0.86, 1.0, over) * (1.0 - 0.055 * cinch)
	var axis := Vector2(cos(ang), sin(ang))
	var nrm := Vector2(-axis.y, axis.x)
	var bow := 0.022 * sin(ph * 3.0 + float(spec.bow_seed)) * (1.0 - 0.4 * cinch)
	var to_c: Vector2 = th.to_c
	var to_off: Vector2 = th.to_off
	var to_rot: float = th.to_rot
	var to_sc: Vector2 = th.to_sc
	var ksc := _tile_k(to_sc)
	var v_off: float = spec.v
	var v_len: float = float(spec.len) * V_REPEAT
	var n := 10
	var pts := PackedVector2Array()
	var hws := PackedFloat32Array()
	var vvs := PackedFloat32Array()
	var tones := PackedFloat32Array()
	for i in n + 1:
		var r := float(i) / float(n)
		var face_pt := axis * ((r - 0.5) * length) + nrm * (bow * sin(PI * r))
		pts.append(_tile_pt(to_c, to_off, to_rot, to_sc, face_pt))
		hws.append(0.5 * width * ksc)
		vvs.append(r * v_len + v_off)
		tones.append(1.0 + 0.05 * sin(r * 5.2 + ph * 4.0) + 0.07 * cinch * (0.5 + 0.5 * sin(_t * 36.0 + ph * 5.5)))
	_add_strip(b, pts, hws, vvs, tones, spec.zw, 0.046)


# =====================================================================================================
# Cloth strip mesh builder: 4 columns across (ink contour | cloth | ink contour) + ink end caps
# =====================================================================================================

func _add_strip(b: Buf, pts: PackedVector2Array, hws: PackedFloat32Array, vvs: PackedFloat32Array,
		tones: PackedFloat32Array, z: float, cap_len: float) -> void:
	var n := pts.size()
	if n < 2:
		return
	# row descriptors: centre, normal, half-width, v, tone, ink-only end cap
	var rows := []
	var t0 := pts[1] - pts[0]
	t0 = t0.normalized() if t0.length_squared() > 1e-10 else Vector2.RIGHT
	rows.append({"c": pts[0] - t0 * cap_len, "n": Vector2(-t0.y, t0.x), "hw": hws[0] * 0.84,
		"v": vvs[0], "t": tones[0], "ink": true})
	for k in n:
		var a := pts[maxi(k - 1, 0)]
		var e := pts[mini(k + 1, n - 1)]
		var t := e - a
		t = t.normalized() if t.length_squared() > 1e-10 else Vector2.RIGHT
		rows.append({"c": pts[k], "n": Vector2(-t.y, t.x), "hw": hws[k], "v": vvs[k],
			"t": tones[k], "ink": false})
	var te := pts[n - 1] - pts[n - 2]
	te = te.normalized() if te.length_squared() > 1e-10 else Vector2.RIGHT
	rows.append({"c": pts[n - 1] + te * cap_len, "n": Vector2(-te.y, te.x), "hw": hws[n - 1] * 0.84,
		"v": vvs[n - 1], "t": tones[n - 1], "ink": true})

	var base := b.v.size()
	for ri in rows.size():
		var r: Dictionary = rows[ri]
		var c: Vector2 = r.c
		var nrm: Vector2 = r.n
		var hw: float = r.hw
		var ink_only: bool = r.ink
		var border: float = minf(0.050, maxf(0.012, hw * 0.38))
		var inner: float = maxf(0.0, hw - border)
		var offs := [-hw, -inner, inner, hw]
		var us := [0.0, 0.0, 1.0, 1.0]
		var edges := [0.0, 0.0, 0.0, 0.0] if ink_only else [0.0, 1.0, 1.0, 0.0]
		for j in 4:
			var p2: Vector2 = c + nrm * float(offs[j])
			b.v.append(_lift(p2.x, p2.y, z))
			b.uv.append(Vector2(float(us[j]), float(r.v)))
			b.c.append(Color(float(edges[j]), float(r.t), b.blue, 1.0))
		if ri > 0:
			var k0 := base + (ri - 1) * 4
			for j in 3:
				var a0 := k0 + j
				var a1 := a0 + 1
				var b0 := a0 + 4
				var b1 := a1 + 4
				b.idx.append_array(PackedInt32Array([a0, b0, a1, a1, b0, b1]))


# =====================================================================================================
# Cloth scraps (impact puffs and the release burst when the swap fires)
# =====================================================================================================

func _spawn(pos: Vector2, vel: Vector2, length: float, width: float, life: float,
		rng: RandomNumberGenerator, blue := false) -> void:
	_tatters.append({"blue": blue, "pos": pos, "vel": vel, "ang": rng.randf() * TAU,
		"spin": rng.randf_range(-11.0, 11.0), "len": length, "wid": width, "age": 0.0,
		"life": life, "z": Z_TATTER, "seed": rng.randf() * 10.0})


func _puff(th: Dictionary, band_i: int, count: int) -> void:
	var rng := RandomNumberGenerator.new()
	var key: Vector2i = th.key
	rng.seed = key.x * 7919 + key.y * 104729 + band_i * 977 + 17
	var to_c: Vector2 = th.to_c
	var to_off: Vector2 = th.to_off
	var dir := (to_c - (th.from_c as Vector2)).normalized()
	var perp := Vector2(-dir.y, dir.x)
	for i in count:
		var sgn := 1.0 if i % 2 == 0 else -1.0
		var along := rng.randf_range(-0.20, 0.20)
		var side := perp * sgn * rng.randf_range(0.66, 0.95) + dir * along \
			+ Vector2(rng.randf_range(-0.22, 0.22), rng.randf_range(-0.22, 0.22))
		var pos := to_c + to_off + dir * along * 0.9 + perp * sgn * 0.16
		_spawn(pos, side * rng.randf_range(1.1, 2.2) + dir * 0.25, rng.randf_range(0.13, 0.21),
			rng.randf_range(0.052, 0.082), rng.randf_range(0.20, 0.32), rng, bool(th.get("blue", false)))


func _emit_tatter(b: Buf, s: Dictionary) -> void:
	var age: float = s.age
	var life: float = s.life
	var k_left := 1.0 - smoothstep(0.70, 1.0, age / life)
	if k_left <= 0.03:
		return
	var pos: Vector2 = s.pos
	var ang: float = s.ang
	var axis := Vector2(cos(ang), sin(ang))
	var nrm := Vector2(-axis.y, axis.x)
	var length: float = float(s.len) * (0.55 + 0.45 * k_left)
	var hw: float = 0.5 * float(s.wid) * (0.45 + 0.55 * k_left)
	var seed_v: float = s.seed
	var flap := sin(age * 30.0 + seed_v * 5.0) * 0.045 * float(s.len)
	var n := 4
	var pts := PackedVector2Array()
	var hws := PackedFloat32Array()
	var vvs := PackedFloat32Array()
	var tones := PackedFloat32Array()
	for i in n + 1:
		var r := float(i) / float(n)
		pts.append(pos + axis * ((r - 0.5) * length) + nrm * (flap * sin(PI * r) + 0.03 * (r - 0.5) * length))
		hws.append(hw * (0.72 + 0.28 * sin(PI * r)))
		vvs.append(r * length * 1.7 + seed_v)
		tones.append(0.94 + 0.08 * sin(seed_v * 9.0 + r * 4.0))
	_add_strip(b, pts, hws, vvs, tones, s.z, 0.022)
