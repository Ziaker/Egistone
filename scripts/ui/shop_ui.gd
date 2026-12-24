class_name ShopUi
extends Control
## Prototype of the in-run shop ("Loja"), 3 visual directions behind --shop-style=1|2|3 (2026-12-19):
##   1  Templo de Pedra   carved sandstone market gate, torchlight, chiselled tablets, gold seals
##   2  Feira do Nilo    painted papyrus sheet, awning, pigment washes, ink slips, hanging tags
##                        CREATOR'S CHOICE (2026-12-19): default style; all drawn text goes through TextGuard
##                        (scripts/ui/text_guard.gd) and tests/test_shop_ui.gd audits it with TextGuard.audit
##   3  Mercado do Ocaso night bazaar, lanterns, stained-glass talismans, glowing embers
##                        KEPT FOR LATER USE: preserved behind --shop-style=3 / ShopUi.setup(3, ...)
## Shop rules prototyped here: 3 offers, exclusive cards in orange/green/purple, prices from ShopCatalog,
## reroll costs 40 shop coins, gate prompt before entering. Driven by tests/probe_shop_video.gd with real
## mouse events; emits `closed`, `bought(id, tier)`, `rerolled` so the run can later apply the effects.

signal closed
signal bought(id: String, tier: int)
signal rerolled
## The player wants the free draw of this visit; the host shows the ad and answers with free_reroll().
signal ad_requested

const Catalog = preload("res://scripts/ui/shop_catalog.gd")
const W := 720.0
const H := 1280.0
const CARD_W := 204.0
const CARD_H := 610.0
const CARD_X := [32.0, 258.0, 484.0]
const ENTER_RECT := Rect2(196, 790, 328, 92)
const CONTINUE_RECT := Rect2(240, 906, 240, 56)
const REROLL_RECT := Rect2(136, 936, 448, 88)
const CLOSE_RECT := Rect2(258, 1048, 204, 58)
const AD_RECT := Rect2(494, 936, 190, 88)     # one free draw per visit; the paid one stands aside for it
const REROLL_ASIDE := 100.0

var style := 2             # creator's choice (2026-12-19): 2 = Feira do Nilo (papiro). 3 = Mercado do Ocaso kept for later.
var coins := 320
var phase := 5
var state := "gate"          # gate | shop | closed
var owned := {}
var offers: Array = []
var rng := RandomNumberGenerator.new()
var t := 0.0
var shop_t := 0.0
var reveal_epoch := 0.0
var hover_card := -1
var hover_btn := ""
var hover_gate := ""
var toast := ""
var toast_t := 0.0
var reroll_spin := 0.0
var reroll_seq := 0
var btn_shake := 0.0
## Inside a run (scripts/modes/shop_effects.gd): which cards may be offered, the free draw by ad, the spare screen above and
## below the 1280 layout, and `locked` while something else owns the input.
var can_offer := Callable()
var ad_ready := false
var ad_k := 0.0                 # 0 -> 1: the ad draw is on the counter
var pad := 0.0
var locked := false
var deny_n := 0                 # refusals so far; `deny_kind`: "card" or "reroll"
var deny_kind := ""

var _fonts := {}
var _grad_cache := {}
var _style_cache := {}
var _wrap_cache := {}
var _glow_tex: Texture2D
var _grain_tex: Texture2D
var _coin_tex: Texture2D
var _paper_tex: Texture2D
var _glyph_texs: Array = []
var _stars: Array = []
var _motes: Array = []


func setup(p_style := 2, p_coins := 320, p_phase := 5, p_seed := 11) -> void:
	style = clampi(p_style, 1, 3)
	coins = p_coins
	phase = p_phase
	rng.seed = p_seed
	owned.clear()
	state = "gate"
	t = 0.0
	shop_t = 0.0
	hover_card = -1
	hover_btn = ""
	hover_gate = ""
	toast = ""
	toast_t = 0.0
	_ensure_assets()
	_roll_offers()
	mouse_filter = Control.MOUSE_FILTER_STOP
	focus_mode = Control.FOCUS_NONE
	size = Vector2(W, H)
	set_process(true)
	queue_redraw()


# =====================================================================================================
# Interaction API
# =====================================================================================================

func _card_y() -> float:
	return [224.0, 286.0, 238.0][clampi(style - 1, 0, 2)]


func enter_click_pos() -> Vector2:
	return ENTER_RECT.get_center()


func continue_click_pos() -> Vector2:
	return CONTINUE_RECT.get_center()


func card_center(i: int) -> Vector2:
	return Vector2(float(CARD_X[i]) + CARD_W * 0.5, _card_y() + CARD_H * 0.5)


func reroll_click_pos() -> Vector2:
	return reroll_rect().get_center()


func reroll_rect() -> Rect2:
	return Rect2(REROLL_RECT.position - Vector2(REROLL_ASIDE * ad_k, 0.0), REROLL_RECT.size)


func close_click_pos() -> Vector2:
	return CLOSE_RECT.get_center()


func _card_hit_rect(i: int) -> Rect2:
	var lift := 18.0 * float(offers[i].get("hover", 0.0))
	return Rect2(float(CARD_X[i]) - 4.0, _card_y() - 22.0 - lift, CARD_W + 8.0, CARD_H + 28.0)


## Opens at the gate with the run's own coins, cards and dice; `ids` / `sold` bring back the offers of an interrupted visit.
func setup_run(p_coins: int, p_phase: int, p_owned: Dictionary, p_rng: RandomNumberGenerator, p_can_offer: Callable, ids: Array = [], sold: Array = []) -> void:
	can_offer = p_can_offer
	setup(2, p_coins, p_phase)
	owned = p_owned
	rng = p_rng
	if ids.is_empty():
		_roll_offers()
		return
	offers = []
	for i in ids.size():
		var c := Catalog.card(String(ids[i]))
		if not c.is_empty():
			offers.append(_offer(c))
			offers.back().kept = i < sold.size() and bool(sold[i])


func _offer(c: Dictionary) -> Dictionary:
	return {"card": c, "id": c.id, "sold": false, "kept": false, "reveal": 0.0, "lift": 0.0,
		"hover": 0.0, "flash": 0.0, "shake": 0.0, "sold_t": 0.0}


func _roll_offers() -> void:
	var pool: Array = []
	for c in Catalog.CARDS:
		if int(owned.get(c.id, 0)) < Catalog.max_tier(c) and (not can_offer.is_valid() or bool(can_offer.call(c.id))):
			pool.append(c)
	for i in range(pool.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var tmp = pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	offers = []
	for k in mini(3, pool.size()):
		offers.append(_offer(pool[k]))
	reveal_epoch = shop_t


func _has_rollable() -> bool:
	for c in Catalog.CARDS:
		if int(owned.get(c.id, 0)) < Catalog.max_tier(c) and (not can_offer.is_valid() or bool(can_offer.call(c.id))):
			return true
	return false


func _set_toast(text: String) -> void:
	toast = text
	toast_t = 2.1


func _enter_shop() -> void:
	if state != "gate":
		return
	state = "shop"
	shop_t = 0.0
	reveal_epoch = 0.0
	for o in offers:
		o.reveal = 0.0
		o.sold = bool(o.kept)      # bought before the visit was interrupted
		o.sold_t = 1.0 if bool(o.kept) else 0.0
	hover_gate = ""
	toast_t = 0.0


func _close_shop() -> void:
	if state == "closed":
		return
	state = "closed"
	closed.emit()


func _try_buy(i: int) -> void:
	if state != "shop" or locked or i < 0 or i >= offers.size():
		return
	var o: Dictionary = offers[i]
	if bool(o.sold) or float(o.reveal) < 0.86:
		return
	var c: Dictionary = o.card
	var n := int(owned.get(c.id, 0))
	var price := Catalog.next_price(c, n)
	if price < 0:
		return
	if coins < price:
		_set_toast(tr("SHOP_MISSING") % (price - coins))
		deny_n += 1
		deny_kind = "card"
		o.shake = 1.0
		return
	coins -= price
	owned[c.id] = n + 1
	o.sold = true
	o.sold_t = 0.0
	o.flash = 1.0
	o.lift = 0.0
	o.hover = 0.0
	_set_toast(tr("SHOP_BOUGHT") % [Catalog.title(c), price])
	bought.emit(String(c.id), n + 1)


func _try_reroll() -> void:
	if state != "shop" or locked or reroll_spin > 0.0:
		return
	if coins < Catalog.REROLL_COST:
		_set_toast(tr("SHOP_MISSING_REROLL") % (Catalog.REROLL_COST - coins))
		deny_n += 1
		deny_kind = "reroll"
		btn_shake = 1.0
		return
	if not _has_rollable():
		deny_n += 1
		deny_kind = "reroll"
		btn_shake = 1.0
		return
	coins -= Catalog.REROLL_COST
	reroll_spin = 1.0
	reroll_seq += 1
	_roll_offers()
	hover_card = -1
	_set_toast(tr("SHOP_REROLLED") % Catalog.REROLL_COST)
	rerolled.emit()


func _try_ad() -> void:
	if state == "shop" and ad_ready and not locked and _has_rollable():
		ad_requested.emit()


## The ad was watched: new offers without paying, once per visit.
func free_reroll() -> void:
	if state != "shop" or not ad_ready:
		return
	if not _has_rollable():
		deny_n += 1
		deny_kind = "reroll"
		btn_shake = 1.0
		return
	ad_ready = false
	reroll_spin = 1.0
	reroll_seq += 1
	_roll_offers()
	hover_card = -1
	_set_toast(tr("SHOP_REROLLED_AD"))
	rerolled.emit()


func _update_hover(pos: Vector2) -> void:
	if state == "gate":
		hover_card = -1
		hover_btn = ""
		hover_gate = ""
		if ENTER_RECT.has_point(pos):
			hover_gate = "enter"
		elif CONTINUE_RECT.has_point(pos):
			hover_gate = "continue"
	elif state == "shop":
		hover_gate = ""
		hover_card = -1
		hover_btn = ""
		for i in offers.size():
			if _card_hit_rect(i).has_point(pos) and float(offers[i].reveal) > 0.8 and not bool(offers[i].sold):
				hover_card = i
				break
		if hover_card < 0:
			if reroll_rect().has_point(pos):
				hover_btn = "reroll"
			elif ad_ready and AD_RECT.has_point(pos):
				hover_btn = "ad"
			elif CLOSE_RECT.has_point(pos):
				hover_btn = "close"


func _gui_input(event: InputEvent) -> void:
	if locked:
		return
	if event is InputEventMouseMotion:
		_update_hover(event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		_update_hover(event.position)
		if state == "gate":
			if ENTER_RECT.has_point(event.position):
				_enter_shop()
			elif CONTINUE_RECT.has_point(event.position):
				_close_shop()
		elif state == "shop":
			if shop_t < 0.5:
				return
			if hover_card >= 0:
				_try_buy(hover_card)
			elif reroll_rect().has_point(event.position):
				_try_reroll()
			elif ad_ready and AD_RECT.has_point(event.position):
				_try_ad()
			elif CLOSE_RECT.has_point(event.position):
				_close_shop()


func _process(delta: float) -> void:
	t += delta
	ad_k = move_toward(ad_k, 1.0 if ad_ready else 0.0, delta * 3.5) if state == "shop" else (1.0 if ad_ready else 0.0)
	if state == "shop":
		shop_t += delta
	for i in offers.size():
		var o: Dictionary = offers[i]
		if state == "shop":
			var delay := float(i) * 0.14
			var k := clampf((shop_t - delay) / 0.44, 0.0, 1.0)
			o.reveal = _ease_out_back(k)
		else:
			o.reveal = move_toward(float(o.reveal), 0.0, delta * 4.0)
		var want := 1.0 if (hover_card == i and state == "shop" and not bool(o.sold) and float(o.reveal) > 0.85) else 0.0
		o.hover = move_toward(float(o.hover), want, delta * 8.0)
		o.lift = move_toward(float(o.lift), want, delta * 8.0)
		o.flash = maxf(0.0, float(o.flash) - delta * 1.7)
		o.shake = maxf(0.0, float(o.shake) - delta * 3.2)
		if bool(o.sold):
			o.sold_t = minf(1.0, float(o.sold_t) + delta * 4.0)
	reroll_spin = maxf(0.0, reroll_spin - delta * 2.1)
	btn_shake = maxf(0.0, btn_shake - delta * 3.2)
	toast_t = maxf(0.0, toast_t - delta)
	queue_redraw()


# =====================================================================================================
# Assets & helpers
# =====================================================================================================

func _ensure_assets() -> void:
	if not _fonts.is_empty():
		return
	_fonts = {
		"serif": load("res://assets/fonts/YoungSerif-Regular.ttf"),
		"eleg": load("res://assets/fonts/Italiana-Regular.ttf"),
		"body": load("res://assets/fonts/Jura-Medium.ttf"),
		"light": load("res://assets/fonts/Jura-Light.ttf"),
		"num": load("res://assets/fonts/BigShoulders-Bold.ttf"),
	}
	_glow_tex = _make_glow(128)
	_grain_tex = _make_grain(160)
	_coin_tex = load("res://assets/art/ui/coin_icon.png")
	_paper_tex = load("res://assets/ui/nilo/paper.webp")
	for gn in ["sun", "pyramid", "scarab", "ankh", "eye", "lotus"]:
		_glyph_texs.append(load("res://assets/ui/stone_nilo/glyph_%s.png" % gn))
	var r := RandomNumberGenerator.new()
	r.seed = 4242
	for i in 80:
		_stars.append({"p": Vector2(r.randf() * W, r.randf() * H * 0.78), "s": r.randf_range(1.0, 3.0), "ph": r.randf() * TAU, "sp": r.randf_range(0.6, 2.4)})
	for i in 34:
		_motes.append({"p": Vector2(r.randf() * W, r.randf() * H), "v": Vector2(r.randf_range(-8, 8), r.randf_range(-26, -10)), "s": r.randf_range(1.1, 3.6), "ph": r.randf() * TAU, "sp": r.randf_range(0.5, 1.8)})


func _make_glow(n: int) -> Texture2D:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := (n - 1) * 0.5
	for y in n:
		for x in n:
			var d := Vector2(x - c, y - c).length() / c
			var a := clampf(pow(maxf(0.0, 1.0 - d), 2.2), 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)


func _make_grain(n: int) -> Texture2D:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var s := 1234567
	for y in n:
		for x in n:
			s = (s * 1103515245 + 12345) & 0x7fffffff
			var a := float((s >> 8) & 0xff) / 255.0
			img.set_pixel(x, y, Color(1, 1, 1, a * 0.6))
	return ImageTexture.create_from_image(img)


func _grad(c1: Color, c2: Color, horizontal := false) -> Texture2D:
	var key := "%s|%s|%s" % [c1.to_html(), c2.to_html(), str(horizontal)]
	if _grad_cache.has(key):
		return _grad_cache[key]
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 1.0])
	g.colors = PackedColorArray([c1, c2])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.width = 8
	tex.height = 128
	tex.fill_from = Vector2(0, 0)
	tex.fill_to = Vector2(1, 0) if horizontal else Vector2(0, 1)
	_grad_cache[key] = tex
	return tex


