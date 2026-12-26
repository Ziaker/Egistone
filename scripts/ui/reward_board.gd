extends "res://scripts/ui/poster.gd"
## Every reward that waits, on one sheet (creator, 2026-12-26: "a ideia é que o jogador consiga pegar todos acumulos de recompensa em uma
## tela só"; decisions.md §60): one row of cards for each, in the language of choice_board.gd. The player opens it from the ribbon.
##
## A choice can be changed until "Back to the game"; with a single reward the pick is the way out. More rows than the sheet holds scroll
## under the finger. The rules (what a card may still give, what is applied) are in scripts/modes/reward_queue.gd.

signal closed()

enum {ENTER, IDLE, LEAVE, GONE}

const BACK := preload("res://scripts/fx/choice_back.gdshader")
const ChoiceBoard := preload("res://scripts/ui/choice_board.gd")
const TERRACOTTA := Color("a8431f")
const GOLD_PAPER := Color("f5bf64")
const CURSED_PAPER := Color("4a1a1c")
const TEAL := Color("1f7f78")
const SLEEP := Color("1c3b4a")
const COL_X := [134.0, 360.0, 586.0]
const CARD_W := 212.0
const HEAD := 38.0                         # the line that says where the reward comes from
const CURSE_H := 66.0
const FOOT_Y := 1172.0                     # the rows end here, the button is below
const GO := Rect2(150, 1186, 420, 72)
const LEAST := 176.0                       # the lowest card that still reads: past that the rows scroll
const LOOKS := [                           # by number of rows: portrait, its foot, title, first row, tallest card, emblem
	{"por": 0.86, "foot": 432.0, "title": 444.0, "w": 600.0, "size": 52, "y": 520.0, "h": 470.0, "r": 62.0, "gap": 0.0, "name": 30, "chg": 30, "text": 24},
	{"por": 0.56, "foot": 262.0, "title": 274.0, "w": 560.0, "size": 44, "y": 340.0, "h": 290.0, "r": 42.0, "gap": 44.0, "name": 26, "chg": 24, "text": 21},
	{"por": 0.42, "foot": 196.0, "title": 208.0, "w": 460.0, "size": 36, "y": 258.0, "h": 206.0, "r": 27.0, "gap": 14.0, "name": 22, "chg": 20, "text": 19}]

var queue
var picks: Array = []
var phase := ENTER
var rows: Array = []                       # [{cards: [...]}], a card: {id, box, body, gold, medal, rect, sel, lv, tag}
var _look: Dictionary
var _list: Control                         # the rows; it moves when they do not fit
var _clip: Control
var _reach := 0.0                          # how far it can scroll
var _scroll := 0.0
var _press := Vector2.ZERO
var _from := 0.0
var _hold := Vector2i(-1, -1)              # the card under the finger (row, card)
var _go_down := false
var _drag := false
var _go_mat: ShaderMaterial
var _go_box: Control
var _go_label: Label
var _face: Control
var _proud: Control
var _behind := BackBufferCopy.new()
var _sheet: ColorRect


