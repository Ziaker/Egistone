extends SceneTree
## Headless unit test for livestream phase 3: LiveBoss, LiveDonors, LiveTelemetry and LiveOverlay.
## Run: Godot_v4.7.2-stable_win64.exe --headless --path . -s res://tests/test_live_phase3.gd

const LiveBossScript = preload("res://scripts/live/live_boss.gd")
const LiveDonorsScript = preload("res://scripts/live/live_donors.gd")
const LiveTelemetryScript = preload("res://scripts/live/live_telemetry.gd")
const LiveOverlayScript = preload("res://scripts/live/live_overlay.gd")

const DONORS_PATH := "user://test_live_donors.json"
const TELEMETRY_PATH := "user://test_live_telemetry.csv"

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
	create_timer(30.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_live_phase3")
		quit(1))
	_run.call_deferred()


func _remove_user_file(path: String) -> void:
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _run() -> void:
	await process_frame
	_remove_user_file(DONORS_PATH)
	_remove_user_file(TELEMETRY_PATH)
	_test_boss()
	_test_donors()
	_test_donors_persistence()
	_test_telemetry()
	await _test_overlay()
	_remove_user_file(DONORS_PATH)
	_remove_user_file(TELEMETRY_PATH)
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_boss() -> void:
	var boss := LiveBossScript.new()
	check(boss.boss_level == 1 and boss.progress == 0 and boss.target == 100, "boss starts at Lv.1 0/100")
	var completed_events: Array = []
	var updated_events: Array = []
	boss.boss_completed.connect(func(level, next_target, source) -> void:
		completed_events.append([level, next_target, source]))
	boss.boss_updated.connect(func(level, progress, target) -> void:
		updated_events.append([level, progress, target]))
	check(not boss.add_progress(40, "gift"), "40 progress does not complete level 1")
	check(boss.progress == 40 and updated_events.size() == 1 and int(updated_events[0][1]) == 40,
		"boss_updated emitted with progress 40")
	check(boss.add_progress(60, "gift"), "60 more completes level 1")
	check(boss.boss_level == 2 and boss.progress == 0 and boss.target == 200, "level 2 starts at 0/200")
	check(completed_events.size() == 1 and int(completed_events[0][0]) == 1 and int(completed_events[0][1]) == 200 and str(completed_events[0][2]) == "gift",
		"boss_completed(1, 200, gift) emitted")
	check(boss.add_progress(250, "bot"), "250 progress completes level 2 with carry-over")
	check(boss.boss_level == 3 and boss.progress == 50 and boss.target == 300, "carry-over: level 3 starts at 50/300")
	check(completed_events.size() == 2 and int(completed_events[1][0]) == 2 and int(completed_events[1][1]) == 300,
		"boss_completed(2, 300, bot) emitted")
	check(boss.add_progress(750, "gift"), "750 progress crosses two levels")
	check(boss.boss_level == 5 and boss.progress == 100 and boss.target == 500, "multi-level carry-over to level 5 100/500")
	check(completed_events.size() == 4, "two extra boss_completed signals (4 total)")
	check(not boss.add_progress(0, "idle"), "zero progress does not complete")
	check(updated_events.size() == 5, "boss_updated emitted on every add_progress (%d)" % updated_events.size())
	check(not boss.add_progress(-80, "gift"), "negative progress does not complete")
	check(boss.boss_level == 5 and boss.progress == 100 and updated_events.size() == 6,
		"negative progress keeps boss state unchanged")
	boss.reset_boss()
	check(boss.boss_level == 1 and boss.progress == 0 and boss.target == 100, "reset_boss restores Lv.1 0/100")
	check(updated_events.size() == 7 and int(updated_events[6][0]) == 1, "reset emits boss_updated")
	boss.free()


