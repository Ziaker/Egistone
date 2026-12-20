extends SceneTree
## Temporary: renders naturally spawned gold blocks (sp = "gold") next to normal blocks for comparison.

func _initialize() -> void:
	root.gui_disable_input = true
	var game = load("res://scripts/game_3d.gd").new("anubis")
	root.add_child(game)
	_run.call_deferred(game)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _run(game) -> void:
	await _wait(0.35)
	game.probe_lock = true
	game.skip_intro()
	await _wait(0.6)
	game.demo_reset(11, 8)
	for r in range(0, 4):
		for c in 6:
			game.board.grid[r][c] = null
	for r in range(4, 12):
		for c in 6:
			game.board.grid[r][c] = game.board.new_block((r + c * 2) % 5)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.sand_timer = 1e9
	game.seal_timer = 1e9
	game.spells.next_upgrade_score = 100000000
	# row 6: normal ankh (col 2), gold ankh (col 3), wild scarab (col 4)
	var g = game.board.grid
	g[6][2] = game.board.new_block(3)
	g[6][3] = game.board.new_block(3); g[6][3].sp = "gold"
	g[6][4] = game.board.new_block(2); g[6][4].sp = "wild"
	g[7][2] = game.board.new_block(1); g[7][2].sp = "gold"
	g[7][3] = game.board.new_block(3); g[7][3].sp = "mummy"
	g[7][4] = game.board.new_block(4); g[7][4].sp = "gold"
	await _wait(1.2)
	print("GOLDREF done frames=", Engine.get_frames_drawn())
	quit(0)
