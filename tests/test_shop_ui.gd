extends SceneTree
## Shop prototype checks (Loja, 2026-12-19): catalogue/prices, default style B (Feira do Nilo), C preserved for
## later, and TextGuard audit with zero text violations across gate, open shop, sold+toast and rerolled states.
##   godot --headless --path . -s res://tests/test_shop_ui.gd

const ShopUiScript = preload("res://scripts/ui/shop_ui.gd")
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
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _audit(shop, tag: String) -> int:
	await _frames(3)
	var v: Array = TextGuard.audit(shop, Rect2(0, 0, 720, 1280))
	check(v.is_empty(), "TextGuard audit 0 violations: %s" % tag)
	for d in v:
		print("   ", d.get("kind", "?"), " | ", d.get("text", ""), " | X ", d.get("other_text", ""))
	return v.size()


func _run() -> void:
	root.get_node("Locale").apply("pt_BR")
	# catalogue
	check(Catalog.CARDS.size() == 11, "catalogue has 11 shop cards")
	check(Catalog.REROLL_COST == 40, "reroll costs 40 shop coins")
	var cats := {}
	for c in Catalog.CARDS:
		cats[c.get("cat", "")] = true
		check(not (c.get("prices", []) as Array).is_empty(), "%s has prices" % c.id)
	check(cats.has("orange") and cats.has("green") and cats.has("purple"), "orange, green and purple cards exist")
	check(Catalog.max_tier(Catalog.card("chisel")) == 2, "Obsidian Chisel stacks 2 times")
	check(Catalog.max_tier(Catalog.card("rainbow")) == 4 and Catalog.max_tier(Catalog.card("eclipse")) == 4, "Rainbow/Eclipse have 4 tiers")
	check(Catalog.max_tier(Catalog.card("vessel")) == 4 and Catalog.max_tier(Catalog.card("ink")) == 5, "Spell Vessel 4 / Living Ink 5 tiers")
	check(Catalog.max_tier(Catalog.card("spell_level")) == 8, "Spell Level has one purchase per spell upgrade")
	var rh: Dictionary = Catalog.card("radiant_heart")
	check(Catalog.max_tier(rh) == 3 and Catalog.tier_text(rh, 0) == "carga 2,5×"
		and Catalog.tier_text(rh, 1) == "carga 3,5×" and Catalog.tier_text(rh, 2) == "carga 4,5×",
		"Coração Radiante: 3 stacks (+1x each; 1.5x base -> 2.5x/3.5x/4.5x) and caption shows only the current value")

	# default style = 2 (Feira do Nilo); style 3 kept for later
	var layer := CanvasLayer.new()
	root.add_child(layer)
	var shop = ShopUiScript.new()
	layer.add_child(shop)
	shop.setup(2, 380, 5, 11)
	shop.position = Vector2.ZERO
	await _frames(3)
	check(shop.style == 2 and shop.state == "gate", "default style is Feira do Nilo (2) at the gate prompt")
	await _audit(shop, "gate B")

	shop._enter_shop()
	await _frames(50)
	check(shop.state == "shop" and shop.offers.size() == 3, "shop opens with exactly 3 offers")
	await _audit(shop, "shop open B")

	var c0: Dictionary = shop.offers[0].card
	var p0 := Catalog.next_price(c0, 0)
	var coins0: int = shop.coins
	shop._try_buy(0)
	check(shop.coins == coins0 - p0 and bool(shop.offers[0].sold) and int(shop.owned.get(c0.id, 0)) == 1,
		"buying deducts the card price and marks it sold (%s −%d)" % [c0.id, p0])
	shop.toast_t = 2.0
	await _audit(shop, "sold + toast B")

	var coins1: int = shop.coins
	shop._try_reroll()
	check(shop.coins == coins1 - 40, "reroll deducts 40 shop coins")
	await _frames(50)
	await _audit(shop, "rerolled B")

	shop._close_shop()
	check(shop.state == "closed", "closing the shop works")

	# C is still available for later (style 3 setup runs; only gate state checked here)
	var shop_c = ShopUiScript.new()
	layer.add_child(shop_c)
	shop_c.setup(3, 380, 5, 11)
	await _frames(3)
	check(shop_c.style == 3 and shop_c.state == "gate", "option C (Mercado do Ocaso, style 3) preserved")

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
