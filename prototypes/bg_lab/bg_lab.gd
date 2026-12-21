extends Control
## Background lab (prototype, 2026-12-20): swap the background art for other images and test animated
## distortions / filters (EarthBound / Mother 3 vibes) with live sliders.
##
## Run interactively:
##   Godot_v4.7.2-stable_win64.exe --path . res://prototypes/bg_lab/bg_lab.tscn
##
## Keys: H shows/hides the controls, Space pauses/resumes the animation.
## "Copiar valores" copies every current slider value to the clipboard.

const SHADER := preload("res://prototypes/bg_lab/bg_lab.gdshader")

const COL_PANEL := Color(0.07, 0.055, 0.045, 0.92)
const COL_LINE := Color("3a2d1e")
const COL_INK := Color("f0e6d2")
const COL_DIM := Color("b7a78d")
const COL_GOLD := Color("ffc24a")
const COL_HOT := Color("fff3d0")
const COL_BTN := Color("221a13")
const COL_BTN_HI := Color("2e2318")

const BACKGROUNDS := [
	{"id": "foto_1", "name": "Foto 1 — ruínas", "path": "res://prototypes/bg_lab/photos/foto_1.png"},
	{"id": "foto_2", "name": "Foto 2 — Abu Simbel", "path": "res://prototypes/bg_lab/photos/foto_2.png"},
	{"id": "foto_3", "name": "Foto 3 — palmeiras", "path": "res://prototypes/bg_lab/photos/foto_3.jpg"},
	{"id": "nilo_title", "name": "Nilo — título", "path": "res://assets/ui/nilo/bg_title.webp"},
	{"id": "nilo_journey", "name": "Nilo — jornada", "path": "res://assets/ui/nilo/bg_journey.webp"},
	{"id": "nilo_game", "name": "Nilo — partida", "path": "res://assets/ui/nilo/bg_game.webp"},
	{"id": "nilo_sky", "name": "Nilo — céu limpo", "path": "res://assets/art/maps/sky_clean.webp"},
]

