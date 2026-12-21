extends SceneTree
## Background effect showcase (prototype, 2026-12-20): real gameplay with the lab's animated distortion/filter on
## the painted backdrop only (nile_bg), no pillars (3D well pillars + HUD left/right pillars), blocks untouched.
## Stills:
##   godot --path . --resolution 720x1280 -s res://tests/probe_bg_fx_video.gd -- --out=captures/bg_fx --stills
## Movie (60 s gameplay, real entrance included):
##   godot --path . --write-movie <dir>/f.png --fixed-fps 30 -s res://tests/probe_bg_fx_video.gd -- --movie --seconds=58

var game
var out_dir := "captures/bg_fx"
var mode := "stills"
var total_seconds := 58.0
var pillars_mode := "all"
var rng := RandomNumberGenerator.new()
var movie := false
var sand_opt := 0
var sand_only := 0
var ref_only := 0
var ref_still := 0
var sand_mix_ov := -1.0
var sand_alpha_ov := -1.0


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out_dir = a.trim_prefix("--out=")
		elif a == "--movie":
			mode = "movie"
		elif a == "--stills":
			mode = "stills"
		elif a == "--sand-video":
			mode = "sandvideo"
		elif a == "--ref-video":
			mode = "refvideo"
		elif a.begins_with("--sand-opt="):
			sand_opt = int(a.trim_prefix("--sand-opt="))
		elif a.begins_with("--sand-only="):
			sand_only = int(a.trim_prefix("--sand-only="))
		elif a.begins_with("--ref-only="):
			ref_only = int(a.trim_prefix("--ref-only="))
		elif a.begins_with("--ref-still="):
			ref_still = int(a.trim_prefix("--ref-still="))
		elif a.begins_with("--sand-mix="):
			sand_mix_ov = float(a.trim_prefix("--sand-mix="))
		elif a.begins_with("--sand-alpha="):
			sand_alpha_ov = float(a.trim_prefix("--sand-alpha="))
		elif a.begins_with("--seconds="):
			total_seconds = float(a.trim_prefix("--seconds="))
		elif a.begins_with("--pillars="):
			pillars_mode = a.trim_prefix("--pillars=")
		elif a.begins_with("--start-phase="):
			start_phase = int(a.trim_prefix("--start-phase="))
	DirAccess.make_dir_recursive_absolute(out_dir)
	rng.seed = 20261220
	movie = Engine.get_write_movie_path() != ""
	game = load("res://scripts/game_3d.gd").new("ra", false, {}, "")
	root.add_child(game)
	_watchdog.call_deferred()
	_run.call_deferred()


func _watchdog() -> void:
	# ignore_time_scale=false: in movie mode this counts 150 s of game time (4500 frames at 30 fps), not real time
	await create_timer(150.0, true, false, false).timeout
	print("TIMEOUT probe_bg_fx_video")
	quit(2)


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := root.get_texture().get_image()
	img.save_png(out_dir.path_join(name + ".png"))
	print("shot ", name, " ", img.get_size())


func _apply_pillars() -> void:
	if pillars_mode == "none":
		game.set_pillars_visible(true)
		game.set_scenery_visible(true)
	elif pillars_mode == "3d":
		game.set_pillars_visible(true)
		game.set_scenery_visible(false)
	elif pillars_mode == "hud":
		game.set_pillars_visible(true)
		game.left_pillar.visible = false
		game.right_pillar.visible = false
	elif pillars_mode == "scenery":
		game.set_pillars_visible(false)
		game.set_scenery_visible(false)
		game.left_pillar.visible = true
		game.right_pillar.visible = true
	else:
		# bare 3D scenery (no stone pillars, no sand, no well) but the HUD pillars stay: spell cards + raise scroller
		game.set_pillars_visible(true)
		game.set_scenery_visible(false)


func _run() -> void:
	game.enable_bg_fx("coffee", "nilo")
	_apply_pillars()
	if mode == "sandvideo":
		await _run_sand_video()
	elif mode == "refvideo":
		await _run_ref_video()
	elif mode == "movie":
		await _run_movie()
	else:
		game.skip_intro()
		if ref_still > 0:
			await _run_ref_still()
		elif sand_opt > 0:
			await _run_sand_still()
		else:
			await _run_stills()
	print("probe_bg_fx_video done (", mode, ")")
	quit()


