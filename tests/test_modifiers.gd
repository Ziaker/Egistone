extends SceneTree
## The 15 puzzle modifiers of the daily event (GDD §8.2, scripts/modes/modifiers.gd): the rule of each one, which can fall
## together, the same luck for the same seed, save and resume, three at once and in a boss fight.
## Run: godot --headless --path . -s res://tests/test_modifiers.gd -- --fresh [--part 0/3: one third of the tests, to run the
## three at the same time, each with its own user folder]
## [--only _test_hint,_test_search: just these]

const DT := 1.0 / 30.0
## No ready line, and plenty of moves.
const STABLE := ["012340", "123401", "340123", "401234", "123401", "002040"]
const WAVES := ["mummy", "sand", "seal", "metal", "ink", "apep"]

## Heavy ones first, so that the parts of `--part` weigh the same. "name:k" runs one third of its cases.
const TESTS := ["_test_together:0", "_test_together:1", "_test_together:2", "_test_same_luck", "_test_waves", "_test_mummies", "_test_last_move", "_test_boss", "_test_pairs", "_test_metal_clock", "_test_shuffle", "_test_spells", "_test_scramble", "_test_metal_row", "_test_raise", "_test_directions", "_test_cast_row", "_test_speed", "_test_wild", "_test_counting", "_test_resume", "_test_held", "_test_row_time", "_test_light", "_test_row_and_five", "_test_luck_of_all", "_test_luck_of_clocks", "_test_hint", "_test_search", "_test_leftovers", "_test_mummy_materials", "_test_row_revert", "_test_seq_goal_19"]

