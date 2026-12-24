extends SceneTree
## Feira do Nilo shop FX layer (scripts/ui/shop_feira_fx.gd over ShopUi style 2): clocks/layers, halftone
## entrance + exit curtains, selection focus, purchase coins + rolling receipt slip, insufficient balance
## seals, sound channels + Settings gains. Run:
##   godot --headless --path . -s res://tests/test_shop_feira_fx.gd -- --fresh

const ShopUiScript = preload("res://scripts/ui/shop_ui.gd")
const ShopFeiraFxScript = preload("res://scripts/ui/shop_feira_fx.gd")
const SoundMix = preload("res://scripts/sound_mix.gd")
const TIMEOUT_S := 90.0

var passes := 0
var fails := 0
var shop
var fx
var settings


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
		print("TIMEOUT: test_shop_feira_fx exceeded %.0f s" % TIMEOUT_S)
		quit(2))
	_run.call_deferred()


func _run() -> void:
	settings = root.get_node("Settings")
	settings.reset_to_defaults()
	root.get_node("Locale").apply("pt_BR")
	var sound_ids: Array = SoundMix.ids()
	# every cue maps to a registered SoundMix channel (so Settings > Advanced sound options shows it) and a WAV
	var missing_ch := []
	var missing_wav := []
	for key in ShopFeiraFxScript.SOUND_FILES:
		if not ("shop_" + String(key) in sound_ids):
			missing_ch.append(key)
		if not ResourceLoader.exists(String(ShopFeiraFxScript.SOUND_DIR) + String(ShopFeiraFxScript.SOUND_FILES[key]) + ".wav"):
			missing_wav.append(key)
	check(missing_ch.is_empty(), "every shop cue maps to a SoundMix channel %s" % str(missing_ch))
	check(missing_wav.is_empty(), "every shop cue has its WAV in assets/audio/shop %s" % str(missing_wav))
	var shop_grp: Dictionary = SoundMix.groups()[5]
	check(String(shop_grp["key"]) == "SET_SND_GROUP_SHOP" and (shop_grp["items"] as Array).size() == 9,
		"SoundMix has the Shop group with 9 channels")
	check(settings.DEFAULTS.has("snd_shop_buy") and is_equal_approx(float(settings.DEFAULTS["snd_shop_buy"]), 1.0),
		"shop channels default to 100% in Settings")

	shop = ShopUiScript.new()
	root.add_child(shop)
	shop.setup(2, 155, 5, 11)
	fx = ShopFeiraFxScript.new()
	fx.shop = shop
	shop.add_child(fx)
	var closed_n := [0]
	shop.closed.connect(func(): closed_n[0] += 1)
	await _frames(3)

	# --- startup / layers / gate entrance ---
	check(fx._started, "FX starts on its own once ShopUi is in the tree")
	check(fx.size == Vector2(720, 1280) and fx.position == Vector2.ZERO, "FX covers the 720x1280 shop")
	check(fx._focus.visible == false and fx._veil.visible == true, "gate entrance runs the halftone curtain with no focus veil")
	check(fx._bg.get_index() < fx._focus.get_index() and fx._focus.get_index() < fx._ink.get_index() and fx._ink.get_index() < fx._veil.get_index(),
		"layer order: ambient bg < focus veil < ink overlay < curtain (all above ShopUi's own drawing)")
	check(fx._veil_mode == "intro" and int(fx.plays.get("open", 0)) == 1, "gate arrival plays the open cue inside the intro curtain")
	check(int(fx.plays.get("enter", 0)) == 0 and shop.state == "gate", "still at the gate")
	var prog0: float = fx._veil_mat.get_shader_parameter("progress")
	await _wait(0.25)
	var prog1: float = fx._veil_mat.get_shader_parameter("progress")
	check(prog1 < prog0 and prog1 > 0.0 and fx._veil.visible, "intro curtain recedes over time (progress %.2f -> %.2f)" % [prog0, prog1])
	await _wait(0.70)
	check(fx._veil_mode == "" and not fx._veil.visible, "intro curtain clears after %.2fs" % fx.INTRO_S)

	# --- enter the fair: curtain + reveals + landing cues ---
	shop._enter_shop()
	await _frames(2)
	check(fx._veil_mode == "enter" and fx._veil.visible, "ENTER starts the shop curtain")
	check(int(fx.plays.get("enter", 0)) == 1, "enter cue plays once")
	await _wait(1.15)
	check(fx._veil_mode == "" and not fx._veil.visible, "enter curtain clears")
	check(int(fx.plays.get("card", 0)) == 3, "three offer landings play three card cues (%d)" % int(fx.plays.get("card", 0)))
	check(absf(float(fx.cue_log[2]["pitch"]) - 1.0) < 0.01 and absf(float(fx.cue_log[3]["pitch"]) - 1.5) < 0.01
		and absf(float(fx.cue_log[4]["pitch"]) - 2.0) < 0.01, "card cues climb D4-A4-D5 (1.0 / 1.5 / 2.0)")
	check(shop.offers[0].card.id == "rainbow" and shop.coins == 155, "seed 11 opens with Arco-Íris (90) and 155 coins")

	# --- selection: focus veil + frame + tick ---
	shop.hover_card = 0
	await _wait(0.45)
	check(fx._sel_target == 0 and float(fx._sel_anim[0]) > 0.9, "hovering card 0 selects it (anim %.2f)" % float(fx._sel_anim[0]))
	check(fx._focus.visible, "selection shows the halftone focus veil")
	var hole: Vector4 = fx._focus_mat.get_shader_parameter("hole")
	var c0: Vector2 = shop.card_center(0)
	check(absf(hole.x - (c0.x - 3.0 - 102.0 - 3.0)) < 1.0 and absf(hole.y - (c0.y - 15.0 - 305.0 - 3.0)) < 1.0
		and absf(hole.z - 210.0) < 0.5 and absf(hole.w - 616.0) < 0.5, "focus hole hugs the lifted card (%s)" % str(hole))
	check(float(fx._focus_mat.get_shader_parameter("amount")) > 0.85, "focus veil reaches full strength (breathing 0.86..1.0)")
	check(float(fx._focus_mat.get_shader_parameter("phase")) > 0.0, "focus veil dots twinkle with the FX clock (phase > 0)")
	check(fx._focus_mat.get_shader_parameter("tint").is_equal_approx(Color("2f9f86")), "focus veil takes the card's category pigment (green)")
	check(bool(fx._sel_fired[0]), "selection sweep completion fires the corner shimmer burst")
	check(int(fx.plays.get("select", 0)) == 1, "one selection tick")
	# sound gain: 50% slider applies on top of the cue base level
	settings.set_value("snd_shop_buy", 0.5)
	fx._play("buy")
	var pp: AudioStreamPlayer = fx.player_for("buy")
	check(pp != null and pp.playing and absf(pp.volume_db - (float(fx.LEVEL_DB["buy"]) + linear_to_db(0.5))) < 0.01,
		"Settings snd_shop_buy 50%% lowers the buy cue (%.2f dB)" % (pp.volume_db if pp != null else 999.0))
	settings.set_value("snd_shop_buy", 1.0)
	var tick_before := int(fx.plays.get("tick", 0))
	var buy_before := int(fx.plays.get("buy", 0))

	# --- purchase: coins fly, slip rolls 155 -> 65, stamp burst ---
	shop._try_buy(0)
	await _wait(0.36)
	check(shop.coins == 65 and bool(shop.offers[0].sold), "buying Arco-Íris spends 90 (155 -> 65) and marks it sold")
	check(int(fx.plays.get("buy", 0)) == buy_before + 1, "purchase plays the buy cue once")
	check(fx._roll_active and fx._roll_from == 155.0 and fx._roll_to == 65, "receipt slip roll runs from 155 to 65")
	check(fx._shown_coins < 155.0 and fx._shown_coins > 65.0, "rolling balance is mid-way (%.1f)" % fx._shown_coins)
	check(fx._coins_fly.size() >= 3 or int(fx.plays.get("tick", 0)) > tick_before, "coins are in flight from the price seal to the tally")
	check(fx._coins_fly.size() > 0 and (fx._coins_fly[0]["from"] as Vector2).distance_to(Vector2(c0.x - 3.0, c0.y + 226.0 - 15.0)) < 1.5,
		"coin flight starts at the card's price seal (%s)" % str(fx._coins_fly[0]["from"] if fx._coins_fly.size() > 0 else Vector2.ZERO))
	check((fx._coins_fly[0]["to"] as Vector2).is_equal_approx(fx.TALLY_COIN), "coin flight ends at the header tally")
	check(fx._sel_target == -1 or float(fx._sel_anim[0]) < 0.5, "sold card leaves selection")
	check(fx._sheens.size() >= 1, "sold card gets its light sweep")
	check(fx._slip_gold_box != null, "golden settle slip style exists")
	await _wait(0.85)
	check(not fx._roll_active and absf(fx._shown_coins - 65.0) < 0.01, "roll lands on 65")
	check(int(fx.plays.get("tick", 0)) == tick_before + 5, "five landing ticks for a 90-coin price (%d)" % (int(fx.plays.get("tick", 0)) - tick_before))
	check(fx._coins_fly.is_empty() and fx._pending_stamps.is_empty(), "flight and stamp burst finish cleanly")
	check(fx._dots.is_empty() or fx._clock > 0.0, "stamp burst dots spawned and expire")
	await _wait(0.4)
	check(fx._dots.is_empty() and fx._rings.is_empty(), "transient dots and rings are cleaned up")
	check(fx._sheens.is_empty(), "sold-card light sweep expires")

	# --- insufficient balance on a card (Golpe do Ferreiro 85 > 65) ---
	shop.hover_card = 1
	await _wait(0.4)
	check(fx._sel_target == 1 and int(fx.plays.get("select", 0)) == 2, "hovering card 1 ticks once more")
	var deny_before := int(fx.plays.get("deny", 0))
	shop._try_buy(1)
	await _wait(0.16)
	check(shop.coins == 65 and fx._deny != null and String(fx._deny["kind"]) == "card" and int(fx._deny["i"]) == 1,
		"refused purchase: no coins spent, deny seal on card 1")
	check(int(fx.plays.get("deny", 0)) == deny_before + 1, "refusal plays the deny cue once")
	check(shop.toast.begins_with("Faltam 20 moedas"), "ShopUi still shows its toast (%s)" % shop.toast)
	await _wait(0.2)
	check(int(fx.plays.get("deny", 0)) == deny_before + 1, "holding the pointer does not repeat the deny cue")
	await _wait(0.5)
	check(fx._deny == null, "deny effect expires")

	# --- reroll success: 2 coins, 65 -> 25, new offers ---
	shop.hover_card = -1
	await _frames(3)
	var reroll_before := int(fx.plays.get("reroll", 0))
	tick_before = int(fx.plays.get("tick", 0))
	shop._try_reroll()
	await _frames(2)
	check(shop.coins == 25 and fx._roll_active and fx._roll_to == 25, "reroll spends 40 (65 -> 25) and starts a roll")
	check(int(fx.plays.get("reroll", 0)) == reroll_before + 1, "reroll plays the reroll cue once")
	check(fx._coins_fly.size() == 2 and (fx._coins_fly[0]["from"] as Vector2).is_equal_approx(fx.REROLL_COIN),
		"reroll sends 2 coins from the reroll cost to the tally")
	check(fx._reroll_t0 > 0.0 and fx._reroll_t0 <= fx._clock, "reroll starts the papyrus scroll roll-up over the slots")
	await _wait(0.95)
	check(not fx._roll_active and absf(fx._shown_coins - 25.0) < 0.01, "reroll roll lands on 25")
	check(int(fx.plays.get("tick", 0)) == tick_before + 2, "two landing ticks for the reroll cost")

	# --- insufficient reroll (25 < 40) ---
	deny_before = int(fx.plays.get("deny", 0))
	shop._try_reroll()
	await _wait(0.16)
	check(fx._deny != null and String(fx._deny["kind"]) == "reroll" and int(fx._deny["i"]) == -1,
		"insufficient reroll shows the deny effect on the reroll cost")
	check(int(fx.plays.get("deny", 0)) == deny_before + 1 and shop.coins == 25, "reroll refusal plays deny and spends nothing")
	await _wait(0.7)

	# --- exit interception + curtain before close ---
	check(fx._is_exit_click(shop.close_click_pos()) and not fx._is_exit_click(shop.card_center(0)),
		"SAIR is an exit click; cards are not")
	shop.hover_card = -1
	await _frames(2)
	var exit_before := int(fx.plays.get("exit", 0))
	fx.request_exit()
	await _frames(1)
	check(fx._exiting and shop.state == "shop" and closed_n[0] == 0, "exit request covers first; shop stays open under the curtain")
	await _wait(0.16)
	check(shop.state == "shop" and closed_n[0] == 0, "still open mid-cover")
	await _wait(0.22)
	check(shop.state == "closed" and closed_n[0] == 1, "shop closes exactly once when the curtain is solid")
	check(fx._veil_mode == "exit_uncover" and fx._veil.visible, "curtain unveils the board after closing")
	check(int(fx.plays.get("exit", 0)) == exit_before + 1, "exit cue plays once")
	check(not fx._focus.visible, "focus veil is hidden during exit")
	await _wait(0.55)
	check(fx._exit_done and not fx._exiting and fx._veil_mode == "" and not fx._veil.visible,
		"exit completes: curtain hidden, board revealed")
	check(closed_n[0] == 1, "no second closed signal")
	fx.request_exit()
	await _frames(2)
	check(closed_n[0] == 1, "a second exit request after closing is ignored")

	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
