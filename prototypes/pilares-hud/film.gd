extends SceneTree
## Films the real game with a prototype pillar pair: cards filling, the raise slider, an achievement, a sealed board.
## Movie Maker keeps the project's 450 x 800 window, so the picture is saved frame by frame at 720 x 1280 and only the sound comes from the movie.
##   godot --path . --write-movie out.avi --fixed-fps 30 -s res://prototypes/pilares-hud/film.gd -- --fresh --pil=NAME --frames=DIR [--phase=N]

var game
var a := {}
var shot := -1


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _fill(i: int, v: float) -> void:
	game.spells.spells[game.spells.order[i]].charge = clampf(v, 0.0, 100.0)


func _drag(y0: float, y1: float, frames: int) -> void:
	var g = game
	g.right_pillar.set_meta("y0", y0)
	for k in frames + 6:
		g.rp_y = lerpf(y0, y1, minf(1.0, float(k) / frames))
		if float(g.right_pillar.get_meta("y0")) - g.rp_y > 55.0:
			g.right_pillar.set_meta("y0", g.rp_y)
			g._pillar_raise()
		await process_frame
	g.right_pillar.set_meta("y0", -1.0)
	g.rp_y = -1.0


func _run() -> void:
	root.size = Vector2i(720, 1280)
	RenderingServer.frame_post_draw.connect(func() -> void:
		if shot >= 0:
			root.get_texture().get_image().save_png(String(a.frames).path_join("%04d.png" % shot))
			shot += 1)
	seed(8)
	root.gui_disable_input = true
	root.get_node("Locale").apply("pt_BR")
	game = load("res://prototypes/pilares-hud/game_proto.gd").new("ra", false, {}, "")
	game.probe_lock = true
	game.pause_after_intro = false
	root.add_child(game)
	await _frames(3)
	game.skip_intro()
	game.demo_reset(11, 3)
	game.phase = int(a.get("phase", "1"))
	game.hour = root.get_node("Data").sky_hour_for_phase(game.phase)
	game._apply_daylight(true)
	for i in 4:
		game.spells.spells[game.spells.order[i]].level = 3 - mini(i, 2)
	var t0 := 0
	while game.intro_active or game.hud.find_child("StartCountdown", true, false) != null:
		await process_frame
		t0 += 1
		if t0 > 200:
			break
	await _frames(int(a.get("skip", "150")))      # the 3-2-1 leaves the board
	print("FILM_START ", Engine.get_process_frames())
	shot = 0
	await _frames(30)
	# the four cards fill one after the other, each pillar opening answers its own card
	for k in 96:
		for i in 4:
			_fill(i, (float(k) - 9.0 * i) * 1.75 if i < 3 else (float(k) - 27.0) * 0.9)
		await process_frame
	await _frames(36)
	await _drag(640.0, 455.0, 40)                  # one long push of the slider
	await _frames(20)
	await _drag(600.0, 480.0, 26)
	await _frames(24)
	game._on_achievement(root.get_node("Achievements").get_def(a.get("ach", "score_endless_ra_1")))
	await _frames(150)
	print("FILM_END ", Engine.get_process_frames())
	shot = -1
	quit()
