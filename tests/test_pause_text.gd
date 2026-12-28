extends SceneTree
## Everything the pause writes fits its place: rows, lines, plate and pages.
## Run: python tools/debug/dbg.py test test_pause_text

const TIMEOUT_S := 90.0
const LOOKS := ["desert", "marble"]
const LANGS := ["pt_BR", "en"]
const SIZES := [0, 1, 2]
const ROWS := ["resume", "restart", "powers", "settings", "quit"]
const KEY_START := ["PAUSE_", "HUD_", "GOAL_", "EVENT_", "SET_", "MOD_", "STAR_"]
const RELICS := ["papyrus_scroll", "papyrus_scroll", "was_scepter", "feather_of_maat", "golden_scarab"]

var passes := 0
var fails := 0
var save
var settings
var G
var journey
var _key_re: RegEx

func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)

func _initialize() -> void:
	create_timer(TIMEOUT_S, true, false, true).timeout.connect(func():
		print("TIMEOUT: test_pause_text")
		quit(2))
	_run.call_deferred()

func _frames(n: int) -> void:
	for i in n:
		await process_frame

## Skips the boss opening cutscene and drives it to its end.
func _cutscene(g) -> void:
	if g.boss_scene == null:
		return
	g.boss_scene.skip()
	var n := 0
	while g.boss_scene != null and n < 600:
		g.boss_scene._process(1.0 / 60.0)
		n += 1

func _game(god: String, daily := false, data := {}, stage := ""):
	var g = G.new(god, daily, data, stage)
	root.add_child(g)
	g.skip_intro()
	_cutscene(g)
	return g

func _drop(g) -> void:
	if g != null and is_instance_valid(g):
		g.finalized = true
		g.free()

func _cap(l: Dictionary) -> Rect2:
	var px := float(l["px"])
	var at: Vector2 = l["at"]
	var sz: Vector2 = l["size"]
	return Rect2(Vector2(at.x, at.y - 0.66 * px), Vector2(sz.x, 0.70 * px))

func _touch(a: Rect2, b: Rect2) -> bool:
	if a.position.x > b.end.x + 0.01 or b.position.x > a.end.x + 0.01:
		return false
	return a.position.y <= b.end.y + 0.01 and b.position.y <= a.end.y + 0.01

func _label(base: String, out: Array) -> String:
	if out.is_empty():
		return base
	return base + " :: " + ", ".join(PackedStringArray(out.slice(0, 4)))

func _is_page_key(s: String) -> bool:
	return _key_re != null and _key_re.search(s) != null

func _check_rows(p, out: Array) -> void:
	var prev_bottom := -INF
	for id in ROWS:
		var b = p.buttons.get(id)
		var has_pad: bool = p.pads.has(id)
		if b == null or not b.visible:
			out.append("row %s hidden" % id)
		elif p.said(id).strip_edges() == "":
			out.append("row %s silent" % id)
		elif p.said(id) != String(b.text):
			out.append("row %s text" % id)
		if not has_pad:
			out.append("row %s pad" % id)
			continue
		var r: Rect2 = p.pads[id]
		if r.size.y < 64.0:
			out.append("row %s short" % id)
		if r.position.y < -0.01 or r.end.y > 1280.01:
			out.append("row %s out" % id)
		if r.position.y < prev_bottom - 0.01:
			out.append("row %s order" % id)
		prev_bottom = maxf(prev_bottom, r.end.y)
		if b != null:
			for l in p.lines:
				if String(l["key"]) != id:
					continue
				var wr := _cap(l)
				var inside: bool = wr.position.x >= r.position.x - 0.01 and wr.end.x <= r.end.x + 0.01
				inside = inside and wr.position.y >= r.position.y - 0.01 and wr.end.y <= r.end.y + 0.01
				if not inside:
					out.append("row %s word out" % id)
					break

func _check_lines(p, out: Array) -> void:
	var rects: Array = []
	for l in p.lines:
		var txt := String(l["text"])
		var px := float(l["px"])
		var cr := _cap(l)
		rects.append(cr)
		if txt.strip_edges() == "":
			out.append("empty line")
		if px < 12.0:
			out.append("px<12")
		if cr.position.x < 19.99 or cr.end.x > 700.01 or cr.position.y < -0.01 or cr.end.y > 1280.01:
			out.append("line out")
		for pre in KEY_START:
			if txt.begins_with(pre):
				out.append("key " + txt.left(10))
				break
	var touches := 0
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if _touch(rects[i], rects[j]):
				touches += 1
	if touches > 0:
		out.append("%d touches" % touches)

