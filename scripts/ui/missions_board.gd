extends Control
## Board of the missions: a painted wall of malachite, three slips of papyrus for the day and one long sheet, unrolled on its
## rod, for the week. In night mode (night.gd, the half moon) the wall is the starred ceiling of a tomb and the papyrus is dark. Art: tools/art/missions_board.py. Rules and gold: scripts/modes/missions.gd.
## While one of the ten first steps is still to be collected there are two pages, changed by the plaques under the lotus chain.

const Missions := preload("res://scripts/modes/missions.gd")
const WATER := preload("res://scripts/ui/missions_water.gdshader")
const SWAY := preload("res://scripts/ui/missions_sway.gdshader")
const Claim := preload("res://scripts/ui/missions_claim.gd")
const Night := preload("res://scripts/ui/night.gd")
const SoundMix := preload("res://scripts/sound_mix.gd")
const DIR := "res://assets/ui/missions/"
const W := 720.0
## ink: letters on papyrus; paint: signs, plaques; soft: thin lines; pale: letters on paint; gold: rewards; head: the lintel
const THEMES := {
	"day": {"ink": Color("0d3328"), "paint": Color("17543f"), "soft": Color("4f9474"), "pale": Color("e3e9cf"), "gold": Color("7a3f0c"),
		"head": Color("e3e9cf"), "purse": Color("f3cf7c"), "plaque": Color("c3cfae"), "edge": Color("0a2a21"), "paid": 0.55,
		"water": Color("1f7a5a"), "crest": Color("a9d6b6"), "bed": Color("a9b896")},
	"night": {"ink": Color("c4dfca"), "paint": Color("1f5c48"), "soft": Color("37705a"), "pale": Color("d6ead7"), "gold": Color("eabf63"),
		"head": Color("c4dfca"), "purse": Color("eabf63"), "plaque": Color("10291f"), "edge": Color("4d8a70"), "paid": 0.45,
		"water": Color("2f8a6a"), "crest": Color("8fcfae"), "bed": Color("0a1b15")}}
const X := 40.0                            # the papyri, 640 wide
const SW := 640.0
const PAD := 14.0                          # air of the pictures round their papyrus (tools/art/missions_board.py)
const TOP := 202.0                         # under the lotus chain
const HEAD := 46.0
const TEXT_X := 84.0
const RIGHT := 172.0                       # reward column
const SHADE := 0.8                          # a mission already collected is 20% darker (creator, 2026-12-24)
const ICONS := {"matches": "tiles", "blocks": "crack", "score": "star", "phase": "stairs", "phases": "stairs", "chain": "chain", "seq": "flame",
	"spells": "wand", "perfect": "brush", "coins": "coin", "relics": "cup", "stages": "mountains", "dailies_done": "calendar",
	"mummies": "wide_eye", "daily_stars": "calendar", "boss": "trophy"}
const TABS := 58.0                         # the two plaques, only while the first steps last

static var page := ""                      # "first" or "period": the page seen last, "" at the start

var night := false                        # which of the two is drawn

var T: Dictionary                          # the colours in use
var menu
var clock := 0.0
var clocks := []                           # materials that move
var renew := {}                            # kind -> Label
var badges := []                           # [kinds, Control, Label] of each plaque that has rewards waiting
var paid_lbl: Label                        # "3 / 10" of the first steps
var ids := []
var rows := {}                             # "daily0" -> row
var coin_lbl: Label
var coin_box: Control
var shown_gold := 0
var flying := 0                            # coins still in the air
var fx: Control
var flies_node: Control
var _calm := false
var _still := false


func setup(p_menu) -> void:
	menu = p_menu
	night = Night.on()
	T = THEMES["night" if night else "day"]
	_calm = Settings.reduce_motion()
	_still = StoneUi.still
	ids = [Missions.day_id(), Missions.week_id()]
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(W, menu.H)
	_wall()
	_header()
	var h: float = menu.H
	var spare := clampf(h - 1280.0, 0.0, 330.0)
	var slip := 86.0 + spare * 0.05
	var gap := 9.0 + spare * 0.03
	var y := TOP + spare * 0.05
	var first := Missions.first_open()
	if first:
		_choose_page()
		_tabs(y)
		y += TABS + 10.0 + spare * 0.02
	if first and page == "first":
		_heading(Missions.FIRST, y)
		y += HEAD + 8.0
		_sheet(Missions.list(Missions.FIRST), Rect2(X - 4.0, y, SW + 8.0, minf(h - 34.0 - spare * 0.36, y + 1010.0) - y))
	else:
		_period(y, h, spare, slip, gap)
	fx = Control.new()
	fx.mouse_filter = MOUSE_FILTER_IGNORE
	fx.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(fx)
	var t := Timer.new()
	t.wait_time = 5.0
	t.autostart = true
	t.timeout.connect(_tick)
	add_child(t)


