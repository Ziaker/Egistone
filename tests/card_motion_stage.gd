extends Control
## Motion-design prototype: entrance of the three card-choice slabs (options A-D) and the destruction of the
## unchosen slabs after a pick. Standalone review stage (not wired into the game yet). The cards use the real
## StoneUi slabs, fonts and glyphs; the background is a real game still. See tests/probe_card_motion.gd.

signal finished

class FxCanvas extends Control:
	var stage: Control
	var layer_name := ""
	func _draw() -> void:
		if stage != null:
			stage.paint_fx(self, layer_name)


const PICKS := ["line_cut", "sun_beam", "divine_light"]
const GLYPH_NAMES := ["sun", "pyramid", "scarab", "ankh", "eye", "lotus"]
const SYM_COLORS := [Color("e2603c"), Color("f2b04a"), Color("62b071"), Color("45c2b9"), Color("4f86e3"), Color("f3ead6")]
const OPTION_NAMES := {"A": "A — Desabamento", "B": "B — Leque do Deus", "C": "C — Revelação Solar", "D": "D — Choque das Rochas"}

const W := 720.0
const H := 1280.0
const CW := 198.0
const CH := 340.0
const HALF := Vector2(99.0, 170.0)
const CARD_CX := [136.0, 360.0, 584.0]
const SNAP_OFFSET := Vector2(4.0, 0.0)
const SNAP_SIZE := Vector2i(206, 392)
const BG_PATH := "res://docs/art-previews/mummy-block-2026-12-16/ingame/mummy_in_game_hud.png"

const PICK_HOLD := 0.90
const PICK_BURST := 0.17
const PICK_CLOSE := 1.20
const PICK_FADE := 0.22
const PICK_DONE := PICK_CLOSE + PICK_FADE
const AUTO_END_HOLD := 0.35

const LAPIS_PALETTE := [Color("1b3366"), Color("24407a"), Color("2f4f8f"), Color("3c64b0"), Color("5a7fc8"), Color("142650")]
const SAND_COL := Color(0.82, 0.69, 0.52)
const GOLD := Color(1.0, 0.78, 0.42)
const GOLD_HOT := Color(1.0, 0.93, 0.74)

# Option A — Desabamento: three slabs fall from above, centre first, then sides, and slam into the row.
const A_START := [0.30, 0.18, 0.42]
const A_FALL := 0.26
const A_ROT := [-12.0, 6.0, 10.0]
const A_DX := [-16.0, 10.0, 18.0]
const A_WOB := [-1.0, 1.0, -1.0]

# Option B — Leque do Deus: a stacked deck slides out from behind the title slab and is dealt into a fan.
const B_STACK_T0 := 0.18
const B_STACK_IN := 0.24
const B_STACK_DROP := -270.0
const B_STACK_C := [Vector2(352, 448), Vector2(360, 446), Vector2(368, 450)]
const B_STACK_ROT := [-12.0, -2.0, 9.0]
const B_SWING := [-16.0, -7.0, 14.0]
const B_LAND := [2.6, 2.0, -2.4]
const B_DEAL_T0 := [0.64, 0.53, 0.42]
const B_DEAL_DUR := 0.44
const B_ARC := [56.0, 22.0, 56.0]

# Option C — Revelação Solar: dark slabs rise and a blade of sunlight wakes them from left to right.
const C_RISE_T0 := 0.14
const C_RISE_STAG := 0.05
const C_RISE_DUR := 0.56
const C_RISE_DROP := 46.0
const C_SWEEP_T0 := 0.36
const C_SWEEP_DUR := 0.62
const C_SWEEP_X0 := -30.0
const C_SWEEP_X1 := 760.0
const C_SWEEP_Y0 := 325.0
const C_SWEEP_Y1 := 860.0

# Option D — Choque das Rochas (creator): three rocks rise together, collide, then are thrown apart, more crooked.
const D_EMERGE_T0 := 0.16
const D_HIT := 0.60
const D_SEP := 0.695
const D_SEP_DUR := 0.48
const D_START_C := [Vector2(196, 832), Vector2(360, 792), Vector2(524, 828)]
const D_START_ROT := [-17.0, 7.0, 15.0]
const D_START_S := 0.74
const D_HIT_C := [Vector2(276, 592), Vector2(360, 596), Vector2(444, 594)]
const D_HIT_ROT := [9.0, -2.5, -8.5]
const D_HIT_S := 0.86
const D_COMP_C := [Vector2(283.6, 594), Vector2(360, 598), Vector2(436.4, 594)]
const D_COMP_ROT := [10.5, -1.0, -10.0]
const D_COMP_S := 0.80
const D_OVER_ROT := [-9.4, 5.4, -8.4]
const D_ARC := [14.0, 28.0, 14.0]

var option := "A"
var auto_mode := false
var movie_mode := false
var busy := false
var built := false
var t := 0.0
var meta: Dictionary = {}

var shade: ColorRect
var world: Control
var cards_holder: Control
var chunk_holder: Control
var head: Panel
var canv_glow: FxCanvas
var canv_add: FxCanvas
var canv_top: FxCanvas
var hint: Label
var cards: Array = []
var snap_vps: Array = []
var soft_tex: ImageTexture

var dust: Array = []
var chips: Array = []
var sparks: Array = []
var shake_events: Array = []
var head_jolts: Array = []

var picked := false
var pick_i := -1
var pick_t := -1.0
var pick_start_center := Vector2.ZERO
var pick_start_rot := 0.0
var entered_rest := false
var done := false
var done_t := -1.0
var finished_emitted := false


# ---------------------------------------------------------------------------------------------------------------
# Setup / timeline
# ---------------------------------------------------------------------------------------------------------------

func _data_node() -> Node:
	return get_node("/root/Data")


func _group_digits(n: int) -> String:
	return str(get_node("/root/Achievements").group_digits(n))


func begin(opt: String, auto: bool) -> void:
	if busy:
		return
	busy = true
	option = opt if OPTION_NAMES.has(opt) else "A"
	auto_mode = auto
	movie_mode = Engine.get_write_movie_path() != ""
	_clear_scene()
	meta = _meta()
	_build_static()
	_build_cards()
	_build_snapshots()
	_setup_entrance_fx()
	for _k in 4:
		await get_tree().process_frame
	for vp in snap_vps:
		(vp as SubViewport).render_target_update_mode = SubViewport.UPDATE_DISABLED
	for i in 3:
		cards[i]["snap_tex"] = (snap_vps[i] as SubViewport).get_texture()
	t = 0.0
	picked = false
	pick_i = -1
	pick_t = -1.0
	entered_rest = false
	done = false
	done_t = -1.0
	finished_emitted = false
	if hint != null:
		hint.text = "Opção %s · clique numa carta para escolher\nR repete · 1–4 troca · Esc sai" % OPTION_NAMES[option]
	built = true
	busy = false
	_redraw_fx()


func _meta() -> Dictionary:
	match option:
		"A":
			return {"end": 1.22, "rest_y": [590.0, 590.0, 590.0], "rest_rot": [0.0, 0.0, 0.0]}
		"B":
			return {"end": 1.24, "rest_y": [590.0, 590.0, 590.0], "rest_rot": [0.0, 0.0, 0.0]}
		"C":
			return {"end": 1.18, "rest_y": [590.0, 590.0, 590.0], "rest_rot": [0.0, 0.0, 0.0]}
		_:
			return {"end": 1.55, "rest_y": [594.0, 588.0, 598.0], "rest_rot": [-6.0, 3.2, -5.2]}


func _clear_scene() -> void:
	for c in get_children():
		remove_child(c)
		c.queue_free()
	cards.clear()
	snap_vps.clear()
	dust.clear()
	chips.clear()
	sparks.clear()
	shake_events.clear()
	head_jolts.clear()
	shade = null
	world = null
	cards_holder = null
	chunk_holder = null
	head = null
	canv_glow = null
	canv_add = null
	canv_top = null
	hint = null
	built = false
	done = false
	finished_emitted = false


func _rest_center(i: int) -> Vector2:
	return Vector2(float(CARD_CX[i]), float(meta["rest_y"][i]))


func _rest_rot(i: int) -> float:
	return float(meta["rest_rot"][i])


