extends Control
## The Eye of Ra open over the well (third curse of Ra, GDD §8.4). It only reads the board: it is open while `eye_left` runs, its
## iris follows the stone in the player's finger, and `strike` throws its look on the stone that becomes a rock.

const SHADER := preload("res://scripts/fx/ra_eye.gdshader")
const LASH := preload("res://scripts/fx/sun_comet.gdshader")
const SHAPE := preload("res://assets/art/vfx/ra_eye.png")
const NOISE := "res://assets/ui/nilo/alive/noise.png"
const SIZE := 260.0
const MID := Vector2(0.458, 0.392)      # middle of the almond, in the picture
const LOOK := Vector2(0.135, 0.045)     # how far the iris goes
const OPEN := 0.30
const SHUT := 0.45
const LASH_TIME := 0.30

var game
var t := 0.0
var gone := 0.0                 # s since the board shut it
var gaze := Vector2.ZERO        # what it looks at, in this layer
var _look := Vector2.ZERO
var _anger := 0.0
var _marks := -1.0               # 1: the marks under the almond burn; 0: gone, the xN is written on the river there
var _lashes: Array = []         # {to, t, node}
var _face: ColorRect


func setup(p_game, at: Vector2) -> void:
	game = p_game
	mouse_filter = MOUSE_FILTER_IGNORE
	_face = ColorRect.new()
	_face.mouse_filter = MOUSE_FILTER_IGNORE
	_face.size = Vector2(SIZE, SIZE)
	_face.pivot_offset = MID * SIZE
	_face.position = at - MID * SIZE
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("shape", SHAPE)
	m.set_shader_parameter("noise_tex", load(NOISE))
	m.set_shader_parameter("open", 0.0)
	m.set_shader_parameter("show", 0.0)
	_face.material = m
	add_child(_face)
	gaze = at + Vector2(0, 400)


func centre() -> Vector2:
	return _face.position + MID * SIZE


## Its look falls on a stone: a lash of light from the iris, white-hot for an instant.
func strike(to: Vector2) -> void:
	var node := Control.new()
	node.mouse_filter = MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = LASH
	m.set_shader_parameter("noise_tex", load(NOISE))
	m.set_shader_parameter("glare", Settings.flash_scale())
	m.set_shader_parameter("seed", randf())
	node.material = m
	add_child(node)
	var s := {"to": to, "t": 0.0, "node": node}
	node.draw.connect(_draw_lash.bind(s))
	_lashes.append(s)
	_anger = 1.0
	gaze = to


func _process(delta: float) -> void:
	if game.game_over:
		queue_free()
	if game.paused or game.choosing_upgrade or game.game_over or game.spells.ankh_phase != "":
		return
	var calm := Settings.reduce_motion()
	t += delta
	if game.board.eye_left <= 0.0:
		gone += delta
		if gone >= SHUT and _lashes.is_empty():
			queue_free()
	_anger = maxf(0.0, _anger - delta / 0.45)
	# it follows the finger; alone, it searches the stones
	if _anger <= 0.0:
		if game.board.drag_active:
			gaze = to_layer(Vector2(game.board.drag_px, game.board.cell_center(game.board.drag_cell).y))
		else:
			gaze = to_layer(Vector2(240.0 + 200.0 * sin(t * 1.3), 760.0 + 90.0 * sin(t * 0.9 + 1.0)))
	var d := gaze - centre()
	var want := Vector2(clampf(d.x / 260.0, -1.0, 1.0), clampf(d.y / 500.0, -1.0, 1.0)) * LOOK
	_look = _look.lerp(want, 1.0 - exp(-delta * (18.0 if _anger > 0.0 else 9.0)))
	var up := clampf(t / OPEN, 0.0, 1.0)
	var shut := clampf(gone / SHUT, 0.0, 1.0)
	var snap := up if calm else 1.0 + 2.2 * pow(up - 1.0, 3.0) + 1.2 * pow(up - 1.0, 2.0)      # it opens past its size
	var blink := 1.0 if calm else 1.0 - 0.10 * maxf(0.0, sin(t * 2.1 - 0.6))
	var m: ShaderMaterial = _face.material
	m.set_shader_parameter("t", t * (0.35 if calm else 1.0))
	m.set_shader_parameter("glare", Settings.flash_scale())
	m.set_shader_parameter("show", minf(up * 1.6, 1.0) - shut)
	m.set_shader_parameter("open", clampf(snap * blink + 0.10 * _anger, 0.0, 1.15) * (1.0 - smoothstep(0.0, 0.5, shut)))
	m.set_shader_parameter("look", _look)
	m.set_shader_parameter("anger", _anger * Settings.flash_scale())
	var word: bool = game.seq_widget.visible
	_marks = float(not word) if _marks < 0.0 else move_toward(_marks, float(not word), delta * (6.0 if word else 2.5))
	m.set_shader_parameter("marks", _marks)
	_face.scale = Vector2.ONE * (1.0 if calm else 1.0 + 0.10 * _anger * _anger + 0.012 * sin(t * 5.0))
	# a stack that reaches it is never hidden: the fire thins over the stones
	var stones: bool = game.board.row_occupied(0) or game.board.row_occupied(1) or game.board.row_occupied(2)
	# nor is the xN, that a high stack pushes up to the Eye
	var pushed: bool = word and game.seq_widget.scale.y < 0.93
	_face.modulate.a = move_toward(_face.modulate.a, 0.22 if pushed else (0.45 if stones else 1.0), delta * 4.0)
	for s in _lashes:
		s.t += delta
		s.node.material.set_shader_parameter("t", t)
		s.node.queue_redraw()
		if s.t >= LASH_TIME:
			s.node.queue_free()
	_lashes = _lashes.filter(func(s): return s.t < LASH_TIME)


func to_layer(board_px: Vector2) -> Vector2:
	return get_global_transform_with_canvas().affine_inverse() * (game.board.get_global_transform_with_canvas() * board_px)


## The lash is born at the iris, reaches the stone at once and closes behind its head.
func _draw_lash(s: Dictionary) -> void:
	var from := centre() + _look * SIZE
	var to: Vector2 = s.to
	var u := float(s.t) / LASH_TIME
	var tail := from.lerp(to, smoothstep(0.35, 1.0, u))
	var across := (to - from).normalized().orthogonal() * lerpf(46.0, 14.0, u)
	var white := PackedColorArray([Color.WHITE, Color.WHITE, Color.WHITE])
	var n := 14
	for i in n:
		var u0 := float(i) / n
		var u1 := float(i + 1) / n
		var a := to.lerp(tail, u0)
		var b := to.lerp(tail, u1)
		s.node.draw_primitive(PackedVector2Array([a + across, b + across, b - across]), white,
			PackedVector2Array([Vector2(u0, 0), Vector2(u1, 0), Vector2(u1, 1)]))
		s.node.draw_primitive(PackedVector2Array([a + across, b - across, a - across]), white,
			PackedVector2Array([Vector2(u0, 0), Vector2(u1, 1), Vector2(u0, 1)]))
