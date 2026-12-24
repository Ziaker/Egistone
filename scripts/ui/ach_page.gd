extends RefCounted
## The achievements page (creator, 2026-12-23: "o espaçamento disso me distrai negativamente, inclusive eu queria mais diversidade
## de cores", then "Opção B das cores"). One rhythm of gaps, measured from the real height of the text, and a colour that climbs with
## the level of the achievement, from noon to night. A locked one keeps the colour only on the torn tag at its left.

const Archive = preload("res://scripts/ui/archive.gd")
const Night = preload("res://scripts/ui/night.gd")
const Rows = preload("res://scripts/ui/ach_rows.gd")
const LEFT := 28.0
const TABS_END := 200.0        # the tags and their shadow
const GAP_SECTION := 30.0      # before a heading
const GAP_HEAD := 12.0         # from a heading to what it names
const SLAB_FOOT := 26.0        # shadow under a slab
const CAST := Color(0.27, 0.09, 0.16, 0.34)      # the shadow every paper of the game casts (Archive.CAST)
const CAST_NIGHT := Color(0.02, 0.03, 0.06, 0.5)

static var _faces := {}


static func build(menu) -> Control:
	var r: Control = menu._root()
	var all: int = Achievements.available_defs().size()
	menu._stone_header(r, menu.tr("MENU_ACHIEVEMENTS"), "%d / %d" % [Achievements.unlocked_count(), all], "gold")
	Archive.hang_tabs(menu, r, "achievements")
	if not menu.ach_filter in menu.ACH_CATS and menu.ach_filter != "other":
		menu.ach_filter = "score"
	var y := TABS_END + GAP_SECTION * 0.5
	if Achievements.unlocked_count() < all:      # nothing is "almost there" once everything is done
		y = _heading(menu, r, menu.tr("ACH_NEAR"), y)
		var near: Array = Achievements.closest(3)
		for i in near.size():
			_near(menu, r, near[i], y, i)
			y += 92.0 + _more() + SLAB_FOOT
		if near.is_empty():
			var none: Label = menu._ink(menu.tr("ACH_NEAR_NONE"), 22, "body")
			var h := _height(none, 660.0)
			none.position = Vector2(LEFT, y)
			none.size = Vector2(660, h)
			r.add_child(none)
			y += h + GAP_SECTION
		else:
			y += GAP_SECTION - SLAB_FOOT
	var list: Array = menu._ach_filtered()
	var got: int = list.filter(func(d): return Achievements.is_unlocked(d.id)).size()
	y = _heading(menu, r, menu.tr("ACH_RECORD"), y, "%d / %d" % [got, list.size()])
	y = _filters(menu, r, y) + GAP_SECTION
	menu.ach_list = menu._scroll(r, y)
	var sc: ScrollContainer = menu.ach_list.get_parent()
	sc.size.y = menu.H - y + menu.safe_bottom      # the list runs off the screen, not into an empty strip
	_bar(sc.get_v_scroll_bar())
	var rows := Rows.new()
	menu.ach_list.add_child(rows)
	rows.setup(list, sc)
	rows.custom_minimum_size.y += 40.0 + menu.safe_bottom
	return r


static func _height(l: Label, w: float) -> float:
	return l.get_theme_font("font").get_multiline_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, w, l.get_theme_font_size("font_size")).y


## The room a larger text asks of a slab.
static func _more() -> float:
	return (Ui.fs(26) - 26) * 1.6


## A heading (and its count on the right). Returns where the next thing starts.
static func _heading(menu, r: Control, text: String, y: float, count := "") -> float:
	var l: Label = menu._ink(text, 34, "head")
	var h := _height(l, 480.0)
	l.position = Vector2(LEFT, y)
	l.size = Vector2(480, h)
	r.add_child(l)
	if count != "":
		var n: Label = menu._ink(count, 26, "num")
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		n.position = Vector2(512, y)
		n.size = Vector2(180, h)
		r.add_child(n)
	return y + h + GAP_HEAD


