extends Node
## 870 achievements (was 888; Anubis zeroed on 2026-12-19 removed its item and power entries), generated from families × tiers (docs/settings-and-app-basics.md §5).
## Each one reads a lifetime stat from Save.stats; unlocking credits gold at once and emits `unlocked`.
## Texts: ACH_<FAMILY>_NAME / ACH_<FAMILY>_DESC with format args; an arg starting with "@" is a translation key.

signal unlocked(def: Dictionary)

const TOTAL := 870
const ROMAN := ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII", "XIII", "XIV",
	"XV", "XVI", "XVII", "XVIII", "XIX", "XX", "XXI", "XXII", "XXIII", "XXIV", "XXV", "XXVI", "XXVII",
	"XXVIII", "XXIX", "XXX", "XXXI", "XXXII", "XXXIII"]

## Targets rebalanced on 2026-12-19 (creator: achievements were unlocking too fast, "any little thing" gave one):
## first tiers no longer trigger on the first run / first item / first power; every family starts a few sessions in.
const SCORE_BEST := [1500, 3000, 5000, 8000, 12000, 17000, 24000, 33000, 45000, 60000, 80000, 110000]
const SCORE_TOTAL := [8000, 18000, 35000, 60000, 100000, 150000, 220000, 310000, 430000, 580000, 780000,
	1050000, 1400000, 1850000, 2400000, 3100000, 4000000, 5100000, 6500000, 8200000, 10500000, 13500000,
	17000000, 22000000]
const CHAIN := [3, 4, 5, 6, 7, 8, 9, 10]
const COMBO := [6, 8, 10, 12, 15, 18]
const CLEARED := [100, 250, 500, 900, 1400, 2000, 2800, 3800, 5000, 6500, 8500, 11000]
const ITEM_TIERS := [5, 20, 60, 150]
const POWER_TIERS := [3, 10, 25, 50, 90, 150]
const STARS := [2, 4, 6, 8, 10, 12]
const SCALES := [10, 30, 75, 150, 300, 500, 750, 1000, 1500, 2200, 3200, 4500, 6000, 8000, 11000, 15000]
const RELICS_DISTINCT := [3, 6, 9, 12, 15, 17, 19, 21, 24, 28]
const RELICS_PICKED := [10, 25, 45, 75, 110, 150, 200, 270, 350, 450, 600, 800, 1050, 1400, 1900, 2600]
const PHASES := [4, 6, 8, 10, 13, 16, 19, 23, 27, 32]
const STREAK := [3, 5, 7, 10, 14, 21, 30, 45, 60, 90, 130, 180]
const DAILY_PLAYED := [5, 12, 25, 45, 70, 100, 140, 190, 250, 330, 430, 550]
const RUNS := [5, 12, 25, 45, 70, 100, 140, 190, 250, 320, 400, 500, 620, 760, 920, 1100, 1350, 1650, 2050, 2500]
const GOLD := [250, 600, 1200, 2200, 3800, 6000, 9000, 13000, 18000, 25000, 34000, 46000, 62000, 82000, 108000,
	140000, 180000, 230000, 290000, 360000]
const ALTAR := [5, 12, 25, 45, 70, 100, 140, 190, 260, 350]
const ASC_PHASES := [5, 8, 11, 14]
## Secret families: one per god each, plus one global (48 + 1 = 49).
const SECRET_FAMILIES := ["danger_chain", "empty_board", "pacifist", "collector", "phoenix", "scale_breaker"]
const REGIONS := ["ra", "isis", "anubis", "horus", "thoth", "sekhmet", "set", "bastet", "duat"]
const JOURNEY_STAGES := 33

var defs: Array = []
var _by_id := {}
var _pending := false


func _ready() -> void:
	_build()
	Save.stats_changed.connect(_queue_check)


func _add(family: String, id: String, stat: String, target: int, tier: int, name_args: Array,
		desc_args: Array, extra: Dictionary = {}) -> void:
	var reward := 10 + 5 * tier
	if extra.get("hidden", false):
		reward = 50
	var d := {"id": id, "family": family, "stat": stat, "target": target, "tier": tier,
		"name_key": "ACH_%s_NAME" % family.to_upper(), "name_args": name_args,
		"desc_key": "ACH_%s_DESC" % family.to_upper(), "desc_args": desc_args,
		"reward": reward, "hidden": false, "god": "", "mode": "", "region": ""}
	d.merge(extra, true)
	defs.append(d)
	_by_id[id] = d


