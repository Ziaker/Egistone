extends Control
## The pause (creator, 2026-12-24, docs/decisions.md §42): the stopped game becomes a picture and the five choices are part of it.
## Base of its two looks, the plate (pause_plate.gd) and the ink (pause_ink.gd, which comes with the loading Pente de tinta): what is
## written, the buttons, the clock, the pictures. Powers and Settings (pause_pages.gd) open inside the same screen.
## Words and buttons exist as soon as it opens; the pictures and the way in start on the first frame after that.

const DrawBox := preload("res://scripts/draw_box.gd")
const Glyphs := preload("res://scripts/ui/crayon_glyphs.gd")
const EventKit := preload("res://scripts/ui/event_kit.gd")
const Trans := preload("res://scripts/transitions/trans_data.gd")
const Pages := preload("res://scripts/ui/pause_pages.gd")
const NOISE := preload("res://assets/ui/nilo/alive/noise.png")
const W := 720.0
const H := 1280.0
const BLEED := 420.0               # drawn beyond the layout: tall phones
const LAYER := 6                   # over the HUD (5), under the filters of the screen (19)
const IDS := ["resume", "restart", "powers", "settings", "quit"]
const SETTLE := 2                  # frames between the pictures, which take a moment, and the first movement
const NBSP := "\u00a0"
const FADE := 0.14                 # s of the last dissolve, from the picture to the game that goes on

var game
var page := ""                     # "" | "powers" | "settings"
var page_ui: Control
var buttons := {}                  # id -> Button, "back" on a page
var pads := {}                     # id -> Rect2, the row of each one
var lines: Array = []              # what is written on the screen: {key, text, font, px, at, size, col}
var info := {}                     # what the run has to say: read()
var still := false                 # reduced motion
var t := 0.0                       # s since the way in began
var gate := 1.0                    # the words are not there before it: a touch on Continue waits for them, the others do not count
var busy := false                  # something is on its way: no touches
var leaving := false               # going back to the run
var held := ""
var last := ""                     # the row whose colour is still drying
var _late := ""                    # the row whose press began too early: its release does not count
var finger := Vector2(-999, -999)
var heat := {}                     # id -> 0..1 under the finger
var at := Vector2(687, 39)         # the pause button of the HUD: where the way in begins
var cam := Vector4(0, 0, W, H)     # what the pictures show, in the layout
var _queued := false
var _wait := -1                    # frames until the way in; -1: the pictures are still to be taken
var _live: Array = []              # {tw, fn, to}: what is still moving
var _mats: Array = []
var _own := 0                      # how many of them are the screen's; the others came with a page
var _sheet: SubViewport            # the words, for the shader
static var _faces := {}


## Opens over `p_game`, in the look of the loading that is equipped.
static func open(p_game) -> Control:
	var s: Control = load(Trans.pause_of(Save.active_transition)).new()
	var layer := CanvasLayer.new()
	layer.layer = LAYER
	layer.visible = false              # until its pictures are taken
	p_game.add_child(layer)
	s.setup(p_game)
	layer.add_child(s)
	return s


func setup(p_game) -> void:
	game = p_game
	size = Vector2(W, H)
	mouse_filter = MOUSE_FILTER_STOP
	still = Settings.reduce_motion()
	var vis: Vector2 = game.get_viewport().get_visible_rect().size
	_place(vis)
	if game.hudb_pause != null:
		at = game.hudb_pause.get_global_transform_with_canvas() * (game.hudb_pause.size * 0.5) - position
	_sheet = SubViewport.new()
	_sheet.size = Vector2i(W * 2, H * 2)
	_sheet.size_2d_override = Vector2i(W, H)
	_sheet.size_2d_override_stretch = true
	_sheet.transparent_bg = true
	_sheet.disable_3d = true
	_sheet.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_sheet.add_child(DrawBox.new(_draw_words, Vector2(W, H)))
	add_child(_sheet)
	read()
	build()
	_own = _mats.size()
	write()


