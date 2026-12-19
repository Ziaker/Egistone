extends SceneTree
## Movie Maker video of the shop prototype (Loja), one visual style per run, real mouse events:
## gate prompt (after the phase card) -> ENTER -> 3 offers reveal -> hover/buy one -> reroll (40) ->
## hover/buy a new offer -> SAIR. Prototype only: effects are not yet wired to the board.
##   godot --path . --resolution 720x1280 --write-movie out.avi --fixed-fps 30 \
##       -s res://tests/probe_shop_video.gd -- --style=2|1|3
## Default style = 2 (Feira do Nilo, creator's choice). Style 3 (Mercado do Ocaso) is kept for later use.

const ShopUiScript = preload("res://scripts/ui/shop_ui.gd")

var style := 2
var shop
var layer: CanvasLayer
var bought_ids: Array = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--style="):
			style = clampi(int(a.trim_prefix("--style=")), 1, 3)
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _canvas_to_window(p: Vector2) -> Vector2:
	return root.get_final_transform() * p


func _mouse_btn(pos_canvas: Vector2, down: bool) -> void:
	var ev := InputEventMouseButton.new()
	ev.button_index = MOUSE_BUTTON_LEFT
	ev.pressed = down
	ev.position = _canvas_to_window(pos_canvas)
	ev.global_position = ev.position
	ev.button_mask = MOUSE_BUTTON_MASK_LEFT if down else 0
	Input.parse_input_event(ev)


func _mouse_move(pos_canvas: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = _canvas_to_window(pos_canvas)
	ev.global_position = ev.position
	ev.button_mask = 0
	ev.relative = Vector2(5, 2)
	Input.parse_input_event(ev)


func _glide(from: Vector2, to: Vector2, n: int) -> void:
	for i in n + 1:
		var k := float(i) / float(maxi(1, n))
		k = k * k * (3.0 - 2.0 * k)
		_mouse_move(from.lerp(to, k))
		await process_frame


func _click(pos: Vector2, hold := 3) -> void:
	_mouse_move(pos)
	await _frames(4)
	_mouse_btn(pos, true)
	await _frames(hold)
	_mouse_btn(pos, false)
	await _frames(3)


func _run() -> void:
	layer = CanvasLayer.new()
	layer.layer = 60
	root.add_child(layer)
	shop = ShopUiScript.new()
	layer.add_child(shop)
	shop.setup(style, 380, 5, 11)
	shop.position = Vector2.ZERO
	shop.bought.connect(func(id, tier): bought_ids.append("%s:%d" % [id, tier]))
	await _frames(34)

	# gate: glide to the enter button and click it
	await _glide(Vector2(660, 1040), shop.enter_click_pos(), 10)
	await _frames(12)
	await _click(shop.enter_click_pos())
	await _frames(52)                      # cards reveal (0.16 s stagger + 0.44 s + settle)

	# hover card 0 and buy it
	await _glide(shop.enter_click_pos(), shop.card_center(0), 12)
	await _frames(20)
	await _click(shop.card_center(0))
	await _frames(38)

	# move to the reroll button and click it (40 coins)
	await _glide(shop.card_center(0), shop.reroll_click_pos(), 12)
	await _frames(16)
	await _click(shop.reroll_click_pos())
	await _frames(54)

	# hover and buy a new offer (slot 1)
	await _glide(shop.reroll_click_pos(), shop.card_center(1), 12)
	await _frames(20)
	await _click(shop.card_center(1))
	await _frames(40)

	# close
	await _glide(shop.card_center(1), shop.close_click_pos(), 10)
	await _frames(14)
	await _click(shop.close_click_pos())
	await _frames(10)
	print("SHOP END style=%d state=%s coins=%d owned=%s bought=%s" % [style, shop.state, shop.coins, str(shop.owned), str(bought_ids)])
	quit()