func _build_static() -> void:
	if soft_tex == null:
		soft_tex = _make_soft_tex()
	var bg := TextureRect.new()
	bg.texture = load(BG_PATH)
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_SCALE
	bg.position = Vector2.ZERO
	bg.size = Vector2(W, H)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)
	shade = ColorRect.new()
	shade.color = Color(0.05, 0.03, 0.02, 0.0)
	shade.position = Vector2.ZERO
	shade.size = Vector2(W, H)
	shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(shade)
	world = Control.new()
	world.position = Vector2.ZERO
	world.size = Vector2(W, H)
	world.mouse_filter = Control.MOUSE_FILTER_PASS
	add_child(world)
	canv_glow = _make_canvas("glow", true, -20)
	world.add_child(canv_glow)
	cards_holder = Control.new()
	cards_holder.size = Vector2(W, H)
	cards_holder.mouse_filter = Control.MOUSE_FILTER_PASS
	cards_holder.z_index = 0
	world.add_child(cards_holder)
	canv_add = _make_canvas("add", true, 30)
	world.add_child(canv_add)
	canv_top = _make_canvas("top", false, 40)
	world.add_child(canv_top)
	chunk_holder = Control.new()
	chunk_holder.size = Vector2(W, H)
	chunk_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chunk_holder.z_index = 50
	world.add_child(chunk_holder)

	head = StoneUi.panel("sand", Vector2(36, 112), Vector2(648, 176))
	head.offset_transform_enabled = true
	head.offset_transform_visual_only = true
	head.offset_transform_pivot_ratio = Vector2(0.5, 1.0)
	head.offset_transform_position = Vector2(0, -150)
	head.modulate.a = 0.0
	head.z_index = 100
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(head)
	var ht := StoneUi.engraved(StoneUi.sentence(tr("SPELL_UPGRADE_TITLE")), 40, "head")
	ht.position = Vector2(0, 26)
	ht.size = Vector2(648, 70)
	head.add_child(ht)
	var hs := StoneUi.engraved(tr("SPELL_UPGRADE_SUB") % _group_digits(int(_data_node().SPELL_UPGRADE_SCORE_STEP)), 28, "head")
	hs.position = Vector2(0, 102)
	hs.size = Vector2(648, 44)
	head.add_child(hs)

	if not movie_mode and not auto_mode:
		var hb := ColorRect.new()
		hb.color = Color(0.05, 0.03, 0.02, 0.74)
		hb.position = Vector2(58, 1088)
		hb.size = Vector2(604, 78)
		hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
		hb.z_index = 199
		add_child(hb)
		hint = StoneUi.outlined("", 20, "body")
		hint.position = Vector2(66, 1094)
		hint.size = Vector2(588, 66)
		hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		hint.z_index = 200
		add_child(hint)


func _make_canvas(layer: String, additive: bool, z: int) -> FxCanvas:
	var c := FxCanvas.new()
	c.stage = self
	c.layer_name = layer
	c.position = Vector2.ZERO
	c.size = Vector2(W, H)
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.z_index = z
	if additive:
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		c.material = m
	return c


func _make_soft_tex() -> ImageTexture:
	var n := 96
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := float(n - 1) * 0.5
	for y in n:
		for x in n:
			var d := Vector2(float(x) - c, float(y) - c).length() / c
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			a = pow(a, 1.35)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	img.generate_mipmaps()
	return ImageTexture.create_from_image(img)


func _make_panel_card(sid: String, lv: int) -> Dictionary:
	var c := StoneUi.panel("lapis", Vector2.ZERO, Vector2(CW, CH))
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sym := int(_data_node().spell_def(sid).symbol)
	var g := TextureRect.new()
	g.texture = StoneUi.tex("glyph_" + GLYPH_NAMES[clampi(sym, 0, 5)])
	g.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	g.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	g.position = Vector2(CW * 0.5 - 58.0, 28.0)
	g.size = Vector2(116.0, 116.0)
	g.pivot_offset = Vector2(58.0, 58.0)
	g.modulate = SYM_COLORS[clampi(sym, 0, 5)]
	g.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.add_child(g)
	var nm := StoneUi.engraved(_data_node().spell_name(sid), 28, "head", true)
	nm.position = Vector2(6, 156)
	nm.size = Vector2(CW - 12.0, 44)
	nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	c.add_child(nm)
	var lvl := StoneUi.engraved(tr("SPELL_LVL_ARROW") % [lv, lv + 1], 32, "num", true)
	lvl.add_theme_color_override("font_color", StoneUi.GOLD)
	lvl.position = Vector2(0, 202)
	lvl.size = Vector2(CW, 40)
	c.add_child(lvl)
	var nx := StoneUi.engraved(tr("SPELL_NEXT_%s_%d" % [sid, lv + 1]), 20, "body", true)
	nx.add_theme_color_override("font_color", Color("cfe0ff"))
	nx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	nx.position = Vector2(12, 246)
	nx.size = Vector2(CW - 24.0, 80)
	nx.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	c.add_child(nx)
	return {"panel": c, "glyph": g}


func _build_cards() -> void:
	for i in 3:
		var sid: String = PICKS[i]
		var lv := 1
		var root := Control.new()
		root.size = Vector2(CW, CH)
		root.pivot_offset = Vector2(CW * 0.5, CH * 0.5)
		root.position = _rest_center(i) - HALF
		root.mouse_filter = Control.MOUSE_FILTER_STOP
		root.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		root.z_index = [1, 2, 3][i]
		root.visible = false
		var card := {
			"i": i, "sid": sid, "lv": lv, "root": root, "panel": null, "glyph": null, "sil": null, "clip": null,
			"rest_center": _rest_center(i), "rest_rot": _rest_rot(i), "snap_tex": null,
			"crack_edges": [], "crack_origin": Vector2.ZERO, "crack_max_r": 1.0, "chunk_nodes": [],
			"cur_center": _rest_center(i), "cur_scale": 1.0,
		}
		if option == "C":
			var sil := StoneUi.panel("lapis", Vector2.ZERO, Vector2(CW, CH))
			sil.mouse_filter = Control.MOUSE_FILTER_IGNORE
			sil.modulate = Color(0.27, 0.32, 0.52, 1.0)
			root.add_child(sil)
			var clip := Control.new()
			clip.position = Vector2(-4, 0)
			clip.size = Vector2(0, 392)
			clip.clip_contents = true
			clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
			root.add_child(clip)
			var built_c: Dictionary = _make_panel_card(sid, lv)
			var p: Panel = built_c["panel"]
			p.position = Vector2(4, 0)
			clip.add_child(p)
			card["sil"] = sil
			card["clip"] = clip
			card["panel"] = p
			card["glyph"] = built_c["glyph"]
		else:
			var built_c: Dictionary = _make_panel_card(sid, lv)
			var p: Panel = built_c["panel"]
			p.position = Vector2.ZERO
			root.add_child(p)
			card["panel"] = p
			card["glyph"] = built_c["glyph"]
		root.gui_input.connect(_on_card_gui.bind(i))
		cards_holder.add_child(root)
		cards.append(card)


func _build_snapshots() -> void:
	for i in 3:
		var vp := SubViewport.new()
		vp.size = SNAP_SIZE
		vp.transparent_bg = true
		vp.disable_3d = true
		vp.gui_disable_input = true
		vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
		var built_c: Dictionary = _make_panel_card(PICKS[i], 1)
		var p: Panel = built_c["panel"]
		p.position = SNAP_OFFSET
		vp.add_child(p)
		add_child(vp)
		snap_vps.append(vp)


# ---------------------------------------------------------------------------------------------------------------
# Process
# ---------------------------------------------------------------------------------------------------------------

func _process(delta: float) -> void:
	if not built:
		return
	t += delta
	_update_head(t)
	if not picked:
		if t < float(meta["end"]):
			match option:
				"A": _entrance_A(t)
				"B": _entrance_B(t)
				"C": _entrance_C(t)
				"D": _entrance_D(t)
		elif not entered_rest:
			_snap_rest_all()
			entered_rest = true
		if auto_mode and t >= float(meta["end"]) + PICK_HOLD:
			_pick(1)
	if picked:
		_update_pick(t)
	# overlay alpha (shade) + world shake
	var oa := _overlay_alpha()
	world.modulate.a = oa
	shade.color.a = 0.82 * _ease_out_cubic(clampf(t / 0.35, 0.0, 1.0)) * oa
	var sh := Vector2.ZERO
	for ev in shake_events:
		var dt: float = t - float(ev["t"])
		if dt >= 0.0 and dt < 0.85:
			var env: float = exp(-dt * float(ev["decay"]))
			sh += Vector2(cos(dt * float(ev["freq"]) * 1.13), sin(dt * float(ev["freq"]) * 0.97)) * float(ev["amp"]) * env
	world.position = sh
	if picked and not done and (t - pick_t) >= PICK_DONE:
		done = true
		done_t = t
		world.visible = false
		head.visible = false
		shade.color.a = 0.0
	if done and auto_mode and not finished_emitted and t >= done_t + AUTO_END_HOLD:
		finished_emitted = true
		finished.emit()
	_redraw_fx()


func _redraw_fx() -> void:
	if canv_glow != null:
		canv_glow.queue_redraw()
	if canv_add != null:
		canv_add.queue_redraw()
	if canv_top != null:
		canv_top.queue_redraw()


func _overlay_alpha() -> float:
	if picked:
		var u: float = t - pick_t
		if u >= PICK_CLOSE:
			return 1.0 - _smooth(clampf((u - PICK_CLOSE) / PICK_FADE, 0.0, 1.0))
	return 1.0


