class_name LiveOverlay
extends CanvasLayer
## Vertical 720x1280 livestream overlay: discreet bot header, compact 1-6 gift legend, temporary gift banner in
## the effect colour and a text-only scribe mascot (no synthetic voice). Every Control ignores the mouse.

const LiveBotScript = preload("res://scripts/live/live_bot.gd")
const LiveGiftSimScript = preload("res://scripts/live/live_gift_sim.gd")
const LiveBossScript = preload("res://scripts/live/live_boss.gd")
const LiveDonorsScript = preload("res://scripts/live/live_donors.gd")
const BOSS_TITLE := "Fera do Nilo"
const BOSS_FILL := Color("f2b04a")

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
var _boss: LiveBossScript
var _donors: LiveDonorsScript
var _boss_panel: PanelContainer
var _boss_title: Label
var _boss_bar: ProgressBar
var _boss_value: Label
var _donors_panel: PanelContainer
var _donors_label: Label
var _boss_level := 1
var _boss_progress := 0
var _boss_target := 100
var _donors_rows: Array = []


func _init() -> void:
	layer = LAYER


func _ready() -> void:
	_build_ui()
	_build_phase3_ui()
	_ui_built = true
	update_boss(_boss_level, _boss_progress, _boss_target)
	if _donors != null:
		update_donors(_donors.top_donors(5))
	else:
		update_donors(_donors_rows)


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


func bind_phase3(p_boss: LiveBossScript, p_donors: LiveDonorsScript) -> void:
	if _boss != null and is_instance_valid(_boss) and _boss.boss_updated.is_connected(_on_boss_updated):
		_boss.boss_updated.disconnect(_on_boss_updated)
	_boss = p_boss
	_donors = p_donors
	if _boss != null:
		_boss.boss_updated.connect(_on_boss_updated)
		update_boss(_boss.boss_level, _boss.progress, _boss.target)
	if _donors != null:
		update_donors(_donors.top_donors(5))


func _on_boss_updated(level: int, progress: int, target: int) -> void:
	update_boss(level, progress, target)


func update_boss(level: int, progress: int, target: int) -> void:
	_boss_level = maxi(1, level)
	_boss_target = maxi(1, target)
	_boss_progress = clampi(progress, 0, _boss_target)
	if _boss_title == null:
		return
	_boss_title.text = "%s · Nv. %d" % [BOSS_TITLE, _boss_level]
	_boss_bar.max_value = _boss_target
	_boss_bar.value = _boss_progress
	_boss_value.text = "%d / %d" % [_boss_progress, _boss_target]


func update_donors(donors: Array) -> void:
	_donors_rows = donors.duplicate()
	if _donors_label == null:
		return
	var lines: Array[String] = []
	var count := mini(donors.size(), 5)
	for i in count:
		var item = donors[i]
		if not (item is Dictionary):
			continue
		var row: Dictionary = item
		var display := str(row.get("user", row.get("name", "?")))
		var diamonds := int(row.get("diamonds", 0))
		lines.append("%d. %s · %d" % [lines.size() + 1, display, diamonds])
	if lines.is_empty():
		_donors_label.text = "Sem doadores ainda."
	else:
		_donors_label.text = "\n".join(lines)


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
	_banner.offset_top = 220     # under the god's portrait and its sequence stamp
	_banner.offset_bottom = 290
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


func _build_phase3_ui() -> void:
	if _root == null:
		return
	_boss_panel = PanelContainer.new()
	_boss_panel.name = "BossPanel"
	_boss_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_boss_panel.offset_left = -336
	_boss_panel.offset_right = -14
	_boss_panel.offset_top = 54
	_boss_panel.offset_bottom = 108
	_boss_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_panel.add_theme_stylebox_override("panel", _phase3_style())
	_root.add_child(_boss_panel)
	var bvb := VBoxContainer.new()
	bvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bvb.add_theme_constant_override("separation", 4)
	_boss_panel.add_child(bvb)
	var top := HBoxContainer.new()
	top.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top.add_theme_constant_override("separation", 6)
	bvb.add_child(top)
	_boss_title = Label.new()
	_boss_title.name = "BossTitle"
	_boss_title.text = "%s · Nv. 1" % BOSS_TITLE
	_boss_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_boss_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_title.add_theme_font_size_override("font_size", 16)
	_boss_title.add_theme_color_override("font_color", CREAM)
	_boss_title.add_theme_color_override("font_outline_color", Color(0.06, 0.04, 0.03, 0.7))
	_boss_title.add_theme_constant_override("outline_size", 4)
	top.add_child(_boss_title)
	_boss_value = Label.new()
	_boss_value.name = "BossValue"
	_boss_value.text = "0 / 100"
	_boss_value.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_boss_value.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_boss_value.add_theme_font_size_override("font_size", 12)
	_boss_value.add_theme_color_override("font_color", Color(0.98, 0.88, 0.68, 0.92))
	top.add_child(_boss_value)
	_boss_bar = ProgressBar.new()
	_boss_bar.name = "BossBar"
	_boss_bar.min_value = 0.0
	_boss_bar.max_value = 100.0
	_boss_bar.value = 0.0
	_boss_bar.show_percentage = false
	_boss_bar.custom_minimum_size = Vector2(0, 12)
	_boss_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(0.04, 0.03, 0.025, 0.85)
	bar_bg.set_corner_radius_all(5)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = BOSS_FILL
	bar_fill.set_corner_radius_all(5)
	_boss_bar.add_theme_stylebox_override("background", bar_bg)
	_boss_bar.add_theme_stylebox_override("fill", bar_fill)
	bvb.add_child(_boss_bar)
	_donors_panel = PanelContainer.new()
	_donors_panel.name = "DonorsPanel"
	_donors_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_donors_panel.offset_left = -244
	_donors_panel.offset_right = -14
	_donors_panel.offset_top = 300
	_donors_panel.offset_bottom = 432
	_donors_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_donors_panel.add_theme_stylebox_override("panel", _phase3_style())
	_root.add_child(_donors_panel)
	var dvb := VBoxContainer.new()
	dvb.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dvb.add_theme_constant_override("separation", 2)
	_donors_panel.add_child(dvb)
	var dhead := Label.new()
	dhead.name = "DonorsHeader"
	dhead.text = "TOP DOADORES"
	dhead.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dhead.add_theme_font_size_override("font_size", 12)
	dhead.add_theme_color_override("font_color", Color("f2b04a"))
	dhead.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.02, 0.7))
	dhead.add_theme_constant_override("outline_size", 3)
	dvb.add_child(dhead)
	_donors_label = Label.new()
	_donors_label.name = "DonorsList"
	_donors_label.text = "Sem doadores ainda."
	_donors_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_donors_label.add_theme_font_size_override("font_size", 12)
	_donors_label.add_theme_color_override("font_color", CREAM)
	_donors_label.add_theme_color_override("font_outline_color", Color(0.04, 0.03, 0.02, 0.7))
	_donors_label.add_theme_constant_override("outline_size", 3)
	dvb.add_child(_donors_label)

func _phase3_style() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(0.06, 0.05, 0.04, 0.62)
	sb.border_color = Color(0.96, 0.88, 0.72, 0.22)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(8)
	sb.content_margin_left = 10
	sb.content_margin_right = 10
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb