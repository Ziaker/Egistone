class_name ResultsAchievements
extends Control
## Run-summary achievements (creator, 2026-12-19): in the results slab, right below the record line
## ("New record!"), a compact gold ribbon deck shows the first achievement won in the run with its tier seal,
## a second ribbon peeking behind when there are more, and an animated bouncing down-arrow. Pressing the arrow
## opens a scrollable stone panel listing every achievement of that run as gold ribbons: tier seal in carmine,
## "ACHIEVEMENT · +N gold · Level X" overline, title, swallow-tail ribbon ends. Press the arrow again (it flips
## up) or the close arrow on the panel to collapse.
##
## game_3d._show_results() adds it as a child of the slab (608x440) and calls setup(run_achievements, results).
## The run unlocks themselves are routed by game_3d._on_achievement(): in-game toasts while playing, ribbons
## here after a free run ends (game_3d no longer toasts achievements over the summary).

const SLAB_W := 608.0
const SLAB_H := 440.0
const RIBBON_W := 474.0
const RIBBON_H := 46.0
const LIST_RIBBON_W := 500.0
const LIST_RIBBON_H := 60.0
const PANEL_POS := Vector2(56.0, 566.0)
const PANEL_SIZE := Vector2(608.0, 296.0)
const GOLD_HI := Color("ffe6a8")
const GOLD_MID := Color("f0c069")
const GOLD_LO := Color("cf943e")
const INK := Color("3a1d12")
const INK_SOFT := Color("6b3d17")
const CREAM := Color("fff0ca")
const SEAL_RED := Color("a8341f")


# Autoload accessors usable from the inner classes (autoload identifiers do not resolve there).
static func _autoload(n: String) -> Node:
	var tree := Engine.get_main_loop() as SceneTree
	if tree == null or tree.root == null:
		return null
	return tree.root.get_node_or_null(n)


static func reduce_motion_on() -> bool:
	var st := _autoload("Settings")
	return st != null and st.reduce_motion()


static func roman_for(tier: int) -> String:
	var ach := _autoload("Achievements")
	if ach == null:
		return str(tier)
	var rom: Array = ach.ROMAN
	return String(rom[clampi(tier - 1, 0, rom.size() - 1)])


static func ach_title(def: Dictionary) -> String:
	var ach := _autoload("Achievements")
	return String(ach.title(def)) if ach != null else String(def.get("id", ""))


var defs: Array = []
var panel_at := PANEL_POS       # where the list opens, on the results root
var _results_root: Control
var _front: Ribbon
var _back: Ribbon
var _arrow: ArrowButton
var _count_lbl: Label
var _panel: Panel
var _scroll: ScrollContainer
var _list: VBoxContainer
var _catch: ScrollCatch
var _thumb: ScrollThumb
var _panel_open := false
var _closing := false
var _tw: Tween


