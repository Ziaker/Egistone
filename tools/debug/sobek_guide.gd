extends Control
## Provisional drawing of Sobek's rules (2026-12-26): it only shows WHERE and WHEN the tide, the wave, the crocodile, the mouth and the
## water act, for the review of the rules. Debug only (`guide on`): the game never loads it. The art and the effects of Sobek come later
## and are chosen by the creator.

const INK := Color("2c1a16")
const FOAM := Color("fff4e2")
const WATER := Color("4fb6b4")         # lighter than the lake, so that it can be told from the background
const DEEP := Color("14505c")
const SKIN := Color("7fae7c")
const SKIN_DARK := Color("4f7a57")
const GOLD := Color("ffd23f")
const RED := Color("ff4e2e")
const THROAT := Color("7a1f2b")
const TIDE_K := 0.5                    # seconds, as in sobek_rules.gd
const LAYER := 3                       # over the 3D blocks (the board's own layer is drawn under them), under the HUD

var game
var b
var s                                  # board.sobek
var t := 0.0
var tide := {}                         # {rows, k}
var bite_t := -1.0
var bite_from := Vector2.ZERO
var wave_col := -1
var wave_in := 0.0
var jaws_in := 0.0
var snap_t := -1.0
var row_t := -1.0                      # riptide
var row := 0
var trade := {}                        # {blocks, k}
var prowl := {}                        # {side, blocks, jump, at}
var water_in := 0.0
var water_on := false
var splash: Array = []                 # {at, k, col}
var runs: Array = []                   # crocodiles leaving the board: {at, dir, k}
var last := {}                         # cell -> the way the crocodile walked into it


func setup(p_game) -> void:
	game = p_game
	b = game.board
	s = b.sobek
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2(Board.COLS, Board.ROWS) * Board.CELL
	var sheet := CanvasLayer.new()
	sheet.layer = LAYER
	sheet.name = "SobekGuide"
	game.add_child(sheet)
	sheet.add_child(self)
	s.tide_started.connect(func(rows: int) -> void: tide = {"rows": rows, "k": 0.0})
	s.wave_bit.connect(func(cell: Vector2i, _left: int) -> void:
		bite_t = 0.0
		bite_from = b.cell_center(cell))
	s.taken.connect(_on_taken)
	s.croc_started.connect(func(from: Vector2i, prey: Vector2i) -> void: last[from] = Vector2(_way(from, prey)))
	s.croc_moved.connect(func(from: Vector2i, to: Vector2i) -> void: last[to] = Vector2(to - from))
	s.croc_ended.connect(func(cell: Vector2i, _caught: bool) -> void:
		runs.append({"at": b.cell_center(cell), "dir": last.get(cell, Vector2.RIGHT), "k": 0.0}))
	s.riptide_started.connect(func(r: int, _moves: Array) -> void:
		row = r
		row_t = 0.0)
	s.trade_started.connect(func(cells: Array) -> void:
		trade = {"blocks": cells.map(func(c): return b.grid[c.y][c.x]), "k": 0.0})
	s.ambush_started.connect(func(side: int, cells: Array) -> void:
		prowl = {"side": side, "blocks": cells.map(func(c): return b.grid[c.y][c.x]), "jump": false, "in": 0.0, "at": _den(side)})
	s.ambush_jump.connect(func(_side: int) -> void:
		if not prowl.is_empty():
			prowl.jump = true)
	s.ambush_ended.connect(func(_n: int) -> void:
		if not prowl.is_empty() and prowl.jump:
			runs.append({"at": prowl.at, "dir": Vector2(-prowl.side, 0), "k": 0.0})
		prowl = {})
	s.underwater_started.connect(func() -> void: water_on = true)
	s.underwater_ended.connect(func() -> void: water_on = false)


func _on_taken(cell: Vector2i, _block: Dictionary, source: String) -> void:
	splash.append({"at": b.cell_center(cell), "k": 0.0, "col": RED if source == "ambush" or source == "tide_trade" else FOAM})
	if source == "open_jaws":
		snap_t = 0.0


