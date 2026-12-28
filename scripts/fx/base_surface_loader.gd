extends RefCounted
## Isolated loader for the 6 front-base 3D surfaces (docs/GDD.md §3, 2026-12-22):
##   "nilo"    -> 01 Nilo espelhado
##   "lotus"   -> 02 Lótus e juncos
##   "basalto" -> 03 Areia basáltica
##   "terra_vermelha" -> 04 Terra Vermelha (revisao-04-06)
##   "cais"    -> 05 Cais de pedra
##   "obsidiana" -> 06 Obsidiana do Duat (revisao-04-06)
## Which one a run uses: Save.pick_run_base().

const IDS := ["nilo", "lotus", "basalto", "terra_vermelha", "cais", "obsidiana"]
const PERIOD := 4.0
## The art was built with its seam at y -11.50, the middle of the lowest playable row. The whole ground is laid lower, at the
## foot of that row like the desert sand, and squeezed towards its seam (0.65 high, 0.54 deep) so that 720x1280 still shows
## the ant lions, the three rows of slabs and the folds (creator, 2026-12-28, option B). Shaders work in the art's own space.
const SEAM := Vector3(0.0, -11.50, 0.78)        # in the art
const SEAM_Y := -11.89                           # in the world
const SQUEEZE := Vector3(1.0, 0.65, 0.54)
const DRIFT_Y := -11.55                          # spindrifts of the desert sand
const DRIFT_Z := 1.6
const EXTEND_ROW := 0.85   # depth of one extra row of extended()
const NOISE_TEX := "res://assets/art/well/bases/base_noise.png"   # 04 and 06 (tools/art/export_base_revisao.py)

const SHADERS := {
	"nilo": "res://scripts/fx/base_nilo.gdshader",
	"lotus": "res://scripts/fx/base_lotus.gdshader",
	"basalto": "res://scripts/fx/base_basalto.gdshader",
	"cais": "res://scripts/fx/base_cais.gdshader",
	"terra_vermelha": "res://scripts/fx/base_terra_vermelha.gdshader",
	"obsidiana": "res://scripts/fx/base_obsidiana.gdshader",
}
const EXTRA_SHADERS := {
	"lotus": "res://scripts/fx/base_lotus_greenery.gdshader",
	"cais": "res://scripts/fx/base_cais_stone.gdshader",
}


## 04: moving parts of the two pits, each with its own shader, found by mesh name.
const PART_SHADERS := {
	"formigas": "res://scripts/fx/base_terra_ant.gdshader",
	"grãos": "res://scripts/fx/base_terra_grain.gdshader",
}


static func is_valid(id: String) -> bool:
	return id in IDS


## Where the art of the bases stands in the world.
static func placement() -> Transform3D:
	return Transform3D(Basis.from_scale(SQUEEZE), Vector3(0.0, SEAM_Y, SEAM.z) - SEAM * SQUEEZE)


