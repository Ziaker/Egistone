extends SceneTree
## Validates the 6 front-base 3D surfaces in Godot 4.7.2:
##   - exact exported vertex/triangle counts of the approved Blender files, frozen in EXPECTED
##   - all shaders load and compile with Shader.MODE_SPATIAL
##   - bounding box in Godot space (X in [-2, 8], Y in [-12.01, -11.33], Z in [-1.5, 6.5])
##   - junction seam, tall layout extension (only Z > 1.5; slabs and greenery stay rigid)
##   - placement: art lower and squeezed with its seam at SEAM_Y (row 11 shown to its foot), no MODEL_MATRIX, 720x1280 keeps the art front, spindrifts on the placement
##   - 04: two ant lions and 82 grains aligned with their pits; 04 and 06: extra rows on tall screens, nothing stretched
##   - secondary effects: seamless at frame 120, under the seam in front of the board
##   - buying, choosing, the draw among owned bases, saves of older versions
##   - game_3d integration: set_base_surface, pause freeze, gfx_ambient=false freeze, map switch visibility, Duat Flames depth

const BaseSurfaceLoader = preload("res://scripts/fx/base_surface_loader.gd")

const EXPECTED := {
	"nilo": [928, 1742],
	"lotus": [1240, 1994],
	"basalto": [928, 1742],
	"cais": [999, 1714],
	"terra_vermelha": [1284, 1916],
	"obsidiana": [1027, 1930],
}

var checks := 0
var fails := 0


