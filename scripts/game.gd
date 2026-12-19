extends Control
## A run: HUD, god and power, phases by score with relics, rerolls, sky items, Apep's attacks, pause,
## manual raise on the pillars, game over. Every visible text goes through tr() (locale/strings.csv).

signal back_to_menu
signal play_again(god_id: String, is_daily: bool)
signal play_stage(stage_id: String, god_id: String)

const DrawBox = preload("res://scripts/draw_box.gd")
const SkyItem = preload("res://scripts/sky_item.gd")

const BASE_RISE := 10.0        # px/s at phase 1 (one row every 8 s)
const RISE_GROWTH := 1.15      # +15% speed per phase
const BOARD_POS := Vector2(120, 210)
const FREE_REROLLS := 1
const AD_REROLLS := 2
const PITY_OFFERS := 4
const ITEM_FALL_SPEED := 70.0
const SWIPE_DIST := 60.0
const SHAKE_DECAY := 1.35
const SHAKE_MAX := Vector2(12.0, 9.0)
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
var reroll_tokens := 0
var chamber_name := ""
var chamber_power_bonus := 0.0
var chamber_rise_bonus := 0.0
var chamber_item_speed := 1.0
var earned := 0
var finalized := false
var rng := RandomNumberGenerator.new()
var rng_board := RandomNumberGenerator.new()
var rng_rewards := RandomNumberGenerator.new()
var rng_items := RandomNumberGenerator.new()
var board_seed := 0
var daily := false
var pending_run: Dictionary = {}
var run_save_timer := 0.0
var offers_since_legendary := 0
var max_chain := 1
var max_combo := 0
var items_collected := 0
var power_uses := 0
var was_saved := false
var level_at_save := 0
var scales_this_chain := 0
var apep_timer := 0.0
var toast_queue: Array = []
var region_tex: Texture2D
## Journey stage being played ({} in Endless and Daily).
var stage := {}
var stage_symbols := 0
var chains_made := 0
var scales_run := 0
var toasts_live := 0
var items: Array = []
var item_timer := 0.0
var trauma := 0.0
var shake_t := 0.0
var shake_offset := Vector2.ZERO
var score_shown := 0.0
var pillar_glow := [0.0, 0.0]
var time := 0.0
var autopause := true

var score_lbl: Label
var level_lbl: Label
var phase_bar: ProgressBar
var coins_lbl: Label
var relic_lbl: Label
var relic_strip: Control
var synergy_lbl: Label
var relic_hit: Control
var relic_tip: PanelContainer
var relic_tip_idx := -1
var symbol_info_box: PanelContainer
var power_bar: ProgressBar
var power_btn: Button
var pause_btn: Button
var board_overlay: Control
var overlay: Control


func _init(god_id: String = "ra", is_daily: bool = false, resume: Dictionary = {}, stage_id: String = "") -> void:
	stage = Journey.stage(stage_id) if stage_id != "" else {}
	god = Data.god(god_id)
	daily = is_daily
	pending_run = resume


func _ready() -> void:
	rng.randomize()
	board_seed = rng.randi()
	if daily:
		board_seed = int(Data.daily_run().seed)
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			var raw := arg.substr(7)
			if raw.is_valid_int():
				board_seed = raw.to_int()
	rng.seed = board_seed
	rng_board.seed = board_seed
	rng_rewards.seed = rng.randi()
	rng_items.seed = rng.randi()
	autopause = not ("--capture" in OS.get_cmdline_user_args())
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Ui.make_theme(god.accent)
	region_tex = load("res://assets/art/regions/bg_%s.png" % String(god.region))
	_recompute_mods()
	board = Board.new()
	board.position = BOARD_POS
	board.colors = Data.SYMBOL_COLORS
	add_child(board)
	board.setup(board_seed)
	board.rise_speed = BASE_RISE
	if not stage.is_empty():
		board_seed = hash(stage.id) & 0x7fffffff
		board.setup(board_seed)
		level = int(stage.level)
		board.types = 6 if level >= 3 else 5
		board.rise_speed = BASE_RISE * pow(RISE_GROWTH, level - 1)
	board.chain_finished.connect(func(lvl):
		if lvl >= 2:
			chains_made += 1)
	board.blocks_cleared.connect(_on_cleared)
	board.topped_out.connect(_on_topped_out)
	board.gold_cleared.connect(_on_gold_cleared)
	board.scales_cracked.connect(_on_scales_cracked)
	board.chain_finished.connect(func(_lvl): scales_this_chain = 0)
	Achievements.unlocked.connect(_on_achievement)
	board_overlay = DrawBox.new(_draw_board_overlay, board.size)
	board_overlay.position = BOARD_POS
	add_child(board_overlay)
	_apply_chamber()
	_build_pillar_zones()
	_build_hud()
	item_timer = rng_items.randf_range(Data.ITEM_MIN_TIME, Data.ITEM_MAX_TIME)
	apep_timer = _apep_interval()
	if not pending_run.is_empty():
		_restore_run()
	else:
		if god.id == "bastet":
			free_retries += 1
		var hour := int(Time.get_datetime_dict_from_system().hour)
		if hour < 4:
			_secret("secret_midnight")
	Settings.set_playing(true)


func _build_hud() -> void:
	var name_lbl := Ui.label(Data.god_name(god.id), 34, god.accent, "head")
	name_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	name_lbl.position = Vector2(116, 44)
	name_lbl.size = Vector2(130, 44)
	add_child(name_lbl)
	var title_lbl := Ui.label(Data.god_title(god.id), 18, Ui.CREAM.darkened(0.3))
	title_lbl.autowrap_mode = TextServer.AUTOWRAP_OFF
	title_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	title_lbl.position = Vector2(116, 86)
	title_lbl.size = Vector2(170, 30)
	add_child(title_lbl)

	var cap := Ui.label(tr("HUD_SCORE"), 20, Ui.CREAM.darkened(0.25))
	cap.position = Vector2(250, 26)
	cap.size = Vector2(220, 28)
	add_child(cap)
	score_lbl = Ui.label("0", 46, Ui.CREAM)
	score_lbl.position = Vector2(250, 54)
	score_lbl.size = Vector2(220, 60)
	add_child(score_lbl)

	level_lbl = Ui.label(tr("HUD_PHASE") % 1, 30, Ui.GOLD)
	level_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	level_lbl.position = Vector2(480, 26)
	level_lbl.size = Vector2(220, 40)
	add_child(level_lbl)
	phase_bar = ProgressBar.new()
	phase_bar.show_percentage = false
	phase_bar.position = Vector2(530, 72)
	phase_bar.size = Vector2(170, 16)
	add_child(phase_bar)
	coins_lbl = Ui.label(tr("HUD_GOLD_RUN") % 0, 22, Ui.CREAM)
	coins_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	coins_lbl.position = Vector2(480, 94)
	coins_lbl.size = Vector2(220, 30)
	add_child(coins_lbl)

	relic_lbl = Ui.label(tr("HUD_NO_RELICS"), 20, Ui.CREAM.darkened(0.2))
	relic_lbl.position = Vector2(120, 140)
	relic_lbl.size = Vector2(480, 56)
	add_child(relic_lbl)
	relic_strip = DrawBox.new(_draw_relic_strip, Vector2(480, 56))
	relic_strip.position = Vector2(120, 140)
	add_child(relic_strip)
	relic_hit = Control.new()
	relic_hit.position = relic_strip.position
	relic_hit.size = relic_strip.size
	relic_hit.mouse_filter = Control.MOUSE_FILTER_STOP
	relic_hit.gui_input.connect(_on_relic_strip_input)
	add_child(relic_hit)
	synergy_lbl = Ui.label("", 16, Color("ffe27a"))
	synergy_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	synergy_lbl.position = Vector2(120, 116)
	synergy_lbl.size = Vector2(360, 22)
	synergy_lbl.add_theme_constant_override("outline_size", 6)
	synergy_lbl.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	add_child(synergy_lbl)
	_update_synergy_label()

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
	power_bar.add_theme_stylebox_override("fill", Ui.box((god.accent as Color).darkened(0.15), Color(0, 0, 0, 0), 0, 14, 0))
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
		z.set_meta("swiped", false)
		z.gui_input.connect(_on_pillar_input.bind(z, i))
		add_child(z)


