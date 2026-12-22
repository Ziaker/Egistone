extends Control
## The results as a poster (creator's pick A "Cartaz", 2026-12-22): torn paper and halftone of HUD B, the god's reaction
## portrait in the place of honour, stars of struck gold with what each one asks. The same language for a stage won, a stage
## lost and the end of an Endless run. game_3d builds the data and lays its own buttons under it.
##
## setup(game, kind, data). kind "won" | "lost" | "over". data:
##   god, title, goal, stars (0..3), conds [3 texts], stats [[label, value, coin?, amount that counts up or -1]...],
##   freed (god id or ""), freed_text, progress (0..1), progress_text, score, best (record before the run), best_text,
##   record_text, shelf (true: room for the achievement ribbons)

const DrawBox := preload("res://scripts/draw_box.gd")
const BACK := preload("res://scripts/fx/results_back.gdshader")
const PAPER := preload("res://scripts/fx/torn_paper.gdshader")
const STAR := preload("res://scripts/fx/results_star.gdshader")
const NOISE := preload("res://assets/ui/nilo/alive/noise.png")
const GRAIN := preload("res://assets/ui/hud_b/crayon_tile.png")
const HATCH := preload("res://assets/ui/hud_b/hatch_tight.png")
const COIN := preload("res://assets/art/ui/coin_icon.png")
const REACT := "res://assets/ui/hud_b/reactions/%s_%s.png"
const SRC := Vector2(368, 491)             # a reaction portrait with its margin
const FOOT := 445.0                        # where its block of colour ends
const BLEED := 700.0                       # the background goes this far beyond the 720 x 1280 layout (tall phones)
const PAPER_COL := Color("f4dcc0")
const SEPIA := Color("3a1c18")
const CREAM := Color("fbe9d2")
const GOLD := Color("ffd27a")
const DULL := Color("c9bfb9")
const RIBBON := {"ra": Color("b8331f"), "anubis": Color("6d3350"), "set": Color("a8431f")}
const RIBBON_LOST := Color("4a1c2a")
const SPARKS := [Color("ffd36b"), Color("fff0b8"), Color("e8892a")]
const STARS_AT := [Vector2(140, 714), Vector2(360, 710), Vector2(580, 714)]
const STARS_R := [73.0, 83.0, 73.0]
const SHELF_Y := 690.0                     # the first achievement ribbon
const PENTA := [0, 3, 5, 7, 10, 12]        # A minor pentatonic, like the matches: the ticks of the count climb it
const TICK_GAP := 0.045                    # s; faster than this the ticks run into each other

var game
var kind := "won"
var d := {}
var t := 0.0
var landed := false                        # everything is in its place
var _still := false
var _anims: Array = []                     # {fn, to, tw}
var _late: Array = []                      # what must have happened by the end
var _back: ShaderMaterial
var _papers: Array = []
var _stars: Array = []                     # {node, mat}
var _world: Control                        # everything but the background and the sparks: it shakes
var _shake := 0.0
var _dust: Control
var _grains: Array = []
var _rng := RandomNumberGenerator.new()
var _serif: Font
var _end := 0.0
var _mute := false                         # the show is being skipped: only its last word sounds
var _tick_at := -1
var _tick_t := -1.0


func setup(p_game, p_kind: String, data: Dictionary) -> void:
	game = p_game
	kind = p_kind
	d = data
	_still = Settings.reduce_motion()
	size = Vector2(720, 1280)
	_rng.randomize()
	_serif = game.hudb_font()
	_back = _mat(BACK, {"size": Vector2(720, 1280) + Vector2(BLEED, BLEED) * 2.0, "origin": Vector2(BLEED, BLEED), "show": 0.0,
		"grim": 0.0 if kind == "won" else 1.0, "accent": game.HUDB_GODS.get(d.god, game.HUDB_GODS.ra).acc})
	_quad(Rect2(-BLEED, -BLEED, 720 + BLEED * 2.0, 1280 + BLEED * 2.0), _back, self)
	_world = Control.new()
	_world.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_world)
	_dust = DrawBox.new(_draw_dust, Vector2(720, 1280))
	add_child(_dust)
	_go(_put.bind(_back, "show"), 0.0, 1.0, 0.0, 0.42, Tween.TRANS_SINE)
	match kind:
		"won":
			_won()
		"lost":
			_lost()
		_:
			_over()
	_at(_end, func() -> void: landed = true, true)
	if _still:
		finish()


