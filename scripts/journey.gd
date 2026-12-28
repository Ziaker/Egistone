class_name Journey
extends RefCounted
## Journey mode (GDD §8.3, creator 2026-12-20/21): Ra, Anubis and the Duat only. Ra and Anubis each have 3 stages
## and 1 Trial (Apep attacks); the Duat is the finale, the Belly of Apep. 9 stages in all, 1–3 stars each.
## Completing Ra's Trial frees Anubis; Anubis's Trial opens the Duat (the previous stage with 1 star opens the next).
## The Duat has no fixed god: `god` is "" and the player picks Ra or Anubis on entering (screen pending a visual
## prototype; until then it plays with the selected god).

const REGIONS := ["ra", "anubis"]
const STAGES_PER_REGION := 4
## Trials as boss fights (GDD §8.4): the boss is another god. On since 2026-12-22; false brings the old Apep Trials back.
const BOSSES := {"ra": "anubis", "anubis": "ra"}
## Curses of each boss. A god without curses cannot be fought yet.
const CURSES := {"anubis": ["scorch", "bind", "doom", "blue"], "ra": ["zenith", "sunrise", "eye", "falcon"],
	"set": ["drumbeat", "signal", "mallet", "order"], "horus": ["cross_bar", "string_yank", "set_doll", "snare_string"],
	"sobek": ["tide_trade", "riptide", "ambush", "underwater"]}
const BOSS_POINTS := 4000        # points that beat the first boss of the Journey
const BOSS_POINTS_STEP := 2000   # more points per boss, in the order of the Journey
## Par of a fight: 3 stars within it, 2 within 1.5x (GDD §8.4). It grows with the points: BOSS_PAR_PER_1000 s for each thousand.
const BOSS_PAR_PER_1000 := 37.5
static var boss_trials := true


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
		if boss_trials and CURSES.has(BOSSES[g]):
			var target := BOSS_POINTS + BOSS_POINTS_STEP * i
			out.append({"id": "%s_trial" % g, "region": g, "god": g, "index": 4, "level": 2 + i,
				"goal": {"type": "boss", "boss": BOSSES[g], "target": target},
				"par": float(target) * BOSS_PAR_PER_1000 / 1000.0})
			continue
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
	if seconds <= float(st.par) + 0.001:
		return 3
	return 2 if seconds <= float(st.par) * 1.5 + 0.001 else 1


## What each star asks, as the results show it.
static func star_texts(st: Dictionary) -> Array:
	var win := String(TranslationServer.translate("STAR_WIN"))
	if st.goal.type == "survive":
		var rocks := String(TranslationServer.translate("STAR_ROCKS"))
		return [win, rocks % int(st.goal.scales), rocks % (2 * int(st.goal.scales))]
	if float(st.par) <= 0.0:
		return [win, "", ""]
	var within := String(TranslationServer.translate("STAR_TIME"))
	return [win, within % clock(float(st.par) * 1.5), within % clock(float(st.par))]


## Seconds as minutes and seconds. A time is only under a limit when it is whole: 90.4 s is 1:31.
static func clock(seconds: float) -> String:
	var s := ceili(seconds - 0.001)
	return "%d:%02d" % [s / 60, s % 60]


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
		"boss":
			return TranslationServer.translate("GOAL_BOSS").replace("%d", StoneUi.group(int(goal.target))).replace("%s", TranslationServer.translate("GOD_%s_NAME" % String(goal.boss).to_upper()))
		"survive":
			return TranslationServer.translate("GOAL_SURVIVE").replace("%d", StoneUi.group(int(goal.seconds)))
	return ""


## Region of the god freed by finishing `region`'s Trial ("" for the last one).
static func next_god(region: String) -> String:
	var i := REGIONS.find(region)
	return REGIONS[i + 1] if i >= 0 and i + 1 < REGIONS.size() else ""
