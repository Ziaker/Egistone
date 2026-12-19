extends SceneTree
## Prints of every scene of the game (pt_BR, real UI): menu screens + the 3D run (entrance, board, match/chain,
## powers aiming, relic/upgrade modals, pause + sub-screens, phase/Apep/red-mummy banners and blocks, game over,
## Journey stage play / cleared / lost). Saves 720x1280 PNGs (the viewport's real size) into --out DIR.
## Run with the window override temporarily at 720x1280 (helper capture_scenes.ps1):
##   godot --path . --resolution 720x1280 -s tests/probe_scenes.gd -- --fresh --out ABS_DIR

var out_dir := "res://captures/prints/"
var game
var stage_game


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
	if out_dir.begins_with("res://") or out_dir.begins_with("user://"):
		out_dir = ProjectSettings.globalize_path(out_dir)
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("SHOT ", name, " ", img.get_width(), "x", img.get_height())


func _find_scroll(n: Node) -> ScrollContainer:
	if n is ScrollContainer:
		return n
	for c in n.get_children():
		var s := _find_scroll(c)
		if s != null:
			return s
	return null


func _menus() -> void:
	var menu_script = load("res://scripts/menu.gd")
	var menu = menu_script.new()
	root.add_child(menu)
	await _wait(2.8)
	await _shot("01_titulo")
	menu._quit_confirm()
	await _wait(0.55)
	await _shot("02_sair_confirmar")
	var qb: Node = menu.get_node_or_null("QuitBox")
	if qb != null:
		qb.queue_free()
	await _wait(0.35)
	var defs := [
		["journey", "03_jornada_mapa", 2.6],
		["gods", "04_deuses", 2.6],
		["altar", "05_altar", 2.6],
		["achievements", "06_conquistas", 2.6],
		["settings", "07_ajustes", 2.6],
		["credits", "08_creditos", 2.4],
	]
	for d in defs:
		menu.open(String(d[0]))
		await _wait(float(d[2]))
		await _shot(String(d[1]))
		var sc := _find_scroll(menu.screen)
		if sc != null:
			var bar := sc.get_v_scroll_bar()
			if bar.max_value > bar.page + 8.0:
				sc.scroll_vertical = int(bar.max_value)
				await _wait(0.65)
				await _shot(String(d[1]) + "_rolado")
		menu.back()
		await _wait(0.9)
	menu.queue_free()
	await _wait(0.5)


func _staging_board_note() -> void:
	pass


