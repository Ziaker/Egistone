extends "res://tests/probe_boss.gd"
## Films the portraits of the HUD (creator, 2026-12-22: lower, far from each other in a fight, with the timer of the boss).
##   --mode vs     a real fight against Anubis: nothing is forced, a bot plays with real moves (--pace seconds between them)
##   --mode run    a normal run with Ra: sequence, threat card and banner under the lower portrait
##   --mode audit  stills only, of every state that shares that area of the screen (a fight; --god anubis: his spells;
##                 --god ra --normal: every banner and callout of a normal run)
##   --mode both   stills of a callout and a banner together, whichever opened first (a fight; --normal: every banner)
##   --mode top    stills of the stack at the top of the well (a fight; --normal: a normal run, calm and with a reaction)
## The stills come with OUT/manifest.json, the rectangles of what the renderer drew at the top of the screen, for
## .claude/skills/auditing-game-screen-readability/scripts/check-screen-frames.mjs
## Movie: godot --path . --write-movie captures/vs/f.png --fixed-fps 30 -s res://tests/probe_vs_hud.gd -- --fresh --mode vs --out captures/vs

var mode := "vs"
var god := "ra"
var normal := false
var pace := 0.8                  # s between two moves of the bot


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
		if a[i] == "--mode" and i + 1 < a.size():
			mode = a[i + 1]
		if a[i] == "--god" and i + 1 < a.size():
			god = a[i + 1]
		if a[i] == "--pace" and i + 1 < a.size():
			pace = float(a[i + 1])
		if a[i] == "--normal" or (a[i] == "--mode" and i + 1 < a.size() and a[i + 1] == "run"):
			normal = true
	DirAccess.make_dir_recursive_absolute(out_dir)
	var fight := god == "ra" and not normal
	load("res://scripts/journey.gd").boss_trials = fight
	game = load("res://scripts/game_3d.gd").new(god, false, {}, "ra_trial" if fight else "")
	game.probe_lock = true
	root.add_child(game)
	(func() -> void:
		match mode:
			"vs":
				await _vs()
			"run":
				await _normal()
			"top":
				await _top()
			"both":
				await _both()
			_:
				if god != "ra":
					await _audit_anubis()
				elif normal:
					await _audit_run()
				else:
					await _audit_vs()
		_mark("end")
		if not frames.is_empty():
			var v := root.get_visible_rect().size
			FileAccess.open(out_dir.path_join("manifest.json"), FileAccess.WRITE).store_string(JSON.stringify(
				{"viewport": {"w": v.x, "h": v.y}, "minScale": 0.625, "frames": frames}, " "))
		quit()).call_deferred()


func _run() -> void:
	pass


# ---- what was drawn, for the mechanical check of the stills ----

var frames: Array = []


func _shot(name: String) -> void:
	await super(name)
	frames.append({"id": name, "elements": _elements()})


## Bounding box on the screen of a rectangle in a node's own space.
func _box(ci: CanvasItem, r: Rect2) -> Array:
	var xf := ci.get_global_transform_with_canvas()
	var b := Rect2(xf * r.position, Vector2.ZERO)
	for c in [Vector2(r.end.x, r.position.y), r.end, Vector2(r.position.x, r.end.y)]:
		b = b.expand(xf * c)
	return [b.position.x, b.position.y, b.size.x, b.size.y]


