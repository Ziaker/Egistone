extends SceneTree
## Feira do Nilo inside the run (scripts/modes/shop_effects.gd + shop_visit.gd): it opens on phases 5 and 10 (also when a big
## match jumps over them), the run is frozen meanwhile, skipping and buying go on where it was, each of the 11 cards does what its
## text says for Ra and Anubis, and coins, cards and offers survive the app being closed at any step.
## Run: godot --headless --path . -s res://tests/test_shop_effects.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const Catalog = preload("res://scripts/ui/shop_catalog.gd")
const DT := 1.0 / 30.0

var passes := 0
var fails := 0
var save
var data


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(240.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _game(god := "ra", resume := {}, daily := false, stage := ""):
	var g = load("res://scripts/game_3d.gd").new(god, daily, resume, stage)
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	for k in ["apep_timer", "mummy_timer", "sand_timer", "seal_timer", "ink_timer", "metal_timer"]:
		g.set(k, 1e6)
	return g


func _fill(b, rows: Array) -> void:
	for r in b.ROWS:
		for c in b.COLS:
			b.grid[r][c] = null
	for i in rows.size():
		for c in b.COLS:
			var ch: String = rows[i][c]
			if ch != ".":
				b.grid[b.ROWS - rows.size() + i][c] = b.new_block(int(ch))


func _cutscene(g) -> void:
	if g.boss_scene == null:
		return
	g.boss_scene.skip()
	var n := 0
	while g.boss_scene != null and n < 600:
		g.boss_scene._process(1.0 / 60.0)
		n += 1


func _step(g, s: float, until := Callable()) -> void:
	for i in int(ceil(s / DT)):
		if until.is_valid() and until.call():
			break
		g._process(DT)
		if g.board.running and not g.board.over:
			g.board.step(DT)
		_cutscene(g)


## Goes to the fair's ribbon and taps it, as the run does.
func _open_fair(g) -> void:
	for i in 60:
		if g.rewards.showing == "fair":
			break
		g.rewards.tick(1.0 / 30.0)
	g.rewards.tap()


## Phase-up by points, with the banner read and the relic taken.
func _to_phase(g, p: int) -> void:
	g.score = data.phase_start_points(p)
	g.spells.next_upgrade_score = 1 << 30
	g._check_phase()
	g.relic_offers_pending = 0
	g.phase_hold = 0.0
	g.phase_banner_due = false
	g.banner_left = 0.0


## Freed between frames, as the game does: the layout calls its screen still has queued find it alive.
func _drop(g) -> void:
	await process_frame
	g.queue_free()
	await process_frame


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	data = root.get_node("Data")
	root.get_node("Settings").set_value("language", "pt_BR")
	check(save.path == "user://test_save.json", "fresh mode: test save files only")
	_test_texts()
	await _test_opening()
	await _test_order()
	await _test_rising()
	await _test_eclipse()
	await _test_vessel()
	await _test_ink()
	await _test_numbers()
	await _test_level_card()
	await _test_restore()
	await _test_purse()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_texts() -> void:
	var loc := root.get_node("Locale")
	for c in Catalog.CARDS:
		for lang in ["en", "pt_BR"]:
			for part in ["NAME", "DESC"]:
				var key := "SHOP_%s_%s" % [String(c.id).to_upper(), part]
				if loc.text_in(lang, key) in ["", key]:
					check(false, "%s has a text in %s" % [key, lang])
	check(Catalog.title(Catalog.card("chisel")) == "Cinzel de Obsidiana" and Catalog.tier_text(Catalog.card("eclipse"), 1) == "1 a cada 13 fileiras",
		"the approved Portuguese words come from strings.csv")


func _test_opening() -> void:
	save._reset_fields()
	save.shop_coins = 300
	var g = _game()
	g.run_coins = 25
	_to_phase(g, 4)
	check(not g.shop_pending, "no fair on phase 4")
	_to_phase(g, 5)
	check(g.shop_pending, "phase 5 calls the fair")
	var grid_before: Array = g.board.grid.duplicate(true)
	g.board.rise_offset = 33.0
	g.seq_level = 3
	g.seq_timer = 1.2
	g.mummy_timer = 9.0
	_open_fair(g)
	check(g.shop.visiting() and g.choosing_upgrade and not g.board.running, "the fair opens and the run is frozen")
	check(save.shop_coins == 325 and g.shop.unbanked() == 0, "the coins of this run are in the purse when it opens")
	_step(g, 2.0)
	check(g.board.rise_offset == 33.0 and g.seq_timer == 1.2 and g.mummy_timer == 9.0 and g.boss == null, "2 s later nothing moved: rise, sequence, waves")
	var ui = g.shop.visit_ui.ui
	check(ui.state == "gate" and ui.offers.size() == 3, "it waits at its gate with 3 offers")
	# skipped at the gate
	while not g.shop.visit_ui.fx._started:
		await process_frame
	g.shop.visit_ui.request_exit()
	var deadline := Time.get_ticks_msec() + 8000
	while g.shop.visiting() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(not g.shop.visiting() and not g.choosing_upgrade and g.board.running and not g.shop_pending, "skipped: the run goes on")
	var same := true
	for r in g.board.ROWS:
		for c in g.board.COLS:
			same = same and (g.board.grid[r][c] == null) == (grid_before[r][c] == null)
	check(same and g.board.rise_offset == 33.0 and g.seq_timer == 1.2, "exactly where it was")
	check(save.stat("shop_visits") == 0 and save.shop_coins == 325, "a skipped fair is not a visit and costs nothing")
	# jumping over phase 10
	_to_phase(g, 9)
	check(not g.shop_pending, "no fair on phase 9")
	_to_phase(g, 11)
	check(g.shop_pending, "a jump from phase 9 to 11 does not lose the fair of phase 10")
	_open_fair(g)
	ui = g.shop.visit_ui.ui
	g.shop.visit_ui.ui._enter_shop()
	await process_frame
	await process_frame
	check(save.stat("shop_visits") == 1, "entering counts one visit")
	# buying through the screen
	ui.offers[0] = ui._offer(Catalog.card("offering"))
	ui.offers[0].reveal = 1.0
	save.shop_coins = 200
	ui.coins = 200
	ui._try_buy(0)
	check(save.shop_coins == 120 and g.shop.level("offering") == 1, "a purchase leaves the purse at once and works at once")
	check(save.stat("shop_bought") == 1 and save.stat("shop_card_offering") == 1, "and is counted")
	ui._try_buy(0)
	check(save.shop_coins == 120, "the same offer cannot be bought twice")
	ui._try_reroll()
	check(save.shop_coins == 80 and ui.offers.size() == 3, "a new draw costs 40")
	check(ui.ad_ready, "the draw by ad is on the counter")
	ui.free_reroll()
	check(save.shop_coins == 80 and not ui.ad_ready, "the draw by ad is free and leaves the counter")
	var ids: Array = ui.offers.map(func(o): return o.id)
	ui.free_reroll()
	check(ui.offers.map(func(o): return o.id) == ids, "only once per visit")
	check(not ids.has("offering"), "a card at its maximum leaves the offers")
	await _drop(g)
	# Journey stages have no fair; the same seed brings the same offers (daily event)
	var j = _game("ra", {}, false, "ra_1")
	j.score = 200000
	j._check_phase()
	check(not j.shop_pending, "no fair in a Journey stage")
	await _drop(j)
	var daily = load("res://scripts/modes/daily_event.gd")
	daily.forced_now = int(Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 12, "day": 22, "hour": 13, "minute": 0, "second": 0}))
	var firsts := []
	for i in 2:
		var d = _game("ra", {}, true)
		_to_phase(d, 5)
		d.shop.rng.randi()
		d.rng_relics.randi()
		_open_fair(d)
		firsts.append(d.shop.visit_ui.ui.offers.map(func(o): return o.id))
		await _drop(d)
	check(firsts[0] == firsts[1] and firsts[0].size() == 3, "daily event: everyone gets the same first offers %s" % [firsts[0]])
	daily.forced_now = -1