func _place(vis: Vector2) -> void:
	position.y = maxf(0.0, vis.y - H) * 0.5
	cam = Vector4(0, -position.y, W, maxf(H, vis.y))


func _ready() -> void:
	get_viewport().size_changed.connect(_resized)


func _exit_tree() -> void:
	_world(true)


# ---------------- what each look does ----------------

func build() -> void:                                  # its nodes and its materials
	pass


func write() -> void:                                  # lines, pads and buttons of the page that is open; ends with _wrote()
	pass


func marks(_ci: Control) -> void:                      # what goes with the words in the same ink: rules, signs
	pass


func pictures(_shot: Texture2D, _full: Texture2D) -> void:
	pass


func enter() -> void:
	pass


func exit() -> float:                                  # the way back to the run; returns how long it takes
	return 0.0


func turn() -> void:                                   # from the choices to the page that has just been written, or back
	pass


func rest() -> void:                                   # everything where it is when nothing moves
	pass


func fit() -> void:                                    # what depends on the height of the screen
	pass


func tick(_dt: float) -> void:
	pass


# ---------------- the run ----------------

## The words of the run: points, phase or goal, stars, attempts, rules of the day.
func read() -> void:
	info = {"night": game.hour > 0.62, "left": [StoneUi.group(game.score), tr("HUD_SCORE")], "right": [], "note": "", "goal": "", "stars": [], "rules": []}
	if game.stage.is_empty():
		var n: String = Data.roman(game.phase)
		info.right = [StoneUi.sentence(tr("HUD_PHASE").replace("%d", n)), "PL. " + n]
	else:                              # the corner repeats the goal card of the HUD: a stage has no phases
		info.right = [game._goal_progress_text(), game.StageGoal.caption(game.stage).to_upper()]
		info.goal = Journey.goal_text(game.stage)
		var alive := 3
		if String(game.stage.goal.type) != "survive" and float(game.stage.get("par", 0.0)) > 0.0:
			alive = Journey.stars_for(game.stage, game.run_time, 0)      # a star that time has already taken is dull
		var asks: Array = Journey.star_texts(game.stage).filter(func(c): return String(c) != "")
		for i in asks.size():
			info.stars.append([String(asks[i]), i < alive])
	if game.ascension > 0:
		info.note = game._ascension_line()
	if game.event_run != null:
		var n: int = game.event_run.attempts()
		info.note = tr("EVENT_LEFT_NONE") if n <= 0 else (tr("EVENT_LEFT_ONE") if n == 1 else tr("EVENT_LEFT") % n)
		for m in game.event_mods:
			info.rules.append([m, EventKit.mod_name(m), EventKit.mod_desc(m, String(game.event_run.event.boss) != "")])


func label_of(id: String) -> String:
	match id:
		"restart":
			return tr("PAUSE_RESTART") if game.event_run == null else tr("EVENT_PAUSE_RESTART") % game.event_run.attempts()
		"back":
			return tr("SET_BACK_TO_PAUSE")
	return tr("PAUSE_" + id.to_upper())


func open_to(id: String) -> bool:
	return id != "restart" or game.event_run == null or game.event_run.can_restart()


## The colour of the god of the run: its wash on the plate.
func accent() -> Color:
	var own := {"ra": Color("b8331f"), "anubis": Color("6d3350"), "horus": Color("744482"), "set": Color("a8431f")}
	return own.get(game.god_id, Color(game.HUDB_GODS.get(game.god_id, game.HUDB_GODS.ra).bg).darkened(0.35))


# ---------------- words and buttons ----------------

