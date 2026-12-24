extends "res://scripts/fx/vfx_kit.gd"
## The four curses of Ra (GDD §8.4) as the player sees them: each one leaves his hands as gold fire (scripts/fx/ra_comets.gd,
## ra_falcon.gd) and then works ON the stones. The rules live in scripts/board.gd ("Curses of Ra"); what is on the screen follows
## the state of the board, so a resumed fight shows the curse it was closed on. Created by boss_fight when the boss is Ra.
##   zenith   the noon sun of the Sun Beam opens over a column, sand climbs its three highest stones, the beam falls on them
##   sunrise  dawn grows from the foot of the well, stone by stone, and lifts the whole stack
##   eye      the Eye opens (scripts/fx/ra_eye.gd); a move without a match gets its look: the stone turns to rock
##   falcon   the bird stoops over the stones and takes part of the player's fullest spell

const Comets := preload("res://scripts/fx/ra_comets.gd")
const Eye := preload("res://scripts/fx/ra_eye.gd")
const Falcon := preload("res://scripts/fx/ra_falcon.gd")
const SoundMix := preload("res://scripts/sound_mix.gd")

const STEAL := 0.4               # share of the charge that the falcon takes
const STEAL_MIN := 10.0          # charge a spell needs to be worth its flight
const Z := 0.3
const TOP := -0.55               # height of the noon sun, as in the Sun Beam
const FALL := 0.17               # s of the beam from the sun to the last marked stone: it leaves that much before its time
const EYE_AT := Vector2(240, 94)     # centre of the almond, in board px: under the portraits, over the xN of the river
const DAWN := preload("res://scripts/fx/ra_dawn.gdshader")
const FOOT := -12.0
const STILL := [Vector3.ZERO, 0.0, 1.0]
const VEIL := Color(0.24, 0.075, 0.02)     # dusk of ember behind the gold fire (Anubis has a night blue one)

var game
var fight                        # scripts/boss_fight.gd
var flyer: Control               # comets or falcon in the air
var eye: Control
var charge: AudioStreamPlayer    # the charge of the Sun Beam, under the noon sun
var _sun: MeshInstance3D
var _sun2: MeshInstance3D
var _lane: MeshInstance3D
var _sun_t := 0.0
var _depth := 3.0                # how deep the marked stones go, in cells
var _fired := false
var _dawn: Array = []            # the sun behind the stones, and the flames before the lowest ones
var _light := 0.0                # 0..1 light of the dawn on the stones
var _dawn_t := 0.0
var _wave := 99.0                # s since the stack was lifted
var _look := Vector2(-99, -99)   # what the Eye looks at, in cells


func setup(p_game, p_fight) -> void:
	game = p_game
	fight = p_fight
	speed = 1.35     # the tempo of Ra's own spells
	charge = AudioStreamPlayer.new()
	if AudioServer.get_bus_index("SFX") >= 0:
		charge.bus = "SFX"
	charge.stream = game.sfx.get("sun_beam_charge")
	add_child(charge)
	game.board.zenith_fell.connect(_on_zenith_fell)
	game.board.sunrise_ended.connect(_on_sunrise_ended)
	game.board.eye_struck.connect(_on_eye_struck)


## The falcon needs something to take; the other curses always work.
func can_cast(curse: String) -> bool:
	return curse != "falcon" or richest_spell() != ""


## The player's fullest spell. One being drawn is in the player's hands: the falcon cannot take from it.
func richest_spell() -> String:
	var best := ""
	var most := STEAL_MIN
	for sid in game.spells.order:
		var c: float = game.spells.get_charge(sid)
		if sid != game.spells.aiming_spell and c > most:
			most = c
			best = sid
	return best


func release(curse: String) -> void:
	var b = game.board
	match curse:
		"zenith":
			var c: int = b.pick_zenith_col()
			if c >= 0:
				_throw([Vector2(Board.CELL * (c + 0.5), -TOP * Board.CELL)], _land_zenith.bind(c))
		"sunrise":
			_throw([Vector2(Board.CELL * 0.7, Board.CELL * 11.7), Vector2(Board.CELL * 5.3, Board.CELL * 11.7)], _land_sunrise)
		"eye":
			_throw([EYE_AT], _land_eye)
		"falcon":
			_send_falcon()