## Every slider: key = shader uniform name (pan_x/pan_y are combined into the `pan` vec2).
const SLIDERS := [
	{"key": "anim_speed", "label": "Velocidade da animação (global)", "min": 0.0, "max": 3.0, "step": 0.05, "group": "Distorção animada"},
	{"key": "wave_x", "label": "Onda X (amplitude)", "min": 0.0, "max": 0.12, "step": 0.001, "group": "Distorção animada"},
	{"key": "wave_y", "label": "Onda Y (amplitude)", "min": 0.0, "max": 0.12, "step": 0.001, "group": "Distorção animada"},
	{"key": "wave_freq_x", "label": "Frequência onda X", "min": 0.2, "max": 8.0, "step": 0.1, "group": "Distorção animada"},
	{"key": "wave_freq_y", "label": "Frequência onda Y", "min": 0.2, "max": 8.0, "step": 0.1, "group": "Distorção animada"},
	{"key": "wave_speed", "label": "Velocidade da onda", "min": 0.0, "max": 4.0, "step": 0.05, "group": "Distorção animada"},
	{"key": "wave_diag", "label": "Onda orgânica (2ª harmônica)", "min": 0.0, "max": 1.0, "step": 0.01, "group": "Distorção animada"},
	{"key": "swirl", "label": "Redemoinho (força)", "min": 0.0, "max": 6.28, "step": 0.05, "group": "Distorção animada"},
	{"key": "swirl_radius", "label": "Raio do redemoinho", "min": 0.15, "max": 1.0, "step": 0.01, "group": "Distorção animada"},
	{"key": "swirl_speed", "label": "Velocidade do redemoinho", "min": 0.0, "max": 3.0, "step": 0.05, "group": "Distorção animada"},
	{"key": "ripple", "label": "Ripple (força)", "min": 0.0, "max": 0.04, "step": 0.001, "group": "Distorção animada"},
	{"key": "ripple_freq", "label": "Frequência do ripple", "min": 2.0, "max": 40.0, "step": 0.5, "group": "Distorção animada"},
	{"key": "ripple_speed", "label": "Velocidade do ripple", "min": 0.0, "max": 4.0, "step": 0.05, "group": "Distorção animada"},
	{"key": "pixel", "label": "Pixel (mosaico, px)", "min": 1.0, "max": 24.0, "step": 1.0, "group": "Distorção animada"},
	{"key": "zoom", "label": "Zoom", "min": 0.8, "max": 2.0, "step": 0.01, "group": "Distorção animada"},
	{"key": "pan_x", "label": "Pan X", "min": -0.3, "max": 0.3, "step": 0.005, "group": "Distorção animada"},
	{"key": "pan_y", "label": "Pan Y", "min": -0.3, "max": 0.3, "step": 0.005, "group": "Distorção animada"},
	{"key": "shake", "label": "Tremor (shake)", "min": 0.0, "max": 1.0, "step": 0.01, "group": "Distorção animada"},
	{"key": "saturation", "label": "Saturação", "min": 0.0, "max": 2.5, "step": 0.01, "group": "Cor e filtro"},
	{"key": "hue", "label": "Matiz (shift)", "min": 0.0, "max": 1.0, "step": 0.005, "group": "Cor e filtro"},
	{"key": "hue_cycle", "label": "Ciclo de matiz (Hz)", "min": 0.0, "max": 0.5, "step": 0.005, "group": "Cor e filtro"},
	{"key": "contrast", "label": "Contraste", "min": 0.5, "max": 2.0, "step": 0.01, "group": "Cor e filtro"},
	{"key": "brightness", "label": "Brilho", "min": -0.3, "max": 0.3, "step": 0.005, "group": "Cor e filtro"},
	{"key": "posterize", "label": "Posterizar (níveis; 0 = off)", "min": 0.0, "max": 16.0, "step": 1.0, "group": "Cor e filtro"},
	{"key": "dither", "label": "Dither (força)", "min": 0.0, "max": 1.0, "step": 0.01, "group": "Cor e filtro"},
	{"key": "dither_px", "label": "Tamanho do grão/dither", "min": 1.0, "max": 8.0, "step": 1.0, "group": "Cor e filtro"},
	{"key": "tint_strength", "label": "Duotone (força)", "min": 0.0, "max": 1.0, "step": 0.01, "group": "Cor e filtro"},
	{"key": "tint_hue", "label": "Matiz do duotone", "min": 0.0, "max": 1.0, "step": 0.005, "group": "Cor e filtro"},
	{"key": "invert", "label": "Inverter", "min": 0.0, "max": 1.0, "step": 0.01, "group": "Cor e filtro"},
	{"key": "scanlines", "label": "Scanlines", "min": 0.0, "max": 1.0, "step": 0.01, "group": "Tela / CRT"},
	{"key": "scan_density", "label": "Densidade das scanlines", "min": 60.0, "max": 500.0, "step": 5.0, "group": "Tela / CRT"},
	{"key": "scan_speed", "label": "Rolagem das scanlines", "min": -2.0, "max": 2.0, "step": 0.05, "group": "Tela / CRT"},
	{"key": "curvature", "label": "Curvatura CRT", "min": 0.0, "max": 1.0, "step": 0.01, "group": "Tela / CRT"},
	{"key": "chroma", "label": "Aberração cromática", "min": 0.0, "max": 1.0, "step": 0.01, "group": "Tela / CRT"},
	{"key": "noise", "label": "Ruído", "min": 0.0, "max": 1.0, "step": 0.01, "group": "Tela / CRT"},
	{"key": "vignette", "label": "Vinheta", "min": 0.0, "max": 1.0, "step": 0.01, "group": "Tela / CRT"},
]

const NEUTRAL := {
	"anim_speed": 1.0,
	"wave_x": 0.0, "wave_y": 0.0, "wave_freq_x": 2.0, "wave_freq_y": 2.0, "wave_speed": 1.0, "wave_diag": 0.0,
	"swirl": 0.0, "swirl_radius": 0.55, "swirl_speed": 0.0, "ripple": 0.0, "ripple_freq": 14.0, "ripple_speed": 1.0,
	"pixel": 1.0, "zoom": 1.0, "pan_x": 0.0, "pan_y": 0.0, "shake": 0.0,
	"saturation": 1.0, "hue": 0.0, "hue_cycle": 0.0, "contrast": 1.0, "brightness": 0.0, "posterize": 0.0,
	"dither": 0.0, "dither_px": 1.0, "tint_strength": 0.0, "tint_hue": 0.09, "invert": 0.0,
	"scanlines": 0.0, "scan_density": 220.0, "scan_speed": 0.0, "curvature": 0.0, "chroma": 0.0, "noise": 0.0,
	"vignette": 0.0,
}