func _test_donors() -> void:
	var d := LiveDonorsScript.new()
	d.record_gift("Ana", 50, "Rosa")
	d.record_gift("Bia", 100, "Coracao")
	d.record_gift("Ana", 70, "Galaxia")
	d.record_gift("Caio", 30, "Rosa")
	d.record_gift("Duda", 10, "TikTok")
	d.record_gift("Eva", 5, "Rosa")
	d.record_gift("Fabio", 1, "Rosa")
	var top := d.top_donors()
	check(top.size() == 5, "top_donors defaults to 5")
	check(str(top[0]["user"]) == "Ana" and int(top[0]["diamonds"]) == 120, "Ana sums diamonds (50+70=120) and leads")
	check(str(top[1]["user"]) == "Bia" and int(top[1]["diamonds"]) == 100, "second donor is Bia with 100")
	check(str(top[4]["user"]) == "Eva" and int(top[4]["diamonds"]) == 5, "fifth donor is Eva (Fabio outside top 5)")
	var top2 := d.top_donors(2)
	check(top2.size() == 2 and str(top2[0]["user"]) == "Ana" and str(top2[1]["user"]) == "Bia", "top_donors(2) returns top 2 sorted")
	check(d.top_donors(0).is_empty(), "top_donors(0) is empty")
	check(d.sanitize_name("xXPoRrAxX") == "Viajante", "offensive name is replaced by Viajante (case-insensitive)")
	check(d.sanitize_name("FUCK_master") == "Viajante", "English offensive word also blocked")
	d.record_gift("xXPoRrAxX", 999, "Galaxia")
	d.record_gift("Viajante", 1, "Rosa")
	var top_off := d.top_donors(1)
	check(str(top_off[0]["user"]) == "Viajante" and int(top_off[0]["diamonds"]) == 1000, "moderated donors merge under Viajante")
	var long_name := "abcdefghijklmnopqrstuvwxyz0123456789"
	check(d.sanitize_name(long_name).length() == 24 and d.sanitize_name(long_name) == "abcdefghijklmnopqrstuvwx",
		"name truncated to 24 chars")
	var multi := d.sanitize_name("Ana\nBia\r\nCaio")
	check(not multi.contains("\n") and not multi.contains("\r") and multi == "Ana Bia Caio", "line breaks cleaned from name")
	check(d.sanitize_name("Ana\tBia") == "Ana Bia", "tabs cleaned from name")
	check(d.sanitize_name("   ") == "Viajante", "empty name falls back to Viajante")


func _test_donors_persistence() -> void:
	var saved := LiveDonorsScript.new()
	saved.record_gift("Ana", 120, "Galaxia")
	saved.record_gift("Bia", 45, "Rosa")
	saved.record_gift("Ana", 5, "Rosa")
	check(saved.save_to(DONORS_PATH), "save_to writes user://test_live_donors.json")
	var loaded := LiveDonorsScript.new()
	check(loaded.load_from(DONORS_PATH), "load_from reads the saved JSON")
	var top := loaded.top_donors(5)
	check(top.size() == 2 and str(top[0]["user"]) == "Ana" and int(top[0]["diamonds"]) == 125, "loaded donors keep diamonds and sums")
	check(str(top[1]["user"]) == "Bia" and int(top[1]["diamonds"]) == 45, "loaded donors keep order")
	var missing := LiveDonorsScript.new()
	check(not missing.load_from("user://test_live_donors_missing.json"), "load_from returns false for a missing file")
	var bad := FileAccess.open(DONORS_PATH, FileAccess.WRITE)
	if bad != null:
		bad.store_string("{not json")
		bad.close()
	check(not missing.load_from(DONORS_PATH), "load_from returns false for invalid JSON")
	bad = FileAccess.open(DONORS_PATH, FileAccess.WRITE)
	if bad != null:
		bad.store_string(JSON.stringify({"donors": "nope"}))
		bad.close()
	check(not missing.load_from(DONORS_PATH), "load_from returns false when donors is not an array")
	bad = FileAccess.open(DONORS_PATH, FileAccess.WRITE)
	if bad != null:
		bad.store_string(JSON.stringify({"donors": [{"user": "Ana", "diamonds": "x"}]}))
		bad.close()
	check(not missing.load_from(DONORS_PATH), "load_from rejects malformed donor rows")
	bad = FileAccess.open(DONORS_PATH, FileAccess.WRITE)
	if bad != null:
		bad.store_string(JSON.stringify({"donors": [{"user": "xXPoRrAxX", "diamonds": 30, "gifts": 2}, {"user": "Viajante", "diamonds": 20, "gifts": 1}]}))
		bad.close()
	var merged := LiveDonorsScript.new()
	check(merged.load_from(DONORS_PATH), "load_from accepts moderated duplicate rows")
	var mt := merged.top_donors(5)
	check(mt.size() == 1 and int(mt[0]["diamonds"]) == 50 and int(mt[0]["gifts"]) == 3,
		"moderated duplicates merge diamonds and gifts on load")
	bad = FileAccess.open(DONORS_PATH, FileAccess.WRITE)
	if bad != null:
		bad.store_string(JSON.stringify({"donors": [{"user": "Ana", "diamonds": 10, "gifts": "x"}]}))
		bad.close()
	check(not merged.load_from(DONORS_PATH), "load_from rejects malformed gifts field")
	check(merged.top_donors(1).size() == 1 and int(merged.top_donors(1)[0]["diamonds"]) == 50,
		"failed load keeps previous donors")
	bad = FileAccess.open(DONORS_PATH, FileAccess.WRITE)
	if bad != null:
		bad.store_string(JSON.stringify({"donors": [{"user": "Ana", "diamonds": -5, "gifts": 1}]}))
		bad.close()
	check(not merged.load_from(DONORS_PATH), "load_from rejects negative diamonds")
	check(not saved.save_to("user://missing_dir_xyz_test/file.json"), "save_to returns false for an unwritable path")