## Opens where a reward waits; otherwise on the page seen last, the first steps for who has not chosen yet.
func _choose_page() -> void:
	if page != "":
		return
	var waits := func(kind: String) -> bool: return Missions.list(kind).any(func(m): return m.done and not m.claimed)
	page = "first"
	if not waits.call(Missions.FIRST) and (waits.call(Missions.DAILY) or waits.call(Missions.WEEKLY)):
		page = "period"


## The missions of the day and of the week.
func _period(y: float, h: float, spare: float, slip: float, gap: float) -> void:
	_heading(Missions.DAILY, y)
	y += HEAD + 8.0
	var day := Missions.list(Missions.DAILY)
	for i in day.size():
		_slip(day[i], Rect2(X, y, SW, slip), i)
		y += slip + gap
	y += 6.0 + spare * 0.10
	_heading(Missions.WEEKLY, y)
	y += HEAD + 8.0
	_sheet(Missions.list(Missions.WEEKLY), Rect2(X - 4.0, y, SW + 8.0, minf(h - 34.0 - spare * 0.36, y + 760.0) - y))


## Two plaques of the same stone as the headings: the page in use is painted, the other is bare and carries its count of rewards.
func _tabs(y: float) -> void:
	var w := (SW + 16.0 - 12.0) * 0.5
	var i := 0
	for k in [["first", "MISSIONS_FIRST", [Missions.FIRST]], ["period", "MISSIONS_PERIOD", [Missions.DAILY, Missions.WEEKLY]]]:
		var on: bool = page == k[0]
		var b := Button.new()
		b.name = "Tab_" + String(k[0])
		b.flat = true
		b.focus_mode = FOCUS_NONE
		for st in ["normal", "hover", "pressed", "disabled", "focus"]:
			b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
		b.position = Vector2(X - 8.0 + (w + 12.0) * i, y)
		b.size = Vector2(w, TABS)
		b.pivot_offset = b.size * 0.5
		b.draw.connect(func():
			b.draw_rect(Rect2(3, 5, w, TABS), Color(0, 0.05, 0.03, 0.35))
			b.draw_rect(Rect2(0, 0, w, TABS), T.paint if on else T.plaque)
			b.draw_rect(Rect2(0, 0, w, TABS), T.edge, false, 2.0)
			b.draw_rect(Rect2(5, 5, w - 10.0, TABS - 10.0), Color(T.pale, 0.75) if on else T.soft, false, 1.5))
		Nilo.touch_area(self, b, Vector2(w + 10.0, 88.0))
		add_child(b)
		var due := _due(k[2])
		var room := 46.0 if due > 0 else 0.0
		_text(b, tr(k[1]), 30, "head", T.pale if on else T.ink, Rect2(14, 0, w - 28.0 - room, TABS), HORIZONTAL_ALIGNMENT_CENTER)
		if due > 0:
			var dot := Control.new()
			dot.mouse_filter = MOUSE_FILTER_IGNORE
			dot.position = Vector2(w - 34.0, TABS * 0.5)
			dot.draw.connect(func():
				dot.draw_circle(Vector2.ZERO, 18.0, T.edge, true, -1.0, true)
				dot.draw_circle(Vector2.ZERO, 16.0, T.purse, true, -1.0, true))
			b.add_child(dot)
			var n := _text(dot, str(due), 21, "num", Color("0d3328"), Rect2(-18, -18, 36, 36), HORIZONTAL_ALIGNMENT_CENTER)
			badges.append([k[2], dot, n])
		if not on:
			b.pressed.connect(_turn.bind(String(k[0])))
		StoneUi.drop(b, 0.04 + 0.05 * i)
		i += 1


## Rewards that wait in these kinds.
func _due(kinds: Array) -> int:
	var due := 0
	for kind in kinds:
		due += Missions.list(kind).filter(func(m): return m.done and not m.claimed).size()
	return due


func _paid_text() -> String:
	var ms := Missions.list(Missions.FIRST)
	return "%d / %d" % [ms.filter(func(m): return m.claimed).size(), ms.size()]


