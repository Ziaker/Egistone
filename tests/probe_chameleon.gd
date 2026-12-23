extends SceneTree
## Films the chameleon block in the real game, in Portuguese.
## --part game     : card, countdown, banner, fall, a tap, the three changes and the end, with real press / drag / release (20 s)
## --part options  : the three coats of scales (A, B, C) one after another, the same 8 s scene each (cut side by side afterwards)
## --part banner   : the singular banner alone; --reduced turns "reduce motion" on
## --part sounds   : a short scene with the four sound moments; --kit DIR/b plays DIR/b_*.wav instead of the kit in the game
## --night films it under the night sky
## Movie: godot --path . --write-movie out.avi --fixed-fps 30 -s res://tests/probe_chameleon.gd -- --fresh --part game

const SEG := 8.0

var game
var part := "game"
var B


func _initialize() -> void:
	seed(4)
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--part" and i + 1 < a.size():
			part = a[i + 1]
	game = load("res://scripts/game_3d.gd").new("ra")
	game.probe_lock = true
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _mark(name: String) -> void:
	print("BEAT %-12s frame %d" % [name, Engine.get_process_frames()])


func _run() -> void:
	await process_frame
	root.get_node("Locale").apply("pt_BR")
	root.get_node("Settings").values["reduce_motion"] = "on" if OS.get_cmdline_user_args().has("--reduced") else "off"
	root.gui_disable_input = true
	game.skip_intro()
	B = game.board
	for mp in game.music_players:
		mp.volume_db = -60.0
	var args := OS.get_cmdline_user_args()
	if args.has("--kit"):
		for p in ["wave", "change", "tap", "end"]:
			game.sfx["chameleon_" + p] = AudioStreamWAV.load_from_file("%s_%s.wav" % [args[args.find("--kit") + 1], p])
	B.chameleon_changed.connect(func(c, f, t, m): print("BEAT change %d at %s: %d -> %d  frame %d" % [m, c, f, t, Engine.get_process_frames()]))
	B.chameleon_cleared.connect(func(c, w): print("BEAT end %s %s  frame %d" % [c, w, Engine.get_process_frames()]))
	match part:
		"options":
			for i in 3:
				game.chameleon_fx.set_look(i)
				_mark("look %d" % i)
				await _segment()
		"sounds":
			await _sounds()
		"banner":
			game.demo_reset(11, 6)
			await _wait(0.5)
			game._banner(TranslationServer.translate("BANNER_CHAMELEON_ATTACK"), "chameleonwave")
			game._sfx("chameleon_wave", 1.0, -2.0)
			await _wait(2.8)
		_:
			await _film()
	_mark("quit")
	quit()


## Rows from the bottom up, "3 " symbol 3, "3k" chameleon of symbol 3 (digit after k = changes made), ".." empty.
func _board(rows: Array) -> void:
	game.demo_reset(11, 4)
	if OS.get_cmdline_user_args().has("--night"):
		game.hour = 1.0
		game._apply_daylight(true)
	game.last_move = game.time + 1e6   # no idle hint
	for r in B.ROWS:
		for c in B.COLS:
			B.grid[r][c] = null
	for i in rows.size():
		var cells: PackedStringArray = String(rows[i]).split(" ", false)
		for c in B.COLS:
			if cells[c] == "..":
				continue
			var b = B.new_block(int(cells[c][0]))
			if cells[c].length() > 1:
				b.sp = "chameleon"
				b.hits = int(cells[c].substr(2)) if cells[c].length() > 2 else 0
			B.grid[B.ROWS - 1 - i][c] = b
	if not B.find_matches().is_empty():
		print("FAIL the scripted board starts with a match")


## Seeds the board so that the next `n`-way symbol draw of the chameleon at `cell` gives `want`.
func _next_symbol(cell: Vector2i, now_t: int, want: int) -> void:
	var b = B.grid[cell.y][cell.x]
	var keep: int = b.t
	b.t = now_t
	for s in 400:
		B.rng.seed = s
		if B._chameleon_symbol(cell) == want:
			B.rng.seed = s
			break
	b.t = keep


func _drag(from: Vector2i, to_col: int, dur := 0.30) -> void:
	var a: Vector2 = B.cell_center(from)
	var b: Vector2 = B.cell_center(Vector2i(to_col, from.y))
	B.press(a)
	await _wait(0.12)
	for i in 8:
		B.drag(a.lerp(b, float(i + 1) / 8.0))
		await _wait(dur / 8.0)
	await _wait(0.05)
	B.release()