## Gold comets over the HUD, one per point of the board.
func _throw(points: Array, land: Callable) -> void:
	var well: Transform2D = _hud() * game.board.get_global_transform_with_canvas()
	flyer = Comets.new()
	flyer.land = land
	_over_cards(flyer)
	game._sfx("sun_beam_fire", 1.25, -8.0)
	flyer.setup(game, _hands(), points.map(func(p: Vector2) -> Vector2: return well * p))
	fight.comets = flyer


func _hud() -> Transform2D:
	return game.callouts.get_global_transform_with_canvas().affine_inverse()


func _hands() -> Vector2:
	return _hud() * (fight._portrait_px() + Vector2(0, 46))


## Over the cards, under the aims, the notices and the panels, as the comets of the blue mummies.
func _over_cards(c: Control) -> void:
	game.hud.add_child(c)
	game.hud.move_child(c, game.aim_overlay.get_index())


func clear() -> void:
	for c in [flyer, eye]:
		if is_instance_valid(c):
			c.queue_free()
	charge.stop()
	_drop_sun(0.12)
	_light = 0.0
	_wave = 99.0
	_draw_dawn(0.0)


# =====================================================================================================
# Landings
# =====================================================================================================

func _land_zenith(c: int) -> void:
	if game.board.zenith(c).is_empty() and game.board.zenith(game.board.pick_zenith_col()).is_empty():
		return
	fight._hurt_player(0.16)


func _land_sunrise() -> void:
	game.board.sunrise()
	game._sfx("sun_full", 0.8, -4.0)
	fight._hurt_player(0.18)


func _land_eye() -> void:
	game.board.open_eye()
	game._sfx("sun_ding", 0.72, -1.0)
	fight._hurt_player(0.20)


func _send_falcon() -> void:
	var sid := richest_spell()
	if sid == "":
		sid = game.spells.order[0]   # the charge was spent while he wound up: the bird still comes, and finds nothing
	var i: int = game.spells.order.find(sid)
	var card: Vector2 = _hud() * (game.left_pillar.get_global_transform_with_canvas() * Vector2(game.SPELL_X, game.SPELL_Y0 + i * game.SPELL_DY))
	flyer = Falcon.new()
	flyer.land = _land_falcon.bind(sid, flyer)
	_over_cards(flyer)
	flyer.fly(game, _hands(), card, game._sym_color(int(Data.spell_def(sid).symbol)))
	fight.comets = flyer
	game._sfx("cutin", 1.3, -7.0)
	game.spell_tilt[i] = 1.0


func _land_falcon(sid: String, bird: Control) -> void:
	var st: Dictionary = game.spells.spells[sid]
	var i: int = game.spells.order.find(sid)
	fight._call_out()
	game._sfx("sun_beam_impact", 1.35, -5.0)
	if game.spells.aiming_spell == sid or float(st.charge) <= STEAL_MIN:
		game._shake(0.12)      # cast in time, or being drawn right now: there is nothing on the card to take
		return
	st.charge = float(st.charge) * (1.0 - STEAL)
	bird.stole = true
	game.spell_pulse[i] = 1.35
	game.spell_tilt[i] = -1.0
	fight._hurt_player(0.42)


func _on_zenith_fell(col: int, cells: Array) -> void:
	charge.stop()
	if not _fired:
		_beam(col)
	_drop_sun(0.55)
	if cells.is_empty():
		game._shake(0.10)      # every stone got away: the light falls on nothing
		return
	for cell in cells:
		var at := _cell(cell)
		var P = game.pieces.get(game.board.grid[cell.y][cell.x].uid)
		if P != null:
			P.freed = 0.12
			P.land = 0.28
			P.land_amp = 1.5
		burst(at + Vector3(0, 0, 0.4), 12, {"kind": "dust", "dir": Vector3(0, 0.6, 0.4), "spread": 80.0, "v0": 1.2, "v1": 3.2,
			"gravity": Vector3(0, -4, 0), "damp": 2.2, "life": 0.8, "grad": SAND, "size": 0.62, "radius": 0.35})
		game._sand_burst(at, 16, 1.2)
	game._sfx("sun_beam_impact", 1.1, -3.0)
	game._sfx("sand_crumble", 0.9, -2.0)
	fight._hurt_player(0.40)


