extends SceneTree
## Feira do Nilo inside a real run, for the review videos and stills (scripts/modes/shop_effects.gd, scripts/fx/shop_blocks.gd).
##   python gd.py movie <wt> res://tests/probe_shop_run.gd out.mp4 --frames 900 -- --scene=visit --god=ra
## --scene=visit    a match reaches phase 5: banner, relic, fair, two purchases with a new draw between them, back to the board
##        blocks    the bought blocks on the board: spell vessel, eclipse, rainbow, and a rock under the Blacksmith's Blow
##        ink       Living Ink: the player taps a side, then the edge, where it is automatic
##        still     the three new blocks beside normal stones, one per symbol
## --lang=pt_BR|en  --big (Extra large text)  --out=DIR saves stills (needs a window, no movie)

const Catalog = preload("res://scripts/ui/shop_catalog.gd")

var a := {}
var g
var B
var R := 0


func _initialize() -> void:
	for s in OS.get_cmdline_user_args():
		var kv := s.trim_prefix("--").split("=")
		a[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_run.call_deferred()


## Seconds of the game's own frames, so a movie and a window show the same.
func _wait(s: float) -> void:
	var left := s
	while left > 0.0:
		await process_frame
		left -= root.get_process_delta_time() / maxf(0.05, Engine.time_scale)


func _shot(n: String) -> void:
	if a.has("out"):
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png(String(a.out).path_join(n + ".png"))


func _mouse(pos: Vector2, down := -1) -> void:
	var ev: InputEventMouse = InputEventMouseMotion.new() if down < 0 else InputEventMouseButton.new()
	if down >= 0:
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down == 1
	ev.position = root.get_final_transform() * pos
	ev.global_position = ev.position
	Input.parse_input_event(ev)


func _click(pos: Vector2, hover := 0.5) -> void:
	_mouse(pos)
	await _wait(hover)
	_mouse(pos, 1)
	await _wait(0.1)
	_mouse(pos, 0)


## Bottom rows of the board, top to bottom: symbols 0-5, "." is empty. `sp` puts special blocks: Vector2i(col, row from the
## bottom) -> kind.
func _fill(rows: Array, sp := {}) -> void:
	for r in B.ROWS:
		for c in B.COLS:
			B.grid[r][c] = null
	for i in rows.size():
		for c in B.COLS:
			if rows[i][c] != ".":
				B.grid[B.ROWS - rows.size() + i][c] = B.new_block(int(rows[i][c]))
	for p in sp:
		B.grid[R - p.y][p.x].sp = sp[p]


func _run() -> void:
	await process_frame
	root.get_node("Locale").apply(a.get("lang", "pt_BR"))
	if a.has("big"):
		root.get_node("Settings").values["text_size"] = 2
	root.get_node("Save").shop_coins = 465
	if a.has("out"):
		DirAccess.make_dir_recursive_absolute(a.out)
	g = load("res://scripts/game_3d.gd").new(a.get("god", "ra"), false, {}, "")
	g.probe_lock = a.has("out")   # a window that loses the focus does not pause
	root.add_child(g)
	await _wait(0.5)
	g.skip_intro()
	B = g.board
	R = B.ROWS - 1
	g.demo_reset(11, 6)
	B.types = 6
	await _wait(0.8)
	await call("_scene_" + String(a.get("scene", "visit")))
	quit()


func _scene_visit() -> void:
	var data = root.get_node("Data")
	g.phase = 4
	g._apply_rise()
	g.score = data.phase_start_points(5) - 60
	g.shown_score = float(g.score)
	g.spells.next_upgrade_score = 1 << 30
	_fill(["..4...", "240453", "031452", "214035", "325143", "140325", "513204"])
	g.shop.visit = {"phase": 5, "offers": ["vessel", "offering", "blacksmith"], "sold": [false, false, false], "ad": true,
		"entered": false, "level": false, "rng": []}
	await _wait(1.0)
	B.grid[R - 5][2].t = 1
	B.grid[R - 6][2].t = 1
	B.grid[R - 5][1].t = 4
	B.grid[R - 5][3].t = 1
	B.grid[R - 4][2].t = 0
	B.grid[R - 5][4].t = 4
	B.grid[R - 4][3].t = 4
	B.grid[R - 5][2].t = 4
	B.try_swap(R - 5, 3)      # eye, eye, eye
	while not g.choosing_upgrade:
		await process_frame
	await _wait(2.3)
	await _shot("1_reliquia")
	g.relic_layer.choose(1)
	while not g.shop.visiting():
		await process_frame
	var ui = g.shop.visit_ui.ui
	var at := func(p: Vector2) -> Vector2: return ui.get_global_transform() * p
	await _wait(2.4)
	await _shot("2_portao")
	await _click(at.call(ui.enter_click_pos()))
	await _wait(2.2)
	await _shot("3_feira")
	await _click(at.call(ui.card_center(0)), 0.9)
	await _wait(1.8)
	await _shot("4_comprado")
	await _click(at.call(ui.reroll_click_pos()), 0.4)
	await _wait(2.2)
	await _click(at.call(ui.card_center(1)), 0.9)
	await _wait(1.8)
	await _shot("5_segunda")
	await _click(at.call(ui.close_click_pos()), 0.4)
	while g.shop.visiting():
		await process_frame
	await _wait(0.6)
	await _shot("6_volta")
	g._pillar_raise()
	await _wait(2.4)
	g._pillar_raise()
	await _wait(1.6)
	await _shot("7_bloco_sobe")


## The cards of rising blocks owned; the player raises the rows by the pillar.
func _scene_blocks() -> void:
	g.shop.owned = {"vessel": 1, "eclipse": 1, "rainbow": 1, "blacksmith": 1}
	g.shop.next_in = {"vessel": 99, "eclipse": 99, "rainbow": 99}
	g._recompute_relic_mods()
	for sid in g.spells.order:
		g.spells.spells[sid].charge = 22.0
	# 1. the vessel comes from below and fills its spell
	var v: int = root.get_node("Data").spell_def(g.spells.order[1]).symbol
	var w := (v + 1) % 6
	var x := (v + 2) % 6
	_fill([])
	for c in B.COLS:
		B.grid[R][c] = B.new_block([w, x, w, x, w, x][c])
		B.grid[R - 1][c] = B.new_block([x, w, v, w, x, w][c])
	B.grid[R - 2][1] = B.new_block(v)
	for c in B.COLS:
		B.next_row[c] = [x, w, x, v, w, x][c]
	B.next_coin_col = -1
	B.next_specials = {3: "vessel"}
	await _wait(1.6)
	await _shot("1_vindo")
	g._pillar_raise()
	await _wait(1.3)
	await _shot("2_vaso")
	B.grid[R - 1][3].t = v
	B.grid[R - 2][3].t = w
	B.grid[R - 2][2].t = v
	B.grid[R - 3][1] = null
	B.grid[R - 2][3].t = v
	B.grid[R - 1][3].t = w
	B.try_swap(R - 2, 2)
	await _wait(0.4)
	B.grid[R - 1][3].t = v
	B.grid[R - 2][3].t = v
	B._pending_move = true
	await _wait(2.8)
	# 2. the eclipse: the rise, the sun and the clocks stop while the player goes on
	B.rise_pause = 0.0
	_fill(["....2.", ".1..3.", "041025", "250354", "430125", "102341"], {Vector2i(1, 2): "eclipse"})
	B.grid[R - 2][3].t = 5
	B.grid[R - 2][2].t = 0
	B.grid[R - 3][2].t = 5
	B.grid[R - 2][0].t = 2
	B.grid[R - 2][4].t = 3
	B.grid[R - 2][5].t = 1
	await _wait(1.8)
	await _shot("3_eclipse")
	B.grid[R - 2][2].t = 5
	B._pending_move = true
	await _wait(1.3)
	await _shot("4_dia_escuro")
	B.grid[R][0].t = 4
	B.grid[R][1].t = 4
	B.grid[R][2].t = 0
	B.grid[R][3].t = 4
	await _wait(0.2)
	B.try_swap(R, 2)
	await _wait(3.4)
	B.rise_pause = 1e9
	# 3. the rainbow closes a line, and a rock pays
	_fill(["3.....", "1..4..", "054215", "213254", "431025"], {Vector2i(3, 1): "wild", Vector2i(1, 0): "scale"})
	B.grid[R - 1][2].t = 1
	B.grid[R - 1][4].t = 0
	B.grid[R - 1][5].t = 1
	await _wait(1.4)
	await _shot("5_arco_iris")
	B.try_swap(R - 1, 4)
	await _wait(1.8)
	for i in 10:
		B.tap_rock(Vector2i(1, R))
		await _wait(0.14)
	await _shot("6_ferreiro")
	await _wait(1.8)


func _scene_ink() -> void:
	g.shop.owned["ink"] = 1
	g.shop.next_in["ink"] = 99
	# column 2 holds the ink; below it 3 rows trade with a neighbour
	_fill(["..3...", "0.3...", "150421", "254103", "310542", "423051"], {Vector2i(2, 3): "livingink"})
	B.grid[R - 3][1].t = 0
	B.grid[R - 3][0].t = 5
	B.grid[R - 3][3].t = 4
	await _wait(2.0)
	await _shot("1_tinta")
	B.grid[R - 3][3].t = 0
	B._pending_move = true
	var t := 0.0
	while g.shop.ink_choice.is_empty() and t < 4.0:
		await process_frame
		t += root.get_process_delta_time()
	await _wait(1.5)
	await _shot("2_escolha")
	await _click(Vector2(g.shop.column_x(4), 700), 0.1)
	await _wait(0.2)
	await _shot("3_corre")
	await _wait(2.8)
	# at the edge it is automatic
	_fill(["2.....", "031...", "154321", "243105"], {Vector2i(0, 2): "livingink"})
	B.grid[R - 2][1].t = 0
	B.grid[R - 2][2].t = 1
	await _wait(1.8)
	B.grid[R - 2][2].t = 0
	B._pending_move = true
	await _wait(3.6)


func _scene_still() -> void:
	_fill(["012345", "123450", "012345", "123450", "012345", "123450", "012345"])
	for c in 6:
		B.grid[R - 6][c].sp = "livingink"
		B.grid[R - 4][c].sp = "vessel"
		B.grid[R - 2][c].sp = "eclipse"
	B.running = false
	await _wait(1.5)
	await _shot("blocos")
