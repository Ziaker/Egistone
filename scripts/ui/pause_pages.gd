extends RefCounted
## What is inside Powers and Settings of the pause, in the hand of the look that opened them (`skin`: pause_plate.gd or pause_ink.gd).
## Powers: how each spell of the run works, the shared rules, the relics. Settings: the ones worth changing in the middle of a run; the
## full list stays in the menu.

const DrawBox := preload("res://scripts/draw_box.gd")
const ROD := preload("res://scripts/fx/pause_rod.gdshader")
const MARK := preload("res://scripts/fx/pause_mark.gdshader")
const OUT := 26.0                             # what is drawn may go this much beyond the column of the text: the marker of a slider at its ends
const SLIDERS := [["SET_VOLUME_MASTER", "volume_master"], ["SET_VOLUME_MUSIC", "volume_music"], ["SET_VOLUME_SFX", "volume_sfx"], ["SET_SHAKE", "shake"]]
const CHOICES := [["SET_FLASH_MODE", "flash_mode", [["normal", "SET_FLASH_NORMAL"], ["reduced", "SET_FLASH_REDUCED"], ["off", "SET_FLASH_OFF"]]],
	["SET_HAPTICS", "haptics", [[true, "SET_ON"], [false, "SET_OFF"]]],
	["SET_GFX_QUALITY", "gfx_quality", [["low", "SET_GFX_LOW"], ["medium", "SET_GFX_MEDIUM"], ["high", "SET_GFX_HIGH"]]]]


static func build(skin, id: String) -> Control:
	var f: Rect2 = skin.FIELD
	var root := Control.new()
	root.name = "Page"
	root.size = Vector2(skin.W, skin.H)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.material = skin.reveal
	var sc := ScrollContainer.new()
	sc.name = "Scroll"
	sc.position = f.position - Vector2(OUT, 0)
	sc.size = f.size + Vector2(OUT * 2.0, 0)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	root.add_child(sc)
	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.size_flags_vertical = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", int(OUT))
	pad.add_theme_constant_override("margin_right", int(OUT))
	sc.add_child(pad)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 0)
	pad.add_child(col)
	_gap(col, 16)
	if id == "powers":
		_powers(skin, col)
		_gap(col, 26)
	else:
		_settings(skin, col)
		_gap(col, 10)
	_track(skin, root, sc)
	for c in root.find_children("*", "CanvasItem", true, false):
		c.use_parent_material = c.material == null and not c is HSlider      # the rod draws itself
	return root


static func _tr(key: String) -> String:
	return String(TranslationServer.translate(key))


static func _gap(col: Control, h: float, grows := false) -> void:
	var g := Control.new()
	g.custom_minimum_size.y = h
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if grows:
		g.size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(g)


