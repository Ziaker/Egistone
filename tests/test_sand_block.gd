extends SceneTree
## Negative sand block tests (creator, 2026-12-19; matching corrected by the creator on 2026-12-20: sand blocks
## match with their own symbol like normal blocks). Swappable, wears one step per player swap and crumbles on the
## third swap, crumbles when a falling block lands on it, falls under gravity, is destroyed by powers, and relic
## cards no longer summon blocks. Run:
## godot --headless --path . -s res://tests/test_sand_block.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
const DataScript = preload("res://scripts/data.gd")
const ShopScript = preload("res://scripts/ui/shop_catalog.gd")
const DT := 1.0 / 60.0

var fails := 0
var passes := 0


func check(cond: bool, msg: String) -> void:
	if cond:
		passes += 1
		print("ok   ", msg)
	else:
		fails += 1
		print("FAIL ", msg)


func make():
	var b = BoardScript.new()
	b.rng.seed = 7
	b._empty_grid()
	b.rise_speed = 0.0
	return b


func run_for(b, secs: float) -> void:
	var t := 0.0
	while t < secs:
		b.step(DT)
		t += DT


func place(b, r: int, c: int, t: int):
	var blk = b.new_block(t)
	b.grid[r][c] = blk
	return blk


func place_sand(b, r: int, c: int, t: int = 0):
	var s = b.new_block(t)
	s.sp = "sand"
	b.grid[r][c] = s
	return s


func fill_no_match(b, from_row: int) -> void:
	for r in range(from_row, b.ROWS):
		for c in b.COLS:
			place(b, r, c, (r + 2 * c) % 5)


func _init() -> void:
	# autoloads are ready on the first frame
	process_frame.connect(_run, CONNECT_ONE_SHOT)


func _run() -> void:
	test_matches()
	test_swap_wear_and_crumble()
	test_falling_block_crushes_sand()
	test_falls_under_gravity()
	test_power_destroys()
	test_drop_and_negative_cells()
	test_mummy_rules()
	test_relics_no_longer_spawn_blocks()
	test_shop_cards_untouched()
	test_resume_keeps_moves()
	test_sand_wave_and_hud_texts()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func test_matches() -> void:
	var b = make()
	# Sand blocks match with their own symbol: 3 in a row.
	place_sand(b, 11, 0, 1)
	place_sand(b, 11, 1, 1)
	place_sand(b, 11, 2, 1)
	var m: Dictionary = b.find_matches()
	check(m.size() == 3 and m.has(Vector2i(0, 11)) and m.has(Vector2i(1, 11)) and m.has(Vector2i(2, 11)),
		"sand: a line of 3 sand blocks of the same symbol matches")
	# Sand in the middle of two equal symbols completes the line (like a normal block of that symbol).
	b._empty_grid()
	place(b, 11, 0, 3)
	place_sand(b, 11, 1, 3)
	place(b, 11, 2, 3)
	m = b.find_matches()
	check(m.size() == 3 and m.has(Vector2i(0, 11)) and m.has(Vector2i(1, 11)) and m.has(Vector2i(2, 11)),
		"sand: Ankh + sand Ankh + Ankh forms a 3-line")
	# A sand block of another symbol does not complete the line.
	b._empty_grid()
	place(b, 11, 0, 3)
	place_sand(b, 11, 1, 4)
	place(b, 11, 2, 3)
	check(b.find_matches().is_empty(), "sand: a sand block of another symbol does not complete the line")
	# A wildcard between a normal block and a sand block of the same symbol resolves the trio.
	b._empty_grid()
	place(b, 11, 0, 2)
	var w = b.new_block(0)
	w.sp = "wild"
	b.grid[11][1] = w
	place_sand(b, 11, 2, 2)
	b._resolve_wildcards()
	check(w.sp == "" and w.t == 2 and b.find_matches().size() == 3,
		"sand: a wildcard completes normal + sand of the same symbol")
	b.free()
	# A sand match really clears and emits sand_crumbled('match') for the sand blocks.
	var b2 = make()
	var cleared := [0]
	var crumbled := []
	b2.blocks_cleared.connect(func(n, _l, _p, _c, _s): cleared[0] = n)
	b2.sand_crumbled.connect(func(cells, reason): crumbled.append([cells, reason]))
	place_sand(b2, 11, 0, 0)
	place(b2, 11, 1, 0)
	place(b2, 11, 2, 0)
	run_for(b2, 1.2)
	check(cleared[0] == 3, "sand: the matched line (sand + 2 normal) clears as a 3-match (%d)" % cleared[0])
	check(b2.sand_count() == 0, "sand: the matched sand block is removed")
	check(crumbled.size() == 1 and String(crumbled[0][1]) == "match" and (crumbled[0][0] as Array).size() == 1,
		"sand: matched sand emits sand_crumbled('match')")
	b2.free()


