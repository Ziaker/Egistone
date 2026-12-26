extends SceneTree
## The cards that answer a fall or a boss: Vault of Ptah, Reversed Ankh, Death Mask, and what the run file keeps of all of them.
## Run: python tools/debug/dbg.py test test_card_revives

const at := Vector2(300, 600)      # where a card pays, any place on the board

var passes := 0
var fails := 0
var save


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(100.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _clean() -> void:
	save.clear_all_runs()
	save._reset_fields()


func _game(god := "ra", data := {}, daily := false):
	var g = load("res://scripts/game_3d.gd").new(god, daily, data, "")
	root.add_child(g)
	g.set_process(false)
	g.board.set_process(false)
	if g.intro_active and not g.continue_offer:
		g.skip_intro()
	return g


func give(g, ids: Array) -> void:
	g.relics = ids.duplicate()
	g._recompute_relic_mods()


func _run() -> void:
	await process_frame
	save = root.get_node("Save")
	root.get_node("Locale").apply("pt_BR")
	_clean()
	await _test_vault()
	await process_frame
	await _test_ankh()
	await process_frame
	await _test_mask()
	await process_frame
	await _test_usable()
	await process_frame
	await _test_saving()
	await process_frame
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _pile(g) -> void:
	for r in range(12):
		for c in range(6):
			g.board.grid[r][c] = g.board.new_block((c + r * 2) % 5)

func _button(g, text: String) -> Button:
	if not is_instance_valid(g.results) or g.results.is_queued_for_deletion():
		return null
	for n in g.results.find_children("*", "Button", true, false):
		if n is Button and not n.is_queued_for_deletion() and n.text == text:
			return n
	return null

func _count(g) -> int:
	var total: int = 0
	for r in range(12):
		for c in range(6):
			var b = g.board.grid[r][c]
			if b != null and b.s != g.board.S.CLEAR:
				total += 1
	return total

func _test_vault() -> void:
	var ad_text: String = "Continuar · anúncio"
	var vault_text: String = "Cofre de Ptah · 100 de ouro"
	_clean()
	var g = _game()
	save.shop_coins = 60
	g.run_coins = 50
	g.phase = 3
	g.score = 9000
	g.free_retries = 0
	give(g, ["vault_of_ptah"])
	_pile(g)
	var before: int = _count(g)
	g._on_topped_out()
	var ad: Button = _button(g, ad_text)
	var vault: Button = _button(g, vault_text)
	check(ad != null, "first fall shows the ad button")
	check(vault != null, "first fall shows the vault button")
	check(_button(g, "Encerrar") != null, "first fall shows the quit button")
	check(g.game_over and g.continue_offer, "first fall opens the offer")
	vault.pressed.emit()
	check(not g.game_over and not g.continue_offer, "vault revive closes game over and offer")
	check(g.board.running, "board runs again after vault revive")
	check(save.shop_coins == 10, "vault banks run coins and takes 100 leaving 10")
	check(not ("vault_of_ptah" in g.relics), "vault card leaves the run")
	check(not g.ad_continue_used, "vault revive does not use the ad")
	check(not g.cards.can_vault(), "vault cannot be used again")
	var after: int = _count(g)
	check(after < before, "revive leaves fewer blocks on the board")
	g.free_retries = 0
	_pile(g)
	g._on_topped_out()
	check(_button(g, ad_text) != null and _button(g, vault_text) == null, "second fall offers ad but no vault")
	g.free()
	_clean()
	g = _game()
	save.shop_coins = 99
	g.phase = 3
	g.free_retries = 0
	give(g, ["vault_of_ptah"])
	_pile(g)
	g._on_topped_out()
	check(_button(g, vault_text) == null and _button(g, ad_text) != null, "99 coins keeps ad but no vault")
	g.free()
	_clean()
	g = _game()
	save.shop_coins = 200
	g.phase = 3
	g.free_retries = 0
	g.ad_continue_used = true
	give(g, ["vault_of_ptah"])
	_pile(g)
	g._on_topped_out()
	check(_button(g, vault_text) != null, "used ad shows the vault button")
	check(_button(g, ad_text) == null, "used ad shows no ad button")
	g.free()
	_clean()
	g = _game()
	save.shop_coins = 200
	g.phase = 3
	g.free_retries = 0
	g.ad_continue_used = true
	give(g, [])
	_pile(g)
	g._on_topped_out()
	check(not g.continue_offer and g.game_over, "no ad and no vault leaves no offer")
	check(_button(g, ad_text) == null and _button(g, vault_text) == null, "no offer shows neither button")
	g.free()


func _test_ankh() -> void:
	_clean()
	var journey = load("res://scripts/journey.gd")
	var old_trials: bool = journey.boss_trials
	journey.boss_trials = true
	var g = _game()
	give(g, ["reversed_ankh"])
	var rc: float = g.relic_mods.rise_curse
	check(is_equal_approx(rc, 0.15), "Reversed Ankh: rise_curse mod is 0.15")
	g._start_boss("anubis", 0, 1000)
	check(g.boss != null, "Reversed Ankh: boss fight opens")
	g._boss_defeated()
	check(g.cards.ankh_revives == 1, "Reversed Ankh: boss defeat grants 1 revive")
	g.free_retries = 0; _pile(g)
	var full: int = _count(g)
	g._on_topped_out()
	check(g.game_over == false and g.cards.ankh_revives == 0, "Reversed Ankh: revive keeps run alive and is spent")
	var left: int = _count(g)
	check(left < full, "Reversed Ankh: revive removes blocks")
	_pile(g)
	g._on_topped_out()
	check(g.game_over == true and g.continue_offer == true, "Reversed Ankh: next fall opens the poster")
	g.free()
	journey.boss_trials = old_trials


func _test_mask() -> void:
	_clean()
	var journey = load("res://scripts/journey.gd")
	var old_trials: bool = journey.boss_trials
	journey.boss_trials = true
	var g = _game()
	give(g, ["death_mask"])
	g.phase = 4; g.cards.mask_phase = 4
	check(g._boss_due() == true, "Death Mask: boss due at phase 4 with mask 4")
	g.phase = 5
	check(g._boss_due() == false, "Death Mask: no boss due at phase 5")
	g.phase = 4; g.boss_beaten = 4
	check(g._boss_due() == false, "Death Mask: no boss due after beating phase 4")
	g.phase = 4
	var hits: int = 0
	var hits10: int = 0
	for i in 2000:
		g.cards.mask_phase = 0; g.cards.on_phase()
		if g.cards.mask_phase == 4: hits += 1
		g.phase = 10
		g.cards.mask_phase = 0; g.cards.on_phase()
		if g.cards.mask_phase != 0: hits10 += 1
		g.phase = 4
	check(hits >= 340 and hits <= 460, "Death Mask: phase 4 sets mask 17-23% of the time")
	check(hits10 == 0, "Death Mask: phase 10 never sets mask")
	g.free()
	_clean()
	g = _game()
	give(g, [])
	g._start_boss("anubis", 0, 1000)
	g._boss_defeated()
	var no_bonus: int = g.run_coins
	check(no_bonus == 0, "Death Mask: no bonus coins without the card")
	give(g, ["death_mask"])
	g._start_boss("anubis", 0, 1000)
	g._boss_defeated()
	var bonus: int = g.run_coins
	check(bonus == 150, "Death Mask: boss defeat pays 150 extra coins")
	g.free()
	journey.boss_trials = old_trials


func _test_usable() -> void:
	_clean()
	var de = load("res://scripts/modes/daily_event.gd")
	de.forced_now = int(Time.get_unix_time_from_datetime_dict({"year": 2026, "month": 12, "day": 22, "hour": 13, "minute": 0, "second": 0}))
	var gd = _game("ra", {}, true)
	check(gd.cards.usable("death_mask") == false and gd.cards.usable("reversed_ankh") == false and gd.cards.usable("vault_of_ptah") == false, "Daily: Death Mask, Reversed Ankh and Vault of Ptah not usable")
	gd.free()
	de.forced_now = -1
	_clean()
	var journey = load("res://scripts/journey.gd")
	var old_trials: bool = journey.boss_trials
	journey.boss_trials = true
	var g = _game()
	check(g.cards.usable("death_mask") == true and g.cards.usable("reversed_ankh") == true and g.cards.usable("vault_of_ptah") == true, "Free run: Death Mask, Reversed Ankh and Vault of Ptah usable")
	g.free()
	journey.boss_trials = old_trials


func _test_saving() -> void:
	_clean()
	var g = _game()
	give(g, ["reversed_ankh", "death_mask"])
	g.cards.tithe_paid = true; g.cards.mask_phase = 4; g.cards.ankh_revives = 2
	g.board.shield_ready = true; g.board.burst_first = true
	var c0: Dictionary = g.board.new_block(2); c0.sp = "coin"
	var w0: Dictionary = g.board.new_block(1); w0.sp = "wild"; w0.coin = true
	g.board.grid[11][0] = c0; g.board.grid[11][1] = w0
	var coin: Dictionary = g.board.grid[11][0]; var wild: Dictionary = g.board.grid[11][1]
	var d: Dictionary = load("res://scripts/run_state.gd").serialize(g)
	var g2 = _game("ra", JSON.parse_string(JSON.stringify(d)))
	var t1: bool = g2.cards.tithe_paid; var m1: int = g2.cards.mask_phase; var a1: int = g2.cards.ankh_revives
	check(t1 == true and m1 == 4 and a1 == 2, "Save: tithe_paid, mask_phase and ankh_revives restored")
	var sh: bool = g2.board.shield_ready; var bf: bool = g2.board.burst_first
	check(sh == true and bf == true, "Save: shield_ready and burst_first restored")
	var r1: Array = g.relics; var r2: Array = g2.relics
	check(r1 == r2, "Save: relics restored")
	var c2: Dictionary = g2.board.grid[11][0]; var w2: Dictionary = g2.board.grid[11][1]
	check(c2.t == coin.t and c2.sp == coin.sp and c2.coin == coin.coin, "Save: coin block restored")
	check(w2.t == wild.t and w2.sp == wild.sp and w2.coin == wild.coin, "Save: wild block restored")
	var n1: int = g.cards.rng.randi(); var n2: int = g2.cards.rng.randi()
	check(n1 == n2, "Save: next rng draw matches")
	var nc: Dictionary = d.duplicate(true)
	nc.erase("cards")
	var g3 = _game("ra", JSON.parse_string(JSON.stringify(nc)))
	var a3: int = g3.cards.ankh_revives
	check(a3 == 0, "Save: missing cards key resumes with ankh_revives 0")
	g.free(); g2.free(); g3.free()
