extends Node
## Shared scaffolding for the entrance of Egistone (`scripts/ui/intro_wind.gd`, the creator's chosen
## "Vento do Nilo" with halftone). The controller extends this one and drives the HUD B controls as a pure
## function of its own clock `t` in seconds, so a press on the screen can call `skip()` at any time: the final
## state is applied at once and the game hands the board back.
##
## The scene itself stays at the settled camera for all three options: no camera move, no cut blocks, no sand over
## the stones. Only the HUD B (paper cards, god portrait, midnight-blue halftone band, left pillar cards, right
## pillar) and, in option C, the blocks are choreographed. Nothing here runs without the flag.

const DrawBoxScript := preload("res://scripts/draw_box.gd")
const BAND_W := 720.0
const BAND_H := 230.0
const PAPER := Color("fbeed7")
const CREAM := Color("fff0ca")
const NIGHT := Color("112938")
const GOLD := Color("f5bf64")
const AMBER := Color("f2b04a")
const SEPIA := Color("3a1c18")
const SUNSET := Color("d98a62")
const DEEP := Color("8e3924")

var game
var t := 0.0
var total := 1.5
var done := false

# Home values of every HUD B element (captured in begin) -- also the exact final state of every intro.
var h_score := Vector2.ZERO
var h_phase := Vector2.ZERO
var h_apep := Vector2.ZERO
var h_mummy := Vector2.ZERO
var h_pause := Vector2.ZERO
var h_portrait := Vector2.ZERO
var h_left := Vector2.ZERO
var h_right := Vector2.ZERO
var r_phase := 0.0
var r_apep := 0.0
var r_mummy := 0.0
var h_coin := Vector2.ZERO
var r_coin := 0.0
var h_sand := Vector2.ZERO
var r_sand := 0.0
var h_left_cards: Array = []


func begin(g) -> void:
	game = g
	h_score = g.hudb_score_slot.position
	h_phase = g.hudb_phase.position
	h_apep = g.apep_widget.position
	h_mummy = g.mummy_widget.position
	h_pause = g.hudb_pause.position
	h_portrait = g.hudb_portrait_slot.position
	h_left = g.left_pillar.position
	h_right = g.right_pillar.position
	r_phase = g.hudb_phase.rotation
	r_apep = g.apep_widget.rotation
	r_mummy = g.mummy_widget.rotation
	h_coin = g.coin_card.position
	r_coin = g.coin_card.rotation
	h_sand = g.sand_widget.position
	r_sand = g.sand_widget.rotation
	h_left_cards.clear()
	for card in g.hudb_left_cards:
		h_left_cards.append((card as Control).position)
	_start()
	_apply(0.0)


func _start() -> void:
	pass


func _apply(_time: float) -> void:
	pass


func _process(delta: float) -> void:
	if done:
		return
	t = minf(total, t + delta)
	_apply(t)
	if t >= total:
		finish()


func skip() -> void:
	if done:
		return
	t = total
	_apply(total)
	finish()


func finish() -> void:
	if done:
		return
	done = true
	_stop()
	reset_all()
	game._end_intro_option()
	queue_free()


func _stop() -> void:
	pass


