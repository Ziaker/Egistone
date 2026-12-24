extends SceneTree
## BUG 40: paid reroll, free draw and ad request refuse without charging, wiping offers or burning the ad draw
##         when no card can be rolled.
## BUG 45: a stale selection index must not index offers out of bounds after a reroll shrinks the offers.
## Run: godot --headless --path . -s res://tests/test_audit_extra.gd -- --fresh

const ShopUiScript = preload("res://scripts/ui/shop_ui.gd")
const ShopFeiraFxScript = preload("res://scripts/ui/shop_feira_fx.gd")
const Catalog = preload("res://scripts/ui/shop_catalog.gd")

var passes := 0
var fails := 0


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


func _run() -> void:
	await process_frame
	await _test_bug40()
	await _test_bug45()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _only_id(id: String, wanted: String) -> bool:
	return id == wanted


func _test_bug40() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var owned := {}
	for c in Catalog.CARDS:
		owned[c.id] = Catalog.max_tier(c)
	owned["rainbow"] = Catalog.max_tier(Catalog.card("rainbow")) - 1
	var can_offer := Callable(self, "_only_id").bind("rainbow")
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var shop = ShopUiScript.new()
	layer.add_child(shop)
	shop.setup_run(10000, 5, owned, rng, can_offer, [], [])
	check(shop.offers.size() == 1 and String(shop.offers[0].id) == "rainbow",
		"BUG 40: only the last eligible card is offered")
	shop._enter_shop()
	shop.offers[0].reveal = 1.0
	shop._try_buy(0)
	check(int(owned.get("rainbow", 0)) == Catalog.max_tier(Catalog.card("rainbow")),
		"BUG 40: the last eligible card was bought")
	check(bool(shop.offers[0].sold), "BUG 40: bought card is marked sold")
	var coins_before: int = shop.coins
	var rerolled_n := [0]
	shop.rerolled.connect(func(): rerolled_n[0] += 1)
	var deny_before: int = shop.deny_n
	shop._try_reroll()
	check(shop.coins == coins_before, "BUG 40: an exhausted reroll charges nothing (%d -> %d)" % [coins_before, shop.coins])
	check(shop.offers.size() == 1 and bool(shop.offers[0].sold), "BUG 40: the offers are not wiped")
	check(rerolled_n[0] == 0, "BUG 40: the refused reroll does not commit the visit")
	check(shop.deny_n == deny_before + 1 and shop.deny_kind == "reroll", "BUG 40: the refused reroll is denied")
	shop.ad_ready = true
	var ad_n := [0]
	shop.ad_requested.connect(func(): ad_n[0] += 1)
	shop._try_ad()
	check(ad_n[0] == 0, "BUG 40: the free draw is not requested with nothing to roll")
	shop.free_reroll()
	check(shop.ad_ready and shop.coins == coins_before and shop.offers.size() == 1,
		"BUG 40: the free draw is not burned and offers stay")
	layer.queue_free()
	await process_frame


func _test_bug45() -> void:
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var owned := {}
	for c in Catalog.CARDS:
		owned[c.id] = Catalog.max_tier(c)
	var allowed: Array = []
	for c in Catalog.CARDS:
		if allowed.size() < 3:
			allowed.append(String(c.id))
			owned[c.id] = Catalog.max_tier(c) - 1
	var ids_ok := func(id: String) -> bool: return allowed.has(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var shop = ShopUiScript.new()
	layer.add_child(shop)
	shop.setup_run(10000, 5, owned, rng, ids_ok, [], [])
	check(shop.offers.size() == 3, "BUG 45: three offers rolled")
	var fx = ShopFeiraFxScript.new()
	fx.shop = shop
	shop.add_child(fx)
	for i in 3:
		await process_frame
	fx.set_process(false)
	fx._veil_mode = ""
	fx._exiting = false
	shop._enter_shop()
	shop.offers[0].reveal = 1.0
	shop._try_buy(0)
	check(bool(shop.offers[0].sold), "BUG 45: one card bought, pool shrinks to 2")
	var coins_before: int = shop.coins
	shop._try_reroll()
	check(shop.coins == coins_before - Catalog.REROLL_COST and shop.offers.size() == 2,
		"BUG 45: paid reroll leaves 2 offers")
	# stale selection index 2 (hovered the rightmost card before the reroll)
	fx._sel_target = 2
	fx._sel_anim[2] = 0.5
	fx._focus.visible = true
	fx._update_focus()
	check(not fx._focus.visible, "BUG 45: stale selection index 2 does not crash the focus veil")
	fx._draw_selection(2, 0.5)
	fx._sel_anim[2] = 0.0
	fx._sel_target = 0
	fx._sel_anim[0] = 0.6
	fx._update_focus()
	check(fx._focus.visible, "BUG 45: a valid selection still shows the focus veil")
	layer.queue_free()
	await process_frame