func _on_pillar_input(event: InputEvent, z: Control, idx: int) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			z.set_meta("start_y", event.position.y)
			z.set_meta("swiped", false)
		else:
			var sy: float = z.get_meta("start_y")
			if sy >= 0.0 and idx == 0 and not bool(z.get_meta("swiped")) and absf(event.position.y - sy) < SWIPE_DIST:
				_show_symbol_info(event.position.y)
			z.set_meta("start_y", -1.0)
	elif event is InputEventMouseMotion:
		var sy: float = z.get_meta("start_y")
		if sy >= 0.0 and sy - event.position.y >= SWIPE_DIST:
			z.set_meta("start_y", event.position.y)
			z.set_meta("swiped", true)
			raise_stack(idx)


## Left pillar: tapping a carved symbol explains the matching ability.
func _show_symbol_info(local_y: float) -> void:
	_close_symbol_info()
	if state != "play":
		return
	var infos: Array = Data.symbol_info(god.id)
	var idx := clampi(int(round((local_y - 144.0) / 140.0)), 0, infos.size() - 1)
	var info: Dictionary = infos[idx]
	var col: Color = info.color
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", Ui.box(Color(0.07, 0.05, 0.03, 0.97), col, 3, 14, 18))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 6)
	box.add_child(vb)
	var title := Ui.label(info.title, 24, col.lightened(0.2))
	var desc := Ui.label(info.text, 20, Ui.CREAM)
	title.custom_minimum_size = Vector2(340, 0)
	desc.custom_minimum_size = Vector2(340, 0)
	vb.add_child(title)
	vb.add_child(desc)
	add_child(box)
	box.reset_size()
	box.position = Vector2(112.0, clampf(BOARD_POS.y + 120.0 + idx * 140.0 - 50.0, 40.0, 940.0))
	box.scale = Vector2(0.7, 0.7)
	box.pivot_offset = box.size * 0.5
	symbol_info_box = box
	var tw := create_tween()
	tw.tween_property(box, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.0)
	tw.tween_property(box, "modulate:a", 0.0, 0.3)
	tw.chain().tween_callback(_close_symbol_info)


func _close_symbol_info() -> void:
	if symbol_info_box != null:
		symbol_info_box.queue_free()
		symbol_info_box = null


## Swipe up on a pillar: raises the stack one row (+1 point).
func raise_stack(idx: int = 0) -> bool:
	if state != "play":
		return false
	if board.raise_now():
		score += 1
		pillar_glow[idx] = 1.0
		add_trauma(0.08)
		board.burst(Vector2(PILLAR_X[idx] + PILLAR_W * 0.5,
			BOARD_POS.y + Board.ROWS * Board.CELL - 20.0), Color("e8c07a"), 8)
		return true
	return false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if state == "play":
			_pause()
		elif state == "paused":
			_resume()
		return
	if not autopause:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_APPLICATION_PAUSED:
		_pause()
		_save_run()


func _process(delta: float) -> void:
	time += delta
	for i in 2:
		pillar_glow[i] = maxf(0.0, pillar_glow[i] - delta * 2.5)
	if state == "play":
		if board.in_danger() and symbol_info_box != null:
			_close_symbol_info()
		_check_level()
		_update_items(delta)
		_update_apep(delta)
		if board.is_empty() and time > 3.0:
			_secret("secret_empty_board_" + god.id)
		run_save_timer += delta
		if run_save_timer >= 2.0:
			run_save_timer = 0.0
			_save_run()
	if trauma > 0.0:
		trauma = maxf(0.0, trauma - SHAKE_DECAY * delta)
		shake_t += delta * 34.0
		var s := trauma * trauma
		var ox: float = SHAKE_MAX.x * s * (0.6 * sin(shake_t * 1.7) + 0.4 * sin(shake_t * 2.3))
		var oy: float = SHAKE_MAX.y * s * (0.6 * sin(shake_t * 1.3 + 1.7) + 0.4 * sin(shake_t * 2.9 + 0.6))
		shake_offset = Vector2(ox, oy)
	else:
		shake_offset = Vector2.ZERO
	board.position = BOARD_POS + shake_offset
	board_overlay.position = BOARD_POS + shake_offset
	var diff := float(score) - score_shown
	if absf(diff) > 0.5:
		score_shown += diff * clampf(delta * 12.0, 0.0, 1.0)
	else:
		score_shown = float(score)
	_update_hud()
	queue_redraw()
	board_overlay.queue_redraw()
	relic_strip.queue_redraw()


func add_trauma(amount: float) -> void:
	trauma = clampf(trauma + amount * Settings.shake_scale(), 0.0, 1.0)


func _update_hud() -> void:
	score_lbl.text = str(int(score_shown))
	level_lbl.text = tr("HUD_PHASE") % level if stage.is_empty() else _goal_progress_text()
	phase_bar.value = clampf((score - level_from) / (level_at - level_from), 0.0, 1.0) * 100.0
	coins_lbl.text = tr("HUD_GOLD_RUN") % coins_run
	power_bar.value = power
	power_btn.disabled = power < 100.0 or state != "play"
	pause_btn.disabled = state != "play"
	relic_lbl.visible = relics.is_empty()
	if power >= 100.0:
		power_btn.text = tr("HUD_POWER_READY") % Data.power_name(god.id).to_upper()
	else:
		power_btn.text = "%s  %d%%" % [Data.power_name(god.id).to_upper(), int(power)]


# ---------------- Scenery ----------------