## One line of text. `p`: its baseline at the left (al -1), middle (0) or right end (1). It shrinks to fit `room`.
func word(key: String, s: String, f: Font, px: int, p: Vector2, col: Color, al := 0, room := 640.0) -> Rect2:
	px = Ui.fs(px)
	while px > 12 and wide(s, f, px) > room:
		px -= 1
	var w := wide(s, f, px)
	var from := p - Vector2(w * (0.5 + 0.5 * al), 0)
	lines.append({"key": key, "text": s, "font": f, "px": px, "at": from, "size": Vector2(w, f.get_height(px)), "col": col})
	return Rect2(from - Vector2(0, f.get_ascent(px)), Vector2(w, f.get_height(px)))


## The same in as many lines as it needs; returns how tall it came out. `p`: the first baseline.
func words(key: String, s: String, f: Font, px: int, p: Vector2, col: Color, al := 0, room := 640.0, step := 1.24) -> float:
	var cut := split(s, f, Ui.fs(px), room)
	for i in cut.size():
		word(key, cut[i], f, px, p + Vector2(0, i * Ui.fs(px) * step), col, al, room)
	return cut.size() * Ui.fs(px) * step


func said(key: String) -> String:
	return " ".join(lines.filter(func(l): return l.key == key).map(func(l): return l.text)).replace(NBSP, " ")


func _draw_words(ci: Control) -> void:
	for l in lines:
		ci.draw_string(l.font, l.at, l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.px, l.col)
	marks(ci)


## The rows are real buttons with nothing drawn: screen readers and the debug console read their text.
func pad(id: String, r: Rect2) -> void:
	pads[id] = r
	heat[id] = float(heat.get(id, 0.0))
	var b: Button = buttons.get(id)
	if b == null:
		b = Button.new()
		b.name = id
		b.flat = true
		b.focus_mode = FOCUS_NONE
		b.clip_text = true
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_disabled_color", "font_focus_color"]:
			b.add_theme_color_override(st, Color(0, 0, 0, 0))
		b.gui_input.connect(_on_row.bind(id))
		b.pressed.connect(_pressed.bind(id))
		add_child(b)
		buttons[id] = b
	b.text = label_of(id)
	b.position = r.position
	b.size = r.size
	b.disabled = not open_to(id)
	b.visible = true


## Starts the writing again: only the buttons that write() asks for stay in sight.
func _clear() -> void:
	lines = []
	pads = {}
	for id in buttons:
		buttons[id].visible = false


func _wrote() -> void:
	_sheet.get_child(0).queue_redraw()
	_sheet.render_target_update_mode = SubViewport.UPDATE_ONCE


# ---------------- clock ----------------

func _process(dt: float) -> void:
	if _wait != 0:
		if _wait < 0:
			_take_pictures()
			get_parent().visible = true
			_wait = SETTLE
		else:
			_wait -= 1
		if _wait == 0:
			enter()
			if still:                  # reduced motion: the screen at rest fades in and out, and stays still
				land()
				go(_fade, 0.0, 1.0, 0.0, 0.16, Tween.TRANS_SINE)
			after(0.3, _world.bind(false))
		return
	dt /= maxf(0.05, Engine.time_scale)
	t += dt
	for id in heat:
		heat[id] = move_toward(heat[id], 1.0 if held == id else 0.0, dt * (9.0 if held == id else 5.0))
	if held != "":
		last = held
	elif last != "" and heat[last] <= 0.0:
		last = ""
	for m in _mats:
		m.set_shader_parameter("t", t if not still else 2.0)
	tick(dt)
	if _queued and (t >= gate or still) and not busy:
		_queued = false
		take("resume")


func _fade(v: float) -> void:
	modulate.a = v


## Moves something by itself: fn(value), from -> to. land() takes it to the end at once.
func go(fn: Callable, from: Variant, to: Variant, delay: float, dur: float, trans := Tween.TRANS_CUBIC, ease_ := Tween.EASE_OUT) -> void:
	if still:
		delay = 0.0
		dur = 0.16
	fn.call(from)
	var tw := create_tween().set_ignore_time_scale(true)
	if delay > 0.0:
		tw.tween_interval(delay)
	tw.tween_method(fn, from, to, dur).set_trans(trans).set_ease(ease_)
	_live.append({"tw": tw, "fn": fn, "to": to})