## Takes card `i` of an open choice as soon as it lets.
func _take(layer, i: int) -> void:
	while not layer.can_pick():
		await process_frame
	layer.choose(i)
	layer.finish()


## Phase 10 with everything at once: reward ribbon (relic and spell), fair ribbon, boss, one after the other.
func _test_order() -> void:
	for god in ["ra", "anubis"]:
		save._reset_fields()
		var journey = load("res://scripts/journey.gd")
		var trials: bool = journey.boss_trials
		journey.boss_trials = true
		var g = _game(god)
		g.phase = 9
		g.score = data.phase_start_points(10)
		g._check_phase()
		g.relic_offers_pending = 1
		g.spells.next_upgrade_score = g.score
		var seen := []
		_step(g, g.phase_hold - 0.2)
		check(not g.choosing_upgrade and g.boss == null, "%s: the phase banner is read first" % god)
		_step(g, 0.3)
		check(g.rewards.showing == "reward" and g.boss == null, "%s: the reward ribbon comes before the boss" % god)
		if g.rewards.showing == "reward":
			seen.append("reward")
			check(g.rewards.items.size() == 2 and String(g.rewards.items[0].kind) == "relic" and String(g.rewards.items[1].kind) == "spell",
				"%s: the reward ribbon carries the relic and the spell" % god)
			check(g.rewards.tap() and g.reward_layer != null and g.boss == null, "%s: the reward ribbon opens the reward screen" % god)
			var picks := []
			for i in g.rewards.items.size():
				picks.append(String(g.rewards.options(i)[0]))
			g.rewards.take_all(picks)
			var layer = g.reward_layer
			layer.closed.emit()
			layer.free()
		for i in 60:
			if g.rewards.showing == "fair":
				break
			_step(g, DT)
		if g.rewards.showing == "fair":
			check(g.boss == null, "%s: the boss waits for the fair ribbon" % god)
			seen.append("fair")
			check(g.rewards.tap() and g.shop.visiting() and g.boss == null, "%s: the fair ribbon opens the fair" % god)
			_step(g, 1.0)
			check(g.boss == null, "%s: the boss waits for the fair" % god)
			while not g.shop.visit_ui.fx._started:
				await process_frame
			g.shop.visit_ui.request_exit()
			var deadline := Time.get_ticks_msec() + 8000
			while g.shop.visiting() and Time.get_ticks_msec() < deadline:
				await process_frame
		var can: bool = load("res://scripts/boss_fight.gd").can_fight(journey.BOSSES[god])
		if can:
			_step(g, 2.0, func(): return g.boss_notice != null)
			check(g.boss_notice != null and g.boss == null, "%s: the notice of the boss comes after the stops" % god)
			_step(g, 8.0, func(): return g.boss_scene != null or g.boss != null)
			_step(g, 8.0, func(): return g.boss != null)
		else:
			_step(g, 0.2)
		if g.boss != null:
			seen.append("boss")
		check(seen == (["reward", "fair", "boss"] if can else ["reward", "fair"]), "%s: the stops of phase 10 come in order %s" % [god, seen])
		journey.boss_trials = trials
		await _drop(g)