func _process(delta: float) -> void:
	if b == null or game.paused:
		return
	t += delta
	position = b.position
	if not tide.is_empty():
		tide.k += delta / TIDE_K
		if tide.k > 1.7:
			tide = {}
	if bite_t >= 0.0:
		bite_t += delta / 0.34
		if bite_t >= 1.0:
			bite_t = -1.0
	if s.wave_active():
		wave_col = int(s._wave_col)
	wave_in = move_toward(wave_in, 1.0 if s.wave_active() or bite_t >= 0.0 else 0.0, delta * 4.0)
	jaws_in = move_toward(jaws_in, 1.0 if game.spells.is_open_jaws_active() else 0.0, delta * 4.0)
	if snap_t >= 0.0:
		snap_t += delta / 0.3
		if snap_t >= 1.0:
			snap_t = -1.0
	if row_t >= 0.0:
		row_t += delta / 0.75
		if row_t >= 1.0:
			row_t = -1.0
	if not trade.is_empty():
		trade.k += delta / 0.6
		if trade.k > 1.6:
			trade = {}
	if not prowl.is_empty():
		prowl["in"] = minf(1.0, float(prowl["in"]) + delta * 3.0)
		if prowl.jump:
			var i: int = s._next_marked_index()
			if i >= 0:
				var to: Vector2 = b.cell_center(b.set_block_cell(s._ambush_blocks[i]))
				prowl.at = prowl.at.lerp(to, 1.0 - exp(-delta * 26.0))
	water_in = move_toward(water_in, 1.0 if water_on else 0.0, delta * 2.5)
	for p in splash:
		p.k += delta / 0.45
	splash = splash.filter(func(p): return p.k < 1.0)
	for p in runs:
		p.k += delta / 0.3
	runs = runs.filter(func(p): return p.k < 1.0)
	queue_redraw()


# ---------------- shapes ----------------

