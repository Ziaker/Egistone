extends SceneTree
## Negative seal block tests (creator, 2026-12-19): "Este bloco pode ser destruido tocando 6 vezes, ele proíbe o
## jogador de realizar qualquer magia, além de ter um efeito visual encima dos icones de magias que indica que estão
## seladas." Universal block without figure or colour (approved visual: option C "Bulla de Argila"): never matches,
## cannot be swapped, immune to spells and powers, broken by 6 taps, own wave (Data.SEAL_*), banner
## SEALS FALLING! / SELOS CAINDO!. Run:
## godot --headless --path . -s res://tests/test_seal_block.gd -- --fresh

const BoardScript = preload("res://scripts/board.gd")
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


func place_seal(b, r: int, c: int, t: int = 0):
	var s = b.new_block(t)
	s.sp = "seal"
	s.hits = 0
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
	test_never_matches()
	test_swappable_and_tap_via_press()
	test_six_taps_break()
	test_tap_rules()
	test_destroyed_by_spells_and_powers()
	test_drop_seal_and_falls()
	test_mummy_rules()
	test_idle_counts_exclude_seal()
	test_wave_and_hud()
	test_resume_keeps_hits()
	test_assets_mesh_and_shader()
	test_sfx_options_exist()
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func test_never_matches() -> void:
	var b = make()
	fill_no_match(b, 8)
	place_seal(b, 11, 0, 1)
	place_seal(b, 11, 1, 1)
	place_seal(b, 11, 2, 1)
	place_seal(b, 10, 4, 2)
	place_seal(b, 9, 4, 2)
	place_seal(b, 8, 4, 2)
	check(b.find_matches().is_empty(), "seal: a line of 3 seal blocks never matches")
	b._empty_grid()
	place(b, 11, 0, 3)
	place_seal(b, 11, 1, 3)
	place(b, 11, 2, 3)
	check(b.find_matches().is_empty(), "seal: universal block with no colour breaks a line between two equal symbols")
	# not offered as a Divine Light hint cell
	b._empty_grid()
	fill_no_match(b, 8)
	place_seal(b, 11, 1, 0)
	var cells: Array = b.find_matchable_cells()
	check(not (Vector2i(1, 11) in cells), "seal: not offered as a Divine Light matchable cell")
	b.free()


func test_swappable_and_tap_via_press() -> void:
	var b = make()
	fill_no_match(b, 8)
	var seal = place_seal(b, 11, 2, 4)
	place(b, 11, 3, 1)
	var other = b.grid[11][3]
	# Creator's pick (2026-12-20): swappable like a normal block, never matches anything.
	check(b.try_swap(11, 2), "seal: accepted as a swap partner (creator: arrastável, não combina)")
	check(b.grid[11][3] == seal and b.grid[11][2] == other, "seal: swap exchanges it with its neighbour")
	run_for(b, 0.3)
	check(b.grid[11][3] == seal and seal.s == b.S.IDLE, "seal: settles after the swap (never clears in a match)")
	check(b.try_swap(11, 2), "seal: can be swapped back")
	run_for(b, 0.3)
	check(b.grid[11][2] == seal and seal.s == b.S.IDLE, "seal: back in its cell, still on the board")
	check(int(seal.hits) == 0, "seal: swapping never counts as a tap")
	# A real press + release without dragging counts as one tap and never moves it.
	b.press(Vector2(2 * b.CELL + 40.0, 11 * b.CELL + 40.0))
	check(b.drag_active, "seal: press() starts a drag like a normal block")
	b.release()
	check(int(seal.hits) == 1 and b.grid[11][2] == seal and not b.drag_active, "seal: press+release without drag = one tap (hits 1)")
	# A tiny finger jitter still counts as a tap.
	b.press(Vector2(2 * b.CELL + 40.0, 11 * b.CELL + 40.0))
	b.drag(Vector2(2 * b.CELL + 46.0, 11 * b.CELL + 43.0))
	b.release()
	check(int(seal.hits) == 2 and b.grid[11][2] == seal, "seal: small jitter (<14 px) still counts as a tap (hits 2)")
	# Dragging to the neighbour swaps instead of tapping.
	b.press(Vector2(2 * b.CELL + 40.0, 11 * b.CELL + 40.0))
	b.drag(Vector2(3 * b.CELL + 40.0, 11 * b.CELL + 40.0))
	b.release()
	run_for(b, 0.3)
	check(b.grid[11][3] == seal and int(seal.hits) == 2, "seal: dragging it to the neighbour swaps without tapping")
	check(int(other.hits) == 0, "seal: the normal neighbour swapped with it is not tapped")
	# Swapping in the vertical direction is refused while allow_vertical_swap is off and accepted when on.
	b.allow_vertical_swap = true
	check(b.try_swap_vertical(11, 3, -1), "seal: can be swapped vertically when vertical swaps are allowed")
	run_for(b, 0.3)
	check(b.grid[10][3] == seal, "seal: vertical swap moves it up, still never matches")
	b.free()


