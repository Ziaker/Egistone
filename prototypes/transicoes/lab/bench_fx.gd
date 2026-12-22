extends SceneTree
## GPU time of each transition, posed at instants of the cover, the hold and the reveal. --gpu-index picks the adapter.
## -s res://prototypes/transicoes/lab/bench_fx.gd -- --fresh --panels=DIR --size=720x1280
var a := {}


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _tex(n: String) -> ImageTexture:
	var im := Image.load_from_file(String(a.panels) + "/" + n + ".png")
	im.convert(Image.FORMAT_RGBA8)
	im.generate_mipmaps()
	return ImageTexture.create_from_image(im)


func _run() -> void:
	var p: PackedStringArray = String(a.get("size", "720x1280")).split("x")
	var px := Vector2i(int(p[0]), int(p[1]))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var vp := SubViewport.new()                # any resolution, whatever the monitor
	vp.size = px
	vp.size_2d_override = Vector2i(720, int(round(720.0 * px.y / px.x)))
	vp.size_2d_override_stretch = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	RenderingServer.viewport_set_measure_render_time(vp.get_viewport_rid(), true)
	var ta := _tex("title_ra")
	var tb := _tex("journey")
	var res := {"adapter": RenderingServer.get_video_adapter_name(), "size": a.get("size", "720x1280")}
	for kind in String(a.get("fx", "grains,desert,marble,suns")).split(","):
		for is_long in [true, false]:
			var fx = load("res://prototypes/transicoes/fx_%s.gd" % kind).new()
			vp.add_child(fx)
			fx.setup(Vector2(vp.size_2d_override), ta, Vector2(360, 850), is_long)
			fx.set_b(tb)
			if is_long:
				fx.set_fact(load("res://prototypes/transicoes/facts.gd").CAST[kind][0])
			var lag: float = fx.in_len + 3.4 if is_long else fx.short_lag
			var total: float = lag + fx.out_len
			var worst := 0.0
			var worst_at := 0.0
			var hold := 0.0
			var hn := 0
			var sum := 0.0
			var n := 0
			for i in 24:
				var t: float = total * (i + 0.5) / 24.0
				for k in 8:
					fx.pose(t, t - lag, 0.5)
					await process_frame
					if k >= 4:
						var ms := RenderingServer.viewport_get_measured_render_time_gpu(vp.get_viewport_rid())
						sum += ms
						n += 1
						if ms > worst:
							worst = ms
							worst_at = t
						if is_long and t > fx.card_from + fx.card_len and t < lag:
							hold += ms
							hn += 1
			res["%s_%s" % [kind, "long" if is_long else "short"]] = {"mean_ms": snappedf(sum / n, 0.01), "worst_ms": snappedf(worst, 0.01), "worst_at": snappedf(worst_at, 0.01), "hold_ms": snappedf(hold / maxi(hn, 1), 0.01)}
			fx.queue_free()
			await process_frame
	print("BENCH ", JSON.stringify(res))
	quit()
