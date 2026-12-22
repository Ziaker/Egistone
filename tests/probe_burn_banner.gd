extends "res://tests/probe_boss.gd"
## Films the banner of the blue mummies burning with the blue fire of Anubis (creator, 2026-12-22): in a real fight, he casts
## the curse, the banner opens and burns up while a bot plays.
## Movie: godot --path . --write-movie captures/burn/f.avi --fixed-fps 30 -s res://tests/probe_burn_banner.gd -- --fresh
## Stills instead: --stills DIR [--lang en] [--reduced]: one frame every 0.1 s of the banner alone, no movie

var stills := ""


func _initialize() -> void:
	seed(5)
	super()


func _run() -> void:
	await process_frame   # the autoloads have read the save by now
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--stills" and i + 1 < a.size():
			stills = a[i + 1]
			out_dir = stills
			DirAccess.make_dir_recursive_absolute(stills)
		if a[i] == "--lang" and i + 1 < a.size():
			root.get_node("Locale").apply(a[i + 1])
	root.get_node("Settings").values["reduce_motion"] = "on" if a.has("--reduced") else "off"
	await _wait(1.0)
	while game.intro_active:
		await _wait(0.05)
	await _wait(1.7)
	game.boss_curse_t = 7.0
	if stills != "":
		game._banner(TranslationServer.translate("BANNER_BLUE_MUMMY_ATTACK"), "mummyblue")
		for i in 30:
			await _shot("s%02d" % i)
			await process_frame
			await process_frame
		quit()
		return
	bot_gap = 1.3
	bot_wait = 0.4
	bot_on = true
	await _wait(1.2)
	await _curse("blue")
	while game.callouts.find_children("*", "Label", true, false).is_empty() or game.banner_fire <= 0.0:
		await process_frame
	_mark("banner")
	await _wait(5.5)
	_mark("end")
	quit()
