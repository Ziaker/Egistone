extends SceneTree
## Option C radial tap-fracture tests: stone/scale, red mummy, blue fire mummy, chisel thresholds,
## hits persistence (gravity, side slide, RunState save/load), tap counts, adjacent-match effects,
## phone haptics default OFF and tap/break/chisel SFX channel mapping.
## Run: godot --headless --path . -s res://tests/test_tap_fracture.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const SoundMix = preload("res://scripts/sound_mix.gd")
const RunState = preload("res://scripts/run_state.gd")
const DT := 1.0 / 60.0
const TIMEOUT_S := 120.0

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
	create_timer(TIMEOUT_S, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_tap_fracture")
		quit(2))
	_run.call_deferred()


func _make():
	var b = BoardScript.new()
	b.rng.seed = 7
	b._empty_grid()
	b.rise_speed = 0.0
	return b


func _place(b, r: int, c: int, t: int, sp := "", hits := 0):
	var blk = b.new_block(t)
	blk.sp = sp
	blk.hits = hits
	b.grid[r][c] = blk
	return blk


func _run_for(b, secs: float) -> void:
	var t := 0.0
	while t < secs:
		b.step(DT)
		t += DT


func _new_game():
	var g = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	for k in ["apep", "mummy", "sand", "seal", "ink", "metal", "chameleon"]:
		g.set(k + "_timer", 1e9)
	return g


func _run() -> void:
	await process_frame
	_test_settings()
	_test_sfx_channels()
	_test_chisel_active_for()
	_test_hits_gravity()
	_test_hits_side_move()
	_test_tap_counts()
	_test_adjacent_match()
	await _test_run_state_roundtrip()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(0 if fails == 0 else 1)


func _test_settings() -> void:
	var settings: Node = root.get_node("Settings")
	check(settings.DEFAULTS["haptics"] == false, "haptics default is OFF (false)")
	var orig = settings.values.get("haptics", true)
	settings.values["haptics"] = true
	check(bool(settings.values["haptics"]) and bool(settings.get_value("haptics")),
		"Settings.values[\"haptics\"] = true takes effect")
	settings.values["haptics"] = orig
	check(settings.values["haptics"] == orig, "haptics value restored")


func _test_sfx_channels() -> void:
	var names := []
	for i in 4:
		names.append("rock_tap_%d" % i)
	for i in 4:
		names.append("rock_tap_hi_%d" % i)
	names.append("rock_break")
	for i in 4:
		names.append("mummy_tap_%d" % i)
	for i in 4:
		names.append("mummy_tap_hi_%d" % i)
	names.append("mummy_break")
	names.append("mummy_blue_break")
	for i in 4:
		names.append("chisel_hit_%d" % i)
	for n in names:
		check(SoundMix.sfx_channel(n) == "shatter", "%s maps to shatter" % n)


func _test_chisel_active_for() -> void:
	var b = _make()
	check(b.ROCK_HITS == 10 and b.MUMMY_HITS == 5 and b.SEAL_HITS == 6, "default thresholds are 10/5/6")
	b.rock_hits = b.ROCK_HITS
	b.mummy_hits = b.MUMMY_HITS
	b.seal_hits = b.SEAL_HITS
	for sp in ["scale", "mummy", "seal", ""]:
		check(not b.chisel_active_for(sp), "defaults: chisel_active_for('%s') is false" % sp)
	b.rock_hits = 6
	b.mummy_hits = 3
	b.seal_hits = 4
	for sp in ["scale", "mummy", "seal"]:
		check(b.chisel_active_for(sp), "Mason's Chisel: chisel_active_for('%s') is true" % sp)
	check(not b.chisel_active_for(""), "Mason's Chisel: chisel_active_for('') is false")
	b.rock_hits = 8
	b.mummy_hits = 3
	b.seal_hits = 6
	check(b.chisel_active_for("scale") and b.chisel_active_for("mummy"), "Obsidian Chisel alone: scale and mummy true")
	check(not b.chisel_active_for("seal"), "Obsidian Chisel alone: seal false")
	b.rock_hits = 2
	b.mummy_hits = 1
	b.seal_hits = 4
	for sp in ["scale", "mummy", "seal"]:
		check(b.chisel_active_for(sp), "combined 2/1/4: chisel_active_for('%s') is true" % sp)
	b.rock_hits = 1
	b.mummy_hits = 1
	check(b.chisel_active_for("scale") and b.chisel_active_for("mummy"), "combined 1/1: scale and mummy true")
	b.free()


