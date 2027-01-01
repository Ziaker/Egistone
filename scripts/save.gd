extends Node
## Persistent profile (gold, records, relics, lifetime stats, achievements) and the state of the current run.
## Files are written atomically (temp file, then replace) so a crash never leaves half a save.

const Cli = preload("res://scripts/util/cli.gd")
signal stats_changed
signal mission_done(kind: String, index: int)

const VERSION := 4
## Revision of the achievements list: an older profile is caught up once, silently (Achievements.check).
const ACH_REV := 888
const INK_FILTER_ID := "ink_papyrus"
const INK_FILTER_CHAIN_REQ := 15

var path := "user://save.json"
var run_path := "user://run.json"
## Live modes (--live / --autoplay / --live-ws=...): the autoplay never reaches the disk. Set once from Cli.
var read_only := false
var coins := 0
## Endless-mode shop currency, earned only from coin blocks in free runs and spent at the Feira do Nilo.
var shop_coins := 0
## Last step of the fair in the current free run, in the same file as the purse: {uid, rev, banked, data}
## (scripts/modes/shop_effects.gd).
var shop_ledger := {}
var best := 0
var best_daily := 0
var ascension := 0
var ascension_unlocked := 0
var runs := 0
var best_level := 0
var best_chain := 1
var total_score := 0
var history: Array = []
## Lifetime counters read by the achievements (see achievements.gd for every key).
var stats := {}
## Achievement id -> unix time of the unlock.
var achievements := {}
var ach_rev := ACH_REV
var tutorial_done := false
var lesson: Object = null         # the first lesson while it is played: no stat, gold, record or run is written
var daily_last_day := 0
var daily_streak := 0
## Daily event id -> attempts and best results (scripts/modes/daily_book.gd).
var daily_events := {}
## Missions: daily and weekly records by period id (scripts/modes/missions.gd).
var missions := {}
## Journey: stage id -> best stars (0..3).
var journey := {}
var selected_god := "ra"
var unlocked_filters: Array = []
var active_filter := "none"
var unlocked_transitions: Array = ["desert"]
var active_transition := "desert"
var seen_curiosities: Array = []
const BASE_IDS := ["desert", "nilo", "lotus", "basalto", "terra_vermelha", "cais", "obsidiana"]
const BASE_UNLOCK_COST := 5000
var unlocked_bases: Array = ["desert"]
var base_mode := "all_random"     # "all_random" (every owned one) | "enabled_random" | "fixed"
var fixed_base := "desert"
var enabled_bases: Array = ["desert"]
const PILLAR_IDS := ["rock", "papiro", "pilone", "djed", "nilometro", "naos", "canopos", "anubis", "ra"]
const PILLAR_UNLOCK_COST := 2000
var unlocked_pillars: Array = ["rock"]
var unlocked_gods: Array = []
const MODIFIER_COINS := ["troca", "escolha", "acrescimo"]
const EXPANSION_GIFT_GOLD := 1000
# Paid Khepri expansion owned
var expansion := false
# Modifier coins held, id -> units
var modifier_coins := {}


func _ready() -> void:
	read_only = Cli.live_mode()
	_reset_fields()
	if "--fresh" in Cli.user_args():
		path = "user://test_save.json"
		run_path = "user://test_run.json"
		for p in [path, run_path, stage_run_path()]:
			remove_file(p)
	else:
		load_data()
	if "--unlock-filter" in Cli.user_args():
		if not (INK_FILTER_ID in unlocked_filters):
			unlocked_filters.append(INK_FILTER_ID)


func _reset_fields() -> void:
	coins = Data.STARTING_COINS
	shop_coins = 0
	shop_ledger = {}
	best = 0
	best_daily = 0
	ascension = 0
	ascension_unlocked = 0
	runs = 0
	best_level = 0
	best_chain = 1
	total_score = 0
	history = []
	stats = {}
	achievements = {}
	ach_rev = ACH_REV
	tutorial_done = false
	daily_last_day = 0
	daily_streak = 0
	daily_events = {}
	missions = {}
	journey = {}
	selected_god = "ra"
	unlocked_filters = []
	active_filter = "none"
	unlocked_transitions = ["desert"]
	active_transition = "desert"
	seen_curiosities = []
	unlocked_bases = ["desert"]
	base_mode = "all_random"
	fixed_base = "desert"
	enabled_bases = ["desert"]
	unlocked_pillars = ["rock"]
	unlocked_gods = []
	expansion = false
	modifier_coins = {}


