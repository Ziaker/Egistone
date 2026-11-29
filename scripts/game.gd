extends Control
## Partida no modo infinito: HUD, deus e poder, fases por pontos com relíquias, rerolls,
## itens que caem do céu, pausa, subida manual pelos pilares, fim de jogo.

signal back_to_menu
signal play_again(god_id: String)

const DrawBox = preload("res://scripts/draw_box.gd")
const SkyItem = preload("res://scripts/sky_item.gd")

const BASE_RISE := 10.0        # px/s na fase 1 (1 fileira a cada 8 s)
const RISE_GROWTH := 1.15      # +15% de velocidade por fase
const BOARD_POS := Vector2(120, 210)
const FREE_REROLLS := 1
const AD_REROLLS := 2
const ITEM_FALL_SPEED := 70.0
const SWIPE_DIST := 60.0
const PILLAR_X := [18.0, 618.0]
const PILLAR_W := 84.0

var god: Dictionary
var board: Board
var score := 0
var coins_run := 0
var level := 1
var level_from := 0.0
var level_at := Data.FIRST_LEVEL_SCORE
var level_step := Data.FIRST_LEVEL_SCORE
var power := 0.0
var relics: Array = []
var mods := {}
var free_retries := 0
var ad_continue_used := false
var state := "play"            # play | choose | paused | over
var offer: Array = []
var free_rerolls := 0
var ad_rerolls := 0
var earned := 0
var finalized := false
var rng := RandomNumberGenerator.new()
var items: Array = []
var item_timer := 0.0
var shake := 0.0
var pillar_glow := [0.0, 0.0]
var time := 0.0
var autopause := true

var score_lbl: Label
var level_lbl: Label
var phase_bar: ProgressBar
var coins_lbl: Label
var relic_lbl: Label
var relic_strip: Control
var power_bar: ProgressBar
var power_btn: Button
var pause_btn: Button
var board_overlay: Control
var overlay: Control


func _init(god_id: String = "ra") -> void:
	god = Data.god(god_id)


func _ready() -> void:
	rng.randomize()
	autopause = not ("--capture" in OS.get_cmdline_user_args())
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Ui.make_theme()
	_recompute_mods()
	board = Board.new()
	board.position = BOARD_POS
	board.colors = Data.SYMBOL_COLORS
	add_child(board)
	board.setup()
	board.rise_speed = BASE_RISE
	board.blocks_cleared.connect(_on_cleared)
	board.topped_out.connect(_on_topped_out)
	board_overlay = DrawBox.new(_draw_board_overlay, board.size)
	board_overlay.position = BOARD_POS
	add_child(board_overlay)
	_apply_rise()
	_build_pillar_zones()
	_build_hud()
	item_timer = rng.randf_range(Data.ITEM_MIN_TIME, Data.ITEM_MAX_TIME)


