extends Control
## Title and every menu screen. Layout rules from docs/ui-motion-direction.md: the selected god's region
## painting behind, diagonal composition, stele-cut panels (no rounded boxes), one accent color (the god's),
## every element enters with overshoot, screen changes are "cuts" (a diagonal ink wipe).

signal play_pressed(god_id: String, is_daily: bool)
signal continue_pressed(data: Dictionary)
signal lesson_pressed(god_id: String)
signal stage_pressed(stage_id: String, god_id: String)


const Missions = preload("res://scripts/modes/missions.gd")
const MissionsRibbon = preload("res://scripts/ui/missions_ribbon.gd")
const MissionsBoard = preload("res://scripts/ui/missions_board.gd")
const SWEEP := preload("res://scripts/ui/missions_sweep.gdshader")
const TitleAlive = preload("res://scripts/ui/title_alive.gd")
const TitleRibbons = preload("res://scripts/ui/title_ribbons.gd")
const DrawBox = preload("res://scripts/draw_box.gd")
const Motion = preload("res://scripts/ui/ui_motion.gd")
const Elastic = preload("res://scripts/ui/elastic_button.gd")
const SoundMix = preload("res://scripts/sound_mix.gd")
const TransData = preload("res://scripts/transitions/trans_data.gd")
const FactsData = preload("res://scripts/transitions/facts_data.gd")
const CuriosityOverlay = preload("res://scripts/transitions/curiosity_overlay.gd")
const Archive = preload("res://scripts/ui/archive.gd")
const JourneyMap = preload("res://scripts/ui/journey_map.gd")
const DuatChoice = preload("res://scripts/ui/duat_choice.gd")
const DailyEvent = preload("res://scripts/modes/daily_event.gd")
const DailyBook = preload("res://scripts/modes/daily_book.gd")
const EventScreen = preload("res://scripts/ui/event_screen.gd")
const W := 720.0
var H := 1280.0          # usable height below the camera cutout (taller phones: more than 1280)
var safe_top := 0.0
var safe_bottom := 0.0   # gesture bar / home indicator
const ScreenFit = preload("res://scripts/ui/screen_fit.gd")
const AchPage = preload("res://scripts/ui/ach_page.gd")
const Night = preload("res://scripts/ui/night.gd")
const Credits = preload("res://scripts/ui/credits.gd")
const AscensionDial = preload("res://scripts/ui/ascension_dial.gd")
const ASC_ROOM := 104.0            # height the Ascension dial takes from the painting of the gods screen
const TOAST_FOOT := 171.0          # between a notice and the bottom edge
## Character-selection themes (creator, 2026-12-20): only the playable gods Ra and Anubis ship a theme now; Isis, Set
## and Sobek stay planned in docs for when they become playable (their MP3s are not in the project). The files are used
## unmodified (no pitch/speed changes, no reprocessing) on the Music bus, so Settings > Music volume applies.
const THEMES := {
	"ra": "res://assets/audio/themes/theme_ra.mp3",
	"anubis": "res://assets/audio/themes/theme_anubis.mp3",
	"set": "res://assets/audio/themes/theme_set.mp3",
}
const THEME_CROSSFADE := 0.4       # crossfade between the old and the new god (~0.4 s, pack README)
const THEME_LEAVE_FADE := 0.35     # short fade-out on leaving the gods screen
const THEME_CONFIRM_FADE := 0.2    # confirming a god emits play_pressed and the screen wipe lasts 0.24 s

## Settings rows that do nothing yet (creator, 2026-12-31): false leaves them off the screen; true brings back the
## "keep other music" switch, the Notifications group with the daily reminder and the export note.
const SETTINGS_SHOW_PENDING := false
## Addresses of the link buttons of Settings (creator, 2026-12-31): a button is only built when its address is set.
const LINKS := {
	"privacy": "",
	"terms": "",
	"rate": "",
	"contact": "",
}

var selected := "ra"
var accent := Ui.GOLD
var bg: TextureRect
var veil: ColorRect
var screen: Control
var stack: Array = []
var wipe: Polygon2D
var _cut_tw: Tween
var _pending_push := ""            # screen open() added to the stack; its cut has not swapped yet
var _confirm := {}
var _rebuilding := false
var archive_tab := "achievements"   # the scribe's archive: achievements | codex | stats
var codex_group := "gods"
var ach_filter := "all"
var ach_list: VBoxContainer
## Living title (scripts/ui/title_alive.gd) of the gods that have one; the others keep the still painting.
var alive: TitleAlive
var _title_ribbons: Array = []  # the ribbons on the title, and the footer that stays over whatever happens to them
var _title_foot: Control
var title_shade: TextureRect     # Nilo title: the kit's dusk gradient under the menu ribbons
var gods_view := ""              # Nilo gallery: the god shown (browsing never equips a god)
var _snd_rows: Array = []         # advanced sound options: [{slab, hay}] for the search filter
var _snd_groups: Array = []       # advanced sound options: [{rule, slabs}] group rules hidden when empty
var _snd_empty: Label             # "No sounds found" line shown while a search matches nothing
var _themes: Array = []           # 2 AudioStreamPlayers for the selection-theme crossfade
var _theme_streams := {}          # path -> AudioStreamMP3 (loop off: plays once, then stays silent)
var _theme_gain := [0.0, 0.0]     # linear gain per player (volume_db = linear_to_db(gain))
var _theme_tweens: Array = [null, null]
var _theme_active := -1           # player index holding the highlighted god's theme (-1 = none)
var _theme_god := ""              # god whose theme state is loaded ("" = none / leaving the screen)


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	selected = Save.selected_god
	if not (selected in Data.ACTIVE_GOD_IDS) or not Save.is_god_unlocked(selected):
		selected = Data.ACTIVE_GOD_IDS[0]
	_measure()
	get_viewport().size_changed.connect(_on_screen_resized)
	bg = TextureRect.new()
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	alive = TitleAlive.new()
	add_child(alive)                 # over the still picture, under the shade, the logo and the ribbons
	veil = ColorRect.new()
	veil.color = Color(Ui.INK, 0.35)
	veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(veil)
	title_shade = TextureRect.new()
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.offsets = PackedFloat32Array([0.0, 0.49, 0.59, 0.94, 1.0])
	gr.colors = PackedColorArray([Color(0, 0, 0, 0), Color(0, 0, 0, 0), Color("18162733"), Color("122432e8"), Color("122432e8")])
	gt.gradient = gr
	gt.fill_from = Vector2(0, 0)
	gt.fill_to = Vector2(0, 1)
	title_shade.texture = gt
	title_shade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	title_shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	title_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(title_shade)
	wipe = Polygon2D.new()
	wipe.color = Ui.INK
	wipe.z_index = 10
	wipe.visible = false
	add_child(wipe)
	Locale.changed.connect(func(_l): _rebuild())
	Settings.changed.connect(_on_night_changed)
	_init_theme_audio()
	var closed := DailyBook.close_expired()   # before the title looks for a run to resume
	_apply_god()
	_show(_build(stack.back() if not stack.is_empty() else "title"))
	if closed:
		_closed_toast()


## Everything is laid out on 720 x H, H being what is left between the camera cutout and the gesture bar.
func _measure() -> void:
	var vis := get_viewport().get_visible_rect().size
	var ins: Vector2 = ScreenFit.insets(vis)
	safe_top = ins.x
	safe_bottom = ins.y
	H = maxf(1280.0, vis.y - safe_top - safe_bottom)


func _on_screen_resized() -> void:
	if not is_inside_tree():
		return
	var was := [H, safe_top, safe_bottom]
	_measure()
	if screen == null or was == [H, safe_top, safe_bottom]:
		return
	for n in ["RunBox", "QuitBox"]:
		if has_node(n):
			get_node(n).free()
	_rebuild()


func _apply_god() -> void:
	accent = Data.god(selected).accent
	theme = Ui.make_theme(accent)
	_backdrop(stack.back() if not stack.is_empty() else "title")


## Nilo backdrops: the opening painting on the title, the Nile map on the Journey, paper on the book screens.
func _backdrop(name: String) -> void:
	veil.color = Color(0, 0, 0, 0)
	title_shade.visible = name == "title"
	bg.self_modulate = Color.WHITE
	var living: bool = name == "title" and TitleAlive.GODS.has(selected)
	alive.visible = living
	bg.visible = not living
	if living:
		alive.set_god(selected, 0.8)
	else:
		alive.leave(0.35)
	match name:
		"title":
			bg.texture = Nilo.title_bg(selected)
			bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		"journey":
			bg.texture = Nilo.tex("bg_journey.webp")
			bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		"duat":
			bg.texture = Nilo.tex("duat/sky.webp")
			bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		_:
			bg.texture = Nilo.tex("paper.webp")
			bg.stretch_mode = TextureRect.STRETCH_TILE
			bg.self_modulate = Night.ground(Nilo.PAPER.lightened(0.2))


func _rebuild() -> void:
	theme = Ui.make_theme(accent)
	var top: String = stack.back() if not stack.is_empty() else "title"
	_rebuilding = true   # a language change redraws the open screen: that is not "opening" the settings panel
	_show(_build(top), false)
	_rebuilding = false


func _build(name: String) -> Control:
	match name:
		"gods":
			return _build_gods()
		"event":
			return _build_event()
		"missions", "first_steps":
			return _build_missions(name == "first_steps")
		"journey":
			return _build_journey()
		"duat":
			return _build_duat()
		"achievements":
			return Archive.build(self) if archive_tab != "achievements" else _build_achievements()
		"altar":
			return _build_altar()
		"settings":
			return _build_settings()
		"settings_sound":
			return _build_settings_sound()
		"credits":
			return _build_credits()
		"curiosities":
			return _build_curiosities()
	if name.begins_with(Credits.PREFIX):
		return _build_license(name.trim_prefix(Credits.PREFIX))
	return _build_title()


func open(name: String) -> void:
	if not stack.is_empty() and stack.back() == name:
		return             # the second tap of a double tap
	if _pending_push != "":
		# dois toques no mesmo frame, antes da varredura andar: a primeira tela nunca trocou, sai da pilha
		if absf(wipe.position.x + W + 300.0) < 1.0 and not stack.is_empty() and stack.back() == _pending_push:
			stack.pop_back()
		_pending_push = ""
	stack.append(name)
	archive_tab = "achievements"
	if name != "title" and name != "gods":
		_theme_leave(THEME_LEAVE_FADE)
	if MissionsRibbon.LOOKS.has(name) and not Settings.reduce_motion():
		MissionsBoard.warm(name == "first_steps")
		_sweep(_swap_in.bind(name), false, name, name)
		return
	_cut(_swap_in.bind(name), "forward", name)


## The screen swap after the cut: the pushed screen is real from here on.
func _swap_in(name: String) -> void:
	if _pending_push == name:
		_pending_push = ""
	_show(_build(name))


func back() -> bool:
	if _pending_push != "":
		if not stack.is_empty() and stack.back() == _pending_push:
			stack.pop_back()
		_pending_push = ""
		_cancel_cut()
		if stack.is_empty():
			_theme_set_god(selected, THEME_CROSSFADE)
		return true
	if stack.is_empty():
		return false
	var left: String = stack.pop_back()
	var name: String = stack.back() if not stack.is_empty() else "title"
	if name == "title":
		_theme_set_god(selected, THEME_CROSSFADE)
	elif name != "gods":
		_theme_leave(THEME_LEAVE_FADE)
	if MissionsRibbon.LOOKS.has(left) and not Settings.reduce_motion():
		_sweep(func(): _show(_build(name)), true, left)
		return true
	_cut(func(): _show(_build(name)), "back")
	return true


