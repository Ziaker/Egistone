extends Node
## The first lesson (GDD §9): a real board that teaches by doing, one move at a time: a match, a chain, the pillar, the
## sequence, the god's spell and a red mummy. Every step is a fixed board that cannot be lost and always has its move: when
## the player does something else, the stones glide back and the same situation is offered again. Nothing is timed, nothing
## counts (Save.lesson, game.finalized) and the stack never rises by itself.
##
## main.gd puts one in game.tutorial before the game enters the tree; game_3d.gd calls setup(), lit_pair(), veil(),
## can_raise() and raised(). `left` leaves the lesson: "play" (skipped or finished) or "menu".

signal left(way: String)

const DrawBox := preload("res://scripts/draw_box.gd")
const Poster := preload("res://scripts/ui/lesson_poster.gd")
const SpellCtrl := preload("res://scripts/spells/spell_controller.gd")
const PAPER := preload("res://scripts/fx/torn_paper.gdshader")
const NOISE := preload("res://assets/ui/nilo/alive/noise.png")
const GRAIN := preload("res://assets/ui/hud_b/crayon_tile.png")
const HATCH := preload("res://assets/ui/hud_b/hatch_tight.png")
const DISC := preload("res://assets/art/vfx/vfx_disc.png")

enum { MATCH, CHAIN, RAISE, SEQUENCE, SPELL, MUMMY }

## Boards from the top row down, resting on the floor; "." empty, "m" the red mummy. Each one is what the right move of the
## step before leaves, plus stones that drop on it, so the board flows from step to step. No move is on the bottom row: the
## river covers half of it.
const BOARDS := {
	MATCH: ["....4.", "332422", "224104"],
	CHAIN: [".00...", "2022..", "33414.", "224104"],
	RAISE: ["33414.", "224104"],
	SEQUENCE: ["33414.", "224104", "223231", "001141", "310420"],
	SPELL: ["...3..", "1..00.", "33.144", "224101", "004334", "310420"],
	MUMMY: ["....4.", "1..m0.", "33.044", "224301", "004134", "310420"],
}
const MUMMY_FULL := ["...3..", "2..3m.", "1.300.", "330144", "224101", "004334", "310420"]   # after a spell that breaks no stone
const NEXT_ROWS := [[2, 2, 3, 2, 3, 1], [0, 0, 1, 1, 4, 1], [3, 1, 0, 4, 2, 0], [2, 0, 3, 1, 0, 3]]   # what the pillar brings up
const RAISES := 3                      # rows to raise with the pillar
## The move of a step: the stone, where it goes (column, row from the floor) and the two it joins.
const MOVES := {
	MATCH: [Vector2i(2, 1), Vector2i(3, 1), Vector2i(4, 1), Vector2i(5, 1)],
	CHAIN: [Vector2i(0, 2), Vector2i(1, 2), Vector2i(2, 2), Vector2i(3, 2)],
	SEQUENCE: [Vector2i(3, 2), Vector2i(2, 2), Vector2i(1, 2), Vector2i(0, 2)],
	MUMMY: [Vector2i(3, 3), Vector2i(4, 3), Vector2i(4, 2), Vector2i(4, 4)],
}
const SECOND := [Vector2i(5, 1), Vector2i(4, 1), Vector2i(3, 1), Vector2i(2, 1)]   # the other match of the sequence
const MOVE_FULL := [Vector2i(2, 4), Vector2i(3, 4), Vector2i(3, 5), Vector2i(3, 6)]
const SPELLS := {"ra": "sun_beam", "anubis": "linen_wrap"}
const SUN_COL := 3                     # the tall column the light points to
const TEXTS := {MATCH: "LESSON_MATCH", CHAIN: "LESSON_CHAIN", RAISE: "LESSON_RAISE", SEQUENCE: "LESSON_SEQUENCE",
	SPELL: "LESSON_SPELL", MUMMY: "LESSON_MUMMY"}

const SEQ_SLOW := 0.5                  # the first match of the sequence gives twice the usual time for the second
const SEQ_WAIT := 0.4                  # and from this share of the window on it waits: the light on the river never goes out
const BACK_AFTER := 1.2                # s a different board rests before the stones go back
const GLIDE := 0.32                    # s of that way back
const BREATH := {MATCH: 1.0, CHAIN: 1.5, RAISE: 0.6, SEQUENCE: 1.7, SPELL: 2.2, MUMMY: 1.5}   # s after a step is done
const CHARGE_TIME := 0.8               # s the card takes to fill up
const CHARGE_CAP := 90.0               # before its step no card fills up
const DIM := 0.9                       # stones out of the move (stone shader: 1 = 55% darker)
const VEIL := 0.62                     # halftone veil of the Ankh around the board
const TRAIL_TIME := 0.85               # s the light takes from the stone to its place
const TRAIL_REST := 0.55
const LIGHT := Color(1.0, 0.84, 0.5)
const STRIP_W := 612.0
const STRIP_FONT := 29
const STRIP_AT := 227.0                # under the portrait (hud_top)

