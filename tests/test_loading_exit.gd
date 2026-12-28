extends SceneTree
## The way out of the loading screen (docs/decisions.md §23, creator 2026-12-23: "não tem nenhuma transição, parece um snap bugado"): the run is
## put together behind the picture, asleep, and each transition builds it out of its own drawing. The clock is stepped by hand.
## Run: godot --headless --path . -s res://tests/test_loading_exit.gd -- --fresh

const DT := 1.0 / 30.0

var passes := 0
var fails := 0
var save
var settings
var main
var host


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	_run.call_deferred()


func _clean() -> void:
	save._reset_fields()
	save.clear_all_runs()
	save.tutorial_done = true


func _open() -> void:
	main = load("res://scripts/main.gd").new()
	root.add_child(main)
	host = main.transition_host
	host.without_screen = true
	host.set_process(false)


func _close() -> void:
	main.free()


## One frame of the loading, and one of the tree for the build that waits for it.
func _tick(n := 1, dt := DT) -> void:
	for i in n:
		host._process(dt)
		await process_frame


func _load_until_built() -> void:
	var guard := 0
	while guard < 1500 and not (host._run != null and host._run.is_built):
		await _tick()
		guard += 1


## Past the 8 s, until it starts to leave (the shaders of the first entry may still be on their way).
func _load_until_exit() -> void:
	host._elapsed = 9.0
	host._ti = 9.0
	var guard := 0
	while guard < 600 and not host._exiting:
		await _tick()
		guard += 1


## Everything a run holds once it is built, by name and number.
func _inventory(g) -> Dictionary:
	return {"meshes": g.meshes.size(), "mats": g.mats.size(), "ghosts": g.ghost_mats.size(), "raw": g.raw_ghosts.size(), "sfx": g.sfx.size(),
		"hud_tex": g.hudb_tex.size(), "world": g.world.get_child_count(), "hud": g.hud.get_child_count(), "children": g.get_child_count(),
		"cards": g.hudb_left_cards.size(), "music": g.run_music.players.size(), "chunks": g.chunk_src.size(), "reactions": g.portrait_reaction_tex.size()}


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	settings = root.get_node("Settings")
	save.path = "user://test_save.json"
	save.run_path = "user://test_run.json"
	settings.values["reduce_motion"] = "off"
	settings.values["infinite_loading"] = false
	await _test_own()
	await _test_each()
	await _test_warmup()
	await _test_infinite()
	await _test_reduced()
	await _test_offer()
	await _test_again()
	_clean()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_own() -> void:
	_clean()
	_open()
	var menu = main.current
	main.start_game("ra")
	check(host.is_busy() and main.current == menu, "the loading opens over the menu")
	await _tick(20)
	check(not host._run_mounted, "nothing is built while the picture is still coming in")
	var run = host._run
	var guard := 0
	while not host._run_mounted and guard < 400:
		await _tick()
		guard += 1
	check(run.is_inside_tree() and run.staged and run.process_mode == Node.PROCESS_MODE_DISABLED and main.current == menu, "the run goes in behind the picture, asleep, and the menu is still the screen")
	check(not run.is_built, "it is not built in one frame")
	run.notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	run.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	check(not save.has_run() and not run.paused, "losing the focus or going back meanwhile saves and pauses nothing")
	await _load_until_built()
	check(run.is_built and run.hud.visible, "it is whole before the loading ends")
	check(run.intro_active and run.intro_ctrl.t == 0.0 and not run.board.running, "and its entrance has not moved")
	check(not run.run_music.players[0].playing and not run.run_music.players[1].playing, "its music waits too")
	var whole = load("res://scripts/game_3d.gd").new("ra")
	root.add_child(whole)
	check(whole.is_built, "without a loading screen the run is built at once")
	check(_inventory(run) == _inventory(whole), "both hold the same things: %s" % _inventory(whole))
	if _inventory(run) != _inventory(whole):
		print("     staged: ", _inventory(run))
	whole.free()
	while not host._exiting and guard < 2000:
		await _tick()
		guard += 1
	check(host._elapsed >= 8.0 and host._elapsed < 8.6, "the loading keeps its 8 s (%.2f)" % host._elapsed)
	guard = 0
	while host._exit == host.Exit.WAKE and guard < 40:
		await _tick()
		guard += 1
	check(host._exit == host.Exit.PANEL and run.process_mode == Node.PROCESS_MODE_DISABLED and main.current == run and not is_instance_valid(menu), "the run is the screen, still, and the menu is gone")
	check(host._fx.mats[0].get_shader_parameter("tex_b") != host._fx.mats[0].get_shader_parameter("tex_a"), "the transition builds the board, not the old screen")
	check(run.hudb_score_slot.modulate.a == 1.0 and run.hudb_portrait_slot.position == run.intro_ctrl.h_portrait and not run.intro_ctrl.layer.visible, "every card is already in its place, with no dunes")
	check(run.intro_active and run.intro_ctrl.t == 0.0, "what waits for the entrance goes on waiting")
	var was: float = host._to
	await _tick(1, 0.4)
	check(host._to - was <= 0.051, "a long frame does not eat the movement")
	guard = 0
	while not host._handed and guard < 200:
		await _tick()
		guard += 1
	check(host._to >= host._fx.out_len and not run.intro_active and run.process_mode == Node.PROCESS_MODE_INHERIT, "whole, the run goes on")
	await _tick(8)
	check(not host.is_busy() and host._layer_root.modulate.a == 1.0, "and its picture has given way to it")
	check(not run.staged and String(run.run_music.song) != "" and run.run_music.players[0].playing, "awake, with music")
	check(host._layer_root.mouse_filter == Control.MOUSE_FILTER_IGNORE and host._fx == null, "nothing of the loading is left over the board")
	_close()


