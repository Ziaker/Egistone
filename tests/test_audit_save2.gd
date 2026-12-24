extends SceneTree
## Auditoria save 2: BUG 53 (DailyBook grows when an older day is inserted), BUG 54 (star time tolerance),
## BUG 46 (modifier 4 plans a rejected scramble), BUG 47 (modifier 15 falls back to a closing wildcard).
## Run: godot --headless --path . -s res://tests/test_audit_save2.gd

var passes := 0
var fails := 0
var Mods
var JourneyScript
var Book
var save


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(180.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	Mods = load("res://scripts/modes/modifiers.gd")
	JourneyScript = load("res://scripts/journey.gd")
	Book = load("res://scripts/modes/daily_book.gd")
	save = root.get_node("Save")
	root.get_node("Locale").apply("pt_BR")
	_test_book_old_day()
	_test_star_tolerance()
	_test_modifier4_rejected()
	_test_modifier15_no_line()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)

func _test_book_old_day() -> void:
	save.reset_progress()
	for i in 12:
		Book.spend(20270101 + i)
	check(save.daily_events.size() == Book.KEEP, "53: the book keeps KEEP recent events (%d)" % save.daily_events.size())
	check(Book.spend(20200101), "53: an older day still starts once")
	check(save.daily_events.size() == Book.KEEP, "53: inserting an older id keeps KEEP entries (%d)" % save.daily_events.size())
	check(not save.daily_events.has("20270103"), "53: the oldest kept event leaves the book")
	check(save.daily_events.has("20200101"), "53: the new event is kept")
	for i in 4:
		Book.spend(20191231 - i)
	check(save.daily_events.size() == Book.KEEP, "53: successive older days do not grow the book (%d)" % save.daily_events.size())


func _test_star_tolerance() -> void:
	var timed: Dictionary = {"id": "test", "goal": {"type": "score", "target": 1000}, "par": 90.0}
	check(JourneyScript.clock(90.0005) == "1:30", "54: par + 0.0005 s is shown as 1:30")
	check(JourneyScript.stars_for(timed, 90.0005, 0) == 3, "54: a time shown as par earns 3 stars")
	check(JourneyScript.stars_for(timed, 90.0011, 0) == 2, "54: beyond the shown par earns 2 stars")
	check(JourneyScript.stars_for(timed, 135.0005, 0) == 2, "54: a time shown as 1.5 par earns 2 stars")
	check(JourneyScript.stars_for(timed, 135.0011, 0) == 1, "54: beyond 1.5 par earns 1 star")
	check(JourneyScript.stars_for(timed, 90.0, 0) == 3 and JourneyScript.stars_for(timed, 90.1, 0) == 2 and JourneyScript.stars_for(timed, 135.1, 0) == 1, "54: the old boundaries still hold")

func _game(ids: Array, seed_v: int):
	var g = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	g.probe_lock = true
	g.event_mods = ids
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	g.board_seed = seed_v
	g.board.setup(seed_v)
	g.spells = g.SpellCtrl.new("ra")
	g.start_modifiers()
	return g


func _test_modifier4_rejected() -> void:
	var g = _game([4], 300)
	g.board._empty_grid()
	var row: Array = [0, 0, 1, 0, 2, 3]
	for c in g.board.COLS:
		g.board.grid[11][c] = g.board.new_block(int(row[c]))
	g.modifiers.jobs = []
	check(g.modifiers._after([]), "46: the test board has one move")
	var bad := -1
	var rng := RandomNumberGenerator.new()
	for s in range(1, 2001):
		rng.seed = s
		var d: int = rng.randi()
		var die := RandomNumberGenerator.new()
		die.seed = int(hash([Mods.RNG_SALT, d]))
		var all_fail := true
		for attempt in 12:
			var five: Array = g.modifiers._scramble(die)
			if g.modifiers._after(five):
				all_fail = false
				break
		if all_fail:
			bad = s
			break
	check(bad >= 0, "46: found a die where all 12 scrambles leave no move")

	if bad < 0:
		g.free()
		return
	g.modifiers.rngs[4].seed = bad
	g.modifiers.jobs = []
	g.modifiers.casts = 1
	g.modifiers.cast_t = 10.0
	g.modifiers._answer_casts(0.0)
	check(g.modifiers.jobs.is_empty(), "46: a rejected scramble is not planned (%d jobs)" % g.modifiers.jobs.size())
	g.free()


func _test_modifier15_no_line() -> void:
	var g = _game([15], 9)
	g.board._empty_grid()
	var sps: Array = ["gold", "gold", "", "mummy", "mummy", "mummy"]
	var row: Array = [1, 1, 0, 1, 2, 3]
	for c in g.board.COLS:
		var blk: Dictionary = g.board.new_block(int(row[c]))
		blk.sp = String(sps[c])
		g.board.grid[11][c] = blk
	var cell := Vector2i(2, 11)
	check(g.modifiers._plain_cells() == [cell], "47: the only plain cell is the closing one")
	check(g.modifiers._wild_closes(cell), "47: a wildcard there closes a line by itself")
	g.modifiers.jobs = []
	g.modifiers.casts = 1
	g.modifiers.cast_t = 10.0
	g.modifiers._answer_casts(0.0)
	check(g.modifiers.jobs.is_empty(), "47: no wildcard is planned on a closing cell (%d jobs)" % g.modifiers.jobs.size())

	g.board._empty_grid()
	for c in g.board.COLS:
		g.board.grid[11][c] = g.board.new_block(c)
	g.modifiers.jobs = []
	g.modifiers.casts = 1
	g.modifiers.cast_t = 10.0
	g.modifiers._answer_casts(0.0)
	check(g.modifiers.jobs.size() == 1 and String(g.modifiers.jobs[0]["to"]) == "wild", "47: a safe board still gets its wildcard")
	g.free()
