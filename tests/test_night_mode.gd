extends SceneTree
## Night mode of the paper screens (scripts/ui/night.gd) and the achievements page (scripts/ui/ach_page.gd): off and purple by
## default, the half moon beside the back arrow, the colour in Settings, no dark ink left on a dark ground, a cut-out for every
## god, and nothing on top of anything else in the page at the three text sizes.
## Run: godot --headless --path . -s res://tests/test_night_mode.gd -- --fresh

const SCREENS := ["achievements", "gods", "altar", "event", "settings", "settings_sound", "credits", "license:lato", "curiosities", "journey"]

var passes := 0
var fails := 0
var Night
var settings
var menu


func check(cond: bool, label: String) -> void:
	if cond:
		passes += 1
		print("ok   ", label)
	else:
		fails += 1
		print("FAIL ", label)


func _initialize() -> void:
	create_timer(120.0, true, false, true).timeout.connect(func():
		print("TIMEOUT")
		quit(2))
	_run.call_deferred()


func _open(sc: String) -> void:
	menu.stack = [sc]
	menu._show(menu._build(sc), false)
	await process_frame
	await process_frame


func _moon() -> Button:
	return menu.screen.find_child("Moon", true, false)


## Labels still in dark ink although nothing light is under them.
func _unread(n: Node, dark := true) -> Array:
	var out := []
	if n is Control:
		if n.has_meta("light_ground"):
			dark = false
		for st in ["panel", "normal"]:
			if n.has_theme_stylebox_override(st):
				var sb = n.get_theme_stylebox(st)
				if sb is StyleBoxTexture and sb.texture != null:
					var f := String(sb.texture.resource_path).get_file().get_basename()
					if f.begins_with("slab_sand"):
						out.append("paper left: %s" % n.get_path())
					if f.begins_with("slab_"):
						dark = StoneUi.ink_for(f.trim_prefix("slab_")) != StoneUi.ENGRAVE
		if dark and n is Label and n.text != "" and n.is_visible_in_tree() and n.get_theme_color("font_color").get_luminance() < 0.3:
			out.append("%s (%s)" % [n.text.left(24), n.get_theme_color("font_color").to_html()])
	for c in n.get_children():
		out.append_array(_unread(c, dark))
	return out


