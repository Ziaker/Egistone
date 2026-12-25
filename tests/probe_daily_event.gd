extends SceneTree
## Films and stills of the daily event (GDD §8.2). Needs a GPU.
##   --mode stills  every state of the event screen, the pause and the results: OUT/<name>.png
##   --mode film    title -> screen of the event -> run with its rules in the pause -> the first star (with Movie Maker)
##   --mode start   the run of a day with three rules, from the first frame: the rules said over the 3-2-1, then the pause
##   --mode boss    title -> boss day -> the fight -> its results
## [--out DIR] [--lang en] [--only name,name]
## A film is made by the queue: python gd.py movie diario res://tests/probe_daily_event.gd out/diario/x.mp4 --frames 700 -- --mode film

const NOON := 12 * 3600

var a := {"mode": "stills", "out": "res://captures/diario", "lang": "pt_BR", "only": "", "text": "0"}
var E
var Book
var save
var settings
var main


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	for i in args.size() - 1:
		if args[i].begins_with("--") and a.has(args[i].substr(2)):
			a[args[i].substr(2)] = args[i + 1]
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("%s/%s.png" % [a.out, name])


func _at(y: int, m: int, d: int, h := 0, mi := 0) -> int:
	return int(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": d, "hour": h, "minute": mi, "second": 0}))


## First day from 20 Dec 2026 on with this many rules, a boss or not, and this god.
func _day(mods: int, boss: bool, god := "") -> int:
	var d := int(_at(2026, 12, 20) / 86400)
	while E.mods_of(d).size() != mods or E.is_boss_day(d) != boss or (god != "" and E._event(d).god != god):
		d += 1
	return d


func _go(day: int, hours_left := 5.33) -> void:
	E.forced_now = (day + 1) * 86400 + NOON - int(hours_left * 3600)


func _size(w: int, h: int) -> void:
	DisplayServer.window_set_flag(DisplayServer.WINDOW_FLAG_BORDERLESS, true)
	await process_frame
	DisplayServer.window_set_size(Vector2i(w, h))
	DisplayServer.window_set_position(Vector2i.ZERO)
	for i in 3:
		await process_frame


func _run() -> void:
	await process_frame
	E = load("res://scripts/modes/daily_event.gd")
	Book = load("res://scripts/modes/daily_book.gd")
	save = root.get_node("Save")
	settings = root.get_node("Settings")
	settings.values["reduce_motion"] = "off"
	root.get_node("Locale").apply(a.lang)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(a.out))
	seed(7)
	match a.mode:
		"film":
			await _film()
		"start":
			await _film_start()
		"boss":
			await _film_boss()
		_:
			await _stills()
	quit()


# ---------------- stills ----------------

var menu


func _screen(name: String, day: int, book: Dictionary, run := {}, h := 1280, lang := "pt_BR", text := 0) -> void:
	if a.only != "" and not (name in String(a.only).split(",")):
		return
	await _size(720, h)
	settings.values["text_size"] = text
	root.get_node("Locale").apply(lang)
	_go(day)
	var id: int = E.current().id
	save.reset_progress()
	save.coins = 2480
	save.daily_last_day = save._previous_day(id)
	save.daily_streak = 4
	save.daily_events = {str(id): book}
	if not run.is_empty():
		run.merge({"daily": true, "god": E.current().god, "event": {"id": id}, "saved_at": 1.0})
		save.save_run(run)
	menu = load("res://scripts/menu.gd").new()
	menu.stack = ["event"]
	root.add_child(menu)
	await _wait(1.4)
	await _shot(name)
	menu.free()


