extends SceneTree
## Films the results screens (creator, 2026-12-22) through the game's own functions: the Trial of Ra won with 2 stars and Anubis
## freed, a stage won with 3 stars, a stage lost, an Endless run with a new record and one without.
##   --show free,won,lost,record,over   which ones, in order; also "ach" (record with 3 achievements)
##   --kit a|b|c    one of the three sound kits of tools/audio/results_sfx.py; also "hair" and "double": a record beaten by little, by a lot
##   --stills DIR   one picture of each at rest; --strip: one every 0.2 s; --lang en; --reduced; --text 2 (index of the size)
## Movie: godot --path . --write-movie captures/res/a.avi --fixed-fps 30 -s res://tests/probe_results.gd -- --fresh

const HOLD := {"free": 5.0, "won": 4.2, "lost": 4.2, "record": 5.7, "hair": 5.2, "double": 6.9, "ach": 6.0, "over": 4.6}

var game
var shows := ["free", "won", "lost", "record", "over"]
var stills := ""
var strip := false
var kit := ""


func _initialize() -> void:
	seed(5)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(n: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(stills.path_join(n + ".png"))


func _open(god: String, stage: String) -> void:
	if game != null:
		game.queue_free()
		await process_frame
	game = load("res://scripts/game_3d.gd").new(god, false, {}, stage)
	game.probe_lock = true
	root.add_child(game)
	await _wait(0.9)
	game.skip_intro()
	await _wait(1.0)
	game.board.running = false
	game.game_over = true
	if kit != "":
		var dir := "res://docs/art-previews/resultados-sons-2026-12-22/audio/"
		for f in DirAccess.get_files_at(dir):
			if f.begins_with(kit + "_") and f.ends_with(".wav"):
				game.sfx["res_" + f.get_basename().substr(2)] = AudioStreamWAV.load_from_file(dir + f)


func _show(s: String) -> void:
	match s:
		"free":
			await _open("ra", "ra_trial")
			game.score = 6480
			game.scales_run = 5
			game.run_time = 60.0
			game._show_stage_won(2, 100, true)
		"won":
			await _open("ra", "ra_1")
			game.score = 1620
			game.run_time = 72.0
			game._show_stage_won(3, 80, true)
		"lost":
			await _open("ra", "ra_2")
			game.stage_symbols = 10
			game._show_stage_lost()
		_:
			await _open("anubis" if s == "over" else "ra", "")
			game.score = {"over": 7420, "hair": 10010, "double": 21300}.get(s, 12840)
			game.prev_best = 9950
			game.chain_peak = 4
			game.phase = 6
			game.run_gold = 87
			if s == "ach":
				var defs: Array = root.get_node("Achievements").defs
				game.run_achievements = [defs[0], defs[40], defs[90]]
			game._show_results()


func _run() -> void:
	await process_frame
	var a := OS.get_cmdline_user_args()
	var set_ = root.get_node("Settings")
	root.get_node("Locale").apply("pt_BR")
	for i in a.size():
		match a[i]:
			"--show":
				shows = Array(a[i + 1].split(","))
			"--stills":
				stills = a[i + 1]
				DirAccess.make_dir_recursive_absolute(stills)
			"--kit":
				kit = a[i + 1]
			"--strip":
				strip = true
			"--lang":
				root.get_node("Locale").apply(a[i + 1])
			"--text":
				set_.values["text_size"] = int(a[i + 1])
	set_.values["reduce_motion"] = "on" if a.has("--reduced") else "off"
	for s in shows:
		await _show(s)
		print("mark %s frame=%d" % [s, Engine.get_process_frames()])
		if stills != "" and strip:
			for i in int(HOLD[s] / 0.2):
				await _shot("%s_%02d" % [s, i])
				await _wait(0.2)
		else:
			await _wait(HOLD[s])
		if stills != "":
			await _shot(s)
	print("mark end frame=%d" % Engine.get_process_frames())
	quit()
