extends Node
## The goal of a Journey stage, said while it is played (2026-12-22): a ribbon at the start (in the language of the banners,
## it leaves when the board starts), the words and the stone of the goal card of HUD B, and the lines of the pause sheet.
## Created by game_3d for every stage; free runs never have one.

const DrawBox := preload("res://scripts/draw_box.gd")
const LEAD := 1.25                         # s of the entrance when the ribbon comes in: the goal card has just landed
const READ := 1.25                         # s it always stays, even when the board starts at once
const STONE := Rect2(-13, -9, 50, 50)      # on the goal card: a stone set on its corner, away from the numbers
const FACE := Rect2(0.012, 0.28, 0.690, 0.712)   # the front of the stone in its albedo (all the stones share the unwrap)
const CAP_X := 44.0                        # where the caption starts beside the stone
const CAP_SIZE := 24
const NUM_SIZE := 22
const DULL := Color("9b8a84")

var game
var ribbon: Control
var shown := false
var age := 0.0
var pop := 0.0
var _count := 0


func setup(p_game) -> void:
	game = p_game


func _process(delta: float) -> void:
	if game.paused:
		return
	var real: float = delta / maxf(0.05, Engine.time_scale)
	pop = maxf(0.0, pop - real / 0.42)
	var n: int = game._goal_value()
	if n > _count and stone_of(game.stage) >= 0:
		pop = 1.0
	_count = n
	if not shown and game.event_run != null:
		shown = true   # boss day: the rules of the day take the place of the ribbon, and the card says the goal
	if not shown:
		if not game.game_over and (not game.intro_active or (game.intro_ctrl != null and game.intro_ctrl.t >= LEAD)):
			shown = true
			game._banner(ribbon_text(game.stage), "sand", -1.0)
			ribbon = game.callouts.get_child(-1)
		return
	if not is_instance_valid(ribbon):
		return
	age += real
	if age >= READ and not game.intro_active and not game.counting:
		game._banner_leave(ribbon)
		ribbon = null


# ---------------- words ----------------

static func _t(key: String) -> String:
	return String(TranslationServer.translate(key))


static func _god(st: Dictionary) -> String:
	return _t("GOD_%s_NAME" % String(st.goal.get("boss", "")).to_upper())


## The symbol the stage asks for, -1 for every other goal.
static func stone_of(st: Dictionary) -> int:
	return int(st.goal.symbol) if not st.is_empty() and String(st.goal.type) == "symbol" else -1


## What the goal card counts, in one or two words.
static func caption(st: Dictionary) -> String:
	var kind := String(st.goal.type)
	match kind:
		"symbol":
			return _t("GOAL_CAP_" + String(Data.SYMBOLS[int(st.goal.symbol)]).to_upper())
		"boss":
			return _t("GOAL_CAP_BOSS") % _god(st)
	return _t("GOAL_CAP_" + kind.to_upper())


## The goal as an order, for the ribbon.
static func ribbon_text(st: Dictionary) -> String:
	var goal: Dictionary = st.goal
	match String(goal.type):
		"score":
			return _t("GOAL_RIBBON_SCORE") % StoneUi.group(int(goal.target))
		"symbol":
			return _t("GOAL_RIBBON_SYMBOL") % [StoneUi.group(int(goal.count)), caption(st)]
		"chains":
			return _t("GOAL_RIBBON_CHAINS") % StoneUi.group(int(goal.count))
		"survive":
			return _t("GOAL_RIBBON_SURVIVE") % Journey.clock(float(goal.seconds))
		"boss":
			return _t("GOAL_RIBBON_BOSS") % _god(st)
	return Journey.goal_text(st)


# ---------------- goal card ----------------

## Fits a line of the card (its font has no old-style figures, so the measure is the drawn width).
static func fit_line(l: Label, size_max: int) -> void:
	l.add_theme_font_size_override("font_size", size_max)
	StoneUi.fit(l, l.size.x - 3.0)


func layout_card() -> void:
	var x := CAP_X if stone_of(game.stage) >= 0 else 14.0
	game.phase_cap.position = Vector2(x, 1)
	game.phase_cap.size = Vector2(162.0 - x, 32)
	game.phase_lbl.position = Vector2(14, 29)
	game.phase_lbl.size = Vector2(146, 28)


