extends RefCounted
## Board rules of Sobek's spells (creator): high_tide, hungry_wave, scaly_block and open_jaws.

const TIDE_TIME := 0.5
## Wait before the first column leaves: water rises, crocodile comes in.
const TIDE_WAIT := 16.0 / 60.0
const CROC_STEP := 0.18
## Curses of Sobek as a boss: times, water rows and the kinds of the two negative blocks of tide_trade.
const TRADE_TIME := 0.6
const RIPTIDE_TIME := 0.45
const RIPTIDE_FLIGHT := 0.32
const AMBUSH_TIME := 2.0
const AMBUSH_BITE := 0.12
const WATER_TIME := 8.0
const WATER_ROWS := 3
const WATER_SLOW := 1.0
const TRADE_KINDS := ["scale", "mummy", "sand", "seal", "metal"]
## Kinds that do not count as a symbol in what the spells report (stone, mummy, seal and ink).
const NO_SYMBOL_SPS := ["scale", "mummy", "seal", "ink"]

signal points_won(points: int, count: int, cell: Vector2i)
signal taken(cell: Vector2i, block: Dictionary, source: String)
signal tide_started(rows: int)
signal tide_ended(count: int)
signal wave_started(col: int, bites: int)
signal wave_bit(cell: Vector2i, left: int)
signal wave_ended(col: int)
signal scaly_made(cell: Vector2i, old: Dictionary, block: Dictionary)
signal croc_started(from: Vector2i, prey: Vector2i)
signal croc_moved(from: Vector2i, to: Vector2i)
signal croc_prey(prey: Vector2i)
signal croc_ended(cell: Vector2i, caught: bool)
signal jaws_changed(on: bool)
signal trade_started(cells: Array)
signal trade_done(cells: Array, kinds: Array)
signal riptide_thrown(row: int)
signal riptide_started(row: int, moves: Array)
signal ambush_started(side: int, cells: Array)
signal ambush_jump(side: int)
signal ambush_ended(count: int)
signal underwater_started()
signal underwater_ended()

var board = null
## Crocodiles walking now (scaly_block): each one keeps its cell, its prey block and what it destroyed.
var crocs: Array = []

var _tide_active := false
var _tide_rows := 0
var _tide_points := 0
var _tide_elapsed := 0.0
var _tide_next_col := 0
var _tide_target_blocks: Array = []
var _tide_blocks: Array = []
var _tide_cells: Array = []

var _wave_col := -1
var _wave_bites := 0

var _jaws_on := false
var _jaws_points := 0

## Curses at work. `slow` keeps the blocks of a slow (under water) player swap by reference until they leave S.SWAP.
var slow: Array = []
var _trade_on := false
var _trade_left := 0.0
var _trade_blocks: Array = []
var _trade_cells: Array = []
## The two negative blocks drawn for the trade at the cast: each {"kind": String, "col": int}.
var trade_falls: Array = []
var _ambush_on := false
var _ambush_left := 0.0
var _ambush_side := 0
var _ambush_blocks: Array = []
var _ambush_cells: Array = []
var _ambush_bite_t := 0.0
var _ambush_taken := 0
var _ambush_jumping := false
var _water_on := false
var _water_left := 0.0
var _rip_on := false
var _rip_left := 0.0
var _rip_row := -1
var _rip_rows_in := 0


func _init(b) -> void:
	board = b


func reset() -> void:
	_tide_active = false
	_tide_rows = 0
	_tide_points = 0
	_tide_elapsed = 0.0
	_tide_next_col = 0
	_tide_target_blocks.clear()
	_tide_blocks.clear()
	_tide_cells.clear()
	_wave_col = -1
	_wave_bites = 0
	crocs.clear()
	_jaws_on = false
	_jaws_points = 0
	clear_curses()


func to_dict() -> Dictionary:
	var tide_cells: Array = []
	for b in _trade_blocks:
		var p: Vector2i = _find_block(b)
		tide_cells.append([p.x, p.y])
	var amb_cells: Array = []
	var amb_pending: Array = []
	if _ambush_on:
		for cell in _ambush_cells:
			var ac: Vector2i = cell
			amb_cells.append([ac.x, ac.y])
		for b in _ambush_blocks:
			var mp: Vector2i = _find_block(b)
			if mp.x >= 0:
				amb_pending.append([mp.x, mp.y])
	var slow_cells: Array = []
	for b in slow:
		var sp: Vector2i = _find_block(b)
		if sp.x >= 0:
			slow_cells.append([sp.x, sp.y])
	return {
		"wave_col": _wave_col, "wave_bites": _wave_bites,
		"tide": {"on": _trade_on, "left": _trade_left, "cells": tide_cells,
			"falls": trade_falls.map(func(f) -> Array: return [String(f.get("kind", "")), int(f.get("col", -1))])},
		"ambush": {"on": _ambush_on, "left": _ambush_left, "side": _ambush_side, "cells": amb_cells,
			"pending": amb_pending, "bite_t": _ambush_bite_t, "taken": _ambush_taken, "jumping": _ambush_jumping},
		"water": {"on": _water_on, "left": _water_left},
		"riptide": {"on": _rip_on, "left": _rip_left, "row": riptide_row()},
		"slow": slow_cells,
	}


