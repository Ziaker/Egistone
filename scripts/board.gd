class_name Board
extends Control
## Tabuleiro: pilha que sobe, troca horizontal por arraste, matches, gravidade, chains e combos.

signal blocks_cleared(count: int, chain_level: int, from_power: bool, center: Vector2)
signal chain_finished(chain_level: int)
signal topped_out

const COLS := 6
const ROWS := 12
const CELL := 80.0
const SWAP_TIME := 0.08
const CLEAR_TIME := 0.45
const CLEAR_STAGGER := 0.05
const FALL_STEP := 0.05
const HANG_TIME := 0.25          # bloco flutua antes de cair (ajustável)
const GRACE_TIME := 1.6
const MAX_STOP := 4.0
const DRAG_LEAN := 0.3           # quanto o bloco arrastado acompanha o dedo (fração da célula)

enum S { IDLE, SWAP, FALL, CLEAR }

var grid: Array = []
var next_row: Array = []
var next_seeds: Array = []
var types := 5
var rise_offset := 0.0
var rise_speed := 10.0
var rise_mult := 1.0
var rise_pause := 0.0
var running := true
var over := false
var grace := 0.0
var chain := 1
var rng := RandomNumberGenerator.new()
var drag_active := false
var drag_cell := Vector2i(-1, -1)
var drag_px := 0.0
var anim_time := 0.0
var colors: Array = [Color("d9452f"), Color("e3b23c"), Color("3d9a4b"), Color("2db3ab"), Color("2f5fc8"), Color("8e4fc2")]
var particles: Array = []
var _styles := {}
var _flash: StyleBoxFlat


func _init() -> void:
	custom_minimum_size = Vector2(COLS * CELL, ROWS * CELL)
	size = custom_minimum_size
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_STOP
	_empty_grid()
	for c in COLS:
		next_row.append(c % types)
		next_seeds.append(c * 7919)


func _empty_grid() -> void:
	grid.clear()
	for r in ROWS:
		var row := []
		row.resize(COLS)
		grid.append(row)


func new_block(t: int, seed_value: int = -1) -> Dictionary:
	if seed_value < 0:
		seed_value = rng.randi()
	return {"t": t, "s": S.IDLE, "timer": 0.0, "chain": false, "sx": 0.0, "sx0": 0.0,
		"fy": 0.0, "fall": 0.0, "seed": seed_value}


## Pilha inicial com alturas irregulares e sem matches prontos.
func setup(seed_value: int = -1, start_height: int = 6) -> void:
	if seed_value >= 0:
		rng.seed = seed_value
	else:
		rng.randomize()
	_empty_grid()
	over = false
	grace = 0.0
	chain = 1
	rise_offset = 0.0
	var max_h := start_height + 1
	for r in range(ROWS - 1, ROWS - 1 - max_h, -1):
		for c in COLS:
			grid[r][c] = new_block(_pick_type(r, c))
	for c in COLS:
		var h := rng.randi_range(start_height - 2, max_h)
		for r in range(0, ROWS - h):
			grid[r][c] = null
	_new_next_row()


func _type_at(r: int, c: int) -> int:
	if r < 0 or r >= ROWS or c < 0 or c >= COLS:
		return -1
	var b = grid[r][c]
	return -1 if b == null else b.t


func _pick_type(r: int, c: int) -> int:
	var t := 0
	for i in 40:
		t = rng.randi_range(0, types - 1)
		if c >= 2 and _type_at(r, c - 1) == t and _type_at(r, c - 2) == t:
			continue
		if _type_at(r + 1, c) == t and _type_at(r + 2, c) == t:
			continue
		break
	return t


func _gen_next_row() -> Array:
	var row := []
	for c in COLS:
		var t := 0
		for i in 40:
			t = rng.randi_range(0, types - 1)
			if c >= 2 and row[c - 1] == t and row[c - 2] == t:
				continue
			if _type_at(ROWS - 1, c) == t and _type_at(ROWS - 2, c) == t:
				continue
			break
		row.append(t)
	return row


