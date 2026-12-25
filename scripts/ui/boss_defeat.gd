extends Control
## Defeat scene of a boss fight (GDD §8.4): in the middle of the screen the player's portrait, on its magic icon, charges
## the boss's portrait, on its defeat icon, and blows it into pieces of its own picture. `finished` then hands over to the
## victory of the fight. It runs in real time over a stopped board; a tap after the hit skips the rest.

signal finished

const T_IN := 0.34               # both portraits leave the HUD for the middle
const T_WIND := 0.50             # the player draws back and gathers its magic
const T_LUNGE := 0.13
const T_HIT := T_IN + T_WIND + T_LUNGE
const FREEZE := 0.15             # hit-stop of the scene
const T_VICTORY := 0.55          # after the hit: the player changes to the victory icon
const T_END := 1.75              # after the hit
const T_OUT := 0.30
const SMALL_W := 155.0           # width of the art in the HUD (184 x 0.84)
const BIG_W := 318.0
const GRAVITY := 1500.0

var game
var boss_id := ""
var boss_tex := {}
var player_tex := {}
var from_player := Vector2.ZERO
var from_boss := Vector2.ZERO
var t := 0.0
var frozen := 0.0
var hit := false
var won := false
var ended := false
var shards: Array = []           # {pts, uv, c, p, v, r, w, z}
var sparks: Array = []           # {p, v, life, max, s, c}
var layer: CanvasLayer
var charge: AudioStreamPlayer
var vis := Vector2(720, 1280)
var cy := 600.0
var edge := PackedFloat32Array()
var _rng := RandomNumberGenerator.new()


func play(p_game, p_boss: String, p_tex: Dictionary, p_from_boss: Vector2) -> void:
	game = p_game
	boss_id = p_boss
	boss_tex = p_tex
	for e in ["spell", "victory"]:
		player_tex[e] = load(String((game.PORTRAIT_REACTIONS.get(game.god_id, {}) as Dictionary).get(e, game.PORTRAIT_REACTIONS["ra"][e])))
	from_boss = p_from_boss
	from_player = game.hudb_portrait.get_global_transform_with_canvas() * Vector2(76, 98)
	vis = game.get_viewport().get_visible_rect().size
	cy = vis.y * 0.46
	_rng.randomize()
	for i in 40:
		edge.append(_rng.randf_range(-7.0, 7.0))
	layer = CanvasLayer.new()
	layer.layer = 12
	game.add_child(layer)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	layer.add_child(self)
	game.hudb_portrait_slot.visible = false   # the portraits left the HUD: they are here now
	game._sfx("cutin", 1.0, -2.0)


func _gui_input(ev: InputEvent) -> void:
	var tap: bool = (ev is InputEventMouseButton and ev.pressed) or (ev is InputEventScreenTouch and ev.pressed)
	if tap and hit and t < T_HIT + T_END:
		t = T_HIT + T_END


func _process(delta: float) -> void:
	var dt := delta / maxf(0.05, Engine.time_scale)
	if frozen > 0.0:
		frozen -= dt
		queue_redraw()
		return
	var before := t
	t += dt
	if before < T_IN and t >= T_IN:
		_charge_sound()
	if t > T_IN and not hit:
		_gather(dt)
	if not hit and t >= T_HIT:
		t = T_HIT
		_strike()
	if hit and not won and t >= T_HIT + T_VICTORY:
		won = true
		game._sfx("phase", 1.0, -3.0)
	# the pieces open slowly, then fly: the eye has time to see the picture come apart
	var sdt := dt * lerpf(0.22, 1.0, smoothstep(0.08, 0.34, t - T_HIT))
	for s in shards:
		s.v.y += GRAVITY * sdt
		s.p += s.v * sdt
		s.r += s.w * sdt
	var i := 0
	while i < sparks.size():
		var s: Dictionary = sparks[i]
		s.life -= dt
		if s.life <= 0.0:
			sparks.remove_at(i)
			continue
		s.v *= 1.0 - minf(1.0, 2.6 * dt)
		s.p += s.v * dt
		i += 1
	var k := maxf(0.0, t - T_HIT)
	var amp: float = 26.0 * exp(-k * 5.5) * Settings.shake_scale() if hit else 0.0
	layer.offset = Vector2(sin(t * 91.0), cos(t * 77.0)) * amp
	if not ended and t >= T_HIT + T_END:
		ended = true
		game.hudb_portrait_slot.visible = true
		finished.emit()
	if t >= T_HIT + T_END + T_OUT:
		layer.queue_free()
	queue_redraw()


