extends SceneTree
## Tall phones and the camera cutout (scripts/ui/screen_fit.gd, game_3d.gd _compute_layout, menu.gd _measure), plus the
## "you have a run in progress" question (menu.gd _ask_suspended). Headless:
## godot --headless --path . -s res://tests/test_tall_screen.gd -- --fresh

var passes := 0
var fails := 0
var Fit = load("res://scripts/ui/screen_fit.gd")
var save: Node


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(100.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_tall_screen")
		quit(2))
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _screen(h: int, top := 0.0, bottom := 0.0) -> void:
	Fit.forced = Vector2(top, bottom)
	root.size = Vector2i(720, h)
	await process_frame
	await process_frame


func _tap(at: Vector2) -> void:
	for down in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		root.push_input(ev, true)
		await process_frame


func _center(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size * 0.5)


## World point -> screen pixel from the camera's own frustum (Camera3D.unproject_position is wrong for a
## width-locked frustum, also on 16:9).
func _px(cam: Camera3D, p: Vector3) -> Vector2:
	var vis := root.get_visible_rect().size
	var q := cam.global_transform.affine_inverse() * p
	var k := cam.near / -q.z
	var ppu := vis.x / cam.size
	return vis * 0.5 + Vector2(q.x * k - cam.frustum_offset.x, cam.frustum_offset.y - q.y * k) * ppu


func _buttons(n: Node) -> Array:
	return n.find_children("*", "BaseButton", true, false).filter(func(b): return b.is_visible_in_tree())


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	root.get_node("Locale").apply("en")
	_test_insets()
	await _test_game()
	await _test_fight()
	await _test_menu()
	await _test_question()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_insets() -> void:
	Fit.forced = Vector2(60, 40)
	check(Fit.insets(Vector2(720, 1280)) == Vector2.ZERO, "a 16:9 screen gives nothing away")
	check(Fit.insets(Vector2(720, 1600)) == Vector2(60, 40), "20:9 keeps the cutout and the gesture bar free")
	check(Fit.insets(Vector2(720, 1310)) == Vector2(30, 0), "insets never eat into the 1280 layout")
	Fit.forced = Vector2(-1, -1)
	check(Fit.insets(Vector2(720, 1600)) == Vector2.ZERO, "on a computer the task bar is not an inset")


