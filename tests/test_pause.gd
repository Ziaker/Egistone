extends SceneTree
## The pause screen of a run: looks, clock, pages, Restart and Quit, interruption, back key, sizes, nothing left.
## Run: python tools/debug/dbg.py test test_pause

const TIMEOUT_S := 90.0
const IDS := ["resume", "restart", "powers", "settings", "quit"]

var passes := 0
var fails := 0
var save
var settings
var G
var Data
var Trans


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(TIMEOUT_S, true, false, true).timeout.connect(func():
		print("TIMEOUT: test_pause")
		quit(2))
	_run.call_deferred()


func _game(data: Dictionary = {}, stage := "", skip := true):
	var g = G.new(String(data.get("god", "ra")), bool(data.get("daily", false)), data, stage)
	root.add_child(g)
	if skip:
		g.skip_intro()
	return g


func _frames(n: int) -> void:
	for i in n:
		await process_frame


## Puts the pause at rest and gives the run back at once.
func _back(g, p) -> void:
	if not is_instance_valid(p):
		return
	p.finish()
	if g.pause_layer == p:
		p.take("resume")
		p.finish()


## The pages glue some words with characters that are not ordinary spaces (`tie`), so that no line ends badly: read here as plain text.
func _labels_text(ui: Control) -> String:
	var out := ""
	for c in ui.find_children("*", "Label", true, false):
		out += String(c.get("text")).replace("\u00a0", " ").replace("\u2060", "") + "\n"
	return out


func _clock(g, tid: String) -> void:
	save.active_transition = tid
	var want_gate := 1.2 if tid == "marble" else 1.1
	# a Quit during the opening does nothing
	g._toggle_pause()
	var p = g.pause_layer
	var hits := [0]
	var cb := func(): hits[0] += 1
	g.back_to_menu.connect(cb)
	await _frames(10)
	check(is_equal_approx(float(p.gate), want_gate), "%s: the rows wait %.2f s" % [tid, want_gate])
	p.take("quit")
	await _frames(60)
	check(g.pause_layer == p and not p.leaving, "%s: Quit during the opening does nothing" % tid)
	check(hits[0] == 0, "%s: Quit during the opening emits nothing" % tid)
	g.back_to_menu.disconnect(cb)
	_back(g, p)
	await _frames(3)
	# Continue during the opening is remembered and gives the run back by itself
	g._toggle_pause()
	p = g.pause_layer
	await _frames(10)
	var gate := float(p.gate)
	p.take("resume")
	check(g.pause_layer == p, "%s: Continue during the opening does not leave at once" % tid)
	var n := 10
	while g.pause_layer != null and n < 240:
		await process_frame
		n += 1
	var sec := float(n) / 60.0
	check(g.pause_layer == null, "%s: Continue during the opening gives the run back by itself" % tid)
	check(sec >= gate and sec <= gate + 1.3, "%s: the run comes back between gate and gate + 1.3 s" % tid)
	check(g.board.running, "%s: the board runs after a queued Continue" % tid)
	await _frames(3)
	# at rest Continue takes the way out, and the board waits for its end
	g._toggle_pause()
	p = g.pause_layer
	p.finish()
	check(not g.board.running, "%s: the board is stopped while paused" % tid)
	p.take("resume")
	n = 0
	var held := true
	while g.pause_layer != null and n < 180:
		await process_frame
		n += 1
		if n == 36 and (g.pause_layer == null or g.board.running):
			held = false
	check(held and n > 36, "%s: the run is still held 0.6 s after Continue" % tid)
	check(float(n) / 60.0 > 0.6 and float(n) / 60.0 < 1.1, "%s: the way out takes more than 0.6 and less than 1.1 s" % tid)
	check(g.pause_layer == null and g.board.running, "%s: the run goes on after the way out" % tid)
	var freed := 0
	while is_instance_valid(p) and freed < 60:
		await process_frame
		freed += 1
	check(not is_instance_valid(p), "%s: the screen is freed" % tid)
	check(freed <= 30, "%s: the screen is freed within 0.5 s" % tid)
	await _frames(3)
	# Continue twice gives the run back once and it stays
	g._toggle_pause()
	p = g.pause_layer
	p.finish()
	p.take("resume")
	p.take("resume")
	await _frames(120)
	check(g.pause_layer == null and g.board.running, "%s: Continue twice gives the run back once and it stays" % tid)
	await _frames(3)
	# reduced motion: the opening answers and the way out is quick
	settings.values["reduce_motion"] = "on"
	g._toggle_pause()
	p = g.pause_layer
	check(p.still, "%s: reduced motion stills the screen" % tid)
	var opened := 0
	while p.t <= 0.0 and opened < 40:
		await process_frame
		opened += 1
	check(p.t > 0.0 and float(opened) / 60.0 < 0.35, "%s: reduced motion opens in less than 0.35 s" % tid)
	check(p.t < float(p.gate), "%s: the reduced screen answers before its gate" % tid)
	p.take("resume")
	var out := 0
	while g.pause_layer != null and out < 60:
		await process_frame
		out += 1
	check(g.pause_layer == null, "%s: reduced motion lets the run go at once" % tid)
	check(float(out) / 60.0 < 0.35, "%s: reduced motion ends in less than 0.35 s" % tid)
	settings.values["reduce_motion"] = "off"
	await _frames(3)


