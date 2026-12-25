extends SceneTree
## Unit tests for Horus's spells (creator, 2026-12-25): pull_strings, free_strings, set_puppet and taut_string.
## Run through python tools/debug/dbg.py test horus_spells.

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


func _checker(b) -> void:
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = b.new_block((r + c) % 2)


func _put(b, cell: Vector2i, t: int):
	var blk = b.new_block(t)
	b.grid[cell.y][cell.x] = blk
	return blk


func _run() -> void:
	test_kit_and_symbols()
	test_pull_strings()
	test_pull_strings_lv3()
	test_free_strings()
	test_set_puppet()
	test_set_puppet_matches()
	test_taut_string()
	test_taut_string_levels()
	test_drawing_and_save()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func test_kit_and_symbols() -> void:
	var sc = SpellCtrl.new("horus")
	check(sc.order == ["pull_strings", "free_strings", "set_puppet", "taut_string"], "Horus has 4 spells in order")
	check(sc.spells.has("pull_strings") and sc.spells.has("free_strings") and sc.spells.has("set_puppet") and sc.spells.has("taut_string"), "Horus spell state is created for the 4 spells")
	check(sc.spell_for_symbol(3) == "pull_strings", "ankh charges pull_strings")
	check(sc.spell_for_symbol(1) == "free_strings", "pyramid charges free_strings")
	check(sc.spell_for_symbol(0) == "set_puppet", "sun charges set_puppet")
	check(sc.spell_for_symbol(4) == "taut_string", "eye charges taut_string")
	check(sc.spell_for_symbol(2) == "" and sc.spell_for_symbol(5) == "", "scarab and lotus are universal for Horus")
	for sym in [3, 1, 0, 4]:
		sc.reset()
		sc.add_charge_from_clear({sym: 3}, {}, "", true)
		var own = sc.spell_for_symbol(sym)
		check(absf(sc.get_charge(own) - 30.0) < 0.01, "symbol %d charges only its spell (+30)" % sym)
	for sym in [2, 5]:
		sc.reset()
		sc.add_charge_from_clear({sym: 3}, {}, "", true)
		var uni_ok := true
		for sid in sc.order:
			if absf(sc.get_charge(sid) - 12.0) > 0.01:
				uni_ok = false
		check(uni_ok, "symbol %d charges every Horus spell a little (12 each)" % sym)
	check(DataScript.spell_list("horus") == DataScript.HORUS_SPELLS and DataScript.spell_order("horus") == DataScript.HORUS_SPELL_ORDER, "data selectors return Horus's list and order")
	check(not ("horus" in DataScript.ACTIVE_GOD_IDS), "Horus stays closed to players in ACTIVE_GOD_IDS")
	check(DataScript.GOD_IDS.has("horus") and root.get_node("Data").god("horus").accent == Color("fce4c6"), "Horus keeps his ivory signature")
	check(SpellCtrl.stencil_strokes("free_strings") == 2 and SpellCtrl.stencil_strokes("set_puppet") == 2, "free_strings and set_puppet drawings are two strokes")
	check(not SpellCtrl.stencil_segments("free_strings").is_empty() and not SpellCtrl.stencil_segments("set_puppet").is_empty(), "Horus drawing spells have stencils")
	var ra = SpellCtrl.new()
	check(ra.order == ["line_cut", "sun_beam", "divine_light", "light_burst"], "default SpellCtrl is still Ra")


