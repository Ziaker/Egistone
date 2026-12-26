extends SceneTree
## Rewarded ads of a run (scripts/modes/run_rewards.gd) and the fair draws (scripts/modes/fair_draw.gd), 2026-12-22: Endless
## offers one continue before the run is paid, the run is paid once, an app closed on the offer comes back to it, the gold
## doubles once and only when there is some; no spell is left out of two upgrade offers in a row.
## Run: godot --headless --path . -s res://tests/test_rewards.gd -- --fresh

const FairDraw = preload("res://scripts/modes/fair_draw.gd")

var passes := 0
var fails := 0
var save
var DailyEvent


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(150.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _at(y: int, m: int, d: int, h := 0, mi := 0, s := 0) -> int:
	return int(Time.get_unix_time_from_datetime_dict({"year": y, "month": m, "day": d, "hour": h, "minute": mi, "second": s}))


func _game(data := {}, daily := false, stage := ""):
	var g = load("res://scripts/game_3d.gd").new("ra", daily, data, stage)
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active and not g.continue_offer:
		g.skip_intro()
	return g


## A run about to be lost: a full well.
func _pile(g) -> void:
	for r in g.board.ROWS:
		for c in g.board.COLS:
			g.board.grid[r][c] = g.board.new_block((c + r * 2) % 5)


func _button(g, key: String) -> Button:
	if g.results == null or g.results.is_queued_for_deletion():
		return null
	for b in g.results.find_children("*", "Button", true, false):
		if b.text == TranslationServer.translate(key) and not b.is_queued_for_deletion():
			return b
	return null


func _texts(g) -> Array:
	return g.results.find_children("*", "Label", true, false).map(func(l): return l.text)


func _poster(g):
	for n in g.results.get_children():
		if n.has_method("climb"):
			return n
	return null


func _count(g) -> int:
	var n := 0
	for r in g.board.ROWS:
		for c in g.board.COLS:
			if g.board.grid[r][c] != null and g.board.grid[r][c].s != g.board.S.CLEAR:
				n += 1
	return n


func _press_ad(g, key: String) -> void:
	_button(g, key).pressed.emit()
	var ads: Node = root.get_node("Ads")
	while ads.busy:
		await process_frame
	await process_frame


func _clean() -> void:
	save.clear_all_runs()
	save._reset_fields()


func _run() -> void:
	await process_frame
	DailyEvent = load("res://scripts/modes/daily_event.gd")
	save = root.get_node("Save")
	root.get_node("Settings").values["reduce_motion"] = "off"
	root.get_node("Locale").apply("pt_BR")
	await _test_continue()
	await _test_give_up()
	await _test_closed_on_offer()
	await _test_not_offered()
	await _test_double()
	_test_upgrades()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_continue() -> void:
	_clean()
	var g = _game()
	g.score = 9000
	g.phase = 3
	g.free_retries = 1
	_pile(g)
	g._on_topped_out()
	check(not g.game_over and g.free_retries == 0 and g.results == null, "the Heavy Heart saves the run before any ad is offered")
	_pile(g)
	var before := _count(g)
	var coins: int = save.coins
	g._on_topped_out()
	check(g.game_over and g.continue_offer and not g.collapse and _button(g, "CONTINUE_AD") != null and _button(g, "CONTINUE_GIVE_UP") != null, "the stack falls: the continue is offered")
	check(save.coins == coins and save.runs == 0 and save.best == 0 and not g.finalized, "nothing is paid or recorded while it is offered")
	var t := _texts(g)
	check("A pilha desabou" in t and "Fase III · 9.000 pontos" in t and "Faltam 3.000 para a fase IV" in t, "the offer says where the run is %s" % [t])
	check(t.any(func(s): return s.contains("4 fileiras") and s.contains("3 s")), "the offer says what the continue does")
	var note: Label = g.results.find_children("*", "Label", true, false).filter(func(l): return l.text.contains("4 fileiras"))[0]
	var above: Label = g.results.find_children("*", "Label", true, false).filter(func(l): return l.text.begins_with("Faltam"))[0]
	check(note.position.y + note.size.y <= 942.0 and note.position.y >= above.position.y + above.size.y, "on the night, not across the crest of the sand (%d to %d)" % [note.position.y, note.position.y + note.size.y])
	var ads: Node = root.get_node("Ads")
	ads.busy = true      # an ad that never pays (no network, closed early): nothing changes and the choice stays
	_button(g, "CONTINUE_AD").pressed.emit()
	_button(g, "CONTINUE_GIVE_UP").pressed.emit()
	ads.busy = false
	check(g.continue_offer and g.game_over and save.runs == 0 and _button(g, "CONTINUE_AD") != null, "an ad without a reward leaves the offer as it was")
	g._on_interrupted()
	check(not g.paused and g.continue_offer and bool(save.load_run().get("counters", {}).get("continue_offer", false)), "the app in the background keeps the offer, with no pause over it")
	await _press_ad(g, "CONTINUE_AD")
	check(not g.game_over and g.board.running and g.ad_continue_used and not g.continue_offer and (g.results == null or g.results.is_queued_for_deletion()), "after the ad the run goes on")
	check(before - _count(g) == 4 * g.board.COLS and is_equal_approx(g.board.rise_pause, 3.0), "the top 4 rows are cleared and the rise waits 3 s (%d)" % (before - _count(g)))
	check(g.score >= 9000 and save.runs == 0, "same run, still not paid")
	var d: Dictionary = save.load_run()
	check(bool(d.get("counters", {}).get("ad_continue_used", false)) and not bool(d.counters.get("continue_offer", true)), "the save knows the continue is spent")
	_pile(g)
	g._on_topped_out()
	check(g.collapse and g.finalized and not g.continue_offer and save.runs == 1 and save.coins > coins, "the second fall ends the run and pays it")
	check(not save.has_run(), "and it cannot be resumed")
	coins = save.coins
	while g.results == null or g.results.is_queued_for_deletion():
		await process_frame
	check(_button(g, "OVER_AGAIN") != null and _button(g, "CONTINUE_AD") == null and save.coins == coins and save.runs == 1, "then the final poster, without another continue")
	g.free()


func _test_give_up() -> void:
	_clean()
	var g = _game()
	g.score = 15000
	g.phase = 4
	_pile(g)
	g._on_topped_out()
	var give := _button(g, "CONTINUE_GIVE_UP")
	give.pressed.emit()
	check(g.collapse and save.runs == 1 and save.best == 15000 and not save.has_run(), "giving up ends and pays the run")
	var coins: int = save.coins
	give.pressed.emit()
	check(save.runs == 1 and save.coins == coins, "a second tap pays nothing")
	g.free()


func _test_closed_on_offer() -> void:
	_clean()
	var g = _game()
	g.score = 7000
	g.phase = 3
	_pile(g)
	g._on_topped_out()
	g.free()
	var d: Dictionary = save.load_run()
	check(int(d.get("score", 0)) == 7000 and save.runs == 0, "an app closed on the offer keeps the run")
	var g2 = _game(d)
	await _wait(0.1)
	check(g2.continue_offer and g2.game_over and not g2.board.running and not g2.intro_active and _button(g2, "CONTINUE_AD") != null, "resuming opens the same offer, not a second chance for free")
	await _press_ad(g2, "CONTINUE_AD")
	check(not g2.game_over and g2.board.running, "and the continue still works there")
	g2.free()
	_clean()
	var g3 = _game()
	g3.score = 7000
	_pile(g3)
	g3._on_topped_out()
	g3.free()
	save.close_suspended(false)
	check(save.runs == 1 and save.best == 7000 and not save.has_run(), "starting another run instead pays the one on the offer once")


func _test_not_offered() -> void:
	_clean()
	DailyEvent.forced_now = _at(2026, 12, 22, 13)      # a normal day
	var g = _game({}, true)
	g.score = 9000
	_pile(g)
	g._on_topped_out()
	check(g.collapse and not g.continue_offer, "the daily event has no continue")
	g._show_results()
	check(_button(g, "DOUBLE_GOLD_AD") == null, "nor double gold")
	g.free()
	DailyEvent.forced_now = _at(2026, 12, 26, 13)      # a Saturday: the fight of the week
	var b = _game({}, true)
	check(String(b.stage.get("id", "")) == "daily_boss" and b.boss != null, "Saturday: the daily run is the boss fight")
	_pile(b)
	b._on_topped_out()
	check(b.game_over and not b.continue_offer and _button(b, "OVER_CONTINUE_AD") == null, "a lost boss fight offers no continue")
	b.free()
	var s = _game({}, false, "ra_1")
	s._on_topped_out()
	check(not s.continue_offer and _button(s, "OVER_CONTINUE_AD") != null, "a Journey stage keeps its own poster and continue")
	await _press_ad(s, "OVER_CONTINUE_AD")
	check(not s.game_over and s.ad_continue_used, "and its continue goes through the same door")
	s.free()
	DailyEvent.forced_now = -1


func _test_double() -> void:
	_clean()
	var g = _game()
	g.score = 12000
	g.phase = 4
	g.ad_continue_used = true
	g._on_topped_out()
	while g.results == null:      # the collapse, then the poster by itself
		await process_frame
	var gold: int = g.run_gold
	_poster(g).finish()
	check(gold > 0 and _button(g, "DOUBLE_GOLD_AD") != null and _button(g, "OVER_AGAIN") != null and _button(g, "OVER_MENU") != null, "the final poster offers the gold once more")
	var total: int = save.stat("gold_total")
	var paid: int = _ach_gold()
	var shop: int = save.shop_coins
	await _press_ad(g, "DOUBLE_GOLD_AD")
	check(save.stat("gold_total") - total == gold + _ach_gold() - paid and g.run_gold == gold * 2 and save.shop_coins == shop, "the ad pays the run's gold once more (%d)" % gold)
	check(_button(g, "DOUBLE_GOLD_AD") == null and _button(g, "OVER_AGAIN") != null, "the button is gone, the others stay")
	await _wait(1.6)
	var want := "+" + str(load("res://scripts/ui/stone_ui.gd").group(gold * 2))
	check(want in _texts(g), "the number climbs to %s" % want)
	var coins: int = save.coins
	g.RunRewards._double(g, _poster(g))
	check(save.coins == coins, "it cannot be paid twice")
	check(int(save.read_json(save.path).get("coins", 0)) == save.coins, "and it is saved")
	g.free()
	_clean()
	var z = _game()
	z.run_gold = 0
	z._show_results()
	check(_button(z, "DOUBLE_GOLD_AD") == null and _button(z, "OVER_AGAIN").size == Vector2(528, 124), "no gold: no button, the approved pair")
	z.free()


## Gold paid by achievements so far (doubling may unlock one more).
func _ach_gold() -> int:
	var n := 0
	for d in root.get_node("Achievements").defs:
		if save.achievements.has(d.id):
			n += int(d.reward)
	return n


func _test_upgrades() -> void:
	var all := ["a", "b", "c", "d"]
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var owed: Array = []
	var left := {}
	var fair := true
	for i in 60:
		var o: Dictionary = FairDraw.upgrades(rng, all, owed)
		fair = fair and o.picks.size() == 3 and o.owed.size() == 1 and not (o.owed[0] in o.picks)
		for id in owed:
			fair = fair and id in o.picks
		fair = fair and o.picks == all.filter(func(id): return id in o.picks)
		owed = o.owed
		left[owed[0]] = true
	check(fair, "upgrade: three cards in the order of the buttons, and the one left out is in the next offer")
	check(left.size() == 4, "upgrade: every spell is sometimes left out %s" % [left.keys()])
	check(FairDraw.upgrades(rng, ["a", "b"], ["d"]).picks == ["a", "b"], "upgrade: with three or fewer, all of them")
	_clean()
	var g = _game()
	g._open_upgrade_modal(g.spells.eligible_upgrades())
	check(g.upgrade_owed.size() == 1, "upgrade: the game remembers who was left out")
	var miss: String = g.upgrade_owed[0]
	g.choosing_upgrade = false
	g._save_run()
	var d: Dictionary = save.load_run()
	g.free()
	var g2 = _game(d)
	check(g2.upgrade_owed == [miss], "upgrade: a resumed run remembers it too")
	g2.free()