func _draw() -> void:
	var w := size.x
	var h := size.y
	# Shake only moves the scenery; HUD and board children stay still and readable.
	draw_set_transform(shake_offset, 0.0, Vector2.ONE)
	# The god's region painting behind everything, dimmed so the board stays the calmest area.
	if region_tex != null:
		var ts := region_tex.get_size()
		var k := maxf(w / ts.x, h / ts.y)
		var dst := Rect2((Vector2(w, h) - ts * k) * 0.5, ts * k)
		draw_texture_rect(region_tex, dst, false)
	else:
		draw_rect(Rect2(0, 0, w, h), Ui.INK)
	draw_rect(Rect2(0, 0, w, h), Color(Ui.INK, 0.45))
	# Top band for the HUD and a bottom band for the power bar, cut on a diagonal (stele edge)
	draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, 150), Vector2(0, 192)]), Color(Ui.INK, 0.86))
	draw_polyline(PackedVector2Array([Vector2(0, 192), Vector2(w, 150)]), god.accent, 4.0, true)
	draw_colored_polygon(PackedVector2Array([Vector2(0, h - 96), Vector2(w, h - 120), Vector2(w, h), Vector2(0, h)]), Color(Ui.INK, 0.9))
	draw_polyline(PackedVector2Array([Vector2(0, h - 96), Vector2(w, h - 120)]), god.accent, 3.0, true)
	var top := BOARD_POS.y
	var bottom := BOARD_POS.y + Board.ROWS * Board.CELL
	for i in 2:
		_draw_pillar(PILLAR_X[i], top, bottom, pillar_glow[i], i == 0)
	# Frame of the board: a thick ink border with the god's accent inside; Apep's blood red when in danger
	var frame := Rect2(BOARD_POS - Vector2(8, 8), Vector2(Board.COLS * Board.CELL, Board.ROWS * Board.CELL) + Vector2(16, 16))
	var fc: Color = god.accent
	if board != null and board.in_danger():
		fc = fc.lerp(Color("8e2b22"), 0.5 + 0.5 * sin(board.anim_time * 8.0))
	draw_rect(frame.grow(4), Ui.INK, false, 8.0)
	draw_rect(frame, fc, false, 4.0)
	# Danger vignette: red pulse on the edges when the stack nears the top.
	if board != null and board.in_danger():
		var a := 0.09 + 0.07 * (0.5 + 0.5 * sin(time * 7.0))
		var e := 76.0
		var red := Color(Color("8e2b22"), a)
		draw_rect(Rect2(0, 0, w, e), red)
		draw_rect(Rect2(0, h - e, w, e), red)
		draw_rect(Rect2(0, 0, e, h), red)
		draw_rect(Rect2(w - e, 0, e, h), red)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_pillar(x0: float, top: float, bottom: float, glow: float, info_hint: bool = false) -> void:
	var w := PILLAR_W
	var stone := Ui.PAPYRUS_DIM.lerp(god.accent, glow * 0.6)
	var body := Rect2(x0, top + 40, w, bottom - top - 80)
	draw_rect(body, Color(stone, 0.92))
	draw_rect(body, Ui.INK, false, 3.0)
	draw_colored_polygon(PackedVector2Array([Vector2(x0 - 6, top), Vector2(x0 + w + 6, top),
		Vector2(x0 + w, top + 40), Vector2(x0, top + 40)]), Ui.PAPYRUS)
	draw_polyline(PackedVector2Array([Vector2(x0 - 6, top), Vector2(x0 + w + 6, top), Vector2(x0 + w, top + 40),
		Vector2(x0, top + 40), Vector2(x0 - 6, top)]), Ui.INK, 3.0, true)
	draw_rect(Rect2(x0 - 5, bottom - 40, w + 10, 40), Ui.PAPYRUS)
	draw_rect(Rect2(x0 - 5, bottom - 40, w + 10, 40), Ui.INK, false, 3.0)
	for i in 6:
		var c := Vector2(x0 + w / 2.0, top + 120 + i * 140)
		var tab := Rect2(c - Vector2(30, 34), Vector2(60, 68))
		draw_rect(tab, Color(Ui.INK, 0.14))
		if info_hint:
			draw_rect(tab, Color(Ui.INK, 0.6), false, 2.0)
		Ui.draw_symbol(self, c, i, 20, Ui.INK, Ui.PAPYRUS_DIM)
	# Explicit hint that the left pillar's symbols can be tapped.
	if info_hint:
		var badge := Vector2(x0 + w / 2.0, top + 56.0)
		var pulse := 0.6 + 0.4 * sin(time * 3.0)
		draw_circle(badge, 14.0, Color(0.05, 0.03, 0.02, 0.85))
		draw_arc(badge, 14.0, 0, TAU, 24, Color(god.accent, 0.5 + 0.5 * pulse), 2.0, true)
		draw_string(Ui.font("head"), badge + Vector2(-5, 7), "?", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, god.accent)
		draw_string(Ui.font("num"), badge + Vector2(-15, 26), tr("HUD_TAP"),
			HORIZONTAL_ALIGNMENT_LEFT, 40, 13, Color(Ui.PAPYRUS, 0.75 + 0.25 * pulse))
	# Swipe hint: arrows rising at the foot of the pillar
	var a := 0.25 + 0.2 * sin(time * 3.0) + glow * 0.6
	for k in 2:
		var cy := bottom - 56 - k * 16 - fmod(time * 12.0, 16.0)
		var cx := x0 + w / 2.0
		draw_polyline(PackedVector2Array([Vector2(cx - 12, cy + 8), Vector2(cx, cy - 4), Vector2(cx + 12, cy + 8)]),
			Color(1, 0.95, 0.75, a), 4.0, true)


func _draw_board_overlay(ci: Control) -> void:
	# Frozen-stack timer bar
	if board.rise_pause > 0.0 and state == "play":
		var frac := clampf(board.rise_pause / Board.MAX_STOP, 0.0, 1.0)
		var w := (Board.COLS * Board.CELL - 40.0) * frac
		ci.draw_rect(Rect2(20, 10, Board.COLS * Board.CELL - 40.0, 12), Color(0, 0, 0, 0.5))
		ci.draw_rect(Rect2(20, 10, w, 12), Color("6fd6ff"))
		ci.draw_string(ThemeDB.fallback_font, Vector2(20, 46), tr("HUD_STACK_FROZEN") % board.rise_pause,
			HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("cfefff"))


## Stable icon order, shared by drawing and the touch area.
func _relic_order() -> Array:
	var seen := {}
	var order := []
	for id in relics:
		if not seen.has(id):
			seen[id] = true
			order.append(id)
	return order


func _draw_relic_strip(ci: Control) -> void:
	if relics.is_empty():
		return
	var order := _relic_order()
	var step := 56.0
	var x0 := ci.size.x * 0.5 - (order.size() - 1) * step * 0.5
	for i in order.size():
		var c := Vector2(x0 + i * step, 28)
		var r: Dictionary = Data.relic(order[i])
		ci.draw_circle(c, 24, Color("231910"))
		ci.draw_arc(c, 24, 0, TAU, 32, Data.RARITY_COLORS[r.rarity], 3.0, true)
		Art.draw_relic_icon(ci, c, 14, order[i])
		var copies := 0
		for id in relics:
			if id == order[i]:
				copies += 1
		if copies > 1:
			ci.draw_string(ThemeDB.fallback_font, c + Vector2(8, 24), "x%d" % copies,
				HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Ui.CREAM)


# ---------------- Relic tooltip ----------------

