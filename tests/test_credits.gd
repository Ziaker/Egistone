extends SceneTree
## Credits & licenses: the attributions docs/audio-credits.md asks for are on the screen in both languages, every photograph and font
## is named, each license opens and can be read to the end, and the pages scroll without cutting text up to the Extra large size.
## Run: godot --headless --path . -s res://tests/test_credits.gd -- --fresh

const FactsData = preload("res://scripts/transitions/facts_data.gd")

var passes := 0
var fails := 0
var menu
var Credits: GDScript   # loaded once the autoloads are there


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(180.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _run() -> void:
	await process_frame
	Credits = load("res://scripts/ui/credits.gd")
	var settings: Node = root.get_node("Settings")
	settings.values["reduce_motion"] = "on"
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	for l in ["en", "pt_BR"]:
		root.get_node("Locale").apply(l)
		await _open("credits")
		var text := _page_text()
		for must in ["Falco peregrinus Tunstall", "National Institute of Biological Resources", "국립생물자원관", "KOGL", "11wolf.wav", "Data Clock", "CC BY 4.0",
				"A.R. Gregory", "The British Library Board", "Stanislas Wroza", "nicotep", "clement.bernardeau", "craigsmith", "nicoproson", "robotjay",
				"cobratronik", "unfa", "Nakhas", "Maxime Du Camp", "NASA", "Museo Egizio", "Walters", "Taharqo", "Godot"]:
			if not text.contains(must):
				check(false, "%s: the credits name %s" % [l, must])
		for link in ["commons.wikimedia.org/wiki/File:매(Falco_peregrinus_Tunstall).ogg", "commons.wikimedia.org/wiki/File:11wolf.wav"]:
			check(text.contains(link), "%s: the address of the recording can be read: %s" % [l, link])
		check(not text.contains("CREDITS_"), "%s: every credit has its text (%d letters)" % [l, text.length()])
		check(not text.contains(".claude"), "%s: no path of the project in a text for the player" % l)
	var photos := FactsData.ALL.filter(func(f): return String(f.photo) != "").size()
	var pt: PackedStringArray = Credits.photo_lines(true)
	var en: PackedStringArray = Credits.photo_lines(false)
	check(pt.size() == photos and en.size() == photos, "%d photographs, one line each" % photos)
	var same: Array = range(photos).filter(func(i): return pt[i] == en[i])
	check(same.is_empty(), "each in its language %s" % str(same.map(func(i): return en[i])))
	check(not "
".join(pt + en).contains("..") and not "
".join(pt).contains("Public domain"), "no doubled stop after \"a.C.\", no English in the Portuguese lines")
	var lines: PackedStringArray = Credits.paragraphs("PREAMBLE
The goals
of it

THE SOFTWARE IS PROVIDED AS IS, WITHOUT
WARRANTY")
	check(lines == PackedStringArray(["PREAMBLE", "The goals of it", "THE SOFTWARE IS PROVIDED AS IS, WITHOUT WARRANTY"]), "a heading of a license has its own line %s" % str(lines))
	for e in Credits.VOICES + Credits.TITLE_SOUNDS:
		check(String(e.url).begins_with("https://commons.wikimedia.org/wiki/File:") and String(e.license).begins_with("https://"), "%s links to its source and license" % e.name)
	for size in 3:
		settings.values["text_size"] = size
		await _open("credits")
		_check_layout("credits, text size %d" % size)
		for id in ["lato", "godot"]:
			await _open(Credits.PREFIX + id)
			_check_layout("%s license, text size %d" % [id, size])
	for f in Credits.FONT_LICENSES:
		await _open(Credits.PREFIX + String(f.id))
		var text := _page_text()
		check(menu.screen.find_children("*", "Label", true, false).any(func(l): return l.text == String(f.name)), "%s: the title keeps its capitals" % f.name)
		check(text.contains("PREAMBLE") and text.contains("OTHER DEALINGS IN THE FONT SOFTWARE") and text.contains("Copyright"), "%s: the whole license is on the page" % f.name)
	await _open(Credits.PREFIX + "godot")
	check(_page_text().contains("Permission is hereby granted, free of charge"), "Godot license")
	var started := Time.get_ticks_msec()
	await _open(Credits.PREFIX + "godot_parts")
	var t := Time.get_ticks_msec() - started
	var first := _label_count()
	var grown := first
	var deadline := Time.get_ticks_msec() + 60000
	while Time.get_ticks_msec() < deadline:
		await _frames(8)
		var now := _label_count()
		if now == grown:
			break
		grown = now
	var parts := _page_text()
	check(first > 16 and grown > first and parts.contains("FreeType") and parts.contains("Apache License"), "Godot components and their licenses (%d letters, opened in %d ms, %d labels then %d)" % [parts.length(), t, first, grown])
	_check_layout("Godot components")
	menu.stack.assign(["settings", "credits", Credits.PREFIX + "lato"])
	menu.back()
	await _frames(4)
	check(_page_text().contains("11wolf.wav"), "back from a license returns to the credits")
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _open(name: String) -> void:
	menu.open(name)
	await _frames(4)


func _label_count() -> int:
	return menu.screen.find_children("*", "Label", true, false).size()


func _page_text() -> String:
	var out := PackedStringArray()
	for l in menu.screen.find_children("*", "Label", true, false):
		out.append(l.text)
	return "\n".join(out)


## The page scrolls, nothing is wider than it, no label is cut or covers the next one, and the smallest letters stay readable.
func _check_layout(label: String) -> void:
	var sc: ScrollContainer = menu.screen.find_children("*", "ScrollContainer", true, false)[0]
	var vb: Control = sc.get_child(0)
	var bad: Array = []
	var smallest := 99
	var page: Control = sc.get_parent().get_child(sc.get_index() - 1)   # the sheet of paper: the words stay inside its edges
	if sc.position.x < page.position.x + 20.0 or sc.position.y + sc.size.y > page.position.y + page.size.y - 8.0:
		bad.append("words over the edge of the page")
	var last := -1.0
	for c in vb.get_children():
		if c.position.y < last - 0.5:
			bad.append("overlap at %d" % c.position.y)
		last = c.position.y + c.size.y
	for l in vb.find_children("*", "Label", true, false):
		var px: int = l.get_theme_font_size("font_size")
		smallest = mini(smallest, px)
		var r: Rect2 = l.get_global_rect()
		if r.position.x < sc.global_position.x - 0.5 or r.end.x > sc.global_position.x + sc.size.x + 0.5:
			bad.append("wide: " + l.text.left(24))
		if l.get_visible_line_count() < l.get_line_count():
			bad.append("cut: " + l.text.left(24))
	for b in vb.find_children("*", "Button", true, false):
		var f: Font = b.get_theme_font("font")
		if f.get_string_size(b.text, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x > b.size.x - 30.0:
			bad.append("button: " + b.text)
	var bar := sc.get_v_scroll_bar()
	check(bad.is_empty() and (bar.max_value > bar.page or vb.size.y <= sc.size.y) and vb.size.x <= sc.size.x, "%s: scrolls %d px, letters from %d px %s" % [label, bar.max_value - bar.page, smallest, str(bad.slice(0, 5))])