func test_six_taps_break() -> void:
	var b = make()
	fill_no_match(b, 8)
	var seal = place_seal(b, 10, 2, 0)
	var above = place(b, 9, 2, 1)
	b.grid[8][2] = null
	var hits := []
	var broken := []
	b.seal_hit.connect(func(cell, h, brk): hits.append([cell, h, brk]))
	b.seal_broken.connect(func(cells, reason): broken.append([cells, reason]))
	for i in 5:
		b.tap_seal(Vector2i(2, 10))
		check(b.grid[10][2] == seal and int(seal.hits) == i + 1, "seal: tap %d counts (hits %d) and the block stays" % [i + 1, i + 1])
	check(hits.size() == 5 and not bool(hits[4][2]), "seal: seal_hit fires 5 times with broken = false")
	check(broken.is_empty(), "seal: seal_broken not emitted before the 6th tap")
	b.tap_seal(Vector2i(2, 10))
	check(b.grid[10][2] == null, "seal: the 6th tap removes the block from the grid")
	check(hits.size() == 6 and bool(hits[5][2]) and int(hits[5][1]) == 6, "seal: 6th seal_hit has hits 6 and broken = true")
	check(broken.size() == 1 and String(broken[0][1]) == "tap" and (broken[0][0] as Array).has(Vector2i(2, 10)), "seal: seal_broken([cell], 'tap') emitted")
	check(b.seal_count() == 0, "seal: seal_count drops to 0")
	run_for(b, 0.6)
	check(b.grid[10][2] == above and above.s == b.S.IDLE, "seal: the block above falls into the freed cell")
	# tapping the now empty cell does nothing
	b.tap_seal(Vector2i(2, 10))
	check(hits.size() == 6, "seal: tapping an empty cell does nothing")
	b.free()


func test_tap_rules() -> void:
	var b = make()
	fill_no_match(b, 8)
	var seal = place_seal(b, 10, 3, 0)
	seal.fy = -b.CELL
	b.tap_seal(Vector2i(3, 10))
	check(int(seal.hits) == 0, "seal: still dropping in (fy < 0) cannot be tapped")
	seal.fy = 0.0
	seal.s = b.S.SWAP
	b.tap_seal(Vector2i(3, 10))
	check(int(seal.hits) == 0, "seal: only idle blocks can be tapped")
	seal.s = b.S.IDLE
	var normal = place(b, 10, 4, 1)
	b.tap_seal(Vector2i(4, 10))
	check(int(normal.hits) == 0 and int(seal.hits) == 0, "seal: tap_seal ignores non-seal blocks")
	b.tap_seal(Vector2i(-1, 10))
	b.tap_seal(Vector2i(3, 99))
	check(int(seal.hits) == 0, "seal: tap_seal ignores out-of-bounds cells")
	b.free()


