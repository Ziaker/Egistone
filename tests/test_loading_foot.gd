extends SceneTree
## The foot of the loading (docs/decisions.md §23, creator 2026-12-24): what each button says and does, and that nothing touches the strip under them.
## Run: godot --headless --path . -s res://tests/test_loading_foot.gd -- --fresh
const FactsData := preload("res://scripts/transitions/facts_data.gd")
const Controls := preload("res://scripts/transitions/loading_controls.gd")

class Built:
	var is_built := true

var passes := 0
var fails := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var save = root.get_node("Save")
	var settings = root.get_node("Settings")
	var locale = root.get_node("Locale")
	save.path = "user://test_save.json"
	for lang in ["en", "pt_BR"]:
		locale.apply(lang)
		var ctrl = Controls.new()
		for k in ["LOAD_SELF", "LOAD_WAIT", "LOAD_NEXT"]:
			var lines: PackedStringArray = Controls.two_lines(ctrl.tr(k))
			check(ctrl.tr(k) != k and lines.size() == 2, "%s %s: two lines %s" % [lang, k, lines])
			var room: float = Controls.BTN.x - (50.0 if k != "LOAD_NEXT" else 48.0)
			check(Controls.words_width(lines) <= room, "%s %s: fits beside its icon (%.0f of %.0f)" % [lang, k, Controls.words_width(lines), room])
		var skip: float = Controls.words_width([ctrl.tr("LOAD_SKIP")])
		check(skip > 0.0 and skip + 50.0 <= Controls.BTN.x, "%s LOAD_SKIP: fits beside the board (%.0f)" % [lang, skip])
		ctrl.free()
	var sh := FileAccess.get_file_as_string("res://scripts/transitions/loading_band.gdshader")
	check(sh.contains("FLOOR = 62.0") and Controls.BTN_UP - 6.0 < 62.0 - 10.0, "the icons (up to %.0f) stay under the edge of the strip and its lines" % (Controls.BTN_UP - 6.0))
	for reduced in ["off", "on"]:
		settings.values["reduce_motion"] = reduced
		for id in Controls.KINDS:
			for h in [1280.0, 1600.0]:
				await _one(save, settings, id, h, reduced == "on")
	settings.values["reduce_motion"] = "off"
	settings.values["infinite_loading"] = false
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _one(save, settings, id: String, h: float, calm: bool) -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(720, int(h))
	root.add_child(vp)
	var host = load("res://scripts/transitions/transition_host.gd").new()
	vp.add_child(host)
	host.set_process(false)
	host._run = Built.new()
	host._tr_id = id
	save.active_transition = id
	settings.values["infinite_loading"] = false
	host._spawn_fx(null, Vector2(360, 900), true)
	host._fx.set_fact_entry(FactsData.ALL[0], "pt")
	host._build_controls()
	var c = host._controls
	var tag := "%s %d%s" % [id, h, " calm" if calm else ""]
	check(c.modulate.a == 0.0 if calm else c.position.y >= Controls.BAND_H, tag + ": it does not stand over the menu at once")
	host._ti = 6.0
	host._elapsed = 5.0
	host._fx.pose(6.0, -1000.0, host._load_k())
	host._sync_controls()
	check(c.modulate.a == 1.0 and c.position.y == 0.0, tag + ": then it is in its place")
	check(c._dots.visible and not c._btn_skip.visible and not c.infinite_on, tag + ": loading, the dots and no Skip")
	# every curiosity ends above the strip, and the dots of the drawing are whole: over it, or inside it
	var over: Array = []
	var cut: Array = []
	for e in FactsData.ALL:
		for lang in ["pt", "en"]:
			host._fx.set_fact_entry(e, lang)
			var box: Vector4 = host._fx.mats[-1].get_shader_parameter("words_box")
			if box.y + box.w > h - 77.0:
				over.append("%s %s" % [e.id, lang])
			host._sync_controls()
			var inside: float = c._band_mat.get_shader_parameter("row_y")
			var own: float = host._fx.mats[-1].get_shader_parameter("row_on")
			var up: float = host._fx.row_up
			if up > 0.0 and ((own > 0.0) == (inside > 0.0) or (own > 0.0 and up - 5.0 < 77.0)):
				cut.append("%s %s %.0f" % [e.id, lang, up])
	check(over.is_empty(), tag + ": every curiosity ends above the strip %s" % [over.slice(0, 4)])
	check(cut.is_empty(), tag + ": the dots of the drawing are drawn once and whole %s" % [cut.slice(0, 4)])
	c._btn_inf.pressed.emit()
	check(settings.values["infinite_loading"] == true and c.infinite_on, tag + ": the hourglass turns waiting on")
	host._elapsed = 9.0
	host._sync_controls()
	var a: Rect2 = Rect2(c._btn_inf.position, c._btn_inf.size)
	var b: Rect2 = Rect2(c._btn_next.position, c._btn_next.size)
	var s: Rect2 = Rect2(c._btn_skip.position, c._btn_skip.size)
	check(c._btn_skip.visible and not c._dots.visible and host._fx.mats[-1].get_shader_parameter("row_on") == 0.0, tag + ": ready and waiting, Skip instead of the dots")
	check(not a.intersects(b) and not b.intersects(s) and s.end.x <= 720.0 and s.end.y <= h, tag + ": three buttons, none over another")
	var was: int = host._curiosity_idx
	host._pool = FactsData.ALL.slice(0, 3)
	c._btn_next.pressed.emit()
	check(host._curiosity_idx != was, tag + ": the sheets bring another curiosity")
	host._run = null
	vp.free()
	await process_frame