## A reward was collected: the counts of the plaques follow it.
func _recount() -> void:
	for b in badges:
		var due := _due(b[0])
		b[1].visible = due > 0
		b[2].text = str(due)
	if paid_lbl != null:
		paid_lbl.text = _paid_text()


func _turn(to: String) -> void:
	if page == to:
		return
	page = to
	Settings.haptic(12, 0.3)
	menu._show(menu._build("missions"))


func _process(delta: float) -> void:
	clock += delta * (0.0 if _calm else 1.0)
	for m in clocks:
		m.set_shader_parameter("clock", clock)
	if flies_node != null and not _calm:
		flies_node.queue_redraw()


## Midnight passes with the board open: the new missions take their place, and what was not collected is paid.
func _tick() -> void:
	if ids != [Missions.day_id(), Missions.week_id()]:
		menu._show(menu._build("missions"))
		return
	for k in renew:
		renew[k].text = _renew_text(k)


static func span(s: int) -> String:
	if s >= 86400:
		return "%d d %d h" % [s / 86400, s % 86400 / 3600]
	return "%d h %d min" % [s / 3600, s % 3600 / 60] if s >= 3600 else "%d min" % maxi(1, ceili(s / 60.0))


func _renew_text(kind: String) -> String:
	return tr("MISSIONS_RENEW") % span(Missions.closes_in(kind))


# ---------------- the wall ----------------

static var _warm := {}                     # art on its way from the disk


## Called when the cloth starts to cross: the art loads behind it, so the board is there when the cloth leaves.
static func warm() -> void:
	for name in ["wall", "foot", "slip_0", "slip_1", "slip_2", "sheet", "roll", "seal"]:
		var path := DIR + ("night/" if Night.on() else "day/") + String(name) + ".webp"
		if not _warm.has(path) and not ResourceLoader.has_cached(path) and ResourceLoader.load_threaded_request(path) == OK:
			_warm[path] = true


func _pic(name: String, r: Rect2, parent: Control = self) -> TextureRect:
	var t := TextureRect.new()
	var path := DIR + ("night/" if night else "day/") + name + ".webp"
	t.texture = ResourceLoader.load_threaded_get(path) if _warm.has(path) else load(path)
	_warm.erase(path)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.position = r.position
	t.size = r.size
	t.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


func _wall() -> void:
	var over := ColorRect.new()            # beside the camera, over the cornice
	over.color = Color("0a2a21") if not night else Color("030d0a")
	over.position = Vector2(0, -menu.safe_top)
	over.size = Vector2(W, menu.safe_top + 1.0)
	over.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(over)
	var bottom: float = menu.H + menu.safe_bottom
	_pic("wall", Rect2(0, 0, W, maxf(1600.0, bottom)))
	var spare := clampf(menu.H - 1280.0, 0.0, 330.0)
	var foot := _pic("foot", Rect2(0, bottom - 260.0 + 26.0 * (1.0 - spare / 330.0), W, 260))
	foot.material = _mat(SWAY)
	if night:
		_fireflies(bottom)


