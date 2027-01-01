class_name Nilo
extends RefCounted
## Nilo redesign (2026-12-18), the approved kit Egistone-Nilo-3D.html scaled from its 432 x 768 frame to the game's
## 720 x 1280 (x 5/3). Palette, paintings, portraits, pictograms and the pieces every screen shares: paper
## background, header bar, round button, ribbon button, circular portrait, rule title, entry row, toast.
## Resources: tools/art/nilo_ui_assets.py. Fonts come through Ui.font() (Cormorant / Barlow / Lato).

const K := 720.0 / 432.0
const BROWN := Color("402433")
const PAPER := Color("fbeed7")
const PETROL := Color("1b5966")
const RED := Color("b64332")
const GOLD := Color("f5bf64")
const CREAM := Color("fff0ca")
const AQUA := Color("64cec4")
const NIGHT := Color("112938")
const HEAD_DARK := Color("122536")
const RULE := Color("8e3924")
const LINE := Color("b38962")
const HUD_LABEL := Color("edc187")
const HUD_TEXT := Color("ffe8bd")
const DIR := "res://assets/ui/nilo/"
## art index of the kit -> catalogue id (all gods in Data.GOD_IDS have art)
const ART_IDS := ["ra", "anubis", "set", "isis", "sobek", "horus"]
const TITLE_BG := {
	"ra": "bg_title.webp",
	"anubis": "bg_title_anubis.jpg",
	"set": "bg_title_set.webp",
}

static var _tex := {}


static func tex(name: String) -> Texture2D:
	if not _tex.has(name):
		_tex[name] = load(DIR + name)
	return _tex[name]


static func icon(name: String) -> Texture2D:
	return tex("icons/%s.svg" % name)


static func title_bg(god_id: String) -> Texture2D:
	return tex(TITLE_BG.get(god_id, "bg_title.webp"))


static func has_art(god_id: String) -> bool:
	return god_id in ART_IDS


static func head(god_id: String) -> Texture2D:
	return tex("head_%s.webp" % god_id) if has_art(god_id) else null


static func full(god_id: String) -> Texture2D:
	return tex("full_%s.webp" % god_id) if has_art(god_id) else null


static func s(px: float) -> float:
	return px * K


## Paper ground of the book screens (gods, altar, achievements, settings, credits).
static func paper_fill(parent: Control) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex("paper.webp")
	t.stretch_mode = TextureRect.STRETCH_TILE
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	t.self_modulate = PAPER.lightened(0.2)
	parent.add_child(t)
	return t


## The kit's dark round button (.round): petrol disc, gold ring, a dark drop below, a cream pictogram.
static func round_button(icon_name: String, d := 72.0) -> Button:
	var b := Button.new()
	b.flat = true
	b.custom_minimum_size = Vector2(d, d)
	b.size = Vector2(d, d)
	b.focus_mode = Control.FOCUS_ALL
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	var ic := icon(icon_name)
	b.draw.connect(func():
		var c := Vector2(d, d) * 0.5
		var down := 2.0 if b.button_pressed or b.is_pressed() else 0.0
		b.draw_circle(c + Vector2(0, 4), d * 0.5, Color("451f20"))
		b.draw_circle(c + Vector2(0, down), d * 0.5, Color("e7b96e"))
		b.draw_circle(c + Vector2(0, down), d * 0.5 - 3.5, Color("183949"))
		if b.has_focus():
			b.draw_arc(c, d * 0.5 + 4.0, 0, TAU, 40, Color(GOLD, 0.9), 2.5, true)
		var isz := d * 0.6
		b.draw_texture_rect(ic, Rect2(c - Vector2(isz, isz) * 0.5 + Vector2(0, down), Vector2(isz, isz)), false, Color("ffe0a4")))
	b.button_down.connect(b.queue_redraw)
	b.button_up.connect(b.queue_redraw)
	b.pressed.connect(func():
		var st := (Engine.get_main_loop() as SceneTree).root.get_node_or_null("Settings")
		if st:
			st.haptic(12, 0.3))
	return b


## Room for the finger behind a button drawn smaller than a finger (44 pt of a 360 pt phone are 88 of our units). The button
## keeps its look and its own taps; what falls beside it is the same tap.
static func touch_area(parent: Control, b: Button, least: Vector2) -> void:
	if b.size.x >= least.x and b.size.y >= least.y:
		return
	var a := Control.new()
	a.size = b.size.max(least)
	a.position = b.position + (b.size - a.size) * 0.5
	a.set_meta("touch_area", true)
	a.gui_input.connect(func(e: InputEvent) -> void:
		if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT and not e.pressed and not b.disabled \
				and b.mouse_filter == Control.MOUSE_FILTER_STOP and Rect2(Vector2.ZERO, a.size).has_point(e.position):
			b.pressed.emit())
	parent.add_child(a)


