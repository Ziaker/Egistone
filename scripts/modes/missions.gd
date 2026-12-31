extends RefCounted
## Daily and weekly missions (creator 2026-12-23): three daily missions renewed at local midnight, counting only in Endless,
## and eight weekly ones from Sunday 00:00 to Sunday 00:00, counting in every mode. The same date gives the same missions,
## goals and rewards to everyone; progress and claims are kept per period id in Save.missions, so moving the clock gives
## nothing twice (scripts/modes/daily_book.gd keeps its records the same way).

const DailyEvent = preload("res://scripts/modes/daily_event.gd")

const DAILY := "daily"
const WEEKLY := "weekly"
const FIRST := "first"
const FIRST_REWARD := 1000
## The ten one-time starter missions ("first steps"): all open from the start, any order, one reward each, no period.
const FIRST_STEPS := [
	{"id": "seq", "tpl": "FIRST_SEQ", "metric": "seq", "goal": 6},
	{"id": "god", "tpl": "FIRST_GOD", "metric": "god", "goal": 1},
	{"id": "phase", "tpl": "FIRST_PHASE", "metric": "phase", "goal": 6},
	{"id": "matches", "tpl": "FIRST_MATCHES", "metric": "matches", "goal": 1000},
	{"id": "mummies", "tpl": "FIRST_MUMMIES", "metric": "mummies", "goal": 20},
	{"id": "chain", "tpl": "FIRST_CHAIN", "metric": "chain", "goal": 4},
	{"id": "perfect", "tpl": "FIRST_PERFECT", "metric": "perfect", "goal": 12},
	{"id": "daily", "tpl": "FIRST_DAILY", "metric": "daily_stars", "goal": 3},
	{"id": "spells", "tpl": "FIRST_SPELLS", "metric": "spells", "goal": 800},
	{"id": "mummies2", "tpl": "FIRST_MUMMIES", "metric": "mummies", "goal": 50},
]
const KEEP := {"daily": 10, "weekly": 4}
const DAY := 86400
const SALT := "egistone missions"
const DAILY_POOL := ["MATCHES", "BLOCKS", "SYMBOL", "SCORE", "PHASE", "CHAIN", "SEQ", "SPELLS", "COINS", "PERFECT", "RELICS"]
const WEEKLY_ALWAYS := ["SCORE", "DAILIES"]
const WEEKLY_POOL := ["MATCHES", "BLOCKS", "SPELLS", "PHASES", "STAGES", "SYMBOL", "SYMBOL2", "PERFECT", "RELICS", "COINS"]
## Fixed order of the weekly missions in the list, so the same week always answers in the same order.
const WEEKLY_ORDER := ["SCORE", "MATCHES", "BLOCKS", "SPELLS", "PHASES", "STAGES", "DAILIES", "SYMBOL", "SYMBOL2", "PERFECT",
	"RELICS", "COINS"]