func _update_head(t: float) -> void:
	if head == null:
		return
	var k: float = clampf((t - 0.04) / 0.30, 0.0, 1.0)
	var y: float = lerpf(-150.0, 0.0, k * k) if k < 1.0 else 0.0
	var sq: float = 0.0
	if t > 0.34:
		var s: float = t - 0.34
		sq = exp(-s * 12.0) * cos(s * 28.0)
	var jolt := 0.0
	for ev in head_jolts:
		var dt: float = t - float(ev["t"])
		if dt >= 0.0 and dt < 0.8:
			jolt += float(ev["amp"]) * exp(-dt * 11.0) * sin(dt * 58.0)
	head.offset_transform_position = Vector2(0.0, y + jolt)
	head.offset_transform_scale = Vector2(1.0 + 0.04 * sq, 1.0 - 0.05 * sq)
	head.modulate.a = _ease_out_cubic(clampf(k * 3.0, 0.0, 1.0)) * _overlay_alpha()
	var ph := -1.0
	if t >= 0.55:
		var cyc: float = fmod(t - 0.55, 3.2)
		if cyc < 0.75:
			ph = lerpf(-0.45, 1.45, _ease_in_out_sine(cyc / 0.75))
	if head.material is ShaderMaterial:
		(head.material as ShaderMaterial).set_shader_parameter("phase", ph)


func _set_pose(card: Dictionary, center: Vector2, rot_deg: float, sx: float, sy: float, alpha: float, z: int) -> void:
	var root: Control = card["root"]
	root.position = center - HALF
	root.rotation = deg_to_rad(rot_deg)
	root.scale = Vector2(sx, sy)
	root.modulate = Color(1, 1, 1, alpha)
	root.z_index = z
	card["cur_center"] = center
	card["cur_scale"] = (absf(sx) + absf(sy)) * 0.5


func _snap_rest_all() -> void:
	if option == "C":
		for card in cards:
			var clip: Control = card["clip"]
			if clip != null:
				clip.size = Vector2(206, 392)
			var sil: Panel = card["sil"]
			if sil != null:
				sil.visible = false
			var gl: TextureRect = card["glyph"]
			if gl != null:
				gl.scale = Vector2.ONE
	for i in 3:
		var card: Dictionary = cards[i]
		var root: Control = card["root"]
		root.visible = true
		_set_pose(card, _rest_center(i), _rest_rot(i), 1.0, 1.0, 1.0, [1, 2, 3][i])
		var panel: Panel = card["panel"]
		if panel.material is ShaderMaterial:
			(panel.material as ShaderMaterial).set_shader_parameter("phase", -1.0)


# ---------------------------------------------------------------------------------------------------------------
# Entrance A — Desabamento
# ---------------------------------------------------------------------------------------------------------------

func _entrance_A(t: float) -> void:
	for i in 3:
		var card: Dictionary = cards[i]
		var root: Control = card["root"]
		var t0: float = float(A_START[i])
		var imp: float = t0 + A_FALL
		var cx: float = float(CARD_CX[i])
		var s: float = t - imp
		if t < t0:
			root.visible = false
			continue
		root.visible = true
		var mat := card["panel"].material as ShaderMaterial
		if s < 0.0:
			var p: float = clampf((t - t0) / A_FALL, 0.0, 1.0)
			var y_top: float = lerpf(-420.0, 420.0, pow(p, 2.15))
			var dx: float = float(A_DX[i]) * (1.0 - p) * (1.0 - p)
			var rot: float = lerpf(float(A_ROT[i]), 0.0, pow(p, 1.35))
			var sc: float = lerpf(0.94, 1.0, sqrt(p))
			_set_pose(card, Vector2(cx + dx + HALF.x, y_top + HALF.y), rot, sc, sc, clampf(p * 7.0, 0.0, 1.0), 5 + i)
			mat.set_shader_parameter("phase", -1.0)
		else:
			var bounce: float = -22.0 * exp(-s * 8.5) * sin(s * 26.0)
			var sq: float = exp(-s * 13.0) * cos(s * 28.0)
			var sy: float = 1.0 - 0.095 * sq
			var sx: float = 1.0 + 0.060 * sq
			var rot_w: float = float(A_WOB[i]) * 2.1 * exp(-s * 9.0) * sin(s * 25.0)
			var cy: float = 420.0 + CH - CH * sy + bounce
			_set_pose(card, Vector2(cx, cy), rot_w, sx, sy, 1.0, 5 + i)
			mat.set_shader_parameter("phase", _sheen_phase(t, imp + 0.10, 0.55, 3.6))


# ---------------------------------------------------------------------------------------------------------------
# Entrance B — Leque do Deus
# ---------------------------------------------------------------------------------------------------------------

func _B_center(i: int, p: float) -> Vector2:
	var s0: Vector2 = B_STACK_C[i]
	var f: Vector2 = cards[i]["rest_center"]
	var xe: float = lerpf(s0.x, f.x, _ease_out_back(p, 0.95))
	var ye: float = lerpf(s0.y, f.y, _ease_out_cubic(p)) - float(B_ARC[i]) * sin(PI * p)
	return Vector2(xe, ye)


func _entrance_B(t: float) -> void:
	var stack_k: float = _ease_out_cubic(clampf((t - B_STACK_T0) / B_STACK_IN, 0.0, 1.0))
	var shift: float = lerpf(B_STACK_DROP, 0.0, stack_k)
	for i in 3:
		var card: Dictionary = cards[i]
		var root: Control = card["root"]
		if t < B_STACK_T0:
			root.visible = false
			continue
		root.visible = true
		var mat := card["panel"].material as ShaderMaterial
		var d0: float = float(B_DEAL_T0[i])
		if t < d0:
			var c0: Vector2 = B_STACK_C[i] + Vector2(0.0, shift)
			_set_pose(card, c0, float(B_STACK_ROT[i]), 0.82, 0.82, clampf((t - B_STACK_T0) / 0.08, 0.0, 1.0), [1, 2, 3][i])
			mat.set_shader_parameter("phase", -1.0)
			continue
		var p: float = clampf((t - d0) / B_DEAL_DUR, 0.0, 1.0)
		if p < 1.0:
			var c: Vector2 = _B_center(i, p)
			var sc: float = lerpf(0.82, 1.0, _ease_out_cubic(p)) + 0.045 * sin(PI * p)
			var rot: float
			if p < 0.36:
				rot = lerpf(float(B_STACK_ROT[i]), float(B_SWING[i]), _ease_out_cubic(p / 0.36))
			else:
				rot = lerpf(float(B_SWING[i]), float(B_LAND[i]), _ease_in_out_cubic((p - 0.36) / 0.64))
			_set_pose(card, c, rot, sc, sc, 1.0, 20)
			mat.set_shader_parameter("phase", -1.0)
		else:
			var s: float = t - (d0 + B_DEAL_DUR)
			var damp: float = exp(-s * 12.0)
			var c: Vector2 = (card["rest_center"] as Vector2) + Vector2(0.0, -3.5 * damp * sin(s * 20.0))
			var rot: float = float(B_LAND[i]) * damp * cos(s * 20.0)
			var sc: float = 1.0 + 0.022 * damp * cos(s * 20.0)
			_set_pose(card, c, rot, sc, sc, 1.0, 3)
			mat.set_shader_parameter("phase", _sheen_phase(t, d0 + B_DEAL_DUR + 0.05, 0.55, 3.8))


# ---------------------------------------------------------------------------------------------------------------
# Entrance C — Revelação Solar
# ---------------------------------------------------------------------------------------------------------------

func _sweep_x(t: float) -> float:
	var k: float = clampf((t - C_SWEEP_T0) / C_SWEEP_DUR, 0.0, 1.0)
	return lerpf(C_SWEEP_X0, C_SWEEP_X1, _ease_in_out_cubic(k))


func _sweep_inv(x: float) -> float:
	var lo: float = C_SWEEP_T0
	var hi: float = C_SWEEP_T0 + C_SWEEP_DUR
	for _k in 24:
		var mid: float = (lo + hi) * 0.5
		if _sweep_x(mid) < x:
			lo = mid
		else:
			hi = mid
	return (lo + hi) * 0.5


func _c_beam_alpha(t: float) -> float:
	if t < C_SWEEP_T0 - 0.02 or t > C_SWEEP_T0 + C_SWEEP_DUR + 0.08:
		return 0.0
	var a_in: float = _smooth(clampf((t - (C_SWEEP_T0 - 0.02)) / 0.10, 0.0, 1.0))
	var a_out: float = 1.0 - _smooth(clampf((t - (C_SWEEP_T0 + C_SWEEP_DUR - 0.07)) / 0.15, 0.0, 1.0))
	return a_in * a_out


