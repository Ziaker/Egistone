extends SceneTree
## Unit tests for Sobek's spell kit (creator, 2026-12-26): cards, charge, drawings, casts, timers, pick and save.
## Run through python tools/debug/dbg.py test sobek_kit.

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


func _put(b, cell: Vector2i, t: int):
	var blk = b.new_block(t)
	b.grid[cell.y][cell.x] = blk
	return blk


func _charged(sc, sid: String, lvl: int) -> void:
	sc.spells[sid]["level"] = lvl
	sc.spells[sid]["charge"] = 100.0
	sc.spells[sid]["cooldown"] = 0.0
	sc.aiming_spell = ""
	sc.aim_time_left = 0.0


func _same(a, b) -> bool:
	if a is Dictionary and b is Dictionary:
		var da: Dictionary = a
		var db: Dictionary = b
		if da.size() != db.size():
			return false
		for k in da:
			if not db.has(k) or not _same(da[k], db[k]):
				return false
		return true
	if a is Array and b is Array:
		var aa: Array = a
		var ab: Array = b
		if aa.size() != ab.size():
			return false
		for i in aa.size():
			if not _same(aa[i], ab[i]):
				return false
		return true
	if (a is int or a is float) and (b is int or b is float):
		return absf(float(a) - float(b)) < 0.001
	return a == b


func _run() -> void:
	test_kit_and_symbols()
	test_drawings()
	test_high_tide()
	test_hungry_wave()
	test_scaly_block()
	test_open_jaws()
	test_recharge_and_timers()
	test_save_roundtrip()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func test_kit_and_symbols() -> void:
	var sc = SpellCtrl.new("sobek")
	check(sc.god_id == "sobek", "SpellController accepts Sobek")
	check(sc.order == ["high_tide", "hungry_wave", "scaly_block", "open_jaws"], "Sobek has 4 spells in order")
	check(sc.order == DataScript.SOBEK_SPELL_ORDER, "Sobek order comes from SOBEK_SPELL_ORDER")
	var state_ok := true
	for sid in sc.order:
		if not sc.spells.has(sid):
			state_ok = false
	check(state_ok, "Sobek spell state is created for the 4 spells")
	var defs_ok := true
	for sid in ["high_tide", "hungry_wave", "scaly_block", "open_jaws"]:
		if SpellCtrl._spell_def(sid).is_empty():
			defs_ok = false
	check(defs_ok, "SpellController._spell_def resolves the 4 Sobek cards")
	check(sc.spell_for_symbol(5) == "high_tide", "lotus charges high_tide")
	check(sc.spell_for_symbol(3) == "hungry_wave", "ankh charges hungry_wave")
	check(sc.spell_for_symbol(2) == "scaly_block", "scarab charges scaly_block")
	check(sc.spell_for_symbol(0) == "open_jaws", "sun charges open_jaws")
	check(sc.spell_for_symbol(1) == "" and sc.spell_for_symbol(4) == "", "pyramid and eye are universal for Sobek")
	for sym in [5, 3, 2, 0]:
		sc.reset()
		sc.add_charge_from_clear({sym: 3}, {}, "", true)
		var own: String = sc.spell_for_symbol(sym)
		check(absf(sc.get_charge(own) - 30.0) < 0.01, "symbol %d charges only its Sobek spell (+30)" % sym)
	for sym in [1, 4]:
		sc.reset()
		sc.add_charge_from_clear({sym: 3}, {}, "", true)
		var uni_ok := true
		for sid in sc.order:
			if absf(sc.get_charge(sid) - 12.0) > 0.01:
				uni_ok = false
		check(uni_ok, "symbol %d charges every Sobek spell a little (12 each)" % sym)
	var ht: Dictionary = SpellCtrl._spell_def("high_tide")
	var hw: Dictionary = SpellCtrl._spell_def("hungry_wave")
	var sb: Dictionary = SpellCtrl._spell_def("scaly_block")
	var oj: Dictionary = SpellCtrl._spell_def("open_jaws")
	check(ht.rows == [2, 3, 4] and ht.points == [100, 200, 300], "high_tide data: rows 2/3/4, points 100/200/300")
	check(hw.bites == [2, 3, 4] and absf(float(hw.duration) - 10.0) < 0.001, "hungry_wave data: bites 2/3/4, 10 s")
	check(sb.points == [100, 250, 350] and absf(float(sb.pick_time) - 3.0) < 0.001, "scaly_block data: points 100/250/350, pick 3 s")
	check(oj.duration == [7.0, 11.0, 15.0] and oj.points == [100, 200, 300], "open_jaws data: duration 7/11/15, points 100/200/300")
	var cards_ok := true
	for d in [ht, hw, sb, oj]:
		if not (d is Dictionary) or int(d.max_level) != 3 or bool(d.universal):
			cards_ok = false
	check(cards_ok, "all 4 Sobek cards are max level 3 and not universal")
	check(DataScript.spell_list("sobek") == DataScript.SOBEK_SPELLS and DataScript.spell_order("sobek") == DataScript.SOBEK_SPELL_ORDER, "data selectors return Sobek's list and order")
	check(not ("sobek" in DataScript.ACTIVE_GOD_IDS), "Sobek stays closed to players in ACTIVE_GOD_IDS")
	check(DataScript.GOD_IDS.has("sobek") and root.get_node("Data").god("sobek").accent == Color("3f8f7a"), "Sobek keeps his green signature")
	var ra = SpellCtrl.new()
	check(ra.order == ["line_cut", "sun_beam", "divine_light", "light_burst"], "default SpellCtrl is still Ra")


