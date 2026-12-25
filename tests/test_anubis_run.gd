extends SceneTree
## Runtime test of Anubis's 4 spells in the real 3D run (creator, 2026-12-19): spell cards, tap-to-pick walking
## mummies, 3-loop glyph for Linen Bindings, ankh glyph + 3s destroyed-block picker, scales glyph + burned blocks,
## and the flames/bandage overlays. Run: godot --headless --path . -s res://tests/test_anubis_run.gd -- --fresh

const Mid := Vector2(360, 690)   # BOARD_POS (120, 210) + board half (240, 480)
const BoardScript = preload("res://scripts/board.gd")

var fails := 0
var passes := 0
var game


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _initialize() -> void:
	game = load("res://scripts/game_3d.gd").new("anubis")
	root.add_child(game)
	_run.call_deferred()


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


func _draw(points: Array) -> void:
	game._on_aim_input(_btn(points[0], true))
	for i in range(1, points.size()):
		game._on_aim_input(_motion(points[i]))
	game._on_aim_input(_btn(points[points.size() - 1], false))


## Stem and loop of the compact ankh, one continuous stroke.
func _ankh_stroke() -> Array:
	var pts := [Mid + Vector2(0, 120), Mid + Vector2(0, -20)]
	for k in range(1, 23):
		var a := PI * 0.5 + TAU * float(k) / 22.0
		pts.append(Mid + Vector2(cos(a) * 48.0, -76.0 + sin(a) * 56.0))
	return pts


## The infinity gesture: one continuous stroke on the lemniscate stencil (same formula as the controller).
func _infinity_stroke() -> Array:
	var pts := []
	for i in 49:
		var t := PI * 0.5 + TAU * float(i) / 48.0
		var denom := 1.0 + sin(t) * sin(t)
		pts.append(Mid + Vector2(cos(t) * 120.0 / denom, sin(t) * cos(t) * 130.0 / denom))
	return pts


func _charge(sid: String) -> void:
	game.spells.spells[sid].charge = 100.0
	game.spells.spells[sid].cooldown = 0.0


func _cell_screen(cell: Vector2i) -> Vector2:
	return Vector2(120.0 + float(cell.x) * 80.0 + 40.0, 210.0 + float(cell.y) * 80.0 + 40.0)


func _tap(cell: Vector2i) -> void:
	game._on_aim_input(_btn(_cell_screen(cell), true))


## Demo reset without upgrade modals interrupting the spell flow (score milestones would freeze the run).
func _reset_board() -> void:
	game.demo_reset(11, 8)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.score = 0
	game.spells.next_upgrade_score = 100000000
	game.choosing_upgrade = false


