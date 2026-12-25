extends Node
## Look and clear moments of the three blocks that the shop cards bring up from below (scripts/modes/shop_effects.gd):
##   eclipse    polished black basalt, the corona leaks from its carving; matched, the day goes dark for the 3 s it stops
##   vessel     fired-clay seal with the emblem of a spell carved in it (maps baked by tools/art/vessel_stones.py)
##   livingink  the carved figure is wet ink that runs down the face; cleared, the ink pours over the columns below
## The stone itself is transformed by the `fair` branch of prototypes/egistone/stone_common.gdshaderinc.

const KINDS := {"eclipse": 1.0, "vessel": 2.0, "livingink": 3.0}
const EMBLEM_MAPS := "res://assets/art/stones/vessel_%s_%s.png"
const MAPS := ["albedo_tex", "normal_tex", "fx_tex"]
const CORONA := [Color("3a1204"), Color("c4560c"), Color("ffab3a"), Color("fff0c8")]
const CLAY := [Color("8f4622"), Color("c4713e"), Color("d98f58"), Color("5e2c16")]
const INK := [Color("0a0e24"), Color("141c46"), Color("26347a"), Color("080a16")]
const DROP_SHADER := preload("res://scripts/fx/ink_drop.gdshader")
const MAX_DROPS := 180
const DARK_IN := 5.0             # 1/s: how fast the eclipse covers the day, and how fast the light comes back
const DARK_OUT := 1.7

var game
var shop
var dark := 0.0                  # 0 day, 1 total eclipse
var ask := 0.0                   # 0..1: the columns that the ink can take lean in, the others fade
var ask_c := -1
var ask_from := 0                # first row below the ink
var trades := {}                 # uid -> 1 / -1: blocks passing in front of / behind each other
var _drops: Array = []           # living ink in the air: {p, v, life, max, s, c}
var _drop_mm: MultiMesh
var _beats: Array = []           # {t, fn}: moments of a clear that come later


func setup(p_game, p_shop) -> void:
	game = p_game
	shop = p_shop
	var outline: Material = game.mats["sun"].next_pass
	for i in game.NAMES.size():
		var n: String = game.NAMES[i]
		for kind in KINDS:
			var key: String = kind + "_" + n
			var m := ShaderMaterial.new()
			m.shader = game.PIECE_SHADER
			var g := ShaderMaterial.new()
			g.shader = game.GHOST_SHADER
			for pn in MAPS + ["own_color", "noise_tex"]:
				m.set_shader_parameter(pn, game.mats[n].get_shader_parameter(pn))
			if kind == "vessel":
				_emblem(i, m)
			m.set_shader_parameter("fair", KINDS[kind])
			for pn in MAPS + ["own_color", "noise_tex", "fair"]:
				g.set_shader_parameter(pn, m.get_shader_parameter(pn))
			m.next_pass = outline
			game.meshes[key] = game.meshes[n]
			game.mats[key] = m
			game.ghost_mats[key] = g
			game.raw_ghosts[key] = _raw(kind)
			game.chunk_src[key] = game.chunk_src.get(n, [])
	var quad := QuadMesh.new()
	var dm := ShaderMaterial.new()
	dm.shader = DROP_SHADER
	quad.material = dm
	_drop_mm = MultiMesh.new()
	_drop_mm.transform_format = MultiMesh.TRANSFORM_3D
	_drop_mm.use_colors = true
	_drop_mm.mesh = quad
	_drop_mm.instance_count = MAX_DROPS
	_drop_mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = _drop_mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.custom_aabb = AABB(Vector3(-20, -30, -5), Vector3(40, 60, 12))
	game.world.add_child(mmi)


	_order = game.spells.order.duplicate()


## The vessel of a symbol carries the carving of the spell charged by it now; with none, the carving of the symbol.
func _emblem(i: int, m: ShaderMaterial) -> void:
	var sid: String = game.spells.spell_for_symbol(i)
	for pn in MAPS:
		var path := EMBLEM_MAPS % [sid, pn.trim_suffix("_tex")]
		if sid != "" and ResourceLoader.exists(path):
			m.set_shader_parameter(pn, load(path))
		else:
			m.set_shader_parameter(pn, game.mats[game.NAMES[i]].get_shader_parameter(pn))


