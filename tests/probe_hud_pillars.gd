extends SceneTree
## Captures production in-game screenshots (images only, no video) for nilometro, naos and canopos.
##   Godot_v4.7.2-stable_win64.exe --path . -s res://tests/probe_hud_pillars.gd -- --pillar=nilometro --out=docs/art-previews/pilares-hud-jogo-2026-12-23

var pillar := "nilometro"
var out_dir := "docs/art-previews/pilares-hud-jogo-2026-12-23"


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(tag: String) -> void:
	await process_frame
	await process_frame
	await RenderingServer.frame_post_draw
	var img := root.get_viewport().get_texture().get_image()
	var path := ProjectSettings.globalize_path("res://" + out_dir + "/%s-%s.png" % [pillar, tag])
	img.save_png(path)
	print("SHOT ", path, " ", img.get_size())


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pillar="):
			pillar = a.trim_prefix("--pillar=")
		elif a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://" + out_dir))
	create_timer(90.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT probe_hud_pillars")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var settings: Node = root.get_node("Settings")
	settings.values["reduce_motion"] = "off"
	settings.values["pillar_style"] = pillar
	root.size = Vector2i(720, 1280)
	var game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	await _wait(1.0)
	game.skip_intro()
	game.demo_reset(11, 5)
	for i in 4:
		var sid: String = game.spells.order[i]
		game.spells.spells[sid].charge = 100.0
		game.spells.spells[sid].level = 3
	game.hour = 0.0
	game._apply_daylight(true)
	await _wait(0.6)
	await _shot("day-ready")

	var ach: Node = root.get_node("Achievements")
	game._on_achievement(ach.defs[0])
	await _wait(1.4)
	await _shot("day-ach")

	game.hour = 1.0
	game._apply_daylight(true)
	await _wait(0.3)
	await _shot("night-ach")

	game._clear_ach_toasts()
	game.hour = 0.0
	game._apply_daylight(true)
	root.size = Vector2i(720, 1600)
	await _wait(0.5)
	await _shot("tall-ready")

	quit(0)