static func _text(skin, s: String, px: int, kind: String, color: Color, wraps := true) -> Label:
	var l := Label.new()
	l.text = s
	l.add_theme_font_override("font", skin.face(kind))
	l.add_theme_font_size_override("font_size", Ui.fs(px))
	l.add_theme_color_override("font_color", color)
	l.add_theme_constant_override("line_spacing", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if wraps:
		l.text = skin.tie(s).replace("-", "-\u2060")      # a word with a hyphen is never cut at it
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


## How far the page goes on: a mark beside it, and its edges fade where there is more.
static func _track(skin, root: Control, sc: ScrollContainer) -> void:
	var bar := sc.get_v_scroll_bar()
	var mark := DrawBox.new(func(ci: Control) -> void:
		if bar.max_value > bar.page + 1.0:
			skin.track(ci, clampf(bar.value / (bar.max_value - bar.page), 0.0, 1.0)), Vector2(12, sc.size.y - 48))
	mark.position = Vector2(sc.position.x + sc.size.x - OUT + 8.0, sc.position.y + 16.0)
	root.add_child(mark)
	var rules := sc.find_children("*", "Control", true, false).filter(func(c): return c.has_meta("rule"))
	var seen := func(_v: Variant = null) -> void:
		mark.queue_redraw()
		for c in rules:                      # a rule that has reached the top separates nothing
			c.modulate.a = clampf((c.position.y + c.size.y * 0.5 - bar.value - 26.0) / 22.0, 0.0, 1.0)
		skin.reveal.set_shader_parameter("more", Vector2(clampf(bar.value / 26.0, 0.0, 1.0), clampf((bar.max_value - bar.page - bar.value) / 26.0, 0.0, 1.0)))
	bar.value_changed.connect(seen)
	bar.changed.connect(seen)
	seen.call()


# ---------------- Powers ----------------

static func _powers(skin, col: Control) -> void:
	var game = skin.game
	var n := 0
	for q in game.spells.order:
		var sid := String(q)
		n += 1
		if n > 1:
			_line(skin, col)
		var def: Dictionary = Data.spell_def(sid)
		var lv: int = game.spells.get_level(sid)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 22)
		col.add_child(row)
		var fig := DrawBox.new(skin.figure.bind(sid, n), Vector2(skin.FIGURE, skin.FIGURE + 28.0))
		fig.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(fig)
		var side := VBoxContainer.new()
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.add_theme_constant_override("separation", 5)
		row.add_child(side)
		side.add_child(_text(skin, "%s · %s" % [_tr(def.name_key), _tr("SPELL_LVL") % lv], 31, "head", skin.TEXT))
		side.add_child(_text(skin, _tr("SPELL_HOW_" + sid), 22, "body", skin.SOFT))
		side.add_child(_text(skin, _tr("SPELL_HOW_MAX") if lv >= int(def.max_level) else _tr("SPELL_HOW_NEXT") % _tr("SPELL_NEXT_%s_%d" % [sid, lv + 1]), 21, "body", skin.strong()))
	_gap(col, 26)
	var key: String = {"anubis": "SPELL_HOW_RULES_ANUBIS", "set": "SPELL_HOW_RULES_SET", "horus": "SPELL_HOW_RULES_HORUS", "sobek": "SPELL_HOW_RULES_SOBEK"}.get(game.god_id, "SPELL_HOW_RULES")
	if game.modifiers != null and 3 in game.event_mods:
		key = "SPELL_HOW_RULES_MIX" if game.stage.is_empty() else "SPELL_HOW_RULES_MIX_BOSS"      # a fight has no phases
	var rules := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		rules.add_theme_constant_override("margin_" + side, 26 if side in ["left", "right"] else 22)
	rules.draw.connect(skin.box.bind(rules))
	rules.add_child(_text(skin, _tr(key) % [int(Data.SPELL_SLOWMO_TIME), int(Data.SPELL_FAIL_COOLDOWN), Achievements.group_digits(Data.SPELL_UPGRADE_SCORE_STEP)], 21, "body", skin.SOFT))
	col.add_child(rules)
	if not game.relics.is_empty():
		_relics(skin, col, game.relics)


## The relics of this run, stacked as xN, and the synergies they complete.
static func _relics(skin, col: Control, relics: Array) -> void:
	var many := {}
	for id in relics:
		many[id] = int(many.get(id, 0)) + 1
	_gap(col, 28)
	col.add_child(_text(skin, "%s (%d)" % [_tr("MENU_ALTAR"), relics.size()], 30, "head", skin.TEXT))
	var whole := Data.SYNERGIES.filter(func(s): return s.ids.all(func(id): return id in relics)).map(func(s): return Data.synergy_name(s.id))
	if not whole.is_empty():
		_gap(col, 4)
		col.add_child(_text(skin, _tr("HUD_SYNERGY") + ", ".join(whole), 22, "body", skin.strong()))
	for q in many:
		var id := String(q)
		_line(skin, col, 20.0)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 18)
		col.add_child(row)
		var badge := DrawBox.new(skin.badge.bind(id), Vector2(68, 68))
		badge.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		row.add_child(badge)
		var side := VBoxContainer.new()
		side.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		side.add_theme_constant_override("separation", 3)
		row.add_child(side)
		side.add_child(_text(skin, Data.relic_name(id) + ("  x%d" % many[q] if many[q] > 1 else ""), 26, "head", skin.TEXT))
		side.add_child(_text(skin, Data.relic_desc(id), 21, "body", skin.SOFT))