static func build(id: String) -> Dictionary:
	if not is_valid(id):
		return {}
	var glb_path := "res://assets/art/well/bases/%s.glb" % id
	var packed := load(glb_path) as PackedScene
	if packed == null:
		return {}
	var root := packed.instantiate() as Node3D
	root.name = "base_surface_%s" % id
	root.transform = placement()
	var surf_mat := ShaderMaterial.new()
	surf_mat.shader = load(SHADERS[id]) as Shader
	surf_mat.set_shader_parameter("use_manual_t", 1.0)
	surf_mat.set_shader_parameter("manual_t", 0.0)
	var mats: Array = [surf_mat]
	var extra_mat: ShaderMaterial = null
	if EXTRA_SHADERS.has(id):
		extra_mat = ShaderMaterial.new()
		extra_mat.shader = load(EXTRA_SHADERS[id]) as Shader
		extra_mat.set_shader_parameter("use_manual_t", 1.0)
		extra_mat.set_shader_parameter("manual_t", 0.0)
		mats.append(extra_mat)

	for mi in root.find_children("*", "MeshInstance3D", true, false):
		var nm := String(mi.name)
		# Match greenery ("lâminas") and slabs ("lajes") ONLY — never the water mesh "02 Lótus e juncos • superfície"!
		var is_extra := ("lâminas" in nm) or ("lajes" in nm)
		# Tag static side/slab meshes so _extend_sand never stretches slabs or greenery on tall screens.
		mi.set_meta("no_extend", is_extra)
		if id == "terra_vermelha" or id == "obsidiana":
			mi.set_meta("extend_rows", true)   # tall screens get more ground, see extended()
		for part in PART_SHADERS:
			if part in nm:
				var pm := ShaderMaterial.new()
				pm.shader = load(PART_SHADERS[part]) as Shader
				pm.set_shader_parameter("use_manual_t", 1.0)
				pm.set_shader_parameter("manual_t", 0.0)
				mats.append(pm)
				mi.set_meta("no_extend", true)
				mi.set_meta("part_mat", pm)
		mi.material_override = extra_mat if (is_extra and extra_mat != null) else mi.get_meta("part_mat", surf_mat)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF

	if id == "terra_vermelha" or id == "obsidiana":
		set_param(mats, "noise_tex", load(NOISE_TEX))

	# Attach lightweight secondary dynamic FX GLB authored in Blender MCP + checked by Motion Lens.
	var fx_items: Array = []
	var fx_path := "res://assets/art/well/bases/%s_fx.glb" % id
	if ResourceLoader.exists(fx_path):
		var fx_packed := load(fx_path) as PackedScene
		if fx_packed != null:
			var fx_root := fx_packed.instantiate() as Node3D
			fx_root.name = "base_fx_%s" % id
			root.add_child(fx_root)
			var fx_shader := load("res://scripts/fx/base_fx_soft.gdshader") as Shader
			for fmi in fx_root.find_children("*", "MeshInstance3D", true, false):
				fmi.set_meta("no_extend", true)
				fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				var fnm := String(fmi.name)
				var fm := ShaderMaterial.new()
				fm.shader = fx_shader
				fm.set_shader_parameter("tint", _fx_tint(id, fnm))
				fm.set_shader_parameter("alpha", _fx_base_alpha(id, fnm))
				fm.set_shader_parameter("feather_mode", _fx_feather(id, fnm))
				fmi.material_override = fm
				mats.append(fm)
				fx_items.append({"node": fmi, "mat": fm, "name": fnm, "base_pos": fmi.position, "id": id})
			update_fx(fx_items, 0.0)
	return {"node": root, "mats": mats, "primary": surf_mat, "fx": fx_items, "id": id}


static func _fx_tint(id: String, nm: String) -> Color:
	match id:
		"nilo":
			return Color("c4d5d9") if "mist" in nm else Color("fff0cc")
		"lotus":
			return Color("bce8ce") if "ring" in nm else Color("f5dbe0")
		"basalto":
			return Color("d6e3f3")
		"cais":
			return Color("e8f1eb")
		"terra_vermelha":
			return Color("f2b36b") if "puff" in nm else Color("ffb860")
		"obsidiana":
			if "mist" in nm:
				return Color("a88abb")
			return Color("6fd6c2") if int(nm.right(1)) % 2 == 0 else Color("f3c27c")
	return Color.WHITE


static func _fx_base_alpha(id: String, nm: String) -> float:
	match id:
		"nilo":
			return 0.24 if "mist" in nm else 0.78
		"lotus":
			return 0.56 if "ring" in nm else 0.94
		"basalto":
			return 0.36
		"cais":
			return 0.64
		"terra_vermelha":
			return 0.4
		"obsidiana":
			return 0.24 if "mist" in nm else 0.8
	return 0.6


static func _fx_feather(id: String, nm: String) -> float:
	match id:
		"nilo":
			return 1.0
		"basalto":
			return 2.0
		"cais":
			return 1.0
		"terra_vermelha":
			return 1.0 if "puff" in nm else 2.0
		"obsidiana":
			return 1.0 if "mist" in nm else 2.0
		"lotus":
			return 0.0
	return 0.0


# Where the six threads of 06 leave the folds.
const THREAD_X := [0.35, 1.55, 2.75, 3.80, 4.95, 6.05]
const THREAD_Z := [1.95, 2.45, 1.85, 2.30, 1.95, 2.40]