## One table for every template: metric it feeds, kinds that use it, goals by difficulty (easy, medium, hard) and its weekly
## goal, and the difficulty weight (1-3) the weekly gold is split by. Tune the numbers here.
## Measured with tests/sim_mission_rates.gd (2026-12-23): an ordinary player makes some 16 matches, 75 blocks, 3,000 points and
## 3 or 4 spells a minute, a very able one twice to ten times that. Weekly goals ask about two hours of ordinary play; nine
## daily missions take three days at least. Daily goals ask about 2, 5 and 10 minutes.
const TEMPLATES := {
	"MATCHES": {"metric": "matches", "kinds": [DAILY, WEEKLY], "goals": [40, 90, 160], "weekly": 1800, "weight": 3},
	"BLOCKS": {"metric": "blocks", "kinds": [DAILY, WEEKLY], "goals": [200, 450, 800], "weekly": 8000, "weight": 2},
	"SYMBOL": {"metric": "sym", "kinds": [DAILY, WEEKLY], "goals": [35, 75, 130], "weekly": 1300, "weight": 1},
	"SCORE": {"metric": "score", "kinds": [DAILY, WEEKLY], "goals": [4000, 12000, 25000], "weekly": 400000, "weight": 3},
	"PHASE": {"metric": "phase", "kinds": [DAILY], "goals": [2, 3, 5], "weekly": 0, "weight": 2},
	"CHAIN": {"metric": "chain", "kinds": [DAILY], "goals": [2, 3, 4], "weekly": 0, "weight": 2},
	"SEQ": {"metric": "seq", "kinds": [DAILY], "goals": [3, 5, 8], "weekly": 0, "weight": 2},
	"SPELLS": {"metric": "spells", "kinds": [DAILY, WEEKLY], "goals": [5, 12, 25], "weekly": 400, "weight": 2},
	"COINS": {"metric": "coins", "kinds": [DAILY, WEEKLY], "goals": [1, 3, 5], "weekly": 80, "weight": 1},
	"PERFECT": {"metric": "perfect", "kinds": [DAILY, WEEKLY], "goals": [1, 3, 6], "weekly": 60, "weight": 1},
	"RELICS": {"metric": "relics", "kinds": [DAILY, WEEKLY], "goals": [1, 2, 4], "weekly": 48, "weight": 1},
	"PHASES": {"metric": "phases", "kinds": [WEEKLY], "goals": [], "weekly": 48, "weight": 2},
	"STAGES": {"metric": "stages", "kinds": [WEEKLY], "goals": [], "weekly": 10, "weight": 2},
	"DAILIES": {"metric": "dailies_done", "kinds": [WEEKLY], "goals": [], "weekly": 9, "weight": 3},
	"SYMBOL2": {"metric": "sym", "kinds": [WEEKLY], "goals": [], "weekly": 1300, "weight": 1},
}
const SINGULAR := ["COINS", "PERFECT", "RELICS"]      # their easiest goal is one: the sentence has its own form
## Daily reward range (easy, medium, hard), steps of 10 inside each.
const DAILY_REWARDS := [[150, 200], [210, 250], [260, 300]]

static var forced_now := -1     # tests: pretend it is this local time (DailyEvent.forced_now applies while this is -1)
static var _cache_day := -1
static var _cache_daily: Array = []
static var _cache_week := -1
static var _cache_weekly: Array = []


## The player's wall clock as unix time; honours our forced_now, then DailyEvent's own.
static func now_local() -> int:
	if forced_now >= 0:
		return forced_now
	return DailyEvent.now_local()


## yyyymmdd of the local date `unix_local` falls in (now when -1).
static func day_id(unix_local := -1) -> int:
	var t := unix_local if unix_local >= 0 else now_local()
	return _date_id(floori(float(t) / DAY))


## yyyymmdd of the Sunday that opens the week of `unix_local` (now when -1).
static func week_id(unix_local := -1) -> int:
	var t := unix_local if unix_local >= 0 else now_local()
	var day := floori(float(t) / DAY)
	return _date_id(day - _weekday(day))


## Mission definitions of a period: pure, from the date only. Each carries {tpl, metric, goal, reward, level, arg}.
static func missions(kind: String, id := -1) -> Array:
	if kind == FIRST:
		return _first()
	if kind == DAILY:
		return _daily(_day_of(day_id() if id < 0 else id))
	if kind == WEEKLY:
		return _weekly(_day_of(week_id() if id < 0 else id))
	return []


## The current missions of `kind` with what the player has done: the same fields plus kind, index, progress, done, claimed.
static func list(kind: String) -> Array:
	if kind == FIRST:
		return _first_list()
	var id := _current_id(kind)
	if id <= 0:
		return []
	var ms := missions(kind, id)
	var rec := _peek(kind, id)
	var p := _array(rec.get("p", []))
	var c := _array(rec.get("c", []))
	var out := []
	for i in ms.size():
		var m: Dictionary = (ms[i] as Dictionary).duplicate(true)
		var goal := int(m.goal)
		var prog := clampi(_int(p[i]) if i < p.size() else 0, 0, goal)
		m["kind"] = kind
		m["index"] = i
		m["progress"] = prog
		m["done"] = prog >= goal
		m["claimed"] = i < c.size() and _int(c[i]) != 0
		out.append(m)
	return out


