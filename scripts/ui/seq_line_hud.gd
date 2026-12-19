class_name SeqLineHud
extends Control
## Combo/sequence timer line — three visual options (creator, 2026-12-19: the current thin sepia line under the
## portrait is imperceptible). Prototype widget drawn at the HUD B lane right under the portrait (x 232..488,
## y 199..238), reading the real run state (game.seq_level / game.seq_timer / game._seq_window()) and hiding
## the old line while attached (`hide_old`). Each option shows the timer clearly and has its OWN refill
## ("reposição") when a matching move resets the window (or Echo Sistrum resets it):
##   1 "Pincelada": tilted papyrus slip, carmine xN seal, thick ink brush stroke that drains and is repainted
##     left-to-right on every sequence step (ink droplets flung past the wet brush head, warm slip flash).
##   2 "Fita de Contas": dark lapis rail with gold border, ten gold studs that dim out one by one as the window
##     drains (ember puffs when a stud goes dark) and a gold xN medallion; on reset the studs ripple back on as
##     a bright wave left-to-right with a pop on each.
##   3 "Sol de Rá": a sun-clock arc hugging the bottom of the portrait with ray ticks; the remaining window is
##     a glowing arc shrinking symmetrically toward bottom centre (carmine blink when low); on reset the arc
##     grows outward from the bottom with glowing heads and a burst of halftone sparks, xN sun disc at right.
##
## Prototype only: attach to game.hud (CanvasLayer) at (0,0), size 720x1280, mouse_filter IGNORE, set `game`
## and `option`. Nothing in game_3d.gd is wired to it yet (awaiting the creator's pick).

const REFILL_S_1 := 0.22
const REFILL_S_2 := 0.26
const REFILL_S_3 := 0.30
const BEADS := 10
const BEAD_X0 := 286.0
const BEAD_STEP := 20.0
const BEAD_Y := 219.0
const INK := Color("35200f")
const CARMINE := Color("b8331f")
const GOLD := Color("f0c069")
const GOLD_HI := Color("ffe6a8")
const CREAM := Color("fff0ca")

var game: Node
var option := 1
var hide_old := true

var _t := 0.0
var _prev_lv := 0
var _prev_tm := 0.0
var _vis := 0.0
var _frac := 0.0
var _refilling := false
var _refill_t := 0.0
var _refill_goal := 1.0
var _flash := 0.0
var _pop := 0.0
var _bead_prev: Array = []
var _embers: Array = []
var _font_num: Font
var _spin: StyleBoxFlat
var _card: StyleBoxFlat
var _card_shadow: StyleBoxFlat
var _card_flash: StyleBoxFlat
var _rail_shadow: StyleBoxFlat
var _rail: StyleBoxFlat
var _rail_flash: StyleBoxFlat
var _bead_slot: StyleBoxFlat
var _bead_lit: StyleBoxFlat
var _bead_low: StyleBoxFlat


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ensure_assets()


func _ensure_assets() -> void:
	if _spin != null:
		return
	_font_num = Ui.font("num")
	_spin = _flat(Color(0.1, 0.05, 0.03, 0.28), 8, 0, Color.TRANSPARENT)
	_card = _flat(Color("f7e6c4"), 8, 2.4, Color("3a2414"))
	_card_shadow = _flat(Color(0.1, 0.05, 0.03, 0.30), 8)
	_card_flash = _flat(Color(1.0, 0.84, 0.48, 0.34), 8)
	_rail_shadow = _flat(Color(0.0, 0.0, 0.0, 0.36), 10)
	_rail = _flat(Color("15263b"), 10, 2.2, Color("e6b55a"))
	_rail_flash = _flat(Color(1.0, 0.85, 0.5, 0.22), 10)
	_bead_slot = _flat(Color("22364f"), 5, 1.2, Color("0c1a2a"))
	_bead_lit = _flat(Color("f0c069"), 5, 1.6, Color("3a1d12"))
	_bead_low = _flat(Color("e05a3c"), 5, 1.6, Color("3a1d12"))


func _flat(bg: Color, radius: int, border := 0, border_col := Color.TRANSPARENT) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.set_corner_radius_all(radius)
	sb.set_border_width_all(border)
	sb.border_color = border_col
	sb.anti_aliasing = true
	return sb


func _refill_dur() -> float:
	match option:
		2: return REFILL_S_2
		3: return REFILL_S_3
		_: return REFILL_S_1


func _bead_center(i: int) -> Vector2:
	return Vector2(BEAD_X0 + float(i) * BEAD_STEP, BEAD_Y)