var part := "0/1"
var only := ""
var Mods
var RunState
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
	var args := OS.get_cmdline_user_args()
	if "--part" in args:
		part = args[args.find("--part") + 1]
	if "--only" in args:
		only = args[args.find("--only") + 1]
	create_timer(500.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	Mods = load("res://scripts/modes/modifiers.gd")
	RunState = load("res://scripts/run_state.gd")
	var parts := part.split("/")
	for i in TESTS.size():
		if TESTS[i] in only.split(",") if only != "" else i % int(parts[1]) == int(parts[0]):
			var t0 := Time.get_ticks_msec()
			var one: PackedStringArray = String(TESTS[i]).split(":")
			await callv(one[0], [int(one[1])] if one.size() > 1 else [])
			print("time %s %.1f s" % [TESTS[i], (Time.get_ticks_msec() - t0) / 1000.0])
	print("RESULT modifiers: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _new_game(ids: Array, god := "ra", resume := {}, stage := ""):
	var g = load("res://scripts/game_3d.gd").new(god, false, resume, stage)
	g.probe_lock = true
	g.event_mods = ids
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	return g


## A live run with these modifiers on a known seed, stepped by hand: no waves, no rise.
func _game(ids: Array, seed_v := 4242, stage := "", god := "ra"):
	var g = _new_game(ids, god, {}, stage)
	g.board_seed = seed_v
	g.board.setup(seed_v)
	g.spells = g.SpellCtrl.new(god)
	g.start_modifiers()
	_calm(g)
	return g


func _calm(g) -> void:
	for k in WAVES:
		g.set(k + "_timer", 1e9)
	g.board.rise_speed = 0.0
	if g.modifiers != null and g.modifiers.has(7):
		g.modifiers._read_waves()


func _cutscene(g) -> void:
	if g.boss_scene == null:
		return
	g.boss_scene.skip()
	var n := 0
	while g.boss_scene != null and n < 600:
		g.boss_scene._process(1.0 / 60.0)
		n += 1


func _go(g, secs: float) -> void:
	for i in int(round(secs / DT)):
		g.board._process(DT)
		g._process(DT)
		_cutscene(g)


## The cards turn over with a tween, which these hand made steps do not move.
func _flip_done(g) -> void:
	if g.modifiers.fx.flipping():
		g.modifiers.fx.flip.custom_step(1.0)


func _fill(b, rows: Array) -> void:
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = null
	for i in rows.size():
		for c in b.COLS:
			var ch: String = rows[i][c]
			if ch != ".":
				b.grid[b.ROWS - rows.size() + i][c] = b.new_block(int(ch))


func _symbols(b) -> Array:
	var out := []
	for r in b.ROWS:
		for c in b.COLS:
			out.append(-1 if b.grid[r][c] == null else int(b.grid[r][c].t))
	return out


func _kinds(b) -> Dictionary:
	var out := {}
	for r in b.ROWS:
		for c in b.COLS:
			if b.grid[r][c] != null:
				var sp := String(b.grid[r][c].sp)
				out[sp] = int(out.get(sp, 0)) + 1
	return out


## A real drag of the pointer, in three motions.
func _drag(b, from: Vector2i, to: Vector2) -> void:
	var at: Vector2 = b.cell_center(from)
	b.press(at)
	b.drag(at.lerp(to, 0.4))
	b.drag(at.lerp(to, 0.8))
	b.drag(to)
	b.release()


## The player makes the match of the first pair it finds.
func _play(g) -> bool:
	var pair: Array = g.board.find_player_move()
	if pair.is_empty():
		return false
	_drag(g.board, pair[0], g.board.cell_center(pair[1]))
	return true


## Puts the luck of a modifier right before a draw that falls under its chance.
func _force(g, id: int) -> void:
	var rng: RandomNumberGenerator = g.modifiers.rngs[id]
	for i in 1000:
		var st := rng.state
		if rng.randf() < Mods.MATCH_CHANCE:
			rng.state = st
			return


func _match_event(g, level := 1, from_move := true) -> void:
	g.board.last_clear_from_move = from_move
	if from_move:
		g.board.move_serial += 1
	g.modifiers._on_cleared(3, level, false, Vector2.ZERO, 0)


# ---------------------------------------------------------------------------------------------------------------

func _test_pairs() -> void:
	for ids in [[1, 5], [13, 14], [8, 9], [6, 19], [5, 12], [3, 4, 12], [3, 4, 15], [3, 12, 15]]:
		check(not Mods.can_join(ids, false), "%s never fall together" % str(ids))
	for ids in [[1], [1, 6], [3, 4], [3, 12], [3, 15], [4, 12, 15], [5, 8, 13], [9, 14], [19], [6, 10]]:
		check(Mods.can_join(ids, false), "%s can fall together" % str(ids))
	check(not Mods.can_join([7], true) and not Mods.can_join([1, 7], true), "7 is never in a boss fight (it has no waves)")
	check(not Mods.can_join([13], true) and not Mods.can_join([14], true), "13 and 14 need something to speed up in a boss fight")
	check(not Mods.can_join([8, 13], true) and not Mods.can_join([8, 14], true), "the walking mummies of 8 are not red: 13 and 14 have nothing to speed up with it")
	check(Mods.can_join([9, 13], true) or Mods.can_join([4, 13], true), "with a source of red mummies 13 can be in a fight")
	check(Mods.IDS.filter(func(id): return Mods.can_join([id], true)).size() >= 6, "a boss day still has modifiers to draw")


func _test_metal_clock() -> void:
	var g = _game([1])
	_fill(g.board, STABLE)
	var before := _symbols(g.board)
	_go(g, 9.2)
	check(g.board.metal_count() == 0 and g.modifiers.jobs.is_empty(), "1: nothing changes before the 10 s")
	_go(g, 0.5)
	check(g.modifiers.jobs.size() == 1 and g.modifiers.fx.heating.size() == 1, "1: one block trembles and heats before it changes")
	_go(g, 0.5)
	check(g.board.metal_count() == 1, "1: at 10 s one block is metal (%d)" % g.board.metal_count())
	check(_symbols(g.board) == before, "1: the metal keeps the symbol of the block")
	g.choosing_upgrade = true
	g.board.running = false
	_go(g, 12.0)
	check(g.board.metal_count() == 1, "1: the clock stops while the player chooses")
	g.choosing_upgrade = false
	g.board.running = true
	_go(g, 9.6)
	var uid := int(g.modifiers.jobs[0].uid) if g.modifiers.jobs.size() == 1 else -1
	for r in g.board.ROWS:
		for c in g.board.COLS:
			if g.board.grid[r][c] != null and int(g.board.grid[r][c].uid) == uid:
				g.board.destroy_cells([Vector2i(c, r)], true)
	_go(g, 0.8)
	check(uid >= 0 and g.board.metal_count() == 1, "1: a block that leaves during the warning is saved")
	g.free()


## Boards with a single move: whatever a modifier turns to metal, linen or anything else, the player keeps one.
func _test_last_move() -> void:
	const ONE := ["341254", "235413", "001023"]   # only the last row: 0 0 1 0
	for rec in [[1, 10.2], [5, 20.6], [4, 1.8], [12, 1.8], [9, 2.0]]:
		var stuck := 0
		var acted := 0
		var g = _game([rec[0]], 300)
		for i in 24:
			_fill(g.board, ONE)
			g.modifiers.jobs = []
			if i == 0 and int(rec[0]) == 1:
				check(g.board.find_player_move().size() == 2, "the test board has a move")
			g.modifiers.metal_clock = 9.0
			g.modifiers.row_clock = 19.0
			var was := _kinds(g.board)
			if int(rec[0]) in [4, 12]:
				g._spell_was_cast()
			elif int(rec[0]) == 9:
				_force(g, 9)
				_match_event(g)
			for k in int(2.6 / DT):          # the board waits: only what the modifier did is looked at
				g.modifiers.update(DT)
			for r in g.board.ROWS:
				for c in g.board.COLS:
					var b = g.board.grid[r][c]
					if b != null and int(b.wrap_to) == 3:
						b.wrap_to = 0
						b.sp = "mummy"
			acted += 1 if _kinds(g.board) != was else 0
			stuck += 1 if g.board.find_player_move().is_empty() else 0
		g.free()
		check(stuck == 0, "%d never takes the last move of the board (%d of 24)" % [rec[0], stuck])
		check(acted >= 12, "%d: and still does its work (%d of 24)" % [rec[0], acted])


func _test_shuffle() -> void:
	var g = _game([2], 77)
	var ready := 0
	var stuck := 0
	var same := 0
	var kept := true
	for round_i in 12:
		_fill(g.board, STABLE)
		g.board.types = 5 if round_i % 2 == 0 else 6
		g.board.grid[9][round_i % 6].sp = "gold"
		g.board.grid[8][2].sp = "mummy"
		g.board.grid[11][5].sp = "sand"
		var before := _symbols(g.board)
		g.modifiers.shuffle_due = true
		g.seq_level = 1
		g.seq_timer = 0.5
		_go(g, 0.3)
		kept = kept and _symbols(g.board) == before
		_go(g, 0.4)
		var after := _symbols(g.board)
		for i in after.size():
			var b = g.board.grid[i / 6][i % 6]
			if b != null and b.sp == "" and after[i] == before[i]:
				same += 1
			if b != null and b.sp != "" and after[i] != before[i]:
				kept = false
		ready += g.board.find_matches().size()
		stuck += 1 if g.board.find_player_move().is_empty() else 0
		_go(g, 1.0)
	check(kept, "2: nothing changes while the window is open, and special and negative blocks never change")
	check(same == 0, "2: every plain block takes another symbol (%d stayed)" % same)
	check(ready == 0, "2: no line is born ready")
	check(stuck == 0, "2: there is always a move left")
	_fill(g.board, ["0.....", "1....2"])
	var few := _symbols(g.board)
	g.modifiers.shuffle_due = true
	_go(g, 0.2)
	check(_symbols(g.board) == few, "2: a board where no move is possible stays as it was")
	_fill(g.board, STABLE)
	_play(g)
	_go(g, 0.6)
	check(g.modifiers.shuffle_due and g.seq_level == 1, "2: a match of the player arms it")
	g.free()


func _test_spells() -> void:
	var g = _game([3], 99)
	var data := root.get_node("Data")
	check(g.spells.order.any(func(id): return g._is_anubis_spell(id)) or g.spells.order != data.spell_order("ra"), "3: the first phase is drawn too")
	var seen := {}
	var clean := true
	var turns := 0
	for p in range(2, 62):
		var ids: Array = g.spells.order.duplicate()
		for i in 4:
			g.spells.spells[ids[i]].charge = 10.0 * (i + 1)
			g.spells.spells[ids[i]].level = 1 + i % 3
		g.phase = p
		_go(g, 0.04)
		_flip_done(g)
		var syms := {}
		for i in 4:
			var id: String = g.spells.order[i]
			seen[id] = true
			syms[int(data.spell_def(id).symbol)] = true
			clean = clean and g.spells.get_charge(id) == 10.0 * (i + 1) and g.spells.get_level(id) == 1 + i % 3
		clean = clean and syms.size() == 4 and g.spells.spells.size() == 4
		turns += 1 if g.spells.order != ids else 0
	check(clean, "3: each slot keeps its charge and level, and no two spells charge with the same symbol")
	check(seen.size() == 12, "3: the spells of Ra, Anubis and Set all come (%d of 12)" % seen.size())
	check(turns == 60, "3: every phase brings other spells (%d of 60)" % turns)
	var drawn := []
	for k in 2:
		var h = _game([3], 99, "", "anubis")
		var line := []
		for p in range(2, 10):
			h.phase = p
			_go(h, 0.04)
			_flip_done(h)
			line.append(h.spells.order.duplicate())
		drawn.append(line)
		if k == 1:
			var saved: Dictionary = JSON.parse_string(JSON.stringify(h.spells.to_dict()))
			var back = h.SpellCtrl.new("anubis")
			back.from_dict(saved)
			check(back.order == h.spells.order and back.spells.keys() == h.spells.spells.keys(), "3: a resumed run has the spells it was closed with")
		h.free()
	check(drawn[0] == drawn[1], "3: the same event draws the same spells")
	var s = _game([3], 99, "", "ra")
	s.modifiers._seat_spells(["copy_beat", "drumming", "drum_block", "rhythm"])
	check(s.set_fx != null and s.set_sounds != null, "3: a run of Ra with modifier 3 has the effects and sounds of Set ready when his spells are seated")
	var h = _game([], 99, "", "ra")
	h.staged = true
	h._breath_us = 0
	h._build_set_fx()
	h._build_set_fx()
	for i in 200:
		if h.set_fx != null:
			break
		await process_frame
	await process_frame
	var kits: Array = h.world.get_children().filter(func(n): return n.get_script() != null and String(n.get_script().resource_path) == "res://scripts/fx/set_fx.gd")
	check(h.set_fx != null and kits.size() == 1, "3: building the effects of Set twice leaves one kit (%d)" % kits.size())
	h.free()
	s.free()
	g.phase = 20
	g.spells.spells[g.spells.order[0]].charge = 100.0
	g._begin_spell_aim(g.spells.order[0])
	var held: Array = g.spells.order.duplicate()
	for i in 10:
		g._process(DT * 0.25)
	check(g.spells.order == held and g.spells.aiming_spell == held[0], "3: the draw waits while a spell is being aimed")
	g._drop_aim()
	_go(g, 0.04)
	check(int(g.modifiers.to_dict().drawn_phase) == -1 and g.spells.order == held, "3: a run closed while the cards turn draws them again when it comes back")
	_flip_done(g)
	check(g.spells.order != held, "3: and comes as soon as the hand is free")
	g.free()


func _test_scramble() -> void:
	var g = _game([4], 5)
	var changed := []
	var kinds := {}
	for i in 16:
		_fill(g.board, STABLE)
		var old := {}
		for r in range(6, 12):
			for c in 6:
				old[int(g.board.grid[r][c].uid)] = [int(g.board.grid[r][c].t), ""]
		g._spell_was_cast()
		_go(g, 0.6)
		if i == 0:
			check(g.modifiers.jobs.size() == 5 and not g.modifiers.fx.heating.is_empty(), "4: five blocks tremble after the spell")
		for k in 20:
			g.modifiers.update(DT)   # the board itself waits: a line that falls ready does not matter here
		var n := 0
		for r in range(6, 12):
			for c in 6:
				var b = g.board.grid[r][c]
				if [int(b.t), String(b.sp)] != old[int(b.uid)]:
					n += 1
					kinds[String(b.sp)] = true
		changed.append(n)
	check(changed.all(func(n): return n == 5), "4: five blocks become others (%s)" % str(changed))
	check(kinds.size() >= 9, "4: of any kind (%s)" % str(kinds.keys()))
	g.free()


func _test_metal_row() -> void:
	var g = _game([5], 8)
	_fill(g.board, STABLE)
	var before := _symbols(g.board)
	_go(g, 19.2)
	check(g.board.metal_count() == 0, "5: nothing before the 20 s")
	_go(g, 1.3)
	var full := 0
	for r in g.board.ROWS:
		var n := 0
		for c in g.board.COLS:
			n += 1 if g.board.grid[r][c] != null and g.board.grid[r][c].sp == "metal" else 0
		full += 1 if n == 6 else 0
	check(full == 1 and g.board.metal_count() == 6, "5: one whole row is metal (%d blocks)" % g.board.metal_count())
	check(_symbols(g.board) == before, "5: with the symbols it had")
	_fill(g.board, ["0..1..", "1201.."])
	_go(g, 20.0)
	check(g.board.metal_count() == 4, "5: only a row with 4 blocks or more counts (%d)" % g.board.metal_count())
	_fill(g.board, ["0..1.."])
	_go(g, 20.0)
	check(g.board.metal_count() == 0, "5: without such a row nothing happens")
	g.free()


func _test_raise() -> void:
	var g = _game([6], 3)
	var n := 0
	for i in 2000:
		g.modifiers.raises = 0
		_match_event(g)
		n += g.modifiers.raises
	check(n > 540 and n < 660, "6: about 30 %% of the matches raise the stack (%d of 2000)" % n)
	g.modifiers.raises = 0
	_fill(g.board, STABLE)
	g.board.rise_pause = 2.0
	_force(g, 6)
	_match_event(g)
	_go(g, 0.5)
	check(g.board.column_height(0) == 7, "6: the stack goes up one row (%d)" % g.board.column_height(0))
	check(g.board.rise_pause > 1.0, "6: the time stop the player earned is not lost")
	var tall := []
	for i in 11:
		tall.append(["012340", "340123"][i % 2])
	_fill(g.board, tall)
	g.modifiers.raises = 1
	_go(g, 2.5)
	check(not g.board.over and g.board.column_height(0) == 11 and g.modifiers.raises == 0, "6: it never pushes the stack to the top")
	g.free()


func _test_waves() -> void:
	var plain = _new_game([])
	var w = _new_game([7])
	check(is_equal_approx(w.sand_timer * 2.0, plain.sand_timer) and is_equal_approx(w.mummy_timer * 2.0, plain.mummy_timer),
		"7: the first waves come in half the time")
	check(is_equal_approx(w.ink_timer, plain.ink_timer), "7: ink is not a negative block, its waves stay")
	plain.free()
	w.board.rise_speed = 0.0
	w.phase = 6
	w.apep_timer = 5.0
	w.seal_timer = 7.0
	w.modifiers._read_waves()
	var fell := {"sand": [], "mummy": [], "apep": [], "seal": []}
	var told := true
	var even := true
	var t := 0.0
	_fill(w.board, STABLE)
	while t < 70.0:
		t += DT
		var last := {}
		for k in fell:
			last[k] = [float(w.get(k + "_timer")), int(w._threat_count[k])]
		if _kinds(w.board) != {"": 36}:      # a wave fell: a clean board for the next one
			_fill(w.board, STABLE)
		w._process(DT)
		var now := _kinds(w.board)
		for k in fell:
			if float(w.get(k + "_timer")) > float(last[k][0]) + 0.5:
				fell[k].append(t)
				var made := int(now.get({"apep": "scale"}.get(k, k), 0))
				told = told and made == int(last[k][1])
				even = even and made >= 2 and made <= 6 and made % 2 == 0
	check(told, "7: the card announced exactly the blocks that fell")
	check(even, "7: twice the blocks, never more than one per column")
	check(fell.sand.size() >= 4 and absf(float(fell.sand[2]) - float(fell.sand[1]) - 16.0) < 0.2,
		"7: sand comes every 16 s instead of 32 (%s)" % str(fell.sand))
	check(fell.apep.size() >= 3 and fell.mummy.size() >= 3 and fell.seal.size() >= 2, "7: the other waves too")
	w.free()


func _test_mummies() -> void:
	var g = _game([8], 31)
	_fill(g.board, STABLE)
	_force(g, 8)
	check(_play(g), "8: the board has a move")
	_go(g, 0.4)
	check(g.board.wrap_count() == 1, "8: the match wraps one random block in linen")
	_go(g, 1.6)
	check(g.board.walk_count() == 1 and g.board.mummy_count() == 0, "8: and it is a walking mummy of Anubis")
	g.free()
	g = _game([9], 31)
	_fill(g.board, STABLE)
	_force(g, 9)
	_play(g)
	_go(g, 0.4)
	check(g.board.wrap_count() == 1 and g.board.mummy_count() == 0, "9: the crimson linen closes for 1.5 s")
	_go(g, 1.6)
	check(g.board.mummy_count() == 1 and g.board.walk_count() == 0, "9: and it is a red mummy")
	var n := 0
	for i in 1000:
		_fill(g.board, STABLE)
		_match_event(g)
		n += g.board.wrap_count()
	check(n > 255 and n < 345, "9: 30 %% of the matches (%d of 1000)" % n)
	g.free()


func _test_directions() -> void:
	var g = _game([], 1)
	check(g.modifiers == null, "a run without modifiers has no modifiers node")
	_fill(g.board, ["012340", "123401"])
	var uid: int = g.board.grid[11][1].uid
	_drag(g.board, Vector2i(1, 11), g.board.cell_center(Vector2i(2, 10)))
	check(int(g.board.grid[11][2].uid) == uid, "without modifier 10 a slanted drag stays in the row")
	g.free()
	g = _game([10], 1)
	for d in [Vector2i(1, -1), Vector2i(-1, -1), Vector2i(1, 1), Vector2i(-1, 1)]:
		_fill(g.board, ["012340", "123401", "340123"])
		var from := Vector2i(2, 10)
		var a: int = g.board.grid[from.y][from.x].uid
		var o: int = g.board.grid[from.y + d.y][from.x + d.x].uid
		_drag(g.board, from, g.board.cell_center(from + d))
		var b = g.board.grid[from.y + d.y][from.x + d.x]
		check(int(b.uid) == a and int(g.board.grid[from.y][from.x].uid) == o, "10: a drag to %s trades the two blocks" % str(d))
		check(b.s == g.board.S.SWAP and b.sx0 == -80.0 * d.x and b.sy0 == -80.0 * d.y, "10: and both slide along the diagonal")
		_go(g, 0.2)
		check(b.s == g.board.S.IDLE and b.sx == 0.0 and b.sy == 0.0 and b.sy0 == 0.0, "10: and rest in their cells")
	_fill(g.board, ["012340", "123401", "340123"])
	var start := _symbols(g.board)
	_drag(g.board, Vector2i(2, 10), g.board.cell_center(Vector2i(2, 9)))
	check(_symbols(g.board) == start, "10: straight up is still not a move")
	uid = g.board.grid[10][2].uid
	_drag(g.board, Vector2i(2, 10), g.board.cell_center(Vector2i(4, 10)) + Vector2(0, 20))
	check(int(g.board.grid[10][4].uid) == uid, "10: a drag along the row with a little slant stays in the row")
	_go(g, 0.2)
	_fill(g.board, ["012340", "123401"])
	g.board.grid[10][3].sp = "metal"
	g.board.grid[10][1].sp = "mummy"
	check(not g.board.can_swap_diagonal(Vector2i(2, 11), Vector2i(1, -1)) and not g.board.can_swap_diagonal(Vector2i(2, 11), Vector2i(-1, -1)),
		"10: metal and mummies do not trade on the diagonal")
	_fill(g.board, ["421302", "414320"])
	check(not g.board.has_productive_swap() and not g._find_hint_pair().is_empty(), "10: the hint finds a match that only the diagonal makes")
	check(Vector2i(0, 10) in g.board.find_matchable_cells(), "10: and Divine Light lights it")
	g.free()
	g = _game([11], 1)
	for dy in [-1, 1]:
		_fill(g.board, ["012340", "123401", "340123"])
		var from := Vector2i(2, 10)
		var a: int = g.board.grid[from.y][from.x].uid
		_drag(g.board, from, g.board.cell_center(from + Vector2i(0, dy)))
		check(int(g.board.grid[from.y + dy][from.x].uid) == a, "11: a drag %s trades the two blocks" % ("up" if dy < 0 else "down"))
		_go(g, 0.2)
	_fill(g.board, ["012340"])
	uid = g.board.grid[11][2].uid
	_drag(g.board, Vector2i(2, 11), g.board.cell_center(Vector2i(2, 10)))
	check(g.board.grid[11][2] != null and g.board.grid[10][2] == null, "11: a block is not lifted into the air")
	_drag(g.board, Vector2i(2, 11), g.board.cell_center(Vector2i(3, 11)))
	check(int(g.board.grid[11][3].uid) == uid, "11: the move along the row is still there")
	g.free()


func _test_cast_row() -> void:
	var g = _game([12], 6)
	var seen := {}
	var whole := true
	for i in 12:
		_fill(g.board, STABLE)
		g.board.grid[8][3].sp = "gold"
		var before := _symbols(g.board)
		g._spell_was_cast()
		_go(g, 1.6)
		var k := _kinds(g.board)
		var to := "metal" if k.has("metal") else "sand"
		seen[to] = true
		var row: Array = range(g.board.ROWS).filter(func(r): return g.board.grid[r][0] != null and g.board.grid[r].all(func(b): return b.sp == to))
		whole = whole and int(k.get(to, 0)) == 6 and row.size() == 1 and int(k.get("gold", 0)) == (0 if row[0] == 8 else 1) and _symbols(g.board) == before
	check(whole, "12: every block of one row takes the same material, special ones too, and keeps its symbol")
	check(seen.size() == 2, "12: sometimes metal, sometimes sand")
	g.free()


func _test_speed() -> void:
	for rec in [[13, 2.0, 2.0], [14, 1.0, 1.0]]:
		var g = _game([rec[0]], 2)
		_fill(g.board, STABLE)
		g.board.grid[8][2].sp = "mummy"
		var b = g.board.grid[8][2]
		check(is_equal_approx(g.board.mummy_cycle(b), rec[1]), "%d: a red mummy acts every %.0f s" % [rec[0], rec[1]])
		b.fire = true
		check(is_equal_approx(g.board.mummy_cycle(b), rec[2]), "%d: a blue one every %.0f s" % [rec[0], rec[2]])
		b.fire = false
		var moved := [0]
		g.board.mummy_moved.connect(func(_a, _b): moved[0] += 1)
		_go(g, 8.9)
		check(moved[0] >= int(8.0 / float(rec[1])) - 1, "%d: %d moves in 9 s" % [rec[0], moved[0]])
		g.free()


func _test_wild() -> void:
	var g = _game([15], 9)
	var n := 0
	for i in 10:
		_fill(g.board, STABLE)
		g._spell_was_cast()
		_go(g, 0.5)
		n += int(_kinds(g.board).get("wild", 0))
	check(n == 10, "15: each cast leaves one wildcard, and it waits for the player (%d of 10)" % n)
	g.free()


func _test_counting() -> void:
	var g = _game([6], 12)
	g.modifiers.rngs[6].seed = 1
	# how many draws were made since the seed: replays the generator
	var draws := func() -> int:
		var probe := RandomNumberGenerator.new()
		probe.seed = 1
		for i in 50:
			if probe.state == g.modifiers.rngs[6].state:
				return i
			probe.randf()
		return -1
	_match_event(g)
	_match_event(g, 2, false)
	_match_event(g, 3, false)
	check(draws.call() == 1, "a match and its chain count once")
	g.modifiers._on_cleared(9, 1, true, Vector2.ZERO, 0)
	check(draws.call() == 1, "a spell is not a match")
	_match_event(g, 1, false)
	check(draws.call() == 1, "a line nobody made is not a match of the player")
	g.board._note_player_move([0])
	_match_event(g, 4, false)
	_match_event(g, 5, false)
	check(draws.call() == 2, "a move that joins a chain already falling counts, once")
	g.board.last_clear_from_move = true   # the line of that same move closes after the chain
	g.modifiers._on_cleared(3, 1, false, Vector2.ZERO, 0)
	check(draws.call() == 2, "and its own line, later, does not count again")
	g.free()


## A little player: one real move whenever the board rests, a spell every 6 s.
func _bot(g, secs: float) -> void:
	var t := 0.0
	var spell_t := 3.0
	var wait := 0.0
	while t < secs:
		t += DT
		wait -= DT
		spell_t -= DT
		g.board._process(DT)
		g._process(DT)
		_cutscene(g)
		if g.board.over or g.game_over:
			return
		if wait <= 0.0 and not g.board._board_settling() and g.board.running:
			wait = 0.7
			if spell_t <= 0.0 and g.spells.aiming_spell == "":
				spell_t = 6.0
				g._spell_was_cast()
			_play(g)


func _picture(g) -> String:
	var out := []
	for r in g.board.ROWS:
		for c in g.board.COLS:
			var b = g.board.grid[r][c]
			out.append("." if b == null else "%d%s%d%d" % [int(b.t), b.sp, int(b.walk), int(b.wrap_to)])
	return " ".join(out)


func _test_same_luck() -> void:
	for ids in [[1, 2, 8], [5, 6, 9], [4, 10, 14], [11, 12, 15]]:
		var pics := []
		for k in 2:
			var g = _game(ids, 555)
			_bot(g, 20.0)
			pics.append(_picture(g))
			g.free()
		check(pics[0] == pics[1], "%s: the same moves on the same seed give the same board" % str(ids))
	var rows := []
	for id in [1, 9]:
		var g = _game([id], 555)
		g.board.rng.seed = 9
		g.modifiers._pick_plain(3, g.modifiers.rngs[id])
		rows.append(g.board._gen_next_row())
		g.free()
	check(rows[0] == rows[1], "the luck of a modifier never changes the rows that rise")


## What a changed block keeps, and what the linen and the burn do to each other.
func _test_held() -> void:
	var g = _game([1], 11)
	_fill(g.board, STABLE)
	var p := Vector2i(2, 9)
	var b = g.board.grid[9][2]
	b.bound = 3.0
	b.lit = true
	g.board._drag_stone = b
	g.modifiers._change(p, b, "any:", 5)
	var nb = g.board.grid[9][2]
	check(is_same(g.board._drag_stone, nb), "a held block that changes is still the stone of the same move")
	check(float(nb.bound) == 3.0 and bool(nb.lit), "it keeps the linen and the sun of the boss")
	nb.lit = true
	g.modifiers._change(p, nb, "sand", int(nb.t))
	check(not bool(g.board.grid[9][2].lit), "a block that is not plain any more is out of the sun")
	var q := Vector2i(3, 8)
	g.board.make_red_mummy(q)
	check(not g.board.can_mummy_target(q) and not g.board.make_walk_mummy(q), "the crimson linen is not a target of the Traveling Mummy")
	g.board.grid[8][1].scorch = 0.6
	check(g.board.make_walk_mummy(Vector2i(1, 8)) and float(g.board.grid[8][1].scorch) == 0.0, "the linen puts out the burn of the boss")
	# two changes that are fine alone and take the last move together
	_fill(g.board, ["341254", "235413", "001023"])
	g.modifiers.jobs = []
	check(g.modifiers._after([]), "one move left")
	g.modifiers._plan(Vector2i(2, 11), "metal", 9.0)
	check(not g.modifiers._after([]), "a warned block counts as already changed")
	g.modifiers.jobs = []
	g.board.grid[11][0].wrap_to = 3
	check(not g.modifiers._after([]) and g.board.grid[11][0].sp == "", "and so does one in crimson linen; the board is left as it was")
	g.free()


## Choosing a row must not hold a frame: the worst board is a full one whose rows all take the last move.
func _test_row_time() -> void:
	var g = _game([5, 12], 12)
	var worst := 0
	for rows in [STABLE + STABLE, ["341254", "235413", "001023"]]:
		_fill(g.board, rows)
		for i in 10:
			var t0 := Time.get_ticks_usec()
			g.modifiers._pick_row(g.modifiers._rng(5), "metal")
			worst = maxi(worst, Time.get_ticks_usec() - t0)
	print("time of a row: %.1f ms at most" % (worst / 1000.0))
	check(worst < 60000, "a row is chosen in under 60 ms on this machine (%.1f)" % (worst / 1000.0))
	g.free()


## 4 with 12: one cast answers both. The row is whole, and the five blocks are others. What is painted while it waits stays.
func _test_row_and_five() -> void:
	var g = _game([4, 12], 77)
	var whole := 0
	for i in 12:
		_fill(g.board, STABLE + STABLE.slice(0, 3))
		g.modifiers.jobs = []
		g._spell_was_cast()
		_go(g, 0.4)
		var row: Array = g.modifiers.jobs.filter(func(j): return j.to in ["metal", "sand"])
		var uids := {}
		for j in g.modifiers.jobs:
			uids[int(j.uid)] = true
		whole += 1 if row.size() == 6 and uids.size() == g.modifiers.jobs.size() and uids.size() == 11 else 0
		if i == 0:
			for r in g.board.ROWS:
				for c in g.board.COLS:
					var b = g.board.grid[r][c]
					if b != null and int(b.uid) == int(row[0].uid):
						b.t = 5
						var uid: int = b.uid
						for k in 40:
							g.modifiers._run_jobs(DT)
						var nb = g.board.grid[r][c]
						check(int(nb.uid) == uid and nb.sp != "" and int(nb.t) == 5, "a warned block painted meanwhile keeps the new symbol")
						break
	check(whole == 12, "4 with 12: every cast changes a whole row and five blocks outside it (%d of 12)" % whole)
	g.free()


## 3: the Divine Light goes on shining at the level of its cast when its card leaves the hand.
func _test_light() -> void:
	var g = _game([], 5)
	g.spells.spells["divine_light"].level = 3
	g.spells.spells["divine_light"].charge = 100.0
	g.spells.cast_divine_light(g.board)
	g.spells.set_order(["mummy_path", "linen_wrap", "duat_flames", "ankh_return"])
	check(g.spells.is_divine_gilded(), "3: the light of a card that left keeps its level")
	var back = g.SpellCtrl.new("ra")
	back.from_dict(JSON.parse_string(JSON.stringify(g.spells.to_dict())))
	check(back.is_divine_gilded() and back.divine_light_level == 3, "3: and after a resume")
	g.spells.reset()
	check(g.spells.divine_light_level == 1, "3: a new run starts without it")
	g.free()


## Two players of the same event: one has no plain block for a while. The luck of the matches and casts after it is the same.
func _test_luck_of_all() -> void:
	var bare := ["000000"]
	for id in [8, 9]:
		var hits := []
		for poor in [0, 12]:
			var g = _game([id], 20261224)
			var line := ""
			for i in 40:
				_fill(g.board, STABLE)
				if i < poor:
					for r in g.board.ROWS:
						for c in g.board.COLS:
							if g.board.grid[r][c] != null:
								g.board.grid[r][c].sp = "sand"
				_match_event(g)
				line += "x" if g.board.grid.any(func(row): return row.any(func(b): return b != null and int(b.wrap_to) != 0)) else "."
			hits.append(line)
			g.free()
		check(hits[0].count("x") > 5 and hits[0].substr(12) == hits[1].substr(12), "%d: the luck of a match does not depend on the board of the matches before" % id)
	var made := []
	for poor in [0, 6]:
		var g = _game([12], 20261224)
		var line := []
		for i in 24:
			_fill(g.board, bare if i < poor else STABLE)
			g.modifiers.jobs = []
			g.modifiers.casts = 1
			g.modifiers.cast_t = 10.0
			g.modifiers._answer_casts(DT)
			line.append(String(g.modifiers.jobs[0].to))
		made.append(line.slice(6))
		g.free()
	check(made[0] == made[1], "12: the material of a cast does not depend on the board of the casts before")


## The same for the clocks (1, 5) and the shuffle (2): boards that refuse some picks, or have nothing to change for a while,
## do not move the luck of the turns after them. 4 and 15: a cast without plain blocks spends its luck like any other.
func _test_luck_of_clocks() -> void:
	for id in [1, 5]:
		var seen := []
		for tight in [false, true]:
			var g = _game([id], 20261224)
			var line := []
			for i in 16:
				_fill(g.board, ["123401", "001023"] if tight and i < 6 else STABLE)
				for wait in (3 if tight and i == 2 else 0):
					var rows: Array = g.board.grid.duplicate(true)
					_fill(g.board, [])
					_due(g, id)
					check(g.modifiers.jobs.is_empty(), "%d: an empty board has nothing to turn" % id)
					g.board.grid = rows
				_due(g, id)
				line.append(_job_cells(g))
			seen.append(line.slice(6))
			check(line.slice(6).all(func(c): return not c.is_empty()), "%d: every turn of the clock picks something" % id)
			g.free()
		check(seen[0] == seen[1] and seen[0].any(func(c): return c != seen[0][0]), "%d: the luck of the clock does not depend on the board of the turns before" % id)
	var after := []
	for tight in [false, true]:
		var g = _game([2], 20261224)
		var line := []
		for i in 8:
			_fill(g.board, ([] if i == 1 else ["001023", "123401"]) if tight and i < 4 else STABLE)
			g.modifiers.shuffle_due = true
			g.modifiers._shuffle_types()
			line.append(g.board.grid.map(func(row): return row.map(func(b): return -1 if b == null else int(b.t))))
		after.append(line.slice(4))
		g.free()
	check(after[0] == after[1] and after[0][0] != after[0][1], "2: the luck of a shuffle does not depend on the board of the shuffles before")
	for id in [4, 15]:
		var made := []
		for poor in [0, 5]:
			var g = _game([id], 20261224)
			var line := []
			for i in 12:
				_fill(g.board, STABLE if i >= poor else [])
				g.modifiers.jobs = []
				g.modifiers.casts = 1
				g.modifiers.cast_t = 10.0
				g.modifiers._answer_casts(DT)
				line.append([_job_cells(g), g.modifiers.jobs.map(func(j): return [j.to, j.sym])])
			made.append(line.slice(5))
			g.free()
		check(made[0] == made[1] and not made[0][0][0].is_empty() and made[0][0] != made[0][1], "%d: the luck of a cast does not depend on the board of the casts before" % id)


## The clock of 1 or 5 reaches the warning now.
func _due(g, id: int) -> void:
	g.modifiers.jobs = []
	if id == 1:
		g.modifiers.metal_clock = g.modifiers.METAL_EVERY - g.modifiers.WARN - DT * 0.5
	else:
		g.modifiers.row_clock = g.modifiers.ROW_EVERY - g.modifiers.WARN - DT * 0.5
	g.modifiers._tick_clocks(DT)


func _job_cells(g) -> Array:
	var out := []
	for job in g.modifiers.jobs:
		for r in g.board.ROWS:
			for c in g.board.COLS:
				if g.board.grid[r][c] != null and int(g.board.grid[r][c].uid) == int(job.uid):
					out.append(Vector2i(c, r))
	return out


## The hint: another pair when the first one is walking, and never a pair that does not close a line any more.
func _test_hint() -> void:
	var g = _game([11], 1)
	_fill(g.board, ["450142", "001223"])
	check(g._find_hint_pair() == [Vector2i(2, 10), Vector2i(2, 11)], "11: the hint finds the match that only the column makes")
	g.board.grid[10][2].walk = 1
	check(g._find_hint_pair() == [Vector2i(5, 10), Vector2i(5, 11)], "11: a walking mummy in it: the hint shows the other match")
	g.free()
	g = _game([], 1)
	g.time = 100.0
	g.last_move = 0.0
	_fill(g.board, ["001023"])
	g._update_hint(DT)
	check(g.hint_cells == [Vector2i(2, 11), Vector2i(3, 11)], "the hint is on after 5.5 s")
	g.board.next_row = [3, 4, 3, 4, 3, 4]
	g.board._shift_up()
	g._update_hint(DT)
	check(g.hint_cells == [Vector2i(2, 10), Vector2i(3, 10)], "a row came in: the hint goes up with its blocks")
	g.board.grid[10][0].t = 5
	for i in 30:
		g._update_hint(DT)
	check(g.hint_cells.is_empty(), "a hinted pair that closes no line any more is not a hint")
	_fill(g.board, ["001023"])
	g.board.grid[11][2].bound = 2.0
	check(g._find_hint_pair().is_empty(), "blocks under the linen of the boss cannot trade places: no hint on them")
	for ids in [[], [15]]:
		var h = _game(ids, 1)
		h.time = 100.0
		h.last_move = 0.0
		_fill(h.board, ["001023"])
		h._update_hint(DT)
		var pair: Array = h.hint_cells.duplicate()
		_fill(h.board, ["555142", "401023"] if ids.is_empty() else ["55.142", "401023"])
		if not ids.is_empty():
			h.board.grid[10][2] = h.board.new_block(3)
			h.board.grid[10][2].sp = "wild"
		for i in 30:
			h._update_hint(DT)
		check(pair.size() == 2 and h.hint_cells != pair and (h.hint_cells.is_empty() or h.board.swap_closes(h.hint_cells[0], h.hint_cells[1], h.board.line_keys())),
			"%s: a line or a wildcard ready somewhere else does not keep a dead hint" % str(ids))
		h.free()
	g.free()


## The search that looks only at the rows and columns of a swap finds what trying every swap on the whole board finds.
func _test_search() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for ids in [[], [10], [11], [10, 11]]:
		var g = _game(ids, 12)
		var b = g.board
		var same := 0
		var tried := 0
		var slow := 0
		var fast := 0
		while tried < 30:
			var rows := range(rng.randi_range(4, 11)).map(func(_r): return "".join(range(6).map(func(_c): return str(rng.randi_range(0, 5)))))
			_fill(b, rows)
			for k in 6:
				var p := Vector2i(rng.randi_range(0, 5), 11 - rng.randi_range(0, rows.size() - 1))
				b.grid[p.y][p.x].sp = ["sand", "metal", "mummy", "scale", "ink", "wild", "seal", "gold"][rng.randi_range(0, 7)]
			if not b.find_matches().is_empty():
				for p in b.find_matches():
					b.grid[p.y][p.x].sp = "scale"
			if not b.find_matches().is_empty():
				continue
			tried += 1
			var t0 := Time.get_ticks_usec()
			var all := _every_swap(b)
			var t1 := Time.get_ticks_usec()
			var got: Array = b.find_matchable_cells()
			slow += t1 - t0
			fast += Time.get_ticks_usec() - t1
			got.sort()
			var pair: Array = b.find_player_move()
			var free := _picture(g)
			same += 1 if got == all[0] and pair.is_empty() == all[1] and (pair.is_empty() or b._swap_would_match(pair[0], pair[1])) and _picture(g) == free else 0
		check(same == tried, "%s: the quick search finds the same blocks (%d of %d)" % [str(ids), same, tried])
		check(fast * 2 < slow, "%s: in less than half of the time (%.1f ms, %.1f)" % [str(ids), fast / 1000.0 / tried, slow / 1000.0 / tried])
		g.free()


## [the cells some swap puts in a line, whether no swap of two blocks closes one]: every swap, reading the whole board.
func _every_swap(b) -> Array:
	var found := {}
	var none := true
	for r in b.ROWS:
		for c in b.COLS:
			for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 1), Vector2i(1, 1)]:
				var p := Vector2i(c, r)
				var q := p + d
				if q.x < 0 or q.x >= b.COLS or q.y >= b.ROWS or (d.x != 0 and d.y != 0 and not b.allow_diagonal_swap) or (d.x == 0 and not b.allow_vertical_swap):
					continue
				var x = b.grid[p.y][p.x]
				var y = b.grid[q.y][q.x]
				if x == null and y == null:
					continue
				if not (b.can_swap(r, c) if d.y == 0 else b._swappable(x) and b._swappable(y) and (x == null or x.sp != "metal") and (y == null or y.sp != "metal")):
					continue
				if x != null and y != null and b._swap_would_match(p, q):
					none = false
				b.grid[p.y][p.x] = y
				b.grid[q.y][q.x] = x
				var hit: Array = b.find_matches().keys()
				b.grid[p.y][p.x] = x
				b.grid[q.y][q.x] = y
				for m: Vector2i in hit:
					var from: Vector2i = q if m == p else (p if m == q else m)
					if b.grid[from.y][from.x] != null:
						found[from] = true
	var cells := found.keys()
	cells.sort()
	return [cells, none]


