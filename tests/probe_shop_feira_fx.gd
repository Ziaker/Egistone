extends SceneTree
## Visual probe for the Feira do Nilo shop presentation layer (scripts/ui/shop_feira_fx.gd over ShopUi style 2,
## creator's pick 2026-12-19). Real mouse events drive gate -> enter -> reveals -> selection -> purchase ->
## insufficient card -> reroll -> insufficient reroll -> exit back to the (stand-in) board.
##   Movie:  godot --path . --resolution 720x1280 --write-movie OUT/f.png --fixed-fps 30 -s res://tests/probe_shop_feira_fx.gd -- --fresh --cues=OUT/cues.json
##   Stills: godot --path . --resolution 720x1280 -s res://tests/probe_shop_feira_fx.gd -- --fresh --stills --out=DIR

const ShopUiScript = preload("res://scripts/ui/shop_ui.gd")
const ShopFeiraFxScript = preload("res://scripts/ui/shop_feira_fx.gd")
const W := 720.0
const H := 1280.0

var shop
var fx
var out_dir := "user://probe/"
var cues_path := ""
var stills := false
var closed_at := -1.0
var closed_count := 0


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	var i := 0
	while i < a.size():
		var arg: String = a[i]
		if arg == "--stills":
			stills = true
		elif arg == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
			i += 1
		elif arg.begins_with("--out="):
			out_dir = arg.trim_prefix("--out=")
		elif arg == "--cues" and i + 1 < a.size():
			cues_path = a[i + 1]
			i += 1
		elif arg.begins_with("--cues="):
			cues_path = arg.trim_prefix("--cues=")
		i += 1
	if stills:
		DirAccess.make_dir_recursive_absolute(out_dir)
	_run.call_deferred()


func _load_bg() -> Texture2D:
	var img := Image.new()
	var path := ProjectSettings.globalize_path("res://captures/loja_fx/board_bg.png")
	if img.load(path) == OK:
		return ImageTexture.create_from_image(img)
	return null


func _build() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	root.add_child(layer)
	var bg := TextureRect.new()
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.position = Vector2.ZERO
	bg.size = Vector2(W, H)
	bg.texture = _load_bg()
	layer.add_child(bg)
	if bg.texture == null:
		bg.modulate = Color(0, 0, 0, 0)
		var fallback := ColorRect.new()
		fallback.color = Color("1b2b3a")
		fallback.size = Vector2(W, H)
		layer.add_child(fallback)
	shop = ShopUiScript.new()
	layer.add_child(shop)
	shop.setup(2, 155, 5, 11)
	fx = ShopFeiraFxScript.new()
	fx.shop = shop
	shop.add_child(fx)
	shop.closed.connect(func():
		closed_at = fx._clock
		closed_count += 1)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(shot_name: String) -> void:
	if not stills:
		return
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(shot_name + ".png"))
	print("shot ", shot_name)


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


func _mouse_move_await(pos_canvas: Vector2) -> void:
	_mouse_move(pos_canvas)
	await _frames(2)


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
	await _frames(2)


func _run() -> void:
	_build()
	await _frames(2)
	# 1. gate prints in through the ink halftone curtain
	await _wait(0.15)
	await _shot("01_entrada_portao_meio")
	await _wait(0.85)
	await _shot("02_portao")
	# 2. hover + click ENTER: ink curtain recedes over the fair
	await _glide(Vector2(660, 1040), shop.enter_click_pos(), 10)
	await _wait(0.25)
	await _shot("03_portao_hover_entrar")
	await _click(shop.enter_click_pos())
	await _wait(0.10)
	await _shot("04_entrada_loja_cortina")
	await _wait(0.40)
	await _shot("05_cartas_revelando")
	await _wait(0.72)
	await _shot("06_loja")
	# 3. select card 0: focus dim + halftone band + ink frame (approach from the left so the pointer does not
	#    sweep across card 1's hover area right after leaving ENTER, as the real cursor would already be at rest)
	await _mouse_move_await(Vector2(60, 1010))
	await _glide(Vector2(60, 1010), shop.card_center(0), 10)
	await _wait(0.40)
	await _shot("07_selecao_carta")
	await _wait(0.35)
	# 4. buy card 0: stamp burst + flying coins + rolling tally
	await _click(shop.card_center(0))
	await _wait(0.26)
	await _shot("08_compra_moedas")
	await _wait(0.24)
	await _shot("09_compra_selo")
	await _wait(0.95)
	await _shot("10_pos_compra")
	# 5. hover card 1, then insufficient card
	await _glide(shop.card_center(0), shop.card_center(1), 10)
	await _wait(0.42)
	await _shot("11_selecao_centro")
	await _click(shop.card_center(1))
	await _wait(0.11)
	await _shot("12_saldo_insuficiente_carta")
	await _wait(0.90)
	# 6. reroll succeeds: brush swirl, two coins, new cards land
	await _glide(shop.card_center(1), shop.reroll_click_pos(), 10)
	await _wait(0.25)
	await _shot("13_hover_ressortear")
	await _click(shop.reroll_click_pos())
	await _wait(0.24)
	await _shot("14_ressortear")
	await _wait(0.22)
	await _shot("15_ressortear_cartas")
	await _wait(0.95)
	await _shot("16_pos_ressortear")
	# 7. select + try to buy the first new card (insufficient); approach from the left margin again
	await _glide(shop.reroll_click_pos(), Vector2(60, 1010), 6)
	await _glide(Vector2(60, 1010), shop.card_center(0), 10)
	await _wait(0.42)
	await _click(shop.card_center(0))
	await _wait(0.11)
	await _shot("17_saldo_insuficiente_carta2")
	await _wait(0.90)
	# 8. reroll while short on coins (around card 1's hover area)
	await _glide(shop.card_center(0), Vector2(60, 1010), 8)
	await _glide(Vector2(60, 1010), shop.reroll_click_pos(), 10)
	await _wait(0.25)
	await _click(shop.reroll_click_pos())
	await _wait(0.11)
	await _shot("18_saldo_insuficiente_ressortear")
	await _wait(0.90)
	# 9. leave: exit curtain closes, shop closes under it, curtain reveals the board again
	await _glide(shop.reroll_click_pos(), shop.close_click_pos(), 10)
	await _wait(0.30)
	await _shot("19_hover_sair")
	await _click(shop.close_click_pos())
	await _wait(0.15)
	await _shot("20_saida_fechando")
	await _wait(0.24)
	await _shot("21_saida_no_tabuleiro")
	await _wait(0.50)
	await _shot("22_tabuleiro")
	await _wait(0.30)
	print("FX_SUMMARY state=%s coins=%d closed_at=%.3f closed_count=%d exit_done=%s plays=%s" % [
		str(shop.state), int(shop.coins), closed_at, closed_count, str(fx._exit_done), str(fx.plays)])
	if cues_path != "":
		var f := FileAccess.open(cues_path, FileAccess.WRITE)
		if f != null:
			f.store_string(JSON.stringify({"fps": 30, "cues": fx.cue_log, "levels": fx.LEVEL_DB, "closed_at": closed_at, "plays": fx.plays}))
			f.close()
	print("FX_CUES ", JSON.stringify(fx.cue_log))
	quit()