func _on_relic_strip_input(event: InputEvent) -> void:
	if not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	var order := _relic_order()
	if order.is_empty():
		return
	var step := 56.0
	var x0 := relic_hit.size.x * 0.5 - (order.size() - 1) * step * 0.5
	var idx := int(round((event.position.x - x0) / step))
	if idx < 0 or idx >= order.size() or idx == relic_tip_idx:
		_close_relic_tip()
		return
	_show_relic_tip(order[idx], idx)


func _show_relic_tip(id: String, idx: int) -> void:
	_close_relic_tip()
	relic_tip_idx = idx
	var r: Dictionary = Data.relic(id)
	var copies := 0
	for x in relics:
		if x == id:
			copies += 1
	var box := PanelContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_stylebox_override("panel", Ui.box(Color(0.07, 0.05, 0.03, 0.97),
		Data.RARITY_COLORS[r.rarity], 3, 12))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 2)
	box.add_child(vb)
	var title := Ui.label("%s  (%s)  x%d" % [Data.relic_name(r.id), Data.rarity_name(r.rarity), copies], 22, Ui.GOLD)
	var desc := Ui.label(Data.relic_desc(r.id), 20, Ui.CREAM)
	var mods_lbl := Ui.label(_relic_mod_text(id), 19, Ui.CREAM.darkened(0.2))
	for l in [title, desc, mods_lbl]:
		l.custom_minimum_size = Vector2(420, 0)
		vb.add_child(l)
	add_child(box)
	box.reset_size()
	var step := 56.0
	var x0 := relic_strip.size.x * 0.5 - (_relic_order().size() - 1) * step * 0.5
	box.position = Vector2(clampf(relic_strip.position.x + x0 + idx * step - box.size.x * 0.5,
		8.0, size.x - box.size.x - 8.0), 198.0)
	relic_tip = box


func _relic_mod_text(id: String) -> String:
	var m: Dictionary = Data.relic(id).mods
	var parts := []
	for k in m:
		var name := tr("MOD_" + String(k).to_upper())
		match k:
			"score_mult", "combo_mult", "chain_mult", "power_mult", "coin_mult", "item_rate":
				parts.append("%s %+d%%" % [name, int(round(float(mods.get(k, 0.0)) * 100.0))])
			"rise_mult":
				parts.append("%s -%d%%" % [name, int(round((1.0 - float(mods.get("rise_mult", 1.0))) * 100.0))])
			"coin_chain":
				parts.append("+%d %s" % [int(mods.get("coin_chain", 0)), name])
			"power_now":
				parts.append("+%d%% %s" % [int(m[k]), name])
			"seq_bonus":
				parts.append("+%d s %s" % [int(round(float(m[k]))), name])
			"double_power", "free_retry":
				parts.append(name)
	return tr("MOD_TOTAL") % "  ".join(parts)


func _close_relic_tip() -> void:
	if relic_tip != null:
		relic_tip.queue_free()
		relic_tip = null
	relic_tip_idx = -1


# ---------------- Score, phases and power ----------------

func _score_mult() -> float:
	var m: float = 1.0 + mods.score_mult
	if god.id == "ra":
		m += Data.PASSIVE.ra_score
	elif god.id == "set":
		m += Data.PASSIVE.set_score
	return m


func _on_cleared(count: int, chain_level: int, from_power: bool, center: Vector2, symbol: int = 0) -> void:
	if not from_power:
		max_chain = maxi(max_chain, chain_level)
		max_combo = maxi(max_combo, count)
		Save.stat_max("chain_best_" + god.id, chain_level)
		Save.stat_max("combo_best_" + god.id, count)
		if chain_level >= 2 and board.in_danger():
			_secret("secret_danger_chain_" + god.id)
	if symbol >= 0 and symbol < Data.SYMBOLS.size():
		Save.stat_add("cleared_" + Data.SYMBOLS[symbol], count)
		if not stage.is_empty() and stage.goal.type == "symbol" and int(stage.goal.symbol) == symbol:
			stage_symbols += count
	var pts := float(count * 10)
	if not from_power:
		if count > 3:
			var combo_bonus: float = 1.0 + mods.combo_mult
			if god.id == "sekhmet":
				combo_bonus += Data.PASSIVE.sekhmet_combo4
			pts += (count - 3) * 30 * combo_bonus
		if chain_level >= 2:
			pts += 50 * chain_level * chain_level * (1.0 + mods.chain_mult)
	var gained := int(round(pts * _score_mult()))
	score += gained
	if not from_power:
		var charge := count * 2.0
		if chain_level >= 2:
			charge += 12.0 * (chain_level - 1) * (1.0 + (Data.PASSIVE.isis_chain_power if god.id == "isis" else 0.0))
		power = minf(100.0, power + charge * (1.0 + mods.power_mult) * (1.0 + chamber_power_bonus))
		if chain_level >= 2:
			coins_run += 1 + int(mods.coin_chain)
		if chain_level >= 3:
			reroll_tokens += 1
	var at := BOARD_POS + center
	if chain_level >= 3:
		add_trauma(0.35 + 0.08 * float(chain_level))
	if count > 3 and not from_power:
		_combo_feedback(count, at, symbol)
	var label := "+%d" % gained
	if chain_level >= 2:
		label = tr("POPUP_CHAIN") % [chain_level, gained]
	_popup(label, at + Vector2(0, 30), Ui.CREAM, 28)


func _on_gold_cleared(count: int) -> void:
	coins_run += count
	add_trauma(0.18)
	_popup(tr("POPUP_GOLD") % count, BOARD_POS + Vector2(240, 620), Ui.GOLD, 30)


func _spawn_relic_blocks(id: String) -> void:
	var r: Dictionary = Data.relic(id)
	if r.is_empty() or not r.has("spawn"):
		return
	var s: Dictionary = r.spawn
	board.spawn_special(s.kind, int(s.count))


func _check_level() -> void:
	if not stage.is_empty():
		_check_stage()
		return
	if board.chain > 1 or board.any_clearing():
		return
	if score >= level_at:
		level_from = level_at
		level_step *= Data.LEVEL_SCORE_GROWTH
		level_at += level_step
		_level_up()


func _use_power() -> void:
	if power < 100.0 or state != "play":
		return
	power = 0.0
	power_uses += 1
	Save.stat_add("power_" + god.id)
	var times := 2 if mods.double_power else 1
	for i in times:
		match god.id:
			"ra":
				board.power_clear_most_common("flame")
			"isis":
				board.power_transmute()
			"anubis":
				board.power_clear_top(3, false, "arc")
				board.rise_pause = maxf(board.rise_pause, 6.0)
			"horus":
				board.power_clear_tallest(2, "flame")
			"thoth":
				board.crack_all_scales()
				board.rise_pause = maxf(board.rise_pause, 10.0)
			"sekhmet":
				board.power_roar(12, "flame")
			"set":
				board.power_storm("arc")
			"bastet":
				board.power_clear_top(2, false, "arc")
	var at := BOARD_POS + Vector2(240, 420)
	add_trauma(0.85)
	Settings.haptic(60, 0.8)
	_popup(Data.power_name(god.id) + "!", at, god.accent.lightened(0.3), 52)


