extends Control
## Achievement unlocked during a run (creator's pick B "Talhada no paredão", 2026-12-21): the right pillar announces it above
## the raise meter, and never covers the board. One at a time, the others wait.
##
## Each pillar does it in its own way (creator, 2026-12-22: "devia ser visualmente diferente pra cada tipo de pilar"):
##   rock    chiselled in, gold runs into the cut, the stone closes as sand
##   papiro  painted by a brush between bands of the column's colours, flakes off
##   pilone  a temple door slides open on a starry blue room with the name in gold, and closes
##   djed    a carnelian band with bead rows winds round the column and winds off
##   nilometro / naos / canopos  the flood, the gold repousse and the lamp of the pairs built around the HUD
##   anubis  blue fire climbs the obsidian tablet and leaves the name burning in it
##   ra      a red sun rises behind the pale stone and the name is inlaid where its light has passed
## A new style in game_3d.PILLAR_STYLES needs an entry in LOOKS (place, shader, timing, dust); test_wall_carving.gd checks it.
## Apep needs the pillar while the tower is tall (creator, 2026-12-25): the plate waits until she has gone, and leaves faster when she
## comes back.
## Every shader answers the same clock: carve (appears), gold (lights up), heal (leaves), glint.

const SS := 3.0               # supersampling of the engraving mask
const HELD := 2.5             # s fully readable
const HELD_BUSY := 1.5        # with others waiting
const HURRY := 0.25           # s: how fast it leaves when Apep comes back
const METER_TOP := 420.0      # the raise arrow starts here
## rect: the plate on the 720 x 1280 HUD; inner: where the symbol and the words go in it; in / lit / out: seconds
const LOOKS := {
	"rock": {"shader": preload("res://scripts/fx/wall_carving.gdshader"), "rect": Rect2(609, 200, 106, 204), "inner": Rect2(11, 12, 84, 172),
		"in": 0.525, "lit": 0.75, "out": 0.83, "dust": Color("cc5c38")},
	"papiro": {"shader": preload("res://scripts/fx/wall_painted.gdshader"), "rect": Rect2(597, 247, 113, 170), "inner": Rect2(8, 22, 97, 126),
		"in": 0.95, "lit": 0.30, "out": 0.75, "dust": Color("e8c792")},
	"pilone": {"shader": preload("res://scripts/fx/wall_door.gdshader"), "rect": Rect2(601, 216, 117, 200), "inner": Rect2(14, 32, 89, 156),
		"in": 0.85, "lit": 0.55, "out": 0.75, "dust": Color("d98a5e")},
	"djed": {"shader": preload("res://scripts/fx/wall_collar.gdshader"), "rect": Rect2(598, 236, 112, 182), "inner": Rect2(10, 31, 92, 116),
		"in": 0.90, "lit": 0.45, "out": 0.75, "dust": Color("ffd873")},
	"nilometro": {"shader": preload("res://scripts/fx/wall_flood.gdshader"), "rect": Rect2(613, 211, 98, 187), "inner": Rect2(8, 24, 82, 152),
		"in": 0.95, "lit": 0.70, "out": 0.90, "dust": Color("58d3cc")},
	"naos": {"shader": preload("res://scripts/fx/wall_repousse.gdshader"), "rect": Rect2(613, 208, 98, 189), "inner": Rect2(11, 16, 76, 157),
		"in": 0.80, "lit": 0.75, "out": 0.70, "dust": Color("ffd873")},
	"canopos": {"shader": preload("res://scripts/fx/wall_lamp.gdshader"), "rect": Rect2(613, 210, 98, 187), "inner": Rect2(10, 16, 78, 155),
		"in": 0.90, "lit": 0.70, "out": 0.85, "dust": Color("ffb45e")},
	"anubis": {"shader": preload("res://scripts/fx/wall_duat.gdshader"), "rect": Rect2(613, 212, 98, 186), "inner": Rect2(11, 20, 76, 148),
		"in": 0.95, "lit": 0.70, "out": 0.90, "dust": Color("6cc8ff")},
	"ra": {"shader": preload("res://scripts/fx/wall_sunrise.gdshader"), "rect": Rect2(613, 212, 98, 186), "inner": Rect2(11, 16, 76, 154),
		"in": 1.00, "lit": 0.70, "out": 0.90, "dust": Color("ffb04a")},
}
## achievement family -> glyph of game_3d._hudb_glyph (0 sun, 1 pyramid, 2 scarab, 4 eye, 10 snake, 14 ankh, 15 scales)
const FAMILY_GLYPH := {"score_total": 2, "stages": 1, "scales": 10, "relics_distinct": 4, "relics_picked": 4, "streak": 0,
	"daily_played": 0, "runs": 1, "gold": 2, "altar": 15, "ascension": 1,
	"drawings": 5, "sequence": 14, "matches": 12, "chain_mode": 14, "boss": 15, "boss_god": 15, "boss_endless": 15, "boss_clean": 15,
	"daily_star": 0, "daily_stars": 0, "daily_perfect": 0, "daily_boss": 15, "modifier": 0, "shop_visits": 2, "shop_bought": 2,
	"shop_card": 2, "curiosities": 4, "transitions": 1, "bases": 1, "synergy": 14, "synergies": 14, "cursed": 10, "deep": 10,
	"known": 4, "hours": 0, "ascension_deep": 1}