## The ten starter missions as pure definitions: {tpl, metric, goal, reward, level, arg}, never from the date.
static func _first() -> Array:
	var out := []
	for step in FIRST_STEPS:
		out.append({"tpl": String(step.tpl), "metric": String(step.metric), "goal": int(step.goal),
			"reward": FIRST_REWARD, "level": 0, "arg": ""})
	return out


## The starter missions with the progress derived from the lifetime profile and the saved claims.
static func _first_list() -> Array:
	var ms := _first()
	var claimed := _first_claimed()
	var out := []
	for i in ms.size():
		var id := String(FIRST_STEPS[i].id)
		var m: Dictionary = ms[i]
		var goal := int(m.goal)
		var prog := clampi(_first_value(id), 0, goal)
		m["kind"] = FIRST
		m["index"] = i
		m["progress"] = prog
		m["done"] = prog >= goal
		m["claimed"] = id in claimed
		out.append(m)
	return out


## What the lifetime profile already tells about one starter mission's metric.
static func _first_value(id: String) -> int:
	match id:
		"seq":
			return Save.stat("seq_best")
		"god":
			return 1 if Save.is_god_unlocked("anubis") else 0
		"phase":
			return Save.best_endless_phase()
		"matches":
			return Save.stat("matches")
		"mummies", "mummies2":
			return Save.stat("blocks_mummy") + Save.stat("blocks_mummyblue")
		"chain":
			var n := 0
			for g in Data.GOD_IDS:
				n = maxi(n, Save.stat("chain_best_" + String(g)))
			return n
		"perfect":
			return Save.stat("drawings_perfect")
		"daily":
			return Save.stat("daily_stars")
		"spells":
			var total: int = 0
			for k in Save.stats:
				if String(k).begins_with("spell_cast_"):
					total += Save.stat(String(k))
			return total
	return 0


## Ids of the starter missions already claimed, read safely from Save.missions["first"].
static func _first_claimed() -> Array:
	if not Save.missions.has(FIRST) or not (Save.missions[FIRST] is Dictionary):
		return []
	var raw = Save.missions[FIRST].get("c", [])
	if not (raw is Array):
		return []
	var known: Array = []
	for step in FIRST_STEPS:
		known.append(String(step.id))
	var out: Array = []
	for v in raw:
		if v is String and v != "" and (v in known) and not (v in out):
			out.append(v)
	return out


## The saved starter record, created when missing and cleaned of unreadable carriers.
static func _first_record() -> Dictionary:
	if not Save.missions.has(FIRST) or not (Save.missions[FIRST] is Dictionary):
		Save.missions[FIRST] = {"c": []}
	var rec: Dictionary = Save.missions[FIRST]
	rec["c"] = _first_claimed()
	return rec


## The sentence of a mission in the current language, with the goal grouped like the rest of the UI ("1.000" / "1,000").
static func text(m: Dictionary) -> String:
	var tpl := String(m.get("tpl", ""))
	var key := "MISSION_" + tpl
	if tpl.begins_with("FIRST_") and int(m.get("goal", 0)) == 1:
		return TranslationServer.translate(key)
	if int(m.get("goal", 0)) == 1 and tpl in SINGULAR:
		return TranslationServer.translate(key + "_ONE")
	var s := String(TranslationServer.translate(key))
	var goal := StoneUi.group(int(m.get("goal", 0)))
	var arg := String(m.get("arg", ""))
	if arg != "":
		return s % [goal, String(TranslationServer.translate("MISSION_SYM_" + arg.to_upper()))]
	return s % goal


