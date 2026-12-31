extends SceneTree
## Tests for the Duat god-choice screen (scripts/ui/duat_choice.gd), the new Journey map
## (scripts/ui/journey_map.gd), and dead-key cleanup in locale/strings.csv.
## Run: godot --headless --path . -s res://tests/test_duat_choice.gd -- --fresh

var DuatChoice
var JourneyMap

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
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _reset_save() -> void:
	var save = root.get_node("Save")
	var settings = root.get_node("Settings")
	save.path = "user://test_duat_save.json"
	save.run_path = "user://test_duat_run.json"
	save._reset_fields()
	settings.path = "user://test_duat_settings.cfg"
	settings.values = settings.DEFAULTS.duplicate(true)
	for p in [save.path, save.run_path, save.stage_run_path(), settings.path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _run() -> void:
	await process_frame
	DuatChoice = load("res://scripts/ui/duat_choice.gd")
	JourneyMap = load("res://scripts/ui/journey_map.gd")
	_test_locale_keys()
	_test_map_layout()
	await _test_map_states()
	await _test_duat_locked_and_unlocked()
	await _test_menu_flow_keeps_selected()
	await _test_next_stage_asks()
	await _test_stage_keeps_god()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_locale_keys() -> void:
	var loc = root.get_node("Locale")
	for k in ["DUAT_ASK", "DUAT_HINT", "DUAT_PICK", "DUAT_ENTER"]:
		check(loc.text_in("en", k) != "" and loc.text_in("pt_BR", k) != "", "key %s exists in EN and pt_BR" % k)
	var keys := {}
	for k in loc.keys():
		keys[k] = true
	var stale := []
	for k in ["REGION_ISIS", "REGION_HORUS", "REGION_THOTH", "REGION_SEKHMET", "REGION_SET", "REGION_BASTET",
		"REGION_TITLE_ISIS", "REGION_TITLE_HORUS", "REGION_TITLE_THOTH", "REGION_TITLE_SEKHMET",
		"REGION_TITLE_SET", "REGION_TITLE_BASTET"]:
		if keys.has(k):
			stale.append(k)
	check(stale.is_empty(), "removed region keys deleted from strings.csv %s" % str(stale))
	# the other way round: every key written whole in a tr() of the scripts is still there
	var re := RegEx.create_from_string("tr\\(\"([A-Z][A-Z0-9_]*[A-Z0-9])\"\\)")
	var missing := []
	var files := _gd_files("res://scripts")
	for f in files:
		for m in re.search_all(FileAccess.get_file_as_string(f)):
			if not keys.has(m.get_string(1)) and not (m.get_string(1) in missing):
				missing.append(m.get_string(1))
	check(files.size() > 50 and missing.is_empty(), "every key used by the scripts exists (%d files) %s" % [files.size(), str(missing)])


func _gd_files(dir: String) -> Array:
	var out := []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_gd_files(dir.path_join(d)))
	return out


## The look of the map: nothing covers anything, and the way arrives at the door of the Duat without crossing its walls.
func _test_map_layout() -> void:
	var boxes := {}
	for rg in JourneyMap.PLATES:
		boxes[rg] = Rect2(Vector2((720.0 - JourneyMap.PLATE_SIZE.x) * 0.5, JourneyMap.PLATES[rg]), JourneyMap.PLATE_SIZE)
	var hits := []
	for id in JourneyMap.SPOTS:
		var d: float = JourneyMap.TABLET_FINALE if id == "duat_belly" else JourneyMap.TABLET
		var at: Vector2 = JourneyMap.SPOTS[id]
		var tablet := Rect2(at - Vector2(d, d) * 0.5, Vector2(d, d))
		var caption := Rect2(at + Vector2(-200, d * 0.5 + 10.0), Vector2(400, 52))   # the goal under it when it is the next one
		for rg in boxes:
			if boxes[rg].intersects(tablet) or boxes[rg].intersects(caption):
				hits.append(id + "/" + rg)
		if caption.end.y > JourneyMap.LENGTH:
			hits.append(id + "/end")
	check(hits.is_empty(), "no tablet or goal under a region plate %s" % str(hits))
	var walls: Rect2 = JourneyMap.GATE.grow(-8.0)
	walls.size.y -= 90.0                             # the steps in front of the door are open
	var line: PackedVector2Array = JourneyMap.route()
	var inside := 0
	var out := 0
	for p in line:
		inside += 1 if walls.has_point(p) else 0
		out += 1 if p.x < 20.0 or p.x > 700.0 else 0
	check(inside == 0 and out == 0, "the path goes round the walls of the Duat, inside the screen (%d, %d)" % [inside, out])
	check(line[line.size() - 1].distance_to(JourneyMap.SPOTS["duat_belly"]) < 1.0, "the path ends at the Duat's tablet")
	check(JourneyMap.GATE.size.x >= 540.0, "the gate of the Duat fills the map")