const BLOCK_GLYPH := {"sand": 16, "mummy": 11, "mummyblue": 11, "radiant": 0, "coin": 2, "scale": 12, "chameleon": 4, "seal": 17,
	"ink": 22, "metal": 23, "wild": 2}
const MAX_WAITING := 3        # carvings that may wait for the pillar; past them the run's ribbons and the list tell
const SYMBOL_GLYPH := {"sun": 0, "pyramid": 1, "scarab": 2, "ankh": 14, "eye": 4, "lotus": 5}
const OWNER_GLYPH := {"ra": 0, "anubis": 14, "duat": 10}


class Relief extends Control:
	var fn: Callable
	func _draw() -> void:
		fn.call(self)


var game
var queue: Array = []
var plate: ColorRect          # what is on the pillar, null between two of them
var look := "rock"
var _mask: SubViewport
var _mat: ShaderMaterial
var _grains: Array = []       # {p, v, life, t, r, c, g}
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _run := 0                 # raised by clear() and _hurry(): a carving still in progress stops there
var _live: Array = []         # the tweens of the plate on the pillar
var _hurried := false         # it is already leaving for Apep


func setup(p_game) -> void:
	game = p_game
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rng.randomize()


static func look_of(style: String) -> Dictionary:
	return LOOKS.get(style, LOOKS.rock)


static func glyph_of(d: Dictionary) -> int:
	if String(d.family) == "cleared":
		return int(SYMBOL_GLYPH.get(String(d.stat).trim_prefix("cleared_"), 2))
	if String(d.family) == "blocks":
		return int(BLOCK_GLYPH.get(String(d.id).get_slice("_", 1), 2))
	if String(d.family) == "spell":               # the stone that charges it
		return int(Data.spell_def(String(d.stat).trim_prefix("spell_cast_")).symbol) if String(d.god) == "ra" \
			else int({"mummy_path": 11, "linen_wrap": 13, "ankh_return": 14}.get(String(d.stat).trim_prefix("spell_cast_"), 15))
	if FAMILY_GLYPH.has(d.family):
		return int(FAMILY_GLYPH[d.family])
	return int(OWNER_GLYPH.get(String(d.get("region", "")) if String(d.get("region", "")) != "" else String(d.get("god", "")), 4))


func announce(d: Dictionary) -> void:
	if queue.size() >= MAX_WAITING:
		return
	queue.append(d)
	_start()


## Drops everything at once (the summary opens, the pillars are rebuilt).
func clear() -> void:
	_run += 1
	queue.clear()
	_grains.clear()
	queue_redraw()
	_drop_plate()


func _drop_plate() -> void:
	if plate != null:
		plate.queue_free()
		_mask.queue_free()
	plate = null
	_mask = null
	_live.clear()
	_hurried = false


## Apep is on the screen: coming down, there, or still leaving.
func _apep() -> bool:
	return game.tower_alarm.step() > 0 or (game.apep_alarm != null and game.apep_alarm.out > 0.0)


