extends SceneTree
## Measures what the cap of the Sequence multiplier (Data.SEQ_MULT_MAX) does to an Endless run: the real board, phases,
## speeds and points of a match; no relics, spells nor waves. The player is a bot (one move every MOVE s, the nearest match of
## the board, levels the tallest column when there is none). `--slip N`: one move in N comes too late and loses the
## Sequence (a person hesitates; the bot never does). `--keep N`: raises the stack by hand (swipe on a pillar) while the tallest
## column has fewer than N rows, so there is always something to match, like a player who hunts long Sequences.
## Run: godot --headless --path . -s res://tests/sim_sequence_cap.gd -- --fresh [--runs 24] [--move 1.2] [--time 240] [--slip 4] [--keep 9] [--caps 0,32,16,8]

const BoardScript = preload("res://scripts/board.gd")
var Game                         # the constants of scripts/game_3d.gd (loaded late: it needs the autoloads)
const DT := 1.0 / 30.0

var runs := 24
var move_every := 1.2
var limit := 240.0
var slip := 0
var keep := 0
var caps: Array = [0, 32, 16, 8]   # 0 = no cap
var data
var b
var cap := 0
var score := 0
var seq := 0
var seq_best := 0
var seq_t := 0.0
var phase := 1


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		match a[i]:
			"--runs":
				runs = int(a[i + 1])
			"--move":
				move_every = float(a[i + 1])
			"--time":
				limit = float(a[i + 1])
			"--slip":
				slip = int(a[i + 1])
			"--keep":
				keep = int(a[i + 1])
			"--caps":
				caps = []
				for x in a[i + 1].split(","):
					caps.append(int(x))
	_go.call_deferred()


func _go() -> void:
	data = root.get_node("Data")
	Game = load("res://scripts/game_3d.gd")
	print("== %d tabuleiros, 1 jogada a cada %.1f s, %.0f s de corrida, hesita 1 em cada %d, pilha minima %d" % [runs, move_every, limit, slip, keep])
	for c in caps:
		cap = c
		var scores := []
		var phases := []
		var bests := []
		var lived := 0
		for r in runs:
			lived += int(_run_board(2000 + r))
			scores.append(score)
			phases.append(phase)
			bests.append(seq_best)
		scores.sort()
		phases.sort()
		bests.sort()
		print("teto %-9s pontos: mediana %s  pior %s  melhor %s | fase: mediana %d  pior %d  melhor %d | maior sequencia: mediana %d, melhor %d | vivos no fim %d/%d" % [
			"x%d" % c if c > 0 else "sem teto", _n(scores[runs / 2]), _n(scores[0]), _n(scores[-1]), phases[runs / 2], phases[0], phases[-1],
			bests[runs / 2], bests[-1], lived, runs])
	quit()


func _n(v: int) -> String:
	var s := str(v)
	var i := s.length() - 3
	while i > 0:
		s = s.insert(i, ".")
		i -= 3
	return s


func _on_cleared(count: int, lvl: int, power: bool, _c: Vector2, _s: int) -> void:
	var pts := count * 10.0 + maxi(0, count - 3) * 30.0 + (50.0 * lvl * lvl if lvl >= 2 else 0.0)
	var open := seq > 0 and seq_t > 0.0
	if not power and (open or b.last_clear_from_move):
		if not (open and b.last_clear_same_move):
			seq = seq + 1 if open else 1
		seq_best = maxi(seq_best, seq)
		seq_t = Game.SEQ_WINDOW
		var mult := 1 << mini(seq - 1, 29)
		pts *= float(mult if cap == 0 else mini(cap, mult))
	score += int(pts)
	while score >= data.phase_start_points(phase + 1):
		phase += 1
	b.types = 6 if phase >= 3 else 5
	b.rise_speed = 80.0 / _spr(phase)


## Same curve as game_3d.rise_spr_for_phase.
func _spr(p: int) -> float:
	if p <= Game.RISE_FAST_PHASE:
		return lerpf(Game.RISE_SPR_P1, Game.RISE_SPR_P8, clampf(float(p - 1) / float(Game.RISE_FAST_PHASE - 1), 0.0, 1.0))
	return maxf(Game.RISE_FLOOR, Game.RISE_SPR_P8 * pow(Game.RISE_ABOVE_8_FACTOR, float(p - Game.RISE_FAST_PHASE)))


func _run_board(seed_v: int) -> bool:
	b = BoardScript.new()
	b.types = 5
	b.setup(seed_v)
	b.rise_speed = 80.0 / _spr(1)
	b.blocks_cleared.connect(_on_cleared)
	b.move_failed.connect(func(): seq_t = 0.0)
	score = 0
	seq = 0
	seq_best = 0
	seq_t = 0.0
	phase = 1
	var slips := RandomNumberGenerator.new()
	slips.seed = seed_v
	var move_t := 1.0
	var t := 0.0
	while t < limit and not b.over:
		t += DT
		b.step(DT)
		if not b.move_pending():
			seq_t = maxf(0.0, seq_t - DT)
		move_t -= DT
		if keep > 0 and not b.push_active and not b._board_settling() and _tallest() < keep:
			b.raise_now()
		if move_t <= 0.0 and not b._board_settling():
			move_t = move_every
			if slip > 0 and slips.randi_range(1, slip) == 1:
				move_t = Game.SEQ_WINDOW + 0.3
			_move()
	var alive: bool = not b.over
	b.free()
	return alive


func _tallest() -> int:
	var best := 0
	for c in 6:
		best = maxi(best, b.column_height(c))
	return best


## One move: the match that needs the shortest drag, else the top of the tallest column over a lower neighbour.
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
					b.grid[r] = moved
					var ok: bool = not b.find_matches().is_empty()
					b.grid[r] = row
					if ok:
						for k in dist:
							b.try_swap(r, c + dist - 1 - k if back else c + k)
						return
	_level(0)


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
