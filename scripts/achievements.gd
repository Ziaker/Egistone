extends Node
## The 926 achievements of the 1.0 release (creator's target: 888, then 936 with Horus, 2026-12-23; the 10 of the Altar
## leave on 2026-12-26; 400 of them came on 2026-12-22 with the daily event, the bosses, the shop, the new blocks and the
## cosmetics). 144 belong to the three gods that cannot be played yet.
## Generated from families × tiers (docs/settings-and-app-basics.md §5). Each one reads a lifetime stat from Save.stats
## (or a value computed from the profile, see value()); unlocking credits gold at once and emits `unlocked`.
## Texts: ACH_<FAMILY>_NAME / ACH_<FAMILY>_DESC with format args; an arg starting with "@" is a translation key.

signal unlocked(def: Dictionary)

const TOTAL := 926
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
const STARS := [2, 4, 6, 8, 10, 12]
const SCALES := [10, 30, 75, 150, 300, 500, 750, 1000, 1500, 2200, 3200, 4500, 6000, 8000, 11000, 15000]
const RELICS_DISTINCT := [3, 6, 9, 12, 15, 17, 19, 21, 23, 25]
const RELICS_PICKED := [10, 25, 45, 75, 110, 150, 200, 270, 350, 450, 600, 800, 1050, 1400, 1900, 2600]
const PHASES := [4, 6, 8, 10, 13, 16, 19, 23, 27, 32]
const STREAK := [3, 5, 7, 10, 14, 21, 30, 45, 60, 90, 130, 180]
const DAILY_PLAYED := [5, 12, 25, 45, 70, 100, 140, 190, 250, 330, 430, 550]
const RUNS := [5, 12, 25, 45, 70, 100, 140, 190, 250, 320, 400, 500, 620, 760, 920, 1100, 1350, 1650, 2050, 2500]
const GOLD := [250, 600, 1200, 2200, 3800, 6000, 9000, 13000, 18000, 25000, 34000, 46000, 62000, 82000, 108000,
	140000, 180000, 230000, 290000, 360000]
const ASC_PHASES := [5, 8, 11, 14]
const REGIONS := ["ra", "anubis", "duat"]
## The Duat is a single stage (3 stars at most): its star achievements are 1, 2 and 3 stars (creator, 2026-12-21).
const STARS_DUAT := [1, 2, 3]
const JOURNEY_STAGES := 9

## ---- The 400 of 2026-12-22 ----
## Tiers follow how fast each counter grows in a run of about 12 minutes that reaches phase 8: some 50 sand blocks, 18 red
## mummies, 12 radiant stones, 10 coins, 6 rocks, 5 seals, 4 inks, 3 metals, 200 matches, 6 casts of each spell. The first
## tier comes within the first sessions and the last one after months.
const PLAYED_GODS := ["ra", "anubis"]        # the list the 936 were counted with
const BLOCKS_OFTEN := [10, 40, 100, 200, 350, 550, 800, 1200, 1800, 2600]
const BLOCKS_RARE := [5, 12, 28, 55, 95, 150, 230, 340, 500, 750]
## Kinds of block -> [stat, tiers]. The rocks count the ones broken by hand (the scales cracked open have their own family).
const BLOCKS := {
	"sand": ["blocks_sand", [30, 100, 250, 500, 900, 1500, 2300, 3400, 5000, 7500]],
	"mummy": ["blocks_mummy", [15, 50, 120, 240, 420, 650, 1000, 1500, 2200, 3200]],
	"radiant": ["blocks_radiant", BLOCKS_OFTEN], "coin": ["blocks_coin", BLOCKS_OFTEN],
	"scale": ["rocks_broken", [10, 25, 60, 120, 200, 320, 500, 750, 1100, 1600]],
	"chameleon": ["blocks_chameleon", BLOCKS_RARE], "seal": ["blocks_seal", BLOCKS_RARE], "ink": ["blocks_ink", BLOCKS_RARE],
	"metal": ["blocks_metal", BLOCKS_RARE], "wild": ["blocks_wild", BLOCKS_RARE],
	"mummyblue": ["blocks_mummyblue", [2, 10, 30, 75, 150]],
}
const SPELLS := ["line_cut", "sun_beam", "divine_light", "light_burst", "mummy_path", "linen_wrap", "ankh_return", "duat_flames"]
const SPELL_CASTS := [5, 20, 50, 100, 180, 300, 450, 700, 1000, 1500]
const DRAWINGS := [5, 20, 50, 100, 180, 300, 450, 700, 1000, 1500]
const SEQUENCE := [4, 5, 6, 7, 8, 9, 10, 12, 15]
const MATCHES := [250, 600, 1200, 2200, 3600, 5500, 8000, 11500, 16000, 22000, 30000, 42000]
const MODES := ["endless", "journey", "daily"]
const CHAIN_MODE := [3, 4, 5, 6, 7, 8]
const BOSS_WINS := [1, 3, 6, 12, 20, 35, 55, 80]
const BOSS_GOD := [1, 5, 12, 25, 45, 70]
const BOSS_ENDLESS := [1, 3, 6, 10, 18, 30]
const BOSS_CLEAN := [1, 3, 8, 15, 30, 50]
const DAILY_STARS := [3, 9, 20, 40, 70, 110, 160, 220, 300, 400]
const DAILY_PERFECT := [5, 15, 30, 60, 100]
const DAILY_BOSS := [1, 3, 6, 12, 20, 30]
const MODIFIERS := 15
const SHOP := [2, 6, 15, 30, 50, 80, 120, 170, 240]
const SHOP_CARDS := ["chisel", "rainbow", "eclipse", "vessel", "ink", "offering", "ra_blessing", "radiant_heart", "isis_echo",
	"blacksmith", "spell_level"]
