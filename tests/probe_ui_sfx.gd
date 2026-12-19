extends SceneTree
## Records the nine sounds in a real run with music + SFX (Movie Maker keeps the audio):
## godot --path . --resolution 540x960 --write-movie out.avi --fixed-fps 30 -s tests/probe_ui_sfx.gd [-- --mute-sfx]
var game
var frames := 0
var log_lines: Array = []
func _initialize() -> void:
	game = load("res://scripts/game_3d.gd").new("ra")
	root.add_child(game)
	_run.call_deferred()
func _process(_d: float) -> bool:
	frames += 1
	return false
func t() -> float:
	return frames / 30.0
func mark(label: String) -> void:
	print("T=%.2f %s" % [t(), label])
func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout
func _btn(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	return e
func _motion(pos: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	return e
func _run() -> void:
	var settings = root.get_node("Settings")
	if "--mute-sfx" in OS.get_cmdline_user_args():
		settings.set_value("volume_sfx", 0.0)
		settings.set_value("volume_music", 0.0)   # music off too, so silence proves nothing leaks outside the SFX bus
		mark("SFX + MUSIC MUTED")
	await _wait(2.0)
	game.probe_lock = true
	game.board.types = 4
	game.demo_reset(20, 8)
	game.board.running = false
	game._showcase_caption("NINE SOUNDS")
	var sp = game.spells
	await _wait(1.0)
	# 1+4: real chain x5 (falcon at chain 4, ChainEnd after the falcon), full charge from the clears
	sp.spells.sun_beam.charge = 85.0
	sp.spells.sun_beam.charge = 85.0
	mark("swap -> chain x5")
	game.board.try_swap(8, 0)
	for i in 150:
		await process_frame
		game.board.step(1.0 / 30.0)
	mark("sun_beam charge=%.0f" % sp.spells.sun_beam.charge)
	await _wait(0.6)
	# the chain pushed the score into Phase II: close the relic offer so the gesture tests below run on the board
	if game.choosing_upgrade:
		game.hud.get_child(game.hud.get_child_count() - 1).queue_free()
		game.choosing_upgrade = false
		game.relic_offers_pending = 0
		game.board.running = false
		mark("relic offer dismissed")
	await _wait(0.8)
	# 2+3: drawing gesture, interrupted by the aim timeout, then the cooldown completes
	sp.spells.line_cut.charge = 100.0
	await _wait(0.5)
	game._begin_spell_aim("line_cut")
	sp.aim_time_left = 1.2
	sp.ink_budget = 99.0
	mark("gesture start")
	game._on_aim_input(_btn(Vector2(200, 700), true))
	for i in 40:
		await process_frame
		game._on_aim_input(_motion(Vector2(200 + 9 * i, 700 - 4 * i)))
	mark("gesture (still moving) ...")
	await _wait(1.0)
	mark("aim failed -> cooldown")
	sp.spells.line_cut.cooldown = 1.0
	await _wait(1.8)
	# a normal stroke: release keeps its tail
	sp.spells.line_cut.charge = 100.0
	game._begin_spell_aim("line_cut")
	sp.ink_budget = 99.0
	sp.strokes_allowed = 9
	game._on_aim_input(_btn(Vector2(200, 760), true))
	mark("stroke 2 start")
	for i in 30:
		await process_frame
		game._on_aim_input(_motion(Vector2(200 + 10 * i, 760)))
	game._on_aim_input(_btn(Vector2(500, 760), false))
	mark("stroke 2 release")
	await _wait(1.2)
	game._end_aim_ui()
	# 5: upgrade cards
	mark("cards")
	game._open_upgrade_modal(["line_cut", "sun_beam", "divine_light"])
	await _wait(2.4)
	game.upgrade_layer.queue_free()
	game.upgrade_layer = null
	game.choosing_upgrade = false
	await _wait(0.6)
	# 6: pause, 8: settings, 9: controls, 7: resume
	mark("pause")
	game._toggle_pause()
	await _wait(1.6)
	mark("settings")
	game._open_quick_settings(game.pause_layer)
	await _wait(2.6)
	var sl: HSlider = _find(game.pause_layer, "HSlider")
	mark("slider steps")
	for v in [0.5, 0.55, 0.6, 0.65, 0.7, 0.75]:
		sl.value = v
		await _wait(0.07)
	mark("rapid drag")
	for k in 30:
		sl.value = 0.5 + 0.25 * (0.5 + 0.5 * sin(k * 1.3))
		await process_frame
	await _wait(0.8)
	mark("resume")
	game._toggle_pause()
	await _wait(1.5)
	print("plays: ", UiSfx.plays)
	quit()
func _find(n: Node, cls: String) -> Node:
	if n.get_class() == cls:
		return n
	for c in n.get_children():
		var r := _find(c, cls)
		if r != null:
			return r
	return null