func test_drawings() -> void:
	var mid := Vector2(360, 540)
	for sid in ["high_tide", "scaly_block", "open_jaws"]:
		var segs: Array = SpellCtrl.stencil_segments(sid)
		check(not segs.is_empty(), "%s drawing has a stencil" % sid)
		var strokes := []
		for seg in segs:
			strokes.append([mid + seg[0], mid + seg[1]])
		check(SpellCtrl.grade_drawing(sid, strokes, mid) == SpellCtrl.GRADE_PERFECT, "%s drawing follows its stencil to PERFECT" % sid)
	check(SpellCtrl.stencil_segments("high_tide").size() == 48, "high_tide has two 24-step waves")
	check(SpellCtrl.stencil_segments("scaly_block").size() == 18, "scaly_block crocodile has 9 + 9 segments")
	check(SpellCtrl.stencil_segments("open_jaws").size() == 2, "open_jaws V has 2 segments")
	check(SpellCtrl.stencil_strokes("high_tide") == 2 and SpellCtrl.stencil_strokes("scaly_block") == 2, "high_tide and scaly_block are two strokes")
	check(SpellCtrl.stencil_strokes("open_jaws") == 1, "open_jaws is one stroke")
	check(SpellCtrl.stencil_strokes("hungry_wave") == 1 and SpellCtrl.stencil_segments("hungry_wave").is_empty(), "hungry_wave has no drawing, one stroke")


