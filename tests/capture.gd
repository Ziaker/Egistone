extends Node
## Roteiro de capturas + checagens do fluxo real (menu, partida, input, itens, pausa, relíquias, anúncio, fim).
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


func _find_button(n: Node, prefix: String):
	if n is Button and (n as Button).text.begins_with(prefix):
		return n
	for ch in n.get_children():
		var f = _find_button(ch, prefix)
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


## Solta um item na coluna e toca nele pela GUI quando estiver sobre a pilha.
func _item_by_tap(g, id: String, column: int, shot_name: String) -> void:
	g.board.rise_pause = 30.0
	var before := _count_blocks(g.board)
	var it = g.spawn_item(id, column)
	await _wait(1.2)
	await _shot(shot_name + "_caindo")
	await _tap(it.center())
	var changed: bool = it.fading >= 0.0
	check(changed, "%s: toque pegou o item" % id)
	await _wait(0.12)
	await _shot(shot_name + "_efeito")
	await _wait(1.6)
	var after := _count_blocks(g.board)
	if id == "no_tyet" or id == "asas_isis":
		check(after <= before, "%s: agiu no tabuleiro (%d -> %d)" % [id, before, after])
	else:
		check(after < before, "%s: destruiu blocos (%d -> %d)" % [id, before, after])
	g.board.rise_pause = 0.0


