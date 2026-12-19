class_name Journey
extends RefCounted
## Journey mode (GDD §6): 8 regions (one per god) + the Duat. Each region has 3 stages and 1 Trial
## (Apep attacks); the Duat is the finale, the Belly of Apep. 33 stages in all, 1–3 stars each.
## Completing a region's Trial frees the next god.

const REGIONS := ["ra", "isis", "anubis", "horus", "thoth", "sekhmet", "set", "bastet"]
const STAGES_PER_REGION := 4


## Every stage, in order. A stage: id, region, god, index (1..4, 4 = Trial), level (difficulty), goal.
## Goal types: score (target), symbol (symbol index, count), chains (count of x2+ chains),
## survive (seconds, with Apep attacking; stars from scales cracked).
static func stages() -> Array:
	var out := []
	for i in REGIONS.size():
		var g: String = REGIONS[i]
		out.append({"id": "%s_1" % g, "region": g, "god": g, "index": 1, "level": 1 + i,
			"goal": {"type": "score", "target": 1500 + 700 * i}, "par": 90.0})
		out.append({"id": "%s_2" % g, "region": g, "god": g, "index": 2, "level": 1 + i,
			"goal": {"type": "symbol", "symbol": i % 6, "count": 15 + 3 * i}, "par": 100.0})
		out.append({"id": "%s_3" % g, "region": g, "god": g, "index": 3, "level": 2 + i,
			"goal": {"type": "chains", "count": 3 + i / 2}, "par": 120.0})
		out.append({"id": "%s_trial" % g, "region": g, "god": g, "index": 4, "level": 2 + i,
			"goal": {"type": "survive", "seconds": 60 + 10 * i, "scales": 4 + i}, "par": 0.0, "apep": 12.0})
	out.append({"id": "duat_belly", "region": "duat", "god": "", "index": 1, "level": 10,
		"goal": {"type": "survive", "seconds": 150, "scales": 16}, "par": 0.0, "apep": 9.0})
	return out


static func stage(id: String) -> Dictionary:
	for s in stages():
		if s.id == id:
			return s
	return {}


static func region_stages(region: String) -> Array:
	return stages().filter(func(s): return s.region == region)


## A stage is open when it is the first one, or the previous stage has at least one star.
static func is_open(id: String, progress: Dictionary) -> bool:
	var all := stages()
	for i in all.size():
		if all[i].id == id:
			return i == 0 or int(progress.get(all[i - 1].id, 0)) > 0
	return false


## Stars for a cleared stage. Timed goals: 3 stars within par, 2 within 1.5×par, else 1.
## Survive goals: 1 star for surviving, 2 for cracking `scales`, 3 for twice that.
static func stars_for(st: Dictionary, seconds: float, scales: int) -> int:
	var goal: Dictionary = st.goal
	if goal.type == "survive":
		if scales >= 2 * int(goal.scales):
			return 3
		return 2 if scales >= int(goal.scales) else 1
	if seconds <= float(st.par):
		return 3
	return 2 if seconds <= float(st.par) * 1.5 else 1


## Text of a stage goal, already translated.
static func goal_text(st: Dictionary) -> String:
	var goal: Dictionary = st.goal
	match goal.type:
		"score":
			return TranslationServer.translate("GOAL_SCORE").replace("%d", StoneUi.group(int(goal.target)))
		"symbol":
			var sym := TranslationServer.translate("SYMBOL_" + String(Data.SYMBOLS[int(goal.symbol)]).to_upper())
			return TranslationServer.translate("GOAL_SYMBOL").replace("%d", StoneUi.group(int(goal.count))).replace("%s", sym)
		"chains":
			return TranslationServer.translate("GOAL_CHAINS").replace("%d", StoneUi.group(int(goal.count)))
		"survive":
			return TranslationServer.translate("GOAL_SURVIVE").replace("%d", StoneUi.group(int(goal.seconds)))
	return ""


## Region of the god freed by finishing `region`'s Trial ("" for the last one).
static func next_god(region: String) -> String:
	var i := REGIONS.find(region)
	return REGIONS[i + 1] if i >= 0 and i + 1 < REGIONS.size() else ""