func _elements() -> Array:
	var out: Array = []
	var order: Array = game.hud.find_children("*", "", true, false)
	var z := {}
	for i in order.size():
		z[order[i]] = i
	# every line of text of the cards, banners and callouts
	for l in game.hud_top.find_children("*", "Label", true, false) + game.callouts.find_children("*", "Label", true, false):
		if not l.is_visible_in_tree() or l.text == "" or l.modulate.a * l.get_parent().modulate.a < 0.5:
			continue
		var fs: int = l.get_theme_font_size("font_size")
		var ts: Vector2 = l.get_theme_font("font").get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var x: float = [0.0, (l.size.x - ts.x) * 0.5, l.size.x - ts.x, 0.0][l.horizontal_alignment]
		var y: float = [0.0, (l.size.y - ts.y) * 0.5, l.size.y - ts.y, 0.0][l.vertical_alignment]
		out.append({"id": "text:" + l.text, "kind": "text", "z": z[l], "glyphH": fs * 0.7,
			"rect": _box(l, Rect2(x, y + ts.y * 0.22, ts.x, ts.y * 0.56))})
	out.append({"id": "goal bar", "kind": "indicator", "z": z[game.hudb_phase], "rect": _box(game.hudb_phase, Rect2(14, 60, 144, 15))})
	# slabs of the callouts, cut in slices: they are tilted
	for p in game.callouts.find_children("*", "Panel", true, false):
		for k in 12:
			var w: float = p.size.x / 12.0
			out.append({"id": "slab %d" % k, "kind": "panel", "opaque": true, "z": z[p], "rect": _box(p, Rect2(w * k, 0, w, p.size.y))})
	if game.seq_level > 0:
		out.append({"id": "xN on the river", "kind": "text", "z": -10, "glyphH": 180.0 * game.seq_widget.scale.y, "rect": _box(game.seq_widget, Rect2(60, 45, 360, 211))})
	out.append({"id": "player portrait", "kind": "panel", "opaque": true, "z": z[game.hudb_portrait_slot], "rect": _box(game.hudb_portrait, Rect2(1, 47, 150, _foot(game.portrait_emotion) - 47.0))})
	if game.boss != null:
		out.append({"id": "boss portrait", "kind": "panel", "opaque": true, "z": z[game.boss.slot], "rect": _box(game.boss.slot, Rect2(1, 47, 150, _foot(game.boss.icon()) - 47.0))})
		if game.boss.timer.visible:
			out.append({"id": "curse timer", "kind": "indicator", "z": z[game.boss.timer], "glyphH": 28 * 0.7,
				"rect": _box(game.boss.timer, Rect2(game.boss.TIMER_AT - Vector2(29, 29), Vector2(58, 58)))})
			out.append({"id": "timer paper", "kind": "panel", "opaque": true, "z": z[game.boss.timer] - 0.5,
				"rect": _box(game.boss.timer, Rect2(game.boss.TIMER_AT - Vector2(24, 24), Vector2(48, 48)))})
	return out


## Bottom of the picture of each icon, in the portrait's own space (measured on the art).
func _foot(icon: String) -> float:
	return {"danger": 210.0, "advantage": 218.0, "spell": 222.0, "victory": 210.0, "defeat": 210.0}.get(icon, 190.0)


func _entered() -> void:
	await _wait(1.0)
	while game.intro_active:
		await _wait(0.05)


## The whole fight, from the entrance to the victory: nothing is forced, the bot makes every point.
func _vs() -> void:
	await _entered()
	_mark("enter")
	bot_gap = pace
	bot_wait = 1.8
	bot_on = true
	var casts := 0
	var left := 10.0
	var seq := 0
	var t := 0.0
	var danger := false
	while not game.boss.defeated and not game.game_over and t < 150.0:
		await process_frame
		t += 1.0 / 30.0
		if game.boss_curse_t > left + 5.0:
			casts += 1
			_mark("cast_%d_%s t=%.1f score=%d" % [casts, game.boss_last_curse, t, game.score])
		left = game.boss_curse_t
		if game.seq_level > seq:
			_mark("sequence_%d t=%.1f score=%d" % [game.seq_level, t, game.score])
		seq = game.seq_level
		if not danger and game.boss.progress() >= 0.9:
			danger = true
			_mark("danger t=%.1f" % t)
	_mark("%s t=%.1f score=%d" % ["defeat" if game.boss.defeated else "LOST", t, game.score])
	bot_on = false
	await _wait(3.9)


# ---- the bot: looks two moves ahead on a copy of the symbols (falls and chains included) and taps the mummies ----

func _symbols() -> PackedInt32Array:
	var m := PackedInt32Array()
	for r in 12:
		for c in 6:
			var b = game.board.grid[r][c]
			if b == null:
				m.append(-1)
			elif b.sp in ["mummy", "scale", "seal"]:
				m.append(-2)
			else:
				m.append(int(b.t))
	return m


