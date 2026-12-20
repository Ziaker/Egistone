extends SceneTree
## Stills of the relic offer with the creator's badges: godot --path . --resolution 720x1280 -s tests/probe_relic_icons.gd -- --out DIR
var game
func _initialize() -> void:
	game = load("res://scripts/game_3d.gd").new("ra")
	root.add_child(game)
	_run.call_deferred()
func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout
func _shot(name: String, dir: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(dir.path_join(name + ".png"))
func _run() -> void:
	var dir := "captures/relic_icons"
	var a := OS.get_cmdline_user_args()
	if a.size() >= 2 and a[0] == "--out":
		dir = a[1]
	await _wait(3.0)
	game.probe_lock = true
	game.phase = 3
	game._open_relic_modal(["ink_pot", "sun_lens", "lapis_collar", "red_crown_of_set"])
	await _wait(2.8)
	await _shot("offer_mixed", dir)
	game.hud.get_child(game.hud.get_child_count() - 1).queue_free()
	game.choosing_upgrade = false
	game._open_relic_modal(["feather_of_maat", "khepresh_crown", "book_of_the_dead", "restless_sands"])
	await _wait(2.8)
	await _shot("offer_badges", dir)
	quit()