func load_data() -> void:
	var d := read_json(path)
	if d.is_empty():
		return
	coins = int(d.get("coins", coins))
	shop_coins = int(d.get("shop_coins", shop_coins))
	var led = d.get("shop_ledger", {})
	shop_ledger = led if led is Dictionary else {}
	best = int(d.get("best", best))
	best_daily = int(d.get("best_daily", best_daily))
	ascension_unlocked = int(d.get("ascension_unlocked", ascension_unlocked))
	ascension = int(d.get("ascension", ascension))
	runs = int(d.get("runs", runs))
	best_level = int(d.get("best_level", best_level))
	best_chain = maxi(1, int(d.get("best_chain", best_chain)))
	total_score = int(d.get("total_score", total_score))
	var h = d.get("history", history)
	if h is Array:
		history = h
	var s = d.get("stats", {})
	if s is Dictionary:
		stats = s
	var a = d.get("achievements", {})
	if a is Dictionary:
		achievements = a
	ach_rev = int(d.get("ach_rev", 0))
	tutorial_done = bool(d.get("tutorial_done", int(d.get("version", 1)) < 2 and runs > 0))
	daily_last_day = int(d.get("daily_last_day", 0))
	daily_streak = int(d.get("daily_streak", 0))
	var de = d.get("daily_events", {})
	if de is Dictionary:
		daily_events = de
	missions = _clean_missions(d.get("missions", {}))
	var j = d.get("journey", {})
	if j is Dictionary:
		journey = j
	selected_god = String(d.get("selected_god", "ra"))
	var uf = d.get("unlocked_filters", [])
	if uf is Array:
		unlocked_filters = []
		for f in uf:
			unlocked_filters.append(String(f))
	active_filter = String(d.get("active_filter", "none"))
	if active_filter != "none" and not has_filter(active_filter):
		active_filter = "none"
	var ut = d.get("unlocked_transitions", ["desert"])
	if ut is Array:
		unlocked_transitions = ["desert"]
		for t in ut:
			var tid := String(t)
			if not (tid in unlocked_transitions):
				unlocked_transitions.append(tid)
	active_transition = String(d.get("active_transition", "desert"))
	if not has_transition(active_transition):
		active_transition = "desert"
	var sc = d.get("seen_curiosities", [])
	if sc is Array:
		seen_curiosities = []
		for cid in sc:
			var cs := String(cid)
			if cs != "" and not (cs in seen_curiosities):
				seen_curiosities.append(cs)
	var ub = d.get("unlocked_bases", ["desert"])
	if ub is Array:
		unlocked_bases = ["desert"]
		for b in ub:
			var bid := String(b)
			if bid in BASE_IDS and not (bid in unlocked_bases):
				unlocked_bases.append(bid)
	var bm := String(d.get("base_mode", "all_random"))
	base_mode = bm if bm in ["all_random", "enabled_random", "fixed"] else "all_random"
	fixed_base = String(d.get("fixed_base", "desert"))
	if not has_base(fixed_base):
		fixed_base = "desert"
	var eb = d.get("enabled_bases", ["desert"])
	if eb is Array:
		enabled_bases = []
		for b in eb:
			var bid := String(b)
			if has_base(bid) and not (bid in enabled_bases):
				enabled_bases.append(bid)
		if enabled_bases.is_empty():
			enabled_bases = ["desert"]
	var up = d.get("unlocked_pillars", ["rock"])
	if up is Array:
		unlocked_pillars = ["rock"]
		for pid in up:
			var ps := String(pid)
			if ps in PILLAR_IDS and not (ps in unlocked_pillars):
				unlocked_pillars.append(ps)
	unlocked_gods = []
	var ug = d.get("unlocked_gods", [])
	if ug is Array:
		for gid in ug:
			if not (gid is String):
				continue
			var gs: String = String(gid)
			if Data.GOD_PRICE.has(gs) and not (gs in unlocked_gods):
				unlocked_gods.append(gs)
	# Khepri expansion gift: real bool true only, plus known modifier coins
	var exp_v: Variant = d.get("expansion")
	expansion = typeof(exp_v) == TYPE_BOOL and exp_v == true
	modifier_coins = {}
	var mc_v: Variant = d.get("modifier_coins")
	if typeof(mc_v) == TYPE_DICTIONARY:
		for id in MODIFIER_COINS:
			var units: int = clampi(_safe_int(mc_v.get(id, 0)), 0, 1000000000)
			if units > 0:
				modifier_coins[id] = units
	# v1 profiles had no stats: seed the lifetime counters that v1 already tracked
	if int(d.get("version", 1)) < 2:
		stat_max("runs", runs)
		stat_max("score_total", total_score)
	# v2 profiles come from the 33-stage Journey: the new Ra + Anubis + Duat Journey starts from zero (creator, 2026-12-21)
	if int(d.get("version", 1)) < 3:
		migrate_journey_v3()
	# profiles from before the gods were bought with gold keep what the old rule had opened for them (creator, 2026-12-31)
	if int(d.get("version", 1)) < 4:
		migrate_gods_v4()
	if not (selected_god in Data.ACTIVE_GOD_IDS) or not is_god_unlocked(selected_god):
		selected_god = Data.ACTIVE_GOD_IDS[0]
	_seed_statistics()