## The real face of the stone, cut out and laid on the corner of the card like the other pieces of the HUD.
func draw_stone(ci: Control) -> void:
	var sym := stone_of(game.stage)
	if sym < 0:
		return
	var k := 1.0 if Settings.reduce_motion() else 1.0 + 0.2 * sin(PI * clampf((1.0 - pop) / 0.55, 0.0, 1.0)) * signf(pop)
	var half := STONE.size * 0.5
	ci.draw_set_transform(STONE.get_center(), deg_to_rad(-5.0), Vector2.ONE * k)
	var cut := [Vector2(0.03, 0.02), Vector2(0.34, 0.0), Vector2(0.68, 0.025), Vector2(0.975, 0.0), Vector2(1.0, 0.36), Vector2(0.98, 0.7),
		Vector2(1.0, 0.98), Vector2(0.6, 1.0), Vector2(0.3, 0.975), Vector2(0.02, 1.0), Vector2(0.0, 0.62), Vector2(0.02, 0.3)]
	var pts := PackedVector2Array()
	var low := PackedVector2Array()
	var uvs := PackedVector2Array()
	for c: Vector2 in cut:
		pts.append(c * STONE.size - half)
		low.append(c * STONE.size - half + Vector2(3.0, 4.0))
		uvs.append(FACE.position + c * FACE.size)
	ci.draw_colored_polygon(low, Color(0.16, 0.06, 0.09, 0.5))
	if bool(Settings.get_value("colorblind")):
		# the same colour the stones take on the board, with the pencil sign of the symbol
		ci.draw_colored_polygon(pts, game._sym_color(sym))
		game._draw_hudb_glyph(ci, Vector2.ZERO, sym, 40.0, game.HUDB_CREAM if sym != 5 else Color("2c57a0"), game._hudb_boil())
	else:
		ci.draw_colored_polygon(pts, Color(1.12, 1.1, 1.08), uvs, load("res://assets/art/stones/stone_%s_albedo.png" % Data.SYMBOLS[sym]))
	# light on the top edge, shade on the foot: a block, not a sticker
	ci.draw_polyline(pts.slice(0, 4), Color(1.0, 0.95, 0.82, 0.75), 2.0, true)
	ci.draw_polyline(pts.slice(6, 10), Color(0.14, 0.05, 0.06, 0.5), 2.6, true)
	pts.append(pts[0])
	ci.draw_polyline(pts, game.HUDB_SEPIA, 2.0, true)
	ci.draw_set_transform(Vector2.ZERO)


# ---------------- pause ----------------

## The goal and what each star asks, between the title and the buttons of the pause sheet (`top`: where they start, 134 px).
## A star that time has already taken is dull.
func pause_lines(sheet: Control, top: float) -> void:
	var g := StoneUi.engraved(Journey.goal_text(game.stage), 27, "body")
	g.position = Vector2(30, top)
	g.size = Vector2(588, 38)
	StoneUi.fit(g, 580.0)
	g.name = "Goal"
	sheet.add_child(g)
	var conds: Array = Journey.star_texts(game.stage).filter(func(c): return String(c) != "")
	var alive := 3
	if String(game.stage.goal.type) != "survive" and float(game.stage.get("par", 0.0)) > 0.0:
		alive = Journey.stars_for(game.stage, game.run_time, 0)
	var w := 196.0
	var x0 := (648.0 - w * conds.size()) * 0.5
	for i in conds.size():
		var on: bool = i < alive
		var star := DrawBox.new(_draw_star.bind(on), Vector2(48, 48))
		star.position = Vector2(x0 + w * (i + 0.5) - 24.0, top + 39.0)
		sheet.add_child(star)
		var l := StoneUi.engraved(String(conds[i]), 23, "num")
		l.name = "Star%d" % i
		if not on:
			l.add_theme_color_override("font_color", DULL)
		l.position = Vector2(x0 + w * i, top + 88.0)
		l.size = Vector2(w, 34)
		StoneUi.fit(l, w - 12.0)
		sheet.add_child(l)


## A small star of the results (struck gold, the round red heart of the tomb ceilings); empty when it cannot be won any more.
static func _draw_star(ci: Control, on: bool) -> void:
	var c := ci.size * 0.5 + Vector2(0, 1)
	var rim := PackedVector2Array()
	for i in 10:
		var a := TAU * float(i) / 10.0 - PI * 0.5
		rim.append(c + Vector2(cos(a), sin(a)) * (21.0 if i % 2 == 0 else 11.0))
	for i in 10:
		var p := rim[i]
		var q := rim[(i + 1) % 10]
		var lit := clampf(((p + q) * 0.5 - c).normalized().dot(Vector2(-0.55, -0.835)) * 0.5 + (0.75 if i % 2 == 1 else 0.3), 0.0, 1.0)
		var col := Color("cc7a22").lerp(Color("ffd36b"), lit) if on else Color("c3b3a4").lerp(Color("e0d3c2"), lit)
		ci.draw_colored_polygon(PackedVector2Array([c, p, q]), col)
	rim.append(rim[0])
	rim.append(rim[1])
	ci.draw_polyline(rim, Color("3a1c18") if on else DULL, 2.4, true)
	if on:
		ci.draw_circle(c, 5.2, Color("3a1c18"), true, -1.0, true)
		ci.draw_circle(c, 3.8, Color("d8452a"), true, -1.0, true)
