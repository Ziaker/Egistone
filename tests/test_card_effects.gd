extends SceneTree
## The cards of 2026-12-26 inside a run (scripts/modes/card_effects.gd, docs/decisions.md §60).
## Run: python tools/debug/dbg.py test test_card_effects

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
	var g = _game()
	_test_tithe(g)
	_test_corner(g)
	_test_hat(g)
	_test_kyphi(g)
	_test_waves(g)
	_test_pyramid(g)
	_test_brush(g)
	_test_net(g)
	_test_neith(g)
	_test_phase_cards(g)
	g.free()
	await process_frame
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _test_tithe(g) -> void:
	for n in [1, 2, 3]:
		var ids: Array = []
		for i in range(n):
			ids.append("sequence_tithe")
		give(g, ids)
		g.run_coins = 0
		g.seq_level = 0
		g.board.last_clear_from_move = true
		g.board.last_clear_same_move = false
		var target: int = 10 - 2 * n
		for step in range(1, target):
			g._on_cleared(3, 1, false, Vector2(200, 400), 0)
			g.board.last_clear_from_move = true
			g.board.last_clear_same_move = false
		check(g.run_coins == 0, "%d tithe: no pay before level %d" % [n, target])
		check(g.seq_level == target - 1, "%d tithe: level %d before threshold" % [n, target - 1])
		g._on_cleared(3, 1, false, Vector2(200, 400), 0)
		check(g.seq_level == target, "%d tithe: reaches level %d" % [n, target])
		check(g.run_coins == 15, "%d tithe: pays 15 at level %d" % [n, target])
		g.board.last_clear_from_move = true
		g.board.last_clear_same_move = false
		g._on_cleared(3, 1, false, Vector2(200, 400), 0)
		g.board.last_clear_from_move = true
		g.board.last_clear_same_move = false
		g._on_cleared(3, 1, false, Vector2(200, 400), 0)
		check(g.run_coins == 15, "%d tithe: pays only once per sequence" % n)
		g._end_sequence()
		g.board.last_clear_from_move = true
		g.board.last_clear_same_move = false
		for step in range(target):
			g._on_cleared(3, 1, false, Vector2(200, 400), 0)
			g.board.last_clear_from_move = true
			g.board.last_clear_same_move = false
		check(g.seq_level == target, "%d tithe: new sequence reaches level %d" % [n, target])
		check(g.run_coins == 30, "%d tithe: pays 15 again in new sequence" % n)
	g._end_sequence()
	g.seq_level = 0
	give(g, [])


func _test_corner(g) -> void:
	give(g, ["corner_stone"])
	g.run_coins = 0
	g._end_sequence()
	g.seq_level = 0
	g.seq_timer = 0.0
	g.cards.on_raise()
	check(g.seq_level == 0, "corner: raise at level 0 stays 0")
	g.seq_level = 2
	g.seq_timer = 0.0
	g.cards.on_raise()
	var window: float = g._seq_window()
	check(g.seq_level == 3, "corner: raise from 2 makes 3")
	check(is_equal_approx(g.seq_timer, window), "corner: raise refills seq_timer to the window")
	give(g, ["sequence_tithe", "sequence_tithe", "sequence_tithe", "corner_stone"])
	g.run_coins = 0
	g._end_sequence()
	g.seq_level = 0
	g.board.last_clear_from_move = true
	g.board.last_clear_same_move = false
	for step in range(3):
		g._on_cleared(3, 1, false, Vector2(200, 400), 0)
		g.board.last_clear_from_move = true
		g.board.last_clear_same_move = false
	check(g.seq_level == 3, "corner+tithe: sequence reaches level 3")
	check(g.run_coins == 0, "corner+tithe: no pay at level 3")
	g.seq_timer = 0.0
	g.cards.on_raise()
	check(g.seq_level == 4, "corner+tithe: raise from 3 to 4")
	check(g.run_coins == 15, "corner+tithe: raise to 4 pays 15")
	g._end_sequence()
	g.seq_level = 0
	give(g, [])


func _test_hat(g) -> void:
	for n in [1, 2, 3]:
		var ids: Array = []
		for i in range(n):
			ids.append("nile_hat")
		give(g, ids)
		g._end_sequence()
		g.seq_level = 0
		g.seq_timer = 0.0
		g._spell_was_cast()
		check(g.seq_level == n, "%d hat: cast with no sequence gives level %d" % [n, n])
		check(g.seq_timer > 0.0, "%d hat: cast with no sequence starts seq_timer" % n)
		g.seq_level = 5
		g.seq_timer = g._seq_window()
		g._spell_was_cast()
		check(g.seq_level == 5, "%d hat: cast with level 5 open stays 5" % n)
	g._end_sequence()
	g.seq_level = 0
	give(g, [])


