extends SceneTree
## Audit bugs 42, 43 and 44 of the fair (Feira do Nilo): a resumed/kept offer must not replay the
## purchase FX; a paid reroll on a slow frame (or right after another one) must still play its cue,
## coins, scroll and slip roll to the new balance; a decaying slot-2 selection must not index a
## shorter offer list. Run:
##   godot --headless --path . -s res://tests/test_audit_shop2.gd -- --fresh

const ShopUiScript = preload("res://scripts/ui/shop_ui.gd")
const FeiraFx = preload("res://scripts/ui/shop_feira_fx.gd")
const TIMEOUT_S := 90.0

var passes := 0
var fails := 0


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _initialize() -> void:
	var killer := create_timer(TIMEOUT_S, true, false, true)
	killer.timeout.connect(func():
		print("TIMEOUT: test_audit_shop2 exceeded %.0f s" % TIMEOUT_S)
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await _test_kept_enter()
	await _test_start_in_shop()
	await _test_reroll_slow_frame()
	await _test_selection_short_offers()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_kept_enter() -> void:
	var shop = ShopUiScript.new()
	root.add_child(shop)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	shop.setup_run(300, 5, {}, rng, Callable(), ["chisel", "rainbow", "eclipse"], [true, false, false])
	var fx = FeiraFx.new()
	fx.shop = shop
	shop.add_child(fx)
	await _frames(2)
	check(shop.offers.size() == 3 and bool(shop.offers[0].kept) and not bool(shop.offers[0].sold),
		"kept offer waits unsold at the gate")
	var buy0 := int(fx.plays.get("buy", 0))
	shop._enter_shop()
	await _frames(2)
	check(shop.state == "shop" and bool(shop.offers[0].sold), "entering the fair marks the kept offer sold")
	check(int(fx.plays.get("buy", 0)) == buy0, "kept offer does not replay the purchase cue on entering")
	check(fx._coins_fly.is_empty() and fx._sheens.is_empty() and fx._pending_stamps.is_empty(),
		"kept offer spawns no coins, stamp or light sweep")
	await _wait(0.9)
	shop._try_buy(1)
	await _frames(2)
	check(shop.coins == 210 and bool(shop.offers[1].sold), "buying a fresh offer still spends its price (300 -> 210)")
	check(int(fx.plays.get("buy", 0)) == buy0 + 1, "a real purchase still plays the purchase cue")
	shop.queue_free()
	await _frames(1)


func _test_start_in_shop() -> void:
	var shop = ShopUiScript.new()
	root.add_child(shop)
	shop.setup(2, 200, 5, 7)
	shop.state = "shop"
	shop.offers[0].sold = true
	shop.offers[0].sold_t = 1.0
	var fx = FeiraFx.new()
	fx.shop = shop
	shop.add_child(fx)
	await _frames(3)
	check(int(fx.plays.get("buy", 0)) == 0 and fx._coins_fly.is_empty(),
		"an offer already sold when the FX starts plays no purchase FX")
	shop.queue_free()
	await _frames(1)


func _test_reroll_slow_frame() -> void:
	var shop = ShopUiScript.new()
	root.add_child(shop)
	shop.setup(2, 500, 5, 11)
	var fx = FeiraFx.new()
	fx.shop = shop
	shop.add_child(fx)
	await _frames(2)
	shop._enter_shop()
	await _frames(2)
	shop.set_process(false)
	fx.set_process(false)
	shop._try_reroll()
	check(shop.coins == 460, "a paid reroll charges 40 (500 -> 460)")
	shop._process(0.05)
	fx._process(0.05)
	check(int(fx.plays.get("reroll", 0)) == 1, "a paid reroll on a 50 ms frame still plays the reroll cue")
	check(fx._coins_fly.size() >= 2, "a paid reroll on a 50 ms frame throws the two cost coins")
	check(fx._roll_active and fx._roll_to == 460, "a paid reroll on a 50 ms frame rolls the slip to 460")
	shop.reroll_spin = 0.0
	shop._try_reroll()
	check(shop.coins == 420, "a second paid reroll charges 40 again (460 -> 420)")
	shop._process(0.016)
	fx._process(0.016)
	check(int(fx.plays.get("reroll", 0)) == 2, "the second paid reroll also plays its cue")
	check(fx._roll_to == 420, "the second paid reroll rolls the slip to the new balance (420)")
	shop.queue_free()
	await _frames(1)


func _test_selection_short_offers() -> void:
	var shop = ShopUiScript.new()
	root.add_child(shop)
	shop.setup(2, 200, 5, 11)
	var fx = FeiraFx.new()
	fx.shop = shop
	shop.add_child(fx)
	await _frames(2)
	shop._enter_shop()
	await _wait(0.6)
	check(fx._veil_mode == "", "enter curtain finished before the selection check")
	shop.set_process(false)
	fx.set_process(false)
	shop.offers = [shop.offers[0], shop.offers[1]]
	fx._sel_anim[2] = 1.0
	fx._sel_target = -1
	shop.hover_card = -1
	fx._update_focus()
	check(not fx._focus.visible, "a decaying slot-2 selection shows no focus veil on a 2-offer list")
	fx._process(0.05)
	check(not fx._focus.visible, "the focus veil stays hidden while slot 2 decays on a 2-offer list")
	for i in 5:
		fx._process(0.05)
	check(float(fx._sel_anim[2]) == 0.0, "the slot-2 selection decays to zero with 2 offers")
	shop.queue_free()
	await _frames(1)
