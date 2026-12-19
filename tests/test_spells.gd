extends SceneTree
## Unit tests for Ra's 4-spell overhaul, 4s slow-mo fail -> 10s cooldown, reduced unit destruction,
## 15k Mythic upgrades, flash modes, and Chain x15 Ink & Papyrus filter unlock.
## Run: godot --headless --path . -s res://tests/test_spells.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const SpellCtrl = preload("res://scripts/spells/spell_controller.gd")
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
	return b


func _fill_safe(b) -> void:
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = b.new_block((r * 2 + c) % 5)


func _run_for(b, secs: float) -> void:
	var t := 0.0
	while t < secs:
		b.step(DT)
		t += DT


func _run() -> void:
	test_symbol_routing_and_radiant()
	test_unit_destroy_balance_and_scales()
	test_slowmo_fail_keeps_charge_and_cooldown()
	test_line_cut_levels()
	test_sun_beam_levels()
	test_divine_light_levels()
	test_light_burst_levels_and_ring()
	test_drawing_grades()
	test_relic_augments()
	test_upgrade_15k_milestones()
	test_flash_modes_and_chain15_filter()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func test_symbol_routing_and_radiant() -> void:
	var sc := SpellCtrl.new()
	sc.add_charge_from_clear({0: 3}, {}, "", true) # sun -> sun_beam
	check(absf(sc.get_charge("sun_beam") - 30.0) < 0.01, "sun match charges sun_beam (+30)")
	check(sc.get_charge("line_cut") == 0.0, "sun match does not charge line_cut")
	sc.add_charge_from_clear({1: 3}, {}, "", true) # pyramid -> divine_light
	check(absf(sc.get_charge("divine_light") - 30.0) < 0.01, "pyramid match charges divine_light")
	sc.add_charge_from_clear({4: 3}, {}, "", true) # eye -> light_burst
	check(absf(sc.get_charge("light_burst") - 30.0) < 0.01, "eye match charges light_burst")
	sc.add_charge_from_clear({2: 3}, {}, "", true) # scarab -> line_cut
	check(absf(sc.get_charge("line_cut") - 30.0) < 0.01, "scarab match charges line_cut")
	# ankh (3) splits across all 4
	var before_sb := sc.get_charge("sun_beam")
	sc.add_charge_from_clear({3: 3}, {}, "", true)
	check(sc.get_charge("sun_beam") > before_sb, "ankh distributes charge to all spells")
	# radiant block gives 1.5x base charge (2 normal + 1 radiant * 1.5 = 3.5 units = 35 charge)
	sc.reset()
	sc.add_charge_from_clear({0: 3}, {0: 1}, "", true)
	check(absf(sc.get_charge("sun_beam") - 35.0) < 0.01, "radiant block grants 1.5x base spell charge (35)")
	# Coração Radiante: each copy adds +1x, capped at 3 stacks (2.5x, 3.5x, 4.5x)
	var expected := [35.0, 45.0, 55.0, 65.0, 65.0]
	for n in 5:
		sc.reset()
		sc.set_radiant_heart_stacks(n)
		sc.add_charge_from_clear({0: 3}, {0: 1}, "", true)
		check(absf(sc.get_charge("sun_beam") - expected[n]) < 0.01,
			"Coração Radiante %d cópia(s): %.1f carga radiante -> %.0f de carga (cap 3)" % [n, sc.radiant_charge_mult(), expected[n]])
	# stacks survive run save round-trip and cap at 3
	sc.reset()
	sc.set_radiant_heart_stacks(2)
	var sc2 := SpellCtrl.new()
	sc2.from_dict(sc.to_dict())
	check(sc2.radiant_heart_stacks == 2 and absf(sc2.radiant_charge_mult() - 3.5) < 0.001,
		"Coração Radiante stacks persist in the run save (2 -> 3.5x)")
	sc2.set_radiant_heart_stacks(9)
	check(sc2.radiant_heart_stacks == 3 and absf(sc2.radiant_charge_mult() - 4.5) < 0.001,
		"Coração Radiante caps at 3 stacks (4.5x)")