## Journey rework (Ra + Anubis + Duat, 9 stages; creator, 2026-12-21): the stars saved from the old map are zeroed,
## the Journey achievements (stars per region, stages cleared) are recalculated and the old god unlocks are left to
## the v4 migration. Gold already paid for them is kept.
func migrate_journey_v3() -> void:
	journey = {}
	for k in stats.keys():
		if String(k).begins_with("journey_stars_") or String(k) == "journey_stages":
			stats.erase(k)
	for id in achievements.keys():
		if String(id).begins_with("stars_") or String(id).begins_with("stages_"):
			achievements.erase(id)
	save_data()


## Gods bought with gold (creator, 2026-12-31): a profile from an older version keeps every god of GOD_PRICE that the
## OLD rule (phase reached in Endless or the previous region's Trial won) had opened for it. Runs once, after the v3
## migration, and is written to disk.
func migrate_gods_v4() -> void:
	for gid in Data.GOD_PRICE:
		var id := String(gid)
		if _old_god_rule(id) and not (id in unlocked_gods):
			unlocked_gods.append(id)
	save_data()


## The OLD unlock rule, kept only for the save migration: free from the start (GOD_UNLOCK 0), the previous region's
## Trial won, or the god's phase reached in Endless.
func _old_god_rule(god_id: String) -> bool:
	if best_level >= int(Data.GOD_UNLOCK.get(god_id, 0)):
		return true
	var i := Journey.REGIONS.find(god_id)
	return i > 0 and int(journey.get(Journey.REGIONS[i - 1] + "_trial", 0)) > 0


## Best phase ever reached in Endless, with any god.
func best_endless_phase() -> int:
	var n := 0
	for g in Data.GOD_IDS:
		n = maxi(n, stat("phase_best_" + g))
	return n


## What the profile already tells about the past, for the counters added on 2026-12-22 (Ascension, statistics). Each sum
## holds by itself from then on, so doing it at every load changes nothing. The time played before that day is not known.
func _seed_statistics() -> void:
	ascension_unlocked = maxi(ascension_unlocked, Data.ascension_unlocked(best_endless_phase()))
	ascension = clampi(ascension, 0, ascension_unlocked)
	if not stats.has("runs_endless"):
		stat_max("runs_endless", runs - stat("daily_played"))
	if not stats.has("runs_journey"):
		stat_max("runs_journey", stat("runs") - runs)
	if not stats.has("gold_spent") and stats.has("gold_total"):
		stat_max("gold_spent", Data.STARTING_COINS + stat("gold_total") - coins)