func _build_hud() -> void:
	var name_lbl := Ui.label(god.name, 34, Ui.GOLD)
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_lbl.position = Vector2(116, 44)
	name_lbl.size = Vector2(130, 44)
	add_child(name_lbl)
	var title_lbl := Ui.label(god.title, 18, Ui.CREAM.darkened(0.3))
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_lbl.position = Vector2(116, 86)
	title_lbl.size = Vector2(170, 30)
	add_child(title_lbl)

	var cap := Ui.label("PONTOS", 20, Ui.CREAM.darkened(0.25))
	cap.position = Vector2(250, 26)
	cap.size = Vector2(220, 28)
	add_child(cap)
	score_lbl = Ui.label("0", 46, Ui.CREAM)
	score_lbl.position = Vector2(250, 54)
	score_lbl.size = Vector2(220, 60)
	add_child(score_lbl)

	level_lbl = Ui.label("FASE 1", 30, Ui.GOLD)
	level_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	level_lbl.position = Vector2(480, 26)
	level_lbl.size = Vector2(220, 40)
	add_child(level_lbl)
	phase_bar = ProgressBar.new()
	phase_bar.show_percentage = false
	phase_bar.position = Vector2(530, 72)
	phase_bar.size = Vector2(170, 16)
	add_child(phase_bar)
	coins_lbl = Ui.label("Moedas: 0", 22, Ui.CREAM)
	coins_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	coins_lbl.position = Vector2(480, 94)
	coins_lbl.size = Vector2(220, 30)
	add_child(coins_lbl)

	relic_lbl = Ui.label("Relíquias: nenhuma ainda", 20, Ui.CREAM.darkened(0.2))
	relic_lbl.position = Vector2(120, 140)
	relic_lbl.size = Vector2(480, 56)
	add_child(relic_lbl)
	relic_strip = DrawBox.new(_draw_relic_strip, Vector2(480, 56))
	relic_strip.position = Vector2(120, 140)
	add_child(relic_strip)

	pause_btn = Button.new()
	pause_btn.text = "II"
	pause_btn.position = Vector2(628, 142)
	pause_btn.size = Vector2(72, 52)
	pause_btn.add_theme_font_size_override("font_size", 28)
	pause_btn.pressed.connect(_pause)
	add_child(pause_btn)

	power_bar = ProgressBar.new()
	power_bar.show_percentage = false
	power_bar.max_value = 100
	power_bar.position = Vector2(120, 1188)
	power_bar.size = Vector2(480, 76)
	power_bar.add_theme_stylebox_override("fill", Ui.box((god.color as Color).darkened(0.15), Color(0, 0, 0, 0), 0, 14, 0))
	power_bar.add_theme_stylebox_override("background", Ui.box(Color("2a1e12"), Ui.GOLD.darkened(0.3), 3, 14, 0))
	add_child(power_bar)
	power_btn = Button.new()
	power_btn.position = power_bar.position
	power_btn.size = power_bar.size
	for st in ["normal", "hover", "pressed", "disabled", "focus", "hover_pressed"]:
		power_btn.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	power_btn.add_theme_color_override("font_disabled_color", Ui.CREAM)
	power_btn.add_theme_font_size_override("font_size", 26)
	power_btn.pressed.connect(_use_power)
	add_child(power_btn)
	_update_hud()


func _build_pillar_zones() -> void:
	for i in 2:
		var z := Control.new()
		z.position = Vector2(PILLAR_X[i] - 14, 186)
		z.size = Vector2(PILLAR_W + 28, 1000)
		z.mouse_filter = Control.MOUSE_FILTER_STOP
		z.set_meta("start_y", -1.0)
		z.gui_input.connect(_on_pillar_input.bind(z, i))
		add_child(z)


