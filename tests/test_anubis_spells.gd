extends SceneTree
## Unit tests for Anubis's 4 spells (creator, 2026-12-19): Wandering Mummy, Linen Bindings, Ankh of Return and
## Duat Flames. Run: godot --headless --path . -s res://tests/test_anubis_spells.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const SpellCtrl = preload("res://scripts/spells/spell_controller.gd")
const RunStateScript = preload("res://scripts/run_state.gd")
const DT := 1.0 / 60.0

var passes := 0
var fails := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func _init() -> void:
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _make_board():
	var b = BoardScript.new()
	b.rng.seed = 42
	b._empty_grid()
	b.rise_speed = 0.0
	b.grace_time = 999.0   # the test grids are full; top-out is covered by the linen wrap test
	return b


## 2-colour checkerboard: no row or column can ever hold 3 equal blocks.
func _checker(b) -> void:
	for r in b.ROWS:
		for c in b.COLS:
			var nb = b.new_block((r + c) % 2)
			b.grid[r][c] = nb


func _run_for(b, secs: float) -> void:
	var t := 0.0
	while t < secs:
		b.step(DT)
		t += DT


func _run() -> void:
	test_kit_and_symbols()
	test_stencils()
	test_mummy_walk_colored()
	test_mummy_walk_white()
	test_mummy_walk_real_match_stop()
	test_mummy_walk_after_plain_3_match()
	test_mummy_targets_and_levels()
	test_linen_wrap_recharge_and_board_lock()
	test_ankh_history_and_flow()
	test_duat_marks_and_detonation()
	test_persistence_and_upgrades()
	test_save_fields()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func test_save_fields() -> void:
	var b = _make_board()
	_checker(b)
	b.grid[11][0]["uid"] = 1
	b.grid[11][1]["uid"] = 2
	b.grid[11][0].walk = 1
	b.grid[11][0].walk_t = 0.2
	b.grid[11][0].wrap_to = 2
	b.grid[11][0].wrap_t = 0.7
	b.grid[11][1].burn = true
	var d1 = RunStateScript._block_to_dict(b.grid[11][0])
	var b2 = _make_board()
	var nb1 = RunStateScript._block_from_dict(b2, d1)
	check(int(nb1.get("walk", 0)) == 1 and absf(float(nb1.get("walk_t", 0.0)) - 0.2) < 0.001
		and int(nb1.get("wrap_to", 0)) == 2 and absf(float(nb1.get("wrap_t", 0.0)) - 0.7) < 0.001,
		"walking mummy + wrap fields survive the run save block serialization")
	var d2 = RunStateScript._block_to_dict(b.grid[11][1])
	var nb2 = RunStateScript._block_from_dict(b2, d2)
	check(bool(nb2.get("burn", false)), "burned block flag survives the run save block serialization")
	b.free()
	b2.free()


func test_kit_and_symbols() -> void:
	var sc := SpellCtrl.new("anubis")
	check(sc.order == ["mummy_path", "linen_wrap", "ankh_return", "duat_flames"], "Anubis has 4 spells in order")
	check(sc.spells.has("mummy_path") and sc.spells.has("linen_wrap") and sc.spells.has("ankh_return") and sc.spells.has("duat_flames"),
		"Anubis spell state is created for the 4 spells")
	check(not sc.spells.has("sun_beam"), "Ra spells are not part of Anubis's kit")
	check(sc.spell_for_symbol(2) == "mummy_path", "scarab charges Wandering Mummy")
	check(sc.spell_for_symbol(5) == "linen_wrap", "lotus charges Linen Bindings")
	check(sc.spell_for_symbol(3) == "ankh_return", "ankh charges Ankh of Return")
	check(sc.spell_for_symbol(4) == "duat_flames", "eye charges Duat Flames")
	check(sc.spell_for_symbol(0) == "" and sc.spell_for_symbol(1) == "", "sun and pyramid are the universal symbols")
	sc.add_charge_from_clear({2: 3}, {}, "", true)
	check(absf(sc.get_charge("mummy_path") - 30.0) < 0.01 and sc.get_charge("linen_wrap") == 0.0, "scarab match charges only the mummy spell")
	sc.reset()
	sc.add_charge_from_clear({0: 3}, {}, "", true)
	var uni_ok := true
	for sid in sc.order:
		if absf(sc.get_charge(sid) - 12.0) > 0.01:   # 3 units * 10 * 0.4 share
			uni_ok = false
	check(uni_ok, "sun charges every Anubis spell a little (12 each)")
	sc.reset()
	sc.add_charge_from_clear({5: 3}, {}, "", true)
	check(absf(sc.get_charge("linen_wrap") - 30.0) < 0.01, "lotus match charges Linen Bindings (+30)")
	sc.add_charge_from_clear({3: 3}, {}, "", true)
	check(absf(sc.get_charge("ankh_return") - 30.0) < 0.01, "ankh match charges Ankh of Return (+30)")
	sc.add_charge_from_clear({4: 3}, {}, "", true)
	check(absf(sc.get_charge("duat_flames") - 30.0) < 0.01, "eye match charges Duat Flames (+30)")
	# Ra is untouched
	var ra := SpellCtrl.new()
	check(ra.order == ["line_cut", "sun_beam", "divine_light", "light_burst"], "default SpellCtrl is still Ra")
	ra.add_charge_from_clear({3: 3}, {}, "", true)
	check(ra.get_charge("sun_beam") > 0.0, "Ra: ankh still distributes to all Ra spells")