## Hostile or damaged profile fields: never crash, drop what cannot be read and clamp what is out of range.
func _safe_int(v) -> int:
	if v is bool:
		return 1 if v else 0
	if v is int:
		return v
	if v is float:
		return 0 if is_nan(v) or is_inf(v) else int(clampf(v, -1000000000.0, 1000000000.0))
	if v is String:
		if v.is_valid_int():
			return clampi(v.to_int(), -1000000000, 1000000000)
		if v.is_valid_float():
			var f: float = v.to_float()
			return 0 if is_nan(f) or is_inf(f) else int(clampf(f, -1000000000.0, 1000000000.0))
	return 0


## Missions from disk: daily/weekly records, numeric ids and p/c arrays of the right size, plus the starter claims;
## extra slots padded, negative or unreadable progress clamped to zero, claimed is 0 or 1.
func _clean_missions(raw) -> Dictionary:
	if not raw is Dictionary:
		return {}
	var out := {}
	for kind in ["daily", "weekly"]:
		if not raw.has(kind):
			continue
		var per = raw[kind]
		if not per is Dictionary:
			out[kind] = {}
			continue
		var slots := 3 if kind == "daily" else 8
		var clean := {}
		for k in per:
			var ks := String(k)
			if not ks.is_valid_int() or ks.to_int() <= 0:
				continue
			var rec = per[k]
			if not rec is Dictionary:
				continue
			var p: Array = []
			var c: Array = []
			var rp = rec.get("p", [])
			var rc = rec.get("c", [])
			for i in slots:
				var pv = rp[i] if rp is Array and i < rp.size() else 0
				p.append(clampi(_safe_int(pv), 0, 1000000000))
				var cv = rc[i] if rc is Array and i < rc.size() else 0
				c.append(clampi(_safe_int(cv), 0, 1))
			clean[ks] = {"p": p, "c": c}
		out[kind] = clean
	if raw.has("first"):
		var known: Array = []
		for step in load("res://scripts/modes/missions.gd").FIRST_STEPS:
			known.append(String(step.id))
		var fc: Array = []
		var ff = raw["first"]
		if ff is Dictionary:
			var fclaims = ff.get("c", [])
			if fclaims is Array:
				for v in fclaims:
					if v is String and v != "" and (v in known) and not (v in fc):
						fc.append(v)
		out["first"] = {"c": fc}
	return out


func to_dict() -> Dictionary:
	return {"version": VERSION, "coins": coins, "shop_coins": shop_coins, "shop_ledger": shop_ledger, "best": best, "best_daily": best_daily,
		"runs": runs, "best_level": best_level, "best_chain": best_chain,
		"total_score": total_score, "history": history, "ascension": ascension,
		"ascension_unlocked": ascension_unlocked, "stats": stats, "achievements": achievements, "ach_rev": ach_rev,
		"tutorial_done": tutorial_done, "daily_last_day": daily_last_day, "daily_streak": daily_streak,
		"daily_events": daily_events, "missions": missions,
		"journey": journey, "selected_god": selected_god,
		"unlocked_filters": unlocked_filters, "active_filter": active_filter,
		"unlocked_transitions": unlocked_transitions, "active_transition": active_transition,
		"seen_curiosities": seen_curiosities,
		"unlocked_bases": unlocked_bases, "base_mode": base_mode,
		"fixed_base": fixed_base, "enabled_bases": enabled_bases,
		"unlocked_pillars": unlocked_pillars, "unlocked_gods": unlocked_gods,
		"expansion": expansion, "modifier_coins": modifier_coins}


func has_filter(id: String) -> bool:
	return id in unlocked_filters


func unlock_filter(id: String) -> bool:
	if id == "" or has_filter(id):
		return false
	unlocked_filters.append(id)
	save_data()
	return true


func check_chain_unlocks(chain_level: int) -> bool:
	if lesson == null and chain_level >= INK_FILTER_CHAIN_REQ:
		return unlock_filter(INK_FILTER_ID)
	return false


func set_active_filter(id: String) -> void:
	if id != "none" and not has_filter(id):
		return
	active_filter = id
	save_data()


func has_transition(id: String) -> bool:
	return id == "desert" or (id in unlocked_transitions)


func buy_transition(id: String, cost: int) -> bool:
	if has_transition(id) or coins < cost:
		return false
	coins -= cost
	stat_add("gold_spent", cost)
	unlocked_transitions.append(id)
	active_transition = id
	save_data()
	stats_changed.emit()
	return true