func _god_arg(g: String) -> String:
	return "@GOD_%s_NAME" % g.to_upper()


func _build() -> void:
	defs.clear()
	_by_id.clear()
	for mode in ["endless", "daily"]:
		for g in Data.GOD_IDS:
			for i in SCORE_BEST.size():
				_add("score_" + mode, "score_%s_%s_%d" % [mode, g, i + 1], "score_best_%s_%s" % [mode, g],
					SCORE_BEST[i], i + 1, [_god_arg(g), ROMAN[i]], [SCORE_BEST[i], _god_arg(g)],
					{"god": g, "mode": mode})
	for i in SCORE_TOTAL.size():
		_add("score_total", "score_total_%d" % (i + 1), "score_total", SCORE_TOTAL[i], i + 1, [ROMAN[i]],
			[SCORE_TOTAL[i]])
	for g in Data.GOD_IDS:
		for i in CHAIN.size():
			_add("chain", "chain_%s_%d" % [g, CHAIN[i]], "chain_best_" + g, CHAIN[i], i + 1,
				[_god_arg(g), ROMAN[i]], [CHAIN[i], _god_arg(g)], {"god": g})
		for i in COMBO.size():
			_add("combo", "combo_%s_%d" % [g, COMBO[i]], "combo_best_" + g, COMBO[i], i + 1,
				[_god_arg(g), ROMAN[i]], [COMBO[i], _god_arg(g)], {"god": g})
	for s in Data.SYMBOLS:
		for i in CLEARED.size():
			_add("cleared", "cleared_%s_%d" % [s, i + 1], "cleared_" + s, CLEARED[i], i + 1,
				["@SYMBOL_" + s.to_upper(), ROMAN[i]], [CLEARED[i], "@SYMBOL_" + s.to_upper()])
	for g in Data.GOD_IDS:
		for it in Data.ITEMS[g]:
			for i in ITEM_TIERS.size():
				_add("item", "item_%s_%d" % [it.id, i + 1], "item_" + it.id, ITEM_TIERS[i], i + 1,
					["@ITEM_%s_NAME" % it.id.to_upper(), ROMAN[i]],
					["@ITEM_%s_NAME" % it.id.to_upper(), ITEM_TIERS[i]], {"god": g})
	for g in Data.GOD_IDS:
		if not Data.has_power(g):
			continue
		for i in POWER_TIERS.size():
			_add("power", "power_%s_%d" % [g, i + 1], "power_" + g, POWER_TIERS[i], i + 1,
				[_god_arg(g), ROMAN[i]], [_god_arg(g), POWER_TIERS[i]], {"god": g})
	for rg in REGIONS:
		for i in STARS.size():
			_add("stars", "stars_%s_%d" % [rg, i + 1], "journey_stars_" + rg, STARS[i], i + 1,
				["@REGION_%s" % rg.to_upper(), ROMAN[i]], [STARS[i], "@REGION_%s" % rg.to_upper()],
				{"region": rg, "mode": "journey"})
	for i in JOURNEY_STAGES:
		_add("stages", "stages_%d" % (i + 1), "journey_stages", i + 1, mini(i + 1, 12), [ROMAN[i]], [i + 1],
			{"mode": "journey"})
	for i in SCALES.size():
		_add("scales", "scales_%d" % (i + 1), "scales_cracked", SCALES[i], i + 1, [ROMAN[i]], [SCALES[i]])
	for i in RELICS_DISTINCT.size():
		_add("relics_distinct", "relics_distinct_%d" % (i + 1), "relics_distinct", RELICS_DISTINCT[i], i + 1,
			[ROMAN[i]], [RELICS_DISTINCT[i]])
	for i in RELICS_PICKED.size():
		_add("relics_picked", "relics_picked_%d" % (i + 1), "relics_picked", RELICS_PICKED[i], i + 1,
			[ROMAN[i]], [RELICS_PICKED[i]])
	for g in Data.GOD_IDS:
		for i in PHASES.size():
			_add("phase", "phase_%s_%d" % [g, PHASES[i]], "phase_best_" + g, PHASES[i], i + 1,
				[_god_arg(g), ROMAN[i]], [PHASES[i], _god_arg(g)], {"god": g, "mode": "endless"})
	for i in STREAK.size():
		_add("streak", "streak_%d" % STREAK[i], "daily_streak_best", STREAK[i], i + 1, [ROMAN[i]], [STREAK[i]],
			{"mode": "daily"})
	for i in DAILY_PLAYED.size():
		_add("daily_played", "daily_played_%d" % (i + 1), "daily_played", DAILY_PLAYED[i], i + 1, [ROMAN[i]],
			[DAILY_PLAYED[i]], {"mode": "daily"})
	for i in RUNS.size():
		_add("runs", "runs_%d" % (i + 1), "runs", RUNS[i], i + 1, [ROMAN[i]], [RUNS[i]])
	for i in GOLD.size():
		_add("gold", "gold_%d" % (i + 1), "gold_total", GOLD[i], i + 1, [ROMAN[i]], [GOLD[i]])
	for i in ALTAR.size():
		_add("altar", "altar_%d" % (i + 1), "altar_spins", ALTAR[i], i + 1, [ROMAN[i]], [ALTAR[i]])
	for a in Data.ASCENSION_MAX:
		for i in ASC_PHASES.size():
			_add("ascension", "ascension_%d_%d" % [a + 1, ASC_PHASES[i]], "ascension_%d_phase" % (a + 1),
				ASC_PHASES[i], a * 4 + i + 1, [a + 1, ROMAN[i]], [ASC_PHASES[i], a + 1], {"mode": "endless"})
	for fam in SECRET_FAMILIES:
		for g in Data.GOD_IDS:
			_add("secret_" + fam, "secret_%s_%s" % [fam, g], "secret_%s_%s" % [fam, g], 1, 1,
				[_god_arg(g)], [_god_arg(g)], {"hidden": true, "god": g})
	_add("secret_midnight", "secret_midnight", "secret_midnight", 1, 1, [], [], {"hidden": true})