func ok(cond: bool, msg: String) -> void:
	checks += 1
	if cond:
		print("OK: " + msg)
	else:
		fails += 1
		printerr("FAIL: " + msg)


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	var settings = root.get_node("Settings")

	# 1. The six ids, the same in the loader and in the save
	ok(BaseSurfaceLoader.IDS == ["nilo", "lotus", "basalto", "terra_vermelha", "cais", "obsidiana"], "6 ids registered")
	ok(["desert"] + BaseSurfaceLoader.IDS == root.get_node("Save").BASE_IDS, "the save sells every base of the loader")
	ok(not BaseSurfaceLoader.is_valid("04") and not BaseSurfaceLoader.is_valid("desert"), "unknown ids refused")
	_check_terra_parts()
	_check_fx_motion()
	_check_extended()
	_check_seam()

	# 2. Shaders compile cleanly as spatial
	for sh_p in [
		"res://scripts/fx/base_nilo.gdshader",
		"res://scripts/fx/base_lotus.gdshader",
		"res://scripts/fx/base_lotus_greenery.gdshader",
		"res://scripts/fx/base_basalto.gdshader",
		"res://scripts/fx/base_cais.gdshader",
		"res://scripts/fx/base_cais_stone.gdshader",
		"res://scripts/fx/base_terra_vermelha.gdshader",
		"res://scripts/fx/base_terra_ant.gdshader",
		"res://scripts/fx/base_terra_grain.gdshader",
		"res://scripts/fx/base_obsidiana.gdshader",
	]:
		var sh := load(sh_p) as Shader
		ok(sh != null and sh.get_mode() == Shader.MODE_SPATIAL, "spatial shader loaded: " + sh_p)

	# 3. Exported GLB geometry budgets & bounds
	for id in BaseSurfaceLoader.IDS:
		var built := BaseSurfaceLoader.build(id)
		ok(not built.is_empty(), "built base surface: " + id)
		var node: Node3D = built.node
		var v_tot := 0
		var t_tot := 0
		var min_v := Vector3(1e9, 1e9, 1e9)
		var max_v := Vector3(-1e9, -1e9, -1e9)
		var has_rigid_meta := false
		var fx_t_tot := 0
		for mi in node.find_children("*", "MeshInstance3D", true, false):
			var arr := (mi as MeshInstance3D).mesh.surface_get_arrays(0)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var is_fx_child := mi.get_parent() != null and String(mi.get_parent().name).begins_with("base_fx_")
			if is_fx_child:
				fx_t_tot += idx.size() / 3
			else:
				v_tot += vs.size()
				t_tot += idx.size() / 3
				for p in vs:
					min_v = Vector3(minf(min_v.x, p.x), minf(min_v.y, p.y), minf(min_v.z, p.z))
					max_v = Vector3(maxf(max_v.x, p.x), maxf(max_v.y, p.y), maxf(max_v.z, p.z))
			if bool(mi.get_meta("no_extend", false)):
				has_rigid_meta = true
		var exp_vt: Array = EXPECTED[id]
		ok(t_tot == exp_vt[1], "%s base triangles = %d (expected %d)" % [id, t_tot, exp_vt[1]])
		ok(fx_t_tot > 0, "%s dynamic FX attached (%d tris)" % [id, fx_t_tot])
		ok((t_tot + fx_t_tot) <= 3000, "%s base+FX total tris %d <= 3000" % [id, t_tot + fx_t_tot])
		ok(min_v.x >= -2.01 and max_v.x <= 8.01, "%s X bounds [%.2f, %.2f] in [-2, 8]" % [id, min_v.x, max_v.x])
		ok(min_v.y >= -12.02 and max_v.y <= -11.33, "%s Godot Y (Blender Z) [%.3f, %.3f] <= -11.33" % [id, min_v.y, max_v.y])
		ok(min_v.z >= -1.51 and max_v.z <= 6.51, "%s Godot Z (-Blender Y) [%.2f, %.2f] in [-1.5, 6.5]" % [id, min_v.z, max_v.z])
		if id == "lotus" or id == "cais":
			ok(has_rigid_meta, id + " marks greenery/slabs as no_extend")
		print("INFO: %s glTF-verts=%d tris=%d (blender-verts=%d) bounds=%s..%s" % [id, v_tot, t_tot, exp_vt[0], str(min_v), str(max_v)])
		node.free()

	# 4. In-game integration checks via game_3d.gd
	var save = root.get_node("Save")
	save.coins = 4999
	ok(save.has_base("desert"), "desert (sand_front.glb) is free original base")
	ok(save.base_mode == "all_random", "initial mode is all_random")
	ok(not save.buy_base("nilo", 5000), "cannot buy base with 4,999 coins")
	save.coins = 12000
	ok(save.buy_base("nilo", 5000), "buy nilo for 5,000 coins")
	ok(save.coins == 7000, "exact 5,000 deducted (left %d)" % save.coins)
	ok(save.has_base("nilo"), "nilo unlocked")
	save.set_fixed_base("nilo")
	ok(save.pick_run_base() == "nilo", "fixed mode returns nilo")
	save.set_base_mode("enabled_random")
	var rng := RandomNumberGenerator.new()
	rng.seed = 42
	var seen_en := {}
	for _i in 40:
		seen_en[save.pick_run_base(rng)] = true
	ok(seen_en.has("desert") and seen_en.has("nilo") and seen_en.size() == 2, "enabled_random picks only enabled unlocked bases")
	save.set_base_mode("all_random")
	var seen_all := {}
	for _i in 80:
		seen_all[save.pick_run_base(rng)] = true
	ok(seen_all.has("desert") and seen_all.has("nilo") and seen_all.size() == 2, "all_random draws only among owned bases (got %s)" % str(seen_all.keys()))
	_check_shop(save, rng)
	save.load_data()
	ok(save.has_base("nilo") and save.base_mode == "all_random", "base unlock and mode persisted")

	# Verify Altar screen builds cleanly with the new Bases 3D section
	var menu_scr = load("res://scripts/menu.gd").new()
	root.add_child(menu_scr)
	var altar_node = menu_scr._build("altar")
	ok(altar_node != null, "Altar builds cleanly with Bases 3D section")
	altar_node.free()
	menu_scr.free()

	# Daily / modifier event inherits chosen base surface too
	save.coins = 5000
	ok(save.buy_base("cais", 5000), "unlock cais for daily test")
	save.set_fixed_base("cais")
	var game_script = load("res://scripts/game_3d.gd")
	var gd = game_script.new()
	gd.daily = true
	root.add_child(gd)
	await process_frame
	await process_frame
	ok(gd.base_surface_id == "cais", "daily/modifier event applies chosen base (cais)")
	gd.queue_free()
	await process_frame

	save.set_fixed_base("desert")
	var g = game_script.new()
	root.add_child(g)
	await process_frame
	await process_frame
	ok(g.base_surface_id == "", "fixed desert uses default sand_front.glb")
	ok(g.flames != null and absf(g.flames.position.z - 0.70) < 0.01, "Duat Flames stay at Godot z=0.70 behind front seam z=0.78")

	for id in BaseSurfaceLoader.IDS:
		ok(g.set_base_surface(id), "game_3d.set_base_surface(%s)" % id)
		await process_frame
		ok(g.base_surface_id == id and g.sand_front_node != null, "%s attached as sand_front_node" % id)
		ok((g.sand_front_node as Node3D).visible == (g._map_style() == "deserto"), "%s visible matches map style" % id)
		# Verify ambient off freezes wind
		settings.set_value("gfx_ambient", false)
		var m0: ShaderMaterial = g.base_surface_mats[0]
		ok(float(m0.get_shader_parameter("wind")) == 0.0, "%s wind=0 when gfx_ambient=false" % id)
		var t_before: float = g.base_surface_clock
		g._process(0.5)
		ok(absf(g.base_surface_clock - t_before) < 0.0001, "%s clock frozen when gfx_ambient=false" % id)
		settings.set_value("gfx_ambient", true)
		ok(float(m0.get_shader_parameter("wind")) == 1.0, "%s wind=1 when gfx_ambient=true" % id)
		# Reduced motion stops the ground too
		settings.set_value("reduce_motion", "on")
		ok(float(m0.get_shader_parameter("wind")) == 0.0, "%s wind=0 with reduced motion" % id)
		t_before = g.base_surface_clock
		g._process(0.5)
		ok(absf(g.base_surface_clock - t_before) < 0.0001, "%s clock frozen with reduced motion" % id)
		settings.set_value("reduce_motion", "off")
		ok(float(m0.get_shader_parameter("wind")) == 1.0, "%s wind=1 without reduced motion" % id)
		# Verify pause freezes clock
		g.paused = true
		var t_p: float = g.base_surface_clock
		g._process(0.5)
		ok(absf(g.base_surface_clock - t_p) < 0.0001, "%s clock frozen while paused" % id)
		g.paused = false
		# Verify 720x1280 keeps the art at its original front and the spindrifts on the placement
		g._extend_sand(1280.0)
		var art_ok := true
		for mi in g.sand_front_node.find_children("*", "MeshInstance3D", true, false):
			if bool(mi.get_meta("no_extend", false)):
				continue
			var arr1280 := (mi as MeshInstance3D).mesh.surface_get_arrays(0)
			var vs1280: PackedVector3Array = arr1280[Mesh.ARRAY_VERTEX]
			for p in vs1280:
				if p.z > 6.51:
					art_ok = false
		ok(art_ok, "%s keeps its art on 720x1280" % id)
		var drift_y: float = (BaseSurfaceLoader.placement() * Vector3(0.0, BaseSurfaceLoader.DRIFT_Y, BaseSurfaceLoader.DRIFT_Z)).y
		var drift_ok: bool = g.spindrifts.size() > 0
		for sd in g.spindrifts:
			drift_ok = drift_ok and absf((sd as Node3D).position.y - drift_y) < 0.001
		ok(drift_ok, "%s spindrifts ride on the seam (y %.3f)" % [id, drift_y])
		# Verify tall screen extension leaves slabs/greenery untouched and stretches only z > 1.5
		g._extend_sand(1600.0)
		var stretched_ok := true
		var rigid_ok := true
		for mi in g.sand_front_node.find_children("*", "MeshInstance3D", true, false):
			var arr := (mi as MeshInstance3D).mesh.surface_get_arrays(0)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var max_z := -1e9
			for p in vs:
				max_z = maxf(max_z, p.z)
			if bool(mi.get_meta("no_extend", false)):
				if max_z > 6.51:
					rigid_ok = false
			else:
				if max_z <= 6.51:
					stretched_ok = false
		ok(stretched_ok, "%s surface extends beyond z=6.5 on 720x1600" % id)
		ok(rigid_ok, "%s slabs/greenery stay rigid on 720x1600" % id)

	# 5. Map switching hides base surface on non-desert maps
	settings.set_value("map_style", "nilo")
	await process_frame
	ok(not (g.sand_front_node as Node3D).visible, "base surface hidden when map_style != deserto")
	settings.set_value("map_style", "deserto")
	await process_frame
	ok((g.sand_front_node as Node3D).visible, "base surface visible again when map_style == deserto")

	# Restore default sand_front
	ok(g.set_base_surface(""), "restore default sand_front.glb")
	ok(g.base_surface_id == "", "default restored cleanly")
	var back_ok: bool = g.spindrifts.size() > 0
	for drift in g.spindrifts:
		var dp: Node3D = drift as Node3D
		back_ok = back_ok and absf(dp.position.y - BaseSurfaceLoader.DRIFT_Y) < 0.001 and absf(dp.position.z - BaseSurfaceLoader.DRIFT_Z) < 0.001
	ok(back_ok, "desert spindrifts back at DRIFT_Y and DRIFT_Z")

	g.queue_free()
	await process_frame
	await _check_run_uses_owned(game_script)
	print("RESULT: %d checks, %d fails" % [checks, fails])
	quit(1 if fails > 0 else 0)