## Everything lands at once: a tap, or reduced motion.
func finish() -> void:
	_mute = true
	for a in _anims:
		a.tw.kill()
		a.fn.call(a.to)
	_anims.clear()
	_mute = false
	for f in _late:
		f.call()
	_late.clear()


func _gui_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.pressed and not landed:
		finish()


## Runs fn `delay` s into the show, or at once if it is skipped or already over.
func when(delay: float, fn: Callable) -> void:
	if landed:
		fn.call()
	else:
		_at(delay, fn, true)


## How many stars the board shows as won (tests).
func stars_shown() -> Vector2i:
	return Vector2i(int(d.get("stars", 0)), _stars.size())


# ---------------- clock ----------------

func _go(fn: Callable, from: float, to: float, delay: float, dur: float, trans := Tween.TRANS_CUBIC, ease_ := Tween.EASE_OUT) -> void:
	fn.call(from)
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_interval(maxf(delay, 0.001))
	tw.tween_method(fn, from, to, dur).set_trans(trans).set_ease(ease_)
	_anims.append({"fn": fn, "to": to, "tw": tw})
	_end = maxf(_end, delay + dur)


## An instant of the show; `keep`: it must also happen when the show is skipped.
func _at(delay: float, fn: Callable, keep := false) -> void:
	var once := {"done": false}
	var f := func() -> void:
		if not once.done:
			once.done = true
			fn.call()
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_interval(maxf(delay, 0.001))
	tw.tween_callback(f)
	_anims.append({"fn": func(_v) -> void: pass, "to": 0.0, "tw": tw})
	if keep:
		_late.append(f)


func _put(v: float, m: ShaderMaterial, k: String) -> void:
	m.set_shader_parameter(k, v)


func _fade(v: float, c: CanvasItem) -> void:
	c.modulate.a = v


func _snd(n: String, pitch := 1.0, db := 0.0) -> void:
	if not _still and not _mute:
		game._sfx(n, pitch, db)


## A sound of the results' own kit (tools/audio/results_sfx.py). Until the creator picks one, the sound used so far.
func _res(part: String, before := "", pitch := 1.0, db := 0.0) -> void:
	if game.sfx.has("res_" + part):
		_snd("res_" + part)
	elif before != "":
		_snd(before, pitch, db)


## The points going up, `u` 0..1 of this stretch in `steps` ticks: they climb an octave, and past the record (`gold`) they
## turn to gold and climb the next one.
func _tick(u: float, steps: int, gold: bool) -> void:
	u = lerpf(1.0 - pow(1.0 - u, 1.0 / 3.0), u, 0.35)   # the number crawls at its end (cubic): the ticks slow down less, or they would fall silent
	var k := int(u * steps) + (1000 if gold else 0)
	if k == _tick_at or (t - _tick_t < TICK_GAP and u < 1.0):
		return
	_tick_at = k
	_tick_t = t
	var n := "res_%s_%d" % ["gold" if gold else "count", _rng.randi() % 3]
	_snd(n, pow(2.0, PENTA[mini(int(u * PENTA.size()), PENTA.size() - 1)] / 12.0))


func _hit(power: float) -> void:
	if not _still:
		_shake = maxf(_shake, power)
		Settings.haptic(int(14 + 40 * power), 0.3 + 0.5 * power)


func _process(dt: float) -> void:
	if _still:
		return
	dt /= maxf(0.05, Engine.time_scale)
	t += dt
	_back.set_shader_parameter("t", t)
	for m in _papers:
		m.set_shader_parameter("boil", float(int(t * 8.0) % 3))
	_shake = maxf(0.0, _shake - dt * 2.6)
	_world.position = Vector2(sin(t * 91.0), cos(t * 77.0)) * _shake * _shake * 26.0
	if _grains.is_empty():
		return
	for q in _grains:
		q.t += dt
		q.v.y += q.g * dt
		q.v *= 1.0 - minf(1.0, q.drag * dt)
		q.p += q.v * dt
		q.a += q.w * dt
	_grains = _grains.filter(func(q): return q.t < q.l)
	_dust.queue_redraw()


# ---------------- pieces ----------------