## Every drag of one block along its row, [row, from, to]; `real` asks the board, else only the symbols count.
func _drags(m: PackedInt32Array, real: bool) -> Array:
	var out := []
	for r in 12:
		for c in 6:
			if m[r * 6 + c] < 0:
				continue
			for dir in [-1, 1]:
				var x: int = c
				while x + dir >= 0 and x + dir < 6:
					var l: int = mini(x, x + dir)
					if m[r * 6 + x + dir] == -2 or (real and not game.board.can_swap(r, l)):
						break
					var hole: bool = m[r * 6 + x + dir] == -1
					x += dir
					out.append([r, c, x])
					if hole:
						break   # over a hole the block falls: the drag ends there
	return out


## The symbols after a drag, and the blocks it clears (later chains count double).
func _play(m0: PackedInt32Array, mv: Array) -> Array:
	var m := m0.duplicate()
	var x: int = mv[1]
	while x != int(mv[2]):
		var d: int = signi(int(mv[2]) - x)
		var i: int = int(mv[0]) * 6 + x
		var keep := m[i]
		m[i] = m[i + d]
		m[i + d] = keep
		x += d
	var total := 0
	for step in 6:
		for c in 6:
			var w := 11
			for r in range(11, -1, -1):
				var v := m[r * 6 + c]
				if v != -1:
					m[r * 6 + c] = -1
					m[w * 6 + c] = v
					w -= 1
		var gone := {}
		for r in 12:
			for c in 6:
				var v := m[r * 6 + c]
				if v < 0:
					continue
				if c < 4 and m[r * 6 + c + 1] == v and m[r * 6 + c + 2] == v:
					for k in 3:
						gone[r * 6 + c + k] = true
				if r < 10 and m[(r + 1) * 6 + c] == v and m[(r + 2) * 6 + c] == v:
					for k in 3:
						gone[(r + k) * 6 + c] = true
		if gone.is_empty():
			break
		total += gone.size() * (step + 1)
		for i in gone:
			m[i] = -1
	return [m, total]


func _move() -> bool:
	if game.board.any_clearing() or game.board._board_settling():
		return false
	var m := _symbols()
	var moves := _drags(m, true)
	var best := 0.0
	var pick: Array = []
	var after := []
	for mv in moves:
		var n := _play(m, mv)
		after.append(n[0])
		if float(n[1]) > best:
			best = float(n[1])
			pick = mv
	if pick.is_empty():
		for r in 12:
			for c in 6:
				var b = game.board.grid[r][c]
				if b != null and b.sp == "mummy" and float(b.bound) <= 0.0:
					game.board.press(game.board.cell_center(Vector2i(c, r)))
					game.board.release()
					bot_wait = 0.16   # quick taps
					return false
		for i in moves.size():
			if absi(int(moves[i][2]) - int(moves[i][1])) > 1:
				continue
			for mv in _drags(after[i], false):
				var v := float(_play(after[i], mv)[1])
				if v > best:
					best = v
					pick = moves[i]
	if pick.is_empty():
		var top := 12
		for c in 6:
			var h: int = game.board.column_top(c)
			if h >= 0:
				top = mini(top, h)
		return top >= 4 and game.board.raise_now()   # nothing to match: calls the next row, as a player does
	game.board.press(game.board.cell_center(Vector2i(int(pick[1]), int(pick[0]))))
	game.board.drag(game.board.cell_center(Vector2i(int(pick[2]), int(pick[0]))))
	game.board.release()
	return true


func Board_CELL() -> float:
	return 80.0


func _normal() -> void:
	await _entered()
	_mark("enter")
	bot_gap = 0.35
	bot_wait = 0.8
	bot_on = true
	game.mummy_timer = 8.0
	game.time = 25.0
	await _wait(8.6)
	bot_gap = 1.4
	await _wait(5.0)


func _set_board(rows: int) -> void:
	if game.boss != null:
		game.boss.clear_curses()
	game.board.setup(41, 6)
	for r in 12:
		for c in 6:
			if r >= 12 - rows and game.board.grid[r][c] == null:
				game.board.grid[r][c] = game.board.new_block((r * 2 + c * 3) % 5)
			elif r < 12 - rows:
				game.board.grid[r][c] = null
	game.board.rise_pause = 1e9


