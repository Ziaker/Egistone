extends Control
## The scribe's archive (GDD §9), behind the Achievements button of the title: three papyrus index tags hang from the header
## (Achievements, Codex, Statistics), changed with a tap or a sideways swipe. The achievements page is the approved one of
## menu.gd and only receives the tags; the Codex (scripts/ui/codex_data.gd) and the Statistics are built here.
## One instance hangs on each page: it owns the tags, the swipe and the pen that draws the crayon emblems of the HUD.

const Entries = preload("res://scripts/ui/codex_data.gd")
const DrawBox = preload("res://scripts/draw_box.gd")
const PAPER := preload("res://scripts/fx/torn_paper.gdshader")
const SHADOW := preload("res://scripts/fx/codex_shadow.gdshader")
const NOISE := preload("res://assets/ui/nilo/alive/noise.png")
const GRAIN := preload("res://assets/ui/hud_b/crayon_tile.png")
const HATCH := preload("res://assets/ui/hud_b/hatch_tight.png")
const HUDB := "res://assets/ui/hud_b/%s.png"

const TABS := [["achievements", "MENU_ACHIEVEMENTS"], ["codex", "CODEX_TITLE"], ["stats", "STATS_TITLE"]]
const W := 720.0
const HEADER := 130.0
const TAG_ON := Color("f8e3c4")
const TAG_OFF := Color("d8b586")
const SHEET := Color("f6dfbd")
const LORE := Color("74432f")
const CAST := Color(0.27, 0.09, 0.16, 0.34)     # the shadow every paper of the game casts
const SWIPE := 110.0                            # px sideways that turn the page
const SNAKE := 10                               # HUD glyph of the serpent
const APEP_CARD := Color("8a8a86")              # the grey of his card in the HUD
const LIST_TOP := 292.0

var menu                                        # scripts/menu.gd
var current := ""
var pen: Node                                   # a game_3d outside the tree: only its crayon drawing functions are used
var _press := Vector2.INF


# =====================================================================================================
# Tags and swipe
# =====================================================================================================

## Hangs the tags on page `r` of the archive.
static func hang_tabs(p_menu, r: Control, tab: String) -> Control:
	var a = load("res://scripts/ui/archive.gd").new()
	a.menu = p_menu
	a.current = tab
	a.name = "Archive"
	a.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	a.mouse_filter = MOUSE_FILTER_IGNORE
	r.add_child(a)
	a._build_tags(r)
	return a


## The Codex or the Statistics page, whichever tag is up.
static func build(p_menu) -> Control:
	var r: Control = p_menu._root()
	var tab: String = p_menu.archive_tab
	if tab == "codex":
		var t: Vector2i = Entries.totals()
		Save.stat_max("codex_entries", t.x)
		p_menu._stone_header(r, p_menu.tr("CODEX_TITLE"), p_menu.tr("CODEX_FOUND") % [t.x, t.y])
		hang_tabs(p_menu, r, tab)._build_codex()
	else:
		p_menu._stone_header(r, p_menu.tr("STATS_TITLE"))
		hang_tabs(p_menu, r, tab)._build_stats()
	return r