func _run_game() -> void:
	var game_script = load("res://scripts/game_3d.gd")
	# warm-up instance: compiles the 3D shaders before the captures (its intro runs unseen)
	var warm = game_script.new("ra")
	root.add_child(warm)
	await _wait(3.6)
	warm.queue_free()
	await _wait(0.5)
	# ---- main run ----
	game = game_script.new("ra")
	game.probe_lock = true
	root.add_child(game)
	await _wait(0.62)
	await _shot("09_partida_entrada_vento_do_nilo")
	var guard := 0.0
	while bool(game.intro_active) and guard < 4.0:
		await _wait(0.1)
		guard += 0.1
	await _wait(0.5)
	game.demo_reset(11, 8)
	await _wait(1.05)
	await _shot("10_partida_jogando")
	# real match, then a second match inside the Sequence window (callout + seq stamp)
	game.stage_sequence_board()
	await _wait(0.85)
	game.score = 0
	game.shown_score = 0.0
	game.board.try_swap(11, 0)
	await _wait(0.30)
	await _shot("11_partida_combinacao")
	await _wait(0.55)
	game.board.try_swap(11, 1)
	await _wait(0.30)
	await _shot("12_partida_sequencia")
	await _wait(1.4)
	# spell aiming (slow-motion seal): drawing spell with its stencil, then the Sun Beam lane
	game.spells.spells["divine_light"].charge = 100.0
	game._begin_spell_aim("divine_light")
	await _wait(0.90)
	await _shot("13_partida_poder_luz_divina")
	game.spells.fail_aim()
	game._end_aim_ui()
	await _wait(0.4)
	game.spells.spells["sun_beam"].charge = 100.0
	game._begin_spell_aim("sun_beam")
	await _wait(0.75)
	await _shot("14_partida_poder_raio_solar")
	game.spells.fail_aim()
	game._end_aim_ui()
	await _wait(0.4)
	# relic pick (card choice)
	game.phase = 3
	game.relic_offers_pending = 1
	game._try_open_choices()
	await _wait(2.8)
	await _shot("15_partida_reliquia_escolha")
	var modal: Node = game.hud.get_child(game.hud.get_child_count() - 1)
	modal.queue_free()
	game.choosing_upgrade = false
	game.relic_offers_pending = 0
	game.board.running = true
	await _wait(0.5)
	# spell upgrade (card choice)
	game.demo_reset(11, 7)
	await _wait(0.95)
	game._open_upgrade_modal(game.spells.eligible_upgrades())
	await _wait(3.1)
	await _shot("16_partida_magia_evolucao")
	if game.upgrade_layer != null and is_instance_valid(game.upgrade_layer):
		game.upgrade_layer.queue_free()
	game.upgrade_layer = null
	game.choosing_upgrade = false
	game.board.running = true
	await _wait(0.5)
	# pause, pause > Powers, pause > Settings
	game.demo_reset(11, 7)
	await _wait(1.0)
	game._toggle_pause()
	await _wait(1.3)
	await _shot("17_partida_pausa")
	var base_children: Array = game.pause_layer.get_children()
	game._open_powers(game.pause_layer)
	await _wait(1.4)
	await _shot("18_partida_pausa_poderes")
	for c in game.pause_layer.get_children():
		if not base_children.has(c):
			c.queue_free()
	await _wait(0.45)
	game._open_quick_settings(game.pause_layer)
	await _wait(1.7)
	await _shot("19_partida_pausa_ajustes")
	for c in game.pause_layer.get_children():
		if not base_children.has(c):
			c.queue_free()
	await _wait(0.45)
	game._toggle_pause()
	await _wait(0.6)
	# phase banner
	game.demo_reset(11, 7)
	game.phase = 3
	await _wait(0.9)
	game._banner(TranslationServer.translate("BANNER_PHASE") % game._roman(3), "sand")
	await _wait(0.55)
	await _shot("20_partida_aviso_fase")
	await _wait(1.3)
	# Apep attack: banner + scales dropping, then scales on the board
	game.demo_reset(11, 7)
	await _wait(0.5)
	game.phase = 4
	game.time = 0.0
	game.apep_next_count = 2
	game.apep_timer = 0.05
	game.mummy_timer = 1e9
	await _wait(0.62)
	await _shot("21_partida_apep_banner")
	await _wait(1.8)
	await _shot("22_partida_apep_escamas")
	# Red mummy wave: banner + falling mummies, then a red mummy on the board
	game.demo_reset(11, 7)
	await _wait(0.5)
	game.phase = 4
	game.time = 25.0
	game.apep_timer = 1e9
	game.mummy_next_count = 1
	game.mummy_timer = 0.05
	await _wait(0.62)
	await _shot("23_partida_mumias_banner")
	var g2 := 0
	while g2 < 45:
		var landed := 0
		for rr in Board.ROWS:
			for cc in Board.COLS:
				var b = game.board.grid[rr][cc]
				if b != null and b.sp == "mummy" and b.s == Board.S.IDLE and b.fy >= 0.0:
					landed += 1
		if landed >= 1:
			break
		await _wait(0.15)
		g2 += 1
	await _wait(1.15)
	await _shot("24_partida_mumia_no_tabuleiro")
	# game over / results
	game.demo_reset(11, 7)
	await _wait(0.55)
	game.score = 18450
	game.shown_score = 18450.0
	game.chain_peak = 4
	game.phase = 3
	game.run_gold = 127
	game.prev_best = 21300
	game.game_over = true
	game.board.running = false
	game._show_results()
	await _wait(4.4)
	await _shot("25_partida_fim_de_jogo")
	game.queue_free()
	await _wait(0.7)


func _run_stage() -> void:
	var game_script = load("res://scripts/game_3d.gd")
	stage_game = game_script.new("ra", false, {}, "ra_1")
	stage_game.probe_lock = true
	root.add_child(stage_game)
	await _wait(0.4)
	stage_game.skip_intro()
	var guard := 0.0
	while bool(stage_game.intro_active) and guard < 3.0:
		await _wait(0.1)
		guard += 0.1
	await _wait(0.5)
	stage_game.demo_reset(11, 8)
	await _wait(1.05)
	await _shot("26_jornada_fase_jogando")
	stage_game.board.running = false
	stage_game._show_stage_won(3, 60, false)
	await _wait(2.3)
	await _shot("27_jornada_fase_concluida")
	stage_game._close_results()
	await _wait(0.45)
	stage_game._show_stage_lost()
	await _wait(2.3)
	await _shot("28_jornada_fase_perdida")
	stage_game.queue_free()
	await _wait(0.5)


func _run() -> void:
	await process_frame
	# real 720x1280 frames: borderless + explicit size (the desktop work area would clamp a 1280-tall window)
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	DisplayServer.window_set_size(Vector2i(720, 1280))
	root.size = Vector2i(720, 1280)
	await process_frame
	await process_frame
	var loc: Node = root.get_node_or_null("Locale")
	if loc != null:
		loc.apply("pt_BR")   # creator's language, in memory only (test save, never saved)
	var st: Node = root.get_node_or_null("Settings")
	if st != null:
		st.values["language"] = "pt_BR"
	root.get_node("Settings").set_playing(false)
	await _menus()
	await _run_game()
	await _run_stage()
	print("SCENES DONE")
	quit()
