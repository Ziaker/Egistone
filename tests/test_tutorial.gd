extends SceneTree
## Tests for the interactive first lesson (scripts/modes/tutorial.gd):
## each step advances by its own action only, skip and replay route properly,
## nothing is written to stats, gold, records, achievements, or run saves,
## and an existing suspended run remains untouched.
## Run: godot --headless --path . -s res://tests/test_tutorial.gd -- --fresh

var LessonScript
const DT := 1.0 / 30.0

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
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _reset_save() -> void:
	var save = root.get_node("Save")
	var settings = root.get_node("Settings")
	save.path = "user://test_tutorial_save.json"
	save.run_path = "user://test_tutorial_run.json"
	save.lesson = null
	save._reset_fields()
	settings.path = "user://test_tutorial_settings.cfg"
	settings.values = settings.DEFAULTS.duplicate(true)
	for p in [save.path, save.run_path, save.stage_run_path(), settings.path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))


func _lesson_game(god := "ra", replay := false):
	var g = load("res://scripts/game_3d.gd").new(god)
	g.probe_lock = true
	var tut = LessonScript.new()
	tut.replay = replay
	g.tutorial = tut
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	tut.set_process(false)
	if g.intro_active:
		g.skip_intro()
	g.board.running = true
	return [g, tut]


func _tick(tut, count: int) -> void:
	for i in count:
		tut._process(DT)


func _settle_to_next(tut) -> void:
	tut._rest = 0.0
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = tut.game.board.grid[r][c]
			if b != null:
				b.s = Board.S.IDLE
				b.fy = 0.0
				b.sy = 0.0
				b.sx = 0.0
	tut.game.board.push_active = false
	tut._process(DT)