func _on_pillar_input(event: InputEvent, z: Control, idx: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		z.set_meta("start_y", event.position.y if event.pressed else -1.0)
	elif event is InputEventMouseMotion:
		var sy: float = z.get_meta("start_y")
		if sy >= 0.0 and sy - event.position.y >= SWIPE_DIST:
			z.set_meta("start_y", event.position.y)
			raise_stack(idx)


## Swipe para cima num pilar: sobe a pilha uma fileira (+1 ponto).
func raise_stack(idx: int = 0) -> bool:
	if state != "play":
		return false
	if board.raise_now():
		score += 1
		pillar_glow[idx] = 1.0
		return true
	return false


func _notification(what: int) -> void:
	if not autopause:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_pause()


func _process(delta: float) -> void:
	time += delta
	for i in 2:
		pillar_glow[i] = maxf(0.0, pillar_glow[i] - delta * 2.5)
	if state == "play":
		_check_level()
		_update_items(delta)
	if shake > 0.0:
		shake = maxf(0.0, shake - delta * 2.5)
		position = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * shake * 10.0
	elif position != Vector2.ZERO:
		position = Vector2.ZERO
	_update_hud()
	queue_redraw()
	board_overlay.queue_redraw()
	relic_strip.queue_redraw()


func _update_hud() -> void:
	score_lbl.text = str(score)
	level_lbl.text = "FASE %d" % level
	phase_bar.value = clampf((score - level_from) / (level_at - level_from), 0.0, 1.0) * 100.0
	coins_lbl.text = "Moedas: %d" % coins_run
	power_bar.value = power
	power_btn.disabled = power < 100.0 or state != "play"
	pause_btn.disabled = state != "play"
	relic_lbl.visible = relics.is_empty()
	if power >= 100.0:
		power_btn.text = "%s - TOQUE PARA USAR" % god.power.to_upper()
	else:
		power_btn.text = "%s  %d%%" % [god.power.to_upper(), int(power)]


# ---------------- Desenho do cenário ----------------

func _draw() -> void:
	var w := size.x
	var h := size.y
	# Parede do templo: blocos de arenito
	draw_rect(Rect2(0, 0, w, h), Color("2a1f15"))
	var row := 0
	var y := 0.0
	while y < h:
		var off := 0.0 if row % 2 == 0 else 45.0
		var x := -off
		while x < w:
			var shade := 0.04 * float((int(x) * 7 + row * 13) % 5)
			draw_rect(Rect2(x + 2, y + 2, 86, 36), Color("3a2b1c").lightened(shade))
			x += 90.0
		y += 40.0
		row += 1
	# Sombra de cima e de baixo para profundidade
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, 260), Vector2(0, 260)]),
		PackedColorArray([Color(0.04, 0.05, 0.1, 0.9), Color(0.04, 0.05, 0.1, 0.9), Color(0.04, 0.05, 0.1, 0.0), Color(0.04, 0.05, 0.1, 0.0)]))
	draw_polygon(PackedVector2Array([Vector2(0, h - 160), Vector2(w, h - 160), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color(0, 0, 0, 0.7), Color(0, 0, 0, 0.7)]))
	# Tochas ao lado da barra de poder
	for tx in [60.0, 660.0]:
		_draw_torch(Vector2(tx, 1236))
	var top := BOARD_POS.y
	var bottom := BOARD_POS.y + Board.ROWS * Board.CELL
	for i in 2:
		_draw_pillar(PILLAR_X[i], top, bottom, pillar_glow[i])
	# Moldura dourada do tabuleiro
	var frame := Rect2(BOARD_POS - Vector2(8, 8), Vector2(Board.COLS * Board.CELL, Board.ROWS * Board.CELL) + Vector2(16, 16))
	var fc := Ui.GOLD
	if board != null and board.in_danger():
		fc = Ui.GOLD.lerp(Color("ff3b2a"), 0.5 + 0.5 * sin(board.anim_time * 8.0))
	draw_rect(frame, fc, false, 6.0)
	draw_rect(frame.grow(-5), Color(0, 0, 0, 0.6), false, 3.0)
	# Medalhão com retrato do deus
	var mc := Vector2(60, 84)
	draw_circle(mc, 46, (god.color as Color).darkened(0.45))
	Art.draw_portrait(self, mc, 42, god.id)
	draw_arc(mc, 46, 0, TAU, 48, Ui.GOLD, 4.0, true)


func _draw_torch(base: Vector2) -> void:
	var flick := 0.5 + 0.25 * sin(time * 11.0 + base.x) + 0.25 * sin(time * 17.3 + base.x * 0.3)
	draw_circle(base + Vector2(0, -40), 70 + flick * 10, Color(1, 0.55, 0.15, 0.07))
	draw_circle(base + Vector2(0, -40), 40 + flick * 6, Color(1, 0.6, 0.2, 0.12))
	draw_colored_polygon(PackedVector2Array([base + Vector2(-16, -22), base + Vector2(16, -22),
		base + Vector2(8, 0), base + Vector2(-8, 0)]), Color("8a6a3c"))
	draw_rect(Rect2(base + Vector2(-5, 0), Vector2(10, 26)), Color("5e4423"))
	var fh := 34.0 + flick * 12.0
	draw_colored_polygon(PackedVector2Array([base + Vector2(-13, -22), base + Vector2(13, -22),
		base + Vector2(sin(time * 9.0) * 4, -22 - fh)]), Color("ff7a1a"))
	draw_colored_polygon(PackedVector2Array([base + Vector2(-7, -22), base + Vector2(7, -22),
		base + Vector2(sin(time * 12.0) * 3, -22 - fh * 0.6)]), Color("ffd86a"))