func _test_rising() -> void:
	var g = _game()
	var b = g.board
	b.types = 6
	for spec in [["rainbow", "wild", [10, 8, 6, 4]], ["eclipse", "eclipse", [15, 13, 10, 8]], ["vessel", "vessel", [13, 10, 7, 5]], ["ink", "livingink", [15, 13, 10, 7, 5]]]:
		g.shop.owned.clear()
		for lv in spec[2].size():
			g.shop.gain(spec[0], lv + 1)
			var at := []
			for i in 200:
				b._new_next_row()
				if b.next_specials.values().has(spec[1]):
					at.append(i)
			var gaps := {}
			for i in range(1, at.size()):
				gaps[at[i] - at[i - 1]] = true
			check(at[0] == 0 and gaps.keys() == [spec[2][lv]], "%s level %d: the first in the next row, then 1 every %d" % [spec[0], lv + 1, spec[2][lv]])
	g.shop.owned = {"rainbow": 4, "eclipse": 4, "vessel": 4, "ink": 5}
	b.coin_every = 5
	var clash := 0
	var lined := 0
	for i in 400:
		b._new_next_row()
		if b.next_specials.has(b.next_coin_col):
			clash += 1
		for c in b.next_specials:
			if b.next_specials[c] == "vessel":
				if g.shop._lines_up(c, b.next_row[c]) or not (b.next_row[c] in g.shop._vessel_symbols()):
					lined += 1
	check(clash == 0, "never in the column of the coin")
	check(lined == 0, "a vessel carries the symbol of a spell and never rises already in a line")
	b.next_specials = {2: "eclipse", 4: "wild"}
	b._shift_up()
	check(b.grid[b.ROWS - 1][2].sp == "eclipse" and b.grid[b.ROWS - 1][4].sp == "wild", "the block enters with its row")
	# the wildcard closes a match with anything that matches
	var closes := func(x: String, y: String) -> bool:
		_fill(b, ["1.....", "0531.."])
		var row: Array = b.grid[b.ROWS - 1]
		row[0] = b.new_block(3)
		row[0].sp = x
		row[1] = b.new_block(0)
		row[1].sp = "wild"
		row[2] = b.new_block(3 if y != "ink" else 1)
		row[2].sp = y
		row[3] = b.new_block(4)
		b._resolve_wildcards()
		return b.find_matches().size() == 3
	var all := true
	for sp in ["", "coin", "radiant", "sand", "metal", "eclipse", "vessel", "livingink", "ink", "wild"]:
		if not closes.call("", sp):
			all = false
			print("   wild does not close with ", sp)
	check(all, "the rainbow closes a match with any block that matches")
	await _drop(g)