func set_active_transition(id: String) -> void:
	if not has_transition(id):
		return
	active_transition = id
	save_data()


func mark_curiosity_seen(id: String) -> void:
	if id == "" or (id in seen_curiosities):
		return
	seen_curiosities.append(id)
	save_data()


func has_base(id: String) -> bool:
	return id == "desert" or (id in unlocked_bases)


func has_pillar(id: String) -> bool:
	return id == "rock" or (id in unlocked_pillars)


func buy_pillar(id: String, cost: int = PILLAR_UNLOCK_COST) -> bool:
	if not (id in PILLAR_IDS) or has_pillar(id) or coins < cost:
		return false
	coins -= cost
	stat_add("gold_spent", cost)
	unlocked_pillars.append(id)
	save_data()
	stats_changed.emit()
	return true


## Buys a god with gold (creator, 2026-12-31): Anubis 1000, Set 5000; Ra is free. Not while the first lesson is played.
func buy_god(id: String) -> bool:
	if not Data.GOD_PRICE.has(id) or is_god_unlocked(id) or lesson != null:
		return false
	var cost: int = int(Data.GOD_PRICE[id])
	if coins < cost:
		return false
	coins -= cost
	stat_add("gold_spent", cost)
	unlocked_gods.append(id)
	save_data()
	stats_changed.emit()
	return true


## Units held of a modifier coin, 0 when none.
func modifier_coin(id: String) -> int:
	return int(modifier_coins.get(id, 0))


## Pays the paid expansion gift once; the store calls it when the purchase is
## confirmed (creator 2027-01-01). Returns false if the expansion is already owned.
func grant_expansion() -> bool:
	if expansion:
		return false
	expansion = true
	for id in MODIFIER_COINS:
		modifier_coins[id] = int(modifier_coins.get(id, 0)) + 1
	coins += EXPANSION_GIFT_GOLD
	stat_add("gold_total", EXPANSION_GIFT_GOLD)
	save_data()
	stats_changed.emit()
	return true


func buy_base(id: String, cost: int = BASE_UNLOCK_COST) -> bool:
	if not (id in BASE_IDS) or has_base(id) or coins < cost:
		return false
	coins -= cost
	stat_add("gold_spent", cost)
	unlocked_bases.append(id)
	if not (id in enabled_bases):
		enabled_bases.append(id)
	save_data()
	stats_changed.emit()
	return true


func set_base_mode(mode: String) -> void:
	if not (mode in ["all_random", "enabled_random", "fixed"]):
		return
	base_mode = mode
	save_data()


func set_fixed_base(id: String) -> void:
	if not has_base(id):
		return
	fixed_base = id
	base_mode = "fixed"
	save_data()


func toggle_enabled_base(id: String, on: bool) -> void:
	if not has_base(id):
		return
	if on:
		if not (id in enabled_bases):
			enabled_bases.append(id)
	else:
		if enabled_bases.size() > 1 and (id in enabled_bases):
			enabled_bases.erase(id)
	save_data()


## Picks the 3D base surface for any run (Endless, Journey, Boss Fight, and Daily/modifier events).
## Every draw is among owned bases only: a locked one is never lent.
func pick_run_base(rng: RandomNumberGenerator = null) -> String:
	if base_mode == "fixed" and has_base(fixed_base):
		return fixed_base
	var pool: Array = []
	if base_mode == "enabled_random":
		for bid in enabled_bases:
			if has_base(String(bid)):
				pool.append(String(bid))
		if pool.is_empty():
			pool = ["desert"]
	else:
		pool = BASE_IDS.filter(func(bid: String): return has_base(bid))
	if rng != null:
		return String(pool[rng.randi_range(0, pool.size() - 1)])
	var r := RandomNumberGenerator.new()
	r.randomize()
	return String(pool[r.randi_range(0, pool.size() - 1)])


func save_data() -> void:
	write_atomic(path, JSON.stringify(to_dict()))


## Writes `text` next to `p` and then replaces `p`. At every instant at least one complete copy exists: `p`, the new
## file (`.tmp`) or the previous one (`.bak`); candidates() is the order in which they are read back.
func write_atomic(p: String, text: String) -> void:
	if read_only:
		return
	var tmp := p + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("cannot write " + tmp)
		return
	f.store_string(text)
	f.flush()
	var err := f.get_error()
	f.close()
	if err != OK:   # full disk: the previous file stays in use
		push_error("cannot write %s (error %d)" % [tmp, err])
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		return
	replace_file(tmp, p)