func _test_game() -> void:
	await _screen(1600, 60.0, 40.0)
	var g = load("res://scripts/game_3d.gd").new("ra")
	root.add_child(g)
	await process_frame
	var bt: Transform2D = g.intro_blocker.get_global_transform_with_canvas()
	check((bt * Vector2.ZERO).y <= 0.0 and (bt * g.intro_blocker.size).y >= 1600.0, "a tap anywhere skips the entrance")
	g.skip_intro()
	await _wait(0.3)
	check(root.get_visible_rect().size == Vector2(720, 1600), "the test screen is 720x1600 (%s)" % root.get_visible_rect().size)
	check(is_equal_approx(g.layout_y, 190.0), "option B: 60 px of cutout + half of the other 260 (%.0f)" % g.layout_y)
	for n in ["hudb_score_slot", "hudb_phase", "hudb_portrait_slot", "coin_card", "hudb_pause"]:
		var c: Control = g.get(n)
		check((c.get_global_transform_with_canvas() * Vector2.ZERO).y >= 60.0, "%s is below the cutout" % n)
	check(is_equal_approx(_center(g.left_pillar).y - 220.0 - g.left_pillar.size.y * 0.5, 190.0), "the spell cards move with the board")

	# the piece of wall stacked on top of the pillars belongs to the rock ones
	var st := root.get_node("Settings")
	var style = st.get_value("pillar_style")
	var walls := func() -> Array: return g.world.find_children("*", "MeshInstance3D", true, false).filter(func(m) -> bool:
		return m.visible and m.mesh != null and m.material_override is ShaderMaterial and m.material_override.shader == g.ROCK_SHADER)
	var rock_n: int = walls.call().size()
	var save: Node = root.get_node("Save")
	var had_papiro: bool = "papiro" in save.unlocked_pillars
	if not had_papiro:
		save.unlocked_pillars.append("papiro")
	st.set_value("pillar_style", "papiro")
	g._build_pillars()
	check(rock_n > 0 and walls.call().is_empty(), "another pillar: no piece of the rock wall stays over it (%d, %d)" % [rock_n, walls.call().size()])
	st.set_value("pillar_style", style)
	if not had_papiro:
		save.unlocked_pillars.erase("papiro")
	g._build_pillars()
	check(walls.call().size() == rock_n, "and the rock wall comes back whole")

	# a real touch lands on the block that is drawn under the finger
	g.board.running = true
	var from := Vector2i(-1, -1)
	for r in range(g.board.ROWS - 1, 0, -1):
		for c in g.board.COLS - 1:
			if from.x < 0 and not g.board.grid[r][c].is_empty() and not g.board.grid[r][c + 1].is_empty():
				from = Vector2i(c, r)
	check(from.x >= 0, "there is a pair of blocks to swap")
	var at: Vector2 = Vector2(120, 210 + 190) + Vector2(from.x * 80 + 40, from.y * 80 + 40 - g.board.rise_offset)
	check(g.board.pos_to_cell(at - g.board.get_global_transform_with_canvas().origin) == from, "a touch on the shifted board hits the drawn cell %s" % from)

	# coins leave from the block and land on the counter, both in screen space (the flight plane is nearer than the
	# board, which has always cost about 12 px, on 16:9 too)
	var world_from: Vector3 = g._coin_fx_world(at)
	var cam_px: Vector2 = _px(g.cam, world_from)
	check(cam_px.distance_to(at) < 14.0, "coin effects start on the block (%.1f px off)" % cam_px.distance_to(at))
	cam_px = _px(g.cam, g._coin_target_world())
	check(cam_px.distance_to(g._coin_target()) < 14.0, "coins land on the counter")

	# the sand reaches the bottom edge and the painting covers the sky
	var low := 0.0
	for mi in g.sand_front_node.find_children("*", "MeshInstance3D", true, false):
		var box: AABB = mi.get_aabb()
		low = maxf(low, _px(g.cam, mi.global_transform * Vector3(box.get_center().x, box.position.y, box.end.z)).y)
	check(low >= 1600.0, "the sand goes past the bottom edge (%.0f)" % low)

	g._toggle_pause()
	g.pause_layer.finish()
	check(g.pause_layer != null and is_equal_approx((g.pause_layer.get_global_transform_with_canvas() * Vector2(0, 640)).y, 800.0), "the pause screen is centred")
	var veil: ColorRect = null
	for ch in g.pause_layer.get_children():
		if ch is ColorRect:
			veil = ch
			break
	if veil != null:
		var t := veil.get_global_transform_with_canvas()
		check((t * Vector2.ZERO).y <= 0.0 and (t * veil.size).y >= 1600.0, "its veil covers the whole screen")
	else:
		check(false, "the pause screen has a veil")

	for page in ["powers", "settings"]:
		g.pause_layer.open_page(page)
		g.pause_layer.finish()
		var pv: ColorRect = null
		for ch in g.pause_layer.get_children():
			if ch is ColorRect:
				pv = ch
				break
		var pt := pv.get_global_transform_with_canvas()
		check(pv == veil and (pt * Vector2.ZERO).y <= 0.0 and (pt * pv.size).y >= 1600.0, "%s: its veil covers the whole screen too" % page)
		g.pause_layer.close_page()
		g.pause_layer.finish()
	check((g.ankh_dim_mat.get_shader_parameter("block_rect") as Vector4).y == 397.0 and g.ankh_dim_mat.get_shader_parameter("screen") == Vector2(720, 1600),
		"the Ankh veil keeps its clear window on the blocks")

	g._clear_ach_toasts()
	# Let the long frame after the heavy work pass before the chisel starts.
	for i in 3:
		await process_frame
	for d in root.get_node("Achievements").defs.slice(0, 2):
		g._on_achievement(d)
	await _wait(0.8)      # past the chisel blows, which shake the plate
	var plate_y := func() -> int: return roundi((g.wall_carving.plate.get_global_transform_with_canvas() * Vector2.ZERO).y - g.layout_y)
	check(plate_y.call() == 200 and g.layout_y > 0.0, "the achievement stays on its place of the pillar (%d)" % plate_y.call())
	await _screen(1280)
	check(plate_y.call() == 200, "and follows a change of screen size (%d)" % plate_y.call())
	check(g.layout_y == 60.0 and g.safe_top == 0.0 and g.board.position == Vector2(120, 270) and g.hud.offset.y == 60.0,
		"back on 16:9 the board leaves room for the portraits")
	check((g.hudb_score_slot.get_global_transform_with_canvas() * Vector2.ZERO).y < 60.0, "and the cards stay at the top")
	await _screen(1340, 60.0, 0.0)
	check(g.safe_top > 50.0 and is_equal_approx(g.layout_y, g.safe_top + 60.0), "a slightly taller screen with a cutout keeps the same room (%.0f)" % g.layout_y)
	await _screen(1280)
	check(is_equal_approx((g.pause_layer.get_global_transform_with_canvas() * Vector2(0, 640)).y, 640.0), "the open pause follows the new size")
	await _screen(1600, 60.0, 40.0)
	check(is_equal_approx(g.layout_y, 190.0) and is_equal_approx((g.pause_layer.get_global_transform_with_canvas() * Vector2(0, 640)).y, 800.0),
		"and tall again")
	g._toggle_pause()
	g.free()
	save.clear_all_runs()