## Pays a done, unclaimed mission of the period open now. Returns the gold paid, 0 otherwise.
static func claim(kind: String, index: int) -> int:
	if Save.lesson != null:
		return 0
	if kind == FIRST:
		var fm := _first()
		if index < 0 or index >= fm.size():
			return 0
		var fid := String(FIRST_STEPS[index].id)
		if _first_value(fid) < int(fm[index].goal) or (fid in _first_claimed()):
			return 0
		var frec := _first_record()
		var ids: Array = frec["c"]
		ids.append(fid)
		Save.add_gold(FIRST_REWARD)
		Save.save_data()
		return FIRST_REWARD
	var id := _current_id(kind)
	if id <= 0:
		return 0
	var ms := missions(kind, id)
	if index < 0 or index >= ms.size():
		return 0
	var rec := _open(kind, id, ms.size())
	var p: Array = rec["p"]
	var c: Array = rec["c"]
	var goal := int(ms[index].goal)
	if _int(p[index]) < goal or _int(c[index]) != 0:
		return 0
	c[index] = 1
	var reward := int(ms[index].reward)
	Save.add_gold(reward)
	Save.save_data()
	return reward


## How many missions of the given kinds (day, week and starter ten by default) are done and still unclaimed.
static func claimable(kinds: Array = [DAILY, WEEKLY, FIRST]) -> int:
	var n := 0
	for kind in kinds:
		var k := String(kind)
		for m in list(k):
			if bool(m.done) and not bool(m.claimed):
				n += 1
	return n


## True while any of the ten starter missions is still unclaimed.
static func first_open() -> bool:
	var claimed := _first_claimed()
	for step in FIRST_STEPS:
		if not (String(step.id) in claimed):
			return true
	return false


## Seconds until the missions of `kind` renew (next local midnight, or next Sunday 00:00).
static func closes_in(kind: String) -> int:
	var t := now_local()
	var day := floori(float(t) / DAY)
	if kind == DAILY:
		return maxi(0, (day + 1) * DAY - t)
	if kind == WEEKLY:
		return maxi(0, (day - _weekday(day) + 7) * DAY - t)
	return 0


## Sum of the rewards of the missions open now.
static func total(kind: String) -> int:
	var sum := 0
	for m in missions(kind):
		sum += int(m.reward)
	return sum


## Pays once the done, unclaimed missions of past periods and drops the oldest records beyond KEEP. Called by the title.
static func sync() -> int:
	if Save.lesson != null:
		return 0
	var now := now_local()
	var paid := 0
	var changed := false
	for kind in [DAILY, WEEKLY]:
		if not Save.missions.has(kind):
			continue
		if not Save.missions[kind] is Dictionary:
			Save.missions.erase(kind)
			changed = true
			continue
		var per: Dictionary = Save.missions[kind]
		var cur := _current_id(kind)
		var valid: Array = []
		for k in per.keys():
			var ks := String(k)
			if not ks.is_valid_int() or ks.to_int() <= 0:
				per.erase(k)
				changed = true
				continue
			valid.append(ks)
		valid.sort()
		for k in valid:
			var id := String(k).to_int()
			var rec = per.get(k)
			if not rec is Dictionary:
				per.erase(k)
				changed = true
				continue
			var ms := missions(kind, id)
			var p := _array(rec.get("p", [])).duplicate()
			var c := _array(rec.get("c", [])).duplicate()
			var np: Array = []
			var nc: Array = []
			for i in ms.size():
				var goal := int(ms[i].goal)
				var prog := clampi(_int(p[i]) if i < p.size() else 0, 0, goal)
				var claimed := 1 if i < c.size() and _int(c[i]) != 0 else 0
				np.append(prog)
				if id < cur and prog >= goal and claimed == 0:
					claimed = 1
					paid += int(ms[i].reward)
					changed = true
				nc.append(claimed)
			if np != p or nc != c:
				changed = true
			rec["p"] = np
			rec["c"] = nc
		# prune the oldest records, keeping the period open now
		var keep := int(KEEP.get(kind, 0))
		while valid.size() > keep:
			var drop := 1 if valid[0] == str(cur) and valid.size() > 1 else 0
			per.erase(valid[drop])
			valid.remove_at(drop)
			changed = true
	if paid > 0:
		Save.add_gold(paid)
	if changed:
		Save.save_data()
	return paid


