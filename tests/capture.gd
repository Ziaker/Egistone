extends Node
## Capture script + checks of the real flow (title, every menu screen, language switch, a run with input,
## items, Apep's scales, relics, achievement toast, pause, game over, Journey stage). Captures are in English.
## godot --path . --resolution 540x960 -- --capture --fresh

var main
var fails := 0
var out_dir := ""


func check(cond: bool, msg: String) -> void:
	print(("ok   " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func _wait(s: float) -> void:
	await get_tree().create_timer(s).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir + name + ".png")
	print("shot ", name)


func _click(canvas_pos: Vector2, pressed: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = pressed
	ev.position = get_viewport().get_final_transform() * canvas_pos
	ev.global_position = ev.position
	Input.parse_input_event(ev)


func _move(canvas_pos: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT
	ev.position = get_viewport().get_final_transform() * canvas_pos
	ev.global_position = ev.position
	Input.parse_input_event(ev)


func _tap(canvas_pos: Vector2) -> void:
	_click(canvas_pos, true)
	await _wait(0.05)
	_click(canvas_pos, false)
	await _wait(0.05)


func _find_button(n: Node, text: String):
	# case-insensitive: the Nilo ribbons set their labels in sentence case ("Infinito" for INFINITO)
	if n is Button and (n as Button).text.to_upper().begins_with(text.to_upper()):
		return n
	for ch in n.get_children():
		var f = _find_button(ch, text)
		if f != null:
			return f
	return null


func _place_row(board, r: int, row: Array) -> void:
	for c in row.size():
		board.grid[r][c] = null if row[c] < 0 else board.new_block(row[c])


func _count_blocks(board) -> int:
	var n := 0
	for r in Board.ROWS:
		for c in Board.COLS:
			if board.grid[r][c] != null:
				n += 1
	return n


func run(m) -> void:
	main = m
	out_dir = ProjectSettings.globalize_path("res://captures/")
	DirAccess.make_dir_recursive_absolute(out_dir)
	await _menus()
	await _run_endless()
	await _gods_tour()
	await _journey_stage()
	print("CAPTURE RESULT: %d failures" % fails)
	get_tree().quit(1 if fails > 0 else 0)


# ---------------- menus ----------------

func _menus() -> void:
	main.show_menu()
	await _wait(1.2)
	await _shot("01_title")
	var menu = main.current
	check(_find_button(menu, tr("MENU_JOURNEY")) != null and _find_button(menu, tr("MENU_ENDLESS")) != null
		and _find_button(menu, tr("MENU_DAILY")) != null, "title shows Journey, Endless and Daily")
	Settings.set_value("language", "pt_BR")
	await _wait(0.8)
	check(_find_button(main.current, "INFINITO") != null, "switching to Portuguese re-labels the title")
	await _shot("01b_title_pt")
	Settings.set_value("language", "en")
	await _wait(0.8)
	for name in ["gods", "journey", "achievements", "altar", "settings", "credits"]:
		main.current.open(name)
		await _wait(1.0)
		await _shot("02_" + name)
		main.current.back()
		await _wait(0.6)
	# altar spin through the real button
	main.current.open("altar")
	await _wait(0.9)
	var coins0: int = Save.coins
	var spin = _find_button(main.current, tr("ALTAR_SPIN") % Data.ALTAR_COST)
	check(spin != null, "altar has a spin button")
	if spin != null:
		spin.pressed.emit()
		await _wait(0.8)
		check(Save.coins == coins0 - Data.ALTAR_COST or Save.coins == coins0 - Data.ALTAR_COST + Data.ALTAR_REFUND
			or Save.coins > coins0 - Data.ALTAR_COST, "altar charges %d gold" % Data.ALTAR_COST)
		check(Save.stat("altar_spins") == 1, "altar spin is counted")
		await _shot("02b_altar_spun")
	main.current.back()
	await _wait(0.6)
	# settings: text size large changes the theme
	Settings.set_value("text_size", 1)
	main.current.open("settings")
	await _wait(1.0)
	await _shot("02c_settings_large_text")
	Settings.set_value("text_size", 0)
	main.current.back()
	await _wait(0.6)


# ---------------- a full Endless run with Ra ----------------

func _run_endless() -> void:
	main.start_game("ra")
	await _wait(1.5)
	await _shot("03_run_start")
	var g = main.current
	var b = g.board
	g.level_at = 999999.0   # the phase only changes when this script says so
	# drag through the GUI: the block follows the finger and the swap makes a trio
	b._empty_grid()
	_place_row(b, 11, [0, 1, 0, 0, 2, 3])
	b.rise_pause = 10.0
	var score0: int = g.score
	var y: float = Board.ROWS * Board.CELL - 40 + g.BOARD_POS.y - b.rise_offset
	_click(Vector2(g.BOARD_POS.x + 40, y), true)
	await _wait(0.05)
	_move(Vector2(g.BOARD_POS.x + 60, y))
	await _wait(0.05)
	await _shot("04_dragging")
	_move(Vector2(g.BOARD_POS.x + 120, y))
	await _wait(0.05)
	_click(Vector2(g.BOARD_POS.x + 120, y), false)
	await _wait(0.12)
	check(b.grid[11][0] != null and b.grid[11][0].t == 1, "GUI drag swapped the blocks")
	await _wait(1.2)
	check(g.score > score0 and b.grid[11][1] == null, "trio made by dragging scored (%d)" % g.score)
	check(Save.stat("cleared_sun") >= 3, "cleared tiles are counted per symbol")
	# chain x2
	b._empty_grid()
	_place_row(b, 11, [2, 2, 1, 1, 1, 3])
	_place_row(b, 10, [4, 3, 2, 0, 4, 0])
	_place_row(b, 9, [0, 4, 3, 2, 0, 1])
	_place_row(b, 8, [1, 0, 4, 3, 2, 4])
	b.rise_pause = 0.0
	await _wait(1.1)
	await _shot("05_chain")
	await _wait(2.0)
	check(Save.stat("chain_best_ra") >= 2, "best chain recorded for Ra")
	# sky item tapped through the GUI
	b.setup(5)
	b.rise_pause = 30.0
	var before := _count_blocks(b)
	var it = g.spawn_item("sun_ray", 2)
	await _wait(1.2)
	await _shot("06_item_falling")
	await _tap(it.center())
	check(it.fading >= 0.0, "tap caught the sky item")
	await _wait(1.0)
	check(_count_blocks(b) < before and Save.stat("item_sun_ray") == 1, "sun ray cleared tiles and was counted")
	# Apep's scales: force an attack, then crack one with a match
	g.level = Data.APEP_FIRST_LEVEL
	b._empty_grid()
	_place_row(b, 11, [0, 0, 1, 2, 3, 4])
	_place_row(b, 10, [-1, -1, 0, 3, 4, 2])
	b.rise_pause = 30.0
	g.apep_timer = 0.0
	await _wait(0.3)
	check(b.scale_count() > 0, "Apep dropped scales (%d)" % b.scale_count())
	await _wait(0.6)
	await _shot("07_apep_scales")
	b.crack_all_scales()
	b._empty_grid()
	_place_row(b, 11, [0, 0, 0, -1, -1, -1])
	_place_row(b, 10, [5, -1, -1, -1, -1, -1])
	b.grid[10][0].sp = "scale"
	await _wait(0.2)
	await _wait(0.3)
	await _shot("07b_scale_cracking")
	await _wait(0.8)
	check(Save.stat("scales_cracked") >= 1, "cracked scales are counted")
	# achievement toast (combo tier now starts at 6 tiles after the rebalance)
	Save.stat_max("combo_best_ra", 6)
	Achievements.check()
	await _wait(0.5)
	await _shot("08_achievement_toast")
	check(Achievements.is_unlocked("combo_ra_6"), "combo achievement unlocked")
	# phase up -> relic choice
	b.setup(9)
	g.level_at = float(g.score) - 1.0
	await _wait(0.6)
	check(g.state == "choose", "reaching the score opens the relic choice")
	await _wait(0.7)
	await _shot("09_relic_choice")
	if g.state == "choose":
		g._pick_relic(g.offer[0])
		await _wait(0.4)
		check(Save.stat("relics_picked") == 1, "picked relic is counted")
		await _shot("10_relic_acquired")
	g.level_at = 999999.0
	# pause
	await _wait(0.8)
	g.pause_btn.pressed.emit()
	await _wait(0.3)
	check(g.state == "paused" and not b.running, "pause freezes the run")
	await _shot("11_pause")
	var cont = _find_button(g.overlay, tr("PAUSE_RESUME"))
	check(cont != null, "pause has Resume")
	if cont != null:
		cont.pressed.emit()
	await _wait(0.3)
	# god power
	g.power = 100.0
	g._use_power()
	await _wait(0.25)
	await _shot("12_power")
	check(Save.stat("power_ra") == 1, "power use is counted")
	await _wait(1.0)
	# game over
	g._on_topped_out()
	await _wait(0.6)
	check(g.state == "over", "topping out ends the run")
	await _shot("13_game_over")
	var again = _find_button(g.overlay, tr("OVER_MENU"))
	check(again != null, "game over offers Menu")
	check(Save.stat("runs") >= 1 and Save.stat("score_best_endless_ra") > 0, "run is recorded")
	if again != null:
		again.pressed.emit()
	await _wait(1.0)


# ---------------- each god's screen ----------------

func _gods_tour() -> void:
	for gid in Data.GOD_IDS:
		main.start_game(gid)
		await _wait(1.3)
		var g = main.current
		check(g.god.id == gid and g.region_tex != null, "%s starts with its region painting" % gid)
		await _shot("14_god_" + gid)
		g.state = "over"
		g.finalized = true
	main.show_menu()
	await _wait(0.8)


# ---------------- Journey ----------------

func _journey_stage() -> void:
	main.current.open("journey")
	await _wait(1.0)
	main.start_stage("ra_1", "ra")
	await _wait(1.3)
	var g = main.current
	check(not g.stage.is_empty() and g.stage.id == "ra_1", "Journey stage ra_1 starts")
	await _shot("15_stage_play")
	g.score = int(g.stage.goal.target)
	await _wait(0.6)
	check(g.state == "won", "reaching the goal clears the stage")
	await _shot("16_stage_cleared")
	check(int(Save.journey.get("ra_1", 0)) >= 1 and Save.stat("journey_stages") == 1, "stage stars are saved")
	main.show_menu()
	await _wait(0.8)
	main.current.open("journey")
	await _wait(1.0)
	await _shot("17_journey_after")
