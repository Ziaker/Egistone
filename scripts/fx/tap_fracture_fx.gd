extends Node3D
## Option C ("Mosaico Radial") visual FX for stone, red mummy, blue fire mummy taps/breaks, and chisel impact feedback.
## Also provides Option C's escalating radial camera shake and blue-mummy curved 3D flame disintegration.
## Uses compact MultiMeshes (zero per-tap node allocation) so mobile performance stays flat.

const MAX_CHIPS := 180
const MAX_FLAMES := 56
const MAX_SLASHES := 16

const COL_ROCK := Color(0.46, 0.45, 0.43)
const COL_ROCK_DARK := Color(0.24, 0.24, 0.23)
const COL_MUMMY := Color(0.66, 0.24, 0.19)
const COL_MUMMY_CORE := Color(0.44, 0.20, 0.14)
const COL_BLUE_CORE := Color(0.48, 0.90, 1.0)
const COL_BLUE_MID := Color(0.12, 0.54, 1.0)
const COL_BLUE_OUT := Color(0.04, 0.20, 0.88)
const COL_CHISEL_GOLD := Color(1.0, 0.85, 0.36)
const COL_CHISEL_DARK := Color(0.18, 0.12, 0.22)

var game
var shake_offset := Vector3.ZERO

var _chip_mm: MultiMesh
var _flame_mm: MultiMesh
var _slash_mm: MultiMesh
var _chips: Array = []
var _flames: Array = []
var _slashes: Array = []
var _kicks := {}             # uid -> {t, dur, chisel}
var _tap_breaks := {}        # Vector2i -> kind ("rock" | "mummy" | "blue")
var _shakes: Array = []      # active Option C radial micro-rumble impulses
var _dropped := {}           # uid -> Dictionary of threshold -> true (avoid duplicate mid-tap falling chunks)
var _var_idx := 0
var _time := 0.0
var _rng := RandomNumberGenerator.new()


func setup(p_game) -> void:
	game = p_game
	_rng.randomize()

	# Solid matte faceted rock/mummy chips (non-additive)
	var chip_mesh := _make_chip_mesh()
	var chip_mat := StandardMaterial3D.new()
	chip_mat.albedo_color = Color.WHITE
	chip_mat.vertex_color_use_as_albedo = true
	chip_mat.roughness = 0.92
	chip_mat.shading_mode = BaseMaterial3D.SHADING_MODE_PER_PIXEL
	_chip_mm = MultiMesh.new()
	_chip_mm.transform_format = MultiMesh.TRANSFORM_3D
	_chip_mm.use_colors = true
	_chip_mm.mesh = chip_mesh
	_chip_mm.instance_count = MAX_CHIPS
	_chip_mm.visible_instance_count = 0
	var chip_mi := MultiMeshInstance3D.new()
	chip_mi.multimesh = _chip_mm
	chip_mi.material_override = chip_mat
	chip_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(chip_mi)

	# Sculpted curved 3D teardrop blue flames for blue-mummy final disintegration
	var flame_mesh := _make_flame_mesh()
	var flame_mat := StandardMaterial3D.new()
	flame_mat.albedo_color = Color.WHITE
	flame_mat.vertex_color_use_as_albedo = true
	flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	flame_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_flame_mm = MultiMesh.new()
	_flame_mm.transform_format = MultiMesh.TRANSFORM_3D
	_flame_mm.use_colors = true
	_flame_mm.mesh = flame_mesh
	_flame_mm.instance_count = MAX_FLAMES
	_flame_mm.visible_instance_count = 0
	var flame_mi := MultiMeshInstance3D.new()
	flame_mi.multimesh = _flame_mm
	flame_mi.material_override = flame_mat
	flame_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flame_mi)

	# Crisp crossed diamond blades for chisel impact feedback (gold flash + obsidian accent)
	var slash_mesh := _make_slash_mesh()
	var slash_mat := StandardMaterial3D.new()
	slash_mat.albedo_color = Color.WHITE
	slash_mat.vertex_color_use_as_albedo = true
	slash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	slash_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_slash_mm = MultiMesh.new()
	_slash_mm.transform_format = MultiMesh.TRANSFORM_3D
	_slash_mm.use_colors = true
	_slash_mm.mesh = slash_mesh
	_slash_mm.instance_count = MAX_SLASHES
	_slash_mm.visible_instance_count = 0
	var slash_mi := MultiMeshInstance3D.new()
	slash_mi.multimesh = _slash_mm
	slash_mi.material_override = slash_mat
	slash_mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(slash_mi)