## Sand reference still for option 1: 1 = row in front of the dune, 2 = ghost through the dune, 3 = HUD strip.
func _run_ref_still() -> void:
	game.set_bg_fx("coffee", "foto_3")
	game.set_sand_option(1)
	game.set_sand_reference(ref_still)
	game.bg_fx_t = 2.4
	game.bg_fx_mat.set_shader_parameter("t", game.bg_fx_t)
	await _wait(0.35)
	await _shot("ref%d" % ref_still)


## Sand option still: 1 = 3D dune translucent over the photo filter, 2 = sand art as the filter base,
## 3 = sand pattern inside the filter over the photo.
func _run_sand_still() -> void:
	var preset := "coffee"
	var art := "areia" if sand_opt == 2 else "foto_3"
	game.set_bg_fx(preset, art)
	game.set_sand_option(sand_opt)
	if sand_mix_ov >= 0.0:
		game.bg_fx_mat.set_shader_parameter("sand_mix", sand_mix_ov)
	if sand_alpha_ov >= 0.0 and game.sand_front_mat != null:
		game.sand_front_mat.set_shader_parameter("alpha", sand_alpha_ov)
	game.bg_fx_t = 2.4
	game.bg_fx_mat.set_shader_parameter("t", game.bg_fx_t)
	await _wait(0.35)
	await _shot("sand%d_%s" % [sand_opt, art])
	var mf := FileAccess.open(out_dir.path_join("manifest_sand%d.json" % sand_opt), FileAccess.WRITE)
	mf.store_string(JSON.stringify([{"name": "sand%d_%s" % [sand_opt, art], "frame": Engine.get_frames_drawn()}]))
	mf.close()


func _run_stills() -> void:
	var manifest := []
	var combos := [
		["foto1_coffee", "coffee", "foto_1"],
		["foto2_coffee", "coffee", "foto_2"],
		["foto2_swirl", "swirl", "foto_2"],
		["foto3_coffee", "coffee", "foto_3"],
		["foto3_swirl", "swirl", "foto_3"],
		["foto1_swirl", "swirl", "foto_1"],
		["foto2_dither", "dither", "foto_2"],
		["foto1_crt", "crt", "foto_1"],
	]
	for c in combos:
		game.set_bg_fx(c[1], c[2])
		game.bg_fx_t = 2.4
		game.bg_fx_mat.set_shader_parameter("t", game.bg_fx_t)
		await _wait(0.35)
		await _shot("%s_%s" % [pillars_mode, c[0]])
		manifest.append({"name": "%s_%s" % [pillars_mode, c[0]], "frame": Engine.get_frames_drawn()})
	var mf := FileAccess.open(out_dir.path_join("manifest.json"), FileAccess.WRITE)
	mf.store_string(JSON.stringify(manifest))
	mf.close()


# ---------------- auto-player (real swaps on the real board) ----------------

func _cell_ok(r: int, c: int) -> bool:
	var b = game.board.grid[r][c]
	if b == null:
		return true
	if b.s != game.board.S.IDLE:
		return false
	if b.sp == "scale" or b.sp == "mummy":
		return false
	return true


## Temporarily swaps (r,c)<->(r,c+1) and returns the number of matched cells (0 = no match).
func _swap_match_count(r: int, c: int) -> int:
	var a = game.board.grid[r][c]
	var b = game.board.grid[r][c + 1]
	game.board.grid[r][c] = b
	game.board.grid[r][c + 1] = a
	var m: Dictionary = game.board.find_matches()
	game.board.grid[r][c] = a
	game.board.grid[r][c + 1] = b
	return m.size()


func _legal_swaps() -> Array:
	var out := []
	for r in range(game.board.ROWS - 1, 2, -1):
		for c in game.board.COLS - 1:
			var ba = game.board.grid[r][c]
			var bb = game.board.grid[r][c + 1]
			if ba == null and bb == null:
				continue
			if not _cell_ok(r, c) or not _cell_ok(r, c + 1):
				continue
			out.append(Vector2i(r, c))
	return out


var _dbg_cands := -1
var _last_was_match := false
var start_phase := 4


