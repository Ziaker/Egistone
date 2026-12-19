extends SceneTree
## Video of the coin block in the real game scene: a coin shows in the incoming row (from below) -> rises onto the
## board with the row -> idle glint -> a real swap matches it with its colour -> detonation (gold flash, sparkles,
## one gold ribbon per coin looping up to the counter under the score, slot-machine clinks) -> a second coin of
## another colour detonates in a vertical match -> the next coin coming up from below.
## godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 -s tests/probe_coin_video.gd -- --fresh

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
	var B = g.board
	var R: int = B.ROWS - 1
	g.demo_reset(11, 4)
	B.coin_every = 0
	await _frames(40)
	print("BEAT incoming coin at ", g.time)
	B.next_row[3] = 2
	B.next_coin_col = 3
	await _frames(60)
	g._pillar_raise()
	await _frames(70)
	print("BEAT coin on board at ", g.time)
	# a real swap: [2, 2, 4, coin(2)] -> swap columns 2 and 3 -> the coin completes the line of 2
	B.grid[R][0] = B.new_block(2)
	B.grid[R][1] = B.new_block(2)
	B.grid[R][2] = B.new_block(4)
	await _frames(40)
	B.try_swap(R, 2)
	await _frames(150)
	print("BEAT second coin at ", g.time, " counter ", g.coin_shown)
	# a second coin, another colour, matched vertically on column 5
	B.next_row[5] = 0
	B.next_coin_col = 5
	await _frames(30)
	g._pillar_raise()
	await _frames(40)
	B.grid[R - 1][5] = B.new_block(0)
	B.grid[R - 2][5] = B.new_block(0)
	B.grid[R - 1][4] = B.new_block(0)
	B.grid[R - 1][5] = B.new_block(3)
	await _frames(20)
	B.try_swap(R - 1, 4)
	await _frames(160)
	print("BEAT next coin from below at ", g.time, " counter ", g.coin_shown)
	B.next_row[1] = 5
	B.next_coin_col = 1
	await _frames(90)
	print("END counter ", g.coin_shown, " run_coins ", g.run_coins)
	quit()