func _new_next_row() -> void:
	next_row = _gen_next_row()
	next_seeds.clear()
	for c in COLS:
		next_seeds.append(rng.randi())


func _process(delta: float) -> void:
	if running and not over:
		step(delta)
	anim_time += delta
	_update_particles(delta)
	queue_redraw()


func step(delta: float) -> void:
	if over:
		return
	_update_swaps(delta)
	_update_clears(delta)
	_update_gravity(delta)
	_start_matches()
	_update_chain_flags()
	_update_rise(delta)


func _update_swaps(delta: float) -> void:
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.s != S.SWAP:
				continue
			b.timer -= delta
			if b.timer <= 0.0:
				b.s = S.IDLE
				b.sx = 0.0
			else:
				b.sx = b.sx0 * (b.timer / SWAP_TIME)


func _update_clears(delta: float) -> void:
	var removed := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.CLEAR:
				b.timer -= delta
				if b.timer <= 0.0:
					removed.append(Vector2i(c, r))
	for p in removed:
		burst(cell_center(p), colors[grid[p.y][p.x].t])
		grid[p.y][p.x] = null
	# Blocos acima de um bloco removido podem gerar chain ao cair.
	for p in removed:
		var r: int = p.y - 1
		while r >= 0:
			var b = grid[r][p.x]
			if b == null or b.s == S.CLEAR:
				break
			b.chain = true
			r -= 1


func _update_gravity(delta: float) -> void:
	for r in range(ROWS - 2, -1, -1):
		for c in COLS:
			var b = grid[r][c]
			if b == null or b.s == S.SWAP or b.s == S.CLEAR:
				continue
			var below = grid[r + 1][c]
			var below_falling: bool = below != null and below.s == S.FALL
			if below == null or below_falling:
				if b.s != S.FALL:
					b.s = S.FALL
					# Começa flutuando; se o de baixo já cai, acompanha o mesmo ritmo.
					b.fall = below.fall if below_falling else -HANG_TIME
				b.fall += delta
				if below == null and b.fall >= FALL_STEP:
					b.fall -= FALL_STEP
					grid[r + 1][c] = b
					grid[r][c] = null
					b.fy = -CELL
			elif b.s == S.FALL:
				b.s = S.IDLE
				b.fall = 0.0
	for c in COLS:
		var b = grid[ROWS - 1][c]
		if b != null and b.s == S.FALL:
			b.s = S.IDLE
			b.fall = 0.0
	var fy_speed := CELL / FALL_STEP
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.fy < 0.0:
				b.fy = minf(0.0, b.fy + fy_speed * delta)


func _idle_type(r: int, c: int) -> int:
	var b = grid[r][c]
	if b == null or b.s != S.IDLE:
		return -1
	return b.t


## Retorna as células (Vector2i) que formam linhas de 3+ iguais entre blocos parados.
func find_matches() -> Dictionary:
	var mark := {}
	for r in ROWS:
		var c := 0
		while c < COLS:
			var t := _idle_type(r, c)
			if t < 0:
				c += 1
				continue
			var e := c + 1
			while e < COLS and _idle_type(r, e) == t:
				e += 1
			if e - c >= 3:
				for k in range(c, e):
					mark[Vector2i(k, r)] = true
			c = e
	for c in COLS:
		var r := 0
		while r < ROWS:
			var t := _idle_type(r, c)
			if t < 0:
				r += 1
				continue
			var e := r + 1
			while e < ROWS and _idle_type(e, c) == t:
				e += 1
			if e - r >= 3:
				for k in range(r, e):
					mark[Vector2i(c, k)] = true
			r = e
	return mark


