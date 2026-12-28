extends Control
## The notice of a reward on the board (creator, 2026-12-27: "aprovo a opção A"; decisions.md §62): a short slow motion, the stones of the
## match that are already bursting show the three cards, and the cards fly as three meteors into the ribbon (scripts/ui/reward_ribbon.gd).
## While it is slow the whole screen but the stones of the match is 20 % darker, and a copper trumpet calls (creator, 2026-12-28: "Opção D").
## Nothing opaque ever stands over a stone in play, and only that dark touches the dunes. Prototypes: docs/art-previews/aviso-cartas-2026-12-27
## and aviso-cartas-som-2026-12-28.
## It only shows: what was earned and when the ribbon starts are in scripts/modes/reward_queue.gd.

const DrawBox = preload("res://scripts/draw_box.gd")
const SLOW := 0.15                         # speed of the game during the slow motion
const SLOW_FOR := 0.20                     # s at that speed
const SLOW_BACK := 0.14                    # s to come back to normal
const CAVITY := 0.66                       # s the cards stay in the cells of the match
const LAUNCH := 0.54
const STEP := 0.08
const FLY := 0.42                          # creator, 2026-12-28: "o trajeto das cartas devia ser mais rápido até a faixa" (was 0.74)
const RIBBON_AT := 0.52                    # the ribbon starts to come in here: 0.44 s before the first card lands
const OVER := 1.7
const DIM := 0.20                          # how much darker the screen is, except the stones of the match
const DIM_IN := 0.06
const DIM_BACK := 0.18                     # s to come back, from the moment the first card leaves
const SOUND := "choice_notice"             # tools/audio/reward_notice_sfx.py: its last three notes are the three cards landing
const SOUND_DB := -3.0
const FRESH := 250                         # ms: a reward that comes later than this after a clear has no match to start from
const CARD := Vector2(50, 69)
const INK := Color("2a1712")
const RED := Color("c4341c")
const EMBER := Color("e84a27")
const GOLD := Color("ffbc3a")
const PALE := Color("ffd36b")
const HOT := Color("fff8dc")
const PAPER := Color("fbeccb")

var game
var ribbon
var t := -1.0                              # s since the match; -1 = nothing on screen
var _cells: Array = []                     # [{"b": block, "c": cell}] of the last clear
var _when := -99999
var _from: Array = []                      # the cells the cards came from
var _start: Array = []                     # where each meteor leaves from, on screen
var _item := {}
var _n := 0
var _landed := 0
var _slow_id := -1
var _dark := 0.0                           # 0..DIM
var _dims := false                         # this notice darkens the screen
var _lit: Array = []                       # every stone of the match: the dark leaves them out
var _veil: Control
var _ink: Control
var _light: Control
var _dot: GradientTexture2D


func setup(p_game, p_ribbon) -> void:
	game = p_game
	ribbon = p_ribbon
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_veil = DrawBox.new(_draw_veil, Vector2(720, 1280))
	_veil.hide()
	game.hud.add_child(_veil)
	game.hud.move_child(_veil, ribbon.get_index())   # over the board and the HUD, under the ribbon and the cards
	_ink = DrawBox.new(_draw_ink, Vector2(720, 1280))
	add_child(_ink)
	_light = DrawBox.new(_draw_light, Vector2(720, 1280))
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_light.material = add
	add_child(_light)
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.3, 0.68, 1.0])
	g.colors = PackedColorArray([Color(1, 0.98, 0.9), Color(1, 0.8, 0.37, 0.75), Color(0.91, 0.29, 0.15, 0.3), Color(0.91, 0.29, 0.15, 0)])
	_dot = GradientTexture2D.new()
	_dot.gradient = g
	_dot.width = 96
	_dot.height = 96
	_dot.fill = GradientTexture2D.FILL_RADIAL
	_dot.fill_from = Vector2(0.5, 0.5)
	_dot.fill_to = Vector2(1.0, 0.5)
	hide()
	game.rewards.added.connect(_on_added)


## Called on every clear, before the points can earn anything: remembers which stones are bursting.
func note_clear() -> void:
	_cells.clear()
	_when = Time.get_ticks_msec()
	var grid: Array = game.board.grid
	var older: Array = []                  # still bursting from a clear just before this one
	for r in grid.size():
		for c in grid[r].size():
			var b = grid[r][c]
			if b != null and b.s == Board.S.CLEAR:
				(_cells if b.pop >= Board.POP_TIME - 0.001 else older).append({"b": b, "c": Vector2i(c, r)})
	if _cells.is_empty():
		_cells = older


