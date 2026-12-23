extends SceneTree
## Films the rewarded ads of an Endless run (2026-12-22): the stack falls, the continue, play goes on, the second fall, the
## final poster and the gold once more. All through the game's own functions; only the stack is laid out by hand.
##   --shots DIR   no film: stills of the offer, the final posters, the achievements screen and the Settings row
##   --lang en; --text 2 (index of the size); --reduced; --god anubis
## Movie: python gd.py movie meta res://tests/probe_rewards.gd out/meta/continuar_e_dobrar.mp4 --frames 1200

var game
var shots := ""
var god := "ra"


func _initialize() -> void:
	seed(5)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _mark(n: String) -> void:
	print("RESULT mark %s %.2f" % [n, Engine.get_process_frames() / 30.0])


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(shots.path_join(n + ".png"))


## Rows without a match from `top` down.
func _pile(top: int) -> void:
	for r in game.board.ROWS:
		for c in game.board.COLS:
			game.board.grid[r][c] = game.board.new_block((c * 2 + r + (r / 2) * 2) % 5) if r >= top else null


func _press(key: String) -> void:
	for b in game.results.find_children("*", "Button", true, false):
		if b.text == TranslationServer.translate(key) and not b.is_queued_for_deletion():
			b.pressed.emit()
			return
	print("FAIL no button ", key)


func _open(points: int, phase: int) -> void:
	if game != null:
		game.queue_free()
		await process_frame
	game = load("res://scripts/game_3d.gd").new(god, false, {}, "")
	root.add_child(game)
	await _wait(0.5)
	game.skip_intro()
	await _wait(0.3)
	game.score = points
	game.shown_score = float(points)
	game.phase = phase
	game.hour = root.get_node("Data").sky_hour_for_phase(phase)
	game.chain_peak = 5
	game.chain_gold = 24
	game.board.types = 6
	game._apply_rise()
	for t in ["apep_timer", "mummy_timer", "sand_timer", "seal_timer", "ink_timer", "metal_timer"]:
		game.set(t, 900.0)


func _run() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var settings = root.get_node("Settings")
	var save = root.get_node("Save")
	root.get_node("Locale").apply("pt_BR")
	for i in a.size():
		match a[i]:
			"--shots":
				shots = a[i + 1]
				DirAccess.make_dir_recursive_absolute(shots)
			"--lang":
				root.get_node("Locale").apply(a[i + 1])
			"--text":
				settings.values["text_size"] = int(a[i + 1])
			"--god":
				god = a[i + 1]
	settings.values["reduce_motion"] = "on" if a.has("--reduced") else "off"
	save.best = 48200
	if shots != "":
		await _stills()
	else:
		await _film()
	quit()


func _film() -> void:
	await _open(31480, 6)
	_pile(1)
	game.board.rise_offset = 40.0
	game.board.rise_pause = 0.0
	_mark("play")
	while not game.game_over:
		await process_frame
	_mark("offer")
	await _wait(4.0)
	_press("CONTINUE_AD")
	_mark("ad")
	while game.game_over:
		await process_frame
	_mark("back")
	await _wait(2.0)
	for i in 3:
		for r in range(4, game.board.ROWS):
			var done := false
			for c in game.board.COLS - 1:
				if game.board._swap_would_match(Vector2i(c, r), Vector2i(c + 1, r)) and game.board.try_swap(r, c):
					done = true
					break
			if done:
				break
		await _wait(1.3)
	_mark("second pile")
	game.board.rise_pause = 0.0
	game.board.rise_speed = 260.0      # the rest of the climb, in a hurry: the film is about what comes after
	while not game.game_over:
		await process_frame
	_mark("second fall")
	while game.results == null:
		await process_frame
	_mark("final")
	await _wait(5.0)
	_press("DOUBLE_GOLD_AD")
	_mark("double")
	while not game.gold_doubled:
		await process_frame
	_mark("paid")
	await _wait(3.5)
	_mark("end")


func _stills() -> void:
	await _open(31480, 6)
	_pile(0)
	game._on_topped_out()
	await _wait(3.4)
	await _shot("oferta")
	_press("CONTINUE_GIVE_UP")
	while game.results == null:
		await process_frame
	await _wait(5.2)
	await _shot("final")
	_press("DOUBLE_GOLD_AD")
	while not game.gold_doubled:
		await process_frame
	await _wait(2.2)
	await _shot("final_dobrado")
	game.queue_free()
	await process_frame
	var save = root.get_node("Save")
	save.stats.merge({"score_best_endless_ra": 31480, "chain_best_ra": 5, "chain_best_anubis": 3, "phase_best_ra": 6, "score_total": 90000, "cleared_sun": 800,
		"combo_best_ra": 7, "runs": 14, "gold_total": 1500}, true)
	root.get_node("Achievements").check()
	var menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await _wait(1.0)
	menu.open("achievements")
	await _wait(2.6)
	await _shot("conquistas")
	menu.ach_filter = "chain"
	menu._show(menu._build_achievements(), false)
	await _wait(2.4)
	await _shot("conquistas_chain")
	menu.open("settings")
	await _wait(2.0)
	var row: Control = null
	for l in menu.screen.find_children("*", "Label", true, false):
		if l.text == TranslationServer.translate("SET_PILLAR_STYLE"):
			row = l
	if row == null:
		print("FAIL no pillar row")
	else:
		var sc: ScrollContainer = menu.screen.find_children("*", "ScrollContainer", true, false)[0]
		sc.scroll_vertical = int(row.global_position.y - sc.global_position.y - 240.0)
	await _wait(0.6)
	await _shot("config_pilares")