func _start_matches() -> void:
	var mark := find_matches()
	if mark.is_empty():
		return
	var is_chain := false
	for p in mark:
		if grid[p.y][p.x].chain:
			is_chain = true
	if is_chain:
		chain += 1
	var n := mark.size()
	var center := _mark_clear(mark.keys())
	var lvl := chain if is_chain else 1
	if n > 3:
		rise_pause = minf(MAX_STOP, rise_pause + 0.4 * (n - 3))
	if lvl > 1:
		rise_pause = minf(MAX_STOP, rise_pause + 1.0)
	blocks_cleared.emit(n, lvl, false, center)


func _mark_clear(cells: Array) -> Vector2:
	if cells.is_empty():
		return Vector2.ZERO
	cells.sort_custom(func(a, b): return a.y < b.y or (a.y == b.y and a.x < b.x))
	var center := Vector2.ZERO
	var i := 0
	for p in cells:
		var b = grid[p.y][p.x]
		b.s = S.CLEAR
		b.timer = CLEAR_TIME + mini(i, 12) * CLEAR_STAGGER
		b.chain = false
		b.fall = 0.0
		b.sx = 0.0
		center += cell_center(p)
		i += 1
	return center / cells.size()


func _update_chain_flags() -> void:
	var active := false
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null:
				continue
			if b.s == S.CLEAR:
				active = true
				continue
			if not b.chain:
				continue
			if b.s == S.IDLE:
				var supported := r == ROWS - 1
				if not supported:
					var below = grid[r + 1][c]
					supported = below != null and below.s != S.CLEAR and below.s != S.FALL
				if supported:
					b.chain = false
					continue
			active = true
	if not active and chain > 1:
		var finished := chain
		chain = 1
		chain_finished.emit(finished)


func any_clearing() -> bool:
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.CLEAR:
				return true
	return false


func row_occupied(r: int) -> bool:
	for c in COLS:
		if grid[r][c] != null:
			return true
	return false


func in_danger() -> bool:
	for r in 3:
		if row_occupied(r):
			return true
	return false


func _update_rise(delta: float) -> void:
	if rise_pause > 0.0:
		rise_pause = maxf(0.0, rise_pause - delta)
		return
	if any_clearing():
		return
	if row_occupied(0):
		grace += delta
		if grace >= GRACE_TIME:
			over = true
			drag_active = false
			topped_out.emit()
		return
	grace = 0.0
	rise_offset += rise_speed * rise_mult * delta
	if rise_offset >= CELL:
		_shift_up()


func _shift_up() -> void:
	for r in range(0, ROWS - 1):
		grid[r] = grid[r + 1]
	var row := []
	for c in COLS:
		row.append(new_block(next_row[c], next_seeds[c]))
	grid[ROWS - 1] = row
	rise_offset = maxf(0.0, rise_offset - CELL)
	if row_occupied(0):
		rise_offset = 0.0
	if drag_active:
		drag_cell.y -= 1
		if drag_cell.y < 0:
			drag_active = false
	_new_next_row()


## Subida manual (swipe no pilar): sobe uma fileira na hora, se houver espaço.
func raise_now() -> bool:
	if over or not running or row_occupied(0) or any_clearing():
		return false
	rise_pause = 0.0
	_shift_up()
	rise_offset = 0.0
	return true


func _swappable(b) -> bool:
	return b == null or b.s == S.IDLE or b.s == S.SWAP


## Troca (r, c) com (r, c + 1). Pode trocar perto de blocos caindo, inclusive
## colocar um bloco embaixo de outro que está flutuando.
func try_swap(r: int, c: int) -> bool:
	if over or r < 0 or r >= ROWS or c < 0 or c + 1 >= COLS:
		return false
	var a = grid[r][c]
	var b = grid[r][c + 1]
	if a == null and b == null:
		return false
	if not _swappable(a) or not _swappable(b):
		return false
	grid[r][c] = b
	grid[r][c + 1] = a
	if a != null:
		a.s = S.SWAP
		a.timer = SWAP_TIME
		a.sx0 = -CELL
		a.sx = -CELL
	if b != null:
		b.s = S.SWAP
		b.timer = SWAP_TIME
		b.sx0 = CELL
		b.sx = CELL
	return true