func clear() -> void:
	_chips.clear()
	_flames.clear()
	_slashes.clear()
	_kicks.clear()
	_tap_breaks.clear()
	_shakes.clear()
	_dropped.clear()
	shake_offset = Vector3.ZERO
	if _chip_mm != null:
		_chip_mm.visible_instance_count = 0
	if _flame_mm != null:
		_flame_mm.visible_instance_count = 0
	if _slash_mm != null:
		_slash_mm.visible_instance_count = 0


func next_var() -> int:
	var v := _var_idx % 4
	_var_idx += 1
	return v


## Encoded kick value for `sand_wear` instance uniform: 0..1 for normal tap, 1.0 + (0..1) for chisel hit.
func kick_val(uid: int) -> float:
	var k = _kicks.get(uid)
	if k == null:
		return 0.0
	var u := clampf(float(k.t) / maxf(0.01, float(k.dur)), 0.0, 1.0)
	var v := (1.0 - u) * (1.0 - u)
	return (1.002 + v) if bool(k.chisel) else v


## Called from _on_rock_hit / _on_mummy_hit. Returns true if blue mummy flame break was registered.
func on_tap(uid: int, cell: Vector2i, at: Vector3, kind: String, hits: int, max_hits: int, broken: bool, chisel: bool) -> void:
	var frac := clampf(float(hits) / float(maxi(1, max_hits)), 0.0, 1.0)
	if uid >= 0:
		_kicks[uid] = {"t": 0.0, "dur": 0.18 if chisel else 0.13, "chisel": chisel}
	add_shake(frac, broken)

	if broken:
		_tap_breaks[cell] = kind
		if uid >= 0:
			_dropped.erase(uid)
		if kind == "blue":
			blue_mummy_burst(at)
		else:
			_spawn_chips(at, 14, kind, 1.25, false)
	else:
		_spawn_chips(at, 5 + int(frac * 3.0), kind, 0.78 + 0.25 * frac, false)
		# Mid-tap falling dropped chunk when crossing radial drop thresholds
		var thrs: Array = [0.45, 0.72] if kind == "rock" else [0.58, 0.78]
		if uid >= 0:
			if not _dropped.has(uid):
				_dropped[uid] = {}
			var prev_frac := clampf(float(hits - 1) / float(maxi(1, max_hits)), 0.0, 1.0)
			for thr in thrs:
				if frac >= thr - 0.005 and prev_frac < thr - 0.005 and not _dropped[uid].has(thr):
					_dropped[uid][thr] = true
					_spawn_drop_chunk(at, kind)
	if chisel:
		chisel_strike(at + Vector3(0, 0, 0.34), kind)


func consume_tap_break(cell: Vector2i, piece_key: String) -> String:
	if _tap_breaks.has(cell):
		var kind := String(_tap_breaks[cell])
		_tap_breaks.erase(cell)
		return kind
	return ""


## Chisel impact effect (identical for Mason's Chisel & Obsidian Chisel on stone, mummy, blue mummy, and seal).
func chisel_strike(at: Vector3, kind: String) -> void:
	var a0 := _rng.randf_range(0.45, 0.85)
	for i in 2:
		if _slashes.size() >= MAX_SLASHES:
			_slashes.pop_front()
		var ang := a0 + float(i) * (PI * 0.52)
		var is_gold := (i == 0)
		_slashes.append({
			"p": at + Vector3(0, 0, 0.04 * i),
			"ang": ang,
			"t": 0.0,
			"dur": 0.16 if is_gold else 0.12,
			"len": 0.86 if is_gold else 0.64,
			"w": 0.14 if is_gold else 0.10,
			"c": COL_CHISEL_GOLD if is_gold else COL_CHISEL_DARK,
		})
	# Fast gold chisel splinters
	for i in 5:
		if _chips.size() >= MAX_CHIPS:
			_chips.pop_front()
		var a := _rng.randf() * TAU
		var spd := _rng.randf_range(1.6, 2.8)
		_chips.append({
			"p": at + Vector3(cos(a) * 0.14, sin(a) * 0.14, 0.08),
			"v": Vector3(cos(a) * spd * 0.72, sin(a) * spd * 0.72 + 0.9, _rng.randf_range(0.4, 1.0)),
			"r": _rng.randf() * TAU,
			"w": _rng.randf_range(-11.0, 11.0),
			"t": 0.0,
			"dur": _rng.randf_range(0.22, 0.34),
			"s": _rng.randf_range(0.055, 0.090),
			"g": 11.0,
			"c": COL_CHISEL_GOLD if i % 2 == 0 else (COL_BLUE_CORE if kind == "blue" else Color(0.95, 0.90, 0.74)),
		})


