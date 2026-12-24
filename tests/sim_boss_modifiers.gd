extends SceneTree
## Simulates the fight against Anubis (or Ra: `--boss ra`) with each daily modifier (GDD §8.2 / §8.4), to find the ones that make it impossible.
## The rules are the real board and the real curses; the player is a bot (one move every MOVE s, taps mummies when it has no
## match, levels the tallest column when it gets high, one spell that clears a column every SPELL s). It has no human
## planning: compare each row with the baseline. `--mods 1,9` and `--fight 0|1` run one case (tools/sim_boss_modifiers.py
## runs many in parallel); `--sets "1|5|1,9"` many in one go, `--limit` the seconds of a fight. The points of every fight are
## printed too: the share of fights over any goal comes from them.
## `--smart` plays like a person who plans, `--miss 0.1` gets one move in ten wrong: the times of the stars come from it.
## Run: godot --headless --path . -s res://tests/sim_boss_modifiers.gd -- --fresh [--runs 24] [--move 0.8] [--mods 1,9] [--fight 0]

const DT := 1.0 / 30.0
const SPELL := 8.0           # s between two spells of the bot (docs/decisions.md §21)
const SEQ := 2.0
const CURSES := {"anubis": ["scorch", "bind", "doom", "blue"], "ra": ["zenith", "sunrise", "eye", "falcon"]}
## [name, target points, seconds per row]. The boss day of the daily event plays at level 3, with the six symbols
const FIGHTS := [["Provacao de Ra", 4000, 12.36], ["Infinito fase 10", 15000, 2.21], ["Provacao de Anubis", 6000, 10.71]]
const MODS := [[], [1], [2], [4], [5], [6], [8], [9], [10], [11], [12], [13], [14], [15], [1, 9], [6, 9], [1, 6]]


var runs := 24
var boss := "anubis"
var smart := false
var miss := 0.0              # share of the moves that match nothing, like a person who gets it wrong
var limit := 420.0            # s the bot plays at most
var target_over := 0          # points of the fight, instead of the ones in FIGHTS
var move_every := 0.8
var cases: Array = MODS
var fights: Array = FIGHTS
var b
var mods: Array = []
var score := 0
var seq := 0
var seq_t := 0.0
var shuffle_due := false


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--runs":
			runs = int(a[i + 1])
		if a[i] == "--move":
			move_every = float(a[i + 1])
		if a[i] == "--boss":
			boss = a[i + 1]
		if a[i] == "--smart":
			smart = true
		if a[i] == "--miss":
			miss = float(a[i + 1])
		if a[i] == "--target":
			target_over = int(a[i + 1])
		if a[i] == "--limit":
			limit = float(a[i + 1])
		if a[i] == "--sets":
			cases = []
			for one: String in a[i + 1].split("|"):
				cases.append(Array(one.split(",", false)).filter(func(x): return x.is_valid_int()).map(func(x): return int(x)))
		if a[i] == "--fight":
			fights = [FIGHTS[int(a[i + 1])]]
		if a[i] == "--mods":
			var one := []
			for x in a[i + 1].split(",", false):
				if x.is_valid_int():
					one.append(int(x))
			cases = [one]
	for f in fights:
		print("== %s: %d pontos, %.2f s por fileira, 1 jogada a cada %.2f s" % [f[0], f[1], f[2], move_every])
		for m in cases:
			var wins := 0
			var t_win := 0.0
			var share := 0.0
			var metal := 0.0
			var times := []
			var points := []
			var clock := Time.get_ticks_msec()
			for r in runs:
				var res := _fight(m, target_over if target_over > 0 else int(f[1]), float(f[2]), 1000 + r)
				wins += int(res[0])
				t_win += float(res[1]) if res[0] else 0.0
				if res[0]:
					times.append(int(res[1]))
				share += float(res[2])
				metal += float(res[3])
				points.append(score)
			print("mods %-8s vitorias %3d%%  tempo medio %4.0f s  pontos medios %3d%%  metais no fim %4.1f  (%.1f s por luta)" % [str(m), 100 * wins / runs,
				t_win / maxf(1.0, wins), int(100.0 * share / runs), metal / runs, (Time.get_ticks_msec() - clock) / 1000.0 / runs])
			times.sort()
			print("mods %-8s tempos %s" % [str(m), times])
			print("pontos %s %s" % [str(m), str(points)])
	quit()


