extends SceneTree
## Unit tests for Set's spells (creator, 2026-12-24): copy_beat, drumming, drum_block and the rhythm definition.
## Run: godot --headless --path . -s res://tests/test_set_spells.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const SpellCtrl = preload("res://scripts/spells/spell_controller.gd")
const RunStateScript = preload("res://scripts/run_state.gd")
const DataScript = preload("res://scripts/data.gd")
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
	b.grace_time = 999.0
	return b


## 2-colour checkerboard: no row or column can ever hold 3 equal blocks.
func _checker(b) -> void:
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = b.new_block((r + c) % 2)


func _run_for(b, secs: float) -> void:
	var t: float = 0.0
	while t < secs:
		b.step(DT)
		t += DT


func _types_of(b) -> Dictionary:
	var out: Dictionary = {}
	for r in b.ROWS:
		for c in b.COLS:
			var block = b.grid[r][c]
			if block != null:
				out[Vector2i(c, r)] = int(block.t)
	return out


func _run() -> void:
	test_kit_and_symbols()
	test_copy_beat_rule_and_negatives()
	test_copy_beat_levels_and_edges()
	test_copy_beat_level3_diagonals()
	test_copy_beat_music()
	test_drumming_spell_and_timing()
	test_drumming_board_stop()
	test_drum_block_mark_and_tap()
	test_drums_matched_signal()
	test_save_fields()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func test_kit_and_symbols() -> void:
	var sc = SpellCtrl.new("set")
	check(sc.order == ["copy_beat", "drumming", "drum_block", "rhythm"], "Set has 4 spells in order")
	check(sc.spells.has("copy_beat") and sc.spells.has("drumming") and sc.spells.has("drum_block") and sc.spells.has("rhythm"),
		"Set spell state is created for the 4 spells")
	check(not sc.spells.has("mummy_path"), "Anubis spells are not part of Set's kit")
	check(sc.spell_for_symbol(1) == "copy_beat", "pyramid charges copy_beat")
	check(sc.spell_for_symbol(5) == "drumming", "lotus charges drumming")
	check(sc.spell_for_symbol(2) == "drum_block", "scarab charges drum_block")
	check(sc.spell_for_symbol(4) == "rhythm", "eye charges rhythm")
	check(sc.spell_for_symbol(0) == "" and sc.spell_for_symbol(3) == "", "sun and ankh are the universal symbols")
	sc.add_charge_from_clear({1: 3}, {}, "", true)
	check(absf(sc.get_charge("copy_beat") - 30.0) < 0.01 and sc.get_charge("drumming") == 0.0,
		"pyramid match charges only copy_beat (+30)")
	sc.reset()
	sc.add_charge_from_clear({5: 3}, {}, "", true)
	check(absf(sc.get_charge("drumming") - 30.0) < 0.01, "lotus match charges drumming (+30)")
	sc.reset()
	sc.add_charge_from_clear({2: 3}, {}, "", true)
	check(absf(sc.get_charge("drum_block") - 30.0) < 0.01, "scarab match charges drum_block (+30)")
	sc.reset()
	sc.add_charge_from_clear({4: 3}, {}, "", true)
	check(absf(sc.get_charge("rhythm") - 30.0) < 0.01, "eye match charges rhythm (+30)")
	sc.reset()
	sc.add_charge_from_clear({0: 3}, {}, "", true)
	var uni_ok := true
	for sid in sc.order:
		if absf(sc.get_charge(sid) - 12.0) > 0.01:
			uni_ok = false
	check(uni_ok, "sun charges every Set spell a little (12 each)")
	sc.reset()
	sc.add_charge_from_clear({3: 3}, {}, "", true)
	var uni_ankh_ok := true
	for sid in sc.order:
		if absf(sc.get_charge(sid) - 12.0) > 0.01:
			uni_ankh_ok = false
	check(uni_ankh_ok, "ankh charges every Set spell a little (12 each)")
	var rhythm_def: Dictionary = SpellCtrl._spell_def("rhythm")
	var rhythm_targets: Array = rhythm_def.get("targets", [])
	var rhythm_bonus: Array = rhythm_def.get("bonus", [])
	var bonus_ok := rhythm_bonus.size() == 3 and absf(float(rhythm_bonus[0]) - 0.20) < 0.0001 \
		and absf(float(rhythm_bonus[1]) - 0.35) < 0.0001 and absf(float(rhythm_bonus[2]) - 0.50) < 0.0001
	check(rhythm_targets == [3, 4, 5] and bonus_ok, "rhythm definition has targets [3,4,5] and bonus [0.20,0.35,0.50]")
	check(DataScript.spell_list("set") == DataScript.SET_SPELLS and DataScript.spell_order("set") == DataScript.SET_SPELL_ORDER,
		"data selectors return Set's spell list and order")
	check("set" in DataScript.ACTIVE_GOD_IDS and int(DataScript.GOD_UNLOCK["set"]) == 0 and int(DataScript.GOD_PRICE["set"]) == 5000
		and not ("set" in DataScript.STORY_GOD_IDS), "Set is playable and bought with 5000 gold (the old unlock table stays for the migration)")
	var ra = SpellCtrl.new()
	check(ra.order == ["line_cut", "sun_beam", "divine_light", "light_burst"], "default SpellCtrl is still Ra")
	var an = SpellCtrl.new("anubis")
	check(an.order == ["mummy_path", "linen_wrap", "ankh_return", "duat_flames"], "Anubis order is unchanged")
	ra.add_charge_from_clear({3: 3}, {}, "", true)
	check(ra.get_charge("sun_beam") > 0.0, "Ra: ankh still distributes to all Ra spells")