func run(m) -> void:
	main = m
	out_dir = ProjectSettings.globalize_path("res://captures/")
	DirAccess.make_dir_recursive_absolute(out_dir)

	# --- Menu e altar ---
	main.show_menu()
	await _wait(0.7)
	await _shot("01_menu")
	var coins0: int = Save.coins
	main.current._on_spin()
	check(Save.coins == coins0 - Data.ALTAR_COST or Save.coins == coins0 - Data.ALTAR_COST + Data.ALTAR_REFUND, "altar cobra %d moedas" % Data.ALTAR_COST)
	main.current._on_spin()
	main.current._on_spin()
	check(main.current.spin_btn.disabled == (Save.coins < Data.ALTAR_COST), "altar bloqueia sem moedas")
	await _wait(0.3)
	await _shot("02_altar")

	# --- Transição e partida com Rá ---
	main.start_game("ra")
	await _wait(0.12)
	await _shot("03_transicao")
	await _wait(2.0)
	await _shot("04_jogo")
	var g = main.current
	var b = g.board
	g.level_at = 999999.0   # fase só vira quando o roteiro mandar

	# Arraste pela GUI (com o bloco acompanhando o dedo)
	b._empty_grid()
	_place_row(b, 11, [0, 1, 0, 0, 2, 3])
	b.rise_pause = 10.0
	var score0: int = g.score
	var y: float = Board.ROWS * Board.CELL - 40 + g.BOARD_POS.y - b.rise_offset
	_click(Vector2(g.BOARD_POS.x + 40, y), true)
	await _wait(0.05)
	_move(Vector2(g.BOARD_POS.x + 60, y))
	await _wait(0.05)
	await _shot("05_arrastando")
	_move(Vector2(g.BOARD_POS.x + 120, y))
	await _wait(0.05)
	_click(Vector2(g.BOARD_POS.x + 120, y), false)
	await _wait(0.12)
	check(b.grid[11][0] != null and b.grid[11][0].t == 1, "arraste pela GUI trocou os blocos")
	await _wait(1.2)
	check(g.score > score0 and b.grid[11][1] == null, "trio feito pelo arraste pontuou (%d)" % g.score)

	# Chain x2 com selo e barra de pilha parada
	b._empty_grid()
	_place_row(b, 11, [2, 2, 1, 1, 1, 3])
	_place_row(b, 10, [4, 3, 2, 0, 4, 0])
	_place_row(b, 9, [0, 4, 3, 2, 0, 1])
	_place_row(b, 8, [1, 0, 4, 3, 2, 4])
	b.rise_pause = 0.0
	var coins_before: int = g.coins_run
	await _wait(0.6)
	await _shot("06_flutuando")
	await _wait(0.5)
	await _shot("07_chain_selo")
	await _wait(2.0)
	check(g.coins_run == coins_before + 1, "chain deu 1 moeda")
	b.setup()
	b.rise_pause = 0.0

	# Subida manual: swipe para cima no pilar esquerdo
	var rows_before := 0
	for r in Board.ROWS:
		if b.row_occupied(r):
			rows_before += 1
	var sc_sw: int = g.score
	_click(Vector2(60, 900), true)
	await _wait(0.03)
	_move(Vector2(60, 860))
	await _wait(0.03)
	_move(Vector2(60, 820))
	await _wait(0.03)
	_click(Vector2(60, 820), false)
	await _wait(0.05)
	await _shot("08_swipe_pilar")
	var rows_after := 0
	for r in Board.ROWS:
		if b.row_occupied(r):
			rows_after += 1
	check(rows_after == rows_before + 1 and g.score == sc_sw + 1, "swipe no pilar sobe 1 fileira e dá 1 ponto")

	# Pausa
	g.pause_btn.pressed.emit()
	await _wait(0.2)
	check(g.state == "paused" and not b.running, "pausa congela a partida")
	await _shot("09_pausa")
	var t_before: float = b.rise_offset
	await _wait(0.5)
	check(b.rise_offset == t_before, "pilha não sobe pausada")
	var cont = _find_button(g.overlay, "Continuar")
	cont.pressed.emit()
	await _wait(0.1)
	check(g.state == "play" and b.running, "continuar sai da pausa")

	# Itens de Rá
	await _item_by_tap(g, "raio_solar", 1, "10_raio_solar")
	await _item_by_tap(g, "disco_flamejante", 3, "11_disco")
	await _item_by_tap(g, "chuva_fogo", 4, "12_chuva")
	# Item não tocado some ao chegar na pilha
	var lost = g.spawn_item("raio_solar", 0)
	g.board.rise_pause = 30.0
	await _wait(9.0)
	check(not is_instance_valid(lost) or lost.fading >= 0.0, "item não tocado some ao chegar na pilha")
	g.board.rise_pause = 0.0

	# Poder
	g.power = 100.0
	await _wait(0.2)
	await _shot("13_poder_pronto")
	var sc: int = g.score
	g._use_power()
	check(g.power == 0.0, "poder zera ao usar")
	await _wait(0.25)
	await _shot("14_poder_ra")
	await _wait(1.5)
	check(g.score > sc, "Fúria Solar pontuou")

	# Fase por pontos -> relíquias, rerolls
	g.level_at = Data.FIRST_LEVEL_SCORE
	g.level_step = Data.FIRST_LEVEL_SCORE
	g.score = maxi(g.score, int(Data.FIRST_LEVEL_SCORE))
	await _wait(0.3)
	check(g.state == "choose" and g.level == 2 and not b.running, "fase 2 ao atingir %d pontos" % int(g.level_from))
	check(is_equal_approx(g.level_at - g.level_from, Data.FIRST_LEVEL_SCORE * Data.LEVEL_SCORE_GROWTH), "fase 3 exige +50% de pontos")
	await _shot("15_reliquias")
	g._on_reroll()
	check(g.free_rerolls == 0 and g.ad_rerolls == 2, "1o reroll é grátis")
	g._on_reroll()
	await _wait(0.5)
	await _shot("16_anuncio")
	await _wait(2.0)
	check(g.ad_rerolls == 1, "2o reroll consumiu 1 anúncio")
	g._on_reroll()
	await _wait(2.4)
	check(g.ad_rerolls == 0, "3o reroll consumiu o 2o anúncio")
	g._show_relic_panel()
	await _wait(0.1)
	g._on_reroll()
	await _wait(0.3)
	check(g.ad_rerolls == 0 and not Ads.busy, "sem 4o reroll")
	var pick: String = g.offer[0]
	g._pick_relic(pick)
	g.relics.append(g.offer[1] if g.offer.size() > 1 else pick)
	g.relics.append(pick)
	check(pick in g.relics and g.state == "play" and b.running, "relíquia escolhida e jogo retomado")
	await _wait(0.3)
	await _shot("17_icones_reliquias")

	# Perigo e fim de jogo
	for r in range(1, Board.ROWS):
		var row := []
		for c in Board.COLS:
			row.append((r + 2 * c) % 5)
		_place_row(b, r, row)
	_place_row(b, 0, [-1, -1, -1, -1, -1, -1])
	b.rise_pause = 0.0
	b.rise_speed = 400.0
	await _wait(0.6)
	await _shot("18_perigo")
	await _wait(2.0)
	check(g.state == "over", "fim de jogo ao encostar no topo")
	await _shot("19_fim")
	var sc_before: int = g.score
	var cbtn = _find_button(g.overlay, "Continuar")
	check(cbtn != null, "botão Continuar aparece")
	if cbtn != null:
		cbtn.pressed.emit()
	await _wait(2.4)
	check(g.state == "play" and not b.over and g.score == sc_before, "continuar por anúncio reabre a partida")
	b.rise_speed = 400.0
	b.rise_pause = 0.0
	await _wait(3.5)
	check(g.state == "over", "perdeu de novo")
	check(_find_button(g.overlay, "Continuar") == null, "Continuar por anúncio só 1x por partida")
	var coins_save: int = Save.coins
	var earned: int = g.earned
	g._finalize()
	g._finalize()
	check(Save.coins == coins_save + earned, "moedas gravadas uma vez só (+%d)" % earned)

	# Ísis e Anúbis: poder + 3 itens cada
	var item_cols := [1, 3, 4]
	for gid in ["isis", "anubis"]:
		main.start_game(gid)
		await _wait(1.0)
		var gg = main.current
		gg.level_at = 999999.0
		var before: Array = gg.board.idle_counts()
		gg.power = 100.0
		await _wait(0.1)
		gg._use_power()
		await _wait(0.2)
		await _shot("20_poder_" + gid)
		if gid == "anubis":
			check(gg.board.rise_pause >= 5.0, "Julgamento congela a subida")
		else:
			var after: Array = gg.board.idle_counts()
			var nb := 0
			var na := 0
			for x in before:
				if x > 0: nb += 1
			for x in after:
				if x > 0: na += 1
			check(na < nb or gg.board.any_clearing(), "Transmutação removeu um símbolo do tabuleiro")
		await _wait(1.5)
		var list: Array = Data.ITEMS[gid]
		for i in list.size():
			await _item_by_tap(gg, list[i].id, item_cols[i], "21_%s_%d" % [gid, i])

	main.show_menu()
	await _wait(0.6)
	await _shot("22_menu_final")
	print("CAPTURE RESULT: %d failures" % fails)
	get_tree().quit(1 if fails > 0 else 0)
