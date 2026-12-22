extends SceneTree
## Visual probe of the 3D run (game_3d.gd). Not headless: needs a GPU.
## godot --path . --resolution 720x1280 -s tests/probe3d.gd -- --out DIR --scenario NAME
## Waits until shaders have compiled (FPS >= 20) before any capture.

var game
var out_dir := "user://probe/"
var scenario := "calm"


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
		if a[i] == "--scenario" and i + 1 < a.size():
			scenario = a[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	game = load("res://scripts/game_3d.gd").new("ra")
	game.probe_lock = true   # from the first frame: the warm-up must never overwrite the player's suspended run
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("shot ", name)


## Records `n` consecutive rendered frames (kept in memory, saved after) as NAME_000.png …
func record(name: String, n: int) -> void:
	var imgs: Array = []
	for i in n:
		await RenderingServer.frame_post_draw
		imgs.append(root.get_texture().get_image())
	for i in imgs.size():
		(imgs[i] as Image).save_png(out_dir.path_join("%s_%03d.png" % [name, i]))
	print("recorded ", name, " ", n)


func _warm() -> void:
	if Engine.get_write_movie_path() != "":
		await _wait(2.0)   # movie mode: fixed time steps, shaders compile inside the first frames
		return
	var t := 0.0
	while t < 20.0:
		await _wait(0.5)
		t += 0.5
		if Engine.get_frames_per_second() >= 20 and t > 3.0:
			break
	await _wait(1.0)


func _run() -> void:
	await _warm()
	if game.has_method("probe_scenario"):
		await game.probe_scenario(scenario, self)
	else:
		await _shot(scenario)
	quit()