func test_copy_beat_rule_and_negatives() -> void:
	var b = _make_board()
	b._empty_grid()
	var src: Dictionary = b.new_block(3)
	src.sp = "chameleon"
	src.hits = 2
	b.grid[5][2] = src
	var mummy: Dictionary = b.new_block(0)
	mummy.sp = "mummy"
	b.grid[4][1] = mummy
	b.grid[4][3] = null
	var sand: Dictionary = b.new_block(1)
	sand.sp = "sand"
	b.grid[6][1] = sand
	var falling: Dictionary = b.new_block(4)
	falling.s = BoardScript.S.FALL
	falling.fy = -10.0
	b.grid[6][3] = falling
	var orth: Dictionary = b.new_block(1)
	b.grid[4][2] = orth
	var cleared := [0]
	var destroyed := [0]
	var drums := [0]
	var specials := [0]
	b.blocks_cleared.connect(func(n, _l, _p, _c, _s): cleared[0] += n)
	b.cells_destroyed.connect(func(_n, _sc, _rc, _sp, _tm, _c): destroyed[0] += 1)
	b.drums_matched.connect(func(points, cells): drums[0] += int(points) + (cells as Array).size())
	b.special_gone.connect(func(_sp): specials[0] += 1)
	var sc = SpellCtrl.new("set")
	sc.spells["copy_beat"].charge = 100.0
	var res: Dictionary = sc.cast_copy_beat(b, [Vector2i(2, 5)])
	check(bool(res.ok) and (res.copied as Array).size() == 2,
		"Lv.1 copy_beat copies only the 2 existing resting diagonals (empty and falling skipped)")
	check(is_same(b.grid[5][2], src) and int(src.hits) == 2, "the picked block stays unchanged")
	var c1 = b.grid[4][1]
	var c2 = b.grid[6][1]
	check(c1 != null and int(c1.t) == 3 and String(c1.sp) == "chameleon" and int(c1.hits) == 0,
		"a diagonal negative becomes an exact copy of the picked block, special kind included")
	check(c2 != null and not is_same(c2, c1) and int(c2.t) == 3 and String(c2.sp) == "chameleon" and int(c2.hits) == 0,
		"the second diagonal negative becomes a fresh copy too")
	check(b.grid[4][3] == null, "empty diagonal cell stays empty")
	check(is_same(b.grid[6][3], falling) and falling.s == BoardScript.S.FALL, "non-resting diagonal block is untouched")
	check(is_same(b.grid[4][2], orth), "orthogonal neighbour is untouched")
	check(cleared[0] == 0 and destroyed[0] == 0 and drums[0] == 0 and specials[0] == 0 and b.destroyed_history.is_empty(),
		"copying destroys, scores and tallies nothing")
	var b2 = _make_board()
	_checker(b2)
	var neg_sps: Array = ["mummy", "scale", "sand", "seal", "metal"]
	var all_blocked := true
	for i in neg_sps.size():
		var cell := Vector2i(i, 11)
		b2.grid[11][i].sp = String(neg_sps[i])
		if b2.can_copy_beat_target(cell):
			all_blocked = false
	check(all_blocked, "negative blocks (mummy, scale, sand, seal, metal) cannot be picked")
	var sc2 = SpellCtrl.new("set")
	sc2.spells["copy_beat"].charge = 100.0
	var res2: Dictionary = sc2.cast_copy_beat(b2, [Vector2i(0, 11)])
	check(not bool(res2.ok) and String(b2.grid[11][0].sp) == "mummy" and absf(sc2.get_charge("copy_beat") - 100.0) < 0.01,
		"a negative pick is refused and does not spend the charge")
	b.free()
	b2.free()