## She is back: whatever the plate was doing stops, and it leaves in its own way, only faster.
func _hurry() -> void:
	_hurried = true
	_run += 1
	var run := _run
	for tw in _live:
		if tw.is_valid():
			tw.kill()
	var spot: Dictionary = look_of(look)
	plate.position = spot.rect.position
	if Settings.reduce_motion():
		_tw().tween_property(_mat, "shader_parameter/show", 0.0, HURRY)
		await _wait(HURRY)
	else:
		_tw().tween_property(_mat, "shader_parameter/heal", 1.0, HURRY)
		await _over(HURRY, run, _fly_out.bind(spot))
	if run != _run:
		return
	_drop_plate()
	_start()


## Starts the next one, but not under the ribbon or the poster that comes with it, nor over Apep: it waits in the queue until they leave.
func _start() -> void:
	if plate == null and not queue.is_empty() and not (game.board_held() or game.banner_left > 0.0 or game._in_choice() or _apep()):
		_next()


func _next() -> void:
	if queue.is_empty():
		return
	var d: Dictionary = queue.pop_front()
	look = game._pillar_style()
	if not LOOKS.has(look):
		look = "rock"
	var spot: Dictionary = LOOKS[look]
	_build(d, spot)
	var run := _run
	if Settings.reduce_motion():
		await _still()
	else:
		await _play(spot, run)
	if run != _run:
		return
	_drop_plate()
	_start()


func _tw() -> Tween:
	var tw := plate.create_tween().set_ignore_time_scale(true)
	_live.append(tw)
	return tw


