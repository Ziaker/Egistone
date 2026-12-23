extends SceneTree
## Deterministic in-game capture probe for one front-base surface (04 and 06 also have probe_bases46.gd).
## Usage:
##   Loop (120 frames @ 30 fps = 4.0 s):
##     godot --path . --write-movie out.avi --fixed-fps 30 -s res://tests/probe_base_surfaces.gd -- --fresh --base=nilo --mode=loop
##   Stills (720x1280 f000/f060/f119/f120, close-up junction, ambient-off, flames, rising row):
##     godot --path . -s res://tests/probe_base_surfaces.gd -- --fresh --base=nilo --mode=stills --out=docs/art-previews/base-pilares-jogo-2026-12-22/media
##   Tall (720x1600):
##     godot --path . -s res://tests/probe_base_surfaces.gd -- --fresh --base=nilo --mode=tall --out=...

const BaseSurfaceLoader = preload("res://scripts/fx/base_surface_loader.gd")

var base_id := "nilo"
var mode := "stills"
var out_dir := "res://docs/art-previews/base-pilares-jogo-2026-12-22/media"
var g = null
var frames := 0
var stage := 0
var cpu_sum := 0.0
var gpu_sum := 0.0
var perf_n := 0


func _init() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--base="):
			base_id = a.trim_prefix("--base=")
		elif a.begins_with("--mode="):
			mode = a.trim_prefix("--mode=")
		elif a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	process_frame.connect(_boot, CONNECT_ONE_SHOT)


func _boot() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	if mode == "tall":
		root.size = Vector2i(720, 1600)
	else:
		root.size = Vector2i(720, 1280)
	var game_script = load("res://scripts/game_3d.gd")
	g = game_script.new()
	root.add_child(g)
	await process_frame
	await process_frame
	if "pause_after_intro" in g:
		g.pause_after_intro = false
	if g.intro_active:
		g.skip_intro()
	await process_frame
	g.set_base_surface(base_id)
	g.base_surface_locked_t = 0.0
	BaseSurfaceLoader.set_param(g.base_surface_mats, "manual_t", 0.0)
	BaseSurfaceLoader.update_fx(g.base_surface_fx, 0.0)
	g._apply_layout()
	# Keep stack still while capturing pure base deformation unless checking rising row
	g.paused = true
	if mode == "loop":
		RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	process_frame.connect(_tick)


func _snap(name: String) -> void:
	var img := root.get_texture().get_image()
	img.save_png(ProjectSettings.globalize_path(out_dir.path_join(name)))


func _tick() -> void:
	frames += 1
	if mode == "loop":
		# Frames 0..119 (exactly 4.0 s @ 30 fps)
		var f := frames - 3
		if f < 0:
			g.base_surface_locked_t = 0.0
			BaseSurfaceLoader.set_param(g.base_surface_mats, "manual_t", 0.0)
			BaseSurfaceLoader.update_fx(g.base_surface_fx, 0.0)
			return
		var t := float(f % 120) / 30.0
		g.base_surface_locked_t = t
		BaseSurfaceLoader.set_param(g.base_surface_mats, "manual_t", t)
		BaseSurfaceLoader.update_fx(g.base_surface_fx, t)
		if f >= 10 and f < 120:
			var rid := root.get_viewport_rid()
			cpu_sum += RenderingServer.viewport_get_measured_render_time_cpu(rid)
			gpu_sum += RenderingServer.viewport_get_measured_render_time_gpu(rid)
			perf_n += 1
		if f >= 120:
			var c_avg := cpu_sum / maxf(1.0, float(perf_n))
			var g_avg := gpu_sum / maxf(1.0, float(perf_n))
			print("PERF %s cpu_ms=%.2f gpu_ms=%.2f n=%d" % [base_id, c_avg, g_avg, perf_n])
			quit(0)
		return

	if mode == "tall":
		if frames == 5:
			g._extend_sand(1600.0)
			g.base_surface_locked_t = 0.0
			BaseSurfaceLoader.set_param(g.base_surface_mats, "manual_t", 0.0)
			BaseSurfaceLoader.update_fx(g.base_surface_fx, 0.0)
		elif frames == 8:
			_snap("%s-tall.png" % base_id)
			quit(0)
		return

	# Stills sequence: f000, f060, f119, f120, flames, still (ambient off), close-up junction
	match stage:
		0:
			if frames >= 6:
				_snap("%s-f000.png" % base_id)
				g.base_surface_locked_t = 60.0 / 30.0
				BaseSurfaceLoader.set_param(g.base_surface_mats, "manual_t", 60.0 / 30.0)
				BaseSurfaceLoader.update_fx(g.base_surface_fx, 60.0 / 30.0)
				stage = 1; frames = 0
		1:
			if frames >= 4:
				_snap("%s-f060.png" % base_id)
				g.base_surface_locked_t = 119.0 / 30.0
				BaseSurfaceLoader.set_param(g.base_surface_mats, "manual_t", 119.0 / 30.0)
				BaseSurfaceLoader.update_fx(g.base_surface_fx, 119.0 / 30.0)
				stage = 2; frames = 0
		2:
			if frames >= 4:
				_snap("%s-f119.png" % base_id)
				g.base_surface_locked_t = 0.0
				BaseSurfaceLoader.set_param(g.base_surface_mats, "manual_t", 0.0)
				BaseSurfaceLoader.update_fx(g.base_surface_fx, 0.0)
				stage = 3; frames = 0
		3:
			if frames >= 4:
				_snap("%s-f120.png" % base_id)
				# Lock flames visibly lit (Anubis Duat Flames) behind the opaque base seam (z_g=0.70 behind 0.78)
				g.set_process(false)
				if g.flames_mat != null:
					g.flames_mat.set_shader_parameter("amount", 1.0)
					g.flames_mat.set_shader_parameter("opacity", 0.85)
					g.flames.visible = true
				if g.soot_fx != null:
					g.soot_fx.visible = true
					g.soot_fx.emitting = true
				stage = 4; frames = 0
		4:
			if frames >= 12:
				_snap("%s-flames.png" % base_id)
				if g.flames_mat != null:
					g.flames_mat.set_shader_parameter("amount", 0.0)
				if g.soot_fx != null:
					g.soot_fx.emitting = false
				g.set_process(true)
				root.get_node("Settings").set_value("gfx_ambient", false)
				stage = 5; frames = 0
		5:
			if frames >= 4:
				_snap("%s-still.png" % base_id)
				root.get_node("Settings").set_value("gfx_ambient", true)
				g.hud.visible = false
				g.set_process(false)
				var c: Camera3D = g.cam
				c.projection = Camera3D.PROJECTION_PERSPECTIVE
				c.fov = 38.0
				c.frustum_offset = Vector2.ZERO
				c.look_at_from_position(Vector3(1.26, -9.96, 6.18), Vector3(0.56, -11.40, 1.36), Vector3.UP)
				stage = 6; frames = 0
		6:
			if frames >= 4:
				_snap("%s-close.png" % base_id)
				quit(0)