func _on_cleared(count: int, lvl: int, power: bool, _c: Vector2, _s: int) -> void:
	var pts := count * 10.0 + maxi(0, count - 3) * 30.0 + (50.0 * lvl * lvl if lvl >= 2 else 0.0)
	if power:
		score += int(pts * 0.25)
		return
	var open := seq > 0 and seq_t > 0.0
	if open or b.last_clear_from_move:
		if not (open and b.last_clear_same_move):
			seq = seq + 1 if open else 1
		seq_t = SEQ
		pts *= float(1 << mini(seq - 1, 10))
	score += int(pts)
	if 2 in mods:
		shuffle_due = true
	if 6 in mods and b.rng.randf() < 0.3:
		_raise = true
	for k in [8, 9]:
		if k in mods and b.rng.randf() < 0.3:
			_mummify(k == 8)


var _raise := false


func _plain() -> Array:
	var out := []
	for r in 12:
		for c in 6:
			var x = b.grid[r][c]
			if x != null and x.s == 0 and x.fy >= 0.0 and x.sp == "" and float(x.scorch) <= 0.0:
				out.append(x)
	return out


func _pick(n: int) -> Array:
	var pool := _plain()
	var out := []
	while out.size() < n and not pool.is_empty():
		out.append(pool.pop_at(b.rng.randi_range(0, pool.size() - 1)))
	return out


func _mummify(friend: bool) -> void:
	for x in _pick(1):
		x.wrap_to = 1 if friend else 3
		x.wrap_t = b.WRAP_TIME


func _metal_row(sp := "metal") -> void:
	var rows := []
	for r in 12:
		if b.grid[r].filter(func(x): return x != null).size() >= 4:
			rows.append(r)
	if rows.is_empty():
		return
	var r: int = rows[b.rng.randi_range(0, rows.size() - 1)]
	for x in b.grid[r]:
		if x != null and x.s == 0:
			x.sp = sp


func _spell() -> void:
	var best := 0
	for c in 6:
		if b.column_top(c) >= 0 and (b.column_top(best) < 0 or b.column_top(c) < b.column_top(best)):
			best = c
	var cells := []
	for r in 12:
		cells.append(Vector2i(best, r))
	b.destroy_cells(cells, "sun_beam", false)
	if 4 in mods:
		for x in _pick(5):
			x.t = b.rng.randi_range(0, b.types - 1)
			x.sp = ["", "", "metal", "sand", "mummy", "seal", "scale", "gold", "wild", "ink"][b.rng.randi_range(0, 9)]
	if 12 in mods:
		_metal_row(["metal", "sand"][b.rng.randi_range(0, 1)])
	if 15 in mods:
		for x in _pick(1):
			x.sp = "wild"


func _try(r: int, c: int, r2: int, c2: int) -> bool:
	var x = b.grid[r][c]
	var y = b.grid[r2][c2]
	if x == null or y == null or x.s != 0 or y.s != 0 or x.sp == "metal" or y.sp == "metal" or not b._swappable(x) or not b._swappable(y):
		return false
	b.grid[r][c] = y
	b.grid[r2][c2] = x
	var ok: bool = not b.find_matches().is_empty()
	b.grid[r][c] = x
	b.grid[r2][c2] = y
	return ok