# =====================================================================================================
# Beats
# =====================================================================================================

func _accent() -> Color:
	return (game.HUDB_GODS.get(game.god_id, game.HUDB_GODS.ra) as Dictionary).acc


## Light runs into the player's hands while it draws back.
func _gather(dt: float) -> void:
	for i in int(dt * 150.0 + _rng.randf()):
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(150.0, 260.0)
		var at := _player_at() + Vector2(0, 40)
		sparks.append({"p": at + Vector2(cos(a), sin(a)) * r, "v": -Vector2(cos(a), sin(a)) * r * 4.2, "life": 0.3, "max": 0.3,
			"s": _rng.randf_range(4.0, 9.0), "c": _accent().lightened(0.45)})


## The gathering magic has its own player: its sound lasts 3.7 s and has to end with the blow.
func _charge_sound() -> void:
	charge = AudioStreamPlayer.new()
	charge.stream = game.sfx.get("sun_beam_charge")
	if AudioServer.get_bus_index("SFX") >= 0:
		charge.bus = "SFX"
	charge.volume_db = -3.0 + game.SoundMix.db("sun_beam_charge")
	layer.add_child(charge)
	charge.play()


func _strike() -> void:
	hit = true
	if charge != null:
		var tw := charge.create_tween().set_ignore_time_scale(true)   # a short fade, so it never clicks
		tw.tween_property(charge, "volume_db", -60.0, 0.05)
		tw.tween_callback(charge.stop)
	frozen = FREEZE if not Settings.reduce_motion() else 0.0
	_break_boss()
	var at := _contact()
	for i in 46:
		var a := _rng.randf_range(-1.25, 1.25)
		sparks.append({"p": at, "v": Vector2(cos(a), sin(a)) * _rng.randf_range(300.0, 1500.0), "life": _rng.randf_range(0.35, 0.9),
			"max": 0.9, "s": _rng.randf_range(5.0, 13.0), "c": _accent().lightened(_rng.randf_range(0.1, 0.7))})
	game._sfx("slam", 0.9, 1.0)
	game._sfx("shatter", 0.75, 0.0)
	game._sfx("anubis_duat_detonate", 1.0, -3.0)
	Settings.haptic(90, 1.0)


func _contact() -> Vector2:
	return _boss_at() + Vector2(-BIG_W * 0.36, 34)