## What must not stay behind: the cracks of a rock on the metal it became, an aim under a new seal, the dice of the waves of
## an event in the next free run, and a queued call to a screen that is gone.
func _test_leftovers() -> void:
	var g = _game([5], 8)
	_fill(g.board, ["012340", "123401"])
	var rock: Dictionary = g.board.grid[11][1]
	rock.sp = "scale"
	rock.hits = 6
	_go(g, 0.2)
	var mi: GeometryInstance3D = g.pieces[int(rock.uid)].mi
	check(float(mi.get_instance_shader_parameter("wrap_anim")) == -4.0 and float(mi.get_instance_shader_parameter("wrap_white")) > 0.3, "a tapped rock shows its cracks")
	g.modifiers._plan(Vector2i(1, 11), "metal", 0.1, false)
	_go(g, 1.0)
	check(g.board.grid[11][1].sp == "metal" and float(mi.get_instance_shader_parameter("wrap_anim")) == 0.0 and float(mi.get_instance_shader_parameter("wrap_white")) == 0.0, "5: the metal it becomes has none")
	g.free()
	g = _game([4], 3)
	_fill(g.board, STABLE)
	rock = g.board.grid[11][3]
	rock.sp = "scale"
	rock.hits = 6
	_go(g, 0.2)
	mi = g.pieces[int(rock.uid)].mi
	var cracked: bool = float(mi.get_instance_shader_parameter("wrap_anim")) == -4.0 and float(mi.get_instance_shader_parameter("wrap_white")) > 0.3
	g.modifiers._change(Vector2i(3, 11), rock, "any:sand", 1)
	_go(g, 0.42)
	check(cracked and g.modifiers.fx.turns.has(int(rock.uid)) and float(mi.get_instance_shader_parameter("wrap_anim")) == 0.0 and float(mi.get_instance_shader_parameter("wrap_white")) == 0.0, "4: the new face comes up without the cracks of the rock")
	_go(g, 0.4)
	g.spells.aiming_spell = "divine_light"
	g.modifiers._change(Vector2i(2, 9), g.board.grid[9][2], "any:sand", 1)
	check(g.spells.aiming_spell != "", "4: another block does not end the aim")
	g.modifiers._change(Vector2i(2, 8), g.board.grid[8][2], "any:seal", 1)
	check(g.seal_blocking() and g.spells.aiming_spell == "", "4: a seal ends the aim, like the wave of seals")
	g.free()
	var data = root.get_node("Data")
	data.waves_dice(["20261224"])
	g = _new_game([])
	check(String(data.waves_dice()[0]) != "20261224", "a free run has its own dice for the waves")
	var log := Errors.new()
	OS.add_logger(log)
	for i in 300:
		var sheet := Control.new()
		sheet.set_anchors_preset(Control.PRESET_FULL_RECT)
		g.hud.add_child(sheet)
		sheet.free()
	g.free()
	var junk := []
	for i in 6000:
		var z := PackedByteArray()
		z.resize(200 + (i * 8) % 1600)
		z.fill(0xEE)
		junk.append(z)
	await process_frame
	OS.remove_logger(log)
	check(log.count == 0, "a screen, or the game, closed in the frame it opened leaves no call to a freed object (%d errors)" % log.count)