func test_swap_wear_and_crumble() -> void:
	var b = make()
	fill_no_match(b, 8)
	# Put the sand block on the bottom row with a neighbour to swap with; keep the rest match-free.
	var sand = place_sand(b, 11, 2, 4)
	place(b, 11, 3, 1)
	var worn := []
	var crumbled := []
	b.sand_worn.connect(func(cell, moves): worn.append([cell, moves]))
	b.sand_crumbled.connect(func(cells, reason): crumbled.append([cells, reason]))
	# Move 1: swap right
	check(b.try_swap(11, 2), "sand: first swap accepted (sand is swappable)")
	check(int(sand.sand_moves) == 1, "sand: first swap wears it to move 1")
	check(worn.size() == 1 and worn[0][1] == 1, "sand: sand_worn emitted with move 1")
	run_for(b, 0.2)
	check(b.grid[11][3] == sand and crumbled.is_empty(), "sand: survives the first swap")
	# Move 2: swap back left
	check(b.try_swap(11, 2), "sand: second swap accepted")
	run_for(b, 0.2)
	check(b.grid[11][2] == sand and int(sand.sand_moves) == 2 and crumbled.is_empty(), "sand: survives the second swap")
	# Move 3: swap right again -> crumbles when the swap settles
	check(b.try_swap(11, 2), "sand: third swap accepted")
	check(int(sand.sand_moves) == 3, "sand: third swap wears it to move 3")
	run_for(b, 0.2)
	check(b.grid[11][3] != sand and b.sand_count() == 0, "sand: crumbles after the third swap")
	check(crumbled.size() == 1 and String(crumbled[0][1]) == "moves", "sand: sand_crumbled('moves') emitted on the third swap")
	b.free()

	# Blocks above a crumbled sand block fall into the gap and are flagged for a chain.
	var b2 = make()
	fill_no_match(b2, 9)
	var s2 = place_sand(b2, 11, 0, 2)
	var above = b2.new_block(4)
	b2.grid[10][1] = above
	b2.try_swap(11, 0)
	run_for(b2, 0.2)
	b2.try_swap(11, 0)
	run_for(b2, 0.2)
	b2.try_swap(11, 0)
	run_for(b2, 0.2)
	check(b2.grid[11][1] != s2, "sand: third swap removed the block from its cell")
	check(above.chain, "sand: block above a crumbled sand block is flagged to chain when it falls")
	run_for(b2, 0.5)
	check(b2.grid[11][1] == above, "sand: block above falls into the gap left by the sand block")
	b2.free()