## Ground of 04 and 06 on tall screens: rows of the same mesh go on towards the camera. The shader draws relief and pigment
## in the space of the art, so nothing is stretched and the pits keep their place, with their ant lions.
static func extended(src: Mesh, z_need: float) -> Mesh:
	var arr := src.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var front := vs[0].z
	for v in vs:
		front = maxf(front, v.z)
	if z_need <= front:
		return src
	var edge: Array[float] = []
	for v in vs:
		if v.z > front - 0.001 and v.y > -11.95:
			edge.append(v.x)
	edge.sort()
	var xs := PackedFloat32Array()
	for x in edge:
		if xs.is_empty() or x > xs[-1] + 0.001:
			xs.append(x)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in vs.size():
		st.set_normal(ns[i])
		st.add_vertex(vs[i])
	for i in arr[Mesh.ARRAY_INDEX]:
		st.add_index(i)
	var n := xs.size()
	var rows := ceili((z_need - front) / EXTEND_ROW)
	for r in rows + 1:
		for x in xs:
			st.set_normal(Vector3.UP)
			st.add_vertex(Vector3(x, -11.7, front + (z_need - front) * r / rows))
	for r in rows:
		for c in n - 1:
			var a := vs.size() + r * n + c
			for k in [a, a + 1, a + n, a + 1, a + n + 1, a + n]:
				st.add_index(k)
	return st.commit()


static func _cais_water_y(xb: float, yb: float, t: float) -> float:
	var m := clampf((-yb - 0.98) / (1.66 - 0.98), 0.0, 1.0)
	var mask := m * m * (3.0 - 2.0 * m)
	var h := -0.196 + 0.106 * sin(t + 0.51 * xb + 0.7 * yb) + 0.02 * cos(xb * 3.0 - yb * 4.0 - t * 2.0)
	return -11.50 + clampf(h * mask, -0.50, 0.0)