func _on_sunrise_ended(rose: bool) -> void:
	if not rose:
		return
	_wave = 0.0
	for c in Board.COLS:
		burst(Vector3(c + 0.5, FOOT + 0.25, Z + 0.7), 12, {"kind": "spark", "dir": Vector3(0, 1, 0), "spread": 26.0, "v0": 5.0,
			"v1": 11.0, "gravity": Vector3(0, -9, 0), "damp": 1.0, "life": 0.6, "grad": GOLD, "quad": Vector2(0.06, 0.6), "radius": 0.35})
		burst(Vector3(c + 0.5, FOOT + 0.1, Z + 0.6), 4, {"kind": "dust", "dir": Vector3(0, 1, 0), "spread": 70.0, "v0": 1.0, "v1": 2.6,
			"gravity": Vector3(0, -2, 0), "damp": 2.2, "life": 0.9, "grad": SAND, "size": 0.9, "radius": 0.35})
	game._sfx("raise", 0.7, 0.0)
	game._sfx("sun_beam_impact", 0.8, -4.0)
	fight._hurt_player(0.46)


func _on_eye_struck(cell: Vector2i) -> void:
	if not is_instance_valid(eye):
		_open_eye()
	eye.strike(eye.to_layer(game.board.cell_center(cell)))
	var at := _cell(cell)
	fight.fx.ring(at, GOLD, 2.3)
	fight.fx.sparks(at, Color(1.0, 0.62, 0.20), 14, 1.1)
	for i in 8:
		game._seal_chip(at + Vector3(randf_range(-0.4, 0.4), randf_range(-0.4, 0.4), 0.35), Vector3(randf_range(-1.6, 1.6), randf_range(0.4, 2.4), 0.6),
			randf_range(0.4, 0.8), randf_range(0.07, 0.13), Color(0.42, 0.38, 0.35))
	var P = game.pieces.get(game.board.grid[cell.y][cell.x].uid)
	if P != null:
		P.freed = 0.12
		P.land = 0.28
		P.land_amp = 1.6
	game._sfx("sun_beam_impact", 1.5, -6.0)
	game._sfx("slam", 1.15, -4.0)
	fight._hurt_player(0.30)


func _cell(cell: Vector2i) -> Vector3:
	return Vector3(cell.x + 0.5, -(cell.y + 0.5) + game.board.rise_offset / Board.CELL, Z)


# =====================================================================================================
# What stays on the screen while a curse works
# =====================================================================================================

func _process(delta: float) -> void:
	if game == null:
		return
	var still: bool = game.paused or game.choosing_upgrade or game.game_over or game.spells.ankh_phase != ""
	charge.stream_paused = still
	if still:
		return
	var b = game.board
	_wave += delta
	_update_sun(delta)
	var want := 0.0
	if b.sunrise_t > 0.0:
		want = 1.0 - b.sunrise_t / Board.SUNRISE_TIME
	elif b.sunrise_wait > 0.0:
		want = 0.86 + 0.14 * sin(game.time * 9.0)
	if want > _light:
		_light = want
	elif _wave > 0.22:     # the blow is given in full light
		_light = move_toward(_light, want, delta * 2.4)
	_draw_dawn(delta)
	if b.eye_left > 0.0 and not is_instance_valid(eye):
		_open_eye()
	_look = Vector2(-99, -99)
	if is_instance_valid(eye) and b.eye_left > 0.0:
		_look = b.get_global_transform_with_canvas().affine_inverse() * (eye.get_global_transform_with_canvas() * eye.gaze) / Board.CELL


## 0..1: how much the dusk of the cast stays over the scene while the curse works.
func dusk() -> float:
	var b = game.board
	return 0.62 if b.zenith_col >= 0 or b.eye_left > 0.0 or b.sunrise_t > 0.0 or b.sunrise_wait > 0.0 else 0.0


func _open_eye() -> void:
	eye = Eye.new()
	_over_cards(eye)
	eye.setup(game, _hud() * game.board.get_global_transform_with_canvas() * EYE_AT)