func _process(delta: float) -> void:
	if game == null or not is_instance_valid(game):
		return
	_t += delta
	var lv: int = int(game.seq_level)
	var tm: float = float(game.seq_timer)
	var win: float = maxf(0.01, float(game._seq_window()))
	var real_frac: float = clampf(tm / win, 0.0, 1.0)
	var lv_up: bool = lv > 0 and lv > _prev_lv
	var reset_same: bool = lv > 0 and lv == _prev_lv and _prev_lv > 0 and tm > _prev_tm + 0.08
	if lv_up or reset_same:
		_refilling = true
		_refill_t = 0.0
		_refill_goal = clampf(1.0 - _refill_dur() / win, 0.22, 1.0)
		_flash = 1.0
		if lv_up:
			_pop = 1.0
	_prev_lv = lv
	_prev_tm = tm if lv > 0 else 0.0
	if _refilling:
		_refill_t += delta
		if _refill_t >= _refill_dur():
			_refilling = false
	_vis = move_toward(_vis, 1.0 if lv > 0 else 0.0, delta / (0.15 if lv > 0 else 0.13))
	_flash = maxf(0.0, _flash - delta * 3.4)
	_pop = maxf(0.0, _pop - delta * 2.6)
	if lv > 0:
		_frac = _refill_goal * _ease_refill(clampf(_refill_t / _refill_dur(), 0.0, 1.0)) if _refilling else real_frac
	else:
		_frac = 0.0
	# prototype: hide the current sepia line & stamp behind the new widget
	if hide_old and game.seq_widget != null:
		game.seq_widget.modulate.a = 0.0
	# option 2: puffs of embers when a gold stud goes dark
	if option == 2:
		while _bead_prev.size() < BEADS:
			_bead_prev.append(0.0)
		for i in BEADS:
			var k := clampf(_frac * float(BEADS) - float(i), 0.0, 1.0) if lv > 0 else 0.0
			if float(_bead_prev[i]) > 0.24 and k <= 0.05 and _vis > 0.35:
				_embers.append({"pos": _bead_center(i), "t0": _t, "seed": float(i) * 1.7})
			_bead_prev[i] = k
	var ei := _embers.size() - 1
	while ei >= 0:
		if _t - float(_embers[ei]["t0"]) > 0.55:
			_embers.remove_at(ei)
		ei -= 1
	queue_redraw()


func _ease_refill(k: float) -> float:
	k = clampf(k, 0.0, 1.0)
	if option == 3:
		return k * k * (3.0 - 2.0 * k)
	return 1.0 - pow(1.0 - k, 3.0)


func _mult() -> int:
	if game == null:
		return 1
	return 1 << mini(maxi(0, int(game.seq_level) - 1), 29)


func _draw() -> void:
	if game == null or _vis <= 0.005:
		return
	_ensure_assets()
	match option:
		2: _draw_beads()
		3: _draw_sun()
		_: _draw_ink()


# =====================================================================================================
# Option 1 "Pincelada": papyrus slip + ink brush stroke repainted left-to-right on each reset
# =====================================================================================================

