class_name TextGuard
extends RefCounted
## Runtime and static guard for UI text: keeps every Label, Button, RichTextLabel and Label3D inside its box
## (wrap where the box allows several lines, otherwise shrink down to MIN_FONT_SIZE), records text drawn with
## TextGuard.draw_string / draw_multiline_string, and audits a tree for overflow, clipping, off-screen text,
## intersecting texts and text spilling out of their panel.
##
## Runtime use: TextGuard.install(get_tree()) once (main.gd). It hooks SceneTree.node_added, tracks only the
## text nodes that enter the tree and rescans them every SCAN_INTERVAL_MS (or immediately on locale/settings
## changes and node additions). It never touches transforms, modulate or tweens.

const MIN_FONT_SIZE := 12
const SCAN_INTERVAL_MS := 220
const FIT_TOLERANCE := 0.5
const OVERFLOW_TOLERANCE := 1.5
const COLLISION_TOLERANCE := 0.75
const SLAB_TOLERANCE := 1.5
const PANEL_PADDING := 6.0
const OPTION_ARROW_WIDTH := 28.0

class Ticker extends Node:
	var active := true

	func _ready() -> void:
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(_delta: float) -> void:
		if active:
			TextGuard._on_frame()

	func on_node_added(node: Node) -> void:
		TextGuard._on_node_added(node)

	func on_locale_changed(_locale: String) -> void:
		TextGuard._on_locale_changed()

	func on_settings_changed(key: String) -> void:
		TextGuard._on_settings_changed(key)

static var _tree: SceneTree = null
static var _ticker: Ticker = null
static var _nodes: Dictionary = {}
static var _pending: Dictionary = {}
static var _drawn: Dictionary = {}
static var _force_rescan := false
static var _last_scan_ms := 0
static var _locale_node: Node = null
static var _settings_node: Node = null


static func install(tree: SceneTree) -> void:
	if tree == null or tree.root == null:
		return
	if _tree == tree and _ticker != null and is_instance_valid(_ticker):
		_bind_autoloads()
		return
	_teardown()
	_tree = tree
	_nodes.clear()
	_pending.clear()
	_drawn.clear()
	_force_rescan = false
	_last_scan_ms = 0
	_ticker = Ticker.new()
	_ticker.name = "TextGuardTicker"
	tree.root.add_child.call_deferred(_ticker)
	tree.node_added.connect(Callable(_ticker, "on_node_added"))
	_bind_autoloads()
	for n in tree.root.find_children("*", "", true, false):
		if not (n is Ticker):
			_register_if_text(n)


static func uninstall() -> void:
	_teardown()


## Processes pending nodes and rescans tracked nodes now (tests and static screens can call this).
static func flush(tree: SceneTree = null) -> void:
	if tree != null and (tree != _tree or _ticker == null or not is_instance_valid(_ticker)):
		install(tree)
	if _tree == null or not is_instance_valid(_tree):
		return
	_discover(_tree.root)
	_drain_pending()
	_last_scan_ms = Time.get_ticks_msec()
	_force_rescan = false
	_scan_tracked()


static func watch(node: Node) -> void:
	_register_if_text(node)


static func _teardown() -> void:
	var ticker := _ticker
	if _tree != null and is_instance_valid(_tree) and ticker != null and is_instance_valid(ticker):
		var node_cb := Callable(ticker, "on_node_added")
		if _tree.node_added.is_connected(node_cb):
			_tree.node_added.disconnect(node_cb)
	if ticker != null and is_instance_valid(ticker):
		if _locale_node != null and is_instance_valid(_locale_node):
			var lcb := Callable(ticker, "on_locale_changed")
			if _locale_node.is_connected("changed", lcb):
				_locale_node.disconnect("changed", lcb)
		if _settings_node != null and is_instance_valid(_settings_node):
			var scb := Callable(ticker, "on_settings_changed")
			if _settings_node.is_connected("changed", scb):
				_settings_node.disconnect("changed", scb)
		ticker.active = false
		ticker.queue_free()
	_ticker = null
	_tree = null
	_locale_node = null
	_settings_node = null
	_nodes.clear()
	_pending.clear()
	_drawn.clear()
	_force_rescan = false
	_last_scan_ms = 0


static func _bind_autoloads() -> void:
	if _tree == null or not is_instance_valid(_tree) or _tree.root == null:
		return
	if _ticker == null or not is_instance_valid(_ticker):
		return
	if _locale_node == null or not is_instance_valid(_locale_node):
		_locale_node = _tree.root.get_node_or_null("Locale")
		if _locale_node != null and _locale_node.has_signal("changed"):
			var lcb := Callable(_ticker, "on_locale_changed")
			if not _locale_node.is_connected("changed", lcb):
				_locale_node.connect("changed", lcb)
	if _settings_node == null or not is_instance_valid(_settings_node):
		_settings_node = _tree.root.get_node_or_null("Settings")
		if _settings_node != null and _settings_node.has_signal("changed"):
			var scb := Callable(_ticker, "on_settings_changed")
			if not _settings_node.is_connected("changed", scb):
				_settings_node.connect("changed", scb)