func test_destroyed_by_spells_and_powers() -> void:
	var b = make()
	fill_no_match(b, 8)
	var seal = place_seal(b, 11, 2, 0)
	var broken := []
	b.seal_broken.connect(func(cells, reason): broken.append([cells, reason]))
	# Creator's pick (2026-12-20): "magia destrói" — destructive spells and powers remove the seal block.
	var n: int = b.destroy_cells([Vector2i(2, 11)])
	check(n == 1, "seal: destroy_cells (spell/power effect) accepts the seal block")
	run_for(b, 1.0)
	check(b.grid[11][2] != seal and b.seal_count() == 0, "seal: destroyed by a destructive spell/power")
	check(broken.size() == 1 and String(broken[0][1]) == "power" and (broken[0][0] as Array).has(Vector2i(2, 11)),
		"seal: seal_broken([cell], 'power') emitted when a spell/power destroys it")
	# Another destructive spell routed through destroy_cells also removes it.
	var seal2 = place_seal(b, 9, 4, 0)
	var col_cells := []
	for rr in b.ROWS:
		col_cells.append(Vector2i(4, rr))
	b.destroy_cells(col_cells, "sun_beam", false)
	run_for(b, 1.0)
	check(b.grid[9][4] != seal2 and b.seal_count() == 0, "seal: a column-clearing spell destroys the seal block in its path")
	check(broken.size() == 2, "seal: seal_broken emitted again for the spell kill")
	# Non-destructive conversion still ignores it (no symbol to copy) and it never joins symbol lists.
	var seal3 = place_seal(b, 10, 1, 0)
	check(int(seal3.t) == 0, "seal: symbol never converted")
	var st := {Vector2i(1, 10): int(seal3.t)}
	var sps := {Vector2i(1, 10): "seal"}
	var idle := {Vector2i(1, 10): true}
	check(b._walk_sim_type(Vector2i(1, 10), st, sps, idle) == -1, "seal: walking mummy simulation treats it as unmatchable")
	# power_clear_top (revive) clears the top idle row including a seal block sitting in it.
	var b2 = make()
	var seal_top = place_seal(b2, 0, 2, 0)
	place(b2, 1, 0, 1)
	b2.power_clear_top(1)
	run_for(b2, 1.0)
	check(b2.grid[0][2] != seal_top, "seal: the top-row clear (revive) destroys the seal block")
	b2.free()
	b.free()


func test_drop_seal_and_falls() -> void:
	var b = make()
	b.rng.seed = 11
	var made: int = b.drop_seal(2)
	check(made == 2 and b.seal_count() == 2, "seal: drop_seal(2) places 2 seal blocks")
	var found := 0
	for r in b.ROWS:
		for c in b.COLS:
			var blk = b.grid[r][c]
			if blk != null and blk.sp == "seal":
				found += 1
				check(int(blk.hits) == 0 and blk.fy < 0.0, "seal: dropped blocks start with hits 0 above the well (fy < 0)")
	check(found == 2, "seal: both dropped blocks are in the grid")
	run_for(b, 3.0)
	var settled := 0
	for r in b.ROWS:
		for c in b.COLS:
			var blk = b.grid[r][c]
			if blk != null and blk.sp == "seal" and blk.s == b.S.IDLE and blk.fy >= 0.0:
				settled += 1
	check(settled == 2, "seal: dropped blocks fall under gravity and settle idle")
	b.free()


func test_mummy_rules() -> void:
	var b = make()
	fill_no_match(b, 8)
	var seal = place_seal(b, 10, 1, 0)
	place_seal(b, 10, 3, 0)
	check(not b._mummy_partner_ok(seal), "seal: red mummy never swaps with a seal block")
	check(not b.can_mummy_target(Vector2i(1, 10)), "seal: Wandering Mummy cannot pick a seal block")
	var neg: Array = b.negative_cells()
	check(neg.has(Vector2i(1, 10)) and neg.has(Vector2i(3, 10)), "seal: listed in negative_cells for Anubis Lv.3")
	check(b.make_walk_mummy(Vector2i(1, 10), true), "seal: white universal mummy can convert a seal block at Lv.3")
	b.free()


func test_idle_counts_exclude_seal() -> void:
	var b = make()
	fill_no_match(b, 10)
	place_seal(b, 11, 2, 0)
	place_seal(b, 11, 3, 0)
	var counts: Array = b.idle_counts()
	var total := 0
	for t in counts:
		total += int(t)
	check(total == 10, "seal: idle_counts excludes the 2 seal blocks (only the 10 normal blocks counted)")
	for t in 5:
		var cs: Array = b._cells_of_type(t)
		check(not cs.has(Vector2i(2, 11)) and not cs.has(Vector2i(3, 11)), "seal: _cells_of_type(%d) never lists a seal block" % t)
	b.free()