## Stars that breathe between the papyri and fireflies over the marsh.
func _fireflies(bottom: float) -> void:
	var n := Control.new()
	n.mouse_filter = MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	n.material = add
	add_child(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var flies := []
	for i in 16:
		flies.append([Vector2(rng.randf_range(4, 716), bottom - rng.randf_range(20, 330)), rng.randf_range(0.35, 0.8), rng.randf() * TAU, rng.randf_range(1.8, 3.0)])
	n.draw.connect(func():
		for f in flies:
			var t: float = clock * float(f[1]) + float(f[2])
			var p: Vector2 = f[0] + Vector2(sin(t * 1.3) * 26.0 + sin(t * 0.5) * 18.0, cos(t) * 16.0)
			var a := pow(0.5 + 0.5 * sin(t * 2.7), 3.0)
			for r in [[5.0, 0.07], [2.8, 0.16], [1.0, 0.9]]:
				n.draw_circle(p, float(f[3]) * r[0], Color(0.95, 0.85, 0.42, r[1] * a), true, -1.0, true))
	flies_node = n


func _mat(s: Shader) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = s
	clocks.append(m)
	return m


func _text(parent: Control, text: String, px: int, kind: String, col: Color, r: Rect2, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Ui.font(kind))
	l.add_theme_font_size_override("font_size", Ui.fs(px))
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.position = r.position
	l.size = r.size
	l.mouse_filter = MOUSE_FILTER_IGNORE
	StoneUi.fit(l, r.size.x)
	parent.add_child(l)
	return l


func _header() -> void:
	var back := Nilo.round_button("prev", 72)
	back.position = Vector2(28, 55)
	back.pressed.connect(func(): menu.back())
	Nilo.touch_area(self, back, Vector2(96, 96))
	add_child(back)
	var t := _text(self, StoneUi.sentence(tr("MENU_MISSIONS")), 62, "head", T.head, Rect2(120, 46, 380, 90), HORIZONTAL_ALIGNMENT_CENTER)
	var moon := Night.hang_moon(self, func():      # moves the title over
		Settings.haptic(12, 0.3)
		Settings.set_value("night_mode", not Night.on()))
	moon.position.y = 91.0 - moon.size.y * 0.5
	StoneUi.drop(t, 0.05)
	coin_box = Nilo.coin(Vector2(520, 66), 172, T.purse)
	coin_box.pivot_offset = Vector2(140, 25)
	add_child(coin_box)
	coin_lbl = coin_box.get_child(1)
	shown_gold = Save.coins


## The plaque over each part: its name on malachite, what it asks, and when it changes.
func _heading(kind: String, y: float) -> void:
	var day := kind == Missions.DAILY
	var p := Control.new()
	p.position = Vector2(X - 8.0, y)
	p.size = Vector2(SW + 16.0, HEAD)
	p.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(p)
	var first := kind == Missions.FIRST
	var title := tr("MISSIONS_ONCE" if first else ("MISSIONS_DAILY" if day else "MISSIONS_WEEKLY"))
	var name_w := Ui.font("head").get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, Ui.fs(33)).x + 44.0
	p.draw.connect(func():
		p.draw_rect(Rect2(3, 5, p.size.x, HEAD), Color(0, 0.05, 0.03, 0.35))
		p.draw_rect(Rect2(0, 0, p.size.x, HEAD), T.plaque)
		p.draw_rect(Rect2(0, 0, p.size.x, HEAD), T.edge, false, 2.0)
		p.draw_rect(Rect2(4, 4, p.size.x - 8.0, HEAD - 8.0), T.soft, false, 1.5)
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(name_w, 0), Vector2(name_w + 16.0, HEAD * 0.5), Vector2(name_w, HEAD), Vector2(0, HEAD)])
		p.draw_colored_polygon(pts, T.paint)
		p.draw_polyline(pts, T.edge, 2.0, true)
		p.draw_polyline(PackedVector2Array([Vector2(5, 5), Vector2(name_w - 3.0, 5), Vector2(name_w + 9.0, HEAD * 0.5), Vector2(name_w - 3.0, HEAD - 5.0), Vector2(5, HEAD - 5.0), Vector2(5, 5)]), Color(T.pale, 0.75), 1.5, true))
	_text(p, title, 33, "head", T.pale, Rect2(20, -2, name_w - 34.0, HEAD))
	var x := name_w + 30.0
	var rw := 110.0 if first else 236.0
	var side := Rect2(p.size.x - rw - 14.0, 0, rw, HEAD)
	if first:
		paid_lbl = _text(p, _paid_text(), 24, "num", T.ink, side, HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		renew[kind] = _text(p, _renew_text(kind), 24, "num", T.ink, side, HORIZONTAL_ALIGNMENT_RIGHT)
	var room := p.size.x - rw - 30.0 - x
	if day:
		_text(p, tr("MISSIONS_WHERE"), 24, "num", T.ink, Rect2(x, 0, room, HEAD))
	else:
		_gold(p, Vector2(x, HEAD * 0.5), 24.0)
		_text(p, tr("MISSIONS_TOTAL") % StoneUi.group(Missions.total(kind)), 24, "num", T.gold, Rect2(x + 32.0, 0, room - 32.0, HEAD))
	StoneUi.drop(p, 0.06 if day else 0.22)


func _gold(parent: Control, mid: Vector2, d: float, col := Color.TRANSPARENT) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Nilo.icon("sun")
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.size = Vector2(d, d)
	t.position = mid - Vector2(0, d * 0.5)
	t.modulate = T.gold if col.a == 0.0 else col
	t.mouse_filter = MOUSE_FILTER_IGNORE
	parent.add_child(t)
	return t


# ---------------- the papyri ----------------

func _slip(m: Dictionary, r: Rect2, i: int) -> void:
	var c := Control.new()
	c.position = r.position
	c.size = r.size
	c.pivot_offset = Vector2(r.size.x * 0.5, 0)
	c.rotation_degrees = [0.35, -0.3, 0.25][i % 3]
	c.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(c)
	var paper := _pic("slip_%d" % (i % 3), Rect2(-PAD, -PAD, SW + PAD * 2.0, r.size.y + 2.0 + PAD * 2.0), c)
	_row(c, paper, m, Rect2(Vector2.ZERO, r.size), 0.55 + 0.12 * i)
	StoneUi.slide(c, 0.14 + 0.09 * i, 1.0, 620.0 if i % 2 == 0 else -620.0)


## The sheet of the week unrolls from its rod; the lower end stays rolled and weighs it down.
func _sheet(week: Array, r: Rect2) -> void:
	var box := Control.new()
	box.position = r.position - Vector2(PAD + 2.0, PAD)
	box.size = Vector2(r.size.x + PAD * 2.0 + 4.0, r.size.y + PAD * 2.0)
	box.clip_contents = true
	box.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(box)
	var whole := Rect2(2, 0, r.size.x + PAD * 2.0, r.size.y + PAD * 2.0 + 14.0)
	_pic("sheet", whole, box)
	var rh := (r.size.y - 36.0) / week.size()
	for i in week.size():
		var o := Vector2(PAD + 6.0, PAD + 6.0 + rh * i)
		var from := o.y if i > 0 else 0.0
		var paper := Control.new()           # the darker papyrus of this row, unseen until it is collected
		paper.position = Vector2(0, from)
		paper.size = Vector2(box.size.x, (o.y + rh if i < week.size() - 1 else whole.size.y) - from)
		paper.clip_contents = true
		paper.modulate = Color(SHADE, SHADE, SHADE, 0.0)
		paper.mouse_filter = MOUSE_FILTER_IGNORE
		box.add_child(paper)
		_pic("sheet", Rect2(whole.position - Vector2(0, from), whole.size), paper)
		if i > 0:
			var ln := Control.new()
			ln.mouse_filter = MOUSE_FILTER_IGNORE
			ln.position = o
			ln.draw.connect(func():
				ln.draw_line(Vector2(16, 0), Vector2(SW - 16.0, 0), Color(T.paint, 0.8), 1.6)
				ln.draw_line(Vector2(16, 3.5), Vector2(SW - 16.0, 3.5), Color(T.soft, 0.6), 1.2))
			box.add_child(ln)
		_row(box, paper, week[i], Rect2(o, Vector2(SW, rh)), 0.62 + 0.09 * i)
	var roll := _pic("roll", Rect2(r.position.x + (r.size.x - 696.0) * 0.5, 0, 696, 58))
	var place := func(h: float):
		box.size.y = h
		roll.position.y = box.position.y + h - 41.0
	var full := r.size.y + PAD + 2.0
	place.call(full)
	if _still or _calm:
		return
	place.call(52.0)
	var tw := create_tween()
	tw.tween_interval(0.36)
	tw.tween_method(place, 52.0, full + 12.0, 0.85).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_method(place, full + 12.0, full, 0.30).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _icon_of(m: Dictionary) -> Texture2D:
	if String(m.arg) != "":
		return StoneUi.tex("glyph_" + String(m.arg))
	return Nilo.icon(ICONS.get(String(m.metric), "star"))


func _row(parent: Control, paper: Control, m: Dictionary, r: Rect2, delay: float) -> void:
	var c := Control.new()
	c.position = r.position
	c.size = r.size
	c.mouse_filter = MOUSE_FILTER_IGNORE
	c.set_meta("mission", "%s%d" % [m.kind, m.index])
	c.set_meta("paper", paper)
	parent.add_child(c)
	rows["%s%d" % [m.kind, m.index]] = c
	var body := Control.new()                # what fades once it is paid
	body.size = r.size
	body.mouse_filter = MOUSE_FILTER_IGNORE
	c.add_child(body)
	var mid := r.size.y * 0.5
	var sign_ := Control.new()
	sign_.mouse_filter = MOUSE_FILTER_IGNORE
	sign_.position = Vector2(44, mid)
	sign_.draw.connect(func():
		sign_.draw_circle(Vector2(1.5, 3), 28.0, Color(0, 0.05, 0.03, 0.3), true, -1.0, true)
		sign_.draw_circle(Vector2.ZERO, 28.0, T.edge, true, -1.0, true)
		sign_.draw_circle(Vector2.ZERO, 26.0, T.paint, true, -1.0, true)
		sign_.draw_arc(Vector2.ZERO, 22.5, 0, TAU, 48, Color(T.pale, 0.7), 1.4, true))
	body.add_child(sign_)
	var ic := TextureRect.new()
	ic.texture = _icon_of(m)
	ic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	ic.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	ic.position = Vector2(-17, -17)
	ic.size = Vector2(34, 34)
	ic.modulate = T.pale
	ic.mouse_filter = MOUSE_FILTER_IGNORE
	sign_.add_child(ic)
	var tw := r.size.x - TEXT_X - RIGHT - 14.0
	var lh := Ui.fs(27) * 1.2
	var top := mid - (lh + 24.0) * 0.5
	_text(body, Missions.text(m), 27, "num", T.ink, Rect2(TEXT_X, top - 1.0, tw, lh))
	var count := "%s / %s" % [StoneUi.group(int(m.progress)), StoneUi.group(int(m.goal))]
	var cw := maxf(Ui.font("num").get_string_size(count, HORIZONTAL_ALIGNMENT_LEFT, -1, Ui.fs(20)).x, 62.0)
	var bar := ColorRect.new()
	bar.position = Vector2(TEXT_X, top + lh + 5.0)
	bar.size = Vector2(tw - cw - 12.0, 16)
	bar.mouse_filter = MOUSE_FILTER_IGNORE
	var mat := _mat(WATER)
	bar.material = mat
	mat.set_shader_parameter("size", bar.size)
	for k in [["deep", T.edge], ["dye", T.water], ["pale", T.crest], ["bed", T.bed]]:
		mat.set_shader_parameter(k[0], k[1])
	mat.set_shader_parameter("full", 1.0 if m.done else 0.0)
	body.add_child(bar)
	_text(body, count, 20, "num", Color(T.ink, 0.85), Rect2(TEXT_X + tw - cw, bar.position.y - 5.0, cw, 26), HORIZONTAL_ALIGNMENT_RIGHT)
	var k := clampf(float(m.progress) / float(m.goal), 0.0, 1.0)
	mat.set_shader_parameter("k", k)
	if not (_still or _calm) and k > 0.0:
		mat.set_shader_parameter("k", 0.0)
		create_tween().tween_method(func(v: float): mat.set_shader_parameter("k", v), 0.0, k, 0.8).set_delay(delay).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	if m.done and not m.claimed:
		_claim_button(c, body, m, r, delay)
	elif not m.claimed:                    # the seal takes the place of the gold
		_reward(body, m, r)
	if m.claimed:
		body.modulate.a = T.paid
		_seal(c, r)
		_shade(c)


func _reward(body: Control, m: Dictionary, r: Rect2) -> void:
	var s := StoneUi.group(int(m.reward))
	var w := Ui.font("num").get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, Ui.fs(33)).x
	var x := r.size.x - RIGHT * 0.5 - (w + 40.0) * 0.5
	var mid := r.size.y * 0.5 - (8.0 if m.kind == Missions.DAILY else 0.0)
	_gold(body, Vector2(x, mid), 32.0)
	_text(body, s, 33, "num", T.gold, Rect2(x + 40.0, mid - 22.0, w + 4.0, 44))
	if m.kind == Missions.DAILY:           # one to three lotus buds: how hard it is
		var pips := Control.new()
		pips.mouse_filter = MOUSE_FILTER_IGNORE
		pips.position = Vector2(r.size.x - RIGHT * 0.5, mid + 31.0 + (Ui.fs(33) - 33) * 0.6)
		pips.draw.connect(func():
			for i in 3:
				var o := Vector2((i - 1) * 21.0, 0)
				var bud := PackedVector2Array([o + Vector2(0, -9), o + Vector2(5, -2), o + Vector2(3.6, 5), o + Vector2(0, 8), o + Vector2(-3.6, 5), o + Vector2(-5, -2)])
				if i <= int(m.level):
					pips.draw_colored_polygon(bud, T.water)
				bud.append(bud[0])
				pips.draw_polyline(bud, Color(T.ink, 1.0 if i <= int(m.level) else 0.4), 1.6, true))
		body.add_child(pips)