func _sbox(bg: Color, radius: int = 12, border: int = 0, border_col: Color = Color.TRANSPARENT) -> StyleBoxFlat:
	var key := "%s|%d|%d|%s" % [bg.to_html(true), radius, border, border_col.to_html(true)]
	if _style_cache.has(key):
		return _style_cache[key]
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.corner_radius_top_left = radius
	sb.corner_radius_top_right = radius
	sb.corner_radius_bottom_left = radius
	sb.corner_radius_bottom_right = radius
	sb.border_width_left = border
	sb.border_width_right = border
	sb.border_width_top = border
	sb.border_width_bottom = border
	sb.border_color = border_col
	sb.anti_aliasing = true
	_style_cache[key] = sb
	return sb


func _box(rect: Rect2, bg: Color, radius := 12, border := 0, border_col := Color.TRANSPARENT) -> void:
	draw_style_box(_sbox(bg, radius, border, border_col), rect)


func _glow(center: Vector2, radius: float, col: Color) -> void:
	draw_texture_rect(_glow_tex, Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0)), false, col)


## Every drawn string goes through TextGuard (scripts/ui/text_guard.gd): it measures the box, shrinks the font if a
## line would not fit and records the drawn box for TextGuard.audit. `x` is the left edge of the box when `width`
## > 0 (alignment happens inside [x, x + width]); with width <= 0 the text is drawn left-aligned from `x`.
func _text(font_key: String, x: float, y_top: float, text: String, size: int, col: Color, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	var f: Font = _fonts[font_key]
	var baseline := y_top + f.get_ascent(size)
	var box_w := width
	if box_w <= 0.0:
		box_w = maxf(1.0, f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1.0, size).x)
		align = HORIZONTAL_ALIGNMENT_LEFT
	TextGuard.draw_string(self, f, Vector2(x, baseline), text, align, box_w, size, col)


func _text_shadow(font_key: String, x: float, y_top: float, text: String, size: int, col: Color, shadow: Color, off := 2.0, align := HORIZONTAL_ALIGNMENT_LEFT, width := -1.0) -> void:
	_text(font_key, x + off, y_top + off, text, size, shadow, align, width)
	_text(font_key, x, y_top, text, size, col, align, width)


func _wrap(text: String, font_key: String, size: int, max_w: float) -> Array:
	var key := "%s|%d|%d|%s" % [font_key, size, int(max_w), text]
	if _wrap_cache.has(key):
		return _wrap_cache[key]
	var f: Font = _fonts[font_key]
	var lines: Array = []
	var cur := ""
	for w in text.split(" "):
		var trial := String(w) if cur == "" else cur + " " + String(w)
		if cur == "" or f.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= max_w:
			cur = trial
		else:
			lines.append(cur)
			cur = String(w)
	if cur != "":
		lines.append(cur)
	_wrap_cache[key] = lines
	return lines


func _draw_lines_px(lines: Array, font_key: String, x: float, y_top: float, width: float, size: int, line_h: float, col: Color, align := HORIZONTAL_ALIGNMENT_CENTER, shadow := Color.TRANSPARENT, soff := 1.5) -> float:
	var y := y_top
	for line in lines:
		if shadow.a > 0.0:
			_text(font_key, x + soff, y + soff, String(line), size, shadow, align, width)
		_text(font_key, x, y, String(line), size, col, align, width)
		y += line_h
	return y