func _check_above(p, look: String, out: Array) -> void:
	if p.said("title").strip_edges() == "":
		out.append("title empty")
	if look == "desert":
		if p.said("left").strip_edges() == "":
			out.append("left empty")
		if p.said("right").strip_edges() == "":
			out.append("right empty")
	var resume_y := 1280.0
	if p.pads.has("resume"):
		resume_y = float(p.pads["resume"].position.y)
	for l in p.lines:
		var k := String(l["key"])
		var top_line: bool = k in ["title", "left", "right", "note", "goal"]
		if k.begins_with("star") and k.length() > 4:
			top_line = true
		if k.begins_with("rule") and k.length() > 4:
			top_line = true
		if top_line and _cap(l).end.y > resume_y + 0.01:
			out.append("%s low" % k)
	var blocks: Array = []
	for grp in ["note", "goal", "stars", "rules"]:
		var lo := INF
		var hi := -INF
		for l in p.lines:
			var k := String(l["key"])
			var hit: bool = k == grp
			if grp == "stars":
				hit = k.begins_with("star") and k.length() > 4
			elif grp == "rules":
				hit = k.begins_with("rule") and k.length() > 4
			if hit:
				var cr := _cap(l)
				lo = minf(lo, cr.position.y)
				hi = maxf(hi, cr.end.y)
		if lo < INF:
			blocks.append([grp, lo, hi])
	for i in range(1, blocks.size()):
		if float(blocks[i - 1][2]) > float(blocks[i][1]) + 0.01:
			out.append("%s before %s" % [blocks[i][0], blocks[i - 1][0]])

func _check_pause(g, p, look: String, kind: String, out: Array) -> void:
	_check_rows(p, out)
	_check_lines(p, out)
	_check_above(p, look, out)
	if kind == "stage":
		if p.said("goal") != String(journey.goal_text(g.stage)):
			out.append("goal mismatch")
		var asks: Array = journey.star_texts(g.stage).filter(func(c): return String(c) != "")
		for i in maxi(3, asks.size()):
			var key := "star%d" % i
			if i < asks.size():
				if p.said(key) != String(asks[i]):
					out.append("%s mismatch" % key)
			elif p.said(key) != "":
				out.append("%s extra" % key)
	if kind == "event":
		for i in 3:
			if p.said("rule%d" % i).strip_edges() == "":
				out.append("rule%d missing" % i)
		if p.said("note").strip_edges() == "":
			out.append("event note")
	if int(g.ascension) == 3 and p.said("note") != String(g._ascension_line()):
		out.append("ascension note")
	if look == "desert":
		var fr: Rect2 = p.frame
		if fr.size.y < 100.0:
			out.append("frame short")
		var first_top := INF
		for l in p.lines:
			if float(l["at"].y) > fr.end.y:
				first_top = minf(first_top, _cap(l).position.y)
		if first_top < INF and fr.end.y > first_top + 0.01:
			out.append("frame over text")

func _check_page_ui(p, page_id: String, out: Array) -> void:
	if p.page_ui == null:
		out.append("no page_ui")
		return
	var ui: Control = p.page_ui
	var labels: Array = ui.find_children("*", "Label", true, false)
	var first = null
	for l in labels:
		if not l.is_visible_in_tree():
			continue
		if first == null:
			first = l
		var r: Rect2 = l.get_global_rect()
		if r.position.x < 19.99 or r.end.x > 700.01:
			out.append("label x " + String(l.name))
		if _is_page_key(String(l.text)):
			out.append("key " + String(l.text).left(12))
		if l.get_theme_font_size("font_size") < 12:
			out.append("font small")
	if first == null and page_id == "settings":
		out.append("no labels")
	if page_id == "settings":
		var x0 := INF
		var x1 := -INF
		var controls: Array = [ui]
		controls.append_array(ui.find_children("*", "Control", true, false))
		for c in controls:
			if not c.is_visible_in_tree():
				continue
			var r: Rect2 = c.get_global_rect()
			x0 = minf(x0, r.position.x)
			x1 = maxf(x1, r.end.x)
		if x0 < -0.01 or x1 > 720.01 or x1 - x0 > 720.01:
			out.append("settings wide")
		if first != null:
			if p.said("title").strip_edges() == "":
				out.append("title empty")
			else:
				var lr: Rect2 = first.get_global_rect()
				var shift: Vector2 = p.position
				for l in p.lines:
					if String(l["key"]) != "title":
						continue
					var tr := _cap(l)
					tr.position += shift
					if _touch(tr, lr):
						out.append("title hits label")
						break

