extends SceneTree
## Temporary: --look=now,a,b,c  --fx=desert,... --god=ra,anubis --state=off,on,wait --h=1280
const Facts = preload("res://scripts/transitions/facts_data.gd")
const Trans = preload("res://scripts/transitions/trans_data.gd")
const Inks = preload("res://scripts/transitions/inks.gd")
var a := {"look": "now", "fx": "desert", "god": "ra", "state": "off", "lang": "pt", "fact": "0"}


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _run() -> void:
	await process_frame
	root.get_node("Locale").apply("pt_BR" if a.lang == "pt" else "en")
	var area := Vector2(720, float(a.get("h", "1280")))
	var vp := SubViewport.new()
	vp.size = Vector2i(area * 1.5)
	vp.size_2d_override = Vector2i(area)
	vp.size_2d_override_stretch = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var im := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	im.fill(Color("112938"))
	DirAccess.make_dir_recursive_absolute("captures/botoes")
	for fxid in a.fx.split(","):
		for god in a.god.split(","):
			var fx = load("res://scripts/transitions/fx_calm.gd" if a.has("calm") else Trans.by_id(fxid).script).new()
			fx.setup(area, ImageTexture.create_from_image(im), Vector2(360, 900), true, Inks.of(god, fxid))
			vp.add_child(fx)
			fx.set_fact_entry(Facts.ALL[int(a.fact)], a.lang)
			for i in 4:
				fx.pose(6.0, -1000.0, 0.62)
				await process_frame
			for look in a.look.split(","):
				for st in a.state.split(","):
					var c = load("res://tools/art/loading_botoes/controls.gd").new()
					c.look = look
					c.shade = float(a.get("shade", "0"))
					c.pt = a.lang == "pt"
					c.colours(fxid, god == "anubis")
					c.finish = int(a.get("finish", "0"))
					c.dress(fxid, god == "anubis", a.has("calm"))
					c.setup(fxid, area)
					c.add_band()
					vp.add_child(c)
					var k := 1.0 if st == "wait" else 0.62
					c.refresh(st != "off", st == "wait", k)
					c.find_row(fx.mats)
					c.band_state(k, st == "wait")
					fx.pose(6.0, -1000.0, k)
					_dots(fx, look == "now" or st != "wait")
					await process_frame
					await RenderingServer.frame_post_draw
					vp.get_texture().get_image().save_png("captures/botoes/%s_%s_%s_%s_%s_%d.png" % [("calm-" if a.has("calm") else "") + ("f%s-" % a.finish if a.has("finish") else "s-" if a.has("shade") else "") + look, fxid, god, st, a.lang, int(area.y)])
					c.free()
			fx.free()
	quit()


## Prototype: with everything loaded and waiting for the player, the row of the drawing leaves its place to the button.
var _whole := {}

func _dots(fx, shown: bool) -> void:
	for m in fx.mats:
		if not _whole.has(m):
			_whole[m] = m.shader
		var sh: Shader = _whole[m]
		if sh.code.contains("load_card, on);") and not shown:
			var c := Shader.new()
			c.code = sh.code.replace("load_card, on);", "load_card, on) * 0.0;")
			m.shader = c
		else:
			m.shader = sh