func _wait(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func _put(k: String, v: float) -> void:
	_mat.set_shader_parameter(k, v)


func _still() -> void:
	var run := _run
	_put("carve", 1.0)
	_put("gold", 1.0)
	var tw := _tw()
	tw.tween_property(_mat, "shader_parameter/show", 1.0, 0.2).from(0.0)
	tw.tween_interval(HELD_BUSY if not queue.is_empty() else HELD)
	tw.tween_property(_mat, "shader_parameter/show", 0.0, 0.25)
	await _wait(0.45 + (HELD_BUSY if not queue.is_empty() else HELD))
	if run != _run:
		return


func _play(spot: Dictionary, run: int) -> void:
	if look == "rock":
		await _chisel(spot, run)
	else:
		var ease_in := Tween.EASE_OUT if look == "djed" else Tween.EASE_IN_OUT
		_tw().tween_property(_mat, "shader_parameter/carve", 1.0, spot["in"]).from(0.0).set_trans(Tween.TRANS_LINEAR if look == "papiro" else Tween.TRANS_CUBIC).set_ease(ease_in)
		await _over(spot["in"], run, _fly_in.bind(spot))
	if run != _run:
		return
	_tw().tween_property(_mat, "shader_parameter/gold", 1.0, spot.lit).from(0.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await _wait(spot.lit)
	if run != _run:
		return
	var gl := _tw()
	gl.tween_property(_mat, "shader_parameter/glint", 1.1, 0.8).from(-0.1)
	gl.tween_interval(0.5)
	gl.tween_property(_mat, "shader_parameter/glint", 1.1, 0.8).from(-0.1)
	await _wait(HELD_BUSY if not queue.is_empty() else HELD)
	if run != _run:
		return
	var out := _tw().tween_property(_mat, "shader_parameter/heal", 1.0, spot.out).from(0.0)
	if look == "djed" or look == "pilone":
		out.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	await _over(spot.out, run, _fly_out.bind(spot))


## Calls fn(progress) 30 times a second for `sec`, more than once in a long frame, so that it ends with the shader's tween: one
## wait per call held the pillar for almost 2 s more on a slow phone, with the stone already closed.
func _over(sec: float, run: int, fn: Callable) -> void:
	var n := maxi(1, roundi(sec * 30.0))
	var done := [0]
	_tw().tween_method(func(u: float) -> void:
		while run == _run and done[0] < n and done[0] <= u * n:
			fn.call(float(done[0]) / n)
			done[0] += 1, 0.0, 1.0, sec)
	await _wait(sec)


func _chisel(spot: Dictionary, run: int) -> void:
	var r: Rect2 = spot.rect
	const HITS := 7
	for k in HITS:
		var u := float(k) / HITS
		_tw().tween_property(_mat, "shader_parameter/carve", float(k + 1) / HITS, 0.05).from(u)
		var hit := r.position + Vector2(_rng.randf_range(0.2, 0.8) * r.size.x, (0.12 + 0.86 * u) * r.size.y)
		for i in 9:
			_grain(hit + Vector2(_rng.randf_range(-22, 22), _rng.randf_range(-8, 8)), Vector2(_rng.randf_range(-120, 60), _rng.randf_range(-170, -10)),
				_rng.randf_range(0.35, 0.65), _rng.randf_range(1.2, 3.4), spot.dust * _rng.randf_range(0.75, 1.1), 780.0)
		plate.position = r.position + Vector2(_rng.randf_range(-1.6, 1.6), 1.4)
		await _wait(spot["in"] / HITS)
		if run != _run:
			return
	plate.position = r.position


## What flies off while it appears: paint off the brush, dust from the door's seam, glints from the turning band.
func _fly_in(u: float, spot: Dictionary) -> void:
	var r: Rect2 = spot.rect
	match look:
		"papiro":
			var rows := r.size.y / 21.0
			var row := floorf(u * rows)
			var x := u * rows - row
			var at := r.position + Vector2((x if int(row) % 2 == 0 else 1.0 - x) * r.size.x, (row + 0.6) * 21.0)
			if _rng.randf() < 0.55:
				_grain(at, Vector2(_rng.randf_range(-60, 60), _rng.randf_range(-70, 10)), _rng.randf_range(0.3, 0.5), _rng.randf_range(0.8, 2.0),
					[Color("bd3320"), Color("1c425c"), Color("e2a23a")][_rng.randi() % 3], 520.0)
		"pilone":
			for i in 3 if u < 0.75 else 1:
				_grain(r.position + Vector2(r.size.x * 0.5 + _rng.randf_range(-1.0, 1.0) * (6.0 + 44.0 * u), 30.0 + _rng.randf() * (r.size.y - 36.0) * (0.3 if i == 0 else 1.0)),
					Vector2(_rng.randf_range(-16, 16), _rng.randf_range(0, 40)), _rng.randf_range(0.35, 0.7), _rng.randf_range(0.8, 1.8), spot.dust * _rng.randf_range(0.8, 1.1), 260.0)
			plate.position = r.position + Vector2(_rng.randf_range(-0.7, 0.7), 0.0) * (1.0 - u)
		"djed":
			if _rng.randf() < 0.5:
				_grain(r.position + Vector2(_rng.randf() * r.size.x, _rng.randf() * r.size.y), Vector2(_rng.randf_range(-90, -20), _rng.randf_range(-20, 20)), _rng.randf_range(0.2, 0.4), _rng.randf_range(0.8, 1.6), spot.dust, 60.0)
		"nilometro":
			for i in 2:
				_grain(r.position + Vector2(_rng.randf_range(0.08, 0.92) * r.size.x, u * r.size.y), Vector2(_rng.randf_range(-45, 45), _rng.randf_range(-80, 20)),
					_rng.randf_range(0.25, 0.5), _rng.randf_range(0.9, 2.0), (spot.dust as Color).lightened(_rng.randf() * 0.4), 520.0)
		"naos":
			if _rng.randf() < 0.6:
				_grain(r.position + Vector2(_rng.randf_range(0.1, 0.9) * r.size.x, _rng.randf_range(0.1, 0.9) * r.size.y), Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-60, 0)),
					_rng.randf_range(0.2, 0.45), _rng.randf_range(0.8, 1.7), spot.dust, 260.0, true)
		"canopos":
			if _rng.randf() < 0.7:
				_grain(r.position + Vector2(_rng.randf_range(0.25, 0.75) * r.size.x, r.size.y * (1.0 - 0.6 * u)), Vector2(_rng.randf_range(-14, 14), _rng.randf_range(-70, -20)),
					_rng.randf_range(0.4, 0.8), _rng.randf_range(0.7, 1.5), spot.dust, -20.0)
		"anubis":          # sparks above the climbing fire
			_grain(r.position + Vector2(_rng.randf_range(0.15, 0.85) * r.size.x, r.size.y * (1.0 - u)), Vector2(_rng.randf_range(-18, 18), _rng.randf_range(-80, -30)),
				_rng.randf_range(0.3, 0.6), _rng.randf_range(0.8, 1.7), (spot.dust as Color).lightened(_rng.randf() * 0.5), -30.0)
		"ra":              # gold dust in the light
			if _rng.randf() < 0.6:
				_grain(r.position + Vector2(_rng.randf_range(0.1, 0.9) * r.size.x, r.size.y * (1.0 - 0.7 * u)), Vector2(_rng.randf_range(-22, 22), _rng.randf_range(-40, -8)),
					_rng.randf_range(0.4, 0.8), _rng.randf_range(0.7, 1.5), spot.dust, 20.0)