func _draw_pillar(x0: float, top: float, bottom: float, glow: float) -> void:
	var w := PILLAR_W
	var stone := Color("9c7a48").lerp(Color("e6c47a"), glow * 0.6)
	draw_rect(Rect2(x0, top + 40, w, bottom - top - 80), stone)
	for k in range(1, 4):
		var x := x0 + k * w / 4.0
		draw_line(Vector2(x, top + 40), Vector2(x, bottom - 40), Color("7d5f35"), 3.0)
	draw_colored_polygon(PackedVector2Array([Vector2(x0 - 6, top), Vector2(x0 + w + 6, top),
		Vector2(x0 + w, top + 40), Vector2(x0, top + 40)]), Color("c9a25e"))
	draw_rect(Rect2(x0 - 8, top - 12, w + 16, 14), Ui.GOLD.darkened(0.2))
	draw_rect(Rect2(x0 - 5, bottom - 40, w + 10, 40), Color("c9a25e"))
	draw_rect(Rect2(x0 - 8, bottom - 4, w + 16, 14), Ui.GOLD.darkened(0.2))
	for i in 6:
		var c := Vector2(x0 + w / 2.0, top + 120 + i * 140)
		draw_rect(Rect2(c - Vector2(30, 34), Vector2(60, 68)), Color("8a6a3c"))
		Ui.draw_symbol(self, c, i, 20, Color("5e4423"), Color("8a6a3c"))
	# Dica de swipe: setas subindo na base do pilar
	var a := 0.25 + 0.2 * sin(time * 3.0) + glow * 0.6
	for k in 2:
		var cy := bottom - 56 - k * 16 - fmod(time * 12.0, 16.0)
		var cx := x0 + w / 2.0
		draw_polyline(PackedVector2Array([Vector2(cx - 12, cy + 8), Vector2(cx, cy - 4), Vector2(cx + 12, cy + 8)]),
			Color(1, 0.95, 0.75, a), 4.0, true)


func _draw_board_overlay(ci: Control) -> void:
	# Barra do tempo de pilha parada
	if board.rise_pause > 0.0 and state == "play":
		var frac := clampf(board.rise_pause / Board.MAX_STOP, 0.0, 1.0)
		var w := (Board.COLS * Board.CELL - 40.0) * frac
		ci.draw_rect(Rect2(20, 10, Board.COLS * Board.CELL - 40.0, 12), Color(0, 0, 0, 0.5))
		ci.draw_rect(Rect2(20, 10, w, 12), Color("6fd6ff"))
		ci.draw_string(ThemeDB.fallback_font, Vector2(20, 46), "PILHA PARADA  %.1f s" % board.rise_pause,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("cfefff"))


func _draw_relic_strip(ci: Control) -> void:
	if relics.is_empty():
		return
	var counts := {}
	var order := []
	for id in relics:
		if not counts.has(id):
			counts[id] = 0
			order.append(id)
		counts[id] += 1
	var step := 56.0
	var x0 := ci.size.x * 0.5 - (order.size() - 1) * step * 0.5
	for i in order.size():
		var c := Vector2(x0 + i * step, 28)
		var r: Dictionary = Data.relic(order[i])
		ci.draw_circle(c, 24, Color("231910"))
		ci.draw_arc(c, 24, 0, TAU, 32, Data.RARITY_COLORS[r.rarity], 3.0, true)
		Art.draw_relic_icon(ci, c, 14, order[i])
		if counts[order[i]] > 1:
			ci.draw_string(ThemeDB.fallback_font, c + Vector2(8, 24), "x%d" % counts[order[i]],
				HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Ui.CREAM)


# ---------------- Pontuação, fases e poder ----------------

func _score_mult() -> float:
	return 1.0 + mods.score_mult + (0.15 if god.id == "ra" else 0.0)


func _on_cleared(count: int, chain_level: int, from_power: bool, center: Vector2) -> void:
	var pts := float(count * 10)
	if not from_power:
		if count > 3:
			pts += (count - 3) * 30 * (1.0 + mods.combo_mult)
		if chain_level >= 2:
			pts += 50 * chain_level * chain_level * (1.0 + mods.chain_mult)
	var gained := int(round(pts * _score_mult()))
	score += gained
	if not from_power:
		var charge := count * 2.0
		if chain_level >= 2:
			charge += 12.0 * (chain_level - 1) * (1.5 if god.id == "isis" else 1.0)
		power = minf(100.0, power + charge * (1.0 + mods.power_mult))
		if chain_level >= 2:
			coins_run += 1 + int(mods.coin_chain)
	var at := BOARD_POS + center
	if chain_level >= 2:
		_badge("x%d" % chain_level, "CHAIN", at + Vector2(-50, -50), Color("ffd45a"))
		if chain_level >= 3:
			shake = maxf(shake, 0.35 + 0.1 * chain_level)
	if count > 3 and not from_power:
		_badge(str(count), "COMBO", at + Vector2(50, -50), Color("8fe3ff"))
		if count >= 5:
			shake = maxf(shake, 0.45)
	_popup("+%d" % gained, at + Vector2(0, 30), Ui.CREAM, 28)