func _on_added(item: Dictionary) -> void:
	if t >= 0.0 or _cells.is_empty() or Time.get_ticks_msec() - _when > FRESH or not (item.get("ids", []) as Array).size() > 0:
		return
	if game.intro_active or game.counting or game.paused or game.choosing_upgrade or game.game_over:
		return
	_item = item
	_n = mini(3, (item.ids as Array).size())
	_from = _pick(_n)
	_start = []
	for f in _from:
		_start.append(_at(f.c))
	_landed = 0
	t = 0.0
	_lit = _cells.duplicate()
	show()
	game._sfx(SOUND, 1.0, SOUND_DB)
	if Settings.reduce_motion():
		game.rewards.announce(CAVITY)
		return
	game.rewards.announce(RIBBON_AT)
	ribbon.wait_cards(_n)
	_slow()


## The cells of the cards: the ones closest to the middle of what burst, read from left to right (or top to bottom).
func _pick(n: int) -> Array:
	var mid := Vector2.ZERO
	for f in _cells:
		mid += Vector2(f.c)
	mid /= _cells.size()
	var near := _cells.duplicate()
	near.sort_custom(func(a, b): return Vector2(a.c).distance_squared_to(mid) < Vector2(b.c).distance_squared_to(mid))
	near = near.slice(0, n)
	while near.size() < n:                 # fewer stones than cards: two cards leave from the same one
		near.append(near[-1])
	near.sort_custom(func(a, b): return a.c.x < b.c.x or (a.c.x == b.c.x and a.c.y < b.c.y))
	return near


## Slow motion of the match. It takes over the hit stop of the same match, and gives way to an aim, a pause or a choice.
func _slow() -> void:
	if game.spells.aiming_spell != "":
		return
	game.hitstop_id += 1
	_slow_id = game.hitstop_id
	_dims = true
	game.hitstop_until = Time.get_ticks_msec() + int((SLOW_FOR + SLOW_BACK) * 1000.0)
	Engine.time_scale = SLOW


func _slow_step() -> void:
	if _slow_id < 0:
		return
	if _slow_id != game.hitstop_id or game.spells.aiming_spell != "":
		_slow_id = -1                      # someone else owns the clock now
		return
	if t >= SLOW_FOR + SLOW_BACK or game.paused or game.choosing_upgrade or game.game_over:
		_slow_id = -1
		game.hitstop_until = 0
		Engine.time_scale = 1.0
		return
	Engine.time_scale = lerpf(SLOW, 1.0, clampf((t - SLOW_FOR) / SLOW_BACK, 0.0, 1.0))


## The dark comes with the slow motion and goes as the first card leaves, or at once when the player starts to aim.
func _dim_step(dt: float) -> void:
	if t >= LAUNCH or game.spells.aiming_spell != "":
		_dims = false
	_dark = move_toward(_dark, DIM if _dims else 0.0, dt * DIM / (DIM_IN if _dims else DIM_BACK))
	_veil.visible = _dark > 0.0
	_veil.queue_redraw()


func stop() -> void:
	if t < 0.0:
		return
	t = -1.0
	hide()
	_dims = false
	_dark = 0.0
	_veil.hide()
	ribbon.wait_cards(0)
	if _slow_id >= 0 and _slow_id == game.hitstop_id:
		game.hitstop_until = 0
		Engine.time_scale = 1.0
	_slow_id = -1


## Called every frame by the game with the real time, also under the slow motion.
func tick(dt: float) -> void:
	if t < 0.0:
		return
	if game.game_over or game.collapse or game.choosing_upgrade:
		stop()
		return
	t += minf(dt, 0.05)                    # a slow motion that starts in this frame has its old delta
	if game.rewards.showing == "" and t < RIBBON_AT and not Settings.reduce_motion():
		game.rewards.arriving = RIBBON_AT - t
	_slow_step()
	_dim_step(minf(dt, 0.05))
	if Settings.reduce_motion():
		if t > CAVITY:
			stop()
	else:
		while _landed < _n and t >= LAUNCH + _landed * STEP + FLY:
			ribbon.land_card(_landed)
			_landed += 1
		if t > OVER:
			stop()
	_ink.queue_redraw()
	_light.queue_redraw()


