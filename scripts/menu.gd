extends Control
## Menu: escolha do deus, altar de relíquias (sorteio com moeda do jogo) e coleção.

signal play_pressed(god_id: String)

const DrawBox = preload("res://scripts/draw_box.gd")

var selected := "ra"
var coins_lbl: Label
var result_lbl: Label
var relic_txt: RichTextLabel
var spin_btn: Button
var rng := RandomNumberGenerator.new()


func _ready() -> void:
	rng.randomize()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	theme = Ui.make_theme()
	var scroll := ScrollContainer.new()
	scroll.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = SIZE_EXPAND_FILL
	for side in ["left", "right"]:
		margin.add_theme_constant_override("margin_" + side, 40)
	margin.add_theme_constant_override("margin_top", 36)
	margin.add_theme_constant_override("margin_bottom", 36)
	scroll.add_child(margin)
	var vb := VBoxContainer.new()
	vb.add_theme_constant_override("separation", 14)
	margin.add_child(vb)

	vb.add_child(Ui.label("EGISTONE", 50, Ui.GOLD))
	vb.add_child(Ui.label("protótipo", 20, Ui.CREAM.darkened(0.35)))
	coins_lbl = Ui.label("", 26)
	vb.add_child(coins_lbl)

	vb.add_child(Ui.label("Escolha seu deus", 30, Ui.GOLD))
	var group := ButtonGroup.new()
	for g in Data.GODS:
		var b := Button.new()
		b.toggle_mode = true
		b.button_group = group
		b.text = "%s - %s\nPoder: %s. %s\nPassivo: %s" % [g.name, g.title, g.power, g.power_desc, g.passive]
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.custom_minimum_size = Vector2(0, 150)
		b.add_theme_font_size_override("font_size", 22)
		var gc: Color = g.color
		b.add_theme_stylebox_override("normal", _card(Color("3a2a18"), Ui.GOLD.darkened(0.35), 3))
		b.add_theme_stylebox_override("hover", _card(Color("4a3620"), Ui.GOLD, 3))
		b.add_theme_stylebox_override("pressed", _card(gc.darkened(0.55), Ui.GOLD, 5))
		b.add_theme_stylebox_override("hover_pressed", _card(gc.darkened(0.5), Ui.GOLD.lightened(0.2), 5))
		b.button_pressed = g.id == selected
		var gid: String = g.id
		var fn := func(ci):
			ci.draw_circle(Vector2(52, 52), 50, gc.darkened(0.45))
			Art.draw_portrait(ci, Vector2(52, 52), 46, gid)
			ci.draw_arc(Vector2(52, 52), 50, 0, TAU, 48, Ui.GOLD, 3.0, true)
		var portrait = DrawBox.new(fn, Vector2(104, 104))
		portrait.position = Vector2(14, 23)
		b.add_child(portrait)
		b.pressed.connect(func(): selected = gid)
		vb.add_child(b)

	var play := Button.new()
	play.text = "JOGAR"
	play.custom_minimum_size = Vector2(0, 96)
	play.add_theme_font_size_override("font_size", 40)
	play.pressed.connect(func(): play_pressed.emit(selected))
	vb.add_child(play)

	vb.add_child(Ui.label("Altar de Thoth", 30, Ui.GOLD))
	var odds := []
	for k in Data.RARITY_WEIGHTS:
		odds.append("%s %d%%" % [Data.RARITY_NAMES[k], Data.RARITY_WEIGHTS[k]])
	vb.add_child(Ui.label("Gaste moedas do jogo para desbloquear relíquias.\nChances: %s.\nSe todas daquela raridade já forem suas, devolve %d moedas."
		% [" - ".join(odds), Data.ALTAR_REFUND], 20, Ui.CREAM.darkened(0.15)))
	spin_btn = Button.new()
	spin_btn.text = "Girar o altar (%d moedas)" % Data.ALTAR_COST
	spin_btn.custom_minimum_size = Vector2(0, 80)
	spin_btn.pressed.connect(_on_spin)
	vb.add_child(spin_btn)
	result_lbl = Ui.label("", 24, Color("ffd45a"))
	vb.add_child(result_lbl)

	relic_txt = RichTextLabel.new()
	relic_txt.bbcode_enabled = true
	relic_txt.fit_content = true
	relic_txt.scroll_active = false
	relic_txt.add_theme_font_size_override("normal_font_size", 21)
	relic_txt.add_theme_color_override("default_color", Ui.CREAM)
	vb.add_child(relic_txt)
	_refresh()


func _card(bg: Color, border: Color, bw: int) -> StyleBoxFlat:
	var sb := Ui.box(bg, border, bw, 14)
	sb.content_margin_left = 132
	return sb


func _refresh() -> void:
	coins_lbl.text = "Moedas: %d   -   Recorde: %d" % [Save.coins, Save.best]
	spin_btn.disabled = Save.coins < Data.ALTAR_COST
	var have := 0
	var lines := []
	for r in Data.RELICS:
		var rc: Color = Data.RARITY_COLORS[r.rarity]
		var rn: String = Data.RARITY_NAMES[r.rarity]
		if r.id in Save.unlocked:
			have += 1
			lines.append("[color=#%s]%s[/color] (%s): %s" % [rc.to_html(false), r.name, rn, r.desc])
		else:
			lines.append("[color=#6b5a44]??? (%s)[/color]" % rn)
	relic_txt.text = "[b]Relíquias desbloqueadas: %d/%d[/b]\n" % [have, Data.RELICS.size()] + "\n".join(lines)


func _on_spin() -> void:
	var res := Save.spin_altar(rng)
	if not res.ok:
		result_lbl.text = "Moedas insuficientes."
	elif res.repeat:
		result_lbl.text = "Saiu %s, mas você já tem todas dessa raridade. +%d moedas." % [
			Data.RARITY_NAMES[res.rarity], Data.ALTAR_REFUND]
	else:
		var r := Data.relic(res.id)
		result_lbl.text = "Nova relíquia %s: %s!" % [Data.RARITY_NAMES[r.rarity].to_lower(), r.name]
	_refresh()


func _draw() -> void:
	var w := size.x
	var h := size.y
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]),
		PackedColorArray([Color("111a2c"), Color("111a2c"), Color("3a2410"), Color("3a2410")]))
	# Pirâmides ao fundo
	var base := h - 40.0
	draw_colored_polygon(PackedVector2Array([Vector2(60, base), Vector2(260, base - 220), Vector2(460, base)]), Color(0.55, 0.4, 0.22, 0.35))
	draw_colored_polygon(PackedVector2Array([Vector2(360, base), Vector2(530, base - 170), Vector2(700, base)]), Color(0.55, 0.4, 0.22, 0.25))
	draw_rect(Rect2(0, base, w, h - base), Color(0.45, 0.32, 0.17, 0.5))