func from_dict(d) -> void:
	reset()
	if not (d is Dictionary):
		return
	_wave_col = int(d.get("wave_col", -1))
	_wave_bites = int(d.get("wave_bites", 0))
	if _wave_col < 0 or _wave_col >= board.COLS or _wave_bites <= 0:
		_wave_col = -1
		_wave_bites = 0
	var tide = d.get("tide", {})
	if tide is Dictionary and bool(tide.get("on", false)) and float(tide.get("left", 0.0)) > 0.0:
		var tide_blocks: Array = []
		var tide_cells: Array = []
		var tc = tide.get("cells", [])
		if tc is Array:
			for entry in tc:
				var tp: Vector2i = _cell_of(entry)
				if tp.x < 0 or tp.x >= board.COLS or tp.y < 0 or tp.y >= board.ROWS:
					tide_blocks.append({})
					continue
				var tb = board.grid[tp.y][tp.x]
				if tb == null:
					tide_blocks.append({})
					continue
				tide_blocks.append(tb)
				tide_cells.append(tp)
		_trade_on = true
		_trade_left = float(tide.get("left", 0.0))
		_trade_blocks = tide_blocks
		_trade_cells = tide_cells
		var falls = tide.get("falls", [])
		if falls is Array:
			for entry in falls:
				if not (entry is Array) or entry.size() < 2:
					continue
				var fk: String = String(entry[0])
				var fc: int = int(entry[1])
				if not (fk in TRADE_KINDS):
					continue
				trade_falls.append({"kind": fk, "col": fc})
		if trade_falls.size() != 2:
			_pick_trade_falls()
	var amb = d.get("ambush", {})
	if amb is Dictionary:
		var amb_left: float = float(amb.get("left", 0.0))
		var amb_jumping: bool = bool(amb.get("jumping", false))
		if bool(amb.get("on", false)) and (amb_left > 0.0 or amb_jumping):
			var side: int = int(amb.get("side", 1))
			_ambush_on = true
			_ambush_left = amb_left
			_ambush_side = -1 if side < 0 else 1
			var ac = amb.get("cells", [])
			if ac is Array:
				for entry in ac:
					var ap: Vector2i = _cell_of(entry)
					if ap.x >= 0 and ap.x < board.COLS and ap.y >= 0 and ap.y < board.ROWS:
						_ambush_cells.append(ap)
			var apending = amb.get("pending", [])
			if apending is Array:
				for entry in apending:
					var pp: Vector2i = _cell_of(entry)
					if pp.x < 0 or pp.x >= board.COLS or pp.y < 0 or pp.y >= board.ROWS:
						continue
					var pb = board.grid[pp.y][pp.x]
					if pb != null:
						_ambush_blocks.append(pb)
			_ambush_bite_t = float(amb.get("bite_t", 0.0))
			_ambush_taken = int(amb.get("taken", 0))
			_ambush_jumping = amb_jumping
	var wat = d.get("water", {})
	if wat is Dictionary and bool(wat.get("on", false)) and float(wat.get("left", 0.0)) > 0.0:
		_water_on = true
		_water_left = float(wat.get("left", 0.0))
	var rip = d.get("riptide", {})
	if rip is Dictionary and bool(rip.get("on", false)) and float(rip.get("left", 0.0)) > 0.0:
		var rip_row: int = int(rip.get("row", -1))
		if rip_row >= 0 and rip_row < board.ROWS:
			_rip_on = true
			_rip_left = float(rip.get("left", 0.0))
			_rip_row = rip_row
			_rip_rows_in = board.rows_in
	var sc = d.get("slow", [])
	if sc is Array:
		for entry in sc:
			var spc: Vector2i = _cell_of(entry)
			if spc.x < 0 or spc.x >= board.COLS or spc.y < 0 or spc.y >= board.ROWS:
				continue
			var sb = board.grid[spc.y][spc.x]
			if sb != null:
				slow.append(sb)


func step(delta: float) -> void:
	_step_tide(delta)
	_step_crocs(delta)
	_step_jaws()


# --- take and accounting ---

func take(cell: Vector2i, source: String, pays: bool) -> Dictionary:
	if cell.x < 0 or cell.x >= board.COLS or cell.y < 0 or cell.y >= board.ROWS:
		return {}
	var b = board.grid[cell.y][cell.x]
	if b == null:
		return {}
	if b.s == board.S.CLEAR:
		return {}
	if board._arriving(cell.y, cell.x):
		return {}
	board._remember_destroyed(b)
	board.grid[cell.y][cell.x] = null
	if board.drag_active and board.drag_cell == cell:
		board._drop_drag()
		board._close_drag()
	var r: int = cell.y - 1
	while r >= 0:
		var nb = board.grid[r][cell.x]
		if nb == null or nb.s == board.S.CLEAR:
			break
		nb.chain = true
		r -= 1
	if pays:
		var sp: String = String(b.get("sp", ""))
		if sp == "coin":
			board.coins_cleared.emit([cell])
		elif sp == "gold":
			board.gold_cleared.emit(1)
		elif sp in board.SHOP_SPS:
			board.shop_cleared.emit(cell, sp, int(b.t), "power")
		elif sp == "scale":
			board.scales_cracked.emit(1, 1)
		elif sp == "mummy":
			board.mummies_removed.emit([cell], "power")
	taken.emit(cell, b, source)
	return b


