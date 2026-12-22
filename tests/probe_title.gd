extends SceneTree
## Captures and measurements of the title screen (scripts/menu.gd with its living background). Needs a GPU.
##   godot --path . --fixed-fps 30 -s res://tests/probe_title.gd -- --fresh --god=ra|anubis --out=DIR --tag=NAME --stills=0,3,8
## [--size=720x1600] [--reduced] [--quality=low] [--noui] [--resume] a suspended run: four ribbons   [--lang=en]
## --gust=6 / --heat=3 when the first gust / wave of heat starts      --bench uncapped run: fps, GPU time, draw calls, memory
## --frames=DIR --seconds=20 with --write-movie: saves every frame at --size (Movie Maker keeps the project's window size)
var a := {}
var menu
var saved := 0


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _run() -> void:
	var sz: PackedStringArray = String(a.get("size", "720x1280")).split("x")
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)      # a framed window is clamped to the monitor
	await process_frame
	DisplayServer.window_set_size(Vector2i(int(sz[0]), int(sz[1])))
	DisplayServer.window_set_position(Vector2i.ZERO)
	await process_frame
	await process_frame
	var settings = root.get_node("Settings")
	settings.values["reduce_motion"] = "on" if a.has("reduced") else "off"
	settings.values["gfx_quality"] = a.get("quality", "high")
	root.get_node("Locale").apply(a.get("lang", "pt_BR"))
	seed(11)
	if a.has("resume"):                       # in the test save of --fresh
		root.get_node("Save").save_run({"god": "anubis", "saved_at": 1.0})
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	menu.selected = a.get("god", "ra")        # in memory only: the player's profile is never written
	menu._apply_god()
	menu._show(menu._build_title(), false)
	menu.alive.rng.seed = 4
	menu.alive.ambience.rng.seed = 9
	menu.alive._next_gust = float(a.get("gust", "6"))
	menu.alive._next_heat = float(a.get("heat", "2.5"))
	if a.has("noui"):
		menu.screen.visible = false
		menu.title_shade.modulate.a = 0.0
	if a.has("out"):
		DirAccess.make_dir_recursive_absolute(a.out)
	if a.has("frames"):
		RenderingServer.frame_post_draw.connect(func():
			root.get_texture().get_image().save_jpg("%s/o%05d.jpg" % [a.frames, saved], 0.97)
			saved += 1)
	if a.has("bench"):
		await _bench()
	elif a.has("stills"):
		var t := 0.0
		for w in String(a.stills).split(","):
			while t < float(w):
				await process_frame
				t += 1.0 / 30.0
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%s.png" % [a.out, a.get("tag", a.get("god", "ra")), w.replace(".", "_")])
	else:
		await create_timer(float(a.get("seconds", "20"))).timeout
	quit()


func _bench() -> void:
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(root.get_viewport_rid(), true)
	await create_timer(1.5).timeout
	var t0 := Time.get_ticks_usec()
	var n := 0
	var gpu := 0.0
	while Time.get_ticks_usec() - t0 < 6_000_000:
		await process_frame
		n += 1
		gpu += RenderingServer.viewport_get_measured_render_time_gpu(root.get_viewport_rid())
	print("BENCH ", JSON.stringify({"god": a.get("god", "ra"), "adapter": RenderingServer.get_video_adapter_name(), "fps": snappedf(n * 1e6 / (Time.get_ticks_usec() - t0), 1.0),
		"gpu_ms": snappedf(gpu / n, 0.001), "draw_calls": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		"video_mb": snappedf(Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0, 0.1)}))
