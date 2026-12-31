extends Control
## Who enters the Duat (GDD §8.3): the gate at night, its two leaves are the paintings of Ra and Anubis facing each other.
## One tap lights a leaf and leaves the other in the shade; the ribbon below confirms, the gate opens and the stage begins.
## The choice is only for this stage: the god selected for Endless does not change.
## Art: tools/art/duat_gate_blender.py + duat_gate_paint.py; the paintings are the title's own files, untouched.

signal chosen(god: String)        # a leaf was lit (the menu plays that god's theme)
signal entered(god: String)       # confirmed: the gate is open
signal closed

const LEAF_SHADER := preload("res://scripts/fx/duat_leaf.gdshader")
const MOUTH_SHADER := preload("res://scripts/fx/duat_mouth.gdshader")
const DrawBox = preload("res://scripts/draw_box.gd")
const SoundMix = preload("res://scripts/sound_mix.gd")
const DIR := "duat/"
const W := 720.0
const GODS := ["ra", "anubis"]    # left leaf, right leaf
## Each painting in its leaf: where the crop is anchored, the highest row it may show (`sky`: above it the paper is
## bare) and the light the god carries (px of the painting).
const ART := {
	"ra": {"cx": 446.0, "w": 636.0, "top": 236.0, "sky": 0.0, "flip": false, "lamp": Vector3(467, 357, 210), "lamp_col": Color(1.0, 0.45, 0.16)},
	"anubis": {"cx": 570.0, "w": 800.0, "top": 335.0, "sky": 270.0, "flip": true, "lamp": Vector3(362, 1390, 210), "lamp_col": Color(0.42, 0.55, 1.0)},
}
const RIBBON := {"ra": "carnelian", "anubis": "sand"}
const RIBBON_DYE := {"anubis": Color("6b54b4")}   # no violet ribbon in the kit: the paper one takes his accent
const LINTEL := 174.0             # height of the lintel in frame.webp
const JAMB := 50.0                # width of each jamb
const LIGHT_TIME := 0.28
const OPEN_TIME := 0.85

var god := ""                     # "" until the player picks one
var leaving := false
var _h := 1280.0
var _top := 0.0
var _bottom := 0.0
var _hold := ""                   # leaf under the finger
var _leaf := {}                   # god -> ColorRect
var _glow := {}                   # god -> light on the stairs
var _side := {}                   # god -> texts and emblems of that half
var _lit := {"ra": 0.5, "anubis": 0.5}
var _mouth: ShaderMaterial
var _line: Label
var _go: Button
var _tw: Tween
var _cards := {}                  # card pictures: a drawn texture nobody holds is freed and shows as a white square


## `h` = usable height, `safe_top` / `safe_bottom` = cutout and gesture bar around it (the scene still covers them).
func setup(h: float, safe_top := 0.0, safe_bottom := 0.0) -> Control:
	_h = h
	_top = safe_top
	_bottom = safe_bottom
	return self


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var extra := _h - 1280.0
	var gate_y := 122.0 + extra * 0.10
	var leaf_y := gate_y + LINTEL
	var leaf_h := 604.0 + extra * 0.56
	var foot := leaf_y + leaf_h               # the threshold: the stairs begin here
	_scenery(gate_y, leaf_y, leaf_h)
	for i in 2:
		_build_leaf(GODS[i], i, leaf_y, leaf_h)
	var frame := _picture("frame.webp", Rect2(0, gate_y, W, foot - gate_y + 4.0))
	frame.texture = _slice("frame.webp", (foot - gate_y + 4.0) * 1.5)
	_stairs(foot)
	_header()
	var gap := extra * 0.34
	for i in 2:
		_build_side(GODS[i], i, foot + 12.0 + gap * 0.25)
		_build_half(GODS[i], i, leaf_y, leaf_h + 184.0)
	_line = _text("", 23, "body", Nilo.CREAM, Rect2(24, foot + 190.0 + gap * 0.50, W - 48, 34))
	_go = Nilo.ribbon(tr("DUAT_PICK"), "granite", Vector2(483, 87), 40)
	_go.name = "Enter"
	_go.position = Vector2((W - 483.0) * 0.5, foot + 238.0 + gap * 0.75)
	_go.pressed.connect(enter)
	add_child(_go)
	_apply(false)