func idle_counts() -> Array:
	var counts := []
	counts.resize(6)
	counts.fill(0)
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.IDLE:
				counts[b.t] += 1
	return counts


func _cells_of_type(t: int) -> Array:
	var cells := []
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b != null and b.s == S.IDLE and b.t == t:
				cells.append(Vector2i(c, r))
	return cells


func _is_idle(r: int, c: int) -> bool:
	if r < 0 or r >= ROWS or c < 0 or c >= COLS:
		return false
	var b = grid[r][c]
	return b != null and b.s == S.IDLE


## Destrói as células dadas (só blocos parados) como efeito de poder/item.
func destroy_cells(cells: Array, silent: bool = false) -> int:
	var valid := []
	for p in cells:
		if _is_idle(p.y, p.x) and not valid.has(p):
			valid.append(p)
	if valid.is_empty():
		return 0
	var center := _mark_clear(valid)
	if not silent:
		blocks_cleared.emit(valid.size(), 1, true, center)
	return valid.size()


# ---------------- Poderes dos deuses ----------------

## Rá: destrói todos os blocos do símbolo mais comum.
func power_clear_most_common() -> int:
	var counts := idle_counts()
	var best := -1
	for t in counts.size():
		if counts[t] > 0 and (best < 0 or counts[t] > counts[best]):
			best = t
	if best < 0:
		return 0
	return destroy_cells(_cells_of_type(best))


## Ísis: transforma o símbolo mais raro (presente) no mais comum.
func power_transmute() -> int:
	var counts := idle_counts()
	var most := -1
	var least := -1
	for t in counts.size():
		if counts[t] <= 0:
			continue
		if most < 0 or counts[t] > counts[most]:
			most = t
	for t in counts.size():
		if counts[t] <= 0 or t == most:
			continue
		if least < 0 or counts[t] < counts[least]:
			least = t
	if most < 0 or least < 0:
		return 0
	var cells := _cells_of_type(least)
	for p in cells:
		grid[p.y][p.x].t = most
	return cells.size()


func top_idle_row() -> int:
	for r in ROWS:
		for c in COLS:
			if _is_idle(r, c):
				return r
	return -1


## Anúbis (e o retry): destrói as n fileiras mais altas que têm blocos parados.
func power_clear_top(n: int, silent: bool = false) -> int:
	var top := top_idle_row()
	if top < 0:
		return 0
	var cells := []
	for r in range(top, mini(ROWS, top + n)):
		for c in COLS:
			cells.append(Vector2i(c, r))
	return destroy_cells(cells, silent)


## Continuar depois de perder: limpa o topo e congela a subida.
func revive() -> void:
	over = false
	grace = 0.0
	power_clear_top(4, true)
	rise_pause = 3.0


# ---------------- Itens que caem do céu ----------------

func column_top(c: int) -> int:
	for r in ROWS:
		if grid[r][c] != null:
			return r
	return -1


func column_height(c: int) -> int:
	var t := column_top(c)
	return 0 if t < 0 else ROWS - t


## Célula alvo de um item tocado: se o ponto está vazio, usa o bloco mais alto da coluna.
func item_target(cell: Vector2i) -> Vector2i:
	if cell.x < 0 or cell.x >= COLS:
		return Vector2i(-1, -1)
	if cell.y >= 0 and cell.y < ROWS and grid[cell.y][cell.x] != null:
		return cell
	var t := column_top(cell.x)
	if t < 0:
		return Vector2i(-1, -1)
	if cell.y >= 0 and cell.y > t:
		return Vector2i(cell.x, cell.y)
	return Vector2i(cell.x, t)