func after(sec: float, fn: Callable) -> void:
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_interval(maxf(0.001, sec if not still else minf(sec, 0.16)))
	tw.tween_callback(fn)
	_live.append({"tw": tw, "fn": func(_v) -> void: fn.call(), "to": 0.0})


## Everything that is still moving arrives: a choice made before the opening is over starts from the screen at rest.
func land() -> void:
	for i in 4:                        # what arrives may start something else
		var now := _live
		_live = []
		for q in now:
			if q.tw.is_valid() and q.tw.is_running():
				q.tw.kill()
				q.fn.call(q.to)


## The screen as it is when nothing moves any more, at once (tests, pictures, debug).
func finish() -> void:
	if _wait != 0:
		_take_pictures()
		get_parent().visible = true
		_wait = 0
		enter()
	t = maxf(t, gate)
	land()
	if page_ui != null:
		for c in page_ui.find_children("*", "Control", true, false):
			if c.has_method("settle"):
				c.settle()


# ---------------- pictures ----------------

## `shot`: the place, without the HUD. `full`: the screen as it was. What is drawn over the pause goes on being drawn, so it is in neither.
func _take_pictures() -> void:
	if DisplayServer.get_name() == "headless":
		var none := ImageTexture.create_from_image(Image.create_empty(4, 4, false, Image.FORMAT_RGB8))
		pictures(none, none)
		return
	_world(true)
	var mine: CanvasLayer = get_parent()
	var was := mine.visible
	var over: Array = game.find_children("*", "CanvasLayer", true, false).filter(func(l): return l != mine and l.visible and l.layer >= LAYER)
	mine.visible = false
	for l in over:
		l.visible = false
	var place := wants_place()          # then `full` is only seen sharp, at its own size
	var full: Texture2D = _photo(not over.is_empty() or was, not place)
	var shot := full
	if place:
		var hud_was: bool = game.hud.visible
		game.hud.visible = false
		shot = _photo(true, true)
		game.hud.visible = hud_was
	for l in over:
		l.visible = true
	mine.visible = was
	pictures(shot, full)


func wants_place() -> bool:
	return false


func _photo(again: bool, small: bool) -> Texture2D:      # small: also read from far away, so with its mipmaps
	if again:
		RenderingServer.force_draw(false)
	var img := get_viewport().get_texture().get_image()
	if small:
		img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


## The screen covers everything: the 3D of the run is not drawn under it.
func _world(on: bool) -> void:
	if is_inside_tree():
		get_viewport().disable_3d = not on


func _resized() -> void:
	_place(get_viewport_rect().size)
	fit()
	for m in _mats:
		m.set_shader_parameter("cam", cam)
		m.set_shader_parameter("off", position.y)
	if _wait >= 0:
		_retake.call_deferred()


func _retake() -> void:
	if not is_inside_tree() or leaving:
		return
	if busy:
		# a page is turning, or the run is about to be left: try again when the screen can take pictures
		get_tree().create_timer(0.2, true, false, true).timeout.connect(_retake)
		return
	_take_pictures()
	fit()
	if _wait == 0:
		_world(false)


# ---------------- touch ----------------

func _on_row(ev: InputEvent, id: String) -> void:
	if not (ev is InputEventMouse):
		return
	finger = pads[id].position + ev.position if pads.has(id) else finger
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT and ev.pressed:
		_late = id if busy or _wait != 0 or (t < gate and not still) else ""
	if busy or (t < gate and not still):
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		held = id if ev.pressed and not buttons[id].disabled else ""
	elif ev is InputEventMouseMotion and held == id and not (pads[id] as Rect2).has_point(finger):
		held = ""                      # the finger went away: the button will not count it either


## A row's press counts only when it began while the rows answered; Continue keeps a touch that began early.
func _pressed(id: String) -> void:
	if _late == id and id != "resume":
		_late = ""
		return
	_late = ""
	take(id)


