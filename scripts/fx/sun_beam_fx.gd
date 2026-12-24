extends "res://scripts/fx/vfx_kit.gd"
## Sun Beam (Ra, Item 14). Structure from the beam breakdowns (docs/art-references.md §11):
##   AIM          Ra's summoning circle (Aten rays, the six glyphs) turns over the column the finger holds;
##                a faint lane of falling light marks where the beam will land.
##   ANTICIPATION 0.28 s: the circle shrinks and spins up, light is sucked into its centre, a hot point swells.
##   CLIMAX       the beam slams down the whole column in 2 frames: white core, gold streaked body, soft veil;
##                an anamorphic flare at the origin, a shockwave on the floor, sparks and sand thrown up.
##   DISSIPATION  0.5 s: the beam narrows and is eaten away by the erosion texture, colour cools to ember,
##                embers drift up the column.
## Stones are not broken here: on_impact(plan) casts the spell; the plan breaks each stone as the light reaches it.

const Z := 0.3
const FLOOR := -12.0

const SoundMix = preload("res://scripts/sound_mix.gd")
const CHARGE_DB := -6.0         # constant charge bed under the aim (chosen Option C)
const CHARGE_LOOP_FROM := 0.7   # s: end of the rise; from here the body is a seamless 1.0 s loop
const CHARGE_LOOP_TO := 1.7

var game
var charge_player: AudioStreamPlayer
var _charge_tw: Tween
var _firing := false
var circle: MeshInstance3D
var circle2: MeshInstance3D
var lane: MeshInstance3D
var n_cols := 1          # columns the beam will burn (level 1: 1, levels 2-3: 2); the sun is sized to them
var col := 2.0           # centre of the burned span, in columns (x = col)
var target_col := 2.0
var spin := 0.6
var _t := 0.0
var _waiting: Array = []


func _when_unpaused(fn: Callable) -> void:
	if game != null and bool(game.paused):
		_waiting.append(fn)
		return
	fn.call()


func _charge_db() -> float:
	return CHARGE_DB + SoundMix.db("sun_beam_charge")


func setup(g) -> void:
	game = g
	speed = 1.35   # creator, 2026-12-08: the whole effect 1.35x faster
	charge_player = AudioStreamPlayer.new()
	if AudioServer.get_bus_index("SFX") >= 0:
		charge_player.bus = "SFX"
	charge_player.volume_db = _charge_db()
	add_child(charge_player)
	var cpath := "res://assets/audio/duat/sun_beam_charge.wav"
	if ResourceLoader.exists(cpath):
		var st: AudioStreamWAV = load(cpath).duplicate()
		# start -> increase (0..0.7 s) -> constant: loop the seamless 1.0 s body while aiming, until the shot
		st.loop_mode = AudioStreamWAV.LOOP_FORWARD
		st.loop_begin = int(round(CHARGE_LOOP_FROM * st.mix_rate))
		st.loop_end = int(round(CHARGE_LOOP_TO * st.mix_rate))
		charge_player.stream = st


## Starts the constant solar charge from its beginning (rise -> constant loop) if it is not already playing.
func charge_start() -> void:
	if charge_player == null or charge_player.stream == null:
		return
	if _charge_tw != null and _charge_tw.is_valid():
		_charge_tw.kill()
	charge_player.volume_db = _charge_db()
	if not charge_player.playing:
		charge_player.play(0.0)


## Resumes the charge straight inside the constant loop body (used when unpausing mid-aim).
func charge_resume() -> void:
	if charge_player == null or charge_player.stream == null or _firing:
		return
	if _charge_tw != null and _charge_tw.is_valid():
		_charge_tw.kill()
	charge_player.volume_db = _charge_db()
	if not charge_player.playing:
		charge_player.play(CHARGE_LOOP_TO - 0.01)


## Stops the charge with a short fade so it never clicks.
func charge_stop(fade := 0.06) -> void:
	if charge_player == null or not charge_player.playing:
		return
	if _charge_tw != null and _charge_tw.is_valid():
		_charge_tw.kill()
	if fade <= 0.0:
		charge_player.stop()
		charge_player.volume_db = _charge_db()
		return
	_charge_tw = create_tween().set_ignore_time_scale(true)
	_charge_tw.tween_property(charge_player, "volume_db", -40.0, fade)
	_charge_tw.tween_callback(func() -> void:
		charge_player.stop()
		charge_player.volume_db = _charge_db())


