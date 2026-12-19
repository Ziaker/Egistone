extends SceneTree
## Records a real chain of 5 (4 types, seed 20, height 8, swap row 8 col 0) to check Ra's vocalization (chain >= 4).
## godot --path . --resolution 540x960 --write-movie out.avi --fixed-fps 30 -s tests/probe_ra_voice.gd
var game
var t0 := 0.0
func _initialize() -> void:
	game = load("res://scripts/game_3d.gd").new("ra")
	root.add_child(game)
	_run.call_deferred()
func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout
func _run() -> void:
	await _wait(2.0)
	game.probe_lock = true
	game.board.types = 4;
	game.demo_reset(20, 8)
	game.board.running = false
	game._showcase_caption("RA VOICE: CHAIN >= 4")
	game.board.chain_finished.connect(func(l): print("chain finished lvl ", l))
	game.board.blocks_cleared.connect(func(n, lvl, fp, _c, _s): print("t=%.2f cleared n=%d chain=%d voice_playing=%s" % [game.time, n, lvl, game.god_voice_player.playing]))
	await _wait(1.5)
	game.board.running = false   # deterministic: stepped by this probe at the fixed 1/30 s
	print("swap ok: ", game.board.try_swap(8, 0))
	var was := false
	for i in 600:
		await process_frame
		game.board.step(1.0 / 30.0)
		var pl: bool = game.god_voice_player.playing
		if pl != was:
			print("t=%.2f voice %s" % [game.time, "START" if pl else "END"])
			was = pl
	print("chain_peak=", game.chain_peak)
	await _wait(1.0)
	quit()