func _run() -> void:
	await process_frame
	LessonScript = load("res://scripts/modes/tutorial.gd")
	_reset_save()
	await _test_steps_advance_correctly()
	_test_skip_and_replay()
	_test_nothing_saved_and_resume_untouched()
	_test_anubis_spell_and_texts()
	for god in ["ra", "anubis"]:
		_test_every_swap(god)
	_test_sequence_waits()
	_test_profile_untouched_by_play()
	await _test_set_opens_ra_lesson()
	for i in 5:                        # what the freed games left for the next frame
		await process_frame
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_steps_advance_correctly() -> void:
	var save = root.get_node("Save")
	var pair: Array = _lesson_game("ra", false)
	var g = pair[0]
	var tut = pair[1]
	var ways: Array = []
	tut.left.connect(func(w: String): ways.append(w))
	check(save.lesson == tut, "Save.lesson is bound while lesson is in tree")
	check(g.finalized, "tutorial run starts finalized so it never pays or saves")
	check(not tut.can_raise(), "pillar cannot raise before RAISE step")

	# Enter MATCH
	tut._process(DT)
	check(tut.step == tut.MATCH and tut.playing, "starts at MATCH step")
	check(tut.lit_pair().size() == 2, "MATCH lights a pair of stones")
	tut._on_cleared(3, 1, true, Vector2.ZERO, 0)
	check(tut.playing, "power clear does not advance MATCH")
	tut._on_cleared(3, 1, false, Vector2.ZERO, 0)
	check(not tut.playing, "normal match finishes MATCH step")

	# Enter CHAIN
	_settle_to_next(tut)
	check(tut.step == tut.CHAIN and tut.playing, "advances to CHAIN step")
	tut._on_cleared(3, 1, false, Vector2.ZERO, 0)
	check(tut.playing, "chain level 1 does not advance CHAIN")
	tut._on_cleared(3, 2, false, Vector2.ZERO, 0)
	check(not tut.playing, "chain level 2 finishes CHAIN step")

	# Enter RAISE
	_settle_to_next(tut)
	check(tut.step == tut.RAISE and tut.playing, "advances to RAISE step")
	check(tut.can_raise(), "pillar allowed during RAISE step")
	for i in tut.RAISES - 1:
		tut.raised()
	check(tut.playing and tut.raises == tut.RAISES - 1, "one row less is not enough yet")
	tut.raised()
	check(not tut.playing and not tut.can_raise(), "the last row finishes RAISE step and locks pillar")

	# Enter SEQUENCE
	_settle_to_next(tut)
	check(tut.step == tut.SEQUENCE and tut.playing, "advances to SEQUENCE step")
	g.seq_level = 1
	tut._on_cleared(3, 1, false, Vector2.ZERO, 0)
	check(tut.playing, "seq_level 1 does not advance SEQUENCE")
	g.seq_level = 2
	tut._on_cleared(3, 1, false, Vector2.ZERO, 0)
	check(not tut.playing, "seq_level 2 finishes SEQUENCE step")

	# Enter SPELL
	_settle_to_next(tut)
	check(tut.step == tut.SPELL and tut.playing, "advances to SPELL step")
	check(tut.spell_id() == "sun_beam", "Ra lesson uses sun_beam")
	var st: Dictionary = g.spells.spells[tut.spell_id()]
	# Charge fills up via _process
	_tick(tut, 40)
	check(tut._charge < 0.0 and float(st.charge) >= 100.0, "SPELL card charges to 100")
	check(tut.playing, "charging alone does not finish SPELL")
	g.spells.aiming_spell = tut.spell_id()
	tut._process(DT)
	check(tut.line == "LESSON_AIM_SUN_BEAM", "aiming changes strip to aim hint")
	check(tut.playing, "aiming alone does not finish SPELL")
	g.spells.aiming_spell = ""
	st.charge = 0.0
	tut._process(DT)
	check(not tut.playing, "spending the spell finishes SPELL step")

	# Enter MUMMY
	_settle_to_next(tut)
	check(tut.step == tut.MUMMY and tut.playing, "advances to MUMMY step")
	tut._on_cleared(3, 2, false, Vector2.ZERO, 0)
	check(tut.playing, "plain clear does not advance MUMMY")
	g.board.mummies_removed.emit([], "tap")
	check(not tut.playing, "removing mummy finishes MUMMY step")

	# Finish -> poster
	_settle_to_next(tut)
	check(tut.over and tut.poster != null, "completing MUMMY shows READY poster")
	check(save.tutorial_done, "completing lesson sets Save.tutorial_done")
	tut._leave("play")
	check(ways == ["play"], "leaving finished lesson emits play")
	check(save.lesson == null, "Save.lesson cleared on leave")
	g.free()


func _test_skip_and_replay() -> void:
	var save = root.get_node("Save")
	_reset_save()
	var p1: Array = _lesson_game("ra", false)
	var ways1: Array = []
	p1[1].left.connect(func(w: String): ways1.append(w))
	p1[1]._process(DT)
	p1[1]._skip()
	check(save.tutorial_done, "skip sets Save.tutorial_done")
	check(ways1 == ["play"], "first-time skip emits play")
	check(save.lesson == null, "skip clears Save.lesson")
	p1[0].free()

	var p2: Array = _lesson_game("ra", true)
	var ways2: Array = []
	p2[1].left.connect(func(w: String): ways2.append(w))
	p2[1]._process(DT)
	p2[1]._skip()
	check(ways2 == ["menu"], "replay skip emits menu")
	p2[0].free()


func _test_nothing_saved_and_resume_untouched() -> void:
	var save = root.get_node("Save")
	_reset_save()
	var fake_run := {"god": "ra", "score": 1234, "phase": 2, "seed": 42, "stage": ""}
	save.save_run(fake_run)
	save.coins = 50
	save.best = 777
	save.runs = 3
	save.stats = {"matches": 10}

	var pair: Array = _lesson_game("ra", true)
	var tut = pair[1]
	save.stat_add("matches", 99)
	save.stat_max("seq_best", 55)
	save.add_gold(500)
	save.record_run(99999, 12, "ra", 9, 1, false)
	save.save_run({"god": "anubis", "score": 1, "stage": ""})
	save.clear_run(false)
	check(save.stat("matches") == 10, "stat_add ignored during lesson")
	check(save.stat("seq_best") == 0, "stat_max ignored during lesson")
	check(save.coins == 50, "add_gold ignored during lesson")
	check(save.runs == 3 and save.best == 777, "record_run ignored during lesson")
	var loaded: Dictionary = save.load_run()
	check(int(loaded.get("score", 0)) == 1234 and String(loaded.get("god", "")) == "ra", "suspended real run untouched by lesson")
	tut._skip()
	pair[0].free()