# ---------------- where things are ----------------

func _at(cell: Vector2i) -> Vector2:
	var b: Control = game.board
	return get_global_transform_with_canvas().affine_inverse() * (b.get_global_transform_with_canvas() * b.cell_center(cell))


## The board's own corner on this layer and where the dunes begin.
func _well() -> Rect2:
	var o := _at(Vector2i.ZERO) - Vector2(40, 40 - game.board.rise_offset)
	return Rect2(o.x, o.y, 480.0, 12 * 80.0)


## The cell a bursting stone is in now (a new row may have pushed it up). x = -1 when it is gone.
func _cell_now(f: Dictionary) -> Vector2i:
	var grid: Array = game.board.grid
	for up in 3:
		var r: int = f.c.y - up
		if r >= 0 and is_same(grid[r][f.c.x], f.b):
			return Vector2i(f.c.x, r)
	return Vector2i(-1, -1)


## No stone in play within `pad` of this point: only there the meteor may be solid.
func _open(p: Vector2, pad: float) -> bool:
	var w := _well()
	var q := p - w.position + Vector2(0, game.board.rise_offset)
	var grid: Array = game.board.grid
	for r in range(maxi(0, floori((q.y - pad) / 80.0)), mini(grid.size(), floori((q.y + pad) / 80.0) + 1)):
		for c in range(maxi(0, floori((q.x - pad) / 80.0)), mini(6, floori((q.x + pad) / 80.0) + 1)):
			var b = grid[r][c]
			if b != null and b.s != Board.S.CLEAR:
				return false
	return true


func _target(i: int) -> Vector2:
	return ribbon.card_spot(i)


func _path(i: int, u: float) -> Vector2:
	var v := 1.0 - pow(1.0 - clampf(u, 0.0, 1.0), 2.2)
	var a: Vector2 = _start[i]
	var z := _target(i)
	var side := [0.42, 0.77, 1.12][i + (3 - _n)] as float
	var m := Vector2(lerpf(a.x, z.x, side), lerpf(a.y, z.y, 0.38 + 0.045 * i))
	var w := _well()
	m.x = clampf(m.x, w.position.x + 60.0, w.end.x - 40.0)
	return a.lerp(m, v).lerp(m.lerp(z, v), v)


static func _seg(x: float, a: float, b: float) -> float:
	return clampf((x - a) / (b - a), 0.0, 1.0)


static func _back(k: float, s := 2.0) -> float:
	return 0.0 if k <= 0.0 else 1.0 + (s + 1.0) * pow(k - 1.0, 3.0) + s * pow(k - 1.0, 2.0)


static func _hash(s: float) -> float:
	return fposmod(sin(s * 127.1 + 311.7) * 43758.5453, 1.0)


# ---------------- the dark ----------------

## Black over the whole screen in bands, with a hole on every stone of the match that is still in its cell.
func _draw_veil(ci: Control) -> void:
	if _dark <= 0.0:
		return
	var full := ci.get_global_transform_with_canvas().affine_inverse() * ci.get_viewport_rect()
	full = full.grow(4.0)
	var col := Color(0, 0, 0, _dark)
	var rows := {}                         # row -> its columns with a stone of the match
	for f in _lit:
		var cell := _cell_now(f)
		if cell.x >= 0:
			if not rows.has(cell.y):
				rows[cell.y] = []
			rows[cell.y].append(cell.x)
	var y := full.position.y
	var order := rows.keys()
	order.sort()
	for r in order:
		var top := _at(Vector2i(0, r)) - Vector2(40, 40)
		if top.y > y:
			ci.draw_rect(Rect2(full.position.x, y, full.size.x, top.y - y), col)
		y = top.y + 80.0
		var x := full.position.x
		var cols: Array = rows[r]
		cols.sort()
		for c in cols:
			var left: float = top.x + c * 80.0
			if left > x:
				ci.draw_rect(Rect2(x, top.y, left - x, 80.0), col)
			x = left + 80.0
		ci.draw_rect(Rect2(x, top.y, full.end.x - x, 80.0), col)
	ci.draw_rect(Rect2(full.position.x, y, full.size.x, full.end.y - y), col)


