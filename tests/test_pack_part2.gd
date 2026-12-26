extends SceneTree
## Improvements pack, part 2: the rules that have no picture of their own. Lotus from phase III in free runs (11),
## Line Cut level 3 score bonus (12), colour-blind palette lookup (13), achievement toast rows (14), tile_gold and
## relic_offers_pending in the run save (16), the 120 ms tap buffer on a falling stone (19), the Sun Beam firing only
## on a mostly-vertical pull (19) and the sfx voice steal (19). Test files only, never the real save. Run:
## godot --headless --path . -s res://tests/test_pack_part2.gd -- --fresh

const TIMEOUT_S := 120.0
const BoardScript = preload("res://scripts/board.gd")
var GameScript: GDScript   # loaded at run time (autoload names are not known to a preloaded game script here)

var passes := 0
var fails := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	var killer := create_timer(TIMEOUT_S, true, false, true)
	killer.timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _new_game(data := {}):
	var g = GameScript.new("ra", false, data, "")
	root.add_child(g)
	await _frames(3)
	g.probe_lock = false
	return g


func _motion(pos: Vector2) -> InputEventMouseMotion:
	var e := InputEventMouseMotion.new()
	e.position = pos
	return e


func _press(pos: Vector2, down: bool) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = down
	e.position = pos
	return e


