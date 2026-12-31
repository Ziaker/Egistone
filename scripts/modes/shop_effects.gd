extends Node
## The cards of the Feira do Nilo inside a run (GDD §10; catalogue in scripts/ui/shop_catalog.gd, look of the new blocks in
## scripts/fx/shop_blocks.gd, the screen in scripts/modes/shop_visit.gd). Child of game_3d as `shop`, which only has thin hooks:
##   - rising blocks (Rainbow, Eclipse, Spell Vessel, Living Ink): one every N rows, placed in the incoming row like the coin;
##   - Eclipse stops every clock of the run for 3 s; Living Ink waits for a side; the other cards change numbers of the run;
##   - purse: `Save.shop_coins`, spent at once. The coins of this run are banked when the fair opens (`banked`).
## Coins, cards and offers of a visit are written together in the profile (`Save.shop_ledger`) and then in the run file; `rev`
## says which one is newer, so an app killed at any moment neither loses nor doubles anything.

const Catalog = preload("res://scripts/ui/shop_catalog.gd")
const RunState = preload("res://scripts/run_state.gd")
const Visit = preload("res://scripts/modes/shop_visit.gd")
const Blocks = preload("res://scripts/fx/shop_blocks.gd")

## Card id -> kind of block that rises.
const RISING := {"vessel": "vessel", "rainbow": "wild", "eclipse": "eclipse", "ink": "livingink"}
const CHISEL_TAPS := 2           # taps less per copy, rocks and mummies
const ECLIPSE_TIME := 3.0        # s
const OFFERING_MULT := 1.5
const BLESSING_MULT := 2.0
const ISIS_REFUND := 25.0        # % of charge returned by a PERFECT drawing
const SMITH_GOLD := 10
const SMITH_POINTS := 250
const INK_CHOOSE_TIME := 3.0     # s to tap a side, then the ink takes the one that matches more
const INK_BLOCKED := ["scale", "mummy", "seal", "metal"]
const RNG_SALT := 50021

var game
var board
var uid := 0                     # identifies this run in the profile's ledger
var rev := 0
var owned := {}                  # card id -> copies
var banked := 0                  # coins of `run_coins` already in the purse
var next_in := {}                # card id -> rows until its next block
var rng := RandomNumberGenerator.new()
var visit := {}                  # open visit: {phase, offers, sold, ad, entered, level, rng}; empty = closed
var visit_ui = null
var eclipse_left := 0.0
var held: Array = []             # spells a vessel fills as soon as their own effect ends (linen_wrap)
var ink_queue: Array = []        # {c, under, mark}: Living Ink that left the board, waiting for it to rest
var ink_choice := {}             # {c, under, left}: waiting for the player's side
var blocks                       # scripts/fx/shop_blocks.gd
var _ink_catcher: Control


func setup(p_game) -> void:
	game = p_game
	board = game.board
	uid = randi() & 0x7fffffff
	rng.seed = int(game.board_seed) + RNG_SALT
	blocks = Blocks.new()
	add_child(blocks)
	blocks.setup(game, self)
	board.row_hook = _on_row
	board.shop_matched.connect(_on_matched)
	board.shop_cleared.connect(_on_cleared)
	board.rock_hit.connect(func(cell: Vector2i, _hits: int, broken: bool) -> void:
		if broken:
			smash([cell]))
	board.scales_cracked.connect(func(n: int, _lvl: int) -> void: smash([], n))
	board.mummies_removed.connect(func(cells: Array, _why: String) -> void: smash(cells))
	board.metal_crushed.connect(func(cell: Vector2i, victim: Dictionary) -> void:
		if victim.sp in ["mummy", "scale"]:
			smash([cell]))
	apply()


func level(id: String) -> int:
	return int(owned.get(id, 0))


## Rows between two blocks of a rising card at the owned level (0 = not owned).
func every(id: String) -> int:
	var lv := level(id)
	return 0 if lv <= 0 else int((Catalog.card(id).tiers as Array)[lv - 1])