## What falls while it leaves: sand, flakes of paint, dust under the closing leaves, the last glints.
func _fly_out(u: float, spot: Dictionary) -> void:
	var r: Rect2 = spot.rect
	match look:
		"rock":
			for i in 3:
				_grain(r.position + Vector2(_rng.randf_range(0.08, 0.92) * r.size.x, (0.03 + 0.92 * u) * r.size.y), Vector2(_rng.randf_range(-14, 14), _rng.randf_range(10, 60)),
					_rng.randf_range(0.4, 0.8), _rng.randf_range(0.9, 2.0), (spot.dust as Color).lightened(0.15) * _rng.randf_range(0.85, 1.1) if i > 0 else Color(1.0, 0.80, 0.35), 420.0)
		"papiro":
			for i in 3:
				var c: Color = [Color("bd3320"), Color("1c425c"), Color("e2a23a"), Color("f6e3bd"), Color("f6e3bd")][_rng.randi() % 5]
				_grain(r.position + Vector2(_rng.randf() * r.size.x, _rng.randf() * r.size.y), Vector2(_rng.randf_range(-22, 22), _rng.randf_range(0, 40)), _rng.randf_range(0.45, 0.9), _rng.randf_range(1.2, 2.8), c, 300.0, true)
		"pilone":
			for i in 2:
				_grain(r.position + Vector2(_rng.randf_range(0.12, 0.88) * r.size.x, r.size.y - 8.0), Vector2(_rng.randf_range(-40, 40), _rng.randf_range(-40, 0)), _rng.randf_range(0.3, 0.6), _rng.randf_range(0.8, 1.8), spot.dust * _rng.randf_range(0.8, 1.1), 240.0)
		"djed":
			if _rng.randf() < 0.5:
				_grain(r.position + Vector2(_rng.randf() * r.size.x, _rng.randf() * r.size.y), Vector2(_rng.randf_range(20, 90), _rng.randf_range(-20, 20)), _rng.randf_range(0.2, 0.4), _rng.randf_range(0.8, 1.6), spot.dust, 60.0)
		"nilometro":
			if u < 0.8:
				_grain(r.position + Vector2(_rng.randf_range(0.15, 0.85) * r.size.x, r.size.y - 4.0), Vector2(_rng.randf_range(-8, 8), _rng.randf_range(10, 50)),
					_rng.randf_range(0.3, 0.5), _rng.randf_range(1.0, 2.0), spot.dust, 480.0)
		"canopos":
			if u < 0.5:
				_grain(r.position + Vector2(_rng.randf_range(0.3, 0.7) * r.size.x, r.size.y * 0.7), Vector2(_rng.randf_range(-8, 8), _rng.randf_range(-40, -15)),
					_rng.randf_range(0.5, 0.9), _rng.randf_range(1.0, 2.2), Color(0.55, 0.45, 0.42), -10.0)
		"anubis":          # a little smoke of the dying strokes
			if u < 0.8:
				_grain(r.position + Vector2(_rng.randf_range(0.2, 0.8) * r.size.x, r.size.y * u), Vector2(_rng.randf_range(-8, 8), _rng.randf_range(-40, -15)),
					_rng.randf_range(0.5, 0.9), _rng.randf_range(1.0, 2.0), Color(0.46, 0.50, 0.66), -10.0)


# ---------------- the plate ----------------