## Only the two gods of the gate may enter; one still locked cannot.
func can_enter(g: String) -> bool:
	return g in GODS and g in Data.ACTIVE_GOD_IDS and Save.is_god_unlocked(g)


func choose(g: String) -> void:
	if leaving or not can_enter(g):
		return
	var again := g == god
	god = g
	_hold = ""
	_apply(true)
	if not again:
		chosen.emit(g)


func enter() -> void:
	if leaving or god == "":
		return
	leaving = true
	if Settings.reduce_motion():
		entered.emit(god)
		return
	_sfx("anubis_duat_cast", 0.8, -3.0)
	Settings.haptic(40, 0.6)
	var tw := create_tween()
	tw.tween_method(_open, 0.0, 1.0, OPEN_TIME).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	tw.tween_callback(func(): entered.emit(god))


# ---------------- build ----------------

func _picture(file: String, r: Rect2) -> TextureRect:
	var t := TextureRect.new()
	t.texture = Nilo.tex(DIR + file)
	t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	t.stretch_mode = TextureRect.STRETCH_SCALE
	t.position = r.position
	t.size = r.size
	t.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(t)
	return t


## The top `rows` px of a picture that is taller than the screen needs.
func _slice(file: String, rows: float) -> AtlasTexture:
	var a := AtlasTexture.new()
	a.atlas = Nilo.tex(DIR + file)
	a.region = Rect2(0, 0, a.atlas.get_width(), minf(rows, a.atlas.get_height()))
	return a


func _text(text: String, px: int, kind: String, color: Color, r: Rect2, parent: Control = self) -> Label:
	var l := StoneUi.engraved(text, px, kind, true)
	if kind == "head":                               # already large: the text size of the settings is for the small lines
		l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color("0b0a1cd9"))
	l.position = r.position
	l.size = r.size
	StoneUi.fit(l, r.size.x)
	parent.add_child(l)
	return l


func _fade(colors: PackedColorArray, stops: PackedFloat32Array) -> GradientTexture2D:
	var gt := GradientTexture2D.new()
	var gr := Gradient.new()
	gr.colors = colors
	gr.offsets = stops
	gt.gradient = gr
	return gt


func _scenery(gate_y: float, leaf_y: float, leaf_h: float) -> void:
	var sky := _picture("sky.webp", Rect2(0, -_top, W, gate_y + _top + 20.0))
	sky.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	var m := ColorRect.new()
	m.position = Vector2(JAMB - 4.0, leaf_y - 8.0)
	m.size = Vector2(W - JAMB * 2.0 + 8.0, leaf_h + 10.0)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_mouth = ShaderMaterial.new()
	_mouth.shader = MOUTH_SHADER
	_mouth.set_shader_parameter("noise_tex", Nilo.tex("alive/noise.png"))
	_mouth.set_shader_parameter("size", m.size)
	_mouth.set_shader_parameter("speed", 0.25 if Settings.reduce_motion() else 1.0)
	m.material = _mouth
	add_child(m)


