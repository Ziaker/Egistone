extends SceneTree
## Autoplay for the livestream: the bot answers the spell and relic card choices, buys at the Feira do Nilo and leaves,
## casts every spell of Ra, Anubis and Set (Ankh choose and place, rhythm taps), declines the continue at a topped-out
## run and asks for the next god in turn, while Save.read_only keeps the player's profile and saved run byte for byte
## the same. Stepped clock. Run: godot --headless --path . -s res://tests/test_live_autoplay.gd -- --fresh

const LiveBotScript = preload("res://scripts/live/live_bot.gd")
const LiveMvpScript = preload("res://scripts/live/live_mvp.gd")
const Catalog = preload("res://scripts/ui/shop_catalog.gd")
const DT := 1.0 / 30.0
const TIMEOUT_S := 60.0

var passes := 0
var fails := 0
var save
var settings
var Game
var actions: Array = []
var profile_bytes := PackedByteArray()
var run_bytes := PackedByteArray()
var settings_bytes := PackedByteArray()


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(TIMEOUT_S, true, false, true).timeout.connect(func() -> void:
		print("TIMEOUT test_live_autoplay")
		quit(2))
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _bytes(p: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(p) if FileAccess.file_exists(p) else PackedByteArray()


func _action_count(kind: String, detail: String = "") -> int:
	var n := 0
	for a in actions:
		if String(a[0]) == kind and (detail == "" or String(a[1]) == detail):
			n += 1
	return n


func _last_action(kind: String) -> String:
	for i in range(actions.size() - 1, -1, -1):
		if String(actions[i][0]) == kind:
			return String(actions[i][1])
	return ""


func _tick(g, bot, seconds: float) -> void:
	var n := maxi(1, roundi(seconds / DT))
	for i in n:
		var sc: float = Engine.time_scale
		g._process(DT * sc)
		if g.board.running and not g.board.over:
			g.board._process(DT * sc)
		bot.step(DT * sc)


func _tick_fair(g, bot, seconds: float) -> void:
	var n := maxi(1, roundi(seconds / DT))
	for i in n:
		var sc: float = Engine.time_scale
		g._process(DT * sc)
		if g.shop != null and g.shop.visiting():
			var v = g.shop.visit_ui
			if v != null and is_instance_valid(v):
				if v.fx != null and is_instance_valid(v.fx):
					v.fx._process(DT * sc)
				if v.ui != null and is_instance_valid(v.ui):
					v.ui._process(DT * sc)
				if is_instance_valid(v):
					v._process(DT * sc)
		bot.step(DT * sc)


func _keep_playing(g) -> void:
	g.score = 0
	g.shown_score = 0.0
	g.phase = 1
	g.relic_offers_pending = 0
	g.shop_pending = false
	g.upgrade_due = false
	g.phase_hold = 0.0
	g.phase_banner_due = false
	g.banner_left = 0.0
	g.rewards.items.clear()
	g.rewards.showing = ""
	g.rewards.left = 0.0
	g.rewards.prizes = []
	g.rewards._gap = 0.0


func _new_game(god: String, with_mvp: bool = false):
	var g = Game.new(god)
	root.add_child(g)
	var t0 := Time.get_ticks_msec()
	while not bool(g.is_built) and Time.get_ticks_msec() - t0 < 15000:
		await process_frame
	check(bool(g.is_built), "the run of %s builds" % god)
	if g.intro_active:
		g.skip_intro()
	g.set_process(false)
	g.board.set_process(false)
	for key in ["apep_timer", "mummy_timer", "sand_timer", "seal_timer", "ink_timer", "metal_timer", "chameleon_timer"]:
		g.set(key, 1e9)
	var bot = null
	if with_mvp:
		var mvp = LiveMvpScript.new()
		mvp.setup(g, g.board, false)
		g.add_child(mvp)
		mvp.telemetry.path = "user://test_live_telemetry.csv"
		bot = mvp.bot
	else:
		bot = LiveBotScript.new()
		bot.setup(g.board, 0.9, g)
		g.add_child(bot)
	bot.set_process(false)
	actions.clear()
	bot.bot_action.connect(func(kind: String, detail: String) -> void:
		actions.append([kind, detail]))
	return [g, bot]


func _prep_board(g) -> void:
	g.demo_reset(11, 8)
	g.board.rise_pause = 1e9
	g.board.running = true
	g.choosing_upgrade = false
	g.relic_offers_pending = 0
	g.shop_pending = false
	g.upgrade_due = false
	g.phase_hold = 0.0
	g.phase_banner_due = false
	g.banner_left = 0.0
	g.rewards.items.clear()
	g.rewards.showing = ""
	g.rewards.left = 0.0
	g.rewards.prizes = []
	g.rewards._gap = 0.0
	g.score = 0
	g.shown_score = 0.0
	g.phase = 1
	g.spells.next_upgrade_score = 100000000


func _land_choice(layer) -> void:
	if layer == null or not is_instance_valid(layer):
		return
	layer.set_process(false)
	layer.finish()
	var guard := 0
	while not bool(layer.can_pick()) and guard < 80:
		layer._process(0.1)
		guard += 1


## The new flow: the bot taps the reward ribbon, picks every row at random and confirms.
func _test_ribbon(g, bot) -> void:
	actions.clear()
	_prep_board(g)
	var spells: Array = g.spells.eligible_upgrades()
	g.rewards.add({"kind": "relic", "n": 2, "ids": ["feather_of_maat", "golden_scarab", "double_crown"], "cursed": ""})
	g.rewards.add({"kind": "spell", "n": 5000, "ids": spells.slice(0, 3), "cursed": ""})
	_tick(g, bot, DT)
	check(g.rewards.showing == "reward" and g.rewards.items.size() == 2, "a reward ribbon carries both rows")
	var waited := 0.0
	while g.reward_layer == null and waited < LiveBotScript.CHOICE_WAIT + 2.0:
		_tick(g, bot, DT)
		waited += DT
	check(_action_count("open_rewards") == 1 and g.reward_layer != null, "the bot taps the reward ribbon")
	var layer = g.reward_layer
	_land_choice(layer)
	check(layer.can_pick(), "the reward sheet lets it pick")
	var guard := 0.0
	while _action_count("pick_relic") == 0 and guard < LiveBotScript.CHOICE_WAIT + 1.0:
		_tick(g, bot, DT)
		guard += DT
	check(_action_count("pick_relic") == 1 and String(layer.picks[0]) in ["feather_of_maat", "golden_scarab", "double_crown"], "the bot picks the relic at random")
	guard = 0.0
	while _action_count("pick_spell") == 0 and guard < LiveBotScript.CHOICE_WAIT + 1.0:
		_tick(g, bot, DT)
		guard += DT
	check(_action_count("pick_spell") == 1 and String(layer.picks[1]) in spells, "the bot picks the spell at random")
	var picked_relic: String = String(layer.picks[0])
	var picked_spell: String = String(layer.picks[1])
	var relic_before: int = g.relics.count(picked_relic)
	var spell_before: int = g.spells.get_level(picked_spell)
	guard = 0.0
	while layer.can_pick() and guard < LiveBotScript.CHOICE_WAIT + 1.0:
		_tick(g, bot, DT)
		guard += DT
	check(not layer.can_pick() and g.rewards.items.is_empty() and g.relics.count(picked_relic) == relic_before + 1
		and g.spells.get_level(picked_spell) == spell_before + 1, "the bot confirms: both are applied and the sheet leaves")
	layer.finish()
	check(g.reward_layer == null and not g.choosing_upgrade and g.board.running, "the run goes on after the reward screen")
	await process_frame


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	settings = root.get_node("Settings")
	if save.path != "user://test_save.json" or save.run_path != "user://test_run.json":
		print("FAIL run with -- --fresh")
		quit(1)
		return
	Game = load("res://scripts/game_3d.gd")
	check(LiveBotScript.next_god_id("ra") == "anubis" and LiveBotScript.next_god_id("anubis") == "set"
		and LiveBotScript.next_god_id("set") == "ra", "the next god follows Data.ACTIVE_GOD_IDS in turn")
	save.read_only = false
	save.clear_all_runs()
	save._reset_fields()
	save.coins = 4242
	save.shop_coins = 77
	save.best = 1000
	save.runs = 5
	save.total_score = 9000
	save.selected_god = "set"
	save.stats = {"matches": 7}
	save.achievements = {"ach_marker": 1}
	save.save_data()
	save.save_run({"god": "anubis", "score": 4242, "saved_at": 1.0, "counters": {"run_coins": 0}})
	settings.set_value("volume_music", 0.31)
	profile_bytes = _bytes(save.path)
	run_bytes = _bytes(save.run_path)
	settings_bytes = _bytes(settings.path)
	save.read_only = true
	settings.set_value("volume_music", 0.12)

	await _test_ra_game()
	await _test_anubis_spells()
	await _test_set_spells()

	check(_bytes(save.path) == profile_bytes, "with Save.read_only the profile file is byte for byte the same")
	check(_bytes(save.run_path) == run_bytes, "the player's saved run file is byte for byte the same")
	check(_bytes(settings.path) == settings_bytes, "the settings file is byte for byte the same")
	check(save.has_run() and int(save.load_run().get("score", 0)) == 4242, "the player's saved run is still there and untouched")
	save.read_only = false
	save.clear_all_runs()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_ra_game() -> void:
	var pair = await _new_game("ra", true)
	var g = pair[0]
	var bot = pair[1]
	check(bot != null and bot.game == g, "LiveMvp gives the game to LiveBot")
	check(g.pending_run.is_empty() and g.score == 0 and g.phase == 1, "the auto-play starts a fresh run, never the saved one")

	g._open_upgrade_modal(g.spells.eligible_upgrades())
	var layer = g.upgrade_layer
	check(layer != null, "a spell choice opens")
	_land_choice(layer)
	_tick(g, bot, 0.5)
	check(int(layer.chosen) < 0, "the spell cards stay on screen before the wait")
	_tick(g, bot, LiveBotScript.CHOICE_WAIT + 0.3)
	check(int(layer.chosen) >= 0, "the bot picks a spell card")
	var pick := _last_action("pick_spell")
	layer.finish()
	check(pick != "" and g.spells.get_level(pick) == 2, "the picked spell card upgrades that spell")
	check(g.upgrade_layer == null and not g.choosing_upgrade, "the spell choice closes and the run goes on")

	g._open_relic_modal(["feather_of_maat", "golden_scarab", "double_crown"])
	layer = g.relic_layer
	check(layer != null, "a relic choice opens")
	_land_choice(layer)
	_tick(g, bot, 0.5)
	check(int(layer.chosen) < 0, "the relic cards stay on screen before the wait")
	_tick(g, bot, LiveBotScript.CHOICE_WAIT + 0.3)
	check(int(layer.chosen) >= 0, "the bot picks a relic card")
	var relic := _last_action("pick_relic")
	layer.finish()
	check(relic != "" and relic in g.relics, "the picked relic is taken")
	check(g.relic_layer == null and not g.choosing_upgrade, "the relic choice closes")

	_test_ribbon(g, bot)
	await _test_fair(g, bot)
	_test_ink(g, bot)
	_test_ra_spells(g, bot)
	await _test_topped_out(g, bot)
	g.queue_free()
	await process_frame


func _test_fair(g, bot) -> void:
	actions.clear()
	_prep_board(g)
	save.shop_coins = 500
	g.run_coins = 10
	g.phase = 5
	g.shop_pending = true
	var waited := 0.0
	while not g.shop.visiting() and waited < LiveBotScript.FAIR_WAIT + 3.0:
		_tick_fair(g, bot, DT)
		waited += DT
	check(g.shop.visiting() and _action_count("open_fair") == 1, "the bot taps the fair ribbon and opens the fair")
	var visit = g.shop.visit_ui
	if visit == null:
		return
	var ui = visit.ui
	var fx = visit.fx
	ui.offers = [ui._offer(Catalog.card("offering")), ui._offer(Catalog.card("spell_level")), ui._offer(Catalog.card("chisel"))]
	visit.set_process(false)
	ui.set_process(false)
	fx.set_process(false)
	_tick_fair(g, bot, 0.5)
	check(ui.state == "gate", "the fair stays at its gate before the wait")
	_tick_fair(g, bot, LiveBotScript.FAIR_WAIT + 0.3)
	check(ui.state == "shop" and _action_count("enter_fair") == 1, "the bot enters the fair")
	_tick_fair(g, bot, LiveBotScript.FAIR_WAIT + 0.6)
	check(_action_count("buy_fair", "offering") == 1, "the bot buys the first card the coins can pay")
	check(g.shop.level("offering") == 1, "the bought card works in the run")
	_tick_fair(g, bot, 1.2)
	check(_action_count("buy_fair", "spell_level") == 1 and bool(ui.locked), "the bot buys Spell Level and its choice is owed")
	await _wait(1.1)
	var layer = g.upgrade_layer
	check(layer != null, "the Spell Level choice opens over the fair")
	if layer != null:
		_land_choice(layer)
		_tick_fair(g, bot, LiveBotScript.CHOICE_WAIT + 0.3)
		check(int(layer.chosen) >= 0, "the bot answers the Spell Level choice at random")
		var chosen := _last_action("pick_spell")
		layer.finish()
		check(chosen != "" and g.spells.get_level(chosen) >= 2, "the chosen spell went up a level")
	check(not ui.locked and not bool(g.shop.visit.get("level", false)) and g.shop.visiting(), "the fair unlocks after the choice")
	_tick_fair(g, bot, LiveBotScript.FAIR_WAIT + 0.3)
	check(_action_count("buy_fair", "chisel") == 1, "the bot buys the next card the coins can pay")
	var t := 0.0
	while g.shop.visiting() and t < 6.0:
		_tick_fair(g, bot, DT)
		t += DT
	check(not g.shop.visiting() and _action_count("leave_fair") == 1, "the bot leaves the fair and the run goes on")
	check(g.board.running, "the board runs again after the fair")


func _test_ink(g, bot) -> void:
	actions.clear()
	_prep_board(g)
	var rows := ["..2...", "..2...", ".52...", ".03144", ".41305"]
	for r in g.board.ROWS:
		for c in g.board.COLS:
			g.board.grid[r][c] = null
	for i in rows.size():
		for c in g.board.COLS:
			var ch: String = rows[i][c]
			if ch != ".":
				g.board.grid[g.board.ROWS - rows.size() + i][c] = g.board.new_block(int(ch))
	g.board.grid[g.board.ROWS - 4][2].sp = "livingink"
	g.board.running = true
	g.board.rise_pause = 1e9
	var t := 0.0
	while g.shop.ink_choice.is_empty() and t < 6.0:
		g._process(DT)
		g.board._process(DT)
		t += DT
	check(not g.shop.ink_choice.is_empty(), "the Living Ink waits for a side")
	t = 0.0
	while _action_count("ink_side") == 0 and t < 3.0:
		_tick(g, bot, DT)
		t += DT
		if g.shop.ink_choice.is_empty() and _action_count("ink_side") == 0:
			break
	check(_action_count("ink_side") == 1 and g.shop.ink_choice.is_empty(), "the bot answers the Living Ink side choice")


func _test_ra_spells(g, bot) -> void:
	actions.clear()
	_prep_board(g)
	var ids: Array = ["line_cut", "sun_beam", "divine_light", "light_burst"]
	for sid in ids:
		g.spells.spells[sid].charge = 100.0
		g.spells.spells[sid].cooldown = 0.0
	var t := 0.0
	while t < 40.0 and not ids.all(func(s): return _action_count("cast", String(s)) >= 1):
		_tick(g, bot, DT)
		_keep_playing(g)
		t += DT
	for sid in ids:
		check(_action_count("cast", sid) >= 1, "Ra spell cast by the bot: " + sid)
	check(not g.choosing_upgrade and g.upgrade_layer == null and g.relic_layer == null and g.relic_offers_pending == 0,
		"the run goes on after Ra's spells")


func _test_topped_out(g, bot) -> void:
	actions.clear()
	_prep_board(g)
	g.game_over = false
	g.finalized = false
	g.continue_offer = false
	g.collapse = false
	g.ad_continue_used = false
	g.free_retries = 0
	g.gold_doubled = false
	g.results = null
	g.board.running = true
	var asked: Array = []
	g.play_again.connect(func(god: String, is_daily: bool) -> void:
		asked.append([god, is_daily]))
	g._on_topped_out()
	check(g.continue_offer and g.results != null, "a topped out run offers the continue")
	_tick(g, bot, LiveBotScript.RESULTS_WAIT - 1.0)
	check(g.continue_offer, "the continue stays on screen before the wait")
	_tick(g, bot, 1.3)
	check(not g.continue_offer, "the bot declines the continue without an ad")
	check(_action_count("continue_declined") == 1, "continue_declined action")
	check(asked.is_empty(), "the next run is asked only after the results")
	var t0 := Time.get_ticks_msec()
	while (g.results == null or g.results.get_child_count() == 0) and Time.get_ticks_msec() - t0 < 5000:
		await process_frame
	check(g.results != null, "the results poster opens")
	if g.results != null and g.results.get_child_count() > 0:
		var poster = g.results.get_child(0)
		if poster != null and poster.has_method("finish"):
			poster.finish()
	_tick(g, bot, LiveBotScript.RESULTS_WAIT - 1.0)
	check(asked.is_empty(), "the results stay on screen before the wait")
	_tick(g, bot, 1.3)
	check(asked.size() == 1 and String(asked[0][0]) == "anubis" and not bool(asked[0][1]),
		"the bot asks for the next god in turn (anubis, endless)")
	check(_action_count("play_again", "anubis") == 1, "play_again action")


func _test_anubis_spells() -> void:
	var pair = await _new_game("anubis")
	var g = pair[0]
	var bot = pair[1]
	actions.clear()
	_prep_board(g)
	var dead: Array = []
	for c in 2:
		if g.board.grid[11][c] != null:
			dead.append(Vector2i(c, 11))
	check(g.board.destroy_cells(dead, "test", false) >= 1, "blocks destroyed for the Ankh history")
	var guard := 0
	while (g.board.any_clearing() or g.board._board_settling() or g.board.destroyed_history.is_empty()) and guard < 150:
		g._process(DT)
		g.board._process(DT)
		_keep_playing(g)
		guard += 1
	check(not g.board.destroyed_history.is_empty(), "destroyed blocks enter the Ankh history")
	check(not g.board.destroyed_history.is_empty() and not g.board.any_clearing() and not g.board._board_settling(), "the board rests for the spells")
	var ids: Array = ["mummy_path", "linen_wrap", "ankh_return", "duat_flames"]
	for sid in ids:
		for other in g.spells.order:
			g.spells.spells[other].charge = 100.0 if String(other) == String(sid) else 0.0
			g.spells.spells[other].cooldown = 0.0
		var t := 0.0
		while t < 15.0 and not (_action_count("cast", String(sid)) >= 1
				and (String(sid) != "ankh_return" or (_action_count("ankh_pick") >= 1 and _action_count("ankh_place") >= 1))):
			_tick(g, bot, DT)
			_keep_playing(g)
			t += DT
			if String(g.spells.ankh_phase) == "choose" and g.ankh_rects.is_empty():
				var fguard := 0
				while g.ankh_rects.is_empty() and fguard < 120:
					await process_frame
					fguard += 1
	for sid in ids:
		check(_action_count("cast", sid) >= 1, "Anubis spell cast by the bot: " + sid)
	check(_action_count("ankh_pick") >= 1 and _action_count("ankh_place") >= 1, "the Ankh is chosen and placed by the bot")
	check(String(g.spells.ankh_phase) == "", "the Ankh flow is over")
	check(g.board.burn_count() > 0, "Duat Flames burned blocks")
	g.queue_free()
	await process_frame


func _test_set_spells() -> void:
	var pair = await _new_game("set")
	var g = pair[0]
	var bot = pair[1]
	actions.clear()
	_prep_board(g)
	var ids: Array = ["copy_beat", "drumming", "drum_block", "rhythm"]
	for sid in ids:
		g.spells.spells[sid].charge = 100.0
		g.spells.spells[sid].cooldown = 0.0
	var t := 0.0
	while t < 45.0 and not (ids.all(func(s): return _action_count("cast", String(s)) >= 1)
			and int(g.rhythm_last_hits) == 3):
		_tick(g, bot, DT)
		_keep_playing(g)
		t += DT
	for sid in ids:
		check(_action_count("cast", sid) >= 1, "Set spell cast by the bot: " + sid)
	check(int(g.rhythm_last_hits) == 3, "the bot hit all three rhythm blocks (%d)" % int(g.rhythm_last_hits))
	check(_action_count("rhythm") >= 3, "the bot tapped the rhythm blocks")
	g.queue_free()
	await process_frame
