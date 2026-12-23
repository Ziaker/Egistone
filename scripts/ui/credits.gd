extends RefCounted
## Credits & licenses (GDD §10): what each source asks for (docs/audio-credits.md, docs/art-references.md), in order: the voices
## of the gods, the sounds of the opening, the photographs, the monuments, the fonts, the engine. Every license can be read in the
## game, offline: the OFL text shipped beside each font and the texts Godot carries for itself and its components.
## The menu opens it as "credits" and each license as "license:<id>".

const FactsData = preload("res://scripts/transitions/facts_data.gd")

const CC_BY := "https://creativecommons.org/licenses/by/4.0/"
const KOGL := "https://www.kogl.or.kr/info/licenseType1.do"
const COMMONS := "https://commons.wikimedia.org/wiki/File:"
const PREFIX := "license:"
const LOAD_MS := 5      # of each frame, while a long license is still coming in

const VOICES := [
	{"name": "CREDITS_FALCON", "by": "CREDITS_FALCON_BY", "terms": "CREDITS_KOGL", "url": COMMONS + "%EB%A7%A4(Falco_peregrinus_Tunstall).ogg", "license": KOGL},
	{"name": "CREDITS_WOLF", "by": "CREDITS_WOLF_BY", "terms": "CREDITS_CCBY", "url": COMMONS + "11wolf.wav", "license": CC_BY},
]
const TITLE_SOUNDS := [
	{"name": "CREDITS_LAPWING", "by": "CREDITS_LAPWING_BY", "terms": "CREDITS_CCBY",
		"url": COMMONS + "Spur-winged_Lapwing_(Vanellus_spinosus)_(022A-WA03044X0007-0011M0).ogg", "license": CC_BY},
	{"name": "CREDITS_EGRET", "by": "CREDITS_EGRET_BY", "terms": "CREDITS_CCBY", "url": COMMONS + "Great_Egret_(Ardea_alba_alba)_call.ogg", "license": CC_BY},
]
## Every font in the game, drawn in its own letters, with the license file that ships beside it.
const FONT_LICENSES := [
	{"id": "cormorant", "name": "Cormorant Garamond", "font": "res://assets/fonts/nilo/CormorantGaramond_700Bold.ttf", "file": "res://assets/fonts/nilo/CormorantGaramond_700Bold-OFL.txt"},
	{"id": "barlow", "name": "Barlow Condensed", "font": "res://assets/fonts/nilo/BarlowCondensed_700Bold.ttf", "file": "res://assets/fonts/nilo/BarlowCondensed_700Bold-OFL.txt"},
	{"id": "lato", "name": "Lato", "font": "res://assets/fonts/nilo/Lato_700Bold.ttf", "file": "res://assets/fonts/nilo/Lato_700Bold-OFL.txt"},
	{"id": "italiana", "name": "Italiana", "font": "res://assets/fonts/Italiana-Regular.ttf", "file": "res://assets/fonts/Italiana-OFL.txt"},
	{"id": "youngserif", "name": "Young Serif", "font": "res://assets/fonts/YoungSerif-Regular.ttf", "file": "res://assets/fonts/YoungSerif-OFL.txt"},
	{"id": "jura", "name": "Jura", "font": "res://assets/fonts/Jura-Medium.ttf", "file": "res://assets/fonts/Jura-OFL.txt"},
	{"id": "bigshoulders", "name": "Big Shoulders", "font": "res://assets/fonts/BigShoulders-Bold.ttf", "file": "res://assets/fonts/BigShoulders-OFL.txt"},
]


## Fills the page. `open` receives the screen name of a license.
static func fill(vb: VBoxContainer, open: Callable) -> void:
	vb.add_theme_constant_override("separation", 22)
	vb.add_child(_text(vb.tr("CREDITS_GAME"), 30, "head"))
	_heading(vb, "CREDITS_H_VOICES")
	for e in VOICES:
		_work(vb, e)
	_heading(vb, "CREDITS_H_TITLE")
	for e in TITLE_SOUNDS:
		_work(vb, e)
	vb.add_child(_text(vb.tr("CREDITS_OTHER_SOUNDS"), 30, "head"))
	vb.add_child(_text(vb.tr("CREDITS_SOUNDS"), 23))
	_heading(vb, "CREDITS_H_PHOTOS")
	vb.add_child(_text(vb.tr("CREDITS_PHOTOS"), 23))
	for line in photo_lines(TranslationServer.get_locale().begins_with("pt")):
		vb.add_child(_text(line, 21))
	_heading(vb, "CREDITS_H_ART")
	vb.add_child(_text(vb.tr("CREDITS_MUSEUMS"), 23))
	_heading(vb, "CREDITS_H_FONTS")
	vb.add_child(_text(vb.tr("CREDITS_FONTS"), 23))
	for f in FONT_LICENSES:
		_font_row(vb, f, open)
	_heading(vb, "CREDITS_H_ENGINE")
	vb.add_child(_text(vb.tr("CREDITS_ENGINE"), 23))
	_buttons(vb, [["CREDITS_GODOT_LICENSE", func(): open.call(PREFIX + "godot")], ["CREDITS_GODOT_PARTS", func(): open.call(PREFIX + "godot_parts")]])
	vb.add_child(_text(vb.tr("CREDITS_SKILLS"), 23))
	_foot(vb)