class Errors extends Logger:
	var count := 0

	func _log_error(_function: String, _file: String, _line: int, _code: String, _rationale: String, _notify: bool, _type: int, _traces: Array[ScriptBacktrace]) -> void:
		count += 1


func _test_resume() -> void:
	var g = _game([1, 2, 12], 808)
	_go(g, 7.0)
	var t: float = g.modifiers.metal_clock
	while g.modifiers.jobs.is_empty():
		_go(g, DT)
	g.modifiers.on_cast()
	g.modifiers.shuffle_due = true
	var saved: Dictionary = JSON.parse_string(JSON.stringify(RunState.serialize(g)))
	var h = _new_game([], "ra", saved)
	_calm(h)
	check(h.event_mods == [1, 2, 12] and h.modifiers != null and h.modifiers.ids == [1, 2, 12], "resume: the same modifiers are on")
	check(is_equal_approx(h.modifiers.metal_clock, g.modifiers.metal_clock) and h.modifiers.metal_clock > t, "resume: the clock goes on")
	check(h.modifiers.jobs.size() == g.modifiers.jobs.size() and h.modifiers.casts == 1 and h.modifiers.shuffle_due,
		"resume: what was about to happen still happens")
	check(h.modifiers.rngs[2].state == g.modifiers.rngs[2].state, "resume: the luck goes on from where it was")
	var metal: int = h.board.metal_count()
	_go(h, 1.0)
	check(h.board.metal_count() > metal, "resume: the warned block becomes metal")
	g.free()
	h.free()
	var s = _new_game([7, 11])
	s.sand_timer = 7.5
	s.sand_next_count = 4
	s.modifiers._read_waves()
	saved = JSON.parse_string(JSON.stringify(RunState.serialize(s)))
	s.free()
	var u = _new_game([], "ra", saved)
	check(is_equal_approx(u.sand_timer, 7.5) and u.sand_next_count == 4, "resume: a wave on its way is not doubled again")
	check(u.board.allow_vertical_swap and not u.board.allow_diagonal_swap, "resume: the extra moves are still there")
	u.free()