func _test_anubis_spell_and_texts() -> void:
	var pair: Array = _lesson_game("anubis", false)
	var tut = pair[1]
	check(tut.spell_id() == "linen_wrap", "Anubis lesson uses linen_wrap")
	var loc = root.get_node("Locale")
	var keys := ["LESSON_SKIP", "LESSON_MATCH", "LESSON_CHAIN", "LESSON_RAISE", "LESSON_SEQUENCE", "LESSON_SPELL",
		"LESSON_AIM_SUN_BEAM", "LESSON_AIM_LINEN_WRAP", "LESSON_MUMMY", "LESSON_DONE", "LESSON_DONE_LINE", "LESSON_PLAY"]
	var bad := []
	for k in keys:
		if loc.text_in("en", k) == "" or loc.text_in("pt_BR", k) == "":
			bad.append(k)
	check(bad.is_empty(), "all lesson strings exist in EN and pt_BR %s" % str(bad))
	pair[0].free()


## Runs the board, the sequence clock and the lesson together, without the drawing.
func _play_for(g, tut, secs: float) -> void:
	var t := 0.0
	while t < secs:
		g.board._process(DT)
		g._update_sequence(DT)
		tut._process(DT)
		t += DT


func _wait_offer(g, tut) -> bool:
	for i in 300:
		_play_for(g, tut, DT)
		if tut.playing and tut.settled() and tut._as_laid():
			return true
	return false


func _drag_cell(g, r: int, c: int, to: int) -> void:
	var at := func(col: int) -> Vector2: return Vector2((col + 0.5) * Board.CELL, (r + 0.5) * Board.CELL)
	g.board.press(at.call(c))
	g.board.drag(at.call(to))
	g.board.release()


## Every step, every stone, both ways: the step ends when it was taught, or the very same board comes back with its move
## lit. Nothing else can happen: that is what "no step can get stuck" means.
func _test_every_swap(god: String) -> void:
	_reset_save()
	var pair: Array = _lesson_game(god, false)
	var g = pair[0]
	var tut = pair[1]
	var stuck := []
	var tried := 0
	var no_move := []
	var also := []
	var hidden := []
	for step in range(tut.MATCH, tut.MUMMY + 1):
		var offered := []
		for r in Board.ROWS:
			for c in Board.COLS:
				for to in [c - 1, c + 1]:
					if to < 0 or to >= Board.COLS:
						continue
					if tut.step != step or not tut.playing or not tut._as_laid() or not tut.settled():
						tut.step = step - 1
						tut.playing = false
						g._end_sequence()
						tut._next()
						if not _wait_offer(g, tut):
							stuck.append("no offer in step %d" % step)
							continue
					if offered.is_empty():
						offered = tut.lit_pair()
						for p in offered:
							if p.y >= Board.ROWS - 1:
								hidden.append(step)
						if offered.size() != 2 and step in [tut.MATCH, tut.CHAIN, tut.SEQUENCE, tut.MUMMY]:
							no_move.append(step)
					if g.board.grid[r][c] == null or g.board.grid[r][c].sp == "mummy" or not g.board.can_swap(r, mini(c, to)):
						continue
					tried += 1
					var taught: bool = Vector2i(c, r) in offered and Vector2i(to, r) in offered
					_drag_cell(g, r, c, to)
					var won := false
					for i in 420:
						_play_for(g, tut, DT)
						won = won or not tut.playing
						if won or (i > 20 and tut.settled() and tut._as_laid() and g.seq_level == 0) or (taught and i > 60):
							break
					if taught and step == tut.SEQUENCE:
						won = tut.playing and g.seq_level == 1 and tut.lit_pair().size() == 2
					if taught and not won:
						stuck.append("step %d: the taught move did not count" % step)
					elif won and not taught:
						also.append("step %d %s>%d" % [step, Vector2i(c, r), to])
					elif not won and not (tut.playing and tut._as_laid()):
						stuck.append("step %d %s>%d" % [step, Vector2i(c, r), to])
	print("other swaps that also teach the step (%s): %s" % [god, also])
	check(tried > 60, "%s: every swap of every step was tried (%d)" % [god, tried])
	check(no_move.is_empty(), "%s: every step with a move lights it %s" % [god, no_move])
	check(hidden.is_empty(), "%s: no move is on the bottom row, half under the river %s" % [god, hidden])
	check(stuck.is_empty(), "%s: a swap ends its step or the same board comes back %s" % [god, stuck.slice(0, 6)])
	g.free()


