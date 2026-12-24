class_name ShopFeiraFx
extends Control
## Presentation layer for the Feira do Nilo shop (ShopUi style 2, creator's pick 2026-12-19). Lives as a child
## overlay ABOVE ShopUi and adds what the base shop drawing does not have, without touching shop_ui.gd:
##   - entrance / exit: ink + carmine halftone curtain (assets/shaders/ui/halftone_dissolve.gdshader), the gate
##     printing in, the fair unfolding on ENTER, and the exit curtain that closes before the shop does (clicks on
##     SAIR / "Continuar sem entrar" are intercepted so the exit animation plays before `closed` is emitted);
##   - selection ("escolha"): halftone focus veil around the chosen card (assets/shaders/ui/feira_focus.gdshader:
##     dot screen growing with distance from the card, category pigment near it fading to ink), a hand-drawn
##     double ink frame that sweeps around the card with corner seals, and a soft selection tick;
##   - reveal: each offer lands with a category-colour halftone burst and a D4-A4-D5 note ladder;
##   - purchase: ink stamp burst at "COMPRADO", coins fly in arcs from the price seal to the tally, a small
##     receipt slip pops over the header number and rolls the balance down while the coins land, with rising ticks;
##   - insufficient balance: carmine seal pulse + expanding ink rings around the price (or reroll cost), a red
##     receipt slip with a shaken tally and red ring, deny knock;
##   - every sound goes through SoundMix channels "shop_*" (Settings > Advanced sound options > Shop) and the
##     "SFX" bus, so Master / Effects / Mute and the per-sound sliders all apply.
## Attach (after ShopUi is in the tree):
##   var fx := ShopFeiraFx.new()
##   fx.shop = shop
##   shop.add_child(fx)          # fx.position is (0, 0) and fx.size becomes 720 x 1280 on _ready

const Catalog = preload("res://scripts/ui/shop_catalog.gd")
const SoundMix = preload("res://scripts/sound_mix.gd")
const VEIL_SHADER = preload("res://assets/shaders/ui/halftone_dissolve.gdshader")
const FOCUS_SHADER = preload("res://assets/shaders/ui/feira_focus.gdshader")

const W := 720.0
const H := 1280.0
const CARD_W := 204.0
const CARD_H := 610.0
const CLOSE_RECT := Rect2(258, 1048, 204, 58)
const CONTINUE_RECT := Rect2(240, 906, 240, 56)
const ENTER_RECT := Rect2(196, 790, 328, 92)
const REROLL_RECT := Rect2(136, 936, 448, 88)

# Feira do Nilo layout anchors (mirror ShopUi style 2 at 2026-12-19 17:13; keep in sync if that layout moves).
const TALLY_COIN := Vector2(262.0, 252.0)          # _draw_header2 coin icon
const TALLY_NUM_SIZE := 25
const TALLY_SLIP := Rect2(276.0, 229.0, 66.0, 43.0)  # receipt slip that carries the rolling / refused balance
const REROLL_COIN := Vector2(462.0, 971.0)         # reroll button cost coin (REROLL_RECT + 326, 35)
const SEAL_DY := 226.0                             # price seal centre below card centre
const STAMP_DY := 56.0                             # "COMPRADO" seal centre below card centre

const INK := Color("2b1710")
const CARMINE := Color("b64332")
const GOLD := Color("f5d99a")
const CREAM := Color("fbf1d4")

# Animation timings (seconds).
const INTRO_S := 0.72             # gate printing in through the halftone curtain
const ENTER_S := 0.46             # gate -> fair curtain receding
const EXIT_COVER_S := 0.28        # exit: ink dots close over the shop
const EXIT_UNCOVER_S := 0.42      # exit: dots recede onto the board; shop closes at the covered peak
const SEL_IN_RATE := 6.0
const SEL_OUT_RATE := 9.0
const SEL_SWEEP_S := 0.26
const LAND_S := 0.52
const DENY_S := 0.62

# Sounds (assets/audio/shop, tools/audio/shop_feira_sfx.py). Channel = "shop_" + key in scripts/sound_mix.gd.
const SOUND_DIR := "res://assets/audio/shop/"
const SOUND_FILES := {
	"open": "shop_open", "enter": "shop_enter", "card": "shop_card", "select": "shop_select",
	"buy": "shop_buy", "tick": "shop_tick", "reroll": "shop_reroll", "deny": "shop_deny", "exit": "shop_exit",
}
const VOICES := {"tick": 5, "card": 3, "select": 2, "open": 1, "enter": 1, "buy": 2, "reroll": 1, "deny": 2, "exit": 1}
const LEVEL_DB := {
	"open": -6.0, "enter": -5.0, "card": -8.0, "select": -8.0, "buy": -3.0,
	"tick": -7.5, "reroll": -4.5, "deny": -5.0, "exit": -5.0,
}
const CARD_PITCHES := [1.0, 1.5, 2.0]   # D4, A4, D5 on the three slots

var shop                 # ShopUi instance (style 2)

# --- sound bookkeeping (also read by tests and by the review-video audio mixdown) ---
var plays := {}
var cue_log: Array = []   # [{t, key, pitch}] in FX movie-clock seconds
var _players := {}
var _voice_i := {}

# --- fx clock / state ---
var _started := false
var _t := 0.0
var _clock := 0.0
var _state_prev := "gate"
var _known_coins := 0
var _shown_coins := 0.0
var _prev_deny_n := 0
var _pad := 0.0                 # spare screen above and below the 1280 layout (ShopUi.pad)
var _prev_sold := [false, false, false]
var _reveal_epoch_seen := 0.0
var _prev_reroll_seq := 0

# --- layers ---
var _bg: Control                # ambient background life (top sky strip + bottom Nile strip), above ShopUi's bg
var _focus: ColorRect           # halftone focus veil (shader) above ShopUi, below the ink overlay
var _focus_mat: ShaderMaterial
var _ink: Control               # all FX vector drawing (frames, bursts, slip, coins) above the focus veil
var _veil: ColorRect
var _veil_mat: ShaderMaterial
var _veil_mode := ""
var _veil_t := 0.0
var _exiting := false
var _exit_done := false

# --- selection ---
var _sel_anim := [0.0, 0.0, 0.0]
var _sel_t := [0.0, 0.0, 0.0]
var _sel_fired := [false, false, false]   # sweep-complete corner shimmer fired per card
var _sel_target := -1

# --- reveal landings ---
var _landed := [false, false, false]
var _land_t := [-1.0, -1.0, -1.0]

# --- coins / tally roll ---
var _coins_fly: Array = []
var _roll_active := false
var _roll_from := 0.0
var _roll_to := 0
var _roll_t := 0.0
var _roll_dur := 0.5
var _roll_hold := 0.0      # gold settle beat on the receipt slip after the roll lands
var _tally_pulse := 0.0
var _slip_bump := 0.0      # receipt slip pop on every coin landing tick
var _reroll_t0 := -99.0    # start of the reroll papyrus-scroll swap

# --- bursts / rings / deny / stamp ---
var _dots: Array = []
var _rings: Array = []
var _pending_stamps: Array = []
var _sheens: Array = []    # sold-card light sweeps after a purchase
var _deny = null   # {t0, dur, kind, i}

# --- assets ---
var _coin_tex: Texture2D
var _glow_tex: Texture2D
var _font_serif: Font
var _font_num: Font
var _slip_box: StyleBoxFlat
var _slip_deny_box: StyleBoxFlat
var _slip_gold_box: StyleBoxFlat
var _roll_slip_box: StyleBoxFlat
var _roll_bar_box: StyleBoxFlat
var _slip_shadow: StyleBoxFlat
var _assets_ready := false


## Layer child: draws one FX pass inside its own _draw (Godot only allows draw calls from the node that is drawing).
class InkLayer extends Control:
	var fx
	var layer := "ink"   # "bg" = ambient background life, "ink" = foreground FX

	func _draw() -> void:
		if fx == null:
			return
		if layer == "bg":
			fx._draw_bg()
		else:
			fx._draw_ink()


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	position = Vector2.ZERO
	size = Vector2(W, H)
	_ensure_assets()
	# 0. ambient background life (birds, sun halo, pennants, river, boat, reeds, fish)
	_bg = InkLayer.new()
	_bg.name = "FeiraBg"
	_bg.fx = self
	_bg.layer = "bg"
	_bg.position = Vector2.ZERO
	_bg.size = Vector2(W, H)
	_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_bg)
	# 1. selection focus veil (halftone dots, shader)
	_focus = ColorRect.new()
	_focus.name = "FeiraFocus"
	_focus.position = Vector2.ZERO
	_focus.size = Vector2(W, H)
	_focus.color = Color(1, 1, 1, 1)
	_focus.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_focus_mat = ShaderMaterial.new()
	_focus_mat.shader = FOCUS_SHADER
	_focus_mat.set_shader_parameter("ink", INK)
	_focus_mat.set_shader_parameter("cell", 10.0)
	_focus_mat.set_shader_parameter("falloff", 200.0)
	_focus_mat.set_shader_parameter("amount", 0.0)
	_focus_mat.set_shader_parameter("hole", Vector4(0, 0, 100, 100))
	_focus.material = _focus_mat
	_focus.visible = false
	add_child(_focus)
	# 2. ink overlay (frames, bursts, receipt slip, coins)
	_ink = InkLayer.new()
	_ink.name = "FeiraInk"
	_ink.fx = self
	_ink.position = Vector2.ZERO
	_ink.size = Vector2(W, H)
	_ink.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_ink)
	# 3. entrance / exit halftone curtain
	_veil = ColorRect.new()
	_veil.name = "FeiraVeil"
	_veil.position = Vector2.ZERO
	_veil.size = Vector2(W, H)
	_veil.color = Color(1, 1, 1, 1)
	_veil.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_veil_mat = ShaderMaterial.new()
	_veil_mat.shader = VEIL_SHADER
	_veil_mat.set_shader_parameter("ink", INK)
	_veil_mat.set_shader_parameter("fringe", CARMINE)
	_veil_mat.set_shader_parameter("cell", 11.0)
	_veil_mat.set_shader_parameter("progress", 1.0)
	_veil_mat.set_shader_parameter("dir", 1.0)
	_veil.material = _veil_mat
	_veil.visible = false
	add_child(_veil)


func _ensure_assets() -> void:
	if _assets_ready:
		return
	_assets_ready = true
	_coin_tex = load("res://assets/art/ui/coin_icon.png")
	_font_serif = load("res://assets/fonts/YoungSerif-Regular.ttf")
	_font_num = load("res://assets/fonts/BigShoulders-Bold.ttf")
	_glow_tex = _make_glow(64)
	_slip_box = _make_slip(CREAM, Color("3a2414"))
	_slip_deny_box = _make_slip(Color("f8dccb"), CARMINE)
	_slip_gold_box = _make_slip(CREAM, Color("b9832a"))
	_roll_slip_box = _make_slip(CREAM, Color("3a2414"), 10)
	_roll_bar_box = _make_slip(Color("e3bd82"), Color("3a2414"), 7)
	_slip_shadow = StyleBoxFlat.new()
	_slip_shadow.bg_color = Color(0.15, 0.08, 0.04, 0.26)
	_slip_shadow.set_corner_radius_all(6)


func _make_slip(bg: Color, border: Color, radius := 7) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(2)
	sb.border_color = border
	sb.anti_aliasing = true
	return sb


func _make_glow(n: int) -> Texture2D:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := (n - 1) * 0.5
	for y in n:
		for x in n:
			var d := Vector2(x - c, y - c).length() / c
			img.set_pixel(x, y, Color(1, 1, 1, clampf(pow(maxf(0.0, 1.0 - d), 2.0), 0.0, 1.0)))
	return ImageTexture.create_from_image(img)