func _pages(g, tid: String) -> void:
	save.active_transition = tid
	g.relics = ["papyrus_scroll", "papyrus_scroll", "was_scepter"]
	g._toggle_pause()
	var p = g.pause_layer
	p.finish()
	p.open_page("powers")
	p.finish()
	check(p.page == "powers", "%s: Powers opens" % tid)
	check(p.buttons["back"].visible, "%s: the back row shows on Powers" % tid)
	var rows_hidden := true
	for id in IDS:
		if p.buttons[id].visible:
			rows_hidden = false
	check(rows_hidden, "%s: the five rows hide on Powers" % tid)
	var ui: Control = p.page_ui
	check(ui != null, "%s: Powers has a page" % tid)
	if ui != null:
		var txt := _labels_text(ui)
		var all_spells := true
		for sid in g.spells.order:
			var nm: String = g.tr(Data.spell_def(sid).name_key)
			if not txt.contains(nm):
				all_spells = false
		check(all_spells, "%s: Powers names every spell" % tid)
		check(txt.contains("x2"), "%s: Powers shows a relic twice" % tid)
		check(txt.contains(String(Data.synergy_name("rhythm_of_the_nile"))), "%s: Powers names the synergy" % tid)
	var ui_before: Control = p.page_ui
	p.open_page("settings")
	check(p.page == "powers" and p.page_ui == ui_before, "%s: Settings does nothing while Powers is open" % tid)
	p.back()
	p.finish()
	check(p.page == "" and p.page_ui == null, "%s: back leaves Powers for the choices" % tid)
	var rows_back := true
	for id in IDS:
		if not p.buttons[id].visible:
			rows_back = false
	check(rows_back, "%s: the five rows come back" % tid)
	check(g.pause_layer == p and not g.board.running, "%s: the run stays paused on the choices" % tid)
	settings.values["haptics"] = true
	p.open_page("settings")
	p.finish()
	check(p.page == "settings" and p.page_ui != null, "%s: Settings opens" % tid)
	ui = p.page_ui
	if ui != null:
		var sliders_ok := true
		for key in ["volume_master", "volume_music", "volume_sfx", "shake"]:
			var bar = ui.find_child(key, true, false)
			if bar == null or not (bar is HSlider):
				sliders_ok = false
				continue
			if absf(float(bar.value) - float(settings.values[key])) > 0.001:
				sliders_ok = false
		check(sliders_ok, "%s: each slider starts with its setting" % tid)
		var music = ui.find_child("volume_music", true, false)
		if music != null:
			music.value = 0.35
		check(music != null and absf(float(settings.values["volume_music"]) - 0.35) <= 0.001, "%s: moving a slider writes its setting" % tid)
		var flash = ui.find_child("flash_mode", true, false)
		var rb = flash.find_child("reduced", true, false) if flash != null else null
		check(rb != null and rb is Button, "%s: flash_mode offers reduced" % tid)
		if rb != null:
			rb.pressed.emit()
		check(settings.values["flash_mode"] == "reduced", "%s: pressing reduced writes flash_mode" % tid)
		var hap = ui.find_child("haptics", true, false)
		var fb = hap.find_child("false", true, false) if hap != null else null
		check(fb != null and fb is Button, "%s: haptics offers false" % tid)
		if fb != null:
			fb.pressed.emit()
		check(settings.values["haptics"] == false, "%s: pressing false writes haptics" % tid)
	p.back()
	p.finish()
	check(p.page == "", "%s: back leaves Settings" % tid)
	p.open_page("powers")
	await _frames(5)
	check(p.busy, "%s: the page turn is busy" % tid)
	p.take("back")
	await _frames(2)
	check(p.page == "powers", "%s: nothing answers while a page turns" % tid)
	p.finish()
	check(not p.busy, "%s: the page turn ends" % tid)
	p.back()
	p.finish()
	check(p.page == "" and p.page_ui == null, "%s: the page closes" % tid)
	p.open_page("settings")
	p.finish()
	p.leave()
	p.finish()
	await _frames(3)
	check(g.pause_layer == null, "%s: leaving from a page closes the pause" % tid)
	_back(g, p)
	await _frames(3)