## Adds `n` to every current mission with this metric. Daily missions take it only in Endless; weekly in every mode.
static func report(metric: String, n: int, mode: String) -> void:
	if Save.lesson != null or n <= 0:
		return
	_report_at(metric, mini(n, 1000000000), mode, now_local(), false)


## For "in one run" metrics: keeps the best value seen instead of adding.
static func report_best(metric: String, v: int, mode: String) -> void:
	if Save.lesson != null or v <= 0:
		return
	_report_at(metric, mini(v, 1000000000), mode, now_local(), true)


static func _report_at(metric: String, n: int, mode: String, now: int, best: bool) -> void:
	var cur := _current_missions(now)
	var daily_ms: Array = cur[DAILY]
	var weekly_ms: Array = cur[WEEKLY]
	var events := []
	var daily_done := 0
	if mode == "endless" and _has_metric(daily_ms, metric):
		var rec := _open(DAILY, day_id(now), daily_ms.size())
		daily_done = _apply(DAILY, rec, daily_ms, metric, n, best, events)
	if _has_metric(weekly_ms, metric):
		var wrec := _open(WEEKLY, week_id(now), weekly_ms.size())
		_apply(WEEKLY, wrec, weekly_ms, metric, n, best, events)
	if daily_done > 0 and metric != "dailies_done" and _has_metric(weekly_ms, "dailies_done"):
		var wrec2 := _open(WEEKLY, week_id(now), weekly_ms.size())
		_apply(WEEKLY, wrec2, weekly_ms, "dailies_done", daily_done, false, events)
	if events.is_empty():
		return
	Save.save_data()
	for e in events:
		Save.mission_done.emit(String(e[0]), int(e[1]))


static func _apply(kind: String, rec: Dictionary, ms: Array, metric: String, n: int, best: bool, events: Array) -> int:
	var p: Array = rec["p"]
	var c: Array = rec["c"]
	var done := 0
	for i in ms.size():
		var m: Dictionary = ms[i]
		if String(m.metric) != metric:
			continue
		var goal := int(m.goal)
		var old := clampi(_int(p[i]), 0, goal)
		var nv := mini(goal, maxi(old, n) if best else old + n)
		if nv == old:
			continue
		p[i] = nv
		if old < goal and nv >= goal and _int(c[i]) == 0:
			events.append([kind, i])
			done += 1
	return done


static func _has_metric(ms: Array, metric: String) -> bool:
	for m in ms:
		if String(m.metric) == metric:
			return true
	return false


static func _peek(kind: String, id: int) -> Dictionary:
	if not Save.missions.has(kind) or not Save.missions[kind] is Dictionary:
		return {}
	var per: Dictionary = Save.missions[kind]
	var rec = per.get(str(id), {})
	return rec if rec is Dictionary else {}


static func _open(kind: String, id: int, slots: int) -> Dictionary:
	if not Save.missions.has(kind) or not Save.missions[kind] is Dictionary:
		Save.missions[kind] = {}
	var per: Dictionary = Save.missions[kind]
	var k := str(id)
	if not per.has(k) or not per[k] is Dictionary:
		per[k] = {"p": [], "c": []}
	var rec: Dictionary = per[k]
	var p := _array(rec.get("p", []))
	var c := _array(rec.get("c", []))
	while p.size() < slots:
		p.append(0)
	while c.size() < slots:
		c.append(0)
	if p.size() > slots:
		p.resize(slots)
	if c.size() > slots:
		c.resize(slots)
	for i in slots:
		p[i] = clampi(_int(p[i]), 0, 1000000000)
		c[i] = 1 if _int(c[i]) != 0 else 0
	rec["p"] = p
	rec["c"] = c
	# Keep the last KEEP periods, never dropping the one open now (as daily_book keeps its attempt records).
	var keep := int(KEEP.get(kind, 0))
	var ids: Array = per.keys()
	ids.sort()
	while ids.size() > keep:
		var drop := 1 if ids[0] == k and ids.size() > 1 else 0
		per.erase(ids[drop])
		ids.remove_at(drop)
	return rec


