extends Control
## The notice that a boss fight starts in 5 s (creator, 2026-12-28: "opção C", the challenge; decisions.md §63): a ribbon on the beam says who
## comes, five lamps go out one per drum, and each drum sends a wave of light down the stones, so that a player who looks at them notices.
## It only shows: who comes, the clock and what stops meanwhile are in game_3d.gd, which calls `play` once and `step` with the seconds gone.

const DrawBox := preload("res://scripts/draw_box.gd")
const GRAIN := preload("res://assets/ui/hud_b/crayon_tile.png")
const WAVE := preload("res://scripts/fx/boss_wave.gdshader")
const FOR := 5.0                           # s
const WELL := Rect2(122, 208, 476, 952)    # where the light goes: only the stones (layout of the HUD, BOARD_POS.y = 210)
const AT := Vector2(360, 206)              # the ribbon, on the beam
const AT_FULL := 182.0                     # its height while a stone stands in the top row
const HALF := 29.0
const RED := Color("a2301f")
const DARK := Color("4a1712")
const CREAM := Color("fbeccb")
const LAMP := Color("ffd36b")
const HOT := Color("fff6d8")
const TEXT_W := 300.0
const DUCK := 0.43                         # how far the run's music has stepped back at the end (-5 dB)

var game
var a := 0.0                               # s since the start
var _still := false
var _text := ""
var _font: Font
var _size := 36
var _w := 500.0
var _beat := -1
var _y := AT.y
var _edge := PackedFloat32Array()
var _light: ColorRect
var _mat: ShaderMaterial
var _tag: Control


func play(p_game, boss_id: String) -> void:
	game = p_game
	_still = Settings.reduce_motion()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = WAVE
	_mat.set_shader_parameter("origin", WELL.position)
	_mat.set_shader_parameter("size", WELL.size)
	_light = ColorRect.new()
	_light.position = WELL.position
	_light.size = WELL.size
	_light.material = _mat
	_light.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_light)
	_font = game.hudb_font()
	_text = tr("BOSS_COMING") % Data.god_name(boss_id)
	_size = mini(Ui.fs(36), 42)
	while _size > 20 and _wide(_size) > TEXT_W:
		_size -= 1
	_w = _wide(_size) + 238.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	for i in 50:
		_edge.append(rng.randf() * 5.0)
	_tag = DrawBox.new(_draw_tag, Vector2.ZERO)
	add_child(_tag)
	step(0.0, 0.0)


func _wide(sz: int) -> float:
	return _font.get_string_size(_text, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x


## `gone`: seconds since the start; it may go past FOR while the last stones settle, with every lamp out.
func step(gone: float, dt: float) -> void:
	a = gone
	var b := int(a)
	if b != _beat and b < 5:
		_beat = b
		game._sfx("boss_notice_%d" % (b + 1))
	game.duck = maxf(game.duck, DUCK * clampf(a / 4.4, 0.0, 1.0))
	var ages := PackedFloat32Array()
	var bump := 0.0
	for n in 5:
		ages.append(0.0 if _still else clampf((a - n - 0.02) / 0.90, 0.0, 1.0))
		if a >= n:
			bump += exp(-(a - n) * 9.0)
	_mat.set_shader_parameter("ages", ages)
	if _still and a < FOR:
		_mat.set_shader_parameter("glow", 0.20 * sin(PI * clampf(fmod(a, 1.0) / 0.8, 0.0, 1.0)))
	elif _still:
		_mat.set_shader_parameter("glow", 0.0)
	_y = lerpf(_y, AT_FULL if game.board.row_occupied(0) else AT.y, 1.0 - exp(-dt * 9.0))
	_tag.position = Vector2(AT.x, _y)
	_tag.scale = Vector2.ONE * (1.0 if _still else 1.0 + 0.05 * bump)
	_tag.rotation = -0.012
	_tag.modulate.a = clampf(a / 0.25, 0.0, 1.0) if _still else 1.0
	_tag.queue_redraw()


func _draw_tag(c: Control) -> void:
	var k := 1.0 if _still else 1.0 - pow(1.0 - clampf(a / 0.38, 0.0, 1.0), 3.0)
	if k <= 0.01:
		return
	var half := _w * k * 0.5
	var p := PackedVector2Array()
	for i in 25:
		p.append(Vector2(-half + 2.0 * half * i / 24.0, -HALF + _edge[i]))
	p.append(Vector2(half + 10.0, 0))
	for i in range(24, -1, -1):
		p.append(Vector2(-half + 2.0 * half * i / 24.0, HALF - _edge[25 + i]))
	p.append(Vector2(-half - 10.0, 0))
	for s in 3:
		c.draw_colored_polygon(Transform2D(0.0, Vector2(0, 3 + s * 3)) * p, Color(0.08, 0.03, 0.05, 0.20))
	c.draw_colored_polygon(p, RED)
	var uv := PackedVector2Array()
	for q in p:
		uv.append(q / 128.0)
	c.draw_colored_polygon(p, Color(0.35, 0.05, 0.03, 0.30), uv, GRAIN)
	var ink := clampf((a - 0.12) / 0.18, 0.0, 1.0) if not _still else 1.0
	var base := (_font.get_ascent(_size) - _font.get_descent(_size)) * 0.5
	var x := -_w * 0.5 + 28.0
	c.draw_string(_font, Vector2(x, base + 3.0), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size, Color(0.165, 0.09, 0.07, 0.75 * ink))
	c.draw_string(_font, Vector2(x, base), _text, HORIZONTAL_ALIGNMENT_LEFT, -1, _size, Color(CREAM, ink))
	for i in 5:
		var at := Vector2(_w * 0.5 - 176.0 + i * 34.0, 0)
		c.draw_circle(at, 13.0, Color(DARK, ink), true, -1.0, true)
		var lit := 1.0 - clampf((a - (i + 0.88)) / 0.12, 0.0, 1.0)
		if lit > 0.0:
			var f := 1.0 if _still else 1.0 + 0.1 * sin(a * 17.0 + i * 2.0)
			c.draw_circle(at, 10.0 * lit * f, Color(LAMP, ink), true, -1.0, true)
			c.draw_circle(at, 5.0 * lit, Color(HOT, ink), true, -1.0, true)