func _show(c: Control, animate: bool = true) -> void:
	_backdrop(stack.back() if not stack.is_empty() else "title")
	if not _rebuilding and has_node("RunBox"):
		var rb := get_node("RunBox")
		remove_child(rb)
		rb.queue_free()
	if screen != null:
		screen.queue_free()
	screen = c
	StoneUi.still = not animate
	add_child(c)
	StoneUi.still = false
	if stack.is_empty() and TitleAlive.GODS.has(selected):
		TitleRibbons.new().setup(self, _title_ribbons, _title_foot)
	for n in c.find_children("*", "PanelContainer", true, false):
		if n.has_meta("stone"):
			StoneUi.engrave_all(n)
	if not stack.is_empty():
		screen.set_meta("of", stack.back())
		if not MissionsRibbon.LOOKS.has(stack.back()):         # the board paints its own night
			Night.dress(c)
	move_child(wipe, -1)
	if not animate:
		for n in c.find_children("*", "", true, false):
			if n is CanvasItem:
				(n as CanvasItem).modulate.a = 1.0
	_sync_theme()


## The half moon of the header, or the colour picked in Settings: the open screen is drawn again where the player was.
func _on_night_changed(key: String) -> void:
	if stack.is_empty() or not (key == "night_mode" or (key == "night_color" and Night.on())):
		return
	var of: String = screen.get_meta("of", "")
	var at: Array = _scrolls().map(func(s): return Vector2i(s.scroll_horizontal, s.scroll_vertical))
	var typed := ""
	for e in screen.find_children("*", "LineEdit", true, false):
		typed = e.text
	_cut(func():
		_rebuild()
		if of != stack.back():             # another screen was already on its way
			return
		for e in screen.find_children("*", "LineEdit", true, false):
			if typed != "":
				e.text = typed
				_filter_sound_rows(typed)
		var bars := _scrolls()
		await get_tree().process_frame     # a list has its height only after one layout pass
		for i in mini(bars.size(), at.size()):
			if is_instance_valid(bars[i]):
				bars[i].scroll_horizontal = at[i].x
				bars[i].scroll_vertical = at[i].y)


func _scrolls() -> Array:
	return screen.find_children("*", "ScrollContainer", true, false)


## A screen change is a "cut": an ink parallelogram sweeps across, the screen swaps under it.
## With --ui-motion=a|b|c the pilot's own transition language runs instead (scripts/ui/ui_motion.gd).
func _cancel_cut() -> void:
	if _cut_tw != null:
		_cut_tw.kill()
		_cut_tw = null
	if has_node("Sweep"):
		get_node("Sweep").free()
	wipe.visible = false


func _cut(swap: Callable, dir := "forward", pending := "") -> void:
	if _pending_push != "" and _pending_push != pending:
		_pending_push = ""
	_cancel_cut()
	if pending != "":
		_pending_push = pending
	if Motion.active():
		Motion.transition(self, swap, dir)
		return
	if Settings.reduce_motion():
		swap.call()
		return
	wipe.polygon = PackedVector2Array([Vector2(-200, 0), Vector2(W + 40, 0), Vector2(W + 240, H + safe_top + safe_bottom), Vector2(0, H + safe_top + safe_bottom)])
	wipe.position = Vector2(-W - 300, 0)
	wipe.visible = true
	var tw := create_tween()
	_cut_tw = tw
	tw.tween_property(wipe, "position:x", 0.0, 0.16).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(swap)
	tw.tween_property(wipe, "position:x", W + 300.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_callback(func(): wipe.visible = false)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if Ads.busy:
			return             # the ad is over everything; its reward comes back to this screen
		var host = get_parent().get("transition_host") if get_parent() != null else null
		if host != null and host.is_busy():
			return
		if has_node("GfxBox"):
			return             # the question of the first opening waits for its answer
		if has_node("RunBox"):
			get_node("RunBox").queue_free()
		elif not back():
			_quit_confirm()


# ---------------- character-selection themes ----------------

## Two players so switching gods crossfades (~0.4 s) instead of cutting. They live on the menu (not the screen), so
## browsing the gods gallery or rebuilding it (language change) never restarts the current theme.
func _init_theme_audio() -> void:
	var bus := "Music" if AudioServer.get_bus_index("Music") >= 0 else "Master"
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = bus
		p.volume_db = -80.0
		add_child(p)
		_themes.append(p)


func _theme_stream(path: String) -> AudioStream:
	if _theme_streams.has(path):
		return _theme_streams[path]
	var st := load(path) as AudioStreamMP3
	if st == null:
		return null
	st.loop = false   # creator (2026-12-20): when the theme ends it stays silent until the highlighted god changes
	_theme_streams[path] = st
	return st


## Keeps the theme in step with the screen on top of the stack: on the title screen the selected god's theme plays;
## on the gods screen the highlighted god's theme plays; on any other screen it fades out. Gods without a shipped
## theme stay silent.
func _sync_theme() -> void:
	var top: String = stack.back() if not stack.is_empty() else "title"
	if top == "title":
		_theme_set_god(selected, THEME_CROSSFADE)
	elif top == "gods":
		_theme_set_god(gods_view, THEME_CROSSFADE)
	else:
		_theme_leave(THEME_LEAVE_FADE)


func _theme_set_god(g: String, fade: float) -> void:
	if g == _theme_god:
		return   # same highlighted god (screen rebuild, language change, re-select): keep playing/ended state
	_theme_god = g
	var path := String(THEMES.get(g, ""))
	var new_idx := -1
	if path != "":
		var st := _theme_stream(path)
		if st != null:
			new_idx = 1 if _theme_active == 0 else 0
			var p: AudioStreamPlayer = _themes[new_idx]
			_theme_kill_tween(new_idx)
			p.stop()
			p.stream = st
			_theme_set_gain(new_idx, 0.0)
			p.play()
			_theme_fade(new_idx, 1.0, fade)
	if _theme_active >= 0 and _theme_active != new_idx:
		_theme_fade(_theme_active, 0.0, fade)
	_theme_active = new_idx


## Fades out every theme player (leaving the gods screen or confirming the god).
func _theme_leave(fade: float) -> void:
	alive.leave(fade)
	if _theme_god == "" and _theme_active < 0:
		return
	_theme_god = ""
	for i in 2:
		if i == _theme_active or float(_theme_gain[i]) > 0.0001 or (_themes[i] as AudioStreamPlayer).playing:
			_theme_fade(i, 0.0, fade)
	_theme_active = -1


func _theme_set_gain(i: int, g: float) -> void:
	var v := clampf(g, 0.0, 1.0)
	_theme_gain[i] = v
	(_themes[i] as AudioStreamPlayer).volume_db = linear_to_db(maxf(0.0001, v))


func _theme_kill_tween(i: int) -> void:
	var tw = _theme_tweens[i]
	if tw != null and (tw as Tween).is_running():
		(tw as Tween).kill()
	_theme_tweens[i] = null


func _theme_fade(i: int, target: float, dur: float) -> void:
	_theme_kill_tween(i)
	var p: AudioStreamPlayer = _themes[i]
	var from: float = float(_theme_gain[i])
	if target <= 0.0 and (not p.playing or from <= 0.0001):
		p.stop()
		_theme_set_gain(i, 0.0)
		return
	if dur <= 0.0:
		_theme_set_gain(i, target)
		if target <= 0.0:
			p.stop()
		return
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v: float): _theme_set_gain(i, v), from, target, dur)
	if target <= 0.0:
		tw.tween_callback(func(): p.stop())
	tw.finished.connect(func():
		if _theme_tweens[i] == tw:
			_theme_tweens[i] = null)
	_theme_tweens[i] = tw


func _exit_tree() -> void:
	for i in 2:
		_theme_kill_tween(i)
		if i < _themes.size() and is_instance_valid(_themes[i]):
			(_themes[i] as AudioStreamPlayer).stop()


# ---------------- shared pieces ----------------

func _root() -> Control:
	var r := Control.new()
	r.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	r.offset_top = safe_top
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _button(text: String, size_px: Vector2, font_size: int = 30) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = size_px
	b.add_theme_font_size_override("font_size", Ui.fs(font_size))
	b.pressed.connect(func(): Settings.haptic(12, 0.3))
	return b


func _fit_button(b: Button, font_kind: String, max_w: float) -> void:
	var f := Ui.font(font_kind)
	var sz := b.get_theme_font_size("font_size")
	while sz > 12 and f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > max_w:
		sz -= 1
	b.add_theme_font_size_override("font_size", sz)


## Screen header: one carved-stone language for the whole game (creator, 2026-12-12).
func _header(r: Control, title: String, kind := "sand") -> void:
	_stone_header(r, title, "", kind)



## A scrolling list straight on the scene: no dark backing (creator, 2026-12-12); `_backing` is kept for callers.
func _scroll(r: Control, top: float = 170.0, backing: bool = false) -> VBoxContainer:
	top = maxf(top, 210.0)   # clear of the stone header slab and its shadow
	if backing:
		# text-heavy screens (altar, credits) sit on one sandstone page, their text cut into it
		var page := StoneUi.panel("sand", Vector2(14, top - 14), Vector2(W - 28, H - top - 40))
		r.add_child(page)
		StoneUi.drop(page, 0.08)
	var sc := ScrollContainer.new()
	sc.position = Vector2(24, top)
	sc.size = Vector2(W - 48, H - top - 30)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	r.add_child(sc)
	if backing:   # inside the edges of the page, and falling with it
		sc.position = Vector2(42, top + 8.0)
		sc.size = Vector2(W - 72, H - top - 78.0)
		StoneUi.drop(sc, 0.08)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size = Vector2(sc.size.x - (20.0 if backing else 16.0), 0)
	vb.add_theme_constant_override("separation", 48)   # room for each slab's extruded side and shadow
	sc.add_child(vb)
	if backing:
		vb.ready.connect(func(): StoneUi.engrave_all(vb), CONNECT_ONE_SHOT)
		vb.child_entered_tree.connect(func(n): if n is Label or n is Control: StoneUi.engrave_all(n))
	return vb


func _card(bg_color: Color = Color(Ui.INK, 0.92), border: Color = Ui.PAPYRUS_DIM) -> PanelContainer:
	# a sandstone slab; _show() recolours its labels so they read on the stone
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", StoneUi.style("sand", 18))
	p.set_meta("stone", true)
	p.ready.connect(func(): StoneUi.engrave_all(p), CONNECT_ONE_SHOT)
	return p


func _gold_tab(r: Control) -> void:
	var tab := PanelContainer.new()
	tab.add_theme_stylebox_override("panel", StoneUi.style("gold", 10))
	var l := Ui.label(tr("MENU_GOLD") % Achievements.group_digits(Save.coins), 28, StoneUi.ENGRAVE, "num")
	tab.add_child(l)
	tab.position = Vector2(W - 270, 26)
	tab.custom_minimum_size = Vector2(240, 0)
	r.add_child(tab)
	Ui.enter(tab, 0.05, Vector2(60, 0))


# ---------------- title ----------------