func _ease_out(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return 1.0 - pow(1.0 - k, 3.0)


func _ease_out_back(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	var c1 := 1.35
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(k - 1.0, 3.0) + c1 * pow(k - 1.0, 2.0)


func _coin(x: float, y: float, r: float, alpha := 1.0) -> void:
	draw_texture_rect(_coin_tex, Rect2(x - r, y - r, r * 2.0, r * 2.0), false, Color(1, 1, 1, alpha))


func _wobble_line(a: Vector2, b: Vector2, amp: float, seed_v: float, col: Color, width: float, segs := 10) -> void:
	var pts := PackedVector2Array()
	for i in segs + 1:
		var k := float(i) / float(segs)
		var p := a.lerp(b, k)
		var n := Vector2(-(b - a).y, (b - a).x).normalized()
		p += n * sin(k * 12.0 + seed_v * 3.1 + t * 0.6) * amp * (0.3 + 0.7 * sin(k * PI))
		pts.append(p)
	draw_polyline(pts, col, width, true)


func _sparkle(c: Vector2, r: float, col: Color, rot := 0.0) -> void:
	var pts := PackedVector2Array()
	for i in 8:
		var a := rot + float(i) * PI / 4.0
		var rr := r if i % 2 == 0 else r * 0.26
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, col)


func _draw_icon(icon: String, c: Vector2, s: float, col: Color, accent: Color, ink: Color) -> void:
	# s = ~half-height of the icon box in px; all coordinates are in [-64,64] scaled by k
	var k := s / 64.0
	match icon:
		"chisel":
			draw_line(c + Vector2(-30, 34) * k, c + Vector2(22, -18) * k, ink, 15.0 * k, true)
			draw_line(c + Vector2(-30, 34) * k, c + Vector2(22, -18) * k, col, 8.0 * k, true)
			var head := PackedVector2Array([c + Vector2(8, -42) * k, c + Vector2(48, -14) * k, c + Vector2(34, 8) * k, c + Vector2(-4, -18) * k])
			draw_colored_polygon(head, ink)
			var head2 := PackedVector2Array([c + Vector2(12, -38) * k, c + Vector2(44, -15) * k, c + Vector2(34, 2) * k, c + Vector2(2, -21) * k])
			draw_colored_polygon(head2, col)
			_sparkle(c + Vector2(42, 34) * k, 14.0 * k, accent, t * 0.8)
		"rainbow":
			var cols := [accent, col, accent.lightened(0.35)]
			for i in 3:
				draw_arc(c + Vector2(0, 26) * k, (50.0 - 14.0 * float(i)) * k, PI, TAU, 26, cols[i], 11.0 * k, true)
			draw_circle(c + Vector2(-46, 30) * k, 10.0 * k, ink)
			draw_circle(c + Vector2(46, 30) * k, 10.0 * k, ink)
			_sparkle(c + Vector2(0, -36) * k, 13.0 * k, accent, -t * 0.5)
		"eclipse":
			draw_circle(c, 46.0 * k, accent)
			draw_circle(c, 36.0 * k, ink)
			draw_arc(c, 50.0 * k, t * 0.3, t * 0.3 + TAU * 0.72, 30, col, 5.0 * k, true)
			_sparkle(c + Vector2(26, -22) * k, 12.0 * k, accent, t * 0.7)
			_sparkle(c + Vector2(-30, 24) * k, 8.0 * k, accent, -t * 0.6)
		"vessel":
			var body := PackedVector2Array([c + Vector2(-16, -40) * k, c + Vector2(16, -40) * k, c + Vector2(24, -16) * k,
				c + Vector2(40, 14) * k, c + Vector2(28, 46) * k, c + Vector2(-28, 46) * k, c + Vector2(-40, 14) * k, c + Vector2(-24, -16) * k])
			draw_colored_polygon(body, ink)
			var inner := PackedVector2Array([c + Vector2(-11, -35) * k, c + Vector2(11, -35) * k, c + Vector2(18, -14) * k,
				c + Vector2(33, 14) * k, c + Vector2(23, 40) * k, c + Vector2(-23, 40) * k, c + Vector2(-33, 14) * k, c + Vector2(-18, -14) * k])
			draw_colored_polygon(inner, col)
			draw_arc(c + Vector2(-34, -18) * k, 14.0 * k, PI * 0.5, PI * 1.6, 12, ink, 5.0 * k, true)
			draw_arc(c + Vector2(34, -18) * k, 14.0 * k, -PI * 0.6, PI * 0.5, 12, ink, 5.0 * k, true)
			_sparkle(c + Vector2(0, 8) * k, 15.0 * k, accent, t * 0.5)
		"ink":
			var drop := PackedVector2Array([c + Vector2(0, -48) * k, c + Vector2(26, -4) * k, c + Vector2(34, 22) * k,
				c + Vector2(16, 46) * k, c + Vector2(-16, 46) * k, c + Vector2(-34, 22) * k, c + Vector2(-26, -4) * k])
			draw_colored_polygon(drop, ink)
			var drop2 := PackedVector2Array([c + Vector2(0, -38) * k, c + Vector2(19, -3) * k, c + Vector2(25, 19) * k,
				c + Vector2(11, 39) * k, c + Vector2(-11, 39) * k, c + Vector2(-25, 19) * k, c + Vector2(-19, -3) * k])
			draw_colored_polygon(drop2, col)
			draw_circle(c + Vector2(-10, 14) * k, 7.0 * k, accent)
			for j in 2:
				_wobble_line(c + Vector2(-42, 44 + 10 * j) * k, c + Vector2(42, 44 + 10 * j) * k, 4.0 * k, 2.0 + j, ink, 5.0 * k, 8)
		"pouch":
			var pouch := PackedVector2Array([c + Vector2(-18, -34) * k, c + Vector2(18, -34) * k, c + Vector2(34, -12) * k,
				c + Vector2(44, 28) * k, c + Vector2(20, 48) * k, c + Vector2(-20, 48) * k, c + Vector2(-44, 28) * k, c + Vector2(-34, -12) * k])
			draw_colored_polygon(pouch, ink)
			draw_circle(c + Vector2(0, 12) * k, 34.0 * k, col)
			draw_arc(c + Vector2(0, 12) * k, 34.0 * k, 0, TAU, 24, accent, 6.0 * k, true)
			draw_arc(c + Vector2(0, -32) * k, 17.0 * k, 0, TAU, 16, ink, 7.0 * k, true)
			draw_circle(c + Vector2(0, 14) * k, 11.0 * k, accent)
		"sun":
			for i in 12:
				var a := float(i) * TAU / 12.0 + t * 0.15
				var r1 := 32.0 * k
				var r2 := 56.0 * k if i % 2 == 0 else 48.0 * k
				draw_line(c + Vector2(cos(a), sin(a)) * r1, c + Vector2(cos(a), sin(a)) * r2, col, 7.0 * k, true)
			draw_circle(c, 30.0 * k, accent)
			draw_circle(c, 23.0 * k, col)
			draw_arc(c, 30.0 * k, 0, TAU, 24, ink, 4.0 * k, true)
		"wind":
			for j in 3:
				var pts := PackedVector2Array()
				var y0 := (-26.0 + 26.0 * j) * k
				for i in 13:
					var u := float(i) / 12.0
					var x := (-48.0 + 82.0 * u + 10.0 * j) * k
					pts.append(c + Vector2(x, y0 + sin(u * 5.2 + j * 1.7 + t * 0.9) * 12.0 * k))
				draw_polyline(pts, ink if j == 1 else col, 10.0 * k, true)
				draw_circle(pts[pts.size() - 1], 6.0 * k, col)
			_sparkle(c + Vector2(38, -34) * k, 12.0 * k, accent, sin(t) * 0.4)
		"hand":
			draw_circle(c + Vector2(0, 20) * k, 30.0 * k, ink)
			draw_circle(c + Vector2(0, 20) * k, 24.0 * k, col)
			for j in 4:
				var fx := (-27.0 + 17.0 * j) * k
				draw_line(c + Vector2(fx, 4) * k, c + Vector2(fx - 3.0 * k, -46.0 * k + absf(j - 1.5) * 7.0 * k), ink, 13.0 * k, true)
				draw_line(c + Vector2(fx, 2) * k, c + Vector2(fx - 3.0 * k, -42.0 * k + absf(j - 1.5) * 7.0 * k), col, 7.0 * k, true)
			draw_line(c + Vector2(-26, 24) * k, c + Vector2(-52, -2) * k, ink, 12.0 * k, true)
			draw_line(c + Vector2(-26, 22) * k, c + Vector2(-50, 0) * k, col, 6.0 * k, true)
			_sparkle(c + Vector2(0, 22) * k, 13.0 * k, accent, t * 0.4)
		"anvil":
			var anv := PackedVector2Array([c + Vector2(-52, -18) * k, c + Vector2(38, -18) * k, c + Vector2(56, -30) * k,
				c + Vector2(54, -4) * k, c + Vector2(24, 4) * k, c + Vector2(18, 18) * k, c + Vector2(34, 44) * k,
				c + Vector2(-26, 44) * k, c + Vector2(-8, 18) * k, c + Vector2(-30, 2) * k, c + Vector2(-52, -2) * k])
			draw_colored_polygon(anv, ink)
			draw_line(c + Vector2(-46, -16) * k, c + Vector2(30, -16) * k, col, 8.0 * k, true)
			draw_line(c + Vector2(36, -56) * k, c + Vector2(4, -30) * k, ink, 12.0 * k, true)
			draw_line(c + Vector2(36, -56) * k, c + Vector2(4, -30) * k, col, 6.0 * k, true)
			_sparkle(c + Vector2(44, -40) * k, 14.0 * k, accent, t)
			_sparkle(c + Vector2(24, -52) * k, 8.0 * k, accent, -t)
		_:
			# star / spell level
			_sparkle(c, 54.0 * k, ink, t * 0.25)
			_sparkle(c, 44.0 * k, col, t * 0.25)
			_sparkle(c, 24.0 * k, accent, t * 0.25)
			draw_circle(c, 10.0 * k, ink)


# =====================================================================================================
# Main draw
# =====================================================================================================

func _draw() -> void:
	if state == "closed":
		return
	_ensure_assets()
	if state == "gate":
		_draw_gate()
	else:
		_draw_shop()


func _draw_shop() -> void:
	match style:
		1: _draw_bg1()
		2: _draw_bg2()
		_: _draw_bg3()
	_draw_header()
	_draw_cards()
	_draw_footer()
	_draw_toast()


func _draw_gate() -> void:
	match style:
		1: _draw_gate1()
		2: _draw_gate2()
		_: _draw_gate3()


func _draw_toast() -> void:
	if toast_t <= 0.0 or toast == "":
		return
	var a := clampf(toast_t / 0.35, 0.0, 1.0)
	var w := 560.0
	var y := 1190.0
	match style:
		1:
			_box(Rect2(W * 0.5 - w * 0.5, y, w, 48), Color(0.08, 0.04, 0.02, 0.88 * a), 14, 2, Color(0.96, 0.75, 0.39, 0.75 * a))
			_text("serif", 0, y + 10, toast, 22, Color(1.0, 0.94, 0.82, a), HORIZONTAL_ALIGNMENT_CENTER, W)
		2:
			_box(Rect2(W * 0.5 - w * 0.5, y, w, 48), Color(0.98, 0.93, 0.8, 0.93 * a), 10, 2, Color(0.72, 0.26, 0.19, 0.8 * a))
			_text("serif", 0, y + 10, toast, 22, Color(0.18, 0.09, 0.06, a), HORIZONTAL_ALIGNMENT_CENTER, W)
		_:
			_box(Rect2(W * 0.5 - w * 0.5, y, w, 48), Color(0.05, 0.04, 0.12, 0.9 * a), 24, 1, Color(0.95, 0.82, 0.55, 0.7 * a))
			_glow(Vector2(W * 0.5, y + 24), 200, Color(0.75, 0.55, 1.0, 0.25 * a))
			_text("serif", 0, y + 10, toast, 22, Color(0.98, 0.93, 0.85, a), HORIZONTAL_ALIGNMENT_CENTER, W)


func _draw_header() -> void:
	match style:
		1: _draw_header1()
		2: _draw_header2()
		_: _draw_header3()


func _draw_cards() -> void:
	for i in offers.size():
		if i >= 3:
			continue
		var o: Dictionary = offers[i]
		var e := clampf(float(o.reveal), 0.0, 1.0)
		if e <= 0.01:
			continue
		_draw_card(o, i, e)


func _draw_footer() -> void:
	match style:
		1: _draw_footer1()
		2: _draw_footer2()
		_: _draw_footer3()


# =====================================================================================================
# STYLE 1 — TEMPLO DE PEDRA
# =====================================================================================================

func _draw_bg1() -> void:
	draw_texture_rect(_grad(Color("1e120b"), Color("0e0805")), Rect2(0, 0, W, H), false)
	_glow(Vector2(360, 430), 620, Color(1.0, 0.55, 0.2, 0.30))
	_glow(Vector2(360, 1050), 480, Color(1.0, 0.38, 0.12, 0.16))
	# back wall masonry slabs
	for row in 7:
		for col in 4:
			var x := -20.0 + col * 190.0 + (95.0 if row % 2 == 1 else 0.0)
			var y := 150.0 + row * 148.0
			draw_rect(Rect2(x, y, 182, 140), Color(0.82, 0.48, 0.27, 0.035), true)
			draw_rect(Rect2(x, y, 182, 140), Color(0.05, 0.02, 0.01, 0.25), false, 2.0)
	# pillars
	for side in [0, 1]:
		var px := 0.0 if side == 0 else 682.0
		draw_texture_rect(_grad(Color("8a4e2b"), Color("3c1f11")), Rect2(px, 118, 38, H - 118), false)
		for gx in 4:
			draw_line(Vector2(px + 6 + gx * 8.5, 156), Vector2(px + 6 + gx * 8.5, H - 120), Color(0.1, 0.04, 0.02, 0.35), 2.0)
		draw_rect(Rect2(px - 6, 128, 50, 26), Color("a6653a"), true)
		draw_rect(Rect2(px - 6, 128, 50, 26), Color(0.12, 0.05, 0.02, 0.8), false, 2.0)
		_glow(Vector2(px + 19, 318), 170 + 10 * sin(t * 7.0 + side), Color(1.0, 0.58, 0.18, 0.38 + 0.06 * sin(t * 11.0 + side)))
		# torch bracket + flame
		draw_line(Vector2(px + 19, 360), Vector2(px + 19, 320), Color("2a130a"), 6.0)
		var fl := 1.0 + 0.18 * sin(t * 13.0 + side * 2.0)
		draw_colored_polygon(PackedVector2Array([Vector2(px + 19, 320 - 34 * fl), Vector2(px + 30, 316), Vector2(px + 19, 328), Vector2(px + 8, 316)]), Color("ffb23e"))
		draw_circle(Vector2(px + 19, 318), 7.0 * fl, Color("fff0b0"))
	# top lintel + frieze
	draw_texture_rect(_grad(Color("9b5a34"), Color("5b2f1a")), Rect2(0, 0, W, 146), false)
	draw_rect(Rect2(0, 132, W, 10), Color("2f160c"), true)
	draw_rect(Rect2(0, 142, W, 6), Color("e0a35f"), false, 2.0)
	for i in 18:
		var gx := 12.0 + i * 39.0
		draw_texture_rect(_glyph_texs[i % 6], Rect2(gx, 100, 26, 26), false, Color(0.12, 0.05, 0.02, 0.55))
	# bunting flags under lintel
	for i in 13:
		var x0 := 40.0 + i * 50.0
		var col: Color = [Color("e07a2e"), Color("2f9f86"), Color("8d63d6"), Color("e9b95c")][i % 4]
		draw_colored_polygon(PackedVector2Array([Vector2(x0, 148), Vector2(x0 + 42, 148), Vector2(x0 + 21, 186 + 4 * sin(t * 2.0 + i))]), Color(col.r, col.g, col.b, 0.82))
	# grain + vignette
	draw_texture_rect(_grain_tex, Rect2(0, 146, W, H - 146), true, Color(0.1, 0.05, 0.02, 0.35))
	_glow(Vector2(360, 640), 760, Color(0, 0, 0, 0.0))
	# dust motes
	for m in _motes:
		var p: Vector2 = m.p + m.v * fmod(t, 40.0)
		p.y = fposmod(p.y, H)
		var a := 0.25 + 0.25 * sin(t * m.sp + m.ph)
		draw_circle(p, m.s, Color(1.0, 0.75, 0.4, maxf(0.0, a)))


func _draw_header1() -> void:
	_text("serif", 0, 22, "FASE %d  ·  A LOJA ABRIU" % phase, 19, Color("f5c56e"), HORIZONTAL_ALIGNMENT_CENTER, W)
	_text_shadow("serif", 0, 48, "LOJA DO TEMPLO", 56, Color("ffe9c2"), Color(0.15, 0.06, 0.02, 0.9), 3.5, HORIZONTAL_ALIGNMENT_CENTER, W)
	_wobble_line(Vector2(205, 116), Vector2(515, 116), 2.0, 1.0, Color("d99a4e"), 3.0, 12)
	# coin plaque
	var r := Rect2(226, 126, 268, 56)
	_box(r, Color(0.11, 0.055, 0.03, 0.92), 16, 2, Color("e8b45f"))
	_box(Rect2(r.position.x + 4, r.position.y + 4, r.size.x - 8, r.size.y - 8), Color(0, 0, 0, 0), 12, 1, Color(1.0, 0.86, 0.55, 0.25))
	_coin(r.position.x + 32, r.position.y + 28, 17)
	_text("serif", r.position.x + 58, r.position.y + 8, "%d" % coins, 34, Color("ffe8b8"))
	_text("body", r.position.x + 134, r.position.y + 17, "moedas da loja", 16, Color(0.9, 0.78, 0.58, 0.9), HORIZONTAL_ALIGNMENT_RIGHT, 122)
	_glow(Vector2(r.position.x + 32, r.position.y + 28), 34 + 3 * sin(t * 3.0), Color(1.0, 0.8, 0.35, 0.35))


func _draw_card(o: Dictionary, i: int, e: float) -> void:
	var c: Dictionary = o.card
	var colinfo: Dictionary = Catalog.color_of(c)
	var cat: Color = colinfo.base
	var deep: Color = colinfo.deep
	var light: Color = colinfo.light
	var lift := float(o.lift)
	var hover := float(o.hover)
	var shake := float(o.shake)
	var flash := float(o.flash)
	var cx := float(CARD_X[i]) + CARD_W * 0.5 + sin(t * 58.0) * 8.0 * shake
	var cy := float(_card_y()) + CARD_H * 0.5
	match style:
		1:
			cy += -18.0 * lift - 430.0 * (1.0 - e)
			var sc := lerpf(0.86, 1.0, clampf(e, 0.0, 1.0)) * (1.0 + 0.03 * hover)
			if hover > 0.01:
				_glow(Vector2(cx, cy), 250 + 30 * hover, Color(cat.r, cat.g, cat.b, (0.30 + 0.1 * sin(t * 3.2 + i)) * hover))
			draw_set_transform(Vector2(cx, cy), (1.0 - clampf(e, 0.0, 1.0)) * 0.10 * float(i - 1), Vector2(sc, sc))
			_draw_card1_local(c, o, i, colinfo, flash)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		2:
			cy += -15.0 * lift + 360.0 * (1.0 - clampf(e, 0.0, 1.0))
			cx += (float(i) - 1.0) * 3.0 + 26.0 * (1.0 - clampf(e, 0.0, 1.0)) * (1.0 if i % 2 == 0 else -1.0)
			if hover > 0.01:
				_glow(Vector2(cx, cy), 250 + 24 * hover, Color(0.85, 0.55, 0.3, 0.18 * hover))
			_draw_card2_at(c, o, i, colinfo, flash, cx, cy)
		_:
			cy += -22.0 * lift + 70.0 * (1.0 - clampf(e, 0.0, 1.0))
			var sc3 := lerpf(0.72, 1.0, clampf(e, 0.0, 1.0)) * (1.0 + 0.035 * hover)
			var pulse := 0.5 + 0.5 * sin(t * 2.3 + i * 1.7)
			_glow(Vector2(cx, cy - 40), 265 + 26 * hover + 10 * pulse, Color(cat.r, cat.g, cat.b, 0.22 + 0.12 * hover + 0.06 * pulse))
			draw_set_transform(Vector2(cx, cy), 0.0, Vector2(sc3, sc3))
			_draw_card3_local(c, o, i, colinfo, flash)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if bool(o.sold) and float(o.reveal) > 0.0:
		_draw_sold_stamp(i, colinfo, float(o.sold_t))


func _draw_card1_local(c: Dictionary, o: Dictionary, i: int, ci: Dictionary, flash: float) -> void:
	var cat: Color = ci.base
	var deep: Color = ci.deep
	var light: Color = ci.light
	var ink := Color("2a130a")
	var w := CARD_W
	var h := CARD_H
	var r := Rect2(-w * 0.5, -h * 0.5, w, h)
	# shadow + body
	draw_style_box(_sbox(Color(0, 0, 0, 0.45), 18), Rect2(r.position + Vector2(7, 10), r.size))
	_box(r, Color("9c5c37"), 18, 3, Color("3a1a0d"))
	draw_texture_rect(_grad(Color("d09260"), Color("8a4e2d")), Rect2(r.position.x + 4, r.position.y + 4, w - 8, h - 8), false)
	draw_texture_rect(_grain_tex, Rect2(r.position.x + 5, r.position.y + 5, w - 10, h - 10), true, Color(0.12, 0.05, 0.02, 0.5))
	# bevels & chips
	draw_rect(Rect2(r.position.x + 7, r.position.y + 6, w - 14, 4), Color(1.0, 0.82, 0.62, 0.28), true)
	draw_rect(Rect2(r.position.x + 6, r.end.y - 10, w - 12, 4), Color(0.1, 0.04, 0.02, 0.5), true)
	draw_colored_polygon(PackedVector2Array([Vector2(r.position.x + 3, r.position.y + 30), Vector2(r.position.x + 22, r.position.y + 4), Vector2(r.position.x + 34, r.position.y + 4)]), Color(0.1, 0.04, 0.02, 0.5))
	draw_colored_polygon(PackedVector2Array([Vector2(r.end.x - 3, r.end.y - 30), Vector2(r.end.x - 22, r.end.y - 4), Vector2(r.end.x - 34, r.end.y - 4)]), Color(0.1, 0.04, 0.02, 0.5))
	# category banner
	var br := Rect2(-w * 0.5 + 14, -h * 0.5 + 16, w - 28, 40)
	_box(br, deep, 10, 2, Color("f0c069"))
	draw_texture_rect(_grad(deep.lightened(0.18), deep), Rect2(br.position.x + 2, br.position.y + 2, br.size.x - 4, br.size.y - 4), false)
	_text("num", br.position.x, br.position.y + 7, Catalog.tag(c), 25, light, HORIZONTAL_ALIGNMENT_CENTER, br.size.x)
	# medallion
	var mc := Vector2(0, -h * 0.5 + 112)
	_glow(mc, 86, Color(cat.r, cat.g, cat.b, 0.42 + 0.12 * sin(t * 2.6 + i)))
	draw_circle(mc, 61, Color("34170b"))
	draw_arc(mc, 61, 0, TAU, 40, Color("f0c069"), 4.0, true)
	draw_arc(mc, 56, 0, TAU, 40, Color(cat.r, cat.g, cat.b, 0.8), 2.0, true)
	draw_arc(mc, 66, 0, TAU, 40, Color(0.1, 0.04, 0.02, 0.5), 3.0, true)
	_draw_icon(String(c.icon), mc, 44, Color("fff0d2"), light, Color("2a130a"))
	if flash > 0.0:
		_glow(mc, 160 * (1.4 - 0.4 * flash), Color(1.0, 0.9, 0.65, flash * 0.9))
		_sparkle(mc, 70 + 60 * (1.0 - flash), Color(1.0, 0.94, 0.75, flash), t * 2.0)
	# title
	var tl := _wrap(Catalog.title(c), "serif", 23, w - 28)
	var ty := -h * 0.5 + 188
	var title_end := _draw_lines_px(tl, "serif", -w * 0.5, ty, w, 23, 28, Color("fff2d8"), HORIZONTAL_ALIGNMENT_CENTER, Color(0.16, 0.06, 0.02, 0.85), 1.6)
	draw_line(Vector2(-46, title_end + 4), Vector2(46, title_end + 4), Color("f0c069"), 2.5)
	# description
	var dl := _wrap(Catalog.desc(c), "body", 15, w - 34)
	var desc_end := _draw_lines_px(dl, "body", -w * 0.5, title_end + 14, w, 15, 18.5, Color("2c140a"), HORIZONTAL_ALIGNMENT_CENTER)
	# pips / tier caption
	_draw_pips(ci, c, i, 0, 140, "stone", desc_end)
	# price seal button
	var price := Catalog.next_price(c, int(owned.get(c.id, 0)))
	var pr := Rect2(-76, 190, 152, 58)
	var afford := price >= 0 and coins >= price
	draw_style_box(_sbox(Color(0, 0, 0, 0.35), 13), Rect2(pr.position + Vector2(3, 4), pr.size))
	if afford:
		_box(pr, Color("f3c268"), 13, 2, Color("5a2c10"))
		draw_texture_rect(_grad(Color("ffe08e"), Color("d99a43")), Rect2(pr.position.x + 3, pr.position.y + 3, pr.size.x - 6, pr.size.y - 6), false)
	else:
		_box(pr, Color("6c5440"), 13, 2, Color("2c1b10"))
	_text("num", pr.position.x + 8, pr.position.y + 9, str(price) if price >= 0 else "—", 34, Color("2a130a") if afford else Color(0.2, 0.15, 0.12), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x - 16.0)
	if not bool(o.sold) and price >= 0:
		var tier := int(owned.get(c.id, 0)) + 1
		if Catalog.max_tier(c) > 1:
			_text("body", pr.position.x, pr.position.y + 37, "nível %d" % tier, 14, Color(0.22, 0.1, 0.04, 0.85))
	if bool(o.sold):
		draw_style_box(_sbox(Color(0.04, 0.02, 0.01, 0.45), 18), r)


func _draw_pips(ci: Dictionary, c: Dictionary, i: int, _style: int, cy: float, _kind: String, _desc_end: float) -> void:
	var cat: Color = ci.base
	var light: Color = ci.light
	var mn := int(owned.get(c.id, 0))
	var mx := Catalog.max_tier(c)
	var txt := Catalog.tier_text(c, mn)
	var txt_col := Color("fff0d0")
	match style:
		1:
			if mx > 1 and mx <= 5:
				var total_w := float(mx - 1) * 17.0
				for p in mx:
					var pc := Vector2(-total_w * 0.5 + p * 17.0, cy)
					var pts := PackedVector2Array([pc + Vector2(0, -6), pc + Vector2(6, 0), pc + Vector2(0, 6), pc + Vector2(-6, 0)])
					if p < mn:
						draw_colored_polygon(pts, Color("f3c268"))
					else:
						draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Color(0.25, 0.12, 0.05, 0.7), 2.0, true)
				if txt != "":
					_text("body", -(CARD_W - 20.0) * 0.5, cy + 12, txt, 13, Color(0.16, 0.07, 0.03, 0.9), HORIZONTAL_ALIGNMENT_CENTER, CARD_W - 20)
			elif txt != "":
				_text("body", -(CARD_W - 20.0) * 0.5, cy - 4, txt, 15, Color(0.16, 0.07, 0.03, 0.95), HORIZONTAL_ALIGNMENT_CENTER, CARD_W - 20)
		2:
			if mx > 1 and mx <= 5:
				var total_w := float(mx - 1) * 17.0
				for p in mx:
					var pc := Vector2(-total_w * 0.5 + p * 17.0, cy)
					if p < mn:
						draw_circle(pc, 5.5, cat)
						draw_arc(pc, 5.5, 0, TAU, 14, Color("2b1710"), 2.0, true)
					else:
						draw_arc(pc, 5.5, 0, TAU, 14, Color(0.17, 0.09, 0.06, 0.65), 2.0, true)
				if txt != "":
					_text("body", -(CARD_W - 20.0) * 0.5, cy + 12, txt, 13, Color(0.17, 0.09, 0.06, 0.9), HORIZONTAL_ALIGNMENT_CENTER, CARD_W - 20)
			elif txt != "":
				_text("body", -(CARD_W - 20.0) * 0.5, cy - 4, txt, 15, Color(0.17, 0.09, 0.06, 0.95), HORIZONTAL_ALIGNMENT_CENTER, CARD_W - 20)
		_:
			if mx > 1 and mx <= 5:
				var total_w := float(mx - 1) * 18.0
				for p in mx:
					var pc := Vector2(-total_w * 0.5 + p * 18.0, cy)
					if p < mn:
						_glow(pc, 12, Color(cat.r, cat.g, cat.b, 0.8))
						draw_circle(pc, 4.5, light)
					else:
						draw_circle(pc, 3.6, Color(0.35, 0.3, 0.48, 0.8))
				if txt != "":
					_text("body", -(CARD_W - 20.0) * 0.5, cy + 12, txt, 13, Color(0.84, 0.78, 0.96, 0.92), HORIZONTAL_ALIGNMENT_CENTER, CARD_W - 20)
			elif txt != "":
				_text("body", -(CARD_W - 20.0) * 0.5, cy - 4, txt, 15, Color(0.86, 0.8, 0.97, 0.95), HORIZONTAL_ALIGNMENT_CENTER, CARD_W - 20)


