extends Control
## Renders a curiosity entry from facts_data.gd in the aesthetic palette of the active transition.
## Used both inside the loading screen (links hidden, bottom dune controls active) and inside the
## "Curiosidades" history viewer on the title screen (links clickable via OS.shell_open).

signal back_pressed

var _entry: Dictionary = {}
var _tr_id := "desert"
var _viewer := false
var _bg_col := Color("f6e8c6")
var _kicker_col := Color("8f3f24")
var _ink_col := Color("33222b")
var _sub_col := Color("6d4c40")


func setup(entry: Dictionary, tr_id: String, viewer: bool = false) -> void:
	_entry = entry
	_tr_id = tr_id
	_viewer = viewer
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP if viewer else Control.MOUSE_FILTER_IGNORE
	_pick_palette(tr_id)
	_build()


func _pick_palette(tr_id: String) -> void:
	match tr_id:
		"grains":
			_bg_col = Color("1f1924")
			_kicker_col = Color("f5bf64")
			_ink_col = Color("fff0ca")
			_sub_col = Color("d9b98c")
		"marble":
			_bg_col = Color("f5ecdc")
			_kicker_col = Color("9e3422")
			_ink_col = Color("2d1a1f")
			_sub_col = Color("6b4a42")
		"suns":
			_bg_col = Color("261c2e")
			_kicker_col = Color("f3a435")
			_ink_col = Color("fff4db")
			_sub_col = Color("d9be94")
		_:
			_bg_col = Color("fee8b3")
			_kicker_col = Color("8f3f24")
			_ink_col = Color("33222b")
			_sub_col = Color("6d4c40")


func _build() -> void:
	var bg := ColorRect.new()
	bg.color = _bg_col
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	# Subtle hand-drawn frame band on top matching the transition tone
	var top_rule := ColorRect.new()
	top_rule.color = Color(_kicker_col.r, _kicker_col.g, _kicker_col.b, 0.25)
	top_rule.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top_rule.offset_top = 0.0
	top_rule.offset_bottom = 6.0
	top_rule.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(top_rule)

	var sc := ScrollContainer.new()
	sc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sc.offset_top = 86.0 if _viewer else 64.0
	sc.offset_bottom = -80.0
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(sc)

	var pad := MarginContainer.new()
	pad.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pad.add_theme_constant_override("margin_left", 44)
	pad.add_theme_constant_override("margin_right", 44)
	pad.add_theme_constant_override("margin_top", 24)
	pad.add_theme_constant_override("margin_bottom", 32)
	sc.add_child(pad)

	var vb := VBoxContainer.new()
	vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	vb.add_theme_constant_override("separation", 18)
	vb.alignment = BoxContainer.ALIGNMENT_CENTER
	pad.add_child(vb)

	var ml := Engine.get_main_loop()
	var loc_node: Node = (ml as SceneTree).root.get_node_or_null("Locale") if ml is SceneTree and (ml as SceneTree).root != null else null
	var is_pt := String(loc_node.current).begins_with("pt") if loc_node != null else true
	var photo_path := String(_entry.get("photo", ""))
	if photo_path != "" and ResourceLoader.exists(photo_path):
		var tex = load(photo_path)
		if tex is Texture2D:
			var tr := TextureRect.new()
			tr.texture = tex
			tr.expand_mode = TextureRect.EXPAND_FIT_WIDTH_PROPORTIONAL
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
			tr.custom_minimum_size = Vector2(0, 420)
			tr.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			vb.add_child(tr)

	var kind_txt := String(_entry.get("pt_kind" if is_pt else "en_kind", "")).to_upper()
	var kicker := Label.new()
	kicker.text = kind_txt
	kicker.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	kicker.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	kicker.add_theme_font_size_override("font_size", 20)
	kicker.add_theme_color_override("font_color", _kicker_col)
	vb.add_child(kicker)

	var tit := Label.new()
	tit.text = String(_entry.get("pt_title" if is_pt else "en_title", ""))
	tit.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tit.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tit.add_theme_font_size_override("font_size", 36)
	tit.add_theme_color_override("font_color", _ink_col)
	vb.add_child(tit)

	var body := Label.new()
	body.text = String(_entry.get("pt_body" if is_pt else "en_body", ""))
	body.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body.add_theme_font_size_override("font_size", 25)
	body.add_theme_color_override("font_color", _ink_col)
	vb.add_child(body)

	var credit_txt := String(_entry.get("pt_credit" if is_pt else "en_credit", ""))
	if credit_txt != "":
		var cr := Label.new()
		cr.text = credit_txt
		cr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cr.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		cr.add_theme_font_size_override("font_size", 18)
		cr.add_theme_color_override("font_color", _sub_col)
		vb.add_child(cr)

	if _viewer:
		var links: Array = _entry.get("links", [])
		if not links.is_empty():
			var sep := ColorRect.new()
			sep.color = Color(_kicker_col.r, _kicker_col.g, _kicker_col.b, 0.3)
			sep.custom_minimum_size = Vector2(0, 2)
			vb.add_child(sep)

			var lhead := Label.new()
			lhead.text = tr("CUR_SOURCES")
			lhead.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lhead.add_theme_font_size_override("font_size", 20)
			lhead.add_theme_color_override("font_color", _kicker_col)
			vb.add_child(lhead)

			var flow := HFlowContainer.new()
			flow.alignment = FlowContainer.ALIGNMENT_CENTER
			flow.add_theme_constant_override("h_separation", 12)
			flow.add_theme_constant_override("v_separation", 10)
			vb.add_child(flow)

			for lk in links:
				var url := String(lk.get("url", ""))
				if url == "":
					continue
				var lb := Button.new()
				lb.text = String(lk.get("label", url))
				lb.flat = true
				lb.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
				lb.add_theme_font_size_override("font_size", 20)
				lb.add_theme_color_override("font_color", _kicker_col)
				lb.add_theme_color_override("font_hover_color", _ink_col)
				lb.pressed.connect(func(): OS.shell_open(url))
				flow.add_child(lb)

		var back_btn := Button.new()
		back_btn.text = "← " + tr("MENU_BACK")
		back_btn.flat = true
		back_btn.position = Vector2(20.0, 20.0)
		back_btn.size = Vector2(200.0, 52.0)
		back_btn.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		back_btn.add_theme_font_size_override("font_size", 24)
		back_btn.add_theme_color_override("font_color", _kicker_col)
		back_btn.pressed.connect(func(): back_pressed.emit())
		add_child(back_btn)