## The noon sun over its column: the summoning circle of the Sun Beam tightens and spins faster as the two seconds run out.
func _update_sun(delta: float) -> void:
	var b = game.board
	if b.zenith_col < 0:
		return
	var x: float = b.zenith_col + 0.5
	if not is_instance_valid(_sun):
		_sun = quad(Vector2(2.3, 2.3), material(T_CIRCLE, GOLD, {"bands": 4.0}), Vector3(x, TOP, Z + 1.3))
		_sun2 = quad(Vector2(3.2, 3.2), material(T_CIRCLE, EMBER, {}), Vector3(x, TOP, Z + 1.25))
		_lane = quad(Vector2(1.0, 1.0), material(T_STREAK, GOLD, {"uv_scale": Vector2(1.0, 2.0), "pan": Vector2(0.0, 0.55), "edge_fade_v": 0.12}),
			Vector3(x, -3.0, Z + 0.6))
		_sun_t = 0.0
		_fired = false
		charge.volume_db = -6.0 + SoundMix.db("sun_beam_charge")
		charge.play()
	_sun_t += delta
	var k := clampf(1.0 - b.zenith_t / Board.ZENITH_TIME, 0.0, 1.0)
	var born := smoothstep(0.0, 0.22, _sun_t)
	_depth = 1.0
	for r in Board.ROWS:
		var s = b.grid[r][b.zenith_col]
		if s != null and bool(s.lit):
			_depth = r + 1.0
	var pulse := 0.5 + 0.5 * sin(_sun_t * (7.0 + 16.0 * k))
	_sun.position.x = x
	_sun.rotation.z -= delta * (1.0 + 9.0 * k * k)
	_sun.scale = Vector3.ONE * born * lerpf(1.05, 0.74, k * k)
	setp(_sun, "intensity", lerpf(1.9, 3.0, k))
	setp(_sun, "alpha", born)
	_sun2.position.x = x
	_sun2.rotation.z += delta * (0.5 + 3.0 * k)
	_sun2.scale = Vector3.ONE * born * lerpf(1.1, 0.7, k)
	setp(_sun2, "alpha", born * 0.35)
	var bottom: float = -_depth + float(b.rise_offset) / Board.CELL
	_lane.position = Vector3(x, (TOP + bottom) * 0.5, Z + 0.6)
	_lane.scale = Vector3(1.05, maxf(0.2, TOP - bottom), 1.0)
	setp(_lane, "alpha", born * lerpf(0.34, 0.62, k) * (0.8 + 0.2 * pulse))
	if not _fired and b.zenith_t <= FALL:
		_beam(b.zenith_col)


## The beam: the layers of the Sun Beam, only as long as the marked stones are deep.
func _beam(col: int) -> void:
	_fired = true
	var x := col + 0.5
	var foot := -_depth + 0.1
	var top := Vector3(x, TOP, Z + 0.8)
	var bot := Vector3(x, foot, Z + 0.8)
	game._sfx("sun_beam_fire", 1.15, -2.0)
	var veil := tube(top, bot, 0.66, material(T_STREAK, GOLD, {"uv_scale": Vector2(2.0, 0.6), "pan": Vector2(0.0, 3.2), "fresnel_power": 1.6, "fade_top": 0.04}))
	var body := tube(top, bot, 0.5, material(T_STREAK, GOLD, {"uv_scale": Vector2(3.0, 0.8), "pan": Vector2(0.15, 2.4), "mask2": T_EROSION,
		"mask2_amount": 0.6, "uv2_scale": Vector2(1.0, 1.2), "pan2": Vector2(0.0, 1.6), "fresnel_power": 0.7, "bands": 5.0, "fade_top": 0.03}))
	var core := tube(top, bot, 0.2, material(T_STREAK, CORE, {"uv_scale": Vector2(2.0, 0.5), "pan": Vector2(0.0, 4.5), "fresnel_power": 0.8, "fade_top": 0.02}))
	var layers := [[veil, 1.4], [body, 2.2], [core, 3.0]]
	var head := quad(Vector2(1.6, 1.6), material(T_SPARK, CORE, {"billboard": true}), top + Vector3(0, 0, 0.15))
	var flare := quad(Vector2(3.4, 0.9), material(T_FLARE, CORE, {}), top + Vector3(0, 0, 0.2))
	var glare := maxf(0.45, Settings.flash_scale())
	for l in layers:
		setp(l[0], "clip_a", -1.0)
		setp(l[0], "clip_b", 0.0)
		setp(l[0], "intensity", float(l[1]) * glare)
	anim(FALL * speed, func(k: float) -> void:
		for l in layers:
			setp(l[0], "clip_b", k * 1.02)
		head.position.y = lerpf(TOP, foot, k)
		flare.position.y = head.position.y
		setp(head, "intensity", 3.0 * glare)
		setp(flare, "intensity", 2.4 * glare), 0.0, Tween.EASE_IN, Tween.TRANS_QUAD)
	var hold := FALL * speed + 0.30
	anim(0.36, func(k: float) -> void:
		var w := maxf(0.001, 1.0 - k * k)
		veil.scale = Vector3(w * w, 1.0, w * w)
		body.scale = Vector3(w, 1.0, w)
		core.scale = Vector3(lerpf(1.0, 0.25, k), 1.0, lerpf(1.0, 0.25, k))
		setp(core, "intensity", 3.0 * glare * (1.0 - smoothstep(0.7, 1.0, k)))
		setp(veil, "intensity", 1.4 * glare * (1.0 - k))
		head.scale = Vector3.ONE * lerpf(1.3, 0.01, k)
		flare.scale = Vector3(lerpf(1.3, 0.1, k), lerpf(1.2, 0.1, k), 1.0), hold, Tween.EASE_IN, Tween.TRANS_LINEAR)
	for n in [veil, body, core, head, flare]:
		free_after(n, hold + 0.40)


