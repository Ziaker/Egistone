extends SceneTree
## Runtime test of Set's four spells in the real 3D run (creator, 2026-12-24): score multipliers (drumming and
## musical blocks), drums matched score, tap on a drum versus drag, rhythm hit / early / late / missed, save and load.
## Run: godot --headless --path . -s res://tests/test_set_run.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const SpellCtrl = preload("res://scripts/spells/spell_controller.gd")
const RhythmGameScript = preload("res://scripts/modes/rhythm_game.gd")
const RunStateScript = preload("res://scripts/run_state.gd")
const DT := 1.0 / 60.0

var passes := 0
var fails := 0
var game
var save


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
	game = load("res://scripts/game_3d.gd").new("set")
	root.add_child(game)
	save = root.get_node("Save")
	_run.call_deferred()


func _reset_board() -> void:
	game.demo_reset(11, 8)
	game.board.rise_speed = 0.0
	game.board.rise_pause = 0.0
	game.apep_timer = 1e9
	game.mummy_timer = 1e9
	game.score = 0
	game.shown_score = 0.0
	game.spells.next_upgrade_score = 100000000
	game.choosing_upgrade = false
	game.relics.clear()
	game._recompute_relic_mods()
	game.seq_level = 0
	game.seq_timer = 0.0
	game.board.chain = 1
	game.spells.drum_left = 0.0


## Frozen board with a blank grid, for the exact-point checks.
func _isolate() -> void:
	game.board.running = false
	game.board.over = false
	game.board._empty_grid()
	game.board.rise_speed = 0.0
	game.board.rise_pause = 1e9
	game.board.chain = 1
	game.spells.drum_left = 0.0
	game.board.drumming_active = false
	game.rhythm_game = null
	game.score = 0
	game.shown_score = 0.0
	game.seq_level = 0
	game.seq_timer = 0.0


func _match_line(cells: Array, t: int, musics: Array = []) -> void:
	for i in cells.size():
		var p: Vector2i = cells[i]
		var b = game.board.new_block(t)
		if i < musics.size():
			b.music = float(musics[i])
		game.board.grid[p.y][p.x] = b
	game.board.step(DT)


func _run() -> void:
	await _wait(0.6)
	_reset_board()
	await _wait(0.1)
	check(game.god_id == "set", "game_3d accepts the set god id")
	check(game.spells.god_id == "set" and game.spells.order == ["copy_beat", "drumming", "drum_block", "rhythm"],
		"the run builds Set's 4-spell controller")
	check(game.hudb_left_cards.size() == 4, "the left pillar builds 4 Set spell cards")
	check(save != null, "autoloads are read through root.get_node")
	await _powers_page()
	_score_multipliers()
	await _wait(0.1)
	_tap_drum_versus_drag()
	_rhythm_minigame()
	_rhythm_player_side()
	_save_and_load()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


## The Powers page of the pause, as the run now draws it: each Set spell has its emblem glyph, the page names
## and explains the four spells and Set's shared rules, and the pause gives the run back with the board running.
func _powers_page() -> void:
	var data = root.get_node("Data")
	var ach = root.get_node("Achievements")
	var strokes := false
	for i in 4:
		var s: String = game.spells.order[i]
		var gid := int(game.SPELL_GLYPH_IDS.get(s, -1))
		var sym := int(data.spell_def(s).symbol)
		var g: Dictionary = game._hudb_glyph(gid if gid >= 0 else sym)
		if sym == 5:
			# the lotus has no strokes; draw_emblem draws it whole with Ui.draw_symbol
			check(g.is_empty(), "the lotus spell %s has no glyph strokes" % s)
		else:
			check(not g.is_empty(), "emblem glyph for %s has strokes" % s)
			strokes = true
	check(strokes, "Set has a spell whose symbol has strokes and a glyph")
	# nothing holds the run back (intro, count, aiming spell): the pause may toggle and the board runs again after it
	game.paused = false
	game.choosing_upgrade = false
	game.game_over = false
	game.intro_active = false
	game.counting = false
	game.spells.aiming_spell = ""
	game.rhythm_game = null
	game._toggle_pause()
	var p = game.pause_layer
	check(p != null and not game.board.running, "the pause opens in the run of Set")
	if p == null:
		return
	p.finish()
	p.open_page("powers")
	p.finish()
	check(p.page == "powers" and p.page_ui != null, "Powers opens in the run of Set")
	var ui: Control = p.page_ui
	if ui != null:
		var txt := _labels_text(ui)
		var names := true
		var hows := true
		for q in game.spells.order:
			var sid := String(q)
			var nm: String = _plain(String(game.tr(String(data.spell_def(sid).name_key))))
			if not txt.contains(nm):
				names = false
			if not txt.contains(_plain(String(game.tr("SPELL_HOW_" + sid)))):
				hows = false
		check(names, "Powers names each of Set's 4 spells")
		check(hows, "Powers tells how each of Set's 4 spells works")
		var rules: String = _plain(String(game.tr("SPELL_HOW_RULES_SET")) % [int(data.SPELL_SLOWMO_TIME), int(data.SPELL_FAIL_COOLDOWN), String(ach.group_digits(data.SPELL_UPGRADE_SCORE_STEP))])
		check(txt.contains(rules), "Powers shows the shared rules of Set with its three numbers")
		var raw := false
		for c in ui.find_children("*", "Label", true, false):
			if String(c.get("text")).begins_with("SPELL_"):
				raw = true
		check(not raw, "Powers shows no raw SPELL_ key")
	p.back()
	p.finish()
	p.take("resume")
	p.finish()
	check(game.pause_layer == null and game.board.running, "the pause closes and the board runs again")