## A ribbon button (.btn): the torn paper ribbon of the kit in one of its colours, Cormorant label, optional icon.
static func ribbon(text: String, kind := "lapis", size := Vector2(483, 87), font_size := 43, icon_name := "") -> Button:
	var b := StoneUi.button(text, kind, font_size)
	b.custom_minimum_size = size
	b.size = size
	b.add_theme_font_override("font", Ui.font("head"))
	var fc := BROWN if kind in ["sand", "gold"] else CREAM
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)
	b.add_theme_constant_override("outline_size", 0)
	if icon_name != "":
		# icon and label grouped at the centre (the kit's .btn): the Button draws its own text, shifted right by the
		# icon's room; the pictogram sits just left of the text
		var isz := float(font_size) * 0.95
		var gap := 16.0
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
			var sb = b.get_theme_stylebox(st)
			if sb != null and not (sb is StyleBoxEmpty):
				var d: StyleBox = sb.duplicate()
				d.content_margin_left = sb.content_margin_left + isz + gap
				b.add_theme_stylebox_override(st, d)
		var ic := TextureRect.new()
		ic.texture = icon(icon_name)
		ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		ic.size = Vector2(isz, isz)
		ic.modulate = fc
		ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(ic)
		var place := func():
			var f: Font = b.get_theme_font("font")
			var fs := b.get_theme_font_size("font_size")
			var tw := f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var x0 := (b.size.x - (tw + isz + gap)) * 0.5
			ic.position = Vector2(x0, (b.size.y - isz) * 0.5 - 3.0)
		b.resized.connect(place)
		b.ready.connect(place)
		# the icon is part of the elastic surface (scripts/ui/elastic_button.gd), so it no longer bobs on its own:
		# a cancelled drag (release outside) skips Button's button_up and would leave it 3 px low forever
	return b


## Makes the label of a ribbon smaller until it fits `room` px (large text setting on a short ribbon).
static func shrink_label(b: Button, room: float) -> void:
	var f: Font = b.get_theme_font("font")
	var fs := b.get_theme_font_size("font_size")
	while fs > 20 and f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > room:
		fs -= 1
	b.add_theme_font_size_override("font_size", fs)
	b.size = b.custom_minimum_size


## Moves the label of a ribbon and its pictogram to the right together.
static func nudge_label(b: Button, px: float) -> void:
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled", "focus"]:
		var sb := b.get_theme_stylebox(st)
		if sb != null and not (sb is StyleBoxEmpty):
			var d: StyleBox = sb.duplicate()
			d.content_margin_left = maxf(sb.content_margin_left, 0.0) + px * 2.0
			b.add_theme_stylebox_override(st, d)
	b.ready.connect(func():
		for c in b.get_children():
			if c is TextureRect:
				c.position.x += px)


## The kit's small-caps rule title (.rule): Barlow, letter-spaced, rust, a thin line each side.
static func rule(text: String, width := 640.0, color := RULE, font_size := 25) -> Control:
	var f := Ui.font("num")
	var fv := FontVariation.new()
	fv.base_font = f
	fv.spacing_glyph = 5
	var up := text.to_upper()
	var box := Control.new()
	box.custom_minimum_size = Vector2(width, font_size + 10)
	box.size = box.custom_minimum_size
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.draw.connect(func():
		var tw := fv.get_string_size(up, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var x0 := (width - tw) * 0.5
		var y := font_size * 0.92
		box.draw_string(fv, Vector2(x0, y), up, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, color)
		var ly := font_size * 0.6
		box.draw_line(Vector2(x0 - 20 - 87, ly), Vector2(x0 - 20, ly), color, 1.6)
		box.draw_line(Vector2(x0 + tw + 20, ly), Vector2(x0 + tw + 20 + 87, ly), color, 1.6))
	return box


## Header bar of the book screens (.top): paper, a round back button, the title, the player's gold.
static func header(r: Control, title: String, on_back: Callable, sub := "") -> Control:
	var bar := Panel.new()
	var sb := StyleBoxTexture.new()
	sb.texture = tex("paper.webp")
	sb.modulate_color = PAPER.lightened(0.15)
	bar.add_theme_stylebox_override("panel", sb)
	bar.position = Vector2.ZERO
	bar.size = Vector2(720, 130)
	bar.mouse_filter = Control.MOUSE_FILTER_STOP
	r.add_child(bar)
	var line := ColorRect.new()
	line.color = Color("a16947", 0.45)
	line.position = Vector2(0, 128)
	line.size = Vector2(720, 2)
	bar.add_child(line)
	var back := round_button("prev", 72)
	back.position = Vector2(30, 29)
	back.pressed.connect(on_back)
	back.tooltip_text = "back"
	touch_area(bar, back, Vector2(96, 96))
	bar.add_child(back)
	var t := Label.new()
	t.text = title
	t.add_theme_font_override("font", Ui.font("head"))
	t.add_theme_font_size_override("font_size", Ui.fs(57 if sub == "" else 46))
	t.add_theme_color_override("font_color", BROWN)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	t.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	t.position = Vector2(120, 8 if sub == "" else 4)
	t.size = Vector2(380, 114 if sub == "" else 76)
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	StoneUi.fit(t, 380)
	bar.add_child(t)
	if sub != "":
		var st := Label.new()
		st.text = sub
		st.add_theme_font_override("font", Ui.font("num"))
		st.add_theme_font_size_override("font_size", Ui.fs(25))
		st.add_theme_color_override("font_color", RULE)
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		st.position = Vector2(120, 78)
		st.size = Vector2(380, 34)
		st.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bar.add_child(st)
	bar.add_child(coin(Vector2(520, 40), 172))
	return bar


## The player's gold (.coin): a sun pictogram and the balance in Barlow.
static func coin(pos: Vector2, width := 172.0, color := Color("6c361c")) -> Control:
	var hb := HBoxContainer.new()
	hb.position = pos
	hb.custom_minimum_size = Vector2(width, 50)
	hb.size = hb.custom_minimum_size
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.add_theme_constant_override("separation", 10)
	hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var ic := TextureRect.new()
	ic.texture = icon("sun")
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.custom_minimum_size = Vector2(37, 37)
	ic.modulate = color
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(ic)
	var l := Label.new()
	l.text = Achievements.group_digits(Save.coins)
	l.add_theme_font_override("font", Ui.font("num"))
	l.add_theme_font_size_override("font_size", Ui.fs(33))
	l.add_theme_color_override("font_color", color)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hb.add_child(l)
	return hb


## A circular portrait (.portrait): the kit's head art fitted like the HTML (center 69% / 114%), a light ring and a
## dark outer ring.
static func portrait(god_id: String, d := 90.0) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(d, d)
	c.size = c.custom_minimum_size
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var h := head(god_id)
	c.draw.connect(func():
		var ctr := Vector2(d, d) * 0.5
		c.draw_circle(ctr, d * 0.5 + 3.0, Color("834427"))
		c.draw_circle(ctr, d * 0.5, Color("ffd28d"))
		var r := d * 0.5 - 3.0
		c.draw_circle(ctr, r, Color("ffeac6"))
		if h != null:
			var w := 2.0 * r * 1.14
			var hh := w * float(h.get_height()) / float(h.get_width())
			var ox := ctr.x - w * 0.5
			var oy := (ctr.y - r) + (2.0 * r - hh) * 0.69
			var pts := PackedVector2Array()
			var uvs := PackedVector2Array()
			for i in 48:
				var p := ctr + Vector2.from_angle(TAU * i / 48.0) * r
				pts.append(p)
				uvs.append(Vector2((p.x - ox) / w, (p.y - oy) / hh))
			c.draw_colored_polygon(pts, Color.WHITE, uvs, h))
	return c


## Book-screen row (.entry): text on the page with a thin rule below.
static func entry_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0, 0, 0, 0)
	sb.border_color = Color(LINE, 0.45)
	sb.border_width_bottom = 2
	sb.content_margin_top = 18
	sb.content_margin_bottom = 18
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	return sb