## One gold ribbon: swallow-tail ends, sheen and halftone underside on the face, carmine tier seal (Roman
## numeral; a star for secret achievements), title and reward. `compact` = single-line deck ribbon below the
## record line; otherwise the two-line panel ribbon.
class Ribbon extends Control:
	var def: Dictionary = {}
	var compact := true
	var title_text := ""
	var level_text := ""
	var hidden_flag := false
	var reward_v := 10

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	static func _fit_size(f: Font, text: String, size: int, max_w: float, min_size: int) -> int:
		var sz := size
		while sz > min_size and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > max_w:
			sz -= 1
		return sz

	func _draw() -> void:
		var w := size.x
		var h := size.y
		var notch := h * 0.34
		var poly := PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w - notch, h * 0.5), Vector2(w, h),
			Vector2(0, h), Vector2(notch, h * 0.5)])
		# drop shadow
		var sh := PackedVector2Array()
		for p in poly:
			sh.append(p + Vector2(4.0, 5.0))
		draw_colored_polygon(sh, Color(0.08, 0.04, 0.02, 0.28))
		# gold face
		draw_colored_polygon(poly, GOLD_MID)
		var sx0 := notch + 3.0
		var sw := w - notch * 2.0 - 6.0
		draw_rect(Rect2(sx0, 2.0, sw, h * 0.30), Color(1.0, 0.95, 0.80, 0.42), true)
		draw_rect(Rect2(sx0, h * 0.74, sw, h * 0.235), Color(0.55, 0.30, 0.10, 0.22), true)
		# halftone underside dots (inside the safe rectangle between the notches)
		var gy := h * 0.76
		while gy < h - 5.0:
			var gx := sx0 + 8.0 + (5.0 if int(gy / 5.0) % 2 == 0 else 0.0)
			while gx < sx0 + sw - 4.0:
				draw_circle(Vector2(gx, gy), 1.2, Color(0.42, 0.22, 0.08, 0.32))
				gx += 10.0
			gy += 5.0
		# ink border + top highlight
		var outline := PackedVector2Array(poly)
		outline.append(poly[0])
		draw_polyline(outline, INK, 2.6, true)
		draw_line(Vector2(notch + 8.0, 4.0), Vector2(w - notch - 8.0, 4.0), Color(1.0, 0.97, 0.86, 0.6), 1.4, true)
		# carmine tier seal
		var seal_x := notch + (h * 0.36 if compact else h * 0.44)
		var seal_r := h * (0.29 if compact else 0.33)
		var sc := Vector2(seal_x, h * 0.5)
		draw_circle(sc + Vector2(1.2, 2.0), seal_r + 2.2, Color(0.08, 0.04, 0.02, 0.35))
		draw_circle(sc, seal_r + 2.2, INK)
		draw_circle(sc, seal_r, SEAL_RED)
		draw_arc(sc, seal_r - 2.6, 0.0, TAU, 24, Color(1.0, 0.9, 0.72, 0.55), 1.3, true)
		if hidden_flag:
			var sr := seal_r * 0.62
			var star := PackedVector2Array()
			for k in 8:
				var a := -PI * 0.5 + float(k) * PI * 0.25
				var rr := sr if k % 2 == 0 else sr * 0.34
				star.append(sc + Vector2(cos(a), sin(a)) * rr)
			draw_colored_polygon(star, CREAM)
		else:
			var roman: String = level_text
			var f_num := Ui.font("num")
			var nfs := _fit_size(f_num, roman, int(Ui.fs(int(round(h * (0.42 if compact else 0.40))))), seal_r * 1.72, 8)
			var ntw := f_num.get_string_size(roman, HORIZONTAL_ALIGNMENT_LEFT, -1, nfs).x
			draw_string(f_num, Vector2(sc.x - ntw * 0.5, sc.y + (f_num.get_ascent(nfs) - f_num.get_descent(nfs)) * 0.5), roman,
				HORIZONTAL_ALIGNMENT_LEFT, -1, nfs, CREAM)
		# text block
		var tx := sc.x + seal_r + 2.2 + (9.0 if compact else 11.0)
		var title := title_text
		if compact:
			var f_num := Ui.font("num")
			var f_head := Ui.font("head")
			var rs := int(Ui.fs(int(round(h * 0.40))))
			var rtxt := "+%d" % reward_v
			var rw := f_num.get_string_size(rtxt, HORIZONTAL_ALIGNMENT_LEFT, -1, rs).x
			var coin_r := h * 0.17
			var coin_c := Vector2(w - notch - 12.0 - coin_r, h * 0.5)
			var rx := coin_c.x - coin_r - 6.0 - rw
			draw_string(f_num, Vector2(rx, h * 0.5 + (f_num.get_ascent(rs) - f_num.get_descent(rs)) * 0.5), rtxt,
				HORIZONTAL_ALIGNMENT_LEFT, -1, rs, INK_SOFT)
			draw_circle(coin_c, coin_r, Color("f5bf64"))
			draw_arc(coin_c, coin_r, 0.0, TAU, 18, INK, 1.6, true)
			draw_arc(coin_c, coin_r * 0.55, 0.0, TAU, 14, Color(0.55, 0.33, 0.12, 0.7), 1.2, true)
			var tfs := _fit_size(f_head, title, int(Ui.fs(int(round(h * 0.48)))), rx - tx - 8.0, 10)
			draw_string(f_head, Vector2(tx, h * 0.5 + (f_head.get_ascent(tfs) - f_head.get_descent(tfs)) * 0.5), title,
				HORIZONTAL_ALIGNMENT_LEFT, -1, tfs, INK)
		else:
			var f_body := Ui.font("body")
			var f_head := Ui.font("head")
			var lvl: String = level_text
			var over := "%s  ·  %s" % [tr("TOAST_ACHIEVEMENT") % reward_v, tr("ACH_RESULT_LEVEL") % lvl]
			var max_w := w - notch * 2.0 - tx - 16.0
			var ofs := _fit_size(f_body, over, int(Ui.fs(13)), max_w, 9)
			draw_string(f_body, Vector2(tx, h * 0.085 + f_body.get_ascent(ofs)), over, HORIZONTAL_ALIGNMENT_LEFT, -1, ofs, INK_SOFT)
			var tfs2 := _fit_size(f_head, title, int(Ui.fs(22)), max_w, 10)
			draw_string(f_head, Vector2(tx, h * 0.40 + f_head.get_ascent(tfs2)), title, HORIZONTAL_ALIGNMENT_LEFT, -1, tfs2, INK)