const PRESETS := [
	{"id": "limpo", "name": "Limpo", "values": {}},
	{"id": "coffee", "name": "Coffee Break (EarthBound-like)", "values": {
		"wave_x": 0.035, "wave_y": 0.02, "wave_freq_x": 2.2, "wave_freq_y": 1.5, "wave_speed": 0.9, "wave_diag": 0.8,
		"ripple": 0.005, "ripple_freq": 9.0, "ripple_speed": 0.5, "swirl": 0.35, "swirl_radius": 0.7, "swirl_speed": 0.25,
		"zoom": 1.04, "saturation": 1.7, "hue_cycle": 0.12, "contrast": 1.1, "posterize": 8.0, "dither": 0.25,
		"dither_px": 2.0, "tint_strength": 0.45, "tint_hue": 0.08, "scanlines": 0.15, "scan_density": 180.0,
		"curvature": 0.3, "chroma": 0.35, "noise": 0.06, "vignette": 0.4}},
	{"id": "swirl", "name": "Redemoinho (EarthBound-like)", "values": {
		"swirl": 2.4, "swirl_radius": 0.62, "swirl_speed": 0.7, "wave_x": 0.02, "wave_y": 0.025, "wave_freq_x": 3.0,
		"wave_freq_y": 2.4, "wave_speed": 1.1, "wave_diag": 0.9, "ripple": 0.007, "ripple_freq": 8.0, "ripple_speed": 0.7,
		"zoom": 1.06, "saturation": 1.5, "hue_cycle": 0.09, "contrast": 1.12, "posterize": 10.0, "dither": 0.3,
		"dither_px": 2.0, "tint_strength": 0.35, "tint_hue": 0.52, "vignette": 0.42, "chroma": 0.25, "noise": 0.05}},
	{"id": "melt", "name": "Derretendo (EarthBound-like)", "values": {
		"wave_x": 0.012, "wave_y": 0.055, "wave_freq_x": 1.3, "wave_freq_y": 2.6, "wave_speed": 0.65, "wave_diag": 1.0,
		"ripple": 0.012, "ripple_freq": 6.0, "ripple_speed": 0.45, "swirl": 0.2, "swirl_speed": 0.15, "zoom": 1.07,
		"saturation": 1.35, "hue_cycle": 0.15, "contrast": 1.06, "posterize": 6.0, "dither": 0.4, "dither_px": 3.0,
		"tint_strength": 0.55, "tint_hue": 0.93, "curvature": 0.35, "scanlines": 0.12, "vignette": 0.45,
		"chroma": 0.4, "noise": 0.07}},
	{"id": "dither", "name": "Dither Pixel (Mother 3-like)", "values": {
		"pixel": 5.0, "dither": 1.0, "dither_px": 5.0, "posterize": 5.0, "tint_strength": 0.9, "tint_hue": 0.09,
		"hue_cycle": 0.035, "contrast": 1.18, "brightness": 0.02, "scanlines": 0.2, "scan_density": 240.0,
		"curvature": 0.22, "chroma": 0.15, "noise": 0.08, "vignette": 0.32, "wave_x": 0.006, "wave_freq_x": 1.6,
		"wave_speed": 0.5, "zoom": 1.03}},
	{"id": "crt", "name": "CRT (Mother 3-like)", "values": {
		"pixel": 2.0, "dither": 0.45, "dither_px": 2.0, "posterize": 12.0, "scanlines": 0.6, "scan_density": 300.0,
		"scan_speed": 0.25, "curvature": 0.6, "chroma": 0.9, "noise": 0.14, "vignette": 0.55, "contrast": 1.12,
		"saturation": 1.25, "hue_cycle": 0.02, "tint_strength": 0.25, "tint_hue": 0.35, "zoom": 1.05, "shake": 0.12,
		"wave_x": 0.004, "wave_y": 0.003, "wave_freq_x": 2.0, "wave_freq_y": 2.0, "wave_speed": 1.5}},
]

var params := {}
var time_s := 0.0
var paused := false
var current_bg := "foto_1"
var current_preset := "limpo"
var _applying := false
var _show_button_wanted := true
var _bg_cache := {}
var custom_bg := {}