func _test_together(third: int) -> void:
	# every modifier, three at a time, with the real waves, rise and phases of the run
	var sets := [[1, 2, 3], [4, 5, 6], [7, 8, 10], [9, 11, 14], [12, 13, 15], [1, 10, 11], [2, 5, 9], [3, 7, 15], [2, 4, 12]]
	for ids in sets.slice(third * 3, third * 3 + 3):
		var g = _game(ids, 1000 + int(ids[0]))
		g.phase = 9
		g._apply_rise()
		g.board.rise_speed *= 0.35
		for k in WAVES:
			g.set(k + "_timer", 4.0)
		_bot(g, 40.0)
		check(g.board.over or g.board.move_serial >= 6, "%s together: the run goes on (%d swaps, phase %d)" % [str(ids), g.board.move_serial, g.phase])
		g.free()


func _test_boss() -> void:
	var journey = load("res://scripts/journey.gd")
	var was: bool = journey.boss_trials
	journey.boss_trials = true
	for ids in [[1, 9, 13], [2, 10, 12], [4, 6, 11]]:
		var g = _game(ids, 71, "ra_trial")
		check(g.boss != null, "%s in a boss fight" % str(ids))
		_bot(g, 30.0)
		check(g.board.move_serial >= 4, "%s: the fight goes on with them (%d swaps, %d points)" % [str(ids), g.board.move_serial, g.score])
		g.free()
	journey.boss_trials = was