func setup(p_game, p_queue) -> void:
	queue = p_queue
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	RenderingServer.canvas_item_set_draw_index(get_canvas_item(), 1 << 10)
	_rng.seed = 7
	_behind.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(_behind)
	var n: int = queue.items.size()
	picks.resize(n)
	picks.fill("")
	_look = LOOKS[clampi(n, 1, 3) - 1]
	var title: String = p_game.tr("REWARD_TITLE_ONE") if n == 1 else p_game.tr("REWARD_TITLE_MANY") % n
	_sheet = _start(p_game, {"god": p_game.god_id, "title": title, "kind": "relic"}, BACK, {}, 0.05, 0.50, Tween.EASE_IN_OUT)
	_go(_put.bind(_back, "dusk"), 0.0, 1.0, 0.0, 0.25, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	_sheet.mouse_filter = MOUSE_FILTER_STOP
	_sheet.gui_input.connect(_on_input)
	_at(0.05, _snd.bind("choice_open"))
	_build_rows(n)
	_build_head()
	_build_go()
	_at(_end, func() -> void:
		if phase == ENTER:
			phase = IDLE, true)
	if _still:
		finish()
		_go(_fade.bind(self), 0.0, 1.0, 0.0, 0.30, Tween.TRANS_SINE, Tween.EASE_IN_OUT)


# ---------------- what is on the sheet ----------------

func _build_head() -> void:
	var foot := Vector2(360, _look.foot)
	_face = _portrait(d.god, "vantagem", foot, _look.por)
	_proud = _portrait(d.god, "vitoria", foot, _look.por)
	if _proud != null:
		_proud.visible = false
	if _face != null:
		_go(func(v: float) -> void:
			_face.modulate.a = minf(1.0, v * 1.6)
			_face.scale = Vector2.ONE * lerpf(1.06, 1.0, v), 0.0, 1.0, 0.30, 0.30)
	var h: float = 84.0 * clampf(_look.w / 600.0, 0.78, 1.0)
	var rb := _paper(Vector2(360, _look.title), Vector2(_look.w, h), -2.0, RIBBON.get(d.god, RIBBON.ra), {"notch": 26.0, "ghost_col": Color("e9a06a")})
	var l := _shadow(_label(d.title, _look.size, "serif", CREAM, rb.size * 0.5 + Vector2(0, -3), _look.w - 90.0, rb, int(_look.size * 1.2)))
	_go(_put.bind(rb.material, "open"), 0.0, 1.0, 0.36, 0.24)
	_go(_fade.bind(l), 0.0, 1.0, 0.44, 0.14)
	_at(0.36, _snd.bind("choice_title"))


func _build_rows(n: int) -> void:
	_clip = Control.new()
	_clip.mouse_filter = MOUSE_FILTER_IGNORE
	_world.add_child(_clip)
	_list = Control.new()
	_list.mouse_filter = MOUSE_FILTER_IGNORE
	_clip.add_child(_list)
	var cursed := 0
	for it in queue.items:
		cursed += 1 if String(it.cursed) != "" else 0
	var room: float = FOOT_Y - _look.y - n * (HEAD + _look.gap) - cursed * (CURSE_H + 8.0)
	var h := clampf(room / n, LEAST, _look.h)
	var y: float = _look.y
	for i in n:
		y = _build_row(i, y, h) + float(_look.gap)
	_reach = maxf(0.0, y - float(_look.gap) - FOOT_Y)
	if _reach > 0.0:                       # only then: the clip would cut the shadows of the papers
		_clip.clip_contents = true
		_clip.position = Vector2(-BLEED, _look.y - 14.0)
		_clip.size = Vector2(720 + BLEED * 2.0, FOOT_Y - _look.y + 20.0)
		_list.position = -_clip.position


func _build_row(i: int, y: float, h: float) -> float:
	var it: Dictionary = queue.items[i]
	var said: String = tr("REWARD_ROW_SPELL") % Achievements.group_digits(int(it.n)) if it.kind == "spell" else tr("REWARD_ROW_RELIC") % game._roman(int(it.n))
	var line := _shadow(_label(said, 25, "serif", GOLD, Vector2(360, y + 15), 656, _list, 29), 2)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var at := 0.42 + 0.10 * i
	_go(_fade.bind(line), 0.0, 1.0, at, 0.15)
	var row := {"line": line, "cards": []}
	rows.append(row)
	var ids: Array = it.ids
	for k in ids.size():
		var x: float = 360.0 + (k - (ids.size() - 1) * 0.5) * 226.0
		var c := Vector2(x, y + HEAD + h * 0.5)
		_add_card(i, String(it.kind), String(ids[k]), Rect2(c - Vector2(CARD_W, h) * 0.5, Vector2(CARD_W, h)), false, at + 0.05 * k)
	y += HEAD + h
	if String(it.cursed) != "":
		_add_card(i, "relic", String(it.cursed), Rect2(26, y + 8, 668, CURSE_H), true, at + 0.18)
		y += CURSE_H + 8.0
	return y


func _add_card(row: int, kind: String, id: String, r: Rect2, cursed: bool, at: float) -> void:
	var gold := _paper(r.get_center(), r.size + Vector2(14, 14), 0.0, GOLD_PAPER, {"cast": 0.0, "ghost": 0.0}, _list)
	gold.modulate.a = 0.0
	var box := _paper(r.get_center(), r.size, 0.0, CURSED_PAPER if cursed else PAPER_COL, {"ghost_col": Color("e0603a")} if cursed else {}, _list)
	var c := {"row": row, "kind": kind, "id": id, "box": box, "gold": gold, "rect": r, "cursed": cursed, "sel": false, "lv": -1, "body": null, "tag": null, "k": 0.0, "at": box.position, "lean": _rng.randf_range(-1.6, 1.6)}
	rows[row].cards.append(c)
	_fill(c)
	_go(func(v: float) -> void:
		box.modulate.a = v
		box.scale = Vector2.ONE * lerpf(1.10, 1.0, v), 0.0, 1.0, at, 0.24, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	if not cursed:
		_at(at + 0.2, _snd.bind("choice_card_%d" % mini(rows[row].cards.size(), 3), 1.0 + 0.06 * row, -3.0))


## Prints a card: a spell card is printed again when another row takes the same spell, with the level it would give then.
func _fill(c: Dictionary) -> void:
	var lv := 0
	var card: Dictionary
	if c.kind == "spell":
		var def: Dictionary = Data.spell_def(c.id)
		lv = mini(queue.spell_level(c.row, c.id, picks), int(def.max_level) - 1)
		if lv == c.lv:
			return
		card = ChoiceBoard.spells(game, [c.id]).cards[0]
		card.change = tr("SPELL_LVL") % lv + " → " + tr("SPELL_LVL") % (lv + 1)
		card.won = tr("SPELL_LVL") % (lv + 1)
		card.text = ChoiceBoard._plain(tr("SPELL_NEXT_%s_%d" % [c.id, lv + 1]))
	else:
		if c.lv == 0:
			return
		card = ChoiceBoard.relics(game, [c.id]).cards[0]
		card.won = tr("REWARD_TAKEN")
	c.lv = lv
	if c.body != null:
		c.body.queue_free()
	var box: Control = c.box
	var body := Control.new()
	body.size = box.size
	body.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(body)
	c.body = body
	d.kind = c.kind
	var o := box.size * 0.5
	var sz: Vector2 = c.rect.size
	if c.cursed:
		_medal(card, o + Vector2(-294, 0), 23.0, body)
		var name_ := _label(card.name, 23, "serif", CREAM, o + Vector2(-60, -15), 380, body, 26)
		name_.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		var chg := _label(card.change, 21, "num", Color("ff9a6b"), o + Vector2(228, -15), 180, body, 24)
		chg.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		_text(card.text, 19, "body", CREAM, Rect2(o + Vector2(-250, -4), Vector2(568, 36)), body, VERTICAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_LEFT, 14)
	else:
		var r: float = _look.r
		var top := o.y - sz.y * 0.5
		var w := sz.x - 18.0
		var my := top + r + (30.0 if _look.gap == 0.0 else 16.0)
		_medal(card, Vector2(o.x, my), r, body)
		var y := my + r + (18.0 if _look.gap == 0.0 else 8.0)
		var nh: float = _look.name * (2.5 if _look.gap == 0.0 else 2.15 if _look.h > 250.0 else 1.35)
		_text(card.name, _look.name, "serif", SEPIA, Rect2(o.x - w * 0.5, y, w, nh), body, VERTICAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_CENTER, 15)
		y += nh + _look.chg * 0.55
		_label(card.change, _look.chg, "num", TERRACOTTA, Vector2(o.x, y), w, body, int(_look.chg * 1.15))
		y += _look.chg * 0.62
		_text(card.text, _look.text, "body", SEPIA, Rect2(o.x - w * 0.5, y, w, top + sz.y - 8.0 - y), body, VERTICAL_ALIGNMENT_TOP, HORIZONTAL_ALIGNMENT_CENTER, 14)
	var tag := _paper(Vector2(o.x + sz.x * 0.5 - (74.0 if c.cursed else 50.0), o.y - sz.y * 0.5 + (2.0 if c.cursed else 16.0)), Vector2(112, 34), 5.0, GOLD_PAPER, {"cast": 0.3, "ghost": 0.0}, body)
	_label(card.won, 23, "num", SEPIA, tag.size * 0.5, 100, tag, 26)
	tag.scale = Vector2.ONE if c.sel else Vector2.ZERO
	c.tag = tag


func _build_go() -> void:
	_go_box = _paper(GO.get_center(), GO.size, 0.0, SLEEP, {"ghost": 0.0})
	_go_mat = _go_box.material
	_go_label = _label("", 29, "serif", CREAM, _go_box.size * 0.5, GO.size.x - 40.0, _go_box, 33)
	_go(_fade.bind(_go_box), 0.0, 1.0, 0.55, 0.2)
	_ask()


## What the button says: how many are still to be picked, then the way back.
func _ask() -> void:
	var n := 0
	for i in picks.size():
		n += 1 if picks[i] == "" and queue.row_open(i, picks) else 0
	var ready := n == 0
	var many := picks.size() > 1
	_go_label.text = tr("REWARD_BACK") if ready else tr("REWARD_LEFT") % n if n < picks.size() else tr("REWARD_PICK_EACH" if many else "REWARD_PICK_ONE")
	_go_label.add_theme_font_size_override("font_size", mini(Ui.fs(29), 33))
	StoneUi.fit(_go_label, GO.size.x - 40.0)
	_go_label.modulate = Color.WHITE if ready else Color(1, 1, 1, 0.72)
	_go_mat.set_shader_parameter("col", TEAL if ready else SLEEP)


# ---------------- the finger ----------------

func can_pick() -> bool:
	return phase == IDLE


func complete() -> bool:
	for i in picks.size():
		if picks[i] == "" and queue.row_open(i, picks):
			return false
	return true


func _card_at(p: Vector2) -> Vector2i:
	if _reach > 0.0 and (p.y < _look.y - 10.0 or p.y > FOOT_Y + 6.0):
		return Vector2i(-1, -1)
	p.y += _scroll
	for i in rows.size():
		for k in rows[i].cards.size():
			if rows[i].cards[k].rect.has_point(p):
				return Vector2i(i, k)
	return Vector2i(-1, -1)


func _on_input(e: InputEvent) -> void:
	if not (e is InputEventMouse):
		return
	var p: Vector2 = e.position + _sheet.position
	if e is InputEventMouseMotion:
		if _press == Vector2.ZERO:
			return
		if not _drag and _reach > 0.0 and absf(p.y - _press.y) > 14.0:
			_drag = true
			_let_go()
		if _drag:
			_scroll_to(_from + _press.y - p.y)
		elif _hold.x >= 0 and _card_at(p) != _hold:
			_let_go()
		return
	if not (e is InputEventMouseButton) or e.button_index != MOUSE_BUTTON_LEFT:
		return
	if e.pressed:
		if phase == ENTER:
			for a in _anims:
				if a.tw.is_valid():
					a.tw.set_speed_scale(4.0)
			return
		if phase != IDLE:
			return
		_press = p
		_from = _scroll
		_drag = false
		_go_down = GO.grow(8.0).has_point(p)
		_hold = Vector2i(-1, -1) if _go_down else _card_at(p)
		if _hold.x >= 0:
			_snd("choice_touch", 1.0 + 0.12 * _hold.y)
			_lift(rows[_hold.x].cards[_hold.y], 1.0)
		return
	var card := _hold
	_press = Vector2.ZERO
	_let_go()
	if phase != IDLE or _drag:
		return
	if _go_down and GO.grow(8.0).has_point(p):
		confirm()
	elif card.x >= 0:
		pick(card.x, rows[card.x].cards[card.y].id)


func _let_go() -> void:
	if _hold.x >= 0:
		_lift(rows[_hold.x].cards[_hold.y], 0.0)
	_hold = Vector2i(-1, -1)


func _scroll_to(y: float) -> void:
	_scroll = clampf(y, 0.0, _reach)
	_list.position.y = -_clip.position.y - _scroll


## A card comes off the sheet a little: under the finger, or because it was chosen.
func _lift(c: Dictionary, k: float) -> void:
	k = maxf(k, 0.8 if c.sel else 0.0)
	if _still:
		return
	if c.has("tw"):
		c.tw.kill()
	c.tw = create_tween().set_ignore_time_scale(true)
	c.tw.tween_method(func(v: float) -> void:
		c.k = v
		for n in [c.box, c.gold]:
			n.scale = Vector2.ONE * (1.0 + 0.035 * v)
			n.rotation_degrees = (0.0 if c.cursed else c.lean * 0.5) * v
		c.box.position = c.at + Vector2(0, -7.0 * v)
		c.gold.position = c.at + Vector2(-7, -7.0 - 7.0 * v)
		c.box.material.set_shader_parameter("lift", v), c.k, k, 0.20).set_trans(Tween.TRANS_BACK if k > c.k else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# ---------------- the choice ----------------

func pick(row: int, id: String) -> void:
	if phase != IDLE or row < 0 or row >= rows.size() or picks[row] == id:
		return
	if not queue.can_take(row, id, picks):
		_snd("choice_back")
		return
	picks[row] = id
	game._sfx("choice_pick", 1.0 + 0.1 * row, -4.0)
	Settings.haptic(22, 0.5)
	for i in rows.size():
		for c in rows[i].cards:
			_fill(c)
			_show_state(c, i)
	_ask()
	if rows.size() == 1:
		phase = LEAVE
		get_tree().create_timer(0.38, true, false, true).timeout.connect(_leave)


func _show_state(c: Dictionary, row: int) -> void:
	var sel: bool = picks[row] == c.id
	var off: bool = not sel and (picks[row] != "" or not queue.can_take(row, c.id, picks))
	var was: bool = c.sel
	c.sel = sel
	c.gold.modulate.a = 1.0 if sel else 0.0
	c.box.modulate = Color(0.72, 0.70, 0.74, 1.0) if off else Color.WHITE
	if sel == was:
		return
	_lift(c, 0.0)
	var to := Vector2.ONE if sel else Vector2.ZERO
	if _still:
		c.tag.scale = to
		return
	var tw := create_tween().set_ignore_time_scale(true)
	tw.tween_property(c.tag, "scale", to, 0.20).set_trans(Tween.TRANS_BACK if sel else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	if sel:
		_burst(c.box.get_global_transform() * (c.tag.position + c.tag.size * 0.5) - global_position, 14, 300.0)


func confirm() -> void:
	if phase != IDLE or not complete():
		return
	phase = LEAVE
	_leave()


## Everything chosen flies to its place at once, the rest falls, and the sheet goes away from the foot up.
func _leave() -> void:
	queue.take_all(picks)
	_anims.clear()
	_late.clear()
	_end = 0.0
	Settings.haptic(30, 0.6)
	if _still:
		_go(_fade.bind(self), 1.0, 0.0, 0.10, 0.30, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
		_at(0.42, _gone, true)
		return
	if _proud != null:
		_proud.visible = true
		if _face != null:
			_face.visible = false
		_go(func(v: float) -> void: _proud.scale = Vector2.ONE * lerpf(1.12, 1.0, v), 0.0, 1.0, 0.0, 0.34, Tween.TRANS_BACK)
	_snd("choice_level")
	_clip.clip_contents = false
	_go(_fade.bind(_go_box), 1.0, 0.0, 0.0, 0.12)
	var n := 0
	for i in rows.size():
		_go(_fade.bind(rows[i].line), 1.0, 0.0, 0.0, 0.12)
		for c in rows[i].cards:
			if c.has("tw"):
				c.tw.kill()
			c.gold.hide()
			if c.sel:
				_fly(c, 0.16 + 0.08 * i)
			else:
				_fall(c, 0.03 * n)
				n += 1
	_at(0.04, _snd.bind("choice_away"))
	_at(0.42, _snd.bind("choice_close"))
	_go(_put.bind(_back, "lift"), 0.0, 1.0, 0.42, 0.46, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	for q in _world.get_children():
		if q != _clip and q != _go_box:
			var y: float = q.position.y
			_go(func(v: float) -> void: q.position.y = y - 760.0 * v, 0.0, 1.0, 0.44, 0.36, Tween.TRANS_CUBIC, Tween.EASE_IN)
	_at(0.90 + 0.08 * maxi(0, rows.size() - 1), _gone, true)


func _fly(c: Dictionary, at: float) -> void:
	var node: Control = c.box
	_list.move_child(node, -1)
	var home: Vector2 = game._choice_home(c.id) - _list.global_position
	var p := node.position + node.size * 0.5
	var k0: float = node.scale.x
	var top := p.lerp(home, 0.45) + Vector2(0, -150)
	_go(func(v: float) -> void:
		node.position = p.bezier_interpolate(p.lerp(top, 0.7), top, home, v) - node.size * 0.5
		node.scale = Vector2.ONE * lerpf(k0, 0.10, v)
		node.rotation_degrees = signf(home.x - p.x - 1.0) * 16.0 * sin(v * PI), 0.0, 1.0, at, 0.46, Tween.TRANS_QUAD, Tween.EASE_IN)
	_go(_fade.bind(node), 1.0, 0.0, at + 0.46, 0.08)
	_at(at + 0.46, func() -> void: _burst(home + _list.global_position - global_position, 18, 320.0))


func _fall(c: Dictionary, at: float) -> void:
	var node: Control = c.box
	var from := node.position
	var side := -1.0 if c.rect.get_center().x < 360.0 else 1.0
	var turn := side * (10.0 if c.cursed else _rng.randf_range(18.0, 32.0))
	_go(func(v: float) -> void:
		node.position = from + Vector2(side * 60.0 * v, -26.0 * sin(minf(v * 4.0, 1.0) * PI) + 1150.0 * v * v)
		node.rotation_degrees = turn * v, 0.0, 1.0, at, 0.46, Tween.TRANS_LINEAR)


func _gone() -> void:
	if phase == GONE:
		return
	phase = GONE
	_behind.hide()
	_sheet.hide()
	_world.hide()
	get_tree().create_timer(0.9, true, false, true).timeout.connect(queue_free)
	closed.emit()


func _process(dt: float) -> void:
	super(dt)
	if _still:
		return
	_back.set_shader_parameter("bottom", get_viewport_rect().size.y - get_global_transform_with_canvas().origin.y)
	if int(t * 8.0) % 3 != _boil:
		_boil = int(t * 8.0) % 3
		_emblems = _emblems.filter(func(e): return is_instance_valid(e))
		for e in _emblems:
			e.queue_redraw()
	if phase == IDLE and complete():           # the way back breathes
		_go_box.scale = Vector2.ONE * (1.0 + 0.012 * sin(t * 4.8))