func take(id: String) -> void:
	if busy or _wait != 0:
		_queued = _queued or (id == "resume" and _wait != 0)
		return
	if t < gate and not still:
		_queued = _queued or id == "resume"
		return
	held = ""
	Settings.haptic(12, 0.3)
	match id:
		"resume":
			leave()
		"back":
			close_page()
		"powers", "settings":
			open_page(id)
		"restart":
			if open_to(id):
				_go_away(game.pause_restart)
			else:                          # noon passed with the pause open: this run goes on, but it cannot start over
				read()
				write()
		"quit":
			_go_away(game.pause_quit)


## The button gets its colour, and then the next screen covers this one.
func _go_away(act: Callable) -> void:
	busy = true
	land()
	after(0.25, func() -> void:
		_world(true)
		if act.call() == false:
			_world(false)
			busy = false
			read()
			write())


## Back key of the phone: out of the page, or out of the pause.
func back() -> void:
	if page != "":
		take("back")
	else:
		take("resume")


# ---------------- pages ----------------

func open_page(id: String) -> void:
	if page != "" or leaving:
		return
	if _wait != 0:
		finish()
	land()
	page = id
	if id == "settings":
		UiSfx.play("settings")
	page_ui = Pages.build(self, id)
	add_child(page_ui)
	_turn()


func close_page() -> void:
	if page == "" or leaving:
		return
	land()
	page = ""
	read()
	_turn()


func _turn() -> void:
	touchable(false)
	turn()


## While something is on its way nothing answers, neither the rows nor what is on a page.
func touchable(on: bool) -> void:
	busy = not on
	if page_ui != null:
		page_ui.mouse_behavior_recursive = MOUSE_BEHAVIOR_INHERITED if on else MOUSE_BEHAVIOR_DISABLED


## The page is out of sight.
func drop_page() -> void:
	if page_ui != null:
		page_ui.queue_free()
		page_ui = null
		_mats.resize(_own)


# ---------------- way out ----------------

## The run goes on when the way back ends (creator, 2026-12-24: 0.7 to 1 s after the touch).
func leave() -> void:
	if leaving:
		return
	if _wait != 0:
		finish()
	busy = true
	leaving = true
	land()
	UiSfx.play("resume")
	_world(true)
	var sec := 0.16
	if still:
		go(_fade, 1.0, 0.0, 0.0, 0.16, Tween.TRANS_SINE)
	else:
		sec = exit()
		go(_fade, 1.0, 0.0, sec - FADE, FADE, Tween.TRANS_SINE)
	after(sec, game._toggle_pause)


## The app was left in the middle of the way back: the run never goes on by itself (docs/settings-and-app-basics.md §4).
func stay() -> void:
	if not leaving:
		return
	for q in _live:
		q.tw.kill()
	_live = []
	leaving = false
	busy = false
	modulate.a = 1.0
	rest()
	_world(false)


## The run is already going on: whatever is left of the screen disappears.
func vanish() -> void:
	for q in _live:
		q.tw.kill()
	_live = []
	_world(true)
	for c in [self] + find_children("*", "Control", true, false):
		c.mouse_filter = MOUSE_FILTER_IGNORE
	busy = true
	if modulate.a <= 0.01 or _wait != 0:
		get_parent().queue_free()
		return
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(self, "modulate:a", 0.0, 0.16)
	tw.tween_callback(get_parent().queue_free)


# ---------------- pieces ----------------