func _meshes(node: Node) -> Dictionary:
	var out := {}
	for mi in node.find_children("*", "MeshInstance3D", true, false):
		out[String(mi.name)] = mi
	return out


## 04: the heads stand over their pits, the grains know their pit, land inside it and keep their data through the import.
func _check_terra_parts() -> void:
	var built := BaseSurfaceLoader.build("terra_vermelha")
	var node: Node3D = built.node
	var ants: MeshInstance3D = null
	var grains: MeshInstance3D = null
	for nm in _meshes(node):
		if "formigas" in nm:
			ants = _meshes(node)[nm]
		elif "gr\u00e3os" in nm:
			grains = _meshes(node)[nm]
	ok(ants != null and grains != null, "04 has ant lions and grains")
	if ants == null or grains == null:
		return
	ok(bool(ants.get_meta("no_extend")) and bool(grains.get_meta("no_extend")), "04 heads and grains are never stretched")
	ok(ants.material_override != built.primary and grains.material_override != built.primary, "04 heads and grains have their own shaders")
	for m in built.mats:
		if (m as ShaderMaterial).shader.resource_path.contains("base_terra"):
			ok(m.get_shader_parameter("noise_tex") is Texture2D, "noise texture set: " + m.shader.resource_path.get_file())
	var arr := ants.mesh.surface_get_arrays(0)
	var pits := [Vector3(1.18, 0.0, 1.95), Vector3(4.67, 0.0, 2.095)]
	var sum := [Vector3.ZERO, Vector3.ZERO]
	var n := [0, 0]
	var top := -99.0
	for i in arr[Mesh.ARRAY_VERTEX].size():
		var side := roundi(arr[Mesh.ARRAY_TEX_UV][i].y)
		sum[side] += arr[Mesh.ARRAY_VERTEX][i]
		n[side] += 1
		top = maxf(top, arr[Mesh.ARRAY_VERTEX][i].y)
	for s in 2:
		var c: Vector3 = sum[s] / maxi(1, n[s])
		ok(n[s] > 0 and Vector2(c.x - pits[s].x, c.z - pits[s].z).length() < 0.2, "ant lion %d stands in its pit (%.2f, %.2f)" % [s, c.x, c.z])
	# raised pose + 0.179 + 0.025 of the armature
	ok(top > -11.75 and top + 0.204 <= -11.5 + 0.001, "the raised jaws stay under the seam (top %.3f)" % (top + 0.204))
	arr = grains.mesh.surface_get_arrays(0)
	var seen := {}
	var fine := true
	for i in arr[Mesh.ARRAY_VERTEX].size():
		var code := roundi(arr[Mesh.ARRAY_TEX_UV][i].x)
		seen[code / 9 * 9 + code % 3] = true
		var p: Vector3 = arr[Mesh.ARRAY_VERTEX][i] - (pits[1] if code % 18 >= 9 else pits[0])
		var w: float = arr[Mesh.ARRAY_TEX_UV][i].y
		var fly: Vector2 = arr[Mesh.ARRAY_TEX_UV2][i]
		fine = fine and absf(p.x) < 1.46 and p.z > -1.13 and p.z < 0.47 and w > 0.006 and w < 0.023
		fine = fine and fly.x >= -3.0 and fly.x <= 4.0 and fly.y >= 9.0 and fly.y <= 16.0
	ok(seen.size() == 41 * 2 * 3, "82 grains with three corners each (%d codes)" % seen.size())
	ok(fine, "grain flight data survives the import")
	node.free()


