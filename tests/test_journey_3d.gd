extends SceneTree
## Journey mode in the 3D run (scripts/game_3d.gd): every stage tracks its goal, shows the win panel
## and records progress; topping out shows the lose panel. Run:
## godot --headless --path . -s res://tests/test_journey_3d.gd -- --fresh

const TIMEOUT_S := 120.0

var passes := 0
var fails := 0
var game
var save
var stage_events: Array = []
var back_events := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _initialize() -> void:
	var killer := create_timer(TIMEOUT_S, true, false, true)
	killer.timeout.connect(_on_timeout)
	_run.call_deferred()


func _on_timeout() -> void:
	print("TIMEOUT: test_journey_3d exceeded %.0f s" % TIMEOUT_S)
	quit(2)


func _run() -> void:
	await process_frame
	var game_script = load("res://scripts/game_3d.gd")
	save = root.get_node("Save")
	var settings: Node = root.get_node("Settings")
	if save.path != "user://test_save.json" or settings.path != "user://test_settings.cfg":
		save.path = "user://test_save.json"
		save.run_path = "user://test_run.json"
		save._reset_fields()
		settings.path = "user://test_settings.cfg"
		settings.values = settings.DEFAULTS.duplicate(true)
		for p in [save.path, save.run_path, settings.path]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	game = game_script.new("ra", false, {}, String(Journey.stages()[0].id))
	root.add_child(game)
	game.play_stage.connect(func(sid, gid): stage_events.append([sid, gid]))
	game.back_to_menu.connect(func(): back_events += 1)
	await _wait(0.3)
	check(save.path == "user://test_save.json", "test uses the test save file")
	check(root.get_node("Settings").path == "user://test_settings.cfg", "test uses the test settings file")
	var stages: Array = Journey.stages()
	check(stages.size() == 9, "9 Journey stages: Ra 4 + Anubis 4 + Duat (%d)" % stages.size())
	for st in stages:
		_test_stage(st)
	for st in stages:
		var g = game_script.new("ra", false, {}, String(st.id))
		check(String(g.stage.get("id", "")) == String(st.id), "%s: _init binds the stage" % String(st.id))
		g.free()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _has_label(root_node: Node, text: String) -> bool:
	for n in root_node.find_children("*", "Label", true, false):
		if (n as Label).text == text:
			return true
	return false


## The win panel stamps each star as its own label: count the earned (★) and empty (☆) ones.
func _count_labels(root_node: Node, text: String) -> int:
	var n_found := 0
	for n in root_node.find_children("*", "Label", true, false):
		if (n as Label).text == text:
			n_found += 1
	return n_found


func _find_button(root_node: Node, text: String) -> Button:
	for n in root_node.find_children("*", "Button", true, false):
		if (n as Button).text == text:
			return n as Button
	return null


func _goal_target_of(goal: Dictionary) -> int:
	match String(goal.type):
		"score", "boss":
			return int(goal.target)
		"symbol", "chains":
			return int(goal.count)
		"survive":
			return int(goal.seconds)
	return 1


func _reset_game(st: Dictionary) -> void:
	game._close_results()
	Engine.time_scale = 1.0
	game.stage = st
	game.game_over = false
	game.paused = false
	game.choosing_upgrade = false
	game.collapse = false
	game.finalized = false
	game.ad_continue_used = false
	game.free_retries = 0
	game.score = 0
	game.shown_score = 0.0
	game.time = 0.0
	game.run_time = 0.0
	game.stage_symbols = 0
	game.chains_made = 0
	game.scales_run = 0
	game.seq_level = 0
	game.seq_timer = 0.0
	game.board.running = true
	game.board.over = false
	game.board.chain = 1
	game.board.last_clear_from_move = false


func _set_progress(st: Dictionary, value: int) -> void:
	match String(st.goal.type):
		"score", "boss":
			game.score = value
		"symbol":
			game.stage_symbols = value
		"chains":
			game.chains_made = value
		"survive":
			game.run_time = float(value)