static func _on_frame() -> void:
	if _tree == null or not is_instance_valid(_tree):
		return
	if _locale_node == null or _settings_node == null or not is_instance_valid(_locale_node) or not is_instance_valid(_settings_node):
		_bind_autoloads()
	if not _pending.is_empty():
		_drain_pending()
	var now := Time.get_ticks_msec()
	if _force_rescan or now - _last_scan_ms >= SCAN_INTERVAL_MS:
		_last_scan_ms = now
		_force_rescan = false
		_scan_tracked()


static func _on_node_added(node: Node) -> void:
	if node is Ticker:
		return
	_register_if_text(node)


static func _on_locale_changed() -> void:
	_force_rescan = true


static func _on_settings_changed(key: String) -> void:
	if key == "text_size" or key == "":
		_force_rescan = true


static func _register_if_text(node: Node) -> void:
	if node == null or not is_instance_valid(node):
		return
	if not (node is Label or node is Button or node is RichTextLabel or node is Label3D):
		return
	var id := node.get_instance_id()
	if _nodes.has(id):
		return
	_nodes[id] = _new_record(node)
	_pending[id] = true


static func _discover(root: Node) -> void:
	if root == null or not is_instance_valid(root):
		return
	_register_if_text(root)
	for n in root.find_children("*", "", true, false):
		if not (n is Ticker):
			_register_if_text(n)


static func _new_record(node: Node) -> Dictionary:
	var rec := {
		"base_size": MIN_FONT_SIZE,
		"applied_size": MIN_FONT_SIZE,
		"base_pixel": 1.0,
		"applied_pixel": 1.0,
		"orig_wrap": TextServer.AUTOWRAP_OFF,
		"guard_wrap": false,
		"last_sig": "",
		"label3d": node is Label3D,
	}
	if node is Label3D:
		var l := node as Label3D
		rec["base_size"] = l.font_size
		rec["applied_size"] = l.font_size
		rec["base_pixel"] = l.pixel_size
		rec["applied_pixel"] = l.pixel_size
	elif node is Control:
		var c := node as Control
		var fsz := _effective_size(c)
		rec["base_size"] = fsz
		rec["applied_size"] = fsz
		var wrap_prop = c.get("autowrap_mode")
		rec["orig_wrap"] = int(wrap_prop) if wrap_prop != null else TextServer.AUTOWRAP_OFF
	return rec


static func _drain_pending() -> void:
	if _pending.is_empty():
		return
	var ids := _pending.keys()
	_pending.clear()
	for id in ids:
		var node := instance_from_id(int(id)) as Node
		if node == null or not is_instance_valid(node) or not node.is_inside_tree():
			continue
		if not _nodes.has(id):
			continue
		var rec: Dictionary = _nodes[id]
		_fit_if_needed(node, rec, true)


static func _scan_tracked() -> void:
	var ids := _nodes.keys()
	for id in ids:
		var node := instance_from_id(int(id)) as Node
		if node == null or not is_instance_valid(node) or not node.is_inside_tree():
			_nodes.erase(id)
			continue
		var rec: Dictionary = _nodes[id]
		_fit_if_needed(node, rec, false)


static func _fit_if_needed(node: Node, rec: Dictionary, force: bool) -> void:
	if not force and _signature(node, rec) == String(rec["last_sig"]):
		return
	_fit_node(node, rec)
	rec["last_sig"] = _signature(node, rec)


static func _fit_node(node: Node, rec: Dictionary) -> void:
	var vp := node.get_viewport()
	if vp == null or vp is SubViewport:
		return
	if node is Label3D:
		_fit_label3d(node as Label3D, rec)
		return
	if not (node is Control):
		return
	var c := node as Control
	if not c.is_inside_tree():
		return
	_sync_base(c, rec)
	if c.size.x < 1.0 or c.size.y < 1.0:
		return
	if c is RichTextLabel:
		_fit_rich(c as RichTextLabel, rec)
	else:
		_fit_plain(c, rec)


static func _sync_base(c: Control, rec: Dictionary) -> void:
	var eff := _effective_size(c)
	if eff != int(rec["applied_size"]):
		rec["base_size"] = eff