func _test_kyphi(g) -> void:
	g.phase = 6
	g.apep_timer = 10.0
	g.mummy_timer = 1e9
	g.sand_timer = 1e9
	g.seal_timer = 1e9
	g.metal_timer = 1e9
	give(g, ["kyphi_incense", "kyphi_incense", "kyphi_incense"])
	g.seq_level = 2
	g._end_sequence()
	var t_two: float = g.apep_timer
	check(is_equal_approx(t_two, 10.0), "Kyphi: a Sequence of 2 adds no time to the Apep clock")
	g.apep_timer = 10.0
	give(g, ["kyphi_incense"])
	g.seq_level = 3
	g._end_sequence()
	var t_one: float = g.apep_timer
	check(is_equal_approx(t_one, 12.0), "Kyphi: one copy adds 2 s to the Apep clock")
	g.apep_timer = 10.0
	give(g, ["kyphi_incense", "kyphi_incense"])
	g.seq_level = 3
	g._end_sequence()
	var t_two_copies: float = g.apep_timer
	check(is_equal_approx(t_two_copies, 13.0), "Kyphi: two copies add 3 s to the Apep clock")
	g.apep_timer = 10.0
	give(g, ["kyphi_incense", "kyphi_incense", "kyphi_incense"])
	g.seq_level = 3
	g._end_sequence()
	var t_three: float = g.apep_timer
	check(is_equal_approx(t_three, 15.0), "Kyphi: three copies add 5 s to the Apep clock")
	g.seq_level = 0
	give(g, [])

func _test_waves(g) -> void:
	give(g, [])
	var m0: float = g.cards.wave_mult()
	check(is_equal_approx(m0, 1.0), "Banner: no copies keeps the wave clock speed at 1.0")
	give(g, ["wepwawet_banner"])
	var m1: float = g.cards.wave_mult()
	check(is_equal_approx(m1, 1.15), "Banner: one copy multiplies the wave clock speed by 1.15")
	give(g, ["wepwawet_banner", "wepwawet_banner"])
	var m2: float = g.cards.wave_mult()
	check(is_equal_approx(m2, 1.30), "Banner: two copies multiply the wave clock speed by 1.30")
	give(g, ["wepwawet_banner", "wepwawet_banner", "wepwawet_banner"])
	var m3: float = g.cards.wave_mult()
	check(is_equal_approx(m3, 1.45), "Banner: three copies multiply the wave clock speed by 1.45")
	give(g, ["uraeus"])
	var mu: float = g.cards.wave_mult()
	check(is_equal_approx(mu, 0.75), "Uraeus: wave clock speed is 0.75")
	give(g, [])
	var base_charge: float = g.spells.charge_mult
	give(g, ["uraeus"])
	var charged: float = g.spells.charge_mult
	check(is_equal_approx(charged, base_charge * 2.0), "Uraeus: spell charge multiplier is doubled")
	give(g, [])
	g.apep_timer = 20.0
	g.mummy_timer = 1e9
	g.sand_timer = 1e9
	g.seal_timer = 1e9
	g.metal_timer = 1e9
	g.ink_timer = 12.0
	g.chameleon_timer = 12.0
	g._take_relic("wepwawet_banner")
	var apep_after: float = g.apep_timer
	check(is_equal_approx(apep_after, 23.0), "Banner: taking it turns a 20 s Apep clock into 23 s")
	var mummy_after: float = g.mummy_timer
	check(is_equal_approx(mummy_after, 1e9), "Banner: taking it leaves a 1e9 mummy clock alone")
	var ink_after: float = g.ink_timer
	check(is_equal_approx(ink_after, 12.0), "Banner: taking it leaves ink_timer unchanged")
	var chameleon_after: float = g.chameleon_timer
	check(is_equal_approx(chameleon_after, 12.0), "Banner: taking it leaves chameleon_timer unchanged")
	give(g, [])
	g.seq_level = 0


func _test_pyramid(g) -> void:
	give(g, [])
	var m0: int = int(g.seq_mult_of(10))
	var s0: int = int(g.seq_mult_of(3))
	check(m0 == 16 and s0 == 4, "pyramid: no copies gives 16 on x10 and 4 on x3")
	give(g, ["prosperity_pyramid"])
	var m1: int = int(g.seq_mult_of(10))
	var s1: int = int(g.seq_mult_of(3))
	check(m1 == 24 and s1 == 4, "pyramid: one copy gives 24 on x10 and 4 on x3")
	give(g, ["prosperity_pyramid", "prosperity_pyramid"])
	var m2: int = int(g.seq_mult_of(10))
	var s2: int = int(g.seq_mult_of(3))
	check(m2 == 36 and s2 == 4, "pyramid: two copies gives 36 on x10 and 4 on x3")
	give(g, ["prosperity_pyramid", "prosperity_pyramid", "prosperity_pyramid"])
	var m3: int = int(g.seq_mult_of(10))
	var s3: int = int(g.seq_mult_of(3))
	check(m3 == 48 and s3 == 4, "pyramid: three copies gives 48 on x10 and 4 on x3")
	var usable: bool = g._relic_usable("prosperity_pyramid")
	check(not usable, "pyramid: the fourth copy is not offered")
	give(g, [])
	g.seq_level = 0


