extends Control
## A full-screen poster in the paper language of HUD B (creator, 2026-12-22): a halftone night sheet, torn papers, the god's reaction
## portrait, a title on a ribbon, sparks and scraps, and the clock that lands everything at once when the show is skipped.
## Staged by results_board.gd (the results), choice_board.gd (the choice of a spell upgrade or a relic), reward_board.gd (every reward that
## waits, on one sheet) and reward_ribbon.gd (the ribbon that announces them).

const DrawBox := preload("res://scripts/draw_box.gd")
const PAPER := preload("res://scripts/fx/torn_paper.gdshader")
const MEDAL := preload("res://scripts/fx/choice_medal.gdshader")
const NOISE := preload("res://assets/ui/nilo/alive/noise.png")
const GRAIN := preload("res://assets/ui/hud_b/crayon_tile.png")
const HATCH := preload("res://assets/ui/hud_b/hatch_tight.png")
const REACT := "res://assets/ui/hud_b/reactions/%s_%s.png"
const SRC := Vector2(368, 491)             # a reaction portrait with its margin
const FOOT := 445.0                        # where its block of colour ends
const BLEED := 700.0                       # the background goes this far beyond the 720 x 1280 layout (tall phones)
const PAPER_COL := Color("f4dcc0")
const SEPIA := Color("3a1c18")
const CREAM := Color("fbe9d2")
const GOLD := Color("ffd27a")
const RIBBON := {"ra": Color("b8331f"), "anubis": Color("6d3350"), "set": Color("a8431f"), "horus": Color("5c3763")}
const SPARKS := [Color("ffd36b"), Color("fff0b8"), Color("e8892a")]

var game
var d := {}
var t := 0.0
var _still := false                        # reduced motion: everything is in its place at once
var _anims: Array = []                     # {fn, to, tw}
var _late: Array = []                      # what must have happened by the end
var _back: ShaderMaterial
var _papers: Array = []
var _world: Control                        # everything but the background and the sparks: it shakes
var _shake := 0.0
var _dust: Control
var _boil := 0
var _emblems: Array = []                   # the printed emblems of the cards, redrawn when the crayon boils
var _grains: Array = []
var _rng := RandomNumberGenerator.new()
var _serif: Font
var _end := 0.0
var _mute := false                         # the show is being skipped: only its last word sounds


## The sheet, the layer that shakes and the sparks. `look`: more parameters of the sheet's shader; `at`, `sec` and `ease_`: when and how it
## is laid down. Returns the sheet.
func _start(p_game, data: Dictionary, back: Shader, look := {}, at := 0.0, sec := 0.42, ease_ := Tween.EASE_OUT) -> ColorRect:
	game = p_game
	d = data
	_still = Settings.reduce_motion()
	_serif = game.hudb_font()
	_back = _mat(back, {"size": Vector2(720, 1280) + Vector2(BLEED, BLEED) * 2.0, "origin": Vector2(BLEED, BLEED), "show": 0.0, "accent": _accent()})
	for k in look:
		_back.set_shader_parameter(k, look[k])
	var sheet := _quad(Rect2(-BLEED, -BLEED, 720 + BLEED * 2.0, 1280 + BLEED * 2.0), _back, self)
	_world = Control.new()
	_world.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_world)
	_dust = DrawBox.new(_draw_dust, Vector2(720, 1280))
	add_child(_dust)
	_go(_put.bind(_back, "show"), 0.0, 1.0, at, sec, Tween.TRANS_SINE, ease_)
	return sheet


## The one accent of the poster: the god's.
func _accent() -> Color:
	return game.HUDB_GODS.get(d.god, game.HUDB_GODS.ra).acc


## Everything lands at once: a tap, or reduced motion.
func finish() -> void:
	_mute = true
	for a in _anims:
		a.tw.kill()
		a.fn.call(a.to)
	_anims.clear()
	_mute = false
	var late := _late.duplicate()
	_late.clear()
	for f in late:
		f.call()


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


func _hit(power: float) -> void:
	if not _still:
		_shake = maxf(_shake, power * Settings.shake_scale())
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
func _paper(c: Vector2, sz: Vector2, deg: float, col: Color, extra := {}, parent: Control = null) -> ColorRect:
	const PAD := 28.0
	var full := sz + Vector2(PAD, PAD) * 2.0
	var p := {"size": full, "pad": PAD, "col": col, "grain_tex": GRAIN, "hatch_tex": HATCH, "seed": _rng.randf() * 9.0}
	p.merge(extra, true)
	var m := _mat(PAPER, p)
	_papers.append(m)
	var q := _quad(Rect2(c - full * 0.5, full), m, parent if parent != null else _world)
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