static func _fit_plain(c: Control, rec: Dictionary) -> void:
	var shown := _shown_text(c)
	if shown.strip_edges().is_empty():
		return
	var box := _fit_box(c)
	if box.size.x < 1.0 or box.size.y < 1.0:
		return
	var font := c.get_theme_font("font")
	if font == null:
		return
	var sz := maxi(int(rec["base_size"]), 1)
	var wrap_prop = c.get("autowrap_mode")
	var has_wrap := wrap_prop != null
	var clip_prop = c.get("clip_text")
	var clip := clip_prop != null and bool(clip_prop)
	var line_h := font.get_height(sz)
	var allows_wrap := has_wrap and box.size.y >= line_h * 1.6 and box.size.x >= line_h * 1.4
	if has_wrap and bool(rec["guard_wrap"]) and (not allows_wrap or clip):
		c.set("autowrap_mode", TextServer.AUTOWRAP_OFF)
		rec["guard_wrap"] = false
	wrap_prop = c.get("autowrap_mode")
	var wrap: int = int(wrap_prop) if wrap_prop != null else TextServer.AUTOWRAP_OFF
	if has_wrap and wrap == TextServer.AUTOWRAP_OFF and allows_wrap and not clip and int(rec["orig_wrap"]) == TextServer.AUTOWRAP_OFF:
		c.set("autowrap_mode", TextServer.AUTOWRAP_WORD_SMART)
		rec["guard_wrap"] = true
		wrap = TextServer.AUTOWRAP_WORD_SMART
	var wraps := wrap != TextServer.AUTOWRAP_OFF
	var align := _h_alignment(c)
	var measured := _measure_label(font, shown, wraps, box.size.x, align, sz)
	while sz > MIN_FONT_SIZE and (measured.x > box.size.x + FIT_TOLERANCE or measured.y > box.size.y + FIT_TOLERANCE):
		sz -= 1
		measured = _measure_label(font, shown, wraps, box.size.x, align, sz)
	var prect := _panel_fit_rect(c)
	if prect.size.x > 0.0 and prect.end.x >= 1.0 and prect.end.y >= 1.0 and (c.size.x > prect.end.x + FIT_TOLERANCE or c.size.y > prect.end.y + FIT_TOLERANCE):
		c.size = Vector2(minf(c.size.x, prect.end.x), minf(c.size.y, prect.end.y))
	if c.get_theme_font_size("font_size") != sz:
		c.add_theme_font_size_override("font_size", sz)
	rec["applied_size"] = sz


static func _fit_rich(c: RichTextLabel, rec: Dictionary) -> void:
	var box := _fit_box(c)
	if box.size.x < 1.0 or box.size.y < 1.0:
		return
	var font := c.get_theme_font("normal_font")
	if font == null:
		return
	var sz := maxi(int(rec["base_size"]), 1)
	var wrap_prop = c.get("autowrap_mode")
	var has_wrap := wrap_prop != null
	var clip := c.clip_contents
	var line_h := font.get_height(sz)
	var allows_wrap := has_wrap and box.size.y >= line_h * 1.6 and box.size.x >= line_h * 1.4
	if has_wrap and bool(rec["guard_wrap"]) and (not allows_wrap or clip):
		c.set("autowrap_mode", TextServer.AUTOWRAP_OFF)
		rec["guard_wrap"] = false
	wrap_prop = c.get("autowrap_mode")
	var wrap: int = int(wrap_prop) if wrap_prop != null else TextServer.AUTOWRAP_OFF
	if has_wrap and wrap == TextServer.AUTOWRAP_OFF and allows_wrap and not clip and int(rec["orig_wrap"]) == TextServer.AUTOWRAP_OFF:
		c.set("autowrap_mode", TextServer.AUTOWRAP_WORD_SMART)
		rec["guard_wrap"] = true
	var chosen := sz
	while true:
		_apply_rich_size(c, chosen)
		var cw := float(c.get_content_width())
		var ch := float(c.get_content_height())
		if (ch <= box.size.y + FIT_TOLERANCE and cw <= box.size.x + FIT_TOLERANCE) or chosen <= MIN_FONT_SIZE:
			break
		chosen -= 1
	rec["applied_size"] = chosen


static func _apply_rich_size(c: RichTextLabel, sz: int) -> void:
	for item in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]:
		if c.get_theme_font_size(item) != sz:
			c.add_theme_font_size_override(item, sz)


static func _fit_label3d(l: Label3D, rec: Dictionary) -> void:
	if l.width <= 0.0:
		return
	if l.pixel_size != float(rec["applied_pixel"]):
		rec["base_pixel"] = l.pixel_size
	if l.font_size != int(rec["applied_size"]):
		rec["base_size"] = l.font_size
	var shown := _display_string(l, l.text)
	if shown.strip_edges().is_empty():
		return
	var font: Font = l.font if l.font != null else ThemeDB.fallback_font
	if font == null:
		return
	var base := float(rec["base_pixel"])
	var sz := maxi(int(rec["base_size"]), 1)
	var wraps := l.autowrap_mode != TextServer.AUTOWRAP_OFF
	var measure_w := l.width / maxf(base, 0.0001) if wraps else -1.0
	var m := font.get_multiline_string_size(shown, l.horizontal_alignment, measure_w, sz)
	var px := base
	if m.x > 0.0 and m.x * base > l.width + FIT_TOLERANCE:
		px = l.width / m.x
	if not is_equal_approx(l.pixel_size, px):
		l.pixel_size = px
	rec["applied_pixel"] = px
	rec["applied_size"] = sz


static func _signature(node: Node, rec: Dictionary) -> String:
	if node is Label3D:
		var l := node as Label3D
		return "%s|%d|%.5f|%.2f|%d|%s" % [_display_string(l, l.text), l.font_size, l.pixel_size, l.width, l.autowrap_mode, str(rec["guard_wrap"])]
	var c := node as Control
	if c == null:
		return ""
	var text := _shown_text(c)
	var wrap_prop = c.get("autowrap_mode")
	var wrap: int = int(wrap_prop) if wrap_prop != null else -1
	return "%s|%s|%d|%d|%d|%d" % [text, str(c.size), _effective_size(c), wrap, _font_id(c), int(rec["guard_wrap"])]