const CURIOSITIES := [5, 12, 22, 34, 48, 102]
const TRANSITIONS := [2, 3, 4]
const BASES := [2, 3, 4, 7]
const SYNERGY_IDS := ["rhythm_of_the_nile", "royal_treasure", "divine_fury"]
const SYNERGIES := [3, 8, 20, 40, 70]
const CURSES := ["red_crown_of_set", "restless_sands"]
const CURSED_PHASES := [5, 8, 10, 12, 15]
const DEEP_PHASES := [1, 3, 10, 25, 50, 100, 180]
const KNOWN := [8, 14, 20, 26, 32, 38, 44]
const ASC_DEEP := [17, 20]
const HOURS := [2, 5, 10, 20, 40, 75, 120, 200]

var defs: Array = []
var _by_id := {}
var _by_stat := {}               # stat -> its achievements, lowest target first
var _pending := false


func _ready() -> void:
	_build()
	Save.stats_changed.connect(_queue_check)
	if Save.ach_rev < Save.ACH_REV:
		_queue_check()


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
	if not _by_stat.has(stat):
		_by_stat[stat] = []
	_by_stat[stat].append(d)


func _god_arg(g: String) -> String:
	return "@GOD_%s_NAME" % g.to_upper()


func _build() -> void:
	defs.clear()
	_by_id.clear()
	_by_stat.clear()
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
	for rg in REGIONS:
		var tiers: Array = STARS_DUAT if rg == "duat" else STARS
		for i in tiers.size():
			_add("stars", "stars_%s_%d" % [rg, i + 1], "journey_stars_" + rg, tiers[i], i + 1,
				["@REGION_%s" % rg.to_upper(), ROMAN[i]], [tiers[i], "@REGION_%s" % rg.to_upper()],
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
	for a in Data.ASCENSION_MAX:
		for i in ASC_PHASES.size():
			_add("ascension", "ascension_%d_%d" % [a + 1, ASC_PHASES[i]], "ascension_%d_phase" % (a + 1),
				ASC_PHASES[i], a * 4 + i + 1, [a + 1, ROMAN[i]], [ASC_PHASES[i], a + 1], {"mode": "endless"})
	_build_new()
	for st in _by_stat:
		_by_stat[st].sort_custom(func(x, y): return int(x.target) < int(y.target))


## A family with one stat: the name takes `lead` and the Roman level, the description takes the target and `tail`.
func _tiers(family: String, stat: String, targets: Array, lead: Array = [], tail: Array = [], extra: Dictionary = {},
		key := "") -> void:
	for i in targets.size():
		_add(family, "%s%s_%d" % [family, "" if key == "" else "_" + key, i + 1], stat, targets[i], i + 1,
			lead + [ROMAN[i]], [targets[i]] + tail, extra)


## A single deed with its own stat.
func _deed(family: String, key: String, stat: String, tier: int, args: Array, extra: Dictionary = {}) -> void:
	_add(family, "%s_%s" % [family, key], stat, 1, tier, args, args, extra)


func _build_new() -> void:
	for sp in BLOCKS:
		_tiers("blocks", BLOCKS[sp][0], BLOCKS[sp][1], ["@ACH_BLOCK_%s" % sp.to_upper()], ["@ACH_BLOCKS_OF_%s" % sp.to_upper()], {}, sp)
	for id in SPELLS:
		var spell := "@SPELL_%s_NAME" % id.to_upper()
		for i in SPELL_CASTS.size():
			_add("spell", "spell_%s_%d" % [id, i + 1], "spell_cast_" + id, SPELL_CASTS[i], i + 1, [spell, ROMAN[i]],
				[spell, SPELL_CASTS[i]], {"god": "ra" if SPELLS.find(id) < 4 else "anubis"})
	_tiers("drawings", "drawings_perfect", DRAWINGS)
	_tiers("sequence", "seq_best", SEQUENCE)
	_tiers("matches", "matches", MATCHES)
	for m in MODES:
		_tiers("chain_mode", "chain_mode_" + m, CHAIN_MODE, ["@ACH_MODE_" + m.to_upper()], ["@ACH_IN_" + m.to_upper()], {"mode": m}, m)
	_tiers("boss", "boss_wins", BOSS_WINS)
	for g in PLAYED_GODS:
		_tiers("boss_god", "boss_wins_" + g, BOSS_GOD, [_god_arg(g)], [_god_arg(g)], {}, g)
	_tiers("boss_endless", "boss_wins_endless", BOSS_ENDLESS, [], [], {"mode": "endless"})
	_tiers("boss_clean", "boss_wins_clean", BOSS_CLEAN)
	for i in 3:
		_add("daily_star", "daily_star_%d" % (i + 1), "daily_star_%d" % (i + 1), 1, i + 1, [ROMAN[i]],
			["@ACH_N_STARS_%d" % (i + 1)], {"mode": "daily"})
	_tiers("daily_stars", "daily_stars", DAILY_STARS, [], [], {"mode": "daily"})
	_tiers("daily_perfect", "daily_star_3", DAILY_PERFECT, [], [], {"mode": "daily"})
	_tiers("daily_boss", "daily_boss_wins", DAILY_BOSS, [], [], {"mode": "daily"})
	for i in MODIFIERS:
		_deed("modifier", str(i + 1), "mod_won_%d" % (i + 1), 3, ["@MOD_%d_NAME" % (i + 1)], {"mode": "daily"})
	_tiers("shop_visits", "shop_visits", SHOP, [], [], {"mode": "endless"})
	_tiers("shop_bought", "shop_bought", SHOP, [], [], {"mode": "endless"})
	for id in SHOP_CARDS:
		_deed("shop_card", id, "shop_card_" + id, 2, ["@ACH_CARD_" + id.to_upper()], {"mode": "endless"})
	_tiers("curiosities", "curiosities_read", CURIOSITIES)
	_tiers("transitions", "transitions_owned", TRANSITIONS)
	_tiers("bases", "bases_owned", BASES)
	for id in SYNERGY_IDS:
		_deed("synergy", id, "synergy_" + id, 3, ["@SYNERGY_" + id.to_upper()])
	_tiers("synergies", "synergies_made", SYNERGIES)
	for id in CURSES:
		var relic := "@RELIC_%s_NAME" % id.to_upper()
		_tiers("cursed", "cursed_phase_" + id, CURSED_PHASES, [relic], [relic], {"mode": "endless"}, id)
	for g in PLAYED_GODS:
		_tiers("deep", "phases_deep_" + g, DEEP_PHASES, [_god_arg(g)], [_god_arg(g)], {"god": g, "mode": "endless"}, g)
	for a in Data.ASCENSION_MAX:
		for i in ASC_DEEP.size():
			_add("ascension_deep", "ascension_deep_%d_%d" % [a + 1, ASC_DEEP[i]], "ascension_%d_phase" % (a + 1), ASC_DEEP[i],
				a * 2 + i + 11, [a + 1, ROMAN[i]], [ASC_DEEP[i], a + 1], {"mode": "endless"})
	_tiers("known", "known", KNOWN)
	for i in HOURS.size():
		_add("hours", "hours_%d" % (i + 1), "time_played", int(HOURS[i]) * 3600, i + 1, [ROMAN[i]], [HOURS[i]])


func get_def(id: String) -> Dictionary:
	return _by_id.get(id, {})


## Current value of a stat; some are computed from the rest of the profile.
func value(stat: String) -> int:
	match stat:
		"relics_distinct":
			return _count_stats("relic_seen_")
		"known":   # relics, spells and kinds of block the player has met
			return _count_stats("relic_seen_") + _count_stats("spell_cast_") + _count_stats("blocks_")
		"curiosities_read":
			return Save.seen_curiosities.size()
		"transitions_owned":
			return Save.unlocked_transitions.size()
		"bases_owned":
			return Save.unlocked_bases.size()
	return Save.stat(stat)


## Whether the player can meet this achievement today: those of a god nobody can play yet wait, out of the list, the filters and
## the counters, until the god enters Data.ACTIVE_GOD_IDS; the Journey deeds (stars per region and stages cleared) wait the
## same way while Data.JOURNEY_OPEN is false. One already earned always shows.
func available(d: Dictionary) -> bool:
	if is_unlocked(d.id):
		return true
	if _journey_deed(d) and not Data.JOURNEY_OPEN:
		return false
	return String(d.god) == "" or String(d.god) in Data.ACTIVE_GOD_IDS


## Achievements of the Journey (stars per region and stages cleared), hidden while the Journey is closed.
func _journey_deed(d: Dictionary) -> bool:
	return String(d.mode) == "journey" and (String(d.family) == "stars" or String(d.family) == "stages")


func available_defs() -> Array:
	return defs.filter(available)


## How many stats of a group are above zero.
func _count_stats(prefix: String) -> int:
	var n := 0
	for k in Save.stats:
		if String(k).begins_with(prefix) and int(Save.stats[k]) > 0:
			n += 1
	return n


func is_unlocked(id: String) -> bool:
	return Save.achievements.has(id)


func progress(d: Dictionary) -> float:
	return clampf(float(value(d.stat)) / float(maxi(1, d.target)), 0.0, 1.0)


## The `n` locked achievements closest to done, one per stat (its next level), best first.
func closest(n: int) -> Array:
	var out := []
	for st in _by_stat:
		var v := value(st)
		if v <= 0:
			continue
		for d in _by_stat[st]:
			if not d.hidden and not is_unlocked(d.id) and available(d):
				out.append([clampf(float(v) / float(maxi(1, d.target)), 0.0, 1.0), d])
				break
	out.sort_custom(func(a, b): return a[0] > b[0])
	return out.slice(0, n).map(func(x): return x[1])


func unlocked_count() -> int:
	return defs.filter(func(d): return is_unlocked(d.id)).size()   # old saves also hold ids that left the game


func _fmt_args(args: Array) -> Array:
	var out := []
	for a in args:
		if a is String and a.begins_with("@"):
			var key: String = a.substr(1)
			var s := tr(key)
			out.append(s if s != key else tr("ACH_" + key))   # the names of the modifiers belong to the daily event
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


## Unlocks everything whose target is met. Returns the newly unlocked defs. It runs after every match, so only the next
## level of each stat is looked at.
func check() -> Array:
	_pending = false
	if Save.lesson != null:   # the first lesson is not a feat (scripts/modes/tutorial.gd)
		return []
	var quiet: bool = Save.ach_rev < Save.ACH_REV
	if quiet:
		_catch_up()
	var news := []
	for st in _by_stat:
		var v := value(st)
		if v <= 0:
			continue
		for d in _by_stat[st]:
			if v < int(d.target):
				break
			if Save.achievements.has(d.id) or not available(d):
				continue
			Save.achievements[d.id] = int(Time.get_unix_time_from_system())
			Save.add_gold(int(d.reward))
			news.append(d)
	if quiet:
		if not news.is_empty():
			Save.ach_rev = 0          # the gold just paid may open more of them: they are part of the same catching up
			return news + check()
		Save.save_data()
		return news
	if not news.is_empty():
		Save.save_data()
		for d in news:
			unlocked.emit(d)
	return news


## A profile older than the 888: the new counters start from what the profile already tells. It happens once, and what it
## unlocks is paid without announcements (the list and the gold show it).
func _catch_up() -> void:
	Save.ach_rev = Save.ACH_REV
	Save.stat_max("blocks_coin", Save.stat("coin_blocks"))
	Save.stat_max("blocks_scale", Save.stat("rocks_broken") + Save.stat("scales_cracked"))
	for g in PLAYED_GODS:
		Save.stat_max("phases_deep_" + g, Save.stat("phase_best_" + g) - 8)
	for h in Save.history:   # the last runs say in which mode their chain was made
		if h is Dictionary and String(h.get("mode", "")) != "journey":
			Save.stat_max("chain_mode_" + ("daily" if bool(h.get("daily", false)) else "endless"), int(h.get("chain", 0)))


## Stat keys the game itself must increment (tests check each one appears in the game scripts).
func stat_prefixes() -> Array:
	return ["score_best_endless_", "score_best_daily_", "score_total", "chain_best_", "combo_best_",
		"cleared_", "journey_stars_", "journey_stages", "scales_cracked", "relic_seen_",
		"relics_picked", "phase_best_", "daily_streak_best", "daily_played", "\"runs\"", "gold_total",
		"ascension_", "\"blocks_\"", "rocks_broken", "\"spell_cast_\"", "\"drawings_perfect\"", "\"seq_best\"",
		"\"matches\"", "\"chain_mode_\"", "\"boss_wins_endless\"", "\"boss_wins_clean\"", "\"synergies_made\"", "\"synergy_\"",
		"\"cursed_phase_\"", "\"phases_deep_\""]


## Stat keys written by the parts of the game that are built beside this one: who writes each.
const PROMISED := {"boss_wins": "boss", "boss_wins_": "boss", "daily_star_": "daily event", "daily_stars": "daily event",
	"daily_boss_wins": "daily event", "mod_won_": "daily event", "shop_visits": "shop", "shop_bought": "shop",
	"shop_card_": "shop", "time_played": "profile", "blocks_chameleon": "chameleon block"}