## The portrait slams on the sheet: it lands at `delay` + 0.20 s.
func _slam_portrait(box: Control, delay: float, sound: String, power: float, from := Vector2.ZERO) -> void:
	if box == null:
		return
	var at := box.position
	_go(func(v: float) -> void:
		box.modulate.a = clampf(v * 5.0, 0.0, 1.0)
		box.scale = Vector2.ONE * lerpf(1.5, 1.0, v)
		box.position = at + from * (1.0 - v), 0.0, 1.0, delay, 0.20, Tween.TRANS_QUART, Tween.EASE_IN)
	_at(delay + 0.20, func() -> void:
		_snd(sound)
		_hit(power)
		_scraps(Rect2(at + box.size * Vector2(0.05, 0.75), box.size * Vector2(0.9, 0.2)), 18, [PAPER_COL, _accent(), Color("c0573a")]))


func _pop(n: Control, delay: float) -> void:
	_go(func(v: float) -> void:
		n.scale = Vector2(v, v)
		n.modulate.a = clampf(v * 3.0, 0.0, 1.0), 0.0, 1.0, delay, 0.28, Tween.TRANS_BACK)


## The title on its swallow-tail ribbon, unrolled from the left.
func _ribbon(c: Vector2, col: Color, font_size: int, delay: float, sound: String) -> void:
	var rb := _paper(c, Vector2(600, 84), -3.0, col, {"notch": 26.0, "ghost_col": Color("e9a06a")})
	var l := _shadow(_label(d.title, font_size, "serif", CREAM, rb.size * 0.5 + Vector2(0, -3), 520, rb, 62))
	_go(_put.bind(rb.material, "open"), 0.0, 1.0, delay, 0.26)
	_go(_fade.bind(l), 0.0, 1.0, delay + 0.10, 0.14)
	_at(delay, func() -> void: _snd(sound))


## The emblem of a card as a cut-out sticker of radius `r`: spells get their glyph in cream on their own ink, relics their icon.
func _medal(card: Dictionary, c: Vector2, r: float, parent: Control) -> Control:
	var full := Vector2.ONE * (r * 2.0 + 72.0)
	var q := _quad(Rect2(c - full * 0.5, full), _mat(MEDAL, {"size": full.x, "radius": r, "col": card.col, "grain_tex": GRAIN, "hatch_tex": HATCH, "seed": _rng.randf() * 7.0}), parent)
	var k := 1.36 if d.kind == "spell" else 1.64
	var emblem := DrawBox.new(func(ci: Control) -> void: card.icon.call(ci, full * 0.5, r * k, _boil), full)
	q.add_child(emblem)
	_emblems.append(emblem)
	return q


## Wrapped text inside `r`: the player's text size, shrunk until it fits.
func _text(text: String, sz: int, font: String, col: Color, r: Rect2, parent: Control, valign := VERTICAL_ALIGNMENT_TOP, align := HORIZONTAL_ALIGNMENT_CENTER, least := 19) -> void:
	const GAP := -2
	text = RegEx.create_from_string("(\\d) (?=s\\b)").sub(text, "$1\u00a0", true)   # "5 s" stays in one line
	var f: Font = _serif if font == "serif" else Ui.font(font)
	var s: int = Ui.fs(sz)
	while s > least and not fits(f, text, s, r.size, GAP):
		s -= 1
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", f)
	l.add_theme_font_size_override("font_size", s)
	l.add_theme_constant_override("line_spacing", GAP)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.vertical_alignment = valign
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.position = r.position
	l.size = r.size
	l.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(l)


## Whether `text` wraps inside `box` without breaking a word.
static func fits(f: Font, text: String, s: int, box: Vector2, gap: int) -> bool:
	for w in text.split(" "):
		if f.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, s).x > box.x:
			return false
	var h := f.get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, box.x, s).y
	return h + gap * (roundf(h / f.get_height(s)) - 1.0) <= box.y


# ---------------- sparks and scraps ----------------

## shape 0: a grain, 1: a spark (streak along its way), 2: a tumbling scrap of paper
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