func test_falling_block_crushes_sand() -> void:
	var b = make()
	# Column 0: sand at row 11, gap at row 10, falling block at row 9 (no support until it lands on the sand).
	fill_no_match(b, 8)
	b._empty_grid()
	for c in b.COLS:
		for r in range(6, 12):
			place(b, r, c, (r + 2 * c) % 5)
	place_sand(b, 11, 2, 0)
	b.grid[10][2] = null
	var faller = b.new_block(3)
	b.grid[9][2] = faller
	# make sure the grid has no accidental match once the block falls
	var crumbled := []
	b.sand_crumbled.connect(func(cells, reason): crumbled.append([cells, reason]))
	run_for(b, 0.6)
	check(b.sand_count() == 0, "sand: a block falling onto it crushes it")
	check(crumbled.size() >= 1 and String(crumbled[0][1]) == "fall", "sand: sand_crumbled('fall') emitted")
	check(b.grid[11][2] == faller, "sand: the falling block drops into the sand block's cell")
	b.free()


func test_falls_under_gravity() -> void:
	var b = make()
	var sand = place_sand(b, 9, 4, 0)
	run_for(b, 0.5)
	check(b.grid[11][4] == sand, "sand: falls under gravity like a normal block (old sticky rule removed)")
	# Dropped sand blocks enter from above with negative fy and settle on the stack.
	var b2 = make()
	fill_no_match(b2, 8)
	var made: int = b2.drop_sand(3)
	check(made == 3 and b2.sand_count() == 3, "sand: drop_sand(3) creates 3 sand blocks")
	var entering := true
	for r in b2.ROWS:
		for c in b2.COLS:
			var blk = b2.grid[r][c]
			if blk != null and blk.sp == "sand":
				if blk.fy >= 0.0 or blk.s != b2.S.IDLE or absf(blk.fy - (-b2.CELL * float(r + 2))) > 0.01:
					entering = false
	check(entering, "sand: dropped blocks start above the well with fy = -CELL * (r + 2)")
	run_for(b2, 1.2)
	check(b2.sand_count() == 3, "sand: dropped blocks settle on top of the stack")
	b2.free()


func test_power_destroys() -> void:
	var b = make()
	fill_no_match(b, 8)
	var sand = place_sand(b, 11, 2, 0)
	var crumbled := []
	b.sand_crumbled.connect(func(cells, reason): crumbled.append([cells, reason]))
	var n: int = b.destroy_cells([Vector2i(2, 11)])
	check(n == 1, "sand: destroy_cells accepts an idle sand block")
	run_for(b, 1.0)
	check(b.sand_count() == 0, "sand: destroyed by a power")
	check(crumbled.size() >= 1 and String(crumbled[0][1]) == "power", "sand: sand_crumbled('power') emitted")
	b.free()


func test_drop_and_negative_cells() -> void:
	var b = make()
	fill_no_match(b, 8)
	place_sand(b, 7, 1, 0)
	place_sand(b, 7, 3, 0)
	var neg: Array = b.negative_cells()
	check(neg.has(Vector2i(1, 7)) and neg.has(Vector2i(3, 7)), "sand: listed in negative_cells for Anubis Lv.3")
	check(not b.can_mummy_target(Vector2i(1, 7)), "sand: Múmia Viajante cannot pick a sand block")
	check(b.make_walk_mummy(Vector2i(1, 7), true), "sand: white universal mummy can convert a sand block at Lv.3")
	b.free()


func test_mummy_rules() -> void:
	var b = make()
	fill_no_match(b, 8)
	var sand = place_sand(b, 11, 1, 0)
	check(not b._mummy_partner_ok(sand), "sand: red mummy never swaps with a sand block")
	var m = b.new_block(0)
	m.sp = "mummy"
	check(not b._mummy_partner_ok(m), "mummy: still not a partner")
	b.free()
	# find_matchable_cells (Divine Light hint) now includes sand blocks when swapping one closes a match.
	var b2 = make()
	b2._empty_grid()
	place_sand(b2, 11, 0, 0)
	place(b2, 11, 1, 1)
	place(b2, 11, 2, 0)
	place(b2, 11, 3, 0)
	var cells: Array = b2.find_matchable_cells()
	check(Vector2i(0, 11) in cells, "sand: the sand block is offered as a matchable cell when swapping it closes a match")
	b2.free()


