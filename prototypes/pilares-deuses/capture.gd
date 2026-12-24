extends SceneTree
## Stills (images only) of the real game and its HUD on a god pair, one per HUD state. Also checks every achievement name on the plate.
##   godot --path . -s res://prototypes/pilares-deuses/capture.gd -- --fresh --pil=anubis --out=DIR [--states=a,b]

var game
var a := {}


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	create_timer(100.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(n: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	var im := root.get_texture().get_image()
	im.save_png(String(a.out).path_join("%s-%s.png" % [a.pil, n]))
	print("SHOT ", n, " ", im.get_size())


func _charge(v: Array, lv: Array) -> void:
	for i in 4:
		var s: Dictionary = game.spells.spells[game.spells.order[i]]
		s.charge = float(v[i])
		s.level = int(lv[i])
		s.cooldown = 0.0


func _hour(h: float) -> void:
	game.hour = h
	game._apply_daylight(true)


func _ach() -> void:
	game._clear_ach_toasts()
	await process_frame
	game._on_achievement(root.get_node("Achievements").get_def("score_endless_%s_1" % a.pil))


func _run() -> void:
	await process_frame
	var tall: bool = a.has("tall")
	if tall:
		load("res://scripts/ui/screen_fit.gd").forced = Vector2(60, 40)
	root.size = Vector2i(720, 1600 if tall else 1280)
	seed(8)
	root.get_node("Locale").apply("pt_BR")
	root.get_node("Settings").values["reduce_motion"] = "off"
	DirAccess.make_dir_recursive_absolute(a.out)
	game = load("res://prototypes/pilares-deuses/game_gods.gd").new(a.pil, false, {}, "")
	game.probe_lock = true
	game.pause_after_intro = false
	root.add_child(game)
	await _wait(2.2)
	game.skip_intro()
	game.demo_reset(11, 5)
	_hour(0.0)
	await _wait(4.6)                               # the 3-2-1 leaves the board
	for st in String(a.states).split(","):
		_hour(1.0 if st.begins_with("noite") else 0.0)
		match st:
			"dia-prontas", "alta-prontas", "noite-prontas":
				_charge([100, 100, 100, 100], [3, 3, 3, 3])
				await _wait(1.3)
			"dia-carga":
				_charge([100, 70, 40, 10], [3, 2, 1, 1])
				await _wait(1.0)
			"dia-conquista", "noite-conquista", "alta-conquista":
				_charge([100, 100, 100, 100], [3, 3, 3, 3])
				await _ach()
				for k in 240:                          # written, lit, and the first glint gone by
					await process_frame
					if game.wall_carving._mat != null and float(game.wall_carving._mat.get_shader_parameter("glint")) > 1.09:
						break
			"dia-subir":
				game._clear_ach_toasts()
				game.right_pillar.set_meta("y0", 640.0)
				for k in 40:
					game.rp_y = lerpf(640.0, 400.0, k / 40.0)
					await process_frame
				await _wait(0.2)
		await _shot(st)
		if st == "dia-subir":
			game.right_pillar.set_meta("y0", -1.0)
			game.rp_y = -1.0
	if a.has("names"):
		_names()
	quit()


## Same limits as tests/test_wall_carving.gd: letters of 13 px or more, four lines at most, plate on the pillar.
func _names() -> void:
	var spot: Dictionary = game.wall_carving.NEW[a.pil]
	var r: Rect2 = spot.rect
	var bad := 0 if r.position.x >= 596.0 and r.end.x <= 720.0 and r.position.y >= 196.0 and r.end.y <= game.wall_carving.METER_TOP else 1
	var least := 99
	var n := 0
	for lang in ["en", "pt_BR"]:
		root.get_node("Locale").apply(lang)
		for d in root.get_node("Achievements").defs:
			var w: Dictionary = game.wall_carving._arrange(d, spot.inner)
			least = mini(least, int(w.size))
			n += 1
			if int(w.size) < 13 or w.lines.size() > 4:
				bad += 1
	print("NAMES %s checked=%d smallest=%d bad=%d" % [a.pil, n, least, bad])
