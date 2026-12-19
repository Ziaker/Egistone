extends SceneTree
## Pillar options video (creator, 2026-12-18): one run of the real game per pillar, recorded with Movie Maker.
## godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 -s tests/probe_pillars_video.gd -- --fresh --pillar=NAME [--detail LOD]
## Timeline: intro, idle (the raise handle nudges), a drag up the raise rail (two raises), a second swipe up, release.

var game
var detail := ""


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--detail="):
			detail = a.trim_prefix("--detail=")
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	root.gui_disable_input = true
	if detail != "":
		root.get_node("Settings").set_value("gfx_detail", detail)
	var g = game
	g.demo_reset(11, 4)   # a low stack: the raises below never top it out
	await _frames(105)                 # intro and settle
	await _frames(60)                  # idle: the handle nudges, light climbs the rail
	# drag up the rail: the handle follows the finger, two raises
	g.right_pillar.set_meta("y0", 640.0)
	for k in 34:
		g.rp_y = lerpf(640.0, 500.0, minf(1.0, k / 30.0))
		if float(g.right_pillar.get_meta("y0")) - g.rp_y > 55.0:
			g.right_pillar.set_meta("y0", g.rp_y)
			g._pillar_raise()
		await process_frame
	g.right_pillar.set_meta("y0", -1.0)
	g.rp_y = -1.0
	await _frames(24)
	# second swipe up the rail: one more raise, then release
	g.right_pillar.set_meta("y0", 470.0)
	for k in 12:
		g.rp_y = lerpf(470.0, 400.0, minf(1.0, k / 8.0))
		if float(g.right_pillar.get_meta("y0")) - g.rp_y > 55.0:
			g.right_pillar.set_meta("y0", g.rp_y)
			g._pillar_raise()
		await process_frame
	g.right_pillar.set_meta("y0", -1.0)
	g.rp_y = -1.0
	await _frames(36)
	quit()