## The worst case of the shortest screen (16:9): the first row of the board is full, behind the portraits. The reaction icons
## of a normal run are taller than the calm one.
func _top() -> void:
	await _entered()
	await _wait(1.4)
	_set_board(12)
	game.board.running = false
	game.boss_curse_t = 6.0
	await _wait(1.2)
	await _shot("%s_no_topo_%d" % ["partida" if normal else "luta", int(root.get_visible_rect().size.y)])
	if normal:
		game._portrait_trigger_emotion("advantage", 99.0)
		await _wait(0.6)
		await _shot("partida_no_topo_vantagem_%d" % int(root.get_visible_rect().size.y))


## A callout and a banner that come together: both have to be read.
func _both() -> void:
	await _entered()
	await _wait(1.6)
	var kinds := [["mummy", "BANNER_RED_MUMMY_ATTACK"], ["mummyblue", "BANNER_BLUE_MUMMY_ATTACK"]]
	if normal:
		kinds = [["mummy", "BANNER_RED_MUMMY_ATTACK"], ["apep", "BANNER_APEP_ATTACK"], ["sandwave", "BANNER_SAND_ATTACK"],
			["sealwave", "BANNER_SEAL_ATTACK"], ["metalwave", "BANNER_METAL_ATTACK"], ["inkwave", "BANNER_INK_ATTACK"]]
	for k in kinds:
		game.boss_curse_t = 7.0
		game._banner(game.tr(k[1]), k[0])
		await _wait(0.3)
		game._callout("CHAIN", 2, Vector2(360, 900))
		await _wait(0.4)
		await _shot("both_%s_%s" % ["run" if normal else "vs", k[0]])
		await _wait(2.4)
	game.boss_curse_t = 7.0
	game._callout("CHAIN", 2, Vector2(360, 900))
	await _wait(0.25)
	game._banner(game.tr("BANNER_RED_MUMMY_ATTACK"), "mummy")
	for i in 4:
		await _wait(0.06)
		await _shot("both_%s_callout_first_%d" % ["run" if normal else "vs", i])
	await _wait(1.5)
	if normal:
		game._callout("CHAIN", 2, Vector2(360, 900))
		await _wait(0.1)
		game._banner(game.tr("BANNER_INK_ATTACK"), "inkwave")
		await _wait(0.5)
		await _shot("both_run_callout_first_ink")
		await _wait(2.4)
	game._banner(game.tr("BANNER_RED_MUMMY_ATTACK"), "mummy")
	await _wait(0.2)
	game._grade_callout("try_again", Vector2(360, 900))
	await _wait(0.4)
	await _shot("both_%s_grade" % ["run" if normal else "vs"])


## Every state of a fight around the portraits.
func _audit_vs() -> void:
	await _entered()
	await _wait(1.6)
	game.boss_curse_t = 7.3
	await _shot("vs_01_calmo")
	game.boss_curse_t = 2.6
	await _wait(0.25)
	await _shot("vs_02_ultimos_3s")
	game.boss_curse_t = 0.05
	for i in 4:
		await _wait(0.13)
		await _shot("vs_03_conjura_%d" % i)
	await _wait(1.2)
	game.boss_curse_t = 8.0
	game._gain(122850)
	await _wait(0.3)
	await _shot("vs_04_ganho_grande")
	game.seq_level = 4
	game.seq_timer = 1.6
	game.seq_pop = 1.0
	game._portrait_trigger_emotion("advantage", 2.0)
	game._gain(240)
	game._callout("SEQUÊNCIA", 8, Vector2(360, 900))
	await _wait(0.35)
	await _shot("vs_05_sequencia")
	game._end_sequence()
	await _wait(1.2)
	# the widest slabs, under the magic icon (the tallest art of the boss)
	game.boss_curse_t = 0.05
	await _wait(0.45)
	game._grade_callout("perfect", Vector2(360, 900))
	await _wait(0.35)
	await _shot("vs_05b_nota_perfeito")
	await _wait(0.9)
	game.boss_curse_t = 5.0
	game._grade_callout("try_again", Vector2(360, 900))
	await _wait(0.35)
	await _shot("vs_05c_nota_erro")
	await _wait(1.2)
	for k in [["mummy", "MÚMIAS VERMELHAS!"], ["mummyblue", "MÚMIAS AZUIS!"]]:
		game.boss_curse_t = 7.0
		game._banner(k[1], k[0])
		await _wait(0.6)
		await _shot("vs_06_faixa_" + k[0])
		await _wait(1.3)
	_set_board(12)
	game.board.running = false
	game.boss_curse_t = 6.0
	await _wait(0.9)
	await _shot("vs_07_pilha_no_topo")
	_set_board(8)
	game.board.running = true
	game.board.doom_armed = true
	game.boss_curse_t = 5.0
	await _wait(1.0)
	await _shot("vs_08_carta_mumias")
	game.board.doom_armed = false
	game.score = 3700
	await _wait(1.2)
	await _shot("vs_09_tremendo")
	for col in [2, 4, 5]:   # behind the portraits and the timer
		game.spells.spells.sun_beam.charge = 100.0
		game._begin_spell_aim("sun_beam")
		game.sun_beam_col = col
		game.spell_fx.sun_aim_move(col)
		await _wait(0.5)
		await _shot("vs_10_raio_solar_col%d" % col)
		game.spells.aiming_spell = ""
		game.spells.aim_time_left = 0.0
		game._end_aim_ui()
		await _wait(0.4)