## Cuts the boss's picture into cells that open like a web from the point of the hit.
func _break_boss() -> void:
	var size := Vector2(BIG_W, BIG_W * 491.0 / 368.0)
	var rect := PackedVector2Array([Vector2.ZERO, Vector2(size.x, 0), size, Vector2(0, size.y)])
	var o := _contact() - (_boss_at() - size * 0.5)
	const SECTORS := 13
	var radii := [0.0, 42.0, 112.0, 205.0, 620.0]
	var web := []
	for r in radii.size():
		var ringp := []
		for s in SECTORS:
			var a := TAU * (float(s) + _rng.randf_range(-0.28, 0.28)) / float(SECTORS)
			ringp.append(o + Vector2(cos(a), sin(a)) * float(radii[r]) * _rng.randf_range(0.82, 1.18))
		web.append(ringp)
	for r in radii.size() - 1:
		for s in SECTORS:
			var n := (s + 1) % SECTORS
			var cell := PackedVector2Array([web[r][s], web[r + 1][s], web[r + 1][n], web[r][n]])
			if r == 0:
				cell = PackedVector2Array([o, web[1][s], web[1][n]])
			for poly in Geometry2D.intersect_polygons(cell, rect):
				if poly.size() < 3 or Geometry2D.triangulate_polygon(poly).is_empty():
					continue
				var c := Vector2.ZERO
				for p in poly:
					c += p
				c /= poly.size()
				var pts := PackedVector2Array()
				var uv := PackedVector2Array()
				for p in poly:
					pts.append(p - c)
					uv.append(Vector2(1.0 - p.x / size.x, p.y / size.y))   # the boss is drawn mirrored
				var dir := (c - o).normalized()
				var near := clampf(1.0 - (c - o).length() / 330.0, 0.0, 1.0)
				var v := (dir + Vector2(0.12, -0.55)) * lerpf(300.0, 760.0, near) * _rng.randf_range(0.7, 1.3)
				shards.append({"pts": pts, "uv": uv, "p": _boss_at() - size * 0.5 + c, "v": v, "r": 0.0,
					"w": _rng.randf_range(-7.0, 7.0), "z": _rng.randf_range(-0.12, 0.42)})


# =====================================================================================================
# Poses
# =====================================================================================================

func _out_back(k: float) -> float:
	var u := k - 1.0
	return 1.0 + 2.4 * u * u * u + 1.4 * u * u


func _player_at() -> Vector2:
	var rest := Vector2(205, cy)
	if t < T_IN:
		return from_player.lerp(rest, _out_back(t / T_IN))
	if t < T_IN + T_WIND:
		var k := (t - T_IN) / T_WIND
		return rest + Vector2(-68.0 * (1.0 - pow(1.0 - k, 3.0)), 6.0 * k)
	if not hit:
		var k := (t - T_IN - T_WIND) / T_LUNGE
		return Vector2(lerpf(137.0, 262.0, k * k), cy + 6.0)
	var k := clampf((t - T_HIT) / 0.5, 0.0, 1.0)
	return Vector2(lerpf(262.0, 360.0, _out_back(k)), cy)


func _boss_at() -> Vector2:
	var k := _out_back(clampf(t / T_IN, 0.0, 1.0))
	var p := from_boss.lerp(Vector2(520, cy), k)
	if t > T_IN and not Settings.reduce_motion():
		var fear := clampf((t - T_IN) / T_WIND, 0.0, 1.0)
		p += Vector2(sin(t * 88.0), cos(t * 71.0)) * (2.0 + 5.0 * fear) * (0.0 if hit else 1.0)
	return p


# =====================================================================================================
# Drawing
# =====================================================================================================

func _sprite(tex: Texture2D, at: Vector2, w: float, rot := 0.0, flip := false, col := Color.WHITE, stretch := Vector2.ONE) -> void:
	var size := Vector2(w, w * float(tex.get_height()) / float(tex.get_width()))
	draw_set_transform(at, rot, Vector2(-stretch.x if flip else stretch.x, stretch.y))
	draw_texture_rect(tex, Rect2(-size * 0.5, size), false, col)
	draw_set_transform(Vector2.ZERO)


## A torn paper band across the screen between x0 and x1, slanted like the banners.
func _band(x0: float, x1: float, half_h: float, col: Color) -> void:
	if x1 - x0 < 2.0 or half_h < 12.0:
		return
	var up := PackedVector2Array()
	var dn := PackedVector2Array()
	for i in 20:
		var x := lerpf(x0, x1, float(i) / 19.0)
		var y := cy - (x - 360.0) * 0.075
		up.append(Vector2(x, y - half_h + edge[i]))
		dn.append(Vector2(x, y + half_h + edge[20 + i]))
	dn.reverse()
	up.append_array(dn)
	draw_colored_polygon(up, col)