static func _effective_size(c: Control) -> int:
	if c is RichTextLabel:
		return c.get_theme_font_size("normal_font_size")
	return c.get_theme_font_size("font_size")


static func _h_alignment(c: Control) -> int:
	if c is Button:
		return int((c as Button).alignment)
	var val = c.get("horizontal_alignment")
	return int(val) if val != null else HORIZONTAL_ALIGNMENT_LEFT


static func _v_alignment(c: Control) -> int:
	if c is Button:
		return int(VERTICAL_ALIGNMENT_CENTER)
	var val = c.get("vertical_alignment")
	return int(val) if val != null else int(VERTICAL_ALIGNMENT_TOP)


static func _font_id(c: Control) -> int:
	var f := c.get_theme_font("normal_font") if c is RichTextLabel else c.get_theme_font("font")
	return f.get_instance_id() if f != null else 0


static func _measure_label(font: Font, text: String, wraps: bool, width: float, alignment: int, font_size: int) -> Vector2:
	if wraps and width > 0.0:
		return font.get_multiline_string_size(text, alignment, width, font_size)
	return font.get_multiline_string_size(text, alignment, -1.0, font_size)


static func _shown_text(node: Node) -> String:
	if node is Label:
		var l := node as Label
		return _display_string(l, l.text)
	if node is Button:
		var b := node as Button
		return _display_string(b, b.text)
	if node is RichTextLabel:
		var r := node as RichTextLabel
		return _display_string(r, r.get_parsed_text())
	return ""


static func _display_string(node: Node, raw: String) -> String:
	if raw.is_empty():
		return raw
	var mode = node.get("auto_translate_mode")
	if mode != null and int(mode) == Node.AUTO_TRANSLATE_MODE_DISABLED:
		return raw
	return String(node.tr(raw))


static func _content_rect_local(c: Control) -> Rect2:
	var r := Rect2(Vector2.ZERO, c.size)
	var sb := c.get_theme_stylebox("normal")
	if sb != null:
		var l := sb.get_content_margin(SIDE_LEFT)
		var t := sb.get_content_margin(SIDE_TOP)
		var rr := sb.get_content_margin(SIDE_RIGHT)
		var b := sb.get_content_margin(SIDE_BOTTOM)
		if l + rr < r.size.x:
			r.position.x += l
			r.size.x -= l + rr
		if t + b < r.size.y:
			r.position.y += t
			r.size.y -= t + b
	return r


static func _panel_fit_rect(c: Control) -> Rect2:
	var panel := _containing_panel(c)
	if panel == null or panel == c:
		return Rect2()
	var inset := Rect2(Vector2.ZERO, panel.size).grow(-PANEL_PADDING)
	if inset.size.x < 1.0 or inset.size.y < 1.0:
		inset = Rect2(Vector2.ZERO, panel.size)
	return _to_control_local(c, _to_global_rect(panel, inset))


static func _fit_box(c: Control) -> Rect2:
	var box := _content_rect_local(c)
	if c is OptionButton:
		box.size.x = maxf(1.0, box.size.x - OPTION_ARROW_WIDTH)
	var prect := _panel_fit_rect(c)
	if prect.size.x > 0.0:
		var inter := box.intersection(prect)
		if inter.size.x >= 1.0 and inter.size.y >= 1.0:
			box = inter
	return box


static func _to_global_rect(ci: CanvasItem, local: Rect2) -> Rect2:
	var xf := ci.get_global_transform_with_canvas()   # the run's HUD layer moves down on tall screens
	var p0 := xf * local.position
	var p1 := xf * (local.position + Vector2(local.size.x, 0.0))
	var p2 := xf * (local.position + Vector2(0.0, local.size.y))
	var p3 := xf * (local.position + local.size)
	var out := Rect2(p0, Vector2.ZERO)
	out = out.expand(p1)
	out = out.expand(p2)
	out = out.expand(p3)
	return out


static func _to_control_local(c: Control, global_rect: Rect2) -> Rect2:
	var inv := c.get_global_transform_with_canvas().affine_inverse()
	var p0 := inv * global_rect.position
	var p1 := inv * (global_rect.position + Vector2(global_rect.size.x, 0.0))
	var p2 := inv * (global_rect.position + Vector2(0.0, global_rect.size.y))
	var p3 := inv * global_rect.end
	var out := Rect2(p0, Vector2.ZERO)
	out = out.expand(p1)
	out = out.expand(p2)
	out = out.expand(p3)
	return out


static func _is_live_viewport(node: Node) -> bool:
	if node == null or not is_instance_valid(node) or not node.is_inside_tree():
		return false
	var vp := node.get_viewport()
	if vp == null or vp is SubViewport:
		return false
	return true