# =====================================================================================================
# Input: intercept exit clicks so the curtain can close before ShopUi actually closes
# =====================================================================================================

func _input(event: InputEvent) -> void:
	if not _started or shop == null or not is_instance_valid(shop):
		return
	if bool(shop.locked):
		return
	if _exiting:
		# The shop is frozen while the exit curtain plays.
		if event is InputEventMouseButton or event is InputEventMouseMotion:
			get_viewport().set_input_as_handled()
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		if _is_exit_click(shop.make_input_local(event).position):
			get_viewport().set_input_as_handled()
			request_exit()


func _is_exit_click(pos: Vector2) -> bool:
	var st := String(shop.state)
	if st == "shop":
		return CLOSE_RECT.has_point(pos)
	if st == "gate":
		return CONTINUE_RECT.has_point(pos) and not ENTER_RECT.has_point(pos)
	return false


## Starts the exit curtain (cover -> close shop -> uncover onto the board). Also callable from tests.
func request_exit() -> void:
	if not _started or shop == null or not is_instance_valid(shop) or _exiting or _exit_done:
		return
	var st := String(shop.state)
	if st != "shop" and st != "gate":
		return
	_exiting = true
	_play("exit")
	_sel_target = -1
	for i in 3:
		_sel_anim[i] = 0.0
	_veil_mode = "exit_cover"
	_veil_t = 0.0
	_veil.visible = true
	_set_veil(0.0, 1.0)


# =====================================================================================================
# Sound
# =====================================================================================================

## Plays a shop cue through its SoundMix channel ("shop_<key>") on the SFX bus. Volume = base LEVEL_DB + the
## channel's Settings gain (Master / Effects / Mute on the buses still apply on top).
func _play(key: String, pitch := 1.0) -> void:
	if not SOUND_FILES.has(key):
		return
	if not _players.has(key):
		var arr := []
		for v in int(VOICES.get(key, 2)):
			var p := AudioStreamPlayer.new()
			p.stream = load(SOUND_DIR + String(SOUND_FILES[key]) + ".wav")
			if AudioServer.get_bus_index("SFX") >= 0:
				p.bus = "SFX"
			add_child(p)
			arr.append(p)
		_players[key] = arr
	var voices: Array = _players[key]
	var vi := int(_voice_i.get(key, 0)) % voices.size()
	_voice_i[key] = vi + 1
	var player: AudioStreamPlayer = voices[vi]
	player.stream_paused = false
	player.pitch_scale = pitch
	player.volume_db = float(LEVEL_DB.get(key, 0.0)) + SoundMix.db("shop_" + key)
	player.play()
	plays[key] = int(plays.get(key, 0)) + 1
	cue_log.append({"t": _clock, "key": key, "pitch": pitch})


## Sound player for a cue (first voice) — tests inspect volume_db / playing.
func player_for(key: String) -> AudioStreamPlayer:
	if not _players.has(key):
		return null
	for p in _players[key]:
		if (p as AudioStreamPlayer).playing:
			return p
	var arr: Array = _players[key]
	return arr[0] if not arr.is_empty() else null


# =====================================================================================================
# Clock / state machine
# =====================================================================================================

func _process(delta: float) -> void:
	if shop == null or not is_instance_valid(shop) or not shop.is_inside_tree():
		return
	if not _started:
		_start()
	_t += delta
	_clock += delta
	var st := String(shop.state)
	if st != _state_prev:
		if _state_prev == "gate" and st == "shop":
			_on_enter_shop()
		elif st == "closed" and _veil_mode == "" and not _exit_done:
			# Closed without our interception (host called _close_shop directly): open from a solid ink cover.
			_play("exit")
			_veil_mode = "exit_drop"
			_veil_t = 0.0
			_veil.visible = true
			_set_veil(1.0, 1.0)
		_state_prev = st
	var shop_live := st == "shop" or st == "gate"
	if shop_live and not _exiting and _veil_mode != "exit_cover" and _veil_mode != "exit_uncover":
		_update_shop(delta)
	_update_veil(delta)
	_update_fx(delta)
	_known_coins = int(shop.coins)
	_update_focus()
	_bg.queue_redraw()
	_ink.queue_redraw()


func _start() -> void:
	_ensure_assets()
	_started = true
	_clock = 0.0
	_t = 0.0
	_state_prev = String(shop.state)
	_known_coins = int(shop.coins)
	_shown_coins = float(shop.coins)
	_prev_deny_n = int(shop.deny_n)
	_pad = float(shop.pad)
	for r: ColorRect in [_focus, _veil]:
		r.position.y = -_pad
		r.size.y = H + _pad * 2.0
	_reveal_epoch_seen = float(shop.reveal_epoch)
	_prev_reroll_seq = int(shop.reroll_seq)
	for i in 3:
		_prev_sold[i] = i < shop.offers.size() and bool(shop.offers[i].sold)
		_sel_anim[i] = 0.0
		_sel_t[i] = 0.0
		_sel_fired[i] = false
		_landed[i] = false
		_land_t[i] = -1.0
	_sel_target = -1
	_reroll_t0 = -99.0
	_slip_bump = 0.0
	_roll_hold = 0.0
	_sheens.clear()
	# The gate arrives through the halftone curtain: full ink print first, then it recedes dot by dot.
	_veil_mode = "intro"
	_veil_t = 0.0
	_veil.visible = true
	_set_veil(1.0, 1.0)
	_play("open")


func _on_enter_shop() -> void:
	# The fair replaces the gate behind a solid ink/carmine print that recedes from the far corner.
	_veil_mode = "enter"
	_veil_t = 0.0
	_veil.visible = true
	_set_veil(1.0, -1.0)
	_play("enter")
	_sel_target = -1
	_reveal_epoch_seen = float(shop.reveal_epoch)
	for i in 3:
		_landed[i] = false
		_land_t[i] = -1.0
		_sel_anim[i] = 0.0
		_sel_t[i] = 0.0
		_sel_fired[i] = false
		_prev_sold[i] = i < shop.offers.size() and bool(shop.offers[i].sold)


func _on_bought(i: int) -> void:
	var paid := maxi(0, _known_coins - int(shop.coins))
	_play("buy")
	var base_c: Vector2 = shop.card_center(i)
	var from := Vector2(base_c.x + (float(i) - 1.0) * 3.0, base_c.y + SEAL_DY - 15.0)
	var ci: Dictionary = Catalog.color_of(shop.offers[i].card)
	_pending_stamps.append({
		"t0": _clock + 0.05, "pos": Vector2(base_c.x, base_c.y + STAMP_DY),
		"color": ci.base, "light": ci.light, "fired": false,
	})
	var n := clampi(3 + int(paid / 45.0), 3, 6)
	_spawn_coins(from, n, 0.10, 0.46, 0.0)
	_start_roll()
	# paid pop at the price seal: a category ring + gold sparks as the coins leave
	_rings.append({
		"pos": from, "t0": _clock, "dur": 0.42, "r0": 14.0, "r1": 50.0, "col": Color(ci.base, 0.9),
		"width": 3.8, "bends": 3, "seed": 3.0, "card": -1, "coin": false,
	})
	_spawn_burst(from, Color("ffe4a0"), ci.light, 8, 58.0, 0.4, 3.0, 1500 + i * 17)
	# light sweep over the sold card once the stamp lands + paper chips in the stamp burst
	_sheens.append({"t0": _clock + 0.10, "dur": 0.42, "i": i, "color": Color(1.0, 0.95, 0.82).lerp(ci.light, 0.45)})
	_roll_hold = 0.0


## The cost coin of the paid draw, which stands aside while the free one is on the counter.
func _reroll_coin() -> Vector2:
	return REROLL_COIN + (shop.reroll_rect() as Rect2).position - REROLL_RECT.position


func _on_reroll() -> void:
	_play("reroll")
	if _known_coins > int(shop.coins):   # the free draw by ad pays nothing
		_spawn_coins(_reroll_coin(), 2, 0.12, 0.40, 0.0)
		_start_roll()
	_reroll_t0 = _clock        # papyrus scrolls roll up over all three slots, hiding the instant swap
	_roll_hold = 0.0


func _on_deny(is_reroll: bool) -> void:
	_play("deny")
	var ci := -1
	if not is_reroll:
		var best := 0.0
		for i in mini(3, shop.offers.size()):
			var sh := float(shop.offers[i].shake)
			if sh > best:
				best = sh
				ci = i
		if ci < 0:
			ci = 1
	_deny = {"t0": _clock, "dur": DENY_S, "kind": "reroll" if is_reroll else "card", "i": ci}
	# carmine/ink specks thrown from the refused seal (fixed start position is fine; the ring below follows the card)
	var pos := _reroll_coin()
	var col_a := CARMINE
	if not is_reroll and ci >= 0:
		pos = _card_pos(ci) + Vector2(0.0, SEAL_DY)
		var ci_col: Dictionary = Catalog.color_of(shop.offers[ci].card)
		col_a = CARMINE.lerp(ci_col.base, 0.25)
	_spawn_burst(pos, col_a, Color("ffd9a0"), 16, 88.0, 0.5, 4.2, 1300 + ci)
	for d in 2:
		_rings.append({
			"pos": pos, "t0": _clock + float(d) * 0.09, "dur": 0.5, "r0": 40.0, "r1": 68.0 + 10.0 * d,
			"col": Color(CARMINE, 0.9), "width": 5.0 - 1.2 * d, "bends": 3, "seed": 2.0 + d,
			"card": -1 if is_reroll else ci, "coin": is_reroll,
		})


func _update_shop(delta: float) -> void:
	# --- selection target ---
	var target := int(shop.hover_card)
	if target < 0 or target >= mini(3, shop.offers.size()):
		target = -1
	elif bool(shop.offers[target].sold) or float(shop.offers[target].reveal) < 0.86:
		target = -1
	if target != _sel_target:
		if target >= 0:
			_sel_t[target] = 0.0
			_sel_fired[target] = false
			_play("select")
		_sel_target = target
	for i in 3:
		var on := 1.0 if i == target else 0.0
		_sel_anim[i] = move_toward(float(_sel_anim[i]), on, delta * (SEL_IN_RATE if on > 0.0 else SEL_OUT_RATE))
		if i == target:
			_sel_t[i] = float(_sel_t[i]) + delta
			# the sweep closes: corner seals pop and a ring of category dots bursts out around the frame
			if not bool(_sel_fired[i]) and float(_sel_t[i]) >= SEL_SWEEP_S:
				_sel_fired[i] = true
				_spawn_perimeter_burst(i)

	# --- card reveal landings ---
	var epoch_changed := not is_equal_approx(float(shop.reveal_epoch), _reveal_epoch_seen)
	if epoch_changed:
		_reveal_epoch_seen = float(shop.reveal_epoch)
		for i in 3:
			_landed[i] = false
			_land_t[i] = -1.0
	for i in mini(3, shop.offers.size()):
		var o: Dictionary = shop.offers[i]
		if not bool(_landed[i]) and float(o.reveal) >= 0.975 and not bool(o.sold):
			_landed[i] = true
			if epoch_changed:
				# Rerolled offers can be swapped in already settled (ShopUi has no reroll reveal); the reroll cue covers it.
				continue
			_land_t[i] = 0.0
			_play("card", float(CARD_PITCHES[i]))
		if float(_land_t[i]) >= 0.0:
			_land_t[i] = float(_land_t[i]) + delta

	# --- purchases (sold flips false -> true) ---
	for i in mini(3, shop.offers.size()):
		var sold_now := bool(shop.offers[i].sold)
		if sold_now and not bool(_prev_sold[i]):
			_on_bought(i)
		_prev_sold[i] = sold_now

	# --- reroll success ---
	if int(shop.reroll_seq) != _prev_reroll_seq:
		_prev_reroll_seq = int(shop.reroll_seq)
		_on_reroll()

	# --- refusal: ShopUi counts them ---
	if int(shop.deny_n) != _prev_deny_n:
		_prev_deny_n = int(shop.deny_n)
		_on_deny(String(shop.deny_kind) == "reroll")