func _test_telemetry() -> void:
	var telemetry := LiveTelemetryScript.new()
	var row := telemetry.format_row(1.5, "gift", "Ana", "3", 10, "Rosa")
	check(row == "1.500,gift,Ana,3,10,Rosa", "format_row basic columns (%s)" % row)
	var comma_row := telemetry.format_row(2.0, "gift", "Ana, Bia", "3", 10, "a,b")
	check(comma_row.contains("\"Ana, Bia\"") and comma_row.contains(",\"a,b\""), "format_row quotes fields with commas")
	var quote_row := telemetry.format_row(3.0, "gift", "A,\"B\"", "3", 10, "say \"hi\"")
	check(quote_row.contains("\"A,\"\"B\"\"\"") and quote_row.contains("\"say \"\"hi\"\"\""), "format_row doubles quotes and wraps fields")
	var nl_row := telemetry.format_row(4.0, "gift", "Ana", "3", 10, "linha1\nlinha2")
	check(nl_row.contains("\"linha1\nlinha2\""), "format_row wraps fields with newlines in quotes")
	check(not telemetry.format_row(5.0, "gift", "Ana", "3", 10, "ok").contains("\""), "plain fields are not quoted")
	telemetry.setup(TELEMETRY_PATH)
	check(telemetry.log_event("gift", "Ana", "3", 10, "Rosa"), "log_event writes to user://test_live_telemetry.csv")
	check(telemetry.log_event("bot", "bot", "swap", 0, "1,1"), "log_event appends a second row")
	var content := ""
	var tf := FileAccess.open(TELEMETRY_PATH, FileAccess.READ)
	if tf != null:
		content = tf.get_as_text()
		tf.close()
	var lines := content.split("\n", false)
	check(lines.size() == 3, "telemetry CSV has header + 2 rows (got %d lines)" % lines.size())
	check(lines.size() > 0 and lines[0] == "ts_sec,kind,user,tier,diamonds,detail", "telemetry CSV header is exact")
	check(lines.size() > 1 and lines[1].contains(",gift,Ana,3,10,Rosa"), "first telemetry row content")
	check(lines.size() > 2 and lines[2].contains(",bot,bot,swap,0,\"1,1\""), "second telemetry row escapes comma detail")
	var empty_file := FileAccess.open(TELEMETRY_PATH, FileAccess.WRITE)
	if empty_file != null:
		empty_file.close()
	check(telemetry.log_event("gift", "Ana", "3", 10, "Rosa"), "log_event writes into an existing empty file")
	var empty_content := ""
	var ef := FileAccess.open(TELEMETRY_PATH, FileAccess.READ)
	if ef != null:
		empty_content = ef.get_as_text()
		ef.close()
	var empty_lines := empty_content.split("\n", false)
	check(empty_lines.size() == 2 and empty_lines[0] == "ts_sec,kind,user,tier,diamonds,detail",
		"empty telemetry file receives header before first row")
	var bad_telemetry := LiveTelemetryScript.new()
	bad_telemetry.setup("user://missing_dir_xyz_test/telemetry.csv")
	check(not bad_telemetry.log_event("gift", "Ana", "3", 1, "Rosa"), "log_event returns false when the path cannot be opened")
	bad_telemetry.free()
	telemetry.free()