func _entrance_C(t: float) -> void:
	var sx_beam: float = _sweep_x(t)
	for i in 3:
		var card: Dictionary = cards[i]
		var root: Control = card["root"]
		var appear: float = clampf((t - (0.07 + C_RISE_STAG * i)) / 0.20, 0.0, 1.0)
		if appear <= 0.0:
			root.visible = false
			continue
		root.visible = true
		var rs: float = C_RISE_T0 + C_RISE_STAG * i
		var k: float = clampf((t - rs) / C_RISE_DUR, 0.0, 1.0)
		var e: float = _ease_out_cubic(k)
		var center := Vector2(float(CARD_CX[i]), lerpf(590.0 + C_RISE_DROP, 590.0, e))
		var sc: float = lerpf(0.90, 1.0, e)
		_set_pose(card, center, 0.0, sc, sc, _smooth(appear), 0)
		var reveal: float = clampf((sx_beam - center.x) / sc + 99.0 + 4.0, 0.0, 206.0)
		var clip: Control = card["clip"]
		clip.size = Vector2(reveal, 392.0)
		var sil: Panel = card["sil"]
		sil.visible = reveal < 205.2
		var tg: float = _sweep_inv(float(CARD_CX[i]))
		var gs: float = t - tg
		var glyph: TextureRect = card["glyph"]
		if gs >= 0.0 and gs < 0.55:
			glyph.scale = Vector2.ONE * (1.0 + 0.22 * exp(-gs * 7.5) * sin(gs * 24.0))
		else:
			glyph.scale = Vector2.ONE
		var sh_start: float = _sweep_inv(float(CARD_CX[i]) - 25.0) + 0.05
		var sh_k: float = clampf((t - sh_start) / 0.62, 0.0, 1.0)
		var mat := card["panel"].material as ShaderMaterial
		mat.set_shader_parameter("phase", lerpf(-0.45, 1.45, _ease_in_out_sine(sh_k)))


# ---------------------------------------------------------------------------------------------------------------
# Entrance D — Choque das Rochas (creator's idea)
# ---------------------------------------------------------------------------------------------------------------

func _entrance_D(t: float) -> void:
	for i in 3:
		var card: Dictionary = cards[i]
		var root: Control = card["root"]
		var appear: float = _smooth(clampf((t - 0.10) / 0.16, 0.0, 1.0))
		if appear <= 0.0:
			root.visible = false
			continue
		root.visible = true
		var mat := card["panel"].material as ShaderMaterial
		mat.set_shader_parameter("phase", -1.0)
		var zi: int = [1, 2, 3][i]
		if t < D_HIT:
			var k: float = clampf((t - D_EMERGE_T0) / (D_HIT - D_EMERGE_T0), 0.0, 1.0)
			var s0: Vector2 = D_START_C[i]
			var h0: Vector2 = D_HIT_C[i]
			var c := Vector2(lerpf(s0.x, h0.x, pow(k, 1.65)), lerpf(s0.y, h0.y, pow(k, 1.45)))
			var rot: float = lerpf(float(D_START_ROT[i]), float(D_HIT_ROT[i]), _ease_in_out_cubic(k))
			var sc: float = lerpf(D_START_S, D_HIT_S, _ease_out_cubic(k))
			_set_pose(card, c, rot, sc, sc, appear, zi)
		elif t < D_SEP:
			var q: float = _ease_out_cubic(clampf((t - D_HIT) / 0.07, 0.0, 1.0))
			var c: Vector2 = (D_HIT_C[i] as Vector2).lerp(D_COMP_C[i], q)
			var rot: float = lerpf(float(D_HIT_ROT[i]), float(D_COMP_ROT[i]), q)
			var sc: float = lerpf(D_HIT_S, D_COMP_S, q)
			var dt: float = t - D_HIT
			var jolt: float = 1.4 * sin(dt * 85.0) * exp(-dt * 28.0)
			_set_pose(card, c, rot + jolt, sc, sc, 1.0, zi)
		else:
			var u: float = t - D_SEP
			var p: float = u / D_SEP_DUR
			var spring: float = 1.0 - exp(-4.0 * p) * cos(4.4 * p)
			var rest_c: Vector2 = card["rest_center"]
			var rest_rot: float = float(card["rest_rot"])
			var c: Vector2 = (D_COMP_C[i] as Vector2).lerp(rest_c, spring)
			c.y -= float(D_ARC[i]) * sin(PI * clampf(p, 0.0, 1.0))
			var rot: float
			var sc: float
			if p < 1.0:
				rot = lerpf(float(D_COMP_ROT[i]), float(D_OVER_ROT[i]), _ease_out_cubic(p))
				sc = lerpf(D_COMP_S, 1.025, _ease_out_cubic(p))
			else:
				var s: float = u - D_SEP_DUR
				var damp: float = exp(-8.0 * s)
				rot = rest_rot + (float(D_OVER_ROT[i]) - rest_rot) * damp * cos(22.0 * s)
				sc = 1.0 + 0.025 * damp * cos(22.0 * s)
				c.y += 2.5 * damp * sin(22.0 * s)
			_set_pose(card, c, rot, sc, sc, 1.0, zi)


# ---------------------------------------------------------------------------------------------------------------
# Pick and destruction (shared by A-D)
# ---------------------------------------------------------------------------------------------------------------

func _on_card_gui(ev: InputEvent, i: int) -> void:
	if auto_mode or busy or picked or done:
		return
	if t < float(meta["end"]) - 0.15:
		return
	if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
		_pick(i)


func _input(event: InputEvent) -> void:
	if movie_mode or busy:
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_1: begin("A", false)
			KEY_2: begin("B", false)
			KEY_3: begin("C", false)
			KEY_4: begin("D", false)
			KEY_R, KEY_SPACE: begin(option, false)
			KEY_ESCAPE: get_tree().quit()
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and done:
		begin(option, false)