func _test_map_states() -> void:
	var map: Control = JourneyMap.new().setup({}, 0.0)
	root.add_child(map)
	await process_frame
	for st in Journey.stages():
		check(map.find_child("Stage_" + String(st.id), true, false) != null, "map has tablet for %s" % st.id)
	var b_ra1 := map.find_child("Stage_ra_1", true, false) as TextureButton
	var b_duat := map.find_child("Stage_duat_belly", true, false) as TextureButton
	check(b_ra1 != null and not b_ra1.disabled, "ra_1 starts playable")
	check(b_duat != null and b_duat.disabled, "duat_belly starts locked")
	check(absf(map.focus_y - JourneyMap.SPOTS["ra_1"].y) < 0.01, "map focuses ra_1 at start")
	map.free()

	var full := {"ra_1": 3, "ra_2": 3, "ra_3": 3, "ra_trial": 2, "anubis_1": 1, "anubis_2": 2, "anubis_3": 1, "anubis_trial": 1}
	var m2: Control = JourneyMap.new().setup(full, 0.0)
	root.add_child(m2)
	await process_frame
	var b_duat2 := m2.find_child("Stage_duat_belly", true, false) as TextureButton
	check(b_duat2 != null and not b_duat2.disabled, "duat_belly unlocks after anubis_trial")
	check(absf(m2.focus_y - JourneyMap.SPOTS["duat_belly"].y) < 0.01, "map focuses duat_belly when open")
	m2.free()


func _test_duat_locked_and_unlocked() -> void:
	_reset_save()
	var save = root.get_node("Save")
	var settings = root.get_node("Settings")
	settings.values["reduce_motion"] = true
	var dc: Control = DuatChoice.new().setup(1280.0, 0.0, 0.0)
	root.add_child(dc)
	await process_frame
	check(dc.can_enter("ra") and not dc.can_enter("anubis"), "Anubis locked until freed")
	dc.choose("anubis")
	check(dc.god == "", "cannot pick locked Anubis")
	check(dc._go.disabled, "confirm ribbon disabled before picking a god")
	dc.choose("ra")
	check((dc._side["anubis"] as CanvasItem).modulate == Color.WHITE, "what frees Anubis stays readable while Ra is lit")
	check(dc.god == "ra" and not dc._go.disabled, "picking Ra enables confirm ribbon")
	var entered_god := []
	dc.entered.connect(func(g: String): entered_god.append(g))
	dc.enter()
	check(entered_god == ["ra"], "enter emits Ra")
	dc.free()

	# Unlocked Anubis
	save.journey = {"ra_trial": 1, "anubis_trial": 1}
	save.unlocked_gods = ["anubis"]
	var dc2: Control = DuatChoice.new().setup(1600.0, 40.0, 20.0)
	root.add_child(dc2)
	await process_frame
	check(dc2.can_enter("anubis"), "Anubis bought with gold can enter the Duat")
	check(dc2._card("paper", 0) == dc2._cards.get("card_paper_0"), "the emblem cards keep their pictures (a freed one shows as a white square)")
	var r: Vector4 = dc2._leaf["anubis"].material.get_shader_parameter("region")
	check(r.y * 2000.0 >= dc2.ART.anubis.sky - 1.0 and r.y + r.w <= 1.001, "a tall leaf never shows the bare paper over Anubis")
	var chosen_ev := []
	dc2.chosen.connect(func(g: String): chosen_ev.append(g))
	dc2.choose("anubis")
	check(dc2.god == "anubis" and chosen_ev == ["anubis"], "choosing Anubis emits chosen")
	var closed_ev := []
	dc2.closed.connect(func(): closed_ev.append(true))
	(dc2.find_child("Back", true, false) as Button).pressed.emit()
	check(closed_ev == [true], "Back button emits closed")
	dc2.free()


