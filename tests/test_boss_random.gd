extends SceneTree
## Endless boss draw (creator): every ENDLESS_EVERY phases the fight is against a random god that can be fought and is
## never the player's own, for a player god in the Journey or not ("set": Ra and Anubis). The Journey keeps its rivals.
## Run: godot --headless --path . -s res://tests/test_boss_random.gd

var passes := 0
var fails := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var BossFightScript = load("res://scripts/boss_fight.gd")
	var JourneyScript = load("res://scripts/journey.gd")
	var save = root.get_node("Save")
	check(save.journey is Dictionary, "save: the autoload is reachable through the root")
	var dice := RandomNumberGenerator.new()
	dice.seed = 20261224
	var players := ["set"]
	for god: String in JourneyScript.CURSES:
		if not players.has(god):
			players.append(god)
	for god: String in players:
		var pool: Array = BossFightScript.rivals(god)
		var rivals_ok: bool = not (god in pool) and not ("horus" in pool) and not ("sobek" in pool) and BossFightScript.can_fight("horus")
		for rival: String in pool:
			rivals_ok = rivals_ok and BossFightScript.can_fight(rival)
		for other: String in BossFightScript.LIVE_BOSSES:
			if other != god:
				rivals_ok = rivals_ok and pool.has(other)
		check(rivals_ok, "endless: %s's rivals never hold itself, can all fight and include every other live boss %s" % [god, pool])
		var seen := {}
		var draw_ok := true
		for i in 300:
			var id: String = BossFightScript.draw_rival(god, dice)
			draw_ok = draw_ok and id != god and BossFightScript.can_fight(id) and pool.has(id)
			seen[id] = true
		check(draw_ok and not seen.is_empty(), "endless: %s only draws fightable rivals and never itself %s" % [god, seen.keys()])
	var st_ra: Dictionary = JourneyScript.stage("ra_trial")
	var st_an: Dictionary = JourneyScript.stage("anubis_trial")
	check(st_ra.goal.type == "boss" and st_ra.goal.boss == "anubis" and st_an.goal.type == "boss" and st_an.goal.boss == "ra",
		"journey: Ra's Trial is still Anubis and Anubis's Trial is still Ra")
	check(JourneyScript.BOSSES == {"ra": "anubis", "anubis": "ra"},
		"journey: BOSSES is unchanged %s" % [JourneyScript.BOSSES])
	# restore a fight closed in the boss phase; serialize again before the fight starts: the same boss comes back
	var RunState = load("res://scripts/run_state.gd")
	var g = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	g.probe_lock = true
	root.add_child(g)
	for i in 6:
		await process_frame
	g.stage = {}
	g.daily = false
	var base: Dictionary = JSON.parse_string(JSON.stringify(RunState.serialize(g)))
	base["phase"] = int(BossFightScript.ENDLESS_EVERY)
	base["stage"] = ""
	base["daily"] = false
	base["boss"] = "anubis"
	RunState.restore(g, base)
	check(g.boss == null and g.boss_resume == "anubis", "endless: a restored boss fight waits for its entrance with the same boss")
	var again: Dictionary = JSON.parse_string(JSON.stringify(RunState.serialize(g)))
	check(String(again.get("boss", "")) == "anubis", "endless: serialized before the fight starts it keeps the same boss")
	var old: Dictionary = base.duplicate(true)
	old.erase("boss")
	old["counters"]["boss_beaten"] = 0
	RunState.restore(g, old)
	check(g.boss_resume == "anubis", "endless: an old save without the boss key resumes the Journey rival at a boss phase")
	g.queue_free()
	await process_frame
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
