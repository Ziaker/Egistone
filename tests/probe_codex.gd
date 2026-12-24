extends SceneTree
## Films the scribe's archive (GDD §9): title -> Achievements -> Codex (every group) -> Statistics -> back, with real taps, swipes
## and drags. gd.py movie codex res://tests/probe_codex.gd out/codex/name.mp4 --frames N -- [--part tour|full|empty] [--lang en]
## [--text 2] [--shots DIR]. `full` and `empty` only take stills, of a played profile and of a blank one.

const Fit = preload("res://scripts/ui/screen_fit.gd")
const CLEARED := {"sun": 1840, "pyramid": 1512, "scarab": 1730, "ankh": 1605, "eye": 1391, "lotus": 612}

var part := "tour"
var lang := "pt_BR"
var text := 0
var shots := ""
var menu
var save: Node


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size() - 1:
		match a[i]:
			"--part": part = a[i + 1]
			"--lang": lang = a[i + 1]
			"--text": text = int(a[i + 1])
			"--shots": shots = a[i + 1]
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _mouse(at: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = root.get_final_transform() * at      # the desktop may give a window smaller than the screen
	ev.global_position = ev.position
	Input.parse_input_event(ev)
	await process_frame


func _tap(path: String) -> void:
	var c: Control = menu.screen.get_node(path)
	var at := c.get_global_transform_with_canvas() * (c.size * 0.5) + Vector2(0, 14 if path.contains("Tab_") else 0)
	await _mouse(at, true)
	await _wait(0.08)
	await _mouse(at, false)
	await _wait(0.05)


func _swipe(from: Vector2, to: Vector2) -> void:
	await _mouse(from, true)
	for k in 8:
		var ev := InputEventMouseMotion.new()
		ev.button_mask = MOUSE_BUTTON_MASK_LEFT
		ev.position = root.get_final_transform() * from.lerp(to, (k + 1) / 8.0)
		ev.global_position = ev.position
		ev.relative = (to - from) / 8.0
		Input.parse_input_event(ev)
		await process_frame
	await _mouse(to, false)


func _scroll() -> ScrollContainer:
	return menu.screen.get_node("Archive/Page/Scroll")


func _glide(to: float, dur: float) -> void:
	var tw := create_tween()
	tw.tween_property(_scroll(), "scroll_vertical", int(to), dur).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tw.finished


func _shot(name: String) -> void:
	if shots == "":
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg(shots.path_join(name + ".jpg"), 0.9)


func _profile() -> void:
	var data: Node = root.get_node("Data")
	save.stats = {"runs": 47, "time_played": 41230, "score_total": 1284300, "score_best_endless_ra": 98450, "phase_best_ra": 10,
		"chain_best_ra": 9, "combo_best_ra": 11, "seq_best": 8, "matches": 6120, "spell_cast_line_cut": 88, "spell_cast_sun_beam": 61,
		"spell_cast_mummy_path": 45, "drawings_perfect": 23, "rocks_broken": 74, "scales_cracked": 39, "boss_wins": 3, "boss_wins_anubis": 3,
		"boss_seen_anubis": 1, "daily_played": 12, "gold_total": 31240, "gold_spent": 26500, "phase_best_anubis": 7}
	for k in CLEARED:
		save.stats["cleared_" + k] = CLEARED[k]
	for k in ["coin", "radiant", "light_burst", "walk", "burn", "mummy", "sand", "scale", "seal", "ink"]:
		save.stats["block_seen_" + k] = 1
	for i in 15:
		save.stats["relic_seen_" + String(data.RELICS[i].id)] = 1
	save.best = 98450
	save.best_daily = 42100
	save.best_level = 10
	save.best_chain = 9
	save.runs = 47
	save.coins = 4740
	save.total_score = 1284300
	save.journey = {"ra_1": 3, "ra_2": 2, "ra_3": 3, "ra_trial": 2, "anubis_1": 1}
	save.history = []
	var now := 1797973200      # 2026-12-22, early afternoon UTC
	var rows := [["endless", 12800, 4, 3, 310], ["endless", 98450, 10, 9, 1130], ["journey", 4210, 2, 2, 95], ["daily", 42100, 6, 5, 610],
		["endless", 8120, 3, 1, 188], ["journey", 6050, 3, 4, 143], ["endless", 37700, 6, 6, 640], ["endless", 21940, 5, 4, 455],
		["daily", 15230, 4, 3, 372], ["endless", 55310, 8, 7, 905]]
	for i in rows.size():
		save.history.append({"t": now - (9 - i) * 40000, "mode": rows[i][0], "god": "ra" if i % 3 != 1 else "anubis", "score": rows[i][1],
			"level": rows[i][2], "chain": rows[i][3], "dur": rows[i][4], "stars": 3 if i == 2 else 1})


func _run() -> void:
	await process_frame
	if DisplayServer.get_name() != "headless":      # the desktop shortens a window with a frame
		var want := Vector2i(720, 1600 if "--tall" in OS.get_cmdline_user_args() else 1280)
		DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
		DisplayServer.window_set_size(want)
		root.size = want
		await process_frame
	save = root.get_node("Save")
	var settings: Node = root.get_node("Settings")
	settings.set_value("language", lang)
	root.get_node("Locale").apply(lang)
	settings.set_value("text_size", text)
	if part != "empty":
		_profile()
		root.get_node("Achievements").check()
	if root.size.y > 1500:
		Fit.forced = Vector2(48, 24)
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await _wait(0.6)
	if part == "tour":
		await _tour()
	else:
		await _stills()
	print("RESULT probe done frame=", Engine.get_frames_drawn())
	quit(0)


func _tour() -> void:
	await _wait(1.0)
	menu.open("achievements")
	await _wait(2.4)
	await _tap("Archive/Tab_codex")
	await _wait(1.6)
	await _glide(700, 1.4)
	await _wait(0.8)
	for g in ["spells", "relics", "blocks", "enemies"]:
		await _tap("Archive/Page/Group_" + g)
		await _wait(1.3)
		if g != "enemies":
			await _glide(1150 if g != "blocks" else 2300, 1.6 if g != "blocks" else 2.6)
		await _wait(1.1)
	await _swipe(Vector2(560, 800), Vector2(180, 810))
	await _wait(2.2)
	await _glide(760, 1.4)
	await _wait(1.0)
	await _glide(1700, 1.6)
	await _wait(1.2)
	menu.back()
	await _wait(1.6)


func _stills() -> void:
	menu.open("achievements")
	await _wait(2.6)
	await _shot("conquistas")
	await _tap("Archive/Tab_codex")
	for g in ["gods", "spells", "relics", "blocks", "enemies"]:
		await _tap("Archive/Page/Group_" + g)
		await _wait(0.9)
		await _shot("codice_" + g)
		for k in {"blocks": 4, "relics": 2, "gods": 1}.get(g, 0):
			_scroll().scroll_vertical = 950 * (k + 1)
			await _wait(0.2)
			await _shot("codice_%s_%d" % [g, k + 2])
	await _tap("Archive/Tab_stats")
	await _wait(1.6)
	await _shot("estatisticas")
	for k in 2:
		_scroll().scroll_vertical = 900 * (k + 1)
		await _wait(0.2)
		await _shot("estatisticas_%d" % (k + 2))