## A wavy edge from x0 to x1 at height y, never lower than `floor_y`.
func _edge(y: float, x0: float, x1: float, amp: float, wide: float, flow: float, floor_y: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var n := maxi(4, int((x1 - x0) / 8.0))
	for i in n + 1:
		var x := lerpf(x0, x1, float(i) / float(n))
		out.append(Vector2(x, minf(floor_y - 4.0, y + sin(x / wide * TAU + t * 4.0 * flow) * amp)))
	return out


## Water from `edge` down to `floor_y`: a tint that lets the blocks be read, ripples and a thick crest.
func _water(edge: PackedVector2Array, floor_y: float, alpha: float, k := 1.0) -> void:
	if edge.size() < 2 or k <= 0.01:
		return
	var x0 := edge[0].x
	var x1 := edge[edge.size() - 1].x
	if x1 - x0 < 6.0 or floor_y - edge[0].y < 5.0:
		return
	var body := edge.duplicate()
	body.append(Vector2(x1, floor_y))
	body.append(Vector2(x0, floor_y))
	draw_colored_polygon(body, Color(WATER, alpha * k))
	var y := edge[0].y + 34.0
	var line := 0
	while y < floor_y - 10.0:
		var x := x0 + 14.0 + fposmod(t * 46.0 + line * 57.0, 120.0)
		while x < x1 - 50.0:
			draw_line(Vector2(x, y), Vector2(x + 44.0, y), Color(FOAM, 0.42 * k), 4.0, true)
			x += 120.0
		y += 40.0
		line += 1
	draw_polyline(edge, Color(DEEP, k), 15.0, true)
	draw_polyline(edge, Color(FOAM, k), 8.0, true)


## A crocodile seen from above, `long` px from snout to tail, looking along `dir`.
func _croc(at: Vector2, dir: Vector2, long: float, swing := 0.0, open := 0.0, fade := 1.0) -> void:
	if long < 8.0:
		return
	var k := long / 200.0
	draw_set_transform(at, dir.angle(), Vector2.ONE * k)
	var tail := sin(t * 14.0) * 12.0 * swing
	for leg: Vector2 in [Vector2(34, 1), Vector2(-30, 1), Vector2(34, -1), Vector2(-30, -1)]:
		var kick := sin(t * 16.0 + leg.x) * 8.0 * swing * leg.y
		var foot := PackedVector2Array([Vector2(leg.x - 8, 20 * leg.y), Vector2(leg.x + 8, 20 * leg.y), Vector2(leg.x + 14 + kick, 42 * leg.y), Vector2(leg.x - 4 + kick, 44 * leg.y)])
		draw_colored_polygon(foot, Color(INK, fade))
	var skin := PackedVector2Array([Vector2(-104, tail), Vector2(-62, -10 + tail * 0.4), Vector2(-40, -24), Vector2(28, -26), Vector2(46, -18), Vector2(96, -11 - 11 * open),
		Vector2(102, -3 - 5 * open), Vector2(58, -1), Vector2(58, 1), Vector2(102, 3 + 5 * open), Vector2(96, 11 + 11 * open), Vector2(46, 18), Vector2(28, 26), Vector2(-40, 24), Vector2(-62, 10 + tail * 0.4)])
	draw_colored_polygon(skin, Color(SKIN, fade))
	var line := skin.duplicate()
	line.append(skin[0])
	draw_polyline(line, Color(INK, fade), 8.0, true)
	for i in 5:
		draw_line(Vector2(-34 + 15 * i, -12), Vector2(-34 + 15 * i, 12), Color(SKIN_DARK, fade), 6.0, true)
	for y in [-14.0, 14.0]:
		draw_circle(Vector2(44, y), 8.0, Color(INK, fade))
		draw_circle(Vector2(45, y), 4.6, Color(GOLD, fade))
	draw_set_transform(Vector2.ZERO)


## `n` teeth along the line from `from` to `to`, pointing along `way`.
func _teeth(from: Vector2, to: Vector2, n: int, way: Vector2) -> void:
	if way.length() < 3.0:
		return
	var step := (to - from) / float(n)
	for i in n:
		var a := from + step * (i + 0.06)
		var c := from + step * (i + 0.94)
		var tri := PackedVector2Array([a, c, (a + c) * 0.5 + way])
		draw_colored_polygon(tri, FOAM)
		tri.append(a)
		draw_polyline(tri, INK, 4.0, true)


## A thick frame around a block that keeps with it while it moves.
func _mark(block, col: Color, k := 0.0) -> void:
	var p: Vector2i = b.set_block_cell(block)
	if p.x < 0:
		return
	var rc := Rect2(b.visual_pos(p.y, p.x, block), Vector2.ONE * Board.CELL).grow(-3.0 + 6.0 * k)
	draw_rect(rc, INK, false, 14.0)
	draw_rect(rc, col, false, 8.0)


## How much is left of something that runs out: a bar with an ink border.
func _bar(at: Vector2, wide: float, share: float) -> void:
	draw_rect(Rect2(at, Vector2(wide, 12.0)).grow(3.0), INK)
	draw_rect(Rect2(at, Vector2(wide * clampf(share, 0.0, 1.0), 12.0)), GOLD)


# ---------------- what is at work ----------------

func _draw() -> void:
	if b == null:
		return
	var W := Board.COLS * Board.CELL
	var H := Board.ROWS * Board.CELL
	_draw_scaly()
	if water_in > 0.0:
		var top: float = H - 3.0 * Board.CELL * water_in - b.rise_offset
		_water(_edge(top, 0.0, W, 7.0, 130.0, 1.0, H), H, 0.46, water_in)
		if water_on:
			_bar(Vector2(W * 0.5 - 90.0, top - 34.0), 180.0, float(s._water_left) / 8.0)
	if not tide.is_empty():
		_draw_tide(W, H)
	if not trade.is_empty():
		var up := clampf(trade.k, 0.0, 1.0)
		var back := clampf((trade.k - 1.0) / 0.6, 0.0, 1.0)
		var high := lerpf(H, H * 0.30, ease(up, 0.6))
		_water(_edge(lerpf(high, H, ease(back, 2.0)), 0.0, W, 13.0, 140.0, 1.6, H), H, 0.46, 1.0 - 0.6 * back)
		for block in trade.blocks:
			_mark(block, RED, 0.5 + 0.5 * sin(t * 18.0))
	if row_t >= 0.0:
		var y: float = row * Board.CELL - b.rise_offset
		var front := clampf(row_t * 1.7, 0.0, 1.0) * W
		var tail := clampf(row_t * 1.7 - 0.7, 0.0, 1.0) * W
		_water(_edge(y + 2.0, tail, front, 6.0, 90.0, -5.0, y + Board.CELL), y + Board.CELL, 0.55)
	if wave_in > 0.0 and wave_col >= 0:
		_draw_wave(H)
	if game.spells.aiming_spell == "hungry_wave":
		_draw_columns(H)
	if jaws_in > 0.0:
		_draw_jaws(W)
	_draw_crocs()
	if not prowl.is_empty():
		_draw_prowl()
	for p in splash:
		draw_arc(p.at, 18.0 + 40.0 * p.k, 0.0, TAU, 28, Color(INK, 0.8 * (1.0 - p.k)), 12.0 * (1.0 - p.k) + 2.0, true)
		draw_arc(p.at, 18.0 + 40.0 * p.k, 0.0, TAU, 28, Color(p.col, 1.0 - p.k), 7.0 * (1.0 - p.k) + 1.0, true)


## High Tide: it comes in from the left over the last rows and drains away.
func _draw_tide(W: float, H: float) -> void:
	var front := clampf(tide.k, 0.0, 1.0) * W
	var gone := clampf((tide.k - 1.0) / 0.7, 0.0, 1.0)
	var top: float = H - float(tide.rows) * Board.CELL - b.rise_offset
	_water(_edge(lerpf(top, H, ease(gone, 2.0)), 0.0, front, 9.0, 120.0, -2.0, H), H, 0.60, 1.0 - gone)
	if gone > 0.0:
		return
	var wall := PackedVector2Array()
	for i in 15:
		var y := lerpf(top - 26.0, H, i / 14.0)
		wall.append(Vector2(front + 10.0 + sin(y / 46.0 + t * 9.0) * 10.0 - 26.0 * pow(1.0 - i / 14.0, 3.0), y))
	draw_polyline(wall, DEEP, 26.0, true)
	draw_polyline(wall, FOAM, 14.0, true)


## Hungry Wave: it waits under the column, jumps to the deepest block and shows the bites and the time left.
func _draw_wave(H: float) -> void:
	var x0 := wave_col * Board.CELL
	var x1 := x0 + Board.CELL
	var lift := sin(clampf(bite_t, 0.0, 1.0) * PI) if bite_t >= 0.0 else 0.0
	var base := H + 62.0
	var y := lerpf(base, lerpf(H + 2.0, minf(H - 34.0, bite_from.y - 34.0), lift), wave_in)
	if base - y < 6.0:
		return
	var crest := PackedVector2Array()
	for i in 19:
		var u := i / 18.0
		var high := pow(sin(PI * lerpf(0.03, 0.97, u)), 0.55)
		crest.append(Vector2(lerpf(x0 - 14.0, x1 + 14.0, u) + 5.0 * sin(t * 5.0) * high, base - (base - y) * high + 2.5 * sin(t * 9.0 + i)))
	var body := crest.duplicate()
	body.append(Vector2(x1 + 14.0, base + 4.0))
	body.append(Vector2(x0 - 14.0, base + 4.0))
	draw_colored_polygon(body, Color(WATER, 0.94 * wave_in))
	draw_polyline(crest, Color(DEEP, wave_in), 14.0, true)
	draw_polyline(crest, Color(FOAM, wave_in), 7.0, true)
	if lift > 0.05:
		_teeth(Vector2(x0 + 6.0, y + 12.0), Vector2(x1 - 6.0, y + 12.0), 3, Vector2(0, -30.0 * lift))
	var left := int(s._wave_bites)
	for i in left:
		var at := Vector2((x0 + x1) * 0.5 + (i - (left - 1) * 0.5) * 21.0, base - 28.0)
		draw_circle(at, 9.0, INK)
		draw_circle(at, 6.0, FOAM)
	if s.wave_active():
		_bar(Vector2(x0 + 2.0, base - 8.0), Board.CELL - 4.0, game.spells.wave_left / maxf(0.1, game.spells.wave_total))


## Hungry Wave, while the player picks: a small wave jumps under every column that can be chosen.
func _draw_columns(H: float) -> void:
	for c in Board.COLS:
		if s.deepest(c).x < 0:
			continue
		var y := H + 30.0 - 10.0 * absf(sin(t * 5.0 + c * 0.5))
		var line := _edge(y, c * Board.CELL + 12.0, (c + 1) * Board.CELL - 12.0, 6.0, 28.0, 1.0, H + 90.0)
		draw_polyline(line, DEEP, 15.0, true)
		draw_polyline(line, FOAM, 8.0, true)


## Open Jaws: the head lies over the brim, and the first row is the inside of the mouth.
func _draw_jaws(W: float) -> void:
	var shut := sin(clampf(snap_t, 0.0, 1.0) * PI) if snap_t >= 0.0 else 0.0
	var c := Board.CELL
	var k := jaws_in
	draw_rect(Rect2(0, 0, W, c * k), Color(THROAT, 0.38 * k))
	var head := PackedVector2Array([Vector2(-14, 0), Vector2(-8, -34 * k), Vector2(W * 0.22, -44 * k), Vector2(W * 0.78, -44 * k), Vector2(W + 8, -34 * k), Vector2(W + 14, 0)])
	draw_colored_polygon(head, SKIN)
	head.append(head[0])
	draw_polyline(head, INK, 8.0, true)
	for x: float in [W * 0.3, W * 0.7]:
		draw_circle(Vector2(x, -46.0 * k), 17.0 * k, INK)
		draw_circle(Vector2(x, -46.0 * k), 11.0 * k, GOLD)
		draw_circle(Vector2(x, -44.0 * k), 4.5 * k, INK)
	_teeth(Vector2(4, 4), Vector2(W - 4, 4), 11, Vector2(0, (30.0 + 26.0 * shut) * k))
	# the two sides of the lower jaw
	for side: float in [-1.0, 1.0]:
		var x := 0.0 if side < 0.0 else W
		draw_line(Vector2(x, 0), Vector2(x, c * 1.05 * k), INK, 22.0)
		draw_line(Vector2(x, 0), Vector2(x, c * 1.0 * k), SKIN, 12.0)
		_teeth(Vector2(x - side * 8.0, 26.0 * k), Vector2(x - side * 8.0, c * 0.98 * k), 2, Vector2(-side * (20.0 + 14.0 * shut) * k, 0))
	_bar(Vector2(W * 0.5 - 60.0, -28.0), 120.0, game.spells.jaws_left / maxf(0.1, game.spells.jaws_total))


## The next cell on the way to the prey, as the rules choose it: the longer axis first, sideways on a tie.
func _way(from: Vector2i, to: Vector2i) -> Vector2i:
	var d := to - from
	if d == Vector2i.ZERO:
		return Vector2i.ZERO
	return Vector2i(signi(d.x), 0) if absi(d.x) >= absi(d.y) else Vector2i(0, signi(d.y))


func _draw_crocs() -> void:
	for cr in s.crocs:
		var way := _way(cr.cell, cr.prey_cell)
		var k := clampf(float(cr.t) / 0.18, 0.0, 1.0)
		var here: Vector2 = b.cell_center(cr.cell)
		var dir: Vector2 = Vector2(way) if way != Vector2i.ZERO else last.get(cr.cell, Vector2.RIGHT)
		_mark(cr.prey, GOLD, 0.5 + 0.5 * sin(t * 12.0))
		# the snout reaches the next block at the moment the rules take it
		_croc(here + Vector2(way) * Board.CELL * k - dir * 26.0, dir, 190.0, 1.0, 0.4 + 0.6 * absf(sin(t * 16.0)))
	for p in runs:
		_croc(p.at - p.dir * 26.0, p.dir, 190.0, 0.4, 0.0, 1.0 - p.k)


## The living block: scales over the block and two eyes, so that it can be told from the wildcard.
func _draw_scaly() -> void:
	for r in Board.ROWS:
		for c in Board.COLS:
			var q = b.grid[r][c]
			if q == null or int(q.get("scaly", 0)) <= 0 or q.s == Board.S.CLEAR:
				continue
			var at: Vector2 = b.visual_pos(r, c, q)
			var rc := Rect2(at, Vector2.ONE * Board.CELL).grow(-3.0)
			draw_rect(rc, SKIN)
			for line in 4:
				var y := rc.position.y + 24.0 + 15.0 * line
				for i in 4:
					var x := rc.position.x + 19.0 * i + (9.5 if line % 2 == 1 else 0.0) + 9.0
					if x < rc.end.x - 6.0:
						draw_arc(Vector2(x, y), 9.0, 0.0, PI, 10, SKIN_DARK, 4.0, true)
			draw_rect(rc, INK, false, 6.0)
			var blink := 0.15 if fmod(t + c * 0.7, 2.6) < 0.12 else 1.0
			for side in [-1.0, 1.0]:
				var eye: Vector2 = at + Vector2(Board.CELL * 0.5 + 18.0 * side, 17.0)
				draw_circle(eye, 11.5, INK)
				draw_set_transform(eye, 0.0, Vector2(1.0, blink))
				draw_circle(Vector2.ZERO, 8.0, GOLD)
				draw_circle(Vector2.ZERO, 3.2, INK)
				draw_set_transform(Vector2.ZERO)


## Where the crocodile of the ambush waits: its head comes out of the pillar.
func _den(side: int) -> Vector2:
	var W := Board.COLS * Board.CELL
	return Vector2(30.0 if side < 0 else W - 30.0, Board.ROWS * Board.CELL * 0.40)


func _draw_prowl() -> void:
	var side := int(prowl.side)
	var pulse := 0.5 + 0.5 * sin(t * 12.0)
	for q in prowl.blocks:
		_mark(q, RED.lerp(GOLD, 0.35 * pulse), pulse)
	var at: Vector2 = prowl.at
	if not prowl.jump:
		at += Vector2(side * 150.0 * (1.0 - ease(float(prowl["in"]), 0.4)) + 5.0 * sin(t * 5.0), 0)
	_croc(at, Vector2(-side, 0), 230.0 if prowl.jump else 210.0, 1.0 if prowl.jump else 0.3, 1.0 if prowl.jump else 0.5 + 0.5 * pulse)