# =====================================================================================================
# Curtain
# =====================================================================================================

func _set_veil(progress: float, dir: float) -> void:
	_veil_mat.set_shader_parameter("progress", clampf(progress, 0.0, 1.0))
	_veil_mat.set_shader_parameter("dir", dir)


func _update_veil(delta: float) -> void:
	if _veil_mode == "":
		return
	_veil_t += delta
	match _veil_mode:
		"intro":
			var k := clampf(_veil_t / INTRO_S, 0.0, 1.0)
			_set_veil(1.0 - _ease_out_cubic(k), 1.0)
			if k >= 1.0:
				_end_veil()
		"enter":
			var k := clampf(_veil_t / ENTER_S, 0.0, 1.0)
			_set_veil(1.0 - _ease_out_cubic(k), -1.0)
			if k >= 1.0:
				_end_veil()
		"exit_cover":
			var k := clampf(_veil_t / EXIT_COVER_S, 0.0, 1.0)
			_set_veil(_ease_in_out(k), 1.0)
			if k >= 1.0:
				_veil_t = 0.0
				if shop.state != "closed":
					shop._close_shop()
				_veil_mode = "exit_uncover"
				_set_veil(1.0, -1.0)
		"exit_uncover":
			var k := clampf(_veil_t / EXIT_UNCOVER_S, 0.0, 1.0)
			_set_veil(1.0 - _ease_out_cubic(k), -1.0)
			if k >= 1.0:
				_end_veil()
				_exiting = false
				_exit_done = true
		"exit_drop":
			var k := clampf(_veil_t / EXIT_UNCOVER_S, 0.0, 1.0)
			_set_veil(1.0 - _ease_out_cubic(k), 1.0)
			if k >= 1.0:
				_end_veil()
				_exit_done = true


func _end_veil() -> void:
	_veil_mode = ""
	_veil_t = 0.0
	_veil.visible = false


# =====================================================================================================
# Transient updates (coins, roll, bursts, rings, stamps, deny)
# =====================================================================================================

func _start_roll() -> void:
	_roll_from = float(roundi(_shown_coins))
	_roll_to = int(shop.coins)
	_roll_t = 0.0
	var last := 0.42
	for c in _coins_fly:
		var land := maxf(0.0, float(c["t0"]) - _clock) + float(c["dur"])
		last = maxf(last, land)
	_roll_dur = last + 0.05
	_roll_active = int(_roll_to) != roundi(_roll_from)


func _spawn_coins(from: Vector2, n: int, delay0: float, dur_base: float, pitch0: float) -> void:
	var to := TALLY_COIN
	for j in n:
		var delay := delay0 + float(j) * 0.06
		var dur := dur_base
		var spread := (float(j) - float(n - 1) * 0.5) * 11.0
		var ctrl := Vector2(lerpf(from.x, to.x, 0.55) + spread, minf(from.y, to.y) - 70.0 - float(j) * 10.0)
		_coins_fly.append({
			"from": from, "ctrl": ctrl, "to": to, "t0": _clock + delay, "dur": dur,
			"pitch": 1.0 + 0.075 * float(j) + pitch0, "landed": false,
			"spin": 11.0 + float(j % 3) * 2.5, "size": 26.0 + float(j % 2) * 2.0,
		})


func _spawn_burst(pos: Vector2, col_a: Color, col_b: Color, count: int, dist: float, dur: float, size0: float, seed_v: int, chips := 0) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v
	for k in count:
		var ang := TAU * (float(k) + rng.randf_range(-0.25, 0.25)) / float(count)
		var dir := Vector2(cos(ang), sin(ang))
		var pick := rng.randf()
		var shape := "dot"
		var col := col_a if k % 3 != 0 else col_b
		if k < chips:
			shape = "chip"
			col = CREAM.lerp(col_b, 0.35) if k % 2 == 0 else col_b.lerp(CREAM, 0.25)
			pick = 0.0
		elif pick > 0.85:
			shape = "diamond"
		elif pick > 0.68:
			shape = "ink"
			col = INK
		_dots.append({
			"pos": pos + dir * rng.randf_range(5.0, 14.0), "vel": dir * dist * rng.randf_range(0.45, 1.0),
			"t0": _clock, "dur": dur * rng.randf_range(0.8, 1.15), "size": size0 * rng.randf_range(0.6, 1.2),
			"col": col, "shape": shape, "rot": rng.randf() * TAU, "spin": rng.randf_range(-3.0, 3.0),
			"w": size0 * rng.randf_range(1.9, 2.9), "h": size0 * rng.randf_range(1.0, 1.6),
		})


## Ring of halftone dots thrown outward from the selected card's frame once the ink sweep closes.
func _spawn_perimeter_burst(i: int) -> void:
	var o: Dictionary = shop.offers[i]
	var ci: Dictionary = Catalog.color_of(o.card)
	var cat: Color = ci.base
	var light: Color = ci.light
	var center := _card_pos(i)
	var hw := CARD_W * 0.5 - 4.0
	var hh := CARD_H * 0.5 - 4.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 700 + i * 31 + int(_clock * 10.0) % 97
	var count := 16
	for f in count:
		var ang := TAU * (float(f) + rng.randf_range(-0.2, 0.2)) / float(count)
		var dir := Vector2(cos(ang), sin(ang))
		var edge := minf(hw / maxf(absf(dir.x), 0.001), hh / maxf(absf(dir.y), 0.001))
		var base := center + dir * edge
		var col := cat if f % 3 != 0 else light
		if f % 5 == 0:
			col = GOLD
		elif f % 4 == 0:
			col = INK
		_dots.append({
			"pos": base, "vel": dir * rng.randf_range(22.0, 44.0), "t0": _clock, "dur": rng.randf_range(0.3, 0.42),
			"size": rng.randf_range(2.2, 3.8), "col": col, "shape": "diamond" if f % 4 == 2 else "dot",
			"rot": ang + rng.randf() * 0.8, "spin": rng.randf_range(-4.0, 4.0), "w": 0.0, "h": 0.0,
		})


func _update_fx(delta: float) -> void:
	# tally roll
	if _roll_active:
		_roll_t += delta
		var k := clampf(_roll_t / _roll_dur, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 2.0)
		_shown_coins = lerpf(_roll_from, float(_roll_to), e)
		if k >= 1.0:
			_roll_active = false
			_shown_coins = float(_roll_to)
			_tally_pulse = 1.0
			_roll_hold = 0.16
	elif _deny == null:
		var pending := false
		for c in _coins_fly:
			if not bool(c["landed"]):
				pending = true
				break
		if not pending:
			_shown_coins = float(shop.coins)
	_tally_pulse = maxf(0.0, _tally_pulse - delta * 3.6)
	_slip_bump = maxf(0.0, _slip_bump - delta * 6.5)
	_roll_hold = maxf(0.0, _roll_hold - delta)

	# flying coins
	var ci := _coins_fly.size() - 1
	while ci >= 0:
		var c: Dictionary = _coins_fly[ci]
		var el := _clock - float(c["t0"])
		if not bool(c["landed"]) and el >= float(c["dur"]):
			c["landed"] = true
			_play("tick", float(c["pitch"]))
			_tally_pulse = 1.0
			_slip_bump = 1.0
			_spawn_burst(TALLY_COIN, Color("ffd98a"), Color("fff0c0"), 5, 30.0, 0.32, 2.6, 500 + int(_clock * 100.0) % 97)
		if el - float(c["dur"]) > 0.06:
			_coins_fly.remove_at(ci)
		ci -= 1

	# stamp bursts
	var si := _pending_stamps.size() - 1
	while si >= 0:
		var ps: Dictionary = _pending_stamps[si]
		if _clock >= float(ps["t0"]):
			_spawn_burst(ps["pos"], ps["color"], ps["light"], 22, 104.0, 0.56, 4.6, 900 + si, 8)
			_rings.append({
				"pos": ps["pos"], "t0": _clock, "dur": 0.5, "r0": 24.0, "r1": 86.0,
				"col": Color(ps["color"], 0.95), "width": 5.5, "bends": 3, "seed": 5.0, "card": -1, "coin": false,
			})
			_pending_stamps.remove_at(si)
		si -= 1

	# sold-card light sweeps
	var shi := _sheens.size() - 1
	while shi >= 0:
		if _clock - float(_sheens[shi]["t0"]) > float(_sheens[shi]["dur"]) + 0.05:
			_sheens.remove_at(shi)
		shi -= 1

	# deny expiry
	if _deny != null and _clock - float(_deny["t0"]) > float(_deny["dur"]):
		_deny = null

	# transient cleanup
	var di := _dots.size() - 1
	while di >= 0:
		if _clock - float(_dots[di]["t0"]) > float(_dots[di]["dur"]) + 0.03:
			_dots.remove_at(di)
		di -= 1
	var ri := _rings.size() - 1
	while ri >= 0:
		if _clock - float(_rings[ri]["t0"]) > float(_rings[ri]["dur"]) + 0.03:
			_rings.remove_at(ri)
		ri -= 1


# =====================================================================================================
# Geometry / easing helpers
# =====================================================================================================

func _card_pos(i: int) -> Vector2:
	var o: Dictionary = shop.offers[i]
	var base: Vector2 = shop.card_center(i)
	var e := clampf(float(o.reveal), 0.0, 1.0)
	var cx: float = base.x + (float(i) - 1.0) * 3.0 + sin(float(shop.t) * 58.0) * 8.0 * float(o.shake)
	cx += 26.0 * (1.0 - e) * (1.0 if i % 2 == 0 else -1.0)
	var cy: float = base.y - 15.0 * float(o.lift) + 360.0 * (1.0 - e)
	return Vector2(cx, cy)