func _trace_segments(segs: Array, mid: Vector2) -> Array:
	var strokes := []
	for seg in segs:
		var pts := []
		var a: Vector2 = mid + seg[0]
		var b: Vector2 = mid + seg[1]
		var n := maxi(1, int(ceil(a.distance_to(b) / 10.0)))
		for k in n + 1:
			pts.append(a.lerp(b, float(k) / float(n)))
		strokes.append(pts)
	return strokes


func test_stencils() -> void:
	check(SpellCtrl.stencil_segments("mummy_path").is_empty(), "mummy spell has no drawing stencil (tap targets)")
	for sid in ["linen_wrap", "ankh_return", "duat_flames"]:
		check(not SpellCtrl.stencil_segments(sid).is_empty(), "%s has a drawing stencil" % sid)
	check(SpellCtrl.stencil_strokes("linen_wrap") == 1, "infinity loop = one continuous stroke")
	check(SpellCtrl.stencil_strokes("ankh_return") == 2, "compact ankh = 2 strokes")
	check(SpellCtrl.stencil_strokes("duat_flames") == 2, "angular scales = 2 strokes")
	var segs := SpellCtrl.stencil_segments("linen_wrap")
	var continuous := true
	for i in range(1, segs.size()):
		if (segs[i][0] as Vector2).distance_to(segs[i - 1][1]) > 0.01:
			continuous = false
	check(continuous, "infinity stencil is one continuous stroke (no pen lifts)")
	# compact finger-drawable gestures (creator pick 2026-12-21): similar scale to Ra's triangle/X (~176-252 px)
	var sizes_ok := true
	for spec in [["linen_wrap", 220.0, 80.0], ["ankh_return", 160.0, 230.0], ["duat_flames", 230.0, 180.0]]:
		var mn := Vector2(1e9, 1e9)
		var mx := Vector2(-1e9, -1e9)
		for seg in SpellCtrl.stencil_segments(spec[0]):
			for pt in seg:
				mn = Vector2(minf(mn.x, pt.x), minf(mn.y, pt.y))
				mx = Vector2(maxf(mx.x, pt.x), maxf(mx.y, pt.y))
		if mx.x - mn.x < float(spec[1]) or mx.y - mn.y < float(spec[2]):
			sizes_ok = false
	check(sizes_ok, "Anubis stencils are compact finger gestures (infinity ~240x92, ankh ~176x252, scales ~252x196)")
	var mid := Vector2(360, 690)
	for sid in ["linen_wrap", "ankh_return", "duat_flames"]:
		var strokes := _trace_segments(SpellCtrl.stencil_segments(sid), mid)
		var g := SpellCtrl.grade_drawing(sid, strokes, mid)
		check(g == SpellCtrl.GRADE_PERFECT, "%s clean stencil trace = PERFECT (%s)" % [sid, g])
	var tri := [Vector2(0, -110), Vector2(110, 90), Vector2(-110, 90), Vector2(0, -110)]
	var wrong := []
	for i in 3:
		wrong.append([mid + tri[0], mid + tri[1]])
	check(SpellCtrl.grade_drawing("linen_wrap", wrong, mid) == SpellCtrl.GRADE_TRY_AGAIN, "triangle scribble does not grade on the infinity loop")

