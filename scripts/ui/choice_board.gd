extends "res://scripts/ui/poster.gd"
## The choice of a spell upgrade or a relic as a poster (creator, 2026-12-22: "é o bastante, aprovo esta", about the screen at rest), in the
## language of the results: the god on a night sheet, the cards torn papers under the title, each with a printed emblem.
##
## game_3d adds it to the HUD, calls setup(game, data) with spells() or relics(), and waits for `closed`. On `closed` the run may go on: the
## sheet is already gone, and the board frees itself after its last sparks.
##
## It interrupts a run, so it must not startle ("não devia assustar o jogador durante o jogo", creator, 2026-12-23): the board darkens, the
## sheet is laid over it slowly, and nothing slams, shakes or flashes before the pick. A finger that is still playing changes nothing until
## the sheet is down; from then on a tap hurries the show, it never cuts to the end.
##
## The ink is the lock: the emblems land as a sepia print and their colour floods in before a card can be taken, so a finger that was busy
## on the board does not choose by accident. The finger may slide off a card to change its mind.

signal closed(id: String)

enum {ENTER, IDLE, LEAVE, GONE}

const BACK := preload("res://scripts/fx/choice_back.gdshader")
const MEDAL := preload("res://scripts/fx/choice_medal.gdshader")
const RARITY_INK := {"common": Color("c79a5b"), "rare": Color("2f78b8"), "legendary": Color("e8a22c")}
const CURSED_INK := Color("a8281f")
const CURSED_PAPER := Color("4a1a1c")
const RELIC_DISC := Color("14202e")
const TERRACOTTA := Color("a8431f")
const UNBLEACHED := Color("dcae62")              # the white of the linen would flood the sheet in grey
const GOLD_PAPER := Color("f5bf64")
const CARD := Vector2(212, 520)
const CARD_4 := Vector2(164, 520)                # the "Spell Level" of the fair shows all the spells
const CURSED := Vector2(668, 122)
const CARDS_Y := 860.0
const CURSED_AT := Vector2(360, 1200)
const STAGE := Vector2(360, 850)                 # where the chosen card is stamped
const NOTES := [1.0, 1.3348, 1.4983, 1.7818]     # each card has its note, the cursed one a fourth below the first
const CURSED_NOTE := 0.7492
const DUSK := 0.45                               # s: the board darkens
const LAY_AT := 0.20                             # the sheet is laid down in LAY s
const LAY := 0.75
const FACE := 0.62
const LAND := 1.10                               # the first card is laid on the sheet, the others 0.12 apart
const INK_AT := 1.22
const INK := 0.40
const STAMP := 0.36                              # s after the pick
const FLY := 0.95
const FLIGHT := 0.30
const REVEAL := 0.46                             # the sheet goes away and shows the run again, before it goes on

var phase := ENTER
var cards: Array = []                            # {id, node, medal, rect, note, at}
var chosen := -1
var _ink := 0.0
var _landed := false
var _down := -1
var _since := 0.0                                # s since the pick
var _boil := 0
var _halos: Array = []                           # {tr, tex: [3]}: the crayon contours of the portraits
var _emblems: Array = []
var _glint_in := 1.6
var _glint_i := 0
var _behind := BackBufferCopy.new()
var _sheet: ColorRect
var _ask: Label                                  # "choose one": it goes when one was chosen
var _face: Control
var _proud: Control


# ---------------- what the screen shows ----------------

## {kind, god, mood, title, sub, cards: [{id, name, change, won, text, col, cursed, icon}]}
##   change   the line under the name: "NV.1 → NV.2", or the rarity of a relic
##   won      what is stamped on it when it is taken
##   icon     draws the emblem: (ci, centre, width, boil)
## game_3d adds `home`: (id) -> where the card goes in the end, on the HUD (global).
static func spells(game, ids: Array, title := "", sub := "") -> Dictionary:
	var out := []
	for sid: String in ids:
		var lv: int = game.spells.get_level(sid)
		out.append({"id": sid, "name": Data.spell_name(sid), "change": game.tr("SPELL_LVL") % lv + " → " + game.tr("SPELL_LVL") % (lv + 1),
			"won": game.tr("SPELL_LVL") % (lv + 1), "text": _plain(game.tr("SPELL_NEXT_%s_%d" % [sid, lv + 1])),
			"col": game._sym_color(int(Data.spell_def(sid).symbol)), "cursed": false,
			"icon": func(ci: Control, c: Vector2, w: float, boil: int) -> void: game._draw_spell_emblem(ci, c, sid, w, CREAM, boil)})
	return {"kind": "spell", "god": game.god_id, "mood": "magia",
		"title": title if title != "" else StoneUi.sentence(game.tr("SPELL_UPGRADE_TITLE")),
		"sub": sub if sub != "" else game.tr("SPELL_UPGRADE_SUB") % Achievements.group_digits(Data.SPELL_UPGRADE_SCORE_STEP), "cards": out}


