extends SceneTree
## Corte do deus no jogo real: uma sequência de 4 jogadas (cada troca fecha um trio próprio dentro da janela de
## 2 s) leva a escada da voz ao nível 4 e o deus atravessa o topo. Quadros da entrada à saída, prévia da arte
## de Ísis, Anúbis e Set (o jogo hoje joga sempre com Rá), versão com "reduzir movimento" e recolhimento na pausa.
##   godot --path . --resolution 720x1280 -s res://tests/probe_god_cutin.gd -- --fresh --out ABS_DIR
## Sem --out: só as checagens (para --write-movie).

var out_dir := ""
var video := false    # --video: só a jogada real (sem prévias), janela padrão 450 x 800, para --write-movie
var game
var fails := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
		if a[i] == "--video":
			video = true
	if out_dir != "":
		DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func check(cond: bool, msg: String) -> void:
	print(("ok   " if cond else "FAIL ") + msg)
	if not cond:
		fails += 1


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	if out_dir == "":
		return
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("SHOT ", name)


## Quatro colunas com um par vertical; a fileira de baixo leva um "carregador" (ankh) que anda para a direita:
## cada troca entrega o símbolo que fecha o trio da coluna e nada mais combina por acaso.
func _stage_four_moves() -> void:
	var b = game.board
	b._empty_grid()
	var rows := {
		9: [0, 2, 4, 1, 0, 4],
		10: [0, 2, 4, 1, 2, 1],
		11: [3, 0, 2, 4, 1, 0],
	}
	for r in rows:
		for c in 6:
			b.grid[r][c] = b.new_block(rows[r][c])
	b.rise_pause = 1e9


func _run() -> void:
	await process_frame
	if not video:
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		DisplayServer.window_set_size(Vector2i(720, 1280))
		root.size = Vector2i(720, 1280)
	await process_frame
	var loc: Node = root.get_node_or_null("Locale")
	if loc != null:
		loc.apply("pt_BR")
	var st: Node = root.get_node("Settings")
	st.values["language"] = "pt_BR"
	st.values["reduce_motion"] = "off"
	st.set_playing(false)
	var game_script = load("res://scripts/game_3d.gd")
	if not video:
		var warm = game_script.new("ra")
		root.add_child(warm)
		await _wait(3.4)
		warm.queue_free()
		await _wait(0.4)
	game = game_script.new("ra")
	game.probe_lock = true
	root.add_child(game)
	var guard := 0.0
	while bool(game.intro_active) and guard < 4.0:
		await _wait(0.1)
		guard += 0.1
	await _wait(0.4)
	game.demo_reset(11, 6)
	_stage_four_moves()
	await _wait(0.9)
	var cut = game.god_cutin
	check(cut != null and cut.mouse_filter == Control.MOUSE_FILTER_IGNORE, "corte existe e não recebe toque")
	await _shot("00_antes")
	# jogadas 1..3: a escada sobe (1, 2, 3) e o corte ainda não entra
	for k in 3:
		check(game.board.try_swap(11, k), "jogada %d aceita" % (k + 1))
		await _wait(0.62)
		check(game.seq_level == k + 1, "sequência no nível %d (%d)" % [k + 1, game.seq_level])
		check(not cut.is_playing(), "sem corte no nível %d" % (k + 1))
	# jogada 4: nível 4 = voz do deus + corte
	check(game.board.try_swap(11, 3), "jogada 4 aceita")
	var waited := 0
	while not cut.is_playing() and waited < 60:   # a troca assenta e a combinação fecha (até 1 s)
		await process_frame
		waited += 1
	check(game.seq_level == 4, "sequência no nível 4 (%d)" % game.seq_level)
	check(cut.is_playing() and cut.plays == 1, "corte entrou no nível 4")
	await _shot("01_corte_entrando")
	# instantes medidos no relógio do próprio corte (o mesmo que o vídeo usa)
	for pair in [[0.14, "02_corte_chegando"], [0.32, "03_corte_parado"], [0.62, "04_corte_segurando"],
			[0.95, "05_corte_saindo"]]:
		while cut.is_playing() and cut.t < float(pair[0]):
			await process_frame
		await _shot(pair[1])
	await _wait(0.8)
	check(not cut.is_playing() and not cut.visible, "corte saiu sozinho")
	await _shot("06_depois")
	if video:
		print("CUTIN RESULT: %d failures" % fails)
		quit(1 if fails > 0 else 0)
		return
	# pausa recolhe na hora
	cut.play(4)
	await _wait(0.1)
	game._toggle_pause()
	await _wait(0.05)
	check(not cut.is_playing() and not cut.visible, "pausa recolhe o corte")
	game._toggle_pause()
	await _wait(0.4)
	# sem corte durante a escolha de carta
	game.choosing_upgrade = true
	game._god_cutin(5)
	check(not cut.is_playing(), "sem corte durante escolha de carta")
	game.choosing_upgrade = false
	# prévia da arte dos outros deuses com prancha aprovada (o catálogo real tem Ísis, Anúbis e Set)
	game.demo_reset(11, 6)
	await _wait(0.8)
	var data: Node = root.get_node("Data")
	var fields := {"isis": Color("5fb3ad"), "anubis": Color("8a4d65"), "set": Color("5bb5b0")}
	for g in ["isis", "anubis", "set"]:
		cut.setup(g, fields[g], data.god_name(g), data.god_title(g))
		cut.play(4)
		await _wait(0.36)
		await _shot("07_previa_" + g)
		await _wait(1.0)
	# reduzir movimento: entra por transparência, sem deslizar, sem riscos nem brilho
	cut.setup("ra", Color("6ea9ad"), data.god_name("ra"), data.god_title("ra"))
	st.values["reduce_motion"] = "on"
	game._god_cutin(4)
	check(cut.reduce_motion, "corte segue o ajuste de reduzir movimento")
	await _wait(0.3)
	await _shot("08_reduzir_movimento")
	st.values["reduce_motion"] = "off"
	await _wait(1.2)
	print("CUTIN RESULT: %d failures" % fails)
	quit(1 if fails > 0 else 0)