func _test_stage(st: Dictionary) -> void:
	var sid := String(st.id)
	var goal: Dictionary = st.goal
	var target := _goal_target_of(goal)
	var half := maxi(1, target / 2)
	_reset_game(st)
	check(game._goal_target() == target, "%s: goal target %d" % [sid, target])
	check(game._goal_value() == 0, "%s: goal starts at zero" % sid)
	_set_progress(st, half)
	game._process(0.0)
	var stone_ui = load("res://scripts/ui/stone_ui.gd")
	var progress := "%s / %s" % [stone_ui.group(mini(half, target)), stone_ui.group(target)]
	if String(goal.type) == "survive":
		progress = "%s / %s" % [Journey.clock(mini(half, target)), Journey.clock(target)]   # the time reads as a clock
	check(game._goal_value() == half, "%s: goal value tracks progress (%d)" % [sid, half])
	check(game._goal_progress_text() == progress, "%s: progress text %s" % [sid, progress])
	check(game.phase_lbl.text == progress, "%s: HUD shows progress" % sid)

	_reset_game(st)
	match String(goal.type):
		"score", "boss":
			game.score = target
			if String(goal.type) == "boss":
				game._stage_won()
			else:
				game._check_stage()
		"symbol":
			game.board.cells_destroyed.emit(target, {int(goal.symbol): target}, {}, "", true, Vector2(360, 640))
			game._check_stage()
		"chains":
			for i in target:
				game.board.chain_finished.emit(2)
			game._check_stage()
		"survive":
			game.board.scales_cracked.emit(1, 1)
			check(game.scales_run == 1, "%s: cracked scales are tracked" % sid)
			game.run_time = float(target)
			game._process(0.0)
	var stars: int = Journey.stars_for(st, game.run_time, game.scales_run)
	check(game.game_over, "%s: winning ends the run" % sid)
	check(game.results != null, "%s: win panel is shown" % sid)
	check(int(save.journey.get(sid, 0)) == stars, "%s: progress and %d star(s) recorded" % [sid, stars])
	if game.results != null:
		check(_has_label(game.results, StoneUi.sentence(TranslationServer.translate("STAGE_CLEARED"))), "%s: win panel title" % sid)
		check(_has_label(game.results, Journey.goal_text(st)), "%s: win panel shows the goal" % sid)
		check(game.results.get_child(0).stars_shown() == Vector2i(stars, 3), "%s: win panel shows the stars" % sid)
		check(_find_button(game.results, TranslationServer.translate("STAGE_RETRY")) != null, "%s: win panel has retry" % sid)
		check(_find_button(game.results, TranslationServer.translate("OVER_MENU")) != null, "%s: win panel has menu" % sid)
		var all: Array = Journey.stages()
		var idx := all.find(st)
		var next_expected := idx >= 0 and idx + 1 < all.size()
		check((_find_button(game.results, TranslationServer.translate("STAGE_NEXT")) != null) == next_expected,
			"%s: next-stage button matches whether another stage follows" % sid)
	if sid == String(Journey.stages()[0].id):
		_test_win_signals(st)

	_reset_game(st)
	_set_progress(st, half)
	var stars_before := int(save.journey.get(sid, 0))
	var runs_before: int = save.stat("runs")
	game._on_topped_out()
	check(game.game_over, "%s: topping out ends the stage" % sid)
	check(game.results != null, "%s: lose panel is shown" % sid)
	check(int(save.journey.get(sid, 0)) == stars_before, "%s: losing keeps recorded progress" % sid)
	check(save.stat("runs") == runs_before + 1, "%s: losing records a run" % sid)
	if game.results != null:
		check(_has_label(game.results, StoneUi.sentence(TranslationServer.translate("STAGE_LOST"))), "%s: lose panel title" % sid)
		check(_has_label(game.results, Journey.goal_text(st)), "%s: lose panel shows the goal" % sid)
		var lost_progress: String = TranslationServer.translate("STAGE_PROGRESS") % progress
		check(_has_label(game.results, lost_progress), "%s: lose panel shows progress" % sid)
		check(_find_button(game.results, TranslationServer.translate("STAGE_RETRY")) != null, "%s: lose panel has retry" % sid)
		check(_find_button(game.results, TranslationServer.translate("OVER_MENU")) != null, "%s: lose panel has menu" % sid)
	if sid == String(Journey.stages()[0].id):
		_test_lose_signals(st)


func _test_win_signals(st: Dictionary) -> void:
	var all: Array = Journey.stages()
	var i := all.find(st)
	var next_btn := _find_button(game.results, TranslationServer.translate("STAGE_NEXT"))
	if next_btn != null and i >= 0 and i + 1 < all.size():
		var nxt: Dictionary = all[i + 1]
		stage_events.clear()
		next_btn.pressed.emit()
		var expected_god := String(nxt.god) if String(nxt.god) != "" else String(game.god_id)
		check(stage_events.size() == 1 and String(stage_events[0][0]) == String(nxt.id) and String(stage_events[0][1]) == expected_god,
			"%s: next stage emits play_stage(%s, %s)" % [String(st.id), String(nxt.id), expected_god])
	var retry := _find_button(game.results, TranslationServer.translate("STAGE_RETRY"))
	if retry != null:
		stage_events.clear()
		retry.pressed.emit()
		check(stage_events.size() == 1 and String(stage_events[0][0]) == String(st.id) and String(stage_events[0][1]) == String(game.god_id),
			"%s: retry emits play_stage with the same stage" % String(st.id))
	var menu_btn := _find_button(game.results, TranslationServer.translate("OVER_MENU"))
	if menu_btn != null:
		var before := back_events
		menu_btn.pressed.emit()
		check(back_events == before + 1, "%s: menu returns to the main menu" % String(st.id))


func _test_lose_signals(st: Dictionary) -> void:
	check(_find_button(game.results, TranslationServer.translate("OVER_CONTINUE_AD")) != null,
		"%s: lose panel offers the ad continue" % String(st.id))
	var retry := _find_button(game.results, TranslationServer.translate("STAGE_RETRY"))
	if retry != null:
		stage_events.clear()
		retry.pressed.emit()
		check(stage_events.size() == 1 and String(stage_events[0][0]) == String(st.id) and String(stage_events[0][1]) == String(game.god_id),
			"%s: lose retry emits play_stage with the same stage" % String(st.id))
	var menu_btn := _find_button(game.results, TranslationServer.translate("OVER_MENU"))
	if menu_btn != null:
		var before := back_events
		menu_btn.pressed.emit()
		check(back_events == before + 1, "%s: lose menu returns to the main menu" % String(st.id))