func test_mummy_walk_colored() -> void:
	var b = _make_board()
	_checker(b)
	b.grid[11][0].t = 2
	b.grid[11][3].t = 2
	b.grid[11][4].t = 2
	var mummy_block: Dictionary = b.grid[11][0]
	var ready := [0, 0]
	b.walker_ready.connect(func(_cell, white): ready[1 if white else 0] += 1)
	check(b.make_walk_mummy(Vector2i(0, 11)), "spell 1 starts wrapping a normal block")
	check(int(b.grid[11][0].get("wrap_to", 0)) == 1 and int(b.grid[11][0].get("walk", 0)) == 0
		and absf(float(b.grid[11][0].get("wrap_t", 0.0)) - 1.5) < 0.01, "block is wrapped for 1.5 s before it becomes a mummy")
	_run_for(b, 1.4)
	check(int(mummy_block.get("wrap_to", 0)) == 1 and int(mummy_block.get("walk", 0)) == 0, "still wrapping at 1.4 s")
	_run_for(b, 0.2)
	check(int(mummy_block.get("wrap_to", 0)) == 0 and int(mummy_block.get("walk", 0)) == 1 and mummy_block.sp == "",
		"after 1.5 s the block is a colored walking mummy (sp empty, walk 1)")
	check(ready[0] == 1 and ready[1] == 0, "walker_ready fired once for the colored mummy")
	_run_for(b, 0.8)
	check(is_same(b.grid[11][0], mummy_block), "the mummy does not move while there is no time stop")
	var steps := [0]
	b.walker_stepped.connect(func(_cell, _white): steps[0] += 1)
	var cleared := [0]
	b.blocks_cleared.connect(func(n, _l, _p, _c, sym): cleared[0] += n)
	# Creator's correction 2026-12-20: the mummy must not stop after a single step. A plain 4-match stop (0.4 s)
	# now carries it 2 cells (0 -> 1 -> 2) into the match at cols 2-4.
	b.rise_pause = 0.4
	_run_for(b, 0.08)
	check(not is_same(b.grid[11][0], mummy_block) and is_same(b.grid[11][1], mummy_block),
		"during the stop the mummy starts marching right away (first step at 0.05 s)")
	_run_for(b, 0.85)
	check(steps[0] >= 2, "a single 0.4 s stop lets the mummy take several steps, not one (%d steps)" % steps[0])
	check(cleared[0] >= 3 and b.walk_count() == 0,
		"inside a single 4-match stop the mummy reaches the match and clears it (%d cleared, %d steps)" % [cleared[0], steps[0]])
	b.free()

func test_mummy_walk_white() -> void:
	var b = _make_board()
	_checker(b)
	b.grid[11][0].sp = "mummy"
	b.grid[11][3].t = 3
	b.grid[11][4].t = 3
	var wb: Dictionary = b.grid[11][0]
	var ready := [0]
	b.walker_ready.connect(func(_cell, white): if white: ready[0] += 1)
	check(b.make_walk_mummy(Vector2i(0, 11), true), "spell 1 starts wrapping a red mummy as a white universal mummy")
	check(int(b.grid[11][0].get("wrap_to", 0)) == 2 and b.grid[11][0].sp == "mummy", "the red mummy stays negative while the bandages wrap it")
	_run_for(b, 1.6)
	check(b.grid[11][0].sp == "wild" and int(b.grid[11][0].get("walk", 0)) == 2 and ready[0] == 1, "after 1.5 s it is a white universal mummy (wild + walk 2)")
	_run_for(b, 0.8)
	check(is_same(b.grid[11][0], wb), "white mummy waits without a time stop")
	var cleared := [0]
	b.blocks_cleared.connect(func(n, _l, _p, _c, sym): cleared[0] += n)
	b.rise_pause = 2.5
	_run_for(b, 2.0)
	check(cleared[0] >= 3 and b.walk_count() == 0, "white mummy walks during the stop, resolves as wildcard and clears the match")
	b.free()
	var b2 = _make_board()
	_checker(b2)
	b2.grid[11][0].sp = "wild"
	check(b2.can_mummy_target(Vector2i(0, 11)), "a universal wildcard is a valid spell 1 target")
	check(b2.make_walk_mummy(Vector2i(0, 11)), "targeting a wildcard starts wrapping")
	check(int(b2.grid[11][0].get("wrap_to", 0)) == 2, "wildcard target is wrapped for a white universal mummy")
	_run_for(b2, 1.6)
	check(b2.grid[11][0].sp == "wild" and int(b2.grid[11][0].get("walk", 0)) == 2, "wildcard target becomes a white universal mummy after 1.5 s")
	b2.free()