## Every secondary effect comes back to its start at frame 120, moves in between and keeps out of the board.
func _check_fx_motion() -> void:
	for id in ["terra_vermelha", "obsidiana"]:
		var built := BaseSurfaceLoader.build(id)
		root.add_child(built.node)
		var start := []
		var moved := {}
		var high := -99.0
		var jump := 0.0
		var last := {}
		for f in 121:
			BaseSurfaceLoader.update_fx(built.fx, f / 30.0)
			for it in built.fx:
				var mi: MeshInstance3D = it.node
				var a := float(it.mat.get_shader_parameter("alpha")) if mi.visible else 0.0
				var now := [mi.position, mi.scale, a]
				if f == 0:
					start.append(now)
				elif now[0].distance_to(start[built.fx.find(it)][0]) > 0.02:
					moved[it.name] = true
				if f == 120:
					ok(now[0].distance_to(start[built.fx.find(it)][0]) < 0.0001 and absf(a - start[built.fx.find(it)][2]) < 0.0001, "%s %s: frame 120 = frame 0" % [id, it.name])
				# a jump of place is only allowed while the effect is invisible
				if last.has(it.name) and now[0].distance_to(last[it.name][0]) > 0.4:
					jump = maxf(jump, minf(a, last[it.name][2]))
				last[it.name] = now
				if a > 0.01:
					var box: AABB = mi.global_transform * mi.mesh.get_aabb()
					if box.end.x > 0.0 and box.position.x < 6.0:
						high = maxf(high, box.end.y)
		ok(moved.size() == built.fx.size(), "%s: all %d secondary effects move" % [id, built.fx.size()])
		ok(high <= BaseSurfaceLoader.SEAM_Y + 0.001, "%s: effects stay under the seam (top %.3f)" % [id, high])
		ok(jump < 0.12, "%s: no effect pops while visible (%.3f)" % [id, jump])
		built.node.free()