## Blue mummy final break: 20 sculpted curved 3D blue flame tongues billowing upward + rising glowing embers.
func blue_mummy_burst(at: Vector3) -> void:
	for i in 20:
		if _flames.size() >= MAX_FLAMES:
			_flames.pop_front()
		var tier := 2 if i % 4 == 0 else (1 if i % 2 == 0 else 0)
		var col := COL_BLUE_CORE if tier == 2 else (COL_BLUE_MID if tier == 1 else COL_BLUE_OUT)
		_flames.append({
			"p": at + Vector3(_rng.randf_range(-0.30, 0.30), _rng.randf_range(-0.28, 0.10), _rng.randf_range(0.06, 0.34)),
			"vx": _rng.randf_range(-0.32, 0.32),
			"vy": _rng.randf_range(1.15, 2.25),
			"s": _rng.randf_range(0.65, 1.18) * (0.76 if tier == 2 else 1.0),
			"phase": _rng.randf() * TAU,
			"delay": _rng.randf_range(0.0, 0.14),
			"t": 0.0,
			"dur": _rng.randf_range(0.46, 0.84),
			"c": col,
		})
	for i in 16:
		if _chips.size() >= MAX_CHIPS:
			_chips.pop_front()
		var a := _rng.randf() * TAU
		var spd := _rng.randf_range(0.9, 2.1)
		_chips.append({
			"p": at + Vector3(_rng.randf_range(-0.24, 0.24), _rng.randf_range(-0.22, 0.18), 0.26),
			"v": Vector3(cos(a) * spd * 0.55, _rng.randf_range(1.4, 2.8), _rng.randf_range(0.2, 0.9)),
			"r": _rng.randf() * TAU,
			"w": _rng.randf_range(-8.0, 8.0),
			"t": 0.0,
			"dur": _rng.randf_range(0.42, 0.72),
			"s": _rng.randf_range(0.065, 0.13),
			"g": 2.2,   # embers float upward longer before slowing
			"c": COL_BLUE_CORE if i % 3 == 0 else COL_BLUE_MID,
		})


## Option C radial micro-rumble ("Leve": ~25%, non-stacking on rapid taps) + subtle 2-stage collapse jolt on break.
func add_shake(frac: float, broken: bool) -> void:
	var scale: float = Settings.shake_scale()
	if scale <= 0.001:
		return
	var amp := (0.012 + 0.018 * frac) * (1.75 if broken else 1.0) * scale
	var esc := 0.58 + 1.15 * pow(frac, 1.65)
	var new_peak := amp * esc
	if not _shakes.is_empty():
		var cur = _shakes[0]
		var cur_rem: float = float(cur.amp) * float(cur.esc) * exp(-float(cur.t) * 11.5)
		if bool(cur.broken) and not broken and cur_rem > new_peak:
			return
	_shakes.clear()
	_shakes.append({"t": 0.0, "dur": 0.34 if broken else 0.18, "amp": amp, "esc": esc,
		"ph": _rng.randf() * TAU, "broken": broken})