func test_copy_beat_levels_and_edges() -> void:
	var sc = SpellCtrl.new("set")
	check(sc.copy_beat_target_count() == 1, "Lv.1 copy_beat picks 1 block")
	var b1 = _make_board()
	b1._empty_grid()
	var p1: Vector2i = Vector2i(0, 5)
	var p2: Vector2i = Vector2i(3, 5)
	var s1: Dictionary = b1.new_block(3)
	s1.sp = "radiant"
	var s2: Dictionary = b1.new_block(4)
	b1.grid[p1.y][p1.x] = s1
	b1.grid[p2.y][p2.x] = s2
	b1.grid[4][1] = b1.new_block(0)
	b1.grid[6][1] = b1.new_block(0)
	var t2: Dictionary = b1.new_block(1)
	b1.grid[4][2] = t2
	b1.grid[6][2] = b1.new_block(1)
	b1.grid[4][4] = b1.new_block(1)
	b1.grid[6][4] = b1.new_block(1)
	sc.spells["copy_beat"].charge = 100.0
	var r1: Dictionary = sc.cast_copy_beat(b1, [p1, p2])
	check(bool(r1.ok) and (r1.picked as Array).size() == 1 and (r1.picked as Array)[0] == p1,
		"Lv.1 takes only the first of two cells (1 pick)")
	check(int(b1.grid[4][1].t) == 3 and String(b1.grid[4][1].sp) == "radiant",
		"Lv.1 copies the picked special kind onto its diagonal")
	check(String(b1.grid[4][2].sp) == "" and int(b1.grid[4][2].t) == int(t2.t),
		"a second cell beyond the level's pick count is not copied")
	sc.upgrade_spell("copy_beat")
	check(sc.copy_beat_target_count() == 2, "Lv.2 copy_beat picks 2 blocks")
	var b2 = _make_board()
	b2._empty_grid()
	var q1: Vector2i = Vector2i(1, 5)
	var q2: Vector2i = Vector2i(4, 5)
	var d1: Dictionary = b2.new_block(3)
	d1.sp = "radiant"
	var d2: Dictionary = b2.new_block(1)
	d2.drum = 2
	d2.drum_lv = 2
	b2.grid[5][1] = d1
	b2.grid[5][4] = d2
	for cell: Vector2i in [Vector2i(0, 4), Vector2i(2, 4), Vector2i(0, 6), Vector2i(2, 6),
			Vector2i(3, 4), Vector2i(5, 4), Vector2i(3, 6), Vector2i(5, 6)]:
		b2.grid[cell.y][cell.x] = b2.new_block(0)
	sc.spells["copy_beat"].charge = 100.0
	var r2: Dictionary = sc.cast_copy_beat(b2, [q1, q2])
	check(bool(r2.ok) and (r2.picked as Array).size() == 2 and (r2.copied as Array).size() == 8,
		"Lv.2 picks 2 blocks and copies their 4 diagonals each")
	check(int(b2.grid[4][0].t) == 3 and String(b2.grid[4][0].sp) == "radiant",
		"Lv.2 copies the first picked block's special kind")
	var drum_copy = b2.grid[4][3]
	check(drum_copy != null and int(drum_copy.t) == 1 and int(drum_copy.drum) == 1 and int(drum_copy.drum_lv) == 2
		and String(drum_copy.sp) == "", "a copy of a torn drum starts fresh as a whole drum keeping its cast level")
	sc.upgrade_spell("copy_beat")
	check(sc.copy_beat_target_count() == 2, "Lv.3 copy_beat still picks 2 blocks")
	var b3 = _make_board()
	b3._empty_grid()
	var corner: Vector2i = Vector2i(0, 11)
	var cs: Dictionary = b3.new_block(2)
	cs.sp = "coin"
	b3.grid[11][0] = cs
	b3.grid[10][1] = b3.new_block(0)
	sc.spells["copy_beat"].charge = 100.0
	var r3: Dictionary = sc.cast_copy_beat(b3, [corner])
	check(bool(r3.ok) and (r3.copied as Array).size() == 1 and (r3.copied as Array)[0] == Vector2i(1, 10),
		"a corner pick copies only the in-bounds diagonal cell")
	check(int(b3.grid[10][1].t) == 2 and String(b3.grid[10][1].sp) == "coin",
		"corner copy keeps symbol and special kind")
	b1.free()
	b2.free()
	b3.free()