## Numbers of the run changed by the owned cards. Called by game_3d at the end of _recompute_relic_mods, which resets them.
## setup() calls it too, outside a recompute: it starts from the relic's value so the taps are never taken twice.
func apply() -> void:
	var taps := CHISEL_TAPS * level("chisel")
	var rock: int = int(game.relic_mods.get("rock_hits", 0))
	var mummy: int = int(game.relic_mods.get("mummy_hits", 0))
	board.rock_hits = maxi(1, (rock if rock > 0 else Board.ROCK_HITS) - taps)
	board.mummy_hits = maxi(1, (mummy if mummy > 0 else Board.MUMMY_HITS) - taps)
	board.radiant_rate = Board.RADIANT_RATE * (BLESSING_MULT if level("ra_blessing") > 0 else 1.0)
	game.apply_shop_radiant_heart(level("radiant_heart"))


## A card enters the run: it works from this moment on, and a rising block comes with the very next row.
func gain(id: String, copies: int) -> void:
	owned[id] = copies
	if RISING.has(id):
		next_in[id] = 1
	Save.stat_add("shop_bought")
	Save.stat_add("shop_card_" + id)
	game._recompute_relic_mods()


## False for a card that could do nothing in this run: it leaves the offers.
func can_offer(id: String) -> bool:
	if level(id) >= Catalog.max_tier(Catalog.card(id)):
		return false
	match id:
		"spell_level":
			return not game.spells.eligible_upgrades().is_empty()
		"isis_echo":
			return game.spells.order.any(func(s): return not SpellController.stencil_segments(s).is_empty())
		"vessel":
			return not _vessel_symbols().is_empty()
	return true


func any_offer() -> bool:
	return Catalog.CARDS.any(func(c): return can_offer(c.id))


# ---------------- Rising blocks ----------------

## A new incoming row was generated: cards whose turn came put their block in it.
func _on_row() -> void:
	for id in RISING:
		var n := every(id)
		if n <= 0:
			continue
		next_in[id] = mini(int(next_in.get(id, 1)), n) - 1
		if int(next_in[id]) <= 0:
			next_in[id] = n if _place(id) else 1   # no room in this row: it comes with the next one


func _place(id: String) -> bool:
	var cols := range(Board.COLS).filter(func(c): return c != board.next_coin_col and not board.next_specials.has(c))
	if id == "vessel":
		# a vessel carries the symbol of its spell; it never enters already in a line
		var options := []
		for c in cols:
			for t in _vessel_symbols():
				if not _lines_up(c, t):
					options.append([c, t])
		if options.is_empty():
			return false
		var o: Array = options[rng.randi_range(0, options.size() - 1)]
		board.next_row[o[0]] = o[1]
		board.next_specials[o[0]] = "vessel"
		return true
	if id == "rainbow":
		var calm := cols.filter(func(c): return not _closes_pair(c))   # the player makes the match, not the draw
		if not calm.is_empty():
			cols = calm
	if cols.is_empty():
		return false
	board.next_specials[cols[rng.randi_range(0, cols.size() - 1)]] = RISING[id]
	return true


func _vessel_symbols() -> Array:
	return game.spells.order.map(func(s): return int(Data.spell_def(s).symbol)).filter(func(t): return t < board.types)


## Symbol that will sit `d` cells away from column `c` of the incoming row, in direction `dir` (left, right or up).
func _around(c: int, dir: Vector2i, d: int) -> int:
	if dir.x != 0:
		var x := c + dir.x * d
		return int(board.next_row[x]) if x >= 0 and x < Board.COLS else -1
	return board._type_at(Board.ROWS - d, c)


func _lines_up(c: int, t: int) -> bool:
	var l1 := _around(c, Vector2i.LEFT, 1) == t
	var r1 := _around(c, Vector2i.RIGHT, 1) == t
	return (l1 and r1) or (l1 and _around(c, Vector2i.LEFT, 2) == t) or (r1 and _around(c, Vector2i.RIGHT, 2) == t) \
		or (_around(c, Vector2i.UP, 1) == t and _around(c, Vector2i.UP, 2) == t)


func _closes_pair(c: int) -> bool:
	for t in board.types:
		if _lines_up(c, t):
			return true
	return false


# ---------------- Clock of the run ----------------

