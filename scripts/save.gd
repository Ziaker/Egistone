extends Node
## Persistent profile (gold, records, relics, lifetime stats, achievements) and the state of the current run.
## Files are written atomically (temp file, then replace) so a crash never leaves half a save.

const CliOpts = preload("res://scripts/util/cli_opts.gd")

signal stats_changed

const VERSION := 2
const INK_FILTER_ID := "ink_papyrus"
const INK_FILTER_CHAIN_REQ := 15

var path := "user://save.json"
var run_path := "user://run.json"
var coins := 0
## Endless-mode shop currency, earned only from coin blocks in free runs (the shop itself comes later).
var shop_coins := 0
var best := 0
var best_daily := 0
var unlocked: Array = []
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
var tutorial_done := false
var daily_last_day := 0
var daily_streak := 0
## Journey: stage id -> best stars (0..3).
var journey := {}
var selected_god := "ra"
var unlocked_filters: Array = []
var active_filter := "none"


func _ready() -> void:
	_reset_fields()
	if CliOpts.has("--fresh"):
		path = "user://test_save.json"
		run_path = "user://test_run.json"
		for p in [path, run_path]:
			if FileAccess.file_exists(p):
				DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	else:
		load_data()
	if CliOpts.has("--unlock-filter"):
		if not (INK_FILTER_ID in unlocked_filters):
			unlocked_filters.append(INK_FILTER_ID)


func _reset_fields() -> void:
	coins = Data.STARTING_COINS
	shop_coins = 0
	unlocked = Data.STARTING_RELICS.duplicate()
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
	tutorial_done = false
	daily_last_day = 0
	daily_streak = 0
	journey = {}
	selected_god = "ra"
	unlocked_filters = []
	active_filter = "none"


func load_data() -> void:
	if not FileAccess.file_exists(path):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(path))
	if not d is Dictionary:
		return
	coins = int(d.get("coins", coins))
	shop_coins = int(d.get("shop_coins", shop_coins))
	best = int(d.get("best", best))
	best_daily = int(d.get("best_daily", best_daily))
	ascension_unlocked = int(d.get("ascension_unlocked", ascension_unlocked))
	ascension = int(d.get("ascension", ascension))
	var u = d.get("unlocked", unlocked)
	if u is Array:
		unlocked = []
		for id in u:
			var nid: String = Data.LEGACY_IDS.get(id, id)
			if not Data.relic(nid).is_empty() and not unlocked.has(nid):
				unlocked.append(nid)
	# Relics added to the starting set after a profile was saved join existing saves too.
	for id in Data.STARTING_RELICS:
		if not unlocked.has(id):
			unlocked.append(id)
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
	tutorial_done = bool(d.get("tutorial_done", int(d.get("version", 1)) < 2 and runs > 0))
	daily_last_day = int(d.get("daily_last_day", 0))
	daily_streak = int(d.get("daily_streak", 0))
	var j = d.get("journey", {})
	if j is Dictionary:
		journey = j
	selected_god = String(d.get("selected_god", "ra"))
	if not (selected_god in Data.ACTIVE_GOD_IDS):
		selected_god = Data.ACTIVE_GOD_IDS[0]
	var uf = d.get("unlocked_filters", [])
	if uf is Array:
		unlocked_filters = []
		for f in uf:
			unlocked_filters.append(String(f))
	active_filter = String(d.get("active_filter", "none"))
	if active_filter != "none" and not has_filter(active_filter):
		active_filter = "none"
	# v1 profiles had no stats: seed the lifetime counters that v1 already tracked
	if int(d.get("version", 1)) < 2:
		stat_max("runs", runs)
		stat_max("score_total", total_score)


func to_dict() -> Dictionary:
	return {"version": VERSION, "coins": coins, "shop_coins": shop_coins, "best": best, "best_daily": best_daily,
		"unlocked": unlocked, "runs": runs, "best_level": best_level, "best_chain": best_chain,
		"total_score": total_score, "history": history, "ascension": ascension,
		"ascension_unlocked": ascension_unlocked, "stats": stats, "achievements": achievements,
		"tutorial_done": tutorial_done, "daily_last_day": daily_last_day, "daily_streak": daily_streak,
		"journey": journey, "selected_god": selected_god,
		"unlocked_filters": unlocked_filters, "active_filter": active_filter}


func has_filter(id: String) -> bool:
	return id in unlocked_filters


func unlock_filter(id: String) -> bool:
	if id == "" or has_filter(id):
		return false
	unlocked_filters.append(id)
	save_data()
	return true


func check_chain_unlocks(chain_level: int) -> bool:
	if chain_level >= INK_FILTER_CHAIN_REQ:
		return unlock_filter(INK_FILTER_ID)
	return false


func set_active_filter(id: String) -> void:
	if id != "none" and not has_filter(id):
		return
	active_filter = id
	save_data()


func save_data() -> void:
	write_atomic(path, JSON.stringify(to_dict()))


## Writes `text` next to `p` and then replaces `p`, so a crash keeps either the old or the new file.
func write_atomic(p: String, text: String) -> void:
	var tmp := p + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		push_error("cannot write " + tmp)
		return
	f.store_string(text)
	f.close()
	replace_file(tmp, p)


func replace_file(tmp: String, p: String) -> void:
	var a := ProjectSettings.globalize_path(tmp)
	var b := ProjectSettings.globalize_path(p)
	if FileAccess.file_exists(p):
		DirAccess.remove_absolute(b)
	DirAccess.rename_absolute(a, b)