static func _is_visible(node: Node) -> bool:
	if node == null or not is_instance_valid(node):
		return false
	if node is CanvasItem:
		if not (node as CanvasItem).is_visible_in_tree():
			return false
	elif node is Node3D:
		if not (node as Node3D).is_visible_in_tree():
			return false
	var cur: Node = node
	while cur != null:
		if cur is CanvasItem:
			var ci := cur as CanvasItem
			if ci.modulate.a <= 0.02:
				return false
			if ci is Control and (ci as Control).self_modulate.a <= 0.02:
				return false
		elif cur is Node3D:
			if (cur as Node3D).transparency >= 0.99:
				return false
		cur = cur.get_parent()
	return true


static func _containing_panel(node: Node) -> Control:
	var p := node.get_parent() if node != null else null
	while p != null:
		if p is Panel or p is PanelContainer:
			return p as Control
		p = p.get_parent()
	return null


static func _scroll_ancestor(node: Node) -> ScrollContainer:
	var p := node.get_parent() if node != null else null
	while p != null:
		if p is ScrollContainer:
			return p as ScrollContainer
		p = p.get_parent()
	return null


static func _default_screen(root: Node) -> Rect2:
	if root != null and is_instance_valid(root) and root.is_inside_tree():
		var vp := root.get_viewport()
		if vp != null:
			var vr := vp.get_visible_rect()
			if vr.size.x > 0.0 and vr.size.y > 0.0:
				return vr
	return Rect2(0.0, 0.0, 720.0, 1280.0)


static func _path_of(root: Node, node: Node) -> String:
	if root == null or node == null or not is_instance_valid(root) or not is_instance_valid(node):
		return ""
	if root == node:
		return "."
	return String(root.get_path_to(node))


static func _make_violation(kind: String, root: Node, node: Node, text: String, rect: Rect2, box: Rect2, detail: String) -> Dictionary:
	return {
		"kind": kind,
		"node": node,
		"path": _path_of(root, node),
		"text": text,
		"rect": rect,
		"box": box,
		"detail": detail,
	}


static func _same_text_shadow(a: Dictionary, b: Dictionary) -> bool:
	var ta := String(a.get("text", "")).strip_edges()
	if ta.is_empty() or ta != String(b.get("text", "")).strip_edges():
		return false
	var ra: Rect2 = a["raw"]
	var rb: Rect2 = b["raw"]
	if ra.size.x <= 0.0 or ra.size.y <= 0.0 or rb.size.x <= 0.0 or rb.size.y <= 0.0:
		return false
	var dp := ra.position - rb.position
	var ds := ra.size - rb.size
	return absf(dp.x) <= 16.0 and absf(dp.y) <= 16.0 and absf(ds.x) <= 16.0 and absf(ds.y) <= 16.0


## Audits `root` and its descendants. Returns the list of violations: kind = "overflow" (text larger than its
## box), "clipped", "off_screen", "overlap" (two visible texts intersecting), "panel_spill" (text spilling out
## of the Panel/PanelContainer that contains it). `screen_rect` defaults to the viewport visible rect.
static func audit(root: Node, screen_rect: Rect2 = Rect2()) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if root == null or not is_instance_valid(root):
		return out
	var screen := screen_rect
	if screen.size.x <= 0.0 or screen.size.y <= 0.0:
		screen = _default_screen(root)
	var items: Array = []
	var nodes: Array = [root]
	nodes.append_array(root.find_children("*", "", true, false))
	for n in nodes:
		if n == null or not is_instance_valid(n):
			continue
		if n is Control:
			var c := n as Control
			if not _is_live_viewport(c) or not _is_visible(c):
				continue
			if c is Label or c is Button or c is RichTextLabel:
				var item := _audit_text_control(c)
				if not item.is_empty():
					items.append(item)
		elif n is Label3D:
			var l := n as Label3D
			if not _is_live_viewport(l) or not _is_visible(l):
				continue
			var v := _audit_label3d(l, root)
			if not v.is_empty():
				out.append(v)
	var frame_now := Engine.get_process_frames()
	var drawn_ids := _drawn.keys()
	for id in drawn_ids:
		var ci := instance_from_id(int(id)) as CanvasItem
		if ci == null or not is_instance_valid(ci) or not ci.is_inside_tree():
			_drawn.erase(id)
			continue
		if not _is_live_viewport(ci) or not _is_visible(ci):
			continue
		var rec: Dictionary = _drawn[id]
		if int(rec.get("frame", -1)) < frame_now - 2:
			continue
		var entries: Array = rec.get("items", [])
		for e in entries:
			var ed: Dictionary = e
			var di := _drawn_item(ci, ed)
			if not di.is_empty():
				items.append(di)
	for item in items:
		var it: Dictionary = item
		_check_item(it, root, screen, out)
	for i in items.size():
		var a: Dictionary = items[i]
		var ra: Rect2 = a["visual"]
		if ra.size.x <= 0.0 or ra.size.y <= 0.0:
			continue
		var sa := ra.grow(-COLLISION_TOLERANCE)
		if sa.size.x <= 0.0 or sa.size.y <= 0.0:
			continue
		for j in range(i + 1, items.size()):
			var b: Dictionary = items[j]
			var rb: Rect2 = b["visual"]
			if rb.size.x <= 0.0 or rb.size.y <= 0.0:
				continue
			var sb := rb.grow(-COLLISION_TOLERANCE)
			if sb.size.x <= 0.0 or sb.size.y <= 0.0:
				continue
			if not sa.intersects(sb):
				continue
			var inter := sa.intersection(sb)
			if inter.size.x <= 0.0 or inter.size.y <= 0.0:
				continue
			if _same_text_shadow(a, b):
				continue
			var anode: Node = a["node"]
			var other: Node = b["node"]
			var va := _make_violation("overlap", root, anode, String(a["text"]), inter, rb, "text intersects %s" % _path_of(root, other))
			va["other_node"] = other
			va["other_path"] = _path_of(root, other)
			va["other_text"] = b["text"]
			out.append(va)
	return out