func _build_tags(r: Control) -> void:
	var back := Control.new()          # behind the header: the tags come out from under it
	back.name = "Tags"
	back.mouse_filter = MOUSE_FILTER_IGNORE
	r.add_child(back)
	r.move_child(back, 0)
	for i in TABS.size():
		var id: String = TABS[i][0]
		var on := id == current
		var rect := Rect2(24.0 + 228.0 * i, HEADER - 26.0, 216.0, 84.0 if on else 74.0)
		_paper(back, rect, TAG_ON if on else TAG_OFF, {"seed": 1.7 * i + 0.6, "ghost": 0.7 if on else 0.35})
		var l := StoneUi.engraved(StoneUi.sentence(tr(TABS[i][1])), 27, "head")
		l.position = Vector2(rect.position.x + 8, HEADER + 2)
		l.size = Vector2(rect.size.x - 16, rect.end.y - HEADER - 8)
		l.add_theme_color_override("font_color", Nilo.BROWN if on else Color(Nilo.BROWN, 0.78))
		StoneUi.fit(l, rect.size.x - 28)
		back.add_child(l)
		if on:
			var mark := ColorRect.new()
			mark.color = Color("aa3627")          # the red line under the god chosen in the gallery
			mark.size = Vector2(96, 4)
			mark.position = Vector2(rect.get_center().x - 48, rect.end.y - 10)
			mark.mouse_filter = MOUSE_FILTER_IGNORE
			back.add_child(mark)
		var b := Button.new()              # the finger's area is taller than the paper and reaches into the header
		b.name = "Tab_" + id
		b.flat = true
		b.tooltip_text = tr(TABS[i][1])
		for st in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		b.position = Vector2(rect.position.x - 6, HEADER - 24.0)
		b.size = Vector2(228, 88)
		b.pressed.connect(func():
			Settings.haptic(12, 0.3)
			show_tab(id))
		add_child(b)


func _tab_index() -> int:
	for i in TABS.size():
		if TABS[i][0] == current:
			return i
	return 0


func show_tab(id: String) -> void:
	if id == current or menu.archive_tab != current:
		return
	var from := _tab_index()
	menu.archive_tab = id
	menu._show(menu._build("achievements"))
	var page := (menu.screen as Control).get_node("Archive").get_node_or_null("Page") as Control
	var to := 0
	for i in TABS.size():
		if TABS[i][0] == id:
			to = i
	if page != null and not Settings.reduce_motion():
		Ui.enter(page, 0.0, Vector2(150.0 * signf(to - from), 0), 0.3)


func _input(ev: InputEvent) -> void:
	if menu == null or menu.screen != get_parent() or not is_visible_in_tree():
		return
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_LEFT:
		_press = ev.position if ev.pressed else Vector2.INF
	elif ev is InputEventMouseMotion and _press != Vector2.INF:
		var d: Vector2 = ev.position - _press
		if absf(d.x) > SWIPE and absf(d.x) > absf(d.y) * 2.0:
			_press = Vector2.INF
			var i := _tab_index() + (1 if d.x < 0.0 else -1)
			if i >= 0 and i < TABS.size():
				Settings.haptic(12, 0.3)
				show_tab.call_deferred(TABS[i][0])


func _exit_tree() -> void:
	if pen != null:
		pen.free()
		pen = null


# =====================================================================================================
# Pieces
# =====================================================================================================