func _segment() -> void:
	# all six symbols whole, then the same block with 0, 1, 2 and 3 changes made
	_board(["0 3 1 4 2 1", "0k 1k 2k 3k 4k 5k", "3 0 4 1 0 3", "2k0 3k1 4k2 2k3 5k2 0k3"])
	await _wait(2.6)
	# a match changes it, then a tap spends it
	_board(["0 3 1 4 2 1", "4 0 3 1 0 3", "2 2 4 2k 1 0"])
	await _wait(0.5)
	_next_symbol(Vector2i(3, 9), 2, 0)
	await _drag(Vector2i(3, 9), 2)
	await _wait(1.9)
	B.press(B.cell_center(_find()))
	await _wait(0.06)
	B.release()
	await _wait(1.2)
	# the end
	_board(["0 3 1 4 2 1", "4 0 3 1 0 3", "2 2 4 2k3 1 0"])
	await _wait(0.4)
	await _drag(Vector2i(3, 9), 2)
	await _wait(1.9)


## Wave, change, tap, end, with the stones of the options scene.
func _sounds() -> void:
	_board(["0 3 1 4 2 1", "4 0 3 1 0 3", "2 2 4 2k 1 0"])
	await _wait(0.4)
	_mark("wave")
	game._banner(TranslationServer.translate("BANNER_CHAMELEON_ATTACK"), "chameleonwave")
	game._sfx("chameleon_wave", 1.0, -2.0)
	await _wait(2.6)
	_next_symbol(Vector2i(3, 9), 2, 0)
	_mark("change")
	await _drag(Vector2i(3, 9), 2)
	await _wait(1.7)
	_mark("tap")
	B.press(B.cell_center(_find()))
	await _wait(0.06)
	B.release()
	await _wait(1.2)
	_board(["0 3 1 4 2 1", "4 0 3 1 0 3", "2 2 4 2k3 1 0"])
	await _wait(0.4)
	_mark("end")
	await _drag(Vector2i(3, 9), 2)
	await _wait(1.8)


func _find() -> Vector2i:
	for r in B.ROWS:
		for c in B.COLS:
			var b = B.grid[r][c]
			if b != null and b.sp == "chameleon":
				return Vector2i(c, r)
	return Vector2i(-1, -1)


func _film() -> void:
	_board(["0 3 1 4 0 3", "4 0 3 1 2 1", "3 2 0 4 4 0", "4 2 3 0 1 4", "1 1 0 .. 3 3"])
	game.time = 40.0
	game.last_move = 1e6
	game.phase = 7
	game.chameleon_next_count = 2
	game.chameleon_timer = 3.6
	_mark("card")
	await _wait(3.4)
	# the wave draws columns 3 and 5 and the symbols 1 and 0
	for s in 20000:
		B.rng.seed = s
		var c1: int = B.rng.randi_range(0, 5)
		B.rng.randi()   # placeholder for the block seed, checked below
		if c1 != 3:
			continue
		B.rng.seed = s
		var keep: Array = B.grid.duplicate(true)
		B.drop_chameleon(2)
		var ok: bool = B.grid[7][3] != null and B.grid[7][3].t == 1 and B.grid[6][5] != null and B.grid[6][5].t == 0
		for r in B.ROWS:
			B.grid[r] = keep[r]
		if ok:
			B.rng.seed = s
			print("BEAT seed ", s)
			break
	while B.chameleon_count() == 0:
		await process_frame
	_mark("fall")
	await _wait(2.6)
	game.chameleon_timer = 1e9
	_mark("tap")
	B.press(B.cell_center(Vector2i(5, 6)))
	await _wait(0.06)
	B.release()
	await _wait(1.5)
	_next_symbol(Vector2i(3, 7), 1, 3)
	await _drag(Vector2i(3, 7), 2)
	await _wait(2.1)
	_next_symbol(Vector2i(2, 7), 3, 2)
	await _drag(Vector2i(2, 7), 3)
	await _wait(2.1)
	_next_symbol(Vector2i(3, 7), 2, 4)
	await _drag(Vector2i(3, 7), 1, 0.45)
	await _wait(2.3)
	await _drag(Vector2i(1, 9), 2)
	await _wait(2.2)