func _test_hits_gravity() -> void:
	var b = _make()
	var sc = _place(b, 2, 0, 2, "scale", 4)
	var rm = _place(b, 2, 1, 1, "mummy", 2)
	var bm = _place(b, 2, 2, 4, "mummy", 3)
	bm.fire = true
	_run_for(b, 1.5)
	check(b.grid[11][0] == sc and sc.hits == 4, "gravity: damaged stone falls and keeps hits 4")
	check(b.grid[11][1] == rm and rm.hits == 2, "gravity: damaged red mummy falls and keeps hits 2")
	check(b.grid[11][2] == bm and bm.hits == 3 and bool(bm.fire),
		"gravity: damaged blue fire mummy falls and keeps hits 3 and fire")
	b.free()


func _test_hits_side_move() -> void:
	var b = _make()
	var sc = _place(b, 11, 1, 2, "scale", 4)
	check(b.try_swap(11, 1), "side move: stone slides right into the empty cell")
	check(b.grid[11][2] == sc and b.grid[11][1] == null and sc.hits == 4,
		"side move: stone keeps hits 4 when sliding sideways")
	b.free()
	var b2 = _make()
	var rm = _place(b2, 11, 3, 1, "mummy", 2)
	check(b2.try_swap(11, 2), "side move: mummy slides left into the empty cell")
	check(b2.grid[11][2] == rm and b2.grid[11][3] == null and rm.hits == 2,
		"side move: mummy keeps hits 2 when sliding sideways")
	b2.free()
	var b3 = _make()
	var bm = _place(b3, 11, 1, 4, "mummy", 3)
	bm.fire = true
	check(b3.try_swap(11, 1), "side move: blue fire mummy slides right into the empty cell")
	check(b3.grid[11][2] == bm and b3.grid[11][1] == null and bm.hits == 3 and bool(bm.fire),
		"side move: blue fire mummy keeps hits 3 and fire when sliding sideways")
	b3.free()


func _test_tap_counts() -> void:
	var b = _make()
	b.rock_hits = 1
	_place(b, 11, 0, 2, "scale")
	b.tap_rock(Vector2i(0, 11))
	check(b.grid[11][0] == null, "rock_hits 1: stone breaks on the 1st tap")
	b.free()

	var b2 = _make()
	b2.rock_hits = 2
	_place(b2, 11, 0, 2, "scale")
	b2.tap_rock(Vector2i(0, 11))
	check(b2.grid[11][0] != null and int(b2.grid[11][0].hits) == 1, "rock_hits 2: stone survives the 1st tap with hits 1")
	b2.tap_rock(Vector2i(0, 11))
	check(b2.grid[11][0] == null, "rock_hits 2: stone breaks on the 2nd tap")
	b2.free()

	var b3 = _make()
	b3.mummy_hits = 1
	_place(b3, 11, 2, 1, "mummy")
	b3.tap_mummy(Vector2i(2, 11))
	check(b3.grid[11][2] == null, "mummy_hits 1: red mummy breaks on the 1st tap")
	b3.free()

	var b4 = _make()
	b4.mummy_hits = 2
	_place(b4, 11, 2, 1, "mummy")
	b4.tap_mummy(Vector2i(2, 11))
	check(b4.grid[11][2] != null and int(b4.grid[11][2].hits) == 1, "mummy_hits 2: red mummy survives the 1st tap with hits 1")
	b4.tap_mummy(Vector2i(2, 11))
	check(b4.grid[11][2] == null, "mummy_hits 2: red mummy breaks on the 2nd tap")
	b4.free()