func _paper_mat(sz: Vector2, col: Color, extra := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = PAPER
	var p := {"noise_tex": NOISE, "grain_tex": GRAIN, "hatch_tex": HATCH, "size": sz, "pad": 28.0, "col": col, "seed": 2.0}
	p.merge(extra, true)
	for k in p:
		m.set_shader_parameter(k, p[k])
	return m


## A torn paper that covers `rect`.
func _paper(parent: Control, rect: Rect2, col: Color, extra := {}) -> ColorRect:
	var pad := float(extra.get("pad", 28.0))
	var q := ColorRect.new()
	q.position = rect.position - Vector2(pad, pad)
	q.size = rect.size + Vector2(pad, pad) * 2.0
	q.material = _paper_mat(q.size, col, extra)
	q.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(q)
	return q


## A torn paper that grows with what is written on it.
func _sheet(seed_v: float) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := StyleBoxTexture.new()
	sb.texture = load("res://assets/ui/nilo/paper.webp")      # only the quad is used: the shader paints the paper
	sb.set_expand_margin_all(28.0)
	sb.set_content_margin_all(20.0)
	p.add_theme_stylebox_override("panel", sb)
	var m := _paper_mat(Vector2(700, 200), SHEET, {"seed": seed_v, "hatch": 0.35})
	p.material = m
	p.resized.connect(func(): m.set_shader_parameter("size", p.size + Vector2(56, 56)))
	p.mouse_filter = MOUSE_FILTER_IGNORE
	return p


func _text(text: String, sz: int, kind: String, col: Color) -> Label:
	var l: Label = menu._ink(text, sz, kind, col)
	l.size_flags_horizontal = SIZE_EXPAND_FILL
	return l


## The scroll of the page, the full width of the screen down to the gesture bar.
func _scroll(top: float, separation: int) -> VBoxContainer:
	var page := Control.new()
	page.name = "Page"
	page.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	page.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(page)
	var sc := ScrollContainer.new()
	sc.name = "Scroll"
	sc.position = Vector2(0, top)
	sc.size = Vector2(W, menu.H - top + menu.safe_bottom)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(sc)
	var pad := MarginContainer.new()
	pad.add_theme_constant_override("margin_left", 34)
	pad.add_theme_constant_override("margin_right", 34)
	pad.add_theme_constant_override("margin_top", 8)
	pad.add_theme_constant_override("margin_bottom", 60 + int(menu.safe_bottom))
	pad.mouse_filter = MOUSE_FILTER_IGNORE
	sc.add_child(pad)
	var vb := VBoxContainer.new()
	vb.custom_minimum_size.x = W - 68
	vb.add_theme_constant_override("separation", separation)
	vb.mouse_filter = MOUSE_FILTER_IGNORE
	pad.add_child(vb)
	return vb


# =====================================================================================================
# Codex
# =====================================================================================================

func _build_codex() -> void:
	if not menu.codex_group in Entries.GROUPS:
		menu.codex_group = Entries.GROUPS[0]
	var vb := _scroll(LIST_TOP, 0)
	var page := get_node("Page") as Control
	for i in Entries.GROUPS.size():
		var g: String = Entries.GROUPS[i]
		var kind := "lapis" if menu.codex_group == g else "sand"
		var b := StoneUi.button(tr("CODEX_GROUP_" + g.to_upper()), kind, 22)
		for st in ["normal", "hover", "disabled"]:
			b.add_theme_stylebox_override(st, StoneUi.style(kind, 8))
		for st in ["pressed", "hover_pressed"]:
			b.add_theme_stylebox_override(st, StoneUi.style_pressed(kind, 8))
		b.name = "Group_" + g
		b.position = Vector2(24 + i * 136, 212)
		b.size = Vector2(128, 58)
		menu._fit_button(b, "head", 112.0)
		b.pressed.connect(func():
			menu.codex_group = g
			menu._show(menu._build("achievements"), false))
		page.add_child(b)
	var list: Array = Entries.entries(menu.codex_group)
	for i in list.size():
		var row := _entry_row(list[i])
		vb.add_child(row)
		if i < 6:
			Ui.enter(row, 0.05 * i, Vector2(0, 46), 0.3)


func _entry_row(e: Dictionary) -> Control:
	var row := PanelContainer.new()
	row.name = "Entry_" + String(e.id)
	row.add_theme_stylebox_override("panel", Nilo.entry_style())
	row.mouse_filter = MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 24)
	hb.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(hb)
	var art := _art(e.art, e.met)
	art.size_flags_vertical = SIZE_SHRINK_CENTER
	hb.add_child(art)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.size_flags_vertical = SIZE_SHRINK_CENTER
	col.add_theme_constant_override("separation", 6)
	col.mouse_filter = MOUSE_FILTER_IGNORE
	hb.add_child(col)
	if not e.met:
		col.add_child(_text("???", 34, "head", Color(Nilo.BROWN, 0.7)))
		col.add_child(_text(e.hint, 21, "body", Color(Nilo.BROWN, 0.82)))
		return row
	col.add_child(_text(e.name, 34, "head", Nilo.BROWN))
	col.add_child(_text(String(e.tag).to_upper(), 20, "num", Nilo.RULE))
	col.add_child(_text(e.what, 21, "body", Nilo.BROWN))
	col.add_child(_text(e.lore, 24, "head", LORE))
	return row


