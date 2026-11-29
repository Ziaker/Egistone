extends SceneTree
## Testes de lógica do tabuleiro. Rodar:
## godot --headless --path . -s res://tests/test_board.gd

const BoardScript = preload("res://scripts/board.gd")
const DataScript = preload("res://scripts/data.gd")
const DT := 1.0 / 60.0

var fails := 0
var passes := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func make():
	var b = BoardScript.new()
	b.rng.seed = 7
	b._empty_grid()
	b.rise_speed = 0.0
	return b


func run_for(b, secs: float) -> void:
	var t := 0.0
	while t < secs:
		b.step(DT)
		t += DT


func place(b, r: int, c: int, t: int) -> void:
	b.grid[r][c] = b.new_block(t)


func fill_no_match(b, from_row: int) -> void:
	for r in range(from_row, b.ROWS):
		for c in b.COLS:
			place(b, r, c, (r + 2 * c) % 5)


func _init() -> void:
	test_initial_board()
	test_horizontal_clear()
	test_vertical_clear()
	test_swap_match()
	test_swap_rules()
	test_gravity()
	test_chain()
	test_combo()
	test_rise_shift()
	test_top_out()
	test_drag()
	test_powers()
	test_revive()
	test_data()
	test_hang()
	test_slip_under_hover()
	test_raise_now()
	test_items()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func test_initial_board() -> void:
	var bad := 0
	var bad_row := 0
	var empty := 0
	for s in 300:
		var b = BoardScript.new()
		b.setup(s)
		if not b.find_matches().is_empty():
			bad += 1
		var nr: Array = b.next_row
		for c in range(2, b.COLS):
			if nr[c] == nr[c - 1] and nr[c] == nr[c - 2]:
				bad_row += 1
		if b.row_occupied(0) or not b.row_occupied(b.ROWS - 1):
			empty += 1
		b.free()
	check(bad == 0, "300 pilhas iniciais sem match pronto (%d ruins)" % bad)
	check(bad_row == 0, "próxima fileira nunca tem trio horizontal")
	check(empty == 0, "pilha inicial: topo vazio e fundo cheio")


func test_horizontal_clear() -> void:
	var b = make()
	var got := []
	b.blocks_cleared.connect(func(n, l, p, c): got.append([n, l, p]))
	place(b, 11, 0, 0); place(b, 11, 1, 0); place(b, 11, 2, 0); place(b, 11, 3, 1)
	run_for(b, 1.2)
	check(got.size() == 1 and got[0][0] == 3 and got[0][1] == 1, "trio horizontal some (sinal 3, chain 1)")
	check(b.grid[11][0] == null and b.grid[11][2] == null and b.grid[11][3] != null, "só o trio foi removido")
	b.free()


func test_vertical_clear() -> void:
	var b = make()
	place(b, 9, 4, 2); place(b, 10, 4, 2); place(b, 11, 4, 2)
	run_for(b, 1.2)
	check(b.grid[9][4] == null and b.grid[10][4] == null and b.grid[11][4] == null, "trio vertical some")
	b.free()


func test_swap_match() -> void:
	var b = make()
	place(b, 11, 0, 0); place(b, 11, 1, 0); place(b, 11, 2, 1); place(b, 11, 3, 0)
	check(b.find_matches().is_empty(), "sem match antes da troca")
	check(b.try_swap(11, 2), "troca aceita")
	run_for(b, 1.2)
	check(b.grid[11][0] == null and b.grid[11][1] == null and b.grid[11][2] == null, "troca formou trio e limpou")
	check(b.grid[11][3] != null and b.grid[11][3].t == 1, "bloco trocado ficou na coluna 3")
	b.free()


func test_swap_rules() -> void:
	var b = make()
	check(not b.try_swap(11, 0), "não troca duas células vazias")
	check(not b.try_swap(11, 5), "não troca além da borda")
	place(b, 11, 0, 1)
	b.grid[11][0].s = b.S.CLEAR
	place(b, 11, 1, 2)
	check(not b.try_swap(11, 0), "não troca bloco sumindo")
	b.free()


func test_gravity() -> void:
	var b = make()
	place(b, 3, 0, 1)
	run_for(b, 1.5)
	check(b.grid[3][0] == null and b.grid[11][0] != null and b.grid[11][0].s == b.S.IDLE, "bloco solto cai até o fundo")
	# Troca para o vazio: bloco cai
	var b2 = make()
	place(b2, 11, 0, 1); place(b2, 10, 0, 2)
	check(b2.try_swap(10, 0), "pode mover bloco para célula vazia")
	run_for(b2, 1.0)
	check(b2.grid[11][1] != null and b2.grid[11][1].t == 2, "bloco movido para o vazio caiu")
	b.free()
	b2.free()


