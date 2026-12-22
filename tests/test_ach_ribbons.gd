extends SceneTree
## Results achievement ribbons (scripts/ui/results_achievements.gd + game_3d routing, 2026-12-19):
## in-game unlocks toast, unlocks at the closed run go to the results ribbons, the shelf's bouncing arrow opens
## the scrollable panel listing every achievement of the run. Run:
##   godot --headless --path . -s res://tests/test_ach_ribbons.gd -- --fresh

const RA = preload("res://scripts/ui/results_achievements.gd")
const TIMEOUT_S := 90.0

var passes := 0
var fails := 0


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


func _initialize() -> void:
	var killer := create_timer(TIMEOUT_S, true, false, true)
	killer.timeout.connect(func():
		print("TIMEOUT: test_ach_ribbons exceeded %.0f s" % TIMEOUT_S)
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var ach: Node = root.get_node("Achievements")
	var loc: Node = root.get_node("Locale")
	for k in ["ACH_RESULT_TITLE", "ACH_RESULT_COUNT", "ACH_RESULT_LEVEL"]:
		check(loc.text_in("en", k) != "" and loc.text_in("pt_BR", k) != "", "string %s has EN and PT text" % k)
	var defs := [ach.get_def("combo_ra_6"), ach.get_def("score_endless_ra_3"), ach.get_def("cleared_sun_3"),
		ach.get_def("phase_ra_4"), ach.get_def("runs_1")]
	# ---------------- module: shelf + panel ----------------
	var layer := Control.new()
	layer.size = Vector2(720, 1280)
	root.add_child(layer)
	var slab := Panel.new()
	slab.position = Vector2(56, 140)
	slab.size = Vector2(608, 440)
	layer.add_child(slab)
	var shelf = RA.new()
	shelf.position = Vector2.ZERO
	shelf.size = Vector2(608, 440)
	slab.add_child(shelf)
	shelf.setup(defs, layer)
	shelf.appear(0.05)
	await _wait(0.6)
	check(shelf.arrow_node() != null and shelf.arrow_node().visible, "shelf shows the animated arrow when there are 2+ achievements")
	check(shelf._front != null and shelf._front.def.id == "combo_ra_6", "front ribbon shows the first achievement earned")
	check(shelf._back != null and shelf._back.def.id == "score_endless_ra_3", "second ribbon peeks behind the first")
	check(shelf._front.compact and shelf._back.compact, "shelf ribbons are single-line (compact) ribbons")
	check(shelf.panel_node() != null and not shelf.panel_node().visible and not shelf.is_panel_open(), "panel starts closed")
	var c0: Label = shelf._count_lbl
	check(c0 != null and c0.text.contains("5"), "count label says 5 achievements (%s)" % (c0.text if c0 != null else "nil"))
	# arrow bobs (animation)
	var ya: float = shelf.arrow_node().position.y
	var moved := false
	for i in 20:
		await process_frame
		if absf(shelf.arrow_node().position.y - ya) > 0.3:
			moved = true
			break
	if not root.get_node("Settings").reduce_motion():
		check(moved, "arrow bobs gently")
	shelf.arrow_node().pressed.emit()
	await _wait(0.4)
	check(shelf.is_panel_open() and shelf.panel_node().visible, "pressing the arrow opens the panel")
	check(shelf.arrow_node().up, "shelf arrow flips up while the panel is open")
	check(shelf._list.get_child_count() == defs.size(), "panel lists every achievement of the run (%d)" % shelf._list.get_child_count())
	var first_ribbon = shelf._list.get_child(0).get_child(0)
	check(first_ribbon != null and not first_ribbon.compact and first_ribbon.def.id == "combo_ra_6", "list ribbons are two-line ribbons with title/level")
	# scrollable list: 5 ribbons exceed the viewport
	await _wait(0.15)
	var sc: ScrollContainer = shelf.scroll_node()
	var bar: VScrollBar = sc.get_v_scroll_bar()
	check(bar.max_value > bar.page + 1.0, "ribbon list overflows the viewport (max %.0f > page %.0f)" % [bar.max_value, bar.page])
	check(shelf._thumb.frac_size < 0.999, "scroll indicator thumb reflects the overflow")
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_WHEEL_DOWN
	ev.pressed = true
	shelf._catch._gui_input(ev)
	await _frames(3)
	check(sc.scroll_vertical > 0, "mouse wheel scrolls the ribbon list (%d)" % sc.scroll_vertical)
	sc.scroll_vertical = 0
	await _frames(2)
	var md := InputEventMouseButton.new()
	md.button_index = MOUSE_BUTTON_LEFT
	md.pressed = true
	shelf._catch._gui_input(md)
	var mm := InputEventMouseMotion.new()
	mm.relative = Vector2(0, -90)
	shelf._catch._gui_input(mm)
	await _frames(3)
	check(sc.scroll_vertical > 0, "click-drag scrolls the ribbon list (%d)" % sc.scroll_vertical)
	var mu := InputEventMouseButton.new()
	mu.button_index = MOUSE_BUTTON_LEFT
	mu.pressed = false
	shelf._catch._gui_input(mu)
	sc.scroll_vertical = 4
	await _frames(2)
	var ty0: float = shelf._thumb.frac_pos
	sc.scroll_vertical = 200
	await _frames(2)
	check(shelf._thumb.frac_pos >= ty0, "scroll thumb follows the scroll position")
	# close arrow inside the panel
	var close_btn = null
	for c in shelf.panel_node().get_children():
		if c is Control and c.has_signal("pressed") and c.has_method("place"):
			close_btn = c
	check(close_btn != null, "panel has its own close arrow")
	if close_btn != null:
		close_btn.pressed.emit()
	await _wait(0.45)
	check(not shelf.is_panel_open() and not shelf.panel_node().visible and not shelf.arrow_node().up, "close arrow collapses the panel and flips the shelf arrow down")
	shelf.arrow_node().pressed.emit()
	await _wait(0.35)
	check(shelf.is_panel_open(), "shelf arrow re-opens the panel")
	shelf.arrow_node().pressed.emit()
	await _wait(0.45)
	check(not shelf.is_panel_open(), "shelf arrow closes the panel again")
	layer.queue_free()
	await _frames(2)
	# single achievement: ribbon only, no arrow / no panel
	var layer1 := Control.new()
	layer1.size = Vector2(720, 1280)
	root.add_child(layer1)
	var one = RA.new()
	one.position = Vector2.ZERO
	one.size = Vector2(608, 440)
	layer1.add_child(one)
	one.setup([defs[0]], layer1)
	one.appear(0.02)
	await _frames(6)
	check(one._front != null and one.arrow_node() == null and one.panel_node() == null, "one achievement: ribbon only, no arrow or panel")
	layer1.queue_free()
	await _frames(2)
	# ---------------- game routing + results ----------
	var save: Node = root.get_node("Save")
	save.reset_progress()
	var game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	await _wait(0.7)
	game.demo_reset(11, 5)
	await _frames(3)
	game._on_achievement(defs[0])
	await _frames(3)
	check(game.run_achievements.size() == 1, "mid-run unlock is recorded in run_achievements")
	check(game.wall_carving.plate != null, "mid-run unlock is carved into the pillar")
	check((game.wall_carving.plate as Control).is_inside_tree(), "the carving is mounted in the running HUD")
	game._summary_pending = true
	game.finalized = true
	game._on_achievement(defs[1])
	game._on_achievement(defs[2])
	await _frames(3)
	check(game.run_achievements.size() == 3, "unlocks at the closed run join the results list")
	check(game.wall_carving.plate != null and game.wall_carving.queue.is_empty(), "nothing else is queued once the summary is pending")
	game.score = 2600
	game.chain_peak = 3
	game.phase = 4
	game.run_gold = 33
	game.prev_best = 2000
	game.game_over = true
	game.board.running = false
	game._show_results()
	await _frames(4)
	check(game.wall_carving.plate == null, "opening the summary clears the carving still on the pillar")
	var shelf2 = null
	if game.results != null:
		for n in game.results.find_children("*", "", true, false):
			if n.get_script() == RA:
				shelf2 = n
	check(shelf2 != null, "results slab mounts the achievement ribbon shelf")
	if shelf2 != null:
		check(shelf2.defs.size() == 3 and shelf2.arrow_node() != null, "shelf carries the 3 run achievements and the arrow")
		var sub_ok := false
		for l in game.results.get_child(0).find_children("*", "Label", true, false):
			if l.text == game.tr("OVER_RECORD").to_upper():
				var sheet: Control = l.get_parent()
				sub_ok = sheet.position.y + sheet.size.y - 28.0 <= shelf2.position.y + 343.0
		check(sub_ok, "the ribbon deck sits below the record ribbon")
		shelf2.arrow_node().pressed.emit()
		await _wait(0.4)
		check(shelf2.is_panel_open() and shelf2.panel_node().visible and shelf2._list.get_child_count() == 3, "arrow opens the panel with the 3 ribbons")
	game.queue_free()
	await _frames(2)
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