func _draw_sold_stamp(i: int, ci: Dictionary, st: float) -> void:
	var cx := float(CARD_X[i]) + CARD_W * 0.5
	var cy := float(_card_y()) + CARD_H * 0.5 - 18.0
	var a := clampf(st, 0.0, 1.0)
	var col: Color = ci.light
	match style:
		1:
			var s := lerpf(1.5, 1.0, clampf(a, 0.0, 1.0))
			draw_set_transform(Vector2(cx, cy - 40), -0.14, Vector2(s, s))
			_box(Rect2(-92, -30, 184, 60), Color(0.06, 0.02, 0.01, 0.72 * a), 8, 3, Color(0.95, 0.36, 0.2, a))
			_box(Rect2(-85, -23, 170, 46), Color(0, 0, 0, 0), 5, 1.5, Color(1.0, 0.72, 0.4, a * 0.8))
			_text("serif", -85, -16, tr("SHOP_SOLD"), 25, Color(1.0, 0.82, 0.58, a), HORIZONTAL_ALIGNMENT_CENTER, 170)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		2:
			var s2 := lerpf(1.35, 1.0, clampf(a, 0.0, 1.0))
			var c2 := Vector2(cx, float(_card_y()) + CARD_H * 0.5 + 56.0)
			draw_arc(c2, 62 * s2, 0, TAU, 40, Color(0.58, 0.10, 0.08, a), 5.0, true)
			draw_arc(c2, 54 * s2, 0, TAU, 40, Color(0.58, 0.10, 0.08, a * 0.85), 2.0, true)
			_text("serif", cx - 70, c2.y - 16, tr("SHOP_SOLD"), 25, Color(0.58, 0.10, 0.08, a), HORIZONTAL_ALIGNMENT_CENTER, 140)
		_:
			var s3 := lerpf(1.4, 1.0, clampf(a, 0.0, 1.0))
			draw_set_transform(Vector2(cx, cy - 40), -0.1, Vector2(s3, s3))
			_glow(Vector2.ZERO, 150, Color(col.r, col.g, col.b, 0.4 * a))
			_box(Rect2(-90, -30, 180, 60), Color(0.06, 0.04, 0.14, 0.88 * a), 14, 2, Color(col.r, col.g, col.b, a))
			_text("serif", -84, -15, tr("SHOP_SOLD"), 24, Color(col.r, col.g, col.b, a).lightened(0.5), HORIZONTAL_ALIGNMENT_CENTER, 168)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_footer1() -> void:
	# reroll stone button
	var r := REROLL_RECT
	var hv := hover_btn == "reroll"
	var sx := sin(t * 62.0) * 9.0 * btn_shake
	r.position.x += sx
	draw_style_box(_sbox(Color(0, 0, 0, 0.42), 22), Rect2(r.position + Vector2(6, 8), r.size))
	if hv:
		_glow(r.get_center(), 250, Color(1.0, 0.72, 0.3, 0.28))
	_box(r, Color("7b4428"), 22, 3, Color("2c140a"))
	draw_texture_rect(_grad(Color("c68554") if hv else Color("a96840"), Color("6d3a20")), Rect2(r.position.x + 5, r.position.y + 5, r.size.x - 10, r.size.y - 10), false)
	draw_texture_rect(_grain_tex, Rect2(r.position.x + 6, r.position.y + 6, r.size.x - 12, r.size.y - 12), true, Color(0.1, 0.05, 0.02, 0.4))
	# spinning circular arrows seal
	var ic := Vector2(r.position.x + 66, r.position.y + 44)
	draw_circle(ic, 29, Color("3a1d0f"))
	draw_arc(ic, 29, 0, TAU, 32, Color("f3c268"), 3.5, true)
	var ang := -t * 0.6 - reroll_spin * 7.5
	draw_arc(ic, 18, ang, ang + PI * 1.45, 22, Color("ffe3a0"), 5.0, true)
	for k in 2:
		var a2 := ang + PI * 1.45 + k * PI
		var p2 := ic + Vector2(cos(a2), sin(a2)) * 18.0
		draw_colored_polygon(PackedVector2Array([p2 + Vector2(cos(a2 + PI * 0.5), sin(a2 + PI * 0.5)) * -8.0, p2 + Vector2(cos(a2), sin(a2)) * 12.0, p2 + Vector2(cos(a2 - PI * 0.5), sin(a2 - PI * 0.5)) * -8.0]), Color("ffe3a0"))
	_text_shadow("serif", r.position.x + 98, r.position.y + 15, "RE-SORTEAR", 28, Color("fff2d6"), Color(0.16, 0.06, 0.02, 0.85), 2.0)
	_coin(r.position.x + 324, r.position.y + 30, 16)
	_text("num", r.position.x + 346, r.position.y + 12, "%d" % Catalog.REROLL_COST, 34, Color("fff0c8"))
	_text("body", r.position.x + 98, r.position.y + 53, "3 ofertas novas  ·  custa %d moedas da loja" % Catalog.REROLL_COST, 15, Color(0.96, 0.83, 0.62, 0.9))
	if coins < Catalog.REROLL_COST:
		_box(r, Color(0.05, 0.02, 0.01, 0.35), 22)
	# close
	var cr := CLOSE_RECT
	var hvc := hover_btn == "close"
	_box(cr, Color(0.12, 0.06, 0.03, 0.9) if not hvc else Color("3a1d0f"), 14, 2, Color("d9a35a"))
	_text("serif", cr.position.x, cr.position.y + 13, "SAIR", 26, Color("ffe9c2") if not hvc else Color("fff6e0"), HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
	_text("body", 0, 1134, "Protótipo visual — as cartas compradas ainda não alteram o tabuleiro.", 15, Color(0.85, 0.72, 0.54, 0.75), HORIZONTAL_ALIGNMENT_CENTER, W)


func _draw_gate1() -> void:
	_draw_bg1()
	draw_rect(Rect2(0, 0, W, H), Color(0.03, 0.015, 0.008, 0.55), true)
	# tall temple doorway
	draw_rect(Rect2(170, 300, 380, 560), Color(0.08, 0.04, 0.02, 0.55), true)
	_glow(Vector2(360, 610), 480, Color(1.0, 0.6, 0.22, 0.34))
	_box(Rect2(142, 250, 436, 58), Color("8a4e2b"), 10, 3, Color("2c140a"))
	_box(Rect2(142, 826, 436, 36), Color("8a4e2b"), 8, 3, Color("2c140a"))
	for side in [0, 1]:
		var px := 122.0 if side == 0 else 552.0
		_box(Rect2(px, 250, 46, 610), Color("7a4326"), 6, 3, Color("2c140a"))
		draw_texture_rect(_grad(Color("b06c42"), Color("5a2e18")), Rect2(px + 5, 260, 36, 590), false)
		for gy in 10:
			draw_texture_rect(_glyph_texs[(gy + side * 2) % 6], Rect2(px + 11, 276 + gy * 57, 24, 24), false, Color(0.1, 0.04, 0.02, 0.5))
	_text("serif", 0, 300, "FASE %d  ·  A LOJA ABRIU" % phase, 22, Color("f5c56e"), HORIZONTAL_ALIGNMENT_CENTER, W)
	_text_shadow("serif", 0, 332, "LOJA DO TEMPLO", 56, Color("ffe9c2"), Color(0.12, 0.05, 0.02, 0.95), 4.0, HORIZONTAL_ALIGNMENT_CENTER, W)
	_wobble_line(Vector2(200, 414), Vector2(520, 414), 2.0, 2.0, Color("f0c069"), 3.0, 14)
	_text("body", 0, 442, "O mercador abre as portas a cada 5 fases.", 21, Color("f6e3c4"), HORIZONTAL_ALIGNMENT_CENTER, W)
	_text("body", 0, 470, "Cartas exclusivas em laranja, verde e roxo.", 21, Color("f6e3c4"), HORIZONTAL_ALIGNMENT_CENTER, W)
	_text("body", 0, 498, "Preços altos, efeitos raros.", 21, Color("f6e3c4"), HORIZONTAL_ALIGNMENT_CENTER, W)
	# coin reminder
	_coin(300, 562, 17)
	_text("serif", 326, 544, "%d moedas da loja" % coins, 28, Color("ffe8b8"))
	# enter button
	var r := ENTER_RECT
	var hv := hover_gate == "enter"
	if hv:
		_glow(r.get_center(), 260, Color(1.0, 0.78, 0.36, 0.36))
	draw_style_box(_sbox(Color(0, 0, 0, 0.45), 22), Rect2(r.position + Vector2(6, 8), r.size))
	_box(r, Color("7b4428"), 22, 3, Color("2c140a"))
	draw_texture_rect(_grad(Color("e0a05c") if hv else Color("c68554"), Color("8a4e2b")), Rect2(r.position.x + 5, r.position.y + 5, r.size.x - 10, r.size.y - 10), false)
	_text_shadow("serif", 200, r.position.y + 25, "ENTRAR NA LOJA", 34, Color("fff4dc"), Color(0.15, 0.06, 0.02, 0.85), 2.5, HORIZONTAL_ALIGNMENT_CENTER, 320)
	# continue without entering
	var c := CONTINUE_RECT
	var hvc := hover_gate == "continue"
	_text("body", 0, c.position.y + 14, "Continuar sem entrar", 24, Color("ffe8c4") if hvc else Color(0.88, 0.76, 0.58, 0.85), HORIZONTAL_ALIGNMENT_CENTER, W)
	if hvc:
		_wobble_line(Vector2(282, c.position.y + 46), Vector2(438, c.position.y + 46), 1.5, 3.0, Color("f0c069"), 2.5, 8)
	_text("body", 0, 1000, "3 ofertas por visita  ·  re-sorteio custa %d moedas" % Catalog.REROLL_COST, 18, Color(0.9, 0.78, 0.58, 0.75), HORIZONTAL_ALIGNMENT_CENTER, W)


# =====================================================================================================
# STYLE 2 — FEIRA DO NILO (papiro / tinta)
# =====================================================================================================

func _draw_bg2() -> void:
	if pad > 0.0:
		draw_rect(Rect2(0, 1278, W, pad + 2.0), Color("175b72"))   # tall screens: more river below, a longer awning above
		for i in int(pad / 15.0):
			var py := 1290.0 + i * 15.0
			var po := sin(t * 0.8 + i * 1.7) * 16.0
			draw_line(Vector2(60 + po, py), Vector2(230 + po, py), Color(0.85, 0.95, 0.9, 0.16), 2.0)
			draw_line(Vector2(390 - po, py + 5), Vector2(640 - po, py + 5), Color(0.85, 0.95, 0.9, 0.14), 2.0)
	draw_texture_rect(_grad(Color("f29a45"), Color("f9d790")), Rect2(0, 0, W, 760), false)
	draw_texture_rect(_grad(Color("f9d790"), Color("fbe9bd")), Rect2(0, 760, W, 520), false)
	# sun
	_glow(Vector2(560, 128), 220, Color(1.0, 0.55, 0.2, 0.45))
	draw_circle(Vector2(560, 128), 92, Color("e4562f"))
	draw_circle(Vector2(560, 128), 74, Color("f0773c"))
	draw_arc(Vector2(560, 128), 112, 0, TAU, 40, Color(0.78, 0.24, 0.14, 0.45), 3.0, true)
	# distant pyramids and palms at horizon
	var hz := 700.0
	draw_colored_polygon(PackedVector2Array([Vector2(60, hz), Vector2(190, hz - 130), Vector2(330, hz)]), Color("c97a45"))
	draw_colored_polygon(PackedVector2Array([Vector2(210, hz), Vector2(390, hz - 190), Vector2(580, hz)]), Color("b86a3c"))
	draw_colored_polygon(PackedVector2Array([Vector2(430, hz), Vector2(590, hz - 120), Vector2(760, hz)]), Color("d58a52"))
	draw_colored_polygon(PackedVector2Array([Vector2(390, hz - 190), Vector2(440, hz - 152), Vector2(430, hz)]), Color("e6a36a"))
	for px in [40.0, 690.0]:
		draw_line(Vector2(px, 760), Vector2(px + 8, 560), Color("5a361f"), 6.0)
		for j in 5:
			var ang := -PI * 0.5 + (float(j) - 2.0) * 0.45
			draw_line(Vector2(px + 8, 560), Vector2(px + 8, 560) + Vector2(cos(ang), sin(ang)) * 66.0, Color("3f6b3f"), 5.0, true)
	# Nile water at the bottom
	draw_texture_rect(_grad(Color("2f8f96"), Color("175b72")), Rect2(0, 1120, W, 160), false)
	for i in 9:
		var yy := 1140.0 + i * 15.0
		var off := sin(t * 0.8 + i) * 16.0
		draw_line(Vector2(20 + off, yy), Vector2(180 + off, yy), Color(0.85, 0.95, 0.9, 0.24), 2.0)
		draw_line(Vector2(420 - off, yy + 4), Vector2(680 - off, yy + 4), Color(0.85, 0.95, 0.9, 0.2), 2.0)
	# awning stripes at top
	for i in 12:
		var x0 := i * 62.0 - 8.0
		var col := Color("b64332") if i % 3 == 0 else (Color("2f8f86") if i % 3 == 1 else Color("f5d99a"))
		draw_colored_polygon(PackedVector2Array([Vector2(x0, -pad), Vector2(x0 + 62, -pad), Vector2(x0 + 62 + 12 * sin(t * 1.2 + i), 64), Vector2(x0 + 10 * sin(t * 1.2 + i), 64)]), col)
	draw_arc(Vector2(360, 60), 128, 0.08, PI - 0.08, 30, Color("4a2a1a"), 3.0, true)
	# papyrus sheet (no side scroll "pillars": creator, 2026-12-19)
	var sx0 := 16.0
	var sx1 := 704.0
	var sy0 := 132.0
	var sy1 := 1128.0
	# sheet body with deckled top/bottom edges only
	_box(Rect2(sx0, sy0, sx1 - sx0, sy1 - sy0), Color("f8e8c2"), 6)
	draw_rect(Rect2(sx0 + 2, sy0 + 2, sx1 - sx0 - 4, sy1 - sy0 - 4), Color("f8e8c2"), true)
	draw_texture_rect(_paper_tex, Rect2(sx0 + 8, sy0 + 8, sx1 - sx0 - 16, sy1 - sy0 - 16), true, Color(1, 0.96, 0.86, 0.35))
	for i in 28:
		var xx := sx0 + 16.0 + i * ((sx1 - sx0 - 32.0) / 27.0)
		draw_circle(Vector2(xx, sy0 + rng_hash(i + 50) % 5 - 2.0), 7.0 + (rng_hash(i + 9) % 3), Color("f8e8c2"))
		draw_circle(Vector2(xx, sy1 - rng_hash(i + 70) % 5 + 2.0), 7.0 + (rng_hash(i + 3) % 3), Color("f8e8c2"))
	# ink border lines (wobbly)
	_wobble_line(Vector2(sx0 + 16, sy0 + 12), Vector2(sx1 - 16, sy0 + 12), 2.5, 1.0, Color("35200f"), 4.0, 22)
	_wobble_line(Vector2(sx0 + 16, sy1 - 14), Vector2(sx1 - 16, sy1 - 14), 2.5, 2.0, Color("35200f"), 4.0, 22)
	_wobble_line(Vector2(sx0 + 12, sy0 + 16), Vector2(sx0 + 12, sy1 - 16), 2.5, 3.0, Color("35200f"), 4.0, 16)
	_wobble_line(Vector2(sx1 - 12, sy0 + 16), Vector2(sx1 - 12, sy1 - 16), 2.5, 4.0, Color("35200f"), 4.0, 16)
	# hanging amulets from the top rope
	for i in 6:
		var hx := 86.0 + i * 106.0
		var sw := sin(t * 1.1 + i * 1.3) * 5.0
		draw_line(Vector2(hx, 58), Vector2(hx + sw, 118 + 6 * (i % 2)), Color("4a2a1a"), 2.0)
		var hc: Color = [Color("e07a2f"), Color("2f9f86"), Color("8d63d6")][i % 3]
		draw_circle(Vector2(hx + sw, 128 + 6 * (i % 2)), 8.0, hc)
		draw_arc(Vector2(hx + sw, 128 + 6 * (i % 2)), 8.0, 0, TAU, 14, Color("35200f"), 2.0, true)
	# motes / painted dust
	for m in _motes:
		var p2: Vector2 = m.p + m.v * fmod(t, 40.0)
		p2.y = fposmod(p2.y, H)
		draw_circle(p2, m.s * 0.7, Color(0.45, 0.27, 0.14, 0.12 + 0.08 * sin(t * m.sp + m.ph)))


func rng_hash(n: int) -> int:
	var x := (n * 374761393 + 668265263) & 0x7fffffff
	x = ((x ^ (x >> 13)) * 1274126177) & 0x7fffffff
	return x ^ (x >> 16)


func _draw_header2() -> void:
	# no text above "FEIRA DO NILO" (creator, 2026-12-19)
	_text_shadow("serif", 20, 158, tr("SHOP_TITLE"), 44, Color("2b1710"), Color(0.98, 0.88, 0.66, 0.8), 2.0, HORIZONTAL_ALIGNMENT_CENTER, W - 40)
	# brush underline
	_wobble_line(Vector2(246, 218), Vector2(474, 217), 2.2, 2.0, Color("b64332"), 5.0, 12)
	_wobble_line(Vector2(264, 224), Vector2(456, 223), 1.6, 4.0, Color("b64332"), 2.2, 10)
	# coin tally, painted (single line under the title)
	_coin(262, 252, 13)
	_text("serif", 282, 235, "%d" % coins, 25, Color("2b1710"), HORIZONTAL_ALIGNMENT_LEFT, 58)
	_text("body", 346, 241, tr("SHOP_PURSE_UNIT"), 17, Color(0.36, 0.22, 0.12, 0.9))


func _draw_card2_at(c: Dictionary, o: Dictionary, i: int, ci: Dictionary, flash: float, cx: float, cy: float) -> void:
	var cat: Color = ci.base
	var deep: Color = ci.deep
	var light: Color = ci.light
	var ink := Color("2b1710")
	var w := CARD_W
	var h := CARD_H
	var x0 := cx - w * 0.5
	var y0 := cy - h * 0.5
	var r := Rect2(x0, y0, w, h)
	# drop shadow + papyrus slip (deckled: rect + edge bumps)
	draw_style_box(_sbox(Color(0.15, 0.08, 0.04, 0.24), 10), Rect2(x0 + 6, y0 + 8, w, h))
	_box(r, Color("fbf1d4"), 8, 2, Color("3a2414"))
	for j in 13:
		var yy := y0 + 12.0 + j * ((h - 24.0) / 12.0)
		draw_circle(Vector2(x0 + float((j * 7) % 4) - 1.0, yy), 5.0, Color("fbf1d4"))
		draw_circle(Vector2(x0 + w - float((j * 5) % 4) + 1.0, yy), 5.0, Color("fbf1d4"))
	draw_texture_rect(_grain_tex, Rect2(x0 + 8, y0 + 8, w - 16, h - 16), true, Color(0.32, 0.2, 0.1, 0.22))
	# inner ink frame
	_wobble_line(Vector2(x0 + 12, y0 + 12), Vector2(x0 + w - 12, y0 + 12), 1.8, float(i) + 1.0, ink, 2.2, 10)
	_wobble_line(Vector2(x0 + 12, y0 + h - 12), Vector2(x0 + w - 12, y0 + h - 12), 1.8, float(i) + 2.0, ink, 2.2, 10)
	# pigment wash top: overlapping translucent blobs + halftone dots
	var wash_c := Vector2(cx, y0 + 118)
	for b in 4:
		var off := Vector2(cos(b * 1.9 + i) * 34.0, sin(b * 1.4 + i) * 22.0)
		draw_circle(wash_c + off, 54.0 - b * 6.0, Color(cat.r, cat.g, cat.b, 0.16))
	draw_circle(wash_c, 60.0, Color(cat.r, cat.g, cat.b, 0.22))
	for gy in 14:
		for gx in 15:
			if (gx + gy) % 2 == 0:
				var dy := y0 + 30.0 + gy * 10.0
				if dy < y0 + 182.0:
					draw_circle(Vector2(x0 + 20.0 + gx * 10.5, dy), 1.7, Color(deep.r, deep.g, deep.b, 0.32))
	# category tab
	var tw := 104.0
	draw_colored_polygon(PackedVector2Array([Vector2(cx - tw * 0.5, y0 + 12), Vector2(cx + tw * 0.5, y0 + 12), Vector2(cx + tw * 0.5 + 6, y0 + 42), Vector2(cx - tw * 0.5 - 6, y0 + 42)]), deep)
	_text("num", cx - tw * 0.5, y0 + 16, Catalog.tag(c), 22, light, HORIZONTAL_ALIGNMENT_CENTER, tw)
	# icon with ink circle
	var ic := Vector2(cx, y0 + 122)
	draw_circle(ic, 50, Color(0.98, 0.94, 0.82, 0.55))
	draw_arc(ic, 50, 0.2, TAU - 0.1, 30, ink, 3.0, true)
	draw_arc(ic, 44, 3.3, 6.5, 24, Color(cat.r, cat.g, cat.b, 0.55), 4.0, true)
	_draw_icon(String(c.icon), ic, 40, ink, cat, ink)
	if flash > 0.0:
		_glow(ic, 150 * (1.4 - 0.4 * flash), Color(cat.r, cat.g, cat.b, flash * 0.6))
		_sparkle(ic, 60 + 70 * (1.0 - flash), Color(cat.r, cat.g, cat.b, flash * 0.9), t * 1.5)
	# title (TextGuard box centred on the card)
	var title_w := w - 36.0
	var tl := _wrap(Catalog.title(c), "serif", 23, title_w)
	var ty := y0 + 190
	var title_end := _draw_lines_px(tl, "serif", cx - title_w * 0.5, ty, title_w, 23, 34.0, ink, HORIZONTAL_ALIGNMENT_CENTER)
	_wobble_line(Vector2(cx - 44, title_end + 4), Vector2(cx + 44, title_end + 5), 1.8, float(i) + 3.0, cat, 4.0, 8)
	if bool(o.sold):
		_box(r, Color(0.14, 0.08, 0.04, 0.34), 8)
		return
	# description
	var desc_w := w - 44.0
	var dl := _wrap(Catalog.desc(c), "body", 15, desc_w)
	_draw_lines_px(dl, "body", cx - desc_w * 0.5, title_end + 16, desc_w, 15, 21.0, Color("3a2318"), HORIZONTAL_ALIGNMENT_CENTER, Color(0.2, 0.1, 0.05, 0.18), 1.0)
	# pips / tier caption (clear row between description and price seal)
	var mn := int(owned.get(c.id, 0))
	var mx := Catalog.max_tier(c)
	var txt := Catalog.tier_text(c, mn)
	var pcy := cy + 128.0
	if mx > 1 and mx <= 5:
		var total_w := float(mx - 1) * 17.0
		for p in mx:
			var pc := Vector2(cx - total_w * 0.5 + p * 17.0, pcy)
			if p < mn:
				draw_circle(pc, 5.5, cat)
				draw_arc(pc, 5.5, 0, TAU, 14, ink, 2.0, true)
			else:
				draw_arc(pc, 5.5, 0, TAU, 14, Color(0.17, 0.09, 0.06, 0.65), 2.0, true)
		if txt != "":
			_text("body", cx - desc_w * 0.5, pcy + 13, txt, 13, Color(0.17, 0.09, 0.06, 0.9), HORIZONTAL_ALIGNMENT_CENTER, desc_w)
	elif txt != "":
		_text("body", cx - desc_w * 0.5, pcy - 5, txt, 15, Color(0.17, 0.09, 0.06, 0.95), HORIZONTAL_ALIGNMENT_CENTER, desc_w)
	# price stamped seal
	var price := Catalog.next_price(c, int(owned.get(c.id, 0)))
	var pc2 := Vector2(cx, cy + 226.0)
	var afford := price >= 0 and coins >= price
	draw_circle(pc2 + Vector2(3, 4), 41, Color(0, 0, 0, 0.22))
	if afford:
		draw_circle(pc2, 39, Color(cat.r, cat.g, cat.b, 1.0))
		draw_arc(pc2, 39, 0, TAU, 30, ink, 3.0, true)
		draw_arc(pc2, 33, 0, TAU, 30, Color(1.0, 0.95, 0.8, 0.65), 2.0, true)
	else:
		draw_circle(pc2, 39, Color(0.62, 0.55, 0.44))
		draw_arc(pc2, 39, 0, TAU, 30, ink, 3.0, true)
	_text("num", pc2.x - 31, pc2.y - 17, str(price) if price >= 0 else "—", 31, Color("fff4dc") if afford else Color(0.25, 0.2, 0.16), HORIZONTAL_ALIGNMENT_CENTER, 62)


func _draw_footer2() -> void:
	var r := reroll_rect()
	var hv := hover_btn == "reroll"
	var sx := sin(t * 62.0) * 9.0 * btn_shake
	r.position.x += sx
	# painted red seal
	draw_style_box(_sbox(Color(0, 0, 0, 0.22), 30), Rect2(r.position + Vector2(5, 7), r.size))
	_box(r, Color("b64332") if not hv else Color("cc533c"), 30, 3, Color("3a1d12"))
	_box(Rect2(r.position.x + 5, r.position.y + 5, r.size.x - 10, r.size.y - 10), Color(0, 0, 0, 0), 26, 1.5, Color(1.0, 0.88, 0.68, 0.55))
	# brush swirl icon
	var ic := Vector2(r.position.x + 58, r.position.y + 44)
	draw_arc(ic, 22, -t * 1.2 - reroll_spin * 7.0, -t * 1.2 - reroll_spin * 7.0 + PI * 1.4, 22, Color("fff0ca"), 5.0, true)
	draw_arc(ic, 12, 1.0 - t * 1.2, 1.0 - t * 1.2 + PI * 1.2, 16, Color("fff0ca"), 4.0, true)
	_text_shadow("serif", r.position.x + 92, r.position.y + 12, tr("SHOP_REROLL"), 27, Color("fff4dc"), Color(0.2, 0.06, 0.03, 0.7), 2.0)
	_coin(r.position.x + 326, r.position.y + 35, 15)
	_text("num", r.position.x + 346, r.position.y + 17, "%d" % Catalog.REROLL_COST, 30, Color("fff0ca"), HORIZONTAL_ALIGNMENT_LEFT, 46)
	_text("body", r.position.x + 92, r.position.y + 58, tr("SHOP_REROLL_SUB") % Catalog.REROLL_COST, 14, Color(1.0, 0.9, 0.75, 0.92), HORIZONTAL_ALIGNMENT_LEFT, 346)
	if coins < Catalog.REROLL_COST:
		_box(r, Color(0.1, 0.06, 0.03, 0.35), 30)
	if ad_k > 0.01:
		_draw_ad_button()
	# close ink button
	var cr := CLOSE_RECT
	var hvc := hover_btn == "close"
	_text("serif", cr.position.x, cr.position.y + 14, tr("SHOP_LEAVE"), 28, Color("b64332") if hvc else Color("3a2318"), HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
	if hvc:
		_wobble_line(Vector2(cr.position.x + 70, cr.position.y + 48), Vector2(cr.position.x + 134, cr.position.y + 47), 2.0, 2.0, Color("b64332"), 3.0, 8)


## The free draw of the visit: the same painted seal in Nile pigment, with a brushed play mark; gone once used.
func _draw_ad_button() -> void:
	var hv := hover_btn == "ad"
	var r := AD_RECT
	r.position.x += 34.0 * (1.0 - ad_k)
	draw_style_box(_sbox(Color(0, 0, 0, 0.22 * ad_k), 30), Rect2(r.position + Vector2(5, 7), r.size))
	_box(r, Color(Color("3a9a8f") if hv else Color("2f8f86"), ad_k), 30, 3, Color(Color("12302c"), ad_k))
	_box(Rect2(r.position.x + 5, r.position.y + 5, r.size.x - 10, r.size.y - 10), Color(0, 0, 0, 0), 26, 1.5, Color(0.86, 1.0, 0.9, 0.55 * ad_k))
	var ic := Vector2(r.position.x + 32, r.position.y + 44)
	var cream := Color(Color("fff0ca"), ad_k)
	draw_arc(ic, 16, -0.3 - t * 0.5, -0.3 - t * 0.5 + PI * 1.7, 22, cream, 3.5, true)
	draw_colored_polygon(PackedVector2Array([ic + Vector2(-5, -8), ic + Vector2(9, 0), ic + Vector2(-5, 8)]), cream)
	_text_shadow("serif", r.position.x + 56, r.position.y + 15, tr("SHOP_AD_REROLL"), 20, Color(Color("fff4dc"), ad_k), Color(0.03, 0.16, 0.14, 0.7 * ad_k), 2.0, HORIZONTAL_ALIGNMENT_LEFT, 126)
	_text("body", r.position.x + 56, r.position.y + 49, "·  %s" % tr("SHOP_AD_REROLL_SUB"), 16, Color(0.93, 1.0, 0.92, 0.95 * ad_k), HORIZONTAL_ALIGNMENT_LEFT, 120)


func _draw_gate2() -> void:
	_draw_bg2()
	# painted watermark in the open papyrus field (no broken ink lines across the button)
	draw_texture_rect(_glyph_texs[3], Rect2(212, 560, 296, 296), false, Color(0.52, 0.26, 0.14, 0.16))
	# big painted title over the papyrus (no text above the fair)
	_text_shadow("serif", 0, 224, tr("SHOP_TITLE"), 66, Color("2b1710"), Color(0.98, 0.88, 0.66, 0.8), 3.0, HORIZONTAL_ALIGNMENT_CENTER, W)
	_wobble_line(Vector2(190, 324), Vector2(530, 320), 4.0, 1.0, Color("b64332"), 8.0, 14)
	_text("body", 0, 352, tr("SHOP_GATE_1"), 18, Color("3a2318"), HORIZONTAL_ALIGNMENT_CENTER, W)
	_text("body", 0, 378, tr("SHOP_GATE_2"), 18, Color("3a2318"), HORIZONTAL_ALIGNMENT_CENTER, W)
	_text("body", 0, 404, tr("SHOP_GATE_3"), 18, Color("3a2318"), HORIZONTAL_ALIGNMENT_CENTER, W)
	# coin pouch tally
	_coin(316, 470, 19)
	_text("serif", 344, 450, tr("SHOP_PURSE") % coins, 30, Color("2b1710"))
	# enter button painted seal
	var r := ENTER_RECT
	var hv := hover_gate == "enter"
	if hv:
		_glow(r.get_center(), 260, Color(0.72, 0.28, 0.2, 0.25))
	draw_style_box(_sbox(Color(0, 0, 0, 0.24), 32), Rect2(r.position + Vector2(5, 8), r.size))
	_box(r, Color("b64332") if not hv else Color("cc533c"), 32, 3, Color("3a1d12"))
	_box(Rect2(r.position.x + 6, r.position.y + 6, r.size.x - 12, r.size.y - 12), Color(0, 0, 0, 0), 26, 1.5, Color(1.0, 0.9, 0.72, 0.6))
	_text_shadow("serif", 200, r.position.y + 27, tr("SHOP_ENTER"), 29, Color("fff4dc"), Color(0.2, 0.06, 0.03, 0.7), 2.5, HORIZONTAL_ALIGNMENT_CENTER, 320)
	var c := CONTINUE_RECT
	var hvc := hover_gate == "continue"
	_text("serif", 0, c.position.y + 14, tr("SHOP_SKIP"), 24, Color("b64332") if hvc else Color("3a2318"), HORIZONTAL_ALIGNMENT_CENTER, W)
	if hvc:
		_wobble_line(Vector2(262, c.position.y + 47), Vector2(458, c.position.y + 46), 2.0, 3.0, Color("b64332"), 3.0, 10)
	_text("body", 0, 1000, tr("SHOP_GATE_4") % Catalog.REROLL_COST, 19, Color(0.32, 0.2, 0.12, 0.85), HORIZONTAL_ALIGNMENT_CENTER, W)


# =====================================================================================================
# STYLE 3 — MERCADO DO OCASO (noite / vitral / lanternas)
# =====================================================================================================

func _draw_bg3() -> void:
	draw_texture_rect(_grad(Color("07081d"), Color("2a1646")), Rect2(0, 0, W, 860), false)
	draw_texture_rect(_grad(Color("2a1646"), Color("0d0a1e")), Rect2(0, 860, W, 420), false)
	# stars
	for s in _stars:
		var a := 0.35 + 0.55 * absf(sin(t * float(s.sp) + float(s.ph)))
		draw_circle(s.p, s.s, Color(0.85, 0.82, 1.0, a))
	# big moon-sun disc (top right, clear of the title)
	var mc := Vector2(646, 88)
	_glow(mc, 150, Color(1.0, 0.78, 0.42, 0.22 + 0.04 * sin(t * 1.4)))
	draw_circle(mc, 48, Color("ffe3a0"))
	draw_circle(mc, 39, Color("ffd27a"))
	draw_arc(mc, 58, 0, TAU, 40, Color(1.0, 0.82, 0.48, 0.35), 2.5, true)
	draw_arc(mc, 70, 0.4, 2.7, 30, Color(1.0, 0.82, 0.48, 0.16), 2.0, true)
	# skyline: domes, arches, minarets, palms
	var base_y := 1080.0
	var sky_col := Color("080818")
	draw_rect(Rect2(0, base_y, W, H - base_y), sky_col, true)
	# domes
	for dx in [90.0, 360.0, 610.0]:
		draw_rect(Rect2(dx - 62, base_y - 72, 124, 74), sky_col, true)
		draw_circle(Vector2(dx, base_y - 72), 62, sky_col)
		draw_line(Vector2(dx, base_y - 146), Vector2(dx, base_y - 128), sky_col, 5.0)
		draw_circle(Vector2(dx, base_y - 150), 5.0, Color("ffd27a"))
		# warm windows
		for wx in 3:
			var fa := 0.55 + 0.35 * sin(t * 2.0 + dx + wx * 1.7)
			draw_circle(Vector2(dx - 28 + wx * 28, base_y - 36), 5.5, Color(1.0, 0.72, 0.32, fa))
	# arcade columns silhouette
	for i in 9:
		var ax := 20.0 + i * 84.0
		draw_rect(Rect2(ax, base_y - 40, 14, 40), sky_col, true)
		draw_arc(Vector2(ax + 42, base_y - 40), 42, PI, TAU, 16, sky_col, 14.0, true)
	# hanging lanterns across top
	for row in 2:
		var y0 := 36.0 + row * 34.0
		var pts := PackedVector2Array()
		for i in 21:
			var u := float(i) / 20.0
			pts.append(Vector2(u * W, y0 + sin(u * PI) * (46.0 + row * 12.0)))
		draw_polyline(pts, Color(0.72, 0.58, 0.82, 0.35), 2.0, true)
		for i in 5:
			var u2 := 0.1 + i * 0.2 + row * 0.05
			var lx := u2 * W + sin(t * 0.9 + i + row) * 6.0
			var ly := y0 + sin(u2 * PI) * (46.0 + row * 12.0) + 24.0 + row * 10.0
			var lcol: Color = [Color("ffab2e"), Color("2fe0a2"), Color("b06bff"), Color("ff7b54")][(i + row) % 4]
			_glow(Vector2(lx, ly), 54 + 6 * sin(t * 2.0 + i), Color(lcol.r, lcol.g, lcol.b, 0.35))
			draw_line(Vector2(lx, ly - 34), Vector2(lx, ly - 18), Color(0.75, 0.62, 0.85, 0.6), 2.0)
			draw_colored_polygon(PackedVector2Array([Vector2(lx, ly - 20), Vector2(lx + 12, ly - 4), Vector2(lx, ly + 18), Vector2(lx - 12, ly - 4)]), lcol)
			draw_polyline(PackedVector2Array([Vector2(lx, ly - 20), Vector2(lx + 12, ly - 4), Vector2(lx, ly + 18), Vector2(lx - 12, ly - 4), Vector2(lx, ly - 20)]), Color(1.0, 0.95, 0.8, 0.55), 1.5, true)
	# floor glow
	_glow(Vector2(360, 1120), 460, Color(0.55, 0.32, 0.85, 0.18))
	# embers / fireflies
	for m in _motes:
		var p: Vector2 = m.p + m.v * fmod(t, 40.0)
		p.y = fposmod(p.y, H)
		var a := 0.2 + 0.5 * absf(sin(t * float(m.sp) + float(m.ph)))
		var ec := Color(1.0, 0.78, 0.38, a) if int(m.s * 10.0) % 3 != 0 else Color(0.55, 0.85, 1.0, a * 0.8)
		_glow(p, 7.0 + m.s * 2.0, ec)
		draw_circle(p, m.s * 0.55, ec)


func _draw_header3() -> void:
	_text("serif", 0, 26, "FASE %d  ·  O MERCADO ABRIU" % phase, 17, Color("cdb8ff"), HORIZONTAL_ALIGNMENT_CENTER, W)
	_glow(Vector2(360, 92), 250, Color(0.7, 0.45, 1.0, 0.18))
	_text_shadow("eleg", 0, 54, "MERCADO DO OCASO", 52, Color("ffe8b0"), Color(0.06, 0.03, 0.14, 0.95), 3.0, HORIZONTAL_ALIGNMENT_CENTER, W)
	# glass coin plaque
	var r := Rect2(226, 140, 268, 54)
	_box(r, Color(0.07, 0.05, 0.15, 0.88), 27, 2, Color(0.92, 0.78, 0.46, 0.85))
	_glow(Vector2(r.position.x + 32, r.position.y + 27), 38 + 4 * sin(t * 2.6), Color(1.0, 0.8, 0.42, 0.38))
	_coin(r.position.x + 32, r.position.y + 27, 16)
	_text("serif", r.position.x + 56, r.position.y + 7, "%d" % coins, 33, Color("ffeab8"))
	_text("body", r.position.x + 130, r.position.y + 17, "moedas da loja", 16, Color(0.82, 0.76, 0.95, 0.9), HORIZONTAL_ALIGNMENT_RIGHT, 122)


func _arch_points(hw: float, top_y: float, bottom_y: float, r: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(Vector2(hw, bottom_y))
	pts.append(Vector2(-hw, bottom_y))
	pts.append(Vector2(-hw, top_y))
	pts.append(Vector2(hw, top_y))
	return pts


func _draw_card3_local(c: Dictionary, o: Dictionary, i: int, ci: Dictionary, flash: float) -> void:
	var cat: Color = ci.base
	var deep: Color = ci.deep
	var light: Color = ci.light
	var w := CARD_W
	var h := CARD_H
	var r := Rect2(-w * 0.5, -h * 0.5, w, h)
	var pulse := 0.5 + 0.5 * sin(t * 2.2 + i * 1.3)
	# obsidian frame (rounded body + arch top illusion)
	draw_style_box(_sbox(Color(0, 0, 0, 0.5), 26), Rect2(r.position + Vector2(5, 9), r.size))
	_box(r, Color("120c22"), 26, 3, Color("e6c276"))
	draw_rect(Rect2(r.position.x + 5, r.position.y + 5, w - 10, h - 10), Color(0, 0, 0, 0), false, 1.0)
	# glass window (rounded top into arch): union of circle + rect
	var gw := 148.0
	var gtop := r.position.y + 22.0
	var gbot := r.position.y + 232.0
	var gy := gtop + gw * 0.5
	var gr := gw * 0.5
	draw_circle(Vector2(0, gy), gr, deep)
	draw_rect(Rect2(-gw * 0.5, gy, gw, gbot - gy), deep, true)
	# smooth vertical gradient strips (clipped manually inside arch geometry via horizontal bands)
	# top semicircle bands
	for b in 10:
		var f := float(b) / 10.0
		var c1 := deep.lerp(cat, 0.55 + 0.25 * f).lerp(light, 0.25 * f * (0.5 + 0.5 * pulse))
		var yb := gtop + f * gr
		var half := sqrt(maxf(0.0, gr * gr - pow(gy - yb, 2.0)))
		if half > 0.0:
			draw_rect(Rect2(-half, yb, half * 2.0, gr / 10.0 + 1.0), c1, true)
	for b in 8:
		var f2 := float(b) / 8.0
		var c2 := cat.lerp(deep, 0.35 + 0.55 * f2)
		draw_rect(Rect2(-gr, gy + f2 * (gbot - gy), gr * 2.0, (gbot - gy) / 8.0 + 1.0), c2, true)
	# inner glow + cracks/highlights
	_glow(Vector2(0, gy - 10), 110 + 10 * pulse, Color(cat.r, cat.g, cat.b, 0.55 + 0.15 * pulse))
	_glow(Vector2(0, gy - 10), 60, Color(1.0, 0.92, 0.75, 0.35 + 0.1 * pulse))
	for d in 3:
		var ang := -2.3 + d * 0.65 + i
		draw_line(Vector2(0, gy) + Vector2(cos(ang), sin(ang)) * (16 + 6 * d), Vector2(0, gy) + Vector2(cos(ang), sin(ang)) * (48 + 8 * d), Color(1.0, 0.95, 0.85, 0.25), 1.5, true)
	# metal tracery over glass: ring, star lines, corner curls
	draw_arc(Vector2(0, gy), gr - 2.0, 0, TAU, 40, Color("e6c276"), 2.5, true)
	draw_arc(Vector2(0, gy), 54.0, 0, TAU, 32, Color(0.07, 0.05, 0.14, 0.85), 4.0, true)
	draw_arc(Vector2(0, gy), 48.0, 0, TAU, 32, Color(1.0, 0.92, 0.72, 0.35), 1.2, true)
	for a in 8:
		var ang2 := float(a) * PI / 4.0 + 0.39
		draw_line(Vector2(0, gy) + Vector2(cos(ang2), sin(ang2)) * 56.0, Vector2(0, gy) + Vector2(cos(ang2), sin(ang2)) * (78.0 + 4 * (a % 2)), Color("110b20"), 3.0, true)
	# icon glowing inside
	_draw_icon(String(c.icon), Vector2(0, gy), 42.0, Color("fff4d0"), light, Color("0d0818"))
	if flash > 0.0:
		_glow(Vector2(0, gy), 170 * (1.4 - 0.4 * flash), Color(1.0, 0.9, 0.65, flash * 0.85))
		_sparkle(Vector2(0, gy), 60 + 70 * (1.0 - flash), Color(1.0, 0.95, 0.8, flash), t * 1.6)
	# pendant ring at top
	draw_arc(Vector2(0, r.position.y + 8), 11, 0, TAU, 18, Color("e6c276"), 3.0, true)
	# title
	var tl := _wrap(Catalog.title(c), "serif", 23, w - 28)
	var ty := gbot + 12.0
	var title_end := _draw_lines_px(tl, "serif", -w * 0.5, ty, w, 23, 28, Color("fff1d6"), HORIZONTAL_ALIGNMENT_CENTER, Color(0.03, 0.02, 0.08, 0.9), 1.5)
	_wobble_line(Vector2(-44, title_end + 4), Vector2(44, title_end + 4), 1.2, float(i) + 1.0, Color(cat.r, cat.g, cat.b, 0.9), 2.5, 8)
	# desc
	var dl := _wrap(Catalog.desc(c), "body", 15, w - 34)
	_draw_lines_px(dl, "body", -w * 0.5, title_end + 14, w, 15, 18.5, Color("d9cdec"), HORIZONTAL_ALIGNMENT_CENTER)
	# pips
	var mn := int(owned.get(c.id, 0))
	var mx := Catalog.max_tier(c)
	var txt := Catalog.tier_text(c, mn)
	var pcy := 142.0
	if mx > 1 and mx <= 5:
		var total_w := float(mx - 1) * 18.0
		for p in mx:
			var pc := Vector2(-total_w * 0.5 + p * 18.0, pcy)
			if p < mn:
				_glow(pc, 11, Color(cat.r, cat.g, cat.b, 0.85))
				draw_circle(pc, 4.5, light)
			else:
				draw_circle(pc, 3.6, Color(0.35, 0.3, 0.48, 0.85))
		if txt != "":
			_text("body", -(w - 20.0) * 0.5, pcy + 12, txt, 13, Color(0.84, 0.78, 0.96, 0.92), HORIZONTAL_ALIGNMENT_CENTER, w - 20)
	elif txt != "":
		_text("body", -(w - 20.0) * 0.5, pcy - 4, txt, 15, Color(0.86, 0.8, 0.97, 0.95), HORIZONTAL_ALIGNMENT_CENTER, w - 20)
	# price plaque
	var price := Catalog.next_price(c, int(owned.get(c.id, 0)))
	var pr := Rect2(-78, 190, 156, 56)
	var afford := price >= 0 and coins >= price
	if afford:
		_glow(pr.get_center(), 120 + 8 * pulse, Color(1.0, 0.78, 0.36, 0.25 + 0.08 * pulse))
	_box(pr, Color("1a1230") if afford else Color("221b2c"), 28, 2, Color("e6c276") if afford else Color(0.45, 0.4, 0.52))
	_text("num", pr.position.x + 8, pr.position.y + 8, str(price) if price >= 0 else "—", 33, Color("ffe6a8") if afford else Color(0.55, 0.5, 0.62), HORIZONTAL_ALIGNMENT_CENTER, pr.size.x - 16.0)
	if not bool(o.sold) and price >= 0 and Catalog.max_tier(c) > 1:
		_text("body", pr.position.x, pr.position.y + 36, "nível %d" % (int(owned.get(c.id, 0)) + 1), 13, Color(0.8, 0.74, 0.92, 0.85))
	if bool(o.sold):
		draw_style_box(_sbox(Color(0.03, 0.02, 0.07, 0.55), 26), r)


func _draw_footer3() -> void:
	var r := REROLL_RECT
	var hv := hover_btn == "reroll"
	var sx := sin(t * 62.0) * 9.0 * btn_shake
	r.position.x += sx
	var pulse := 0.5 + 0.5 * sin(t * 2.4)
	_glow(r.get_center(), 240 + 16 * pulse, Color(0.65, 0.4, 1.0, 0.16 + (0.08 if hv else 0.0) + 0.04 * pulse))
	draw_style_box(_sbox(Color(0, 0, 0, 0.5), 44), Rect2(r.position + Vector2(5, 8), r.size))
	_box(r, Color("17102c") if not hv else Color("221640"), 44, 2, Color("e6c276"))
	_box(Rect2(r.position.x + 5, r.position.y + 5, r.size.x - 10, r.size.y - 10), Color(0, 0, 0, 0), 39, 1.0, Color(0.8, 0.66, 0.95, 0.25))
	# sun wheel
	var ic := Vector2(r.position.x + 62, r.position.y + 44)
	var spin := t * 0.5 + reroll_spin * 8.0
	_glow(ic, 44, Color(1.0, 0.78, 0.36, 0.4 + 0.12 * pulse))
	for k in 8:
		var a := spin + float(k) * TAU / 8.0
		draw_line(ic + Vector2(cos(a), sin(a)) * 14.0, ic + Vector2(cos(a), sin(a)) * 27.0, Color("ffd98c"), 4.0, true)
	draw_circle(ic, 12, Color("ffe9b0"))
	draw_arc(ic, 30, 0, TAU, 28, Color(0.92, 0.78, 0.46, 0.8), 2.0, true)
	_text_shadow("serif", r.position.x + 98, r.position.y + 15, "RE-SORTEAR", 28, Color("ffeab8"), Color(0.04, 0.02, 0.1, 0.9), 2.0)
	_coin(r.position.x + 324, r.position.y + 30, 16)
	_text("num", r.position.x + 346, r.position.y + 12, "%d" % Catalog.REROLL_COST, 34, Color("ffeab8"))
	_text("body", r.position.x + 98, r.position.y + 53, "3 ofertas novas  ·  custa %d moedas da loja" % Catalog.REROLL_COST, 15, Color(0.82, 0.76, 0.94, 0.9))
	if coins < Catalog.REROLL_COST:
		_box(r, Color(0.03, 0.02, 0.08, 0.4), 44)
	# close
	var cr := CLOSE_RECT
	var hvc := hover_btn == "close"
	_box(cr, Color(0.08, 0.06, 0.17, 0.85) if not hvc else Color(0.15, 0.1, 0.3, 0.95), 29, 1.5, Color(0.86, 0.76, 0.98, 0.65 if hvc else 0.4))
	if hvc:
		_glow(cr.get_center(), 110, Color(0.72, 0.55, 1.0, 0.3))
	_text("serif", cr.position.x, cr.position.y + 13, "SAIR", 26, Color("f3e8ff") if hvc else Color("c8b9e6"), HORIZONTAL_ALIGNMENT_CENTER, cr.size.x)
	_text("body", 0, 1136, "Protótipo visual — as cartas compradas ainda não alteram o tabuleiro.", 15, Color(0.72, 0.66, 0.86, 0.7), HORIZONTAL_ALIGNMENT_CENTER, W)


func _draw_gate3() -> void:
	_draw_bg3()
	# title above the portal
	_text("serif", 0, 146, "FASE %d  ·  O MERCADO ABRIU" % phase, 20, Color("cdb8ff"), HORIZONTAL_ALIGNMENT_CENTER, W)
	_glow(Vector2(360, 208), 300, Color(0.7, 0.45, 1.0, 0.24))
	_text_shadow("eleg", 0, 170, "MERCADO DO OCASO", 64, Color("ffe8b0"), Color(0.05, 0.02, 0.12, 0.95), 3.0, HORIZONTAL_ALIGNMENT_CENTER, W)
	_wobble_line(Vector2(196, 262), Vector2(524, 262), 2.5, 2.0, Color("e6c276"), 3.0, 14)
	# glowing portal-card (wide, so the text sits inside its dark interior without strokes crossing it)
	var pr := Rect2(92, 294, 536, 690)
	_glow(pr.get_center(), 470, Color(0.62, 0.36, 1.0, 0.26))
	draw_style_box(_sbox(Color(0, 0, 0, 0.45), 54), Rect2(pr.position + Vector2(6, 10), pr.size))
	_box(pr, Color(0.08, 0.05, 0.18, 0.86), 54, 3, Color("e6c276"))
	_box(Rect2(pr.position.x + 8, pr.position.y + 8, pr.size.x - 16, pr.size.y - 16), Color(0, 0, 0, 0), 46, 1.5, Color(1.0, 0.86, 0.55, 0.35))
	# lantern epigraph inside the top of the portal
	for i in 5:
		var lx := 190.0 + i * 85.0
		var lc: Color = [Color("ffab2e"), Color("2fe0a2"), Color("b06bff"), Color("ff7b54"), Color("ffd27a")][i]
		_glow(Vector2(lx, 332), 34, Color(lc.r, lc.g, lc.b, 0.45))
		draw_colored_polygon(PackedVector2Array([Vector2(lx, 322), Vector2(lx + 8, 332), Vector2(lx, 344), Vector2(lx - 8, 332)]), lc)
	_text("body", 0, 372, "Quando a noite cai sobre a 5ª fase, as lanternas acendem.", 21, Color("e6dcf6"), HORIZONTAL_ALIGNMENT_CENTER, W)
	_text("body", 0, 400, "Cartas exclusivas em âmbar, esmeralda e ametista.", 21, Color("e6dcf6"), HORIZONTAL_ALIGNMENT_CENTER, W)
	_text("body", 0, 428, "Preço alto, efeito raro.", 21, Color("d8cceb"), HORIZONTAL_ALIGNMENT_CENTER, W)
	_coin(296, 486, 17)
	_text("serif", 324, 468, "%d moedas da loja" % coins, 29, Color("ffe8b8"))
	# small arcade arches decoration above the buttons
	for i in 5:
		var sx := 196.0 + i * 84.0
		draw_arc(Vector2(sx, 720), 36, PI, TAU, 18, Color(0.9, 0.78, 0.48, 0.26), 2.0, true)
		_glow(Vector2(sx, 714), 40, Color(0.65, 0.45, 1.0, 0.15))
	# enter button glowing
	var r := ENTER_RECT
	var hv := hover_gate == "enter"
	if hv:
		_glow(r.get_center(), 270, Color(1.0, 0.8, 0.42, 0.34))
	draw_style_box(_sbox(Color(0, 0, 0, 0.5), 44), Rect2(r.position + Vector2(5, 9), r.size))
	_box(r, Color("1b1236") if not hv else Color("2a1c52"), 44, 2.5, Color("ffe0a0") if hv else Color("e6c276"))
	_box(Rect2(r.position.x + 5, r.position.y + 5, r.size.x - 10, r.size.y - 10), Color(0, 0, 0, 0), 39, 1.0, Color(0.8, 0.66, 0.95, 0.35))
	_text_shadow("serif", 200, r.position.y + 27, "ENTRAR NO MERCADO", 30, Color("fff1cf"), Color(0.04, 0.02, 0.1, 0.9), 2.5, HORIZONTAL_ALIGNMENT_CENTER, 320)
	var c := CONTINUE_RECT
	var hvc := hover_gate == "continue"
	_text("body", 0, c.position.y + 14, "Continuar sem entrar", 24, Color("f3e8ff") if hvc else Color(0.78, 0.7, 0.9, 0.85), HORIZONTAL_ALIGNMENT_CENTER, W)
	if hvc:
		_wobble_line(Vector2(286, c.position.y + 46), Vector2(434, c.position.y + 46), 1.5, 3.0, Color("e6c276"), 2.5, 8)
	_text("body", 0, 1016, "3 ofertas por visita  ·  re-sorteio custa %d moedas" % Catalog.REROLL_COST, 19, Color(0.78, 0.7, 0.9, 0.75), HORIZONTAL_ALIGNMENT_CENTER, W)