func test_unit_destroy_balance_and_scales() -> void:
	var b = _make_board()
	_fill_safe(b)
	b.grid[11][2].sp = "scale"
	var sc := SpellCtrl.new()
	b.cells_destroyed.connect(func(_cnt, syms, rads, src, is_match, _center):
		sc.add_charge_from_clear(syms, rads, src, is_match))
	# Destroy 4 sun (0) blocks using sun_beam (source_spell = "sun_beam") and a scarab (2) block + scale (11,2)
	b.grid[10][0].t = 0
	b.grid[10][1].t = 0
	b.grid[10][2].t = 2
	var hit := [Vector2i(0, 10), Vector2i(1, 10), Vector2i(2, 10), Vector2i(2, 11)]
	var cleared: int = b.destroy_cells(hit, "sun_beam", false)
	check(cleared == 3, "destroy_cells clears 3 normal blocks and cracks scale separately")
	check(b.grid[11][2].sp == "", "destroy_cells cracks Apep scale in area")
	check(sc.get_charge("sun_beam") == 0.0, "unit destruction never recharges its source spell (no loop)")
	check(absf(sc.get_charge("line_cut") - 2.5) < 0.01, "unit destruction grants reduced (25%) charge to other spells")
	b.free()


func test_slowmo_fail_keeps_charge_and_cooldown() -> void:
	var sc := SpellCtrl.new()
	sc.spells["sun_beam"].charge = 100.0
	check(sc.begin_aim("sun_beam"), "begins slow-mo aim when ready")
	check(sc.aiming_spell == "sun_beam" and absf(sc.aim_time_left - 4.0) < 0.01, "aim window starts at 4.0s")
	var res := sc.tick(4.1, 1.0)
	check(res == "aim_failed", "4s timeout triggers aim_failed")
	check(sc.get_charge("sun_beam") == 100.0, "failed gesture preserves 100% charge")
	check(absf(sc.get_cooldown("sun_beam") - 10.0) < 0.01, "failed gesture sets 10s cooldown")
	check(not sc.begin_aim("sun_beam"), "cannot aim during 10s cooldown")
	sc.tick(0.0, 10.1)
	check(sc.is_ready("sun_beam"), "spell is ready again after 10s cooldown")


func test_line_cut_levels() -> void:
	var b = _make_board()
	_fill_safe(b)
	var sc := SpellCtrl.new()
	sc.spells["line_cut"].charge = 100.0
	check(sc.begin_aim("line_cut"), "line_cut aim begins")
	var bud1 := sc.ink_budget
	check(sc.strokes_allowed == 1, "line_cut Lv.1 allows 1 stroke")
	var r1 := sc.cast_line_cut(b, [Vector2i(0, 11), Vector2i(1, 11)])
	check(bool(r1.ok) and int(r1.destroyed) == 2 and sc.get_charge("line_cut") == 0.0, "line_cut Lv.1 destroys traced cells")
	sc.upgrade_spell("line_cut")
	sc.spells["line_cut"].charge = 100.0
	sc.begin_aim("line_cut")
	check(sc.strokes_allowed == 2 and sc.ink_budget > bud1, "line_cut Lv.2 allows 2 strokes and increases ink bar")
	sc.cast_line_cut(b, [Vector2i(2, 11)])
	sc.upgrade_spell("line_cut")
	sc.spells["line_cut"].charge = 100.0
	sc.begin_aim("line_cut")
	check(sc.ink_budget > bud1 * 1.6, "line_cut Lv.3 increases ink bar further")
	b.free()