func _page_loop(g, tag: String) -> void:
	for look in LOOKS:
		save.active_transition = look
		for lang in LANGS:
			settings.set_value("language", lang)
			root.get_node("Locale").apply(lang)
			for sz in SIZES:
				settings.values["text_size"] = sz
				g._toggle_pause()
				var p = g.pause_layer
				if p == null:
					check(false, "pages %s %s %s size %d :: no pause" % [tag, look, lang, sz])
					continue
				p.finish()
				for page_id in ["powers", "settings"]:
					if page_id == "settings":
						p.close_page()
						p.finish()
						await _frames(1)
					p.open_page(page_id)
					p.finish()
					await _frames(3)
					var out: Array = []
					_check_page_ui(p, page_id, out)
					check(out.is_empty(), _label("pages %s %s %s size %d %s" % [tag, look, lang, sz, page_id], out))
				p.close_page()
				p.finish()
				await _frames(1)
				g._toggle_pause()
				await _frames(1)

func _check_run(g, tag: String, kind: String) -> void:
	await _frames(1)
	for look in LOOKS:
		save.active_transition = look
		for lang in LANGS:
			settings.set_value("language", lang)
			root.get_node("Locale").apply(lang)
			for sz in SIZES:
				settings.values["text_size"] = sz
				g._toggle_pause()
				var p = g.pause_layer
				var out: Array = []
				if p == null:
					out.append("no pause")
				else:
					p.finish()
					_check_pause(g, p, look, kind, out)
				check(out.is_empty(), _label("pause %s %s %s size %d" % [tag, look, lang, sz], out))
				g._toggle_pause()
				await _frames(1)
	if kind == "ascension" or kind == "event":
		if kind == "event":
			g.relics = RELICS.duplicate()
		await _page_loop(g, tag)

func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	settings = root.get_node("Settings")
	if save.path != "user://test_save.json" or save.run_path != "user://test_run.json":
		print("FAIL run with -- --fresh")
		quit(1)
		return
	G = load("res://scripts/game_3d.gd")
	journey = load("res://scripts/journey.gd")
	var old_lang := String(settings.values.get("language", "en"))
	var old_size = settings.values.get("text_size")
	var old_motion = settings.values.get("reduce_motion")
	var old_look := String(save.active_transition)
	var old_win: Vector2i = root.size
	_key_re = RegEx.new()
	_key_re.compile("[A-Z][A-Z0-9]*(?:_[A-Z0-9]+)+")
	root.size = Vector2i(720, 1600)
	await _frames(3)
	settings.values["reduce_motion"] = "off"
	save.clear_all_runs()

	var g = _game("ra")
	g.phase = 3
	await _check_run(g, "free ra", "free")
	_drop(g)
	g = _game("anubis")
	g.score = 12345678
	g.phase = 12
	g.ascension = 3
	await _check_run(g, "asc anubis", "ascension")
	_drop(g)
	for s in journey.stages():
		var sid := String(s.get("id", ""))
		g = _game(String(s.get("god", "ra")), false, {}, sid)
		await _check_run(g, "stage " + sid, "stage")
		_drop(g)
	var E = load("res://scripts/modes/daily_event.gd")
	E.forced_now = int(Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 12, "day": 26, "hour": 13, "minute": 0, "second": 0}))
	g = _game(String(E.current().god), true, {})
	g.event_mods = [4, 9, 12]
	await _check_run(g, "event", "event")
	_drop(g)
	E.forced_now = -1
	save.reset_progress()
	save.clear_all_runs()

	save.active_transition = old_look
	settings.set_value("language", old_lang)
	root.get_node("Locale").apply(old_lang)
	settings.values["text_size"] = old_size
	settings.values["reduce_motion"] = old_motion
	root.size = old_win
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
