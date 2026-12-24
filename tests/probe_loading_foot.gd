extends SceneTree
## Pictures of the foot of the loading (hourglass, "Another curiosity", the strip of ink) from the game's own host, without building a run.
##   --out DIR  --lang pt|en  --h 1280  --reduced  --fact N (index in facts_data.gd)  --fx desert,grains,marble,suns  --god ra,anubis
##   --state load,wait   (loading / ready and waiting for the player)   --at 0.2,0.4   seconds of the clock instead: how it comes up
const FactsData := preload("res://scripts/transitions/facts_data.gd")

class Built:
	var is_built := true


func _initialize() -> void:
	_run.call_deferred()


func _arg(n: String, d := "") -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find(n)
	return d if i < 0 or i + 1 >= a.size() else a[i + 1]


func _run() -> void:
	await process_frame
	var out := _arg("--out", "captures/foot")
	DirAccess.make_dir_recursive_absolute(out)
	var save = root.get_node("Save")
	var settings = root.get_node("Settings")
	var lang := _arg("--lang", "pt")
	var h := int(_arg("--h", "1280"))
	root.get_node("Locale").apply("pt_BR" if lang == "pt" else "en")
	var calm := "--reduced" in OS.get_cmdline_user_args()
	settings.values["reduce_motion"] = "on" if calm else "off"
	var vp := SubViewport.new()
	vp.size = Vector2i(1080, h * 3 / 2)
	vp.size_2d_override = Vector2i(720, h)
	vp.size_2d_override_stretch = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var host = load("res://scripts/transitions/transition_host.gd").new()
	vp.add_child(host)
	host.set_process(false)
	host._run = Built.new()
	for fx in _arg("--fx", "desert,grains,marble,suns").split(","):
		save.active_transition = fx
		for god in _arg("--god", "ra,anubis").split(","):
			host._reset_nodes()
			host._tr_id = fx
			host._god_id = god
			host._spawn_fx(null, Vector2(360, 900), true)
			host._fx.set_fact_entry(FactsData.ALL[int(_arg("--fact", "0"))], lang)
			host._build_controls()
			var shots: Array = []
			if _arg("--at") != "":
				for t in _arg("--at").split(","):
					shots.append(["t" + t, float(t), 0.4, false])
			else:
				for s in _arg("--state", "load,wait").split(","):
					shots.append([s, 6.0, 9.0 if s == "wait" else 5.0, s == "wait"])
			for s in shots:
				settings.values["infinite_loading"] = s[3]
				host._ti = s[1]
				host._elapsed = s[2]
				host._fx.pose(host._ti, -1000.0, host._load_k())
				host._sync_controls()
				for i in 3:
					await process_frame
				await RenderingServer.frame_post_draw
				vp.get_texture().get_image().save_png("%s/%s%s%s_%s_%s_%s_%d.png" % [out, "calm-" if calm else "", "f%s-" % _arg("--fact") if _arg("--fact") != "" else "", fx, god, s[0], lang, h])
	quit()
