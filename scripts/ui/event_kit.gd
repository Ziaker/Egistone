extends RefCounted
## Pieces the daily event shows in more than one place (its screen, the ribbon of a star, the results, the pause), made with the
## approved kit: torn paper (torn_paper.gdshader), struck stars (results_star.gdshader), pencil glyphs (crayon_glyphs.gd).

const DrawBox := preload("res://scripts/draw_box.gd")
const Glyphs := preload("res://scripts/ui/crayon_glyphs.gd")
const PAPER := preload("res://scripts/fx/torn_paper.gdshader")
const STAR := preload("res://scripts/fx/results_star.gdshader")
const NOISE := preload("res://assets/ui/nilo/alive/noise.png")
const GRAIN := preload("res://assets/ui/hud_b/crayon_tile.png")
const HATCH := preload("res://assets/ui/hud_b/hatch_tight.png")
const PAPER_COL := Color("f4dcc0")
const PAD := 28.0
const STAR_K := 3.1                        # the quad of a star against its radius


static func _quad(r: Rect2, m: ShaderMaterial, parent: Control) -> ColorRect:
	var c := ColorRect.new()
	c.position = r.position
	c.size = r.size
	c.pivot_offset = r.size * 0.5
	c.material = m
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(c)
	return c


## A torn paper over `r`.
static func paper(parent: Control, r: Rect2, col := PAPER_COL, seed := 1.0, deg := 0.0, extra := {}) -> ColorRect:
	var m := ShaderMaterial.new()
	m.shader = PAPER
	var p := {"noise_tex": NOISE, "grain_tex": GRAIN, "hatch_tex": HATCH, "size": r.size + Vector2(PAD, PAD) * 2.0, "pad": PAD, "col": col, "seed": seed}
	p.merge(extra, true)
	for k in p:
		m.set_shader_parameter(k, p[k])
	var q := _quad(r.grow(PAD), m, parent)
	q.rotation_degrees = deg
	return q


## A star of the results centred on `c`; `won`: struck gold.
static func star(parent: Control, c: Vector2, radius: float, won: bool, seed := 0.0) -> ColorRect:
	var m := ShaderMaterial.new()
	m.shader = STAR
	var s := maxf(radius * STAR_K, (radius + 36.0) * 2.0)
	for k in [["noise_tex", NOISE], ["hatch_tex", HATCH], ["size", s], ["radius", radius], ["seed", seed], ["won", 1.0 if won else 0.0]]:
		m.set_shader_parameter(k[0], k[1])
	return _quad(Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), m, parent)


## The scrap of coloured paper with the pencil drawing of a modifier.
static func stamp(parent: Control, r: Rect2, mod: int, deg := -3.0) -> Control:
	var q := paper(parent, r, Glyphs.paper_of(mod), float(mod) * 1.3, deg, {"ghost": 0.45, "cast": 0.3})
	var g := DrawBox.new(func(ci: Control) -> void: Glyphs.draw(ci, mod, r.size * 0.5, minf(r.size.x, r.size.y) * 0.80), r.size)
	g.position = Vector2(PAD, PAD)
	q.add_child(g)
	return q


static func label(parent: Control, text: String, px: int, kind: String, col: Color, r: Rect2, align := HORIZONTAL_ALIGNMENT_LEFT, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Ui.font(kind))
	l.add_theme_font_size_override("font_size", Ui.fs(px))
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	else:
		StoneUi.fit(l, r.size.x)
	l.size = r.size            # its width first: a wrapped text entering the tree with none asks for a line per letter
	parent.add_child(l)
	l.position = r.position
	l.size = r.size
	return l


## Height of a text wrapped to `w` in the player's text size.
static func text_h(text: String, px: int, kind: String, w: float) -> float:
	return Ui.font(kind).get_multiline_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, w, Ui.fs(px)).y


static func mod_name(mod: int) -> String:
	return String(TranslationServer.translate("MOD_%d_NAME" % mod))


## `fight`: on a boss day there are no phases.
static func mod_desc(mod: int, fight := false) -> String:
	if fight and mod == 3:
		return String(TranslationServer.translate("MOD_3_DESC_BOSS"))
	return String(TranslationServer.translate("MOD_%d_DESC" % mod))