func apply_item(id: String, cell: Vector2i) -> int:
	var tg := item_target(cell)
	match id:
		"raio_solar":
			if tg.x < 0:
				return 0
			var cells := []
			for r in ROWS:
				cells.append(Vector2i(tg.x, r))
			return destroy_cells(cells)
		"disco_flamejante":
			if tg.x < 0:
				return 0
			var cells := []
			for c in COLS:
				cells.append(Vector2i(c, tg.y))
			return destroy_cells(cells)
		"chuva_fogo":
			var top := top_idle_row()
			if top < 0:
				return 0
			var pool := []
			for r in range(top, mini(ROWS, top + 4)):
				for c in COLS:
					if _is_idle(r, c):
						pool.append(Vector2i(c, r))
			var pick := []
			for i in 6:
				if pool.is_empty():
					break
				pick.append(pool.pop_at(rng.randi_range(0, pool.size() - 1)))
			return destroy_cells(pick)
		"no_tyet":
			if tg.x < 0 or not _is_idle(tg.y, tg.x):
				return 0
			var t: int = grid[tg.y][tg.x].t
			var n := 0
			for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
				var p: Vector2i = tg + d
				if _is_idle(p.y, p.x):
					grid[p.y][p.x].t = t
					n += 1
			return n
		"agua_nilo":
			return power_clear_top(1)
		"asas_isis":
			return level_stack()
		"mangual":
			if tg.x < 0:
				return 0
			var cells := []
			for dr in [-1, 0, 1]:
				for dc in [-1, 0, 1]:
					cells.append(Vector2i(tg.x + dc, tg.y + dr))
			return destroy_cells(cells)
		"balanca_maat":
			var best := -1
			for c in COLS:
				if column_height(c) > 0 and (best < 0 or column_height(c) > column_height(best)):
					best = c
			if best < 0:
				return 0
			var cells := []
			for r in ROWS:
				cells.append(Vector2i(best, r))
			return destroy_cells(cells)
		"jarro_canopico":
			var top := top_idle_row()
			if top < 0:
				return 0
			var counts := {}
			for r in range(top, mini(ROWS, top + 4)):
				for c in COLS:
					if _is_idle(r, c):
						var t: int = grid[r][c].t
						counts[t] = counts.get(t, 0) + 1
			var most := -1
			for t in counts:
				if most < 0 or counts[t] > counts[most]:
					most = t
			var cells := []
			for r in range(top, mini(ROWS, top + 4)):
				for c in COLS:
					if _is_idle(r, c) and grid[r][c].t == most:
						cells.append(Vector2i(c, r))
			return destroy_cells(cells)
	return 0


## Asas de Ísis: passa blocos do topo das colunas mais altas para as mais baixas.
func level_stack() -> int:
	var moves := 0
	for i in 40:
		var hi := -1
		var lo := -1
		for c in COLS:
			var top := column_top(c)
			if top >= 0 and not _is_idle(top, c):
				continue
			if hi < 0 or column_height(c) > column_height(hi):
				hi = c
			if lo < 0 or column_height(c) < column_height(lo):
				lo = c
		if hi < 0 or lo < 0 or column_height(hi) - column_height(lo) <= 1:
			break
		var from_r := column_top(hi)
		var b = grid[from_r][hi]
		grid[from_r][hi] = null
		var to_r := column_top(lo)
		to_r = ROWS - 1 if to_r < 0 else to_r - 1
		grid[to_r][lo] = b
		b.fy = -CELL * 0.6
		moves += 1
	return moves


# ---------------- Partículas ----------------

func burst(at: Vector2, col: Color, amount: int = 10) -> void:
	for i in amount:
		var gold := i % 2 == 0
		var a := rng.randf_range(0.0, TAU)
		var sp := rng.randf_range(80.0, 260.0)
		particles.append({
			"p": at + Vector2(rng.randf_range(-20, 20), rng.randf_range(-20, 20)),
			"v": Vector2(cos(a), sin(a)) * sp + Vector2(0, -120),
			"life": rng.randf_range(0.45, 0.8), "max": 0.8,
			"col": Color("ffd86a") if gold else col.lightened(0.2),
			"size": rng.randf_range(2.5, 4.5) if gold else rng.randf_range(4.0, 7.0),
			"sq": not gold,
		})