func _draw() -> void:
	var out := clampf((t - T_HIT - T_END) / T_OUT, 0.0, 1.0)
	var a := clampf(t / 0.22, 0.0, 1.0) * (1.0 - out)
	var after := maxf(0.0, t - T_HIT) if hit else 0.0
	draw_rect(Rect2(Vector2(-60, -60), vis + Vector2(120, 120)), Color(0.035, 0.05, 0.085, 0.80 * a))
	# the two gods' colours meet in the middle; after the hit the player's takes the whole band
	var inn := 1.0 - pow(1.0 - clampf(t / T_IN, 0.0, 1.0), 3.0)
	var seam := lerpf(372.0, 800.0, 1.0 - pow(1.0 - clampf(after / 0.28, 0.0, 1.0), 3.0)) if hit else 372.0
	var half_h := 232.0 * (1.0 - out)
	_band(lerpf(-840.0, -60.0, inn) - 10.0, lerpf(-430.0, seam, inn), half_h + 9.0, Color(game.HUDB_CREAM, a))
	_band(lerpf(1150.0, seam, inn), lerpf(1560.0, 790.0, inn), half_h + 9.0, Color(game.HUDB_CREAM, a))
	_band(lerpf(-840.0, -60.0, inn), lerpf(-430.0, seam - 5.0, inn), half_h, Color(_accent().darkened(0.12), a))
	_band(lerpf(1150.0, seam + 5.0, inn), lerpf(1560.0, 790.0, inn), half_h, Color((game.HUDB_GODS.get(boss_id, game.HUDB_GODS.ra) as Dictionary).bg.darkened(0.25), a))
	_speed_lines(a, after)
	if not hit:
		var w0 := lerpf(SMALL_W, BIG_W, clampf(t / T_IN, 0.0, 1.0))
		_sprite(boss_tex["defeat"].tex, _boss_at(), w0, sin(t * 63.0) * 0.03 * clampf(t - T_IN, 0.0, 1.0), true)
	elif frozen > 0.0:
		_draw_shards(1.0)
	_draw_player(1.0 - out)
	if hit and frozen <= 0.0:
		_draw_shards(1.0 - clampf((after - 0.85) / 0.6, 0.0, 1.0))
	for s in sparks:
		var k: float = s.life / s.max
		draw_circle(s.p, s.s * (0.3 + 0.7 * k), Color(s.c, clampf(k * 1.6, 0.0, 1.0) * (1.0 - out)), true, -1.0, true)
	if hit:
		_draw_impact(after)


func _speed_lines(a: float, after: float) -> void:
	var c := _contact() if hit else Vector2(372, cy)
	var gain := clampf((t - T_IN) / T_WIND, 0.0, 1.0) * 0.16 if not hit else 0.55 * exp(-after * 2.2)
	if gain < 0.01 or Settings.reduce_motion():
		return
	for i in 26:
		var ang := TAU * (float(i) + 0.5 * sin(float(i) * 12.9 + floorf(t * 14.0))) / 26.0
		var d := Vector2(cos(ang), sin(ang))
		var n := Vector2(-d.y, d.x) * (5.0 + 9.0 * absf(sin(float(i) * 7.7)))
		var r0 := 250.0 + 60.0 * sin(float(i) * 5.1 + floorf(t * 14.0))
		draw_colored_polygon(PackedVector2Array([c + d * r0, c + d * 1300.0 + n, c + d * 1300.0 - n]), Color(game.HUDB_CREAM, gain * a))