## Real gameplay timing (creator's correction, 2026-12-20): a 5-match opened by a real swap clears/falls before the
## stop clock ticks; the mummy must still walk its 2 cells during that same stop and close the green match.
func test_mummy_walk_real_match_stop() -> void:
	var b = _make_board()
	b._empty_grid()
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = null if r < 4 else b.new_block((r + c * 2) % 5)
	# green mummy at (0,11), green pair at (3,11),(4,11): it must walk (0,11)->(1,11)->(2,11) to match.
	b.grid[11][0].t = 2
	b.grid[11][3].t = 2
	b.grid[11][4].t = 2
	# vertical 5-match of colour 1 in column 2 rows 5..9 via swap (7,2)<->(7,3)
	b.grid[5][2].t = 1
	b.grid[6][2].t = 1
	b.grid[7][2].t = 3
	b.grid[8][2].t = 1
	b.grid[9][2].t = 1
	b.grid[7][3].t = 1
	var mummy = b.grid[11][0]
	mummy.walk = 1
	mummy.walk_t = b.WALK_FIRST
	check(b.find_matches().is_empty(), "real stop board starts with no matches")
	var steps := [0]
	var cleared := [0]
	b.walker_stepped.connect(func(_cell, _white): steps[0] += 1)
	b.blocks_cleared.connect(func(n, _l, _p, _c, _s): cleared[0] += n)
	check(b.try_swap(7, 2), "real 5-match swap accepted")
	var p0 := -1.0
	for i in 30:
		b.step(DT)
		if cleared[0] > 0:
			if p0 < 0.0:
				p0 = b.rise_pause
			elif b.any_clearing():
				check(absf(b.rise_pause - p0) < 0.001,
					"stop clock is frozen while the match is still clearing (%.2f s)" % b.rise_pause)
				break
	check(p0 > 0.5, "the 5-match opened a stop time (%.2f s)" % p0)
	_run_for(b, 2.0)
	check(steps[0] >= 2, "mummy walks multiple cells in the stop after the board settles (%d steps)" % steps[0])
	check(cleared[0] >= 8 and b.walk_count() == 0,
		"the mummy closes the green match in the same stop (cleared %d, walkers %d)" % [cleared[0], b.walk_count()])
	b.free()