## Pages tie the last words with characters that are not ordinary spaces and cut hyphens with a word joiner (skin.tie),
## so labels are read here as plain text to compare them.
func _labels_text(ui: Control) -> String:
	var out := ""
	for c in ui.find_children("*", "Label", true, false):
		out += _plain(String(c.get("text"))) + "\n"
	return out


func _plain(s: String) -> String:
	return s.replace("\u00a0", " ").replace("\u2060", "")


func _score_multipliers() -> void:
	var line: Array = [Vector2i(0, 11), Vector2i(1, 11), Vector2i(2, 11)]
	_isolate()
	_match_line(line, 2)
	check(game.score == 30, "a plain 3-match scores 30 with no Set bonus (%d)" % game.score)

	_isolate()
	game.spells.drum_left = 5.0
	_match_line(line, 2)
	check(game.score == int(round(30.0 * 1.25)), "drumming multiplies a match's points by 1.25 (got %d)" % game.score)

	_isolate()
	_match_line(line, 4, [0.35, 0.20, 0.0])
	check(game.score == int(round(30.0 * 1.35)), "musical blocks multiply the match by 1 + the highest bonus, once (got %d)" % game.score)
	check(absf(game.board.last_match_music_mult - 1.35) < 0.001, "the match music multiplier is 1 + the highest, never added up")
	var mb = game.board.grid[11][0]
	check(mb != null and int(mb.t) == 4 and String(mb.sp) == "" and absf(float(mb.music) - 0.35) < 0.001,
		"a musical block keeps its symbol and matches as normal")

	_isolate()
	game.spells.drum_left = 5.0
	_match_line(line, 3, [0.20, 0.50, 0.35])
	check(game.score == int(round(30.0 * 1.25 * 1.50)), "drumming and the highest music bonus multiply together (got %d)" % game.score)

	_isolate()
	game.spells.drum_left = 0.0
	for i in 3:
		var dblk = game.board.new_block(3)
		dblk.drum = 1
		dblk.drum_lv = i + 1
		game.board.grid[11][i] = dblk
	game.board.step(DT)
	check(game.score == 330, "drums matched add their 300 points to the match score (30 + 300, got %d)" % game.score)

	_isolate()
	game.spells.drum_left = 5.0
	for i in 3:
		game.board.grid[11][i] = game.board.new_block(2)
	game.board.destroy_cells([Vector2i(0, 11), Vector2i(1, 11), Vector2i(2, 11)], "test", false)
	check(game.score == int(round(30.0 * 0.25)), "drumming never multiplies a power's points (got %d)" % game.score)


func _tap_drum_versus_drag() -> void:
	_isolate()
	var drum = game.board.new_block(1)
	drum.drum = 1
	drum.drum_lv = 1
	game.board.grid[11][2] = drum
	var neg = game.board.new_block(0)
	neg.sp = "mummy"
	game.board.grid[10][1] = neg
	game.board.running = true
	var pos: Vector2 = game.board.cell_center(Vector2i(2, 11))
	game.board.press(pos)
	game.board.release()
	check(int(drum.drum) == 2 and neg.s == BoardScript.S.CLEAR, "a short tap on a whole drum calls tap_drum")

	_isolate()
	var drum2 = game.board.new_block(2)
	drum2.drum = 1
	drum2.drum_lv = 2
	game.board.grid[11][2] = drum2
	game.board.grid[11][3] = game.board.new_block(4)
	game.board.running = true
	var p2: Vector2 = game.board.cell_center(Vector2i(2, 11))
	game.board.press(p2)
	game.board.drag(p2 + Vector2(BoardScript.CELL, 0.0))
	game.board.release()
	check(int(drum2.drum) == 1, "a longer drag over a drum swaps it instead of tapping it")
	check(game.board.grid[11][3] == drum2 and game.board.grid[11][2] != drum2, "the drum was swapped to the right")
	game.board.running = false


