extends Control
## Banner of the blue mummies (creator, 2026-12-22): the bandage strips burn with the blue fire of Anubis's title. They arrive
## whole, the fire comes in from both sides while the words can be read, then strips and words burn up together. Heard as
## the Duat flames. game_3d._banner() builds it, lays the words over it and runs step().

const SHADER := preload("res://scripts/fx/burn_banner.gdshader")
const DrawBox := preload("res://scripts/draw_box.gd")
const NOISE := "res://assets/ui/nilo/alive/noise.png"
const BOX := Rect2(-90, -10, 900, 200)     # where the strips are drawn, banner px
const SHADOW := Vector2(6, 9)              # as cast by game_3d._mummy_strip
const CATCH := 0.15                        # s: the strips are landing, their ends catch fire
const READ := 1.5                          # s with the words whole: as long as the banner lasted before the fire
const BURN := 1.0                          # s for all of it to burn up
const LIFE := READ + BURN + 0.4            # the last sparks go out
## px, one per strip, from the left and from the right: each burns later (+) or sooner (-) than the others, so the rims never
## line up and the two fires do not meet on one line.
const LAG := [Vector2(20, 0), Vector2(10, -30), Vector2(0, 26), Vector2(24, -40), Vector2(-44, 14), Vector2(-30, 0),
	Vector2(0, -22), Vector2(-16, 0), Vector2(0, -34), Vector2(-26, 0), Vector2(0, -10)]
const WORDS_LAG := Vector2(-14, -14)       # never left hanging without their cloth

var t := 0.0
var game
var _mat: ShaderMaterial
var _front := 0.0                          # px the fire came from each side
var _ragged := 1.0
var _stop := 240.0                         # px: how far it comes while the words are read
var _still := false
var _out := false
var _over: Control                         # the sparks, in front of the words
var _sparks: Array = []
var _due := 0.0
var _rng := RandomNumberGenerator.new()


func setup(p_game) -> void:
	game = p_game
	_still = Settings.reduce_motion()
	mouse_filter = MOUSE_FILTER_IGNORE
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("noise_tex", load(NOISE))
	_mat.set_shader_parameter("width", BOX.size.x)
	for i in game.MUMMY_STRIPS.size():
		var s: Array = game.MUMMY_STRIPS[i]
		var c: Color = s[3]
		c = Color.from_hsv(0.605 + (c.h if c.h < 0.5 else c.h - 1.0) * 0.6, c.s * 0.86, c.v * 0.98)
		var weave := Vector2(_rng.randf(), _rng.randf()) * 260.0
		for shade in [1, 0]:
			var b := DrawBox.new(game._mummy_strip.bind(s[0], s[1], float(s[2]), c, float(s[4]), 2 - shade), BOX.size)
			b.position = BOX.position
			add_child(b)
			_wear(b, -SHADOW * shade, weave, LAG[i], shade)


## The words burn with the cloth behind them and the sparks fly over both. Until then the fire stops short of the words.
func light(words: Label) -> void:
	_wear(words, words.position - BOX.position, Vector2.ZERO, WORDS_LAG, 0.0)
	var f: Font = words.get_theme_font("font")
	var w := f.get_string_size(words.text, HORIZONTAL_ALIGNMENT_LEFT, -1, words.get_theme_font_size("font_size")).x
	_stop = clampf((BOX.size.x - w) * 0.5 - 90.0, 130.0, 260.0)
	_over = DrawBox.new(_draw_sparks, BOX.size)
	_over.position = BOX.position
	get_parent().add_child(_over)
	step(0.0)


func _wear(c: CanvasItem, origin: Vector2, weave: Vector2, lag: Vector2, shade: float) -> void:
	c.material = _mat
	c.set_instance_shader_parameter("origin", origin)
	c.set_instance_shader_parameter("weave", weave)
	c.set_instance_shader_parameter("lag", lag)
	c.set_instance_shader_parameter("shade", shade)