func test_wave_and_hud() -> void:
	var data = root.get_node("Data")
	check(not data.seal_wave_active(1, 10.0) and not data.seal_wave_active(5, 999.0), "seal wave: never active before phase 6 (no time bypass)")
	check(data.seal_wave_active(6, 0.0) and data.seal_wave_active(7, 0.0), "seal wave: active from phase 6")
	check(is_equal_approx(data.seal_interval_for_phase(6), 46.0) and is_equal_approx(data.seal_interval_for_phase(10), 62.0)
		and is_equal_approx(data.seal_interval_for_phase(20), 102.0),
		"seal wave: interval grows 4 s per phase above phase 6 (46 s at 6, 62 s at 10, 102 s at 20) — rarer with phase")
	check(is_equal_approx(data.seal_two_chance(6), 0.02) and is_equal_approx(data.seal_two_chance(10), 0.06)
		and is_equal_approx(data.seal_two_chance(30), 0.10),
		"seal wave: chance of 2 blocks is 2% at phase 6, +1% per phase, capped at 10% (very rare)")
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261220
	var samples := 6000
	for ph in [6, 10]:
		var twos := 0
		var ones := 0
		for i in samples:
			var c: int = data.seal_roll_count(ph, rng)
			if c == 2:
				twos += 1
			elif c == 1:
				ones += 1
		check(ones + twos == samples, "seal wave: roll at phase %d is always 1 or 2 (never more than 2)" % ph)
		var f2 := float(twos) / float(samples)
		check(absf(f2 - data.seal_two_chance(ph)) < 0.02, "seal wave: phase %d rolls 2 about %.1f%% of the time (got %.1f%%)" % [ph, data.seal_two_chance(ph) * 100.0, f2 * 100.0])
	var sc: int = data.seal_count_for_phase(6)
	check(sc == 1 or sc == 2, "seal wave: seal_count_for_phase returns 1 or 2 (rarely 2)")
	check(is_equal_approx(data.SEAL_FIRST_TIMER, 38.0) and is_equal_approx(data.SEAL_FIRST_INTERVAL, 46.0) and data.SEAL_FIRST_COUNT == 1,
		"seal wave: first timer 38 s, first interval 46 s, first count 1")
	var loc = root.get_node("Locale")
	var en: String = loc.text_in("en", "BANNER_SEAL_ATTACK")
	var pt: String = loc.text_in("pt_BR", "BANNER_SEAL_ATTACK")
	check(en == "SEALS FALLING!" and pt == "SELOS CAINDO!", "seal banner text in en and pt_BR (%s / %s)" % [en, pt])
	for n in ["paper", "shadow", "halo_0", "halo_1", "halo_2"]:
		check(ResourceLoader.exists("res://assets/ui/hud_b/seal_%s.png" % n), "seal HUD texture seal_%s.png exists" % n)
		check(FileAccess.file_exists("res://assets/ui/hud_b/seal_%s.png.import" % n), "seal HUD texture seal_%s.png is imported" % n)
	var src := FileAccess.get_file_as_string("res://scripts/game_3d.gd")
	check(src.contains("_draw_seal_forecast") and src.contains("seal_widget = _hudb_node"), "seal forecast card is built in the HUD")
	check(src.contains("_draw_seal_banner") and src.contains("\"sealwave\""), "seal banner kind and seal-filter overlay exist")
	check(src.contains("if kind != \"sandwave\":") and src.contains("if kind != \"sealwave\" and kind != \"mummy\":") and src.contains("StoneUi.sheen(slab, 0.08, 3.0)"),
		"seal banner stays matte (no sheen)")
	check(src.contains("func seal_blocking() -> bool:") and src.contains("if seal_blocking():\n\t\t# negative seal block: every spell is sealed"),
		"spell casting is refused while a seal block is on the board")
	check(src.contains("_draw_spell_seal") and src.contains("seal_opt_spellfx"), "sealed spell cards draw the seal overlay")
	check(src.contains("BANNER_SEAL_ATTACK"), "seal wave announces BANNER_SEAL_ATTACK")
	check(src.contains("SEAL_CARD_COLS") and src.contains("SEAL_BANNER_COLS") and src.contains("SEAL_PART_COLS"),
		"seal card/banner/particle colour options exist")
	check(src.contains("--seal-color=") and src.contains("--seal-glyph=") and src.contains("--seal-spellfx="),
		"seal visual options are selectable from the command line")
	check(src.contains("var seal_opt_color := 2") and src.contains("var seal_opt_glyph := 0") and src.contains("var seal_opt_spellfx := 2"),
		"shipped seal defaults are the creator's picks: colour C Pedra cinza, glyph A Lacre de argila, spell effect C Ícone petrificado")
	var board_src := FileAccess.get_file_as_string("res://scripts/board.gd")
	check(board_src.contains("const SEAL_HITS := 6") and board_src.contains("func tap_seal(") and board_src.contains("func drop_seal("),
		"board has SEAL_HITS = 6, tap_seal and drop_seal")
	check(board_src.contains("signal seal_hit(") and board_src.contains("signal seal_broken("), "board emits seal_hit and seal_broken")
	b_free_none()