func test_relics_no_longer_spawn_blocks() -> void:
	var data = root.get_node("Data")
	for id in ["hourglass", "papyrus_scroll", "golden_scarab"]:
		var r: Dictionary = data.relic(id)
		check(not r.has("spawn"), "relic %s no longer summons blocks" % id)
	check(data.relic("hourglass").mods.has("rise_mult"), "hourglass keeps its 10% slower rise")
	check(data.relic("papyrus_scroll").mods.has("chain_mult"), "papyrus scroll keeps its chain bonus")
	check(data.relic("golden_scarab").mods.has("coin_mult"), "golden scarab keeps its gold bonus")
	var loc = root.get_node("Locale")
	for id in ["HOURGLASS", "PAPYRUS_SCROLL", "GOLDEN_SCARAB"]:
		var en: String = loc.text_in("en", "RELIC_%s_DESC" % id)
		var pt: String = loc.text_in("pt_BR", "RELIC_%s_DESC" % id)
		check(not en.contains("Creates") and not en.contains("tiles"), "en %s description has no summon clause (%s)" % [id, en])
		check(not pt.to_lower().contains("cria"), "pt %s description has no summon clause (%s)" % [id, pt])


func test_shop_cards_untouched() -> void:
	var shop = ShopScript
	var ids := []
	for c in shop.CARDS:
		ids.append(c.id)
	for id in ["rainbow", "eclipse", "vessel", "ink"]:
		check(id in ids, "shop card %s still exists" % id)
	check(shop.card("rainbow").desc.contains("coringa"), "shop rainbow card still summons its wild block")
	check(shop.card("eclipse").desc.contains("tempo para"), "shop eclipse card untouched")
	check(shop.card("ink").desc.contains("troca"), "shop ink card untouched")