## True while the run's clocks stand still (Eclipse, or the ink waiting for a side).
func freezes() -> bool:
	return eclipse_left > 0.0 or not ink_choice.is_empty()


func tick(real_delta: float, delta: float) -> void:
	if eclipse_left > 0.0 and ink_choice.is_empty():
		eclipse_left = maxf(0.0, eclipse_left - delta)
		if eclipse_left <= 0.0:
			blocks.eclipse_over()
	board.time_stop = eclipse_left > 0.0
	for sid in held.duplicate():
		if not _busy(sid):
			held.erase(sid)
			_fill(sid)
	_tick_ink(real_delta)


# ---------------- Eclipse, Spell Vessel ----------------

func _on_matched(cell: Vector2i, sp: String, _t: int) -> void:
	if sp == "eclipse":
		eclipse_left = ECLIPSE_TIME
		board.time_stop = true
		blocks.eclipse_start(cell)


func _on_cleared(cell: Vector2i, sp: String, t: int, _reason: String) -> void:
	match sp:
		"vessel":
			var sid: String = game.spells.spell_for_symbol(t)
			if sid == "":
				sid = game.spells.order[0]
			blocks.vessel_open(cell, sid)
			if _busy(sid):
				held.append(sid)
			else:
				_fill(sid)
		"livingink":
			var low := cell.y
			while low + 1 < Board.ROWS and (board.grid[low + 1][cell.x] == null or board.grid[low + 1][cell.x].s == Board.S.CLEAR):
				low += 1
			ink_queue.append({"c": cell.x, "under": Board.ROWS - 1 - low, "mark": board.rows_in})
			blocks.ink_spill(cell)
		"eclipse":
			blocks.eclipse_shell(cell)


## Linen Bindings only recharges after its own effect ends (creator, 2026-12-19): the vessel waits for it.
func _busy(sid: String) -> bool:
	return (sid == "linen_wrap" and game.spells.is_wrap_active()) or (sid == "drumming" and game.spells.is_drumming_active())


func _fill(sid: String) -> void:
	if not game.spells.spells.has(sid):
		return   # it left with the spells of the last phase (daily modifier 3)
	game.spells.spells[sid].charge = 100.0
	game.spells.spells[sid].cooldown = 0.0


# ---------------- Living Ink ----------------

## Rows under the ink now (the stack may have risen since it left the board).
func _under(e: Dictionary) -> int:
	return mini(Board.ROWS, int(e.under) + board.rows_in - int(e.mark))


## Rows below the ink where column `c` and its neighbour `n` both hold a block that can trade places.
func ink_rows(c: int, n: int, under: int) -> Array:
	var out := []
	if n < 0 or n >= Board.COLS:
		return out
	for r in range(Board.ROWS - under, Board.ROWS):
		if _tradable(board.grid[r][c]) and _tradable(board.grid[r][n]):
			out.append(r)
	return out


func _tradable(b) -> bool:
	return b != null and b.s == Board.S.IDLE and b.fy >= 0.0 and not (b.sp in INK_BLOCKED) and float(b.bound) <= 0.0 \
		and int(b.walk) == 0 and int(b.wrap_to) == 0


func _tick_ink(real_delta: float) -> void:
	if not ink_choice.is_empty():
		board.running = false
		if game.phase_hold > 0.0:
			game.phase_hold = maxf(game.phase_hold, 0.3)   # a stop of the phase never opens over the choice
		ink_choice.left = float(ink_choice.left) - real_delta
		if float(ink_choice.left) <= 0.0:
			choose_side(best_side(int(ink_choice.c), int(ink_choice.under)))
		return
	if ink_queue.is_empty() or not board.running or board._board_settling() or board.drag_active \
			or game.spells.aiming_spell != "" or game.spells.ankh_phase != "" or game.board_held():
		return
	var e: Dictionary = ink_queue.pop_front()
	var under := _under(e)
	var sides := [-1, 1].filter(func(s): return not ink_rows(int(e.c), int(e.c) + s, under).is_empty())
	if sides.is_empty():
		return
	ink_choice = {"c": int(e.c), "under": under, "left": INK_CHOOSE_TIME}
	if sides.size() == 1:
		choose_side(int(sides[0]))
		return
	board.running = false
	_open_catcher()
	blocks.ink_ask(int(e.c), under)