func _mat(shader: Shader, p: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("noise_tex", NOISE)
	for k in p:
		m.set_shader_parameter(k, p[k])
	return m


func _quad(r: Rect2, m: ShaderMaterial, parent: Control) -> ColorRect:
	var c := ColorRect.new()
	c.position = r.position
	c.size = r.size
	c.pivot_offset = r.size * 0.5
	c.material = m
	c.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


## A torn paper centred on `c`.
func _paper(c: Vector2, sz: Vector2, deg: float, col: Color, extra := {}) -> ColorRect:
	const PAD := 28.0
	var full := sz + Vector2(PAD, PAD) * 2.0
	var p := {"size": full, "pad": PAD, "col": col, "grain_tex": GRAIN, "hatch_tex": HATCH, "seed": _rng.randf() * 9.0}
	p.merge(extra, true)
	var m := _mat(PAPER, p)
	_papers.append(m)
	var q := _quad(Rect2(c - full * 0.5, full), m, _world)
	q.rotation_degrees = deg
	return q


## One line centred on `c`, in the player's text size but never wider than `w`.
func _label(text: String, sz: int, font: String, col: Color, c: Vector2, w: float, parent: Control = null, tallest := 999) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", _serif if font == "serif" else Ui.font(font))
	l.add_theme_font_size_override("font_size", mini(Ui.fs(sz), tallest))
	StoneUi.fit(l, w)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.size = Vector2(w, ceilf(l.get_theme_font("font").get_height(l.get_theme_font_size("font_size"))))   # no size of its own before it is drawn
	l.position = c - l.size * 0.5
	l.pivot_offset = l.size * 0.5
	l.mouse_filter = MOUSE_FILTER_IGNORE
	(parent if parent != null else _world).add_child(l)
	return l


func _shadow(l: Label, y := 3) -> Label:
	l.add_theme_color_override("font_shadow_color", Color(0.05, 0.03, 0.06, 0.75))
	l.add_theme_constant_override("shadow_offset_x", 0)
	l.add_theme_constant_override("shadow_offset_y", y)
	return l


## A reaction portrait, `c`: the middle of the foot of its block of colour. null: this god has no such art.
func _portrait(god: String, mood: String, c: Vector2, k: float) -> Control:
	var base := REACT % [god, mood]
	if not ResourceLoader.exists(base):
		return null
	var box := Control.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.size = SRC * k
	box.pivot_offset = Vector2(SRC.x * 0.5, FOOT) * k
	box.position = c - box.pivot_offset
	_world.add_child(box)
	for part in ["_shadow", "", "_halo_0"]:
		var tr := TextureRect.new()
		tr.texture = load(base.replace(".png", part + ".png"))
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.size = box.size
		tr.position = Vector2(9, 12) * k if part == "_shadow" else Vector2.ZERO
		tr.mouse_filter = MOUSE_FILTER_IGNORE
		box.add_child(tr)
	return box


func _enter_portrait(box: Control, delay: float, from := Vector2.ZERO) -> void:
	if box == null:
		return
	var at := box.position
	_go(func(v: float) -> void:
		box.modulate.a = clampf(v * 5.0, 0.0, 1.0)
		box.scale = Vector2.ONE * lerpf(1.5, 1.0, v)
		box.position = at + from * (1.0 - v), 0.0, 1.0, delay, 0.20, Tween.TRANS_QUART, Tween.EASE_IN)
	_at(delay + 0.20, func() -> void:
		_res("slam", "slam", 1.1, -2.0)
		_hit(0.55)
		_scraps(Rect2(at + box.size * Vector2(0.05, 0.75), box.size * Vector2(0.9, 0.2)), 18, [PAPER_COL, game.HUDB_GODS.get(d.god, game.HUDB_GODS.ra).acc, Color("c0573a")]))


func _pop(n: Control, delay: float) -> void:
	_go(func(v: float) -> void:
		n.scale = Vector2(v, v)
		n.modulate.a = clampf(v * 3.0, 0.0, 1.0), 0.0, 1.0, delay, 0.28, Tween.TRANS_BACK)


func _title(y: float, delay: float) -> void:
	var rb := _paper(Vector2(360, y), Vector2(600, 84), -3.0, RIBBON.get(d.god, RIBBON.ra) if kind == "won" else RIBBON_LOST,
		{"notch": 26.0, "ghost_col": Color("e9a06a")})
	var l := _shadow(_label(d.title, 56, "serif", CREAM, rb.size * 0.5 + Vector2(0, -3), 520, rb, 62))
	_go(_put.bind(rb.material, "open"), 0.0, 1.0, delay, 0.26)
	_go(_fade.bind(l), 0.0, 1.0, delay + 0.10, 0.14)
	_at(delay, func() -> void: _res("title", "raise", 1.3, -8.0))


func _goal(y: float, delay: float) -> void:
	_go(_fade.bind(_shadow(_label(d.goal, 27, "body", CREAM, Vector2(360, y), 640, null, 29))), 0.0, 1.0, delay, 0.2)


# ---------------- a stage won ----------------

func _won() -> void:
	const P := 0.22
	var me := _portrait(d.god, "vitoria", Vector2(360, 492), 1.17)
	var her: Control
	if String(d.get("freed", "")) != "":
		her = _portrait(d.freed, "vitoria", Vector2(532, 492), 1.006)
	_enter_portrait(me, P)
	var tt := P + 0.42
	_title(506.0, tt)
	_goal(586.0, tt + 0.12)
	for i in 3:
		var s: float = STARS_R[i] * 3.1
		var m := _mat(STAR, {"size": s, "radius": STARS_R[i], "hatch_tex": HATCH, "seed": float(i) * 1.7, "won": 0.0})
		var n := _quad(Rect2(STARS_AT[i] - Vector2(s, s) * 0.5, Vector2(s, s)), m, _world)
		_stars.append({"node": n, "mat": m})
		_go(func(v: float) -> void: n.scale = Vector2(v, v), 0.0, 1.0, tt + 0.06 * i, 0.26, Tween.TRANS_BACK)
		var l := _shadow(_label(d.conds[i], 30, "num", GOLD if i < int(d.stars) else DULL, Vector2(STARS_AT[i].x, 818), 204, null, 38))
		_go(_fade.bind(l), 0.0, 1.0, tt + 0.1 + 0.07 * i, 0.2)
	var ts := tt + 0.42
	for i in int(d.stars):
		_win_star(i, ts + 0.34 * i)
	var te := ts + 0.34 * int(d.stars) + 0.10
	_stats(906.0, te)
	if String(d.get("freed", "")) != "":
		_free(me, her, te + 0.75)


func _win_star(i: int, delay: float) -> void:
	var n: Control = _stars[i].node
	var m: ShaderMaterial = _stars[i].mat
	_go(func(v: float) -> void:
		if v > 0.0:                       # until its turn comes, the scale belongs to the entrance
			n.scale = Vector2.ONE * lerpf(1.0, 0.72, v), 0.0, 1.0, delay - 0.10, 0.10, Tween.TRANS_QUAD)
	_go(_put.bind(m, "won"), 0.0, 1.0, delay, 0.03)
	_go(func(v: float) -> void:
		if v > 0.0:
			n.scale = Vector2.ONE * lerpf(0.72, 1.0, v)
			n.rotation_degrees = [-7.0, 3.0, 8.0][i] * v, 0.0, 1.0, delay, 0.42, Tween.TRANS_BACK)
	_go(func(v: float) -> void: m.set_shader_parameter("flash", v if v < 1.0 else 0.0), 1.0, 0.0, delay, 0.34, Tween.TRANS_QUAD)
	_go(_put.bind(m, "glint"), -0.2, 1.2, delay + 0.45, 0.55, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	_at(delay, func() -> void:
		_res("star_%d" % (i + 1), "sun_ding", 1.0 + 0.17 * i, -3.0)
		_hit(0.28 + 0.14 * i)
		_burst(STARS_AT[i], 16 + 8 * i, 330.0 + 60.0 * i))


## The next god joins: the winner steps aside and the freed one lands next to them.
func _free(me: Control, her: Control, delay: float) -> void:
	var cap := Vector2(532, 433)
	if her == null:
		cap = Vector2(360, 440)
	else:
		if me != null:
			var x0 := me.position.x
			_go(func(v: float) -> void:
				if v > 0.0:
					me.position.x = lerpf(x0, 196.0 - me.pivot_offset.x, v)
					me.scale = Vector2.ONE * lerpf(1.0, 0.86, v), 0.0, 1.0, delay - 0.06, 0.30, Tween.TRANS_BACK)
		_enter_portrait(her, delay, Vector2(420, 0))
	var rb := _paper(cap, Vector2(300, 46), 2.5, Color("f5bf64"), {"notch": 14.0})
	_label(String(d.freed_text).to_upper(), 27, "num", SEPIA, rb.size * 0.5, 258, rb, 34)
	_pop(rb, delay + 0.34)
	_at(delay + 0.36, func() -> void:
		_res("freed", "grade_perfect", 1.0, -5.0)
		_burst(cap, 26, 420.0))


# ---------------- numbers ----------------

func _stats(y: float, delay: float) -> void:
	var rows: Array = d.stats
	var w := 648.0 / rows.size()
	var bg := _paper(Vector2(360, y), Vector2(648, 110), 0.8, PAPER_COL, {"hatch": 0.55})
	_go(func(v: float) -> void:
		bg.modulate.a = clampf(v * 3.0, 0.0, 1.0)
		bg.position.y = y - bg.size.y * 0.5 + 60.0 * (1.0 - v), 0.0, 1.0, delay, 0.30, Tween.TRANS_BACK)
	for i in rows.size():
		var o := bg.size * 0.5 + Vector2(w * (i + 0.5) - 324.0, 0)
		var coin: bool = rows[i][2]
		var tv := delay + 0.12 + 0.12 * i
		if i > 0:
			var ln := _quad(Rect2(o + Vector2(-w * 0.5 - 1.5, -34), Vector2(3, 68)), null, bg)
			ln.color = Color("c0573a", 0.55)
		var name_ := _label(rows[i][0], 21, "body", Color(SEPIA, 0.85), o + Vector2(0, -34), w - 20, bg, 24)
		var val := _label(rows[i][1], 44, "serif", SEPIA, o + Vector2(20 if coin else 0, 16), w - (72 if coin else 24), bg, 47)
		for q in [name_, val]:
			_go(_fade.bind(q), 0.0, 1.0, tv, 0.18)
		if coin:
			var tw: float = _serif.get_string_size(val.text, HORIZONTAL_ALIGNMENT_LEFT, -1, val.get_theme_font_size("font_size")).x
			var ic := TextureRect.new()
			ic.texture = COIN
			ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			ic.size = Vector2(42, 42)
			ic.pivot_offset = Vector2(21, 21)
			ic.position = o + Vector2(20 - tw * 0.5 - 48, -5)
			ic.mouse_filter = MOUSE_FILTER_IGNORE
			bg.add_child(ic)
			_pop(ic, tv)
			_at(tv, _res.bind("coin"))
			_at(tv + 0.5, func() -> void:
				if not game.sfx.has("res_coin"):
					_snd("coin_ching", 1.0, -7.0))
		var amount: int = rows[i][3]
		if amount > 0:
			_go(func(v: float) -> void: val.text = ("+" if coin else "") + StoneUi.group(int(round(v))), 0.0, float(amount), tv, 0.65)


# ---------------- a stage lost ----------------

func _lost() -> void:
	const P := 0.22
	_enter_portrait(_portrait(d.god, "derrota", Vector2(360, 672), 1.53), P)
	var tt := P + 0.42
	_title(690.0, tt)
	_goal(776.0, tt + 0.12)
	_bar(Vector2(360, 836), tt + 0.40)
	_bury(0.35)


func _bar(c: Vector2, delay: float) -> void:
	const W := 520.0
	const H := 34.0
	var k: float = clampf(d.progress, 0.0, 1.0)
	var fill := {"k": 0.0}
	var bar := DrawBox.new(func(ci: Control) -> void:
		var x: float = W * k * fill.k
		ci.draw_rect(Rect2(0, 0, W, H), Color(0.04, 0.02, 0.05, 0.6))
		if x > 9.0:
			ci.draw_rect(Rect2(4, 4, x - 8.0, H - 8), Color("d9572f"))
			ci.draw_texture_rect(HATCH, Rect2(4, 4, x - 8.0, H - 8), true)
			ci.draw_rect(Rect2(x - 7.0, 1, 5, H - 2), CREAM)
		ci.draw_polyline(PackedVector2Array([Vector2.ZERO, Vector2(W * 0.5, 1.2), Vector2(W, 0), Vector2(W + 0.6, H), Vector2(W * 0.5, H - 1),
			Vector2(0, H), Vector2.ZERO]), CREAM, 3.0, true), Vector2(W, H))
	bar.position = c - Vector2(W, H) * 0.5
	bar.texture_repeat = CanvasItem.TEXTURE_REPEAT_ENABLED
	_world.add_child(bar)
	_go(func(v: float) -> void:
		fill.k = v
		bar.queue_redraw(), 0.0, 1.0, delay, 0.75)
	_go(_fade.bind(bar), 0.0, 1.0, delay - 0.12, 0.12)
	_go(_fade.bind(_shadow(_label(d.progress_text, 34, "num", CREAM, c + Vector2(0, 50), 520, null, 42))), 0.0, 1.0, delay, 0.2)


## The sands won: they heap up at the foot of the poster, behind the buttons.
func _bury(delay: float) -> void:
	_go(_put.bind(_back, "crest"), 1400.0, 966.0, delay, 1.7, Tween.TRANS_SINE)
	_at(delay, func() -> void: _res("sand", "sand_crumble", 0.8, -6.0))
	for i in 46:
		_at(delay + 0.03 * i, func() -> void:
			for k in 3:
				_grain(Vector2(_rng.randf() * 720, -10), Vector2(_rng.randf_range(-20, 20), _rng.randf_range(260, 560)), _rng.randf_range(0.9, 1.6),
					_rng.randf_range(1.4, 3.2), Color("c98258") * _rng.randf_range(0.8, 1.15), 640.0))


# ---------------- the end of an Endless run ----------------

func _over() -> void:
	const P := 0.22
	var shelf: bool = d.get("shelf", false)
	var c := Vector2(360, 402)
	var sad := _portrait(d.god, "derrota", c, 0.95)
	_enter_portrait(sad, P)
	var tt := P + 0.42
	_title(420.0, tt)
	var target: int = d.score
	var best: int = d.best
	var record := target > best
	var nc := Vector2(360, 531 if shelf else 564)
	var num := _shadow(_label(StoneUi.group(target), 156, "num", CREAM, nc, 660, null, 156), 6)
	var tn := tt + 0.30
	const DUR := 1.5
	_go(_fade.bind(num), 0.0, 1.0, tn, 0.15)
	var roll := func(v: float) -> void: num.text = StoneUi.group(int(round(v)))
	var line := Vector2(360, 647 if shelf else 681)
	var old := _shadow(_label(d.best_text, 30, "body", Color(CREAM, 0.9), line, 640, null, 38))
	var te := tn + DUR + 0.15
	if record:
		# the number runs to the old record, holds its breath, and goes past it, from there on in gold
		var rise := rise_time(target, best)
		var th := tn + DUR * 0.62 + 0.10 + rise
		if best > 0:
			_go(func(v: float) -> void:
				if v < 1.0 or not landed:
					roll.call(best * v)
				if v > 0.0:
					_tick(v, 16, false), 0.0, 1.0, tn, DUR * 0.62)
			_at(th - rise, func() -> void:
				num.add_theme_color_override("font_color", GOLD)
				_res("pass"))
			_go(func(v: float) -> void:
				if v > 0.0:
					roll.call(lerpf(best, target, v))
					_tick(v, int(rise * 17.0), true), 0.0, 1.0, th - rise, rise)
		else:
			_go(func(v: float) -> void:
				roll.call(target * v)
				if v > 0.0:
					_tick(v, 22, false), 0.0, 1.0, tn, th - tn)
		_go(_fade.bind(old), 0.0, 1.0 if best > 0 else 0.0, tn + 0.1, 0.2)
		_celebrate(th, sad, c, num, nc, old, line)
		te = th + 0.55
	else:
		_go(func(v: float) -> void:
			roll.call(target * v)
			if v > 0.0:
				_tick(v, 22, false), 0.0, 1.0, tn, DUR)
		_go(_fade.bind(old), 0.0, 1.0, tn + 0.1, 0.2)
		_bury(0.5)
	_stats(836.0 if shelf else 812.0, te)


## How long the number climbs past the record: 0.36 s for a record beaten by a hair, up to 2 s when it is doubled (creator,
## 2026-12-22: it depends on the difference).
static func rise_time(points: int, best: int) -> float:
	return 0.36 if best <= 0 else lerpf(0.36, 2.0, clampf(float(points - best) / best, 0.0, 1.0))


## The record falls: the god lifts their head, the night opens in rays, the line becomes a gold ribbon.
func _celebrate(th: float, sad: Control, c: Vector2, num: Label, nc: Vector2, old: Label, line: Vector2) -> void:
	var proud := _portrait(d.god, "vitoria", c, 0.95)
	if proud != null:
		proud.visible = false
		_world.move_child(proud, sad.get_index() + 1 if sad != null else 0)
		_go(func(v: float) -> void: proud.scale = Vector2.ONE * lerpf(1.22, 1.0, v), 0.0, 1.0, th, 0.40, Tween.TRANS_BACK)
	_go(_put.bind(_back, "grim"), 1.0, 0.0, th, 0.18)
	_go(func(v: float) -> void:
		if v > 0.0:
			num.scale = Vector2.ONE * lerpf(1.16, 1.0, v), 0.0, 1.0, th, 0.42, Tween.TRANS_BACK)
	_at(th, func() -> void:
		if proud != null:
			proud.visible = true
			if sad != null:
				sad.visible = false
		old.visible = false
		num.add_theme_color_override("font_color", GOLD)
		_res("record", "grade_perfect")
		if not game.sfx.has("res_record"):
			_snd("impact", 1.0, -6.0)
		_hit(0.85)
		_burst(nc, 46, 640.0), true)
	var rb := _paper(line, Vector2(400, 60), -2.0, Color("f5bf64"), {"notch": 20.0})
	_label(String(d.record_text).to_upper(), 38, "num", SEPIA, rb.size * 0.5, 336, rb, 46)
	_pop(rb, th + 0.06)


## When the achievement ribbons may come in.
func shelf_time() -> float:
	return 0.0 if _still else _end


# ---------------- sparks, scraps, sand ----------------

func _grain(p: Vector2, v: Vector2, life: float, r: float, c: Color, g: float, drag := 0.0, shape := 0) -> void:
	if not _still:
		_grains.append({"p": p, "v": v, "l": life, "t": 0.0, "r": r, "c": c, "g": g, "drag": drag, "s": shape, "a": _rng.randf() * TAU, "w": _rng.randf_range(-9, 9)})


func _burst(c: Vector2, n: int, sp: float) -> void:
	for i in n:
		var v := Vector2.from_angle(TAU * (float(i) + _rng.randf()) / n) * sp * _rng.randf_range(0.45, 1.0)
		_grain(c + v * 0.10, v, _rng.randf_range(0.35, 0.75), _rng.randf_range(2.0, 4.6), SPARKS[i % SPARKS.size()], 420.0, 2.4, 1)


func _scraps(r: Rect2, n: int, cols: Array) -> void:
	for i in n:
		_grain(r.position + Vector2(_rng.randf(), _rng.randf()) * r.size, Vector2(_rng.randf_range(-260, 260), _rng.randf_range(-260, -40)),
			_rng.randf_range(0.5, 1.0), _rng.randf_range(3.0, 7.0), cols[i % cols.size()], 760.0, 0.8, 2)


func _draw_dust(ci: Control) -> void:
	for q in _grains:
		var k: float = q.t / q.l
		var c := Color(q.c, clampf((1.0 - k) * 2.2, 0.0, 1.0))
		match int(q.s):
			0:
				ci.draw_circle(q.p, q.r, c, true, -1.0, true)
			1:   # a spark: a streak along its way
				var way: Vector2 = (q.v as Vector2).normalized()
				var w: Vector2 = way.orthogonal() * q.r * (1.0 - k) * 0.5
				ci.draw_primitive(PackedVector2Array([q.p + way * q.r * 1.8, q.p + w, q.p - way * q.r * 3.6 * (1.0 - k * 0.6), q.p - w]),
					PackedColorArray([Color(1, 1, 0.9, c.a), c, Color(c, 0.0), c]), PackedVector2Array())
			2:   # a scrap of paper, tumbling
				var ax: Vector2 = Vector2.from_angle(q.a) * q.r
				var ay: Vector2 = ax.orthogonal() * (0.25 + 0.75 * absf(sin(q.a * 1.7)))
				ci.draw_colored_polygon(PackedVector2Array([q.p - ax, q.p + ay, q.p + ax * 0.8, q.p - ay * 0.9]), c)