func test_copy_beat_music() -> void:
	var b = _make_board()
	b._empty_grid()
	var sc = SpellCtrl.new("set")
	var src: Dictionary = b.new_block(3)
	src.music = 0.35
	b.grid[5][2] = src
	for cell: Vector2i in [Vector2i(1, 4), Vector2i(3, 4), Vector2i(1, 6), Vector2i(3, 6)]:
		b.grid[cell.y][cell.x] = b.new_block(0)
	sc.spells["copy_beat"].charge = 100.0
	var res: Dictionary = sc.cast_copy_beat(b, [Vector2i(2, 5)])
	var musical_ok := bool(res.ok) and (res.copied as Array).size() == 4
	for cell: Vector2i in [Vector2i(1, 4), Vector2i(3, 4), Vector2i(1, 6), Vector2i(3, 6)]:
		var cp: Dictionary = b.grid[cell.y][cell.x]
		if cp == null or absf(float(cp.get("music", -1.0)) - 0.35) > 0.0001:
			musical_ok = false
	check(musical_ok, "copies of a musical block keep music 0.35 on every diagonal")
	b.free()

	var b2 = _make_board()
	b2._empty_grid()
	var sc2 = SpellCtrl.new("set")
	b2.grid[5][2] = b2.new_block(3)
	for cell: Vector2i in [Vector2i(1, 4), Vector2i(3, 4), Vector2i(1, 6), Vector2i(3, 6)]:
		b2.grid[cell.y][cell.x] = b2.new_block(0)
	sc2.spells["copy_beat"].charge = 100.0
	var res2: Dictionary = sc2.cast_copy_beat(b2, [Vector2i(2, 5)])
	var plain_ok := bool(res2.ok) and (res2.copied as Array).size() == 4
	for cell: Vector2i in [Vector2i(1, 4), Vector2i(3, 4), Vector2i(1, 6), Vector2i(3, 6)]:
		var cp2: Dictionary = b2.grid[cell.y][cell.x]
		if cp2 == null or absf(float(cp2.get("music", -1.0))) > 0.0001:
			plain_ok = false
	check(plain_ok, "copies of a plain block have music 0")
	b2.free()


func test_copy_beat_level3_diagonals() -> void:
	var bd = _make_board()
	bd._empty_grid()
	var d0: Dictionary = bd.new_block(2)
	var d1: Dictionary = bd.new_block(2)
	var d2: Dictionary = bd.new_block(2)
	bd.grid[9][0] = d0
	bd.grid[8][1] = d1
	bd.grid[7][2] = d2
	var diag_cleared := [0]
	bd.blocks_cleared.connect(func(n, _l, _p, _c, _s): diag_cleared[0] += n)
	check(bd.find_matches().is_empty(), "a diagonal run of 3 is not a normal match")
	bd.step(DT)
	check(diag_cleared[0] == 0 and d0.s != BoardScript.S.CLEAR and d1.s != BoardScript.S.CLEAR
		and d2.s != BoardScript.S.CLEAR, "diagonals never match at any other time")
	bd.free()

	var b = _make_board()
	b._empty_grid()
	var sc = SpellCtrl.new("set")
	sc.upgrade_spell("copy_beat")
	sc.upgrade_spell("copy_beat")
	var p_main: Vector2i = Vector2i(2, 5)
	b.grid[5][2] = b.new_block(4)
	for cell: Vector2i in [Vector2i(1, 4), Vector2i(3, 4), Vector2i(1, 6), Vector2i(3, 6)]:
		b.grid[cell.y][cell.x] = b.new_block(1)
	var n0: Dictionary = b.new_block(0)
	n0.chain = true
	b.grid[10][0] = n0
	b.grid[10][1] = b.new_block(0)
	b.grid[10][2] = b.new_block(0)
	var u0: Dictionary = b.new_block(2)
	var u1: Dictionary = b.new_block(2)
	var u2: Dictionary = b.new_block(2)
	b.grid[7][0] = u0
	b.grid[8][1] = u1
	b.grid[9][2] = u2
	var p_corner: Vector2i = Vector2i(5, 11)
	b.grid[11][5] = b.new_block(3)
	b.grid[10][4] = b.new_block(1)
	var cleared := [0]
	var chain_level := [-1]
	var from_power := [true]
	var total_syms := [0]
	var sym4 := [0]
	var sym0 := [0]
	b.blocks_cleared.connect(func(n, lvl, fp, _c, _s):
		cleared[0] = n
		chain_level[0] = lvl
		from_power[0] = fp
	)
	b.cells_destroyed.connect(func(n, scounts, _r, _src, _tm, _c):
		total_syms[0] = n
		sym4[0] = int(scounts.get(4, 0))
		sym0[0] = int(scounts.get(0, 0))
	)
	sc.spells["copy_beat"].charge = 100.0
	var res: Dictionary = sc.cast_copy_beat(b, [p_main, p_corner])
	check(bool(res.ok) and (res.picked as Array).size() == 2 and (res.copied as Array).size() == 5,
		"Lv.3 picks 2 and copies 5 resting diagonals")
	check(cleared[0] == 8 and total_syms[0] == 8,
		"Lv.3 clears both diagonal runs through the picked block together with the normal line (8 cells)")
	check(chain_level[0] == 2 and b.chain == 2 and not from_power[0],
		"the diagonal real match follows chain rules (normal line chain flag)")
	check(sym4[0] == 5 and sym0[0] == 3,
		"the diagonal clear is tallied like a normal match (5 of symbol 4, 3 of symbol 0)")
	check(int(b.grid[10][4].t) == 3 and b.grid[10][4].s == BoardScript.S.IDLE,
		"the corner pick's copy stays (it is not in a diagonal run of 3)")
	check(u0.s != BoardScript.S.CLEAR and u1.s != BoardScript.S.CLEAR and u2.s != BoardScript.S.CLEAR,
		"an untouched diagonal run is not cleared by Lv.3")
	_run_for(b, 2.0)
	check(b.grid[5][2] == null and b.grid[4][1] == null and b.grid[6][3] == null,
		"the diagonal match's blocks leave the board")
	b.free()


