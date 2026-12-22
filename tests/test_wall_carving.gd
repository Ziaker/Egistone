extends SceneTree
## Achievements carved into the right pillar (scripts/ui/wall_carving.gd, creator's pick B, 2026-12-21).
##   godot --headless --path . -s res://tests/test_wall_carving.gd -- --fresh

var Carving: GDScript          # loaded once the autoloads exist

var passes := 0
var fails := 0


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
	create_timer(60.0, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_wall_carving")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	Carving = load("res://scripts/ui/wall_carving.gd")
	var ach: Node = root.get_node("Achievements")
	var settings: Node = root.get_node("Settings")
	settings.values["reduce_motion"] = "off"
	var game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	await _wait(0.6)
	game.skip_intro()
	game.demo_reset(11, 5)
	var wc = game.wall_carving

	# every pillar of the game has its own place: over the wall, off the board, above the raise arrow
	for st in game.PILLAR_STYLES:
		check(Carving.LOOKS.has(st), "pillar '%s' has its own announcement" % st)
		var r: Rect2 = Carving.look_of(st).rect
		check(r.position.x >= 596.0 and r.end.x <= 720.0 and r.position.y >= 196.0 and r.end.y <= Carving.METER_TOP, "'%s': the plate stays on the pillar (%s)" % [st, r])
	var shaders := {}
	for st in game.PILLAR_STYLES:
		shaders[Carving.look_of(st).shader] = true
	check(shaders.size() == game.PILLAR_STYLES.size(), "no two pillars share the same look")
	check(Carving.look_of("a pillar that does not exist yet") == Carving.LOOKS.rock, "an unknown pillar falls back to the rock's")
	check(wc.get_index() < game.right_pillar.get_index(), "the carving is under the raise meter")

	# every achievement has a glyph, and its longest names still fit in readable letters
	var worst := {}
	for lang in ["en", "pt_BR"]:
		root.get_node("Locale").apply(lang)
		for d in ach.defs:
			var gl: int = Carving.glyph_of(d)
			if gl != 5 and game._hudb_glyph(gl).is_empty():
				check(false, "glyph of %s" % d.id)
			for st in game.PILLAR_STYLES:
				var w: Dictionary = wc._arrange(d, Carving.look_of(st).inner)
				if int(w.size) < int(worst.get(st, {"size": 99}).size):
					worst[st] = {"size": w.size, "t": ach.title(d), "n": w.lines.size()}
	for st in worst:
		check(int(worst[st].size) >= 13 and int(worst[st].n) <= 4, "'%s': the longest name keeps letters of %d px (%s)" % [st, worst[st].size, worst[st].t])
	root.get_node("Locale").apply("en")

	# one at a time, in order; the summary clears everything
	game._on_achievement(ach.defs[0])
	game._on_achievement(ach.defs[1])
	game._on_achievement(ach.defs[2])
	check(wc.plate != null and wc.queue.size() == 2, "one carving on the pillar, two waiting")
	var first = wc.plate
	await _wait(4.6)
	check(wc.plate != null and wc.plate != first and wc.queue.size() == 1, "the next one is carved when the stone has closed")
	game._clear_ach_toasts()
	check(wc.plate == null and wc.queue.is_empty(), "the summary clears the pillar and the queue")
	await _wait(1.0)
	check(wc.plate == null, "a cleared carving does not come back")

	# reduced motion: the finished plate fades in and out, no chips
	settings.values["reduce_motion"] = "on"
	game._on_achievement(ach.defs[3])
	await _wait(0.4)
	check(wc.plate != null and wc._grains.is_empty() and is_equal_approx(wc._mat.get_shader_parameter("gold"), 1.0), "reduced motion shows the finished plate without chips")
	await _wait(3.2)
	check(wc.plate == null, "and it leaves on its own")
	settings.values["reduce_motion"] = "off"

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