func _build_title() -> Control:
	# Nilo opening (screen 00): the painting end to end, EGISTONE in Cormorant with a burnt red O, the god's rule,
	# three ribbons (Journey red, Endless petrol, Daily paper) and a dark footer with four pictograms.
	var r := _root()
	var logo := RichTextLabel.new()
	logo.bbcode_enabled = true
	logo.scroll_active = false
	logo.fit_content = true
	var fv := FontVariation.new()
	fv.base_font = Ui.font("title")
	fv.spacing_glyph = -8
	logo.add_theme_font_override("normal_font", fv)
	logo.add_theme_font_size_override("normal_font_size", 138)
	logo.add_theme_color_override("default_color", Color("382131"))
	logo.add_theme_color_override("font_shadow_color", Color("ffe5ac"))
	logo.add_theme_constant_override("shadow_offset_x", 0)
	logo.add_theme_constant_override("shadow_offset_y", 3)
	logo.text = "[center]EGIST[color=#b23c22]O[/color]NE[/center]"
	logo.position = Vector2(0, 30)
	logo.size = Vector2(W, 160)
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(logo)
	var is_set := selected == "set"
	if is_set:
		# Set's own EGISTONE, cut from his painting (creator, 2026-12-28)
		logo.visible = false
		var own := TextureRect.new()
		own.texture = Nilo.tex("logo_title_set.png")
		own.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		own.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		own.position = Vector2(95, 24)
		own.size = Vector2(530, 126)
		own.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.add_child(own)
	var who := Button.new()
	who.flat = true
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		who.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	who.position = Vector2(40, 172)
	who.size = Vector2(640, 46)
	who.tooltip_text = tr("MENU_GODS")
	who.pressed.connect(func(): open("gods"))
	var rule := Nilo.rule("%s · %s" % [Data.god_name(selected), Data.god_title(selected)], 640.0)
	who.add_child(rule)
	r.add_child(who)
	var coin := Nilo.coin(Vector2(W - 200, 236), 172, Color("6c361c"))
	r.add_child(coin)
	var cur_btn := StoneUi.button(tr("MENU_CURIOSITIES"), "sand", 22)
	cur_btn.position = Vector2(24, 240)
	cur_btn.size = Vector2(188, 52)
	cur_btn.pressed.connect(func():
		Settings.haptic(12, 0.3)
		open("curiosities"))
	r.add_child(cur_btn)
	_missions_ribbon(r)
	var modes := [["MENU_ENDLESS", "lapis", "infinity", func():
			_ask_suspended(false, func():
				_theme_leave(THEME_CONFIRM_FADE)
				play_pressed.emit(selected, false))],
		["MENU_DAILY", "sand", "calendar", func(): open("event")]]
	# the Journey is closed for now: Endless is the main ribbon and it waits at the end (creator, 2026-12-31)
	if Data.JOURNEY_OPEN:
		modes.push_front(["MENU_JOURNEY", "carnelian", "mountains", func(): open("journey")])
	else:
		modes.append(["MENU_JOURNEY", "granite", "mountains", Callable()])
	var main_mode := "MENU_JOURNEY" if Data.JOURNEY_OPEN else "MENU_ENDLESS"
	if Save.has_run():
		modes.push_front(["MENU_RESUME", "gold", "next", func():
			_theme_leave(THEME_CONFIRM_FADE)
			continue_pressed.emit(Save.load_run())])
	var ys := [800.0, 917.0, 1012.0]
	if modes.size() == 4:
		ys = [690.0, 800.0, 917.0, 1012.0]
	if not Data.JOURNEY_OPEN:              # the hint of the daily event goes between its ribbon and the closed one
		ys = [784.0, 899.0, 1040.0] if modes.size() == 3 else [676.0, 784.0, 899.0, 1040.0]
	var dy := H - 1280.0   # the ribbons and the footer keep to the bottom edge, near the thumb
	ys = ys.map(func(v): return v + dy)
	var ribbon_infos := []
	_title_ribbons = []
	var slide := TitleRibbons.SHIFT if selected == "anubis" else 0.0      # his lantern hangs on the left
	for i in modes.size():
		var first: bool = modes[i][0] == main_mode
		var closed: bool = modes[i][0] == "MENU_JOURNEY" and not Data.JOURNEY_OPEN
		var sz := Vector2(547, 103) if first else Vector2(483, 87)
		if is_set:
			sz.x = 438.0 if first else 386.0                       # shorter and to the left: his drum is on the right
		var word := StoneUi.sentence(tr(modes[i][0]))
		var b := Nilo.ribbon(word + " · " + tr("MENU_SOON") if closed else word, modes[i][1], sz, 52 if first else (34 if closed else 43), modes[i][2])
		b.name = "Mode_" + String(modes[i][0]).trim_prefix("MENU_")
		b.position = Vector2((W - sz.x) * 0.5 + slide, ys[i])
		if is_set:
			b.position.x = 0.0 if first else 25.0
			Nilo.shrink_label(b, sz.x - (52 if first else (34 if closed else 43)) * 0.95 - 16.0 - 32.0)
		elif closed:
			Nilo.shrink_label(b, sz.x - 34 * 0.95 - 16.0 - 40.0)
		if slide > 0.0 and (first or modes[i][0] == "MENU_RESUME"):
			Nilo.nudge_label(b, 20.0 if first else 34.0)                # clear of the burnt end
		if closed:
			b.disabled = true
		else:
			b.pressed.connect(modes[i][3])
		r.add_child(b)
		ribbon_infos.append({"b": b, "kind": modes[i][1]})
		_title_ribbons.append(b)
		if not Motion.active():
			StoneUi.drop(b, 0.15 + 0.08 * i)
	var daily_hint := StoneUi.outlined(_daily_hint_text(), 22, "num")
	var clock := Timer.new()
	clock.wait_time = 15.0
	clock.autostart = true
	clock.timeout.connect(func():
		daily_hint.text = _daily_hint_text()
		StoneUi.fit(daily_hint, 386 if selected == "set" else 520))
	daily_hint.add_child(clock)
	daily_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	daily_hint.position = Vector2(100 + slide, (1106 if Data.JOURNEY_OPEN else 993) + dy)
	daily_hint.size = Vector2(520, 34)
	StoneUi.fit(daily_hint, 520)
	if is_set:
		daily_hint.position.x = 25.0
		daily_hint.size.x = 386.0
		StoneUi.fit(daily_hint, 386)
	r.add_child(daily_hint)
	# footer (.bottom): night blue, a gold hairline, four pictograms with Barlow labels
	var foot := ColorRect.new()
	foot.color = Color("122536db")
	foot.position = Vector2(0, 1154 + dy)
	foot.size = Vector2(W, 126 + safe_bottom)
	r.add_child(foot)
	_title_foot = foot
	var hair := ColorRect.new()
	hair.color = Color("dbac66")
	hair.position = Vector2(0, 1154 + dy)
	hair.size = Vector2(W, 2)
	r.add_child(hair)
	var row := [["MENU_GODS", "gods", "eye"], ["MENU_ACHIEVEMENTS", "achievements", "trophy"],
		["MENU_ALTAR", "altar", "altar"], ["MENU_SETTINGS", "settings", "settings"]]
	var foot_btns := []
	for i in row.size():
		var b := Nilo.foot_button(tr(row[i][0]), row[i][2])
		b.position = Vector2(6 + 177 * i, 1166 + dy)
		var target: String = row[i][1]
		b.pressed.connect(func():
			Settings.haptic(12, 0.3)
			open(target))
		r.add_child(b)
		foot_btns.append(b)
	if Motion.active():
		# pre-game motion pilot (2026-12-18): title choreography, press feedback and idle for --ui-motion=a|b|c
		Motion.prepare_title(self, r, {
			"logo": logo, "who": who, "rule": rule, "coin": coin, "ribbons": ribbon_infos,
			"daily_hint": daily_hint, "foot": foot, "hair": hair, "foot_buttons": foot_btns,
			"bg": bg, "title_shade": title_shade,
		})
	return r


## The living ribbon under the gold that leads to the missions.
func _missions_ribbon(r: Control) -> void:
	_missions_sync()
	for k in ["missions", "first_steps"]:
		if k == "first_steps" and not Missions.first_open():
			continue
		var b := MissionsRibbon.new()
		b.name = "Missions" if k == "missions" else "FirstSteps"
		b.setup(self, k)
		r.add_child(b)


## What was finished and not collected before its day or week ended is paid here, and told.
func _missions_sync() -> void:
	var paid := Missions.sync()
	if paid > 0:
		_toast.call_deferred(tr("MISSIONS_AUTO_PAID") % StoneUi.group(paid))


func _build_missions(first := false) -> Control:
	_missions_sync()                       # midnight may have passed on the title
	var r := _root()
	var s: Control = MissionsBoard.new()
	r.add_child(s)
	s.setup(self, first)
	return r


## Title <-> missions: the cloth of the ribbon crosses the whole screen, and the board is behind it.
func _sweep(swap: Callable, coming_back: bool, of: String, pending := "") -> void:
	if _pending_push != "" and _pending_push != pending:
		_pending_push = ""
	_cancel_cut()
	if pending != "":
		_pending_push = pending
	var d: Dictionary = MissionsRibbon.LOOKS[of]
	var c := ColorRect.new()
	c.name = "Sweep"
	c.size = Vector2(W, H + safe_top + safe_bottom)
	c.z_index = 10
	c.mouse_filter = Control.MOUSE_FILTER_STOP      # no taps on what is leaving
	var m := ShaderMaterial.new()
	m.shader = SWEEP
	for k in ["dye", "deep", "thread"]:
		m.set_shader_parameter(k, d[k])
	var dark := 1 if Night.on() else 0
	m.set_shader_parameter("dye", d.sweep[dark])
	m.set_shader_parameter("deep", d.sweep_deep[dark])
	m.set_shader_parameter("size", c.size)
	m.set_shader_parameter("flip", coming_back)
	c.material = m
	if has_node("Sweep"):
		get_node("Sweep").free()
	add_child(c)
	var tw := c.create_tween()
	var run := func(v: float, key: String, base: float):
		m.set_shader_parameter(key, v)
		m.set_shader_parameter("clock", base + v * 0.4)
	tw.tween_method(run.bind("lead", 0.0), 0.0, 1.0, 0.40).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(swap)
	tw.tween_interval(0.05)
	tw.tween_method(run.bind("tail", 0.45), 0.0, 1.0, 0.42).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(c.queue_free)


func _daily_hint_text() -> String:
	var ev := DailyEvent.current()
	var boss := String(ev.boss)
	return tr("MENU_DAILY_HINT" if boss == "" else "MENU_DAILY_HINT_BOSS") % [Data.god_name(String(ev.god) if boss == "" else boss), DailyEvent.closes_in(ev)]


# ---------------- daily event ----------------

func _build_event() -> Control:
	var host = get_parent().get("transition_host") if get_parent() != null else null
	if (host == null or not host.is_busy()) and DailyBook.close_expired():   # noon passed on the title, or under an ad
		_toast.call_deferred(tr("EVENT_CLOSED_TOAST"))
	var r := _root()
	_header(r, tr("MENU_DAILY"))
	var s: Control = EventScreen.new()
	r.add_child(s)
	s.setup(self)
	return r


func start_event() -> void:
	var id := int(DailyEvent.current().id)
	var left := DailyBook.left(id)
	_ask_suspended(false, func():
		if not DailyEvent.is_open(id):         # noon passed with the question open
			_show(_build("event"))
			return
		_theme_leave(THEME_CONFIRM_FADE)
		play_pressed.emit(String(DailyEvent.current().god), true), tr("EVENT_LEFT_ONE") if left == 1 else tr("EVENT_LEFT") % left)


# ---------------- gods ----------------