func update(delta: float) -> void:
	_time += delta
	# Decay per-piece impact kicks
	for uid in _kicks.keys():
		var k = _kicks[uid]
		k.t += delta
		if k.t >= k.dur:
			_kicks.erase(uid)

	# Compute Option C radial camera shake offset
	var sx := 0.0
	var sy := 0.0
	var si := _shakes.size() - 1
	while si >= 0:
		var sh = _shakes[si]
		sh.t += delta
		if sh.t >= sh.dur:
			_shakes.remove_at(si)
		else:
			var t: float = sh.t
			var e := exp(-t * 11.5)
			var a: float = sh.amp * sh.esc * 0.62 * e
			sx += sin(t * 78.0 + sh.ph) * a
			sy += cos(t * 72.0 + sh.ph * 1.3) * a
			if bool(sh.broken) and t >= 0.08:
				var t2 := t - 0.08
				sy -= sh.amp * 0.68 * exp(-t2 * 13.0) * cos(t2 * 40.0)
		si -= 1
	shake_offset = Vector3(sx, sy, 0.0)

	# Update solid chips
	var ci := _chips.size() - 1
	while ci >= 0:
		var c = _chips[ci]
		c.t += delta
		if c.t >= c.dur:
			_chips.remove_at(ci)
		else:
			c.v.y -= float(c.g) * delta
			c.p += c.v * delta
			c.r += float(c.w) * delta
		ci -= 1
	if _chip_mm != null:
		var n := mini(_chips.size(), MAX_CHIPS)
		for i in n:
			var c = _chips[i]
			var u := clampf(float(c.t) / float(c.dur), 0.0, 1.0)
			var sc := float(c.s) * (1.0 - maxf(0.0, u - 0.62) / 0.38)
			var basis := Basis.from_euler(Vector3(c.r, c.r * 0.72, c.r * 0.44)).scaled(Vector3.ONE * maxf(0.01, sc))
			_chip_mm.set_instance_transform(i, Transform3D(basis, c.p))
			_chip_mm.set_instance_color(i, c.c)
		_chip_mm.visible_instance_count = n

	# Update curved blue flame tongues
	var fi := _flames.size() - 1
	while fi >= 0:
		var f = _flames[fi]
		f.t += delta
		if f.t >= float(f.delay) + float(f.dur):
			_flames.remove_at(fi)
		fi -= 1
	if _flame_mm != null:
		var fn := 0
		for f in _flames:
			var lt := float(f.t) - float(f.delay)
			if lt < 0.0 or fn >= MAX_FLAMES:
				continue
			var u := clampf(lt / float(f.dur), 0.0, 1.0)
			var env := sin(minf(1.0, u / 0.22) * PI * 0.5) * pow(1.0 - maxf(0.0, u - 0.22) / 0.78, 0.9)
			var sway := sin(lt * 15.0 + float(f.phase)) * 0.08
			var pos: Vector3 = f.p + Vector3(float(f.vx) * lt + sway, float(f.vy) * lt * 0.62, 0.0)
			var sx_f := float(f.s) * env * (1.15 - 0.45 * u)
			var sy_f := float(f.s) * env * (1.15 + 0.85 * sin(u * PI))
			var basis := Basis.from_euler(Vector3(0.0, 0.0, sway * 2.4)).scaled(Vector3(maxf(0.01, sx_f), maxf(0.01, sy_f), maxf(0.01, sx_f)))
			_flame_mm.set_instance_transform(fn, Transform3D(basis, pos))
			_flame_mm.set_instance_color(fn, f.c)
			fn += 1
		_flame_mm.visible_instance_count = fn

	# Update chisel crossed impact slashes
	var sli := _slashes.size() - 1
	while sli >= 0:
		var sl = _slashes[sli]
		sl.t += delta
		if sl.t >= sl.dur:
			_slashes.remove_at(sli)
		sli -= 1
	if _slash_mm != null:
		var sn := mini(_slashes.size(), MAX_SLASHES)
		for i in sn:
			var sl = _slashes[i]
			var u := clampf(float(sl.t) / float(sl.dur), 0.0, 1.0)
			var len_s := float(sl.len) * (0.30 + 0.95 * sin(minf(1.0, u * 1.4) * PI * 0.5))
			var w_s := float(sl.w) * (1.0 - u * u)
			var basis := Basis.from_euler(Vector3(0.0, 0.0, float(sl.ang))).scaled(Vector3(maxf(0.01, len_s), maxf(0.01, w_s), 1.0))
			_slash_mm.set_instance_transform(i, Transform3D(basis, sl.p))
			_slash_mm.set_instance_color(i, sl.c)
		_slash_mm.visible_instance_count = sn