static func relics(game, offer: Array) -> Dictionary:
	var out := []
	for id: String in offer:
		var r: Dictionary = Data.relic(id)
		var cursed := bool(r.get("cursed", false))
		out.append({"id": id, "name": Data.relic_name(id), "change": Data.rarity_name(r.rarity), "won": game.tr("RELIC_ACQUIRED"),
			"text": Data.relic_desc(id), "col": CURSED_INK if cursed else RARITY_INK.get(r.rarity, RARITY_INK.common), "cursed": cursed,
			"icon": func(ci: Control, c: Vector2, w: float, _boil: int) -> void:
				if Art.relic_badge(id) == null:
					ci.draw_circle(c, w * 0.5, RELIC_DISC, true, -1.0, true)   # the badges bring their own
				Art.draw_relic_icon(ci, c, w / 3.1, id)})
	out = out.filter(func(c): return not c.cursed) + out.filter(func(c): return c.cursed)
	return {"kind": "relic", "god": game.god_id, "mood": "vantagem", "title": StoneUi.sentence(game.tr("RELIC_PICK_TITLE") % game._roman(game.phase)),
		"sub": game.tr("RELIC_PICK_SUB"), "cards": out}


## Some texts repeat the level the card already shows ("Nv.2: escolha 2 blocos."): the prefix goes.
static func _plain(s: String) -> String:
	s = RegEx.create_from_string("^(Nv|Lv)\\.\\d:\\s*").sub(s, "")
	return s.substr(0, 1).to_upper() + s.substr(1)


# ---------------- entrance ----------------