## The combo is the tiles' own transformation. Here only the feedback outside the board.
func _combo_feedback(count: int, at: Vector2, symbol: int = 0) -> void:
	var tier_n := 0 if count <= 3 else (1 if count == 4 else (2 if count == 5 else 3))
	add_trauma(0.15 if tier_n == 1 else (0.42 if tier_n == 2 else 0.6))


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


# ---------------- Sky items ----------------

func _update_items(delta: float) -> void:
	item_timer -= delta
	if item_timer <= 0.0:
		var params := Data.level_params(level)
		item_timer = rng_items.randf_range(params.item_min, params.item_max) / _item_rate()
		spawn_item(Data.pick_item(god.id, level, rng_items))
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
			it.position.y += ITEM_FALL_SPEED * chamber_item_speed * delta
			it.position.x = it.base_x + sin(it.t * 2.2) * 14.0 - it.size.x * 0.5
			var col := clampi(int((it.base_x - BOARD_POS.x) / Board.CELL), 0, Board.COLS - 1)
			var top := board.column_top(col)
			var stack_y := BOARD_POS.y + (Board.ROWS * Board.CELL if top < 0 else top * Board.CELL - board.rise_offset)
			if it.center().y >= stack_y - 70.0:
				it.fading = 0.0
		keep.append(it)
	items = keep


func spawn_item(id: String, column: int = -1) -> Control:
	var it = SkyItem.new()
	it.item_id = id
	it.tint = god.accent
	if column < 0:
		column = rng_items.randi_range(0, Board.COLS - 1)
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
	items_collected += 1
	Save.stat_add("item_" + String(it.item_id))
	if items_collected >= 5:
		_secret("secret_collector_" + god.id)
	var local: Vector2 = it.center() - BOARD_POS
	var cell := board.pos_to_cell(local)
	if cell.x < 0:
		cell = Vector2i(clampi(int(local.x / Board.CELL), 0, Board.COLS - 1), -1)
	var n := board.apply_item(it.item_id, cell)
	add_trauma(0.3)
	_popup(Data.item_name(it.item_id) + "!", it.center(), Color("ffe08a"), 36)
	it.fading = 0.3
	it.modulate.a = 0.5
	print("item %s affected %d tiles" % [it.item_id, n])


# ---------------- Relics ----------------

func _recompute_mods() -> void:
	mods = {"score_mult": 0.0, "combo_mult": 0.0, "chain_mult": 0.0, "power_mult": 0.0,
		"rise_mult": 1.0, "rise_curse": 0.0, "coin_chain": 0, "coin_mult": 0.0,
		"double_power": false, "free_retry": 0, "item_rate": 0.0, "seq_bonus": 0.0}
	for id in relics:
		var m: Dictionary = Data.relic(id).mods
		for k in m:
			if k == "rise_mult":
				mods[k] *= m[k]
			elif k == "double_power":
				mods[k] = true
			elif mods.has(k):
				mods[k] += m[k]
	for s in Data.SYNERGIES:
		var all := true
		for id in s.ids:
			if not (id in relics):
				all = false
		if all:
			for k in s.mods:
				mods[k] = float(mods.get(k, 0.0)) + float(s.mods[k])
	_update_synergy_label()


func _active_synergies() -> Array:
	var active := []
	for s in Data.SYNERGIES:
		var all := true
		for id in s.ids:
			if not (id in relics):
				all = false
		if all:
			active.append(s)
	return active


func _update_synergy_label() -> void:
	if synergy_lbl == null:
		return
	var names := []
	for s in _active_synergies():
		names.append(Data.synergy_name(s.id))
	synergy_lbl.text = tr("HUD_SYNERGY") + "  +  ".join(names) if not names.is_empty() else ""


func _apply_rise() -> void:
	if board != null:
		var curse_mul: float = 1.0 + float(mods.rise_curse)
		var asc_mul: float = 1.0 + Data.ASCENSION_RISE * float(Save.ascension)
		var room_mul: float = 1.0 + chamber_rise_bonus
		var god_mul := 1.0
		if god.id == "anubis":
			god_mul = Data.PASSIVE.anubis_rise
		elif god.id == "set":
			god_mul = Data.PASSIVE.set_rise
		board.rise_mult = mods.rise_mult * god_mul * curse_mul * asc_mul * room_mul
		board.freeze_mult = Data.PASSIVE.thoth_freeze if god.id == "thoth" else 1.0


func _apply_chamber() -> void:
	var c: Dictionary = Data.chamber_for_level(level)
	chamber_name = Data.chamber_name(c)
	chamber_power_bonus = float(c.power_bonus)
	chamber_rise_bonus = float(c.rise_bonus)
	chamber_item_speed = float(c.item_speed)
	var p: Dictionary = Data.level_params(level)
	board.hang_time = p.hang
	board.grace_time = p.grace
	_apply_rise()


## Runs only in "play": if the app dies, the last state written is what the menu offers to resume.
func _save_run() -> void:
	if not stage.is_empty():
		return
	var grid_data := []
	for r in Board.ROWS:
		var row := []
		for c in Board.COLS:
			var b = board.grid[r][c]
			row.append(-1 if b == null else b.t)
		grid_data.append(row)
	Save.save_run({"seed": board_seed, "score": score, "level": level,
		"level_from": level_from, "level_at": level_at, "level_step": level_step,
		"power": power, "relics": relics.duplicate(), "god": god.id, "daily": daily,
		"coins_run": coins_run, "max_chain": max_chain, "max_combo": max_combo,
		"items_collected": items_collected, "time": time,
		"ad_continue_used": ad_continue_used, "free_retries": free_retries,
		"offers_since_legendary": offers_since_legendary,
		"reroll_tokens": reroll_tokens,
		"offer": offer.duplicate(), "free_rerolls": free_rerolls, "ad_rerolls": ad_rerolls,
		"grid": grid_data, "rise_offset": board.rise_offset,
		"rise_pause": board.rise_pause, "next_row": board.next_row.duplicate()})