func _build_gods() -> Control:
	# Nilo gallery (kit screen 01): the full figure on paper, arrows outside the silhouette, name and title, a row
	# of portraits, the god's power and passive (or the real unlock condition) and one main action.
	var r := _root()
	_header(r, tr("MENU_GODS"))
	if not (gods_view in Data.GOD_IDS):
		gods_view = selected
	var g: String = gods_view
	var unlocked := Save.is_god_unlocked(g) and g in Data.ACTIVE_GOD_IDS
	var asc_room := 0.0                          # the painting gives the dial its room
	if Save.ascension_unlocked > 0:
		asc_room = ASC_ROOM + (34.0 if Ui.fs(22) > 23 else 0.0)   # large text: the spell names take two lines
	var hero := Control.new()
	hero.position = Vector2(0, 140)
	var dy := H - 1280.0 - asc_room
	hero.size = Vector2(W, 660 + dy)
	hero.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(hero)
	var grad := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.colors = PackedColorArray([Color("cc8c4726"), Color(0, 0, 0, 0)])
	gr.offsets = PackedFloat32Array([0.0, 0.3])
	grad.gradient = gr
	grad.fill_from = Vector2(0, 1)
	grad.fill_to = Vector2(0, 0)
	var shade_t := TextureRect.new()
	shade_t.texture = grad
	shade_t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	shade_t.size = hero.size
	shade_t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hero.add_child(shade_t)
	var fig := Nilo.full(g)
	if fig != null:
		var img := TextureRect.new()
		img.texture = fig
		img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		img.position = Vector2(14, 6)
		img.size = Vector2(W - 28, 643 + dy)
		var mul := CanvasItemMaterial.new()
		mul.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
		img.material = mul
		img.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hero.add_child(img)
	var ids: Array = Data.GOD_IDS
	var idx := ids.find(g)
	for k in 2:
		var arrow := Nilo.round_button("prev" if k == 0 else "next", 72)
		arrow.position = Vector2(27 if k == 0 else W - 99, 140 + 560 + dy)
		var step := -1 if k == 0 else 1
		arrow.pressed.connect(func():
			gods_view = ids[(idx + step + ids.size()) % ids.size()]
			_show(_build_gods(), false))
		r.add_child(arrow)
	var name_l := Label.new()
	name_l.text = Data.god_name(g)
	name_l.add_theme_font_override("font", Ui.font("head"))
	name_l.add_theme_font_size_override("font_size", Ui.fs(57))
	name_l.add_theme_color_override("font_color", Nilo.BROWN)
	name_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	name_l.position = Vector2(110, 790 + dy - 1.3 * maxf(0.0, Ui.fs(57) - 57))   # large text grows upwards, not over the title
	name_l.size = Vector2(W - 220, 70)
	name_l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(name_l)
	var rl := Nilo.rule(Data.god_title(g), 640.0)
	rl.position = Vector2(40, 860 + dy)
	r.add_child(rl)
	# portraits row (scrolls when the catalogue is wider than the screen)
	var sc := ScrollContainer.new()
	sc.position = Vector2(20, 900 + dy)
	sc.size = Vector2(W - 40, 146)
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	r.add_child(sc)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 7)      # six portraits fit whole across the screen
	sc.add_child(row)
	for gid in ids:
		var b := Button.new()
		b.flat = true
		b.custom_minimum_size = Vector2(107, 140)
		b.tooltip_text = Data.god_name(gid)
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		var hd := Nilo.head(gid)
		if hd != null:
			var hi := TextureRect.new()
			hi.texture = hd
			hi.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			hi.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			hi.size = Vector2(107, 130)
			var mul2 := CanvasItemMaterial.new()
			mul2.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
			hi.material = mul2
			hi.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(hi)
		b.modulate.a = 1.0 if gid == g else 0.68
		if gid == g:
			var bar := ColorRect.new()
			bar.color = Color("aa3627")
			bar.position = Vector2(4, 134)
			bar.size = Vector2(99, 6)
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			b.add_child(bar)
		var gid2: String = gid
		b.pressed.connect(func():
			gods_view = gid2
			_show(_build_gods(), false))
		row.add_child(b)
	var desc := Label.new()
	desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if unlocked:
		# every playable god lists its 4 spell names
		var spell_names := []
		for sp in Data.spell_list(g):
			spell_names.append(tr(String(sp.name_key)))
		desc.text = " · ".join(spell_names)
	else:
		desc.text = _unlock_hint(g)
	desc.add_theme_font_override("font", Ui.font("body"))
	desc.add_theme_font_size_override("font_size", Ui.fs(22))
	desc.add_theme_color_override("font_color", Nilo.BROWN)
	desc.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc.position = Vector2(46, 1050 + dy)
	desc.size = Vector2(W - 92, 100)
	desc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.add_child(desc)
	dy += asc_room
	if asc_room > 0.0 and unlocked:
		var dial := AscensionDial.new()
		dial.name = "AscensionDial"
		dial.position = Vector2((W - AscensionDial.SIZE.x) * 0.5, 1004 + dy)
		r.add_child(dial)
		dial.setup(Save.ascension, Save.ascension_unlocked)
		dial.chosen.connect(func(n: int):
			Save.ascension = n
			Save.save_data())
	var label := ""
	var price := int(Data.GOD_PRICE.get(g, 0)) if g in Data.ACTIVE_GOD_IDS and not unlocked else 0
	if price > 0:
		label = tr("BASE_BUY") % StoneUi.group(price)
	elif not unlocked:
		label = tr("GODS_LOCKED_SHORT") if tr("GODS_LOCKED_SHORT") != "GODS_LOCKED_SHORT" else "🔒"
	elif g == selected:
		label = tr("GODS_PLAY_WITH") % Data.god_name(g)
	else:
		label = tr("GODS_SELECT")
	var act := Nilo.ribbon(label, "carnelian" if unlocked else ("gold" if price > 0 and Save.coins >= price else "granite"), Vector2(483, 87), 40, "sun" if price > 0 else "")
	act.position = Vector2((W - 483) * 0.5, 1162 + dy)
	act.name = "GodAction"
	if price > 0:                                # the price in figures of full height: the old-style 0 reads as an "o"
		var tall := FontVariation.new()
		tall.base_font = Ui.font("head")
		tall.opentype_features = {TextServerManager.get_primary_interface().name_to_tag("lnum"): 1}
		act.add_theme_font_override("font", tall)
	act.disabled = not unlocked and (price == 0 or Save.coins < price)
	act.pressed.connect(func():
		if price > 0:
			if Save.buy_god(g):
				Settings.haptic(30, 0.5)
				_show(_build_gods(), false)
				_toast(tr("PILLAR_UNLOCKED_MSG") % Data.god_name(g))
			return
		if g == selected:
			_ask_suspended(false, func():
				_theme_leave(THEME_CONFIRM_FADE)
				play_pressed.emit(selected, false))
		else:
			selected = g
			Save.selected_god = g
			Save.save_data()
			_apply_god()
			_show(_build_gods(), false)
			var again: Button = null
			for ch in screen.get_children():
				if ch is Button:
					again = ch   # arrows first, the action ribbon last
			if again != null:
				again.mouse_filter = Control.MOUSE_FILTER_IGNORE   # the second tap of a double tap on Choose is not Play
				again.create_tween().set_ignore_time_scale(true).tween_callback(again.set_mouse_filter.bind(Control.MOUSE_FILTER_STOP)).set_delay(EventScreen.BLIND))
	r.add_child(act)
	return r


func _unlock_hint(g: String) -> String:
	if not (g in Data.ACTIVE_GOD_IDS):
		return tr("GODS_SOON")
	var price := int(Data.GOD_PRICE.get(g, 0))
	if Save.coins < price:
		return tr("GODS_SHORT") % [Data.god_name(g), StoneUi.group(price), StoneUi.group(price - Save.coins)]
	return tr("GODS_LOCKED") % [Data.god_name(g), StoneUi.group(price)]


# ---------------- journey ----------------

func _build_journey() -> Control:
	# Journey, option A (creator's pick 2026-12-12): the map scrolls upward over its own painting (scripts/ui/journey_map.gd).
	var r := _root()
	var total := 0
	var got := 0
	for st in Journey.stages():
		total += 3
		got += int(Save.journey.get(st.id, 0))
	_stone_header(r, tr("MENU_JOURNEY"), tr("JOURNEY_STARS") % [got, total], "emerald")
	var map := JourneyMap.new().setup(Save.journey, safe_bottom)
	map.position = Vector2(0, 130)
	map.size = Vector2(W, H - 130 + safe_bottom)
	map.stage_chosen.connect(func(sid: String):
		var st: Dictionary = Journey.stage(sid)
		if String(st.get("god", "")) == "":
			_ask_suspended(true, func(): open("duat"))
			return
		var g: String = st.god
		_ask_suspended(true, func(): stage_pressed.emit(sid, g)))
	r.add_child(map)
	r.move_child(map, 0)   # scrolls under the stone header
	return r


func _build_duat() -> Control:
	var r := _root()
	var dc := DuatChoice.new().setup(H, safe_top, safe_bottom)
	dc.name = "DuatChoice"
	dc.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dc.chosen.connect(func(g: String): _theme_set_god(g, THEME_CROSSFADE))
	dc.entered.connect(func(g: String):
		_theme_leave(THEME_CONFIRM_FADE)
		stage_pressed.emit("duat_belly", g))
	dc.closed.connect(func(): back())
	r.add_child(dc)
	return r


# ---------------- achievements ----------------

## Achievements (scripts/ui/ach_page.gd): the three closest to done at the top, then the full record by category.
const ACH_CATS := {
	"score": ["score_endless", "score_daily", "score_total", "gold", "runs", "hours"],
	"chain": ["chain", "chain_mode", "combo", "sequence", "matches"],
	"phase": ["phase", "deep", "cursed", "ascension", "ascension_deep"],
	"blocks": ["blocks", "scales", "cleared"],
	"spells": ["spell", "drawings"],
	"journey": ["stars", "stages"],
	"daily": ["daily_star", "daily_stars", "daily_perfect", "daily_boss", "modifier", "streak", "daily_played"],
	"boss": ["boss", "boss_god", "boss_endless", "boss_clean"],
	"shop": ["shop_visits", "shop_bought", "shop_card"],
}
## The filters, in two lines of five.
const ACH_FILTERS := [["score", "ACH_CAT_SCORE"], ["chain", "ACH_CAT_CHAIN"], ["phase", "ACH_CAT_PHASE"], ["blocks", "ACH_CAT_BLOCKS"],
	["spells", "ACH_CAT_SPELLS"], ["journey", "ACH_CAT_JOURNEY"], ["daily", "ACH_CAT_DAILY"], ["boss", "ACH_CAT_BOSS"],
	["shop", "ACH_CAT_SHOP"], ["other", "ACH_CAT_OTHER"]]


func _build_achievements() -> Control:
	return AchPage.build(self)


func _ach_filtered() -> Array:
	var known: Array = []
	for c in ACH_CATS:
		known.append_array(ACH_CATS[c])
	return Achievements.available_defs().filter(func(d):
		if ach_filter == "other":
			return not (d.family in known)
		return d.family in ACH_CATS.get(ach_filter, []))


# ---------------- altar ----------------

