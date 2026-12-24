extends Node
## Puts a pause prototype in the real game, without touching its code: whenever the pause opens, its screen is swapped for the option
## before the frame is drawn, and every choice calls what today's button calls. `opt`: gravura cheia tinta relogio lacre, "" for today's.

const DailyKit := preload("res://scripts/ui/event_kit.gd")

var opt := "gravura"
var game
var layer: CanvasLayer
var ui: Control
var old: Control                   # today's screen, kept hidden: its buttons do the work
var pages: Control                 # Powers and Settings open here, as today
var at := Vector2(686, 40)
var over: Array = []               # drawn over the game by the films (the finger): never part of the pictures


func _ready() -> void:
	process_priority = -100
	process_mode = PROCESS_MODE_ALWAYS


## 1 to 5 change the option, 0 is today's screen: it shows the next time the pause opens.
func _input(ev: InputEvent) -> void:
	if ev is InputEventMouseButton and ev.pressed:
		at = ev.position
	elif ev is InputEventKey and ev.pressed and not ev.echo and ev.keycode >= KEY_0 and ev.keycode <= KEY_5:
		opt = ["", "gravura", "cheia", "tinta", "relogio", "lacre"][ev.keycode - KEY_0]
		get_window().title = ("Pausa: " + ["a de hoje", "1 Gravura", "2 Cheia", "3 Tinta", "4 Relógio de sol", "5 Lacre"][ev.keycode - KEY_0])


func _process(_dt: float) -> void:
	var main = get_tree().current_scene
	var g = main.current if main != null and "current" in main and is_instance_valid(main.current) else null
	game = g if g != null and "pause_layer" in g else null
	if game == null or opt == "":
		return
	if game.pause_layer != null and not game.pause_layer.has_meta("proto"):
		_swap()
	if old != null and not is_instance_valid(old):
		old = null
	if ui != null and is_instance_valid(ui) and not ui.busy and not game.paused:
		_clean()                       # the game left the pause by itself (Esc, or a new run)


## The screen as it is, or drawn again without some of its parts.
func _shot(hide := []) -> ImageTexture:
	var was := hide.map(func(n): return n.visible)
	for n in hide:
		n.visible = false
	if not hide.is_empty():
		RenderingServer.force_draw(false)
	for i in hide.size():
		hide[i].visible = was[i]
	var img := get_tree().root.get_texture().get_image()
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _swap() -> void:
	old = game.pause_layer
	old.set_meta("proto", true)
	old.visible = false
	var vis := get_viewport().get_visible_rect().size
	var off := maxf(0.0, vis.y - 1280.0) * 0.5
	var full := _shot(over)
	var shot := full
	if opt == "gravura":
		shot = _shot([game.hud] + over)                                             # an engraving of the place, without the panels
	elif opt == "cheia":
		shot = _shot([game.popups, game.callouts, game.seq_widget] + over)          # the water washes the notices away
	layer = CanvasLayer.new()
	layer.layer = game.hud.layer + 1
	game.add_child(layer)
	ui = load("res://prototypes/pausa/%s.gd" % opt).new()
	ui.position.y = off
	ui.cam = Vector4(0, -off, 720, vis.y)
	layer.add_child(ui)
	ui.chosen.connect(_do)
	ui.gone.connect(_clean)
	if ui.has_signal("light"):
		ui.light.connect(_sun)
	ui.start(_words(), shot, full, at - Vector2(0, off))


## The same words of today's screen, read from its buttons and from the run.
func _words() -> Dictionary:
	var b: Array = old.get_children().filter(func(c): return c is Button)
	var items := []
	var ids := ["resume", "restart", "powers", "settings", "quit"]
	for i in 5:
		items.append([ids[i], b[i].text, not b[i].disabled])
	var d := {"god": game.god_id, "night": game.hour > 0.62, "still": Settings.reduce_motion(), "title": tr("PAUSE_TITLE"), "items": items, "goal": "", "stars": [], "rules": [], "note": "",
		"points": StoneUi.group(game.score), "phase": StoneUi.sentence(tr("HUD_PHASE").replace("%d", Data.roman(game.phase))), "stack": []}
	for c in 6:
		var y := 1240.0
		for r in game.board.ROWS:
			if game.board.grid[r][c] != null:
				y = game.board.position.y + r * 80.0 - maxf(0.0, get_viewport().get_visible_rect().size.y - 1280.0) * 0.5
				break
		d.stack.append(y)
	if game.ascension > 0:
		d.note = game._ascension_line()
	if not game.stage.is_empty():
		d.goal = Journey.goal_text(game.stage)
		var alive := 3
		if String(game.stage.goal.type) != "survive" and float(game.stage.get("par", 0.0)) > 0.0:
			alive = Journey.stars_for(game.stage, game.run_time, 0)
		var conds: Array = Journey.star_texts(game.stage).filter(func(c): return String(c) != "")
		for i in conds.size():
			d.stars.append([String(conds[i]), i < alive])
	if game.event_run != null:
		var n: int = game.event_run._attempts()
		d.note = tr("EVENT_LEFT_NONE") if n <= 0 else (tr("EVENT_LEFT_ONE") if n == 1 else tr("EVENT_LEFT") % n)
		for m in game.event_mods:
			d.rules.append([m, DailyKit.mod_name(m), DailyKit.mod_desc(m, String(game.event_run.event.boss) != "")])
	return d


func _do(id: String) -> void:
	match id:
		"resume":
			var dead := Control.new()
			dead.set_meta("proto", true)
			game.hud.add_child(dead)
			game.pause_layer = dead
			if is_instance_valid(old):
				old.queue_free()
			game._toggle_pause()
		"powers", "settings":
			pages = Control.new()
			pages.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			layer.add_child(pages)
			var p := pages
			p.child_exiting_tree.connect(func(_c):
				p.queue_free()
				_reopen())
			if id == "powers":
				game._open_powers(p)
			else:
				game._open_quick_settings(p)
		_:
			var b: Array = old.get_children().filter(func(c): return c is Button)
			b[1 if id == "restart" else 4].pressed.emit()


## Back from Powers or Settings: the option is as it was, ready for another touch.
func _reopen() -> void:
	if ui != null and is_instance_valid(ui):
		ui.busy = false
		ui.held = ""


func _clean() -> void:
	if layer != null and is_instance_valid(layer):
		layer.queue_free()
	layer = null
	ui = null
	if game != null:
		game._apply_daylight(true)


## The sundial turns the real sun: every stone's shadow moves.
func _sun(angle: float, k: float) -> void:
	if game == null:
		return
	if k <= 0.0:
		game._apply_daylight(true)
		return
	var was: Vector3 = game.sun_dir_now
	var low := absf(angle) / 1.5708
	var to := Vector3(-sin(angle) * 0.95, 0.16 + 0.70 * cos(angle), 0.52).normalized()
	var sd := was.lerp(to, k).normalized()
	RenderingServer.global_shader_parameter_set("sun_dir", sd)
	game.sun_light.look_at_from_position(Vector3(3, -6, 0), Vector3(3, -6, 0) - sd, Vector3.UP)
	game.sun_light.light_energy = lerpf(1.45, 1.75, low * k)