## Each transition leaves in its own way: other shaders, the same rules.
func _test_each() -> void:
	for id in ["grains", "marble", "suns"]:
		_clean()
		save.active_transition = id
		_open()
		main.start_game("anubis")
		var run = host._run
		await _load_until_built()
		var row: float = host._fx.area.y - 77.0      # the top of the strip under the controls (loading_band.gdshader CAP)
		var over: Array = []
		for e in preload("res://scripts/transitions/facts_data.gd").ALL:
			for lang in ["pt", "en"]:
				host._fx.set_fact_entry(e, lang)
				var box: Vector4 = host._fx.mats[0].get_shader_parameter("words_box")
				if box.y + box.w > row or box.y - box.w < 700.0 * host._fx.area.y / 1280.0:
					over.append("%s %s" % [e.id, lang])
				if id == "suns":      # its rope goes over the row or round it, never through it
					var low: float = box.y + host._fx.mats[0].get_shader_parameter("loop_dy") + host._fx._loop.y
					if low > row - 24.0 and low < row + 34.0:
						over.append("%s %s rope" % [e.id, lang])
		check(over.is_empty(), "%s: every curiosity ends above the controls and starts below the picture %s" % [id, over.slice(0, 5)])
		await _load_until_exit()
		var name_of: String = host._fx.get_script().resource_path.get_file()
		await _tick(75)
		check(name_of == "fx_%s.gd" % id and not host.is_busy() and main.current == run and not run.intro_active and run.hudb_score_slot.modulate.a == 1.0, "%s builds the board too" % id)
		_close()