## Modifiers 1, 4, 5 and 12: red and walking mummies can turn into sand or metal and keep the right state.
func _test_mummy_materials() -> void:
	var g = _game([4], 4242)
	_fill(g.board, STABLE)
	var red_cell := Vector2i(2, 9)
	g.board.make_red_mummy(red_cell)
	g.board._finish_wrap(red_cell, g.board.grid[9][2])
	check(g.board.grid[9][2].sp == "mummy", "mummy material: red mummy set up")
	g.modifiers._change(red_cell, g.board.grid[9][2], "any:metal", int(g.board.grid[9][2].t))
	var metal_red = g.board.grid[9][2]
	check(metal_red.sp == "metal" and String(metal_red.mummy_cause) == "" and int(metal_red.hits) == 0
		and metal_red.mummy_target == Vector2i(-1, -1) and not bool(metal_red.throw_armed),
		"mummy material: red mummy becomes a common metal block without mummy fields")
	_fill(g.board, STABLE)
	g.board.make_red_mummy(red_cell)
	g.board._finish_wrap(red_cell, g.board.grid[9][2])
	g.modifiers._change(red_cell, g.board.grid[9][2], "any:sand", int(g.board.grid[9][2].t))
	check(g.board.grid[9][2].sp == "sand" and int(g.board.grid[9][2].walk) == 0
		and String(g.board.grid[9][2].mummy_cause) == "",
		"mummy material: red mummy becomes a common sand block without mummy fields")
	_fill(g.board, STABLE)
	var walk_cell := Vector2i(3, 9)
	var wb = g.board.grid[9][3]
	wb.bound = 2.5
	var wuid: int = int(wb.uid)
	check(g.board.make_walk_mummy(walk_cell), "mummy material: walking mummy set up")
	g.board._finish_wrap(walk_cell, wb)
	var walk_t0: float = float(g.board.grid[9][3].walk_t)
	g.modifiers._change(walk_cell, g.board.grid[9][3], "sand", int(wb.t))
	var sand_walk = g.board.grid[9][3]
	check(sand_walk.sp == "sand" and int(sand_walk.walk) == 1 and is_equal_approx(float(sand_walk.walk_t), walk_t0)
		and int(sand_walk.sand_moves) == 0 and is_equal_approx(float(sand_walk.bound), 2.5) and int(sand_walk.uid) == wuid,
		"mummy material: walking mummy becomes a sand walking mummy keeping walk, walk_t, bound and uid")
	g.modifiers._change(walk_cell, sand_walk, "metal", int(sand_walk.t))
	var metal_walk = g.board.grid[9][3]
	check(metal_walk.sp == "metal" and int(metal_walk.walk) == 1 and not bool(metal_walk.metal_spent)
		and is_equal_approx(float(metal_walk.bound), 2.5) and int(metal_walk.uid) == wuid,
		"mummy material: walking mummy becomes a metal walking mummy keeping walk, bound and uid")
	_fill(g.board, STABLE)
	g.board.make_red_mummy(red_cell)
	g.board._finish_wrap(red_cell, g.board.grid[9][2])
	check(g.board.make_walk_mummy(walk_cell), "mummy material: second walking mummy set up")
	g.board._finish_wrap(walk_cell, g.board.grid[9][3])
	var metal_pool: Array = g.modifiers._plain_cells("metal")
	check(metal_pool.has(red_cell) and metal_pool.has(walk_cell),
		"mummy material: modifier 1 pool accepts red and walking mummies for metal")
	var plain_pool: Array = g.modifiers._plain_cells()
	check(not plain_pool.has(red_cell) and not plain_pool.has(walk_cell),
		"mummy material: modifier 2/15 plain pool still excludes mummies")
	check(g.modifiers._still_cells().has(walk_cell),
		"mummy material: modifier 4 pool accepts walking mummies")
	g.free()
	var g1 = _game([1], 7)
	_fill(g1.board, [])
	var rm = g1.board.new_block(3)
	rm.sp = "mummy"
	g1.board.grid[11][0] = rm
	g1.modifiers.jobs = []
	_due(g1, 1)
	check(g1.modifiers.jobs.size() == 1 and String(g1.modifiers.jobs[0].to) == "metal"
		and not bool(g1.modifiers.jobs[0].only_plain),
		"mummy material: modifier 1 plans a red mummy for metal outside plain-only")
	for k in 40:
		g1.modifiers._run_jobs(DT)
	check(g1.board.grid[11][0] != null and g1.board.grid[11][0].sp == "metal"
		and String(g1.board.grid[11][0].mummy_cause) == "",
		"mummy material: modifier 1 turns the red mummy into metal")
	g1.free()


