extends "res://scripts/ui/poster.gd"
## The cutscene that opens a boss fight (creator, 2026-12-28: "opção A", torn posters; decisions.md §63): the boss's poster falls from above,
## the player's rises from below, they meet on a torn seam, and the paper parts again over the new board. A tap skips it.
## It only shows. The run listens: `covered` (nothing of the board is on the screen: change it now), `revealed` (the paper parts: the boss
## may come into the HUD) and `finished` (the board is free again). Always in this order, once each, also when it is skipped.
## Prototype: docs/art-previews/boss-cutscene-2026-12-28.

signal covered
signal revealed
signal finished

const POSTER := preload("res://scripts/fx/boss_poster.gdshader")
const FIGURE := "res://assets/ui/nilo/night/full_%s.webp"
const MEET := 0.48                         # the posters touch
const COVER := 1.30                        # everything is in its place and still: the board changes behind it
const GATHER := 3.08                       # they press together
const PART := 3.35                         # and part
const GONE := 3.95
const OVER := 4.35                         # the boss's portrait has landed on the HUD
const FLASH_IN := 0.25                     # reduced motion: a plain fade
const TILT := -11.3                        # degrees of the seam
const BOSS_NAME := Color("a2301f")
const PLAYER_NAME := Color("1f5f63")
## Of each god: ground and disc of the poster, and where the figure stands (middle of its top, scale) as the boss and as the player.
const LOOK := {
	"ra": {"ground": Color("6ea9ad"), "disc": Color("f3b04e"), "ray": Color(0.984, 0.925, 0.796, 0.20), "boss": Vector3(420, 14, 1.06), "player": Vector3(262, 660, 1.06)},
	"anubis": {"ground": Color("4a2546"), "disc": Color("9c5570"), "ray": Color(1.0, 0.83, 0.42, 0.13), "boss": Vector3(388, 14, 1.12), "player": Vector3(165, 690, 1.08),
		"flame": Vector2(283, 400)},
	"set": {"ground": Color("3a3566"), "disc": Color("5bb5b0"), "ray": Color(1.0, 0.83, 0.42, 0.13), "boss": Vector3(400, 14, 1.0), "player": Vector3(300, 668, 1.0)},
}

var boss_id := ""
var layer: CanvasLayer
var _top: Control                          # the two posters, each with its name
var _low: Control
var _top_mat: ShaderMaterial
var _low_mat: ShaderMaterial
var _names: Array = []                     # {rb, at}
var _asked := {}                           # god -> path of a figure still loading
var _off := Vector2.ZERO                   # where the 720 x 1280 layout starts on this screen
var _vis := Vector2(720, 1280)
var _said := 0                             # signals sent so far
var _skip := false
var _played := {}


func play(p_game, p_boss: String) -> void:
	game = p_game
	boss_id = p_boss
	d = {"god": game.god_id}
	_still = Settings.reduce_motion()
	_serif = game.hudb_font()
	_rng.seed = 7
	layer = CanvasLayer.new()
	layer.layer = 12
	game.add_child(layer)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	layer.add_child(self)
	_vis = game.get_viewport().get_visible_rect().size
	_off = Vector2((_vis.x - 720.0) * 0.5, (_vis.y - 1280.0) * 0.5)
	_world = Control.new()
	_world.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_world)
	var rip := PackedFloat32Array()
	for i in 128:
		rip.append(_rng.randf_range(-13.0, 13.0))
	_low = _sheet(-1.0, game.god_id, "player", Vector2(250, 900), rip)
	_top = _sheet(1.0, boss_id, "boss", Vector2(430, 250), rip)
	_top_mat = _top.get_child(0).material
	_low_mat = _low.get_child(0).material
	_name_tag(_top, boss_id, BOSS_NAME, 34.0, true, 0.74)
	_name_tag(_low, game.god_id, PLAYER_NAME, 688.0, false, 0.90)
	_pose()


func _look(god: String) -> Dictionary:
	return LOOK.get(god, LOOK.ra)


## A poster turns around the middle of its outer edge.
func _sheet(side: float, god: String, role: String, disc_at: Vector2, rip: PackedFloat32Array) -> Control:
	var look := _look(god)
	var box := Control.new()
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.pivot_offset = Vector2(360, -_off.y if side > 0.0 else 1280.0 + _off.y)
	_world.add_child(box)
	var from := Vector2(-_off.x - 120.0, -_off.y - 240.0)
	var full := _vis + Vector2(240, 480)
	var m := _mat(POSTER, {"size": full, "origin": from, "side": side, "rip": rip, "ground": look.ground, "disc": look.disc, "ray": look.ray,
		"disc_at": disc_at, "flip": -1.0 if side > 0.0 else 1.0, "grain_tex": GRAIN})
	_quad(Rect2(from, full), m, box)
	box.set_meta("spot", look[role])
	box.set_meta("flame", look.get("flame", Vector2.ZERO))
	var path := FIGURE % god
	if ResourceLoader.exists(path) and ResourceLoader.load_threaded_request(path) == OK:
		_asked[box] = path
	return box


## The name of a god on a torn strip beside the seam, `x`: its left end (the boss) or its right end (the player).
func _name_tag(box: Control, god: String, col: Color, x: float, left: bool, at: float) -> void:
	var text: String = Data.god_name(god)
	var w := minf(430.0, _serif.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 88).x + 96.0)
	var cx := x + w * 0.5 if left else x - w * 0.5
	var cy := 690.0 - cx * 0.2 + (-97.0 if left else 131.0)
	var rb := _paper(Vector2(cx, cy), Vector2(w, 116), TILT, col, {"ghost_col": Color("e9a06a"), "open": 1.0 if _still else 0.0}, box)
	_shadow(_label(text, 88, "serif", Color("fbeccb"), rb.size * 0.5 + Vector2(0, -4), w - 56.0, rb, 88), 5)
	_names.append({"rb": rb, "at": at})