func _build(d: Dictionary, spot: Dictionary) -> void:
	var r: Rect2 = spot.rect
	var words := _arrange(d, spot.inner)
	_mask = SubViewport.new()
	_mask.size = Vector2i(r.size * SS)
	_mask.disable_3d = true
	_mask.render_target_update_mode = SubViewport.UPDATE_ONCE
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.size = r.size * SS
	_mask.add_child(black)
	var c := Relief.new()
	c.fn = _draw_mask.bind(d, words, r.size)
	c.scale = Vector2(SS, SS)
	c.size = r.size
	_mask.add_child(c)
	add_child(_mask)
	_mat = ShaderMaterial.new()
	_mat.shader = spot.shader
	_mat.set_shader_parameter("split", words.split / r.size.y)
	_mat.set_shader_parameter("size", r.size)
	_mat.set_shader_parameter("mask", _mask.get_texture())
	for k in ["carve", "gold", "heal"]:      # tweened: they must exist on the material first
		_put(k, 0.0)
	_put("glint", -1.0)
	_put("show", 1.0)
	plate = ColorRect.new()
	plate.size = r.size
	plate.position = r.position
	plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	plate.material = _mat
	plate.show_behind_parent = true      # the dust flies in front of it
	add_child(plate)


## Places the symbol, the name, its level and the gold inside `box`. A short box gets a smaller symbol before smaller letters.
func _arrange(d: Dictionary, box: Rect2) -> Dictionary:
	var num: Font = Ui.font("num")
	var full := Achievements.title(d).to_upper().replace(" · ", " ")
	var cut := full.rfind(" ")
	var tier := full.substr(cut + 1)
	if tier.replace("I", "").replace("V", "").replace("X", "") != "" or box.size.y < 140.0:
		tier = ""                                 # no level in the name, or a short pillar: it stays on the name's last line
		cut = full.length()
	var w := _wrap(full.left(cut), num, 23, box.size.x, 3)
	if w.size < 17:
		w = _wrap(full.left(cut), num, 23, box.size.x, 4)
	var foot := box.end.y - 4.0                   # baseline of the gold
	var step: float = w.size
	var block: float = step * w.lines.size() + (23.0 if tier != "" else 0.0)
	while foot - 18.0 - box.position.y - block < 31.0 and w.size > 13:                # the symbol needs its 24 px
		w = _wrap(full.left(cut), num, w.size - 1, box.size.x, 4)
		step = w.size
		block = step * w.lines.size() + (23.0 if tier != "" else 0.0)
	var glyph := clampf(foot - 18.0 - box.position.y - block - 7.0, 24.0, 48.0)     # what is left over the words
	var top := box.position.y + glyph + 4.0
	return {"lines": w.lines, "size": w.size, "tier": tier, "glyph": glyph, "gy": box.position.y + glyph * 0.5, "split": top,
		"y": (top + foot - 18.0 - block) * 0.5 + step * 0.88, "foot": foot, "cx": box.get_center().x, "w": box.size.x}


func _draw_mask(ci: Control, d: Dictionary, a: Dictionary, sz: Vector2) -> void:
	const NICHE := Color(0, 1, 0)
	const LINE := Color(1, 1, 0)
	var num: Font = Ui.font("num")
	if look == "rock":                            # a cartouche on its base line
		var sb := StyleBoxFlat.new()
		sb.bg_color = NICHE
		sb.set_corner_radius_all(30)
		sb.corner_detail = 12
		ci.draw_style_box(sb, Rect2(3, 3, sz.x - 6, sz.y - 14))
		ci.draw_rect(Rect2(10, sz.y - 12, sz.x - 20, 8), NICHE)
		var ln := StyleBoxFlat.new()
		ln.draw_center = false
		ln.border_color = LINE
		ln.set_border_width_all(3)
		ln.set_corner_radius_all(25)
		ln.corner_detail = 12
		ci.draw_style_box(ln, Rect2(8, 8, sz.x - 16, sz.y - 24))
		ci.draw_line(Vector2(14, sz.y - 8), Vector2(sz.x - 14, sz.y - 8), LINE, 3.4, true)
	_glyph(ci, glyph_of(d), Vector2(a.cx, a.gy), a.glyph, 2.6 + a.glyph * 0.035, LINE)
	var x: float = a.cx - a.w * 0.5 - 6.0
	var ty: float = a.y
	for l in a.lines:
		ci.draw_string(num, Vector2(x, ty), l, HORIZONTAL_ALIGNMENT_CENTER, a.w + 12.0, a.size, LINE)
		ty += a.size
	if a.tier != "":
		ci.draw_string(num, Vector2(x, ty - a.size + 23.0), a.tier, HORIZONTAL_ALIGNMENT_CENTER, a.w + 12.0, 23, LINE)
	ci.draw_string(num, Vector2(x, a.foot), "+%d" % int(d.reward), HORIZONTAL_ALIGNMENT_CENTER, a.w + 12.0, 20, LINE)