func _update_particles(delta: float) -> void:
	var keep := []
	for q in particles:
		q.life -= delta
		if q.life <= 0.0:
			continue
		q.v.y += 520.0 * delta
		q.p += q.v * delta
		keep.append(q)
	particles = keep


# ---------------- Entrada (arrastar) ----------------

func cell_center(p: Vector2i) -> Vector2:
	return Vector2(p.x * CELL + CELL * 0.5, p.y * CELL - rise_offset + CELL * 0.5)


func pos_to_cell(pos: Vector2) -> Vector2i:
	var c := int(floor(pos.x / CELL))
	var r := int(floor((pos.y + rise_offset) / CELL))
	if c < 0 or c >= COLS or r < 0 or r >= ROWS:
		return Vector2i(-1, -1)
	return Vector2i(c, r)


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			press(event.position)
		else:
			drag_active = false
		accept_event()
	elif event is InputEventMouseMotion and drag_active:
		drag(event.position)
		accept_event()


func press(pos: Vector2) -> void:
	if not running or over:
		return
	var cell := pos_to_cell(pos)
	if cell.x < 0:
		return
	var b = grid[cell.y][cell.x]
	if b == null or b.s == S.CLEAR or b.s == S.FALL:
		return
	drag_active = true
	drag_cell = cell
	drag_px = pos.x


func drag(pos: Vector2) -> void:
	if not running or over:
		drag_active = false
		return
	drag_px = pos.x
	var target := clampi(int(floor(pos.x / CELL)), 0, COLS - 1)
	var guard := 0
	while target != drag_cell.x and guard < COLS:
		guard += 1
		if drag_cell.y < 0 or grid[drag_cell.y][drag_cell.x] == null:
			drag_active = false
			return
		var dir := 1 if target > drag_cell.x else -1
		var left := mini(drag_cell.x, drag_cell.x + dir)
		if try_swap(drag_cell.y, left):
			drag_cell.x += dir
		else:
			break


# ---------------- Desenho ----------------

func _tile_styles(t: int) -> Array:
	if not _styles.has(t):
		var base: Color = colors[t]
		var outer := StyleBoxFlat.new()
		outer.bg_color = base.darkened(0.6)
		outer.set_corner_radius_all(12)
		outer.anti_aliasing = true
		var inner := StyleBoxFlat.new()
		inner.bg_color = base.darkened(0.08)
		inner.set_corner_radius_all(10)
		inner.border_width_top = 3
		inner.border_width_left = 2
		inner.border_color = base.lightened(0.3)
		inner.anti_aliasing = true
		_styles[t] = [outer, inner]
	return _styles[t]