func test_high_tide() -> void:
	var empty = _make_board()
	empty._empty_grid()
	var sc = SpellCtrl.new("sobek")
	check(not sc.can_cast_high_tide(empty), "high_tide refuses a board without negative blocks")
	_charged(sc, "high_tide", 1)
	sc.spells["high_tide"]["cooldown"] = 4.0
	sc.aiming_spell = "high_tide"
	sc.aim_time_left = 2.0
	var refused: Dictionary = sc.cast_high_tide(empty)
	check(not bool(refused.get("ok", true)) and int(refused.get("level", 0)) == 1, "refused high_tide returns ok false and the level")
	check(absf(sc.get_charge("high_tide") - 100.0) < 0.01 and absf(sc.get_cooldown("high_tide") - 4.0) < 0.01, "refused high_tide keeps charge and cooldown")
	check(sc.aiming_spell == "high_tide" and absf(sc.aim_time_left - 2.0) < 0.01, "refused high_tide keeps the aim")
	empty.free()
	var rows_want := [2, 3, 4]
	var pts_want := [100, 200, 300]
	for lvl in [1, 2, 3]:
		var bb = _make_board()
		bb._empty_grid()
		for i in 4:
			var nb = _put(bb, Vector2i(i, bb.ROWS - 1 - i), 0)
			nb.sp = "sand"
		var s2 = SpellCtrl.new("sobek")
		_charged(s2, "high_tide", lvl)
		if lvl == 2:
			s2.commit_aim("high_tide")
		check(s2.can_cast_high_tide(bb), "high_tide finds negative blocks at Lv.%d" % lvl)
		var r: Dictionary = s2.cast_high_tide(bb)
		check(bool(r.get("ok", false)), "high_tide casts at Lv.%d" % lvl)
		check(int(r.get("rows", 0)) == rows_want[lvl - 1] and int(r.get("points", 0)) == pts_want[lvl - 1], "high_tide Lv.%d passes rows %d and points %d" % [lvl, rows_want[lvl - 1], pts_want[lvl - 1]])
		check(int(r.get("level", 0)) == lvl and absf(s2.get_charge("high_tide")) < 0.01 and absf(s2.get_cooldown("high_tide")) < 0.01, "high_tide Lv.%d pays with no cooldown" % lvl)
		bb.free()


func test_hungry_wave() -> void:
	var empty = _make_board()
	empty._empty_grid()
	var sc = SpellCtrl.new("sobek")
	_charged(sc, "hungry_wave", 1)
	sc.spells["hungry_wave"]["cooldown"] = 4.0
	sc.aiming_spell = "hungry_wave"
	sc.aim_time_left = 2.0
	var r0: Dictionary = sc.cast_hungry_wave(empty, 0)
	check(not bool(r0.get("ok", true)) and sc.aiming_spell == "hungry_wave" and absf(sc.aim_time_left - 2.0) < 0.01, "hungry_wave refuses an empty column without touching the aim")
	check(absf(sc.get_charge("hungry_wave") - 100.0) < 0.01 and absf(sc.get_cooldown("hungry_wave") - 4.0) < 0.01, "refused hungry_wave keeps charge and cooldown")
	var rneg: Dictionary = sc.cast_hungry_wave(empty, -1)
	var rhigh: Dictionary = sc.cast_hungry_wave(empty, BoardScript.COLS)
	check(not bool(rneg.get("ok", true)) and not bool(rhigh.get("ok", true)), "hungry_wave refuses columns outside the board")
	check(absf(sc.get_charge("hungry_wave") - 100.0) < 0.01 and absf(sc.get_cooldown("hungry_wave") - 4.0) < 0.01, "out-of-board refusals keep charge and cooldown")
	empty.free()
	var bites_want := [2, 3, 4]
	for lvl in [1, 2, 3]:
		var bb = _make_board()
		bb._empty_grid()
		_put(bb, Vector2i(0, bb.ROWS - 1), 0)
		var s2 = SpellCtrl.new("sobek")
		_charged(s2, "hungry_wave", lvl)
		if lvl == 2:
			s2.commit_aim("hungry_wave")
		var r: Dictionary = s2.cast_hungry_wave(bb, 0)
		check(bool(r.get("ok", false)), "hungry_wave casts at Lv.%d" % lvl)
		check(int(r.get("col", -1)) == 0 and int(r.get("bites", 0)) == bites_want[lvl - 1] and absf(float(r.get("duration", 0.0)) - 10.0) < 0.01, "hungry_wave Lv.%d passes col 0, bites %d and 10 s" % [lvl, bites_want[lvl - 1]])
		check(int(r.get("level", 0)) == lvl and absf(s2.wave_left - 10.0) < 0.01 and absf(s2.wave_total - 10.0) < 0.01, "hungry_wave Lv.%d sets wave_left and wave_total to 10 s" % lvl)
		check(s2.is_hungry_wave_active() and bb.sobek.wave_active() and absf(s2.get_charge("hungry_wave")) < 0.01, "hungry_wave is active on spell and board at Lv.%d and paid" % lvl)
		bb.free()


