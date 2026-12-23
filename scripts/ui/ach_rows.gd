extends Control
## The record of achievements (menu.gd): hundreds of sandstone rows, of which only the ones on the screen exist. The control is
## as tall as the whole list; a handful of slabs move along with the scroll and take the text of the row they stand on, so the
## list opens and scrolls the same with 40 rows or 888.

const ROW_H := 86.0
const PITCH := 112.0           # room for each slab's extruded side and shadow
const SPARE := 1               # rows ready above and below the view

var defs: Array = []
var _scroll: ScrollContainer
var _rows: Array = []          # {node, title, desc, reward, i}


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
	t.position = Vector2(20, 6)
	t.size = Vector2(450, 36)
	node.add_child(t)
	var ds := StoneUi.engraved("", 19, "body")
	ds.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	ds.position = Vector2(20, 42)
	ds.size = Vector2(450, 30)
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
	add_child(node)
	StoneUi.slide(node, 0.6 + mini(n, 6) * 0.05, 1.0, -720.0 if n % 2 == 0 else 720.0)
	return {"node": node, "title": t, "desc": ds, "reward": rw, "i": -1}


func _write(row: Dictionary, d: Dictionary) -> void:
	row.node.self_modulate = Color.WHITE if Achievements.is_unlocked(d.id) else Color(0.78, 0.74, 0.7)
	_line(row.title, Achievements.title(d), 24)
	_line(row.desc, Achievements.description(d), 19)
	row.reward.text = tr("ACH_REWARD") % int(d.reward)


func _line(l: Label, text: String, font_size: int) -> void:
	l.text = text
	l.add_theme_font_size_override("font_size", Ui.fs(font_size))
	StoneUi.fit(l, 450)
	l.size.x = 450.0