func _account(blocks: Array, center: Vector2, source: String, scores: bool) -> void:
	if blocks.is_empty():
		return
	var symbol_counts := {}
	var radiant_counts := {}
	var symbol: int = -1
	for b in blocks:
		var sp: String = String(b.get("sp", ""))
		if sp in NO_SYMBOL_SPS:
			continue
		var sym: int = int(b.t)
		if symbol < 0:
			symbol = sym
		symbol_counts[sym] = int(symbol_counts.get(sym, 0)) + 1
		if sp == "radiant":
			radiant_counts[sym] = int(radiant_counts.get(sym, 0)) + 1
	if symbol < 0:
		symbol = int(blocks[0].t)
	var n: int = blocks.size()
	if scores:
		board.last_clear_from_move = false
		board.last_duat_blast = false
		board.last_match_music_mult = 1.0
		board.last_match_weak_share = 0.0
		board.last_match_order_points = 0
		board.last_match_puppet_points = 0
		board.last_match_snare_points = 0
		board.last_match_pull_mult = 1.0
		board.blocks_cleared.emit(n, 1, true, center, symbol)
	board.cells_destroyed.emit(n, symbol_counts, radiant_counts, source, false, center)


func _center_of(cells: Array) -> Vector2:
	if cells.is_empty():
		return Vector2.ZERO
	var total := Vector2.ZERO
	for cell in cells:
		var p: Vector2i = cell
		total += board.cell_center(p)
	return total / float(cells.size())


func _find_block(b) -> Vector2i:
	if b == null:
		return Vector2i(-1, -1)
	for r in board.ROWS:
		for c in board.COLS:
			if is_same(board.grid[r][c], b):
				return Vector2i(c, r)
	return Vector2i(-1, -1)


func _contains_block(entries: Array, b) -> bool:
	for rec in entries:
		if is_same(rec[1], b):
			return true
	return false


# --- 1. high_tide ---

func tide_targets(rows: int) -> Array:
	var out: Array = []
	var top: int = maxi(0, board.ROWS - rows)
	for r in range(top, board.ROWS):
		for c in board.COLS:
			var b = board.grid[r][c]
			if b == null:
				continue
			if b.s == board.S.CLEAR:
				continue
			if board._arriving(r, c):
				continue
			if board._is_negative_block(b):
				out.append(Vector2i(c, r))
	return out


func start_tide(rows: int, points: int) -> void:
	if rows <= 0:
		return
	_tide_rows = mini(rows, board.ROWS)
	_tide_points = points
	_tide_active = true
	_tide_elapsed = -TIDE_WAIT
	_tide_next_col = 0
	_tide_target_blocks.clear()
	_tide_blocks.clear()
	_tide_cells.clear()
	for cell in tide_targets(_tide_rows):
		var p: Vector2i = cell
		_tide_target_blocks.append(board.grid[p.y][p.x])
	tide_started.emit(_tide_rows)


func _step_tide(delta: float) -> void:
	if not _tide_active:
		return
	_tide_elapsed += delta
	var per_col: float = TIDE_TIME / float(board.COLS)
	while _tide_next_col < board.COLS and _tide_elapsed >= float(_tide_next_col) * per_col:
		_tide_column(_tide_next_col)
		_tide_next_col += 1
	if _tide_elapsed >= TIDE_TIME:
		while _tide_next_col < board.COLS:
			_tide_column(_tide_next_col)
			_tide_next_col += 1
		var count: int = _tide_blocks.size()
		_account(_tide_blocks, _center_of(_tide_cells), "high_tide", false)
		_tide_active = false
		tide_ended.emit(count)


func _tide_column(c: int) -> void:
	var entries: Array = []
	for b in _tide_target_blocks:
		var p: Vector2i = _find_block(b)
		if p.x != c:
			continue
		entries.append([p, b])
	var top: int = maxi(0, board.ROWS - _tide_rows)
	for r in range(top, board.ROWS):
		var nb = board.grid[r][c]
		if nb == null or nb.s == board.S.CLEAR or board._arriving(r, c):
			continue
		if not board._is_negative_block(nb):
			continue
		if _contains_block(entries, nb):
			continue
		entries.append([Vector2i(c, r), nb])
	for rec in entries:
		var cell: Vector2i = rec[0]
		var blk = rec[1]
		if not is_same(board.grid[cell.y][cell.x], blk):
			cell = _find_block(blk)
			if cell.x != c:
				continue
		var got: Dictionary = take(cell, "high_tide", true)
		if got.is_empty():
			continue
		_tide_blocks.append(got)
		_tide_cells.append(cell)
		points_won.emit(_tide_points, 1, cell)