func replace_file(tmp: String, p: String) -> void:
	if read_only:
		return
	var a := ProjectSettings.globalize_path(tmp)
	var b := ProjectSettings.globalize_path(p)
	var old := ProjectSettings.globalize_path(p + ".bak")
	if FileAccess.file_exists(p):
		if FileAccess.file_exists(p + ".bak"):
			DirAccess.remove_absolute(old)
		DirAccess.rename_absolute(b, old)
	var err := DirAccess.rename_absolute(a, b)
	if err != OK:
		push_error("cannot replace %s (error %d)" % [p, err])


## A file and its safety copies, in reading order.
func candidates(p: String) -> Array:
	return [p, p + ".tmp", p + ".bak"].filter(func(c: String): return FileAccess.file_exists(c))


## First complete copy of a JSON save; {} when there is none.
func read_json(p: String) -> Dictionary:
	for c in candidates(p):
		var j := JSON.new()
		if j.parse(FileAccess.get_file_as_string(c)) == OK and j.data is Dictionary and not (j.data as Dictionary).is_empty():
			return j.data
	return {}


func remove_file(p: String) -> void:
	if read_only:
		return
	for c in candidates(p):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(c))


# ---------------- lifetime stats ----------------

func stat(key: String) -> int:
	return int(stats.get(key, 0))


func stat_add(key: String, n: int = 1) -> void:
	if n == 0 or lesson != null:
		return
	stats[key] = stat(key) + n
	stats_changed.emit()


func stat_max(key: String, v: int) -> void:
	if v > stat(key) and lesson == null:
		stats[key] = v
		stats_changed.emit()


## Closes a run: profile stats survive death, unlike the run state. `run`: what only the Ascension and the statistics need
## (asc: its level; dur: its seconds; secs: the ones not counted yet; gold: what it paid; rid: its number in the history).
func record_run(score: int, level: int, god_id: String, chain: int, seed: int, is_daily: bool = false, run: Dictionary = {}) -> void:
	if lesson != null:
		return
	var fight: bool = is_daily and seed > 20000000 and bool(run.get("fight", true)) \
		and String(load("res://scripts/modes/daily_event.gd").for_id(seed).boss) != ""
	if fight:
		level = 1   # the fight of the week starts at the level of its board: no phase was reached
	runs += 1
	if not is_daily:
		best_level = maxi(best_level, level)   # it opens the free god: the event lends its own
		ascension_unlocked = maxi(ascension_unlocked, Data.ascension_unlocked(level))
	best_chain = maxi(best_chain, chain)
	total_score += score
	stat_add("runs")
	stat_add("score_total", score)
	if is_daily:
		stat_max("score_best_daily_" + god_id, score)
		stat_max("phase_best_daily_" + god_id, level)
	else:
		stat_max("score_best_endless_" + god_id, score)
	if not is_daily:
		stat_max("phase_best_%s" % god_id, level)
		stat_add("runs_endless")
		if int(run.get("asc", 0)) > 0:
			stat_max("ascension_%d_phase" % int(run.asc), level)
	if is_daily:
		best_daily = maxi(best_daily, score)
		if daily_events.has(str(seed)):
			daily_events[str(seed)]["best"] = maxi(int(daily_events[str(seed)].get("best", 0)), score)
		stat_add("daily_played")
		# the day the daily was started (its seed), not the day it ended: a suspended one may end on another day
		var today := int(Data.daily_run().seed)
		if seed > 20000000:
			today = seed
		var yday := _previous_day(today)
		if daily_last_day >= today:
			today = daily_last_day
		elif daily_last_day == yday:
			daily_streak += 1
		else:
			daily_streak = 1
		daily_last_day = today
		stat_max("daily_streak_best", daily_streak)
	_log_run({"score": score, "level": level, "god": god_id, "chain": chain, "seed": seed, "daily": is_daily,
		"mode": "daily" if is_daily else "endless", "fight": fight}, run)
	save_data()