func _check_level() -> void:
	if score >= level_at:
		level_from = level_at
		level_step *= Data.LEVEL_SCORE_GROWTH
		level_at += level_step
		_level_up()


func _use_power() -> void:
	if power < 100.0 or state != "play":
		return
	power = 0.0
	var times := 2 if mods.double_power else 1
	for i in times:
		match god.id:
			"ra":
				board.power_clear_most_common()
			"isis":
				board.power_transmute()
			"anubis":
				board.power_clear_top(3)
				board.rise_pause = maxf(board.rise_pause, 6.0)
	shake = maxf(shake, 0.7)
	_popup(god.power + "!", BOARD_POS + Vector2(240, 420), god.color.lightened(0.3), 52)


func _badge(big: String, small: String, at: Vector2, color: Color) -> void:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", Ui.box(Color(0.08, 0.05, 0.03, 0.92), color, 3, 12, 8))
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", -6)
	pc.add_child(vb)
	var l1 := Ui.label(big, 38, color)
	l1.autowrap_mode = TextServer.AUTOWRAP_OFF
	vb.add_child(l1)
	var l2 := Ui.label(small, 15, Ui.CREAM)
	l2.autowrap_mode = TextServer.AUTOWRAP_OFF
	vb.add_child(l2)
	add_child(pc)
	pc.reset_size()
	pc.position = at - pc.size * 0.5
	pc.position.x = clampf(pc.position.x, BOARD_POS.x, BOARD_POS.x + Board.COLS * Board.CELL - pc.size.x)
	pc.pivot_offset = pc.size * 0.5
	pc.scale = Vector2(0.3, 0.3)
	var tw := create_tween()
	tw.tween_property(pc, "scale", Vector2(1.15, 1.15), 0.12)
	tw.tween_property(pc, "scale", Vector2.ONE, 0.08)
	tw.tween_interval(0.45)
	tw.set_parallel(true)
	tw.tween_property(pc, "position:y", pc.position.y - 50.0, 0.5)
	tw.tween_property(pc, "modulate:a", 0.0, 0.5)
	tw.chain().tween_callback(pc.queue_free)


func _popup(text: String, at: Vector2, color: Color, font_size: int) -> void:
	var l := Ui.label(text, font_size, color)
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	l.add_theme_constant_override("outline_size", 10)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	l.size = Vector2(420, 70)
	l.position = at - l.size * 0.5
	l.position.x = clampf(l.position.x, 0.0, size.x - l.size.x)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(l)
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "position:y", l.position.y - 90.0, 1.0)
	tw.tween_property(l, "modulate:a", 0.0, 0.7).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


# ---------------- Itens que caem do céu ----------------

func _update_items(delta: float) -> void:
	item_timer -= delta
	if item_timer <= 0.0:
		item_timer = rng.randf_range(Data.ITEM_MIN_TIME, Data.ITEM_MAX_TIME)
		var list: Array = Data.ITEMS[god.id]
		spawn_item(list[rng.randi_range(0, list.size() - 1)].id)
	var keep := []
	for it in items:
		if not is_instance_valid(it):
			continue
		if it.fading >= 0.0:
			it.fading += delta
			it.modulate.a = 1.0 - it.fading / 0.6
			if it.fading >= 0.6:
				it.queue_free()
				continue
		else:
			it.position.y += ITEM_FALL_SPEED * delta
			it.position.x = it.base_x + sin(it.t * 2.2) * 14.0 - it.size.x * 0.5
			var col := clampi(int((it.base_x - BOARD_POS.x) / Board.CELL), 0, Board.COLS - 1)
			var top := board.column_top(col)
			var stack_y := BOARD_POS.y + (Board.ROWS * Board.CELL if top < 0 else top * Board.CELL - board.rise_offset)
			if it.center().y >= stack_y - 30.0:
				it.fading = 0.0
		keep.append(it)
	items = keep


func spawn_item(id: String, column: int = -1) -> Control:
	var it = SkyItem.new()
	it.item_id = id
	it.tint = god.color
	if column < 0:
		column = rng.randi_range(0, Board.COLS - 1)
	it.base_x = BOARD_POS.x + column * Board.CELL + Board.CELL * 0.5
	it.position = Vector2(it.base_x - it.size.x * 0.5, BOARD_POS.y - it.size.y * 0.5)
	it.collected.connect(_collect_item)
	add_child(it)
	if overlay != null:
		move_child(overlay, -1)
	items.append(it)
	return it