func test_drumming_spell_and_timing() -> void:
	var sc = SpellCtrl.new("set")
	var b = _make_board()
	sc.spells["drumming"].charge = 100.0
	var r1: Dictionary = sc.cast_drumming(b)
	check(bool(r1.ok) and absf(sc.drum_left - 5.0) < 0.01 and absf(sc.drum_total - 5.0) < 0.01 and sc.is_drumming_active(),
		"Lv.1 drumming lasts 5 s and is active")
	check(absf(sc.drumming_mult() - 1.25) < 0.001, "drumming_mult is 1.25 while active")
	check(sc.get_charge("drumming") == 0.0 and b.drumming_active, "drumming cast spends the charge and marks the board active")
	sc.add_charge_from_clear({5: 3}, {}, "", true)
	check(sc.get_charge("drumming") == 0.0, "drumming does not recharge while active (lotus)")
	sc.add_charge_from_clear({0: 3}, {}, "", true)
	check(sc.get_charge("drumming") == 0.0, "drumming does not recharge while active (universal)")
	check(sc.get_charge("rhythm") > 0.0, "other Set spells keep charging while drumming is active")
	sc.tick(0.0, 2.0)
	check(absf(sc.drum_left - 3.0) < 0.01, "drumming counts down with game time")
	sc.tick(0.0, 3.1)
	check(not sc.is_drumming_active() and sc.drum_left == 0.0 and absf(sc.drumming_mult() - 1.0) < 0.001,
		"when drumming ends the multiplier returns to 1.0")
	sc.add_charge_from_clear({5: 3}, {}, "", true)
	check(absf(sc.get_charge("drumming") - 30.0) < 0.01, "once drumming ends, lotus charges it again (+30)")
	sc.upgrade_spell("drumming")
	sc.spells["drumming"].charge = 100.0
	var r2: Dictionary = sc.cast_drumming(null)
	check(bool(r2.ok) and absf(sc.drum_left - 7.0) < 0.01, "Lv.2 drumming lasts 7 s")
	sc.upgrade_spell("drumming")
	sc.spells["drumming"].charge = 100.0
	var r3: Dictionary = sc.cast_drumming(null)
	check(bool(r3.ok) and absf(sc.drum_left - 10.0) < 0.01, "Lv.3 drumming lasts 10 s")
	sc.tick(0.0, 1.5)
	var d: Dictionary = sc.to_dict()
	var sc2 = SpellCtrl.new("set")
	sc2.from_dict(d)
	check(absf(sc2.drum_left - 8.5) < 0.01 and absf(sc2.drum_total - 10.0) < 0.01
		and absf(sc2.drumming_mult() - 1.25) < 0.001, "drumming time left and total survive the run save round-trip")
	var old_d: Dictionary = sc.to_dict()
	old_d.erase("drum_left")
	old_d.erase("drum_total")
	var sc_old = SpellCtrl.new("set")
	sc_old.from_dict(old_d)
	check(sc_old.drum_left == 0.0 and sc_old.drum_total == 0.0 and absf(sc_old.drumming_mult() - 1.0) < 0.001,
		"an old save without drumming fields still loads (inactive)")
	b.free()