func _build_leaf(g: String, i: int, y: float, h: float) -> void:
	var a: Dictionary = ART[g]
	var tex := Nilo.title_bg(g)
	var ts := tex.get_size()
	var w := (W - JAMB * 2.0) * 0.5 - 1.5            # a thread of light between the leaves
	var rw := float(a.w)
	var rh := rw * h / w
	var most := ts.y - float(a.sky)
	if rh > most:                                    # a very tall leaf comes closer instead of showing bare paper
		rh = most
		rw = rh * w / h
	var base := float(a.w) * 604.0 / w               # what the crop covers on a 16:9 screen
	var ry := clampf(float(a.top) - (rh - base) * 0.6, float(a.sky), ts.y - rh)
	var rx := clampf(float(a.cx) - rw * 0.5, 0.0, ts.x - rw)
	var r := ColorRect.new()
	r.position = Vector2(JAMB if i == 0 else W - JAMB - w, y)
	r.size = Vector2(w, h)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lamp: Vector3 = a.lamp
	var mat := ShaderMaterial.new()
	mat.shader = LEAF_SHADER
	mat.set_shader_parameter("art", tex)
	mat.set_shader_parameter("region", Vector4(rx / ts.x, ry / ts.y, rw / ts.x, rh / ts.y))
	mat.set_shader_parameter("size", r.size)
	mat.set_shader_parameter("flip", a.flip)
	mat.set_shader_parameter("right", i == 1)
	mat.set_shader_parameter("accent", Data.god(g).accent)
	mat.set_shader_parameter("lamp", Vector3(lamp.x / ts.x, lamp.y / ts.y, lamp.z / ts.x))
	mat.set_shader_parameter("aspect", ts.y / ts.x)
	mat.set_shader_parameter("lamp_col", a.lamp_col)
	mat.set_shader_parameter("breath", 0.0 if Settings.reduce_motion() else 1.0)
	mat.set_shader_parameter("locked", 0.0 if can_enter(g) else 1.0)
	r.material = mat
	add_child(r)
	_leaf[g] = r


## The whole half answers to the finger: the painting, the name and the emblems.
func _build_half(g: String, i: int, y: float, h: float) -> void:
	var b := Button.new()
	b.name = "Half_" + g
	b.flat = true
	for st in ["normal", "hover", "pressed", "hover_pressed", "focus", "disabled"]:
		b.add_theme_stylebox_override(st, StyleBoxEmpty.new())
	b.position = Vector2(W * 0.5 * i, y)
	b.size = Vector2(W * 0.5, h)
	b.disabled = not can_enter(g)
	b.button_down.connect(func():
		_hold = g
		_apply(true))
	b.button_up.connect(func():
		_hold = ""
		_apply(true))
	b.pressed.connect(func():
		Settings.haptic(12, 0.3)
		choose(g))
	add_child(b)


func _stairs(foot: float) -> void:
	var h := _h + _bottom - foot
	var t := _picture("steps.webp", Rect2(0, foot, W, h))
	t.texture = _slice("steps.webp", h * 1.5)
	for i in 2:
		# the light of the lit leaf falls on its side of the stairs
		var g: String = GODS[i]
		var col: Color = ART[g].lamp_col
		var l := TextureRect.new()
		var gt := _fade(PackedColorArray([Color(col, 0.55), Color(col, 0.16), Color(col, 0.0)]), PackedFloat32Array([0.0, 0.45, 1.0]))
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.0)
		gt.fill_to = Vector2(1.0, 0.0)
		l.texture = gt
		l.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		l.position = Vector2(W * 0.25 - 300.0 + W * 0.5 * i, foot)
		l.size = Vector2(600, 330)
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		l.material = add
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		l.modulate.a = 0.0
		add_child(l)
		_glow[g] = l
	var dark := TextureRect.new()
	var g2 := _fade(PackedColorArray([Color("0b0a1c00"), Color("0b0a1c96"), Color("0b0a1cd0")]), PackedFloat32Array([0.0, 0.16, 1.0]))
	g2.fill_to = Vector2(0, 1)
	dark.texture = g2
	dark.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	dark.position = Vector2(0, foot)
	dark.size = Vector2(W, h)
	dark.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dark)


