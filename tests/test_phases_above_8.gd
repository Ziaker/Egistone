extends SceneTree
## Free-run phases above 8 (creator, 2026-12-21): +15,000 points per phase, rise x0.94 per phase with a 1.3 s floor,
## full Roman numerals, 6-phase sky cycle after phase 7, rarity weights frozen at phase 8, no maximum phase.

const TIMEOUT_S := 60.0

var passes := 0
var fails := 0
var game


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
	killer.timeout.connect(func():
		print("TIMEOUT: test_phases_above_8 exceeded %.0f s" % TIMEOUT_S)
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	var save = root.get_node("Save")
	var settings: Node = root.get_node("Settings")
	if save.path != "user://test_save.json" or save.run_path != "user://test_run.json" or settings.path != "user://test_settings.cfg":
		save.path = "user://test_save.json"
		save.run_path = "user://test_run.json"
		save._reset_fields()
		settings.path = "user://test_settings.cfg"
		settings.values = settings.DEFAULTS.duplicate(true)
		for p in [save.path, save.run_path, settings.path]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	var d: Node = root.get_node("Data")
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	await _wait(0.2)

	# points: phases 1-8 unchanged, above 8 +15,000 each
	var base := [0, 2500, 6500, 12000, 19000, 28000, 40000, 55000]
	for i in base.size():
		check(d.phase_start_points(i + 1) == int(base[i]), "points to enter phase %d = %d" % [i + 1, base[i]])
	check(d.phase_start_points(9) == 70000, "phase 9 = 70,000")
	check(d.phase_start_points(10) == 85000, "phase 10 = 85,000")
	check(d.phase_start_points(12) == 115000, "phase 12 = 115,000")
	check(d.phase_start_points(20) == 235000, "phase 20 = 235,000")
	check(d.phase_start_points(32) == 415000, "phase 32 = 415,000")
	check(d.phase_start_points(0) == 0 and d.phase_start_points(-3) == 0, "phase <= 1 needs 0 points")

	# the run no longer stops at phase 8 (relic modal off: it needs a live HUD tree)
	game.choosing_upgrade = true
	game.phase = 8
	game.score = 70000
	game._check_phase()
	check(game.phase == 9, "score 70,000 at phase 8 enters phase 9")
	game.score = 85000
	game._check_phase()
	check(game.phase == 10, "score 85,000 enters phase 10")
	game.score = 235000
	game._check_phase()
	check(game.phase == 20, "a big jump crosses several phases (phase 20 at 235,000)")
	game.score = 234999
	game.phase = 19
	game._check_phase()
	check(game.phase == 19, "one point short stays in phase 19")

	# HUD bar and text above phase 8
	game.phase = 9
	game.score = 77500
	check(absf(game._hudb_phase_target() - 0.5) < 0.001, "phase 9 bar is 50% at 77,500")
	check(game._hud_phase_value().ends_with("85.000") or game._hud_phase_value().ends_with("85,000") or game._hud_phase_value().contains("85"), "HUD shows the next threshold above phase 8")

	# rise: unchanged to 8, x0.94 above it, floor 1.3 s
	check(absf(game.rise_spr_for_phase(1) - 14.0) < 0.001, "rise phase 1 = 14.0 s")
	check(absf(game.rise_spr_for_phase(8) - 2.5) < 0.001, "rise phase 8 = 2.5 s")
	check(absf(game.rise_spr_for_phase(9) - 2.35) < 0.001, "rise phase 9 = 2.35 s")
	check(absf(game.rise_spr_for_phase(12) - 2.5 * pow(0.94, 4.0)) < 0.001, "rise phase 12 = 2.5 x 0.94^4")
	var prev := 99.0
	var mono := true
	for p in range(1, 60):
		var v: float = game.rise_spr_for_phase(p)
		if v > prev + 0.0001:
			mono = false
		prev = v
	check(mono, "rise never slows down as phases grow")
	check(absf(game.rise_spr_for_phase(18) - maxf(1.3, 2.5 * pow(0.94, 10.0))) < 0.001 and game.rise_spr_for_phase(18) > 1.3, "phase 18 is still above the floor")
	check(absf(game.rise_spr_for_phase(19) - 1.3) < 0.001, "floor 1.3 s reached at phase 19")
	check(absf(game.rise_spr_for_phase(60) - 1.3) < 0.001, "floor holds at phase 60")
	game.phase = 15
	game._apply_rise()
	check(game.board.rise_speed > 0.0 and absf(game.board.rise_speed - (80.0 / game.rise_spr_for_phase(15)) * float(game.relic_mods.rise_mult) * (1.0 + float(game.relic_mods.rise_curse))) < 0.01, "_apply_rise uses the phase 15 value")

	# Roman numerals: full, no cap
	var exp := {1: "I", 4: "IV", 8: "VIII", 9: "IX", 10: "X", 11: "XI", 14: "XIV", 19: "XIX", 20: "XX", 32: "XXXII", 40: "XL", 49: "XLIX"}
	for n in exp:
		check(d.roman(n) == exp[n], "roman(%d) = %s" % [n, exp[n]])
		check(game._roman(n) == exp[n], "game._roman(%d) = %s" % [n, exp[n]])
	check(d.roman(0) == "" and d.roman(-2) == "", "roman of < 1 is empty")

	# sky: first day over phases 1-7, then 6-phase cycles (8 dawn ... 13 night, 14 dawn)
	check(absf(d.sky_hour_for_phase(1) - 0.0) < 0.001 and absf(d.sky_hour_for_phase(7) - 1.0) < 0.001, "first day: phase 1 dawn, phase 7 night")
	check(absf(d.sky_hour_for_phase(8) - 0.0) < 0.001, "phase 8 is dawn again")
	check(absf(d.sky_hour_for_phase(13) - 1.0) < 0.001, "phase 13 is night")
	check(absf(d.sky_hour_for_phase(14) - 0.0) < 0.001, "phase 14 is dawn again")
	check(absf(d.sky_hour_for_phase(20) - 0.0) < 0.001, "phase 20 is dawn (6-phase cycle)")
	var in_range := true
	for p in range(1, 100):
		var h: float = d.sky_hour_for_phase(p)
		if h < 0.0 or h > 1.0:
			in_range = false
	check(in_range, "sky hour always inside 0..1")

	# rarity weights frozen at phase 8
	var w8: Dictionary = d.weights_for_level(8)
	var w9: Dictionary = d.weights_for_level(9)
	var w40: Dictionary = d.weights_for_level(40)
	check(w8 == w9 and w8 == w40, "rarity weights at phases 9 and 40 equal phase 8")
	check(d.weights_for_level(7) != w8, "rarity weights still change up to phase 8")

	# waves above phase 8 keep their curves (sand constant, mummy/seal intervals growing)
	check(absf(d.sand_interval_for_phase(30) - 32.0) < 0.001, "sand interval stays 32 s at phase 30")
	check(absf(d.mummy_interval_for_phase(32) - 120.0) < 0.001, "mummy interval phase 32 = 120 s")
	check(absf(d.seal_interval_for_phase(32) - 150.0) < 0.001, "seal interval phase 32 = 150 s")
	check(absf(d.apep_interval_for_phase(32) - 20.0) < 0.001 and d.apep_count_for_phase(32) == 4, "Apep phase 32 = 20 s, 4 rocks")
	check(absf(d.sand_five_chance(40) - 0.6) < 0.001, "sand five-chance capped at 60%")

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
