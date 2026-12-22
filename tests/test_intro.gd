extends SceneTree
## Entrance checks (chosen entrance "Vento do Nilo" with halftone, scripts/ui/intro_wind.gd; the default of every run).
##   godot --headless --path . -s res://tests/test_intro.gd -- --fresh
## Verifies: settled camera + frozen board + HUD B not ready at frame 0; a real tap anywhere (even on the pause
## button or the board) skips the entrance and is consumed (no pause, no drag); the natural finish leaves every HUD B
## control at its exact home, the band reveal neutral, the camera settled, the board running and HUD/board input live.

const BAND_FULL := Vector2(720.0, 230.0)

var passes := 0
var fails := 0
var game_script: GDScript


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _click(canvas_pos: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = root.get_final_transform() * canvas_pos
	ev.global_position = ev.position
	Input.parse_input_event(ev)


func _new_game():
	if game_script == null:
		game_script = load("res://scripts/game_3d.gd")
	var g = game_script.new("ra", false, {}, "")
	root.add_child(g)
	return g


func _hud_home(g) -> bool:
	var ok := true
	ok = ok and g.hudb_band_clip.position.is_equal_approx(Vector2.ZERO) and g.hudb_band_clip.size.is_equal_approx(BAND_FULL)
	ok = ok and g.hudb_band.position.is_equal_approx(Vector2.ZERO)
	var rx = (g.hudb_band.material as ShaderMaterial).get_shader_parameter("reveal_x")
	ok = ok and (rx == null or float(rx) >= 9000.0)   # wind reveal disabled again (band fully visible)
	ok = ok and g.hudb_score_slot.position.is_equal_approx(Vector2(12, 14)) and absf(g.hudb_score_slot.rotation) < 0.0001
	ok = ok and g.hudb_score_slot.scale.is_equal_approx(Vector2.ONE) and is_equal_approx(g.hudb_score_slot.modulate.a, 1.0)
	ok = ok and g.hudb_phase.position.is_equal_approx(Vector2(470, 14)) and is_equal_approx(g.hudb_phase.rotation, deg_to_rad(2.0))
	ok = ok and g.hudb_phase.scale.is_equal_approx(Vector2.ONE) and is_equal_approx(g.hudb_phase.modulate.a, 1.0)
	ok = ok and g.hudb_portrait_slot.position.is_equal_approx(Vector2(284, 34)) and absf(g.hudb_portrait_slot.rotation) < 0.0001
	ok = ok and g.hudb_portrait_slot.scale.is_equal_approx(Vector2.ONE) and is_equal_approx(g.hudb_portrait_slot.modulate.a, 1.0)
	# the threat cards are not parked on the HUD: hidden outside the last 10 s before their wave (creator, 2026-12-20)
	ok = ok and not g.sand_widget.visible and not g.apep_widget.visible and not g.mummy_widget.visible and not g.seal_widget.visible
	ok = ok and is_equal_approx(g.sand_widget.rotation, deg_to_rad(-4.5)) and is_equal_approx(g.apep_widget.rotation, deg_to_rad(-3.0))
	ok = ok and is_equal_approx(g.mummy_widget.rotation, deg_to_rad(4.0)) and is_equal_approx(g.seal_widget.rotation, deg_to_rad(3.5))
	ok = ok and g.coin_card.position.is_equal_approx(Vector2(18, 118)) and is_equal_approx(g.coin_card.rotation, deg_to_rad(1.5))
	ok = ok and g.coin_card.scale.is_equal_approx(Vector2.ONE) and is_equal_approx(g.coin_card.modulate.a, 1.0)
	ok = ok and g.hudb_pause.position.is_equal_approx(Vector2(651, 3)) and absf(g.hudb_pause.rotation) < 0.0001
	ok = ok and g.hudb_pause.scale.is_equal_approx(Vector2.ONE) and is_equal_approx(g.hudb_pause.modulate.a, 1.0)
	ok = ok and g.left_pillar.position.is_equal_approx(Vector2(0, 220)) and is_equal_approx(g.left_pillar.modulate.a, 1.0)
	ok = ok and g.right_pillar.position.is_equal_approx(Vector2(604, 220)) and is_equal_approx(g.right_pillar.modulate.a, 1.0)
	for i in g.hudb_left_cards.size():
		var card: Control = g.hudb_left_cards[i]
		ok = ok and card.position.is_equal_approx(Vector2(0, float(i) * 168.0))
		ok = ok and absf(card.rotation) < 0.0001 and card.scale.is_equal_approx(Vector2.ONE)
		ok = ok and is_equal_approx(card.modulate.a, 1.0)
	return ok


func _hud_hidden_at_start(g) -> bool:
	if g.hudb_score_slot.modulate.a > 0.001 or g.hudb_phase.modulate.a > 0.001 or g.hudb_portrait_slot.modulate.a > 0.001:
		return false
	if g.apep_widget.visible or g.mummy_widget.visible or g.sand_widget.visible or g.seal_widget.visible or g.hudb_pause.modulate.a > 0.001:
		return false
	if g.coin_card.modulate.a > 0.001:
		return false
	if g.right_pillar.modulate.a > 0.001:
		return false
	for card in g.hudb_left_cards:
		if (card as Control).modulate.a > 0.001:
			return false
	var bc: Vector2 = g.hudb_band_clip.size
	if bc.x * bc.y < 1.0 or bc.y < 1.0 or bc.x < 1.0:
		return true
	var rx = (g.hudb_band.material as ShaderMaterial).get_shader_parameter("reveal_x")
	return rx != null and float(rx) <= 0.0


func _pieces_normal(g) -> bool:
	for uid in g.pieces:
		var P = g.pieces[uid]
		var mi: MeshInstance3D = P.mi
		if not mi.visible:
			return false
		if mi.scale.distance_to(Vector3(0.9, 0.9, 0.9)) > 0.03:
			return false
	return true


func _run() -> void:
	var g = _new_game()
	print("entrance: Vento do Nilo (halftone) -- default of every run")

	# --- state right after _ready (frame 0, before any process) ---
	check(g.intro_active and g.intro_ctrl != null and g.intro == 0.0, "entrance starts active with intro=0 (settled camera)")
	check(g.cam.position.is_equal_approx(Vector3(3.0, -1.6, 30.4)) and is_zero_approx(g.cam.rotation.x), "camera at its settled place and tilt on frame 0")
	check(not g.board.running and g.intro_blocker != null and g.intro_ctrl.total <= 3.0, "board frozen, tap blocker present, total %.2f s <= 3 s" % g.intro_ctrl.total)
	check(_hud_hidden_at_start(g), "HUD B is NOT ready at frame 0 (band reveal front <= 0, every card/portrait/pillar alpha 0)")
	var rx0 = (g.hudb_band.material as ShaderMaterial).get_shader_parameter("reveal_x")
	check(rx0 != null and float(rx0) <= 0.0, "halftone band starts hidden through the shader reveal (reveal_x %.1f)" % float(rx0))
	check(g.hudb_left_cards.size() == 4, "left pillar cards are 4 separate draw controls")
	var foot: float = g.HUDB_PORTRAIT_POS.y + 200.0   # the art ends there; the dust shows just below it
	check(g.intro_ctrl.puffs.any(func(p) -> bool: return absf(p[0] - 318.0) < 1.0 and absf(p[1] - foot) <= 12.0), "the portrait lands on its dust")
	g._toggle_pause()
	check(not g.paused and g.pause_layer == null, "pause is ignored while the entrance plays")

	# mid-entrance: board still frozen, blocks untouched
	await _wait(0.28)
	check(g.intro_active and not g.board.running and is_zero_approx(g.board.rise_offset), "mid-entrance board still frozen (rise_offset 0)")
	check(g.pieces.size() > 0 and _pieces_normal(g), "blocks exist and stay whole (scale 0.9) during the entrance")
	check(not g.intro_piece_hook.is_valid(), "no block hook installed")

	# natural finish
	var wait_left: float = (g.intro_ctrl.total if g.intro_ctrl != null else 1.4) + 0.45
	await _wait(wait_left)
	# a slow frame is clamped in the entrance's own clock but not in the timer above: wait for the real end
	for i in 600:
		if not g.intro_active:
			break
		await process_frame
	await _wait(0.1)
	check(not g.intro_active and g.intro_ctrl == null and g.intro_blocker == null, "entrance finished by itself and freed its controller/blocker")
	check(g.board.running and not g.paused and g.board.rise_pause <= 0.36, "board running again when the entrance ends")
	check(_hud_home(g), "every HUD B control at its exact home (band full + reveal neutral, cards/portrait/pillars opaque and unrotated)")
	check(_pieces_normal(g), "every block at its normal scale after the entrance")
	# a real click on pause now works
	await _wait(0.25)
	_click(Vector2(687, 39), true)
	await _frames(2)
	_click(Vector2(687, 39), false)
	await _frames(2)
	check(g.paused and g.pause_layer != null, "HUD input is live after the entrance (pause opens)")
	g._toggle_pause()
	g.queue_free()
	await _frames(3)

	# --- tap skip: a real press on the pause button spot during the entrance skips and does NOT open pause ---
	var g2 = _new_game()
	await _wait(0.22)
	check(g2.intro_active, "skip run: still playing at 0.22 s")
	_click(Vector2(687, 39), true)
	await _frames(2)
	_click(Vector2(687, 39), false)
	await _frames(2)
	check(not g2.intro_active and g2.intro_ctrl == null and g2.intro_blocker == null, "skip: tap on the pause spot skips the entrance")
	check(not g2.paused and g2.pause_layer == null, "skip: the skipping tap is consumed (pause did not open)")
	check(g2.board.running and _hud_home(g2) and _pieces_normal(g2), "skip: final state exact (board running, HUD home, blocks normal)")
	await _wait(0.2)
	check(not g2.paused and g2.board.running, "skip: still playable 0.2 s later")
	g2.queue_free()
	await _frames(3)

	# --- tap skip on the board: skips, no stone dragged ---
	var g3 = _new_game()
	await _wait(0.18)
	_click(Vector2(360, 640), true)
	await _frames(2)
	check(not g3.intro_active and not g3.board.drag_active, "skip (board): tap on the board skips and starts no drag")
	_click(Vector2(360, 640), false)
	await _frames(2)
	check(g3.board.running and _hud_home(g3) and _pieces_normal(g3), "skip (board): final state exact, board playable")
	g3.queue_free()
	await _frames(2)

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _initialize() -> void:
	_run.call_deferred()