var game
var replay := false                    # opened from Settings
var step := -1
var playing := false                   # the step waits for the player
var over := false
var raises := 0
var layout: Array = []                 # the board the step offers, from the top row down
var strip: Control
var trail: Control
var skip: Button
var skip_layer: CanvasLayer
var poster: Control
var line := ""                         # key of the sentence on the strip
var _rest := 0.0
var _off := 0.0
var _t := 0.0
var _charge := -1.0
var _strip_mat: ShaderMaterial


func _enter_tree() -> void:
	Save.lesson = self


func _exit_tree() -> void:
	if Save.lesson == self:
		Save.lesson = null


func setup(p_game) -> void:
	game = p_game
	process_priority = 5               # after the board and the game
	game.finalized = true              # never saved, never paid
	for k in ["apep_timer", "mummy_timer", "sand_timer", "seal_timer", "ink_timer", "metal_timer"]:
		game.set(k, 1e9)
	var b = game.board
	b.radiant_enabled = false
	b.coin_every = 0
	b.next_coin_col = -1
	b.rise_speed = 0.0
	b._empty_grid()
	b.next_row = NEXT_ROWS[0].duplicate()
	b.scripted_rows = NEXT_ROWS.slice(1).map(func(r): return r.duplicate())
	layout = BOARDS[MATCH]
	var want := _wanted()
	for cell in want:
		b.grid[cell.y][cell.x] = b.new_block(want[cell].t)
	b.blocks_cleared.connect(_on_cleared)
	b.mummies_removed.connect(func(_cells, _why): _won(MUMMY))
	trail = DrawBox.new(_draw_trail, Vector2(720, 1280))
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	trail.material = add
	game.hud.add_child(trail)
	game.hud.move_child(trail, game.drag_marks.get_index() + 1)
	_build_skip()


# ---------------- what the game asks ----------------

## The two stones of the move: they glow and lean toward each other like the idle hint.
func lit_pair() -> Array:
	if not playing or game.board.drag_active:
		return []
	var mv := _move()
	if mv.is_empty():
		return []
	var pair := [_cell(mv[0]), _cell(mv[1])]
	for p in pair:
		var b = game.board.grid[p.y][p.x]
		if b == null or b.s != Board.S.IDLE or b.fy < 0.0:
			return []
	return pair


func veil() -> float:
	return VEIL if playing and game.spells.aiming_spell == "" else 0.0


## The pillar answers in its own step only: a row more would take the other boards out of place.
func can_raise() -> bool:
	return playing and step == RAISE and raises < RAISES


func raised() -> void:
	raises += 1
	if raises >= RAISES:
		_won(RAISE)


# ---------------- steps ----------------

func spell_id() -> String:
	return SPELLS.get(game.god_id, SPELLS.ra)


func _move() -> Array:
	match step:
		SEQUENCE:
			if game.seq_level > 0:
				return SECOND if _second_ready() else []
			return MOVES[SEQUENCE]
		MUMMY:
			return MOVE_FULL if layout == MUMMY_FULL else MOVES[MUMMY]
	return MOVES.get(step, [])


## The first match of the sequence was the right one: the second is there, one swap away.
func _second_ready() -> bool:
	var a := _cell(SECOND[0])
	var b := _cell(SECOND[1])
	return game.board._is_idle(a.y, a.x) and game.board._is_idle(b.y, b.x) and game.board._swap_would_match(a, b)


func _cell(p: Vector2i) -> Vector2i:
	return Vector2i(p.x, Board.ROWS - 1 - p.y)


func _on_cleared(_count: int, chain_level: int, from_power: bool, _center: Vector2, _symbol: int) -> void:
	if from_power:
		return
	match step:
		MATCH:
			_won(MATCH)
		CHAIN:
			if chain_level >= 2:
				_won(CHAIN)
		SEQUENCE:
			if game.seq_level >= 2:
				_won(SEQUENCE)


func _won(which: int) -> void:
	if not playing or step != which:
		return
	playing = false
	_rest = BREATH[step]
	_charge = -1.0