func _test_brush(g) -> void:
	give(g, ["scribe_brush"])
	var before: int = int(g.run_coins)
	g._award_drawing_grade("perfect", at, false)
	var paid: int = int(g.run_coins) - before
	check(paid == 50, "brush: perfect drawing pays 50 coins")
	var before_good: int = int(g.run_coins)
	g._award_drawing_grade("good", at, false)
	var paid_good: int = int(g.run_coins) - before_good
	check(paid_good == 0, "brush: good drawing pays no coins")
	var ok: bool = g.cards.usable("scribe_brush")
	check(ok, "brush: usable in a ra run")
	give(g, [])
	g.seq_level = 0


func _test_net(g) -> void:
	give(g, ["fishing_net"])
	g.board._empty_grid()
	g.board.grid[11][0] = g.board.new_block(1)
	g.board.grid[11][0].sp = "mummy"
	g.board.grid[11][3] = g.board.new_block(0)
	g.cards.on_match(3, false, at)
	var m3: Dictionary = g.board.grid[11][0]
	var m3_ok: bool = m3.sp == "mummy"
	check(m3_ok, "net: a match of 3 leaves the mummy alone")
	g.cards.on_match(5, true, at)
	var m5: Dictionary = g.board.grid[11][0]
	var m5_ok: bool = m5.sp == "mummy"
	check(m5_ok, "net: a match of 5 from power leaves the mummy alone")
	g.cards.on_match(4, false, at)
	var m4: Dictionary = g.board.grid[11][0]
	var wild_ok: bool = m4.sp == "wild" and bool(m4.coin)
	check(wild_ok, "net: a match of 4 turns the mummy into a wild coin")
	var p: Dictionary = g.board.grid[11][3]
	var plain_ok: bool = p.sp == "" and not bool(p.coin)
	check(plain_ok, "net: the plain block stays plain")
	g.board._empty_grid()
	give(g, [])
	g.seq_level = 0


func _test_neith(g) -> void:
	give(g, [])
	g.board.shield_ready = false
	g._spell_was_cast()
	var off: bool = g.board.shield_ready
	check(not off, "neith: without the card shield_ready stays false")
	give(g, ["shield_of_neith"])
	g.board.shield_ready = false
	g._spell_was_cast()
	var on: bool = g.board.shield_ready
	check(on, "neith: casting a spell sets shield_ready")
	g.board.shield_ready = false
	give(g, [])
	g.seq_level = 0


func _test_phase_cards(g) -> void:
	give(g, [])
	g.board._empty_grid()
	for c in range(6):
		g.board.grid[11][c] = g.board.new_block([0, 1, 2, 0, 1, 2][c])
	g.board.burst_first = false
	g.cards.on_phase()
	var none_coins: int = 0
	for c in range(6):
		var b0: Dictionary = g.board.grid[11][c]
		if b0.sp == "coin":
			none_coins += 1
	var none_ok: bool = none_coins == 0 and not bool(g.board.burst_first)
	check(none_ok, "phase: without scales or barque nothing changes")
	g.board._empty_grid()
	for c in range(6):
		g.board.grid[11][c] = g.board.new_block([0, 1, 2, 0, 1, 2][c])
	g.board.burst_first = false
	give(g, ["merchant_scales", "merchant_scales", "merchant_scales"])
	g.cards.on_phase()
	var coin_count: int = 0
	var plain_left: int = 0
	for c in range(6):
		var b1: Dictionary = g.board.grid[11][c]
		if b1.sp == "coin":
			coin_count += 1
		elif b1.sp == "":
			plain_left += 1
	var scales_ok: bool = coin_count == 3 and plain_left == 3 and not bool(g.board.burst_first)
	check(scales_ok, "phase: three merchant scales turn exactly three blocks into coin")
	give(g, ["night_barque"])
	g.cards.on_phase()
	var burst: bool = g.board.burst_first
	check(burst, "phase: night barque sets burst_first")
	g.board.burst_first = false
	g.board._empty_grid()
	give(g, [])
	g.seq_level = 0