func _run() -> void:
	await process_frame
	settings = root.get_node("Settings")
	Night = load("res://scripts/ui/night.gd")
	var ach: Node = root.get_node("Achievements")
	var save: Node = root.get_node("Save")
	check(settings.DEFAULTS.night_mode == false and settings.DEFAULTS.night_color == "purple", "off by default, and purple")
	settings.values.night_mode = false
	settings.values.night_color = "purple"
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	await process_frame

	for sc in SCREENS:
		await _open(sc)
		var moon := _moon()
		check(moon != null and moon.size.x >= 88.0 and moon.size.y >= 88.0 and moon.position.x >= 100.0, "%s: the half moon hangs beside the arrow" % sc)
		if moon != null:
			for l in moon.get_parent().get_children():
				if l is Label and l.position.x < 400.0:
					check(l.position.x >= moon.position.x + 62.0, "%s: the title clears the moon" % sc)

	for t in Night.TONES:
		settings.values.night_mode = true
		settings.values.night_color = t
		check(ResourceLoader.exists("res://assets/ui/stone_nilo/slab_night_%s.png" % t), "%s: it has its ribbon" % t)
		for sc in SCREENS:
			await _open(sc)
			var left := _unread(menu.screen)
			check(left.is_empty(), "%s in %s: no dark ink on the night %s" % [sc, t, str(left.slice(0, 4))])
	await _open("achievements")
	var chips: Array = menu.screen.find_children("*", "Button", true, false).filter(func(b): return StoneUi.Elastic.of(b) != null)
	check(chips.size() >= 10 and chips.all(func(b): return not StoneUi.Elastic.of(b)._light), "a held button floods in the ink of the night")
	settings.values.night_color = "nonsense"
	check(Night.tone() == "purple", "an unknown colour falls back to purple")
	settings.values.night_color = "purple"

	for f in DirAccess.get_files_at("res://assets/ui/nilo"):
		var n := f.trim_suffix(".import")
		if (n.begins_with("full_") or n.begins_with("head_")) and n.ends_with(".webp"):
			check(ResourceLoader.exists("res://assets/ui/nilo/night/" + n), "%s has a cut-out for the night" % n)

	# the button and the setting
	settings.values.night_mode = false
	await _open("credits")
	_moon().pressed.emit()
	await create_timer(1.6).timeout
	check(settings.get_value("night_mode") == true, "the moon turns the night on")
	check(_unread(menu.screen).is_empty() and menu.stack == ["credits"], "the open screen is drawn again at night, on the same screen")
	await _open("settings")
	var picker: OptionButton = null
	for o in menu.screen.find_children("*", "OptionButton", true, false):
		if o.item_count == 3 and o.get_item_text(0) == menu.tr("SET_NIGHT_PURPLE"):
			picker = o
	check(picker != null, "Settings has the colour of the night")
	if picker != null:
		var sc: ScrollContainer = menu._scrolls()[0]
		sc.scroll_vertical = 900
		await process_frame
		picker.select(1)
		picker.item_selected.emit(1)
		await create_timer(1.6).timeout
		check(settings.get_value("night_color") == "blue", "blue is saved")
		check(absi(menu._scrolls()[0].scroll_vertical - 900) < 4, "the list stays where the player was (%d)" % menu._scrolls()[0].scroll_vertical)
	_moon().pressed.emit()
	await create_timer(1.6).timeout
	check(settings.get_value("night_mode") == false and Night.kind("sand") == "sand", "the moon turns the night off")

	# the page of the achievements
	save.stats["runs"] = 3
	for size in [0, 1, 2]:
		settings.values.text_size = size
		menu.ach_filter = "score"
		await _open("achievements")
		var boxes := []
		for c in menu.ach_list.get_parent().get_parent().get_children():
			if c is Control and not c.has_meta("cast") and c.position.y > 200.0 and c.position.y < 1200.0 and c.size.x < 700.0 and c.size.y > 20.0:
				boxes.append(c)
		var hits := []
		for i in boxes.size():
			for j in range(i + 1, boxes.size()):
				if Rect2(boxes[i].position, boxes[i].size).grow(-1).intersects(Rect2(boxes[j].position, boxes[j].size)):
					hits.append("%s x %s" % [boxes[i], boxes[j]])
		check(boxes.size() >= 12 and hits.is_empty(), "text size %d: nothing overlaps (%d pieces) %s" % [size, boxes.size(), str(hits.slice(0, 2))])
	settings.values.text_size = 0

	# the colour climbs with the level
	var Rows = load("res://scripts/ui/ach_rows.gd")
	var order: Array = Rows.DAY
	var wrong := 0
	var used := {}
	for st in ach._by_stat:
		var top := {}
		for d in ach._by_stat[st]:
			var at := order.find(Rows.kind_of(d))
			used[at] = true
			if at < top.get(d.family, -1):
				wrong += 1
			top[d.family] = at
	check(wrong == 0 and used.size() == order.size(), "the colour only climbs, and all %d are used (%d wrong, used %s)" % [order.size(), wrong, str(used.keys())])
	for k in order:
		check(ResourceLoader.exists("res://assets/ui/stone_nilo/slab_%s.png" % k) and ResourceLoader.exists("res://assets/ui/stone_nilo/tag_%s.png" % k), "%s has its ribbon and its torn tag" % k)

	settings.values.night_mode = false
	settings.values.night_color = "purple"
	print("RESULT: %d ok, %d failures" % [passes, fails])
	quit(1 if fails > 0 else 0)
