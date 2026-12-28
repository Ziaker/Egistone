extends "res://scripts/ui/poster.gd"
## The two ribbons that announce what waits for the player while the run goes on (creator, 2026-12-26: "faixas aprovadas"; decisions.md §60):
## a torn ribbon in the god's red with a fan of cards for the rewards (8 s), a striped awning for the Nile Fair (15 s). Never together.
## They only show and take the tap: the clocks, the draw and what opens are in scripts/modes/reward_queue.gd.

const TOP := 128.0                         # under the phase card
const TALL := 88.0
const WIDE := 262.0
const WIDE_BOSS := 146.0                   # in a fight the ribbon is short: the boss's portrait and clock stay clear
const FAIR_WIDE := 262.0
const FAIR_BOSS := 142.0
const DROP := 98.0                         # the warnings of the waves go down this much while a ribbon is up
const HURRY := 3.0                         # the last seconds burn hotter
const FUSE_BED := Color("5c160b")
const LINEN := Color("fbeccb")
const TEAL := Color("2f9f86")
const RUST := Color("c8452e")
const INK := Color("2a1712")
const DISC := Color("14202e")

var queue
var drop := 0.0                            # 0..DROP, read by the warnings of the waves
var _tag: Control                          # the ribbon on screen, null between two of them
var _kind := ""
var _wide := 0.0
var _short := false
var _minis: Array = []
var _fuse: Control
var _coin: TextureRect
var _title: Label
var _sub: Label
var _badge: Control
var _paper_mat: ShaderMaterial
var _in := 0.0                             # 0..1: how far it came in
var _bump := 0.0
var _shown := -1                           # the drawn card on the ribbon
var _flying := 0                           # cards of the fan still on their way as meteors (scripts/ui/reward_meteors.gd)
var _landed := 0


func setup(p_game, p_queue) -> void:
	game = p_game
	queue = p_queue
	d = {"god": game.god_id}
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_serif = game.hudb_font()
	_rng.seed = 11
	queue.ribbon.connect(_come)
	queue.grew.connect(_grow)
	queue.drawn.connect(_show_drawn)
	queue.gone.connect(func(_k: String) -> void: _leave())


func up() -> bool:
	return _tag != null


# ---------------- in and out ----------------