var bg_rect: TextureRect
var mat: ShaderMaterial
var hud_mock: Control
var caption: Label
var ui_root: VBoxContainer
var top_panel: PanelContainer
var bottom_panel: PanelContainer
var show_btn: Button
var pause_btn: Button
var hud_btn: Button
var copy_btn: Button
var toast_lbl: Label
var bg_chips := {}
var preset_chips := {}
var custom_chip: Button
var sliders := {}
var value_lbls := {}
var file_dialog: FileDialog
var _grab_tex: ImageTexture


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	params = NEUTRAL.duplicate()
	_build_bg()
	_build_mock_hud()
	_build_ui()
	# the lab opens on an animated preset so the time-based distortion is visible at once
	set_bg("foto_2")
	apply_preset("coffee")
	set_process(true)


# =====================================================================================================
# Background + shader
# =====================================================================================================

func _build_bg() -> void:
	var back := ColorRect.new()
	back.color = Color("14100c")
	back.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(back)
	bg_rect = TextureRect.new()
	bg_rect.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg_rect.stretch_mode = TextureRect.STRETCH_SCALE
	bg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat = ShaderMaterial.new()
	mat.shader = SHADER
	bg_rect.material = mat
	add_child(bg_rect)
	bg_rect.resized.connect(_update_out_size)
	_update_out_size()


func _update_out_size() -> void:
	if mat != null and bg_rect != null:
		mat.set_shader_parameter("out_size", Vector2(maxf(bg_rect.size.x, 1.0), maxf(bg_rect.size.y, 1.0)))


func _bg_entry(id: String) -> Dictionary:
	if id == "custom" and not custom_bg.is_empty():
		return custom_bg
	for b in BACKGROUNDS:
		if b.id == id:
			return b
	return BACKGROUNDS[0]


func _bg_texture(id: String) -> Texture2D:
	if id == "custom" and not custom_bg.is_empty():
		return custom_bg.tex
	if not _bg_cache.has(id):
		var e := _bg_entry(id)
		var t: Texture2D = load(String(e.path))
		_bg_cache[id] = t
	return _bg_cache[id]


func set_bg(id: String) -> void:
	if id != "custom":
		var ok := false
		for b in BACKGROUNDS:
			if b.id == id:
				ok = true
				break
		if not ok:
			return
	elif custom_bg.is_empty():
		return
	var tex := _bg_texture(id)
	if tex == null:
		push_error("bg_lab: cannot load background " + id)
		return
	current_bg = id
	bg_rect.texture = tex
	var sz := tex.get_size()
	mat.set_shader_parameter("tex_size", sz)
	for k in bg_chips:
		(bg_chips[k] as Button).button_pressed = (String(k) == id)
	if custom_chip != null:
		custom_chip.button_pressed = (id == "custom")


# =====================================================================================================
# Parameters / presets
# =====================================================================================================

func _fmt(key: String, v: float) -> String:
	for d in SLIDERS:
		if d.key == key:
			var st: float = float(d.step)
			if st >= 1.0:
				return "%d" % int(round(v))
			if st >= 0.01:
				return "%.2f" % v
			return "%.3f" % v
	return str(v)


func _apply_params() -> void:
	if mat == null:
		return
	for d in SLIDERS:
		var k: String = d.key
		if k == "pan_x" or k == "pan_y" or k == "anim_speed":
			continue
		mat.set_shader_parameter(k, float(params.get(k, NEUTRAL[k])))
	mat.set_shader_parameter("pan", Vector2(float(params.get("pan_x", 0.0)), float(params.get("pan_y", 0.0))))


func apply_preset(id: String) -> void:
	var preset := {}
	for p in PRESETS:
		if p.id == id:
			preset = p
			break
	if preset.is_empty():
		return
	_applying = true
	current_preset = id
	var vals: Dictionary = NEUTRAL.duplicate()
	for k in preset.values:
		vals[k] = float(preset.values[k])
	for k in vals:
		params[k] = float(vals[k])
		if sliders.has(k):
			(sliders[k] as HSlider).value = float(vals[k])
			(value_lbls[k] as Label).text = _fmt(k, float(vals[k]))
	_apply_params()
	_applying = false
	for k in preset_chips:
		(preset_chips[k] as Button).button_pressed = (String(k) == id)