func test_sand_wave_and_hud_texts() -> void:
	var data = root.get_node("Data")
	check(not data.sand_wave_active(1, 10.0) and not data.sand_wave_active(1, 999.0), "sand wave: never active at phase 1 (no time bypass)")
	check(data.sand_wave_active(2, 0.0) and data.sand_wave_active(3, 0.0), "sand wave: active from phase 2")
	check(is_equal_approx(data.SAND_FIRST_TIMER, 30.0) and is_equal_approx(data.SAND_FIRST_INTERVAL, 32.0) and data.SAND_FIRST_COUNT == 1,
		"sand wave: first timer 30 s, first interval 32 s, first count 1")
	check(is_equal_approx(data.sand_interval_for_phase(2), 32.0) and is_equal_approx(data.sand_interval_for_phase(5), 32.0)
		and is_equal_approx(data.sand_interval_for_phase(12), 32.0) and is_equal_approx(data.sand_interval_for_phase(30), 32.0),
		"sand wave: interval is constant (32 s) — steady and normal")
	# Random 1-5 per wave; 5 has chance 10% + 2% per phase (capped at 60%); 1-4 share the rest.
	check(is_equal_approx(data.sand_five_chance(2), 0.14) and is_equal_approx(data.sand_five_chance(5), 0.20)
		and is_equal_approx(data.sand_five_chance(10), 0.30) and is_equal_approx(data.sand_five_chance(40), 0.60),
		"sand wave: chance of 5 is 10%% + 2%% per phase (14%% at phase 2, 30%% at 10, capped at 60%%)")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261220
	var samples := 6000
	for ph in [2, 5, 10]:
		var cnt := {1: 0, 2: 0, 3: 0, 4: 0, 5: 0}
		var ok_range := true
		for i in samples:
			var c: int = data.sand_roll_count(ph, rng)
			if c < 1 or c > 5:
				ok_range = false
			else:
				cnt[c] += 1
		check(ok_range, "sand wave: roll at phase %d always lands in 1..5" % ph)
		var f5 := float(cnt[5]) / float(samples)
		var expect: float = data.sand_five_chance(ph)
		check(absf(f5 - expect) < 0.03, "sand wave: phase %d rolls 5 about %.0f%% of the time (got %.1f%%)" % [ph, expect * 100.0, f5 * 100.0])
		check(cnt[1] > cnt[4] and cnt[2] > cnt[4], "sand wave: phase %d rolls 1 and 2 more often than 4" % ph)
	check(data.sand_count_for_phase(2) >= 1 and data.sand_count_for_phase(2) <= 5, "sand wave: sand_count_for_phase returns 1..5")
	var loc = root.get_node("Locale")
	var en: String = loc.text_in("en", "BANNER_SAND_ATTACK")
	var pt: String = loc.text_in("pt_BR", "BANNER_SAND_ATTACK")
	check(en == "SAND FALLING!" and pt == "AREIA CAINDO!", "sand banner text in en and pt_BR (%s / %s)" % [en, pt])
	for n in ["paper", "shadow", "halo_0", "halo_1", "halo_2"]:
		check(ResourceLoader.exists("res://assets/ui/hud_b/sand_%s.png" % n), "sand HUD texture sand_%s.png exists" % n)
	# The sand card uses burnt yellow; the glyph dictionary has the sand sign (16) with strokes and dots.
	check(FileAccess.file_exists("res://assets/ui/hud_b/sand_paper.png.import"), "sand HUD textures are imported")
	var src := FileAccess.get_file_as_string("res://scripts/game_3d.gd")
	check(src.contains("Color(\"be8226\")") and src.contains("_draw_sand_forecast"), "sand forecast card is matte burnt yellow (#be8226)")
	check(src.contains("slab.self_modulate = Color(0.72, 0.50, 0.15)") and src.contains("\"sandwave\""), "sand banner is matte burnt yellow")
	check(src.contains("_draw_sand_banner") and src.contains("if kind != \"sandwave\":") and src.contains("StoneUi.sheen(slab, 0.08, 3.0)"),
		"sand banner has the sand-filter overlay and skips the sheen (no shine)")
	check(src.contains("_sfx(\"sand_wear\"") and src.contains("_sfx(\"sand_crumble\""), "sand block plays sand_wear and sand_crumble")
	for wav in ["sand_wear.wav", "sand_crumble.wav"]:
		check(FileAccess.file_exists("res://assets/audio/duat/" + wav), "sand SFX %s exists in assets/audio/duat" % wav)
		check(ResourceLoader.exists("res://assets/audio/duat/" + wav), "sand SFX %s is imported" % wav)
	var SM = load("res://scripts/sound_mix.gd")
	check(SM.sfx_channel("sand_wear") == "swap" and SM.sfx_channel("sand_crumble") == "shatter", "sand SFX mapped to sound channels")
	# option B "Ampulheta" (chosen): the shipped WAVs are the option B bytes
	check(FileAccess.get_file_as_bytes("res://assets/audio/duat/sand_wear.wav").size() == FileAccess.get_file_as_bytes("res://docs/art-previews/areia-som-3-opcoes-2026-12-19/audio/b_wear.wav").size(), "sand_wear.wav is option B wear")
	check(FileAccess.get_file_as_bytes("res://assets/audio/duat/sand_crumble.wav").size() == FileAccess.get_file_as_bytes("res://docs/art-previews/areia-som-3-opcoes-2026-12-19/audio/b_crumble.wav").size(), "sand_crumble.wav is option B crumble")


func test_resume_keeps_moves() -> void:
	var RunState = load("res://scripts/run_state.gd")
	var b = make()
	var sand = place_sand(b, 11, 2, 4)
	sand.sand_moves = 2
	var d: Dictionary = RunState._block_to_dict(sand)
	check(int(d.get("sand_moves", -1)) == 2, "resume: sand_moves serialized")
	var nb = RunState._block_from_dict(b, d)
	check(String(nb.sp) == "sand" and int(nb.sand_moves) == 2, "resume: sand block restores sp and sand_moves")
	b.free()