func _collect_item(it) -> void:
	if state != "play" or it.fading >= 0.0:
		return
	var local: Vector2 = it.center() - BOARD_POS
	var cell := board.pos_to_cell(local)
	if cell.x < 0:
		cell = Vector2i(clampi(int(local.x / Board.CELL), 0, Board.COLS - 1), -1)
	var n := board.apply_item(it.item_id, cell)
	board.burst(local, Color("ffd86a"), 24)
	shake = maxf(shake, 0.35)
	_popup(Data.item(it.item_id).name + "!", it.center(), Color("ffe08a"), 36)
	it.fading = 0.3
	it.modulate.a = 0.5
	print("item ", it.item_id, " afetou ", n, " blocos")


# ---------------- Relíquias ----------------

func _recompute_mods() -> void:
	mods = {"score_mult": 0.0, "combo_mult": 0.0, "chain_mult": 0.0, "power_mult": 0.0,
		"rise_mult": 1.0, "coin_chain": 0, "coin_mult": 0.0, "double_power": false}
	for id in relics:
		var m: Dictionary = Data.relic(id).mods
		for k in m:
			if k == "rise_mult":
				mods[k] *= m[k]
			elif k == "double_power":
				mods[k] = true
			elif mods.has(k):
				mods[k] += m[k]


func _apply_rise() -> void:
	if board != null:
		board.rise_mult = mods.rise_mult * (0.9 if god.id == "anubis" else 1.0)


func _level_up() -> void:
	level += 1
	board.types = 6 if level >= 3 else 5
	board.rise_speed = BASE_RISE * pow(RISE_GROWTH, level - 1)
	state = "choose"
	board.running = false
	board.drag_active = false
	free_rerolls = FREE_REROLLS
	ad_rerolls = AD_REROLLS
	offer = _roll_offer()
	_show_relic_panel()


func _roll_offer() -> Array:
	var pool := []
	for id in Save.unlocked:
		var r := Data.relic(id)
		if r.is_empty():
			continue
		if not r.stack and id in relics:
			continue
		pool.append(id)
	var out := []
	for i in 3:
		if pool.is_empty():
			break
		var id := Data.weighted_pick(pool, rng)
		out.append(id)
		pool.erase(id)
	return out


func _relic_button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := Ui.box(bg, border, 4, 14)
	sb.content_margin_left = 96
	return sb


func _show_relic_panel() -> void:
	var vb := _open_panel("FASE %d" % level, "A pilha agora sobe mais rápido. Escolha uma relíquia:")
	for id in offer:
		var r := Data.relic(id)
		var b := Button.new()
		b.text = "%s  (%s)\n%s" % [r.name, Data.RARITY_NAMES[r.rarity], r.desc]
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(580, 118)
		b.add_theme_font_size_override("font_size", 24)
		var rc: Color = Data.RARITY_COLORS[r.rarity]
		b.add_theme_stylebox_override("normal", _relic_button_style(Color("3a2a18"), rc))
		b.add_theme_stylebox_override("hover", _relic_button_style(Color("4a3620"), rc.lightened(0.3)))
		b.add_theme_stylebox_override("pressed", _relic_button_style(Color("5a3f1c"), rc.lightened(0.3)))
		var rid: String = id
		var fn := func(ci):
			ci.draw_circle(Vector2(36, 36), 34, Color("231910"))
			ci.draw_arc(Vector2(36, 36), 34, 0, TAU, 32, rc, 3.0, true)
			Art.draw_relic_icon(ci, Vector2(36, 36), 21, rid)
		var icon = DrawBox.new(fn, Vector2(72, 72))
		icon.position = Vector2(14, 23)
		b.add_child(icon)
		b.pressed.connect(_pick_relic.bind(id))
		vb.add_child(b)
	var rb := Button.new()
	rb.custom_minimum_size = Vector2(580, 72)
	rb.add_theme_font_size_override("font_size", 24)
	if free_rerolls > 0:
		rb.text = "Trocar opções (grátis)"
	elif ad_rerolls > 0:
		rb.text = "Trocar opções (assistir anúncio) - restam %d" % ad_rerolls
	else:
		rb.text = "Sem trocas nesta fase"
		rb.disabled = true
	rb.pressed.connect(_on_reroll)
	vb.add_child(rb)