func _test_menu_flow_keeps_selected() -> void:
	_reset_save()
	var save = root.get_node("Save")
	var settings = root.get_node("Settings")
	settings.values["reduce_motion"] = true
	save.selected_god = "ra"
	save.unlocked_gods = ["anubis"]
	save.journey = {"ra_1": 3, "ra_2": 3, "ra_3": 3, "ra_trial": 1, "anubis_1": 1, "anubis_2": 1, "anubis_3": 1, "anubis_trial": 1}
	var menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await process_frame
	var started := []
	menu.stage_pressed.connect(func(sid: String, gid: String): started.append([sid, gid]))
	menu.selected = "ra"
	menu.stack = ["journey"]
	menu._show(menu._build("journey"), false)
	await process_frame
	var b_duat := menu.screen.find_child("Stage_duat_belly", true, false) as TextureButton
	check(b_duat != null and not b_duat.disabled, "journey screen shows unlocked Duat tablet")
	menu.stack.append("duat")
	menu._show(menu._build("duat"), false)
	await process_frame
	var dc: Node = menu.screen.find_child("DuatChoice", true, false)
	check(dc != null, "DuatChoice opens from menu")
	dc.choose("anubis")
	dc.enter()
	check(started == [["duat_belly", "anubis"]], "entering Duat starts stage with chosen god (anubis)")
	check(menu.selected == "ra" and save.selected_god == "ra", "Duat choice does not alter Endless selected god")
	menu.free()


## "Next stage" after Anubis's Trial: the Duat still asks who enters, over the map.
func _test_next_stage_asks() -> void:
	_reset_save()
	var save = root.get_node("Save")
	root.get_node("Settings").values["reduce_motion"] = true
	save.journey = {"ra_trial": 1, "anubis_trial": 1}
	var game = load("res://scripts/game_3d.gd").new("anubis", false, {}, "anubis_trial")
	root.add_child(game)
	await process_frame
	var asked := []
	game.play_stage.connect(func(sid, gid): asked.append([sid, gid]))
	game._show_stage_won(2, 80, true)
	await process_frame
	for b in game.find_children("*", "Button", true, false):
		if (b as Button).text.to_lower() == TranslationServer.translate("STAGE_NEXT").to_lower():
			b.pressed.emit()
	check(asked == [["duat_belly", ""]], "next stage after Anubis's Trial names no god %s" % str(asked))
	game.free()
	var main = load("res://scripts/main.gd").new()
	root.add_child(main)
	await create_timer(0.1).timeout
	main.start_stage("duat_belly", "")
	await create_timer(1.0).timeout
	var m = main.current
	check(m.get("stack") is Array and m.stack == ["journey", "duat"], "without a god the stage opens the menu on the gate")
	check(m.screen.find_child("DuatChoice", true, false) != null, "the choice is on the screen")
	m.back()
	await process_frame
	check(m.stack == ["journey"] and m.screen.find_child("Stage_duat_belly", true, false) != null, "back from there is the map")
	main.free()


## The god chosen at the gate stays with the stage: in the retry, and when it is resumed from the file.
func _test_stage_keeps_god() -> void:
	_reset_save()
	var save = root.get_node("Save")
	save.selected_god = "ra"
	save.journey = {"ra_trial": 1, "anubis_trial": 1}
	var G = load("res://scripts/game_3d.gd")
	var game = G.new("anubis", false, {}, "duat_belly")
	root.add_child(game)
	for i in 3:
		await process_frame
	var again := []
	game.play_stage.connect(func(sid, gid): again.append([sid, gid]))
	game.ad_continue_used = true
	game._show_stage_lost()
	await process_frame
	for b in game.find_children("*", "Button", true, false):
		if (b as Button).text.to_lower() == TranslationServer.translate("STAGE_RETRY").to_lower():
			b.pressed.emit()
	check(again == [["duat_belly", "anubis"]], "retry keeps the god of the gate %s" % str(again))
	var data_node: Node = root.get_node("Data")
	data_node.JOURNEY_OPEN = true
	save.save_run(load("res://scripts/run_state.gd").serialize(game))
	game.free()
	var data: Dictionary = save.load_run()
	check(String(data.stage) == "duat_belly" and String(data.god) == "anubis", "the suspended Duat remembers its god")
	var main = load("res://scripts/main.gd").new()
	root.add_child(main)
	await create_timer(0.1).timeout
	main.continue_game(data)
	await create_timer(1.0).timeout
	check(main.current.get("god_id") == "anubis" and String(main.current.stage.id) == "duat_belly", "resumed with the god of the gate")
	check(save.selected_god == "ra", "and the god of Endless is still Ra")
	main.free()
	data_node.JOURNEY_OPEN = false
	save.clear_all_runs()