func _row_metal_now(g) -> void:
	g.modifiers.jobs = []
	g.modifiers.row_clock = Mods.ROW_EVERY - Mods.WARN - DT * 0.5
	g.modifiers._tick_clocks(DT)


## Modifier 5: the metal row returns to normal after 15 s, wherever the block is, and a destroyed block never returns.
func _test_row_revert() -> void:
	var g = _game([5], 8)
	_fill(g.board, ["012340"])
	var before := _symbols(g.board)
	_row_metal_now(g)
	_go(g, 1.0)
	check(g.board.metal_count() == 6 and g.modifiers.row_reverts.size() == 6,
		"5 revert: the whole row turns to metal with its six snapshots (%d, %d)" % [g.board.metal_count(), g.modifiers.row_reverts.size()])
	var all_old_plain := true
	for uid in g.modifiers.row_reverts:
		all_old_plain = all_old_plain and String(g.modifiers.row_reverts[uid].old.sp) == ""
	check(all_old_plain, "5 revert: snapshots keep the pre-metal state, not metal")
	_go(g, 13.5)
	check(g.board.metal_count() == 6, "5 revert: still metal before the 15 s")
	_go(g, 2.0)
	check(g.board.metal_count() == 0 and _symbols(g.board) == before and g.modifiers.row_reverts.is_empty(),
		"5 revert: after 15 s the row returns to what it was")
	g.free()

	# movement: the block falls/lands elsewhere and is restored at its new cell only when settled
	g = _game([5], 8)
	_fill(g.board, ["012340"])
	_row_metal_now(g)
	_go(g, 1.0)
	var from := Vector2i(-1, -1)
	var uid := -1
	var old_t := -1
	for c in 6:
		var bb = g.board.grid[11][c]
		if bb != null and bb.sp == "metal":
			from = Vector2i(c, 11)
			uid = int(bb.uid)
			old_t = int(g.modifiers.row_reverts[uid].old.t)
			break
	var blk = g.board.grid[11][from.x]
	g.board.grid[11][from.x] = null
	g.board.grid[0][0] = blk
	g.modifiers.row_reverts[uid].t_left = 0.01
	blk.s = g.board.S.FALL
	blk.fy = -g.board.CELL
	g.modifiers.update(DT)
	check(g.board.grid[0][0] == blk and blk.sp == "metal" and g.modifiers.row_reverts.has(uid),
		"5 revert: a block still falling waits to return")
	blk.s = g.board.S.IDLE
	blk.fy = 0.0
	g.modifiers.update(DT)
	check(g.board.grid[0][0] == blk and blk.sp == "" and int(blk.t) == old_t and not g.modifiers.row_reverts.has(uid),
		"5 revert: a block moved to another cell returns there once idle")
	g.free()

	# destroyed block does not come back
	g = _game([5], 8)
	_fill(g.board, ["012340"])
	_row_metal_now(g)
	_go(g, 1.0)
	var gone_uid := -1
	var gone_cell := Vector2i(-1, -1)
	for c in 6:
		if g.board.grid[11][c] != null and g.board.grid[11][c].sp == "metal":
			gone_uid = int(g.board.grid[11][c].uid)
			gone_cell = Vector2i(c, 11)
			break
	g.board.destroy_cells([gone_cell], true)
	_go(g, Board.CLEAR_TIME + 0.5)
	check(not g.modifiers.row_reverts.has(gone_uid) or g.board.grid[gone_cell.y][gone_cell.x] == null,
		"5 revert: the destroyed block is already absent/cleared")
	_go(g, 15.0)
	var still_alive := false
	for r in g.board.ROWS:
		for c in g.board.COLS:
			if g.board.grid[r][c] != null and int(g.board.grid[r][c].uid) == gone_uid:
				still_alive = true
	check(not still_alive and not g.modifiers.row_reverts.has(gone_uid) and g.board.metal_count() == 0,
		"5 revert: a destroyed block never returns and the others revert")
	g.free()

	# snapshot is not overwritten if modifier 5 hits a block already in the reversal list
	g = _game([5], 8)
	_fill(g.board, ["012340"])
	_row_metal_now(g)
	_go(g, 1.0)
	var su := -1
	var sc := Vector2i(-1, -1)
	for c in 6:
		if g.board.grid[11][c] != null and g.board.grid[11][c].sp == "metal":
			su = int(g.board.grid[11][c].uid)
			sc = Vector2i(c, 11)
			break
	var old_before: Dictionary = g.modifiers.row_reverts[su].old.duplicate(true)
	g.modifiers.row_reverts[su].t_left = 2.0
	g.modifiers._change(sc, g.board.grid[11][sc.x], "metal", int(g.board.grid[11][sc.x].t), true)
	check(g.modifiers.row_reverts[su].old.sp == old_before.sp and int(g.modifiers.row_reverts[su].old.t) == int(old_before.t),
		"5 revert: hitting a block already waiting to return keeps the original snapshot")
	check(is_equal_approx(float(g.modifiers.row_reverts[su].t_left), Mods.ROW_METAL_DURATION),
		"5 revert: the second hit only renews the 15 s clock")
	g.free()

	# persistence through JSON: snapshots and clock survive a save/resume, and the row still reverts
	g = _game([5], 8)
	_fill(g.board, ["012340"])
	_row_metal_now(g)
	_go(g, 1.0)
	var save_uid := -1
	for c in 6:
		if g.board.grid[11][c] != null and g.board.grid[11][c].sp == "metal":
			save_uid = int(g.board.grid[11][c].uid)
			break
	var left_before: float = float(g.modifiers.row_reverts[save_uid].t_left)
	var old_sp: String = String(g.modifiers.row_reverts[save_uid].old.sp)
	var old_sym: int = int(g.modifiers.row_reverts[save_uid].old.t)
	var saved: Dictionary = JSON.parse_string(JSON.stringify(RunState.serialize(g)))
	var h = _new_game([], "ra", saved)
	_calm(h)
	check(h.modifiers != null and h.modifiers.has(5) and h.modifiers.row_reverts.has(save_uid),
		"5 revert: resume restores the reversal list")
	check(String(h.modifiers.row_reverts[save_uid].old.sp) == old_sp
		and int(h.modifiers.row_reverts[save_uid].old.t) == old_sym
		and is_equal_approx(float(h.modifiers.row_reverts[save_uid].t_left), left_before),
		"5 revert: resume restores the snapshot and its remaining time")
	_go(h, 15.0)
	check(h.board.metal_count() == 0 and h.modifiers.row_reverts.is_empty(),
		"5 revert: the resumed block still returns after its 15 s")
	g.free()
	h.free()