func _claim_button(c: Control, body: Control, m: Dictionary, r: Rect2, delay: float) -> void:
	var b := Claim.new()
	b.setup(tr("MISSIONS_CLAIM") % StoneUi.group(int(m.reward)), Vector2(RIGHT - 4.0, 60), night, _calm or _still)
	b.name = "Claim"
	b.position = Vector2(r.size.x - RIGHT - 2.0, r.size.y * 0.5 - 30.0)
	Nilo.touch_area(c, b, Vector2(RIGHT + 8.0, r.size.y))
	c.add_child(b)
	b.pressed.connect(_claim.bind(m, c, body, b, r))
	StoneUi.flip(b, delay)


# ---------------- a reward is collected ----------------

func _claim(m: Dictionary, c: Control, body: Control, b: Button, r: Rect2) -> void:
	if b.has_meta("gone"):
		return
	b.set_meta("gone", true)
	var got := Missions.claim(String(m.kind), int(m.index))
	b.mouse_filter = MOUSE_FILTER_IGNORE
	for k in c.get_children():             # its finger room goes with it
		if k is Button and k != b:
			k.queue_free()
	if got <= 0:
		b.queue_free()
		return
	_recount()
	Settings.haptic(35, 0.7)
	var from: Vector2 = get_global_transform().affine_inverse() * (b.get_global_transform() * (b.size * 0.5))
	if _calm:
		b.queue_free()
		body.modulate.a = T.paid
		_seal(c, r)
		_shade(c)
		_count(got, 0.2)
		_sound("coin_ching")
		return
	b.pivot_offset = b.size * 0.5
	var tw := create_tween()
	tw.tween_property(b, "scale", Vector2(1.14, 0.80), 0.07)
	tw.tween_property(b, "scale", Vector2(0.0, 1.25), 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(b.queue_free)
	tw.tween_interval(0.05)
	tw.tween_callback(func(): _stamp(c, body, r, from))
	_coins(from, got)


## The seal falls, bites the papyrus and leaves its ink; the row pales, its business done.
func _stamp(c: Control, body: Control, r: Rect2, at: Vector2) -> void:
	var s := _seal(c, r)
	s.scale = Vector2(2.7, 2.7)
	s.modulate.a = 0.0
	var spin := s.rotation
	s.rotation = spin + 0.5
	var tw := create_tween().set_parallel(true)
	tw.tween_property(s, "scale", Vector2.ONE, 0.17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_property(s, "rotation", spin, 0.17)
	tw.tween_property(s, "modulate:a", 1.0, 0.09)
	tw.chain().tween_callback(func():
		Settings.haptic(20, 0.9)
		_sound("impact")
		_ink(at)
		var o := c.position
		var sh := create_tween()
		for d in [Vector2(0, 6), Vector2(-3, -3), Vector2(2, 2), Vector2.ZERO]:
			sh.tween_property(c, "position", o + d, 0.045)
		create_tween().tween_property(body, "modulate:a", T.paid, 0.5).set_delay(0.15)
		_shade(c, 0.5))
	tw.chain().tween_property(s, "scale", Vector2(1.12, 0.9), 0.05)
	tw.chain().tween_property(s, "scale", Vector2.ONE, 0.25).set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)


## The row and its papyrus go 20% darker.
func _shade(c: Control, dur := 0.0) -> void:
	var dark := Color(SHADE, SHADE, SHADE)
	if dur == 0.0:
		c.modulate = dark
		c.get_meta("paper").modulate = dark
		return
	var tw := create_tween().set_parallel(true)
	tw.tween_property(c, "modulate", dark, dur).set_delay(0.15)
	tw.tween_property(c.get_meta("paper"), "modulate", dark, dur).set_delay(0.15)


func _seal(c: Control, r: Rect2) -> TextureRect:
	var d := minf(r.size.y - 8.0, 78.0)
	var s := _pic("seal", Rect2(r.size.x - RIGHT * 0.5 - d * 0.5, (r.size.y - d) * 0.5, d, d), c)
	s.pivot_offset = Vector2(d, d) * 0.5
	s.rotation_degrees = -11.0
	return s


## Drops and a ring of green ink thrown by the seal.
func _ink(at: Vector2) -> void:
	var n := Control.new()
	n.mouse_filter = MOUSE_FILTER_IGNORE
	n.position = at
	fx.add_child(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = int(at.y) + 7
	var drops := []
	for i in 18:
		drops.append([Vector2.from_angle(TAU * i / 18.0 + rng.randf_range(-0.2, 0.2)) * rng.randf_range(46, 118) * Vector2(1.15, 0.8), rng.randf_range(2.0, 6.0), T.water if i % 3 else T.soft])
	var st := {"k": 0.0}
	n.draw.connect(func():
		var k: float = st.k
		n.draw_arc(Vector2.ZERO, 30.0 + 60.0 * k, 0, TAU, 56, Color(T.water, 0.75 * (1.0 - k)), 6.0 * (1.0 - k) + 0.5, true)
		for d in drops:
			var p: Vector2 = d[0] * k + Vector2(0, 46.0 * k * k)
			var v: Vector2 = d[0].normalized() * d[1] * 2.6 * (1.0 - k)
			n.draw_line(p - v, p, Color(d[2], 1.0 - k * k), d[1] * (1.0 - 0.5 * k), true)
			n.draw_circle(p, d[1] * (1.0 - 0.6 * k), Color(d[2], 1.0 - k * k), true, -1.0, true))
	var tw := create_tween()
	tw.tween_method(func(v: float):
		st.k = v
		n.queue_redraw(), 0.0, 1.0, 0.55).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_callback(n.queue_free)


## The gold leaves the row, turns in the air and falls one by one in the purse of the header.
func _coins(from: Vector2, got: int) -> void:
	var to: Vector2 = get_global_transform().affine_inverse() * (coin_box.get_child(0) as Control).get_global_rect().get_center()
	var n := clampi(got / 25, 6, 12)
	var rng := RandomNumberGenerator.new()
	rng.seed = got * 31 + int(from.y)
	_sound("coin_ching")
	var each := got / n
	flying += n
	for i in n:
		var c := Control.new()
		c.mouse_filter = MOUSE_FILTER_IGNORE
		c.position = from
		fx.add_child(c)
		var st := {"a": rng.randf() * TAU, "w": rng.randf_range(9.0, 15.0), "t": 0.0}
		c.draw.connect(func():
			var q := cos(float(st.a) + float(st.t) * float(st.w))
			var sq := maxf(absf(q), 0.16)
			c.draw_set_transform(Vector2(0, 2), 0.0, Vector2(sq, 1.0))
			c.draw_circle(Vector2.ZERO, 15.0, Color("6b3a16"), true, -1.0, true)
			c.draw_set_transform(Vector2.ZERO, 0.0, Vector2(sq, 1.0))
			c.draw_circle(Vector2.ZERO, 14.0, Color("8a4b12"), true, -1.0, true)
			c.draw_circle(Vector2.ZERO, 12.2, Color("ffd467") if q > 0.0 else Color("e9a93c"), true, -1.0, true)
			c.draw_arc(Vector2.ZERO, 7.0, 0, TAU, 28, Color("a8661c"), 2.2, true)
			c.draw_circle(Vector2.ZERO, 2.6, Color("a8661c"), true, -1.0, true))
		var out := from + Vector2.from_angle(rng.randf_range(-PI * 0.95, -PI * 0.05)) * rng.randf_range(40, 105)
		var bend := (out + to) * 0.5 + Vector2(rng.randf_range(-170, -30), rng.randf_range(-20, 60))
		var dur := 0.95 + 0.055 * i
		var tw := create_tween()
		tw.tween_method(func(v: float):
			st.t = v * dur
			var a := clampf(v / 0.30, 0.0, 1.0)
			var g := clampf((v - 0.24) / 0.76, 0.0, 1.0)
			g = g * g * (3.0 - 2.0 * g)
			var burst := from.lerp(out, 1.0 - pow(1.0 - a, 3.0))
			c.position = burst.lerp(bend, g).lerp(bend.lerp(to, g), g)
			c.scale = Vector2.ONE * lerpf(1.0, 0.72, g)
			c.queue_redraw(), 0.0, 1.0, dur)
		var add := each if i < n - 1 else got - each * (n - 1)
		tw.tween_callback(func():
			c.queue_free()
			_sound("coin_clink_%d" % (i % 4))
			_arrive(add))


func _arrive(add: int) -> void:
	shown_gold += add
	flying -= 1
	if flying == 0:                        # an achievement may have paid too, meanwhile
		shown_gold = Save.coins
	coin_lbl.text = StoneUi.group(shown_gold)
	coin_box.scale = Vector2(1.16, 1.16)
	if coin_box.has_meta("tw"):
		coin_box.get_meta("tw").kill()
	var tw := create_tween()
	coin_box.set_meta("tw", tw)
	tw.tween_property(coin_box, "scale", Vector2.ONE, 0.22).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


func _count(got: int, dur: float) -> void:
	var a := shown_gold
	shown_gold = Save.coins
	create_tween().tween_method(func(v: float): coin_lbl.text = StoneUi.group(int(v)), float(a), float(shown_gold), dur)


func _sound(n: String) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = load("res://assets/audio/duat/%s.wav" % n)
	p.volume_db = SoundMix.db(SoundMix.sfx_channel(n)) - 6.0
	if AudioServer.get_bus_index("SFX") >= 0:
		p.bus = "SFX"
	add_child(p)
	p.finished.connect(p.queue_free)
	p.play()