## A tap anywhere left or right of the ink's column picks that side.
func _open_catcher() -> void:
	_ink_catcher = Control.new()
	_ink_catcher.position.y = -game.layout_y
	_ink_catcher.size = Vector2(720, maxf(1280.0, game.get_viewport().get_visible_rect().size.y))
	_ink_catcher.mouse_filter = Control.MOUSE_FILTER_STOP
	_ink_catcher.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT and not ink_choice.is_empty():
			_ink_catcher.accept_event()
			var at: Vector2 = _ink_catcher.get_global_transform() * ev.position
			if game.hudb_pause != null and game.hudb_pause.get_global_rect().has_point(at):
				game._toggle_pause()   # the pause is not a side
				return
			choose_side(-1 if ev.position.x < column_x(int(ink_choice.c)) else 1))
	game.hud.add_child(_ink_catcher)


## Centre of a column on the screen.
func column_x(c: int) -> float:
	return game.BOARD_POS.x + (float(c) + 0.5) * Board.CELL


## The ink runs to the chosen side: every block below trades places with the one beside it. Lines it forms count as a chain.
func choose_side(side: int) -> void:
	if ink_choice.is_empty():
		return
	var c := int(ink_choice.c)
	var rows := ink_rows(c, c + side, int(ink_choice.under))
	if rows.is_empty():
		side = -side                     # nothing to trade on that side: the ink runs to the other one
		rows = ink_rows(c, c + side, int(ink_choice.under))
	ink_choice = {}
	if _ink_catcher != null:
		_ink_catcher.queue_free()
		_ink_catcher = null
	board.running = not game.paused and not game.choosing_upgrade and not game.game_over
	for i in rows.size():
		var a := Vector2i(c, rows[i])
		var b := Vector2i(c + side, rows[i])
		blocks.trade(int(board.grid[a.y][a.x].uid), int(board.grid[b.y][b.x].uid))
		board._swap_blocks_animated(a, b, 0.14 + 0.05 * i)
		board.grid[a.y][a.x].chain = true
		board.grid[b.y][b.x].chain = true
	blocks.ink_run(c, side, rows)


## Nobody chose in time: the side whose trade puts more blocks in lines (the right one when equal).
func best_side(c: int, under: int) -> int:
	var best := 1
	var best_n := -1
	for side in [1, -1]:
		var rows := ink_rows(c, c + side, under)
		if rows.is_empty():
			continue
		for r in rows:
			_flip(r, c, c + side)
		var n: int = board.find_matches().size()
		for r in rows:
			_flip(r, c, c + side)
		if n > best_n:
			best_n = n
			best = side
	return best


func _flip(r: int, c: int, n: int) -> void:
	var a = board.grid[r][c]
	board.grid[r][c] = board.grid[r][n]
	board.grid[r][n] = a


# ---------------- Numbers of the other cards ----------------

func coins_paid(n: int) -> int:
	return int(ceil(n * OFFERING_MULT)) if level("offering") > 0 else n


func on_drawing(sid: String, grade: String) -> void:
	if level("isis_echo") > 0 and grade == SpellController.GRADE_PERFECT:
		game.spells.spells[sid].charge = minf(100.0, float(game.spells.spells[sid].charge) + ISIS_REFUND)


## Blacksmith's Blow: rocks and mummies destroyed (tap, match, spell or crushed). `n` when only the number is known.
func smash(cells: Array, n := 0) -> void:
	n = maxi(n, cells.size())
	if level("blacksmith") <= 0 or n <= 0 or game.game_over:
		return
	var gold := SMITH_GOLD * n
	var pts := SMITH_POINTS * n
	game.tile_gold += gold
	game.run_gold += gold
	game.score += pts
	game._gain(pts)
	var at: Vector2 = game.BOARD_POS + (board.cell_center(cells[0]) if not cells.is_empty() else Vector2(240, 480))
	game._popup(pts, at)
	game._popup_text(tr("POPUP_GOLD") % gold, at + Vector2(0, 44), 30)
	game._check_phase()