# ---------------- paper, ink and pigment ----------------

func _draw_ink(ci: Control) -> void:
	if t < 0.0:
		return
	_draw_cavity(ci)
	if Settings.reduce_motion():
		return
	for i in _n:
		_draw_tail(ci, i, true)
	for i in _n:
		_draw_head(ci, i)


## The cards on the faces of the stones that are bursting. Each one leaves when its cell is taken by another stone.
func _draw_cavity(ci: Control) -> void:
	if t >= CAVITY:
		return
	var out := 1.0 - _seg(t, CAVITY - 0.12, CAVITY)
	for i in _n:
		var f: Dictionary = _from[i]
		var cell := _cell_now(f)
		if cell.x < 0:
			var g = game.board.grid[f.c.y][f.c.x]
			if g != null:
				continue                       # another stone is there now
			cell = f.c
		var p := _at(cell)
		_start[i] = p
		var bed := StyleBoxFlat.new()
		bed.bg_color = Color(0.28, 0.063, 0.047, 0.86 * out * _seg(t, 0.0, 0.1))
		bed.border_color = Color(1.0, 0.83, 0.41, 0.96 * out * _seg(t, 0.0, 0.1))
		bed.set_border_width_all(4)
		bed.set_corner_radius_all(9)
		ci.draw_style_box(bed, Rect2(p - Vector2(38, 38), Vector2(76, 76)))
		var k := _back(_seg(t, 0.02 + i * 0.04, 0.22 + i * 0.04), 2.3)
		if k > 0.01:
			var pulse := 1.0 if Settings.reduce_motion() else 1.0 + 0.05 * sin((t - i * 0.08) * 18.0)
			_card(ci, p, k * pulse, 0.0, i, out)


func _card(ci: Control, p: Vector2, k: float, rot: float, i: int, a := 1.0) -> void:
	ci.draw_set_transform(p, rot, Vector2(k, k))
	var s := StyleBoxFlat.new()
	s.set_corner_radius_all(6)
	s.bg_color = Color(PAPER, a)
	s.border_color = Color(INK, a)
	s.set_border_width_all(2)
	var rim := StyleBoxFlat.new()
	rim.set_corner_radius_all(8)
	rim.bg_color = Color(PALE, a)
	ci.draw_style_box(rim, Rect2(-CARD * 0.5 - Vector2(3, 3), CARD + Vector2(6, 6)))
	ci.draw_style_box(s, Rect2(-CARD * 0.5, CARD))
	ci.draw_rect(Rect2(-CARD * 0.5 + Vector2(5, 5), CARD - Vector2(10, 10)), Color(RED, a), false, 1.8)
	if a > 0.5:
		ribbon._emblem(ci, Vector2.ZERO, 38.0, String(_item.kind), String(_item.ids[i]))
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _time_of(i: int) -> float:
	return (t - LAUNCH - i * STEP) / FLY


## The tail. Solid pigment only over open water, sky and frame; over a stone in play a thin glow (`solid` false).
func _draw_tail(ci: Control, i: int, solid: bool) -> void:
	var k := _time_of(i)
	if k <= 0.0 or k >= 1.28:
		return
	var gone := clampf((1.26 - k) * 3.8, 0.0, 1.0)
	var pts := PackedVector2Array()
	var fades := PackedFloat32Array()
	var open: Array = []
	for j in 23:
		var p := _path(i, k - j * 0.015)
		if pts.is_empty() or pts[-1].distance_to(p) >= 3.2:
			pts.append(p)
			fades.append((1.0 - j / 23.0) * gone)
			open.append(_open(p, 20.0))
	if solid:
		for coat in [[34.0, INK, 0.52], [27.0, RED, 0.88], [14.0, GOLD, 0.95]]:
			for j in pts.size() - 1:
				if open[j] and open[j + 1]:
					var w: float = coat[0] * fades[j]
					ci.draw_line(pts[j], pts[j + 1], Color(coat[1], coat[2] * fades[j]), w, true)
					ci.draw_circle(pts[j], w * 0.5, Color(coat[1], coat[2] * fades[j]), true, -1.0, true)
	else:
		for j in pts.size() - 1:
			if open[j] and open[j + 1]:
				ci.draw_line(pts[j], pts[j + 1], Color(HOT, 0.8 * fades[j]), 5.5 * fades[j], true)
			else:
				ci.draw_line(pts[j], pts[j + 1], Color(EMBER, 0.26 * fades[j]), 15.0 * fades[j])
				ci.draw_line(pts[j], pts[j + 1], Color(GOLD, 0.34 * fades[j]), 6.5 * fades[j])


