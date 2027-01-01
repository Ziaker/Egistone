extends Node
## Screen switching:
##   - App launch goes straight to the menu (no 8 s wait, no curiosity — creator, 2026-12-22).
##   - Menu -> board (`start_game`, `start_stage`, `continue_game`): real animated transition WITH curiosities,
##     8 s minimum loading, approved dune controls (∞, Outra →, Pular »), and silent shader warmup (once/session).
##   - Board -> menu: short real animated transition (no curiosity, no 8 s wait).

const MenuScript = preload("res://scripts/menu.gd")
const GameScript = preload("res://scripts/game_3d.gd")
const LessonScript = preload("res://scripts/modes/tutorial.gd")
const GuardScript = preload("res://scripts/ui/text_guard.gd")
const TransitionHostScript = preload("res://scripts/transitions/transition_host.gd")
const Cli = preload("res://scripts/util/cli.gd")
const DailyEvent = preload("res://scripts/modes/daily_event.gd")
const DailyBook = preload("res://scripts/modes/daily_book.gd")
const ScreenFit = preload("res://scripts/ui/screen_fit.gd")
const FADE_IN := 0.22

var current: Node
var fade: ColorRect
var transition_host: CanvasLayer
var _kept_aspect: Window.ContentScaleAspect


func _ready() -> void:
	_kept_aspect = get_window().content_scale_aspect
	fit_screen()
	get_window().size_changed.connect(fit_screen)
	GuardScript.install(get_tree())
	transition_host = TransitionHostScript.new()
	add_child(transition_host)
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	fade = ColorRect.new()
	fade.color = Color(0.03, 0.02, 0.01, 1.0)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(fade)
	fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if "--boss" in Cli.user_args():
		# prototype (GDD §8.4): opens Ra's Trial as the boss fight
		Journey.boss_trials = true
		start_stage("ra_trial", "ra")
		return
	show_menu()


## The whole 720 x 1280 screen on a window wider than 9:16 (a 4:3 tablet): smaller, centred, with a bar at each side;
## narrower windows keep keep_width (project.godot). Only writes what changed, so the size_changed it causes stops here.
func fit_screen() -> void:
	var w := get_window()
	var want := ScreenFit.aspect(Vector2(w.size))
	if w.content_scale_aspect != want:
		w.content_scale_aspect = want


func _exit_tree() -> void:
	var w := get_window()
	if w.size_changed.is_connected(fit_screen):
		w.size_changed.disconnect(fit_screen)
	w.content_scale_aspect = _kept_aspect


func _snapshot() -> Texture2D:
	if DisplayServer.get_name() == "headless":
		return null
	var vp := get_viewport()
	if vp == null or vp.get_texture() == null:
		return null
	var img := vp.get_texture().get_image()
	if img == null or img.is_empty():
		return null
	return ImageTexture.create_from_image(img)


func _current_god() -> String:
	if current != null and "god_id" in current:
		return String(current.god_id)
	if get_node_or_null("/root/Save") != null:
		return String(Save.selected_god)
	return "ra"


func _touch_pos() -> Vector2:
	var sz := get_viewport().get_visible_rect().size
	if sz.x < 10.0 or sz.y < 10.0:
		sz = Vector2(720.0, 1280.0)
	var mp := get_viewport().get_mouse_position()
	if mp.x >= 0.0 and mp.y >= 0.0 and mp.x <= sz.x and mp.y <= sz.y:
		return mp
	return Vector2(sz.x * 0.5, sz.y * 0.66)


func _replace_current(n: Node) -> void:
	if current != null:
		current.queue_free()
	current = n
	if n.get_parent() == null:      # a run is already there, put together behind the loading picture
		add_child(n)


## The first opening of a real player asks which graphics he wants (menu.gd ask_graphics, settings.gd gfx_asked). Never in a
## test (headless), a movie, a tool game (tools/debug passes --fresh) or a --fresh run. A debug game opens it with:
## get menu.ask_graphics()
func asks_graphics() -> bool:
	if DisplayServer.get_name() == "headless" or Engine.get_write_movie_path() != "":
		return false
	for a in Cli.user_args():
		if a in ["--fresh", "--no-loading", "--no-countdown"]:
			return false
	return Settings.needs_graphics_question()