func _build_altar() -> Control:
	# The Altar in carved stone (creator, 2026-12-12: the old text list was "extremamente mal feito"): every relic of the runs
	# as a tablet coloured by rarity, all of them open ("n devia existir cartas trancadas no altar", creator, 2026-12-26), then
	# what the gold buys. Tapping a tablet shows what the relic does.
	var r := _root()
	_stone_header(r, tr("MENU_ALTAR"), tr("MENU_GOLD") % Achievements.group_digits(Save.coins), "lapis")
	var y := 196.0
	var coll := _ink(tr("ALTAR_COLLECTION") % Data.RELICS.size(), 34, "head")
	coll.position = Vector2(28, y)
	coll.size = Vector2(660, 42)
	r.add_child(coll)
	var sc := ScrollContainer.new()
	sc.position = Vector2(0, y + 52)
	sc.size = Vector2(W, H - y - 52 + safe_bottom)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	r.add_child(sc)
	var altar_vb := VBoxContainer.new()
	altar_vb.add_theme_constant_override("separation", 24)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 30)
	pad.add_theme_constant_override("margin_right", 30)
	pad.add_theme_constant_override("margin_top", 6)
	pad.add_theme_constant_override("margin_bottom", 60 + int(safe_bottom))
	pad.add_child(altar_vb)
	sc.add_child(pad)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 52)
	altar_vb.add_child(grid)
	var j := 0
	for rl in Data.RELICS:
		var kind: String = {"common": "sand", "rare": "lapis", "exotic": "emerald", "legendary": "gold"}[rl.rarity]
		var tile := Button.new()
		tile.custom_minimum_size = Vector2(208, 196)
		for st in ["normal", "hover", "focus", "disabled"]:
			tile.add_theme_stylebox_override(st, StoneUi.style(kind, 8))
		tile.add_theme_stylebox_override("pressed", StoneUi.style_pressed(kind, 8))
		var id: String = rl.id
		var icon := DrawBox.new(func(ci: Control):
			ci.draw_circle(Vector2(104, 70), 50.0, Color(0.14, 0.07, 0.03, 0.85))
			Art.draw_relic_icon(ci, Vector2(104, 70), 32.0, id), Vector2(208, 140))
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tile.add_child(icon)
		var nm := StoneUi.engraved(Data.relic_name(id), 20, "head", kind in ["lapis", "emerald"])
		nm.position = Vector2(6, 128)
		nm.size = Vector2(196, 50)
		StoneUi.fit(nm, 190)
		tile.add_child(nm)
		tile.pressed.connect(func():
			Settings.haptic(10, 0.2)
			_toast("%s: %s" % [Data.relic_name(id), Data.relic_desc(id)]))
		grid.add_child(tile)
		StoneUi.drop(tile, 0.35 + mini(j, 8) * 0.05)
		j += 1
	# Unlockable screen transitions (docs/decisions.md §23): Travessia is base; the other 3 cost 20,000 Save.coins each.
	var tr_head := _ink(tr("TRANS_TITLE"), 32, "head")
	tr_head.custom_minimum_size = Vector2(660, 44)
	altar_vb.add_child(tr_head)
	var tr_grid := GridContainer.new()
	tr_grid.columns = 2
	tr_grid.add_theme_constant_override("h_separation", 18)
	tr_grid.add_theme_constant_override("v_separation", 18)
	altar_vb.add_child(tr_grid)
	for td in TransData.ALL:
		var tid: String = String(td.id)
		var owned := Save.has_transition(tid)
		var active := Save.active_transition == tid
		var cost: int = int(td.cost)
		var card := StoneUi.panel("gold" if active else ("lapis" if owned else "sand"), Vector2.ZERO, Vector2(321, 146))
		card.custom_minimum_size = Vector2(321, 146)
		var is_lapis := owned and not active
		var nm := StoneUi.engraved(tr(String(td.name_key)), 24, "head", is_lapis)
		nm.position = Vector2(12, 10)
		nm.size = Vector2(297, 36)
		StoneUi.fit(nm, 290)
		card.add_child(nm)
		var dsc := StoneUi.engraved(tr(String(td.desc_key)), 16, "body", is_lapis)
		dsc.position = Vector2(12, 46)
		dsc.size = Vector2(297, 38)
		dsc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		card.add_child(dsc)
		var act_txt := tr("TRANS_EQUIPPED") if active else (tr("TRANS_EQUIP") if owned else (tr("TRANS_BUY") % Achievements.group_digits(cost)))
		var act_btn := StoneUi.button(act_txt, "sand" if active else ("gold" if owned else "carnelian"), 20)
		act_btn.position = Vector2(16, 90)
		act_btn.size = Vector2(289, 44)
		act_btn.disabled = active or (not owned and Save.coins < cost)
		act_btn.pressed.connect(func():
			if owned:
				Save.set_active_transition(tid)
				Settings.haptic(12, 0.3)
				_cut(func(): _show(_build_altar()))
			elif Save.buy_transition(tid, cost):
				Settings.haptic(30, 0.5)
				_toast(tr("TRANS_UNLOCKED_MSG") % tr(String(td.name_key)))
				_cut(func(): _show(_build_altar())))
		card.add_child(act_btn)
		tr_grid.add_child(card)
	# Unlockable 3D ground bases (docs/decisions.md §26): desert (sand_front.glb) is free; the 6 others cost 5,000 Save.coins each.
	# Modes: all_random (every owned base), enabled_random (owned bases toggled on), fixed (always active).
	var b_head := _ink(tr("BASE_TITLE"), 32, "head")
	b_head.custom_minimum_size = Vector2(660, 44)
	altar_vb.add_child(b_head)
	var mode_row := HBoxContainer.new()
	mode_row.add_theme_constant_override("separation", 10)
	altar_vb.add_child(mode_row)
	for mp in [["all_random", "BASE_MODE_ALL"], ["enabled_random", "BASE_MODE_ENABLED"], ["fixed", "BASE_MODE_FIXED"]]:
		var m_id: String = mp[0]
		var m_on: bool = Save.base_mode == m_id
		var mb := StoneUi.button(tr(mp[1]), "gold" if m_on else "sand", 17)
		mb.custom_minimum_size = Vector2(213, 46)
		mb.disabled = m_on
		mb.pressed.connect(func():
			Save.set_base_mode(m_id)
			Settings.haptic(10, 0.2)
			_altar_again())
		mode_row.add_child(mb)
	var b_grid := GridContainer.new()
	b_grid.columns = 2
	b_grid.add_theme_constant_override("h_separation", 18)
	b_grid.add_theme_constant_override("v_separation", 18)
	altar_vb.add_child(b_grid)
	var base_defs := [
		["desert", "BASE_DESERT", 0],
		["nilo", "BASE_NILO", Save.BASE_UNLOCK_COST],
		["lotus", "BASE_LOTUS", Save.BASE_UNLOCK_COST],
		["basalto", "BASE_BASALTO", Save.BASE_UNLOCK_COST],
		["terra_vermelha", "BASE_TERRA", Save.BASE_UNLOCK_COST],
		["cais", "BASE_CAIS", Save.BASE_UNLOCK_COST],
		["obsidiana", "BASE_OBSIDIANA", Save.BASE_UNLOCK_COST],
	]
	for bd in base_defs:
		var bid: String = String(bd[0])
		var b_name: String = tr(String(bd[1]))
		var b_cost: int = int(bd[2])
		var b_owned: bool = Save.has_base(bid)
		var b_fixed: bool = Save.base_mode == "fixed" and Save.fixed_base == bid
		var b_in_pool: bool = bid in Save.enabled_bases
		var b_card := StoneUi.panel("gold" if b_fixed else ("lapis" if b_owned else "sand"), Vector2.ZERO, Vector2(321, 152))
		b_card.custom_minimum_size = Vector2(321, 152)
		var b_lapis := b_owned and not b_fixed
		var b_nm := StoneUi.engraved(b_name, 22, "head", b_lapis)
		b_nm.position = Vector2(12, 8)
		b_nm.size = Vector2(297, 34)
		StoneUi.fit(b_nm, 290)
		b_card.add_child(b_nm)
		if b_owned:
			var sub_txt := tr("BASE_FREE") if bid == "desert" else (tr("BASE_FIXED_ON") if b_fixed else (tr("BASE_POOL_ON") if b_in_pool else ""))
			if sub_txt != "":
				var b_sub := StoneUi.engraved(sub_txt, 15, "body", b_lapis)
				b_sub.position = Vector2(12, 38)
				b_sub.size = Vector2(297, 22)
				b_card.add_child(b_sub)
			var fix_btn := StoneUi.button(tr("BASE_FIXED_ON") if b_fixed else tr("BASE_FIX"), "sand" if b_fixed else "gold", 17)
			fix_btn.position = Vector2(12, 66)
			fix_btn.size = Vector2(297, 36)
			fix_btn.disabled = b_fixed
			fix_btn.pressed.connect(func():
				Save.set_fixed_base(bid)
				Settings.haptic(12, 0.3)
				_altar_again())
			b_card.add_child(fix_btn)
			var pool_btn := StoneUi.button(tr("BASE_POOL_ON") if b_in_pool else tr("BASE_POOL_OFF"), "lapis" if b_in_pool else "sand", 16)
			pool_btn.position = Vector2(12, 108)
			pool_btn.size = Vector2(297, 34)
			pool_btn.pressed.connect(func():
				Save.toggle_enabled_base(bid, not b_in_pool)
				Settings.haptic(10, 0.2)
				_altar_again())
			b_card.add_child(pool_btn)
		else:
			var buy_btn := StoneUi.button(tr("BASE_BUY") % Achievements.group_digits(b_cost), "carnelian", 20)
			buy_btn.position = Vector2(16, 78)
			buy_btn.size = Vector2(289, 52)
			buy_btn.disabled = Save.coins < b_cost
			buy_btn.pressed.connect(func():
				if Save.buy_base(bid, b_cost):
					Settings.haptic(30, 0.5)
					_altar_again(tr("BASE_UNLOCKED_MSG") % b_name))
			b_card.add_child(buy_btn)
		b_grid.add_child(b_card)
	var p_head := _ink(tr("PILLAR_TITLE"), 32, "head")
	p_head.size = Vector2(660, 44)
	altar_vb.add_child(p_head)
	var p_grid := GridContainer.new()
	p_grid.columns = 2
	p_grid.add_theme_constant_override("h_separation", 18)
	p_grid.add_theme_constant_override("v_separation", 18)
	altar_vb.add_child(p_grid)
	var pillar_defs := [
		["rock", "SET_PILLAR_ROCK", 0],
		["papiro", "SET_PILLAR_PAPIRO", Save.PILLAR_UNLOCK_COST],
		["pilone", "SET_PILLAR_PILONE", Save.PILLAR_UNLOCK_COST],
		["djed", "SET_PILLAR_DJED", Save.PILLAR_UNLOCK_COST],
		["nilometro", "SET_PILLAR_NILOMETRO", Save.PILLAR_UNLOCK_COST],
		["naos", "SET_PILLAR_NAOS", Save.PILLAR_UNLOCK_COST],
		["canopos", "SET_PILLAR_CANOPOS", Save.PILLAR_UNLOCK_COST],
		["anubis", "SET_PILLAR_ANUBIS", Save.PILLAR_UNLOCK_COST],
		["ra", "SET_PILLAR_RA", Save.PILLAR_UNLOCK_COST],
	]
	var cur_pillar := String(Settings.get_value("pillar_style"))
	if not Save.has_pillar(cur_pillar):
		cur_pillar = "rock"
	for pd in pillar_defs:
		var pid: String = String(pd[0])
		var p_name: String = tr(String(pd[1]))
		var p_cost: int = int(pd[2])
		var p_owned: bool = Save.has_pillar(pid)
		var p_active: bool = cur_pillar == pid
		var p_card := StoneUi.panel("gold" if p_active else ("lapis" if p_owned else "sand"), Vector2.ZERO, Vector2(321, 134))
		p_card.custom_minimum_size = Vector2(321, 134)
		var p_lapis := p_owned and not p_active
		var p_nm := StoneUi.engraved(p_name, 22, "head", p_lapis)
		p_nm.position = Vector2(12, 10)
		p_nm.size = Vector2(297, 34)
		StoneUi.fit(p_nm, 290)
		p_card.add_child(p_nm)
		if p_owned:
			var p_sub_txt := tr("BASE_FREE") if pid == "rock" else (tr("PILLAR_ACTIVE") if p_active else "")
			if p_sub_txt != "":
				var p_sub := StoneUi.engraved(p_sub_txt, 15, "body", p_lapis)
				p_sub.position = Vector2(12, 42)
				p_sub.size = Vector2(297, 22)
				p_card.add_child(p_sub)
			var use_btn := StoneUi.button(tr("PILLAR_ACTIVE") if p_active else tr("PILLAR_USE"), "sand" if p_active else "gold", 18)
			use_btn.position = Vector2(12, 74)
			use_btn.size = Vector2(297, 46)
			use_btn.disabled = p_active
			use_btn.pressed.connect(func():
				Settings.set_value("pillar_style", pid)
				Settings.haptic(12, 0.3)
				_altar_again())
			p_card.add_child(use_btn)
		else:
			var p_buy := StoneUi.button(tr("BASE_BUY") % Achievements.group_digits(p_cost), "carnelian", 20)
			p_buy.position = Vector2(16, 70)
			p_buy.size = Vector2(289, 50)
			p_buy.disabled = Save.coins < p_cost
			p_buy.pressed.connect(func():
				if Save.buy_pillar(pid, p_cost):
					Settings.haptic(30, 0.5)
					_altar_again(tr("PILLAR_UNLOCKED_MSG") % p_name))
			p_card.add_child(p_buy)
		p_grid.add_child(p_card)
	return r