# --- 2. hungry_wave ---

func deepest(col: int) -> Vector2i:
	if col < 0 or col >= board.COLS:
		return Vector2i(-1, -1)
	for r in range(board.ROWS - 1, -1, -1):
		var b = board.grid[r][col]
		if b == null:
			continue
		if b.s == board.S.CLEAR:
			continue
		if board._arriving(r, col):
			continue
		return Vector2i(col, r)
	return Vector2i(-1, -1)


func wave_active() -> bool:
	return _wave_col >= 0


func wave_cell() -> Vector2i:
	if _wave_col < 0:
		return Vector2i(-1, -1)
	return deepest(_wave_col)


func start_wave(col: int, bites: int) -> bool:
	if col < 0 or col >= board.COLS or bites <= 0:
		return false
	if deepest(col).x < 0:
		return false
	if wave_active():
		end_wave()
	_wave_col = col
	_wave_bites = bites
	wave_started.emit(col, bites)
	return true


func bite() -> bool:
	if not wave_active():
		return false
	var d: Vector2i = deepest(_wave_col)
	if d.x < 0:
		return false
	var b: Dictionary = take(d, "hungry_wave", true)
	if b.is_empty():
		return false
	_account([b], board.cell_center(d), "hungry_wave", true)
	_wave_bites -= 1
	wave_bit.emit(d, _wave_bites)
	if _wave_bites <= 0:
		var col: int = _wave_col
		_wave_col = -1
		_wave_bites = 0
		wave_ended.emit(col)
	return true


func end_wave() -> void:
	if not wave_active():
		return
	var col: int = _wave_col
	_wave_col = -1
	_wave_bites = 0
	wave_ended.emit(col)


func is_wave_target(cell: Vector2i) -> bool:
	return wave_active() and wave_cell() == cell


func tap(cell: Vector2i) -> bool:
	if not wave_active():
		return false
	if wave_cell() != cell:
		return false
	return bite()


func press(pos: Vector2) -> bool:
	if not wave_active():
		return false
	var col: int = int(floor(pos.x / board.CELL))
	if col != _wave_col:
		return false
	var row: int = int(floor((pos.y + board.rise_offset) / board.CELL))
	if row < 0:
		return false
	var d: Vector2i = deepest(_wave_col)
	if d.x < 0:
		return false
	if row > d.y or row >= board.ROWS:
		return bite()
	if row < d.y:
		return false
	var b = board.grid[d.y][d.x]
	if b == null:
		return false
	if float(b.get("bound", 0.0)) > 0.0 or b.s == board.S.FALL or float(b.fy) < 0.0:
		return bite()
	return false


# --- 3. scaly_block ---

func can_make_scaly(cell: Vector2i) -> bool:
	if cell.x < 0 or cell.x >= board.COLS or cell.y < 0 or cell.y >= board.ROWS:
		return false
	var b = board.grid[cell.y][cell.x]
	if b == null:
		return false
	if b.s != board.S.IDLE or float(b.fy) < 0.0:
		return false
	if board._arriving(cell.y, cell.x):
		return false
	if int(b.get("scaly", 0)) > 0:
		return false
	if board._is_negative_block(b):
		return false
	return true


func any_scaly_target() -> bool:
	for r in board.ROWS:
		for c in board.COLS:
			if can_make_scaly(Vector2i(c, r)):
				return true
	return false


func make_scaly(cell: Vector2i, level: int) -> bool:
	if not can_make_scaly(cell):
		return false
	var old: Dictionary = board.grid[cell.y][cell.x]
	var nb: Dictionary = board.new_block(int(old.t), int(old.seed))
	if old.has("uid"):
		nb["uid"] = old["uid"]
	nb.sp = "wild"
	nb.scaly = level
	nb.pop = board.POP_TIME
	board.grid[cell.y][cell.x] = nb
	scaly_made.emit(cell, old, nb)
	return true


func on_match(match_cells: Array) -> void:
	for p in match_cells:
		var cell: Vector2i = p
		if cell.x < 0 or cell.x >= board.COLS or cell.y < 0 or cell.y >= board.ROWS:
			continue
		var b = board.grid[cell.y][cell.x]
		if b == null or int(b.get("scaly", 0)) <= 0:
			continue
		_start_croc(cell, int(b.t), int(b.get("scaly", 0)))


func _croc_points(level: int) -> int:
	if level >= 3:
		return 350
	if level == 2:
		return 250
	return 100


func _is_prey(b, sym: int, cell: Vector2i) -> bool:
	if b == null:
		return false
	if b.s == board.S.CLEAR:
		return false
	if int(b.t) != sym:
		return false
	if not (String(b.get("sp", "")) in board.PAIR_SPS):
		return false
	if board._arriving(cell.y, cell.x):
		return false
	return true