## Best move: an immediate match (most matched cells), else a setup swap that leaves the most matches available.
func _find_swap() -> Vector2i:
	_last_was_match = false
	var cands := _legal_swaps()
	var best := []
	var best_n := 0
	for mv in cands:
		var n := _swap_match_count(mv.x, mv.y)
		if n > best_n:
			best_n = n
			best = [mv]
		elif n == best_n and n > 0:
			best.append(mv)
	if best_n > 0:
		_last_was_match = true
		return best[rng.randi_range(0, best.size() - 1)]
	# no immediate match: pick the swap that opens the most immediate matches next turn
	var best_setup := Vector2i(-1, -1)
	var best_next := -1
	for mv in cands:
		var a = game.board.grid[mv.x][mv.y]
		var b = game.board.grid[mv.x][mv.y + 1]
		game.board.grid[mv.x][mv.y] = b
		game.board.grid[mv.x][mv.y + 1] = a
		var next_n := 0
		for r in range(game.board.ROWS - 1, 2, -1):
			for c in game.board.COLS - 1:
				if _swap_match_count(r, c) > 0:
					next_n += 1
		game.board.grid[mv.x][mv.y] = a
		game.board.grid[mv.x][mv.y + 1] = b
		if next_n > best_next or (next_n == best_next and rng.randf() < 0.3):
			best_next = next_n
			best_setup = mv
	return best_setup


func _find_negative() -> Dictionary:
	# mummy / Apep rock / seal: highest (smallest row) first, so the top never clogs
	for r in game.board.ROWS:
		for c in game.board.COLS:
			var b = game.board.grid[r][c]
			if b == null or b.s != game.board.S.IDLE or b.fy < 0.0:
				continue
			if b.sp == "mummy" or b.sp == "scale" or b.sp == "seal":
				return {"cell": Vector2i(c, r), "sp": String(b.sp)}
	return {}


func _find_sand_swap() -> Vector2i:
	for r in range(game.board.ROWS - 1, 2, -1):
		for c in game.board.COLS - 1:
			var ba = game.board.grid[r][c]
			var bb = game.board.grid[r][c + 1]
			var a_sand: bool = ba != null and ba.sp == "sand"
			var b_sand: bool = bb != null and bb.sp == "sand"
			if not a_sand and not b_sand:
				continue
			if not _cell_ok(r, c) or not _cell_ok(r, c + 1):
				continue
			return Vector2i(r, c)
	return Vector2i(-1, -1)


func _tap_negative(neg: Dictionary) -> void:
	var cell: Vector2i = neg.cell
	match String(neg.sp):
		"mummy":
			game.board.tap_mummy(cell)
		"scale":
			game.board.tap_rock(cell)
		"seal":
			game.board.tap_seal(cell)


func _find_choice_fx():
	for top in game.hud.get_children():
		if not (top is Control):
			continue
		for n in top.find_children("*", "Control", true, false):
			var sc = n.get_script()
			if sc != null and String(sc.resource_path).ends_with("card_choice_fx.gd"):
				return n
	return null


func _auto_pick_modal() -> void:
	# find the CardChoiceFx of the open modal (relic or spell upgrade) and pick the first card like a player would
	var fx = _find_choice_fx()
	if fx != null and fx.can_pick():
		var scale := 1.40 if game.upgrade_layer != null else 1.15
		fx.pick(0, scale)


func _apply_start_phase() -> void:
	# mid-run showcase state (real run state at the start of the chosen phase)
	if start_phase > 1:
		var pidx: int = clampi(start_phase - 1, 0, game.PHASE_POINTS.size() - 1)
		game.phase = clampi(start_phase, 1, game.PHASE_POINTS.size())
		game.score = int(game.PHASE_POINTS[pidx]) + 2000
		game.shown_score = float(game.score)
		game.board.types = 6 if game.phase >= 3 else 5
		game._apply_rise()
		var step: int = int(root.get_node("Data").SPELL_UPGRADE_SCORE_STEP)
		game.spells.next_upgrade_score = (int(game.score / step) + 1) * step


## Title card shown for 1.2 s before each sand option (opaque, hides the gameplay underneath).
func _make_card() -> Dictionary:
	var layer := CanvasLayer.new()
	layer.layer = 60
	root.add_child(layer)
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.04, 0.03, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(bg)
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 18)
	layer.add_child(box)
	var num := Label.new()
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	num.add_theme_font_size_override("font_size", 56)
	num.add_theme_color_override("font_color", Color(1.0, 0.76, 0.29))
	box.add_child(num)
	var title := Label.new()
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.custom_minimum_size = Vector2(620, 0)
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color(0.96, 0.9, 0.8))
	box.add_child(title)
	var sub := Label.new()
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sub.custom_minimum_size = Vector2(600, 0)
	sub.add_theme_font_size_override("font_size", 21)
	sub.add_theme_color_override("font_color", Color(0.72, 0.66, 0.56))
	box.add_child(sub)
	layer.visible = false
	return {"layer": layer, "num": num, "title": title, "sub": sub}


