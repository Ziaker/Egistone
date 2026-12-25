extends Control
## Screen of the daily event (GDD §8.2), opened by the Daily ribbon of the title: the god of the day (or the boss of the week)
## in painted art, the rules of the day on torn paper, the three stars, and one main button. Everything that decides whether
## to play is on it. The part over the buttons scrolls only when it does not fit (extra large text on a short screen).

const DailyEvent = preload("res://scripts/modes/daily_event.gd")
const DailyBook = preload("res://scripts/modes/daily_book.gd")
const Kit = preload("res://scripts/ui/event_kit.gd")
const Thumb = preload("res://scripts/ui/results_achievements.gd").ScrollThumb

const W := 720.0
const TOP := 130.0                         # under the header
const HERO_MIN := 268.0
const HERO_MAX := 640.0
const CARD_GAP := 10.0
const CARD_X := 34.0
const TEXT_X := 128.0                      # inside a card
const STAR_R := 38.0
const STAR_GAP := 12.0                    # between the last rule and the points of the stars
const STAR_AIR := 8.0                      # more of it, on days that have room
const COL_X := 40.0
const BLIND := 0.4                        # s the buttons take no tap: they are still falling into place
const COL_W := 318.0
const TITLE_W := 250.0             # the title of the god breaks before the figure: the drummer stands wide at that height
const COL_W_BOSS := 286.0                 # the portrait of the boss is wider than the figures
## The figure melts into the page at its foot, instead of being cut by the cards. White is the paper: it multiplies.
const FIGURE_SHADER := """shader_type canvas_item;
render_mode blend_mul;
uniform float from = 0.8;
uniform float to = 1.0;
void fragment() {
	COLOR.rgb = mix(texture(TEXTURE, UV).rgb, vec3(1.0), smoothstep(from, to, UV.y));
	COLOR.a = 1.0;
}"""

var menu
var ev := {}
var left := 0
var run := {}                              # the suspended run of this event
var main_button: Button
var second_button: Button
var closes_lbl: Label
var page: Control                          # what is over the buttons
var scroll: ScrollContainer
var thumb: Control                         # only when the page is taller than its room


func setup(p_menu) -> void:
	menu = p_menu
	ev = DailyEvent.current()
	left = DailyBook.left(int(ev.id))
	run = DailyBook.suspended(ev)
	mouse_filter = MOUSE_FILTER_IGNORE
	size = Vector2(W, menu.H)
	var foot := _actions()
	scroll = ScrollContainer.new()
	scroll.position = Vector2(0, TOP)
	scroll.size = Vector2(W, foot - TOP)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER   # the mark of the game takes the place of its bar
	add_child(scroll)
	move_child(scroll, 0)
	page = Control.new()
	page.mouse_filter = MOUSE_FILTER_PASS
	scroll.add_child(page)
	_page(foot - TOP)
	if page.custom_minimum_size.y > scroll.size.y + 1.0:
		thumb = Thumb.new()
		thumb.position = Vector2(W - 17.0, TOP + 4.0)
		thumb.size = Vector2(12, scroll.size.y - 8.0)
		thumb.frac_size = scroll.size.y / page.custom_minimum_size.y
		add_child(thumb)
		scroll.get_v_scroll_bar().value_changed.connect(func(v: float) -> void:
			thumb.frac_pos = v / (page.custom_minimum_size.y - scroll.size.y))
	var clock := Timer.new()
	clock.wait_time = 5.0
	clock.autostart = true
	clock.timeout.connect(_tick)
	add_child(clock)


## Noon passes with the screen open: the new event takes its place. Not under an ad, nor while a run is being loaded: that run
## belongs to the event it was started in, and closing it here would pay it twice.
func _tick() -> void:
	var host = menu.get_parent().get("transition_host")
	if Ads.busy or (host != null and host.is_busy()):
		return
	if int(DailyEvent.current().id) != int(ev.id):
		var closed := DailyBook.close_expired()
		if menu.has_node("RunBox"):        # it asks about the event that closed
			menu.get_node("RunBox").queue_free()
		menu._show(menu._build("event"))   # with its entrance: the change of event is seen
		if closed:
			menu._toast(tr("EVENT_CLOSED_TOAST"))
		return
	closes_lbl.text = tr("EVENT_CLOSES") % DailyEvent.closes_in(ev)
	StoneUi.fit(closes_lbl, _col_w())