func _next() -> void:
	step += 1
	if step > MUMMY:
		_finish()
		return
	_off = 0.0
	_t = 0.0
	raises = 0
	layout = BOARDS[step]
	if step == MUMMY and spell_id() != "sun_beam":
		layout = MUMMY_FULL
	_lay()
	if step == SPELL:
		_charge = 0.0
	if step == MUMMY:
		game._shake(0.26)
		game._sfx("shatter", 0.62, -2.0)
		game._portrait_trigger_emotion("danger", 2.0)
	_say(TEXTS[step])
	playing = true


func settled() -> bool:
	var b = game.board
	return not b._board_settling() and not b.push_active and not b.move_pending()


func _process(delta: float) -> void:
	if game == null or over:
		return
	skip_layer.visible = not game.paused
	if game.intro_active or game.paused or not game.board.running:
		return
	delta /= maxf(0.05, Engine.time_scale)
	_t += delta
	trail.queue_redraw()
	if _strip_mat != null and not Settings.reduce_motion():
		_strip_mat.set_shader_parameter("boil", float(int(_t * 8.0) % 3))
	_hold(delta)
	_dim(delta)
	if step < 0:
		_next()
		return
	if not playing:
		if settled():
			_rest -= delta
			if _rest <= 0.0:
				_next()
		return
	if step == SPELL:
		_spell(delta)
	if playing and settled() and not game.board.drag_active and game.spells.aiming_spell == "" and game.seq_level == 0 and not _as_laid():
		_off += delta
		if _off >= BACK_AFTER:
			_off = 0.0
			_lay()
	else:
		_off = 0.0


## The clocks of a real run stand still: the stack, the mummy, the aim, the cards that are not the lesson yet.
func _hold(delta: float) -> void:
	game.board.rise_speed = 0.0
	if game.spells.aiming_spell != "":
		game.spells.aim_time_left = Data.SPELL_SLOWMO_TIME
	if step == SEQUENCE and game.seq_level == 1 and game.seq_timer > 0.0 and not game.board.move_pending():
		if not settled() or _second_ready():   # after another match it runs out as usual and the step starts again
			game.seq_timer = clampf(game.seq_timer + delta * SEQ_SLOW, game._seq_window() * SEQ_WAIT, game._seq_window())
	for row in game.board.grid:
		for b in row:
			if b != null and b.sp == "mummy":
				b.mummy_t = 0.0
	for sid in game.spells.order:
		var st: Dictionary = game.spells.spells[sid]
		st.cooldown = 0.0
		if step != SPELL or sid != spell_id():
			st.charge = minf(st.charge, CHARGE_CAP)


func _spell(delta: float) -> void:
	var st: Dictionary = game.spells.spells[spell_id()]
	if _charge >= 0.0:
		if _charge == 0.0:
			_charge = maxf(1.0, minf(st.charge, CHARGE_CAP))
		_charge = minf(100.0, _charge + 100.0 / CHARGE_TIME * delta)
		st.charge = _charge
		if _charge >= 100.0:
			_charge = -1.0
		return
	if game.spells.aiming_spell != "":
		_say("LESSON_AIM_" + spell_id().to_upper())
	elif float(st.charge) < 100.0:
		_won(SPELL)
	else:
		_say(TEXTS[SPELL])


# ---------------- the board ----------------

## cell -> {t, sp} of the layout.
func _wanted() -> Dictionary:
	var out := {}
	var lift := raises if step == RAISE else 0
	for i in layout.size():
		for c in Board.COLS:
			var ch: String = layout[i][c]
			if ch != ".":
				out[Vector2i(c, Board.ROWS - layout.size() + i - lift)] = {"t": 0 if ch == "m" else int(ch), "sp": "mummy" if ch == "m" else ""}
	for k in lift:
		for c in Board.COLS:
			out[Vector2i(c, Board.ROWS - lift + k)] = {"t": NEXT_ROWS[k][c], "sp": ""}
	return out


static func _same(b, w: Dictionary) -> bool:
	return b.sp == w.sp and (b.sp == "mummy" or int(b.t) == int(w.t))


func _as_laid() -> bool:
	var want := _wanted()
	for r in Board.ROWS:
		for c in Board.COLS:
			var b = game.board.grid[r][c]
			var w = want.get(Vector2i(c, r))
			if (b == null) != (w == null) or (b != null and not _same(b, w)):
				return false
	return true