# ---------------- clock ----------------

func _gui_input(ev: InputEvent) -> void:
	if (ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT) or (ev is InputEventScreenTouch and ev.pressed):
		accept_event()
		skip()


## The posters still have to close before the board may change: a tap only cuts what comes after that.
func skip() -> void:
	_skip = true


func _process(dt: float) -> void:
	dt = minf(dt / maxf(0.05, Engine.time_scale), 0.05)     # a slow frame of the change behind the paper never jumps the picture
	t += dt
	if _skip and _said == 0 and t >= MEET + 0.10:
		t = maxf(t, COVER)
	elif _skip and _said == 1 and t < GATHER:
		t = GATHER
	for box in _asked.keys():
		if ResourceLoader.load_threaded_get_status(_asked[box]) != ResourceLoader.THREAD_LOAD_IN_PROGRESS:
			var tex = ResourceLoader.load_threaded_get(_asked[box])
			_asked.erase(box)
			if tex != null:
				box.get_child(0).material.set_shader_parameter("figure", tex)
				box.get_child(0).material.set_shader_parameter("has_figure", 1.0)
	_sounds()
	_pose()
	if _said == 0 and t >= COVER:
		_said = 1
		covered.emit()
	elif _said == 1 and t >= PART:
		_said = 2
		revealed.emit()
	elif _said == 2 and t >= OVER:
		_said = 3
		layer.queue_free()
		finished.emit()


func _sounds() -> void:
	for s in [[0.0, "choice_away", 0.8, -4.0], [0.40, "slam", 0.85, -3.0], [0.74, "choice_title", 1.0, -7.0], [0.90, "choice_title", 1.1, -9.0], [3.30, "choice_away", 0.7, -3.0]]:
		if t >= s[0] and not _played.has(s[0]):
			_played[s[0]] = true
			if t < s[0] + 0.12:                # what a tap jumped over stays silent
				game._sfx(s[1], s[2], s[3])
				if s[1] == "slam" and not _still:
					Settings.haptic(50, 0.7)


# ---------------- picture ----------------

static func _seg(x: float, a: float, b: float) -> float:
	return clampf((x - a) / (b - a), 0.0, 1.0)


static func _back_out(k: float, s: float) -> float:
	return 1.0 + (s + 1.0) * pow(k - 1.0, 3.0) + s * pow(k - 1.0, 2.0)


func _pose() -> void:
	var shake := 0.0
	if _still:
		modulate.a = _seg(t, 0.0, FLASH_IN) * (1.0 - _seg(t, PART, PART + FLASH_IN))
		for b in [_top, _low]:
			b.position = Vector2.ZERO
	else:
		var out := 1.0 - _back_out(_seg(t, 0.0, MEET), 0.55)
		var part := pow(_seg(t, PART, GONE), 3.0)
		var press := 10.0 * sin(PI * _seg(t, GATHER, PART))
		var far := 1280.0 + _off.y * 2.0
		_top.position.y = -out * far * 0.625 - part * far * 0.74 + press
		_low.position.y = out * far * 0.595 + part * far * 0.74 - press
		_top.rotation = -part * 0.10
		_low.rotation = -part * 0.10
		if t > 0.42:
			shake = sin(t * 70.0) * 5.0 * exp(-(t - 0.42) * 9.0) * Settings.shake_scale()
	visible = t < GONE
	_world.position = _off + Vector2(0, shake)
	var zoom := 1.0 if _still else 1.0 + 0.035 * _seg(t, 0.5, 3.4)
	_stand(_top, _top_mat, 0.24, 0.78, 820.0, zoom, true)
	_stand(_low, _low_mat, 0.34, 0.86, -690.0, zoom, false)
	for n in _names:
		if not _still:
			n.rb.material.set_shader_parameter("open", 1.0 - pow(1.0 - _seg(t, n.at, n.at + 0.30), 3.0))
		n.rb.get_child(0).modulate.a = 1.0 if _still else _seg(t, n.at + 0.08, n.at + 0.24)
		n.rb.material.set_shader_parameter("boil", 0.0 if _still else float(int(t * 8.0) % 3))


## The figure slides in from its side and then leans slowly towards the player.
func _stand(box: Control, m: ShaderMaterial, a: float, b: float, from: float, zoom: float, boss: bool) -> void:
	var spot: Vector3 = box.get_meta("spot")
	var x := spot.x + (0.0 if _still else from * (1.0 - _back_out(_seg(t, a, b), 1.1)))
	var y := spot.y - (zoom - 1.0) * (200.0 if boss else 640.0)
	var k := spot.z * zoom
	m.set_shader_parameter("fig", Vector3(x, y, k))
	m.set_shader_parameter("t", 0.0 if _still else t)
	var fl: Vector2 = box.get_meta("flame")
	if fl != Vector2.ZERO:
		var beat := 0.85 if _still else (0.85 + 0.10 * sin(t * 13.0) + 0.05 * sin(t * 29.0)) * _seg(t, 0.8, 1.1)
		m.set_shader_parameter("flame", Vector3(x + (350.0 - fl.x if boss else fl.x - 350.0) * k, y + fl.y * k, beat))