func _rhythm_minigame() -> void:
	var b = BoardScript.new()
	b._empty_grid()
	b.rng.seed = 77
	for r in range(8, 12):
		for c in BoardScript.COLS:
			b.grid[r][c] = b.new_block((r + c) % 2)
	var rg = RhythmGameScript.new()
	var events: Array = []
	rg.lit.connect(func(i, cell): events.append(["lit", i, cell]))
	rg.hit.connect(func(i, cell): events.append(["hit", i, cell]))
	rg.missed.connect(func(i, cell): events.append(["missed", i, cell]))
	var fin := [-1]
	rg.finished.connect(func(h): fin[0] = h)
	rg.setup(b, 3, 0.20, b.rng)
	check(rg.cells.size() == 3 and rg.results == ["", "", ""] and rg.index == 0,
		"rhythm picks 3 plain resting blocks with one result each")
	check(events.size() == 1 and events[0][0] == "lit" and events[0][1] == 0 and rg.is_lit(0),
		"the first block lights up at once")
	var other := Vector2i(-1, -1)
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			var q := Vector2i(c, r)
			if b.grid[r][c] != null and not rg.cells.has(q):
				other = q
	check(other.x >= 0 and not rg.tap(other) and rg.results == ["", "", ""], "tapping any other block does nothing")

	rg.tick(1.06)
	check(rg.is_lit(1) and absf(rg.time_to_moment - (rg.moment_time(0) - 1.06)) < 0.001,
		"the second block lights one step later and time_to_moment follows the moment")
	check(rg.tap(rg.cells[1]) and rg.results[1] == "miss" and rg.results[0] == "",
		"an early tap loses only that block")
	check(events.any(func(e): return e[0] == "missed" and int(e[1]) == 1), "the early tap emits missed(1, cell)")

	check(rg.tap(rg.cells[0]) and rg.results[0] == "hit" and rg.hits == 1, "a tap inside the window is a hit")
	check(events.any(func(e): return e[0] == "hit" and int(e[1]) == 0), "the hit emits hit(0, cell)")
	var c0: Vector2i = rg.cells[0]
	check(absf(float(b.grid[c0.y][c0.x].music) - 0.20) < 0.0001, "the hit block becomes musical with the level's bonus")
	check(rg.index == 2 and not rg.done, "after the hit the next block is current")

	rg.tick(2.3)
	check(rg.results[2] == "miss" and rg.done and fin[0] == 1,
		"a block not tapped at its moment is lost only, and finished(hits) reports the hits")
	check(events.any(func(e): return e[0] == "missed" and int(e[1]) == 2), "the late/missed block emits missed(2, cell)")

	var rg2 = RhythmGameScript.new()
	rg2.setup(b, 3, 0.50, b.rng)
	check(rg2.answer(true) and rg2.results[0] == "hit" and rg2.hits == 1 and rg2.index == 1,
		"the console answer hits the block that is lit")
	check(not rg2.answer(true) and rg2.results[1] == "", "the next block cannot answer before it lights")
	b.free()


func _mouse_at(at: Vector2) -> InputEventMouseButton:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = at
	ev.global_position = at
	return ev


func _plain_board() -> void:
	for r in range(8, 12):
		for c in BoardScript.COLS:
			game.board.grid[r][c] = game.board.new_block((r + c) % 2)


