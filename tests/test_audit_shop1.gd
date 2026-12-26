extends SceneTree
## BUG 39: resuming a fair visit at the Spell Level pick keeps the bought offers sold and unbuyable.
## Run: godot --headless --path . -s res://tests/test_audit_shop1.gd -- --fresh

const Catalog = preload("res://scripts/ui/shop_catalog.gd")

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
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _game(god := "ra", resume := {}):
	var g = load("res://scripts/game_3d.gd").new(god, false, resume, "")
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active:
		g.skip_intro()
	for k in ["apep_timer", "mummy_timer", "sand_timer", "seal_timer", "ink_timer", "metal_timer"]:
		g.set(k, 1e6)
	return g


func _drop(g) -> void:
	await process_frame
	g.queue_free()
	await process_frame


## Goes to the fair's ribbon and taps it, as the run does.
func _open_fair(g) -> void:
	for i in 60:
		if g.rewards.showing == "fair":
			break
		g.rewards.tick(1.0 / 30.0)
	g.rewards.tap()


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	data = root.get_node("Data")
	root.get_node("Settings").set_value("language", "pt_BR")
	save._reset_fields()
	save.clear_all_runs()
	save.shop_coins = 500
	var g = _game()
	g.score = data.phase_start_points(5)
	g.spells.next_upgrade_score = 1 << 30
	g._check_phase()
	g.relic_offers_pending = 0
	g.phase_hold = 0.0
	_open_fair(g)
	check(g.shop.visiting(), "the fair opens on phase 5")
	var ui = g.shop.visit_ui.ui
	ui._enter_shop()
	ui.offers[0] = ui._offer(Catalog.card("offering"))
	ui.offers[0].reveal = 1.0
	ui.offers[1] = ui._offer(Catalog.card("spell_level"))
	ui.offers[1].reveal = 1.0
	ui.coins = 500
	save.shop_coins = 500
	ui._try_buy(0)
	ui._try_buy(1)
	check(bool(g.shop.visit.level), "Spell Level bought: the pick is owed")
	check(bool(ui.offers[0].sold) and bool(ui.offers[1].sold), "both bought offers are sold before the app closes")
	await create_timer(1.2, true, false, true).timeout
	check(g.upgrade_layer != null, "the spell pick is open")
	await _drop(g)
	save.load_data()
	g = _game("ra", save.load_run())
	g.rewards.tick(0.0)
	check(g.shop.visiting(), "the resumed run opens the fair again")
	ui = g.shop.visit_ui.ui
	check(ui.state == "shop" and bool(ui.locked), "the fair is back on the spell pick")
	check(bool(ui.offers[0].sold) and bool(ui.offers[1].sold), "the bought offers are still sold right after resuming")
	var layer = g.upgrade_layer
	var deadline := Time.get_ticks_msec() + 8000
	while layer != null and not layer.can_pick() and Time.get_ticks_msec() < deadline:
		await process_frame
	check(layer != null and layer.can_pick(), "the spell pick lets the player choose")
	layer.choose(0)
	layer.finish()
	check(not bool(g.shop.visit.level) and not bool(ui.locked), "the pick closes and unlocks the fair")
	await create_timer(0.8, true, false, true).timeout
	var coins_before: int = ui.coins
	ui._try_buy(0)
	check(ui.coins == coins_before and int(g.shop.level("offering")) == 1, "a sold offer of this visit cannot be bought again")
	check(bool(ui.offers[0].sold) and bool(ui.offers[1].sold), "the bought offers stay sold after the pick")
	await _drop(g)
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)