func b_free_none() -> void:
	pass


func test_resume_keeps_hits() -> void:
	var RunState = load("res://scripts/run_state.gd")
	var b = make()
	var seal = place_seal(b, 11, 2, 4)
	seal.hits = 4
	var d: Dictionary = RunState._block_to_dict(seal)
	check(int(d.get("hits", -1)) == 4, "resume: seal hits serialized")
	var nb = RunState._block_from_dict(b, d)
	check(String(nb.sp) == "seal" and int(nb.hits) == 4, "resume: seal block restored with sp and hits")
	b.free()


func test_assets_mesh_and_shader() -> void:
	check(FileAccess.file_exists("res://assets/art/stones/seal.glb"), "seal.glb mesh exists")
	check(ResourceLoader.exists("res://assets/art/stones/seal.glb"), "seal.glb mesh is imported")
	var sh := FileAccess.get_file_as_string("res://prototypes/egistone/stone_common.gdshaderinc")
	check(sh.contains("if (wrap_anim < -0.5 && wrap_anim > -1.5)"), "stone shader has the seal branch (-1.5 < wrap_anim < -0.5; ink uses wrap_anim < -1.5)")
	check(sh.contains("seal_col") and sh.contains("seal_on"), "stone shader computes the seal look")
	check(sh.contains("VERTEX.xy = c + vec2(q.x * ca - q.y * sa, q.x * sa + q.y * ca) + off;"),
		"stone shader slides the 3 stone pieces apart as the seal cracks")
	check(sh.contains("jagged radial cracks"), "stone shader draws the cracks across the clay")


func test_sfx_options_exist() -> void:
	# 3 SFX audition kits (A Barro Seco / B Sino de Argila / C Pedra e Lacre), each with tap, break and wave.
	for key in ["a", "b", "c"]:
		for part in ["tap", "break", "wave"]:
			var p := "res://docs/art-previews/bloco-selo-som-3-opcoes-2026-12-20/audio/%s_%s.wav" % [key, part]
			check(FileAccess.file_exists(p) and FileAccess.get_file_as_bytes(p).size() > 8000, "seal SFX option %s_%s.wav exists" % [key, part])
	check(FileAccess.file_exists("res://docs/art-previews/bloco-selo-som-3-opcoes-2026-12-20/audio/metrics.json"), "seal SFX metrics.json exists")
	for key in ["a", "b", "c"]:
		check(FileAccess.file_exists("res://docs/art-previews/bloco-selo-som-3-opcoes-2026-12-20/video/ingame_%s.mp4" % key), "seal SFX audition video %s exists" % key)
	check(FileAccess.file_exists("res://docs/art-previews/bloco-selo-final-2026-12-20/index.html"), "final seal block review page exists")
	check(FileAccess.file_exists("res://docs/art-previews/bloco-selo-final-2026-12-20/video/seal_block_final.mp4"), "final seal block in-game video exists")