func test_pull_strings() -> void:
	var sc = SpellCtrl.new("horus")
	check(sc.pull_strings_swap_count() == 1 and sc.pull_strings_target_count() == 2, "Lv.1 pull_strings makes 1 swap (2 picks)")
	check(not sc.pull_strings_allow_negative() and absf(sc.pull_strings_bonus()) < 0.001, "Lv.1 pull_strings refuses negatives and has no bonus")
	var b = _make_board()
	var a := Vector2i(0, 11)
	var c := Vector2i(5, 11)
	var ba = _put(b, a, 0)
	var bc = _put(b, c, 1)
	var neg_cell := Vector2i(2, 10)
	var neg = _put(b, neg_cell, 2)
	neg.sp = "mummy"
	sc.spells["pull_strings"].charge = 100.0
	var res: Dictionary = sc.cast_pull_strings(b, [a, c])
	check(bool(res.ok) and b.grid[11][0] == bc and b.grid[11][5] == ba, "Lv.1 pulls two blocks from anywhere and swaps them")
	check(sc.get_charge("pull_strings") == 0.0, "the pull spends its charge")
	check(not bool(ba.pulled), "Lv.1 does not mark the bonus")
	sc.spells["pull_strings"].charge = 100.0
	var bad: Dictionary = sc.cast_pull_strings(b, [a, neg_cell])
	check(not bool(bad.ok) and b.grid[10][2] == neg and sc.get_charge("pull_strings") == 100.0, "Lv.1 refuses a negative block and keeps the charge")
	sc.upgrade_spell("pull_strings")
	check(sc.pull_strings_swap_count() == 2 and sc.pull_strings_target_count() == 4 and sc.pull_strings_allow_negative(), "Lv.2 pull_strings makes 2 swaps and allows negatives")
	var b2 = _make_board()
	var p1 := Vector2i(0, 11)
	var p2 := Vector2i(1, 11)
	var p3 := Vector2i(4, 11)
	var p4 := Vector2i(5, 11)
	_put(b2, p1, 0)
	_put(b2, p2, 1)
	_put(b2, p3, 2)
	_put(b2, p4, 3)
	sc.spells["pull_strings"].charge = 100.0
	var res2: Dictionary = sc.cast_pull_strings(b2, [[p1, p2], [p3, p4]])
	check(bool(res2.ok) and (res2.swapped as Array).size() == 2 and int(b2.grid[11][0].t) == 1 and int(b2.grid[11][4].t) == 3, "Lv.2 performs 2 remote swaps in one cast")
	b.free()
	b2.free()


func test_pull_strings_lv3() -> void:
	var sc = SpellCtrl.new("horus")
	sc.upgrade_spell("pull_strings")
	sc.upgrade_spell("pull_strings")
	check(sc.pull_strings_swap_count() == 3 and sc.pull_strings_target_count() == 6 and absf(sc.pull_strings_bonus() - 0.5) < 0.001, "Lv.3 pull_strings makes 3 swaps and has the +50% bonus")
	var b3 = _make_board()
	for i in 6:
		_put(b3, Vector2i(i, 10 + i / 6), i % 6)
	sc.spells["pull_strings"].charge = 100.0
	var cells := [Vector2i(0, 10), Vector2i(1, 10), Vector2i(2, 10), Vector2i(3, 10), Vector2i(4, 10), Vector2i(5, 10)]
	var res3: Dictionary = sc.cast_pull_strings(b3, cells)
	check(bool(res3.ok) and (res3.pairs as Array).size() == 3 and bool(b3.pull_bonus_pending), "Lv.3 accepts 3 pairs and arms the first pulled match bonus")
	var b4 = _make_board()
	var e0 := Vector2i(0, 11)
	var e1 := Vector2i(1, 11)
	var e2 := Vector2i(2, 11)
	_put(b4, e0, 0)
	_put(b4, e1, 1)
	_put(b4, e2, 0)
	_put(b4, Vector2i(5, 5), 0)
	check(b4.pull_swap(e1, Vector2i(5, 5), 3), "Lv.3 pulls a block into a match")
	b4._update_swaps(1.0)
	b4._start_matches()
	check(is_equal_approx(b4.apply_match_bonuses(30.0), 45.0), "the first match closed with a pulled block scores +50% (30 -> 45)")
	b3.free()
	b4.free()