## Round gold arrow button: gently bobs (unless reduce motion is on), pulses a soft halo, flips up when the
## ribbon panel is open. Clickable.
class ArrowButton extends Control:
	signal pressed
	var up := false
	var _t := 0.0
	var _base_y := 0.0
	var _hover := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP if modulate.a > 0.0 else Control.MOUSE_FILTER_IGNORE
		mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		mouse_entered.connect(func(): _hover = true)
		mouse_exited.connect(func(): _hover = false)
		_base_y = position.y

	func place(rect: Rect2) -> void:
		position = rect.position
		size = rect.size
		_base_y = rect.position.y
		pivot_offset = rect.size * 0.5

	func _process(delta: float) -> void:
		_t += delta / maxf(Engine.time_scale, 0.05)
		var bob := 0.0 if _rm() else sin(_t * 3.6) * 3.4
		position.y = _base_y + bob
		queue_redraw()

	func _gui_input(event: InputEvent) -> void:
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed \
			and Rect2(Vector2.ZERO, size).has_point(event.position):
			accept_event()
			pressed.emit()

	static func _rm() -> bool:
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null or tree.root == null:
			return false
		var st = tree.root.get_node_or_null("Settings")
		return st != null and st.reduce_motion()

	func _draw() -> void:
		var c := size * 0.5
		var r := minf(size.x, size.y) * 0.5 - 2.0
		var pulse := 0.5 + 0.5 * sin(_t * 3.6)
		draw_circle(c, r + 3.0 + 2.0 * pulse, Color(1.0, 0.82, 0.42, 0.16 + 0.10 * pulse))
		draw_circle(c + Vector2(1.5, 2.5), r + 1.0, Color(0.08, 0.04, 0.02, 0.35))
		draw_circle(c, r + 1.0, INK)
		draw_circle(c, r - 1.5, Color("f0c069") if not _hover else Color("ffd98c"))
		draw_arc(c, r - 4.0, 0.0, TAU, 24, Color(1.0, 0.95, 0.82, 0.55), 1.4, true)
		var ang := PI if up else 0.0
		var w := r * 0.44
		var hh := r * 0.30
		var p_l := Vector2(-w, -hh * 0.62)
		var p_m := Vector2(0.0, hh * 0.95)
		var p_r := Vector2(w, -hh * 0.62)
		draw_polyline(PackedVector2Array([c + p_l.rotated(ang), c + p_m.rotated(ang), c + p_r.rotated(ang)]), INK, 4.2, true)