# ---------------- what can be done ----------------

## The buttons, from the bottom up; returns the y where they begin.
func _actions() -> float:
	var main := []
	var second := []
	var note := tr("EVENT_LEFT_NONE") if left <= 0 else (tr("EVENT_LEFT_ONE") if left == 1 else tr("EVENT_LEFT") % left)
	var saved := ""
	var ad := [tr("EVENT_AD"), "gold", _watch_ad]
	if not run.is_empty():
		main = [tr("EVENT_RESUME"), "carnelian", func():
			menu._theme_leave(menu.THEME_CONFIRM_FADE)
			menu.continue_pressed.emit(run)]
		saved = tr("EVENT_SAVED") % [Data.roman(int(run.get("phase", 1))), StoneUi.group(int(run.get("score", 0)))]
		if String(ev.boss) != "":          # a fight has no phases: "Saved run: 5,400 / 8,000 points"
			saved = saved.get_slice(":", 0) + ": " + tr("RUNBOX_POINTS") % ("%s / %s" % [StoneUi.group(int(run.get("score", 0))), StoneUi.group(int(ev.points))])
		second = [tr("EVENT_RESTART") % left, "sand", _play] if left > 0 else ad
	elif left > 0:
		main = [tr("EVENT_PLAY"), "carnelian", _play]
	else:
		main = ad
	var y: float = menu.H - 44.0
	if not second.is_empty():
		second_button = _button(second, Vector2(396, 74), 31, y - 74.0)
		y -= 74.0 + 30.0
	else:
		y -= 14.0
	main_button = _button(main, Vector2(500, 100), 46, y - 100.0)
	y -= 100.0 + 10.0
	if saved != "":                        # the run that waits, and still the attempts the button below counts
		note = saved + " · " + note
	var h := Ui.fs(25) * 1.35
	y -= h
	Kit.label(self, note, 25, "num", Nilo.RULE, Rect2(40, y, W - 80, h), HORIZONTAL_ALIGNMENT_CENTER)
	return y - 6.0


func _button(what: Array, sz: Vector2, px: int, y: float) -> Button:
	var b := Nilo.ribbon(what[0], what[1], sz, px)
	menu._fit_button(b, "head", sz.x - 60.0)
	b.position = Vector2((W - sz.x) * 0.5, y)
	b.pressed.connect(what[2])
	Nilo.touch_area(self, b, Vector2(sz.x, 88.0))
	add_child(b)
	b.mouse_filter = MOUSE_FILTER_IGNORE   # not yet seen: the second tap of a double tap on the title is not for it
	b.ready.connect(func():
		if StoneUi.still:                  # redrawn in its place, already seen
			b.mouse_filter = MOUSE_FILTER_STOP
			return
		b.create_tween().set_ignore_time_scale(true).tween_callback(b.set_mouse_filter.bind(MOUSE_FILTER_STOP)).set_delay(BLIND), CONNECT_ONE_SHOT)
	StoneUi.drop(b, 0.30)
	return b


## Noon may have passed since this screen was drawn: nobody starts an event whose rules were never on it.
func _play() -> void:
	if DailyEvent.is_open(int(ev.id)):
		menu.start_event()
	else:
		_tick()


func _watch_ad() -> void:
	Ads.show_rewarded(_paid.bind(weakref(menu)))


## The attempt is the player's even if this screen is gone when the ad ends.
static func _paid(ref: WeakRef) -> void:
	DailyBook.add_attempt(int(DailyEvent.current().id))
	var m = ref.get_ref()
	if m != null and m.is_inside_tree() and not m.stack.is_empty() and m.stack.back() == "event":
		m._show(m._build("event"), false)


# ---------------- the page ----------------