func _run() -> void:
	await process_frame
	GameScript = load("res://scripts/game_3d.gd")
	var save: Node = root.get_node("Save")
	var st: Node = root.get_node("Settings")
	check(save.run_path == "user://test_run.json", "fresh mode: test save files only")

	# 11. lotus from phase III (free run)
	var g = await _new_game()
	g.demo_reset(11, 4)
	g.phase = 1
	g.board.types = 5
	g.score = GameScript.PHASE_POINTS[2] + 10
	g._check_phase()
	check(g.phase >= 3, "11: score past phase III raises the phase (%d)" % g.phase)
	check(g.board.types == 6, "11: free run at phase III uses 6 symbols (lotus)")
	g.queue_free()
	await _frames(2)

	# 12. Line Cut level 3: the same clear scores 1.35x
	var pts := []
	for mult in [1.0, 1.35]:
		g = await _new_game()
		g.demo_reset(11, 6)
		g.score = 0
		g._active_power_score_mult = mult
		var cells := []
		for r in [10, 11]:
			for c in Board.COLS:
				cells.append(Vector2i(c, r))
		g.board.destroy_cells(cells, "line_cut", false)
		g._active_power_score_mult = 1.0
		pts.append(int(g.score))
		g.queue_free()
		await _frames(2)
	check(pts[0] > 0 and absf(float(pts[1]) - float(pts[0]) * 1.35) <= 1.5,   # scores are whole points
		"12: Line Cut lv3 bonus scores %d vs %d (x%.2f)" % [pts[1], pts[0], float(pts[1]) / maxf(1.0, float(pts[0]))])

	# 13. colour-blind lookup
	g = await _new_game()
	st.set_value("colorblind", false)
	check(g._sym_color(0) == GameScript.SYM_COLORS[0], "13: normal palette when the setting is off")
	st.set_value("colorblind", true)
	check(g._sym_color(0) == GameScript.SYM_COLORS_CB[0], "13: colour-blind palette when the setting is on")
	check(g._sym_color(99) == GameScript.SYM_COLORS_CB[5], "13: out-of-range symbol clamps")
	st.set_value("colorblind", false)

	# 14. achievements in play: one carving at a time, the others wait their turn
	var ach: Node = root.get_node("Achievements")
	g._on_achievement(ach.defs[0])
	g._on_achievement(ach.defs[1])
	g._on_achievement(ach.defs[2])
	check(g.wall_carving.plate != null and g.wall_carving.queue.size() == 2, "14: one carving on the pillar, two queued")
	var left := 30.0                  # its seconds are measured in test_wall_carving.gd; a busy computer takes longer
	while g.wall_carving.queue.size() > 1 and left > 0.0:
		await process_frame
		left -= root.get_process_delta_time()
	check(g.wall_carving.queue.size() == 1, "14: the next one is carved once the stone closes")
	g.queue_free()
	await _frames(2)

	# 16. tile_gold and relic_offers_pending survive the save
	g = await _new_game()
	g.demo_reset(11, 5)
	g.board.running = true
	g.tile_gold = 37
	g.relic_offers_pending = 2
	g._save_run()
	var data: Dictionary = save.load_run()
	g.queue_free()
	await _frames(2)
	check(not data.is_empty(), "16: run saved")
	var g2 = GameScript.new("ra", false, data, "")
	root.add_child(g2)
	await _frames(3)
	check(int(g2.tile_gold) == 37, "16: tile_gold restored (%d)" % int(g2.tile_gold))
	check(int(g2.relic_offers_pending) == 2, "16: relic_offers_pending restored (%d)" % int(g2.relic_offers_pending))
	g2.skip_intro()
	await _frames(2)
	check(int(g2.relic_offers_pending) == 0 and g2.rewards.items.size() == 2, "16: the two pending offers come back as rewards")
	g2.queue_free()
	await _frames(2)

	# 19. tap buffer: pressing a stone that is still falling grabs it when it lands (within 120 ms)
	var b = BoardScript.new()
	root.add_child(b)
	b.setup(3, 4)
	b.running = true
	b.rise_pause = 1e9
	var col := 0
	var top_r := -1
	for r in Board.ROWS:
		if b.grid[r][col] != null:
			top_r = r
			break
	# hang a stone two rows above the stack and let it fall
	var stone = b.grid[top_r][col]
	b.grid[top_r - 2][col] = stone
	b.grid[top_r][col] = null
	# the player taps the cell where the stone is landing while it is still in its falling state
	var target := Vector2(col * Board.CELL + 40.0, top_r * Board.CELL + 40.0 - b.rise_offset)
	var pressed_during_fall := false
	for i in 300:
		b._process(1.0 / 60.0)
		if not pressed_during_fall and b.grid[top_r][col] == stone and stone.s == Board.S.FALL:
			b.press(target)
			pressed_during_fall = true
			check(not b.drag_active and b._buf_active, "19: press on a falling stone is buffered")
			continue
		if pressed_during_fall:
			break
	check(pressed_during_fall, "19: test reached a falling stone")
	check(b.drag_active, "19: the buffered press grabs the stone once it lands")
	b.queue_free()

	# 19. Sun Beam: sideways drags never fire; a downward pull does
	g = await _new_game()
	g.demo_reset(11, 5)
	g.board.running = true
	g.spells.spells["sun_beam"].charge = 100.0
	g._begin_spell_aim("sun_beam")
	check(g.spells.aiming_spell == "sun_beam", "19: Sun Beam aiming")
	var x0: float = GameScript.BOARD_POS.x + 40.0
	var y0: float = GameScript.BOARD_POS.y + 300.0
	g._on_aim_input(_press(Vector2(x0, y0), true))
	g._on_aim_input(_motion(Vector2(x0 + 170.0, y0 + 60.0)))   # diagonal, mostly sideways
	check(g.spells.aiming_spell == "sun_beam", "19: diagonal sideways drag does not fire")
	g._on_aim_input(_motion(Vector2(x0 + 175.0, y0 + 140.0)))  # straight down from the re-aimed column
	check(g.spells.aiming_spell != "sun_beam", "19: vertical pull fires the beam")
	g.queue_free()
	await _frames(2)

	# 19. sfx: with every voice busy a new sound still gets one, and the next sound takes another
	g = await _new_game()
	for p in g.sfx_players:
		(p as AudioStreamPlayer).stream = g.sfx["phase"]
		(p as AudioStreamPlayer).play()
	var first: AudioStreamPlayer = g._sfx("swap")
	var second: AudioStreamPlayer = g._sfx("swap")
	check(first != null and second != null and first != second, "19: a busy pool gives each new sound its own voice")
	g.queue_free()
	await _frames(2)

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
