extends RefCounted
## What the player did in each daily event (GDD §8.2): attempts used, attempts won with ads, best stars and best result.
## Kept in Save.daily_events (event id -> {used, ads, stars, best, time}) for the last KEEP events, so setting the clock back
## gives no new attempts. Written to disk at every change.

const DailyEvent = preload("res://scripts/modes/daily_event.gd")

const FREE_ATTEMPTS := 3
const KEEP := 10


static func record(id: int) -> Dictionary:
	return Save.daily_events.get(str(id), {})


static func _open_record(id: int) -> Dictionary:
	var k := str(id)
	if not Save.daily_events.has(k):
		Save.daily_events[k] = {}
		var ids: Array = Save.daily_events.keys()
		ids.sort()
		while ids.size() > KEEP:
			var evict: String = String(ids[1] if ids[0] == k else ids[0])
			Save.daily_events.erase(evict)
			ids.erase(evict)
	return Save.daily_events[k]


# ---------------- attempts ----------------

static func left(id: int) -> int:
	var r := record(id)
	return maxi(0, FREE_ATTEMPTS + int(r.get("ads", 0)) - int(r.get("used", 0)))


static func spend(id: int) -> bool:
	if left(id) <= 0:
		return false
	var r := _open_record(id)
	r["used"] = int(r.get("used", 0)) + 1
	Save.save_data()
	return true


## The reward of one ad.
static func add_attempt(id: int) -> void:
	var r := _open_record(id)
	r["ads"] = int(r.get("ads", 0)) + 1
	Save.save_data()


# ---------------- results ----------------

static func stars(id: int) -> int:
	return int(record(id).get("stars", 0))


static func best(id: int) -> int:
	return int(record(id).get("best", 0))


## Fastest win of a boss day, 0 = none.
static func best_time(id: int) -> float:
	return float(record(id).get("time", 0.0))


## Stars reached in a run, paid at once; only the ones above the best of the event count. Returns how many are new.
static func award(ev: Dictionary, n: int, seconds := 0.0) -> int:
	var id := int(ev.id)
	var had := stars(id)
	var r := _open_record(id)
	if seconds > 0.0 and (best_time(id) <= 0.0 or seconds < best_time(id)):
		r["time"] = seconds
	if n > had:
		r["stars"] = n
		for k in range(had + 1, n + 1):
			Save.stat_add("daily_star_%d" % k)
		Save.stat_add("daily_stars", n - had)
		if had == 0:                       # the event is won: once, with the modifiers it had
			for m in ev.mods:
				Save.stat_add("mod_won_%d" % int(m))
			if String(ev.boss) != "":
				Save.stat_add("daily_boss_wins")
	Save.save_data()
	return maxi(0, n - had)


## Consecutive events up to this one or the one before it; an older streak is over.
static func streak(ev: Dictionary) -> int:
	return Save.daily_streak if Save.daily_last_day >= Save._previous_day(int(ev.id)) else 0


# ---------------- the suspended run ----------------

## Event of a saved run: 0 for a free run, -1 for one of the old daily (its event does not exist any more).
static func event_of(run: Dictionary) -> int:
	if not bool(run.get("daily", false)):
		return 0
	var e = run.get("event", {})
	return int(e.get("id", -1)) if e is Dictionary else -1


## The event of a saved daily run, {} for any other (the old daily included).
static func event_in(run: Dictionary) -> Dictionary:
	var id := event_of(run)
	return DailyEvent.for_id(id) if id > 0 else {}


## Its event has closed. An event later than the open one has not: the clock went back (a trip to the west crosses noon the
## other way), and the run waits, or goes on, as before.
static func is_expired(run: Dictionary) -> bool:
	return event_of(run) != 0 and event_of(run) < int(DailyEvent.current().id)


## The suspended run of this event, {} when there is none.
static func suspended(ev: Dictionary) -> Dictionary:
	var run: Dictionary = Save.read_json(Save.run_path)
	return run if not run.is_empty() and event_of(run) == int(ev.id) else {}


## A suspended run whose event has closed ends there and is paid once, like any run closed from its file.
static func close_expired() -> bool:
	var run: Dictionary = Save.read_json(Save.run_path)
	if run.is_empty() or not is_expired(run):
		return false
	Save.close_suspended(false)
	return true
