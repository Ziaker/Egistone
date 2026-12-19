extends SceneTree
## Short in-game audition clip for the coin payout sounds (A/B/C) and the coin block's own sparkles:
## incoming coin rises from below -> sits on the board with idle glints/sparkles -> a real swap completes the
## line with the coin -> detonation (flare/ring/sparkles) -> one streak per coin -> counter climbs with clinks.
## Record (PNG frames + WAV, Movie Maker keeps the real audio):
##   godot --path . --write-movie captures/coin_sfx/A/f.png --fixed-fps 30 \
##     -s res://tests/probe_coin_sfx_video.gd -- --fresh --coin-sfx=a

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
	B.next_row[3] = 2
	B.next_coin_col = 3
	await _frames(60)
	g._pillar_raise()
	await _frames(70)
	# a real swap: [2, 2, 4, coin(2)] -> swap columns 2 and 3 -> the coin completes the line of 2
	B.grid[R][0] = B.new_block(2)
	B.grid[R][1] = B.new_block(2)
	B.grid[R][2] = B.new_block(4)
	await _frames(40)
	print("BEAT swap at ", g.time)
	B.try_swap(R, 2)
	await _frames(200)
	print("END counter ", g.coin_shown, " run_coins ", g.run_coins)
	quit()