## Redraws the Altar where the player was: the bases are at its end, and a tap there must not jump to the top.
## `note` is shown over the new screen, not under it.
func _altar_again(note := "") -> void:
	var bars := screen.find_children("*", "ScrollContainer", true, false)
	var y: int = (bars[0] as ScrollContainer).scroll_vertical if not bars.is_empty() else 0
	_cut(func():
		_show(_build_altar())
		if note != "":
			_toast(note)
		var sc := screen.find_children("*", "ScrollContainer", true, false)[0] as ScrollContainer
		await get_tree().process_frame   # the list has its height only after one layout pass
		if is_instance_valid(sc):
			sc.scroll_vertical = y)


# ---------------- curiosities ----------------

func _build_curiosities() -> Control:
	var r := _root()
	var seen := FactsData.seen_unlocked()
	var avail := FactsData.available_for_save()
	_stone_header(r, tr("CUR_TITLE"), tr("CUR_SEEN_COUNT") % [seen.size(), avail.size()], "lapis")
	var sc := ScrollContainer.new()
	sc.position = Vector2(0, 196)
	sc.size = Vector2(W, H - 196 + safe_bottom)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	r.add_child(sc)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 28)
	pad.add_theme_constant_override("margin_right", 28)
	pad.add_theme_constant_override("margin_top", 10)
	pad.add_theme_constant_override("margin_bottom", 60 + int(safe_bottom))
	sc.add_child(pad)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size.x = W - 56
	vb.add_theme_constant_override("separation", 14)
	pad.add_child(vb)
	if seen.is_empty():
		var empty := StoneUi.engraved(tr("CUR_EMPTY"), 24, "body")
		empty.custom_minimum_size = Vector2(W - 56, 120)
		empty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		vb.add_child(empty)
		return r
	var is_pt := Locale.current.begins_with("pt")
	for entry in seen:
		var tit_txt := String(entry.get("pt_title" if is_pt else "en_title", ""))
		var kind_txt := String(entry.get("pt_kind" if is_pt else "en_kind", ""))
		var b := _curiosity_button(tit_txt, kind_txt)
		var picked: Dictionary = entry
		b.pressed.connect(func():
			var ov := CuriosityOverlay.new()
			ov.setup(picked, Save.active_transition, true)
			ov.back_pressed.connect(func(): ov.queue_free())
			r.add_child(ov))
		vb.add_child(b)
	return r


## One paper of the list. A title that does not fit in one line keeps the first line and its object or place goes below;
## a tale in chapters keeps the tale above and the chapter below (creator's pick B, 2026-12-24).
func _curiosity_button(title: String, kind: String) -> Button:
	const SIDE := 34.0          # paper kept free at each side of the text
	var b := StoneUi.button("%s  ·  %s" % [title, kind], "sand", 21)
	b.custom_minimum_size = Vector2(W - 56, 68)
	var font := b.get_theme_font("font")
	var fsize := b.get_theme_font_size("font_size")
	var room := W - 56.0 - SIDE * 2.0
	if font.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x <= room:
		return b
	var cut := title.find("): ")
	if cut > 0:
		b.text = title.left(cut + 1) + "\n" + title.substr(cut + 3) + "  ·  " + kind
	else:
		b.text = title + "\n" + kind
	b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var box: StyleBox = b.get_theme_stylebox(st).duplicate()
		box.content_margin_left = SIDE
		box.content_margin_right = SIDE
		b.add_theme_stylebox_override(st, box)
	var lines := 0
	for part in b.text.split("\n"):
		lines += ceili(font.get_string_size(part, HORIZONTAL_ALIGNMENT_LEFT, -1, fsize).x / room)
	b.custom_minimum_size.y = maxf(68.0, font.get_height(fsize) * lines + 30.0)
	return b


# ---------------- settings ----------------

## Settings in carved stone (option B, creator's pick 2026-12-11), entering 1.6x faster at his request: the title
## slab drops, each row is a sandstone slab sliding in from alternating sides, sliders are a carved groove with a
## gold knob, choices are lapis buttons.
func _build_settings() -> Control:
	if not _rebuilding:
		UiSfx.play("settings")   # once for the panel; the staggered rows share it
	var r := _root()
	r.theme = StoneUi.theme()
	_stone_header(r, tr("MENU_SETTINGS"))
	var vb := _scroll(r, 200.0, false)
	vb.add_theme_constant_override("separation", 48)
	vb.custom_minimum_size.x = W - 84
	r.ready.connect(func():
		var i := 0
		for c in vb.get_children():
			if c is Control:
				StoneUi.slide(c, 0.25 + mini(i, 12) * 0.06, StoneUi.FAST, -720.0 if i % 2 == 0 else 720.0)
				i += 1, CONNECT_ONE_SHOT)
	_group(vb, "SET_AUDIO")
	_slider(vb, "SET_VOLUME_MASTER", "volume_master")
	_slider(vb, "SET_VOLUME_MUSIC", "volume_music")
	_slider(vb, "SET_VOLUME_SFX", "volume_sfx")
	_toggle(vb, "SET_MUTE", "mute")
	if SETTINGS_SHOW_PENDING:
		_toggle(vb, "SET_KEEP_OTHER_MUSIC", "keep_other_music")
	_action(vb, "SET_ADVANCED_SOUND", func(): open("settings_sound"))
	_group(vb, "SET_GAMEPLAY")
	_slider(vb, "SET_SHAKE", "shake")
	_option(vb, "SET_REDUCE_MOTION", "reduce_motion", [["auto", "SET_FOLLOW_SYSTEM"], ["on", "SET_ON"], ["off", "SET_OFF"]])
	_option(vb, "SET_FLASH_MODE", "flash_mode", [["normal", "SET_FLASH_NORMAL"], ["reduced", "SET_FLASH_REDUCED"], ["off", "SET_FLASH_OFF"]])
	_filter_picker(vb)
	_toggle(vb, "SET_HAPTICS", "haptics")
	_toggle(vb, "SET_COLORBLIND", "colorblind")
	_option(vb, "SET_TEXT_SIZE", "text_size", [[0, "SET_TEXT_NORMAL"], [1, "SET_TEXT_LARGE"], [2, "SET_TEXT_XL"]])
	_option(vb, "SET_NIGHT_COLOR", "night_color", [["purple", "SET_NIGHT_PURPLE"], ["blue", "SET_NIGHT_BLUE"], ["brown", "SET_NIGHT_BROWN"]])
	_toggle(vb, "SET_INFINITE_LOADING", "infinite_loading")
	_group(vb, "SET_PERFORMANCE")
	_option(vb, "SET_FPS", "fps", [[30, "SET_FPS_30"], [60, "SET_FPS_60"]])
	_toggle(vb, "SET_BATTERY", "battery_saver")
	_toggle(vb, "SET_KEEP_AWAKE", "keep_awake")
	_group(vb, "SET_GRAPHICS")
	_option(vb, "SET_GFX_QUALITY", "gfx_quality", [["low", "SET_GFX_LOW"], ["medium", "SET_GFX_MEDIUM"], ["high", "SET_GFX_HIGH"], ["custom", "SET_GFX_CUSTOM"]])
	_option(vb, "SET_RENDER_SCALE", "render_scale", [[0.7, "SET_RS_70"], [0.85, "SET_RS_85"], [1.0, "SET_RS_100"]])
	_toggle(vb, "SET_SHADOWS", "gfx_shadows")
	_toggle(vb, "SET_ANTIALIAS", "gfx_aa")
	_toggle(vb, "SET_GLOW", "gfx_glow")
	_toggle(vb, "SET_AMBIENT_FX", "gfx_ambient")
	_option(vb, "SET_MODEL_DETAIL", "gfx_detail", [["low", "SET_DETAIL_LOW"], ["medium", "SET_GFX_MEDIUM"], ["high", "SET_GFX_HIGH"]])
	var pillar_opts := []
	for pair in [["rock", "SET_PILLAR_ROCK"], ["papiro", "SET_PILLAR_PAPIRO"], ["pilone", "SET_PILLAR_PILONE"], ["djed", "SET_PILLAR_DJED"], ["nilometro", "SET_PILLAR_NILOMETRO"], ["naos", "SET_PILLAR_NAOS"], ["canopos", "SET_PILLAR_CANOPOS"], ["anubis", "SET_PILLAR_ANUBIS"], ["ra", "SET_PILLAR_RA"]]:
		if Save.has_pillar(pair[0]):
			pillar_opts.append(pair)
	_option(vb, "SET_PILLAR_STYLE", "pillar_style", pillar_opts)
	_option(vb, "SET_MAP_STYLE", "map_style", [["deserto", "SET_MAP_DESERTO"], ["nilo", "SET_MAP_NILO"], ["piramide", "SET_MAP_PIRAMIDE"], ["vila", "SET_MAP_VILA"], ["templo", "SET_MAP_TEMPLO"], ["oasis", "SET_MAP_OASIS"]])
	_toggle(vb, "SET_RELIC_ANIM", "relic_anim")
	_group(vb, "SET_LANGUAGE")
	var langs := [["auto", "SET_FOLLOW_SYSTEM"]]
	for l in Locale.SUPPORTED:
		langs.append([l, "@" + Locale.NATIVE_NAMES[l]])
	_option(vb, "SET_LANGUAGE", "language", langs)
	if SETTINGS_SHOW_PENDING:
		_group(vb, "SET_NOTIFICATIONS")
		_toggle(vb, "SET_DAILY_REMINDER", "daily_reminder")
		_note(vb, "SET_PLACEHOLDER_EXPORT")
	_group(vb, "SET_PRIVACY")
	_toggle(vb, "SET_PERSONALIZED_ADS", "personalized_ads")
	if LINKS["privacy"] != "":
		_action(vb, "SET_PRIVACY_POLICY", func(): OS.shell_open(LINKS["privacy"]))
	if LINKS["terms"] != "":
		_action(vb, "SET_TERMS", func(): OS.shell_open(LINKS["terms"]))
	_action(vb, "SET_BACKUP", func():
		var p := Save.export_backup()
		_toast(tr("SET_BACKUP_DONE") % p))
	_action(vb, "SET_RESTORE", func():
		_toast(tr("SET_RESTORE_DONE") if Save.import_backup() else tr("SET_RESTORE_NONE")))
	_note(vb, "SET_CLOUD_PLACEHOLDER")
	_danger(vb, "SET_RESET_PROGRESS", func():
		Save.reset_progress()
		selected = Save.selected_god
		if not (selected in Data.ACTIVE_GOD_IDS) or not Save.is_god_unlocked(selected):
			selected = Data.ACTIVE_GOD_IDS[0]
		_apply_god()
		_toast(tr("SET_RESET_DONE")))
	_danger(vb, "SET_DELETE_DATA", func():
		Save.delete_all_local_data()
		stack.clear()
		selected = "ra"
		_apply_god()
		_cut(func(): _show(_build_title())))
	_group(vb, "SET_SUPPORT")
	_action(vb, "SET_REPLAY_TUTORIAL", func():
		_theme_leave(THEME_CONFIRM_FADE)
		lesson_pressed.emit(selected))
	if LINKS["rate"] != "":
		_action(vb, "SET_RATE", func(): OS.shell_open(LINKS["rate"]))
	if LINKS["contact"] != "":
		_action(vb, "SET_CONTACT", func(): OS.shell_open(LINKS["contact"]))
	_action(vb, "SET_RESTORE_PURCHASES", func(): _toast(tr("SET_NO_PURCHASES")))
	_action(vb, "SET_CREDITS", func(): open("credits"))
	var ver := Ui.label(tr("SET_VERSION") % ProjectSettings.get_setting("application/config/version", "0"), 20, Ui.PAPYRUS_DIM, "num")
	vb.add_child(ver)
	return r


