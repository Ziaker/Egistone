extends SceneTree
## Achievements carved into the right pillar (scripts/ui/wall_carving.gd, creator's pick B, 2026-12-21).
##   godot --headless --path . -s res://tests/test_wall_carving.gd -- --fresh

var Carving: GDScript          # loaded once the autoloads exist
var wc                         # the carving under test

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


## Turns the carving's clock for `s` seconds.
func _pass(s: float) -> void:
	for i in roundi(s * 60.0):
		wc.tick(1.0 / 60.0)


## Turns it until `done` (20 s at most) and returns the seconds that went by.
func _until(done: Callable, dt := 1.0 / 60.0) -> float:
	var t := 0.0
	while not done.call() and t < 20.0:
		wc.tick(dt)
		t += dt
	return t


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
	var sv: Node = root.get_node("Save")
	sv.unlocked_pillars = Array(sv.PILLAR_IDS).duplicate()   # only a bought pillar is used
	var game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	await _wait(0.6)
	game.skip_intro()
	game.demo_reset(11, 5)
	wc = game.wall_carving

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

	# from here on the same carving runs on a clock that this test turns
	wc = load("res://tests/stepped_carving.gd").new()
	game.wall_carving.add_sibling(wc)
	wc.setup(game)
	game.wall_carving.free()
	game.wall_carving = wc

	# one at a time, in order; the summary clears everything
	game._on_achievement(ach.defs[0])
	game._on_achievement(ach.defs[1])
	game._on_achievement(ach.defs[2])
	check(wc.plate != null and wc.queue.size() == 2, "one carving on the pillar, two waiting")
	var first = wc.plate
	var stone: ShaderMaterial = wc._mat
	_until(func() -> bool: return wc.plate != first)
	check(wc.plate != null and wc.plate != first and wc.queue.size() == 1 and is_equal_approx(stone.get_shader_parameter("heal"), 1.0), "the next one is carved when the stone has closed")
	game._clear_ach_toasts()
	check(wc.plate == null and wc.queue.is_empty(), "the summary clears the pillar and the queue")
	_pass(1.0)
	check(wc.plate == null, "a cleared carving does not come back")

	# the ribbon of the phase or of a star and the poster of the choices would be over it: it waits for them
	game.banner_left = 1.0
	game._on_achievement(ach.defs[0])
	_pass(0.5)
	check(wc.plate == null and wc.queue.size() == 1, "under a ribbon the carving waits")
	game.banner_left = 0.0
	game.choosing_upgrade = true
	_pass(0.5)
	check(wc.plate == null and wc.queue.size() == 1, "and under the choice of an upgrade too")
	game.choosing_upgrade = false
	_pass(0.1)
	check(wc.plate != null and wc.queue.is_empty(), "with the pillar in sight it is carved")
	game._clear_ach_toasts()

	# Apep on the tower: the plate waits, and leaves fast when she comes back
	game.tower_alarm.target = 1.0
	game._on_achievement(ach.defs[0])
	_pass(3.0)
	check(wc.plate == null and wc.queue.size() == 1, "with Apep on the tower the carving waits")
	game.tower_alarm.target = 0.0
	game.apep_alarm.out = 1.0
	_pass(0.5)
	check(wc.plate == null and wc.queue.size() == 1, "and waits while she is still leaving")
	game.apep_alarm.out = 0.0
	_pass(0.1)
	check(wc.plate != null and wc.queue.is_empty(), "with Apep gone the waiting plate is carved")

	for st in game.PILLAR_STYLES:
		settings.values["pillar_style"] = st
		game.tower_alarm.target = 0.0
		wc.clear()
		wc.announce(ach.defs[0])
		wc.announce(ach.defs[1])
		_pass(2.0)
		game.tower_alarm.target = 0.65
		var spot: Dictionary = Carving.look_of(st)
		var out: float = float(spot.out)
		var sec: float = _until(func() -> bool: return wc.plate == null)
		check(sec <= float(Carving.HURRY) + 0.1 and sec < out, "'%s': Apep sends the plate away in %.2f s, under its own %.2f" % [st, sec, out])
		_pass(2.0)
		check(wc.plate == null and wc.queue.size() == 1, "'%s': the next one waits while she stays" % st)
		game.tower_alarm.target = 0.0
		_pass(0.1)
		check(wc.plate != null and wc._hurried == false, "'%s': the waiting one is carved once she is gone" % st)

	wc.clear()
	wc.announce(ach.defs[0])
	_pass(0.2)
	game.tower_alarm.target = 0.4
	var early: float = _until(func() -> bool: return wc.plate == null)
	check(early <= float(Carving.HURRY) + 0.1, "Apep coming back mid-carving clears it in %.2f s" % early)

	settings.values["reduce_motion"] = "on"
	game.tower_alarm.target = 0.0
	wc.clear()
	wc.announce(ach.defs[0])
	_pass(2.0)
	game.tower_alarm.target = 0.65
	var calm: float = _until(func() -> bool: return wc.plate == null)
	check(calm <= float(Carving.HURRY) + 0.1, "reduced motion leaves for Apep just as fast (%.2f s)" % calm)
	settings.values["reduce_motion"] = "off"

	game.tower_alarm.target = 0.0
	wc.clear()
	wc.announce(ach.defs[0])
	_pass(2.0)
	game.tower_alarm.target = 1.0
	_pass(0.1)
	wc.clear()
	check(wc.plate == null, "clearing while the plate hurries takes it down")
	_pass(1.0)
	check(wc.plate == null and wc.queue.is_empty(), "and nothing comes back after the clear")

	game.tower_alarm.target = 0.0
	game.apep_alarm.out = 0.0
	wc.clear()
	settings.values["pillar_style"] = "rock"

	# each pillar keeps its seconds on a slow phone too: a wait may end one frame late, the dust must not add to it
	for st in game.PILLAR_STYLES:
		settings.values["pillar_style"] = st
		var l: Dictionary = Carving.look_of(st)
		var whole: float = l["in"] + l.lit + Carving.HELD_BUSY + l.out
		for fps: float in [60.0, 20.0, 10.0]:
			wc.announce(ach.defs[0])
			wc.announce(ach.defs[1])
			var one = wc.plate
			var sec := _until(func() -> bool: return wc.plate != one, 1.0 / fps)
			var most: float = whole + (10.0 if st == "rock" else 4.0) / fps
			check(wc.look == st and wc.plate != null and sec > whole - 0.01 and sec < most + 0.01, "'%s' at %d fps: %.2f s on the pillar (%.2f to %.2f)" % [st, fps, sec, whole, most])
			wc.clear()
	settings.values["pillar_style"] = "rock"

	# reduced motion: the finished plate fades in and out, no chips
	settings.values["reduce_motion"] = "on"
	game._on_achievement(ach.defs[3])
	_pass(0.4)
	check(wc.plate != null and wc._grains.is_empty() and is_equal_approx(wc._mat.get_shader_parameter("gold"), 1.0), "reduced motion shows the finished plate without chips")
	_pass(3.2)
	check(wc.plate == null, "and it leaves on its own")
	settings.values["reduce_motion"] = "off"

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