## Brings the board to the layout: the stones that are already there stay, the ones out of place glide, the missing ones
## drop from the sky (or grow where they lie under others) and the ones that are not needed shrink away.
func _lay() -> void:
	var b = game.board
	var want := _wanted()
	var spare := []
	var kept := {}
	for r in Board.ROWS:
		for c in Board.COLS:
			var cell := Vector2i(c, r)
			var st = b.grid[r][c]
			b.grid[r][c] = null
			if st == null:
				continue
			st.chain = false
			if want.has(cell) and _same(st, want[cell]):
				kept[cell] = st
			else:
				spare.append([cell, st])
	b.drag_active = false
	b.chain = 1
	b.rise_offset = 0.0
	var cells: Array = want.keys()
	cells.sort_custom(func(p, q): return p.y > q.y)
	for cell in cells:
		if kept.has(cell):
			continue
		var best := -1
		for i in spare.size():
			if _same(spare[i][1], want[cell]) and (best < 0 or cell.distance_squared_to(spare[i][0]) < cell.distance_squared_to(spare[best][0])):
				best = i
		if best < 0:
			continue
		var from: Vector2i = spare[best][0]
		var st = spare[best][1]
		spare.remove_at(best)
		st.s = Board.S.SWAP
		st.timer = GLIDE
		st.sw_dur = GLIDE
		st.sx0 = float(from.x - cell.x) * Board.CELL
		st.sx = st.sx0
		st.sy0 = float(from.y - cell.y) * Board.CELL
		st.sy = st.sy0
		st.fy = 0.0
		kept[cell] = st
	for cell in cells:
		if kept.has(cell):
			b.grid[cell.y][cell.x] = kept[cell]
			continue
		var st = b.new_block(want[cell].t)
		st.sp = want[cell].sp
		b.grid[cell.y][cell.x] = st
		var covered := false
		for r in cell.y:
			covered = covered or kept.has(Vector2i(cell.x, r))
		if not covered:
			st.fy = -Board.CELL * float(cell.y + 2) - 34.0 * float(cell.x)
	for s in spare:
		_shrink(int(s[1].uid))


## A stone the next board does not use: no break, no sound, it is not a feat.
func _shrink(uid: int) -> void:
	var P = game.pieces.get(uid)
	if P == null:
		return
	game.pieces.erase(uid)
	var mi: MeshInstance3D = P.mi
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(mi, "scale", Vector3.ONE * 0.01, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN)
	tw.tween_callback(func():
		mi.visible = false
		game.free_mis.append(mi))


# ---------------- light ----------------

## Only the stones of the move keep their light. While a spell is aimed every stone is a target.
func _dim(delta: float) -> void:
	var lit := {}
	var all: bool = not playing or game.spells.aiming_spell != ""
	if not all:
		for p in _move():
			lit[_cell(p)] = true
		if game.board.drag_active:
			lit[game.board.drag_cell] = true
	for uid in game.pieces:
		var P = game.pieces[uid]
		var on: bool = all or lit.has(P.get("cell")) or P.key == "mummy" or P.state != Board.S.IDLE
		P.dim = move_toward(float(P.get("dim", 0.0)), 0.0 if on else DIM, delta * 3.2)
		game._ip(P.mi, "dim", P.dim)
		if P.key == "mummy" and playing and step == MUMMY:
			P.fx_glow = 0.45 if Settings.reduce_motion() else 0.25 + 0.4 * _tap_beat()


## 0..1..0, one beat per tap asked for.
func _tap_beat() -> float:
	return pow(maxf(0.0, sin(_t * TAU / 0.9)), 2.0)


func _at(cell: Vector2) -> Vector2:
	return game.BOARD_POS + (cell + Vector2(0.5, 0.5)) * Board.CELL


## Where the light goes in this step (hud pixels); one point = a tap.
func light_path() -> PackedVector2Array:
	var out := PackedVector2Array()
	if not playing:
		return out
	var sid: String = game.spells.aiming_spell
	if sid != "":
		if game.aim_drawing or game.sun_dragging:
			return out
		if sid == "sun_beam":
			var y: float = game.BOARD_POS.y + 44.0
			for p in [Vector2(game.sun_beam_col, 0.0), Vector2(SUN_COL, 0.0), Vector2(SUN_COL, 230.0)]:
				out.append(Vector2(game.BOARD_POS.x + (p.x + 0.5) * Board.CELL, y + p.y))
		else:
			var mid: Vector2 = game.BOARD_POS + Vector2(Board.COLS, Board.ROWS) * Board.CELL * 0.5
			for seg in SpellCtrl.stencil_segments(sid):
				if out.is_empty():
					out.append(mid + seg[0])
				out.append(mid + seg[1])
		return out
	if step == RAISE:
		if game.rp_y < 0.0:
			for y in [game.RP_BOT, game.RP_TOP - 40.0]:
				out.append(game.right_pillar.position + Vector2(game.RP_X, y))
	elif step == SPELL:
		if _charge < 0.0:
			out.append(game.left_pillar.position + Vector2(game.SPELL_X, game.SPELL_Y0 + game.SPELL_DY * game.spells.order.find(spell_id())))
	else:
		for p in lit_pair():
			out.append(_at(p))
	return out