## 3-options sand video: 3 segments, each with a 1.2 s title card + 10 s of real gameplay; the same photo
## (foto_3) and preset (coffee) for options 1 and 3, the sand art for option 2.
func _run_sand_video() -> void:
	game.skip_intro()
	_apply_start_phase()
	var card := _make_card()
	var segments := [
		{"t": 0.0, "opt": 1, "preset": "coffee", "art": "foto_3", "num": "OPÇÃO 1 / 3",
			"title": "Duna 3D translúcida",
			"sub": "A duna de areia 3D volta na frente do fundo distorcido, cobrindo os blocos de baixo, com opacidade baixa (45%): o fundo aparece através dela."},
		{"t": 11.0, "opt": 2, "preset": "coffee", "art": "areia", "num": "OPÇÃO 2 / 3",
			"title": "Areia como arte do filtro",
			"sub": "A textura de areia é a imagem de fundo passada na shader de distorção, em tela inteira; sem geometria 3D."},
		{"t": 22.0, "opt": 3, "preset": "coffee", "art": "foto_3", "num": "OPÇÃO 3 / 3",
			"title": "Padrão de areia dentro do filtro",
			"sub": "As fotos seguem distorcidas e o padrão da areia (cores + ripples/vento) entra como camada translúcida dentro do filtro; sem objeto 3D."},
	]
	if sand_only > 0:
		for s in segments:
			if int(s["opt"]) == sand_only:
				var one: Dictionary = s.duplicate()
				one["t"] = 0.0
				segments = [one]
				break
	var seg_i := -1
	var next_move := 0.4
	var modal_t0 := -1.0
	var swaps := 0
	var next_log := 5.0
	var start_frame := Engine.get_frames_drawn()
	var start_ms := Time.get_ticks_msec()
	var t0 := 0.0
	while t0 < total_seconds:
		await process_frame
		if movie:
			t0 = float(Engine.get_frames_drawn() - start_frame) / 30.0
		else:
			t0 = float(Time.get_ticks_msec() - start_ms) / 1000.0
		while seg_i + 1 < segments.size() and t0 >= float(segments[seg_i + 1]["t"]):
			seg_i += 1
			var seg: Dictionary = segments[seg_i]
			game.set_bg_fx(String(seg["preset"]), String(seg["art"]))
			game.set_sand_option(int(seg["opt"]))
			card.num.text = String(seg["num"])
			card.title.text = String(seg["title"])
			card.sub.text = String(seg["sub"])
			card.layer.visible = true
		if seg_i >= 0:
			card.layer.visible = t0 < float(segments[seg_i]["t"]) + 1.0
		if t0 >= next_log:
			print("t=%.1f opt=%d score=%d phase=%d choosing=%s over=%s swaps=%d" % [t0, game.sand_option, game.score, game.phase, str(game.choosing_upgrade), str(game.game_over), swaps])
			next_log += 5.0
		# modals: let the entrance play, then pick the first card like a player would
		if game.choosing_upgrade:
			if modal_t0 < 0.0:
				modal_t0 = t0
			if t0 - modal_t0 >= 1.35:
				_auto_pick_modal()
				modal_t0 = -1.0
			continue
		modal_t0 = -1.0
		if game.game_over:
			continue
		if game.spells.aiming_spell == "" and not game.seal_blocking():
			var casted := await _try_cast_spell()
			if casted:
				next_move = _elapsed(start_frame, start_ms) + 0.9
				continue
		if t0 >= next_move:
			var neg := _find_negative()
			if not neg.is_empty():
				_tap_negative(neg)
				next_move = t0 + 0.3
				continue
			var sand_mv := _find_sand_swap()
			if sand_mv.x >= 0:
				game.board.try_swap(sand_mv.x, sand_mv.y)
				next_move = t0 + rng.randf_range(0.8, 1.0)
				continue
			var mv := _find_swap()
			var ok := false
			if mv.x >= 0:
				ok = game.board.try_swap(mv.x, mv.y)
				if ok:
					swaps += 1
			if _last_was_match:
				next_move = t0 + rng.randf_range(1.0, 1.3)
			else:
				next_move = t0 + rng.randf_range(0.9, 1.2)