func test_chain() -> void:
	var b = make()
	var got := []
	var finished := []
	b.blocks_cleared.connect(func(n, l, p, c): got.append([n, l]))
	b.chain_finished.connect(func(l): finished.append(l))
	# Fundo: 2 2 1 1 1 3 ; acima da coluna 2 há um 2 que cai e fecha 2 2 2.
	var bottom := [2, 2, 1, 1, 1, 3]
	var above := [4, 3, 2, 0, 4, 0]
	for c in 6:
		place(b, 11, c, bottom[c])
		place(b, 10, c, above[c])
	run_for(b, 4.0)
	check(got.size() >= 2, "dois matches aconteceram (%d)" % got.size())
	if got.size() >= 2:
		check(got[0][1] == 1 and got[1][1] == 2, "segundo match conta como chain x2")
	check(finished == [2], "fim de chain informado com nível 2")
	check(b.chain == 1, "contador de chain volta a 1")
	b.free()


func test_combo() -> void:
	var b = make()
	var got := []
	b.blocks_cleared.connect(func(n, l, p, c): got.append(n))
	# L de 5 blocos: horizontal 3 + vertical 3 compartilhando a quina
	place(b, 11, 0, 3); place(b, 11, 1, 3); place(b, 11, 2, 3)
	place(b, 10, 0, 3); place(b, 9, 0, 3)
	b.step(DT)
	check(b.rise_pause > 0.5, "combo dá pausa na subida (%.2f s)" % b.rise_pause)
	run_for(b, 1.5)
	check(got.size() == 1 and got[0] == 5, "combo em L conta 5 blocos")
	b.free()


func test_rise_shift() -> void:
	var b = make()
	b.next_row = [0, 1, 2, 3, 4, 0]
	place(b, 11, 0, 4); place(b, 11, 1, 3)
	b.rise_speed = 60.0
	b.rise_offset = b.CELL - 0.5
	b.step(DT)
	check(b.grid[10][0] != null and b.grid[10][0].t == 4, "fileira sobe uma linha")
	check(b.grid[11][2] != null and b.grid[11][2].t == 2, "nova fileira entra por baixo")
	check(b.rise_offset < 2.0, "offset reinicia após subir")
	b.free()


func test_top_out() -> void:
	var b = make()
	var topped := [false]
	b.topped_out.connect(func(): topped[0] = true)
	fill_no_match(b, 1)
	check(b.find_matches().is_empty(), "padrão de enchimento sem match")
	b.rise_speed = 400.0
	run_for(b, 1.0)
	check(not topped[0], "carência: ainda não perdeu em 1 s")
	run_for(b, 2.5)
	check(topped[0] and b.over, "perde quando a pilha encosta no topo")
	b.free()


func test_drag() -> void:
	var b = make()
	var row := [0, 1, 2, 3, 4, 1]
	for c in 6:
		place(b, 11, c, row[c])
	b.press(Vector2(40, 11 * 80 + 40))
	check(b.drag_active, "toque inicia arraste")
	b.drag(Vector2(40 + 80 * 3, 11 * 80 + 40))
	check(b.grid[11][3] != null and b.grid[11][3].t == 0, "arrastar 3 colunas leva o bloco junto")
	check(b.grid[11][0].t == 1 and b.grid[11][1].t == 2 and b.grid[11][2].t == 3, "os outros deslizam uma casa")
	b.free()


func test_powers() -> void:
	var b = make()
	var got := []
	b.blocks_cleared.connect(func(n, l, p, c): got.append([n, p]))
	fill_no_match(b, 6)
	var counts: Array = b.idle_counts()
	var most: int = counts.max()
	var n: int = b.power_clear_most_common()
	check(n == most and got.size() == 1 and got[0][1] == true, "Rá limpa o símbolo mais comum (%d)" % n)
	b.free()

	var b2 = make()
	fill_no_match(b2, 6)
	var before: Array = b2.idle_counts()
	var changed: int = b2.power_transmute()
	var after: Array = b2.idle_counts()
	var present := 0
	for x in after:
		if x > 0:
			present += 1
	check(changed > 0 and present == 4, "Ísis converte um símbolo inteiro (%d blocos)" % changed)
	b2.free()

	var b3 = make()
	fill_no_match(b3, 5)
	var cleared: int = b3.power_clear_top(3)
	run_for(b3, 2.0)
	check(cleared == 18, "Anúbis marca 3 fileiras (18 blocos)")
	check(not b3.row_occupied(5) and not b3.row_occupied(7) and b3.row_occupied(8), "fileiras do topo sumiram")
	b3.free()


func test_revive() -> void:
	var b = make()
	fill_no_match(b, 0)
	b.over = true
	b.revive()
	check(not b.over and b.rise_pause >= 3.0, "continuar reabre o jogo e congela subida")
	run_for(b, 1.5)
	check(not b.row_occupied(0) and not b.row_occupied(3) and b.row_occupied(4), "continuar limpa 4 fileiras do topo")
	b.free()