func _drop_sun(dur: float) -> void:
	if not is_instance_valid(_sun):
		return
	var a := _sun
	var c := _sun2
	_sun = null
	_sun2 = null
	_lane.queue_free()
	_lane = null
	anim(dur, func(k: float) -> void:
		if is_instance_valid(a) and is_instance_valid(c):
			setp(a, "intensity", 2.6 * (1.0 - k))
			setp(a, "erode", k)
			a.scale = Vector3.ONE * lerpf(0.75, 1.15, k)
			setp(c, "alpha", 0.35 * (1.0 - k)))
	free_after(a, dur + 0.05)
	free_after(c, dur + 0.05)


## Dawn at the foot of the well: the sun comes up behind the stones, and its fire licks the lowest ones from the front.
func _draw_dawn(delta: float) -> void:
	if _light <= 0.001 and _wave > 0.9:
		for d in _dawn:
			d.queue_free()
		_dawn.clear()
		return
	if _dawn.is_empty():
		_dawn_t = randf() * 20.0
		for front in [0.0, 1.0]:
			var m := ShaderMaterial.new()
			m.shader = DAWN
			var sz := Vector2(6.0, 8.6) if front < 0.5 else Vector2(6.0, 2.6)
			m.set_shader_parameter("noise_tex", load(Eye.NOISE))
			m.set_shader_parameter("cells", sz)
			m.set_shader_parameter("front", front)
			_dawn.append(quad(sz, m, Vector3(3.0, FOOT + sz.y * 0.5 - 0.6, -0.35 if front < 0.5 else Z + 0.62)))
	_dawn_t += delta * (0.45 if Settings.reduce_motion() else 1.0)
	var pop := exp(-_wave * 3.2) * (1.0 - smoothstep(0.6, 0.9, _wave)) if _wave < 0.9 else 0.0
	for d in _dawn:
		var m: ShaderMaterial = d.material_override
		m.set_shader_parameter("t", _dawn_t)
		m.set_shader_parameter("glare", Settings.flash_scale())
		m.set_shader_parameter("rise", _light)
		m.set_shader_parameter("pop", pop)


# =====================================================================================================
# The curse on the stone
# =====================================================================================================