func _test_eclipse() -> void:
	var g = _game()
	var b = g.board
	_fill(b, ["......", "1.1..5", "0100.4"])
	b.grid[b.ROWS - 2][1] = null
	b.grid[b.ROWS - 1][0].sp = "eclipse"
	b.rise_speed = 40.0
	g.seq_level = 2
	g.seq_timer = 1.5
	g.mummy_timer = 50.0
	b.grid[b.ROWS - 1][1].t = 5
	b.grid[b.ROWS - 1][1] = b.new_block(0)   # the line of the eclipse's symbol
	var sc: int = g.score
	_step(g, 0.1)
	check(g.shop.eclipse_left > 2.8 and b.time_stop, "matching the black block with its symbol stops time")
	var rise: float = b.rise_offset
	var seq: float = g.seq_timer
	var wave: float = g.mummy_timer
	_step(g, 2.6)
	check(b.rise_offset == rise and g.seq_timer == seq and g.mummy_timer == wave, "for 3 s: the rise, the sequence and the waves stand still")
	check(g.score > sc and b.grid[b.ROWS - 2][0] == null and b.grid[b.ROWS - 1][0] != null and int(b.grid[b.ROWS - 1][0].t) == 1, "while matches and falls go on")
	_step(g, 0.6)
	check(g.shop.eclipse_left == 0.0 and not b.time_stop, "3 s later time is back")
	_step(g, 1.5)
	check(b.rise_offset > rise, "and the stack rises again")
	# destroyed by a spell: no match, no stop
	_fill(b, ["012345"])
	b.grid[b.ROWS - 1][2].sp = "eclipse"
	b.destroy_cells([Vector2i(2, b.ROWS - 1)], "sun_beam", false)
	_step(g, 0.1)
	check(g.shop.eclipse_left == 0.0, "destroyed by a spell it does not stop time")
	await _drop(g)