func test_scaly_block() -> void:
	var empty = _make_board()
	empty._empty_grid()
	var sc = SpellCtrl.new("sobek")
	_charged(sc, "scaly_block", 1)
	sc.spells["scaly_block"]["cooldown"] = 4.0
	sc.aiming_spell = "scaly_block"
	sc.aim_time_left = 2.0
	check(not sc.begin_scaly_pick(empty), "begin_scaly_pick refuses a board with no target")
	check(absf(sc.get_charge("scaly_block") - 100.0) < 0.01 and absf(sc.get_cooldown("scaly_block") - 4.0) < 0.01, "refused scaly pick keeps charge and cooldown")
	check(sc.ankh_phase == "" and sc.aiming_spell == "scaly_block" and absf(sc.aim_time_left - 2.0) < 0.01, "refused scaly pick keeps the aim and leaves the phase")
	empty.free()
	var bplain = _make_board()
	bplain._empty_grid()
	var cell0 := Vector2i(0, bplain.ROWS - 1)
	_put(bplain, cell0, 0)
	check(not sc.scaly_place(bplain, cell0), "scaly_place outside the scaly phase refuses")
	check(int(bplain.grid[cell0.y][cell0.x].get("scaly", 0)) == 0 and sc.ankh_phase == "", "refused scaly_place changes no block and no phase")
	bplain.free()
	for lvl in [1, 2, 3]:
		var bb = _make_board()
		bb._empty_grid()
		var cell := Vector2i(0, bb.ROWS - 1)
		_put(bb, cell, 0)
		check(bb.sobek.can_make_scaly(cell), "can_make_scaly sees the plain block at Lv.%d" % lvl)
		var s2 = SpellCtrl.new("sobek")
		_charged(s2, "scaly_block", lvl)
		if lvl == 2:
			s2.commit_aim("scaly_block")
		check(s2.begin_scaly_pick(bb), "begin_scaly_pick starts at Lv.%d" % lvl)
		check(s2.ankh_phase == "scaly" and absf(s2.ankh_choose_left - 3.0) < 0.01, "scaly phase uses the 3 s pick_time at Lv.%d" % lvl)
		check(absf(s2.get_charge("scaly_block")) < 0.01, "scaly pick pays the charge at Lv.%d" % lvl)
		var empty_cell := Vector2i(-1, -1)
		for rr in bb.ROWS:
			for cc in bb.COLS:
				if empty_cell.x < 0 and bb.grid[rr][cc] == null:
					empty_cell = Vector2i(cc, rr)
		var placed_bad: bool = s2.scaly_place(bb, empty_cell)
		check(not placed_bad and s2.ankh_phase == "scaly" and absf(s2.ankh_choose_left - 3.0) < 0.01, "a refused scaly cell changes nothing and the time goes on")
		var placed: bool = s2.scaly_place(bb, cell)
		check(placed and s2.ankh_phase == "" and absf(s2.ankh_choose_left) < 0.01, "scaly place succeeds and clears the phase at Lv.%d" % lvl)
		var blk = bb.grid[cell.y][cell.x]
		check(blk != null and int(blk.get("scaly", 0)) == lvl, "make_scaly got the spell level %d" % lvl)
		bb.free()