func _header() -> void:
	var back := Nilo.round_button("prev", 72)
	back.name = "Back"
	back.position = Vector2(30, 24)
	back.pressed.connect(func():
		if not leaving:
			closed.emit())
	add_child(back)
	_text(tr("DUAT_ASK"), 46, "head", Nilo.CREAM, Rect2(116, 14, 488, 56))
	_text(Journey.goal_text(Journey.region_stages("duat")[0]), 23, "body", Nilo.HUD_LABEL, Rect2(116, 74, 488, 34))


func _build_side(g: String, i: int, y: float) -> void:
	var box := Control.new()
	box.position = Vector2(W * 0.5 * i, y)
	box.size = Vector2(W * 0.5, 170)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	_side[g] = box
	var who := _text(Data.god_name(g), 46, "head", Nilo.CREAM, Rect2(14, 0, W * 0.5 - 28, 54), box)
	if not can_enter(g):
		who.modulate = Color(0.62, 0.62, 0.78)
		var why := _text("", 21, "body", Nilo.HUD_LABEL, Rect2(26, 58, W * 0.5 - 52, 106), box)
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		why.text = tr("GODS_LOCKED") % [Data.god_name(g), StoneUi.group(int(Data.GOD_PRICE.get(g, 0)))]
		var f: Font = why.get_theme_font("font")
		var px := why.get_theme_font_size("font_size")
		while px > 16 and f.get_multiline_string_size(why.text, HORIZONTAL_ALIGNMENT_CENTER, why.size.x, px).y > why.size.y:
			px -= 1
		why.add_theme_font_size_override("font_size", px)
		return
	_text(Data.god_title(g), 23, "body", Data.god(g).accent.lerp(Color.WHITE, 0.45), Rect2(14, 58, W * 0.5 - 28, 30), box)
	var emblems := _emblems(g)
	for k in emblems.size():
		var d := DrawBox.new(_draw_card.bind(emblems[k], k), Vector2(68, 68))
		d.position = Vector2(W * 0.25 - (emblems.size() * 76.0 - 8.0) * 0.5 + k * 76.0, 94)
		box.add_child(d)


## The spell emblems are the ones of the run (scripts/game_3d.gd): the player finds them again on the left pillar.
func _emblems(g: String) -> Array:
	var run = load("res://scripts/game_3d.gd").new(g)
	var out := []
	for sp in Data.spell_list(g):
		var sym := int(sp.symbol)
		out.append({"glyph": run._hudb_glyph(int(run.SPELL_GLYPH_IDS.get(String(sp.id), sym))), "color": run._sym_color(sym), "sym": sym})
	run.free()
	return out


func _card(part: String, k: int) -> Texture2D:
	var id := "card_%s_%d" % [part, k]
	if not _cards.has(id):
		_cards[id] = load("res://assets/ui/hud_b/%s.png" % id)
	return _cards[id]


func _draw_card(ci: Control, e: Dictionary, k: int) -> void:
	var s := ci.size.x
	var full := s * 240.0 / 176.0                    # the baked card has a 16 px margin around it (HUD B)
	var dst := Rect2(Vector2(s, s) * 0.5 - Vector2(full, full) * 0.5, Vector2(full, full))
	ci.draw_texture_rect(_card("shadow", k), Rect2(dst.position + Vector2(2, 3), dst.size), false)
	ci.draw_texture_rect(_card("paper", k), dst, false, e.color)
	ci.draw_texture_rect(_card("hatch", k), dst, false, Color(1, 1, 1, 0.4))
	var g: Dictionary = e.glyph
	if g.is_empty():                                 # the lotus is drawn whole, not in strokes
		Ui.draw_symbol(ci, Vector2(s, s) * 0.5, e.sym, s * 0.19, Color("fbe9d2"), Color("3a1c18"))
		return
	var box := Rect2(g.strokes[0][0], Vector2.ZERO)
	for st in g.strokes:
		for p in st:
			box = box.expand(p)
	var z := s * 0.64 / 40.0
	for ink in [[Vector2(1.5, 1.5), Color("3a1c18")], [Vector2.ZERO, Color("fbe9d2")]]:
		var at: Vector2 = Vector2(s, s) * 0.5 + ink[0] - box.get_center() * z
		for st in g.strokes:
			var pts := PackedVector2Array()
			for p in st:
				pts.append(at + p * z)
			ci.draw_polyline(pts, ink[1], 2.6 * z, true)
		for d in g.dots:
			ci.draw_circle(at + Vector2(d.x, d.y) * z, d.z * z, ink[1], true, -1.0, true)


