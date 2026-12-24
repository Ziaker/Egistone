extends SceneTree
## Pictures of the prototype over the game's own loading. captures/pular/<look>_<fx>_<god>_<lang>_<h>.png
const FactsData := preload("res://scripts/transitions/facts_data.gd")


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	DirAccess.make_dir_recursive_absolute("captures/pular")
	var a := OS.get_cmdline_user_args()
	var lang: String = a[a.find("--lang") + 1] if "--lang" in a else "pt"
	var h := 1600 if lang == "en" else 1280
	root.get_node("Locale").apply("pt_BR" if lang == "pt" else "en")
	root.get_node("Settings").values["reduce_motion"] = "on" if "--calm" in a else "off"
	var vp := SubViewport.new()
	vp.size = Vector2i(1080, h * 3 / 2)
	vp.size_2d_override = Vector2i(720, h)
	vp.size_2d_override_stretch = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var host = load("res://scripts/transitions/transition_host.gd").new()
	vp.add_child(host)
	host.set_process(false)
	for fx in ["desert"] if "--calm" in a else ["desert", "grains", "marble", "suns"]:
		root.get_node("Save").active_transition = fx
		for god in ["ra", "anubis"]:
			host._reset_nodes()
			host._tr_id = fx
			host._god_id = god
			host._spawn_fx(null, Vector2(360, 900), true)
			host._fx.set_fact_entry(FactsData.ALL[0], lang)
			host._fx.pose(6.0, -1000.0, 1.0)
			host._fx.put("row_on", 0.0)
			for look in ["now", "a", "b", "c"]:
				var c = load("res://tools/art/loading_pular/controls.gd").new()
				c.look = look
				host._layer_root.add_child(c)
				c.setup(fx, Vector2(720, h), god, "--calm" in a)
				c.refresh(true, true, 1.0)
				c.enter(1.0)
				for i in 3:
					await process_frame
				await RenderingServer.frame_post_draw
				vp.get_texture().get_image().save_png("captures/pular/%s_%s%s_%s_%s_%d.png" % [look, "calm-" if "--calm" in a else "", fx, god, lang, h])
				c.free()
	quit()