## Updates the secondary dynamic FX transforms & alpha synchronously with base_surface_clock (4.0 s loop).
static func update_fx(fx_items: Array, sec: float) -> void:
	if fx_items.is_empty():
		return
	var t := fmod(sec, PERIOD) * (TAU / PERIOD)
	for it in fx_items:
		var node: Node3D = it.node
		if node == null or not is_instance_valid(node):
			continue
		var mat: ShaderMaterial = it.mat
		var nm: String = it.name
		var id: String = it.id
		if id == "nilo":
			if "foam" in nm:
				var side := -1.0 if nm.ends_with("L") else 1.0
				var ph := 0.0 if side < 0.0 else PI
				var w := 0.5 + 0.5 * sin(t + ph)
				var x0 := 3.0 + side * 3.16
				var yb := -1.02 - 0.16 * w
				var zb := minf(-11.48 + 0.055 * sin(t + ph), -11.345)
				node.position = Vector3(x0, zb, -yb)
				node.rotation = Vector3(0.0, 0.05 * sin(t + ph), 0.0)
				node.scale = Vector3(0.95 + 0.42 * w, 1.0, 0.90 + 0.35 * w)
				mat.set_shader_parameter("alpha", 0.36 + 0.48 * w)
				mat.set_shader_parameter("phase", t + ph)
			elif "mist" in nm:
				var idx := 1.0 if nm.ends_with("1") else 0.0
				var ph := idx * PI
				node.position = Vector3(2.0 + idx * 2.0 + 0.55 * sin(t + ph), -11.495, 1.42 + idx * 0.68)
				node.scale = Vector3(1.15 + 0.22 * sin(t + ph), 1.0, 1.35 + 0.25 * cos(t))
				mat.set_shader_parameter("alpha", 0.16 + 0.14 * (0.5 + 0.5 * sin(t + ph)))
				mat.set_shader_parameter("phase", t + ph)
		elif id == "lotus":
			var side := -1.0 if nm.ends_with("L") else 1.0
			var ph := 0.3 if side < 0.0 else 2.2
			var bx := 3.0 + side * 3.55
			var by := -1.92 if side < 0.0 else -1.68
			if "bloom" in nm:
				var br := 0.90 + 0.16 * sin(t + ph)
				node.position = Vector3(bx + 0.04 * sin(t + ph), minf(-11.43 + 0.03 * sin(t + ph), -11.335), -(by + 0.05 * cos(t + ph)))
				node.rotation = Vector3(0.05 * sin(t + ph), 0.18 * sin(t + ph), 0.05 * cos(t + ph))
				node.scale = Vector3(br, 0.85 + 0.25 * sin(t + ph), br)
			elif "ring" in nm:
				var u := fposmod((t + ph) / TAU, 1.0)
				var sc := 0.65 + 1.55 * u
				node.position = Vector3(bx, -11.502, -by)
				node.scale = Vector3(sc, 1.0, sc)
				mat.set_shader_parameter("alpha", 0.58 * (1.0 - u))
		elif id == "basalto":
			var idx := 1.0 if nm.ends_with("1") else 0.0
			var ph := idx * PI
			var u := 0.5 + 0.5 * sin(t + ph)
			node.position = Vector3(0.6 + 4.8 * u, -11.500, 1.75 + idx * 0.85)
			node.rotation = Vector3(0.0, -0.14, 0.0)
			node.scale = Vector3(0.88 + 0.28 * sin(t * 2.0 + ph), 1.0, 1.05)
			mat.set_shader_parameter("alpha", 0.44 * sin(PI * u))
			mat.set_shader_parameter("phase", t + ph)
		elif id == "cais":
			# Strictly tucked inside the horizontal water channels between sandstone slab rows (Z_g = 1.34, 2.02, 2.58)
			# so foam rides right on top of the rising water without slicing across slab tops.
			var spots := [
				Vector2(0.85, -1.34), Vector2(2.62, -1.34), Vector2(4.15, -1.34),
				Vector2(5.28, -2.02), Vector2(2.25, -2.02), Vector2(3.35, -2.58),
			]
			var idx_i := clampi(int(nm.right(1)), 0, spots.size() - 1)
			var sp: Vector2 = spots[idx_i]
			var ph := 0.51 * sp.x + 0.7 * sp.y
			var w := 0.5 + 0.5 * sin(t + ph)
			var wy := minf(_cais_water_y(sp.x, sp.y, t) + 0.012, -11.545)
			node.position = Vector3(sp.x, wy, -sp.y)
			node.scale = Vector3(0.68 + 0.30 * w, 1.0, 0.52 + 0.44 * w)
			mat.set_shader_parameter("alpha", 0.22 + 0.58 * w)
			mat.set_shader_parameter("phase", t + ph)
		elif id == "terra_vermelha":
			if "gust" in nm:
				# three gusts one after the other, always under the seam in front of the board
				var idx := int(nm.right(1))
				var u := fposmod(t / TAU + idx / 3.0, 1.0)
				node.position = Vector3(-1.4 + 8.8 * u, -11.60, 1.62 + 0.40 * idx)
				node.rotation = Vector3(0.0, -0.10 + 0.05 * idx, 0.0)
				node.scale = Vector3(0.75 + 0.75 * u, 1.0, 1.0)
				mat.set_shader_parameter("alpha", 0.52 * pow(sin(PI * u), 0.8))
				mat.set_shader_parameter("phase", t)
			else:
				# the strike blows a breath of dust out of its pit, right behind the grains
				var left := nm.ends_with("L")
				var age := fposmod(t / TAU * 120.0 - (29.0 if left else 87.0), 120.0) / 26.0
				node.visible = age < 1.0
				age = minf(age, 1.0)
				var sc := 0.45 + 0.85 * age
				node.position = Vector3(1.18 if left else 4.67, -11.93 + 0.05 * age, 1.95 if left else 2.09)
				node.scale = Vector3(1.5 * sc, minf(0.75 * sc, 0.76), sc)
				mat.set_shader_parameter("alpha", 0.72 * sin(PI * pow(age, 0.55)))
				mat.set_shader_parameter("phase", t * 2.0)
		elif id == "obsidiana":
			var idx := int(nm.right(1))
			if "mist" in nm:
				var ph := idx * 2.1
				node.position = Vector3(0.7 + 2.3 * idx + 0.75 * sin(t + ph), -11.535, 1.32 + 0.30 * idx + 0.10 * cos(t + ph))
				node.scale = Vector3(1.2 + 0.25 * sin(t + ph), 1.0, 1.1 + 0.3 * cos(t + ph))
				mat.set_shader_parameter("alpha", 0.26 + 0.16 * sin(t + ph))
				mat.set_shader_parameter("phase", t + ph)
			else:
				# threads let go of the folds, rise under the seam, curl and fade
				var u := fposmod(t / TAU + idx * 0.382, 1.0)
				node.position = Vector3(THREAD_X[idx] + 0.30 * u, -11.86 + 0.13 * u, THREAD_Z[idx] - 0.25 * u)
				node.rotation = Vector3(0.0, 0.5 * sin(TAU * u + idx) - 0.2, 0.0)
				node.scale = Vector3(0.55 + 0.75 * u, 0.44 + 0.28 * u, 0.8)
				mat.set_shader_parameter("alpha", 0.95 * pow(sin(PI * u), 0.7))
				mat.set_shader_parameter("phase", t)


static func set_param(mats: Array, key: String, value) -> void:
	for m in mats:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter(key, value)