func _stills() -> void:
	await _screen("01_normal_1_regra", _day(1, false, "ra"), {})
	await _screen("02_normal_3_regras", _day(3, false), {"used": 1, "best": 23450, "stars": 1})
	await _screen("03_dia_de_chefe", _day(2, true), {"used": 1, "best": 6000, "time": 281.0, "stars": 1})
	await _screen("04_sem_tentativas", _day(2, false, "anubis"), {"used": 3, "best": 61200, "stars": 2})
	await _screen("05_partida_guardada", _day(2, false, "ra"), {"used": 1, "best": 0}, {"score": 23450, "phase": 5})
	await _screen("06_20x9_normal", _day(1, false, "anubis"), {"used": 1, "best": 123450, "stars": 3}, {}, 1600)
	await _screen("07_20x9_3_regras", _day(3, false), {}, {}, 1600)
	await _screen("08_english", _day(3, false), {}, {}, 1280, "en")
	await _screen("09_extra_grande", _day(3, false), {}, {}, 1280, "pt_BR", 2)
	await _screen("10_20x9_chefe_english", _day(1, true), {}, {}, 1600, "en")
	await _screen("11_chefe_3_regras", _day(3, true), {"used": 2})


# ---------------- films ----------------

func _tap(b: Control) -> void:
	var at := b.get_global_transform_with_canvas() * (b.size * 0.5)
	for down in [true, false]:
		var e := InputEventMouseButton.new()
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = down
		e.position = at
		e.global_position = at
		root.push_input(e, true)
		await _wait(0.12)


func _find(text: String) -> Button:
	for b in root.find_children("*", "Button", true, false):
		if b.is_visible_in_tree() and b.text.to_lower().begins_with(text.to_lower()):
			return b
	return null


func _title(day: int) -> void:
	_go(day)
	save.reset_progress()
	save.coins = 2480
	save.daily_last_day = save._previous_day(E.current().id)
	save.daily_streak = 4
	save.tutorial_done = true
	save.save_data()
	main = load("res://scripts/main.gd").new()
	main.set_script(load("res://scripts/main.gd"))
	root.add_child(main)
	while main.current == null:
		await process_frame
	for i in 600:                              # the opening of the app is not the subject
		var skip := _find(root.tr("LOAD_SKIP"))
		if skip != null:
			await _tap(skip)
		if not main.transition_host.is_busy():
			break
		await process_frame
	await _wait(1.6)
	await _tap(_find(root.tr("MENU_DAILY")))
	await _wait(3.0)
	await _tap(_find(root.tr("EVENT_PLAY")))


func _game():
	while main.current == null or main.current.get("board") == null:
		await process_frame
	return main.current


## A bot with real drags, for `secs`.
func _bot(g, secs: float, gap := 0.9) -> void:
	var t := 0.0
	while t < secs and not g.game_over:
		var pair: Array = g.board.find_player_move() if not g.board.any_clearing() else []
		if not pair.is_empty():
			var from: Vector2 = g.board.cell_center(pair[0])
			var to: Vector2 = g.board.cell_center(pair[1])
			g.board.press(from)
			for k in 6:
				g.board.drag(from.lerp(to, (k + 1) / 6.0))
				await process_frame
			g.board.release()
		elif not g.board.any_clearing():
			g.board.raise_now()                # nothing to match: another row, like a player
		await _wait(gap)
		t += gap + 0.2


## Waits for the entrance and the 3-2-1 (`--countdown` keeps it in a film).
func _playing(g) -> void:
	while g.intro_active or g.counting or not g.board.running:
		await process_frame


func _film() -> void:
	await _title(_day(2, false, "ra"))
	var g = await _game()
	await _playing(g)
	await _bot(g, 3.0)
	g._toggle_pause()
	g.pause_layer.finish()
	await _wait(2.4)
	g._toggle_pause()
	await _playing(g)
	g.phase = 3
	g.score = root.get_node("Data").phase_start_points(4) - 20
	g.board.types = 6
	g._apply_rise()
	await _bot(g, 6.0)


## The start with three rules, and nothing else: `--text 2` for extra large letters.
func _film_start() -> void:
	_go(_day(3, false, "ra"))
	save.reset_progress()
	settings.values["text_size"] = int(a.text)
	var g = load("res://scripts/game_3d.gd").new(E.current().god, true)
	root.add_child(g)
	await _playing(g)
	await _wait(1.0)
	g._toggle_pause()
	g.pause_layer.finish()
	await _wait(2.4)


func _film_boss() -> void:
	await _title(_day(2, true))
	var g = await _game()
	await _playing(g)
	await _bot(g, 9.5)
	g.score = int(g.stage.goal.target) - 40
	g.run_time = 236.0
	await _bot(g, 2.0)
	await _wait(12.0)
