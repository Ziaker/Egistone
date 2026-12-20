extends SceneTree
## Anubis spell 3 (Ankh do Retorno) - FULL offer of Option B "Estandarte de Faiência" (approved, default):
## Lv.3 Ankh offers the last 5 destroyed blocks INCLUDING specials. This probe sets the destroyed history to
## 5 blocks: sun (normal), scarab WILD, pyramid (normal), eye MUMMY (negative special) and the gilded ankh GOLD.
## It records the default HUD (no --ankh-hud flag -> style 2), hovers each of the 5 hanging plaques with the mouse
## (1 -> 2 -> 3 -> 4 -> 5), lets the low-time warning appear while hovering the gilded ankh, picks the gilded ankh
## (index 4), holds the placement banner, taps a sun block on the rising stack (old t=0 -> gilded ankh t=3 sp=gold,
## approved "Virada do Ankh" transform effect) and rests.
##   godot --path . --resolution 720x1280 --write-movie captures/anubis/ankh_hud_b5.avi --fixed-fps 30 \
##         -s res://tests/probe_ankh_hud_full.gd -- --fresh

const MID := Vector2(360, 690)

var game
var frames := 0
var _run_done := false


func _initialize() -> void:
	root.gui_disable_input = true
	game = load("res://scripts/game_3d.gd").new("anubis")
	root.add_child(game)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame
		frames += 1