## What play draws is prepared here: every shader of the effects is on the list, and the stones, fragments and particles stand in the run's world.
func _test_warmup() -> void:
	const Warmup := preload("res://scripts/transitions/warmup.gd")
	var listed: Array = Warmup.files()
	check(listed.size() == listed.filter(func(f): return ResourceLoader.exists(f)).size() and listed.size() > 35, "%d shaders on the list, all of them there" % listed.size())
	var re := RegEx.create_from_string("res://[\\w/]+\\.gdshader")
	var missing: Array = []
	var users: Array = ["res://scripts/boss_fight.gd", "res://scripts/modes/tutorial.gd"]
	for f in ["choice_board", "results_board", "event_kit", "poster", "shop_feira_fx", "seq_reflection", "wall_carving", "elastic_button", "stone_ui"]:
		users.append("res://scripts/ui/%s.gd" % f)
	for f in ResourceLoader.list_directory("res://scripts/fx"):
		if f.ends_with(".gd") and f != "base_surface_loader.gd":      # the ground of the well is built with the run
			users.append("res://scripts/fx/" + f)
	for u in users:
		for m in re.search_all((load(u) as GDScript).source_code):
			if not m.get_string() in listed:
				missing.append(m.get_string())
	check(missing.is_empty(), "no effect of a run uses a shader that is not prepared %s" % [missing])
	_clean()
	_open()
	host._warmed = false
	main.start_game("ra")
	await _load_until_built()
	var yard: Node
	host._elapsed = 9.0
	host._ti = 9.0
	await _tick(3)
	check(host._warm != null and not host._exiting, "8 s are not enough while something is still being prepared")
	var kinds := {}
	var guard := 0
	while host._warm != null and guard < 400:
		if host._warm._yard != null:
			yard = host._warm._yard
			for n in host._warm._yard.find_children("*", "GeometryInstance3D", true, false):
				kinds[n.get_class()] = maxi(int(kinds.get(n.get_class(), 0)), host._warm._yard.find_children("*", n.get_class(), true, false).size())
		await _tick()
		guard += 1
	check(int(kinds.get("MeshInstance3D", 0)) > 20 and int(kinds.get("GPUParticles3D", 0)) == Warmup.BURSTS.size(), "meshes and particles stood in the run's world %s" % [kinds])
	await _tick(2)
	check(host.has_warmed_shaders() and not is_instance_valid(yard), "and nothing of it stays there")
	_close()


func _test_infinite() -> void:
	_clean()
	_open()
	settings.values["infinite_loading"] = true
	main.start_game("ra")
	var run = host._run
	host._begin_exit()
	check(not host._exiting, "it cannot leave before the run is whole")
	await _load_until_built()
	host._elapsed = 9.0
	var guard := 0
	while host._warm != null and guard < 400:
		await _tick()
		guard += 1
	await _tick(30)
	check(not host._exiting and host._controls._btn_skip.visible, "infinite loading waits for the player")
	host._controls.skip_pressed.emit()
	host._controls.skip_pressed.emit()
	check(host._exiting, "and leaves when they say so")
	await _tick(70)
	check(not host.is_busy() and main.current == run, "into the board")
	settings.values["infinite_loading"] = false
	_close()


func _test_reduced() -> void:
	_clean()
	_open()
	settings.values["reduce_motion"] = "on"
	main.start_game("ra")
	var run = host._run
	await _load_until_built()
	await _load_until_exit()
	await _tick(8)
	check(host.is_busy() and not run.intro_ctrl.layer.visible and run.hudb_score_slot.modulate.a == 1.0, "reduced motion: no dunes, every card already in its place under the fade")
	await _tick(20)
	check(not host.is_busy() and main.current == run and not run.intro_active, "and the run is ready when the fade ends")
	settings.values["reduce_motion"] = "off"
	_close()


func _test_offer() -> void:
	_clean()
	var g = load("res://scripts/game_3d.gd").new("ra")
	root.add_child(g)
	g.skip_intro()
	g.score = 7000
	g.phase = 3
	g._on_topped_out()
	g.free()
	_open()
	main.continue_game(save.load_run())
	var run = host._run
	await _load_until_built()
	await _load_until_exit()
	await _tick(12)
	check(run.intro_ctrl == null and host._to >= 0.0 and run.process_mode == Node.PROCESS_MODE_DISABLED, "a run closed on its offer has no entrance: it comes up as the next panel, still")
	check(host._fx.mats[0].get_shader_parameter("tex_b") != host._fx.mats[0].get_shader_parameter("tex_a"), "and the panel is the run, not the menu")
	await _tick(60)
	check(not host.is_busy() and main.current == run and run.game_over and run.continue_offer and run.process_mode == Node.PROCESS_MODE_INHERIT, "then the offer is on the screen")
	_close()


func _test_again() -> void:
	_clean()
	_open()
	var old = load("res://scripts/game_3d.gd").new("anubis")
	main._replace_current(old)
	main.start_game("ra")
	var run = host._run
	await _load_until_built()
	check(is_instance_valid(old) and main.current == old and not old.world.visible, "play again: the finished run stays out of sight until the loading ends")
	await _load_until_exit()
	await _tick(70)
	check(not is_instance_valid(old) and main.current == run and run.cam.current and settings._playing, "then only the new one is there, with its camera and the display awake")
	_close()
