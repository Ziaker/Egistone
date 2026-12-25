extends Window
## The debug console as a window beside the game: buttons for the common commands, a line for any other and what they answered.
## The keys work with the focus on either window.

const KEYS := {KEY_F1: "", KEY_F2: "info", KEY_F3: "grid", KEY_F5: "snap", KEY_F6: "step", KEY_F7: "rewind 5", KEY_F8: "freeze", KEY_F9: "load", KEY_F10: "", KEY_F12: "shot"}
## Tab -> rows of buttons [text, commands]. "?" in the command is the number of the box at the top of the tab.
const TABS := {
	"Ir para": [
		["Título", "go title"], ["Deuses", "go gods"], ["Evento", "go event"], ["Jornada", "go journey"], ["Duat", "go duat"], ["Conquistas", "go achievements"],
		["Altar", "go altar"], ["Ajustes", "go settings"], ["Sons", "go settings_sound"], ["Créditos", "go credits"], ["Curiosidades", "go curiosities"], [],
		["Partida Rá, fase ?", "run ra ?"], ["Partida Anúbis, fase ?", "run anubis ?"], [],
		["Rá 1", "stage ra_1"], ["Rá 2", "stage ra_2"], ["Rá 3", "stage ra_3"], ["Luta de Rá", "boss ra"], [],
		["Anúbis 1", "stage anubis_1"], ["Anúbis 2", "stage anubis_2"], ["Anúbis 3", "stage anubis_3"], ["Luta de Anúbis", "boss anubis"], ["Ventre de Apep", "stage duat_belly"], [],
		["Evento de hoje", "date now; daily"], ["Evento com boss", "daily 2026-12-26"], ["Lição", "lesson"], [],
		["Loading deserto", "loading desert"], ["Loading grãos", "loading grains"], ["Loading mármore", "loading marble"], ["Loading sóis", "loading suns"], [],
		["Perfil novo", "profile new"], ["Perfil no meio", "profile mid"], ["Tudo aberto", "profile max"], ["Cópia do meu", "profile mine"],
	],
	"Partida": [
		["Fase ?", "phase ?"], ["Quase na próxima fase", "near"], [],
		["Encher magias", "charge all"], ["Magias nível 1", "level all 1"], ["Nível 2", "level all 2"], ["Nível 3", "level all 3"], [],
		["Lançar magia 1", "cast 1"], ["Magia 2", "cast 2"], ["Magia 3", "cast 3"], ["Magia 4", "cast 4"], [],
		["Todas as relíquias", "relic all"], ["Nenhuma", "relic none"], ["Sequência ?", "seq ?"], ["Imortal", "god"], [],
		["Manhã", "hour 0"], ["Tarde", "hour 0.4"], ["Pôr do sol", "hour 0.7"], ["Noite", "hour 1"], [],
		["Escolha de magia", "open upgrade"], ["Relíquia", "open relic"], ["Relíquia maldita", "open cursed"], ["Feira", "open fair"], ["Pausa", "open pause"], ["Poderes", "open powers"], ["Ajustes da pausa", "open settings"], ["Pausa de tinta", "equip marble; open pause"], [],
		["Oferta de continuar", "open offer"], ["Fim de partida", "open over"], ["Fase vencida", "open won"], ["Fase perdida", "open lost"],
	],
	"Tabuleiro": [
		["Combinação de 3", "board match3"], ["4 em linha", "board line4"], ["5 em linha", "board line5"], ["Cadeia 2", "board chain2"], ["Cadeia 3", "board chain3"], [],
		["Todos os especiais", "board specials"], ["Vazio", "board empty"], ["Pilha de ? linhas", "height ?"], ["Quase perdendo", "height 11"], [],
		["Jogar uma", "match"], ["Subir já", "rise now"], ["Subida parada", "rise off"], ["Subida normal", "rise on"], ["Escrever o tabuleiro", "dump"], [],
		["Rocha", "wave apep"], ["Múmia", "wave mummy"], ["Areia", "wave sand"], ["Selo", "wave seal"], ["Tinta", "wave ink"], ["Metal", "wave metal"], ["Camaleão", "wave chameleon"], [],
		["Carta rocha", "card apep"], ["Carta múmia", "card mummy"], ["Carta areia", "card sand"], ["Carta selo", "card seal"], ["Carta tinta", "card ink"], ["Carta metal", "card metal"], ["Carta camaleão", "card chameleon"], [],
		["Sem ondas", "waves off"], ["Com ondas", "waves on"],
	],
	"Tempo e estado": [
		["x0.25", "speed 0.25"], ["x1", "speed 1"], ["x2", "speed 2"], ["x4", "speed 4"], ["x8", "speed 8"], [],
		["Congelar (F8)", "freeze"], ["Um quadro (F6)", "step"], ["Avançar ? s", "ff ?"], [],
		["Guardar (F5)", "snap"], ["Voltar ao guardado (F9)", "load"], ["Voltar 5 s (F7)", "rewind 5"], ["Voltar 15 s", "rewind 15"], [],
		["Português", "lang pt"], ["Inglês", "lang en"], ["Texto normal", "text 0"], ["Texto médio", "text 1"], ["Texto grande", "text 2"], [],
		["Movimento reduzido", "set opt.reduce_motion on"], ["Movimento normal", "set opt.reduce_motion off"],
		["Gráfico baixo", "set opt.gfx_quality low"], ["Médio", "set opt.gfx_quality medium"], ["Alto", "set opt.gfx_quality high"],
	],
	"Vigias": [
		["Números (F2)", "info"], ["Casas (F3)", "grid"], ["Foto (F12)", "shot"], ["Resumo", "state"], [],
		["Problemas vistos", "problems"], ["Textos fora do lugar", "audit"], ["Tempo dos quadros, ? s", "perf ?"], [],
		["Anotar sons", "sounds on"], ["Ver sons", "sounds list"], [],
		["Jogar sozinho", "bot"], ["Toques ao acaso ? s", "monkey ?"], ["Partidas ao acaso ? s", "fuzz ?"], [],
		["Shader e texto ao vivo", "hot on"], ["Ler de novo", "reload"], ["Todos os comandos", "help"],
	],
}

