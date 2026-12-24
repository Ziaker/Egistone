extends Control
## The record of achievements (menu.gd): hundreds of sandstone rows, of which only the ones on the screen exist. The control is
## as tall as the whole list; a handful of slabs move along with the scroll and take the text of the row they stand on, so the
## list opens and scrolls the same with 40 rows or 888.

const ROW_H := 86.0
const PITCH := 112.0           # room for each slab's extruded side and shadow
const SPARE := 1               # rows ready above and below the view
const TAG := 70.0              # the torn coloured end of a locked row
const TEXT_W := 420.0
const Night = preload("res://scripts/ui/night.gd")
const DAY := ["gold", "coral", "carnelian", "plum", "indigo", "lapis"]      # the ribbons, noon to night

var defs: Array = []
var _scroll: ScrollContainer
var _rows: Array = []          # {node, tag, title, desc, reward, i}


func setup(p_defs: Array, p_scroll: ScrollContainer) -> void:
	defs = p_defs
	_scroll = p_scroll
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(0, maxf(0.0, defs.size() * PITCH))
	_scroll.get_v_scroll_bar().value_changed.connect(func(_v): refresh())
	_scroll.resized.connect(refresh)
	resized.connect(refresh)
	refresh()


## Puts a slab under every row in view. A slab that is already on its row is not touched.
func refresh() -> void:
	var need := mini(defs.size(), ceili(_scroll.size.y / PITCH) + 1 + 2 * SPARE)
	while _rows.size() < need:
		_rows.append(_new_row(_rows.size()))
	if _rows.is_empty():
		return
	var first := clampi(floori(_scroll.scroll_vertical / PITCH) - SPARE, 0, maxi(0, defs.size() - _rows.size()))
	for i in range(first, mini(defs.size(), first + _rows.size())):
		var row: Dictionary = _rows[i % _rows.size()]
		row.node.size.x = size.x
		if row.i != i:
			row.i = i
			row.node.position.y = i * PITCH
			_write(row, defs[i])


## The defs whose slabs exist now, top to bottom (tests).
func shown() -> Array:
	var ids := _rows.filter(func(r): return r.i >= 0).map(func(r): return r.i)
	ids.sort()
	return ids.map(func(i): return defs[i])


func _new_row(n: int) -> Dictionary:
	var node := Panel.new()
	node.add_theme_stylebox_override("panel", StoneUi.style("sand"))
	node.size = Vector2(size.x, ROW_H)
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var t := StoneUi.engraved("", 24, "head")
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	t.position = Vector2(TAG + 20.0, 6)
	t.size = Vector2(TEXT_W, 36)
	node.add_child(t)
	var ds := StoneUi.engraved("", 19, "body")
	ds.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	ds.position = Vector2(TAG + 20.0, 42)
	ds.size = Vector2(TEXT_W, 30)
	node.add_child(ds)
	# the reward, written plainly: "+X ouro" (creator, 2026-12-12: no gold block, no coin)
	var rw := StoneUi.engraved("", 26, "num")
	rw.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	rw.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	node.add_child(rw)
	rw.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE)
	rw.offset_left = -150.0
	rw.offset_right = -22.0
	rw.offset_bottom = -12.0
	var tag := TextureRect.new()
	tag.position = Vector2(-4, -4)         # the slabs are drawn 4 px beyond their rect
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	node.add_child(tag)
	add_child(node)
	StoneUi.slide(node, 0.6 + mini(n, 6) * 0.05, 1.0, -720.0 if n % 2 == 0 else 720.0)
	return {"node": node, "tag": tag, "title": t, "desc": ds, "reward": rw, "i": -1}


func _write(row: Dictionary, d: Dictionary) -> void:
	# the colour climbs with the level; a locked one shows it only on its tag (scripts/ui/ach_page.gd)
	var on: bool = Achievements.is_unlocked(d.id)
	var kind: String = kind_of(d)
	var ground: String = kind if on else Night.kind("sand")
	var ink := StoneUi.ink_for(kind)
	row.node.add_theme_stylebox_override("panel", StoneUi.style(ground))
	row.node.self_modulate = Color.WHITE if on else Color(0.86, 0.82, 0.77)
	row.tag.texture = null if on else StoneUi.tex("tag_" + kind)
	row.tag.set_meta("light_ground", true if ink == StoneUi.ENGRAVE else null)      # null takes the mark away (night.gd)
	for c in row.tag.get_children():
		c.free()
	pictogram(row.tag, d, Vector2(19, 25), 42.0, ink if on else Color(ink, 0.75))
	for l in [row.title, row.desc, row.reward]:
		l.add_theme_color_override("font_color", StoneUi.ink_for(ground))
	_line(row.title, Achievements.title(d), 24)
	_line(row.desc, Achievements.description(d), 19)
	row.reward.text = tr("ACH_REWARD") % int(d.reward)


## The ribbon of an achievement: its place among the levels of the same feat.
static func kind_of(d: Dictionary) -> String:
	var last := 1
	for o in Achievements._by_stat[d.stat]:      # two feats may count the same thing (the third star of the day)
		if o.family == d.family:
			last = maxi(last, o.tier)
	return DAY[clampi(int(float(d.tier - 1) / maxf(1.0, last) * DAY.size()), 0, DAY.size() - 1)]


static func glyph(d: Dictionary) -> String:
	var f: String = d.family
	if f.begins_with("score") or f.begins_with("daily") or f in ["gold", "runs", "streak", "hours", "modifier"]:
		return "sun"
	if f.begins_with("chain") or f.begins_with("boss") or f in ["phase", "deep", "cursed", "sequence"]:
		return "ankh"
	if f in ["combo", "blocks", "matches", "cleared"]:
		return "scarab"
	if f in ["stars", "stages", "ascension", "ascension_deep"]:
		return "pyramid"
	if f in ["scales", "spell", "drawings", "known", "curiosities"]:
		return "eye"
	return "lotus"


static func pictogram(parent: Control, d: Dictionary, pos: Vector2, s: float, col: Color) -> void:
	var g := TextureRect.new()
	g.texture = StoneUi.tex("glyph_" + glyph(d))
	g.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	g.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	g.position = pos
	g.size = Vector2(s, s)
	g.modulate = col
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(g)


func _line(l: Label, text: String, font_size: int) -> void:
	l.text = text
	l.add_theme_font_size_override("font_size", Ui.fs(font_size))
	StoneUi.fit(l, TEXT_W)
	l.size.x = TEXT_W