## Invisible input catcher over the ribbon list: wheel, click-drag and touch drag scroll the list.
class ScrollCatch extends Control:
	var scroll: ScrollContainer
	var dragging := false

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_STOP

	func _gui_input(event: InputEvent) -> void:
		if scroll == null:
			return
		if event is InputEventMouseButton:
			if event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
				scroll.scroll_vertical += 64
				accept_event()
			elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
				scroll.scroll_vertical -= 64
				accept_event()
			elif event.button_index == MOUSE_BUTTON_LEFT:
				dragging = event.pressed
				mouse_default_cursor_shape = Control.CURSOR_DRAG if dragging else Control.CURSOR_ARROW
				accept_event()
		elif event is InputEventMouseMotion and dragging:
			scroll.scroll_vertical -= int(round(event.relative.y))
			accept_event()
		elif event is InputEventScreenDrag:
			scroll.scroll_vertical -= int(round(event.relative.y))
			accept_event()


## Slim scroll indicator at the panel's right edge: thumb + bouncing end chevrons when there is more to see.
class ScrollThumb extends Control:
	var frac_pos := 0.0
	var frac_size := 1.0
	var t := 0.0

	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func _process(delta: float) -> void:
		t += delta / maxf(Engine.time_scale, 0.05)
		queue_redraw()

	func _draw() -> void:
		if frac_size >= 0.999:
			return
		var col := Color("402433")
		var cx := size.x * 0.5
		var top := 16.0
		var bot := size.y - 16.0
		draw_line(Vector2(cx, top), Vector2(cx, bot), Color(col.r, col.g, col.b, 0.16), 4.0, true)
		var th := maxf(26.0, (bot - top) * frac_size)
		var ty := top + (bot - top - th) * clampf(frac_pos, 0.0, 1.0)
		draw_line(Vector2(cx, ty), Vector2(cx, ty + th), Color(col.r, col.g, col.b, 0.62), 7.0, true)
		var bounce := 0.0 if _rm() else sin(t * 4.2) * 2.0
		if frac_pos > 0.02:
			_chevron(Vector2(cx, 6.0 + bounce), -1.0, Color(col.r, col.g, col.b, 0.55))
		if frac_pos + frac_size < 0.98:
			_chevron(Vector2(cx, size.y - 6.0 - bounce), 1.0, Color(col.r, col.g, col.b, 0.55))

	static func _rm() -> bool:
		var tree := Engine.get_main_loop() as SceneTree
		if tree == null or tree.root == null:
			return false
		var st = tree.root.get_node_or_null("Settings")
		return st != null and st.reduce_motion()

	func _chevron(c: Vector2, dir: float, col: Color) -> void:
		draw_polyline(PackedVector2Array([c + Vector2(-4.5, -2.4 * dir), c + Vector2(0.0, 2.4 * dir), c + Vector2(4.5, -2.4 * dir)]),
			col, 2.0, true)


func _prep_ribbon(rb: Ribbon, d: Dictionary) -> void:
	rb.def = d
	rb.title_text = ach_title(d)
	rb.level_text = roman_for(int(d.get("tier", 1)))
	rb.hidden_flag = bool(d.get("hidden", false))
	rb.reward_v = int(d.get("reward", 10))


func setup(p_defs: Array, results_root: Control) -> void:
	defs = p_defs.duplicate()
	_results_root = results_root
	if defs.is_empty():
		return
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var many := defs.size() > 1
	var rx := 26.0 if many else (SLAB_W - RIBBON_W) * 0.5
	if many:
		_back = Ribbon.new()
		_back.compact = true
		_prep_ribbon(_back, defs[1])
		_back.position = Vector2(rx + 10.0, 353.0)
		_back.size = Vector2(RIBBON_W, RIBBON_H - 2.0)
		_back.pivot_offset = _back.size * 0.5
		_back.rotation = deg_to_rad(2.4)
		_back.modulate.a = 0.0
		add_child(_back)
	_front = Ribbon.new()
	_front.compact = true
	_prep_ribbon(_front, defs[0])
	_front.position = Vector2(rx, 343.0)
	_front.size = Vector2(RIBBON_W, RIBBON_H)
	_front.pivot_offset = _front.size * 0.5
	_front.rotation = deg_to_rad(-1.3)
	_front.modulate.a = 0.0
	add_child(_front)
	if many:
		_arrow = ArrowButton.new()
		_arrow.place(Rect2(518.0, 342.0, 44.0, 44.0))
		_arrow.pressed.connect(_toggle)
		_arrow.modulate.a = 0.0
		add_child(_arrow)
		_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_count_lbl = StoneUi.engraved(tr("ACH_RESULT_COUNT") % defs.size(), 15, "body")
		_count_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		_count_lbl.position = Vector2(34.0, 397.0)
		_count_lbl.size = Vector2(200.0, 22.0)
		_count_lbl.modulate.a = 0.0
		_count_lbl.add_theme_color_override("font_color", CREAM)   # it lies on the night of the poster
		add_child(_count_lbl)
		_build_panel()


