extends RefCounted
## The daily event (GDD §8.2): one per day, open from noon to noon of the player's own clock, the same for everyone who has
## the same event date. Pure functions of the local time: nothing here reads the profile (scripts/modes/daily_book.gd does).
## An event: {id (yyyymmdd of the day it opens), seed, god, mods [ids of modifiers.gd], boss (god id or ""), points and par
## (boss day only), opens, closes (local unix time)}.

const Modifiers = preload("res://scripts/modes/modifiers.gd")

const DAY := 86400
const OPEN_HOUR := 12
const MOD_ODDS := [60, 30, 10]             # % of the events with 1, 2 and 3 modifiers
const BOSS_WEEKDAY := Time.WEEKDAY_SATURDAY   # the event that opens on this day is the fight of the week
const BOSS_POINTS := [6000, 7000, 8000]    # with 1, 2 and 3 modifiers
const BOSS_LEVEL := 3                      # difficulty of the board in a fight (all six symbols, as in Anubis's Trial)
const BOSS_PAR_BASE := 30.0                # 3 stars within 30 s + 30 s per 1,000 points: 3:30, 4:00 and 4:30
const BOSS_PAR_PER_1000 := 30.0
const STAR_PHASES := [4, 8, 12]

static var forced_now := -1                # tests and captures: pretend it is this local time
static var _mods_cache := {}


## The player's wall clock as unix time (no time zone: 12:00 is noon wherever the player is).
static func now_local() -> int:
	if forced_now >= 0:
		return forced_now
	return int(Time.get_unix_time_from_datetime_dict(Time.get_datetime_dict_from_system()))


static func current() -> Dictionary:
	return event_at(now_local())


static func event_at(unix_local: int) -> Dictionary:
	return _event(floori(float(unix_local - OPEN_HOUR * 3600) / DAY))


## The event that opened on this date (yyyymmdd).
static func for_id(id: int) -> Dictionary:
	return _event(floori(float(Time.get_unix_time_from_datetime_dict({"year": id / 10000, "month": (id / 100) % 100, "day": id % 100,
		"hour": 0, "minute": 0, "second": 0})) / DAY))


static func is_open(id: int, unix_local := -1) -> bool:
	return int(event_at(unix_local if unix_local >= 0 else now_local()).id) == id


static func _event(day: int) -> Dictionary:
	var d := Time.get_date_dict_from_unix_time(day * DAY)
	var id := int(d.year) * 10000 + int(d.month) * 100 + int(d.day)
	var fight := is_boss_day(day)
	var gods: Array = Data.ACTIVE_GOD_IDS.filter(func(g): return not fight or Journey.CURSES.has(Journey.BOSSES.get(g, "")))
	if gods.is_empty():
		gods = Data.ACTIVE_GOD_IDS
		fight = false
	var god: String = gods[_rng(day, "god").randi_range(0, gods.size() - 1)]
	var mods := mods_of(day)
	var ev := {"id": id, "seed": id, "god": god, "mods": mods, "boss": String(Journey.BOSSES[god]) if fight else "",
		"opens": day * DAY + OPEN_HOUR * 3600, "closes": (day + 1) * DAY + OPEN_HOUR * 3600}
	if fight:
		ev["points"] = int(BOSS_POINTS[clampi(mods.size(), 1, 3) - 1])
		ev["par"] = BOSS_PAR_BASE + BOSS_PAR_PER_1000 * ev.points / 1000.0
	return ev


static func is_boss_day(day: int) -> bool:
	return posmod(day + 4, 7) == BOSS_WEEKDAY          # day 0 was a Thursday


## Modifiers of a day. An event never repeats one of the event before it: the even days draw freely and the odd ones draw
## around both neighbours, so any date is answered without replaying the calendar.
static func mods_of(day: int) -> Array:
	if not _mods_cache.has(day):
		var ban := []
		if posmod(day, 2) == 1:
			ban = _draw(day - 1, []) + _draw(day + 1, [])
		_mods_cache[day] = _draw(day, ban)
	return (_mods_cache[day] as Array).duplicate()


## How many modifiers the dice of this day ask for (before the sets that cannot be played are taken out).
static func wanted(rng: RandomNumberGenerator) -> int:
	var roll := rng.randi_range(1, 100)
	var n := 1
	var top := int(MOD_ODDS[0])
	while n < MOD_ODDS.size() and roll > top:
		top += int(MOD_ODDS[n])
		n += 1
	return n


static func _draw(day: int, ban: Array) -> Array:
	var rng := _rng(day, "mods")
	var want := wanted(rng)
	var pool := Modifiers.IDS.filter(func(m): return not (m in ban))
	for n in range(want, 0, -1) + range(want + 1, MOD_ODDS.size() + 1):   # no set of that size can be played: another size
		var sets := _sets(pool, n).filter(func(s): return Modifiers.can_join(s, is_boss_day(day)))
		if not sets.is_empty():
			return sets[rng.randi_range(0, sets.size() - 1)]
	return []


static func _sets(pool: Array, n: int, from := 0) -> Array:
	if n == 0:
		return [[]]
	var out := []
	for i in range(from, pool.size()):
		for rest in _sets(pool, n - 1, i + 1):
			out.append([pool[i]] + rest)
	return out


## md5 of the date: neighbour days share nothing (consecutive seeds of the same generator start alike).
static func _rng(day: int, what: String) -> RandomNumberGenerator:
	var r := RandomNumberGenerator.new()
	r.seed = ("egistone %s %d" % [what, day]).md5_text().substr(0, 15).hex_to_int()
	return r


# ---------------- stars ----------------

static func stars_for_phase(phase: int) -> int:
	return STAR_PHASES.filter(func(p): return phase >= p).size()


## The fight of a boss day in the shape of a Journey stage: the goal card, the par rule and the texts are the same.
static func fight_stage(ev: Dictionary) -> Dictionary:
	return {"id": "daily_boss", "region": "", "god": ev.god, "index": 0, "level": BOSS_LEVEL,
		"goal": {"type": "boss", "boss": ev.boss, "target": int(ev.points)}, "par": float(ev.par)}


## What each star asks, already translated.
static func star_texts(ev: Dictionary) -> Array:
	if String(ev.boss) != "":
		return Journey.star_texts(fight_stage(ev))
	return STAR_PHASES.map(func(p): return String(TranslationServer.translate("EVENT_STAR_PHASE")) % str(p))


## "5 h 20 min", "20 min": whole minutes, never zero.
static func span(seconds: int) -> String:
	var m := maxi(1, ceili(seconds / 60.0))
	if m < 60:
		return "%d min" % m
	return "%d h" % (m / 60) if m % 60 == 0 else "%d h %d min" % [m / 60, m % 60]


static func closes_in(ev: Dictionary) -> String:
	return span(int(ev.closes) - now_local())