func _draw() -> void:
	draw_rect(Rect2(Vector2.ZERO, size), Color("1b130c"))
	for c in COLS:
		if c % 2 == 0:
			draw_rect(Rect2(c * CELL, 0, CELL, size.y), Color(1, 0.9, 0.7, 0.03))
	var danger_cols := {}
	if in_danger():
		var a := 0.14 + 0.1 * sin(anim_time * 8.0)
		draw_rect(Rect2(0, 0, size.x, CELL * 3), Color(0.9, 0.12, 0.05, a))
		for c in COLS:
			var t := column_top(c)
			if t >= 0 and t <= 2:
				danger_cols[c] = true
	for r in ROWS:
		for c in COLS:
			var b = grid[r][c]
			if b == null:
				continue
			var p := Vector2(c * CELL + b.sx, r * CELL - rise_offset + b.fy)
			if danger_cols.has(c) and b.s == S.IDLE:
				p.y -= absf(sin(anim_time * 9.0 + c * 0.9)) * 6.0
			if drag_active and Vector2i(c, r) == drag_cell and b.s == S.IDLE:
				p.x += clampf(drag_px - (c * CELL + CELL * 0.5), -CELL * DRAG_LEAN, CELL * DRAG_LEAN)
			_draw_block(p, b.t, b, b.seed)
	for c in COLS:
		var p := Vector2(c * CELL, ROWS * CELL - rise_offset)
		_draw_block(p, next_row[c], null, next_seeds[c])
		draw_rect(Rect2(p, Vector2(CELL, CELL)), Color(0, 0, 0, 0.6))
	if drag_active and drag_cell.y >= 0:
		var b = grid[drag_cell.y][drag_cell.x]
		if b != null:
			var p := Vector2(drag_cell.x * CELL + b.sx, drag_cell.y * CELL - rise_offset + b.fy)
			if b.s == S.IDLE:
				p.x += clampf(drag_px - (drag_cell.x * CELL + CELL * 0.5), -CELL * DRAG_LEAN, CELL * DRAG_LEAN)
			draw_rect(Rect2(p + Vector2(1, 1), Vector2(CELL - 2, CELL - 2)), Ui.GOLD, false, 4.0)
	for q in particles:
		var col: Color = q.col
		col.a = clampf(q.life / 0.5, 0.0, 1.0)
		if q.sq:
			draw_rect(Rect2(q.p - Vector2(q.size, q.size) * 0.5, Vector2(q.size, q.size)), col)
		else:
			draw_circle(q.p, q.size, col)


func _draw_block(pos: Vector2, t: int, b, seed_value: int) -> void:
	var rect := Rect2(pos + Vector2(3, 3), Vector2(CELL - 6, CELL - 6))
	var k := 1.0
	if b != null and b.s == S.CLEAR and b.timer < 0.15:
		k = maxf(0.0, b.timer / 0.15)
		if k <= 0.05:
			return
		rect = rect.grow(-(1.0 - k) * rect.size.x * 0.5)
	var st := _tile_styles(t)
	draw_style_box(st[0], rect)
	var face := Rect2(rect.position + Vector2(3, 2), rect.size - Vector2(6, 8))
	draw_style_box(st[1], face)
	var base: Color = colors[t]
	# Textura de pedra: pintas claras e escuras fixas por bloco.
	if k >= 1.0:
		var h := seed_value
		for i in 7:
			h = (h * 1103515245 + 12345) & 0x7fffffff
			var fx := 6.0 + float(h % 1000) / 1000.0 * (face.size.x - 12.0)
			h = (h * 1103515245 + 12345) & 0x7fffffff
			var fy := 6.0 + float(h % 1000) / 1000.0 * (face.size.y - 12.0)
			var dark := i % 2 == 0
			draw_circle(face.position + Vector2(fx, fy), 1.6 + float(i % 3) * 0.6,
				Color(0, 0, 0, 0.16) if dark else Color(1, 1, 1, 0.12))
	# Hieróglifo entalhado: sulco escuro, borda clara embaixo e incrustação creme.
	var c := face.get_center()
	var s := CELL * 0.27 * k
	var groove := base.darkened(0.6)
	Ui.draw_symbol(self, c + Vector2(0, 2.0 * k), t, s * 1.08, base.lightened(0.35), base.lightened(0.35))
	Ui.draw_symbol(self, c, t, s * 1.12, groove, groove)
	Ui.draw_symbol(self, c, t, s, Color("f3e6c8"), base.darkened(0.25))
	if b != null and b.s == S.CLEAR and fmod(anim_time * 14.0, 2.0) < 1.0:
		if _flash == null:
			_flash = StyleBoxFlat.new()
			_flash.bg_color = Color(1, 1, 0.9, 0.55)
			_flash.set_corner_radius_all(12)
		draw_style_box(_flash, rect)