## Delayed reveal matching the results slab drop (the slab drops at 0.1 s, score rolls ~1.4 s).
func appear(delay := 1.35) -> void:
	if defs.is_empty():
		return
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_interval(delay)
	tw.tween_callback(_appear_now)


func _appear_now() -> void:
	var tw := create_tween().set_ignore_time_scale(true)
	if reduce_motion_on():
		tw.set_parallel(true)
		tw.tween_property(_front, "modulate:a", 1.0, 0.2)
		if _back != null:
			tw.tween_property(_back, "modulate:a", 1.0, 0.2)
		if _arrow != null:
			tw.tween_property(_arrow, "modulate:a", 1.0, 0.2)
		if _count_lbl != null:
			tw.tween_property(_count_lbl, "modulate:a", 1.0, 0.2)
		if _arrow != null:
			tw.set_parallel(false)
			tw.tween_callback(_arrow.set_mouse_filter.bind(Control.MOUSE_FILTER_STOP))
		return
	_front.position.y += 16.0
	tw.tween_property(_front, "position:y", 343.0, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.parallel().tween_property(_front, "modulate:a", 1.0, 0.20)
	if _back != null:
		_back.position.y += 14.0
		tw.tween_property(_back, "position:y", 353.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(_back, "modulate:a", 0.94, 0.20)
	if _arrow != null:
		_arrow.scale = Vector2(0.5, 0.5)
		tw.tween_property(_arrow, "scale", Vector2.ONE, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(_arrow, "modulate:a", 1.0, 0.16)
		tw.tween_callback(_arrow.set_mouse_filter.bind(Control.MOUSE_FILTER_STOP))
	if _count_lbl != null:
		_count_lbl.position.y += 8.0
		tw.tween_property(_count_lbl, "modulate:a", 1.0, 0.18)
		tw.parallel().tween_property(_count_lbl, "position:y", 397.0, 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


func _build_panel() -> void:
	_panel = Panel.new()
	_panel.add_theme_stylebox_override("panel", StoneUi.style("sand"))
	_panel.position = panel_at
	_panel.size = PANEL_SIZE
	_panel.z_index = 30          # above the stat tiles / buttons added later to `results`
	_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	_panel.visible = false
	_results_root.add_child(_panel)
	var head := StoneUi.engraved(tr("ACH_RESULT_TITLE"), 26, "head")
	head.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	head.position = Vector2(28, 12)
	head.size = Vector2(380, 36)
	StoneUi.fit(head, 370)
	_panel.add_child(head)
	var cnt := StoneUi.engraved(tr("ACH_RESULT_COUNT") % defs.size(), 18, "body")
	cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	cnt.position = Vector2(340, 14)
	cnt.size = Vector2(188, 32)
	_panel.add_child(cnt)
	var close_arrow := ArrowButton.new()
	close_arrow.up = true
	close_arrow.place(Rect2(PANEL_SIZE.x - 62.0, 6.0, 40.0, 40.0))
	close_arrow.pressed.connect(_close_panel)
	_panel.add_child(close_arrow)
	_scroll = ScrollContainer.new()
	_scroll.position = Vector2(24, 54)
	_scroll.size = Vector2(552, 222)
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	_scroll.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.add_child(_scroll)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 10)
	_list.custom_minimum_size = Vector2(536, 0)
	_scroll.add_child(_list)
	for i in defs.size():
		var wrap := Control.new()
		wrap.custom_minimum_size = Vector2(536, LIST_RIBBON_H + 8.0)
		wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var rb := Ribbon.new()
		rb.compact = false
		_prep_ribbon(rb, defs[i])
		rb.position = Vector2(16.0, 3.0)
		rb.size = Vector2(LIST_RIBBON_W, LIST_RIBBON_H)
		rb.pivot_offset = rb.size * 0.5
		rb.rotation = deg_to_rad(-1.1 if i % 2 == 0 else 1.1)
		wrap.add_child(rb)
		_list.add_child(wrap)
	_catch = ScrollCatch.new()
	_catch.scroll = _scroll
	_catch.position = _scroll.position
	_catch.size = _scroll.size
	_panel.add_child(_catch)
	_thumb = ScrollThumb.new()
	_thumb.position = Vector2(586, 56)
	_thumb.size = Vector2(16, 218)
	_panel.add_child(_thumb)


func _process(delta: float) -> void:
	if _panel_open and _scroll != null:
		_update_thumb()


func _update_thumb() -> void:
	if _scroll == null or _thumb == null:
		return
	var bar := _scroll.get_v_scroll_bar()
	var mx := maxf(1.0, bar.max_value)
	var page := maxf(1.0, bar.page)
	if mx > page + 0.5:
		_thumb.frac_size = clampf(page / mx, 0.08, 1.0)
		_thumb.frac_pos = clampf(float(_scroll.scroll_vertical) / (mx - page), 0.0, 1.0)
	else:
		_thumb.frac_size = 1.0
		_thumb.frac_pos = 0.0


func _toggle() -> void:
	if _panel == null or _closing:
		return
	if _panel_open:
		_close_panel()
	else:
		_open_panel()


func _open_panel() -> void:
	if _panel == null or _panel_open:
		return
	_panel_open = true
	if _arrow != null:
		_arrow.up = true
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_panel.visible = true
	_scroll.scroll_vertical = 0
	_update_thumb()
	_tw = _panel.create_tween().set_ignore_time_scale(true)
	if reduce_motion_on():
		_panel.pivot_offset = Vector2.ZERO
		_panel.scale = Vector2.ONE
		_panel.modulate.a = 0.0
		_tw.tween_property(_panel, "modulate:a", 1.0, 0.16)
	else:
		_panel.pivot_offset = Vector2(_panel.size.x * 0.5, 0.0)
		_panel.scale = Vector2(1.0, 0.06)
		_panel.modulate.a = 0.0
		_tw.set_parallel(true)
		_tw.tween_property(_panel, "scale:y", 1.0, 0.28).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		_tw.tween_property(_panel, "modulate:a", 1.0, 0.16)


func _close_panel() -> void:
	if _panel == null or not _panel_open or _closing:
		return
	_panel_open = false
	if _arrow != null:
		_arrow.up = false
	_closing = true
	if _tw != null and _tw.is_valid():
		_tw.kill()
	_tw = _panel.create_tween().set_ignore_time_scale(true)
	if not reduce_motion_on():
		_panel.pivot_offset = Vector2(_panel.size.x * 0.5, 0.0)
		_tw.set_parallel(true)
		_tw.tween_property(_panel, "scale:y", 0.06, 0.15).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	_tw.tween_property(_panel, "modulate:a", 0.0, 0.14)
	_tw.chain().tween_callback(func():
		_closing = false
		if not _panel_open and is_instance_valid(_panel):
			_panel.visible = false
			_panel.scale = Vector2.ONE)


## Test/helper accessors.
func panel_node() -> Panel:
	return _panel


func arrow_node() -> ArrowButton:
	return _arrow


func scroll_node() -> ScrollContainer:
	return _scroll


func is_panel_open() -> bool:
	return _panel_open