## Puts every HUD B control back to its play state (home position/rotation/scale, opaque, band window full).
func reset_all() -> void:
	set_band_window(0.0, BAND_W)
	set_band_reveal(9999.0, 0.0, 0.0, 0.0, 0.0)
	game.hudb_score_slot.position = h_score
	game.hudb_score_slot.rotation = 0.0
	game.hudb_score_slot.scale = Vector2.ONE
	game.hudb_score_slot.modulate.a = 1.0
	game.hudb_phase.position = h_phase
	game.hudb_phase.rotation = r_phase
	game.hudb_phase.scale = Vector2.ONE
	game.hudb_phase.modulate.a = 1.0
	game.hudb_portrait_slot.position = h_portrait
	game.hudb_portrait_slot.rotation = 0.0
	game.hudb_portrait_slot.scale = Vector2.ONE
	game.hudb_portrait_slot.modulate.a = 1.0
	game.apep_widget.position = h_apep
	game.apep_widget.rotation = r_apep
	game.apep_widget.scale = Vector2.ONE
	game.apep_widget.modulate.a = 1.0
	game.mummy_widget.position = h_mummy
	game.mummy_widget.rotation = r_mummy
	game.mummy_widget.scale = Vector2.ONE
	game.mummy_widget.modulate.a = 1.0
	game.coin_card.position = h_coin
	game.coin_card.rotation = r_coin
	game.coin_card.scale = Vector2.ONE
	game.coin_card.modulate.a = 1.0
	game.sand_widget.position = h_sand
	game.sand_widget.rotation = r_sand
	game.sand_widget.scale = Vector2.ONE
	game.sand_widget.modulate.a = 1.0
	game.hudb_pause.position = h_pause
	game.hudb_pause.rotation = 0.0
	game.hudb_pause.scale = Vector2.ONE
	game.hudb_pause.modulate.a = 1.0
	game.left_pillar.position = h_left
	game.left_pillar.rotation = 0.0
	game.left_pillar.scale = Vector2.ONE
	game.left_pillar.modulate.a = 1.0
	for i in game.hudb_left_cards.size():
		var card: Control = game.hudb_left_cards[i]
		card.position = h_left_cards[i]
		card.rotation = 0.0
		card.scale = Vector2.ONE
		card.modulate.a = 1.0
	game.right_pillar.position = h_right
	game.right_pillar.rotation = 0.0
	game.right_pillar.scale = Vector2.ONE
	game.right_pillar.modulate.a = 1.0


## Shows only the horizontal window [x0, x1] of the night-blue halftone band (band fixed in screen space).
func set_band_window(x0: float, x1: float) -> void:
	x0 = clampf(x0, 0.0, BAND_W)
	x1 = clampf(x1, 0.0, BAND_W)
	game.hudb_band_clip.position = Vector2(x0, 0.0)
	game.hudb_band_clip.size = Vector2(maxf(0.0, x1 - x0), BAND_H)
	game.hudb_band.position = Vector2(-x0, 0.0)


## Shows only the top `h` px of the band (vertical unroll; band anchored at the top).
func set_band_height(h: float) -> void:
	h = clampf(h, 0.0, BAND_H)
	game.hudb_band_clip.position = Vector2.ZERO
	game.hudb_band_clip.size = Vector2(BAND_W, h)
	game.hudb_band.position = Vector2.ZERO


## Wind-dissolve reveal of the halftone band through its shader (clip window stays full): `x` is the clearing front
## in px across the band (left of it is visible), `slant` tilts the front (positive = top clears more), `feather`
## softens it, `wave` adds a wavy edge and `dot` (0..1) shrinks the dots to nothing at the front.
func set_band_reveal(x: float, slant := 0.0, feather := 24.0, wave := 14.0, dot := 0.0) -> void:
	var m: ShaderMaterial = game.hudb_band.material
	m.set_shader_parameter("reveal_x", x)
	m.set_shader_parameter("reveal_slant", slant)
	m.set_shader_parameter("reveal_feather", feather)
	m.set_shader_parameter("reveal_wave", wave)
	m.set_shader_parameter("reveal_dot", dot)


## Current shader reveal front (9999 = disabled).
static func band_reveal_x(g) -> float:
	var v = (g.hudb_band.material as ShaderMaterial).get_shader_parameter("reveal_x")
	return 9999.0 if v == null else float(v)


# ---- timing / easing helpers -------------------------------------------------------------------------------
func span(a: float, b: float) -> float:
	return clampf((t - a) / maxf(0.0001, b - a), 0.0, 1.0)


static func ease_in_out(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)


static func ease_out_cubic(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	var m := 1.0 - x
	return 1.0 - m * m * m


static func ease_in_quad(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x


static func ease_out_quad(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return 1.0 - (1.0 - x) * (1.0 - x)


## Ease-out with overshoot (0 -> past 1 -> 1); `s` controls the overshoot amount.
static func back(x: float, s := 1.70158) -> float:
	x = clampf(x, 0.0, 1.0)
	var m := x - 1.0
	return 1.0 + (s + 1.0) * m * m * m + s * m * m