## `way` = the screens to open it on, from the title to the one shown ([] = the title).
func show_menu(way: Array = []) -> void:
	if transition_host != null and transition_host.is_busy():
		return
	var m = MenuScript.new()
	m.stack = way
	m.play_pressed.connect(start_game)
	m.continue_pressed.connect(continue_game)
	m.stage_pressed.connect(start_stage)
	m.lesson_pressed.connect(start_lesson.bind(_after_replay, true))
	if current == null:
		# Initial app launch: straight to menu with a quick fade from dark (no loading wait, no curiosity).
		_replace_current(m)
		if asks_graphics():
			m.ask_graphics()
		var tin := create_tween().set_ignore_time_scale(true)
		tin.tween_property(fade, "color:a", 0.0, FADE_IN)
		return
	fade.color.a = 0.0
	var tex_a := _snapshot()
	transition_host.play_short(tex_a, _current_god(), _touch_pos(), func(): _replace_current(m))


func _attach_board(g, god_id: String) -> void:
	if transition_host != null and transition_host.is_busy():
		g.queue_free()
		return
	fade.color.a = 0.0
	g.back_to_menu.connect(show_menu)
	g.play_again.connect(start_game)
	g.play_stage.connect(start_stage)
	g.open_event.connect(show_menu.bind(["event"]))
	var tex_a := _snapshot()
	transition_host.begin_board_load(tex_a, god_id, _touch_pos(), g, func(): _replace_current(g))


## The first Play of a new player opens the lesson, and the run that was asked for comes after it. Someone who already
## played is not a new player.
func needs_lesson() -> bool:
	for a in Cli.args() + Cli.user_args():
		if a.begins_with("--live") or a in ["--autoplay", "--boss"]:
			return false
	return not Save.tutorial_done and Save.runs == 0 and Save.stat("runs") == 0   # Save.runs does not count the Journey


## `after` starts what follows the lesson. `replay`: opened from Settings, skipping it goes back to the menu.
func start_lesson(god_id: String, after: Callable, replay: bool = false) -> void:
	# A god with no lesson of his own is taught with Ra's; `after` keeps the chosen god.
	if not LessonScript.SPELLS.has(god_id):
		god_id = "ra"
	var g := GameScript.new(god_id)
	g.tutorial = LessonScript.new()
	g.tutorial.replay = replay
	g.tutorial.left.connect(func(way: String):
		if way == "menu":
			show_menu()
		else:
			after.call())
	_attach_board(g, god_id)


## A lesson seen again never costs the run in progress: Play goes back to it.
func _after_replay() -> void:
	var d: Dictionary = Save.load_run()
	if d.is_empty():
		start_game(Save.selected_god)
	else:
		continue_game(d)


func start_game(god_id: String, is_daily: bool = false) -> void:
	if transition_host.is_busy():
		return   # a key on the button under the loading picture: the run being loaded must not be closed and paid
	if needs_lesson():
		start_lesson(god_id, start_game.bind(god_id, is_daily))
		return
	var event_id := 0
	if is_daily:
		# noon may have passed since the button was drawn: the event open now decides
		var ev := DailyEvent.current()
		if DailyBook.left(int(ev.id)) <= 0:
			show_menu(["event"])
			return
		god_id = String(ev.god)
		event_id = int(ev.id)
	Save.close_suspended(false)
	var g := GameScript.new(god_id, is_daily)
	g.event_id = event_id
	_attach_board(g, god_id)


func start_stage(stage_id: String, god_id: String) -> void:
	if transition_host.is_busy():
		return
	if god_id == "":
		show_menu(["journey", "duat"])   # "next stage" after Anubis's Trial: the player picks who enters
		return
	if needs_lesson():
		start_lesson(god_id, start_stage.bind(stage_id, god_id))
		return
	Save.close_suspended(true)
	_attach_board(GameScript.new(god_id, false, {}, stage_id), god_id)


func continue_game(data: Dictionary) -> void:
	if DailyBook.is_expired(data):
		show_menu(["event"])   # the menu closes that run and says so
		return
	var g_id := String(data.get("god", "ra"))
	_attach_board(GameScript.new(g_id, bool(data.get("daily", false)), data, String(data.get("stage", ""))), g_id)