## Creator, 2026-12-21: the mummies must move during the half-time of ANY match, even a plain 3-match (which opens no
## rise stop). The pile keeps rising: the 3-match must not freeze it.
func test_mummy_walk_after_plain_3_match() -> void:
	var b = _make_board()
	b._empty_grid()
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = null if r < 4 else b.new_block((r + c * 2) % 5)
	b.grid[11][0].t = 2
	b.grid[11][3].t = 2
	b.grid[11][4].t = 2
	# plain vertical 3-match of colour 1 in column 2 rows 6..8 via swap (7,2)<->(7,3)
	b.grid[6][2].t = 1
	b.grid[7][2].t = 3
	b.grid[8][2].t = 1
	b.grid[7][3].t = 1
	var mummy = b.grid[11][0]
	mummy.walk = 1
	mummy.walk_t = b.WALK_FIRST
	check(b.find_matches().is_empty(), "3-match board starts with no matches")
	var steps := [0]
	var cleared := [0]
	b.walker_stepped.connect(func(_cell, _white): steps[0] += 1)
	b.blocks_cleared.connect(func(n, _l, _p, _c, _s): cleared[0] += n)
	check(b.try_swap(7, 2), "plain 3-match swap accepted")
	var max_pause := 0.0
	var t := 0.0
	var first_step_clearing := [-1]
	b.walker_stepped.connect(func(_cell, _white): if first_step_clearing[0] < 0: first_step_clearing[0] = 1 if b.any_clearing() else 0)
	while t < 3.0:
		b.step(DT)
		max_pause = maxf(max_pause, b.rise_pause)
		t += DT
	check(max_pause <= 0.0001, "a plain 3-match opens no rise stop (%.2f s)" % max_pause)
	check(steps[0] >= 2, "mummy walks after a plain 3-match (%d steps)" % steps[0])
	check(first_step_clearing[0] == 1, "the first step happens DURING the match clear, not after it")
	check(cleared[0] >= 6 and b.walk_count() == 0, "the mummy closes the green match (cleared %d, walkers %d)" % [cleared[0], b.walk_count()])
	# at rest (no match) the mummy stays still
	var b2 = _make_board()
	b2._empty_grid()
	for r in b2.ROWS:
		for c in b2.COLS:
			b2.grid[r][c] = null if r < 4 else b2.new_block((r + c * 2) % 5)
	b2.grid[11][0].t = 2
	b2.grid[11][3].t = 2
	b2.grid[11][4].t = 2
	b2.grid[11][0].walk = 1
	b2.grid[11][0].walk_t = b2.WALK_FIRST
	var steps2 := [0]
	b2.walker_stepped.connect(func(_cell, _white): steps2[0] += 1)
	_run_for(b2, 2.0)
	check(steps2[0] == 0, "with no match the mummy stays still")
	# Restless Sands (no_stop): at rest they stand still too (their march after a match: test_drag_sequence.gd)
	var b3 = _make_board()
	b3.no_stop = true
	check(not b3.walk_active(), "no walk window at rest")
	b.free()
	b2.free()
	b3.free()


func test_mummy_targets_and_levels() -> void:
	var b = _make_board()
	_checker(b)
	b.grid[11][0].sp = "coin"
	b.grid[11][1].sp = "mummy"
	b.grid[11][2].sp = "scale"
	b.grid[11][3].sp = "radiant"
	b.grid[11][4].sp = "gold"
	b.grid[11][5].sp = "wild"
	check(not b.can_mummy_target(Vector2i(0, 11)), "coins cannot be targeted")
	check(not b.can_mummy_target(Vector2i(1, 11)), "red mummies cannot be targeted at Lv.1-2")
	check(not b.can_mummy_target(Vector2i(2, 11)), "Apep rocks cannot be targeted at Lv.1-2")
	check(b.can_mummy_target(Vector2i(3, 11)) and b.can_mummy_target(Vector2i(4, 11)) and b.can_mummy_target(Vector2i(5, 11)),
		"radiant, gold and wildcard blocks can be targeted")
	check(not b.make_walk_mummy(Vector2i(0, 11)), "make_walk_mummy refuses a coin")
	var sc := SpellCtrl.new("anubis")
	check(sc.mummy_target_count() == 1, "Lv.1 picks 1 block")
	sc.spells["mummy_path"].charge = 100.0
	var r1 := sc.cast_mummy_path(b, [Vector2i(0, 10)])
	check(bool(r1.ok) and sc.get_charge("mummy_path") == 0.0, "Lv.1 cast consumes the charge")
	check(int(b.grid[10][0].get("wrap_to", 0)) == 1 and int(b.grid[10][0].get("walk", 0)) == 0, "Lv.1 starts the 1.5 s wrap on the picked block")
	_run_for(b, 1.6)
	check(int(b.grid[10][0].get("walk", 0)) == 1, "the wrapped block is a walking mummy once the wrap ends")
	var b2 = _make_board()
	_checker(b2)
	sc.upgrade_spell("mummy_path")
	check(sc.mummy_target_count() == 2, "Lv.2 picks 2 blocks")
	sc.spells["mummy_path"].charge = 100.0
	var r2 := sc.cast_mummy_path(b2, [Vector2i(0, 10), Vector2i(1, 10)])
	check(bool(r2.ok) and b2.wrap_count() == 2, "Lv.2 starts wrapping 2 picked blocks")
	_run_for(b2, 1.6)
	check(b2.walk_count() == 2, "Lv.2 turns 2 picked blocks into walking mummies")
	var b3 = _make_board()
	_checker(b3)
	for c in 4:
		b3.grid[11][c].sp = "mummy" if c % 2 == 0 else "scale"
	sc.upgrade_spell("mummy_path")
	check(sc.mummy_target_count() == 3, "Lv.3 picks 3 blocks")
	sc.spells["mummy_path"].charge = 100.0
	var r3 := sc.cast_mummy_path(b3, [Vector2i(0, 10), Vector2i(1, 10), Vector2i(2, 10)])
	check(bool(r3.ok) and (r3.made as Array).size() == 3, "Lv.3 picks 3 blocks to wrap")
	check((r3.white as Array).size() == 3, "Lv.3 converts at most 3 negative blocks (4 on board -> 3) (%d)" % (r3.white as Array).size())
	check(b3.wrap_count() == 6, "3 picked blocks + 3 negatives are all wrapping (6)")
	_run_for(b3, 1.6)
	var whites := 0
	var negs := 0
	for c in 4:
		var bb = b3.grid[11][c]
		if int(bb.get("walk", 0)) == 2 and bb.sp == "wild":
			whites += 1
		elif bb.sp == "mummy" or bb.sp == "scale":
			negs += 1
	check(whites == 3 and negs == 1, "3 negatives became white mummies and the 4th stayed negative")
	check(b3.walk_count() == 6, "all 6 wrapped blocks are walking mummies after 1.5 s")
	b.free()
	b2.free()
	b3.free()

