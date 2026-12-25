extends SceneTree
## Stills of the goal of a Journey stage: ribbon with the 3-2-1, goal card (day / night), pause sheet.
## godot --path . --resolution 720x1280 -s res://tests/probe_stage_goal.gd -- --fresh --countdown --out DIR [--only ra_1,ra_2] [--lang en] [--text 2]
## Film: gd.py movie with `--film phase|stages`.

const STAGES := ["ra_1", "ra_2", "anubis_2", "ra_3", "ra_trial", "boss", "sym_2", "sym_3", "sym_4", "sym_5"]

var game
var out_dir := "user://goal/"
var only: PackedStringArray = []
var bot_wait := 0.6
var bot := false


func _arg(name: String, def := "") -> String:
	var a := OS.get_cmdline_user_args()
	var i := a.find(name)
	return a[i + 1] if i >= 0 and i + 1 < a.size() else def


func _initialize() -> void:
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("shot ", name)


func _open(id: String, score := 0) -> void:
	if game != null:
		game.free()
	var J = load("res://scripts/journey.gd")
	J.boss_trials = id == "boss"
	var god := "anubis" if id.begins_with("anubis") else "ra"
	game = load("res://scripts/game_3d.gd").new(god, false, {}, "" if id == "" else ("ra_trial" if id == "boss" else ("ra_2" if id.begins_with("sym") else id)))
	game.probe_lock = true
	if id.begins_with("sym"):
		game.stage = game.stage.duplicate(true)
		game.stage.goal.symbol = int(id.right(1))
	game.score = score
	root.add_child(game)


func _run() -> void:
	await process_frame
	root.get_node("Settings").set_value("text_size", int(_arg("--text", "0")))
	root.get_node("Locale").apply(_arg("--lang", "pt_BR"))
	out_dir = _arg("--out", out_dir)
	DirAccess.make_dir_recursive_absolute(out_dir)
	seed(7)
	match _arg("--film"):
		"phase":
			await _film_phase()
		"stages":
			await _film_stages()
		_:
			await _stills()
	quit()


func _progress(g: Dictionary) -> void:
	match String(g.type):
		"score", "boss":
			game.score = int(g.target) * 3 / 5
			game.shown_score = game.score
		"symbol":
			game.stage_symbols = 7
		"chains":
			game.chains_made = 1
		"survive":
			game.run_time = 23.0


func _stills() -> void:
	var want := _arg("--only")
	for id in STAGES:
		if want != "" and not (id in want.split(",")):
			continue
		_open(id)
		await _wait(3.4)
		if not id.begins_with("sym"):
			await _shot(id + "_1_faixa")
		while game.intro_active or game.counting:
			await _wait(0.1)
		await _wait(0.8)
		_progress(game.stage.goal)
		await _wait(1.6)
		await _shot(id + "_2_dia")
		if id.begins_with("sym"):
			continue
		game.hour = 1.0
		await _wait(0.4)
		await _shot(id + "_3_noite")
		game._toggle_pause()
		game.pause_layer.finish()
		await _wait(1.6)
		await _shot(id + "_4_pausa")


## A bot that only makes real moves of the player.
func _process(delta: float) -> bool:
	if bot and game != null and game.board.running and not game.paused:
		bot_wait -= delta / maxf(0.05, Engine.time_scale)
		if bot_wait <= 0.0 and not game.board.any_clearing() and not game.board._board_settling():
			var p: Array = _pair()
			if p.size() == 2:
				game.board.press(game.board.cell_center(p[0]))
				game.board.drag(game.board.cell_center(p[1]))
				game.board.release()
				bot_wait = 0.55
			else:
				game.board.raise_now()   # nothing to match next to each other: the player calls a row
				bot_wait = 0.3
	return false


## The stones of the goal first, like a player who read it.
func _pair() -> Array:
	var b = game.board
	var want := int(game.stage.goal.get("symbol", -1)) if not game.stage.is_empty() else -1
	for r in b.ROWS:
		for c in b.COLS - 1:
			if want < 0 or not b.can_swap(r, c) or b.grid[r][c] == null or b.grid[r][c + 1] == null:
				continue
			var x = b.grid[r][c]
			b.grid[r][c] = b.grid[r][c + 1]
			b.grid[r][c + 1] = x
			var hit: Dictionary = b.find_matches()
			var good := false
			for p in hit:
				good = good or b.grid[p.y][p.x].t == want
			b.grid[r][c + 1] = b.grid[r][c]
			b.grid[r][c] = x
			if good:
				return [Vector2i(c, r), Vector2i(c + 1, r)]
	return game._find_hint_pair()


func _film_phase() -> void:
	_open("", 2380)
	game.apep_timer = 1e9
	while game.intro_active:
		await _wait(0.05)
	bot = true
	while game.phase < 2:
		await _wait(0.02)
	print("mark phase ", Engine.get_process_frames())
	while not game.choosing_upgrade:
		await _wait(0.02)
	print("mark choice ", Engine.get_process_frames())
	bot = false
	await _wait(3.2)
	(game.upgrade_layer if game.upgrade_layer != null else game.relic_layer).choose(1)
	while game.choosing_upgrade:
		await _wait(0.05)
	bot = true
	await _wait(2.5)
	bot = false


func _film_stages() -> void:
	for id in ["ra_2", "ra_3"]:
		_open(id)
		if id == "ra_2":
			# two suns next to a third one, twice: the card is seen counting
			for row in [[10, [0, 0, 1, 0, 2, 3]], [8, [4, 0, 3, 0, 0, 2]]]:
				for c in 6:
					game.board.grid[row[0]][c].t = row[1][c]
		bot = true
		while game.intro_active or game.counting:
			await _wait(0.05)
		print("mark start ", id, " ", Engine.get_process_frames())
		await _wait(4.5)
		bot = false