func _on_slider(key: String, v: float) -> void:
	params[key] = v
	if value_lbls.has(key):
		(value_lbls[key] as Label).text = _fmt(key, v)
	_apply_params()
	if key == "anim_speed":
		_update_time_label()
	if not _applying:
		current_preset = ""
		for k in preset_chips:
			(preset_chips[k] as Button).button_pressed = false


func set_slider(key: String, v: float) -> void:
	if sliders.has(key):
		(sliders[key] as HSlider).value = v   # fires value_changed -> _on_slider
	else:
		params[key] = v
		_apply_params()


func set_paused(p: bool) -> void:
	paused = p
	if pause_btn != null:
		pause_btn.button_pressed = p
		pause_btn.text = "Retomar" if p else "Pausar"
	_update_time_label()


func set_time(t: float) -> void:
	time_s = t
	if mat != null:
		mat.set_shader_parameter("t", time_s)
	_update_time_label()


func _update_time_label() -> void:
	if toast_lbl == null:
		return
	var spd := float(params.get("anim_speed", 1.0))
	toast_lbl.text = ("pausado · t = %.1f s" if paused else "animando ×%.2f · t = %.1f s") % ([time_s] if paused else [spd, time_s])


func _process(delta: float) -> void:
	if mat == null:
		return
	if not paused:
		time_s += delta * float(params.get("anim_speed", 1.0))
		mat.set_shader_parameter("t", time_s)
		_update_time_label()


func get_values_text() -> String:
	var parts := PackedStringArray()
	parts.append("bg=" + current_bg)
	parts.append("preset=" + (current_preset if current_preset != "" else "custom"))
	for d in SLIDERS:
		parts.append("%s=%s" % [d.key, _fmt(d.key, float(params.get(d.key, 0.0)))])
	return "; ".join(parts)


func _copy_values() -> void:
	DisplayServer.clipboard_set(get_values_text())
	print(get_values_text())
	if copy_btn != null:
		copy_btn.text = "Copiado!"
		get_tree().create_timer(1.2).timeout.connect(func():
			if is_instance_valid(copy_btn):
				copy_btn.text = "Copiar valores")


# =====================================================================================================
# UI
# =====================================================================================================