func _btn(pos: Vector2, pressed: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	return e


func _motion(pos: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	return e


func _circle(center: Vector2, rx: float, ry: float, n := 14) -> Array:
	var pts := []
	for k in n + 1:
		var a := TAU * float(k) / float(n)
		pts.append(MID + center + Vector2(cos(a) * rx, sin(a) * ry))
	return pts


## Draws a stroke over `frames_total` rendered frames through the game's own aim handler; returns right after
## the release event (so the caller can react to a synchronous cast in the same frame).
func _stroke_anim(points: Array, frames_total: int) -> void:
	var pts := []
	for i in range(1, points.size()):
		var a: Vector2 = points[i - 1]
		var b: Vector2 = points[i]
		var n := maxi(1, int(ceil(a.distance_to(b) / 10.0)))
		for k in range(1, n + 1):
			pts.append(a.lerp(b, float(k) / float(n)))
	game._on_aim_input(_btn(points[0], true))
	await process_frame
	frames += 1
	var per_frame := maxi(1, int(ceil(float(pts.size()) / float(maxi(1, frames_total)))))
	var idx := 0
	while idx < pts.size():
		for k in per_frame:
			if idx < pts.size():
				game._on_aim_input(_motion(pts[idx]))
				idx += 1
		await process_frame
		frames += 1
	game._on_aim_input(_btn(points[points.size() - 1], false))


func _prep_board() -> void:
	game.demo_reset(11, 8)
	# flat latin stack on rows 4..11 (top row 4) and the REAL rise running (one row per 3.2 s)
	for r in range(0, 4):
		for c in 6:
			game.board.grid[r][c] = null
	for r in range(4, 12):
		for c in 6:
			game.board.grid[r][c] = game.board.new_block((r + c * 2) % 5)
	game.board.rise_speed = 80.0 / 3.2
	game.board.rise_pause = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.sand_timer = 1e9
	game.seal_timer = 1e9
	game.score = 0
	game.spells.next_upgrade_score = 100000000
	game.relic_offers_pending = 0
	game.choosing_upgrade = false
	Engine.time_scale = 1.0
	# Lv.3 Ankh: last 5 destroyed blocks, oldest -> newest, WITH specials (wild, mummy, gold)
	game.board.destroyed_history = [
		{"t": 0, "sp": ""},
		{"t": 2, "sp": "wild"},
		{"t": 1, "sp": ""},
		{"t": 4, "sp": "mummy"},
		{"t": 3, "sp": "gold"},
	]


func _cell_screen(cell: Vector2i) -> Vector2:
	return Vector2(120.0 + float(cell.x) * 80.0 + 40.0, 210.0 + float(cell.y) * 80.0 + 40.0 - game.board.rise_offset)


func _run() -> void:
	await _wait(0.35)
	game.probe_lock = true
	var ach = root.get_node_or_null("Achievements")
	if ach != null and ach.unlocked.is_connected(game._on_achievement):
		ach.unlocked.disconnect(game._on_achievement)
	if game.aim_overlay.gui_input.is_connected(game._on_aim_input):
		game.aim_overlay.gui_input.disconnect(game._on_aim_input)
	if game.ankh_overlay.gui_input.is_connected(game._on_ankh_input):
		game.ankh_overlay.gui_input.disconnect(game._on_ankh_input)
	game.skip_intro()
	await _wait(0.6)
	_prep_board()
	print("PROBE ankh-hud-full style=", game.ankh_hud_style, " ankh-fx=", game.ankh_fx_style)
	await _wait(0.5)
	game.spells.spells["ankh_return"].charge = 100.0
	game.spells.spells["ankh_return"].cooldown = 0.0
	game.spells.spells["ankh_return"].level = 3
	await _wait(0.35)

	# --- aim + ankh glyph (loop + crossbar/stem) ---
	print("MARK aim f=", Engine.get_frames_drawn(), " t=", game.time)
	game._begin_spell_aim("ankh_return")
	await _frames(3)
	await _stroke_anim(_circle(Vector2(0, -150), 66, 96, 14), 7)
	await process_frame
	frames += 1
	await _stroke_anim([MID + Vector2(-150, -20), MID + Vector2(150, -20), MID + Vector2(0, -20),
		MID + Vector2(0, -54), MID + Vector2(0, 240)], 9)
	var ch_str := ""
	for rec in game.spells.ankh_choices:
		ch_str += "%d:%s " % [int(rec.get("t", 0)), String(rec.get("sp", ""))]
	print("MARK cast f=", Engine.get_frames_drawn(), " choose=", str(game.spells.ankh_phase == "choose"),
		" choices=", game.spells.ankh_choices.size(), " [", ch_str, "] ts=", Engine.time_scale)
	# hold the picker open (still inside 3 s): unfurl + 5 plaques drop, hover each of the 5, warning, pick chip 5
	var guard := 0
	while game.ankh_rects.size() < 5 and guard < 40:
		await process_frame
		frames += 1
		guard += 1
	if game.ankh_rects.size() < 5:
		print("NO FIVE CHIPS (", game.ankh_rects.size(), ")")
		quit(5)
		return
	await _frames(18)   # rod extends, banner unfurls, 5 plaques drop in sequence
	print("MARK enter f=", Engine.get_frames_drawn(), " left=", game.spells.ankh_choose_left)
	for ci in 5:
		game._on_ankh_input(_motion((game.ankh_rects[ci] as Rect2).get_center()))
		await _frames(9 if ci < 4 else 14)   # 5th hover overlaps the low-time warning state
		print("MARK hover", ci, " f=", Engine.get_frames_drawn(), " hover=", game.ankh_hud_hover,
			" left=", game.spells.ankh_choose_left, " k=", str(game.ankh_hud_hover_k))
	print("MARK choose_warn f=", Engine.get_frames_drawn(), " left=", game.spells.ankh_choose_left, " dim=", game.ankh_dim_amt)

	# --- pick chip 5 (index 4: gilded ankh) ---
	var chip: Rect2 = game.ankh_rects[4]
	game._on_ankh_input(_btn(chip.get_center(), true))
	print("MARK pick f=", Engine.get_frames_drawn(), " phase=", game.spells.ankh_phase, " want_t=", int(game.spells.ankh_choices[4].get("t", 0)),
		" want_sp=", String(game.spells.ankh_choices[4].get("sp", "")))
	await _frames(27)   # place banner unfurls, special plaque swings in with aura, text, chevrons
	print("MARK place_mid f=", Engine.get_frames_drawn(), " phase=", game.spells.ankh_phase)

	# --- tap a sun block (old t=0) near the board centre ---
	var dst := Vector2i(-1, -1)
	var best := 1e9
	for rr in range(3, 11):
		for cc in 6:
			var bb = game.board.grid[rr][cc]
			if bb != null and bb.s == 0 and bb.fy >= 0.0 and int(bb.t) == 0 and String(bb.sp) == "":
				var sc := absf(float(cc) - 2.0) + absf(float(rr) - 6.5) * 0.4
				if sc < best:
					best = sc
					dst = Vector2i(cc, rr)
	if dst.x < 0:
		print("NO TARGET")
		quit(6)
		return
	var old_t: int = int(game.board.grid[dst.y][dst.x].t)
	game._on_ankh_input(_btn(_cell_screen(dst), true))
	var nb = game.board.grid[dst.y][dst.x]
	print("MARK place f=", Engine.get_frames_drawn(), " cell=", dst, " old_t=", old_t, " new_t=", int(nb.t), " new_sp=", String(nb.sp),
		" fx=", str(not game.ankh_fx.is_empty()), " phase=[", game.spells.ankh_phase, "]")
	await _frames(34)
	print("MARK end f=", Engine.get_frames_drawn(), " fx=", str(not game.ankh_fx.is_empty()), " board_running=", str(game.board.running))
	quit(0)