func _run() -> void:
	await _wait(0.6)
	_reset_board()
	await _wait(0.2)
	check(game.god_id == "anubis", "game_3d accepts the anubis god id")
	check(game.spells.god_id == "anubis" and game.spells.order == ["mummy_path", "linen_wrap", "ankh_return", "duat_flames"],
		"the run builds Anubis's 4-spell controller")
	check(game.hudb_left_cards.size() == 4, "the left pillar builds 4 Anubis spell cards")
	check(game.wrap_fx_style == 7, "Linen Bindings uses the approved Option C refined 'Talisma em Linhas' visual (style 7) by default")
	check(game.mummy_fx_style == 3, "Wandering Mummy uses the approved 'Marcha do Guardiao' visual (style 3) by default")
	check(game.ankh_hud_style == 2 and game.ankh_fx_style == 1, "Ankh uses the approved HUD B (2) and Virada do Ankh (1) by default")
	check(game._is_anubis_spell("mummy_path") and not game._is_anubis_spell("sun_beam"), "Anubis spell predicate")
	check(game._mat_key({"t": 0, "sp": "", "burn": true, "walk": 0}) == "burn_sun", "burned blocks use the burn material")
	check(game._mat_key({"t": 1, "sp": "", "burn": false, "walk": 1}) == "mummy_walk_pyramid", "colored walking mummies use their colour material")
	check(game._mat_key({"t": 1, "sp": "wild", "burn": false, "walk": 2}) == "mummy_walk_white", "white universal mummy material")
	for i in 4:
		var sid: String = game.spells.order[i]
		var drawn: Array = [false]
		var box: Control = load("res://scripts/draw_box.gd").new(
			func(ci: Control) -> void:
				game._draw_spell_emblem(ci, Vector2(38, 38), sid, 62.0, Color.WHITE, 0)
				drawn[0] = true,
			Vector2(76, 76))
		game.add_child(box)
		await process_frame
		await process_frame
		check(drawn[0], "emblem of %s" % sid)
		box.free()

	# ---------------- Spell 1: Wandering Mummy (tap targets) ----------------
	_charge("mummy_path")
	game._begin_spell_aim("mummy_path")
	await _wait(0.05)
	check(game.spells.aiming_spell == "mummy_path" and absf(Engine.time_scale - 0.25) < 0.01, "mummy spell opens the slow-mo aim")
	# tapping a coin is ignored
	var coin_cell := Vector2i(-1, -1)
	for r in range(4, 12):
		for c in 6:
			if game.board.grid[r][c] != null and game.board.can_mummy_target(Vector2i(c, r)):
				coin_cell = Vector2i(c, r) if coin_cell.x < 0 else coin_cell
	game.board.grid[11][5].sp = "coin"
	_tap(Vector2i(5, 11))
	check(game.mummy_pick.is_empty() and game.spells.aiming_spell == "mummy_path", "a coin tap is ignored while picking mummy targets")
	# pick 1 valid block (Lv.1) -> casts immediately
	await _wait(0.5)
	var target := Vector2i(-1, -1)
	for r in range(11, 3, -1):
		for c in 6:
			var bb = game.board.grid[r][c]
			if target.x < 0 and bb != null and Vector2i(c, r) != Vector2i(5, 11) and game.board.can_mummy_target(Vector2i(c, r)):
				target = Vector2i(c, r)
	check(target.x >= 0, "found a valid block for Lv.1 mummy")
	_tap(target)
	await _wait(0.1)
	check(game.spells.get_charge("mummy_path") == 0.0 and game.spells.aiming_spell == "", "Lv.1 mummy cast consumes the charge and closes the aim")
	var picked_block = game.board.grid[target.y][target.x]
	check(picked_block != null and int(picked_block.get("wrap_to", 0)) == 1 and int(picked_block.get("walk", 0)) == 0,
		"the picked block enters the 1.5 s bandaging animation (wrap_to 1, not walking yet)")
	check(absf(Engine.time_scale - 1.0) < 0.01, "slow-mo ends after the cast")
	await _wait(1.85)
	check(game.board.grid[target.y][target.x] != null and int(game.board.grid[target.y][target.x].get("walk", 0)) == 1,
		"after 1.5 s the wrapped block is a walking mummy")
	# Lv.3: three picks + a red mummy on the board converting to a white universal mummy
	var ready_events: Array = []
	game.board.walker_ready.connect(func(cell, white): ready_events.append([cell, white]))
	game.spells.upgrade_spell("mummy_path")
	game.spells.upgrade_spell("mummy_path")
	for c in [0, 1]:
		var nb0 = game.board.grid[11][c]
		nb0.walk = 0
		nb0.wrap_to = 0
		nb0.wrap_t = 0.0
		nb0.s = BoardScript.S.IDLE
		nb0.fy = 0.0
	game.board.grid[11][0].sp = "mummy"
	game.board.grid[11][1].sp = "scale"
	_charge("mummy_path")
	game._begin_spell_aim("mummy_path")
	await _wait(0.05)
	var picked := 0
	for c in 6:
		for r in range(9, 12):
			if picked < 3 and game.spells.aiming_spell == "mummy_path" and Vector2i(c, r) != target:
				var nb = game.board.grid[r][c]
				if nb != null and game.board.can_mummy_target(Vector2i(c, r)):
					_tap(Vector2i(c, r))
					picked += 1
	check(picked == 3 and game.spells.aiming_spell == "", "Lv.3 collects 3 taps and casts")
	check(game.board.wrap_count() >= 5, "Lv.3 starts wrapping the 3 picked blocks and the 2 negative blocks (%d)" % game.board.wrap_count())
	await _wait(1.9)
	var white_ready := 0
	for ev in ready_events:
		if bool(ev[1]):
			white_ready += 1
	check(white_ready >= 2, "Lv.3 converted the red mummy and the Apep rock into white universal mummies (%d)" % white_ready)

	# ---------------- Spell 2: Linen Bindings (infinity glyph) ----------------
	_reset_board()
	await _wait(0.2)
	_charge("linen_wrap")
	game.score = 0
	game._begin_spell_aim("linen_wrap")
	await _wait(0.05)
	check(game.spells.aiming_spell == "linen_wrap", "linen wrap aim starts")
	_draw(_infinity_stroke())
	await _wait(0.1)
	check(game.spells.aiming_spell == "" and game.spells.is_wrap_active() and game.spells.wrap_left > 4.5 and game.spells.wrap_left <= 5.0,
		"one continuous infinity stroke casts Linen Bindings for 5 s (Lv.1)")
	check(game.spells.get_charge("linen_wrap") == 0.0, "Linen Bindings charge is spent")
	check(game.score == 1000, "PERFECT infinity drawing adds 1000 points (%d)" % game.score)
	check(game.board.top_wrap and game.wrap_overlay.visible, "the top is locked and the discreet linen indicator is visible while active")
	game.spells.add_charge_from_clear({5: 9}, {}, "", true)
	check(game.spells.get_charge("linen_wrap") == 0.0, "Linen Bindings cannot recharge while active")
	# end the wrap quickly
	game.spells.wrap_left = 0.05
	await _wait(0.25)
	check(not game.board.top_wrap and not game.wrap_overlay.visible and not game.spells.is_wrap_active(), "when the wrap ends the top unlocks and the overlay hides")
	game.spells.add_charge_from_clear({5: 3}, {}, "", true)
	check(game.spells.get_charge("linen_wrap") > 0.0, "Linen Bindings recharges again after it ends")
	# the full infinity loop never lifted casts at once, long before the aim time ends (creator, 2026-12-24)
	_reset_board()
	await _wait(0.05)
	_charge("linen_wrap")
	game.score = 0
	game._begin_spell_aim("linen_wrap")
	await _wait(0.05)
	var inf_pts: Array = _infinity_stroke()
	game._on_aim_input(_btn(inf_pts[0], true))
	for i in range(1, inf_pts.size()):
		game._on_aim_input(_motion(inf_pts[i]))
	await _wait(0.15)
	check(game.spells.aiming_spell == "" and game.spells.is_wrap_active(), "full infinity loop never lifted casts Linen Bindings at once")
	check(game.score == 1000, "PERFECT infinity loop never lifted adds 1000 points (%d)" % game.score)

	# ---------------- Spell 3: Ankh of Return ----------------
	_reset_board()
	await _wait(0.2)
	# destroy two blocks to fill the history
	var cells: Array = []
	for rr in range(11, 3, -1):
		for cc in 6:
			var hb = game.board.grid[rr][cc]
			if hb != null and hb.sp == "" and cells.size() < 4:
				cells.append(Vector2i(cc, rr))
	game.board.destroy_cells(cells, false, "")
	await _wait(1.2)
	check(game.board.destroyed_history.size() >= 4, "destroyed blocks enter the Anubis history (%d)" % game.board.destroyed_history.size())
	_charge("ankh_return")
	game._begin_spell_aim("ankh_return")
	await _wait(0.05)
	check(game.spells.aiming_spell == "ankh_return", "ankh aim starts")
	# compact ankh: stem + loop, then crossbar = 2 strokes
	_draw(_ankh_stroke())
	_draw([Mid + Vector2(-88, -12), Mid + Vector2(88, -12)])
	await _wait(0.15)
	check(game.spells.aiming_spell == "" and game.spells.ankh_phase == "choose", "ankh glyph opens the 3 s destroyed-block picker")
	check(game.ankh_overlay.visible, "the Ankh overlay is visible")
	await _wait(0.3)
	check(not game.board.running, "the world is paused while the destroyed-block picker is open")
	check(game.ankh_dim_amt > 0.6 and game.ankh_dim_rect.visible, "the dark halftone overlay is over the environment during the choice")
	check(game.ankh_rects.size() == 3, "Lv.1 offers 3 destroyed blocks (%d chips)" % game.ankh_rects.size())
	var chips_in_board := true
	for rr in game.ankh_rects:
		var cr: Rect2 = rr
		if cr.position.x < 120.0 or cr.end.x > 600.0 or cr.position.y < 210.0 or cr.end.y > 450.0:
			chips_in_board = false
	check(chips_in_board, "Ankh chips live inside the board, in the top threshold rows (limiar final)")
	var chip0: Rect2 = game.ankh_rects[0]
	var want_t: int = int(game.spells.ankh_choices[0].t)
	game._on_ankh_input(_btn(chip0.get_center(), true))
	check(game.spells.ankh_phase == "place", "tapping a chip enters the place phase")
	await _wait(0.35)
	check(not game.board.running, "the world stays paused while choosing the board block to replace")
	check(game.ankh_dim_amt < 0.2 and not game.ankh_dim_rect.visible, "the dark halftone overlay fades out once the destroyed block is chosen")
	var dst := Vector2i(-1, -1)
	for rr in range(4, 12):
		for cc in 6:
			if dst.x < 0 and game.board.grid[rr][cc] != null and game.board.grid[rr][cc].s == BoardScript.S.IDLE and game.board.grid[rr][cc].fy >= 0.0:
				dst = Vector2i(cc, rr)
	check(dst.x >= 0, "found a board block for the ankh target")
	var old_ref = game.board.grid[dst.y][dst.x]
	game._on_ankh_input(_btn(_cell_screen(dst), true))
	check(game.spells.ankh_phase == "" and game.board.grid[dst.y][dst.x] != null and int(game.board.grid[dst.y][dst.x].t) == want_t
		and not is_same(game.board.grid[dst.y][dst.x], old_ref), "the clicked block is replaced by the chosen destroyed block")
	check(game.board.running, "the world resumes after placing the block")
	await _wait(0.1)
	check(not game.ankh_overlay.visible, "the Ankh overlay hides after placing")
	# expiry: draw ankh, pick nothing for 3 s -> charge lost, world resumes
	_charge("ankh_return")
	game._begin_spell_aim("ankh_return")
	await _wait(0.05)
	_draw(_ankh_stroke())
	_draw([Mid + Vector2(-88, -12), Mid + Vector2(88, -12)])
	await _wait(0.15)
	check(game.spells.ankh_phase == "choose", "second Ankh offer opened")
	check(not game.board.running, "second offer pauses the world too")
	await _wait(3.2)
	check(game.spells.ankh_phase == "" and not game.ankh_overlay.visible and game.spells.get_charge("ankh_return") == 0.0,
		"3 s without a pick loses the Ankh charge and closes the overlay")
	check(game.board.running, "the world resumes after the Ankh offer expires")
	await _wait(0.25)
	check(not game.ankh_dim_rect.visible, "the halftone overlay is gone after expiry")

	# ---------------- Spell 4: Duat Flames ----------------
	_reset_board()
	await _wait(0.3)
	_charge("duat_flames")
	game.score = 0
	game._begin_spell_aim("duat_flames")
	await _wait(0.05)
	check(game.spells.aiming_spell == "duat_flames", "duat flames aim starts")
	_draw([Mid + Vector2(0, -96), Mid + Vector2(0, 100)])
	check(game.spells.aiming_spell == "duat_flames", "after the post the scales are still waiting for the beam")
	_draw([Mid + Vector2(-126, -62), Mid + Vector2(-94, -14), Mid + Vector2(-62, -62), Mid + Vector2(62, -62),
		Mid + Vector2(94, -14), Mid + Vector2(126, -62)])
	await _wait(0.2)
	check(game.spells.aiming_spell == "" and game.spells.get_charge("duat_flames") == 0.0, "two-stroke scales cast Duat Flames")
	check(game.board.burn_count() == 1, "Lv.1 burns 1 bottom block")
	await _wait(0.3)
	check(game.flame_amt > 0.1, "the dark blue flames layer fades in while a burned block remains (%.2f)" % game.flame_amt)
	var burned_ok := false
	for r in 12:
		for c in 6:
			var bb = game.board.grid[r][c]
			if bb != null and bool(bb.get("burn", false)):
				burned_ok = game._mat_key(bb).begins_with("burn_")
	check(burned_ok, "the burned block uses the charred blue-black material")
	# clearing the burned block (not a match) removes the flames without detonating
	var burn_cells := []
	for r in 12:
		for c in 6:
			var bb2 = game.board.grid[r][c]
			if bb2 != null and bool(bb2.get("burn", false)):
				burn_cells.append(Vector2i(c, r))
	game.board.destroy_cells(burn_cells, false, "")
	await _wait(1.6)
	check(game.board.burn_count() == 0 and game.flame_amt < 0.2, "flames fade out once no burned block remains (%.2f)" % game.flame_amt)

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
