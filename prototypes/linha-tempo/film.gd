extends "res://tests/probe_vs_hud.gd"
## Films the options for the sequence clock on a real run (creator, 2026-12-22: "outras opções mais diferentes").
##   Godot --path . --resolution 720x1280 [--write-movie OUT/f.png --fixed-fps 30] -s res://prototypes/linha-tempo/film.gd -- --fresh --out OUT
##     --opt 0..4 (0 = the game today)  --phase 1..15  --take play|still  --rows 7
## play: a bot makes real moves (x1, x2, x4 ...), aims a spell (the clock stops), goes on and then lets the time end.

var opt := 0
var ph := 1
var take := "play"
var rows := 7
var fx


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size() - 1:
		match a[i]:
			"--out": out_dir = a[i + 1]
			"--opt": opt = int(a[i + 1])
			"--phase": ph = int(a[i + 1])
			"--take": take = a[i + 1]
			"--god": god = a[i + 1]
			"--rows": rows = int(a[i + 1])
	DirAccess.make_dir_recursive_absolute(out_dir)
	normal = true
	game = load("res://prototypes/linha-tempo/film_game.gd").new(god, false, {}, "")
	game.probe_lock = true
	root.add_child(game)
	_go.call_deferred()


func _go() -> void:
	if opt > 0:
		fx = load("res://prototypes/linha-tempo/seq_clock.gd").new()
		fx.setup(game, opt)
	game.skip_intro()
	await _wait(0.6)
	game.phase = ph
	game.score = root.get_node("Data").phase_start_points(ph) + 40
	game.shown_score = game.score
	game.hour = root.get_node("Data").sky_hour_for_phase(ph)
	game.board.setup(12, rows)
	game.board.rise_pause = 1e9
	for t in ["apep_timer", "mummy_timer", "sand_timer", "seal_timer", "ink_timer", "metal_timer"]:
		if t in game:
			game.set(t, 1e9)
	await _wait(0.8)
	if take == "still":
		await _stills()
	else:
		await _film()
	quit()


func _state(level: int, left: float) -> void:
	game.seq_level = level
	game.seq_timer = left * game._seq_window()


func _stills() -> void:
	game.board.running = false
	for s in [[1, 0.95, "cheio"], [3, 0.6, "meio"], [5, 0.2, "acabando"]]:
		_state(s[0], 1.0)
		await _wait(0.4)
		_state(s[0], s[1])
		await process_frame
		await process_frame
		await _shot("%s" % s[2])


func _film() -> void:
	bot_gap = 1.0
	bot_wait = 0.2
	bot_on = true
	var t := 0.0
	while game.seq_level < 4 and t < 14.0:
		await process_frame
		t += 1.0 / 30.0
	_mark("seq4")
	await _wait(0.6)
	bot_on = false
	game.spells.spells[game.spells.order[0]].charge = 100.0
	_mark("aim")
	game._begin_spell_aim(game.spells.order[0])
	await _wait(1.6)
	game._drop_aim()
	_mark("aim_end")
	bot_wait = 0.1
	bot_on = true
	var lv: int = game.seq_level
	t = 0.0
	while game.seq_level < lv + 2 and t < 5.0:
		await process_frame
		t += 1.0 / 30.0
	bot_on = false
	_mark("let_go")
	await _wait(3.2)
	_mark("end")