func test_sun_beam_levels() -> void:
	var b = _make_board()
	_fill_safe(b)
	var sc := SpellCtrl.new()
	sc.spells["sun_beam"].charge = 100.0
	var r1 := sc.cast_sun_beam(b, 1)
	check(r1.cols.size() == 1 and int(r1.destroyed) == b.ROWS, "sun_beam Lv.1 clears 1 column")
	_run_for(b, 0.8)
	_fill_safe(b)
	sc.upgrade_spell("sun_beam")
	sc.spells["sun_beam"].charge = 100.0
	var r2 := sc.cast_sun_beam(b, 1)
	check(r2.cols.size() == 2 and int(r2.destroyed) == b.ROWS * 2, "sun_beam Lv.2 clears 2 columns")
	_run_for(b, 0.8)
	_fill_safe(b)
	sc.upgrade_spell("sun_beam")
	sc.spells["sun_beam"].charge = 100.0
	var r3 := sc.cast_sun_beam(b, 0)
	var expected: int = b.ROWS * 2 + (b.COLS - 2)
	check(bool(r3.bottom_row) and int(r3.destroyed) == expected, "sun_beam Lv.3 clears 2 columns + entire bottom row (%d)" % int(r3.destroyed))
	b.free()


func test_relic_augments() -> void:
	var b = _make_board()
	_fill_safe(b)
	var sc := SpellCtrl.new()
	sc.beam_extra_cols = 1
	check(sc.sun_beam_cols(1).cols.size() == 2, "Sun Lens: Lv.1 beam preview covers 2 columns")
	sc.spells["sun_beam"].charge = 100.0
	var r := sc.cast_sun_beam(b, 1)
	check(r.cols.size() == 2 and int(r.destroyed) == b.ROWS * 2, "Sun Lens: +1 column on the cast")
	sc.spells["line_cut"].charge = 100.0
	sc.begin_aim("line_cut")
	var base := sc.ink_budget
	sc.aiming_spell = ""
	sc.ink_bonus = 0.25
	sc.begin_aim("line_cut")
	check(absf(sc.ink_budget - base * 1.25) < 0.001, "Ink Pot: ink bar 25% longer")
	b.free()


func test_divine_light_levels() -> void:
	var b = _make_board()
	_fill_safe(b)
	# Set up guaranteed swap match: row 11: [0, 1, 0, 0, 2, 3]
	b.grid[11][0].t = 0
	b.grid[11][1].t = 1
	b.grid[11][2].t = 0
	b.grid[11][3].t = 0
	var sc := SpellCtrl.new()
	sc.spells["divine_light"].charge = 100.0
	var res := sc.cast_divine_light(b)
	check(absf(sc.divine_light_left - 5.0) < 0.01 and not res.matchable.is_empty(), "divine_light activates 5s & finds matchable cells")
	sc.tick(0.0, 3.0)
	sc.upgrade_spell("divine_light")
	sc.add_charge_from_clear({1: 3}, {}, "", true) # pyramid match resets timer at Lv.2
	check(absf(sc.divine_light_left - 5.0) < 0.01, "divine_light Lv.2 resets 5s timer on pyramid match")
	sc.upgrade_spell("divine_light")
	check(sc.is_divine_gilded(), "divine_light Lv.3 enables gilded bonus while active")
	b.free()


func test_light_burst_levels_and_ring() -> void:
	var b = _make_board()
	_fill_safe(b)
	var sc := SpellCtrl.new()
	sc.spells["light_burst"].charge = 100.0
	var r1 := sc.cast_light_burst(b)
	check(r1.marked.size() == 1, "light_burst Lv.1 marks 1 bottom block")
	sc.upgrade_spell("light_burst")
	sc.spells["light_burst"].charge = 100.0
	var r2 := sc.cast_light_burst(b)
	check(r2.marked.size() == 2, "light_burst Lv.2 marks 2 bottom blocks")
	sc.upgrade_spell("light_burst")
	sc.spells["light_burst"].charge = 100.0
	var r3 := sc.cast_light_burst(b)
	check(r3.marked.size() == 3, "light_burst Lv.3 marks 3 bottom blocks")
	# the whole 3x3 ring around the marked stone detonates on match
	var b2 = _make_board()
	_fill_safe(b2)
	b2.grid[10][1].t = 0; b2.grid[10][2].t = 0; b2.grid[10][3].t = 0
	b2.grid[10][2].sp = "light_burst"
	b2.step(DT)
	var diags := [Vector2i(1, 9), Vector2i(2, 9), Vector2i(3, 9), Vector2i(1, 11), Vector2i(2, 11), Vector2i(3, 11)]
	var all_clearing := true
	for d in diags:
		if b2.grid[d.y][d.x] == null or b2.grid[d.y][d.x].s != BoardScript.S.CLEAR:
			all_clearing = false
	check(all_clearing, "light_burst match detonates the stones around the marked one (3x3 ring)")
	b.free()
	b2.free()