func _draw_head(ci: Control, i: int) -> void:
	var k := _time_of(i)
	if k <= 0.0 or k >= 1.0:
		return
	var p := _path(i, k)
	if _open(p, 38.0):
		var way := _path(i, k + 0.02) - _path(i, k - 0.02)
		var rot := lerp_angle(way.angle() + PI * 0.5, 0.0, _seg(k, 0.8, 1.0))
		_card(ci, p, lerpf(1.0, 0.88, k), rot, i)


# ---------------- light ----------------

func _draw_light(ci: Control) -> void:
	if t < 0.0 or Settings.reduce_motion():
		return
	var flash := Settings.flash_scale()
	_draw_ring(ci, Vector2(320, 240), _seg(t, 0.0, 0.42), flash)
	_draw_ring(ci, Vector2(380, 320), _seg(t, 0.10, 0.58), 0.85 * flash)
	for i in _n:
		_draw_embers(ci, i)
		_draw_tail(ci, i, false)
		var k := _time_of(i)
		if k > 0.0 and k < 1.0:
			var p := _path(i, k)
			var free := _open(p, 38.0)
			_glow(ci, p, 46.0 if free else 16.0, 0.55 if free else 0.35)
		var hit := _seg(t, LAUNCH + i * STEP + FLY - 0.01, LAUNCH + i * STEP + FLY + 0.32)
		if hit > 0.0 and hit < 1.0:
			_glow(ci, _target(i), 60.0 * (1.0 - 0.45 * hit), (1.0 - hit) * maxf(0.35, flash))


func _glow(ci: Control, p: Vector2, r: float, a: float) -> void:
	ci.draw_texture_rect(_dot, Rect2(p - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(1, 1, 1, a))


## A hollow wave from the match, cut at the walls of the well and above the dunes.
func _draw_ring(ci: Control, reach: Vector2, k: float, a: float) -> void:
	if k <= 0.0 or k >= 1.0 or a <= 0.01:
		return
	var w := _well()
	var mid := Vector2.ZERO
	for p in _start:
		mid += p
	mid /= _start.size()
	var e := 1.0 - pow(1.0 - k, 3.0)
	var r := Vector2(lerpf(55, reach.x, e), lerpf(28, reach.y, e))
	var fade := (1.0 - k) * a
	var last := Vector2.ZERO
	for i in 73:
		var g := TAU * i / 72.0
		var p := mid + Vector2(cos(g), sin(g)) * r
		if i > 0 and w.grow(-8.0).has_point(p) and w.grow(-8.0).has_point(last):
			ci.draw_line(last, p, Color(EMBER, 0.5 * fade), 14.0 * (1.0 - k) + 2.0)
			ci.draw_line(last, p, Color(PALE, 0.72 * fade), 5.5 * (1.0 - k) + 1.2)
			if i % 3 == 0:
				var q := mid + Vector2(cos(g), sin(g)) * r * 1.07
				if w.grow(-4.0).has_point(q):
					ci.draw_line(p, q, Color(HOT, 0.6 * fade), 2.4 * (1.0 - k) + 0.8)
		last = p


func _draw_embers(ci: Control, i: int) -> void:
	var since := t - LAUNCH - i * STEP
	if since <= 0.0:
		return
	var floor_y := _well().end.y
	for s in 14:
		var born := 0.08 + s / 14.0 * 0.86
		var age := since - born * FLY
		if age < 0.0 or age > 0.54:
			continue
		var life := 1.0 - age / 0.54
		var p := _path(i, born) + Vector2((_hash(i * 37 + s * 11) - 0.5) * 34.0 * (1.0 - life * 0.4), (_hash(i * 53 + s * 17) - 0.5) * 28.0 - age * 28.0)
		if p.y > floor_y - 12.0:
			continue
		var free := _open(p, 12.0)
		_glow(ci, p, (9.0 + (s % 3) * 4.0) * life * (1.3 if free else 0.8), (0.9 if free else 0.35) * life)