static func _line(skin, col: Control, h := 34.0) -> void:
	var l := DrawBox.new(skin.line, Vector2(skin.FIELD.size.x, h))
	l.set_meta("rule", true)
	col.add_child(l)


# ---------------- Settings ----------------

static func _settings(skin, col: Control) -> void:
	for i in SLIDERS.size():
		col.add_child(_text(skin, _tr(SLIDERS[i][0]), 30, "head", skin.TEXT, false))
		var rod := Rod.new()
		rod.setup(skin, SLIDERS[i][1], i)
		col.add_child(rod)
		_gap(col, 8, true)
	for i in CHOICES.size():
		var head := HBoxContainer.new()
		col.add_child(head)
		head.add_child(_text(skin, _tr(CHOICES[i][0]), 30, "head", skin.TEXT, false))
		if Ui.fs(100) <= 100:                # with large text the page has no room to spare
			_gap(col, 5)
		var row := Choice.new()
		row.setup(skin, CHOICES[i][1], CHOICES[i][2], i)
		if CHOICES[i][1] == "gfx_quality" and row.chosen < 0:      # set piece by piece in the menu
			var own := _text(skin, _tr("SET_GFX_CUSTOM"), 22, "body", skin.strong(), false)
			own.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			head.add_child(own)
			row.picked.connect(own.hide)
		col.add_child(row)
		if i < CHOICES.size() - 1:
			_gap(col, 8, true)


## A slider with the drawing of the look: the slider itself is there, with nothing drawn. Both go beyond the column by the room of the marker,
## so that the ends of the drawing line up with the text.
class Rod extends Control:
	var face: ColorRect
	var bar: HSlider
	var m: ShaderMaterial
	var shown := 0.0
	var wait := 0.0
	var pace := 6.0                      # the first time it fills slowly
	var held := false
	var hot := 0.0

	func setup(skin, key: String, i: int) -> void:
		custom_minimum_size = Vector2(0, 54)
		mouse_filter = MOUSE_FILTER_IGNORE
		m = skin.mat(ROD, {"look": skin.LOOK, "edge": skin.ROD_EDGE, "accent": skin.accent(), "k": 0.0, "y0": skin.FIELD.position.y + 60.0 + i * 118.0})
		face = ColorRect.new()
		face.material = m
		face.mouse_filter = MOUSE_FILTER_IGNORE
		add_child(face)
		face.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		face.offset_left = -skin.ROD_EDGE
		face.offset_right = skin.ROD_EDGE
		wait = 0.55 + i * 0.06
		bar = HSlider.new()
		bar.name = key
		bar.min_value = 0.0
		bar.max_value = 1.0
		bar.step = 0.05
		bar.scrollable = false
		bar.focus_mode = FOCUS_NONE
		for st in ["slider", "grabber_area", "grabber_area_highlight"]:
			bar.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		var none := ImageTexture.create_from_image(Image.create_empty(int(skin.ROD_EDGE) * 2, 4, false, Image.FORMAT_RGBA8))
		for st in ["grabber", "grabber_highlight", "grabber_disabled"]:
			bar.add_theme_icon_override(st, none)
		bar.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		bar.set_value_no_signal(float(Settings.get_value(key)))
		bar.value_changed.connect(func(v: float) -> void:
			UiSfx.control()
			Settings.set_value(key, v))
		bar.drag_started.connect(func() -> void:
			held = true
			wait = 0.0
			pace = 30.0)
		bar.drag_ended.connect(func(_c: bool) -> void: held = false)
		face.add_child(bar)
		if skin.still:
			wait = 0.0
			shown = bar.value

	func _process(dt: float) -> void:
		wait -= dt
		if wait <= 0.0:
			shown = lerpf(shown, bar.value, 1.0 - exp(-dt * pace))
		hot = move_toward(hot, 1.0 if held else 0.0, dt * 8.0)
		m.set_shader_parameter("size", face.size)
		m.set_shader_parameter("v", shown)
		m.set_shader_parameter("hot", hot)

	func settle() -> void:
		wait = 0.0
		shown = bar.value