## Draws a straight-segment polyline through `offsets` (relative to `mid`), sampled every ~14 px.
func _trace(mid: Vector2, offsets: Array, steps := 16) -> Array:
	var pts := []
	for i in range(1, offsets.size()):
		var a: Vector2 = mid + offsets[i - 1]
		var b: Vector2 = mid + offsets[i]
		for k in steps:
			pts.append(a.lerp(b, float(k) / steps))
	pts.append(mid + offsets[offsets.size() - 1])
	return pts


func test_drawing_grades() -> void:
	check(SpellCtrl.GRADE_POINTS[SpellCtrl.GRADE_NICE] == 100 and SpellCtrl.GRADE_POINTS[SpellCtrl.GRADE_GOOD] == 500
		and SpellCtrl.GRADE_POINTS[SpellCtrl.GRADE_PERFECT] == 1000, "drawing grades are worth 100 / 500 / 1000 points")
	check(SpellCtrl.stencil_segments("line_cut").is_empty() and SpellCtrl.stencil_segments("sun_beam").is_empty(),
		"line_cut and sun_beam have no drawing stencil (out of scope)")
	var mid := Vector2(360, 690)
	var tri := [Vector2(0, -110), Vector2(110, 90), Vector2(-110, 90)]
	var tri_closed := [tri[0], tri[1], tri[2], tri[0]]
	check(SpellCtrl.grade_drawing("divine_light", [_trace(mid, tri_closed)], mid) == SpellCtrl.GRADE_PERFECT,
		"clean triangle trace = PERFECT")
	# Hand jitter (up to 12 px) still counts as PERFECT.
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var shaky := []
	for q in _trace(mid, tri_closed):
		shaky.append(q + Vector2(rng.randf_range(-12, 12), rng.randf_range(-12, 12)))
	check(SpellCtrl.grade_drawing("divine_light", [shaky], mid) == SpellCtrl.GRADE_PERFECT,
		"triangle traced with hand jitter stays PERFECT")
	check(SpellCtrl.grade_drawing("divine_light", [_trace(mid, tri)], mid) == SpellCtrl.GRADE_GOOD,
		"triangle missing one side (2 of 3 sides, ~78% correct) = GOOD")
	check(SpellCtrl.grade_drawing("divine_light", [_trace(mid, [tri[0], tri[1]])], mid) == SpellCtrl.GRADE_NICE,
		"one side of the triangle (~45% correct) = NICE")
	check(SpellCtrl.grade_drawing("divine_light", [[Vector2(200, 300), Vector2(400, 300)]], mid) == SpellCtrl.GRADE_TRY_AGAIN,
		"wrong drawing far from the triangle = Try again, not NICE")
	check(SpellCtrl.grade_drawing("divine_light", [[mid + Vector2(0, -40), mid + Vector2(30, -10)]], mid) == SpellCtrl.GRADE_TRY_AGAIN,
		"tiny mark at the center did not attempt the triangle = Try again")
	var x1 := [Vector2(-95, -95), Vector2(95, 95)]
	var x2 := [Vector2(95, -95), Vector2(-95, 95)]
	check(SpellCtrl.grade_drawing("divine_light", [_trace(mid, x1), _trace(mid, x2)], mid) == SpellCtrl.GRADE_TRY_AGAIN,
		"X drawn instead of the triangle = Try again")
	check(SpellCtrl.grade_drawing("light_burst", [_trace(mid, x1), _trace(mid, x2)], mid) == SpellCtrl.GRADE_PERFECT,
		"X drawn as two clean diagonals = PERFECT")
	check(SpellCtrl.grade_drawing("light_burst", [_trace(mid, x1), _trace(mid, [x2[0], Vector2(0, 0)])], mid) == SpellCtrl.GRADE_GOOD,
		"X with one full diagonal and half of the other (~80% correct) = GOOD")
	check(SpellCtrl.grade_drawing("light_burst", [_trace(mid, x1)], mid) == SpellCtrl.GRADE_GOOD,
		"single clean diagonal of the X (~60% correct) = GOOD")
	check(SpellCtrl.grade_drawing("light_burst", [_trace(mid, tri_closed)], mid) == SpellCtrl.GRADE_TRY_AGAIN,
		"triangle drawn in the X spell = Try again, not NICE")
	check(SpellCtrl.grade_drawing("light_burst", [[Vector2(160, 400), Vector2(180, 520), Vector2(420, 400)]], mid) == SpellCtrl.GRADE_TRY_AGAIN,
		"scribble far from the X = Try again")
	# correctness is a 0..1 percentage: a full clean trace is 100%, an untouched stencil is 0%.
	check(absf(SpellCtrl.drawing_correctness("divine_light", [_trace(mid, tri_closed)], mid) - 1.0) < 0.01,
		"clean triangle correctness = 100%")
	check(SpellCtrl.drawing_correctness("divine_light", [[Vector2(200, 300), Vector2(400, 300)]], mid) < 0.25,
		"drawing that ignores the stencil scores below 25%")