func mat(shader: Shader, p := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("noise_tex", NOISE)
	m.set_shader_parameter("off", position.y)
	for k in p:
		m.set_shader_parameter(k, p[k])
	_mats.append(m)
	return m


## A quad over the whole screen, tall phones included. It takes the touches that no button wants.
func veil(m: ShaderMaterial) -> ColorRect:
	m.set_shader_parameter("size", Vector2(W, H + BLEED * 2.0))
	m.set_shader_parameter("origin", Vector2(0, BLEED))
	m.set_shader_parameter("cam", cam)
	m.set_shader_parameter("words", _sheet.get_texture())
	var c := ColorRect.new()
	c.position = Vector2(0, -BLEED)
	c.size = Vector2(W, H + BLEED * 2.0)
	c.material = m
	c.mouse_filter = MOUSE_FILTER_PASS
	add_child(c)
	return c


## head (Cormorant), num (Barlow Condensed), body (Lato), with lining figures and letter spacing.
static func face(kind: String, spacing := 0) -> Font:
	var key := "%s%d" % [kind, spacing]
	if not _faces.has(key):
		var f := FontVariation.new()
		f.base_font = Ui.font(kind)
		f.spacing_glyph = spacing
		f.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("lnum"): 1}
		_faces[key] = f
	return _faces[key]


static func wide(s: String, f: Font, px: int) -> float:
	return f.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x


## The last words go together: no line is left with one short word.
static func tie(s: String) -> String:
	var i := s.rfind(" ")
	while i > 0 and s.length() - i <= 10:
		s = s.left(i) + NBSP + s.substr(i + 1)
		i = s.rfind(" ")
	return s


static func split(s: String, f: Font, px: int, room: float) -> PackedStringArray:
	if wide(s, f, px) > room:
		s = tie(s)
	var out := PackedStringArray()
	var cur := ""
	for w in s.split(" "):
		var nxt := w if cur == "" else cur + " " + w
		if cur != "" and wide(nxt, f, px) > room:
			out.append(cur)
			cur = w
		else:
			cur = nxt
	out.append(cur)
	return out


# Real signs with the meaning of each action, in a 40-unit box of strokes (Gardiner list): the walking legs D54 "to go", the serpent that
# bites its tail (first seen on a shrine of Tutankhamun), the sceptre S42 sekhem "power", the balance U38 "to measure", the house O1
# with the legs leaving it, which spells pri, "to go out", and the legs that walk the other way, D55.
static func sign_of(id: String) -> Array:
	match id:
		"resume":
			return [[18.5, 4, 14.5, 18, 7.5, 32.5, 14.5, 34], [18.5, 4, 25.5, 17, 27, 32.5, 36, 34], [14.5, 4, 22.5, 4]]
		"back":
			return [[21.5, 4, 25.5, 18, 32.5, 32.5, 25.5, 34], [21.5, 4, 14.5, 17, 13, 32.5, 4, 34], [25.5, 4, 17.5, 4]]
		"restart":
			var ring := []
			for i in 27:
				var a := deg_to_rad(-62.0 + i * 11.6)
				ring.append_array([20.0 + cos(a) * 14.5, 20.0 + sin(a) * 14.5])
			return [ring, [31.5, 3.5, 25.0, 4.2, 23.6, 8.4, 28.2, 11.4, 34.0, 9.6, 31.5, 3.5], [23.6, 8.4, 20.4, 8.2]]
		"powers":
			return [[16.5, 38, 16.5, 22, 23.5, 22, 23.5, 38, 16.5, 38], [15, 22, 12, 14, 14, 3, 26, 3, 28, 14, 25, 22, 15, 22], [13, 17.5, 27, 17.5],
				[17.2, 7, 17.2, 13.5], [22.8, 7, 22.8, 13.5]]
		"settings":
			return [[20, 5, 20, 34], [12, 36, 28, 36], [4, 10, 36, 10], [4, 10, 1, 22], [4, 10, 8.6, 22], [0.6, 22, 3, 26, 6.8, 26, 9.2, 22, 0.6, 22],
				[36, 10, 31.4, 22], [36, 10, 39, 22], [30.8, 22, 33.2, 26, 37, 26, 39.4, 22, 30.8, 22], [16.5, 5, 23.5, 5]]
		"quit":
			return [[8, 36, 3, 36, 3, 4, 33, 4, 33, 14], [20, 13, 17.5, 22, 12.5, 33, 18, 34], [20, 13, 25.5, 21, 27, 33, 34, 34]]
	return []