## Advanced sound options (creator, 2026-12-19): every sound heard during a run, grouped, each with its own volume
## slider (0..100%, stored in Settings as "snd_<id>"), plus one slider per character voice (SoundMix.CHARACTER_VOICES),
## and a search field that filters the rows by localized name or group. Master / Music / Effects and Mute all still
## apply on top.
func _build_settings_sound() -> Control:
	if not _rebuilding:
		UiSfx.play("settings")
	var r := _root()
	r.theme = StoneUi.theme()
	_stone_header(r, tr("SET_ADVANCED_SOUND"))
	# Search field pinned above the scroll list (stays visible while the list scrolls).
	var search_box := PanelContainer.new()
	search_box.add_theme_stylebox_override("panel", StoneUi.style("sand", 18))
	search_box.position = Vector2(24, 146)
	search_box.size = Vector2(W - 48, 70)
	search_box.custom_minimum_size = Vector2(W - 48, 70)
	r.add_child(search_box)
	var search := LineEdit.new()
	search.placeholder_text = tr("SET_SND_SEARCH")
	search.clear_button_enabled = true
	search.add_theme_font_override("font", Ui.font("body"))
	search.add_theme_font_size_override("font_size", Ui.fs(26))
	search.add_theme_color_override("font_color", StoneUi.ENGRAVE)
	search.add_theme_color_override("font_placeholder_color", Color(StoneUi.ENGRAVE, 0.5))
	search.add_theme_color_override("caret_color", StoneUi.ENGRAVE)
	search.add_theme_color_override("selection_color", Color(Nilo.PETROL, 0.35))
	for st_name in ["normal", "focus", "read_only"]:
		search.add_theme_stylebox_override(st_name, StyleBoxEmpty.new())
	search.text_changed.connect(_filter_sound_rows)
	search_box.add_child(search)
	var vb := _scroll(r, 268.0, false)
	vb.add_theme_constant_override("separation", 48)
	vb.custom_minimum_size.x = W - 84
	r.ready.connect(func():
		var i := 0
		for c in vb.get_children():
			if c is Control:
				StoneUi.slide(c, 0.25 + mini(i, 12) * 0.06, StoneUi.FAST, -720.0 if i % 2 == 0 else 720.0)
				i += 1, CONNECT_ONE_SHOT)
	_note(vb, "SET_ADVANCED_SOUND_NOTE")
	_snd_rows.clear()
	_snd_groups.clear()
	_snd_empty = null
	for grp in SoundMix.groups():
		var group_text := tr(String(grp["key"]))
		var rule := _group(vb, String(grp["key"]))
		var grp_slabs := []
		for item in grp["items"]:
			var label_text := tr(String(item[1]))
			if item.size() >= 3:
				label_text = label_text % Data.god_name(String(item[2]))
			var slab := _slider_label(vb, label_text, SoundMix.setting(String(item[0])))
			_snd_rows.append({"slab": slab, "hay": _sound_norm(label_text + " " + group_text)})
			grp_slabs.append(slab)
		_snd_groups.append({"rule": rule, "slabs": grp_slabs})
	_snd_empty = _ink(tr("SET_SND_SEARCH_NONE"), 24, "body", Nilo.RULE)
	_snd_empty.visible = false
	vb.add_child(_snd_empty)
	return r


## Lowercase and strip accents so "musica" finds "Música".
func _sound_norm(s: String) -> String:
	var t := s.to_lower()
	for pair in [["á", "a"], ["à", "a"], ["â", "a"], ["ã", "a"], ["ä", "a"], ["é", "e"], ["è", "e"], ["ê", "e"],
		["ë", "e"], ["í", "i"], ["ì", "i"], ["î", "i"], ["ï", "i"], ["ó", "o"], ["ò", "o"], ["ô", "o"], ["õ", "o"],
		["ö", "o"], ["ú", "u"], ["ù", "u"], ["û", "u"], ["ü", "u"], ["ç", "c"]]:
		t = t.replace(pair[0], pair[1])
	return t


## Filters the advanced sound rows: keeps slabs whose label/group contains the query, hides empty group rules and
## shows the "no sounds found" line when nothing matches.
func _filter_sound_rows(q: String) -> void:
	var needle := _sound_norm(q).strip_edges()
	var visible_rows := 0
	for rec in _snd_rows:
		var slab: Control = rec["slab"]
		var hit: bool = needle == "" or String(rec["hay"]).contains(needle)
		slab.visible = hit
		if hit:
			visible_rows += 1
	for rec in _snd_groups:
		var any := false
		for slab in rec["slabs"]:
			if (slab as Control).visible:
				any = true
				break
		(rec["rule"] as Control).visible = any
	if _snd_empty != null:
		_snd_empty.visible = visible_rows == 0 and needle != ""


func _group(vb: VBoxContainer, key: String) -> Control:
	var rule := Nilo.rule(tr(key), W - 84)   # Nilo: the kit's rule title (.rule)
	vb.add_child(rule)
	return rule


## The screen title on a carved slab that drops in (sandstone unless `kind` tints the screen), with a lapis back
## button.
## `sub` (optional) is a second, smaller line cut into the same slab (the Altar shows the player's gold there, so no
## separate gold tablet covers the title: creator, 2026-12-12).
func _stone_header(r: Control, title: String, sub := "", _kind := "sand", _sub_color := Color(0, 0, 0, 0), as_is := false) -> void:
	# Nilo header bar (.top): paper, round back button, title, gold
	var bar := Nilo.header(r, title if as_is else StoneUi.sentence(title), func(): back(), sub)
	Night.hang_moon(bar, func():
		Settings.haptic(12, 0.3)
		Settings.set_value("night_mode", not Night.on()))
	if safe_top > 0.0:
		var strip := Panel.new()
		var sb := StyleBoxTexture.new()
		sb.texture = Nilo.tex("paper.webp")
		sb.modulate_color = Nilo.PAPER.lightened(0.15)
		strip.add_theme_stylebox_override("panel", sb)
		strip.position = Vector2(0, -safe_top)
		strip.size = Vector2(W, safe_top + 1.0)
		r.add_child(strip)


## One setting = one sandstone slab with its name cut into it and the control on the right.
func _row(vb: VBoxContainer, key: String) -> HBoxContainer:
	return _row_label(vb, tr(key))


func _row_label(vb: VBoxContainer, label_text: String) -> HBoxContainer:
	var slab := PanelContainer.new()
	slab.add_theme_stylebox_override("panel", StoneUi.style("sand", 18))
	slab.custom_minimum_size = Vector2(0, 92)
	slab.material = StoneUi.sheen_material(Vector2(W - 84, 92))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var l := StoneUi.engraved(label_text, 26, "head")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	slab.add_child(row)
	vb.add_child(slab)
	return row


func _slider(vb: VBoxContainer, key: String, setting: String) -> void:
	_slider_label(vb, tr(key), setting)


## Slider row with a pre-translated label; returns the slab (so the advanced sound search can hide it).
func _slider_label(vb: VBoxContainer, label_text: String, setting: String) -> Control:
	var row := _row_label(vb, label_text)
	var s := HSlider.new()
	s.min_value = 0.0
	s.max_value = 1.0
	s.step = 0.05
	s.value = float(Settings.get_value(setting))
	s.custom_minimum_size = Vector2(260, 40)
	s.value_changed.connect(func(v):
		UiSfx.control()   # user steps only: the initial value is assigned before this is connected
		Settings.set_value(setting, v))
	row.add_child(s)
	return row.get_parent()


func _toggle(vb: VBoxContainer, key: String, setting: String) -> void:
	var row := _row(vb, key)
	var b := _button(tr("SET_ON") if bool(Settings.get_value(setting)) else tr("SET_OFF"), Vector2(140, 56), 22)
	b.pressed.connect(func():
		UiSfx.control()
		var v := not bool(Settings.get_value(setting))
		Settings.set_value(setting, v)
		b.text = tr("SET_ON") if v else tr("SET_OFF"))
	row.add_child(b)
	_follow_settings(b, func(k): _sync_toggle(k, b, setting))   # a graphics preset flips these switches


## Keeps a widget in step with Settings while it lives; the link goes away with the widget.
func _follow_settings(w: Control, cb: Callable) -> void:
	Settings.changed.connect(cb)
	w.tree_exiting.connect(func():
		if Settings.changed.is_connected(cb):
			Settings.changed.disconnect(cb))


func _sync_toggle(key: String, b: Button, setting: String) -> void:
	if is_instance_valid(b) and (key == setting or key == ""):
		b.text = tr("SET_ON") if bool(Settings.get_value(setting)) else tr("SET_OFF")


func _option(vb: VBoxContainer, key: String, setting: String, choices: Array) -> void:
	var row := _row(vb, key)
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(260, 56)
	for i in choices.size():
		var lbl: String = choices[i][1]
		ob.add_item(lbl.substr(1) if lbl.begins_with("@") else tr(lbl), i)
		if str(choices[i][0]) == str(Settings.get_value(setting)):
			ob.select(i)
	ob.item_selected.connect(func(i):
		UiSfx.control()
		Settings.set_value(setting, choices[i][0]))
	row.add_child(ob)
	_follow_settings(ob, func(k): _sync_option(k, ob, setting, choices))


func _sync_option(key: String, ob: OptionButton, setting: String, choices: Array) -> void:
	if not is_instance_valid(ob) or not (key == setting or key == ""):
		return
	for i in choices.size():
		if str(choices[i][0]) == str(Settings.get_value(setting)):
			ob.select(i)


func _filter_picker(vb: VBoxContainer) -> void:
	var row := _row(vb, "SET_VISUAL_FILTER")
	var unlocked := Save.has_filter(Save.INK_FILTER_ID)
	var ob := OptionButton.new()
	ob.custom_minimum_size = Vector2(260, 56)
	ob.add_item(tr("FILTER_NONE"), 0)
	ob.add_item(tr("FILTER_INK_PAPYRUS") if unlocked else tr("FILTER_LOCKED_CHAIN15"), 1)
	ob.set_item_disabled(1, not unlocked)
	ob.select(1 if unlocked and Save.active_filter == Save.INK_FILTER_ID else 0)
	ob.item_selected.connect(func(i):
		UiSfx.control()
		Save.set_active_filter(Save.INK_FILTER_ID if (i == 1 and Save.has_filter(Save.INK_FILTER_ID)) else "none"))
	row.add_child(ob)