func setup(p_game, data: Dictionary) -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	RenderingServer.canvas_item_set_draw_index(get_canvas_item(), 1 << 10)   # Godot sorts a new layer only a frame later: the HUD would show over it
	_rng.seed = 7                                # the tears of the papers are part of the approved picture
	_behind.copy_mode = BackBufferCopy.COPY_MODE_VIEWPORT
	add_child(_behind)                           # the sheet shows what is under it, the fair included
	_sheet = _start(p_game, data, BACK, {}, LAY_AT, LAY, Tween.EASE_IN_OUT)
	_go(_put.bind(_back, "dusk"), 0.0, 1.0, 0.0, DUSK, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	_sheet.mouse_filter = MOUSE_FILTER_STOP
	_sheet.gui_input.connect(_on_input)
	_at(LAY_AT, _snd.bind("choice_open"))
	_face = _portrait(d.god, d.mood, Vector2(360, 432), 0.86)
	if _face != null:
		_go(func(v: float) -> void:
			_face.modulate.a = minf(1.0, v * 1.6)
			_face.scale = Vector2.ONE * lerpf(1.06, 1.0, v), 0.0, 1.0, FACE, 0.40)
		_at(FACE + 0.06, _snd.bind("choice_god"))
	_ribbon(Vector2(360, 444), RIBBON.get(d.god, RIBBON.ra), 52, FACE + 0.12, "choice_title")
	_ask = _shadow(_label(d.sub, 27, "body", CREAM, Vector2(360, 518), 640, null, 29))
	_go(_fade.bind(_ask), 0.0, 1.0, FACE + 0.24, 0.2)
	var plain: Array = d.cards.filter(func(c): return not c.cursed)
	for i in plain.size():
		_build_card(plain[i], i, plain.size())
	for c in d.cards.slice(plain.size()):
		_build_cursed(c)
	_proud = _portrait(d.god, "vitoria", Vector2(360, 432), 0.86)
	if _proud != null:
		_proud.visible = false
		_world.move_child(_proud, _face.get_index() + 1 if _face != null else 0)
	for box in [_face, _proud]:
		if box != null:
			var base := REACT % [d.god, d.mood if box == _face else "vitoria"]
			_halos.append({"tr": box.get_child(2), "tex": range(3).map(func(b): return load(base.replace(".png", "_halo_%d.png" % b)))})
	_paint(0.0)
	_at(_end, func() -> void:
		_landed = true
		_mute = false, true)
	if _still:
		finish()
		_go(_fade.bind(self), 0.0, 1.0, 0.0, 0.35, Tween.TRANS_SINE, Tween.EASE_IN_OUT)


func _build_card(card: Dictionary, i: int, n: int) -> void:
	var small := n > 3
	var sz := CARD_4 if small else CARD
	var c := Vector2(360.0 + (i - (n - 1) * 0.5) * (174.0 if small else 228.0), CARDS_Y)
	var box := _paper(c, sz, 0.0, PAPER_COL)
	var o := box.size * 0.5
	var medal := _medal(card, o + Vector2(0, -160), 52.0 if small else 62.0, box)
	var w := sz.x - 20.0
	_text(card.name, 27 if small else 30, "serif", SEPIA, Rect2(o + Vector2(-w * 0.5, -70), Vector2(w, 74)), box, VERTICAL_ALIGNMENT_CENTER)
	_label(card.change, 30, "num", TERRACOTTA, o + Vector2(0, 30), w - 2.0, box)
	_text(card.text, 22 if small else 24, "body", SEPIA, Rect2(o + Vector2(-w * 0.5 + 2.0, 60), Vector2(w - 4.0, 180)), box)
	_lay(card, box, medal, Rect2(c - sz * 0.5, sz), LAND + 0.12 * i, NOTES[i], "choice_card_%d" % mini(i + 1, 3), NOTES[3] / NOTES[2] if i > 2 else 1.0)


## The cursed relic: a wide dark paper under the others.
func _build_cursed(card: Dictionary) -> void:
	var box := _paper(CURSED_AT, CURSED, 0.0, CURSED_PAPER, {"ghost_col": Color("e0603a")})
	var o := box.size * 0.5
	var medal := _medal(card, o + Vector2(-272, 0), 42.0, box)
	var name_ := _label(card.name, 29, "serif", CREAM, o + Vector2(-22, -34), 340, box, 34)
	name_.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	var kind_ := _label(card.change, 26, "num", Color("ff9a6b"), o + Vector2(236, -34), 164, box, 32)
	kind_.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_text(card.text, 23, "body", CREAM, Rect2(o + Vector2(-192, -13), Vector2(510, 66)), box, VERTICAL_ALIGNMENT_CENTER, HORIZONTAL_ALIGNMENT_LEFT)
	_lay(card, box, medal, Rect2(CURSED_AT - CURSED * 0.5, CURSED), LAND + 0.40, CURSED_NOTE, "choice_curse", 1.0)


## A card is laid on the sheet at `at` and its emblem printed on it 0.07 s later, in sepia: the ink comes after.
func _lay(card: Dictionary, box: Control, medal: Control, rect: Rect2, at: float, note: float, sound: String, pitch: float) -> void:
	cards.append({"id": card.id, "node": box, "medal": medal, "rect": rect, "note": note, "at": box.position})
	var lean: float = [-3.0, 2.4, 3.4, -2.4][(cards.size() - 1) % 4] * (0.3 if card.cursed else 1.0)
	_go(func(v: float) -> void:
		box.modulate.a = v
		box.scale = Vector2.ONE * lerpf(1.10, 1.0, v)
		box.rotation_degrees = lean * (1.0 - v)
		box.material.set_shader_parameter("lift", 1.0 - v), 0.0, 1.0, at - 0.26, 0.28, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	_go(func(v: float) -> void: medal.scale = Vector2.ONE * lerpf(1.25, 1.0, v), 0.0, 1.0, at - 0.05, 0.12, Tween.TRANS_QUAD, Tween.EASE_IN)
	_go(_fade.bind(medal), 0.0, 1.0, at - 0.05, 0.10)
	_at(at, func() -> void:
		_snd(sound, pitch)
		_scraps(Rect2(rect.position + Vector2(rect.size.x * 0.1, rect.size.y - 14.0), Vector2(rect.size.x * 0.8, 10.0)), 5, [CURSED_PAPER if card.cursed else PAPER_COL, card.col]))


## The emblem of a card as a cut-out sticker of radius `r`: spells get their glyph in cream on their own ink, relics their icon.
func _medal(card: Dictionary, c: Vector2, r: float, parent: Control) -> Control:
	var full := Vector2.ONE * (r * 2.0 + 72.0)
	var q := _quad(Rect2(c - full * 0.5, full), _mat(MEDAL, {"size": full.x, "radius": r, "col": card.col, "grain_tex": GRAIN, "hatch_tex": HATCH, "seed": _rng.randf() * 7.0}), parent)
	var emblem := DrawBox.new(func(ci: Control) -> void: card.icon.call(ci, full * 0.5, r * (1.36 if d.kind == "spell" else 1.64), _boil), full)
	q.add_child(emblem)
	_emblems.append(emblem)
	return q


## Wrapped text inside `r`: the player's text size, shrunk until it fits.
func _text(text: String, sz: int, font: String, col: Color, r: Rect2, parent: Control, valign := VERTICAL_ALIGNMENT_TOP, align := HORIZONTAL_ALIGNMENT_CENTER) -> void:
	const GAP := -2
	text = RegEx.create_from_string("(\\d) (?=s\\b)").sub(text, "$1\u00a0", true)   # "5 s" stays in one line
	var f: Font = _serif if font == "serif" else Ui.font(font)
	var s: int = Ui.fs(sz)
	while s > 19 and not fits(f, text, s, r.size, GAP):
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


# ---------------- at rest ----------------

func _process(dt: float) -> void:
	super(dt)
	dt /= maxf(0.05, Engine.time_scale)
	if phase == ENTER and (_landed or t >= INK_AT):
		if _ink < 1.0:
			_paint(minf(1.0, _ink + dt / INK))
		elif _landed:
			phase = IDLE
	if phase == LEAVE:
		_since += dt
	if _still:
		return
	_back.set_shader_parameter("bottom", get_viewport_rect().size.y - get_global_transform_with_canvas().origin.y)
	if int(t * 8.0) % 3 != _boil:
		_boil = int(t * 8.0) % 3
		for h in _halos:
			h.tr.texture = h.tex[_boil]
		for e in _emblems:
			e.queue_redraw()
	if phase == IDLE and _down < 0:
		_glint_in -= dt
		if _glint_in <= 0.0:
			_glint_in = 1.7
			_shine(_glint_i % cards.size())
			_glint_i += 1


func _paint(v: float) -> void:
	_ink = v
	for c in cards:
		c.medal.material.set_shader_parameter("ink", v)


func _shine(i: int) -> void:
	var m: ShaderMaterial = cards[i].medal.material
	create_tween().tween_method(_put.bind(m, "glint"), -0.2, 1.2, 0.7).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)


func can_pick() -> bool:
	return phase == IDLE


func _card_at(p: Vector2) -> int:
	for i in cards.size():
		if cards[i].rect.has_point(p):
			return i
	return -1


func _on_input(e: InputEvent) -> void:
	if e is InputEventMouseMotion and _down >= 0:
		if _card_at(e.position + _sheet.position) != _down:
			_let_go()
	elif e is InputEventMouseButton and e.button_index == MOUSE_BUTTON_LEFT:
		if not e.pressed:
			if _down >= 0:
				choose(_down)
		elif phase == ENTER and t >= LAY_AT + LAY or phase == LEAVE and _since > STAMP + 0.1:
			_hurry()
		elif phase == IDLE:
			_down = _card_at(e.position + _sheet.position)
			if _down >= 0:
				_snd("choice_touch", cards[_down].note)
				_raise(_down, 1.0, 0.10)


## The rest of the show runs four times faster, without its sounds.
func _hurry() -> void:
	_mute = true
	for a in _anims:
		if a.tw.is_valid():
			a.tw.set_speed_scale(4.0)


func _let_go() -> void:
	_snd("choice_back", cards[_down].note)
	_raise(_down, 0.0, 0.16)
	_down = -1


## A card under the finger comes off the sheet a little (k 1), or lies down again (k 0).
func _raise(i: int, k: float, dur: float) -> void:
	if _still:
		return
	var c: Dictionary = cards[i]
	var from: float = c.get("k", 0.0)
	if c.has("tw"):
		c.tw.kill()
	c.tw = create_tween()
	c.tw.tween_method(func(v: float) -> void:
		c.k = v
		c.node.scale = Vector2.ONE * (1.0 + 0.05 * v)
		c.node.position = c.at + Vector2(0, -10.0 * v)
		c.node.rotation_degrees = -1.2 * v
		c.node.material.set_shader_parameter("lift", v), from, k, dur).set_trans(Tween.TRANS_BACK if k > 0.0 else Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)


# ---------------- the choice ----------------

func choose(i: int) -> void:
	if phase != IDLE or i < 0 or i >= cards.size():
		return
	phase = LEAVE
	chosen = i
	_down = -1
	_mute = false
	_anims.clear()
	_late.clear()
	_end = 0.0
	game._sfx("choice_pick", cards[i].note, 0.0)
	game.duck = maxf(game.duck, 0.5)             # the music steps back
	Settings.haptic(30, 0.6)
	var card: Dictionary = d.cards[i]
	var node: Control = cards[i].node
	if cards[i].has("tw"):
		cards[i].tw.kill()
	_world.move_child(node, -1)
	var stamp := _stamp(card, node)
	if _still:
		for k in cards.size():
			if k != i:
				_go(_fade.bind(cards[k].node), 1.0, 0.25, 0.0, 0.15)
		_go(_fade.bind(self), 1.0, 0.0, 0.40, 0.30, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
		_at(0.72, _gone, true)
		return
	_go(_fade.bind(_ask), 1.0, 0.0, 0.0, 0.12)
	_flood(card.col, cards[i].rect.get_center())
	_pull(node, 1.04 if card.cursed else 1.2)
	_drop_others(i)
	_slam_stamp(stamp, cards[i].medal.material)
	_fly(node, FLY, FLY + FLIGHT)
	_at(FLY + REVEAL + 0.02, _gone, true)


func _flood(col: Color, at: Vector2) -> void:
	_back.set_shader_parameter("flood_at", at)
	_back.set_shader_parameter("flood_col", col if col.s > 0.2 else col.lerp(UNBLEACHED, 0.75))
	_go(_put.bind(_back, "flood"), 0.0, 1.0, 0.0, 0.55, Tween.TRANS_QUAD)
	_go(_put.bind(_back, "spin"), 0.0, 2.6, STAMP, 0.95, Tween.TRANS_QUART)


## The card comes off the sheet and goes to the middle.
func _pull(node: Control, k: float) -> void:
	var from := node.position
	var s0: float = node.scale.x
	var r0 := node.rotation_degrees
	var to := STAGE - node.size * 0.5
	_go(func(v: float) -> void:
		node.position = from.lerp(to, v)
		node.scale = Vector2.ONE * lerpf(s0, k, v)
		node.rotation_degrees = lerpf(r0, 0.0, v)
		node.material.set_shader_parameter("lift", minf(1.0, 0.4 + v)), 0.0, 1.0, 0.0, 0.32, Tween.TRANS_BACK)


## The others come unstuck, one after the other, and fall out of the screen, turning.
func _drop_others(i: int) -> void:
	var n := 0
	for k in cards.size():
		if k == i:
			continue
		var c: Dictionary = cards[k]
		var side := -1.0 if c.rect.get_center().x < cards[i].rect.get_center().x or (n % 2 == 1 and cards.size() > 3) else 1.0
		var turn := side * (14.0 if d.cards[k].cursed else _rng.randf_range(26.0, 40.0))
		var node: Control = c.node
		var from: Vector2 = c.at
		_go(func(v: float) -> void:
			node.position = from + Vector2(side * 70.0 * v, -34.0 * sin(minf(v * 4.0, 1.0) * PI) + 1050.0 * v * v)
			node.rotation_degrees = turn * v
			node.material.set_shader_parameter("lift", minf(1.0, v * 4.0)), 0.0, 1.0, 0.04 + 0.05 * n, 0.44, Tween.TRANS_LINEAR)
		n += 1
	if n > 0:
		_at(0.04, _snd.bind("choice_away"))


## What was won, on a gold ribbon across the foot of the card.
func _stamp(card: Dictionary, node: Control) -> Control:
	var o := node.size * 0.5
	var short: bool = d.kind == "spell"
	var sz := Vector2(230, 86) if short else Vector2(296, 58)
	var rb := _paper(o + (Vector2(170, 82) if card.cursed else Vector2(0, 262 if short else 270)), sz, -6.0 if short else -4.0, GOLD_PAPER, {"notch": 20.0 if short else 15.0}, node)
	_label(card.won, 62 if short else 33, "num", SEPIA, rb.size * 0.5 + Vector2(0, -2), sz.x - (64.0 if short else 44.0), rb, 68 if short else 40)
	return rb


func _slam_stamp(rb: Control, medal: ShaderMaterial) -> void:
	_go(func(v: float) -> void:
		rb.modulate.a = clampf(v * 4.0, 0.0, 1.0)
		rb.scale = Vector2.ONE * lerpf(2.3, 1.0, v), 0.0, 1.0, STAMP - 0.11, 0.11, Tween.TRANS_QUART, Tween.EASE_IN)
	_go(func(v: float) -> void: medal.set_shader_parameter("flash", (v if v < 1.0 else 0.0) * Settings.flash_scale()), 1.0, 0.0, STAMP, 0.30, Tween.TRANS_QUAD)
	_go(_put.bind(medal, "glint"), -0.2, 1.2, STAMP + 0.12, 0.45, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	if _proud != null:
		_go(func(v: float) -> void: _proud.scale = Vector2.ONE * lerpf(1.2, 1.0, v), 0.0, 1.0, STAMP, 0.38, Tween.TRANS_BACK)
	_at(STAMP, func() -> void:
		if _proud != null:
			_proud.visible = true
			if _face != null:
				_face.visible = false
		_snd("choice_level")
		game.duck = maxf(game.duck, 0.5)
		_hit(0.8)
		var at: Vector2 = get_global_transform().affine_inverse() * (rb.get_global_transform() * (rb.size * 0.5))
		_burst(at, 40, 620.0)
		for i in 14:                             # away from the ribbon: no scrap crosses what it says
			var way := Vector2.from_angle(_rng.randf_range(-0.3, PI + 0.3))
			_grain(at + way * rb.size * 0.55, way * _rng.randf_range(90.0, 320.0), _rng.randf_range(0.5, 1.0), _rng.randf_range(3.0, 7.0), [GOLD_PAPER, PAPER_COL][i % 2], 760.0, 0.8, 2))


## The card shrinks into its place on the HUD while the sheet goes away from the foot up and takes the god and the title with it.
func _fly(node: Control, from_t: float, to_t: float) -> void:
	var home: Vector2 = d.home.call(cards[chosen].id) - global_position
	var start := {}
	_go(func(v: float) -> void:
		if v <= 0.0:
			return
		if start.is_empty():
			start.p = node.position + node.size * 0.5
			start.k = node.scale.x
		var p: Vector2 = start.p
		var top := p.lerp(home, 0.45) + Vector2(0, -150)
		node.position = p.bezier_interpolate(p.lerp(top, 0.7), top, home, v) - node.size * 0.5
		node.scale = Vector2.ONE * lerpf(start.k, 0.10, v)
		node.rotation_degrees = signf(home.x - p.x - 1.0) * 18.0 * sin(v * PI)
		if v < 1.0:
			_grain(node.position + node.size * 0.5, Vector2(_rng.randf_range(-60, 60), _rng.randf_range(-60, 60)), 0.35, _rng.randf_range(2.0, 4.0), SPARKS[_rng.randi() % 3], 200.0, 1.0),
		0.0, 1.0, from_t, to_t - from_t, Tween.TRANS_QUAD, Tween.EASE_IN)
	_go(_put.bind(_back, "lift"), 0.0, 1.0, from_t, REVEAL, Tween.TRANS_SINE, Tween.EASE_IN_OUT)
	for q in _world.get_children():
		if q != node and q.position.y + q.size.y * 0.5 < 600.0:
			var y: float = q.position.y
			_go(func(v: float) -> void: q.position.y = y - 760.0 * v, 0.0, 1.0, from_t + 0.02, REVEAL - 0.08, Tween.TRANS_CUBIC, Tween.EASE_IN)
	_at(from_t, _snd.bind("choice_close"))
	_go(_fade.bind(node), 1.0, 0.0, to_t, 0.08)
	_at(to_t, func() -> void: _burst(home, 22, 330.0))


func _gone() -> void:
	if phase == GONE:
		return
	phase = GONE
	_behind.hide()
	_sheet.hide()
	_world.hide()
	get_tree().create_timer(0.9, true, false, true).timeout.connect(queue_free)
	closed.emit(cards[chosen].id)