## Centre x of the span that a beam aimed at column c will hit (same clamp as SpellController.sun_beam_cols).
func _span_centre(c: int) -> float:
	var start := clampi(c, 0, maxi(0, Board.COLS - n_cols))
	return float(start) + n_cols * 0.5


func _sun_size() -> float:
	return 2.2 if n_cols <= 1 else 3.3


func _process(delta: float) -> void:
	var rd := delta / maxf(0.05, Engine.time_scale)
	_t += rd
	col = lerpf(col, target_col, 1.0 - exp(-rd * 16.0))
	if is_instance_valid(circle):
		circle.position.x = col
		circle.rotation.z -= rd * spin   # aim visuals keep their own pace (only the cast is 1.35x)
		circle2.position.x = col
		circle2.rotation.z += rd * spin * 0.45
	if is_instance_valid(lane):
		lane.position.x = col
	if not _waiting.is_empty() and game != null and not bool(game.paused):
		var pending: Array = _waiting
		_waiting = []
		for fn in pending:
			var f: Callable = fn
			f.call()


func aim_show(c: int, cols := 1) -> void:
	aim_hide()
	_firing = false
	charge_start()
	n_cols = maxi(1, cols)
	target_col = _span_centre(c)
	col = target_col
	spin = 0.6
	var sz := _sun_size()
	var m := material(T_CIRCLE, GOLD, {"bands": 4.0})
	circle = quad(Vector2(sz, sz), m, Vector3(col, -0.55, Z + 1.3))
	var m2 := material(T_CIRCLE, EMBER, {})
	circle2 = quad(Vector2(sz * 1.4, sz * 1.4), m2, Vector3(col, -0.55, Z + 1.25))
	setp(circle2, "alpha", 0.0)
	setp(circle, "alpha", 0.0)
	anim(0.35 * speed, func(k: float) -> void:
		if is_instance_valid(circle):
			circle.scale = Vector3.ONE * lerpf(0.4, 1.0, k)
			setp(circle, "alpha", k)
			setp(circle, "intensity", 2.0)
			setp(circle2, "alpha", k * 0.28)
	, 0.0, Tween.EASE_OUT, Tween.TRANS_BACK)
	var lm := material(T_STREAK, GOLD, {"uv_scale": Vector2(1.0 * n_cols, 3.0), "pan": Vector2(0.0, 0.35) / speed, "edge_fade_v": 0.15})
	lane = quad(Vector2(0.95 * n_cols, 12.0), lm, Vector3(col, -6.0, Z + 0.6))
	setp(lane, "alpha", 0.0)
	anim(0.4 * speed, func(k: float) -> void:
		if is_instance_valid(lane):
			setp(lane, "alpha", 0.4 * k))


func aim_move(c: int) -> void:
	target_col = _span_centre(c)


func aim_hide() -> void:
	for n in [circle, circle2, lane]:
		if is_instance_valid(n):
			n.queue_free()
	circle = null
	circle2 = null
	lane = null
	if not _firing:
		charge_stop()   # timeout / failed aim / leaving the aim ends the charge; during the shot it stops at the climax


func fire(cols: Array, bottom_row: bool, on_impact: Callable) -> void:
	if not is_instance_valid(circle):
		aim_show(int(cols[0]), cols.size())
	_firing = true   # charge keeps looping through the 0.28 s anticipation and is cut at the climax
	target_col = float(cols[0]) + cols.size() * 0.5
	var c_circle := circle
	var c_circle2 := circle2
	var c_lane := lane
	circle = null
	circle2 = null
	lane = null
	var origin := Vector3(target_col, -0.55, Z + 1.3)
	# ---- ANTICIPATION: the circle tightens and spins up, light pours into its centre
	var charge := 0.28
	var core_pt := quad(Vector2(1.6, 1.6) * (_sun_size() / 2.2), material(T_SPARK, CORE, {"billboard": true}), origin + Vector3(0, 0, 0.05))
	anim(charge, func(k: float) -> void:
		if is_instance_valid(c_circle):
			c_circle.position.x = origin.x
			c_circle2.position.x = origin.x
			c_circle.scale = Vector3.ONE * lerpf(1.0, 0.72, k)
			c_circle.rotation.z -= 0.25 * k
			setp(c_circle, "intensity", lerpf(2.0, 2.5, k))
			c_circle2.scale = Vector3.ONE * lerpf(1.0, 0.6, k)
		core_pt.scale = Vector3.ONE * lerpf(0.1, 1.0, k * k)
		setp(core_pt, "intensity", lerpf(0.4, 1.5, k))
		if is_instance_valid(c_lane):
			setp(c_lane, "alpha", lerpf(0.22, 0.5, k))
	, 0.0, Tween.EASE_IN, Tween.TRANS_QUAD)
	burst(origin, 26, {"kind": "glow", "radius": 1.6, "v0": 0.0, "v1": 0.0, "radial": -14.0, "gravity": Vector3.ZERO,
		"damp": 0.0, "life": charge, "explosiveness": 0.6, "grad": CORE, "size": 0.16, "shape": ParticleProcessMaterial.EMISSION_SHAPE_SPHERE_SURFACE})
	later(charge, func() -> void:
		_when_unpaused(func() -> void:
			core_pt.queue_free()
			if is_instance_valid(c_lane):
				c_lane.queue_free()
			_climax(origin, cols, bottom_row, on_impact, c_circle, c_circle2)))