func _action(vb: VBoxContainer, key: String, fn: Callable) -> void:
	var b := _button(tr(key), Vector2(0, 64), 24)
	Elastic.wire(b, "lapis")     # theme slab button of the settings list (band family)
	b.pressed.connect(fn)
	vb.add_child(b)


## Destructive actions need two taps: the first arms the button, the second within 4 s confirms.
func _danger(vb: VBoxContainer, key: String, fn: Callable) -> void:
	var b := _button(tr(key), Vector2(0, 64), 24)
	b.add_theme_stylebox_override("normal", StoneUi.style("carnelian", 12))
	b.add_theme_stylebox_override("hover", StoneUi.style("carnelian", 12))
	b.add_theme_stylebox_override("pressed", StoneUi.style_pressed("carnelian", 12))
	Elastic.wire(b, "carnelian")
	b.pressed.connect(func():
		var now := Time.get_ticks_msec()
		if int(_confirm.get(key, -100000)) > now - 4000:
			_confirm.erase(key)
			fn.call()
		else:
			_confirm[key] = now
			b.text = tr("SET_CONFIRM_AGAIN"))
	vb.add_child(b)


func _note(vb: VBoxContainer, key: String) -> void:
	var l := _ink(tr(key), 22, "body", Nilo.RULE)
	vb.add_child(l)


## The notice of a run that was closed waits for the loading picture to leave the screen.
func _closed_toast() -> void:
	var host = get_parent().get("transition_host") if get_parent() != null else null
	if host != null and host.is_busy():
		create_tween().tween_callback(_closed_toast).set_delay(0.1)
	else:
		_toast(tr("EVENT_CLOSED_TOAST"))


func _toast(text: String) -> void:
	# Nilo toast (kit .toast): dark petrol card with a gold hairline, warm text, at the foot of the screen: as far from the bottom
	# edge as the ribbons of the title, so it lies on the last one whole and never cuts a word in half
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", Nilo.toast_style())
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := Ui.label(text, 24, Color("ffdfa1"), "body")
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(600, 0)
	box.add_child(l)
	add_child(box)
	box.reset_size()
	var foot := TOAST_FOOT
	if stack.is_empty() and not Data.JOURNEY_OPEN:      # over the closed Journey ribbon; a taller one covers the hint of the event too
		foot = 153.0
		if box.size.y > 104.0:
			box.custom_minimum_size.y = 138.0
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			box.reset_size()
	box.position = Vector2((W - box.size.x) * 0.5, safe_top + H - foot - box.size.y)
	Ui.enter(box, 0.0, Vector2(0, 80))
	var tw := box.create_tween()
	tw.tween_interval(maxf(2.3, 0.4 + 0.05 * text.length()))   # time to read it
	tw.tween_property(box, "modulate:a", 0.0, 0.3)
	tw.tween_callback(box.queue_free)


## Text on the paper page (Nilo book screens): brown ink, no outline, wraps.
func _ink(text: String, font_size: int, kind := "body", color := Nilo.BROWN) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.add_theme_font_override("font", Ui.font(kind))
	l.add_theme_font_size_override("font_size", Ui.fs(font_size))
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


# ---------------- credits ----------------

func _build_credits() -> Control:
	var r := _root()
	_header(r, tr("SET_CREDITS"))
	var vb := _scroll(r, 170.0, true)
	Credits.fill(vb, open)
	return r


## The text of one license, opened from the credits ("license:lato"...).
func _build_license(id: String) -> Control:
	var r := _root()
	_stone_header(r, Credits.license_name(self, id), "", "sand", Color(0, 0, 0, 0), true)   # a font keeps its capitals
	Credits.fill_license(_scroll(r, 170.0, true), id)
	return r


# ---------------- quit ----------------

## A new run of a kind that has one suspended asks first (creator, 2026-12-21). Same sheet as the quit question. `more`: a line
## under the note, for a run that costs something.
func _ask_suspended(is_stage: bool, start: Callable, more := "") -> void:
	var d: Dictionary = Save.read_json(Save.stage_run_path() if is_stage else Save.run_path)
	if d.is_empty() or (is_stage and Journey.stage(String(d.get("stage", ""))).is_empty()):
		if is_stage and not d.is_empty():
			Save.clear_run(true)
		start.call()
		return
	if has_node("RunBox"):
		return
	var shade := ColorRect.new()
	shade.name = "RunBox"
	shade.color = Color("160f23b9")
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	var born := Time.get_ticks_msec()
	var behind := screen
	behind.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED   # Tab stays in the question
	shade.tree_exited.connect(func():
		if is_instance_valid(behind):
			behind.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED)
	shade.gui_input.connect(func(ev: InputEvent):
		if ev is InputEventMouseButton and ev.pressed and Time.get_ticks_msec() - born > 400:   # not the second tap of a double tap
			shade.queue_free())
	var sheet := PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", Nilo.modal_style())
	sheet.draw.connect(func(): Nilo.modal_frame(sheet))
	sheet.custom_minimum_size = Vector2(628, 0)
	shade.add_child(sheet)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 20)
	sheet.add_child(vb)
	var q := Ui.label(tr("RUNBOX_ASK_STAGE" if is_stage else "RUNBOX_ASK"), 46, Nilo.BROWN, "head")
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(q)
	var god := String(d.get("god", "ra"))
	var line := HBoxContainer.new()
	line.add_theme_constant_override("separation", 20)
	vb.add_child(line)
	var hd := TextureRect.new()
	hd.texture = Nilo.head(god)
	hd.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hd.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hd.custom_minimum_size = Vector2(107, 124)
	var mul := CanvasItemMaterial.new()
	mul.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
	hd.material = mul
	line.add_child(hd)
	var where := ""
	var points := StoneUi.group(int(d.get("score", 0)))
	if is_stage:
		where = Journey.goal_text(Journey.stage(String(d.stage)))
	else:
		where = tr("BANNER_PHASE") % Achievements.ROMAN[clampi(int(d.get("phase", 1)), 1, Achievements.ROMAN.size()) - 1]
		if bool(d.get("daily", false)):
			var fight: Dictionary = DailyBook.event_in(d)
			where = tr("MENU_DAILY") + " · " + (where if fight.is_empty() or String(fight.boss) == "" else tr("EVENT_KICKER_BOSS"))
			if not fight.is_empty() and String(fight.boss) != "":
				points += " / " + StoneUi.group(int(fight.points))
	where = StoneUi.sentence(where)
	if int(d.get("ascension", 0)) > 0:
		where += " · " + tr("ASC_LEVEL") % int(d.ascension)
	var info := Ui.label("%s · %s\n%s" % [Data.god_name(god), where, tr("RUNBOX_POINTS") % points], 28, Nilo.BROWN, "body")
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	info.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	line.add_child(info)
	var go := Nilo.ribbon(StoneUi.sentence(tr("RUNBOX_CONTINUE")), "lapis", Vector2(540, 87), 38)
	go.pressed.connect(func():
		_theme_leave(THEME_CONFIRM_FADE)
		continue_pressed.emit(d))
	vb.add_child(go)
	var other := Nilo.ribbon(StoneUi.sentence(tr("RUNBOX_NEW")), "carnelian", Vector2(540, 87), 38)
	other.pressed.connect(func():
		shade.queue_free()
		start.call())
	vb.add_child(other)
	var note := Ui.label(tr("RUNBOX_NOTE_STAGE" if is_stage else "RUNBOX_NOTE") + ("" if more == "" else "\n" + more), 22, Nilo.BROWN, "body")
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vb.add_child(note)
	for l in [q, info, note]:
		(l as Label).add_theme_constant_override("outline_size", 0)
		(l as Label).add_theme_constant_override("shadow_offset_y", 0)
		(l as Label).add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0))
	sheet.position = Vector2(46, (H + safe_top) * 0.5 - 300.0)
	sheet.resized.connect(func(): sheet.position.y = (H + safe_top - sheet.size.y) * 0.5, CONNECT_ONE_SHOT)
	Night.dress(sheet)
	Ui.enter(sheet, 0.0, Vector2(0, 60))
	go.call_deferred("grab_focus")


## The very first opening asks which graphics the player wants (creator, 2026-12-31). The same sheet as the quit question; it only
## leaves with an answer, and Settings changes it later. Settings.needs_graphics_question() says when (main.gd).
func ask_graphics() -> void:
	if has_node("GfxBox"):
		return
	var shade := ColorRect.new()
	shade.name = "GfxBox"
	shade.color = Color("160f23b9")
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	var behind := screen
	if behind != null:
		behind.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED
		shade.tree_exited.connect(func():
			if is_instance_valid(behind):
				behind.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED)
	var sheet := PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", Nilo.modal_style())
	sheet.draw.connect(func(): Nilo.modal_frame(sheet))
	sheet.position = Vector2(46, 340 + (H - 1280.0) * 0.5 + safe_top)
	sheet.custom_minimum_size = Vector2(628, 0)
	shade.add_child(sheet)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 22)
	sheet.add_child(vb)
	var q := Ui.label(tr("GFX_ASK"), 46, Nilo.BROWN, "head")
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(q)
	for o in [["low", "SET_GFX_LOW", "lapis"], ["medium", "SET_GFX_MEDIUM", "lapis"], ["high", "SET_GFX_HIGH", "lapis"]]:
		var b := Nilo.ribbon(tr(o[1]), o[2], Vector2(540, 87), 36)
		b.pressed.connect(func():
			Settings.set_value("gfx_quality", o[0])
			Settings.set_value("gfx_asked", true)
			shade.queue_free())
		vb.add_child(b)
	var later := Ui.label(tr("GFX_ASK_LATER"), 26, Nilo.BROWN)
	later.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(later)
	Night.dress(sheet)
	Ui.enter(sheet, 0.0, Vector2(0, 60))


func _quit_confirm() -> void:
	# Nilo (kit screen 17): the title stays under a dark veil, a paper sheet asks; "Stay" holds the first focus
	if has_node("QuitBox"):
		return
	var shade := ColorRect.new()
	shade.name = "QuitBox"
	shade.color = Color("160f23b9")
	shade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(shade)
	var behind := screen
	if behind != null:
		behind.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED   # Tab stays in the question
		shade.tree_exited.connect(func():
			if is_instance_valid(behind):
				behind.focus_behavior_recursive = Control.FOCUS_BEHAVIOR_INHERITED)
	var sheet := PanelContainer.new()
	sheet.add_theme_stylebox_override("panel", Nilo.modal_style())
	sheet.draw.connect(func(): Nilo.modal_frame(sheet))
	sheet.position = Vector2(46, 430 + (H - 1280.0) * 0.5 + safe_top)
	sheet.custom_minimum_size = Vector2(628, 0)
	shade.add_child(sheet)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 22)
	sheet.add_child(vb)
	var q := Ui.label(tr("QUIT_ASK"), 50, Nilo.BROWN, "head")
	q.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	vb.add_child(q)
	var no := Nilo.ribbon(StoneUi.sentence(tr("QUIT_NO")), "lapis", Vector2(540, 87), 40)
	no.pressed.connect(shade.queue_free)
	vb.add_child(no)
	var yes := Nilo.ribbon(StoneUi.sentence(tr("QUIT_YES")), "carnelian", Vector2(540, 87), 40)
	yes.pressed.connect(func(): get_tree().quit())
	vb.add_child(yes)
	Night.dress(sheet)
	Ui.enter(sheet, 0.0, Vector2(0, 60))
	no.call_deferred("grab_focus")