func test_drumming_board_stop() -> void:
	var b = _make_board()
	b._empty_grid()
	for c in 3:
		b.grid[11][c] = b.new_block(1)
	b.drumming_active = true
	b.step(DT)
	check(absf(b.rise_pause - 1.0) < 0.001, "drumming adds 1.0 s to a plain 3-match's rise stop")

	var b2 = _make_board()
	b2._empty_grid()
	for c in 3:
		b2.grid[11][c] = b2.new_block(1)
	b2.freeze_mult = 2.0
	b2.drumming_active = true
	b2.step(DT)
	check(absf(b2.rise_pause - 2.0) < 0.001, "the drumming extra stop follows freeze_mult (1.0 x 2)")

	var b3 = _make_board()
	b3._empty_grid()
	for c in 3:
		b3.grid[11][c] = b3.new_block(1)
	b3.no_stop = true
	b3.drumming_active = true
	b3.step(DT)
	check(b3.rise_pause == 0.0 and absf(b3.walk_stop - 1.0) < 0.001,
		"with no_stop the drumming extra goes through the same walk_stop path")

	var b4 = _make_board()
	b4._empty_grid()
	for c in 3:
		b4.grid[11][c] = b4.new_block(1)
	b4.rise_pause = 3.5
	b4.drumming_active = true
	b4.step(DT)
	check(absf(b4.rise_pause - 4.0) < 0.001, "the drumming extra respects the same MAX_STOP cap (stays 4.0)")

	var b5 = _make_board()
	b5._empty_grid()
	for c in 3:
		b5.grid[11][c] = b5.new_block(2)
	b5.grid[11][0].chain = true
	b5.drumming_active = true
	b5.step(DT)
	check(b5.chain == 2 and absf(b5.rise_pause - 2.0) < 0.001,
		"drumming adds its 1 s on top of the normal chain stop (1 + 1 = 2 s)")

	var b6 = _make_board()
	b6._empty_grid()
	for c in 3:
		b6.grid[11][c] = b6.new_block(1)
	b6.step(DT)
	check(b6.rise_pause == 0.0, "without drumming a plain 3-match still opens no rise stop")

	var b7 = _make_board()
	b7._empty_grid()
	for c in 3:
		b7.grid[11][c] = b7.new_block(1)
	b7.drumming_active = true
	b7.step(DT)
	check(absf(b7.rise_pause - 1.0) < 0.001, "first match under drumming gets +1.0 s")
	for c in 3:
		b7.grid[11][c + 3] = b7.new_block(2)
	b7.step(DT)
	check(absf(b7.rise_pause - 2.0) < 0.001, "each further match under drumming adds its own +1.0 s")
	b.free()
	b2.free()
	b3.free()
	b4.free()
	b5.free()
	b6.free()
	b7.free()