func _draw_player(a: float) -> void:
	var at := _player_at()
	var rot := 0.0
	var w := lerpf(SMALL_W, BIG_W, clampf(t / T_IN, 0.0, 1.0))
	var stretch := Vector2.ONE
	if t > T_IN and not hit:
		var k := clampf((t - T_IN) / T_WIND, 0.0, 1.0)
		rot = -0.15 * k
		w = BIG_W * (1.0 + 0.06 * k)
		if t > T_IN + T_WIND:
			var l := (t - T_IN - T_WIND) / T_LUNGE
			rot = lerpf(-0.15, 0.13, l)
			stretch = Vector2(1.0 + 0.14 * l, 1.0 - 0.09 * l)
			for i in range(3, 0, -1):
				_sprite(player_tex["spell"], at - Vector2(34.0 * i * l, 0), w, rot, false, Color(_accent().lightened(0.3), 0.22 * a), stretch)
		elif not Settings.reduce_motion():
			at += Vector2(sin(t * 97.0), cos(t * 81.0)) * 3.5 * k
	elif hit:
		var after := t - T_HIT
		rot = 0.13 * exp(-after * 6.0)
		w = BIG_W * 1.06
		if won:
			var p := after - T_VICTORY
			w *= 1.0 + 0.20 * exp(-p * 7.0) * cos(p * 15.0)
	_sprite(player_tex["victory" if won else "spell"], at, w, rot, false, Color(1, 1, 1, a), stretch)


func _draw_shards(alpha: float) -> void:
	if alpha <= 0.0:
		return
	var tex: Texture2D = boss_tex["defeat"].tex
	var after := maxf(0.0, t - T_HIT)
	for s in shards:
		var sc := 1.0 + float(s.z) * clampf(after / 0.5, 0.0, 1.0)
		draw_set_transform(s.p + Vector2(8, 11) * sc, s.r, Vector2.ONE * sc)
		draw_colored_polygon(s.pts, Color(0.02, 0.02, 0.04, 0.28 * alpha), s.uv, tex)
		draw_set_transform(s.p, s.r, Vector2.ONE * sc)
		draw_colored_polygon(s.pts, Color(1, 1, 1, alpha), s.uv, tex)
		if frozen > 0.0:   # the web of the crack over the whole picture
			var n: int = s.pts.size()
			for i in n:
				var ua: Vector2 = s.uv[i]
				var ub: Vector2 = s.uv[(i + 1) % n]
				var border := (ua.x == ub.x and (ua.x <= 0.0 or ua.x >= 1.0)) or (ua.y == ub.y and (ua.y <= 0.0 or ua.y >= 1.0))
				if not border:
					draw_line(s.pts[i], s.pts[(i + 1) % n], Color(1.0, 0.96, 0.86), 3.0, true)
	draw_set_transform(Vector2.ZERO)


## White-hot star of the contact, one flash (scaled by the flash setting) and two rings.
func _draw_impact(after: float) -> void:
	var c := _contact()
	var fl: float = Settings.flash_scale()
	if frozen > 0.0:
		draw_rect(Rect2(Vector2(-60, -60), vis + Vector2(120, 120)), Color(1.0, 0.95, 0.86, 0.34 * fl))
	var k := clampf(after / 0.22, 0.0, 1.0)
	if k < 1.0:
		var star := PackedVector2Array()
		for i in 18:
			var r := (210.0 if i % 2 == 0 else 62.0) * (1.0 - k) * (1.0 + 0.25 * sin(float(i) * 9.1))
			star.append(c + Vector2.from_angle(TAU * float(i) / 18.0 + 0.2) * r)
		draw_colored_polygon(star, Color(1.0, 0.97, 0.88, 0.95))
	for i in 2:
		var u := clampf((after - 0.05 * i) / (0.42 + 0.14 * i), 0.0, 1.0)
		if u > 0.0 and u < 1.0:
			draw_arc(c, 60.0 + (440.0 + 130.0 * i) * (1.0 - pow(1.0 - u, 3.0)), 0.0, TAU, 64,
				Color(game.HUDB_CREAM if i == 0 else _accent().lightened(0.3), 1.0 - u), 16.0 * (1.0 - u) + 1.0, true)