## Two or three words side by side; the one that is on carries the colour.
class Choice extends HBoxContainer:
	signal picked

	var chosen := -1
	var marks: Array = []

	func setup(skin, key: String, options: Array, i: int) -> void:
		name = key
		add_theme_constant_override("separation", 0)
		for j in options.size():
			if str(options[j][0]) == str(Settings.get_value(key)):
				chosen = j
		for j in options.size():
			var said := String(TranslationServer.translate(options[j][1]))
			var cell := Control.new()
			cell.size_flags_horizontal = SIZE_EXPAND_FILL
			cell.custom_minimum_size.y = Ui.fs(36) + 30.0
			cell.mouse_filter = MOUSE_FILTER_IGNORE
			add_child(cell)
			var mark := Mark.new()
			mark.setup(skin, Vector2(j * 211.0, i * 173.0), j == chosen)
			cell.add_child(mark)
			marks.append(mark)
			var b := Button.new()
			b.name = str(options[j][0])
			b.flat = true
			b.focus_mode = FOCUS_NONE
			b.text = said.get_slice(" (", 0)
			b.add_theme_font_override("font", skin.face("head", 1))
			b.add_theme_font_size_override("font_size", Ui.fs(29))
			for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
				b.add_theme_color_override(st, skin.TEXT)
			for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
				b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
			b.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
			cell.add_child(b)
			if " (" in said:                 # what the choice is for goes under it, smaller
				var note := Label.new()
				note.text = "(" + said.get_slice(" (", 1)
				note.add_theme_font_override("font", skin.face("num", 1))
				note.add_theme_font_size_override("font_size", Ui.fs(20))
				note.add_theme_color_override("font_color", skin.SOFT)
				note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				note.mouse_filter = MOUSE_FILTER_IGNORE
				note.set_anchors_and_offsets_preset(PRESET_BOTTOM_WIDE)
				note.offset_top = -Ui.fs(20) * 1.2 + 4.0
				note.offset_bottom = 4.0
				cell.add_child(note)
			b.gui_input.connect(func(ev: InputEvent) -> void:
				if ev is InputEventMouseButton and ev.pressed:
					mark.from = clampf(ev.position.x / maxf(1.0, b.size.x), 0.0, 1.0))
			b.pressed.connect(func() -> void:
				if j == chosen:
					return
				UiSfx.control()
				chosen = j
				for q in marks.size():
					marks[q].on = q == j
				Settings.set_value(key, options[j][0])
				picked.emit())


class Mark extends ColorRect:
	var m: ShaderMaterial
	var on := false
	var from := 0.5
	var grow := 0.0
	var fade := 1.0

	func setup(skin, seed_at: Vector2, is_on: bool) -> void:
		on = is_on
		grow = 1.0 if is_on else 0.0
		fade = 1.0 if is_on else 0.0
		mouse_filter = MOUSE_FILTER_IGNORE
		m = skin.mat(MARK, {"look": skin.LOOK, "accent": skin.accent(), "seed": seed_at, "k": 0.0})
		material = m
		set_anchors_and_offsets_preset(PRESET_FULL_RECT)

	func _process(dt: float) -> void:
		if on:
			if fade < 1.0 and grow >= 1.0:
				grow = 0.0               # it was drying: a new coat
			fade = 1.0
			grow = move_toward(grow, 1.0, dt * 4.0)
		else:
			fade = move_toward(fade, 0.0, dt * 5.0)
			if fade <= 0.0:
				grow = 0.0
		m.set_shader_parameter("size", size)
		m.set_shader_parameter("grow", 1.0 - (1.0 - grow) * (1.0 - grow))
		m.set_shader_parameter("from", from)
		m.set_shader_parameter("fade", fade)