## Quick look before the real search: three equal symbols (or a universal block) across this row or down one of its columns.
func _hopeful(row: Array, r: int) -> bool:
	for c in 6:
		var x = row[c]
		if x == null:
			continue
		if _same(x, row[c + 1] if c < 5 else null, row[c + 2] if c < 4 else null):
			return true
		var col := []
		for k in range(-2, 3):
			col.append(x if k == 0 else (b.grid[r + k][c] if r + k >= 0 and r + k < 12 else null))
		if _same(col[0], col[1], x) or _same(col[1], x, col[3]) or _same(x, col[3], col[4]):
			return true
	return false


func _same(x, y, z) -> bool:
	if x == null or y == null or z == null:
		return false
	var t := -1
	for k in [x, y, z]:
		if k.sp in ["wild", "ink"]:
			continue
		if t >= 0 and int(k.t) != t:
			return false
		t = int(k.t)
	return true


## One move: a match along a row (dragging as far as needed), or up / diagonal when the modifier allows it; else 5 taps.
func _move() -> void:
	if _level(9):
		return
	for dist in range(1, 6):
		for r in 12:
			for c in 6 - dist:
				var row: Array = b.grid[r]
				var free := true
				for k in range(c, c + dist):
					free = free and row[k] != null and row[k + 1] != null and b.can_swap(r, k)
				if not free:
					continue
				for back in [false, true]:
					var moved := row.duplicate()
					if back:
						moved.insert(c, moved.pop_at(c + dist))
					else:
						moved.insert(c + dist, moved.pop_at(c))
					var ok := _hopeful(moved, r)
					if ok:
						b.grid[r] = moved
						ok = not b.find_matches().is_empty()
						b.grid[r] = row
					if ok:
						for k in dist:
							b.try_swap(r, c + dist - 1 - k if back else c + k)
						return
	var dirs := []
	if 11 in mods:
		dirs.append(Vector2i(0, -1))
	if 10 in mods:
		dirs.append_array([Vector2i(-1, -1), Vector2i(1, -1)])
	for d in dirs:
		for r in range(1, 12):
			for c in 6:
				var q := Vector2i(c + d.x, r + d.y)
				if q.x >= 0 and q.x < 6 and _try(r, c, q.y, q.x):
					var keep = b.grid[r][c]
					b.grid[r][c] = b.grid[q.y][q.x]
					b.grid[q.y][q.x] = keep
					b._note_player_move([c, q.x])
					return
	for r in 12:
		for c in 6:
			var x = b.grid[r][c]
			if x != null and float(x.bound) <= 0.0 and x.sp in ["mummy", "seal", "scale"]:
				for i in 5:
					if x.sp == "mummy":
						b.tap_mummy(Vector2i(c, r))
					elif x.sp == "seal":
						b.tap_seal(Vector2i(c, r))
					else:
						b.tap_rock(Vector2i(c, r))
				return
	_level(0)


# ---- `--smart`: the bot of tests/probe_vs_hud.gd (two moves ahead on a copy of the symbols, chains included), a person who plans ----

func _symbols() -> PackedInt32Array:
	var m := PackedInt32Array()
	for r in 12:
		for c in 6:
			var x = b.grid[r][c]
			if x == null:
				m.append(-1)
			elif x.sp in ["mummy", "scale", "seal"]:
				m.append(-2)
			else:
				m.append(int(x.t))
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
					if m[r * 6 + x + dir] == -2 or (real and not b.can_swap(r, l)):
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


func _smart() -> void:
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
				var x = b.grid[r][c]
				if x != null and x.sp in ["mummy", "scale"] and float(x.bound) <= 0.0:
					for i in 5:
						if x.sp == "mummy":
							b.tap_mummy(Vector2i(c, r))
						else:
							b.tap_rock(Vector2i(c, r))
					return
		for i in moves.size():
			if absi(int(moves[i][2]) - int(moves[i][1])) > 1:
				continue
			for mv in _drags(after[i], false):
				var v := float(_play(after[i], mv)[1])
				if v > best:
					best = v
					pick = moves[i]
	if pick.is_empty():
		if not b.row_occupied(4):
			b.raise_now()
		else:
			_level(0)
		return
	b.press(b.cell_center(Vector2i(int(pick[1]), int(pick[0]))))
	b.drag(b.cell_center(Vector2i(int(pick[2]), int(pick[0]))))
	b.release()