## The boss fight on a tall screen: the portraits stay with the top cards and never touch the board, the banners keep their
## place, and the dark veil of a curse covers the screen up to its top edge.
func _test_fight() -> void:
	await _screen(1600, 60.0, 40.0)
	load("res://scripts/journey.gd").boss_trials = true
	var g = load("res://scripts/game_3d.gd").new("ra", false, {}, "ra_trial")
	g.probe_lock = true
	root.add_child(g)
	await _wait(0.1)
	g.skip_intro()
	var f = g.boss
	for i in 900:
		if f.enter_t >= f.ENTER:
			break
		await process_frame
	await _wait(0.6)
	var foot := 0.0
	for p in [g.hudb_portrait, f.slot]:
		foot = maxf(foot, (p.get_global_transform_with_canvas() * Vector2(76, 222)).y)
	check(foot < g.board.get_global_transform_with_canvas().origin.y, "fight: the portraits end above the board (%.0f)" % foot)
	f.cast("scorch")
	await process_frame
	await process_frame
	var t: Transform2D = f.veil.get_global_transform_with_canvas()
	check((t * Vector2.ZERO).y <= 0.0 and (t * f.veil.size).y >= 1600.0, "fight: the veil of a curse covers the whole screen")
	var at = (f.veil.material as ShaderMaterial).get_shader_parameter("at")   # null while nothing sets it
	check(at != null and (at * Vector2(720, 1600)).distance_to(f._portrait_px()) < 1.0, "fight: and it is centred on the boss")
	g.queue_free()
	await _wait(0.1)
	load("res://scripts/journey.gd").boss_trials = false