# ---------------- Purse, ledger, run file ----------------

## The coins this run earned so far join the purse (they are paid once: see game_3d._finalize_run and Save.close_suspended).
func bank() -> void:
	Save.shop_coins += unbanked()
	banked = maxi(banked, int(game.run_coins))


func unbanked() -> int:
	return maxi(0, int(game.run_coins) - banked)


## Every step of a visit: the profile first (coins, cards and offers in one file), then the run. A picked spell level only
## exists in the run, so there the run goes first.
func commit(profile_first := true) -> void:
	rev += 1
	Save.shop_ledger = {"uid": uid, "rev": rev, "banked": banked, "data": to_dict()}
	if game.probe_lock:
		return
	if profile_first:
		Save.save_data()
	Save.save_run(RunState.serialize(game))
	if not profile_first:
		Save.save_data()


func to_dict() -> Dictionary:
	var next := {}
	for c in board.next_specials:
		next[str(c)] = board.next_specials[c]
	var queue := ink_queue.map(func(e): return {"c": int(e.c), "under": _under(e)})
	if not ink_choice.is_empty():
		queue.push_front({"c": int(ink_choice.c), "under": int(ink_choice.under)})
	return {"uid": uid, "rev": rev, "owned": owned.duplicate(), "banked": banked, "next_in": next_in.duplicate(),
		"rng": [str(rng.seed), str(rng.state)], "next": next, "eclipse": eclipse_left, "held": held.duplicate(),
		"ink": queue, "visit": visit.duplicate(true)}


func from_dict(d: Dictionary) -> void:
	if d.is_empty():
		return
	var led: Dictionary = Save.shop_ledger
	if int(led.get("uid", -1)) == int(d.get("uid", 0)) and int(led.get("rev", 0)) > int(d.get("rev", 0)):
		d = led.get("data", d)   # the app closed between the two files: the profile holds the last step
		game.shop_pending = false   # that step may be the way out: the older run file still has the fair open
	uid = int(d.get("uid", uid))
	rev = int(d.get("rev", 0))
	banked = int(d.get("banked", 0))
	game.run_coins = maxi(int(game.run_coins), banked)
	owned = _ints(d.get("owned", {}))
	next_in = _ints(d.get("next_in", {}))
	RunState._restore_rng(rng, d.get("rng", []))
	board.next_specials.clear()
	var next: Dictionary = d.get("next", {})
	for c in next:
		board.next_specials[int(c)] = String(next[c])
	eclipse_left = float(d.get("eclipse", 0.0))
	board.time_stop = eclipse_left > 0.0
	held = (d.get("held", []) as Array).duplicate()
	ink_queue = []
	for e in d.get("ink", []):
		ink_queue.append({"c": int(e.c), "under": int(e.under), "mark": board.rows_in})
	visit = (d.get("visit", {}) as Dictionary).duplicate(true)
	if not visit.is_empty():
		game.shop_pending = true
	game._recompute_relic_mods()


static func _ints(d: Dictionary) -> Dictionary:
	var out := {}
	for k in d:
		out[String(k)] = int(d[k])
	return out


# ---------------- The visit ----------------

func visiting() -> bool:
	return visit_ui != null


## Opens the fair, or goes on with the visit the app was closed in. The run stays frozen until `resume_run`.
func open_visit() -> void:
	if visit_ui != null:
		return
	if visit.is_empty():
		if not any_offer():
			game.shop_pending = false
			return
		visit = {"phase": int(game.phase), "offers": [], "sold": [], "ad": true, "entered": false, "level": false, "rng": []}
	bank()
	game.shop_pending = true
	game.choosing_upgrade = true
	board.running = false
	Engine.time_scale = 1.0
	visit_ui = Visit.new()
	visit_ui.open(game, self)


func leave_visit() -> void:
	visit = {}
	game.shop_pending = false
	commit()


## The curtain opened over the board again: the run goes on exactly where it was.
func resume_run() -> void:
	visit_ui.queue_free()
	visit_ui = null
	game._back_to_board()


## The spell of a bought "Spell Level" was picked: back to the fair.
func level_picked() -> void:
	visit.level = false
	visit_ui.unlock()
	commit(false)
