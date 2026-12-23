extends Control
## The Feira do Nilo opened inside a run: hosts the approved screen (scripts/ui/shop_ui.gd style 2 + shop_feira_fx.gd) over the
## frozen board, and hands every purchase, draw and exit to scripts/modes/shop_effects.gd.

const ShopUiScript = preload("res://scripts/ui/shop_ui.gd")
const FeiraFx = preload("res://scripts/ui/shop_feira_fx.gd")
const Catalog = preload("res://scripts/ui/shop_catalog.gd")
const RunState = preload("res://scripts/run_state.gd")
const VISIT_SALT := 7331
const LEVEL_WAIT := 0.95         # the stamp and the coins of the purchase land before the spells come up

var game
var shop                         # shop_effects.gd
var ui
var fx
var _rng := RandomNumberGenerator.new()
var _leaving := false


func open(p_game, p_shop) -> void:
	game = p_game
	shop = p_shop
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var veil := ColorRect.new()   # nothing behind the fair takes a tap, on tall screens either
	veil.color = Color(0, 0, 0, 0)
	veil.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(veil)
	var v: Dictionary = shop.visit
	# the same offers for everyone in the daily event: the dice come from the run's seed and the phase, not from past visits
	_rng.seed = int(game.board_seed) + VISIT_SALT * int(v.phase)
	RunState._restore_rng(_rng, v.rng)
	ui = ShopUiScript.new()
	ui.ad_ready = bool(v.ad)
	ui.pad = maxf(0.0, (game.get_viewport().get_visible_rect().size.y - 1280.0) * 0.5)
	ui.setup_run(Save.shop_coins, int(v.phase), shop.owned.duplicate(), _rng, shop.can_offer, v.offers, v.sold)
	add_child(ui)
	fx = FeiraFx.new()
	fx.shop = ui
	ui.add_child(fx)
	ui.bought.connect(_on_bought)
	ui.rerolled.connect(_on_rerolled)
	ui.ad_requested.connect(func() -> void: game.RunRewards.watch(game, _on_ad))
	ui.closed.connect(_on_closed)
	game.hud.add_child(self)
	_note()
	shop.commit()
	if bool(v.level):
		ui.state = "shop"
		_ask_level()


func _process(_delta: float) -> void:
	if ui == null:
		return
	if ui.state == "shop" and not bool(shop.visit.get("entered", true)):
		shop.visit.entered = true
		Save.stat_add("shop_visits")
		shop.commit()
	if _leaving and fx._exit_done:
		_leaving = false
		shop.resume_run()


func request_exit() -> void:
	if not ui.locked:
		fx.request_exit()


## What the screen shows now goes to the visit record (offers, sold cards, dice, free draw).
func _note() -> void:
	shop.visit.offers = ui.offers.map(func(o): return o.id)
	shop.visit.sold = ui.offers.map(func(o): return bool(o.sold) or bool(o.kept))
	shop.visit.ad = ui.ad_ready
	shop.visit.rng = [str(_rng.seed), str(_rng.state)]


func _on_bought(id: String, copies: int) -> void:
	Save.shop_coins = ui.coins
	shop.gain(id, copies)
	shop.visit.level = id == "spell_level"
	_note()
	shop.commit()
	if id == "spell_level":
		ui.locked = true
		get_tree().create_timer(LEVEL_WAIT, true, false, true).timeout.connect(_ask_level)


func _on_rerolled() -> void:
	Save.shop_coins = ui.coins
	_note()
	shop.commit()


func _on_ad() -> void:
	if is_inside_tree():
		ui.free_reroll()


func _ask_level() -> void:
	if not is_inside_tree():
		return
	ui.locked = true
	game._open_upgrade_modal(game.spells.eligible_upgrades(), Catalog.title(Catalog.card("spell_level")), tr("SHOP_LEVEL_SUB"))


func unlock() -> void:
	ui.locked = false


func _on_closed() -> void:
	_leaving = true
	shop.leave_visit()