static func _audit_text_control(c: Control) -> Dictionary:
	var shown := _shown_text(c)
	if shown.strip_edges().is_empty():
		return {}
	var box_local := _content_rect_local(c)
	if c is OptionButton:
		box_local.size.x = maxf(1.0, box_local.size.x - OPTION_ARROW_WIDTH)
	if box_local.size.x < 1.0 or box_local.size.y < 1.0:
		return {}
	var raw_local := Rect2()
	var overflow := false
	if c is RichTextLabel:
		var r := c as RichTextLabel
		var cw := float(r.get_content_width())
		var ch := float(r.get_content_height())
		raw_local = Rect2(box_local.position, Vector2(cw, ch))
		overflow = cw > box_local.size.x + OVERFLOW_TOLERANCE or ch > box_local.size.y + OVERFLOW_TOLERANCE
	else:
		var font := c.get_theme_font("font")
		if font == null:
			return {}
		var sz := c.get_theme_font_size("font_size")
		var wrap_prop = c.get("autowrap_mode")
		var wraps := wrap_prop != null and int(wrap_prop) != TextServer.AUTOWRAP_OFF
		var h_align := _h_alignment(c)
		var v_align := _v_alignment(c)
		var m := _measure_label(font, shown, wraps, box_local.size.x, h_align, sz)
		var x := box_local.position.x
		match h_align:
			HORIZONTAL_ALIGNMENT_CENTER:
				x = box_local.position.x + (box_local.size.x - m.x) * 0.5
			HORIZONTAL_ALIGNMENT_RIGHT:
				x = box_local.end.x - m.x
		var y := box_local.position.y
		match v_align:
			VERTICAL_ALIGNMENT_CENTER:
				y = box_local.position.y + (box_local.size.y - m.y) * 0.5
			VERTICAL_ALIGNMENT_BOTTOM:
				y = box_local.end.y - m.y
		raw_local = Rect2(x, y, m.x, m.y)
		overflow = m.x > box_local.size.x + OVERFLOW_TOLERANCE or m.y > box_local.size.y + OVERFLOW_TOLERANCE
	var box_global := _to_global_rect(c, box_local)
	var raw_global := _to_global_rect(c, raw_local)
	var clip_boxes: Array[Rect2] = []
	var own_clip := false
	if c is RichTextLabel:
		own_clip = (c as RichTextLabel).clip_contents
		if not own_clip and overflow:
			own_clip = true
	else:
		var clip_prop = c.get("clip_text")
		own_clip = clip_prop != null and bool(clip_prop)
	if own_clip:
		clip_boxes.append(box_global)
	var p := c.get_parent()
	while p != null:
		if p is Control:
			var pc := p as Control
			if pc.clip_contents:
				clip_boxes.append(_to_global_rect(pc, Rect2(Vector2.ZERO, pc.size)))
		p = p.get_parent()
	var visual := raw_global
	for cr in clip_boxes:
		visual = visual.intersection(cr)
	var clipped := false
	if clip_boxes.size() > 0 and raw_global.size.x > 0.0 and raw_global.size.y > 0.0:
		if visual.size.x <= 0.0 or visual.size.y <= 0.0:
			clipped = true
		elif raw_global.size.x - visual.size.x > OVERFLOW_TOLERANCE or raw_global.size.y - visual.size.y > OVERFLOW_TOLERANCE:
			clipped = true
	if c is RichTextLabel and overflow:
		clipped = true
	var scroll := _scroll_ancestor(c)
	if scroll != null:
		var srect := _to_global_rect(scroll, Rect2(Vector2.ZERO, scroll.size))
		if visual.size.x <= 0.0 or visual.size.y <= 0.0 or not raw_global.intersects(srect):
			visual = Rect2()
			clipped = false
			overflow = false
		else:
			overflow = raw_global.position.x < box_global.position.x - OVERFLOW_TOLERANCE or raw_global.end.x > box_global.end.x + OVERFLOW_TOLERANCE
			clipped = raw_global.size.x > 0.0 and raw_global.size.x - visual.size.x > OVERFLOW_TOLERANCE
	return {
		"node": c,
		"text": shown,
		"raw": raw_global,
		"box": box_global,
		"visual": visual,
		"overflow": overflow,
		"clipped": clipped,
		"drawn": false,
	}