func step(v: float) -> void:
	var dt := maxf(v - t, 0.0)
	t = v
	var u := clampf((t - CATCH) / (READ - CATCH), 0.0, 1.0)
	var k := clampf((t - READ) / BURN, 0.0, 1.0)
	# it catches fast and creeps on; then it runs, the rim tears into tongues and the last scraps go
	_front = lerpf(-40.0, _stop, 0.7 * (1.0 - pow(1.0 - u, 3.0)) + 0.3 * u)
	_front = lerpf(_front, BOX.size.x * 0.5 + 46.0, 0.2 * k + 0.8 * k * k)
	_ragged = 1.0 + 1.6 * smoothstep(0.0, 0.5, k) - 0.5 * smoothstep(0.6, 1.0, k)
	if _still:
		_front = _stop
		_ragged = 1.0
		if t > READ:
			(get_parent() as CanvasItem).modulate.a = clampf(1.0 - (t - READ) / 0.25, 0.0, 1.0)
	_mat.set_shader_parameter("t", 0.0 if _still else t)
	_mat.set_shader_parameter("front", _front)
	_mat.set_shader_parameter("ragged", _ragged)
	game.banner_fire = smoothstep(CATCH, CATCH + 0.3, t) * (1.0 - smoothstep(0.35, 1.0, k))
	if get_parent().has_meta("banner") and (k >= 1.0 or (_still and t > READ + 0.25)):
		get_parent().remove_meta("banner")   # nothing left to read: a callout can open in its own place again
	if k > 0.3 and not _out:
		_out = true
		if not (game.paused or game.game_over or game.choosing_upgrade):
			game._sfx("anubis_duat_out", 1.0, -6.0)
	if not _still:
		_fly(dt, k)


func _exit_tree() -> void:
	game.banner_fire = 0.0


func _fly(dt: float, k: float) -> void:
	if t > CATCH and k < 1.0:
		_due += dt * lerpf(52.0, 170.0, smoothstep(0.0, 0.3, k))
	while _due >= 1.0:
		_due -= 1.0
		var x := _front + _rng.randf_range(-14.0, 20.0) * _ragged
		if x > BOX.size.x * 0.5:
			continue                           # both fires met: nothing burns there any more
		x = x if _rng.randf() < 0.5 else BOX.size.x - x
		var s: Array = game.MUMMY_STRIPS[_rng.randi() % game.MUMMY_STRIPS.size()]
		var from: Vector2 = s[0]
		var to: Vector2 = s[1]
		var f := (x - from.x) / (to.x - from.x)
		if f < 0.0 or f > 1.0:
			continue
		_sparks.append({"p": from.lerp(to, f) + Vector2(0, _rng.randf_range(-0.5, 0.5) * float(s[2])),
			"v": Vector2(_rng.randf_range(-12, 14), _rng.randf_range(-70, -30)) * (1.0 + 1.2 * k), "d": Vector2.UP, "t": 0.0,
			"l": _rng.randf_range(0.7, 1.5) * (1.0 - 0.6 * k), "r": 1.3 + 2.0 * pow(_rng.randf(), 2.0), "s": _rng.randf() * 6.0})
	for q in _sparks:
		q.t += dt
		q.d = q.v + Vector2(sin(q.t * 5.0 + q.s) * 18.0, 0.0)
		q.p += q.d * dt
	_sparks = _sparks.filter(func(q): return q.t < q.l)
	_over.queue_redraw()


## Embers off the rim, in its two blues. The sky behind them is light, not the night of the title: they thin out instead of
## fading, or they would turn grey.
func _draw_sparks(ci: Control) -> void:
	for q in _sparks:
		var k: float = q.t / q.l
		var r: float = q.r * sqrt(1.0 - k)
		var way: Vector2 = (q.d as Vector2).normalized() * r
		var hot := Color(0.72, 0.93, 1.0).lerp(Color(0.10, 0.28, 1.0), k)
		var cold := Color(0.05, 0.14, 0.92)
		ci.draw_primitive(PackedVector2Array([q.p + way * 1.7, q.p + way.orthogonal(), q.p - way * 3.4, q.p - way.orthogonal()]),
			PackedColorArray([hot, cold, cold, cold]), PackedVector2Array())
