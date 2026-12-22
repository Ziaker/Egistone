extends SceneTree
## Visual probe of the achievement carved into the right wall (scripts/ui/wall_carving.gd), on any pillar. Needs a GPU.
##   godot --path . --resolution 720x1280 -s res://tests/probe_wall_carving.gd -- --fresh --pillar=papiro --out=DIR
## --ids=a,b achievements to announce   --god=anubis   --phase=N daylight   --bare only the wall   --tall 20:9 safe area
## With --write-movie it records them; otherwise it saves stills at --at=0.4,1.2,2.6 seconds after the first one.

var game
var a := {}


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(String(a.out).path_join(n + ".png"))


func _run() -> void:
	if a.has("tall"):
		load("res://scripts/ui/screen_fit.gd").forced = Vector2(60, 40)
	seed(8)
	root.get_node("Locale").apply(a.get("lang", "pt_BR"))
	if a.has("reduced"):
		root.get_node("Settings").values["reduce_motion"] = "on"
	game = load("res://scripts/game_3d.gd").new(a.get("god", "ra"))
	game.probe_lock = true
	game.pause_after_intro = false
	root.add_child(game)
	if a.has("out"):
		DirAccess.make_dir_recursive_absolute(a.out)
	await _wait(2.6)
	game.skip_intro()
	game.demo_reset(11, 6)
	game.phase = int(a.get("phase", "1"))
	game.hour = root.get_node("Data").sky_hour_for_phase(game.phase)
	game._apply_daylight(true)
	await _wait(1.0)
	if a.has("bare"):
		await _shot("bare")
		quit()
		return
	var ach: Node = root.get_node("Achievements")
	for id in String(a.get("ids", "score_endless_ra_1,cleared_scarab_2")).split(","):
		game._on_achievement(ach.get_def(id))
	if Engine.get_write_movie_path() != "":
		await _wait(float(a.get("seconds", "12")))
	else:
		var t := 0.0
		for w in String(a.get("at", "0.35,1.0,2.6,5.0")).split(","):
			await _wait(float(w) - t)
			t = float(w)
			await _shot("t" + w.replace(".", "_"))
	quit()