## The laser travels: its head runs down the column (DESCEND), every stone breaks as the head passes it, the
## beam burns at full width for a beat (HOLD), then closes horizontally (CLOSE): it pinches in from both sides to
## a thread and flashes out. The circle above, Ra's source, only fades once the light has left it.
const DESCEND := 0.34
const HOLD := 0.22
const CLOSE := 0.38


func _climax(origin: Vector3, cols: Array, bottom_row: bool, on_impact: Callable, c_circle, c_circle2) -> void:
	_firing = false
	charge_stop(0.05)
	var top_y := origin.y
	var span := top_y - FLOOR
	var head_at := func(k: float) -> float: return k * k * (3.0 - 2.0 * k) * 0.35 + k * 0.65   # fast, still eased
	var plan := {}
	for c in cols:
		for r in Board.ROWS:
			var frac := clampf((top_y + (r + 0.5)) / span, 0.0, 1.0)
			plan[Vector2i(c, r)] = {"style": 4, "delay": (DESCEND * frac + 0.01) / speed}
	if bottom_row:
		var last: int = cols.back()
		for c in Board.COLS:
			var p := Vector2i(c, Board.ROWS - 1)
			if not plan.has(p):
				plan[p] = {"style": 4, "delay": (DESCEND + 0.06 + absi(c - last) * 0.035) / speed}
	on_impact.call(plan)
	game._sfx("sun_beam_fire", 1.0, 0.0)   # chosen Option B (9th batch): laser that glides down and narrows
	var width := float(cols.size())
	var x := origin.x
	var top := Vector3(x, top_y, Z + 0.8)
	var bot := Vector3(x, FLOOR, Z + 0.8)
	# the first few percent fade in, so the beam never shows a cut edge across the circle
	var veil := tube(top, bot, 0.66 * width, material(T_STREAK, GOLD, {"uv_scale": Vector2(2.0, 1.5), "pan": Vector2(0.0, 3.2),
		"fresnel_power": 1.6, "fade_top": 0.04}))
	var body := tube(top, bot, 0.5 * width, material(T_STREAK, GOLD, {"uv_scale": Vector2(3.0, 2.0), "pan": Vector2(0.15, 2.4),
		"mask2": T_EROSION, "mask2_amount": 0.6, "uv2_scale": Vector2(1.0, 3.0), "pan2": Vector2(0.0, 1.6), "fresnel_power": 0.7,
		"bands": 5.0, "fade_top": 0.03}))
	var core := tube(top, bot, 0.2 * width, material(T_STREAK, CORE, {"uv_scale": Vector2(2.0, 1.0), "pan": Vector2(0.0, 4.5),
		"fresnel_power": 0.8, "fade_top": 0.02}))
	# Ra's disc lights up inside the circle: the beam's rounded top, so the laser pours out of the sun itself
	var disc := quad(Vector2.ONE * (1.25 * width), material(T_DISC, GOLD, {"bands": 5.0}), Vector3(x, top_y, Z + 1.32))
	var disc_core := quad(Vector2.ONE * (0.6 * width), material(T_SPARK, CORE, {}), Vector3(x, top_y, Z + 1.34))
	setp(disc, "intensity", 0.0)
	anim(0.12, func(k: float) -> void:
		disc.scale = Vector3.ONE * lerpf(0.3, 1.0, k)
		setp(disc, "intensity", lerpf(0.3, 0.85, k))
		setp(disc_core, "intensity", lerpf(0.3, 0.7, k)))
	var layers := [veil, body, core]
	for l in layers:
		setp(l, "clip_b", 0.0)
		setp(l, "clip_a", -1.0)
	setp(veil, "intensity", 1.4)
	setp(body, "intensity", 2.2)
	setp(core, "intensity", 3.0)
	# the head: a white-hot point with a flare, riding the front of the laser
	var head := quad(Vector2(1.6, 1.6), material(T_SPARK, CORE, {"billboard": true}), top + Vector3(0, 0, 0.15))
	var head_fl := quad(Vector2(3.2 * width, 0.9), material(T_FLARE, CORE, {}), top + Vector3(0, 0, 0.2))
	var last_spark := [0.0]
	anim(DESCEND, func(k: float) -> void:
		var h: float = head_at.call(k)
		for l in layers:
			setp(l, "clip_b", h)
		var y := lerpf(top_y, FLOOR, h)
		head.position.y = y
		head_fl.position.y = y
		setp(head, "intensity", 3.0)
		setp(head_fl, "intensity", 2.2)
		if h - last_spark[0] > 0.12:
			last_spark[0] = h
			burst(Vector3(x, y, Z + 0.9), 8, {"kind": "spark", "dir": Vector3(0, 0.3, 0), "spread": 180.0, "v0": 3.0, "v1": 7.0,
				"gravity": Vector3(0, -8, 0), "life": 0.32, "grad": CORE, "quad": Vector2(0.04, 0.4), "radius": 0.3 * width})
			game._shake(0.12)
	, 0.0, Tween.EASE_IN, Tween.TRANS_LINEAR)
	# the head hits the floor: hit-stop, shake, shockwave
	later(DESCEND, func() -> void:
		_when_unpaused(func() -> void:
			game._hitstop(0.06)
			game._shake(0.6)
			game._sfx("sun_beam_impact", 1.0, -1.0)   # chosen Option A: light explosion on the floor
			anim(0.2, func(k: float) -> void:
				head.scale = Vector3.ONE * lerpf(1.6, 0.0, k)
				head_fl.scale = Vector3(lerpf(1.6, 0.2, k), lerpf(1.4, 0.2, k), 1.0))
			free_after(head, 0.25)
			free_after(head_fl, 0.25)
			_floor_hit(Vector3(x, FLOOR + 0.35, Z + 0.7), x, width)
			if bottom_row:
				_floor_sweep(cols)))
	# burning at full width, the beam throbs
	anim(DESCEND + HOLD, func(k: float) -> void:
		var w := 1.0 + 0.12 * sin(k * 40.0) * (1.0 - k)
		for l in layers:
			l.scale = Vector3(w, 1.0, w))
	# closing horizontally: the laser pinches in from both sides to a thread down the whole column, the core last,
	# and the thread flashes out
	anim(CLOSE, func(k: float) -> void:
		var w := 1.0 - k * k
		veil.scale = Vector3(maxf(0.001, w * w), 1.0, maxf(0.001, w * w))
		body.scale = Vector3(maxf(0.001, w), 1.0, maxf(0.001, w))
		core.scale = Vector3(maxf(0.001, lerpf(1.0, 0.25, k)), 1.0, maxf(0.001, lerpf(1.0, 0.25, k)))
		setp(core, "intensity", 3.0 * (1.0 - smoothstep(0.75, 1.0, k)))
		setp(veil, "intensity", 1.4 * (1.0 - k))
		disc.scale = Vector3(maxf(0.001, w), 1.0, 1.0)
		disc_core.scale = Vector3(maxf(0.001, lerpf(1.0, 0.25, k)), 1.0, 1.0)
		setp(disc, "intensity", 0.85 * (1.0 - smoothstep(0.6, 1.0, k)))
		setp(disc_core, "intensity", 0.7 * (1.0 - smoothstep(0.75, 1.0, k)))
	, DESCEND + HOLD, Tween.EASE_IN, Tween.TRANS_LINEAR)
	var total := DESCEND + HOLD + CLOSE
	for l in layers + [disc, disc_core]:
		free_after(l, total + 0.05)
	# Ra's circle stays lit while its light is out, and fades only after the beam has closed
	if is_instance_valid(c_circle):
		anim(total + 0.3, func(k: float) -> void:
			var fade := smoothstep(0.78, 1.0, k)   # only after the beam has closed (CLOSE ends at ~0.76)
			c_circle.scale = Vector3.ONE * lerpf(0.78, 1.15, smoothstep(0.75, 1.0, k))
			c_circle.rotation.z -= 0.08
			setp(c_circle, "intensity", lerpf(2.5, 1.5, minf(1.0, k * 3.0)) * (1.0 - fade))
			setp(c_circle, "erode", fade)
			c_circle2.rotation.z += 0.04
			setp(c_circle2, "alpha", 0.45 * (1.0 - fade))
		, 0.0, Tween.EASE_IN_OUT, Tween.TRANS_LINEAR)
		free_after(c_circle, total + 0.35)
		free_after(c_circle2, total + 0.35)
	# origin flare at the moment of the shot
	var flare := quad(Vector2(3.2, 0.9), material(T_FLARE, GOLD, {}), origin + Vector3(0, 0, 0.1))
	anim(0.3, func(k: float) -> void:
		flare.scale = Vector3(lerpf(1.2, 0.5, k), lerpf(1.0, 0.3, k), 1.0)
		setp(flare, "intensity", lerpf(1.3, 0.0, k)))
	free_after(flare, 0.4)