func _nearest_prey(from: Vector2i, sym: int) -> Vector2i:
	var best := Vector2i(-1, -1)
	var best_d: int = 999999
	for r in board.ROWS:
		for c in board.COLS:
			var p := Vector2i(c, r)
			var b = board.grid[r][c]
			if not _is_prey(b, sym, p):
				continue
			var d: int = absi(p.x - from.x) + absi(p.y - from.y)
			if d < best_d or (d == best_d and (p.y > best.y or (p.y == best.y and p.x < best.x))):
				best = p
				best_d = d
	return best


func _start_croc(cell: Vector2i, sym: int, level: int) -> void:
	var prey_cell: Vector2i = _nearest_prey(cell, sym)
	if prey_cell.x < 0:
		croc_ended.emit(cell, false)
		return
	croc_started.emit(cell, prey_cell)
	var cr: Dictionary = {
		"cell": cell, "prey": board.grid[prey_cell.y][prey_cell.x], "prey_cell": prey_cell,
		"sym": sym, "level": level, "t": 0.0, "blocks": [], "cells": [], "caught": false,
	}
	crocs.append(cr)


func _croc_check_prey(cr: Dictionary) -> bool:
	var b = cr.prey
	var p: Vector2i = _find_block(b)
	if p.x < 0 or not _is_prey(b, int(cr.sym), p):
		var np: Vector2i = _nearest_prey(cr.cell, int(cr.sym))
		if np.x < 0:
			return false
		cr.prey = board.grid[np.y][np.x]
		cr.prey_cell = np
		croc_prey.emit(np)
		return true
	cr.prey_cell = p
	return true


func _croc_step(cr: Dictionary) -> bool:
	if not _croc_check_prey(cr):
		cr["caught"] = false
		return true
	var cur: Vector2i = cr.cell
	var target: Vector2i = cr.prey_cell
	var dx: int = target.x - cur.x
	var dy: int = target.y - cur.y
	if dx == 0 and dy == 0:
		var here: Dictionary = take(cur, "scaly_block", true)
		if not here.is_empty():
			cr.blocks.append(here)
			cr.cells.append(cur)
			points_won.emit(_croc_points(int(cr.level)), 1, cur)
		cr["caught"] = true
		return true
	var nxt: Vector2i = cur
	if absi(dx) >= absi(dy) and dx != 0:
		nxt.x += 1 if dx > 0 else -1
	elif dy != 0:
		nxt.y += 1 if dy > 0 else -1
	elif dx != 0:
		nxt.x += 1 if dx > 0 else -1
	var got: Dictionary = take(nxt, "scaly_block", true)
	cr.cell = nxt
	croc_moved.emit(cur, nxt)
	if not got.is_empty():
		cr.blocks.append(got)
		cr.cells.append(nxt)
		points_won.emit(_croc_points(int(cr.level)), 1, nxt)
	if nxt == target:
		cr["caught"] = true
		return true
	return false


func _step_crocs(delta: float) -> void:
	if crocs.is_empty():
		return
	var i: int = crocs.size() - 1
	while i >= 0:
		var cr: Dictionary = crocs[i]
		var alive := true
		if not _croc_check_prey(cr):
			cr["caught"] = false
			alive = false
		if alive:
			cr.t = float(cr.t) + delta
			while float(cr.t) >= CROC_STEP:
				cr.t = float(cr.t) - CROC_STEP
				if _croc_step(cr):
					alive = false
					break
		if not alive:
			_finish_croc(i, bool(cr.get("caught", false)))
		i -= 1


func _finish_croc(index: int, caught: bool) -> void:
	var cr: Dictionary = crocs[index]
	crocs.remove_at(index)
	var cell: Vector2i = cr.cell
	var blocks: Array = cr.blocks
	var cells: Array = cr.cells
	if not blocks.is_empty():
		_account(blocks, _center_of(cells), "scaly_block", false)
	croc_ended.emit(cell, caught)


# --- 4. open_jaws ---

func set_jaws(on: bool, points: int) -> void:
	_jaws_points = points
	if on == _jaws_on:
		return
	_jaws_on = on
	jaws_changed.emit(on)


func _step_jaws() -> void:
	if not _jaws_on:
		return
	var blocks: Array = []
	var cells: Array = []
	var negatives: Array = []
	for c in board.COLS:
		var b = board.grid[0][c]
		if b == null:
			continue
		if b.s != board.S.IDLE or float(b.fy) < 0.0:
			continue
		var cell := Vector2i(c, 0)
		var got: Dictionary = take(cell, "open_jaws", true)
		if got.is_empty():
			continue
		blocks.append(got)
		cells.append(cell)
		if board._is_negative_block(got):
			negatives.append(cell)
	if blocks.is_empty():
		return
	for cell in negatives:
		var p: Vector2i = cell
		points_won.emit(_jaws_points, 0, p)
	_account(blocks, _center_of(cells), "open_jaws", true)


# --- Curses of Sobek as a boss (creator, 2026-12-26) ---

