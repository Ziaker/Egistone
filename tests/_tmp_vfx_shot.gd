extends SceneTree
## TEMP probe: stills of the mummy bandage throw at fixed p values.
## godot --path . -s res://tests/_tmp_vfx_shot.gd -- --out DIR

var game
var out_dir := "user://tmp_vfx/"


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	game = load("res://scripts/game_3d.gd").new("ra")
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("shot ", name)


func _run() -> void:
	await _wait(2.5)
	game.demo_reset(11, 8)
	game.relics = []
	game._recompute_relic_mods()
	game.mummy_interval = 1e9
	game.mummy_timer = 1e9
	await _wait(1.2)
	var board = game.board
	# pick an interior mummy cell with a valid right-hand partner
	var cell := Vector2i(-1, -1)
	var target := Vector2i(-1, -1)
	for r in range(7, 10):
		for c in range(1, board.COLS - 2):
			if board.grid[r][c] == null or board.grid[r][c + 1] == null:
				continue
			if board.grid[r][c].s != board.S.IDLE or board.grid[r][c + 1].s != board.S.IDLE:
				continue
			if board._swap_would_match(Vector2i(c, r), Vector2i(c + 1, r)):
				board.grid[r][c] = null
				continue
			cell = Vector2i(c, r)
			target = Vector2i(c + 1, r)
			break
		if cell.x >= 0:
			break
	if cell.x < 0:
		print("no cell")
		quit()
		return
	var m = board.new_block(0)
	m.sp = "mummy"
	m.s = board.S.IDLE
	m.fy = 0.0
	m.mummy_t = 0.0
	board.grid[cell.y][cell.x] = m
	print("mummy ", cell, " target ", target)
	await _wait(0.8)
	board.running = false
	var ps := [0.03, 0.08, 0.14, 0.20, 0.26, 0.30, 0.34, 0.38, 0.42, 0.48, 0.56, 0.70, 0.88, 0.97]
	for p in ps:
		m.mummy_t = 3.55 + float(p) * 0.45
		m.throw_armed = true
		m.mummy_target = target
		await _wait(0.06)
		await _shot("p_%03d" % int(round(float(p) * 100.0)))
	await _wait(0.5)
	quit()