func _touch(p, id: String, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	ev.position = p.position + (p.pads[id] as Rect2).get_center()
	ev.global_position = ev.position
	root.push_input(ev, true)


func _early_press(g, tid: String) -> void:
	save.active_transition = tid
	g._toggle_pause()
	var p = g.pause_layer
	var back_hits := [0]
	var on_back := func(): back_hits[0] += 1
	g.back_to_menu.connect(on_back)
	var n := 0
	while p.t <= 0.3 and n < 60:
		await process_frame
		n += 1
	_touch(p, "quit", true)
	n = 0
	while p.t <= p.gate + 0.2 and n < 120:
		await process_frame
		n += 1
	_touch(p, "quit", false)
	await _frames(40)
	check(back_hits[0] == 0, "%s: an early press on Quit does nothing" % tid)
	check(g.pause_layer == p and not p.leaving and not p.busy, "%s: the pause stays at rest after the early Quit press" % tid)
	_touch(p, "powers", true)
	await _frames(3)
	_touch(p, "powers", false)
	p.finish()
	check(p.page == "powers", "%s: a normal press on Powers still works" % tid)
	p.back()
	p.finish()
	_back(g, p)
	await _frames(30)
	g._toggle_pause()
	p = g.pause_layer
	n = 0
	while p.t <= 0.3 and n < 60:
		await process_frame
		n += 1
	_touch(p, "resume", true)
	n = 0
	while p.t <= p.gate + 0.2 and n < 120:
		await process_frame
		n += 1
	_touch(p, "resume", false)
	n = 0
	while g.pause_layer != null and n < 120:
		await process_frame
		n += 1
	check(g.pause_layer == null and g.board.running, "%s: an early press on Continue still resumes the run" % tid)
	g.back_to_menu.disconnect(on_back)


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	settings = root.get_node("Settings")
	Data = root.get_node("Data")
	Trans = load("res://scripts/transitions/trans_data.gd")
	if save.path != "user://test_save.json" or save.run_path != "user://test_run.json":
		print("FAIL run with -- --fresh")
		quit(1)
		return
	G = load("res://scripts/game_3d.gd")
	var orig_size: Vector2i = root.size
	var orig_trans: String = save.active_transition
	var orig_vals := {}
	for key in ["reduce_motion", "flash_mode", "haptics", "volume_master", "volume_music", "volume_sfx", "shake"]:
		orig_vals[key] = settings.values.get(key)
	settings.values["reduce_motion"] = "off"
	# the look follows the equipped loading
	check(Trans.pause_of("anything unknown").ends_with("pause_plate.gd"), "an unknown loading ends in pause_plate.gd")
	var want_looks := {"desert": "pause_plate.gd", "grains": "pause_plate.gd", "suns": "pause_plate.gd", "marble": "pause_ink.gd"}
	var g = _game({}, "", true)
	var p = null
	for tid in ["desert", "grains", "suns", "marble"]:
		save.active_transition = tid
		g._toggle_pause()
		p = g.pause_layer
		var want: String = "res://scripts/ui/" + want_looks[tid]
		check(p != null and p.get_script().resource_path == want, "%s: the pause uses %s" % [tid, want_looks[tid]])
		_back(g, p)
		await _frames(3)
	for tid in ["desert", "marble"]:
		await _clock(g, tid)
	for tid in ["desert", "marble"]:
		await _pages(g, tid)
	for tid in ["desert", "marble"]:
		await _early_press(g, tid)
	# Restart and Quit
	var g2 = _game({}, "", true)
	var menu_hits := [0]
	g2.back_to_menu.connect(func(): menu_hits[0] += 1)
	g2._toggle_pause()
	var p2 = g2.pause_layer
	p2.finish()
	p2.take("quit")
	p2.take("quit")
	p2.take("quit")
	await _frames(40)
	check(menu_hits[0] == 1, "Quit pressed three times emits back_to_menu once")
	var saved = save.load_run()
	check(typeof(saved) == TYPE_DICTIONARY and not saved.is_empty(), "Quit keeps the saved run")
	await _frames(3)
	g2.finalized = true
	g2.free()
	save.clear_all_runs()
	var g3 = _game({}, "", true)
	var again := []
	g3.play_again.connect(func(god, daily): again.append([god, daily]))
	g3._toggle_pause()
	var p3 = g3.pause_layer
	p3.finish()
	p3.take("restart")
	p3.finish()
	await _frames(3)
	check(again.size() == 1, "Restart of a free run emits play_again once")
	g3.finalized = true
	g3.free()
	var g4 = _game({}, "ra_1", true)
	var staged := []
	g4.play_stage.connect(func(id, _god): staged.append(String(id)))
	g4._toggle_pause()
	var p4 = g4.pause_layer
	p4.finish()
	p4.take("restart")
	p4.finish()
	await _frames(3)
	check(staged.size() == 1 and staged[0] == "ra_1", "Restart of stage ra_1 emits play_stage with ra_1")
	g4.finalized = true
	g4.free()
	# the app left while the pause is on its way out
	g._toggle_pause()
	p = g.pause_layer
	p.finish()
	p.take("resume")
	await _frames(10)
	g.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	await _frames(90)
	check(is_instance_valid(p) and g.pause_layer == p, "after leaving the app the run stays paused")
	check(is_instance_valid(p) and not p.leaving, "after leaving the app leaving is false")
	check(is_instance_valid(p) and not p.busy, "after leaving the app busy is false")
	check(is_instance_valid(p) and is_equal_approx(p.modulate.a, 1.0), "after leaving the app the screen is fully there")
	check(not g.board.running, "after leaving the app the board is stopped")
	if is_instance_valid(p) and g.pause_layer == p:
		p.take("resume")
		p.finish()
	check(g.pause_layer == null and g.board.running, "Continue gives the run back after the interruption")
	await _frames(3)
	# the back key of the phone
	g.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	p = g.pause_layer
	check(p != null and not g.board.running, "the back key opens the pause")
	if p != null:
		p.finish()
		p.open_page("powers")
		p.finish()
		g.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		p.finish()
		check(p.page == "" and p.page_ui == null and g.pause_layer == p, "the back key leaves a page for the choices")
		g.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		p.finish()
		check(g.pause_layer == null and g.board.running, "the back key on the choices gives the run back")
		await _frames(3)
	# tall phones
	root.size = Vector2i(720, 1280)
	await _frames(5)
	g._toggle_pause()
	p = g.pause_layer
	p.finish()
	root.size = Vector2i(720, 1600)
	await _frames(6)
	check(is_equal_approx(p.position.y, 160.0), "on a 1600 screen the pause sits at y 160")
	var rect: ColorRect = null
	for c in p.get_children():
		if c is ColorRect:
			rect = c
			break
	check(rect != null, "the pause has a ColorRect")
	if rect != null:
		var xf: Transform2D = rect.get_global_transform_with_canvas()
		var top_y: float = xf.origin.y
		var bottom_y: float = (xf * rect.size).y
		check(top_y <= 0.5 and bottom_y >= 1599.5, "the picture covers the tall screen from top to bottom")
	root.size = Vector2i(720, 1280)
	await _frames(6)
	check(is_equal_approx(p.position.y, 0.0), "back on 1280 the pause sits at y 0")
	_back(g, p)
	await _frames(3)
	# nothing is left behind
	await _frames(30)
	var views: int = root.find_children("*", "SubViewport", true, false).size()
	var leftovers: Array = []
	var orphans_second := 0
	for i in 16:
		g._toggle_pause()
		var pp = g.pause_layer
		pp.finish()
		if i % 2 == 1:
			pp.open_page("powers")
			pp.finish()
		if i % 3 == 2:
			pp.open_page("settings")
			pp.finish()
		g._toggle_pause()
		await _frames(30)
		var found: Array = []
		for c in g.get_children():
			if c is CanvasLayer and c.layer == 6:
				found.append(c)
		for n in root.find_children("*", "", true, false):
			var s = n.get_script()
			if s != null and String(s.resource_path).contains("/ui/pause_") and not found.has(n):
				found.append(n)
		for n in found:
			var sc = n.get_script()
			var path := ""
			if sc != null:
				path = String(sc.resource_path)
			leftovers.append(n.get_class() + " " + path)
		if i == 1:
			orphans_second = int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	var first_three: Array = leftovers.slice(0, 3)
	check(leftovers.is_empty(), "sixteen openings leave no pause node behind (%d left, first: %s)" % [leftovers.size(), ", ".join(PackedStringArray(first_three))])
	var views_end: int = root.find_children("*", "SubViewport", true, false).size()
	var orphans_last := int(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT))
	check(views_end == views, "the SubViewport count ends where it began (%d -> %d)" % [views, views_end])
	check(orphans_last <= orphans_second, "orphan nodes do not grow after the second cycle (%d -> %d)" % [orphans_second, orphans_last])
	check(g.pause_layer == null and g.board.running, "the run is going on at the end")
	# put everything back
	save.active_transition = orig_trans
	root.size = orig_size
	for key in orig_vals:
		if orig_vals[key] != null:
			settings.values[key] = orig_vals[key]
	save.clear_all_runs()
	g.finalized = true
	g.free()
	await _frames(2)
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