static func _audit_label3d(l: Label3D, root: Node) -> Dictionary:
	if l.text.strip_edges().is_empty() or l.width <= 0.0:
		return {}
	var font: Font = l.font if l.font != null else ThemeDB.fallback_font
	if font == null:
		return {}
	var shown := _display_string(l, l.text)
	if shown.strip_edges().is_empty():
		return {}
	var wraps := l.autowrap_mode != TextServer.AUTOWRAP_OFF
	var limit_w := l.width / maxf(l.pixel_size, 0.0001) if wraps else -1.0
	var m := font.get_multiline_string_size(shown, l.horizontal_alignment, limit_w, l.font_size)
	if m.x * l.pixel_size > l.width + OVERFLOW_TOLERANCE:
		return _make_violation("overflow", root, l, shown, Rect2(), Rect2(), "Label3D %.1f > width %.1f" % [m.x * l.pixel_size, l.width])
	return {}


static func _drawn_item(ci: CanvasItem, e: Dictionary) -> Dictionary:
	var local: Rect2 = e["local"]
	var box_local: Rect2 = e.get("box", local)
	var raw := _to_global_rect(ci, local)
	var box := _to_global_rect(ci, box_local)
	var visual := raw
	var clipped := false
	var overflow := bool(e.get("overflow", false))
	if overflow or raw.size.x > box.size.x + OVERFLOW_TOLERANCE or raw.size.y > box.size.y + OVERFLOW_TOLERANCE:
		var cut := visual.intersection(box)
		if cut.size.x <= 0.0 or cut.size.y <= 0.0 or raw.size.x - cut.size.x > OVERFLOW_TOLERANCE or raw.size.y - cut.size.y > OVERFLOW_TOLERANCE:
			clipped = true
		visual = cut
	else:
		visual = visual.intersection(box)
	var p := ci.get_parent()
	while p != null:
		if p is Control and (p as Control).clip_contents:
			var pc := p as Control
			var cr := _to_global_rect(pc, Rect2(Vector2.ZERO, pc.size))
			var cut2 := visual.intersection(cr)
			if visual.size.x - cut2.size.x > OVERFLOW_TOLERANCE or visual.size.y - cut2.size.y > OVERFLOW_TOLERANCE:
				clipped = true
			visual = cut2
		p = p.get_parent()
	return {
		"node": ci,
		"text": String(e.get("text", "")),
		"raw": raw,
		"box": box,
		"visual": visual,
		"overflow": overflow,
		"clipped": clipped,
		"drawn": true,
	}


static func _check_item(item: Dictionary, root: Node, screen: Rect2, out: Array[Dictionary]) -> void:
	var node: Node = item["node"]
	var text := String(item.get("text", ""))
	var raw: Rect2 = item["raw"]
	var box: Rect2 = item["box"]
	var visual: Rect2 = item["visual"]
	if visual.size.x <= 0.0 or visual.size.y <= 0.0:
		return
	if bool(item.get("overflow", false)):
		out.append(_make_violation("overflow", root, node, text, raw, box, "text %.1fx%.1f exceeds box %.1fx%.1f" % [raw.size.x, raw.size.y, box.size.x, box.size.y]))
	if bool(item.get("clipped", false)):
		out.append(_make_violation("clipped", root, node, text, visual, box, "visible %.1fx%.1f of %.1fx%.1f" % [visual.size.x, visual.size.y, raw.size.x, raw.size.y]))
	if visual.size.x > 0.0 and visual.size.y > 0.0:
		if visual.position.x < screen.position.x - OVERFLOW_TOLERANCE or visual.position.y < screen.position.y - OVERFLOW_TOLERANCE or visual.end.x > screen.end.x + OVERFLOW_TOLERANCE or visual.end.y > screen.end.y + OVERFLOW_TOLERANCE:
			out.append(_make_violation("off_screen", root, node, text, visual, screen, "text outside screen"))
	var panel := _containing_panel(node)
	if panel != null and panel != node:
		var prect := _to_global_rect(panel, Rect2(Vector2.ZERO, panel.size))
		if raw.position.x < prect.position.x - SLAB_TOLERANCE or raw.position.y < prect.position.y - SLAB_TOLERANCE or raw.end.x > prect.end.x + SLAB_TOLERANCE or raw.end.y > prect.end.y + SLAB_TOLERANCE:
			out.append(_make_violation("panel_spill", root, node, text, raw, prect, "text exceeds panel %s" % _path_of(root, panel)))
		elif raw.position.x - prect.position.x < PANEL_PADDING or raw.position.y - prect.position.y < PANEL_PADDING or prect.end.x - raw.end.x < PANEL_PADDING or prect.end.y - raw.end.y < PANEL_PADDING:
			out.append(_make_violation("panel_tight", root, node, text, raw, prect, "text within %.1f px of panel %s edge" % [PANEL_PADDING, _path_of(root, panel)]))


