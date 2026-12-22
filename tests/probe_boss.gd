extends SceneTree
## Films a real boss fight (GDD §8.4): Ra's Trial against Anubis, played by a small bot with real press / drag / release.
## Every curse is cast once, in order, then the sequence that scares the boss, the last stand and the defeat scene.
## Movie: godot --path . --write-movie captures/boss/f.png --fixed-fps 30 -s res://tests/probe_boss.gd -- --fresh --out captures/boss
## `--part NAME` films one beat only: scorch, bind, doom, blue, scare, last, defeat.

const PARTS := ["enter", "scorch", "bind", "doom", "blue", "scare", "last", "defeat"]

var game
var out_dir := "user://probe_boss/"
var part := ""
var bot_wait := 0.0
var bot_on := false
var bot_gap := 1.6
var last_drag: Array = []


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
		if a[i] == "--part" and i + 1 < a.size():
			part = a[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	load("res://scripts/journey.gd").boss_trials = true   # by path: class names that need autoloads do not compile in the main script
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "ra_trial")
	game.probe_lock = true
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("shot %s frame=%d" % [name, Engine.get_process_frames()])


func _mark(name: String) -> void:
	print("mark %s frame=%d" % [name, Engine.get_process_frames()])


## One real move: grabs a block and drags it along its row to a cell where it makes a match.
func _move() -> bool:
	if game.board.any_clearing() or game.board._board_settling():
		return false
	var pair: Array = _pair()
	if pair.size() != 2:
		return false
	var b = game.board
	var from: Vector2 = b.cell_center(pair[0])
	b.press(from)
	b.drag(b.cell_center(pair[1]))
	last_drag = pair
	b.release()
	return true


func _pair() -> Array:
	var b = game.board
	for dist in range(1, Board.COLS):
		for r in range(0, Board.ROWS):
			for c in Board.COLS:
				for to in [c - dist, c + dist]:
					if to < 0 or to >= Board.COLS:
						continue
					var ok := true
					for k in range(mini(c, to), maxi(c, to)):
						ok = ok and b.can_swap(r, k) and b.grid[r][k] != null and b.grid[r][k + 1] != null
					if not ok:
						continue
					var keep: Array = b.grid[r].duplicate()
					var moved: Array = keep.duplicate()
					moved.insert(to, moved.pop_at(c))
					b.grid[r] = moved
					ok = not b.find_matches().is_empty()
					b.grid[r] = keep
					if ok:
						return [Vector2i(c, r), Vector2i(to, r)]
	return []


func _process(delta: float) -> bool:
	if bot_on and game.board.running:
		bot_wait -= delta
		if bot_wait <= 0.0 and _move():
			bot_wait = bot_gap
	return false


func _does(name: String) -> bool:
	return part == "" or part == name


func _curse(name: String) -> void:
	_mark("cast_" + name)
	game.boss_curse_t = 0.01
	# the fight draws its curses at random: leave only this one possible
	var all: Array = load("res://scripts/journey.gd").CURSES["anubis"]
	for i in 200:
		var st: int = game.board.rng.state
		game.boss_last_curse = all[(all.find(name) + 1) % all.size()]
		if game.boss.next_curse() == name:
			game.board.rng.state = st
			break
	await _wait(0.1)


func _run() -> void:
	await _wait(1.0)
	while game.intro_active:
		await _wait(0.05)
	_mark("enter")
	game.board.rise_speed = Board.CELL / 26.0
	await _wait(0.50)
	await _shot("01_entrada_a")
	await _wait(0.30)
	await _shot("01_entrada_b")
	await _wait(0.9)
	await _shot("02_frente_a_frente")
	game.boss_curse_t = 9.0
	if _does("scorch"):
		await _curse("scorch")
		await _wait(0.12)
		await _shot("03_icone_magia")
		await _wait(0.36)
		await _shot("04_cometas")
		await _wait(0.9)
		await _shot("05_queimando")
		await _wait(0.9)
		await _shot("06_queimando_fim")
		await _wait(0.35)
		await _shot("07_virou_metal")
		await _wait(1.2)
	if _does("bind"):
		await _curse("bind")
		await _wait(0.72)
		await _shot("08_enfaixando")
		await _wait(0.5)
		await _shot("09_enfaixada")
		var row := -1
		for r in Board.ROWS:
			for c in Board.COLS:
				if game.board.grid[r][c] != null and float(game.board.grid[r][c].bound) > 0.0:
					row = r
		if row >= 0:
			for i in 2:
				game.board.press(game.board.cell_center(Vector2i(2 + i, row)))
				game.board.release()
				await _wait(0.12)
				if i == 0:
					await _shot("10_recusa_toque")
				await _wait(0.4)
		await _wait(1.9)
		await _shot("11_linho_soltando")
		await _wait(0.8)
	if _does("doom"):
		await _curse("doom")
		await _wait(1.4)
		await _shot("12_brasas_vermelhas")
		await _wait(0.6)
		while not _move():
			await _wait(0.1)
		await _wait(0.35)
		await _shot("13_match_chama")
		await _wait(0.75)
		await _shot("14_mumias_vermelhas")
		await _wait(1.6)
	if _does("blue"):
		await _curse("blue")
		await _wait(0.95)
		await _shot("15_mumias_azuis_caindo")
		await _wait(1.1)
		await _shot("16_mumias_azuis")
		await _wait(1.0)
		await _shot("17_mumia_azul_troca")
		await _wait(1.6)
	if _does("scare"):
		game.boss.clear_curses()
		game.board.setup(23, 8)
		game.boss_curse_t = 10.0
		await _wait(0.4)
		_mark("scare")
		bot_gap = 0.25
		bot_on = true
		var n := 0
		while game.seq_level < 4 and n < 200:
			n += 1
			await _wait(0.05)
		await _wait(0.3)
		await _shot("18_sequencia_perigo")
		bot_on = false
		await _wait(2.0)
	if _does("last") or _does("defeat"):
		_mark("last")
		game.boss.clear_curses()
		game.board.setup(41, 8)
		game.boss_curse_t = 10.0
		game.score = 3650
		await _wait(1.3)
		await _shot("19_ultimos_10")
		await _wait(0.8)
		game.score = 3990
		while not _move():
			await _wait(0.1)
		while not game.boss.defeated:
			await _wait(0.02)
		_mark("defeat")
		for rec in [[0.30, "20_final_encontro"], [0.42, "21_final_recuo"], [0.23, "22_final_investida"], [0.10, "23_final_impacto"],
				[0.16, "24_final_pedacos"], [0.25, "25_final_pedacos2"], [0.45, "26_final_vitoria"]]:
			await _wait(rec[0])
			await _shot(rec[1])
		await _wait(2.2)
		await _shot("27_resultado")
		await _wait(0.6)
	_mark("end")
	quit()