func get_def(id: String) -> Dictionary:
	return _by_id.get(id, {})


## Current value of a stat; some are computed from others.
func value(stat: String) -> int:
	if stat == "relics_distinct":
		var n := 0
		for k in Save.stats:
			if String(k).begins_with("relic_seen_"):
				n += 1
		return n
	return Save.stat(stat)


func is_unlocked(id: String) -> bool:
	return Save.achievements.has(id)


func progress(d: Dictionary) -> float:
	return clampf(float(value(d.stat)) / float(maxi(1, d.target)), 0.0, 1.0)


func unlocked_count() -> int:
	return Save.achievements.size()


func _fmt_args(args: Array) -> Array:
	var out := []
	for a in args:
		if a is String and a.begins_with("@"):
			out.append(tr(a.substr(1)))
		elif a is int and a >= 1000:
			out.append(group_digits(a))
		else:
			out.append(a)
	return out


func title(d: Dictionary) -> String:
	if d.hidden and not is_unlocked(d.id):
		return "???"
	return tr(d.name_key) % _fmt_args(d.name_args)


func description(d: Dictionary) -> String:
	if d.hidden and not is_unlocked(d.id):
		return tr("ACH_HIDDEN_DESC")
	var key: String = d.desc_key
	if int(d.target) == 1 and tr(key + "_ONE") != key + "_ONE":
		key += "_ONE"
	var args := _fmt_args(d.desc_args)
	if key.ends_with("_ONE"):
		args = args.filter(func(a): return not (a is int and a == 1))
	return tr(key) % args


## 1234567 -> "1,234,567" (English) / "1.234.567" (Portuguese).
func group_digits(n: int) -> String:
	var s := str(absi(n))
	var sep := "." if Locale.current.begins_with("pt") else ","
	var out := ""
	while s.length() > 3:
		out = sep + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


func _queue_check() -> void:
	if not _pending:
		_pending = true
		check.call_deferred()


## Unlocks everything whose target is met. Returns the newly unlocked defs.
func check() -> Array:
	_pending = false
	var news := []
	for d in defs:
		if Save.achievements.has(d.id):
			continue
		if value(d.stat) >= int(d.target):
			Save.achievements[d.id] = int(Time.get_unix_time_from_system())
			Save.add_gold(int(d.reward))
			news.append(d)
	if not news.is_empty():
		Save.save_data()
		for d in news:
			unlocked.emit(d)
	return news


## Stat keys the game itself must increment (tests check each one appears in the game scripts).
func stat_prefixes() -> Array:
	return ["score_best_endless_", "score_best_daily_", "score_total", "chain_best_", "combo_best_",
		"cleared_", "item_", "power_", "journey_stars_", "journey_stages", "scales_cracked", "relic_seen_",
		"relics_picked", "phase_best_", "daily_streak_best", "daily_played", "\"runs\"", "gold_total",
		"altar_spins", "ascension_", "secret_"]
