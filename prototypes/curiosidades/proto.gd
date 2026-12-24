extends SceneTree
## Prototype (creator, 2026-12-24): long titles of the Curiosities list in two lines. The game is not changed.
## A = the text wraps where the paper ends; B = the title on the first line, the object or place on the second
## (tales in chapters: the series above, the chapter below).
## Run: python tools/debug/dbg.py script res://prototypes/curiosidades/proto.gd --show -- --fresh

const Facts = preload("res://scripts/transitions/facts_data.gd")
const OUT := "res://docs/art-previews/curiosidades-2026-12-24/"
const PAD := 34.0          # paper kept free at each side of the text

var menu


func _initialize() -> void:
	create_timer(200.0, true, false, true).timeout.connect(func(): quit(2))
	_run.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _list() -> VBoxContainer:
	for sc in menu.screen.find_children("*", "ScrollContainer", true, false):
		var vb = sc.find_children("*", "VBoxContainer", true, false)
		if not vb.is_empty():
			return vb[0]
	return null


func _width(b: Button, t: String) -> float:
	return b.get_theme_font("font").get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, b.get_theme_font_size("font_size")).x


func _two_lines(kind: String) -> int:
	var changed := 0
	for b in _list().get_children():
		if not b is Button:
			continue
		var room: float = 720.0 - 56.0 - PAD * 2.0
		if _width(b, b.text) <= room:
			continue
		changed += 1
		var parts: PackedStringArray = b.text.split("  ·  ", true, 1)
		if kind == "b":
			# a tale in chapters: its series stays above and the chapter goes below
			var cut := parts[0].find("): ")
			if cut > 0:
				b.text = parts[0].left(cut + 1) + "\n" + parts[0].substr(cut + 3) + "  ·  " + parts[1]
			else:
				b.text = parts[0] + "\n" + parts[1]
		b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		for st in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var box: StyleBox = b.get_theme_stylebox(st).duplicate()
			box.content_margin_left = PAD
			box.content_margin_right = PAD
			b.add_theme_stylebox_override(st, box)
		var lines := 0
		for p in b.text.split("\n"):
			lines += ceili(_width(b, p) / room)
		var fh: float = b.get_theme_font("font").get_height(b.get_theme_font_size("font_size"))
		b.custom_minimum_size.y = maxf(68.0, fh * lines + 30.0)
		if lines > 2:
			print("MAIS DE 2 LINHAS ", kind, " ", lines, " ", b.text)
	return changed


func _run() -> void:
	# --game: only the screen as the game has it now (B is in scripts/menu.gd since 2026-12-24)
	var game := "--game" in OS.get_cmdline_user_args()
	var out := "res://captures/curiosidades/" if game else OUT
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	await process_frame
	var save: Node = root.get_node("Save")
	var settings: Node = root.get_node("Settings")
	var loc: Node = root.get_node("Locale")
	save.unlocked_transitions = ["desert", "grains", "marble", "suns"]
	save.coins = 999999
	for f in Facts.ALL:
		save.seen_curiosities.append(String(f.id))
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await _frames(5)
	for shot in [["pt", 2, false], ["pt", 0, false], ["en", 2, false], ["pt", 2, true]]:
		settings.values.language = shot[0]
		settings.values.text_size = shot[1]
		settings.values.night_mode = shot[2]
		loc.apply(shot[0])
		for kind in (["jogo"] if game else ["hoje", "a", "b"]):
			menu.stack = ["curiosities"]
			menu._show(menu._build("curiosities"), false)
			await _frames(3)
			var n := 0 if kind in ["hoje", "jogo"] else _two_lines(kind)
			await create_timer(1.2).timeout
			for part in [0, 1, 2]:
				var sc: ScrollContainer = _list().get_parent().get_parent()
				sc.scroll_vertical = 0 if part == 0 else 1000000
				if part == 2:      # the tales in chapters, the longest titles
					for b in _list().get_children():
						if b is Button and "(1/6)" in b.text:
							sc.scroll_vertical = int(b.position.y)
							break
				await create_timer(0.3).timeout
				await RenderingServer.frame_post_draw
				var name := "%s_t%d%s_%s_%d" % [shot[0], shot[1], "_noite" if shot[2] else "", kind, part]
				var img := root.get_texture().get_image()
				for go in 20:      # OneDrive may hold the file for a moment
					if img.save_webp(out + name + ".webp", true, 0.92) == OK:
						break
					await create_timer(0.5).timeout
			print(shot, " ", kind, " em duas linhas: ", n, " largura da lista: ", _list().size.x)
	quit(0)