func test_linen_wrap_recharge_and_board_lock() -> void:
	var sc := SpellCtrl.new("anubis")
	sc.spells["linen_wrap"].charge = 100.0
	var r := sc.cast_linen_wrap(null)
	check(bool(r.ok) and absf(sc.wrap_left - 5.0) < 0.01 and sc.is_wrap_active(), "Lv.1 wrap lasts 5 s and is active")
	check(sc.get_charge("linen_wrap") == 0.0, "cast consumes the charge")
	sc.add_charge_from_clear({5: 3}, {}, "", true)
	check(sc.get_charge("linen_wrap") == 0.0, "the wrap does not recharge while active")
	sc.add_charge_from_clear({0: 3}, {}, "", true)
	check(sc.get_charge("linen_wrap") == 0.0, "universal charge is also blocked while active")
	check(sc.get_charge("mummy_path") > 0.0, "other spells keep charging while the wrap is active")
	sc.tick(0.0, 2.0)
	check(absf(sc.wrap_left - 3.0) < 0.01, "wrap counts down with game time")
	sc.tick(0.0, 3.1)
	check(not sc.is_wrap_active() and sc.wrap_left == 0.0, "wrap ends after its duration")
	sc.add_charge_from_clear({5: 3}, {}, "", true)
	check(absf(sc.get_charge("linen_wrap") - 30.0) < 0.01, "once the wrap ends, lotus charges it again (+30)")
	sc.upgrade_spell("linen_wrap")
	sc.spells["linen_wrap"].charge = 100.0
	sc.cast_linen_wrap(null)
	check(absf(sc.wrap_left - 10.0) < 0.01, "Lv.2 wrap lasts 10 s")
	sc.cancel_ankh()
	sc.wrap_left = 0.0
	sc.upgrade_spell("linen_wrap")
	sc.spells["linen_wrap"].charge = 100.0
	sc.cast_linen_wrap(null)
	check(absf(sc.wrap_left - 15.0) < 0.01, "Lv.3 wrap lasts 15 s")

	# Board: the rise locks at the top and never tops out while top_wrap is true
	var b = _make_board()
	_checker(b)
	b.grace_time = 1.6
	b.top_wrap = true
	_run_for(b, 4.0)
	check(not b.over, "with the wrap active the board never tops out (4 s with the top row occupied)")
	b.top_wrap = false
	_run_for(b, 2.2)
	check(b.over, "once the wrap ends, the top row occupied tops out after the normal grace")
	b.free()