## Drop-in replacement for CanvasItem.draw_string: shrinks font_size until the text fits `width` (down to
## MIN_FONT_SIZE) and records the drawn box for TextGuard.audit.
static func draw_string(ci: CanvasItem, font: Font, pos: Vector2, text: String, alignment: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, font_size: int = 16, modulate: Color = Color(1.0, 1.0, 1.0, 1.0), justification_flags: int = 3, direction: int = TextServer.DIRECTION_AUTO, orientation: int = TextServer.ORIENTATION_HORIZONTAL) -> void:
	if ci == null or not is_instance_valid(ci) or font == null:
		return
	var sz := maxi(font_size, 1)
	var tw := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, sz).x
	if width > 0.0:
		while sz > MIN_FONT_SIZE and tw > width + FIT_TOLERANCE:
			sz -= 1
			tw = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, sz).x
	var ascent := font.get_ascent(sz)
	var descent := font.get_descent(sz)
	var draw_x := pos.x
	if width > 0.0:
		match alignment:
			HORIZONTAL_ALIGNMENT_CENTER:
				draw_x = pos.x + (width - tw) * 0.5
			HORIZONTAL_ALIGNMENT_RIGHT:
				draw_x = pos.x + width - tw
	else:
		match alignment:
			HORIZONTAL_ALIGNMENT_CENTER:
				draw_x = pos.x - tw * 0.5
			HORIZONTAL_ALIGNMENT_RIGHT:
				draw_x = pos.x - tw
	var line_h := ascent + descent
	if not text.strip_edges().is_empty():
		var local := Rect2(draw_x, pos.y - ascent, maxf(tw, 0.0), line_h)
		var box_local := Rect2(pos.x, pos.y - ascent, width if width > 0.0 else maxf(tw, 1.0), line_h)
		var overflow := width > 0.0 and tw > width + OVERFLOW_TOLERANCE
		_record_drawn(ci, local, text, box_local, sz, overflow)
	ci.draw_string(font, pos, text, alignment, width, sz, modulate, justification_flags, direction, orientation)


## Drop-in replacement for CanvasItem.draw_multiline_string, with the same fit and recording as draw_string.
static func draw_multiline_string(ci: CanvasItem, font: Font, pos: Vector2, text: String, alignment: int = HORIZONTAL_ALIGNMENT_LEFT, width: float = -1.0, font_size: int = 16, max_lines: int = -1, modulate: Color = Color(1.0, 1.0, 1.0, 1.0), brk_flags: int = 3, justification_flags: int = 3, direction: int = TextServer.DIRECTION_AUTO, orientation: int = TextServer.ORIENTATION_HORIZONTAL) -> void:
	if ci == null or not is_instance_valid(ci) or font == null:
		return
	var sz := maxi(font_size, 1)
	var m := font.get_multiline_string_size(text, alignment, width, sz, max_lines)
	if width > 0.0:
		while sz > MIN_FONT_SIZE and m.x > width + FIT_TOLERANCE:
			sz -= 1
			m = font.get_multiline_string_size(text, alignment, width, sz, max_lines)
	var ascent := font.get_ascent(sz)
	var descent := font.get_descent(sz)
	var draw_x := pos.x
	if width > 0.0:
		match alignment:
			HORIZONTAL_ALIGNMENT_CENTER:
				draw_x = pos.x + (width - m.x) * 0.5
			HORIZONTAL_ALIGNMENT_RIGHT:
				draw_x = pos.x + width - m.x
	else:
		match alignment:
			HORIZONTAL_ALIGNMENT_CENTER:
				draw_x = pos.x - m.x * 0.5
			HORIZONTAL_ALIGNMENT_RIGHT:
				draw_x = pos.x - m.x
	var line_h := ascent + descent
	if not text.strip_edges().is_empty():
		var local := Rect2(draw_x, pos.y - ascent, maxf(m.x, 0.0), maxf(m.y, line_h))
		var box_local := Rect2(pos.x, pos.y - ascent, width if width > 0.0 else maxf(m.x, 1.0), maxf(m.y, line_h))
		var overflow := width > 0.0 and m.x > width + OVERFLOW_TOLERANCE
		_record_drawn(ci, local, text, box_local, sz, overflow)
	ci.draw_multiline_string(font, pos, text, alignment, width, sz, max_lines, modulate, brk_flags, justification_flags, direction, orientation)


static func _record_drawn(ci: CanvasItem, local: Rect2, text: String, box_local: Rect2, font_size: int, overflow: bool) -> void:
	if ci == null or not is_instance_valid(ci):
		return
	var id := ci.get_instance_id()
	var frame := Engine.get_process_frames()
	var entry := {"local": local, "box": box_local, "text": text, "font_size": font_size, "overflow": overflow}
	if _drawn.has(id):
		var rec: Dictionary = _drawn[id]
		if int(rec.get("frame", -1)) == frame:
			var items: Array = rec["items"]
			items.append(entry)
			rec["items"] = items
			return
	_drawn[id] = {"frame": frame, "items": [entry]}