## Reference video for sand option 1: 3 segments (A row in front of the dune, B ghost through the dune, C HUD
## strip), each 1 s title card + 10 s gameplay; same photo (foto_3) + preset (coffee) as the option 1 video.
func _run_ref_video() -> void:
	game.skip_intro()
	_apply_start_phase()
	var card := _make_card()
	var segments := [
		{"t": 0.0, "ref": 1, "num": "OPÇÃO 1 · REFERÊNCIA A / 3",
			"title": "Fileira na frente da areia",
			"sub": "A próxima fileira aparece desenhada na frente da duna, no rodapé, com os símbolos e cores."},
		{"t": 11.0, "ref": 2, "num": "OPÇÃO 1 · REFERÊNCIA B / 3",
			"title": "Vulto através da areia",
			"sub": "Os blocos que vêm de baixo aparecem como vulto/silhueta translúcida através da duna."},
		{"t": 22.0, "ref": 3, "num": "OPÇÃO 1 · REFERÊNCIA C / 3",
			"title": "Previsão no HUD",
			"sub": "Uma tira no HUD mostra os ícones dos próximos blocos; a areia continua cobrindo a fileira que vem de baixo."},
	]
	if ref_only > 0:
		for s in segments:
			if int(s["ref"]) == ref_only:
				var one: Dictionary = s.duplicate()
				one["t"] = 0.0
				segments = [one]
				break
	var seg_i := -1
	var next_move := 0.4
	var modal_t0 := -1.0
	var swaps := 0
	var next_log := 5.0
	var start_frame := Engine.get_frames_drawn()
	var start_ms := Time.get_ticks_msec()
	var t0 := 0.0
	while t0 < total_seconds:
		await process_frame
		if movie:
			t0 = float(Engine.get_frames_drawn() - start_frame) / 30.0
		else:
			t0 = float(Time.get_ticks_msec() - start_ms) / 1000.0
		while seg_i + 1 < segments.size() and t0 >= float(segments[seg_i + 1]["t"]):
			seg_i += 1
			var seg: Dictionary = segments[seg_i]
			game.set_bg_fx("coffee", "foto_3")
			game.set_sand_option(1)
			game.set_sand_reference(int(seg["ref"]))
			card.num.text = String(seg["num"])
			card.title.text = String(seg["title"])
			card.sub.text = String(seg["sub"])
			card.layer.visible = true
		if seg_i >= 0:
			card.layer.visible = t0 < float(segments[seg_i]["t"]) + 1.0
		if t0 >= next_log:
			print("t=%.1f ref=%d score=%d phase=%d choosing=%s over=%s swaps=%d" % [t0, game.sand_ref_mode, game.score, game.phase, str(game.choosing_upgrade), str(game.game_over), swaps])
			next_log += 5.0
		if game.choosing_upgrade:
			if modal_t0 < 0.0:
				modal_t0 = t0
			if t0 - modal_t0 >= 1.35:
				_auto_pick_modal()
				modal_t0 = -1.0
			continue
		modal_t0 = -1.0
		if game.game_over:
			continue
		if game.spells.aiming_spell == "" and not game.seal_blocking():
			var casted := await _try_cast_spell()
			if casted:
				next_move = _elapsed(start_frame, start_ms) + 0.9
				continue
		if t0 >= next_move:
			var neg := _find_negative()
			if not neg.is_empty():
				_tap_negative(neg)
				next_move = t0 + 0.3
				continue
			var sand_mv := _find_sand_swap()
			if sand_mv.x >= 0:
				game.board.try_swap(sand_mv.x, sand_mv.y)
				next_move = t0 + rng.randf_range(0.8, 1.0)
				continue
			var mv := _find_swap()
			var ok := false
			if mv.x >= 0:
				ok = game.board.try_swap(mv.x, mv.y)
				if ok:
					swaps += 1
			if _last_was_match:
				next_move = t0 + rng.randf_range(1.0, 1.3)
			else:
				next_move = t0 + rng.randf_range(0.9, 1.2)