## The picture of an entry, or its shadow.
func _art(a: Dictionary, met: bool) -> Control:
	var id := String(a.id)
	match a.kind:
		"god":
			var t := _picture(Nilo.full(id), Vector2(204, 311))
			if met:
				var mul := CanvasItemMaterial.new()
				mul.blend_mode = CanvasItemMaterial.BLEND_MODE_MUL
				t.material = mul
			else:
				t.material = _shadow(true)
			return t
		"stone":
			var tex: Texture2D = load(Entries.STONE % id)
			var box := _box(Vector2(158, 158))
			var cast := _picture(tex, box.size)
			cast.material = _shadow(false)
			(cast.material as ShaderMaterial).set_shader_parameter("relief", 0.0)
			(cast.material as ShaderMaterial).set_shader_parameter("ink", Color(CAST, 1.0))
			cast.modulate.a = CAST.a
			cast.position = Vector2(6, 8)
			box.add_child(cast)
			var t := _picture(tex, box.size)
			if not met:
				t.material = _shadow(false)
			box.add_child(t)
			return box
		"relic":
			var box := DrawBox.new(func(ci: Control):
				ci.draw_circle(Vector2(82, 85), 62.0, CAST)
				ci.draw_circle(Vector2(76, 76), 62.0, Color(0.14, 0.07, 0.03, 0.92))
				if met:
					Art.draw_relic_icon(ci, Vector2(76, 76), 40.0, id), Vector2(158, 152))
			if not met:
				var q := StoneUi.outlined("?", 64, "head", Color("ffd678"))      # the closed tablets of the Altar
				q.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				q.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
				q.position = Vector2(26, 22)
				q.size = Vector2(100, 104)
				box.add_child(q)
			return box
		"spell":
			var sym := int(Data.spell_def(id).symbol)
			var i := Data.spell_order("ra").find(id)
			if i < 0:
				i = Data.spell_order("anubis").find(id)
			return _card("card", "_%d" % maxi(i, 0), _pen()._sym_color(sym), met, func(ci: Control, c: Vector2):
				_pen()._draw_spell_emblem(ci, c, id, 96.0, Color("fbe9d2"), 0))
		"apep":
			return _card("apep", "", APEP_CARD, met, func(ci: Control, c: Vector2):
				_pen()._draw_hudb_glyph(ci, c, SNAKE, 104.0, Color("fbe9d2"), 0))
		"boss":
			var box := _box(Vector2(158, 211))
			for part in ["_shadow", "", "_halo_0"]:
				var path := "res://assets/ui/hud_b/reactions/%s_magia%s.png" % [id, part]
				if not ResourceLoader.exists(path) or (not met and part != ""):
					continue
				var t := _picture(load(path), box.size)
				if part == "_shadow":
					t.position = Vector2(4, 5)
				if not met:
					t.material = _shadow(false)
				box.add_child(t)
			return box
	return _box(Vector2(158, 158))


func _box(sz: Vector2) -> Control:
	var c := Control.new()
	c.custom_minimum_size = sz
	c.size = sz
	c.mouse_filter = MOUSE_FILTER_IGNORE
	return c