func _test_menu() -> void:
	await _screen(1600, 60.0, 40.0)
	var m = load("res://scripts/menu.gd").new()
	root.add_child(m)
	await _wait(1.0)
	check(is_equal_approx(m.H, 1500.0), "the menu uses 1600 - 60 - 40 (%.0f)" % m.H)
	for name in ["title", "gods", "journey", "altar", "settings", "achievements"]:
		if name != "title":
			m.open(name)
			await _wait(0.9)
		var bad := []
		for b in _buttons(m.screen):
			var t: Transform2D = b.get_global_transform_with_canvas()
			var scrolled := false
			var p: Node = b.get_parent()
			while p != null and p != m:
				scrolled = scrolled or p is ScrollContainer
				p = p.get_parent()
			if not scrolled and ((t * Vector2.ZERO).y < 60.0 or (t * b.size).y > 1561.0):
				bad.append("%s %s" % [b.name, t * Vector2.ZERO])
		check(bad.is_empty(), "%s: every fixed button clears the cutout and the gesture bar %s" % [name, bad])
		if name != "title":
			m.back()
			await _wait(0.7)
	await _screen(1280)
	await _wait(0.2)
	check(m.H == 1280.0 and m.safe_top == 0.0, "the menu follows a change of screen size")
	m.free()


func _test_question() -> void:
	await _screen(1600, 60.0, 40.0)
	var m = load("res://scripts/menu.gd").new()
	root.add_child(m)
	await _wait(0.4)
	var got := {"play": 0, "cont": 0, "stage": 0, "data": {}}
	m.play_pressed.connect(func(_g, _d): got.play += 1)
	m.continue_pressed.connect(func(d): got.cont += 1; got.data = d)
	m.stage_pressed.connect(func(_s, _g): got.stage += 1)
	var start := func(): m.play_pressed.emit("ra", false)

	m._ask_suspended(false, start)
	check(got.play == 1 and not m.has_node("RunBox"), "with nothing saved a new run starts at once")
	save.save_run({"god": "anubis", "score": 1234, "phase": 12, "saved_at": 5.0})
	m._ask_suspended(true, func(): m.stage_pressed.emit("x", "ra"))
	check(got.stage == 1 and not m.has_node("RunBox"), "a saved run does not question a Journey stage")
	m._ask_suspended(false, start)
	await _wait(0.8)
	check(got.play == 1 and m.has_node("RunBox"), "with a run saved the question opens and nothing starts")
	var text := " ".join(m.get_node("RunBox").find_children("*", "Label", true, false).map(func(l): return l.text))
	check("XII" in text and "1,234" in text, "it shows the phase (also past X) and the points")
	var bs := _buttons(m.get_node("RunBox"))
	check(bs.size() == 2, "it has two answers")
	await _tap(Vector2(360, 90))
	await process_frame
	check(not m.has_node("RunBox") and got.play == 1 and got.cont == 0 and save.has_run(), "a tap outside closes it and changes nothing")

	m._ask_suspended(false, start)
	await _wait(0.8)
	m._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await process_frame
	check(not m.has_node("RunBox") and not m.has_node("QuitBox"), "the back button closes only the question")

	m._ask_suspended(false, start)
	await _wait(0.8)
	await _tap(_center(_buttons(m.get_node("RunBox"))[0]))
	await _wait(0.4)
	check(got.cont == 1 and int(got.data.get("score", 0)) == 1234 and got.play == 1, "the first answer resumes the saved run")
	if m.has_node("RunBox"):
		m.get_node("RunBox").free()
	m._ask_suspended(false, start)
	await _wait(0.8)
	await _tap(_center(_buttons(m.get_node("RunBox"))[1]))
	await _wait(0.4)
	check(got.play == 2 and not m.has_node("RunBox"), "the second answer starts the new run")

	var sid := String(load("res://scripts/journey.gd").region_stages("ra")[0].id) if load("res://scripts/journey.gd").region_stages("ra").size() > 0 else ""
	save.save_run({"god": "ra", "score": 50, "phase": 1, "stage": sid, "saved_at": 9.0})
	m._ask_suspended(true, func(): m.stage_pressed.emit("x", "ra"))
	await _wait(0.5)
	check(sid != "" and got.stage == 1 and m.has_node("RunBox"), "a saved Journey stage is asked about when another stage starts (%s)" % sid)
	m.free()
	save.clear_all_runs()
	Fit.forced = Vector2(-1, -1)