func _cell_of(v) -> Vector2i:
	if v is Array and v.size() >= 2:
		return Vector2i(int(v[0]), int(v[1]))
	return Vector2i(-1, -1)


func _plain_cells() -> Array:
	var out: Array = []
	for r in board.ROWS:
		for c in board.COLS:
			var b = board.grid[r][c]
			if board._horus_plain(b) and not board._arriving(r, c):
				out.append(Vector2i(c, r))
	return out


func _holds_block(arr: Array, b) -> bool:
	for x in arr:
		if is_same(x, b):
			return true
	return false


func _random_plain(exclude: Array):
	var pool: Array = []
	for r in board.ROWS:
		for c in board.COLS:
			var b = board.grid[r][c]
			if b == null or not board._horus_plain(b) or board._arriving(r, c):
				continue
			if _holds_block(exclude, b):
				continue
			pool.append(b)
	if pool.is_empty():
		return null
	return pool[board.rng.randi_range(0, pool.size() - 1)]


# 1. tide_trade

func _can_tide_trade() -> bool:
	if _trade_on:
		return false
	if _plain_cells().size() < 2:
		return false
	for c in board.COLS:
		if board.column_top(c) != 0:
			return true
	return false


func _pick_trade_falls() -> void:
	trade_falls.clear()
	var free_cols: Array = []
	for c in board.COLS:
		if board.column_top(c) != 0:
			free_cols.append(c)
	for i in 2:
		var kind: String = String(TRADE_KINDS[board.rng.randi_range(0, TRADE_KINDS.size() - 1)])
		var col: int = -1
		if free_cols.size() > 1:
			col = int(free_cols.pop_at(board.rng.randi_range(0, free_cols.size() - 1)))
		elif free_cols.size() == 1:
			col = int(free_cols[0])
		trade_falls.append({"kind": kind, "col": col})


func _drop_trade_kind(kind: String, only: Array) -> int:
	match kind:
		"scale":
			return board.drop_scales(1, only)
		"mummy":
			return board.drop_mummies(1, false, [], only)
		"sand":
			return board.drop_sand(1, only)
		"seal":
			return board.drop_seal(1, only)
		"metal":
			return board.drop_metal(1, only)
	return 0


func _cast_tide_trade() -> bool:
	if not _can_tide_trade():
		return false
	var plain: Array = _plain_cells()
	var pairs: Array = []
	for ca in plain:
		var pa: Vector2i = ca
		for d: Vector2i in [Vector2i(1, 0), Vector2i(0, 1)]:
			var qa: Vector2i = pa + d
			if qa.x >= board.COLS or qa.y >= board.ROWS:
				continue
			var bq = board.grid[qa.y][qa.x]
			if not board._horus_plain(bq):
				continue
			if int(board.grid[pa.y][pa.x].t) == int(bq.t):
				pairs.append([pa, qa])
	var chosen: Array = []
	if not pairs.is_empty():
		chosen = pairs[board.rng.randi_range(0, pairs.size() - 1)]
	else:
		var ia: int = board.rng.randi_range(0, plain.size() - 1)
		var fa: Vector2i = plain[ia]
		var rest: Array = []
		for cr in plain:
			var pr: Vector2i = cr
			if pr != fa:
				rest.append(pr)
		var sb: Vector2i = rest[board.rng.randi_range(0, rest.size() - 1)]
		chosen = [fa, sb]
	_trade_blocks.clear()
	_trade_cells.clear()
	for cc in chosen:
		var pc: Vector2i = cc
		_trade_blocks.append(board.grid[pc.y][pc.x])
		_trade_cells.append(pc)
	_trade_on = true
	_trade_left = TRADE_TIME
	_pick_trade_falls()
	trade_started.emit(_trade_cells.duplicate())
	return true


func _step_trade(delta: float) -> void:
	if not _trade_on:
		return
	_trade_left -= delta
	if _trade_left > 0.0:
		return
	_trade_on = false
	var take_cells: Array = []
	var taken: Array = []
	for b in _trade_blocks:
		var target = b
		var p: Vector2i = _find_block(target)
		if not (target is Dictionary) or p.x < 0 or target.s == board.S.CLEAR or String(target.get("sp", "")) != "":
			var exclude: Array = taken.duplicate()
			for other in _trade_blocks:
				exclude.append(other)
			target = _random_plain(exclude)
			if target == null:
				continue
			p = _find_block(target)
			if p.x < 0:
				continue
		var got: Dictionary = take(p, "tide_trade", false)
		if got.is_empty():
			continue
		taken.append(target)
		take_cells.append(p)
	_trade_blocks.clear()
	_trade_cells.clear()
	var kinds: Array = []
	for item in trade_falls:
		var kind: String = String(item.get("kind", ""))
		var col: int = int(item.get("col", -1))
		var before: Array = []
		for c in board.COLS:
			before.append(board.column_top(c))
		var made: int = _drop_trade_kind(kind, [col])
		if made <= 0:
			made = _drop_trade_kind(kind, [])
		if made > 0:
			var landed: int = -1
			for c in board.COLS:
				if board.column_top(c) != int(before[c]):
					landed = c
					break
			item["col"] = landed
			kinds.append(kind)
		else:
			item["col"] = -1
	trade_done.emit(take_cells, kinds)
	trade_falls.clear()