## Per-base atmospheric particle presets (equivalent to desert spindrifts, creator 2026-12-22).
const PARTICLE_PRESETS := {
	"": {
		"day": Color(0.96, 0.80, 0.60), "night": Color(0.36, 0.26, 0.45),
		"dir": Vector3(0.86, 0.35, -0.51), "spread": 14.0,
		"vmin": 0.5, "vmax": 1.3, "grav": Vector3(0.0, -0.6, 0.0),
		"size": Vector2(0.06, 0.035), "lifetime": 1.8, "amount": 40,
	},
	"nilo": {
		"day": Color(0.79, 0.88, 0.91), "night": Color(0.38, 0.46, 0.62),
		"dir": Vector3(0.28, 0.55, -0.18), "spread": 22.0,
		"vmin": 0.35, "vmax": 0.9, "grav": Vector3(0.0, -0.18, 0.0),
		"size": Vector2(0.058, 0.058), "lifetime": 2.2, "amount": 40,
	},
	"lotus": {
		"day": Color(0.98, 0.86, 0.54), "night": Color(0.48, 0.62, 0.58),
		"dir": Vector3(0.18, 0.42, -0.12), "spread": 28.0,
		"vmin": 0.22, "vmax": 0.62, "grav": Vector3(0.0, -0.08, 0.0),
		"size": Vector2(0.052, 0.052), "lifetime": 2.6, "amount": 36,
	},
	"basalto": {
		"day": Color(0.84, 0.90, 0.96), "night": Color(0.44, 0.48, 0.64),
		"dir": Vector3(0.92, 0.24, -0.42), "spread": 12.0,
		"vmin": 0.6, "vmax": 1.45, "grav": Vector3(0.0, -0.42, 0.0),
		"size": Vector2(0.068, 0.032), "lifetime": 1.7, "amount": 42,
	},
	"cais": {
		"day": Color(0.74, 0.86, 0.86), "night": Color(0.36, 0.48, 0.58),
		"dir": Vector3(0.32, 0.48, -0.20), "spread": 20.0,
		"vmin": 0.3, "vmax": 0.82, "grav": Vector3(0.0, -0.26, 0.0),
		"size": Vector2(0.054, 0.044), "lifetime": 2.0, "amount": 38,
	},
	"terra_vermelha": {   # ochre and carmine dust in low, quick gusts
		"day": Color(0.93, 0.60, 0.34), "night": Color(0.42, 0.24, 0.36),
		"dir": Vector3(0.94, 0.30, -0.40), "spread": 16.0,
		"vmin": 0.6, "vmax": 1.6, "grav": Vector3(0.0, -0.62, 0.0),
		"size": Vector2(0.064, 0.034), "lifetime": 1.8, "amount": 44,
	},
	"obsidiana": {   # specks of mist that float up slowly; plum and few, so that they never read as stars
		"day": Color(0.56, 0.42, 0.66), "night": Color(0.40, 0.32, 0.56),
		"dir": Vector3(0.14, 0.52, -0.16), "spread": 34.0,
		"vmin": 0.16, "vmax": 0.5, "grav": Vector3(0.0, -0.05, 0.0),
		"size": Vector2(0.050, 0.034), "lifetime": 2.8, "amount": 24,
	},
}


static func apply_particles(spindrifts: Array, drift_mats: Array, id: String, dusk: float) -> void:
	var cfg: Dictionary = PARTICLE_PRESETS.get(id, PARTICLE_PRESETS[""])
	for sd in spindrifts:
		if not (sd is GPUParticles3D):
			continue
		var p := sd as GPUParticles3D
		var at := Vector3(p.position.x, DRIFT_Y, DRIFT_Z)
		p.position = placement() * at if is_valid(id) else at
		p.amount = int(cfg.amount)
		p.lifetime = float(cfg.lifetime)
		var pm := p.process_material as ParticleProcessMaterial
		if pm != null:
			pm.direction = cfg.dir
			pm.spread = float(cfg.spread)
			pm.initial_velocity_min = float(cfg.vmin)
			pm.initial_velocity_max = float(cfg.vmax)
			pm.gravity = cfg.grav
		var q := p.draw_pass_1 as QuadMesh
		if q != null:
			q.size = cfg.size
	for dm in drift_mats:
		if dm is StandardMaterial3D:
			var m := dm as StandardMaterial3D
			m.set_meta("day", cfg.day)
			m.set_meta("night", cfg.night)
			m.albedo_color = (cfg.day as Color).lerp(cfg.night as Color, dusk)