func _draw_ink() -> void:
	var a := _vis
	var c := Vector2(360.0, 218.0)
	draw_set_transform(c, deg_to_rad(-1.4), Vector2.ONE)
	var slip := Rect2(-128.0, -19.0, 256.0, 38.0)
	draw_style_box(_card_shadow, Rect2(slip.position + Vector2(3.0, 4.5), slip.size))
	draw_style_box(_card, slip)
	if _flash > 0.01:
		draw_style_box(_card_flash, slip.grow(-3.0))
	# ink ticks pinned on the slip corners
	for sx in [-1.0, 1.0]:
		draw_circle(Vector2(sx * 120.0, 0.0), 2.0, Color(0.23, 0.13, 0.07, 0.55 * a))
	# groove + ghost guide ticks
	var tx0 := -78.0
	var tx1 := 114.0
	var ty := 0.5
	draw_line(Vector2(tx0, ty), Vector2(tx1, ty), Color(0.45, 0.29, 0.16, 0.26 * a), 9.0, true)
	draw_line(Vector2(tx0, ty), Vector2(tx1, ty), Color(0.99, 0.94, 0.82, 0.55 * a), 5.5, true)
	for k in 9:
		var gx := lerpf(tx0, tx1, float(k) / 8.0)
		draw_line(Vector2(gx, ty - 6.0), Vector2(gx, ty + 6.0), Color(0.42, 0.27, 0.14, 0.32 * a), 1.3, true)
	# ink stroke: thickness and wobble, turning carmine and blinking when low
	var f := clampf(_frac, 0.0, 1.0)
	if f > 0.004:
		var low := f < 0.3
		var ink := INK
		if low:
			ink = INK.lerp(CARMINE, 0.5 + 0.5 * sin(_t * 17.0))
		var x_end := lerpf(tx0, tx1, f)
		var n := 16
		var poly := PackedVector2Array()
		for pass_i in 2:
			for i in n + 1:
				var ii := i if pass_i == 0 else n - i
				var u := float(ii) / float(n)
				var x := lerpf(tx0, x_end, u)
				var wob := sin(u * 7.5 + _t * 2.2) * 0.65
				var hw := 4.8 * (0.55 + 0.45 * sin(u * PI)) + 0.55 * sin(u * 13.0 + _t * 3.0)
				poly.append(Vector2(x, ty + (-hw if pass_i == 0 else hw) + wob))
		draw_colored_polygon(poly, Color(ink.r, ink.g, ink.b, 0.95 * a))
		if f > 0.1:
			draw_line(Vector2(tx0 + 5.0, ty - 2.0), Vector2(x_end - 4.0, ty - 2.0), Color(1.0, 0.9, 0.72, 0.22 * a), 1.3, true)
		# wet brush head
		var head_r := 5.0 + 1.1 * sin(_t * 9.0) + 2.6 * _flash
		draw_circle(Vector2(x_end, ty), head_r, Color(ink.r, ink.g, ink.b, a))
		draw_circle(Vector2(x_end - 1.0, ty - 1.3), 1.6, Color(1.0, 0.92, 0.78, 0.6 * a))
		# refill: ink droplets flung past the brush head while the stroke is repainted
		if _refilling:
			var rk := clampf(_refill_t / _refill_dur(), 0.0, 1.0)
			for d in 3:
				var ph := clampf(rk * 1.35 - float(d) * 0.16, 0.0, 1.0)
				if ph > 0.0 and ph < 1.0:
					var dx := 5.0 + 30.0 * ph + float(d) * 8.0
					var dy := -9.0 * ph - float(d) * 3.2 + 11.0 * ph * ph
					draw_circle(Vector2(x_end + dx, ty + dy), 2.6 * (1.0 - ph) + 0.5, Color(ink.r, ink.g, ink.b, 0.85 * (1.0 - ph) * a))
	# carmine xN seal (pops on each step, gold halo on reset)
	var sc := Vector2(-104.0, 0.0)
	var ss := 1.0 + 0.22 * _pop
	if _flash > 0.01:
		draw_circle(sc, 24.0 + 4.0 * (1.0 - _flash), Color(1.0, 0.82, 0.42, 0.34 * _flash * a))
	draw_set_transform(c + sc, deg_to_rad(-1.4), Vector2(ss, ss))
	draw_circle(Vector2(1.0, 2.2), 17.0, Color(0.08, 0.04, 0.02, 0.35 * a))
	draw_circle(Vector2.ZERO, 16.5, Color(0.23, 0.12, 0.07, a))
	draw_circle(Vector2.ZERO, 14.2, Color(CARMINE, a))
	draw_arc(Vector2.ZERO, 11.4, 0.0, TAU, 22, Color(1.0, 0.9, 0.72, 0.55 * a), 1.3, true)
	_draw_mult_text(Vector2.ZERO, 16, CREAM, a, 22.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_mult_text(c: Vector2, fs: int, col: Color, a: float, max_w: float) -> void:
	var txt := "×%d" % _mult()
	var sz := fs
	while sz > 7 and _font_num.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x > max_w:
		sz -= 1
	var tw := _font_num.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var asc := _font_num.get_ascent(sz)
	var desc := _font_num.get_descent(sz)
	draw_string(_font_num, Vector2(c.x - tw * 0.5, c.y + (asc - desc) * 0.5), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, Color(col.r, col.g, col.b, col.a * a))


# =====================================================================================================
# Option 2 "Fita de Contas": lapis rail, ten gold studs dimming one by one, gold xN medallion
# =====================================================================================================

func _draw_beads() -> void:
	var a := _vis
	var rail := Rect2(232.0, 201.0, 256.0, 36.0)
	draw_style_box(_rail_shadow, Rect2(rail.position + Vector2(3.0, 5.0), rail.size))
	draw_style_box(_rail, rail)
	if _flash > 0.01:
		_rail_flash.bg_color = Color(1.0, 0.85, 0.5, 0.24 * _flash)
		draw_style_box(_rail_flash, rail.grow(-3.0))
		draw_style_box(_rail, rail)   # redraw border over the warm flash
	var low := _frac > 0.0 and _frac * float(BEADS) < 3.2
	var blink := 0.5 + 0.5 * sin(_t * 16.0)
	for i in BEADS:
		var c := _bead_center(i)
		var k := clampf(_frac * float(BEADS) - float(i), 0.0, 1.0) if _vis > 0.0 else 0.0
		var wave := 0.0
		if _refilling:
			var wp := clampf(_refill_t / _refill_dur(), 0.0, 1.0) * _refill_goal * float(BEADS)
			wave = maxf(0.0, 1.0 - absf(wp - (float(i) + 0.5)) * 1.15)
		var sc := 1.0 + 0.22 * wave
		if wave > 0.2 or (low and k > 0.0):
			draw_circle(c, 12.0 + 3.0 * wave, Color(1.0, 0.76, 0.32, (0.28 * wave + (0.20 * blink if low else 0.0)) * a))
		draw_set_transform(c, 0.0, Vector2(sc, sc))
		draw_style_box(_bead_slot, Rect2(-8.0, -10.0, 16.0, 20.0))
		if k > 0.02:
			var lit_box: StyleBoxFlat = _bead_low if low else _bead_lit
			if low:
				_bead_low.bg_color = Color("f0c069").lerp(Color("e05a3c"), 0.55 + 0.45 * blink)
			draw_style_box(lit_box, Rect2(-8.0, -10.0, 16.0, 20.0))
			draw_line(Vector2(-5.0, -7.0), Vector2(5.0, -7.0), Color(1.0, 0.96, 0.84, 0.55 * k * a), 1.4, true)
			draw_circle(Vector2(0.0, 2.5), 2.0, Color(0.55, 0.30, 0.10, 0.35 * k * a))
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# ember puffs when a stud goes dark
	for e in _embers:
		var age := _t - float(e["t0"])
		if age >= 0.55:
			continue
		var p := age / 0.55
		var c2: Vector2 = e["pos"]
		for q in 2:
			var ox := (-3.0 + 6.0 * float(q)) + sin(float(e["seed"]) + age * 6.0 + float(q)) * 2.0
			var oy := -6.0 - 15.0 * p - float(q) * 4.0
			draw_circle(c2 + Vector2(ox, oy), 2.1 * (1.0 - p) + 0.4, Color(1.0, 0.62, 0.24, 0.85 * (1.0 - p) * a))
	# gold xN medallion at the left of the rail
	var mc := Vector2(254.0, 219.0)
	var ms := 1.0 + 0.22 * _pop
	if _flash > 0.01:
		draw_circle(mc, 22.0 + 5.0 * (1.0 - _flash), Color(1.0, 0.82, 0.42, 0.36 * _flash * a))
	draw_set_transform(mc, 0.0, Vector2(ms, ms))
	draw_circle(Vector2(1.0, 2.0), 17.0, Color(0.05, 0.03, 0.02, 0.4 * a))
	draw_circle(Vector2.ZERO, 16.5, Color(0.23, 0.12, 0.07, a))
	draw_circle(Vector2.ZERO, 14.2, Color(GOLD, a))
	draw_circle(Vector2(0.0, -2.0), 10.5, Color(GOLD_HI, 0.55 * a))
	draw_arc(Vector2.ZERO, 11.4, 0.0, TAU, 22, Color(0.42, 0.23, 0.08, 0.55 * a), 1.2, true)
	_draw_mult_text(Vector2.ZERO, 16, Color("3a1d12"), a, 22.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


# =====================================================================================================
# Option 3 "Sol de Rá": sun-clock arc hugging the portrait bottom, glowing rays, carmine blink when low
# =====================================================================================================

func _draw_sun() -> void:
	var a := _vis
	var c := Vector2(360.0, 190.0)
	var r := 34.0
	var ang0 := 0.14
	var ang1 := PI - 0.14
	var mid := PI * 0.5
	var half := (ang1 - ang0) * 0.5
	var f := clampf(_frac, 0.0, 1.0)
	var low := f < 0.25 and f > 0.0
	var blink := 0.5 + 0.5 * sin(_t * 16.0)
	# warm halo under the portrait
	draw_circle(c + Vector2(0.0, 6.0), 46.0 + 6.0 * _flash, Color(1.0, 0.62, 0.25, (0.07 + 0.11 * _flash) * a))
	# rail arc + outer gold hairline
	draw_arc(c, r, ang0, ang1, 36, Color(0.09, 0.05, 0.03, 0.80 * a), 12.0, true)
	draw_arc(c, r, ang0, ang1, 36, Color(0.96, 0.78, 0.45, 0.38 * a), 1.8, true)
	# sun ray ticks along the arc
	for k in 9:
		var ang := lerpf(ang0 + 0.12, ang1 - 0.12, float(k) / 8.0)
		var dir := Vector2(cos(ang), sin(ang))
		var active := absf(ang - mid) <= half * f
		var tc := Color("ffd56a")
		if active and low:
			tc = tc.lerp(Color("e2553a"), 0.5 + 0.5 * blink)
		elif not active:
			tc = Color(0.85, 0.7, 0.45, 0.48)
		var ln := 7.0 + (2.8 * _flash if active else 0.0)
		draw_line(c + dir * (r + 8.0), c + dir * (r + 8.0 + ln), Color(tc.r, tc.g, tc.b, a), 2.4, true)
	# remaining window: arc shrinking symmetrically toward bottom centre
	if f > 0.004:
		var half_a := half * f
		var col := Color("ffd56a")
		if low:
			col = col.lerp(Color("e2553a"), 0.5 + 0.5 * blink)
		draw_arc(c, r, mid - half_a, mid + half_a, 36, Color(col.r, col.g, col.b, 0.28 * a), 15.0, true)
		draw_arc(c, r, mid - half_a, mid + half_a, 36, Color(col.r, col.g, col.b, 0.96 * a), 9.0, true)
		draw_arc(c, r, mid - half_a, mid + half_a, 36, Color(1.0, 0.95, 0.8, 0.55 * a), 2.2, true)
		# glowing heads at both ends of the arc
		for side in [-1.0, 1.0]:
			var ea := mid + float(side) * half_a
			var ep := c + Vector2(cos(ea), sin(ea)) * r
			var er := 4.6 + 1.8 * _flash + (1.2 * blink if low else 0.0)
			draw_circle(ep, er, Color(1.0, 0.95, 0.78, 0.95 * a))
			if _refilling:
				draw_circle(ep, 8.0 + 6.0 * (1.0 - clampf(_refill_t / _refill_dur(), 0.0, 1.0)), Color(col.r, col.g, col.b, 0.32 * a))
	# refill: halftone sparks flowering outward while the sun arc grows
	if _refilling:
		var rk := clampf(_refill_t / _refill_dur(), 0.0, 1.0)
		for d in 8:
			var ang2 := mid + (float(d) - 3.5) * 0.28
			var dist := r + 12.0 + 24.0 * _ease_refill(rk)
			var pp := c + Vector2(cos(ang2), sin(ang2)) * dist
			draw_circle(pp, 3.0 * (1.0 - rk) + 0.5, Color(1.0, 0.86, 0.52, 0.8 * (1.0 - rk) * a))
	# gold sun disc with xN at the right
	var mc := Vector2(442.0, 214.0)
	var ms := 1.0 + 0.22 * _pop
	if _flash > 0.01:
		draw_circle(mc, 23.0 + 5.0 * (1.0 - _flash), Color(1.0, 0.82, 0.42, 0.36 * _flash * a))
	draw_set_transform(mc, 0.0, Vector2(ms, ms))
	draw_circle(Vector2(1.0, 2.0), 18.0, Color(0.05, 0.03, 0.02, 0.4 * a))
	draw_circle(Vector2.ZERO, 17.5, Color(0.23, 0.10, 0.06, a))
	draw_circle(Vector2.ZERO, 15.2, Color(GOLD, a))
	draw_circle(Vector2(0.0, -2.2), 11.2, Color(GOLD_HI, 0.55 * a))
	draw_arc(Vector2.ZERO, 12.2, 0.0, TAU, 22, Color(0.5, 0.17, 0.1, 0.6 * a), 1.2, true)
	_draw_mult_text(Vector2.ZERO, 17, Color("3a1d12"), a, 24.0)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	# small spinning sun mark at the left to balance the lane
	var lc := Vector2(278.0, 214.0)
	draw_circle(lc, 3.4, Color(1.0, 0.82, 0.45, 0.9 * a))
	for k in 4:
		var an := float(k) * PI * 0.5 + _t * 0.6
		draw_line(lc + Vector2(cos(an), sin(an)) * 6.5, lc + Vector2(cos(an), sin(an)) * 10.0, Color(1.0, 0.82, 0.45, 0.82 * a), 2.0, true)