func _pick(i: int) -> void:
	if picked or done or busy:
		return
	_snap_rest_all()
	picked = true
	pick_i = i
	pick_t = t
	var ch: Dictionary = cards[i]
	pick_start_center = ch["rest_center"]
	pick_start_rot = float(ch["rest_rot"])
	for c in cards:
		(c["root"] as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	_prepare_shatter(i)
	_spawn_destruction_fx(i)


func _chosen_pose(u: float) -> Dictionary:
	var c0: Vector2 = pick_start_center
	var r0: float = pick_start_rot
	var target := Vector2(360.0, 640.0)
	if u < 0.06:
		var dip: float = sin(PI * clampf(u / 0.06, 0.0, 1.0))
		return {"center": c0, "rot": r0, "scale": lerpf(1.0, 0.955, dip)}
	var k: float = clampf((u - 0.06) / 0.58, 0.0, 1.0)
	var c: Vector2 = c0.lerp(target, _ease_out_cubic(k))
	c.y -= 14.0 * sin(PI * k) * (1.0 - 0.35 * k)
	var sc: float = lerpf(1.0, 1.40, _ease_out_back(k, 1.25))
	var rot: float = lerpf(r0, 0.0, _ease_out_cubic(clampf(k * 1.7, 0.0, 1.0)))
	if k >= 1.0:
		var s: float = u - 0.64
		if s > 0.0:
			var damp: float = exp(-s * 8.0)
			sc = 1.40 + 0.018 * damp * sin(s * 20.0)
			c.y += 3.0 * damp * sin(s * 22.0)
			rot = 0.0
	return {"center": c, "rot": rot, "scale": sc}


func _reject_kick(u: float, away: float) -> Array:
	var k: float = clampf((u - 0.02) / (PICK_BURST - 0.02), 0.0, 1.0)
	var env: float = sin(PI * k)
	return [5.0 * away * env, 0.9 * away * env * sin(u * 95.0), 1.0 + 0.035 * env]


func _update_pick(t: float) -> void:
	var u: float = t - pick_t
	var ch: Dictionary = cards[pick_i]
	var pose: Dictionary = _chosen_pose(u)
	var sc: float = float(pose["scale"])
	_set_pose(ch, pose["center"], float(pose["rot"]), sc, sc, 1.0, 60)
	var cmat := ch["panel"].material as ShaderMaterial
	cmat.set_shader_parameter("phase", _sheen_phase(t, pick_t + 0.20, 0.62, 99.0))
	for i in 3:
		if i == pick_i:
			continue
		var card: Dictionary = cards[i]
		var root: Control = card["root"]
		if u < PICK_BURST:
			root.visible = true
			var away: float = signf((card["rest_center"] as Vector2).x - (ch["rest_center"] as Vector2).x)
			var kick: Array = _reject_kick(u, away)
			root.position = (card["rest_center"] as Vector2) - HALF + Vector2(float(kick[0]), 0.0)
			root.rotation = deg_to_rad(float(card["rest_rot"]) + float(kick[1]))
			root.scale = Vector2(float(kick[2]), float(kick[2]))
			root.modulate = Color(1, 1, 1, 1)
			root.z_index = 1
		else:
			root.visible = false
		for chd in card["chunk_nodes"]:
			var tau: float = u - PICK_BURST - float(chd["delay"])
			var node: Node2D = chd["node"]
			if tau <= 0.0 or tau > 0.98:
				node.visible = false
				continue
			node.visible = true
			var tt: float = tau
			node.position = (chd["start_pos"] as Vector2) + (chd["v0"] as Vector2) * tt + Vector2(0.0, 0.5 * float(chd["g"]) * tt * tt)
			node.rotation = float(chd["start_rot"]) + float(chd["spin"]) * tt
			var scl: float = 1.0 - 0.06 * clampf(tt / 0.9, 0.0, 1.0)
			node.scale = Vector2(scl, scl)
			var a: float = 1.0
			if tt > 0.50:
				a = 1.0 - clampf((tt - 0.50) / 0.44, 0.0, 1.0)
			node.modulate.a = a


func _prepare_shatter(chosen: int) -> void:
	var ch_center: Vector2 = cards[chosen]["rest_center"]
	for i in 3:
		if i == chosen:
			continue
		var card: Dictionary = cards[i]
		var away: float = signf((card["rest_center"] as Vector2).x - ch_center.x)
		var frac_x: float = 0.80 if away < 0.0 else 0.20
		var origin := Vector2(SNAP_OFFSET.x + frac_x * CW, 0.42 * CH)
		var v: Dictionary = _voronoi(origin, 710 + i * 37)
		card["crack_origin"] = origin
		card["crack_edges"] = v["edges"]
		card["crack_max_r"] = float(v["max_r"])
		_spawn_chunks(card, v["cells"], origin, away)


func _voronoi(origin: Vector2, seed_val: int) -> Dictionary:
	var r := RandomNumberGenerator.new()
	r.seed = seed_val
	var rect := Rect2(SNAP_OFFSET.x, 0.0, CW, 376.0)
	var sites: Array = []
	var cols := 3
	var rows := 4
	for row in rows:
		for col in cols:
			var px: float = rect.position.x + (float(col) + 0.5 + r.randf_range(-0.30, 0.30)) * rect.size.x / float(cols)
			var py: float = rect.position.y + (float(row) + 0.5 + r.randf_range(-0.30, 0.30)) * rect.size.y / float(rows)
			sites.append(Vector2(px, py))
	sites.append(origin + Vector2(r.randf_range(-10.0, 10.0), r.randf_range(-10.0, 10.0)))
	sites.append(origin + Vector2(r.randf_range(-28.0, 28.0), r.randf_range(26.0, 46.0)))
	for k in sites.size():
		var s: Vector2 = sites[k]
		sites[k] = Vector2(clampf(s.x, rect.position.x + 8.0, rect.end.x - 8.0), clampf(s.y, rect.position.y + 8.0, rect.end.y - 8.0))
	var cells: Array = []
	var edges: Array = []
	var seen := {}
	var max_r := 1.0
	for i in sites.size():
		var poly := PackedVector2Array([
			Vector2(rect.position.x, rect.position.y), Vector2(rect.end.x, rect.position.y),
			Vector2(rect.end.x, rect.end.y), Vector2(rect.position.x, rect.end.y)])
		for j in sites.size():
			if i == j:
				continue
			var a: Vector2 = sites[i]
			var b: Vector2 = sites[j]
			var mid: Vector2 = (a + b) * 0.5
			poly = _clip_poly(poly, mid, b - a)
			if poly.size() < 3:
				break
		if poly.size() < 3:
			continue
		var sarea := 0.0
		var cen := Vector2.ZERO
		for k in poly.size():
			var p0: Vector2 = poly[k]
			var p1: Vector2 = poly[(k + 1) % poly.size()]
			var cr: float = p0.x * p1.y - p1.x * p0.y
			sarea += cr
			cen += (p0 + p1) * cr
		if absf(sarea) < 320.0:
			continue
		cen /= (3.0 * sarea)
		cells.append({"points": poly, "centroid": cen})
		for k in poly.size():
			var ea: Vector2 = poly[k]
			var eb: Vector2 = poly[(k + 1) % poly.size()]
			var elen: float = ea.distance_to(eb)
			if elen < 6.0:
				continue
			var on_border: bool = (absf(ea.x - rect.position.x) < 0.6 and absf(eb.x - rect.position.x) < 0.6) \
				or (absf(ea.x - rect.end.x) < 0.6 and absf(eb.x - rect.end.x) < 0.6) \
				or (absf(ea.y - rect.position.y) < 0.6 and absf(eb.y - rect.position.y) < 0.6) \
				or (absf(ea.y - rect.end.y) < 0.6 and absf(eb.y - rect.end.y) < 0.6)
			if on_border:
				continue
			var k1 := "%.1f,%.1f" % [ea.x, ea.y]
			var k2 := "%.1f,%.1f" % [eb.x, eb.y]
			var key: String = (k1 + "|" + k2) if k1 < k2 else (k2 + "|" + k1)
			if seen.has(key):
				continue
			seen[key] = true
			edges.append({"a": ea, "b": eb})
			max_r = maxf(max_r, maxf(ea.distance_to(origin), eb.distance_to(origin)) + 8.0)
	return {"cells": cells, "edges": edges, "max_r": max_r}


func _clip_poly(poly: PackedVector2Array, mid: Vector2, n: Vector2) -> PackedVector2Array:
	var out := PackedVector2Array()
	var count := poly.size()
	if count == 0:
		return out
	for k in count:
		var a: Vector2 = poly[k]
		var b: Vector2 = poly[(k + 1) % count]
		var da: float = (a - mid).dot(n)
		var db: float = (b - mid).dot(n)
		var ina: bool = da <= 0.0001
		var inb: bool = db <= 0.0001
		if ina:
			out.append(a)
		if ina != inb:
			var tt: float = da / (da - db)
			out.append(a.lerp(b, tt))
	return out


func _seg_in_circle(a: Vector2, b: Vector2, o: Vector2, rad: float) -> Array:
	var d: Vector2 = b - a
	var f: Vector2 = a - o
	var A: float = d.dot(d)
	if A < 0.0001:
		return []
	var B: float = 2.0 * f.dot(d)
	var C: float = f.dot(f) - rad * rad
	var disc: float = B * B - 4.0 * A * C
	if disc < 0.0:
		return []
	var sq: float = sqrt(disc)
	var t0: float = (-B - sq) / (2.0 * A)
	var t1: float = (-B + sq) / (2.0 * A)
	var lo: float = maxf(0.0, t0)
	var hi: float = minf(1.0, t1)
	if lo >= hi:
		return []
	return [a + d * lo, a + d * hi]


func _spawn_chunks(card: Dictionary, cells: Array, origin: Vector2, away: float) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 9100 + int(card["i"]) * 97
	var rest_rot: float = deg_to_rad(float(card["rest_rot"]))
	var list: Array = []
	for cell in cells:
		var cen: Vector2 = cell["centroid"]
		var pts: PackedVector2Array = cell["points"]
		var local := PackedVector2Array()
		var uv := PackedVector2Array()
		for p in pts:
			local.append(p - cen)
			uv.append(p)
		var n := Node2D.new()
		var dep := Polygon2D.new()
		var dep_pts := PackedVector2Array()
		for p in local:
			dep_pts.append(p * 1.015 + Vector2(2.4, 5.2))
		dep.polygon = dep_pts
		dep.color = Color("081327")
		n.add_child(dep)
		var face := Polygon2D.new()
		face.polygon = local
		face.uv = uv
		face.texture = card["snap_tex"]
		face.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
		n.add_child(face)
		var gpos: Vector2 = _rest_map(card, cen)
		n.position = gpos
		n.rotation = rest_rot
		n.visible = false
		chunk_holder.add_child(n)
		var dir: Vector2 = cen - origin
		if dir.length() < 1.0:
			dir = Vector2(away, -0.5)
		dir = dir.normalized()
		var relx: float = (cen.x - SNAP_OFFSET.x - 99.0) / 99.0
		var rely: float = (cen.y - 170.0) / 170.0
		var vx: float = away * r.randf_range(130.0, 360.0) + dir.x * r.randf_range(50.0, 180.0) + relx * 90.0
		var vy: float = dir.y * r.randf_range(100.0, 220.0) - r.randf_range(110.0, 330.0) + rely * 70.0
		list.append({
			"node": n, "start_pos": gpos, "v0": Vector2(vx, vy), "spin": r.randf_range(-7.5, 7.5),
			"start_rot": rest_rot, "g": 2050.0, "delay": r.randf_range(0.0, 0.01),
		})
	card["chunk_nodes"] = list


func _spawn_destruction_fx(chosen: int) -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 5511 + chosen * 31
	var ch_center: Vector2 = cards[chosen]["rest_center"]
	for i in 3:
		if i == chosen:
			continue
		var card: Dictionary = cards[i]
		var away: float = signf((card["rest_center"] as Vector2).x - ch_center.x)
		var rot: float = deg_to_rad(float(card["rest_rot"]))
		var ctr: Vector2 = card["rest_center"]
		for j in 8:
			var q := Vector2(r.randf_range(-84.0, 84.0), r.randf_range(-145.0, 150.0)).rotated(rot)
			var p0: Vector2 = ctr + q
			var vel := Vector2(away * r.randf_range(80.0, 300.0) + q.x * 1.1 + r.randf_range(-70.0, 70.0), q.y * 0.9 + r.randf_range(-150.0, 30.0))
			var col: Color = Color(0.60, 0.68, 0.88) if j < 5 else SAND_COL
			_add_dust(r, pick_t + PICK_BURST + r.randf_range(0.0, 0.025), r.randf_range(0.48, 0.78), p0, vel, 30.0,
				r.randf_range(26.0, 42.0), r.randf_range(80.0, 132.0), 0.25 if j < 5 else 0.28, col, r.randf_range(0.0, TAU), 0.0, r.randf_range(1.15, 1.6))
		_add_dust(r, pick_t + PICK_BURST, 0.62, ctr + Vector2(away * 25.0, 150.0), Vector2(away * r.randf_range(45.0, 100.0), 18.0), 30.0,
			40.0, 118.0, 0.26, SAND_COL, 0.0, 0.0, 1.5)
		for j in 9:
			var q2 := Vector2(r.randf_range(-92.0, 92.0), r.randf_range(-158.0, 158.0)).rotated(rot)
			var vel := Vector2(away * r.randf_range(150.0, 470.0) + r.randf_range(-170.0, 170.0), -r.randf_range(40.0, 400.0))
			var col2: Color = LAPIS_PALETTE[r.randi_range(0, LAPIS_PALETTE.size() - 1)] if r.randf() > 0.16 else StoneUi.GOLD
			_add_chip(r, pick_t + PICK_BURST + r.randf_range(0.0, 0.02), r.randf_range(0.68, 0.9), ctr + q2, vel, 1750.0,
				r.randf_range(4.5, 10.5), col2, r.randf_range(-8.0, 8.0))
		var origin_g: Vector2 = _rest_map(card, card["crack_origin"])
		for j in 11:
			var q3 := Vector2(r.randf_range(-90.0, 90.0), r.randf_range(-155.0, 155.0)).rotated(rot)
			var dir: Vector2 = (ctr + q3) - origin_g
			if dir.length() < 1.0:
				dir = Vector2(away, -0.4)
			dir = dir.normalized()
			var vel := dir * r.randf_range(110.0, 420.0) + Vector2(away * 120.0, -90.0)
			_add_spark(r, pick_t + PICK_BURST + r.randf_range(0.0, 0.02), r.randf_range(0.3, 0.52), ctr + q3, vel, 480.0,
				r.randf_range(7.0, 17.0), GOLD_HOT if j % 3 != 0 else GOLD, r.randf_range(0.55, 0.9))


# ---------------------------------------------------------------------------------------------------------------
# Particles & FX setup
# ---------------------------------------------------------------------------------------------------------------

func _add_dust(r: RandomNumberGenerator, birth: float, life: float, p0: Vector2, v: Vector2, g: float, s0: float, s1: float, alpha: float, color: Color, rot0: float, spin: float, aspect: float) -> void:
	dust.append({"birth": birth, "life": life, "p0": p0, "v": v, "g": g, "s0": s0, "s1": s1, "a": alpha, "color": color, "rot0": rot0, "spin": spin, "aspect": aspect})


func _rand_chip_shape(r: RandomNumberGenerator) -> PackedVector2Array:
	var n: int = 3 if r.randf() < 0.5 else 4
	var pts := PackedVector2Array()
	for k in n:
		var ang: float = TAU * float(k) / float(n) + r.randf_range(-0.35, 0.35)
		pts.append(Vector2(cos(ang), sin(ang)) * r.randf_range(0.55, 1.0))
	return pts


func _add_chip(r: RandomNumberGenerator, birth: float, life: float, p0: Vector2, v: Vector2, g: float, size: float, color: Color, spin: float) -> void:
	chips.append({"birth": birth, "life": life, "p0": p0, "v": v, "g": g, "size": size, "color": color, "spin": spin, "rot0": r.randf_range(0.0, TAU), "shape": _rand_chip_shape(r)})


func _add_spark(r: RandomNumberGenerator, birth: float, life: float, p0: Vector2, v: Vector2, g: float, size: float, color: Color, alpha: float) -> void:
	sparks.append({"birth": birth, "life": life, "p0": p0, "v": v, "g": g, "size": size, "color": color, "a": alpha})


func _setup_entrance_fx() -> void:
	match option:
		"A": _fx_setup_A()
		"B": _fx_setup_B()
		"C": _fx_setup_C()
		"D": _fx_setup_D()


func _fx_setup_A() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 1101
	for i in 3:
		var imp: float = float(A_START[i]) + A_FALL
		var cx: float = float(CARD_CX[i])
		shake_events.append({"t": imp, "amp": 6.0, "decay": 11.0, "freq": 58.0})
		head_jolts.append({"t": imp, "amp": 4.5})
		for j in 6:
			var side: float = -1.0 if j % 2 == 0 else 1.0
			_add_dust(r, imp + r.randf_range(0.0, 0.02), r.randf_range(0.42, 0.62),
				Vector2(cx + side * r.randf_range(60.0, 100.0), 754.0 + r.randf_range(-6.0, 6.0)),
				Vector2(side * r.randf_range(55.0, 190.0), r.randf_range(-70.0, -12.0)), 30.0,
				r.randf_range(24.0, 38.0), r.randf_range(70.0, 108.0), 0.36, SAND_COL, r.randf_range(0.0, TAU), 0.0, r.randf_range(1.25, 1.8))
		for j in 7:
			_add_chip(r, imp, r.randf_range(0.5, 0.72), Vector2(cx + r.randf_range(-78.0, 78.0), 757.0),
				Vector2(r.randf_range(-270.0, 270.0), -r.randf_range(130.0, 360.0)), 1600.0,
				r.randf_range(4.0, 9.5), LAPIS_PALETTE[r.randi_range(0, LAPIS_PALETTE.size() - 1)], r.randf_range(-8.0, 8.0))


func _fx_setup_B() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 2202
	for i in 3:
		var land: float = float(B_DEAL_T0[i]) + B_DEAL_DUR
		var cx: float = float(CARD_CX[i])
		shake_events.append({"t": land, "amp": 2.2, "decay": 14.0, "freq": 60.0})
		head_jolts.append({"t": land, "amp": 1.6})
		for j in 4:
			var side: float = -1.0 if j % 2 == 0 else 1.0
			_add_dust(r, land + r.randf_range(0.0, 0.015), r.randf_range(0.34, 0.5),
				Vector2(cx + side * r.randf_range(55.0, 88.0), 752.0 + r.randf_range(-6.0, 5.0)),
				Vector2(side * r.randf_range(35.0, 120.0), r.randf_range(-42.0, -8.0)), 30.0,
				r.randf_range(18.0, 28.0), r.randf_range(52.0, 80.0), 0.26, SAND_COL, r.randf_range(-0.3, 0.3), 0.0, r.randf_range(1.2, 1.65))


func _fx_setup_C() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 3303
	for j in 30:
		var px: float = r.randf_range(15.0, 725.0)
		var birth: float = _sweep_inv(px)
		_add_spark(r, birth, r.randf_range(0.35, 0.6), Vector2(px + r.randf_range(-10.0, 10.0), r.randf_range(350.0, 845.0)),
			Vector2(r.randf_range(35.0, 130.0), r.randf_range(-85.0, 25.0)), -10.0,
			r.randf_range(6.0, 16.0), Color(1.0, r.randf_range(0.74, 0.90), r.randf_range(0.42, 0.62)), r.randf_range(0.35, 0.7))
	for i in 3:
		var th: float = _sweep_inv(float(CARD_CX[i]) - 40.0)
		for j in 3:
			_add_dust(r, th + r.randf_range(0.0, 0.10), r.randf_range(0.35, 0.55),
				Vector2(float(CARD_CX[i]) + r.randf_range(-60.0, 40.0), 748.0 + r.randf_range(-4.0, 8.0)),
				Vector2(r.randf_range(40.0, 130.0), r.randf_range(-45.0, 5.0)), 20.0,
				r.randf_range(16.0, 26.0), r.randf_range(48.0, 76.0), 0.24, Color(0.93, 0.78, 0.52), r.randf_range(-0.3, 0.3), 0.0, r.randf_range(1.2, 1.7))


func _fx_setup_D() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 4404
	shake_events.append({"t": D_HIT, "amp": 9.0, "decay": 10.5, "freq": 56.0})
	head_jolts.append({"t": D_HIT, "amp": 7.0})
	# dust under the emerging rocks
	for j in 10:
		_add_dust(r, r.randf_range(0.10, 0.28), r.randf_range(0.5, 0.7),
			Vector2(r.randf_range(210.0, 510.0), r.randf_range(795.0, 875.0)),
			Vector2(r.randf_range(-35.0, 35.0), r.randf_range(-160.0, -90.0)), 0.0,
			r.randf_range(36.0, 54.0), r.randf_range(100.0, 150.0), 0.34, SAND_COL, r.randf_range(-0.3, 0.3), 0.0, r.randf_range(1.15, 1.6))
	# collision dust
	for j in 18:
		var ang: float = r.randf_range(0.0, TAU)
		var dir := Vector2(cos(ang), sin(ang) - 0.25).normalized()
		var p0 := Vector2(360.0 + r.randf_range(-95.0, 95.0), 590.0 + r.randf_range(-125.0, 120.0))
		var v := Vector2(dir.x * r.randf_range(90.0, 290.0), dir.y * r.randf_range(60.0, 210.0))
		_add_dust(r, D_HIT + r.randf_range(0.0, 0.03), r.randf_range(0.5, 0.8), p0, v, 20.0,
			r.randf_range(30.0, 50.0), r.randf_range(92.0, 150.0), 0.42, SAND_COL, r.randf_range(0.0, TAU), 0.0, r.randf_range(1.25, 1.7))
	# collision chips
	for j in 24:
		var ang2: float = r.randf_range(0.0, TAU)
		var dir2 := Vector2(cos(ang2), sin(ang2) - 0.35).normalized()
		var p0 := Vector2(360.0 + r.randf_range(-100.0, 100.0), 590.0 + r.randf_range(-135.0, 105.0))
		var v := Vector2(dir2.x * r.randf_range(160.0, 560.0), dir2.y * r.randf_range(160.0, 600.0))
		var col: Color = LAPIS_PALETTE[r.randi_range(0, LAPIS_PALETTE.size() - 1)] if r.randf() > 0.14 else StoneUi.GOLD
		_add_chip(r, D_HIT + r.randf_range(0.0, 0.015), r.randf_range(0.65, 0.9), p0, v, 1750.0, r.randf_range(5.0, 14.0), col, r.randf_range(-9.0, 9.0))
	# push-off dust as they separate
	for j in 8:
		var side: float = -1.0 if j % 2 == 0 else 1.0
		_add_dust(r, D_SEP + r.randf_range(0.0, 0.06), r.randf_range(0.42, 0.62),
			Vector2(360.0 + side * r.randf_range(64.0, 82.0), 640.0 + r.randf_range(-75.0, 80.0)),
			Vector2(side * r.randf_range(70.0, 185.0), r.randf_range(-45.0, 15.0)), 25.0,
			r.randf_range(24.0, 36.0), r.randf_range(70.0, 110.0), 0.30, SAND_COL, r.randf_range(-0.3, 0.3), 0.0, r.randf_range(1.2, 1.65))
	# collision sparks at the two contact seams
	for j in 12:
		var seam := Vector2(318.0, 590.0) if j % 2 == 0 else Vector2(402.0, 590.0)
		var ang3: float = r.randf_range(0.0, TAU)
		var dir3 := Vector2(cos(ang3), sin(ang3) - 0.3).normalized()
		_add_spark(r, D_HIT + r.randf_range(0.0, 0.012), r.randf_range(0.26, 0.44),
			seam + Vector2(r.randf_range(-8.0, 8.0), r.randf_range(-14.0, 14.0)),
			dir3 * r.randf_range(170.0, 480.0), 520.0, r.randf_range(6.0, 14.0), GOLD_HOT, r.randf_range(0.6, 0.95))


# ---------------------------------------------------------------------------------------------------------------
# Rendering (custom draw canvases)
# ---------------------------------------------------------------------------------------------------------------

func _draw_soft(canvas: Control, pos: Vector2, size: Vector2, rot: float, color: Color) -> void:
	canvas.draw_set_transform(pos, rot, Vector2(size.x, size.y))
	canvas.draw_texture_rect(soft_tex, Rect2(-0.5, -0.5, 1.0, 1.0), false, color)
	canvas.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _rest_map(card: Dictionary, snap_pt: Vector2) -> Vector2:
	var local: Vector2 = snap_pt - SNAP_OFFSET - HALF
	return (card["rest_center"] as Vector2) + local.rotated(deg_to_rad(float(card["rest_rot"])))


func _crack_map(card: Dictionary, snap_pt: Vector2, u: float) -> Vector2:
	var away: float = signf((card["rest_center"] as Vector2).x - (cards[pick_i]["rest_center"] as Vector2).x)
	var kick: Array = _reject_kick(u, away)
	var local: Vector2 = snap_pt - SNAP_OFFSET - HALF
	var sc: float = float(kick[2])
	return (card["rest_center"] as Vector2) + Vector2(float(kick[0]), 0.0) + (local * sc).rotated(deg_to_rad(float(card["rest_rot"]) + float(kick[1])))


func paint_fx(canvas: Control, layer_name: String) -> void:
	match layer_name:
		"glow": _paint_glow(canvas)
		"add": _paint_add(canvas)
		"top": _paint_top(canvas)


func _paint_glow(canvas: Control) -> void:
	if option == "B" and not picked:
		for i in 3:
			var d0: float = float(B_DEAL_T0[i])
			var p: float = (t - d0) / B_DEAL_DUR
			if p > 0.0 and p < 1.0:
				var n := 14
				var pts := PackedVector2Array()
				var cols := PackedColorArray()
				var p_lo: float = maxf(0.0, p - 0.55)
				for j in n:
					var pp: float = lerpf(p_lo, p, float(j) / float(n - 1))
					var sc_pp: float = lerpf(0.82, 1.0, _ease_out_cubic(pp)) + 0.045 * sin(PI * pp)
					pts.append(_B_center(i, pp) + Vector2(0.0, 104.0 * sc_pp))
					var edge: float = float(j) / float(n - 1)
					var a: float = 0.68 * pow(edge, 1.4) * minf(1.0, p * 10.0) * (1.0 - _smooth(clampf((p - 0.80) / 0.20, 0.0, 1.0)))
					cols.append(Color(1.0, 0.80, 0.46, a))
				canvas.draw_polyline_colors(pts, cols, 6.0, true)
				_draw_soft(canvas, _B_center(i, p), Vector2(290.0, 400.0), 0.0, Color(1.0, 0.72, 0.38, 0.16 * sin(PI * p)))
	if picked:
		var u: float = t - pick_t
		if u >= 0.0:
			var pose: Dictionary = _chosen_pose(u)
			var a: float = _smooth(clampf((u - 0.08) / 0.34, 0.0, 1.0)) * (0.66 + 0.05 * sin(u * 6.0))
			_draw_soft(canvas, pose["center"], Vector2(580.0, 780.0), 0.0, Color(1.0, 0.68, 0.30, a * 0.55))
			_draw_soft(canvas, pose["center"], Vector2(380.0, 540.0), 0.0, Color(1.0, 0.86, 0.58, a * 0.42))


func _paint_add(canvas: Control) -> void:
	if not picked:
		if option == "A":
			for i in 3:
				var s: float = t - (float(A_START[i]) + A_FALL)
				if s >= 0.0 and s < 0.22:
					var k: float = clampf(s / 0.22, 0.0, 1.0)
					var cx: float = float(CARD_CX[i])
					_draw_soft(canvas, Vector2(cx, 748.0), Vector2(300.0 + 170.0 * k, 90.0 + 74.0 * k), 0.0, Color(1.0, 0.72, 0.36, 0.52 * (1.0 - k)))
					var half: float = lerpf(70.0, 195.0, _ease_out_cubic(k))
					canvas.draw_line(Vector2(cx - half, 756.0), Vector2(cx + half, 756.0), Color(1.0, 0.92, 0.74, 0.82 * (1.0 - k)), 4.0 * (1.0 - k) + 0.8, true)
		elif option == "C":
			var beam: float = _c_beam_alpha(t)
			if beam > 0.0:
				var sx: float = _sweep_x(t)
				_draw_soft(canvas, Vector2(sx, 590.0), Vector2(230.0, 780.0), 0.0, Color(1.0, 0.70, 0.30, 0.50 * beam))
				_draw_soft(canvas, Vector2(sx, 590.0), Vector2(84.0, 700.0), 0.0, Color(1.0, 0.86, 0.58, 0.55 * beam))
				canvas.draw_line(Vector2(sx, C_SWEEP_Y0), Vector2(sx, C_SWEEP_Y1), Color(1.0, 0.93, 0.72, 0.86 * beam), 3.0, true)
				canvas.draw_line(Vector2(sx, C_SWEEP_Y0 + 24.0), Vector2(sx, C_SWEEP_Y1 - 24.0), Color(1.0, 0.98, 0.92, 0.92 * beam), 1.4, true)
			for i in 3:
				var tg: float = _sweep_inv(float(CARD_CX[i]))
				var gs: float = t - tg
				if gs >= -0.02 and gs < 0.50:
					var gg: float = maxf(gs, 0.0)
					var card: Dictionary = cards[i]
					var sym: int = clampi(int(_data_node().spell_def(PICKS[i]).symbol), 0, 5)
					var gc: Color = SYM_COLORS[sym]
					var a: float = 0.62 * exp(-gg * 5.2) * (1.0 - _smooth(clampf((gg - 0.30) / 0.20, 0.0, 1.0))) * _smooth(clampf((gs + 0.02) / 0.04, 0.0, 1.0))
					var gpos := Vector2(float(CARD_CX[i]), float(card["cur_center"].y) + (86.0 - 170.0) * float(card["cur_scale"]))
					_draw_soft(canvas, gpos, Vector2(260.0, 260.0), 0.0, Color(minf(1.0, gc.r * 1.15 + 0.15), minf(1.0, gc.g * 1.15 + 0.12), minf(1.0, gc.b * 1.15 + 0.08), a))
		elif option == "D":
			var th: float = t - D_HIT
			if th >= 0.0 and th < 0.27:
				var k: float = clampf(th / 0.27, 0.0, 1.0)
				var fade: float = (1.0 - k) * (1.0 - k)
				_draw_soft(canvas, Vector2(360.0, 590.0), Vector2(230.0 + 190.0 * k, 210.0 + 170.0 * k), 0.0, Color(1.0, 0.70, 0.32, 0.62 * fade))
				_draw_soft(canvas, Vector2(318.0, 590.0), Vector2(110.0 + 130.0 * k, 150.0 + 140.0 * k), 0.0, Color(1.0, 0.94, 0.78, 0.88 * fade))
				_draw_soft(canvas, Vector2(402.0, 590.0), Vector2(110.0 + 130.0 * k, 150.0 + 140.0 * k), 0.0, Color(1.0, 0.94, 0.78, 0.88 * fade))
				var rr: float = lerpf(46.0, 232.0, _ease_out_cubic(k))
				if rr > 2.0:
					canvas.draw_arc(Vector2(360.0, 590.0), rr, 0.0, TAU, 64, Color(1.0, 0.84, 0.58, 0.34 * (1.0 - k)), 5.0 * (1.0 - k) + 0.8, true)
				for r_i in 4:
					var ang: float = -2.25 + float(r_i) * 1.5
					var ln: float = 95.0 * _ease_out_cubic(clampf(k * 1.9, 0.0, 1.0))
					var p_a: Vector2 = Vector2(360.0, 590.0) + Vector2.from_angle(ang) * (52.0 + ln * 0.25)
					var p_b: Vector2 = Vector2(360.0, 590.0) + Vector2.from_angle(ang) * (56.0 + ln)
					canvas.draw_line(p_a, p_b, Color(1.0, 0.90, 0.68, 0.68 * (1.0 - k)), 4.0 * (1.0 - k) + 0.8, true)
	if picked:
		_paint_pick_add(canvas)
	_paint_sparks(canvas)


func _paint_pick_add(canvas: Control) -> void:
	var u: float = t - pick_t
	if u >= 0.0 and u <= 0.48:
		var k: float = clampf(u / 0.48, 0.0, 1.0)
		var rad: float = lerpf(72.0, 440.0, _ease_out_cubic(k))
		canvas.draw_arc(pick_start_center, rad, 0.0, TAU, 72, Color(1.0, 0.82, 0.50, 0.42 * (1.0 - k)), 5.0 * (1.0 - k) + 1.0, true)
	for i in 3:
		if i == pick_i:
			continue
		var card: Dictionary = cards[i]
		var away: float = signf((card["rest_center"] as Vector2).x - (cards[pick_i]["rest_center"] as Vector2).x)
		if u > 0.02 and u < PICK_BURST:
			var kc: float = clampf((u - 0.02) / (PICK_BURST - 0.02), 0.0, 1.0)
			var rad: float = float(card["crack_max_r"]) * _ease_out_cubic(kc)
			var ga: float = _smooth(clampf((u - 0.02) / 0.035, 0.0, 1.0))
			var origin: Vector2 = card["crack_origin"]
			_draw_soft(canvas, _crack_map(card, origin, u), Vector2(130.0, 130.0), 0.0, Color(1.0, 0.80, 0.45, 0.40 * ga))
			for edge in card["crack_edges"]:
				var seg: Array = _seg_in_circle(edge["a"], edge["b"], origin, rad)
				if seg.is_empty():
					continue
				var pa: Vector2 = _crack_map(card, seg[0], u)
				var pb: Vector2 = _crack_map(card, seg[1], u)
				canvas.draw_line(pa, pb, Color(1.0, 0.48, 0.12, 0.36 * ga), 6.5, true)
				canvas.draw_line(pa, pb, Color(1.0, 0.90, 0.68, 0.92 * ga), 2.4, true)
		var tau: float = u - PICK_BURST
		if tau >= -0.005 and tau < 0.26:
			var kk: float = clampf((tau + 0.005) / 0.265, 0.0, 1.0)
			var origin_g: Vector2 = _rest_map(card, card["crack_origin"])
			var f0: float = (1.0 - kk) * (1.0 - kk)
			_draw_soft(canvas, origin_g + Vector2(away * 26.0, -8.0), Vector2(270.0 * (0.7 + 0.8 * kk), 330.0 * (0.7 + 0.8 * kk)), 0.0, Color(1.0, 0.66, 0.28, 0.78 * f0))
			_draw_soft(canvas, origin_g, Vector2(176.0 * (0.6 + 0.8 * kk), 176.0 * (0.6 + 0.8 * kk)), 0.0, Color(1.0, 0.94, 0.78, 0.88 * f0))
			for ray in 4:
				var ang: float = (float(ray) - 1.5) * 0.72
				var dv := Vector2(away * cos(ang), sin(ang))
				var r0: float = 18.0 + 30.0 * kk
				var r1: float = r0 + (60.0 + 34.0 * float(ray % 2)) * _ease_out_cubic(clampf(kk * 1.8, 0.0, 1.0))
				canvas.draw_line(origin_g + dv * r0, origin_g + dv * r1, Color(1.0, 0.92, 0.72, 0.75 * (1.0 - kk)), 3.2 * (1.0 - kk) + 0.8, true)


func _paint_sparks(canvas: Control) -> void:
	for sp in sparks:
		var dt: float = t - float(sp["birth"])
		var life: float = float(sp["life"])
		if dt < 0.0 or dt >= life:
			continue
		var q: float = dt / life
		var pos: Vector2 = (sp["p0"] as Vector2) + (sp["v"] as Vector2) * dt + Vector2(0.0, 0.5 * float(sp["g"]) * dt * dt)
		var a: float = float(sp["a"]) * pow(1.0 - q, 1.3) * minf(1.0, dt * 18.0)
		var size: float = float(sp["size"]) * (1.0 - 0.35 * q)
		var col: Color = sp["color"]
		_draw_soft(canvas, pos, Vector2(size, size), 0.0, Color(col.r, col.g, col.b, a))


func _paint_top(canvas: Control) -> void:
	for d in dust:
		var dt: float = t - float(d["birth"])
		var life: float = float(d["life"])
		if dt < 0.0 or dt >= life:
			continue
		var q: float = dt / life
		var tsec: float = q * life
		var pos: Vector2 = (d["p0"] as Vector2) + (d["v"] as Vector2) * tsec + Vector2(0.0, 0.5 * float(d["g"]) * tsec * tsec)
		var size: float = lerpf(float(d["s0"]), float(d["s1"]), _ease_out_cubic(q))
		var a: float = float(d["a"]) * minf(1.0, q * 8.0) * pow(1.0 - q, 1.25)
		var col: Color = d["color"]
		_draw_soft(canvas, pos, Vector2(size * float(d["aspect"]), size), float(d["rot0"]) + float(d["spin"]) * q, Color(col.r, col.g, col.b, a))
	for c in chips:
		var dt: float = t - float(c["birth"])
		var life: float = float(c["life"])
		if dt < 0.0 or dt >= life:
			continue
		var q: float = dt / life
		var tsec: float = q * life
		var pos: Vector2 = (c["p0"] as Vector2) + (c["v"] as Vector2) * tsec + Vector2(0.0, 0.5 * float(c["g"]) * tsec * tsec)
		var rot: float = float(c["rot0"]) + float(c["spin"]) * tsec
		var a: float = 1.0
		if q > 0.62:
			a = 1.0 - (q - 0.62) / 0.38
		var pts := PackedVector2Array()
		var shape: PackedVector2Array = c["shape"]
		var sz: float = float(c["size"])
		for v in shape:
			pts.append(pos + (v * sz).rotated(rot))
		var col: Color = c["color"]
		canvas.draw_colored_polygon(pts, Color(col.r, col.g, col.b, clampf(a, 0.0, 1.0)))


# ---------------------------------------------------------------------------------------------------------------
# Math helpers
# ---------------------------------------------------------------------------------------------------------------

func _sheen_phase(t: float, start: float, dur: float, period: float) -> float:
	if t < start:
		return -1.0
	var cyc: float = fmod(t - start, period)
	if cyc >= dur:
		return -1.0
	return lerpf(-0.45, 1.45, _ease_in_out_sine(cyc / dur))


func _smooth(k: float) -> float:
	var u: float = clampf(k, 0.0, 1.0)
	return u * u * (3.0 - 2.0 * u)


func _ease_out_cubic(k: float) -> float:
	var u: float = clampf(k, 0.0, 1.0)
	var f: float = 1.0 - u
	return 1.0 - f * f * f


func _ease_in_out_cubic(k: float) -> float:
	var u: float = clampf(k, 0.0, 1.0)
	if u < 0.5:
		return 4.0 * u * u * u
	var f: float = -2.0 * u + 2.0
	return 1.0 - f * f * f / 2.0


func _ease_in_out_sine(k: float) -> float:
	var u: float = clampf(k, 0.0, 1.0)
	return 0.5 - 0.5 * cos(PI * u)


func _ease_out_back(k: float, s: float) -> float:
	var u: float = clampf(k, 0.0, 1.0)
	var f: float = u - 1.0
	return 1.0 + (s + 1.0) * f * f * f + s * f * f
