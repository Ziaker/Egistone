extends SceneTree
## Still captures of every menu screen (top and scrolled to the bottom), for the text alignment audit.
## godot --path . --resolution 720x1280 -s tests/probe_menu_shots.gd -- --out DIR

var menu
var out_dir := "user://probe/"
var no_relic_anim := false


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--out" and i + 1 < a.size():
			out_dir = a[i + 1]
		if a[i] == "--no_relic_anim":
			no_relic_anim = true
	DirAccess.make_dir_recursive_absolute(out_dir)
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out_dir.path_join(name + ".png"))
	print("shot ", name)


func _find_scroll(n: Node) -> ScrollContainer:
	if n is ScrollContainer:
		return n
	for c in n.get_children():
		var s := _find_scroll(c)
		if s != null:
			return s
	return null


func _run() -> void:
	if no_relic_anim:
		root.get_node("Settings").values["relic_anim"] = false   # in memory only, never saved
	root.gui_disable_input = true
	await _wait(2.5)
	await _shot("m00_title")
	var screens := ["gods", "journey", "achievements", "altar", "settings", "credits"]
	for i in screens.size():
		menu.open(screens[i])
		await _wait(2.6)
		await _shot("m%02d_%s" % [i + 1, screens[i]])
		var sc := _find_scroll(menu.screen)
		if sc != null:
			var bar := sc.get_v_scroll_bar()
			if bar.max_value > bar.page + 4.0:
				if screens[i] == "settings":
					sc.scroll_vertical = int(bar.max_value * 0.55)
					await _wait(0.5)
					await _shot("m%02d_%s_mid" % [i + 1, screens[i]])
				sc.scroll_vertical = int(bar.max_value)
				await _wait(0.6)
				await _shot("m%02d_%s_end" % [i + 1, screens[i]])
		menu.back()
		await _wait(1.0)
	quit()