static func _array(v) -> Array:
	return v if v is Array else []


## Safe integer from a possibly damaged save value (bool, float, numeric string), 0 when unreadable.
static func _int(v) -> int:
	if v is bool:
		return 1 if v else 0
	if v is int:
		return v
	if v is float:
		return 0 if is_nan(v) or is_inf(v) else int(clampf(v, -1000000000.0, 1000000000.0))
	if v is String and v.is_valid_int():
		return clampi(v.to_int(), -1000000000, 1000000000)
	return 0


static func _current_missions(now: int) -> Dictionary:
	var d := day_id(now)
	if d != _cache_day:
		_cache_day = d
		_cache_daily = missions(DAILY, d)
	var w := week_id(now)
	if w != _cache_week:
		_cache_week = w
		_cache_weekly = missions(WEEKLY, w)
	return {DAILY: _cache_daily, WEEKLY: _cache_weekly}


static func _current_id(kind: String) -> int:
	if kind == DAILY:
		return day_id()
	if kind == WEEKLY:
		return week_id()
	return 0


# ---------------- the draw ----------------

static func _daily(day: int) -> Array:
	var tpls := _daily_tpls(day)
	var rng := _rng(day, "daily_reward")
	var sym_rng := _rng(day, "daily_sym")
	var sym: String = Data.SYMBOLS[sym_rng.randi_range(0, Data.SYMBOLS.size() - 1)]
	var out := []
	for level in 3:
		var tpl: String = tpls[level]
		var def: Dictionary = TEMPLATES[tpl]
		var arg := sym if tpl == "SYMBOL" else ""
		var metric := String(def.metric)
		if arg != "":
			metric = "sym_" + arg
		var lo := int(DAILY_REWARDS[level][0])
		var hi := int(DAILY_REWARDS[level][1])
		var reward := lo + 10 * rng.randi_range(0, int((hi - lo) / 10))
		out.append({"tpl": tpl, "metric": metric, "goal": int(def.goals[level]), "reward": reward, "level": level, "arg": arg})
	return out


## Even days draw freely; odd days stay clear of both even neighbours at every difficulty, so no template repeats from the
## day before (or the day after) at the same level, and any date is answered without replaying the calendar.
static func _daily_tpls(day: int) -> Array:
	var ban: Array = [[], [], []]
	if posmod(day, 2) == 1:
		for near_day in [day - 1, day + 1]:
			var near := _even_tpls(near_day)
			for level in 3:
				if not (near[level] in ban[level]):
					ban[level].append(near[level])
	return _draw_tpls(day, ban)


static func _even_tpls(day: int) -> Array:
	return _draw_tpls(day, [[], [], []])


static func _draw_tpls(day: int, ban: Array) -> Array:
	var rng := _rng(day, "daily_pick")
	var out := []
	for level in 3:
		var pool := DAILY_POOL.filter(func(t): return not (t in out) and not (t in ban[level]))
		out.append(pool[rng.randi_range(0, pool.size() - 1)])
	return out


