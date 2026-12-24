extends SceneTree
## Plays the whole first lesson (scripts/modes/tutorial.gd) with a finger: real presses, drags and lifts that go through the
## viewport, from the first Play of a new player to the poster and the run that follows. Fails (exit code 1) when a step
## does not end. It also makes one wrong move, to show the same board coming back.
##   python gd.py movie <stream> res://tests/probe_tutorial.gd out/x.mp4 --frames 2400 -- [--god anubis] [--lang en]
##       [--text 2] [--reduce] [--shots DIR] [--no-wrong]

const Fit = preload("res://scripts/ui/screen_fit.gd")
const SpellCtl = preload("res://scripts/spells/spell_controller.gd")
const NAMES := ["1_trio", "2_chain", "3_pilar", "4_sequencia", "5_magia", "6_mumia"]

var god := "ra"
var lang := "pt_BR"
var text := 0
var reduce := false
var wrong := true
var shots := ""
var main
var g
var tut
var fails := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		var v: String = a[i + 1] if i + 1 < a.size() else ""
		match a[i]:
			"--god": god = v
			"--lang": lang = v
			"--text": text = int(v)
			"--shots": shots = v
			"--reduce": reduce = true
			"--no-wrong": wrong = false
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _event(ev: InputEventMouse, at: Vector2, down: bool) -> void:
	ev.position = root.get_final_transform() * at
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(ev)


func _press(at: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	_event(ev, at, down)
	await process_frame


## The finger goes along `path` in `dur` seconds and lifts.
func _finger(path: Array, dur: float) -> void:
	await _press(path[0], true)
	var total := 0.0
	for i in range(1, path.size()):
		total += (path[i] as Vector2).distance_to(path[i - 1])
	var steps := maxi(4, int(dur * 30.0))
	for k in steps:
		var d := total * float(k + 1) / steps
		var at: Vector2 = path[-1]
		for i in range(1, path.size()):
			var l: float = (path[i] as Vector2).distance_to(path[i - 1])
			if d <= l:
				at = (path[i - 1] as Vector2).lerp(path[i], d / maxf(l, 0.001))
				break
			d -= l
		var ev := InputEventMouseMotion.new()
		ev.relative = Vector2(3, 3)
		_event(ev, at, true)
		await process_frame
	await _press(path[-1], false)


func _tap(at: Vector2) -> void:
	await _press(at, true)
	await _wait(0.06)
	await _press(at, false)


func _cell(p: Vector2i) -> Vector2:
	return g.board.get_global_transform_with_canvas() * g.board.cell_center(p)


func _hud(p: Vector2) -> Vector2:
	return g.aim_overlay.get_global_transform_with_canvas() * p


func _shot(name: String) -> void:
	if shots == "" or DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(shots.path_join(name + ".jpg"), 0.92)


func _until(cond: Callable, limit: float, label: String) -> bool:
	var t0 := Engine.get_process_frames()
	var left := limit
	while not cond.call():
		await process_frame
		left -= root.get_process_delta_time() / maxf(0.05, Engine.time_scale)
		if left <= 0.0:
			fails += 1
			print("FAIL ", label, " (", Engine.get_process_frames() - t0, " frames)")
			return false
	return true


func _offered(step: int) -> bool:
	return tut.step == step and tut.playing and tut.settled()


func _run() -> void:
	create_timer(200.0, true, false, true).timeout.connect(func():
		print("RESULT TIMEOUT in step ", tut.step if is_instance_valid(tut) else -1)
		quit(2))
	await process_frame
	if DisplayServer.get_name() == "headless":
		root.size = Vector2i(720, 1280)
	else:                              # the desktop shortens a window with a frame
		var want := Vector2i(720, 1600 if "--tall" in OS.get_cmdline_user_args() else 1280)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		DisplayServer.window_set_size(want)
		root.size = want
		await process_frame
	var save: Node = root.get_node("Save")
	var settings: Node = root.get_node("Settings")
	settings.set_value("language", lang)
	root.get_node("Locale").apply(lang)
	settings.set_value("text_size", text)
	settings.set_value("reduce_motion", "on" if reduce else "off")
	save.selected_god = god
	if root.size.y > 1500:
		Fit.forced = Vector2(48, 24)
	main = load("res://scripts/main.gd").new()
	root.add_child(main)
	await _until(func(): return main.current != null and "stack" in main.current and main.fade.mouse_filter == Control.MOUSE_FILTER_IGNORE, 40.0, "the title opens")
	await _wait(1.2)
	print("BEAT title ", Engine.get_frames_drawn())
	var before: String = JSON.stringify(save.to_dict())
	var play_b: Button = null
	for b in main.current.screen.find_children("*", "Button", true, false):
		if StoneUi.sentence(tr("MENU_ENDLESS")) in (b as Button).text:
			play_b = b
	if play_b != null:
		await _tap(play_b.get_global_transform_with_canvas() * (play_b.size * 0.5))
	else:
		print("NOTE no Endless button found: ", main.current.screen.find_children("*", "Button", true, false).map(func(b): return b.text))
		main.start_game(god)
	if not await _until(func(): return main.current != null and main.current.get("tutorial") != null and is_instance_valid(main.current.tutorial) and main.current.tutorial.game != null, 20.0, "the first Play opens the lesson"):
		quit(1)
		return
	g = main.current
	tut = g.tutorial
	for step in 6:
		if not await _until(func(): return _offered(step), 25.0, "step %d is offered" % step):
			break
		await _wait(1.5 if step != tut.MUMMY else 1.9)
		await _shot(NAMES[step])
		if step == tut.CHAIN and wrong:
			await _wrong_move()
		await _teach(step)
		if not await _until(func(): return tut.step > step or not tut.playing, 14.0, "step %d ends" % step):
			break
		await _wait(0.45)
		await _shot(NAMES[step] + "_feito")
	await _until(func(): return tut.over and tut.poster != null, 12.0, "the poster opens")
	await _wait(2.2)
	await _shot("7_pronto")
	var done: String = JSON.stringify(save.to_dict())
	print("RESULT ", "ok   " if done == before.replace("\"tutorial_done\":false", "\"tutorial_done\":true") else "FAIL ", "only tutorial_done changed in the profile")
	var play: Button = null
	for b in g.results.find_children("*", "Button", true, false):
		if tr("LESSON_PLAY") in (b as Button).text or b.get_meta("text", "") == tr("LESSON_PLAY"):
			play = b
	if play == null:
		for b in g.results.find_children("*", "Button", true, false):
			play = b
			break
	await _tap(play.get_global_transform_with_canvas() * (play.size * 0.5))
	await _until(func(): return main.current != g and main.current.get("tutorial") == null and main.current.get("board") != null, 12.0, "Play opens the real run")
	await _wait(1.6)
	print("RESULT probe ", "ok" if fails == 0 else "%d failures" % fails, " frame=", Engine.get_frames_drawn())
	for f in [save.path, save.run_path]:
		if FileAccess.file_exists(f):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(f))
	quit(1 if fails > 0 else 0)