func _sb(bg: Color, border: Color, bw: int = 1, radius: int = 8, pad_h: int = 10, pad_v: int = 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_corner_radius_all(radius)
	s.content_margin_left = pad_h
	s.content_margin_right = pad_h
	s.content_margin_top = pad_v
	s.content_margin_bottom = pad_v
	return s


func _style_button(b: Button, toggle := false) -> void:
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_override("font", Ui.font("body"))
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_stylebox_override("normal", _sb(COL_BTN, COL_LINE, 1, 8, 8, 4))
	b.add_theme_stylebox_override("hover", _sb(COL_BTN_HI, COL_GOLD, 1, 8, 8, 4))
	b.add_theme_stylebox_override("pressed", _sb(COL_GOLD, COL_HOT, 1, 8, 8, 4))
	b.add_theme_stylebox_override("hover_pressed", _sb(COL_GOLD, COL_HOT, 1, 8, 8, 4))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	for k in ["font_color", "font_hover_color"]:
		b.add_theme_color_override(k, COL_INK)
	for k in ["font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, Color("1b130c"))
	if toggle:
		b.toggle_mode = true


func _button(text: String, cb: Callable, toggle := false) -> Button:
	var b := Button.new()
	b.text = text
	_style_button(b, toggle)
	b.pressed.connect(cb)
	return b


func _chip(text: String, group: ButtonGroup, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.button_group = group
	_style_button(b, true)
	b.pressed.connect(cb)
	return b


func _label(text: String, size: int, col: Color, kind := "body") -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", Ui.font(kind))
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _build_ui() -> void:
	ui_root = VBoxContainer.new()
	ui_root.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	ui_root.offset_left = 10
	ui_root.offset_top = 10
	ui_root.offset_right = -10
	ui_root.offset_bottom = -10
	ui_root.add_theme_constant_override("separation", 8)
	ui_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ui_root)

	# ---------------- top panel: title, art, preset ----------------
	top_panel = PanelContainer.new()
	top_panel.add_theme_stylebox_override("panel", _sb(COL_PANEL, COL_LINE, 1, 12, 12, 8))
	top_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ui_root.add_child(top_panel)
	var top_vb := VBoxContainer.new()
	top_vb.add_theme_constant_override("separation", 6)
	top_panel.add_child(top_vb)

	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 6)
	top_vb.add_child(head)
	var title := _label("LAB DE FUNDO", 25, COL_GOLD, "head")
	head.add_child(title)
	var sub := _label("arte + distorção + filtros", 14, COL_DIM)
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sub)
	pause_btn = _button("Pausar", func(): set_paused(not paused), true)
	head.add_child(pause_btn)
	hud_btn = _button("HUD", func(): set_mock_hud(not hud_mock.visible), true)
	head.add_child(hud_btn)
	head.add_child(_button("Ocultar (H)", func(): set_controls_visible(false)))

	var art_row := HBoxContainer.new()
	art_row.add_theme_constant_override("separation", 6)
	top_vb.add_child(art_row)
	var art_lbl := _label("Arte:", 16, COL_DIM)
	art_lbl.custom_minimum_size.x = 52
	art_row.add_child(art_lbl)
	var art_flow := HFlowContainer.new()
	art_flow.add_theme_constant_override("h_separation", 5)
	art_flow.add_theme_constant_override("v_separation", 5)
	art_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	art_row.add_child(art_flow)
	var bg_group := ButtonGroup.new()
	for b in BACKGROUNDS:
		var bid: String = b.id
		var chip := _chip(String(b.name), bg_group, func(): set_bg(bid))
		chip.add_theme_font_size_override("font_size", 15)
		art_flow.add_child(chip)
		bg_chips[bid] = chip
	custom_chip = _chip("Aberta: —", bg_group, func(): set_bg("custom"))
	custom_chip.add_theme_font_size_override("font_size", 15)
	custom_chip.visible = false
	art_flow.add_child(custom_chip)
	art_flow.add_child(_button("Abrir imagem…", _open_file_dialog))

	var preset_row := HBoxContainer.new()
	preset_row.add_theme_constant_override("separation", 6)
	top_vb.add_child(preset_row)
	var pre_lbl := _label("Preset:", 16, COL_DIM)
	pre_lbl.custom_minimum_size.x = 52
	preset_row.add_child(pre_lbl)
	var pre_flow := HFlowContainer.new()
	pre_flow.add_theme_constant_override("h_separation", 5)
	pre_flow.add_theme_constant_override("v_separation", 5)
	pre_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preset_row.add_child(pre_flow)
	var pre_group := ButtonGroup.new()
	for p in PRESETS:
		var pid: String = p.id
		var chip := _chip(String(p.name), pre_group, func(): apply_preset(pid))
		chip.add_theme_font_size_override("font_size", 15)
		pre_flow.add_child(chip)
		preset_chips[pid] = chip

	# ---------------- spacer: keeps the background visible in the middle ----------------
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	spacer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui_root.add_child(spacer)

	# ---------------- bottom panel: sliders ----------------
	bottom_panel = PanelContainer.new()
	bottom_panel.add_theme_stylebox_override("panel", _sb(COL_PANEL, COL_LINE, 1, 12, 12, 8))
	bottom_panel.custom_minimum_size = Vector2(0, 560)
	bottom_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ui_root.add_child(bottom_panel)
	var bot_vb := VBoxContainer.new()
	bot_vb.add_theme_constant_override("separation", 6)
	bottom_panel.add_child(bot_vb)

	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 8)
	bot_vb.add_child(bar)
	var bar_lbl := _label("Parâmetros (ao vivo)", 19, COL_GOLD, "head")
	bar_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.add_child(bar_lbl)
	toast_lbl = _label("", 15, COL_HOT)
	bar.add_child(toast_lbl)
	copy_btn = _button("Copiar valores", _copy_values)
	bar.add_child(copy_btn)
	bar.add_child(_button("Reset filtro", func(): apply_preset("limpo")))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	bot_vb.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 3)
	scroll.add_child(list)

	_grab_tex = _grabber_tex(COL_GOLD)
	var last_group := ""
	for d in SLIDERS:
		if String(d.group) != last_group:
			last_group = String(d.group)
			var gl := _label(String(d.group).to_upper(), 15, COL_GOLD, "num")
			gl.custom_minimum_size.y = 30
			gl.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			list.add_child(gl)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		list.add_child(row)
		var lab := _label(String(d.label), 16, COL_INK)
		lab.custom_minimum_size.x = 232
		row.add_child(lab)
		var sl := HSlider.new()
		sl.min_value = float(d.min)
		sl.max_value = float(d.max)
		sl.step = float(d.step)
		sl.value = float(NEUTRAL[d.key])
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.custom_minimum_size = Vector2(220, 30)
		sl.focus_mode = Control.FOCUS_NONE
		var track := StyleBoxFlat.new()
		track.bg_color = Color("2a2118")
		track.set_corner_radius_all(4)
		track.content_margin_top = 4
		track.content_margin_bottom = 4
		var fill := StyleBoxFlat.new()
		fill.bg_color = COL_GOLD
		fill.set_corner_radius_all(4)
		sl.add_theme_stylebox_override("slider", track)
		sl.add_theme_stylebox_override("grabber_area", fill)
		sl.add_theme_stylebox_override("grabber_area_highlight", fill)
		sl.add_theme_icon_override("grabber", _grab_tex)
		sl.add_theme_icon_override("grabber_highlight", _grab_tex)
		sl.add_theme_icon_override("grabber_disabled", _grab_tex)
		row.add_child(sl)
		var vl := _label(_fmt(String(d.key), float(NEUTRAL[d.key])), 17, COL_GOLD, "num")
		vl.custom_minimum_size.x = 64
		vl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		row.add_child(vl)
		var key: String = d.key
		sl.value_changed.connect(func(v: float): _on_slider(key, v))
		sliders[key] = sl
		value_lbls[key] = vl

	# ---------------- caption (probe / demo) ----------------
	caption = _label("", 28, COL_HOT, "head")
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	caption.position = Vector2(10, 24)
	caption.size = Vector2(700, 48)
	caption.add_theme_color_override("font_outline_color", Color("120d08"))
	caption.add_theme_constant_override("outline_size", 8)
	caption.visible = false
	caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(caption)
	move_child(caption, get_child_count() - 1)

	# ---------------- show controls button (when hidden) ----------------
	show_btn = _button("Mostrar controles (H)", func(): set_controls_visible(true))
	show_btn.position = Vector2(480, 10)
	show_btn.size = Vector2(230, 44)
	show_btn.visible = false
	add_child(show_btn)

	file_dialog = FileDialog.new()
	file_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	file_dialog.access = FileDialog.ACCESS_FILESYSTEM
	file_dialog.filters = PackedStringArray(["*.png, *.jpg, *.jpeg, *.webp ; Imagens"])
	file_dialog.title = "Abrir imagem de fundo"
	file_dialog.size = Vector2i(720, 800)
	file_dialog.file_selected.connect(_on_file_selected)
	add_child(file_dialog)


