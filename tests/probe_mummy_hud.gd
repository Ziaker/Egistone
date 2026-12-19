extends SceneTree
## Visual probe of the red mummy forecast widget in the 3D HUD (game_3d.gd). Needs a GPU (not headless).
## godot --path . --resolution 720x1280 -s tests/probe_mummy_hud.gd -- --out DIR
## Captures the top-right HUD twice: normal countdown (phase 2, MUMMY x1 vs APEP x2) and urgent pulse
## (phase 4, MUMMY x3 vs APEP x3, timers <= 3 s).

var out_dir := "user://probe_mummy_hud/"
var game


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	game = load("res://scripts/game_3d.gd").new("ra")
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img: Image = root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + "_full.png"))
	# both forecast widgets live in the top-right corner of the 720x1280 HUD (root texture is scaled to the screen)
	var s := float(img.get_width()) / 720.0
	var crop := img.get_region(Rect2i(int(518 * s), int(104 * s), int(202 * s), int(112 * s)))
	crop.resize(808, 448, Image.INTERPOLATE_NEAREST)
	crop.save_png(out_dir.path_join(name + "_widgets.png"))
	print("shot ", name, " ", img.get_size())


func _run() -> void:
	var t := 0.0
	while t < 25.0:
		await _wait(0.5)
		t += 0.5
		if Engine.get_frames_per_second() >= 20.0 and t > 2.5:
			break
	game.probe_lock = true
	game.demo_reset(11, 8)
	game.score = 0
	game.shown_score = 0.0
	game.phase = 2
	game.time = 21.0
	game.apep_interval = 30.0
	game.apep_next_count = 2
	game.apep_timer = 12.0
	game.mummy_interval = 30.0
	game.mummy_next_count = 1
	game.mummy_timer = 11.0
	await _wait(0.35)
	await _shot("mummy_hud_normal")
	game.phase = 4
	game.time = 31.0
	game.apep_next_count = 3
	game.apep_timer = 2.2
	game.mummy_next_count = 3
	game.mummy_timer = 2.0
	await _wait(0.25)
	await _shot("mummy_hud_urgent")
	await _wait(0.2)
	quit()