## Tall screens: the original vertices stay, rows are added in front of them, the budget holds.
func _check_extended() -> void:
	for id in ["terra_vermelha", "obsidiana"]:
		var built := BaseSurfaceLoader.build(id)
		var tris := 0
		for nm in _meshes(built.node):
			var mi: MeshInstance3D = _meshes(built.node)[nm]
			var m: Mesh = mi.mesh
			if not bool(mi.get_meta("no_extend", false)):
				var a: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				m = BaseSurfaceLoader.extended(m, 9.75)
				var b: PackedVector3Array = m.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
				var same := b.size() > a.size()
				for i in a.size():
					same = same and a[i].distance_to(b[i]) < 0.0001
				ok(same, "%s: tall screens add ground and move no vertex" % id)
				ok(absf(m.get_aabb().end.z - 9.75) < 0.001, "%s: ground reaches the bottom of 720x1600" % id)
				ok(BaseSurfaceLoader.extended(mi.mesh, 6.0) == mi.mesh, "%s: 720x1280 keeps the original mesh" % id)
			tris += m.surface_get_arrays(0)[Mesh.ARRAY_INDEX].size() / 3
		ok(tris <= 3000, "%s on a tall screen: base + effects = %d triangles" % [id, tris])
		built.node.free()


## The bases stand lower and squeezed: the seam lands at SEAM_Y, above the foot of row 11, in the art's own space.
func _check_seam() -> void:
	for id in BaseSurfaceLoader.IDS:
		var built := BaseSurfaceLoader.build(id)
		var node: Node3D = built.node
		ok(node.transform.is_equal_approx(BaseSurfaceLoader.placement()), "%s stands at placement()" % id)
		var seam_y: float = (BaseSurfaceLoader.placement() * BaseSurfaceLoader.SEAM).y
		ok(absf(seam_y - BaseSurfaceLoader.SEAM_Y) < 0.0001, "%s seam in the world at %.3f" % [id, seam_y])
		ok(BaseSurfaceLoader.SEAM_Y >= -11.98 and BaseSurfaceLoader.SEAM_Y <= -11.88, "SEAM_Y %.2f keeps row 11 shown to its foot" % BaseSurfaceLoader.SEAM_Y)
		var clean := true
		for m in built.mats:
			if m is ShaderMaterial and (m as ShaderMaterial).shader != null and (m.shader as Shader).code.contains("MODEL_MATRIX"):
				clean = false
		ok(clean, "%s shaders do not use MODEL_MATRIX" % id)
		node.free()