func _draw_trail(ci: Control) -> void:
	if over or game.intro_active or game.paused:
		return
	if step == MUMMY and playing:
		for r in Board.ROWS:
			for c in Board.COLS:
				var b = game.board.grid[r][c]
				if b != null and b.sp == "mummy" and b.fy >= 0.0:
					_tap(ci, _at(Vector2(c, r)))
	var path := light_path()
	if path.is_empty():
		return
	if path.size() == 1:
		_tap(ci, path[0])
		return
	var total := 0.0
	for i in range(1, path.size()):
		total += path[i].distance_to(path[i - 1])
	total = maxf(1.0, total)
	var fade := clampf(_t / 0.4, 0.0, 1.0)
	var steps := clampi(int(total / 5.0), 12, 90)
	if Settings.reduce_motion():
		for i in steps + 1:
			var u := float(i) / steps
			_blob(ci, _along(path, u * total), 26.0 + 16.0 * u, (0.05 + 0.10 * u) * fade)
		return
	# a comet of light: slow in, slow out, and its tail keeps the way lit behind it
	var run := maxf(TRAIL_TIME, total / 420.0)
	var k := fmod(_t, run + TRAIL_REST) / run
	var head := smoothstep(0.0, 1.0, minf(k, 1.0))
	var gone := clampf((k - 1.0) * run / TRAIL_REST, 0.0, 1.0)
	var tail := maxf(0.35, 110.0 / total)
	for i in steps + 1:
		var u := float(i) / steps
		if u > head:
			break
		var near := clampf(1.0 - (head - u) / tail, 0.0, 1.0)
		_blob(ci, _along(path, u * total), lerpf(15.0, 34.0, near), (0.03 + 0.15 * near * near) * (1.0 - gone) * fade)
	_blob(ci, _along(path, head * total), 40.0 + 34.0 * gone, 0.6 * (1.0 - gone) * fade * minf(1.0, k * 5.0))


func _tap(ci: Control, at: Vector2) -> void:
	var k := 0.45 if Settings.reduce_motion() else _tap_beat()
	_blob(ci, at, lerpf(74.0, 46.0, k), 0.10 + 0.42 * k)


func _blob(ci: Control, at: Vector2, r: float, a: float) -> void:
	ci.draw_texture_rect(DISC, Rect2(at - Vector2(r, r), Vector2(r, r) * 2.0), false, Color(LIGHT, a))


static func _along(path: PackedVector2Array, d: float) -> Vector2:
	for i in range(1, path.size()):
		var l := path[i].distance_to(path[i - 1])
		if d <= l or i == path.size() - 1:
			return path[i - 1].lerp(path[i], clampf(d / maxf(0.001, l), 0.0, 1.0))
		d -= l
	return path[0]


# ---------------- the strip ----------------