func test_free_strings() -> void:
	var sc = SpellCtrl.new("horus")
	var b = _make_board()
	sc.spells["free_strings"].charge = 100.0
	var r1: Dictionary = sc.cast_free_strings(b)
	check(bool(r1.ok) and absf(sc.free_left - 5.0) < 0.01 and absf(sc.free_total - 5.0) < 0.01 and sc.is_free_strings_active(), "Lv.1 free_strings lasts 5 s and is active")
	check(b.allow_vertical_swap and not b.allow_diagonal_swap, "Lv.1 turns on vertical swaps only")
	check(absf(sc.free_strings_mult() - 1.0) < 0.001, "Lv.1 free_strings has no score bonus")
	check(sc.get_charge("free_strings") == 0.0, "casting free_strings spends the charge")
	sc.add_charge_from_clear({1: 3}, {}, "", true)
	check(sc.get_charge("free_strings") == 0.0, "free_strings does not recharge while active (pyramid)")
	sc.add_charge_from_clear({2: 3}, {}, "", true)
	check(sc.get_charge("free_strings") == 0.0, "free_strings does not recharge while active (universal scarab)")
	check(sc.get_charge("set_puppet") > 0.0, "other Horus spells keep charging while free_strings is active")
	sc.tick(0.0, 2.0)
	check(absf(sc.free_left - 3.0) < 0.01, "free_strings counts down with game time")
	sc.tick(0.0, 3.1)
	check(not sc.is_free_strings_active() and sc.free_left == 0.0, "free_strings ends after its time")
	sc.add_charge_from_clear({1: 3}, {}, "", true)
	check(absf(sc.get_charge("free_strings") - 30.0) < 0.01, "once free_strings ends pyramid charges it again (+30)")
	sc.upgrade_spell("free_strings")
	sc.spells["free_strings"].charge = 100.0
	var r2: Dictionary = sc.cast_free_strings(b)
	check(bool(r2.ok) and absf(sc.free_left - 7.0) < 0.01 and b.allow_vertical_swap and not b.allow_diagonal_swap, "Lv.2 free_strings lasts 7 s with vertical swaps")
	check(absf(sc.free_strings_mult() - 1.25) < 0.001, "Lv.2 free_strings multiplies matches by 1.25")
	sc.upgrade_spell("free_strings")
	sc.spells["free_strings"].charge = 100.0
	var r3: Dictionary = sc.cast_free_strings(b)
	check(bool(r3.ok) and absf(sc.free_left - 10.0) < 0.01 and b.allow_vertical_swap and b.allow_diagonal_swap, "Lv.3 free_strings lasts 10 s and adds diagonal swaps")
	check(absf(sc.free_strings_mult() - 1.25) < 0.001, "Lv.3 free_strings keeps the 1.25 multiplier")
	sc.tick(0.0, 1.5)
	var sc2 = SpellCtrl.new("horus")
	sc2.from_dict(JSON.parse_string(JSON.stringify(sc.to_dict())))
	check(absf(sc2.free_left - 8.5) < 0.01 and absf(sc2.free_total - 10.0) < 0.01 and sc2.free_level == 3 and absf(sc2.free_strings_mult() - 1.25) < 0.001, "free_strings time and level survive the run save round-trip")
	var old_d: Dictionary = sc.to_dict()
	old_d.erase("free_left")
	old_d.erase("free_total")
	old_d.erase("free_level")
	var sc_old = SpellCtrl.new("horus")
	sc_old.from_dict(old_d)
	check(sc_old.free_left == 0.0 and sc_old.free_total == 0.0 and not sc_old.is_free_strings_active() and absf(sc_old.free_strings_mult() - 1.0) < 0.001, "an old save without free_strings fields still loads (inactive)")
	b.free()