func _check_shop(save: Node, rng: RandomNumberGenerator) -> void:
	# buying: price, no double sale, straight into the draw
	save.coins = 10000
	ok(save.buy_base("terra_vermelha") and save.coins == 5000, "Terra Vermelha costs 5,000")
	ok(not save.buy_base("terra_vermelha") and save.coins == 5000, "an owned base is not sold twice")
	ok(save.buy_base("obsidiana") and save.coins == 0, "Obsidiana do Duat costs 5,000")
	ok(not save.buy_base("desert") and not save.buy_base("lua"), "the free base and unknown ids are not for sale")
	ok("terra_vermelha" in save.enabled_bases and "obsidiana" in save.enabled_bases, "a new base joins the draw")
	# choosing
	save.set_fixed_base("cais")
	ok(save.fixed_base != "cais", "a locked base cannot be chosen")
	save.set_fixed_base("obsidiana")
	ok(save.pick_run_base() == "obsidiana", "the chosen base is the one of the run")
	# draws
	save.set_base_mode("enabled_random")
	save.toggle_enabled_base("desert", false)
	save.toggle_enabled_base("nilo", false)
	var seen := {}
	for _i in 60:
		seen[save.pick_run_base(rng)] = true
	ok(seen.size() == 2 and seen.has("terra_vermelha") and seen.has("obsidiana"), "the draw of the selected ones leaves out what was switched off")
	save.toggle_enabled_base("terra_vermelha", false)
	save.toggle_enabled_base("obsidiana", false)
	ok(save.enabled_bases == ["obsidiana"], "the last base of the draw cannot be switched off")
	save.set_base_mode("all_random")
	seen.clear()
	for _i in 120:
		seen[save.pick_run_base(rng)] = true
	ok(seen.size() == 4 and not seen.has("cais"), "the draw of all owned bases has the four owned ones")
	var kept: Dictionary = save.to_dict()
	# older saves
	var plain: Dictionary = kept.duplicate(true)
	for k in ["unlocked_bases", "base_mode", "fixed_base", "enabled_bases"]:
		plain.erase(k)
	_load(save, plain)
	ok(save.unlocked_bases == ["desert"] and save.pick_run_base(rng) == "desert", "a save without bases starts with the free one")
	var four: Dictionary = kept.duplicate(true)
	four.merge({"unlocked_bases": ["desert", "nilo"], "base_mode": "fixed", "fixed_base": "nilo", "enabled_bases": ["nilo"]}, true)
	_load(save, four)
	ok(save.pick_run_base(rng) == "nilo" and save.enabled_bases == ["nilo"], "a save of the four bases keeps its choice")
	var odd: Dictionary = kept.duplicate(true)
	odd.merge({"unlocked_bases": ["lua", "nilo", "nilo"], "base_mode": "x", "fixed_base": "cais", "enabled_bases": ["cais", "lua"]}, true)
	_load(save, odd)
	ok(save.base_mode == "all_random" and save.fixed_base == "desert" and save.enabled_bases == ["desert"] and not save.has_base("lua"), "a broken save falls back to what is owned")
	_load(save, kept)
	ok(save.has_base("terra_vermelha") and save.has_base("obsidiana") and save.has_base("nilo"), "the new bases survive the save")
	save.unlocked_bases = ["desert", "nilo"]
	save.enabled_bases = ["desert", "nilo"]
	save.save_data()


func _load(save: Node, d: Dictionary) -> void:
	save.write_atomic(save.path, JSON.stringify(d))
	save.load_data()


## A run of a player who owns only the free base never shows another one.
func _check_run_uses_owned(game_script: GDScript) -> void:
	var save = root.get_node("Save")
	save.unlocked_bases = ["desert"]
	save.enabled_bases = ["desert"]
	save.base_mode = "all_random"
	var g = game_script.new()
	root.add_child(g)
	await process_frame
	ok(g.base_surface_id == "", "without purchases every run has the original sand")
	g.queue_free()
	await process_frame
	save.unlocked_bases = ["desert", "terra_vermelha"]
	save.set_fixed_base("terra_vermelha")
	g = game_script.new()
	root.add_child(g)
	await process_frame
	ok(g.base_surface_id == "terra_vermelha", "the chosen Terra Vermelha is in the run")
	var preset: Dictionary = BaseSurfaceLoader.PARTICLE_PRESETS["terra_vermelha"]
	ok(g.drift_mats.size() > 0 and g.drift_mats[0].get_meta("day") == preset.day and g.spindrifts[0].amount == preset.amount, "the drifts of the run have the material of its ground from the start")
	g.queue_free()
	await process_frame