## Modifier 19: frozen stack, phase sequence goal and clock, defeat at zero, phase change and persistence.
func _test_seq_goal_19() -> void:
	check(19 in Mods.IDS and Mods.IDS.size() == 16, "19: IDS has 16 modifiers including 19")
	var g = _game([19], 4040)
	check(g.modifiers.seq_goal_active(), "19: seq goal is active")
	check(g.board.freeze_rise and g.board.rise_pause < 1.0,
		"19: the stack is frozen by its own flag, not a giant rise_pause")
	g.board.rise_pause = 0.0
	g.board.walk_stop = 0.0
	g.board.walk_window = 0.0
	check(not g.board.walk_active(), "19: walk_active is off at rest")
	g.board.walk_window = 0.5
	check(g.board.walk_active(), "19: walk_active still answers the walk window while the stack is frozen")
	g.board.walk_window = 0.0
	var expect := {1: [2, 20.0], 2: [3, 19.0], 5: [6, 16.0], 9: [10, 12.0], 10: [10, 11.0], 16: [10, 5.0], 20: [10, 5.0]}
	var ok_formula := true
	for ph in expect:
		g.phase = ph
		ok_formula = ok_formula and g.modifiers.seq_goal_target() == expect[ph][0] \
			and is_equal_approx(g.modifiers.seq_goal_total(), expect[ph][1])
	check(ok_formula, "19: X = min(10, 1 + phase) and T = max(5, 21 - phase) from phase 1 to 20")
	g.phase = 1
	_fill(g.board, STABLE)
	g.modifiers.seq_goal_phase = 1
	g.modifiers.seq_goal_t = 20.0
	g.seq_level = 0
	g.board.rise_speed = 100.0
	var h0: int = g.board.column_height(0)
	_go(g, 3.0)
	check(g.board.rise_offset == 0.0 and g.board.column_height(0) == h0 and g.board.freeze_rise,
		"19: the stack does not rise while the modifier is on")
	g.modifiers.seq_goal_phase = 1
	g.modifiers.seq_goal_t = 0.01
	g.seq_level = 2
	g.seq_timer = 5.0
	_go(g, DT)
	check(is_equal_approx(g.modifiers.seq_goal_left(), 20.0) and not g.game_over,
		"19: reaching the target sequence resets the timer before it can kill")
	g.seq_level = 0
	g.phase = 5
	g.modifiers.update(DT)
	check(g.modifiers.seq_goal_phase == 5 and g.modifiers.seq_goal_target() == 6
		and is_equal_approx(g.modifiers.seq_goal_left(), 16.0),
		"19: a phase change recalculates X/T and resets the clock")
	g.modifiers.seq_goal_t = 0.01
	g.seq_level = 0
	g.daily = true
	_go(g, DT)
	check(g.game_over and g.modifiers.seq_goal_left() <= 0.0,
		"19: the clock reaching zero triggers the real defeat flow")
	g.free()

	var g2 = _game([19], 5050)
	g2.phase = 4
	g2.modifiers.update(DT)
	g2.modifiers.update(0.5)
	var left: float = g2.modifiers.seq_goal_left()
	check(g2.modifiers.seq_goal_phase == 4 and g2.modifiers.seq_goal_target() == 5 and is_equal_approx(left, 16.5),
		"19: the clock counts down after a phase reset")
	var saved: Dictionary = JSON.parse_string(JSON.stringify(RunState.serialize(g2)))
	var back = _new_game([], "ra", saved)
	_calm(back)
	check(back.modifiers != null and back.modifiers.seq_goal_active() and back.board.freeze_rise,
		"19: resume keeps the goal active and the stack frozen")
	check(back.phase == 4 and back.modifiers.seq_goal_phase == 4 and back.modifiers.seq_goal_target() == 5
		and is_equal_approx(back.modifiers.seq_goal_left(), left),
		"19: resume restores the phase, target and timer")
	g2.free()
	back.free()