func _page(room: float) -> void:
	var cards := []
	var need := 0.0
	var tw := W - CARD_X * 2.0 - TEXT_X - 22.0
	for m in ev.mods:
		var nh := Kit.text_h(Kit.mod_name(m), 31, "head", tw)
		var dh := Kit.text_h(Kit.mod_desc(m, String(ev.boss) != ""), 22, "body", tw)
		cards.append([m, nh, dh, maxf(92.0, nh + dh + 16.0)])
		need += float(cards[-1][3]) + CARD_GAP
	var rule_h := Ui.fs(23) + 13.0
	var stars_h := STAR_GAP + STAR_R * 2.5 + Ui.fs(26) * 1.3 + 6.0
	var text := _column()
	var hero := maxf(HERO_MIN, _column_h(text) + 16.0)
	var extra := maxf(0.0, room - (hero + rule_h + need + stars_h + 14.0))
	var air := minf(extra, STAR_AIR)
	extra -= air
	var grow := minf(extra, HERO_MAX - hero)
	hero += grow
	extra -= grow
	var gap := extra / 3.0                 # a very tall screen: air between the parts, never bigger letters
	_hero(hero)
	_draw_column(text, hero)
	var y := hero + gap
	var rule := Nilo.rule(tr("EVENT_RULES"), 640.0, Nilo.RULE, Ui.fs(23))
	rule.position = Vector2(40, y)
	page.add_child(rule)
	y += rule_h
	for i in cards.size():
		_card(cards[i], y, i)
		y += float(cards[i][3]) + CARD_GAP
	y += gap
	_stars(y + STAR_GAP + air)
	y += stars_h + air + 14.0
	page.custom_minimum_size = Vector2(W, minf(y, room) if y <= room + 1.0 else y + 20.0)


func _hero(h: float) -> void:
	if String(ev.boss) != "":
		_boss(h)
		return
	var fig: Texture2D = Nilo.full(ev.god)
	if fig == null:
		return
	var fh := clampf(h * 1.42, 540.0, 720.0) if h < 560.0 else h
	var fw := fh * fig.get_width() / fig.get_height()
	var box := Control.new()
	box.clip_contents = true
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.position = Vector2(W - fw - 10.0, 0)
	box.size = Vector2(fw + 10.0, h)
	page.add_child(box)
	var img := TextureRect.new()
	img.texture = fig
	img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	img.size = Vector2(fw, fh)
	img.position = Vector2(0, 4)
	img.mouse_filter = MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = Shader.new()
	m.shader.code = FIGURE_SHADER
	if fh > h:
		m.set_shader_parameter("from", (h - 90.0) / fh)
		m.set_shader_parameter("to", (h - 8.0) / fh)
	else:
		m.set_shader_parameter("from", 1.5)
		m.set_shader_parameter("to", 2.0)
	img.material = m
	box.add_child(img)


## The boss of the week: the portrait the player will meet on the HUD of the fight.
func _boss(h: float) -> void:
	var k := minf(h / 491.0, (W - 26.0 - COL_X - COL_W_BOSS - 8.0) / 368.0)
	var src := Vector2(368, 491) * k
	var at := Vector2(W - 26.0 - src.x, (h - src.y) * 0.5)
	var box := Control.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.position = at
	box.size = src
	page.add_child(box)
	for part in ["_shadow", "", "_halo_0"]:
		var path := "res://assets/ui/hud_b/reactions/%s_vantagem%s.png" % [ev.boss, part]
		if not ResourceLoader.exists(path):
			continue
		var tr_ := TextureRect.new()
		tr_.texture = load(path)
		tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr_.size = src
		tr_.position = Vector2(9, 12) * k if part == "_shadow" else Vector2.ZERO
		tr_.mouse_filter = MOUSE_FILTER_IGNORE
		box.add_child(tr_)
	StoneUi.drop(box, 0.05)


## Lines beside the picture: [text, px, font, colour, gap above, own width].
func _column() -> Array:
	var fight := String(ev.boss) != ""
	var id := int(ev.id)
	var out := [[tr("EVENT_KICKER_BOSS" if fight else "EVENT_KICKER"), 23, "num", Nilo.RULE, 0.0],
		[Data.god_name(String(ev.boss) if fight else String(ev.god)), 82, "head", Nilo.BROWN, -4.0]]
	if fight:
		out.append([tr("EVENT_BOSS_POINTS") % StoneUi.group(int(ev.points)), 27, "body", Nilo.BROWN, 0.0])
		out.append([tr("EVENT_BOSS_AS") % Data.god_name(String(ev.god)), 23, "body", Color(Nilo.BROWN, 0.85), 6.0])
	else:
		out.append([Data.god_title(String(ev.god)), 25, "body", Color(Nilo.BROWN, 0.85), 0.0, TITLE_W])
	out.append([tr("EVENT_CLOSES") % DailyEvent.closes_in(ev), 27, "num", Nilo.PETROL, 20.0])
	var best := DailyBook.best(id)
	var secs := DailyBook.best_time(id)
	var shown := Journey.clock(secs) if fight and secs > 0.0 else (StoneUi.group(best) if best > 0 else "")
	out.append([tr("EVENT_BEST") % shown if shown != "" else tr("EVENT_BEST_NONE"), 24, "body", Nilo.BROWN, 6.0])
	var days := DailyBook.streak(ev)
	if days > 0:
		out.append([tr("EVENT_STREAK_ONE") if days == 1 else tr("EVENT_STREAK") % days, 24, "body", Nilo.BROWN, 2.0])
	return out