func test_open_jaws() -> void:
	var dur_want := [7.0, 11.0, 15.0]
	var pts_want := [100, 200, 300]
	for lvl in [1, 2, 3]:
		var sc = SpellCtrl.new("sobek")
		_charged(sc, "open_jaws", lvl)
		if lvl == 2:
			sc.commit_aim("open_jaws")
		var b = _make_board()
		var r: Dictionary = sc.cast_open_jaws(b)
		check(bool(r.get("ok", false)), "open_jaws casts at Lv.%d" % lvl)
		check(absf(float(r.get("duration", 0.0)) - dur_want[lvl - 1]) < 0.01 and int(r.get("points", 0)) == pts_want[lvl - 1], "open_jaws Lv.%d passes duration %.0f s and points %d" % [lvl, dur_want[lvl - 1], pts_want[lvl - 1]])
		check(int(r.get("level", 0)) == lvl and absf(sc.jaws_left - dur_want[lvl - 1]) < 0.01 and absf(sc.jaws_total - dur_want[lvl - 1]) < 0.01 and sc.jaws_level == lvl, "open_jaws Lv.%d sets jaws_left, jaws_total and jaws_level" % lvl)
		check(sc.is_open_jaws_active() and sc.open_jaws_points() == pts_want[lvl - 1] and absf(sc.get_charge("open_jaws")) < 0.01, "open_jaws Lv.%d is active, pays and reports its points" % lvl)
		b.free()
	var sc3 = SpellCtrl.new("sobek")
	_charged(sc3, "open_jaws", 3)
	var b3 = _make_board()
	sc3.cast_open_jaws(b3)
	sc3.spells["open_jaws"]["level"] = 1
	check(sc3.open_jaws_points() == 300, "open_jaws_points uses the cast's jaws_level, not the current card level")
	b3.free()


func test_recharge_and_timers() -> void:
	var sw = SpellCtrl.new("sobek")
	sw.wave_left = 5.0
	sw.add_charge_from_clear({1: 3}, {}, "", true)
	check(absf(sw.get_charge("hungry_wave")) < 0.01, "hungry_wave does not recharge while the wave lives")
	check(absf(sw.get_charge("high_tide") - 12.0) < 0.01, "other spells still recharge while the wave lives")
	sw.add_charge_from_clear({3: 3}, {}, "", true)
	check(absf(sw.get_charge("hungry_wave")) < 0.01, "hungry_wave does not recharge from its own symbol while active")
	sw.end_hungry_wave()
	check(absf(sw.wave_left) < 0.01, "end_hungry_wave zeroes wave_left")
	sw.add_charge_from_clear({3: 3}, {}, "", true)
	check(absf(sw.get_charge("hungry_wave") - 30.0) < 0.01, "hungry_wave recharges again after the wave ends")
	var sj = SpellCtrl.new("sobek")
	sj.jaws_left = 5.0
	sj.add_charge_from_clear({1: 3}, {}, "", true)
	check(absf(sj.get_charge("open_jaws")) < 0.01, "open_jaws does not recharge while the jaws are open")
	sj.add_charge_from_clear({0: 3}, {}, "", true)
	check(absf(sj.get_charge("open_jaws")) < 0.01, "open_jaws does not recharge from its own symbol while open")
	sj.jaws_left = 0.0
	sj.add_charge_from_clear({0: 3}, {}, "", true)
	check(absf(sj.get_charge("open_jaws") - 30.0) < 0.01, "open_jaws recharges again after the jaws close")
	var sv = SpellCtrl.new("sobek")
	sv.wave_left = 10.0
	sv.wave_total = 10.0
	sv.jaws_left = 20.0
	sv.jaws_total = 20.0
	var ev: String = sv.tick(0.5, 2.0)
	check(ev == "" and absf(sv.wave_left - 8.0) < 0.01 and absf(sv.jaws_left - 18.0) < 0.01, "wave and jaws count down with the game delta")
	sv.tick(3.0, 0.0)
	check(absf(sv.wave_left - 8.0) < 0.01 and absf(sv.jaws_left - 18.0) < 0.01, "real delta does not move wave or jaws")
	sv.ankh_phase = "scaly"
	sv.ankh_choose_left = 3.0
	ev = sv.tick(1.0, 0.0)
	check(ev == "" and sv.ankh_phase == "scaly" and absf(sv.ankh_choose_left - 2.0) < 0.01, "scaly pick counts with the real delta")
	sv.tick(0.0, 5.0)
	check(sv.ankh_phase == "scaly" and absf(sv.ankh_choose_left - 2.0) < 0.01, "game delta does not move the scaly pick")
	ev = sv.tick(2.0, 0.0)
	check(ev == "scaly_expired" and sv.ankh_phase == "" and absf(sv.ankh_choose_left) < 0.01, "scaly pick expires at 0 and clears the phase")
	sv.ankh_phase = "choose"
	sv.ankh_choose_left = 3.0
	ev = sv.tick(1.0, 0.0)
	check(ev == "" and sv.ankh_phase == "choose" and absf(sv.ankh_choose_left - 2.0) < 0.01, "Ankh of Return choose still counts with the real delta")
	sv.wave_left = 5.0
	sv.jaws_left = 6.0
	sv.jaws_level = 3
	sv.ankh_phase = "scaly"
	sv.reset()
	check(absf(sv.wave_left) < 0.01 and absf(sv.wave_total) < 0.01 and absf(sv.jaws_left) < 0.01 and absf(sv.jaws_total) < 0.01 and sv.jaws_level == 1 and sv.ankh_phase == "", "reset clears Sobek timers, jaws level and the scaly phase")
	sv.ankh_phase = "scaly"
	sv.ankh_choose_left = 2.0
	sv.cancel_ankh()
	check(sv.ankh_phase == "" and absf(sv.ankh_choose_left) < 0.01, "cancel_ankh also clears the scaly phase")


