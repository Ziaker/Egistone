extends "res://tests/probe_vs_hud.gd"
## Films Ra as a boss (GDD §8.4), in Portuguese, with real press / drag / release.
##   --mode curses    Anubis's Trial: each curse of Ra once, from the timer to the effect, and the way out of each one
##   --mode endless   the end of phase 9: relic, spell upgrade, the stop of the Feira do Nilo (only its gate), then Ra comes in
##   --mode stills    the peak of each curse, PNG in --out
## Movie: godot --path . --write-movie captures/ra.avi --fixed-fps 30 -s res://tests/probe_boss_ra.gd -- --fresh --mode curses

const CURSE_ORDER := ["zenith", "eye", "sunrise", "falcon"]


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	mode = "curses"
	for i in a.size():
		if a[i] == "--mode" and i + 1 < a.size():
			mode = a[i + 1]
		if a[i] == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	TranslationServer.set_locale("pt_BR")
	load("res://scripts/journey.gd").boss_trials = true
	game = load("res://scripts/game_3d.gd").new("anubis", false, {}, "" if mode == "endless" else "anubis_trial")
	game.probe_lock = true
	root.add_child(game)
	(func() -> void:
		TranslationServer.set_locale("pt_BR")
		if mode == "endless":
			await _endless()
		else:
			await _curses()
		_mark("end")
		quit()).call_deferred()


func _still(name: String) -> void:
	if mode == "stills":
		await _shot(name)


## The clock of the fight reached the cast: this curse comes instead of a random one.
func _next(curse: String) -> void:
	while game.boss_curse_t > 0.05:
		await process_frame
	_mark("cast_" + curse)
	game.boss_curse_t = game.boss.CURSE_EVERY
	game.boss.cast(curse)


## A swap that matches nothing, from the top of the stack.
func _wrong() -> void:
	var b = game.board
	for r in range(4, 12):
		for c in [2, 3, 1, 4, 0]:
			if b.grid[r][c] == null or b.grid[r][c + 1] == null or not b.can_swap(r, c) or String(b.grid[r][c].sp) != "" or String(b.grid[r][c + 1].sp) != "":
				continue
			var x = b.grid[r][c]
			var y = b.grid[r][c + 1]
			b.grid[r][c] = y
			b.grid[r][c + 1] = x
			var hit: bool = not b.find_matches().is_empty()
			b.grid[r][c] = x
			b.grid[r][c + 1] = y
			if hit:
				continue
			b.press(b.cell_center(Vector2i(c, r)))
			b.drag(b.cell_center(Vector2i(c + 1, r)))
			b.release()
			return


## Carries the lowest marked stone out of the light.
func _rescue() -> void:
	var b = game.board
	var c: int = b.zenith_col
	for r in range(11, -1, -1):
		if c >= 0 and b.grid[r][c] != null and bool(b.grid[r][c].lit):
			for to in [c - 1, c + 1]:
				if to >= 0 and to < 6 and b.can_swap(r, mini(c, to)):
					b.press(b.cell_center(Vector2i(c, r)))
					b.drag(b.cell_center(Vector2i(to, r)))
					b.release()
					return


func _curses() -> void:
	game.skip_intro()
	game.board.setup(23, 7)
	await _entered()
	game.boss_curse_t = 2.0
	game.board.rise_speed = 80.0 / 26.0
	bot_gap = 1.5
	bot_wait = 1.2
	bot_on = true
	await _still("00_calmo")
	await _next("zenith")
	bot_on = false
	await _wait(0.62)
	await _still("01_zenite_cometa")
	await _wait(1.2)
	await _still("02_zenite_aviso")
	_rescue()
	await _wait(0.62)
	await _still("03_zenite_aviso_fim")
	while game.board.zenith_col >= 0:
		await process_frame
	await _still("04_zenite_raio")
	await _wait(0.25)
	await _still("05_zenite_areia")
	await _wait(0.5)
	bot_on = true
	await _next("eye")
	bot_on = false
	while game.board.eye_left <= 0.0:
		await process_frame
	await _wait(0.6)
	await _still("06_olho_aberto")
	_wrong()
	while game.board.eye_rocks < 1:
		await process_frame
	await _still("07_olho_golpe")
	await _wait(0.13)
	await _still("08_olho_pedra")
	await _wait(0.8)
	_wrong()
	await _wait(0.9)
	bot_on = true      # a match under the Eye costs nothing
	await _wait(0.4)
	await _still("09_olho_match")
	await _next("sunrise")
	bot_on = false
	while game.board.sunrise_t <= 0.0:
		await process_frame
	await _wait(0.75)
	await _still("10_sol_nascendo")
	await _wait(0.65)
	await _still("11_sol_cheio")
	while game.board.sunrise_t > 0.0 or game.board.sunrise_wait > 0.0:
		await process_frame
	await _still("12_sol_empurra")
	await _wait(0.15)
	await _still("13_sol_subiu")
	bot_on = true
	var best: String = game.spells.order[1]
	while game.boss_curse_t > 0.6:
		await process_frame
	game.spells.spells[best].charge = 92.0
	await _next("falcon")
	while not is_instance_valid(game.boss.ra.flyer) or not game.boss.ra.flyer.has_method("over_board"):
		await process_frame
	var bird = game.boss.ra.flyer
	for q in [[0.35, "14_falcao_abre"], [0.75, "15_falcao_mergulha"], [1.0, "16_falcao_chega"], [1.23, "17_falcao_golpe"], [1.55, "18_falcao_volta"]]:
		while is_instance_valid(bird) and bird.t < float(q[0]):
			await process_frame
		await _still(q[1])
	await _wait(1.6)


func _pick_card(kind: String) -> void:
	while game.upgrade_layer == null and game.relic_layer == null:
		await process_frame
	var cards = game.upgrade_layer if game.upgrade_layer != null else game.relic_layer
	while not cards.can_pick():
		await process_frame
	await _wait(0.35)
	_mark("pick_" + kind)
	cards.choose(0)
	await _wait(1.0)


func _endless() -> void:
	game.skip_intro()
	game.board.setup(23, 7)
	await _entered()
	game.phase = 9
	game.board.types = 6
	game.score = load("res://scripts/data.gd").phase_start_points(10) - 20
	game.shown_score = float(game.score)
	game.board.rise_speed = 80.0 / 26.0
	bot_gap = 1.0
	bot_wait = 0.8
	bot_on = true
	while game.phase < 10:
		await process_frame
	_mark("phase_10")
	bot_on = false
	while game.boss == null:
		await process_frame
		if game.choosing_upgrade:
			await _pick_card("card")
	_mark("enter")
	bot_wait = 1.6
	bot_on = true
	game.boss_curse_t = 4.0
	await _next("zenith")
	bot_on = false
	await _wait(3.6)