func _on_reroll() -> void:
	if state != "choose":
		return
	if free_rerolls > 0:
		free_rerolls -= 1
		offer = _roll_offer()
		_show_relic_panel()
	elif ad_rerolls > 0:
		Ads.show_rewarded(func():
			ad_rerolls -= 1
			offer = _roll_offer()
			_show_relic_panel())


func _pick_relic(id: String) -> void:
	if state != "choose":
		return
	relics.append(id)
	var m: Dictionary = Data.relic(id).mods
	if m.has("power_now"):
		power = minf(100.0, power + m.power_now)
	if m.has("free_retry"):
		free_retries += int(m.free_retry)
	_recompute_mods()
	_apply_rise()
	_close_overlay()
	state = "play"
	board.running = true


# ---------------- Pausa ----------------

func _pause() -> void:
	if state != "play":
		return
	state = "paused"
	board.running = false
	board.drag_active = false
	var vb := _open_panel("PAUSA", "")
	var cont := _wide_button("Continuar")
	cont.pressed.connect(_resume)
	vb.add_child(cont)
	var menu := _wide_button("Sair para o menu")
	menu.pressed.connect(func():
		_compute_earned()
		_finalize()
		back_to_menu.emit())
	vb.add_child(menu)


func _resume() -> void:
	if state != "paused":
		return
	_close_overlay()
	state = "play"
	board.running = true


# ---------------- Fim de jogo ----------------

func _compute_earned() -> void:
	earned = int(floor((score / 150.0 + coins_run + level * 2) * (1.0 + mods.coin_mult)))


func _on_topped_out() -> void:
	if free_retries > 0:
		free_retries -= 1
		_revive("O Coração Pesado salvou você!")
		return
	state = "over"
	board.running = false
	_compute_earned()
	var vb := _open_panel("A PILHA DESABOU", "")
	vb.add_child(Ui.label("Pontos: %d" % score, 34, Ui.CREAM))
	vb.add_child(Ui.label("Fase alcançada: %d" % level, 26, Ui.CREAM))
	vb.add_child(Ui.label("Moedas ganhas: %d" % earned, 26, Ui.GOLD))
	if score > Save.best:
		vb.add_child(Ui.label("Novo recorde!", 28, Color("ffd45a")))
	if not ad_continue_used:
		var cont := _wide_button("Continuar (assistir anúncio)")
		cont.pressed.connect(func():
			Ads.show_rewarded(func():
				ad_continue_used = true
				_revive("De volta ao jogo!")))
		vb.add_child(cont)
	var again := _wide_button("Jogar de novo")
	again.pressed.connect(func():
		_finalize()
		play_again.emit(god.id))
	vb.add_child(again)
	var menu := _wide_button("Menu")
	menu.pressed.connect(func():
		_finalize()
		back_to_menu.emit())
	vb.add_child(menu)


func _revive(msg: String) -> void:
	_close_overlay()
	board.revive()
	state = "play"
	board.running = true
	_popup(msg, BOARD_POS + Vector2(240, 420), Color("ffd45a"), 40)


func _finalize() -> void:
	if finalized:
		return
	finalized = true
	Save.coins += earned
	Save.best = maxi(Save.best, score)
	Save.save_data()


# ---------------- Painéis ----------------

func _wide_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(580, 76)
	b.add_theme_font_size_override("font_size", 28)
	return b


func _open_panel(title: String, subtitle: String) -> VBoxContainer:
	_close_overlay()
	var root := ColorRect.new()
	root.color = Color(0, 0, 0, 0.6)
	add_child(root)
	root.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	var cc := CenterContainer.new()
	root.add_child(cc)
	cc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var pc := PanelContainer.new()
	cc.add_child(pc)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 16)
	pc.add_child(vb)
	vb.add_child(Ui.label(title, 44, Ui.GOLD))
	if subtitle != "":
		var s := Ui.label(subtitle, 24, Ui.CREAM)
		s.custom_minimum_size = Vector2(580, 0)
		vb.add_child(s)
	overlay = root
	return vb


func _close_overlay() -> void:
	if overlay != null:
		overlay.queue_free()
		overlay = null