func _restore_run() -> void:
	var d: Dictionary = pending_run
	board_seed = int(d.get("seed", board_seed))
	daily = bool(d.get("daily", daily))
	score = int(d.get("score", 0))
	score_shown = float(score)
	level = int(d.get("level", 1))
	level_from = float(d.get("level_from", 0.0))
	level_at = float(d.get("level_at", Data.FIRST_LEVEL_SCORE))
	level_step = float(d.get("level_step", Data.FIRST_LEVEL_SCORE))
	power = float(d.get("power", 0.0))
	relics = d.get("relics", [])
	coins_run = int(d.get("coins_run", 0))
	max_chain = maxi(1, int(d.get("max_chain", 1)))
	max_combo = int(d.get("max_combo", 0))
	items_collected = int(d.get("items_collected", 0))
	time = float(d.get("time", 0.0))
	ad_continue_used = bool(d.get("ad_continue_used", false))
	free_retries = int(d.get("free_retries", 0))
	reroll_tokens = int(d.get("reroll_tokens", 0))
	offers_since_legendary = int(d.get("offers_since_legendary", 0))
	var saved_offer: Array = d.get("offer", [])
	if not saved_offer.is_empty():
		offer = saved_offer
	free_rerolls = int(d.get("free_rerolls", 0))
	ad_rerolls = int(d.get("ad_rerolls", 0))
	var g: Array = d.get("grid", [])
	if g.size() == Board.ROWS:
		for r in Board.ROWS:
			var row: Array = g[r]
			for c in Board.COLS:
				var t := int(row[c])
				board.grid[r][c] = null if t < 0 else board.new_block(t)
	var nr: Array = d.get("next_row", [])
	if nr.size() == Board.COLS:
		board.next_row = nr
	board.rise_offset = float(d.get("rise_offset", 0.0))
	board.rise_pause = float(d.get("rise_pause", 0.0))
	board.types = 6 if level >= 3 else 5
	board.rise_speed = BASE_RISE * pow(RISE_GROWTH, level - 1)
	_recompute_mods()
	_apply_chamber()
	_update_hud()


func _level_up() -> void:
	level += 1
	if was_saved and level > level_at_save:
		_secret("secret_phoenix_" + god.id)
	if level >= 5 and power_uses == 0:
		_secret("secret_pacifist_" + god.id)
	board.types = 6 if level >= 3 else 5
	board.rise_speed = BASE_RISE * pow(RISE_GROWTH, level - 1)
	_apply_chamber()
	state = "choose"
	board.running = false
	board.drag_active = false
	free_rerolls = FREE_REROLLS
	ad_rerolls = AD_REROLLS
	offer = _roll_offer()
	_show_relic_panel()
	_save_run()


func _roll_offer() -> Array:
	var pool := []
	for id in Save.unlocked:
		var r := Data.relic(id)
		if r.is_empty():
			continue
		if not r.stack and id in relics:
			continue
		pool.append(id)
	var weights := Data.weights_for_level(level)
	var copies := {}
	for id in relics:
		copies[id] = int(copies.get(id, 0)) + 1
	var out := []
	for i in 3:
		if pool.is_empty():
			break
		var id := ""
		if i == 0 and offers_since_legendary >= PITY_OFFERS:
			var legends := []
			for p in pool:
				if Data.relic(p).rarity == "legendary":
					legends.append(p)
			if not legends.is_empty():
				id = legends[rng_rewards.randi_range(0, legends.size() - 1)]
		if id.is_empty():
			id = Data.weighted_pick(pool, rng_rewards, weights, copies)
		out.append(id)
		pool.erase(id)
	if level >= 2:
		for c in Data.CURSED_RELICS:
			if not (c.id in relics) and not (c.id in out):
				out.append(c.id)
	return out


func _relic_button_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := Ui.box(bg, border, 4, 14)
	sb.content_margin_left = 96
	return sb


func _relic_card_style(bg: Color, border: Color) -> StyleBoxFlat:
	var sb := Ui.box(bg, border, 2, 10, 10)
	return sb


## Relic card. Big cards on top; the cursed one, compact, below.
func _make_relic_card(id: String, target: Vector2, box: Vector2, duration: float, delay: float) -> Control:
	var r: Dictionary = Data.relic(id)
	var rc: Color = Data.RARITY_COLORS[r.rarity]
	var card := Button.new()
	card.custom_minimum_size = box
	card.position = Vector2(target.x, 1300.0)
	card.add_theme_stylebox_override("normal", _relic_card_style(Color(0.05, 0.03, 0.02, 0.94), rc))
	card.add_theme_stylebox_override("hover", _relic_card_style(Color(0.12, 0.08, 0.05, 0.96), rc.lightened(0.35)))
	card.add_theme_stylebox_override("pressed", _relic_card_style(Color(0.18, 0.12, 0.06, 0.96), rc.lightened(0.5)))
	var compact: bool = box.y <= 140.0
	var icon_size := 64.0 if compact else 84.0
	var icon_pos := Vector2(6, 18.0) if compact else Vector2((box.x - icon_size) * 0.5, 6.0)
	var fn := func(ci):
		ci.draw_circle(icon_pos + Vector2(icon_size * 0.5, icon_size * 0.5), icon_size * 0.45, Color("231910"))
		ci.draw_arc(icon_pos + Vector2(icon_size * 0.5, icon_size * 0.5), icon_size * 0.45, 0, TAU, 32, rc, 2.5, true)
		Art.draw_relic_icon(ci, icon_pos + Vector2(icon_size * 0.5, icon_size * 0.5), icon_size * 0.27, id)
	var icon := DrawBox.new(fn, Vector2(box.x, icon_size + (18.0 if compact else 6.0)))
	icon.position = Vector2.ZERO
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(icon)
	var tx := 78.0 if compact else 6.0
	var tw2 := box.x - tx - 8.0
	var name_lbl := Ui.label(Data.relic_name(r.id), 16, rc.lightened(0.25))
	name_lbl.position = Vector2(tx, 8.0 if compact else 92.0)
	name_lbl.size = Vector2(tw2, 36.0)
	name_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	name_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(name_lbl)
	var desc_lbl := Ui.label(Data.relic_desc(r.id), 12 if compact else 14, Ui.CREAM)
	desc_lbl.position = Vector2(tx, 44.0 if compact else 132.0)
	desc_lbl.size = Vector2(tw2, 56.0 if compact else 62.0)
	desc_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	desc_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card.add_child(desc_lbl)
	if not compact:
		var rare_lbl := Ui.label(Data.rarity_name(r.rarity), 13, rc)
		rare_lbl.position = Vector2(6, 200.0)
		rare_lbl.size = Vector2(box.x - 12.0, 18.0)
		rare_lbl.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		rare_lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_child(rare_lbl)
	card.pressed.connect(_pick_relic.bind(id))
	var tw := create_tween()
	tw.tween_property(card, "position:y", target.y, duration).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).set_delay(delay)
	return card