static func _weekly(wday: int) -> Array:
	var week := floori(float(wday) / 7.0)
	var pick_rng := _rng(week, "weekly_pick")
	var chosen: Array = WEEKLY_ALWAYS.duplicate()
	var pool: Array = WEEKLY_POOL.duplicate()
	while chosen.size() < 8 and not pool.is_empty():
		chosen.append(pool.pop_at(pick_rng.randi_range(0, pool.size() - 1)))
	var tpls: Array = WEEKLY_ORDER.filter(func(t): return t in chosen)
	var replacement := ""
	if not Data.JOURNEY_OPEN and "STAGES" in tpls:
		for t in WEEKLY_POOL:
			var cand: String = String(t)
			if cand == "STAGES" or cand in chosen:
				continue
			if cand == "SYMBOL2" and not ("SYMBOL" in chosen):
				continue
			replacement = cand
			break
		if replacement != "":
			var si: int = tpls.find("STAGES")
			tpls[si] = replacement
	var sym_rng := _rng(week, "weekly_sym")
	var syms: Array = []
	var sym_for := {}
	for t in tpls:
		var tname: String = String(t)
		if not (tname == "SYMBOL" or tname == "SYMBOL2") or tname == replacement:
			continue
		var sym_pool: Array = Data.SYMBOLS.filter(func(s): return not (s in syms))
		var picked: String = String(sym_pool[sym_rng.randi_range(0, sym_pool.size() - 1)])
		syms.append(picked)
		sym_for[tname] = picked
	var out := []
	for t in tpls:
		var tname: String = String(t)
		var def: Dictionary = TEMPLATES[tname]
		var arg := ""
		var metric := String(def.metric)
		if tname == "SYMBOL" or tname == "SYMBOL2":
			if sym_for.has(tname):
				arg = String(sym_for[tname])
			else:
				var sym_pool: Array = Data.SYMBOLS.filter(func(s): return not (s in syms))
				arg = String(sym_pool[sym_rng.randi_range(0, sym_pool.size() - 1)])
				syms.append(arg)
			metric = "sym_" + arg
		out.append({"tpl": tname, "metric": metric, "goal": int(def.weekly), "reward": 0, "level": int(def.weight) - 1, "arg": arg})
	# Weekly gold: total 1000 + 100 x randi(1..5), split by each mission's weight in 5-gold units, exact sum.
	var reward_rng := _rng(week, "weekly_reward")
	var total_gold := 1000 + 100 * reward_rng.randi_range(1, 5)
	var units := int(total_gold / 5)
	var weights: Array = []
	var total_w := 0
	for m in out:
		var w := int(TEMPLATES[String(m.tpl)].weight)
		weights.append(w)
		total_w += w
	var base: Array = []
	var rests: Array = []
	var used := 0
	for i in out.size():
		var exact := float(units * int(weights[i])) / float(total_w)
		var u := floori(exact)
		base.append(u)
		rests.append([exact - float(u), i])
		used += u
	for _k in range(units - used):
		var best := 0
		for j in range(1, rests.size()):
			if float(rests[j][0]) > float(rests[best][0]) \
					or (is_equal_approx(float(rests[j][0]), float(rests[best][0])) and int(rests[j][1]) < int(rests[best][1])):
				best = j
		base[int(rests[best][1])] = int(base[int(rests[best][1])]) + 1
		rests[best][0] = -1.0
	for i in out.size():
		out[i]["reward"] = int(base[i]) * 5
	return out


# ---------------- time helpers ----------------

## md5 of the salt and the date: the same date gives the same dice to everyone, and consecutive dates share nothing.
static func _rng(n: int, what: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = ("%s %s %d" % [SALT, what, n]).md5_text().substr(0, 15).hex_to_int()
	return r


static func _weekday(day: int) -> int:
	return posmod(day + 4, 7)       # day 0 was a Thursday


static func _date_id(day: int) -> int:
	var d := Time.get_date_dict_from_unix_time(day * DAY)
	return int(d.year) * 10000 + int(d.month) * 100 + int(d.day)


## Day number (days since 1970-01-01) of a yyyymmdd id.
static func _day_of(id: int) -> int:
	return floori(float(Time.get_unix_time_from_datetime_dict({"year": id / 10000, "month": (id / 100) % 100, "day": id % 100,
		"hour": 0, "minute": 0, "second": 0})) / DAY)