func test_set_puppet() -> void:
	var sc = SpellCtrl.new("horus")
	check(sc.set_puppet_count() == 1 and sc.set_puppet_mimics() == 3 and sc.set_puppet_bonus() == 0, "Lv.1 set_puppet makes 1 puppet with 3 mimics and no bonus")
	var b = _make_board()
	_checker(b)
	var before0: int = int(b.grid[11][0].t)
	var r1: Dictionary = sc.cast_set_puppet(b)
	var p1: Array = r1.puppets
	check(bool(r1.ok) and p1.size() == 1 and b.puppet_count() == 1 and b.puppet_mimics_total() == 3 and sc.get_charge("set_puppet") == 0.0, "Lv.1 set_puppet turns 1 block into a puppet with 3 mimics and spends the charge")
	var pb1 = b.grid[(p1[0] as Vector2i).y][(p1[0] as Vector2i).x]
	check(int(pb1.puppet) == 1 and int(pb1.puppet_lv) == 1 and int(pb1.mimics) == 3, "the puppet block carries puppet 1, level 1 and 3 mimics")
	check(int(pb1.t) == before0 and String(pb1.sp) == "", "the puppet keeps its symbol and stays plain")
	sc.upgrade_spell("set_puppet")
	check(sc.set_puppet_count() == 2 and sc.set_puppet_mimics() == 4, "Lv.2 set_puppet makes 2 puppets with 4 mimics each")
	var b2 = _make_board()
	_checker(b2)
	sc.spells["set_puppet"].charge = 100.0
	var r2: Dictionary = sc.cast_set_puppet(b2)
	check((r2.puppets as Array).size() == 2 and b2.puppet_count() == 2 and b2.puppet_mimics_total() == 8, "Lv.2 marks 2 puppets with 4 mimics each")
	sc.upgrade_spell("set_puppet")
	check(sc.set_puppet_count() == 2 and sc.set_puppet_mimics() == 5 and sc.set_puppet_bonus() == 150, "Lv.3 set_puppet keeps 2 puppets, 5 mimics and adds 150 points")
	var b3 = _make_board()
	_checker(b3)
	sc.spells["set_puppet"].charge = 100.0
	var r3: Dictionary = sc.cast_set_puppet(b3)
	check((r3.puppets as Array).size() == 2 and b3.puppet_count() == 2 and b3.puppet_mimics_total() == 10, "Lv.3 marks 2 puppets with 5 mimics each")
	var bc = _make_board()
	bc._empty_grid()
	var cand := Vector2i(5, 11)
	_put(bc, cand, 2)
	for cell_neg in [[0, 11, "mummy"], [1, 11, "scale"], [2, 11, "sand"], [3, 11, "seal"], [4, 11, "metal"]]:
		var nb = _put(bc, Vector2i(int(cell_neg[0]), int(cell_neg[1])), 0)
		nb.sp = String(cell_neg[2])
	var ew = _put(bc, Vector2i(0, 10), 0)
	ew.walk = 1
	var eb = _put(bc, Vector2i(1, 10), 0)
	eb.burn = true
	var marked: Array = bc.mark_puppet_blocks(3, 3, 1)
	check(marked == [cand], "set_puppet marks only plain resting blocks")
	b.free()
	b2.free()
	b3.free()
	bc.free()


func test_set_puppet_matches() -> void:
	var b = _make_board()
	b._empty_grid()
	var puppet = _put(b, Vector2i(3, 5), 4)
	puppet.puppet = 1
	puppet.puppet_lv = 1
	puppet.mimics = 3
	var neg = _put(b, Vector2i(2, 5), 0)
	neg.sp = "mummy"
	var plain = _put(b, Vector2i(4, 5), 2)
	for c in 3:
		_put(b, Vector2i(c, 11), 0)
	b._start_matches()
	check(int(puppet.mimics) == 2, "a match elsewhere uses 1 mimic of a puppet")
	check(neg.s == BoardScript.S.CLEAR and plain.s == BoardScript.S.IDLE, "the mimic breaks 1 orthogonal neighbour, prioritizing negatives")
	check(int(puppet.puppet) == 1 and int(puppet.t) == 4, "the puppet stays on the board and keeps its symbol")
	var b3 = _make_board()
	b3._empty_grid()
	var pp = _put(b3, Vector2i(2, 5), 2)
	pp.puppet = 1
	pp.puppet_lv = 3
	pp.mimics = 5
	_put(b3, Vector2i(0, 5), 2)
	_put(b3, Vector2i(1, 5), 2)
	var above = _put(b3, Vector2i(2, 4), 3)
	var below = _put(b3, Vector2i(2, 6), 3)
	var right = _put(b3, Vector2i(3, 5), 3)
	b3._start_matches()
	check(b3.last_match_puppet_points == 150 and is_equal_approx(b3.apply_match_bonuses(30.0), 180.0), "matching the Lv.3 puppet adds 150 extra points")
	check(above.s == BoardScript.S.CLEAR and below.s == BoardScript.S.CLEAR and right.s == BoardScript.S.CLEAR, "matching the Lv.3 puppet breaks its 4 orthogonal neighbours")
	var d: Dictionary = RunStateScript._block_to_dict(pp)
	var b2 = _make_board()
	var back: Dictionary = RunStateScript._block_from_dict(b2, d)
	check(int(back.puppet) == 1 and int(back.puppet_lv) == 3 and int(back.mimics) == 5, "puppet, puppet_lv and mimics survive the run save block serialization")
	var old_back: Dictionary = RunStateScript._block_from_dict(b2, {"t": 1, "sp": ""})
	check(int(old_back.get("puppet", -1)) == 0 and int(old_back.get("mimics", -1)) == 0, "an old save block without puppet fields loads as plain")
	b.free()
	b3.free()
	b2.free()