func _col_w() -> float:
	return COL_W if String(ev.boss) == "" else COL_W_BOSS


func _line_w(l: Array) -> float:
	return float(l[5]) if l.size() > 5 else _col_w()


func _line_h(l: Array) -> float:
	return Kit.text_h(l[0], l[1], l[2], _line_w(l)) if l[2] == "body" else Ui.font(l[2]).get_height(Ui.fs(l[1])) * (0.86 if l[2] == "head" else 1.0)


func _column_h(lines: Array) -> float:
	var h := 0.0
	for l in lines:
		h += _line_h(l) + float(l[4])
	return h


func _draw_column(lines: Array, hero: float) -> void:
	var y := (hero - _column_h(lines)) * 0.5
	for i in lines.size():
		var l: Array = lines[i]
		y += float(l[4])
		var h := _line_h(l)
		var lab := Kit.label(page, l[0], l[1], l[2], l[3], Rect2(COL_X, y, _line_w(l), h), HORIZONTAL_ALIGNMENT_LEFT, l[2] == "body")
		if l.size() > 5:
			lab.name = "GodTitle"
		if l[3] == Nilo.PETROL:
			closes_lbl = lab
			var ln := ColorRect.new()
			ln.color = Color(Nilo.LINE, 0.7)
			ln.position = Vector2(COL_X, y - 12.0)
			ln.size = Vector2(190, 2)
			ln.mouse_filter = MOUSE_FILTER_IGNORE
			page.add_child(ln)
		y += h


func _card(c: Array, y: float, i: int) -> void:
	var m := int(c[0])
	var h := float(c[3])
	var q := Kit.paper(page, Rect2(CARD_X, y, W - CARD_X * 2.0, h), Kit.PAPER_COL, 2.0 + i * 3.1, [0.35, -0.3, 0.25][i % 3], {"hatch": 0.35, "ghost": 0.55})
	q.set_meta("mod", m)
	var o := Vector2(Kit.PAD, Kit.PAD)
	var stamp_h := minf(84.0, h - 12.0)
	Kit.stamp(q, Rect2(o + Vector2(18, (h - stamp_h) * 0.5), Vector2(88, stamp_h)), m, [-3.0, 2.5, -2.0][i % 3])
	var tw := W - CARD_X * 2.0 - TEXT_X - 22.0
	var top := (h - float(c[1]) - float(c[2])) * 0.5
	Kit.label(q, Kit.mod_name(m), 31, "head", Nilo.BROWN, Rect2(o.x + TEXT_X, o.y + top - 2.0, tw, c[1]))
	Kit.label(q, Kit.mod_desc(m, String(ev.boss) != ""), 22, "body", Color(Nilo.BROWN, 0.92), Rect2(o.x + TEXT_X, o.y + top + float(c[1]) - 2.0, tw, c[2]), HORIZONTAL_ALIGNMENT_LEFT, true)
	StoneUi.drop(q, 0.10 + 0.07 * i)


func _stars(y: float) -> void:
	var have := DailyBook.stars(int(ev.id))
	var texts := DailyEvent.star_texts(ev)
	for i in 3:
		var x := 150.0 + 210.0 * i
		var s := Kit.star(page, Vector2(x, y + STAR_R * 1.25), STAR_R, i < have, float(i) * 1.7)
		s.set_meta("event_star", i < have)
		if i < have:
			s.rotation_degrees = [-7.0, 3.0, 8.0][i]
		StoneUi.flip(s, 0.22 + 0.06 * i)
		Kit.label(page, texts[i], 26, "num", Nilo.BROWN, Rect2(x - 102, y + STAR_R * 2.5 + 2.0, 204, Ui.fs(26) * 1.3), HORIZONTAL_ALIGNMENT_CENTER)