func _test_vessel() -> void:
	for god in ["ra", "anubis"]:
		var g = _game(god)
		var b = g.board
		for sid in g.spells.order:
			g.spells.spells[sid].charge = 5.0
			g.spells.spells[sid].cooldown = 4.0
			var t := int(data.spell_def(sid).symbol)
			_fill(b, ["%d%d%d..." % [t, t, t]])
			b.grid[b.ROWS - 1][1].sp = "vessel"
			_step(g, 1.0)
			if g.spells.get_charge(sid) < 100.0 or g.spells.get_cooldown(sid) > 0.0:
				check(false, "%s: the vessel fills %s" % [god, sid])
		check(g.spells.order.all(func(s): return g.spells.is_ready(s)), "%s: each vessel fills its own spell completely" % god)
		if god == "anubis":
			g.spells.cast_linen_wrap(b)
			_fill(b, ["012345"])
			b.grid[b.ROWS - 1][5].sp = "vessel"
			b.destroy_cells([Vector2i(5, b.ROWS - 1)], "duat_flames", false)
			_step(g, 1.0)
			check(g.spells.get_charge("linen_wrap") == 0.0, "the bandages do not recharge while they hold the top")
			_step(g, 5.0)
			check(g.spells.get_charge("linen_wrap") == 100.0, "their vessel fills them as soon as they let go")
		await _drop(g)


func _test_ink() -> void:
	var g = _game()
	var b = g.board
	b.rise_speed = 0.0
	# middle column: the player chooses
	_fill(b, ["..2...", "..2...", ".52...", ".03144", ".41305"])
	b.grid[b.ROWS - 4][2].sp = "livingink"
	_step(g, 1.3)
	check(not g.shop.ink_choice.is_empty() and not b.running, "the board waits for a side")
	check(g.shop.ink_choice.c == 2 and g.shop.ink_choice.under == 2, "and knows the 2 rows below the ink")
	g.shop.choose_side(-1)
	check(b.running and b.grid[b.ROWS - 1][1].t == 1 and b.grid[b.ROWS - 1][2].t == 4 and b.grid[b.ROWS - 2][1].t == 3 and b.grid[b.ROWS - 2][2].t == 0,
		"every symbol below trades places with the column on the left")
	_step(g, 1.0)
	# the pause under the waiting ink is still the pause
	_fill(b, ["..2...", "..2...", ".52...", ".03144", ".41305"])
	b.grid[b.ROWS - 4][2].sp = "livingink"
	_step(g, 1.3)
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = true
	ev.position = g.shop._ink_catcher.get_global_transform().affine_inverse() * g.hudb_pause.get_global_rect().get_center()
	g.shop._ink_catcher.gui_input.emit(ev)
	check(g.paused and not g.shop.ink_choice.is_empty(), "a tap on the pause button pauses, it does not choose a side")
	if g.paused:
		g._toggle_pause()
	g.shop.choose_side(1)
	_step(g, 1.0)
	# no answer: the side that matches
	_fill(b, ["..2...", "..2...", ".52...", ".034.4", ".11405"])
	b.grid[b.ROWS - 4][2].sp = "livingink"
	b.grid[b.ROWS - 2][3] = b.new_block(5)
	b.grid[b.ROWS - 1][3] = b.new_block(3)
	b.grid[b.ROWS - 2][4] = b.new_block(4)
	b.grid[b.ROWS - 2][5] = b.new_block(4)
	b.grid[b.ROWS - 2][2] = b.new_block(4)
	var sc: int = g.score
	_step(g, 1.3)
	_step(g, 3.2)
	check(g.shop.ink_choice.is_empty(), "3 s without an answer: the ink chooses by itself")
	_step(g, 0.6)
	check(g.score > sc + 30, "the side that makes a match")
	# edge: automatic
	_fill(b, ["2.....", "2.....", "2.....", "31....", "05...."])
	b.grid[b.ROWS - 5][0].sp = "livingink"
	_step(g, 1.35)
	check(g.shop.ink_choice.is_empty() and b.grid[b.ROWS - 1][0].t == 5 and b.grid[b.ROWS - 1][1].t == 0, "at the edge it is automatic")
	# the ink block of the waves is another one
	_fill(b, ["22....", "014353"])
	b.grid[b.ROWS - 1][2].sp = "livingink"
	b.grid[b.ROWS - 1][2].t = 4
	check(b.ink_count() == 0 and b.find_matches().is_empty(), "it is not the ink block of the waves: it only matches its symbol")
	# rocks, mummies and seals do not move
	_fill(b, ["..2...", "..2...", "..2...", ".0314.", ".4135."])
	b.grid[b.ROWS - 1][1].sp = "scale"
	check(g.shop.ink_rows(2, 1, 2) == [b.ROWS - 2], "a rock below stays where it is")
	await _drop(g)