# ---------------- light ----------------

func _want(g: String) -> float:
	if not can_enter(g):
		return 0.0
	var who := _hold if _hold != "" else god
	if who == "":
		return 0.5
	return 1.0 if who == g else 0.0


func _apply(animate: bool) -> void:
	_line.text = tr("DUAT_HINT")
	if god != "":
		_line.text = " · ".join(Data.spell_list(god).map(func(sp): return tr(String(sp.name_key))))
	_line.add_theme_font_size_override("font_size", Ui.fs(23))
	StoneUi.fit(_line, W - 48)
	_restyle_ribbon()
	if _tw != null:
		_tw.kill()
	var from := _lit.duplicate()
	var to := {"ra": _want("ra"), "anubis": _want("anubis")}
	if not animate or Settings.reduce_motion():
		_light(1.0, from, to)
		return
	_tw = create_tween()
	_tw.tween_method(_light.bind(from, to), 0.0, 1.0, LIGHT_TIME).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


func _light(t: float, from: Dictionary, to: Dictionary) -> void:
	for g in GODS:
		var v := lerpf(from[g], to[g], t)
		_lit[g] = v
		(_leaf[g].material as ShaderMaterial).set_shader_parameter("lit", v)
		(_glow[g] as CanvasItem).modulate.a = maxf(0.0, v * 2.0 - 1.0)
		if can_enter(g):                             # what frees a locked god stays readable
			(_side[g] as CanvasItem).modulate = Color(0.62, 0.62, 0.78).lerp(Color.WHITE, clampf(v * 1.6, 0.0, 1.0))


func _open(t: float) -> void:
	for g in GODS:
		(_leaf[g].material as ShaderMaterial).set_shader_parameter("open", t)
	_mouth.set_shader_parameter("power", 0.5 + 0.5 * t)


func _restyle_ribbon() -> void:
	var kind: String = RIBBON.get(god, "sand")
	var normal := StoneUi.style(kind)
	var pressed := StoneUi.style_pressed(kind)
	if RIBBON_DYE.has(god):
		normal = normal.duplicate()
		normal.modulate_color = RIBBON_DYE[god]
		pressed.modulate_color = RIBBON_DYE[god]
	for st in ["normal", "hover", "disabled"]:
		_go.add_theme_stylebox_override(st, normal)
	for st in ["pressed", "hover_pressed"]:
		_go.add_theme_stylebox_override(st, pressed)
	var fc := Nilo.CREAM if god != "" else StoneUi.ink_for(kind)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		_go.add_theme_color_override(k, fc)
	_go.add_theme_color_override("font_disabled_color", Color(fc, 0.85))
	_go.text = tr("DUAT_ENTER") % Data.god_name(god) if god != "" else tr("DUAT_PICK")
	_go.disabled = god == ""
	_go.modulate = Color.WHITE if god != "" else Color(0.72, 0.68, 0.78)


func _sfx(file: String, pitch: float, db: float) -> void:
	var p := AudioStreamPlayer.new()
	p.stream = load("res://assets/audio/duat/%s.wav" % file)
	p.bus = "SFX" if AudioServer.get_bus_index("SFX") >= 0 else "Master"
	p.pitch_scale = pitch
	p.volume_db = db + SoundMix.db(SoundMix.sfx_channel(file))
	add_child(p)
	p.play()