func _test_adjacent_match() -> void:
	var b = _make()
	for c in 3:
		_place(b, 11, c, 0)
	for c in range(3, 6):
		_place(b, 11, c, c - 2)
	var sc = b.new_block(2)
	sc.sp = "scale"
	sc.t = 2
	b.grid[10][0] = sc
	check(b.find_matches().size() == 3, "adjacent match: board starts with only the trio")
	b.step(DT)
	check(sc.sp == "" and sc.crack_t > 0.0 and int(sc.t) == 2,
		"adjacent match: stone cracks (crack_t > 0) and reveals its underlying symbol")
	b.free()

	var b2 = _make()
	for c in 3:
		_place(b2, 11, c, 0)
	for c in range(3, 6):
		_place(b2, 11, c, c - 2)
	var mu = _place(b2, 10, 0, 1, "mummy")
	var removed := []
	b2.mummies_removed.connect(func(cells: Array, reason: String): removed.append([cells.duplicate(), reason]))
	_run_for(b2, 1.2)
	check(b2.grid[10][0] == null, "adjacent match: red mummy next to the matched trio is removed")
	check(removed.size() == 1 and removed[0][1] == "match" and removed[0][0].has(Vector2i(0, 10)),
		"adjacent match: mummies_removed reports reason match")
	b2.free()


func _test_run_state_roundtrip() -> void:
	var g = _new_game()
	await process_frame
	g.board._empty_grid()
	var sc = g.board.new_block(2)
	sc.sp = "scale"
	sc.hits = 5
	g.board.grid[11][0] = sc
	var rm = g.board.new_block(1)
	rm.sp = "mummy"
	rm.hits = 2
	g.board.grid[11][1] = rm
	var bm = g.board.new_block(4)
	bm.sp = "mummy"
	bm.fire = true
	bm.hits = 3
	g.board.grid[11][2] = bm
	var d: Dictionary = JSON.parse_string(JSON.stringify(RunState.serialize(g)))
	g.queue_free()
	await process_frame

	var g2 = _new_game()
	await process_frame
	for rh: int in [10, 6, 2]:
		RunState.restore(g2, d)
		g2.board.rock_hits = rh
		var rsc = g2.board.grid[11][0]
		check(rsc != null and rsc.sp == "scale" and int(rsc.hits) == 5,
			"save/load: stone keeps hits 5 (rock_hits %d)" % rh)
		if rsc == null:
			continue
		var taps_needed: int = maxi(1, rh - 5)
		for i in taps_needed - 1:
			g2.board.tap_rock(Vector2i(0, 11))
		if taps_needed > 1:
			check(g2.board.grid[11][0] != null and int(g2.board.grid[11][0].hits) == 5 + taps_needed - 1,
				"save/load: stone with hits 5 survives until the %d tap at rock_hits %d" % [taps_needed, rh])
		g2.board.tap_rock(Vector2i(0, 11))
		check(g2.board.grid[11][0] == null,
			"save/load: stone with hits 5 breaks on the %d tap at rock_hits %d" % [taps_needed, rh])

	for mh: int in [5, 3]:
		RunState.restore(g2, d)
		g2.board.mummy_hits = mh
		var rmm = g2.board.grid[11][1]
		check(rmm != null and rmm.sp == "mummy" and int(rmm.hits) == 2 and not bool(rmm.fire),
			"save/load: red mummy keeps hits 2 (mummy_hits %d)" % mh)
		if rmm == null:
			continue
		var taps_m: int = maxi(1, mh - 2)
		for i in taps_m - 1:
			g2.board.tap_mummy(Vector2i(1, 11))
		if taps_m > 1:
			check(g2.board.grid[11][1] != null and int(g2.board.grid[11][1].hits) == 2 + taps_m - 1,
				"save/load: red mummy with hits 2 survives until the %d tap at mummy_hits %d" % [taps_m, mh])
		g2.board.tap_mummy(Vector2i(1, 11))
		check(g2.board.grid[11][1] == null,
			"save/load: red mummy with hits 2 breaks on the %d tap at mummy_hits %d" % [taps_m, mh])

	RunState.restore(g2, d)
	g2.board.mummy_hits = 5
	var blm = g2.board.grid[11][2]
	check(blm != null and blm.sp == "mummy" and bool(blm.fire) and int(blm.hits) == 3,
		"save/load: blue fire mummy keeps fire and hits 3")
	if blm != null:
		g2.board.tap_mummy(Vector2i(2, 11))
		check(g2.board.grid[11][2] != null and int(g2.board.grid[11][2].hits) == 4,
			"blue mummy with hits 3 survives its 1st tap at mummy_hits 5 (hits 4)")
		g2.board.tap_mummy(Vector2i(2, 11))
		check(g2.board.grid[11][2] == null,
			"blue mummy with hits 3 breaks on the 2nd tap at mummy_hits 5")
	g2.queue_free()
	await process_frame