func test_save_roundtrip() -> void:
	var b = _make_board()
	b._empty_grid()
	_put(b, Vector2i(0, b.ROWS - 1), 0)
	var sc = SpellCtrl.new("sobek")
	_charged(sc, "hungry_wave", 2)
	sc.cast_hungry_wave(b, 0)
	sc.tick(0.0, 2.5)
	var mid_wave: Dictionary = JSON.parse_string(JSON.stringify(sc.to_dict()))
	var sc2 = SpellCtrl.new("sobek")
	sc2.from_dict(mid_wave)
	check(sc2.god_id == "sobek" and sc2.is_hungry_wave_active() and absf(sc2.wave_left - 7.5) < 0.01 and absf(sc2.wave_total - 10.0) < 0.01, "controller wave survives JSON save/load mid-way")
	check(int(sc2.spells["hungry_wave"]["level"]) == 2 and absf(sc2.get_charge("hungry_wave")) < 0.01, "controller wave save keeps the spell state")
	var sj = SpellCtrl.new("sobek")
	_charged(sj, "open_jaws", 2)
	var bj = _make_board()
	sj.cast_open_jaws(bj)
	sj.tick(0.0, 3.0)
	var mid_jaws: Dictionary = JSON.parse_string(JSON.stringify(sj.to_dict()))
	var sj2 = SpellCtrl.new("sobek")
	sj2.from_dict(mid_jaws)
	check(sj2.is_open_jaws_active() and absf(sj2.jaws_left - 8.0) < 0.01 and absf(sj2.jaws_total - 11.0) < 0.01 and sj2.jaws_level == 2, "controller jaws survive JSON save/load mid-way")
	check(sj2.open_jaws_points() == 200, "restored jaws keep their points level")
	var old: Dictionary = sc.to_dict().duplicate(true)
	for k in ["wave_left", "wave_total", "jaws_left", "jaws_total", "jaws_level"]:
		old.erase(k)
	var old_parsed: Dictionary = JSON.parse_string(JSON.stringify(old))
	var sc3 = SpellCtrl.new("sobek")
	sc3.from_dict(old_parsed)
	check(absf(sc3.wave_left) < 0.01 and absf(sc3.wave_total) < 0.01 and absf(sc3.jaws_left) < 0.01 and absf(sc3.jaws_total) < 0.01 and sc3.jaws_level == 1, "an old save without the Sobek keys loads at rest")
	check(int(sc3.spells["hungry_wave"]["level"]) == 2, "an old save still restores the spell states")
	var bad: Dictionary = {"wave_left": -3.0, "wave_total": 1.0, "jaws_left": 20.0, "jaws_total": 5.0, "jaws_level": 9}
	var sc4 = SpellCtrl.new("sobek")
	sc4.from_dict(bad)
	check(absf(sc4.wave_left) < 0.01 and absf(sc4.wave_total - 1.0) < 0.01 and absf(sc4.jaws_left - 20.0) < 0.01 and absf(sc4.jaws_total - 20.0) < 0.01 and sc4.jaws_level == 3, "from_dict clamps the Sobek values")
	var sc5 = SpellCtrl.new("sobek")
	sc5.from_dict({"ankh_phase": "scaly", "ankh_choose_left": 2.0})
	check(sc5.ankh_phase == "" and absf(sc5.ankh_choose_left) < 0.01, "the scaly pick is transient and never restored")
	var b1 = _make_board()
	b1._empty_grid()
	var b2 = _make_board()
	b2._empty_grid()
	var p1 = _put(b1, Vector2i(1, b1.ROWS - 1), 0)
	var p2 = _put(b2, Vector2i(1, b2.ROWS - 1), 0)
	p2["uid"] = int(p1.get("uid", 0))
	var col_ok_cell := Vector2i(0, b1.ROWS - 1)
	_put(b1, col_ok_cell, 0)
	_put(b2, col_ok_cell, 0)
	var sw = SpellCtrl.new("sobek")
	_charged(sw, "hungry_wave", 1)
	var wr: Dictionary = sw.cast_hungry_wave(b1, 0)
	check(bool(wr.get("ok", false)), "wave cast for the board save")
	var bstate: Dictionary = JSON.parse_string(JSON.stringify(b1.sobek.to_dict()))
	b2.sobek.from_dict(bstate)
	check(b1.sobek.wave_active() and b2.sobek.wave_active(), "board wave state survives JSON round-trip")
	check(_same(b1.sobek.to_dict(), b2.sobek.to_dict()), "board wave dict matches after the round-trip")
	b1.sobek.set_jaws(true, 100)
	var jstate: Dictionary = JSON.parse_string(JSON.stringify(b1.sobek.to_dict()))
	b2.sobek.from_dict(jstate)
	check(_same(b1.sobek.to_dict(), b2.sobek.to_dict()), "board jaws state survives JSON round-trip")
	check(b1.sobek.deepest(0) == b2.sobek.deepest(0), "restored board still knows the deepest block")
	var b3 = _make_board()
	b3._empty_grid()
	b3.sobek.from_dict(JSON.parse_string("{}"))
	check(not b3.sobek.wave_active() and b3.sobek.to_dict() is Dictionary, "an old save without the sobek key loads the board rules at rest")
	check("scaly" in RunStateScript.INT_BLOCK, "scaly is an INT_BLOCK field")
	var blk = _put(b1, Vector2i(2, b1.ROWS - 1), 0)
	blk["scaly"] = 2
	var bd: Dictionary = RunStateScript._block_to_dict(blk)
	var parsed: Dictionary = JSON.parse_string(JSON.stringify(bd))
	check(parsed.has("scaly") and int(parsed["scaly"]) == 2, "RunState._block_to_dict writes scaly")
	var back: Dictionary = RunStateScript._block_from_dict(b1, parsed)
	check(int(back.get("scaly", 0)) == 2, "RunState._block_from_dict restores scaly")
	parsed.erase("scaly")
	var back_old: Dictionary = RunStateScript._block_from_dict(b1, parsed)
	check(int(back_old.get("scaly", 0)) == 0, "an old block without scaly restores it as 0")
	b.free()
	bj.free()
	b1.free()
	b2.free()
	b3.free()