## Normal run with Ra: every banner and callout that opens under the portrait.
func _audit_run() -> void:
	await _entered()
	await _wait(0.8)
	game.time = 5.0
	await _shot("run_01_calmo")
	for k in [["mummy", "BANNER_RED_MUMMY_ATTACK"], ["apep", "BANNER_APEP_ATTACK"], ["sandwave", "BANNER_SAND_ATTACK"],
			["sealwave", "BANNER_SEAL_ATTACK"], ["metalwave", "BANNER_METAL_ATTACK"], ["inkwave", "BANNER_INK_ATTACK"]]:
		game._banner(game.tr(k[1]), k[0])
		await _wait(0.75)
		await _shot("run_02_faixa_" + k[0])
		await _wait(2.2)
	game._banner(game.tr("BANNER_PHASE") % "II")
	await _wait(0.75)
	await _shot("run_02_faixa_fase")
	await _wait(1.8)
	game.seq_level = 4
	game.seq_timer = 1.6
	game.seq_pop = 1.0
	game._portrait_trigger_emotion("advantage", 2.0)
	game._gain(240)
	game._callout(game.tr("HUD_SEQUENCE"), 8, Vector2(360, 900))
	await _wait(0.35)
	await _shot("run_03_sequencia")
	game._end_sequence()
	await _wait(1.2)
	game._portrait_trigger_emotion("spell", 2.0)
	game._grade_callout("perfect", Vector2(360, 900))
	await _wait(0.35)
	await _shot("run_04_magia_nota")
	await _wait(1.6)
	for r in 12:
		for c in 6:
			if game.board.grid[r][c] == null:
				game.board.grid[r][c] = game.board.new_block((r * 2 + c * 3) % 5)
	game.board.running = false
	await _wait(0.9)
	await _shot("run_05_pilha_no_topo")


## Normal run with Anubis: the spells that draw at the top of the well.
func _audit_anubis() -> void:
	await _entered()
	await _wait(0.8)
	game.time = 5.0
	await _shot("an_01_calmo")
	game.spells.spells.mummy_path.charge = 100.0
	game.spells.spells.mummy_path.level = 3
	game._begin_spell_aim("mummy_path")
	await _wait(0.4)
	await _shot("an_02_escolha_mumia")
	game.spells.aiming_spell = ""
	game.spells.aim_time_left = 0.0
	game._end_aim_ui()
	await _wait(0.3)
	game.spells.spells.linen_wrap.level = 3
	game.spells.spells.linen_wrap.charge = 100.0
	game._begin_spell_aim("linen_wrap")
	await _wait(0.2)
	game._cast_drawing_spell("linen_wrap")
	await _wait(1.6)
	await _shot("an_03_amarras")
	await _wait(1.0)
	await _shot("an_04_amarras_b")
	game.board.destroyed_history = [{"t": 0, "sp": ""}, {"t": 1, "sp": ""}, {"t": 2, "sp": "gold"}, {"t": 3, "sp": ""}, {"t": 4, "sp": "wild"}]
	game.spells.spells.ankh_return.level = 3
	game.spells.spells.ankh_return.charge = 100.0
	game._begin_spell_aim("ankh_return")
	await _wait(0.2)
	game._cast_drawing_spell("ankh_return")
	await _wait(1.0)
	await _shot("an_05_ankh")