func _run_movie() -> void:
	var next_move := 0.4
	var modal_t0 := -1.0
	var swaps := 0
	var next_log := 5.0
	# 4 background art segments: the 3 photos with the animated EarthBound/Mother 3-like effect, full screen
	var segments := [
		[0.0, "swirl", "foto_2"],
		[15.0, "coffee", "foto_3"],
		[30.0, "coffee", "foto_1"],
		[45.0, "swirl", "foto_3"],
	]
	var seg_i := 0
	game.set_bg_fx(segments[0][1], segments[0][2])
	# the real entrance plays first (part of the video)
	while game.intro_active:
		await process_frame
	# mid-run showcase state (real run state at the start of the chosen phase)
	_apply_start_phase()
	var start_frame := Engine.get_frames_drawn()
	var start_ms := Time.get_ticks_msec()
	var t0 := 0.0
	while t0 < total_seconds:
		await process_frame
		if movie:
			t0 = float(Engine.get_frames_drawn() - start_frame) / 30.0
		else:
			t0 = float(Time.get_ticks_msec() - start_ms) / 1000.0
		while seg_i + 1 < segments.size() and t0 >= float(segments[seg_i + 1][0]):
			seg_i += 1
			game.set_bg_fx(segments[seg_i][1], segments[seg_i][2])
		if t0 >= next_log:
			print("t=%.1f score=%d phase=%d relics=%d choosing=%s over=%s swaps=%d" % [t0, game.score, game.phase, game.relics.size(), str(game.choosing_upgrade), str(game.game_over), swaps])
			next_log += 5.0
		# modals: let the entrance play, then pick the first card like a player would
		if game.choosing_upgrade:
			if modal_t0 < 0.0:
				modal_t0 = t0
			if t0 - modal_t0 >= 1.35:
				_auto_pick_modal()
				modal_t0 = -1.0
			continue
		modal_t0 = -1.0
		if game.game_over:
			continue
		# auto-cast a charged spell (real aim gesture + FX + sound), when no seal is blocking
		if game.spells.aiming_spell == "" and not game.seal_blocking():
			var casted := await _try_cast_spell()
			if casted:
				next_move = _elapsed(start_frame, start_ms) + 0.9
				continue
		if t0 >= next_move:
			var neg := _find_negative()
			if not neg.is_empty():
				_tap_negative(neg)
				next_move = t0 + 0.3
				continue
			var sand_mv := _find_sand_swap()
			if sand_mv.x >= 0:
				game.board.try_swap(sand_mv.x, sand_mv.y)
				next_move = t0 + rng.randf_range(0.8, 1.0)
				continue
			var mv := _find_swap()
			var ok := false
			if mv.x >= 0:
				ok = game.board.try_swap(mv.x, mv.y)
				if ok:
					swaps += 1
			if _last_was_match:
				next_move = t0 + rng.randf_range(1.0, 1.3)
			else:
				next_move = t0 + rng.randf_range(0.9, 1.2)


func _elapsed(start_frame: int, start_ms: int) -> float:
	if movie:
		return float(Engine.get_frames_drawn() - start_frame) / 30.0
	return float(Time.get_ticks_msec() - start_ms) / 1000.0


## Casts the first charged spell with the game's own aim/cast flow (only when its charge really reached 100%).
func _try_cast_spell() -> bool:
	var sp: Dictionary = game.spells.spells
	for sid in game.spells.order:
		if not game.spells.is_ready(sid):
			continue
		var lv: int = game.spells.get_level(sid)
		if sid == "sun_beam":
			var col := 2
			for c in game.board.COLS:
				for r in game.board.ROWS:
					var b = game.board.grid[r][c]
					if b != null and b.s == game.board.S.IDLE and b.sp == "":
						col = c
						break
				if col != 2:
					break
			await game.demo_sun_beam(col, col, lv)
			return true
		elif sid == "line_cut":
			var row_y := 0.0
			for r in range(game.board.ROWS - 1, 3, -1):
				var n := 0
				for c in game.board.COLS:
					var b = game.board.grid[r][c]
					if b != null and b.s == game.board.S.IDLE:
						n += 1
				if n >= 4:
					row_y = game.BOARD_POS.y + r * game.board.CELL + 40.0
					break
			if row_y <= 0.0:
				continue
			await game.demo_line_cut([Vector2(game.BOARD_POS.x + 16.0, row_y), Vector2(game.BOARD_POS.x + 464.0, row_y)], 0.7, lv)
			return true
		elif sid == "divine_light":
			await game.demo_divine_light(lv, 1, true)
			return true
	return false