func test_taut_string() -> void:
	var sc = SpellCtrl.new("horus")
	check(sc.taut_string_count() == 1 and not sc.taut_string_cascade(), "Lv.1 taut_string ties 1 string and has no cascade")
	var b = _make_board()
	b._empty_grid()
	var a := Vector2i(0, 11)
	var mid1 := Vector2i(1, 11)
	var mid2 := Vector2i(2, 11)
	var mid3 := Vector2i(3, 11)
	var bend := Vector2i(4, 11)
	_put(b, a, 0)
	var m1 = _put(b, mid1, 1)
	var m2 = _put(b, mid2, 2)
	var m3 = _put(b, mid3, 3)
	var be = _put(b, bend, 1)
	var snapped := [0]
	b.string_snapped.connect(func(_ends, _cells): snapped[0] += 1)
	sc.spells["taut_string"].charge = 100.0
	var res: Dictionary = sc.cast_taut_string(b, [a, bend])
	check(bool(res.ok) and b.taut_string_count() == 1 and sc.get_charge("taut_string") == 0.0, "Lv.1 taut_string ties 1 string and spends the charge")
	m1.sp = "mummy"
	m2.sp = "scale"
	_put(b, Vector2i(0, 10), 0)
	_put(b, Vector2i(0, 9), 0)
	b._start_matches()
	check(b.chain == 2, "the snapped line counts as a chain (chain 2)")
	check(m1.s == BoardScript.S.CLEAR and m3.s == BoardScript.S.CLEAR and be.s == BoardScript.S.CLEAR, "matching an end clears every block along the line between the ends")
	check(String(m2.sp) == "" and float(m2.crack_t) > 0.0 and m2.s == BoardScript.S.IDLE, "a stone along the line cracks open instead of vanishing")
	check(b.taut_string_count() == 0 and snapped[0] == 1, "the snapped string is removed and emits string_snapped")
	var bbad = _make_board()
	bbad._empty_grid()
	_put(bbad, Vector2i(0, 11), 0)
	var nblk = _put(bbad, Vector2i(5, 11), 1)
	nblk.sp = "mummy"
	sc.spells["taut_string"].charge = 100.0
	var bad: Dictionary = sc.cast_taut_string(bbad, [Vector2i(0, 11), Vector2i(5, 11)])
	check(not bool(bad.ok) and bbad.taut_string_count() == 0 and sc.get_charge("taut_string") == 100.0, "taut_string refuses a negative endpoint and keeps the charge")
	b.free()
	bbad.free()