## The second trio of the sequence waits for as long as the player needs, and the light stays on the river.
func _test_sequence_waits() -> void:
	_reset_save()
	var pair: Array = _lesson_game("ra", false)
	var g = pair[0]
	var tut = pair[1]
	tut.step = tut.RAISE
	tut._next()
	_wait_offer(g, tut)
	var mv: Array = tut.lit_pair()
	_drag_cell(g, mv[0].y, mv[0].x, mv[1].x)
	_play_for(g, tut, 40.0)
	check(g.seq_level == 1 and tut.playing, "the sequence waits 40 s for the second trio")
	mv = tut.lit_pair()
	check(mv.size() == 2 and g._seq_fraction() > 0.2, "the second move is lit and the river still shines")
	if mv.size() == 2:
		_drag_cell(g, mv[0].y, mv[0].x, mv[1].x)
	for i in 60:
		if tut.playing:
			_play_for(g, tut, DT)
	check(g.seq_level == 2 and not tut.playing, "the second trio lights the x2 and ends the step")
	g.free()


## What the board writes while it is played for real, and a player who only knows the Journey.
func _test_profile_untouched_by_play() -> void:
	_reset_save()
	var save = root.get_node("Save")
	var ach = root.get_node("Achievements")
	var pair: Array = _lesson_game("ra", false)
	var g = pair[0]
	var tut = pair[1]
	var before: String = JSON.stringify(save.to_dict())
	for step in [tut.MATCH, tut.CHAIN]:
		tut.step = step - 1
		tut._next()
		_wait_offer(g, tut)
		var mv: Array = tut.lit_pair()
		_drag_cell(g, mv[0].y, mv[0].x, mv[1].x)
		_play_for(g, tut, 2.0)
	check(g.score > 0 and g.chain_peak >= 2, "the lesson was really played (%d points, chain %d)" % [g.score, g.chain_peak])
	check(JSON.stringify(save.to_dict()) == before, "nothing of the profile changed while playing")
	g._save_run()
	check(not save.has_run(), "no run is saved")
	save.stats["runs"] = 1000      # a target already met, never paid
	check(ach.check().is_empty() and save.achievements.is_empty(), "no achievement opens during the lesson")
	save.stats = {}
	g.free()
	check(save.lesson == null, "the profile writes again after the lesson")
	var m = load("res://scripts/main.gd").new()
	check(m.needs_lesson(), "a new player gets the lesson")
	save.stats["runs"] = 2
	check(not m.needs_lesson(), "a player of the Journey is not a new player")
	save.stats = {}
	m.free()


## Set has no lesson of his own: the first Play opens Ra's lesson, and the run that follows is his.
func _test_set_opens_ra_lesson() -> void:
	var save = root.get_node("Save")
	_reset_save()
	save.selected_god = "set"
	var m = load("res://scripts/main.gd").new()
	root.add_child(m)
	await process_frame
	m.start_game("set")
	var lesson = m.current
	check(lesson != null and lesson.god_id == "ra" and lesson.tutorial != null, "Set's first Play opens Ra's lesson")
	lesson.tutorial._skip()
	var run = m.current
	check(run != null and run != lesson and run.god_id == "set" and run.tutorial == null, "what follows the lesson is a run with Set")
	await process_frame
	m.free()