# 2. riptide

func _resting_row(r: int) -> Array:
	var out: Array = []
	for c in board.COLS:
		var b = board.grid[r][c]
		if b == null or b.s != board.S.IDLE or float(b.fy) < 0.0 or board._arriving(r, c):
			continue
		out.append(Vector2i(c, r))
	return out


func _can_riptide() -> bool:
	if _rip_on:
		return false
	for r in board.ROWS:
		if _resting_row(r).size() >= 2:
			return true
	return false


func _pick_riptide_row() -> int:
	var full: Array = []
	var best := -1
	var best_n := 0
	for r in board.ROWS:
		var n: int = _resting_row(r).size()
		if n == board.COLS:
			full.append(r)
		if n > best_n:
			best_n = n
			best = r
	if not full.is_empty():
		return int(full[board.rng.randi_range(0, full.size() - 1)])
	return best if best_n >= 2 else -1


func _derangement(n: int) -> Array:
	var idx: Array = []
	for i in n:
		idx.append(i)
	for attempt in 60:
		for i in range(n - 1, 0, -1):
			var j: int = board.rng.randi_range(0, i)
			var tmp = idx[i]
			idx[i] = idx[j]
			idx[j] = tmp
		var ok := true
		for i in n:
			if int(idx[i]) == i:
				ok = false
				break
		if ok:
			return idx
	var out: Array = []
	for i in n:
		out.append((i + 1) % n)
	return out


func _cast_riptide() -> bool:
	if not _can_riptide():
		return false
	var row: int = _pick_riptide_row()
	if row < 0:
		return false
	_rip_on = true
	_rip_left = RIPTIDE_FLIGHT
	_rip_row = row
	_rip_rows_in = board.rows_in
	riptide_thrown.emit(row)
	return true


func riptide_row() -> int:
	if not _rip_on:
		return -1
	return maxi(0, _rip_row - (board.rows_in - _rip_rows_in))


func _step_riptide(delta: float) -> void:
	if not _rip_on:
		return
	_rip_left -= delta
	if _rip_left <= 0.0:
		var row: int = riptide_row()
		_rip_on = false
		_land_riptide(row)


func _land_riptide(row: int) -> void:
	var cells: Array = _resting_row(row)
	if board.drag_active and board.drag_cell.y == row and cells.has(board.drag_cell):
		board._drop_drag()
		board._close_drag()
	var n: int = cells.size()
	var moves: Array = []
	if n < 2:
		riptide_started.emit(row, moves)
		return
	var perm: Array = _derangement(n)
	var blocks: Array = []
	for i1 in n:
		var from1: Vector2i = cells[i1]
		blocks.append(board.grid[from1.y][from1.x])
	for i2 in n:
		var from2: Vector2i = cells[i2]
		var to2: Vector2i = cells[int(perm[i2])]
		moves.append([from2, to2])
	for i3 in n:
		var to3: Vector2i = cells[int(perm[i3])]
		board.grid[to3.y][to3.x] = blocks[i3]
	for i4 in n:
		var from4: Vector2i = cells[i4]
		var to4: Vector2i = cells[int(perm[i4])]
		var b = blocks[i4]
		var dx: float = float(to4.x - from4.x)
		var dy: float = float(to4.y - from4.y)
		b.s = board.S.SWAP
		b.timer = RIPTIDE_TIME
		b.sw_dur = RIPTIDE_TIME
		b.sx0 = -board.CELL * dx
		b.sx = b.sx0
		b.sy0 = -board.CELL * dy
		b.sy = b.sy0
	riptide_started.emit(row, moves)


# 3. ambush

func is_special(b) -> bool:
	if b == null:
		return false
	if b.s == board.S.CLEAR:
		return false
	if board._is_negative_block(b):
		return false
	if String(b.get("sp", "")) != "":
		return true
	if int(b.get("walk", 0)) > 0 or int(b.get("wrap_to", 0)) > 0 or bool(b.get("burn", false)):
		return true
	if int(b.get("drum", 0)) > 0 or float(b.get("music", 0.0)) > 0.0 or int(b.get("puppet", 0)) > 0:
		return true
	for s in board.taut_strings:
		if is_same(s.get("a"), b) or is_same(s.get("b"), b):
			return true
	return false


func _special_cells() -> Array:
	var out: Array = []
	for r in board.ROWS:
		for c in board.COLS:
			var b = board.grid[r][c]
			if is_special(b):
				out.append(Vector2i(c, r))
	return out


func _can_ambush() -> bool:
	if _ambush_on:
		return false
	return not _special_cells().is_empty()


func _ambush_reset() -> void:
	_ambush_on = false
	_ambush_left = 0.0
	_ambush_side = 0
	_ambush_blocks.clear()
	_ambush_cells.clear()
	_ambush_bite_t = 0.0
	_ambush_taken = 0
	_ambush_jumping = false