func _grabber_tex(col: Color) -> ImageTexture:
	var img := Image.create(24, 24, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in 24:
		for x in 24:
			var d := Vector2(x + 0.5 - 12.0, y + 0.5 - 12.0).length()
			if d <= 10.5:
				img.set_pixel(x, y, Color("2a1c10") if d > 8.0 else col)
	return ImageTexture.create_from_image(img)


func _open_file_dialog() -> void:
	file_dialog.popup_centered()


func _on_file_selected(path: String) -> void:
	var img := Image.load_from_file(path)
	if img == null:
		push_error("bg_lab: cannot read image " + path)
		return
	var tex := ImageTexture.create_from_image(img)
	custom_bg = {"id": "custom", "name": "Aberta: " + path.get_file().substr(0, 18), "tex": tex}
	custom_chip.text = custom_bg.name
	custom_chip.visible = true
	set_bg("custom")


func set_controls_visible(v: bool) -> void:
	ui_root.visible = v
	show_btn.visible = (not v) and _show_button_wanted
	_layout_caption()


## Probe/demo helper: hides the "Mostrar controles" button while the controls are hidden (clean full-screen frames).
func set_show_button(v: bool) -> void:
	_show_button_wanted = v
	if show_btn != null:
		show_btn.visible = (not ui_root.visible) and v


func _layout_caption() -> void:
	if caption == null:
		return
	if ui_root.visible:
		caption.position.y = top_panel.position.y + top_panel.size.y + 14.0
	else:
		caption.position.y = 24.0


func set_caption(text: String) -> void:
	if caption == null:
		return
	caption.text = text
	caption.visible = text != ""
	_layout_caption()


func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var k := (event as InputEventKey).keycode
		if k == KEY_H:
			set_controls_visible(not ui_root.visible)
			get_viewport().set_input_as_handled()
		elif k == KEY_SPACE:
			set_paused(not paused)
			get_viewport().set_input_as_handled()


# =====================================================================================================
# Mock HUD (context only): simple silhouettes of HUD B over the background
# =====================================================================================================

func _build_mock_hud() -> void:
	hud_mock = Control.new()
	hud_mock.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	hud_mock.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hud_mock.visible = false
	hud_mock.draw.connect(func(): _draw_mock_hud(hud_mock))
	add_child(hud_mock)


func _rbox(ci: CanvasItem, r: Rect2, col: Color, rad: int) -> void:
	var sb := StyleBoxFlat.new()
	sb.bg_color = col
	sb.set_corner_radius_all(rad)
	ci.draw_style_box(sb, r)


func _draw_mock_hud(ci: Control) -> void:
	var f := Ui.font("num")
	var fh := Ui.font("head")
	# top cards
	_rbox(ci, Rect2(14, 14, 692, 104), Color(0.07, 0.05, 0.04, 0.78), 16)
	ci.draw_circle(Vector2(70, 66), 34, Color("6ea9ad"))
	ci.draw_arc(Vector2(70, 66), 34, 0, TAU, 32, Color("e7b96e"), 4, true)
	_rbox(ci, Rect2(114, 30, 176, 72), Color(0.96, 0.89, 0.76, 0.9), 10)
	ci.draw_string(fh, Vector2(126, 62), "FASE III", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color("402433"))
	_rbox(ci, Rect2(128, 74, 148, 10), Color("e7b96e"), 5)
	_rbox(ci, Rect2(300, 26, 200, 80), Color(0.96, 0.89, 0.76, 0.9), 10)
	ci.draw_string(f, Vector2(314, 58), "PONTOS", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("8e3924"))
	ci.draw_string(f, Vector2(314, 94), "12.480", HORIZONTAL_ALIGNMENT_LEFT, -1, 34, Color("402433"))
	_rbox(ci, Rect2(510, 34, 112, 64), Color(0.96, 0.89, 0.76, 0.9), 10)
	ci.draw_string(f, Vector2(524, 62), "OURO", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color("8e3924"))
	ci.draw_string(f, Vector2(524, 90), "128", HORIZONTAL_ALIGNMENT_LEFT, -1, 26, Color("402433"))
	_rbox(ci, Rect2(632, 34, 58, 58), Color(0.9, 0.42, 0.25, 0.92), 10)
	# board frame + cells
	_rbox(ci, Rect2(118, 208, 484, 964), Color(0.05, 0.04, 0.035, 0.4), 16)
	for r in 12:
		for c in 6:
			if (r * 5 + c * 3 + (r / 2)) % 13 == 0:
				continue
			var sym := (c * 2 + r * 3 + (c * r) % 2) % 6
			var col: Color = Data.SYMBOL_COLORS[sym]
			col.a = 0.58
			_rbox(ci, Rect2(120 + c * 80 + 5, 210 + r * 80 + 5, 70, 70), col, 12)
	# left spell cards
	for i in 4:
		var y := 250.0 + i * 112.0
		_rbox(ci, Rect2(14, y, 94, 100), Color(0.07, 0.05, 0.04, 0.82), 12)
		ci.draw_circle(Vector2(61, y + 38), 22, Data.SYMBOL_COLORS[[2, 0, 1, 4][i]])
		_rbox(ci, Rect2(28, y + 72, 66, 12), Color(1.0, 0.76, 0.29, 0.9), 6)
	# right pillar
	_rbox(ci, Rect2(616, 250, 88, 420), Color(0.07, 0.05, 0.04, 0.82), 16)
	ci.draw_string(fh, Vector2(628, 470), "SUBIR", HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color("ffe7b1"))
	# caption
	ci.draw_string(fh, Vector2(14, 1200), "HUD simulado (só contexto)", HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(1, 1, 1, 0.55))


func set_mock_hud(v: bool) -> void:
	if hud_mock == null:
		return
	hud_mock.visible = v
	if hud_btn != null:
		hud_btn.button_pressed = v
	hud_mock.queue_redraw()