func _ease_out_cubic(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return 1.0 - pow(1.0 - k, 3.0)


func _ease_in_out(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	return k * k * (3.0 - 2.0 * k)


func _ease_out_back(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	var c1 := 1.70158
	var c3 := c1 + 1.0
	return 1.0 + c3 * pow(k - 1.0, 3.0) + c1 * pow(k - 1.0, 2.0)


func _bez(p0: Vector2, p1: Vector2, p2: Vector2, k: float) -> Vector2:
	var u := 1.0 - k
	return p0 * (u * u) + p1 * (2.0 * u * k) + p2 * (k * k)


func _diamond(p: Vector2, r: float, col: Color, rot := 0.0) -> void:
	var pts := PackedVector2Array()
	for i in 4:
		var a := rot + float(i) * PI * 0.5
		pts.append(p + Vector2(cos(a), sin(a)) * r)
	_ink.draw_colored_polygon(pts, col)


# =====================================================================================================
# Drawing
# =====================================================================================================

## Selection focus veil uniforms: the largest active selection owns the halftone veil around its card.
func _update_focus() -> void:
	var best := -1
	var best_a := 0.0
	for i in mini(3, shop.offers.size()):
		if float(_sel_anim[i]) > best_a:
			best_a = float(_sel_anim[i])
			best = i
	var n := mini(3, shop.offers.size())
	var show := best >= 0 and best < n and best_a > 0.005 and not _exiting and _veil_mode == "" and int(shop.style) == 2
	_focus.visible = show
	if not show:
		return
	var p := _card_pos(best)
	_focus_mat.set_shader_parameter("hole", Vector4(p.x - CARD_W * 0.5 - 3.0, p.y - CARD_H * 0.5 - 3.0 + _pad, CARD_W + 6.0, CARD_H + 6.0))
	# The veil breathes very slightly while the card is selected; the dots twinkle with the FX clock.
	_focus_mat.set_shader_parameter("amount", clampf(best_a, 0.0, 1.0) * (0.93 + 0.07 * sin(_clock * 1.9)))
	_focus_mat.set_shader_parameter("phase", _clock)
	_focus_mat.set_shader_parameter("tint", Catalog.color_of(shop.offers[best].card).base)


## All vector FX ink, drawn on the `_ink` child above the focus veil and below the curtain.
func _draw_ink() -> void:
	if not _started or shop == null or not is_instance_valid(shop):
		return
	if int(shop.style) != 2:
		return
	# 1. selection ink frame (above the focus veil; under the bursts)
	for i in mini(3, shop.offers.size()):
		var a := float(_sel_anim[i])
		if a > 0.01:
			_draw_selection(i, a)
	# 2. reveal landing bursts
	for i in mini(3, shop.offers.size()):
		var lt := float(_land_t[i])
		if lt >= 0.0 and lt < LAND_S:
			_draw_landing_burst(i, lt)
	# 2b. reroll: papyrus scrolls rolling up over the swapped slots
	_draw_reroll_scrolls()
	# 2c. sold-card light sweeps
	_draw_sheens()
	# 3. stamp bursts / rings / dots
	_draw_transients()
	# 4. deny seal pulse + refused receipt slip (above bursts so the refusal reads clearly)
	_draw_deny()
	# 5. rolling receipt slip over the header balance
	_draw_tally()
	# 6. flying coins + tally pulse
	_draw_coins()


func _draw_selection(i: int, a: float) -> void:
	if i >= shop.offers.size():
		return
	var o: Dictionary = shop.offers[i]
	var ci: Dictionary = Catalog.color_of(o.card)
	var cat: Color = ci.base
	var light: Color = ci.light
	var pos := _card_pos(i)
	# hand-inked chamfered frame sweeping INSIDE the card border (so it never collides with the header
	# tally when the middle card lifts, nor with the neighbour cards), double line + corner seals
	var frame_c := pos
	var hw := CARD_W * 0.5 - 4.5
	var hh := CARD_H * 0.5 - 4.5
	var sweep := _ease_out_cubic(clampf(float(_sel_t[i]) / SEL_SWEEP_S, 0.0, 1.0))
	var phase := float(shop.t) * 0.9 + float(i) * 1.3
	_draw_frame(frame_c, hw, hh, 12.0, phase, sweep, Color(cat, 0.94 * a), 5.0)
	var sweep2 := clampf((sweep - 0.18) / 0.82, 0.0, 1.0)
	_draw_frame(frame_c, hw - 4.0, hh - 4.0, 10.0, phase + 1.7, sweep2, Color(INK, 0.62 * a), 1.8)
	# corner seals pop as the stroke reaches each corner (path order: TR, BR, BL, TL)
	var seals := [
		[Vector2(hw - 6.5, -hh + 6.5), 0.20],
		[Vector2(hw - 6.5, hh - 6.5), 0.50],
		[Vector2(-hw + 6.5, hh - 6.5), 0.70],
		[Vector2(-hw + 6.5, -hh + 6.5), 0.97],
	]
	for sd in seals:
		var pop := _ease_out_back(clampf((sweep - float(sd[1])) / 0.14, 0.0, 1.0))
		if pop > 0.02:
			var p: Vector2 = frame_c + (sd[0] as Vector2)
			var r := 5.6 * pop
			_diamond(p, r * 1.45, Color(INK, 0.9 * a), 0.0)
			_diamond(p, r, Color(light, a), 0.0)
			_ink.draw_circle(p, r * 0.32, Color(INK, 0.85 * a))


func _frame_points(center: Vector2, hw: float, hh: float, chamfer: float, phase: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var sides := [
		[Vector2(-hw + chamfer, -hh), Vector2(hw - chamfer, -hh), Vector2(0.0, -1.0), 12],
		[Vector2(hw, -hh + chamfer), Vector2(hw, hh - chamfer), Vector2(1.0, 0.0), 18],
		[Vector2(hw - chamfer, hh), Vector2(-hw + chamfer, hh), Vector2(0.0, 1.0), 12],
		[Vector2(-hw, hh - chamfer), Vector2(-hw, -hh + chamfer), Vector2(-1.0, 0.0), 18],
	]
	var k := 0
	for sd in sides:
		var a: Vector2 = sd[0]
		var b: Vector2 = sd[1]
		var nrm: Vector2 = sd[2]
		var n: int = sd[3]
		for s in n:
			var u := float(s) / float(n)
			var w := sin(u * 9.0 + float(k) * 0.73 + phase) * 1.5 * sin(u * PI)
			pts.append(center + a.lerp(b, u) + nrm * w)
			k += 1
	return pts


func _draw_frame(center: Vector2, hw: float, hh: float, chamfer: float, phase: float, frac: float, col: Color, width: float) -> void:
	if frac <= 0.001:
		return
	var pts := _frame_points(center, hw, hh, chamfer, phase)
	var n := pts.size()
	var lens := PackedFloat32Array()
	lens.resize(n)
	var total := 0.0
	for i in n:
		lens[i] = pts[i].distance_to(pts[(i + 1) % n])
		total += lens[i]
	var want := total * clampf(frac, 0.0, 1.0)
	var out := PackedVector2Array()
	var acc := 0.0
	for i in n:
		out.append(pts[i])
		acc += lens[i]
		if acc >= want:
			var rem := want - (acc - lens[i])
			out.append(pts[i].lerp(pts[(i + 1) % n], clampf(rem / maxf(lens[i], 0.001), 0.0, 1.0)))
			break
	if frac >= 0.999 and out[out.size() - 1].distance_to(pts[0]) > 0.01:
		out.append(pts[0])
	if out.size() >= 2:
		_ink.draw_polyline(out, col, width, true)


func _draw_landing_burst(i: int, lt: float) -> void:
	if i >= shop.offers.size():
		return
	var o: Dictionary = shop.offers[i]
	var ci: Dictionary = Catalog.color_of(o.card)
	var cat: Color = ci.base
	var light: Color = ci.light
	var k := clampf(lt / LAND_S, 0.0, 1.0)
	var e := _ease_out_cubic(k)
	var center := _card_pos(i)
	var hw := CARD_W * 0.5 + 3.0
	var hh := CARD_H * 0.5 + 3.0
	var count := 26
	for f in count:
		var ang := TAU * (float(f) + 0.5) / float(count)
		var dir := Vector2(cos(ang), sin(ang))
		var edge := minf(hw / maxf(absf(dir.x), 0.001), hh / maxf(absf(dir.y), 0.001))
		var base := center + dir * edge
		var p := base + dir * (7.0 + 34.0 * e)
		var a := (1.0 - k) * (1.0 - 0.3 * k)
		var col := cat if f % 3 != 0 else light
		if f % 4 == 0:
			col = INK
		elif f % 5 == 0:
			col = GOLD
		var rad := (4.1 if f % 2 == 0 else 2.7) * (1.0 - 0.45 * k)
		if f % 4 == 2:
			_diamond(p, rad * 1.5, Color(col.r, col.g, col.b, a * 0.9), ang + k * 4.0)
		else:
			_ink.draw_circle(p, rad, Color(col.r, col.g, col.b, a * 0.88))


func _draw_wobble_circle(pos: Vector2, r: float, width: float, col: Color, bends: int, seed_v: float) -> void:
	var pts := PackedVector2Array()
	var amp := minf(2.6, r * 0.045)
	for i in 41:
		var a := TAU * float(i) / 40.0
		var rr := r + sin(a * float(bends) + seed_v * 3.1) * amp
		pts.append(pos + Vector2(cos(a), sin(a)) * rr)
	_ink.draw_polyline(pts, col, width, true)


func _draw_transients() -> void:
	# rings
	for rg in _rings:
		var el := _clock - float(rg["t0"])
		if el < 0.0 or el >= float(rg["dur"]):
			continue
		var k := el / float(rg["dur"])
		var pos: Vector2 = rg["pos"]
		var card_i := int(rg["card"])
		if card_i >= 0 and card_i < shop.offers.size():
			pos = _card_pos(card_i) + Vector2(0.0, SEAL_DY)
		elif bool(rg["coin"]):
			pos = _reroll_coin() + Vector2(sin(float(shop.t) * 62.0) * 9.0 * float(shop.btn_shake), 0.0)
		var r := lerpf(float(rg["r0"]), float(rg["r1"]), _ease_out_cubic(k))
		var col: Color = rg["col"]
		var a := (1.0 - k) * (1.0 - k) * col.a
		_draw_wobble_circle(pos, r, float(rg["width"]) * (1.0 - 0.4 * k), Color(col.r, col.g, col.b, a), int(rg["bends"]), float(rg["seed"]) + k * 2.0)
	# dots / ink flecks
	for d in _dots:
		var el := _clock - float(d["t0"])
		if el < 0.0 or el >= float(d["dur"]):
			continue
		var k := el / float(d["dur"])
		var e := 1.0 - pow(1.0 - k, 2.4)
		var p: Vector2 = d["pos"] + (d["vel"] as Vector2) * e
		var col: Color = d["col"]
		var a := (1.0 - k * k) * col.a
		var sz := float(d["size"]) * (1.0 - 0.45 * k)
		match String(d["shape"]):
			"diamond":
				_diamond(p, sz * 1.5, Color(col.r, col.g, col.b, a), float(d["rot"]) + float(d["spin"]) * k)
			"chip":
				var w := float(d["w"]) * (1.0 - 0.25 * k)
				var h := float(d["h"]) * (1.0 - 0.25 * k)
				var ra := float(d["rot"]) + float(d["spin"]) * k * 1.6
				var chip_pts := PackedVector2Array([
					p + _rot_pt(Vector2(-w * 0.5, -h * 0.5), ra), p + _rot_pt(Vector2(w * 0.5, -h * 0.42), ra),
					p + _rot_pt(Vector2(w * 0.46, h * 0.5), ra), p + _rot_pt(Vector2(-w * 0.5, h * 0.42), ra),
				])
				_ink.draw_colored_polygon(chip_pts, Color(col.r, col.g, col.b, a))
				_ink.draw_polyline(PackedVector2Array([chip_pts[0], chip_pts[1], chip_pts[2], chip_pts[3], chip_pts[0]]), Color(0.23, 0.12, 0.07, a * 0.7), 1.0, true)
			"ink":
				var v: Vector2 = (d["vel"] as Vector2).normalized()
				_ink.draw_line(p - v * sz * 1.8, p + v * sz * 1.8, Color(col.r, col.g, col.b, a), maxf(1.6, sz * 0.55), true)
			_:
				_ink.draw_circle(p, sz, Color(col.r, col.g, col.b, a))


func _draw_deny() -> void:
	if _deny == null:
		return
	var el := _clock - float(_deny["t0"])
	if el < 0.0 or el >= float(_deny["dur"]):
		return
	var kind := String(_deny["kind"])
	var len_d := float(_deny["dur"])
	var fade := 1.0 - _ease_in_out(clampf((el - len_d * 0.55) / (len_d * 0.45), 0.0, 1.0))
	if kind == "card":
		var ci := int(_deny["i"])
		if ci >= 0 and ci < shop.offers.size():
			var o: Dictionary = shop.offers[ci]
			var pos := _card_pos(ci) + Vector2(0.0, SEAL_DY)
			var pulse := fade * clampf(el / 0.05, 0.0, 1.0)
			# repaint the price seal red with the price in cream (same geometry as _draw_card2_at)
			_ink.draw_circle(pos, 39.0, Color(CARMINE, 0.88 * pulse))
			_ink.draw_arc(pos, 39.0, 0.0, TAU, 30, Color(INK, pulse), 3.0, true)
			_ink.draw_arc(pos, 33.0, 0.0, TAU, 30, Color(1.0, 0.95, 0.8, 0.55 * pulse), 2.0, true)
			var price: int = Catalog.next_price(o.card, int(shop.owned.get(o.card.id, 0)))
			var price_txt := str(price) if price >= 0 else "-"
			# price number centred in the 62 px box, same as ShopUi's seal (no coin icon inside the seal)
			_ink.draw_string(_font_num, Vector2(pos.x - 31.0, pos.y - 17.0 + _font_num.get_ascent(31)), price_txt,
				HORIZONTAL_ALIGNMENT_CENTER, 62.0, 31, Color(1.0, 0.96, 0.88, pulse))
	# refused receipt slip + red ring around the tally coin (red number shakes on the slip)
	if el < 0.52:
		var tp := 1.0 - clampf(el / 0.52, 0.0, 1.0)
		var dx := sin(el * 78.0) * 6.0 * tp
		_draw_tally_slip(str(int(shop.coins)), Color(CARMINE.lerp(INK, 0.15)), dx, true, 0.0)
		var rr := 16.0 + 13.0 * (1.0 - tp)
		_draw_wobble_circle(TALLY_COIN, rr, 3.6 * tp + 0.8, Color(CARMINE, 0.85 * tp), 3, 1.5 + el * 4.0)
	# carmine brush frame drawing itself around the ShopUi toast ("Faltam ..."), fading with the refusal
	if el < 0.6:
		var tk := clampf(el / 0.6, 0.0, 1.0)
		var ta := 1.0 - _ease_in_out(clampf((tk - 0.62) / 0.38, 0.0, 1.0))
		var tsweep := _ease_out_cubic(clampf(el / 0.2, 0.0, 1.0))
		_draw_frame(Vector2(W * 0.5, 1214.0), 285.0, 27.5, 11.0, 1.3 + el * 5.0, tsweep, Color(CARMINE, 0.92 * ta), 4.4)
		_draw_frame(Vector2(W * 0.5, 1214.0), 280.5, 23.0, 9.0, 0.4 - el * 3.0, clampf((tsweep - 0.25) / 0.75, 0.0, 1.0), Color(1.0, 0.9, 0.75, 0.65 * ta), 1.6)


## Reroll swap cover: a papyrus scroll over each slot rolls up from the bottom, revealing the new offer.
func _draw_reroll_scrolls() -> void:
	if _reroll_t0 < 0.0 or _roll_slip_box == null:
		return
	for i in mini(3, shop.offers.size()):
		var k := (_clock - _reroll_t0) / (0.30 + float(i) * 0.035)
		if k < 0.0 or k >= 1.0:
			continue
		var e := _ease_in_out(k)
		var pos := _card_pos(i)
		var top := pos.y - CARD_H * 0.5 + 2.0
		var h := CARD_H * (1.0 - 0.935 * e)
		if h < 10.0:
			continue
		var rect := Rect2(pos.x - 100.0, top, 200.0, h)
		var ci: Dictionary = Catalog.color_of(shop.offers[i].card)
		var cat: Color = ci.base
		_ink.draw_style_box(_slip_shadow, Rect2(rect.position + Vector2(3.0, 4.0), rect.size))
		_ink.draw_style_box(_roll_slip_box, rect)
		# halftone dot screen in the new card's pigment, growing as the scroll rolls
		var gy := 12.0
		while gy < h - 12.0:
			var row := int(gy / 8.7)
			var gx := 12.0 + (5.0 if row % 2 == 0 else 0.0)
			while gx < 190.0:
				var rad := 2.3 * (0.55 + 0.45 * e)
				_ink.draw_circle(Vector2(rect.position.x + gx, top + gy), rad, Color(cat.r, cat.g, cat.b, 0.30 + 0.16 * e))
				gx += 10.0
			gy += 8.7
		# rolled paper cylinder bar at the bottom edge of the scroll
		var bar := Rect2(rect.position.x - 5.0, top + h - 7.0, 210.0, 14.0)
		_ink.draw_style_box(_roll_bar_box, bar)
		_ink.draw_rect(Rect2(bar.position.x + 10.0, bar.position.y + 3.5, bar.size.x - 20.0, 2.0), Color(1.0, 0.92, 0.76, 0.55), true)
		_ink.draw_circle(Vector2(bar.position.x + 3.0, bar.position.y + 7.0), 8.0, Color("b98f5c"))
		_ink.draw_circle(Vector2(bar.end.x - 3.0, bar.position.y + 7.0), 8.0, Color("b98f5c"))
		_ink.draw_arc(Vector2(bar.position.x + 3.0, bar.position.y + 7.0), 8.0, 0.0, TAU, 14, Color("3a2414"), 2.0, true)
		_ink.draw_arc(Vector2(bar.end.x - 3.0, bar.position.y + 7.0), 8.0, 0.0, TAU, 14, Color("3a2414"), 2.0, true)
		_ink.draw_circle(Vector2(bar.position.x + 3.0, bar.position.y + 7.0), 3.0, Color("6e4a28"))
		_ink.draw_circle(Vector2(bar.end.x - 3.0, bar.position.y + 7.0), 3.0, Color("6e4a28"))


## Light sweeps across freshly sold cards (drawn inside the card bounds only).
func _draw_sheens() -> void:
	for s in _sheens:
		var el := _clock - float(s["t0"])
		var dur := float(s["dur"])
		if el < 0.0 or el >= dur:
			continue
		var k := el / dur
		var i := int(s["i"])
		if i >= mini(3, shop.offers.size()):
			continue
		var pos := _card_pos(i)
		var card_r := Rect2(pos.x - CARD_W * 0.5 + 4.0, pos.y - CARD_H * 0.5 + 4.0, CARD_W - 8.0, CARD_H - 8.0)
		var band_x := card_r.position.x - 20.0 + (card_r.size.x + 40.0) * k
		var col: Color = s["color"]
		var x := card_r.position.x
		while x < card_r.end.x:
			var d := x + 4.0 - band_x
			var a := exp(-(d * d) / 560.0) * sin(k * PI) * 0.46
			if a > 0.012:
				_ink.draw_rect(Rect2(x, card_r.position.y, 8.2, card_r.size.y), Color(col.r, col.g, col.b, a), true)
			x += 8.0


func _draw_tally() -> void:
	if _deny != null and _clock - float(_deny["t0"]) < 0.52:
		return
	if _roll_active or _roll_hold > 0.0:
		if _roll_active:
			var k := clampf(_roll_t / _roll_dur, 0.0, 1.0)
			var bob := sin(clampf(_roll_t / 0.16, 0.0, 1.0) * PI) * 1.5 - sin(k * PI) * 1.0
			_draw_tally_slip(str(roundi(_shown_coins)), INK, 0.0, false, bob)
		else:
			# golden settle beat: final balance flashes on a gold-bordered slip before ShopUi's number shows
			var hk := clampf(_roll_hold / 0.16, 0.0, 1.0)
			_draw_tally_slip(str(_roll_to), Color("8e5a14"), 0.0, false, -2.0 * hk + 1.0, true)
	if _tally_pulse > 0.01:
		var p := _tally_pulse
		if _glow_tex != null:
			_glow(TALLY_COIN, 30.0 + 16.0 * (1.0 - p), Color(1.0, 0.82, 0.42, 0.5 * p))
		_draw_wobble_circle(TALLY_COIN, 16.0 + 14.0 * (1.0 - p), 2.8 * p + 0.6, Color(Color("e6a13a"), 0.9 * p), 3, 2.0)


## Small paper receipt slip popped over the header balance while it rolls or is refused. Pops on every coin
## landing tick (_slip_bump) and turns gold on the settle beat.
func _draw_tally_slip(text: String, col: Color, dx: float, deny: bool, dy: float, gold := false) -> void:
	if _font_serif == null or _slip_box == null:
		return
	var bump := 1.0 + 0.11 * _slip_bump
	var center := TALLY_SLIP.get_center() + Vector2(dx, dy)
	var sz := TALLY_SLIP.size * bump
	var r := Rect2(center - sz * 0.5, sz)
	_ink.draw_style_box(_slip_shadow, Rect2(r.position + Vector2(2.5, 3.0), r.size))
	var box: StyleBoxFlat = _slip_deny_box if deny else (_slip_gold_box if gold else _slip_box)
	_ink.draw_style_box(box, r)
	var fw := _font_serif.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, TALLY_NUM_SIZE).x
	var asc := _font_serif.get_ascent(TALLY_NUM_SIZE)
	var desc := _font_serif.get_descent(TALLY_NUM_SIZE)
	_ink.draw_string(_font_serif, Vector2(r.get_center().x - fw * 0.5, r.position.y + (r.size.y + asc - desc) * 0.5 - 1.0), text,
		HORIZONTAL_ALIGNMENT_LEFT, -1.0, TALLY_NUM_SIZE, col)


func _glow(center: Vector2, radius: float, col: Color) -> void:
	if _glow_tex != null:
		_ink.draw_texture_rect(_glow_tex, Rect2(center - Vector2(radius, radius), Vector2(radius * 2.0, radius * 2.0)), false, col)


func _draw_coins() -> void:
	if _coin_tex == null:
		return
	for c in _coins_fly:
		var el := _clock - float(c["t0"])
		if el < 0.0:
			continue
		var k := clampf(el / float(c["dur"]), 0.0, 1.0)
		var e := _ease_in_out(k) * 0.35 + k * 0.65
		var p := _bez(c["from"], c["ctrl"], c["to"], e)
		# warm trail
		for m in 3:
			var kk := clampf(e - 0.045 * float(m + 1), 0.0, 1.0)
			var tp := _bez(c["from"], c["ctrl"], c["to"], kk)
			_glow(tp, 15.0 - float(m) * 3.0, Color(1.0, 0.78, 0.36, 0.20 * (1.0 - k) * (1.0 - float(m) * 0.28)))
		var sz := lerpf(float(c["size"]), 18.0, _ease_out_cubic(k))
		_glow(p, sz * 1.15, Color(1.0, 0.8, 0.38, 0.45 * (1.0 - k * 0.5)))
		var spin := cos(float(c["spin"]) * el * 7.2)
		var w := sz * (0.3 + 0.7 * absf(spin))
		var a := 1.0 - clampf((k - 0.9) / 0.1, 0.0, 1.0) * 0.3
		_ink.draw_texture_rect(_coin_tex, Rect2(p.x - w * 0.5, p.y - sz * 0.5, w, sz), false, Color(1, 1, 1, a))


# =====================================================================================================
# Ambient background life (drawn on the `_bg` layer above ShopUi's background, below the focus veil).
# The Feira do Nilo background has two free strips around the papyrus sheet (sheet spans x 16..704,
# y 132..1128): the sky gap between the awning (edge y = 64) and the sheet's deckled top (~y 114), and the
# Nile at the bottom (y 1128..1280). Bottom elements stay out of the static note (y 1134..1156) and the
# toast (y 1190..1238, x 80..640), so the overlay never crosses shop text.
# =====================================================================================================

func _rot_pt(p: Vector2, ang: float) -> Vector2:
	return Vector2(p.x * cos(ang) - p.y * sin(ang), p.x * sin(ang) + p.y * cos(ang))


func _ellipse_pts(c: Vector2, rx: float, ry: float, rot: float, n: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in n + 1:
		var a := TAU * float(i) / float(n)
		pts.append(c + _rot_pt(Vector2(cos(a) * rx, sin(a) * ry), rot))
	return pts


## Ambient pass: continues while the gate/shop is on screen, stops on the closed state (so the exit
## curtain unveils the real board with no Feira leftovers).
func _draw_bg() -> void:
	if not _started or shop == null or not is_instance_valid(shop):
		return
	if int(shop.style) != 2:
		return
	if String(shop.state) == "closed":
		return
	var t := _clock
	_bg_clouds(t)
	_bg_sun(t)
	_bg_dragonflies(t)
	_bg_birds(t)
	_bg_fringe(t)
	_bg_lanterns(t)
	_bg_tassels(t)
	_bg_seeds(t)
	_bg_sun_reflection(t)
	_bg_river(t)
	_bg_lotus_pads(t)
	_bg_floating_lamps(t)
	_bg_fish(t)
	_bg_boat(t)
	_bg_reeds(t)


## Sun halo: twinkling halftone arcs + short breathing rays on the shoulders of the static sun (560, 128),
## clamped to the visible sky strip y 68..112 so nothing touches the awning or the sheet.
func _bg_sun(t: float) -> void:
	var sun_c := Vector2(560.0, 128.0)
	for ring in 4:
		var r := 84.0 + float(ring) * 9.0
		var col := Color("ffe2a6") if ring % 2 == 0 else Color("ffb45e")
		var n := 30
		for i in n:
			var a := PI + 0.28 + (PI - 0.56) * float(i) / float(n - 1)
			var p := sun_c + Vector2(cos(a), sin(a)) * r
			if p.y < 68.0 or p.y > 112.0 or p.x < 452.0 or p.x > 668.0:
				continue
			var tw := 0.5 + 0.5 * sin(t * 2.3 + float(ring) * 1.4 + float(i) * 0.52)
			var rad := (3.3 if ring % 2 == 0 else 2.4) * (0.5 + 0.5 * tw)
			_bg.draw_circle(p, rad, Color(col.r, col.g, col.b, 0.30 + 0.50 * tw))
	for side in [-1.0, 1.0]:
		for k in 3:
			var a2 := (-0.44 - 0.11 * float(k)) if side > 0.0 else (PI + 0.44 + 0.11 * float(k))
			var dir := Vector2(cos(a2), sin(a2))
			var p1 := sun_c + dir * 96.0
			var p2 := sun_c + dir * (114.0 + 4.0 * sin(t * 1.7 + float(k) + side * 2.0))
			p1.y = clampf(p1.y, 70.0, 110.0)
			p2.y = clampf(p2.y, 70.0, 110.0)
			if p2.y - p1.y < 3.0:
				continue
			var pa := 0.32 + 0.34 * (0.5 + 0.5 * sin(t * 1.9 + float(k) * 1.3 + side))
			_bg.draw_line(p1, p2, Color(1.0, 0.9, 0.66, pa), 2.6, true)


## A flock of distant birds crossing the sky strip (two flocks, opposite directions, looping).
func _bg_birds(t: float) -> void:
	_bg_flock(t, -1.0, 87.0, 13.0, 1.6, 9.5, 3, 9.4)
	_bg_flock(t, 1.0, 102.0, 17.5, 9.2, 10.5, 2, 7.0)


func _bg_flock(t: float, dir: float, y0: float, period: float, offset: float, fly_s: float, count: int, s: float) -> void:
	var u := fposmod(t + offset, period)
	if u > fly_s:
		return
	var k := u / fly_s
	var head_x := lerpf(800.0, -70.0, k) if dir < 0.0 else lerpf(-70.0, 800.0, k)
	var ink := Color(0.23, 0.12, 0.07, 0.80)
	for i in count:
		var bx := head_x - dir * float(i) * s * 2.8 + sin(t * 1.3 + float(i)) * 3.0
		var by := y0 + float(i) * s * 0.62 * (1.0 if i % 2 == 0 else -0.55) + sin(t * 1.1 + float(i) * 1.7) * 2.2
		if bx < -30.0 or bx > 750.0:
			continue
		var flap := sin(t * 7.2 + float(i) * 1.3 + offset)
		var lift := (0.30 + 0.70 * flap) * s * 0.62
		var dip := 0.22 * s * (0.5 - 0.5 * flap) + 1.0
		var tip_l := Vector2(bx - s * 1.15, by - lift)
		var tip_r := Vector2(bx + s * 1.15, by - lift)
		var body_p := Vector2(bx, by + dip)
		var ctrl_l := Vector2(bx - s * 0.52, by - lift * 0.05 - s * 0.16)
		var ctrl_r := Vector2(bx + s * 0.52, by - lift * 0.05 - s * 0.16)
		var pts := PackedVector2Array()
		for q in 6:
			var u1 := float(q) / 5.0
			pts.append(tip_l.lerp(ctrl_l, u1).lerp(ctrl_l.lerp(body_p, u1), u1))
		for q in range(1, 6):
			var u2 := float(q) / 5.0
			pts.append(body_p.lerp(ctrl_r, u2).lerp(ctrl_r.lerp(tip_r, u2), u2))
		_bg.draw_polyline(pts, ink, maxf(1.7, s * 0.26), true)
		_bg.draw_line(body_p, body_p + Vector2(dir * s * 0.38, -s * 0.06), ink, maxf(1.5, s * 0.2), true)


## Small paper pennants hanging between the shop's amulets, swaying with the warm wind.
func _bg_tassels(t: float) -> void:
	var xs := [38.0, 139.0, 245.0, 351.0, 457.0, 563.0, 669.0]
	var cols := [Color("2f8f86"), Color("f5d99a"), Color("b64332"), Color("e6b55a")]
	for i in xs.size():
		var ax: float = xs[i]
		var ang := sin(t * 1.35 + float(i) * 1.05) * 0.22 + sin(t * 0.55 + float(i) * 0.4) * 0.06
		var anchor := Vector2(ax, 64.0)
		var dirv := Vector2(sin(ang), cos(ang))
		var tip := anchor + dirv * (22.0 + float(i % 3) * 4.5)
		var col: Color = cols[i % 4]
		_bg.draw_line(anchor, tip, Color("4a2a1a"), 1.6, true)
		_bg.draw_circle(tip, 3.1, col)
		_bg.draw_arc(tip, 3.1, 0.0, TAU, 10, Color("35200f"), 1.0, true)
		var flutter := sin(t * 4.2 + float(i) * 1.7) * 3.6
		var side_v := Vector2(dirv.y, -dirv.x)
		var p1 := tip + dirv * 2.4 + side_v * 5.0
		var p2 := tip + dirv * 2.4 - side_v * 5.0
		var p3 := tip + dirv * 13.2 + side_v * flutter
		_bg.draw_colored_polygon(PackedVector2Array([p1, p2, p3]), col)
		_bg.draw_polyline(PackedVector2Array([p1, p2, p3, p1]), Color(0.2, 0.11, 0.06, 0.85), 1.2, true)


## Pollen / papyrus flecks drifting across the sky strip.
func _bg_seeds(t: float) -> void:
	for i in 7:
		var speed := 24.0 + float(i) * 6.0
		var x := fposmod(t * speed + float(i) * 131.0, 760.0) - 20.0
		var y := 74.0 + float(i % 5) * 7.0 + sin(t * 1.4 + float(i) * 1.9) * 4.0
		var tw := 0.5 + 0.5 * sin(t * 2.1 + float(i))
		var s := 2.2 + float(i % 3) * 0.6
		var ang := t * 0.9 + float(i) * 1.3
		var col := Color("fff0c8") if i % 3 != 0 else Color("f5d99a")
		var p := Vector2(x, y)
		_bg.draw_colored_polygon(PackedVector2Array([
			p + _rot_pt(Vector2(s * 1.8, 0), ang), p + _rot_pt(Vector2(0, s * 0.75), ang),
			p + _rot_pt(Vector2(-s * 1.8, 0), ang), p + _rot_pt(Vector2(0, -s * 0.75), ang),
		]), Color(col.r, col.g, col.b, 0.35 + 0.4 * tw))


## Nile water motion: scrolling glints in the text-free bands (y 1160..1184 and y 1244..1274), ripples in the
## side columns, and twinkling highlights.
func _bg_river(t: float) -> void:
	for i in 11:
		var upper := i < 5
		var band_y := (1163.0 if upper else 1247.0) + float(i % 4) * (5.5 if upper else 7.0)
		var speed := (16.0 + float(i % 4) * 5.0) * (1.0 if i % 2 == 0 else -1.0)
		var x := 30.0 + fposmod(float(i) * 127.0 + t * speed + 660.0, 660.0)
		var y := band_y + sin(t * 1.5 + float(i) * 1.1) * 1.8
		var hl := 12.0 + float(i % 3) * 7.0
		var a := 0.15 + 0.09 * sin(t * 2.0 + float(i) * 0.9)
		var pts := PackedVector2Array()
		for j in 8:
			var u := float(j) / 7.0
			pts.append(Vector2(clampf(x - hl + 2.0 * hl * u, 6.0, 714.0), y + sin(u * 6.0 + t * 2.2 + float(i)) * 1.3))
		_bg.draw_polyline(pts, Color(0.86, 0.96, 0.92, maxf(0.0, a)), 2.0, true)
	for side in 2:
		var xc := 34.0 if side == 0 else 686.0
		for i in 3:
			var y2 := 1152.0 + float(i) * 42.0 + sin(t * 1.2 + float(i) * 1.4 + float(side)) * 4.0
			var dx := sin(t * 0.7 + float(i) + float(side) * 2.0) * 6.0
			var pts2 := PackedVector2Array()
			for j in 6:
				var u2 := float(j) / 5.0
				pts2.append(Vector2(xc + dx - 20.0 + 40.0 * u2, y2 + sin(u2 * 5.0 + t * 2.0 + float(i)) * 1.5))
			_bg.draw_polyline(pts2, Color(0.86, 0.96, 0.92, 0.20 + 0.08 * sin(t * 1.7 + float(i) + float(side))), 1.8, true)
	for i in 9:
		var tx := 30.0 + float((i * 173 + 40) % 660)
		var ty := (1162.0 + float(i % 3) * 7.0) if i < 4 else (1248.0 + float(i % 3) * 8.0)
		if i >= 7:
			tx = 22.0 + float(i - 7) * 18.0 + (0.0 if i % 2 == 0 else 656.0)
			ty = 1196.0 + float((i - 7) % 3) * 24.0
		var tw := pow(maxf(0.0, sin(t * 2.4 + float(i) * 1.3)), 2.0)
		if tw > 0.02:
			var s := 1.8 + 1.6 * tw
			_bg.draw_colored_polygon(PackedVector2Array([
				Vector2(tx, ty - s), Vector2(tx + s * 0.55, ty), Vector2(tx, ty + s), Vector2(tx - s * 0.55, ty),
			]), Color(1.0, 0.95, 0.8, 0.5 * tw))


## Two fish leaping in arcs near the surface, with splash drops and ripple rings (stays below the toast).
func _bg_fish(t: float) -> void:
	var fishes := [[556.0, 7.6, 0.0, 1.0], [176.0, 10.2, 3.8, -1.0]]
	var water_y := 1264.0
	for f in fishes:
		var cx: float = f[0]
		var period: float = f[1]
		var u := fposmod(t + float(f[2]), period)
		if u > 1.25:
			continue
		var dir: float = f[3]
		var k := u / 1.25
		var x := cx + (k - 0.5) * 52.0 * dir
		var y := water_y - sin(k * PI) * 19.0
		var vx := 52.0 * dir
		var vyy := -cos(k * PI) * PI * 19.0
		var ang := atan2(vyy, vx)
		var p := Vector2(x, y)
		if k > 0.06 and k < 0.94:
			var body := PackedVector2Array([
				p + _rot_pt(Vector2(7.5, 0), ang), p + _rot_pt(Vector2(0.5, 3.0), ang),
				p + _rot_pt(Vector2(-6.0, 0), ang), p + _rot_pt(Vector2(0.5, -3.0), ang),
			])
			_bg.draw_colored_polygon(body, Color("a9e2cf"))
			_bg.draw_polyline(PackedVector2Array([body[0], body[1], body[2], body[3], body[0]]), Color(0.12, 0.23, 0.28, 0.85), 1.4, true)
			var flick := sin(t * 18.0) * 0.25
			var tail := PackedVector2Array([
				p + _rot_pt(Vector2(-5.5, 0), ang), p + _rot_pt(Vector2(-11.0, 4.0), ang + flick),
				p + _rot_pt(Vector2(-11.0, -4.0), ang - flick),
			])
			_bg.draw_colored_polygon(tail, Color("7ccab8"))
		var entry_x := cx - 26.0 * dir
		var exit_x := cx + 26.0 * dir
		for e in 2:
			var near := k if e == 0 else 1.0 - k
			if near < 0.16:
				var fade := 1.0 - near / 0.16
				var sx := entry_x if e == 0 else exit_x
				_bg.draw_polyline(_ellipse_pts(Vector2(sx, water_y + 1.0), 12.0 + 14.0 * (1.0 - fade), 3.0 + 2.0 * (1.0 - fade), 0.0, 18),
					Color(0.86, 0.96, 0.92, 0.42 * fade), 1.6, true)
				for d in 3:
					var px := sx + (float(d) - 1.0) * 5.0
					var py := water_y - 4.0 - (8.0 + float(d % 2) * 4.0) * (1.0 - fade)
					_bg.draw_circle(Vector2(px, py), 1.6 * fade + 0.4, Color(0.82, 0.95, 0.93, 0.8 * fade))


## A small lateen-sail felucca gliding across the bottom band (y 1240..1275, under the toast area), bobbing
## and rocking, with wake strokes and a fluttering teal pennant.
func _bg_boat(t: float) -> void:
	var u := fposmod(t + 7.0, 27.0)
	if u > 21.0:
		return
	var k := u / 21.0
	var x := 795.0 - 890.0 * k
	var bob := sin(t * 1.7) * 1.5
	var yw := 1264.0 + bob
	var tilt := sin(t * 1.25 + 0.5) * 0.035
	for w in 2:
		var wy := yw + 3.0 + float(w) * 3.0
		_bg.draw_line(Vector2(x + 31.0 + float(w) * 6.0, wy), Vector2(x + 53.0 + float(w) * 12.0 + sin(t * 3.0 + float(w)) * 3.0, wy + 1.5),
			Color(0.86, 0.96, 0.92, 0.26 - float(w) * 0.07), 1.8, true)
	_bg.draw_line(Vector2(x - 14.0, yw + 11.0), Vector2(x + 10.0, yw + 11.0), Color(1.0, 0.9, 0.7, 0.18), 2.0, true)
	var hull_pts := PackedVector2Array()
	for hp in [Vector2(-31, -1), Vector2(-23, 7), Vector2(21, 7), Vector2(31, -1)]:
		hull_pts.append(Vector2(x, yw) + _rot_pt(hp, tilt))
	_bg.draw_colored_polygon(hull_pts, Color("4a2416"))
	_bg.draw_polyline(PackedVector2Array([hull_pts[0], hull_pts[1], hull_pts[2], hull_pts[3]]), Color("c98a52"), 2.0, true)
	var mast_top := Vector2(x + 1.0, yw - 22.0)
	var mast_bot := Vector2(x + 4.0, yw - 2.0)
	_bg.draw_line(mast_bot, mast_top, Color("3a1f12"), 2.2, true)
	var sail := PackedVector2Array([
		mast_top + Vector2(2.0, 1.0),
		Vector2(x + 31.0, yw - 6.0 - sin(tilt) * 18.0),
		Vector2(x + 5.0, yw - 5.0),
	])
	_bg.draw_colored_polygon(sail, Color(0.97, 0.91, 0.78, 0.96))
	_bg.draw_polyline(PackedVector2Array([sail[0], sail[1], sail[2], sail[0]]), Color(0.23, 0.12, 0.07, 0.9), 1.6, true)
	_bg.draw_line(Vector2(x + 6.0, yw - 16.0), Vector2(x + 22.0, yw - 8.5), Color("b64332"), 3.0, true)
	_bg.draw_line(Vector2(x + 4.0, yw - 14.0), Vector2(x + 16.0, yw - 8.5), Color("2f8f86"), 2.0, true)
	var pf := sin(t * 6.0) * 2.2
	var pen := PackedVector2Array([mast_top + Vector2(1.0, 0.0), mast_top + Vector2(12.0, 2.5 + pf), mast_top + Vector2(1.0, 5.0)])
	_bg.draw_colored_polygon(pen, Color("2f8f86"))
	_bg.draw_polyline(PackedVector2Array([pen[0], pen[1], pen[2], pen[0]]), Color(0.23, 0.12, 0.07, 0.85), 1.2, true)


## Papyrus reeds and a lotus flower in the two bottom corners, swaying and staying clear of the note/toast.
func _bg_reeds(t: float) -> void:
	for side in 2:
		for k in 4:
			var base_x := (8.0 + float(k) * 12.0) if side == 0 else (712.0 - float(k) * 12.0)
			var height := 66.0 + float((k * 37 + side * 19) % 34)
			var sway := sin(t * 0.9 + float(k) * 0.8 + float(side) * 1.7) * (9.0 + float(k) * 1.6)
			var base := Vector2(base_x, 1284.0)
			var tip := Vector2(base_x + sway, 1284.0 - height)
			var ctrl := Vector2(base_x + sway * 0.35, 1284.0 - height * 0.55)
			var pts := PackedVector2Array()
			for j in 10:
				var u := float(j) / 9.0
				var a := base.lerp(ctrl, u)
				var b := ctrl.lerp(tip, u)
				pts.append(a.lerp(b, u))
			_bg.draw_polyline(pts, Color("1f5b4f"), 3.2, true)
			_bg.draw_polyline(PackedVector2Array([pts[1] + Vector2(-0.8, 0), pts[5] + Vector2(-0.8, 0), pts[9] + Vector2(-0.8, 0)]),
				Color(0.36, 0.72, 0.62, 0.5), 1.2, true)
			for lf in 2:
				var lp: Vector2 = pts[4 + lf * 2]
				var dirx := (1.0 if (lf + k + side) % 2 == 0 else -1.0) * (1.0 if side == 0 else -1.0)
				var lsw := sin(t * 1.3 + float(k) + float(lf)) * 3.0
				var lc := lp + Vector2(7.0 * dirx, -7.0)
				var ltip := lp + Vector2(13.0 * dirx + lsw, -15.0 - float(lf) * 3.0)
				ltip.x = clampf(ltip.x, 4.0, 68.0) if side == 0 else clampf(ltip.x, 652.0, 716.0)
				var lpts := PackedVector2Array()
				for q in 6:
					var u2 := float(q) / 5.0
					lpts.append(lp.lerp(lc, u2).lerp(lc.lerp(ltip, u2), u2))
				_bg.draw_polyline(lpts, Color("2a6e58"), 2.4, true)
			if k == 1:
				var fc := tip + Vector2(0.0, -1.0)
				for p in 6:
					var pa := -PI * 0.5 + (float(p) - 2.5) * 0.52 + sin(t * 1.05 + float(side) * 1.3) * 0.05
					var pd := Vector2(cos(pa), sin(pa))
					var pn := Vector2(-pd.y, pd.x)
					var petal_col := Color("c45a48") if p % 2 == 0 else Color("f3c7a6")
					var pp := PackedVector2Array([
						fc + pn * 1.6, fc + pd * 10.0 + pn * 4.0, fc + pd * 13.0, fc + pd * 10.0 - pn * 4.0, fc - pn * 1.6,
					])
					_bg.draw_colored_polygon(pp, petal_col)
					_bg.draw_polyline(PackedVector2Array([pp[1], pp[2], pp[3]]), Color(0.35, 0.12, 0.08, 0.55), 1.1, true)
				_bg.draw_circle(fc + Vector2(0, -2.5), 3.0, Color("f0b95a"))
				_bg.draw_arc(fc + Vector2(0, -2.5), 3.0, 0.0, TAU, 10, Color(0.35, 0.2, 0.08, 0.7), 1.0, true)


## Stylised paper-cut clouds drifting across the sky strip with a halftone underside.
func _bg_clouds(t: float) -> void:
	var data := [[8.0, 60.0, 0.95, 105.0, Color(1.0, 0.94, 0.84, 0.50)], [11.5, 360.0, 0.78, 99.0, Color(1.0, 0.88, 0.74, 0.42)], [5.0, 640.0, 0.62, 107.0, Color(1.0, 0.95, 0.86, 0.46)]]
	for i in data.size():
		var d: Array = data[i]
		var x := fposmod(t * float(d[0]) + float(d[1]), 900.0) - 120.0
		var s: float = d[2]
		var by := float(d[3]) + sin(t * 0.7 + float(i) * 1.6) * 1.3
		var col: Color = d[4]
		if x < -90.0 or x > 800.0:
			continue
		var bumps := [[-30.0, -8.0, 12.0], [-12.0, -13.0, 15.0], [10.0, -11.0, 13.0], [28.0, -7.0, 11.0]]
		for b in bumps:
			_bg.draw_circle(Vector2(x + float(b[0]) * s, by + float(b[1]) * s), float(b[2]) * s, col)
		_bg.draw_rect(Rect2(x - 40.0 * s, by - 8.0 * s, 80.0 * s, 8.0 * s), col)
		# halftone underside dots inside the base band
		var dot_col := Color(0.88, 0.56, 0.32, 0.5 * col.a + 0.14)
		var gy := by - 6.8 * s
		while gy < by - 1.2 * s:
			var gx := x - 35.0 * s + (2.8 * s if int((gy - by) / (4.2 * s)) % 2 != 0 else 0.0)
			while gx < x + 35.0 * s:
				_bg.draw_circle(Vector2(gx, gy), 1.35 * s, dot_col)
				gx += 5.6 * s
			gy += 4.2 * s


## Two dragonflies darting through the sky strip with buzzing translucent wings.
func _bg_dragonflies(t: float) -> void:
	_bg_dragonfly(t, 190.0, 88.0, 110.0, 7.0, 0.62, 0.0, 1.0)
	_bg_dragonfly(t, 638.0, 80.0, 66.0, 4.0, 0.55, 2.1, 0.8)


func _bg_dragonfly(t: float, cx: float, cy: float, ax: float, ay: float, sp: float, ph: float, size: float) -> void:
	var p1 := _dragonfly_pos(t, cx, cy, ax, ay, sp, ph)
	var p2 := _dragonfly_pos(t + 0.06, cx, cy, ax, ay, sp, ph)
	var heading := (p2 - p1).angle()
	var dirv := Vector2(cos(heading), sin(heading))
	for w in 4:
		var along := (-2.0 + float(w % 2) * 5.0) * size
		var side_w := 1.0 if w < 2 else -1.0
		var wbase := p1 + dirv * along
		var wang := heading + side_w * (1.02 + 0.24 * sin(t * 44.0 + float(w) * 1.3))
		var wl := 10.5 * size
		var ww := 2.3 * size
		var chord := Vector2(cos(wang), sin(wang))
		var perp := Vector2(-chord.y, chord.x)
		var pts := PackedVector2Array()
		for q in 10:
			var a := TAU * float(q) / 10.0
			pts.append(wbase + chord * (cos(a) * wl * 0.5 + wl * 0.45) + perp * sin(a) * ww)
		_bg.draw_colored_polygon(pts, Color(1.0, 0.96, 0.86, 0.42))
		_bg.draw_polyline(pts, Color(0.2, 0.15, 0.1, 0.45), 1.0, true)
	_bg.draw_line(p1 - dirv * 7.5 * size, p1 + dirv * 5.0 * size, Color("1f5b4f"), 2.2 * size, true)
	_bg.draw_circle(p1 + dirv * 6.2 * size, 2.0 * size, Color("1f5b4f"))
	_bg.draw_circle(p1 + dirv * 6.2 * size, 1.0 * size, Color("f5d99a"))


func _dragonfly_pos(t: float, cx: float, cy: float, ax: float, ay: float, sp: float, ph: float) -> Vector2:
	return Vector2(
		cx + sin(t * sp + ph) * ax + sin(t * sp * 2.7 + ph) * ax * 0.16,
		cy + sin(t * sp * 1.9 + ph * 1.7) * ay + sin(t * sp * 4.1) * ay * 0.3)


## Bead fringe along the awning's bottom edge (y = 64), swaying with the wind (skips the lantern hooks).
func _bg_fringe(t: float) -> void:
	var cols := [Color("b64332"), Color("2f8f86"), Color("f5d99a"), Color("e6b55a")]
	var i := 0
	var x := 8.0
	while x <= 716.0:
		if absf(x - 17.0) > 13.0 and absf(x - 703.0) > 13.0:
			var dx := sin(t * 1.6 + float(i) * 0.7) * 2.4
			var dy := 5.0 + 1.2 * sin(t * 2.1 + float(i) * 1.1)
			var tip := Vector2(x + dx, 64.0 + dy)
			_bg.draw_line(Vector2(x, 64.0), tip, Color("3a2414"), 1.2, true)
			var col: Color = cols[i % 4]
			_bg.draw_circle(tip + Vector2(0.0, 2.2), 2.3, col)
			_bg.draw_arc(tip + Vector2(0.0, 2.2), 2.3, 0.0, TAU, 8, Color(0.2, 0.12, 0.06, 0.75), 0.9, true)
		x += 16.5
		i += 1


## Two small glass lanterns hanging from the awning ends: swaying, flickering flame and pulsing warm halo.
func _bg_lanterns(t: float) -> void:
	for side in 2:
		var ax := 17.0 if side == 0 else 703.0
		var anchor := Vector2(ax, 65.0)
		var ang := sin(t * 1.15 + float(side) * 1.4) * 0.13 + sin(t * 0.5 + float(side)) * 0.03
		var dirv := Vector2(sin(ang), cos(ang))
		var hook := anchor + dirv * 9.0
		var c := hook + dirv * 9.0
		var pulse := 0.5 + 0.5 * sin(t * 3.1 + float(side) * 2.0)
		if _glow_tex != null:
			var gr := 24.0 + 4.0 * pulse
			_bg.draw_texture_rect(_glow_tex, Rect2(c - Vector2(gr, gr), Vector2(gr * 2.0, gr * 2.0)), false, Color(1.0, 0.72, 0.32, 0.28 + 0.12 * pulse))
		_bg.draw_line(anchor, hook, Color("3a2414"), 1.8, true)
		var rot := -ang
		var glass := PackedVector2Array([
			c + _rot_pt(Vector2(0.0, -11.0), rot), c + _rot_pt(Vector2(8.0, 0.0), rot),
			c + _rot_pt(Vector2(0.0, 11.0), rot), c + _rot_pt(Vector2(-8.0, 0.0), rot),
		])
		_bg.draw_colored_polygon(glass, Color(1.0, 0.80, 0.36, 0.95))
		_bg.draw_colored_polygon(PackedVector2Array([
			c + _rot_pt(Vector2(0.0, -7.0), rot), c + _rot_pt(Vector2(4.5, 0.0), rot),
			c + _rot_pt(Vector2(0.0, 7.0), rot), c + _rot_pt(Vector2(-4.5, 0.0), rot),
		]), Color(1.0, 0.92, 0.66, 0.85))
		_bg.draw_polyline(PackedVector2Array([glass[0], glass[1], glass[2], glass[3], glass[0]]), Color("3a2414"), 2.0, true)
		_bg.draw_line(c + _rot_pt(Vector2(0.0, -11.0), rot), c + _rot_pt(Vector2(0.0, 11.0), rot), Color(0.24, 0.14, 0.08, 0.45), 1.2, true)
		_bg.draw_line(c + _rot_pt(Vector2(-5.0, -12.0), rot), c + _rot_pt(Vector2(5.0, -12.0), rot), Color("3a2414"), 3.0, true)
		_bg.draw_line(c + _rot_pt(Vector2(-4.0, 12.0), rot), c + _rot_pt(Vector2(4.0, 12.0), rot), Color("3a2414"), 2.4, true)
		_bg.draw_circle(c + _rot_pt(Vector2(0.0, 0.5), rot), 2.4 + 0.5 * sin(t * 11.0 + float(side)), Color(1.0, 0.98, 0.86, 0.95))
		var tassel_tip := c + _rot_pt(Vector2(0.0, 20.0), rot)
		_bg.draw_line(c + _rot_pt(Vector2(0.0, 12.0), rot), tassel_tip, Color("4a2a1a"), 1.4, true)
		_bg.draw_circle(tassel_tip, 2.0, Color("b64332"))


## Broken golden shimmer of the sun's reflection on the Nile, only in the two text-free river bands.
func _bg_sun_reflection(t: float) -> void:
	var cx := 552.0
	for r in 17:
		var y := 1162.0 + float(r) * 7.0
		if y >= 1186.0 and y <= 1242.0:
			continue
		if y > 1276.0:
			break
		var half := 10.0 + 9.0 * sin(y * 0.17 + t * 1.2) + 5.0 * sin(t * 2.3 + float(r) * 1.7)
		var x := cx + sin(t * 0.8 + float(r) * 0.7) * 7.0
		var a := 0.20 + 0.16 * sin(t * 2.0 + float(r) * 1.3)
		if a > 0.02:
			_bg.draw_line(Vector2(x - half, y), Vector2(x + half, y), Color(1.0, 0.88, 0.58, a), 2.2, true)
		if r % 3 == 0:
			var tw := pow(maxf(0.0, sin(t * 2.6 + float(r) * 0.9)), 2.0)
			if tw > 0.05:
				var s := 2.2 + 1.4 * tw
				var sp := Vector2(x + half * 0.55, y - 1.0)
				_bg.draw_colored_polygon(PackedVector2Array([sp + Vector2(0.0, -s), sp + Vector2(s * 0.55, 0.0), sp + Vector2(0.0, s), sp + Vector2(-s * 0.55, 0.0)]), Color(1.0, 0.96, 0.82, 0.55 * tw))


## Lotus pads bobbing on the water: two in the corner columns and one in the lower river band.
func _bg_lotus_pads(t: float) -> void:
	var pads := [[46.0, 1257.0, 21.0, 7.4, 0.0], [671.0, 1253.0, 19.0, 6.8, 1.7], [242.0, 1268.0, 17.0, 6.0, 3.1]]
	for pd in pads:
		var bx: float = pd[0]
		var by: float = pd[1]
		var rx: float = pd[2]
		var ry: float = pd[3]
		var ph: float = pd[4]
		var drift: float = 8.0 if (bx > 100.0 and bx < 600.0) else 3.0
		var c := Vector2(bx + sin(t * 0.22 + ph) * drift, by + sin(t * 1.25 + ph) * 1.5)
		var rot := sin(t * 0.5 + ph) * 0.06
		var pts := PackedVector2Array()
		var n := 22
		var notch := 0.34
		for i in n:
			var a := notch + (TAU - notch * 2.0) * float(i) / float(n) + 0.4
			var rad := 1.0 - 0.06 * absf(sin(a * 3.0))
			pts.append(c + _rot_pt(Vector2(cos(a) * rx * rad, sin(a) * ry * rad), rot))
		_bg.draw_colored_polygon(pts, Color(0.16, 0.44, 0.38, 0.95))
		var loop := PackedVector2Array(pts)
		loop.append(pts[0])
		_bg.draw_polyline(loop, Color(0.09, 0.28, 0.25, 0.9), 1.4, true)
		for v in 3:
			var a2 := 0.9 + float(v) * 0.85 + 0.4
			_bg.draw_line(c, c + _rot_pt(Vector2(cos(a2) * rx * 0.8, sin(a2) * ry * 0.78), rot), Color(0.32, 0.62, 0.52, 0.55), 1.1, true)
		_bg.draw_polyline(_ellipse_pts(c + Vector2(-rx * 0.22, -ry * 0.35), rx * 0.42, ry * 0.28, rot - 0.15, 10), Color(0.55, 0.82, 0.7, 0.35), 1.2, true)


## Two little paper lotus lamps drifting down the Nile in the lower band, with warm halo and reflection.
func _bg_floating_lamps(t: float) -> void:
	for i in 2:
		var speed := 9.0 if i == 0 else 13.0
		var x := fposmod(t * speed + 140.0 + float(i) * 372.0, 780.0) - 30.0
		var y := 1258.0 + float(i) * 6.0 + sin(t * 1.4 + float(i) * 1.9) * 1.6
		var pulse := 0.5 + 0.5 * sin(t * 3.4 + float(i) * 2.1)
		if _glow_tex != null:
			var gr := 16.0 + 3.0 * pulse
			_bg.draw_texture_rect(_glow_tex, Rect2(Vector2(x, y - 2.0) - Vector2(gr, gr), Vector2(gr * 2.0, gr * 2.0)), false, Color(1.0, 0.72, 0.34, 0.38 + 0.12 * pulse))
		_bg.draw_line(Vector2(x - 8.0, y + 8.0), Vector2(x + 8.0, y + 8.0), Color(1.0, 0.82, 0.46, 0.24), 2.0, true)
		_bg.draw_line(Vector2(x - 4.0, y + 11.0), Vector2(x + 5.0, y + 11.0), Color(1.0, 0.82, 0.46, 0.16), 1.6, true)
		_bg.draw_colored_polygon(PackedVector2Array([Vector2(x - 8.0, y + 4.0), Vector2(x - 4.0, y - 4.0), Vector2(x, y + 6.0)]), Color("f6d9a4"))
		_bg.draw_colored_polygon(PackedVector2Array([Vector2(x + 8.0, y + 4.0), Vector2(x + 4.0, y - 4.0), Vector2(x, y + 6.0)]), Color("f6d9a4"))
		_bg.draw_colored_polygon(PackedVector2Array([Vector2(x - 4.0, y - 4.0), Vector2(x, y - 7.5), Vector2(x + 4.0, y - 4.0), Vector2(x, y + 3.5)]), Color("fff0cc"))
		_bg.draw_circle(Vector2(x, y - 1.0), 2.0 + 0.4 * pulse, Color(1.0, 0.86, 0.45))
		_bg.draw_circle(Vector2(x, y - 1.5), 1.0, Color(1.0, 0.98, 0.8))