## A stone that is not the lit one goes to the side: nothing breaks, and the board comes back.
func _wrong_move() -> void:
	var lit: Array = tut.lit_pair()
	var top: int = Board.ROWS - tut.layout.size()
	for r in range(top, Board.ROWS):
		for c in Board.COLS - 1:
			var a := Vector2i(c, r)
			var b := Vector2i(c + 1, r)
			if a in lit or b in lit or g.board.grid[r][c] == null or g.board.grid[r][c + 1] == null:
				continue
			if g.board.grid[r][c].t != g.board.grid[r][c + 1].t and not g.board._swap_would_match(a, b):
				await _finger([_cell(a), _cell(b)], 0.3)
				await _wait(0.5)
				await _until(func(): return tut.settled() and tut._as_laid(), 6.0, "the board comes back after a wrong move")
				await _wait(1.2)
				return


func _teach(step: int) -> void:
	match step:
		tut.MATCH, tut.CHAIN:
			var mv: Array = tut.lit_pair()
			await _finger([_cell(mv[0]), _cell(mv[1])], 0.35)
		tut.RAISE:
			for k in tut.RAISES:
				var foot: Vector2 = g.right_pillar.get_global_transform_with_canvas() * Vector2(g.RP_X, g.RP_BOT)
				await _finger([foot, foot - Vector2(0, 100)], 0.4)
				await _wait(0.8)
		tut.SEQUENCE:
			var mv: Array = tut.lit_pair()
			await _finger([_cell(mv[0]), _cell(mv[1])], 0.35)
			await _until(func(): return tut.lit_pair().size() == 2, 6.0, "the second trio is lit")
			await _wait(0.7)
			await _shot("4_sequencia_b")
			mv = tut.lit_pair()
			if mv.size() == 2:
				await _finger([_cell(mv[0]), _cell(mv[1])], 0.35)
		tut.SPELL:
			await _until(func(): return float(g.spells.spells[tut.spell_id()].charge) >= 100.0, 5.0, "the card fills up")
			await _wait(1.2)
			await _shot("5_magia_cheia")
			var i: int = g.spells.order.find(tut.spell_id())
			await _tap(g.left_pillar.get_global_transform_with_canvas() * Vector2(g.SPELL_X, g.SPELL_Y0 + g.SPELL_DY * i))
			await _until(func(): return g.spells.aiming_spell != "", 3.0, "the card opens the aim")
			await _wait(1.5)
			await _shot("5_magia_mira")
			var path := []
			if tut.spell_id() == "sun_beam":
				for p in [Vector2(2.5, 0.55), Vector2(tut.SUN_COL + 0.5, 0.55), Vector2(tut.SUN_COL + 0.5, 3.6)]:
					path.append(_hud(g.BOARD_POS + p * Board.CELL))
			else:
				var mid: Vector2 = g.BOARD_POS + Vector2(Board.COLS, Board.ROWS) * Board.CELL * 0.5
				for seg in SpellCtl.stencil_segments(tut.spell_id()):
					if path.is_empty():
						path.append(_hud(mid + seg[0]))
					path.append(_hud(mid + seg[1]))
			await _finger(path, 1.0)
		tut.MUMMY:
			for r in Board.ROWS:
				for c in Board.COLS:
					var b = g.board.grid[r][c]
					if b != null and b.sp == "mummy":
						for k in Board.MUMMY_HITS:
							await _tap(_cell(Vector2i(c, r)))
							await _wait(0.22)
						return