## A Journey stage that ended, won (`stars`) or lost (0). `again`: the same run ending a second time (continue with an ad).
func record_stage(stage_id: String, stars: int, score: int, level: int, god_id: String, chain: int, seed: int, run: Dictionary, again := false) -> void:
	if not again:
		stat_add("runs")
		stat_add("runs_journey")
	_log_run({"score": score, "level": level, "god": god_id, "chain": chain, "seed": seed, "daily": false,
		"mode": "journey", "stage": stage_id, "stars": stars}, run)
	if stars > 0:
		load("res://scripts/modes/missions.gd").report("stages", 1, "journey")
	save_data()


const HISTORY_MAX := 10


## The last runs, oldest first. A run that is already in the list leaves its old entry for the new one.
func _log_run(entry: Dictionary, run: Dictionary) -> void:
	stat_add("time_played", maxi(0, int(run.get("secs", 0))))
	entry.merge({"t": int(Time.get_unix_time_from_system()), "dur": int(run.get("dur", 0)), "asc": int(run.get("asc", 0)),
		"gold": int(run.get("gold", 0)), "rid": int(run.get("rid", 0)), "stage": "", "stars": 0})
	if int(entry.rid) != 0:
		history = history.filter(func(h): return int(h.get("rid", 0)) != int(entry.rid))
	history.append(entry)
	if history.size() > HISTORY_MAX:
		history = history.slice(history.size() - HISTORY_MAX)


## Keeps the best stars of a Journey stage and updates the journey stats.
func journey_record(stage_id: String, stars: int) -> bool:
	var improved := stars > int(journey.get(stage_id, 0))
	if improved:
		journey[stage_id] = stars
	var per_region := {}
	var cleared := 0
	for st in Journey.stages():
		var n := int(journey.get(st.id, 0))
		per_region[st.region] = int(per_region.get(st.region, 0)) + n
		if n > 0:
			cleared += 1
	for rg in per_region:
		stat_max("journey_stars_" + rg, per_region[rg])
	stat_max("journey_stages", cleared)
	save_data()
	return improved


## A god is free from the start (Ra), bought with gold (GOD_PRICE) or kept from an old profile (unlocked_gods). The
## OLD phase/Trial rule survives only in the v4 migration (_old_god_rule).
func is_god_unlocked(god_id: String) -> bool:
	if not Data.GOD_PRICE.has(god_id) and int(Data.GOD_UNLOCK.get(god_id, 0)) == 0:
		return true
	return god_id in unlocked_gods


func _previous_day(yyyymmdd: int) -> int:
	var d := {"year": yyyymmdd / 10000, "month": (yyyymmdd / 100) % 100, "day": yyyymmdd % 100,
		"hour": 12, "minute": 0, "second": 0}
	var t := Time.get_unix_time_from_datetime_dict(d) - 86400
	var p := Time.get_datetime_dict_from_unix_time(t)
	return int(p.year) * 10000 + int(p.month) * 100 + int(p.day)


# ---------------- run state (to resume after quitting, a crash or an interruption) ----------------

## The Journey stage in progress has its own file, so it never replaces a suspended free run (creator, 2026-12-21).
func stage_run_path() -> String:
	return run_path.get_basename() + "_stage.json"


func has_run() -> bool:
	return not load_run().is_empty()


func save_run(data: Dictionary) -> void:
	if lesson != null:
		return
	write_atomic(stage_run_path() if String(data.get("stage", "")) != "" else run_path, JSON.stringify(data))


## The most recent run in progress, free or Journey stage; {} when there is none. While the Journey is closed the suspended
## stage stays on the disk, untouched, for when the campaign returns.
func load_run() -> Dictionary:
	var free_run := read_json(run_path)
	if not Data.JOURNEY_OPEN:
		return free_run
	var stage_run := read_json(stage_run_path())
	if not stage_run.is_empty() and Journey.stage(String(stage_run.get("stage", ""))).is_empty():
		stage_run = {}   # a stage that no longer exists
	if stage_run.is_empty():
		return free_run
	if free_run.is_empty() or float(stage_run.get("saved_at", 0.0)) >= float(free_run.get("saved_at", 0.0)):
		return stage_run
	return free_run