static func draw_sign(ci: CanvasItem, id: String, c: Vector2, sz: float, col: Color, w := 2.6) -> void:
	var k := sz / 40.0
	for st in sign_of(id):
		var pts := PackedVector2Array()
		for i in range(0, st.size(), 2):
			pts.append(c + (Vector2(st[i], st[i + 1]) - Vector2(20, 20)) * k)
		draw_line_of(ci, pts, col, w * k)


## A stroke with round ends and joints.
static func draw_line_of(ci: CanvasItem, pts: PackedVector2Array, col: Color, w: float) -> void:
	ci.draw_polyline(pts, col, w, true)
	for p in (pts if pts.size() < 12 else PackedVector2Array([pts[0], pts[-1]])):
		ci.draw_circle(p, w * 0.5, col, true, -1.0, true)


static func diamond(ci: CanvasItem, c: Vector2, rx: float, ry: float, col: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([c - Vector2(0, ry), c + Vector2(rx, 0), c + Vector2(0, ry), c - Vector2(rx, 0)]), col)


## The strokes of a spell, as its card shows them, in the 40-unit box of the HUD; `fill` colours what is closed.
func draw_emblem(ci: CanvasItem, sid: String, c: Vector2, sz: float, line: Color, fill := Color(0, 0, 0, 0), w := 2.6) -> void:
	var own := int(game.SPELL_GLYPH_IDS.get(sid, -1))
	var sym := int(Data.spell_def(sid).symbol)
	var g: Dictionary = game._hudb_glyph(own if own >= 0 else sym)
	if g.is_empty():
		Ui.draw_symbol(ci, c, sym, sz * 0.3, line, line)
		return
	var k := sz / 40.0
	var mid: Vector2 = (game._bbox_of(g).bbox as Rect2).get_center()
	for st: PackedVector2Array in g.strokes:
		var pts := PackedVector2Array()
		for p in st:
			pts.append(c + (p - mid) * k)
		if fill.a > 0.0 and pts.size() > 3 and pts[0].distance_to(pts[-1]) < 0.5 and not Geometry2D.triangulate_polygon(pts.slice(0, -1)).is_empty():
			ci.draw_colored_polygon(pts.slice(0, -1), fill)
		draw_line_of(ci, pts, line, w * k)
	for q in g.dots:
		ci.draw_circle(c + (Vector2(q.x, q.y) - mid) * k, q.z * k, line, true, -1.0, true)


## The struck star of the results; dull when time has already taken it.
static func draw_star(ci: CanvasItem, c: Vector2, r: float, on: bool, dark := Color("3a1c18")) -> void:
	var rim := PackedVector2Array()
	for i in 10:
		var a := TAU * float(i) / 10.0 - PI * 0.5
		rim.append(c + Vector2(cos(a), sin(a)) * (r if i % 2 == 0 else r * 0.52))
	for i in 10:
		var p := rim[i]
		var q := rim[(i + 1) % 10]
		var lit := clampf(((p + q) * 0.5 - c).normalized().dot(Vector2(-0.55, -0.835)) * 0.5 + (0.75 if i % 2 == 1 else 0.3), 0.0, 1.0)
		ci.draw_colored_polygon(PackedVector2Array([c, p, q]), Color("cc7a22").lerp(Color("ffd36b"), lit) if on else Color("8d7f78").lerp(Color("b7aaa0"), lit))
	rim.append(rim[0])
	rim.append(rim[1])
	ci.draw_polyline(rim, dark, maxf(1.6, r * 0.11), true)
	if on:
		ci.draw_circle(c, r * 0.25, dark, true, -1.0, true)
		ci.draw_circle(c, r * 0.18, Color("d8452a"), true, -1.0, true)