## Wraps `text` in at most `rows` lines that fit `w`, shrinking the font from `sz` when needed.
## A line may also end at the hyphen of a name (Quebra-/Pedras).
func _wrap(text: String, font: Font, sz: int, w: float, rows: int) -> Dictionary:
	while sz > 9:
		var out: Array = [""]
		var ok := true
		for word in text.replace("-", "- ").split(" "):
			var cand: String = (String(out[-1]) + ("" if String(out[-1]).ends_with("-") else " ") + word).strip_edges()
			if font.get_string_size(cand, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x <= w:
				out[-1] = cand
			else:
				out.append(word)
				ok = ok and font.get_string_size(word, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x <= w
		if ok and out.size() <= rows:
			return {"lines": out, "size": sz}
		sz -= 1
	return {"lines": [text], "size": sz}


func _glyph(ci: CanvasItem, sym: int, at: Vector2, h: float, w: float, col: Color) -> void:
	var gl: Dictionary = game._hudb_glyph(sym)
	if gl.is_empty():                     # the lotus has no pencil glyph
		Ui.draw_symbol(ci, at, sym, h * 0.42, col, Color(0, 1, 0))
		return
	var k := h / 40.0
	for s in gl.strokes:
		var pts := PackedVector2Array()
		for p in s:
			pts.append(at + (p - Vector2(20, 20)) * k)
		ci.draw_polyline(pts, col, w, true)
		for e in [pts[0], pts[pts.size() - 1]]:
			ci.draw_circle(e, w * 0.5, col, true, -1.0, true)
	for d in gl.dots:
		ci.draw_circle(at + (Vector2(d.x, d.y) - Vector2(20, 20)) * k, d.z * k * 1.25, col, true, -1.0, true)


# ---------------- chips and sand ----------------

func _grain(p: Vector2, v: Vector2, life: float, r: float, c: Color, g: float, flake := false) -> void:
	_grains.append({"p": p, "v": v, "life": life, "t": 0.0, "r": r, "c": Color(c, 1.0), "g": g, "f": flake, "s": _rng.randf() * TAU})


func _process(dt: float) -> void:
	dt /= maxf(0.05, Engine.time_scale)
	if plate != null:
		_t += dt
		_put("t", _t)
		if look in game.HUD_PILLARS:
			_put("dusk", smoothstep(0.15, 1.0, game.hour))
		if not _hurried and _apep():
			_hurry()
	else:
		_start()
	if _grains.is_empty():
		return
	for q in _grains:
		q.t += dt
		q.v.y += q.g * dt
		q.p += q.v * dt
	_grains = _grains.filter(func(q): return q.t < q.life)
	queue_redraw()


func _draw() -> void:
	for q in _grains:
		var c := Color(q.c, clampf((q.life - q.t) / (q.life * 0.45), 0.0, 1.0))
		if q.f:                                   # a flake of paint tumbles as it falls
			var ax: Vector2 = Vector2.from_angle(q.s + q.t * 3.0) * q.r * 1.5
			var ay: Vector2 = ax.orthogonal() * (0.25 + 0.75 * absf(sin(q.t * 9.0 + q.s)))
			draw_colored_polygon(PackedVector2Array([q.p - ax, q.p + ay, q.p + ax * 0.8, q.p - ay * 0.9]), c)
		else:
			draw_circle(q.p, q.r, c, true, -1.0, true)