## The spells of the run changed (daily modifier 3, or a resumed run that had it): so do the emblems.
func _new_emblems() -> void:
	_order = game.spells.order.duplicate()
	for i in game.NAMES.size():
		for d in [game.mats, game.ghost_mats]:
			_emblem(i, d["vessel_" + game.NAMES[i]])


var _order: Array = []
var _raws := {}


## The inside of a broken block: black basalt with an ember edge, clay, ink-soaked stone.
func _raw(kind: String) -> ShaderMaterial:
	if not _raws.has(kind):
		var r := ShaderMaterial.new()
		r.shader = game.GHOST_RAW_SHADER
		r.set_shader_parameter("stone", {"eclipse": Color("14141c"), "vessel": Color("a85a30"), "livingink": Color("39406a")}[kind])
		r.set_shader_parameter("own_color", {"eclipse": Color("ff9a2e"), "vessel": Color("ffb46a"), "livingink": Color("3a4eb0")}[kind])
		_raws[kind] = r
	return _raws[kind]


func recolor() -> void:
	for i in game.NAMES.size():
		for kind in KINDS:
			for d in [game.mats, game.ghost_mats]:
				d[kind + "_" + game.NAMES[i]].set_shader_parameter("own_color", game._sym_color(i))


## Material of the block that comes up in a column of the incoming row ("" = a normal one).
func next_key(c: int, symbol: String) -> String:
	var sp := String(game.board.next_specials.get(c, ""))
	return sp + "_" + symbol if KINDS.has(sp) else ""


# ---------------- Every frame ----------------

func tick(delta: float) -> void:
	if _order != game.spells.order:
		_new_emblems()
	var want := 1.0 if shop.eclipse_left > 0.25 else 0.0
	if dark != want or dark > 0.0:
		dark = move_toward(dark, want, delta * (DARK_IN if want > dark else DARK_OUT))
		_light()
	ask = move_toward(ask, 1.0 if not shop.ink_choice.is_empty() else 0.0, delta * 5.0)
	var i := 0
	while i < _beats.size():
		_beats[i].t -= delta
		if _beats[i].t <= 0.0:
			_beats.pop_at(i).fn.call()
		else:
			i += 1
	_fall(delta)
	if ask > 0.4 and not shop.ink_choice.is_empty() and randf() < delta * 26.0:
		# the spilled ink trickles along both edges of the column, looking for a way
		var side := -1.0 if randf() < 0.5 else 1.0
		var r := randf_range(float(ask_from), float(Board.ROWS))
		_drop(Vector3(ask_c + 0.5 + side * randf_range(0.42, 0.56), -r + game.board.rise_offset / game.PX, game.Z_PIECE + 0.36),
			Vector3(side * randf_range(0.1, 0.5), randf_range(-1.5, -0.6), 0.1), randf_range(0.35, 0.6), randf_range(0.09, 0.17))


## True while a block needs `pose`.
func posing() -> bool:
	return ask > 0.0 or not trades.is_empty()


## Pose of one block on top of its own: [offset, tilt, glow]. The two columns the ink can take lean towards it in turns; a pair
## that trades places passes one in front of the other.
func pose(mi: GeometryInstance3D, b, r: int, c: int) -> Array:
	var off := Vector3.ZERO
	var tilt := 0.0
	var glow := 0.0
	var uid := int(b.uid)
	if trades.has(uid):
		if b.s == Board.S.SWAP:
			var k: float = 1.0 - clampf(float(b.timer) / maxf(0.001, float(b.sw_dur)), 0.0, 1.0)
			off.z += float(trades[uid]) * 0.42 * sin(k * PI) + 0.45 * sin(k * PI)
			tilt += float(trades[uid]) * 0.16 * sin(k * TAU)
		else:
			trades.erase(uid)
	if ask > 0.0:
		var under := r >= ask_from
		var d := c - ask_c
		var can: bool = under and absi(d) <= 1
		game._ip(mi, "dim", 0.0 if can else 0.62 * ask)
		if can:
			var beat := sin(game.time * 5.0)
			var turn := maxf(0.0, beat * (1.0 if d > 0 else -1.0)) if d != 0 else 0.0
			glow = ask * ((0.25 + 0.75 * turn) if d != 0 else 0.35)
			if not Settings.reduce_motion():
				if d != 0:
					off.x -= float(d) * 0.10 * turn * ask
					off.z += 0.16 * turn * ask
				else:
					off.x += 0.07 * beat * ask
					tilt -= 0.05 * beat * ask
	return [off, tilt, glow]