func _test_numbers() -> void:
	var g = _game()
	var b = g.board
	g.shop.gain("chisel", 1)
	check(b.rock_hits == 8 and b.mummy_hits == 3, "Obsidian Chisel: rocks 10 -> 8 taps, mummies 5 -> 3")
	g.shop.gain("chisel", 2)
	check(b.rock_hits == 6 and b.mummy_hits == 1, "a second copy: 6 and 1")
	check(not g.shop.can_offer("chisel"), "and no third one is offered")
	_fill(b, ["012345", "543210"])
	b.grid[b.ROWS - 2][1].sp = "mummy"
	b.tap_mummy(Vector2i(1, b.ROWS - 2))
	check(b.grid[b.ROWS - 2][1] == null, "one tap breaks the mummy")
	g.relics = ["masons_chisel"]
	g._recompute_relic_mods()
	check(b.rock_hits == 2, "with the relic Mason's Chisel: 6 - 4 = 2")
	check(b.mummy_hits == 1 and b.seal_hits == 4, "Mason's Chisel + 2 Obsidian Chisel copies: mummy 3 - 4 -> 1 and seal stays 4")
	g.shop.gain("chisel", 1)
	check(b.rock_hits == 4 and b.mummy_hits == 1, "Mason's Chisel + 1 copy: rock 6 - 2 = 4 and mummy 3 - 2 = 1")
	g.shop.gain("chisel", 2)
	check(g.shop.coins_paid(5) == 5, "a coin block pays 5")
	g.shop.gain("offering", 1)
	check(g.shop.coins_paid(5) == 8 and g.shop.coins_paid(2) == 3 and g.shop.coins_paid(15) == 23, "Nile Offering: +50%, rounded up")
	check(is_equal_approx(b.radiant_rate, 0.08), "radiant stones: 8% per row")
	g.shop.gain("ra_blessing", 1)
	check(is_equal_approx(b.radiant_rate, 0.16), "Blessing of Ra: 16%")
	b.radiant_rate = 1.0
	var radiants := 0
	for i in 60:
		b.next_coin_col = i % b.COLS
		b.next_specials = {(i + 1) % b.COLS: "eclipse", (i + 2) % b.COLS: "wild"}
		b._shift_up()
		radiants += b.grid[b.ROWS - 1].filter(func(x): return x.sp == "radiant").size()
	check(radiants == 60, "a coin or a shop block in the way does not eat the radiant stone (%d of 60)" % radiants)
	g._recompute_relic_mods()
	for i in 3:
		g.shop.gain("radiant_heart", i + 1)
		check(is_equal_approx(g.spells.radiant_charge_mult(), 2.5 + i), "Radiant Heart x%d: %.1f times the charge" % [i + 1, 2.5 + i])
	# Echo of Isis
	g.spells.spells["divine_light"].charge = 0.0
	g.shop.on_drawing("divine_light", "perfect")
	check(g.spells.get_charge("divine_light") == 0.0, "without Echo of Isis a drawing returns nothing")
	g.shop.gain("isis_echo", 1)
	g.shop.on_drawing("divine_light", "good")
	check(g.spells.get_charge("divine_light") == 0.0, "with it, GOOD returns nothing")
	g.shop.on_drawing("divine_light", "perfect")
	check(g.spells.get_charge("divine_light") == 25.0, "PERFECT returns 25%")
	# Blacksmith's Blow
	g.score = 0
	g.tile_gold = 0
	_fill(b, ["012345", "543210"])
	b.grid[b.ROWS - 2][1].sp = "scale"
	for i in 2:
		b.tap_rock(Vector2i(1, b.ROWS - 2))
	check(g.score == 0 and g.tile_gold == 0, "a broken rock pays nothing by itself")
	g.shop.gain("blacksmith", 1)
	b.grid[b.ROWS - 2][2].sp = "scale"
	b.tap_rock(Vector2i(2, b.ROWS - 2))
	check(g.score == 0, "only when it breaks")
	b.tap_rock(Vector2i(2, b.ROWS - 2))
	check(g.score == 250 and g.tile_gold == 10, "Blacksmith's Blow: +250 points and +10 gold for a rock")
	b.grid[b.ROWS - 2][3].sp = "mummy"
	b.tap_mummy(Vector2i(3, b.ROWS - 2))
	check(g.score == 500 and g.tile_gold == 20, "and for a mummy")
	b.grid[b.ROWS - 2][4].sp = "mummy"
	b.destroy_cells([Vector2i(4, b.ROWS - 2)], "sun_beam", false)
	var before: int = g.score
	_step(g, 0.8)
	check(g.tile_gold == 30 and g.score == before + 250, "a spell counts too")
	await _drop(g)
	# Anubis: every card does something
	var a = _game("anubis")
	a.board.types = 6
	check(Catalog.CARDS.all(func(c): return a.shop.can_offer(c.id)), "Anubis: no card is useless")
	for sid in a.spells.order:
		a.spells.spells[sid].level = 3
	check(not a.shop.can_offer("spell_level"), "Spell Level leaves the offers when every spell is at its maximum")
	await _drop(a)