## Any swap that is not a match.
func _wrong_move() -> bool:
	for i in 20:
		var r: int = b.rng.randi_range(0, 11)
		var c: int = b.rng.randi_range(0, 4)
		if b.grid[r][c] != null and b.grid[r][c + 1] != null and not _try(r, c, r, c + 1) and b.try_swap(r, c):
			return true
	return false


## Pushes the top block of the tallest column over a lower neighbour, when that column has at least `min_h` blocks.
func _level(min_h: int) -> bool:
	var h := []
	for c in 6:
		h.append(0 if b.column_top(c) < 0 else 12 - b.column_top(c))
	var top: int = h.find(h.max())
	if h[top] < min_h:
		return false
	for d in [-1, 1]:
		var q: int = top + d
		if q >= 0 and q < 6 and h[q] <= h[top] - 2 and b.try_swap(12 - h[top], mini(top, q)):
			return true
	return false


func _fight(p_mods: Array, target: int, spr: float, seed_v: int) -> Array:
	mods = p_mods
	b = load("res://scripts/board.gd").new()
	b.types = 5 if spr > 11.0 else 6
	b.setup(seed_v)
	b.rise_speed = 80.0 / spr
	b.mummy_speed = 4.0 if 14 in mods else (2.0 if 13 in mods else 1.0)
	b.blocks_cleared.connect(_on_cleared)
	score = 0
	seq = 0
	seq_t = 0.0
	shuffle_due = false
	_raise = false
	b.running = true
	var t := 0.0
	var curse_t := 8.0
	var last := ""
	var move_t := 1.0
	var spell_t := SPELL
	var m1 := 10.0
	var m5 := 20.0
	while t < limit and score < target and not b.over:
		t += DT
		b.step(DT)
		if _raise:
			_raise = false
			if not b.row_occupied(0) and not b.row_occupied(1):   # it never kills, as in modifiers.gd
				b.raise_now()
		if not b.move_pending():
			seq_t = maxf(0.0, seq_t - DT)
		if shuffle_due and seq_t <= 0.0 and not b._board_settling():
			shuffle_due = false
			for attempt in 30:   # no line is born ready
				for x in _plain():
					x.t = b.rng.randi_range(0, b.types - 1)
				if b.find_matches().is_empty():
					break
		curse_t -= DT
		if curse_t <= 0.0:
			curse_t = 8.0
			var pool: Array = CURSES[boss].duplicate()
			pool.erase(last)
			last = pool[b.rng.randi_range(0, 2 if pool.size() == 3 else 3)]
			match last:
				"scorch":
					for c in b.pick_scorch(2):
						b.scorch(c)
				"bind":
					b.bind_row(b.pick_bind_row())
				"doom":
					b.doom_armed = true
				"blue":
					b.drop_mummies(2, true)
				"zenith":
					b.zenith(b.pick_zenith_col())
				"sunrise":
					b.sunrise()
				"eye":
					b.open_eye()
				"falcon":
					spell_t += 0.4 * (SPELL - clampf(spell_t, 0.0, SPELL))   # 40 % of what was charged
		if 1 in mods:
			m1 -= DT
			if m1 <= 0.0:
				m1 = 10.0
				for x in _pick(1):
					x.sp = "metal"
		if 5 in mods:
			m5 -= DT
			if m5 <= 0.0:
				m5 = 20.0
				_metal_row()
		spell_t -= DT
		if spell_t <= 0.0 and not b._board_settling() and b.seal_count() == 0:
			spell_t = SPELL
			_spell()
		move_t -= DT
		if move_t <= 0.0 and not b._board_settling():
			move_t = move_every
			if b.rng.randf() >= miss or not _wrong_move():
				if smart:
					_smart()
				else:
					_move()
	var out := [score >= target, t, minf(1.0, float(score) / target), b.metal_count()]
	b.free()
	return out