## The blocks themselves are alive: an ember leaves the corona, a drop leaves the ink.
func idle(b, pos: Vector3, delta: float) -> void:
	if b.sp == "eclipse" and randf() < delta * 2.4:
		var a := randf() * TAU
		game._spark(pos + Vector3(cos(a) * 0.2, sin(a) * 0.2, 0.32), Color(1.0, 0.62, 0.24), Vector3(cos(a), sin(a), 0.2) * randf_range(0.25, 0.6),
			randf_range(0.35, 0.6), randf_range(0.06, 0.11))
	elif b.sp == "livingink" and randf() < delta * 2.2:
		_drop(pos + Vector3(randf_range(-0.30, 0.30), randf_range(-0.40, -0.20), 0.30), Vector3(0.0, randf_range(-0.7, -0.3), 0.05), 0.5, randf_range(0.06, 0.11))


func _drop(at: Vector3, v: Vector3, life: float, s: float) -> void:
	if _drops.size() < MAX_DROPS:
		_drops.append({"p": at, "v": v, "life": life, "max": life, "s": s, "c": INK[randi() % INK.size()]})


## The drops fall and stretch with their speed; a slow one is round.
func _fall(delta: float) -> void:
	if _drops.is_empty() and _drop_mm.visible_instance_count == 0:
		return
	var i := 0
	while i < _drops.size():
		var d: Dictionary = _drops[i]
		d.life -= delta
		if d.life <= 0.0:
			_drops.remove_at(i)
			continue
		d.v.y -= 7.0 * delta
		d.p += d.v * delta
		var w: float = float(d.s) * clampf(float(d.life) / float(d.max) * 3.0, 0.0, 1.0)
		var flat := Vector2(d.v.x, d.v.y)
		var tail := Vector3(-flat.x, -flat.y, 0.0).normalized() if flat.length() > 0.05 else Vector3.UP
		var tall := w * clampf(1.25 + flat.length() * 0.28, 1.25, 2.4)
		_drop_mm.set_instance_transform(i, Transform3D(Basis(Vector3(tail.y, -tail.x, 0.0) * w, tail * tall, Vector3(0, 0, 1)), d.p))
		_drop_mm.set_instance_color(i, d.c)
		i += 1
	_drop_mm.visible_instance_count = _drops.size()


# ---------------- Eclipse ----------------

## The day follows the block: sun, ambient light and the painted Nile go dark together, a corona-coloured dusk stays.
func _light() -> void:
	game._apply_daylight(true)
	if dark <= 0.0:
		return
	var k := dark * dark * (3.0 - 2.0 * dark)
	game.sun_light.light_energy *= lerpf(1.0, 0.34, k)
	game.sun_light.light_color = game.sun_light.light_color.lerp(Color(1.0, 0.56, 0.30), 0.7 * k)
	game.env.ambient_light_energy *= lerpf(1.0, 0.72, k)
	game.nile_dusk.color = game.nile_dusk.color * Color.WHITE.lerp(Color(0.30, 0.19, 0.24), k)
	for m in game.well_mats:
		m.set_shader_parameter("dusk", lerpf(float(m.get_shader_parameter("dusk")), 1.0, k))


func eclipse_start(cell: Vector2i) -> void:
	var at: Vector3 = game._ink_cell_pos(cell, 0.42)
	game._sfx("divine_light", 0.62, -2.0)
	game._shake(0.3)
	Settings.haptic(34, 0.6)
	game.coin_fx.burst(at, 26, {"radius": 0.30, "dir": Vector3(0, 0, 1), "spread": 180.0, "v0": 1.4, "v1": 4.6, "gravity": Vector3.ZERO,
		"damp": 3.4, "life": 0.75, "quad": Vector2(0.05, 0.62), "grad": CORONA})