func _test_level_card() -> void:
	save._reset_fields()
	save.shop_coins = 500
	var g = _game("anubis")
	_to_phase(g, 5)
	_open_fair(g)
	var ui = g.shop.visit_ui.ui
	ui._enter_shop()
	ui.offers[1] = ui._offer(Catalog.card("spell_level"))
	ui.offers[1].reveal = 1.0
	ui._try_buy(1)
	check(save.shop_coins == 385 and ui.locked and bool(g.shop.visit.level), "Spell Level: paid, the choice is owed")
	await create_timer(1.2, true, false, true).timeout
	check(g.upgrade_layer != null, "the upgrade cards come up over the fair")
	check(g.upgrade_layer.cards.map(func(c): return c.id) == g.spells.order, "with the 4 spells")
	await _take(g.upgrade_layer, 3)
	check(g.spells.get_level("duat_flames") == 2 and not bool(g.shop.visit.level), "the chosen spell goes up 1 level")
	check(g.shop.visiting() and g.choosing_upgrade and not g.board.running and not ui.locked, "and the fair is still open, the run still frozen")
	await _drop(g)


## The app is closed at each step of a visit: nothing lost, nothing twice.
func _test_restore() -> void:
	save._reset_fields()
	save.clear_all_runs()
	save.shop_coins = 400
	var g = _game()
	g.run_coins = 60
	_to_phase(g, 5)
	_open_fair(g)
	var uid: int = g.shop.uid
	var ui = g.shop.visit_ui.ui
	var ids: Array = ui.offers.map(func(o): return o.id)
	var run1: Dictionary = save.load_run()
	check(bool(run1.counters.shop_pending) and not run1.shop.visit.is_empty(), "the run file knows the fair is open")
	await _drop(g)
	save.load_data()
	check(save.shop_coins == 460, "closed at the gate: the purse is on disk")
	g = _game("ra", save.load_run())
	g.rewards.tick(0.0)
	check(g.shop.uid == uid and g.shop.visiting(), "the resumed run opens the fair again")
	ui = g.shop.visit_ui.ui
	check(save.shop_coins == 460 and g.shop.unbanked() == 0, "its coins are not banked twice")
	check(ui.offers.map(func(o): return o.id) == ids, "with the same offers")
	ui._enter_shop()
	ui.offers[0].reveal = 1.0
	if ids[0] == "spell_level":
		ui.offers[0] = ui._offer(Catalog.card("rainbow"))
		ui.offers[0].reveal = 1.0
	var id: String = ui.offers[0].id
	var stale: Dictionary = save.load_run()
	ui._try_buy(0)
	var coins: int = save.shop_coins
	check(coins < 460, "bought %s" % id)
	await _drop(g)
	# killed between the two files: the profile has the purchase, the run file does not
	save.save_run(stale)
	save.load_data()
	check(save.shop_coins == coins, "the profile keeps the payment")
	g = _game("ra", save.load_run())
	g.rewards.tick(0.0)
	check(g.shop.level(id) == 1, "and the card, even with an older run file")
	ui = g.shop.visit_ui.ui
	ui._enter_shop()
	check(bool(ui.offers[0].sold), "its offer is still marked as bought")
	check(save.shop_coins == coins, "nothing is paid twice")
	g.shop.visit_ui._on_ad()
	check(not ui.ad_ready, "the ad draw was used")
	ids = ui.offers.map(func(o): return o.id)
	await _drop(g)
	g = _game("ra", save.load_run())
	g.rewards.tick(0.0)
	ui = g.shop.visit_ui.ui
	check(not ui.ad_ready and ui.offers.map(func(o): return o.id) == ids, "a used ad draw does not come back")
	while not g.shop.visit_ui.fx._started:
		await process_frame
	g.shop.visit_ui.request_exit()
	var deadline := Time.get_ticks_msec() + 8000
	while g.shop.visiting() and Time.get_ticks_msec() < deadline:
		await process_frame
	# killed while the curtain falls: the profile knows the visit ended, the run file still has the fair open
	await _drop(g)
	save.save_run(stale)
	save.load_data()
	g = _game("ra", save.load_run())
	check(not g.shop.visiting() and not g.shop_pending, "a fair that was left does not open again from an older run file")
	g.shop.next_in["rainbow"] = 3
	g.shop.owned["rainbow"] = 2
	g.board.next_specials = {1: "vessel"}
	g.shop.eclipse_left = 1.5
	g.shop.ink_queue = [{"c": 3, "under": 4, "mark": g.board.rows_in}]
	g.board.grid[g.board.ROWS - 1][0] = g.board.new_block(2)
	g.board.grid[g.board.ROWS - 1][0].sp = "eclipse"
	g._save_run()
	await _drop(g)
	g = _game("ra", save.load_run())
	check(not g.shop.visiting() and not g.shop_pending, "after leaving, the fair does not open again")
	check(g.shop.level(id) >= 1 and g.shop.level("rainbow") == 2 and g.shop.next_in["rainbow"] == 3, "cards and row counters are resumed")
	check(g.board.next_specials == {1: "vessel"} and is_equal_approx(g.shop.eclipse_left, 1.5) and g.shop._under(g.shop.ink_queue[0]) == 4
		and g.board.grid[g.board.ROWS - 1][0].sp == "eclipse", "so are the block coming up, the stopped time, the waiting ink and the blocks on the board")
	await _drop(g)


func _test_purse() -> void:
	var sums := []
	for by_file in [false, true]:
		save._reset_fields()
		save.clear_all_runs()
		var g = _game()
		g.run_coins = 30
		_to_phase(g, 5)
		_open_fair(g)
		save.shop_coins -= 10
		g.shop.leave_visit()
		g.choosing_upgrade = false
		g.run_coins = 42
		g._save_run()
		if by_file:
			g.finalized = true
			save.close_suspended(false)
		else:
			g._finalize_run()
		sums.append(save.shop_coins)
		if not by_file:   # a continue after the results: the end comes a second time
			g.finalized = false
			g.run_coins += 5
			g._finalize_run()
			check(save.shop_coins == 37, "a run that goes on after its results only adds the new coins (%d)" % save.shop_coins)
		await _drop(g)
	check(sums == [32, 32], "the coins of the run are paid once: 30 at the fair - 10 spent + 12 at the end %s" % [sums])
	save.save_data()
	save.shop_ledger = {}
	save.load_data()
	check(not save.shop_ledger.is_empty(), "the ledger is in the profile file")
	save._reset_fields()
	save.clear_all_runs()
