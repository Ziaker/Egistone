extends Node
## Four other clocks for the sequence (prototype, creator 2026-12-22: "outras opções mais diferentes"). Each one lives in a
## different place of the screen, and all read the run: game.seq_level, game._seq_fraction().
##   1 "Reflexo"  the xN is written in light on the river, behind the stones; the light goes back to the far bank
##   2 "Pavio"    two linen wicks hang on the walls of the well; the flames burn down to the sand
##   3 "Tinta"    the colour of the portrait drains and leaves the ink drawing
##   4 "Ouro"     a rim of molten gold around the pile; it burns from both walls to the middle

const DIR := "res://prototypes/linha-tempo/"
const REFILL := 0.24        # s: a match brings the clock back to full
const TOP := 210.0          # the well in the space of `hud`
const BOTTOM := 1170.0
const RIVER := Rect2(120, 374, 480, 300)    # on the screen: under the banners of the game

var game
var frac := 0.0             # what is drawn
var vis := 0.0              # 0..1: the sequence is on
var pop := 0.0              # 1 on every match, goes to 0
var level := 0              # last level drawn (kept while it fades out)
var t := 0.0
var mats: Array = []
var stamp: Control
var word: Label
var river: ColorRect
var gold: Control


func setup(g, option: int) -> void:
	game = g
	g.add_child(self)
	process_priority = 10
	g.seq_widget.modulate.a = 0.0       # today's line and stamp
	match option:
		1: _build_river()
		2: _build_wicks()
		3: g.hudb_portrait.get_child(0).material = _mat("ink.gdshader")
		4: _build_gold()
	if option != 1:
		_build_stamp()


func _mat(file: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load(DIR + file)
	mats.append(m)
	return m


func _process(delta: float) -> void:
	delta /= maxf(0.05, Engine.time_scale)
	t += delta
	var on: bool = game.seq_level > 0
	var real: float = game._seq_fraction() if on else 0.0
	if on and game.seq_level != level:
		pop = 1.0
	if on:
		level = game.seq_level
	elif vis <= 0.0:
		level = 0
	frac = minf(real, frac + delta / REFILL) if real > frac else real
	vis = move_toward(vis, 1.0 if on else 0.0, delta / (0.12 if on else 0.45))
	pop = maxf(0.0, pop - delta * 2.6)
	for m in mats:
		m.set_shader_parameter("frac", frac)
		m.set_shader_parameter("vis", vis)
		m.set_shader_parameter("pop", pop)
		m.set_shader_parameter("t", t)
		m.set_shader_parameter("power", clampf((level - 1) / 5.0, 0.0, 1.0))
	if stamp != null:
		stamp.visible = level > 0
		stamp.queue_redraw()
	if word != null and word.text != "×%d" % _mult():
		_fit_word("×%d" % _mult())
	if river != null:
		_place_river(delta)
	if gold != null:
		gold.queue_redraw()


func _mult() -> int:
	return 1 << mini(maxi(level, 1) - 1, 29)


# ---- the stamp with xN, as in the game ----

func _build_stamp() -> void:
	stamp = Control.new()
	stamp.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stamp.draw.connect(_draw_stamp)
	game.hud_top.add_child(stamp)


func _draw_stamp() -> void:
	var sc := (1.0 + 0.14 * pop) * vis
	if sc < 0.02:
		return
	stamp.draw_set_transform(game.HUDB_PORTRAIT_POS + Vector2(149, 175), deg_to_rad(-8.0), Vector2(sc, sc))
	game._hudb_paper(stamp, "stamp", Rect2(-29, -29, 58, 58), game._hudb_god_cols().acc, false, true)
	var f: Font = game.hudb_font()
	var txt := "×%d" % _mult()
	var fs := 24
	while fs > 12 and f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > 50.0:
		fs -= 1
	var w := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	stamp.draw_string(f, Vector2(-w * 0.5, fs * 0.36), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, game.HUDB_CREAM)


# ---- 1: the river ----

func _build_river() -> void:
	var vp := SubViewport.new()
	vp.size = Vector2i(RIVER.size)
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	word = Label.new()
	word.add_theme_font_override("font", game.hudb_font())
	word.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	vp.add_child(word)
	_fit_word("×1")
	var r := ColorRect.new()
	r.position = RIVER.position
	r.size = RIVER.size
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	r.material = _mat("river.gdshader")
	r.material.set_shader_parameter("word", vp.get_texture())
	r.material.set_shader_parameter("size", RIVER.size)
	river = r
	game.nile_bg.get_parent().add_child(r)       # over the dusk of the painting, behind the stones


## A high pile pushes the word up and makes it smaller, so it is never behind the stones.
func _place_river(delta: float) -> void:
	var top := 2000.0
	for q in _stones():
		top = minf(top, q.y - 40.0)
	var sc := clampf((top - 236.0) / 250.0, 0.34, 1.0)
	var bank: float = RIVER.position.y + (game.get_viewport().get_visible_rect().size.y - 1280.0) * 0.13   # tall screens
	var y := minf(bank, top - 256.0 * sc)
	var k := 1.0 if vis <= 0.0 else minf(1.0, delta * 8.0)
	river.scale = river.scale.lerp(Vector2(sc, sc), k)
	river.position = river.position.lerp(Vector2(360.0 - RIVER.size.x * 0.5 * sc, y), k)


## Centre of every stone on the screen.
func _stones() -> Array:
	var at: Array = []
	for r in 12:
		for c in 6:
			var b = game.board.grid[r][c]
			var P = game.pieces.get(b.uid) if b != null else null
			if P != null and P.mi.visible:
				var p: Vector3 = P.mi.global_position
				at.append(game.board.position + Vector2(p.x, -p.y) * 80.0)
	return at


func _fit_word(txt: String) -> void:
	word.text = txt
	var f: Font = word.get_theme_font("font")
	var fs := 250
	while fs > 40 and f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > RIVER.size.x - 70.0:
		fs -= 4
	word.add_theme_font_size_override("font_size", fs)
	word.reset_size()
	word.position = (RIVER.size - word.size) * 0.5


# ---- 2: the wicks ----

func _build_wicks() -> void:
	for side in [-1.0, 1.0]:
		var r := ColorRect.new()
		r.size = Vector2(56, BOTTOM - TOP + 70.0)
		r.position = Vector2(360.0 + 251.0 * side - 28.0, TOP - 60.0)
		r.mouse_filter = Control.MOUSE_FILTER_IGNORE
		r.material = _mat("wick.gdshader")
		r.material.set_shader_parameter("size", r.size)
		r.material.set_shader_parameter("side", side)
		game.hud.add_child(r)
		game.hud.move_child(r, 0)


# ---- 4: the gold rim ----

func _build_gold() -> void:
	var l := CanvasLayer.new()
	l.layer = -4            # over the painting, behind the stones
	add_child(l)
	gold = Control.new()
	gold.mouse_filter = Control.MOUSE_FILTER_IGNORE
	gold.material = _mat("gold.gdshader")
	gold.draw.connect(_draw_gold)
	l.add_child(gold)


func _draw_gold() -> void:
	if vis <= 0.0:
		return
	var at := _stones()
	var w := 98.0 + 8.0 * pop
	for pass_i in 2:
		var s := Vector2.ONE * (w + 6.0 if pass_i == 0 else w)
		for q in at:
			gold.draw_rect(Rect2(q - s * 0.5, s), Color(pass_i, 0, 0))