func _destroy_and_settle(b, cells: Array) -> void:
	b.destroy_cells(cells, false, "")
	_run_for(b, 1.4)


func test_ankh_history_and_flow() -> void:
	var b = _make_board()
	_checker(b)
	var cells := []
	for c in 6:
		cells.append(Vector2i(c, 11))
	# colours 0..4 + one special (coin) at the bottom row
	for c in 5:
		b.grid[11][c].t = c
	b.grid[11][5].sp = "coin"
	_destroy_and_settle(b, [cells[0]])
	_destroy_and_settle(b, [cells[1]])
	_destroy_and_settle(b, [cells[2]])
	_destroy_and_settle(b, [cells[3]])
	_destroy_and_settle(b, [cells[4]])
	_destroy_and_settle(b, [cells[5]])
	check(b.destroyed_history.size() >= 6, "destroyed blocks are remembered in order (%d)" % b.destroyed_history.size())
	var non_special := b.recent_destroyed(5, false)
	check(non_special.size() == 5 and int(non_special[0].t) == 0 and int(non_special[4].t) == 4, "recent_destroyed skips specials and returns oldest -> newest")
	var with_special := b.recent_destroyed(5, true)
	check(with_special.size() == 5 and String(with_special[4].sp) == "coin", "recent_destroyed includes specials when asked")
	var sc := SpellCtrl.new("anubis")
	sc.spells["ankh_return"].charge = 100.0
	var choices := sc.begin_ankh_choose(b)
	check(sc.ankh_phase == "choose" and choices.size() == 3 and absf(sc.ankh_choose_left - 3.0) < 0.01, "Lv.1 offers the last 3 destroyed blocks for 3 s")
	check(sc.get_charge("ankh_return") == 0.0, "Ankh consumes its charge when the offer opens")
	check(not sc.ankh_place(b, Vector2i(0, 10)), "cannot place before picking a destroyed block")
	check(sc.ankh_pick_choice(1), "picking a destroyed block enters the place phase")
	check(sc.ankh_phase == "place", "phase is 'place' after the pick")
	var target := Vector2i(2, 9)
	var old_block = b.grid[target.y][target.x]
	var wanted_t: int = int(sc.ankh_choices[1].t)
	check(sc.ankh_place(b, target), "clicking a board block replaces it with the chosen destroyed block")
	check(b.grid[target.y][target.x] != null and int(b.grid[target.y][target.x].t) == wanted_t and not is_same(b.grid[target.y][target.x], old_block),
		"the clicked block was replaced by a fresh block of the chosen type")
	check(sc.ankh_phase == "" and sc.ankh_pick == -1, "place phase ends after placing")
	# expiry loses the charge and clears the offer
	sc.spells["ankh_return"].charge = 100.0
	sc.begin_ankh_choose(b)
	var res := sc.tick(3.05, 0.1)
	check(res == "ankh_expired" and sc.ankh_phase == "" and sc.ankh_choices.is_empty(), "3 s without a pick -> ankh_expired, offer cleared")
	check(sc.get_charge("ankh_return") == 0.0, "expired Ankh loses the charge")
	# Lv.2: last 5 non-specials; Lv.3: last 5 including specials
	sc.upgrade_spell("ankh_return")
	var ch2 := sc.begin_ankh_choose(b)
	check(ch2.size() == 5 and String(ch2[4].sp) == "", "Lv.2 offers the last 5 non-special blocks (%d)" % ch2.size())
	sc.cancel_ankh()
	sc.upgrade_spell("ankh_return")
	var ch3 := sc.begin_ankh_choose(b)
	check(ch3.size() == 5 and String(ch3[4].sp) == "coin" and int(ch3[0].t) == 1, "Lv.3 offers the last 5 including special blocks")
	b.free()