func _come(kind: String) -> void:
	_clear()
	_still = Settings.reduce_motion()
	_kind = kind
	_short = game.boss != null
	_tag = Control.new()
	_tag.mouse_filter = MOUSE_FILTER_STOP
	_tag.gui_input.connect(_on_input)
	add_child(_tag)
	if kind == "fair":
		_build_fair()
	else:
		_build_reward()
	_tag.size = Vector2(_wide, TALL + (14.0 if kind == "fair" else 0.0))
	_tag.pivot_offset = Vector2(_wide, _tag.size.y * 0.5)
	_slide(0.0)
	var tw := _tag.create_tween().set_ignore_time_scale(true)
	tw.tween_method(_slide, 0.0, 1.0, 0.25 if _still else 0.55).set_trans(Tween.TRANS_SINE if _still else Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	game._sfx("choice_title" if kind == "reward" else "choice_open", 1.0, -8.0)


func _slide(v: float) -> void:
	_in = v
	if _tag == null:
		return
	var out := 0.0 if _still else (1.0 - v) * (_wide + 40.0)
	_tag.position = Vector2(720.0 - _wide + out, TOP - (6.0 if _kind == "fair" else 0.0))
	_tag.modulate.a = v if _still else 1.0


func _leave() -> void:
	if _tag == null:
		return
	var old := _tag
	var from := old.position.x
	var still := _still
	_tag = null
	_forget()
	old.mouse_filter = MOUSE_FILTER_IGNORE
	var tw := old.create_tween().set_ignore_time_scale(true)
	tw.tween_method(func(v: float) -> void:
		if still:
			old.modulate.a = 1.0 - v
		else:
			old.position.x = from + 330.0 * v, 0.0, 1.0, 0.38).set_trans(Tween.TRANS_SINE if still else Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
	tw.tween_callback(old.queue_free)


func _clear() -> void:
	if _tag != null:
		_tag.queue_free()
	_tag = null
	_forget()


func _forget() -> void:
	_kind = ""
	_minis.clear()
	_papers.clear()
	_fuse = null
	_coin = null
	_title = null
	_sub = null
	_badge = null
	_shown = -1


func _on_input(e: InputEvent) -> void:
	if e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if _tag != null:
			_tag.accept_event()
		if e.pressed and queue.tap():
			Settings.haptic(18, 0.4)


# ---------------- the ribbon of the rewards ----------------

func _build_reward() -> void:
	_wide = WIDE_BOSS if _short else WIDE
	var rb := _paper(Vector2(_wide * 0.5 + 16.0, TALL * 0.5), Vector2(_wide + 32.0, TALL), 0.0, RIBBON.get(d.god, RIBBON.ra), {"notch": 20.0, "ghost_col": Color("e9a06a")}, _tag)
	_paper_mat = rb.material
	for i in 3:
		var mini := DrawBox.new(_draw_mini.bind(i), Vector2(44, 62))
		mini.position = Vector2(29 if _short else 32, 12)
		mini.pivot_offset = Vector2(22, 70)
		mini.rotation_degrees = -20.0 + 20.0 * i
		mini.visible = i >= _flying or i < _landed
		_tag.add_child(mini)
		_minis.append(mini)
	if not _short:
		_title = _line("", 23, "serif", CREAM, Rect2(100, 8, _wide - 110, 32))
		_shadow(_title, 2)
		_sub = _line(tr("REWARD_TAP"), 19, "body", CREAM, Rect2(100, 37, _wide - 110, 26))
	else:
		_title = _line("", 38, "num", GOLD, Rect2(_wide - 54, 14, 44, 46), HORIZONTAL_ALIGNMENT_RIGHT)
	var x0 := 34.0 if _short else 100.0
	_fuse = DrawBox.new(_draw_fuse.bind(_wide - 16.0 - x0, FUSE_BED, Color("e8892a"), Color("ffd36b")), Vector2(_wide - 16.0 - x0, 8))
	_fuse.position = Vector2(x0, TALL - 20.0)
	_tag.add_child(_fuse)
	_badge = DrawBox.new(_draw_badge, Vector2(50, 38))
	_badge.position = Vector2(10, -13)
	_badge.pivot_offset = Vector2(25, 19)
	_tag.add_child(_badge)
	_count()


## The next n cards of the fan arrive as meteors: each one shows up when it lands. 0 = all of them are there.
func wait_cards(n: int) -> void:
	_flying = n
	_landed = 0
	if queue.showing != "drawn":
		for i in _minis.size():
			_minis[i].visible = i >= n


func land_card(i: int) -> void:
	_landed = maxi(_landed, i + 1)
	if _tag == null or _kind != "reward" or queue.showing == "drawn" or i >= _minis.size():
		return
	_minis[i].show()
	_bump = 1.0


## Where card i of the fan is on the screen once the ribbon is in place.
func card_spot(i: int) -> Vector2:
	var short: bool = game.boss != null
	var foot := Vector2(720.0 - (WIDE_BOSS if short else WIDE) + (29.0 if short else 32.0) + 22.0, TOP + 12.0 + 70.0)
	return foot + Vector2(0, -39).rotated(deg_to_rad(-20.0 + 20.0 * i))


func _line(text: String, sz: int, font: String, col: Color, r: Rect2, align := HORIZONTAL_ALIGNMENT_LEFT) -> Label:
	var l := _label(text, sz, font, col, r.get_center(), r.size.x, _tag, int(sz * 1.15))
	l.position = r.position
	l.size = r.size
	l.horizontal_alignment = align
	return l


func _count() -> void:
	var n: int = queue.items.size()
	_badge.visible = n > 1
	_badge.queue_redraw()
	if not _short:
		_title.text = tr("REWARD_MANY" if n > 1 else "REWARD_ONE")
		_refit(_title, 23, _wide - 110)
	for m in _minis:
		m.queue_redraw()


func _refit(l: Label, sz: int, w: float) -> void:
	l.add_theme_font_size_override("font_size", mini(Ui.fs(sz), int(sz * 1.15)))
	var at := l.position
	var box := l.size
	StoneUi.fit(l, w)
	l.size = box
	l.position = at


func _grow(_n: int) -> void:
	if _tag == null or _kind != "reward":
		return
	_count()
	_bump = 0.0 if _still else 1.0
	game._sfx("choice_card_1", 1.12, -7.0)


func _draw_mini(ci: Control, i: int) -> void:
	if queue.items.is_empty():
		return
	var it: Dictionary = queue.items[-1]
	var ids: Array = it.ids
	ci.draw_style_box(_card_box(Color(0.05, 0.03, 0.06, 0.35)), Rect2(2, 3, 44, 62))
	ci.draw_style_box(_card_box(PAPER_COL), Rect2(0, 0, 44, 62))
	if i < ids.size():
		_emblem(ci, Vector2(22, 31), 34.0, String(it.kind), String(ids[i]))


func _card_box(col: Color) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = col
	s.set_corner_radius_all(5)
	s.anti_aliasing = true
	return s


func _emblem(ci: Control, c: Vector2, w: float, kind: String, id: String) -> void:
	if kind == "spell":
		ci.draw_circle(c, w * 0.5, game._sym_color(int(Data.spell_def(id).symbol)), true, -1.0, true)
		game._draw_spell_emblem(ci, c, id, w * 0.72, CREAM, _boil)
		return
	if Art.relic_badge(id) == null:
		ci.draw_circle(c, w * 0.5, DISC, true, -1.0, true)
	Art.draw_relic_icon(ci, c, w / 3.1, id)


func _draw_badge(ci: Control) -> void:
	var s := _card_box(GOLD)
	s.set_corner_radius_all(19)
	s.shadow_color = Color(0.05, 0.03, 0.06, 0.45)
	s.shadow_size = 3
	s.shadow_offset = Vector2(1, 2)
	ci.draw_style_box(s, Rect2(0, 0, 50, 38))
	var f: Font = Ui.font("num")
	ci.draw_string(f, Vector2(0, 19.0 + (f.get_ascent(27) - f.get_descent(27)) * 0.5), "×%d" % queue.items.size(), HORIZONTAL_ALIGNMENT_CENTER, 50, 27, SEPIA)


## What is left of the time: a bed and what still burns, with a spark at its end.
func _draw_fuse(ci: Control, w: float, bed: Color, a: Color, b: Color) -> void:
	var k := clampf(queue.left / maxf(0.01, queue.total()), 0.0, 1.0)
	var hot: bool = queue.left <= HURRY
	ci.draw_style_box(_bar(bed), Rect2(0, 0, w, 8))
	if k <= 0.0:
		return
	var glow := 0.0 if _still or not hot else 0.5 + 0.5 * sin(t * 12.0)
	var col := a.lerp(b, 0.35 + 0.65 * glow)
	ci.draw_style_box(_bar(col), Rect2(0, 0, maxf(8.0, w * k), 8))
	if _kind == "fair":
		return
	var tip := Vector2(maxf(4.0, w * k), 4.0)
	var r := 9.0 + (0.0 if _still else 1.6 * sin(t * 23.0)) + 2.0 * glow
	ci.draw_circle(tip, r, Color(b, 0.35), true, -1.0, true)
	ci.draw_circle(tip, r * 0.55, b, true, -1.0, true)
	ci.draw_circle(tip, r * 0.28, Color.WHITE, true, -1.0, true)


func _bar(col: Color) -> StyleBoxFlat:
	var s := _card_box(col)
	s.set_corner_radius_all(4)
	return s


# ---------------- time over: what the luck took ----------------

func _show_drawn(_prizes: Array) -> void:
	if _tag == null:
		return
	_tag.mouse_filter = MOUSE_FILTER_IGNORE
	_paper_mat.set_shader_parameter("col", Color("e2a03a"))
	_fuse.hide()
	_badge.hide()
	for m in _minis:
		m.hide()
	if _short:
		_title.hide()
	else:
		_title.add_theme_color_override("font_color", SEPIA)
		_title.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
		_sub.add_theme_color_override("font_color", SEPIA)
	_shown = -1
	_turn(0)


func _turn(i: int) -> void:
	_shown = i
	var p: Dictionary = queue.prizes[i]
	for old in _tag.get_children():
		if old.name.begins_with("Prize"):
			old.queue_free()
	var box := DrawBox.new(func(ci: Control) -> void: _emblem(ci, Vector2(36, 36), 70.0, String(p.kind), String(p.id)), Vector2(72, 72))
	box.name = "Prize%d" % i
	box.position = Vector2(46 if _short else 24, 8)
	_tag.add_child(box)
	if not _short:
		_title.text = Data.spell_name(p.id) if p.kind == "spell" else Data.relic_name(p.id)
		_refit(_title, 22, _wide - 110)
		_title.position.y = 16
		_sub.text = tr("REWARD_DRAWN_SPELL") % (tr("SPELL_LVL") % int(p.get("lv", game.spells.get_level(p.id)))) if p.kind == "spell" else tr("REWARD_DRAWN_RELIC")
		_refit(_sub, 18, _wide - 110)
		_sub.position.y = 45
	if not _still:
		var tw := _tag.create_tween().set_ignore_time_scale(true)
		tw.tween_method(func(v: float) -> void:
			if _tag != null:
				_tag.scale.y = v, 0.1, 1.0, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	game._sfx("choice_pick", 1.0 + 0.12 * i, -5.0)


# ---------------- the awning of the fair ----------------

func _build_fair() -> void:
	_wide = FAIR_BOSS if _short else FAIR_WIDE
	_paper_mat = _paper(Vector2(_wide * 0.5 + 18.0, 56.0), Vector2(_wide + 16.0, 90.0), 0.0, LINEN, {"ghost_col": INK, "ghost": 0.9}, _tag).material
	var awn := DrawBox.new(_draw_awning, Vector2(_wide + 14.0, 40))
	_tag.add_child(awn)
	_coin = TextureRect.new()
	_coin.texture = (game.coin_card.get_node("CoinIcon") as TextureRect).texture
	_coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_coin.size = Vector2(46, 46)
	_coin.pivot_offset = _coin.size * 0.5
	_coin.position = Vector2(26, 42)
	_coin.mouse_filter = MOUSE_FILTER_IGNORE
	_tag.add_child(_coin)
	if _short:
		_title = _line("", 38, "num", Color("8a2f1c"), Rect2(_wide - 56, 42, 46, 44), HORIZONTAL_ALIGNMENT_RIGHT)
	else:
		_title = _line(tr("FAIR_RIBBON"), 23, "serif", INK, Rect2(84, 34, _wide - 92, 32))
		_sub = _line(tr("FAIR_RIBBON_TAP"), 19, "body", Color("8a2f1c"), Rect2(84, 60, _wide - 92, 26))
	var x0 := 28.0 if _short else 84.0
	_fuse = DrawBox.new(_draw_fuse.bind(_wide - 16.0 - x0, Color("d8c096"), TEAL, RUST), Vector2(_wide - 16.0 - x0, 8))
	_fuse.position = Vector2(x0, 88.0)
	_tag.add_child(_fuse)


func _draw_awning(ci: Control) -> void:
	var n := 5 if _short else 8
	var w := ci.size.x / n
	for lay in 2:                          # the shadow first, then the cloth
		for i in n:
			var col: Color = [RUST, LINEN, TEAL][i % 3]
			var off := Vector2(0, 4) if lay == 0 else Vector2.ZERO
			var pts := PackedVector2Array([off + Vector2(w * i, 0), off + Vector2(w * (i + 1), 0)])
			for k in 9:
				var a := PI * k / 8.0
				pts.append(off + Vector2(w * (i + 0.5) + cos(a) * w * 0.5, 22.0 + sin(a) * 13.0))
			ci.draw_colored_polygon(pts, Color(0.05, 0.03, 0.06, 0.35) if lay == 0 else col)
			if lay == 1:
				ci.draw_polyline(pts, INK, 2.0, true)
	ci.draw_line(Vector2.ZERO, Vector2(ci.size.x, 0), INK, 4.0, true)


# ---------------- every frame ----------------

func _process(dt: float) -> void:
	if game == null:
		return
	dt /= maxf(0.05, Engine.time_scale)
	drop = move_toward(drop, DROP if _tag != null else 0.0, dt * (9999.0 if Settings.reduce_motion() else 420.0))
	visible = not (game.game_over or game.collapse or game.intro_active)
	if _tag == null or game.paused:
		return
	if _kind == "reward" and queue.showing == "drawn":
		var at: int = clampi(int((queue.total() - queue.left) / queue.DRAWN_TIME), 0, queue.prizes.size() - 1)
		if at != _shown:
			_turn(at)
	if _fuse != null:
		_fuse.queue_redraw()
	if _short and queue.showing != "drawn":
		_title.text = str(ceili(queue.left))
	if _still:
		return
	t += dt
	if int(t * 8.0) % 3 != _boil:
		_boil = int(t * 8.0) % 3
		for m in _papers:
			m.set_shader_parameter("boil", float(_boil))
		for m in _minis:
			m.queue_redraw()
	if _kind == "fair":
		_tag.rotation_degrees = 0.9 * sin(t * 1.85)
		var u := fmod(t, 2.6) / 2.6
		_coin.scale.x = 1.0 if u < 0.6 else maxf(0.1, absf(cos((u - 0.6) / 0.4 * PI)))
	elif _minis.size() == 3:
		_minis[0].rotation_degrees = -20.0 - 3.5 * (1.0 - cos(t * TAU / 2.2))
		_minis[2].rotation_degrees = 20.0 + 3.5 * (1.0 - cos(t * TAU / 2.2))
	if _bump > 0.0:
		_bump = maxf(0.0, _bump - dt / 0.42)
		_tag.scale = Vector2.ONE * (1.0 + 0.07 * sin(_bump * PI))
