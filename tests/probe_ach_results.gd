extends SceneTree
## Stills / movie of the run-summary achievements (in-game toast, results ribbon deck under "New record!",
## bouncing arrow opening the scrollable ribbon panel). Windowed 720x1280:
##   godot --path . --resolution 720x1280 -s res://tests/probe_ach_results.gd -- --fresh --stills --out=DIR [--mode=main|single|eight]
## Movie Maker (main only):
##   godot --path . --resolution 720x1280 --write-movie OUT/f.png --fixed-fps 30 -s res://tests/probe_ach_results.gd -- --fresh

const RA = preload("res://scripts/ui/results_achievements.gd")

var game
var out_dir := "user://probe/"
var stills := false
var mode := "main"
var _idle_frames := 0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a == "--stills":
			stills = true
		elif a.begins_with("--mode="):
			mode = a.trim_prefix("--mode=")
		elif a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
	if stills:
		DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(shot_name: String) -> void:
	if not stills:
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))
	print("shot ", shot_name)


func _canvas_to_window(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func _mouse_btn(pos_canvas: Vector2, down: bool, button := MOUSE_BUTTON_LEFT) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = button
	ev.pressed = down
	ev.position = _canvas_to_window(pos_canvas)
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down and button == MOUSE_BUTTON_LEFT else 0
	ev.factor = 1.0
	Input.parse_input_event(ev)


func _mouse_move(pos_canvas: Vector2, rel: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _canvas_to_window(pos_canvas)
	ev.global_position = ev.position
	ev.relative = rel
	ev.button_mask = 0
	Input.parse_input_event(ev)


func _click(pos_canvas: Vector2) -> void:
	_mouse_move(pos_canvas, Vector2(2, 1))
	await _frames(3)
	_mouse_btn(pos_canvas, true)
	await _frames(3)
	_mouse_btn(pos_canvas, false)
	await _frames(3)


func _find_shelf(n: Node):
	if n.get_script() == RA:
		return n
	for c in n.get_children():
		var f = _find_shelf(c)
		if f != null:
			return f
	return null


func _end_summary(run_defs: Array, score_v: int) -> void:
	game.run_achievements = run_defs.duplicate()
	game._summary_pending = true
	game.finalized = true
	game.score = score_v
	game.chain_peak = 2
	game.phase = 4
	game.run_gold = 102
	game.prev_best = 12000
	game.game_over = true
	game.board.running = false
	game._show_results()


func _run() -> void:
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	await _wait(0.4)
	game.skip_intro()
	await _wait(0.45)
	game.demo_reset(11, 6)
	game.board.running = false
	game.board.rise_pause = 1e9
	await _frames(4)
	var ach: Node = root.get_node("Achievements")
	var defs := [ach.get_def("combo_ra_6"), ach.get_def("score_endless_ra_3"), ach.get_def("chain_ra_4"),
		ach.get_def("item_sun_ray_1"), ach.get_def("cleared_sun_3"), ach.get_def("gold_1")]
	if mode == "single":
		_end_summary([defs[0]], 14206)
		await _wait(2.6)
		await _shot("single_resumo")
		quit()
		return
	if mode == "eight":
		var many: Array = defs.duplicate()
		var pool: Array = ach.defs
		many.append(pool[37])
		many.append(pool[412])
		_end_summary(many, 18840)
		await _wait(2.4)
		await _shot("eight_resumo")
		var shelf8 = _find_shelf(game.results)
		if shelf8 != null and shelf8.arrow_node() != null:
			await _click(shelf8.arrow_node().get_global_rect().get_center())
		await _wait(0.7)
		var sc8: ScrollContainer = shelf8.scroll_node()
		var bar8 := sc8.get_v_scroll_bar()
		print("EIGHT max=%.0f page=%.0f" % [bar8.max_value, bar8.page])
		sc8.scroll_vertical = int(bar8.max_value)
		await _wait(0.4)
		await _shot("eight_painel_fim")
		await _wait(0.2)
		quit()
		return
	# main: 1. in-game unlock notification (toast only, as requested)
	game._on_achievement(defs[0])
	await _wait(0.5)
	await _shot("1_toast_ingame")
	await _wait(0.35)
	game._clear_ach_toasts()
	game.run_achievements.clear()
	await _wait(0.2)
	# 2. free run ends with a new record and 6 achievements: ribbons appear below "New record!"
	_end_summary(defs, 14206)
	await _wait(0.75)
	await _shot("2_resumo_entrando")
	await _wait(1.75)
	await _shot("3_resumo_faixas")
	var shelf = _find_shelf(game.results) if game.results != null else null
	if shelf == null:
		print("NO SHELF")
		quit()
		return
	# 3. click the bouncing arrow: scrollable ribbon panel opens
	var ar = shelf.arrow_node()
	if ar != null:
		await _click(ar.get_global_rect().get_center())
	await _wait(0.7)
	await _shot("4_painel_aberto")
	# 4. wheel down twice over the list
	var sc: ScrollContainer = shelf.scroll_node()
	var sc_center := sc.get_global_rect().get_center()
	_mouse_move(sc_center, Vector2(0, 1))
	await _frames(3)
	_mouse_btn(sc_center, true, MOUSE_BUTTON_WHEEL_DOWN)
	_mouse_btn(sc_center, false, MOUSE_BUTTON_WHEEL_DOWN)
	_mouse_btn(sc_center, true, MOUSE_BUTTON_WHEEL_DOWN)
	_mouse_btn(sc_center, false, MOUSE_BUTTON_WHEEL_DOWN)
	await _wait(0.4)
	await _shot("5_painel_rolado")
	# 5. click the arrow again (now flipped up) to close the panel
	if ar != null:
		await _click(ar.get_global_rect().get_center())
	await _wait(0.45)
	await _shot("6_painel_fechado")
	print("PANEL_OPEN_AFTER_CLOSE=%s" % str(shelf.is_panel_open()))
	await _wait(0.2)
	quit()