func test_drum_block_mark_and_tap() -> void:
	var sc = SpellCtrl.new("set")
	var b1 = _make_board()
	_checker(b1)
	var before1: Dictionary = _types_of(b1)
	sc.spells["drum_block"].charge = 100.0
	var r1: Dictionary = sc.cast_drum_block(b1)
	var m1: Array = r1.marked
	check(bool(r1.ok) and m1.size() == 1 and b1.drum_count() == 1 and sc.get_charge("drum_block") == 0.0,
		"Lv.1 drum_block turns 1 random block into a drum and spends the charge")
	var p1: Vector2i = m1[0]
	var db1: Dictionary = b1.grid[p1.y][p1.x]
	check(int(db1.drum) == 1 and int(db1.drum_lv) == 1 and String(db1.sp) == "" and int(db1.t) == int(before1[p1]),
		"the drum keeps its symbol and is a whole drum of Lv.1")
	sc.upgrade_spell("drum_block")
	var b2 = _make_board()
	_checker(b2)
	var before2: Dictionary = _types_of(b2)
	sc.spells["drum_block"].charge = 100.0
	var r2: Dictionary = sc.cast_drum_block(b2)
	var m2: Array = r2.marked
	check(bool(r2.ok) and m2.size() == 2 and b2.drum_count() == 2, "Lv.2 drum_block turns 2 random blocks into drums")
	var lv2_ok := true
	for p: Vector2i in m2:
		var d2: Dictionary = b2.grid[p.y][p.x]
		if int(d2.drum) != 1 or int(d2.drum_lv) != 2 or int(d2.t) != int(before2[p]):
			lv2_ok = false
	check(lv2_ok, "Lv.2 drums keep their symbols and cast level")
	sc.upgrade_spell("drum_block")
	var b3 = _make_board()
	_checker(b3)
	sc.spells["drum_block"].charge = 100.0
	var r3: Dictionary = sc.cast_drum_block(b3)
	var m3: Array = r3.marked
	var lv3_ok := true
	for p: Vector2i in m3:
		var d3: Dictionary = b3.grid[p.y][p.x]
		if int(d3.drum) != 1 or int(d3.drum_lv) != 3:
			lv3_ok = false
	check(bool(r3.ok) and m3.size() == 3 and b3.drum_count() == 3 and lv3_ok,
		"Lv.3 drum_block turns 3 random blocks into drums of level 3")
	var bc = _make_board()
	bc._empty_grid()
	var eligible: Array = [Vector2i(0, 11), Vector2i(1, 11), Vector2i(2, 11)]
	for p: Vector2i in eligible:
		bc.grid[p.y][p.x] = bc.new_block(p.x)
	var e_sp: Dictionary = bc.new_block(0)
	e_sp.sp = "radiant"
	bc.grid[10][0] = e_sp
	var e_walk: Dictionary = bc.new_block(0)
	e_walk.walk = 1
	bc.grid[10][1] = e_walk
	var e_burn: Dictionary = bc.new_block(0)
	e_burn.burn = true
	bc.grid[10][2] = e_burn
	var e_wrap: Dictionary = bc.new_block(0)
	e_wrap.wrap_to = 1
	bc.grid[10][3] = e_wrap
	var e_bound: Dictionary = bc.new_block(0)
	e_bound.bound = 1.0
	bc.grid[10][4] = e_bound
	var e_drum: Dictionary = bc.new_block(0)
	e_drum.drum = 1
	e_drum.drum_lv = 1
	bc.grid[10][5] = e_drum
	var e_morph: Dictionary = bc.new_block(0)
	e_morph.morph = 0.5
	bc.grid[9][0] = e_morph
	var e_scorch: Dictionary = bc.new_block(0)
	e_scorch.scorch = 1.0
	bc.grid[9][1] = e_scorch
	var e_lit: Dictionary = bc.new_block(0)
	e_lit.lit = true
	bc.grid[9][2] = e_lit
	var e_fall: Dictionary = bc.new_block(0)
	e_fall.s = BoardScript.S.FALL
	e_fall.fy = -5.0
	bc.grid[9][3] = e_fall
	var e_sand: Dictionary = bc.new_block(0)
	e_sand.sp = "sand"
	bc.grid[9][4] = e_sand
	bc.grid[9][5] = null
	var res_c: Array = bc.mark_drum_blocks(3, 2)
	var only_eligible := res_c.size() == 3
	for p: Vector2i in eligible:
		if not res_c.has(p):
			only_eligible = false
	check(only_eligible, "drum_block marks only the 3 plain resting unmarked candidates")
	var bad_untouched := true
	for q: Vector2i in [Vector2i(0, 10), Vector2i(1, 10), Vector2i(2, 10), Vector2i(3, 10), Vector2i(4, 10),
			Vector2i(0, 9), Vector2i(1, 9), Vector2i(2, 9), Vector2i(3, 9), Vector2i(4, 9)]:
		if int(bc.grid[q.y][q.x].get("drum", 0)) != 0:
			bad_untouched = false
	check(bad_untouched and int(e_drum.drum_lv) == 1,
		"special, walking, burned, wrapped, bound, marked and falling blocks are never chosen")

	var bt = _make_board()
	_checker(bt)
	var drum: Dictionary = bt.grid[5][3]
	drum.drum = 1
	drum.drum_lv = 3
	var mummy: Dictionary = bt.grid[4][2]
	mummy.sp = "mummy"
	var scale: Dictionary = bt.grid[4][3]
	scale.sp = "scale"
	var sand: Dictionary = bt.grid[4][4]
	sand.sp = "sand"
	var seal: Dictionary = bt.grid[5][2]
	seal.sp = "seal"
	var metal: Dictionary = bt.grid[5][4]
	metal.sp = "metal"
	var normal: Dictionary = bt.grid[6][2]
	var far: Dictionary = bt.grid[3][1]
	far.sp = "mummy"
	var mummy_out := [-1]
	var sand_out := [-1]
	var seal_out := [-1]
	var metal_out := [-1]
	var cracked := [0]
	bt.mummies_removed.connect(func(cells, reason):
		if reason == "power":
			mummy_out[0] = cells.size()
	)
	bt.sand_crumbled.connect(func(cells, reason):
		if reason == "power":
			sand_out[0] = cells.size()
	)
	bt.seal_broken.connect(func(cells, reason):
		if reason == "power":
			seal_out[0] = cells.size()
	)
	bt.metal_cleared.connect(func(cells, reason):
		if reason == "power":
			metal_out[0] = cells.size()
	)
	bt.scales_cracked.connect(func(count, _chain): cracked[0] += count)
	check(bt.tap_drum(Vector2i(3, 5)), "tapping a whole drum answers")
	check(is_same(bt.grid[5][3], drum) and int(drum.drum) == 2, "the drum stays and becomes torn")
	check(scale.sp == "" and scale.s == BoardScript.S.IDLE, "a negative scale among the 8 neighbours is cracked like by a spell")
	check(mummy.s == BoardScript.S.CLEAR and sand.s == BoardScript.S.CLEAR and seal.s == BoardScript.S.CLEAR
		and metal.s == BoardScript.S.CLEAR, "negative neighbours among the 8 are marked for destruction")
	check(normal.s == BoardScript.S.IDLE and is_same(bt.grid[6][2], normal) and String(far.sp) == "mummy",
		"normal and distant neighbours are untouched")
	check(not bt.tap_drum(Vector2i(3, 5)), "a torn drum does not answer")
	bt._update_clears(1.0)
	check(mummy_out[0] == 1 and sand_out[0] == 1 and seal_out[0] == 1 and metal_out[0] == 1 and cracked[0] >= 1,
		"the destructive removal emits the normal negative-block signals")
	check(is_same(bt.grid[5][3], drum), "the torn drum is still on the board after the neighbours clear")
	check(bt.negative_cells().size() == 1, "only the negative block outside the 8-neighbour ring remains")

	var bc2 = _make_board()
	bc2._empty_grid()
	var corner_drum: Dictionary = bc2.new_block(1)
	corner_drum.drum = 1
	corner_drum.drum_lv = 1
	bc2.grid[11][0] = corner_drum
	var edge_neg: Dictionary = bc2.new_block(2)
	edge_neg.sp = "seal"
	bc2.grid[10][1] = edge_neg
	check(bc2.tap_drum(Vector2i(0, 11)) and int(corner_drum.drum) == 2 and edge_neg.s == BoardScript.S.CLEAR,
		"a corner drum checks only its in-bounds 8 neighbours")
	check(not bc2.tap_drum(Vector2i(-1, -1)) and not bc2.tap_drum(Vector2i(5, 5)),
		"tap_drum refuses out-of-bounds and non-drum cells")
	b1.free()
	b2.free()
	b3.free()
	bc.free()
	bt.free()
	bc2.free()