func _spawn_chips(at: Vector3, count: int, kind: String, power: float, upward: bool) -> void:
	for i in count:
		if _chips.size() >= MAX_CHIPS:
			_chips.pop_front()
		var a := _rng.randf() * TAU
		var spd := _rng.randf_range(0.85, 2.0) * power
		var col := COL_ROCK if i % 2 == 0 else COL_ROCK_DARK
		if kind == "mummy":
			col = COL_MUMMY if i % 2 == 0 else COL_MUMMY_CORE
		elif kind == "blue":
			col = COL_BLUE_CORE if i % 2 == 0 else COL_BLUE_MID
		_chips.append({
			"p": at + Vector3(_rng.randf_range(-0.22, 0.22), _rng.randf_range(-0.18, 0.20), 0.28),
			"v": Vector3(cos(a) * spd * 0.52, (sin(a) * 0.55 + (1.2 if upward else 0.72)) * spd, _rng.randf_range(0.3, 0.85)),
			"r": _rng.randf() * TAU,
			"w": _rng.randf_range(-10.0, 10.0),
			"t": 0.0,
			"dur": _rng.randf_range(0.36, 0.58),
			"s": _rng.randf_range(0.065, 0.135),
			"g": 12.2,
			"c": col,
		})


func _spawn_drop_chunk(at: Vector3, kind: String) -> void:
	if _chips.size() >= MAX_CHIPS:
		_chips.pop_front()
	var col := COL_ROCK_DARK if kind == "rock" else (COL_BLUE_MID if kind == "blue" else COL_MUMMY)
	_chips.append({
		"p": at + Vector3(_rng.randf_range(-0.10, 0.10), _rng.randf_range(-0.08, 0.14), 0.20),
		"v": Vector3(_rng.randf_range(-0.55, 0.55), 0.75, 0.75),
		"r": _rng.randf() * TAU,
		"w": _rng.randf_range(-7.5, 7.5),
		"t": 0.0,
		"dur": 0.62,
		"s": 0.24,
		"g": 13.5,
		"c": col,
	})


static func _make_chip_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bm := BoxMesh.new()
	bm.size = Vector3(1.0, 0.78, 0.62)
	st.create_from(bm, 0)
	return st.commit()


static func _make_flame_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 6
	var segs := 6
	for r in rings:
		var u0 := float(r) / float(rings)
		var u1 := float(r + 1) / float(rings)
		var w0 := maxf(0.02, pow(1.0 - u0, 0.75) * sin(minf(1.0, u0 * 1.12) * PI * 0.94 + 0.16))
		var w1 := maxf(0.01, pow(1.0 - u1, 0.75) * sin(minf(1.0, u1 * 1.12) * PI * 0.94 + 0.16))
		var b0 := 0.048 * sin(u0 * PI * 1.75)
		var b1 := 0.048 * sin(u1 * PI * 1.75)
		var y0 := u0 * 0.54
		var y1 := u1 * 0.54
		for s in segs:
			var a0 := float(s) / float(segs) * TAU
			var a1 := float(s + 1) / float(segs) * TAU
			var p00 := Vector3(b0 + cos(a0) * 0.125 * w0, y0, sin(a0) * 0.095 * w0)
			var p10 := Vector3(b0 + cos(a1) * 0.125 * w0, y0, sin(a1) * 0.095 * w0)
			var p01 := Vector3(b1 + cos(a0) * 0.125 * w1, y1, sin(a0) * 0.095 * w1)
			var p11 := Vector3(b1 + cos(a1) * 0.125 * w1, y1, sin(a1) * 0.095 * w1)
			st.add_vertex(p00)
			st.add_vertex(p10)
			st.add_vertex(p11)
			st.add_vertex(p00)
			st.add_vertex(p11)
			st.add_vertex(p01)
	return st.commit()


static func _make_slash_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var l := Vector3(-0.5, 0.0, 0.0)
	var r := Vector3(0.5, 0.0, 0.0)
	var t := Vector3(0.0, 0.5, 0.0)
	var b := Vector3(0.0, -0.5, 0.0)
	st.add_vertex(l)
	st.add_vertex(t)
	st.add_vertex(r)
	st.add_vertex(l)
	st.add_vertex(r)
	st.add_vertex(b)
	return st.commit()