## Extra pose of a stone and its own light: [offset, tilt, scale]. Called by game_3d._pose_piece after the stone's lights are set.
func pose(P: Dictionary, b, mi: GeometryInstance3D, r: int, c: int, delta: float) -> Array:
	var bird: Vector2 = flyer.over_board() if is_instance_valid(flyer) and flyer.has_method("over_board") else Vector2(-99, -99)
	if not bool(b.lit) and _light <= 0.001 and _wave > 0.7 and _look.x < -50.0 and bird.x < -50.0 and not P.get("shade", false):
		return STILL
	var calm := 0.35 if Settings.reduce_motion() else 1.0
	var off := Vector3.ZERO
	var tilt := 0.0
	var sc := 1.0
	var heat := 0.0
	var glow := 0.0
	var t: float = game.time
	if bool(b.lit) and b.s != Board.S.CLEAR:
		# noon: sand climbs the face from its foot, the carving burns and the stone shivers harder and harder
		var k: float = clampf(1.0 - game.board.zenith_t / Board.ZENITH_TIME, 0.0, 1.0)
		var amp := (0.006 + 0.034 * k * k) * calm
		off.x += sin(t * 61.0 + P.phase) * amp
		off.y += cos(t * 53.0 + P.phase * 1.7) * amp * 0.7
		tilt += sin(t * 47.0 + P.phase) * amp * 1.3
		sc *= 1.0 + 0.05 * smoothstep(0.7, 1.0, k)
		heat = 0.35 + 0.35 * k + 0.20 * sin(t * (8.0 + 20.0 * k))
		glow = 0.5 + 0.8 * k
		game._ip(mi, "sand_film", 1.0)
		game._ip(mi, "sand_wear", lerpf(0.86, 0.12, k))
		if randf() < delta * (10.0 + 30.0 * k):
			game._sand_grain(P.pos + Vector3(randf_range(-0.40, 0.40), randf_range(-0.40, 0.40), 0.40),
				Vector3(randf_range(-0.4, 0.4), randf_range(-1.1, -0.3), 0.2), randf_range(0.45, 0.85), randf_range(0.05, 0.10))
		if randf() < delta * 9.0:
			game._spark(P.pos + Vector3(randf_range(-0.4, 0.4), randf_range(0.1, 0.5), 0.35), Color(1.0, 0.70, 0.26),
				Vector3(randf_range(-0.2, 0.2), randf_range(0.7, 1.6), 0.1), randf_range(0.3, 0.6), randf_range(0.10, 0.18))
	if _light > 0.001:
		# dawn: the light climbs from row to row, and what it touches trembles
		var l := clampf(_light * 2.1 - float(Board.ROWS - 1 - r) * 0.15, 0.0, 1.0)
		heat = maxf(heat, l * 0.95)
		glow = maxf(glow, l * (0.75 + 0.25 * sin(t * 10.0 - r)))
		var amp2 := 0.022 * l * _light * calm
		off.x += sin(t * 57.0 + P.phase) * amp2
		off.y += cos(t * 63.0 + P.phase) * amp2
		if l > 0.3 and randf() < delta * 3.0 * l:
			game._spark(P.pos + Vector3(randf_range(-0.42, 0.42), randf_range(-0.2, 0.45), 0.38), Color(1.0, 0.74, 0.30),
				Vector3(randf_range(-0.2, 0.2), randf_range(1.2, 2.6), 0.1), randf_range(0.35, 0.7), randf_range(0.10, 0.18))
	if _wave < 0.7:
		# the lift: a blow of light runs up the stack and every stone is thrown off its seat
		var w := _wave - float(Board.ROWS - 1 - r) * 0.022
		if w > 0.0:
			var hit := exp(-w * 9.0)
			off.y += 0.20 * hit * sin(minf(w * 16.0, PI)) * calm
			sc *= 1.0 + 0.10 * hit * calm
			heat = maxf(heat, hit)
			game._ip(mi, "flash", 0.75 * exp(-w * 13.0) * Settings.flash_scale())
	if _look.x > -50.0:
		# the stones under the look of the Eye light up
		var d := Vector2(c + 0.5, r + 0.5).distance_to(_look)
		glow = maxf(glow, 0.9 * smoothstep(2.1, 0.2, d))
		heat = maxf(heat, 0.45 * smoothstep(1.8, 0.2, d))
	if bird.x > -50.0:
		# its shadow and its wind: the stones bend away as it passes over them
		var to := Vector2(c + 0.5, r + 0.5) - bird
		var near := smoothstep(2.6, 0.5, to.length())
		if near > 0.0:
			off += Vector3(to.normalized().x, -to.normalized().y, 0.0) * 0.10 * near * calm
			tilt -= signf(to.x) * 0.20 * near * calm
			sc *= 1.0 - 0.05 * near
			game._ip(mi, "dim", 0.55 * near)
			P.shade = true
	if bool(P.get("shade", false)) and bird.x < -50.0:
		P.shade = false
		game._ip(mi, "dim", 0.0)
	if heat > 0.0:
		game._ip(mi, "heat", heat)
	if glow > 0.0:
		game._ip(mi, "glow", glow)
	return [off, tilt, sc]