func _floor_hit(foot: Vector3, x: float, width: float) -> void:
	var ring := quad(Vector2(2.0, 2.0), material(T_RING, GOLD, {}), foot)
	ring.rotation.x = deg_to_rad(-72.0)
	anim(0.45, func(k: float) -> void:
		ring.scale = Vector3.ONE * lerpf(0.4, 2.6, k)
		setp(ring, "intensity", lerpf(2.0, 0.0, k))
		setp(ring, "erode", k * 0.8))
	free_after(ring, 0.5)
	var crown := quad(Vector2(3.0, 1.2), material(T_FLARE, GOLD, {}), foot + Vector3(0, 0.1, 0.1))
	anim(0.3, func(k: float) -> void:
		setp(crown, "intensity", lerpf(2.2, 0.0, k)))
	free_after(crown, 0.35)
	burst(foot, 46, {"kind": "spark", "dir": Vector3(0, 1, 0), "spread": 70.0, "v0": 5.0, "v1": 11.0, "gravity": Vector3(0, -14, 0),
		"damp": 1.0, "life": 0.6, "grad": GOLD, "quad": Vector2(0.05, 0.55), "radius": 0.3})
	burst(foot, 18, {"kind": "dust", "dir": Vector3(0, 1, 0), "spread": 85.0, "v0": 1.5, "v1": 3.5, "gravity": Vector3(0, -2, 0),
		"damp": 2.5, "life": 0.9, "grad": SAND, "size": 0.9, "radius": 0.4})
	# sparks peel off the sides of the column as it lands
	for k in 3:
		var y := lerpf(-1.5, FLOOR + 1.0, float(k) / 2.0)
		burst(Vector3(x, y, Z + 0.8), 10, {"kind": "spark", "dir": Vector3(0, 0.2, 0), "spread": 180.0, "v0": 3.0, "v1": 6.0,
			"gravity": Vector3(0, -6, 0), "life": 0.35, "grad": CORE, "quad": Vector2(0.04, 0.35), "radius": 0.25})
	# embers drift up the emptied column
	later(0.25, func() -> void:
		burst(Vector3(x, -6.0, Z + 0.7), 28, {"kind": "glow", "shape": ParticleProcessMaterial.EMISSION_SHAPE_BOX,
			"box": Vector3(0.4 * width, 5.5, 0.1), "dir": Vector3(0, 1, 0), "spread": 15.0, "v0": 0.4, "v1": 1.2,
			"gravity": Vector3(0, 0.6, 0), "damp": 0.5, "life": 1.1, "explosiveness": 0.4, "grad": EMBER, "size": 0.14}))


## Level 3: the last column's light runs along the floor row both ways.
func _floor_sweep(cols: Array) -> void:
	var last: float = float(cols.back()) + 0.5
	var y := -(Board.ROWS - 0.5)
	for dir in [-1.0, 1.0]:
		var end_x := 0.0 if dir < 0.0 else float(Board.COLS)
		var b := tube(Vector3(last, y, Z + 0.8), Vector3(end_x, y, Z + 0.8), 0.38, material(T_STREAK, GOLD,
			{"uv_scale": Vector2(2.0, 1.0), "pan": Vector2(0.0, 3.0), "fresnel_power": 1.2, "edge_fade_v": 0.05}))
		b.rotation.z = -dir * PI * 0.5
		b.position = Vector3((last + end_x) * 0.5, y, Z + 0.8)
		anim(0.5, func(k: float) -> void:
			b.scale = Vector3(1.0, clampf(k * 4.0, 0.0, 1.0), 1.0)
			setp(b, "intensity", lerpf(2.2, 0.6, k))
			setp(b, "erode", smoothstep(0.3, 1.0, k)))
		free_after(b, 0.55)
	game._shake(0.35)