## One license, paragraph by paragraph (its hard line breaks would leave ragged lines on a phone). The components of Godot are 84,000
## letters: what does not fit on the first page comes in over the next frames, below what is being read.
static func fill_license(vb: VBoxContainer, id: String) -> void:
	vb.add_theme_constant_override("separation", 16)
	var todo: Array = _parts(vb) if id == "godot_parts" else Array(paragraphs(license_text(id))).map(func(p): return [p, 27, "head"] if _is_heading(p) else [p, 23, "body"])
	var t0 := Time.get_ticks_msec()
	for i in todo.size():
		vb.add_child(_text(todo[i][0], todo[i][1], todo[i][2]))
		if i > 16 and Time.get_ticks_msec() - t0 > LOAD_MS:
			await (Engine.get_main_loop() as SceneTree).process_frame
			if not is_instance_valid(vb):
				return
			t0 = Time.get_ticks_msec()
	_foot(vb)


## [text, size, font] of every component of Godot, then the text of every license they use.
static func _parts(vb: VBoxContainer) -> Array:
	var out: Array = [[vb.tr("CREDITS_PARTS_NOTE"), 23, "body"]]
	for c in Engine.get_copyright_info():
		out.append([String(c.name), 27, "head"])
		var lines := PackedStringArray()
		for part in c.parts:
			for who in part.copyright:
				lines.append("© " + String(who))
			lines.append(String(part.license))
		out.append(["
".join(lines), 20, "body"])
	var all: Dictionary = Engine.get_license_info()
	for n in all:
		out.append([String(n), 27, "head"])
		for p in paragraphs(String(all[n])):
			out.append([p, 20, "body"])
	return out


static func license_name(node: Node, id: String) -> String:
	for f in FONT_LICENSES:
		if f.id == id:
			return f.name
	return node.tr("CREDITS_GODOT_PARTS" if id == "godot_parts" else "CREDITS_GODOT_LICENSE")


static func license_text(id: String) -> String:
	for f in FONT_LICENSES:
		if f.id == id:
			return FileAccess.get_file_as_string(f.file)
	return Engine.get_license_text()


static func paragraphs(text: String) -> PackedStringArray:
	var out := PackedStringArray()
	for block in text.replace("\r", "").split("\n\n", false):
		var words := PackedStringArray()
		for line in block.split("\n", false):
			line = line.strip_edges()
			if line != "" and line != "." and line.replace("-", "") != "":
				words.append(line)
		if words.size() > 1 and _is_heading(words[0]):   # "PREAMBLE", "DISCLAIMER"...
			out.append(words[0])
			words.remove_at(0)
		if not words.is_empty():
			out.append(" ".join(words))
	return out


static func _is_heading(line: String) -> bool:
	return line.length() <= 26 and line == line.to_upper() and line != line.to_lower()


## One line per photograph the game shows, from the same list the curiosities use: what it is and whose it is.
static func photo_lines(is_pt: bool) -> PackedStringArray:
	var out := PackedStringArray()
	for f in FactsData.ALL:
		if String(f.photo) == "":
			continue
		var credit := String(f.pt_credit if is_pt else f.en_credit).split(" · Fonte: " if is_pt else " · Source: ")[0]
		var what := String(f.pt_kind if is_pt else f.en_kind)
		var line := credit if String(f.id).begins_with("eg_") else "%s. %s" % [what.trim_suffix("."), credit]
		out.append(line.replace("The Met", "The\u00a0Met"))   # never "Met" alone on a line
	return out


# ---------------- pieces ----------------

static func _text(text: String, size_px: int, kind := "body") -> Label:
	var l := StoneUi.engraved(text, size_px, kind)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	return l


static func _gap(vb: VBoxContainer, h: float) -> void:
	var c := Control.new()
	c.custom_minimum_size.y = h
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vb.add_child(c)


static func _heading(vb: VBoxContainer, key: String) -> void:
	_gap(vb, 14.0)
	vb.add_child(Nilo.rule(vb.tr(key), vb.custom_minimum_size.x))


static func _work(vb: VBoxContainer, e: Dictionary) -> void:
	vb.add_child(_text(vb.tr(e.name), 30, "head"))
	vb.add_child(_text(vb.tr(e.by), 23))
	vb.add_child(_text(vb.tr(e.terms), 23))
	vb.add_child(_text(String(e.url).uri_decode().trim_prefix("https://"), 20))   # readable offline and in a picture of the screen
	_buttons(vb, [["CREDITS_SOURCE", func(): OS.shell_open(e.url)], ["CREDITS_LICENSE", func(): OS.shell_open(e.license)]])


static func _buttons(vb: VBoxContainer, list: Array) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	var w := (vb.custom_minimum_size.x - 18.0 * (list.size() - 1) - 20.0) / list.size()
	for it in list:
		row.add_child(_button(vb.tr(it[0]), w, it[1]))
	vb.add_child(row)
	_gap(vb, 16.0)     # the band's side and shadow hang below it


static func _button(text: String, w: float, fn: Callable) -> Button:
	var b := StoneUi.button(text, "lapis", 24)
	b.custom_minimum_size = Vector2(w, 68)
	var f := Ui.font("head")
	var px := b.get_theme_font_size("font_size")
	while px > 14 and f.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, px).x > w - 40.0:
		px -= 1
	b.add_theme_font_size_override("font_size", px)
	b.pressed.connect(fn)
	return b


static func _font_row(vb: VBoxContainer, f: Dictionary, open: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	var words := VBoxContainer.new()
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	words.add_theme_constant_override("separation", 2)
	var n := _text(f.name, 34)
	n.add_theme_font_override("font", load(f.font))
	words.add_child(n)
	words.add_child(_text(FileAccess.get_file_as_string(f.file).get_slice("\n", 0).strip_edges(), 20))
	row.add_child(words)
	var b := _button(vb.tr("CREDITS_LICENSE"), 176.0, func(): open.call(PREFIX + String(f.id)))
	b.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	row.add_child(b)
	vb.add_child(row)


static func _foot(vb: VBoxContainer) -> void:
	_gap(vb, 50.0)