## Called when a run really ends: it cannot come back afterwards.
func clear_run(is_stage: bool = false) -> void:
	if lesson != null:
		return
	remove_file(stage_run_path() if is_stage else run_path)


## Another run of the same kind starts while one is suspended: the suspended one ends there and is paid once, with
## the same sums as game_3d.gd _finalize_run(). A suspended stage ends as a stage that was not cleared; while the Journey
## is closed it stays on the disk, untouched.
func close_suspended(is_stage: bool) -> void:
	if read_only or (is_stage and not Data.JOURNEY_OPEN):
		return
	var d := read_json(stage_run_path() if is_stage else run_path)
	if d.is_empty():
		return
	clear_run(is_stage)
	var ct: Dictionary = d.get("counters", {})
	var secs := float(ct.get("run_time", 0.0))
	var run := {"asc": int(d.get("ascension", 0)), "dur": int(secs), "secs": int(secs - float(ct.get("time_logged", 0.0))),
		"rid": int(d.get("run_id", 0))}
	if is_stage:
		record_stage(String(d.get("stage", "")), 0, int(d.get("score", 0)), int(d.get("phase", 1)), String(d.get("god", "ra")),
			int(ct.get("chain_peak", 1)), int(d.get("board_seed", 0)), run, bool(ct.get("ad_continue_used", false)))
		Achievements.check()
		return
	var score := int(d.get("score", 0))
	var phase := int(d.get("phase", 1))
	var is_daily := bool(d.get("daily", false))
	# coins the fair already banked in this run are in the purse
	var fair: Dictionary = d.get("shop", {})
	var banked := int(fair.get("banked", 0))
	if int(shop_ledger.get("uid", -1)) == int(fair.get("uid", 0)):
		banked = maxi(banked, int(shop_ledger.get("banked", 0)))
	var fight: Dictionary = load("res://scripts/modes/daily_book.gd").event_in(d)
	var is_fight: bool = String(fight.get("boss", "")) != ""   # as in a Journey stage, its coins are gold
	run.fight = is_fight                                       # a Saturday run of the old daily was not one
	if not is_fight:
		shop_coins += maxi(0, int(ct.get("run_coins", 0)) - banked)
	run.gold = Data.ascension_gold(int(floor((score / 150.0 + phase * 2) * (1.0 + _coin_mult(d.get("relics", []))))) \
		+ int(ct.get("chain_gold", 0)) + int(ct.get("tile_gold", 0)), int(run.asc))
	if is_fight:
		run.gold = int(run.gold) + int(ct.get("run_coins", 0))
	add_gold(int(run.gold))
	if not is_daily:
		best = maxi(best, score)
	record_run(score, phase, String(d.get("god", "ra")), int(ct.get("chain_peak", 1)), int(d.get("board_seed", 0)), is_daily, run)
	Achievements.check()


func _coin_mult(relics: Array) -> float:
	var m := 0.0
	for id in relics:
		m += float(Data.relic(String(id)).get("mods", {}).get("coin_mult", 0.0))
	for syn in Data.SYNERGIES:
		if syn.ids.all(func(id): return id in relics):
			m += float(syn.mods.get("coin_mult", 0.0))
	return m


func clear_all_runs() -> void:
	clear_run()
	clear_run(true)


## Gold reward (runs, achievements). Counts toward the lifetime gold stat.
func add_gold(n: int) -> void:
	if lesson != null:
		return
	coins += n
	stat_add("gold_total", n)


# ---------------- data management (Settings > Privacy & data) ----------------

const BACKUP_PATH := "user://egistone_backup.json"


func export_backup() -> String:
	write_atomic(BACKUP_PATH, JSON.stringify(to_dict()))
	return ProjectSettings.globalize_path(BACKUP_PATH)


func import_backup() -> bool:
	var d := read_json(BACKUP_PATH)
	if d.is_empty():
		return false
	write_atomic(path, JSON.stringify(d))
	_reset_fields()
	load_data()
	return true


func reset_progress() -> void:
	clear_all_runs()
	_reset_fields()
	save_data()


func delete_all_local_data() -> void:
	clear_all_runs()
	for p in [path, BACKUP_PATH, Settings.path]:
		remove_file(p)
	_reset_fields()
	Settings.reset_to_defaults()
