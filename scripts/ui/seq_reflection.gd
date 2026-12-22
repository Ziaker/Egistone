extends ColorRect
## The sequence on the screen (creator, 2026-12-22: "Reflexo"): xN written in light on the river, behind the stones. The light
## goes back to the far bank with the time left, and a match brings it back. Reads game.seq_level and game._seq_fraction().

const SHADER := preload("res://scripts/fx/seq_reflection.gdshader")
const AREA := Vector2(480, 300)
const REST_Y := 374.0       # under the banners of the game
const REFILL := 0.24        # s: a match brings the light back
const FADE_IN := 0.12
const FADE_OUT := 0.45

var game
var frac := 0.0             # what is drawn
var vis := 0.0              # 0..1: the sequence is on
var pop := 0.0              # 1 on every match, goes to 0
var level := 0              # last level drawn (kept while it fades out)
var t := 0.0
var page: SubViewport
var word: Label


func setup(g) -> void:
	game = g
	size = AREA
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	visible = false
	process_priority = 10
	page = SubViewport.new()
	page.size = Vector2i(AREA)
	page.transparent_bg = true
	page.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(page)
	word = Label.new()
	word.add_theme_font_override("font", game.hudb_font())
	page.add_child(word)
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("word", page.get_texture())
	m.set_shader_parameter("size", AREA)
	material = m


## The clock of this node is real time: it also fades out over a pause, a slow motion or the results.
func _process(delta: float) -> void:
	if game == null:
		return
	delta /= maxf(0.05, Engine.time_scale)
	var on: bool = game.seq_level > 0 and not game.game_over
	if not on and vis <= 0.0:
		return
	var calm := Settings.reduce_motion()
	var real: float = game._seq_fraction() if on else 0.0
	if on and game.seq_level != level:
		level = game.seq_level
		pop = 0.0 if calm else 1.0
		_write("×%d" % (1 << mini(level - 1, 29)))
	if vis <= 0.0:
		_place(1.0)
	frac = minf(real, frac + delta / REFILL) if real > frac else real
	vis = move_toward(vis, 1.0 if on else 0.0, delta / (FADE_IN if on else FADE_OUT))
	pop = maxf(0.0, pop - delta * 2.6)
	if not calm:
		t += delta
	visible = vis > 0.0
	if not visible:
		level = 0
		return
	_place(minf(1.0, delta * 8.0))
	material.set_shader_parameter("frac", frac)
	material.set_shader_parameter("vis", vis)
	material.set_shader_parameter("pop", pop)
	material.set_shader_parameter("t", t)


func _write(txt: String) -> void:
	word.text = txt
	var f: Font = word.get_theme_font("font")
	var fs := 250
	while fs > 40 and f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > AREA.x - 70.0:
		fs -= 4
	word.add_theme_font_size_override("font_size", fs)
	word.reset_size()
	word.position = (AREA - word.size) * 0.5
	page.render_target_update_mode = SubViewport.UPDATE_ONCE


## A high pile pushes the word up and makes it smaller, so it is never behind the stones. A stone that is still falling (or
## dropping in from the sky) is not the pile yet.
func _place(k: float) -> void:
	var top := 2000.0
	for row in game.board.grid:
		for b in row:
			if b == null or b.fy < 0.0 or b.s == game.board.S.FALL:
				continue
			var P = game.pieces.get(b.uid)
			if P != null and P.mi.visible:
				top = minf(top, game.board.position.y - P.mi.global_position.y * 80.0 - 40.0)
	var sc := clampf((top - 236.0) / 250.0, 0.34, 1.0)
	var rest: float = REST_Y + (get_viewport_rect().size.y - 1280.0) * 0.13   # tall screens: the bank is lower
	scale = scale.lerp(Vector2(sc, sc), k)
	position = position.lerp(Vector2(360.0 - AREA.x * 0.5 * sc, minf(rest, top - 256.0 * sc)), k)