func test_upgrade_15k_milestones() -> void:
	var sc := SpellCtrl.new()
	check(sc.check_upgrade_milestone(4999).is_empty(), "no upgrade below 5000 score")
	var opts1 := sc.check_upgrade_milestone(5000)
	check(opts1.size() == 4, "5000 score offers mythic spell upgrade")
	sc.upgrade_spell("sun_beam")
	sc.upgrade_spell("sun_beam")
	check(sc.get_level("sun_beam") == 3, "spell caps at level 3")
	check(sc.upgrade_spell("sun_beam") == 3, "cannot upgrade past level 3")
	check(not ("sun_beam" in sc.eligible_upgrades()), "maxed spell excluded from upgrade offers")
	check(sc.check_upgrade_milestone(9999).is_empty(), "next milestone requires 10000")
	check(sc.check_upgrade_milestone(10000).size() == 3, "10000 milestone offers remaining eligible spells")


func test_flash_modes_and_chain15_filter() -> void:
	var settings = root.get_node("Settings")
	var save = root.get_node("Save")
	settings.set_value("flash_mode", "normal")
	check(settings.flash_scale() == 1.0 and not settings.reduce_flashes(), "flash_mode normal = 1.0")
	settings.set_value("flash_mode", "reduced")
	check(absf(settings.flash_scale() - 0.35) < 0.01 and settings.reduce_flashes(), "flash_mode reduced = 0.35")
	settings.set_value("flash_mode", "off")
	check(settings.flash_scale() == 0.0 and settings.reduce_flashes(), "flash_mode off = 0.0")
	settings.reset_to_defaults()

	save.reset_progress()
	check(not save.has_filter(save.INK_FILTER_ID), "ink_papyrus filter starts locked")
	check(not save.check_chain_unlocks(14), "chain x14 does not unlock ink_papyrus")
	check(save.check_chain_unlocks(15) and save.has_filter(save.INK_FILTER_ID), "chain x15 unlocks ink_papyrus filter")
	save.set_active_filter(save.INK_FILTER_ID)
	check(save.active_filter == save.INK_FILTER_ID, "unlocked filter can be activated")
	save.reset_progress()
