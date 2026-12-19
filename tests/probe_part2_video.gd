extends SceneTree
## Video of the improvements pack, part 2 (the visible ones) in the real game scene:
## sheen on the COMBO slab and the banner -> live achievement toasts (two at once, the third queued) -> phase III with
## the lotus joining new rows -> colour-blind palette switched on and off live (stones, spell cards) -> pause Powers
## screen with the run's relics (xN) and an active synergy -> stage won panel with its sheen.
## godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 -s tests/probe_part2_video.gd -- --fresh

var game


func _initialize() -> void:
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _run() -> void:
	root.gui_disable_input = true
	var g = game
	var st: Node = root.get_node("Settings")
	var ach: Node = root.get_node("Achievements")
	g.demo_reset(11, 4)
	await _frames(100)
	print("BEAT sheen at ", g.time)
	g._callout("COMBO", 5, Vector2(360, 900))
	await _frames(45)
	g._banner(tr("BANNER_PHASE") % g._roman(2))
	await _frames(55)
	print("BEAT achievements at ", g.time)
	for k in 3:
		g._on_achievement(ach.defs[k * 7])
		await _frames(6)
	await _frames(130)
	print("BEAT lotus at ", g.time)
	g.phase = 3
	g.board.types = 6
	for k in 3:
		g._pillar_raise()
		await _frames(14)
	await _frames(40)
	print("BEAT colorblind at ", g.time)
	g.spells.spells[g.spells.SPELL_ORDER[0]].charge = 100.0
	g.spells.spells[g.spells.SPELL_ORDER[1]].charge = 55.0
	g.spells.spells[g.spells.SPELL_ORDER[2]].charge = 80.0
	await _frames(30)
	st.set_value("colorblind", true)
	await _frames(70)
	st.set_value("colorblind", false)
	await _frames(40)
	print("BEAT powers at ", g.time)
	g.relics = ["papyrus_scroll", "was_scepter", "hourglass", "hourglass", "oil_lamp"]
	g._toggle_pause()
	await _frames(30)
	g._open_powers(g.pause_layer)
	await _frames(40)
	for sc in g.pause_layer.find_children("*", "ScrollContainer", true, false):
		var s := sc as ScrollContainer
		for k in 40:
			s.scroll_vertical += 30
			await process_frame
	await _frames(60)
	g._toggle_pause()
	await _frames(20)
	print("BEAT stage won at ", g.time)
	g.game_over = true
	g.board.running = false
	g.stage = Journey.stages()[1]
	g._show_stage_won(2, 180, false)
	await _frames(110)
	quit()