var kit
var line: LineEdit
var log_box: RichTextLabel
var past: Array = []
var _at := 0


func setup(p_kit) -> void:
	kit = p_kit
	title = "Egistone - debug"
	var root := get_tree().root
	root.gui_embed_subwindows = false
	size = Vector2i(620, maxi(root.size.y, 760))
	close_requested.connect(hide)
	window_input.connect(_on_key)
	root.window_input.connect(_on_key)
	theme = Theme.new()
	theme.default_font_size = 14
	for look in [["normal", "333a46"], ["hover", "465064"], ["pressed", "c8642c"]]:
		var box := StyleBoxFlat.new()
		box.bg_color = Color(look[1])
		box.set_corner_radius_all(4)
		box.content_margin_left = 9
		box.content_margin_right = 9
		box.content_margin_top = 4
		box.content_margin_bottom = 4
		theme.set_stylebox(look[0], "Button", box)
	var bg := ColorRect.new()
	bg.color = Color("1d2026")
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var col := VBoxContainer.new()
	col.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE, 8)
	add_child(col)
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.size_flags_stretch_ratio = 1.1
	col.add_child(tabs)
	for t in TABS:
		tabs.add_child(_tab(t, TABS[t]))
	line = LineEdit.new()
	line.placeholder_text = "comando (help mostra todos; ; separa vários)"
	line.keep_editing_on_text_submit = true
	line.text_submitted.connect(func(s: String) -> void:
		line.clear()
		past.append(s)
		_at = past.size()
		order(s))
	line.gui_input.connect(_on_line_key)
	col.add_child(line)
	log_box = RichTextLabel.new()
	log_box.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.scroll_following = true
	log_box.selection_enabled = true
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Courier New", "monospace"])
	log_box.add_theme_font_override("normal_font", mono)
	log_box.add_theme_font_size_override("normal_font_size", 13)
	col.add_child(log_box)
	log_line("F1 esconde este painel. F10 alterna x1 e x4.")
	position = root.position + Vector2i(root.size.x + 12, 0)
	show()


func _tab(name_: String, items: Array) -> Control:
	var scroll := ScrollContainer.new()
	scroll.name = name_
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var rows := VBoxContainer.new()
	rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	rows.add_theme_constant_override("separation", 12)
	scroll.add_child(rows)
	var num: SpinBox = null
	if items.any(func(i): return not i.is_empty() and "?" in i[1]):
		var top := HBoxContainer.new()
		var lbl := Label.new()
		lbl.text = "? ="
		top.add_child(lbl)
		num = SpinBox.new()
		num.min_value = 1
		num.max_value = 999
		num.value = 10 if name_ != "Tabuleiro" else 8
		top.add_child(num)
		rows.add_child(top)
	var row := _row(rows)
	for i in items:
		if i.is_empty():
			row = _row(rows)
			continue
		var b := Button.new()
		b.text = i[0]
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = i[1]
		b.pressed.connect(func() -> void: order(i[1].replace("?", str(int(num.value))) if num != null else i[1]))
		row.add_child(b)
	return scroll


func _row(parent: Control) -> Control:
	var r := HFlowContainer.new()
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	parent.add_child(r)
	return r


func order(cmd: String) -> void:
	if kit.busy and cmd not in ["freeze", "speed 1"]:
		log_line("ainda rodando: " + kit.last)
		return
	var said: String = await kit.run(cmd)
	log_line(said if said != "" else cmd)


func log_line(text: String) -> void:
	if log_box != null:
		log_box.add_text(text + "\n")


func _on_key(ev: InputEvent) -> void:
	if not ev is InputEventKey or not ev.pressed or ev.echo or not KEYS.has(ev.keycode):
		return
	match ev.keycode:
		KEY_F1:
			visible = not visible
		KEY_F10:
			order("speed 1" if kit.speed > 1.0 else "speed 4")
		_:
			order(KEYS[ev.keycode])


func _on_line_key(ev: InputEvent) -> void:
	if not ev is InputEventKey or not ev.pressed or past.is_empty() or ev.keycode not in [KEY_UP, KEY_DOWN]:
		return
	_at = clampi(_at + (-1 if ev.keycode == KEY_UP else 1), 0, past.size() - 1)
	line.text = past[_at]
	line.caret_column = line.text.length()
	line.accept_event()