func _rhythm_player_side() -> void:
	_isolate()
	game.paused = false
	game.choosing_upgrade = false
	game.game_over = false
	game.intro_active = false
	game.counting = false
	game.spells.aiming_spell = ""
	game.copy_beat_pick.clear()
	_plain_board()
	game.spells.spells["rhythm"].charge = 100.0
	game.spells.spells["copy_beat"].charge = 100.0
	game.board.running = true
	game._start_rhythm()
	var rg = game.rhythm_game
	check(rg != null and not game.board.running and game.spells.get_charge("rhythm") == 0.0,
		"rhythm starts, spends the charge and stops the board")
	game._input(_mouse_at(game.board.position + game.board.cell_center(rg.cells[1])))
	check(String(rg.results[1]) == "" and rg.hits == 0, "tapping a chosen block that has not lit does nothing")
	game._toggle_pause()
	game._toggle_pause()
	check(not game.paused and not game.board.running and game.rhythm_game != null,
		"pause and resume during rhythm keeps the board stopped")
	game._begin_spell_aim("copy_beat")
	check(game.spells.aiming_spell == "" and game.copy_beat_pick.is_empty(), "another spell cannot start during rhythm")
	rg.tick(RhythmGameScript.RHYTHM_LEAD)
	var lit: Vector2i = rg.cells[0]
	game._input(_mouse_at(game.board.position + game.board.cell_center(lit)))
	check(String(rg.results[0]) == "hit" and rg.hits == 1,
		"a real click on the drawn centre of the lit block on its moment is a hit")
	rg.tick(RhythmGameScript.RHYTHM_STEP * 4.0)
	check(game.rhythm_game == null, "rhythm ends after the last block's moment")

	_isolate()
	for r in BoardScript.ROWS:
		for c in BoardScript.COLS:
			var rock = game.board.new_block((r + c) % 2)
			rock.sp = "rock"
			game.board.grid[r][c] = rock
	game.spells.spells["rhythm"].charge = 100.0
	game.board.running = true
	game.rhythm_game = null
	game._begin_spell_aim("rhythm")
	check(game.rhythm_game == null and game.spells.get_charge("rhythm") == 100.0 and game.board.running,
		"with no free block rhythm is not cast, the charge is kept and the board keeps running")

	check(SpellCtrl.stencil_strokes("drumming") == 2, "drumming drawing takes 2 strokes")

	_isolate()
	var picked = game.board.new_block(4)
	game.board.grid[10][2] = picked
	game.board.grid[9][2] = game.board.new_block(1)
	game.board.grid[8][1] = game.board.new_block(1)
	game.board.grid[8][3] = game.board.new_block(1)
	game.spells.spells["copy_beat"].charge = 100.0
	game.spells.aiming_spell = "copy_beat"
	game.copy_beat_pick.clear()
	game.copy_beat_pick.append(picked)
	game.board.grid[9][2] = picked
	game.board.grid[10][2] = null
	game._cast_copy_beat()
	for i in 30:
		if game.set_fx.copy.strikes.is_empty() or game.set_fx.copy.strikes[0].done:
			break
		game.set_fx._process(DT)
	var c1 = game.board.grid[8][1]
	var c2 = game.board.grid[8][3]
	check(c1 != null and int(c1.t) == 4 and c2 != null and int(c2.t) == 4,
		"a copy_beat pick follows its block to the new cell after a rise")


func _save_and_load() -> void:
	var b = BoardScript.new()
	b._empty_grid()
	var blk = b.new_block(3)
	blk.music = 0.50
	b.grid[11][0] = blk
	var d: Dictionary = RunStateScript._block_to_dict(blk)
	var b2 = BoardScript.new()
	var back: Dictionary = RunStateScript._block_from_dict(b2, d)
	check(absf(float(back.get("music", 0.0)) - 0.50) < 0.0001 and int(back.t) == 3, "music is saved and restored with the block")
	var old_back: Dictionary = RunStateScript._block_from_dict(b2, {"t": 2, "sp": ""})
	check(float(old_back.get("music", -1.0)) == 0.0, "an old save block without music loads with music 0")
	b.free()
	b2.free()

	var sc = SpellCtrl.new("set")
	sc.spells["rhythm"].charge = 100.0
	var cast: Dictionary = sc.cast_rhythm(b)
	check(bool(cast.ok) and sc.get_charge("rhythm") == 0.0 and absf(float(cast.bonus) - 0.20) < 0.0001 and int(cast.marks) == 3,
		"cast_rhythm spends the charge and returns the level's blocks and bonus")
	var sc2 = SpellCtrl.new("set")
	sc2.from_dict(JSON.parse_string(JSON.stringify(sc.to_dict())))
	check(sc2.get_charge("rhythm") == 0.0, "the spent rhythm charge survives the controller save round-trip")

	_isolate()
	var mb = game.board.new_block(1)
	mb.music = 0.35
	game.board.grid[11][0] = mb
	game.spells.spells["rhythm"].charge = 0.0
	game.board.running = true
	var snap: Dictionary = RunStateScript.serialize(game)
	snap = JSON.parse_string(JSON.stringify(snap))
	check(not snap.has("rhythm") and not snap.has("rhythm_game") and not snap.has("rhythm_hits"),
		"the run save never stores the rhythm mini-game")
	check(float(snap.grid[11][0].get("music", 0.0)) == 0.35, "the saved grid keeps the music of hit blocks")
	check(float(snap.spells.spells.rhythm.charge) == 0.0, "the saved run has the rhythm charge spent")

	game.board.grid[11][0].music = 0.0
	game.spells.spells["rhythm"].charge = 100.0
	game.rhythm_game = RhythmGameScript.new()
	game.board.running = false
	RunStateScript.restore(game, snap)
	check(game.rhythm_game == null and game.board.running,
		"a run closed in the middle comes back without the mini-game and running")
	check(game.spells.get_charge("rhythm") == 0.0, "the charge comes back spent")
	check(absf(float(game.board.grid[11][0].get("music", 0.0)) - 0.35) < 0.0001, "the hits come back kept")