## One of the three closest to done.
static func _near(menu, r: Control, d: Dictionary, y: float, i: int) -> void:
	var kind := Rows.kind_of(d)
	var p := StoneUi.panel(kind, Vector2(24, y), Vector2(672, 92 + _more()))
	r.add_child(p)
	var c := StoneUi.ink_for(kind)
	Rows.pictogram(p, d, Vector2(20, 20 + _more() * 0.5), 52.0, c)
	var t := StoneUi.engraved(Achievements.title(d), 26, "head")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.position = Vector2(88, 8)
	t.size = Vector2(560, 40 + _more() * 0.5)
	StoneUi.fit(t, 560)
	var k := clampf(Achievements.progress(d), 0.0, 1.0)
	var low := 48 + _more() * 0.6
	var track := ColorRect.new()
	track.color = Color(c, 0.3)
	track.position = Vector2(88, low + 12)
	track.size = Vector2(360, 12)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(track)
	var fill := ColorRect.new()
	fill.color = c
	fill.size = Vector2(360.0 * k, 12)
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	track.add_child(fill)
	var pct := StoneUi.engraved("%d%%" % int(k * 100.0), 24, "num")
	pct.position = Vector2(456, low)
	pct.size = Vector2(76, 36)
	var gw := StoneUi.engraved(menu.tr("ACH_REWARD") % int(d.reward), 24, "num")
	gw.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	gw.position = Vector2(532, low)
	gw.size = Vector2(118, 36)
	for l in [t, pct, gw]:
		l.add_theme_color_override("font_color", c)
		p.add_child(l)
	StoneUi.drop(p, 0.25 + i * 0.08)


## Only the paper of a ribbon, without the shadow the slab casts far below: the filters stand close to each other.
static func _face(kind: String, down := 0) -> StyleBoxTexture:
	var key := "%s_%d" % [kind, down]
	if not _faces.has(key):
		var s := StyleBoxTexture.new()
		s.texture = StoneUi.tex("slab_" + kind)
		s.region_rect = Rect2(0, 0, 408, 208)
		for side in 4:
			s.set_texture_margin(side, 22)
			s.set_expand_margin(side, 4)
			s.set_content_margin(side, 8)
		s.expand_margin_top -= down
		s.expand_margin_bottom += down
		s.content_margin_top += down
		s.content_margin_bottom = 12 - down      # the face is seen above its shadow: the text stands a little high
		_faces[key] = s
	return _faces[key]


## The ten filters, in two lines of five. Returns where they end.
static func _filters(menu, r: Control, y: float) -> float:
	for i in menu.ACH_FILTERS.size():
		var key: String = menu.ACH_FILTERS[i][0]
		var kind := "lapis" if menu.ach_filter == key else "sand"
		var rect := Rect2(24 + i % 5 * 136, y + i / 5 * 68, 128, 52)
		var cast := Panel.new()
		var cb: StyleBoxTexture = _face("sand").duplicate()
		cb.modulate_color = CAST_NIGHT if Night.on() else CAST
		cast.add_theme_stylebox_override("panel", cb)
		cast.position = rect.position + Vector2(2, 6)
		cast.size = rect.size
		cast.mouse_filter = Control.MOUSE_FILTER_IGNORE
		cast.set_meta("cast", true)
		r.add_child(cast)
		StoneUi.drop(cast, 0.5 + i * 0.03)
		var b := StoneUi.button(menu.tr(menu.ACH_FILTERS[i][1]), kind, 22)
		for st in ["normal", "hover", "disabled"]:
			b.add_theme_stylebox_override(st, _face(kind))
		for st in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, _face(kind, 3))
		b.position = rect.position
		b.size = rect.size
		menu._fit_button(b, "head", 112.0)
		b.pressed.connect(func():
			menu.ach_filter = key
			menu._show(menu._build_achievements(), false))
		r.add_child(b)
		StoneUi.drop(b, 0.5 + i * 0.03)
	return y + 68 + 52


## The bar of the list in the ink of the page.
static func _bar(bar: ScrollBar) -> void:
	for st in [["scroll", Color(Nilo.LINE, 0.35)], ["grabber", Nilo.RULE], ["grabber_highlight", Nilo.RULE], ["grabber_pressed", Nilo.RULE]]:
		var b := StyleBoxFlat.new()
		b.bg_color = st[1]
		b.content_margin_left = 4
		b.content_margin_right = 4
		bar.add_theme_stylebox_override(st[0], b)