func _test_overlay() -> void:
	var boss := LiveBossScript.new()
	var donors := LiveDonorsScript.new()
	donors.record_gift("Ana", 120, "Rosa")
	var overlay := LiveOverlayScript.new()
	overlay.bind_phase3(boss, donors)
	root.add_child(overlay)
	await process_frame
	var donors_rect := overlay._donors_panel.get_global_rect()
	check(not donors_rect.intersects(overlay._banner.get_global_rect()),
		"TOP DOADORES panel does not intersect the gift banner rect")
	check(not donors_rect.intersects(overlay._bubble_panel.get_global_rect()),
		"TOP DOADORES panel does not intersect the scribe bubble rect")
	check(overlay._boss_title != null and overlay._boss_title.text == "Fera do Nilo · Nv. 1", "overlay shows initial boss title")
	check(overlay._boss_bar != null and is_equal_approx(overlay._boss_bar.max_value, 100.0), "overlay boss bar initial target 100")
	check(overlay._donors_label != null and overlay._donors_label.text.contains("Ana") and overlay._donors_label.text.contains("120"), "overlay shows donors from bind_phase3")
	overlay.update_boss(2, 30, 200)
	check(overlay._boss_title.text == "Fera do Nilo · Nv. 2", "update_boss updates title")
	check(is_equal_approx(overlay._boss_bar.max_value, 200.0) and is_equal_approx(overlay._boss_bar.value, 30.0), "update_boss updates progress bar")
	check(overlay._boss_value.text == "30 / 200", "update_boss updates numeric label")
	boss.add_progress(150, "gift")
	check(overlay._boss_title.text == "Fera do Nilo · Nv. 2" and is_equal_approx(overlay._boss_bar.value, 50.0), "boss_updated signal updates overlay (Lv.2 50/200)")
	var rows := []
	for i in 6:
		rows.append({"user": "Doador %d" % (i + 1), "diamonds": 100 - i * 10})
	overlay.update_donors(rows)
	var text := overlay._donors_label.text
	check(text.contains("1. Doador 1 · 100") and text.contains("5. Doador 5 · 60") and not text.contains("Doador 6"), "update_donors lists up to 5 donors")
	check(text.split("\n").size() == 5, "update_donors renders 5 rows")
	overlay.update_donors([])
	check(overlay._donors_label.text == "Sem doadores ainda.", "update_donors handles an empty list")
	check(_all_controls_ignore(overlay), "all overlay controls have mouse_filter IGNORE")
	var pre := LiveOverlayScript.new()
	pre.update_boss(4, 25, 400)
	pre.update_donors([{"user": "Pre", "diamonds": 7}])
	check(pre._boss_title == null and pre._donors_label == null, "update before _ready is safe before the UI exists")
	root.add_child(pre)
	await process_frame
	check(pre._boss_title.text == "Fera do Nilo · Nv. 4" and is_equal_approx(pre._boss_bar.value, 25.0),
		"update_boss before _ready is applied once the UI is built")
	check(pre._donors_label.text.contains("Pre") and pre._donors_label.text.contains("7"),
		"update_donors before _ready is applied once the UI is built")
	check(_all_controls_ignore(pre), "pre-ready overlay controls also ignore the mouse")
	pre.queue_free()
	await process_frame
	overlay.queue_free()
	boss.free()
	await process_frame


func _all_controls_ignore(node: Node) -> bool:
	if node is Control:
		var ctrl := node as Control
		if ctrl.mouse_filter != Control.MOUSE_FILTER_IGNORE:
			print("  mouse_filter not IGNORE on: ", ctrl.name, " (", ctrl.mouse_filter, ")")
			return false
	for child in node.get_children():
		if not _all_controls_ignore(child):
			return false
	return true