func test_duat_marks_and_detonation() -> void:
	var b = _make_board()
	_checker(b)
	var sc := SpellCtrl.new("anubis")
	sc.spells["duat_flames"].charge = 100.0
	var r1 := sc.cast_duat_flames(b)
	check(bool(r1.ok) and (r1.marked as Array).size() == 1 and b.burn_count() == 1, "Lv.1 burns 1 bottom block")
	var p1: Vector2i = (r1.marked as Array)[0]
	var col_bottom: int = int(b.ROWS) - 1
	for rr in range(b.ROWS - 1, -1, -1):
		if b.grid[rr][p1.x] != null:
			col_bottom = rr
			break
	check(p1.y == col_bottom and bool(b.grid[p1.y][p1.x].burn), "the burned block is the bottom block of its column")
	check(sc.get_charge("duat_flames") == 0.0, "cast consumes the charge")
	b.free()
	for lvl in [2, 3]:
		var bl = _make_board()
		_checker(bl)
		if lvl == 2:
			sc.upgrade_spell("duat_flames")
		else:
			sc.upgrade_spell("duat_flames")
		sc.spells["duat_flames"].charge = 100.0
		var rl := sc.cast_duat_flames(bl)
		check((rl.marked as Array).size() == lvl and bl.burn_count() == lvl, "Lv.%d burns %d bottom blocks" % [lvl, lvl])
		# marked cells are in distinct columns
		var cols := {}
		for p in (rl.marked as Array):
			cols[(p as Vector2i).x] = true
		check(cols.size() == lvl, "Lv.%d burns blocks in %d distinct columns" % [lvl, lvl])
		bl.free()

	# Detonation on match: matching the burned block clears every normal block of that symbol on the whole board
	var bd = _make_board()
	_checker(bd)
	bd.grid[11][0].t = 2
	bd.grid[11][1].t = 2
	bd.grid[11][2].t = 2
	bd.grid[11][0].burn = true
	bd.grid[6][4].t = 2
	bd.grid[9][5].t = 2
	bd.grid[8][3].t = 2
	bd.grid[8][3].sp = "radiant"   # special of the same symbol: stays intact
	bd.grid[10][2].t = 3            # other symbol: untouched
	bd.grid[10][3].t = 2            # normal same symbol away from the match
	bd.step(DT)
	var det := [Vector2i(4, 6), Vector2i(5, 9), Vector2i(3, 10)]
	var all_clear := true
	for p in det:
		var bb = bd.grid[p.y][p.x]
		if bb == null or bb.s != BoardScript.S.CLEAR:
			all_clear = false
	check(all_clear, "a burned block in a match detonates every normal block of that symbol on the whole board")
	check(bd.grid[8][3].sp == "radiant" and bd.grid[8][3].s != BoardScript.S.CLEAR, "special blocks of the same symbol stay intact")
	check(bd.grid[10][2].s != BoardScript.S.CLEAR, "other symbols are untouched")
	_run_for(bd, 1.6)
	check(bd.burn_count() == 0, "burned blocks are gone after the detonation")
	bd.free()

	# A normal match without a burned block does NOT detonate
	var bn = _make_board()
	_checker(bn)
	bn.grid[11][0].t = 2
	bn.grid[11][1].t = 2
	bn.grid[11][2].t = 2
	bn.grid[6][4].t = 2
	bn.step(DT)
	check(bn.grid[6][4].s != BoardScript.S.CLEAR, "without a burned block, other blocks of the symbol are not detonated")
	bn.free()


func test_persistence_and_upgrades() -> void:
	var sc := SpellCtrl.new("anubis")
	sc.spells["linen_wrap"].charge = 100.0
	sc.cast_linen_wrap(null)
	sc.tick(0.0, 2.0)
	sc.upgrade_spell("duat_flames")
	sc.upgrade_spell("duat_flames")
	sc.begin_ankh_choose(_make_board())
	var d := sc.to_dict()
	var sc2 := SpellCtrl.new("anubis")
	sc2.from_dict(d)
	check(absf(sc2.wrap_left - 3.0) < 0.01 and absf(sc2.wrap_total - 5.0) < 0.01, "wrap timer survives the run save round-trip")
	check(sc2.get_level("duat_flames") == 3, "spell levels survive the run save round-trip")
	check(sc2.ankh_phase == "", "the transient Ankh selection is not restored")
	var eligible := sc.eligible_upgrades()
	check(eligible == ["mummy_path", "linen_wrap", "ankh_return"] and not ("duat_flames" in eligible), "eligible upgrades exclude the maxed spell")
	check(sc.check_upgrade_milestone(5000).size() == 3, "5000-point milestone offers the remaining Anubis spells")