## On/off switch (.switch): sand when off, petrol when on.
static func switch_style(on: bool) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("1a5860") if on else Color("e8c598")
	sb.set_corner_radius_all(5)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 8
	sb.content_margin_bottom = 8
	return sb


static func style_switch(b: Button, on: bool) -> void:
	for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		b.add_theme_stylebox_override(st, switch_style(on))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	b.add_theme_font_override("font", Ui.font("num"))
	var fc := Color("fff0cb") if on else Color("592c26")
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, fc)


## The kit's toast (.toast): dark petrol card, gold hairline, warm text.
static func toast_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("172f3b")
	sb.border_color = Color("ebc178")
	sb.set_border_width_all(2)
	sb.shadow_color = Color("29192066")
	sb.shadow_size = 6
	sb.shadow_offset = Vector2(0, 4)
	sb.set_content_margin_all(22)
	return sb


## Modal paper panel (.panel): paper, a rust border and a thin gold rule inside.
static func modal_style() -> StyleBoxTexture:
	var sb := StyleBoxTexture.new()
	sb.texture = tex("paper.webp")
	sb.modulate_color = PAPER.lightened(0.18)
	sb.set_content_margin_all(36)
	return sb


static func modal_frame(ci: Control) -> void:
	var r := Rect2(Vector2.ZERO, ci.size)
	ci.draw_rect(r, Color("75392f"), false, 3.0)
	ci.draw_rect(r.grow(-10), Color("c98f4d"), false, 1.6)


## Footer item of the opening (.bottom button): pictogram over a Barlow label (the Button's own text, pushed below).
static func foot_button(text: String, icon_name: String, size := Vector2(177, 104)) -> Button:
	var b := Button.new()
	b.flat = true
	b.text = text.to_upper()
	b.size = size
	b.custom_minimum_size = size
	var sb := StyleBoxEmpty.new()
	sb.content_margin_top = 58
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		b.add_theme_stylebox_override(st, sb)
	b.add_theme_font_override("font", Ui.font("num"))
	var fs := Ui.fs(25)
	while fs > 14 and Ui.font("num").get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > size.x - 8:
		fs -= 1
	b.add_theme_font_size_override("font_size", fs)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
		b.add_theme_color_override(k, Color("ffe7b1"))
	var ic := TextureRect.new()
	ic.texture = icon(icon_name)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.position = Vector2((size.x - 50) * 0.5, 8)
	ic.size = Vector2(50, 50)
	ic.modulate = Color("ffe7b1")
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(ic)
	return b