## Choice as cards over the board: no dark curtain, no reward "ad".
func _show_relic_panel() -> void:
	_close_overlay()
	var root := Control.new()
	root.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(root)
	overlay = root
	var head := Ui.label(tr("CHOICE_HEADER") % [level, chamber_name], 26, Ui.GOLD)
	head.position = Vector2(120, 226)
	head.size = Vector2(480, 40)
	head.add_theme_constant_override("outline_size", 6)
	head.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	root.add_child(head)
	var sub := Ui.label(tr("CHOICE_PICK"), 20, Ui.CREAM)
	sub.position = Vector2(120, 262)
	sub.size = Vector2(480, 30)
	sub.add_theme_constant_override("outline_size", 5)
	sub.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	root.add_child(sub)
	var cw := 168.0
	var ch := 220.0
	var gap := 10.0
	var relic_ids: Array = []
	var cursed_ids: Array = []
	for id in offer:
		if bool(Data.relic(id).get("cursed", false)):
			cursed_ids.append(id)
		else:
			relic_ids.append(id)
	var total := float(relic_ids.size()) * cw + float(maxi(relic_ids.size() - 1, 0)) * gap
	var x0 := (size.x - total) * 0.5
	for i in relic_ids.size():
		var id: String = relic_ids[i]
		root.add_child(_make_relic_card(id, Vector2(x0 + float(i) * (cw + gap), 520.0),
			Vector2(cw, ch), 0.34, float(i) * 0.05))
	for id in cursed_ids:
		root.add_child(_make_relic_card(id,
			Vector2((size.x - 240.0) * 0.5, 752.0), Vector2(240, 104), 0.3, 0.15))
	var rb := Button.new()
	rb.custom_minimum_size = Vector2(260, 46)
	rb.position = Vector2((size.x - 260.0) * 0.5, 900.0)
	rb.add_theme_font_size_override("font_size", 19)
	if free_rerolls > 0:
		rb.text = tr("CHOICE_REROLL_FREE")
	elif reroll_tokens > 0:
		rb.text = tr("CHOICE_REROLL_TOKEN") % reroll_tokens
	elif ad_rerolls > 0:
		rb.text = tr("CHOICE_REROLL_AD") % ad_rerolls
	else:
		rb.text = tr("CHOICE_REROLL_NONE")
		rb.disabled = true
	rb.pressed.connect(_on_reroll)
	root.add_child(rb)


func _on_reroll() -> void:
	if state != "choose":
		return
	if free_rerolls > 0:
		free_rerolls -= 1
		offer = _roll_offer()
		_show_relic_panel()
		_save_run()
	elif reroll_tokens > 0:
		reroll_tokens -= 1
		offer = _roll_offer()
		_show_relic_panel()
		_save_run()
	elif ad_rerolls > 0:
		Ads.show_rewarded(func():
			ad_rerolls -= 1
			offer = _roll_offer()
			_show_relic_panel()
			_save_run())


func _pick_relic(id: String) -> void:
	if state != "choose":
		return
	relics.append(id)
	Save.stat_add("relics_picked")
	Save.stat_max("relic_seen_" + id, 1)
	var chosen: Dictionary = Data.relic(id)
	if chosen.rarity == "legendary" and not bool(chosen.get("cursed", false)):
		offers_since_legendary = 0
	else:
		offers_since_legendary += 1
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
	_spawn_relic_blocks(id)
	_relic_stamp(Data.relic(id))


