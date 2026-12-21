class_name LiveOverlay
extends CanvasLayer
## Vertical 720x1280 livestream overlay: discreet bot header, compact 1-6 gift legend, temporary gift banner in
## the effect colour and a text-only scribe mascot (no synthetic voice). Every Control ignores the mouse.

const LiveBotScript = preload("res://scripts/live/live_bot.gd")
const LiveGiftSimScript = preload("res://scripts/live/live_gift_sim.gd")

const LAYER := 60
const BANNER_TIME := 2.4
const INK := Color("1f1410")
const CREAM := Color("f4dcc0")
const HELP_COLOR := Color("f2b04a")
const CHAOS_COLOR := Color("d96b3b")
const LEGEND := [
	{"text": "1  AJUDA · Radiante +1", "positive": true},
	{"text": "2  CAOS · Areia +1", "positive": false},
	{"text": "3  AJUDA · Explosão de Luz +1", "positive": true},
	{"text": "4  CAOS · Múmia +1", "positive": false},
	{"text": "5  AJUDA · Radiante +2", "positive": true},
	{"text": "6  CAOS · Apep +2 / Selo +1", "positive": false},
]

var _bot: LiveBotScript
var _gifts: LiveGiftSimScript
var _root: Control
var _banner: Label
var _bubble_panel: PanelContainer
var _bubble_label: Label
var _banner_left := 0.0
var _ui_built := false


func _init() -> void:
	layer = LAYER


func _ready() -> void:
	_build_ui()
	_ui_built = true


func bind(p_bot: LiveBotScript, p_gifts: LiveGiftSimScript) -> void:
	if _bot != null and is_instance_valid(_bot) and _bot.bot_action.is_connected(_on_bot_action):
		_bot.bot_action.disconnect(_on_bot_action)
	if _gifts != null and is_instance_valid(_gifts):
		if _gifts.gift_announced.is_connected(_on_gift_announced):
			_gifts.gift_announced.disconnect(_on_gift_announced)
		if _gifts.gift_applied.is_connected(_on_gift_applied):
			_gifts.gift_applied.disconnect(_on_gift_applied)
	_bot = p_bot
	_gifts = p_gifts
	if _gifts != null:
		_gifts.gift_announced.connect(_on_gift_announced)
		_gifts.gift_applied.connect(_on_gift_applied)
	if _bot != null:
		_bot.bot_action.connect(_on_bot_action)

func _process(delta: float) -> void:
	if _banner == null:
		return
	if _banner_left > 0.0:
		_banner_left = maxf(0.0, _banner_left - delta)
		var a := clampf(_banner_left / 0.35, 0.0, 1.0)
		if _banner_left > BANNER_TIME - 0.15:
			a = clampf((BANNER_TIME - _banner_left) / 0.15, 0.0, 1.0)
		_banner.modulate = Color(1.0, 1.0, 1.0, a)
	else:
		_banner.modulate = Color(1.0, 1.0, 1.0, 0.0)


func announce_gift(label: String, is_positive: bool, color: Color) -> void:
	if _banner == null:
		return
	_banner.text = label
	_banner.add_theme_color_override("font_color", color)
	_banner_left = BANNER_TIME
	var msg := ("Chegou ajuda: %s" % label) if is_positive else ("Chegou caos: %s" % label)
	_show_bubble(msg)


func on_gift_applied(label: String, applied_count: int, is_positive: bool) -> void:
	var msg := ""
	if is_positive:
		if applied_count > 0:
			msg = "%s · +%d no tabuleiro." % [label, applied_count]
		else:
			msg = "%s · sem espaço no tabuleiro." % label
	else:
		if applied_count > 0:
			msg = "Caos: %d bloco(s) em campo." % applied_count
		else:
			msg = "Teto de caos atingido! Segurei o presente."
	_show_bubble(msg)


func on_bot_action(kind: String, detail: String) -> void:
	var msg := ""
	match kind:
		"swap":
			msg = "Troca em (%s)." % detail
		"tap_seal":
			msg = "Batendo no selo (%s)." % detail
		"tap_rock":
			msg = "Rachando a rocha de Apep (%s)." % detail
		"tap_mummy":
			msg = "Tocando a múmia (%s)." % detail
		_:
			msg = "Ação: %s (%s)." % [kind, detail]
	_show_bubble(msg)


func _on_gift_announced(label: String, is_positive: bool, color: Color) -> void:
	announce_gift(label, is_positive, color)


func _on_gift_applied(label: String, applied_count: int, is_positive: bool) -> void:
	on_gift_applied(label, applied_count, is_positive)