# ---------------- lifetime stats ----------------

func stat(key: String) -> int:
	return int(stats.get(key, 0))


func stat_add(key: String, n: int = 1) -> void:
	if n == 0:
		return
	stats[key] = stat(key) + n
	stats_changed.emit()


func stat_max(key: String, v: int) -> void:
	if v > stat(key):
		stats[key] = v
		stats_changed.emit()


## Closes a run: profile stats survive death, unlike the run state.
func record_run(score: int, level: int, god_id: String, chain: int, seed: int, is_daily: bool = false) -> void:
	runs += 1
	best_level = maxi(best_level, level)
	ascension_unlocked = Data.ascension_unlocked(best_level)
	ascension = mini(ascension, ascension_unlocked)
	best_chain = maxi(best_chain, chain)
	total_score += score
	stat_add("runs")
	stat_add("score_total", score)
	if is_daily:
		stat_max("score_best_daily_" + god_id, score)
	else:
		stat_max("score_best_endless_" + god_id, score)
	if not is_daily:
		stat_max("phase_best_%s" % god_id, level)
		if ascension > 0:
			stat_max("ascension_%d_phase" % ascension, level)
	if is_daily:
		best_daily = maxi(best_daily, score)
		stat_add("daily_played")
		var today := int(Data.daily_run().seed)
		var yday := _previous_day(today)
		if daily_last_day == today:
			pass
		elif daily_last_day == yday:
			daily_streak += 1
		else:
			daily_streak = 1
		daily_last_day = today
		stat_max("daily_streak_best", daily_streak)
	history.append({"score": score, "level": level, "god": god_id, "chain": chain,
		"seed": seed, "daily": is_daily})
	if history.size() > 10:
		history = history.slice(history.size() - 10)
	save_data()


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


## A god is free from the start (Ra), after the previous region's Trial, or by reaching its phase in Endless.
func is_god_unlocked(god_id: String) -> bool:
	if best_level >= int(Data.GOD_UNLOCK.get(god_id, 0)):
		return true
	var i := Journey.REGIONS.find(god_id)
	return i > 0 and int(journey.get(Journey.REGIONS[i - 1] + "_trial", 0)) > 0


func _previous_day(yyyymmdd: int) -> int:
	var d := {"year": yyyymmdd / 10000, "month": (yyyymmdd / 100) % 100, "day": yyyymmdd % 100,
		"hour": 12, "minute": 0, "second": 0}
	var t := Time.get_unix_time_from_datetime_dict(d) - 86400
	var p := Time.get_datetime_dict_from_unix_time(t)
	return int(p.year) * 10000 + int(p.month) * 100 + int(p.day)


# ---------------- run state (only to resume after a crash or an interruption) ----------------

func has_run() -> bool:
	return FileAccess.file_exists(run_path)


func save_run(data: Dictionary) -> void:
	write_atomic(run_path, JSON.stringify(data))


func load_run() -> Dictionary:
	if not has_run():
		return {}
	var d = JSON.parse_string(FileAccess.get_file_as_string(run_path))
	return d if d is Dictionary else {}


## Called on death or when the player ends the run on purpose: the run cannot come back afterwards.
func clear_run() -> void:
	if has_run():
		DirAccess.remove_absolute(ProjectSettings.globalize_path(run_path))


## Spins the Altar of Thoth: charges gold, rolls a rarity and unlocks a relic that is still locked.
func spin_altar(rng: RandomNumberGenerator) -> Dictionary:
	if coins < Data.ALTAR_COST:
		return {"ok": false}
	coins -= Data.ALTAR_COST
	stat_add("altar_spins")
	var rarity := Data.roll_rarity(rng)
	var locked := []
	for r in Data.RELICS:
		if r.rarity == rarity and not (r.id in unlocked):
			locked.append(r.id)
	var res := {"ok": true, "rarity": rarity, "repeat": false, "id": ""}
	if locked.is_empty():
		coins += Data.ALTAR_REFUND
		res["repeat"] = true
	else:
		var id: String = locked[rng.randi_range(0, locked.size() - 1)]
		unlocked.append(id)
		res["id"] = id
	save_data()
	return res


## Gold reward (runs, achievements). Counts toward the lifetime gold stat.
func add_gold(n: int) -> void:
	coins += n
	stat_add("gold_total", n)


# ---------------- data management (Settings > Privacy & data) ----------------

const BACKUP_PATH := "user://egistone_backup.json"


func export_backup() -> String:
	write_atomic(BACKUP_PATH, JSON.stringify(to_dict()))
	return ProjectSettings.globalize_path(BACKUP_PATH)


func import_backup() -> bool:
	if not FileAccess.file_exists(BACKUP_PATH):
		return false
	var text := FileAccess.get_file_as_string(BACKUP_PATH)
	if not JSON.parse_string(text) is Dictionary:
		return false
	write_atomic(path, text)
	_reset_fields()
	load_data()
	return true


func reset_progress() -> void:
	clear_run()
	_reset_fields()
	save_data()


func delete_all_local_data() -> void:
	clear_run()
	for p in [path, BACKUP_PATH, Settings.path]:
		if FileAccess.file_exists(p):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(p))
	_reset_fields()
	Settings.reset_to_defaults()