func _relic_stamp(r: Dictionary) -> void:
	var pc := PanelContainer.new()
	pc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rc: Color = Data.RARITY_COLORS[r.rarity]
	pc.add_theme_stylebox_override("panel", Ui.box(Color(0.07, 0.05, 0.03, 0.96), rc, 4, 18, 26))
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 4)
	pc.add_child(vb)
	var title := Ui.label(tr("RELIC_ACQUIRED"), 24, Ui.GOLD)
	var desc := Ui.label(Data.relic_name(r.id), 36, rc.lightened(0.25))
	title.custom_minimum_size = Vector2(420, 0)
	desc.custom_minimum_size = Vector2(420, 0)
	pc.custom_minimum_size = Vector2(460, 0)
	vb.add_child(title)
	vb.add_child(desc)
	add_child(pc)
	pc.reset_size()
	pc.position = Vector2((size.x - pc.size.x) * 0.5, 266.0)
	pc.pivot_offset = pc.size * 0.5
	pc.scale = Vector2(0.2, 0.2)
	add_trauma(0.12)
	var tw := create_tween()
	tw.tween_property(pc, "scale", Vector2(1.12, 1.12), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(pc, "scale", Vector2.ONE, 0.1)
	tw.tween_interval(0.3)
	tw.tween_property(pc, "modulate:a", 0.0, 0.25)
	tw.chain().tween_callback(pc.queue_free)


# ---------------- Pause ----------------

func _pause() -> void:
	if state != "play":
		return
	state = "paused"
	board.running = false
	board.drag_active = false
	var vb := _open_panel(tr("PAUSE_TITLE"), "")
	var cont := _wide_button(tr("PAUSE_RESUME"))
	cont.pressed.connect(_resume)
	vb.add_child(cont)
	var menu := _wide_button(tr("PAUSE_QUIT"))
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


# ---------------- Game over ----------------

func _compute_earned() -> void:
	var gold_mult: float = 1.0 + mods.coin_mult + (Data.PASSIVE.bastet_gold if god.id == "bastet" else 0.0)
	earned = int(floor((score / 150.0 + coins_run + level * 2) * gold_mult))


func _on_topped_out() -> void:
	if free_retries > 0:
		free_retries -= 1
		_revive(tr("REVIVE_HEART"))
		return
	if not stage.is_empty():
		_stage_lost()
		return
	state = "over"
	board.running = false
	_finalize()
	add_trauma(1.0)
	Save.clear_run()
	_compute_earned()
	var vb := _open_panel(tr("OVER_TITLE"), "")
	vb.add_child(Ui.label(tr("OVER_SCORE") % score, 34, Ui.CREAM))
	vb.add_child(Ui.label(tr("OVER_PHASE") % level, 26, Ui.CREAM))
	vb.add_child(Ui.label(tr("OVER_GOLD") % earned, 26, Ui.GOLD))
	vb.add_child(Ui.label(tr("OVER_CHAIN_COMBO") % [max_chain, max_combo], 24, Ui.CREAM))
	vb.add_child(Ui.label(tr("OVER_ITEMS_RELICS") % [items_collected, relics.size()], 24, Ui.CREAM))
	vb.add_child(Ui.label(tr("OVER_TIME_SEED") % [time, board_seed], 22, Ui.CREAM.darkened(0.25)))
	if score > (Save.best_daily if daily else Save.best):
		vb.add_child(Ui.label(tr("OVER_RECORD"), 28, Color("ffd45a")))
	if not ad_continue_used:
		var cont := _wide_button(tr("OVER_CONTINUE_AD"))
		cont.pressed.connect(func():
			Ads.show_rewarded(func():
				ad_continue_used = true
				_revive(tr("REVIVE_AD"))))
		vb.add_child(cont)
	var again := _wide_button(tr("OVER_AGAIN"))
	again.pressed.connect(func():
		_finalize()
		play_again.emit(god.id, daily))
	vb.add_child(again)
	var menu := _wide_button(tr("OVER_MENU"))
	menu.pressed.connect(func():
		_finalize()
		back_to_menu.emit())
	vb.add_child(menu)


func _revive(msg: String) -> void:
	was_saved = true
	level_at_save = level
	_close_overlay()
	board.revive()
	state = "play"
	board.running = true
	_popup(msg, BOARD_POS + Vector2(240, 420), Color("ffd45a"), 40)


func _finalize() -> void:
	if finalized:
		return
	finalized = true
	Save.clear_run()
	Save.add_gold(earned)
	Save.best = maxi(Save.best, score)
	Save.record_run(score, level, god.id, max_chain, board_seed, daily)
	Settings.set_playing(false)
	Achievements.check()


# ---------------- Apep, secrets and achievement toasts ----------------

func _item_rate() -> float:
	var r: float = 1.0 + float(mods.get("item_rate", 0.0))
	if god.id == "horus":
		r *= Data.PASSIVE.horus_item_rate
	return maxf(0.25, r)


## Seconds between Apep's attacks: they get closer with depth.
func _apep_interval() -> float:
	if not stage.is_empty():
		return float(stage.get("apep", 0.0))
	return maxf(18.0, 42.0 - 3.0 * float(level - Data.APEP_FIRST_LEVEL))


func _update_apep(delta: float) -> void:
	if stage.is_empty() and level < Data.APEP_FIRST_LEVEL:
		return
	if not stage.is_empty() and not stage.has("apep"):
		return
	apep_timer -= delta
	if apep_timer > 0.0:
		return
	apep_timer = _apep_interval()
	var n := clampi(1 + (level - Data.APEP_FIRST_LEVEL) / 2, 1, 4)
	if board.drop_scales(n) > 0:
		add_trauma(0.5)
		Settings.haptic(40, 0.5)
		_popup(tr("POPUP_APEP"), BOARD_POS + Vector2(240, 120), Color("9898b8"), 36)


func _on_scales_cracked(count: int, chain_level: int) -> void:
	Save.stat_add("scales_cracked", count)
	scales_run += count
	scales_this_chain += count
	if scales_this_chain >= 3 and chain_level >= 2:
		_secret("secret_scale_breaker_" + god.id)
	_popup(tr("POPUP_SCALES") % count, BOARD_POS + Vector2(240, 300), Color("9898b8"), 28)


func _secret(key: String) -> void:
	Save.stat_max(key, 1)


func _on_achievement(d: Dictionary) -> void:
	toast_queue.append(d)
	_next_toast()


## Achievement toast: a stone tablet that slides in from the right edge (docs/ui-motion-direction.md),
## at most 3 visible, never blocking input.
func _next_toast() -> void:
	if toast_queue.is_empty() or toasts_live >= 3:
		return
	var d: Dictionary = toast_queue.pop_front()
	var slot := toasts_live
	toasts_live += 1
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Ui.stele(Color(Ui.INK, 0.97), god.accent, 2, 6, 4.0))
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.custom_minimum_size = Vector2(400, 0)
	var vb := VBoxContainer.new()
	vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_theme_constant_override("separation", 0)
	box.add_child(vb)
	for spec in [[tr("TOAST_ACHIEVEMENT") % int(d.reward), 15, god.accent, "num"], [Achievements.title(d), 21, Ui.CREAM, "head"]]:
		var l := Ui.label(spec[0], spec[1], spec[2], spec[3])
		l.autowrap_mode = TextServer.AUTOWRAP_OFF
		l.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		vb.add_child(l)
	add_child(box)
	box.size = box.get_combined_minimum_size()
	box.position = Vector2(size.x + 10.0, 6.0 + 66.0 * float(slot))
	box.rotation = -0.02
	var tw := create_tween()
	tw.tween_property(box, "position:x", size.x - box.size.x - 12.0, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_interval(2.4)
	tw.tween_property(box, "position:x", size.x + 10.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		box.queue_free()
		toasts_live -= 1
		_next_toast())


# ---------------- Journey stages ----------------

func _goal_value() -> int:
	match String(stage.goal.type):
		"score":
			return score
		"symbol":
			return stage_symbols
		"chains":
			return chains_made
		"survive":
			return int(time)
	return 0


func _goal_target() -> int:
	match String(stage.goal.type):
		"score":
			return int(stage.goal.target)
		"symbol", "chains":
			return int(stage.goal.count)
		"survive":
			return int(stage.goal.seconds)
	return 1


func _goal_progress_text() -> String:
	return "%d / %d" % [mini(_goal_value(), _goal_target()), _goal_target()]


func _check_stage() -> void:
	if state != "play" or board.chain > 1 or board.any_clearing():
		return
	if _goal_value() >= _goal_target():
		_stage_won()


func _stage_won() -> void:
	state = "won"
	board.running = false
	finalized = true
	Settings.set_playing(false)
	var stars := Journey.stars_for(stage, time, scales_run)
	var first := int(Save.journey.get(stage.id, 0)) == 0
	Save.journey_record(stage.id, stars)
	var reward := 10 * stars + 10 * int(stage.index) + (40 if first else 0)
	Save.add_gold(reward)
	Save.stat_add("runs")
	Save.save_data()
	Achievements.check()
	add_trauma(0.6)
	Settings.haptic(80, 0.7)
	var vb := _open_panel(tr("STAGE_CLEARED"), Journey.goal_text(stage))
	vb.add_child(Ui.label("★".repeat(stars) + "☆".repeat(3 - stars), 54, Ui.GOLD))
	vb.add_child(Ui.label(tr("OVER_GOLD") % reward, 26, Ui.GOLD))
	if stage.index == 4 and first and Journey.next_god(stage.region) != "":
		vb.add_child(Ui.label(tr("STAGE_GOD_FREED") % Data.god_name(Journey.next_god(stage.region)), 26, Ui.CREAM))
	var all := Journey.stages()
	var i := all.find(stage)
	if i >= 0 and i + 1 < all.size():
		var nxt: Dictionary = all[i + 1]
		var next_btn := _wide_button(tr("STAGE_NEXT"))
		next_btn.pressed.connect(func():
			play_stage.emit(nxt.id, nxt.god if nxt.god != "" else god.id))
		vb.add_child(next_btn)
	var again := _wide_button(tr("STAGE_RETRY"))
	again.pressed.connect(func(): play_stage.emit(stage.id, god.id))
	vb.add_child(again)
	var menu := _wide_button(tr("OVER_MENU"))
	menu.pressed.connect(func(): back_to_menu.emit())
	vb.add_child(menu)


func _stage_lost() -> void:
	state = "over"
	board.running = false
	finalized = true
	Settings.set_playing(false)
	Save.stat_add("runs")
	Save.save_data()
	Achievements.check()
	add_trauma(1.0)
	var vb := _open_panel(tr("STAGE_LOST"), Journey.goal_text(stage))
	vb.add_child(Ui.label(tr("STAGE_PROGRESS") % _goal_progress_text(), 28, Ui.CREAM))
	if not ad_continue_used:
		var cont := _wide_button(tr("OVER_CONTINUE_AD"))
		cont.pressed.connect(func():
			Ads.show_rewarded(func():
				ad_continue_used = true
				state = "play"
				finalized = false
				Settings.set_playing(true)
				_revive(tr("REVIVE_AD"))))
		vb.add_child(cont)
	var again := _wide_button(tr("STAGE_RETRY"))
	again.pressed.connect(func(): play_stage.emit(stage.id, god.id))
	vb.add_child(again)
	var menu := _wide_button(tr("OVER_MENU"))
	menu.pressed.connect(func(): back_to_menu.emit())
	vb.add_child(menu)


# ---------------- Panels ----------------

func _wide_button(text: String) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(580, 76)
	b.add_theme_font_size_override("font_size", 28)
	return b


func _open_panel(title: String, subtitle: String) -> VBoxContainer:
	_close_relic_tip()
	_close_symbol_info()
	_close_overlay()
	var root := ColorRect.new()
	root.color = Color(0, 0, 0, 0.92)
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