func test_drums_matched_signal() -> void:
	var b = _make_board()
	b._empty_grid()
	var d1: Dictionary = b.new_block(3)
	d1.drum = 1
	d1.drum_lv = 1
	var d2: Dictionary = b.new_block(3)
	d2.drum = 2
	d2.drum_lv = 2
	var d3: Dictionary = b.new_block(3)
	d3.drum = 1
	d3.drum_lv = 3
	b.grid[11][0] = d1
	b.grid[11][1] = d2
	b.grid[11][2] = d3
	var calls := [0]
	var points := [0]
	var cells_seen: Array = []
	b.drums_matched.connect(func(p: int, cells: Array):
		calls[0] += 1
		points[0] = p
		cells_seen.append_array(cells)
	)
	b.step(DT)
	check(calls[0] == 1 and points[0] == 300 and cells_seen.size() == 3,
		"drums matched give 50/100/150 by cast level (whole or torn)")
	check(d1.s == BoardScript.S.CLEAR and d2.s == BoardScript.S.CLEAR and d3.s == BoardScript.S.CLEAR,
		"a drum matches with its own symbol like a normal block and clears")
	var b2 = _make_board()
	b2._empty_grid()
	for c in 3:
		b2.grid[11][c] = b2.new_block(3)
	var calls2 := [0]
	b2.drums_matched.connect(func(_p, _cells): calls2[0] += 1)
	b2.step(DT)
	check(calls2[0] == 0, "a match without drums does not emit drums_matched")
	b.free()
	b2.free()


func test_save_fields() -> void:
	var b = _make_board()
	_checker(b)
	b.grid[11][0].drum = 2
	b.grid[11][0].drum_lv = 3
	var d1: Dictionary = RunStateScript._block_to_dict(b.grid[11][0])
	var b2 = _make_board()
	var nb1: Dictionary = RunStateScript._block_from_dict(b2, d1)
	check(int(nb1.get("drum", 0)) == 2 and int(nb1.get("drum_lv", 0)) == 3,
		"drum flag and cast level survive the run save block serialization")
	var old_block: Dictionary = {"t": 1, "sp": ""}
	var nb_old: Dictionary = RunStateScript._block_from_dict(b2, old_block)
	check(int(nb_old.get("drum", -1)) == 0 and int(nb_old.get("drum_lv", -1)) == 0,
		"an old save block without drum fields loads with drum 0 and drum_lv 0")
	b.free()
	b2.free()