func eclipse_shell(cell: Vector2i) -> void:
	var at: Vector3 = game._ink_cell_pos(cell, 0.2)
	game._shatter(at, Color("1a1a24"), 9)
	for i in 10:
		var a := TAU * float(i) / 10.0
		game._spark(at + Vector3(cos(a), sin(a), 0.0) * 0.26, Color(1.0, 0.66, 0.28), Vector3(cos(a), sin(a), 0.15) * randf_range(1.0, 2.0), 0.45, 0.13)


func eclipse_over() -> void:
	game._sfx("sun_ding", 0.9, -6.0)


# ---------------- Spell Vessel ----------------

## The seal cracks open and what it kept flies to the spell of the emblem.
func vessel_open(cell: Vector2i, sid: String) -> void:
	var at: Vector3 = game._ink_cell_pos(cell, 0.2)
	game._sfx("seal_break", 1.08, -2.0)
	game._shake(0.2)
	Settings.haptic(24, 0.5)
	for i in 26:
		var a := randf() * TAU
		game._seal_chip(at + Vector3(randf_range(-0.3, 0.3), randf_range(-0.3, 0.3), 0.2), Vector3(cos(a), sin(a) * 0.8 + 0.5, randf_range(0.3, 1.2)) * randf_range(0.9, 2.4),
			randf_range(0.5, 0.95), randf_range(0.07, 0.15), CLAY[randi() % CLAY.size()])
	var idx: int = game.spells.order.find(sid)
	var px: Vector2 = game.board.cell_center(cell)
	for i in 9:
		game._soul_to_spell(px + Vector2(randf_range(-22, 22), randf_range(-22, 22)), int(Data.spell_def(sid).symbol), idx)
	_beats.append({"t": 0.55, "fn": func(): game.spell_pulse[idx] = 1.0})


# ---------------- Living Ink ----------------

func ink_spill(cell: Vector2i) -> void:
	var at: Vector3 = game._ink_cell_pos(cell, 0.3)
	game._sfx("ink_clear", 0.92, -2.0)
	for i in 24:
		_drop(at + Vector3(randf_range(-0.34, 0.34), randf_range(-0.34, 0.1), 0.1), Vector3(randf_range(-0.5, 0.5), randf_range(-2.4, -0.3), randf_range(0.0, 0.5)),
			randf_range(0.5, 0.95), randf_range(0.09, 0.19))


func ink_ask(c: int, under: int) -> void:
	ask_c = c
	ask_from = Board.ROWS - under
	game._sfx("ink_charge", 0.9, -4.0)
	Settings.haptic(14, 0.3)
	game._popup_text(tr("SHOP_INK_PICK"), Vector2(shop.column_x(c), game.BOARD_POS.y + maxf(1.0, ask_from - 0.5) * Board.CELL), 40, Color("fbe9d2"))


func trade(uid_a: int, uid_b: int) -> void:
	trades[uid_a] = 1.0
	trades[uid_b] = -1.0


## The ink pours down between the two columns while their blocks trade places, from the top row to the last.
func ink_run(c: int, side: int, rows: Array) -> void:
	game._sfx("ink_paint", 0.94, -1.0)
	game._shake(0.12)
	Settings.haptic(18, 0.4)
	for i in rows.size():
		var y: float = -(float(rows[i]) + 0.5) + game.board.rise_offset / game.PX
		_beats.append({"t": 0.04 * i, "fn": func() -> void:
			for j in 7:
				_drop(Vector3(c + 0.5 + side * randf_range(0.2, 0.8), y + randf_range(-0.3, 0.5), game.Z_PIECE + 0.5),
					Vector3(side * randf_range(-0.6, 1.0), randf_range(-2.6, -0.8), 0.2), randf_range(0.4, 0.75), randf_range(0.09, 0.18))})