func _cast_ambush() -> bool:
	if not _can_ambush():
		return false
	var side: int = -1 if board.rng.randi_range(0, 1) == 0 else 1
	var cells: Array = _special_cells()
	_ambush_on = true
	_ambush_left = AMBUSH_TIME
	_ambush_side = side
	_ambush_blocks = []
	for cell in cells:
		var p: Vector2i = cell
		_ambush_blocks.append(board.grid[p.y][p.x])
	_ambush_cells = cells.duplicate()
	_ambush_bite_t = 0.0
	_ambush_taken = 0
	_ambush_jumping = false
	ambush_started.emit(side, _ambush_cells.duplicate())
	return true


func _next_marked_index() -> int:
	var best := -1
	var best_key := 0
	for i in _ambush_blocks.size():
		var b = _ambush_blocks[i]
		var p: Vector2i = _find_block(b)
		if p.x < 0:
			continue
		var k: int = (p.x if _ambush_side < 0 else (board.COLS - 1 - p.x)) * 100 + p.y
		if best < 0 or k < best_key:
			best = i
			best_key = k
	return best


func _finish_ambush() -> void:
	var count: int = _ambush_taken
	_ambush_reset()
	ambush_ended.emit(count)


func _ambush_bite_once() -> void:
	while not _ambush_blocks.is_empty():
		var idx: int = _next_marked_index()
		if idx < 0:
			break
		var b = _ambush_blocks[idx]
		_ambush_blocks.remove_at(idx)
		var p: Vector2i = _find_block(b)
		if p.x < 0 or not is_special(b):
			continue
		if not take(p, "ambush", false).is_empty():
			_ambush_taken += 1
		if _ambush_blocks.is_empty():
			_finish_ambush()
		return
	_finish_ambush()


func _step_ambush(delta: float) -> void:
	if not _ambush_on:
		return
	if not _ambush_jumping:
		_ambush_left -= delta
		if _ambush_left > 0.0:
			return
		_ambush_jumping = true
		_ambush_bite_t = 0.0
		ambush_jump.emit(_ambush_side)
	_ambush_bite_t -= delta
	while _ambush_on and _ambush_bite_t <= 0.0:
		_ambush_bite_once()
		_ambush_bite_t += AMBUSH_BITE


# 4. underwater

func _can_underwater() -> bool:
	return not _water_on


func _cast_underwater() -> bool:
	if not _can_underwater():
		return false
	_water_on = true
	_water_left = WATER_TIME
	underwater_started.emit()
	return true


func _step_water(delta: float) -> void:
	if not _water_on:
		return
	_water_left -= delta
	if _water_left <= 0.0:
		_water_left = 0.0
		_water_on = false
		underwater_ended.emit()


func _in_water(cell: Vector2i) -> bool:
	return cell.y >= board.ROWS - WATER_ROWS and cell.y < board.ROWS


func swap_time(p: Vector2i, q: Vector2i) -> float:
	if _water_on and (_in_water(p) or _in_water(q)):
		return board.SWAP_TIME + WATER_SLOW
	return board.SWAP_TIME


func is_slow(b) -> bool:
	if b == null or not (b is Dictionary) or b.s != board.S.SWAP:
		return false
	for s in slow:
		if is_same(s, b):
			return true
	return false


func _step_slow() -> void:
	if slow.is_empty():
		return
	var ended := 0
	var i: int = slow.size() - 1
	while i >= 0:
		var b = slow[i]
		var p: Vector2i = _find_block(b)
		if not (b is Dictionary) or p.x < 0 or b.s != board.S.SWAP:
			slow.remove_at(i)
			ended += 1
		i -= 1
	if ended > 0 and board.drag_active and board.running and not board.over:
		board.drag(Vector2(board.drag_px, board.drag_py))


# --- entry points ---

func can_cast(curse: String) -> bool:
	if not board.running or board.over:
		return false
	match curse:
		"tide_trade":
			return _can_tide_trade()
		"riptide":
			return _can_riptide()
		"ambush":
			return _can_ambush()
		"underwater":
			return _can_underwater()
	return false


func cast(curse: String) -> bool:
	if not can_cast(curse):
		return false
	match curse:
		"tide_trade":
			return _cast_tide_trade()
		"riptide":
			return _cast_riptide()
		"ambush":
			return _cast_ambush()
		"underwater":
			return _cast_underwater()
	return false


func clear_curses() -> void:
	_trade_on = false
	_trade_left = 0.0
	_trade_blocks.clear()
	_trade_cells.clear()
	trade_falls.clear()
	_ambush_reset()
	_water_on = false
	_water_left = 0.0
	_rip_on = false
	_rip_left = 0.0
	_rip_row = -1
	_rip_rows_in = 0
	slow.clear()


func step_curses(delta: float) -> void:
	_step_trade(delta)
	_step_ambush(delta)
	_step_water(delta)
	_step_riptide(delta)