func test_taut_string_levels() -> void:
	var sc = SpellCtrl.new("horus")
	sc.upgrade_spell("taut_string")
	check(sc.taut_string_count() == 2 and not sc.taut_string_cascade(), "Lv.2 taut_string ties 2 strings without cascade")
	var b2 = _make_board()
	b2._empty_grid()
	for c in 6:
		_put(b2, Vector2i(c, 11), c % 4 == 0 and 5 or (c + 1) % 4)
	_put(b2, Vector2i(0, 11), 0)
	_put(b2, Vector2i(2, 11), 1)
	_put(b2, Vector2i(3, 11), 2)
	_put(b2, Vector2i(5, 11), 3)
	sc.spells["taut_string"].charge = 100.0
	var r2: Dictionary = sc.cast_taut_string(b2, [[Vector2i(0, 11), Vector2i(2, 11)], [Vector2i(3, 11), Vector2i(5, 11)]])
	check(bool(r2.ok) and b2.taut_string_count() == 2 and sc.get_charge("taut_string") == 0.0, "Lv.2 ties 2 strings in one cast")
	sc.upgrade_spell("taut_string")
	check(sc.taut_string_count() == 2 and sc.taut_string_cascade(), "Lv.3 still ties 2 strings and snaps in cascade")
	var b3 = _make_board()
	b3._empty_grid()
	_put(b3, Vector2i(0, 11), 5)
	_put(b3, Vector2i(1, 11), 0)
	_put(b3, Vector2i(2, 11), 1)
	_put(b3, Vector2i(3, 11), 2)
	_put(b3, Vector2i(1, 8), 4)
	_put(b3, Vector2i(2, 8), 0)
	_put(b3, Vector2i(3, 8), 1)
	_put(b3, Vector2i(4, 8), 2)
	var qmid1 = b3.grid[8][2]
	var qmid2 = b3.grid[8][3]
	_put(b3, Vector2i(0, 10), 5)
	_put(b3, Vector2i(0, 9), 5)
	sc.spells["taut_string"].charge = 100.0
	var r3: Dictionary = sc.cast_taut_string(b3, [[Vector2i(0, 11), Vector2i(3, 11)], [Vector2i(1, 8), Vector2i(4, 8)]])
	check(bool(r3.ok) and b3.taut_string_count() == 2, "Lv.3 ties both strings")
	b3._start_matches()
	check(b3.chain >= 2 and b3.grid[11][1].s == BoardScript.S.CLEAR and b3.grid[11][2].s == BoardScript.S.CLEAR, "snapping one string clears its line")
	check(qmid1.s == BoardScript.S.CLEAR and qmid2.s == BoardScript.S.CLEAR and b3.taut_string_count() == 0, "Lv.3 snapping one string snaps the other in cascade")
	b2.free()
	b3.free()


func test_drawing_and_save() -> void:
	var mid := Vector2(360, 540)
	for sid in ["free_strings", "set_puppet"]:
		var segs: Array = SpellCtrl.stencil_segments(sid)
		var strokes := []
		for seg in segs:
			strokes.append([mid + seg[0], mid + seg[1]])
		check(SpellCtrl.grade_drawing(sid, strokes, mid) == SpellCtrl.GRADE_PERFECT, "%s drawing follows its stencil to PERFECT" % sid)
	var b = _make_board()
	b._empty_grid()
	_put(b, Vector2i(0, 11), 0)
	_put(b, Vector2i(2, 11), 0)
	_put(b, Vector2i(4, 11), 0)
	var sc = SpellCtrl.new("horus")
	sc.spells["taut_string"].charge = 100.0
	sc.cast_taut_string(b, [Vector2i(0, 11), Vector2i(2, 11)])
	var state: Dictionary = b.horus_save_state()
	var b2 = _make_board()
	b2._empty_grid()
	_put(b2, Vector2i(0, 11), 0)
	_put(b2, Vector2i(2, 11), 0)
	_put(b2, Vector2i(4, 11), 0)
	b2.horus_restore_state(JSON.parse_string(JSON.stringify(state)))
	check(b2.taut_string_count() == 1 and b2.taut_strings[0].a == b2.grid[11][0] and b2.taut_strings[0].b == b2.grid[11][2], "taut strings survive the board state round-trip")
	b.free()
	b2.free()