func _picture(tex: Texture2D, sz: Vector2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = tex
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	t.custom_minimum_size = sz
	t.size = sz
	t.mouse_filter = MOUSE_FILTER_IGNORE
	return t


func _shadow(on_white: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADOW
	m.set_shader_parameter("white_key", 1.0 if on_white else 0.0)
	return m


## A crayon card of the HUD (spells on the left pillar, threats at the top), at the size of the page.
func _card(prefix: String, suffix: String, col: Color, met: bool, draw_sign: Callable) -> Control:
	var full := Vector2(158, 158)
	# the canvas keeps only the id of a texture: the card has to hold its papers, or they are gone when it is painted
	var tex := {}
	for layer in ["_shadow", "_paper", "_hatch", "_halo"]:
		var path: String = HUDB % (prefix + layer + suffix + ("_0" if layer == "_halo" else ""))
		if ResourceLoader.exists(path):
			tex[layer] = load(path)
	var box := DrawBox.new(func(ci: Control):
		var dst := Rect2(Vector2.ZERO, full)
		ci.draw_texture_rect(tex._shadow, Rect2(Vector2(4, 6), full), false)
		ci.draw_texture_rect(tex._paper, dst, false, col)
		if tex.has("_hatch"):
			ci.draw_texture_rect(tex._hatch, dst, false, Color(1, 1, 1, 0.55))
		ci.draw_texture_rect(tex._halo, dst, false)
		draw_sign.call(ci, full * 0.5), full)
	box.set_meta("papers", tex)
	if not met:
		box.modulate = Color(0.30, 0.19, 0.19)
	return box


func _pen() -> Node:
	if pen == null:
		pen = load("res://scripts/game_3d.gd").new("ra")
	return pen


# =====================================================================================================
# Statistics
# =====================================================================================================

func _best(prefix: String) -> int:
	var m := 0
	for g in Data.GOD_IDS:
		m = maxi(m, Save.stat(prefix + g))
	return m


func _play_time(s: int) -> String:
	return tr("STATS_HM") % [s / 3600, (s / 60) % 60] if s >= 3600 else tr("STATS_MIN") % (s / 60)


func _roman(n: int) -> String:
	return Data.roman(n) if n > 0 else "0"


## Rows of the account: [name key, value already written].
func account() -> Array:
	var g := func(n: int) -> String: return StoneUi.group(n)
	var casts := 0
	for sp in Data.RA_SPELLS + Data.ANUBIS_SPELLS + Data.SET_SPELLS + Data.HORUS_SPELLS + Data.SOBEK_SPELLS:
		casts += Save.stat("spell_cast_" + String(sp.id))
	var stages := Journey.stages()
	var cleared := stages.filter(func(st): return int(Save.journey.get(st.id, 0)) > 0).size()
	return [
		["STATS_TOTAL", g.call(maxi(Save.total_score, Save.stat("score_total")))],
		["STATS_MATCHES", g.call(Save.stat("matches"))],
		["STATS_CHAIN", g.call(maxi(_best("chain_best_"), Save.best_chain if Save.best_chain > 1 else 0))],
		["STATS_COMBO", g.call(_best("combo_best_"))],
		["STATS_SEQ", g.call(Save.stat("seq_best"))],
		["STATS_SPELLS", g.call(casts)],
		["STATS_PERFECT", g.call(Save.stat("drawings_perfect"))],
		["STATS_ROCKS", g.call(Save.stat("rocks_broken") + Save.stat("scales_cracked"))],
		["STATS_BOSSES", g.call(Save.stat("boss_wins"))],
		["STATS_STAGES", "%d / %d" % [cleared, stages.size()]],
		["STATS_DAILY", g.call(Save.stat("daily_played"))],
		["STATS_DAILY_BEST", g.call(Save.best_daily)],
		["STATS_GOLD", g.call(Save.stat("gold_total"))],
		["STATS_SPENT", g.call(Save.stat("gold_spent"))],
	]


## A run of the history, as the page writes it: {god, title, detail, score}.
func run_line(h: Dictionary) -> Dictionary:
	var mode := String(h.get("mode", "daily" if bool(h.get("daily", false)) else "endless"))
	var title := tr("STATS_MODE_" + mode.to_upper())
	if mode == "journey":
		var stars := clampi(int(h.get("stars", 0)), 0, 3)
		title += " · " + "★".repeat(stars) + "☆".repeat(3 - stars)
	elif bool(h.get("fight", false)):
		title += " · " + StoneUi.sentence(tr("EVENT_KICKER_BOSS"))   # no phase in it: its level is only the one of the board
	else:
		title += " · " + tr("STATS_ROW_PHASE") % _roman(int(h.get("level", 1)))
	var bits := []
	var at := int(h.get("t", 0))
	if at > 0:
		var bias := int(Time.get_time_zone_from_system().get("bias", 0)) * 60
		var d := Time.get_datetime_dict_from_unix_time(at + bias)
		bits.append("%02d/%02d" % ([d.day, d.month] if TranslationServer.get_locale().begins_with("pt") else [d.month, d.day]))
	if int(h.get("dur", 0)) > 0:
		bits.append(_play_time(int(h.dur)) if int(h.dur) >= 60 else "%d s" % int(h.dur))
	if int(h.get("chain", 0)) > 1:
		bits.append("chain ×%d" % int(h.chain))
	return {"god": String(h.get("god", "ra")), "title": title, "detail": " · ".join(bits), "score": StoneUi.group(int(h.get("score", 0)))}


func _build_stats() -> void:
	var vb := _scroll(206.0, 34)
	var blank: bool = Save.runs == 0 and Save.stat("runs") == 0 and Save.history.is_empty()
	# the big numbers, on a sheet of their own
	var top := _sheet(4.0)
	vb.add_child(top)
	var tcol := VBoxContainer.new()
	tcol.add_theme_constant_override("separation", 14)
	tcol.mouse_filter = MOUSE_FILTER_IGNORE
	top.add_child(tcol)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 14)
	grid.mouse_filter = MOUSE_FILTER_IGNORE
	tcol.add_child(grid)
	var phase := maxi(Save.best_level, maxi(_best("phase_best_"), _best("phase_best_daily_")))
	for it in [["STATS_BEST", "", maxi(Save.best, _best("score_best_endless_"))], ["STATS_RUNS", "", maxi(Save.runs, Save.stat("runs"))],
			["STATS_PHASE", _roman(phase), 0], ["STATS_TIME", _play_time(Save.stat("time_played")), 0]]:
		var cell := VBoxContainer.new()
		cell.size_flags_horizontal = SIZE_EXPAND_FILL
		cell.custom_minimum_size.x = 296
		cell.add_theme_constant_override("separation", -4)
		cell.mouse_filter = MOUSE_FILTER_IGNORE
		var n := StoneUi.engraved(it[1] if it[1] != "" else StoneUi.group(it[2]), 62, "num")
		n.name = String(it[0])
		StoneUi.fit(n, 290)
		cell.add_child(n)
		var l := StoneUi.engraved(tr(it[0]), 23, "head")
		l.add_theme_color_override("font_color", LORE)
		StoneUi.fit(l, 290)
		cell.add_child(l)
		grid.add_child(cell)
		if it[2] > 0 and not Settings.reduce_motion():
			StoneUi.roll(n, it[2], 0.15, 0.7)
	if blank:
		var note := _text(tr("STATS_EMPTY"), 25, "head", Nilo.RULE)
		note.name = "Blank"
		note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tcol.add_child(note)
	# the account: name, a dotted line, the value
	var acc := _section(vb, "STATS_ACCOUNT", 12)
	for row in account():
		var hb := HBoxContainer.new()
		hb.name = String(row[0])
		hb.add_theme_constant_override("separation", 10)
		hb.mouse_filter = MOUSE_FILTER_IGNORE
		var l := StoneUi.engraved(tr(row[0]), 23, "body")
		StoneUi.fit(l, 440)
		hb.add_child(l)
		var dots := DrawBox.new(func(ci: Control):
			var y := ci.size.y * 0.5 + 8.0
			for k in int(ci.size.x / 11.0):
				ci.draw_circle(Vector2(6.0 + 11.0 * k, y), 1.6, Color(Nilo.LINE, 0.8)), Vector2(20, 30))
		dots.size_flags_horizontal = SIZE_EXPAND_FILL
		dots.size_flags_vertical = SIZE_FILL
		dots.resized.connect(dots.queue_redraw)
		hb.add_child(dots)
		hb.add_child(StoneUi.engraved(row[1], 30, "num"))
		acc.add_child(hb)
	_symbol_bars(_section(vb, "STATS_BY_SYMBOL", 10))
	var last := _section(vb, "STATS_LAST", 0)
	var hist: Array = Save.history.slice(-10)
	hist.reverse()
	for h in hist:
		if h is Dictionary:
			last.add_child(_run_row(run_line(h)))
	if hist.is_empty():
		var none := _text(tr("STATS_EMPTY"), 23, "head", LORE)
		none.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		last.add_child(none)


func _section(vb: VBoxContainer, key: String, separation: int) -> VBoxContainer:
	var s := VBoxContainer.new()
	s.add_theme_constant_override("separation", separation)
	s.mouse_filter = MOUSE_FILTER_IGNORE
	s.add_child(Nilo.rule(tr(key), W - 68))
	vb.add_child(s)
	return s


## Stones broken per symbol: the stone itself, a stroke of crayon in its colour, the number. Always in the order of the game.
func _symbol_bars(s: VBoxContainer) -> void:
	var counts: Array = Data.SYMBOLS.map(func(n): return Save.stat("cleared_" + n))
	var most: int = maxi(1, counts.max())
	for i in Data.SYMBOLS.size():
		var hb := HBoxContainer.new()
		hb.name = "Bar_" + String(Data.SYMBOLS[i])
		hb.add_theme_constant_override("separation", 14)
		hb.mouse_filter = MOUSE_FILTER_IGNORE
		hb.add_child(_picture(load(Entries.STONE % Data.SYMBOLS[i]), Vector2(56, 56)))
		var field := _box(Vector2(430, 56))
		hb.add_child(field)
		if counts[i] > 0:
			var w := maxf(10.0, 420.0 * float(counts[i]) / float(most))
			var bar := _paper(field, Rect2(4, 14, w, 28), _pen()._sym_color(i), {"seed": 0.9 * i, "pad": 12.0, "hatch": 0.0, "cast": 0.3, "ghost": 0.0})
			if not Settings.reduce_motion():
				var m := bar.material as ShaderMaterial
				m.set_shader_parameter("open", 0.0)
				bar.create_tween().tween_method(func(v: float): m.set_shader_parameter("open", v), 0.0, 1.0, 0.5) \
					.set_delay(0.1 + 0.05 * i).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		else:
			var base := ColorRect.new()
			base.color = Color(Nilo.LINE, 0.6)
			base.position = Vector2(4, 27)
			base.size = Vector2(18, 2)
			base.mouse_filter = MOUSE_FILTER_IGNORE
			field.add_child(base)
		var n := StoneUi.engraved(StoneUi.group(counts[i]), 30, "num")
		n.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		n.size_flags_horizontal = SIZE_EXPAND_FILL
		hb.add_child(n)
		s.add_child(hb)


func _run_row(d: Dictionary) -> Control:
	var row := PanelContainer.new()
	row.name = "Run"
	var sb := Nilo.entry_style()
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	row.add_theme_stylebox_override("panel", sb)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 18)
	hb.mouse_filter = MOUSE_FILTER_IGNORE
	row.add_child(hb)
	var face := Nilo.portrait(d.god if Nilo.has_art(d.god) else "ra", 62.0)
	face.size_flags_vertical = SIZE_SHRINK_CENTER
	hb.add_child(face)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.size_flags_vertical = SIZE_SHRINK_CENTER
	col.add_theme_constant_override("separation", 0)
	col.mouse_filter = MOUSE_FILTER_IGNORE
	hb.add_child(col)
	col.add_child(_text(d.title, 25, "head", Nilo.BROWN))
	if d.detail != "":
		col.add_child(_text(d.detail, 21, "num", Nilo.RULE))
	var pts := StoneUi.engraved(d.score, 34, "num")
	pts.size_flags_vertical = SIZE_SHRINK_CENTER
	hb.add_child(pts)
	return row
