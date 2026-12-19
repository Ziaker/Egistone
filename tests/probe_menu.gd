extends SceneTree
## Visual probe of a menu screen (menu.gd). Not headless.
## godot --path . --resolution 720x1280 -s tests/probe_menu.gd -- --screen settings [--write-movie f.png --fixed-fps 30]
## Opens the screen, holds, then scrolls its list slowly to the bottom and back.

var menu
var screen := "settings"


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	for i in a.size():
		if a[i] == "--screen" and i + 1 < a.size():
			screen = a[i + 1]
	menu = load("res://scripts/menu.gd").new()
	root.add_child(menu)
	_run.call_deferred()


func _wait(s: float) -> void:
	await create_timer(s, true, false, true).timeout


func _find_scroll(n: Node) -> ScrollContainer:
	if n is ScrollContainer:
		return n
	for c in n.get_children():
		var s := _find_scroll(c)
		if s != null:
			return s
	return null


func _run() -> void:
	root.gui_disable_input = true
	await _wait(1.5)
	if screen != "title":
		menu.open(screen)
	await _wait(2.5)
	var sc := _find_scroll(menu)
	if sc != null:
		var bar := sc.get_v_scroll_bar()
		var top := bar.max_value - bar.page
		for k in 181:
			sc.scroll_vertical = int(top * k / 180.0)
			await process_frame
		await _wait(1.0)
		for k in 61:
			sc.scroll_vertical = int(top * (1.0 - k / 60.0))
			await process_frame
	await _wait(1.0)
	quit()