func _on_bot_action(kind: String, detail: String) -> void:
	on_bot_action(kind, detail)


func _show_bubble(text: String) -> void:
	if _bubble_label == null:
		return
	_bubble_label.text = text

func _build_ui() -> void:
	_root = Control.new()
	_root.name = "LiveRoot"
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_root)

	var header := Label.new()
	header.name = "BotHeader"
	header.text = "BOT JOGANDO"
	header.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	header.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	header.set_anchors_preset(Control.PRESET_TOP_WIDE)
	header.offset_top = 14
	header.offset_bottom = 48
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_font_size_override("font_size", 22)
	header.add_theme_color_override("font_color", Color(1.0, 0.96, 0.88, 0.72))
	header.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.03, 0.55))
	header.add_theme_constant_override("outline_size", 5)
	_root.add_child(header)

	var legend := PanelContainer.new()
	legend.name = "GiftLegend"
	legend.set_anchors_preset(Control.PRESET_TOP_LEFT)
	legend.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var lsb := StyleBoxFlat.new()
	lsb.bg_color = Color(0.06, 0.05, 0.04, 0.62)
	lsb.border_color = Color(0.96, 0.88, 0.72, 0.22)
	lsb.set_border_width_all(1)
	lsb.set_corner_radius_all(8)
	lsb.content_margin_left = 10
	lsb.content_margin_right = 10
	lsb.content_margin_top = 8
	lsb.content_margin_bottom = 8
	legend.add_theme_stylebox_override("panel", lsb)
	_root.add_child(legend)
	legend.position = Vector2(14, 60)
	var lvb := VBoxContainer.new()
	lvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	lvb.add_theme_constant_override("separation", 2)
	legend.add_child(lvb)
	for row in LEGEND:
		var lbl := Label.new()
		lbl.text = String(row["text"])
		lbl.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lbl.add_theme_font_size_override("font_size", 14)
		var col: Color = HELP_COLOR if bool(row["positive"]) else CHAOS_COLOR
		lbl.add_theme_color_override("font_color", Color(col.r, col.g, col.b, 0.95))
		lbl.add_theme_color_override("font_outline_color", Color(0.03, 0.02, 0.02, 0.7))
		lbl.add_theme_constant_override("outline_size", 3)
		lvb.add_child(lbl)
	_banner = Label.new()
	_banner.name = "GiftBanner"
	_banner.text = ""
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_banner.offset_left = 16
	_banner.offset_right = -16
	_banner.offset_top = 190
	_banner.offset_bottom = 260
	_banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_banner.add_theme_font_size_override("font_size", 32)
	_banner.add_theme_color_override("font_color", CREAM)
	_banner.add_theme_color_override("font_outline_color", Color(0.05, 0.035, 0.03, 0.95))
	_banner.add_theme_constant_override("outline_size", 8)
	_banner.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_root.add_child(_banner)

	_bubble_panel = PanelContainer.new()
	_bubble_panel.name = "ScribeBubble"
	_bubble_panel.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	_bubble_panel.offset_left = 14
	_bubble_panel.offset_right = 332
	_bubble_panel.offset_top = -158
	_bubble_panel.offset_bottom = -14
	_bubble_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bsb := StyleBoxFlat.new()
	bsb.bg_color = Color(0.96, 0.86, 0.70, 0.92)
	bsb.border_color = Color(0.24, 0.12, 0.09, 0.85)
	bsb.set_border_width_all(2)
	bsb.set_corner_radius_all(10)
	bsb.content_margin_left = 12
	bsb.content_margin_right = 12
	bsb.content_margin_top = 8
	bsb.content_margin_bottom = 10
	_bubble_panel.add_theme_stylebox_override("panel", bsb)
	_root.add_child(_bubble_panel)
	var bvb := VBoxContainer.new()
	bvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bvb.add_theme_constant_override("separation", 4)
	_bubble_panel.add_child(bvb)
	var tag := Label.new()
	tag.text = "ESCRIBA"
	tag.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tag.add_theme_font_size_override("font_size", 12)
	tag.add_theme_color_override("font_color", Color("6b3a22"))
	bvb.add_child(tag)
	_bubble_label = Label.new()
	_bubble_label.text = "O escriba observa a partida."
	_bubble_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_bubble_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bubble_label.add_theme_font_size_override("font_size", 16)
	_bubble_label.add_theme_color_override("font_color", INK)
	_bubble_label.custom_minimum_size = Vector2(0, 58)
	bvb.add_child(_bubble_label)
