extends SceneTree
## Stills of the 3D spell emblems in the left pillar: godot --path . --resolution 720x1280 -s tests/probe_emblems.gd -- --out DIR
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
	var dir := "captures/emblems"
	var a := OS.get_cmdline_user_args()
	if a.size() >= 2 and a[0] == "--out":
		dir = a[1]
	await _wait(5.0)
	game.probe_lock = true
	game.demo_reset(11, 6)
	var sp = game.spells
	sp.spells.line_cut.charge = 100.0
	sp.spells.sun_beam.charge = 60.0
	sp.spells.divine_light.charge = 20.0
	sp.spells.light_burst.charge = 100.0
	sp.spells.light_burst.cooldown = 6.0
	await _wait(1.5)
	await _shot("pillar_states", dir)
	sp.spells.sun_beam.charge = 100.0
	sp.spells.divine_light.charge = 100.0
	sp.spells.light_burst.cooldown = 0.0
	await _wait(1.0)
	await _shot("pillar_all_ready", dir)
	game.spell_pulse[0] = 1.0
	await _wait(0.05)
	await _shot("pillar_pulse", dir)
	quit()
