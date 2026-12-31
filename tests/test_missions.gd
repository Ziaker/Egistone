extends SceneTree
## Daily and weekly missions: dates and the Sunday roll, the same draw for everyone, the reward ranges and sums, progress by
## mode, claiming and automatic payment, clock moves, damaged saves and the texts of both languages.
## Run: godot --headless --path . -s res://tests/test_missions.gd -- --fresh

var M
var save
var data
var loc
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
	create_timer(200.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _at(y: int, m: int, d: int, h := 0, mi := 0, s := 0) -> int:
	return int(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": d, "hour": h, "minute": mi, "second": s}))


func _from_id(id: int) -> int:
	return _at(int(id / 10000), int((id / 100) % 100), int(id % 100), 12)


func _missions_i(kind: String, id: int, metric: String) -> int:
	var ms: Array = M.missions(kind, id)
	for i in ms.size():
		if String(ms[i].metric) == metric:
			return i
	return -1


func _run() -> void:
	await process_frame
	M = load("res://scripts/modes/missions.gd")
	save = root.get_node("Save")
	data = root.get_node("Data")
	loc = root.get_node("Locale")
	_calendar()
	_draws()
	_progress()
	_claim_and_auto()
	_clock_moves()
	_modes()
	_lesson()
	_damaged()
	_texts()
	M.forced_now = -1
	save.reset_progress()
	loc.apply("en")
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


# ---------------- the calendar ----------------

func _calendar() -> void:
	var sun := _at(2026, 12, 27)
	check(Time.get_datetime_dict_from_unix_time(sun).weekday == Time.WEEKDAY_SUNDAY, "2026-12-27 is a Sunday")
	check(M.day_id(_at(2026, 12, 24, 23, 59, 59)) == 20261224 and M.day_id(_at(2026, 12, 25, 0, 0, 0)) == 20261225,
		"daily date rolls at local midnight")
	check(M.day_id(_at(2027, 1, 1, 0, 0, 0)) == 20270101 and M.day_id(_at(2028, 2, 29, 12, 0, 0)) == 20280229,
		"year's end and leap day")
	check(M.week_id(_at(2026, 12, 26, 23, 59, 59)) == 20261220 and M.week_id(_at(2026, 12, 27, 0, 0, 0)) == 20261227,
		"weekly week rolls on Sunday 00:00")
	check(M.week_id(_at(2027, 1, 2, 23, 59, 59)) == 20261227 and M.week_id(_at(2027, 1, 3, 0, 0, 0)) == 20270103,
		"from Sunday to the next Sunday, across the year")
	M.forced_now = _at(2026, 12, 24, 12, 0, 0)
	check(M.day_id() == 20261224 and M.week_id() == 20261220, "with no argument they follow the player's clock")
	check(M.closes_in("daily") == 12 * 3600 and M.closes_in("weekly") == 2 * 86400 + 12 * 3600,
		"closes_in counts to the next midnight and the next Sunday")
	M.forced_now = _at(2026, 12, 27, 0, 0, 0)
	check(M.closes_in("daily") == 86400 and M.closes_in("weekly") == 7 * 86400, "fresh Sunday and midnight count whole days")
	M.forced_now = _at(2026, 12, 26, 23, 59, 59)
	check(M.closes_in("daily") == 1 and M.closes_in("weekly") == 1, "one second before the roll")


# ---------------- the draw ----------------

func _draws() -> void:
	var a: Array = M.missions("daily", 20261224)
	var b: Array = M.missions("daily", 20261224)
	check(a == b and not a.is_empty(), "the same date gives the same daily missions")
	var wa: Array = M.missions("weekly", 20261220)
	var wb: Array = M.missions("weekly", 20261220)
	check(wa == wb and wa.size() == 8, "the same week gives the same weekly missions")
	check(M.missions("daily", 20261225) != a, "another day draws another set")
	var first = M.missions("daily", 20270101)
	M.missions("daily", 20270102)
	check(M.missions("daily", 20270101) == first, "the draw does not depend on the order days are asked in")
	var day_t = M._day_of(20261201)
	var prev: Array = []
	var bad_levels := 0
	var bad_rewards := 0
	var bad_distinct := 0
	var bad_repeat := 0
	var bad_goals := 0
	for i in 400:
		var ms: Array = M.missions("daily", M._date_id(day_t + i))
		if ms.size() != 3 or ms.map(func(m): return int(m.level)) != [0, 1, 2]:
			bad_levels += 1
		var tpls: Array = ms.map(func(m): return String(m.tpl))
		if tpls.size() != 3 or tpls[0] == tpls[1] or tpls[1] == tpls[2] or tpls[0] == tpls[2]:
			bad_distinct += 1
		if not prev.is_empty() and (tpls[0] == prev[0] or tpls[1] == prev[1] or tpls[2] == prev[2]):
			bad_repeat += 1
		prev = tpls
		for m in ms:
			var lvl := int(m.level)
			var lo := int([150, 210, 260][lvl])
			var hi := int([200, 250, 300][lvl])
			if int(m.reward) < lo or int(m.reward) > hi or int(m.reward) % 10 != 0:
				bad_rewards += 1
			if int(m.goal) <= 0 or String(m.metric) == "":
				bad_goals += 1
			if String(m.tpl) == "SYMBOL" and not (String(m.arg) in data.SYMBOLS):
				bad_goals += 1
	check(bad_levels == 0, "400 days: always one easy, one medium and one hard")
	check(bad_distinct == 0, "400 days: three different templates each day")
	check(bad_repeat == 0, "400 days: never the same template as the day before at the same difficulty")
	check(bad_rewards == 0, "400 days: rewards in 150-200 / 210-250 / 260-300, steps of 10")
	check(bad_goals == 0, "400 days: goals and metrics are filled, SYMBOL names a symbol")
	var week_t = M._day_of(20261227)
	var bad_week := 0
	var bad_sum := 0
	var bad_sym := 0
	for i in 300:
		var ms: Array = M.missions("weekly", M._date_id(week_t + 7 * i))
		if ms.size() != 8:
			bad_week += 1
			continue
		var tpls: Array = ms.map(func(m): return String(m.tpl))
		var uniq := {}
		var sum := 0
		var syms: Array = []
		for m in ms:
			uniq[String(m.tpl)] = true
			sum += int(m.reward)
			if int(m.reward) <= 0 or int(m.reward) % 5 != 0:
				bad_sum += 1
			if String(m.tpl) == "SYMBOL" or String(m.tpl) == "SYMBOL2":
				var s := String(m.arg)
				if not (s in data.SYMBOLS) or String(m.metric) != "sym_" + s:
					bad_sym += 1
				if s in syms:
					bad_sym += 1
				syms.append(s)
		if uniq.size() != 8 or not ("SCORE" in tpls) or not ("DAILIES" in tpls):
			bad_week += 1
		if sum < 1100 or sum > 1500 or sum % 5 != 0 or sum % 100 != 0:
			bad_sum += 1
	check(bad_week == 0, "300 weeks: 8 different missions, SCORE and DAILIES always present")
	check(bad_sum == 0, "300 weeks: rewards are multiples of 5 and add up to 1100..1500 exactly")
	check(bad_sym == 0, "300 weeks: the two symbol missions name two different symbols")
	check(M.total("daily") == M.missions("daily").reduce(func(s, m): return s + int(m.reward), 0), "total() sums the current daily rewards")
	check(M.total("weekly") == M.missions("weekly").reduce(func(s, m): return s + int(m.reward), 0), "total() sums the current weekly rewards")


# ---------------- progress and signals ----------------

func _progress() -> void:
	save.reset_progress()
	M.forced_now = _at(2026, 12, 24, 13)
	var daily: Array = M.list("daily")
	var weekly: Array = M.list("weekly")
	check(daily.size() == 3 and daily.all(func(m): return int(m.progress) == 0 and not bool(m.done) and not bool(m.claimed)),
		"a fresh day has three daily missions at zero")
	check(weekly.size() == 8 and weekly.all(func(m): return int(m.progress) == 0 and not bool(m.done)),
		"a fresh week has eight weekly missions at zero")
	var done_signals := []
	var hear := func(kind: String, idx: int): done_signals.append([kind, idx])
	save.mission_done.connect(hear)
	var first: Dictionary = daily[0]
	M.report(String(first.metric), int(first.goal) - 1, "endless")
	var now0: Dictionary = M.list("daily").filter(func(m): return int(m.index) == int(first.index))[0]
	check(int(now0.progress) == int(first.goal) - 1 and not bool(now0.done), "progress adds up to the goal and stops one short")
	M.report(String(first.metric), 100, "endless")
	var now1: Dictionary = M.list("daily").filter(func(m): return int(m.index) == int(first.index))[0]
	var mine: Array = done_signals.filter(func(e): return e[0] == "daily" and int(e[1]) == int(first.index))
	check(int(now1.progress) == int(now1.goal) and bool(now1.done) and mine.size() == 1, "reaching the goal caps progress and emits mission_done once")
	M.report(String(first.metric), 50, "endless")
	var now2: Dictionary = M.list("daily").filter(func(m): return int(m.index) == int(first.index))[0]
	mine = done_signals.filter(func(e): return e[0] == "daily" and int(e[1]) == int(first.index))
	check(int(now2.progress) == int(now1.goal) and mine.size() == 1, "progress stays capped and the signal does not repeat")
	save.mission_done.disconnect(hear)
	# report_best keeps the maximum of an "in one run" metric
	var found := false
	for i in 100:
		var date_id: int = M._date_id(M._day_of(20261224) + i)
		if not M.missions("daily", date_id).any(func(m): return String(m.tpl) == "PHASE"):
			continue
		found = true
		M.forced_now = _from_id(date_id)
		save.reset_progress()
		var goal := int(M.list("daily").filter(func(m): return String(m.tpl) == "PHASE")[0].goal)
		M.report_best("phase", 2, "endless")
		var p1 := int(M.list("daily").filter(func(m): return String(m.tpl) == "PHASE")[0].progress)
		M.report_best("phase", 1, "endless")
		var p2 := int(M.list("daily").filter(func(m): return String(m.tpl) == "PHASE")[0].progress)
		M.report_best("phase", 999, "endless")
		var p3 := int(M.list("daily").filter(func(m): return String(m.tpl) == "PHASE")[0].progress)
		check(p1 == mini(goal, 2) and p2 == p1 and p3 == goal, "report_best keeps the maximum, never goes down and caps at the goal")
		break
	check(found, "a day with the PHASE mission appears in 100 days")


# ---------------- claiming and automatic payment ----------------

func _claim_and_auto() -> void:
	save.reset_progress()
	M.forced_now = _at(2026, 12, 21, 13)     # a Monday: stays in the same week
	check(M.claim("daily", 0) == 0 and M.claim("weekly", 0) == 0, "a mission not done pays nothing")
	for m in M.missions("daily"):
		M.report(String(m.metric), int(m.goal), "endless")
	var list_d: Array = M.list("daily")
	check(list_d.all(func(m): return bool(m.done)) and M.claimable() >= 3, "three daily missions done and claimable")
	var gold: int = save.coins
	var paid := 0
	for i in 3:
		paid += M.claim("daily", i)
	check(paid == M.total("daily") and save.coins == gold + paid, "claiming pays each daily reward into gold")
	gold = save.coins
	check(M.claim("daily", 0) == 0 and save.coins == gold, "the same mission pays only once")
	# auto payment of a past day, only once
	save.reset_progress()
	M.forced_now = _at(2026, 12, 21, 13)
	var day_sum = M.total("daily")
	for m in M.missions("daily"):
		M.report(String(m.metric), int(m.goal), "endless")
	check(M.sync() == 0, "sync pays nothing for a day still open")
	var gold_before: int = save.coins
	M.forced_now = _at(2026, 12, 22, 13)
	var auto = M.sync()
	check(auto == day_sum and save.coins == gold_before + auto, "the next sync pays the done unclaimed missions of the past day")
	check(M.sync() == 0 and save.coins == gold_before + auto, "and the automatic payment happens only once")
	check(M.list("daily").all(func(m): return not bool(m.done)), "the new day starts with its own missions")


# ---------------- clock moves ----------------

func _clock_moves() -> void:
	save.reset_progress()
	M.forced_now = _at(2026, 12, 21, 13)
	for m in M.missions("daily"):
		M.report(String(m.metric), int(m.goal), "endless")
	var total21 = M.total("daily")
	for i in 3:
		M.claim("daily", i)
	var gold: int = save.coins
	check(gold == int(data.STARTING_COINS) + total21, "day 1 claimed once")
	M.forced_now = _at(2026, 12, 22, 13)
	for m in M.missions("daily"):
		M.report(String(m.metric), int(m.goal), "endless")
	var reward0 := int(M.missions("daily", 20261222)[0].reward)
	check(M.claim("daily", 0) == reward0, "day 2 claims its first mission")
	var after22: int = save.coins
	check(after22 == gold + reward0, "and only its reward is paid")
	M.forced_now = _at(2026, 12, 21, 13)
	check(M.list("daily").all(func(m): return bool(m.claimed)) and M.claim("daily", 0) == 0 and M.claim("daily", 1) == 0,
		"clock back: claimed missions pay nothing again")
	check(M.list("daily")[0].reward == M.missions("daily", 20261221)[0].reward,
		"clock back: the same date brings the same missions and rewards")
	M.report("matches", 100000, "endless")
	check(save.coins == after22, "clock back: reporting more pays nothing twice")
	M.forced_now = _at(2026, 12, 22, 13)
	check(M.sync() == 0 and save.coins == after22, "clock forward again: nothing is paid twice")
	check(M.claim("daily", 0) == 0, "and the claimed mission of day 2 stays claimed")
	check(int(M.list("daily")[1].progress) == int(M.list("daily")[1].goal), "day 2 keeps the progress it had")
	# forward one day: the unclaimed done missions of day 2 pay once
	M.forced_now = _at(2026, 12, 23, 13)
	var expected := int(M.missions("daily", 20261222)[1].reward) + int(M.missions("daily", 20261222)[2].reward)
	var paid = M.sync()
	check(paid == expected and save.coins == after22 + expected, "clock forward: unclaimed done missions of the past day pay once")
	check(M.sync() == 0 and save.coins == after22 + expected, "sync again pays nothing")
	M.forced_now = _at(2026, 12, 22, 13)
	check(M.claim("daily", 1) == 0 and M.claim("daily", 2) == 0 and M.sync() == 0 and save.coins == after22 + expected,
		"clock back after the automatic payment: still nothing twice")
	# weekly across Sunday 00:00
	save.reset_progress()
	M.forced_now = _at(2026, 12, 23, 13)     # Wednesday, week 20261220
	for m in M.missions("weekly"):
		M.report(String(m.metric), int(m.goal), "daily")   # weekly counts all modes; daily ignores "daily"
	var week_sum = M.total("weekly")
	check(M.claimable() >= 8, "eight weekly missions done")
	var w0 := int(M.missions("weekly", 20261220)[0].reward)
	check(M.claim("weekly", 0) == w0, "the first weekly mission pays once")
	var gold_w: int = save.coins
	M.forced_now = _at(2026, 12, 27, 0, 0, 0)
	var paid_w = M.sync()
	check(paid_w == week_sum - w0 and save.coins == gold_w + paid_w,
		"Sunday 00:00 pays the unclaimed done missions of the past week once")
	check(M.sync() == 0 and save.coins == gold_w + paid_w, "the weekly automatic payment happens only once")
	M.forced_now = _at(2026, 12, 23, 13)
	check(M.list("weekly").all(func(m): return bool(m.claimed)) and M.claim("weekly", 1) == 0 and M.sync() == 0,
		"clock back to the old week: nothing twice")
	M.forced_now = _at(2026, 12, 27, 13)
	check(M.sync() == 0 and M.claim("weekly", 0) == 0, "clock forward to the new week again: nothing twice")


# ---------------- modes ----------------

func _modes() -> void:
	save.reset_progress()
	M.forced_now = _at(2026, 12, 24, 13)
	for m in M.list("daily"):
		M.report(String(m.metric), 100000, "daily")
		M.report(String(m.metric), 100000, "journey")
	check(M.list("daily").all(func(m): return int(m.progress) == 0), "daily missions ignore the daily event and the Journey")
	save.reset_progress()
	for mode in ["daily", "journey"]:
		var before := int(M.list("weekly").filter(func(m): return String(m.tpl) == "SCORE")[0].progress)
		M.report("score", 5, mode)
		var after := int(M.list("weekly").filter(func(m): return String(m.tpl) == "SCORE")[0].progress)
		check(after == before + 5, "weekly SCORE counts in %s" % mode)
	for mode in ["endless", "daily", "journey"]:
		save.reset_progress()
		M.forced_now = _at(2026, 12, 24, 13)
		var wms: Array = M.missions("weekly")
		for m in wms:
			M.report(String(m.metric), 1, mode)
		var ok := true
		for i in wms.size():
			if int(M.list("weekly")[i].progress) != 1:
				ok = false
		check(ok, "weekly counts all 8 in mode %s" % mode)
	# a run that crosses midnight: progress before belongs to the old day and week, after to the new ones
	save.reset_progress()
	M.forced_now = _at(2026, 12, 26, 23, 59, 30)      # Saturday
	M.report("matches", 7, "endless")
	M.report("score", 100, "endless")
	check(int(M.list("daily")[0].progress) >= 0 and M.day_id() == 20261226, "late Saturday reports go to Saturday")
	var sat_daily: Array = M.missions("daily", 20261226)
	var sat_week: int = M.week_id()
	var sat_score_i: int = sat_daily.find(M.missions("daily", 20261226).filter(func(m): return String(m.metric) == "score")[0]) if M.missions("daily", 20261226).any(func(m): return String(m.metric) == "score") else -1
	M.forced_now = _at(2026, 12, 27, 0, 0, 30)       # Sunday
	M.report("matches", 3, "endless")
	M.report("score", 50, "endless")
	check(M.day_id() == 20261227 and M.week_id() == 20261227 and M.week_id() != sat_week, "midnight opens a new day and a new week")
	var old_week: Dictionary = M._peek("weekly", sat_week)
	var new_week: Dictionary = M._peek("weekly", 20261227)
	check(not old_week.is_empty() and M._int(old_week.p[M.WEEKLY_ORDER.find("SCORE")]) >= 100
		and M._int(new_week.p[M.WEEKLY_ORDER.find("SCORE")]) == 50, "a run crossing midnight splits score by the period it was made in")
	check(sat_score_i == -1 or M._int(M._peek("daily", 20261226).p[sat_score_i]) == 100, "Saturday's daily keeps Saturday's score")
	save.reset_progress()
	M.forced_now = _at(2026, 12, 27, 13)
	var bad_stages := 0
	var bad_weeks := 0
	for i in 300:
		var wid: int = M.week_id(_at(2026, 12, 27) + 7 * 86400 * i)
		var wm: Array = M.missions("weekly", wid)
		var uniq := {}
		for m in wm:
			uniq[String(m.tpl)] = true
			if String(m.tpl) == "STAGES":
				bad_stages += 1
		if wm.size() != 8 or uniq.size() != 8:
			bad_weeks += 1
	check(bad_stages == 0, "the Journey being closed, no week draws STAGES")
	check(bad_weeks == 0, "300 weeks: still eight different templates")
	save.record_stage("test_stage", 1, 0, 1, "ra", 1, 1, {}, false)
	check(M.list("weekly").all(func(m): return String(m.tpl) != "STAGES") and M.list("weekly").all(func(m): return int(m.progress) == 0), "a stage win does not count in the weekly list while the Journey is closed")
	save.reset_progress()
	M.forced_now = _at(2026, 12, 24, 13)
	var dm: Array = M.missions("daily")
	for m in dm:
		M.report(String(m.metric), 1, "endless")
	var ok2 := true
	for i in dm.size():
		if int(M.list("daily")[i].progress) != 1:
			ok2 = false
	check(ok2, "daily missions count in Endless")


# ---------------- first lesson ----------------

func _lesson() -> void:
	save.reset_progress()
	M.forced_now = _at(2026, 12, 24, 13)
	var lesson_node := Node.new()
	save.lesson = lesson_node
	var gold: int = save.coins
	for m in M.missions("daily"):
		M.report(String(m.metric), 100000, "endless")
	for m in M.missions("weekly"):
		M.report(String(m.metric), 100000, "endless")
		M.report_best(String(m.metric), 100000, "endless")
	check(M.list("daily").all(func(m): return int(m.progress) == 0) and M.list("weekly").all(func(m): return int(m.progress) == 0),
		"the first lesson counts nothing")
	check(M.claimable() == 0 and M.claim("daily", 0) == 0 and M.sync() == 0 and save.coins == gold,
		"nothing done, claimed or paid in the first lesson")
	save.lesson = null
	lesson_node.free()
	# run_tally: no double count, resume baseline, first lesson, midnight and the Sunday stage
	M.forced_now = _at(2026, 12, 26, 23, 59, 30)
	save.reset_progress()
	var F = load("res://tests/fake_run_tally.gd")
	var fg = F.new()
	fg.board.blocks_cleared.emit(3, 2, false, Vector2.ZERO, 0)
	fg.board.blocks_cleared.emit(2, 1, true, Vector2.ZERO, 0)
	fg.run_tally.report("coins", 1)
	var bi: int = _missions_i("daily", 20261226, "blocks")
	check(bi >= 0 and int(M.list("daily")[bi].progress) == 5, "one clear counts its blocks once")
	var mi: int = _missions_i("daily", 20261226, "matches")
	check(mi >= 0 and int(M.list("daily")[mi].progress) == 1, "only the player's match counts as a match, once")
	var vi: int = _missions_i("weekly", 20261220, "score")
	check(vi >= 0 and int(M.list("weekly")[vi].progress) == 0, "nothing reported before play")
	fg.score = 1000
	fg.phase = 5
	fg.pending_run = {"score": 1000, "phase": 5}
	fg.run_tally._process(0.016)
	fg.pending_run = {}
	fg.run_tally._process(0.016)
	check(int(M.list("weekly").filter(func(m): return String(m.metric) == "score")[0].progress) == 0,
		"a resumed run does not count its saved score or phase again")
	fg.score = 1100
	fg.phase = 6
	fg.run_tally._process(0.016)
	M.forced_now = _at(2026, 12, 27, 0, 0, 30)
	fg.board.blocks_cleared.emit(4, 1, false, Vector2.ZERO, 0)
	var old_w: int = 20261220
	var st: int = _missions_i("weekly", old_w, "score")
	check(st >= 0 and M._int(M._peek("weekly", old_w).p[st]) == 100, "a run crossing midnight keeps Saturday's score in the old week")
	var forced_week := false
	for i in 6:
		var wid2: int = M.week_id(_at(2026, 12, 27) + 7 * 86400 + i * 7 * 86400)
		var si2: int = _missions_i("weekly", wid2, "score")
		if si2 < 0:
			continue
		M.forced_now = _at(int(wid2 / 10000), int((wid2 / 100) % 100), int(wid2 % 100), 13)
		save.reset_progress()
		fg.pending_run = {"score": 500}
		fg.score = 500
		fg.run_tally._process(0.016)
		fg.pending_run = {}
		fg.run_tally._process(0.016)
		fg.score = 600
		fg.run_tally._process(0.016)
		check(int(M.list("weekly")[si2].progress) == 100, "a run resumed on Sunday counts only its new 100 points in the week")
		save.record_stage("test_stage", 2, 600, 1, "ra", 1, 1, {}, true)
		check(M.list("weekly").all(func(m): return String(m.tpl) != "STAGES"), "a stage won with the Journey closed adds nothing to the weekly list")
		forced_week = true
		break
	check(forced_week, "a weekly score mission exists")
	save.reset_progress()
	fg.queue_free()
	# the first lesson through the real hooks
	M.forced_now = _at(2026, 12, 24, 13)
	save.reset_progress()
	var l2 := Node.new()
	save.lesson = l2
	var F2 = load("res://tests/fake_run_tally.gd")
	var fg2 = F2.new()
	fg2.board.blocks_cleared.emit(9, 3, false, Vector2.ZERO, 0)
	fg2.run_tally.report("spells", 1)
	fg2.score = 999
	fg2.run_tally._process(0.016)
	fg2.score = 1999
	fg2.run_tally._process(0.016)
	check(M.list("daily").all(func(m): return int(m.progress) == 0) and M.list("weekly").all(func(m): return int(m.progress) == 0),
		"the first lesson counts nothing through the hooks")
	save.lesson = null
	l2.free()
	fg2.queue_free()


# ---------------- damaged saves ----------------

func _damaged() -> void:
	save.reset_progress()
	M.forced_now = _at(2026, 12, 24, 13)
	var d: Dictionary = save.to_dict()
	check(d.has("missions"), "missions are saved in the profile")
	d["missions"] = {
		"daily": {
			"20261224": {"p": [5, -3, "x"], "c": [true, 9, null]},
			"20261225": "broken",
			"notanid": {"p": [1], "c": [1]},
			"20261226": {"p": "nope", "c": [1, 2, 3, 4]},
		},
		"weekly": [1, 2, 3],
	}
	save.write_atomic(save.path, JSON.stringify(d))
	save._reset_fields()
	save.load_data()
	check(save.missions is Dictionary and save.missions.has("daily") and save.missions.has("weekly"),
		"damaged missions load into clean dictionaries")
	var rec: Dictionary = save.missions.get("daily", {}).get("20261224", {})
	check(rec.get("p", []) == [5, 0, 0] and rec.get("c", []) == [1, 1, 0], "bad numbers and booleans are clamped, missing slots filled")
	check(not save.missions["daily"].has("20261225") and not save.missions["daily"].has("notanid"),
		"records of the wrong type or with a bad id are dropped")
	var rec2: Dictionary = save.missions["daily"].get("20261226", {})
	check(rec2.get("p", []) == [0, 0, 0] and rec2.get("c", []) == [1, 1, 1],
		"a wrong progress array becomes zeros and claimed is 0 or 1")
	check(save.missions["weekly"] == {}, "a weekly record that is not a dictionary is dropped")
	var l: Array = M.list("daily")
	check(l.size() == 3 and int(l[0].progress) == mini(5, int(l[0].goal)) and bool(l[0].claimed),
		"the damaged profile lists without crashing")
	var clean: Dictionary = save._clean_missions({"daily": {"20261224": {"p": [NAN, INF, -INF], "c": [NAN, -1, 2]}}})
	check(clean["daily"]["20261224"]["p"] == [0, 0, 0] and clean["daily"]["20261224"]["c"] == [0, 0, 1],
		"NaN, infinities and negatives are dropped or clamped")
	d = save.to_dict()
	d["missions"] = ["bad", 1, null]
	save.write_atomic(save.path, JSON.stringify(d))
	save._reset_fields()
	save.load_data()
	check(save.missions == {}, "a missions field of the wrong type is dropped")
	check(M.list("daily").size() == 3 and M.claimable() == 0 and M.sync() >= 0, "the game survives a hostile missions field")


# ---------------- texts ----------------

func _texts() -> void:
	var keys: Array = []
	for tpl in M.TEMPLATES.keys():
		keys.append("MISSION_" + String(tpl))
	for sym in data.SYMBOLS:
		keys.append("MISSION_SYM_" + String(sym).to_upper())
	for lang in ["en", "pt_BR"]:
		loc.apply(lang)
		var missing := []
		var long := []
		for k in keys:
			var s := String(TranslationServer.translate(k))
			if s == k or s == "":
				missing.append(k)
			if s.length() > 46:
				long.append([k, s.length()])
		check(missing.is_empty(), "%s: every MISSION key is translated %s" % [lang, str(missing)])
		check(long.is_empty(), "%s: every MISSION key is at most 46 characters %s" % [lang, str(long)])
		var sym_text = M.text({"tpl": "SYMBOL", "goal": 70, "arg": "scarab"})
		check(sym_text == ("Quebre 70 blocos de Escaravelho" if lang == "pt_BR" else "Break 70 blocks of Scarab"),
			"%s: the symbol mission names its symbol (%s)" % [lang, sym_text])
		check(sym_text.length() <= 46, "%s: the sentence fits in 46 characters (%d)" % [lang, sym_text.length()])
		for tpl in M.SINGULAR:
			var one_key := "MISSION_" + String(tpl) + "_ONE"
			var one_s := String(TranslationServer.translate(one_key))
			check(one_s != one_key and one_s != "" and one_s.length() <= 46,
				"%s: %s exists and fits in 46 characters (%s)" % [lang, one_key, one_s])
			var one_text: String = M.text({"tpl": String(tpl), "goal": 1, "arg": ""})
			check(one_text == one_s and one_text.length() <= 46, "%s: goal 1 uses the singular sentence (%s)" % [lang, one_text])
		for tpl2 in M.TEMPLATES.keys():
			var def: Dictionary = M.TEMPLATES[tpl2]
			var goals: Array = def.goals if not (def.goals as Array).is_empty() else [int(def.weekly)]
			for g in goals:
				var arg2 := "scarab" if String(tpl2) in ["SYMBOL", "SYMBOL2"] else ""
				var sent: String = M.text({"tpl": String(tpl2), "goal": int(g), "arg": arg2})
				check(sent.length() <= 46, "%s: %s goal %d fits in 46 characters (%d)" % [lang, String(tpl2), int(g), sent.length()])
		var grouped = M.text({"tpl": "SCORE", "goal": 150000, "arg": ""})
		check(grouped == ("Faça 150.000 pontos" if lang == "pt_BR" else "Score 150,000 points"),
			"%s: the goal uses the UI thousands separator (%s)" % [lang, grouped])
		var ph = M.text({"tpl": "PHASE", "goal": 3, "arg": ""})
		check(ph == ("Chegue à fase 3 numa partida" if lang == "pt_BR" else "Reach phase 3 in a run"),
			"%s: the daily phase sentence (%s)" % [lang, ph])