func test_data() -> void:
	var d = DataScript.new()
	var ids := {}
	var ok := true
	for r in d.RELICS:
		if ids.has(r.id) or not d.RARITY_WEIGHTS.has(r.rarity):
			ok = false
		ids[r.id] = true
	check(ok, "relíquias com id único e raridade válida")
	for id in d.STARTING_RELICS:
		check(ids.has(id), "relíquia inicial existe: " + id)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var tally := {"common": 0, "rare": 0, "legendary": 0}
	for i in 10000:
		tally[d.roll_rarity(rng)] += 1
	check(abs(tally.common - 6000) < 300 and abs(tally.rare - 3000) < 300 and abs(tally.legendary - 1000) < 200,
		"sorteio do altar segue 60/30/10 (%s)" % str(tally))
	d.free()


func test_hang() -> void:
	var b = make()
	place(b, 9, 0, 4); place(b, 10, 0, 4); place(b, 11, 0, 4)
	place(b, 8, 0, 1)
	run_for(b, 0.62)
	check(b.grid[8][0] != null and b.grid[8][0].s == b.S.FALL, "bloco flutua depois do trio sumir")
	run_for(b, 1.0)
	check(b.grid[11][0] != null and b.grid[11][0].t == 1, "depois de flutuar, cai até o fundo")
	b.free()


func test_slip_under_hover() -> void:
	# Trio vertical na coluna 2 some; o bloco de cima flutua. Durante a flutuação o jogador
	# empurra um bloco para baixo dele, e o encaixe forma um trio que conta como chain.
	var b = make()
	var got := []
	b.blocks_cleared.connect(func(n, l, p, c): got.append(l))
	place(b, 9, 2, 3); place(b, 10, 2, 3); place(b, 11, 2, 3)
	place(b, 8, 2, 0)
	place(b, 11, 0, 1); place(b, 11, 1, 2); place(b, 11, 3, 4)
	place(b, 10, 3, 0); place(b, 10, 4, 0)
	place(b, 11, 4, 1); place(b, 11, 5, 2)
	run_for(b, 0.6)
	var hovering: bool = b.grid[8][2] != null and b.grid[8][2].s == b.S.FALL
	check(hovering, "bloco acima do trio está flutuando")
	# Empurra o bloco (11,1) para o vão (11,2), embaixo do bloco que flutua.
	check(b.try_swap(11, 1), "pode trocar embaixo de bloco flutuando")
	run_for(b, 2.0)
	check(got.size() >= 2 and got[1] == 2, "flutuante cai no encaixe e fecha trio como chain x2 (%s)" % str(got))
	b.free()


func test_raise_now() -> void:
	var b = make()
	b.next_row = [0, 1, 2, 3, 4, 0]
	place(b, 11, 0, 4)
	check(b.raise_now(), "subida manual aceita")
	check(b.grid[10][0] != null and b.grid[10][0].t == 4 and b.grid[11][1].t == 1, "subida manual empurra uma fileira")
	fill_no_match(b, 0)
	check(not b.raise_now(), "não sobe com o topo ocupado")
	b.free()


func test_items() -> void:
	var cases := {
		"raio_solar": 6, "disco_flamejante": 6, "mangual": 9, "balanca_maat": 6,
	}
	for id in cases:
		var b = make()
		fill_no_match(b, 6)
		var n: int = b.apply_item(id, Vector2i(2, 8))
		check(n == cases[id], "%s destrói %d blocos (%d)" % [id, cases[id], n])
		b.free()
	var b1 = make()
	fill_no_match(b1, 6)
	check(b1.apply_item("chuva_fogo", Vector2i(0, 0)) == 6, "chuva_fogo destrói 6 blocos")
	b1.free()
	var b2 = make()
	fill_no_match(b2, 6)
	check(b2.apply_item("agua_nilo", Vector2i(0, 0)) == 6, "agua_nilo remove a fileira de cima")
	b2.free()
	var b3 = make()
	fill_no_match(b3, 6)
	var changed: int = b3.apply_item("no_tyet", Vector2i(2, 8))
	check(changed == 4 and not b3.find_matches().is_empty(), "no_tyet converte 4 vizinhos e forma match")
	b3.free()
	var b4 = make()
	for r in range(4, 12):
		place(b4, r, 0, (r + 1) % 5)
	place(b4, 11, 1, 2); place(b4, 11, 2, 3)
	var moved: int = b4.apply_item("asas_isis", Vector2i(0, 0))
	var hmax := 0
	var hmin := 99
	for c in 6:
		hmax = maxi(hmax, b4.column_height(c))
		hmin = mini(hmin, b4.column_height(c))
	check(moved > 0 and hmax - hmin <= 1, "asas_isis nivela a pilha (%d movidos, %d..%d)" % [moved, hmin, hmax])
	b4.free()
	var b5 = make()
	fill_no_match(b5, 6)
	var jar: int = b5.apply_item("jarro_canopico", Vector2i(0, 0))
	check(jar >= 4, "jarro_canopico suga o símbolo mais comum do topo (%d)" % jar)
	b5.free()
	var b6 = make()
	fill_no_match(b6, 9)
	var n6: int = b6.apply_item("mangual", Vector2i(2, 2))
	check(n6 == 6, "item tocado acima da pilha usa o bloco mais alto da coluna (%d)" % n6)
	b6.free()