## One sentence on torn paper, between the portrait and the stones. The old strip leaves as the new one unrolls.
func _say(key: String) -> void:
	if key == line:
		return
	line = key
	if strip != null:
		var old := strip
		old.remove_meta("banner")
		var out := old.create_tween().set_ignore_time_scale(true)
		out.tween_property(old, "modulate:a", 0.0, 0.14)
		out.tween_callback(old.queue_free)
	strip = null
	if key == "":
		return
	const PAD := 28.0
	var text := tr(key)
	var font: Font = game.hudb_font()
	var fs := Ui.fs(STRIP_FONT)
	var w := STRIP_W - 64.0
	while fs > 18 and _lines(font, text, w, fs) > 2:
		fs -= 1
	var rows := _lines(font, text, w, fs)
	if rows == 2:                      # two lines of about the same length
		while w > 260.0 and _lines(font, text, w - 12.0, fs) == 2:
			w -= 12.0
	else:
		w = font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x + 4.0
	var sz := Vector2(w + 64.0, font.get_height(fs) * rows + 20.0)
	var full := sz + Vector2(PAD, PAD) * 2.0
	_strip_mat = ShaderMaterial.new()
	_strip_mat.shader = PAPER
	var params := {"noise_tex": NOISE, "grain_tex": GRAIN, "hatch_tex": HATCH, "size": full, "pad": PAD, "col": game.HUDB_PAPER,
		"hatch": 0.35, "seed": 2.0 + step}
	for p in params:
		_strip_mat.set_shader_parameter(p, params[p])
	strip = Control.new()
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.size = full
	strip.pivot_offset = full * 0.5
	strip.position = Vector2(360.0 - full.x * 0.5, strip_y() - PAD)
	strip.rotation_degrees = -0.8
	# the callouts of the game open under it, like under a banner
	strip.set_meta("banner", maxf(game.CALLOUT_Y, strip_y() + sz.y + 14.0))
	var paper := ColorRect.new()
	paper.size = full
	paper.material = _strip_mat
	paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.add_child(paper)
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", game.HUDB_SEPIA)
	l.add_theme_constant_override("line_spacing", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.position = Vector2(PAD + 28.0, PAD)
	l.size = Vector2(w + 8.0, sz.y)
	strip.add_child(l)
	game.callouts.add_child(strip)
	var tw := strip.create_tween().set_ignore_time_scale(true).set_parallel(true)
	if Settings.reduce_motion():
		strip.modulate.a = 0.0
		tw.tween_property(strip, "modulate:a", 1.0, 0.18)
		return
	l.modulate.a = 0.0
	var m := _strip_mat
	m.set_shader_parameter("open", 0.0)
	tw.tween_method(func(v: float): m.set_shader_parameter("open", v), 0.0, 1.0, 0.30).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 1.0, 0.16).set_delay(0.12)


static func _lines(font: Font, text: String, w: float, fs: int) -> int:
	return int(round(font.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y / font.get_height(fs)))


## Top of the paper in hud pixels: right under the portrait, on any screen.
func strip_y() -> float:
	return STRIP_AT + game.hud_top.position.y


# ---------------- leaving ----------------

func _build_skip() -> void:
	skip_layer = CanvasLayer.new()
	skip_layer.layer = 46              # over the 3-2-1: the lesson can be skipped from the first second
	add_child(skip_layer)
	skip = Button.new()
	skip.flat = true
	skip.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed", "focus", "disabled"]:
		skip.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	skip.size = Vector2(132, 72)
	skip.position = Vector2(582, 122.0 + game.safe_top)
	skip.name = "Skip"
	skip.pressed.connect(_skip)
	var pad := DrawBox.new(func(ci: Control):
		game._hudb_paper(ci, "score_front", Rect2(16, 14 + (2.0 if skip.button_pressed else 0.0), 100, 42), game.HUDB_PAPER, false, false), Vector2(132, 72))
	skip.add_child(pad)
	skip.button_down.connect(pad.queue_redraw)
	skip.button_up.connect(pad.queue_redraw)
	var l: Label = game._hudb_label(tr("LESSON_SKIP"), Ui.fs(23), "serif")
	StoneUi.fit(l, 88.0)
	l.position = Vector2(16, 14)
	l.size = Vector2(100, 42)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	skip.add_child(l)
	skip_layer.add_child(skip)


func _skip() -> void:
	if over:
		return
	Settings.haptic(12, 0.3)
	_end()
	_leave("menu" if replay else "play")


## The lesson is over, one way or the other: it is not offered again.
func _end() -> void:
	over = true
	playing = false
	trail.queue_redraw()
	skip_layer.visible = false
	game.board.running = false
	game.game_over = true
	game._drop_aim()
	Save.tutorial_done = true
	Save.save_data()


func _finish() -> void:
	_end()
	_say("")
	game._open_results()
	poster = Poster.new()
	game.results.add_child(poster)
	poster.setup(game, "won", {"god": game.god_id, "title": StoneUi.sentence(tr("LESSON_DONE")), "goal": tr("LESSON_DONE_LINE")})
	game._result_button(poster, tr("LESSON_PLAY"), "lapis", 46, Rect2(96, 930, 528, 128), _leave.bind("play"))
	if replay:
		game._result_button(poster, tr("OVER_MENU"), "sand", 34, Rect2(192, 1096, 336, 100), _leave.bind("menu"))


func _leave(way: String) -> void:
	if Save.lesson != self:
		return                         # a second tap while the screen changes
	Save.lesson = null                 # what comes next counts again
	left.emit(way)
